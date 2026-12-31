# Phase 0 Iteration 2 Adversarial Verification Report — `challenger_p0_kernel_2`

> **Branch / Commit Audited**: `feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`
> **Verdict**: **`REQUEST_CHANGES`**
> **Overall Risk Assessment**: **HIGH** (All Iteration 1 Critical bugs in `allocate_tier_mcf`, Tier 3 capacity, partial insolvency, `mcf_ssp_johnson_checked`, and `state_digest_v2` are genuinely FIXED — **0/77** digest blind spots, **0/500** MCF fuzz mismatches! However, 2 **High** live save/resume corruption bugs remain in `world_bridge.rs`, plus 4 **Medium** and 3 **Low** concrete reproducers across `river_compact.rs` and `save_v3.rs`.)

---

## 1. Observation

All probes were compiled and executed in an isolated temporary Cargo crate under `/home/antigravity/.gemini/jetski/scratch/teamwork_tmp/4ad702f4ff42d3410448da9ce63f549d/teamwork_probe.anY0cM` with `CARGO_TARGET_DIR` inside the temp directory and `--release --offline` (`overflow-checks = true`). The repository working tree remained strictly read-only (`git status --short`: only pre-existing `?? .agents/` and `?? PROJECT.md`), and the temp directory was deleted and verified absent (`CLEANED`).

### 1.1 Confirmed FIXED (Passed Adversarial Re-Attack)
- **Cross-seller stock isolation (`river_compact.rs:559–726`, `causal_world.rs:1906–1957`)**:
  - 4-seller mixed-tier direct probe: `[1A] Direct 4-seller mixed-tier alloc: {1: 1, 3: 5, 4: 60, 5: 20, 7: 10, 8: 24}` — zero over-allocations.
  - Live `StrategyWorldV2` 4-seller Copper (`P1=100, P2=0, P3=10, P4=50`):
    ```
    [1A-live] r901: ship=Some(Shipment { sent: 25, delivered: 25, lost: 0, paid: 1013, duty: 112 }) contract=Some((Completed, 25, 0))
    [1A-live] r902: ship=None contract=Some((Defaulted, 0, 0))
    [1A-live] r903: ship=Some(Shipment { sent: 10, delivered: 10, lost: 0, paid: 405, duty: 45 }) contract=Some((Partial, 10, 0))
    [1A-live] r904: ship=Some(Shipment { sent: 50, delivered: 50, lost: 0, paid: 2025, duty: 225 }) contract=Some((Partial, 50, 0))
    [1A-live] stocks_after=[(1, 75), (2, 0), (3, 0), (4, 0), (5, 35), (6, 50)] total_before=160 lost=0 duty=382 coins_delta=775
    ```
    Zero negative stocks, zero phantom goods.
- **Multi-hop Tier 3 bottleneck capacity (`river_compact.rs:730–782, 850–878`)**:
  ```
  [1B] Multi-hop bottleneck: alloc={1: 15, 2: 10, 3: 15, 5: 50} edge_used=(1->2:40/40, 2->3:40/40, 3->4:25/80) sum_1_4=40
  [1B-diamond] Tier 3 multi-path split: alloc={1: 120} residual={(1, 2): 0, (1, 3): 0, (2, 4): 0, (3, 5): 0, (5, 4): 0}
  [1B-same-seller-t3] alloc={11: 40} sum=40 (cap=40)
  ```
  Reverse disconnected Tier 3 (`4 -> 1`) received `0`. All residual caps stayed in `[0, init_cap]`.
- **Partial insolvency stock/capacity & tariff duties (`causal_world.rs:1770–1892`)**:
  ```
  [1C-stock] r10: ship=None state=Some(Defaulted)
  [1C-stock] r11: ship=Some(Shipment { sent: 1, delivered: 1, lost: 0, paid: 56, duty: -11 }) state=Some(Partial)
  [1C-stock] r12: ship=Some(Shipment { sent: 99, delivered: 99, lost: 0, paid: 5568, duty: -1113 }) state=Some(Partial)
  [1C-stock] r13: ship=None state=Some(Defaulted)
  [1C-stock] total_sent=100 seller_left=0
  ```
  Zero leaked stock, zero negative treasuries (mixed `+3500`, `+5000`, `-2500` tariffs).
