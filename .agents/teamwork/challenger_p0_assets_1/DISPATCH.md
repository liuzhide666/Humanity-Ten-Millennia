## 2026-12-30T23:49:01Z
Sender: `a95864d41054e763d6ad594c5d9323ee`

You are `challenger_p0_assets_1`, an **adversarial empirical verifier** for the **Phase 0 Parallel Verification Wave** (`feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`).

## Required Reading (Read First!)
- Verbatim original request: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- Project scope & interface contracts: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- Worker handoff to stress-test: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_assets_ci_1/handoff.md`

## Rules
- Working dir: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_p0_assets_1` (write ONLY `DISPATCH.md`, `progress.md`, `handoff.md` here).
- **STRICTLY READ-ONLY on working tree** — do NOT edit repo files, do NOT commit, do NOT put probes/source in `.agents/teamwork/`. Stage ALL scratch probes/outputs in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` (`chmod 700`) and delete that temp dir before reporting!
- Do NOT run concurrent Cargo builds (`reviewer_p0_full_1` owns the full Rust suite). Use cached Godot at `/home/antigravity/.cache/godot-4.7.2/` if needed.

## Tasks (Empirical Adversarial Stress Testing of Phase 0B)
1. **Binary GLB Forensics (all 12 `v3_models/*.glb`)**
2. **Adversarial Audio Loop & PBR Seam Test (`tools/generate_v2_assets.py`)**
3. **Adversarial `tools/river_ci_client.py` `BAD`/`IMPORT_BAD` Regex Test**
4. **Independent Godot 4.7.2 Check (if fast & isolated in temp dir)**
5. **Adversarial Check of `atlas.gd` `--htm-smoke-fast` & bare `--script` guard**
6. Report **Verdict: `APPROVE` or `REQUEST_CHANGES`**, with concrete evidence and `## Unchallenged Areas` if any. Send summary via `send_message`.
