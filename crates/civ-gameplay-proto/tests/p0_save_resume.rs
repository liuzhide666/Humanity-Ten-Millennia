//! Phase 0 `A2` save/resume equivalence and full-field `state_digest_v2` sensitivity tests.
//! Verifies byte-exact checkpoint serialization, `v3_cmd_log` command replay, and digest
//! coverage over every previously omitted mutable field.

use civ_gameplay_proto::causal_world::{CausalCommand, StrategyWorldV2};
use civ_gameplay_proto::diplomacy_war_secession::PlayDemand;
use civ_gameplay_proto::v2_mechanics::LawSlot;
use civ_protocol::v2::StrategicGood;

#[test]
fn state_digest_v2_covers_every_previously_omitted_field() {
    let mut base = StrategyWorldV2::create(600_020).expect("world");
    assert_eq!(base.step_quarter().unwrap(), (0, 0));
    let d0 = base.state_digest_v2();
    assert_eq!(base.state_digest(), d0);

    // 1. Standalone works.kilns (active & finished empty!).
    let mut w = base.clone();
    w.works.kilns.insert((1, 101));
    assert_ne!(w.state_digest_v2(), d0, "kilns must affect digest");

    // 2. active_event_id.
    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().active_event_id = Some("EVT_42KA_ARID".into());
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "active_event_id must affect digest"
    );

    // 3. focus.
    let mut w = base.clone();
    w.apply_command(CausalCommand::SelectFocus {
        focus_id: "HYD_1_DIKE".into(),
    })
    .unwrap();
    assert_ne!(w.state_digest_v2(), d0, "focus must affect digest");

    // 4. politics enacted_tiers & active_enactment.
    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .politics
        .enacted_tiers
        .insert(LawSlot::Storage, 2);
    assert_ne!(w.state_digest_v2(), d0, "enacted_tiers must affect digest");

    // 5. stage1.cooldowns.
    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .stage1
        .cooldowns
        .insert("S1-001".into(), 3);
    assert_ne!(w.state_digest_v2(), d0, "cooldowns must affect digest");

    // 6. market tariff_bps.
    let mut w = base.clone();
    w.apply_command(CausalCommand::SetTariff {
        good: StrategicGood::Timber,
        tariff_bps: 1500,
    })
    .unwrap();
    assert_ne!(w.state_digest_v2(), d0, "tariff_bps must affect digest");

    // 7. last_shipments.
    let mut w = base.clone();
    w.last_shipments.insert(
        999,
        civ_gameplay_proto::causal_world::Shipment {
            sent: 10,
            delivered: 9,
            lost: 1,
            paid: 100,
            duty: 0,
        },
    );
    assert_ne!(w.state_digest_v2(), d0, "last_shipments must affect digest");

    // 8. food_book_ring mutation.
    let mut w = base.clone();
    w.food_book_ring.clear();
    assert_ne!(w.state_digest_v2(), d0, "food_book_ring must affect digest");

    // 9. contracts mutation.
    let mut w = base.clone();
    w.contracts.insert(
        42,
        civ_gameplay_proto::river_compact::DualTallyContract::new(
            civ_gameplay_proto::river_compact::ContractTerms {
                id: 42,
                from_polity: 2,
                to_polity: 1,
                from_site: 113,
                to_site: 101,
                good: StrategicGood::Timber,
                contracted_qty: 10,
                unit_price: 20,
                issued_q: 1,
                due_q: 2,
                priority_tier: 3,
            },
        ),
    );
    assert_ne!(w.state_digest_v2(), d0, "contracts must affect digest");

    // 10. army.supplied & line.active_pm_id.
    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().army.supplied = !w.nodes[&101].army.supplied;
    assert_ne!(w.state_digest_v2(), d0, "army.supplied must affect digest");
    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().line.active_pm_id = 2;
    assert_ne!(w.state_digest_v2(), d0, "active_pm_id must affect digest");

    // 11. trade_routes, diplomatic_plays, wars body mutations.
    let mut w = base.clone();
    w.apply_command(CausalCommand::EstablishTradeRoute {
        peer_polity: 2,
        good: StrategicGood::Timber,
    })
    .unwrap();
    let d_tr = w.state_digest_v2();
    assert_ne!(d_tr, d0);
    w.trade_routes[0].volume += 1;
    assert_ne!(
        w.state_digest_v2(),
        d_tr,
        "trade route body must affect digest"
    );

    let mut w = base.clone();
    w.apply_command(CausalCommand::StartDiplomaticPlay {
        target_polity: 2,
        demand: PlayDemand::OpenMarket,
    })
    .unwrap();
    let d_dp = w.state_digest_v2();
    w.diplomatic_plays[0].escalation += 5;
    assert_ne!(w.state_digest_v2(), d_dp, "play body must affect digest");

    let mut w = base.clone();
    w.apply_command(CausalCommand::DeclareWar {
        target_polity: 3,
        demand: PlayDemand::CedeFrontier,
    })
    .unwrap();
    let d_wr = w.state_digest_v2();
    w.wars[0].warscore_bps += 100;
    assert_ne!(w.state_digest_v2(), d_wr, "war body must affect digest");
}

