#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
《文明纪元：人类万年史》MODEL V2.5.1 (DEC-0009) 实验与跨引擎测试向量生成器
支持从仓库根目录直接执行: python3 research/reference-engine/run_experiments.py
"""

import csv
import json
import os
import sys
import platform
import numpy as np

_THIS_DIR = os.path.dirname(os.path.abspath(__file__))
if _THIS_DIR not in sys.path:
    sys.path.insert(0, _THIS_DIR)

from engine import (
    V01Config,
    derive_seed_128,
    apply_two_tier_granary_spoilage,
    clear_market_integer,
    create_world_from_registry,
    hash_full_snapshot,
    step_quarter,
)

OUT_DIR = os.path.normpath(os.path.join(_THIS_DIR, "..", "experiments"))
os.makedirs(OUT_DIR, exist_ok=True)


def generate_cross_engine_test_vectors():
    cfg = V01Config.from_registry(world_seed=2026120601)
    rng_vecs = [
        {"world_seed": 2026120601, "stream_id": 1, "quarter_index": 0, "entity_stable_id": 101},
        {"world_seed": 123456789, "stream_id": 2, "quarter_index": 0, "entity_stable_id": 0},
        {"world_seed": 123456789, "stream_id": 2, "quarter_index": 1, "entity_stable_id": 1 << 24},
    ]
    for v in rng_vecs:
        v["seed_128_hex"] = hex(derive_seed_128(v["world_seed"], v["stream_id"], v["quarter_index"], v["entity_stable_id"]))

    ret_g, sp_g = apply_two_tier_granary_spoilage(40_000_000, 35_000_000, cfg.spoilage_in_q, cfg.spoilage_over_q)
    b_map, s_map, D_g, S_g = clear_market_integer([(101, 500), (101, 500), (102, 1000), (103, 1000)], [(201, 1000)], 999, 5)

    w = create_world_from_registry(cfg)
    init_hashes = hash_full_snapshot(w, cfg)
    traj = [step_quarter(w, cfg, forced_climate_w=1.0) for _ in range(12)]
    q12_hashes = hash_full_snapshot(w, cfg)

    vectors = {
        "model_identity": cfg.model_identity,
        "registry_version": cfg.registry_version,
        "rng_vectors_blake2b_16B": rng_vecs,
        "granary_40k_35k_exact_g": {"retained_g": ret_g, "spoiled_g": sp_g},
        "hamilton_clearing_3b_1s_g": {"total_D_g": D_g, "total_S_g": S_g, "bought_by_id": b_map, "sold_by_id": s_map},
        "deterministic_12q_fixed_climate_1_0": {
            "initial_hashes": init_hashes,
            "q12_hashes": q12_hashes,
            "quarters": traj,
        },
    }
    with open(os.path.join(OUT_DIR, "cross_engine_test_vectors_v251.json"), "w", encoding="utf-8") as f:
        json.dump(vectors, f, ensure_ascii=False, indent=2)
    return vectors


def run_500yr_baseline():
    cfg = V01Config.from_registry(world_seed=2026120601)
    w = create_world_from_registry(cfg)
    init_hashes = hash_full_snapshot(w, cfg)
    init_pop = w.total_pop
    rows = [step_quarter(w, cfg) for _ in range(2000)]
    final_hashes = hash_full_snapshot(w, cfg)

    with open(os.path.join(OUT_DIR, "telemetry_500yr_baseline_v251.csv"), "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        writer.writeheader()
        writer.writerows(rows)

    w_rev = create_world_from_registry(cfg)
    w_rev.settlements = list(reversed(w_rev.settlements))
    for _ in range(2000):
        step_quarter(w_rev, cfg)
    rev_hashes = hash_full_snapshot(w_rev, cfg)

    arch = {}
    for s in w.settlements:
        lbl = s.inst.archetype_label()
        arch[lbl] = arch.get(lbl, 0) + 1

    cagr = ((w.total_pop / init_pop) ** (1.0 / 500.0) - 1.0) * 100.0
    rep = {
        "experiment": "V251_500yr_6settlement_unified_accounts_baseline",
        "model_identity": cfg.model_identity,
        "python_version": sys.version.split()[0],
        "numpy_version": np.__version__,
        "platform": platform.platform(),
        "initial_total_pop": init_pop,
        "final_total_pop": w.total_pop,
        "annualized_pop_growth_pct": round(cagr, 4),
        "pop_weighted_mean_kcal_day": round(float(np.mean([r["pop_weighted_kcal_day"] for r in rows])), 2),
        "zero_grain_quarters_pct": round(sum(1 for r in rows if r["total_grain_kg"] <= 0.0) / 2000.0 * 100.0, 2),
        "final_institutional_archetypes": arch,
        "max_pop_err": max(abs(r["pop_err"]) for r in rows),
        "max_grain_err_g": max(abs(r["grain_err_g"]) for r in rows),
        "initial_hashes": init_hashes,
        "final_hashes": final_hashes,
        "permutation_invariant_500yr": (final_hashes == rev_hashes),
    }
    with open(os.path.join(OUT_DIR, "report_500yr_baseline_v251.json"), "w", encoding="utf-8") as f:
        json.dump(rep, f, ensure_ascii=False, indent=2)
    return rep


if __name__ == "__main__":
    vecs = generate_cross_engine_test_vectors()
    rep = run_500yr_baseline()
    print(json.dumps({"baseline_500yr_v251": rep, "q12_H_snapshot": vecs["deterministic_12q_fixed_climate_1_0"]["q12_hashes"]["H_snapshot"]}, ensure_ascii=False, indent=2))
