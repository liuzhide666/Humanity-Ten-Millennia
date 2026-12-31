# Phase 1 Topology, Kernel, Bridge & Data-Compiler Blueprint (`explorer_p1_topo_data_1`)

> **Branch / HEAD Inspected**: `feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa` (READ-ONLY audit; zero repository files modified).
> **Scope**: Phase 1 / M1 (`216节点底座与去AI壳`, `296` items / `424` cum) — Rust kernel topology, `age_quarters` migration, Chinese strategic goods, `world_bridge.rs` incremental binary bridge, hardening backlog `#1/#2/#3/#8`, `tomllib` data compiler, 5 CI gates v1, and 424-item registry organization.

---

## 1. `civ-gameplay-proto` Current Baseline & Migration Impact

### 1.1 Node Count, Polity Count & Hardcoded Assumptions
- **Current node count**: `64` (`crates/civ-protocol/src/v2.rs:9`, `pub const DEFAULT_MAP_SETTLEMENTS: usize = 64`), generated deterministically as IDs `101..=164` in `crates/civ-gameplay-proto/src/world_gen_v2.rs:12-13,113-384` (4 river basins × 12 + North Highland 8 + Coastal Delta 8).
- **Current polity count**: `6` (`crates/civ-gameplay-proto/src/diplomacy_war_secession.rs:75-118`, `PolityState::default_six()`), capitals `[101, 113, 125, 137, 149, 157]`. Also `causal_world.rs:340` clamps `meta.initial_polity_id.clamp(1, 6)` and `causal_world.rs:395-396` initializes pairwise relations for `1..=6u64`.
- **Phase 0 regression dependencies on `64` nodes & IDs `101..=164`** (MUST stay untouched!):
  - `tests/site101_ledger.rs:40` asserts `w.food_book.len() == 64`, operates on `101`, verifies Q11 crossover on seeds `600_001..=600_012`.
  - `tests/river_live.rs:73` asserts `w.food_book.len() == 64` on seed `600_001` (`Site 101`, peer `2`).
  - `tests/p0_river_compact.rs:933` tests `topology_has_river_crossing_is_symmetric_across_all_64_node_pairs` (`2,016` pairs).
  - `tests/p0_ledger_conservation.rs:23-251` steps all 64 nodes and forces `+992,000 g` relief to `Site 101`.
  - `tests/p0_save_resume.rs:335-357,393-415` mutates `nodes[&101]`, `nodes[&102]`.
  - `tests/map_orders.rs:35,103-167` operates on `Site 101`.
  - `godot-pre/view/atlas.gd:262-264` (`--htm-smoke-fast`) asserts `v2_causal_open("600001")` returns `64` nodes!
- **Clean Coexistence Design (Zero Phase 0 Regression)**:
  1. **Keep `DEFAULT_MAP_SETTLEMENTS = 64`, `generate_continent_v2(seed)`, and `StrategyWorldV2::create(seed)` completely intact.**
  2. Add `MapKind` enum (`Legacy64` default for serde compatibility, `China216`) onto `WorldMapV2` (`#[serde(default)]`).
  3. Add new module `crates/civ-gameplay-proto/src/china_topo_216.rs` (backed by `tools/compile_v4_data.py` reading `data/china_216_topology.toml`), exposing `CHINA_216_NODE_COUNT = 216`, `generate_china_216(seed)`, and `StrategyWorldV2::create_china_216(seed)`.
     - Use non-overlapping node IDs `1001..=1216` (or `1..=216` — **`1001..=1216` recommended** so legacy `101..=164` tests/scripts can never silently alias into China nodes).
     - Anchor all 9 regions (`关中渭河 / 中原河洛 / 海岱齐鲁 / 燕赵晋北 / 江汉荆楚 / 吴越江南 / 巴蜀天府 / 河西朔方 / 岭南百越`) + 4 frontier corridors (`阴山漠南 / 河西丝路 / 辽东朝鲜 / 西南夷道`) + key passes/mines/salterns (`函谷 / 武关 / 玉门 / 居延 / 铜矿峪 / 铜绿山 / 安邑盐池`), each carrying fixed-point `(x, y)` in `[-500, 500]`, normalized `(u, v)` for the `4096×2048` RG8 map, `region_id: u8`, `elevation_m: i32`, `basin: u8`, and pre-validated Yellow River diversion edge-state flags (`RiverState::Baseline | Suxukou602Bce | Huzi132Bce`).
     - Scale `StrategyWorldV2::create_china_216` polities via `PolityState::default_china_v4(initial_polity_specs)` supporting dynamic count up to `48` (`1,128` bilateral relation pairs max; Phase 1 starting set e.g. `12–16` proto-regional polities or configurable `<= 48`). Replace `.clamp(1, 6)` and `1..=6u64` loops with `polities.keys()`.

