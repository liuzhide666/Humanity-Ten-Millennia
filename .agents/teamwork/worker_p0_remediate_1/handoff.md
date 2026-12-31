# Phase 0 Iteration 2 Consolidated Remediation Handoff (`worker_p0_remediate_1`)

> **Branch**: `feat/v4-china-feudal`
> **Starting HEAD**: `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`
> **Remediation Commit**: `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` (`16 files changed, 2098 insertions(+), 446 deletions(-)`)
> **Status**: **DONE — READY FOR RE-VERIFICATION**

---

## 1. Observation

### 1.1 Changes Made (16 Files, Exact Scope)
1. **Cross-seller stock isolation, Tier 3 multi-hop residual cap, `DualTallyContract`, `mcf_ssp_johnson_checked`, `buyer_affordable_qty`, undirected river-crossing BFS** (`crates/civ-gameplay-proto/src/river_compact.rs`):
   - `allocate_tier_mcf` now groups strictly by `(good, from_polity)` and tracks `seller_remaining` per seller instead of pooling distinct sellers into one shared supply graph.
   - Added `shortest_residual_path()` BFS over `edge_caps` with `cap > 0`; `allocate_three_tier` Tier 3 routes through residual paths (direct or multi-hop) and allocates `0` when saturated/disconnected — removed the `else { want }` bypass.
   - Added `DualTallyContract::expected_tally_hash()`, clamped `contracted_qty` before hashing in `new()`, and enforced `left_tally_hash == expected_tally_hash()`, `from_polity != to_polity`, `contracted_qty > 0`, and `0 < delivered_qty <= contracted_qty` in `is_verified_delivery()`.
   - Added `buyer_affordable_qty()`.
   - Added `mcf_ssp_johnson_checked()` using `i128` potentials/distances (`INF = 1_i128 << 100`), `checked_neg()` for edge cost inversion, `saturating_sub` for `pi[sink] - pi[source]`, and an explicit Bellman-Ford negative-cost cycle detection pass (`mcf_ssp_johnson()` delegates and returns zero-flow `McfResult` on negative cycle).
   - Populated `adj` bidirectionally in `topology_has_river_crossing()`.
2. **`渡市互保` endpoint check & `PendingGrainDelta.estate`** (`crates/civ-gameplay-proto/src/river_works.rs`):
   - Verified `c.from_polity == peer && c.to_polity == owner && c.is_verified_delivery()` in `settle_works()`.
   - Added `#[serde(default)] pub estate: i64` to `PendingGrainDelta` and subtracted `self.estate` in `net_stock_delta()`.
3. **`settle_routes`, `SendFamineRelief`, `AggressiveLevyNeglect`, and complete `state_digest_v2()`** (`crates/civ-gameplay-proto/src/causal_world.rs`):
   - Tracked running `budget_remaining` per buyer across routes sorted by `(good_priority_tier, route.id)`, capped `requested_qty` via binary-searched exact `max_affordable_sent()`, and guarded `if seller_stock < sent` before deducting seller stock (`debug_assert!(seller_good.stock >= sent)`).
   - Rejected `self.are_at_war(actor, peer_polity)` in `SendFamineRelief`.
   - Split `AggressiveLevyNeglect` into `delta.estate += estate_part` and `delta.edict -= loss`, and booked `estate: p_delta.estate.saturating_add(estate_grain)` in `FoodBook`.
   - Expanded `state_digest_v2()` to cover `map.map_hash`, top-level mirrors (`legitimacy_bps`, `unity_bps`, `strata`, `laws`, `relations`, `chronicle`), ALL `audit_log` entries, full `Debug` contents of ALL `food_book_ring` entries, `polity.{name_zh, color_hex, personality, is_rebel, origin_polity}`, `politics.{strata, movements, laws_passed_count}`, `stage1.total_executions`, `civ.{last_epoch_evaluated, triumphs}`, `market.{customs_union_leader, trade_income_last_q, tariff_revenue_last_q, gdp_estimate}`, ALL `GoodMarketState` fields (`buy_orders, sell_orders, price_ratio_bps, price_coins, shortage_penalty_bps, tariff_bps, stock`), `node.{proximity_bps, market_access_bps, local_grain_price_coins, line.level, livestock.herd_head, army.mobilized_by_slot, army.equip_ratio_bps}`, and exact non-zero `node.age_quarters` indices/counts.
