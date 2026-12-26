//! Court control must surrender authority without charging a quarter of simulation.
use civ_gameplay_proto::runtime::{Input, run};
use serde_json::{Value, json};

fn call(turns: u64, rows: Vec<Value>) -> Value {
    let input: Input = serde_json::from_value(json!({
        "scenario": "agriculture", "player": 1, "seed": 2026120601, "turns": turns, "commands": rows
    }))
    .unwrap();
    run(&input).unwrap()
}
fn order(id: u64, submitted_q: u64, q: u64, action: &str, value: i64) -> Value {
    json!({"command_id": id, "submitted_q": submitted_q, "q": q, "action": action, "value": value})
}
fn grant(id: u64, threshold: u64) -> Value {
    let mut row = order(id, 0, 1, "delegate_office", 2);
    row["threshold_bps"] = json!(threshold);
    row
}
fn receipt(out: &Value, id: u64) -> &Value {
    out["receipts"]
        .as_array()
        .unwrap()
        .iter()
        .find(|r| r["id"] == id)
        .unwrap()
}
#[test]
fn paused_council_takeover_preserves_quarter_science_and_paid_actions() {
    let first = call(12, vec![grant(1, 7200)]);
    assert_eq!(first["paused"], true, "fixture trips a real mandate");
    assert_eq!(first["quarter"], 2);
    let take = order(2, 2, 2, "takeover_now", 1);
    let second = call(2, vec![grant(1, 7200), take.clone()]);
    assert_eq!(
        second["paused"], false,
        "manual control acknowledged before another quarter"
    );
    assert_eq!(second["quarter"], 2);
    for k in ["science_hash", "history", "trace", "outcome"] {
        assert_eq!(second[k], first[k], "takeover changed {k}");
    }
    assert_eq!(
        second["polities"][0]["effort"],
        first["polities"][0]["effort"]
    );
    assert_eq!(second["polities"][0]["mandates"], json!([]));
    assert_eq!(second["polities"][0]["automation"], "Manual");
    assert_eq!(receipt(&second, 2)["status"], "TakeoverApplied");
    let command = order(3, 2, 3, "reserve", 4200);
    let third = call(3, vec![grant(1, 7200), take, command]);
    assert_eq!(third["quarter"], 3);
    assert_eq!(receipt(&third, 3)["status"], "ShadowApplied");
    assert_eq!(third["science_hash"], call(3, vec![])["science_hash"]);
}
#[test]
fn active_takeover_is_deterministic_when_schedules_and_controls_arrive_reversed() {
    let first = call(1, vec![grant(1, 2500)]);
    assert_eq!(first["paused"], false);
    assert_eq!(
        first["polities"][0]["mandates"].as_array().unwrap().len(),
        1
    );
    let end = order(3, 1, 1, "takeover_now", 1);
    let pending = order(2, 1, 2, "reserve", 3300);
    for rows in [
        vec![grant(1, 2500), pending.clone(), end.clone()],
        vec![end.clone(), pending.clone(), grant(1, 2500)],
    ] {
        let result = call(1, rows);
        assert_eq!(receipt(&result, 3)["status"], "TakeoverApplied");
        assert_eq!(receipt(&result, 2)["status"], "Queued");
        assert_eq!(result["quarter"], 1);
        assert_eq!(result["polities"][0]["mandates"], json!([]));
        assert_eq!(result["science_hash"], first["science_hash"]);
    }
}
#[test]
fn invalid_same_tick_controls_and_future_takeover_do_not_revoke_permissions() {
    let out = call(
        1,
        vec![
            grant(1, 2500),
            order(2, 1, 1, "takeover_now", 0),
            order(3, 1, 2, "takeover_now", 1),
            order(4, 1, 1, "takeover_now", 1),
            order(4, 1, 1, "takeover_now", -1),
            order(5, 1, 1, "reserve", 4500),
        ],
    );
    assert_eq!(receipt(&out, 2)["reason"], "ValueOutOfBounds");
    assert_eq!(receipt(&out, 3)["reason"], "WrongQuarter");
    assert_eq!(receipt(&out, 4)["reason"], "DuplicateIdPayloadMismatch");
    assert_eq!(receipt(&out, 5)["reason"], "WrongQuarter");
    assert_eq!(out["polities"][0]["mandates"].as_array().unwrap().len(), 1);
}

#[test]
fn manual_reserve_setting_does_not_revoke_other_domains() {
    let set = order(2, 1, 2, "reserve_mandate", 1);
    let remove = order(3, 2, 3, "reserve_mandate", 0);
    let result = call(3, vec![grant(1, 2500), set, remove]);
    assert_eq!(receipt(&result, 2)["status"], "ShadowApplied");
    assert_eq!(receipt(&result, 3)["status"], "ShadowApplied");
    assert_eq!(result["polities"][0]["automation"], "Manual");
    assert_eq!(
        result["polities"][0]["mandates"].as_array().unwrap().len(),
        1
    );
    assert_eq!(result["science_hash"], call(3, vec![])["science_hash"]);
}