### 1.2 `age_quarters: [i64; 400]` → `[i64; 20]` Migration Impact
- **Frozen crates unaffected**: `crates/civ-core/` and `crates/civ-protocol/src/{model,render}.rs` use `age_quarters: Vec<i64>` (`SLOTS = 400`). They are **NOT** touched.
- **Exact active-code surface (only 4 files)**:
  1. `crates/civ-gameplay-proto/src/causal_world.rs`:
     - `:190-202` (`age_serde`): change `[i64; 400]` → `[i64; 20]` and error string `"expected 20 age buckets"`.
     - `:231`: `pub age_quarters: [i64; 20]`.
     - `:336-339`: initialize 20 buckets of 5-year / 20-quarter width summing to exact **`300`** (preserving `site101_ledger` population & Q11 crossover!). Example: buckets `0..5` = `40` each (`200`), buckets `5..10` = `20` each (`100`), buckets `10..20` = `0` (total = `300`).
     - `:1243,1252,1584,1731`: pass `&mut node.age_quarters` (now `[i64; 20]`).
     - `:2757`: `state_digest_v2()` already iterates `n.age_quarters.iter().enumerate()` generically.
  2. `crates/civ-gameplay-proto/src/v2_mechanics.rs`:
     - `:671-719`: `ArmyCohort::mobilize` & `demobilize_all` take `&mut [i64; 20]`, conscripting from buckets **`3..7`** (ages `15–34`, `120` initial citizens >= old `96` so war tests mobilizing `35` or `65` troops succeed!).
     - `:786-813` (unit test): update `[0i64; 400]` → `[0i64; 20]`, indices `80 -> 4`, `100 -> 5`.
  3. `crates/civ-gameplay-proto/tests/p0_save_resume.rs`:
     - `:335-345`: already uses indices `0` and `1` (valid in `[i64; 20]`).
     - `:398,405,411`: update `mobilized_by_slot` synthetic keys `72/80` → `3/4` (valid 5-yr bucket indices).
  4. `crates/civ-gdext/src/world_bridge.rs`:
     - Bump `CheckpointEnvelope.version` from `31` → `32` so legacy `[i64; 400]` saves fail closed cleanly with a clear version mismatch error (no silent corrupt load).
- **Memory savings**: Per-node `age_quarters` drops `3,200 B → 160 B` (`-95%`); on `216` nodes total is **`34.56 KB`** vs `691.2 KB`.

