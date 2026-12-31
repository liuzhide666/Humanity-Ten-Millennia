# V3.2《河梁之约》Evidence Forensics Handoff Report (`explorer_v32_evidence_1`)

**Executive Summary**: Located and cryptographically verified `HTM_V3.2_River_Compact_Evidence.zip` (`56` files, `55/55` SHA-256 `OK`, `verify.py` byte-identical) alongside its exact Git anchor `origin/feat/river-live` (`734c0766`, local SHA-256 object store). Every quantitative fact across `site101.csv` (`1,200` rows), `phase_gaps.csv` (`112` rows = `28` AI river-relief transfers × `4` routes, each exactly `+992,000g` from `1,000,000g` minus `80 bps` river loss in `run_ai_quarter` before `food_book.start`), `import.log` (`84` OBJ MTL `Ka` warnings = `12` OBJ × `7` materials in `stage1_materials.mtl`), Rust/Godot test logs (`9 + 8 + 17` PASS), and `world_bridge.rs` save/resume gaps has been verified to exact file paths and line numbers; conversely, **no standalone V3.2 prose proposal document or screenshots exist on disk**, and all absences are reported explicitly without fabrication.

---

## 1. Observation

### 1.1 Artifact Inventory & Integrity (Filesystem & Git)

| Artifact | Exact Path / Reference | Size / Scope | Verification Status |
|---|---|---|---|
| **V3.2 Evidence Zip** | `/home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip` | `2,964,705` B compressed (`18,949,257` B uncompressed), `56` files | **VERIFIED**: `sha256sum -c SHA256SUMS.txt` = `55/55 OK` (`0` failed); `python3 verify.py` reproduced `check.txt` byte-identically and matched `site101.csv` & `phase_gaps.csv` SHA-256s |
| **Git Target Commit (`feat/river-live`)** | `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e` (Git tree `858c7aa71dd62b2f6729f3d6c2a6806547fc01d7644bcdadf9e1efcfd8464c2d`) | `30` files changed vs `main` (`4d23d1b`), `+2,797` / `-255` lines | **VERIFIED**: Present in local `.git` (SHA-256 object format); matches `zip/README.md:3` commit & tree hash verbatim |
| **Tested Native Bridge Binary** | Pre-existing Linux `libciv_gdext.so` (`SHA-256: 6665a7ce940083ad84690ffb9332ea024f16c90ab9e742ccb08434acabedd5e9`) | Reported in `zip/README.md:3` | **VERIFIED (Caveated)**: Not rebuilt from source (`offline-cargo.log` failed offline `serde` lookup) |
| **Prior Upload (NOT V3.2)** | `/home/antigravity/upload/873fe663-5030-4e7c-bcfb-04aad41be0cf/v2_comprehensive_closure_plan_and_prompts.md` | `60,686` B, Dec 26, 2026 | V2.0 closure plan only; unrelated to V3.2 |
| **Standalone V3.2《河梁之约》Proposal Doc** | *(Searched `/home/antigravity`, `/home/antigravity/upload`, `/tmp`, `main`, `734c0766`)* | **NOT FOUND ON DISK** | Absent as `.md`/`.pdf`/`.docx`/`.txt`; `zip/README.md:18` states *"正文来源页以计划文末为准。不随包分发第三方论文与美术"* |
| **Screenshots / Visual Captures** | *(Searched zip and filesystem)* | **NOT FOUND ON DISK** | `0` image files inside `HTM_V3.2_River_Compact_Evidence.zip` (`56` files are `.md`/`.txt`/`.log`/`.gd`/`.py`/`.csv`/`.tsv`) |

### 1.2 Complete File Manifest Inside `HTM_V3.2_River_Compact_Evidence.zip` (56 Files)

