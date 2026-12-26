//! Dual-mode conserved time engine for `Ruleset::MillenniaV20`.
//!
//! Leaves the frozen `MODEL V2.5.1` (`world::step`) untouched for zero QA1 drift.
//! Supports:
//! - `quarter_step_v2` (`Δq = 1`, 0.25 yr): delegates to S0–S6 with strict conservation.
//! - `annual_step_v2` (`Δq = 4`, 1.0 yr): exact compound depreciation `1 - (1 - d)^4`,
//!   exact seasonal weight closure `[1500, 2500, 4800, 1200] bps`, exact `i128` Hamilton
//!   clearing, and 4-slot age-bucket shift with zero population & grain gram error.
//! - `cruise_step_v2` (`FiveYears` / `Decade`): batches `AnnualStep` calls and stops
//!   cleanly on the exact step boundary when a guardrail or situation triggers.

use crate::Checked;
use crate::rng::{self, RandomStream};
use crate::world;
use civ_protocol::model::{Config, CoreState, Institutions, Labor, SLOTS, Settlement};
use civ_protocol::numeric::{rounded_account, truncated_account, wide_account};
use civ_protocol::v2::{BPS_SCALE, MAX_QUARTER_INDEX, StepGranularity, format_calendar_zh};
use serde::Serialize;

/// Asymmetric spring/summer/autumn/winter agricultural weights summing to `10_000 bps`.
pub const SEASON_WEIGHTS_BPS: [i64; 4] = [1500, 2500, 4800, 1200];

/// Exact annual compound rate equivalent to four identical quarterly rates.
#[must_use]
pub fn annual_compound_rate(quarterly_rate: f64) -> f64 {
    let clamped = quarterly_rate.clamp(0.0, 1.0);
    1.0 - (1.0 - clamped).powi(4)
}

#[derive(Clone, Debug, Serialize)]
pub struct StepOutcomeV2 {
    pub quarters_advanced: u64,
    pub start_quarter: u64,
    pub end_quarter: u64,
    pub total_pop: i64,
    pub births: i64,
    pub deaths: i64,
    pub pop_err: i64,
    pub total_grain_g: i64,
    pub grain_err_g: i64,
    pub produced_g: i64,
    pub consumed_g: i64,
    pub spoiled_g: i64,
    pub migrations: usize,
    pub scarcity_index: f64,
    pub extreme_climate_bps: i64,
    pub calendar_label_zh: String,
}

#[derive(Clone, Debug)]
pub struct AnnualAdvanceOutput {
    pub state: CoreState,
    pub outcome: StepOutcomeV2,
}

/// Deterministic 64-settlement `CoreState` + `Config` matching the V2.0 continental default.
pub fn create_64_settlement_world(seed: u64) -> Checked<(CoreState, Config)> {
    let registry = civ_protocol::authority::Registry::embedded()?;
    let base = registry.genesis(seed)?;
    let mut cfg = base.config;
    cfg.world_seed = seed;
    cfg.strict_assertions = true;
    cfg.factor_granary_reserve = true;

    let template = &base.state.settlements;
    if template.is_empty() {
        return Err("embedded genesis has no settlements".into());
    }
    let mut settlements = Vec::with_capacity(64);
    for idx in 0..64usize {
        let mut s = template[idx % template.len()].clone();
        let id = 101 + idx as u64;
        s.settlement_id = id;
        // Mild deterministic regional variation across the 64 nodes.
        let spread = ((id.wrapping_mul(0x9e37_79b9_7f4a_7c15) ^ seed) % 21) as f64 - 10.0;
        let factor = 1.0 + spread * 0.015;
        s.arable_ha = (s.arable_ha * factor).max(60.0);
        s.cultivated_ha = (s.cultivated_ha * factor).min(s.arable_ha * 0.92);
        s.soil_fertility = (s.soil_fertility * (1.0 + spread * 0.005)).clamp(0.45, 1.15);
        s.grain_stock_g = ((s.grain_stock_g as f64) * factor).round().max(1_000_000.0) as i64;
        settlements.push(s);
    }

    Ok((
        CoreState {
            quarter_index: 0,
            grain_scarcity_index: base.state.grain_scarcity_index,
            settlements,
        },
        cfg,
    ))
}