### 1.3 Strategic Goods: Current 8 vs. 10 Chinese Strategic Goods
- **Scope verified**: `civ-core` and `civ-storage` have **ZERO** references to `StrategicGood`. Only `civ-protocol/src/v2.rs`, `civ-gameplay-proto`, and `civ-gdext/src/world_bridge.rs` reference it.
- **Current `StrategicGood` (`civ-protocol/src/v2.rs:231-240`, `market_vic3.rs:16-42,177-277`)**: `Grain, Timber, StoneClay, Copper, Tin, Iron, Coal, Oil` (note `Coal`/`Oil` are anachronistic for `6000 BCE–1 CE`!).
- **Target 10 Chinese Strategic Goods (`V4`)**: `谷 / 盐 / 铜锡 / 铁 / 丝帛 / 漆木 / 玉料 / 战马 / 车械 / 竹简`.
  - **Recommended Phase 1 Transition (keep Phase 0 tests compiling & green)**:
    - Define a **new** `pub enum ChinaGood` (`Grain, Salt, CopperTin, Iron, Silk, LacquerWood, Jade, Warhorse, ChariotArms, BambooSlips`) in `crates/civ-gameplay-proto/src/china_goods.rs` (data-driven from TOML via `tomllib`), OR keep `StrategicGood` intact for `Legacy64` while `China216` / V4 market hooks use `ChinaGood` — OR map `StrategicGood` cleanly behind a V4 `ChinaGood` adapter in Phase 1 and retire `Coal`/`Oil` from ALL `China216` UI/economy/catalog paths (`G-CHRON` blocks `煤炭/石油/Coal/Oil` in V4 TOML tables!).
    - Also fix anachronisms noted in `politics_vic3.rs:44,49,61` (`立宪议会政体 / 摊丁入亩法 / 官学科举`) and `focus_tree_hoi4.rs:53,290,307,397` (`coal`, `科举抡才`) for `China216` / V4 data tables (do NOT blindly break legacy Phase 0 focus tests referencing `HYD_1_DIKE`).

### 1.4 Measured Performance Baseline (`feat/v4-china-feudal` @ `264c66e8`)
Measured read-only with `--release --offline` (`overflow-checks = true`):
- **`MCF_SSP_JOHNSON_64NODE_MEDIAN_US = 99` µs (`0.099 ms`)** (`cargo test --locked --release --offline -p civ-gameplay-proto --test p0_river_compact -- --nocapture`, `12 passed in 0.05s`).
  - Budget target `A5`: `216` nodes, MCF `<= 0.8 ms`. Scaling ~3.4× nodes gives ~0.34–0.55 ms expected — keep adjacency precomputed inside `GovernanceTopology` to avoid per-solve rebuild overhead.
- **`site101_ledger` (`12 seeds × 4 routes × 2 dual runs × 24 q = 2,304 step_quarter()` + `2,400 state_digest_v2()`) = `3.23 s`** → **`~1.40 ms` combined per `(step_quarter + state_digest_v2)`** on `64` nodes!
  - Implication for `A5` (`216` nodes / `48` polities: single quarter median `<= 2.5 ms`, `24,000q <= 60 s`): switching `age_quarters` to `[i64; 20]` is **mandatory**, and `state_digest_v2()` string-formatting overhead should be switched to direct byte hashing (no heap `format!` per field) for Phase 1–4 soak headroom.

---

## 2. `crates/civ-gdext/src/world_bridge.rs` Incremental Binary Bridge Design

### 2.1 Existing Hotspots Found
- **`world.clone()` on every action**: `world_bridge.rs:426` (`v2_causal_step`) and `:489` (`v2_causal_command`). On `216` nodes + `48` polities this copies full `BTreeMap`s + `WorldMapV2` topology (which is immutable during play!) on every single click.
- **Duplicate SHA-256 per snapshot**: `causal_snapshot_json` computes `world.state_digest()` at `:1001` **and** `world.state_digest_v2()` at `:1018` (identical function!).
- **Full JSON rebuild on every step/click**: `causal_snapshot_json` (`:675-1031`) serializes ALL nodes, ALL edges, ALL polities (including full `goods`, `ig`, `laws`, `movements`, `stage1`), `works`, `food_book`, `contracts`, and `chronicle` unconditionally.
- **Error wording minor polish**: `:1329` prints `cmd_seq {} > {}` even when `target_quarter > checkpoint_quarter` triggered with `cmd_seq == env.cmd_seq`.

