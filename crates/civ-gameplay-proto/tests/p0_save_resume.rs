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

    // 12. Previously missed PolityState / GoodMarketState / Politics / Stage1 / Civ fields.
    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().personality =
        civ_gameplay_proto::diplomacy_war_secession::AiPersonality::Nomadic;
    assert_ne!(w.state_digest_v2(), d0, "personality must affect digest");

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().is_rebel = true;
    assert_ne!(w.state_digest_v2(), d0, "is_rebel must affect digest");

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().origin_polity = Some(2);
    assert_ne!(w.state_digest_v2(), d0, "origin_polity must affect digest");

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().name_zh.push('!');
    assert_ne!(w.state_digest_v2(), d0, "name_zh must affect digest");

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().color_hex = "#123456".into();
    assert_ne!(w.state_digest_v2(), d0, "color_hex must affect digest");

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .politics
        .strata
        .clout_bps
        .insert(
            civ_gameplay_proto::v2_mechanics::StratumKind::Peasants,
            3499,
        );
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "politics.strata must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().politics.movements.push(
        civ_gameplay_proto::politics_vic3::PoliticalMovement {
            stratum: civ_gameplay_proto::v2_mechanics::StratumKind::Peasants,
            target_slot: LawSlot::Storage,
            target_tier: 1,
            support_bps: 1000,
            activism_bps: 2000,
        },
    );
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "politics.movements must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().politics.laws_passed_count += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "laws_passed_count must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().stage1.total_executions += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "total_executions must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().civ.last_epoch_evaluated =
        civ_protocol::v2::EpochId::E02PotterySettlement;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "last_epoch_evaluated must affect digest"
    );

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .civ
        .triumphs
        .push(civ_gameplay_proto::v2_mechanics::TriumphKind::AbundantRealm);
    assert_ne!(w.state_digest_v2(), d0, "triumphs must affect digest");

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().market.customs_union_leader = Some(2);
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "customs_union_leader must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().market.trade_income_last_q += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "trade_income_last_q must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().market.tariff_revenue_last_q += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "tariff_revenue_last_q must affect digest"
    );

    let mut w = base.clone();
    w.polities.get_mut(&1).unwrap().market.gdp_estimate += 1;
    assert_ne!(w.state_digest_v2(), d0, "gdp_estimate must affect digest");

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Grain)
        .unwrap()
        .buy_orders += 1;
    assert_ne!(w.state_digest_v2(), d0, "buy_orders must affect digest");

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Grain)
        .unwrap()
        .sell_orders += 1;
    assert_ne!(w.state_digest_v2(), d0, "sell_orders must affect digest");

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Grain)
        .unwrap()
        .price_ratio_bps += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "price_ratio_bps must affect digest"
    );

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Grain)
        .unwrap()
        .price_coins += 1;
    assert_ne!(w.state_digest_v2(), d0, "price_coins must affect digest");

    let mut w = base.clone();
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Grain)
        .unwrap()
        .shortage_penalty_bps += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "shortage_penalty_bps must affect digest"
    );

    // 13. Previously missed NodeCausalState fields (including cross-node pop shift & age buckets).
    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().age_quarters[0] -= 1;
    w.nodes.get_mut(&101).unwrap().age_quarters[1] += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "age_quarters shift must affect digest"
    );

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().age_quarters[0] -= 1;
    w.nodes.get_mut(&102).unwrap().age_quarters[0] += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "cross-node pop shift must affect digest"
    );

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().proximity_bps += 1;
    assert_ne!(w.state_digest_v2(), d0, "proximity_bps must affect digest");

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().market_access_bps = Some(1234);
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "market_access_bps must affect digest"
    );

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().local_grain_price_coins += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "local_grain_price_coins must affect digest"
    );

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().line.level += 1;
    assert_ne!(w.state_digest_v2(), d0, "line.level must affect digest");

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().livestock.herd_head += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "livestock.herd_head must affect digest"
    );

    let mut w = base.clone();
    w.nodes.get_mut(&101).unwrap().army.equip_ratio_bps += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "army.equip_ratio_bps must affect digest"
    );

    let mut w = base.clone();
    w.nodes
        .get_mut(&101)
        .unwrap()
        .army
        .mobilized_by_slot
        .insert(72, 1);
    let d_mob = w.state_digest_v2();
    w.nodes
        .get_mut(&101)
        .unwrap()
        .army
        .mobilized_by_slot
        .remove(&72);
    w.nodes
        .get_mut(&101)
        .unwrap()
        .army
        .mobilized_by_slot
        .insert(80, 1);
    assert_ne!(
        w.state_digest_v2(),
        d_mob,
        "mobilized_by_slot age slot must affect digest"
    );

    // 14. Earlier audit_log entry, food_book_ring subfields, map_hash & top-level mirrors.
    let mut w = base.clone();
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    let d_two = w.state_digest_v2();
    w.audit_log[0].transit_loss_g += 1;
    assert_ne!(
        w.state_digest_v2(),
        d_two,
        "audit_log[0] must affect digest"
    );

    let mut w = base.clone();
    w.food_book_ring[0].get_mut(&101).unwrap().freight_in += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "food_book_ring.freight_in must affect digest"
    );

    let mut w = base.clone();
    w.food_book_ring[0].get_mut(&101).unwrap().kiln = !w.food_book_ring[0][&101].kiln;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "food_book_ring.kiln must affect digest"
    );

    let mut w = base.clone();
    w.map.map_hash.push('x');
    assert_ne!(w.state_digest_v2(), d0, "map.map_hash must affect digest");

    let mut w = base.clone();
    w.legitimacy_bps += 1;
    assert_ne!(
        w.state_digest_v2(),
        d0,
        "top legitimacy_bps must affect digest"
    );

    let mut w = base.clone();
    w.unity_bps += 1;
    assert_ne!(w.state_digest_v2(), d0, "top unity_bps must affect digest");

    let mut w = base.clone();
    w.chronicle.push("extra".into());
    assert_ne!(w.state_digest_v2(), d0, "chronicle must affect digest");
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
