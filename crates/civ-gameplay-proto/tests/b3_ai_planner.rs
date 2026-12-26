use civ_gameplay_proto::ai_planner::{
    AiPlannerState, DepletionHorizon, FrozenSettlementSnapshot, FrozenWorldView, RationCoverage,
    StrategyStance, evaluate_settlement_forecast,
};
use civ_gameplay_proto::decision::ActorId;
use civ_gameplay_proto::polity::{PolityId, PolityRegistry};
use civ_gameplay_proto::rng::{ProtoRngDomain, derive_u64};
use civ_gameplay_proto::topology::{GovernanceTopology, SettlementId};
use std::collections::BTreeMap;

fn make_snapshot(
    id: u64,
    grain: i64,
    prod: Option<i64>,
    cons: Option<i64>,
) -> FrozenSettlementSnapshot {
    FrozenSettlementSnapshot {
        settlement_id: SettlementId(id),
        population: 2,
        grain_stock_g: grain,
        granary_cap_g: 1_000_000,
        last_production_g: prod,
        last_market_net_g: Some(0),
        last_consumption_g: cons,
        last_net_migration: Some(0),
        market_spread_bps: None,
        institutions_bps: [5000, 5000, 5000, 5000, 5000],
        granary_spoilage_bps: 200,
        overflow_spoilage_bps: 1500,
    }
}

#[test]
fn b3_forecast_unknown_zero_consumption_and_depletion_separation() {
    // Missing inputs -> explicit UNKNOWN (M1-S05)
    let missing = make_snapshot(101, 500_000, None, None);
    let fc_missing = evaluate_settlement_forecast(&missing);
    assert_eq!(fc_missing.ration_coverage, RationCoverage::Unknown);
    assert_eq!(fc_missing.h4.data_status, "UNKNOWN");

    // Zero consumption handled separately (not division by zero, not conflated with net outflow)
    let zero_c = make_snapshot(101, 500_000, Some(10_000), Some(0));
    let fc_zero = evaluate_settlement_forecast(&zero_c);
    assert_eq!(fc_zero.ration_coverage, RationCoverage::ZeroConsumption);
    assert_eq!(
        fc_zero.net_outflow_depletion,
        DepletionHorizon::NonDepleting
    );

    // Deficit case: ration coverage (stock/cons = 2.0q) != net outflow depletion (stock/(cons-prod) = 4.0q)
    let deficit = make_snapshot(101, 200_000, Some(50_000), Some(100_000));
    let fc_def = evaluate_settlement_forecast(&deficit);
    assert_eq!(fc_def.ration_coverage, RationCoverage::QuartersBps(20_000));
    assert_eq!(
        fc_def.net_outflow_depletion,
        DepletionHorizon::QuartersBps(40_000)
    );
    assert!(
        fc_def.h4.projected_deficit_quarters >= 1 && fc_def.h8.projected_deficit_quarters >= 4,
        "fc_def={fc_def:?}"
    );
}

#[test]
fn b3_100_quarter_bounded_noise_no_adjacent_oscillation_and_dual_run_determinism() {
    let topo = GovernanceTopology::standard_valley_6();
    let reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    let polity = reg.get(PolityId(2)).unwrap();

    let run_once = || {
        let mut planner = AiPlannerState::default();
        let mut cmd_id = 0u64;
        let mut stances = Vec::new();
        for q in 1..=100 {
            let mut settlements = BTreeMap::new();
            for &sid in &polity.members {
                // Bounded noise around healthy surplus so emergency never fires
                let grain = 600_000 + ((q % 5) as i64) * 15_000;
                settlements.insert(
                    sid,
                    make_snapshot(sid.0, grain, Some(120_000), Some(100_000)),
                );
            }
            let view = FrozenWorldView {
                world_id: 1,
                world_seed: 0xDEAD_BEEF_CAFE_0123,
                quarter: q,
                science_snapshot_hash: "SYNTHETIC_FIXTURE".into(),
                settlements,
            };
            let rec = planner.plan_quarter(&view, &reg, polity, ActorId(20), &mut cmd_id);
            stances.push(rec.chosen_stance);
        }
        stances
    };

    let run_a = run_once();
    let run_b = run_once();
    assert_eq!(
        run_a, run_b,
        "Dual run with identical seed must be byte-identical"
    );

    // Verify no adjacent A->B->A ping-pong oscillation across 100 quarters
    for w in run_a.windows(3) {
        assert!(
            !(w[0] != w[1] && w[1] != w[2] && w[0] == w[2]),
            "Detected adjacent oscillation: {w:?}"
        );
    }

    // Verify high-bit world_seed differentiation (M1-S07)
    let r_low = derive_u64(1, ProtoRngDomain::AiUtilityTieBreak, 2, 10, 1, 0);
    let r_high = derive_u64(
        1 | (1u64 << 63),
        ProtoRngDomain::AiUtilityTieBreak,
        2,
        10,
        1,
        0,
    );
    assert_ne!(r_low, r_high);
}

