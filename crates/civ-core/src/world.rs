//! DEC-0010-R1 QA-H1, frozen V2.5.1 quarterly kernel. The input is immutable
//! throughout S0–S5. The caller publishes S6 only after both ledgers balance.

use crate::Checked;
use crate::rng::{self, RandomStream};
use civ_protocol::model::{Config, CoreState, Institutions, Labor, SLOTS, Settlement, Telemetry};
use civ_protocol::numeric::{round_decimal, rounded_account, truncated_account, wide_account};
use civ_protocol::render::{MigrationEvent, QuarterObservations, SettlementQuarterView};
use rayon::prelude::*;
use serde::Serialize;

#[derive(Clone, Debug, Serialize)]
pub struct RngIdentity {
    pub stream_id: u64,
    pub settlement_id: u64,
    pub seed_128: String,
    pub initial_state: String,
    pub inc: String,
    pub end_state: String,
    pub raw_words: u64,
    pub has_uint32: bool,
    pub uinteger: u32,
}

struct QuarterStream {
    seed: u128,
    initial: rng::PcgState,
    stream_id: u64,
    settlement_id: u64,
    rng: RandomStream,
}

impl QuarterStream {
    fn new(config: &Config, stream_id: u64, quarter: u64, settlement_id: u64) -> Self {
        let seed = rng::derive_seed(config.world_seed, stream_id, quarter, settlement_id);
        let rng = RandomStream::from_entropy(seed);
        Self {
            seed,
            initial: rng.state(),
            stream_id,
            settlement_id,
            rng,
        }
    }

    fn identity(&self) -> RngIdentity {
        let end = self.rng.state();
        RngIdentity {
            stream_id: self.stream_id,
            settlement_id: self.settlement_id,
            seed_128: self.seed.to_string(),
            initial_state: self.initial.state.to_string(),
            inc: end.increment.to_string(),
            end_state: end.state.to_string(),
            raw_words: self.rng.raw_words(),
            has_uint32: end.has_uint32,
            uinteger: end.uinteger,
        }
    }
}

#[derive(Clone, Debug, Serialize)]
pub struct Row {
    pub quarter: u64,
    pub year_offset: f64,
    pub season: u64,
    pub total_pop: i64,
    pub births: i64,
    pub deaths: i64,
    pub pop_err: i64,
    pub total_grain_kg: f64,
    pub grain_err_g: i64,
    pub grain_scarcity_index: f64,
    pub pop_weighted_kcal_day: f64,
    pub distinct_archetypes_count: usize,
}

#[derive(Clone, Debug, Serialize)]
pub struct Ledgers {
    pub pop_before: i64,
    pub pop_after: i64,
    pub births: i64,
    pub deaths: i64,
    pub migrations: usize,
    pub grain_before_g: i64,
    pub grain_after_g: i64,
    pub produced_g: i64,
    pub consumed_g: i64,
    pub spoiled_g: i64,
    pub market_demand_g: i128,
    pub market_supply_g: i128,
    pub traded_g: i128,
}

pub struct StepOutput {
    pub state: CoreState,
    pub ui: Vec<Telemetry>,
    pub row: Row,
    pub ledgers: Ledgers,
    pub rng: Vec<RngIdentity>,
    pub observations: Option<QuarterObservations>,
}

struct Production {
    climate: f64,
    biomass: i64,
    grain: i64,
    fresh: i64,
    labor: Labor,
    rng: Option<RngIdentity>,
}

fn local_work<T: Sync, R: Send>(
    items: &[T],
    parallel: bool,
    f: impl Fn(usize, &T) -> Checked<R> + Send + Sync,
) -> Checked<Vec<R>> {
    if parallel && items.len() >= 32 {
        // Collect an indexed sequence, including errors, before reducing in reference order.
        let results: Vec<_> = items
            .par_iter()
            .enumerate()
            .map(|(i, item)| f(i, item))
            .collect();
        results.into_iter().collect()
    } else {
        items
            .iter()
            .enumerate()
            .map(|(i, item)| f(i, item))
            .collect()
    }
}

