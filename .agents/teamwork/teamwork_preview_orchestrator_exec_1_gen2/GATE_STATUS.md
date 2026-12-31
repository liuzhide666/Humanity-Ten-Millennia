# Gate Status

## Gate — Phase 0 (M0) Iteration 1 (`feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`)
| Agent | Role | Verdict | Source |
|-------|------|---------|--------|
| worker_p0_rust_1 | teamwork_preview_worker | DONE (`216 passed`, `c3df0bab`) | `worker_p0_rust_1/handoff.md` |
| worker_p0_assets_ci_1 | teamwork_preview_worker | DONE (`0` import warnings, `22/22` probes, `2.301s` smoke, `c0a2dd2`) | `worker_p0_assets_ci_1/handoff.md` |
| reviewer_p0_full_1 | teamwork_preview_reviewer | **REQUEST_CHANGES** (3 Major, 5 Minor) | `reviewer_p0_full_1/handoff.md` |
| reviewer_p0_assets_1 | teamwork_preview_reviewer | APPROVE (0 Crit, 0 Major, 7 Minor) | `reviewer_p0_assets_1/handoff.md` |
| challenger_p0_kernel_1 | teamwork_preview_challenger | **REQUEST_CHANGES** (1 Critical, 4 High, Med/Low) | `challenger_p0_kernel_1/handoff.md` |
| challenger_p0_assets_1 | teamwork_preview_challenger | **REQUEST_CHANGES** (2 High, 1 Med, 2 Low) | `challenger_p0_assets_1/handoff.md` |
| auditor_p0_1 | teamwork_preview_auditor | **CLEAN** (0 integrity violations; hardening caveats) | `auditor_p0_1/handoff.md` |

Gate Result: **FAIL** (`reviewer_p0_full_1` + `challenger_p0_kernel_1` + `challenger_p0_assets_1` REQUEST_CHANGES)

### Consolidated Remediation Scope (Iteration 2 — Direct to Worker)
1. **[Critical]** `river_compact.rs` cross-seller stock theft/duplication & negative stock (solve per `(seller, good)` or track per-seller supply flow node without pooling distinct sellers!).
2. **[High]** `river_compact.rs` Tier 3 corridor capacity bypass on non-adjacent/multi-hop routes (route through residual graph or reject/cap over shortest residual path!).
3. **[High]** `river_compact.rs` / `causal_world.rs` partial-insolvency capacity/stock leak (cap buyer reservation by affordable units `floor(cash / net_unit_price)` before reserving stock or edge capacity!).
4. **[High]** `SaveVaultV3` & `world_bridge.rs` integrity gaps (`v3_cmd_log` SHA-256 covers `(world_id, seq, quarter, raw_len, payload)`, `CHECK(seq>=0)`/`CHECK(quarter>=0)`, reject seq gaps on resume, persist `schema_minor`, `fork_timeline` cmd log cutoff, `prune_unpinned` protect `head_quarter`, fix `v2_causal_load` resetting `cmd_seq`, stop catching all `Err(_)` indiscriminately in `v2_causal_save`, propagate I/O errors cleanly!).
5. **[High]** `state_digest_v2()` blind spots (hash ALL mutable fields on `StrategyWorldV2`, including `politics.strata`, `politics.movements`, `politics.laws_passed_count`, `stage1.total_executions`, `GoodMarketState` fields, `customs_union_leader`, `node.age_quarters`, cross-node population, `proximity_bps`/`market_access_bps`, `livestock`, `line.level`, `army.{equip_ratio_bps,mobilized_by_slot}`, ALL `audit_log` entries, ALL `food_book_ring` fields, `polity.personality`, `is_rebel`/`origin_polity`, `last_epoch_evaluated`/`triumphs`, `map.map_hash`, top-level mirrors).
6. **[High]** `atlas.gd:708` intermittent `music_river_reeds.ogg` leak in `--htm-smoke-fast` (5/10 flaky!) — gate `_frame()`'s `audio.set_season_music(season)` when smoke-fast is active, verify **10/10** `--verbose` runs with zero leaks!
7. **[High]** `river_ci_client.py` `BAD`/`IMPORT_BAD` regex bypass — strip ANSI SGR escapes first and match leading whitespace / `USER WARNING:` / `USER ERROR:` / standalone `resources still in use at exit.` / `OBJ: Ambient light`!
8. **[Medium/Low]** `DualTallyContract::is_verified_delivery` recompute expected seal hash + validate `from_polity`/`to_polity`/`delivered <= contracted`; `mcf_ssp_johnson` negative-cycle detection & overflow-safe `INF` guard; `SendFamineRelief` reject war enemies; `AggressiveLevyNeglect` book `estate_part` properly; `topology_has_river_crossing` undirected BFS; `atlas.gd:271` fail-closed `food_book` check + `ziggurat_temple.glb` in forbidden list; `bare --script` leak cleanup & diagnostic text assertion; `time_scale_control.gd` clamp negative `quarter_index`; `generate_v2_assets.py` `np.ceil` roughness floor so zero pixels fall below `0.72`; `convert_v3_models_to_glb.py --validate-only`; `map_orders.gd` display `freight_in`/`freight_out`; stale doc strings (`.github/workflows/v3-release.yml:216`).

