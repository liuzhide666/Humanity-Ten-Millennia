# BRIEFING — 2026-12-30T23:09:40Z

## Mission
Read-only Step 0 survey of Godot project structure, `valley_012/` (19 frozen GLBs + audio manifest), `v3_models/` (12 OBJs + 84 Ka warnings), `HTM_V3.2_River_Compact_Evidence.zip` logs, `export_presets.cfg`, `map_reliefs/`, and `generate_v2_assets.py` at `734c0766` — COMPLETE.

## 🔒 My Identity
- Archetype: Explorer (Read-Only Step 0 Survey)
- Roles: Godot/3D/Assets/Export/Smoke-Test Investigator
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_p0_godot_assets_1
- Original parent: a95864d41054e763d6ad594c5d9323ee
- Milestone: Phase 0 Survey (Godot/3D/Assets/Export/Smoke)

## 🔒 Key Constraints
- STRICT READ-ONLY: Do NOT edit repo files, do NOT run `git checkout`, do NOT unpack files into repo
- Write ONLY inside state folder (`DISPATCH.md`, `BRIEFING.md`, `progress.md`, `handoff.md`)
- Preserve frozen contracts: `valley_012/` 19 GLBs, `WelcomeV2Millennia` node, `crates/civ-core/`, `SAVE V2`
- Report completion back to parent via `send_message`

## Current Parent
- Conversation ID: a95864d41054e763d6ad594c5d9323ee
- Updated: 2026-12-30T23:07:53Z

## Investigation State
- **Explored paths**: `project.godot`, `export_presets.cfg`, `preview.tscn`, `science.gdextension`, `default_bus_layout.tres`, `atlas.gd`, `v2_millennia_desk.gd`, `map_orders.gd`, `v2_continent_map.gd`, `v3_model_gallery.gd`, `audio_director.gd`, 4 shaders, `valley_012/` (19 GLBs + `audio_manifest.json` + `compose_valley_audio.py` + `generate_valley_assets.py`), `v3_models/` (12 OBJs + `stage1_materials.mtl` + `models_manifest.json`), `map_reliefs/` (12 PNGs), `tools/river_ci_client.py`, `tools/river_package.sh`, `tools/generate_v2_assets.py`, `tools/generate_v3_models.py`, `tools/bake_map_reliefs.py`, `tools/river_asset_probe.py`, `tools/river_models_probe.py`, `.github/workflows/v3-release.yml`, `HTM_V3.2_River_Compact_Evidence.zip` (`import.log`, `godot.log`, `offline-cargo.log`, `phase_gaps.csv`, `verify.py`, `check.txt`, `README.md`)
- **Key findings**:
  1. `valley_012/models/` has exactly 19 frozen GLBs (312,948 B); `audio_manifest.json` loops fail `<0.01` seam threshold (up to `0.19786`).
  2. `v3_models/` has 12 OBJs (789,919 B, 12,744 V / 4,248 T, all `y>=0.00`), 0 textures, 7 `Ka` lines -> `12×7=84` warnings.
  3. **Critical catch**: `jade_altar_terrace.obj` (`"三层玉琮祭坛"`) already exists; `liangzhu_jade_altar.glb` replacing `ziggurat_temple.obj` must be differentiated (Fanshan/Yaoshan square earthen altar + recessed hollow jade cong).
  4. `map_reliefs/*.png` (12 × 192×192 RGBA) is missing from `export_presets.cfg` `include_filter`.
  5. `godot.log` `exit 124` root cause: exported release binary (`script_export_mode=2`) expects `-- --htm-qa-export`, NOT `--script`; `atlas.gd:1060` sets `auto_accept_quit=false`, hanging idle; `package_probe.gd` also has 90s deadline (>65s timeout).
  6. `generate_v2_assets.py`: `weathered_bronze=0.36`, FFT noise, tail zero-cutoff (`:113`), sine voices, white-noise ambience, `s1_mus_ziggurat` (`:77`).
  7. VM has `python3 3.12` + `numpy` + `PIL` + `ffmpeg` + `rustc`/`cargo` (no `blender`/`godot`/`trimesh`/`pygltflib`).
- **Unexplored areas**: Exact CLI invocation used to produce `godot.log` (not echoed inside log; caveated in handoff).

## Key Decisions Made
- Recommend pure-Python stdlib `.glb` converter (extending `valley_012/src/generate_valley_assets.py`) with `TEXCOORD_0` V-flip and zero compression.
- Recommend `--htm-smoke-fast` (`<= 15 s` exit 0) plus `--script` fail-fast guard in release exports, preserving `WelcomeV2Millennia` and `--htm-qa-export`.

## Artifact Index
- `.agents/teamwork/explorer_p0_godot_assets_1/DISPATCH.md` — recorded dispatch
- `.agents/teamwork/explorer_p0_godot_assets_1/progress.md` — heartbeat log
- `.agents/teamwork/explorer_p0_godot_assets_1/handoff.md` — complete Phase 0 blueprint report