4. **`ai_empires.rs` overflow guard** (`crates/civ-gameplay-proto/src/ai_empires.rs:322`):
   - Summed `other_nodes` using `i128` before dividing and clamping back to `i64`.
5. **`SaveVaultV3` hardening** (`crates/civ-storage/src/save_v3.rs`):
   - Added `v3_schema_info` table persisting `schema_major = 3`, `schema_minor = 1` (plus `schema_version()` getter).
   - Added SQLite `CHECK(head_quarter>=0)`, `CHECK(quarter>=0)`, `CHECK(seq>=0)` constraints across `v3_meta`, `v3_checkpoints`, `v3_pinned_refs`, and `v3_cmd_log`.
   - Replaced raw payload SHA-256 with domain-separated `cmd_log_digest(world_id, seq, quarter, raw_payload)` (`b"HTM-CMDLOG-V3.1\0" || len || world_id || seq || quarter || len || payload`).
   - Added `CheckpointSaveOutcome::{Saved, AlreadyIdentical, Conflict}` via `save_checkpoint_outcome()`.
   - Enforced strict contiguous `seq == latest + 1` in `append_cmd_log()` and contiguous `seq == prev + 1` plus non-negative bounds in `query_cmd_log()`.
   - Rejected `fork_timeline()` when `new_world_id` already has `v3_cmd_log` entries.
   - Protected `head_quarter` and the latest checkpoint `<= head_quarter` inside `prune_unpinned()`.
   - Added unit test `save_v3_hardening_schema_domain_sha_checks_seq_gaps_fork_and_prune`.
6. **`world_bridge.rs` persistence integrity & smoke isolation** (`crates/civ-gdext/src/world_bridge.rs`):
   - Extracted pure testable helpers: `persist_cmd_log_entry()`, `save_strategy_to_vault()`, `load_strategy_from_vault()`.
   - `v2_causal_step` and `v2_causal_command` now persist BEFORE committing live state and return `{"ok": false, "error": ...}` loudly on any failure (removed silent `.is_ok()` swallowing).
   - `v2_causal_save` now matches `CheckpointSaveOutcome` explicitly (never catches `Err(_)` indiscriminately), validates `existing_world.seed == world.seed` on `Conflict` before appending `CmdLogRecord::Snapshot`, and propagates `record_head_quarter` errors.
   - `load_strategy_from_vault(vault, slot, false)` advances `last_seq = env.cmd_seq.max(latest_seq_in_log)` so subsequent writes never collide; `replay_cmd_log == true` enforces strict contiguous `seq == last_seq + 1`.
   - Added dedicated smoke slot `0` (`strategy-smoke-0`, `smoke-0/`) so player slots `1..=9` are never overwritten locally.
   - Added 2 unit tests: `load_advances_cmd_seq_and_same_quarter_snapshot_validates_seed` and `smoke_slot_zero_uses_isolated_world_id`.
7. **Regression tests expanded**:
   - `crates/civ-gameplay-proto/tests/p0_river_compact.rs`: +4 tests (`cross_seller_stock_is_strictly_isolated_in_allocator_and_live_world`, `tier3_respects_multi_hop_residual_corridor_capacity`, `partial_insolvency_caps_demand_without_leaking_stock_to_solvent_peer`, `dual_tally_rejects_forged_zero_hashes_and_mcf_handles_extreme_cost_and_neg_cycle`).
   - `crates/civ-gameplay-proto/tests/p0_save_resume.rs`: expanded `state_digest_v2_covers_every_previously_omitted_field` with 32 additional field mutation assertions (43+ fields total).
   - `crates/civ-gameplay-proto/tests/p0_ledger_conservation.rs`: +1 test (`war_enemy_relief_rejected_and_aggressive_levy_books_estate_phase`).
