"""Exact frozen binary64 exp audit from the installed Debian glibc reference."""
import argparse
import ctypes
import json
import math
import random
from pathlib import Path

from t1_log1p_corpus import bits, proof, scan, text_for

QA = Path(__file__).resolve().parents[1] / "qa/t1" / "exp-expected.json"


def arguments():
    values = {bits(i / 32768) for i in range(-16384, 16385)}
    rng = random.Random(666831)
    for _ in range(32768):
        values.add(bits(rng.uniform(-0.6, 0.6)))
    for k in range(-128, 128):
        x = (k + 0.5) / float.fromhex("0x1.71547652b82fep7")
        values.update(bits(v) for v in (math.nextafter(x, -math.inf), x, math.nextafter(x, math.inf)))
    for edge in [0., -0., 2.**-54, -2.**-54, 512., -512., 700., 709.782712893384,
                 -708.3964185322641, -745.1332191019412, 1024., -1024.]:
        values.update(bits(v) for v in (math.nextafter(edge, -math.inf), edge, math.nextafter(edge, math.inf)))
    for i in range(4097):
        for a,b in [(-750.,-700.), (700.,711.),(-16.,4.)]:
            values.add(bits(a + (b-a)*i/4096))
    values.update((0x3fcd1103acf8df7a, 0xbfcd198f71de4667, bits(float("inf")), bits(float("-inf")), bits(float("nan"))))
    return text_for(sorted(values))


def oracle(inputs):
    function = ctypes.CDLL("libm.so.6").exp
    function.argtypes = (ctypes.c_double,)
    function.restype = ctypes.c_double
    from t1_log1p_corpus import number, normal_output
    return [normal_output(f"{bits(function(number(int(value,16)))):016x}") for value in inputs]


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--binary", type=Path)
    p.add_argument("--out", required=True, type=Path)
    p.add_argument("--record-reference", action="store_true")
    p.add_argument("--compare-host-reference", action="store_true")
    a = p.parse_args()
    data = arguments()
    if a.record_reference:
        expected = {"count":len(data),"input_sha256":proof(data),"reference_sha256":proof(oracle(data))}
        a.out.write_text(json.dumps(expected,indent=2)+"\n",encoding="utf-8")
    else:
        expected = json.loads(QA.read_bytes())
        assert len(data)==expected["count"] and proof(data)==expected["input_sha256"]
        result = scan([a.binary.resolve(),"--exp"],data)
        observed = proof(result)
        report = {**expected,"observed_sha256":observed,"passed":observed==expected["reference_sha256"]}
        a.out.mkdir(parents=True,exist_ok=False)
        (a.out/"exp-actual.hex").write_bytes("".join(f"{x} {y}\n" for x,y in zip(data,result,strict=True)).encode("ascii"))
        if a.compare_host_reference:
            gold = oracle(data)
            assert proof(gold)==expected["reference_sha256"]
            mismatch = [{"input":x,"expected":y,"actual":z} for x,y,z in zip(data,gold,result,strict=True) if y!=z]
            report["mismatches"]=len(mismatch)
            (a.out/"differences.json").write_text(json.dumps(mismatch,indent=2)+"\n",encoding="utf-8")
        (a.out/"result.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
        print(json.dumps(report),flush=True)
        raise SystemExit(int(not report["passed"]))
