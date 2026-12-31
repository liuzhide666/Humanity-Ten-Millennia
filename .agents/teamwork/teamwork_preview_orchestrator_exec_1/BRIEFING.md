# BRIEFING — 2026-12-30T23:07:30Z

## Mission
Execute Humanity: Ten Millennia V4.0 (China Feudal Era, 6000 BCE–1 CE) from `origin/feat/river-live` (`734c0766`) through Phases 0 -> 4 with all 2,120 non-redundant upgrades, 5 anti-cheat CI gates, 10 adversarial acceptance redlines (`A1–A10`), and >=3 independent read-only reviews.

## 🔒 My Identity
- Archetype: teamwork_preview_orchestrator
- Level: Project Orchestrator (top-level execution)
- Roles: orchestrator, user_liaison, human_reporter, successor
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1
- Original parent: Sentinel
- Original parent conversation ID: b7540b509574cc75c944c93abc7e034a

## 🔒 My Workflow
- **Pattern**: Project Pattern (Dual-Phase progressive Phase 0 -> Phase 4, Explorer -> Worker -> Parallel Verification Wave [2 Reviewers + 2 Challengers + 1 Auditor] -> Gate)
- **Scope document**: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md (to be created after Step 0 Survey)
1. **Survey**: Spawn 3 Explorers in parallel to inspect live branch `origin/feat/river-live` (`734c0766`), toolchains (Rust/Cargo/Godot 4.7.2/Python/Blender/offline cache), Phase 0 code targets, and exact Phase 0 fix strategy.
2. **Decompose & Execute**:
   - **M0 (Phase 0 — 河梁闭环, 128 items)** [in-progress: Survey]
   - **M1 (Phase 1 — 216节点底座与去AI壳, 296 items / 424 cum)** [pending]
   - **M2 (Phase 2 — Era 1–4 6000–476 BCE, 548 items / 972 cum)** [pending]
   - **M3 (Phase 3 — Era 5 战国变法与百家, 576 items / 1,548 cum)** [pending]
   - **M4 (Phase 4 — Era 6 秦汉合拢与全量压测, 572 items / 2,120 cum)** [pending]
   - **M5 (Final Adversarial Hardening & >=3 Independent Read-Only Reviews + A1–A10 Sign-off)** [pending]
3. **On failure**: Retry -> Replace -> Skip (non-critical only; Auditor NON-SKIPPABLE) -> Redistribute -> Redesign.
4. **Succession**: Self-succeed at 20 cumulative subagent spawns (after active subagents complete).
- **Current phase**: 1 (Step 0 Survey)
- **Current focus**: Step 0 Survey & Toolchain/Branch Readiness for Phase 0

## 🔒 Key Constraints
- STRICTLY DO NOT modify frozen scientific kernel: `crates/civ-core/` (`Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`), `SAVE V2`, `valley_012/` 19 GLBs, `WelcomeV2Millennia` node name.
- STRICTLY obey `tools/check_module_graph.py`, zero `#[allow]`, zero `HashMap`/`HashSet` nondeterminism, zero fabricated padding bytes.
- NEVER run `gh release create` directly in VM to upload release assets (HTTP 401 proxy).
- Work strictly on branch `feat/v4-china-feudal` branched from `734c0766` (NOTE: git `objectformat = sha256`).
- Phase 0 replacement for `ziggurat_temple.obj`: uncompressed `.glb`「良渚玉琮祭坛」(`liangzhu_jade_altar.glb`);「陶寺观象台」arrives in Era 2 modular kit.
- 《八音》audio: auditable CC0/PD samples (骨笛/埙/编磬/瑟/鼓) + pre-baked / Zeng Houyi dual-tone bianzhong modal synthesis offline fallback; no sine waves, white noise, tail zero-cutoff, or `AudioStreamInteractive`; use dual-deck `AudioStreamSynchronized`.
- Always include `ORIGINAL_REQUEST.md` path verbatim in every subagent dispatch.
- Always include mandatory anti-cheat warning verbatim in Worker dispatches.
- Never reuse a subagent after it delivers handoff.md — always spawn fresh.
- Audit verdict INTEGRITY VIOLATION is an unconditional binary veto.

## Current Parent
- Conversation ID: b7540b509574cc75c944c93abc7e034a
- Updated: 2026-12-30T23:07:30Z

## Key Decisions Made
- Starting Step 0 Survey with 3 parallel Explorers before creating `feat/v4-china-feudal` or editing any repo file.

