# Codebase & Git Forensics Handoff — Humanity: Ten Millennia (人类万年)

> **Executive Summary**: `Humanity-Ten-Millennia` is a deterministic **Rust 1.100.1 (`edition 2024`) + Godot 4.7.2 (`GL Compatibility`, `godot-rust 0.5.6`)** native grand-strategy engine. `origin/feat/river-live` (`734c0766`, V3.1 dev.2「四时百工」) is a **9-commit linear descendant** of `main` (`4d23d1b`, tag `v3.0.0`) that shifts UX to a live map-first HUD with multi-season works (`river_works.rs`), real bilateral shipment settlement, and per-site `FoodBook` accounting — **but leaves 4 P0 engineering gaps unresolved** (zero save/load/resume for `StrategyWorldV2`, cross-season `FoodBook` break with unattributed `+992,000 g` AI famine relief, polity-level trade lacking river-port throughput contention, and 84 Godot OBJ/MTL import warnings) plus **5 structural scaling blockers** for expanding to 6000 BCE–1 CE historical China and 2,000+ upgrade items.

---

## 1. Observation

### 1.1 Git & Branch Topology
- **Working tree (`git status -sb`)**: Clean on `main...origin/main` at `4d23d1bd926f86b9a1e10244ee293bfe010a73e8a21f1723cb7775fcb420e080` (SHA-256 Git repository). Only untracked directory: `?? .agents/`. Stash list: empty.
- **Tags**: `v2.0.0` (`088a4b0`), `v2.5.0` (`49ab4ae`), `v3.0.0` (`4d23d1b`).
- **Local branches**: `main` (`4d23d1b`), `feat/v2-sprint1-foundation` (`d203c22`), `fix/v2-godot-probe-debounce` (`213bc4b`), `fix/v2-release-upload` (`bc0cdc8`), `fix/v3.0-theme-type` (`4bc4809`).
- **Remote `origin` (`git ls-remote origin`)**: 31 branch heads (including `refs/heads/feat/river-live` -> `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`). Note: `refs/remotes/origin/feat/river-live` is not in local `.git/refs/remotes/origin/`, but commit `734c0766` and its full history exist in the local object store (`git cat-file -t 734c0766` -> `commit`).
- **Ancestry (`git merge-base 4d23d1b 734c0766`)**: Exact merge-base is `4d23d1b` (`git log 734c0766..4d23d1b` is empty). `4d23d1b..734c0766` comprises **9 linear commits**:

| # | Hash | Commit Message | Files / Churn |
|---|---|---|---|
| 1 | `9e81f0c` | `test(map): capture five settlement, funding, relief, event and route counterexamples` | 1 file (+36) |
| 2 | `19c3b10` | `fix(council): validate actor, local costs, relief and events before writing; share decree eligibility` | 2 files (+269/-138) |
| 3 | `3f34810` | `feat(map): reserve bilateral stock, settle real shipments and expose batch eligibility` | 3 files (+310/-23) |
| 4 | `3d47bfa` | `fix(world): settle available stores for military operations and test shortfalls` | 2 files (+69/-2) |
| 5 | `2138cae` | `feat(atlas): put domain actions, relief artwork, reports and contextual orders on the map with headless probes` | 22 files (+921/-85) |
| 6 | `bc38ee9` | `fix(market): translate snapshot goods into command variants and exercise route and tariff buttons` | 3 files (+41) |
| 7 | `c82a9cd` | `feat(works): couple local research and construction to corvee, bilateral shipments and seasonal accounts` | 5 files (+604/-23) |
| 8 | `798a062` | `feat(production): link trained workshops, kiln inputs and measured storage losses` | 4 files (+123/-2) |
| 9 | `734c076` | `feat(map): run a live quarter clock while inspecting the world, add seasonal overlays, work orders and accounts` | 7 files (+501/-59) |

Net diff `4d23d1b..734c0766`: **30 files changed, +2,797 insertions, -255 deletions**.

---

### 1.2 Tech Stack, Build & Test Architecture
- **Rust Workspace (`Cargo.toml`, `rust-toolchain.toml`)**:
  - Toolchain pinned to **Rust `1.100.1`**, `edition = "2024"`, `resolver = "3"`, `[profile.release] overflow-checks = true`.
  - **8 workspace crates** (strictly enforced by `tools/check_module_graph.py`):
    - `civ-protocol` (no local deps; `serde =1.0.228`, `serde_json =1.0.149` with `arbitrary_precision`, `sha2 =0.10.9`)
    - `civ-math` (no local deps; frozen FMA-deterministic `exp` & `log1p`)
    - `civ-core` (`civ-protocol`, `civ-math`, `blake2b_simd =1.0.4`, `rayon =1.11.0`)
    - `civ-gameplay-proto` (`civ-core`, `civ-protocol`, `blake2b_simd`, `sha2`)
    - `civ-storage` (`civ-protocol`, `rusqlite =0.37.0` bundled+backup, `zstd =0.13.3`)
    - `civ-lab` (`civ-core`, `civ-protocol`, `rayon`)
    - `civ-headless` (`civ-core`, `civ-protocol`, `civ-storage`, `civ-lab`, `rayon`) — bins: `civ-headless`, `civ-vault`
    - `civ-gdext` (`cdylib`, `godot =0.5.6` with `features = ["api-4-7"]`, `civ-core`, `civ-gameplay-proto`, `civ-protocol`, `civ-storage`) — **forbidden from directly depending on `rusqlite`/`zstd`**.
  - `civ-protocol`, `civ-core`, `civ-gameplay-proto` are **forbidden** from depending on `godot`, `rusqlite`, or `zstd`.
  - Legacy N01 comparison prototypes (`cpp/`, `csharp/`, `rust/`, `rust-bridge/`, `godot/`, `godot-client/`) are excluded from the workspace (`exclude = ["rust", "rust-bridge"]`).
