"""Build private N01 probe fixtures using the independently verified QA1 engine."""

import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path

import numpy as np


BASE_SEED = 2026120601
MASK64 = (1 << 64) - 1
SLOTS = 400
INPUT_MAGIC = int.from_bytes(b"HTMPROB1", "little")
OUTPUT_MAGIC = int.from_bytes(b"HTMRES01", "little")


def words(values):
    values = [int(value) for value in values]
    return struct.pack(f"<{len(values)}Q", *values)


def halves(value):
    return [value & MASK64, value >> 64]


class RecordedDraws:
    def __init__(self, generator, ages):
        self.generator = generator
        self.deaths = np.zeros_like(ages)
        self.nonempty = ages > 0

    def binomial(self, count, probabilities):
        result = self.generator.binomial(count, probabilities)
        self.deaths[self.nonempty] = result
        return result

    def poisson(self, rate):
        return self.generator.poisson(rate)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--qa1", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=False)
    sys.path.insert(0, str(args.qa1.resolve() / "research/reference-engine"))
    import engine

    config = engine.V01Config.from_registry(world_seed=BASE_SEED)
    world = engine.create_world_from_registry(config)
    cases = []

    def fixture(name, seed, quarter, entity, ages, kcal, crowd, rate, orders, available, *, direct_seed=None):
        draws = RecordedDraws(engine.derive_pcg64(seed, 2, quarter, entity), ages)
        aged, births, deaths = engine.advance_age_quarters_exact(ages, kcal, crowd, draws, config)
        assert int(ages.sum()) + births - deaths == int(aged.sum())

        entropy = engine.derive_seed_128(seed, 2, quarter, entity) if direct_seed is None else direct_seed
        generator = np.random.Generator(np.random.PCG64(entropy))
        before = generator.bit_generator.state["state"]
        raw = [int(generator.bit_generator.random_raw()) for _ in range(8)]
        count = int(generator.poisson(rate))
        after = generator.bit_generator.state["state"]
        assert before["inc"] == after["inc"]

        rate_bits = struct.unpack("<Q", struct.pack("<d", rate))[0]
        input_words = [INPUT_MAGIC, *halves(entropy), rate_bits, *ages, *draws.deaths, births, len(orders), available]
        for key, qty in orders.items():
            tie = engine.deterministic_tiebreak_key(seed, quarter, key)
            input_words.extend([key, qty, *struct.unpack(">QQ", tie)])
        cleared = engine.hamilton_integer_apportion(orders, available, seed, quarter)
        output_words = [OUTPUT_MAGIC, *halves(before["state"]), *halves(before["inc"]), *raw, count,
                        *halves(after["state"]), *aged, int(aged.sum()), *[cleared[key] for key in orders]]
        source = words(input_words)
        expected = words(output_words)
        (args.out / f"{name}.probe").write_bytes(source)
        (args.out / f"{name}.expected").write_bytes(expected)
        cases.append({"case": name, "source_sha256": hashlib.sha256(source).hexdigest(),
                      "expected_sha256": hashlib.sha256(expected).hexdigest(), "world_seed": str(seed),
                      "seed_input": "frozen_derived" if direct_seed is None else "direct_entropy_fixture",
                      "quarter": quarter, "entity": entity, "births_supplied": births, "deaths_supplied": deaths,
                      "poisson_trial_rate": rate, "poisson_trial_result": count, "orders": len(orders)})

    for i, settlement in enumerate(world.settlements):
        id_ = settlement.settlement_id
        fixture(f"registry-S{i + 1}", (BASE_SEED, 0, MASK64)[i % 3], i, id_, settlement.age_quarters,
                (1.0, .85, .2)[i % 3], (1.0, 1.3)[i % 2], (0, .1, 1, 2.75, 5, 9.999)[i],
                {103: 25, 102: 25, 101: 25}, 2)

    zero = np.zeros(SLOTS, dtype=np.int64)
    tail = zero.copy()
    tail[398], tail[399] = 37, 61
    fixture("empty", 0, 0, 0, zero, 0, 0, 0, {}, 0, direct_seed=0)
    fixture("open-oldest", MASK64, 400, 101, tail, 1, 1, 1.5, {101: 2, 102: 9}, 99)
    fixture("wide-clearing", MASK64, 2000, 102, tail, .5, 2, 9.95,
            {MASK64: (1 << 63) - 1, 0: (1 << 63) - 2, 314: (1 << 63) - 1}, (1 << 63) - 1,
            direct_seed=(1 << 128) - 1)
    fixture("zero-orders", 1, 0, 103, zero, 0, 0, .5, {101: 0, 105: 0}, 6)
    manifest = {"scope": "N01 isolated native kernel probe; not an official BENCH workload or save format",
                "numpy": np.__version__, "python": sys.version.split()[0], "cases": cases}
    (args.out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Generated {len(cases)} independent fixtures in {args.out}")


if __name__ == "__main__":
    main()
