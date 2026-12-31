# Step 0 Survey Handoff — Rust Kernel Phase 0 Blueprint (`explorer_p0_rust_kernel_1`)

> **Executive Summary**: At target commit `734c0766` (`origin/feat/river-live`, V3.1 dev.2「四时百工」), the Rust workspace comprises **8 crates, 101 `.rs` files, 41,865 LOC, and 205 `#[test]` functions**. Every Phase 0 defect cited in prior forensics is directly confirmed verbatim in `734c0766`, AND three critical additional findings surfaced: (1) workspace `#[allow]` count is **2** (not 0 — one in frozen `civ-core/src/ziggurat.rs:3`, one in `civ-gameplay-proto/src/ai_planner.rs:331`) and `HashSet` appears **2** times (`civ-core/src/recording.rs:381`, `civ-protocol/src/model.rs:458`); (2) `START_YEAR = -8_000` is mirrored in `godot-pre/view/time_scale_control.gd:5`, and changing it to `-6_000` cleanly aligns `Q24,000` to `公元 1 年 · 春` with zero off-by-one — while shifting `EpochId::from_year(-6000)` to `E02PotterySettlement` and requiring updates to `v2.rs:408-454`; (3) `ResolveEvent` (`causal_world.rs:1183-1222`) silently drops `choice.grain_t`, and focus completion (`causal_world.rs:1894-1909`) silently drops `reward.grain_t`, `reward.mapi_bps`, and `reward.army_org_bps`.

---

## 1. Observation

### 1.1 Workspace Layout at `734c0766` (8 Crates, Frozen Boundaries)

Verified via `git ls-tree -r --name-only 734c0766 crates/` and `git show 734c0766:Cargo.toml` + `git show 734c0766:tools/check_module_graph.py`.
- Toolchain: `edition = "2024"`, `rust-version = "1.100"`, `resolver = "3"`, `[profile.release] overflow-checks = true`.
- Workspace members: `civ-protocol`, `civ-math`, `civ-core`, `civ-gameplay-proto`, `civ-headless`, `civ-gdext`, `civ-lab`, `civ-storage` (`exclude = ["rust", "rust-bridge"]`).

| Crate | `.rs` Files | LOC | `#[test]` | Local Deps (`check_module_graph.py`) | Frozen Status |
| :--- | ---: | ---: | ---: | :--- | :--- |
| **`civ-protocol`** | 9 | 1,729 | 12 | *(none)* | Partially frozen (`model.rs`, `numeric.rs`, `command.rs`, `authority.rs`, `render.rs`, `workload.rs`); `v2.rs` holds `START_YEAR` & `EpochId` |
| **`civ-math`** | 7 | 391 | 4 | *(none)* | **FROZEN** (deterministic `exp` / `log1p`) |
| **`civ-core`** | 22 | 5,910 | 50 | `civ-protocol`, `civ-math` | **FROZEN** (`Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`, `MillenniaV20` in `millennia.rs`, `world.rs`, `ziggurat.rs`, `recording.rs`) |
| **`civ-gameplay-proto`** | 47 | 29,619 | 107 | `civ-core`, `civ-protocol` | **ACTIVE** Phase 0–4 simulation kernel (`causal_world.rs`, `ai_empires.rs`, `v2_mechanics.rs`, `river_works.rs`, etc.); forbidden deps: `godot`, `rusqlite`, `zstd`, `civ-probe` |
| **`civ-storage`** | 9 | 2,281 | 30 | `civ-protocol` | `vault.rs` (596 LOC) + `frame.rs` + `location.rs` = **FROZEN `SAVE V2`**; `save_v3.rs` (379 LOC, 2 tests) = **ACTIVE** Phase 0 extension target |
| **`civ-lab`** | 2 | 197 | 2 | `civ-core`, `civ-protocol` | Audit harness (`millennia_audit.rs`) |
| **`civ-headless`** | 2 | 536 | 0 | `civ-core`, `civ-protocol`, `civ-storage`, `civ-lab` | CLI binaries (`civ-headless`, `civ-vault`) |
| **`civ-gdext`** | 3 | 1,202 | 0 | `civ-core`, `civ-gameplay-proto`, `civ-protocol`, `civ-storage` | **ACTIVE** bridge (`world_bridge.rs` 984 LOC); forbidden deps: `rusqlite`, `zstd`, `zstd-sys` |
| **Total** | **101** | **41,865** | **205** | Strictly enforced by `tools/check_module_graph.py` | `civ-core` + `civ-math` + `SAVE V2` untouched |

*Discrepancy note vs prior forensics*: `explorer_repo_forensics_1` reported 106 files / 42,243 LOC; direct enumeration of `734c0766:crates/` yields **101 `.rs` files / 41,865 LOC / 205 `#[test]`** (matching the 205 test total exactly; the extra 5 files / 378 LOC were likely outside `crates/` or in `rust/`/`rust-bridge/`).

### 1.2 Static Lint & Determinism Audit (`#[allow]`, `HashMap`/`HashSet`) at `734c0766`

Verified directly via Python scan over all 101 `.rs` files in `734c0766:crates/`:
- **`#[allow]` / `#![allow]` hits (2 total)**:
  1. `crates/civ-core/src/ziggurat.rs:3`: `#![allow(clippy::excessive_precision)]` *(FROZEN `civ-core` — do NOT edit)*
  2. `crates/civ-gameplay-proto/src/ai_planner.rs:331`: `#[allow(clippy::too_many_arguments)]` *(pre-existing in non-frozen crate; do not add any new `#[allow]`)*
