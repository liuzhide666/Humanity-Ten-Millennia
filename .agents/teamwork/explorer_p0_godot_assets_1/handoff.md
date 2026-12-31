# Phase 0 Godot / 3D Assets / Export / Smoke-Test Survey & Blueprint (`explorer_p0_godot_assets_1`)

**Executive Summary**: Completed a strict read-only audit of `origin/feat/river-live` (`734c0766`, 646 tracked files) and `HTM_V3.2_River_Compact_Evidence.zip` (`56` files). Confirmed all `19` frozen `valley_012/models/*.glb` files (`312,948 B`), all `12` `v3_models/*.obj` files (`789,919 B`, `12,744 V / 4,248 T`, all grounded at `y=0.00`), the exact `12 × 7 = 84` `Ka` warnings in `import.log`, the missing `assets/packs/map_reliefs/*.png` entry in `export_presets.cfg`, the exact matte PBR / audio synthesis defects in `tools/generate_v2_assets.py` (including line `113` tail zero-cutoff and `weathered_bronze` roughness `0.36`), the root cause of the `65 s` `exit 124` exported smoke timeout, **and a critical discovery**: `jade_altar_terrace.obj` (`"三层玉琮祭坛"`) already exists in `models_manifest.json`, requiring explicit differentiation when replacing `ziggurat_temple.obj` with `liangzhu_jade_altar.glb`.

---

## 1. Observation

### 1.1 Godot Project Structure at `734c0766`

| File | Verified Key Facts (`git show 734c0766:<path>`) |
|---|---|
| `godot-pre/project.godot` | `config_version=5`, `config/version="3.1.0-dev.2"`, `run/main_scene="res://preview.tscn"`, `config/features=PackedStringArray("4.7", "GL Compatibility")`, `renderer/rendering_method="gl_compatibility"`, `window/size=1440×900` (`min 960×640`). |
| `godot-pre/preview.tscn` | Root node `ValleyAtlas` (`Control`), script `res://view/atlas.gd`. |
| `godot-pre/science.gdextension` | `entry_symbol = "gdext_rust_init"`, `compatibility_minimum = "4.7"`, `reloadable = false`, Linux `res://bin/libciv_gdext.so`, Windows `res://bin/civ_gdext.dll`. |
| `godot-pre/default_bus_layout.tres` | 5 buses: `Master` (`0 dB`), `Music` (`-6 dB`), `Ambience` (`-9 dB`), `UI` (`-4 dB`), `Alerts` (`-3 dB`). No limiter/loudness bus FX configured. |
| `godot-pre/export_presets.cfg` | 2 presets: `[preset.0]` Linux Desktop (`x86_64`, `embed_pck=false`, `script_export_mode=2`) and `[preset.1]` Windows Desktop (`x86_64`, `embed_pck=false`, `script_export_mode=2`, `export_angle=2`, `export_d3d12=2`). **Both exclude only `qa/vault_probe.gd`.** |
| `godot-pre/view/atlas.gd` | `:165-169` auto-runs `res://qa/package_probe.gd` ONLY when `"--htm-qa-export" in OS.get_cmdline_user_args()`. `:1039-1046` `drain_and_quit(code := 0)` shuts down audio and waits `0.60s` timer before `get_tree().quit(code)`. `:1060` sets `get_tree().auto_accept_quit = false`. **`:1119` creates `v2_btn.name = "WelcomeV2Millennia"`** (referenced by `godot-pre/qa/map_layout.gd:18`). `:1148-1149` hardcodes guide text mentioning `540 项` and `12 件历史建筑 OBJ 模型`. |
| `godot-pre/view/v2_millennia_desk.gd` | `:93` `name = "V2MillenniaDesk"`, creates `hud = preload("res://view/map_orders.gd").new()` (`:102`). `:507-535` `open_world(seed_str)` always calls `v2_causal_open` (no save/load/resume endpoint). `:521-524` falls back to `res://assets/packs/v3_data/mechanics_540_zh.json`. `:695,936` display `/540`. |
| `godot-pre/view/map_orders.gd` | `:163-167` keeps 32-season `recent` ledger in GDScript RAM only. `:199` calls `map_order_checks(site, peer)`. `:551-626` `draft()` pauses live clock, `commit()` appends to 80-entry in-RAM `audit` (`:613-614`) and resumes only if `not player().active_event is Dictionary` (`:624`). |
| `godot-pre/view/v2_continent_map.gd` | `:64-66` loads 12 relief PNGs from `res://assets/packs/map_reliefs/<piece>.png` (including `"ziggurat_temple"`). `:398` maps `n.wonder -> "jade_altar_terrace"`. `:492-518` `bake_cells()` implements `O(N²)` GDScript Voronoi half-plane clipping over `node_by_id`. |
| `godot-pre/view/v3_model_gallery.gd` | `:19-27` scalar roughness (`rammed_earth: 0.90`, `terracotta: 0.78`, `stone: 0.82`, `timber: 0.76`, `thatch: 0.94`, **`bronze: 0.34`, `jade_water: 0.28`**). `:333` skips PBR textures for `jade_water`. `:342-343` binds `v2_pbr/weathered_bronze/` when present. `:366-426` manual `_parse_obj_mesh()` text parser reversing CCW→CW winding (`:402`). |
| `godot-pre/view/audio_director.gd` | Uses `AudioStreamPlayer` + tweens (zero `AudioStreamInteractive` / `AudioStreamSynchronized` in repo). `:248-274` retires outgoing players after fade via `stop()` + `stream = null` + `remove_child` + `queue_free`. |
| Shaders (4 total) | `godot-pre/view/bank_breeze.gdshader`, `godot-pre/view/irrigation_study_water.gdshader`, `godot-pre/assets/packs/neolithic_v01/water.gdshader`, `godot-pre/assets/packs/river_15/alluvium.gdshader`. |
| `.import` files | `0` tracked `.import` files anywhere in `734c0766`. |
| `tools/river_ci_client.py` | `PROBES` dict (`:31-54`) defines `22` headless probes (incl. `live_map`, `map_orders`, `map_layout`, `v2_desk_probe`, `v3_stage1_probe`). **`:55` `BAD = re.compile(r"^(FAIL |SCRIPT ERROR:|ERROR:)|ObjectDB instances were leaked", re.M)` does NOT catch `WARNING:`.** `:193` runs `--import` with `timeout=900`. `:224` launches exported binary with `--headless --audio-driver Dummy --log-file <log> -- --htm-qa-export` (`timeout=130`). |