| Group | Files inside Zip | Count | Purpose & Observed Result |
|---|---|---:|---|
| Metadata & Checksums | `README.md`, `SHA256SUMS.txt`, `check.txt`, `verify.py` | 4 | Run protocol, SHA-256 manifest, deterministic audit script & stdout (`check.txt`) |
| 12-Seed 4-Route Logs (Q0–Q24) | `replica-600001..600012.log` (`12`), `confirm-600001..600012.log` (`12`) | 24 | Independent two-process runs (`4 routes × 25 quarters = 100 SEASON` rows/seed); byte-identical per seed (`replica == confirm`) |
| 12-Seed 3-Route Baseline Logs | `original-600001..600012.log` (`12`) | 12 | Initial 3-route runs (`75 SEASON` rows/seed); exact prefix match `raw[:75] == original` |
| Q0–Q8 Cross-Version Reference | `field.log`, `field2.log`, `reference-Q8.log` | 3 | `27 SEASON` rows match across all 3 (`SHA-256: 9008f488b7602b81e8757668b90d9c0922f5f093cef317353f5bd9c106a3eb71`); `field.log == field2.log` (`8988b837...`), `reference-Q8.log` omits the 2-line Godot startup banner |
| Derived CSV Tables | `site101.csv` (`1,200` data rows + header), `phase_gaps.csv` (`112` data rows + header) | 2 | Regenerated identically by `verify.py` |
| GDScript Probe Scripts | `study.gd` (3 routes, Q0–Q24), `rerun.gd` (4 routes, Q0–Q24), `field.gd` (3 routes, Q0–Q8), `live_map.gd` (17 UI/clock assertions) | 4 | Headless Godot `SceneTree` harnesses |
| Rust & Godot Gate Logs | `map_orders-0376c048003c9b1c.log` (`9/9 OK`), `river_live-1c8fa5daff0049f8.log` (`8/8 OK`), `live_map.log` (`17/17 PASS`) | 3 | Passing contract, river-works, and live-clock HUD verification |
| Negative / Diagnostic Logs | `import.log` (`804` lines, `84` MTL warnings, `0` errors), `godot.log` (`102` B, 65s timeout exit `124`), `offline-cargo.log` (`330` B, missing `serde` offline) | 3 | Honest runtime/asset/build boundary evidence |
| Literature & Engine Search Log | `search.tsv` (`68` search rounds: `35` cited URLs + `33` `未列入方案引文`) | 1 | External design, archaeology, economics, pathfinding/flow, and Godot 3D/audio research trail |

---

### 1.3 Pillar 1 — P0 Cross-Season Ledger & Save/Resume Root Cause (Exact Code Evidence)

1. **Zero Disk Save/Load/Resume for `StrategyWorldV2` (`734c0766:crates/civ-gdext/src/world_bridge.rs`)**:
   - `HtmWorld` struct (`world_bridge.rs:21-29`) holds both `worker: Option<Worker>` (legacy simulation) and `v2_causal: Option<StrategyWorldV2>` (64-node V2/V3 live strategy world).
   - `vault_start` / `vault_poll` (`world_bridge.rs:42-95`) ONLY freezes, saves, and restores `self.worker` via `crate::desktop_store`.
   - The `v2_causal_*` bridge surface exposes ONLY `v2_causal_open` (`:376`), `map_order_checks` (`:392`), `v2_causal_step` (`:413`), `works_checks` (`:435`), `v2_causal_command` (`:450`), `v2_static_catalog` (`:468`), `v2_stage1_catalog` (`:552`), and `v2_causal_preview` (`:558`). **No `v2_causal_save`, `v2_causal_load`, or `v2_causal_resume` method exists**, despite `StrategyWorldV2` already deriving `Serialize, Deserialize` (`causal_world.rs:256`).
   - UI (`godot-pre/view/v2_millennia_desk.gd:263, 507`) only provides `"重置世界"` (`open_world("2026120601")`), losing the entire live session on exit.
2. **Single-Quarter Overwritten `food_book` + Ephemeral GDScript Ledger**:
   - `causal_world.rs:1858-1872`: `self.food_book.insert(node.settlement_id, FoodBook { ... })` overwrites the map every quarter (only the single most recent quarter exists in Rust state; no multi-season history ring buffer).
   - `godot-pre/view/map_orders.gd:163-167, 613-614, 706-730`: The 32-season `recent` trade/treasury/pop ledger shown in `四时簿` and the 80-entry `audit` receipt log shown in `河谷纪事` are stored strictly in GDScript RAM, lost on reload or scene teardown.
3. **Incomplete `state_digest()` (`causal_world.rs:2199-2283`, corroborated by `zip/README.md:48`)**:
   - Verbatim from `zip/README.md:48`: *"旧 world digest 不覆盖所有内部字段，不能替代全量状态验证。"*
   - Verified in `causal_world.rs:2273-2281`: `self.works` and per-node `(granary_cap_g, line.efficiency_bps, army.org_bps)` are hashed **only** under `if !self.works.active.is_empty() || !self.works.finished.is_empty()`.
   - Completely excluded from `state_digest()`: `self.food_book`, `self.last_shipments`, `self.works.kilns` (when `active` and `finished` are empty), `p.active_event_id`, `p.focus`, `p.politics.active_law`/`law_tiers`, detailed `trade_routes`/`wars`/`diplomatic_plays` (only `.len()` is hashed), `n.line.active_pm_id`, `p.stage1.cooldowns`, and tariff rates.
4. **In-Session Draft Pause / Resume & Pending Event Blocking**:
   - `map_orders.gd:551-626`: `draft()` pauses the live clock and captures `resume_after = resume_after or running`; `commit()` resumes via `if resume and actor==old_actor and not player().active_event is Dictionary: start_clock(old_budget)` (`live_map.log`: `PASS draft suspends clock`, `PASS command confirmed and clock resumed`).
   - However, unresolved `active_event` permanently blocks clock auto-resume (`map_orders.gd:624, 742`). In `site101.csv` (`check.txt:2`), **`796` of `1,200` observations** across `10/12` seeds (`first pending per seed: [None, 5, 5, 2, None, 6, 13, 2, 5, 1, 11, 1]`) stay `player_event_pending = 1` because `study.gd`/`rerun.gd` invoke the bridge directly without resolving events (`zip/README.md:16`).

