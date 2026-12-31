# Explorer Handoff — `explorer_p1_render_map_1` (Phase 1 / M1 Rendering, Map, UI & Hardening)

- **Branch / HEAD**: `feat/v4-china-feudal` @ `264c66e8` (clean working tree; only untracked `.agents/` and `PROJECT.md`)
- **Scope**: Read-only exploration of `godot-pre/` and `tools/` for **Phase 1 (M1 — 216节点底座与去AI壳, 296 items / 424 cum)** under `gl_compatibility` (Godot `4.7.2.stable.official.ed1daf0bf`).
- **Frozen redlines**: Do **NOT** modify `godot-pre/assets/packs/valley_012/` (19 GLBs + `audio_manifest.json`), `WelcomeV2Millennia` node name (`atlas.gd:1264`), `crates/civ-core/`, or `SAVE V2`.

---

## 1. Live Inventory of `godot-pre/` and `tools/`

### Top-level `godot-pre/`
- `project.godot` (26 L): `config/features=PackedStringArray("4.7", "GL Compatibility")`, `viewport_width=1440, viewport_height=900, min=960x640`, `stretch/mode="canvas_items"`, `aspect="expand"`, `renderer/rendering_method="gl_compatibility"`, `rendering_method.mobile="gl_compatibility"`, `default_clear_color=Color(0.1176, 0.1059, 0.0941, 1)`.
- `preview.tscn` (13 L): Root `Control` (`ValleyAtlas`) attached to `res://view/atlas.gd`.
- `science.gdextension` (9 L): Entry `gdext_rust_init`, `compatibility_minimum = "4.7"`, `linux.x86_64 = "res://bin/libciv_gdext.so"`, `windows.x86_64 = "res://bin/civ_gdext.dll"`. **Note**: `godot-pre/bin/` is absent in the clean checkout; CI copies binaries from Cargo build output (`tools/river_ci_client.py:191-194`).
- `default_bus_layout.tres` (33 L): Buses `Master (0 dB)`, `Music (-6 dB)`, `Ambience (-9 dB)`, `UI (-4 dB)`, `Alerts (-3 dB)`.
- `export_presets.cfg` (35 L): Presets `Linux Desktop` (`preset.0`) and `Windows Desktop` (`preset.1`), `export_filter="all_resources"`, `script_export_mode=2`, `embed_pck=false`.
- `data/map_static.json` (valley 6-site layout, `MAP-STATIC-DATA-V1`).

### Asset Packs (`godot-pre/assets/packs/` — 11 tracked dirs, ~15.9 MB total)
| Pack | Size | Contents & Status |
|---|---:|---|
| `valley_012/` | 3.5 MB | **FROZEN**: 19 `.glb` models, `audio/`, `audio_manifest.json`, `audio_src/`, `credits_and_licenses.json`, `manifest.json`, `src/` |
| `v2_art/` | 3.4 MB | `continent_relief.png` + 5 `era_splash_*.jpg` |
| `panorama/` | 2.8 MB | 4 ground/wood/linen JPGs + `credits.json` |
| `river_15/` | 2.7 MB | `alluvium.gdshader` (84 L), 4 JPGs, 4 Kenney `.ogg` SFX, `tabler.json` |
| `v3_art/` | 1.9 MB | `s1_pottery_kiln.jpg`, `s1_river_barter.jpg` |
| `river_a04/` | 1.8 MB | `audio/`, `compose_river.py`, `CREDITS.md` |
| `neolithic_v01/` | 768 KB | `water.gdshader` (47 L), `fonts/` (`HTMValleySans.otf` 215 KB, `HTMValleySerif.otf` 307 KB, `Noto-CJK-NOTICE.txt`), `icons/`, `manifest*.json`, `terrain.json` |
| `v3_data/` | 568 KB | `mechanics_540_zh.json` (legacy Phase 0/V3.1 540 actions) |
| `v3_models/` | 548 KB | 12 uncompressed `.glb` (`14,058` verts / `4,686` tris / `519,096` B, incl. `liangzhu_jade_altar.glb`) + `models_manifest.json` (`htm-v3-models-2`) |
| `map_reliefs/` | 224 KB | 12 PNGs (incl. `liangzhu_jade_altar.png`) |
| `custom_audio/` | 12 KB | Empty placeholder / optional override target (`v2_pbr/` and `v2_lore/` are **not** tracked in repo) |