#[test]
fn mid_quarter_checkpoint_plus_cmd_log_replay_is_byte_equivalent() {
    let mut live = StrategyWorldV2::create(600_021).expect("world");
    for _ in 0..5 {
        assert_eq!(live.step_quarter().unwrap(), (0, 0));
    }
    // Prepare rich mid-quarter state: active focus, law enactment, trade route, active event,
    // kiln flag, cooldown, and relief transfer.
    live.works.kilns.insert((1, 101));
    live.polities.get_mut(&1).unwrap().active_event_id = Some("EVT_42KA_ARID".into());
    live.polities
        .get_mut(&1)
        .unwrap()
        .stage1
        .cooldowns
        .insert("S1-002".into(), 2);

    // Save checkpoint at Q5.
    let cp_bytes = live.to_checkpoint_bytes().expect("encode checkpoint");
    let cp_digest = live.state_digest_v2();

    // Commit mid-quarter commands & record encoded cmd_log entries.
    let cmds = vec![
        CausalCommand::SelectFocus {
            focus_id: "HYD_1_DIKE".into(),
        },
        CausalCommand::StartLawEnactment {
            slot: LawSlot::Storage,
            target_tier: 1,
        },
        CausalCommand::EstablishTradeRoute {
            peer_polity: 2,
            good: StrategicGood::Timber,
        },
        CausalCommand::SendFamineRelief {
            peer_polity: 2,
            grain_g: 750_000,
        },
        CausalCommand::SetTariff {
            good: StrategicGood::Copper,
            tariff_bps: 800,
        },
        CausalCommand::ResolveEvent {
            event_id: "EVT_42KA_ARID".into(),
            choice_idx: 1,
        },
    ];
    let mut cmd_log: Vec<Vec<u8>> = Vec::new();
    for cmd in cmds {
        live.apply_command(cmd.clone()).expect("apply live cmd");
        cmd_log.push(StrategyWorldV2::encode_cmd_log_entry(&cmd).expect("encode cmd"));
    }
    for _ in 0..4 {
        assert_eq!(live.step_quarter().unwrap(), (0, 0));
    }
    let final_digest = live.state_digest_v2();

    // Restore from checkpoint bytes, verify digest, replay cmd_log + 4 quarters, compare digest.
    let mut restored =
        StrategyWorldV2::from_checkpoint_bytes(&cp_bytes).expect("decode checkpoint");
    assert_eq!(restored.state_digest_v2(), cp_digest);
    for raw in cmd_log {
        let cmd = StrategyWorldV2::decode_cmd_log_entry(&raw).expect("decode cmd");
        restored.apply_command(cmd).expect("replay cmd");
    }
    for _ in 0..4 {
        assert_eq!(restored.step_quarter().unwrap(), (0, 0));
    }
    assert_eq!(restored.state_digest_v2(), final_digest);
    assert_eq!(restored.food_book_ring, live.food_book_ring);
    assert_eq!(restored.contracts, live.contracts);
    assert_eq!(restored.last_shipments, live.last_shipments);
}
