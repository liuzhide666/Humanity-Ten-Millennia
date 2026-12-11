"""Observe host transcendental functions independently of frozen conformance."""
import argparse
import json
import math
import struct
import subprocess
from collections import defaultdict
from gzip import decompress
from pathlib import Path

NAMES = ("exp", "expm1", "log", "log1p", "sqrt", "pow", "sin", "cos", "tan","ceil","floor","round_even")
REFERENCES = {key: getattr(math, key) for key in NAMES if key != "round_even"}
REFERENCES["round_even"] = round
ROOT = Path(__file__).resolve().parents[1]
S2 = {
    "666": {"log": "3fc3333333333333", "exp": "3fcd1103acf8df7a"},
    "831": {"log": "3fcd029be6146d92", "exp": "bfcd198f71de4667"},
}


def to_hex(value):
    return struct.pack(">d", value).hex()


def from_hex(value):
    return struct.unpack(">d", bytes.fromhex(value))[0]


def grid(a,b,n=1024):
    return [a+i*(b-a)/n for i in range(n+1)]


def build_cases():
    cases = [{"name":key, "args":[value], "s2_tick":tick} for tick, ops in S2.items() for key, value in ops.items()]
    spans = {
        "exp": [(-16, 3), (-0.6, 0.6),(-748.0,-702.0),(700.0,709.0)],
        "expm1": [(-10, 4),(-1e-8,1e-8)],
        "log": [(0.05, 8.0),(0.90,1.10)],
        "log1p": [(-0.999999,4.0),(-1e-8,1e-8)],
        "sqrt": [(0.0,2000.0), (100.,2.**63.)],
        "sin": [(-2*math.pi, 2*math.pi)], "cos": [(-2*math.pi, 2*math.pi)],
        "tan": [(-1.5,1.5)],
        "ceil":[(-4.5,4.5)],"floor":[(-4.5,4.5)],"round_even":[(-4.5,4.5)],
    }
    for name, intervals in spans.items():
        points = set()
        for lo,hi in intervals:
            points.update(grid(lo,hi))
            for endpoint in (lo,hi):
                points.add(math.nextafter(endpoint, -math.inf))
                points.add(math.nextafter(endpoint, math.inf))
        if name == "sqrt":
            points.discard(math.nextafter(0.,-math.inf))
        for value in sorted(points):
            cases.append({"name":name,"args":[to_hex(value)]})
    for power in (0.25,0.35,0.5,0.6,0.75,1.2,1.3,2.0):
        for base in grid(0.,4.,256):
            cases.append({"name":"pow","args":[to_hex(base),to_hex(power)]})
    for row in cases:
        x = [from_hex(bits) for bits in row["args"]]
        value = float(REFERENCES[row["name"]](*x))
        row["reference"] = "nan" if math.isnan(value) else to_hex(value)
    return cases


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--binary", type=Path)
    p.add_argument("--out", required=True, type=Path)
    args = p.parse_args()
    if args.binary is None:
        args.out.write_text(json.dumps(build_cases(),separators=(",",":")) + "\n", encoding="utf-8")
        return
    cases = json.loads(decompress((ROOT/"qa/t1/platform-diagnostic.json.gz").read_bytes()))
    inputs = "".join(row["name"]+" "+" ".join(row["args"])+"\n" for row in cases)
    checked = subprocess.run([str(args.binary.resolve())], input=inputs, text=True, capture_output=True, check=True, timeout=60)
    totals = defaultdict(lambda: {"count":0,"different":0})
    args.out.mkdir(parents=True,exist_ok=False)
    evidence = []
    for reference, bits in zip(cases, checked.stdout.splitlines(), strict=True):
        key = reference["name"]
        totals[key]["count"] += 1
        totals[key]["different"] += reference["reference"] != bits
        evidence.append({**reference,"host":bits})
    (args.out/"matrix.json").write_text(json.dumps(evidence,indent=2)+"\n",encoding="utf-8")
    report = {"counts": totals, "runtime_flags":checked.stderr.strip(),
              "s2_witnesses":[r for r in evidence if "s2_tick" in r]}
    (args.out/"report.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(report))


if __name__ == "__main__":
    main()