- **`HashMap` / `HashSet` hits (3 code hits + 1 doc comment)**:
  1. `crates/civ-core/src/recording.rs:381`: `let mut stack: Vec<std::collections::HashSet<String>> = Vec::new();` *(FROZEN `civ-core` — do NOT edit)*
  2. `crates/civ-protocol/src/model.rs:3` & `:458`: `use std::collections::{BTreeMap, HashSet};` / `let mut ids = HashSet::with_capacity(...)` *(pre-existing frozen protocol validator; do not add any new `HashMap`/`HashSet`)*
  3. `crates/civ-gameplay-proto/src/v2_mechanics.rs:4`: doc comment `//! Zero HashMap, zero #[allow]...`
- **`Cargo.toml` lints**: No `[workspace.lints]` section exists; CI enforces `cargo clippy --workspace --locked --release --all-targets -- -D warnings`.

### 1.3 Exact Code & Line Numbers for Every Phase 0 Rust Fix Target (`734c0766`)

#### A. `crates/civ-gameplay-proto/src/causal_world.rs` (2,520 LOC, 5 tests)
- **`StrategyWorldV2` struct (`:256-293`)**:
  - `works: crate::river_works::Works` (`:259`, `#[serde(default)]`)
  - `food_book: BTreeMap<u64, crate::river_works::FoodBook>` (`:261`, `#[serde(default)]`) — single-quarter map overwritten each step!
  - `last_shipments: BTreeMap<u64, Shipment>` (`:280`, `#[serde(default)]`) — `Shipment { sent, delivered, lost, paid, duty }` (`:248-254`)
  - `stage1_grain_net_g: i128` (`:289`, `#[serde(default)]`) — updated only by `ExecuteStage1Action` (`:1254`)
  - `total_transit_loss_g: i64` (`:284`), `total_war_casualties: i64` (`:285`), `polities: BTreeMap<u64, PolityState>` (`:270`)
- **`NodeCausalState` struct (`:204-231`)**:
  - `age_quarters: [i64; 400]` (`:209`, `#[serde(with = "age_serde")]`; initialized at `:301-302`; summed in `total_pop()` at `:236`). Note: `age_quarters` is NOT compacted to `[i64; 20]` until Phase 1 per Master Plan §VIII.
- **`ToggleKiln` (`:655-668`)**: Mutates `self.works.kilns: BTreeSet<(u64, u64)>` (`remove`/`insert`); requires `finished.contains(&(actor, settlement_id, 6))` and `active_pm_id == 2`. Also removed on ownership change at `:1509`.
- **`EstablishTradeRoute` (`:840-858`)**: Creates polity-level `TradeRoute` with hardcoded `volume: 25` (`:854`), `mode: TransportMode::River` (`:855`).
- **`SendFamineRelief` (`:873-912`)**:
  - Calls `apply_transit_loss(grain_g, TransportMode::River)` (`:892`).
  - Deducts `grain_g` from `nodes[&cap_id].grain_stock_g` (`:904`), adds `delivered` to `nodes[&peer_id].grain_stock_g` (`:905`), adds `loss` to `self.total_transit_loss_g` (`:906`).
  - **No `FoodBook` / voucher entry recorded anywhere.**
- **`ResolveEvent` (`:1183-1222`)**:
  - Applies `choice.treasury`, `legitimacy_bps`, `unity_bps`, `radicals_bps`, `era_score`, `civic_points += 4`, clears `active_event_id` (`:1197-1205`), plus `canal_capital` & `upgrade_capital_road` (`:1208-1214`).
  - **CONFIRMED DROP**: `choice.grain_t` (present on `EventChoice` in `events_epochs_civ.rs`, e.g., lines `653, 673, 717, 729, 761, 773, 817`) is **never read or applied**.
- **`settle_routes()` (`:1608-1707`)**:
  - Clears `self.last_shipments` (`:1609`), groups active non-embargoed routes by `(from_polity, good)` (`:1616-1628`), allocates opening `supply = total.min(g.stock.max(0))` via Hamilton largest-remainder sorted by `(-(n % total), r.id)` (`:1638-1652`), settles in `r.id` order (`:1654-1706`).
  - **Deficiency**: Buyer insolvency (`cash[&to] < paid` at `:1677`) is checked *after* stock reservation, meaning an insolvent buyer can reserve opening stock that then gets skipped without reallocation to solvent buyers!
  - Also has zero topology/edge routing and zero ferry/wharf capacity caps.
