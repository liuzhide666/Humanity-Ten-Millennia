"""Collect actual Godot X11 frame intervals and verify a pointer-operated native calculation."""

import argparse
import ctypes as c
import hashlib
import json
import math
import os
import platform
import statistics
import subprocess
import time
from pathlib import Path


def click_window(ready):
    x11 = c.CDLL("libX11.so.6")
    test = c.CDLL("libXtst.so.6")
    display_type, window_type = c.c_void_p, c.c_ulong

    def signature(library, name, result, *arguments):
        function = getattr(library, name)
        function.restype = result
        function.argtypes = arguments
        return function

    display = signature(x11, "XOpenDisplay", display_type, c.c_char_p)(None)
    if not display:
        raise RuntimeError("cannot connect to the local X11 display")

    try:
        root = signature(x11, "XDefaultRootWindow", window_type, display_type)(display)
        translate = signature(x11, "XTranslateCoordinates", c.c_int, display_type, window_type, window_type,
                              c.c_int, c.c_int, c.POINTER(c.c_int), c.POINTER(c.c_int), c.POINTER(window_type))
        sync = signature(x11, "XSync", c.c_int, display_type, c.c_int)
        raise_window = signature(x11, "XRaiseWindow", c.c_int, display_type, window_type)
        motion = signature(test, "XTestFakeMotionEvent", c.c_int, display_type, c.c_int, c.c_int, c.c_int, c.c_ulong)
        button = signature(test, "XTestFakeButtonEvent", c.c_int, display_type, c.c_uint, c.c_int, c.c_ulong)
        x, y, child = c.c_int(), c.c_int(), window_type()
        window = int(ready["window"])
        raise_window(display, window)
        sync(display, 0)
        if not translate(display, window, root, round(ready["button_x"]), round(ready["button_y"]), x, y, child):
            raise RuntimeError("cannot map the prototype's button to X11 coordinates")
        if not (motion(display, -1, x.value, y.value, 0) and button(display, 1, 1, 0) and button(display, 1, 0, 0)):
            raise RuntimeError("X11 pointer action was rejected")
        sync(display, 0)
    finally:
        signature(x11, "XCloseDisplay", c.c_int, display_type)(display)


def stats(values):
    ordered = sorted(values)
    return {"n": len(values), "p50_ms": statistics.median(ordered),
            "p95_ms": ordered[math.ceil(.95 * len(ordered)) - 1],
            "p99_ms": ordered[math.ceil(.99 * len(ordered)) - 1], "min_ms": ordered[0], "max_ms": ordered[-1]}


def read_ready(path, process):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError(f"Godot exited before frame readiness, code {process.returncode}")
        if path.exists():
            try:
                return json.loads(path.read_text())
            except json.JSONDecodeError:
                pass
        time.sleep(.003)
    raise TimeoutError("no rendered first frame")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--engine", type=Path, required=True)
    p.add_argument("--project", type=Path, required=True)
    p.add_argument("--fixtures", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--warmup", type=int, default=3)
    p.add_argument("--runs", type=int, default=15)
    p.add_argument("--rendering-method", default="gl_compatibility", choices=("gl_compatibility", "forward_plus"))
    a = p.parse_args()
    if a.runs < 1 or a.warmup < 0:
        p.error("invalid sample counts")
    a.out.mkdir(parents=True, exist_ok=False)
    expected = (a.fixtures / "registry-S1.expected").read_bytes()
    rows = []
    for i in range(a.warmup + a.runs):
        trace = (a.out / f"run-{i:02}.json").resolve()
        result = (a.out / f"run-{i:02}.actual").resolve()
        cmd = [str(a.engine.resolve()), "--path", str(a.project.resolve()), "--display-driver", "x11", "--audio-driver", "Dummy",
               "--rendering-method", a.rendering_method, "--", "--capture", str(result), "--trace", str(trace), "--external-click"]
        if i == a.warmup:
            cmd.extend(("--evidence-png", str(a.out.resolve() / "capture.png")))
        with (a.out / f"run-{i:02}.stdout").open("wb") as stdout, (a.out / f"run-{i:02}.stderr").open("wb") as stderr:
            before = time.perf_counter_ns()
            with subprocess.Popen(cmd, stdout=stdout, stderr=stderr) as process:
                try:
                    ready = read_ready(Path(str(trace) + ".ready"), process)
                    observed_first_frame = (time.perf_counter_ns() - before) / 1e6
                    click_window(ready)
                    status = process.wait(timeout=15)
                    if status:
                        raise RuntimeError(f"Godot exited with {status}")
                finally:
                    if process.poll() is None:
                        process.kill()
                        process.wait()
        if result.read_bytes() != expected:
            raise RuntimeError(f"native calculation in GUI differs from frozen oracle, run {i}")
        observed = json.loads(trace.read_text())
        if observed["display"] != "X11" or observed["rendering"] != a.rendering_method or not observed["external_click"]:
            raise RuntimeError(f"graphics method or pointer mode mismatch, run {i}")
        frames = observed["frame_intervals_us"]
        if len(frames) != 120 or any(type(v) is not int or v <= 0 for v in frames):
            raise RuntimeError(f"missing frame timestamps, run {i}")
        rows.append({"run": i, "warmup": i < a.warmup, "first_frame_observed_ms": observed_first_frame,
                     "engine_ready_ms": ready["elapsed_us"] / 1000, "renderer": observed["adapter"],
                     "output_sha256": hashlib.sha256(expected).hexdigest(), "trace": trace.name,
                     "frame_intervals_ms": [value / 1000 for value in frames]})

    measured = rows[a.warmup:]
    report = {"scope": "software-rendered Linux prototype, S1 fixture and X11 pointer input",
              "fixture_sha256": hashlib.sha256((a.fixtures / "registry-S1.probe").read_bytes()).hexdigest(),
              "engine_binary_sha256": hashlib.file_digest(a.engine.open("rb"), "sha256").hexdigest(),
              "method": a.rendering_method, "host": platform.platform(), "logical_cpus": os.cpu_count(), "rows": rows,
              "first_frame_observed": stats([row["first_frame_observed_ms"] for row in measured]),
              "frame_intervals": stats([value for row in measured for value in row["frame_intervals_ms"]])}
    (a.out / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({key: report[key] for key in ("scope", "method", "first_frame_observed", "frame_intervals")}))


if __name__ == "__main__":
    main()
