"""Check the independently shipped QA-H1 RNG vectors against the integrated CLI."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
VECTORS = ROOT / "qa/native-fixtures/qa-h1-supplemental-rng.json"


def state(value):
    return {**value["state"], "has_uint32": bool(value["has_uint32"]), "uinteger": value["uinteger"]}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--binary", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    args = p.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    raw = VECTORS.read_bytes()
    vectors = json.loads(raw)
    seed = vectors["seed_input"]
    identity = {"source": "world", "seed": int(seed["world_seed"]),
                "stream": seed["stream_id"], "quarter": seed["quarter"], "entity": seed["entity_id"]}
    normal = {"kind": "normal", "loc": (0.0).hex(), "scale": (0.12).hex()}
    binomial = {"kind": "binomial_vector", "n": [1, 20, 100, 1000],
                "p": [value.hex() for value in (0.01, 0.2, 0.6, 0.9)]}
    poisson = lambda x: {"kind": "poisson", "rate": x.hex()}
    inputs = [[{"kind": "raw"}] * 8, [normal] * 4, [binomial],
              [poisson(x) for x in (0.1, 5.0, 10.0, 100.0)], [normal, binomial, poisson(10.0)]]
    fixture = args.out / "inputs.json"
    fixture.write_text(json.dumps([{"identity": identity, "operations": ops} for ops in inputs]), encoding="ascii")
    result = subprocess.run([str(args.binary.resolve()), "--rng", str(fixture)], capture_output=True, timeout=60)
    (args.out / "native.jsonl").write_bytes(result.stdout)
    (args.out / "native.stderr").write_bytes(result.stderr)
    result.check_returncode()
    rows = [json.loads(line) for line in result.stdout.splitlines()]
    combo = vectors["combined"]
    expected = [(vectors["raw_u64_decimal"], vectors["raw_state_after"])] + [
        (case["output"] if case["case"] != "binomial_vector" else [case["output"]], case["state_after"])
        for case in vectors["cases"]
    ] + [([combo["normal_hex"], combo["binomial"], combo["poisson"]], combo["state_after"])]
    errors = []
    if len(rows) != len(expected):
        errors.append("trial count")
    for index, (trial, (values, end)) in enumerate(zip(rows, expected)):
        checks = {
            "derived entropy": trial["entropy"] == vectors["derived_seed_128"],
            "tie": trial["tie"] == vectors["tie_101_hex"],
            "initial state": trial["initial"] == state(vectors["pcg64_initial_state"]),
            "output": [step["output"] for step in trial["rows"]] == values,
            "terminal state": trial["rows"][-1]["state"] == state(end),
        }
        errors.extend(f"trial {index}: {name}" for name, ok in checks.items() if not ok)
    report = {"passed": not errors, "trials": len(rows), "reference_environment": vectors["environment"],
              "vector_sha256": hashlib.sha256(raw).hexdigest(), "errors": errors}
    (args.out / "result.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report))
    return bool(errors)


if __name__ == "__main__":
    raise SystemExit(main())