### 1.2 Frozen `valley_012/` Assets (DO NOT MODIFY)

Confirmed **exactly `19` GLB files** in `godot-pre/assets/packs/valley_012/models/` (`312,948 B` total; `landscape_probe.gd:35` asserts `observed.size() == 19`):

| # | File | Bytes | SHA-256 Prefix (16 hex) | # | File | Bytes | SHA-256 Prefix (16 hex) |
|---:|---|---:|---|---:|---|---:|---|
| 1 | `field_terrace.glb` | 11,680 | `0f956fc7e5a614ed` | 11 | `round_house.glb` | 26,848 | `e431409000f09047` |
| 2 | `granary_shed.glb` | 20,036 | `d21bc5ef3388110d` | 12 | `semi_subterranean.glb` | 12,372 | `90b4f79f58c03835` |
| 3 | `grass_tuft.glb` | 4,132 | `608886f5415870b7` | 13 | `shrub_bush.glb` | 8,248 | `5d50523c94cd977c` |
| 4 | `longhouse.glb` | 27,276 | `bc2071acef448488` | 14 | `threshing_floor.glb` | 28,880 | `25cd45f64c66f9e0` |
| 5 | `palisade_fence.glb` | 28,172 | `2a3887d378659025` | 15 | `tree_oak.glb` | 10,420 | `e3cc0943e6a4b31c` |
| 6 | `reed_clump.glb` | 8,872 | `0ff845eb505a7268` | 16 | `tree_pine.glb` | 7,124 | `65ec34c9d806ed21` |
| 7 | `rock_boulder.glb` | 4,300 | `b8bee467a9f78789` | 17 | `tree_willow.glb` | 7,932 | `736467557aa33867` |
| 8 | `rock_ledge.glb` | 4,292 | `87c9d90cc049d8ae` | 18 | `wooden_bridge.glb` | 31,636 | `aa9417622a21bdeb` |
| 9 | `rock_pebble_cluster.glb` | 17,428 | `81c79f51601e931f` | 19 | `workshop.glb` | 39,172 | `e336143b62db09b1` |
| 10 | `rock_scree.glb` | 14,128 | `11865ca94967dbec` | | **Total (19)** | **312,948** | *(verified via `git show`)* |

`godot-pre/assets/packs/valley_012/audio_manifest.json` (`version: 0.1.2-proto.2`, `license: CC0-1.0`, `track_count: 13`, `human_audition_status: PENDING_HUMAN_AUDITION`):
- **Music loops (`3` × `64.0 s`)** — ALL exceed Phase 1 target `loop_seam_delta < 0.01`:
  - `music_morning_mist.ogg`: `-14.8 LUFS`, `-3.4 dBFS`, **`loop_seam_delta = 0.19786`**
  - `music_harvest_work.ogg`: `-16.4 LUFS`, `-3.2 dBFS`, **`loop_seam_delta = 0.19489`**
  - `music_winter_field.ogg`: `-15.3 LUFS`, `-3.3 dBFS`, **`loop_seam_delta = 0.15653`**
- **Ambience loops (`6` × `16.0 s`)** — ALL exceed `loop_seam_delta < 0.01`:
  - `amb_river.ogg` (`-18.9 LUFS`, `0.07059`), `amb_wind.ogg` (`-21.0 LUFS`, `0.09555`), `amb_forest_birds.ogg` (`-24.4 LUFS`, `0.03774`), `amb_wetland.ogg` (`-18.9 LUFS`, `0.13192`), `amb_fields.ogg` (`-18.5 LUFS`, `0.03137`), `amb_settlement_murmur.ogg` (`-23.0 LUFS`, `0.06326`).
- **SFX (`4`)**: `sfx_crisis_alert.ogg` (`-12.9 LUFS`), `sfx_settlement_chime.ogg` (`-12.3 LUFS`), `sfx_decree_seal.ogg` (`-19.3 LUFS`), `sfx_human_takeover.ogg` (`-12.8 LUFS`) — 3 of 4 are ~5–6 dB hotter than `-18 LUFS`.

Note: `valley_012/src/generate_valley_assets.py` already provides a pure-Python stdlib binary glTF 2.0 (`.glb`) packer (lines `221-330`, `srgb_to_lin`, `POSITION`, `NORMAL`, `INDICES`, exact `min/max`, `pbrMetallicRoughness`, no compression). It omits `TEXCOORD_0`, which is trivial to add.

### 1.3 `v3_models/` Inventory at `734c0766` (14 files: 12 OBJ + 1 MTL + 1 JSON, 0 textures)

