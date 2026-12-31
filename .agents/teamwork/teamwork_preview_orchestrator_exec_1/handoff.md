# Soft Handoff — `teamwork_preview_orchestrator_exec_1` → `_gen2`

> **Reason**: Succession threshold reached (**20 / 20** cumulative subagent spawns), all subagents complete (`Pending subagents: none`), and **Phase 0 (M0 — 河梁闭环) Gate = PASS**!
> **Branch & HEAD**: `feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` (cleanly stacked on `origin/feat/river-live` @ `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`).
> **Parent (Sentinel)**: `b7540b509574cc75c944c93abc7e034a` (report ALL milestones and completion claims to Sentinel, NOT to `_gen1`!).

---

## Milestone State
| Milestone | Scope | Items (cum) | Status | Commit / Evidence |
|---|---|---:|---|---|
| **Step 0** | Survey live repo, toolchains, Rust/Godot Phase 0 targets | — | **DONE** | 3 Explorer handoffs + `PROJECT.md` |
| **M0 / Phase 0** | 河梁闭环 (8-phase `FoodBook`, `SaveVaultV3` V3.1 + `v3_cmd_log`, `state_digest_v2`, `START_YEAR=-6000`, `DualTallyContract` + SSP/Johnson MCF, `11+1` `.glb` `liangzhu_jade_altar.glb`, `export_presets.cfg`, `river_ci_client.py` `WARNING:` gate, `--htm-smoke-fast`, offline cargo + `clippy` + Godot 4.7.2 cache) | `128` (`128`) | **DONE (GATE PASS)** | `264c66e8` (`c3df0bab` → `ba0290b` → `7b541ac` → `04a1fbf` → `c0a2dd2` → `fe7b13d1` → `264c66e8`) |
| **M1 / Phase 1** | `216`节点中国底座与去AI壳 (`4096×2048 RG8` + dual 1D LUT, relative `R8G8` JFA, `flow_bathymetry_map`, 7-ring Clipmap, local 3D wharf diorama & shader warmup, `tomllib` compiler + 5 CI gates v1, incremental binary bridge `PackedByteArray`, `[i64; 20]` age buckets, 《八音》 dual-deck `AudioStreamSynchronized` CC0/PD + Zeng Houyi modal bianzhong, single bamboo-slip UI) | `296` (`424`) | **NOT STARTED (NEXT)** | Pending `_gen2` |
| **M2 / Phase 2** | Era 1–4 `6000–476 BCE` (dehydrated old-540 `<=130` hooks, dual-biome farming, 4.2ka flood/drought, Liangzhu/Taosi/Shimao, Taosi Observatory kit, Jin-dao Xi-xing, Fengjian/Jingtian, 841 BCE revolt, Houma covenants, Hangou, tax-leak conservation, cruise/auto-brake, 6 bookmarks, 22,096q soak) | `548` (`972`) | **NOT STARTED** | — |
| **M3 / Phase 3** | Era 5 战国 (`475–221 BCE`: cast iron, Li Kui/Shang Yang, 6 orthogonal schools + limited promises, Sunzi 5 spies, integer Bayesian factor graph Shangji audit, Hezong/Lianheng AI, Dujiangyan/Zhengguo/Honggou, bridge supply lines) | `576` (`1,548`) | **NOT STARTED** | — |
| **M4 / Phase 4** | Era 6 秦汉 (`221 BCE–1 CE`: Three Lords & Nine Ministers, excavated laws, Tuienling, Wuzhu & Salt-Iron debate, Hexi/Western Regions, Huzi breach, land-limit leak, 6 scenarios incl. V3.2 3 prototypes, 3-seed 24,000q soak `<=60s`) | `572` (`2,120`) | **NOT STARTED** | — |
| **M5 / Final Gate** | 5 CI gates (`G-UNIQ`/`G-CHRON`/`G-CONS`/`G-ENG`/`G-DEAI`), 10 redlines (`A1–A10`), >=3 independent read-only reviews & remediation closure | — | **NOT STARTED** | — |

---

