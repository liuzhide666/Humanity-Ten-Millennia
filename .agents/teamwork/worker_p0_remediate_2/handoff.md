# Phase 0 Iteration 3 Surgical Rust Remediation — `worker_p0_remediate_2`

> **Branch**: `feat/v4-china-feudal`
> **Base Commit**: `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`
> **Remediation Commit**: `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`
> **Handoff Type**: **Hard** (Task complete, all checks green)

---

## 1. Observation

All 8 findings (2 High, 4 Medium, 2 Low) from `.agents/teamwork/challenger_p0_kernel_2/handoff.md` plus both optional safety hardening items were reproduced in code inspection, surgically fixed across 4 allowed Rust files, covered by regression tests, verified with the full Rust suite, and committed cleanly.

### 1.1 Exact Files Modified (`git diff --name-only fe7b13d1..HEAD`)
```
crates/civ-gameplay-proto/src/river_compact.rs
crates/civ-gameplay-proto/tests/p0_river_compact.rs
crates/civ-gdext/src/world_bridge.rs
crates/civ-storage/src/save_v3.rs
```
`git diff --stat`:
```
 crates/civ-gameplay-proto/src/river_compact.rs     | 104 +++++--
 .../civ-gameplay-proto/tests/p0_river_compact.rs   | 142 +++++++++
 crates/civ-gdext/src/world_bridge.rs               | 153 +++++++---
 crates/civ-storage/src/save_v3.rs                  | 337 +++++++++++++++++----
 4 files changed, 607 insertions(+), 129 deletions(-)
```
Forbidden-token scan (`git diff | grep -E '^\+.*(#\[allow\]|HashMap|HashSet)'`): `ZERO_NEW_FORBIDDEN_TOKENS`.
No edits to `godot-pre/`, `tools/`, `.github/`, `crates/civ-core/`, `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `Cargo.toml`, or `Cargo.lock`.

### 1.2 Summary of Changes by Finding
1. **[High] Challenge 1 — `world_bridge.rs` (`load_strategy_from_vault`, `replay_cmd_log == false`)**:
   - Previously returned an older Q5 checkpoint while advancing `last_seq = env.cmd_seq.max(latest_seq_in_log)`, causing the next command on Q5 to brick `v2_causal_resume`.
   - Fix: inspects `vault.load_cmd_log_from_quarter(&wid, loaded.checkpoint_quarter)?` and fails closed when `loaded.target_quarter > loaded.checkpoint_quarter || latest_seq_in_log > env.cmd_seq || has_unreplayed_cmd`, returning an explicit error instructing the caller to call `v2_causal_resume(slot)`.
   - Upgraded test `dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected` verifies clean `v2_causal_load(1)` succeeds before commands, fails closed when Q6 log entries exist, leaves `v2_causal_resume(1)` uncorrupted, and succeeds again after saving a clean Q6 checkpoint.
2. **[High] Challenge 2 — `world_bridge.rs` (`save_strategy_to_vault`)**:
   - Previously validated `existing_world.seed == world.seed` only inside `CheckpointSaveOutcome::Conflict` (exact-quarter match).
   - Fix: checks `vault.has_checkpoint(&wid)?` before `save_checkpoint_outcome`; if any checkpoint exists, loads `vault.load_latest(&wid)?`, decodes `CheckpointEnvelope` + `StrategyWorldV2`, and rejects saving a mismatched `seed` at any quarter.
   - Covered in `dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected` (seed `999_999` at Q6 and Q5 into seed `600_050` slot both rejected).
3. **[Medium] Challenge 6 — `world_bridge.rs` (`CheckpointSaveOutcome::Conflict` rewind)**:
   - Previously allowed appending a conflicting `Snapshot` at Q5 while `v3_meta.head_quarter == 6`, causing `resumed.quarter_index == 5` behind `head_quarter == 6`.
   - Fix: rejects `Conflict` snapshot saves when `q < head_q` (using `existing_head_quarter` from `vault.load_latest`). Same-quarter `Conflict` snapshot at `q == head_q` (Q6) with matching seed still succeeds and resumes at Q6.
   - Covered in `dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected`.
4. **[Medium] Challenge 3 — `river_compact.rs` (`DualTallyContract`)**:
   - Added `pub const fn compute_tally_seal(terms: ContractTerms) -> u64` binding all 11 immutable fields (`id`, `from_polity`, `to_polity`, `from_site`, `to_site`, `good`, `contracted_qty`, `unit_price`, `issued_q`, `due_q`, `priority_tier`). Kept legacy 6-arg `compute_tally_hash` intact for API compatibility without exceeding Clippy's argument-count limit or adding `#[allow]`.
   - Normalized `contracted_qty`, `unit_price`, and `priority_tier` before sealing in `DualTallyContract::new` and switched `expected_tally_hash` to `compute_tally_seal`.
   - Hardened `is_verified_delivery()` to enforce `self.lost_qty >= 0` and overflow-safe `self.delivered_qty.checked_add(self.lost_qty) <= Some(self.contracted_qty)`.
   - Added regression test `dual_tally_rejects_every_tampered_field_and_invalid_lost_qty` asserting rejection for tampered `unit_price`, `due_q`, `from_site`, `to_site`, `priority_tier`, `issued_q`, `id`, `good`, `contracted_qty`, `lost_qty = 6` (`15 + 6 > 20`), `lost_qty = -1`, and `lost_qty = i64::MAX`.
