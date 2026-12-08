"""Run the same exact headless release checks on Linux and Windows."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

from check_registry_contract import canonical

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "qa/native-fixtures"


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def run(binary, log, *args):
    result = subprocess.run([str(binary), *map(str, args)], capture_output=True, timeout=120)
    log.with_suffix(".stdout").write_bytes(result.stdout)
    log.with_suffix(".stderr").write_bytes(result.stderr)
    result.check_returncode()
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    binary = args.binary.resolve()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    expected = json.loads((FIXTURES / "golden.json").read_bytes())
    for name, profile in expected["trajectories"].items():
        target = out / name
        raw = run(binary, out / f"{name}-process", "--trace", FIXTURES / f"{name}.json", target)
        actual = json.loads(raw)
        for key in ("H_X", "H_M", "H_snapshot"):
            if actual[key] != profile[key]:
                raise ValueError(f"{name} {key}: expected {profile[key]}, got {actual[key]}; see timeline")
        for file in ("timeline.jsonl", "telemetry.csv"):
            if digest((target / file).read_bytes()) != profile[file]:
                raise ValueError(f"{name} {file}: exact trajectory mismatch")
    rng = run(binary, out / "rng", "--rng", FIXTURES / "rng-v1-inputs.json")
    rows = [json.loads(line) for line in rng.splitlines()]
    if len(rows) != 186 or digest(canonical(rows)) != expected["rng_sha256"]:
        raise ValueError("RNG V1 result/state/cache mismatch; see rng.stdout")
    for name in ("bench-02", "bench-03-n64"):
        fixture = FIXTURES / f"{name}.json"
        work = json.loads(fixture.read_bytes())
        observed = []
        for threads in (1, 4):
            raw = run(binary, out / f"{name}-t{threads}", "--bench", work["case"],
                      "--settlements", work["settlements"], "--quarters", work["quarters"], "--worlds", 1,
                      "--threads", threads, "--workload", fixture)
            report = json.loads(raw)
            if report["max_ledger_errors"] != [[0, 0]]:
                raise ValueError(f"{name} ledger errors on {threads} threads")
            observed.append(report["final_snapshot_hashes"][0])
        if observed != [expected["threaded"][name]] * 2:
            raise ValueError(f"{name} thread determinism failed: {observed}")
    (out / "result.json").write_text(json.dumps({"status": "PASS", "rng_trials": len(rows),
                                                "binary_sha256": digest(binary.read_bytes())}) + "\n")
    print("Exact RNG, fixed/free and 2,000-quarter trajectories, and 1/4-thread determinism passed.")


if __name__ == "__main__":
    main()