## Team Roster
| Agent | Type | Work Item | Status | Conv ID |
|-------|------|-----------|--------|---------|
| explorer_p0_toolchain_git_1 | teamwork_preview_explorer | Step 0: Toolchain, Git, Offline Cargo, CI scripts | completed | e7532a9470b2c330a5f9ee237ec697d2 |
| explorer_p0_rust_kernel_1 | teamwork_preview_explorer | Step 0: Rust kernel Phase 0 targets & blueprint | completed | 55874570ec48c140801633eb7f7d3343 |
| explorer_p0_godot_assets_1 | teamwork_preview_explorer | Step 0: Godot/v3_models/zip/exit 124 blueprint | completed | e7769f713c4de29df8fe6b1b2c432302 |
| worker_p0_rust_1 | teamwork_preview_worker | M0 Subtask 0A: Branch, clippy, offline cargo, Phase 0 Rust | completed | 07af3417ce34bf2498d6228f733a9622 |
| worker_p0_assets_ci_1 | teamwork_preview_worker | M0 Subtask 0B: Godot 4.7.2, 11+1 GLB, export, smoke, CI | completed | 885bfe12d500ca95e327fdfedecc7d46 |
| reviewer_p0_full_1 | teamwork_preview_reviewer | M0 Wave: Full Rust suite + code review | completed (REQUEST_CHANGES: 3 Major) | e5dc6c62faedc7019af24aaa7697612e |
| reviewer_p0_assets_1 | teamwork_preview_reviewer | M0 Wave: GLB/export/CI/smoke review | completed (APPROVE) | 465bea056783c0097bae15af75c9b34c |
| challenger_p0_kernel_1 | teamwork_preview_challenger | M0 Wave: Adversarial kernel/MCF/SaveV3 stress | completed (REQUEST_CHANGES: 1 Crit, 4 High) | 59a41dc8d65e666aa73cca6ce61d7f7a |
| challenger_p0_assets_1 | teamwork_preview_challenger | M0 Wave: Adversarial GLB/audio/CI/smoke stress | completed (REQUEST_CHANGES: 2 High, 1 Med) | 9ecef9d0522781424c8fd0256b3af36a |
| auditor_p0_1 | teamwork_preview_auditor | M0 Wave: Intermediate milestone forensic audit | completed (CLEAN) | f00ae5c361a700559b46441920f42f6f |
| worker_p0_remediate_1 | teamwork_preview_worker | M0 Iter 2: Consolidated remediation of all wave findings | completed | 56da10903bcea093321113998e24c97f |
| reviewer_p0_full_2 | teamwork_preview_reviewer | M0 Iter 2 Wave: Full Rust suite + code review | completed (APPROVE) | 6abbb0af49c860f15d6c158408774fc4 |
| reviewer_p0_assets_2 | teamwork_preview_reviewer | M0 Iter 2 Wave: Assets/CI/smoke review | completed (APPROVE) | 0115df2623ec65b5ad2fb720039e6dcc |
| challenger_p0_kernel_2 | teamwork_preview_challenger | M0 Iter 2 Wave: Adversarial kernel re-attack | completed (REQUEST_CHANGES: 2 High, 4 Med, 2 Low) | 4ad702f4ff42d3410448da9ce63f549d |
| challenger_p0_assets_2 | teamwork_preview_challenger | M0 Iter 2 Wave: Adversarial Godot 10x smoke/regex re-attack | completed (APPROVE) | d1455cd03b86f56dc2c23bb3aee32e11 |
| auditor_p0_2 | teamwork_preview_auditor | M0 Iter 2 Wave: Intermediate milestone forensic audit | completed (CLEAN) | c2104cb19a084a20e2c1642e7151cab3 |
| worker_p0_remediate_2 | teamwork_preview_worker | M0 Iter 3: Surgical Rust fix (world_bridge, save_v3, river_compact) | completed | 3d21a968a84087d683040e10b942e011 |
| reviewer_p0_full_3 | teamwork_preview_reviewer | M0 Iter 3: Full Rust suite + diff review | completed (APPROVE) | 9fa58862c866ee6641e3c0d324facd4c |
| challenger_p0_kernel_3 | teamwork_preview_challenger | M0 Iter 3: 8 exact reproducers re-attack | completed (APPROVE) | 7fd08e5314ecad5c939f3c374d09b9cd |
| auditor_p0_3 | teamwork_preview_auditor | M0 Iter 3: Intermediate milestone forensic audit | completed (CLEAN) | 1865f27f1154119e55f8af454efec74a |

## Succession Status
- Succession required: yes (20/20 reached, all subagents complete, M0 Gate PASS)
- Spawn count: 20 / 20
- Pending subagents: none
- Predecessor: none
- Successor spawned: 7ef7b2a7b15766a9bed90b95b517b1ef
- Successor generation: gen2
- Successor state folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1_gen2

## Active Timers
- Heartbeat cron: cancelled (a95864d41054e763d6ad594c5d9323ee/task-19)
- Safety timer: none

## Artifact Index
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md` — Verbatim user request
- `/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md` — Approved V4.0 Master Plan
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/search_ledger.md` — 31-round search ledger
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/debate_record.md` — 4-party debate & 8 vetoes