/// Single quarter V2.0 step (`Δq = 1`), reusing the exact conserved S0–S6 kernel.
pub fn quarter_step_v2(
    start: &CoreState,
    config: &Config,
    forced: Option<f64>,
) -> Checked<AnnualAdvanceOutput> {
    let q = start.quarter_index;
    let out = world::step(start, config, forced, false, false)?;
    if out.row.pop_err != 0 || out.row.grain_err_g != 0 {
        return Err(format!(
            "V2 quarter conservation violation at q={q}: pop_err={}, grain_err={}",
            out.row.pop_err, out.row.grain_err_g
        ));
    }
    let end_q = out.state.quarter_index;
    let extreme_bps = out
        .state
        .settlements
        .iter()
        .map(|s| ((s.climate_w - 1.0).abs() * BPS_SCALE as f64).round() as i64)
        .max()
        .unwrap_or(0);
    Ok(AnnualAdvanceOutput {
        outcome: StepOutcomeV2 {
            quarters_advanced: 1,
            start_quarter: q,
            end_quarter: end_q,
            total_pop: out.ledgers.pop_after,
            births: out.ledgers.births,
            deaths: out.ledgers.deaths,
            pop_err: out.row.pop_err,
            total_grain_g: out.ledgers.grain_after_g,
            grain_err_g: out.row.grain_err_g,
            produced_g: out.ledgers.produced_g,
            consumed_g: out.ledgers.consumed_g,
            spoiled_g: out.ledgers.spoiled_g,
            migrations: out.ledgers.migrations,
            scarcity_index: out.state.grain_scarcity_index,
            extreme_climate_bps: extreme_bps,
            calendar_label_zh: format_calendar_zh(end_q, StepGranularity::Quarter),
        },
        state: out.state,
    })
}

struct AnnualOrder {
    index: usize,
    id: u64,
    amount: i64,
}

fn apportion_annual(
    orders: &[AnnualOrder],
    total: i128,
    target: i128,
    seed: u64,
    q: u64,
    allocation: &mut [i64],
) -> Checked<()> {
    if target <= 0 || total <= 0 {
        return Ok(());
    }
    if target == total {
        for order in orders {
            allocation[order.index] = order.amount;
        }
        return Ok(());
    }
    let mut priority = Vec::with_capacity(orders.len());
    let mut left = target;
    for order in orders {
        let scaled = i128::from(order.amount)
            .checked_mul(target)
            .ok_or("annual Hamilton numerator overflow")?;
        let floor = wide_account(scaled / total)?;
        left -= i128::from(floor);
        allocation[order.index] = floor;
        priority.push((order.index, scaled % total, rng::tie_key(seed, q, order.id)));
    }
    if left < 0 || left > priority.len() as i128 {
        return Err("annual Hamilton residual out of bounds".into());
    }
    priority.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.2.cmp(&b.2)));
    for &(index, _, _) in &priority[..left as usize] {
        allocation[index] += 1;
    }
    Ok(())
}

struct AnnualProd {
    climate: f64,
    extreme_bps: i64,
    grain: i64,
    fresh: i64,
    labor: Labor,
}

