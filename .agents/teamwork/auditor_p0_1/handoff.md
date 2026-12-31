# Forensic Audit Report — Phase 0 Milestone (`auditor_p0_1`)

## Forensic Audit Report

**Work Product**: `feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` (`git diff 734c0766..HEAD`)
**Profile**: General Project (strict frozen-contract & anti-cheat constraints from `ORIGINAL_REQUEST.md`)
**Verdict**: **CLEAN** *(0 integrity violations; 7 non-blocking hardening/reproducibility caveats recorded below)*

### Audit Scope (`<audit_paths>`)
All 65 paths touched in `git diff 734c0766..HEAD`:
- `crates/civ-protocol/src/v2.rs`
- `crates/civ-storage/src/save_v3.rs`
- `crates/civ-gameplay-proto/src/{lib,river_works,river_compact,causal_world,ai_empires,topology}.rs`
- `crates/civ-gameplay-proto/tests/{river_live,site101_ledger,p0_ledger_conservation,p0_save_resume,p0_river_compact}.rs`
- `crates/civ-gdext/src/world_bridge.rs`
- `godot-pre/view/{atlas,v3_model_gallery,v2_continent_map,time_scale_control,map_orders}.gd`
- `godot-pre/qa/v3_stage1_probe.gd`
- `godot-pre/export_presets.cfg`
- `godot-pre/assets/packs/{v3_models,map_reliefs}/`
- `tools/{convert_v3_models_to_glb,bake_map_reliefs,generate_v3_models,generate_v2_assets,river_ci_client}.py`

