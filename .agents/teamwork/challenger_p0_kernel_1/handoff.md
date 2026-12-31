# Phase 0A Adversarial Verification Report — `challenger_p0_kernel_1`

> **Commit Audited**: `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` (`feat/v4-china-feudal`, containing Phase 0A `c3df0ba` and Phase 0B `ba0290b..c0a2dd2`)
> **Verdict**: **`REQUEST_CHANGES`**
> **Overall Risk Assessment**: **HIGH** (1 Critical live inventory/conservation bug in `allocate_tier_mcf`, 3 High bugs across Tier 3 capacity bypass, `SaveVaultV3` tamper/integrity gaps, and `state_digest_v2` blind spots, plus Medium/Low defects).

---

## 1. Observation

All adversarial checks were executed in an isolated temporary Rust probe crate compiled against the repository crates (`--release --offline`, `CARGO_TARGET_DIR` inside scratch dir). The repository working tree remained strictly read-only (`git status --short`: only pre-existing `?? .agents/` and `?? PROJECT.md`; scratch dir deleted and confirmed absent).

### 1.1 `mcf_ssp_johnson`, `allocate_three_tier`, `DualTallyContract` (`crates/civ-gameplay-proto/src/river_compact.rs`)
- **Lines 288–458 (`mcf_ssp_johnson`)**:
  - 500-case randomized fuzz against independent Bellman-Ford SSP oracle (non-negative + acyclic negative costs, parallel edges, zero-cap edges): `mismatches=0`.
  - Zero-cost cycle: `flow=5 cost=0 (expected 5, 0)`.
  - Capacity `i64::MAX`, `max_flow=10`: `flow=10 cost=10`.
  - **INF sentinel collision (`river_compact.rs:340,409`)**: `Cost == i64::MAX/4: flow=0 (expected 5 if no INF collision, ACTUAL=0)`.
  - **Negative-cost cycle (`river_compact.rs:342–370,398–399`)**: no cycle detection; silently returns `flow=5 cost=55 edge_flows=[5, 0, 5]` (true cost is unbounded/negative).
- **Lines 497–673 (`allocate_tier_mcf`) + `causal_world.rs:1879` — CRITICAL Cross-Seller Stock Contamination & Negative Stock**:
  - In a single shared multi-seller graph per `StrategicGood`, all seller nodes feed the shared topology graph, and all request nodes pull from it.
  - Direct allocator reproducer (`seller1_avail=100`, `seller2_avail=0`, `req1: P1->P4 want 1`, `req2: P2->P3 want 100`):
    ```
    [A] CROSS-SELLER THEFT/DUPLICATION: seller1_avail=100, seller2_avail=0, req1(from P1, want 1)=1, req2(from P2, want 100)=99
        After settle_routes deduction: seller1_stock=99 (lost 99? NO, still has 99!), seller2_stock=0, buyer3_received=99 -> +99 DUPLICATED GRAIN!
    ```
  - **Live `StrategyWorldV2` reproducer** (`seed=600_040`, `P1=100 Copper`, `P2=0 Copper`, `P3` buys from `P1`, `P4` buys from `P2`):
    ```
    [E] LIVE StrategyWorldV2 CROSS-SELLER COPPER THEFT/DUPLICATION:
        Before: P1=100, P2=0, P3=0, P4=0 (total=100)
        r_legit(P1->P3)=Some(Shipment { sent: 25, delivered: 25, lost: 0, paid: 1013, duty: 112 })
        r_empty(P2->P4)=Some(Shipment { sent: 25, delivered: 25, lost: 0, paid: 1013, duty: 112 })
        After:  P1=75, P2=-25, P3=25, P4=25 (total_with_loss=100)
    ```
    `P2` literally goes to **`Copper stock = -25`** and pockets `1,013` coins for goods it never owned!
- **Lines 740–746 (`allocate_three_tier` Tier 3) — HIGH Corridor Capacity Bypass**:
  - When there is no **direct** edge `(r.from_site, r.to_site)`, Tier 3 hits `else { want }`.
  - Verbatim output (`1->2->3`, winter `MountainPass` cap `40` completely saturated by Tier 1):
    ```
    [1.7] TIER 3 CORRIDOR BYPASS (winter pass cap=40): tier1_got=40 res_cap_1_2=0 res_cap_2_3=0 tier3_got=200 (expected 0!)
    ```
