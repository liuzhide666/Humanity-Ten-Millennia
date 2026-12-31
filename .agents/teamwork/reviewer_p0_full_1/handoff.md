# Phase 0 Primary Full-Suite Review & Adversarial Audit (`reviewer_p0_full_1`)

> **Reviewed Commit**: `feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` (diff base: `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`).
> **Integrity Check**: **CLEAN** — zero hardcoded test outputs, zero facade/dummy implementations, zero cheating shortcuts, zero new `#[allow]` / `HashMap` / `HashSet`, zero frozen-path diffs.
> **Verdict**: **`REQUEST_CHANGES`** (0 Critical, **3 Major**, 5 Minor findings in newly added Phase 0 Rust code).

---

## Review Summary

The full Rust verification suite passed cleanly on `c0a2dd2` (`216 passed / 0 failed / 2 pre-existing ignored`, `clippy -D warnings` exit 0, `fmt --check` exit 0, `check_module_graph.py` exit 0, `civ-proto-sim` dual-run PASS), and the 8-phase `FoodBook` conservation fix, `ResolveEvent`/`FocusReward` fixes, `START_YEAR = -6_000` alignment, `DualTallyContract`, `渡市互保` check, and frozen-path integrity all passed independent verification.

However, adversarial code review surfaced **3 Major correctness/robustness defects** directly within the Phase 0 contract surfaces that should be fixed before building Phase 1 on top:
1. **`world_bridge.rs`**: silent `v3_cmd_log` command drops after `v2_causal_load`, unconditional `Err(_)` snapshot fallback on `v2_causal_save`, and silent swallowing of `append_cmd_log` / `record_head_quarter` errors.
2. **`state_digest_v2`** (`causal_world.rs`): omits multiple genuinely mutable simulation fields (`p.politics.strata`, `p.politics.movements`, `p.stage1.total_executions`, `n.age_quarters`, `n.livestock`, `n.army.mobilized_by_slot`, earlier `audit_log` entries, full `food_book_ring` fields, market order/price state, etc.) despite claiming `"HTM-V3.1-FULL"` / `A2` equivalence.
3. **`allocate_three_tier` Tier 3** (`river_compact.rs`): completely bypasses river/ferry/corridor capacity limits whenever `(from_site, to_site)` is not a single direct directed edge in `edge_caps` (which affects multi-hop inter-capital routes on the 64-node map).

---

## 1. Observation

### 1.1 Independent Full Rust Verification Suite (`task-13`, exit `0`)
All 5 canonical commands were run independently on `c0a2dd2`:
```text
TOTAL_PASSED=216 FAILED=0 IGNORED=2
MODULE_GRAPH_EXIT=0
FMT_EXIT=0
CLIPPY_EXIT=0
BENCH_64_ANNUAL=0.344ms BENCH_64_DECADE=3.444ms
M1-G01 trajectories=10 quarters=8460 rng_records=147848
MCF_SSP_JOHNSON_64NODE_MEDIAN_US=66
test site101_twelve_seeds_four_routes_zero_gaps_and_q11_crossover ... ok
AUDIT_100x100YR seeds=100 pop_err=0 grain_err=0 extinct=0
SAVE_V3_LOAD_Y9500=0.189ms delta=120
TEST_EXIT=0
agriculture DUAL_RUN=PASS REPLAY_SHA256="b493e9577d7a0270eff14fa2092a32be169c79cc96e9ffeaf2205f39fb7b67d3" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"
autonomy DUAL_RUN=PASS REPLAY_SHA256="fbc80d1cc0e49186620165b686595881455f888124a4a334888d5401c43d9763" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"
PROTO_SIM_EXIT=0
```