### Phase Results
- Frozen Paths & `Cargo.toml`/`Cargo.lock` Zero-Diff: **PASS** — empty diff on `crates/civ-core/`, `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `godot-pre/assets/packs/valley_012/`, `Cargo.toml`, `Cargo.lock`; `19` GLBs intact in `valley_012/models/`.
- `WelcomeV2Millennia` Node Preservation: **PASS** — `godot-pre/view/atlas.gd:1254` preserves `v2_btn.name = "WelcomeV2Millennia"`.
- Module Dependency Graph: **PASS** — `python3 -B tools/check_module_graph.py` exit `0` (exact 8-crate graph).
- `#[allow]` / `#![allow]` Count: **PASS** — exact pre-existing `2` code hits (`crates/civ-core/src/ziggurat.rs:3`, `crates/civ-gameplay-proto/src/ai_planner.rs:331`); `0` new (2 docstring mentions only).
- `HashMap` / `HashSet` Count: **PASS** — exact pre-existing `2` code hits (`crates/civ-protocol/src/model.rs:3,458`, `crates/civ-core/src/recording.rs:381`); `0` new (2 docstring mentions only).
- Whitespace, Secrets, Untracked & Pre-Populated Artifacts: **PASS** — `git diff --check 734c0766..HEAD` clean; secret scan `NO_SECRETS_FOUND`; `git status --short` shows only `?? .agents/` and `?? PROJECT.md`; `find -H` artifact scans clean (exit `0`, empty output).
- Authenticity of Core Rust Changes (`FoodBook`, `TransferVoucher`, `run_ai_quarter`, `ResolveEvent`, `FocusReward`, `SaveVaultV3`, `state_digest_v2`, `DualTallyContract`, `mcf_ssp_johnson`): **PASS** — real double-entry, real state transitions, real SSP+Johnson min-cost flow, fail-closed SHA-256 & digest verification on load/resume. (See Caveats #1–#4 for non-cheating hardening findings.)
- Authenticity of Rust Tests (`site101_ledger.rs`, `p0_ledger_conservation.rs`, `p0_save_resume.rs`, `p0_river_compact.rs`, `river_live.rs`): **PASS** — genuine, non-tautological assertions against real production code paths with independent `prev_stocks` tracking, tamper tests, insolvent-buyer exclusion checks, 14 `state_digest_v2` field-sensitivity checks, and replay byte-equivalence.
- Authenticity of GLBs, Reliefs, Tools & Godot Probes (`convert_v3_models_to_glb.py`, `liangzhu_jade_altar.glb`, `bake_map_reliefs.py`, `generate_v2_assets.py`, `river_ci_client.py`, `atlas.gd`, `v3_model_gallery.gd`, `v3_stage1_probe.gd`, `export_presets.cfg`): **PASS** — all 12 `.glb` files verified (`glTF` v2, zero extensions, `pad=0B`, SHA-256/bytes/verts/tris match `models_manifest.json`, `bad_nrm=0`, `bad_tris=0`, `min_y=0.0000`, matte roughness floors honored); all 12 `map_reliefs/*.png` verified (`192x192` RGBA); visual inspection confirms `liangzhu_jade_altar.png` is genuinely distinct from `jade_altar_terrace.png`; `river_ci_client.py` tightens `BAD`/`IMPORT_BAD` to fail on `^WARNING:` with zero suppressed warnings or fake pass shortcuts.
- Target-Scoped Build & Test (`cargo test -p civ-protocol -p civ-storage --locked --release --offline`): **PASS** — exit `0`, **41 passed, 0 failed, 2 pre-existing ignored** (`qa1_18`, `qa1_19` requiring `QA1_ROOT`).

---

## 1. Observation

1. **Git baseline & commits** (`git rev-parse HEAD`, `git log --oneline 734c0766..HEAD`):
   - Branch: `feat/v4-china-feudal`
   - HEAD: `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`
   - Commits: `c3df0ba`, `ba0290b`, `7b541ac`, `04a1fbf`, `c0a2dd2` (65 files changed, 4445 insertions(+), 34520 deletions(-)).
   - `git status --short`: `?? .agents/` and `?? PROJECT.md`.
   - `git diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock`: empty output.
   - `find godot-pre/assets/packs/valley_012/models -maxdepth 1 -name '*.glb' | wc -l`: `19`.
   - `git diff --check 734c0766..HEAD`: empty output (exit `0`).
2. **Policy & static scans**:
   - `python3 -B tools/check_module_graph.py`: `MODULE_GRAPH_EXIT=0`.
   - `grep -rnE '#!?\[allow' crates/`: only 2 real attributes (`crates/civ-core/src/ziggurat.rs:3`, `crates/civ-gameplay-proto/src/ai_planner.rs:331`) + 2 doc-comment mentions (`river_compact.rs:5`, `v2_mechanics.rs:4`).
   - `grep -rnE '\b(HashMap|HashSet)\b' crates/`: only 2 real code sites (`crates/civ-core/src/recording.rs:381`, `crates/civ-protocol/src/model.rs:3,458`) + 2 doc-comment mentions (`river_compact.rs:5`, `v2_mechanics.rs:4`).
   - Pre-populated artifacts `find -H` on all audited dirs & root depth-1: empty output (exit `0`).
   - Secret scan on full diff: `NO_SECRETS_FOUND`.
   - Leftover legacy asset refs (`grep -rnE 'ziggurat_temple|stage1_materials\.mtl|s1_mus_ziggurat' godot-pre/ tools/`): only negative assertions (`atlas.gd:211-212,244-245`, `v3_stage1_probe.gd:101-104`), cleanup (`bake_map_reliefs.py:115`), comments/deprecation text (`convert_v3_models_to_glb.py:3,42`, `generate_v3_models.py:349,495`), and `__pycache__/*.pyc`.
3. **12 GLB binaries & 12 relief PNGs**:
   - Independent Python binary parser confirmed all 12 `.glb` files: `magic=0x46546C67`, `version=2`, exact `length == len(raw)`, zero `extensionsUsed`/`extensionsRequired`, `pad=0B`, exact SHA-256/byte-size/vertex/triangle match vs `models_manifest.json` (`schema: htm-v3-models-2`), `bad_nrm=0`, `bad_tris=0`, `min_y=0.0000`, `bronze` roughness `0.62` in `[0.55, 0.80]`, all non-water roughness `>= 0.74`.
   - `godot-pre/assets/packs/map_reliefs/`: 12 valid `192x192` 8-bit RGBA PNGs.
   - Visual inspection via `view_file`: `liangzhu_jade_altar.png` shows rectangular battered plinth + cinnabar square + stone curb + 4 cardinal 3-step approaches + 4 corner timber totem posts + 3-register hollow-bore square `玉琮` + bronze brazier + offering slab with 2 annular `玉璧` disks; clearly distinct from circular 3-tier `jade_altar_terrace.png`.
4. **Source code findings (non-cheating defects / notes)**:
   - `crates/civ-gdext/src/world_bridge.rs:443-453` (`v2_causal_step`) and `499-509` (`v2_causal_command`): wrap `serde_json::to_vec`, `open_strategy_v3_vault`, `append_cmd_log`, and `record_head_quarter` in `if let Ok(...)` — if disk persistence fails after in-memory mutation, the error is silently dropped and `v2_causal_cmd_seq` is not advanced (even if `append_cmd_log` succeeded and only `record_head_quarter` failed). Lines `554,581` also discard `vault.record_head_quarter(...)` errors with `let _ =`, and line `566` uses wildcard `Err(_) =>` to fall back to `CmdLogRecord::Snapshot`.
   - `crates/civ-gameplay-proto/src/causal_world.rs:2513-2517`: `state_digest_v2()` hashes `self.audit_log.len()` and `self.audit_log.back()`, not earlier entries in the 80-entry ring.
   - `crates/civ-gameplay-proto/src/causal_world.rs:1793,1800,1807-1808,1841,1846,1851,1856,1860,1863,1871`: `let _ = contract.transition_to(...)` discards results (all paths are valid DAG transitions from `Draft`, though asserting/propagating would be cleaner).
   - `crates/civ-gameplay-proto/src/river_compact.rs:739-746`: Tier 3 (Hamilton largest-remainder) checks residual capacity only on direct edges `(r.from_site, r.to_site)` (explicitly commented).
   - `tools/convert_v3_models_to_glb.py:804-807`: fails when invoked directly from `HEAD` (`Missing source OBJ: .../neolithic_pit_hut.obj`) because the 11 legacy `.obj` files were removed in commit `ba0290b` after conversion.
   - `tools/generate_v2_assets.py:342`: `uint8` truncation gives `int(0.72 * 255) = 183` (`0.7176`) on the 0.72 floor (disclosed by worker).
5. **Target-scoped Cargo test execution (`task-56`, 2026-12-30T23:50:15Z–23:50:40Z, exit `0`)**:
   - `civ-protocol`: `4 passed; 0 failed; 0 ignored` (unit) + `8 passed; 0 failed; 0 ignored` (`qa1_snapshot`)
   - `civ-storage`: `3 passed; 0 failed; 0 ignored` (unit incl. `save_v3::tests::v3_cmd_log_is_immutable_ordered_and_fails_closed_on_corruption`) + `0 passed; 0 failed; 2 ignored` (`qa1_carriers`, requires `QA1_ROOT`) + `3 passed; 0 failed` (`restart`) + `10 passed; 0 failed` (`retention`) + `13 passed; 0 failed` (`save_contract`)
   - Total: **41 passed, 0 failed, 2 ignored**.

---

## 2. Logic Chain
1. Every frozen contract (`crates/civ-core/`, `crates/civ-math/`, `SAVE V2` storage files, `valley_012/` 19 GLBs, `WelcomeV2Millennia`, `Cargo.toml`/`Cargo.lock`) has zero modifications relative to `734c0766` (Obs. 1).
2. Dependency boundaries (`check_module_graph.py`), zero-new-`#[allow]`, zero-new-`HashMap`/`HashSet`, whitespace, secret, and pre-populated artifact checks all pass cleanly (Obs. 2).
3. All Phase 0 algorithmic, accounting, storage, test, asset, and CI implementations were inspected line-by-line and verified to contain real logic with zero hardcoded test results, zero facades, zero fabricated artifacts, and zero fake padding bytes (Obs. 3–4).
4. `FoodBook::phase_residual_g()` is non-tautological because tests independently track `prev_stocks` outside `FoodBook` and verify `opening == prev_stocks[&sid]`, `closing == w.nodes[&sid].grain_stock_g`, and `phase_residual_g() == 0`.
5. `SaveVaultV3` `v3_cmd_log` and `load_strategy_slot` genuinely enforce SHA-256, byte-length, and `state_digest_v2` verification on load/resume (confirmed empirically by `civ-storage` unit tests in Obs. 5). The `if let Ok(...)` error swallowing in `world_bridge.rs:443-453,499-509` is a real **persistence fault-handling defect** (should be fixed in Phase 1 so I/O failures surface rather than silently desyncing disk vs memory), NOT a test-cheating or integrity-bypass violation — normal-path writes execute authentically and load/resume strictly fails closed.
6. Therefore, under Phase 2 enforcement against `ORIGINAL_REQUEST.md` and `PROJECT.md`, there are **0 integrity violations**.

---

## 3. Caveats
1. **[Hardening — High, Non-Blocking] `world_bridge.rs` silent I/O swallowing on live `cmd_log` append**: `crates/civ-gdext/src/world_bridge.rs:443-453,499-509` silently drop errors during `append_cmd_log` / `record_head_quarter` and fail to advance `v2_causal_cmd_seq` even if `append_cmd_log` succeeded while `record_head_quarter` failed; lines `554,581` discard `record_head_quarter` errors; line `566` catches wildcard `Err(_)` instead of matching checkpoint-collision specifically. Recommend fixing in Phase 1 (return/log persistence error and update `v2_causal_cmd_seq` immediately upon `append_cmd_log` success).
2. **[Hardening — Low] `state_digest_v2` partial `audit_log` hash**: `causal_world.rs:2513-2517` hashes only `audit_log.len()` and `audit_log.back()`. Safe because `audit_log` is derived telemetry, while all authoritative state and `food_book_ring` are fully hashed.
3. **[Hardening — Low] `river_compact.rs` Tier 3 direct-edge cap**: `river_compact.rs:739-746` only deducts corridor capacity when a direct edge `(from_site, to_site)` exists (commented).
4. **[Hardening — Low] `causal_world.rs` `let _ = contract.transition_to(...)`**: All transitions follow valid DAG edges from `Draft`; propagating/asserting errors would eliminate silent discards.
5. **[Reproducibility] `convert_v3_models_to_glb.py`**: Cannot be re-run directly from `HEAD` after deletion of the 11 legacy `.obj` files in `ba0290b` (requires `734c0766` `.obj` sources).
6. **[Not Re-Executed Here]**: Per target-scoped instructions, `civ-gameplay-proto` full tests (`216`) and Godot 4.7.2 CI export/smoke-fast runs were NOT re-executed by `auditor_p0_1`; Godot runtime claims were audited statically via source/GLB/PNG inspection.
7. **[Disclosed Rounding]**: `generate_v2_assets.py` `uint8` truncation floors `0.72` to `183/255 = 0.7176` (disclosed by `worker_p0_assets_ci_1`).

---

## 4. Conclusion
**Verdict: `CLEAN`**. Phase 0 (`feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`) passes all forensic integrity, frozen-path, policy, anti-cheat, GLB/relief authenticity, and targeted `civ-protocol`/`civ-storage` test checks (`41 passed, 0 failed, 2 ignored`). Recommend carrying Caveat #1 (`world_bridge.rs` `v3_cmd_log` auto-append error propagation) into the Phase 1 backlog as a hardening fix.

---

## 5. Verification Method
```bash
cd /home/antigravity/liuzhide666/Humanity-Ten-Millennia
git rev-parse HEAD  # c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264
git diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
git diff --check 734c0766..HEAD
python3 -B tools/check_module_graph.py
grep -rnE '#!?\[allow' crates/
grep -rnE '\b(HashMap|HashSet)\b' crates/
cargo test -p civ-protocol -p civ-storage --locked --release --offline
```
**Invalidation conditions**: Any commit modifying Phase 0 paths or frozen paths, or any new `#[allow]` / `HashMap` / `HashSet` / external crate / fabricated asset, invalidates this verdict and requires re-audit.