### Key `godot-pre/view/` Scripts & Shaders (54 files, `14,303` lines total)
- **Active split UI shells to consolidate**:
  - `atlas.gd` (`1,303` L): Root host, legacy 6-site valley view (`MapView`), welcome screen (`WelcomeV2Millennia` @ `:1264`), `--htm-smoke-fast` (`:189-313`), `--htm-qa-export` (`:183-187`), bare `--script` exit `2` guard (`:131-139`), dark obsidian/slate panels (`dock`, `sheet`, `recent_panel`, `options`, `rail`).
  - `v2_millennia_desk.gd` (`980` L): Legacy 10-tab dark cockpit (`V2MillenniaDesk` — `ContinentMap`, `Stage1Codex`, `ModelGallery`, Focus, Politics, Market, Diplomacy, Military, Civ, Chronicle + Outliner); hides `legacy` and opens `hud = map_orders.gd` (`:102-104`).
  - `map_orders.gd` (`862` L): Floating map-first HUD (`MapOrders`) hosting `chart = v2_continent_map.gd`, `top`, `foot`, `rail` (`G0..G5`), `watch`, `sheet` drawer (`371 px` wide).
- **Map & 3D rendering**:
  - `v2_continent_map.gd` (`519` L): 2D `Control` canvas map (`_draw()`) with 10 lenses, pan/zoom, `bake_cells()` (`:492-518`) `O(N^2)` Voronoi polygon clipping.
  - `v3_model_gallery.gd` (`441` L): Interactive GLES3 `SubViewport` gallery loading 12 `.glb`s (`models_manifest.json`), `MAT_COLORS`/`MAT_ROUGHNESS`/`MAT_METALLIC` (`:9-35`), fallback to `res://assets/packs/v2_pbr/<biome>/` (`:339-348`).
  - `v2_epoch_visuals.gd` (`41` L): `G1-G5` families, `ZOOM_SPANS`, `golden_angle_offset`, `visible_tree_count`, `apply_motion_gate`.
  - `map_view.gd` (`515` L), `landscape.gd` (`619` L), `valley_lod_props.gd` (`237` L), `irrigation_study_scene.gd` (`117` L): Existing 3D valley & miniature irrigation diorama (`MultiMeshInstance3D`, zero shadows).
- **Theme, Time & Audio**:
  - `appearance.gd` (`111` L): Dark theme palette tokens + bundled `HTMValleySerif.otf` / `HTMValleySans.otf` + `FontVariation` with `opentype_features = {"tnum": 1}` (`:38-42`) for tabular numerals + `DPITexture` SVG icons.
  - `v3_theme.gd` (`122` L): Dark museum theme (`BG_OBSIDIAN #12191a`, `BG_SLATE #1b2625`, `GOLD_BRIGHT #ebc685`, `TEXT_PARCHMENT #f5edda`).
  - `v2_ui_layout.gd` (`27` L): `1280x720..2560x1440`, `MAX_CRISIS_BADGES = 3`, `check_controls_inside_viewport`.
  - `time_scale_control.gd` (`48` L): `START_YEAR := -6000`, `MAX_QUARTER := 40000`, 4 granularities (`QUARTER`, `YEAR`, `FIVE_YEARS`, `DECADE`).
  - `audio_director.gd` (`465` L): Uses `AudioStreamPlayer` (no `AudioStreamInteractive`), crossfade + custom `.ogg/.mp3/.wav` loader.
