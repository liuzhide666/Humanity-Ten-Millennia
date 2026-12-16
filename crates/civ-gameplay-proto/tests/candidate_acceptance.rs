//! RED reproductions against 8495a181; all examples execute real prototype entry points.
use civ_gameplay_proto::{
    decision::*,
    polity::{PolityId, PolityRegistry},
    runtime::{Input, run},
    topology::{GovernanceTopology, SettlementId},
};
use serde_json::{Value, json};

fn state() -> (PolityRegistry, DecisionBus) {
    let reg =
        PolityRegistry::scenario_river_polities(&GovernanceTopology::standard_valley_6()).unwrap();
    let mut bus = DecisionBus::new(1);
    for (i, kind) in [(1, ActorKind::Human), (2, ActorKind::Automation)] {
        bus.bind_session(ActorSession {
            actor_id: ActorId(i),
            bound_polity: PolityId(1),
            kind,
            automation_enabled: i == 2,
        });
    }
    (reg, bus)
}
fn action(id: u64, q: u64, reserve: i64) -> ProtoCommand {
    ProtoCommand {
        actor_id: ActorId(1),
        world_id: 1,
        command_id: id,
        quarter: q,
        polity_id: PolityId(1),
        payload: DecisionPayload::SetShadowReserveTarget {
            settlement: SettlementId(101),
            target_ratio_bps: reserve,
        },
    }
}

