//! B3: Civilization Strategic AI & 4/8/12-Quarter Economic Planner.
//!
//! Reads only frozen observable snapshots (`FrozenWorldView`) with explicit
//! `UNKNOWN` handling for absent fields (`M1-S05`). Never reads future RNG,
//! never consumes scientific `RNG V1`, and never mutates frozen `civ-core`.

use crate::decision::{ActorId, DecisionPayload, InstitutionalAxis, ProtoCommand};
use crate::polity::{PolityId, PolityRegistry, ShadowPolity, StrategicProfile};
use crate::rng::{ProtoRngDomain, derive_unit_f64};
use crate::topology::{BPS_SCALE, SettlementId};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Signed DEC-0016 switch improvement threshold: 15% (1500 bps).
pub const SWITCH_IMPROVEMENT_BPS: i64 = 1500;
/// PROPOSED minimum dwell time before non-emergency strategy switch: 4 quarters.
pub const MIN_DWELL_QUARTERS: u64 = 4;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum RationCoverage {
    /// Quarters of grain available at current per-capita consumption (in bps, 10000 = 1 quarter).
    QuartersBps(i64),
    /// Explicit zero-consumption state (never divided by zero or conflated with net outflow).
    ZeroConsumption,
    /// Input data absent in frozen snapshot (`M1-S05`).
    Unknown,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum DepletionHorizon {
    /// Surplus or steady state: stock does not deplete from net outflow.
    NonDepleting,
    /// Quarters until stock reaches zero under net outflow (in bps, 10000 = 1 quarter).
    QuartersBps(i64),
    /// Input data absent.
    Unknown,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct FrozenSettlementSnapshot {
    pub settlement_id: SettlementId,
    pub population: i64,
    pub grain_stock_g: i64,
    pub granary_cap_g: i64,
    /// Optional observed production in grams last quarter (`None` -> `UNKNOWN`).
    pub last_production_g: Option<i64>,
    /// Optional observed market net flow in grams (`None` -> `UNKNOWN`).
    pub last_market_net_g: Option<i64>,
    /// Optional observed consumption in grams last quarter (`None` -> `UNKNOWN`).
    pub last_consumption_g: Option<i64>,
    /// Optional net migration people last quarter (`None` -> `UNKNOWN`).
    pub last_net_migration: Option<i64>,
    /// Optional approved market spread proxy in bps (`None` -> `UNKNOWN`, never fabricated).
    pub market_spread_bps: Option<i64>,
    /// Frozen institutional axes `[central, participation, administration, redistribution, autonomy]` in bps.
    pub institutions_bps: [i64; 5],
    /// In-granary spoilage rate per quarter in bps (e.g. 200 = 2%).
    pub granary_spoilage_bps: i64,
    /// Overflow spoilage rate per quarter in bps (e.g. 1500 = 15%).
    pub overflow_spoilage_bps: i64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct FrozenWorldView {
    pub world_id: u64,
    pub world_seed: u64,
    pub quarter: u64,
    pub science_snapshot_hash: String,
    pub settlements: BTreeMap<SettlementId, FrozenSettlementSnapshot>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct HorizonForecast {
    pub horizon_quarters: u64,
    pub projected_grain_g: Option<i64>,
    pub projected_deficit_quarters: u64,
    pub data_status: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SettlementForecast {
    pub settlement_id: SettlementId,
    /// Grain-only upper demand, rounded up once for the whole population.
    pub theoretical_demand_g: Option<i64>,
    pub theoretical_coverage: RationCoverage,
    /// Observed consumption can be supply-constrained. Never use as demand.
    pub ration_coverage: RationCoverage,
    pub net_outflow_depletion: DepletionHorizon,
    pub h4: HorizonForecast,
    pub h8: HorizonForecast,
    pub h12: HorizonForecast,
}

/// registry-v251.json: 187062.5 kcal/person/quarter, 3400 kcal/kg grain.
/// Hold population constant, credit no fresh calories. This is a stress scenario.
fn theoretical_demand(population: i64) -> Option<i64> {
    if population < 0 {
        return None;
    }
    i64::try_from((i128::from(population) * 187_062_500 + 3399) / 3400).ok()
}

fn spoilage(stock: i128, rate: i64) -> i128 {
    // Exact nearest gram, ties to even, on the observed basis-point rate.
    let scaled = stock * i128::from(rate);
    let whole = scaled / 10000;
    let rem = scaled % 10000;
    whole + i128::from(rem > 5000 || (rem == 5000 && whole % 2 == 1))
}

/// Forecast a single settlement over `horizon` quarters strictly in order:
/// production -> market clearing -> consumption -> two-tier spoilage (in-granary + overflow).
/// Returns `UNKNOWN` if required historical rates are absent (`M1-S05`).
#[must_use]
pub fn forecast_horizon(snap: &FrozenSettlementSnapshot, horizon: u64) -> HorizonForecast {
    let unavailable = |status: &str| HorizonForecast {
        horizon_quarters: horizon,
        projected_grain_g: None,
        projected_deficit_quarters: 0,
        data_status: status.into(),
    };
    if snap.population < 0
        || snap.grain_stock_g < 0
        || snap.granary_cap_g < 0
        || snap.last_production_g.is_some_and(|v| v < 0)
        || snap.last_consumption_g.is_some_and(|v| v < 0)
    {
        return unavailable("INVALID_NEGATIVE_INPUT");
    }
    if ![snap.granary_spoilage_bps, snap.overflow_spoilage_bps]
        .iter()
        .all(|rate| (0..=BPS_SCALE).contains(rate))
    {
        return unavailable("INVALID_RATE");
    }
    let Some(cons) = theoretical_demand(snap.population) else {
        return unavailable("INVALID_DEMAND_OVERFLOW");
    };
    let (Some(prod), Some(mkt)) = (snap.last_production_g, snap.last_market_net_g) else {
        return unavailable("UNKNOWN");
    };
    let mut stock = i128::from(snap.grain_stock_g);
    let cap = i128::from(snap.granary_cap_g);
    let mut deficits = 0u64;

    for _ in 0..horizon {
        // 1. Production
        stock += i128::from(prod);
        // 2. Market clearing
        stock = (stock + i128::from(mkt)).max(0);
        // 3. Consumption
        if stock < i128::from(cons) {
            deficits += 1;
            stock = 0;
        } else {
            stock -= i128::from(cons);
        }
        // 4. Two-tier spoilage (in-granary + overflow)
        let in_granary = stock.min(cap);
        let overflow = (stock - cap).max(0);
        let loss_in = spoilage(in_granary, snap.granary_spoilage_bps);
        let loss_out = spoilage(overflow, snap.overflow_spoilage_bps);
        stock = (stock - (loss_in + loss_out)).max(0);
    }

    let Ok(stock) = i64::try_from(stock) else {
        return unavailable("INVALID_STOCK_OVERFLOW");
    };
    HorizonForecast {
        horizon_quarters: horizon,
        projected_grain_g: Some(stock),
        projected_deficit_quarters: deficits,
        data_status: "GRAIN_ONLY_UPPER_BOUND_FIXED_POPULATION_LAST_PRODUCTION_AND_MARKET"
            .to_string(),
    }
}

#[must_use]
pub fn evaluate_settlement_forecast(snap: &FrozenSettlementSnapshot) -> SettlementForecast {
    let coverage = |consumption: Option<i64>| match consumption {
        None => RationCoverage::Unknown,
        Some(c) if c < 0 || snap.grain_stock_g < 0 => RationCoverage::Unknown,
        Some(0) => RationCoverage::ZeroConsumption,
        Some(c) => {
            let cov = (i128::from(snap.grain_stock_g) * i128::from(BPS_SCALE)) / i128::from(c);
            RationCoverage::QuartersBps(cov.clamp(0, i128::from(i64::MAX)) as i64)
        }
    };

    let theoretical_demand_g = theoretical_demand(snap.population);
    let net_outflow_depletion = match (
        snap.last_production_g,
        snap.last_market_net_g,
        snap.last_consumption_g,
    ) {
        (Some(p), Some(m), Some(c)) if p >= 0 && c >= 0 && snap.grain_stock_g >= 0 => {
            let net_flow = i128::from(p) + i128::from(m) - i128::from(c);
            if net_flow >= 0 {
                DepletionHorizon::NonDepleting
            } else {
                let outflow = -net_flow;
                let dep = (i128::from(snap.grain_stock_g) * i128::from(BPS_SCALE)) / outflow;
                DepletionHorizon::QuartersBps(dep.clamp(0, i128::from(i64::MAX)) as i64)
            }
        }
        _ => DepletionHorizon::Unknown,
    };

    SettlementForecast {
        settlement_id: snap.settlement_id,
        theoretical_demand_g,
        theoretical_coverage: coverage(theoretical_demand_g),
        ration_coverage: coverage(snap.last_consumption_g),
        net_outflow_depletion,
        h4: forecast_horizon(snap, 4),
        h8: forecast_horizon(snap, 8),
        h12: forecast_horizon(snap, 12),
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum StrategyStance {
    Maintain,
    EmergencyRationing,
    ExpandReserve,
    PromoteCorridor,
    InstitutionalConsolidation,
    StudyMethods,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CandidateEvaluation {
    pub action_id: u64,
    pub stance: StrategyStance,
    pub survival_priority: bool,
    pub benefit_bps: i64,
    pub cost_bps: i64,
    pub risk_bps: i64,
    pub switch_penalty_bps: i64,
    pub base_utility_bps: i64,
    pub perturbed_utility_bps: i64,
    pub accepted: bool,
    pub reason: String,
    pub payload: Option<DecisionPayload>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiDecisionRecord {
    pub quarter: u64,
    pub polity_id: PolityId,
    pub previous_stance: StrategyStance,
    pub chosen_stance: StrategyStance,
    pub emergency_override: bool,
    pub issued_command: Option<ProtoCommand>,
    pub rationale: String,
    /// Worst share of deficit quarters over 4/8/12q, absent for incomplete flows.
    pub food_security_deficit_bps: Option<i64>,
    /// Mean missing control and maximum axis departure from midpoint (prototype proxies).
    pub control_fragmentation_bps: i64,
    pub institutional_drift_bps: i64,
    pub forecasts: Vec<SettlementForecast>,
    /// Eligible first, descending noisy score, then stable action ID.
    pub candidates: Vec<CandidateEvaluation>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct AiPlannerState {
    pub current_stance: StrategyStance,
    pub stance_entered_quarter: u64,
    pub last_chosen_utility_bps: i64,
    /// Semi-random tie perturbation radius `r` in bps (e.g. 500 = 5%, `[X/(1+r), X*(1+r)]`).
    pub noise_radius_bps: i64,
}

impl Default for AiPlannerState {
    fn default() -> Self {
        Self {
            current_stance: StrategyStance::Maintain,
            stance_entered_quarter: 0,
            last_chosen_utility_bps: 0,
            noise_radius_bps: 500,
        }
    }
}

/// Read-only policy context, built *before* arbitration. The bus and application
/// layer still check permission, conflict, budget and limits independently.
pub(crate) struct LiveContext<'a> {
    pub distances: &'a BTreeMap<SettlementId, Option<u64>>,
    pub active_routes: &'a BTreeMap<u64, i64>,
    pub administration: i64,
    pub council: &'a crate::council::Council,
    pub effort: i64,
}

impl LiveContext<'_> {
    fn held(&self, p: &ShadowPolity, payload: &DecisionPayload) -> bool {
        match *payload {
            DecisionPayload::SetShadowReserveTarget {
                settlement,
                target_ratio_bps,
            } => p.shadow_reserve_target_bps.get(&settlement) == Some(&target_ratio_bps),
            DecisionPayload::SetCorridorIntent {
                to,
                priority_weight_bps,
                ..
            } => {
                to.0.checked_sub(100)
                    .and_then(|dest| self.active_routes.get(&dest))
                    == Some(&priority_weight_bps)
            }
            DecisionPayload::ProposeCouncilDecree {
                measure: crate::council::Measure::Research,
                value,
                ..
            } => self.council.research == value,
            _ => false,
        }
    }
}

impl AiPlannerState {
    /// Plan one quarter for an AI-controlled polity.
    ///
    /// Enforces:
    /// - Lexicographic survival emergency hard constraint (never faked with a huge weight).
    /// - Commensurate bps utility `U = sum(w_k * b_k / 10000) - cost - risk - switch_penalty`.
    /// - Bounded semi-random `[X/(1+r), X*(1+r)]` for legal positive-score candidates.
    /// - Negative/zero utility -> explicit `NoOp` (`StrategyStance::Maintain`, `issued_command: None`).
    /// - 15% switch improvement threshold + 4-quarter min dwell (bypassed on survival emergency).
    #[allow(clippy::too_many_arguments)]
    pub fn plan_quarter(
        &mut self,
        view: &FrozenWorldView,
        registry: &PolityRegistry,
        polity: &ShadowPolity,
        actor_id: ActorId,
        next_command_id: &mut u64,
    ) -> AiDecisionRecord {
        self.plan_observed(view, registry, polity, actor_id, next_command_id, None)
    }
    pub(crate) fn plan_observed(
        &mut self,
        view: &FrozenWorldView,
        registry: &PolityRegistry,
        polity: &ShadowPolity,
        actor_id: ActorId,
        next_command_id: &mut u64,
        live: Option<LiveContext<'_>>,
    ) -> AiDecisionRecord {
        let mut forecasts = Vec::new();
        let mut institutional_drift_bps = 0;
        let mut valid = registry.get(polity.id) == Some(polity)
            && polity.controller == crate::polity::ControllerKind::Ai;
        for &sid in &polity.members {
            let Some(snap) = view.settlements.get(&sid) else {
                valid = false;
                continue;
            };
            let fc = evaluate_settlement_forecast(snap);
            valid &= snap.settlement_id == sid
                && [&fc.h4, &fc.h8, &fc.h12]
                    .iter()
                    .all(|h| !h.data_status.starts_with("INVALID"))
                && polity
                    .control_bps
                    .get(&sid)
                    .is_some_and(|c| (0..=BPS_SCALE).contains(c));
            for axis in snap.institutions_bps {
                if (0..=BPS_SCALE).contains(&axis) {
                    institutional_drift_bps = institutional_drift_bps.max((axis - 5000).abs() * 2);
                } else {
                    valid = false;
                }
            }
            forecasts.push(fc);
        }
        let control_fragmentation_bps = BPS_SCALE - polity.mean_control_bps().clamp(0, BPS_SCALE);
        let food_security_deficit_bps =
            if valid && forecasts.iter().all(|f| f.h12.projected_grain_g.is_some()) {
                forecasts
                    .iter()
                    .flat_map(|f| [&f.h4, &f.h8, &f.h12])
                    .map(|h| {
                        h.projected_deficit_quarters as i64 * BPS_SCALE / h.horizon_quarters as i64
                    })
                    .max()
            } else {
                None
            };
        // Prioritize imminent deficits, then lowest theoretical coverage.
        let weakest = forecasts
            .iter()
            .filter_map(|f| match f.theoretical_coverage {
                RationCoverage::QuartersBps(cov) => Some((
                    std::cmp::Reverse(f.h4.projected_deficit_quarters),
                    cov,
                    f.settlement_id,
                )),
                _ => None,
            })
            .min();
        let survival_emergency = weakest.is_some_and(|(d, cov, _)| d.0 > 0 || cov < 15_000);

        let (w_food, w_coop, w_know, w_stab) = match polity.profile {
            StrategicProfile::FoodSecurity => (4500, 1500, 1500, 2500),
            StrategicProfile::CooperativeNetwork => (2500, 4500, 1500, 1500),
            StrategicProfile::KnowledgeExpansion => (2000, 2000, 4000, 2000),
            StrategicProfile::StableGovernance => (2500, 1500, 1500, 4500),
        };

        let target_site = weakest.map_or(polity.capital, |(_, _, sid)| sid);
        // Seasonal least-cost reachable *foreign* endpoint. The fixture-only
        // planner has no topology; it never claims a route distance in this case.
        let neighbor_site = match &live {
            Some(ctx) => ctx
                .distances
                .iter()
                .filter_map(|(&k, &v)| {
                    v.filter(|&d| d > 0 && !polity.owns(k) && registry.owner_of(k).is_some())
                        .map(|d| (d, k))
                })
                .min()
                .map(|(_, s)| s),
            None => registry
                .iter()
                .flat_map(|(_, p)| p.members.iter().copied())
                .find(|&s| !polity.owns(s)),
        };
        type RawCandidate = (
            u64,
            StrategyStance,
            bool,
            i64,
            i64,
            i64,
            Option<DecisionPayload>,
        );
        let mut raw_candidates: Vec<RawCandidate> = vec![
            (
                1,
                StrategyStance::EmergencyRationing,
                survival_emergency,
                if survival_emergency { 8500 } else { 0 },
                1200,
                400,
                if polity.authority.can_set_shadow_reserve_target {
                    Some(DecisionPayload::SetShadowReserveTarget {
                        settlement: target_site,
                        target_ratio_bps: 4500,
                    })
                } else {
                    None
                },
            ),
            (
                2,
                StrategyStance::ExpandReserve,
                false,
                (w_food * (5200 + food_security_deficit_bps.unwrap_or(0) / 2) + w_stab * 2400)
                    / BPS_SCALE,
                1400,
                300,
                if polity.authority.can_set_shadow_reserve_target {
                    Some(DecisionPayload::SetShadowReserveTarget {
                        settlement: target_site,
                        target_ratio_bps: 3500,
                    })
                } else {
                    None
                },
            ),
            (
                3,
                StrategyStance::PromoteCorridor,
                false,
                (w_coop * 5400 + w_know * 2200) / BPS_SCALE,
                1500,
                500,
                if polity.authority.can_set_corridor_intent {
                    neighbor_site.map(|to| DecisionPayload::SetCorridorIntent {
                        from: polity.capital,
                        to,
                        priority_weight_bps: 6500,
                    })
                } else {
                    None
                },
            ),
            (
                4,
                StrategyStance::InstitutionalConsolidation,
                false,
                (w_stab * (5000 + (control_fragmentation_bps + institutional_drift_bps) / 4)
                    + w_know * 2500)
                    / BPS_SCALE,
                1600,
                600,
                if polity.authority.can_propose_decree && polity.legitimacy_bps >= 2500 {
                    view.quarter.checked_add(100).map(|decree_id| {
                        DecisionPayload::ProposeInstitutionalDecree {
                            decree_id,
                            target_axis: InstitutionalAxis::Administration,
                            delta_bps: 400,
                        }
                    })
                } else {
                    None
                },
            ),
        ];

        if let Some(ctx) = &live {
            let subject = ctx
                .council
                .knowledge
                .iter()
                .position(|&n| n < 24)
                .map_or(3, |i| i as i64 + 1);
            let payload = if polity.authority.can_propose_decree && polity.legitimacy_bps >= 2500 {
                next_command_id.checked_add(1).map(|decree_id| {
                    DecisionPayload::ProposeCouncilDecree {
                        decree_id,
                        measure: crate::council::Measure::Research,
                        value: subject,
                    }
                })
            } else {
                None
            };
            raw_candidates.push((
                5,
                StrategyStance::StudyMethods,
                false,
                (w_know * 7200 + w_stab * 1200) / BPS_SCALE,
                1100,
                350,
                payload,
            ));
        }
        let mut evaluated = Vec::new();
        for (action_id, stance, is_emerg, benefit, cost, risk, payload) in raw_candidates {
            let rejection = if !valid || weakest.is_none() {
                Some("INVALID_OR_EMPTY_WORLD_NO_OP")
            } else if payload.is_none() {
                Some("UNAUTHORIZED_OR_NO_VALID_TARGET")
            } else if survival_emergency && !is_emerg {
                Some("SURVIVAL_PRIORITY_ONLY")
            } else if food_security_deficit_bps.is_none() && !is_emerg {
                Some("UNKNOWN_FLOW_NO_OP")
            } else if let (Some(ctx), Some(action)) = (&live, &payload) {
                if let DecisionPayload::ProposeInstitutionalDecree { delta_bps, .. } = action
                    && !(-2500..=2500).contains(&(ctx.administration + delta_bps))
                {
                    Some("CumulativeProposalLimit")
                } else if !ctx.held(polity, action) && ctx.effort < crate::briefing::cost(action) {
                    Some("GovernanceCapacity")
                } else {
                    None
                }
            } else {
                None
            };
            let switch_pen = if stance == self.current_stance || is_emerg {
                0
            } else {
                350
            };
            let base_u = benefit - cost - risk - switch_pen;
            // Semi-random perturbation in `[X/(1+r), X*(1+r)]` strictly for positive scores.
            let perturbed = if rejection.is_none() && base_u > 0 && self.noise_radius_bps > 0 {
                let r = (self.noise_radius_bps.clamp(0, 2500) as f64) / (BPS_SCALE as f64);
                let low = (base_u as f64) / (1.0 + r);
                let high = (base_u as f64) * (1.0 + r);
                let u = derive_unit_f64(
                    view.world_seed,
                    ProtoRngDomain::AiUtilityTieBreak,
                    polity.id.0,
                    view.quarter,
                    action_id,
                    0,
                );
                ((low + u * (high - low)).round() as i64)
                    .clamp(low.ceil() as i64, high.floor() as i64)
            } else {
                base_u
            };

            let accepted = rejection.is_none() && perturbed > 0;
            let reason = rejection
                .unwrap_or(if accepted {
                    "ELIGIBLE"
                } else {
                    "NON_POSITIVE_UTILITY_NO_OP"
                })
                .to_string();
            evaluated.push(CandidateEvaluation {
                action_id,
                stance,
                survival_priority: is_emerg,
                benefit_bps: benefit,
                cost_bps: cost,
                risk_bps: risk,
                switch_penalty_bps: switch_pen,
                base_utility_bps: base_u,
                perturbed_utility_bps: perturbed,
                accepted,
                reason,
                payload,
            });
        }

        evaluated.sort_by_key(|c| {
            (
                !c.accepted,
                !c.survival_priority,
                std::cmp::Reverse(c.perturbed_utility_bps),
                c.action_id,
            )
        });
        let best = evaluated.first().filter(|c| c.accepted).cloned();
        // Reprice the incumbent on this snapshot. A past emergency score must
        // never lock out recovery after the food shortage has passed.
        let incumbent = evaluated
            .iter()
            .find(|c| c.stance == self.current_stance && c.accepted);
        let previous_stance = self.current_stance;
        let dwell_elapsed = view.quarter.saturating_sub(self.stance_entered_quarter);

        let (chosen_stance, issued_command, rationale, emergency_override) = match best {
            None => (
                StrategyStance::Maintain,
                None,
                "NO_POSITIVE_CANDIDATE_EXPLICIT_NO_OP".to_string(),
                false,
            ),
            Some(cand) => {
                let switching = cand.stance != self.current_stance;
                let required_threshold = incumbent.map_or(0, |c| {
                    c.perturbed_utility_bps * (BPS_SCALE + SWITCH_IMPROVEMENT_BPS) / BPS_SCALE
                });
                let gated = switching
                    && !cand.survival_priority
                    && self.current_stance != StrategyStance::Maintain;
                let blocked_by_dwell = gated && dwell_elapsed < MIN_DWELL_QUARTERS;
                let blocked_by_hysteresis =
                    gated && cand.perturbed_utility_bps <= required_threshold;
                if blocked_by_dwell || blocked_by_hysteresis {
                    (
                        self.current_stance,
                        None,
                        if blocked_by_dwell {
                            format!("HELD_BY_MIN_DWELL({dwell_elapsed}/{MIN_DWELL_QUARTERS}q)")
                        } else {
                            format!(
                                "HELD_BY_HYSTERESIS_15PCT({} <= {required_threshold})",
                                cand.perturbed_utility_bps
                            )
                        },
                        false,
                    )
                } else if live.as_ref().is_some_and(|ctx| {
                    cand.payload
                        .as_ref()
                        .is_some_and(|act| ctx.held(polity, act))
                }) {
                    // Keep this stance and its repriced utility without re-paying for an
                    // unchanged target. Preserve emergency priority when already covered.
                    if switching {
                        self.current_stance = cand.stance;
                        self.stance_entered_quarter = view.quarter;
                    }
                    self.last_chosen_utility_bps = cand.perturbed_utility_bps;
                    (
                        cand.stance,
                        None,
                        "TARGET_ALREADY_HELD".to_owned(),
                        cand.survival_priority,
                    )
                } else if *next_command_id == u64::MAX {
                    (
                        self.current_stance,
                        None,
                        "COMMAND_ID_EXHAUSTED".into(),
                        false,
                    )
                } else {
                    if switching {
                        self.current_stance = cand.stance;
                        self.stance_entered_quarter = view.quarter;
                    }
                    self.last_chosen_utility_bps = cand.perturbed_utility_bps;
                    *next_command_id = next_command_id.checked_add(1).expect("checked capacity");
                    let cmd = ProtoCommand {
                        command_id: *next_command_id,
                        world_id: view.world_id,
                        quarter: view.quarter,
                        polity_id: polity.id,
                        actor_id,
                        payload: cand.payload.expect("accepted candidate has payload"),
                    };
                    let why = if cand.survival_priority {
                        "SURVIVAL_EMERGENCY_OVERRIDE".to_string()
                    } else {
                        format!("SELECTED_UTILITY_{}_BPS", cand.perturbed_utility_bps)
                    };
                    (cand.stance, Some(cmd), why, cand.survival_priority)
                }
            }
        };

        if chosen_stance == StrategyStance::Maintain {
            self.current_stance = chosen_stance;
            self.last_chosen_utility_bps = 0;
        }
        let evaluated_best_id = evaluated[0].action_id;
        for c in evaluated.iter_mut().filter(|c| c.accepted) {
            c.reason = if c.action_id != evaluated_best_id {
                "OUTRANKED".into()
            } else {
                rationale.clone()
            };
        }
        AiDecisionRecord {
            forecasts,
            food_security_deficit_bps,
            control_fragmentation_bps,
            institutional_drift_bps,
            quarter: view.quarter,
            polity_id: polity.id,
            previous_stance,
            chosen_stance,
            emergency_override,
            issued_command,
            rationale,
            candidates: evaluated,
        }
    }
}