- **Shaders (4 total, all `gl_compatibility`-safe)**:
  - `view/irrigation_study_water.gdshader` (`13` L)
  - `view/bank_breeze.gdshader` (`16` L)
  - `assets/packs/neolithic_v01/water.gdshader` (`47` L)
  - `assets/packs/river_15/alluvium.gdshader` (`84` L)

### Key `godot-pre/qa/` Probes (65 scripts; 20 wired into `tools/river_ci_client.py:31-54`)
- Critical contracts to preserve or migrate deliberately:
  - `qa/package_probe.gd` (`128` L) — `--htm-qa-export` (frozen science 2,000q check).
  - `qa/map_layout.gd` (`61` L) — asserts `WelcomeV2Millennia` click opens `hud`, checks `1366x768..3840x2160` rects, 64 node picks, 10 lenses, 540 previews.
  - `qa/map_orders.gd` (`72` L) — asserts `MapOrders`, `Rail/G0..G5`, `to_legacy()`, `desk.open_map()`, `SetTariff` multiword wire.
  - `qa/v2_desk_probe.gd` (`51` L) — asserts `desk.tabs.get_tab_count() == 10`, `stage1_catalog.actions.size() == 540`, `model_gallery.models.size() == 12`, `preview_fork`, `IrrigateAndFortifyGranary`, 40q cruise.
  - `qa/v3_stage1_probe.gd` (`130` L) — asserts `v2_stage1_catalog`, `S1-001` cooldown, 12 GLBs / no `ziggurat`, loads `v3_theme.gd`/`v3_actions_codex.gd`/`v3_model_gallery.gd`.
  - `qa/capture_display.gd` (`49` L) — refuses `headless` / empty adapter, rejects near-uniform frames (`colors < 8`), refuses overwrite (`FileAccess.file_exists`).

### Relevant `tools/` Scripts
- `river_ci_client.py` (`301` L): Imports clean `git archive HEAD` snapshot, runs 20 probes + dual `epoch_paths.gd`, exports Linux/Windows, runs bare `--script` exit `2` guard, `--htm-smoke-fast` (`<= 15s`), and `--htm-qa-export`.
- `convert_v3_models_to_glb.py` (`934` L): Pure-Python uncompressed GLB generator + validator (`MATTE_MATERIALS` @ `:31-40`, `MODEL_SPECS` @ `:43`, `validate_existing_manifest` @ `:790-830`).
- `bake_map_reliefs.py`, `generate_v2_assets.py` (`468` L — FFT noise/PBR + sine-wave audio generator to retire for Phase 1 assets), `generate_v3_models.py` (deprecated stub), `check_module_graph.py`, `loopback_x11.c`.

---

## 2. Phase 1 Rendering & Map Architecture Integration Plan (`gl_compatibility`)

### Measured VRAM & GLES3 Constraints (Godot `4.7.2`)
- **Hard limits in `gl_compatibility` (GLES3)**:
  - No `usampler2D` / integer texture samplers in shaders for portable GLES3 (`RG8` normalized `UNORM` sampled with `vec2` and decoded as `floor(c.r * 255.0 + 0.5)` + `floor(c.g * 255.0 + 0.5) * 256.0`).
  - Keep all textures `<= 4096 px` wide (`4096×2048` max).
  - Beware `mediump` float precision in GLES3 fragment shaders: use `highp` explicitly for UV arithmetic, ID decoding (`0..1023`), JFA offsets, and Clipmap world coordinates (`floor`/`fract` snapping).
  - Budget: **VRAM `<= 320 MB` target (hard `448 MB`)**, **Draw Calls `<= 160` macro / `<= 240` wharf**, **P95 frame time `<= 16.6 ms`**, **bridge upload `< 1.5 ms`**.