fn s1(
    s: &Settlement,
    config: &Config,
    q: u64,
    forced: Option<f64>,
    trace: bool,
) -> Checked<Production> {
    let (w, rng) = if let Some(value) = forced {
        (value, None)
    } else {
        let mut climate = QuarterStream::new(config, rng::CLIMATE, q, s.settlement_id);
        let w = (1.0
            + config.clim_ar1_rho * (s.climate_w - 1.0)
            + climate.rng.normal(0.0, config.clim_sigma_q)?)
        .clamp(0.15, 1.35);
        (w, trace.then(|| climate.identity()))
    };
    let available = s.age_quarters[config.work_slot_lo..config.work_slot_hi]
        .iter()
        .sum::<i64>() as f64;
    let alloc = s.labor_alloc.normalized();
    let inst = s.inst;
    let admin = (0.02 + 0.10 * inst.administration + 0.08 * inst.central - 0.05 * inst.autonomy)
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
    if labor.values().iter().sum::<f64>() > available + 1e-6 {
        return Err("labor allocation exceeded availability".into());
    }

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
    let crop = s.crop_biomass_g;
    let (biomass, grain) = match q % 4 {
        0 if labor.agr > 0.0 && s.cultivated_ha > 0.0 && s.soil_fertility > 0.0 => {
            let land =
                s.cultivated_ha * config.grain_yield_base_kg_ha_yr * s.soil_fertility * 1000.0;
            let labor_g = labor.agr * config.grain_labor_cap_kg_worker_yr * 1000.0;
            (
                rounded_account(
                    land.min(labor_g)
                        * tools
                        * knowledge
                        * (1.0 + coordination)
                        * 0.55
                        * w.powf(0.5),
                )?,
                0,
            )
        }
        1 if crop > 0 && labor.agr > 0.0 => {
            let tend = (labor.agr / (s.cultivated_ha * 0.45).max(1.0))
                .powf(0.35)
                .min(1.15);
            (
                wide_account(
                    i128::from(crop)
                        + i128::from(rounded_account(crop as f64 * 0.85 * tend * w.powf(0.75))?),
                )?,
                0,
            )
        }
        1 => (rounded_account(crop as f64 * 0.60)?, 0),
        2 if crop > 0 && labor.agr > 0.0 => (
            0,
            crop.min(rounded_account(
                labor.agr * config.grain_labor_cap_kg_worker_yr * 1.40 * tools * 1000.0,
            )?),
        ),
        _ => (0, 0),
    };
    let fresh = if labor.forage <= 0.0 || s.forest_m3 <= 0.0 {
        0
    } else {
        let forest = (s.forest_m3 / (config.forest_max_m3 * 0.65).max(1.0)).min(1.2);
        rounded_account(
            (config.forage_max_kg_yr * config.dt_years)
                * forest.powf(0.5)
                * (labor.forage / 22.0).powf(0.6)
                * w.powf(0.5)
                * 1000.0,
        )?
    };
    if biomass < 0 || grain < 0 || fresh < 0 {
        return Err("negative harvest or biomass".into());
    }
    Ok(Production {
        climate: w,
        biomass,
        grain,
        fresh,
        labor,
        rng,
    })
}

struct Order {
    index: usize,
    id: u64,
    amount: i64,
}

/// Frozen Hamilton rule. Compare equal remainders by the raw personalized
/// BLAKE2b byte sequence, preserving insertion order on a digest collision.
fn apportion(
    orders: &[Order],
    total: i128,
    target: i128,
    seed: u64,
    q: u64,
    allocation: &mut [i64],
) -> Checked<()> {
    if target <= 0 {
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
            .ok_or("Hamilton numerator overflow")?;
        let floor = wide_account(scaled / total)?;
        left -= i128::from(floor);
        allocation[order.index] = floor;
        priority.push((order.index, scaled % total, rng::tie_key(seed, q, order.id)));
    }
    if left < 0 || left > priority.len() as i128 {
        return Err("Hamilton residual exceeded order count".into());
    }
    priority.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.2.cmp(&b.2)));
    for &(index, _, _) in &priority[..left as usize] {
        allocation[index] += 1;
    }
    Ok(())
}