---

### 1.4 Pillar 2 — `+992,000g` Grain Relief Phase Attribution (Exact Formula & Proof)

- **Observed Anomaly (`zip/check.txt:16`, `zip/phase_gaps.csv`)**:
  - `Changes outside farming ledger: 112 [(('pre', 992000.0), 112)]`
  - `verify.py:23-25` checks three equations for every `q >= 1`:
    1. **Farming Ledger Identity** (`0` failures across `1,152` post-Q0 rows):
       `b['start'] + b['production'] - b['estate'] - b['eaten'] - b['spoiled'] == b['end']`
    2. **Post-Farming Gap** (`0` occurrences): `x['nodes'][0][3] - b['end'] == 0`
    3. **Pre-Farming Gap** (`112` occurrences, ALL exactly `+992,000.0g`): `b['start'] - rows[q-1]['nodes'][0][3] == +992,000`
  - Example verbatim trace (`confirm-600001.log`, Route 0, Site `101`):
    - Q14 (`公元前 5997 年秋`): `book.end = 35,631,751g`, `stock = 35,631,751g`
    - Q15 (`公元前 5997 年冬`): `book.start = 36,623,751g` -> `36,623,751 - 35,631,751 = +992,000g`!
- **Exact Root Cause & Arithmetic (`734c0766`)**:
  1. **Phase Ordering (`causal_world.rs:1755-1798`)**:
     - Line `1757`: `run_ai_quarter(self);` executes **BEFORE** the conservation bracket (`let wealth_before = self.total_grain_and_estate_g();` at line `1762`) AND **BEFORE** Step 3 agriculture (`let start = node.grain_stock_g;` at line `1798`).
  2. **AI Trigger Rule (`ai_empires.rs:300-314`)**:
     ```rust
     if world.quarter_index % 12 == (pid % 12)
         && avg_grain > 24_000_000
         && let Some(&peer) = world.polities.keys()
             .find(|&&other| other != pid && !world.are_at_war(pid, other))
     {
         let _ = world.apply_command_as(pid, CausalCommand::SendFamineRelief {
             peer_polity: peer, grain_g: 1_000_000,
         });
     }
     ```
     - Because `world.polities` is a `BTreeMap` (`pid = 1..6`), `.keys().find(...)` ALWAYS selects `peer = 1` (`西河盟邦`, capital Site `101`) first whenever non-warring!
  3. **River Transit Loss Formula (`causal_world.rs:892`, `v2_mechanics.rs:379, 387-391`)**:
     - `TransportMode::River.loss_bps() == 80` (`0.8%`; Land = `800 bps`, Rail = `30 bps`).
     - `loss = mul_bps(1_000_000, 80) = 1_000_000 * 80 / 10_000 = 8_000 g` (added to `total_transit_loss_g`).
     - `delivered = 1_000_000 - 8_000 = 992_000 g` (added to `nodes[&101].grain_stock_g`).
  4. **Exact Seed & Quarter Decomposition of All 112 Rows (`28` Unique Events × `4` Routes)**:
     - Cycle 1 (`quarter_index = 2..6`, Q3–Q7): all AI polities have `avg_grain` in `19.8M–21.4M <= 24M` -> `0` firings.
     - Cycle 2 (`quarter_index = 14..18`, Q15–Q19):
       - **Q15 (`quarter_index = 14`, `pid = 2` 中州王庭)**: fires in `9/12` seeds (all except `600002, 600003, 600009`, e.g. `600002` has `avg_grain = 23,520,844 <= 24M`).
       - **Q16 (`quarter_index = 15`, `pid = 3` 东川商盟)**: `0/12` seeds (`avg_grain = 23,663,885 <= 24M` in `600001`).
       - **Q17 (`quarter_index = 16`, `pid = 4` 南江书院)**: fires in `8/12` seeds (absent in `600007, 600008, 600010, 600012`, e.g. `600007` has `avg_grain = 22,254,056`).
       - **Q18 (`quarter_index = 17`, `pid = 5` 北原铁骑)**: fires in `11/12` seeds (absent only in `600005` where `avg_grain = 23,956,961`).
       - **Q19 (`quarter_index = 18`, `pid = 6` 沧海航城)**: `0/12` seeds (`avg_grain = 22,291,422 <= 24M` in `600001`).
     - Total unique `(seed, quarter)` events = `9 + 8 + 11 = 28`; identical across all 4 routes (`28 × 4 = 112` rows in `phase_gaps.csv`), confirming `zip/README.md:14` (*"112 行 pre 不代表 112 个独立事件"*).
     - The `4` unique trigger subsets across the `12` seeds — `[15,17,18]` (4 seeds), `[15,18]` (4 seeds), `[17,18]` (3 seeds), `[15,17]` (1 seed) — directly cause `distinct inventory triples` in `check.txt:6-14` to remain `1` through Q12 and split into exactly `4` by Q24!
  5. **Conservation Blind Spot**: Because `run_ai_quarter` runs BEFORE `wealth_before` (`causal_world.rs:1762`), AI relief's `8,000g` river loss and cross-polity transfer are **outside** the `step_quarter` `grain_err` bracket (`:2186-2188`), and `FoodBook` lacks external inflow/outflow columns (`map_orders.gd:716` only prints a disclaimer: *"结算口径从当季自主行动之后开始。后续命令可能改变现存量。"*).