5. **[Medium] Challenge 4 — `save_v3.rs` (`fork_timeline`)**:
   - Rejects `fork_timeline` if `new_world_id` already has any rows in `v3_meta`, `v3_checkpoints`, `v3_pinned_refs`, or `v3_cmd_log`.
   - Covered in `save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head` (including `dirty-cp` with existing `q900` checkpoint and 0 `cmd_log`, `v3_meta`-only, `v3_checkpoints`-only, and `v3_pinned_refs`).
6. **[Medium] Challenge 5 — `save_v3.rs` (`query_cmd_log`)**:
   - Checks `SELECT MIN(seq) FROM v3_cmd_log WHERE world_id=?1` and rejects any non-empty log whose minimum `seq` is not `1` (plus `else if quarter_bound == 0 && seq_u != 1`).
   - Covered in `save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head`: deleting `seq=1` fails `load_cmd_log_from_quarter("atom", 0)`, `load_cmd_log_from_quarter("atom", 6)`, and `load_cmd_log_since("atom", 0)`.
7. **[Low] Challenge 7 — `save_v3.rs` (`inspect_full`)**:
   - Converts `raw_len` via `usize::try_from(raw_len)` and asserts `payload.len() == expected_len` after decompression (matching `load_at` and `query_cmd_log`).
   - Covered in `save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head` (`raw_len = raw_len + 1` fails both `load_at` and `inspect_full`).
8. **[Low] Challenge 8 — `river_compact.rs` (`topology_has_river_crossing`)**:
   - Canonicalized BFS endpoints `let (start, goal) = (from_sid.min(to_sid), from_sid.max(to_sid));`.
   - Added regression test `topology_has_river_crossing_is_symmetric_across_all_64_node_pairs` verifying `(112, 151)` and all 2,016 undirected pairs on seed `600_079`.
9. **[Optional Safety]**:
   - `river_compact.rs` (`allocate_three_tier`): changed `r.priority_tier == 1` to `r.priority_tier <= 1` so `priority_tier == 0` is handled as Tier 1 instead of dropped. Added test `priority_tier_zero_is_handled_as_tier_one`.
   - `save_v3.rs` + `world_bridge.rs`: factored `append_cmd_log_inner` and added transactional `SaveVaultV3::append_cmd_log_and_head`, used by both `persist_cmd_log_entry` and `Conflict` snapshot saves. Tested atomicity on seq gap (head remains `7`).

### 1.3 Verbatim Verification Results
- `python3 -B tools/check_module_graph.py` — exit `0`
- `cargo fmt --all --check` — exit `0`
- `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings` — exit `0` (`Finished release profile [optimized] target(s) in 4.51s`)
- `cargo build --workspace --locked --release --offline` — exit `0` (`Finished release profile [optimized] target(s) in 25.94s`)
- `cargo test --workspace --locked --release --offline -- --nocapture` — exit `0`:
  - `TOTAL_PASSED=228 TOTAL_FAILED=0 TOTAL_IGNORED=2` (up from 224 passed; +4 new tests, 1 upgraded multi-assertion test)
  - `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=110`
  - `SAVE_V3_LOAD_Y9500=0.148ms delta=120`
  - `test world_bridge::tests::dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected ... ok`
  - `test dual_tally_rejects_every_tampered_field_and_invalid_lost_qty ... ok`
  - `test priority_tier_zero_is_handled_as_tier_one ... ok`
  - `test topology_has_river_crossing_is_symmetric_across_all_64_node_pairs ... ok`
  - `test save_v3::tests::save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head ... ok`
