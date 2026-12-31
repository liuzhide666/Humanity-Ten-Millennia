# Forensic Audit Report — Phase 0 Iteration 3 Remediation (`auditor_p0_3`)

## Forensic Audit Report

**Work Product**: `feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` (Iteration 3 remediation diff `fe7b13d1..264c66e8` + frozen boundaries `734c0766..264c66e8`)
**Profile**: General Project (strict frozen-contract & anti-cheat constraints from `ORIGINAL_REQUEST.md`)
**Audit Type**: Intermediate Milestone Audit (Phase 0 Iteration 3)
**Verdict**: **CLEAN** *(0 integrity violations; minor non-blocking hardening caveats noted below)*

### Audit Scope (`<audit_paths>`)
All 4 Rust files modified in `fe7b13d1..264c66e8`:
- `crates/civ-gameplay-proto/src/river_compact.rs`
- `crates/civ-gameplay-proto/tests/p0_river_compact.rs`
- `crates/civ-gdext/src/world_bridge.rs`
- `crates/civ-storage/src/save_v3.rs`

Plus frozen boundary verification over `734c0766..264c66e8`:
- `crates/civ-core/`, `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `godot-pre/assets/packs/valley_012/`, `Cargo.toml`, `Cargo.lock`.

### Phase Results
- **Check 1 — File Scope & Frozen Boundaries**: **PASS** — `git diff --name-only fe7b13d1..264c66e8` touches ONLY the 4 Rust files (`4 files changed, 607 insertions(+), 129 deletions(-)`; zero edits to `godot-pre/`, `tools/`, `.github/`); `git diff --name-only 734c0766..264c66e8` on frozen paths is empty; `19` GLBs intact in `godot-pre/assets/packs/valley_012/models/`; `WelcomeV2Millennia` preserved at `godot-pre/view/atlas.gd:1264`.
- **Check 2 — Dependency Graph, Token Bans, Whitespace, Secrets & Artifacts**: **PASS** — `python3 -B tools/check_module_graph.py` exit `0`; exact pre-existing `2` `#[allow]`/`#![allow]` code hits (`0` new); exact pre-existing `2` `HashMap`/`HashSet` code hits (`0` new); `git diff --check` clean for both `fe7b13d1..264c66e8` and `734c0766..264c66e8`; secret scan `NO_SECRETS_FOUND`; suspicious-pattern scan `NO_SUSPICIOUS_PATTERNS`; `git status --short` shows only `?? .agents/` and `?? PROJECT.md`; `find -H` artifact scans clean (exit `0`, empty); `.agents/` non-metadata file scan clean (exit `0`, empty).
- **Check 3 — Line-by-Line Authenticity Audit (`fe7b13d1..264c66e8`)**: **PASS** — Every added/modified line across all 4 files implements authentic, mathematically sound logic with zero dummy returns, zero hardcoded test branches, zero suppressed errors, and zero fake padding bytes. All new/updated tests exercise real production paths with non-tautological assertions. Prior caveat from `auditor_p0_2` (non-transactional `append_cmd_log` + `record_head_quarter`) is now closed via `SaveVaultV3::append_cmd_log_and_head`.
- **Check 4 — Target-Scoped Test Execution (`cargo test -p civ-storage -p civ-gdext --locked --release --offline`)**: **PASS** — exit `0`, **33 passed, 0 failed, 2 pre-existing ignored** (`qa1_18`, `qa1_19` requiring `QA1_ROOT`).

---

## 1. Observation

### 1.1 Git State, Diff Scope & Frozen Boundaries
- `git rev-parse HEAD`: `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`
- `git branch --show-current`: `feat/v4-china-feudal`
- `git log -n 5 --oneline`:
  - `264c66e fix(p0): close iteration 3 save/resume, tally seal, and bfs symmetry defects`
  - `fe7b13d fix(p0): close Iteration 1 audit findings across allocator, digest, SaveVaultV3, audio leak, and CI`
- `git status --short`:
  ```
  ?? .agents/
  ?? PROJECT.md
  ```
- `git diff --name-only fe7b13d1..264c66e8`:
  ```
  crates/civ-gameplay-proto/src/river_compact.rs
  crates/civ-gameplay-proto/tests/p0_river_compact.rs
  crates/civ-gdext/src/world_bridge.rs
  crates/civ-storage/src/save_v3.rs
  ```
