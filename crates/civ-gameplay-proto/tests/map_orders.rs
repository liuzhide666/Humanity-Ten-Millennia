use civ_gameplay_proto::causal_world::{CausalCommand::*, StrategyWorldV2};
use civ_protocol::v2::StrategicGood;
fn start() -> StrategyWorldV2 {
    StrategyWorldV2::create(600001).unwrap()
}

#[test]
fn foreign_actions_are_atomic() {
    let base = start();
    let settlement_id = base.polities[&2].capital_node;
    for cmd in [
        IrrigateAndFortifyGranary { settlement_id },
        AggressiveLevyNeglect { settlement_id },
        UpgradeRoad { settlement_id },
        BuildFort { settlement_id },
        BuildWonder { settlement_id },
        MobilizeCohort {
            settlement_id,
            troops: 20,
        },
        DemobilizeCohort { settlement_id },
        SwitchProductionMethod {
            settlement_id,
            pm_id: 2,
            family_id: 1,
        },
    ] {
        let mut w = base.clone();
        assert!(w.apply_command(cmd.clone()).is_err(), "{cmd:?}");
        assert_eq!(format!("{w:?}"), format!("{base:?}"));
    }
}
#[test]
fn poor_builders_cannot_spend() {
    let settlement_id = 101;
    for (cmd, price) in [
        (IrrigateAndFortifyGranary { settlement_id }, 60),
        (UpgradeRoad { settlement_id }, 55),
        (BuildFort { settlement_id }, 80),
    ] {
        let mut w = start();
        w.polities.get_mut(&1).unwrap().treasury = price - 1;
        let before = w.state_digest();
        assert!(w.apply_command(cmd.clone()).is_err());
        assert_eq!(w.state_digest(), before);
        w.polities.get_mut(&1).unwrap().treasury = price;
        w.apply_command(cmd).unwrap();
        assert_eq!(w.polities[&1].treasury, 0);
    }
}
#[test]
fn empty_relief_is_not_a_diplomatic_gift() {
    let mut w = start();
    for (peer_polity, grain_g) in [(2, 0), (2, -1), (2, i64::MAX), (1, 1), (999, 1)] {
        let before = w.state_digest();
        assert!(
            w.apply_command(SendFamineRelief {
                peer_polity,
                grain_g
            })
            .is_err()
        );
        assert_eq!(w.state_digest(), before);
    }
}
#[test]
fn event_requires_pending_instance() {
    let mut w = start();
    let event_id = "EVT_42KA_ARID".to_string();
    let command = ResolveEvent {
        event_id: event_id.clone(),
        choice_idx: 0,
    };
    assert!(w.apply_command(command.clone()).is_err());
    w.polities.get_mut(&1).unwrap().active_event_id = Some(event_id);
    w.apply_command(command.clone()).unwrap();
    assert!(w.apply_command(command).is_err());
}
#[test]
fn no_duplicate_contracts() {
    let mut w = start();
    let cmd = EstablishTradeRoute {
        peer_polity: 2,
        good: StrategicGood::Timber,
    };
    w.apply_command(cmd.clone()).unwrap();
    assert!(w.apply_command(cmd).is_err());
    assert_eq!(w.trade_routes.len(), 1);
}