## Verified Phase 0 Gate Evidence (`264c66e8`)
- **All 5 required Phase 0 verdicts green** (`GATE_STATUS.md`):
  - `reviewer_p0_full_3`: **APPROVE** (`228 passed / 0 failed / 2 ignored`, `clippy -D warnings`, `fmt`, `check_module_graph.py`, `civ-proto-sim` dual-run PASS, `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=105`, `SAVE_V3_LOAD_Y9500=0.176ms`).
  - `reviewer_p0_assets_2`: **APPROVE** (valid — zero edits to `godot-pre/`, `tools/`, `.github/` since `fe7b13d1`; `12 GLBs / 14,058 verts / 4,686 tris / 519,096 B`, roughness `total_below=0`, `liangzhu_jade_altar.png` visually distinct from `jade_altar_terrace.png`).
  - `challenger_p0_kernel_3`: **APPROVE** (8/8 reproducers PASS, 32/32 tamper cases blocked, `2,016` node pairs symmetric across 4 seeds, `append_cmd_log_and_head` atomic rollback verified, `priority_tier==0` handled; prior Iter 2 `500/500` MCF fuzz & `77/77` `state_digest_v2()` mutation coverage verified).
  - `challenger_p0_assets_2`: **APPROVE** (valid — real Godot `4.7.2` cold import `0` warnings / `0` errors / `0` `OBJ: Ambient light`, **10/10** `--verbose` exported `--htm-smoke-fast` PASS `1.471–2.242s` with `0` leaks & `0` `.ogg` loads, Fault Injection C fail-closed PASS, bare `--script` exit `2` in `0.859s`).
  - `auditor_p0_3`: **CLEAN** (0 integrity violations, frozen paths/`Cargo.lock`/`valley_012` 19 GLBs/`WelcomeV2Millennia` untouched, exact pre-existing `2` `#[allow]` and `2` `HashMap`/`HashSet` code hits).
- **Local Toolchains Ready**:
  - `rustc/cargo 1.100.1` (`CARGO_HOME=/opt/cargo`), `clippy` installed, `cargo fetch --locked` complete (offline builds work with `--offline`).
  - Godot `4.7.2.stable.official.ed1daf0bf` Linux editor + export templates cached and SHA-512 verified at `/home/antigravity/.cache/godot-4.7.2/`.
  - `python3 3.12.16` (`tomllib`, `numpy 2.5.5`, `PIL 13.0.0`), `ffmpeg 6.1.1`, `Xvfb`, Mesa `25.2.8`, `node v22.23.5`. Missing: `blender`, `trimesh`, `pygltflib`, `scipy`, `zstd` CLI (pure-Python stdlib tools work cleanly).
- **Working Tree Status**: Clean except untracked `.agents/` and `PROJECT.md`.

---

## Active Subagents
None (all 20 spawned subagents are retired/idle; heartbeat cron `a95864d41054e763d6ad594c5d9323ee/task-19` cancelled before spawning successor).

---

## Pending Decisions & Phase 1 Non-Blocking Hardening Backlog
Carry these verified Minor/Low polish notes cleanly into Phase 1 (zero blockers for M0):
1. `crates/civ-storage/src/save_v3.rs:683-687`: remove redundant `else if quarter_bound == 0 && seq_u != 1` (false-positive on `load_cmd_log_since(w, 0)` when `seq=1` is at `quarter=0` and `seq=2` at `quarter=1`).
2. `crates/civ-storage/src/save_v3.rs:414,466`: guard `expected_len.saturating_add(1)` against `capacity overflow` on direct SQLite tamper `raw_len = i64::MAX`.
3. `crates/civ-storage/src/save_v3.rs`: consider domain-separating `v3_checkpoints.sha256` by `(world_id, quarter, raw_len)` and checking `world_id`/uncheckpointed `cmd_log` edge cases (`[R3b-EDGE]`, `[R1f-EDGE]`, `[R6b-EDGE]` from `challenger_p0_kernel_3/handoff.md`).
4. `tools/river_ci_client.py:55,281`: broaden `strip_ansi()` for OSC/private-mode CSI/CR, apply `strip_ansi(log)` consistently at line `281`.
5. `godot-pre/view/atlas.gd:277`: explicit `typeof(...)` check on `opening`/`closing` so `null` produces a clean JSON error instead of `SCRIPT ERROR: Nonexistent 'int' constructor`.
6. `godot-pre/view/atlas.gd:130-134`: negative-path bare `--script` leak count (`464` ObjectDB mid-`_ready()` — optional cleanup via deferred `quit(2)`).
7. `tools/convert_v3_models_to_glb.py:797`: assert `compression == "none"` and `count == len(MODEL_SPECS)`.
8. `crates/civ-gameplay-proto/src/causal_world.rs`: refund pessimistic `budget_remaining` if an earlier route hits zero seller stock.
9. `valley_012/audio_manifest.json` stays untouched (frozen); Phase 1 《八音》 builds new CC0/PD + pre-baked Zeng Houyi dual-tone bianzhong modal audio with dual-deck `AudioStreamSynchronized` (`loop_seam_delta < 0.01`, `-16/-20/-18 LUFS`, true peak `<= -1.0 dBTP`).

