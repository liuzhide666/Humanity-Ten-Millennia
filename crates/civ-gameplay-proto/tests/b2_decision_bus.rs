use civ_gameplay_proto::decision::{
    ActorId, ActorKind, ActorSession, AutomationTier, DecisionBus, DecisionPayload, DecisionTarget,
    ProtoCommand, ReceiptStatus, RejectReason,
};
use civ_gameplay_proto::polity::{PolityId, PolityRegistry};
use civ_gameplay_proto::topology::{GovernanceTopology, SettlementId};

fn setup() -> (PolityRegistry, DecisionBus) {
    let topo = GovernanceTopology::standard_valley_6();
    let reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    let mut bus = DecisionBus::new(1);
    bus.bind_session(ActorSession {
        actor_id: ActorId(10),
        kind: ActorKind::Human,
        bound_polity: PolityId(1),
        automation_enabled: false,
    });
    bus.bind_session(ActorSession {
        actor_id: ActorId(11),
        kind: ActorKind::Automation,
        bound_polity: PolityId(1),
        automation_enabled: true,
    });
    bus.bind_session(ActorSession {
        actor_id: ActorId(20),
        kind: ActorKind::Ai,
        bound_polity: PolityId(2),
        automation_enabled: false,
    });
    (reg, bus)
}

#[test]
fn b2_m1_s01_cross_quarter_does_not_overwrite_and_same_quarter_human_supersedes() {
    let (reg, mut bus) = setup();
    let q12_human = ProtoCommand {
        command_id: 1,
        world_id: 1,
        quarter: 12,
        polity_id: PolityId(1),
        actor_id: ActorId(10),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: 4000,
        },
    };
    let q12_auto = ProtoCommand {
        command_id: 2,
        world_id: 1,
        quarter: 12,
        polity_id: PolityId(1),
        actor_id: ActorId(11),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: 3000,
        },
    };
    // M1-S01: q13 automation for S101 must NOT be superseded by q12 human!
    let q13_auto = ProtoCommand {
        command_id: 3,
        world_id: 1,
        quarter: 13,
        polity_id: PolityId(1),
        actor_id: ActorId(11),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: 3500,
        },
    };

    let receipts = bus.process_batch(12, true, vec![q13_auto, q12_auto, q12_human], &reg);
    let r1 = receipts.iter().find(|r| r.command_id == 1).unwrap();
    let r2 = receipts.iter().find(|r| r.command_id == 2).unwrap();
    let r3 = receipts.iter().find(|r| r.command_id == 3).unwrap();
    assert_eq!(r1.status, ReceiptStatus::Approved);
    assert_eq!(r2.status, ReceiptStatus::SupersededByHuman);
    assert_eq!(r3.status, ReceiptStatus::Queued);
}

#[test]
fn b2_m1_s02_full_u64_trade_corridor_keys_do_not_collide() {
    let mut topo = GovernanceTopology::new();
    let s1 = SettlementId(1);
    let s2 = SettlementId(2);
    let s_high = SettlementId((1u64 << 32) + 1);
    for s in [s1, s2, s_high] {
        topo.add_node(s).unwrap();
    }
    let mut reg = PolityRegistry::new();
    reg.register(
        &topo,
        civ_gameplay_proto::polity::ShadowPolity {
            id: PolityId(1),
            name: "HighIdTest".into(),
            controller: civ_gameplay_proto::polity::ControllerKind::Human,
            profile: civ_gameplay_proto::polity::StrategicProfile::FoodSecurity,
            capital: s1,
            members: [s1, s2, s_high].into_iter().collect(),
            authority: civ_gameplay_proto::polity::GovernanceAuthority::full_human(),
            legitimacy_bps: 8000,
            control_bps: Default::default(),
            control_modifier_bps: Default::default(),
            shadow_reserve_target_bps: Default::default(),
        },
    )
    .unwrap();
    let mut bus = DecisionBus::new(1);
    bus.bind_session(ActorSession {
        actor_id: ActorId(1),
        kind: ActorKind::Human,
        bound_polity: PolityId(1),
        automation_enabled: false,
    });

    let c1 = ProtoCommand {
        command_id: 10,
        world_id: 1,
        quarter: 1,
        polity_id: PolityId(1),
        actor_id: ActorId(1),
        payload: DecisionPayload::SetCorridorIntent {
            from: s1,
            to: s2,
            priority_weight_bps: 5000,
        },
    };
    let c2 = ProtoCommand {
        command_id: 11,
        world_id: 1,
        quarter: 1,
        polity_id: PolityId(1),
        actor_id: ActorId(1),
        payload: DecisionPayload::SetCorridorIntent {
            from: s_high,
            to: s2,
            priority_weight_bps: 7000,
        },
    };
    let res = bus.process_batch(1, false, vec![c1, c2], &reg);
    assert_eq!(res.len(), 2);
    assert!(res.iter().all(|r| r.status == ReceiptStatus::Approved));
}

