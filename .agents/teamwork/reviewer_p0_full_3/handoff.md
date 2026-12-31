# Phase 0 Iteration 3 Full-Suite Review — `reviewer_p0_full_3`

> **Branch / Commit Reviewed**: `feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` (parent: `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`)
> **Handoff Type**: **Hard** (Review complete)
> **Verdict**: **`APPROVE`** (with 1 Minor non-blocking finding on redundant `save_v3.rs:683` check; zero Critical/High/Medium issues, zero integrity violations)

---

## 1. Observation

### 1.1 Scope & Diff Hygiene
- `git rev-parse HEAD`: `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`
- `git show --no-patch --format='%H %P %s' 264c66e8...`:
  `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278 fix(p0): close iteration 3 save/resume, tally seal, and bfs symmetry defects`
- `git diff --name-only fe7b13d1..264c66e8` (exact 4 allowed Rust files ONLY; zero edits to `godot-pre/`, `tools/`, `.github/`, frozen crates/files, `Cargo.toml`, or `Cargo.lock`):
  - `crates/civ-gameplay-proto/src/river_compact.rs`
  - `crates/civ-gameplay-proto/tests/p0_river_compact.rs`
  - `crates/civ-gdext/src/world_bridge.rs`
  - `crates/civ-storage/src/save_v3.rs`
- `git diff --stat fe7b13d1..264c66e8`: `4 files changed, 607 insertions(+), 129 deletions(-)`
- Forbidden-token scan (`git diff fe7b13d1..264c66e8 | grep -nE '^\+.*(#\[allow|HashMap|HashSet|unsafe\b|todo!\(|unimplemented!\(|panic!\()'`): `NO_FORBIDDEN_TOKENS`.
- `git status --short`: only pre-existing `?? .agents/` and `?? PROJECT.md` (strictly read-only on working tree). Scratch dir created under `/home/antigravity/.gemini/jetski/scratch/teamwork_tmp/9fa58862c866ee6641e3c0d324facd4c` and deleted (`SCRATCH_CLEANED=OK`).

