"""Run the QA-N01BC-01 input cases against an actual headless executable."""

import argparse
import hashlib
import json
import subprocess
from pathlib import Path


def canonical(value):
    return json.dumps(value, ensure_ascii=True, sort_keys=True, separators=(",", ":")).encode("ascii")


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def rehash(snapshot):
    # Mirror the frozen protocol independently of the Rust admission path.
    state = snapshot["state"]
    core = {**state, "settlements": sorted(state["settlements"], key=lambda s: s["settlement_id"])}
    h_x, h_m = digest(canonical(core)), digest(canonical(snapshot["config"]))
    snapshot["hashes"] = {"H_X": h_x, "H_M": h_m,
                          "H_snapshot": digest(f'{h_x}|{h_m}|{state["quarter_index"]}'.encode("ascii"))}


def cases(fixtures, registry):
    fixed = (fixtures / "bench-01-fixed.json").read_bytes()
    for label, value in (
        ("R01-zero-digest", "0" * 64),
        ("R02-different-digest", "a" * 64),
        ("R06-unknown-model", "UNAPPROVED_MODEL"),
        ("R07-seed-outside-uint64", str(2**64)),
        ("R07-illegal-climate", 1.0),
    ):
        field = {"R06-unknown-model": "model_identity", "R07-seed-outside-uint64": "world_seed",
                 "R07-illegal-climate": "forced_climate_f64_hex"}.get(label, "registry_sha256")
        record = json.loads(fixed)
        record[field] = value
        yield label, canonical(record), None, 0, None

    mutated = registry.replace(b'"description"', b'"changed_description"', 1)
    assert mutated != registry
    yield "R03-different-registry-file", fixed, mutated, 0, None
    record = json.loads(fixed)
    record["registry_sha256"] = digest(mutated)
    yield "R03-updated-digest-for-unapproved-registry", canonical(record), mutated, 0, None
    record = json.loads(fixed)
    record["initial_snapshot"]["config"]["registry_version"] = "v2.5.2"
    rehash(record["initial_snapshot"])
    yield "R04-model-version-mismatch", canonical(record), None, 0, None
    record = json.loads(fixed)
    record["initial_snapshot"]["config"]["fert_nat_yr"] = float(0.2).hex()
    rehash(record["initial_snapshot"])
    yield "R05-override-with-recomputed-hashes", canonical(record), None, 0, None
    record = json.loads(fixed)
    record["initial_snapshot"]["config"]["factor_granary_reserve"] = False
    rehash(record["initial_snapshot"])
    yield "R05-policy-as-initial-config", canonical(record), None, 0, None
    record = json.loads(fixed)
    record["interventions"][0].append({"quarter": 0, "factor_granary_reserve": False})
    yield "R05-policy-in-frozen-benchmark", canonical(record), None, 0, None
    record = json.loads(fixed)
    record.pop("forced_climate_f64_hex")
    yield "R07-missing-nullable-key", canonical(record), None, 0, None
    yield "R07-duplicate-top-key", b'{"rng_protocol":1,' + fixed[1:], None, 0, None
    record = json.loads(fixed)
    telemetry = record["initial_snapshot"]["ui_telemetry"]
    first_id = min(telemetry)
    duplicate = b'"ui_telemetry":{' + canonical(first_id) + b":" + canonical(telemetry[first_id]) + b","
    raw = fixed.replace(b'"ui_telemetry":{', duplicate)
    assert raw != fixed
    yield "R07-duplicate-telemetry-key", raw, None, 0, None
    record = json.loads(fixed)
    record["initial_snapshot"]["state"]["settlements"].reverse()
    yield "R07-reordered-settlements-with-same-hash", canonical(record), None, 0, None
    record = json.loads(fixed)
    record["initial_snapshot"]["state"]["settlements"][0]["grain_stock_g"] += 1
    rehash(record["initial_snapshot"])
    yield "R07-unapproved-genesis-with-valid-hashes", canonical(record), None, 0, None
    record = json.loads(fixed)
    record["unknown_field"] = True
    yield "R07-unknown-key", canonical(record), None, 0, None
    record = json.loads(fixed)
    record["initial_snapshot"]["ui_telemetry"][first_id]["last_deaths"] = -1
    yield "R07-invalid-telemetry", canonical(record), None, 0, None

    yield "R08-frozen", fixed, None, 0, "bf756b5aa8c3ffed9b9de4bd01a679c3fb79139e7346a80e7d96c36d23e7810f"
    yield "R08-frozen-explicit-registry", fixed, registry, 0, "bf756b5aa8c3ffed9b9de4bd01a679c3fb79139e7346a80e7d96c36d23e7810f"
    baseline = (fixtures / "bench-02.json").read_bytes()
    yield "R08-frozen-2000", baseline, None, 0, "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb"
    synthetic = (fixtures / "bench-03-n64.json").read_bytes()
    yield "R09-synthetic", synthetic, None, 0, "b85a2e56287cb8b60786d48d20c248a1e0e0d9782beb80a1934917ca8c6d6355"
    experiment = (fixtures / "bench-04-w2.json").read_bytes()
    yield "R10-reserve-experiment", experiment, None, 1, "bd9b14785761e4814bd489ae76221ca9f23a55b84dc489c5a21e00ead943a50d"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for field in ("binary", "fixtures", "registry", "out"):
        parser.add_argument(f"--{field}", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    results = []
    for label, request, registry, branch, expected in cases(args.fixtures, args.registry.read_bytes()):
        folder = args.out / label
        folder.mkdir()
        work, trace = folder / "workload.json", folder / "trace"
        work.write_bytes(request)
        command = [str(args.binary.resolve())]
        if registry is not None:
            registry_path = folder / "registry.json"
            registry_path.write_bytes(registry)
            command += ["--registry", str(registry_path)]
        command += ["--trace", str(work), str(trace), str(branch)]
        executed = subprocess.run(command, capture_output=True, timeout=90)
        (folder / "stdout.txt").write_bytes(executed.stdout)
        (folder / "stderr.txt").write_bytes(executed.stderr)
        actual = json.loads(executed.stdout)["H_snapshot"] if executed.returncode == 0 else None
        passed = actual == expected and ((expected is None and executed.returncode == 2 and not trace.exists()) or
                                         (expected is not None and executed.returncode == 0))
        results.append({"id": label, "expected_h_snapshot": expected, "actual_h_snapshot": actual,
                        "exit_code": executed.returncode, "started_simulation": trace.exists(), "pass": passed})
        print(f"{'PASS' if passed else 'FAIL'} {label} (exit {executed.returncode})", flush=True)
    (args.out / "report.json").write_text(json.dumps(results, indent=2) + "\n")
    return 0 if all(r["pass"] for r in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
