use civ_core::{
    runtime::{CancelToken, World},
    worker::JournalPage,
};

fn page() -> JournalPage {
    let mut world = World::create(1, 2026120601).unwrap();
    world.advance(1, &CancelToken::default()).unwrap();
    JournalPage {
        next_quarter: 1,
        next_event: 0,
        quarters: world.history().to_vec(),
        events: vec![],
    }
}

#[test]
fn exact_account_strings_survive_godot_json_boundaries() {
    for count in [0, (1i64 << 53) - 1, 1i64 << 53, (1i64 << 53) + 1, i64::MAX] {
        let mut page = page();
        let quarter = &mut page.quarters[0];
        quarter.ledgers.grain_after_g = count;
        quarter.ledgers.pop_after = count;
        quarter.row.total_pop = count;
        quarter.settlement_telemetry[0].1.last_births = count;
        quarter.ledgers.market_supply_g = i128::MAX;
        let wire = serde_json::to_value(&page).unwrap();
        let q = &wire["quarters"][0];
        assert_eq!(q["ledgers"]["grain_after_g"], count.to_string());
        assert_eq!(q["ledgers"]["pop_after"], count.to_string());
        assert_eq!(q["row"]["total_pop"], count.to_string());
        assert_eq!(q["row"]["total_grain_g"], count.to_string());
        assert_eq!(
            q["settlement_telemetry"][0][1]["last_births"],
            count.to_string()
        );
        assert_eq!(q["ledgers"]["market_supply_g"], i128::MAX.to_string());
        assert_eq!(wire["protocol"], "QUARTER-TELEMETRY-V2");
        assert_eq!(wire["integer_encoding"], "HTM-DECIMAL-I64-I128-V1");
    }
}

#[test]
fn authoritative_negative_amounts_cannot_enter_the_journal() {
    let mut page = page();
    page.quarters[0].ledgers.grain_after_g = -1;
    assert!(serde_json::to_value(&page).is_err());
    let mut page = self::page();
    page.quarters[0].ledgers.market_demand_g = -1;
    assert!(serde_json::to_value(&page).is_err());
}