### 2.2 Cleanest Phase 1 Binary Bridge (`< 1.5 ms` Upload, Preserving All Phase 0 Endpoints)
Keep all existing `v2_causal_*`, `works_checks`, `stage1_*`, `epoch_*` `#[func]` endpoints intact for backwards compatibility and `--htm-smoke-fast`. Add:
1. **`v4_dirty_mask` inside `StrategyWorldV2`** (non-serialized `#[serde(skip)]`): `Vec<bool>` or `BTreeSet<u64>` recording nodes mutated since last frame pull (`clear_dirty()` after upload). Zero impact on `state_digest_v2()`.
2. **`#[func] fn v4_china_open(&mut self, seed_wire: GString) -> GString`**: opens `StrategyWorldV2::create_china_216(seed)` and marks all 216 nodes dirty.
3. **`#[func] fn v4_pull_dirty_nodes(&mut self) -> PackedByteArray`**: compact little-endian binary frame (header magic `"HTMV4\x01"`, `u32 quarter`, `u16 dirty_count`, then fixed-stride `48 B` or `64 B` records per dirty node: `u32 node_id, u16 owner_polity, i64 grain_g, i64 pop, i64 estate_g, i32 control_bps, i32 loyalty_bps, i32 grain_price, i32 soil_bps, i32 salinity_bps, u16 flags (canal/drainage/pottery/wonder/fort/road), i32 troops, i32 org_bps`). Full 216-node upload = `10 + 216 × 56 ≈ 12.1 KB` (`<< 0.1 ms` copy, zero JSON parse!).
4. **`#[func] fn v4_pull_lut_rgba(&mut self) -> PackedByteArray`**: packs dual 1D lookup tables (`1024 × 4 B = 4 KiB` per LUT) for the `4096×2048 RG8` map lenses (`political / control / uncaptured_wealth / grain_price / hydrology / ...`), enabling `< 0.3 ms` lens switching in `gl_compatibility`.
5. **Lazy per-tab JSON pull**: `#[func] fn v4_tab_snapshot(&self, tab: GString, site_id: i64) -> GString` accepting `"ledger" | "politics" | "market" | "diplomacy" | "works" | "contracts" | "node_detail" | "chronicle"` — only serializing the active drawer tab when opened/dirty.
6. **Eliminate `WorldMapV2` clone on `v2_causal_command` / `v2_causal_step`**: Wrap immutable topology/node-metadata in `Arc<WorldMapV2>` (wait: `RiverState` diversion switches edges on rare events — use `Arc::make_mut` copy-on-write so normal ticks/commands clone an 8-byte pointer instead of the entire 216-node graph!). And remove the duplicate `world.state_digest()` call at `world_bridge.rs:1001` (reuse one computed string).

---

## 3. Hardening Backlog Exact Locations & Fixes (`#1, #2, #3, #8` + Minor Notes)