- `git diff --stat fe7b13d1..264c66e8`: `4 files changed, 607 insertions(+), 129 deletions(-)`
- `git diff --name-only 734c0766..264c66e8 -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock`: empty output (exit `0`).
- `find godot-pre/assets/packs/valley_012/models -maxdepth 1 -name '*.glb' | wc -l`: `19`.
- `git diff --check fe7b13d1..264c66e8`: empty output (exit `0`).
- `git diff --check 734c0766..264c66e8`: empty output (exit `0`).

### 1.2 Policy, Token & Artifact Scans
- `python3 -B tools/check_module_graph.py`: exit `0` (`MODULE_GRAPH_EXIT=0`), exact 8-crate graph:
  - `civ-core -> civ-math, civ-protocol`
  - `civ-gameplay-proto -> civ-core, civ-protocol`
  - `civ-gdext -> civ-core, civ-gameplay-proto, civ-protocol, civ-storage`
  - `civ-headless -> civ-core, civ-lab, civ-protocol, civ-storage`
  - `civ-lab -> civ-core, civ-protocol`
  - `civ-math -> no project dependencies`
  - `civ-protocol -> no project dependencies`
  - `civ-storage -> civ-protocol`
- `grep -rnE '#!?\[allow' crates/`:
  - `crates/civ-gameplay-proto/src/ai_planner.rs:331: #[allow(clippy::too_many_arguments)]` (pre-existing)
  - `crates/civ-core/src/ziggurat.rs:3: #![allow(clippy::excessive_precision)]` (pre-existing)
  - 2 doc-comment mentions (`river_compact.rs:5`, `v2_mechanics.rs:4`)
- `grep -rnE '\b(HashMap|HashSet)\b' crates/`:
  - `crates/civ-core/src/recording.rs:381` (pre-existing)
  - `crates/civ-protocol/src/model.rs:3,458` (pre-existing)
  - 2 doc-comment mentions (`river_compact.rs:5`, `v2_mechanics.rs:4`)
- `grep -rn 'WelcomeV2Millennia' godot-pre/`: preserved at `godot-pre/view/atlas.gd:1264` (`v2_btn.name = "WelcomeV2Millennia"`).
- Secret scan on `git diff fe7b13d1..264c66e8`: `NO_SECRETS_FOUND`.
- Suspicious pattern scan (`\.agents|PASS|FAIL|unsafe\s*\{|todo!|unimplemented!|panic!|std::mem::transmute`) on added diff lines: `NO_SUSPICIOUS_PATTERNS`.
- Pre-populated artifact scans:
  - `find -H ./crates/civ-gameplay-proto/src ./crates/civ-gameplay-proto/tests ./crates/civ-gdext/src ./crates/civ-storage/src ...`: exit `0`, empty output.
  - `find -H '.' -maxdepth 1 \( -type f -o -type l \) \( -name '*.log' -o -name '*result*' -o -name '*output*' \) -print`: exit `0`, empty output.
  - `find .agents -type f ! -name '*.md' -print`: exit `0`, empty output.

### 1.3 Line-by-Line Authenticity Audit of `git diff fe7b13d1..264c66e8`
- **`crates/civ-gameplay-proto/src/river_compact.rs`**:
  - Adds `pub const fn compute_tally_seal(terms: ContractTerms) -> u64` mixing all 11 immutable contract fields (`id`, `from_polity`, `to_polity`, `from_site`, `to_site`, `good_id_u64(terms.good)`, `contracted_qty`, `unit_price`, `issued_q`, `due_q`, `priority_tier`) using `0xcbf2_9ce4_8422_2325_u64`, `0x0000_0100_0000_01b3_u64`, and `h ^= h >> 29`.
  - `DualTallyContract::new` normalizes `contracted_qty.max(0)`, `unit_price.max(0)`, `priority_tier.clamp(1, 3)` before sealing; `expected_tally_hash()` recomputes via `compute_tally_seal` (verified via `grep` that old 6-arg `compute_tally_hash` has no remaining callers in `crates/`).
  - `is_verified_delivery()` adds `self.lost_qty >= 0` and overflow-safe `self.delivered_qty.checked_add(self.lost_qty)` check `<= Some(self.contracted_qty)`.
  - `allocate_three_tier` updates `r.priority_tier == 1` to `r.priority_tier <= 1` so tier `0` is handled as Tier 1.
  - `topology_has_river_crossing` canonicalizes `(start, goal) = (from_sid.min(to_sid), from_sid.max(to_sid))` before undirected BFS.