### 1.2 Frozen Paths, Static Rules & Diff Scope
- `git diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock` → **empty (0 files modified)**.
- `rg -n '#!?\[allow' crates/`: exact pre-existing 2 code hits (`crates/civ-core/src/ziggurat.rs:3:#![allow(clippy::excessive_precision)]`, `crates/civ-gameplay-proto/src/ai_planner.rs:331:#[allow(clippy::too_many_arguments)]`) + 2 doc-comment lines. **0 new**.
- `rg -n '\b(HashMap|HashSet)\b' crates/`: exact pre-existing code hits (`crates/civ-protocol/src/model.rs:3,458`, `crates/civ-core/src/recording.rs:381`) + 2 doc-comment lines. **0 new**.
- Diff stat on requested scope: `16 files changed, 2899 insertions(+), 141 deletions(-)`.
- Working tree strictly untouched (`git status --short`: only untracked `.agents/` and `PROJECT.md`).

### 1.3 Findings (Ranked by Severity)

#### [Major] Finding 1 — Silent `v3_cmd_log` command drops after `v2_causal_load`, unconditional `Err(_)` fallback in `v2_causal_save`, and swallowed write errors
- **Where**: `crates/civ-gdext/src/world_bridge.rs:437-455`, `493-511`, `566-592`, `1134-1244`.
- **What (directly observed)**:
  1. `v2_causal_load(slot)` calls `load_strategy_slot(slot, false)` (`L599`), which sets `self.v2_causal_cmd_seq = last_seq` where `last_seq = env.cmd_seq` (`L1160`, `L1243`). When `v3_cmd_log` already contains entries with `seq > env.cmd_seq` (from prior commands or a mid-quarter `Snapshot`), subsequent `v2_causal_command`/`v2_causal_step` calls compute `next_seq = self.v2_causal_cmd_seq + 1` (`L438`, `L494`), hit `"refusing to overwrite immutable cmd_log ..."` inside `SaveVaultV3::append_cmd_log`, and **silently discard the error** via `.is_ok()` without incrementing `self.v2_causal_cmd_seq` or returning an error. Every subsequent command/step on that slot fails to persist silently.
  2. `v2_causal_save(slot)` matches `Err(_)` from `vault.save_checkpoint(...)` unconditionally (`L566`) and writes a `CmdLogRecord::Snapshot` into `v3_cmd_log`:
     - Any non-collision error (e.g., disk full, lock timeout, corrupt existing file) is masked as a conflict fallback.
     - Opening a *different* world/seed and saving to an occupied slot at the same quarter `q` silently grafts the new world's snapshot onto the old world's `v3_cmd_log`, while `v2_causal_load(slot)` (which ignores `v3_cmd_log`) still returns the *old* checkpoint!
  3. `v2_causal_step` (`L443-453`) and `v2_causal_command` (`L499-509`) swallow all `open_strategy_v3_vault` / `append_cmd_log` / `record_head_quarter` errors, allowing a single transient SQLite lock/I/O error to create a silent hole in `v3_cmd_log` that breaks future `v2_causal_resume` with a digest mismatch. `v2_causal_save` also ignores `record_head_quarter` errors (`let _ = ...` at `L555`, `L582`).
- **Why**: Breaks Phase 0 `SaveVaultV3` V3.1 + `v3_cmd_log` durability/resume contract in real interactive play (masked in `--htm-smoke-fast` because smoke tests only save/load/resume once on fresh slot `9`).
- **Suggestion**:
  - Track `slot` + `world_seed` binding cleanly; refuse overwriting a slot with a different seed unless explicitly requested (or use a monotonically increasing `latest_cmd_seq` only within a matching timeline).
  - After `v2_causal_load(slot)` (when `replay_cmd_log == false`), either start a new fork/world_id or reject/advance past existing `v3_cmd_log` entries — do NOT leave `v2_causal_cmd_seq` pointing at a colliding `seq`!
  - Distinguish checkpoint-immutability conflict from I/O errors in `SaveVaultV3::save_checkpoint` (or return a structured error/enum), and surface `append_cmd_log`/`record_head_quarter` failures explicitly in the JSON response (or roll back the staged state).
  - Add a Rust/GDExt regression test covering: `save(q5) -> cmd -> step -> load(q5) -> cmd2 -> resume`, and `save(q5) -> cmd -> save(q5) -> load(q5)`!

