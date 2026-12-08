"""Measure an isolated probe as a subprocess. Raw samples do not constitute official BENCH results."""

import argparse
import hashlib
import json
import math
import os
import platform
import signal
import statistics
import time
from pathlib import Path


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--binary", type=Path, required=True)
    p.add_argument("--fixtures", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=False)
    source = a.fixtures / "registry-S1.probe"
    expected = (a.fixtures / "registry-S1.expected").read_bytes()
    rows = []
    cpu = min(os.sched_getaffinity(0))
    for i in range(18):
        result = a.out / f"run-{i:02}.actual"
        cmd = ["taskset", "-c", str(cpu), str(a.binary.resolve()), "--probe", str(source), str(result)]
        flags = os.O_CREAT | os.O_EXCL | os.O_WRONLY
        actions = [(os.POSIX_SPAWN_OPEN, fd, str(a.out / f"run-{i:02}.{ext}"), flags, 0o644)
                   for fd, ext in ((1, "stdout"), (2, "stderr"))]
        start = time.perf_counter_ns()
        pid = os.posix_spawnp(cmd[0], cmd, os.environ, file_actions=actions)
        while True:
            completed, wait_status, usage = os.wait4(pid, os.WNOHANG)
            if completed:
                break
            if time.perf_counter_ns() - start > 10_000_000_000:
                os.kill(pid, signal.SIGKILL)
                os.waitpid(pid, 0)
                raise TimeoutError(f"probe run {i} exceeded 10 seconds")
            time.sleep(.0002)
        wall_ms = (time.perf_counter_ns() - start) / 1e6
        if (status := os.waitstatus_to_exitcode(wait_status)) or result.read_bytes() != expected:
            raise RuntimeError(f"run {i} failed with status {status}")
        rows.append({"warmup": i < 3, "wall_ms": wall_ms, "peak_rss_kib": usage.ru_maxrss})

    def summarize(field):
        values = sorted(row[field] for row in rows if not row["warmup"])
        return {"median": statistics.median(values), "p95_nearest_rank": values[math.ceil(.95 * len(values)) - 1],
                "min": values[0], "max": values[-1]}

    report = {"scope": "isolated bounded probe; includes launcher, disk read/write and process startup/exit",
              "input_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
              "binary_sha256": hashlib.file_digest(a.binary.open("rb"), "sha256").hexdigest(), "host": platform.platform(),
              "pinned_cpu": cpu, "rows": rows, "wall_ms": summarize("wall_ms"), "peak_rss_kib": summarize("peak_rss_kib")}
    (a.out / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({key: report[key] for key in ("wall_ms", "peak_rss_kib")}))


if __name__ == "__main__":
    main()