- **Measured uncompressed GPU memory for new core map textures**:
  - `4096×2048 RG8` province ID map (no mipmaps, `filter_nearest`): **`16.0 MiB`**.
  - `2048×1024 RGBA8` `flow_bathymetry_map` (linear flow XY, bathymetry/depth Z, silt/river mask W): **`8.0 MiB`**.
  - Half-res `2048×1024 R8G8` JFA ping-pong (2 targets, no mipmaps, `filter_nearest`): **`8.0 MiB`**.
  - Dual `1024×1 RGBA8` (or `256×1`) state lookup tables (visual province→owner/lens color + node→state): `< 16 KiB`.
  - 6–8 shared `2K` Basis Universal ORM/albedo/RGTC normal atlases + height/DEM texture + wharf diorama meshes: comfortably within **`220–252 MB`** total VRAM (`<= 320 MB` target).

### Exact Integration Points
1. **`4096×2048 RG8` Visual Province Map + Dual 1D LUT (replacing `v2_continent_map.gd:492` `bake_cells()`)**:
   - New offline compiler tool (e.g., `tools/compile_china_map.py`) emits watertight `512–1,024` visual provinces mapped onto the `216` simulation nodes into `godot-pre/assets/packs/china_map/` (`province_id_rg8.png` or `.bin` `Image.FORMAT_RG8`, `province_to_node.json`/binary LUT, `flow_bathymetry.png` `2048×1024`, `dem_height.png` `2048×1024`).
   - Disable mipmaps and set `repeat_disable, filter_nearest` on `province_id_rg8`.
   - New `godot-pre/view/china_map_view.gd` + `godot-pre/view/shaders/china_map_lut.gdshader`:
     - Encodes `province_id` (1..1024, 0=sea/outside) in `(R, G)`.
     - **LUT 1** (`1024×1 RG8` or `RGBA8`): `province_id → sim_node_id` (and micro-region tint/relief offset).
     - **LUT 2** (`256×1 RGBA8` × primary/secondary overlay): `sim_node_id → active lens color` across all 10 lenses (`政权疆域/地形地貌/中央控制/粮价/人口/外交/战线/忠诚/水利/奇观`), updated solely from the Rust `PackedByteArray` dirty-node payload (**`< 0.3 ms` lens switch**; zero per-frame polygon drawing, zero `O(N^2)` `bake_cells()`).
   - Picking replaces `_pick_node()` linear scan (`v2_continent_map.gd:165`) with direct CPU `Image.get_pixel()` lookup into the cached `RG8` ID buffer (or `PackedByteArray`) mapped via `province_to_node` — `O(1)` exact province picking.
   - Keep `v2_continent_map.gd` temporarily as a fallback adapter only if legacy `qa/` probes still instantiate it, or route `map_orders.gd` cleanly through a shared map interface until `M1` probes migrate.

2. **5-Pass Relative-Offset `R8G8` JFA Border Shader (`godot-pre/view/shaders/jfa_border.gdshader` + `china_jfa_compositor.gd`)**:
   - Store signed relative offset `(dx, dy) + 128` in `R8G8` (`FORMAT_RG8`, `filter_nearest`, no mipmaps) on a half-res (`2048×1024`) `SubViewport` ping-pong pair (coverage `±31 px` half-res / `±62 px` full-res; 5 jumps: `16, 8, 4, 2, 1`).
   - Seed pass compares neighbor `owner_id` (via LUT) and writes `(128, 128)` at border pixels, `(0, 0)` sentinel otherwise.
   - **Dirty-quarter recompute only**: trigger the 5-pass ping-pong only when an owner/border bit changes (`border_dirty` flag from Rust bridge or topology/Yellow River state switch), keeping `SubViewport.render_target_update_mode = UPDATE_ONCE` when idle.
   - Map shader samples the converged `R8G8` distance field for anti-aliased mineral-ink country/commandery borders without 8 px absolute-coordinate stair-stepping.
   - `flow_bathymetry_map` (`2048×1024`) drives water tint, bank depth, shoal sediment, and directional flow streaks in `china_map_lut.gdshader` (same `highp` UV space as DEM).