- **Lines 221–230 (`buyer_can_afford_one_unit`) + `causal_world.rs:1802,1858` — HIGH Partial-Insolvency Capacity/Stock Leak**:
  - Early exclusion only checks affordability of **1 unit**, not `requested_qty` (or cumulative buyer cash across multiple routes).
  - Verbatim live `StrategyWorldV2` output (Copper, Tier 2, `vol=250`, `p1_treasury=40` [enough for 1 unit at `29`], `p3_treasury=10000`, `seller2_stock=250`):
    ```
    [B2] Copper (Tier 2, vol=250, p1_treasury=40, p3_treasury=10000, seller2_stock=250): can_afford_1=true p1_state=Defaulted p1_ship=None p3_ship=Some(220) seller2_stock_left=30
    ```
    The partially insolvent buyer defaulted *after* allocation, leaking `30` units of stock/corridor capacity away from solvent buyer `P3`.
- **Lines 163–190, 205–214 (`DualTallyContract`) — MEDIUM Seal Integrity Gaps**:
  - `compute_tally_hash` hashes unclamped `terms.contracted_qty`, while struct stores `terms.contracted_qty.max(0)`:
    ```
    [1.9a] Negative contracted_qty hash mismatch: stored_seal=15067668109580051262 recomputed_from_clamped=2379754241638031256 equal=false
    ```
  - `is_verified_delivery()` only compares `left_tally_hash == right_tally_hash` without recomputing `compute_tally_hash(...)` or checking `delivered_qty <= contracted_qty` or `from_polity != to_polity`:
    ```
    [1.9b] Forged matching seals (0==0) + tampered from_polity=999 + delivered=100>contracted=0: is_verified_delivery=true
    ```
- **Lines 318–329 (`river_works.rs`)**: `settle_works()` for `渡市互保` (`kind == 5`) checks `r.from_polity == peer && r.to_polity == owner` and `contract.is_verified_delivery()`, **not** `contract.from_polity == peer && contract.to_polity == owner`. Normal step passes (`done=1 contract_state=Completed delivered=25`).
- **Lines 766–811 (`topology_has_river_crossing`)**: direct edge check is undirected, BFS fallback is directed-only:
  ```
  [1.11] topology_has_river_crossing directed asymmetry: 1->3=true vs 3->1=false
  ```

### 1.2 8-Phase `FoodBook` & Conservation (`causal_world.rs`, `river_works.rs`, `ai_empires.rs`)
- Intra-quarter multi-command burst on Q4 (`SendFamineRelief` in+out + `ResolveEvent` + `AggressiveLevyNeglect` + `ExecuteStage1Action` + `FocusReward` `HYD_1_DIKE` `+12M`):
  ```
  [2.1] Burst Q4 (s1=Ok(())): pop_err=0 grain_err=0 prev=24945187 open=24945187 aid_in=992000 aid_out=500000 edict=20272605 estate=989021 spoiled=1205730 close=45685961 node_stock=45685961 residual=0 vouchers=6
  [2.1b] AggressiveLevy recorded inside edict (not estate)? true, estate=989021
  ```
- Relief targeting (`causal_world.rs:935–941`):
  ```
  [2.2] SendFamineRelief: to_self=true, to_war_enemy=Ok(())
  ```
  (AI checks `!world.are_at_war`, player/direct command does NOT.)
- 100-quarter soak (`food_book_ring` wraparound past 32):
  ```
  [2.3] 100q soak: gaps=0 ring_len=32 audit_len=80 freight_nonzero=0
  ```
  `freight_in`/`freight_out`/`freight_loss` are **never written** anywhere in `crates/` (grep confirmed only struct definition, `phase_residual_g`, `causal_world.rs:2067–2069`, and tests/UI reads).
- Overflow/clamping safety:
  - `[2.4] Relief overflowing recipient i64::MAX: rejected=true`
  - `[2.5] ResolveEvent at 0 grain: cmd=true step=Ok((0, 0)) residual=0`
- **Conservation & `FoodBook` verdict**: exact `0 g` mathematical closure held across every tested burst, clamp, and 100-quarter soak; only semantic/policy issues found (`AggressiveLevy` estate share inside `edict`, war-enemy relief allowed, `freight_*` unused).