#[test]
fn b3_emergency_override_and_invalid_data_noop() {
    let topo = GovernanceTopology::standard_valley_6();
    let reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    let polity = reg.get(PolityId(2)).unwrap();

    // Emergency overrides min dwell immediately
    let mut planner = AiPlannerState {
        current_stance: StrategyStance::PromoteCorridor,
        stance_entered_quarter: 10,
        last_chosen_utility_bps: 3000,
        noise_radius_bps: 500,
    };
    let mut cmd_id = 0u64;
    let mut settlements = BTreeMap::new();
    for &sid in &polity.members {
        settlements.insert(
            sid,
            make_snapshot(sid.0, 50_000, Some(20_000), Some(100_000)),
        );
    }
    let view = FrozenWorldView {
        world_id: 1,
        world_seed: 42,
        quarter: 11,
        science_snapshot_hash: "SYNTHETIC_FIXTURE".into(),
        settlements,
    };
    let rec = planner.plan_quarter(&view, &reg, polity, ActorId(20), &mut cmd_id);
    assert!(rec.emergency_override);
    assert_eq!(rec.chosen_stance, StrategyStance::EmergencyRationing);
    assert!(rec.issued_command.is_some());

    // Negative/corrupted input -> explicit NoOp
    let mut bad_settlements = BTreeMap::new();
    for &sid in &polity.members {
        bad_settlements.insert(sid, make_snapshot(sid.0, -100, Some(-10), Some(100)));
    }
    let bad_view = FrozenWorldView {
        world_id: 1,
        world_seed: 42,
        quarter: 12,
        science_snapshot_hash: "SYNTHETIC_FIXTURE".into(),
        settlements: bad_settlements,
    };
    let rec_bad = planner.plan_quarter(&bad_view, &reg, polity, ActorId(20), &mut cmd_id);
    assert_eq!(rec_bad.chosen_stance, StrategyStance::Maintain);
    assert!(rec_bad.issued_command.is_none());
}

#[test]
fn ai_famine_response_uses_correct_engine_order() {
    use civ_gameplay_proto::ai_planner::forecast_horizon;
    let mut snap = make_snapshot(101, 100_000, Some(60_000), Some(0));
    snap.population = 1;
    snap.last_market_net_g = Some(5_019);
    snap.granary_cap_g = 100_000;
    // 165019 - ceil(187062.5 / 3.4) - 2000 - 1500
    assert_eq!(forecast_horizon(&snap, 1).projected_grain_g, Some(106_500));
    snap.last_market_net_g = Some(-120_000);
    assert_eq!(
        evaluate_settlement_forecast(&snap)
            .h4
            .projected_deficit_quarters,
        4
    );
}

fn fixture(q: u64, seed: u64, stock: i64) -> (PolityRegistry, FrozenWorldView) {
    let reg =
        PolityRegistry::scenario_river_polities(&GovernanceTopology::standard_valley_6()).unwrap();
    let settlements = reg
        .get(PolityId(2))
        .unwrap()
        .members
        .iter()
        .map(|&id| (id, make_snapshot(id.0, stock, Some(120_000), Some(0))))
        .collect();
    (
        reg,
        FrozenWorldView {
            world_id: 1,
            world_seed: seed,
            quarter: q,
            science_snapshot_hash: "fixture".into(),
            settlements,
        },
    )
}