### 1.2 Independent Verification Command Results (All Exit `0`)
1. `python3 -B tools/check_module_graph.py` → exit `0` (`MODULE_GRAPH=OK`). Dependency boundaries preserved (`civ-gameplay-proto -> civ-core, civ-protocol`; `civ-storage -> civ-protocol`; `civ-gdext -> civ-core, civ-gameplay-proto, civ-protocol, civ-storage`).
2. `cargo fmt --all --check` → exit `0` (`FMT=OK`).
3. `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings` → exit `0` (`Finished 'release' profile [optimized] target(s) in 0.06s`, zero warnings).
4. `cargo test --workspace --locked --release --offline -- --nocapture` → exit `0`:
   - `TOTAL_PASSED=228 TOTAL_FAILED=0 TOTAL_IGNORED=2` (all 49 test binaries exited `0`, +4 tests vs. Iter 2's 224)
   - `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=105`
   - `SAVE_V3_LOAD_Y9500=0.176ms delta=120`
   - `test dual_tally_rejects_every_tampered_field_and_invalid_lost_qty ... ok`
   - `test priority_tier_zero_is_handled_as_tier_one ... ok`
   - `test topology_has_river_crossing_is_symmetric_across_all_64_node_pairs ... ok`
   - `test world_bridge::tests::dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected ... ok`
   - `test save_v3::tests::save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head ... ok`
5. `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim` → exit `0`:
   - `agriculture DUAL_RUN=PASS REPLAY_SHA256="b493e9577d7a0270eff14fa2092a32be169c79cc96e9ffeaf2205f39fb7b67d3" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
   - `autonomy DUAL_RUN=PASS REPLAY_SHA256="fbc80d1cc0e49186620165b686595881455f888124a4a334888d5401c43d9763" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`

### 1.3 Line-by-Line Review of Fixes (vs. `challenger_p0_kernel_2/handoff.md`)
- **Challenge 1 [High] — `world_bridge.rs:1321-1334` (`load_strategy_from_vault`, `replay_cmd_log == false`)**:
  - Checks `entries_after = vault.load_cmd_log_from_quarter(&wid, loaded.checkpoint_quarter)?`, `has_unreplayed_cmd = entries_after.iter().any(|(seq, _, _)| *seq > env.cmd_seq)`, and rejects whenever `loaded.target_quarter > loaded.checkpoint_quarter || latest_seq_in_log > env.cmd_seq || has_unreplayed_cmd`.
  - Caller `load_strategy_slot` (`world_bridge.rs:1089-1103`) returns `{"ok": false, "error": err}` without mutating `self.v2_causal`, `self.v2_causal_slot`, or `self.v2_causal_cmd_seq`.
  - Clean checkpoints still load normally, and `v2_causal_resume` remains uncorrupted. **Verified FIXED.**
- **Challenge 2 [High] — `world_bridge.rs:1165-1179` (`save_strategy_to_vault`)**:
  - Checks `vault.has_checkpoint(&wid)?` before `save_checkpoint_outcome`. If present, loads `vault.load_latest(&wid)?`, decodes `CheckpointEnvelope` + `StrategyWorldV2`, and rejects any `latest_world.seed != world.seed` regardless of quarter. Exact-quarter seed check inside `Conflict` (`1215-1224`) also retained. **Verified FIXED.**
- **Challenge 3 [Med] — `river_compact.rs:161-270` (`DualTallyContract`)**:
  - `compute_tally_seal(terms: ContractTerms)` binds all 11 immutable fields (`id`, `from_polity`, `to_polity`, `from_site`, `to_site`, `good`, `contracted_qty`, `unit_price`, `issued_q`, `due_q`, `priority_tier`).
  - `DualTallyContract::new` normalizes `contracted_qty`, `unit_price`, and `priority_tier` before computing the seal and assigns fields from `normalized`.
  - `is_verified_delivery()` enforces `self.lost_qty >= 0` and overflow-safe `self.delivered_qty.checked_add(self.lost_qty) <= Some(self.contracted_qty)`.
  - Legacy 6-arg `compute_tally_hash` kept unused in `crates/` (zero internal callers confirmed via `rg`). **Verified FIXED.**
- **Challenge 4 [Med] — `save_v3.rs:331-372` (`fork_timeline`)**:
  - Rejects `new_world_id` if any row exists in `v3_meta`, `v3_checkpoints`, `v3_pinned_refs`, or `v3_cmd_log` (`rg 'CREATE TABLE' crates/civ-storage/src/save_v3.rs` confirms these are all 4 per-world tables; only `v3_schema_info` is global). **Verified FIXED.**
- **Challenge 5 [Med] — `save_v3.rs:635-687` (`query_cmd_log`)**:
  - `SELECT MIN(seq) FROM v3_cmd_log WHERE world_id=?1` rejects any non-empty log whose minimum `seq` is not `1` (`635-649`). Catches deleted leading row `seq=1` across both `load_cmd_log_from_quarter` and `load_cmd_log_since`. **Verified FIXED** (with 1 Minor false-positive finding at line `683` below).
- **Challenge 6 [Med] — `world_bridge.rs:1205-1212` (`Conflict` snapshot rewind)**:
  - Rejects `CheckpointSaveOutcome::Conflict` when `q < head_q`, where `head_q = latest.target_quarter` (from `v3_meta.head_quarter` via `load_latest`). Same-quarter `q == head_q` snapshot with matching seed still succeeds. **Verified FIXED.**
- **Challenge 7 [Low] — `save_v3.rs:464-470` (`inspect_full`)**:
  - Converts `raw_len` via `usize::try_from(raw_len)` and checks `payload.len() != expected_len`, matching `load_at` and `query_cmd_log`. **Verified FIXED.**
- **Challenge 8 [Low] — `river_compact.rs:958-965` (`topology_has_river_crossing`)**:
  - Canonicalizes `(start, goal) = (from_sid.min(to_sid), from_sid.max(to_sid))` before sorted-adjacency BFS. Direct-edge check (`942-946`) checks both directions. Test verifies all 2,016 undirected pairs on seed `600_079`. **Verified FIXED.**
- **Optional Safety 1 — `river_compact.rs:839` (`allocate_three_tier`)**:
  - `r.priority_tier <= 1` handles `priority_tier == 0` as Tier 1 instead of silently dropping it. **Verified FIXED.**
- **Optional Safety 2 — `save_v3.rs:56-117, 553-576` & `world_bridge.rs:1152, 1234` (`append_cmd_log_and_head`)**:
  - Factored `append_cmd_log_inner(&Connection, ...)` and wrapped insert + `v3_meta.head_quarter` upsert inside one SQLite transaction. Used by both `persist_cmd_log_entry` and `Conflict` snapshot saves. **Verified FIXED.**

### 1.4 Findings (Review & Adversarial Critique)

#### [Minor] Finding 1 — False-positive error on `load_cmd_log_since(world_id, 0)` when `seq=1` is at `quarter=0`
- **What**: Redundant `else if quarter_bound == 0 && seq_u != 1` branch in `crates/civ-storage/src/save_v3.rs:683-687`.
- **Where**: `crates/civ-storage/src/save_v3.rs:683-687` inside `query_cmd_log`.
- **Why**: Lines `635-649` already guarantee `MIN(seq) == Some(1)` for any non-empty `v3_cmd_log`. However, `load_cmd_log_since(world_id, 0)` executes `WHERE world_id=?1 AND quarter > 0 ORDER BY seq ASC`. On a valid Q0-start game with `seq=1` at `quarter=0` and `seq=2` at `quarter=1`, `MIN(seq)` is `1` (passes lines `643-649`), the query returns `[(2, 1, ...)]`, and line `683` falsely returns `Err("corrupted cmd_log {world_id}: expected first seq=1 at q0, got 2")`.
- **Blast radius**: Low currently — `rg` confirms zero callers of `load_cmd_log_since` outside `save_v3.rs` tests (which start at `q=10`). However, `load_cmd_log_since` is part of the `PROJECT.md` public interface contract.
- **Suggestion**: Delete the redundant `else if quarter_bound == 0 && seq_u != 1` branch at `save_v3.rs:683-687` (lines `635-649` already enforce the invariant), and add a test for `seq=1 @ q=0, seq=2 @ q=1` with `load_cmd_log_since(w, 0)`.

#### [Minor] Finding 2 — Confusing error wording when `target_quarter > checkpoint_quarter` with equal `cmd_seq`
- **What**: `world_bridge.rs:1329` formats `cmd_seq {} > {}` unconditionally, producing `cmd_seq 0 > 0` when `loaded.target_quarter > loaded.checkpoint_quarter` is the triggering condition.
- **Suggestion**: Cosmetic only; rephrase to `cmd_seq {}/checkpoint {}`.

#### [Minor] Finding 3 — `fork_timeline` performs 3 writes without a single transaction
- **What**: `save_v3.rs:364-371` executes `save_checkpoint`, `UPDATE v3_meta`, and `pin_anchor` sequentially rather than in one SQLite transaction. Low practical risk; worth wrapping if `save_v3.rs` is next modified.

### 1.5 Integrity Check
- No hardcoded test outputs, no dummy/facade implementations, no skipped assertions, no new `#[allow]`/`HashMap`/`HashSet`/`unsafe`/`todo!`/`unimplemented!`/`panic!` tokens, no modified `Cargo.toml`/`Cargo.lock` or frozen paths.

---

## 2. Logic Chain
1. `git diff --name-only fe7b13d1..264c66e8` and `git status --short` confirm the patch strictly stays within the 4 allowed Rust files and preserves all frozen files/contracts.
2. Independent execution of all 5 required verification commands exited `0`, confirming module graph boundaries, formatting, warning-free release clippy, `228/228` passing tests (including all 5 new/upgraded regression tests), and identical dual-run simulation hashes.
3. Line-by-line review of all 4 file diffs confirms every one of the 8 Iter 2 findings (2 High, 4 Med, 2 Low) plus both optional safety hardenings is genuinely and cleanly implemented with proper fail-closed behavior and test coverage.
4. Adversarial critique of `query_cmd_log` uncovered one Minor newly introduced false-positive edge case (`save_v3.rs:683`) on `load_cmd_log_since(w, 0)` when `seq=1` is at `quarter=0`. Because `load_cmd_log_since` has zero production callers (`world_bridge.rs` uses `load_cmd_log_from_quarter` only), this is non-blocking for Phase 0 runtime but should be cleaned up in the next touch to `save_v3.rs` (or prior to any Phase 1 caller using `load_cmd_log_since`).

---

## 3. Caveats
- **Runtime scope**: Rust-only re-verification per dispatch. Godot 4.7.2 runtime, `--htm-smoke-fast`, `river_ci_client.py`, and Windows desktop export were not re-run (no edits to `godot-pre/` or `tools/`).
- **Pre-existing deferred items**: `v3_checkpoints.sha256` domain separation (`[5B]`), `causal_world.rs` Tier 1/Tier 2 budget reservation ordering, and `buyer_affordable_qty` floor rounding remain intentionally unchanged outside this commit's allowed file scope.
- **Unverified standalone probe**: Finding 1 (`save_v3.rs:683`) was proven by direct inspection of lines `581-592` and `627-687`; a standalone compiled repro was not built.

---

## 4. Conclusion
**Verdict: `APPROVE`**. Commit `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` cleanly resolves all **2 High, 4 Medium, and 2 Low** defects from `challenger_p0_kernel_2/handoff.md` plus both optional safety hardenings, touches only the 4 allowed Rust files, introduces zero forbidden tokens or test failures, and passes all 5 independent Rust verification gates (`228 passed, 0 failed, 2 ignored`). Track Finding 1 (`save_v3.rs:683` redundant `quarter_bound == 0` check) as a Minor 1-line cleanup before Phase 1 introduces callers of `load_cmd_log_since`.

---

## 5. Verification Method
1. Confirm exact commit & file scope:
   - `git diff --name-only fe7b13d1..264c66e8`
2. Re-run the 5-command Rust verification suite:
   - `python3 -B tools/check_module_graph.py`
   - `cargo fmt --all --check`
   - `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings`
   - `cargo test --workspace --locked --release --offline -- --nocapture`
   - `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim`
3. Inspect Finding 1 directly at `crates/civ-storage/src/save_v3.rs:581-592, 635-687`.
4. **Invalidation conditions**: Any commit after `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` touching `river_compact.rs`, `p0_river_compact.rs`, `world_bridge.rs`, or `save_v3.rs` invalidates this review and requires re-verification.
