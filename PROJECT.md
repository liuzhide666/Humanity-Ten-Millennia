# Project: Humanity: Ten Millennia V4.0 (6000 BCE – 1 CE China Feudal Era)

> **Authoritative Baseline**: `origin/feat/river-live` @ `734c0766` (V3.1 dev.2「四时百工」), working branch `feat/v4-china-feudal` (Git `objectformat = sha256`).
> **Master Plan**: approved conversation artifact `v4_china_feudal_master_plan.md` (2026-12-30; stored outside repo root).
> **Scope Note**: P0–P1 (`424` items) are hand-authored core entries; P2–P4 (`1,696` items) are deterministically compiled, era-stratified data-driven entries bound to all `48` explicit `V4AtomicOp` arms and a real acyclic chronological `prereq_ids` DAG. Headless probes verify logic/shaders/assets/bridge; real GPU PNG captures and Windows MSVC builds require dedicated runner/GPU hosts.

## Milestones (2,120 Non-Redundant Upgrades — 1,560 / 276 / 114 / 170)
| # | Name | Items (gp/vs/au/aq) | Cum | Status |
|---|---|---:|---:|---|
| M0 | Phase 0: 河梁闭环 (`FoodBook` 8-phase, `SaveVaultV3` V3.1, `START_YEAR=-6000`, `DualTallyContract`, `mcf_ssp_johnson`, `11+1` `.glb`, `exit 124` fix, `WARNING:` gate) | 128 (`40/28/12/48`) | 128 | DONE (`264c66e`) |
| M1 | Phase 1: 216 节点中国底座与去 AI 壳 (`4096×2048 RG8`, 5-pass JFA `R8G8` SubViewports, `flow_bathymetry`, 7-ring hollow Clipmap, local 3D wharf, `tomllib` compiler, 5 CI gates, `HTMV4BIN` bridge, `[i64; 20]` age buckets, 《八音》 dual-deck `AudioStreamSynchronized`, bamboo-slip WCAG `13.17:1` UI) | 296 (`120/96/36/44`) | 424 | DONE |
| M2 | Phase 2: Era 1–4 (`6000–476 BCE`, `22,096q` soak, conserved tax deduction, 6 eras/bookmarks) | 548 (`440/56/24/28`) | 972 | DONE |
| M3 | Phase 3: Era 5 战国 (`475–221 BCE`, 6 schools, promises, Sunzi 5 spies, zero-peek Shangji factor graph, Hezong utility AI) | 576 (`480/48/22/26`) | 1,548 | DONE |
| M4 | Phase 4: Era 6 秦汉 (`221 BCE–1 CE`, 12 laws, Salt-Iron/Tuienling, 6 hydraulic megaprojects, 6 scenarios, 3-seed `24,000q` soak) | 572 (`480/48/20/24`) | 2,120 | DONE |
| M5 | Final Gate & Audits (`G-UNIQ`/`G-ENG`/`G-CHRON`/`G-CONS`/`G-DEAI` `errors=0`, `worst_jaccard=0.489`, cross-cat `0.429`, **3/3 independent read-only audits PASS**) | — | 2,120 | DONE |

## Frozen Invariants
- `crates/civ-core/` (`Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`) — untouched.
- `crates/civ-storage/src/{vault,frame,location}.rs` (`SAVE V2`) — untouched.
- `godot-pre/assets/packs/valley_012/models/` (19 GLBs) — untouched.
- `WelcomeV2Millennia` node name — preserved.
- `tools/check_module_graph.py` — enforced. Zero new `#[allow]` or `HashMap`/`HashSet`. Zero new external Cargo crates (`Cargo.lock` unchanged).