#[test]
fn b2_m1_s03_s04_duplicate_id_ai_overreach_and_invalid_human_does_not_swallow_auto() {
    let (reg, mut bus) = setup();
    // Invalid human command (out-of-bounds target_ratio_bps = 15000) must NOT swallow valid auto!
    let bad_human = ProtoCommand {
        command_id: 100,
        world_id: 1,
        quarter: 5,
        polity_id: PolityId(1),
        actor_id: ActorId(10),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: 15_000,
        },
    };
    let good_auto = ProtoCommand {
        command_id: 101,
        world_id: 1,
        quarter: 5,
        polity_id: PolityId(1),
        actor_id: ActorId(11),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: 3000,
        },
    };
    // AI attempting to configure automation -> rejected
    let ai_auto_cfg = ProtoCommand {
        command_id: 102,
        world_id: 1,
        quarter: 5,
        polity_id: PolityId(2),
        actor_id: ActorId(20),
        payload: DecisionPayload::ConfigureAutomation {
            scope: DecisionTarget::Polity(PolityId(2)),
            tier: AutomationTier::Delegated,
            guardrail_bps: 2000,
        },
    };
    // AI attempting to control foreign settlement 101 -> rejected
    let ai_foreign = ProtoCommand {
        command_id: 103,
        world_id: 1,
        quarter: 5,
        polity_id: PolityId(2),
        actor_id: ActorId(20),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: 2000,
        },
    };

    let receipts = bus.process_batch(
        5,
        false,
        vec![ai_foreign, ai_auto_cfg, good_auto.clone(), bad_human],
        &reg,
    );
    assert_eq!(
        receipts
            .iter()
            .find(|r| r.command_id == 100)
            .unwrap()
            .reason,
        RejectReason::ValueOutOfBounds
    );
    assert_eq!(
        receipts
            .iter()
            .find(|r| r.command_id == 101)
            .unwrap()
            .status,
        ReceiptStatus::Approved
    );
    assert_eq!(
        receipts
            .iter()
            .find(|r| r.command_id == 102)
            .unwrap()
            .reason,
        RejectReason::AiCannotConfigureAutomation
    );
    assert_eq!(
        receipts
            .iter()
            .find(|r| r.command_id == 103)
            .unwrap()
            .reason,
        RejectReason::ForeignSettlementTarget
    );

    // M1-S03: exact duplicate command_id with same payload is idempotent; different payload rejected
    let replay_same = bus.process_batch(5, false, vec![good_auto.clone()], &reg);
    assert_eq!(replay_same[0].status, ReceiptStatus::Approved);

    let mut mutated = good_auto;
    mutated.payload = DecisionPayload::SetShadowReserveTarget {
        settlement: SettlementId(101),
        target_ratio_bps: 4500,
    };
    let replay_diff = bus.process_batch(5, false, vec![mutated], &reg);
    assert_eq!(replay_diff[0].status, ReceiptStatus::Rejected);
    assert_eq!(
        replay_diff[0].reason,
        RejectReason::DuplicateIdPayloadMismatch
    );
}