| File | Bytes | SHA-256 (12) | V / VT / VN / F | BBox (X / Y / Z) | `usemtl` |
|---|---:|---|---:|---|---|
| `copper_foundry.obj` | 37,666 | `0615b79e3594` | 612 / 612 / 204 / 204 | `[-2.62,2.60] [0.00,2.85] [-2.22,2.20]` | `bronze, rammed_earth, stone, terracotta, timber` |
| `irrigation_weir.obj` | 26,314 | `f52f2ac47820` | 432 / 432 / 144 / 144 | `[-4.28,4.28] [0.00,1.98] [-1.20,2.38]` | `jade_water, rammed_earth, stone, timber` |
| `jade_altar_terrace.obj` | 119,422 | `294cfe20aa17` | 1908 / 1908 / 636 / 636 | `[-3.66,3.66] [0.00,3.52] [-3.66,3.66]` | `bronze, jade_water, stone` |
| `neolithic_pit_hut.obj` | 55,261 | `08f3a4214953` | 900 / 900 / 300 / 300 | `[-2.68,2.68] [0.00,2.86] [-2.68,2.73]` | `rammed_earth, terracotta, thatch, timber` |
| `palisade_tower.obj` | 145,712 | `4a4cbb477657` | 2304 / 2304 / 768 / 768 | `[-2.65,2.66] [0.00,5.03] [-2.27,0.47]` | `thatch, timber` |
| `pottery_kiln.obj` | 72,170 | `62442bd5d2a8` | 1170 / 1170 / 390 / 390 | `[-2.40,2.40] [0.00,2.95] [-1.90,1.90]` | `stone, terracotta, timber` |
| `rammed_earth_wall.obj` | 29,483 | `c0da86df4bd1` | 486 / 486 / 162 / 162 | `[-3.85,3.85] [0.00,3.94] [-0.95,0.95]` | `rammed_earth, timber` |
| `reed_river_boat.obj` | 59,757 | `f8b2295c3066` | 972 / 972 / 324 / 324 | `[-3.50,3.50] [0.00,3.45] [-1.43,1.43]` | `jade_water, terracotta, thatch, timber` |
| `standing_stone_dial.obj` | 47,462 | `3750ce4809a6` | 774 / 774 / 258 / 258 | `[-3.85,3.85] [0.00,4.35] [-3.85,3.85]` | `bronze, stone` |
| `stilt_granary.obj` | 67,608 | `a78c117affd6` | 1098 / 1098 / 366 / 366 | `[-2.17,2.17] [0.00,4.40] [-1.52,1.89]` | `rammed_earth, thatch, timber` |
| `stone_quay_dock.obj` | 86,258 | `e76132d81a2e` | 1386 / 1386 / 462 / 462 | `[-2.90,2.90] [0.00,3.29] [-2.35,3.65]` | `stone, terracotta, thatch, timber` |
| **`ziggurat_temple.obj`** | **42,806** | `02629dff041f` | **702 / 702 / 234 / 234** | `[-3.40,3.40] [0.00,5.97] [-2.70,3.82]` | `bronze, rammed_earth, stone, terracotta` |
| **OBJ Totals (12)** | **789,919** | — | **12,744 / 12,744 / 4,248 / 4,248** | All grounded at `y = 0.00` | Every OBJ has `mtllib stage1_materials.mtl` |
| `stage1_materials.mtl` | 605 | `7cc0f7245009` | — | — | 7 legacy Phong materials |
| `models_manifest.json` | 4,150 | `d5e3bc3b5c3e` | — | — | Schema `htm-v3-models-1` |

**Exact 7 `Ka` lines in `godot-pre/assets/packs/v3_models/stage1_materials.mtl`** (`12 OBJs × 7 = 84` import warnings):
- `L3`: `rammed_earth` — `Ka 0.22 0.18 0.13` (`Kd 0.72 0.59 0.42`, `Ks 0.08 0.07 0.06`, `Ns 12.0`)
- `L9`: `terracotta` — `Ka 0.24 0.12 0.08` (`Kd 0.74 0.39 0.24`, `Ks 0.12 0.10 0.08`, `Ns 20.0`)
- `L15`: `stone` — `Ka 0.18 0.18 0.17` (`Kd 0.62 0.60 0.56`, `Ks 0.15 0.15 0.14`, `Ns 26.0`)
- `L21`: `timber` — `Ka 0.16 0.11 0.07` (`Kd 0.48 0.33 0.20`, `Ks 0.08 0.07 0.06`, `Ns 10.0`)
- `L27`: `thatch` — `Ka 0.20 0.17 0.10` (`Kd 0.68 0.58 0.34`, `Ks 0.04 0.04 0.03`, `Ns 6.0`)
- `L33`: `bronze` — `Ka 0.22 0.17 0.08` (`Kd 0.78 0.60 0.28`, `Ks 0.62 0.52 0.30`, `Ns 64.0`)
- `L39`: `jade_water` — `Ka 0.10 0.20 0.18` (`Kd 0.28 0.62 0.56`, `Ks 0.42 0.54 0.50`, `Ns 48.0`)

