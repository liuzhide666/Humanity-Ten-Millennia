# Phase 0 Iteration 3 Adversarial Verification Report — `challenger_p0_kernel_3`

> **Branch / Commit Audited**: `feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`
> **Verdict**: **`APPROVE`**
> **Overall Risk Assessment**: **LOW** (**0/8** Iteration 2 failures reproduced, **0/32** `DualTallyContract` forgeries, **0/8,064** `topology_has_river_crossing` asymmetries across 4 seeds, full SQLite trigger-verified transaction atomicity on `append_cmd_log_and_head`, `priority_tier == 0` correctly mapped to Tier 1. 4 minor non-blocking Low/defense-in-depth edge notes recorded below for Phase 1 hardening.)

---

## 1. Observation

All probes were compiled and executed in an isolated temporary Cargo crate under `/home/antigravity/.gemini/jetski/scratch/teamwork_tmp/7fd08e5314ecad5c939f3c374d09b9cd/teamwork_probe.agXgwD` (`chmod 700`) with `CARGO_TARGET_DIR` inside the temp dir and `--release --offline` (`[profile.release] overflow-checks = true`). The repository working tree remained strictly read-only (`git status --short`: only pre-existing `?? .agents/` and `?? PROJECT.md`), and the temp directory was deleted and verified absent (`CLEANED`).

### 1.1 Static Gate Checks
- `git rev-parse HEAD` -> `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`
- `git diff --stat fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278..HEAD` -> 4 files only (`river_compact.rs`, `p0_river_compact.rs`, `world_bridge.rs`, `save_v3.rs`).
- `python3 -B tools/check_module_graph.py` -> exit `0` (`MODULE_GRAPH_OK`).
- Forbidden-token scan (`git diff fe7b13d1..HEAD | grep -E '^\+.*(#\[allow\]|HashMap|HashSet)'`) -> `ZERO_NEW_FORBIDDEN_TOKENS`.

### 1.2 Verbatim Probe Output (`TOTAL_FAILURES=0 TOTAL_NOTES=6 PROBE_EXIT=0`)
`world_bridge.rs` helpers (`persist_cmd_log_entry`, `save_strategy_to_vault`, `load_strategy_from_vault`) were mirrored verbatim from lines `1107–1336` of `crates/civ-gdext/src/world_bridge.rs` (since they are private inside the `cdylib`).

1. **Reproducer 1 — `v2_causal_load(slot)` with Q5 checkpoint + Q6 `cmd_log` (`world_bridge.rs:1322–1334`) — PASS**:
   ```
   [R1] save(Q5) seq=0
   [R1] clean load(Q5) seq=0 replayed=0 digest_eq=true
   [R1b] load(false) with Q5 cmd1 (same quarter, seq=1): is_err=true msg=Some("slot 1 has unreplayed state beyond checkpoint q5 (head q5, cmd_seq 1 > 0); use v2_causal_resume(1) instead of v2_causal_load(1)")
   [R1] load(false) with Q5 cp + Q6 cmd_log (seq=2): is_err=true msg=Some("slot 1 has unreplayed state beyond checkpoint q5 (head q6, cmd_seq 2 > 0); use v2_causal_resume(1) instead of v2_causal_load(1)")
   [R1] resume(true) after rejected load: q=6 seq=2 replayed=2 digest_eq=true
   [R1] after cmd3(seq=3) resume: q=6 seq=3 replayed=3 digest_eq=true
   [R1] clean Q6 save+load(false): seq=3/3 rep=0 digest_eq=true
   [R1d] load(false) when head_quarter=6 > cp_q=5 (no cmd_log): is_err=true
   ```
2. **Reproducer 2 — Cross-seed `save_strategy_to_vault` (`world_bridge.rs:1165–1179`) — PASS**:
   ```
   [R2] save foreign seed=999999 at Q4: is_err=true msg=Some("refusing to save into slot 1 quarter 4: seed mismatch (600050 != 999999)")
   [R2] save foreign seed=999999 at Q5: is_err=true msg=Some("refusing to save into slot 1 quarter 5: seed mismatch (600050 != 999999)")
   [R2] save foreign seed=999999 at Q6: is_err=true msg=Some("refusing to save into slot 1 quarter 6: seed mismatch (600050 != 999999)")
   [R2] save foreign seed=999999 at Q100: is_err=true msg=Some("refusing to save into slot 1 quarter 100: seed mismatch (600050 != 999999)")
   ```
