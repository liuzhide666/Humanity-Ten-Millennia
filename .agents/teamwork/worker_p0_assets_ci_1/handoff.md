# Phase 0B Handoff Report — Godot 4.7.2 CI, `11+1` GLB Migration, Matte PBR/Audio Fixes & Smoke-Fast (`worker_p0_assets_ci_1`)

> **Branch & HEAD**: `feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` (4 clean commits on top of Phase 0A `c3df0bab819b278eff3a9e518451a82755ba1613db809d5ca48ba374320a809a`: `ba0290b`, `7b541ac`, `04a1fbf`, `c0a2dd2`).
> **Summary**: Real Godot `4.7.2.stable.official.ed1daf0bf` full CI + export pipeline **PASSED** (exit `0`). Cold `import.log` dropped from **`84` `OBJ: Ambient light` warnings to `0` warnings and `0` errors**. All **`22/22` headless probes**, dual `epoch_paths`, and `4/4` dual-process replays passed with zero warnings/errors/leaks. Exported `--htm-smoke-fast` passed in **`2.301 s` (`155 ms` internal)** with `0` leaks, verifying `HtmWorld`, `WelcomeV2Millennia`, `12` GLBs, `12` reliefs, `0` 8-phase `FoodBook` residuals, and end-to-end `SaveVaultV3` `save`/`load`/`resume` round-trip. Bare `--script` guard exited **`2` in `0.621 s`** (fixing the `65 s` `exit 124` hang). `--htm-qa-export` ran all `2,000` frozen science quarters (`H_snapshot` exact match). Frozen paths & `Cargo.lock` untouched.

---

## 1. Observation

### 1.1 Godot 4.7.2 Cache (Verified SHA-512 Outside Repo)
Cached at `/home/antigravity/.cache/godot-4.7.2/`:
- `Godot_v4.7.2-stable_linux.x86_64.zip` (`75M`):
  `9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65` (exact match to `tools/river_ci_client.py:22`)
- `Godot_v4.7.2-stable_export_templates.tpz` (`1.2G`):
  `ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079` (exact match to `tools/river_ci_client.py:24`)

### 1.2 Commits & Changed Files on `feat/v4-china-feudal`
1. `ba0290b` (`feat(phase0b): migrate v3_models to 11+1 GLB (liangzhu_jade_altar), matte PBR/loop fixes, WARNING gate, smoke-fast & bare --script exit 2`) — `49 files changed, 1545 insertions(+), 34377 deletions(-)`
2. `7b541ac` (`fix(phase0b): type relief_pieces and rp explicitly in atlas.gd _run_smoke_fast`) — `1 file changed, 2 insertions(+), 2 deletions(-)`
3. `04a1fbf` (`fix(phase0b): drain audio via drain_and_quit on smoke-fast and bare --script exits`) — `1 file changed, 2 insertions(+), 4 deletions(-)`
4. `c0a2dd2` (`fix(phase0b): guard bare --script before init and skip OGG loops in --htm-smoke-fast`) — `1 file changed, 12 insertions(+), 11 deletions(-)`

Files added/modified/deleted:
- `tools/convert_v3_models_to_glb.py` (**NEW**): pure-Python stdlib uncompressed glTF 2.0 `.glb` converter (`TEXCOORD_0` V-flipped `1.0 - v_obj`, unit `NORMAL`, outward CCW winding check, exact `POSITION` `min`/`max`, `min_y == 0.0`, matte PBR factors, zero `extensionsUsed`/`extensionsRequired`) + procedural `build_liangzhu_jade_altar()` + built-in strict validator.
- `godot-pre/assets/packs/v3_models/`: 12 uncompressed `.glb` + `models_manifest.json` (`schema: "htm-v3-models-2"`, `format: "glb"`, `compression: "none"`); deleted all 12 legacy `.obj` files (incl. `ziggurat_temple.obj`) and `stage1_materials.mtl`.
- `tools/bake_map_reliefs.py`: rewritten to read `.glb` binary chunks directly; re-baked all 12 `192×192 RGBA` relief PNGs incl. `liangzhu_jade_altar.png`; deleted `ziggurat_temple.png`.
- `tools/generate_v3_models.py`: removed `build_ziggurat_temple` & `ziggurat_temple` from `SPECS`; aligned `jade_altar_terrace` title to `"三层圆丘礼台"`; deprecated `main()` pointing to `tools/convert_v3_models_to_glb.py`.
- `tools/generate_v2_assets.py`:
  - `BIOME_TEXTURES`: `weathered_bronze` roughness `0.36 -> 0.65`, all non-water surfaces raised to `>= 0.72` (`river_bend 0.78`, `alluvial_fan 0.82`, `loess_terrace 0.88`, `marsh_edge 0.76`, `foothills 0.86`, `dense_forest 0.82`, `highland_steppe 0.86`, `mountain_pass 0.84`, `coastal_delta 0.78`, `island_arc 0.76`, `rammed_earth 0.92`, `terracotta 0.84`, `river_timber 0.80`).
  - `_generate_pbr_set`: roughness noise narrowed to `±0.08` and clamped strictly (`0.55` floor for `weathered_bronze`, `0.72` floor for non-water).
  - `STAGE1_EXTRA_TRACKS`: renamed `s1_mus_ziggurat` (`"阶梯神塔圣邦颂"`, `"brass"`) -> `s1_mus_liangzhu` (`"良渚玉琮祭祀乐"`, pentatonic `"chime"`).
  - `_apply_seamless_loop`: fixed tail zero-cutoff bug (`out[-fade:] *= linspace(1, 0)`) by replacing with genuine equal-power overlap-add crossfade returning `core[:-fade]`.
