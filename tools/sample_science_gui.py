"""Measure live Godot input and frame intervals while the full native core runs."""

import argparse
import hashlib
import json
import os
import platform
import subprocess
import time
from pathlib import Path

from render_probe import click_window, read_ready, stats


def run_sample(engine, project, out, index, screenshot, expected):
    trace = out / f"run-{index:02}.json"
    result = out / f"run-{index:02}.result.json"
    command = [str(engine), "--path", str(project), "--display-driver", "x11",
               "--audio-driver", "Dummy", "--rendering-method", "gl_compatibility", "--",
               "--capture", str(result), "--trace", str(trace), "--external-click",
               "--case", "bench-03-n1024"]
    if screenshot:
        command += ["--screenshot", str(out / "capture.png")]
    with (out / f"run-{index:02}.stdout").open("wb") as stdout, (out / f"run-{index:02}.stderr").open("wb") as stderr:
        launched = time.perf_counter_ns()
        with subprocess.Popen(command, stdout=stdout, stderr=stderr) as process:
            try:
                ready = read_ready(trace.with_suffix(".json.ready"), process)
                ready_ns = time.perf_counter_ns()
                click_window(ready)
                read_ready(trace.with_suffix(".json.busy"), process)
                inspect = {**ready, "button_x": ready["inspect_x"], "button_y": ready["inspect_y"]}
                sent_ns = time.perf_counter_ns()
                click_window(inspect)
                status = process.wait(timeout=30)
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()
    if status:
        raise RuntimeError(f"Godot exited with {status} in sample {index}")
    recorded = json.loads(trace.read_text())
    actual = json.loads(result.read_text())
    if any(actual[key] != value for key, value in expected.items()):
        raise RuntimeError(f"simulation differs from independent oracle in sample {index}")
    frames = recorded["busy_frame_intervals_us"]
    inputs = recorded["handled_while_busy_us"]
    if recorded["display"] != "X11" or not frames or any(value <= 0 for value in frames) or len(inputs) != 1:
        raise RuntimeError(f"missing rendered frames or active input in sample {index}")
    return {"index": index, "first_frame_ms": (ready_ns - launched) / 1e6,
            "pointer_send_since_ready_ms": (sent_ns - ready_ns) / 1e6,
            "input_after_run_start_ms": (inputs[0] - recorded["started_us"]) / 1e3,
            "world_duration_ms": (recorded["completed_us"] - recorded["started_us"]) / 1e3,
            "frames_ms": [value / 1e3 for value in frames], "renderer": recorded["renderer"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("engine", "project", "oracle", "out"):
        parser.add_argument("--" + name, required=True, type=Path)
    parser.add_argument("--warmup", default=3, type=int)
    parser.add_argument("--runs", default=15, type=int)
    a = parser.parse_args()
    if a.warmup < 0 or a.runs < 1:
        parser.error("invalid sample counts")
    a.out.mkdir(parents=True, exist_ok=False)
    case = json.loads(a.oracle.read_text())["cases"]["bench-03-n1024"]
    world = case["worlds"][0]
    expected = {"tick": case["quarters"], "settlements": case["settlements"],
                "population": world["population"], "hash": world["final"]["H_snapshot"]}
    rows = []
    for index in range(a.warmup + a.runs):
        row = run_sample(a.engine.resolve(), a.project.resolve(), a.out.resolve(), index, index == a.warmup, expected)
        rows.append({**row, "warmup": index < a.warmup})
        print(f"sample {index} validated", flush=True)
    measured = rows[a.warmup:]
    with a.engine.open("rb") as binary:
        engine_sha = hashlib.file_digest(binary, "sha256").hexdigest()
    report = {"rows": rows, "host": platform.platform(), "cpu_affinity": sorted(os.sched_getaffinity(0)),
              "engine_sha256": engine_sha, "expected": expected,
              "first_frame": stats([row["first_frame_ms"] for row in measured]),
              "busy_frame": stats([frame for row in measured for frame in row["frames_ms"]]),
              "world_duration": stats([row["world_duration_ms"] for row in measured]),
              "input_after_run_start": stats([row["input_after_run_start_ms"] for row in measured])}
    (a.out / "report.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
