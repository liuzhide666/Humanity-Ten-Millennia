//! The isolated client replays input from genesis. Only this module advances its observed world.
//! All scoring and governance thresholds are research hypotheses, not MODEL parameters.
use crate::briefing;
use crate::council::{Council, Measure};
use crate::grants::{Advice, Grants};
#[path = "granary_case.rs"]
mod granary_case;
use granary_case::GranaryCase;
#[path = "orderbook.rs"]
mod orderbook;
use crate::{
    ai_planner::*, automation::*, decision::*, observe_frozen_world, polity::*, situation::*,
    topology::*,
};
use civ_core::{recording::RecordedWorld, runtime::World};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Input {
    pub scenario: String,
    pub player: u64,
    pub turns: u64,
    pub seed: u64,
    #[serde(default)]
    pub commands: Vec<Order>,
}
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct Order {
    #[serde(default, alias = "id", skip_serializing_if = "Option::is_none")]
    pub command_id: Option<u64>,
    /// Current completed quarter at submission. q is the first eligible execution tick.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub submitted_q: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub destination: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub threshold_bps: Option<i64>,
    pub q: u64,
    pub action: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub situation_id: Option<u64>,
    pub value: i64,
}
pub(crate) const CHAPTER_Q: u64 = 4;
#[derive(Default, serde::Serialize)]
struct Chapter {
    streak_q: u64,
    completed_q: Option<u64>,
    agenda_now: bool,
}

