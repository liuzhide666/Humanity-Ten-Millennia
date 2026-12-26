//! End-to-end policy experiments: a passed vote is not a completed project.
use civ_gameplay_proto::runtime::run;
use serde_json::{Value, json};

fn issue(q: u64, kind: &str, value: i64) -> Value {
    json!({"command_id":q*1000+1,"q":q, "submitted_q":q-1,"action":kind,"value":value})
}
fn play(turns: u64, commands: Vec<Value>) -> Value {
    let input = json!({"scenario":"agriculture","player":1,"seed":2026120601,"turns":turns,"commands":commands});
    run(&serde_json::from_value(input).unwrap()).unwrap()
}
fn town(s: &Value) -> &Value {
    &s["polities"][0]["council"]
}

#[test]
fn works_commit_the_docket_before_delayed_completion_and_preconditions() {
    let commands = vec![
        issue(1, "ford", 1),
        issue(2, "road", 1),
        issue(3, "housing", 1),
        issue(8, "ford", 1),
    ];
    let early = play(2, commands.clone());
    assert_eq!(early["receipts"][0]["reason"], "RequiresRoadPlan");
    assert_eq!(town(&early)["active"]["kind"], "Road");
    assert_eq!(town(&early)["active"]["work"], 0);
    let done = play(16, commands);
    assert_eq!(done["receipts"][2]["reason"], "ProjectInProgress");
    assert!(town(&done)["completed"]["Road"].is_u64());
    assert!(town(&done)["completed"]["Ford"].is_u64());
    assert!(town(&done)["completed"]["Housing"].is_null());
    assert_eq!(done["science_hash"], play(16, vec![])["science_hash"]);
    assert!(
        done["history"]
            .as_array()
            .unwrap()
            .iter()
            .any(|h| h["civic_events"].as_array().is_some_and(|e| !e.is_empty()))
    );
}
#[test]
fn all_five_plans_and_site_study_have_different_costs_and_reproducible_ends() {
    let commands = [
        "housing",
        "granary",
        "road",
        "ford",
        "irrigation",
        "site_survey",
    ]
    .into_iter()
    .enumerate()
    .map(|(i, name)| issue(1 + 12 * i as u64, name, 1))
    .collect::<Vec<_>>();
    let a = play(75, commands.clone());
    assert_eq!(town(&a)["completed"].as_object().map(|x| x.len()), Some(6));
    let b = play(75, commands);
    assert_eq!(a["hash"], b["hash"]);
    assert_eq!(
        town(&a)["scope"],
        "RESEARCH_PLANS_NOT_PHYSICAL_CONSTRUCTION"
    );
    assert!(
        a["polities"]
            .as_array()
            .unwrap()
            .iter()
            .all(|p| p["members"].as_array().unwrap().len() == 1)
    );
}
#[test]
fn labor_is_conservative_and_doctrines_do_not_rewrite_observed_accounts() {
    let commands = vec![
        issue(1, "labor_farm", 5500),
        issue(4, "labor_knowledge", 1500),
        issue(7, "crop_share", 6500),
        issue(10, "priority", 3),
        issue(13, "contribution", 1200),
        issue(16, "research", 2),
    ];
    let a = play(38, commands);
    assert_eq!(town(&a)["labor_bps"][5], 1500);
    assert_eq!(
        town(&a)["labor_bps"]
            .as_array()
            .unwrap()
            .iter()
            .map(|n| n.as_i64().unwrap())
            .sum::<i64>(),
        10000
    );
    assert_eq!(town(&a)["crop_share_bps"], 6500);
    assert_eq!(town(&a)["contribution_proposal_bps"], 1200);
    assert!(town(&a)["knowledge"][1].as_i64().unwrap() > 0);
    let b = play(38, vec![]);
    assert_eq!(a["science_hash"], b["science_hash"]);
    for t in 0..38 {
        assert_eq!(a["history"][t]["ledger"], b["history"][t]["ledger"]);
    }
}
#[test]
fn out_of_range_or_unsupported_actions_never_change_accounts() {
    let mut commands = vec![
        issue(1, "labor_farm", i64::MAX),
        issue(2, "contribution", 2501),
        issue(3, "district", 0),
        issue(4, "alliance", 1),
        issue(5, "create_settlement", 1),
    ];
    commands.push(issue(6, "transfer_grain", -1));
    let s = play(6, commands);
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["status"] == "Rejected")
    );
    assert_eq!(s["receipts"][3]["reason"], "P2GateClosed");
    assert_eq!(s["receipts"][4]["reason"], "ScientificAmendmentRequired");
    assert_eq!(s["polities"][0]["effort"], 8);
    assert_eq!(s["science_hash"], play(6, vec![])["science_hash"]);
}

