"""Compare Rust against Python NumPy and NumPy's linked C distribution cache."""

import argparse
import ctypes as c
import hashlib
import json
import math
import random
import struct
import subprocess
import sys
import sysconfig
from pathlib import Path

import numpy as np


MULTIPLIER = 47026247687942121848144207491837523525
MASK = (1 << 128) - 1


class Cache(c.Structure):
    _fields_ = [("has_binomial", c.c_int), ("psave", c.c_double), ("nsave", c.c_int64),
                ("r", c.c_double), ("q", c.c_double), ("fm", c.c_double), ("m", c.c_int64)] + [
                    (name, c.c_double) for name in ("p1", "xm", "xl", "xr", "c", "laml", "lamr", "p2", "p3", "p4")]

    def fields(self):
        def encode(name, field_type):
            value = getattr(self, name)
            if field_type is c.c_double:
                return value.hex()
            return bool(value) if name == "has_binomial" else value
        return {name: encode(name, field_type) for name, field_type in self._fields_}


def scalar_state(bitgen):
    state = bitgen.state
    return {"state": str(state["state"]["state"]), "inc": str(state["state"]["inc"]),
            "has_uint32": bool(state["has_uint32"]), "uinteger": state["uinteger"]}


def raw_words(initial, after, inc):
    cursor = int(initial)
    target = int(after)
    for i in range(10000):
        if cursor == target:
            return i
        cursor = (cursor * MULTIPLIER + int(inc)) & MASK
    raise RuntimeError("cannot bound the reference stream's raw-word consumption")


def compile_cache_oracle(out):
    package = Path(np.__file__).parent
    archive = package / "random/lib/libnpyrandom.a"
    math_archive = package / "_core/lib/libnpymath.a"
    code = out / "binomial_cache_layout.c"
    code.write_text('#include "numpy/random/distributions.h"\n'
                    'size_t htm_binomial_size(void) { return sizeof(binomial_t); }\n'
                    'size_t htm_binomial_p4(void) { return offsetof(binomial_t, p4); }\n')
    binary = out / "numpy-2.1.3-cache-oracle.so"
    cmd = ["cc", "-shared", "-fPIC", "-o", str(binary), str(code), "-I" + np.get_include(),
           "-I" + sysconfig.get_path("include"), "-Wl,--whole-archive", str(archive), "-Wl,--no-whole-archive",
           str(math_archive), "-lm"]
    subprocess.run(cmd, check=True)
    library = c.CDLL(str(binary))
    library.htm_binomial_size.restype = c.c_size_t
    library.htm_binomial_p4.restype = c.c_size_t
    if library.htm_binomial_size() != c.sizeof(Cache) or library.htm_binomial_p4() != Cache.p4.offset:
        raise RuntimeError("NumPy binomial_t ABI differs from the independent reader")
    library.random_binomial.argtypes = [c.c_void_p, c.c_double, c.c_int64, c.POINTER(Cache)]
    library.random_binomial.restype = c.c_int64
    for name, args, result in [("random_normal", [c.c_double, c.c_double], c.c_double),
                               ("random_poisson", [c.c_double], c.c_int64)]:
        function = getattr(library, name)
        function.argtypes = [c.c_void_p, *args]
        function.restype = result
    return library, {"libnpyrandom_sha256": hashlib.sha256(archive.read_bytes()).hexdigest(),
                     "libnpymath_sha256": hashlib.sha256(math_archive.read_bytes()).hexdigest()}


def packed(identity):
    if identity["source"] == "direct":
        return int(identity["entropy"]), None
    seed, stream, q, entity = (identity[key] for key in ("seed", "stream", "quarter", "entity"))
    digest = hashlib.blake2b(struct.pack("<QQQQ", seed, stream, q, entity), digest_size=16, person=b"HTM_V01_RNG_251\0").digest()
    tie = hashlib.blake2b(struct.pack("<QQQ", seed, q, entity), digest_size=16, person=b"HTM_V01_TIE_251\0").hexdigest()
    return int.from_bytes(digest, "little"), tie


def trial_reference(trial, library):
    entropy, tie = packed(trial["identity"])
    c_state = np.random.PCG64(entropy)
    c_api = c_state.ctypes
    numpy = np.random.Generator(np.random.PCG64(entropy))
    initial = scalar_state(numpy.bit_generator)
    cache = Cache()
    rows = []
    for op in trial["operations"]:
        kind = op["kind"]
        if kind == "raw":
            trusted = str(numpy.bit_generator.random_raw())
            observed = str(c_api.next_uint64(c_api.state))
        elif kind == "uint32":
            trusted = int(numpy.integers(0, 2**32, dtype=np.uint32))
            observed = c_api.next_uint32(c_api.state)
        elif kind == "normal":
            loc, scale = (float.fromhex(op[k]) for k in ("loc", "scale"))
            trusted = float(numpy.normal(loc, scale)).hex()
            observed = library.random_normal(c_api.bit_generator, loc, scale).hex()
        elif kind == "poisson":
            rate = float.fromhex(op["rate"])
            trusted = int(numpy.poisson(rate))
            observed = library.random_poisson(c_api.bit_generator, rate)
        elif kind == "binomial":
            n, p = op["n"], float.fromhex(op["p"])
            trusted = int(numpy.binomial(n, p))
            observed = library.random_binomial(c_api.bit_generator, p, n, c.byref(cache))
        else:
            ns = np.array(op["n"], dtype=np.int64)
            ps = np.array([float.fromhex(x) for x in op["p"]], dtype=np.float64)
            trusted = numpy.binomial(ns, ps).tolist()
            observed = [library.random_binomial(c_api.bit_generator, p, n, c.byref(cache)) for n, p in np.broadcast(ns, ps)]
        state = scalar_state(numpy.bit_generator)
        if trusted != observed or state != scalar_state(c_state):
            raise RuntimeError(f"Native NumPy oracle fell out of sync with Generator on {op}")
        # Cloning through the public bit-generator state also preserves cached uint32.
        clone = np.random.PCG64(0)
        clone.state = numpy.bit_generator.state
        rows.append({"output": trusted, "state": state, "cache": cache.fields(), "next_raw": str(clone.random_raw()),
                     "raw_words": raw_words(initial["state"], state["state"], initial["inc"])})
    return {"entropy": str(entropy), "tie": tie, "initial": initial, "rows": rows}