**Every code/config reference to `v3_models/` and `ziggurat_temple`** (outside `v3_models/*.obj` itself):
- `godot-pre/assets/packs/v3_models/models_manifest.json:3,89-90` (`stage1_materials.mtl`, `ziggurat_temple` / `ziggurat_temple.obj`)
- `godot-pre/view/v3_model_gallery.gd:3,74,436` (loads manifest and `.obj` files)
- `godot-pre/view/v2_continent_map.gd:64-65` (loads `map_reliefs/ziggurat_temple.png`)
- `godot-pre/qa/v3_stage1_probe.gd:66,75` (checks `models_manifest.json` has 12 files & `FileAccess.file_exists`)
- `godot-pre/export_presets.cfg:8,24` (`assets/packs/v3_models/*`)
- `.github/workflows/v3-release.yml:131` (copies `models_manifest.json`)
- `tools/bake_map_reliefs.py:9,13,63` (globs `*.obj` + reads `stage1_materials.mtl`)
- `tools/generate_v3_models.py:349,507,515,517` (`build_ziggurat_temple`, `SPECS`, output path)
- `tools/generate_v2_assets.py:77` (`"s1_mus_ziggurat"`, `"阶梯神塔圣邦颂"` — audio track!)
- **DO NOT TOUCH**: `crates/civ-core/src/ziggurat.rs`, `crates/civ-core/src/lib.rs:14`, `crates/civ-core/src/rng.rs:7`, `tools/compare_random_v1.py:167` — those are **NumPy normal RNG Ziggurat constants** (frozen science core).

**Critical Semantic Overlap Catch**: `models_manifest.json:69-74` **already contains** `jade_altar_terrace.obj` (`"三层玉琮祭坛"`, `1,908 V / 636 T`, `"良渚风格三重圆台祭坛与四方石阶，顶端伫立玉琮礼柱与青铜火盆。"`, built in `tools/generate_v3_models.py:301-321`). Meanwhile `ziggurat_temple.obj` (`phase: 5`) is `"三阶泥砖神塔"` (Uruk/Sumerian). When replacing `ziggurat_temple.obj` with `liangzhu_jade_altar.glb`, the implementer MUST visually and architecturally differentiate it from `jade_altar_terrace` (spec in §4.2).

### 1.4 Evidence Zip Inspection (`HTM_V3.2_River_Compact_Evidence.zip`, read-only via `zipfile`)

1. **`import.log` (`804` lines)**:
   - Exactly `84` lines matching `WARNING: OBJ: Ambient light for material` (`12` per material: `rammed_earth`, `terracotta`, `stone`, `timber`, `thatch`, `bronze`, `jade_water`).
   - `0` other warnings, `0` errors, `0` script errors.
2. **`godot.log` (`102` B — verbatim single line)**:
   ```text
   Initialize godot-rust (API v4.7.stable.official, runtime v4.7.2.stable.official, safeguards balanced)
   ```
   - Zero engine banner, zero `SCRIPT ERROR`, zero `PASS`/`FAIL`.
   - `README.md:17` verbatim: *"godot.log 是导出程序直跑脚本的启动记录，65 秒超时退出码 124，未获得脚本通过证据。"*
3. **`offline-cargo.log` (`330` B — verbatim)**:
   ```text
   error: no matching package named `serde` found
   location searched: crates.io index
   required by package `civ-protocol v0.1.0 (<WORKSPACE>/repo/crates/civ-protocol)`
   note: offline mode (via `--offline`) can sometimes cause surprising resolution failures
   ```
4. **`phase_gaps.csv` (`113` lines = UTF-8-SIG BOM header + `112` rows) & `verify.py`**:
   - Header: `seed,route,quarter,phase,delta_g`
   - Sample rows: `600001,0,15,pre,992000.0`, `600001,0,17,pre,992000.0`, `600001,0,18,pre,992000.0` (identical pattern across routes `0..3` per seed).
   - `verify.py` assertions across `12` seeds (`600001..600012`) × `4` routes × `25` quarters (`1,200` rows):
     - `replica == confirm` (two independent processes), `raw[:75] == original`
     - Opening stock `nodes[0][3]` identical across all 4 routes at Q0
     - For `q >= 1`: `start + production - estate - eaten - spoiled == end`
     - `post = nodes[0][3] - end` (`0` mismatches)
     - `pre = start - prev_nodes[0][3]` (`112` mismatches, ALL `+992,000.0 g` in Q15/Q17/Q18)
     - `unmet = demand - eaten == 0` on all 4 routes
     - R1 (`榫卯+架空仓`) > R2 (`轮作+听讼`) first at **Q11 on `12/12` seeds**, stays higher `Q11..Q24`
     - R2 == R3 (`轮作` only) on `12/12` seeds across all `Q0..Q24`
     - `field.log == field2.log == reference-Q8.log` (`27` rows, SHA-256 `9008f488...`)

### 1.5 `export_presets.cfg` & `map_reliefs/` Audit

- `godot-pre/assets/packs/map_reliefs/` **EXISTS** in `734c0766` with **12 PNG files** (all `192×192 RGBA`, total `201,491 B`, including `ziggurat_temple.png` `20,748 B`).
- `export_presets.cfg` lines `8` and `24` `include_filter`:
  ```text
  assets/packs/river_15/*.json,assets/packs/river_15/*.txt,data/*.json,
  assets/packs/neolithic_v01/*.json,assets/packs/neolithic_v01/icons/*.json,
  assets/packs/neolithic_v01/fonts/Noto-CJK-NOTICE.txt,assets/packs/valley_012/*.json,
  assets/packs/panorama/credits.json,assets/packs/river_a04/CREDITS.md,
  assets/packs/custom_audio/*.json,assets/packs/custom_audio/*.md,
  assets/packs/custom_audio/*.ogg,assets/packs/v2_art/*,assets/packs/v2_lore/*.json,
  assets/packs/v2_pbr/**/*.png,assets/packs/v3_art/*,assets/packs/v3_data/*.json,
  assets/packs/v3_models/*
  ```
