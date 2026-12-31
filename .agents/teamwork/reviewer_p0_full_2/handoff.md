# Phase 0 Iteration 2 Full-Suite Review Handoff (`reviewer_p0_full_2`)

> **Branch**: `feat/v4-china-feudal`
> **Commit Reviewed**: `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` (diff vs `c0a2dd2`)
> **Verdict**: **`APPROVE`** (0 Critical, 0 Major, 0 High, 5 Minor non-blocking hardening notes; 0 Integrity Violations)

---

## 1. Observation

### 1.1 Independent Full-Suite Execution (All Exit `0`)
1. `python3 -B tools/check_module_graph.py` (`2026-12-31T00:08:20Z`): all 8 crate edges match exact policy boundaries (`civ-gameplay-proto -> civ-core, civ-protocol`; `civ-storage -> civ-protocol`; `civ-gdext -> civ-core, civ-gameplay-proto, civ-protocol, civ-storage`).
2. `cargo fmt --all --check` (`2026-12-31T00:08:20Z`): `FMT_OK`.
3. `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings` (`2026-12-31T00:08:24Z`): `CLIPPY_OK` (0 warnings).
4. `cargo test --workspace --locked --release --offline -- --nocapture` (`2026-12-31T00:08:24Z`–`2026-12-31T00:09:13Z`):
   - `TOTAL_PASSED=224 FAILED=0 IGNORED=2` (`TEST_OK`; 2 ignored are pre-existing `qa1_18`/`qa1_19` requiring external `QA1_ROOT`).
   - `BENCH_64_ANNUAL=0.669ms BENCH_64_DECADE=6.686ms`
   - `M1-G01 trajectories=10 quarters=8460 rng_records=147848`
   - `MCF_SSP_JOHNSON_64NODE_MEDIAN_US=103` (budget `<= 800 us`)
   - `AUDIT_100x100YR seeds=100 pop_err=0 grain_err=0 extinct=0`
   - `SAVE_V3_LOAD_Y9500=0.171ms delta=120` (SLA `< 800 ms`)
   - `test world_bridge::tests::smoke_slot_zero_uses_isolated_world_id ... ok`
   - `test world_bridge::tests::load_advances_cmd_seq_and_same_quarter_snapshot_validates_seed ... ok`
   - `test save_v3::tests::save_v3_hardening_schema_domain_sha_checks_seq_gaps_fork_and_prune ... ok`
   - `p0_river_compact`, `p0_ledger_conservation`, `p0_save_resume` all green.