def suite():
    def raw(): return {"kind": "raw"}
    def uint(): return {"kind": "uint32"}
    def normal(loc=0.0, scale=1.0): return {"kind": "normal", "loc": float(loc).hex(), "scale": float(scale).hex()}
    def poisson(p): return {"kind": "poisson", "rate": float(p).hex()}
    def binom(n, p): return {"kind": "binomial", "n": n, "p": float(p).hex()}
    def vector(n, p): return {"kind": "binomial_vector", "n": n, "p": [float(x).hex() for x in p]}
    def direct(entropy, operations): return {"identity": {"source": "direct", "entropy": str(entropy)}, "operations": operations}

    cases = [direct(42, [op]) for op in [vector([0, 7, 7, 0], [.25, 0, 1, 1]), vector([0, 7, 0], [.25, 0, 1]),
        binom(60, .5), binom(61, .5), binom(100, .3), binom(100, math.nextafter(.3, 1.)),
        poisson(math.nextafter(10., 0.)), poisson(10.), poisson(0.), binom(7, 1.), binom(0, 1.), binom(7, 0.)]]
    cases.append(direct(42, [uint(), raw(), normal(-0.0, 0.0), uint(), binom(61, .5), binom(61, .5),
        binom(2, .75), binom(7, 1.), vector([0, 7, 20], [.5]), vector([41], [.0, .5, 1.]), poisson(1e8), normal(7, .125)]))
    for seed in (0, 1, (1 << 64) - 1, (1 << 128) - 1):
        cases.append(direct(seed, [raw(), uint(), raw(), uint(), vector([0, 1, 80, 200], [1, .5, .5, .99]), normal(), poisson(100.)]))
    generator = random.Random(6702201)
    for i in range(160):
        seed = generator.getrandbits(64) if i else (1 << 64) - 1
        if i % 2 == 0:
            identity = {"source": "world", "seed": seed, "stream": i % 3 + 1, "quarter": generator.getrandbits(64), "entity": generator.getrandbits(64)}
        else:
            identity = {"source": "direct", "entropy": str(generator.getrandbits(128))}
        counts = [generator.randrange(0, 60000) for _ in range(6)]
        probabilities = [generator.choice([.0, .001, .25, .5, .7, .95, 1.]) for _ in counts]
        operations = [raw(), uint(), normal(), vector(counts, probabilities), binom(7, 1.), uint(),
                      normal(-.25, .35), poisson(generator.choice([.1, 4.2, 9.99, 10., 100., 1e7, 1e14])),
                      binom(60, .5), binom(61, .5), binom(61, .5), normal()]
        cases.append({"identity": identity, "operations": operations})
    candidates = [seed for seed in range(20000) if (int(np.random.PCG64(seed).random_raw()) & 255) == 0]
    # Strip-zero tail is deliberately selected using independent NumPy outputs.
    tails = [seed for seed in candidates if abs(float(np.random.default_rng(seed).normal())) >= 3.654152885361009]
    if not tails:
        raise RuntimeError("targeted Ziggurat tail fixtures were not reached")
    cases.extend(direct(seed, [normal(), normal(), raw()]) for seed in tails)
    return cases, tails


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if sys.version_info[:3] != (3, 11, 2) or np.__version__ != "2.1.3":
        raise RuntimeError("this audit requires locked CPython 3.11.2 / NumPy 2.1.3")
    args.out.mkdir(parents=True, exist_ok=False)
    library, hashes = compile_cache_oracle(args.out)
    tests, tails = suite()
    source = args.out / "inputs.json"
    source.write_text(json.dumps(tests) + "\n")
    expected = [trial_reference(trial, library) for trial in tests]
    (args.out / "reference.json").write_text(json.dumps(expected, separators=(",", ":")) + "\n")
    proc = subprocess.run([str(args.binary.resolve()), "--rng", str(source)], capture_output=True)
    (args.out / "candidate.stderr").write_bytes(proc.stderr)
    (args.out / "candidate.jsonl").write_bytes(proc.stdout)
    proc.check_returncode()
    actual = [json.loads(line) for line in proc.stdout.splitlines()]
    for i, (reference, candidate) in enumerate(zip(expected, actual, strict=True)):
        if reference != candidate:
            (args.out / "first-difference.json").write_text(json.dumps({"trial_index": i, "trial": tests[i], "expected": reference, "actual": candidate}, indent=2))
            raise RuntimeError(f"first random protocol mismatch in trial {i}")
    report = {"trials": len(tests), "operations": sum(len(t["operations"]) for t in tests), "tail_seeds": tails,
              "result_state_full_binomial_cache_next_word_equal": True, **hashes}
    (args.out / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report))


if __name__ == "__main__":
    main()