| # | File & Exact Lines | Root Cause / Defect | Minimal Exact Fix |
|---|---|---|---|
| **#1** | `crates/civ-storage/src/save_v3.rs:683-687` | Redundant `else if quarter_bound == 0 && seq_u != 1` inside `query_cmd_log`. `lines 635-649` already enforce `MIN(seq) == Some(1)`, so `load_cmd_log_since(w, 0)` throws a false-positive error when `seq=1 @ q=0` and `seq=2 @ q=1`. | Delete lines `683-687`. Add unit test verifying `seq=1 @ q=0, seq=2 @ q=1` with `load_cmd_log_since(w, 0)`. |
| **#2** | `crates/civ-storage/src/save_v3.rs:414,466` | Direct SQLite tamper `raw_len = i64::MAX` passes `raw_len.saturating_add(1)` (`> isize::MAX`) to `zstd::bulk::decompress`, causing `capacity overflow` panic instead of `Err`. | Add `pub const MAX_CHECKPOINT_RAW_BYTES: usize = 64 * 1024 * 1024;` (64 MiB); reject `raw_len > MAX_CHECKPOINT_RAW_BYTES` before calling `decompress` in both `load_at` and `inspect_full`. |
| **#3a** | `crates/civ-storage/src/save_v3.rs:226-268` | `v3_checkpoints.sha256` hashes raw payload bytes without domain separation by `(world_id, quarter, raw_len)` (unlike `cmd_log_digest` at `:44-54`). | Add `checkpoint_digest(world_id, quarter, raw_payload)` with prefix `b"HTM-CKPT-V3.2\0"` (keep read-fallback or bump `SAVE_V3_SCHEMA_MINOR = 2` since Phase 1 bumps `CheckpointEnvelope.version` to `32`). Also wrap `fork_timeline` (`:364-371`) 3 writes in one SQLite transaction (`reviewer_p0_full_3` Minor #3). |
| **#3b** | `crates/civ-storage/src/save_v3.rs:635-687` (`[R6b-EDGE]`) | `load_cmd_log_from_quarter(w, 5)` / `load_cmd_log_since(w, 4)` can miss a deleted middle row `seq=2` if `seq=1 @ q=4` and `seq=3 @ q=6`. | Verify `seq` continuity on `SELECT seq FROM v3_cmd_log WHERE world_id=?1 ORDER BY seq ASC` (or check `COUNT(*) == MAX(seq)` when `MIN(seq) == 1` — single O(log N) query!). |
| **#3c** | `crates/civ-gdext/src/world_bridge.rs:1180-1212` (`[R3b-EDGE]`, `[R1f-EDGE]`) | (a) `q < head_q` is only rejected in `CheckpointSaveOutcome::Conflict`, not `Saved` (allows silently shadowed save behind `head_quarter`). (b) Saving a divergent `Q6` world when only `Q5` cp + `cmd_log` `seq=1..2` exist stamps `env.cmd_seq = 2`, bypassing uncheckpointed `cmd_log` entries. | Before `save_checkpoint_outcome`, reject `q < head_q` when `existing_head_quarter` is `Some(head_q)`. Also reject `Saved` when `cur_seq > 0` and latest checkpoint's `cmd_seq < cur_seq` with `q > latest_cp_q` unless explicitly saving a post-replay snapshot (i.e., advance checkpoint from current head or record `CmdLogRecord::Snapshot` so prior `cmd_log` entries cannot be orphaned). Polish error text at `:1329`. |
| **#8** | `crates/civ-gameplay-proto/src/causal_world.rs:1770,1860-1892,1895-1942` | `budget_remaining` is decremented eagerly in loop 1 (`:1875-1877`) before checking seller stock; if an earlier route in `routes_by_id` later hits `sent <= 0` or `seller_stock < sent` in loop 2 (`:1900-1915`), the buyer's reserved budget was never freed for later routes in the same quarter. | Pre-track `remaining_seller_stock: BTreeMap<(u64, StrategicGood), i64>` (cloned from `opening_stock`) in loop 1 **and** compute `cap_sent = affordable_sent.min(seller_avail)`, reserving only `invoice(cap_sent)` from `budget_remaining` and `cap_sent` from `remaining_seller_stock`. (Alternatively, only charge `budget_remaining` for actual allocated qty in a 2-pass loop.) |

*(Also tracked from predecessor backlog for other workers: `#4 tools/river_ci_client.py:55,281`, `#5 godot-pre/view/atlas.gd:277`, `#6 atlas.gd:130-134`, `#7 tools/convert_v3_models_to_glb.py:797`.)*

---

## 4. `tools/` Data Compiler & 5 CI Gates v1 Blueprint

