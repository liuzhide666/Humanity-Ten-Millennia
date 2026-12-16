use civ_core::runtime::{CancelToken, World};
use civ_gameplay_proto::ai_planner::{FrozenSettlementSnapshot, FrozenWorldView};
use civ_gameplay_proto::automation::{AutomationManager, AutomationRule};
use civ_gameplay_proto::decision::{ActorId, AutomationTier, DecisionTarget};
use civ_gameplay_proto::ledger::{LedgerPoint, lttb_with_mandatory_pins};
use civ_gameplay_proto::observe_frozen_world;
use civ_gameplay_proto::polity::{PolityId, PolityRegistry};
use civ_gameplay_proto::situation::{
    MtthModel, SituationEngine, SituationKind, SituationPhase, mtth_trigger_probability,
};
use civ_gameplay_proto::topology::{GovernanceTopology, Season, SettlementId};
use std::collections::BTreeMap;

const FROZEN_BASELINE_2000Q: &str =
    "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb";

#[test]
fn b4_mtth_dual_formulas_and_missing_spread_blocks_trade_situation() {
    // M1-S06: Median (1 - 2^(-dt/M)) at dt=M is exactly 0.5; Mean (1 - exp(-dt/M)) is 1 - 1/e (~0.6321)
    let p_med = mtth_trigger_probability(4.0, 4.0, MtthModel::MedianHalfLife);
    let p_mean = mtth_trigger_probability(4.0, 4.0, MtthModel::MeanExponential);
    assert!((p_med - 0.5).abs() < 1e-12);
    assert!((p_mean - (1.0 - (-1.0_f64).exp())).abs() < 1e-12);
    assert!(p_mean > p_med);

    let topo = GovernanceTopology::standard_valley_6();
    let reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    let p1 = reg.get(PolityId(1)).unwrap();
    let mut engine = SituationEngine::for_polities(&[p1]);

    // Missing market_spread_bps -> TradeCorridorContestation must NOT trigger
    let mut settlements = BTreeMap::new();
    for &sid in &p1.members {
        settlements.insert(
            sid,
            FrozenSettlementSnapshot {
                settlement_id: sid,
                population: 500,
                grain_stock_g: 50_000,
                granary_cap_g: 500_000,
                last_production_g: Some(20_000),
                last_market_net_g: Some(0),
                last_consumption_g: Some(100_000),
                last_net_migration: Some(-10),
                market_spread_bps: None,
                institutions_bps: [3000, 5000, 4000, 5000, 5000],
                granary_spoilage_bps: 200,
                overflow_spoilage_bps: 1500,
            },
        );
    }

    for q in 1..=4 {
        let view = FrozenWorldView {
            world_id: 1,
            world_seed: 2026120601,
            quarter: q,
            science_snapshot_hash: "SYNTHETIC_FIXTURE".into(),
            settlements: settlements.clone(),
        };
        engine.step_quarter(&view, p1);
    }
    let trade = &engine.situations[&(PolityId(1), SituationKind::TradeCorridorContestation)];
    assert_eq!(trade.phase, SituationPhase::Dormant);
    assert_eq!(
        trade.last_status_note,
        "MISSING_APPROVED_MARKET_SPREAD_PROXY"
    );

    // Drought crisis should have escalated after consecutive deficit quarters
    let drought = &engine.situations[&(PolityId(1), SituationKind::ProlongedDroughtGranaryCrisis)];
    assert_eq!(drought.phase, SituationPhase::Escalating);

    // Recovery de-escalates back to Resolved when surplus returns
    for s in settlements.values_mut() {
        s.grain_stock_g = 900_000;
        s.last_production_g = Some(150_000);
    }
    for q in 5..=12 {
        let view = FrozenWorldView {
            world_id: 1,
            world_seed: 2026120601,
            quarter: q,
            science_snapshot_hash: "SYNTHETIC_FIXTURE".into(),
            settlements: settlements.clone(),
        };
        engine.step_quarter(&view, p1);
    }
    let drought_after =
        &engine.situations[&(PolityId(1), SituationKind::ProlongedDroughtGranaryCrisis)];
    assert!(matches!(
        drought_after.phase,
        SituationPhase::Resolved | SituationPhase::Dormant
    ));
}