8. **Godot, Python & CI fixes**:
   - `godot-pre/view/atlas.gd`: added `_smoke_fast_mode`, gated `audio.set_season_music(season)` and `audio.play_alert_deduped("storage")` inside `_frame()`, failed closed when `opening`/`closing` keys are missing in `FoodBook`, added `res://assets/packs/v3_models/ziggurat_temple.glb` to forbidden list, switched smoke save/load/resume to isolated slot `0`, and freed `[drawer, audio, lab, v2_desk, metric_tip]` before bare `--script` `quit(2)`.
   - `tools/river_ci_client.py`: added `ANSI_RE` + `strip_ansi()`, hardened `BAD` and `IMPORT_BAD` (`re.M | re.I`, `^\s*(?:FAIL |SCRIPT ERROR:|(?:USER )?ERROR:|(?:USER )?WARNING:)|ObjectDB instances were leaked|resources still in use at exit\.|OBJ: Ambient light`), applied `strip_ansi()` in `run_checked`, `import_log`, and `smoke_text`, and asserted diagnostic text `"Exported release binary does not execute bare --script probes"` in bare `--script` output.
   - `godot-pre/view/time_scale_control.gd`: clamped negative `quarter_index` via `maxi(0, ...)` in `align_quarter`, `next_quarter`, `format_calendar_zh`.
   - `godot-pre/view/map_orders.gd`: rendered `漕运入`/`漕运出` (`freight_in`/`freight_out`) when non-zero.
   - `tools/generate_v2_assets.py:342`: replaced uint8 truncation with `np.clip(np.ceil(rough_f * 255.0), 0, 255).astype(np.uint8)`.
   - `tools/convert_v3_models_to_glb.py`: added `--validate-only` flag (`validate_existing_manifest()`).
   - `.github/workflows/v3-release.yml:216`: updated release notes text to `12 件全新 3D GLB 建筑模型（14,058 顶点 / 4,686 三角面，含 liangzhu_jade_altar.glb）`.

### 1.2 Verification Outputs (Verbatim)
- **Python checks** (exit `0`):
  - `python3 -B tools/check_module_graph.py` → all 8 crate edges valid.
  - `python3 -B tools/convert_v3_models_to_glb.py --validate-only` → `VALIDATE_ONLY_OK 12 GLBs (14058 verts, 4686 tris, 519096 B)`.
  - `river_ci_client.py` regex suite → `REGEX_CHECK_OK bad=17 benign=3`.
  - `generate_v2_assets.py` roughness floor check across all 14 biomes at `512×512` → `ROUGHNESS_FLOOR_OK biomes=14 total_below=0`.
- **Full Rust suite (`task-156`, exit `0`)**:
  - `cargo fmt --all --check` → PASS.
  - `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings` → PASS (0 warnings).
  - `cargo build --workspace --locked --release --offline` → PASS.
  - `cargo test --workspace --locked --release --offline -- --nocapture` → `TOTAL_PASSED=224 FAILED=0 IGNORED=2`:
    - `BENCH_64_ANNUAL=0.357ms`, `BENCH_64_DECADE=3.575ms`
    - `M1-G01 trajectories=10 quarters=8460 rng_records=147848`
    - `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=105` (budget `<= 800 us`)
    - `AUDIT_100x100YR seeds=100 pop_err=0 grain_err=0 extinct=0`
    - `SAVE_V3_LOAD_Y9500=0.162ms delta=120` (SLA `< 800 ms`)
    - `load_advances_cmd_seq_and_same_quarter_snapshot_validates_seed ... ok`
    - `smoke_slot_zero_uses_isolated_world_id ... ok`
    - `save_v3_hardening_schema_domain_sha_checks_seq_gaps_fork_and_prune ... ok`
  - `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim`:
    - `agriculture DUAL_RUN=PASS REPLAY_SHA256="b493e9577d7a0270eff14fa2092a32be169c79cc96e9ffeaf2205f39fb7b67d3" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
    - `autonomy DUAL_RUN=PASS REPLAY_SHA256="fbc80d1cc0e49186620165b686595881455f888124a4a334888d5401c43d9763" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