- **Godot Client (`godot-pre/project.godot`, `godot-pre/science.gdextension`)**:
  - **Godot 4.7.2** (`config/features=PackedStringArray("4.7", "GL Compatibility")`), `renderer/rendering_method="gl_compatibility"`, viewport `1440×900` (`canvas_items`, `expand`), main scene `res://preview.tscn` (`atlas.gd`).
  - On `main`: `config/version="3.0.0"`, `config/custom_user_dir_name="HTM River Council v2 A06"`.
  - On `734c0766`: `config/version="3.1.0-dev.2"`, `config/name="文明纪元：人类万年史 四时百工 · 开发版"`, `config/custom_user_dir_name="HTM Map First Dev 02"`.
  - Native extension (`godot-pre/science.gdextension`): `entry_symbol = "gdext_rust_init"`, `reloadable = false`, loads `res://bin/libciv_gdext.so` (Linux x64) / `res://bin/civ_gdext.dll` (Windows x64).
- **CI, Build & Test Gates (`.github/workflows/v3-release.yml`, `tools/river_ci_client.py`)**:
  - `python -B tools/check_module_graph.py`
  - `cargo fmt --all --check`
  - `cargo clippy --workspace --locked --release --all-targets -- -D warnings` (zero-waiver Clippy)
  - `cargo test --workspace --locked --release` (**188** Rust `#[test]` on `main` -> **205** Rust `#[test]` on `734c0766`, +17 tests in `tests/map_orders.rs` & `tests/river_live.rs`)
  - `cargo run --locked --release -p civ-gameplay-proto --bin civ-proto-sim`
  - Procedural release asset generation: `python -B tools/generate_v2_assets.py --out staging/extra-assets --preset release` (requires `ffmpeg`, `numpy`, `Pillow`)
  - Headless Godot QA probes (`godot-pre/qa/*.gd`, **61** scripts on `main` -> **65** scripts on `734c0766`, adding `live_map.gd`, `map_layout.gd`, `map_orders.gd`, `map_paths.gd`), orchestrated by `tools/river_ci_client.py` (which adds `live_map`, `map_orders`, `map_layout` assertions in `734c0766`).

---

### 1.3 Directory Structure & Code Layout (`main` vs `734c0766`)

| Area | `main` (`4d23d1b`) Files / LOC | `feat/river-live` (`734c0766`) Files / LOC | Delta |
|---|---|---|---|
| **Total tracked files** | 625 | 646 | +21 (+12 PNG, +4 QA `.gd`, +1 view `.gd`, +3 `.rs`, +1 `.py`) |
| **Rust (`.rs`)** | 103 files / 41,020 LOC | 106 files / 42,243 LOC | +3 files / +1,223 LOC |
| **GDScript (`.gd`)** | 113 files / 19,769 LOC | 118 files / 21,021 LOC | +5 files / +1,252 LOC |
| **Python tooling (`.py`)** | 33 files / 5,222 LOC | 34 files / 5,289 LOC | +1 file / +67 LOC |
| **3D OBJ / MTL** | 12 `.obj` (34,062 lines) + 1 `.mtl` (42 lines) | unchanged | 0 |
| **JSON data / fixtures** | 37 files / 28,798 lines | unchanged | 0 |
| **Shaders (`.gdshader`)** | 4 files / 156 lines | unchanged | 0 |