impl Chapter {
    // Readied proposals are never physical construction or a new scientific intervention.
    fn update(&mut self, q: u64, goals: bool, agenda_now: bool) -> bool {
        self.agenda_now = agenda_now;
        self.streak_q = if goals && agenda_now {
            self.streak_q.saturating_add(1)
        } else {
            0
        };
        if self.streak_q == CHAPTER_Q && self.completed_q.is_none() {
            self.completed_q = Some(q);
            return true;
        }
        false
    }
}
#[derive(Default)]
struct Policy {
    chapter: Chapter,
    links: BTreeSet<u64>,
    route_priority_bps: BTreeMap<u64, i64>,
    council: Council,
    proposal: i64,
    administration: i64,
    effort: i64,
    completed: Option<u64>,
    progress: i64,
}
struct Game {
    reg: PolityRegistry,
    map: GovernanceTopology,
    bus: DecisionBus,
    ai: BTreeMap<PolityId, AiPlannerState>,
    policies: BTreeMap<PolityId, Policy>,
    auto: AutomationManager,
    grants: Grants,
    sit: SituationEngine,
    player: PolityId,
    autonomy: bool,
    case: Option<GranaryCase>,
    tier: AutomationTier,
    paused: bool,
    guardrail: i64,
    recent_ai: BTreeMap<PolityId, AiDecisionRecord>,
    serial: u64,
    trace: Vec<Value>,
    receipts: Vec<Value>,
    history: Vec<Value>,
    last_alert: BTreeMap<DecisionTarget, u64>,
}
fn site(id: PolityId) -> SettlementId {
    SettlementId(100 + id.0)
}
fn active(s: &SituationState) -> bool {
    matches!(s.phase, SituationPhase::Escalating | SituationPhase::Climax)
}
impl Game {
    fn new(input: &Input) -> Result<Self, String> {
        let player = PolityId(input.player);
        let autonomy = input.scenario == "autonomy";
        let map = GovernanceTopology::standard_valley_6();
        let mut reg = PolityRegistry::new();
        let mut bus = DecisionBus::new(1);
        let mut ai = BTreeMap::new();
        let mut policies = BTreeMap::new();
        for n in 1..=6 {
            let id = PolityId(n);
            let capital = site(id);
            let human = id == player;
            let profile = match (n + u64::from(autonomy)) % 4 {
                0 => StrategicProfile::StableGovernance,
                1 => StrategicProfile::FoodSecurity,
                2 => StrategicProfile::CooperativeNetwork,
                _ => StrategicProfile::KnowledgeExpansion,
            };
            reg.register(
                &map,
                ShadowPolity {
                    id,
                    name: format!("S{n}"),
                    capital,
                    controller: if human {
                        ControllerKind::Human
                    } else {
                        ControllerKind::Ai
                    },
                    profile,
                    members: [capital].into(),
                    authority: if human {
                        GovernanceAuthority::full_human()
                    } else {
                        GovernanceAuthority::standard_ai()
                    },
                    legitimacy_bps: 7200,
                    control_bps: [(capital, if autonomy { 5300 } else { 6900 })].into(),
                    control_modifier_bps: BTreeMap::new(),
                    shadow_reserve_target_bps: [(capital, if autonomy { 1800 } else { 3000 })]
                        .into(),
                },
            )
            .map_err(|e| format!("{e:?}"))?;
            bus.bind_session(ActorSession {
                actor_id: ActorId(n),
                kind: if human {
                    ActorKind::Human
                } else {
                    ActorKind::Ai
                },
                bound_polity: id,
                automation_enabled: false,
            });
            if !human {
                ai.insert(id, AiPlannerState::default());
            }
            policies.insert(
                id,
                Policy {
                    effort: briefing::CAPACITY,
                    ..Policy::default()
                },
            );
        }
        let sit = SituationEngine::for_polities(&reg.iter().map(|(_, p)| p).collect::<Vec<_>>());
        Ok(Self {
            reg,
            map,
            bus,
            ai,
            policies,
            auto: AutomationManager::default(),
            grants: Grants::default(),
            sit,
            player,
            autonomy,
            case: (input.scenario == granary_case::NAME).then(GranaryCase::default),
            tier: AutomationTier::Manual,
            paused: false,
            guardrail: 10000,
            recent_ai: BTreeMap::new(),
            serial: orderbook::ENGINE_START,
            trace: vec![],
            receipts: vec![],
            history: vec![],
            last_alert: BTreeMap::new(),
        })
    }
    fn payload(&self, command_id: u64, order: &Order) -> Result<DecisionPayload, String> {
        let v = order.value;
        let from = site(self.player);
        if let Some(measure) = Measure::parse(&order.action) {
            return Ok(DecisionPayload::ProposeCouncilDecree {
                decree_id: command_id,
                measure,
                value: v,
            });
        }
        let to = order
            .destination
            .filter(|d| (1..=6).contains(d))
            .map(|d| SettlementId(100 + d));
        let tier = || match v {
            0 => Ok(AutomationTier::Manual),
            1 => Ok(AutomationTier::Assisted),
            2 => Ok(AutomationTier::Delegated),
            _ => Err("InvalidTier".to_string()),
        };
        Ok(match order.action.as_str() {
            "route_priority" => DecisionPayload::SetCorridorIntent {
                from,
                to: to.ok_or("InvalidCorridorEndpoints")?,
                priority_weight_bps: v,
            },
            "delegate_route" | "delegate_office" | "delegate_production" => {
                let scope = match order.action.as_str() {
                    "delegate_route" => DecisionTarget::TradeCorridor {
                        from,
                        to: to.ok_or("InvalidAutomationScope")?,
                    },
                    "delegate_production" => DecisionTarget::Production(self.player),
                    _ => DecisionTarget::Office(self.player),
                };
                DecisionPayload::ConfigureAutomation {
                    scope,
                    tier: tier()?,
                    guardrail_bps: order.threshold_bps.unwrap_or(
                        if order.action == "delegate_route" {
                            10000
                        } else {
                            2500
                        },
                    ),
                }
            }
            "alliance" | "negotiate" | "clan" | "appoint_person" => {
                return Err("P2GateClosed".into());
            }
            "create_settlement" | "transfer_grain" | "levy" => {
                return Err("ScientificAmendmentRequired".into());
            }
            "reserve" => DecisionPayload::SetShadowReserveTarget {
                settlement: from,
                target_ratio_bps: v,
            },
            "institution" | "administration" => DecisionPayload::ProposeInstitutionalDecree {
                decree_id: command_id,
                target_axis: if order.action == "institution" {
                    InstitutionalAxis::Autonomy
                } else {
                    InstitutionalAxis::Administration
                },
                delta_bps: v,
            },
            "link" | "unlink" => DecisionPayload::SetCorridorIntent {
                from,
                to: SettlementId(
                    u64::try_from(v)
                        .ok()
                        .and_then(|x| 100u64.checked_add(x))
                        .unwrap_or_default(),
                ),
                priority_weight_bps: if order.action == "link" { 6500 } else { 0 },
            },
            "respond" => DecisionPayload::ChooseSituationApproach {
                situation_id: order.situation_id.unwrap_or_else(|| {
                    self.sit
                        .situations
                        .values()
                        .find(|s| s.polity_id == self.player && active(s))
                        .map_or(0, |s| s.id)
                }),
                approach_id: u32::try_from(v).unwrap_or_default(),
            },
            "automation" | "reserve_mandate" => DecisionPayload::ConfigureAutomation {
                // Archived "automation: 0" retains its whole-polity meaning.
                scope: if v == 0 && order.action == "automation" {
                    DecisionTarget::Polity(self.player)
                } else {
                    DecisionTarget::Settlement(from)
                },
                tier: match v {
                    0 => AutomationTier::Manual,
                    1 => AutomationTier::Assisted,
                    2 => AutomationTier::Delegated,
                    _ => return Err("InvalidTier".into()),
                },
                guardrail_bps: self.guardrail,
            },
            "guardrail" => DecisionPayload::ConfigureAutomation {
                scope: DecisionTarget::Settlement(from),
                tier: self.tier,
                guardrail_bps: v,
            },
            _ => return Err("UnknownAction".into()),
        })
    }
    fn apply(&mut self, cmd: ProtoCommand) -> Result<(), RejectReason> {
        let id = cmd.polity_id;
        let Some(polity) = self.reg.get_mut(id) else {
            return Err(RejectReason::UnknownPolity);
        };
        let p = self.policies.get_mut(&id).unwrap();
        let charge = briefing::cost(&cmd.payload);
        if p.effort < charge {
            return Err(RejectReason::GovernanceCapacity);
        }
        match cmd.payload {
            DecisionPayload::SetShadowReserveTarget {
                settlement,
                target_ratio_bps,
            } => {
                polity
                    .shadow_reserve_target_bps
                    .insert(settlement, target_ratio_bps);
            }
            DecisionPayload::ProposeInstitutionalDecree {
                delta_bps,
                target_axis,
                ..
            } => {
                let axis = match target_axis {
                    InstitutionalAxis::Autonomy => &mut p.proposal,
                    InstitutionalAxis::Administration => &mut p.administration,
                    _ => return Err(RejectReason::UnauthorizedAction),
                };
                let new_value = axis
                    .checked_add(delta_bps)
                    .filter(|n| (-2500..=2500).contains(n))
                    .ok_or(RejectReason::CumulativeProposalLimit)?;
                *axis = new_value;
                polity.control_modifier_bps.insert(
                    polity.capital,
                    (p.administration - p.proposal).clamp(-5000, 5000),
                );
            }
            DecisionPayload::ProposeCouncilDecree { measure, value, .. } => {
                p.council.propose(measure, value, cmd.quarter)?;
            }
            DecisionPayload::SetCorridorIntent {
                to,
                priority_weight_bps,
                ..
            } => {
                let destination =
                    to.0.checked_sub(100)
                        .ok_or(RejectReason::InvalidCorridorEndpoints)?;
                if priority_weight_bps > 0 {
                    p.links.insert(destination);
                    p.route_priority_bps
                        .insert(destination, priority_weight_bps);
                } else {
                    p.links.remove(&destination);
                    p.route_priority_bps.remove(&destination);
                }
            }
            DecisionPayload::ChooseSituationApproach {
                situation_id,
                approach_id,
            } => {
                let Some(kind) = self
                    .sit
                    .situations
                    .values()
                    .find(|s| s.id == situation_id && s.polity_id == id)
                    .map(|s| s.kind)
                else {
                    return Err(RejectReason::SituationUnavailable);
                };
                if !self.sit.set_approach(id, kind, approach_id) {
                    return Err(RejectReason::InvalidApproach);
                }
            }
            DecisionPayload::ConfigureAutomation {
                scope,
                tier,
                guardrail_bps,
            } => {
                self.last_alert.remove(&scope);
                let rule = AutomationRule {
                    polity_id: id,
                    scope,
                    tier,
                    min_coverage_guardrail_bps: guardrail_bps,
                    auto_pause_on_guardrail: tier == AutomationTier::Delegated,
                };
                match scope {
                    DecisionTarget::Polity(_) => {
                        self.last_alert.clear();
                        self.tier = AutomationTier::Manual;
                        self.grants = Grants::default();
                        self.auto = AutomationManager::default();
                    }
                    DecisionTarget::Settlement(_) => {
                        self.tier = tier;
                        self.guardrail = guardrail_bps;
                        self.auto.set_rule(rule);
                    }
                    _ => self.grants.assign(rule, cmd.quarter),
                }
            }
        }
        p.effort -= charge;
        Ok(())
    }
    // A local, authenticated session control, not a simulation/ledger order.
    fn revoke_delegation(&mut self) {
        self.paused = false;
        self.last_alert.clear();
        self.tier = AutomationTier::Manual;
        self.auto = AutomationManager::default();
        self.grants = Grants::default();
        self.bus.set_delegation(ActorId(10), vec![]);
        self.bus.bind_session(ActorSession {
            actor_id: ActorId(10),
            kind: ActorKind::Automation,
            bound_polity: self.player,
            automation_enabled: false,
        });
    }