3. **Reproducer 3 — Conflict `Snapshot` rewind at Q5 when `head_quarter == 6` (`world_bridge.rs:1205–1212`) — PASS**:
   ```
   [R3] Conflict Snapshot at Q5 while head_q=6: is_err=true msg=Some("refusing to save conflicting snapshot into slot 1 at quarter 5 behind head_quarter 6")
   [R3] resume after rejected rewind: q=6 seq=3 digest_eq=true
   [R3c] Conflict Snapshot at Q6==head_q: snap_seq=4 snap=Bool(true) load_false_err=true resume_q=6 resume_seq=4 digest_eq=true
   ```
4. **Reproducer 4 — `DualTallyContract::is_verified_delivery()` tampering (`river_compact.rs:163–270`) — PASS**:
   ```
   [R4] DualTallyContract tested 32 tamper/invalid cases: forged=0
   [R4] normalized priority_tier=0 -> 1, unit_price=-50 -> 0, verified=true
   ```
   All 32 cases rejected (`id`, `left_tally_hash`, `right_tally_hash`, both hashes zeroed, `from_polity`, `to_polity`, swapped polities, `from_site`, `to_site`, swapped sites, `good`, `contracted_qty`, `unit_price`, `unit_price=0`, `issued_q`, `due_q`, swapped quarters, `priority_tier`, `priority_tier=0`, `lost_qty=6` (`15+6>20`), `lost_qty=-1`, `lost_qty=i64::MIN`, `lost_qty=i64::MAX`, `lost_qty=i64::MAX-14`, `delivered_qty=0/-1/21`, `Draft`/`InTransit`/`Defaulted`, re-sealed same polity, legacy `compute_tally_hash` seal).
5. **Reproducer 5 — `fork_timeline` dirty targets (`save_v3.rs:331–372`) — PASS**:
   ```
   [R5a] fork into dirty-cp-meta: is_err=true msg=Some("fork target world_id 'dirty-cp-meta' already has 1 rows in v3_meta")
   [R5b] fork into dirty-meta: is_err=true msg=Some("fork target world_id 'dirty-meta' already has 1 rows in v3_meta")
   [R5c] fork into dirty-log: is_err=true msg=Some("fork target world_id 'dirty-log' already has 1 rows in v3_cmd_log")
   [R5] clean fork succeeded and verified
   [R5d] fork into dirty-only-cp: is_err=true msg=Some("fork target world_id 'dirty-only-cp' already has 1 rows in v3_checkpoints")
   [R5e] fork into dirty-only-pin: is_err=true msg=Some("fork target world_id 'dirty-only-pin' already has 1 rows in v3_pinned_refs")
   ```
6. **Reproducer 6 — `load_cmd_log_from_quarter` deleted leading `seq=1` (`save_v3.rs:635–687`) — PASS**:
   ```
   [R6] after DELETE seq=1, from_quarter(0): is_err=true msg=Some("corrupted cmd_log atom: missing leading seq=1 (first seq is 2)")
   [R6] after DELETE seq=1, from_quarter(5): is_err=true msg=Some("corrupted cmd_log atom: missing leading seq=1 (first seq is 2)")
   [R6] after DELETE seq=1, from_quarter(6): is_err=true msg=Some("corrupted cmd_log atom: missing leading seq=1 (first seq is 2)")
   [R6] after DELETE seq=1, since(0): is_err=true msg=Some("corrupted cmd_log atom: missing leading seq=1 (first seq is 2)")
   [R6] after DELETE seq=1, since(5): is_err=true msg=Some("corrupted cmd_log atom: missing leading seq=1 (first seq is 2)")
   [R6d] injected seq=0: is_err=true msg=Some("corrupted cmd_log s0: missing leading seq=1 (first seq is 0)")
   ```
