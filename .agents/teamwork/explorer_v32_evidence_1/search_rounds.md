# Evidence Forensics Search Rounds — Explorer 2 (`explorer_v32_evidence_1`)

**Scope**: Read-only forensic location, integrity verification, and cross-correlation of `HTM_V3.2_River_Compact_Evidence.zip`, any standalone V3.2《河梁之约》proposal files, and the underlying `origin/feat/river-live` (`734c0766`) codebase in `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`.

---

## Round E1 — Artifact Location, Inventory & Integrity Verification

- **Timestamp (UTC)**: `2026-12-30T12:02:21Z` – `2026-12-30T12:04:01Z`
- **Search Targets & Queries**:
  1. Filesystem sweep across `/home/antigravity` and `/tmp` (depth ≤ 6) for `*River_Compact*`, `*V3.2*`, `*v3.2*`, `*v32*`, `*HTM_*`, `*河梁*`, `*Evidence*.zip`, `*compact*`, `*proposal*`, `*.pdf`, `*.docx`, plus `-mtime -3` sweep across `/home/antigravity`.
  2. Read-only Git inspection (`git branch -a`, `git tag -l`, `git ls-remote origin`, `git cat-file -t`, `git show --stat`, `git diff --stat 4d23d1b..734c0766...`, `git grep` on both `main` and `734c0766`) plus read-only GitHub API metadata check (`gh api` on `branches/feat/river-live`, `issues`, `releases`).
  3. Archive inventory (`unzip -l`) and cryptographic verification (`sha256sum -c SHA256SUMS.txt`) inside temporary scratch `/home/antigravity/.gemini/jetski/scratch/teamwork_tmp/v32_evidence_inspect` (deleted prior to handoff).
- **Primary Findings**:
  1. **Evidence Zip Located**: `/home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip` (`2,964,705` bytes compressed, `18,949,257` bytes uncompressed, `56` files total: `55` payload files + `SHA256SUMS.txt`).
  2. **Cryptographic & Reproducibility Verification**: `sha256sum -c SHA256SUMS.txt` returned `55/55 OK` (`0` failures). Re-running `python3 verify.py` reproduced `check.txt` byte-identically (`diff -u` empty) and regenerated `site101.csv` and `phase_gaps.csv` matching their SHA-256 digests (`a36b2ef0...` and `bd6cc18c...`).
  3. **Codebase Anchor Match**: `README.md:3` pins the evidence package to branch `feat/river-live`, commit `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`, Git tree `858c7aa71dd62b2f6729f3d6c2a6806547fc01d7644bcdadf9e1efcfd8464c2d`, tested against pre-existing Linux `libciv_gdext.so` (`SHA-256: 6665a7ce940083ad84690ffb9332ea024f16c90ab9e742ccb08434acabedd5e9`, not rebuilt from source). This SHA-256 Git commit object is present in the local `.git` object store (`git rev-parse --show-object-format` = `sha256`) and differs from `main` (`4d23d1b`) by `30` files (`+2,797` / `-255` lines).
  4. **Honest Absence Record (No Standalone Proposal File on Disk)**:
     - Only one other file exists under `/home/antigravity/upload/`: `/home/antigravity/upload/873fe663-5030-4e7c-bcfb-04aad41be0cf/v2_comprehensive_closure_plan_and_prompts.md` (`60,686` bytes, Dec 26, 2026 — a V2.0 closure plan, not V3.2).
     - **No standalone V3.2《河梁之约》proposal document** (`.md`, `.pdf`, `.docx`, `.txt`), **no screenshots** (`.png`/`.jpg`), and **no prose specs** for `双联木契与渡口运力竞争` or `局部三维河埠` FPS budgets exist anywhere on disk, in the zip, or in `main`/`734c0766`. `README.md:18` confirms the companion proposal lived externally (*"正文来源页以计划文末为准。不随包分发第三方论文与美术"*), while `search.tsv` inside the zip preserves all `68` literature/engine search rounds (`35` cited URLs + `33` excluded queries).

---

## Round E2 — Deep Forensic Verification of the 5 V3.2 Engineering Pillars & Quantitative Metrics