#[test]
fn b5_lttb_preserves_narrow_famine_trough_peak_endpoints_and_crises() {
    // M1-S08: 200 quarters with a single narrow famine trough at q=97 and peak at q=143
    let mut series = Vec::new();
    for q in 0..200u64 {
        let value = if q == 97 {
            10 // narrow famine trough
        } else if q == 143 {
            9999 // narrow peak
        } else {
            5000 + ((q % 7) as i64) * 5
        };
        series.push(LedgerPoint {
            quarter: q,
            value,
            is_crisis_event: q == 97 || q == 120,
            is_policy_event: q == 50,
        });
    }

    let down = lttb_with_mandatory_pins(&series, 20);
    assert_eq!(down.first().unwrap().quarter, 0);
    assert_eq!(down.last().unwrap().quarter, 199);
    assert!(down.iter().any(|p| p.quarter == 97 && p.value == 10));
    assert!(down.iter().any(|p| p.quarter == 143 && p.value == 9999));
    assert!(down.iter().any(|p| p.quarter == 120 && p.is_crisis_event));
    assert!(down.iter().any(|p| p.quarter == 50 && p.is_policy_event));
}

#[test]
fn b5_automation_guardrail_halts_and_requests_pause() {
    let topo = GovernanceTopology::standard_valley_6();
    let reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    let p1 = reg.get(PolityId(1)).unwrap();

    let mut mgr = AutomationManager::default();
    mgr.set_rule(AutomationRule {
        polity_id: PolityId(1),
        scope: DecisionTarget::Polity(PolityId(1)),
        tier: AutomationTier::Delegated,
        min_coverage_guardrail_bps: 20_000,
        auto_pause_on_guardrail: true,
    });

    let mut settlements = BTreeMap::new();
    settlements.insert(
        SettlementId(101),
        FrozenSettlementSnapshot {
            settlement_id: SettlementId(101),
            population: 500,
            grain_stock_g: 100_000, // 1.0q coverage < 2.0q guardrail!
            granary_cap_g: 500_000,
            last_production_g: Some(80_000),
            last_market_net_g: Some(0),
            last_consumption_g: Some(100_000),
            last_net_migration: Some(0),
            market_spread_bps: None,
            institutions_bps: [5000; 5],
            granary_spoilage_bps: 200,
            overflow_spoilage_bps: 1500,
        },
    );
    let view = FrozenWorldView {
        world_id: 1,
        world_seed: 1,
        quarter: 10,
        science_snapshot_hash: "SYNTHETIC_FIXTURE".into(),
        settlements,
    };
    let mut cmd_id = 0;
    let (cmds, alerts) = mgr.evaluate_quarter(&view, p1, ActorId(11), &mut cmd_id);
    assert!(
        cmds.is_empty(),
        "Guardrail breach must halt delegated command"
    );
    assert_eq!(alerts.len(), 1);
    assert!(alerts[0].request_runtime_pause);
}

#[test]
fn m1_g01_mounted_prototype_zero_drift_against_frozen_2000q_science_baseline() {
    // Run a REAL frozen civ-core World for 2000 quarters while observing and stepping
    // the full prototype stack every 100 quarters, proving byte-identical H_snapshot!
    let mut world = World::create(1, 2026120601).unwrap();
    let cancel = CancelToken::default();
    let mut topo = GovernanceTopology::standard_valley_6();
    let mut reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    let mut sit_engine = SituationEngine::for_polities(&[
        reg.get(PolityId(1)).unwrap(),
        reg.get(PolityId(2)).unwrap(),
    ]);

    for _ in 0..20 {
        world.advance(100, &cancel).unwrap();
        let snap = world.snapshot().unwrap();
        let view = observe_frozen_world(&world, 2026120601, snap.hashes.snapshot.clone());
        let season = Season::from_quarter(view.quarter);
        reg.step_all_control(&mut topo, season, 2500).unwrap();
        let p1 = reg.get(PolityId(1)).unwrap().clone();
        sit_engine.step_quarter(&view, &p1);
    }

    let final_snap = world.snapshot().unwrap();
    assert_eq!(
        final_snap.hashes.snapshot, FROZEN_BASELINE_2000Q,
        "Mounted prototype MUST NEVER drift frozen 2000-quarter scientific hash!"
    );
}
