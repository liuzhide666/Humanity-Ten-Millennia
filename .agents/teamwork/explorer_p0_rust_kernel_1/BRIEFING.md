# BRIEFING — 2026-12-30T23:10:00Z

## Mission
Read-only Step 0 survey of the Rust kernel at commit `734c0766` to produce an exact, evidence-backed Phase 0 Rust implementation blueprint.

## 🔒 My Identity
- Archetype: explorer
- Roles: investigation, synthesis
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_p0_rust_kernel_1
- Original parent: a95864d41054e763d6ad594c5d9323ee
- Milestone: Step 0 Survey — Rust Kernel (Phase 0)

## 🔒 Key Constraints
- Read-only investigation — do NOT edit repository files, do NOT run `git checkout`.
- Inspect target commit via `git show 734c0766:<path>` and `git ls-tree -r --name-only 734c0766`.
- Write ONLY inside state folder (`DISPATCH.md`, `progress.md`, `handoff.md`, `BRIEFING.md`).
- Keep `crates/civ-core/` (`Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`) and `SAVE V2` code paths strictly FROZEN.

## Current Parent
- Conversation ID: a95864d41054e763d6ad594c5d9323ee
- Updated: 2026-12-30T23:07:47Z

## Investigation State
- **Explored paths**: `Cargo.toml`, `tools/check_module_graph.py`, all 101 `.rs` files in `734c0766:crates/`, `causal_world.rs`, `ai_empires.rs`, `v2_mechanics.rs`, `river_works.rs`, `save_v3.rs`, `civ-storage/src/lib.rs`, `vault.rs`, `civ-protocol/src/v2.rs`, `world_bridge.rs`, `desktop_store.rs`, `v3_stage1_catalog.rs`, `politics_vic3.rs`, `events_epochs_civ.rs`, `focus_tree_hoi4.rs`, `world_gen_v2.rs`, `river_live.rs`, `map_orders.rs`, `map_orders.gd`, `time_scale_control.gd`.
- **Key findings**:
  - 8 crates / 101 `.rs` / 41,865 LOC / 205 `#[test]` at `734c0766`.
  - Pre-existing `#[allow]` = 2 (`ziggurat.rs:3` frozen, `ai_planner.rs:331`), `HashSet` = 2 (`recording.rs:381` frozen, `model.rs:458`).
  - `run_ai_quarter` at `causal_world.rs:1757` fires before bracket (`:1762`) & `food_book.start` (`:1798`); `ai_empires.rs:300-314` sends `1M g` minus `80 bps` = `+992,000 g` to `BTreeMap` key `1` (`Site 101`).
  - `ResolveEvent` (`:1183-1222`) drops `choice.grain_t`; focus completion (`:1894-1909`) drops `reward.{grain_t, mapi_bps, army_org_bps}`; `river_crossing: false` (`:2032`); `army.supplied: true` (`:350`) never recomputed.
  - `START_YEAR = -8_000` in both `v2.rs:11` and `time_scale_control.gd:5`; changing to `-6_000` puts `Q24,000` at `公元 1 年 · 春` exactly (zero off-by-one, zero `civ-core` breakage).
  - `SaveVaultV3` (`save_v3.rs`) has zero production callers; extend to V3.1 with `v3_cmd_log` and wire via `civ-gdext` `&[u8]` without touching `SAVE V2` or `check_module_graph.py`.
- **Unexplored areas**: None within Rust kernel scope; Godot/3D/audio/offline-cargo owned by sibling explorers.

## Key Decisions Made
- Blueprinted minimal surgical Phase 0 plan preserving `FoodBook` JSON backwards-compatible keys, `SAVE V2` isolation, and `civ-core` freeze.

## Artifact Index
- `.agents/teamwork/explorer_p0_rust_kernel_1/DISPATCH.md` — dispatch log
- `.agents/teamwork/explorer_p0_rust_kernel_1/progress.md` — liveness heartbeat
- `.agents/teamwork/explorer_p0_rust_kernel_1/handoff.md` — final 5-component handoff report