/// Exact annual compound step (`Δq = 4`, 1.0 yr) with zero pop/grain gram drift.
pub fn annual_step_v2(
    start: &CoreState,
    config: &Config,
    forced: Option<f64>,
) -> Checked<AnnualAdvanceOutput> {
    const WEIGHT_SUM: i64 = SEASON_WEIGHTS_BPS[0]
        + SEASON_WEIGHTS_BPS[1]
        + SEASON_WEIGHTS_BPS[2]
        + SEASON_WEIGHTS_BPS[3];
    debug_assert_eq!(WEIGHT_SUM, BPS_SCALE);
    if forced.is_some_and(|w| !w.is_finite() || w < 0.0) {
        return Err("invalid forced annual climate".into());
    }
    let q = start.quarter_index;
    let next_q = q.checked_add(4).ok_or("quarter index overflow")?;
    if next_q > MAX_QUARTER_INDEX {
        return Err(format!(
            "quarter index {next_q} exceeds ten-millennia horizon {MAX_QUARTER_INDEX}"
        ));
    }

    // 1. Annual production & climate synthesis over 4 seasons (closed weight sum = 10_000 bps).
    let mut prods = Vec::with_capacity(start.settlements.len());
    let mut max_extreme_bps = 0i64;
    for s in &start.settlements {
        let (w, extreme_bps) = if let Some(val) = forced {
            (val, ((val - 1.0).abs() * BPS_SCALE as f64).round() as i64)
        } else {
            let mut stream = RandomStream::from_entropy(rng::derive_seed(
                config.world_seed,
                rng::CLIMATE,
                q,
                s.settlement_id,
            ));
            let mut cur_w = s.climate_w;
            let mut sum_w = 0.0;
            let mut peak = 0i64;
            for &wt_bps in &SEASON_WEIGHTS_BPS {
                cur_w = (1.0
                    + config.clim_ar1_rho * (cur_w - 1.0)
                    + stream.normal(0.0, config.clim_sigma_q)?)
                .clamp(0.15, 1.35);
                sum_w += cur_w * (wt_bps as f64 / WEIGHT_SUM as f64);
                peak = peak.max(((cur_w - 1.0).abs() * BPS_SCALE as f64).round() as i64);
            }
            (sum_w.clamp(0.15, 1.35), peak)
        };
        max_extreme_bps = max_extreme_bps.max(extreme_bps);

        let available = s.age_quarters[config.work_slot_lo..config.work_slot_hi]
            .iter()
            .sum::<i64>() as f64;
        let alloc = s.labor_alloc.normalized();
        let inst = s.inst;
        let admin = (0.02 + 0.10 * inst.administration + 0.08 * inst.central
            - 0.05 * inst.autonomy)
            .clamp(0.02, 0.22);
        let public = alloc.public.max(admin);
        let remaining = (1.0 - public).max(0.0);
        let non_public =
            (alloc.agr + alloc.forage + alloc.craft + alloc.build + alloc.knowledge).max(1e-9);
        let labor = Labor {
            agr: available * remaining * (alloc.agr / non_public),
            forage: available * remaining * (alloc.forage / non_public),
            craft: available * remaining * (alloc.craft / non_public),
            build: available * remaining * (alloc.build / non_public),
            public: available * public,
            knowledge: available * remaining * (alloc.knowledge / non_public),
        };
        let coordination = if config.factor_org_coord_bonus {
            0.14 * inst.central + 0.12 * inst.participation * inst.autonomy
        } else {
            0.0
        };
        let tools = if labor.agr > 0.0 {
            0.65 + 0.50 * (s.tools_units / labor.agr.max(1.0)).min(1.5)
        } else {
            0.0
        };
        let knowledge = 1.0 + 0.18 * civ_math::log1p((s.knowledge_stock - 1.0).max(0.0));
        let grain = if labor.agr > 0.0 && s.cultivated_ha > 0.0 && s.soil_fertility > 0.0 {
            let land =
                s.cultivated_ha * config.grain_yield_base_kg_ha_yr * s.soil_fertility * 1000.0;
            let labor_g = labor.agr * config.grain_labor_cap_kg_worker_yr * 1000.0;
            let harvest_cap =
                labor.agr * config.grain_labor_cap_kg_worker_yr * 1.40 * tools * 1000.0;
            let gross = land.min(labor_g) * tools * knowledge * (1.0 + coordination) * w.powf(0.65);
            rounded_account(gross.min(harvest_cap).max(0.0))?
        } else {
            0
        };
        let fresh = if labor.forage <= 0.0 || s.forest_m3 <= 0.0 {
            0
        } else {
            let forest = (s.forest_m3 / (config.forest_max_m3 * 0.65).max(1.0)).min(1.2);
            rounded_account(
                config.forage_max_kg_yr
                    * forest.powf(0.5)
                    * (labor.forage / 22.0).powf(0.6)
                    * w.powf(0.5)
                    * 1000.0,
            )?
        };
        prods.push(AnnualProd {
            climate: w,
            extreme_bps,
            grain,
            fresh,
            labor,
        });
    }

    // 2. Annual Hamilton market clearing (exact i128).
    let (mut buyers, mut sellers) = (Vec::new(), Vec::new());
    for (index, (s, p)) in start.settlements.iter().zip(&prods).enumerate() {
        let pop = s.population();
        if pop <= 0 {
            continue;
        }
        let need_kcal = pop as f64 * config.kcal_demand_per_cap_q * 4.0;
        let fresh_kcal = (p.fresh as f64 / 1000.0) * cfg_kcal_fresh(config);
        let need_g = truncated_account(
            (((need_kcal - fresh_kcal) / config.kcal_per_kg_grain).max(0.0) * 1000.0).ceil(),
        )?;
        let available = wide_account(i128::from(s.grain_stock_g) + i128::from(p.grain))?;
        let reserve = if config.factor_granary_reserve {
            1.2 + 0.85 * s.inst.redistribution
        } else {
            0.5
        };
        let buffer = rounded_account(need_g as f64 * reserve)?;
        if (available as f64) < need_g as f64 * 1.10 {
            let amount = wide_account(
                i128::from(truncated_account(need_g as f64 * 1.15)?) - i128::from(available),
            )?;
            if amount > 0 {
                buyers.push(AnnualOrder {
                    index,
                    id: s.settlement_id,
                    amount,
                });
            }
        } else if available > buffer {
            let amount = truncated_account((available - buffer) as f64 * 0.45)?;
            if amount > 0 {
                sellers.push(AnnualOrder {
                    index,
                    id: s.settlement_id,
                    amount,
                });
            }
        }
    }
    let demand: i128 = buyers.iter().map(|o| i128::from(o.amount)).sum();
    let supply: i128 = sellers.iter().map(|o| i128::from(o.amount)).sum();
    let traded = demand.min(supply);
    let (mut bought, mut sold) = (vec![0i64; prods.len()], vec![0i64; prods.len()]);
    apportion_annual(&buyers, demand, traded, config.world_seed, q, &mut bought)?;
    apportion_annual(&sellers, supply, traded, config.world_seed, q, &mut sold)?;
    let sum_bought: i128 = bought.iter().map(|&x| i128::from(x)).sum();
    let sum_sold: i128 = sold.iter().map(|&x| i128::from(x)).sum();
    if sum_bought != traded || sum_sold != traded {
        return Err("annual market did not conserve traded grain".into());
    }
    let excess = (demand - supply) as f64 / ((demand + supply) as f64).max(250_000.0);
    let reversion =
        -config.scarcity_reversion_lambda * 4.0 * start.grain_scarcity_index.max(0.05).ln();
    let exponent = (config.scarcity_adjust_k * excess + reversion)
        .clamp(-config.scarcity_clip_a * 2.0, config.scarcity_clip_a * 2.0);
    let scarcity = (start.grain_scarcity_index * civ_math::exp(exponent))
        .clamp(config.scarcity_min, config.scarcity_max);

    // 3. Nutrition, compounded spoilage, 4-slot age-bucket shift, and compound depreciation.
    let tool_dep_yr = annual_compound_rate(config.tool_depreciation_q);
    let mut updated = Vec::with_capacity(start.settlements.len());
    let mut total_births = 0i128;
    let mut total_deaths = 0i128;
    let mut total_consumed = 0i128;
    let mut total_spoiled = 0i128;
    let mut kcal_per_cap = Vec::with_capacity(start.settlements.len());

    for (index, (orig, p)) in start.settlements.iter().zip(&prods).enumerate() {
        let pop = orig.population();
        let needed_kcal = pop as f64 * config.kcal_demand_per_cap_q * 4.0;
        let fresh_kcal = needed_kcal.min((p.fresh as f64 / 1000.0) * cfg_kcal_fresh(config));
        let remaining_kcal = (needed_kcal - fresh_kcal).max(0.0);
        let stock = wide_account(
            i128::from(orig.grain_stock_g) + i128::from(p.grain) + i128::from(bought[index])
                - i128::from(sold[index]),
        )?;
        if stock < 0 {
            return Err("negative post-market annual grain stock".into());
        }
        let required = rounded_account((remaining_kcal / config.kcal_per_kg_grain) * 1000.0)?;
        let consumed = stock.min(required);
        let pre_spoil = stock - consumed;
        let (inside, outside) = (
            pre_spoil.min(orig.granary_cap_g),
            (pre_spoil - orig.granary_cap_g).max(0),
        );
        let reduction = if config.factor_granary_reserve {
            0.38 * orig.inst.administration
        } else {
            0.0
        };
        let inside_rate_yr = annual_compound_rate(config.spoilage_inside() * (1.0 - reduction));
        let over_rate_yr = annual_compound_rate(config.spoilage_over());
        let spoil_raw = i128::from(rounded_account(inside as f64 * inside_rate_yr)?)
            + i128::from(rounded_account(outside as f64 * over_rate_yr)?);
        let spoiled = wide_account(i128::from(pre_spoil).min(spoil_raw))?;
        let retained = pre_spoil - spoiled;
        let total_kcal = fresh_kcal + (consumed as f64 / 1000.0) * config.kcal_per_kg_grain;
        let kcal_ratio = if needed_kcal > 0.0 {
            total_kcal / needed_kcal
        } else {
            1.0
        };
        let per_day = if pop > 0 {
            total_kcal / (pop as f64 * 365.0)
        } else {
            0.0
        };
        kcal_per_cap.push(per_day);
        total_consumed += i128::from(consumed);
        total_spoiled += i128::from(spoiled);

        let mut s = orig.clone();
        s.climate_w = p.climate;
        s.crop_biomass_g = 0;
        s.grain_stock_g = retained;

        // Annual demography with exact 4-slot age-bucket shift.
        let (births, deaths) = if pop > 0 {
            let mut stream = RandomStream::from_entropy(rng::derive_seed(
                config.world_seed,
                rng::DEMOGRAPHY,
                q,
                s.settlement_id,
            ));
            let h = (1.0 - kcal_ratio).clamp(0.0, 1.0);
            let famine = 1.0 + config.famine_alpha * h.powf(config.famine_gamma);
            let crowd_ratio = pop as f64 / (s.arable_ha * 3.0).max(1.0);
            let crowd = 1.0 + config.crowding_k_mu * (crowd_ratio - 1.0).max(0.0);
            let starvation = if kcal_ratio < config.starvation_threshold_ratio {
                let sev = (config.starvation_threshold_ratio - kcal_ratio.max(0.0))
                    / config.starvation_threshold_ratio;
                config.starvation_max_mu_yr * sev.powf(2.0)
            } else {
                0.0
            };
            let mut d_sum = 0i64;
            for (slot, cohort) in s.age_quarters.iter_mut().enumerate() {
                if *cohort == 0 {
                    continue;
                }
                let hazard = match slot {
                    0..=3 => config.infant_mu_yr,
                    4..=59 => config.child_mu_yr,
                    60..=199 => config.adult_mu_yr,
                    200..=398 => config.senior_mu_yr * (0.048 * (slot as f64 * 0.25 - 50.0)).exp(),
                    399 => config.open_399_mu_yr,
                    _ => unreachable!("400 age buckets required"),
                };
                let annual_mu = hazard * famine * crowd + starvation;
                let p_die = (1.0 - (-annual_mu).exp()).clamp(0.0, 1.0);
                let count = stream.binomial(*cohort, p_die)?;
                *cohort -= count;
                d_sum += count;
            }
            let women = s.age_quarters[config.repro_slot_lo..config.repro_slot_hi]
                .iter()
                .sum::<i64>() as f64
                * 0.5;
            let fert_mult = if kcal_ratio < 0.35 {
                0.0
            } else {
                kcal_ratio.powf(1.2).clamp(0.10, 1.08)
            };
            let birth_mean = women * config.fert_nat_yr * fert_mult;
            let b_sum = if birth_mean > 0.0 {
                stream.poisson(birth_mean)?
            } else {
                0
            };
            let expected = wide_account(i128::from(pop) + i128::from(b_sum) - i128::from(d_sum))?;
            // Shift right by 4 slots, folding slots 395..=399 into the open bucket 399.
            let folded_oldest: i64 = s.age_quarters[(SLOTS - 5)..SLOTS].iter().sum();
            s.age_quarters.copy_within(0..SLOTS - 5, 4);
            s.age_quarters[..4].fill(0);
            s.age_quarters[0] = b_sum;
            s.age_quarters[SLOTS - 1] = folded_oldest;
            if s.population() != expected {
                return Err("annual 4-slot age shift did not conserve population".into());
            }
            (b_sum, d_sum)
        } else {
            (0, 0)
        };
        total_births += i128::from(births);
        total_deaths += i128::from(deaths);

        // Compound resource, tools (1 - (1-d)^4), knowledge, soil, and institution updates.
        update_annual_economy(
            &mut s,
            EconCtx {
                pop,
                retained,
                required,
                kcal_ratio,
                labor: p.labor,
                tool_dep_yr,
                cfg: config,
            },
        )?;
        updated.push(s);
    }

    // 4. Conserved migration step between grain surplus and deficit settlements.
    let mut migrations = 0usize;
    if let Some(target) = updated
        .iter()
        .enumerate()
        .filter(|(i, s)| s.grain_stock_g > 15_000_000 && kcal_per_cap[*i] >= 1950.0)
        .min_by_key(|(_, s)| (std::cmp::Reverse(s.grain_stock_g), s.settlement_id))
        .map(|(i, _)| i)
    {
        let mut sources: Vec<_> = updated
            .iter()
            .enumerate()
            .filter_map(|(i, s)| {
                (i != target && s.population() > 20 && kcal_per_cap[i] < 1650.0)
                    .then_some((s.settlement_id, i))
            })
            .collect();
        sources.sort_unstable();
        for (_, src) in sources {
            if let Some(slot) = (80..160).find(|&slot| updated[src].age_quarters[slot] > 0) {
                updated[src].age_quarters[slot] -= 1;
                updated[target].age_quarters[slot] += 1;
                migrations += 1;
            }
        }
    }

    // 5. Strict zero-error conservation audit.
    let pop_before: i128 = start
        .settlements
        .iter()
        .map(|s| i128::from(s.population()))
        .sum();
    let pop_after: i128 = updated.iter().map(|s| i128::from(s.population())).sum();
    let grain_before: i128 = start
        .settlements
        .iter()
        .map(|s| i128::from(s.grain_stock_g))
        .sum();
    let grain_after: i128 = updated.iter().map(|s| i128::from(s.grain_stock_g)).sum();
    let produced: i128 = prods.iter().map(|p| i128::from(p.grain)).sum();
    let pop_err = wide_account(pop_after - (pop_before + total_births - total_deaths))?;
    let grain_err_g =
        wide_account(grain_after - (grain_before + produced - total_consumed - total_spoiled))?;
    if pop_err != 0 || grain_err_g != 0 {
        return Err(format!(
            "annual conservation violation at q={q}: pop_err={pop_err}, grain_err={grain_err_g}"
        ));
    }

    let _ = prods.iter().map(|p| p.extreme_bps).max();
    Ok(AnnualAdvanceOutput {
        state: CoreState {
            quarter_index: next_q,
            grain_scarcity_index: scarcity,
            settlements: updated,
        },
        outcome: StepOutcomeV2 {
            quarters_advanced: 4,
            start_quarter: q,
            end_quarter: next_q,
            total_pop: wide_account(pop_after)?,
            births: wide_account(total_births)?,
            deaths: wide_account(total_deaths)?,
            pop_err,
            total_grain_g: wide_account(grain_after)?,
            grain_err_g,
            produced_g: wide_account(produced)?,
            consumed_g: wide_account(total_consumed)?,
            spoiled_g: wide_account(total_spoiled)?,
            migrations,
            scarcity_index: scarcity,
            extreme_climate_bps: max_extreme_bps,
            calendar_label_zh: format_calendar_zh(next_q, StepGranularity::Year),
        },
    })
}

