"""Use the unchanged QA1 Python engine to audit a full native timeline, tick by tick."""

import argparse
import hashlib
import itertools
import json
import struct
import sys
from dataclasses import replace
from pathlib import Path

import numpy as np

from compare_random_v1 import raw_words


class CapturedRng:
    def __init__(self, generator, engine, seed, stream, quarter, entity):
        self.generator = generator
        self.entity = entity
        self.stream = stream
        self.identity = engine.derive_seed_128(seed, stream, quarter, entity)
        self.initial = generator.bit_generator.state["state"]["state"]

    def __getattr__(self, key):
        return getattr(self.generator, key)

    def record(self):
        state = self.generator.bit_generator.state
        end = state["state"]["state"]
        inc = state["state"]["inc"]
        return {"stream_id": self.stream, "settlement_id": self.entity, "seed_128": str(self.identity),
                "initial_state": str(self.initial), "inc": str(inc), "end_state": str(end),
                "raw_words": raw_words(self.initial, end, inc), "has_uint32": bool(state["has_uint32"]),
                "uinteger": state["uinteger"]}


def reference_iter(case, engine, branch, quarters):
    world, config = engine.deserialize_snapshot(json.dumps(case["initial_snapshot"]))
    frozen_step = engine.step_quarter
    frozen_age = engine.advance_age_quarters_exact
    frozen_rng = engine.derive_pcg64
    streams = []
    before_migration = {}
    summary = {}

    def capture_rng(seed, stream, quarter, entity):
        source = CapturedRng(frozen_rng(seed, stream, quarter, entity), engine, seed, stream, quarter, entity)
        streams.append(source)
        return source

    def capture_age(age, kcal, crowding, generator, config):
        result = frozen_age(age, kcal, crowding, generator, config)
        before_migration[generator.entity] = result[0].copy()
        return result

    def trace_return(frame, event, arg):
        if event == "return":
            local = frame.f_locals
            summary.update({key: local[source] for key, source in {
                "pop_before": "prev_pop", "pop_after": "next_pop", "births": "total_births", "deaths": "total_deaths",
                "grain_before_g": "prev_grain_g", "grain_after_g": "next_grain_g", "produced_g": "total_produced_g",
                "consumed_g": "total_consumed_g", "spoiled_g": "total_spoiled_g", "market_demand_g": "total_D_g",
                "market_supply_g": "total_S_g"}.items()})
        return trace_return

    def trace_step(frame, event, arg):
        if frame.f_code is frozen_step.__code__:
            frame.f_trace_lines = False
            return trace_return
        return None

    initial = {"tick": 0, "snapshot": json.loads(engine.serialize_snapshot(world, config)),
               "row": None, "ledgers": None, "rng": []}
    yield initial
    plan = {x["quarter"]: x["factor_granary_reserve"] for x in case["interventions"][branch]}
    weather = case["forced_climate_f64_hex"]
    weather = None if weather is None else float.fromhex(weather)

    engine.derive_pcg64 = capture_rng
    engine.advance_age_quarters_exact = capture_age
    try:
        for index in range(quarters):
            if index in plan:
                config = replace(config, factor_granary_reserve=plan[index])
            streams.clear()
            before_migration.clear()
            summary.clear()
            original_trace = sys.gettrace()
            sys.settrace(trace_step)
            try:
                row = frozen_step(world, config, forced_climate_w=weather)
            finally:
                sys.settrace(original_trace)
            net = sum(int(np.abs(s.age_quarters - before_migration[s.settlement_id]).sum()) for s in world.settlements)
            summary["migrations"] = net // 2
            summary["traded_g"] = min(summary["market_demand_g"], summary["market_supply_g"])
            yield {"tick": world.quarter_index, "snapshot": json.loads(engine.serialize_snapshot(world, config)), "row": row,
                   "ledgers": dict(summary), "rng": [stream.record() for stream in streams]}
    finally:
        engine.derive_pcg64 = frozen_rng
        engine.advance_age_quarters_exact = frozen_age