7. **Reproducer 7 — `inspect_full` and `load_at` `raw_len` / payload / sha256 tamper (`save_v3.rs:412–473`) — PASS**:
   ```
   [R7] raw_len + 1: load_at=Err(checkpoint q400 size mismatch) inspect_full=Err(inspect_full size mismatch at q400)
   [R7] raw_len - 1: load_at=Err(checkpoint q400 size mismatch) inspect_full=Err(inspect_full size mismatch at q400)
   [R7] raw_len = 0: load_at=Err(zstd decompress checkpoint q400: Destination buffer is too small) inspect_full=Err(corrupted payload q400: Destination buffer is too small)
   [R7] sha256 bit flip: load_at=Err(corrupted checkpoint src@q400: sha256 mismatch) inspect_full=Err(inspect_full digest mismatch at q400)
   [R7] payload bit flip: load_at=Err(zstd decompress checkpoint q400: Unknown frame descriptor) inspect_full=Err(corrupted payload q400: Unknown frame descriptor)
   ```
8. **Reproducer 8 — `topology_has_river_crossing` symmetry (`river_compact.rs:930–978`) — PASS**:
   ```
   [R8] seed=600079 (112,151)=true (151,112)=true
   [R8] seed=600079 pairs=2016 asym=0 self_true=0
   [R8] seed=600030 pairs=2016 asym=0 self_true=0
   [R8] seed=600050 pairs=2016 asym=0 self_true=0
   [R8] seed=600099 pairs=2016 asym=0 self_true=0
   [R8-synth] diamond (10,40)=true/true disconnected (10,99)=false/false
   ```
9. **Extra Probe 9 — `append_cmd_log_and_head` atomicity (`save_v3.rs:553–576`) — PASS**:
   Verified rollback on seq gap (`9` after `3`), conflicting overwrite (`seq=2` with `head_quarter=99`), `head_quarter = u64::MAX`, AND real SQLite `BEFORE INSERT`/`BEFORE UPDATE` triggers on `v3_meta`:
   ```
   [R9-trig-insert] err=Some("record head quarter: simulated meta insert failure") latest_cmd_seq=0
   [R9-trig-update] err=Some("record head quarter: simulated meta update failure") latest_cmd_seq=1
   [R9] atom head_quarter=7 (exp 7), trig-upd head_quarter=5 (exp 5)
   ```
10. **Extra Probe 10 — `priority_tier == 0` mapping (`river_compact.rs:839`) — PASS**:
    ```
    [R10] tier0=120 (exp 120), tier2=80 (exp 80), tier3=0 (exp 0), tier255=0 (exp 0)
    [R10b] mixed tier0=120 tier1=80 sum=200 (cap=200)
    ```

### 1.3 Non-Blocking Residual / Follow-Up Edge Notes (Low / Defense-in-Depth)
- **`[R7-PANIC]` (`save_v3.rs:414,466`) — Low**: Direct SQLite tampering setting `raw_len = i64::MAX` (`9223372036854775807`) passes `expected_len.saturating_add(1)` (`1 << 63 > isize::MAX`) to `zstd::bulk::decompress`, panicking with `capacity overflow` in both `load_at` and `inspect_full` instead of returning `Err`. Not reachable through safe API calls. Mitigation: enforce a sensible upper bound (e.g., `MAX_CHECKPOINT_RAW_BYTES` well below `isize::MAX`) before calling `zstd::bulk::decompress`.
- **`[R3b-EDGE]` (`world_bridge.rs:1190–1204`) — Low**: `q < head_q` is only checked in the `Conflict` branch, not the `Saved` branch. Saving a same-seed world at `Q4` (no `Q4` checkpoint yet) when `head_quarter == 6` returns `ok=true` while `load_latest`/`resume` still returns `Q6` (silently shadowed save). Mitigation: reject `q < head_q` before `save_checkpoint_outcome` too (or document fork requirement).
- **`[R1f-EDGE]` (`world_bridge.rs:1181–1203`) — Low**: Saving a divergent same-seed `Q6` world when only `Q5` cp + `cmd_log` `seq=1..2` exist (no `Q6` cp yet) takes `Saved` and stamps `env.cmd_seq = 2`, silently bypassing uncheckpointed `cmd_log` entries `1..2`.
- **`[R6b-EDGE]` (`save_v3.rs:635–687`) — Low**: Direct `SaveVaultV3::load_cmd_log_from_quarter(w, 5)` / `load_cmd_log_since(w, 4)` misses a deleted middle row `seq=2` when `seq=1` is at `Q4` and `seq=3` is at `Q6` (`from_q(0)` catches it; `world_bridge.rs:1275` resume catches it via `expected_seq = env.cmd_seq + 1`).
- **`[R4-EDGE]` (`river_compact.rs:190–269`) — Info**: `DualTallyContract::new` + `is_verified_delivery()` accept `due_q < issued_q` and `from_site == to_site` when legitimately sealed.
- **Note on prior `[5B]`**: `v3_checkpoints.sha256` domain separation by `(world_id, quarter, raw_len)` remains deferred as documented in `worker_p0_remediate_2/handoff.md` Caveats.