#### [Major] Finding 2 — `state_digest_v2` omits genuinely mutable simulation fields despite `"HTM-V3.1-FULL"` claim
- **Where**: `crates/civ-gameplay-proto/src/causal_world.rs:2506-2640`.
- **What (directly observed by cross-checking every field of `StrategyWorldV2` and nested structs)**:
  - `p.politics.strata` (`clout_bps`, `satisfaction_bps` — directly mutated by `GrantPrivilege` at `causal_world.rs:858` and `SuppressMovement` at `causal_world.rs:862`!), `p.politics.movements` (support/activism), `p.politics.laws_passed_count`.
  - `p.stage1.total_executions` (regression: was hashed in V3.0 `state_digest`, dropped in V3.1).
  - `p.civ.last_epoch_evaluated`, `p.civ.triumphs`.
  - `p.market.customs_union_leader`, `p.market.trade_income_last_q`, `p.market.tariff_revenue_last_q`, `p.market.gdp_estimate`, and per-good `st.{buy_orders, sell_orders, price_ratio_bps, price_coins, shortage_penalty_bps}`.
  - `n.age_quarters` (only the global sum `total_population()` is hashed; shifting citizens between age brackets or between equal-pop nodes is undetected!), `n.livestock.herd_head`, `n.line.level`, `n.army.mobilized_by_slot` (only `total_troops()`), `n.army.equip_ratio_bps`, `n.proximity_bps`, `n.local_grain_price_coins`, `n.market_access_bps`.
  - `food_book_ring`: lines `2541-2550` hash only 7 fields (`opening, aid_in, aid_out, edict, production, spoiled, closing`) + first entry's `quarter`; omit `freight_in, freight_out, freight_loss, transit_loss, estate, demand, eaten, protected, kiln, vouchers, start, end`, and per-node `quarter`.
  - `audit_log`: lines `2556-2560` hash only `len()` and `back()` (mutations to indices `0..len-1` are undetected).
  - Top-level mirrors `self.legitimacy_bps`, `self.unity_bps`, `self.strata`, `self.laws`, `self.relations`, plus `p.is_rebel` and `p.origin_polity`.
- **Why**: A2 replay/save-resume verification relies on `state_digest_v2` detecting *any* state divergence. In particular, `GrantPrivilege`/`SuppressMovement` mutate `strata`/`movements`, and `p0_save_resume.rs` only tests the 11 fields added in Phase 0.
- **Suggestion**: Hash all remaining simulation-relevant mutable fields (`strata`, `movements`, `laws_passed_count`, `stage1.total_executions`, `age_quarters` compactly, `livestock`, `line.level`, `army.mobilized_by_slot`, `army.equip_ratio_bps`, full `market` goods state, full `food_book_ring` & `audit_log`, `is_rebel`/`origin_polity`, top-level mirrors, `triumphs`, `last_epoch_evaluated`), and expand `p0_save_resume.rs` to mutate each. (Note: `chronicle` is presentation-only and can remain excluded if documented.)

#### [Major] Finding 3 — `allocate_three_tier` Tier 3 bypasses ferry/corridor capacity limits for non-adjacent routes
- **Where**: `crates/civ-gameplay-proto/src/river_compact.rs:739-746`.
- **What (directly observed)**:
  ```rust
  let got = if let Some(cap) = edge_caps.get_mut(&(r.from_site, r.to_site)) {
      let take = want.min(*cap).max(0);
      *cap -= take;
      take
  } else {
      want
  };
  ```