#[test]
fn local_authority_petitions_and_feedback_are_measurable_without_fake_character_or_clan() {
    let s = play(
        22,
        vec![
            issue(1, "office", 1),
            issue(4, "district", 2),
            issue(7, "assembly", 2),
            issue(10, "settlement_policy", 1),
            issue(13, "civic_charter", 2),
            issue(16, "migration_policy", 2),
        ],
    );
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["status"] == "ShadowApplied")
    );
    for key in [
        "office",
        "district",
        "assembly",
        "settlement_policy",
        "civic_charter",
        "migration_policy",
    ] {
        assert!(town(&s)[key].as_i64().unwrap() > 0);
    }
    assert_eq!(s["polities"][0]["members"], json!([101]));
    assert_eq!(s["history"][21]["council"], s["polities"][0]["council"]);
}
#[test]
fn routine_and_corridor_delegation_are_scoped_reversible_and_human_first() {
    let mut grant = issue(1, "delegate_route", 2);
    grant["destination"] = json!(2);
    grant["threshold_bps"] = json!(0);
    let mut grant2 = issue(2, "delegate_office", 2);
    grant2["threshold_bps"] = json!(2500);
    // Different requests, not a duplicate identity conflict.
    grant2["command_id"] = json!(2002);
    let s = play(
        15,
        vec![
            grant,
            grant2,
            issue(2, "unlink", 2),
            issue(8, "automation", 0),
        ],
    );
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .any(|r| r["status"] == "SupersededByHuman")
    );
    let powers = s["history"][5]["mandates"].as_array().unwrap();
    assert_eq!(powers.len(), 2);
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .any(|r| r["action"] == "auto" && r["status"] == "ShadowApplied")
    );
    assert!(s["polities"][0]["mandates"].as_array().unwrap().is_empty());
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["action"] != "auto" || r["q"].as_u64().unwrap() < 8)
    );
    assert_eq!(s["science_hash"], play(15, vec![])["science_hash"]);
}

#[test]
fn safety_stop_is_acknowledged_exactly_once_and_explicit_recovery_revokes_all() {
    let mut grant = issue(1, "delegate_office", 2);
    grant["threshold_bps"] = json!(7200);
    let first = play(12, vec![grant.clone()]);
    assert_eq!(first["paused"], true);
    assert_eq!(first["quarter"], 2);
    assert_eq!(first["trace"][1]["pause_requested"], true);
    assert!(
        first["history"][1]["decisions"]
            .as_array()
            .unwrap()
            .is_empty()
    );
    let second = play(12, vec![grant, issue(3, "resume", 1)]);
    assert_eq!(second["quarter"], 12);
    assert_eq!(second["paused"], false);
    assert_eq!(second["polities"][0]["mandates"], json!([]));
}
#[test]
fn assisted_grant_advises_but_never_acts_and_missing_target_is_a_rejection() {
    let s = play(
        9,
        vec![
            issue(1, "delegate_route", 2),
            issue(2, "delegate_office", 1),
        ],
    );
    assert_eq!(s["receipts"][0]["reason"], "InvalidAutomationScope");
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["action"] != "auto")
    );
    assert!(
        s["history"]
            .as_array()
            .unwrap()
            .iter()
            .any(|h| h["advice"].as_array().is_some_and(|x| !x.is_empty()))
    );
}
#[test]
fn area_specific_route_weight_changes_only_the_intent_book() {
    let mut r = issue(1, "route_priority", 7200);
    r["destination"] = json!(3);
    let s = play(6, vec![r]);
    assert_eq!(s["polities"][0]["route_priority_bps"]["3"], 7200);
    assert_eq!(s["science_hash"], play(6, vec![])["science_hash"]);
}