---

### 1.5 Pillar 3 — Dual Wooden Tally & Ferry Capacity Competition (`双联木契与渡口运力竞争`)

- **Honest Absence Check**: **No V3.2 design document, state machine spec, or code for `双联木契` (Dual Wooden Tally) or explicit ferry-capacity slots exists on disk** (`git grep` for `木契` returns 0 hits in `main` and `734c0766`; `HTM_V3.2_River_Compact_Evidence.zip` contains no spec prose).
- **Verified Codebase & Evidence Precursors in `734c0766` + `zip/search.tsv`**:
  1. **Order-Independent Proportional Stock Splitting (`causal_world.rs:1608-1707`)**: `settle_routes()` groups active non-embargoed routes by `(from_polity, good)`, caps total allocation to opening `supply = total.min(g.stock.max(0))`, allocates via largest-remainder sorted by `(-(n % total), r.id)`, settles in `r.id` order, applies `TradeRoute::delivered_and_loss()`, and records `last_shipments`. Verified by `map_orders.rs:199-242` (`rival_routes_split_opening_stock_and_pay_once`: stock `9` split `[5, 4]`, order-invariant on reversed routes, zero-sum treasury).
  2. **Bilateral Delivery-Gated Work Order (`river_works.rs:69-75, 231-244`)**: `PLANS[5]` (`"渡市互保"`, cost `40` treasury, `10` timber, `4` corvee/season × `2` seasons, reward `trust_bps + 600`) stalls (`job.hold = "等待指定邦实际到货"`) unless `last_shipments` records `delivered > 0` from the named `peer` that quarter (`river_live.rs:86-123`).
  3. **Legacy Civic/Epoch Ferry Precursors**: `godot-pre/view/civic_docket.gd:27` (`"道路先于渡口"`), `chronicle_book.gd:68` (`"渡口争时"`), `epoch_model.gd:133, 285` (`"渡口失守，损粮 %d"`), and V3.0 Stage-1 actions (`v3_s1_group_b.rs:1504` `"修筑河埠石阶码头"`, `v3_s1_group_c.rs:2065` `"开辟河埠季节集市"`).
  4. **Cited Research Seeds in `zip/search.tsv`**: Round 3 (EU5 rivers/proximity/control), Round 6 (HoI4 supply hub bottlenecks), Round 12 (Met Museum Mesopotamian barley/emmer accounting tablets `327384`), Round 25 (Google OR-Tools Min-Cost Flow), Rounds 41 & 58 (OpenTTD `FlowMapper` / MCF linkgraph).

---

### 1.6 Pillar 4 — Local 3D River Wharf & 84 MTL Warning Governance (`局部三维河埠与 84 条 MTL 警告治理`)

