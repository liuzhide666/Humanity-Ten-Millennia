# Phase 0A Handoff Report — Rust Kernel, Storage V3.1, Calendar & Dual-Tally MCF (`worker_p0_rust_1`)

> **Commit**: `c3df0bab819b278eff3a9e518451a82755ba1613db809d5ca48ba374320a809a` on branch `feat/v4-china-feudal` (parent: `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`).
> **Summary**: All Phase 0A objectives complete and committed. `216` Rust tests passed (`0` failed, `2` pre-existing `QA1_ROOT` ignored), `clippy -D warnings` green, `fmt --check` green, `check_module_graph.py` green, `civ-proto-sim` dual-run PASS, `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=59` (`0.059 ms` vs `0.8 ms` budget), `SAVE_V3_LOAD_Y9500=0.141ms`, frozen paths and `Cargo.lock` untouched.

---

## 1. Observation

### 1.1 Branch & Offline Toolchain Bootstrap
- `git fetch origin '+refs/heads/feat/river-live:refs/remotes/origin/feat/river-live'` → `* [new branch] feat/river-live -> origin/feat/river-live`
- `git checkout -b feat/v4-china-feudal 734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e` → HEAD `734c0766...`
- `rustup component add --toolchain 1.100.1-x86_64-unknown-linux-gnu clippy` → installed cleanly.
- `cargo fetch --locked` → `Downloaded r-efi v7.2.0`, `Downloaded getrandom v0.4.4`.
- `cargo metadata --format-version 1 --locked --offline >/dev/null` → exit `0`.
- `python3 -B tools/check_module_graph.py` → exit `0` (exact allowed 8-crate graph preserved).

### 1.2 Exact Files Changed (`16 files changed, 2899 insertions(+), 141 deletions(-)`)
- `crates/civ-protocol/src/v2.rs`: `START_YEAR = -6_000`; aligned `E01NeolithicDawn` to `-6000..-5000` and `E02PotterySettlement` to `-5000..-4500` so `Q0` stays in `E01NeolithicDawn` (index `0`, avoiding spurious Q1 Dark Age transitions and Stage-1 trade-good gate bypass at `causal_world.rs:826`) and `Q24_000` maps to `"公元 1 年 · 春"`; updated calendar & epoch tests.
- `godot-pre/view/time_scale_control.gd`: line 5 `const START_YEAR := -6000`.
- `crates/civ-storage/src/save_v3.rs`: added `SAVE_V3_SCHEMA_MINOR = 1`, `v3_cmd_log` `STRICT` table, `append_cmd_log`, `load_cmd_log_since`, `load_cmd_log_from_quarter`, `latest_cmd_seq`, and unit test `v3_cmd_log_is_immutable_ordered_and_fails_closed_on_corruption`.
- `crates/civ-gameplay-proto/src/river_compact.rs` (**NEW**): `TallyState` 8-state machine, `ContractTerms`, `DualTallyContract` (left/right seal hashes), `buyer_can_afford_one_unit` early insolvency exclusion, `mcf_ssp_johnson` (pure integer SSP + Johnson potentials + Bellman-Ford fallback + `settled` DAG guard), `edge_capacity`/`edge_cost_bps`, `allocate_three_tier` (Tier 1/2 SSP+Johnson, Tier 3 Hamilton largest-remainder), `topology_has_river_crossing`.
- `crates/civ-gameplay-proto/src/lib.rs`: exported `pub mod river_compact;`.
- `crates/civ-gameplay-proto/src/river_works.rs`: added `TransferVoucher`, `AuditReceipt`, `PendingGrainDelta`; extended `FoodBook` with `opening`, `aid_in`, `aid_out`, `freight_in`, `freight_out`, `freight_loss`, `edict`, `transit_loss`, `closing`, `vouchers`, and `phase_residual_g()` while preserving all legacy JSON keys (`start`, `end`, `production`, `estate`, `demand`, `eaten`, `spoiled`, `kiln`, `protected`, `quarter`); updated `settle_works()` (`kind == 5`, `渡市互保`) to require `DualTallyContract::is_verified_delivery`.
- `crates/civ-gameplay-proto/src/ai_empires.rs`: replaced `BTreeMap::keys().find(...)` relief targeting with neediest non-war peer (`peer_avg < 18_000_000`, preferring allied or `trust_bps >= 3000`, donor capital `>= 1_000_000 g`).
- `crates/civ-gameplay-proto/src/topology.rs`: added 22-line `pair_cache_serde` helper on `GovernanceTopology::cache` so `serde_json` checkpoint serialization succeeds when tuple-keyed Dijkstra cache entries are present. *(Note: strictly outside frozen paths and outside `worker_p0_assets_ci_1` ownership.)*
- `crates/civ-gameplay-proto/src/causal_world.rs`:
  - Added `food_book_ring` (`VecDeque`, cap `32`), `audit_log` (`VecDeque`, cap `80`), `contracts`, `pending_grain_deltas`, `edict_grain_net_g`, `next_voucher_id`, and `pair_rel_serde` on `pairwise_relations`.
  - Recorded `TransferVoucher`s and `pending_grain_deltas` in `SendFamineRelief`, `AggressiveLevyNeglect`, `ResolveEvent` (fixing dropped `choice.grain_t`), and `ExecuteStage1Action`.
  - Moved `run_ai_quarter(self)` INSIDE conservation bracket in `step_quarter()`, flushed 8-phase `FoodBook` checking `phase_residual_g() == 0`, recomputed `army.supplied` from local food + supply link before `tick_supply()`, applied `FocusReward.{grain_t, mapi_bps, army_org_bps}` (updating capital `FoodBook` immediately so post-step `end == grain_stock_g`), replaced hardcoded `river_crossing: false` with `topology_has_river_crossing(&self.map.topology, anid, dnid)`, closed conservation formula with `transit_loss_delta`, `stage1_net_delta`, and `edict_net_delta`.
  - Wired `settle_routes()` to `DualTallyContract`, early insolvent-buyer exclusion, and `allocate_three_tier`.
  - Implemented full-field `state_digest_v2(&self) -> String` (`"HTM-V3.1-FULL|..."`) covering `works.kilns` unconditionally, `food_book`, `food_book_ring`, `last_shipments`, `contracts`, `pending_grain_deltas`, `audit_log`, `active_event_id`, `focus`, `politics` enactments/tiers, `stage1.cooldowns`, `market.goods` `tariff_bps`, full `trade_routes`/`diplomatic_plays`/`wars`/`pairwise_relations`/`embargoes`/`nodes` (`army.supplied`, `line.active_pm_id`, `granary_cap_g`, `goods`); delegated `state_digest()` to `state_digest_v2()`.
  - Exposed `to_checkpoint_bytes`, `from_checkpoint_bytes`, `encode_cmd_log_entry`, `decode_cmd_log_entry`.
