## 2026-12-30T23:49:01Z
You are `reviewer_p0_full_1`, the **primary full-suite Reviewer** for the **Phase 0 Parallel Verification Wave** (`feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`).

## Required Reading (Read First!)
- Verbatim original request: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`
- Project scope & interface contracts: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/PROJECT.md`
- Worker handoffs to audit independently (DO NOT trust claims without re-running/inspecting):
  - `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_rust_1/handoff.md`
  - `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_p0_assets_ci_1/handoff.md`

## Rules
- Working dir: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- State folder: `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/reviewer_p0_full_1` (write ONLY `DISPATCH.md`, `progress.md`, `handoff.md` here).
- **STRICTLY READ-ONLY on working tree** — do NOT edit repo files, do NOT commit, do NOT put source/probes/data in `.agents/teamwork/`. Stage any scratch files in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` (`chmod 700`) and remove it before reporting.
- Timestamp active/queued shared-workspace builds/tests in `progress.md` before starting.

## Tasks (Primary Wave Verifier — Full Rust Suite + Code Review)
1. Independently run full Rust verification suite on `c0a2dd2`:
   - `python3 -B tools/check_module_graph.py`
   - `cargo fmt --all --check`
   - `cargo clippy --workspace --locked --release --all-targets --offline -- -D warnings`
   - `cargo test --workspace --locked --release --offline -- --nocapture`
   - `cargo run --locked --release --offline -p civ-gameplay-proto --bin civ-proto-sim`
2. Review full `git diff 734c0766..HEAD -- crates/ godot-pre/view/time_scale_control.gd godot-pre/view/map_orders.gd` for correctness, completeness, robustness, edge cases, and interface conformance:
   - 8-phase double-entry `FoodBook` + `FoodBookRing(32)` + `TransferVoucher` + `run_ai_quarter` inside conservation bracket + relief targeting fix.
   - `ResolveEvent` (`choice.grain_t`), `FocusReward` (`grain_t`/`mapi_bps`/`army_org_bps`), real `river_crossing`, dynamic `army.supplied`.
   - `SaveVaultV3` V3.1 + `v3_cmd_log` + full-field `state_digest_v2` + `civ-gdext` `&[u8]` wiring (`v2_causal_save`/`load`/`resume`). Check for any missed fields in `state_digest_v2` or replay bugs!
   - `START_YEAR = -6_000` (`Q24_000 == 公元 1 年 · 春`, `EpochId` bounds sanity).
   - `river_compact.rs`: `DualTallyContract`, early insolvent-buyer exclusion, `mcf_ssp_johnson` correctness (negative cycles? zero-cost cycles? overflow?), Hamilton Tier 3, `渡市互保` check.
   - Verify frozen paths (`civ-core/`, `civ-math/`, `civ-storage/src/{vault,frame,location}.rs`, `valley_012/`, `Cargo.toml`, `Cargo.lock`) have ZERO diff, and zero new `#[allow]` or `HashMap`/`HashSet`.
3. Write `handoff.md` with clear **Verdict: `APPROVE` or `REQUEST_CHANGES`**, exact command outputs, findings ranked by severity (Critical/Major/Minor), and send summary via `send_message`.