- **Exact 84-Warning Root Cause (`zip/import.log`, `734c0766:godot-pre/assets/packs/v3_models/stage1_materials.mtl`)**:
  - `zip/import.log` (`804` lines, Godot `v4.7.2.stable.official.ed1daf0bf --headless --editor --import`) emits **exactly `84` warnings and `0` errors**:
    ```text
    WARNING: OBJ: Ambient light for material '<name>' is ignored in PBR
         at: _parse_material_library (editor/import/3d/resource_importer_obj.cpp:60)
    ```
  - **Exact `12 × 7 = 84` Matrix**:
    - **12 OBJ files** (`models_manifest.json`: schema `htm-v3-models-1`, `12,744` vertices, `4,248` triangles total), every one declaring `mtllib stage1_materials.mtl`:
      `copper_foundry.obj` (612V/204T), `irrigation_weir.obj` (432V/144T), `jade_altar_terrace.obj` (1,908V/636T), `neolithic_pit_hut.obj` (900V/300T), `palisade_tower.obj` (2,304V/768T), `pottery_kiln.obj` (1,170V/390T), `rammed_earth_wall.obj` (486V/162T), `reed_river_boat.obj` (972V/324T), `standing_stone_dial.obj` (774V/258T), `stilt_granary.obj` (1,098V/366T), `stone_quay_dock.obj` (1,386V/462T), `ziggurat_temple.obj` (702V/234T).
    - **7 materials in `stage1_materials.mtl`** (`lines 2–42`), each containing a legacy Phong `Ka` line ignored by Godot PBR:
      `rammed_earth` (`L3: Ka 0.22 0.18 0.13`), `terracotta` (`L9: Ka 0.24 0.12 0.08`), `stone` (`L15: Ka 0.18 0.18 0.17`), `timber` (`L21: Ka 0.16 0.11 0.07`), `thatch` (`L27: Ka 0.20 0.17 0.10`), `bronze` (`L33: Ka 0.22 0.17 0.08`), `jade_water` (`L39: Ka 0.10 0.20 0.18`).
  - **Clean Contrast**: All **19 `.glb` models** in `godot-pre/assets/packs/valley_012/models/` import in `import.log` with **`0` warnings**.
  - **Current 3D Viewer Implementation (`godot-pre/view/v3_model_gallery.gd`)**: Uses a `SubViewportContainer` + `SubViewport` (`UPDATE_WHEN_VISIBLE`, `MSAA_2X`, `GLES3`, `DirectionalLight3D` key + rim) and parses `.obj` text manually (`_parse_obj_mesh`, `:366`, reversing CCW->CW winding `:401`) rather than using Godot's `.obj` resource importer — yet Godot still runs `_parse_material_library` on all 12 OBJs during editor `--import`.
- **Honest Absence Check**: No standalone "局部三维河埠" scene spec, polygon/draw-call/FPS budget document, or 3D screenshot exists on disk (`zip/search.tsv` rounds 27–31, 59, 66 cite Godot `MultiMesh`, `Visibility Ranges / HLOD`, `glTF 2.0`, `Blender glTF ORM`, `Terrain3D`, and `SubViewport`).

---

### 1.7 Pillar 5 — Adversarial Acceptance Matrix & 4-Route Quantitative Study (`zip/check.txt`, `site101.csv`, Rust/Godot Logs)

#### A. 4-Route × 12-Seed × 25-Quarter Site-101 Quantitative Matrix (`site101.csv`, `check.txt`, `study.gd`/`rerun.gd`)

- **Routes Tested (Site `101`, `西河盟邦`, opening stock `22,000,000g`, cap `30,000,000g`, `has_pottery = false`, `soil_bps = 8500`, `loyalty_bps = 10000`, `pop = 300`, demand = `300 × 6,500 = 1,950,000g/q`)**:
  - **Route 0**: Baseline (no works).
  - **Route 1**: Q0 `榫卯试制` (`kind=0`: `32` money, `12` wood, `4` labor × `2`q -> finishes Q2) + Q2 `架空谷仓` (`kind=1`: `48` money, `22` wood, `7` labor × `3`q -> finishes Q5, `capacity_g: 30M -> 42M`, `has_pottery = true`).
  - **Route 2**: Q0 `轮作试田` (`kind=3`: `45` money, `8` wood, `5` labor × `3`q -> finishes Q3, `soil +1000 bps`, `salinity -500 bps`) + Q3 `乡社听讼` (`kind=2`: `28` money, `4` wood, `6` labor × `2`q -> finishes Q5, `loyalty +800 bps` [clamped at `10000`], `radicals -400 bps`).
  - **Route 3**: Q0 `轮作试田` (`kind=3`) ONLY.
- **Spoilage Law (`v2_mechanics.rs:326-334`, `causal_world.rs:1843-1855`)**:
  - Inside granary: `1200 bps/yr` (`300 bps/q` = `3%/q`) without pottery; `800 bps/yr` (`200 bps/q` = `2%/q`) with pottery; `150 bps/yr` with cold chain. Kiln firing (`2 Timber + 3 StoneClay` atomic) reduces inside spoilage by `25%` (`protected = inside_spoil / 4`).
  - Overflow above `granary_cap_g`: `625 bps/q` (`6.25%/q`).
- **Key Verified Metrics (`check.txt` + `site101.csv`)**:

| Quarter | R0 Stock (600001) | R1 Granary (600001) | R2 Rot+Hear (600001) | R3 Rot Only (600001) | R1 − R2 (g) | Distinct Triples (12 seeds) |
|---|---:|---:|---:|---:|---:|---:|
| **Q8** | `30,207,577` | `31,130,463` | `31,574,851` | `31,574,851` | `-444,388` | `1` |
| **Q10** | `32,117,270` | `33,828,457` | `33,899,610` | `33,899,610` | `-71,153` | `1` |
| **Q11 (Crossover 12/12)** | `32,914,074` | `35,063,942` | `34,885,581` | `34,885,581` | **`+178,361`** | `1` |
| **Q12** | `33,928,378` | `36,554,135` | `36,077,229` | `36,077,229` | `+476,906` | `1` |
| **Q24** | `44,791,316` | `52,877,264` | `48,381,057` | `48,381,057` | **`+4,496,207`** | `4` (4 relief subsets) |