Key modules by size:
- `crates/civ-gameplay-proto`: `28,560` LOC (`47` files) -> `29,729` LOC (`50` files). Largest files: `v3_s1_group_a..d.rs` (`3,084 + 3,360 + 2,949 + 3,086 = 12,479` LOC), `causal_world.rs` (`2,166` -> `~2,570` LOC), `epoch_campaign.rs` (`1,061`), `events_epochs_civ.rs` (`943`), `v2_mechanics.rs` (`848`), `runtime.rs` (`797`), `focus_tree_hoi4.rs` (`786`), `ai_planner.rs` (`739`), `decision.rs` (`686`), `politics_vic3.rs` (`516`), `situation.rs` (`511`), `world_gen_v2.rs` (`436`), `ai_empires.rs` (`384`), `topology.rs` (`358`), `market_vic3.rs` (`352`), `diplomacy_war_secession.rs` (`351`), **`river_works.rs` (`0` -> `299` LOC in `734c0766`)**.
- `crates/civ-core`: `5,924` LOC (`23` files) — `world.rs` (`925`), `millennia.rs` (`832`), `ziggurat.rs` (`780`), `worker.rs` (`512`), `rng.rs` (`435`).
- `crates/civ-storage`: `2,298` LOC (`10` files) — `vault.rs` (`596`, SAVE V2), `save_v3.rs` (`379`, SAVE V3).
- `crates/civ-gdext`: `1,166` -> `1,220` LOC (`4` files) — `world_bridge.rs` (`930` -> `~984`), `lib.rs` (`111`), `desktop_store.rs` (`107`).
- `godot-pre/view`: `13,013` -> `14,033` LOC (`51` -> `52` files) — `atlas.gd` (`1,149`), `proto_overlay_panel.gd` (`998`), `v2_millennia_desk.gd` (`965` -> `~990`), **`map_orders.gd` (`0` -> `849` LOC in `734c0766`)**, `landscape.gd` (`619`), `map_view.gd` (`514`), `audio_director.gd` (`465`), `v3_model_gallery.gd` (`458`), `valley_accounts.gd` (`449`), `v3_actions_codex.gd` (`431`), `v2_continent_map.gd` (`360` -> `~550`).

---

### 1.4 Core Simulation Kernel & Verified P0 Bugs
Two parallel simulation kernels exist in the repo:
1. **Frozen Scientific Kernel (`civ-core::world` / `civ-core::millennia`)**:
   - `MODEL V2.5.1` (`FrozenV251`): 6 settlements, 400 quarterly age buckets, S0–S6 pipeline with BLAKE2b-derived PCG64 streams and zero-drift `i64`/`i128` conservation (`world.rs:1-160`).
   - `MillenniaV20` (`millennia.rs:1-45`): 64-settlement dual-mode (`quarter_step_v2`, `annual_step_v2`, `cruise_step_v2` with `[1500, 2500, 4800, 1200]` seasonal weights). Exposed on `HtmWorld.v2_state`, **not** what the main V3.0/V3.1 gameplay UI drives.
2. **Active Grand-Strategy Gameplay Kernel (`civ-gameplay-proto::causal_world::StrategyWorldV2`)**:
   - Drives `v2_millennia_desk.gd` (`main`) and `map_orders.gd` (`734c0766`) via `HtmWorld.v2_causal` (`world_bridge.rs:28`).
   - **Time & Clock**: Discrete `quarter_index: u64` (0.25 yr/step). `v2_causal_step(quarters)` allows `1..=40` steps (`world_bridge.rs:417`). In `734c0766`, `map_orders.gd:54` adds a live timer advancing 1 quarter every `4.0 / 2.0 / 0.8 s`, auto-pausing when drafting an order and auto-resuming on confirm (`map_orders.gd:624-625`, `738-750`).
   - **Subsystems inside `StrategyWorldV2` (`causal_world.rs:186-217`, `734c0766:256-293`)**:
     - *Demography & Grain*: 64 `NodeCausalState` settlements (`age_quarters: [i64; 400]`, `grain_stock_g`, `granary_cap_g`, `local_estate_wealth_g`, `soil_fertility_bps`, `salinity_bps`, `control_bps`, `loyalty_bps`, `livestock`, `army: ArmyCohort`, `line: ProductionLine`). Strict intra-quarter conservation check (`step_quarter` lines `2181-2195`): `pop_err == 0` and `grain_err == 0`.
     - *Market (`market_vic3.rs`)*: 8 `StrategicGood`s (`Grain`, `Timber`, `StoneClay`, `Copper`, `Tin`, `Iron`, `Coal`, `Oil`), per-polity buy/sell/price/tariff (`-2500..=5000 bps`), MAPI local grain price, bilateral `trade_routes`. In `734c0766`, `settle_routes()` (`lines 1608-1707`) performs proportional opening-stock reservation (`Hamilton` remainder sorted by route ID), river transit loss (`80 bps`), buyer treasury check, and tariff withholding, recording `last_shipments: BTreeMap<u64, Shipment>`.
     - *Works & Kilns (`734c0766: river_works.rs`)*: 7 multi-quarter projects (`PLANS`), 1 active `Job` per polity, upfront coin + timber cost, per-season corvée deduction (`settle_works`), and `ToggleKiln` (`fire_kilns`: consumes `2 Timber + 3 StoneClay` per active kiln to cut inside-granary spoilage by 25%).
     - *Politics (`politics_vic3.rs`)*: 5 Interest Groups (`Peasants`, `Artisans`, `Scholars`, `Warriors`, `Elites`), 8 `LawSlot`s × 3 tiers, 3-phase law enactment, political movements, radicalism/loyalists.
     - *Focuses & Civ (`focus_tree_hoi4.rs`, `events_epochs_civ.rs`)*: 35-node HoI4 Focus DAG across 5 branches (`Hydraulic`, `Industry`, `Commerce`, `Military`, `Statecraft`), 16 historical events, 7 Tradition Trees, 4 Age Dedications, Dark/Normal/Golden/Heroic Ages.
     - *Diplomacy & War (`diplomacy_war_secession.rs`)*: Pairwise relations (`trust_bps`, `favors_owed_bps`, `ae_bps`, `allied`), embargoes, `SendFamineRelief`, Vic3 Diplomatic Plays (escalation, maneuvers, sway, back down), frontline wars with postures, sieges, warscore, peace treaties, loyalty-driven rebel secessions (capped at `< 12` polities, `causal_world.rs:2148`).
     - *Stage-1 Pre-Feudal Layer (`v3_stage1_types.rs`)*: `Stage1State` per polity (`slaves_total`, `corvee_pool`, `temple_piety_bps`, `cowrie_credit`, `clay_token_level: 0..=5`, `stage1_phase: 0..=5`, `cooldowns`, `executed_ids`).
     - *Autonomous AI (`ai_empires.rs`)*: Runs every quarter for all non-player (or auto-play) polities.