fn reserve(id: u64, ratio: i64) -> ProtoCommand {
    ProtoCommand {
        command_id: id,
        world_id: 1,
        quarter: 5,
        polity_id: PolityId(1),
        actor_id: ActorId(10),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: ratio,
        },
    }
}

#[test]
fn identical_retries_are_one_decision() {
    let (reg, mut bus) = setup();
    let cmd = reserve(1, 4000);
    let result = bus.process_batch(5, false, vec![cmd.clone(), cmd.clone()], &reg);
    assert_eq!(result.len(), 1);
    assert_eq!(bus.receipt_log().len(), 1);
    assert_eq!(bus.process_batch(5, false, vec![cmd], &reg), result);
    assert_eq!(bus.receipt_log().len(), 1);
}

#[test]
fn all_collision_permutations_reject_before_arbitration() {
    let mut other = reserve(1, 3000);
    other.actor_id = ActorId(11);
    let cmds = [reserve(1, 2000), reserve(1, 10001), other];
    let mut reference = None;
    for order in [
        [0, 1, 2],
        [0, 2, 1],
        [1, 0, 2],
        [1, 2, 0],
        [2, 0, 1],
        [2, 1, 0],
    ] {
        let (reg, mut bus) = setup();
        let batch = order.map(|i| cmds[i].clone()).to_vec();
        let result = bus.process_batch(5, false, batch, &reg);
        assert_eq!(result.len(), 1);
        assert_eq!(result[0].reason, RejectReason::DuplicateIdPayloadMismatch);
        assert_eq!(bus.receipt_log(), result);
        let serialized = serde_json::to_vec(&bus).unwrap();
        assert_eq!(
            *reference.get_or_insert_with(|| serialized.clone()),
            serialized
        );
        for cmd in &cmds {
            assert_eq!(
                bus.process_batch(5, false, vec![cmd.clone()], &reg)[0].status,
                ReceiptStatus::Rejected
            );
        }
    }
}

#[test]
fn unauthorized_situation_and_scopes_fail_closed() {
    let (reg, mut bus) = setup();
    let mut cmd = reserve(1, 1000);
    cmd.payload = DecisionPayload::ChooseSituationApproach {
        situation_id: 9,
        approach_id: 1,
    };
    assert_eq!(
        bus.process_batch(5, false, vec![cmd.clone()], &reg)[0].status,
        ReceiptStatus::Rejected
    );
    for scope in [
        DecisionTarget::Polity(PolityId(2)),
        DecisionTarget::Settlement(SettlementId(999)),
        DecisionTarget::Situation(9),
        DecisionTarget::TradeCorridor {
            from: SettlementId(101),
            to: SettlementId(101),
        },
    ] {
        cmd.command_id += 1;
        cmd.payload = DecisionPayload::ConfigureAutomation {
            scope,
            tier: AutomationTier::Manual,
            guardrail_bps: 4000,
        };
        assert_eq!(
            bus.process_batch(5, false, vec![cmd.clone()], &reg)[0].status,
            ReceiptStatus::Rejected
        );
    }
}