- **Timestamp (UTC)**: `2026-12-30T12:04:01Z` – `2026-12-30T12:07:47Z`
- **Verification Method**: Cross-correlated all `56` zip artifacts (`README.md`, `check.txt`, `verify.py`, `site101.csv`, `phase_gaps.csv`, `import.log`, `live_map.log`, `map_orders-0376c048003c9b1c.log`, `river_live-1c8fa5daff0049f8.log`, `godot.log`, `offline-cargo.log`, `field.log`, `field2.log`, `reference-Q8.log`, `confirm/replica/original-600001..600012.log`, `search.tsv`, `*.gd`) directly against `734c0766` Rust and GDScript sources via read-only `git show`.
- **Verified Pillar-by-Pillar Findings**:
  1. **P0 Cross-Season Ledger & Save/Resume Root Cause**:
     - `crates/civ-gdext/src/world_bridge.rs:21-29, 41-95, 375-575`: `vault_start`/`vault_poll` persists ONLY legacy `self.worker: Option<Worker>`; `self.v2_causal: Option<StrategyWorldV2>` has **zero** save/load/resume GDExtension endpoints (`v2_causal_open`, `v2_causal_step`, `v2_causal_command`, `v2_causal_preview`, `map_order_checks`, `works_checks` only).
     - `crates/civ-gameplay-proto/src/causal_world.rs:1858-1872`: `self.food_book` stores only a **single latest-quarter snapshot** per settlement (overwritten each `step_quarter`) and omits pre-farming & post-farming external flows.
     - `godot-pre/view/map_orders.gd:163-167, 706-730`: The 32-season `recent` ledger (`四时簿`) and 80-entry `audit` log (`河谷纪事`) live exclusively in ephemeral GDScript RAM.
     - `crates/civ-gameplay-proto/src/causal_world.rs:2199-2283`: `state_digest()` omits `food_book`, `last_shipments`, `active_event_id`, `focus`, `active_law`/`law_tiers`, `works.kilns` (when `active` & `finished` are empty), and per-node `granary_cap_g`/`efficiency_bps`/`org_bps` when `works` is empty — corroborating `README.md:48`.
     - Live-clock pause/resume on command drafting (`map_orders.gd:551-626`) is verified (`live_map.log`: `17/17 PASS`), whereas unhandled `active_event` blocks clock auto-resume (`796/1,200` observations across `10/12` seeds in `site101.csv` stay `player_event_pending = 1`).
  2. **`+992,000g` Grain Relief Phase Attribution (Exact Code & Arithmetic Proof)**:
     - Every single row of `phase_gaps.csv` (`112` rows = `28` unique `(seed, quarter)` events × `4` identical routes) has `phase = pre` and `delta_g = +992,000.0` (`post` gaps = `0`).
     - Exact source chain: `causal_world.rs:1757` runs `run_ai_quarter(self)` **before** the conservation bracket (`wealth_before`, line `1762`) and **before** `food_book.start = node.grain_stock_g` (line `1798`).
     - Inside `ai_empires.rs:300-314`, when `world.quarter_index % 12 == (pid % 12)` and `avg_grain > 24_000_000`, non-warring AI polity `pid` picks the smallest non-self `BTreeMap` key (`peer = 1`, player capital Site `101`) and sends `SendFamineRelief { peer_polity: 1, grain_g: 1_000_000 }`.
     - Inside `causal_world.rs:892` -> `v2_mechanics.rs:379, 387-391`, `TransportMode::River.loss_bps() == 80` (`0.8%`), so `loss = 8,000g` (`total_transit_loss_g += 8_000`) and **`delivered = 1,000,000 - 8,000 = +992,000g`** lands in Site `101` before `food_book.start` is captured.
     - Exact trigger audit across all 12 seeds: Cycle 1 (`q=2..6`) has `avg_grain < 24M` for all AI polities; Cycle 2 triggers only `pid=2` at `Q15` (`q=14`, 9/12 seeds), `pid=4` at `Q17` (`q=16`, 8/12 seeds), and `pid=5` at `Q18` (`q=17`, 11/12 seeds), while `pid=3` (`Q16`, `~23.66M`) and `pid=6` (`Q19`, `~22.29M`) stay `< 24M`. This produces `4` distinct relief subsets (`[15,17,18]`, `[15,18]`, `[17,18]`, `[15,17]`), accounting for `distinct inventory triples = 1` at Q8–Q12 and `4` at Q24 in `check.txt`.
  3. **Dual Wooden Tally & Ferry Capacity Competition**:
     - Confirmed **absent as a written V3.2 spec on disk**. Verified the real `734c0766` precursor mechanisms it builds upon: `causal_world.rs:1608-1707` (`settle_routes` order-independent largest-remainder stock splitting `[5, 4]` from opening stock `9`, zero-sum treasury, zero phantom imports), `river_works.rs:34-84, 231-244` (`PLANS[5]` `"渡市互保"` requiring actual `delivered > 0` shipments from named peer), `map_orders.rs:199-242`, and `search.tsv` rounds `3, 6, 12, 25, 41, 58` (EU5 river proximity, HoI4 supply bottlenecks, Met Museum grain tablets, OR-Tools Min-Cost Flow, OpenTTD FlowMapper).
  4. **Local 3D River Wharf & 84 MTL Warning Governance**:
     - `import.log` (`804` lines) contains **exactly `84` warnings** (`0` errors, `0` other warnings): `WARNING: OBJ: Ambient light for material '<name>' is ignored in PBR at: _parse_material_library (editor/import/3d/resource_importer_obj.cpp:60)`.
     - Exact breakdown: `12` `.obj` files in `godot-pre/assets/packs/v3_models/` (`models_manifest.json`: `12,744` vertices, `4,248` triangles total, incl. `stone_quay_dock.obj` [1,386V/462T] & `reed_river_boat.obj` [972V/324T]) × `7` `newmtl` blocks with `Ka` lines in `stage1_materials.mtl` (`rammed_earth`, `terracotta`, `stone`, `timber`, `thatch`, `bronze`, `jade_water`) = `84` warnings.
     - All `19` `.glb` assets in `godot-pre/assets/packs/valley_012/models/` import with **0 warnings**. `v3_model_gallery.gd` renders OBJ via runtime `_parse_obj_mesh` in a `SubViewport` (`UPDATE_WHEN_VISIBLE`, `MSAA_2X`), yet Godot's importer still parses all 12 OBJs during `--import`.
  5. **Adversarial Acceptance Matrix & Empirical Gates**:
     - Cataloged every passing and failing empirical artifact in the zip: `4×12×25 = 1,200` deterministic observations (`replica == confirm`, `original == raw[:75]`, `0` gram shortfall, Q11 crossover `12/12`, Q0–Q8 reference SHA-256 `9008f488...`), `map_orders` (`9/9` PASS, `0.04s`), `river_live` (`8/8` PASS, `0.11s`), `live_map` (`17/17` PASS), plus honest negative boundaries (`godot.log`: 65s timeout exit `124`; `offline-cargo.log`: offline `serde` failure; `import.log`: 84 MTL warnings) and `tools/river_ci_client.py`'s `22` Godot headless probes + `2,000`-quarter native export gate.