- **Invariants Observed**:
  - `unmet` shortfall grams across all `1,200` rows: **`0`** (`Counter({('unmet', 0): 0, ('unmet', 1): 0, ('unmet', 2): 0, ('unmet', 3): 0})`).
  - First crossover where R1 (`榫卯+架空仓`) beats R2 (`轮作+听讼`): **Q11 on `12/12` seeds**; R1 stays strictly higher for all `Q11..Q24` (`12/12` every quarter; Q24 lead `+4,481,525g` to `+4,496,207g`).
  - R2 vs R3 end stock: **identical on `12/12` seeds for all `Q0..Q24`** (`乡社听讼` costs `28` treasury, `4` wood, `12` corvee with zero grain impact at Site `101` because initial `loyalty_bps == 10000` is already at ceiling).

#### B. Verified Adversarial Test & Probe Evidence Matrix (Inside Zip + `734c0766`)

| Gate / Log File | Suite / Harness | Cases Verified | Observed Outcome & Exact Threshold |
|---|---|---|---|
| `map_orders-0376c048003c9b1c.log` | `crates/civ-gameplay-proto/tests/map_orders.rs` | `9` Rust adversarial tests: `empty_supplier_cannot_mint_imports`, `empty_relief_is_not_a_diplomatic_gift`, `no_duplicate_contracts`, `third_parties_cannot_direct_wars_or_summon_fictitious_allies`, `event_requires_pending_instance`, `poor_builders_cannot_spend`, `rival_routes_split_opening_stock_and_pay_once`, `foreign_actions_are_atomic`, `all_540_checks_match_commit_and_cooldown` (`122` good checks, `53` foreign actions) | **PASS** (`9/9`, `0.04s`) |
| `river_live-1c8fa5daff0049f8.log` | `crates/civ-gameplay-proto/tests/river_live.rs` | `8` Rust live-works/ledger tests: `no_writes_on_exhaustion`, `reservation_and_cancel_are_not_free_refills`, `five_quarter_workshop_and_ledger_identity`, `kiln_uses_both_materials_or_neither_and_reduces_spoilage`, `trade_requires_actual_shipments_and_named_peer`, `army_and_tech_use_live_prerequisites`, `real_costs_progress_unlock_and_loss_of_control`, `guard_projects_and_replay_multiple_seeds` (`100`q × `3` seeds `[600001, 2026120601, 91]`) | **PASS** (`8/8`, `0.11s`) |
| `live_map.log` | `godot-pre/qa/live_map.gd` | `17` Godot headless UI/clock assertions (64 polygons, live market/ledger inspection, joinery draft pauses clock & never expires silently, confirm resumes clock, stale token ignored, legacy/close stops clock, 4-season cruise budget, search survives tick, engine frames advance clock) | **PASS** (`17/17`) |
| `verify.py` + `check.txt` | `study.gd`, `rerun.gd`, `field.gd` | `4×12×25 = 1,200` rows, dual-process determinism (`replica == confirm`), `original == raw[:75]`, Q0–Q8 `27`-row SHA-256 match, `pop_err == 0`, `grain_err_g == 0`, farming ledger identity, pre/post gap audit | **PASS** (with `112` `pre +992,000g` phase-gap findings & `796` pending-event flags logged) |
| `import.log` | Godot 4.7.2 `--headless --editor --import` | Full project reimport (`12` OBJ, `19` GLB, audio, scripts) | **WARN**: `84` OBJ MTL ambient-light warnings (`0` errors) |
| `godot.log` | Exported binary script launch (`zip/README.md:17`) | Direct script run against exported executable | **FAIL / TIMEOUT**: `65s` timeout, exit code `124`, no script pass evidence |
| `offline-cargo.log` | Offline `cargo --offline` build attempt | Workspace rebuild check | **FAIL (ENV)**: `no matching package named serde found` offline |
| `734c0766:tools/river_ci_client.py` | CI headless runner (`PROBES`, `BAD` regex) | `22` Godot probes (incl. `live_map`, `map_orders`, `map_layout` [4 resolutions × 64 nodes × 540 previews × 10 lenses], `v3_stage1_probe`) + `2,000`-quarter native export gate | Code verified in `734c0766` (not re-executed locally) |

---

## 2. Logic Chain

