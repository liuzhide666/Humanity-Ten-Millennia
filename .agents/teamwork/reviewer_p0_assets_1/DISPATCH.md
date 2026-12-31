## 2026-12-30T23:49:01Z

You are `reviewer_p0_assets_1`, the **secondary target-scoped Reviewer** for the **Phase 0 Parallel Verification Wave** (`feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`).

## Required Reading (Read First!)
- Verbatim original request: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- Project scope & interface contracts: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- Worker handoff to audit independently: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_assets_ci_1/handoff.md`

## Rules
- Working dir: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/reviewer_p0_assets_1` (write ONLY `DISPATCH.md`, `progress.md`, `handoff.md` here).
- **STRICTLY READ-ONLY on working tree** — do NOT edit repo files, do NOT commit, do NOT put source/probes/data in `.agents/teamwork/`. Stage any scratch files/exports in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` (`chmod 700`) and remove it before reporting.
- Do NOT run concurrent full Cargo builds (`reviewer_p0_full_1` owns the full Rust suite). Timestamp any Godot/asset checks in `progress.md`.

## Tasks (Assets, GLB, Export, CI & Smoke Review)
1. Independently inspect `git diff 734c0766..HEAD -- tools/ godot-pre/ .github/`:
   - `tools/convert_v3_models_to_glb.py`: UV V-flip, outward CCW winding, unit normals, exact min/max, zero compression extensions, matte PBR values.
   - `tools/bake_map_reliefs.py`: reads `.glb` cleanly, 12 PNGs present (`liangzhu_jade_altar.png`), `ziggurat_temple.png` removed.
   - `godot-pre/assets/packs/v3_models/`: verify all 12 `.glb` binaries directly (magic/version/JSON chunk/BIN alignment/no `extensionsUsed`/`extensionsRequired`/roughness ranges/`min_y == 0.0`), zero `.obj`/`.mtl`, `models_manifest.json` accuracy (`htm-v3-models-2`).
   - Visually inspect `liangzhu_jade_altar.png` vs `jade_altar_terrace.png` via `view_file` (images are supported!) to confirm authentic, distinct silhouettes!
   - `godot-pre/assets/packs/valley_012/models/`: verify exact 19 frozen GLBs untouched.
   - `godot-pre/export_presets.cfg`: verify `map_reliefs/*.png`, `v3_models/*.glb`, `v3_models/*.json`, excludes `*.obj,*.mtl` on BOTH presets.
   - `tools/river_ci_client.py`: verify `BAD`/`IMPORT_BAD` genuinely blocks `WARNING:`, checks `OBJ: Ambient light`, runs `--htm-smoke-fast` with `timeout=15`, checks bare `--script` exits `2`.
   - `tools/generate_v2_assets.py`: verify `weathered_bronze` roughness `0.65`, non-water `>= 0.72`, `s1_mus_liangzhu` replacing `s1_mus_ziggurat`, and `_apply_seamless_loop` crossfade (no tail zero-cutoff).
   - `godot-pre/view/atlas.gd`: verify `WelcomeV2Millennia` preserved verbatim, `_run_smoke_fast()` assertions are genuine (not stubbed!), and examine the bare `--script` early-return ObjectDB leak noise caveat (is it a blocker or minor?).
   - `godot-pre/view/v3_model_gallery.gd`, `v2_continent_map.gd`, `qa/v3_stage1_probe.gd`, `generate_v3_models.py`, `.github/workflows/v3-release.yml`.
2. Independently run target-scoped Python validation (`python3 -B tools/convert_v3_models_to_glb.py --validate-only` or inspect via scratch script in `mktemp -d`), and verify no `ziggurat_temple` remains anywhere outside frozen `civ-core` RNG / `compare_random_v1.py`.
3. Write `handoff.md` with clear **Verdict: `APPROVE` or `REQUEST_CHANGES`**, ranked findings, and send summary via `send_message`.