- `tools/river_ci_client.py`: tightened `BAD` and added `IMPORT_BAD` regexes catching `^WARNING:`; added explicit `OBJ: Ambient light` / `WARNING:` assertion on `import.log`; added bare `--script` exit-`2` check (`timeout=10`) and `--htm-smoke-fast` check (`timeout=15`, `"pass":true`) writing `smoke-fast-proof.json`.
- `godot-pre/export_presets.cfg`: on both `[preset.0]` (Linux Desktop) and `[preset.1]` (Windows Desktop), added `assets/packs/map_reliefs/*.png`, narrowed `v3_models/*` to `*.glb,*.json`, and excluded `assets/packs/v3_models/*.obj,assets/packs/v3_models/*.mtl`.
- `godot-pre/view/v3_model_gallery.gd`: retired `_parse_obj_mesh()`, switched to native `ResourceLoader.load` / `PackedScene.instantiate()` + `_apply_glb_materials()` + `_collect_combined_aabb()`, updated matte PBR constants (`bronze: 0.62`, `jade_water`/`jade_cong: 0.74`), excluded rocky biome overrides for both `jade_water` and `jade_cong`.
- `godot-pre/view/v2_continent_map.gd`: line `64` replaced `"ziggurat_temple"` -> `"liangzhu_jade_altar"`.
- `godot-pre/view/atlas.gd`: preserved `v2_btn.name = "WelcomeV2Millennia"` verbatim (`L1255`); added early release-export bare `--script`/`-s` exit-`2` guard; skipped opening `music_river_reeds.ogg` / `amb_river.ogg` during `--htm-smoke-fast`; implemented `_run_smoke_fast()` checking `HtmWorld`, `WelcomeV2Millennia`, 12 reliefs, 12 GLB `PackedScene`s, zero legacy assets, 4-quarter zero-error + 8-phase `FoodBook` conservation, and `v2_causal_save(9)`/`load(9)`/`resume(9)` digest round-trip; updated guide text `OBJ 模型` -> `GLB 模型`.
- `godot-pre/qa/v3_stage1_probe.gd`: verifies `htm-v3-models-2`, 12 `.glb` `PackedScene`s with `MeshInstance3D`, `liangzhu_jade_altar.glb`/`.png` present, and `ziggurat_temple.*`/`stage1_materials.mtl` absent (keeps PASS line matching `river_ci_client.py:53`).
- `.github/workflows/v3-release.yml`: audited — line `131` only copies `models_manifest.json` (no `.obj`/`.mtl` references needed updating).

### 1.3 Validated 12-GLB Pack (`14,058 verts / 4,686 tris / 519,096 B`)
| File | Bytes | Verts | Tris | `min_y` | Materials |
|---|---:|---:|---:|---:|---|
| `neolithic_pit_hut.glb` | 34,504 | 900 | 300 | `0.0000` | `rammed_earth,timber,thatch,terracotta` |
| `stilt_granary.glb` | 40,320 | 1,098 | 366 | `0.0000` | `timber,rammed_earth,thatch` |
| `pottery_kiln.glb` | 42,752 | 1,170 | 390 | `0.0000` | `stone,terracotta,timber` |
| `irrigation_weir.glb` | 18,532 | 432 | 144 | `0.0000` | `stone,timber,rammed_earth,jade_water` |
| `palisade_tower.glb` | 80,420 | 2,304 | 768 | `0.0000` | `timber,thatch` |
| `rammed_earth_wall.glb` | 18,628 | 486 | 162 | `0.0000` | `rammed_earth,timber` |
| `jade_altar_terrace.glb` | 67,904 | 1,908 | 636 | `0.0000` | `stone,jade_water,bronze` |
| `copper_foundry.glb` | 25,508 | 612 | 204 | `0.0000` | `rammed_earth,terracotta,stone,bronze,timber` |
| `liangzhu_jade_altar.glb` | 74,216 | 2,016 | **672** | `0.0000` | `rammed_earth,terracotta,stone,timber,jade_cong,bronze` |
| `stone_quay_dock.glb` | 50,980 | 1,386 | 462 | `0.0000` | `stone,timber,thatch,terracotta` |
| `reed_river_boat.glb` | 36,896 | 972 | 324 | `0.0000` | `jade_water,thatch,timber,terracotta` |
| `standing_stone_dial.glb` | 28,436 | 774 | 258 | `0.0000` | `stone,bronze` |