- **Why**: For any multi-hop route (most inter-capital trade routes across the 64-node continent map!) or any reverse-direction query not stored as a direct `(from_site, to_site)` key in `edge_caps`, `edge_caps.get_mut(...)` returns `None`, so `got = want` — completely bypassing all seasonal river/ferry/pass capacity limits even when every connecting corridor has `residual_cap == 0` after Tiers 1 & 2! The unit test in `p0_river_compact.rs:190` only tested a direct edge `(1, 3)`.
- **Suggestion**: Route Tier 3 allocations through shortest-path bottleneck capacity checking (consuming min residual edge capacity along a deterministic path) or through `allocate_tier_mcf` with proportional Hamilton caps on each request's demand edge, returning `0` when no unblocked path exists. Add a multi-hop test (`1 -> 2 -> 3`) verifying Tier 3 cannot bypass saturated intermediate edges.

#### [Minor] Finding 4 — `mcf_ssp_johnson` lacks negative-cycle detection and uses unchecked `pi[sink] - pi[source]`
- **Where**: `crates/civ-gameplay-proto/src/river_compact.rs:342-370`, `398-400`, `439`.
- **What**: Bellman-Ford runs `node_count.saturating_sub(1)` passes without checking if any residual edge can still relax (negative-cost cycle). If a reachable negative cycle exists, `rc.max(0)` (`L399`) silently clamps negative reduced costs to `0`, producing invalid paths and wrong `total_cost`. Line `439` uses unchecked `pi[sink] - pi[source]` (can panic under `overflow-checks = true` on extreme costs) inside an otherwise saturating expression.
- **Note**: Zero-cost cycles ARE correctly prevented by the `settled[e.to]` DAG guard (`L390-396`), and all current `allocate_tier_mcf` callers use non-negative costs (`base_cost_bps`, `winter_penalty_bps`).
- **Suggestion**: Use `pi[sink].saturating_sub(pi[source])` on line `439`, and either add an explicit `debug_assert!`/negative-cycle check returning `Result<McfResult, String>` (or document non-existence of negative cycles as a strict precondition).

#### [Minor] Finding 5 — `topology_has_river_crossing` BFS is directed-only for non-adjacent pairs
- **Where**: `crates/civ-gameplay-proto/src/river_compact.rs:778-788`.
- **What**: Direct check tests `(from, to)` or `(to, from)`, whereas the multi-hop BFS inserts only `e.from -> e.to`. On `world_gen_v2` maps, reciprocal `RiverDownstream`/`RiverUpstream` pairs exist so impact is currently low; on asymmetric topologies, reverse multi-hop queries return `false`.
- **Suggestion**: Populate `adj` bidirectionally (or match the contract explicitly) for non-adjacent crossing checks.

#### [Minor] Finding 6 — `SaveVaultV3` minor schema version not persisted in SQLite
- **Where**: `crates/civ-storage/src/save_v3.rs:16, 83`.
- **What**: `SAVE_V3_SCHEMA_MINOR = 1` is a Rust constant, while `PRAGMA user_version=3;` stays `3`. External auditors must inspect `sqlite_master` for `v3_cmd_log` to tell V3.0 from V3.1.
- **Suggestion**: Record `schema_minor` in `v3_meta` or a metadata key/value row in Phase 1.

#### [Minor] Finding 7 — `MAX_QUARTER_INDEX = 40_000` not realigned with `START_YEAR = -6_000`
- **Where**: `crates/civ-protocol/src/v2.rs:10`, `godot-pre/view/time_scale_control.gd:6`, `godot-pre/view/v2_millennia_desk.gd:183`.
- **What**: `Q24_000` correctly formats as `"公元 1 年 · 春"` and `Q31_996` as `"公元 2000 年 · 岁次"`, while `Q40_000` maps to `raw_year = 4000` (beyond `EpochId::E10IndustrialModern.end_year() = 2000`). Preserving `40_000` kept the existing `default_config_and_constants_valid` test green, so this is safe to realign in Phase 1/2 if desired.

