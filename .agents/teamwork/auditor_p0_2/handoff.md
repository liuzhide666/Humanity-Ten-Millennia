# Forensic Audit Report — Phase 0 Iteration 2 Remediation (`auditor_p0_2`)

## Forensic Audit Report

**Work Product**: `feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` (remediation diff `c0a2dd2..fe7b13d1` & frozen boundaries `734c0766..fe7b13d1`)
**Profile**: General Project (strict frozen-contract & anti-cheat constraints from `ORIGINAL_REQUEST.md`)
**Audit Type**: Intermediate Milestone Audit (Phase 0 Iteration 2 Verification Wave)
**Verdict**: **CLEAN** *(0 integrity violations; 2 minor non-blocking hardening caveats noted)*

### Audit Scope (`<audit_paths>`)
All 16 files modified in `c0a2dd2..fe7b13d1`:
- `.github/workflows/v3-release.yml`
- `crates/civ-gameplay-proto/src/{ai_empires,causal_world,river_compact,river_works}.rs`
- `crates/civ-gameplay-proto/tests/{p0_ledger_conservation,p0_river_compact,p0_save_resume}.rs`
- `crates/civ-gdext/src/world_bridge.rs`
- `crates/civ-storage/src/save_v3.rs`
- `godot-pre/view/{atlas,map_orders,time_scale_control}.gd`
- `tools/{convert_v3_models_to_glb,generate_v2_assets,river_ci_client}.py`

