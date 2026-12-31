# BRIEFING — 2026-12-30T23:48:00Z

## Mission
Execute Phase 0 Subtask 0B: provision/verify Godot 4.7.2 cache, migrate `v3_models` to `11+1` uncompressed `.glb` (with `liangzhu_jade_altar.glb` replacing `ziggurat_temple.obj`), re-bake `map_reliefs`, fix `generate_v2_assets.py` matte/seam/rename defects, tighten `river_ci_client.py` `WARNING:` gate, implement `--htm-smoke-fast` + bare `--script` exit 2 guard, commit cleanly on `feat/v4-china-feudal`, and run full real Godot 4.7.2 verification.

## 🔒 My Identity
- Archetype: worker (implementer, qa, specialist)
- Roles: implementer, qa, specialist
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_assets_ci_1
- Original parent: a95864d41054e763d6ad594c5d9323ee
- Milestone: M0 (Phase 0 Subtask 0B)

## 🔒 Key Constraints
- Strictly DO NOT MODIFY: `crates/civ-core/`, `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `godot-pre/assets/packs/valley_012/` (19 frozen GLBs), `Cargo.toml`, `Cargo.lock`, `WelcomeV2Millennia` node name.
- Zero `ziggurat_temple.obj` / `ziggurat_temple.png` / `stage1_materials.mtl` in production `godot-pre/assets/`.
- Uncompressed glTF 2.0 `.glb` only (`TEXCOORD_0` V-flipped `1.0 - v_obj`, normalized `NORMAL`, outward CCW winding, exact `POSITION` min/max, `min_y = 0.0`, matte PBR).
- Differentiate `liangzhu_jade_altar.glb` cleanly from existing `jade_altar_terrace.glb`.
- Never run `gh release create`.
- Do NOT commit `staging/`, `dist/`, `.godot/`, `PROJECT.md`, `.agents/`, or Godot archives.
- Cache Godot 4.7.2 at `/home/antigravity/.cache/godot-4.7.2/`.

## Current Parent
- Conversation ID: a95864d41054e763d6ad594c5d9323ee
- Updated: 2026-12-30T23:48:00Z

## Task Summary
- **What to build**: Phase 0B assets, CI gates, smoke fast-path, and real Godot 4.7.2 verification.
- **Success criteria**: Clean commit on `feat/v4-china-feudal`, `import.log` 0 WARNING / 0 ERROR, 22/22 probes pass, `--htm-smoke-fast` <=15s exit 0 `"pass":true`, bare `--script` exit 2 <5s, `--htm-qa-export` pass.
- **Interface contracts**: `PROJECT.md`
- **Code layout**: `PROJECT.md § Code Layout`

## Change Tracker
- **Files modified**: `tools/convert_v3_models_to_glb.py` (new), `tools/bake_map_reliefs.py`, `tools/generate_v3_models.py`, `tools/generate_v2_assets.py`, `tools/river_ci_client.py`, `godot-pre/export_presets.cfg`, `godot-pre/view/v3_model_gallery.gd`, `godot-pre/view/v2_continent_map.gd`, `godot-pre/view/atlas.gd`, `godot-pre/qa/v3_stage1_probe.gd`, `godot-pre/assets/packs/v3_models/*` (12 GLBs + `models_manifest.json`, deleted 12 OBJs + MTL), `godot-pre/assets/packs/map_reliefs/*` (12 GLB-baked PNGs incl. `liangzhu_jade_altar.png`, deleted `ziggurat_temple.png`).
- **Build status**: PASS (HEAD `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`).
- **Pending issues**: Minor non-blocking exit-cleanup note on bare `--script` negative path (482 unparented node leaks at exit 2 in `0.621s`; documented in `handoff.md`).

## Quality Status
- **Build/test result**: Real Godot 4.7.2 full CI PASS (exit 0): `import.log` 0 WARNING / 0 ERROR / 0 OBJ_KA; 22/22 probes PASS (0 warnings/errors/leaks); dual `epoch_paths` match; 4/4 dual-process replays PASS; `--htm-smoke-fast` PASS in `2.301s` (`155 ms` internal, 0 leaks); bare `--script` exit `2` in `0.621s`; `--htm-qa-export` 2,000q PASS (`H_snapshot` exact match).
- **Lint status**: `py_compile` PASS; `check_module_graph.py` PASS; frozen paths 0 diff.
- **Tests added/modified**: `v3_stage1_probe.gd` updated for GLB/Liangzhu/no-ziggurat; `atlas.gd --htm-smoke-fast` adds end-to-end `SaveVaultV3` save/load/resume + 8-phase `FoodBook` + 12 GLB + 12 relief + `WelcomeV2Millennia` checks.

## Key Decisions Made
- Cached Godot 4.7.2 archives outside repo at `/home/antigravity/.cache/godot-4.7.2/` (SHA-512 verified).
- Visually verified `liangzhu_jade_altar.png` vs `jade_altar_terrace.png`, caught and fixed slightly sunk jade `玉璧` disks before committing.
- Kept `WelcomeV2Millennia` node name verbatim.
- Cleaned `/tmp/htm_p0_*` after audit (~515 MB reclaimed).

## Artifact Index
- `.agents/teamwork/worker_p0_assets_ci_1/DISPATCH.md` — dispatch record
- `.agents/teamwork/worker_p0_assets_ci_1/progress.md` — liveness heartbeat
- `.agents/teamwork/worker_p0_assets_ci_1/handoff.md` — final handoff report
