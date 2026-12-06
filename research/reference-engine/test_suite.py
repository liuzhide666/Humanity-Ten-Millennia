#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
《文明纪元：人类万年史》MODEL V2.5.1 (DEC-0009) 19 项自动化单元测试与 QA 反例回归套件
支持直接从仓库根目录运行:
  python3 -m unittest discover -s research/reference-engine -p "test_suite.py" -v
"""

import json
import os
import re
import sqlite3
import sys
import unittest
import numpy as np

# 修复 QA-V25-02: 确保无论从仓库根目录还是脚本目录运行均可正确导入 engine
_THIS_DIR = os.path.dirname(os.path.abspath(__file__))
_REPO_ROOT = os.path.normpath(os.path.join(_THIS_DIR, "..", ".."))
if _THIS_DIR not in sys.path:
    sys.path.insert(0, _THIS_DIR)

from engine import (
    V01Config,
    LaborAllocation,
    derive_seed_128,
    apply_two_tier_granary_spoilage,
    clear_market_integer,
    advance_age_quarters_exact,
    create_world_from_registry,
    hash_full_snapshot,
    serialize_snapshot,
    deserialize_snapshot,
    step_quarter,
)


class TestV251EngineeringHandoff(unittest.TestCase):
    def test_01_build_labor_no_double_counting(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        for s in w.settlements:
            s.grain_stock_g = s.granary_cap_g
        step_quarter(w, cfg, forced_climate_w=1.0)
        for s in w.settlements:
            l_const, l_log, l_quarry = s.last_build_split
            self.assertGreater(l_const, 0.0)
            L_avail = float(s.age_quarters[cfg.work_slot_lo:cfg.work_slot_hi].sum())
            self.assertLessEqual(l_const + l_log + l_quarry, L_avail * 0.30)

    def test_02_zero_food_extreme_mortality_physiology(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        ages = np.zeros(400, dtype=np.int64)
        ages[100] = 1000
        nxt, births, deaths = advance_age_quarters_exact(ages, 0.0, 0.5, np.random.default_rng(42), cfg)
        self.assertEqual(births, 0)
        self.assertGreater(deaths, 850)
        self.assertEqual(int(nxt.sum()), 1000 - deaths)

    def test_03_zero_pop_zero_labor_exact_zero(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        for s in w.settlements:
            s.age_quarters = np.zeros(400, dtype=np.int64)
            s.grain_stock_g = 0
        for _ in range(4):
            t = step_quarter(w, cfg, forced_climate_w=1.0)
            self.assertEqual((t["total_pop"], t["total_grain_kg"], t["pop_err"], t["grain_err_g"]), (0, 0.0, 0, 0))

    def test_04_zero_raw_materials_zero_tools(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        for s in w.settlements:
            s.tools_units = s.timber_m3 = s.stone_kg = s.stone_deposit_kg = s.forest_m3 = 0.0
        step_quarter(w, cfg, forced_climate_w=1.0)
        for s in w.settlements:
            self.assertEqual(s.tools_units, 0.0)

    def test_05_crop_cycle_requires_spring_sowing(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        for s in w.settlements:
            s.grain_stock_g = 0
            s.labor_alloc = LaborAllocation(0.0, 0.40, 0.20, 0.20, 0.10, 0.10)
        step_quarter(w, cfg, forced_climate_w=1.0)
        for s in w.settlements:
            s.labor_alloc = LaborAllocation(0.0, 0.40, 0.20, 0.20, 0.10, 0.10)
        step_quarter(w, cfg, forced_climate_w=1.0)
        for s in w.settlements:
            s.labor_alloc = LaborAllocation(0.80, 0.05, 0.05, 0.05, 0.03, 0.02)
        self.assertEqual(step_quarter(w, cfg, forced_climate_w=1.0)["total_grain_kg"], 0.0)

    def test_06_granary_at_max_cap_no_waste(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        s0 = w.settlements[0]
        s0.granary_cap_g = cfg.granary_max_cap_g
        s0.grain_stock_g = cfg.granary_max_cap_g
        s0.forest_m3 = s0.stone_deposit_kg = 0.0
        s0.timber_m3, s0.stone_kg = 100.0, 5000.0
        s0.labor_alloc = LaborAllocation(0.40, 0.10, 0.0, 0.40, 0.05, 0.05)
        step_quarter(w, cfg, forced_climate_w=1.0)
        self.assertEqual((s0.timber_m3, s0.stone_kg), (100.0, 5000.0))

    def test_07_config_change_alters_HM_and_Hsnapshot(self):
        cfgA = V01Config.from_registry(world_seed=2026120601, grain_yield_base_kg_ha_yr=560.0)
        cfgB = V01Config.from_registry(world_seed=2026120601, grain_yield_base_kg_ha_yr=900.0)
        hA = hash_full_snapshot(create_world_from_registry(cfgA), cfgA)
        hB = hash_full_snapshot(create_world_from_registry(cfgB), cfgB)
        self.assertEqual(hA["H_X"], hB["H_X"])
        self.assertNotEqual(hA["H_M"], hB["H_M"])
        self.assertNotEqual(hA["H_snapshot"], hB["H_snapshot"])

    def test_08_full_snapshot_save_load_restores_config_and_ui_telemetry(self):
        """QA-V25-10: 存档恢复不仅逐比特复现核心演化，且零丢失恢复 last_births/last_deaths/last_build_split/kcal."""
        cfg_mod = V01Config.from_registry(world_seed=2026120601, grain_yield_base_kg_ha_yr=740.0)
        w = create_world_from_registry(cfg_mod)
        for _ in range(10):
            step_quarter(w, cfg_mod)
        s0_before = (w.settlements[0].last_births, w.settlements[0].last_deaths, w.settlements[0].last_build_split, w.settlements[0].kcal_intake_per_cap_day)
        w_res, cfg_res = deserialize_snapshot(serialize_snapshot(w, cfg_mod))
        s0_after = (w_res.settlements[0].last_births, w_res.settlements[0].last_deaths, w_res.settlements[0].last_build_split, w_res.settlements[0].kcal_intake_per_cap_day)
        self.assertEqual(s0_before, s0_after, "读档后 UI 历史遥测信息发生丢失!")
        self.assertEqual(cfg_res.grain_yield_base_kg_ha_yr, 740.0)

    def test_09_nonlinear_institutional_coexistence(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        for _ in range(600):
            step_quarter(w, cfg)
        self.assertGreaterEqual(len(set(s.inst.archetype_label() for s in w.settlements)), 2)

    def test_10_age_399_minimal_counterexample(self):
        cfg = V01Config.from_registry(fert_nat_yr=0.0, open_399_mu_yr=0.0)
        ages = np.zeros(400, dtype=np.int64)
        ages[399] = 1
        nxt, b, d = advance_age_quarters_exact(ages, 1.0, 0.5, np.random.default_rng(1), cfg)
        self.assertEqual((b, d, int(nxt.sum()), int(nxt[399])), (0, 0, 1, 1))

    def test_11_two_tier_granary_40k_35k(self):
        cfg = V01Config.from_registry()
        ret_g, sp_g = apply_two_tier_granary_spoilage(40_000_000, 35_000_000, cfg.spoilage_in_q, cfg.spoilage_over_q)
        self.assertEqual(ret_g + sp_g, 40_000_000)
        self.assertAlmostEqual(ret_g / 1000.0, 38552.30, delta=0.5)

    def test_12_rng_no_xor_collision_and_uint64_guard(self):
        """QA-V25-04: 拒绝超过 2^64-1 的非法 world_seed (如 99999999999999999999)."""
        self.assertNotEqual(derive_seed_128(123456789, 2, 0, 0), derive_seed_128(123456789, 2, 1, 1 << 24))
        with self.assertRaises(ValueError):
            derive_seed_128(99999999999999999999, 1, 0, 101)

    def test_13_integer_clearing_and_multi_order(self):
        buys = [(101, 500), (101, 500), (102, 1000), (103, 1000)]
        sells = [(201, 1000)]
        b1, s1, D1, S1 = clear_market_integer(buys, sells, 999, 5)
        b2, s2, _, _ = clear_market_integer(list(reversed(buys)), sells, 999, 5)
        self.assertEqual((D1, S1, sorted(b1.values()), b1, s1), (3000, 1000, [333, 333, 334], b2, s2))

    def test_14_permutation_invariance_6_settlements(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w1 = create_world_from_registry(cfg)
        w2 = create_world_from_registry(cfg)
        w2.settlements = list(reversed(w2.settlements))
        for _ in range(160):
            step_quarter(w1, cfg)
            step_quarter(w2, cfg)
        self.assertEqual(hash_full_snapshot(w1, cfg), hash_full_snapshot(w2, cfg))

    def test_15_extreme_drought_conservation(self):
        cfg = V01Config.from_registry(world_seed=2026120601)
        w = create_world_from_registry(cfg)
        for q in range(120):
            t = step_quarter(w, cfg, forced_climate_w=(0.25 if 40 <= q < 48 else None))
            self.assertEqual((t["pop_err"], t["grain_err_g"]), (0, 0))

    def test_16_factorial_factors_independent(self):
        res = {}
        for g_on in (False, True):
            for c_on in (False, True):
                cfg = V01Config.from_registry(world_seed=2026120601, factor_granary_reserve=g_on, factor_org_coord_bonus=c_on)
                w = create_world_from_registry(cfg)
                for _ in range(80):
                    step_quarter(w, cfg)
                res[(g_on, c_on)] = w.total_grain_g
        self.assertNotEqual(res[(False, False)], res[(True, False)])
        self.assertNotEqual(res[(False, False)], res[(False, True)])

    def test_17_save_schema_strict_validation_rules(self):
        """QA-V25-04: 校验 save_schema_v1.json 明确拒绝空 config/空 state 及 99999999999999999999 越界种子."""
        schema_path = os.path.join(_REPO_ROOT, "packages", "protocol", "save_schema_v1.json")
        with open(schema_path, encoding="utf-8") as f:
            schema = json.load(f)
        # 1. config 和 state 必须声明非空 required 字段
        self.assertGreater(len(schema["properties"]["config"].get("required", [])), 5)
        self.assertEqual(schema["properties"]["state"].get("required"), ["quarter_index", "grain_scarcity_index", "settlements"])
        self.assertEqual(schema["properties"]["state"]["properties"]["settlements"].get("minItems"), 1)
        # 2. worldSeed 正则必须拒绝 99999999999999999999 但接受 18446744073709551615
        pat = schema["properties"]["worldSeed"]["pattern"]
        self.assertIsNotNone(re.fullmatch(pat, "18446744073709551615"))
        self.assertIsNotNone(re.fullmatch(pat, "2026120601"))
        self.assertIsNone(re.fullmatch(pat, "18446744073709551616"))
        self.assertIsNone(re.fullmatch(pat, "99999999999999999999"))

    def test_18_d1_sql_constraints_reject_all_3_qa_counterexamples(self):
        """QA-V25-05: 在真实启用外键的 SQLite 中执行 0001_init_d1_schema.sql，全部 3 项 QA 违规写入必须被数据库硬拒绝!"""
        sql_path = os.path.join(_REPO_ROOT, "database", "migrations", "0001_init_d1_schema.sql")
        conn = sqlite3.connect(":memory:")
        conn.execute("PRAGMA foreign_keys = ON")
        with open(sql_path, encoding="utf-8") as f:
            conn.executescript(f.read())
        conn.execute("INSERT INTO users (user_id) VALUES ('u1'), ('u2')")
        conn.execute("""
            INSERT INTO worlds (world_id, owner_user_id, title, game_version, engine_version, model_version,
              save_schema_version, world_seed, current_tick, current_revision, model_config_hash, data_pack_hash,
              world_state_hash, snapshot_hash, payload_storage, payload_json, r2_object_key)
            VALUES ('w1','u1','T','0.1.0','0.1.0','2.5.1',1,'123',0,1,'a','b','c','d','D1_INLINE','{}',NULL)
        """)
        # 反例 1: 修订号为 -1 必须失败
        with self.assertRaises(sqlite3.IntegrityError):
            conn.execute("""
                INSERT INTO worlds (world_id, owner_user_id, title, game_version, engine_version, model_version,
                  save_schema_version, world_seed, current_tick, current_revision, model_config_hash, data_pack_hash,
                  world_state_hash, snapshot_hash, payload_storage, payload_json, r2_object_key)
                VALUES ('w2','u1','T','0.1.0','0.1.0','2.5.1',1,'123',0,-1,'a','b','c','d','D1_INLINE','{}',NULL)
            """)
        # 反例 2: R2_OBJECT 但 r2_object_key 为 NULL 必须失败
        with self.assertRaises(sqlite3.IntegrityError):
            conn.execute("""
                INSERT INTO worlds (world_id, owner_user_id, title, game_version, engine_version, model_version,
                  save_schema_version, world_seed, current_tick, current_revision, model_config_hash, data_pack_hash,
                  world_state_hash, snapshot_hash, payload_storage, payload_json, r2_object_key)
                VALUES ('w3','u1','T','0.1.0','0.1.0','2.5.1',1,'123',0,1,'a','b','c','d','R2_OBJECT',NULL,NULL)
            """)
        # 反例 3: 冲突分支所有者 u2 与原世界所有者 u1 不一致必须失败
        with self.assertRaises(sqlite3.IntegrityError):
            conn.execute("""
                INSERT INTO world_conflict_branches (branch_id, source_world_id, owner_user_id, base_revision, client_snapshot_hash, payload_json)
                VALUES ('b1','w1','u2',1,'h','{}')
            """)
        conn.close()

    def test_19_cross_carrier_registry_sqlite_labor_sum_exact_100pct(self):
        """QA-V24-03: 数据库 v01_seed_calibration 初始劳动比例之和必须严格等于 1.00 (100%) 并与注册表一致!"""
        db_path = os.path.join(_REPO_ROOT, "database", "humanity_ten_millennia_db_v2.5.1.sqlite")
        conn = sqlite3.connect(db_path)
        rows = dict(conn.execute("SELECT item_id, baseline_value FROM v01_seed_calibration WHERE item_id LIKE 'V01_RATIO_OCC_%'").fetchall())
        conn.close()
        total = round(sum(rows.values()), 6)
        self.assertEqual(total, 1.0, f"数据库劳动比例合计为 {total*100:.1f}%, 非 100%!")


if __name__ == "__main__":
    unittest.main(verbosity=2)