- **`step_quarter()` (`:1755-2196`)**:
  - `:1757`: `run_ai_quarter(self);` — **executes BEFORE conservation bracket!**
  - `:1760-1765`: `pop_before`, `cas_before`, `wealth_before = self.total_grain_and_estate_g()`, `produced_total`, `consumed_total`, `spoiled_total`.
  - `:1791`: `let fired = self.fire_kilns();`
  - `:1793-1875`: Per-node loop captures `start = node.grain_stock_g` (`:1798`), runs soil/harvest/tax-leakage (`:1799-1836`), consumption (`:1838-1841`), spoilage minus kiln `protected` (`:1843-1856`), overwrites `self.food_book.insert(node.settlement_id, FoodBook { ... })` (`:1858-1872`), calls `node.army.tick_supply()` (`:1873`).
  - `:1877`: `self.settle_routes();`
  - `:1878`: `self.settle_works();`
  - `:1893-1909`: `p.focus.tick_quarter()` reward block applies `treasury`, `legitimacy_bps`, `unity_bps`, `era_score`, `timber`, `iron`, `coal` (`:1895-1908`) and `canal_capital`, `upgrade_roads`, `fort_frontier` (`:1926-1941`). **CONFIRMED DROP**: `FocusReward` (`focus_tree_hoi4.rs:40-54`) defines `grain_t` (`:41`), `mapi_bps` (`:46`), and `army_org_bps` (`:47`), none of which are applied!
  - `:1967, :2148, :2157`: Hardcoded `self.polities.len() < 12` cap.
  - `:2032`: Hardcoded `river_crossing: false` in battle context!
  - `:350`: `supplied: true` initialized on `ArmyCohort`; nowhere in `causal_world.rs` is `army.supplied` ever recomputed from logistics/grain/river crossing before `node.army.tick_supply()` (`:1873`)!
  - `:2175-2177`: `self.quarter_index += 1; let (year, _) = calendar_year_season(self.quarter_index); self.epoch = EpochId::from_year(year);`
  - `:2182-2195`: Conservation check: `grain_err = (wealth_after - (wealth_before + produced_total - consumed_total - spoiled_total)) as i64`. Notice it ignores `total_transit_loss_g` delta and `stage1_grain_net_g` delta (which are only bypassed today because `run_ai_quarter` runs *outside* the bracket!).
- **`state_digest()` (`:2199-2283`)**:
  - Prefix `"HTM-V3.0-STAGE1|..."`.
  - **Omitted fields**: `self.food_book`, `self.last_shipments`, `self.works.kilns` (when `active` and `finished` are both empty — `:2273` gates the entire `RIVER1` block!), `p.active_event_id`, `p.focus`, `p.politics.active_law`/`law_tiers`, `p.stage1.cooldowns`, detailed `trade_routes` (only `.len()`), `wars` (only `.len()`), `diplomatic_plays` (only `.len()`), `n.line.active_pm_id`, `age_quarters` (only `total_population()` is hashed), and market `tariff_bps`!

#### B. `crates/civ-gameplay-proto/src/ai_empires.rs` (384 LOC)
- Lines `:300-314`:
  ```rust
  if world.quarter_index % 12 == (pid % 12)
      && avg_grain > 24_000_000
      && let Some(&peer) = world
          .polities
          .keys()
          .find(|&&other| other != pid && !world.are_at_war(pid, other))
  {
      let _ = world.apply_command_as(
          pid,
          CausalCommand::SendFamineRelief {
              peer_polity: peer,
              grain_g: 1_000_000,
          },
      );
  }
  ```
- Because `world.polities` is a `BTreeMap<u64, PolityState>`, `.keys()` always yields `1` (`西河盟邦`, capital `Site 101`) first for AI polities `2..=6` whenever not at war. `1,000,000 g` minus `80 bps` river loss (`8,000 g`) = **`+992,000 g`** silently injected into `Site 101` before `wealth_before` (`:1762`) and `food_book.start` (`:1798`).

#### C. `crates/civ-gameplay-proto/src/v2_mechanics.rs` (848 LOC, 4 tests)
- `TransportMode::loss_bps` (`:376-383`): `Land => 800`, `River => 80`, `Rail => 30`.
- `apply_transit_loss(cargo_g: i64, mode: TransportMode) -> (i64, i64)` (`:387-391`): `loss = mul_bps(cargo_g.max(0), mode.loss_bps()); (cargo_g.max(0) - loss, loss)`. Exact gram conservation (`delivered + loss == cargo_g`).
- `pottery_spoilage_rate_bps` (`:326-334`): `150` (cold chain), `800` (pottery), `1200` (none).
- `collect_tax_with_estate_leakage` (`:459-464`): exact gram conservation (`state_g + estate_g == gross_g`).
- `ArmyCohort` (`:674-755`): `supplied: bool` (`:678`), `tick_supply` (`:748-754`): `-3500 bps` when `!supplied`, `+1200 bps` when `supplied`.

#### D. `crates/civ-gameplay-proto/src/river_works.rs` (299 LOC)
- `PLANS: [Plan; 7]` (`:34-84`); `PLANS[5]` (`:68-75`) is `"渡市互保"` (`cost: 40, wood: 10, labor: 4, seasons: 2`).
- `Job { site, kind, done, peer, hold, since }` (`:86-93`).
- `Works { kilns: BTreeSet<(u64, u64)>, active: BTreeMap<u64, Job>, finished: BTreeSet<(u64, u64, u8)> }` (`:95-100`).
- `FoodBook { protected, kiln, quarter, start, production, estate, demand, eaten, spoiled, end }` (`:102-113`).
- `fire_kilns` (`:116-139`): reserves `2 Timber + 3 StoneClay` atomically in site-ID order.
- `settle_works` (`:215-298`): checks `last_shipments.get(&r.id).is_some_and(|s| s.delivered > 0)` for `kind == 5` (`渡市互保`, `:232-244`).
- Tests live in `crates/civ-gameplay-proto/tests/river_live.rs` (`8` tests). Note `:77-80` asserts the old 5-term formula `b.start + b.production - b.estate - b.eaten - b.spoiled == b.end`.

