## 2026-12-30T23:49:01Z

You are `challenger_p0_kernel_1`, an **adversarial empirical verifier** for the **Phase 0 Parallel Verification Wave** (`feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`).

## Required Reading (Read First!)
- Verbatim original request: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- Project scope & interface contracts: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- Worker handoff to stress-test: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_rust_1/handoff.md`

## Rules
- Working dir: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_p0_kernel_1` (write ONLY `DISPATCH.md`, `progress.md`, `handoff.md` here).
- **STRICTLY READ-ONLY on working tree** — do NOT edit repo files, do NOT commit, do NOT put probes/source in `.agents/teamwork/`. Build any standalone adversarial harness/tests in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` (`chmod 700`) and delete that temp dir before reporting! (Do NOT copy the entire repo tree.)

## Tasks (Empirical Adversarial Stress Testing of Phase 0A)
1. **Try to BREAK `mcf_ssp_johnson` & `DualTallyContract`** (`crates/civ-gameplay-proto/src/river_compact.rs`):
   - Test/probe edge cases against a brute-force/Bellman-Ford reference or logic audit: zero-cost cycles, parallel edges, disconnected nodes, capacities = 0 / overflow near `i64::MAX`, seasonal winter penalty flips, multiple insolvent buyers competing with solvent buyers (does insolvent buyer leak ANY capacity/stock?), tampered `left_tally_hash`/`right_tally_hash`, `Partial` delivery vs `Completed`, `渡市互保` with mismatched peer or `delivered_qty == 0`.
2. **Try to BREAK 8-Phase `FoodBook` & Conservation** (`causal_world.rs`, `river_works.rs`, `ai_empires.rs`):
   - Check multi-command intra-quarter bursts (multiple `SendFamineRelief` + `ResolveEvent` + `ExecuteStage1Action` + `AggressiveLevyNeglect` + `FocusReward` in the same quarter), negative/zero clamped `grain_t`, relief sent to self or war enemy, `food_book_ring` wraparound past `32` quarters, cross-season `prev.closing == curr.opening` across long runs.
3. **Try to BREAK `SaveVaultV3` V3.1 + `v3_cmd_log` + `state_digest_v2`** (`save_v3.rs`, `causal_world.rs`, `world_bridge.rs`):
   - Check tampered SQLite `v3_cmd_log` payload/SHA-256/seq gap, duplicate seq, checkpoint fork/load_at boundary, every single mutable field on `StrategyWorldV2` vs `state_digest_v2()` (find ANY field NOT hashed!), and check whether `v2_causal_save`/`load`/`resume` replays commands strictly in seq order without double-applying commands already inside the checkpoint!
4. **Try to BREAK `START_YEAR = -6_000` & Calendar**:
   - Check `Q0`, `Q1`, `Q3`, `Q4`, `Q23999`, `Q24000`, `EpochId::from_year` boundaries, `time_scale_control.gd` vs `civ-protocol/src/v2.rs`.
5. Run empirical checks (e.g., via Python ctypes/SQLite checks or a minimal temporary Rust crate pointing via `path = ...` / `cargo test` in temp target? Wait — simpler: write a standalone tiny test binary in `mktemp -d` OR compile targeted checks with `rustc`? Careful not to lock/dirty repo! You can run targeted existing tests read-only and write standalone Python/SQLite/Rust-logic fuzzers in `mktemp -d`, OR point `CARGO_TARGET_DIR` to your temp dir if compiling a tiny driver crate that path-depends on repo crates). Clean up temp dir afterwards!
6. Report **Verdict: `APPROVE` or `REQUEST_CHANGES`**, with concrete counterexamples/reproducers for any flaw found (and list `## Unchallenged Areas` honestly if anything couldn't be executed directly). Send summary via `send_message`.
