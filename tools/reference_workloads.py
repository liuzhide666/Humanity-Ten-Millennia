"""Prepare N01 comparison workloads and compute an independent frozen Python oracle."""

import argparse
import copy
import csv
import hashlib
import json
import platform
import sys
import time
from dataclasses import replace
from pathlib import Path

import numpy as np


SEED = 2026120601
BASELINE = "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb"


def canonical(value):
    return (json.dumps(value, ensure_ascii=True, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode("ascii")


def synthetic(engine, starting, count):
    """Distinct workloads for testing scaling. The graph is observational metadata."""
    settlements = []
    for i in range(count):
        entry = copy.deepcopy(starting.settlements[i % len(starting.settlements)])
        entry.settlement_id = 10_000 + i
        entry.name = f"Engineering {i + 1:04}"
        hectares_scale = (16 + (7 * i + 3) % 11) / 20.0
        stock_scale = (14 + (11 * i + 2) % 13) / 20.0
        entry.arable_ha *= hectares_scale
        entry.cultivated_ha *= hectares_scale
        entry.forest_m3 *= hectares_scale
        entry.stone_deposit_kg *= hectares_scale
        entry.timber_m3 *= stock_scale
        entry.stone_kg *= stock_scale
        entry.tools_units *= stock_scale
        population = 100 + (53 * i + 17) % 141
        entry.age_quarters = engine.build_initial_age_pyramid(population)
        entry.grain_stock_g = entry.grain_stock_g * population // 200
        entry.granary_cap_g = entry.granary_cap_g * population // 200
        settlements.append(entry)

    def edge(i, offset):
        return tuple(sorted((settlements[i].settlement_id, settlements[(i + offset) % count].settlement_id)))

    links = sorted({edge(i, offset) for i in range(count) for offset in (1, 7)})
    return engine.WorldState(0, 1.0, settlements), links


def prepare(engine, cfg, qa1, out):
    out.mkdir(parents=True, exist_ok=False)
    rows = []
    starting = engine.create_world_from_registry(cfg)
    registry = qa1 / "packages/model-spec/v01_canonical_registry_v251.json"
    registry_sha = hashlib.sha256(registry.read_bytes()).hexdigest()

    def write(name, case, quarters, climate, state, branches, graph=None):
        entry = {"workload_identity": "HTM-N01-WORKLOAD-CANDIDATE-V1", "case": case, "world_seed": str(SEED),
                 "model_identity": cfg.model_identity, "registry_sha256": registry_sha, "rng_protocol": 1,
                 "quarters": quarters, "settlements": len(state.settlements), "worlds": len(branches),
                 "forced_climate_f64_hex": climate.hex() if climate is not None else None,
                 "observational_graph": graph, "interventions": branches,
                 "synthetic_engineering_scenario": graph is not None,
                 "initial_snapshot": json.loads(engine.serialize_snapshot(state, cfg))}
        data = canonical(entry)
        dest = out / (name + ".json")
        dest.write_bytes(data)
        rows.append({"file": dest.name, "sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)})

    write("bench-01-fixed", "BENCH-01", 12, 1.0, starting, [[]])
    write("bench-01-free", "BENCH-01", 12, None, starting, [[]])
    write("bench-02", "BENCH-02", 2000, None, starting, [[]])
    for count in (64, 256, 1024):
        state, links = synthetic(engine, starting, count)
        write(f"bench-03-n{count}", "BENCH-03", 400, None, state, [[]], links)
    branches = [[]] + [[{"quarter": quarter, "factor_granary_reserve": False}] for quarter in (0, 500, 1000)]
    for count in (2, 3, 4):
        write(f"bench-04-w{count}", "BENCH-04", 2000, None, starting, branches[:count])
    (out / "manifest.json").write_bytes(canonical({"workloads": rows, "qa1_commit": "9771183071bcfd264134fa59bbdff5cabff1a045",
                                                   "graph_use": "engineering topology only; frozen S5 does not read it"}))
    print(f"Frozen {len(rows)} draft workload descriptors in {out}")


def reference(engine, fixture, out):
    raw = fixture.read_bytes()
    data = json.loads(raw)
    climate = data["forced_climate_f64_hex"]
    climate = None if climate is None else float.fromhex(climate)
    out.mkdir(parents=True, exist_ok=False)
    details = []
    for i, events in enumerate(data["interventions"]):
        plan = {record["quarter"]: record["factor_granary_reserve"] for record in events}
        canonical_initial_state = json.dumps(data["initial_snapshot"], ensure_ascii=True)
        state, live_config = engine.deserialize_snapshot(canonical_initial_state)
        if len(state.settlements) != data["settlements"] or state.quarter_index != 0:
            raise ValueError("initial state differs from workload")
        small = data["quarters"] <= 12
        initial = engine.hash_full_snapshot(state, live_config)
        if small:
            (out / f"world-{i}-q0000.json").write_bytes(canonical(json.loads(canonical_initial_state)))
        summaries = []
        start = time.monotonic()
        for quarter in range(data["quarters"]):
            if quarter in plan:
                live_config = replace(live_config, factor_granary_reserve=plan[quarter])
            row = engine.step_quarter(state, live_config, forced_climate_w=climate)
            if row["quarter"] != quarter:
                raise ValueError("unexpected reference tick")
            summaries.append(row)
            if small:
                snapshot = json.loads(engine.serialize_snapshot(state, live_config))
                (out / f"world-{i}-q{quarter + 1:04}.json").write_bytes(canonical(snapshot))
        elapsed = time.monotonic() - start
        with (out / f"world-{i}-telemetry.csv").open("w", newline="", encoding="utf-8") as f:
            writer = csv.DictWriter(f, fieldnames=list(summaries[0]))
            writer.writeheader()
            writer.writerows(summaries)
        final = engine.hash_full_snapshot(state, live_config)
        if data["case"] in ("BENCH-02", "BENCH-04") and i == 0 and final["H_snapshot"] != BASELINE:
            raise ValueError("unintervened branch drifted from QA1")
        (out / f"world-{i}-final.json").write_bytes(canonical(json.loads(engine.serialize_snapshot(state, live_config))))
        details.append({"index": i, "initial": initial, "final": final, "population": state.total_pop, "grain_g": state.total_grain_g,
                        "max_pop_error": max(abs(r["pop_err"]) for r in summaries), "max_grain_error_g": max(abs(r["grain_err_g"]) for r in summaries),
                        "python_loop_seconds": elapsed, "events": events})
    assert len(details) == data["worlds"]
    result = {"scope": "independent Python oracle, not a native candidate timing result", "case": data["case"],
              "fixture_sha256": hashlib.sha256(raw).hexdigest(), "host": platform.platform(), "python": sys.version.split()[0],
              "numpy": np.__version__, "settlements": data["settlements"], "quarters": data["quarters"], "worlds": details}
    (out / "report.json").write_bytes(canonical(result))
    print(f"{fixture.stem}: {[row['population'] for row in details]}, no conservation errors")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--qa1", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--input", type=Path)
    args = parser.parse_args()
    sys.path.insert(0, str(args.qa1.resolve() / "research/reference-engine"))
    import engine

    if args.input:
        reference(engine, args.input, args.out)
    else:
        prepare(engine, engine.V01Config.from_registry(world_seed=SEED), args.qa1, args.out)


if __name__ == "__main__":
    main()