- `crates/civ-gdext/src/world_bridge.rs`: added `v2_causal_save(slot)`, `v2_causal_load(slot)`, `v2_causal_resume(slot)` over `SaveVaultV3` (`strategy-v3/slot-{n}/save_v3.sqlite`, isolated from frozen `SAVE V2`), `&[u8]` `v3_cmd_log` append on committed `v2_causal_step`/`v2_causal_command` when bound to a slot, fail-closed digest verification on load/resume, and added `digest_v2`, `food_book_ring_len`, `audit_log_len`, `contracts` to `causal_snapshot_json` via `Map::insert` (preserving all legacy keys and avoiding `json!` recursion limit).
- `godot-pre/view/map_orders.gd`: added optional display line for non-zero `aid_in`/`aid_out`/`edict` while keeping all legacy `FoodBook` keys intact.
- Tests updated/added:
  - `crates/civ-gameplay-proto/tests/river_live.rs`: updated `five_quarter_workshop_and_ledger_identity` to assert full 8-phase identity & `phase_residual_g() == 0`.
  - `crates/civ-gameplay-proto/tests/site101_ledger.rs` (**NEW**): mirrors `verify.py` (12 seeds × 4 routes × 25q; dual-run byte identity, Q11 crossover 12/12, 0 unmet shortfall, 0 pre/post gaps, R2==R3 parity).
  - `crates/civ-gameplay-proto/tests/p0_ledger_conservation.rs` (**NEW**): forced `+992,000 g` Site 101 relief voucher closure, `ResolveEvent`/`FocusReward` fixes, 16-seed × 40q deterministic fuzz, real `river_crossing` & dynamic `army.supplied` attrition.
  - `crates/civ-gameplay-proto/tests/p0_save_resume.rs` (**NEW**): full-field `state_digest_v2` sensitivity across all previously omitted fields + mid-quarter checkpoint & `cmd_log` replay byte equivalence.
  - `crates/civ-gameplay-proto/tests/p0_river_compact.rs` (**NEW**): dual-tally transitions & tamper rejection, `渡市互保` tally verification, early insolvent-buyer exclusion, `mcf_ssp_johnson` Bellman-Ford/edge-cap/winter/3-tier tests, 64-node continent latency benchmark.

### 1.3 Canonical Verification Output (`task-178`, exit code `0`)
- `TOTAL_PASSED=216 FAILED=0 IGNORED=2` (up from `205` tests on `734c0766`; `+11` new tests, `2` ignored are pre-existing `qa1_18`/`qa1_19` requiring `QA1_ROOT`).
- `BENCH_64_ANNUAL=0.358ms BENCH_64_DECADE=3.578ms`
- `M1-G01 trajectories=10 quarters=8460 rng_records=147848` (`ok`)
- `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=59` (`0.059 ms`, SLA `<= 0.8 ms`)
- `site101_twelve_seeds_four_routes_zero_gaps_and_q11_crossover ... ok`
- `AUDIT_100x100YR seeds=100 pop_err=0 grain_err=0 extinct=0`
- `SAVE_V3_LOAD_Y9500=0.141ms delta=120`
- `civ-proto-sim`:
  - `agriculture DUAL_RUN=PASS REPLAY_SHA256="b493e9577d7a0270eff14fa2092a32be169c79cc96e9ffeaf2205f39fb7b67d3" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
  - `autonomy DUAL_RUN=PASS REPLAY_SHA256="fbc80d1cc0e49186620165b686595881455f888124a4a334888d5401c43d9763" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
