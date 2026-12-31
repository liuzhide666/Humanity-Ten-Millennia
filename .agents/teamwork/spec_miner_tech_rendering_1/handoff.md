# Spec Miner 2 Handoff Report (`spec_miner_tech_rendering_1`)
## Game Engine, 3D/Map Rendering, Shaders/MTL Governance, Audio, Performance & Simulation/AI Architecture for **Humanity: Ten Millennia (人类万年)** (6000 BCE – 1 CE)

- **Handoff Type**: Hard (Task Complete — Read-Only Planning Phase)
- **Author**: Spec Miner 2 (`spec_miner_tech_rendering_1`)
- **Date**: 2026-12-30
- **Companion Search Log**: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/spec_miner_tech_rendering_1/search_rounds.md` (10 rounds, 27 queries, all verified URLs)

---

## 1. Observation

Direct read-only inspection of `/home/antigravity/liuzhide666/Humanity-Ten-Millennia` (local `main` at `4d23d1b` + remote `origin/feat/river-live` at `734c0766` via read-only `gh api`) established the **exact, authoritative runtime stack** (correcting any assumption of a web/JS stack):

1. **Simulation Core & Build Stack** (`Cargo.toml`, `rust-toolchain.toml`, `README.md`):
   - **Rust `1.100.1`** (Edition 2024, `resolver = "3"`, `[profile.release] overflow-checks = true`).
   - Workspace crates: `civ-protocol`, `civ-math`, `civ-core` (frozen scientific quarterly engine `MODEL V2.5.1` / `RNG V1` via `blake2b_simd = "=1.0.4"` + PCG64, S0–S6 phases, `0.25 yr/quarter`, `rayon = "=1.11.0"`), `civ-gameplay-proto` (V2.0–V3.1 grand strategy layer with fixed-point basis points `0..=10000` and `i128` intermediates per `crates/civ-gameplay-proto/docs/ADR-PROTO-001-FIXED-POINT-CONTROL.md`), `civ-headless`, `civ-lab`, `civ-storage` (`rusqlite = "=0.37.0"` + `zstd = "=0.13.3"`), and `civ-gdext` (`godot = "=0.5.6"`, `api-4-7` GDExtension).
   - `crates/civ-gdext/src/lib.rs:38-97`: `HtmScience` spawns a dedicated OS thread (`htm-quarter-simulation`) with atomic progress/cancellation (`AtomicU64`, `AtomicBool`), currently serializing results back to Godot as a JSON `GString`.
   - `crates/civ-protocol/src/render.rs:6-94`: `RenderSnapshotV2` encodes `i64`/`i128` totals as decimal strings (`HTM-DECIMAL-I64-I128-V1`) outside scientific/save hashes.
   - `crates/civ-gameplay-proto/src/causal_world.rs:1-100`, `politics_vic3.rs:1-100`, `ai_planner.rs:1-120`, `ledger.rs:1-120`: Existing gameplay modules already implement 5 interest groups (`庶民/工匠/士林/军功/豪族`), 8 law slots × 3 tiers, 3-phase law enactment, 4/8/12-quarter grain forecasting with `1500 bps` switch hysteresis and `4`-quarter dwell time, LTTB chart downsampling with mandatory extrema/event pins, and exact integer conservation (`BTreeMap` iteration).
   - `origin/feat/river-live` (`crates/civ-gameplay-proto/src/river_works.rs`, `docs/governance/RIVER_AUDIT_TAKEOVER_AND_GRANARY.md`): Adds 7 seasonal public works competing for treasury/timber/corvée and formalizes Q306–Q350 granary crisis audit governance (strictly forbidding fake telemetry or silent fallback).

2. **Client Engine, Rendering, 3D Assets & Shaders** (`godot-pre/project.godot`, `godot-client/project.godot`):
   - **Godot `4.7.2`** (`config/features=PackedStringArray("4.7", "GL Compatibility")`), defaulting to `renderer/rendering_method="gl_compatibility"` with conditional `forward_plus` shadow toggle (`godot-pre/view/landscape.gd:97`).
   - **Root Cause of the 84 MTL Warnings Verified**: `godot-pre/assets/packs/v3_models/` contains **12 `.obj` files**, each referencing `godot-pre/assets/packs/v3_models/stage1_materials.mtl`, which defines **7 materials** (`rammed_earth`, `terracotta`, `stone`, `timber`, `thatch`, `bronze`, `jade_water`), every one containing a Phong `Ka` (ambient) line (`stage1_materials.mtl:3,9,15,21,27,33,39`). Godot's `editor/import/resource_importer_obj.cpp` (`_parse_material_library()`) emits `WARNING: OBJ: Ambient light for material '<name>' is ignored in PBR` for each `Ka` entry per OBJ import: **$12 \times 7 = 84$ exact warnings**.
   - **Newer 3D Asset & LOD Pattern**: `godot-pre/assets/packs/valley_012/models/` already uses **19 `.glb` files** batched via `MultiMeshInstance3D` in `godot-pre/view/valley_lod_props.gd` with 3-tier zoom hysteresis (`MACRO >= 72`, `REGIONAL 38..72`, `MICRO < 38`, `HYSTERESIS_BAND = 2.5`).
   - **Existing Stylized Shaders**: `godot-pre/assets/packs/river_15/alluvium.gdshader` implements a strong non-neon mineral-wash aesthetic (`valley_ink`, `dFdx/dFdy` soil grit relief, `fwidth` contour pen lines, aridity/salinity masks); `godot-pre/assets/packs/neolithic_v01/water.gdshader` implements unshaded procedural braided river shallows; `godot-pre/view/bank_breeze.gdshader` implements vertex wind sway.
   - **Current Map Limitation**: `godot-pre/view/landscape.gd` renders only a single procedural river valley (`FastNoiseLite` + sinusoidal channel), and `godot-pre/view/council_map.gd` draws a 6-node 2D schematic graph.

3. **Audio & QA Instrumentation**:
   - `godot-pre/view/audio_director.gd`: Manages 5 Godot `AudioServer` buses (`Master`, `Music`, `Ambience`, `UI`, `Alerts`), attaches `AudioEffectLowPassFilter` to `Ambience`, and tracks 4 stem keys (`ambient`, `economy`, `tension`, `war`) via separate `AudioStreamPlayer` nodes.
   - `godot-pre/assets/packs/valley_012/audio_manifest.json`: Tracks SHA-256, integrated LUFS (`-14.8` to `-24.4 LUFS`), true peak (`-3.2` to `-7.7 dBFS`), and `loop_seam_delta` (`0.037`–`0.197`).
   - `godot-pre/qa/river_perf.gd`: Benchmarks deterministic camera sweeps capturing `Time.get_ticks_usec()`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, and `OS.get_static_memory_usage()`.

---

## 2. Features Discovered & Authoritative Engineering Specifications

### Features Discovered

| # | Category | Feature | Description | Inputs | Outputs | Error Behavior | Discovered Via |
|---|---|---|---|---|---|---|---|
| 1 | Map & Spatial (T1) | 16-bit RG8 Province/County ID Map + Dual 1D State LUT | Encode up to 65,535 Chinese counties/reaches in a lossless `RG8` texture (`ID = R + G*256`, Nearest, No Mipmaps); update all 8+ map modes via 16 KB `4096×1` RGBA8 LUTs with 0.18s GPU crossfade & alpha-channel sphere grouping | Rust `ProvinceRenderRow[]` (`id`, `primary_rgb`, `secondary_rgb`, `sphere_id`, `highlight`) | `< 0.3 ms` LUT upload; zero 4K/8K repaints; instant map-mode switch & crisp picking | Any mipmap/linear filter corrupts IDs -> CI enforces `Mipmaps=false`, `Lossless`, `Filter=Nearest` | Round T1 (Shanhe Atlas Godot 4.8 Devlog; Intel Imperator: Rome) |
| 2 | Map & Spatial (T1) | JFA Unsigned Distance Field Gradient Borders + Coastal Mask | Pre-pass masks open ocean coastlines (`wildcard`) while keeping inland river borders; 5-pass Jump Flooding (`R8G8 -> R8` UDF) renders crisp zoom-invariant political/vassal/frontline borders | `RG8` Province ID map + Ownership LUT + Water wildcard mask | Smooth gradient political borders + diagonal occupation stripes + thin dark ink spline | Stutter if run every frame at 8K -> trigger JFA only on border-change dirty rect / quarter boundary at half-res (`2048×1024`) | Round T1 (Intel Imperator: Rome Technical Article) |
| 3 | Map & Spatial (T1) | Offline China GIS Pipeline (HydroSHEDS + SRTM/MERIT-Hydro + TopoJSON) | Pre-bake historical China DEM, Yellow/Yangtze/Huai/Wei/Han/Pearl/Liao Strahler river orders, watershed polygons, and HAND flood-risk rasters into deterministic binary map packs (`R16` height, `RG8` ID, `RGBA8` hydro/biome) | SRTM/MERIT-Hydro DEM + HydroSHEDS basins + historical boundary TopoJSON (6000 BCE–1 CE) | Watertight adjacency graph for Rust + GPU height/relief/hydro textures | Non-manifold/sliver polygons break adjacency -> offline TopoJSON validator asserts Euler connectivity & zero orphan pixels | Round T1 (HydroSHEDS / MERIT-Hydro / QGIS hydrology specs) |
| 4 | Map & Spatial (T1/T10) | Custom 7-Ring GPU Clipmap + Seamless Wharf Diorama Zoom | In-house snapped geometric clipmap (no external C++ Terrain3D binary dependency) smoothly transitions from continental China (`4096×4096` macro relief) down to local 3D river wharf (`valley_lod_props.gd` upgraded) | Camera altitude `h`, world `(x,z)`, `R16` heightmap, regional biome preset | Continuous zoom from all-China strategic map to local granary/ferry wharf without scene reload stalls | Normal seams across clipmap rings -> morph vertex `y` & blend normals in outer 15% of each ring | Rounds T1 & T10 (Terrain3D docs; Godot RenderingServer clipmap) |
| 5 | 3D Pipeline & MTL (T2/T9) | Zero-Warning OBJ/MTL Retirement -> glTF 2.0 (`.glb`) + Native `meshoptimizer` LOD | Eliminate all 84 `Ka` MTL warnings (`12 OBJ × 7 Ka`); migrate all 12 `v3_models/*.obj` and all new era buildings to `.glb` with Godot's built-in `meshoptimizer` auto-LOD and `VisibilityRange` HLOD | Source `.blend`/`.glb` (Y-up meters, ORM-packed shared atlases, no Draco/Meshopt glTF ext) | Zero import warnings, automatic LOD0–LOD3 per mesh, unified `MultiMeshInstance3D` batching | Godot 4 does NOT natively decode Draco/Meshopt glTF extensions -> export uncompressed `.glb`, rely on Godot's native `meshoptimizer` import + `.pck` compression | Rounds T2 & T9 (Godot `#28203/#81555/#96774`, Godot Mesh LOD docs, Compress-GLB) |
| 6 | 3D Pipeline & Textures (T2/T9) | Strict VRAM Compression & Texture Size Governance | Enforce `<= 4096×4096` PoT max on GL Compatibility; `VRAM Compressed` (S3TC/BPTC/ETC2) or `Basis Universal` (4:1–6:1 VRAM savings) for 3D textures; `Channel Pack = RG` (RGTC) for normal maps; `Lossless` for ID/LUT/UI | Raw PNG/EXR source textures + automated `.import` linter | `<= 512 MB` total VRAM ceiling; 4–6× lower memory bandwidth on integrated GPUs | Basis Universal fails on HDR/float textures (auto-falls back); VRAM compression ruins ID maps -> enforced per asset class in CI | Rounds T2 & T9 (Godot 4.7 Importing Images & 3D Limitations docs) |
| 7 | Shaders & VFX (T3) | De-AI-ified Shan-Shui Mineral-Pigment & Lacquer Shader Suite | Extend `alluvium.gdshader` into biome-aware `shanshui_terrain.gdshader` (Loess, North Plain, Jiangnan, Bashu, Steppe, Lingnan) using historical mineral palettes (ochre, malachite, azurite, cinnabar, raw lacquer, bronze patina), `fwidth` ink contours, matte roughness (`0.45–0.95`), zero neon/bloom | Terrain vertex pos/normal, 6-biome splat/LUT, season/aridity/salinity uniforms, camera altitude | Cohesive classical Chinese cartographic + architectural aesthetic across `gl_compatibility` and `forward_plus` | Over-saturated emissive/bloom creates "AI slop" -> hard shader lint forbidding `EMISSION > 0.35` outside torches/kilns/beacons | Round T3 (Repo `alluvium.gdshader`, GDShader 4.x reference) |
| 8 | Shaders & VFX (T3) | Renderer-Agnostic Bathymetry + Flow-Map River Shader (`china_hydro_water.gdshader`) | Replace depth-buffer-dependent water tricks with a CPU/GPU-shared `flow_bathymetry_map` (`RG=flow`, `B=depth`, `A=floodplain`) driving seasonal Yellow River silt turbidity, Yangtze jade depth, winter ice, flood stage inundation, and instanced ferry wakes | Shared `RGBA8` bathymetry/flow texture + `silt_load`, `flood_stage`, `ice_cover`, `flow_time` | Identical rendering & gameplay draft/flood physics on both `gl_compatibility` and `forward_plus` | `hint_depth_texture` fails/stalls on Compatibility -> strictly avoided; bathymetry texture guarantees 100% parity | Round T3 (Vav Labs bathymetry; Godot 4.7 Compatibility depth caveats) |
| 9 | Shaders & VFX (T3) | Silk/Hemp Scroll Fog of War Shader (`silk_fog_of_war.gdshader`) | 2-channel cell mask (`R=currently observed`, `G=historically charted`) renders smooth inked ragged borders transitioning unexplored map into aged hemp-paper / silk scroll (`帛书`) | Tiny per-county/cell `RG8` visibility image updated from Rust scouting/beacon state | Zero-leak fog of war tested on Godot 4.7 Compatibility; explored terrain stays legible in sepia ink | Pre-blurring mask leaks adjacent units -> shader computes smooth rounded edge inside unexplored margin | Round T3 (Godot 4.7 Compatibility 2D/3D FoW shader; Cartography Godot 4) |
| 10 | Performance & Threading (T4) | Compatibility Shader Pre-Warm Rig + Spatially Chunked MultiMesh + Binary GDExtension Bridge | Pre-warm all shaders via 1–3 frame centered-frustum occluded rig on loading screen (since Godot 4.7 Ubershaders skip Compatibility); partition continental `MultiMeshInstance3D` into 16–32 basin chunks for frustum culling; push binary `PackedByteArray`/`PackedFloat32Array` deltas from Rust worker threads to main thread | Rust `rayon` background sim -> atomic double-buffer swap -> main-thread `RenderingServer` bulk upload | Eliminates mid-game OpenGL compile stutters; cuts draw calls `< 180` (Macro) / `< 260` (Wharf); `< 2 ms` bridge upload | Calling `RenderingServer` from `rayon` threads deadlocks/crashes -> strict single-writer main-thread upload contract | Round T4 (Godot 4.7 Pipeline Compilations docs; `#12119`; `godot-rust-crowd-manager`) |
| 11 | Adaptive Audio (T5/T10) | Dual-Deck `AudioStreamSynchronized` + Audio-Device-Clock Bar Quantizer (Bayin 八音 Evolution) | Replace ad-hoc stem players in `audio_director.gd` with dual `AudioStreamSynchronized` decks (4–6 sample-locked stems per era: Neolithic clay/bone -> Shang/Zhou bronze/stone -> Warring States silk/bamboo -> Qin/Han Yuefu) + device-clock bar/beat scheduler avoiding `AudioStreamInteractive` 4.7.2 transition bugs | Era ID (`6000 BCE..1 CE`), tension/war/famine scalar (`0..1`), camera altitude, localized 3D event triggers | Sample-locked vertical stem morphing, click-free bar-quantized equal-power era crossfades, `< 0.04s` drift over 10 min | `AudioStreamInteractive` has open Godot 4.7.2 pop/loop bugs (`#94538/#99384/#110216`); delta-accumulated clocks drift -> solved via `AudioStreamSynchronized` + device clock | Rounds T5 & T10 (`divisi` 4.7.2 source audit; Wikipedia Music of China) |
| 12 | Adaptive Audio (T5) | Altitude-Coupled Spatial Soundscape & Tactile Craft UI Foley | Couple camera altitude to `Ambience` bus `AudioEffectLowPassFilter` + mono `AudioStreamPlayer3D` emitters (river current, wharf oars, kiln fire, market murmur, siege drums); master bus limiter (`-1 dBTP`); bamboo-slip/wood-tally/ceramic/bronze-chime UI foley | Camera zoom span, active biome/wharf nodes, UI action category, bus prefs (`valley_mixer.cfg`) | Non-fatiguing `-16 LUFS` music / `-20 LUFS` ambience mix; crisp tactile feedback without generic clicks | Stereo files fail 3D spatialization -> CI audio manifest enforces `channels == 1` for all `spatial_3d` assets and `true_peak <= -1.0 dBFS` | Round T5 (Godot Audio Bus docs; repo `audio_manifest.json`) |
| 13 | Deterministic Sim & Ledger (T6) | 7-Phase Double-Buffered Tick + Double-Entry Conservation Ledger (`0g` Error) | Strict read-snapshot (`T`) -> write-buffer (`T+1`) execution across fixed phases (`S0 Hydro -> S1 Prod -> S2 Logistics/Market -> S3 Consumption/Relief -> S4 Spoilage -> S5 Demo -> S6 Politics/War`); every transfer emits a typed `LedgerEntry` with explicit `phase_id` | Frozen `WorldState(T)`, canonical `BTreeMap` command queue, `PCG64`/`BLAKE2b` domain RNG | Exact zero-sum conservation (`grain_err_g == 0`, `pop_err == 0`, `coin_err == 0`); permanently fixes `+992,000g` relief-grain phase-attribution bug | Any unattributed stock delta or negative balance triggers immediate `Err(ConservationViolation)` in debug/CI and safe rollback | Round T6 (Polar Signals/S2 DST; repo `ADR-PROTO-001` & `ledger.rs`) |
| 14 | Persistence (T6) | Dual-Versioned Atomic `SAVE V2` (SQLite WAL + Zstd + Rollback Verification) | Separate `PRAGMA user_version` (DB schema) from `sim_snapshot_version` (Zstd payload); single `BEGIN IMMEDIATE` transaction commits state, BLAKE2b hash, PCG64 `(state, stream)`, pending orders, and phase ledger; forward-only checksummed migrations | `StrategyWorldV2` + `CoreState` + `pending_orders` + `schema_migrations` | Bit-exact resume equivalence (`hash(run(0..N)) == hash(resume(save(0..K), K..N))`); crash-safe atomic writes | Partial write/corrupt tail rejected by BLAKE2b checksum + SQLite rollback journal; unknown version triggers explicit migration or refusal (never silent corruption) | Round T6 (SQLite/Zstd Rust save architectures; repo `civ-storage`) |
| 15 | AI, Logistics & Inference (T7) | Exact Integer Min-Cost Max-Flow Logistics & Dual Wooden Tally (`双联木契`) Competition | Model river wharves, ferries, canals, granaries, and mountain passes as a capacitated flow graph solved via Successive Shortest Path (Johnson potentials, `i64` integer capacities/costs); shadow prices feed local MAPI market spreads; dual tallies audit dispatched vs received cargo | Regional surpluses/deficits, ferry/road capacities, seasonal flood/ice penalties, priority weights (relief vs military vs trade) | Optimal bottleneck allocation in `< 1 ms` for 1,000+ nodes; exact smuggling/loss discrepancy residuals for class-inference engine | Negative cost cycles impossible by construction (all transit costs `>= 1`); infeasible demand gracefully leaves explicit unmet-demand deficit in ledger | Round T7 (CP-Algorithms SSP; Jeff Erickson MCF; LearnGraphTheory) |
| 16 | AI, Logistics & Inference (T7) | Deterministic Factor-Graph Bayesian Class Inference (`阶级博弈与推理`) | Discrete hidden-intent belief distribution (`Loyal`, `TaxEvading`, `Hoarding`, `FactionalPlotting`, `Seditious`) per county/clan/faction updated via integer log-likelihood ratios (bps) + 3-iteration damped belief propagation from real ledger/tally/tax anomalies | Observable telemetry only (`tax_leakage`, `tally_mismatch`, `granary_shortfall`, `unofficial_levy`, `scout_reports`) | Inspectable posterior suspicion scores (`0..10000 bps`) + provenance evidence chains (`线索链`) for player investigation & purges | Never peeks hidden state or future RNG (`M1-S05`); insufficient evidence yields explicit `UNKNOWN / LOW_CONFIDENCE` instead of hallucinated accusation | Round T7 (GRAIL Factor Graph; Factorised Active Inference arXiv 2411.07362) |
| 17 | AI, Logistics & Inference (T7/T10) | Transparent Utility/GOAP Diplomacy + Dynamic Fiscal-Agrarian Equilibrium | Extend `ai_planner.rs` (`4/8/12Q` forecast, `1500 bps` hysteresis, `4Q` dwell) with Victoria 3-style `RelativePreference` & `SwayAcceptance` coalition scoring (`合纵连横`), plus endogenous tax-evasion elasticity, coin-debasement inflation, and Ever-Normal Granary (`常平仓`) stabilization | `FrozenWorldView`, bilateral relations, infamy/balance-of-power threat, regional prices, stratum loyalty | Auditable AI diplomacy/war/reform decisions; emergent historical dynastic cycles without rubber-band cheating | Runaway inflation/deflation clamped by physical grain-subsistence anchor and explicit bankruptcy/debasement crisis events | Rounds T7 & T10 (Victoria 3 Diplomacy; ABM tax evasion arXiv 1809.08146; DSGE Nash) |
| 18 | Adversarial QA (T8/T9) | 5-Gate CI Acceptance Matrix (Proptest DST + 6,000-Year Soak + Zero-Warning Import + Xvfb SSIM) | Automated pipeline combining Rust `proptest` (persisted `proptest-regressions/`), 24,000-quarter (6000 BCE–1 CE) headless soak, clean-cache `godot --headless --import` warning gate, and pinned-container Xvfb/Mesa rendered SSIM visual & draw-call regression | PR commit + deterministic seed suite + pinned Linux render baselines | Quantitative pass/fail across conservation, determinism, save/resume, perf, and visual fidelity | Godot `--headless` exits `0` on script errors -> custom SceneTree runner counts every error and calls `quit(1)`; baselines never auto-overwritten on push | Rounds T8 & T9 (`godot-gdscript-headless-testing`, `gdUnit4-action`, Proptest, TestingBot CI VRT) |

### Edge Cases

| # | Feature | Input | Observed / Verified Behavior & Required Guard |
|---|---|---|---|
| 1 | 16-bit RG8 Province ID Map | Hardware linear filtering or auto-generated mipmaps on `map_province_id.png` | Blended border texels decode to phantom province IDs (e.g., midpoint of ID 10 and ID 200 -> ID 105), causing speckled stray-colored pixels along every border. **Guard**: Force `filter_nearest`, `mipmaps=false`, `Lossless` in `.import` + CI validator. |
| 2 | OBJ/MTL Import (`v3_models`) | Cold `.godot/` cache import of 12 `.obj` files sharing `stage1_materials.mtl` with `Ka` lines | Emits **84** `_parse_material_library: Ambient light ... is ignored in PBR` warnings + cold-cache texture race (`godot#81555`). **Guard**: Convert all 12 models to `.glb` and ban `.obj`/`.mtl` in CI. |
| 3 | glTF 2.0 Compression in Godot 4 | Importing `.glb` compressed with `KHR_draco_mesh_compression` or `EXT_meshopt_compression` | Native Godot 4 importer fails to load without external plugin (`godot#47822`, `compress-glb.com`). **Guard**: Export standard uncompressed `.glb` from Blender and let Godot's built-in `meshoptimizer` generate LODs on import. |
| 4 | Shader Precompilation on `gl_compatibility` | Enabling Godot 4.4–4.7 Ubershader pipeline precompilation while `renderer/rendering_method="gl_compatibility"` | Zero effect on OpenGL/ANGLE (`docs.godotengine.org/en/4.7/.../pipeline_compilations.html`); first appearance of flood/fire/war shader causes 50–250 ms frame hitch. **Guard**: Run 1–3 frame centered-frustum occluded pre-warm rig at loading screen. |
| 5 | Water Depth on `gl_compatibility` | Sampling `hint_depth_texture` to reconstruct river depth & shoreline foam | Fails or triggers full-scene depth copy stall on Compatibility backends (`r/godot` Aug 2026). **Guard**: Use CPU/GPU-shared `flow_bathymetry_map` texture (identical bounds, linear LOD0). |
| 6 | MultiMesh Frustum Culling | Single continental `MultiMeshInstance3D` holding 50,000 trees/buildings across all China | Engine culls only the aggregate AABB; zooming into one county still transforms all 50,000 instances. **Guard**: Partition into 16–32 regional basin `MultiMeshInstance3D` chunks + `VisibilityRange` HLOD. |
| 7 | `AudioStreamInteractive` in Godot 4.7.2 | Modifying clips or running seamless looping transitions while playing | Known engine bugs (`godot#94538`, `#99384`, `#110216`) cause audio pops or broken loops; accumulating `_process(delta)` drifts from hardware clock. **Guard**: Use dual `AudioStreamSynchronized` decks + audio-device-clock bar quantizer. |
| 8 | Cross-Season Relief Grain Phase Attribution (`+992,000g`) | Emergency relief grain dispatched in quarter $T$ vs credited before/after consumption in $T$ or $T+1$, or interrupted by save/resume | In-place mutation causes relief grain to appear double-counted or misattributed across phase boundaries, breaking conservation audit. **Guard**: Double-buffered 7-phase pipeline where every transfer is an immutable `LedgerEntry(phase_id)` persisted in `SAVE V2` pending-transit queue. |
| 9 | Fixed-Point Tail Deadlock / Negative Floor Bias | Convergence `C -> C*` when `|diff| * alpha_bps < 10000` or `diff < 0` | Standard integer division stalls at `9999` or biases negative steps by `-1`. **Guard**: Keep `ADR-PROTO-001` exact `i128` symmetric step `sign(diff) * min(|diff|, max(1, floor(|diff| * alpha_bps / 10000)))` with `overflow-checks = true`. |
| 10 | Godot Headless CI False Green | `godot --headless --script qa/test.gd` encountering `SCRIPT ERROR` or `assert(false)` | Godot exits with code `0` (or hangs on debug `assert`) despite test failure! **Guard**: Never use bare `assert()`; wrap assertions in explicit failure counter calling `quit(1)` + step timeout + stderr grep for `SCRIPT ERROR|WARNING:`. |
| 11 | Cross-OS Visual Regression Noise | Comparing Windows/macOS baseline screenshots against Ubuntu GitHub Actions runner | Font hinting & GPU rasterization differ by thousands of pixels (`TestingBot` Nov 2026). **Guard**: Pin a single Linux container (`Xvfb` + Mesa `llvmpipe`) for both baseline generation and CI checks, using `SSIM >= 0.992` + masked dynamic regions. |
| 12 | `godot-rust` + `rayon` Thread Safety | Invoking `RenderingServer` methods inside `rayon::par_iter()` | Command queue contention, severe slowdown, or thread deadlock (`godot-rust` FAQ). **Guard**: Pure Rust `rayon` computation only; pack flat `Vec<f32>` transform/LUT buffers and upload on main thread via single bulk call. |

---

## 3. Logic Chain

1. **Stack Reality Constrains Every Architectural Choice** (Obs. 1 & 2): Because Humanity: Ten Millennia runs on **Godot 4.7.2 (`gl_compatibility` default + optional `forward_plus`) + Rust 1.100.1 (`civ-gdext` via `godot 0.5.6`) + SQLite/Zstd (`civ-storage`)**, web-stack patterns (Three.js, WebAudio, WebWorkers, Draco/Meshopt glTF loaders) do NOT apply directly. Instead, every subsystem must exploit native Rust `rayon` threading, Godot 4.7 `MultiMeshInstance3D`, `AudioStreamSynchronized`, `RG8` ID-map + 1D LUT shaders, and `gl_compatibility`-safe rendering paths.
2. **84 MTL Warnings & Asset Modernization Follow Directly from Engine C++ Source** (Obs. 2, Feature #5, Edge Case #2 & #3): `12 .obj × 7 Ka materials = 84` warnings in `resource_importer_obj.cpp`. Converting the 12 `v3_models/*.obj` to standard uncompressed `.glb` (matching existing `valley_012/models/*.glb`) simultaneously achieves 0 warnings, fixes cold-cache texture import races (`#81555`), unlocks Godot's automatic `meshoptimizer` LOD generation, and enables ORM-packed `VRAM Compressed`/`Basis Universal` atlases.
3. **Scaling from 1 River Valley to Continental China (6000 BCE – 1 CE) Requires Indirection, Not Mesh Duplication** (Obs. 2, Features #1–#4): Attempting to render 500–1,200 Chinese counties/commanderies as individual Godot mesh nodes would shatter the 260-draw-call budget. Combining an offline **HydroSHEDS/MERIT-Hydro -> `RG8` Province ID map + Dual `4096×1` 1D LUT + JFA Border UDF + 7-ring GPU Clipmap** keeps the entire China strategic map under **180 draw calls** and **< 0.3 ms** mode switches, while smoothly zooming into upgraded local 3D river-wharf dioramas (`valley_lod_props.gd`) for tactile ground-level governance.
4. **De-AI-ified Visuals & Audio Require Material/Historical Discipline Baked into Shaders and Stems** (Obs. 2 & 3, Features #7–#9, #11–#12): Building on the repo's existing `alluvium.gdshader` (`valley_ink`, `fwidth` contours) and `audio_manifest.json` (`LUFS` QA), locking palettes to historical Chinese pigments, replacing depth-texture hacks with shared bathymetry/flow textures, and structuring adaptive audio as `AudioStreamSynchronized` Bayin (`八音`) era stems clocked to hardware audio time produces unmistakably handcrafted, era-evolving audiovisual craft with zero neon/AI slop and zero Godot 4.7.2 transition bugs.
5. **P0 Ledger Integrity, Ferry Competition & Class Inference Unify Under Double-Buffered Integer Graph Math** (Obs. 1, Features #13–#17): The V3.2 River Compact requirements (fixing `+992,000g` phase attribution, save/resume parity, dual wooden tallies, ferry capacity competition, and class struggle deduction) are all solved cleanly inside `crates/civ-gameplay-proto` without touching frozen `crates/civ-core`: a **7-phase double-buffered ledger** guarantees `0g` error; **integer Min-Cost Max-Flow** resolves ferry/granary/supply bottlenecks in `< 1 ms` and outputs shadow prices + discrepancy residuals; and a **deterministic integer Factor Graph** turns those real ledger/tally anomalies into inspectable Bayesian class-intent clues!
6. **Zero-Regression Velocity Across 2,000+ Upgrade Entries Demands an Automated 5-Gate Adversarial Harness** (Obs. 1 & 3, Feature #18, Edge Cases #10 & #11): With `2,000+` planned content/mechanic/visual/algorithm entries spanning 6,000 years (24,000 quarters), manual playtesting alone cannot prevent silent drift or visual regressions. Enforcing Rust `proptest` DST, 24,000-quarter headless soak, clean-import zero-warning CI, and pinned-Linux Xvfb/Mesa SSIM checks locks every architectural invariant into automated merge gates.

---

## 4. Caveats

1. **V3.2 Zip Archive Not Directly Mounted in Repo**: The prompt references `HTM_V3.2_River_Compact_Evidence.zip` (being examined by `explorer_v32_evidence_1`); this miner worked strictly from the mounted repo (`main` + read-only `gh api` inspection of `origin/feat/river-live`) and `ORIGINAL_REQUEST.md`. Exact field names inside the V3.2 zip (e.g., specific struct fields for dual wooden tallies or exact test fixture IDs for the `+992,000g` case) should be reconciled with `explorer_v32_evidence_1`'s report during orchestrator synthesis.
2. **Godot 4.7.2 Runtime Binary Not Executed**: Per strict read-only specification-mining discipline, no builds, exports, or Godot runs were executed; all performance budgets (`60 FPS`, `<= 180/260 draw calls`, `<= 512 MB VRAM`, `< 0.3 ms` LUT update, `< 1 ms` MCF) are engineering targets grounded in verified 2025–2026 benchmarks and must be calibrated against the project's actual target hardware via `godot-pre/qa/river_perf.gd` once implementation starts.
3. **Dual Renderer Maintenance Cost**: Maintaining visual parity across `gl_compatibility` (default for maximum hardware reach) and `forward_plus` (optional high-spec tier with shadows/HDR) requires strict avoidance of `Forward+`-only shader paths (`hint_depth_texture`, compute shaders) in core gameplay visuals; any `Forward+` enhancements (directional shadows, volumetric mist) must remain strictly cosmetic upgrades.
4. **Frozen Core Boundary (`ADR-001` / `MODEL V2.5.1`)**: All new mechanics (China macro map, MCF logistics, Bayesian class inference, Bayin audio cues, 6000 BCE–1 CE feudal progression) MUST remain isolated in `crates/civ-gameplay-proto` (or a new `crates/civ-feudal-sim` crate) and `godot-pre`, never mutating frozen `crates/civ-core` scientific benchmarks or `RNG V1` streams.

---

## 5. Conclusion — Concrete Engineering Architecture & Budgets

### A. System Architecture Blueprint (Zero-Stall Dual-Core)

```
┌──────────────────────────────────────────────────────────────────────────────┐
│  GODOT 4.7.2 CLIENT (`godot-pre`, GL Compatibility Default + Forward+ Opt)   │
│  ┌──────────────────────┐  ┌──────────────────────┐  ┌────────────────────┐ │
│  │ Multi-Scale China Map│  │ De-AI Shader & 3D    │  │ Adaptive Bayin     │ │
│  │ • 4K/8K RG8 ID Map   │  │ • 100% .glb + LOD    │  │   Audio Director   │ │
│  │ • Dual 4096×1 LUT    │  │ • Basin-Chunked      │  │ • Dual Sync Decks  │ │
│  │ • JFA Border UDF     │  │   MultiMeshInstance3D│  │ • Device-Clock Bar │ │
│  │ • 7-Ring GPU Clipmap │  │ • ShanShui/Hydro/FoW │  │   Quantizer        │ │
│  │ • Local Wharf Zoom   │  │ • Compat Pre-Warm Rig│  │ • Altitude LPF+3D  │ │
│  └──────────▲───────────┘  └──────────▲───────────┘  └─────────▲──────────┘ │
│             └─────────────────────────┴────────────────────────┘            │
│                      Main-Thread Bulk Upload (< 2.0 ms/frame)               │
│                 PackedByteArray LUTs + PackedFloat32Array Transforms        │
├────────────────────────────────────▲────────────────────────────────────────┤
│  GDExtension Bridge (`crates/civ-gdext`, `godot = 0.5.6`, `api-4-7`)        │
│  Atomic Double-Buffer Snapshot + Dedicated Rust Worker Thread + Rayon Pool  │
├────────────────────────────────────▼────────────────────────────────────────┤
│  RUST 1.100.1 SIMULATION CORE (`overflow-checks = true`, `BTreeMap` only)   │
│  ┌──────────────────────┐  ┌──────────────────────┐  ┌────────────────────┐ │
│  │ Frozen Scientific    │  │ Feudal Strategy Core │  │ SAVE V2 Storage    │ │
│  │ (`crates/civ-core`)  │  │ (`civ-gameplay-proto`)│ │ (`civ-storage`)    │ │
│  │ • MODEL V2.5.1 S0-S6 │  │ • 7-Phase Double-Buf │  │ • SQLite WAL       │ │
│  │ • RNG V1 (PCG64)     │  │ • 0g-Err Double-Entry│  │ • Zstd Payloads    │ │
│  │ • Untouched/Isolated │  │ • Integer MCF Ferry  │  │ • Dual Versioning  │ │
│  │                      │  │ • Factor-Graph Class │  │ • BLAKE2b Rollback │ │
│  │                      │  │ • Utility/GOAP AI    │  │ • Pending Queue    │ │
│  └──────────────────────┘  └──────────────────────┘  └────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────────┘
```

### B. Hard Quantitative Performance & Resource Budgets

| Metric | Macro China Map (Compat) | Local 3D River Wharf (Compat) | Headless Sim (Rust Release) | Enforcement Gate |
|---|---|---|---|---|
| **Frame Time (P95 / P99)** | `<= 16.6 ms` (60 FPS) / `<= 22 ms` | `<= 16.6 ms` (60 FPS) / `<= 25 ms` | N/A | `qa/river_perf.gd` |
| **Draw Calls / Frame** | `<= 180` | `<= 260` (incl. shadows if Forward+) | N/A | `RENDER_TOTAL_DRAW_CALLS_IN_FRAME` |
| **Triangles / Frame** | `<= 350,000` | `<= 450,000` | N/A | `RENDER_TOTAL_PRIMITIVES_IN_FRAME` |
| **GPU VRAM Ceiling** | `<= 512 MB` (4K ID + VRAM Comp) | `<= 512 MB` (ORM Atlases + LOD) | N/A | Asset `.import` linter + GPU monitor |
| **Map Mode LUT Switch** | `< 0.3 ms` CPU + `0.18s` GPU fade | N/A | N/A | `4096×1` RGBA8 `ImageTexture::update` |
| **GDExt Bridge Upload** | `< 2.0 ms` main thread | `< 2.0 ms` main thread | N/A | Binary `PackedByteArray` / `MultiMesh` |
| **Quarter Sim Tick (500+ counties)** | Async background thread | Async background thread | `<= 15 ms` P50 / `<= 25 ms` P99 | `civ-headless --bench` |
| **MCF Logistics Solve (1,000 nodes)** | Async background thread | Async background thread | `<= 1.0 ms` / quarter | Rust benchmark in `civ-gameplay-proto` |
| **Import Warnings / Errors** | **0** (84 MTL warnings -> 0) | **0** | **0** (`clippy -D warnings`) | Clean-cache `godot --headless --import` |
| **Audio Loudness & Sync** | `-16 LUFS` Music / `-20` Amb | `<= -1.0 dBTP` Master Limiter | `< 0.05s` clock drift / 10 min | `audio_manifest.json` + `qa/audio_probe.gd` |
| **Conservation Error** | N/A | N/A | **Exact `0g` grain / `0` pop / `0` coin** | `proptest` + 24,000Q soak |

### C. Phased Technical Implementation Roadmap (Strictly Planning — Ready for Orchestrator Synthesis)
1. **P0 — Engineering Foundation & Trust Restoration**:
   - Eliminate 84 MTL warnings (strip `Ka` immediately -> convert all 12 `v3_models/*.obj` to `.glb` + ban `.obj`/`.mtl` in CI).
   - Land 7-phase double-buffered conservation ledger (`crates/civ-gameplay-proto/src/ledger.rs`) resolving `+992,000g` phase attribution + `SAVE V2` atomic SQLite/Zstd resume equivalence (`crates/civ-storage`).
   - Land integer Min-Cost Max-Flow ferry/wharf capacity & dual wooden tally (`双联木契`) engine (`logistics_mcf.rs`).
2. **P1 — Multi-Scale China Map & De-AI Visual Overhaul**:
   - Build offline China HydroSHEDS/MERIT-Hydro -> TopoJSON -> `RG8` Province ID + `R16` DEM + `RGBA8` Bathymetry/Flow asset pipeline (`tools/build_china_map.py`).
   - Implement 7-ring GPU Clipmap + Dual 1D LUT + JFA Border UDF + `shanshui_terrain.gdshader` + `china_hydro_water.gdshader` + `silk_fog_of_war.gdshader` + Compatibility Shader Pre-Warm Rig + Basin-Chunked `MultiMeshInstance3D` zoom into local 3D wharves.
3. **P2 — Deep Simulation AI, Class Inference & Bayin Soundscape**:
   - Implement integer Factor-Graph Bayesian Class Inference (`class_inference.rs`) wired to real tax/tally/granary discrepancies + Utility/GOAP Coalition Diplomacy (`合纵连横`) + Fiscal-Agrarian Equilibrium (`常平仓`/inflation/evasion).
   - Upgrade `audio_director.gd` to Dual `AudioStreamSynchronized` Bayin decks + device-clock bar quantizer + altitude-coupled mono 3D soundscapes + craft UI foley.
4. **P3 — 5-Gate Adversarial Verification & 6,000-Year Balance**:
   - Wire Rust `proptest` DST, 24,000-quarter (6000 BCE–1 CE) headless soak, zero-warning Godot import check, and pinned-Linux Xvfb/Mesa SSIM visual & frame-budget regression into GitHub Actions CI.

---

## 6. Verification Method

Any reviewer or downstream implementer can independently verify every observation and future implementation gate using these exact read-only / test commands:

1. **Verify Current Repo Stack & Exact 84 MTL Warning Root Cause**:
   ```bash
   # Count OBJ files in v3_models (12) and Ka entries in stage1_materials.mtl (7) -> 12 * 7 = 84
   ls godot-pre/assets/packs/v3_models/*.obj | wc -l
   grep -c '^Ka ' godot-pre/assets/packs/v3_models/stage1_materials.mtl
   cat Cargo.toml godot-pre/project.godot crates/civ-gdext/Cargo.toml
   ```
2. **Verify Current Rust Workspace Tests & Headless Determinism**:
   ```bash
   cargo test --locked --workspace
   cargo test --locked --release --workspace
   ```
3. **Verify Post-Implementation Zero-Warning Godot Import & Headless Probes** (once implementation phase executes):
   ```bash
   # Clean import check asserting zero MTL/asset warnings and zero script errors
   rm -rf godot-pre/.godot && godot --headless --path godot-pre --import 2>&1 | tee import.log
   ! grep -E 'WARNING:|ERROR:|SCRIPT ERROR' import.log
   ```
4. **Verify Post-Implementation Performance & Visual Regression Gates**:
   ```bash
   # Pinned Linux Xvfb + Mesa software/GPU render perf & SSIM verification
   xvfb-run -a -s "-screen 0 1366x768x24" godot --path godot-pre --script res://qa/river_perf.gd -- 0
   ```
5. **Invalidation Conditions**:
   - If the project upgrades Godot beyond `4.7.2` (e.g., to `4.8+` with native `AudioStreamInteractive` bugfixes or OpenGL shader precompilation) or drops `gl_compatibility` in favor of Vulkan `Forward+`-only desktop builds, re-evaluate Features #4, #8, #10, and #11.
   - If `explorer_v32_evidence_1` uncovers additional fields in `HTM_V3.2_River_Compact_Evidence.zip` not present on `origin/feat/river-live`, reconcile the exact schema in `logistics_mcf.rs` and `ledger.rs` before implementation.