#### E. `crates/civ-storage/src/save_v3.rs` (379 LOC, 2 tests) & `SAVE V2` Isolation
- `SAVE_V3_SCHEMA_VERSION: u32 = 3` (`:15`).
- `SaveVaultV3::open(path: &Path)` (`:40-77`): SQLite WAL + `synchronous=FULL` + `foreign_keys=ON` + `PRAGMA user_version=3`.
  - Tables: `v3_meta (world_id, head_quarter, parent_world_id, parent_quarter, updated_at)`, `v3_checkpoints (world_id, quarter, sha256, raw_len, payload)` (Zstd level 3, immutable SHA-256 enforced at `:102-107`), `v3_pinned_refs (world_id, quarter, label)`.
- Methods: `save_checkpoint` (`:81`), `record_head_quarter` (`:132`), `pin_anchor` (`:144`), `fork_timeline` (`:155`), `load_latest` (`:175`), `load_at` (`:187`), `inspect_full` (`:223`), `prune_unpinned` (`:266`).
- **Why zero production callers**: `crates/civ-gdext/src/desktop_store.rs:6-9` imports only `civ_storage::vault::{Kind, Vault}` (`SAVE V2` for `civ_core::recording::RecordedWorld`), and `crates/civ-headless/src/bin/civ-vault.rs` uses `SAVE V2` only. Nothing in `civ-gdext` calls `SaveVaultV3` yet!
- **`SAVE V2` preservation**: Keep `crates/civ-storage/src/vault.rs`, `frame.rs`, `location.rs`, and `desktop_store.rs` `Request::{List,Load,Save}` completely untouched. Add `SaveVaultV3` calls via a separate DB file (e.g. `strategy_v3.sqlite`) and separate methods in `civ-storage::save_v3` + `civ-gdext`.

#### F. `crates/civ-protocol/src/v2.rs` (457 LOC, 4 tests) — `START_YEAR = -8_000` Audit
Every reference to `START_YEAR` / `-8000` / `8000 BCE` across the repo (`734c0766`):
1. `crates/civ-protocol/src/v2.rs:2` (doc comment), `:11` (`pub const START_YEAR: i32 = -8_000;`), `:101` (doc comment), `:150` (`E01NeolithicDawn => -8000`), `:306` (`V2WorldConfig::default()`), `:336` (`let raw_year = START_YEAR + (quarter_index / 4) as i32;`).
2. `crates/civ-protocol/src/v2.rs:408, 412, 416, 420, 424, 449, 454` (unit tests: `"公元前 8000 年 · 春"`, `"公元前 8000 年 · 冬"`, `"公元前 7999 年 · 岁次"`, `32_000 -> "公元 1 年 · 春"`, `39_996 -> "公元 2000 年 · 岁次"`, `EpochId::ALL[0].start_year() == -8000`, `EpochId::from_year(-8000)`).
3. `godot-pre/view/time_scale_control.gd:5` (`const START_YEAR := -8000`) & `:36` (`var raw_year := START_YEAR + int(quarter_index / 4)`).
4. **Frozen `civ-core` safety check**: `crates/civ-core/src/millennia.rs:17, 133, 582` calls `format_calendar_zh(...)` strictly for display labels; NO test or constant in `crates/civ-core/` asserts `-8000` or `公元前 8000`.
5. **Exact Off-by-One Verification for `START_YEAR = -6_000`**:
   - Formula (`v2.rs:335-344`): `raw_year = -6_000 + (quarter_index / 4) as i32; year = if raw_year >= 0 { raw_year + 1 } else { raw_year }; season = (quarter_index % 4) as usize;`
   - `Q0` → `raw_year = -6000` → **`(-6000, 0)` = `公元前 6000 年 · 春`** ✅
   - `Q3` → `raw_year = -6000` → **`(-6000, 3)` = `公元前 6000 年 · 冬`** ✅
   - `Q4` → `raw_year = -5999` → **`(-5999, 0)` = `公元前 5999 年 · 春`** ✅
   - `Q23,996` → `raw_year = -1` → **`(-1, 0)` = `公元前 1 年 · 春`** ✅
   - `Q23,999` → `raw_year = -1` → **`(-1, 3)` = `公元前 1 年 · 冬`** ✅
   - `Q24,000` → `raw_year = 0 >= 0` → `year = 1` → **`(1, 0)` = `公元 1 年 · 春`** ✅ (EXACT match with `v3_stage1_catalog.rs:68-73`: `6000 - 24000/4 = 0 -> 1 - 0 = 1` → `"公元 1 年春"`!)
   - **Important side-effect**: At `Q0`, `EpochId::from_year(-6000)` returns `EpochId::E02PotterySettlement` (`-6000..=-4501`, index `1`), NOT `E01NeolithicDawn` (`..=-6001`, index `0`)! Decide explicitly whether to keep `EpochId` ranges unchanged (`E01` becomes pre-start) or adjust `EpochId::from_year` when updating `v2.rs`.

#### G. `crates/civ-gdext/src/world_bridge.rs` (984 LOC) & `map_orders.gd`
- `HtmWorld` (`:21-29`) holds `worker: Option<Worker>` and `v2_causal: Option<StrategyWorldV2>`.
- Full `world.clone()` callsites:
  - `v2_causal_step` (`:421`: `let mut staged = world.clone();`)
  - `v2_causal_command` (`:458`: `let mut candidate = world.clone();`)
  - `StrategyWorldV2::preview_fork` (`causal_world.rs:2287`: `let mut copy = self.clone();`)
