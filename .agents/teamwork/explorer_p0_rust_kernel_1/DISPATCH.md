## 2026-12-30T23:07:47Z
You are a read-only Step 0 Survey Explorer (`explorer_p0_rust_kernel_1`).
- Working directory: /home/antigravity/liuzhide666/Humanity-Ten-Millennia
- State folder: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_p0_rust_kernel_1
- Read FIRST (verbatim): /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md
- Also read: /home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md
- Prior forensics (verify every file/line against `git show 734c0766:<path>`):
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_repo_forensics_1/handoff.md
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/explorer_v32_evidence_1/handoff.md

STRICT READ-ONLY: Do NOT edit repository files, do NOT run `git checkout`. Inspect the target commit via `git show 734c0766:<path>` and `git ls-tree -r --name-only 734c0766`. Write ONLY inside your state folder (`DISPATCH.md`, `progress.md`, `handoff.md`).

Tasks:
1. Map the full Rust workspace layout at `734c0766` (all 8 crates and their files/LOC/test counts), clearly marking FROZEN paths (`crates/civ-core/` — `Ruleset::FrozenV251`, `MODEL V2.5.1`, `RNG V1`; `SAVE V2` code paths).
2. Read exact code & line numbers in `734c0766` for every Phase 0 Rust fix target:
   - `causal_world.rs`: `run_ai_quarter` callsite, conservation bracket, `FoodBook` struct & `start`/`finish`/phases, `settle_routes`, `works.kilns`, `ResolveEvent` (does it drop `choice.grain_t`?), `river_crossing: false` and `army.supplied`, `age_quarters: [i64; 400]`, `state_digest_v2` (or current digest fn).
   - `ai_empires.rs`: relief grain logic (`avg_grain > 24,000,000`, `BTreeMap` first non-war polity), how Polity 1 `Site 101` always gets `+992,000 g`, exact lines and struct fields.
   - `v2_mechanics.rs`: river transport `80 bps` loss and any grain/cargo settlement helpers.
   - `river_works.rs`: existing 渡市互保 / kiln / wharf / contract data structures & tests.
   - `crates/civ-storage/src/save_v3.rs` (and `lib.rs` / callers): exact `SaveVaultV3` schema, versioning, serialization format, why it has zero production callers, and how `SAVE V2` stays untouched.
   - `crates/civ-protocol/src/v2.rs`: `START_YEAR = -8000` and EVERY reference/test expecting `-8000` or year formatting.
   - `crates/civ-gdext/` (`world_bridge.rs` or equivalent): exact bridge boundary, `world.clone()` callsites, how `v3_cmd_log` `&[u8]` hooks in cleanly without breaking `tools/check_module_graph.py`.
   - `v3_stage1_catalog.rs` & `politics_vic3.rs`: note exact existing structures/counts/anachronisms for Phase 1–4 planning (do NOT plan to modify them in Phase 0 unless strictly needed).
3. Verify zero `#[allow]`, zero `HashMap`/`HashSet` rules across the workspace (`734c0766`), and existing test count (`205` `#[test]`?) & `clippy` lints in `Cargo.toml`.
4. Design an exact, minimal, surgical Phase 0 Rust implementation blueprint in `handoff.md`:
   - 8-phase double-entry `FoodBook` (`opening -> aid_in -> aid_out -> freight -> edict -> harvest -> estate -> consumption -> spoilage -> closing`) + 32-quarter ring buffer + `run_ai_quarter` moved inside conservation bracket + relief grain voucher & sane recipient targeting.
   - `SaveVaultV3` V3.1 extension + `v3_cmd_log` + full-field `state_digest_v2` + `civ-gdext` `&[u8]` wiring.
   - `START_YEAR = -6000` (`Q24,000` -> `1 CE Spring` check: verify off-by-one carefully!).
   - Dual-tally wooden contract (`双联木契`) state machine (draft/sent/countersigned/awaiting_load/in_transit/partial/completed/defaulted, excluding insolvent buyers early) + integer min-cost flow (SSP + Johnson potentials, tier 1 relief/grain/military, tier 2 metals/salt, tier 3 Hamilton largest-remainder merchant allocation).
   - Check the 128 Phase 0 items from Master Plan (40 gameplay / 28 visual / 12 audio / 48 algo-QA) and identify which Rust data/schema/tests anchor them cleanly in Phase 0.
Report completion back to parent via `send_message`.