---

## Remaining Work (Concrete Next Steps for `_gen2`)
1. **State Recovery**: Read copied `DISPATCH.md` + `GATE_STATUS.md`, create `BRIEFING.md` (preserving 🔒 sections, updating State folder to `_gen2`, Spawn count `0 / 20`) + `progress.md`, start a fresh 20-minute `schedule` heartbeat cron.
2. **Phase 1 (`M1`, `296` items / `424` cum — 216节点底座与去AI壳)**:
   - Run targeted Phase 1 Explorers (or Spec Miner + Explorers) on `216`-node China topology (`HydroSHEDS`/`MERIT-Hydro` / deterministic historic coordinates anchoring 9 regions + 4 frontier corridors + key passes/mines/salterns), `4096×2048 RG8` + dual 1D LUT + relative `R8G8` JFA + `flow_bathymetry_map` + 7-ring Clipmap + local 3D wharf diorama & shader warmup, `tomllib` data compiler + `G-UNIQ`/`G-ENG`/`G-CHRON`/`G-CONS`/`G-DEAI` v1 + `prose_slop_linter.py`, incremental binary bridge (`PackedByteArray`) + `[i64; 20]` age buckets, 《八音》 dual-deck `AudioStreamSynchronized` (CC0/PD or pre-baked + Zeng Houyi modal bianzhong), and single bamboo-slip UI (`#EAE0C8`/`#1E1A16` 13.17:1, 65%/52% clickable map).
   - Fold in the Phase 1 hardening backlog items above!
   - Implement via exclusive-ownership Workers, gate with Parallel Verification Wave (2 Reviewers + 2 Challengers + 1 Auditor).
3. **Phase 2 (`M2`, `548` / `972` cum)** → Era 1–4 (`6000–476 BCE`, dehydrated old-540 `<=130` hooks, Taosi Observatory Era 2 kit, 22,096q zero-crash soak).
4. **Phase 3 (`M3`, `576` / `1,548` cum)** → Era 5 战国 (`475–221 BCE`, 6 orthogonal schools, Sunzi 5 spies, integer Bayesian factor graph Shangji audit, Hezong/Lianheng AI, Dujiangyan/Zhengguo/Honggou, bridge supply lines).
5. **Phase 4 (`M4`, `572` / `2,120` cum)** → Era 6 秦汉 (`221 BCE–1 CE`, Three Lords & Nine Ministers, excavated laws, Tuienling, Wuzhu & Salt-Iron debate, Huzi breach, 6 scenarios incl. V3.2 3 prototypes, 3-seed 24,000q soak `<=60s`).
6. **Final Gate (`M5`)**: All 5 CI gates green on all `2,120` non-redundant items, all 10 redlines `A1–A10` verified, **>=3 independent read-only review/audit subagents** with all findings closed, report completion to Sentinel (`b7540b509574cc75c944c93abc7e034a`).

---

## Key Artifacts
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- `/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md`
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1/GATE_STATUS.md`
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1/BRIEFING.md`
- `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_exec_1/progress.md`
- Phase 0 verified handoffs: `worker_p0_rust_1/handoff.md`, `worker_p0_assets_ci_1/handoff.md`, `worker_p0_remediate_1/handoff.md`, `worker_p0_remediate_2/handoff.md`, `reviewer_p0_full_3/handoff.md`, `reviewer_p0_assets_2/handoff.md`, `challenger_p0_kernel_3/handoff.md`, `challenger_p0_assets_2/handoff.md`, `auditor_p0_3/handoff.md`.
