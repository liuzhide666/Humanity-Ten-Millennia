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


def trajectory(binary, out, name, profile):
    target = out / name
    raw = run(binary, out / f"{name}-process", "--trace", FIXTURES / f"{name}.json", target)
    result = json.loads(raw)
    observed = {key: result[key] for key in ("H_X", "H_M", "H_snapshot")}
    observed.update({file: digest((target / file).read_bytes()) for file in ("timeline.jsonl", "telemetry.csv")})
    return profile, observed


def random_protocol(binary, out, expected_digest):
    raw = run(binary, out / "rng", "--rng", FIXTURES / "rng-v1-inputs.json")
    rows = [json.loads(line) for line in raw.splitlines()]
    return {"trials": 186, "sha256": expected_digest}, {"trials": len(rows), "sha256": digest(canonical(rows))}


def threaded(binary, out, name, expected_hash):
    fixture = FIXTURES / f"{name}.json"
    work = json.loads(fixture.read_bytes())
    observed = {}
    for threads in (1, 4):
        raw = run(binary, out / f"{name}-t{threads}", "--bench", work["case"],
                  "--settlements", work["settlements"], "--quarters", work["quarters"], "--worlds", 1,
                  "--threads", threads, "--workload", fixture)
        report = json.loads(raw)
        observed[str(threads)] = {
            "max_ledger_errors": report["max_ledger_errors"],
            "final_snapshot_hashes": report["final_snapshot_hashes"],
        }
    expected = {"max_ledger_errors": [[0, 0]], "final_snapshot_hashes": [expected_hash]}
    return {"1": expected, "4": expected, "same_thread_results": True}, {
        **observed, "same_thread_results": observed["1"] == observed["4"],
    }


def audit(name, operation, *args):
    try:
        expected, observed = operation(*args)
    except (OSError, KeyError, ValueError, subprocess.SubprocessError) as exc:
        result = {"status": "FAIL", "error": str(exc)}
    else:
        differences = {key: {"expected": value, "observed": observed.get(key)}
                       for key, value in expected.items() if value != observed.get(key)}
        result = {"status": "FAIL" if differences else "PASS", "differences": differences, "observed": observed}
    print(f"{name}: {json.dumps(result, ensure_ascii=True)}", flush=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    binary = args.binary.resolve()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    expected = json.loads((FIXTURES / "golden.json").read_bytes())
    checks = {f"trajectory/{name}": audit(f"trajectory/{name}", trajectory, binary, out, name, profile)
              for name, profile in expected["trajectories"].items()}
    checks["rng"] = audit("rng", random_protocol, binary, out, expected["rng_sha256"])
    threaded_profiles = {name: profile["H_snapshot"] for name, profile in expected["trajectories"].items()}
    threaded_profiles.update(expected["threaded"])
    for name, expected_hash in threaded_profiles.items():
        checks[f"threads/{name}"] = audit(f"threads/{name}", threaded, binary, out, name, expected_hash)
    passed = all(check["status"] == "PASS" for check in checks.values())
    report = {"status": "PASS" if passed else "FAIL", "rng_trials": checks["rng"].get("observed", {}).get("trials"),
              "binary_sha256": digest(binary.read_bytes()), "checks": checks}
    (out / "result.json").write_text(json.dumps(report, indent=2) + "\n")
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