- `causal_snapshot_json` (`:871-925`) serializes `"food_book": world.food_book` (`:921`), `"works": world.works` (`:919`), `"digest": world.state_digest()` (`:911`), `"shipment": world.last_shipments.get(&r.id)` (`:879`).
- **Module-graph-clean `v3_cmd_log` `&[u8]` wiring**: `civ-gdext` already depends on BOTH `civ-gameplay-proto` and `civ-storage` (verified in `check_module_graph.py`), while `civ-gameplay-proto` is forbidden from depending on `rusqlite`/`zstd`. Therefore, `civ-gameplay-proto` exposes pure `encode_cmd_log_entry` / `decode_cmd_log` (or `serde_json::to_vec` / `Vec<u8>`) returning/accepting `&[u8]`, and `civ-gdext` passes `&[u8]` directly into `civ_storage::save_v3::SaveVaultV3::append_cmd_log(..., payload: &[u8])` and `save_checkpoint(..., payload: &[u8])`. Zero new dependencies, zero `check_module_graph.py` violations!
- **GDScript `food_book` consumers**: `godot-pre/view/map_orders.gd:709-716` (reads `kiln`, `protected`, `quarter`, `start`, `production`, `estate`, `eaten`, `demand`, `spoiled`, `end`), `godot-pre/view/v2_continent_map.gd:82-83` (reads `kiln`), `godot-pre/qa/live_map.gd:25` (checks `desk.snap.food_book.size() == 64`).

#### H. Phase 1–4 Inventory Notes (`v3_stage1_catalog.rs` & `politics_vic3.rs` — do NOT rewrite in Phase 0)
- `v3_stage1_catalog.rs` (329 LOC, 1 test): Aggregates 4 groups `v3_s1_group_a..d.rs` (**135 actions each = 540 total**), linear `find_stage1_action` scan (`:38-40`), `STAGE1_CHRONOLOGY_NOTE_ZH` (`:13-18`) explicitly forbids `分封采邑、骑士庄园、科举` globally; `stage1_calendar_zh` (`:60-74`) already starts at 6000 BCE. Near-East anachronism scan in `v3_s1_group_a..d.rs` finds 3 direct hits (plus broader terms audited in master plan).
- `politics_vic3.rs` (516 LOC, 2 tests): 8 `LawSlot`s × 3 tiers (`:14-67`), 5 `StratumKind`s (`:70-78`). Verified post-1 CE anachronisms: `立宪议会政体` (`:44`), `摊丁入亩法` (`:49`), `常备募兵制` (`:58`), `官学科举` (`:61`).

---

## 2. Logic Chain

1. **Exact Root Cause of `+992,000 g` Cross-Season Gap** (`causal_world.rs:1757, 1762, 1798` + `ai_empires.rs:300-314` + `v2_mechanics.rs:379, 387-391`): Because `run_ai_quarter` fires before `wealth_before` and `food_book.start`, AI polities `2..=6` with `avg_grain > 24,000,000` transfer `1,000,000 g` to the first `BTreeMap` non-war key (`1` / `Site 101`), losing `80 bps = 8,000 g` in river transit and silently crediting `+992,000 g` outside both the conservation bracket and `FoodBook`. Moving `run_ai_quarter` inside the bracket + adding explicit `aid_in` / `aid_out` / `transit_loss` phases + recording `TransferVoucher` receipts closes the gap to `0 g` before changing AI recipient selection.
2. **Exact Persistence Architecture** (`save_v3.rs:40-289` + `check_module_graph.py` + `world_bridge.rs:21-29`): `SaveVaultV3` already implements immutable SHA-256 + Zstd WAL checkpoints but lacks a command-log table for intra-checkpoint deltas (400-quarter intervals). Extending `save_v3.rs` to schema V3.1 with `v3_cmd_log` (and keeping `SAVE V2` untouched) lets `civ-gdext` persist both `StrategyWorldV2` checkpoints and player commands/in-transit contracts/32-quarter `FoodBook` ring via `&[u8]` without altering any crate dependency edge.
3. **Exact Digest Blind Spot** (`causal_world.rs:2199-2283`): `state_digest()` omits `food_book`, `last_shipments`, standalone `works.kilns`, `active_event_id`, `focus`, `politics` enactments/law tiers, `trade_routes`/`wars`/`diplomatic_plays` bodies, `active_pm_id`, `stage1.cooldowns`, and `tariff_bps`, so save/load equivalence cannot be proven without a full-field `state_digest_v2()`.
4. **Silent Effect Drops** (`causal_world.rs:1183-1222`, `:1894-1909`): `ResolveEvent` ignores `choice.grain_t` and focus completion ignores `reward.{grain_t, mapi_bps, army_org_bps}`. Wiring `grain_t` into the `edict` phase of `FoodBook` closes both conservation and player-facing correctness simultaneously.
5. **Calendar Unification Safety** (`v2.rs:11, 335-344`, `millennia.rs:133, 582`, `time_scale_control.gd:5`): Updating `START_YEAR` from `-8_000` to `-6_000` in both `v2.rs` and `time_scale_control.gd` hits `公元 1 年 · 春` at exactly `Q24,000` with zero off-by-one and zero breakage to frozen `civ-core`.

---

## 3. Caveats