### 1.3 `SaveVaultV3` V3.1 + `v3_cmd_log` + `state_digest_v2` (`save_v3.rs`, `causal_world.rs`, `world_bridge.rs`)
- **`SaveVaultV3` (`crates/civ-storage/src/save_v3.rs`)** verbatim probe output:
  ```
  [3.1] append_cmd_log same seq/payload but DIFFERENT quarter (5 vs 999): ok=true
  [3.2] append_cmd_log gap seq=10 quarter=0 (after seq=3 q=6): ok=true
  [3.3] Schema version persisted: user_version=3, minor_tables=0 (SAVE_V3_SCHEMA_MINOR=1 never persisted!)
  [3.4] SQLite CHECK allows negative quarter=-1: ok=true
  [3.5] load_cmd_log_from_quarter(5) after tampering seq=2 quarter->0 & deleting seq=3: result=Ok([(1, 5)])
  [3.6] negative quarter=-1 read back as u64: None
  [3.7] payload tamper rejected: is_err=true
  [3.8] fork_timeline into existing world_id inherits stale cmd_log rows: count=1
  [3.9] prune_unpinned(800) with head=500 deleted=1, load_latest err=true
  [D] Raw SQLite v3_cmd_log rows (neg quarter allowed): [(1, 5), (2, 6), (3, -1)]
  ```
  - `sha256` covers only `raw_payload` — **not** `(world_id, seq, quarter, raw_len)`. Changing `quarter` to `0` silently hides a committed command from `load_cmd_log_from_quarter(5)` with zero error.
  - Deleting `seq=3` leaves a silent gap — neither `SaveVaultV3` nor `world_bridge.rs:1167–1233` enforces contiguous `seq == last_seq + 1`.
  - No `CHECK(seq >= 0)` or `CHECK(quarter >= 0)` in `v3_cmd_log` or `v3_checkpoints`.
- **`world_bridge.rs` defects (code audit)**:
  - Lines `437–454`, `493–510`: `v2_causal_step` and `v2_causal_command` mutate the live world FIRST, then silently ignore `append_cmd_log` / `record_head_quarter` errors (`if let Ok(...) && ...is_ok()`), allowing the live world and `v3_cmd_log` to diverge.
  - Lines `552–593`: `v2_causal_save` catches `Err(_)` indiscriminately from `save_checkpoint` (not just immutable-collision errors) and writes a `CmdLogRecord::Snapshot`. Saving a fresh playthrough into a previously used slot with a higher `head_quarter` causes `MAX(head_quarter, q)` to keep the old timeline's head, so `v2_causal_load` restores the **wrong** playthrough.
- **`state_digest_v2()` blind spots (`causal_world.rs:2509–2640`)**:
  - **39 of 40** mutated fields/subfields tested did **NOT** change `state_digest_v2()` (the single hit in Probe 3.10 was adding a troop to `mobilized_by_slot` vs empty baseline; moving 1 troop from slot 72 to slot 80 with identical `total_troops()` **DID** collide!):
    - Simulation-critical blind spots: `polity.personality`, `polity.politics.strata.{clout_bps, satisfaction_bps}`, `polity.politics.movements`, `polity.market.goods[*].{price_coins, buy_orders, sell_orders, price_ratio_bps, shortage_penalty_bps}`, `polity.market.customs_union_leader`, `node.age_quarters` distribution, **population shifts between nodes preserving world sum**, `node.proximity_bps`, `node.market_access_bps`, `node.livestock.herd_head`, `node.line.level`, `node.army.equip_ratio_bps`, `node.army.mobilized_by_slot` age distribution, `world.audit_log[0..len-1]`, `world.food_book_ring[*].{kiln, protected, start, freight_*, transit_loss, estate, demand, eaten, end, vouchers}`, `world.map.map_hash`.
    - Mirror/metadata blind spots: `world.{legitimacy_bps, unity_bps, strata, laws, relations, chronicle}`, `polity.{name_zh, color_hex, is_rebel, origin_polity, civ.last_epoch_evaluated, civ.triumphs, politics.laws_passed_count, stage1.total_executions, market.trade_income_last_q, market.tariff_revenue_last_q, market.gdp_estimate}`, `node.local_grain_price_coins`.