1. **Evidence Package Authenticity -> Engineering Baseline Anchor**: From Obs 1.1 (`55/55` SHA-256 OK, `verify.py` byte-identical, `README.md:3` matching Git commit `734c0766` & tree `858c7aa7`), the V3.2 evidence bundle is cryptographically intact and directly tests the `feat/river-live` codebase (`+30` files over `main` `4d23d1b`), NOT `main`. Therefore any V3.2->Feudal plan must rebase onto `feat/river-live` (`734c0766`) first.
2. **Pre-Bracket AI Relief -> `+992,000g` Phase Attribution & Conservation Gap**: From Obs 1.4 (`causal_world.rs:1757` runs `run_ai_quarter` before `wealth_before` at `:1762` and before `food_book.start` at `:1798`; `ai_empires.rs:300-314` triggers `SendFamineRelief(1_000_000)` to `peer = 1` on `q % 12 == pid % 12` when `avg_grain > 24M`; `v2_mechanics.rs:379,387-391` deducts `80 bps = 8,000g` leaving `+992,000g`), all `112` rows in `phase_gaps.csv` (`28` unique events across Q15/Q17/Q18 × `4` routes) are explained to the exact gram, AND this proves two structural P0 defects: (a) AI grain transfers/losses occur **outside** the `step_quarter` conservation bracket, and (b) `FoodBook` omits external pre/post-farming transfers.
3. **Missing `v2_causal` Persistence + Ephemeral UI Ledger + Partial Digest -> P0 Cross-Season Ledger & Resume Fix**: From Obs 1.3 (`world_bridge.rs` has no `v2_causal` save/load; `food_book` overwrites each quarter; `map_orders.gd` keeps `recent`/`audit` in RAM only; `state_digest()` omits `food_book`/`last_shipments`/`active_event_id`/`focus`/`law_tiers`/empty-works `kilns`), a real save/resume and cross-season audit trail cannot rely on the legacy `vault_start` or legacy `state_digest()`. It requires (a) moving cross-season ledger history + external transfer attribution into `StrategyWorldV2`, (b) adding full-state versioned persistence (`v2_causal_save`/`v2_causal_load` or SAVE V4 unified envelope) + full-state canonical digest, and (c) handling pending events cleanly on resume.
4. **Shared `stage1_materials.mtl` `Ka` Lines × 12 OBJs -> 84 MTL Warnings**: From Obs 1.6 (`import.log` = `84` identical warnings at `resource_importer_obj.cpp:60`; `stage1_materials.mtl` has `7` `Ka` lines; `12` OBJs include `mtllib stage1_materials.mtl`; `19` GLBs have `0` warnings), removing `Ka` from `stage1_materials.mtl` OR migrating the `12` OBJ assets to glTF 2.0 / `.glb` with PBR ORM materials eliminates all `84` import warnings deterministically and removes the need for `v3_model_gallery.gd`'s manual `_parse_obj_mesh` CCW->CW workaround.
5. **Absent Prose Proposal -> Honest Boundary for Planning**: From Obs 1.1, 1.5, 1.6, the V3.2《河梁之约》narrative proposal document itself is NOT on disk. Downstream planners (Wave 2 debaters & Wave 3 synthesizers) MUST ground hard facts in the verified `HTM_V3.2_River_Compact_Evidence.zip` + `734c0766` artifacts above and treat `双联木契与渡口运力竞争` and `局部三维河埠` as **architecture extensions designed in this planning cycle** on top of the verified precursors (`settle_routes` proportional splitting, `渡市互保`, `stone_quay_dock.obj` / `reed_river_boat.obj`, `SubViewport` + `glTF 2.0`), rather than citing nonexistent V3.2 spec files.

---

## 3. Caveats

1. **No Standalone V3.2 Proposal File on Disk**: Exhaustive read-only filesystem and Git searches found `HTM_V3.2_River_Compact_Evidence.zip` and `734c0766`, but **no standalone《河梁之约》proposal document or screenshots**. Any exact mechanics for `双联木契` (Dual Wooden Tally) or `局部三维河埠` FPS targets not present in the zip/repo were NOT fabricated here.
2. **Pre-Built Binary & Export Timeout Boundary**: Per `zip/README.md:3, 17`, the zip's Godot logs used a pre-existing Linux `libciv_gdext.so` (`SHA-256: 6665a7ce...`) without rebuilding from source (`offline-cargo.log` failed offline), and direct script execution on the exported binary timed out at `65s` (`godot.log`, exit `124`).
3. **Single-Site Observation Scope**: `site101.csv` and `phase_gaps.csv` audit Site `101` (`西河盟邦` capital) only over `Q0–Q24` without UI menu event resolution (`796/1,200` rows had `player_event_pending = 1`). `zip/check.txt:15` explicitly states: *"Independent data checks at site 101 only; no UI or rebuild claim."*
4. **Read-Only Non-Execution of Cargo/Godot**: Per strict read-only planning constraints, neither `cargo test` nor Godot headless probes were executed against the repository (only `verify.py` was re-executed in an isolated scratch copy outside the repo, which was subsequently deleted).

---

## 4. Conclusion