3. **7-Ring Terrain Clipmap (`godot-pre/view/china_clipmap.gd` + `godot-pre/view/shaders/china_clipmap.gdshader`)**:
   - Construct 7 concentric static mesh rings (inner grid + 6 hollow L-shaped/square rings with vertex-grid snapping to texel multiples to prevent swimming).
   - Sample `dem_height` in vertex shader (`highp` UV) with `GL_COMPATIBILITY`-safe `textureLod(..., 0.0)` and analytical/normal-map slope shading (no shadow cascades needed).
   - Single `MultiMesh` material or batched ring meshes (`<= 7` draw calls for entire terrain).

4. **Zero-Origin Local 3D River Wharf Diorama + Dual-Scale Ink-Mist Transition + Shader Warmup**:
   - New scene `godot-pre/view/wharf_diorama.gd` (modeled on `irrigation_study_scene.gd` zero-shadow `MultiMeshInstance3D` discipline, reusing `v3_models/*.glb` + future modular kits; never mutating `valley_012/`).
   - **Zero-origin re-centering**: anchor active wharf at `(0, 0, 0)` inside its own `SubViewport` (`own_world_3d = true`, `near = 0.2`, `far = 260.0`) to eliminate float32 Z-fighting. Store 6 anchor `Marker3D`s for backprojection QA (`<= 3 px` error against macro map coordinates).
   - **Dual-scale ink-mist transition**: full-screen `CanvasItem` shader (`godot-pre/view/shaders/ink_mist_transition.gdshader`) crossfading macro map ↔ wharf diorama with two-octave scrolling ink-wash veil (disabled/instant snap when `motion == false` for reduced-motion accessibility).
   - **1–3 frame loading shader warmup**: hidden/offscreen `SubViewport` or root warmup node (`godot-pre/view/shader_warmup.gd`) instantiating one tiny quad/triangle per core shader (`china_map_lut`, `jfa_border`, `china_clipmap`, `ink_mist_transition`, matte PBR material variant) during initial loading frames (`<= 3` frames), avoiding first-zoom hitches.

5. **Shared Matte PBR Materials & Mineral Pigment Palette (`godot-pre/view/mineral_materials.gd`)**:
   - **Already done in Phase 0**: `tools/convert_v3_models_to_glb.py:31-40` locks `rammed_earth=0.92`, `terracotta=0.84`, `stone=0.86`, `timber=0.80`, `thatch=0.96`, `jade_water/jade_cong=0.74`, `bronze=0.62` (metallic `0.78`); `v3_model_gallery.gd:20-29` matches those values; `tools/generate_v2_assets.py:65,340` already sets `weathered_bronze=0.65` (`rough_min=0.55`) and matte `rough_min=0.72`.
   - **Phase 1 work**:
     - Author 6–8 shared 2K ORM/albedo/normal atlases (`res://assets/packs/china_atlases/`, Basis Universal `.basis`/VRAM-compressed textures for GLES3; RGTC normal maps) replacing procedural FFT noise in `generate_v2_assets.py` (do **not** regenerate/overwrite `valley_012/`).
     - Enforce roughness bands: rammed earth/stone/pottery/wood `0.72–0.96`, lacquer `0.34–0.48`, weathered bronze `0.55–0.80`.
     - Canonical excavated pigment constants: 朱砂 (`#C24938`), 石青 (`#2E5E7A`), 石绿 (`#4E8577`), 赭石 (`#9C6644`), 松烟墨 (`#1E1A16`), 花青 (`#334C60`), 藤黄 (`#C99A3B`), 竹简 (`#EAE0C8`).
     - Enforce `emission_energy_multiplier <= 0.35` on non-light sources; **zero full-screen glow/bloom** (`Environment.glow_enabled = false`).

---

## 3. UI Consolidation Plan (3 Split Dark Panels → Single Persistent Map + Bamboo-Slip Drawer)

