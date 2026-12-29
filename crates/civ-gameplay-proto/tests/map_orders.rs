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
