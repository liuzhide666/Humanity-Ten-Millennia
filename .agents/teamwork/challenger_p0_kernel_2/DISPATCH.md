## 2026-12-31T00:08:06Z
You are `challenger_p0_kernel_2`, an **adversarial empirical verifier** for **Phase 0 Iteration 2 Verification Wave** (`feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`).

## Required Reading (Read First!)
- Verbatim original request: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- Project scope: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- Iter 1 Challenger findings to re-attack: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_p0_kernel_1/handoff.md`
- Remediation handoff: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_remediate_1/handoff.md`

## Rules
- Working dir: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_p0_kernel_2` (write ONLY `DISPATCH.md`, `progress.md`, `handoff.md`).
- STRICTLY READ-ONLY on working tree. Build any standalone probes in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` (`chmod 700`) and delete before reporting! (Point `CARGO_TARGET_DIR` to temp dir if compiling a probe crate.)

## Tasks (Try to BREAK Every Phase 0A Fix!)
1. Re-run adversarial attacks against `river_compact.rs` & `causal_world.rs`:
   - Cross-seller pooling/negative stock with 3+ sellers, mixed tiers, partial buyers.
   - Multi-hop Tier 3 routes sharing a bottleneck edge with Tier 1 & Tier 2 (verify edge sum <= capacity on EVERY edge).
   - Partial insolvency with multiple solvent + partial-insolvent buyers competing for both stock AND edge capacity AND tariff duties.
   - `DualTallyContract::is_verified_delivery` forgery attempts (0==0, swapped sender/receiver, `delivered > contracted`, `contracted = -5`, tampered unit price/good/due_q).
   - `mcf_ssp_johnson_checked` negative cycle, `i64::MAX`, `i64::MIN`, zero-cost cycle, random 500-case fuzz vs Bellman-Ford reference.
2. Re-attack `SaveVaultV3` & `world_bridge.rs`:
   - SQLite tamper of `world_id`/`seq`/`quarter`/`raw_len`/`payload`, negative `seq`/`quarter`, seq gaps on resume, `fork_timeline` with existing cmd log, `prune_unpinned` with unpinned `head_quarter`, `v2_causal_load` seq advance, `v2_causal_save` different-seed same-quarter conflict!
3. Re-attack `state_digest_v2()` with ALL 40+ field mutations (verify **0/40+** missed!).
4. Check `SendFamineRelief` war enemy, `AggressiveLevyNeglect` `estate_part`, undirected `topology_has_river_crossing`.
5. Report **Verdict: `APPROVE` or `REQUEST_CHANGES`** with concrete reproducers if anything breaks, plus `## Unchallenged Areas` if any. Send summary via `send_message`.
