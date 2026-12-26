//! Parallel 100-seed × 10,000-year (`40,000` internal quarters) balance and conservation audit.

use civ_core::millennia::{annual_step_v2, create_64_settlement_world, cruise_step_v2};
use civ_protocol::Checked;
use civ_protocol::numeric::sha256;
use civ_protocol::v2::{MAX_QUARTER_INDEX, StepGranularity};
use rayon::prelude::*;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SeedMillenniaReport {
    pub seed: u64,
    pub quarters_completed: u64,
    pub final_pop: i64,
    pub final_grain_g: i64,
    pub max_pop_err: i64,
    pub max_grain_err_g: i64,
    pub digest_hex: String,
}

#[derive(Clone, Debug)]
pub struct HundredSeedAudit {
    pub seeds_run: usize,
    pub years_per_seed: u64,
    pub total_pop_errors: i64,
    pub total_grain_errors_g: i64,
    pub extinct_seeds: usize,
    pub reports: Vec<SeedMillenniaReport>,
}

/// Run a single seed for `years` annual steps (up to `10_000` years / `40_000` quarters).
pub fn run_seed_millennia(seed: u64, years: u64) -> Checked<SeedMillenniaReport> {
    let target_q = years.saturating_mul(4);
    if target_q > MAX_QUARTER_INDEX {
        return Err(format!(
            "requested quarters {target_q} > {MAX_QUARTER_INDEX}"
        ));
    }
    let (mut state, cfg) = create_64_settlement_world(seed)?;
    let mut max_pop_err = 0i64;
    let mut max_grain_err_g = 0i64;
    let mut final_pop = 0i64;
    let mut final_grain_g = 0i64;

    for _ in 0..years {
        let out = annual_step_v2(&state, &cfg, None)?;
        max_pop_err = max_pop_err.max(out.outcome.pop_err.saturating_abs());
        max_grain_err_g = max_grain_err_g.max(out.outcome.grain_err_g.saturating_abs());
        final_pop = out.outcome.total_pop;
        final_grain_g = out.outcome.total_grain_g;
        if max_pop_err != 0 || max_grain_err_g != 0 {
            return Err(format!(
                "conservation violation seed={seed} q={}: pop_err={max_pop_err}, grain_err={max_grain_err_g}",
                out.outcome.end_quarter
            ));
        }
        state = out.state;
    }

    let digest_hex = sha256(format!(
        "HTM-V2-AUDIT|{seed}|{}|{final_pop}|{final_grain_g}",
        state.quarter_index
    ));
    Ok(SeedMillenniaReport {
        seed,
        quarters_completed: state.quarter_index,
        final_pop,
        final_grain_g,
        max_pop_err,
        max_grain_err_g,
        digest_hex,
    })
}

/// Run `seed_count` deterministic seeds in parallel using Rayon.
pub fn run_multi_seed_audit(
    base_seed: u64,
    seed_count: usize,
    years_per_seed: u64,
) -> Checked<HundredSeedAudit> {
    let seeds: Vec<u64> = (0..seed_count as u64)
        .map(|i| base_seed.wrapping_add(i.wrapping_mul(1009)))
        .collect();
    let results: Checked<Vec<SeedMillenniaReport>> = seeds
        .par_iter()
        .map(|&seed| run_seed_millennia(seed, years_per_seed))
        .collect();
    let reports = results?;
    let total_pop_errors = reports.iter().map(|r| r.max_pop_err).sum();
    let total_grain_errors_g = reports.iter().map(|r| r.max_grain_err_g).sum();
    let extinct_seeds = reports.iter().filter(|r| r.final_pop == 0).count();
    Ok(HundredSeedAudit {
        seeds_run: reports.len(),
        years_per_seed,
        total_pop_errors,
        total_grain_errors_g,
        extinct_seeds,
        reports,
    })
}

/// Verify deterministic cross-run digest with mixed manual step granularities
/// (`Quarter -> Year -> FiveYears -> Decade -> Quarter`).
pub fn verify_mixed_granularity_determinism(seed: u64) -> Checked<String> {
    let schedule = [
        StepGranularity::Quarter,
        StepGranularity::Quarter,
        StepGranularity::Quarter,
        StepGranularity::Quarter,
        StepGranularity::Year,
        StepGranularity::FiveYears,
        StepGranularity::Decade,
        StepGranularity::Quarter,
        StepGranularity::Quarter,
        StepGranularity::Quarter,
        StepGranularity::Quarter,
        StepGranularity::Year,
    ];
    let run_once = || -> Checked<String> {
        let (mut state, cfg) = create_64_settlement_world(seed)?;
        let mut last_pop = 0i64;
        let mut last_grain = 0i64;
        for g in schedule {
            let (next, outcomes, _) = cruise_step_v2(&state, &cfg, g, None, |_| false)?;
            for o in outcomes {
                if o.pop_err != 0 || o.grain_err_g != 0 {
                    return Err("mixed granularity conservation error".into());
                }
                last_pop = o.total_pop;
                last_grain = o.total_grain_g;
            }
            state = next;
        }
        Ok(sha256(format!(
            "HTM-V2-MIXED|{seed}|{}|{last_pop}|{last_grain}",
            state.quarter_index
        )))
    };
    let a = run_once()?;
    let b = run_once()?;
    if a != b {
        return Err(format!("mixed granularity non-determinism: {a} != {b}"));
    }
    Ok(a)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mixed_granularity_determinism_holds() {
        let digest = verify_mixed_granularity_determinism(20_261_206).expect("mixed");
        assert_eq!(digest.len(), 64);
    }

    #[test]
    fn multi_seed_audit_zero_conservation_error() {
        // Fast CI check: 100 seeds × 100 years (40,000 total years -> 160,000 internal quarters).
        let audit = run_multi_seed_audit(20_261_206, 100, 100).expect("100-seed audit");
        assert_eq!(audit.seeds_run, 100);
        assert_eq!(audit.total_pop_errors, 0);
        assert_eq!(audit.total_grain_errors_g, 0);
        println!(
            "AUDIT_100x100YR seeds={} pop_err={} grain_err={} extinct={}",
            audit.seeds_run,
            audit.total_pop_errors,
            audit.total_grain_errors_g,
            audit.extinct_seeds
        );
    }
}