#[test]
fn all_540_checks_match_commit_and_cooldown() {
    use civ_gameplay_proto::v3_stage1_catalog::all_stage1_actions;
    let mut base = start();
    let p = base.polities.get_mut(&1).unwrap();
    p.stage1.stage1_phase = 5;
    p.treasury = 100000;
    p.stage1.slaves_total = 500;
    p.stage1.corvee_pool = 200;
    for g in p.market.goods.values_mut() {
        g.stock = 500;
    }
    base.nodes.get_mut(&101).unwrap().grain_stock_g = 500_000_000;
    assert_eq!(all_stage1_actions().len(), 540);
    let mut checks = 0;
    let mut foreign = 0;
    for a in all_stage1_actions() {
        let mut w = base.clone();
        let e = a.effect;
        if e.trust_bps != 0 {
            foreign += 1;
            assert!(w.check_stage1(1, 101, 0, a).is_err());
            assert!(w.check_stage1(1, 101, 1, a).is_err());
        }
        for (good, delta) in [
            (StrategicGood::Timber, e.timber_delta),
            (StrategicGood::StoneClay, e.stone_delta),
            (StrategicGood::Copper, e.copper_delta),
            (StrategicGood::Tin, e.tin_delta),
        ] {
            if delta < 0 {
                let mut short = base.clone();
                short
                    .polities
                    .get_mut(&1)
                    .unwrap()
                    .market
                    .goods
                    .get_mut(&good)
                    .unwrap()
                    .stock = -delta - 1;
                assert!(
                    short.check_stage1(1, 101, 3, a).is_err(),
                    "{} {:?}",
                    a.id,
                    good
                );
                checks += 1;
            }
        }
        if e.corvee_delta < 0 {
            let mut short = base.clone();
            short.polities.get_mut(&1).unwrap().stage1.corvee_pool =
                a.corvee_cost - e.corvee_delta - 1;
            assert!(short.check_stage1(1, 101, 3, a).is_err());
            checks += 1;
        }
        let cmd = ExecuteStage1Action {
            action_id: a.id.to_owned(),
            settlement_id: 101,
            peer_polity: 3,
        };
        assert!(w.check_stage1(1, 101, 3, a).is_ok(), "{}", a.id);
        w.apply_command(cmd.clone()).unwrap();
        assert_eq!(
            w.nodes[&101].grain_stock_g,
            500_000_000 + (e.grain_delta_t - a.grain_cost_t) * 1_000_000
        );
        assert_eq!(
            w.polities[&1].treasury,
            100000 + e.treasury_delta - a.treasury_cost
        );
        assert_eq!(
            w.polities[&1].stage1.corvee_pool,
            200 + e.corvee_delta - a.corvee_cost
        );
        assert!(w.check_stage1(1, 101, 3, a).is_err());
        assert!(w.apply_command(cmd).is_err());
    }
    assert_eq!((checks, foreign), (122, 53));
}

#[test]
fn empty_supplier_cannot_mint_imports() {
    let mut w = start();
    for p in w.polities.values_mut() {
        p.ai_enabled = false;
    }
    let good = StrategicGood::Timber;
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&good)
        .unwrap()
        .stock = 0;
    let before = w.polities[&1].market.goods[&good].stock;
    w.apply_command(EstablishTradeRoute {
        peer_polity: 2,
        good,
    })
    .unwrap();
    w.step_quarter().unwrap();
    assert_eq!(w.polities[&1].market.goods[&good].stock, before);
}

#[test]
fn rival_routes_split_opening_stock_and_pay_once() {
    let mut w = start();
    let good = StrategicGood::Timber;
    for p in w.polities.values_mut() {
        p.ai_enabled = false;
        p.treasury = 10000;
    }
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&good)
        .unwrap()
        .stock = 9;
    for actor in [1, 3] {
        w.apply_command_as(
            actor,
            EstablishTradeRoute {
                peer_polity: 2,
                good,
            },
        )
        .unwrap();
    }
    let mut reverse = w.clone();
    reverse.trade_routes.reverse();
    let mut control = start();
    control.polities.clone_from(&w.polities);
    w.step_quarter().unwrap();
    reverse.step_quarter().unwrap();
    control.step_quarter().unwrap();
    assert_eq!(w.last_shipments, reverse.last_shipments);
    let by_id: Vec<_> = w.last_shipments.values().map(|r| r.sent).collect();
    assert_eq!(by_id, [5, 4]);
    for r in w.last_shipments.values() {
        assert_eq!(r.sent, r.delivered + r.lost);
    }
    assert_eq!(w.polities[&2].market.goods[&good].stock, 0);
    let coins = |z: &StrategyWorldV2| z.polities.values().map(|p| p.treasury).sum::<i64>();
    assert_eq!(coins(&w), coins(&control));
    w.step_quarter().unwrap();
    assert!(w.last_shipments.is_empty());
}

#[test]
fn third_parties_cannot_direct_wars_or_summon_fictitious_allies() {
    use civ_gameplay_proto::diplomacy_war_secession::{PlayDemand, SwayOffer, WarPosture};
    let mut w = start();
    w.apply_command(StartDiplomaticPlay {
        target_polity: 2,
        demand: PlayDemand::OpenMarket,
    })
    .unwrap();
    let play_id = w.diplomatic_plays[0].id;
    assert!(
        w.apply_command(SwayInPlay {
            play_id,
            third_party: 99999,
            offer: SwayOffer::CallAlly
        })
        .is_err()
    );
    w.apply_command(DeclareWar {
        target_polity: 3,
        demand: PlayDemand::CedeFrontier,
    })
    .unwrap();
    let war_id = w.wars[0].id;
    assert!(
        w.apply_command_as(
            2,
            SetWarPosture {
                war_id,
                posture: WarPosture::Advance
            }
        )
        .is_err()
    );
}