- **`mcf_ssp_johnson_checked` (`river_compact.rs:316–500`)**:
  ```
  [1E] neg 2-cycle checked=Err("negative-cost cycle detected in flow network") unchecked=McfResult { total_flow: 0, total_cost: 0, edge_flows: [0, 0, 0, 0] }
  [1E] unreachable neg cycle=Ok(McfResult { total_flow: 5, total_cost: 15, edge_flows: [5, 0, 0] })
  [1E] zero-cost cycle=Ok(McfResult { total_flow: 5, total_cost: 10, edge_flows: [5, 5, 0, 5] })
  [1E] i64::MAX cost max_flow=1: Ok(McfResult { total_flow: 1, total_cost: 9223372036854775807, edge_flows: [1] })
  [1E] i64::MAX/4 cost max_flow=5: Ok(McfResult { total_flow: 5, total_cost: 9223372036854775807, edge_flows: [5] })
  [1E] i64::MAX cap max_flow=i64::MAX: total_flow=Ok(9223372036854775807) total_cost=Ok(9223372036854775807)
  [1E] i64::MIN cost (cap=5): Err("edge cost i64::MIN overflow")
  [1E] i64::MIN cost (cap=0): Ok(McfResult { total_flow: 0, total_cost: 0, edge_flows: [0] })
  [1E] 3-hop i64::MAX cost: Ok(McfResult { total_flow: 2, total_cost: 9223372036854775807, edge_flows: [2, 2, 2] })
  [1E-fuzz] 500 cases: mismatches=0 neg_cycles_matched=45 acyclic_neg_edges=2177
  ```
  Negative 3-cycle and negative self-loop also rejected.
- **`state_digest_v2()` (`causal_world.rs:2587–2764`)**:
  - `[3.1] Tested 77 field mutations; missed=0 -> []` (including `age_quarters` distribution, cross-node pop shift preserving sum, `mobilized_by_slot` exact redistribution, `food_book_ring[0]`, `audit_log[0]`, `road_tier`, `GoodMarketState` subfields, `strata`, `movements`, `personality`, `map.map_hash`, and mirrors).
- **`SaveVaultV3` hardening (`save_v3.rs`)**:
  - `[2.1] schema_version=(3, 1)`
  - `[2.4] prune_unpinned(800) with unpinned head=500 deleted=0`
  - `[2.7] save_checkpoint_outcome conflict=Conflict { existing_sha256: "eb40051e..." }`
  - `[2.8]` SQLite tampers of `world_id`, `seq`, `quarter`, `raw_len`, `payload` on `v3_cmd_log`: all `is_err=true`
  - `[2.10] DELETE MIDDLE row seq=2: is_err=true`
  - `[2.12]` All 6 negative SQLite `CHECK` constraints rejected (`v3_cmd_log.{seq,quarter,raw_len}`, `v3_checkpoints.{quarter,raw_len}`, `v3_meta.head_quarter`).
- **`SendFamineRelief`, `AggressiveLevyNeglect`, `渡市互保`**:
  - `[4A] SendFamineRelief to war enemy: Err("交战邦国之间不可赈粮")` (self and 0-grain rejected; peaceful peer `Ok(())`).
  - `[4B] pending_grain_deltas: estate=4196779 (exp 4196779), edict=-180784 (exp -180784), transit_loss=180784`; `FoodBook Q2: open=23059228 prev_close=23059228 estate=5121173 edict=-180784 transit_loss=180784 close=19069144 residual=0 actual_estate_delta=5121173`.
  - `[5C] BeginWork kind=5 res=Ok(())` → swapped contract `(1->2 on 2->1 route)` held at `job=Some((0, "等待指定邦木契验讫到货"))` (confirmed `river_works.rs:328–332`).
- **Previously flagged `DualTallyContract` cases rejected**: `0==0`, swapped `from/to_polity`, `delivered > contracted`, `contracted = -5`, self-polity contract, tampered `good`, tampered `issued_q`, `InTransit`/`Defaulted`, `delivered = 0/-1` all returned `false`.
- **Static checks**: `time_scale_control.gd:26,37` clamps negative `quarter_index` via `maxi(0, ...)`; `ai_empires.rs:322–325` sums `other_nodes` in `i128`.

### 1.2 New / Remaining Confirmed Failures (`TOTAL_FAILURES=12`)

#### Challenge 1 — [HIGH] `v2_causal_load(slot)` bricks `v2_causal_resume(slot)` (`world_bridge.rs:1301–1304`)
- **Assumption challenged**: Advancing `last_seq = env.cmd_seq.max(latest_seq_in_log)` when `replay_cmd_log == false` safely prevents `seq` collisions.
- **Reproducer output** (verbatim, matching `world_bridge.rs:1157–1306`):
  ```
  [2.13] world_bridge load(Q5, seq=2) -> cmd3 on Q5 (seq=3) -> resume: Some("replay digest mismatch after cmd seq=3")
  ```
