# ADR-PROTO-001: Fixed-Point Basis-Point Representation for Prototype Control & Proximity

- **Status**: PROPOSED (Isolated Track B Prototype Only; Requires Decision-End Approval Before Any Production Core Merge)
- **Scope**: `crates/civ-gameplay-proto` (`topology.rs`, `polity.rs`, `ai_planner.rs`, `situation.rs`)
- **Governance**: Strictly isolated from frozen `MODEL V2.5.1` / `RNG V1` / `QA1` / `SAVE V2`.

## Context

`DEC-0016` P0-01 specifies control and proximity on `[0.0, 1.0]` (`f64`), whereas `design/01_V0.1.2_GAMEPLAY_PLAN.md` specifies deterministic integer basis points (`0..=10000`, `10000 = 1.0`) with `i128` intermediates to eliminate cross-platform floating-point rounding drift and tail-end convergence deadlock.

## Decision

1. Inside `crates/civ-gameplay-proto`, all control, proximity, legitimacy, progress, and utility values are stored in basis points (`0..=10000` for `[0.0, 1.0]`, signed `i64` for deltas/utility).
2. Convergence toward target control `C*` uses exact `i128` arithmetic:
   `diff = C* - C`; if `diff == 0` step is `0`; else `step = sign(diff) * min(|diff|, max(1, floor(|diff| * alpha_bps / 10000)))` for `alpha_bps in 1..=10000`.
3. Equivalent `f64` export helpers (`bps_to_f64(v) = (v as f64) / 10000.0`) are provided for read-only inspection and cross-checking against `f64` specifications.
4. Maximum quantization error relative to continuous `[0.0, 1.0]` is `<= 0.0001` (`1e-4`), with zero negative-floor bias and guaranteed finite-step convergence (`|diff|` strictly decreases by at least `1` bps per quarter).

## Test Vectors

- `C = 0, C* = 10000, alpha = 2500 (0.25)` -> `step = +2500`, `C_next = 2500` (`0.2500`).
- `C = 9999, C* = 10000, alpha = 100 (0.01)` -> `floor(1 * 100 / 10000) = 0`, clamped to `max(1, 0) = 1` -> `C_next = 10000` (no tail deadlock).
- `C = 1, C* = 0, alpha = 100 (0.01)` -> `diff = -1`, `step = -1` -> `C_next = 0` (no negative floor bias).
- `C = 5000, C* = 5000, alpha = 2500` -> `step = 0`, `C_next = 5000`.
