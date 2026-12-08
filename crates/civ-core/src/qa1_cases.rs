//! Native projections of the frozen QA1 cases. Mutations below stay inside tests.
use super::*;
use crate::simulation::snapshot;
use civ_protocol::{authority::Registry, model::Snapshot};
use std::collections::BTreeSet;

fn initial() -> (CoreState, Config) {
    let initial = Registry::embedded().unwrap().genesis(2026120601).unwrap();
    (initial.state, initial.config)
}

fn run(state: &mut CoreState, config: &Config, weather: Option<f64>) -> StepOutput {
    let result = step(state, config, weather, false, false).unwrap();
    *state = result.state.clone();
    result
}

fn food(ratio: f64) -> Food {
    Food {
        retained: 0,
        required: 0,
        consumed: 0,
        spoiled: 0,
        kcal_ratio: ratio,
        per_day: 0.0,
    }
}

#[test]
fn qa1_01_build_labor_budget() {
    let (mut state, config) = initial();
    for s in &mut state.settlements {
        s.grain_stock_g = s.granary_cap_g;
    }
    let output = run(&mut state, &config, Some(1.0));
    for (s, ui) in output.state.settlements.iter().zip(output.ui) {
        assert!(ui.last_build_split[0] > 0.0);
        let available = s.age_quarters[config.work_slot_lo..config.work_slot_hi]
            .iter()
            .sum::<i64>();
        assert!(ui.last_build_split.iter().sum::<f64>() <= available as f64 * 0.30);
    }
}

#[test]
fn qa1_02_starvation_conserves_population() {
    let (mut state, config) = initial();
    let s = &mut state.settlements[0];
    s.arable_ha = 1000.0;
    s.age_quarters.fill(0);
    s.age_quarters[100] = 1000;
    let (births, deaths) = demography(
        s,
        1000,
        &food(0.0),
        &config,
        &mut RandomStream::from_entropy(42),
    )
    .unwrap();
    assert_eq!(births, 0);
    assert!(deaths > 850);
    assert_eq!(s.population(), 1000 - deaths);
}

#[test]
fn qa1_03_empty_cohorts_and_grain_stay_zero() {
    let (mut state, config) = initial();
    for s in &mut state.settlements {
        s.age_quarters.fill(0);
        s.grain_stock_g = 0;
    }
    for _ in 0..4 {
        let row = run(&mut state, &config, Some(1.0)).row;
        assert_eq!(
            (
                row.total_pop,
                row.total_grain_kg,
                row.pop_err,
                row.grain_err_g
            ),
            (0, 0.0, 0, 0)
        );
    }
}

#[test]
fn qa1_04_no_tools_without_raw_materials() {
    let (mut state, config) = initial();
    for s in &mut state.settlements {
        s.tools_units = 0.0;
        s.timber_m3 = 0.0;
        s.stone_kg = 0.0;
        s.stone_deposit_kg = 0.0;
        s.forest_m3 = 0.0;
    }
    run(&mut state, &config, Some(1.0));
    assert!(state.settlements.iter().all(|s| s.tools_units == 0.0));
}

#[test]
fn qa1_05_crop_cycle_requires_sowing() {
    let (mut state, config) = initial();
    for s in &mut state.settlements {
        s.grain_stock_g = 0;
    }
    for season in 0..3 {
        let labor = if season < 2 {
            [0.0, 0.40, 0.20, 0.20, 0.10, 0.10]
        } else {
            [0.80, 0.05, 0.05, 0.05, 0.03, 0.02]
        };
        for s in &mut state.settlements {
            s.labor_alloc = Labor::from_values(labor);
        }
        let row = run(&mut state, &config, Some(1.0)).row;
        if season == 2 {
            assert_eq!(row.total_grain_kg, 0.0);
        }
    }
}

#[test]
fn qa1_06_full_granary_does_not_consume_building_materials() {
    let (mut state, config) = initial();
    let s = &mut state.settlements[0];
    s.granary_cap_g = config.granary_max_cap_g;
    s.grain_stock_g = config.granary_max_cap_g;
    s.forest_m3 = 0.0;
    s.stone_deposit_kg = 0.0;
    s.timber_m3 = 100.0;
    s.stone_kg = 5000.0;
    s.labor_alloc = Labor::from_values([0.40, 0.10, 0.0, 0.40, 0.05, 0.05]);
    run(&mut state, &config, Some(1.0));
    let s = &state.settlements[0];
    assert_eq!((s.timber_m3, s.stone_kg), (100.0, 5000.0));
}

#[test]
fn qa1_07_model_change_is_visible_in_hashes() {
    let (state, mut config) = initial();
    config.grain_yield_base_kg_ha_yr = 560.0;
    let a = Snapshot::compute_hashes(&state, &config).unwrap();
    config.grain_yield_base_kg_ha_yr = 900.0;
    let b = Snapshot::compute_hashes(&state, &config).unwrap();
    assert_eq!(a.state, b.state);
    assert_ne!(a.model, b.model);
    assert_ne!(a.snapshot, b.snapshot);
}