- **Verified P0 Bugs & Architectural Flaws**:
  1. **P0 — Unattributed `+992,000 g` Relief Phase & Broken Cross-Season Ledger (`FoodBook`)**:
     - `step_quarter()` (`734c0766:causal_world.rs:1757`) executes `run_ai_quarter(self)` **before** capturing `let wealth_before = self.total_grain_and_estate_g()` (`line 1762`) and `let start = node.grain_stock_g` (`line 1798`).
     - Inside `run_ai_quarter()`, `crates/civ-gameplay-proto/src/ai_empires.rs:300-314` triggers every 12 quarters (`quarter_index % 12 == pid % 12` when `avg_grain > 24_000_000`) and calls `SendFamineRelief { peer_polity: peer, grain_g: 1_000_000 }` targeting the first non-hostile polity (typically polity `1`, player capital `101`).
     - `SendFamineRelief` (`734c0766:causal_world.rs:892`) calls `apply_transit_loss(1_000_000, TransportMode::River)`. Per `v2_mechanics.rs:376-391`, `TransportMode::River.loss_bps() == 80` (`0.8%`), yielding `loss = 8_000 g` and **`delivered = 992_000 g`**.
     - Consequently, `FoodBook(Q_n).start` jumps by **`+992,000 g`** relative to `FoodBook(Q_{n-1}).end` (and similarly drops/jumps for any inter-quarter player commands) with **zero cross-season attribution**. `map_orders.gd:716` explicitly admits this gap: `"结算口径从当季自主行动之后开始。后续命令可能改变现存量。"`
  2. **P0 — Zero Save / Load / Resume Persistence for `StrategyWorldV2`**:
     - `crates/civ-storage/src/save_v3.rs` (`SaveVaultV3`, SQLite WAL + Zstd segmented checkpoints every 400 quarters) has **zero callers outside its own unit tests** (`save_v3.rs:305, 358`).
     - `crates/civ-gdext/src/world_bridge.rs:42-97` (`vault_start`/`vault_poll`) persists ONLY `self.worker` (the legacy 6-site `civ-core` `FrozenV251` world via `SAVE V2`), NEVER `self.v2_causal: Option<StrategyWorldV2>`.
     - Neither `v2_millennia_desk.gd` nor `734c0766:map_orders.gd` implements save/load/resume for `StrategyWorldV2`; `map_orders.gd`'s `recent` (32 ticks) and `audit` (80 entries) live purely in volatile GDScript memory.
     - Additionally, `state_digest()` (`734c0766:causal_world.rs:2199-2283`) omits `food_book`, `last_shipments`, and standalone `works.kilns` (only hashing `works` when `!active.is_empty() || !finished.is_empty()`).
  3. **P0 — Calendar & Epoch Mismatch (2,000-Year Split)**:
     - `civ-protocol/src/v2.rs:11` hardcodes `START_YEAR = -8_000`, which `causal_world.rs:2176-2177` uses to compute `self.epoch = EpochId::from_year(year)` (`E01NeolithicDawn` covers `-8000..-6001`).
     - Meanwhile `v3_stage1_catalog.rs:68` formats `stage1_calendar_zh` starting at `6000 BCE` (`6000 - quarter_index / 4`). Thus at `Q=0`, the UI prints `公元前 6000 年春` while the simulation's internal epoch clock thinks it is `8000 BCE` (`E01`), shifting every epoch-gated event/market rule by 2,000 years (8,000 quarters).
  4. **P1 — Trade Routing Detached from Map Topology & Port Capacity**:
     - `settle_routes()` (`734c0766:causal_world.rs:1608-1707`) operates purely on polity-level aggregate inventories with fixed `volume: 25` (`line 854`) and constant `TransportMode::River` (`line 855`), never routing across `GovernanceTopology` edges, never competing for ferry/quay throughput, and never modeling bilateral wood-slip contracts (`双联木契`).

---

