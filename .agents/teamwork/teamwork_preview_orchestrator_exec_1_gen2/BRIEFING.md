# BRIEFING — 2026-12-31T00:25:00Z

## Mission
Execute Humanity: Ten Millennia V4.0 (China Feudal Era, 6000 BCE–1 CE) from `origin/feat/river-live` (`734c0766`) through Phases 0 -> 4 with all 2,120 non-redundant upgrades, 5 anti-cheat CI gates, 10 adversarial acceptance redlines (`A1–A10`), and >=3 independent read-only reviews.

## 🔒 My Identity
- Archetype: teamwork_preview_orchestrator
- Level: Project Orchestrator (top-level execution, gen2)
- Roles: orchestrator, user_liaison, human_reporter, successor
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1_gen2
- Original parent: Sentinel
- Original parent conversation ID: b7540b509574cc75c944c93abc7e034a

## 🔒 My Workflow
- **Pattern**: Project Pattern (Dual-Phase progressive Phase 0 -> Phase 4, Explorer -> Worker -> Parallel Verification Wave [2 Reviewers + 2 Challengers + 1 Auditor] -> Gate)
- **Scope document**: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md
1. **Survey**: Complete for M0; targeted Phase 1 Explorers before editing for M1.
2. **Decompose & Execute**:
   - **M0 (Phase 0 — 河梁闭环, 128 items)** [DONE — GATE PASS @ `264c66e8`]
   - **M1 (Phase 1 — 216节点底座与去AI壳, 296 items / 424 cum)** [in-progress]
   - **M2 (Phase 2 — Era 1–4 6000–476 BCE, 548 items / 972 cum)** [pending]
   - **M3 (Phase 3 — Era 5 战国变法与百家, 576 items / 1,548 cum)** [pending]
   - **M4 (Phase 4 — Era 6 秦汉合拢与全量压测, 572 items / 2,120 cum)** [pending]
   - **M5 (Final Adversarial Hardening & >=3 Independent Read-Only Reviews + A1–A10 Sign-off)** [pending]
3. **On failure**: Retry -> Replace -> Skip (non-critical only; Auditor NON-SKIPPABLE) -> Redistribute -> Redesign.
4. **Succession**: Self-succeed at 20 cumulative subagent spawns (after active subagents complete).
- **Current phase**: 2 (M1 / Phase 1 — 216节点底座与去AI壳)
- **Current focus**: Phase 1 parallel exploration (216-node topology + Rust bridge + backlog; Godot 4096x2048 RG8/LUT/JFA/Clipmap/wharf/bamboo-slip UI; 《八音》 dual-deck AudioStreamSynchronized)

## 🔒 Key Constraints
- STRICTLY DO NOT modify frozen scientific kernel: `crates/civ-core/` (`Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`), `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs` (`SAVE V2`), `valley_012/` 19 GLBs, `WelcomeV2Millennia` node name, `Cargo.toml`, `Cargo.lock`.
- STRICTLY obey `tools/check_module_graph.py`, zero new `#[allow]`, zero new `HashMap`/`HashSet` nondeterminism, zero fabricated padding bytes.
- NEVER run `gh release create` directly in VM to upload release assets (HTTP 401 proxy).
- Work strictly on branch `feat/v4-china-feudal` (HEAD `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`, git `objectformat = sha256`).
- Phase 0 replacement for `ziggurat_temple.obj`: uncompressed `.glb`「良渚玉琮祭坛」(`liangzhu_jade_altar.glb`);「陶寺观象台」arrives in Era 2 modular kit.
- 《八音》audio: auditable CC0/PD samples (骨笛/埙/编磬/瑟/鼓) + pre-baked / Zeng Houyi dual-tone bianzhong physical modal synthesis offline fallback; no sine waves, white noise, tail zero-cutoff, or `AudioStreamInteractive`; use dual-deck `AudioStreamSynchronized`.
- Always include `ORIGINAL_REQUEST.md` path verbatim in every subagent dispatch.
- Always include mandatory anti-cheat warning verbatim in Worker dispatches.
- Never reuse a subagent after it delivers handoff.md — always spawn fresh.
- Audit verdict INTEGRITY VIOLATION is an unconditional binary veto.

## Current Parent
- Conversation ID: b7540b509574cc75c944c93abc7e034a (Sentinel — report milestones & final completion directly to Sentinel, NOT to `_gen1`)
- Updated: 2026-12-31T00:25:00Z

## Key Decisions Made
- Inherited Phase 0 (M0) GATE PASS at `feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`.
- Starting Phase 1 (M1) with 3 parallel targeted Explorers to lock exact file ownership, data schemas, rendering architecture, and audio synthesis design before launching parallel Workers.
- Folding `_gen1/handoff.md` non-blocking hardening backlog items #1–#8 directly into Phase 1 Workers (`#9` leaves frozen `valley_012/audio_manifest.json` untouched).

## Team Roster
| Agent | Type | Work Item | Status | Conv ID |
|-------|------|-----------|--------|---------|
| explorer_p1_topo_data_1 | htm_explorer | M1: 216-node topology, `[i64; 20]`, binary bridge, TOML compiler, 5 CI gates, backlog #1–#3/#8 | completed | dbed0221dff038069978ce187d7b3f44 |
| explorer_p1_render_map_1 | htm_explorer | M1: 4096×2048 RG8/LUT, JFA, bathymetry, Clipmap, wharf diorama, bamboo-slip UI, backlog #4–#7 | completed | 24bb8305162854c203a8da4ccf9938c6 |
| explorer_p1_audio_1 | htm_explorer | M1: 《八音》 dual-deck AudioStreamSynchronized, Zeng Houyi bianzhong modal synthesis, LUFS/seam | completed | 1b39357a36b6d646f6324f74c644bb99 |
| worker_p1_data_gates_1 | htm_worker | M1 Wave 1A: `data/**`, `compile_v4_data.py`, `v4_ci_gates.py`, `prose_slop_linter.py`, backlog #4/#7 | running | a5875de1bdcb24dfbf63dec460a0c6a3 |
| worker_p1_audio_1 | htm_worker | M1 Wave 1A: `bayin_audio`, `generate/verify_bayin_audio.py`, `audio_director.gd`, `default_bus_layout.tres`, `bayin_audio_probe.gd` | running | 79e5559c0dbcbc45a68e1a1d8d0988f7 |

## Succession Status
- Succession required: no
- Spawn count: 5 / 20
- Pending subagents: a5875de1bdcb24dfbf63dec460a0c6a3, 79e5559c0dbcbc45a68e1a1d8d0988f7
- Predecessor: teamwork_preview_orchestrator_exec_1 (a95864d41054e763d6ad594c5d9323ee)
- Successor spawned: none
- Successor generation: —
- Successor state folder: —

## Active Timers
- Heartbeat cron: N/A (cron/schedule tool not exposed in this runtime)
- Safety timer: none

## Artifact Index
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md` — Verbatim user request
- `/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md` — Approved V4.0 Master Plan
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md` — Live project scope & contracts
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1/handoff.md` — Predecessor handoff
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1/GATE_STATUS.md` — Phase 0 gate evidence