#[test]
fn due_queue_roundtrip_and_terminal_receipts() {
    let (reg, mut bus) = setup();
    let cmd = reserve(9, 5000);
    assert_eq!(
        bus.process_batch(3, true, vec![cmd.clone()], &reg)[0].status,
        ReceiptStatus::Queued
    );
    assert!(bus.approved_command(9).is_none());
    assert_eq!(bus.finish(9, true).status, ReceiptStatus::Queued);
    let mut bus: DecisionBus = serde_json::from_slice(&serde_json::to_vec(&bus).unwrap()).unwrap();
    assert!(bus.process_batch(4, false, vec![], &reg).is_empty());
    assert_eq!(
        bus.process_batch(5, false, vec![cmd.clone()], &reg)[0].status,
        ReceiptStatus::Approved
    );
    assert_eq!(bus.approved_command(9), Some(&cmd));
    let done = bus.finish(9, true);
    assert_eq!(done.status, ReceiptStatus::ShadowApplied);
    assert_eq!(bus.finish(9, false), done);
    assert_eq!(bus.process_batch(6, false, vec![cmd], &reg), vec![done]);
    assert!(bus.approved_command(9).is_none());
    assert_eq!(bus.receipt_log().len(), 3);
    let failed = reserve(10, 5000);
    bus.process_batch(5, false, vec![failed.clone()], &reg);
    let error = bus.finish(10, false);
    assert_eq!(error.status, ReceiptStatus::ExecutionFailed);
    assert_eq!(bus.process_batch(5, false, vec![failed], &reg), vec![error]);
    assert!(bus.approved_command(10).is_none());
}

#[test]
fn situation_owner_options_and_phase_rechecked_at_due_date() {
    let (reg, mut bus) = setup();
    let mut cmd = reserve(1, 1000);
    cmd.payload = DecisionPayload::ChooseSituationApproach {
        situation_id: 9,
        approach_id: 2,
    };
    bus.allow_situation(9, PolityId(2), vec![2]);
    assert_eq!(
        bus.process_batch(4, true, vec![cmd.clone()], &reg)[0].reason,
        RejectReason::UnauthorizedAction
    );
    cmd.command_id += 1;
    bus.allow_situation(9, PolityId(1), vec![1]);
    assert_eq!(
        bus.process_batch(4, true, vec![cmd.clone()], &reg)[0].reason,
        RejectReason::InvalidApproach
    );
    cmd.command_id += 1;
    bus.allow_situation(9, PolityId(1), vec![1, 2]);
    assert_eq!(
        bus.process_batch(4, true, vec![cmd], &reg)[0].status,
        ReceiptStatus::Queued
    );
    bus.clear_situations();
    assert_eq!(
        bus.process_batch(5, false, vec![], &reg)[0].reason,
        RejectReason::SituationUnavailable
    );
}

#[test]
fn due_automation_loses_to_fresh_human_even_with_lower_id() {
    let (reg, mut bus) = setup();
    let mut auto = reserve(1, 2000);
    auto.actor_id = ActorId(11);
    bus.process_batch(4, true, vec![auto], &reg);
    let result = bus.process_batch(5, false, vec![reserve(100, 3000)], &reg);
    assert_eq!(result.len(), 2);
    assert_eq!(result[0].command_id, 100);
    assert_eq!(result[0].status, ReceiptStatus::Approved);
    assert_eq!(result[1].status, ReceiptStatus::SupersededByHuman);
}

#[test]
fn routine_production_cannot_authorize_works_or_a_general_decree() {
    use civ_gameplay_proto::council::Measure;
    use civ_gameplay_proto::decision::ActionSlot;
    let (reg, mut bus) = setup();
    let delegated = ActorId(11);
    bus.set_delegation(
        delegated,
        vec![(
            ActionSlot::InstitutionalDecree,
            DecisionTarget::Production(PolityId(1)),
        )],
    );
    for (q, m, expect) in [
        (1, Measure::Priority, ReceiptStatus::Approved),
        (2, Measure::Housing, ReceiptStatus::Rejected),
    ] {
        let c = ProtoCommand {
            command_id: q,
            world_id: 1,
            quarter: q,
            polity_id: PolityId(1),
            actor_id: delegated,
            payload: DecisionPayload::ProposeCouncilDecree {
                decree_id: q,
                measure: m,
                value: 1,
            },
        };
        let r = bus.process_batch(q, false, vec![c], &reg);
        assert_eq!(r[0].status, expect);
    }
}