struct Market {
    bought: Vec<i64>,
    sold: Vec<i64>,
    demand: i128,
    supply: i128,
    traded: i128,
    scarcity: f64,
}

fn s2(start: &CoreState, supplies: &[Production], cfg: &Config) -> Checked<Market> {
    let q = start.quarter_index;
    let harvest = match (6 - q % 4) % 4 {
        0 => 4.0,
        t => t as f64,
    };
    let (mut buyers, mut sellers) = (Vec::new(), Vec::new());
    for (index, (s, p)) in start.settlements.iter().zip(supplies).enumerate() {
        let pop = s.population();
        if pop <= 0 {
            continue;
        }
        let need_kcal = pop as f64 * cfg.kcal_demand_per_cap_q;
        let fresh_kcal = (p.fresh as f64 / 1000.0) * cfg.kcal_per_kg_fresh;
        let need_g = truncated_account(
            (((need_kcal - fresh_kcal) / cfg.kcal_per_kg_grain).max(0.0) * 1000.0).ceil(),
        )?;
        let available = wide_account(i128::from(s.grain_stock_g) + i128::from(p.grain))?;
        let reserve = if cfg.factor_granary_reserve {
            1.2 + 3.5 * s.inst.redistribution
        } else {
            1.0
        };
        let buffer = rounded_account(need_g as f64 * harvest.max(reserve))?;
        let id = s.settlement_id;
        if (available as f64) < need_g as f64 * 1.15 {
            let amount = wide_account(
                i128::from(truncated_account(need_g as f64 * 1.25)?) - i128::from(available),
            )?;
            if amount > 0 {
                buyers.push(Order { index, id, amount });
            }
        } else if available > buffer {
            let amount = truncated_account((available - buffer) as f64 * 0.45)?;
            if amount > 0 {
                sellers.push(Order { index, id, amount });
            }
        }
    }
    let demand: i128 = buyers.iter().map(|o| i128::from(o.amount)).sum();
    let supply: i128 = sellers.iter().map(|o| i128::from(o.amount)).sum();
    let traded = demand.min(supply);
    let (mut bought, mut sold) = (vec![0; supplies.len()], vec![0; supplies.len()]);
    apportion(&buyers, demand, traded, cfg.world_seed, q, &mut bought)?;
    apportion(&sellers, supply, traded, cfg.world_seed, q, &mut sold)?;
    let allocated = |amount: &[i64]| amount.iter().map(|&n| i128::from(n)).sum::<i128>();
    if allocated(&bought) != traded || allocated(&sold) != traded {
        return Err("market did not conserve traded grain".into());
    }
    let excess = (demand - supply) as f64 / ((demand + supply) as f64).max(250_000.0);
    let reversion = -cfg.scarcity_reversion_lambda * start.grain_scarcity_index.max(0.05).ln();
    let exponent = (cfg.scarcity_adjust_k * excess + reversion)
        .clamp(-cfg.scarcity_clip_a, cfg.scarcity_clip_a);
    let scarcity = (start.grain_scarcity_index * civ_math::exp(exponent))
        .clamp(cfg.scarcity_min, cfg.scarcity_max);
    Ok(Market {
        bought,
        sold,
        demand,
        supply,
        traded,
        scarcity,
    })
}

struct Food {
    retained: i64,
    required: i64,
    consumed: i64,
    spoiled: i64,
    kcal_ratio: f64,
    per_day: f64,
}