### 4.1 Current Repo State
- `data/` directory does **NOT** exist yet (`ls: cannot access 'data'`).
- `tools/` has 37 scripts incl. `check_module_graph.py` (strictly enforces zero new Cargo dependencies in `civ-protocol`/`civ-core`/`civ-gameplay-proto` and no `rusqlite`/`zstd` in `civ-gdext`), `river_ci_client.py`, `convert_v3_models_to_glb.py`, `bake_map_reliefs.py`, `generate_v2_assets.py`.
- Python `3.12.16` with stdlib `tomllib`, `numpy 2.5.5`, `PIL 13.0.0` is installed locally; zero new Cargo crates allowed (`A10`).

### 4.2 `tools/compile_v4_data.py` (`tomllib` → Rust/JSON Tables)
- **Inputs**:
  - `data/registry/p0_items.toml` (128 Phase 0 items)
  - `data/registry/p1_items.toml` (296 Phase 1 items)
  - `data/china_216_topology.toml` (216 nodes, 9 regions + 4 corridors, edges, river-diversion states)
  - `data/china_goods.toml` (10 Chinese strategic goods, base prices, priority tiers)
  - `data/audio_bayin_manifest.toml` (《八音》 dual-deck stem definitions & LUFS targets)
  - `data/banned_terms.toml` (chronology anachronisms, Near-East terms, AI-slop clichés, competitor wall-breaking terms)
- **Outputs (deterministic sorted, SHA-256 stamped)**:
  - `crates/civ-gameplay-proto/src/generated_china_216.rs` (const arrays/slices — zero runtime TOML parse, zero new crates!)
  - `crates/civ-gameplay-proto/src/generated_goods_v4.rs`
  - `godot-pre/assets/data/china_216_meta.json` (lightweight metadata for client labels/hover)
  - `data/compiled/v4_registry.json` (validated master table fed into the 5 CI gates)
- **Strict `--check` mode**: CI runs `python3 -B tools/compile_v4_data.py --check` to verify committed generated files match TOML byte-for-byte.

### 4.3 Five Anti-Cheating CI Gates v1 (`tools/v4_ci_gates.py` + `tools/prose_slop_linter.py`)
1. **`G-UNIQ` (Pillar I Gameplay Items only — `1,560` full / `160` at P0+P1)**:
   - Compute SHA-256 over the canonicalized strongly-typed tuple **`(op_enum_id, tradeoff_enum_id, rule_target_id)`** (integers/enum variants ONLY — **never** free-text `tradeoff_tag`).
   - Enforce: `0` pure-scalar effects (`op_enum_id != ScalarOnly`), `0` Q0 initial-state padding items, **`0` tuple collisions (`0%`)**.
2. **`G-ENG` (Pillars II–IV Engineering/Visual/Audio/Algo Items — `560` full / `264` at P0+P1, phased)**:
   - Check ONLY rows where `phase <= current_phase && status == "implemented"` (rows with `phase > current_phase && status == "planned"` are excluded from current-phase count, preventing Phase 0/1 deadlock).
   - Every implemented item MUST point to an existing, non-stub repo artifact path (file exists, size > threshold, optional regex/symbol check) AND a concrete verification test/metric command.
3. **`G-CHRON` (Monotonic Era DAG + Anachronism Filter)**:
   - Build dependency DAG over `prereq_ids`; assert acyclic and `dep.era <= item.era` for every edge.
   - Scan `title_zh`, `desc_zh`, `cue_zh` against `data/banned_terms.toml`: block post-1 CE terms (`摊丁入亩/立宪议会/科举/马镫/火药/纸币/印刷/指南针/煤炭/石油/蒸汽/铁路`) and Near-East/template-leftover terms (`ziggurat/塔庙/苏美尔/乌鲁克/美索不达米亚/古埃及/法老`) unless marked on explicit `whitelist_replace` entries.