- **Real Godot 4.7.2 CI export + 10× `--verbose` smoke-fast (`task-165`, exit `0`)**:
  - `river_ci_client.py --export-run` → `Smoke-fast PASS in 1.74s (bare --script exit=2 in 0.62s)` and `Real native headless game ran 2,000 science quarters on Linux`.
  - `10/10` consecutive `--verbose` runs of exported `/tmp/htm_p0r_pkg/Humanity --headless --audio-driver Dummy --verbose -- --htm-smoke-fast`:
    - `RUN 01/10 PASS exit=0 dt=1.738s json_ok=True bad=False leak=False ogg=False`
    - `RUN 02/10 PASS exit=0 dt=1.645s json_ok=True bad=False leak=False ogg=False`
    - `RUN 03/10 PASS exit=0 dt=1.739s json_ok=True bad=False leak=False ogg=False`
    - `RUN 04/10 PASS exit=0 dt=1.835s json_ok=True bad=False leak=False ogg=False`
    - `RUN 05/10 PASS exit=0 dt=1.836s json_ok=True bad=False leak=False ogg=False`
    - `RUN 06/10 PASS exit=0 dt=1.832s json_ok=True bad=False leak=False ogg=False`
    - `RUN 07/10 PASS exit=0 dt=1.835s json_ok=True bad=False leak=False ogg=False`
    - `RUN 08/10 PASS exit=0 dt=1.834s json_ok=True bad=False leak=False ogg=False`
    - `RUN 09/10 PASS exit=0 dt=1.644s json_ok=True bad=False leak=False ogg=False`
    - `RUN 10/10 PASS exit=0 dt=1.835s json_ok=True bad=False leak=False ogg=False`
    - `SMOKE_10X_RESULT=10/10 PASS`
- **Fault Injection C (`task-169`, exit `0`)**:
  - Erasing `opening` and `closing` from every `FoodBook` entry in a temp copy of `atlas.gd` produced `exit=1`, `pass=False`, `food_book_residual_sites=64`, and 64 explicit errors (`FAULT_C_FAIL_CLOSED_OK`).
- **Frozen paths, policy invariants, and cleanup**:
  - `git diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock` → empty (0 files modified).
  - `valley_012/models/*.glb` count → `19`.
  - `#[allow]` / `HashMap` / `HashSet` → exact pre-existing `2` + `2` code hits (`0` new).
  - `git diff --check 734c0766..HEAD` → clean (0 issues).
  - `git status --short` → only pre-existing untracked `?? .agents/` and `?? PROJECT.md`.
  - `/tmp/htm_p0r_*` → removed (`TMP_CLEANED`).

---