## Gate — Phase 0 (M0) Iteration 2 (`feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`)
| Agent | Role | Verdict | Source |
|-------|------|---------|--------|
| worker_p0_remediate_1 | teamwork_preview_worker | DONE (`224 passed`, `10/10` verbose smoke, `fe7b13d1`) | `worker_p0_remediate_1/handoff.md` |
| reviewer_p0_full_2 | teamwork_preview_reviewer | APPROVE (0 Crit/Maj, 5 Minor) | `reviewer_p0_full_2/handoff.md` |
| reviewer_p0_assets_2 | teamwork_preview_reviewer | APPROVE (0 Crit/Maj, 4 Minor) | `reviewer_p0_assets_2/handoff.md` |
| challenger_p0_kernel_2 | teamwork_preview_challenger | **REQUEST_CHANGES** (2 High, 4 Med, 2 Low) | `challenger_p0_kernel_2/handoff.md` |
| challenger_p0_assets_2 | teamwork_preview_challenger | APPROVE (10/10 verbose smoke, Fault C ok) | `challenger_p0_assets_2/handoff.md` |
| auditor_p0_2 | teamwork_preview_auditor | **CLEAN** (0 integrity violations) | `auditor_p0_2/handoff.md` |

Gate Result: **FAIL** (`challenger_p0_kernel_2` REQUEST_CHANGES — surgical Rust-only patch in `world_bridge.rs`, `save_v3.rs`, `river_compact.rs`; Phase 0B assets/Godot/CI cleared!)
*(Note: Keep `godot-pre/`, `tools/`, `.github/` untouched in Iteration 3 so `reviewer_p0_assets_2` & `challenger_p0_assets_2` APPROVEs remain valid without re-running Godot export.)*

## Gate — Phase 0 (M0) Iteration 3 (`feat/v4-china-feudal` @ `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`)
| Agent | Role | Verdict | Source |
|-------|------|---------|--------|
| worker_p0_remediate_2 | teamwork_preview_worker | DONE (`228 passed`, 4 Rust files only, `264c66e8`) | `worker_p0_remediate_2/handoff.md` |
| reviewer_p0_full_3 | teamwork_preview_reviewer | **APPROVE** (0 Crit/High/Med, 1 Minor) | `reviewer_p0_full_3/handoff.md` |
| reviewer_p0_assets_2 | teamwork_preview_reviewer | **APPROVE** (valid — `godot-pre/`/`tools/` unchanged since `fe7b13d1`) | `reviewer_p0_assets_2/handoff.md` |
| challenger_p0_kernel_3 | teamwork_preview_challenger | **APPROVE** (8/8 reproducers PASS, 32/32 tampers blocked, 2,016 pairs symmetric) | `challenger_p0_kernel_3/handoff.md` |
| challenger_p0_assets_2 | teamwork_preview_challenger | **APPROVE** (valid — 10/10 verbose smoke-fast, Fault C ok) | `challenger_p0_assets_2/handoff.md` |
| auditor_p0_3 | teamwork_preview_auditor | **CLEAN** (0 integrity violations, 33 targeted tests ok) | `auditor_p0_3/handoff.md` |

Gate Result: **PASS** — **Phase 0 (M0 — 河梁闭环) CLOSED** at `264c66e8b2974fe6a1005aa64cebcabbadfe08d1caf50a9735409cc0fd01ccfa`.
