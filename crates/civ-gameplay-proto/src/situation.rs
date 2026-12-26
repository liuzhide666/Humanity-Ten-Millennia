//! B4: Historical Agendas, 4 DEC-0016 Benchmark Situations, Dual MTTH Formulas,
//! and Non-Intrusive Tension Director.
//!
//! Resolves `M1-S06` (explicitly distinguishes Median MTTH `1 - 2^(-dt/M)` vs
//! Mean exponential `1 - exp(-dt/M)`) and `M1-S05` (missing market spread
//! prevents TradeCorridorContestation trigger instead of fabricating prices).
//! Never fabricates scientific disasters or mutates frozen `civ-core`.

use crate::ai_planner::{FrozenWorldView, RationCoverage, evaluate_settlement_forecast};
use crate::polity::{PolityId, ShadowPolity};
use crate::rng::{ProtoRngDomain, derive_unit_f64};
use crate::topology::BPS_SCALE;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum SituationKind {
    ProlongedDroughtGranaryCrisis = 1,
    PopulationOutflowCrisis = 2,
    ConfederationToEarlyKingship = 3,
    TradeCorridorContestation = 4,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum SituationPhase {
    Dormant,
    Escalating,
    Climax,
    Resolved,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum MtthModel {
    /// Median waiting time `M`: `p = 1 - 2^(-dt / M)`.
    MedianHalfLife,
    /// Mean exponential waiting time `M`: `p = 1 - exp(-dt / M)`.
    MeanExponential,
}

/// Exact MTTH probability calculation separating Median (`2^(-dt/M)`) and Mean (`exp(-dt/M)`).
#[must_use]
pub fn mtth_trigger_probability(dt: f64, m: f64, model: MtthModel) -> f64 {
    if !dt.is_finite() || !m.is_finite() || dt <= 0.0 || m <= 0.0 {
        return 0.0;
    }
    let p = match model {
        MtthModel::MedianHalfLife => 1.0 - 2.0_f64.powf(-dt / m),
        MtthModel::MeanExponential => 1.0 - (-dt / m).exp(),
    };
    p.clamp(0.0, 1.0)
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SituationState {
    pub id: u64,
    pub kind: SituationKind,
    pub polity_id: PolityId,
    pub phase: SituationPhase,
    /// Progress in `0..=10000` bps.
    pub progress_bps: i64,
    pub selected_approach: u32,
    /// The neutral modifier is not a player vote. Keep the distinction in replay.
    #[serde(default)]
    pub response_chosen: bool,
    /// Drought evidence is local. Never splice A's deficit with B's stocks or
    /// count alternating bad harvests at two separate settlements as continuous.
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub low_stocks_streaks: BTreeMap<crate::topology::SettlementId, u64>,
    pub cooldown_until_quarter: u64,
    pub consecutive_trigger_quarters: u64,
    pub last_status_note: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SituationEvent {
    pub event_key: String,
    pub quarter: u64,
    pub polity_id: PolityId,
    pub kind: SituationKind,
    pub from_phase: SituationPhase,
    pub to_phase: SituationPhase,
    pub progress_bps: i64,
    pub evidence_note: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct AgendaProgress {
    pub agenda_id: String,
    pub title: String,
    pub polity_id: PolityId,
    pub progress_bps: i64,
    pub completed: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct SituationEngine {
    pub situations: BTreeMap<(PolityId, SituationKind), SituationState>,
    #[serde(default)]
    last_evaluated: BTreeMap<PolityId, u64>,
    pub emitted_keys: BTreeSet<String>,
    pub events: Vec<SituationEvent>,
    pub agendas: Vec<AgendaProgress>,
    /// Non-intrusive UI pacing cooldown per `(polity, kind)` (never alters science).
    pub alert_cooldown_until: BTreeMap<(PolityId, SituationKind), u64>,
}

/// Evidence supplied by the observation bridge for this polity and this tick.
/// Missing observations are deliberately not interpreted as false, zero or a trade.
#[derive(Clone, Copy, Default, Debug)]
pub struct ContextEvidence {
    pub neighbor_welfare_gap_bps: Option<i64>,
    pub control_declining: Option<bool>,
    pub corridor_congested: Option<bool>,
}

impl SituationEngine {
    #[must_use]
    pub fn for_polities(polities: &[&ShadowPolity]) -> Self {
        let mut engine = Self::default();
        let mut next_id = 1u64;
        for p in polities {
            for kind in [
                SituationKind::ProlongedDroughtGranaryCrisis,
                SituationKind::PopulationOutflowCrisis,
                SituationKind::ConfederationToEarlyKingship,
                SituationKind::TradeCorridorContestation,
            ] {
                engine.situations.insert(
                    (p.id, kind),
                    SituationState {
                        id: next_id,
                        kind,
                        polity_id: p.id,
                        phase: SituationPhase::Dormant,
                        progress_bps: 0,
                        selected_approach: 1,
                        response_chosen: false,
                        low_stocks_streaks: BTreeMap::new(),
                        cooldown_until_quarter: 0,
                        consecutive_trigger_quarters: 0,
                        last_status_note: "INIT_DORMANT".to_string(),
                    },
                );
                next_id += 1;
            }
            engine.agendas.push(AgendaProgress {
                agenda_id: format!("AGENDA_FOOD_{}", p.id.0),
                title: "河谷粮仓稳态（原型长期议程）".to_string(),
                polity_id: p.id,
                progress_bps: 0,
                completed: false,
            });
        }
        engine
    }

    pub fn set_approach(
        &mut self,
        polity_id: PolityId,
        kind: SituationKind,
        approach_id: u32,
    ) -> bool {
        if !(1..=3).contains(&approach_id) {
            return false;
        }
        if let Some(sit) = self.situations.get_mut(&(polity_id, kind)) {
            if !matches!(
                sit.phase,
                SituationPhase::Escalating | SituationPhase::Climax
            ) {
                return false;
            }
            sit.selected_approach = approach_id;
            sit.response_chosen = true;
            return true;
        }
        false
    }

    /// Evaluate all 4 benchmark situations from frozen observable data only.
    /// Missing required fields explicitly skip triggering (`M1-S05`).
    pub fn step_quarter(
        &mut self,
        view: &FrozenWorldView,
        polity: &ShadowPolity,
    ) -> Vec<SituationEvent> {
        self.step_observed(view, polity, ContextEvidence::default())
    }

    pub fn step_observed(
        &mut self,
        view: &FrozenWorldView,
        polity: &ShadowPolity,
        context: ContextEvidence,
    ) -> Vec<SituationEvent> {
        if self
            .last_evaluated
            .get(&polity.id)
            .is_some_and(|&q| q >= view.quarter)
        {
            return vec![];
        }
        let continuous = self
            .last_evaluated
            .insert(polity.id, view.quarter)
            .is_none_or(|q| q.checked_add(1) == Some(view.quarter));
        let mut new_events = Vec::new();
        let mut deficit_sites = BTreeSet::new();
        let mut flow_complete = true;
        let mut observed = 0usize;
        let mut min_cov_bps: Option<i64> = None;
        let mut total_net_mig = 0_i128;
        let mut migrations = 0usize;
        let mut spreads = 0usize;
        let mut coverages = 0usize;
        let mut max_central_bps: i64 = 0;
        let mut max_spread_bps: Option<i64> = None;
        let mut any_deficit = false;

        for &sid in &polity.members {
            if let Some(snap) = view.settlements.get(&sid) {
                observed += 1;
                let fc = evaluate_settlement_forecast(snap);
                match (
                    snap.last_production_g,
                    snap.last_market_net_g,
                    snap.last_consumption_g,
                ) {
                    (Some(prod), Some(market), Some(cons)) if prod >= 0 && cons >= 0 => {
                        if i128::from(prod) + i128::from(market) < i128::from(cons)
                            && matches!(fc.ration_coverage,RationCoverage::QuartersBps(n) if n<20_000)
                            && matches!(fc.theoretical_coverage,RationCoverage::QuartersBps(n) if n<20_000)
                        {
                            deficit_sites.insert(sid);
                        }
                    }
                    _ => flow_complete = false,
                }
                if let RationCoverage::QuartersBps(cov) = fc.ration_coverage {
                    coverages += 1;
                    min_cov_bps = Some(min_cov_bps.map_or(cov, |m| m.min(cov)));
                }
                if fc.h4.projected_deficit_quarters > 0 {
                    any_deficit = true;
                }
                if let Some(mig) = snap.last_net_migration {
                    migrations += 1;
                    total_net_mig += i128::from(mig);
                }
                max_central_bps = max_central_bps.max(snap.institutions_bps[0]);
                if let Some(sp) = snap.market_spread_bps {
                    spreads += 1;
                    max_spread_bps = Some(max_spread_bps.map_or(sp, |m| m.max(sp)));
                }
            }
        }

        // A partial sum/minimum cannot answer an aggregate question. Never advance a
        // long-term objective or an adverse situation on a fragment of the polity.
        let full = observed > 0 && observed == polity.members.len();
        let grain_observed = full && flow_complete && coverages == observed;
        let total_net_mig = (full && migrations == observed).then_some(total_net_mig);
        let max_spread_bps = max_spread_bps.filter(|_| full && spreads == observed);
        // Update long-term food security agenda.
        for ag in &mut self.agendas {
            if grain_observed && ag.polity_id == polity.id && !ag.completed {
                if min_cov_bps.is_some_and(|c| c >= 25_000) && !any_deficit {
                    ag.progress_bps = (ag.progress_bps + 500).min(BPS_SCALE);
                    if ag.progress_bps >= BPS_SCALE {
                        ag.completed = true;
                    }
                } else if any_deficit {
                    ag.progress_bps = (ag.progress_bps - 250).max(0);
                }
            }
        }

        for kind in [
            SituationKind::ProlongedDroughtGranaryCrisis,
            SituationKind::PopulationOutflowCrisis,
            SituationKind::ConfederationToEarlyKingship,
            SituationKind::TradeCorridorContestation,
        ] {
            let Some(sit) = self.situations.get_mut(&(polity.id, kind)) else {
                continue;
            };
            if !continuous || !grain_observed || view.quarter < sit.cooldown_until_quarter {
                sit.low_stocks_streaks.clear();
            }
            if !continuous {
                sit.consecutive_trigger_quarters = 0;
            }
            if view.quarter < sit.cooldown_until_quarter {
                sit.last_status_note = "IN_COOLDOWN".to_string();
                continue;
            }

            let (triggered, missing_data, evidence) = match kind {
                SituationKind::ProlongedDroughtGranaryCrisis => match min_cov_bps {
                    None => (false, true, "MISSING_CONSUMPTION_FOR_COVERAGE"),
                    Some(cov) => {
                        if !grain_observed {
                            sit.consecutive_trigger_quarters = 0;
                            sit.last_status_note = "UNKNOWN_GRAIN_FLOWS".into();
                            continue;
                        }
                        let cond = !deficit_sites.is_empty() && cov < 20_000;
                        (cond, false, "OBSERVED_DEFICIT_AND_LOW_COVERAGE")
                    }
                },
                SituationKind::PopulationOutflowCrisis => match total_net_mig {
                    None => (false, true, "MISSING_MIGRATION_OBSERVATION"),
                    Some(m) => {
                        match (context.neighbor_welfare_gap_bps, context.control_declining) {
                            (Some(gap), Some(falling)) => (
                                m < 0 && gap >= 1500 && falling,
                                false,
                                "OUTFLOW_WITH_WELFARE_GAP_AND_DECLINING_CONTROL",
                            ),
                            _ => (false, true, "UNKNOWN_NEIGHBOR_WELFARE_OR_CONTROL"),
                        }
                    }
                },
                SituationKind::ConfederationToEarlyKingship => {
                    if !full {
                        sit.consecutive_trigger_quarters = 0;
                        sit.last_status_note = "UNKNOWN_MEMBERS".into();
                        continue;
                    }
                    let cond = polity.members.len() >= 3
                        && observed == polity.members.len()
                        && max_central_bps >= 6000
                        && polity.mean_control_bps() >= 7000;
                    (cond, false, "OBSERVED_INSTITUTIONAL_CENTRALIZATION")
                }
                SituationKind::TradeCorridorContestation => match max_spread_bps {
                    None => (false, true, "MISSING_APPROVED_MARKET_SPREAD_PROXY"),
                    Some(sp) => match context.corridor_congested {
                        Some(busy) => {
                            (sp >= 2500 && busy, false, "OBSERVED_SPREAD_WITH_CONGESTION")
                        }
                        None => (false, true, "UNKNOWN_CORRIDOR_CONGESTION"),
                    },
                },
            };

            if missing_data {
                sit.consecutive_trigger_quarters = 0;
                sit.last_status_note = evidence.to_string();
                continue;
            }

            sit.last_status_note = evidence.into();
            if kind == SituationKind::ProlongedDroughtGranaryCrisis {
                sit.low_stocks_streaks
                    .retain(|site, _| deficit_sites.contains(site));
                for site in &deficit_sites {
                    let count = sit.low_stocks_streaks.entry(*site).or_default();
                    *count = count.saturating_add(1);
                }
                sit.consecutive_trigger_quarters = sit
                    .low_stocks_streaks
                    .values()
                    .copied()
                    .max()
                    .unwrap_or_default();
            } else if triggered {
                sit.consecutive_trigger_quarters =
                    sit.consecutive_trigger_quarters.saturating_add(1);
            } else {
                sit.consecutive_trigger_quarters = 0;
            }

            let old_phase = sit.phase;
            let approach_mitigation = match sit.selected_approach {
                2 => -600, // Stabilizing approach slows escalation or aids recovery
                3 => 400,  // Aggressive approach accelerates resolution/climax
                _ => 0,
            };

            match sit.phase {
                SituationPhase::Dormant => {
                    let needs_two_quarters = kind == SituationKind::ProlongedDroughtGranaryCrisis;
                    let ready = if needs_two_quarters {
                        sit.consecutive_trigger_quarters >= 2
                    } else {
                        triggered
                    };
                    if ready {
                        // Deterministic MTTH gate using Median model (M=2 quarters).
                        let p = mtth_trigger_probability(1.0, 2.0, MtthModel::MedianHalfLife);
                        let roll = derive_unit_f64(
                            view.world_seed,
                            ProtoRngDomain::SituationMtthRoll,
                            polity.id.0,
                            view.quarter,
                            kind as u64,
                            0,
                        );
                        if roll < p || sit.consecutive_trigger_quarters >= 3 {
                            sit.phase = SituationPhase::Escalating;
                            sit.progress_bps = 2000;
                            sit.last_status_note = evidence.to_string();
                        }
                    }
                }
                SituationPhase::Escalating => {
                    let delta = if triggered {
                        1500 + approach_mitigation
                    } else {
                        -1200 + approach_mitigation.min(0)
                    };
                    sit.progress_bps = (sit.progress_bps + delta).clamp(0, BPS_SCALE);
                    if sit.progress_bps == 0 {
                        sit.phase = SituationPhase::Resolved;
                        sit.cooldown_until_quarter = view.quarter.saturating_add(8);
                        sit.last_status_note = "DEESCALATED_RECOVERED".to_string();
                    } else if sit.progress_bps >= 8000 {
                        sit.phase = SituationPhase::Climax;
                        sit.last_status_note = "REACHED_CLIMAX".to_string();
                    }
                }
                SituationPhase::Climax => {
                    let delta = if triggered {
                        1000 + approach_mitigation
                    } else {
                        -2000
                    };
                    sit.progress_bps = (sit.progress_bps + delta).clamp(0, BPS_SCALE);
                    if sit.progress_bps >= BPS_SCALE || sit.progress_bps <= 2000 {
                        sit.phase = SituationPhase::Resolved;
                        sit.cooldown_until_quarter = view.quarter.saturating_add(12);
                        sit.last_status_note = if sit.progress_bps >= BPS_SCALE {
                            "CLIMAX_CONCLUDED".to_string()
                        } else {
                            "CLIMAX_AVERTED".to_string()
                        };
                    }
                }
                SituationPhase::Resolved => {
                    // Ready to return to Dormant once cooldown expires.
                    sit.phase = SituationPhase::Dormant;
                    sit.consecutive_trigger_quarters = 0;
                    sit.selected_approach = 1;
                    sit.response_chosen = false;
                    sit.low_stocks_streaks.clear();
                    sit.progress_bps = 0;
                    sit.last_status_note = "RESET_AFTER_COOLDOWN".to_string();
                }
            }

            if sit.phase != old_phase {
                let key = format!(
                    "SIT:{}:{}:{:?}->{:?}:Q{}",
                    polity.id.0, kind as u64, old_phase, sit.phase, view.quarter
                );
                if self.emitted_keys.insert(key.clone()) {
                    let ev = SituationEvent {
                        event_key: key,
                        quarter: view.quarter,
                        polity_id: polity.id,
                        kind,
                        from_phase: old_phase,
                        to_phase: sit.phase,
                        progress_bps: sit.progress_bps,
                        evidence_note: sit.last_status_note.clone(),
                    };
                    self.events.push(ev.clone());
                    new_events.push(ev);
                }
            }
        }
        new_events
    }

    /// Non-intrusive Tension Director: sorts and deduplicates UI alerts with a
    /// 4-quarter per-situation cooldown. Never mutates simulation state.
    pub fn prioritize_alerts(&mut self, quarter: u64) -> Vec<SituationState> {
        let mut active: Vec<SituationState> = self
            .situations
            .values()
            .filter(|s| {
                matches!(s.phase, SituationPhase::Escalating | SituationPhase::Climax)
                    && self
                        .alert_cooldown_until
                        .get(&(s.polity_id, s.kind))
                        .is_none_or(|&until| quarter >= until)
            })
            .cloned()
            .collect();

        // Severity (Climax > Escalating), then higher progress, then stable ID.
        active.sort_by(|a, b| {
            let sev = |p: SituationPhase| match p {
                SituationPhase::Climax => 2,
                SituationPhase::Escalating => 1,
                _ => 0,
            };
            sev(b.phase)
                .cmp(&sev(a.phase))
                .then_with(|| b.progress_bps.cmp(&a.progress_bps))
                .then_with(|| a.id.cmp(&b.id))
        });

        for item in &active {
            self.alert_cooldown_until
                .insert((item.polity_id, item.kind), quarter + 4);
        }
        active
    }
}