#[test]
fn due_queue_cannot_be_cancelled_by_same_id_mismatch() {
    let (reg, mut bus) = state();
    assert_eq!(
        bus.process_batch(1, true, vec![action(5, 2, 3000)], &reg)[0].status,
        ReceiptStatus::Queued
    );
    let result = bus.process_batch(2, false, vec![action(5, 2, 2000)], &reg);
    assert!(
        result
            .iter()
            .any(|r| r.reason == RejectReason::DuplicateIdPayloadMismatch)
    );
    assert_eq!(bus.approved_command(5), Some(&action(5, 2, 3000)));
    assert_eq!(bus.finish(5, true).status, ReceiptStatus::ShadowApplied);
    assert_eq!(
        bus.process_batch(3, false, vec![action(5, 2, 3000)], &reg)[0].status,
        ReceiptStatus::ShadowApplied
    );
}
#[test]
fn low_legitimacy_blocks_decrees_and_automation_is_not_a_blank_cheque() {
    let (mut reg, mut bus) = state();
    let mut c = action(23, 1, 0);
    c.payload = DecisionPayload::ProposeInstitutionalDecree {
        decree_id: 10,
        target_axis: InstitutionalAxis::Autonomy,
        delta_bps: 200,
    };
    reg.get_mut(PolityId(1)).unwrap().legitimacy_bps = 2499;
    assert_eq!(
        bus.process_batch(1, false, vec![c.clone()], &reg)[0].status,
        ReceiptStatus::Rejected
    );
    reg.get_mut(PolityId(1)).unwrap().legitimacy_bps = 2500;
    c.command_id += 1;
    assert_eq!(
        bus.process_batch(1, false, vec![c.clone()], &reg)[0].status,
        ReceiptStatus::Approved
    );
    c.actor_id = ActorId(2);
    c.command_id += 1;
    c.quarter = 2;
    assert_eq!(
        bus.process_batch(2, false, vec![c], &reg)[0].status,
        ReceiptStatus::Rejected
    );
}
fn trial(s: &str, player: u64, turns: u64, cmd: Value) -> Value {
    let spec: Input = serde_json::from_value(
        json!({"scenario":s,"player":player,"turns":turns,"seed":2026120601,"commands":cmd}),
    )
    .unwrap();
    run(&spec).unwrap()
}
#[test]
fn one_settlement_cannot_become_a_three_settlement_kingdom() {
    let game = trial("agriculture", 1, 40, json!([]));
    for tick in game["trace"].as_array().unwrap() {
        for evt in tick["events"].as_array().unwrap() {
            assert_ne!(evt["kind"], "ConfederationToEarlyKingship", "{evt}");
        }
    }
}
#[test]
fn two_complete_scenarios_have_verifiable_costed_result_and_different_shadow_state() {
    let a = trial(
        "agriculture",
        1,
        40,
        json!([{"q":1,"action":"reserve","value":4100}]),
    );
    let b = trial(
        "autonomy",
        1,
        40,
        json!([{"q":1,"action":"link","value":2},{"q":2,"action":"institution","value":500}]),
    );
    assert_eq!(a["science_hash"], b["science_hash"]);
    for game in [&a, &b] {
        assert_eq!(game["outcome"]["status"], "Completed");
        assert!(game["outcome"]["first_completed_q"].as_u64().is_some());
        assert!(game["polities"][0]["decisions"].is_array());
        assert!(game["polities"][1]["ai_detail"]["candidates"].is_array());
        assert!(game["history"][0]["ledger"]["closing_g"].is_i64());
        assert!(
            game["history"][0]["ledger"]["reconciled"]
                .as_bool()
                .unwrap()
        );
        assert!(game["history"][0]["ledger"]["top_factors"].is_array());
        assert!(game["history"][0]["ledger"]["migration_evidence"] == "CORRELATED_OBSERVATION");
        assert!(game["parameters"]["schema"].is_string());
    }
    assert_ne!(
        a["polities"][0]["control_bps"],
        b["polities"][0]["control_bps"]
    );
}
#[test]
fn issued_into_future_has_an_explicit_pending_receipt_not_an_execution() {
    let game = trial(
        "agriculture",
        2,
        2,
        json!([{"q":5,"action":"reserve","value":7000}]),
    );
    assert_eq!(game["polities"][1]["reserve_bps"], 3000);
    assert_eq!(game["receipts"][0]["status"], "Queued");
    assert_eq!(game["receipts"][0]["q"], 5);
}
#[test]
fn policy_rejection_carries_cause_and_preserves_previous_value() {
    let game = trial(
        "autonomy",
        2,
        2,
        json!([{"q":1,"action":"institution","value":2500},{"q":2,"action":"institution","value":1}]),
    );
    assert_eq!(game["polities"][1]["proposal"], 2500);
    assert_eq!(game["receipts"][1]["status"], "ExecutionFailed");
    assert_eq!(game["receipts"][1]["reason"], "CumulativeProposalLimit");
}
#[test]
fn principal_can_set_and_revoke_guardrail_without_side_effects() {
    let g = trial(
        "agriculture",
        1,
        12,
        json!([{"q":1,"action":"guardrail","value":9500},{"q":2,"action":"automation","value":1},{"q":3,"action":"automation","value":0}]),
    );
    assert_eq!(g["polities"][0]["guardrail_bps"], 9500);
    assert_eq!(g["polities"][0]["automation"], "Manual");
    assert!(
        g["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|x| x["action"] != "auto")
    );
}
#[test]
fn signed_legitimacy_exception_is_scoped_and_reversible() {
    let (mut reg, mut bus) = state();
    reg.get_mut(PolityId(1)).unwrap().legitimacy_bps = 2400;
    for (q, support, ok) in [
        (1, Some(2499), false),
        (2, Some(2500), true),
        (3, Some(10_001), false),
        (4, None, false),
    ] {
        bus.set_movement_support(PolityId(1), support);
        let mut c = action(q, q, 0);
        c.payload = DecisionPayload::ProposeInstitutionalDecree {
            decree_id: q,
            target_axis: InstitutionalAxis::Autonomy,
            delta_bps: 100,
        };
        let r = bus.process_batch(q, false, vec![c], &reg);
        assert_eq!(r[0].status == ReceiptStatus::Approved, ok);
    }
}
#[test]
fn policy_budget_is_charged_only_after_real_effects() {
    let mut commands = vec![];
    for q in 1..=5 {
        commands.push(json!({"q":q,"action":"institution","value":100}));
    }
    let played = trial("autonomy", 2, 5, json!(commands));
    assert_eq!(played["receipts"][3]["reason"], "GovernanceCapacity");
    assert_eq!(played["polities"][1]["proposal"], 400);
    assert_eq!(played["polities"][1]["effort"], 0);
    assert_eq!(played["history"][3]["effort"], 2);
}
#[test]
fn verified_ledger_and_raw_history_do_not_depend_on_chart_budget() {
    let mut input =
        json!({"scenario":"agriculture","player":3,"turns":200,"seed":2026120601,"commands":[]});
    let a = run(&serde_json::from_value(input.clone()).unwrap()).unwrap();
    assert_eq!(a["history"].as_array().unwrap().len(), 200);
    assert!(a["chart"].as_array().unwrap().len() <= 120);
    for h in a["history"].as_array().unwrap() {
        let l = &h["ledger"];
        let total = l["components"]
            .as_array()
            .unwrap()
            .iter()
            .fold(l["opening_g"].as_i64().unwrap(), |sum, x| {
                sum + x["delta"].as_i64().unwrap()
            });
        assert_eq!(total, l["closing_g"].as_i64().unwrap());
    }
    input["commands"] = json!([{"q":1,"action":"reserve","value":4550}]);
    let b = run(&serde_json::from_value(input.clone()).unwrap()).unwrap();
    let c = run(&serde_json::from_value(input).unwrap()).unwrap();
    assert_eq!(
        serde_json::to_vec(&b).unwrap(),
        serde_json::to_vec(&c).unwrap()
    );
    assert_ne!(a["hash"], b["hash"]);
    assert_eq!(a["science_hash"], b["science_hash"]);
}
#[test]
fn all_four_lifecycles_require_and_record_independent_evidence() {
    use civ_gameplay_proto::{ai_planner::*, situation::*};
    let (mut reg, _) = state();
    let p = reg.get_mut(PolityId(1)).unwrap();
    assert!(p.members.len() >= 3);
    p.control_bps = p.members.iter().map(|s| (*s, 8000)).collect();
    let mut v = FrozenWorldView {
        world_id: 1,
        world_seed: 7,
        quarter: 1,
        science_snapshot_hash: "SYNTHETIC".into(),
        settlements: p
            .members
            .iter()
            .map(|s| {
                (
                    *s,
                    FrozenSettlementSnapshot {
                        settlement_id: *s,
                        population: 200,
                        grain_stock_g: 200_000,
                        granary_cap_g: 2_000_000,
                        last_production_g: Some(50_000),
                        last_market_net_g: Some(0),
                        last_consumption_g: Some(500_000),
                        last_net_migration: Some(-28),
                        market_spread_bps: Some(3000),
                        institutions_bps: [7500; 5],
                        granary_spoilage_bps: 200,
                        overflow_spoilage_bps: 1500,
                    },
                )
            })
            .collect(),
    };
    let mut unknown = SituationEngine::for_polities(&[p]);
    for q in 1..=6 {
        v.quarter = q;
        unknown.step_quarter(&v, p);
    }
    for k in [
        SituationKind::TradeCorridorContestation,
        SituationKind::PopulationOutflowCrisis,
    ] {
        assert_eq!(
            unknown.situations[&(p.id, k)].phase,
            SituationPhase::Dormant
        );
    }
    let mut sim = SituationEngine::for_polities(&[p]);
    let context = ContextEvidence {
        neighbor_welfare_gap_bps: Some(2500),
        control_declining: Some(true),
        corridor_congested: Some(true),
    };

    let food = SituationKind::ProlongedDroughtGranaryCrisis;
    // One site below theoretical coverage with a deficit, but not its own consumption coverage.
    // A second site is below actual coverage but has no deficit. Do not join the two rows.
    let mut cross = v.clone();
    for x in cross.settlements.values_mut() {
        x.last_production_g = Some(600_000);
    }
    let x = cross.settlements.values_mut().next().unwrap();
    x.grain_stock_g = 1_500_000;
    x.last_production_g = Some(20_000);
    let mut split = SituationEngine::for_polities(&[p]);
    for q in 1..=4 {
        cross.quarter = q;
        split.step_observed(&cross, p, context);
    }
    assert_eq!(
        split.situations[&(p.id, food)].phase,
        SituationPhase::Dormant,
        "paired evidence required"
    );
    // Two different sites having a short deficit in alternating quarters are not a
    // continuous drought at either site.
    let mut alternating = SituationEngine::for_polities(&[p]);
    for q in 1..=8 {
        cross.quarter = q;
        for (i, x) in cross.settlements.values_mut().enumerate() {
            x.grain_stock_g = 200_000;
            x.last_production_g = Some(if i == (q % 2) as usize {
                20_000
            } else {
                600_000
            });
        }
        alternating.step_observed(&cross, p, context);
    }
    assert_eq!(
        alternating.situations[&(p.id, food)].phase,
        SituationPhase::Dormant,
        "alternating deficits must not be spliced"
    );
    let mut branches = vec![];
    for choice in 1..=3 {
        let mut fork = SituationEngine::for_polities(&[p]);
        assert!(!fork.set_approach(p.id, food, choice));
        for q in 1..=3 {
            v.quarter = q;
            fork.step_observed(&v, p, context);
        }
        let before = serde_json::to_value(&fork.situations[&(p.id, food)]).unwrap();
        assert_eq!(before["response_chosen"], false);
        assert!(fork.set_approach(p.id, food, choice));
        v.quarter = 4;
        fork.step_observed(&v, p, context);
        let after = serde_json::to_value(&fork.situations[&(p.id, food)]).unwrap();
        assert_eq!(after["response_chosen"], true);
        branches.push(
            after["progress_bps"].as_i64().unwrap() - before["progress_bps"].as_i64().unwrap(),
        );
        for q in 5..=42 {
            v.quarter = q;
            fork.step_observed(&v, p, context);
            if fork.situations[&(p.id, food)].phase == SituationPhase::Dormant {
                break;
            }
        }
        let cleared = serde_json::to_value(&fork.situations[&(p.id, food)]).unwrap();
        assert_eq!(cleared["response_chosen"], false);
        assert_eq!(cleared["phase"], "Dormant");
    }
    assert_eq!(branches, [1500, 900, 1900]);
    for q in 1..=45 {
        v.quarter = q;
        sim.step_observed(&v, p, context);
        let phases = sim.situations.clone();
        assert!(sim.step_observed(&v, p, context).is_empty());
        assert_eq!(phases, sim.situations);
    }
    for s in sim.situations.values() {
        let events = sim
            .events
            .iter()
            .filter(|e| e.kind == s.kind)
            .collect::<Vec<_>>();
        assert!(
            events
                .iter()
                .filter(|e| e.to_phase == SituationPhase::Escalating)
                .count()
                >= 2
        );
        for stage in [
            SituationPhase::Climax,
            SituationPhase::Resolved,
            SituationPhase::Dormant,
        ] {
            assert!(events.iter().any(|e| e.to_phase == stage));
        }
    }
}

// Independent review 534fbe0: exercise the wire API, not only the internal bus.
#[test]
fn wire_ids_stabilize_arbitration_retries_and_legacy_input() {
    for explicit in [true, false] {
        let mut rows = vec![
            json!({"q":1,"action":"reserve","value":1700}),
            json!({"q":1,"action":"reserve","value":3300}),
        ];
        if explicit {
            rows[0]["command_id"] = json!(24);
            rows[1]["command_id"] = json!(7);
        }
        let a = trial("agriculture", 1, 1, json!(rows));
        rows.reverse();
        let b = trial("agriculture", 1, 1, json!(rows));
        assert_eq!(
            a["polities"], b["polities"],
            "input order changed the actual result"
        );
        if explicit {
            assert_eq!(a["polities"][0]["reserve_bps"], 3300);
        }
        rows.push(rows[0].clone());
        let retry = trial("agriculture", 1, 1, json!(rows));
        assert_eq!(b["polities"], retry["polities"]);
        assert_eq!(b["audit"], retry["audit"]);
        assert_eq!(retry["input"]["commands"].as_array().unwrap().len(), 3);
    }
}
#[test]
fn wire_distinguishes_conflict_queue_and_effective_dates() {
    let a = json!({"command_id":82,"submitted_q":0,"q":4,"action":"reserve","value":4800});
    let b = json!({"command_id":82,"submitted_q":0,"q":4,"action":"reserve","value":3700});
    for commands in [json!([a, b]), json!([b, a])] {
        let conflict = trial("agriculture", 2, 4, commands);
        assert_eq!(conflict["polities"][1]["reserve_bps"], 3000);
        assert!(
            conflict["receipts"]
                .as_array()
                .unwrap()
                .iter()
                .all(|r| r["reason"] == "DuplicateIdPayloadMismatch")
        );
    }
    let mut late = b.clone();
    late["submitted_q"] = json!(2);
    let early = trial("agriculture", 2, 1, json!([late, a]));
    assert_eq!(early["receipts"].as_array().unwrap().len(), 1);
    assert_eq!(early["receipts"][0]["id"], 82);
    assert_eq!(early["receipts"][0]["status"], "Queued");
    let played = trial("agriculture", 2, 4, json!([late, a]));
    assert_eq!(played["polities"][1]["reserve_bps"], 4800);
    assert_eq!(
        played["receipts"][0]["reason"],
        "DuplicateIdPayloadMismatch"
    );
    assert_eq!(played["receipts"][1]["status"], "ShadowApplied");
    assert_eq!(played["receipts"][1]["id"], 82);
    assert_eq!(played["schedule"][0]["status"], "Queued");
    assert_eq!(played["schedule"][0]["submitted_q"], 0);
}
#[test]
fn clients_cannot_impersonate_engine_or_change_the_past() {
    let extreme = u64::MAX;
    let game = trial(
        "autonomy",
        1,
        2,
        json!([
          {"command_id":0,"q":1,"action":"reserve","value":9999},
          {"command_id":extreme,"q":1,"action":"institution","value":500},
          {"command_id":6,"submitted_q":2,"q":1,"action":"link","value":2},
          {"command_id":7,"submitted_q":0,"q":1,"action":"resume","value":1}
        ]),
    );
    assert_eq!(game["polities"][0]["reserve_bps"], 1800);
    assert_eq!(game["polities"][0]["proposal"], 0);
    assert_eq!(game["polities"][0]["links"], json!([]));
    assert_eq!(game["receipts"].as_array().unwrap().len(), 4);
    assert!(
        game["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["status"] == "Rejected")
    );
}

#[test]
fn partial_polity_observations_never_create_aggregate_evidence() {
    use civ_gameplay_proto::{ai_planner::*, situation::*};
    let (reg, _) = state();
    let p = reg.get(PolityId(1)).unwrap();
    assert!(p.members.len() > 1);
    let mut v = FrozenWorldView {
        world_id: 1,
        world_seed: 7,
        quarter: 1,
        science_snapshot_hash: "SYNTHETIC".into(),
        settlements: p
            .members
            .iter()
            .map(|s| {
                (
                    *s,
                    FrozenSettlementSnapshot {
                        settlement_id: *s,
                        population: 200,
                        grain_stock_g: 2_000_000_000,
                        granary_cap_g: 3_000_000_000,
                        last_production_g: Some(300_000_000),
                        last_market_net_g: Some(0),
                        last_consumption_g: Some(500_000),
                        last_net_migration: Some(-30),
                        market_spread_bps: Some(4000),
                        institutions_bps: [7500; 5],
                        granary_spoilage_bps: 200,
                        overflow_spoilage_bps: 1500,
                    },
                )
            })
            .collect(),
    };
    let mut sim = SituationEngine::for_polities(&[p]);
    let ctx = ContextEvidence {
        neighbor_welfare_gap_bps: Some(2000),
        control_declining: Some(true),
        corridor_congested: Some(true),
    };
    let missing = v.settlements.get_mut(&p.capital).unwrap();
    missing.last_net_migration = None;
    missing.last_consumption_g = None;
    missing.market_spread_bps = None;
    for q in 1..=8 {
        v.quarter = q;
        sim.step_observed(&v, p, ctx);
    }
    for k in [
        SituationKind::PopulationOutflowCrisis,
        SituationKind::TradeCorridorContestation,
    ] {
        let s = &sim.situations[&(p.id, k)];
        assert_eq!(s.consecutive_trigger_quarters, 0);
        assert!(
            s.last_status_note.starts_with("UNKNOWN") || s.last_status_note.starts_with("MISSING")
        );
    }
    assert!(sim.agendas.iter().all(|a| a.progress_bps == 0));
}

#[test]
fn bad_id_cannot_cancel_a_legacy_order_and_retry_cannot_double_charge() {
    let old = json!({"q":1,"action":"reserve","value":4000});
    let legacy = trial("agriculture", 1, 1, json!([old]));
    let bad =
        json!({"command_id":legacy["receipts"][0]["id"],"q":1,"action":"reserve","value":9000});
    let played = trial("agriculture", 1, 1, json!([old, bad]));
    assert_eq!(played["polities"][0]["reserve_bps"], 4000);
    assert!(
        played["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .any(|x| x["reason"] == "ReservedCommandId")
    );
    let played = trial(
        "agriculture",
        1,
        2,
        json!([
           {"command_id":7,"q":1,"submitted_q":0,"action":"institution","value":500},
           {"command_id":7,"q":1,"submitted_q":1,"action":"institution","value":500}
        ]),
    );
    assert_eq!(played["polities"][0]["proposal"], 500);
    assert_eq!(played["schedule"][1]["status"], "RetryAcknowledged");
}
#[test]
fn real_cli_accepts_large_replay_as_an_input_file() {
    let spec = json!({"scenario":"agriculture","player":1,"turns":1,"seed":2026120601,"commands":(1..=250).map(|cmd|json!({"command_id":cmd,"submitted_q":0,"q":cmd,"action":"institution","value":100})).collect::<Vec<_>>()});
    let path = std::env::temp_dir().join(format!("riverpolities-wire-{}.json", std::process::id()));
    let bytes = serde_json::to_vec(&spec).unwrap();
    assert!(bytes.len() * 2 > 32767);
    std::fs::write(&path, bytes).unwrap();
    let probe = std::process::Command::new(env!("CARGO_BIN_EXE_civ-proto-sim"))
        .arg("--ui-request")
        .arg(&path)
        .output()
        .unwrap();
    std::fs::remove_file(path).unwrap();
    assert!(probe.status.success());
    assert!(
        probe.stdout.is_ascii(),
        "Godot OS.execute can split UTF-8 at any pipe boundary"
    );
    let state: Value = serde_json::from_slice(&probe.stdout).unwrap();
    assert_eq!(state["polities"][0]["strategy"], "玩家");
    assert_eq!(state["input"], spec);
    assert_eq!(state["schedule"].as_array().unwrap().len(), 250);
    assert!(state["trace"].is_null());
}