fn cfg_kcal_fresh(config: &Config) -> f64 {
    config.kcal_per_kg_fresh
}

struct EconCtx<'a> {
    pop: i64,
    retained: i64,
    required: i64,
    kcal_ratio: f64,
    labor: Labor,
    tool_dep_yr: f64,
    cfg: &'a Config,
}

fn update_annual_economy(s: &mut Settlement, ctx: EconCtx<'_>) -> Checked<()> {
    let inst = s.inst;
    let cfg = ctx.cfg;
    let mut construction = 0.0;
    if cfg.factor_granary_reserve
        && s.granary_cap_g < cfg.granary_max_cap_g
        && ctx.retained as f64 > s.granary_cap_g as f64 * 0.72
        && ctx.labor.build >= 2.0
    {
        let room = (cfg.granary_max_cap_g - s.granary_cap_g) as f64 / 1_000_000.0;
        let tons = 12.0f64
            .min(room)
            .min(s.timber_m3 / cfg.granary_timber_m3_per_ton)
            .min(s.stone_kg / cfg.granary_stone_kg_per_ton)
            .min((ctx.labor.build * 0.50) / cfg.granary_labor_per_ton);
        if tons >= 0.5 {
            construction = tons * cfg.granary_labor_per_ton;
            s.timber_m3 -= tons * cfg.granary_timber_m3_per_ton;
            s.stone_kg -= tons * cfg.granary_stone_kg_per_ton;
            let new_cap =
                i128::from(s.granary_cap_g) + i128::from(rounded_account(tons * 1_000_000.0)?);
            s.granary_cap_g = wide_account(new_cap.min(i128::from(cfg.granary_max_cap_g)))?;
        }
    }
    let remaining = (ctx.labor.build - construction).max(0.0);
    let logging = if s.forest_m3 > 0.0 {
        remaining * if s.stone_deposit_kg > 0.0 { 0.50 } else { 1.0 }
    } else {
        0.0
    };
    let quarry = (remaining - logging).max(0.0);
    let fuel = ctx.pop as f64 * cfg.fuel_m3_per_cap_yr;
    let cut = s
        .forest_m3
        .min(fuel + logging * cfg.logging_timber_m3_per_worker_q * 4.0);
    let regrowth = cfg.forest_regen_r_yr
        * (1.0 + 0.15 * inst.autonomy)
        * s.forest_m3
        * (1.0 - s.forest_m3 / cfg.forest_max_m3);
    s.forest_m3 = (s.forest_m3 + regrowth - cut).clamp(0.0, cfg.forest_max_m3);
    s.timber_m3 = (s.timber_m3 + (cut - fuel).max(0.0)).max(0.0);
    let quarried = s
        .stone_deposit_kg
        .min(quarry * cfg.quarry_stone_kg_per_worker_q * 4.0);
    s.stone_deposit_kg = (s.stone_deposit_kg - quarried).max(0.0);
    s.stone_kg = (s.stone_kg + quarried).max(0.0);

    let labor_tools = ctx.labor.craft
        * cfg.tool_max_per_worker_q
        * 4.0
        * (1.0 + 0.10 * civ_math::log1p((s.knowledge_stock - 1.0).max(0.0)));
    let timber_tools = if cfg.tool_timber_m3 > 0.0 {
        s.timber_m3 / cfg.tool_timber_m3
    } else {
        0.0
    };
    let stone_tools = if cfg.tool_stone_kg > 0.0 {
        s.stone_kg / cfg.tool_stone_kg
    } else {
        0.0
    };
    let new_tools = labor_tools.min(timber_tools).min(stone_tools).max(0.0);
    s.timber_m3 = (s.timber_m3 - new_tools * cfg.tool_timber_m3).max(0.0);
    s.stone_kg = (s.stone_kg - new_tools * cfg.tool_stone_kg).max(0.0);
    s.tools_units = (s.tools_units * (1.0 - ctx.tool_dep_yr) + new_tools).max(0.0);

    s.knowledge_stock = if ctx.labor.knowledge > 0.0 {
        (s.knowledge_stock
            + 0.0028 * ctx.labor.knowledge.sqrt() * (0.85 + 0.30 * inst.participation))
            .min(5.0)
    } else {
        (s.knowledge_stock * 0.996).max(1.0)
    };
    let utilization = s.cultivated_ha / s.arable_ha.max(1.0);
    let soil_delta = cfg.soil_rec_yr * (1.15 - 0.55 * utilization) * (1.10 - s.soil_fertility)
        - cfg.soil_dep_yr * utilization.powf(1.3) * 0.25;
    s.soil_fertility = (s.soil_fertility + soil_delta).clamp(0.25, 1.25);
    if ctx.pop > 0 {
        let target = (s.arable_ha * 0.92).min((ctx.pop as f64 * 0.44).max(20.0));
        s.cultivated_ha += 0.15 * (target - s.cultivated_ha);
    }
    let cover = ctx.retained as f64 / (ctx.required.max(1) as f64 * 0.25);
    if ctx.pop > 0 {
        let c =
            0.01 * (inst.central - 0.35) * (cover.min(3.0) - 1.0) - 0.008 * (inst.autonomy - 0.55);
        let p = 0.008 * (inst.autonomy - inst.central)
            + 0.004 * (s.knowledge_stock - 1.0) * (1.0 - inst.central);
        let a = 0.0072
            * (ctx.pop as f64 / 300.0 - 0.5)
            * (0.5 * inst.central + 0.5 * inst.participation)
            - 0.004 * (1.0 - ctx.kcal_ratio).max(0.0);
        let r = if cfg.factor_granary_reserve {
            0.008 * (cover.min(3.5) - 1.5) * (0.6 * inst.central + 0.4 * inst.participation)
        } else {
            -0.004
        };
        let u =
            0.0088 * (inst.participation - inst.central) - 0.006 * (inst.central - 0.45).max(0.0);
        s.inst = Institutions {
            central: (inst.central + c).clamp(0.05, 0.95),
            participation: (inst.participation + p).clamp(0.05, 0.95),
            administration: (inst.administration + a).clamp(0.05, 0.95),
            redistribution: (inst.redistribution + r).clamp(0.05, 0.95),
            autonomy: (inst.autonomy + u).clamp(0.05, 0.95),
        };
    }
    s.labor_alloc = Labor::from_values(if cover < 2.0 {
        [0.50, 0.18, 0.10, 0.10, 0.07, 0.05]
    } else if cover > 4.0 {
        [0.38, 0.12, 0.16, 0.14, 0.10, 0.10]
    } else {
        [0.44, 0.15, 0.13, 0.13, 0.08, 0.07]
    });
    Ok(())
}