1. **Hard Engineering Ground Truth for V3.2->Feudal Planning (All 5 Pillars)**:
   - **Baseline**: Rebase/merge from `origin/feat/river-live` (`734c0766`, `+30` files over `main` `4d23d1b`) before building 6000 BCE–1 CE China expansion.
   - **P0-1 Cross-Season Ledger & Save/Resume**: Move the 32-season ledger + event/audit log from GDScript RAM (`map_orders.gd`) into `StrategyWorldV2`; add dedicated `v2_causal` atomic save/load/resume endpoints in `world_bridge.rs`; expand `state_digest()` (`causal_world.rs:2199-2283`) to cover `works` unconditionally, `food_book`, `last_shipments`, `active_event_id`, `focus`, `law_tiers`, `trade_routes`, `wars`, and `cooldowns`.
   - **P0-2 `+992,000g` Phase Attribution & Conservation Bracket**: Move `run_ai_quarter(self)` (`causal_world.rs:1757`) **inside** (or explicitly reconcile across) the conservation bracket accounting for `total_transit_loss_g`, and extend `FoodBook` with explicit pre/post-farming transfer columns (`relief_in_g`, `relief_out_g`, `command_delta_g`, `transit_loss_g`) so `prev.end + pre_transfers == curr.start` and `curr.end + post_transfers == next_map_stock` hold with `0` unattributed gaps across all 64+ nodes.
   - **P1 Dual Wooden Tally & Ferry Capacity Competition**: Design as a clean V3.2+ mechanic layer directly atop `causal_world.rs:1608-1707` (`settle_routes` deterministic largest-remainder splitting) and `river_works.rs` (`渡市互保`), adding per-ferry/wharf seasonal throughput caps and dual-tally (`契约双方各执半契`) settlement verification.
   - **P1 Local 3D River Wharf & 84 MTL Warning Governance**: Eliminate all `84` warnings by stripping `Ka` from `stage1_materials.mtl` (immediate P0 lint fix) and migrating the `12` OBJ assets (`12,744` V / `4,248` T) to `.glb` / glTF 2.0 ORM PBR matching the `19` warning-free `valley_012/*.glb` assets; build the local 3D river wharf (`SubViewport` / `MultiMesh` / `VisibilityRange` HLOD) atop `stone_quay_dock` and `reed_river_boat` with a `0`-warning import gate.
   - **P0 Adversarial Acceptance Matrix**: Formalize and extend the existing `9` `map_orders` + `8` `river_live` + `17` `live_map` + `1,200`-row multi-seed determinism checks + `22` `river_ci_client.py` probes with new P0 gates for (a) save/resume full-state round-trip identity, (b) `0` unattributed pre/post `phase_gaps`, (c) `0` `import.log` warnings, and (d) exported-binary non-timeout smoke proof (resolving `godot.log` exit `124`).

---

## 5. Verification Method

Any reviewer or auditor can independently reproduce every finding above read-only:

```bash
# 1. Extract zip ONLY into scratch outside git repo and verify SHA-256 + verify.py determinism
SCRATCH=/home/antigravity/.gemini/jetski/scratch/teamwork_tmp/audit_v32
mkdir -p "$SCRATCH"
unzip -qo /home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip -d "$SCRATCH"
(cd "$SCRATCH" && sha256sum -c SHA256SUMS.txt)
python3 "$SCRATCH/verify.py" | diff -u "$SCRATCH/check.txt" -
grep -c "WARNING: OBJ: Ambient light for material" "$SCRATCH/import.log"   # expects 84
wc -l "$SCRATCH/phase_gaps.csv" "$SCRATCH/site101.csv"                     # expects 113 (112 rows) & 1201 (1200 rows)
rm -rf "$SCRATCH"

# 2. Verify exact code citations in feat/river-live (734c0766) read-only
REV=734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e
git -C /home/antigravity/liuzhide666/Humanity-Ten-Millennia show $REV:crates/civ-gameplay-proto/src/causal_world.rs | nl -ba | sed -n '887,912p;1755,1800p;1843,1875p;2270,2285p'
git -C /home/antigravity/liuzhide666/Humanity-Ten-Millennia show $REV:crates/civ-gameplay-proto/src/ai_empires.rs | nl -ba | sed -n '299,315p'
git -C /home/antigravity/liuzhide666/Humanity-Ten-Millennia show $REV:crates/civ-gameplay-proto/src/v2_mechanics.rs | nl -ba | sed -n '326,335p;373,392p'
git -C /home/antigravity/liuzhide666/Humanity-Ten-Millennia show $REV:godot-pre/assets/packs/v3_models/stage1_materials.mtl | nl -ba
git -C /home/antigravity/liuzhide666/Humanity-Ten-Millennia status --short
```

**Invalidation Conditions**: Findings would require revision if (a) the user later uploads the standalone V3.2《河梁之约》prose proposal document or screenshots, or (b) `origin/feat/river-live` advances past `734c0766`.