### Current Split Problem
1. `atlas.gd` (`1,303` L): Dark slate `#141c1d`/`#202b2a` valley HUD (`dock`, `detail_sheet`, `book`, `recent_panel`, `options`, `rail`).
2. `v2_millennia_desk.gd` (`980` L): Dark `V3Theme` (`#12191a`/`#1b2625`) 10-tab cockpit + right `outliner_lbl`.
3. `map_orders.gd` (`862` L): Dark `#132928f5` floating map overlay (`top`, `foot`, `rail`, `watch`, `sheet` `371 px`).

### Target Phase 1 Unified Shell (`godot-pre/view/bamboo_shell.gd` + updated `v3_theme.gd`)
- **Theme switch (`v3_theme.gd`)**:
  - Long-reading ledger/drawer surface: **竹简 `#EAE0C8`**, body ink: **松烟墨 `#1E1A16`**.
  - **Verified WCAG 2.1 contrast**: `#EAE0C8` vs `#1E1A16` = **`13.17:1`** (far exceeds AAA `7:1`).
  - Typography: Reuse bundled `HTMValleySerif.otf` + `HTMValleySans.otf` with `FontVariation` `opentype_features = {"tnum": 1}` (already proven in `appearance.gd:38-42`) for tabular numeral alignment on 石/斗/钱/人 columns.
  - Accent trim: cinnabar seal buttons (`#C24938`), antique bronze rules (`#66563C`), jade confirmed indicators (`#4E8577`).
- **Clickable Map Area Budget @ `1366×768` (measured)**:
  - Compact top strip (`44 px`), bottom strip (`36–40 px`), collapsible left icon rail (`64 px` wide × `340 px` tall, centered or anchored left), single right bamboo-slip drawer (`360 px` wide, closed by default), crisis badges capped at `3` (`V2UILayout.MAX_CRISIS_BADGES`).
  - **Default (drawer closed)**: `84.9%–87.5%` clickable map (target `>= 65%` — comfortably passed).
  - **Single drawer open (`360 px`)**: `61.4%–63.9%` clickable map (target `>= 52%` — comfortably passed).
- **Consolidation & Compatibility**:
  - Retire separate `atlas.gd` dark panels, `v2_millennia_desk.gd` 10-tab legacy screen (move codex/gallery/politics/market/diplo/military/civ/chronicle as drawer views inside the single bamboo-slip drawer), and duplicate `map_orders.gd` overlay chrome.
  - **Must preserve verbatim**:
    - `WelcomeV2Millennia` node name (`atlas.gd:1264`) — clicked by `qa/map_layout.gd:18` and checked by `--htm-smoke-fast` (`atlas.gd:198`).
    - `--htm-smoke-fast` (`<= 15 s`, exit `0`, `0` leaks, updated for 216 nodes when topology flips or gated behind schema version so CI stays green at every commit).
    - `--htm-qa-export` (`qa/package_probe.gd`) — untouched frozen `valley_012` / `H_snapshot` contract.
    - Bare `--script` exit `2` guard (`atlas.gd:131-139`).
  - Update `qa/map_orders.gd`, `qa/map_layout.gd`, `qa/v2_desk_probe.gd` atomically in the same commit/PR when retiring `legacy` tabs and `MapOrders` nodes.

---

## 4. Hardening Backlog Items #4–#7 (Exact Lines & Fixes)

