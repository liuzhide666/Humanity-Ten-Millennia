# Codebase & Git Forensics Search Rounds

- **Agent**: `explorer_repo_forensics_1`
- **Repository**: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia` (SHA-256 Git repo)
- **Mode**: Strict read-only inspection (zero modifications outside `.agents/teamwork/explorer_repo_forensics_1/`)
- **Timestamp**: `2026-12-30T12:06:00Z`

---

## Round C1 — `main` (`4d23d1b`, tag `v3.0.0`) Full Architecture & Catalog Forensics

### Queries & Commands Executed
1. **Git Topology & Working Tree**
   - `git status -sb`, `git branch -a -vv`, `git tag -l -n1`, `git stash list`, `git remote -v`, `git ls-remote origin`, `git log --oneline --graph --decorate --all -n 40`
2. **File & LOC Census**
   - `git ls-tree -r --name-only 4d23d1b` grouped by top-level directory, extension, and per-file LOC across `crates/` and `godot-pre/view/`.
3. **Build, Toolchain & Dependency Boundaries**
   - Inspected `Cargo.toml`, `rust-toolchain.toml`, all 8 `crates/*/Cargo.toml`, `godot-pre/project.godot`, `godot-pre/science.gdextension`, `godot-pre/preview.tscn`, `.github/workflows/v3-release.yml`, and `tools/check_module_graph.py`.
4. **Core Kernel, Bridge & Persistence Audit**
   - Inspected `crates/civ-core/src/world.rs`, `crates/civ-core/src/millennia.rs`, `crates/civ-protocol/src/v2.rs`, `crates/civ-gameplay-proto/src/lib.rs`, `causal_world.rs`, `world_gen_v2.rs`, `v3_stage1_types.rs`, `v3_stage1_catalog.rs`, `v3_s1_group_a.rs`, `ai_empires.rs`, `v2_mechanics.rs`, `crates/civ-storage/src/save_v3.rs`, `crates/civ-gdext/src/lib.rs`, and `crates/civ-gdext/src/world_bridge.rs`.
5. **Godot Client, 3D Pipeline, Assets & Content Census**
   - Inspected `godot-pre/view/atlas.gd`, `v2_millennia_desk.gd`, `v2_continent_map.gd`, `v3_actions_codex.gd`, `v3_model_gallery.gd`, `landscape.gd`, `audio_director.gd`, `godot-pre/assets/packs/v3_data/mechanics_540_zh.json`, `godot-pre/assets/packs/v3_models/models_manifest.json`, `stage1_materials.mtl`, all 12 `*.obj` files, `godot-pre/data/map_static.json`, and `tools/generate_v2_assets.py`.
   - Counted Rust `#[test]` functions (`188`), Focuses (`35`), Events (`16`), Dedications (`4`), TraditionTrees (`7`), LawSlots (`8 × 3 tiers`), StratumKinds (`5`), StrategicGoods (`8`), Biomes (`10`), RoadTiers (`5`), Stage-1 Actions (`540 = 12 × 45`), Default Polities (`6`).

### Key Findings (Round C1)
- **Working Tree**: Clean on `main` (`4d23d1bd926f86b9...`, tag `v3.0.0`); only untracked entry is `.agents/`. No stashes.
- **Tech Stack**: Rust `1.100.1` (edition `2024`, 8 workspace crates, `41,020` LOC across `103` `.rs` files) bridged via `godot-rust` (`godot = "=0.5.6"`, `api-4-7`) into **Godot 4.7.2** (`GL Compatibility` renderer, `19,769` LOC across `113` `.gd` files, `4` `.gdshader` files). Legacy N01 probe subtrees (`cpp/`, `csharp/`, `rust/`, `rust-bridge/`, `godot/`, `godot-client/`) remain in repo but are excluded from the main workspace/release.
- **Three-Layer Runtime Fragmentation**: `preview.tscn` boots `atlas.gd` (Layer A: legacy 6-site 3D river valley `landscape.gd` backed by `civ-core` `FrozenV251` worker + `SAVE V2`), which can open `proto_overlay_panel.gd` (Layer B: isolated V0.1.2/Epoch workbench) OR `v2_millennia_desk.gd` (Layer C: V2.5/V3.0 64-node `StrategyWorldV2` 10-tab cockpit).
- **Persistence Gap**: `SaveVaultV3` (`crates/civ-storage/src/save_v3.rs`, SQLite WAL + Zstd) has **zero production callers**; `HtmWorld.v2_causal` is strictly in-memory with no save/load/resume.
- **Calendar Split**: `civ-protocol/src/v2.rs:11` anchors `START_YEAR = -8_000` (driving `StrategyWorldV2.epoch`), whereas `v3_stage1_catalog.rs:68` displays `6000 BCE` (`stage1_calendar_zh`) — a 2,000-year discrepancy between simulation epoch and UI display.
- **3D & Map Disconnect**: The 64-node continent map (`world_gen_v2.rs`) is fictional (`西河流域..沧海三角洲`) and drawn purely via 2D `Control._draw()`. The 12 architectural `.obj` models (`12,744` verts / `4,248` tris) live inside a separate `SubViewport` gallery tab (`v3_model_gallery.gd`), parsed manually via `FileAccess` (ignoring `.mtl`), while Godot's importer still imports all 12 `.obj` + `stage1_materials.mtl` (`7` materials × `12` OBJs = **84 MTL import warnings** on unsupported `Ka`).
- **Hardcoded Content Scaling Bottleneck**: All 540 Stage-1 actions are hardcoded as static Rust arrays across `v3_s1_group_a..d.rs` (`12,479` LOC), with `Stage1Effect` limited to 30 flat numeric/boolean fields.

---

## Round C2 — `origin/feat/river-live` (`734c0766`, V3.1 dev.2「四时百工」) Diff & Delta Forensics

### Queries & Commands Executed
1. **Commit Lineage & Ancestry**
   - `git cat-file -t 734c0766` (confirmed commit object present locally)
   - `git merge-base 4d23d1b 734c0766` (confirmed `4d23d1b` is direct ancestor; **9 linear commits** in `4d23d1b..734c0766`)
   - `git log --oneline --stat 4d23d1b..734c0766` and `git diff --stat 4d23d1b..734c0766`
2. **Rust Kernel & Bridge Delta Inspection**
   - `git show 734c0766:crates/civ-gameplay-proto/src/river_works.rs` (full 299 lines)
   - `git diff 4d23d1b..734c0766 -- crates/civ-gdext/src/world_bridge.rs`
   - `git show 734c0766:crates/civ-gameplay-proto/src/causal_world.rs` around `CausalCommand`, `StrategyWorldV2`, `SendFamineRelief` (lines 865–925), `settle_routes` (lines 1606–1715), `step_quarter` & `FoodBook` (lines 1753–1900, 2174–2196), and `state_digest` (lines 2198–2284).
   - `git show 734c0766:crates/civ-gameplay-proto/tests/map_orders.rs` and `tests/river_live.rs` (test function inventory; Rust `#[test]` count rose from `188` to `205`, +17 tests).
3. **Godot Map-First Live HUD & Asset Delta Inspection**
   - `git show 734c0766:godot-pre/project.godot` (`3.1.0-dev.2`, `"文明纪元：人类万年史 四时百工 · 开发版"`)
   - `git diff 4d23d1b..734c0766 -- godot-pre/view/v2_millennia_desk.gd godot-pre/view/v2_continent_map.gd godot-pre/view/atlas.gd tools/river_ci_client.py`
   - `git show 734c0766:godot-pre/view/map_orders.gd` (`849` LOC live clock + right-sheet map-first HUD), `tools/bake_map_reliefs.py` (`64` LOC offline orthographic PNG baker producing 12 `192×192` sprites under `map_reliefs/`), and `godot-pre/qa/live_map.gd`.

### Key Findings (Round C2)
- **Delta Magnitude**: `30` files changed, `+2,797` insertions / `-255` deletions (`625` -> `646` tracked files; Rust `.rs` `+1,223` LOC, GDScript `.gd` `+1,252` LOC, Python `+67` LOC, plus 12 baked `map_reliefs/*.png` sprites).
- **Major V3.1 dev.2 Additions**:
  1. **Atomic Validation & Transactional Bridge**: `world_bridge.rs` clones `StrategyWorldV2` into `staged`/`candidate` before commit so failed commands/steps never mutate live state; adds batch pre-check RPCs (`map_order_checks` for 540 actions, `works_checks` for 7 projects) and `residual_checked` flag.
  2. **Multi-Season Local Works & Kiln Production (`river_works.rs`)**: 7 multi-quarter projects (`榫卯试制`, `架空谷仓`, `乡社听讼`, `轮作试田`, `烽台联防`, `渡市互保`, `刻符授艺`) with single polity work-slot, upfront coin/timber cost + per-season corvée deduction, hold reasons, and optional kiln firing (`ToggleKiln`: consumes 2 Timber + 3 StoneClay/quarter for -25% inside-granary spoilage).
  3. **Bilateral Trade Real Settlement (`settle_routes`)**: Proportional opening-stock reservation (`Hamilton` remainder tie-break by route ID), actual delivery/transit loss, buyer treasury check, tariff withholding, and per-route `last_shipments` telemetry.
  4. **Map-First Live Clock HUD (`map_orders.gd` + `v2_continent_map.gd`)**: Replaces the 10-tab legacy screen as default view (`legacy.hide()`), adding 3-speed real-time quarter clock (`4.0 / 2.0 / 0.8 s/quarter`), draft-pause/confirm-resume flow, Voronoi 16-vertex influence polygons (`bake_cells`), seasonal color tinting, WASD panning, baked 2.5D relief sprites, and `四时簿` (`ledger()`) per-site grain account panel.
- **Root-Cause Verification of V3.2 P0 Blockers**:
  1. **`+992,000 g` Relief Phase Attribution & Cross-Season `FoodBook` Break**: `step_quarter()` (`734c0766:causal_world.rs:1757`) executes `run_ai_quarter(self)` *before* capturing `FoodBook.start = node.grain_stock_g` (`line 1798`). `ai_empires.rs:300-314` sends `SendFamineRelief { peer_polity: 1, grain_g: 1_000_000 }` every 12 quarters; `apply_transit_loss(1_000_000, TransportMode::River)` (`v2_mechanics.rs:379, 387-391`) deducts `80 bps` (`8,000 g`), depositing exactly **`+992,000 g`** into player capital `101` *between* `FoodBook(Q_{n-1}).end` and `FoodBook(Q_n).start` with zero attribution in `FoodBook`.
  2. **Zero Save/Load/Resume for `StrategyWorldV2`**: Still completely absent in `734c0766`; `map_orders.gd` keeps `recent` (32 ticks) and `audit` (80 entries) only in ephemeral RAM, and `state_digest()` (`causal_world.rs:2273`) omits `food_book`, `last_shipments`, and standalone `works.kilns`.
  3. **No Ferry/Port Throughput Competition or Bilateral Wood-Slip Contracts**: `settle_routes()` splits only exporter market stock across fixed `volume: 25` polity-to-polity routes; it never traverses `GovernanceTopology` river edges or enforces per-port/ferry capacity ceilings.
  4. **Unresolved 84 MTL Warnings & 2D-Only Map**: `bake_map_reliefs.py` rasterizes the 12 `.obj` models offline into flat `192×192` PNGs rather than rendering real 3D riverfront scenes, and `stage1_materials.mtl` (`Ka` × 7 materials × 12 OBJs) remains untouched.