### 1.5 Map, 3D Rendering, Assets & Audio
- **Map Representation**:
  - *Active Grand-Strategy Map (`world_gen_v2.rs`, `v2_continent_map.gd`)*: Procedural **64-node graph** (`ID 101..=164`, fixed `DEFAULT_MAP_SETTLEMENTS = 64`) in fictional `[-500, 500]` space across 6 generic basins (`西河流域`, `中州大河`, `东川盆地`, `南江谷地`, `北原高地`, `沧海三角洲`). Rendered in **2D `Control._draw()`** over a single static `continent_relief.png` with 10 color lenses. In `734c0766`, `v2_continent_map.gd:492-504` adds client-side 16-vertex clipped Voronoi cells (`bake_cells`), seasonal tint interpolation, WASD pan, and 12 pre-baked `192×192` orthographic PNG building sprites (`map_reliefs/*.png`, generated offline by `tools/bake_map_reliefs.py`).
  - *Legacy 3D Valley Panorama (`landscape.gd`, `map_static.json`)*: Separate 6-site orthogonal-camera 3D river valley (`alluvium.gdshader`, `water.gdshader`, `bank_breeze.gdshader`, 19 `.glb` low-poly props in `valley_012/models/`), disconnected from `StrategyWorldV2`.
- **3D Architectural Assets & the 84 MTL Warnings**:
  - `godot-pre/assets/packs/v3_models/` holds **12 `.obj` models** (`12,744` vertices / `4,248` triangles per `models_manifest.json`; note `v3-release.yml:216` cites `12,708 / 4,236`), all referencing `mtllib stage1_materials.mtl` (`42` total `usemtl` blocks across 12 OBJs).
  - `stage1_materials.mtl` defines **7 materials** (`rammed_earth`, `terracotta`, `stone`, `timber`, `thatch`, `bronze`, `jade_water`), each specifying `Ka`, `Kd`, `Ks`, `Ns`. Because all 12 `.obj` files sit under `res://`, Godot 4.7.2's OBJ importer parses `stage1_materials.mtl` 12 times and emits warnings on unsupported `Ka` ambient directives (**12 OBJs × 7 materials = 84 MTL warnings**).
  - Paradoxically, `v3_model_gallery.gd:366-426` parses `.obj` files **manually in GDScript via `FileAccess`** and ignores `stage1_materials.mtl` completely (applying hardcoded `MAT_COLORS`/`MAT_ROUGHNESS`/`MAT_METALLIC` + optional 2K PBR PNGs from `v2_pbr/` generated only in CI by `tools/generate_v2_assets.py`). Furthermore, `v3_model_gallery.gd` runs only in an isolated museum turntable `SubViewport` with `shadow_enabled = false` (`lines 189, 196`) under `gl_compatibility`.
- **UI & Audio Architecture**:
  - UI is 100% procedural GDScript (`V3Theme`, bronze/jade/parchment/cinnabar palette). On `main`, `v2_millennia_desk.gd` presents 10 tabs + right Outliner; on `734c0766`, `map_orders.gd` (`849` LOC) hides `legacy` and overlays a map-first live HUD with 6 left rail groups, top/bottom bars, and a single right slide-out drawer (`sheet`).
  - Audio (`audio_director.gd`, `465` LOC): 5 Godot buses (`Master`, `Music`, `Ambience`, `UI`, `Alerts`), distance-based low-pass filter on `Ambience`, seasonal crossfades, and 4-stem adaptive epoch music (`ambient`, `economy`, `tension`, `war`). Committed audio packs: `valley_012` (13 `.ogg` + 3 `.mid`), `river_a04` (7 `.ogg`), `river_15` (4 Kenney UI `.ogg`). Release CI (`generate_v2_assets.py`) synthesizes `48` stereo music tracks + `6` ambiences + `24` SFX + `14` 2K PBR sets + `encyclopedia_zh.json` procedurally via NumPy + FFmpeg.