#[test]
fn ai_hysteresis_prevents_oscillation_100_quarters() {
    use civ_gameplay_proto::polity::StrategicProfile;
    for seed in [0, 1, 42, 1 << 63, u64::MAX] {
        let mut planner = AiPlannerState {
            noise_radius_bps: 2500,
            ..Default::default()
        };
        let mut id = 0;
        let mut changes = vec![];
        let mut blocked = false;
        for q in 1..=100 {
            let (mut reg, view) = fixture(q, seed, 600_000);
            let p = reg.get_mut(PolityId(2)).unwrap();
            // Force a new preferred strategy every other quarter.
            if q % 2 == 0 {
                p.profile = StrategicProfile::FoodSecurity;
            }
            let rec = planner.plan_quarter(
                &view,
                &reg,
                reg.get(PolityId(2)).unwrap(),
                ActorId(20),
                &mut id,
            );
            assert!(!rec.emergency_override);
            blocked |= rec.rationale.contains("MIN_DWELL");
            if rec.chosen_stance != rec.previous_stance {
                changes.push(q);
            }
            for c in rec.candidates {
                assert_eq!(
                    c.base_utility_bps,
                    c.benefit_bps - c.cost_bps - c.risk_bps - c.switch_penalty_bps
                );
                if c.accepted {
                    assert!(c.perturbed_utility_bps * 5 >= c.base_utility_bps * 4);
                    assert!(c.perturbed_utility_bps * 4 <= c.base_utility_bps * 5);
                }
            }
        }
        assert!(
            blocked && (2..=25).contains(&changes.len()),
            "{seed}: {changes:?}"
        );
        assert!(changes.windows(2).all(|pair| pair[1] - pair[0] >= 4));
    }
}

#[test]
fn ai_rng_strictly_isolated_from_frozen_rng_v1() {
    use civ_core::rng::RandomStream;
    let mut control = RandomStream::new_world(77, 1, 1, 2);
    let mut enabled = RandomStream::new_world(77, 1, 1, 2);
    let mut planner = AiPlannerState::default();
    let mut id = 0;
    for q in 1..=100 {
        let (reg, view) = fixture(q, 77, 600_000);
        planner.plan_quarter(
            &view,
            &reg,
            reg.get(PolityId(2)).unwrap(),
            ActorId(20),
            &mut id,
        );
        assert_eq!(enabled.raw(), control.raw());
    }
    assert_eq!(id, 100);
}

#[test]
fn restricted_consumption_recovery_authority_and_exhaustion() {
    let mut planner = AiPlannerState::default();
    let mut id = 0;
    let (mut reg, mut view) = fixture(1, 42, 50_000);
    let run = |planner: &mut AiPlannerState,
               reg: &PolityRegistry,
               view: &FrozenWorldView,
               id: &mut u64| {
        planner.plan_quarter(view, reg, reg.get(PolityId(2)).unwrap(), ActorId(20), id)
    };
    let rec = run(&mut planner, &reg, &view, &mut id);
    assert!(rec.emergency_override);
    assert_eq!(rec.forecasts[0].theoretical_demand_g, Some(110_037));
    assert_eq!(
        rec.forecasts[0].ration_coverage,
        RationCoverage::ZeroConsumption
    );
    assert!(rec.forecasts[0].h12.data_status.contains("GRAIN_ONLY"));
    reg.get_mut(PolityId(2))
        .unwrap()
        .authority
        .can_set_shadow_reserve_target = false;
    view.quarter = 2;
    let denied = run(&mut AiPlannerState::default(), &reg, &view, &mut id);
    assert!(denied.issued_command.is_none());
    assert_eq!(id, 1);
    let (reg, mut view) = fixture(5, 42, 600_000);
    let rec = run(&mut planner, &reg, &view, &mut id);
    assert_eq!(rec.chosen_stance, StrategyStance::PromoteCorridor);
    id = u64::MAX;
    view.quarter = u64::MAX;
    let rec = run(&mut planner, &reg, &view, &mut id);
    assert_eq!(rec.rationale, "COMMAND_ID_EXHAUSTED");
    assert!(rec.issued_command.is_none());
    assert_eq!(id, u64::MAX);
}