    fn step(
        &mut self,
        v: &FrozenWorldView,
        orders: &[(u64, Order)],
        previous: &FrozenWorldView,
        world: &World,
    ) -> Result<(), String> {
        let q = v.quarter;
        let me = self.player;
        let season = Season::from_quarter(q);
        let old_controls: BTreeMap<_, _> = self
            .reg
            .iter()
            .map(|(id, p)| (*id, p.mean_control_bps()))
            .collect();
        let receipt_start = self.receipts.len();
        for p in self.policies.values_mut() {
            p.effort = (p.effort + 1).min(briefing::CAPACITY);
        }
        let ledger = briefing::ledger(world, previous, v, site(me))?;
        let mut quarter_results = Vec::new();
        self.reg
            .step_all_control(&mut self.map, season, 2500)
            .map_err(|e| format!("{e:?}"))?;
        self.bus.clear_situations();
        for s in self.sit.situations.values().filter(|s| active(s)) {
            self.bus.allow_situation(s.id, s.polity_id, vec![1, 2, 3]);
        }
        let mut batch = vec![];
        let mut names = BTreeMap::new();
        for (id, o) in orders {
            match self.payload(*id,o) {
                Ok(payload) => {
                    names.insert(*id, (o.action.clone(),o.submitted_q.unwrap_or(0)));
                    batch.push(ProtoCommand {
                        command_id: *id, world_id: 1, quarter: q, actor_id: ActorId(me.0),polity_id: me,payload,
                    });
                }
                Err(reason) => self.receipts.push(json!({"id":id,"submitted_q":o.submitted_q.unwrap_or(0),"q":q,"action":o.action,"status":"Rejected","reason":reason})),
            }
        }
        // The active mandate is *not* used during a valid replacement quarter.
        // A new rule becomes evaluable after application, on the next snapshot.
        // Validate the same request with the same bus first; invalid edits cannot
        // mask a guardrail or prevent unrelated automation from being proposed.
        let mut changed = BTreeSet::new();
        for cmd in &batch {
            if let DecisionPayload::ConfigureAutomation { scope, .. } = cmd.payload
                && self.bus.validate_command(cmd, q, false, &self.reg).is_ok()
            {
                changed.insert(scope);
            }
        }
        let takeover = changed.contains(&DecisionTarget::Polity(me));
        let revoked: Vec<_> = changed.into_iter().collect();
        if takeover {
            // A single takeover intentionally dominates even newer same-tick grants,
            // not just the commands of the already enabled delegated actor.
            batch.retain(|cmd| {
                if let DecisionPayload::ConfigureAutomation { scope, .. } = cmd.payload
                    && scope != DecisionTarget::Polity(me)
                {
                    let (action, submitted) = &names[&cmd.command_id];
                    self.receipts
                        .push(json!({"id":cmd.command_id,"q":q,"submitted_q":submitted,
                        "action":action,"status":"SupersededByHuman","reason":"ManualTakeover"}));
                    return false;
                }
                true
            });
        }
        let mut alerts = vec![];
        let mut pause_requested = false;
        let pol = &self.policies[&me];
        let player = self.reg.get(me).unwrap();
        let mut advice = if takeover {
            Advice::default()
        } else {
            self.grants.advise(
                v,
                player,
                &pol.council,
                pol.administration,
                &revoked,
                &mut self.serial,
            )?
        };
        if !takeover && !revoked.contains(&DecisionTarget::Settlement(site(me))) {
            let (auto, signals) =
                self.auto
                    .evaluate_quarter(v, player, ActorId(10), &mut self.serial);
            if self.tier == AutomationTier::Delegated {
                advice.grants.push((
                    ActionSlot::ShadowReserveTarget,
                    DecisionTarget::Settlement(site(me)),
                ));
            }
            advice.commands.extend(auto);
            advice.alerts.extend(signals);
        }
        self.bus.bind_session(ActorSession {
            actor_id: ActorId(10),
            kind: ActorKind::Automation,
            bound_polity: me,
            automation_enabled: !advice.grants.is_empty(),
        });
        self.bus.set_delegation(ActorId(10), advice.grants);
        if !advice.alerts.iter().any(|a| a.request_runtime_pause) {
            batch.extend(advice.commands);
        }
        for a in advice.alerts {
            if a.request_runtime_pause {
                pause_requested = true
            }
            if self.last_alert.get(&a.scope).is_none_or(|t| q >= t + 4) || a.request_runtime_pause {
                self.last_alert.insert(a.scope, q);
                alerts.push(a);
            }
        }
        let mut decisions = vec![];
        for (id, planner) in &mut self.ai {
            let p = self.reg.get(*id).unwrap();
            let policy = &self.policies[id];
            let distances = self
                .map
                .distances_from(p.capital, season)
                .map_err(|e| format!("{e:?}"))?;
            let d = planner.plan_observed(
                v,
                &self.reg,
                p,
                ActorId(id.0),
                &mut self.serial,
                Some(LiveContext {
                    distances,
                    active_routes: &policy.route_priority_bps,
                    council: &policy.council,
                    effort: policy.effort,
                    administration: policy.administration,
                }),
            );
            batch.extend(d.issued_command.clone());
            self.recent_ai.insert(*id, d.clone());
            decisions.push(d);
        }
        let submissions = batch.clone();
        let results = self.bus.process_batch(q, false, batch, &self.reg);
        for mut r in results {
            if r.status == ReceiptStatus::Approved {
                let cmd = self
                    .bus
                    .approved_command(r.command_id)
                    .ok_or("missing approved command")?
                    .clone();
                let ok = self.apply(cmd);
                r = self.bus.complete(r.command_id, ok);
            }
            quarter_results.push(r.clone());
            if r.polity_id == me {
                self.receipts.push(json!({"q":q,"action":names.get(&r.command_id).map_or("auto",|n| n.0.as_str()),"submitted_q":names.get(&r.command_id).map_or(q,|n|n.1),"status":r.status,"reason":r.reason,"id":r.command_id}));
            }
        }
        let mut events = vec![];
        let mut civic_events = vec![];
        for (id, p) in self.reg.iter() {
            let context = ContextEvidence {
                neighbor_welfare_gap_bps: briefing::welfare_gap(world, &self.map, p.capital),
                control_declining: Some(p.mean_control_bps() < old_controls[id]),
                corridor_congested: None,
            };
            events.extend(self.sit.step_observed(v, p, context));
            let policy = self.policies.get_mut(id).unwrap();
            let notes = policy.council.step(
                q,
                &mut policy.effort,
                !policy.links.is_empty(),
                policy.administration,
                policy.proposal,
            );
            if *id == me {
                civic_events = notes;
            }
            let stock = &v.settlements[&p.capital];
            let reserve = p.shadow_reserve_target_bps[&p.capital];
            let matched = if self.autonomy {
                policy.proposal >= 500 && !policy.links.is_empty() && reserve <= 3000
            } else {
                reserve >= 3500 && stock.grain_stock_g > 0 && policy.proposal <= 1000
            };
            if policy.progress < 10000 {
                policy.progress =
                    (policy.progress + if matched { 500 } else { -100 }).clamp(0, 10000);
                if policy.progress == 10000 {
                    policy.completed = Some(q);
                }
            }
            let a = &policy.council.assessment;
            let goals = policy.completed.is_some()
                && a.exchange_ready
                && if self.autonomy {
                    a.policy_ready && a.charter_ready
                } else {
                    a.cultivation_ready && a.residential_ready
                };
            if policy.chapter.update(q, goals, matched) && *id == me {
                civic_events.push("ChapterCompleted".into());
            }
        }
        if let Some(case) = &mut self.case {
            let situation = self
                .sit
                .situations
                .get(&(me, SituationKind::ProlongedDroughtGranaryCrisis))
                .ok_or("missing granary situation evidence")?;
            case.observe(q, situation, &events, &v.science_snapshot_hash)?;
        }
        let s = &v.settlements[&site(me)];
        let mut notes = events
            .iter()
            .filter(|e| e.polity_id == me)
            .map(|e| format!("{:?}/{:?}", e.kind, e.to_phase))
            .collect::<Vec<_>>();
        notes.extend(alerts.iter().map(|a| a.reason.clone()));
        notes.extend(civic_events.clone());
        self.paused = pause_requested; // Only this authority acknowledges and stops the next tick.
        self.history.push(json!({"q":q,"chapter":self.policies[&me].chapter,"ledger":ledger,"council":self.policies[&me].council,"civic_events":civic_events,"mandates":self.grants.list(),"advice":advice.notes,"alerts":alerts,"decisions":&self.receipts[receipt_start..],"effort":self.policies[&me].effort,"reserve_bps":self.reg.get(me).unwrap().shadow_reserve_target_bps[&site(me)],"control_bps":self.reg.get(me).unwrap().mean_control_bps(),"population":s.population,"grain_g":s.grain_stock_g,"event":notes.join(" · "),"progress":self.policies[&me].progress,"production_g":s.last_production_g,"consumption_g":s.last_consumption_g,"market_net_g":s.last_market_net_g,"source":"FrozenWorldView/quarter","migration_correlated":s.last_net_migration}));
        self.trace.push(json!({"q":q,"results":quarter_results,"civic_events":civic_events,"advice":advice.notes,"pause_requested":pause_requested,"science":v.science_snapshot_hash,"ai":decisions,"orders":submissions,"alerts":alerts,"paused":self.paused,"events":events,"situations":self.sit.situations.values().collect::<Vec<_>>()}));
        Ok(())
    }
    fn present(&mut self, v: &FrozenWorldView) -> Result<Vec<Value>, String> {
        let mut rows = vec![];
        for (id, p) in self.reg.iter() {
            let s = &v.settlements[&p.capital];
            let policy = &self.policies[id];
            let distances: BTreeMap<_, _> = self
                .map
                .distances_from(p.capital, Season::from_quarter(v.quarter))
                .map_err(|e| format!("{e:?}"))?
                .iter()
                .map(|(s, c)| ((s.0 - 100).to_string(), *c))
                .collect();
            let situation = self
                .sit
                .situations
                .values()
                .find(|s| s.polity_id == *id && active(s))
                .map(|s| {
                    format!(
                        "{:?} · {:?} {}bp / {}",
                        s.kind, s.phase, s.progress_bps, s.selected_approach
                    )
                })
                .unwrap_or_else(|| "无活跃情境".into());
            let fc = evaluate_settlement_forecast(s);
            let decisions = self
                .trace
                .last()
                .and_then(|t| t["results"].as_array())
                .map(|rs| {
                    rs.iter()
                        .filter(|r| r["polity_id"].as_u64() == Some(id.0))
                        .collect::<Vec<_>>()
                })
                .unwrap_or_default();
            let neighbors = self
                .reg
                .iter()
                .filter_map(|(other, peer)| {
                    self.map
                        .is_neighbor(p.capital, peer.capital)
                        .then_some(other.0)
                })
                .collect::<Vec<_>>();
            let situations = self
                .sit
                .situations
                .values()
                .filter(|s| s.polity_id == *id)
                .collect::<Vec<_>>();
            rows.push(json!({"id":id,"council":policy.council,"route_priority_bps":policy.route_priority_bps,"mandates":if *id==self.player{self.grants.list()}else{vec![]},"decisions":decisions,"effort":policy.effort,"administration":policy.administration,"profile":p.profile,"legitimacy_bps":p.legitimacy_bps,
                "guardrail_bps":if *id==self.player{Some(self.guardrail)}else{None},
                "neighbors":neighbors,"ai_detail":self.recent_ai.get(id),"situations":situations,"members":p.members,"population":s.population,"grain_g":s.grain_stock_g,"control_bps":p.mean_control_bps(),"reserve_bps":p.shadow_reserve_target_bps[&p.capital],"strategy":self.ai.get(id).map_or("玩家".to_string(),|a|format!("{:?}",a.current_stance)),"links":policy.links,"agenda":if self.case.is_some(){"基于第306季实际账项，回应本邦粮仓险情"}else if self.autonomy{"自治 ≥500bp · 联系意向 ≥1 · 储备 ≤30%"}else{"储备 ≥35% · 存粮 >0 · 自治 ≤1000bp"},"progress":policy.progress,"situation":situation,"automation":if *id==self.player{self.tier}else{AutomationTier::Manual},"proposal":policy.proposal,"forecast_g":fc.h4.projected_grain_g,"forecast":fc,"distances":distances,"institutions_bps":s.institutions_bps,"market_net_g":s.last_market_net_g}));
        }
        Ok(rows)
    }
}
pub fn run(input: &Input) -> Result<Value, String> {
    if !(1..=6).contains(&input.player)
        || input.turns > 2000
        || input.commands.len() > 8192
        || !matches!(
            input.scenario.as_str(),
            "autonomy" | "agriculture" | granary_case::NAME
        )
        || input.commands.iter().any(|c| c.q == 0 || c.q > 2000)
    {
        return Err("invalid scenario, player or horizon".into());
    }
    if input.scenario == granary_case::NAME
        && (input.seed != granary_case::SEED
            || input.player != granary_case::PLAYER
            || !(granary_case::OPEN..=granary_case::END).contains(&input.turns)
            || input.commands.iter().any(|c| {
                c.q > granary_case::END || c.submitted_q.is_none_or(|s| s < granary_case::OPEN)
            }))
    {
        return Err("granary case requires its fixed observed opening, seed and polity".into());
    }
    let mut g = Game::new(input)?;
    let mut source = RecordedWorld::new(1, input.seed)?;
    let view = |w: &RecordedWorld| -> Result<FrozenWorldView, String> {
        Ok(observe_frozen_world(
            w.world(),
            input.seed,
            w.world().snapshot()?.hashes.snapshot,
        ))
    };
    let mut v = view(&source)?;
    let mut book = orderbook::Orders::new(&input.commands)?;
    book.admit(0, &mut g.receipts);
    for q in 1..=input.turns {
        if book.resume(q, g.paused, &mut g.receipts) {
            g.paused = false;
            g.last_alert.clear();
            g.tier = AutomationTier::Manual;
            g.auto = AutomationManager::default();
            g.grants = Grants::default();
        }
        if g.paused {
            break;
        }
        source.advance(1)?;
        let previous = v;
        v = view(&source)?;
        g.step(&v, &book.due(q), &previous, source.world())?;
        if book.admit(q, &mut g.receipts) {
            g.revoke_delegation();
        }
    }
    book.pending(&mut g.receipts);
    let rows = g.present(&v)?;
    let policy = &g.policies[&g.player];
    let mut outcome = json!({"status":if policy.completed.is_some(){"Completed"}else if v.quarter>=200{"HorizonReached"}else{"InProgress"},
        "chapter":policy.chapter,"first_completed_q":policy.completed,"current_progress_bps":policy.progress,"end_q":200,
        "scope":"SHADOW_AGENDA_ONLY"});
    let chart = briefing::display_history(&g.history, 120);
    let mut parameters = briefing::parameters();
    if let Some(case) = &g.case {
        outcome = json!({"status":if case.first_resolved_q.is_some() {"Completed"}
            else if v.quarter>=granary_case::END {"HorizonReached"} else {"InProgress"},
            "case":case,"first_completed_q":case.first_resolved_q,"chapter":null,
            "end_q":granary_case::END,"scope":"OBSERVED_FROZEN_FLOW_WITH_SHADOW_RESPONSE"});
        parameters["prepared_case"] = json!({"scenario":granary_case::NAME,"source":"unmodified FrozenWorldView",
            "seed":granary_case::SEED,"player":granary_case::PLAYER,"start_q":granary_case::OPEN,
            "end_q":granary_case::END,"opening_science_sha256":granary_case::ENTRY_SHA});
    }
    let parameters_sha = format!("{:x}", Sha256::digest(parameters.to_string().as_bytes()));
    let mut output = json!({"protocol":"HTM-PROTO-REPLAY-V5-ISOLATED","schedule":book.log,"parameters":parameters,"parameter_sha256":parameters_sha,"chart":chart,"outcome":outcome,"rng":crate::rng::PROTO_RNG_VERSION,"registry":civ_protocol::authority::REGISTRY_SHA256,"assumptions":"shadow objectives, last flow persistence, 200/1500 bp loss, grain-only need; no policy writes","input":input,"quarter":v.quarter,"player":input.player,"scenario":input.scenario,"paused":g.paused,"polities":rows,"history":g.history,"receipts":g.receipts,"science_hash":v.science_snapshot_hash,"trace":g.trace,"audit":g.bus.receipt_log()});
    output["hash"] = json!(format!(
        "{:x}",
        Sha256::digest(output.to_string().as_bytes())
    ));
    Ok(output)
}
