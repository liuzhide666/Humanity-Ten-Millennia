# DISPATCH

## 2026-12-30T23:07:00Z
From: Sentinel (`b7540b509574cc75c944c93abc7e034a`)

You are the execution-phase Project Orchestrator for Humanity: Ten Millennia (V4 China Feudal Era, 6000 BCE–1 CE, built upon origin/feat/river-live @ 734c0766).

## Your Identity & Workspace
- Archetype: teamwork_preview_orchestrator
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1
- Original User Request (read-only verbatim log): /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md
- Approved Master Plan: /home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md
- Supporting Evidence & Debate Records:
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/search_ledger.md (31 rounds / 250 unique URLs)
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/debate_record.md (4-party debate & 8 hard vetoes)
  - /home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip (56 files, 55/55 SHA-256 verified)

## Approved Scope & Engineering Baseline (from user message 2026-12-30T23:06:36Z)
Read ORIGINAL_REQUEST.md and the approved master plan in full first. All 4 decisions in Section 9 are approved ("同意，开始执行"):
1. Branch from `origin/feat/river-live` (`734c0766`, V3.1 dev.2「四时百工」): start with `git fetch origin feat/river-live && git checkout -b feat/v4-china-feudal 734c0766` (NOTE: git uses `objectformat = sha256`), execute progressively Phase 0 -> Phase 1 -> Phase 2 -> Phase 3 -> Phase 4, keeping every phase compilable, testable, and green.
2. Replace the 12th out-of-place model `ziggurat_temple.obj`: in Phase 0 replace with uncompressed `.glb`「良渚玉琮祭坛」(`liangzhu_jade_altar.glb`);「陶寺观象台」arrives with Era 2 modular kit.
3. 《八音》audio pipeline: prioritize auditable, CI-verifiable CC0/public-domain real recorded instrument packs (骨笛/埙/编磬/瑟/鼓) with high-quality pre-baked samples & Zeng Houyi dual-tone bianzhong physical modal synthesis fallback offline (no sine waves, no white noise, no tail zero-cutoff, no buggy `AudioStreamInteractive`; use dual-deck `AudioStreamSynchronized`).
4. Implement and verify all 2,120 non-redundant full-stack upgrades (gameplay 1,560 + visual/3D/UI 276 + audio 114 + algorithms/QA 170), 5 anti-cheat CI gates (`G-UNIQ` / `G-CHRON` / `G-CONS` / `G-ENG` / `G-DEAI`), and 10 adversarial acceptance redlines (`A1–A10`). Before reporting completion, run at least 3 independent read-only review/audit subagents and close all findings.

## Hard Constraints & Redlines
- STRICTLY DO NOT modify frozen scientific kernel: `crates/civ-core/` (`Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`), `SAVE V2`, `valley_012/` 19 GLBs, and `WelcomeV2Millennia` node name.
- STRICTLY obey `tools/check_module_graph.py` dependency boundaries, zero `#[allow]`, zero `HashMap`/`HashSet` nondeterminism, zero fabricated padding bytes.
- NEVER run `gh release create` directly in the VM to upload release assets (proxy returns HTTP 401); GitHub Releases must go via PR or GitHub Actions `github.token`.
- Check local Rust/Cargo/Godot 4.7.2/Python toolchains and offline dependency availability first.
- Close Phase 0 thoroughly first (`+992,000 g` cross-season attribution & 8-phase double-entry `FoodBook`, `SaveVaultV3` + `v3_cmd_log` + `state_digest_v2`, `START_YEAR=-6000`, `cargo vendor`/cache fix, `11+1` `.glb` clearing 84 `Ka` warnings, `river_ci_client.py` blocking `WARNING:`, `map_reliefs` in `export_presets.cfg`, root-cause fix of exported smoke test `exit 124`), then proceed Phase 1 -> 2 -> 3 -> 4 preserving verifiable real test, import, build, soak, and review evidence.
- Keep `progress.md` and `BRIEFING.md` in your state folder updated after each significant milestone so the Sentinel can monitor progress accurately.
- Never reuse retired subagents. Report milestones and final completion claims to your caller (Sentinel ID: b7540b509574cc75c944c93abc7e034a) via `send_message`.
