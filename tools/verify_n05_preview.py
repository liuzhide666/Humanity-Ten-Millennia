"""Run the native preview and record renderer performance and process memory."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import time


def summarize(values):
    if not values:
        return None
    ordered = sorted(values)
    return {
        "samples": len(ordered),
        **{f"p{p}_ms": ordered[(len(ordered) * p + 99) // 100 - 1] for p in (50, 95, 99)},
        "min_ms": ordered[0], "max_ms": ordered[-1],
    }


def wait_with_usage(process, timeout):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        pid, status, usage = os.wait4(process.pid, os.WNOHANG)
        if pid:
            process.returncode = os.waitstatus_to_exitcode(status)
            return usage
        time.sleep(0.1)
    process.kill()
    _, status, usage = os.wait4(process.pid, 0)
    process.returncode = os.waitstatus_to_exitcode(status)
    return usage


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--project", type=Path)
    source.add_argument("--pack", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--renderer", choices=["gl_compatibility", "forward_plus"], required=True)
    parser.add_argument("--width", type=int, default=1920)
    parser.add_argument("--height", type=int, default=1080)
    parser.add_argument("--dpi", type=float, default=1)
    parser.add_argument("--end", type=int, default=2000)
    parser.add_argument("--all-modes", action="store_true")
    parser.add_argument("--scenario", choices=["interactive", "quiet", "baseline"], default="interactive")
    args = parser.parse_args()
    output = args.out.resolve()
    output.mkdir(parents=True, exist_ok=False)
    proof = output / "proof.json"
    location = (["--path", str(args.project.resolve())] if args.project
                else ["--main-pack", str(args.pack.resolve())])
    cmd = [
        str(args.godot.resolve()), *location,
        "--rendering-method", args.renderer, "--audio-driver", "Dummy",
        "--script", "res://qa/visual_proof.gd", "--", "--width", str(args.width),
        "--height", str(args.height), "--dpi", str(args.dpi), "--end", str(args.end),
        "--scenario", args.scenario,
        "--proof", str(proof), "--png", str(output / "capture.png"),
    ]
    if args.all_modes:
        cmd += ["--mode-captures", str(output)]
    env = os.environ | {"XDG_DATA_HOME": str(output / "user-data")}
    start = time.monotonic()
    with (output / "godot.log").open("wb") as console:
        cwd = args.pack.resolve().parent if args.pack else None
        with subprocess.Popen(cmd, cwd=cwd, env=env, stdout=console, stderr=subprocess.STDOUT) as process:
            usage = wait_with_usage(process, 140)
    measured = {
        "exit_code": process.returncode,
        "peak_rss_bytes": usage.ru_maxrss * 1024,
        "wall_ms": round((time.monotonic() - start) * 1000, 1),
        "cpu_affinity": sorted(os.sched_getaffinity(0)),
        "command": cmd,
    }
    if proof.exists():
        observed = json.loads(proof.read_text())
        measured["idle"] = summarize(observed.get("idle_intervals_ms", []))
        measured["interaction"] = summarize(observed.get("interaction_intervals_ms", []))
    (output / "metrics.json").write_text(json.dumps(measured, indent=2) + "\n")
    print(json.dumps(measured, ensure_ascii=False))
    return process.returncode or (0 if proof.exists() else 1)


if __name__ == "__main__":
    raise SystemExit(main())