- **Read-only survey**: No `cargo test`, `cargo clippy`, or `git checkout` commands were run; all observations come verbatim from `git show 734c0766:<path>` and `git ls-tree`.
- **Standalone V3.2 spec absence**: As documented in `explorer_v32_evidence_1`, there is no standalone prose spec for `双联木契` on disk; the state machine below is engineered directly from Master Plan §I + `settle_routes` (`causal_world.rs:1608-1707`) + `river_works.rs` (`渡市互保`).
- **Pre-existing non-zero `#[allow]`/`HashSet`**: Two `#[allow]` and two `HashSet` usages already exist at `734c0766` (two of them inside frozen `civ-core`). Phase 0 should leave frozen `civ-core` untouched and add zero new `#[allow]` or `HashMap`/`HashSet`.
- **Test compatibility on `FoodBook`**: Updating `FoodBook` fields requires updating `river_live.rs:77-80` and `map_orders.gd:709-716` (preserving JSON backwards-compatible names `start/production/estate/demand/eaten/spoiled/end/kiln/protected/quarter` minimizes churn in `study.gd`/`rerun.gd`).
- **Offline Cargo vendor & Godot/3D/Audio**: Covered by sibling Phase 0 survey explorers; this report scopes strictly to the Rust kernel and its GDExt/protocol/storage contracts.

---

## 4. Conclusion — Minimal, Surgical Phase 0 Rust Implementation Blueprint