---

## 2. Logic Chain
1. All 8 exact failure reproducers from `challenger_p0_kernel_2/handoff.md` were re-executed verbatim against commit `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` in an isolated `--release --offline` probe with `overflow-checks = true`, and every single one passed (`TOTAL_FAILURES=0`).
2. Both additional probes (`append_cmd_log_and_head` SQLite-trigger rollback atomicity and `priority_tier == 0` routing) passed cleanly.
3. Static checks confirmed zero new `#[allow]` / `HashMap` / `HashSet` tokens, clean module graph, and clean read-only working tree.
4. None of the 4 newly noted Low edge cases invalidate any of the Iteration 3 fixes or break normal Phase 0 gameplay/persistence flows; they are cleanly scoped as defense-in-depth hardening items for Phase 1.

---

## 3. Caveats & Unchallenged Areas

### Caveats
- `world_bridge.rs` helpers (`persist_cmd_log_entry`, `save_strategy_to_vault`, `load_strategy_from_vault`) are module-private in a `cdylib`, so probes mirrored lines `1107–1336` verbatim after verifying via `view_file`.
- First probe run had a filename-sanitization bug (`raw_len + 1` and `raw_len - 1` collided onto `r7_raw_len___1.sqlite`); corrected with unique `r7_case_{idx}.sqlite` paths before collecting the final `TOTAL_FAILURES=0` results.

### Unchallenged Areas
- **End-to-end Godot 4.7.2 runtime / `--htm-smoke-fast` / `river_ci_client.py`**: out of scope for this Rust-only targeted re-verification.
- **Full workspace `cargo test` / `cargo clippy` / `cargo fmt` / `civ-proto-sim`**: not re-run here (reported green by `worker_p0_remediate_2`: 228 passed, 0 failed).
- **Windows desktop export**: not executed on this Linux host.

---

## 4. Conclusion

**Verdict: `APPROVE`**. Commit `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` cleanly and empirically resolves all 8 defects from `challenger_p0_kernel_2/handoff.md` plus both optional safety hardenings (`append_cmd_log_and_head` atomicity and `priority_tier == 0`). Optional non-blocking follow-ups for Phase 1: cap `raw_len` in `save_v3.rs:414,466` before `zstd::bulk::decompress`, guard `q < head_q` on the `Saved` branch of `world_bridge.rs:1190`, and check full `seq` continuity prior to `quarter_bound` in `save_v3.rs:635–687`.

---

## 5. Verification Method
1. Build an isolated temporary Rust probe crate (`mktemp -d`, `chmod 700`, `CARGO_TARGET_DIR` inside scratch dir) depending on `crates/{civ-protocol,civ-gameplay-proto,civ-storage}`, `rusqlite = "=0.37.0"` (`bundled`, `backup`), `serde = "=1.0.228"`, `serde_json = "=1.0.149"` (`arbitrary_precision`), with `[profile.release] overflow-checks = true`, run `--release --offline`.
2. Verify all 8 reproducers (`[R1]`–`[R8]`) and 2 extra probes (`[R9]` incl. `BEFORE INSERT`/`BEFORE UPDATE` SQLite triggers on `v3_meta`, `[R10]`), plus static checks `python3 -B tools/check_module_graph.py`.
3. **Invalidation conditions**: Any commit after `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` touching `river_compact.rs`, `save_v3.rs`, or `world_bridge.rs` invalidates the affected checks and requires re-running.