- **Gaps identified**:
  1. `assets/packs/map_reliefs/*.png` is **missing** from `include_filter` (must be added explicitly so both resource and raw fallback paths are guaranteed in `.pck`).
  2. `assets/packs/v2_lore/*.json` and `assets/packs/v2_pbr/**/*.png` do NOT exist in `734c0766` (injected only by `v3-release.yml` via `--extra-assets` from `generate_v2_assets.py`).
  3. `assets/packs/v3_models/*` will package legacy `.obj`/`.mtl` unless narrowed to `*.glb,*.json` (with `exclude_filter` covering `*.obj,*.mtl` once replaced).
  4. `exclude_filter="qa/vault_probe.gd"` leaves `qa/package_probe.gd` included (required by `atlas.gd:167` `preload("res://qa/package_probe.gd")`).

### 1.6 `generate_v2_assets.py` & `compose_valley_audio.py` Defects

| File & Lines | Confirmed Defect | Quantitative Impact |
|---|---|---|
| `tools/generate_v2_assets.py:52-67` | Low/glossy PBR roughness values | `weathered_bronze=0.36`, `marsh_edge=0.42`, `coastal_delta=0.46`, `island_arc=0.52`, `river_bend=0.55`, `alluvial_fan=0.68` |
| `godot-pre/view/v3_model_gallery.gd:25-26` | Glossy scalar fallback materials | `bronze=0.34`, `jade_water=0.28` |
| `tools/generate_v2_assets.py:300-341` | FFT cloud noise (`_tileable_fbm`) + wide roughness variance | `±0.16` roughness noise around base; synthetic spectral clouds instead of physical grain |
| `tools/generate_v2_assets.py:113` | **Tail zero-cutoff bug** in `_apply_seamless_loop` | `out[-fade:] *= np.linspace(1.0, 0.0, fade)` zeroes the tail while head already crossfaded old tail -> audible dip/seam jump |
| `tools/generate_v2_assets.py:117-145,179,260-297` | Pure additive sine voices + random 8-note motif + pure sine SFX | Synthetic AI timbre (`s1_mus_ziggurat` at `:77` also carries Near-Eastern label) |
| `tools/generate_v2_assets.py:238-257` | FFT-filtered white noise ambience | Artificial surf/wind hiss with linear swell LFO |
| `valley_012/audio_src/compose_valley_audio.py:81-88,196-216,254-255,283` | Sine flute/plucked melody + `rng.uniform(-1,1)` white noise + `3400 Hz` sine cricket + 12 ms edge taper | Produces `loop_seam_delta` up to `0.19786` in `audio_manifest.json` |

### 1.7 Local VM Toolchain Check (for Phase 0 script choices)

- Available: `python3` **3.12.16** (`numpy` OK, `PIL` OK), `ffmpeg`, `rustc`/`cargo`, `node`.
- Missing: `blender`, `godot`/`godot4`, `trimesh`, `pygltflib`, `scipy`.
- **Implication**: GLB conversion and `liangzhu_jade_altar.glb` generation MUST be written in **pure Python stdlib + numpy/PIL** (following `valley_012/src/generate_valley_assets.py`), with zero external 3D deps.

---

## 2. Logic Chain

1. **84 Import Warnings → OBJ MTL `Ka` × 12 OBJs**: From §1.3 & §1.4, all `84` warnings in `import.log` originate from `7` `Ka` lines in `stage1_materials.mtl` parsed across `12` `.obj` files (`12 × 7 = 84`, `0` other warnings). All `19` `.glb` files in `valley_012/models/` import with `0` warnings. Replacing all `12` OBJs with uncompressed `.glb` (and removing `*.obj`/`*.mtl` from `v3_models/`) eliminates all `84` warnings permanently and retires `_parse_obj_mesh()`'s CCW→CW manual hack (`v3_model_gallery.gd:402`).
2. **Exported Binary `65 s` `exit 124` Timeout → Exact Root Cause**:
   - From §1.1 & §1.4, `godot.log` stopped immediately after `Initialize godot-rust (...)` with **no** `PASS`/`FAIL`/`SCRIPT ERROR`.
   - `atlas.gd:165` ONLY runs `package_probe.gd` and exits when `"--htm-qa-export"` is passed in `OS.get_cmdline_user_args()` (after `--`).
   - `atlas.gd:1060` sets `auto_accept_quit = false`.
   - Therefore, invoking an exported release binary (`script_export_mode=2`, binary-tokenized) **directly with `--script res://qa/...`** (as `README.md:17` describes: *"导出程序直跑脚本"*) does NOT trigger `atlas.gd`'s QA hook — it enters the main `preview.tscn` idle loop and hangs indefinitely until `timeout 65` kills it with `exit 124`.
   - Secondary risk even when `-- --htm-qa-export` IS passed: `package_probe.gd:15` sets a `90,000 ms` deadline (exceeding a `65 s` timeout!), runs a full 2,000-quarter science simulation + 4 UI books + vault check + `0.60 s` `drain_and_quit()` timer, and has **zero** `v2_causal` smoke assertions.
3. **Zero-Warning CI Enforcement**: `tools/river_ci_client.py:55` only fails on `FAIL |SCRIPT ERROR:|ERROR:|ObjectDB instances were leaked`, allowing all `84` `WARNING:` lines in `import.log` to pass silently. Adding a strict warning check on `--import` (and probe logs) closes the false-green gap.
4. **Offline Cargo Build Gap**: `offline-cargo.log` fails on `serde` because no vendored crates / `.cargo/config.toml` exist in the repo. (Handled in parallel by the Rust/CI blueprint; flagged here as dependency for rebuilding `libciv_gdext.so`.)
5. **Jade Altar Overlap**: `jade_altar_terrace.obj` already uses the Liangzhu title `"三层玉琮祭坛"`, so Phase 0 replacing `ziggurat_temple.obj` with `liangzhu_jade_altar.glb` MUST differentiate geometry, title, and relief icon so the 12-piece museum remains non-redundant.