| # | File & Exact Lines | Current Code Defect | Recommended Fix |
|---|---|---|---|
| **#4** | `tools/river_ci_client.py:55,58-59,281` | `ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")` misses OSC (`\x1b]...\x07`/ST), private-mode CSI (`\x1b\[[?>=!]*[0-9;]*...`), and bare `\r` progress overwrites. At line `281`, `if BAD.search(log):` skips `strip_ansi(log)` (unlike lines `111`, `215`, `267`). | Broaden `ANSI_RE` to cover CSI private params (`[\x30-\x3f]*[\x20-\x2f]*[\x40-\x7e]`), OSC (`\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)`), and normalize `\r` (`re.sub(r"\r+", "\n", ...)`). Change line `281` to `if BAD.search(strip_ansi(log)):`. |
| **#5** | `godot-pre/view/atlas.gd:277-278` | `if b.has("opening") and b.has("closing"):` passes when JSON value is `null`, causing `int(b.get("opening", 0))` to throw `SCRIPT ERROR: Nonexistent 'int' constructor`. | Guard with explicit type check: `if typeof(b.get("opening")) in [TYPE_INT, TYPE_FLOAT] and typeof(b.get("closing")) in [TYPE_INT, TYPE_FLOAT]:` (else append clean error string to `errors` and increment `residual_count`). |
| **#6** | `godot-pre/view/atlas.gd:130-139` | Calling `get_tree().quit(2)` synchronously inside `_ready()` exits mid-`_ready()` while class members (`drawer`, `audio`, `lab`, `v2_desk`, `metric_tip`) were just freed manually; if any Godot/SceneTree resources are still queued, ObjectDB can report leaks (`464` reported in Phase 0). | Test freeing `model`/sub-nodes or deferring exit (`func _exit_bare(): get_tree().quit(2)` via `call_deferred`) while ensuring `audio.shutdown()` runs and `_build()` is never entered; verify `0` leaked ObjectDB instances on bare `--script` exit `2`. |
| **#7** | `tools/convert_v3_models_to_glb.py:797-801` | `validate_existing_manifest()` checks `schema == "htm-v3-models-2"` and `format == "glb"` and `len(models) == len(MODEL_SPECS)`, but does **not** assert `manifest.get("compression") == "none"` or `manifest.get("count") == len(MODEL_SPECS)`. | Add explicit check: `if manifest.get("compression") != "none" or manifest.get("count") != len(MODEL_SPECS): raise SystemExit("Unexpected manifest compression/count")`. |

---

## 5. `export_presets.cfg` Additions & Headless Visual Capture / SSIM

### `export_presets.cfg` (`preset.0` & `preset.1` `include_filter`, lines 8 & 24)
Currently includes `river_15`, `data`, `neolithic_v01`, `valley_012`, `panorama`, `river_a04`, `custom_audio`, `map_reliefs/*.png`, `v2_art/*`, `v2_lore/*.json`, `v2_pbr/**/*.png`, `v3_art/*`, `v3_data/*.json`, `v3_models/*.glb`, `v3_models/*.json`.
Add these Phase 1 resource filters to **both** presets (and keep `.gdshader` covered by `all_resources`):
- `assets/packs/china_map/*.json,assets/packs/china_map/*.bin,assets/packs/china_map/*.png` (RG8 ID map, dual LUT metadata, `flow_bathymetry`, DEM, 216-node topology)
- `assets/packs/china_atlases/*.json,assets/packs/china_atlases/*.png,assets/packs/china_atlases/*.ktx2` (shared 2K ORM/albedo/normal atlases, if not solely imported `.ctex`)
- `assets/packs/bayin_audio/*.json,assets/packs/bayin_audio/*.md,assets/packs/bayin_audio/*.ogg,assets/packs/bayin_audio/*.wav` (《八音》 dual-deck audio & credits)
- `data/compiled/*.json,data/compiled/*.bin` (if `tomllib`-compiled catalog lands under `godot-pre/data/compiled/`)
- Exclude `qa/*.gd` dev-only capture drivers if unneeded in release (currently only `qa/vault_probe.gd` is excluded at lines `9, 25`).

### Clean Headless Visual Capture & SSIM Verification in This VM
- **Verified available**:
  - `Xvfb` (`2:21.1.12-1ubuntu1.9`) — **note**: display `:99` already has a lock/socket (`/tmp/.X11-unix/X99`); use a fresh display such as `:98` (verified working: `Xvfb :98 -screen 0 1366x768x24 +extension GLX -nolisten tcp -ac` launched cleanly!).
  - `libgl1-mesa-dri` **`25.2.8-0ubuntu0.24.04.5`** (`llvmpipe` software GLES3 under Xvfb).
  - `godot-4.7.2` editor & export templates cached at `/home/antigravity/.cache/godot-4.7.2/` (SHA-512 verified).
  - `python3` with `numpy 2.5.5`, `PIL 13.0.0`, `ffmpeg 6.1.1`, `xdotool`.