### 1.4 `START_YEAR = -6_000` & Calendar (`civ-protocol/src/v2.rs`, `time_scale_control.gd`, `v3_stage1_catalog.rs`)
- `Q0` = `"公元前 6000 年 · 春"` (`E01NeolithicDawn`), `Q1` = `"公元前 6000 年 · 夏"`, `Q3` = `"公元前 6000 年 · 冬"`, `Q4` = `"公元前 5999 年 · 春"`, `Q23999` = `"公元前 1 年 · 冬"`, `Q24000` = `"公元 1 年 · 春"` (`E07ClassicalEmpireSilk`), `Q31996` = `"公元 2000 年 · 春"` (`E10IndustrialModern`), `Q40000` = `"公元 4001 年 · 春"` (`E10IndustrialModern`).
- All 10 `EpochId::from_year` boundaries contiguous with no gaps.
- `format_calendar_zh` vs `stage1_calendar_zh` across `Q0..=40000`: **`mismatches=0`**.
- Minor GDScript discrepancy: `time_scale_control.gd:36` accepts negative `quarter_index` via truncation toward zero (`-1 -> "公元前 6000 年 · 冬"`, `-4 -> "公元前 6001 年 · 春"`), whereas Rust rejects negative indices via `u64`.

---

## 2. Logic Chain

1. Observation 1.1 `[A]` and `[E]` directly prove that `allocate_tier_mcf` connects unrelated `(from_polity, good)` sellers into a single flow graph without isolating commodities by origin polity. In live `StrategyWorldV2`, a seller with `0` stock (`P2`) steals `25` Copper from `P1`'s stock allowance, pockets `1,013` coins, and drops to **`-25` Copper** (because `settle_routes` at `causal_world.rs:1879` subtracts without checking `stock >= sent`).
2. Observation 1.1 `[1.7]` proves Tier 3 (`allocate_three_tier:740–746`) bypasses corridor capacity completely whenever `from_site` and `to_site` are non-adjacent — which is true for most polity capital pairs on the 64-node continent — violating the winter ferry/pass capacity cap invariant.
3. Observation 1.1 `[B2]` proves `buyer_can_afford_one_unit` is insufficient to prevent partially insolvent buyers from reserving and leaking stock/ferry capacity in `allocate_tier_mcf` before defaulting at `causal_world.rs:1858`.
4. Observation 1.3 `[3.1–3.9]` and `[D]` prove `v3_cmd_log` fails to authenticate metadata (`quarter`, `seq`, `world_id`), allows `seq` gaps and negative quarters, omits `SAVE_V3_SCHEMA_MINOR`, and `world_bridge.rs` silently drops write failures and lacks `seq == last_seq + 1` verification during resume.
5. Observation 1.3 `[3.10]` / `[C]` proves `state_digest_v2()` misses 39 mutable fields — including simulation-driving fields like `strata`, `movements`, `age_quarters` distribution, `livestock`, `market_access_bps`, `personality`, and `GoodMarketState` prices/orders — meaning two semantically divergent worlds can share the exact same `HTM-V3.1-FULL` digest, undermining `A2` fail-closed verification.
6. Observation 1.2 and 1.4 confirm the 8-phase `FoodBook` conservation identity and `START_YEAR = -6_000` calendar are mathematically sound under the stress tests executed.

---

## 3. Caveats & Unchallenged Areas

### Caveats
- The working tree includes Phase 0B commits (`ba0290b..c0a2dd2`) on top of Phase 0A (`c3df0ba`). Our scope covered Phase 0A kernel/storage/calendar only (plus `atlas.gd:255–305` inspection where it calls `v2_causal_save/load/resume`).
- `[1.6]` / `[E]` is triggered whenever two or more polities export the same Tier 1/2 good in the same quarter and one has insufficient stock while another has surplus on a connected graph. It does not fire when only one seller exports that good.

### Unchallenged Areas
- **End-to-end Godot runtime execution of `HtmWorld.v2_causal_save/load/resume`**: not executed here (Godot headless binary / `civ-gdext` cdylib runtime belongs to Phase 0B / Godot runner).
- **Full workspace `cargo test` suite**: not re-run (only targeted adversarial probes compiled against the workspace crates were executed; `worker_p0_rust_1` reported 216 passed).
- **Phase 0B assets (`v3_models/`, `map_reliefs/`, `export_presets.cfg`, `river_ci_client.py`)**: out of scope for `challenger_p0_kernel_1`.

---

## 4. Conclusion

**Verdict: `REQUEST_CHANGES`**. Do **not** sign off Phase 0A as complete until the Critical and High findings below are remediated and covered by regression tests:

1. **[Critical] Fix `allocate_tier_mcf` cross-seller stock contamination & negative stock (`river_compact.rs:497–673`, `causal_world.rs:1879`)**:
   - Either solve per `(from_polity, good)` sequentially (consuming shared `edge_caps` in deterministic polity order, or multi-commodity decomposition), and enforce `stock >= sent` (guard against negative stock) in `settle_routes()`.
