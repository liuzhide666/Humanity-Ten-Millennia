use civ_protocol::{authority::Registry, model::Snapshot};
use serde_json::{Value, json};

fn trusted() -> Snapshot {
    Registry::embedded().unwrap().genesis(2026120601).unwrap()
}

fn envelope() -> Value {
    serde_json::to_value(trusted()).unwrap()
}

fn rejects(value: Value) {
    assert!(Snapshot::parse(&serde_json::to_vec(&value).unwrap()).is_err());
}

#[test]
fn qa1_17_missing_or_empty_core_and_oversize_seed_are_invalid() {
    let mut value = envelope();
    value["config"] = json!({});
    rejects(value);

    let mut value = envelope();
    value["config"]["world_seed"] = serde_json::from_str("99999999999999999999").unwrap();
    rejects(value);

    let mut empty = trusted();
    empty.state.settlements.clear();
    empty.ui_telemetry.clear();
    empty.hashes = Snapshot::compute_hashes(&empty.state, &empty.config).unwrap();
    rejects(serde_json::to_value(empty).unwrap());
}

#[test]
fn qa1_20_real_native_snapshot_envelope() {
    let initial = trusted();
    let raw = initial.canonical_json().unwrap();
    assert_eq!(
        Snapshot::parse(raw.as_bytes()).unwrap().hashes,
        initial.hashes
    );
    let max = Registry::embedded().unwrap().genesis(u64::MAX).unwrap();
    assert_eq!(
        Snapshot::parse(max.canonical_json().unwrap().as_bytes())
            .unwrap()
            .config
            .world_seed,
        u64::MAX
    );
}

#[test]
fn qa1_21_missing_core_stock() {
    let mut value = envelope();
    value["state"]["settlements"][0]
        .as_object_mut()
        .unwrap()
        .remove("arable_ha");
    rejects(value);
}

#[test]
fn qa1_22_invalid_resource_encoding() {
    let mut value = envelope();
    value["state"]["settlements"][0]["stone_kg"] = json!("not-a-float");
    rejects(value);
}

#[test]
fn qa1_23_missing_config_field() {
    let mut value = envelope();
    value["config"]
        .as_object_mut()
        .unwrap()
        .remove("clim_sigma_q");
    rejects(value);
}

#[test]
fn qa1_24_negative_telemetry_is_rejected_even_with_matching_core_hash() {
    let mut value = envelope();
    value["ui_telemetry"]["101"]["last_deaths"] = json!(-1);
    rejects(value);
}

#[test]
fn qa1_25_uint64_seed_overflow() {
    let mut value = envelope();
    value["config"]["world_seed"] = serde_json::from_str("18446744073709551616").unwrap();
    rejects(value);
}

#[test]
fn qa1_26_tampered_core_hash() {
    let mut value = envelope();
    let grains = &mut value["state"]["settlements"][0]["grain_stock_g"];
    *grains = json!(grains.as_i64().unwrap() + 1);
    rejects(value);
}
