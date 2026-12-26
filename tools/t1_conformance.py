"""Execute frozen workloads and keep exact conformance and timing evidence."""

import argparse
import hashlib
import json
import math
import os
import platform
import statistics
import subprocess
import time
import zipfile
from pathlib import Path

QA = Path(__file__).resolve().parents[1] / "qa/t1"


def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def run(command, stem, timeout):
    start = time.perf_counter_ns()
    result = subprocess.run([str(v) for v in command], capture_output=True, timeout=timeout)
    elapsed = (time.perf_counter_ns() - start) / 1e6
    stem.with_suffix(".stdout").write_bytes(result.stdout)
    stem.with_suffix(".stderr").write_bytes(result.stderr)
    result.check_returncode()
    return json.loads(result.stdout), elapsed


def prepare(out, specification):
    out.mkdir()
    with zipfile.ZipFile(QA / "science-inputs.zip") as source:
        if set(source.namelist()) != set(specification):
            raise ValueError("unexpected workload archive entries")
        for name, sha in specification.items():
            if Path(name).name != name:
                raise ValueError(f"invalid workload path {name!r}")
            target = out / name
            target.write_bytes(source.read(name))
            if digest(target) != sha:
                raise ValueError(f"frozen workload hash differs: {name}")


def exact(binary, out, fixtures, cases):
    results = []
    for name, expected in cases.items():
        dest = out / name
        try:
            final, elapsed = run([binary, "--trace", fixtures / expected["input"], dest, expected["branch"]],
                                 out / f"{name}-result", 180)
            actual = {name: digest(dest / name) for name in ("timeline.jsonl", "telemetry.csv", "final.json")}
            observation = {"artifacts": actual, "final": final}
            differences = {key: {"expected": value, "actual": actual[key]}
                           for key, value in expected["artifacts"].items() if actual[key] != value}
            row = {"name": name, "pass": not differences and expected["hash"] == final["H_snapshot"],
                   "quarters": expected["quarters"], "elapsed_ms": elapsed,
                   "differences": differences, **observation}
        except (OSError, KeyError, ValueError, subprocess.SubprocessError) as exc:
            row = {"name": name, "pass": False, "error": str(exc)}
        results.append(row)
        print(f"{name}: {json.dumps(row)}", flush=True)
    return results


def distribution(samples):
    ordered = sorted(samples)
    return {"p50": statistics.median(ordered), "p95": ordered[math.ceil(0.95 * len(ordered)) - 1],
            "min": ordered[0], "max": ordered[-1]}


def benchmark(binary, out, fixtures, cases):
    results = []
    for threads in (1, 4):
        for name, case in cases.items():
            dest = out / f"{name}-t{threads}"
            dest.mkdir()
            fixture = fixtures / f"{name}.json"
            work = json.loads(fixture.read_bytes())
            args = [binary, "--bench", work["case"], "--settlements", work["settlements"],
                    "--quarters", work["quarters"], "--worlds", work["worlds"],
                    "--threads", threads, "--workload", fixture]
            hashes = [row["final"]["H_snapshot"] for row in case["worlds"]]
            samples = []
            for i in range(18):
                try:
                    output, elapsed = run(args, dest / f"sample-{i:02d}", 180)
                    valid = (output["final_snapshot_hashes"] == hashes and
                             output["max_ledger_errors"] == [[0, 0]] * len(hashes) and
                             output["workload_sha256"] == case["fixture_sha256"])
                    row = {"index": i, "warmup": i < 3, "valid": valid,
                           "process_wall_ms": elapsed, "output": output}
                except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
                    row = {"index": i, "warmup": i < 3, "valid": False, "error": str(exc)}
                samples.append(row)
            valid = [sample for sample in samples if not sample["warmup"] and sample["valid"]]
            timing = {}
            if valid:
                for key in valid[0]["output"]["timings_ms"]:
                    timing[key] = distribution([sample["output"]["timings_ms"][key] for sample in valid])
                timing["process_wall_ms"] = distribution([sample["process_wall_ms"] for sample in valid])
                timing["peak_rss_bytes"] = distribution([sample["output"]["peak_rss_bytes"] for sample in valid])
            row = {"name": name, "threads": threads, "pass": all(sample["valid"] for sample in samples),
                   "warmups": 3, "measured": len(valid), "timing": timing}
            (dest / "report.json").write_text(json.dumps({"summary": row, "samples": samples}, indent=2) + "\n", encoding="utf-8")
            results.append(row)
            print(f"{name} t{threads}: {json.dumps(row)}", flush=True)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["exact", "bench"])
    parser.add_argument("--binary", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    bundle = json.loads((QA / "science-proofs.json").read_bytes())
    fixtures = args.out / "inputs"
    prepare(fixtures, bundle["inputs"])
    operation = exact if args.mode == "exact" else benchmark
    outcomes = operation(args.binary.resolve(), args.out, fixtures, bundle[args.mode])
    passed = all(row["pass"] for row in outcomes)
    report = {"status": "PASS" if passed else "FAIL", "binary_sha256": digest(args.binary),
              "host": platform.platform(), "logical_cpus": os.cpu_count(), "cases": outcomes}
    (args.out / "result.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return int(not passed)


if __name__ == "__main__":
    raise SystemExit(main())