#[test]
fn qa1_08_snapshot_roundtrip_preserves_config_and_view_telemetry() {
    let (mut state, mut config) = initial();
    config.grain_yield_base_kg_ha_yr = 740.0;
    for _ in 0..9 {
        run(&mut state, &config, None);
    }
    let outcome = run(&mut state, &config, None);
    let snapshot = snapshot(&outcome.state, &config, &outcome.ui).unwrap();
    let bytes = snapshot.canonical_json().unwrap();
    let decoded = Snapshot::parse(bytes.as_bytes()).unwrap();
    assert_eq!(decoded.config.grain_yield_base_kg_ha_yr, 740.0);
    assert_eq!(decoded.canonical_json().unwrap(), bytes);
}

#[test]
fn qa1_09_institutional_coexistence() {
    let (mut state, config) = initial();
    for _ in 0..600 {
        run(&mut state, &config, None);
    }
    assert!(
        state
            .settlements
            .iter()
            .map(|s| s.inst.archetype())
            .collect::<BTreeSet<_>>()
            .len()
            >= 2
    );
}

#[test]
fn qa1_10_open_age_slot_399() {
    let (mut state, mut config) = initial();
    config.fert_nat_yr = 0.0;
    config.open_399_mu_yr = 0.0;
    let s = &mut state.settlements[0];
    s.age_quarters.fill(0);
    s.age_quarters[399] = 1;
    let (births, deaths) = demography(
        s,
        1,
        &food(1.0),
        &config,
        &mut RandomStream::from_entropy(1),
    )
    .unwrap();
    assert_eq!(
        (births, deaths, s.population(), s.age_quarters[399]),
        (0, 0, 1, 1)
    );
}

#[test]
fn qa1_11_two_tier_granary_keeps_an_integer_ledger() {
    let (mut state, mut config) = initial();
    config.factor_granary_reserve = false;
    let s = &mut state.settlements[0];
    s.grain_stock_g = 40_000_000;
    s.granary_cap_g = 35_000_000;
    let produce = Production {
        climate: 1.0,
        biomass: 0,
        grain: 0,
        fresh: 0,
        labor: s.labor_alloc,
        rng: None,
    };
    let outcome = nutrition(s, &produce, 0, 0, 0, &config).unwrap();
    assert_eq!(outcome.retained + outcome.spoiled, 40_000_000);
    assert!((outcome.retained as f64 / 1000.0 - 38_552.30).abs() <= 0.5);
}

#[test]
fn qa1_12_rng_no_xor_alias_and_uint64_bound() {
    assert_ne!(
        rng::derive_seed(123456789, 2, 0, 0),
        rng::derive_seed(123456789, 2, 1, 1 << 24)
    );
    assert!(serde_json::from_str::<u64>("99999999999999999999").is_err());
}

#[test]
fn qa1_13_integer_clearing_aggregated_orders_and_permutation() {
    let order = |id| Order {
        index: (id - 101) as usize,
        id,
        amount: 1000,
    };
    let buys = [101, 102, 103].map(order);
    let reverse = [103, 102, 101].map(order);
    let mut left = [0; 3];
    let mut right = [0; 3];
    apportion(&buys, 3000, 1000, 999, 5, &mut left).unwrap();
    apportion(&reverse, 3000, 1000, 999, 5, &mut right).unwrap();
    assert_eq!(left, right);
    left.sort();
    assert_eq!(left, [333, 333, 334]);
    let mut sold = [0];
    apportion(
        &[Order {
            index: 0,
            id: 201,
            amount: 1000,
        }],
        1000,
        1000,
        999,
        5,
        &mut sold,
    )
    .unwrap();
    assert_eq!(sold, [1000]);
}

#[test]
fn qa1_14_permutation_invariance_for_reference_scenario_hashes() {
    let (mut a, cfg) = initial();
    let mut b = a.clone();
    b.settlements.reverse();
    for _ in 0..160 {
        run(&mut a, &cfg, None);
        run(&mut b, &cfg, None);
    }
    assert_eq!(
        Snapshot::compute_hashes(&a, &cfg).unwrap(),
        Snapshot::compute_hashes(&b, &cfg).unwrap()
    );
}

#[test]
fn qa1_15_extreme_drought_conservation() {
    let (mut state, cfg) = initial();
    for quarter in 0..120 {
        let row = run(
            &mut state,
            &cfg,
            (40..48).contains(&quarter).then_some(0.25),
        )
        .row;
        assert_eq!((row.pop_err, row.grain_err_g), (0, 0));
    }
}

#[test]
fn qa1_16_factorial_factors_independent_inside_core() {
    let mut final_grain = Vec::new();
    for (reserve, coordination) in [(false, false), (false, true), (true, false), (true, true)] {
        let (mut state, mut cfg) = initial();
        cfg.factor_granary_reserve = reserve;
        cfg.factor_org_coord_bonus = coordination;
        for _ in 0..80 {
            run(&mut state, &cfg, None);
        }
        final_grain.push(
            state
                .settlements
                .iter()
                .map(|s| s.grain_stock_g)
                .sum::<i64>(),
        );
    }
    assert_ne!(final_grain[0], final_grain[1]);
    assert_ne!(final_grain[0], final_grain[2]);
}