- **Why it breaks**: Plain `v2_causal_load(1)` returns the **Q5 checkpoint** (`cmd_seq=0`), NOT Q6, yet sets `self.v2_causal_cmd_seq = 2` (skipping `seq=1` and `seq=2`). The very next command or step executes on the **Q5** world and appends `seq=3` with a Q5-derived `expected_digest`. On `v2_causal_resume(1)`, `load_strategy_from_vault` replays `seq=1`, `seq=2` (advancing to **Q6**), then attempts to apply `seq=3` to **Q6** → permanent digest mismatch! (Note: `world_bridge.rs`'s own unit test at lines `1386–1420` masked this by mutating the *pre-load* `w` at Q6 instead of `_loaded_cp` at Q5.)
- **Mitigation**: On `v2_causal_load(slot)` (when returning an older checkpoint without replaying), either (a) record a `CmdLogRecord::Snapshot` anchor at `next_seq` before returning (so `resume` resets cleanly to the loaded checkpoint), (b) force a new fork/timeline, or (c) detach `self.v2_causal_slot = None` until the user explicitly saves into a new slot or calls `v2_causal_resume(slot)`.

#### Challenge 2 — [HIGH] Cross-seed slot corruption on different quarters (`world_bridge.rs:1176–1203`)
- **Assumption challenged**: Validating `existing_world.seed == world.seed` inside `CheckpointSaveOutcome::Conflict` prevents mixing unrelated timelines in one slot.
- **Reproducer output** (verbatim):
  ```
  [2.14] world_bridge save DIFFERENT seed at Q6 (slot holds seed 600050 at Q5): ok=true
  ```
- **Why it breaks**: `Conflict` only fires when `(world_id, quarter)` matches an existing checkpoint **exactly**. Saving a fresh world with seed `999_999` at `Q6` into slot `1` (which holds seed `600_050` at `Q5` plus `cmd_log` entries for seed `600_050`) takes the `Saved` branch and succeeds with zero seed check, mixing two incompatible worlds in the same slot.
- **Mitigation**: Always check the existing slot's seed (e.g., via `vault.load_latest(&wid)` when `v3_meta` exists for `wid`, or persisting `seed` in `v3_meta`) on **every** `save_strategy_to_vault` call — not only on exact-quarter `Conflict`.

#### Challenge 3 — [MEDIUM] `DualTallyContract::is_verified_delivery` allows tampering of 5 fields (`river_compact.rs:70–95, 211–231`)
- **Reproducer output** (verbatim):
  ```
  [1D] forgery 'tampered unit_price': is_verified_delivery=true (expected false)
  [1D] forgery 'tampered due_q': is_verified_delivery=true (expected false)
  [1D] forgery 'tampered from_site/to_site': is_verified_delivery=true (expected false)
  [1D] forgery 'tampered lost_qty (delivered+lost>contracted)': is_verified_delivery=true (expected false)
  [1D] forgery 'tampered priority_tier': is_verified_delivery=true (expected false)
  ```
- **Mitigation**: Include `from_site`, `to_site`, `unit_price`, `due_q`, and `priority_tier` in `compute_tally_hash`, and enforce `self.lost_qty >= 0 && self.delivered_qty.saturating_add(self.lost_qty) <= self.contracted_qty` in `is_verified_delivery()`.

#### Challenge 4 — [MEDIUM] `fork_timeline` allows pre-existing checkpoints (`save_v3.rs:255–284`)
- **Reproducer output** (verbatim):
  ```
  [2.6] fork_timeline into dirty-cp (existing q900 checkpoint, 0 cmd_log): SUCCEEDED! load_latest -> q900
  ```
- **Mitigation**: Reject `fork_timeline` if `new_world_id` already exists in `v3_meta`, `v3_checkpoints`, OR `v3_cmd_log`.

#### Challenge 5 — [MEDIUM] `load_cmd_log_from_quarter` misses deleted leading row (`save_v3.rs:550–605`)
- **Reproducer output** (verbatim):
  ```
  [2.9] DELETE FIRST row seq=1 -> load_cmd_log_from_quarter(0): is_ok=true entries=Ok([2, 3])
  ```
- **Why it breaks**: `query_cmd_log` starts `prev_seq` as `None`, so deleting `seq=1` leaves `[2, 3]` which satisfies `3 == 2 + 1`. (`world_bridge.rs:1252–1259` does catch this during `resume` via `expected_seq = env.cmd_seq + 1`, so blast radius is direct `SaveVaultV3` callers.)
- **Mitigation**: Check `MIN(seq)` or accept an `expected_first_seq` parameter (and for `quarter_bound == 0`, enforce first row `seq == 1`).

#### Challenge 6 — [MEDIUM] Conflict `Snapshot` rewinds world below `v3_meta.head_quarter` (`world_bridge.rs:1191–1226`)
- **Reproducer output** (verbatim):
  ```
  [2.15] Conflict snapshot at Q5 after step to Q6: meta.target_quarter=6 resumed.quarter_index=5
  ```
- **Mitigation**: Reject same-quarter `Conflict` snapshot saves when `world.quarter_index < head_quarter` (or require explicit fork / update `head_quarter` semantics so `head_quarter` never lies ahead of the replayed snapshot).

#### Challenge 7 — [LOW] `inspect_full` omits `payload.len() != raw_len` (`save_v3.rs:376–380`)
- **Reproducer output** (verbatim):
  ```
  [2.11] checkpoint raw_len+1: load_at.is_err=true inspect_full.is_err=false
  [5B] v3_checkpoints world_id renamed 'real'->'spoof': load_at('spoof').is_ok=true
  ```
- **Mitigation**: Add `if payload.len() != raw_len as usize { return Err(...); }` in `inspect_full`, and consider domain-separating `v3_checkpoints.sha256` with `(world_id, quarter, raw_len)` like `v3_cmd_log` (when schema minor bumps).

#### Challenge 8 — [LOW] 1/2,016 pair asymmetry in `topology_has_river_crossing` (`river_compact.rs:892–938`)
- **Reproducer output** (verbatim):
  ```
  [4C] Synthetic 1->4=true 4->1=true
  [4C] 64-node ASYM: (112, 151) => true vs false
  [4C] 64-node all-pairs symmetry check (2016 pairs): asym=1
  [5A] (112,151) direct_edge=false fwd=true rev=false
  [5A] path 112->151: [(112, 104, OverlandTrack), (104, 113, OverlandTrack), (113, 114, RiverDownstream), (114, 122, OverlandTrack), (122, 152, MountainPass), (152, 151, MountainPass)]
  [5A] path 151->112: [(151, 150, MountainPass), (150, 149, MountainPass), (149, 109, MountainPass), (109, 110, OverlandTrack), (110, 111, OverlandTrack), (111, 112, OverlandTrack)]
  ```
- **Why it breaks**: Two distinct equal-hop 6-edge shortest paths exist between `112` and `151`; BFS from `112` visits the river-crossing path first, while BFS from `151` visits the non-river path first.
- **Mitigation**: Canonicalize `(let (a, b) = (from_sid.min(to_sid), from_sid.max(to_sid)))` before running BFS so `(u, v)` and `(v, u)` are strictly symmetric.

#### Informational Edge Cases (Non-Blocking)
- **`[1C-starve]`**: In `causal_world.rs:1875–1877`, reserving `budget_remaining` per route *before* `allocate_three_tier` lets a Tier 1 route to an empty seller (`P2` has `0` Grain) reserve `P1`'s entire `100`-coin budget and starve a later Tier 2 route to a stocked seller (`P3` has `50` Copper).
- **`[1A]` `priority_tier == 0`**: `allocate_three_tier` filters `== 1`, `== 2`, `>= 3`, silently dropping `priority_tier == 0` if passed directly.
- **`[1C-rounding]`**: `buyer_affordable_qty(45, 45, 5000)` returns `1` via per-unit floor `45 - mul_bps(45, 5000) = 23` even though `2` delivered units actually cost `90 - mul_bps(90, 5000) = 45`. (Harmless in `causal_world.rs`, which uses binary search `max_affordable_sent` over exact `invoice(mid)`.)

---

## 2. Logic Chain
1. Observations `[1A]`, `[1A-live]`, `[1B]`, `[1B-diamond]`, `[1B-same-seller-t3]`, `[1C-stock]`, `[1E]`, `[1E-fuzz]`, `[3.1]`, `[4A]`, `[4B]`, and `[5C]` prove the core Phase 0A simulation/conservation/MCF/digest fixes hold under adversarial stress.
2. Observation `[2.13]` directly proves a live save/resume brick in `world_bridge.rs:1303`: a normal `v2_causal_load` → play → `v2_causal_resume` cycle fails closed with `replay digest mismatch after cmd seq=3`.
3. Observation `[2.14]` directly proves `save_strategy_to_vault` still allows mixing different seeds in the same slot whenever the new save lands on a different quarter.
4. Observations `[1D]`, `[2.6]`, `[2.9]`, `[2.15]`, `[2.11]`, and `[5A]` establish concrete, reproducible Medium/Low integrity gaps with minimal targeted fixes.

---

## 3. Caveats & Unchallenged Areas

### Caveats
- `world_bridge.rs` helpers (`save_strategy_to_vault`, `load_strategy_from_vault`, `persist_cmd_log_entry`) are module-private inside a `cdylib` (`civ-gdext`), so probes `[2.13–2.15]` faithfully mirrored their exact lines `1157–1306` verified directly via `view_file`.
- `mcf_ssp_johnson_checked` fuzz used 500 seeded graphs (`n in 3..=10, m in 3..=24`, including `2,177` acyclic negative edges and `45` negative cycles); graphs with `n > 64` or mixed `i64::MAX` + negative costs were not fuzzed beyond the explicit extreme-value cases.

### Unchallenged Areas
- **End-to-end Godot 4.7.2 runtime / `--htm-smoke-fast` / `river_ci_client.py`**: out of scope for `challenger_p0_kernel_2` (belongs to Phase 0B client/CI verifier).
- **Full workspace `cargo test` / `cargo clippy` / `cargo fmt`**: not re-run in this read-only adversarial pass (`worker_p0_remediate_1` reported 224 passed, 0 failed).
- **Windows desktop export**: not executed on this Linux host.

---

## 4. Conclusion

**Verdict: `REQUEST_CHANGES`**. The core simulation, conservation, MCF, and `state_digest_v2` fixes are solid and pass every stress test we threw at them. Before sign-off, remediate:
1. **[High]** `world_bridge.rs:1301–1304` (`v2_causal_load` must not leave `v2_causal_slot` active at an older quarter while advancing `v2_causal_cmd_seq` past unreplayed entries — detach slot or append snapshot anchor).
2. **[High]** `world_bridge.rs:1176–1203` (`save_strategy_to_vault` must verify `seed` against the slot's existing world on **every** save, not just exact-quarter `Conflict`).
3. **[Medium]** `river_compact.rs:70–95,211–231` (hash `from_site`, `to_site`, `unit_price`, `due_q`, `priority_tier` and check `delivered_qty + lost_qty <= contracted_qty`).
4. **[Medium]** `save_v3.rs:255–284` (`fork_timeline` must reject targets existing in `v3_meta`/`v3_checkpoints`/`v3_cmd_log`).
5. **[Medium]** `save_v3.rs:550–605` (detect deleted leading row `seq=1` in `query_cmd_log`).
6. **[Medium]** `world_bridge.rs:1191–1226` (block or handle Conflict `Snapshot` rewind when `q < head_quarter`).
7. **[Low]** `save_v3.rs:376–380` (`payload.len() != raw_len` in `inspect_full`); `river_compact.rs:892–938` (canonicalize `(min, max)` in `topology_has_river_crossing`).

---

## 5. Verification Method
1. Build a temporary standalone Rust crate outside the repo depending on `crates/{civ-protocol,civ-gameplay-proto,civ-storage}`, `rusqlite = "=0.37.0"` (`bundled`, `backup`), `serde = "=1.0.228"`, `serde_json = "=1.0.149"` (`arbitrary_precision`), with `CARGO_TARGET_DIR` inside scratch space and `[profile.release] overflow-checks = true`.
2. Re-run:
   - `DualTallyContract::is_verified_delivery()` after mutating `unit_price`, `due_q`, `from_site/to_site`, `lost_qty`, `priority_tier`.
   - `SaveVaultV3`: `fork_timeline` into a `world_id` with an existing `q900` checkpoint; `DELETE FROM v3_cmd_log WHERE seq=1` + `load_cmd_log_from_quarter(w, 0)`; `UPDATE v3_checkpoints SET raw_len = raw_len + 1` + `inspect_full(w)`.
   - `world_bridge.rs` contract tests:
     - `save(Q5)` → `cmd1(seq=1)` → `step(Q5->Q6, seq=2)` → `load(false)` (returns Q5, `seq=2`) → `cmd3` on **loaded Q5** (`seq=3`) → `load(true)` (must NOT brick).
     - `save(seed=600050, Q5)` → `save(seed=999999, Q6)` (must reject seed mismatch).
     - `save(Q5)` → `step(Q5->Q6)` → `save(alt_Q5)` → `load(true)` (`quarter_index` must match `target_quarter`).
   - `topology_has_river_crossing(&w.map.topology, 112, 151)` vs `(151, 112)` on seed `600_079`.
3. **Invalidation conditions**: Any commit after `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` modifying `river_compact.rs`, `save_v3.rs`, `world_bridge.rs`, or `causal_world.rs` invalidates the affected checks and requires re-running them.