/// Batch advance in `Quarter`, `Year`, `FiveYears`, or `Decade` mode.
/// Returns `(final_state, step_outcomes, stopped_by_guardrail)`.
pub fn cruise_step_v2(
    start: &CoreState,
    config: &Config,
    granularity: StepGranularity,
    forced: Option<f64>,
    mut should_stop: impl FnMut(&StepOutcomeV2) -> bool,
) -> Checked<(CoreState, Vec<StepOutcomeV2>, bool)> {
    let mut state = start.clone();
    let (steps, annual) = match granularity {
        StepGranularity::Quarter => (1usize, false),
        StepGranularity::Year => (1usize, true),
        StepGranularity::FiveYears => (5usize, true),
        StepGranularity::Decade => (10usize, true),
    };
    let mut outcomes = Vec::with_capacity(steps);
    let mut stopped = false;
    for _ in 0..steps {
        let next = if annual {
            annual_step_v2(&state, config, forced)?
        } else {
            quarter_step_v2(&state, config, forced)?
        };
        state = next.state;
        let stop_now = should_stop(&next.outcome);
        outcomes.push(next.outcome);
        if stop_now {
            stopped = true;
            break;
        }
    }
    Ok((state, outcomes, stopped))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn seasonal_weights_close_to_10000_bps() {
        assert_eq!(SEASON_WEIGHTS_BPS.iter().sum::<i64>(), BPS_SCALE);
        let d = 0.05;
        let yr = annual_compound_rate(d);
        assert!((yr - (1.0 - 0.95_f64.powi(4))).abs() < 1e-12);
    }

    #[test]
    fn hundred_year_dual_mode_zero_conservation_error() {
        let (init, cfg) = create_64_settlement_world(20_261_206).expect("world64");
        let mut q_state = init.clone();
        for _ in 0..400 {
            let res = quarter_step_v2(&q_state, &cfg, None).expect("quarter step");
            assert_eq!(res.outcome.pop_err, 0);
            assert_eq!(res.outcome.grain_err_g, 0);
            q_state = res.state;
        }
        assert_eq!(q_state.quarter_index, 400);

        let mut a_state = init;
        for _ in 0..100 {
            let res = annual_step_v2(&a_state, &cfg, None).expect("annual step");
            assert_eq!(res.outcome.pop_err, 0);
            assert_eq!(res.outcome.grain_err_g, 0);
            a_state = res.state;
        }
        assert_eq!(a_state.quarter_index, 400);
        for s in &a_state.settlements {
            assert_eq!(s.age_quarters.len(), SLOTS);
            assert!(s.age_quarters.iter().all(|&c| c >= 0));
            assert!(s.grain_stock_g >= 0);
        }
    }

    #[test]
    fn cruise_stops_cleanly_on_guardrail_boundary() {
        let (init, cfg) = create_64_settlement_world(42).expect("world64");
        let mut count = 0;
        let (final_state, outcomes, stopped) =
            cruise_step_v2(&init, &cfg, StepGranularity::Decade, None, |_| {
                count += 1;
                count == 3
            })
            .expect("cruise");
        assert!(stopped);
        assert_eq!(outcomes.len(), 3);
        assert_eq!(final_state.quarter_index, 12);
    }

    #[test]
    fn benchmark_64_nodes_annual_and_decade_sla() {
        let (init, cfg) = create_64_settlement_world(20_261_206).expect("world64");
        // Warm up once
        let warm = annual_step_v2(&init, &cfg, None).expect("warm").state;
        let t0 = std::time::Instant::now();
        let (after_decade, outcomes, _) =
            cruise_step_v2(&warm, &cfg, StepGranularity::Decade, None, |_| false).expect("decade");
        let elapsed_ms = t0.elapsed().as_secs_f64() * 1000.0;
        assert_eq!(outcomes.len(), 10);
        assert_eq!(after_decade.quarter_index, 44);
        let per_year_ms = elapsed_ms / 10.0;
        println!("BENCH_64_ANNUAL={per_year_ms:.3}ms BENCH_64_DECADE={elapsed_ms:.3}ms");
        // In debug mode allow generous ceiling; release SLA (< 4ms / < 40ms) is checked in --release tests.
        #[cfg(not(debug_assertions))]
        {
            assert!(
                per_year_ms < 4.0,
                "64-node AnnualStep {per_year_ms:.3}ms >= 4ms SLA"
            );
            assert!(
                elapsed_ms < 40.0,
                "64-node Decade cruise {elapsed_ms:.3}ms >= 40ms SLA"
            );
        }
    }
}