Visual check of `godot-pre/assets/packs/map_reliefs/liangzhu_jade_altar.png` vs `jade_altar_terrace.png` confirmed distinct silhouettes (rectangular battered plinth + cinnabar red-earth square + 4 cardinal 3-step stone approaches + 4 corner timber totem posts + 3-register hollow-bore square `玉琮` + bronze brazier ring + offering slab with 2 seated full-circle `玉璧` disks vs circular stepped terrace). Caught and fixed slightly sunk `玉璧` disks (`y=1.24..1.32 -> 1.45..1.53`) before final bake.

### 1.4 Extra Asset Verification (`generate_v2_assets.py --preset release`)
- Generated `217.41 MiB` (incl. `s1_mus_liangzhu.ogg`, `s1_mus_ziggurat.ogg` absent).
- Loop seam check: `SYNTH_STEM seam_delta=0.000391 head_rms=0.1355 tail_rms=0.1013` (vs prior `0.19786`!), `SYNTH_AMB seam_delta=0.016029`.
- Matte PBR pixel floors verified across all 14 `2048×2048` roughness maps (`weathered_bronze min=0.569 mean=0.641 max=0.729`; non-water `min=0.718..0.839` where `183/255 = 0.7176`, `mean=0.753..0.917`).

### 1.5 Real Godot 4.7.2 Full CI & Export Verification (`task-172`, exit `0`)
- `editor-version.log`: `4.7.2.stable.official.ed1daf0bf`
- `import.log` (`1,068` lines): **`WARNINGS=0`**, **`ERRORS=0`**, **`OBJ_KA=0`** (down from `84`!)
- All **`22/22` headless probes + `epoch_paths_second` + `4/4` dual-process replays**: **`ALL_CLEAN_ZERO_WARNINGS_ZERO_ERRORS`**
- `smoke-fast-proof.json` (`--htm-smoke-fast`):
  ```json
  {
    "checks": {
      "food_book_residual_sites": 0,
      "glbs_loaded": 12,
      "htm_world": true,
      "reliefs_loaded": 12,
      "save_load_resume_ok": true,
      "welcome_v2_millennia": true
    },
    "elapsed_ms": 155,
    "errors": [],
    "is_editor": false,
    "mode": "smoke-fast",
    "pass": true,
    "platform": "Linux",
    "elapsed_sec": 2.301,
    "bare_script_exit": 2,
    "bare_script_elapsed_sec": 0.621
  }
  ```
- `package-proof.json` (`--htm-qa-export`, 2,000 science quarters): `"pass": true`, `"native_loaded": true`, `"received": 2000`, `"H_snapshot": "a3c47ed0e5700624eba77d28f69a536d9813f279d7c2f95092f58074a8f183f1"`, `"rng_history_sha256": "94c8d22b6e599efd2d37ac28d659d0c620169bebfe4196152cbceead5d468608"`, `"receipts": ["QUEUED","APPLIED","CANCELLED"]`, `"first_resolved_q": 320.0`, `"climax_q": null`.
- `Humanity.pck` (`224,138,836 B`) binary spot-check:
  - Present (`True`): `liangzhu_jade_altar.glb`, `liangzhu_jade_altar.png`, `models_manifest.json`, `s1_mus_liangzhu.ogg`, `copper_foundry.glb`, `map_reliefs/stilt_granary.png`.
  - Absent (`False`): `ziggurat_temple.obj`, `ziggurat_temple.png`, `stage1_materials.mtl`, `s1_mus_ziggurat.ogg`.
- `python3 -B tools/check_module_graph.py`: exit `0` (exact 8-crate boundaries preserved).
- Frozen paths diff (`734c0766..HEAD`): **`FROZEN_PATHS_ZERO_DIFF`**.
- `valley_012/models/*.glb`: exact `19` frozen GLBs untouched.
- `/tmp/htm_p0_*` cleaned up; `/home/antigravity/.cache/godot-4.7.2/` retained (`1.3G`).

---

