//! B5: 3-Tier Player Automation Delegation, Guardrails, and Runtime Auto-Pause.
//!
//! Automation can only emit prototype commands authorized for its bound human
//! polity. When metrics breach guardrails, automation stops and emits an alert
//! + runtime `AutoPauseSignal` without altering scientific simulation state.

use crate::ai_planner::{FrozenWorldView, RationCoverage, evaluate_settlement_forecast};
use crate::decision::{ActorId, AutomationTier, DecisionPayload, DecisionTarget, ProtoCommand};
use crate::polity::{PolityId, ShadowPolity};
use crate::topology::SettlementId;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct AutomationRule {
    pub polity_id: PolityId,
    pub scope: DecisionTarget,
    pub tier: AutomationTier,
    /// Minimum ration coverage in bps (e.g. 20000 = 2.0 quarters) below which automation halts & alerts.
    pub min_coverage_guardrail_bps: i64,
    /// Auto-pause runtime control when guardrail is breached (never alters science).
    pub auto_pause_on_guardrail: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct AutomationAlert {
    pub scope: DecisionTarget,
    pub quarter: u64,
    pub polity_id: PolityId,
    pub settlement_id: SettlementId,
    pub reason: String,
    pub request_runtime_pause: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct AutomationManager {
    rules: BTreeMap<(PolityId, DecisionTarget), AutomationRule>,
}

impl AutomationManager {
    pub fn set_rule(&mut self, rule: AutomationRule) {
        self.rules.insert((rule.polity_id, rule.scope), rule);
    }

    #[must_use]
    pub fn get_rule(&self, polity_id: PolityId, scope: DecisionTarget) -> Option<&AutomationRule> {
        self.rules.get(&(polity_id, scope))
    }

    /// Generate delegated prototype commands and guardrail alerts for one quarter.
    /// Never generates commands for foreign settlements or Manual/Assisted tiers.
    pub fn evaluate_quarter(
        &self,
        view: &FrozenWorldView,
        polity: &ShadowPolity,
        automation_actor: ActorId,
        next_command_id: &mut u64,
    ) -> (Vec<ProtoCommand>, Vec<AutomationAlert>) {
        let mut commands = Vec::new();
        let mut alerts = Vec::new();

        for &sid in &polity.members {
            let rule = self
                .rules
                .get(&(polity.id, DecisionTarget::Settlement(sid)))
                .or_else(|| {
                    self.rules
                        .get(&(polity.id, DecisionTarget::Polity(polity.id)))
                });
            let Some(rule) = rule else {
                continue;
            };
            if rule.tier == AutomationTier::Manual {
                continue;
            }
            let coverage = view
                .settlements
                .get(&sid)
                .map(|s| evaluate_settlement_forecast(s).ration_coverage);
            if let Some(RationCoverage::QuartersBps(cov)) = coverage {
                if cov <= rule.min_coverage_guardrail_bps || polity.legitimacy_bps < 2500 {
                    alerts.push(AutomationAlert {
                        scope: rule.scope,
                        quarter: view.quarter,
                        polity_id: polity.id,
                        settlement_id: sid,
                        reason: format!(
                            "GUARDRAIL_CHECK(coverage={} floor={} legitimacy={})",
                            cov, rule.min_coverage_guardrail_bps, polity.legitimacy_bps
                        ),
                        request_runtime_pause: rule.auto_pause_on_guardrail,
                    });
                    // Guardrail halts delegation so the human takes over explicitly.
                    continue;
                }
                if rule.tier == AutomationTier::Delegated
                    && polity.authority.can_set_shadow_reserve_target
                    && cov < rule.min_coverage_guardrail_bps.saturating_add(10_000)
                {
                    let Some(id) = next_command_id.checked_add(1) else {
                        break;
                    };
                    *next_command_id = id;
                    commands.push(ProtoCommand {
                        command_id: *next_command_id,
                        world_id: view.world_id,
                        quarter: view.quarter,
                        polity_id: polity.id,
                        actor_id: automation_actor,
                        payload: DecisionPayload::SetShadowReserveTarget {
                            settlement: sid,
                            target_ratio_bps: 3500,
                        },
                    });
                }
            } else {
                alerts.push(AutomationAlert {
                    scope: rule.scope,
                    quarter: view.quarter,
                    polity_id: polity.id,
                    settlement_id: sid,
                    reason: "UNKNOWN_RATION_COVERAGE".into(),
                    request_runtime_pause: rule.auto_pause_on_guardrail,
                });
            }
        }

        // One alert per domain per quarter, preserving all affected settlement IDs in the record.
        let mut grouped: BTreeMap<DecisionTarget, AutomationAlert> = BTreeMap::new();
        for a in alerts {
            grouped
                .entry(a.scope)
                .and_modify(|entry| {
                    entry
                        .reason
                        .push_str(&format!(" · S{}:{}", a.settlement_id.0, a.reason));
                    entry.request_runtime_pause |= a.request_runtime_pause;
                })
                .or_insert(a);
        }
        if grouped.values().any(|a| a.request_runtime_pause)
            || grouped.contains_key(&DecisionTarget::Polity(polity.id))
        {
            commands.clear();
        }
        (commands, grouped.into_values().collect())
    }
}