def first_difference(expected, actual, location):
    if type(expected) != type(actual):
        return {"field": location, "expected": expected, "actual": actual}
    if isinstance(expected, dict):
        for name in dict.fromkeys(list(expected) + list(actual)):
            if name not in expected or name not in actual:
                return {"field": location + "." + name, "expected": expected.get(name), "actual": actual.get(name)}
            diff = first_difference(expected[name], actual[name], location + "." + name)
            if diff:
                return diff
    elif isinstance(expected, list):
        if len(expected) != len(actual):
            return {"field": location + ".length", "expected": len(expected), "actual": len(actual)}
        for i, (left, right) in enumerate(zip(expected, actual)):
            diff = first_difference(left, right, f"{location}[{i}]")
            if diff:
                return diff
    elif isinstance(expected, float) and expected.hex() != actual.hex():
        return {"field": location, "expected": expected.hex(), "actual": actual.hex(),
                "absolute": abs(expected - actual)}
    elif expected != actual:
        delta = {"field": location, "expected": expected, "actual": actual}
        if isinstance(expected, str) and expected.lstrip("-").startswith("0x") and actual.lstrip("-").startswith("0x"):
            a, b = float.fromhex(expected), float.fromhex(actual)
            delta["absolute"] = abs(a - b)
            delta["relative"] = abs(a - b) / max(abs(a), abs(b)) if a or b else 0.0
            def ordered(value):
                bits, = struct.unpack("<Q", struct.pack("<d", value))
                return ~bits & ((1 << 64) - 1) if bits >> 63 else bits | (1 << 63)
            delta["ulp"] = abs(ordered(a) - ordered(b))
        return delta
    return None


def sha256_file(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--qa1", type=Path, required=True)
    parser.add_argument("--workload", type=Path, required=True)
    parser.add_argument("--native", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--branch", type=int, default=0)
    args = parser.parse_args()
    if sys.version_info[:3] != (3, 11, 2) or np.__version__ != "2.1.3":
        raise RuntimeError("requires pinned Python and NumPy")
    sys.path.insert(0, str(args.qa1 / "research/reference-engine"))
    import engine

    args.output.mkdir(parents=True, exist_ok=False)
    case = json.loads(args.workload.read_text())
    measure = {"ticks": 0, "streams": 0, "first_difference": None, "maximum_pop_error": 0, "maximum_grain_error_g": 0}
    oracle_path = args.output / "python-reference.jsonl"
    native = args.native / "timeline.jsonl"
    with oracle_path.open("w") as reference, native.open() as candidate:
        for tick, (ref, line) in enumerate(itertools.zip_longest(reference_iter(case, engine, args.branch, case["quarters"]), candidate)):
            if ref is None or line is None:
                measure["first_difference"] = {"tick": tick, "field": "timeline.length"}
                break
            reference.write(json.dumps(ref, ensure_ascii=True, separators=(",", ":")) + "\n")
            audit = json.loads(line)
            ref_s = ref["snapshot"]
            audit_s = audit["snapshot"]
            for name, expected, actual in [(field, ref[field], audit[field]) for field in ("tick", "row", "ledgers", "rng")] + [
                    (f"snapshot.{field}", ref_s[field], audit_s[field]) for field in ("config", "state", "ui_telemetry", "hashes")]:
                delta = first_difference(expected, actual, name)
                if delta:
                    measure["first_difference"] = {"tick": tick, **delta}
                    break
            if measure["first_difference"]:
                break
            measure["ticks"] += 1
            measure["streams"] += len(ref["rng"])
            measure["final_hashes"] = ref_s["hashes"]
            if ref["row"]:
                measure["maximum_pop_error"] = max(measure["maximum_pop_error"], abs(ref["row"]["pop_err"]))
                measure["maximum_grain_error_g"] = max(measure["maximum_grain_error_g"], abs(ref["row"]["grain_err_g"]))
    measure.update(workload_sha256=sha256_file(args.workload), native_timeline_sha256=sha256_file(native),
                   reference_timeline_sha256=sha256_file(oracle_path))
    (args.output / "report.json").write_text(json.dumps(measure, indent=2) + "\n")
    print(json.dumps(measure))
    return int(measure["first_difference"] is not None)


if __name__ == "__main__":
    raise SystemExit(main())