#[test]
fn changing_two_extreme_labor_targets_never_pushes_a_third_above_80_percent() {
    let mut c = civ_gameplay_proto::council::Council::default();
    for n in [80, 1, 80, 1] {
        for i in (0..6).rev() {
            c.propose(civ_gameplay_proto::council::Measure::Labor(i), n * 100, 1)
                .unwrap();
            assert_eq!(c.labor_bps.iter().sum::<i64>(), 10000);
            assert_eq!(c.labor_bps[i as usize], n * 100);
            assert!(
                c.labor_bps.iter().all(|p| (100..=8000).contains(p)),
                "{:?}",
                c.labor_bps
            );
        }
    }
}

#[test]
fn takeover_cannot_accidentally_regrant_on_the_same_tick() {
    let mut grant = issue(3, "delegate_production", 2);
    grant["command_id"] = json!(3003);
    for cmds in [
        vec![grant.clone(), issue(3, "automation", 0)],
        vec![issue(3, "automation", 0), grant.clone()],
    ] {
        let s = play(6, cmds);
        assert_eq!(s["polities"][0]["mandates"], json!([]));
        assert!(
            s["receipts"]
                .as_array()
                .unwrap()
                .iter()
                .any(|r| r["reason"] == "ManualTakeover")
        );
    }
}