5. `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim` (`2026-12-31T00:09:14Z`):
   - `agriculture DUAL_RUN=PASS REPLAY_SHA256="b493e9577d7a0270eff14fa2092a32be169c79cc96e9ffeaf2205f39fb7b67d3" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
   - `autonomy DUAL_RUN=PASS REPLAY_SHA256="fbc80d1cc0e49186620165b686595881455f888124a4a334888d5401c43d9763" SCIENCE_HASH="ad9f5ee54324226897f7203c6e43b862c9ac6ad0113a898cf53ad4dc55a1f553"`
   - `PROTO_SIM_OK`.
6. `python3 -B tools/convert_v3_models_to_glb.py --validate-only` (`2026-12-31T00:09:24Z`):
   - `VALIDATE_ONLY_OK 12 GLBs (14058 verts, 4686 tris, 519096 B)`; asset counts: `valley_012/models/*.glb=19`, `v3_models/*.glb=12`, `map_reliefs/*.png=12`.
7. Policy/hygiene checks:
   - `git diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock` → empty (0 files changed).
   - `rg -n '#\[allow|HashMap|HashSet' crates/` → exact pre-existing hits only (`civ-protocol/src/model.rs:3,458`, `civ-core/src/recording.rs:381`, `civ-gameplay-proto/src/ai_planner.rs:331`; 0 new code hits).
   - `git diff --check 734c0766..HEAD` → `DIFF_CHECK_OK`.
   - `rg -n 'TODO|FIXME|unimplemented!|todo!|panic!\('` on `river_compact.rs`, `save_v3.rs`, `world_bridge.rs` → `NONE_FOUND`.

### 1.2 Verified Iteration 1 Remediation Items (`git diff c0a2dd2..fe7b13d1`)
- **Cross-seller stock isolation** (`river_compact.rs:559-726`, `causal_world.rs:1906-1958`) → **PASS**: `allocate_tier_mcf` groups strictly by `(good, from_polity)`, builds a single `seller_node` capped at that seller's own `avail`, clamps/deducts via `seller_remaining`, and `settle_routes` double-checks `if seller_stock < sent` + `debug_assert!(seller_good.stock >= sent)`. `GovernanceTopology::add_edge` (`topology.rs:192-194`) rejects duplicate directed `(from, to)` edges, so `topo_edges` cannot double-expose capacity.
- **Tier 3 multi-hop residual cap** (`river_compact.rs:730-880`) → **PASS**: `shortest_residual_path()` performs deterministic `BTreeMap`-ordered BFS over `cap > 0` edges and pushes iteratively until `want == 0` or disconnected/saturated (`0` allocated when unreachable; no uncapped fallback). Guaranteed termination (`want` drops by `>= 1` and `>= 1` edge saturates each iteration).
- **Partial-insolvency buyer cap** (`causal_world.rs:1770-1892`) → **PASS**: Tracks per-buyer `budget_remaining` sorted by `(good_priority_tier, route.id)`, binary-searches exact invoice `max_affordable_sent()` (`delivered * unit_price - mul_bps(gross, tariff_bps.clamp(-2500, 5000))`), and deducts `reserved_paid` before allocation. Confirmed monotone for `tariff_bps in [-2500, 5000]`. Regression test checks both corridor-bound (250) and stock-bound (100) cases (`p0_river_compact.rs:507-694`).
- **`SaveVaultV3` hardening** (`save_v3.rs:69-599`) → **PASS**: `v3_schema_info` persists `(3, 1)`; `CHECK(head_quarter>=0)`, `CHECK(quarter>=0)`, `CHECK(seq>=0)` enforced; domain-separated `cmd_log_digest` hashes tag + lengths + `world_id` + `seq` + `quarter` + payload; `append_cmd_log` checks `(prev_q, prev_digest)` on existing seq and enforces `seq == latest + 1`; `query_cmd_log` checks non-negative bounds and contiguous `seq`; `CheckpointSaveOutcome::{Saved, AlreadyIdentical, Conflict}` distinguishes conflicts from I/O errors; `fork_timeline` rejects target with existing `v3_cmd_log` rows; `prune_unpinned` clamps `safe_cutoff` to `min(keep_after_quarter, head_quarter, latest_cp_le_head)`.
- **`world_bridge.rs` durability & smoke isolation** (`world_bridge.rs:431-560, 1082-1325`) → **PASS**: `v2_causal_step` and `v2_causal_command` persist via `persist_cmd_log_entry()` before mutating live `*world`/`self.v2_causal_cmd_seq` and fail loudly with `{"ok": false, "error": ...}` (no silent `.is_ok()` swallowing). `v2_causal_open` resets `v2_causal_slot = None` and `v2_causal_cmd_seq = 0`. `save_strategy_to_vault()` matches `CheckpointSaveOutcome` explicitly, validates `existing_world.seed == world.seed` on `Conflict`, and propagates `record_head_quarter` errors. `load_strategy_from_vault(slot, false)` advances `last_seq = env.cmd_seq.max(latest_seq_in_log)`; `replay_cmd_log == true` enforces strict contiguous `seq == last_seq + 1`. Slot `0` uses isolated `strategy-smoke-0` / `smoke-0/`.
- **`state_digest_v2()` completeness** (`causal_world.rs:2587-2764`) → **PASS**: Cross-checked field-by-field against actual struct definitions (`StrategyWorldV2`, `PolityState`, `WorldMapV2`, `PolityPolitics`, `PolityMarket`, `GoodMarketState`, `Stage1State`, `CivProgressState`, `NodeCausalState`, `BilateralRelation`, `ProductionLine`, `LivestockLedger`, `ArmyCohort`, `RoadTier::cost_bps`). Every mutable field is hashed (including `{:?}` on nested maps/vecs/rings and every `audit_log` entry). `self.map` has zero post-creation mutations (`rg` confirmed read-only after `create`). `RoadTier::cost_bps()` is injective (`4000, 2600, 1600, 1000, 350`). `p0_save_resume.rs` gained 37 new `assert_*` checks.
- **Additional Kernel Fixes** → **PASS**:
  - `DualTallyContract::is_verified_delivery()` (`river_compact.rs:210-231`): recomputes `expected_tally_hash()`, clamps `contracted_qty` before hashing in `new()`, enforces `from_polity != to_polity`, `contracted_qty > 0`, `0 < delivered_qty <= contracted_qty`. `settle_works()` (`river_works.rs:328-332`) additionally verifies `c.from_polity == peer && c.to_polity == owner`.
  - `mcf_ssp_johnson_checked()` (`river_compact.rs:316-500`): `i128` potentials/distances with `INF = 1_i128 << 100`, `checked_neg()` for `i64::MIN`, `saturating_sub`, explicit Bellman-Ford negative-cost cycle detection (including reachable self-loops), and `i128 -> i64` clamp on `total_cost`.
  - `SendFamineRelief` (`causal_world.rs:943-945`): rejects `self.are_at_war(actor, peer_polity)`.
  - `AggressiveLevyNeglect` (`causal_world.rs:754-756, 2151` + `river_works.rs:137-146`): splits `delta.estate += estate_part` and `delta.edict -= loss`; `FoodBook::estate` sums `p_delta.estate + estate_grain`; `PendingGrainDelta::net_stock_delta()` subtracts `self.estate`.
  - `topology_has_river_crossing()` (`river_compact.rs:910-915`): undirected BFS populates both `(u -> v)` and `(v -> u)`.
  - `ai_empires.rs:322-325`: `i128` sum before division and clamp to `i64`.
- **Non-crate fixes spot-checked** (`atlas.gd`, `map_orders.gd`, `time_scale_control.gd`, `convert_v3_models_to_glb.py`, `generate_v2_assets.py`, `river_ci_client.py`, `.github/workflows/v3-release.yml`) → **PASS** on static inspection (ANSI stripping + broadened `BAD`/`IMPORT_BAD` regexes, bare `--script` diagnostic text check, `_smoke_fast_mode` gating, fail-closed `FoodBook` key check, `ziggurat_temple.glb` forbidden, slot `0`, `maxi(0, quarter_index)`, `freight_in`/`freight_out` display, `np.ceil` roughness floor, `--validate-only`, updated release notes).

---

## 2. Logic Chain

1. Every Critical, High, Major, and Minor remediation item in `GATE_STATUS.md` was independently verified in code against the exact diff `c0a2dd2..fe7b13d1` and against full struct definitions in the repo.
2. Independent execution of the entire Rust verification suite (`check_module_graph.py`, `cargo fmt`, `clippy -D warnings`, `cargo test --workspace --release --offline`, `civ-proto-sim`) and `convert_v3_models_to_glb.py --validate-only` passed with `0` failures and `0` warnings (`224 passed, 0 failed, 2 ignored`).
3. Frozen-path diff check returned empty, `#[allow]`/`HashMap`/`HashSet` counts match exact pre-existing baseline (`0` new), and no integrity violations (hardcoded outputs, facades, stubs, or bypassed checks) exist.
4. The 5 minor observations noted below are non-blocking hardening opportunities (none allow corruption, silent failure, negative stock, or broken invariants).

---

## 3. Minor Findings (Non-Blocking)

1. **[Minor]** `crates/civ-gdext/src/world_bridge.rs:1147-1154`: `persist_cmd_log_entry()` executes `vault.append_cmd_log()` and `vault.record_head_quarter()` as two separate SQLite commits without a wrapping transaction. If the second fails (e.g., transient I/O error), live state rolls back while `v3_cmd_log` retains the row (still fails closed loudly; wrap in a single transaction in Phase 1).
2. **[Minor]** `crates/civ-storage/src/save_v3.rs:69-108`: `CREATE TABLE IF NOT EXISTS` does not retroactively add `CHECK` constraints to pre-hardening SQLite files, and legacy raw-SHA-256 `v3_cmd_log` rows will fail closed against `cmd_log_digest()`. Acceptable for pre-release Phase 0.
3. **[Minor]** `crates/civ-gameplay-proto/src/causal_world.rs:2637-2645`: `state_digest_v2()` interpolates `p.name_zh` and `p.color_hex` with `:` delimiters without length-prefixing (theoretical collision only if a polity name contains `:`).
4. **[Minor]** `crates/civ-storage/src/save_v3.rs:259-281`: `fork_timeline()` rejects targets with existing `v3_cmd_log` entries, but does not reject a target that already holds `v3_checkpoints`/`v3_meta` rows (or equals `source_world_id`).
5. **[Minor]** `crates/civ-gameplay-proto/src/causal_world.rs:1875-1877`: `budget_remaining` is reserved conservatively before allocation and not refunded if an earlier route fails to get seller stock/corridor capacity (never leaks stock or capacity, may under-serve a second route of the same buyer in that quarter).

---

## 4. Caveats

- **Godot 4.7.2 live export & 10× `--verbose` smoke-fast**: Not re-executed by `reviewer_p0_full_2` (this seat was scoped to the full Rust suite + `crates/` line-by-line review). Rely on the dedicated assets reviewer/challenger for independent Godot runtime verification of `atlas.gd` and `river_ci_client.py`.
- **Windows desktop export**: Not executed on Linux host.
- **Ignored tests (`qa1_18`, `qa1_19`)**: Pre-existing external `QA1_ROOT` tests; unchanged.

---

## 5. Conclusion

**Verdict: `APPROVE`**.

Commit `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` on `feat/v4-china-feudal` genuinely resolves every Phase 0 Iteration 1 Rust/kernel/storage/bridge defect with comprehensive regression coverage, zero regressions, zero integrity violations, zero frozen-path edits, and full offline build/clippy/test/sim cleanliness (`224 passed, 0 failed`). The 5 minor hardening items may be deferred to Phase 1.

---

## 6. Verification Method

```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD # fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278
python3 -B "$REPO/tools/check_module_graph.py"
cargo fmt --all --check
cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings
cargo test --workspace --locked --release --offline -- --nocapture
cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim
python3 -B "$REPO/tools/convert_v3_models_to_glb.py" --validate-only
git -C "$REPO" diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
```
**Invalidation conditions**: Any commit past `fe7b13d1` modifying `crates/` or frozen paths invalidates this approval.
