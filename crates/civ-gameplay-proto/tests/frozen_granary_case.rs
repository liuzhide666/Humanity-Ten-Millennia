//! The prepared exercise is a live frozen-world replay, not a hand-authored grain fixture.
use civ_gameplay_proto::runtime::{Input, run};
use serde_json::{Value, json};

fn trial(scenario: &str, turns: u64, commands: Vec<Value>) -> Input {
    serde_json::from_value(
        json!({"scenario":scenario,"turns":turns,"commands":commands,
         "player":6,"seed":2026120601}),
    )
    .unwrap()
}
fn response(value: u64) -> Value {
    json!({"command_id":1,"submitted_q":306,"q":307,"action":"respond","situation_id":21,"value":value})
}
#[test]
fn prepared_granary_entrance_keeps_actual_frozen_accounting() {
    let entrance = run(&trial("granary_crisis", 306, vec![])).unwrap();
    let normal = run(&trial("agriculture", 306, vec![])).unwrap();
    assert_eq!(entrance["quarter"], 306);
    assert_eq!(
        entrance["science_hash"],
        "30ec01c11e089d90104690f05a910157e657b7ca2efc1148e6c0adbb7677e626"
    );
    assert_eq!(entrance["science_hash"], normal["science_hash"]);
    assert_eq!(
        entrance["history"][305]["ledger"],
        normal["history"][305]["ledger"]
    );
    assert_eq!(entrance["history"][305]["ledger"]["closing_g"], 6703460);
    assert_eq!(
        entrance["history"][305]["ledger"]["consumption_g"],
        27562424
    );
    assert_eq!(
        entrance["history"][305]["ledger"]["theoretical_next_demand_g"],
        31580552
    );
    assert_eq!(entrance["outcome"]["case"]["onset_q"], 306);
    assert_eq!(entrance["outcome"]["case"]["peak_bps"], 2000);
    assert_eq!(entrance["outcome"]["case"]["first_resolved_q"], Value::Null);
    assert_eq!(entrance["outcome"]["end_q"], 350);
}
#[test]
fn same_live_drought_replays_two_consequential_plans_without_faking_grain() {
    let slow_input = trial("granary_crisis", 350, vec![response(2)]);
    let fast_input = trial("granary_crisis", 350, vec![response(3)]);
    let slow = run(&slow_input).unwrap();
    let fast = run(&fast_input).unwrap();
    assert_eq!(slow, run(&slow_input).unwrap());
    assert_eq!(fast, run(&fast_input).unwrap());
    assert_eq!(slow["receipts"][0]["status"], "ShadowApplied");
    assert_eq!(fast["receipts"][0]["status"], "ShadowApplied");
    assert_eq!(slow["outcome"]["case"]["first_resolved_q"], 320);
    assert_eq!(slow["outcome"]["case"]["reason"], "DEESCALATED_RECOVERED");
    assert!(slow["outcome"]["case"]["climax_q"].is_null());
    assert_eq!(fast["outcome"]["case"]["first_resolved_q"], 314);
    assert_eq!(fast["outcome"]["case"]["reason"], "CLIMAX_CONCLUDED");
    assert_eq!(fast["outcome"]["case"]["climax_q"], 313);
    assert_eq!(slow["outcome"]["case"]["first_response_q"], 307);
    assert_eq!(fast["outcome"]["case"]["first_response_q"], 307);
    assert_ne!(slow["hash"], fast["hash"]);
    assert_eq!(slow["science_hash"], fast["science_hash"]);
    assert_eq!(
        slow["science_hash"],
        "dab8ab18884ce01f93f0272bb85710338e63c87f3511c1d3289398558f1ab2da"
    );
    assert_eq!(slow["history"].as_array().unwrap().len(), 350);
    for (a, b) in slow["history"]
        .as_array()
        .unwrap()
        .iter()
        .zip(fast["history"].as_array().unwrap())
    {
        assert_eq!(
            a["ledger"], b["ledger"],
            "compare the actual accounts, not just the last hash"
        );
    }
}
#[test]
fn prepared_case_refuses_modified_origins_or_prelude_commands() {
    let mut p = trial("granary_crisis", 306, vec![]);
    p.seed = 22;
    assert!(run(&p).is_err());
    p.seed = 2026120601;
    p.player = 2;
    assert!(run(&p).is_err());
    p.player = 6;
    p.turns = 305;
    assert!(run(&p).is_err());
    p.turns = 351;
    assert!(run(&p).is_err());
    p.turns = 306;
    p.commands = serde_json::from_value(
        json!([{"command_id":1,"submitted_q":0,"q":1,"action":"reserve","value":3900}]),
    )
    .unwrap();
    assert!(run(&p).is_err());
}
