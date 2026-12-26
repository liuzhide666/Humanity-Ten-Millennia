//! Restricted, revocable routing and routine-decree grants. No autonomous authority to
//! create real resources. All resulting actions still require DecisionBus arbitration.
use crate::{
    ai_planner::{FrozenWorldView, RationCoverage, evaluate_settlement_forecast},
    automation::{AutomationAlert, AutomationRule},
    council::{Council, Measure},
    decision::*,
    polity::*,
};
use std::collections::BTreeMap;

#[derive(Debug, Default)]
pub struct Grants {
    rules: BTreeMap<DecisionTarget, AutomationRule>,
    updated: BTreeMap<DecisionTarget, u64>,
}

#[derive(Default)]
pub struct Advice {
    pub alerts: Vec<AutomationAlert>,
    pub notes: Vec<String>,
    pub commands: Vec<ProtoCommand>,
    pub grants: Vec<(ActionSlot, DecisionTarget)>,
}

impl Grants {
    pub fn assign(&mut self, rule: AutomationRule, q: u64) {
        let scope = rule.scope;
        if rule.tier == AutomationTier::Manual {
            self.rules.remove(&scope);
            self.updated.remove(&scope);
        } else {
            self.rules.insert(scope, rule);
            self.updated.insert(scope, q);
        }
    }
    pub fn list(&self) -> Vec<&AutomationRule> {
        self.rules.values().collect()
    }
    pub fn advise(
        &self,
        v: &FrozenWorldView,
        p: &ShadowPolity,
        c: &Council,
        administration: i64,
        revoked: &[DecisionTarget],
        serial: &mut u64,
    ) -> Result<Advice, String> {
        let mut result = Advice::default();
        let coverage = v
            .settlements
            .get(&p.capital)
            .map(evaluate_settlement_forecast)
            .and_then(|f| match f.ration_coverage {
                RationCoverage::QuartersBps(n) => Some(n),
                _ => None,
            });
        for (scope, rule) in &self.rules {
            if revoked.contains(scope) || rule.polity_id != p.id {
                continue;
            }
            let floor = rule.min_coverage_guardrail_bps;
            let metric = match scope {
                DecisionTarget::TradeCorridor { .. } => coverage,
                DecisionTarget::Office(_) | DecisionTarget::Production(_) => Some(p.legitimacy_bps),
                _ => continue,
            };
            if metric.is_none_or(|m| m <= floor) || p.legitimacy_bps < 2500 {
                result.alerts.push(AutomationAlert{scope:*scope,quarter:v.quarter,polity_id:p.id,settlement_id:p.capital,
                   reason:format!("PAUSED_OR_ADVISORY {scope:?}: {metric:?} <= {floor} or legitimacy below 2500"),
                   request_runtime_pause:rule.tier==AutomationTier::Delegated});
                continue;
            }
            let age = v.quarter.saturating_sub(self.updated[scope]);
            if age % 4 != 1 {
                continue;
            }
            let id = serial
                .checked_add(1)
                .ok_or("authority identity exhausted")?;
            let payload = match *scope {
                DecisionTarget::TradeCorridor { from, to } => DecisionPayload::SetCorridorIntent {
                    from,
                    to,
                    priority_weight_bps: if coverage.is_some_and(|n| n < 20000) {
                        7500
                    } else {
                        5000
                    },
                },
                DecisionTarget::Office(_) if administration < 500 => {
                    DecisionPayload::ProposeInstitutionalDecree {
                        decree_id: id,
                        target_axis: InstitutionalAxis::Administration,
                        delta_bps: 100,
                    }
                }
                DecisionTarget::Production(_) => {
                    let Some(n) = coverage else {
                        result.notes.push("PRODUCTION_UNKNOWN".into());
                        continue;
                    };
                    let value = if n < 20000 {
                        0
                    } else if c.active.is_some() {
                        2
                    } else {
                        3
                    };
                    if c.priority == value {
                        result.notes.push("PRODUCTION_STEADY".into());
                        continue;
                    }
                    DecisionPayload::ProposeCouncilDecree {
                        decree_id: id,
                        measure: Measure::Priority,
                        value,
                    }
                }
                _ => continue,
            };
            result
                .notes
                .push(format!("{:?} → {:?}", rule.tier, payload));
            if rule.tier == AutomationTier::Delegated {
                result.grants.push((payload.action_slot(), *scope));
                *serial = id;
                result.commands.push(ProtoCommand {
                    command_id: id,
                    world_id: v.world_id,
                    quarter: v.quarter,
                    polity_id: p.id,
                    actor_id: ActorId(10),
                    payload,
                });
            }
        }
        if result.alerts.iter().any(|a| a.request_runtime_pause) {
            result.commands.clear();
        }
        Ok(result)
    }
}
