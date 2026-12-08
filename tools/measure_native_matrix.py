"""Run QA-H1's real harness and check every reported sample against the independent oracle."""

import argparse
import hashlib
import json
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def body(path):
    return json.loads(path.read_text())


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def cold_start(binary, workload, output):
    output.mkdir()
    samples = []
    with tempfile.TemporaryDirectory(prefix="htm-cold-") as path:
        temp = Path(path)
        for i in range(15):
            exe = temp / f"civ-cold-{i:02}"
            fixture = temp / f"workload-{i:02}.json"
            shutil.copy2(binary, exe)
            shutil.copy2(workload, fixture)
            for asset in (exe, fixture):
                with asset.open("rb") as f:
                    os.fsync(f.fileno())
                    os.posix_fadvise(f.fileno(), 0, 0, os.POSIX_FADV_DONTNEED)
            start = time.perf_counter_ns()
            run = subprocess.run([exe, "--ready", fixture, "1"], capture_output=True, timeout=20)
            wall = (time.perf_counter_ns() - start) / 1e6
            (output / f"run-{i:02}.stdout").write_bytes(run.stdout)
            (output / f"run-{i:02}.stderr").write_bytes(run.stderr)
            run.check_returncode()
            result = json.loads(run.stdout)
            if result["workload_sha256"] != sha(workload):
                raise RuntimeError("startup sample loaded a different workfile")
            samples.append({"process_ready_wall_ms": wall, **result})
    samples_by_wall = sorted(row["process_ready_wall_ms"] for row in samples)
    report = {"method": "independent new executable/workload copies; Linux DONTNEED requested for those inodes only; no global OS cache flush",
              "samples": samples, "process_ready_wall_median_ms": statistics.median(samples_by_wall), "process_ready_wall_p95_ms": samples_by_wall[-1]}
    (output / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    return report["process_ready_wall_median_ms"]


def rss_crosscheck(binary, fixture, case, threads):
    cmd = [str(binary), "--bench", case["case"], "--settlements", str(case["settlements"]), "--quarters", str(case["quarters"]),
           "--worlds", str(case["worlds"]), "--threads", str(threads), "--workload", str(fixture)]
    with tempfile.TemporaryFile() as output, tempfile.TemporaryFile() as errors:
        actions = [(os.POSIX_SPAWN_DUP2, output.fileno(), 1), (os.POSIX_SPAWN_DUP2, errors.fileno(), 2)]
        pid = os.posix_spawn(cmd[0], cmd, os.environ, file_actions=actions)
        _, status, usage = os.wait4(pid, 0)
        if os.waitstatus_to_exitcode(status):
            errors.seek(0)
            raise RuntimeError(f"RSS witness failed: {errors.read().decode(errors='replace')}")
        output.seek(0)
        raw = json.load(output)
        return {"kernel_wait4_peak_rss_bytes": usage.ru_maxrss * 1024, "candidate_peak_rss_bytes": raw["peak_rss_bytes"],
                "final_snapshot_hashes": raw["final_snapshot_hashes"], "threads": threads}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--binary", type=Path, required=True)
    p.add_argument("--harness", type=Path, required=True)
    p.add_argument("--fixtures", type=Path, required=True)
    p.add_argument("--oracle", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--threads", type=int, nargs="+", default=[1, 4])
    args = p.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    oracle = body(args.oracle)["cases"]
    identity = sha(args.binary)
    records, failure = [], False
    for threads in args.threads:
        for name, expected in sorted(oracle.items()):
            fixture = (args.fixtures / f"{name}.json").resolve()
            dest = args.out / f"{name}-t{threads}"
            if sha(fixture) != expected["fixture_sha256"]:
                raise RuntimeError(f"fixture {name} no longer matches oracle")
            hashes = [w["final"]["H_snapshot"] for w in expected["worlds"]]
            work = body(fixture)
            cmd = [sys.executable, "-B", str(args.harness), "--candidate", "rust", "--binary", str(args.binary.resolve()),
                   "--case", work["case"], "--settlements", str(work["settlements"]), "--worlds", str(work["worlds"]),
                   "--threads", str(threads), "--workload", str(fixture), "--runs", "15", "--warmup", "3", "--out", str(dest)]
            run = subprocess.run(cmd, capture_output=True)
            (args.out / f"{name}-t{threads}.harness.log").write_bytes(run.stdout + run.stderr)
            raw = body(dest / "report.json")
            mismatches = [sample["run"] for sample in raw["rows"] if sample["candidate_output"]["final_snapshot_hashes"] != hashes or
                          sample["candidate_output"]["max_ledger_errors"] != [[0, 0]] * work["worlds"]]
            matched = not (run.returncode or mismatches or raw["binary_sha256"] != identity or len(raw["rows"]) != 18)
            failure |= not matched
            records.append({"case": name, "threads": threads, "expected_hashes": hashes, "mismatched_samples": mismatches,
                            "passed": matched, "harness_returncode": run.returncode, "sample_count": len(raw["rows"]),
                            "summary": raw["summary"], "report": str(dest.name + "/report.json")})
            print(name, threads, "PASS" if matched else "FAIL", raw["summary"].get("pure_sim_ms", {}).get("median"), flush=True)
    for name in ("bench-02", "bench-03-n1024"):
        fixture = (args.fixtures / f"{name}.json").resolve()
        measure = rss_crosscheck(args.binary.resolve(), fixture, body(fixture), 1)
        measure["oracle_equal"] = measure["final_snapshot_hashes"] == [w["final"]["H_snapshot"] for w in oracle[name]["worlds"]]
        (args.out / f"{name}-rss-witness.json").write_text(json.dumps(measure, indent=2) + "\n")
        failure |= not measure["oracle_equal"]
        cold_start(args.binary.resolve(), fixture, args.out / f"{name}-cold-start")
    result = {"binary_sha256": identity, "host": platform.platform(), "available_logical_cpus": sorted(os.sched_getaffinity(0)),
              "rows": records, "all_oracle_comparisons_passed": not failure}
    (args.out / "matrix.json").write_text(json.dumps(result, indent=2) + "\n")
    return int(failure)


if __name__ == "__main__":
    raise SystemExit(main())
