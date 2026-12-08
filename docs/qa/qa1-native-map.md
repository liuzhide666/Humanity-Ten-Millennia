# QA1 科学及载体测试映射

冻结源为 DEC-0009 / MODEL V2.5.1 / QA1。原 Python 套件 26 项与 QA-H1 交接 33 项分别复跑。原生各用例在 Debug 与 Release 主套件或冻结载体专用运行中核对，详见执行回执与原始日志。

| ID | 冻结 Python 测试 | 原生入口 | 边界 |
| --- | --- | --- | --- |
| QA1-01 | `test_suite.py::test_01_build_labor_no_double_counting` | `civ-core/src/qa1_cases.rs::qa1_01_build_labor_budget` | 同语义边界 |
| QA1-02 | `test_suite.py::test_02_zero_food_extreme_mortality_physiology` | `civ-core/src/qa1_cases.rs::qa1_02_starvation_conserves_population` | 饥饿与守恒，保留参考拥挤倍率 |
| QA1-03 | `test_suite.py::test_03_zero_pop_zero_labor_exact_zero` | `civ-core/src/qa1_cases.rs::qa1_03_empty_cohorts_and_grain_stay_zero` | 同语义边界 |
| QA1-04 | `test_suite.py::test_04_zero_raw_materials_zero_tools` | `civ-core/src/qa1_cases.rs::qa1_04_no_tools_without_raw_materials` | 同语义边界 |
| QA1-05 | `test_suite.py::test_05_crop_cycle_requires_spring_sowing` | `civ-core/src/qa1_cases.rs::qa1_05_crop_cycle_requires_sowing` | 同语义边界 |
| QA1-06 | `test_suite.py::test_06_granary_at_max_cap_no_waste` | `civ-core/src/qa1_cases.rs::qa1_06_full_granary_does_not_consume_building_materials` | 同语义边界 |
| QA1-07 | `test_suite.py::test_07_config_change_alters_HM_and_Hsnapshot` | `civ-core/src/qa1_cases.rs::qa1_07_model_change_is_visible_in_hashes` | 同语义边界 |
| QA1-08 | `test_suite.py::test_08_full_snapshot_save_load_restores_config_and_ui_telemetry` | `civ-core/src/qa1_cases.rs::qa1_08_snapshot_roundtrip_preserves_config_and_view_telemetry` | 科学与遥测编码。原 Web 存档外层由 Python 验证 |
| QA1-09 | `test_suite.py::test_09_nonlinear_institutional_coexistence` | `civ-core/src/qa1_cases.rs::qa1_09_institutional_coexistence` | 同语义边界 |
| QA1-10 | `test_suite.py::test_10_age_399_minimal_counterexample` | `civ-core/src/qa1_cases.rs::qa1_10_open_age_slot_399` | 同语义边界 |
| QA1-11 | `test_suite.py::test_11_two_tier_granary_40k_35k` | `civ-core/src/qa1_cases.rs::qa1_11_two_tier_granary_keeps_an_integer_ledger` | 同语义边界 |
| QA1-12 | `test_suite.py::test_12_rng_no_xor_collision_and_uint64_guard` | `civ-core/src/qa1_cases.rs::qa1_12_rng_no_xor_alias_and_uint64_bound` | 端到端拒绝超界另有入口测试 |
| QA1-13 | `test_suite.py::test_13_integer_clearing_and_multi_order` | `civ-core/src/qa1_cases.rs::qa1_13_integer_clearing_aggregated_orders_and_permutation` | 原生每实体一张订单，验证合并后的参考配额 |
| QA1-14 | `test_suite.py::test_14_permutation_invariance_6_settlements` | `civ-core/src/qa1_cases.rs::qa1_14_permutation_invariance_for_reference_scenario_hashes` | 比较快照哈希。工作负载入口维持冻结顺序 |
| QA1-15 | `test_suite.py::test_15_extreme_drought_conservation` | `civ-core/src/qa1_cases.rs::qa1_15_extreme_drought_conservation` | 同语义边界 |
| QA1-16 | `test_suite.py::test_16_factorial_factors_independent` | `civ-core/src/qa1_cases.rs::qa1_16_factorial_factors_independent_inside_core` | 底层研究测试，玩家入参无任意覆盖权 |
| QA1-17 | `test_suite.py::test_17_save_schema_strict_validation_rules` | `civ-protocol/tests/qa1_snapshot.rs::qa1_17_missing_or_empty_core_and_oversize_seed_are_invalid` | 原生快照语义与超界种子，原 Web Schema 单独复验 |
| QA1-18 | `test_suite.py::test_18_d1_sql_constraints_reject_all_3_qa_counterexamples` | `civ-storage/tests/qa1_carriers.rs::qa1_18_d1_rejects_revision_storage_and_owner_counterexamples` | 还原 QA1 后用 Rust SQLite 执行原冻结 D1 三反例 |
| QA1-19 | `test_suite.py::test_19_cross_carrier_registry_sqlite_labor_sum_exact_100pct` | `civ-storage/tests/qa1_carriers.rs::qa1_19_labor_carriers_sum_to_100_percent` | 冻结数据库只读合计与 Rust 注册表创世合计 |
| QA1-20 | `test_handoff_qa.py::test_real_serialized_envelope` | `civ-protocol/tests/qa1_snapshot.rs::qa1_20_real_native_snapshot_envelope` | 原生快照。Web V1 外层仍由原 Python 验证 |
| QA1-21 | `test_handoff_qa.py::test_missing_core_state` | `civ-protocol/tests/qa1_snapshot.rs::qa1_21_missing_core_stock` | 同语义边界 |
| QA1-22 | `test_handoff_qa.py::test_invalid_resource_float` | `civ-protocol/tests/qa1_snapshot.rs::qa1_22_invalid_resource_encoding` | 同语义边界 |
| QA1-23 | `test_handoff_qa.py::test_missing_config` | `civ-protocol/tests/qa1_snapshot.rs::qa1_23_missing_config_field` | 同语义边界 |
| QA1-24 | `test_handoff_qa.py::test_bad_telemetry` | `civ-protocol/tests/qa1_snapshot.rs::qa1_24_negative_telemetry_is_rejected_even_with_matching_core_hash` | 同语义边界 |
| QA1-25 | `test_handoff_qa.py::test_invalid_seed` | `civ-protocol/tests/qa1_snapshot.rs::qa1_25_uint64_seed_overflow` | 同语义边界 |
| QA1-26 | `test_handoff_qa.py::test_tampered_core_hash` | `civ-protocol/tests/qa1_snapshot.rs::qa1_26_tampered_core_hash` | 同语义边界 |