fn nutrition(
    s: &Settlement,
    production: &Production,
    pop: i64,
    bought: i64,
    sold: i64,
    cfg: &Config,
) -> Checked<Food> {
    let needed = pop as f64 * cfg.kcal_demand_per_cap_q;
    let fresh = needed.min((production.fresh as f64 / 1000.0) * cfg.kcal_per_kg_fresh);
    let remaining = (needed - fresh).max(0.0);
    let stock = wide_account(
        i128::from(s.grain_stock_g) + i128::from(production.grain) + i128::from(bought)
            - i128::from(sold),
    )?;
    if stock < 0 {
        return Err("negative post-market stock".into());
    }
    let required = rounded_account((remaining / cfg.kcal_per_kg_grain) * 1000.0)?;
    let consumed = stock.min(required);
    let pre_spoil = stock - consumed;
    let (inside, outside) = (
        pre_spoil.min(s.granary_cap_g),
        (pre_spoil - s.granary_cap_g).max(0),
    );
    let reduction = if cfg.factor_granary_reserve {
        0.38 * s.inst.administration
    } else {
        0.0
    };
    let inside_rate = cfg.spoilage_inside() * (1.0 - reduction);
    let spoil = i128::from(rounded_account(inside as f64 * inside_rate)?)
        + i128::from(rounded_account(outside as f64 * cfg.spoilage_over())?);
    let spoiled = wide_account(i128::from(pre_spoil).min(spoil))?;
    let total = fresh + (consumed as f64 / 1000.0) * cfg.kcal_per_kg_grain;
    let kcal_ratio = if needed > 0.0 { total / needed } else { 1.0 };
    let per_day = if pop > 0 {
        total / (pop as f64 * 91.25)
    } else {
        0.0
    };
    Ok(Food {
        retained: pre_spoil - spoiled,
        required,
        consumed,
        spoiled,
        kcal_ratio,
        per_day,
    })
}

fn demography(
    s: &mut Settlement,
    pop: i64,
    food: &Food,
    config: &Config,
    stream: &mut RandomStream,
) -> Checked<(i64, i64)> {
    if pop == 0 {
        return Ok((0, 0));
    }
    let h = (1.0 - food.kcal_ratio).clamp(0.0, 1.0);
    let famine = 1.0 + config.famine_alpha * h.powf(config.famine_gamma);
    let crowd_ratio = pop as f64 / (s.arable_ha * 3.0).max(1.0);
    let crowd = 1.0 + config.crowding_k_mu * (crowd_ratio - 1.0).max(0.0);
    let starvation = if food.kcal_ratio < config.starvation_threshold_ratio {
        let severity = (config.starvation_threshold_ratio - food.kcal_ratio.max(0.0))
            / config.starvation_threshold_ratio;
        config.starvation_max_mu_yr * severity.powf(2.0)
    } else {
        0.0
    };
    let mut deaths = 0;
    // NumPy broadcasts into one vector call. Its C loop calls random_binomial
    // in slot order with the same binomial_t; the shared cache lives in stream.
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
            _ => unreachable!("snapshot validation requires exactly 400 slots"),
        };
        let annual = hazard * famine * crowd + starvation;
        let p = (1.0 - (-config.dt_years * annual).exp()).clamp(0.0, 1.0);
        let count = stream.binomial(*cohort, p)?;
        if !(0..=*cohort).contains(&count) {
            return Err("death count exceeds its cohort".into());
        }
        *cohort -= count;
        deaths += count;
    }
    let women = s.age_quarters[config.repro_slot_lo..config.repro_slot_hi]
        .iter()
        .sum::<i64>() as f64
        * 0.5;
    let nutrition = if food.kcal_ratio < 0.35 {
        0.0
    } else {
        food.kcal_ratio.powf(1.2).clamp(0.10, 1.08)
    };
    let mean = women * config.fert_nat_yr * config.dt_years * nutrition;
    let births = if mean > 0.0 { stream.poisson(mean)? } else { 0 };
    let expected = wide_account(i128::from(pop) + i128::from(births) - i128::from(deaths))?;
    let oldest = s.age_quarters[SLOTS - 1] + s.age_quarters[SLOTS - 2];
    s.age_quarters.copy_within(0..SLOTS - 2, 1);
    s.age_quarters[0] = births;
    s.age_quarters[SLOTS - 1] = oldest;
    if s.population() != expected {
        return Err("cohort transition did not conserve people".into());
    }
    Ok((births, deaths))
}