---

## 3. Caveats

1. **Exact CLI invocation of `godot.log` not echoed inside the log**: `godot.log` contains only the single `godot-rust` init line; the exact command line is inferred from `zip/README.md:17` (*"导出程序直跑脚本"*) plus `atlas.gd:165,1060`. If `-- --htm-qa-export` itself ever hangs in headless release builds, Phase 0 must also verify `package_probe.gd`'s `90 s` loop (`model.version == 2000`) and ensure an explicit fast-path smoke flag finishes in `<= 15 s`.
2. **Godot binary unavailable in this VM**: No `godot` executable is on `PATH`, so cold-import zero-warning verification and exported-binary execution must run in CI (`river_ci_client.py` / `v3-release.yml`) or once a Godot 4.7.2 binary is provisioned.
3. **External PBR packs not in git**: `v2_pbr/` and `v2_lore/` are generated at release time by `tools/generate_v2_assets.py` (not committed in `734c0766`). Phase 0 `.glb` matte PBR values work standalone via glTF `pbrMetallicRoughness` factors even when `v2_pbr/` is absent.
4. **Read-only constraint**: No repo files modified, no `git checkout` run, no zip files extracted to disk.

---

## 4. Conclusion — Concrete Phase 0 Godot / 3D / Export / Smoke-Fix Blueprint

### 4.1 Convert 11 China-Compatible OBJs → Uncompressed `.glb` (Pure Python, Zero Deps)