4. **`G-CONS` (Static Account Pair + Dynamic Rust Test Binding)**:
   - Every Pillar I item and `SIMALG` item must declare valid `source_account` and `sink_account` from closed enum set `{Granary, AidTransit, Freight, Estate, Treasury, Population, ArmyCohort, ResourceStock, TaxPool, ExternalLoss}` (no magic spawn/destroy).
   - Must bind `rust_test_fn` (verified present by `rg` in `crates/**/tests/` or `crates/**/src/`), proving `A1` zero-gram / zero-coin / zero-pop conservation.
5. **`G-DEAI` (Quantitative De-AI Check)**:
   - **Palette & PBR roughness**: scan `.glb` JSON chunks & material JSONs ensuring masonry/clay/wood roughness ∈ `[0.72, 0.96]`, lacquer ∈ `[0.34, 0.48]`, weathered bronze ∈ `[0.55, 0.80]`, emissive `<= 0.35`.
   - **`tools/prose_slop_linter.py`**: 3-stage scanner (AI cliché list like `赋能/闭环/痛点/维度/宛如/不禁/值得注意的是/史诗级`, fourth-wall/competitor terms like `Vic3/HoI4/Civ6/维多利亚/文明6/钢铁雄心`, sentence-length/number/noun density check for 史笔简牍体).
   - **Template N-gram deduplication**: compute character 3-gram Jaccard similarity across all `desc_zh` in same category; assert max pairwise **`Jaccard <= 0.65`**.
   - **Audio thresholds**: verify every entry in `audio_bayin_manifest.toml` (excluding frozen `valley_012/`) has `loop_seam_delta < 0.01`, true peak `<= -1.0 dBTP`, target LUFS `-16` (music) / `-20` (ambient) / `-18` (UI), mono flag for 3D spatial sources, zero `AudioStreamInteractive` references in `godot-pre/`.

### 4.4 Organizing the Exact `424` Phase 0 + Phase 1 Items (`128 + 296`)
Keep one TOML file per phase (`data/registry/p0_items.toml` and `data/registry/p1_items.toml`) with schema `[items]` fields: `id, phase, pillar, category, era, status, title_zh, desc_zh, op_enum_id, tradeoff_enum_id, rule_target_id, source_account, sink_account, prereq_ids, artifact_path, verify_check`.

| Pillar | Phase 0 (`128`) | Phase 1 (`296`) | Cum (`424`) | Concrete Category Breakdown |
|---|---:|---:|---:|---|
| **I · 玩法 (`gameplay`)** | `40` | `120` | **`160`** | P0: `FoodBook`/双联契/工程/政令修复(`40`). P1: `TECH(16)` + `LAW(12)` + `ECON(20)` + `BLDG(24)` + `DEL(12)` + `CULT(12)` + `EVT(12)` + `DIP(6)` + `MIL(6)` = `120` (all anchored to `216` China topology, 10 goods, river/wharf compacts, `[i64;20]` demographics, zero Era 2–6 bloat) |
| **II · 视听/3D/UI (`visual`)** | `28` | `96` | **`124`** | P0: `11+1` `.glb` (`liangzhu_jade_altar.glb`), `map_reliefs`, `export_presets`(`28`). P1: `MAP3D(32)` (`4096×2048 RG8`, dual 1D LUT, relative `R8G8` JFA, `flow_bathymetry_map`, 7-ring Clipmap, local 3D wharf) + `MATVFX(24)` (high-matte ORM, contact AO, shader warmup) + `ANIM(16)` (boats/kilns/bamboo slip/seal) + `UIUX(24)` (single drawer, `#EAE0C8`/`#1E1A16` 13.17:1, 65%/52% map) = `96` |
| **III · 声景 (`audio`)** | `12` | `36` | **`48`** | P0: audio node leak fix & smoke skip(`12`). P1: `MUS(16)` (dual-deck `AudioStreamSynchronized`, device-clock bar quantizer, 《八音》 Era 1–2 stems) + `SFX(20)` (Zeng Houyi dual-tone modal bianzhong, mono spatial river/wharf/kiln/seal SFX, LUFS mastering) = `36` |
| **IV · 算法/QA (`algo_qa`)** | `48` | `44` | **`92`** | P0: 8-phase conservation, `SaveVaultV3`, `state_digest_v2`, SSP/Johnson MCF, CI `WARNING:` gate, `--htm-smoke-fast`(`48`). P1: `SIMALG(16)` (`china_topo_216`, `MapKind`, `[i64;20]`, river-diversion state, budget-refund fix) + `PERF(14)` (`PackedByteArray` dirty bridge, `Arc<WorldMapV2>`, lazy tab pull, single digest) + `QAALG(14)` (`tomllib` compiler, `G-UNIQ/G-ENG/G-CHRON/G-CONS/G-DEAI` v1, `prose_slop_linter.py`, hardening `#1–#3,#8`) = `44` |
| **Total** | **`128`** | **`296`** | **`424`** | Zero duplicate IDs, zero pure-scalar padding, zero `planned` items counted as `implemented`. |

