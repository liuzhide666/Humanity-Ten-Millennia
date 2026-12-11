"""Rebuild the isolated T1 operands and compare a native evaluator to frozen bit digests."""

import argparse
import hashlib
import json
import math
import random
import struct
import subprocess
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORPUS = ROOT / "qa/t1"
PACK64 = struct.Struct(">Q")
FLOAT64 = struct.Struct(">d")


def bits(value):
    return PACK64.unpack(FLOAT64.pack(value))[0]


def number(value):
    return FLOAT64.unpack(PACK64.pack(value))[0]


def proof(words):
    return hashlib.sha256("".join(word + "\n" for word in words).encode("ascii")).hexdigest()


def from_timelines(root):
    traces = [
        *sorted((root / "exact-release").glob("*/timeline.jsonl")),
        *sorted((root / "science-differential").glob("*-native/timeline.jsonl")),
        root / "p0-admission/R09-synthetic/trace/timeline.jsonl",
    ]
    if len(traces) != 10:
        raise ValueError(f"original corpus requires ten N02 timeline files, found {len(traces)}")
    values = set()
    for path in traces:
        with path.open(encoding="utf-8") as trace:
            for line in trace:
                settlements = json.loads(line)["snapshot"]["state"]["settlements"]
                values.update(bits(max(0., float.fromhex(s["knowledge_stock"]) - 1.)) for s in settlements)
    if len(values) != 47404:
        raise ValueError(f"unexpected number of isolated world arguments: {len(values)}")
    return values


def originals(world):
    probes = {bits(4. * i / 65536) for i in range(65537)}
    for edge in (2.**-53, 2.**-29, math.sqrt(2.) - 1., 0.5, 1., 2., 4.):
        probes.update(bits(f) for f in (math.nextafter(edge, 0.), edge, math.nextafter(edge, math.inf)))
    return sorted(world | probes)


def boundary_cases(previous):
    values = {bits(0.), bits(-0.), bits(float("inf")), bits(float("-inf")), bits(float("nan"))}
    edge_words = [
        1, 0x000fffffffffffff, 0x0010000000000000, 0x3c90000000000000, 0x3e20000000000000,
        0x3fda827a00000000, 0x3fd2bec300000000, 0x3ff0000000000000, 0x4340000000000000,
        0x7fefffffffffffff,
    ]
    for word in edge_words:
        for offset in range(-8, 9):
            if 0 <= word + offset <= 0x7fefffffffffffff:
                values.update((word + offset, (word + offset) | (1 << 63)))
    for exponent in range(-52, 54):
        for frac_bits in (0, 0x0006a09dffffffff, 0x0006a09e00000000):
            u = number(((exponent + 1023) << 52) | frac_bits)
            x = u - 1.
            values.update(bits(v) for v in (math.nextafter(x, -math.inf), x, math.nextafter(x, math.inf)))
    rng = random.Random(25120261211)
    for _ in range(8192):
        values.add(bits(rng.uniform(-1., 0.)))
        values.add(bits(rng.uniform(0., 4.)))
    return sorted(values.difference(previous))


def text_for(words):
    return [f"{word:016x}" for word in words]


def normal_output(result):
    return "nan" if math.isnan(number(int(result, 16))) else result


def generate(world_evidence, reference, dest):
    dest.mkdir(parents=True, exist_ok=True)
    world = from_timelines(world_evidence)
    (dest / "log1p-world-arguments.zlib").write_bytes(zlib.compress(b"".join(PACK64.pack(x) for x in sorted(world)), 9))
    groups = {}
    old = originals(world)
    for name, values in (("n02_original", old), ("t1_boundaries", boundary_cases(old))):
        inputs = text_for(values)
        observed = scan(reference, inputs)
        groups[name] = {
            "count": len(inputs), "input_ascii_sha256": proof(inputs), "reference_ascii_sha256": proof(observed),
        }
    config = {"isolated_world_inputs": len(world), "reference": "Debian glibc 2.41-12+deb13u5 log1p x86_64 FMA; NaNs compared by class", "groups": groups}
    (dest / "log1p-expected.json").write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(config), flush=True)


def scan(cmd, inputs):
    res = subprocess.run(cmd, input="".join(value + "\n" for value in inputs), text=True, capture_output=True, timeout=120, check=True)
    if res.stderr or len(res.stdout.splitlines()) != len(inputs):
        raise ValueError(f"invalid evaluator response: {res.stderr[:400]}")
    return [normal_output(word) for word in res.stdout.splitlines()]


def verify(binary, out, reference):
    out.mkdir(parents=True, exist_ok=False)
    expected = json.loads((CORPUS / "log1p-expected.json").read_bytes())
    payload = zlib.decompress((CORPUS / "log1p-world-arguments.zlib").read_bytes())
    world = {word[0] for word in PACK64.iter_unpack(payload)}
    if len(world) != expected["isolated_world_inputs"] or len(payload) != 8 * len(world):
        raise ValueError("isolated world operand set has the wrong content")
    results = {}
    old = originals(world)
    for name, values in (("n02_original", old), ("t1_boundaries", boundary_cases(old))):
        limits = expected["groups"][name]
        inputs = text_for(values)
        if len(inputs) != limits["count"] or proof(inputs) != limits["input_ascii_sha256"]:
            raise ValueError(f"{name}: frozen input fingerprint differs")
        observed = scan(binary, inputs)
        actual_hash = proof(observed)
        # Always retain isolated operands and native output for independent first-difference diagnosis.
        (out / f"{name}-actual.hex").write_bytes("".join(f"{arg} {x}\n" for arg, x in zip(inputs, observed, strict=True)).encode("ascii"))
        result = {"status": "PASS" if actual_hash == limits["reference_ascii_sha256"] else "FAIL",
                  "count": len(inputs), "reference_ascii_sha256": limits["reference_ascii_sha256"], "actual_ascii_sha256": actual_hash}
        if reference:
            oracle = scan(reference, inputs)
            if proof(oracle) != limits["reference_ascii_sha256"]:
                raise ValueError("reference binary no longer matches the frozen fingerprints")
            diffs = [{"index": i, "arg": inputs[i], "reference": a, "actual": b}
                     for i, (a, b) in enumerate(zip(oracle, observed, strict=True)) if a != b]
            result.update({"mismatches": len(diffs), "first_difference": diffs[0] if diffs else None})
            (out / f"{name}-differences.json").write_text(json.dumps(diffs, indent=2) + "\n", encoding="utf-8")
        results[name] = result
        print(f"{name}: {json.dumps(result)}", flush=True)
    (out / "result.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    return int(any(row["status"] != "PASS" for row in results.values()))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--binary", type=Path)
    p.add_argument("--reference", type=Path)
    p.add_argument("--generate-from-n02", type=Path)
    args = p.parse_args()
    if args.generate_from_n02:
        if not args.reference:
            p.error("generating expected digests requires the pinned reference evaluator")
        generate(args.generate_from_n02, [args.reference.resolve()], args.out)
    else:
        if not args.binary:
            p.error("verification requires --binary")
        raise SystemExit(verify([args.binary.resolve()], args.out, [args.reference.resolve()] if args.reference else None))