fn s4(s: &mut Settlement, pop: i64, food: &Food, labor: Labor, cfg: &Config) -> Checked<[f64; 3]> {
    let inst = s.inst;
    let mut construction = 0.0;
    if cfg.factor_granary_reserve
        && s.granary_cap_g < cfg.granary_max_cap_g
        && food.retained as f64 > s.granary_cap_g as f64 * 0.72
        && labor.build >= 2.0
    {
        let room = (cfg.granary_max_cap_g - s.granary_cap_g) as f64 / 1_000_000.0;
        let max_labor = labor.build * 0.50;
        let tons = 4.0f64
            .min(room)
            .min(s.timber_m3 / cfg.granary_timber_m3_per_ton)
            .min(s.stone_kg / cfg.granary_stone_kg_per_ton)
            .min(max_labor / cfg.granary_labor_per_ton);
        if tons >= 0.5 {
            construction = tons * cfg.granary_labor_per_ton;
            s.timber_m3 -= tons * cfg.granary_timber_m3_per_ton;
            s.stone_kg -= tons * cfg.granary_stone_kg_per_ton;
            let new_cap =
                i128::from(s.granary_cap_g) + i128::from(rounded_account(tons * 1_000_000.0)?);
            s.granary_cap_g = wide_account(new_cap.min(i128::from(cfg.granary_max_cap_g)))?;
        }
    }
    let remaining = (labor.build - construction).max(0.0);
    let (logging, quarry) = match (s.forest_m3 > 0.0, s.stone_deposit_kg > 0.0) {
        (false, false) => (0.0, 0.0),
        (true, false) => (remaining, 0.0),
        (false, true) => (0.0, remaining),
        (true, true) => {
            let logging = remaining * if s.timber_m3 < 60.0 { 0.55 } else { 0.45 };
            (logging, remaining - logging)
        }
    };
    if construction + logging + quarry > labor.build + 1e-6 {
        return Err("construction labor overspent".into());
    }
    let fuel = pop as f64 * cfg.fuel_m3_per_cap_yr * cfg.dt_years;
    let log_requested = logging * cfg.logging_timber_m3_per_worker_q;
    let cut = s.forest_m3.min(fuel + log_requested);
    let regrowth = cfg.dt_years
        * cfg.forest_regen_r_yr
        * (1.0 + 0.15 * inst.autonomy)
        * s.forest_m3
        * (1.0 - s.forest_m3 / cfg.forest_max_m3);
    s.forest_m3 = (s.forest_m3 + regrowth - cut).clamp(0.0, cfg.forest_max_m3);
    s.timber_m3 = (s.timber_m3 + (cut - fuel).max(0.0)).max(0.0);
    let quarried = s
        .stone_deposit_kg
        .min(quarry * cfg.quarry_stone_kg_per_worker_q);
    s.stone_deposit_kg = (s.stone_deposit_kg - quarried).max(0.0);
    s.stone_kg = (s.stone_kg + quarried).max(0.0);
    let labor_tools = labor.craft
        * cfg.tool_max_per_worker_q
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
    s.tools_units = (s.tools_units * (1.0 - cfg.tool_depreciation_q) + new_tools).max(0.0);
    s.knowledge_stock = if labor.knowledge > 0.0 {
        (s.knowledge_stock + 0.0007 * labor.knowledge.sqrt() * (0.85 + 0.30 * inst.participation))
            .min(5.0)
    } else {
        (s.knowledge_stock * 0.999).max(1.0)
    };

    let utilization = s.cultivated_ha / s.arable_ha.max(1.0);
    let delta = cfg.dt_years
        * (cfg.soil_rec_yr * (1.15 - 0.55 * utilization) * (1.10 - s.soil_fertility)
            - cfg.soil_dep_yr * utilization.powf(1.3) * 0.25);
    s.soil_fertility = (s.soil_fertility + delta).clamp(0.25, 1.25);
    if pop > 0 {
        let target = (s.arable_ha * 0.92).min((pop as f64 * 0.44).max(20.0));
        s.cultivated_ha += 0.04 * (target - s.cultivated_ha);
    }
    let cover = food.retained as f64 / food.required.max(1) as f64;
    if pop > 0 {
        let c = 0.0025 * (inst.central - 0.35) * (cover.min(3.0) - 1.0)
            - 0.0020 * (inst.autonomy - 0.55);
        let p = 0.0020 * (inst.autonomy - inst.central)
            + 0.0010 * (s.knowledge_stock - 1.0) * (1.0 - inst.central);
        let a =
            0.0018 * (pop as f64 / 300.0 - 0.5) * (0.5 * inst.central + 0.5 * inst.participation)
                - 0.0010 * (1.0 - food.kcal_ratio).max(0.0);
        let r = if cfg.factor_granary_reserve {
            0.0020 * (cover.min(3.5) - 1.5) * (0.6 * inst.central + 0.4 * inst.participation)
        } else {
            -0.001
        };
        let u =
            0.0022 * (inst.participation - inst.central) - 0.0015 * (inst.central - 0.45).max(0.0);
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
    Ok([construction, logging, quarry])
}

struct Updated {
    settlement: Settlement,
    ui: Telemetry,
    pop_before: i64,
    food: Food,
    rng: Option<RngIdentity>,
}

fn s3_s4(
    index: usize,
    original: &Settlement,
    p: &Production,
    market: &Market,
    config: &Config,
    q: u64,
    trace: bool,
) -> Checked<Updated> {
    let pop = original.population();
    let food = nutrition(
        original,
        p,
        pop,
        market.bought[index],
        market.sold[index],
        config,
    )?;
    let mut s = original.clone();
    s.climate_w = p.climate;
    s.crop_biomass_g = p.biomass;
    s.grain_stock_g = food.retained;
    let mut stream = QuarterStream::new(config, rng::DEMOGRAPHY, q, s.settlement_id);
    let (births, deaths) = demography(&mut s, pop, &food, config, &mut stream.rng)?;
    let last_build_split = s4(&mut s, pop, &food, p.labor, config)?;
    let ui = Telemetry {
        kcal_intake_per_cap_day: food.per_day,
        last_births: births,
        last_deaths: deaths,
        last_build_split,
    };
    Ok(Updated {
        settlement: s,
        ui,
        pop_before: pop,
        food,
        rng: trace.then(|| stream.identity()),
    })
}

fn s5(settlements: &mut [Updated], mut events: Option<&mut Vec<MigrationEvent>>) -> Checked<usize> {
    let target = settlements
        .iter()
        .enumerate()
        .filter(|(_, s)| {
            s.settlement.grain_stock_g > 15_000_000 && s.ui.kcal_intake_per_cap_day >= 1950.0
        })
        .min_by_key(|(_, s)| {
            (
                std::cmp::Reverse(s.settlement.grain_stock_g),
                s.settlement.settlement_id,
            )
        })
        .map(|(i, _)| i);
    let Some(target) = target else {
        return Ok(0);
    };
    let mut sources: Vec<_> = settlements
        .iter()
        .enumerate()
        .filter_map(|(i, s)| {
            (i != target && s.settlement.population() > 20 && s.ui.kcal_intake_per_cap_day < 1650.0)
                .then_some((s.settlement.settlement_id, i))
        })
        .collect();
    sources.sort_unstable();
    let mut moved = 0;
    for (source_id, source) in sources {
        if let Some(slot) =
            (80..160).find(|&slot| settlements[source].settlement.age_quarters[slot] > 0)
        {
            settlements[source].settlement.age_quarters[slot] -= 1;
            let incoming = &mut settlements[target].settlement.age_quarters[slot];
            *incoming = incoming.checked_add(1).ok_or("migration slot overflow")?;
            moved += 1;
            if let Some(events) = events.as_deref_mut() {
                events.push(MigrationEvent {
                    from_id: source_id,
                    to_id: settlements[target].settlement.settlement_id,
                    people: 1,
                    age_slot: slot,
                });
            }
        }
    }
    Ok(moved)
}

pub fn step(
    start: &CoreState,
    config: &Config,
    forced: Option<f64>,
    parallel: bool,
    trace: bool,
) -> Checked<StepOutput> {
    step_inner(start, config, forced, parallel, trace, false)
}

pub(crate) fn step_observed(
    start: &CoreState,
    config: &Config,
    forced: Option<f64>,
    parallel: bool,
) -> Checked<StepOutput> {
    step_inner(start, config, forced, parallel, true, true)
}

fn step_inner(
    start: &CoreState,
    config: &Config,
    forced: Option<f64>,
    parallel: bool,
    trace: bool,
    observe: bool,
) -> Checked<StepOutput> {
    if forced.is_some_and(|weather| !weather.is_finite() || weather < 0.0) {
        return Err("invalid forced climate".into());
    }
    let q = start.quarter_index;
    let next_q = q.checked_add(1).ok_or("quarter index overflow")?;
    let prod = local_work(&start.settlements, parallel, |_, settlement| {
        s1(settlement, config, q, forced, trace)
    })?;
    let market = s2(start, &prod, config)?;
    let mut updates = local_work(&start.settlements, parallel, |i, s| {
        s3_s4(i, s, &prod[i], &market, config, q, trace)
    })?;
    let mut observations = observe.then(QuarterObservations::default);
    let migrations = s5(
        &mut updates,
        observations.as_mut().map(|log| &mut log.migrations),
    )?;
    if let Some(log) = &mut observations {
        log.settlements = updates
            .iter()
            .enumerate()
            .map(|(i, u)| {
                let s = &start.settlements[i];
                SettlementQuarterView {
                    id: s.settlement_id,
                    population_before: u.pop_before.to_string(),
                    births: u.ui.last_births.to_string(),
                    deaths: u.ui.last_deaths.to_string(),
                    kcal_per_person_day: (u.pop_before > 0).then_some(u.ui.kcal_intake_per_cap_day),
                    labor_target: s.labor_alloc.values(),
                    actual_workers: prod[i].labor.values(),
                    build_workers: u.ui.last_build_split,
                    grain_produced_g: prod[i].grain.to_string(),
                    grain_consumed_g: u.food.consumed.to_string(),
                    grain_spoiled_g: u.food.spoiled.to_string(),
                    market_in_g: market.bought[i].to_string(),
                    market_out_g: market.sold[i].to_string(),
                    granary_added_g: (u.settlement.granary_cap_g - s.granary_cap_g).to_string(),
                }
            })
            .collect();
    }

    let before_pop = updates
        .iter()
        .map(|u| i128::from(u.pop_before))
        .sum::<i128>();
    let after_pop = updates
        .iter()
        .flat_map(|u| &u.settlement.age_quarters)
        .map(|&n| i128::from(n))
        .sum::<i128>();
    let before_grain = start
        .settlements
        .iter()
        .map(|s| i128::from(s.grain_stock_g))
        .sum::<i128>();
    let after_grain = updates
        .iter()
        .map(|s| i128::from(s.settlement.grain_stock_g))
        .sum::<i128>();
    let sum = |f: fn(&Updated) -> i64| updates.iter().map(|u| i128::from(f(u))).sum::<i128>();
    let births = sum(|u| u.ui.last_births);
    let deaths = sum(|u| u.ui.last_deaths);
    let produced = prod.iter().map(|p| i128::from(p.grain)).sum::<i128>();
    let consumed = sum(|u| u.food.consumed);
    let spoiled = sum(|u| u.food.spoiled);
    let pop_err = wide_account(after_pop - (before_pop + births - deaths))?;
    let grain_err = wide_account(after_grain - (before_grain + produced - consumed - spoiled))?;
    if config.strict_assertions && (pop_err != 0 || grain_err != 0) {
        return Err(format!(
            "quarter {q}: population error {pop_err}; grain error {grain_err} g"
        ));
    }
    let weighted = updates.iter().fold(0.0, |total, u| {
        total + u.ui.kcal_intake_per_cap_day * u.pop_before as f64
    });
    let average = if before_pop > 0 {
        weighted / before_pop as f64
    } else {
        0.0
    };
    let classes = updates
        .iter()
        .fold(0u32, |mask, u| mask | (1 << u.settlement.inst.archetype()));
    let row = Row {
        quarter: q,
        year_offset: round_decimal(q as f64 * config.dt_years, 2),
        season: q % 4,
        total_pop: wide_account(after_pop)?,
        births: wide_account(births)?,
        deaths: wide_account(deaths)?,
        pop_err,
        total_grain_kg: round_decimal(after_grain as f64 / 1000.0, 3),
        grain_err_g: grain_err,
        grain_scarcity_index: round_decimal(market.scarcity, 6),
        pop_weighted_kcal_day: round_decimal(average, 2),
        distinct_archetypes_count: classes.count_ones() as usize,
    };
    let ledgers = Ledgers {
        pop_before: wide_account(before_pop)?,
        pop_after: row.total_pop,
        births: row.births,
        deaths: row.deaths,
        migrations,
        grain_before_g: wide_account(before_grain)?,
        grain_after_g: wide_account(after_grain)?,
        produced_g: wide_account(produced)?,
        consumed_g: wide_account(consumed)?,
        spoiled_g: wide_account(spoiled)?,
        market_demand_g: market.demand,
        market_supply_g: market.supply,
        traded_g: market.traded,
    };
    let mut rng = Vec::new();
    if trace {
        rng.extend(prod.into_iter().filter_map(|p| p.rng));
        rng.extend(updates.iter_mut().filter_map(|u| u.rng.take()));
    }
    let (settlements, ui) = updates.into_iter().map(|u| (u.settlement, u.ui)).unzip();
    Ok(StepOutput {
        state: CoreState {
            quarter_index: next_q,
            grain_scarcity_index: market.scarcity,
            settlements,
        },
        ui,
        row,
        ledgers,
        rng,
        observations,
    })
}

#[cfg(test)]
#[path = "qa1_cases.rs"]
mod qa1_cases;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hamilton_clears_wide_demands_and_derives_ties() {
        let n = i64::MAX;
        let orders = [
            Order {
                index: 0,
                id: u64::MAX,
                amount: n,
            },
            Order {
                index: 1,
                id: 0,
                amount: n - 1,
            },
            Order {
                index: 2,
                id: 314,
                amount: n,
            },
        ];
        let mut allocated = [0; 3];
        let total = i128::from(n) * 3 - 1;
        apportion(
            &orders,
            total,
            i128::from(n),
            u64::MAX,
            2000,
            &mut allocated,
        )
        .unwrap();
        assert_eq!(
            allocated,
            [
                3_074_457_345_618_258_603,
                3_074_457_345_618_258_602,
                3_074_457_345_618_258_602
            ]
        );
        assert_eq!(
            allocated.iter().map(|&x| i128::from(x)).sum::<i128>(),
            i128::from(n)
        );
    }
}