- **`crates/civ-gameplay-proto/tests/p0_river_compact.rs`**:
  - `dual_tally_rejects_every_tampered_field_and_invalid_lost_qty` mutates each of the 9 immutable fields individually plus `lost_qty = 6`, `-1`, `i64::MAX` and asserts `!c.is_verified_delivery()`.
  - `priority_tier_zero_is_handled_as_tier_one` runs `allocate_three_tier` on real topology/stock and checks allocation `30`.
  - `topology_has_river_crossing_is_symmetric_across_all_64_node_pairs` constructs `StrategyWorldV2::create(600_079)` and checks `(112, 151)` plus all undirected node pairs.
- **`crates/civ-storage/src/save_v3.rs`**:
  - Factors `append_cmd_log_inner(conn: &Connection, ...)` and adds transactional `append_cmd_log_and_head` using `self.conn.transaction()` so `v3_cmd_log` insert and `v3_meta.head_quarter` update commit or roll back atomically.
  - Adds `has_checkpoint(&self, world_id: &str) -> Result<bool, String>`.
  - `fork_timeline` checks all 4 tables (`v3_meta`, `v3_checkpoints`, `v3_pinned_refs`, `v3_cmd_log`) before forking.
  - `inspect_full` converts `raw_len` via `usize::try_from(raw_len)` and checks `payload.len() != expected_len` after zstd decompression.
  - `query_cmd_log` checks `SELECT MIN(seq) FROM v3_cmd_log WHERE world_id=?1` is `1` when non-empty and checks `else if quarter_bound == 0 && seq_u != 1`.
  - `save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head` genuinely tests all 4 dirty-table fork rejections, rollback on seq-gap in `append_cmd_log_and_head`, raw SQLite deletion of `seq=1`, and raw SQLite `raw_len + 1` tampering on `inspect_full`/`load_at`.
- **`crates/civ-gdext/src/world_bridge.rs`**:
  - Both `persist_cmd_log_entry` and the `Conflict` snapshot path in `save_strategy_to_vault` now call `vault.append_cmd_log_and_head(...)` transactionally (no remaining split `append_cmd_log` + `record_head_quarter` calls in `world_bridge.rs`).
  - `save_strategy_to_vault` checks `vault.has_checkpoint(&wid)?`, loads latest checkpoint, rejects `latest_world.seed != world.seed` across all quarters, and rejects `Conflict` snapshot saves when `q < head_q`.
  - `load_strategy_from_vault` (`replay_cmd_log == false`) queries `vault.load_cmd_log_from_quarter(&wid, loaded.checkpoint_quarter)?` and fails closed if `loaded.target_quarter > loaded.checkpoint_quarter || latest_seq_in_log > env.cmd_seq || has_unreplayed_cmd`.
  - Upgraded test `dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected` verifies clean load, dirty-load rejection without corrupting resume, cross-seed rejection at Q6 and Q5, Q5 rewind rejection when `head_quarter=6`, clean post-checkpoint load, same-quarter Q6 `Conflict` snapshot resume, and stale-seq error propagation.

### 1.4 Target-Scoped Cargo Test Execution (`task-26`)
- Started: `2026-12-31T00:20:30Z`, Finished: `2026-12-31T00:20:55Z`, Exit Code: `0`
- Command: `cargo test -p civ-storage -p civ-gdext --locked --release --offline`
- Verbatim summary:
  - `civ-gdext` unit (`src/lib.rs`): `test result: ok. 2 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.23s`
    - `world_bridge::tests::smoke_slot_zero_uses_isolated_world_id ... ok`
    - `world_bridge::tests::dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected ... ok`
  - `civ-storage` unit (`src/lib.rs`): `test result: ok. 5 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.87s`
    - `save_v3::tests::save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head ... ok`
    - (+ 4 pre-existing `save_v3` tests ok)
  - `civ-storage` `tests/qa1_carriers.rs`: `test result: ok. 0 passed; 0 failed; 2 ignored; 0 measured; 0 filtered out; finished in 0.00s` (pre-existing `QA1_ROOT`-gated tests)
  - `civ-storage` `tests/restart.rs`: `test result: ok. 3 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.90s`
  - `civ-storage` `tests/retention.rs`: `test result: ok. 10 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 13.98s`
  - `civ-storage` `tests/save_contract.rs`: `test result: ok. 13 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 5.07s`
  - `civ-storage` doc-tests: `test result: ok. 0 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s`
