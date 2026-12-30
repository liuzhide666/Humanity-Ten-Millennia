use civ_gameplay_proto::causal_world::{CausalCommand, StrategyWorldV2};
use civ_protocol::v2::StrategicGood::Timber;
fn world() -> StrategyWorldV2 {
    StrategyWorldV2::create(600001).unwrap()
}
fn begin(site: u64, k: u8) -> CausalCommand {
    CausalCommand::BeginWork {
        settlement_id: site,
        kind: k,
        peer: 0,
    }
}
#[test]
fn reservation_and_cancel_are_not_free_refills() {
    let mut w = world();
    let p = &w.polities[&1];
    let cost = (p.treasury, p.market.goods[&Timber].stock);
    let digest = w.state_digest();
    assert!(w.apply_command(begin(101, 99)).is_err());
    assert!(
        w.apply_command(begin(w.polities[&2].capital_node, 0))
            .is_err()
    );
    assert_eq!(digest, w.state_digest());
    w.apply_command(begin(101, 0)).unwrap();
    let p = &w.polities[&1];
    assert_eq!(
        (p.treasury, p.market.goods[&Timber].stock),
        (cost.0 - 32, cost.1 - 12)
    );
    let next = w.state_digest();
    assert!(w.apply_command(begin(101, 1)).is_err());
    assert_eq!(next, w.state_digest());
    w.apply_command(CausalCommand::AbandonWork).unwrap();
    assert!(w.apply_command(CausalCommand::AbandonWork).is_err());
    assert_eq!(w.polities[&1].treasury, cost.0 - 32);
}
#[test]
fn real_costs_progress_unlock_and_loss_of_control() {
    let mut w = world();
    assert!(w.apply_command(begin(101, 1)).is_err());
    w.apply_command(begin(101, 0)).unwrap();
    w.polities.get_mut(&1).unwrap().stage1.corvee_pool = 0;
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    assert_eq!(w.works.active[&1].done, 0);
    for _ in 0..2 {
        assert_eq!(w.step_quarter().unwrap(), (0, 0));
    }
    assert!(!w.works.active.contains_key(&1));
    assert!(w.apply_command(begin(101, 0)).is_err());
    w.apply_command(begin(101, 1)).unwrap();
    let cap = w.nodes[&101].granary_cap_g;
    w.nodes.get_mut(&101).unwrap().owner_polity = 2;
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    assert!(!w.works.active.contains_key(&1));
    assert_eq!(w.nodes[&101].granary_cap_g, cap);
}