#### [Minor] Finding 8 — Early insolvency guard & minor Phase 0 scope notes
- `causal_world.rs:1802, 1858`: `buyer_can_afford_one_unit` excludes buyers unable to afford `1` unit; buyers who can afford `1` unit but `< delivered` still reserve stock/ferry capacity and later default without reallocating those slots.
- `river_works.rs` / `causal_world.rs:2065-2071`: `FoodBook.{freight_in, freight_out, freight_loss}` are defined and checked in `phase_residual_g()`, though currently always `0` in Phase 0 (no inter-settlement grain freight command yet).
- `ai_empires.rs:322`: `other_nodes.iter().sum::<i64>()` could theoretically overflow at extreme values (prefer `i128`).
- `p0_ledger_conservation.rs` / `site101_ledger.rs`: verified `0 g` gap across `12×4×25` Site 101 runs, forced `+992,000 g` relief voucher closure, `ResolveEvent`/`FocusReward` fixes, and `16×40` fuzz runs.

---

## Verified Claims
- `python3 -B tools/check_module_graph.py` → verified via independent run → **PASS** (exit 0)
- `cargo fmt --all --check` → verified via independent run → **PASS** (exit 0)
- `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings` → verified via independent run → **PASS** (exit 0)
- `cargo test --workspace --locked --release --offline -- --nocapture` → verified via independent run → **PASS** (`216 passed, 0 failed, 2 ignored`; `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=66 <= 800 us`; `SAVE_V3_LOAD_Y9500=0.189ms`; `BENCH_64_ANNUAL=0.344ms`; `AUDIT_100x100YR pop_err=0 grain_err=0 extinct=0`)
- `civ-proto-sim` dual-run → verified via independent run → **PASS** (`agriculture` & `autonomy` exact SHA-256 match to worker handoff)
- Frozen paths zero diff → verified via `git diff --name-only` → **PASS**
- Zero new `#[allow]` / `HashMap` / `HashSet` → verified via `rg` → **PASS**
- `START_YEAR = -6_000` (`Q24_000 == "公元 1 年 · 春"`, `E01NeolithicDawn = -6000..-5000`) → verified via `v2.rs` + `time_scale_control.gd` + unit tests → **PASS**
- 8-phase `FoodBook` + `FoodBookRing(32)` + `TransferVoucher` + `run_ai_quarter` inside conservation bracket + relief targeting fix + `ResolveEvent`/`FocusReward`/`river_crossing`/`army.supplied` → verified via code diff + `site101_ledger.rs` + `p0_ledger_conservation.rs` → **PASS**
- `DualTallyContract` + `渡市互保` check + zero-cost cycle `settled` guard → verified via `river_compact.rs` + `river_works.rs` + `p0_river_compact.rs` → **PASS**
- Full-field `state_digest_v2` → verified via struct-by-struct audit → **FAIL** (Finding 2)
- `allocate_three_tier` Tier 3 corridor capacity enforcement → verified via code audit → **FAIL** (Finding 3)
- `world_bridge.rs` `v2_causal_save`/`load`/`resume` + `v3_cmd_log` robustness → verified via trace audit → **FAIL** (Finding 1)

## Challenge Summary (Adversarial Stress-Testing)
**Overall risk assessment**: **HIGH** (until Major Findings 1–3 are closed before Phase 1).
- `load(slot)` then `command` → predicted: silent `seq` collision dropped by `.is_ok()` → **FAIL** (Finding 1)
- Save different seed at occupied `(slot, q)` → predicted: silently appended as `Snapshot` to old timeline while `load()` returns old checkpoint → **FAIL** (Finding 1)
- Mutate `politics.strata` / `age_quarters` / `audit_log[0]` → predicted: identical `state_digest_v2` → **FAIL** (Finding 2)
- Multi-hop Tier 3 route over saturated edge `1->2->3` → predicted: `edge_caps.get_mut(&(1,3))` is `None`, grants full `want` → **FAIL** (Finding 3)
- Negative-cost cycle in `mcf_ssp_johnson` → predicted: silent `rc.max(0)` corruption → **Minor risk** (Finding 4; current callers use non-negative costs)
- Zero-cost cycle in `mcf_ssp_johnson` → prevented by `settled[e.to]` DAG guard → **PASS**
- `DualTallyContract` tampered right tally hash → rejected by `is_verified_delivery()` → **PASS**

