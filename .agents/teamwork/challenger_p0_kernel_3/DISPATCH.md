## 2026-12-31T00:19:58Z

You are `challenger_p0_kernel_3`, an **adversarial empirical verifier** for **Phase 0 Iteration 3 Targeted Rust Re-Verification** (`feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`).

## Required Reading (Read First!)
- Verbatim original request: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- Project scope: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- Your predecessor's exact failure reproducers: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_p0_kernel_2/handoff.md`
- Iter 3 Remediation handoff: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_remediate_2/handoff.md`

## Rules
- Working dir: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_p0_kernel_3` (write ONLY `DISPATCH.md`, `progress.md`, `handoff.md`).
- STRICTLY READ-ONLY on working tree. Build any standalone probes in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` (`chmod 700`) with isolated `CARGO_TARGET_DIR` and delete before reporting!

## Tasks (Try to BREAK Every Iter 3 Fix!)
1. Re-run ALL 8 exact empirical reproducers from `challenger_p0_kernel_2`:
   - `v2_causal_load(slot)` with Q5 checkpoint + Q6 cmd_log entries (must fail closed without bricking `v2_causal_resume`!)
   - `save_strategy_to_vault` saving seed `999999` at Q6 into slot holding seed `600050` at Q5 (must reject!)
   - Conflict `Snapshot` at Q5 when `head_quarter == 6` (must reject rewind!)
   - `DualTallyContract::is_verified_delivery()` tampering `unit_price`, `due_q`, `from_site`, `to_site`, `priority_tier`, `lost_qty` (`delivered+lost > contracted`), negative `lost_qty`
   - `fork_timeline` targeting existing `v3_checkpoints` / `v3_meta` / `v3_pinned_refs` / `v3_cmd_log`
   - `load_cmd_log_from_quarter(w, 0)` with deleted leading row `seq=1`
   - `inspect_full` with `raw_len + 1` tamper
   - `topology_has_river_crossing` symmetry across ALL `2,016` node pairs (incl. `(112, 151)`)
2. Also probe `append_cmd_log_and_head` atomicity (confirm rollback on head/constraint failure) and `priority_tier == 0` mapping.
3. Report **Verdict: `APPROVE` or `REQUEST_CHANGES`** with concrete evidence and `## Unchallenged Areas` if any. Send summary via `send_message`.
