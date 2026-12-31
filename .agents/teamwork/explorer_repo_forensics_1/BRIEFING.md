# BRIEFING — 2026-12-30T12:07:00Z

## Mission
Conduct read-only codebase & git forensics comparing `main` (`4d23d1b`, v3.0.0) and `origin/feat/river-live` (`734c0766`, V3.1 dev.2「四时百工」) plus working tree status for **Humanity: Ten Millennia (人类万年)** planning.

## 🔒 My Identity
- Archetype: Explorer (read-only investigation)
- Roles: Investigation, Synthesis
- Working directory: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_repo_forensics_1`
- Original parent: `7c9dfebdd163d8b94a10768916703341`
- Milestone: Planning phase — Repo Forensics

## 🔒 Key Constraints
- Read-only investigation ONLY — do NOT modify, add, delete, checkout, or commit any files outside state folder.
- Never run `git checkout` or `git switch`; use `git show`, `git ls-tree`, `git diff`, `git log`.
- Write outputs ONLY in `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_repo_forensics_1/`.

## Current Parent
- Conversation ID: `7c9dfebdd163d8b94a10768916703341`
- Updated: 2026-12-30T12:07:00Z

## Investigation State
- **Explored paths**: Full git topology (`4d23d1b`..`734c0766`), all 8 Rust workspace crates (`Cargo.toml`, `civ-core`, `civ-protocol`, `civ-gameplay-proto`, `civ-storage`, `civ-gdext`), `godot-pre` (`project.godot`, `preview.tscn`, `atlas.gd`, `v2_millennia_desk.gd`, `v2_continent_map.gd`, `v3_model_gallery.gd`, `v3_actions_codex.gd`, `landscape.gd`, `audio_director.gd`, `734c0766:map_orders.gd`, `qa/live_map.gd`), 3D assets (`v3_models/*.obj`, `stage1_materials.mtl`), CI & tooling (`v3-release.yml`, `check_module_graph.py`, `river_ci_client.py`, `generate_v2_assets.py`, `bake_map_reliefs.py`).
- **Key findings**:
  - `734c0766` is a 9-commit linear descendant of `4d23d1b` (+2,797/-255 across 30 files; 188 -> 205 Rust tests).
  - Verified exact root cause of `+992,000 g` relief jump (`run_ai_quarter` before `FoodBook.start`, AI sends `1,000,000 g` relief with `80 bps` river loss).
  - Verified `SaveVaultV3` has zero production callers (`HtmWorld.v2_causal` is purely in-memory).
  - Verified `84` MTL warnings source (`12 OBJs × 7 materials` with `Ka` in `stage1_materials.mtl`, unused by runtime `FileAccess` OBJ parser).
  - Verified `8000 BCE` vs `6000 BCE` calendar split, 3-layer UI fragmentation, hardcoded 540 actions (`12,479` LOC), and 64-node fictional 2D map scaling ceilings.
- **Unexplored areas**: External `HTM_V3.2_River_Compact_Evidence.zip` (assigned to `explorer_v32_evidence_1`); excluded legacy N01 probes (`cpp/`, `csharp/`).

## Key Decisions Made
- Completed 2 formal forensics rounds (`Round C1: main`, `Round C2: feat/river-live` delta) with verbatim code and commit citations.
- Delivered final `handoff.md` and `search_rounds.md`.

## Artifact Index
- `DISPATCH.md` — Recorded dispatch instructions
- `BRIEFING.md` — Persistent situational awareness (updated)
- `progress.md` — Liveness heartbeat (completed)
- `search_rounds.md` — Formal 2-round forensics log (Round C1 & Round C2)
- `handoff.md` — 5-component codebase & git forensics report