## Coverage Gaps / Unverified Items
- **Godot 4.7.2 runtime & asset CI (`worker_p0_assets_ci_1` scope)** — not re-run by this reviewer (scoped to Rust suite + `time_scale_control.gd`/`map_orders.gd` diffs; separate parallel verifier expected for Godot/GLB/export/smoke).
- **Windows desktop export** — not executed on this Linux host (per `worker_p0_assets_ci_1` caveat).
- **Runtime end-to-end test of `HtmWorld.v2_causal_save`/`load`/`resume` over Finding 1 attack sequence** — analyzed via exact code trace; recommend adding a dedicated regression test after fixing Finding 1.

---

## 2. Logic Chain
1. Independent execution of all 5 Rust suite commands (`task-13`) and static/frozen-path audits confirmed every claimed metric on `c0a2dd2` and ruled out integrity violations.
2. Tracing `world_bridge.rs` across `load -> command -> resume` and `save(occupied q)` exposed concrete silent data-loss/corruption paths (`v2_causal_cmd_seq` collision swallowed by `.is_ok()`, unconditional `Err(_)` snapshot fallback).
3. Exhaustive struct-field comparison of `StrategyWorldV2` (and nested structs) against `state_digest_v2()` exposed genuinely mutable gameplay fields missing from the digest (including `politics.strata`, `movements`, `stage1.total_executions`, `age_quarters`, `livestock`, `mobilized_by_slot`, earlier `audit_log` entries, and `food_book_ring` fields).
4. Reading `allocate_three_tier` line-by-line exposed that Tier 3 checks only direct `(from_site, to_site)` edges and defaults to uncapped `want` on `None` — bypassing corridor caps on multi-hop routes.
5. Because all 3 Major findings affect core Phase 0 contracts (`SaveVaultV3`/`v3_cmd_log`, `state_digest_v2`, and capacity-constrained MCF allocation) and are straightforward to fix before Phase 1 expands topology to 216 nodes, the objective verdict is **`REQUEST_CHANGES`**.

## 3. Caveats
- Godot 4.7.2 import/probe/export/smoke-fast artifacts from `worker_p0_assets_ci_1` were not re-executed here (parallel verifier lane).
- No repo files were edited; no scratch files were left behind.

## 4. Conclusion
**Verdict: `REQUEST_CHANGES`** on `feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`.
Actionable remediation before Phase 1:
1. Fix Finding 1 in `crates/civ-gdext/src/world_bridge.rs` (and add `load->cmd->resume` + same-quarter overwrite/different-seed regression tests).
2. Fix Finding 2 in `crates/civ-gameplay-proto/src/causal_world.rs` (`state_digest_v2` full mutable state coverage + expanded `p0_save_resume.rs` tests).
3. Fix Finding 3 in `crates/civ-gameplay-proto/src/river_compact.rs` (multi-hop Tier 3 capacity enforcement + multi-hop test).
4. Optionally address Minor Findings 4–8 (at minimum `saturating_sub` on `river_compact.rs:439`).

## 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD   # c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264
python3 -B "$REPO/tools/check_module_graph.py"
cargo fmt --all --check
cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings
cargo test --workspace --locked --release --offline -- --nocapture
cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim
git -C "$REPO" diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
```
Files to inspect for the 3 Major findings:
- `crates/civ-gdext/src/world_bridge.rs:437-455, 493-511, 566-592, 1134-1244`
- `crates/civ-gameplay-proto/src/causal_world.rs:2506-2640`
- `crates/civ-gameplay-proto/src/river_compact.rs:739-746`

**Invalidation conditions**: Any fix commit modifying `world_bridge.rs`, `causal_world.rs`, `river_compact.rs`, `save_v3.rs`, or tests requires re-running the verification suite and re-auditing the fixed lines.