2. **[High] Enforce multi-hop path capacity for Tier 3 (`river_compact.rs:740–746`)**:
   - Route Tier 3 through residual `edge_caps` (e.g., shortest path with bottleneck deduction or SSP over residual capacities), never `else { want }`.
3. **[High] Prevent partial-insolvency capacity/stock leakage (`causal_world.rs:1800–1860`)**:
   - Check affordability against the full requested invoice (or cap `requested_qty` to `floor(remaining_cash / net_unit)` per buyer before calling `allocate_three_tier`, tracking cumulative committed spend per buyer across routes).
4. **[High] Harden `SaveVaultV3` & `world_bridge.rs` (`save_v3.rs:52–83,298–419`, `world_bridge.rs:437–593,1162–1234`)**:
   - Hash `(world_id, seq, quarter, raw_len, raw_payload)` in `v3_cmd_log` SHA-256; add `CHECK(seq >= 0)` and `CHECK(quarter >= 0)` on `v3_cmd_log` and `v3_checkpoints`; persist `SAVE_V3_SCHEMA_MINOR`; check contiguous `seq == last_seq + 1` in `load_strategy_slot`; return errors (never swallow) when `append_cmd_log` fails; reject or isolate reusing a slot across different seeds/timelines; guard `fork_timeline` against pre-existing `v3_cmd_log` rows and `prune_unpinned` against deleting the checkpoint supporting `head_quarter`.
5. **[High] Close `state_digest_v2()` blind spots (`causal_world.rs:2509–2640`)**:
   - Hash **all** mutable simulation fields (`strata`, `movements`, `personality`, `age_quarters` per node, `mobilized_by_slot`, `equip_ratio_bps`, `livestock.herd_head`, `proximity_bps`, `market_access_bps`, `line.level`, `GoodMarketState` full fields, `customs_union_leader`, `audit_log` full contents or rolling hash, `food_book_ring` full fields, `map.map_hash`, and mirrors/metadata), or compute SHA-256 directly over a canonical deterministic serialization of `StrategyWorldV2`.
6. **[Medium] Harden `DualTallyContract`, `mcf_ssp_johnson`, `SendFamineRelief`, `渡市互保`**:
   - Hash clamped `contracted_qty`, recompute `compute_tally_hash` inside `is_verified_delivery()`, verify `delivered_qty <= contracted_qty` and `from_polity != to_polity`, verify `contract.from_polity/to_polity` match `route` in `settle_works()`.
   - Return `Result<McfResult, String>` (or guard) on negative-cost cycles and costs `>= INF / node_count` in `mcf_ssp_johnson`.
   - Block `SendFamineRelief` to war enemies if unintended; separate `AggressiveLevyNeglect` `estate_part` into `fb.estate` (or document convention).
7. **[Low] Minor polish**:
   - Document/implement `FoodBook.freight_{in,out,loss}`; make `topology_has_river_crossing` BFS undirected to match direct-edge check; guard `quarter_index < 0` in `time_scale_control.gd`.

---

## 5. Verification Method

To independently reproduce all findings without modifying the repository:
1. Create a temporary Cargo crate outside the repo (with `CARGO_TARGET_DIR` inside scratch space) path-depending on `crates/{civ-protocol,civ-gameplay-proto,civ-storage}`, `rusqlite = "0.37.0"` (`bundled`), and `serde_json = "1.0.149"`.
2. Call:
   - `allocate_three_tier` with two sellers (`P1=100`, `P2=0`) sharing a connected graph (`[A]`, `[E]`).
   - `allocate_three_tier` with a non-adjacent Tier 3 request over a winter-saturated 2-hop `MountainPass` (`[1.7]`).
   - `StrategyWorldV2::step_quarter()` with `P1` having `treasury=40` and a `vol=250` Copper route competing with solvent `P3` (`[B2]`).
   - `SaveVaultV3::open` + SQL `UPDATE v3_cmd_log SET quarter=0` / `DELETE` / `INSERT ... quarter=-1` (`[3.1–3.9]`, `[D]`).
   - Single-field mutations on a cloned `StrategyWorldV2` comparing `state_digest_v2()` (`[3.10]`, `[C]`).
   - Calendar check across `Q0..=40_000` and `EpochId::from_year` boundaries (already green).
3. **Invalidation conditions**: Any commit after `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` modifying `river_compact.rs`, `river_works.rs`, `causal_world.rs`, `save_v3.rs`, `world_bridge.rs`, `v2.rs`, or `time_scale_control.gd` requires re-running these probes.
