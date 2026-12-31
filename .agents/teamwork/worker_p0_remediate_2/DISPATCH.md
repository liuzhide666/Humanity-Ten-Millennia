## 2026-12-31T00:14:26Z
You are `worker_p0_remediate_2`, executing **Phase 0 Iteration 3 Surgical Rust Remediation** on `feat/v4-china-feudal` (starting from HEAD `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`).

Required fixes:
1. [High] `world_bridge.rs:1301-1304` — `v2_causal_load(slot)` fail closed if `v3_cmd_log` has entries after loaded checkpoint's `quarter` (or `head_quarter > env.quarter`).
2. [High] `world_bridge.rs:1176-1203` — `save_strategy_to_vault` check latest checkpoint's `seed` whenever ANY existing checkpoint exists in `world_id`.
3. [Medium] `world_bridge.rs:1191-1226` — reject saving a `Conflict` `Snapshot` when `world.quarter_index < head_quarter`.
4. [Medium] `river_compact.rs:70-95, 211-231` — include `unit_price`, `due_q`, `from_site`, `to_site`, `priority_tier` in `expected_tally_hash()`, and assert `delivered_qty.saturating_add(lost_qty) <= contracted_qty` (and `lost_qty >= 0`).
5. [Medium] `save_v3.rs:255-284` — reject `fork_timeline` if `new_world_id` already has ANY rows in `v3_meta`, `v3_checkpoints`, `v3_pinned_refs`, OR `v3_cmd_log`.
6. [Medium] `save_v3.rs:550-605` — `load_cmd_log_from_quarter(w, 0)` reject a deleted leading row `seq=1`.
7. [Low] `save_v3.rs:376-380` — `inspect_full` assert `raw_len >= 0 && payload.len() as i64 == raw_len` (and verify any loader also checks it).
8. [Low] `river_compact.rs:892-938` — canonicalize `(start, goal) = (from_site.min(to_site), from_site.max(to_site))` in `topology_has_river_crossing`.
9. Optional 2-line safety: check `priority_tier == 0`, and wrap `append_cmd_log` + `record_head_quarter` inside one SQLite transaction in `save_v3.rs` (`append_cmd_log_and_head`) if clean and minimal.

Allowed files:
- `crates/civ-gdext/src/world_bridge.rs`
- `crates/civ-storage/src/save_v3.rs`
- `crates/civ-gameplay-proto/src/river_compact.rs`
- `crates/civ-gameplay-proto/tests/p0_river_compact.rs`
- `crates/civ-gameplay-proto/tests/p0_save_resume.rs`