Create `tools/convert_v3_models_to_glb.py` reusing the binary glTF 2.0 writer pattern from `valley_012/src/generate_valley_assets.py:221-330`, extended to preserve `TEXCOORD_0` (with **V flipped**: `v_gltf = 1.0 - v_obj` to match glTF top-left UV origin), `NORMAL` (normalized unit vectors), outward CCW winding (glTF native — retires `_parse_obj_mesh`'s manual CCW→CW flip), `POSITION` exact `min`/`max`, `baseColorFactor` converted sRGB→linear, **zero Draco/meshopt/KTX2 extensions**, **zero `Ka` lines**, and grounded origin (`min_y = 0.0`).

Target **11 converted `.glb` files** in `godot-pre/assets/packs/v3_models/`:
`copper_foundry.glb`, `irrigation_weir.glb`, `jade_altar_terrace.glb`, `neolithic_pit_hut.glb`, `palisade_tower.glb`, `pottery_kiln.glb`, `rammed_earth_wall.glb`, `reed_river_boat.glb`, `standing_stone_dial.glb`, `stilt_granary.glb`, `stone_quay_dock.glb`.

**Matte PBR Material Table** (glTF `pbrMetallicRoughness`, aligned with `v4_china_feudal_master_plan.md` §5):

| Material | sRGB Hex (Excavated Pigment) | Roughness | Metallic | Notes |
|---|---|---:|---:|---|
| `rammed_earth` | `#B89568` (loess ochre) | **0.92** | 0.00 | Matte tamped earth |
| `terracotta` | `#BD633D` (cinnabar clay) | **0.84** | 0.00 | Unglazed pottery |
| `stone` | `#9E998E` (weathered limestone) | **0.86** | 0.00 | Dressed stone |
| `timber` | `#7A5434` (seasoned wood) | **0.80** | 0.00 | Raw/hewn timber |
| `thatch` | `#AD9456` (aged reed/straw) | **0.96** | 0.00 | High-matte organic |
| `bronze` | `#9F8347` (patinated bronze) | **0.62** | 0.78 | Raised from `0.34`/`0.36` (within `0.55–0.80` aged-bronze band) |
| `jade_water` / `jade_cong` | `#4E8577` (muted nephrite jade) | **0.74** | 0.04 | Raised from `0.28` plastic sheen to matte carved stone/jade |

*(Also update `tools/generate_v2_assets.py:65` `weathered_bronze` roughness `0.36 -> 0.65`, `marsh_edge`/`coastal_delta`/`island_arc`/`river_bend` to `>= 0.72` for non-water surfaces or separate water spec, and update `v3_model_gallery.gd:19-27` fallback constants to match. Note: `s1_mus_ziggurat` at `generate_v2_assets.py:77` should be renamed to a Chinese Era 2 altar cue e.g. `s1_mus_liangzhu` during Phase 0/1 audio cleanup.)*

### 4.2 Procedural Geometry & Material Spec for `liangzhu_jade_altar.glb` (Replaces `ziggurat_temple.obj`)

- **Semantic Differentiation from existing `jade_altar_terrace`**: Keep `jade_altar_terrace.glb` as the circular stepped ritual terrace (`phase: 3`, `"三层圆丘礼台"` or existing title refined in Phase 2), and build **`liangzhu_jade_altar.glb`** (`id: "liangzhu_jade_altar"`, `phase: 5`, `"良渚玉琮祭坛"`, replacing `ziggurat_temple.obj`) as an **authentic Liangzhu Fanshan / Yaoshan rectangular earthen altar mound with square-outside/round-inside `玉琮` (jade cong) shrine centerpiece** — clearly distinct silhouette (no Mesopotamian stepped mud-brick ziggurat ramp).
- **Geometry Spec** (grounded `min_y = 0.00`, outward CCW winding, clean planar/cylindrical `TEXCOORD_0` UVs, LOD0 target `~520–680` triangles so total 12-model pack stays compact `~4,500–4,700` triangles, LOD1-ready modular sub-meshes/primitives by material):
  1. **Outer Rammed-Earth Altar Base (`rammed_earth`, `y = 0.00–0.55`)**: Battered rectangular plinth (`7.2 × 7.2` bottom → `6.6 × 6.6` top) evoking Yaoshan's three-color soil altar boundary.
  2. **Inner Red-Earth Ritual Square (`terracotta`, `y = 0.55–0.85`)**: Centered low platform (`4.8 × 4.8`), inset stone drainage curb (`stone`, 4 perimeter beams).
  3. **Four Cardinal Stone Flagstone Approaches (`stone`, `y = 0.00–0.55`)**: Shallow 3-step ceremonial flagstones on ±X/±Z (width `1.2 m`), distinct from tall ziggurat ramps.
  4. **Four Corner Timber Ritual Totem/Banner Posts (`timber`, `y = 0.55–2.35`)**: Low square posts with mortise caps (avoiding anachronistic roofs or Mesopotamian pilasters).
  5. **Central Stepped Jade Cong Monument (`jade_cong`, `y = 0.85–3.65`)**: Authentic **3-register Liangzhu `玉琮`** — hollow circular inner bore (`r = 0.42`, 16 segs) inside squared outer prism (`1.38 × 1.38`) with 4 recessed horizontal neck bands and beveled corner mask ridges, topped by a thin bronze ritual brazier ring (`bronze`, `y = 3.65–3.88`).
  6. **Perimeter Offering Table & Ritual Bi Disks (`stone` + `jade_cong`)**: Low stone offering slab on `+Z` edge (`1.8 × 0.35 × 0.7`) with 2 flat leaning jade `玉璧` disks (16-seg thin annuli).
- **Companion Asset & Manifest Updates**:
  - Update `tools/bake_map_reliefs.py` to support reading `.glb` (or run from Python mesh builder directly) and bake `godot-pre/assets/packs/map_reliefs/liangzhu_jade_altar.png` (`192×192 RGBA`), deleting `ziggurat_temple.png`.
  - Update `models_manifest.json`: `"schema": "htm-v3-models-2"`, `"format": "glb"`, replace entry `ziggurat_temple` → `liangzhu_jade_altar`, switch all 12 `"file"` values to `*.glb`, recompute exact `vertices`/`triangles`.
  - Update `godot-pre/view/v3_model_gallery.gd`: load `.glb` natively via `ResourceLoader.load(path)` / `PackedScene.instantiate()` (retiring `_parse_obj_mesh()`), keep fallback PBR roughness matte (`bronze: 0.62`, `jade_water`/`jade_cong: 0.74`).
  - Update `godot-pre/view/v2_continent_map.gd:64`: replace `"ziggurat_temple"` → `"liangzhu_jade_altar"`.
  - Update `godot-pre/qa/v3_stage1_probe.gd:66-77` & `v2_desk_probe.gd:30`: assert 12 `.glb` files exist, load as `PackedScene` with `MeshInstance3D` children, and assert `ziggurat_temple.obj` is absent.
  - Delete all `12` `.obj` files and `stage1_materials.mtl` from `godot-pre/assets/packs/v3_models/` once converted and verified.

### 4.3 Exact `export_presets.cfg` Diff Plan

Apply identically to BOTH `[preset.0]` (Linux Desktop, `L8-9`) and `[preset.1]` (Windows Desktop, `L24-25`):

```diff
-include_filter="assets/packs/river_15/*.json,assets/packs/river_15/*.txt,data/*.json,assets/packs/neolithic_v01/*.json,assets/packs/neolithic_v01/icons/*.json,assets/packs/neolithic_v01/fonts/Noto-CJK-NOTICE.txt,assets/packs/valley_012/*.json,assets/packs/panorama/credits.json,assets/packs/river_a04/CREDITS.md,assets/packs/custom_audio/*.json,assets/packs/custom_audio/*.md,assets/packs/custom_audio/*.ogg,assets/packs/v2_art/*,assets/packs/v2_lore/*.json,assets/packs/v2_pbr/**/*.png,assets/packs/v3_art/*,assets/packs/v3_data/*.json,assets/packs/v3_models/*"
-exclude_filter="qa/vault_probe.gd"
+include_filter="assets/packs/river_15/*.json,assets/packs/river_15/*.txt,data/*.json,assets/packs/neolithic_v01/*.json,assets/packs/neolithic_v01/icons/*.json,assets/packs/neolithic_v01/fonts/Noto-CJK-NOTICE.txt,assets/packs/valley_012/*.json,assets/packs/panorama/credits.json,assets/packs/river_a04/CREDITS.md,assets/packs/custom_audio/*.json,assets/packs/custom_audio/*.md,assets/packs/custom_audio/*.ogg,assets/packs/map_reliefs/*.png,assets/packs/v2_art/*,assets/packs/v2_lore/*.json,assets/packs/v2_pbr/**/*.png,assets/packs/v3_art/*,assets/packs/v3_data/*.json,assets/packs/v3_models/*.glb,assets/packs/v3_models/*.json"
+exclude_filter="qa/vault_probe.gd,assets/packs/v3_models/*.obj,assets/packs/v3_models/*.mtl"
```

*(Keep `v2_lore/*.json` and `v2_pbr/**/*.png` in `include_filter` so CI `--extra-assets` injection continues working cleanly; add `map_reliefs/*.png` explicitly; switch `v3_models/*` to `*.glb,*.json` and exclude legacy `*.obj,*.mtl`.)*

### 4.4 Root-Cause Fix Plan for Exported Smoke Test `exit 124` (`<= 15 s` exit 0) & `WelcomeV2Millennia`

1. **Add Fast Smoke Entrypoint Flag** (`godot-pre/view/atlas.gd:165`):
   - Support `--htm-smoke-fast` alongside `--htm-qa-export` (keep `--htm-qa-export` for the full 2,000-quarter science proof in `v3-release.yml`!).
   - In `--htm-smoke-fast`: immediately hide `landing`, instantiate a lightweight smoke routine verifying:
     1. `ClassDB.class_exists("HtmWorld")` and `v2_causal_open("600001")` returns `ok == true` (`64` nodes, `0` conservation errors).
     2. **`WelcomeV2Millennia` node exists** (`find_child("WelcomeV2Millennia", true, false) != null`) and is preserved untouched!
     3. All `12` `map_reliefs/*.png` textures (incl. `liangzhu_jade_altar.png`) load cleanly (`ResourceLoader.exists` + non-null `Texture2D`).
     4. All `12` `v3_models/*.glb` scenes exist and load as `PackedScene` (zero `ziggurat_temple.obj`).
     5. Step `4` quarters, verify `pop_err == 0 && grain_err_g == 0` and unattributed `FoodBook` gap `== 0`, emit single JSON line `{"pass":true,"mode":"smoke-fast",...}` and call `get_tree().quit(0)` (skipping `drain_and_quit`'s `0.60 s` sleep only if audio dummy driver/muted, or cap sleep to `0.1 s`, finishing in **`~1–3 s`**, well under `15 s`).
2. **Guard Against Unrecognized `--script` Hanging Exported Binaries**:
   - In release exports (`not OS.has_feature("editor")`), if `OS.get_cmdline_args()` contains `"--script"` AND `"--htm-qa-export"` / `"--htm-smoke-fast"` is missing, print an explicit error message to stderr telling callers to use `-- --htm-smoke-fast` or `-- --htm-qa-export` (instead of launching `preview.tscn` silently and hanging to `exit 124`), and call `get_tree().quit(2)`.
3. **Fail-Closed CI Timeout & Warning Gate (`tools/river_ci_client.py`)**:
   - Tighten `BAD` regex (`:55`) or add `IMPORT_BAD = re.compile(r"^(FAIL |SCRIPT ERROR:|ERROR:|WARNING:)|ObjectDB instances were leaked", re.M)` for `--import` (and assert `0` `WARNING:` lines in `import.log`, zero `OBJ: Ambient light`).
   - Run the exported smoke command with `timeout=15`:
     `[exe, "--headless", "--audio-driver", "Dummy", "--log-file", smoke_log, "--", "--htm-smoke-fast"]`
   - Keep `river_package.sh` and `river_ci_client.py` checking `returncode == 0`, `"pass":true`, and zero `WARNING:`/`ERROR:`/`SCRIPT ERROR:`/`ObjectDB instances were leaked`.
4. **Preserve `WelcomeV2Millennia` Node Contract**:
   - Do NOT rename `v2_btn.name = "WelcomeV2Millennia"` (`atlas.gd:1119`), verified by `godot-pre/qa/map_layout.gd:18` and the new `--htm-smoke-fast` check.
5. **Mirror `Site 101` Regression Test (Phase 0)**:
   - Port `verify.py` logic (`12` seeds `600001..600012` × `4` routes × `25` quarters) into a Rust integration test (`crates/civ-gameplay-proto/tests/site101_ledger.rs`) asserting: (a) R1 crosses R2 at Q11 on `12/12` seeds, (b) `0` unmet grain shortfall, (c) `0` unattributed `pre`/`post` `FoodBook` gaps in Q15/Q17/Q18 (replaces the old `112 × +992,000 g` gap with explicit `aid_in_g` double-entry!), (d) R2 == R3 grain parity, and (e) byte-identical dual-run digest determinism.

---

## 5. Verification Method

Independent read-only verification commands (run from `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`):

```bash
# 1. Confirm 19 frozen GLBs and 12 map_reliefs PNGs at 734c0766
git ls-tree -r --name-only 734c0766 godot-pre/assets/packs/valley_012/models | wc -l  # expects 19
git ls-tree -r --name-only 734c0766 godot-pre/assets/packs/map_reliefs | wc -l        # expects 12

# 2. Confirm 7 Ka lines and missing map_reliefs in export_presets.cfg
git show 734c0766:godot-pre/assets/packs/v3_models/stage1_materials.mtl | grep -c '^Ka ' # expects 7
git show 734c0766:godot-pre/export_presets.cfg | grep -c 'map_reliefs'                   # expects 0

# 3. Confirm WelcomeV2Millennia, atlas.gd QA hook, river_ci_client.py BAD regex
git show 734c0766:godot-pre/view/atlas.gd | nl -ba | sed -n '165,170p;1059,1061p;1118,1121p'
git show 734c0766:tools/river_ci_client.py | nl -ba | sed -n '55p'

# 4. Confirm import.log 84 warnings & godot.log single line (no extraction)
python3 -c 'import zipfile; z=zipfile.ZipFile("/home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip"); print("Ka:", z.read("import.log").decode().count("OBJ: Ambient light for material")); print("godot.log:", repr(z.read("godot.log").decode()))'

# 5. Confirm repo stayed untouched
git status --short  # expects only ?? .agents/
```

**Invalidation Conditions**: Requires update if `origin/feat/river-live` advances beyond `734c0766` or if the Phase 0 branch diverges on `ziggurat_temple` vs `jade_altar_terrace` naming.