- **Performance Bottlenecks**:
  - *GDExt JSON Marshaling*: Every `v2_causal_command` and `v2_causal_step` serializes the entire `StrategyWorldV2` snapshot (`causal_snapshot_json`, including all 64 nodes, all edges, all polities' full `executed_ids` lists, full `chronicle`, `food_book`, and static `PLANS`) to a JSON `GString` and re-parses it in GDScript (`JSON.parse_string`), while `map_order_checks` evaluates all 540 actions into a 540-key JSON dictionary on every selection/tick.
  - *Map Redraw & Full-World Clone*: `world_bridge.rs:421, 458` deep-clones the entire `StrategyWorldV2` (including `WorldMapV2`, 64×400 `age_quarters`, `chronicle`, etc.) on every command/step; `v2_continent_map.gd` redraws everything via immediate-mode 2D `Control._draw()` at 18 Hz (`anim_deadline = pulse_t + 1.0/18.0` in `734c0766`).

---

### 1.6 Current Upgrade / Content Catalog

| Content Category | Verified Count | Source Location | Structure & Limitations |
|---|---|---|---|
| **Stage-1 Playable Actions** | **540** (`12 domains × 45`) | `v3_s1_group_a..d.rs` (`12,479` LOC), `mechanics_540_zh.json` (`563 KB`) | Strictly pre-feudal (`phase 0..5`: 55/90/101/97/77/120). Flat `Stage1Effect` (30 scalar/bool deltas); hardcoded Rust arrays; linear `O(N)` lookup `find_stage1_action` (`v3_stage1_catalog.rs:39`). |
| **Multi-Season Local Works** | **7** (`734c0766` only) | `river_works.rs:32-78` | Hardcoded `PLANS: [Plan; 7]`; `match kind { 0..=6 => ... }` switch; 1 active job per polity. |
| **HoI4 Focus Tree Nodes** | **35** (5 branches) | `focus_tree_hoi4.rs` | `Hydraulic`, `Industry`, `Commerce`, `Military`, `Statecraft`; DAG prereqs & mutual exclusions; spans all 10 eras generically. |
| **Laws** | **8 slots × 3 tiers = 24** | `v2_mechanics.rs`, `politics_vic3.rs` | `Power`, `Land`, `Taxation`, `Storage`, `Trade`, `Military`, `Education`, `Frontier`. |
| **Interest Groups (Strata)** | **5** | `v2_mechanics.rs` | `Peasants`, `Artisans`, `Scholars`, `Warriors`, `Elites`. |
| **Historical Events** | **16** | `events_epochs_civ.rs` | Generic multi-era events (`EVT_42KA_ARID`..`EVT_ROAD_BANDITS`), only 1 active event per polity. |
| **Traditions & Dedications** | **7 + 4 = 11** | `v2_mechanics.rs`, `events_epochs_civ.rs` | 7 `TraditionTree`s, 4 `DedicationDef`s. |
| **Strategic Goods** | **8** | `civ-protocol/src/v2.rs:231` | `Grain`, `Timber`, `StoneClay`, `Copper`, `Tin`, `Iron`, `Coal`, `Oil` (lacks Bronze, Salt, Silk, Jade, Tea, Horses, Paper, Chariots/Weapons). |
| **Polities & Settlements** | **6 polities / 64 nodes** | `diplomacy_war_secession.rs`, `world_gen_v2.rs` | Fictional 6 polities (`西河盟邦..沧海航城`), rebel cap `< 12` polities (`causal_world.rs:2148`). |
| **Epochs** | **10** (`E01`..`E10`) | `civ-protocol/src/v2.rs:104` | `8000 BCE`–`2000 CE` generic global eras; Stage-1 compresses pre-feudal into `6000 BCE`–`5000 BCE`. |
| **3D Models** | **12 OBJs + 19 GLBs** | `v3_models/`, `valley_012/models/` | 12 Stage-1 architectural OBJs (gallery-only) + 19 legacy valley GLBs. |

Total distinct interactive/upgradeable gameplay definitions today: **~641 items** (`540` Stage-1 actions + `7` River Works + `35` Focuses + `24` Law tiers + `16` Events + `7` Traditions + `4` Dedications + `8` Goods/Roads/Forts/Wonders), **less than one-third of the 2,000+ target**, and **0% specific to Shang–Zhou–Spring & Autumn–Warring States–Qin–Han China**.

---

### 1.7 Baseline Engineering Gaps Blocking 6000 BCE–1 CE China & 2,000+ Upgrades
1. **Data-Driven Content Compiler vs. Hardcoded Rust Bloat**: Scaling `540` actions (`12,479` LOC in `v3_s1_group_a..d.rs`) to `2,000+` upgrades across Neolithic -> Xia/Erlitou -> Shang -> Western Zhou -> Spring & Autumn -> Warring States -> Qin -> Western Han would require ~50,000 LOC of hardcoded Rust if the current pattern continues. Needs a schema-validated, data-driven registry (compiled/embedded binary or indexed JSON/RON tables) with `HashMap`/`BTreeMap`/numeric-ID `O(1)` lookup, prerequisite DAGs, era/region/culture gating, and typed modifier/trigger ASTs rather than a 30-field flat struct.
2. **Spatial & Historical China Map Architecture**: `DEFAULT_MAP_SETTLEMENTS = 64` fictional coordinates (`world_gen_v2.rs`) and `polities.len() < 12` cap (`causal_world.rs:2148`) cannot represent China's macro-regions (Yellow River / Guanzhong / Central Plain / Shandong / Wei-Fen / Yangtze / Jiangnan / Jingchu / Ba-Shu / Huai / Liao / Hexi / Lingnan / Northern Steppe) or Spring & Autumn / Warring States / Han commandery (`郡县`) multipolarity (requiring ~150–300+ historical nodes/commanderies and 30–60+ dynamic polities/fiefs/commanderies).
3. **Persistence, Cross-Season Conservation & Replay Contract (`SAVE V3` Wiring)**: Must unify `SaveVaultV3` into `HtmWorld` for `StrategyWorldV2` (plus full `state_digest()` coverage of `works`, `food_book`, `last_shipments`, contracts), and split `FoodBook` into explicit **pre-step player delta + AI phase delta (e.g., `+992,000 g` relief) + intra-quarter farming/trade/works delta** so `end(Q_{n-1}) + all_attributed_deltas == end(Q_n)` closes to `0 g` across every quarter and across save/resume restarts.
4. **Unified Calendar & Epoch Progression (6000 BCE -> 1 CE)**: Must resolve the `8000 BCE` vs `6000 BCE` calendar split (`civ-protocol/src/v2.rs:11` vs `v3_stage1_catalog.rs:68`) and design variable/adaptive time-stepping or milestone epochs so players actually traverse 6,000 years (24,000 quarters at 1q/step!) without tedium while preserving quarterly precision during crises/wars.
5. **Missing Grand-Strategy Subsystems Requested by User**: Current `StrategyWorldV2` has **zero** implementation of: espionage/covert agents (`特工行动`: `IntelTier` enum exists in `v2_mechanics.rs` as an unused stub!), philosophical/ideological debate & Hundred Schools (`思想辩驳`: Confucian/Legalist/Mohist/Daoist/Military schools), dynamic class struggle & social-structure evolution (clan -> slave -> enfeoffment/feudal `分封制` -> commandery-county `郡县制` / landlord-peasant `地主-佃农` / gentry `豪强`), real spatial army movement/logistics/river-ferry bottlenecks, or unified 3D terrain+settlement rendering (currently split across 2D `v2_continent_map.gd`, isolated 3D `v3_model_gallery.gd`, and legacy 3D `landscape.gd`, all restricted to `gl_compatibility` without shadows).
6. **GDExtension Bridge & Rendering Scalability**: Full-world JSON serialization (`causal_snapshot_json`) + full-world `clone()` per command + `540`-entry `map_order_checks` JSON map will stall frames when scaled to 200+ Chinese settlements, 40+ polities, and 2,000+ upgrades. Needs delta/dirty-region snapshots (or binary `PackedByteArray`/typed Dictionaries), incremental eligibility caching, and migrating 3D assets from `.obj`+`Ka`-warning `.mtl` to clean `.glb`/`.gltf` with `MultiMeshInstance3D` instancing on a unified terrain/river map.

---

## 2. Logic Chain
1. **Ancestry & Delta Continuity**: `git merge-base 4d23d1b 734c0766 == 4d23d1b` (`Observation 1.1`) proves V3.1 dev.2「四时百工」is a strict forward evolution of `main` (`v3.0.0`). Any V3.2+ plan must build on `734c0766` (after fixing its P0 regressions) rather than branching off `4d23d1b` and discarding 2,797 LOC of atomic validation, real shipments, local works, and live-map HUD.
2. **Root Cause of `+992,000 g` Ledger Break**: Combining `causal_world.rs:1757` (`run_ai_quarter` runs before `FoodBook.start` at line 1798), `ai_empires.rs:300-314` (AI sends `1_000_000 g` relief to polity 1), and `v2_mechanics.rs:379,387-391` (`TransportMode::River` 80 bps loss -> `992_000 g` delivered) deterministically explains the exact `+992,000 g` cross-season jump (`Observation 1.4`). Moving AI relief/commands into an attributed phase ledger recorded between `close(Q_{n-1})` and `open(Q_n)` fixes both causality and auditability.
3. **Root Cause of Save/Resume Gap**: `grep` across `crates/` and `godot-pre/` proves `SaveVaultV3` is dead code outside tests while `HtmWorld.vault_start` only targets legacy `self.worker` (`Observation 1.4`). Meanwhile `check_module_graph.py` forbids `civ-gdext` from touching `rusqlite`/`zstd` directly (`Observation 1.2`), meaning `StrategyWorldV2` persistence **must** be routed through `civ-storage::save_v3` APIs while keeping `civ-gameplay-proto` free of storage dependencies.
4. **Root Cause of 84 MTL Warnings**: `12 OBJs × 7 materials` with `Ka` in `stage1_materials.mtl` (`Observation 1.5`) triggers 84 Godot OBJ importer warnings even though runtime `v3_model_gallery.gd` parses `.obj` via `FileAccess` and ignores `.mtl`. Either stripping `Ka`/migrating to `.glb` (or `.gdignore`/custom extension) immediately eliminates all 84 warnings and unblocks embedding 3D riverfront buildings directly on the map.
5. **Scaling Ceiling Proof**: Current `12,479` LOC for `540` hardcoded actions + full-world JSON serialization + 64-node fictional 2D map (`Observations 1.3, 1.5, 1.6`) cannot linearly scale 4× in content, 3–5× in map/polities, and 6,000 years in historical depth without architectural refactoring first (data-driven registry, delta bridge, unified China geo-topology, and SAVE V3).

---

## 3. Caveats
- **Read-only static forensics**: Per strict planning constraints, no builds (`cargo build`), test runs (`cargo test`), or Godot headless executions were triggered; all test counts (`188` vs `205`) and line citations were verified directly from committed Git trees (`4d23d1b` and `734c0766`).
- **Scope boundary**: External V3.2 proposal package `HTM_V3.2_River_Compact_Evidence.zip` (located outside this Git tree) is audited separately by `explorer_v32_evidence_1`; this report documents only the repository's own ground-truth code and Git history.
- **Uninspected legacy directories**: `cpp/`, `csharp/`, `rust/`, `rust-bridge/`, `godot/`, `godot-client/` were inventoried by file count/LOC and confirmed excluded from the active V3.0/V3.1 workspace and CI release workflow, so their internals were not deeply audited.
- **Minor release-note discrepancy noted**: `.github/workflows/v3-release.yml:216` states `12,708 顶点 / 4,236 三角面`, whereas `godot-pre/assets/packs/v3_models/models_manifest.json` records `total_vertices: 12744, total_triangles: 4248` (matching exact `.obj` `v`/`f` sums).

---

## 4. Conclusion
The codebase already possesses a rare, production-grade deterministic Rust + Godot 4.7.2 GDExtension foundation with strict zero-waiver Clippy, module-graph isolation, exact `i64`/`i128` conservation math, and automated headless Godot QA. To evolve from V3.1 dev.2 (`734c0766`) into a de-AI-ified, museum-grade **6000 BCE–1 CE China** grand strategy game with **2,000+ meaningful upgrades**, the implementation plan MUST sequence work in strict engineering dependency order:
1. **Phase 0 (P0 Foundation Hardening on `734c0766`)**: Wire `SaveVaultV3` into `HtmWorld` for `StrategyWorldV2` save/load/resume; implement closed cross-season `FoodBook` phase attribution (capturing player delta + AI `+992,000 g` relief delta + farming/trade/works delta); expand `state_digest()` to full state; resolve the `8000 BCE` vs `6000 BCE` calendar split; eliminate the 84 MTL warnings via clean `.glb`/MTL governance; add river-port/ferry throughput contention & bilateral wood-slip contracts (`双联木契`).
2. **Phase 1 (Architectural Scaling Layer)**: Replace hardcoded `v3_s1_group_a..d.rs` with a data-driven, schema-verified content registry (`O(1)` lookup, DAG prereqs, era/culture/region gates, composable modifier/trigger effects); switch `civ-gdext` bridge to delta snapshots & cached eligibility; retire/isolate the legacy 3-layer UI fragmentation (`atlas.gd` vs `v2_millennia_desk.gd` vs `map_orders.gd`).
3. **Phase 2 (Historical China Map & Unified 3D/Audio Presentation)**: Replace the 64-node fictional continent with a real China hydro-topographic map (150–250+ historical nodes/commanderies, Yellow/Yangtze/Wei/Huai/Pearl/Liao basins, dynamic river avulsion & frontier corridors), unify local 3D riverfront/settlement scenes on the map with `.glb` instancing and PBR/lighting upgrades, and upgrade procedural synthesis toward authentic Chinese pentatonic/period instrumentation.
4. **Phase 3 (6000 BCE–1 CE Systems & 2,000+ Content Matrix)**: Build the missing feudal-era mechanics (espionage/covert ops, Hundred Schools ideological debate, institutional transformation from clan/slave -> enfeoffment -> commandery-county, class/gentry dynamics, spatial military logistics) and populate 2,000+ distinct, causally wired, anti-bloat upgrades/edicts/techs/laws/doctrines/works/events across the full Neolithic-to-Western-Han arc.

---

## 5. Verification Method
Any agent or reviewer can independently reproduce every finding above with these read-only commands in `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`:

```bash
# 1. Verify branch topology, clean working tree, and exact 9-commit lineage
git status -sb
git merge-base 4d23d1b 734c0766
git log --oneline 4d23d1b..734c0766
git diff --stat 4d23d1b..734c0766

# 2. Verify +992,000g AI relief phase attribution root cause
nl -ba crates/civ-gameplay-proto/src/ai_empires.rs | sed -n '299,315p'
nl -ba crates/civ-gameplay-proto/src/v2_mechanics.rs | sed -n '373,391p'
git show 734c0766:crates/civ-gameplay-proto/src/causal_world.rs | nl -ba | sed -n '886,912p;1755,1875p'

# 3. Verify SaveVaultV3 has zero production callers & HtmWorld.v2_causal has no persistence
grep -rn 'SaveVaultV3\|v2_causal' crates/ godot-pre/

# 4. Verify 84 MTL warnings source (12 OBJs × 7 materials with Ka)
grep -c '^mtllib ' godot-pre/assets/packs/v3_models/*.obj
grep -c '^newmtl \|^Ka ' godot-pre/assets/packs/v3_models/stage1_materials.mtl

# 5. Verify calendar split (8000 BCE vs 6000 BCE) & module boundaries
grep -n 'START_YEAR' crates/civ-protocol/src/v2.rs
grep -n '6000_i64' crates/civ-gameplay-proto/src/v3_stage1_catalog.rs
python3 -B tools/check_module_graph.py

# 6. Full automated verification (when build/test execution is authorized)
cargo test --workspace --locked --release
cargo clippy --workspace --locked --release --all-targets -- -D warnings
```

**Invalidation conditions**: Findings are invalidated if `main` or `origin/feat/river-live` advances beyond `4d23d1b` / `734c0766`, or if `Cargo.toml` / `check_module_graph.py` workspace boundaries change.