#[test]
fn replacing_a_live_mandate_blocks_its_old_authority_before_this_quarter() {
    let mut first = issue(1, "delegate_office", 2);
    first["threshold_bps"] = json!(2500);
    let mut tighter = issue(2, "delegate_office", 2);
    tighter["threshold_bps"] = json!(8100);
    let s = play(4, vec![first, tighter]);
    assert_eq!(s["polities"][0]["administration"], 0);
    assert_eq!(s["quarter"], 3);
    assert_eq!(s["paused"], true);
    assert!(
        s["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["action"] != "auto")
    );
}

#[test]
fn an_assisted_notice_does_not_silently_revoke_an_independent_mandate() {
    let mut first = issue(1, "delegate_production", 1);
    first["threshold_bps"] = json!(8100);
    let second = issue(2, "delegate_office", 2);
    let s = play(4, vec![first, second]);
    assert_eq!(s["polities"][0]["administration"], 100);
    assert_eq!(s["paused"], false);
    assert!(
        s["trace"][1]["alerts"]
            .as_array()
            .unwrap()
            .iter()
            .any(|a| a["request_runtime_pause"] == false)
    );
}
#[test]
fn live_ai_preflights_real_seasonal_routes_and_does_not_spend_on_unchanged_targets() {
    use civ_gameplay_proto::topology::{GovernanceTopology, Season, SettlementId};
    use std::collections::BTreeMap;
    let mut map = GovernanceTopology::standard_valley_6();
    for seed in [1, 2026120601, 9223372036854775811u64] {
        let s = run(&serde_json::from_value(
            json!({"scenario":"agriculture","player":1,"seed":seed,"turns":100}),
        )
        .unwrap())
        .unwrap();
        let mut held = BTreeMap::new();
        let mut administration = 0;
        let mut research = 0;
        let mut routes = 0;
        let mut saved = 0;
        for t in s["trace"].as_array().unwrap() {
            let q = t["q"].as_u64().unwrap();
            for a in t["ai"].as_array().unwrap() {
                let id = a["polity_id"].as_u64().unwrap();
                let slot = &a["issued_command"];
                if slot.is_null() {
                    if a["rationale"] == "TARGET_ALREADY_HELD" {
                        saved += 1;
                    }
                    continue;
                }
                let applied = t["results"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .find(|x| x["command_id"] == slot["command_id"])
                    .unwrap();
                assert_eq!(applied["status"], "ShadowApplied", "Q{q} P{id}: {applied}");
                let payload = &slot["payload"];
                if let Some(r) = payload.get("SetCorridorIntent") {
                    let distance = map
                        .distances_from(SettlementId(100 + id), Season::from_quarter(q))
                        .unwrap();
                    let (_, other) = distance
                        .iter()
                        .filter_map(|(&k, &v)| v.filter(|d| *d > 0).map(|d| (d, k.0)))
                        .min()
                        .unwrap();
                    assert_eq!(
                        r["to"], other,
                        "Q{q} P{id} must not simply pick first registry key"
                    );
                    routes += 1;
                }
                let key = payload.as_object().unwrap().keys().next().unwrap();
                if key == "ProposeInstitutionalDecree" {
                    administration += 1;
                }
                if key == "ProposeCouncilDecree" {
                    research += 1;
                }
                if key.starts_with("Set") {
                    let old = held.insert((id, key.clone()), payload.clone());
                    assert_ne!(
                        old.as_ref(),
                        Some(payload),
                        "Q{q} P{id} redundant expenditure"
                    );
                }
            }
        }
        assert!(
            routes > 0 && administration > 0 && research > 0 && saved > 0,
            "{seed} {routes} {administration} {research} {saved}"
        );
        assert!(
            s["polities"][2]["council"]["knowledge"]
                .as_array()
                .unwrap()
                .iter()
                .any(|n| n.as_u64().unwrap() >= 24)
        );
    }
}

fn civic_path(name: &str, turns: u64, extra: Vec<Value>) -> Value {
    let mut records = vec![issue(
        1,
        "reserve",
        if name == "autonomy" { 2000 } else { 4200 },
    )];
    let steps: &[(u64, &str, i64)] = if name == "autonomy" {
        &[
            (2, "link", 2),
            (3, "institution", 500),
            (7, "road", 1),
            (14, "ford", 1),
            (25, "office", 1),
            (27, "district", 2),
            (29, "assembly", 1),
            (33, "research", 3),
            (36, "civic_charter", 3),
            (40, "labor_knowledge", 1400),
        ]
    } else {
        &[
            (2, "granary", 1),
            (8, "irrigation", 1),
            (16, "labor_farm", 4800),
            (18, "crop_share", 6200),
            (22, "housing", 1),
            (28, "site_survey", 1),
            (36, "migration_policy", 1),
            (39, "settlement_policy", 1),
            (41, "road", 1),
            (49, "ford", 1),
            (59, "link", 2),
        ]
    };
    records.extend(steps.iter().map(|&(q, k, v)| issue(q, k, v)));
    records.extend(extra);
    let input =
        json!({"scenario":name,"player":1,"seed":2026120601,"turns":turns,"commands":records});
    run(&serde_json::from_value(input).unwrap()).unwrap()
}

#[test]
fn chapter_requires_four_real_consecutive_quarters_not_just_a_first_vote() {
    let agri = civic_path("agriculture", 61, vec![]);
    assert_eq!(agri["outcome"]["status"], "Completed");
    assert!(
        agri["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["status"] == "ShadowApplied"),
        "{}",
        agri["receipts"]
    );
    assert_eq!(agri["outcome"]["chapter"]["streak_q"], 3);
    assert!(agri["outcome"]["chapter"]["completed_q"].is_null());
    let result = civic_path(
        "agriculture",
        64,
        vec![issue(60, "unlink", 2), issue(61, "link", 2)],
    );
    assert_eq!(result["history"][59]["chapter"]["streak_q"], 0);
    assert_eq!(result["outcome"]["chapter"]["completed_q"], 64);
    let past = civic_path("agriculture", 76, vec![issue(67, "crop_share", 1100)]);
    assert_eq!(past["outcome"]["chapter"]["completed_q"], 62);
    assert_eq!(past["outcome"]["chapter"]["streak_q"], 0);
    assert_eq!(past["science_hash"], play(76, vec![])["science_hash"]);
}

#[test]
fn autonomy_chart_is_not_agriculture_and_the_new_chapter_needs_a_live_policy() {
    let a = civic_path("autonomy", 70, vec![]);
    assert_eq!(a["outcome"]["status"], "Completed");
    assert!(
        a["receipts"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["status"] == "ShadowApplied"),
        "{}",
        a["receipts"]
    );
    assert!(a["outcome"]["chapter"]["completed_q"].is_u64());
    assert_eq!(town(&a)["assessment"]["cultivation_ready"], false);
    let b = civic_path("autonomy", 70, vec![issue(45, "contribution", 2100)]);
    assert_eq!(b["outcome"]["status"], "Completed");
    assert!(b["outcome"]["chapter"]["completed_q"].is_null());
    assert_eq!(b["science_hash"], a["science_hash"]);
    let c = civic_path("autonomy", 70, vec![issue(46, "reserve", 4100)]);
    assert!(c["outcome"]["chapter"]["completed_q"].is_null());
}