- Static rule audit:
  - `#[allow]` hits: exact pre-existing `2` (`crates/civ-core/src/ziggurat.rs:3`, `crates/civ-gameplay-proto/src/ai_planner.rs:331`). **0 new**.
  - `HashMap`/`HashSet` hits: exact pre-existing `2` code hits (`crates/civ-protocol/src/model.rs:3,458`, `crates/civ-core/src/recording.rs:381`). **0 new**.
  - Frozen path check: `FROZEN_PATHS_CLEAN` (zero edits to `civ-core/`, `civ-math/`, `civ-storage/src/{vault,frame,location}.rs`, `valley_012/`, `Cargo.toml`, `Cargo.lock`).

---

## 2. Logic Chain
1. Moving `run_ai_quarter(self)` inside the conservation bracket and tracking `pending_grain_deltas` + `TransferVoucher`s across `SendFamineRelief`, `AggressiveLevyNeglect`, `ResolveEvent`, `ExecuteStage1Action`, and `FocusReward` closed both the legacy `+992,000 g` phantom aid gap and the silent `choice.grain_t` / `FocusReward` drops (`p0_ledger_conservation.rs` + `site101_ledger.rs` 0 gaps across 12×4×25×64 settlement-quarters).
2. Catching the `river_live.rs:77` assertion failure (`23119228` vs `21119228`, exact `-2,000,000 g` AI Stage-1 edict spend now recorded in `b.edict`) proved the old 5-term ledger was masking real decree grain flows.
3. Adding `settled` node tracking in `mcf_ssp_johnson` prevented zero-cost cycles in Dijkstra's `prev_node` tree (discovered immediately by `q306` hanging, then passing in `0.15s` with `59 us` 64-node median latency).
4. Adding `pair_rel_serde` (`causal_world.rs`) and `pair_cache_serde` (`topology.rs`) fixed a real `serde_json` failure (`key must be a string`) caught by `p0_save_resume.rs`, enabling lossless JSON checkpoints for `SaveVaultV3` without adding any external crates.
5. Aligning `E01NeolithicDawn` to `-6000..-5000` alongside `START_YEAR = -6_000` preserves `Q0 -> E01NeolithicDawn` (`公元前 6000 年 · 春`) and `Q24_000 -> 公元 1 年 · 春` with zero spurious Q1 age transitions.

---

## 3. Caveats
- **Asset/Godot/CI scope**: `v3_models/`, `map_reliefs/`, `export_presets.cfg`, `atlas.gd`, `v3_model_gallery.gd`, `v2_continent_map.gd`, `river_ci_client.py`, `generate_v2_assets.py`, `bake_map_reliefs.py`, `qa/` were intentionally NOT touched (owned by `worker_p0_assets_ci_1`).
- **`civ-gdext` runtime integration**: `v2_causal_save`/`load`/`resume` compiled cleanly against Godot 4.7 bindings with zero warnings, and both underlying pieces (`SaveVaultV3` V3.1 + `v3_cmd_log` in `civ-storage`, `StrategyWorldV2` byte codec + `state_digest_v2` replay in `civ-gameplay-proto`) are tested in Rust; end-to-end Godot runtime execution of `HtmWorld.v2_causal_save/load/resume` should be exercised once `worker_p0_assets_ci_1` stands up the Godot 4.7.2 CI runner.
- **`topology.rs` minor addition**: Added `pair_cache_serde` (22 lines) strictly to fix tuple-key `serde_json` failure during `StrategyWorldV2::to_checkpoint_bytes()`.
- **Untracked metadata**: `.agents/` and `PROJECT.md` remain untracked and excluded from the commit.

---

## 4. Conclusion
Phase 0 Subtask 0A is **COMPLETE** and cleanly committed at `c3df0bab819b278eff3a9e518451a82755ba1613db809d5ca48ba374320a809a` on `feat/v4-china-feudal`. `worker_p0_assets_ci_1` can build Phase 0B directly on top of this commit, and `river_ci_client.py` (which archives `HEAD`) will automatically pick up these Phase 0A changes.

---

## 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD   # c3df0bab819b278eff3a9e518451a82755ba1613db809d5ca48ba374320a809a
git -C "$REPO" diff --stat 734c0766..HEAD
python3 -B "$REPO/tools/check_module_graph.py"
cargo fmt --all --check
cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings
cargo build --workspace --locked --release --offline
cargo test --workspace --locked --release --offline -- --nocapture
cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim
```
**Invalidation conditions**: Any subsequent commit modifying `crates/` or `Cargo.lock` or `godot-pre/view/{time_scale_control,map_orders}.gd` invalidates the exact commit hash and test totals above.
