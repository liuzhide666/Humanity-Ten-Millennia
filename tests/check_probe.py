"""Exact candidate output and malformed-input rejection against QA1 fixtures."""

import argparse
import hashlib
import json
import struct
import subprocess
from pathlib import Path


def report_difference(actual, expected):
    if len(actual) != len(expected):
        return f"size {len(actual)} != {len(expected)}"
    index = next(i for i, pair in enumerate(zip(actual, expected)) if pair[0] != pair[1]) // 8
    labels = {0: "magic", 1: "pcg initial state.lo", 2: "pcg initial state.hi", 3: "pcg inc.lo",
              4: "pcg inc.hi", 13: "Poisson count", 14: "pcg final state.lo", 15: "pcg final state.hi",
              416: "population"}
    label = labels.get(index)
    if label is None:
        label = f"raw RNG[{index - 5}]" if index < 13 else f"age[{index - 16}]" if index < 416 else f"quota[{index - 417}]"
    get = lambda data: struct.unpack_from("<Q", data, index * 8)[0]
    return f"{label}: actual {get(actual)}, expected {get(expected)}"


def change_word(source, index, value):
    data = bytearray(source)
    struct.pack_into("<Q", data, index * 8, value)
    return bytes(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fixtures", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if not args.command or args.command == ["--"]:
        parser.error("missing candidate command")
    command = args.command[1:] if args.command[0] == "--" else args.command
    args.out.mkdir(parents=True, exist_ok=False)
    records = []

    def run_case(name, source, expected=None):
        output = args.out / f"{name}.actual"
        try:
            result = subprocess.run([*command, "--probe", str(source), str(output)], capture_output=True, timeout=10)
            (args.out / f"{name}.stderr").write_bytes(result.stderr)
            actual = output.read_bytes() if output.is_file() else None
            if expected is None:
                error = None if result.returncode == 2 and actual is None else f"expected rejection, exit {result.returncode}"
            elif result.returncode or actual is None:
                error = f"expected complete output, exit {result.returncode}"
            else:
                error = None if actual == expected else report_difference(actual, expected)
        except (OSError, subprocess.TimeoutExpired) as e:
            error = str(e)
            actual = None
        records.append({"case": name, "status": "PASS" if error is None else "FAIL", "error": error,
                        "actual_sha256": hashlib.sha256(actual).hexdigest() if actual is not None else None})

    manifest = json.loads((args.fixtures / "manifest.json").read_text())
    for record in manifest["cases"]:
        name = record["case"]
        source = args.fixtures / f"{name}.probe"
        expected = (args.fixtures / f"{name}.expected").read_bytes()
        if hashlib.sha256(source.read_bytes()).hexdigest() != record["source_sha256"]:
            raise ValueError(f"fixture digest mismatch: {source.name}")
        if hashlib.sha256(expected).hexdigest() != record["expected_sha256"]:
            raise ValueError(f"oracle digest mismatch: {name}.expected")
        run_case(name, source, expected)

    source = (args.fixtures / "registry-S1.probe").read_bytes()
    bad = {
        "partial-word": source[:-1], "truncated": source[:-8], "trailing": source + bytes(8),
        "bad-magic": change_word(source, 0, 0), "rate-nan": change_word(source, 3, 0x7FF8000000000000),
        "rate-outside-probe": change_word(source, 3, 0x4024000000000000),
        "deaths-exceed-cohort": change_word(source, 404, 999999),
        "negative-age": change_word(source, 4, 1 << 63),
        "overflow-age-sum": change_word(source, 4, (1 << 63) - 1),
        "overflow-orders": change_word(source, 805, 1025),
        "duplicate-id": change_word(source, 811, 103),
        "negative-resources": change_word(source, 808, 1 << 63),
    }
    for name, data in bad.items():
        case = args.out / f"{name}.probe"
        case.write_bytes(data)
        run_case(name, case)

    fixture = args.fixtures / "registry-S1.probe"
    protected = args.out / "existing.result"
    protected.write_bytes(b"previous result")
    missing = args.out / "must-stay-missing.result"
    dangling = args.out / "dangling.result"
    dangling.symlink_to(missing.resolve())
    for name, output, unchanged in (("existing-output", protected, lambda: protected.read_bytes() == b"previous result"),
                                    ("dangling-output", dangling, lambda: dangling.is_symlink() and not missing.exists())):
        result = subprocess.run([*command, "--probe", str(fixture), str(output)], capture_output=True, timeout=10)
        (args.out / f"{name}.stderr").write_bytes(result.stderr)
        passed = result.returncode == 2 and unchanged()
        records.append({"case": name, "status": "PASS" if passed else "FAIL", "actual_sha256": None,
                        "error": None if passed else f"expected output-path rejection without mutation, exit {result.returncode}"})

    report = {"command": command, "fixture_manifest_sha256": hashlib.sha256((args.fixtures / "manifest.json").read_bytes()).hexdigest(),
              "cases": records}
    (args.out / "report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    for item in records:
        print(item["status"], item["case"], item["error"] or "")
    passed = sum(item["status"] == "PASS" for item in records)
    print(f"{passed} / {len(records)} passed")
    return int(passed != len(records))


if __name__ == "__main__":
    raise SystemExit(main())