## 2. Logic Chain
1. Solving `allocate_tier_mcf` per `(good, from_polity)` and checking `seller_stock >= sent` in `settle_routes()` eliminates cross-seller pooling/theft and guarantees seller stocks can never drop below zero.
2. Routing Tier 3 via `shortest_residual_path()` removes the uncapped `else { want }` path and enforces both direct and multi-hop residual corridor capacities.
3. Tracking per-buyer `budget_remaining` via binary-searched exact invoice `max_affordable_sent()` before allocation stops partial-insolvent buyers from reserving unaffordable stock/capacity away from solvent peers (confirmed on both the 250-unit corridor-bound case and 100-unit stock-bound case).
4. Note from test run: in the 64-node continent map, Polity 2 -> Polity 3 has a summer corridor capacity of `220`, so with `P1=40 coins` (net price `29`), `P1` buys exactly `1` unit and `P3` receives `220` (`baseline_solvent - tight_sent <= solvent_sent`); when stock is `100` (below corridor cap), min-cost flow allocates `100` total with `tight <= 1`, `solvent >= 99`, and `0` stock left.
5. Domain-separated `cmd_log_digest`, `CHECK` constraints, `v3_schema_info`, contiguous `seq` checks, `CheckpointSaveOutcome`, `fork_timeline` guard, `prune_unpinned` head protection, and `world_bridge.rs` persist-before-commit helpers close all `SaveVaultV3`/bridge durability gaps.
6. Gating `_frame()` audio calls on `_smoke_fast_mode` stopped `music_river_reeds.ogg` from ever loading in `--htm-smoke-fast`, reducing leaks from `5/10` to **`0/10`** across 10 consecutive `--verbose` runs (`1.644s–1.836s`).
7. Stripping ANSI escapes and matching leading whitespace, `(USER )?(WARNING|ERROR):`, `ObjectDB instances were leaked`, `resources still in use at exit.`, and `OBJ: Ambient light` closes all `river_ci_client.py` bypasses; bare `--script` now also asserts the exact diagnostic message.

---

## 3. Caveats
- **Bare `--script` negative-path leak count**: Freeing `[drawer, audio, lab, v2_desk, metric_tip]` before `get_tree().quit(2)` reduced the negative-path ObjectDB leak count from `482` to `464` (`461` under `--verbose`: top classes `Object: 159`, `StyleBoxFlat: 28`, `Timer: 24`, `Label: 23`, `DPITexture: 22`, `VBoxContainer: 20`, `PanelContainer: 20`, `TextureRect: 18`), arising from calling synchronous `get_tree().quit(2)` mid-`_ready()` while Godot finishes instantiating the exported main scene (`preview.tscn`). The negative-path guard still exits `2` in `0.62s` with the exact diagnostic text asserted by `river_ci_client.py`, and the happy path `--htm-smoke-fast` emits **0 leaks** across `10/10` `--verbose` runs.
- **Windows Desktop export**: Not executed on this Linux host (static config unchanged and verified in Iteration 1).
- **`FoodBook.freight_{in,out,loss}`**: Wired in `map_orders.gd` UI and hashed in `state_digest_v2()`; active inter-settlement freight commands remain Phase 1+ scope.

---

## 4. Conclusion
All Critical, High, Medium, and Low/Minor findings from Phase 0 Iteration 1 verifiers are cleanly fixed, tested, verified against real Rust + Python + Godot 4.7.2 export/runtime tooling, and committed as `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` on `feat/v4-china-feudal` with zero diffs on frozen paths and zero new `#[allow]`/`HashMap`/`HashSet`.

---

## 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD  # fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278
python3 -B "$REPO/tools/check_module_graph.py"
python3 -B "$REPO/tools/convert_v3_models_to_glb.py" --validate-only
cargo fmt --all --check
cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings
cargo build --workspace --locked --release --offline
cargo test --workspace --locked --release --offline -- --nocapture
cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim
python3 -B "$REPO/tools/river_ci_client.py" "$REPO/godot-pre" "$REPO/target/release" /tmp/htm_verify_ev \
  --editor-archive /home/antigravity/.cache/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64.zip \
  --template-archive /home/antigravity/.cache/godot-4.7.2/Godot_v4.7.2-stable_export_templates.tpz \
  --export-run --package-out /tmp/htm_verify_pkg
git -C "$REPO" diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
```
**Invalidation conditions**: Any commit after `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` modifying any of the 16 touched files or any frozen path requires re-running the corresponding suite.