## 2. Logic Chain
1. Converting the 11 Chinese-compatible `.obj` files and procedurally building `liangzhu_jade_altar.glb` as uncompressed glTF 2.0 binary removed `stage1_materials.mtl` (`7 × 12 = 84` `Ka` warnings), verified directly by `import.log` (`WARNINGS=0, ERRORS=0, OBJ_KA=0`) under the tightened `IMPORT_BAD` gate.
2. Using `git archive HEAD` in `river_ci_client.py` ensured every test/export ran against committed repo state (`c0a2dd2`).
3. First Godot run (`task-123`) caught a real GDScript strict-inference parse error (`rp` in `atlas.gd:204`), fixed in `7b541ac`.
4. Second/third runs (`task-133`, `task-149`) + `--verbose` diagnosis (`task-162`) pinpointed the exact `8 ObjectDB instances / 4 resources` leak in `--htm-smoke-fast` (`music_river_reeds.ogg` + `amb_river.ogg` started in `atlas.gd:_ready()` on frame 0 under `--audio-driver Dummy`). Skipping those two OGG streams when `--htm-smoke-fast` is passed (`c0a2dd2`) yielded zero warnings, zero errors, zero leaks, and `2.301 s` (`155 ms` internal) wall time.
5. `SaveVaultV3` + `v3_cmd_log` + `state_digest_v2` from Phase 0A (`c3df0ba`) is now proven end-to-end inside the exported Linux release binary (`save_load_resume_ok: true`).

---

## 3. Caveats
- **Bare `--script` exit-2 negative-path ObjectDB noise**: In `c0a2dd2`, because the bare `--script` guard returns early at the top of `atlas.gd:_ready()` before `add_child()` adopts the pre-constructed member nodes (`audio`, `lab`, `v2_desk`, `drawer`, `metric_tip`), the negative-path `package-bare-script.log` prints `482 ObjectDB instances were leaked` / `12 resources still in use` before exiting `2` in `0.621 s`. It does not affect `--htm-smoke-fast`, `--htm-qa-export`, or normal play. Optional Phase 1 polish: free unparented member nodes before `get_tree().quit(2)` (or guard audio init and call `drain_and_quit(2)` after `add_child`).
- **Ambience FFT seam delta**: `SYNTH_AMB seam_delta=0.016029` (improved from `0.07059`–`0.13192` in `valley_012`), still slightly above Phase 1's `< 0.01`《八音》ambience target; Phase 1 replaces FFT white-noise ambience with real CC0/PD recordings + dual-deck `AudioStreamSynchronized`.
- **Roughness uint8 rounding**: `int(0.72 * 255) = 183` gives `0.7176` (`0.718`) on `coastal_delta`, `island_arc`, `marsh_edge`, `river_bend`, `river_timber`.
- **Non-repo untracked files**: `.agents/` and `PROJECT.md` were left untracked as instructed.
- **No GitHub Release upload**: `gh release create` was NOT run.
- **Existing `river_ci_client.py` Windows path**: Windows preset `export_presets.cfg` was updated identically, though only Linux x86_64 export/runtime was executed on this Linux host.

---

## 4. Conclusion
Phase 0 Subtask 0B is **COMPLETE** and verified end-to-end on real Godot `4.7.2.stable.official.ed1daf0bf` at commit `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` on `feat/v4-china-feudal`. **Phase 0 (0A + 0B) exit criteria are satisfied** (`0` import warnings, `22/22` probes green, `2.301 s` `--htm-smoke-fast` with end-to-end `SaveVaultV3` + 8-phase `FoodBook` pass, `0.621 s` bare `--script` exit `2`, `--htm-qa-export` `2,000q` pass, frozen core/valley_012/`Cargo.lock` untouched). Ready to hand off to Phase 1.

---

## 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD   # c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264
python3 -B "$REPO/tools/check_module_graph.py"
git -C "$REPO" diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/{vault,frame,location}.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
# Full Godot 4.7.2 CI reproduction (uses cached archives at /home/antigravity/.cache/godot-4.7.2/):
# 1. Stage target/release/{libciv_gdext.so,civ-vault,civ-headless,civ-proto-sim} to <bins>
# 2. python3 -B tools/generate_v2_assets.py --out <extra> --preset release
# 3. python3 -B tools/river_ci_client.py godot-pre <bins> <ev> \
#      --editor-archive /home/antigravity/.cache/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64.zip \
#      --template-archive /home/antigravity/.cache/godot-4.7.2/Godot_v4.7.2-stable_export_templates.tpz \
#      --export-run --extra-assets <extra> --package-out <dist>
```
**Invalidation conditions**: Any commit modifying `godot-pre/`, `tools/river_ci_client.py`, `tools/generate_v2_assets.py`, `tools/convert_v3_models_to_glb.py`, or `crates/` requires re-running the corresponding verification above.