- **Clean capture & SSIM command pattern**:
  ```bash
  Xvfb :98 -screen 0 1366x768x24 +extension GLX -nolisten tcp -ac &
  XPID=$!
  DISPLAY=:98 LIBGL_ALWAYS_SOFTWARE=1 \
    godot --rendering-driver opengl3 --path godot-pre \
    --script res://qa/visual_capture_12cam.gd -- --out /path/to/isolated_dir
  kill $XPID; wait $XPID
  ```
  - Reuse `godot-pre/qa/capture_display.gd` (`configure()` checks non-headless adapter + isolated absolute output dir; `capture()` enforces `frame_post_draw`, exact resolution, `>= 8` sampled colors, and refuses overwrite).
  - Write a pure-Python (`numpy` + `PIL`) `tools/verify_ssim.py` computing masked window-based SSIM (7×7 or 11×11 Gaussian/box kernel) against frozen reference baselines, asserting **`SSIM >= 0.992`** with dynamic-region masks and never auto-overwriting baselines.
  - Note: in `map_view.gd:111-112`, `llvmpipe` automatically sets `scaling_3d_scale = 0.72`; disable or pin `scaling_3d_scale = 1.0` explicitly inside the fixed-container visual regression script for reproducible 1:1 captures.

---

## 6. Recommended Exclusive File Ownership for Phase 1 Workers

To allow parallel Phase 1 execution with zero merge conflicts:
1. **`worker_p1_map_compile`** (`tools/` + `godot-pre/assets/packs/china_map/`):
   - Own `tools/compile_china_map.py`, `godot-pre/assets/packs/china_map/*`, and hardening `#7` (`tools/convert_v3_models_to_glb.py:797-801`) + `#4` (`tools/river_ci_client.py:55,281`).
   - Do **not** edit `godot-pre/view/*.gd` or `crates/`.
2. **`worker_p1_render_shaders`** (`godot-pre/view/shaders/` + 3D/map renderers):
   - Own `godot-pre/view/shaders/*.gdshader`, `china_map_view.gd`, `china_jfa_compositor.gd`, `china_clipmap.gd`, `wharf_diorama.gd`, `shader_warmup.gd`, `mineral_materials.gd`, and `tools/generate_china_atlases.py` (if producing 2K ORM/Basis textures into `assets/packs/china_atlases/`).
   - Provide clean public signals/methods (`node_selected(id)`, `set_lens(idx)`, `apply_dirty_nodes(packed_bytes)`, `enter_wharf(site_id)`, `exit_wharf()`).
   - Do **not** edit `atlas.gd`, `v2_millennia_desk.gd`, `map_orders.gd`, or `valley_012/`.
3. **`worker_p1_ui_shell`** (`godot-pre/view/` UI consolidation + `export_presets.cfg` + `qa/`):
   - Own `bamboo_shell.gd`, `v3_theme.gd`, `atlas.gd` (including hardening `#5` @ `:277` and `#6` @ `:130-139`), `v2_millennia_desk.gd`, `map_orders.gd`, `export_presets.cfg` (adding `china_map`, `china_atlases`, `bayin_audio`, `data/compiled`), and probe updates (`qa/map_layout.gd`, `qa/map_orders.gd`, `qa/v2_desk_probe.gd`).
   - Coordinate audio calls strictly via `audio_director.gd` public API (owned by audio worker if split) and map calls strictly via `china_map_view.gd` contract above.
4. **`worker_p1_visual_qa`** (`tools/verify_ssim.py` + `godot-pre/qa/visual_capture_12cam.gd`):
   - Own SSIM script and Xvfb capture harness; read-only on production views/assets.