Plus frozen boundary verification over `734c0766..fe7b13d1` (`crates/civ-core/`, `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `godot-pre/assets/packs/valley_012/`, `Cargo.toml`, `Cargo.lock`).

### Phase Results
- **Frozen Paths & `Cargo.toml`/`Cargo.lock` Zero-Diff (`734c0766..fe7b13d1`)**: **PASS** — empty diff; `19` GLBs intact in `godot-pre/assets/packs/valley_012/models/`.
- **`WelcomeV2Millennia` Node Preservation**: **PASS** — `godot-pre/view/atlas.gd:1264` preserves `v2_btn.name = "WelcomeV2Millennia"`.
- **Module Dependency Graph**: **PASS** — `python3 -B tools/check_module_graph.py` exit `0` (exact 8-crate graph).
- **`#[allow]` / `#![allow]` Count**: **PASS** — exact pre-existing `2` code hits (`crates/civ-core/src/ziggurat.rs:3`, `crates/civ-gameplay-proto/src/ai_planner.rs:331`); `0` new (2 docstring mentions only).
- **`HashMap` / `HashSet` Count**: **PASS** — exact pre-existing `2` code hits (`crates/civ-core/src/recording.rs:381`, `crates/civ-protocol/src/model.rs:3,458`); `0` new (2 docstring mentions only).
- **Whitespace, Secrets, Untracked & Pre-Populated Artifacts**: **PASS** — `git diff --check 734c0766..fe7b13d1` clean; secret scan `NO_SECRETS_FOUND`; `git status --short` shows only `?? .agents/` and `?? PROJECT.md`; `find -H` artifact scans clean (exit `0`, empty output).
- **Anti-Cheat / Authenticity Audit (`c0a2dd2..fe7b13d1`)**: **PASS** — every remediation item and regression test contains genuine production logic and non-tautological assertions with zero hardcoded test branches, zero dummy returns, zero silent error swallowing, and zero fake padding bytes.
- **Python Validator & Asset Re-Checks**: **PASS** — `convert_v3_models_to_glb.py --validate-only` exit `0` (`VALIDATE_ONLY_OK 12 GLBs (14058 verts, 4686 tris, 519096 B)`); `river_ci_client.py` `BAD`/`strip_ansi` verified (`CI_REGEX_VERIFY_OK bad=11 benign=3`); `generate_v2_assets.py` `np.ceil` roughness floor verified across all 14 `BIOME_TEXTURES` (`ROUGHNESS_CHECK biomes=14 total_below=0`).
- **Target-Scoped Verification Run (`cargo test -p civ-protocol -p civ-storage -p civ-gdext --locked --release --offline`)**: **PASS** — exit `0`, **44 passed, 0 failed, 2 pre-existing ignored** (`qa1_18`, `qa1_19` requiring `QA1_ROOT`).

---

## 1. Observation

1. **Git state, frozen boundaries & policy scans**:
   - Branch: `feat/v4-china-feudal`, HEAD: `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`.
   - `git diff --stat c0a2dd2..fe7b13d1`: `16 files changed, 2098 insertions(+), 446 deletions(-)`.
   - `git status --short`: `?? .agents/` and `?? PROJECT.md`.
   - `git diff --name-only 734c0766..fe7b13d1 -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock`: empty output.
   - `find godot-pre/assets/packs/valley_012/models -maxdepth 1 -name '*.glb' | wc -l`: `19`.
   - `git diff --check 734c0766..fe7b13d1`: empty output (exit `0`).
   - `python3 -B tools/check_module_graph.py`: `MODULE_GRAPH_EXIT=0`.
   - `grep -rnE '#!?\[allow' crates/`: 2 real attributes (`crates/civ-gameplay-proto/src/ai_planner.rs:331`, `crates/civ-core/src/ziggurat.rs:3`) + 2 doc-comment mentions (`river_compact.rs:5`, `v2_mechanics.rs:4`).
   - `grep -rnE '\b(HashMap|HashSet)\b' crates/`: 2 real code sites (`crates/civ-core/src/recording.rs:381`, `crates/civ-protocol/src/model.rs:3,458`) + 2 doc-comment mentions (`river_compact.rs:5`, `v2_mechanics.rs:4`).
   - `grep -rn 'WelcomeV2Millennia' godot-pre/`: `godot-pre/view/atlas.gd:1264: v2_btn.name = "WelcomeV2Millennia"`.
   - Secret scan on `git diff c0a2dd2..fe7b13d1`: `NO_SECRETS_FOUND`.
   - Pre-populated artifact scans (`find -H ./crates ./godot-pre ./tools ...` and depth-1 `find -H '.' ...`): exit `0`, empty output.

2. **Line-by-line authenticity review of `c0a2dd2..fe7b13d1`**:
   - `crates/civ-gameplay-proto/src/river_compact.rs`:
     - `allocate_tier_mcf` groups strictly by `(good, from_polity)`, caps `max_push = total_req_cap.min(avail)`, delegates to `mcf_ssp_johnson_checked`, and updates `stock` strictly from `seller_remaining`.
     - `shortest_residual_path` runs deterministic BFS over sorted `BTreeMap` edges with `cap > 0`; `allocate_three_tier` Tier 3 pushes along residual paths until satisfied or disconnected/saturated (uncapped `else { want }` bypass removed).
     - `DualTallyContract::new` clamps `contracted_qty` before hashing; `expected_tally_hash()` recomputes the seal; `is_verified_delivery()` enforces `tallies_match() && left_tally_hash == expected_tally_hash() && from_polity != to_polity && contracted_qty > 0 && delivered_qty > 0 && delivered_qty <= contracted_qty && matches!(state, Partial | Completed)`.
     - `buyer_affordable_qty()` handles `unit_price <= 0`, `cash < 0`, `net_unit <= 0`, and integer division `cash / net_unit`.
     - `mcf_ssp_johnson_checked()` uses `i128` potentials/distances (`INF = 1_i128 << 100`), `checked_neg()` for `i64::MIN` overflow safety, `saturating_sub` for step cost, and an explicit Bellman-Ford negative-cost cycle detection pass over reachable residual edges. `mcf_ssp_johnson()` delegates and returns zero-flow on error.
     - `topology_has_river_crossing()` inserts edges in both directions for undirected BFS.
   - `crates/civ-gameplay-proto/src/river_works.rs`:
     - `PendingGrainDelta` adds `#[serde(default)] pub estate: i64` and subtracts `self.estate` in `net_stock_delta()`.
     - `settle_works()` checks `c.from_polity == peer && c.to_polity == owner && c.is_verified_delivery()`.
   - `crates/civ-gameplay-proto/src/causal_world.rs`:
     - `AggressiveLevyNeglect` splits `delta.estate += estate_part` and `delta.edict -= loss`; `FoodBook` books `estate: p_delta.estate.saturating_add(estate_grain)`.
     - `SendFamineRelief` rejects `self.are_at_war(actor, peer_polity)`.
     - `settle_routes` tracks running `budget_remaining` per buyer across routes sorted by `(good_priority_tier(r.good), r.id)`, binary-searches exact `max_affordable_sent()` (checking `delivered > 0` for `mid > 0` and `paid <= avail_cash`), checks `if seller_stock < sent`, and asserts `debug_assert!(seller_good.stock >= sent)`.
     - `state_digest_v2()` hashes `self.legitimacy_bps`, `self.unity_bps`, `self.map.map_hash`, `strata`, `laws`, `relations`, `chronicle`, all `food_book_ring` entries via `{fb:?}`, all `audit_log` entries via `{receipt:?}`, `polity.{name_zh, color_hex, personality, is_rebel, origin_polity}`, `politics.{strata, movements, laws_passed_count}`, `stage1.{temple_piety_bps, stage1_phase, total_executions}`, `civ.{last_epoch_evaluated, triumphs}`, `market.{customs_union_leader, trade_income_last_q, tariff_revenue_last_q, gdp_estimate}`, all 7 `GoodMarketState` fields, `node.{proximity_bps, market_access_bps, local_grain_price_coins, line.level, livestock.herd_head, army.mobilized_by_slot, army.equip_ratio_bps}`, and all non-zero `node.age_quarters` indices/counts.
   - `crates/civ-gameplay-proto/src/ai_empires.rs:322`: sums `other_nodes` in `i128` before dividing and clamping to `[i64::MIN, i64::MAX]`.
   - `crates/civ-storage/src/save_v3.rs`:
     - Persists `schema_major=3`, `schema_minor=1` in `v3_schema_info` with `schema_version()` getter.
     - Adds SQLite `CHECK(head_quarter>=0)`, `CHECK(quarter>=0)`, `CHECK(seq>=0)` across `v3_meta`, `v3_checkpoints`, `v3_pinned_refs`, and `v3_cmd_log`.
     - Uses domain-separated `cmd_log_digest(world_id, seq, quarter, raw_payload)` (`b"HTM-CMDLOG-V3.1\0"` + length-prefixed `world_id`, `seq`, `quarter`, length-prefixed `payload`).
     - Adds `CheckpointSaveOutcome::{Saved, AlreadyIdentical, Conflict}` via `save_checkpoint_outcome()`.
     - Enforces contiguous `seq == latest + 1` in `append_cmd_log()` (and rejects differing `quarter` or `digest` on duplicate `seq`), contiguous `seq == prev + 1` and non-negative bounds in `query_cmd_log()`, clean-target check in `fork_timeline()`, and `head_quarter` + latest supporting checkpoint protection in `prune_unpinned()`.
   - `crates/civ-gdext/src/world_bridge.rs`:
     - `v2_causal_step` and `v2_causal_command` persist via `persist_cmd_log_entry()` BEFORE committing `*world = staged` / `*world = candidate` and return `{"ok": false, "error": ...}` loudly on any error.
     - `v2_causal_save` explicitly matches `CheckpointSaveOutcome` and validates `existing_world.seed == world.seed` on `Conflict` before appending `CmdLogRecord::Snapshot`, propagating `record_head_quarter` errors.
     - `load_strategy_from_vault` enforces contiguous `seq == last_seq + 1` on replay (`replay_cmd_log == true`) and advances `last_seq = env.cmd_seq.max(latest_seq_in_log)` on plain load (`replay_cmd_log == false`).
     - Reserves slot `0` (`strategy-smoke-0`, `smoke-0/`) for smoke isolation.
   - `godot-pre/view/atlas.gd`: adds `_smoke_fast_mode` gating `audio.set_season_music(season)` and `audio.play_alert_deduped("storage")`, fails closed when `FoodBook` entry lacks `opening`/`closing`, forbids `res://assets/packs/v3_models/ziggurat_temple.glb`, uses slot `0` for smoke save/load/resume, and frees `[drawer, audio, lab, v2_desk, metric_tip]` before bare `--script` `quit(2)`.
   - `godot-pre/view/map_orders.gd`: displays `漕运入`/`漕运出` when `freight_in`/`freight_out != 0`.
   - `godot-pre/view/time_scale_control.gd`: clamps negative `quarter_index` via `maxi(0, ...)`.
   - `tools/river_ci_client.py`: adds `ANSI_RE`/`strip_ansi()`, tightens `BAD` and `IMPORT_BAD` (`^\s*(?:FAIL |SCRIPT ERROR:|(?:USER )?ERROR:|(?:USER )?WARNING:)|ObjectDB instances were leaked|resources still in use at exit\.|OBJ: Ambient light`, `re.M | re.I`), applies `strip_ansi()` everywhere, and asserts bare `--script` diagnostic text `"Exported release binary does not execute bare --script probes"`.
   - `tools/convert_v3_models_to_glb.py`: adds `--validate-only` verifying schema, format, IDs, byte lengths, SHA-256, verts, tris, materials, `min_y`, and aggregate totals.
   - `tools/generate_v2_assets.py:342`: replaces uint8 truncation with `np.clip(np.ceil(rough_f * 255.0), 0, 255).astype(np.uint8)`.
   - `.github/workflows/v3-release.yml:216`: updates release notes to `12 件全新 3D GLB 建筑模型（14,058 顶点 / 4,686 三角面，含 liangzhu_jade_altar.glb）`.
   - Regression tests (`p0_river_compact.rs`, `p0_save_resume.rs`, `p0_ledger_conservation.rs`, `save_v3.rs`, `world_bridge.rs`): all genuinely exercise real production paths with independent state mutations, tamper/forgery/gap/seed-mismatch/war-enemy checks, and non-tautological assertions.

3. **Empirical Python Validator Results (exit `0`)**:
   - `python3 -B tools/convert_v3_models_to_glb.py --validate-only` -> `VALIDATE_ONLY_OK 12 GLBs (14058 verts, 4686 tris, 519096 B)`
   - `river_ci_client.py` regex & `strip_ansi` probe -> `CI_REGEX_VERIFY_OK bad=11 benign=3`
   - `generate_v2_assets.py` roughness floor probe across all 14 `BIOME_TEXTURES` (256x256) -> `ROUGHNESS_CHECK biomes=14 total_below=0`

4. **Target-Scoped Cargo Test Execution (`task-44`, 2026-12-31T00:09:00Z–2026-12-31T00:09:17Z, exit `0`)**:
   - Command: `cargo test -p civ-protocol -p civ-storage -p civ-gdext --locked --release --offline`
   - `civ-gdext` unit: `2 passed; 0 failed; 0 ignored` (0.24s)
     - `smoke_slot_zero_uses_isolated_world_id ... ok`
     - `load_advances_cmd_seq_and_same_quarter_snapshot_validates_seed ... ok`
   - `civ-protocol` unit: `4 passed; 0 failed; 0 ignored` (0.00s)
   - `civ-protocol` `qa1_snapshot`: `8 passed; 0 failed; 0 ignored` (0.01s)
   - `civ-storage` unit: `4 passed; 0 failed; 0 ignored` (0.95s)
     - `corrupted_checkpoint_bytes_fail_closed ... ok`
     - `v3_cmd_log_is_immutable_ordered_and_fails_closed_on_corruption ... ok`
     - `save_v3_hardening_schema_domain_sha_checks_seq_gaps_fork_and_prune ... ok`
     - `year_9500_segmented_load_meets_sla_and_protects_pinned_anchors ... ok`
   - `civ-storage` `qa1_carriers`: `0 passed; 0 failed; 2 ignored` (requires `QA1_ROOT`)
   - `civ-storage` `restart`: `3 passed; 0 failed; 0 ignored` (1.32s)
   - `civ-storage` `retention`: `10 passed; 0 failed; 0 ignored` (17.78s)
   - `civ-storage` `save_contract`: `13 passed; 0 failed; 0 ignored` (5.27s)
   - **Total**: **44 passed, 0 failed, 2 ignored**.

---

## 2. Logic Chain
1. Zero diff exists on any frozen path or `Cargo.toml`/`Cargo.lock` between `734c0766` and `fe7b13d1`; `valley_012/models/` retains all `19` GLBs; `WelcomeV2Millennia` is intact (Obs. 1).
2. Dependency boundaries (`check_module_graph.py`), zero-new-`#[allow]`, zero-new-`HashMap`/`HashSet`, whitespace, secret, untracked-file, and pre-populated artifact scans all pass cleanly (Obs. 1).
3. Every single one of the 16 files modified in `c0a2dd2..fe7b13d1` implements genuine, mathematically sound remediation logic with zero dummy returns, zero hardcoded test branches, zero silent error swallowing, and zero fake padding bytes; all new/expanded regression tests genuinely verify production code against adversarial inputs (Obs. 2–3).
4. `cargo test -p civ-protocol -p civ-storage -p civ-gdext --locked --release --offline` builds and passes (`44 passed, 0 failed, 2 pre-existing ignored`) including all new `save_v3` and `world_bridge` hardening tests (Obs. 4).
5. Therefore, under `ORIGINAL_REQUEST.md` and `PROJECT.md` enforcement rules, **0 integrity violations** exist.

---

## 3. Caveats
1. **[Hardening — Low, Non-Blocking] Non-transactional `append_cmd_log` + `record_head_quarter` pair**: In `crates/civ-gdext/src/world_bridge.rs` (`persist_cmd_log_entry` and the `Conflict` branch of `save_strategy_to_vault`), `vault.append_cmd_log(...)` and `vault.record_head_quarter(...)` execute as separate SQLite writes. If `record_head_quarter` failed after `append_cmd_log` succeeded, `v3_cmd_log` would contain `next_seq` while in-memory `v2_causal_cmd_seq` and `*world` stayed unadvanced. Consider combining them in a single `SaveVaultV3` transaction in Phase 1.
2. **[Not Re-Executed Here]**: Per target-scoped instructions, `civ-gameplay-proto` tests and Godot 4.7.2 export/smoke-fast runs were NOT re-executed by `auditor_p0_2` (all Rust/Python/GDScript changes in those areas were audited statically via full diff inspection + Python validator checks).

---

## 4. Conclusion
**Verdict: `CLEAN`**. Phase 0 Iteration 2 remediation (`feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`) passes all forensic integrity, frozen-path, policy, anti-cheat, Python validator, and target-scoped Rust test checks (`44 passed, 0 failed, 2 pre-existing ignored`).

---

## 5. Verification Method
```bash
cd /home/antigravity/liuzhide666/Humanity-Ten-Millennia
git rev-parse HEAD  # fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278
git diff --name-only 734c0766..fe7b13d1 -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
git diff --check 734c0766..fe7b13d1
python3 -B tools/check_module_graph.py
python3 -B tools/convert_v3_models_to_glb.py --validate-only
grep -rnE '#!?\[allow' crates/
grep -rnE '\b(HashMap|HashSet)\b' crates/
cargo test -p civ-protocol -p civ-storage -p civ-gdext --locked --release --offline
```
**Invalidation conditions**: Any commit after `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` touching audited or frozen paths invalidates this verdict and requires re-audit.