- `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim` — exit `0`:
  - `agriculture DUAL_RUN=PASS REPLAY_SHA256="b493e9577d7a0270eff14fa2092a32be169c79cc96e9ffeaf2205f39fb7b67d3" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
  - `autonomy DUAL_RUN=PASS REPLAY_SHA256="fbc80d1cc0e49186620165b686595881455f888124a4a334888d5401c43d9763" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`

---

## 2. Logic Chain
1. Each of the 8 defects reported in `challenger_p0_kernel_2/handoff.md` was verified against the exact source lines in `world_bridge.rs`, `save_v3.rs`, and `river_compact.rs`.
2. In `world_bridge.rs`, adding `has_checkpoint` + `load_latest` before saving closes cross-seed contamination across all quarters and supplies `head_quarter` to block `Conflict` snapshot rewinds behind `head_quarter`; failing closed in `load_strategy_from_vault(..., false)` eliminates the stale-checkpoint/advanced-`cmd_seq` brick while keeping `v2_causal_resume` intact and leaving `atlas.gd` smoke-0 (`save(0) -> load(0) -> resume(0)` on a clean checkpoint) working.
3. In `river_compact.rs`, switching `DualTallyContract` sealing to `compute_tally_seal(ContractTerms)` covers all 5 previously unsealed fields (`from_site`, `to_site`, `unit_price`, `due_q`, `priority_tier`) without adding `#[allow]`; enforcing `lost_qty >= 0` and checked addition blocks forged loss totals and overflow; canonicalizing `(min, max)` in `topology_has_river_crossing` guarantees exact mathematical symmetry across all undirected pairs.
4. In `save_v3.rs`, checking all 4 tables in `fork_timeline`, checking `MIN(seq) == 1` in `query_cmd_log`, checking `payload.len() == expected_len` in `inspect_full`, and wrapping log+head updates inside one SQLite transaction (`append_cmd_log_and_head`) close every reported storage integrity gap.
5. Running the full workspace build/clippy/fmt/test/sim suite after commit-ready formatting confirms zero regressions, zero warnings, zero forbidden tokens, and strict file-ownership compliance.

---

## 3. Caveats
- **Schema format `[5B]` (`v3_checkpoints` `world_id` rename)**: Challenger noted `v3_checkpoints.sha256` is not domain-separated by `(world_id, quarter, raw_len)`. Intentionally deferred to avoid a schema minor bump / breaking existing checkpoint compatibility outside the scoped Fix 7 (`inspect_full` `raw_len` check).
- **Repeated `smoke-0` runs with divergent state**: `godot-pre/view/atlas.gd:287-292` calls `v2_causal_save(0) -> v2_causal_load(0) -> v2_causal_resume(0)`. On a clean vault or identical replay (`AlreadyIdentical`), `v2_causal_load(0)` succeeds; if someone reuses an existing `smoke-0` SQLite file with a *different* same-seed state at the same quarter, `Conflict` appends a `Snapshot` at `seq=1`, causing `v2_causal_load(0)` to fail closed and direct the caller to `v2_causal_resume(0)`.
- **Godot runtime**: Not re-run here because `godot-pre/` and `tools/` were strictly untouched in this Rust-only patch.
- **Unmodified pre-existing informational notes**: `causal_world.rs` budget reservation starving later Tier 2 route and `buyer_affordable_qty` floor rounding were left untouched per exclusive file ownership (`causal_world.rs` not in allowed file list).

---

## 4. Conclusion
All **2 High, 4 Medium, and 2 Low** defects from `challenger_p0_kernel_2/handoff.md` (plus both optional safety hardenings) are genuinely remediated and verified in commit **`264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`** on `feat/v4-china-feudal`. Ready for independent adversarial re-verification (`challenger_p0_kernel_3`).

---

## 5. Verification Method
1. Inspect commit and strict file scope:
   - `git show --stat 264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`
   - `git diff --name-only fe7b13d1..264c66e8`
2. Re-run full Rust verification suite:
   - `python3 -B tools/check_module_graph.py`
   - `cargo fmt --all --check`
   - `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings`
   - `cargo build --workspace --locked --release --offline`
   - `cargo test --workspace --locked --release --offline -- --nocapture`
   - `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim`
3. **Invalidation conditions**: Any commit after `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` modifying `world_bridge.rs`, `save_v3.rs`, or `river_compact.rs` invalidates these checks and requires re-running.