- **Total**: **33 passed, 0 failed, 2 pre-existing ignored**.

---

## 2. Logic Chain
1. `fe7b13d1..264c66e8` modifies strictly the 4 allowed Rust files, with zero edits to `godot-pre/`, `tools/`, or `.github/`, and `734c0766..264c66e8` has zero diff on all frozen paths and `Cargo.toml`/`Cargo.lock` (Obs. 1.1).
2. `check_module_graph.py` passes, `#[allow]` and `HashMap`/`HashSet` counts remain at the exact pre-existing `2`+`2` code hits (`0` new), whitespace/secrets/suspicious-patterns/pre-populated artifacts/`.agents/` checks are all clean, and `WelcomeV2Millennia` is preserved (Obs. 1.2).
3. Full line-by-line review of all 607 insertions / 129 deletions confirms genuine, non-bypassing production logic and non-tautological regression tests with zero integrity violations (Obs. 1.3).
4. Independent execution of `cargo test -p civ-storage -p civ-gdext --locked --release --offline` succeeded (`33 passed, 0 failed, 2 pre-existing ignored`), including the new `save_v3` and upgraded `world_bridge` regression tests (Obs. 1.4).
5. Therefore, zero integrity violations exist under `ORIGINAL_REQUEST.md` and `PROJECT.md`.

---

## 3. Caveats
1. **[Hardening — Low, Non-Blocking] Interior `cmd_log` gap prior to `quarter_bound`**: In `crates/civ-storage/src/save_v3.rs::query_cmd_log`, the new `MIN(seq) == 1` check catches missing leading `seq=1` even when `quarter_bound > 0`, and contiguous checking catches gaps among returned rows, but if `seq=1` remains at Q1, `seq=2` is deleted at Q2, and `seq=3` is at Q6, `load_cmd_log_from_quarter(wid, 5)` only inspects rows `>= Q5` and would not notice the missing `seq=2`. (Pre-existing partial-window design; not a regression or integrity violation.)
2. **[Hardening — Low, Non-Blocking] Cast style in `append_cmd_log_inner`**: `raw_payload.len() as i64` in `save_v3.rs` (moved verbatim from pre-existing `append_cmd_log`) could use `i64::try_from` for strict overflow hygiene.
3. **[Not Re-Executed Here]**: Per target-scoped instructions, `civ-gameplay-proto` tests (including the 3 new tests in `p0_river_compact.rs`) and Godot runtime tests were NOT re-executed by `auditor_p0_3`; all changes in `river_compact.rs` and `p0_river_compact.rs` were audited statically line-by-line.

---

## 4. Conclusion
**Verdict: `CLEAN`**. Phase 0 Iteration 3 (`feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`) passes all forensic integrity, scope, frozen-boundary, policy, anti-cheat, and target-scoped Rust test checks (**33 passed, 0 failed, 2 pre-existing ignored**).

---

## 5. Verification Method
```bash
cd /home/antigravity/liuzhide666/Humanity-Ten-Millennia
git rev-parse HEAD  # 264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa
git diff --name-only fe7b13d1..264c66e8
git diff --name-only 734c0766..264c66e8 -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
git diff --check 734c0766..264c66e8
python3 -B tools/check_module_graph.py
grep -rnE '#!?\[allow' crates/
grep -rnE '\b(HashMap|HashSet)\b' crates/
cargo test -p civ-storage -p civ-gdext --locked --release --offline
```
**Invalidation conditions**: Any commit after `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` modifying audited or frozen paths invalidates this verdict and requires re-audit.
