//! B2: Unified Human / Delegated-Automation / AI Decision Bus.
//!
//! Resolves SCAFFOLD_REVIEW items `M1-S01` (quarter-scoped conflict key),
//! `M1-S02` (full typed `(u64, u64)` trade corridor key), `M1-S03` (duplicate ID
//! idempotency / conflicting-payload rejection / canonical total order), and
//! `M1-S04` (trusted `ActorSession` -> `PolityId` authorization binding,
//! strict bps bounds, non-finite rejection, valid-only human override).
//!
//! All receipts are explicitly scoped to the prototype and never claim
//! production scientific mutation.

use crate::polity::{ControllerKind, PolityId, PolityRegistry};
use crate::topology::{BPS_SCALE, SettlementId};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum ActorKind {
    Human = 0,
    Automation = 1,
    Ai = 2,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub struct ActorId(pub u64);

/// Trusted session binding verified by the host, preventing self-reported spoofing (`M1-S04`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ActorSession {
    pub actor_id: ActorId,
    pub kind: ActorKind,
    pub bound_polity: PolityId,
    pub automation_enabled: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum InstitutionalAxis {
    Centralization,
    Participation,
    Administration,
    Redistribution,
    Autonomy,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum AutomationTier {
    Manual,
    Assisted,
    Delegated,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum DecisionTarget {
    Polity(PolityId),
    Settlement(SettlementId),
    /// Full typed `(u64, u64)` endpoints preventing bit-packing collision (`M1-S02`).
    TradeCorridor {
        from: SettlementId,
        to: SettlementId,
    },
    Situation(u64),
    /// Local low-risk administration or production-planning docket, not personnel.
    Office(PolityId),
    Production(PolityId),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum ActionSlot {
    ShadowReserveTarget,
    InstitutionalDecree,
    CorridorIntent,
    SituationApproach,
    AutomationRule,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum DecisionPayload {
    SetShadowReserveTarget {
        settlement: SettlementId,
        target_ratio_bps: i64,
    },
    ProposeInstitutionalDecree {
        decree_id: u64,
        /// Restored per `M1-S06` alignment with P0-02 specification.
        target_axis: InstitutionalAxis,
        delta_bps: i64,
    },
    SetCorridorIntent {
        from: SettlementId,
        to: SettlementId,
        priority_weight_bps: i64,
    },
    ChooseSituationApproach {
        situation_id: u64,
        approach_id: u32,
    },
    /// Typed research amendment to an institutional petition. Shares its authority,
    /// governance point budget and conflict slot with every ordinary decree.
    ProposeCouncilDecree {
        decree_id: u64,
        measure: crate::council::Measure,
        value: i64,
    },
    ConfigureAutomation {
        scope: DecisionTarget,
        tier: AutomationTier,
        guardrail_bps: i64,
    },
}

impl DecisionPayload {
    #[must_use]
    pub const fn action_slot(&self) -> ActionSlot {
        match self {
            Self::SetShadowReserveTarget { .. } => ActionSlot::ShadowReserveTarget,
            Self::ProposeCouncilDecree { .. } | Self::ProposeInstitutionalDecree { .. } => {
                ActionSlot::InstitutionalDecree
            }
            Self::SetCorridorIntent { .. } => ActionSlot::CorridorIntent,
            Self::ChooseSituationApproach { .. } => ActionSlot::SituationApproach,
            Self::ConfigureAutomation { .. } => ActionSlot::AutomationRule,
        }
    }

    #[must_use]
    pub const fn target(&self, polity: PolityId) -> DecisionTarget {
        match *self {
            Self::SetShadowReserveTarget { settlement, .. } => {
                DecisionTarget::Settlement(settlement)
            }
            Self::ProposeCouncilDecree { .. } | Self::ProposeInstitutionalDecree { .. } => {
                DecisionTarget::Polity(polity)
            }
            Self::SetCorridorIntent { from, to, .. } => DecisionTarget::TradeCorridor { from, to },
            Self::ChooseSituationApproach { situation_id, .. } => {
                DecisionTarget::Situation(situation_id)
            }
            Self::ConfigureAutomation { scope, .. } => scope,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub struct ProtoCommand {
    pub command_id: u64,
    pub world_id: u64,
    pub quarter: u64,
    pub polity_id: PolityId,
    pub actor_id: ActorId,
    pub payload: DecisionPayload,
}

/// Full conflict domain key including `quarter` (`M1-S01`) and typed `DecisionTarget` (`M1-S02`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub struct ConflictKey {
    pub world_id: u64,
    pub quarter: u64,
    pub polity_id: PolityId,
    pub target: DecisionTarget,
    pub slot: ActionSlot,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum ReceiptStatus {
    Queued,
    /// Won arbitration. The shadow executor must still report the outcome.
    Approved,
    ExecutionFailed,
    /// Applied strictly to isolated prototype shadow state (never production `civ-core`).
    ShadowApplied,
    Rejected,
    SupersededByHuman,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum RejectReason {
    None,
    WrongWorld,
    WrongQuarter,
    ZeroCommandId,
    DuplicateIdPayloadMismatch,
    UnknownActorSession,
    ActorPolityMismatch,
    UnknownPolity,
    UnauthorizedAction,
    AiCannotConfigureAutomation,
    AutomationNotEnabled,
    ForeignSettlementTarget,
    InvalidCorridorEndpoints,
    ValueOutOfBounds,
    ConflictingSameSlotCommand,
    InvalidAutomationScope,
    SituationUnavailable,
    InvalidApproach,
    ExecutionFailed,
    UnknownCommand,
    LegitimacyTooLow,
    OutsideDelegatedScope,
    CumulativeProposalLimit,
    GovernanceCapacity,
    MissingObservations,
    RequiresRoadPlan,
    RequiresHousingPlan,
    AlreadyReviewed,
    ProjectInProgress,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct DecisionReceipt {
    pub command_id: u64,
    pub world_id: u64,
    pub quarter: u64,
    pub polity_id: PolityId,
    pub actor_id: ActorId,
    pub status: ReceiptStatus,
    pub reason: RejectReason,
    pub layer_tag: String,
}

impl DecisionReceipt {
    pub const SHADOW_LAYER_TAG: &'static str = "PROTO_SHADOW_ONLY";

    #[must_use]
    fn new(cmd: &ProtoCommand, status: ReceiptStatus, reason: RejectReason) -> Self {
        Self {
            command_id: cmd.command_id,
            world_id: cmd.world_id,
            quarter: cmd.quarter,
            polity_id: cmd.polity_id,
            actor_id: cmd.actor_id,
            status,
            reason,
            layer_tag: Self::SHADOW_LAYER_TAG.to_string(),
        }
    }
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct DecisionBus {
    world_id: u64,
    sessions: BTreeMap<ActorId, ActorSession>,
    /// Historical command registry for exact idempotency vs mismatch rejection (`M1-S03`).
    seen: BTreeMap<u64, (ProtoCommand, DecisionReceipt)>,
    #[serde(default)]
    queued: BTreeMap<u64, ProtoCommand>,
    /// Trusted host snapshot of selectable situations only.
    #[serde(skip)]
    situations: BTreeMap<u64, (PolityId, Vec<u32>)>,
    /// Trusted movement evidence only; never accepted in an actor's command.
    #[serde(skip)]
    movement_support: BTreeMap<PolityId, i64>,
    #[serde(skip)]
    delegated: BTreeMap<ActorId, Vec<(ActionSlot, DecisionTarget)>>,
    log: Vec<DecisionReceipt>,
}

impl DecisionBus {
    #[must_use]
    pub fn new(world_id: u64) -> Self {
        Self {
            world_id,
            ..Self::default()
        }
    }

    pub fn bind_session(&mut self, session: ActorSession) {
        self.delegated.remove(&session.actor_id);
        self.sessions.insert(session.actor_id, session);
    }

    #[must_use]
    pub fn receipt_log(&self) -> &[DecisionReceipt] {
        &self.log
    }

    /// Rebuild from active phases before processing the current quarter.
    pub fn set_movement_support(&mut self, polity: PolityId, measured_bps: Option<i64>) {
        self.movement_support.remove(&polity);
        if let Some(n) = measured_bps.filter(|n| (0..=BPS_SCALE).contains(n)) {
            self.movement_support.insert(polity, n);
        }
    }

    /// Replace (never extend) a host-verified mandate. Rebinding drops all grants.
    pub fn set_delegation(&mut self, actor: ActorId, scopes: Vec<(ActionSlot, DecisionTarget)>) {
        self.delegated.insert(actor, scopes);
    }

    pub fn clear_situations(&mut self) {
        self.situations.clear();
    }

    pub fn allow_situation(&mut self, id: u64, owner: PolityId, options: Vec<u32>) {
        self.situations.insert(id, (owner, options));
    }

    pub fn approved_command(&self, id: u64) -> Option<&ProtoCommand> {
        let (cmd, receipt) = self.seen.get(&id)?;
        (receipt.status == ReceiptStatus::Approved).then_some(cmd)
    }

    /// Only an outstanding approval may transition to an execution result.
    pub fn finish(&mut self, id: u64, success: bool) -> DecisionReceipt {
        self.complete(
            id,
            if success {
                Ok(())
            } else {
                Err(RejectReason::ExecutionFailed)
            },
        )
    }

    pub fn complete(&mut self, id: u64, result: Result<(), RejectReason>) -> DecisionReceipt {
        let Some((_, receipt)) = self.seen.get_mut(&id) else {
            if let Some(cmd) = self.queued.get(&id) {
                return DecisionReceipt::new(cmd, ReceiptStatus::Queued, RejectReason::None);
            }
            return DecisionReceipt {
                command_id: id,
                world_id: self.world_id,
                quarter: 0,
                polity_id: PolityId(0),
                actor_id: ActorId(0),
                status: ReceiptStatus::Rejected,
                reason: RejectReason::UnknownCommand,
                layer_tag: DecisionReceipt::SHADOW_LAYER_TAG.into(),
            };
        };
        if receipt.status == ReceiptStatus::Approved {
            if let Err(cause) = result {
                receipt.status = ReceiptStatus::ExecutionFailed;
                receipt.reason = cause;
            } else {
                receipt.status = ReceiptStatus::ShadowApplied;
            }
            self.log.push(receipt.clone());
        }
        receipt.clone()
    }

    pub(crate) fn validate_command(
        &self,
        cmd: &ProtoCommand,
        current_quarter: u64,
        allow_multi_quarter: bool,
        registry: &PolityRegistry,
    ) -> Result<ActorSession, RejectReason> {
        if cmd.world_id != self.world_id {
            return Err(RejectReason::WrongWorld);
        }
        if cmd.command_id == 0 {
            return Err(RejectReason::ZeroCommandId);
        }
        if !allow_multi_quarter && cmd.quarter != current_quarter {
            return Err(RejectReason::WrongQuarter);
        }
        if cmd.quarter < current_quarter {
            return Err(RejectReason::WrongQuarter);
        }
        let Some(&session) = self.sessions.get(&cmd.actor_id) else {
            return Err(RejectReason::UnknownActorSession);
        };
        if session.bound_polity != cmd.polity_id {
            return Err(RejectReason::ActorPolityMismatch);
        }
        let Some(polity) = registry.get(cmd.polity_id) else {
            return Err(RejectReason::UnknownPolity);
        };
        // Controller-kind consistency check: AI cannot impersonate human polity and vice versa.
        match (session.kind, polity.controller) {
            (ActorKind::Human | ActorKind::Automation, ControllerKind::Ai)
            | (ActorKind::Ai, ControllerKind::Human) => {
                return Err(RejectReason::ActorPolityMismatch);
            }
            _ => {}
        }
        if session.kind == ActorKind::Automation && !session.automation_enabled {
            return Err(RejectReason::AutomationNotEnabled);
        }

        if session.kind == ActorKind::Automation
            && !matches!(cmd.payload, DecisionPayload::ConfigureAutomation { .. })
        {
            // Legacy sessions were only granted routine grain balancing.
            // A conflict slot is deliberately wider than an actor's authorization.
            // A production rule only changes priorities. Office rules can neither
            // change autonomy nor convert a limited office mandate into a building.
            let scope = match &cmd.payload {
                DecisionPayload::ProposeCouncilDecree {
                    measure: crate::council::Measure::Priority,
                    ..
                } => DecisionTarget::Production(cmd.polity_id),
                DecisionPayload::ProposeInstitutionalDecree {
                    target_axis: InstitutionalAxis::Administration,
                    delta_bps: 100,
                    ..
                } => DecisionTarget::Office(cmd.polity_id),
                DecisionPayload::ProposeInstitutionalDecree { .. }
                | DecisionPayload::ProposeCouncilDecree { .. } => {
                    return Err(RejectReason::OutsideDelegatedScope);
                }
                _ => cmd.payload.target(cmd.polity_id),
            };
            let key = (cmd.payload.action_slot(), scope);
            let granted = self
                .delegated
                .get(&cmd.actor_id)
                .map_or(key.0 == ActionSlot::ShadowReserveTarget, |grants| {
                    grants.contains(&key)
                });
            if !granted {
                return Err(RejectReason::OutsideDelegatedScope);
            }
        }

        match &cmd.payload {
            DecisionPayload::SetShadowReserveTarget {
                settlement,
                target_ratio_bps,
            } => {
                if !polity.authority.can_set_shadow_reserve_target {
                    return Err(RejectReason::UnauthorizedAction);
                }
                if !polity.owns(*settlement) {
                    return Err(RejectReason::ForeignSettlementTarget);
                }
                if !(0..=BPS_SCALE).contains(target_ratio_bps) {
                    return Err(RejectReason::ValueOutOfBounds);
                }
            }
            DecisionPayload::ProposeCouncilDecree {
                decree_id,
                measure,
                value,
            } => {
                if !polity.authority.can_propose_decree {
                    return Err(RejectReason::UnauthorizedAction);
                }
                if polity.legitimacy_bps < 2500
                    && !self
                        .movement_support
                        .get(&polity.id)
                        .is_some_and(|n| *n >= 2500)
                {
                    return Err(RejectReason::LegitimacyTooLow);
                }
                if *decree_id == 0 || !measure.legal(*value) {
                    return Err(RejectReason::ValueOutOfBounds);
                }
            }
            DecisionPayload::ProposeInstitutionalDecree {
                decree_id,
                delta_bps,
                ..
            } => {
                if !polity.authority.can_propose_decree {
                    return Err(RejectReason::UnauthorizedAction);
                }
                if polity.legitimacy_bps < 2500
                    && !self
                        .movement_support
                        .get(&polity.id)
                        .is_some_and(|&n| n >= 2500)
                {
                    return Err(RejectReason::LegitimacyTooLow);
                }
                if *decree_id == 0 || !(-2500..=2500).contains(delta_bps) {
                    return Err(RejectReason::ValueOutOfBounds);
                }
            }
            DecisionPayload::SetCorridorIntent {
                from,
                to,
                priority_weight_bps,
            } => {
                if !polity.authority.can_set_corridor_intent {
                    return Err(RejectReason::UnauthorizedAction);
                }
                if from == to || !polity.owns(*from) {
                    return Err(RejectReason::InvalidCorridorEndpoints);
                }
                if registry.owner_of(*to).is_none() {
                    return Err(RejectReason::InvalidCorridorEndpoints);
                }
                if !(0..=BPS_SCALE).contains(priority_weight_bps) {
                    return Err(RejectReason::ValueOutOfBounds);
                }
            }
            DecisionPayload::ChooseSituationApproach {
                situation_id,
                approach_id,
            } => {
                if !polity.authority.can_choose_situation_option {
                    return Err(RejectReason::UnauthorizedAction);
                }
                if *situation_id == 0 || *approach_id == 0 {
                    return Err(RejectReason::ValueOutOfBounds);
                }
                let Some((owner, options)) = self.situations.get(situation_id) else {
                    return Err(RejectReason::SituationUnavailable);
                };
                if *owner != cmd.polity_id {
                    return Err(RejectReason::UnauthorizedAction);
                }
                if !options.contains(approach_id) {
                    return Err(RejectReason::InvalidApproach);
                }
            }
            DecisionPayload::ConfigureAutomation {
                scope,
                guardrail_bps,
                ..
            } => {
                if session.kind != ActorKind::Human || !polity.authority.can_configure_automation {
                    return Err(RejectReason::AiCannotConfigureAutomation);
                }
                let authorized = match *scope {
                    DecisionTarget::Polity(id)
                    | DecisionTarget::Office(id)
                    | DecisionTarget::Production(id) => id == cmd.polity_id,
                    DecisionTarget::Settlement(id) => polity.owns(id),
                    DecisionTarget::TradeCorridor { from, to } => {
                        from != to && polity.owns(from) && registry.owner_of(to).is_some()
                    }
                    DecisionTarget::Situation(_) => false,
                };
                if !authorized {
                    return Err(RejectReason::InvalidAutomationScope);
                }
                if !(0..=BPS_SCALE).contains(guardrail_bps) {
                    return Err(RejectReason::ValueOutOfBounds);
                }
            }
        }
        Ok(session)
    }

    /// Arbitrate a batch of commands deterministically independent of input order.
    ///
    /// Rules enforced:
    /// 1. Validate first, arbitrate second (`M1-S04`): invalid human commands never swallow valid automation.
    /// 2. Conflict domain is `(world, quarter, polity, target, action_slot)` (`M1-S01`, `M1-S02`).
    /// 3. Exact duplicate `(command_id, identical payload)` is idempotent; same `command_id` with different payload is rejected (`M1-S03`).
    /// 4. Within the same valid conflict slot, Human supersedes Automation; two conflicting same-priority commands reject the later `command_id`.
    pub fn process_batch(
        &mut self,
        current_quarter: u64,
        allow_multi_quarter: bool,
        mut batch: Vec<ProtoCommand>,
        registry: &PolityRegistry,
    ) -> Vec<DecisionReceipt> {
        // Revalidate due commands together with fresh submissions, even on empty ticks.
        // A previously queued immutable envelope owns its ID, including on its due tick.
        // Treat an attempted replacement separately instead of poisoning the original group.
        let due: BTreeMap<_, _> = self
            .queued
            .extract_if(.., |_, c| c.quarter <= current_quarter)
            .collect();
        let mut rejected = Vec::new();
        batch.retain(|incoming| {
            if let Some(saved) = due.get(&incoming.command_id) {
                if incoming != saved {
                    rejected.push(incoming.clone());
                }
                false
            } else {
                true
            }
        });
        batch.extend(due.into_values());
        rejected.sort_unstable();
        rejected.dedup();
        // ProtoCommand orders by ID first and all other fields as tie breakers.
        batch.sort_unstable();
        let mut groups: Vec<_> = batch
            .chunk_by(|a, b| a.command_id == b.command_id)
            .collect();
        groups.sort_by_key(|group| {
            let cmd = &group[0];
            (
                cmd.quarter,
                cmd.polity_id,
                self.sessions
                    .get(&cmd.actor_id)
                    .map_or(u8::MAX, |s| s.kind as u8),
                cmd.command_id,
            )
        });

        let mut winners = BTreeMap::new();
        let mut receipts = Vec::with_capacity(groups.len());
        for group in groups {
            let cmd = &group[0];
            let id = cmd.command_id;
            let collision = group.last() != Some(cmd);
            let mismatch = || {
                DecisionReceipt::new(
                    cmd,
                    ReceiptStatus::Rejected,
                    RejectReason::DuplicateIdPayloadMismatch,
                )
            };
            // A retry cannot replace a previous committed decision or queued command.
            if let Some((previous, receipt)) = self.seen.get(&id) {
                if collision || cmd != previous {
                    let rejected = mismatch();
                    self.log.push(rejected.clone());
                    receipts.push(rejected);
                } else {
                    receipts.push(receipt.clone());
                }
                continue;
            }
            if let Some(previous) = self.queued.get(&id) {
                if collision || cmd != previous {
                    let rejected = mismatch();
                    self.log.push(rejected.clone());
                    receipts.push(rejected);
                } else {
                    receipts.push(DecisionReceipt::new(
                        cmd,
                        ReceiptStatus::Queued,
                        RejectReason::None,
                    ));
                }
                continue;
            }

            let (status, reason) = if collision {
                (
                    ReceiptStatus::Rejected,
                    RejectReason::DuplicateIdPayloadMismatch,
                )
            } else {
                match self.validate_command(cmd, current_quarter, allow_multi_quarter, registry) {
                    Err(reason) => (ReceiptStatus::Rejected, reason),
                    Ok(_) if cmd.quarter > current_quarter => {
                        (ReceiptStatus::Queued, RejectReason::None)
                    }
                    Ok(session) => {
                        let key = ConflictKey {
                            world_id: cmd.world_id,
                            quarter: cmd.quarter,
                            polity_id: cmd.polity_id,
                            target: cmd.payload.target(cmd.polity_id),
                            slot: cmd.payload.action_slot(),
                        };
                        // Canonical ordering puts the highest priority valid command first.
                        match winners.get(&key) {
                            None => {
                                winners.insert(key, session.kind);
                                (ReceiptStatus::Approved, RejectReason::None)
                            }
                            Some(ActorKind::Human) if session.kind == ActorKind::Automation => {
                                (ReceiptStatus::SupersededByHuman, RejectReason::None)
                            }
                            Some(_) => (
                                ReceiptStatus::Rejected,
                                RejectReason::ConflictingSameSlotCommand,
                            ),
                        }
                    }
                }
            };
            let receipt = DecisionReceipt::new(cmd, status, reason);
            if status == ReceiptStatus::Queued {
                self.queued.insert(id, cmd.clone());
            } else {
                self.seen.insert(id, (cmd.clone(), receipt.clone()));
            }
            self.log.push(receipt.clone());
            receipts.push(receipt);
        }
        for conflict in rejected {
            let r = DecisionReceipt::new(
                &conflict,
                ReceiptStatus::Rejected,
                RejectReason::DuplicateIdPayloadMismatch,
            );
            self.log.push(r.clone());
            receipts.push(r);
        }
        receipts
    }
}
