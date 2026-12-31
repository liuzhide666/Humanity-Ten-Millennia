## 2026-12-30T23:07:47Z

You are a read-only Step 0 Survey Explorer (`explorer_p0_godot_assets_1`).
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_p0_godot_assets_1
- Read FIRST (verbatim): /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md
- Also read: /home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md
- Prior forensics (verify directly against `734c0766` and the evidence zip):
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_v32_evidence_1/handoff.md
  - /home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip

STRICT READ-ONLY: Do NOT edit repository files, do NOT run `git checkout`, do NOT unpack files into the repo (use a temp dir via `mktemp -d` if inspecting zip entries and delete it afterwards, or read directly via Python `zipfile`). Write ONLY inside your state folder (`DISPATCH.md`, `progress.md`, `handoff.md`).

Tasks:
1. Inspect Godot project structure at `734c0766` (`git ls-tree -r --name-only 734c0766`): `project.godot`, `export_presets.cfg`, scenes, GDScripts (`atlas.gd`, `v2_millennia_desk.gd`, `map_orders.gd`, `v2_continent_map.gd`, `WelcomeV2Millennia` node!), shaders, smoke test scripts, CI scripts. Confirm `valley_012/` has 19 frozen GLBs (record their names/sizes/SHA-256 prefixes) and inspect `valley_012/audio_manifest.json`.
2. Inspect `v3_models/` at `734c0766`: list ALL 12 `.obj` files, their `.mtl` files, textures, exact byte sizes, vertex/face counts, exact `Ka` lines causing the 84 import warnings, and every code/scene reference to `v3_models/` and `ziggurat_temple.obj`.
3. Inspect `HTM_V3.2_River_Compact_Evidence.zip` (read-only via `zipfile`):
   - Confirm `import.log` warnings (exact 84 `Ka` lines + any other warnings/errors).
   - Inspect `godot.log` and `offline-cargo.log` completely to determine the EXACT root cause of the exported smoke test `65 s` `exit 124` timeout (why didn't the script exit? missing flag, scene hang, GDExtension load error, missing `map_reliefs`, shader compile, or `quit()` never reached?).
   - Inspect `phase_gaps.csv` structure and `verify.py` (so Phase 0 can also add a regression test mirroring `Site 101` Q11/Q15/Q17/Q18!).
4. Check `export_presets.cfg` line-by-line for `map_reliefs/*.png` and any other missing resources (`v3_models/*.glb`, audio, data tables, etc.). List all files under `map_reliefs/` (if present in `734c0766`).
5. Inspect `generate_v2_assets.py` (if present in `734c0766`) to confirm exact matte PBR / audio defects we will address in Phase 0–1 (roughness, sine waves, white noise, tail zero-cutoff).
6. Produce a concrete Phase 0 Godot/3D/Export/Smoke-Fix blueprint in `handoff.md`:
   - Exact conversion plan for the 11 China-compatible `.obj` files -> uncompressed `.glb` (preserving UVs, normals, textures, matte PBR roughness `0.72–0.96`, zero `Ka` warnings, no Draco/meshopt/KTX2).
   - Procedural geometry & material spec for `liangzhu_jade_altar.glb` (replacing `ziggurat_temple.obj` — authentic Liangzhu tiered altar / jade cong motif, matte stone/rammed-earth/jade roughness, grounded origin, clean normals/UVs, LOD-ready).
   - Exact `export_presets.cfg` diff plan (`map_reliefs/*.png`, `.glb` includes, `.obj`/`.mtl` excludes once replaced).
   - Exact root-cause fix plan for exported smoke test `exit 124` (`<= 15 s` exit 0) and `WelcomeV2Millennia` node preservation.
Report completion back to parent via `send_message`.