#[test]
fn five_quarter_workshop_and_ledger_identity() {
    let mut w = world();
    w.apply_command(begin(101, 0)).unwrap();
    let cap = w.nodes[&101].granary_cap_g;
    for q in 1..=5 {
        if q == 3 {
            w.apply_command(begin(101, 1)).unwrap()
        }
        assert_eq!(w.step_quarter().unwrap(), (0, 0));
        assert_eq!(
            w.nodes[&101].granary_cap_g,
            cap + if q == 5 { 12_000_000 } else { 0 }
        );
        assert_eq!(w.food_book.len(), 64);
        for b in w.food_book.values() {
            assert_eq!(b.quarter, q);
            assert!(b.eaten <= b.demand);
            assert_eq!(b.opening, b.start);
            assert_eq!(b.closing, b.end);
            assert_eq!(b.phase_residual_g(), 0);
            assert_eq!(
                b.opening + b.aid_in - b.aid_out
                    + (b.freight_in - b.freight_out)
                    + b.edict
                    + b.production
                    - b.estate
                    - b.eaten
                    - b.spoiled,
                b.closing
            );
        }
    }
    assert!(w.apply_command(begin(101, 1)).is_err());
}
#[test]
fn trade_requires_actual_shipments_and_named_peer() {
    let mut w = world();
    let task = CausalCommand::BeginWork {
        settlement_id: 101,
        kind: 5,
        peer: 2,
    };
    assert!(w.apply_command(task.clone()).is_err());
    w.apply_command(CausalCommand::EstablishTradeRoute {
        peer_polity: 2,
        good: Timber,
    })
    .unwrap();
    w.apply_command(task).unwrap();
    w.polities.get_mut(&1).unwrap().treasury = 100000;
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&Timber)
        .unwrap()
        .stock = 0;
    w.step_quarter().unwrap();
    assert_eq!(w.works.active[&1].done, 0);
    for _ in 0..2 {
        w.polities
            .get_mut(&2)
            .unwrap()
            .market
            .goods
            .get_mut(&Timber)
            .unwrap()
            .stock = 200;
        w.step_quarter().unwrap();
    }
    assert!(w.works.finished.contains(&(1, 101, 5)));
}
#[test]
fn guard_projects_and_replay_multiple_seeds() {
    for seed in [600001, 2026120601, 91] {
        let mut w = StrategyWorldV2::create(seed).unwrap();
        assert!(w.apply_command(begin(101, 4)).is_err());
        assert!(w.apply_command(begin(101, 6)).is_err());
        let mut b = w.clone();
        for q in 0..100 {
            for state in [&mut w, &mut b] {
                if q == 0 {
                    state.apply_command(begin(101, 2)).unwrap();
                }
                if q == 3 {
                    state.apply_command(begin(101, 3)).unwrap();
                }
                assert_eq!(state.step_quarter().unwrap(), (0, 0));
            }
            assert_eq!(w.state_digest(), b.state_digest());
        }
        assert!(w.works.finished.contains(&(1, 101, 2)));
        assert!(w.works.finished.contains(&(1, 101, 3)));
    }
}
#[test]
fn no_writes_on_exhaustion() {
    let mut w = world();
    w.command_count = u64::MAX;
    let old = w.state_digest();
    assert!(w.apply_command(begin(101, 0)).is_err());
    assert_eq!(old, w.state_digest());
    assert!(w.works.active.is_empty());
}
#[test]
fn army_and_tech_use_live_prerequisites() {
    let mut w = world();
    w.apply_command(begin(101, 0)).unwrap();
    for _ in 0..2 {
        w.step_quarter().unwrap();
    }
    w.apply_command(CausalCommand::MobilizeCohort {
        settlement_id: 101,
        troops: 20,
    })
    .unwrap();
    w.apply_command(begin(101, 4)).unwrap();
    let before = w.nodes[&101].fort_level;
    for _ in 0..3 {
        w.step_quarter().unwrap();
    }
    assert_eq!(w.nodes[&101].fort_level, before + 1);
    w.apply_command(CausalCommand::SwitchProductionMethod {
        settlement_id: 101,
        pm_id: 2,
        family_id: 1,
    })
    .unwrap();
    w.polities
        .get_mut(&1)
        .unwrap()
        .focus
        .completed
        .insert("HYD_1_DIKE".to_owned());
    w.apply_command(begin(101, 6)).unwrap();
    for _ in 0..3 {
        w.step_quarter().unwrap();
    }
    assert!(w.works.finished.contains(&(1, 101, 6)));
}

#[test]
fn kiln_uses_both_materials_or_neither_and_reduces_spoilage() {
    use civ_protocol::v2::StrategicGood::StoneClay;
    let mut w = world();
    let kiln = CausalCommand::ToggleKiln { settlement_id: 101 };
    assert!(w.apply_command(kiln.clone()).is_err());
    w.works.finished.insert((1, 101, 6));
    w.nodes.get_mut(&101).unwrap().line.active_pm_id = 2;
    let mut b = w.clone();
    w.apply_command(kiln.clone()).unwrap();
    for s in [&mut w, &mut b] {
        assert_eq!(s.step_quarter().unwrap(), (0, 0));
    }
    assert_eq!(
        w.polities[&1].market.goods[&Timber].stock,
        b.polities[&1].market.goods[&Timber].stock - 2
    );
    assert_eq!(
        w.polities[&1].market.goods[&StoneClay].stock,
        b.polities[&1].market.goods[&StoneClay].stock - 3
    );
    assert!(w.food_book[&101].protected > 0);
    assert_eq!(
        w.food_book[&101].protected,
        b.food_book[&101].spoiled - w.food_book[&101].spoiled
    );
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StoneClay)
        .unwrap()
        .stock = 0;
    let mut b = w.clone();
    b.apply_command(kiln).unwrap();
    for s in [&mut w, &mut b] {
        s.step_quarter().unwrap();
    }
    assert_eq!(
        w.polities[&1].market.goods[&Timber].stock,
        b.polities[&1].market.goods[&Timber].stock
    );
    assert!(!w.food_book[&101].kiln);
}