---

## 5. Exclusive File-Ownership Recommendations for Phase 1 Workers

| Worker | Exclusive File Ownership | Key Deliverables |
|---|---|---|
| **`worker_p1_rust_kernel`** | `crates/civ-gameplay-proto/src/{causal_world.rs,v2_mechanics.rs,world_gen_v2.rs,china_topo_216.rs,china_goods.rs,generated_china_216.rs,generated_goods_v4.rs,lib.rs}`, `crates/civ-gameplay-proto/tests/{p0_save_resume.rs,p1_china_216.rs}`, `crates/civ-storage/src/save_v3.rs`, `crates/civ-gdext/src/world_bridge.rs` | `[i64; 20]` age buckets, `MapKind::Legacy64 / China216`, `StrategyWorldV2::create_china_216`, `ChinaGood` 10 goods, hardening `#1,#2,#3a,#3b,#3c,#8`, `Arc<WorldMapV2>`, `PackedByteArray` dirty bridge + `v4_pull_lut_rgba` + `v4_tab_snapshot`, dedupe digest call |
| **`worker_p1_data_gates`** | `data/**`, `tools/{compile_v4_data.py,v4_ci_gates.py,prose_slop_linter.py,river_ci_client.py,convert_v3_models_to_glb.py}` | `tomllib` compiler generating `generated_*.rs` & `china_216_meta.json`, 424-item TOML registries (`p0_items.toml`, `p1_items.toml`), 5 CI gates v1, `prose_slop_linter.py`, backlog `#4` & `#7` |
| **`worker_p1_map_render`** | `godot-pre/view/**` (excl. audio), `godot-pre/assets/map_v4/**`, `godot-pre/shaders/**`, `godot-pre/preview.tscn` | `4096×2048 RG8` + dual 1D LUT, relative `R8G8` JFA, `flow_bathymetry_map`, 7-ring Clipmap, local 3D wharf diorama & shader warmup, single bamboo-slip UI (`#EAE0C8`/`#1E1A16`), backlog `#5` (`atlas.gd:277`) & optional `#6` |
| **`worker_p1_audio`** | `godot-pre/audio/**`, `godot-pre/assets/packs/bayin_audio/**`, `tools/generate_bayin_audio.py` | Dual-deck `AudioStreamSynchronized` + bar quantizer, CC0/PD + Zeng Houyi dual-tone modal bianzhong, mono 3D SFX, `-16/-20/-18 LUFS`, `<= -1.0 dBTP`, `loop_seam_delta < 0.01` (`valley_012/` frozen untouched!) |

**Hard constraint reminder**: `worker_p1_data_gates` writes `generated_china_216.rs` / `generated_goods_v4.rs` (coordinate exact handoff boundary before `worker_p1_rust_kernel` compiles them), and **nobody** may edit `crates/civ-core/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `godot-pre/assets/packs/valley_012/`, `Cargo.lock`, or add any new `#[allow]` / `HashMap` / `HashSet`.