### 4.1 Eight-Phase Double-Entry `FoodBook` + 32-Quarter Ring Buffer + Relief Fix
**Files**: `crates/civ-gameplay-proto/src/river_works.rs`, `causal_world.rs`, `ai_empires.rs`, `tests/river_live.rs`, `godot-pre/view/map_orders.gd` (minimal display line).
1. **Extend `FoodBook`** (keep existing JSON field names intact for minimal diff):
   - Add fields (all `#[serde(default)]`, `i64` grams): `opening` (alias/equal to `start`), `aid_in`, `aid_out`, `freight_in`, `freight_out`, `freight_loss`, `edict`, `transit_loss`, `closing` (alias/equal to `end`), plus `vouchers: Vec<TransferVoucher>` (`{ id, quarter, from_polity, to_polity, from_site, to_site, sent_g, delivered_g, loss_g, reason }`).
   - Exact phase identity per settlement per quarter:
     `opening + aid_in - aid_out + (freight_in - freight_out) + edict + production - estate - eaten - spoiled == closing`
     where `prev_quarter.closing == curr_quarter.opening` (exact `0 g` cross-season gap; intra-quarter player commands between `step_quarter` calls log into a pending buffer flushed into `curr_quarter`'s `aid_in/aid_out/edict` phase!).
   - Note: clarify that **trade freight** currently moves `Market` units (not `node.grain_stock_g`); `freight_in`/`freight_out` track grain-denominated river shipments when cargo grain settles on nodes (keeping units strictly separated so market units never mix with grams).
2. **Add `FoodBookRing` on `StrategyWorldV2`**:
   - `pub food_book_ring: VecDeque<BTreeMap<u64, FoodBook>>` (capped at `32` quarters, `#[serde(default)]`), eliminating GDScript-only RAM loss for `四时簿` (and add `audit_log: VecDeque<AuditReceipt>` capped at `80` entries).
3. **Move `run_ai_quarter(self)` INSIDE the conservation bracket** (`causal_world.rs:1755-1765`):
   - Capture `pop_before`, `cas_before`, `wealth_before`, `transit_loss_before`, `stage1_net_before`, `edict_net_before` **FIRST**.
   - Execute pending pre-quarter player transfer vouchers -> `run_ai_quarter(self)` -> `fire_kilns()` -> per-node harvest/estate/consumption/spoilage -> `settle_routes()` -> `settle_works()` -> focus/event/war/secession -> clock.
   - Conservation equation at `:2186`:
     `wealth_after - (wealth_before + produced_total - consumed_total - spoiled_total - transit_loss_delta + edict_net_delta + stage1_net_delta) == 0`.
4. **Fix `ai_empires.rs:300-314` Relief Targeting**:
   - First emit `TransferVoucher` inside `SendFamineRelief` (`causal_world.rs:892-911`) so even legacy relief closes to `0 g`.
   - Then replace `.polities.keys().find(...)` with lowest-reserve/neediest non-war peer (preferring allies / `trust_bps >= 3000` AND recipient `avg_grain < 18_000_000`, so wealthy `Site 101` at `35M+` stops receiving phantom famine aid!).
5. **Fix Silent Drops in `causal_world.rs`**:
   - `ResolveEvent` (`:1196-1215`): apply `choice.grain_t * 1_000_000` to `cap_id` clamped `>= 0`, recording the exact applied delta in `edict_net_delta` and pending `FoodBook.edict`.
   - Focus completion (`:1895-1909`): apply `def.reward.grain_t * 1_000_000` (logged to `FoodBook.edict`), plus `mapi_bps` and `army_org_bps` (applied to polity nodes / capital army).
   - `river_crossing` (`:2032`): compute from `self.map.topology` edge `EdgeKind` connecting `(anid, dnid)` instead of hardcoded `false`; recompute `army.supplied` from local grain + supply link before `tick_supply()` (`:1873`).

### 4.2 `SaveVaultV3` V3.1 + `v3_cmd_log` + `state_digest_v2` + `civ-gdext` `&[u8]` Wiring
**Files**: `crates/civ-storage/src/save_v3.rs`, `crates/civ-gameplay-proto/src/causal_world.rs`, `crates/civ-gdext/src/world_bridge.rs`. *(Zero edits to `vault.rs` / `SAVE V2` / `desktop_store.rs` `Request`!)*
1. **`save_v3.rs` Schema V3.1** (backward-compatible `CREATE TABLE IF NOT EXISTS` migration; `PRAGMA user_version=3` or `4` -> keep `SAVE_V3_SCHEMA_VERSION = 3` with `v3_schema_minor = 1` or bump table check):
   - Add table:
     ```sql
     CREATE TABLE IF NOT EXISTS v3_cmd_log (
         world_id TEXT NOT NULL,
         seq INTEGER NOT NULL,
         quarter INTEGER NOT NULL,
         sha256 TEXT NOT NULL CHECK(length(sha256)=64),
         raw_len INTEGER NOT NULL CHECK(raw_len>=0),
         payload BLOB NOT NULL,
         PRIMARY KEY (world_id, seq)
     ) STRICT;
     ```
   - Add methods: `append_cmd_log(&mut self, world_id: &str, seq: u64, quarter: u64, raw_payload: &[u8]) -> Result<(), String>` and `load_cmd_log_since(&self, world_id: &str, after_quarter: u64) -> Result<Vec<(u64, u64, Vec<u8>)>, String>`.
2. **Full-Field `state_digest_v2(&self) -> String`** in `causal_world.rs`:
   - Keep `state_digest()` calling `state_digest_v2()` (prefix `"HTM-V3.1-FULL"`), or expose both while tests assert `state_digest_v2()`.
   - Hash unconditionally in deterministic `BTreeMap`/`BTreeSet` order: `seed`, `quarter_index`, `epoch`, `player_polity_id`, `next_entity_id`, `command_count`, `ai_commands_executed`, `total_*`, `stage1_grain_net_g`, `works` (including `kilns` even when `active`/`finished` empty!), `food_book`, `food_book_ring.len()` + hashes, `last_shipments`, `contracts` (dual-tally state machine), `audit_log.len()`, `polities` (incl. `active_event_id`, `focus`, `politics.active_enactment` & `law_tiers`, `stage1.cooldowns`, `market.goods` stock + `tariff_bps`), `pairwise_relations`, `embargoes`, `trade_routes` (all fields), `diplomatic_plays` (all fields), `wars` (all fields), `nodes` (incl. `granary_cap_g`, `line.active_pm_id`, `line.efficiency_bps`, `army` troops/`org_bps`/`supplied`).
3. **`civ-gdext` `&[u8]` Bridge Endpoints**:
   - Add `v2_causal_save(slot: i64)` / `v2_causal_load(slot: i64)` / `v2_causal_resume(slot: i64)` using `civ_storage::save_v3::SaveVaultV3` at `location::user_dir(...)/strategy-v3/slot-{n}/save_v3.sqlite`.
   - Serialize `StrategyWorldV2` to `Vec<u8>` (`serde_json::to_vec`), pass `&[u8]` to `SaveVaultV3::save_checkpoint` (plus `append_cmd_log` on every committed `v2_causal_command` with `&[u8]`).
   - On load: fetch latest checkpoint `<= head_quarter`, verify SHA-256, replay `v3_cmd_log` entries after checkpoint quarter, assert resulting `state_digest_v2()` matches saved head digest (fail closed on mismatch!).

### 4.3 `START_YEAR = -6_000` Alignment
**Files**: `crates/civ-protocol/src/v2.rs`, `godot-pre/view/time_scale_control.gd`.
- `v2.rs:11`: `pub const START_YEAR: i32 = -6_000;`
- `v2.rs:408-425`: update expected calendar strings (`Q0 -> "公元前 6000 年 · 春"`, `Q3 -> "公元前 6000 年 · 冬"`, `Q4 -> "公元前 5999 年 · 岁次"`, `Q24_000 -> "公元 1 年 · 春"`, `Q32_000 -> "公元 2001 年 · 春"` or `Q31_996 -> "公元 2000 年 · 岁次"`).
- `v2.rs:150, 214, 449, 454`: keep `EpochId` timeline coverage test passing explicitly (either keep `E01` as `-8000..-6000` historical enum or align `E01..E10` doc/bounds; document decision in Phase 0 PR — do NOT touch `civ-core`).
- `godot-pre/view/time_scale_control.gd:5`: `const START_YEAR := -6000`.

### 4.4 Dual-Tally Wooden Contract (`双联木契`) & Integer Min-Cost Flow
**Files**: New module `crates/civ-gameplay-proto/src/river_compact.rs` (exported from `lib.rs`, zero new deps, zero `HashMap`/`#[allow]`), wired into `causal_world.rs::settle_routes()` and `river_works.rs`.
1. **Dual-Tally State Machine (`DualTallyContract`)**:
   - States (`enum TallyState`): `Draft -> Sent -> Countersigned -> AwaitingLoad -> InTransit -> Partial | Completed | Defaulted`.
   - Fields: `id: u64`, `left_tally_hash: u64` (kept by state/origin office), `right_tally_hash: u64` (carried by boat/buyer), `from_polity`, `to_polity`, `from_site`, `to_site`, `good: StrategicGood`, `contracted_qty: i64`, `delivered_qty: i64`, `lost_qty: i64`, `unit_price: i64`, `state: TallyState`, `issued_q: u64`, `due_q: u64`, `priority_tier: u8` (`1`=relief/grain/military, `2`=metals/salt, `3`=merchant).
   - **Early Insolvent-Buyer Exclusion**: Before capacity/stock allocation, compute each buyer's liquid budget `cash[to]`; mark buyers unable to pay even 1 unit's net invoice (`gross - duty`) as `Defaulted` / excluded so they **never** reserve warehouse stock or ferry slots that solvent buyers could use!
   - `渡市互保` (`river_works.rs:232-244`) checks matched `left_tally_hash == right_tally_hash` with `delivered_qty > 0` from `peer`.
2. **Integer Min-Cost Flow (`mcf_ssp_johnson`)**:
   - Pure integer (`i64`) Successive Shortest Augmenting Path (SSP) with **Johnson node potentials** (`BTreeMap`/`Vec` + `BinaryHeap<Reverse<(i64, usize)>>`, deterministic tie-break on `(cost, node_id, edge_id)`).
   - Network edges come from `self.map.topology` (`EdgeKind`, seasonal cost = `base_cost_bps + winter_penalty_bps`, capacity = ferry/wharf seasonal throughput slot cap, e.g. river ferry cap per edge/node).
   - **3-tier settlement order**:
     - **Tier 1**: Relief, statutory grain tribute (`漕运`), military supply (`军粮`) via SSP + Johnson.
     - **Tier 2**: Strategic metals/salt (`Copper`, `Tin`, `Iron`, `StoneClay`) on residual capacities via SSP + Johnson.
     - **Tier 3**: Merchant/remaining `trade_routes` allocated over residual stock & edge capacity via **Hamilton largest-remainder** sorted by `(-(n % total), contract_id)`.
   - Zero-loss/conservation invariant: for every contract settled, `sent == delivered + lost`, and sum of flow on every edge `<= edge_capacity`.

### 4.5 Anchoring the 128 Phase 0 Master Plan Items (`40 / 28 / 12 / 48`)
- **Algo/QA (48)**: Anchored directly in Rust by `FoodBook` 8-phase double-entry + `FoodBookRing(32)` + `TransferVoucher` + `run_ai_quarter` inside bracket + `SaveVaultV3` V3.1 `v3_cmd_log` + `state_digest_v2` + `DualTallyContract` + `mcf_ssp_johnson` + adversarial test suite (`tests/p0_ledger_conservation.rs`, `tests/p0_save_resume.rs`, `tests/p0_river_compact.rs`) covering `A1`, `A2`, `A5` (flow `<= 0.8 ms`), `A10`.
- **Gameplay (40)**: Anchored by sane AI relief targeting, `ResolveEvent`/`FocusReward` silent-drop fixes, real `river_crossing` & `army.supplied` hooks, dual-tally contract commands & `渡市互保` tally-match verification, early insolvent-buyer exclusion, `START_YEAR = -6000` unification.
- **Visual (28) & Audio (12)**: Asset/Godot-side (11+1 `.glb`, 84 `Ka` warnings, `map_reliefs`, `exit 124`, `river_ci_client.py`); Rust anchors snapshot fields (`food_book`, `food_book_ring`, `contracts`, `last_shipments`, `works.kilns`, unified `calendar_zh`/`stage1_calendar_zh`).

---

## 5. Verification Method

All observations above are independently reproducible read-only against commit `734c0766`:

```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
REV=734c0766

# 1. Module graph & Cargo.toml
git -C "$REPO" show "$REV:tools/check_module_graph.py"
git -C "$REPO" show "$REV:Cargo.toml"

# 2. Exact Phase 0 Rust targets
git -C "$REPO" show "$REV:crates/civ-gameplay-proto/src/causal_world.rs" | nl -ba | sed -n '256,293p;873,912p;1183,1222p;1608,1707p;1755,1945p;2027,2035p;2148,2283p'
git -C "$REPO" show "$REV:crates/civ-gameplay-proto/src/ai_empires.rs" | nl -ba | sed -n '299,315p'
git -C "$REPO" show "$REV:crates/civ-gameplay-proto/src/v2_mechanics.rs" | nl -ba | sed -n '373,391p'
git -C "$REPO" show "$REV:crates/civ-gameplay-proto/src/river_works.rs" | nl -ba | sed -n '34,113p;215,298p'
git -C "$REPO" show "$REV:crates/civ-storage/src/save_v3.rs" | nl -ba | sed -n '15,77p'
git -C "$REPO" show "$REV:crates/civ-protocol/src/v2.rs" | nl -ba | sed -n '11p;150p;212,225p;335,345p;405,456p'
git -C "$REPO" show "$REV:godot-pre/view/time_scale_control.gd" | nl -ba | sed -n '1,40p'
git -C "$REPO" show "$REV:crates/civ-gdext/src/world_bridge.rs" | nl -ba | sed -n '413,465p;879,925p'

# 3. Verify #[allow] and HashSet/HashMap exact counts
git -C "$REPO" grep -n '#!\?\[allow(' "$REV" -- crates/
git -C "$REPO" grep -n '\bHash\(Map\|Set\)\b' "$REV" -- crates/

# 4. Post-implementation Phase 0 verification gates (once edits are made on feat/v4-china-feudal)
python3 -B tools/check_module_graph.py
cargo fmt --all --check
cargo clippy --workspace --locked --release --all-targets -- -D warnings
cargo test --workspace --locked --release
```

**Invalidation conditions**: Findings are invalidated if the branch base changes from `734c0766`, if `Cargo.toml` / `check_module_graph.py` workspace edges change, or if `civ-core` / `SAVE V2` freeze rules are amended.
