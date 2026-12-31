//! Phases 2–4 verification & soak suite:
//! - Era 1–4 22,096-quarter (6000 BCE – 476 BCE) zero-crash soak
//! - 3-seed 24,000-quarter full campaign soak (6000 BCE – 1 CE) <= 60s
//! - 6 bookmarks, 6 scenarios, 12 law slots, 6 orthogonal schools + promise caps
//! - 8-character court cap, conserved tax leakage, factor-graph zero peeking
//! - Sunzi 5 spies, Hezong/Lianheng explainable utility AI, pontoon/tuntian supply lines

use civ_gameplay_proto::china_campaign_v4::{
    CHINA_BOOKMARKS, CHINA_SCENARIOS, ChinaCampaignV4, ChinaEra, CourtCharacter, CourtPromise,
    ERA_1_4_QUARTERS, HydraulicMegaproject, LawSlotV4, MAX_PROMISES_PER_SCHOOL, MAX_PROMISES_REALM,
    TOTAL_CAMPAIGN_QUARTERS,
};
use civ_gameplay_proto::china_topo_216::{
    MAX_CORE_CHARS_PER_POLITY, SchoolV4, StratumV4, V4AtomicOp,
};
use civ_gameplay_proto::generated_china_216::RiverDiversionState;
use std::time::Instant;

#[test]
fn era_1_to_4_22096_quarter_soak_and_tax_conservation() {
    let mut world = ChinaCampaignV4::from_bookmark(CHINA_BOOKMARKS[0]);
    assert_eq!(world.era(), ChinaEra::E1NeolithicRiver);
    let t0 = Instant::now();
    for _ in 0..ERA_1_4_QUARTERS {
        world.step_quarter();
    }
    let elapsed = t0.elapsed();
    assert_eq!(world.quarter, ERA_1_4_QUARTERS);
    assert_eq!(world.era(), ChinaEra::E4SpringAutumn);
    assert_eq!(world.total_grain_conservation_err_g, 0);
    assert!(world.total_magnate_leak_g() > 0);
    assert!(world.topology.is_connected());
    assert!(
        elapsed.as_secs_f64() < 20.0,
        "22,096q soak too slow: {:.2}s",
        elapsed.as_secs_f64()
    );
}

#[test]
fn three_seed_24000_quarter_full_campaign_soak() {
    assert_eq!(CHINA_BOOKMARKS.len(), 6);
    assert_eq!(CHINA_SCENARIOS.len(), 6);
    assert_eq!(LawSlotV4::ALL.len(), 12);

    let t0 = Instant::now();
    let mut digests = Vec::new();
    for seed_idx in 0..3_usize {
        let mut w = ChinaCampaignV4::from_bookmark(CHINA_BOOKMARKS[0]);
        if seed_idx == 1 {
            w.execute_op(V4AtomicOp::CanalCut, 1, 0, 1).unwrap(); // Dujiangyan
            w.execute_op(V4AtomicOp::CanalCut, 1, 0, 2).unwrap(); // Zhengguo Canal
            w.execute_op(V4AtomicOp::SaltIronMonopoly, 1, 0, 0).unwrap();
        } else if seed_idx == 2 {
            w.execute_op(V4AtomicOp::PontoonBridge, 1, 0, 0).unwrap();
            w.execute_op(V4AtomicOp::BorderTuntian, 1, 0, 0).unwrap();
            w.execute_op(V4AtomicOp::TuienSplit, 1, 0, 0).unwrap();
        }
        // Step through full 24,000 quarters (6000 BCE -> 1 CE)
        for _ in 0..TOTAL_CAMPAIGN_QUARTERS {
            w.step_quarter();
        }
        assert_eq!(w.quarter, TOTAL_CAMPAIGN_QUARTERS);
        assert_eq!(w.era(), ChinaEra::E6QinHan);
        assert_eq!(w.total_grain_conservation_err_g, 0);
        assert!(w.topology.is_connected());
        digests.push((w.total_grain_g(), w.total_population(), w.siltation_bps));
    }
    let elapsed = t0.elapsed();
    assert!(
        elapsed.as_secs_f64() < 60.0,
        "3x24,000q soak exceeded 60s budget: {:.2}s",
        elapsed.as_secs_f64()
    );
    assert_ne!(
        digests[0], digests[1],
        "policy choices must diverge outcomes"
    );
}

#[test]
fn warring_states_schools_promises_spies_and_supply_lines() {
    let mut w = ChinaCampaignV4::from_bookmark(CHINA_BOOKMARKS[4]); // 356 BCE Shang Yang
    assert_eq!(w.era(), ChinaEra::E5WarringStates);

    // Enforce promise caps (<= 1 per school, <= 3 realm)
    let p = w.polities.get_mut(&1).unwrap();
    p.add_promise(CourtPromise {
        school: SchoolV4::Fa,
        target_slot: LawSlotV4::LandTenure,
        due_quarter: w.quarter + 8,
        fulfilled: false,
    })
    .unwrap();
    assert!(
        p.add_promise(CourtPromise {
            school: SchoolV4::Fa,
            target_slot: LawSlotV4::TaxHousehold,
            due_quarter: w.quarter + 8,
            fulfilled: false,
        })
        .is_err()
    );
    assert_eq!(MAX_PROMISES_PER_SCHOOL, 1);
    assert_eq!(MAX_PROMISES_REALM, 3);
    p.add_promise(CourtPromise {
        school: SchoolV4::Ru,
        target_slot: LawSlotV4::StateIdeology,
        due_quarter: w.quarter + 8,
        fulfilled: false,
    })
    .unwrap();
    p.add_promise(CourtPromise {
        school: SchoolV4::Nong,
        target_slot: LawSlotV4::GranaryRelief,
        due_quarter: w.quarter + 8,
        fulfilled: false,
    })
    .unwrap();
    assert!(
        p.add_promise(CourtPromise {
            school: SchoolV4::Mo,
            target_slot: LawSlotV4::HydraulicPass,
            due_quarter: w.quarter + 8,
            fulfilled: false,
        })
        .is_err()
    );

    // Enforce 8-character court cap
    while p.roster.len() < MAX_CORE_CHARS_PER_POLITY {
        let id = p.roster.len() as u64 + 900;
        p.recruit_character(CourtCharacter {
            id,
            name_zh: "郡丞".to_string(),
            stratum: StratumV4::ArtisansMerchants,
            prestige: 40,
            talent: 50,
            loyalty: 60,
            has_leverage: false,
        })
        .unwrap();
    }
    assert!(
        p.recruit_character(CourtCharacter {
            id: 9999,
            name_zh: "越员".to_string(),
            stratum: StratumV4::Commons,
            prestige: 1,
            talent: 1,
            loyalty: 1,
            has_leverage: false,
        })
        .is_err()
    );

    // Supply breaks in winter without pontoon/tuntian; restores with pontoon bridge.
    p.war_targets.insert(2);
    w.quarter = 22_579; // winter
    w.step_quarter();
    assert!(!w.polities[&1].army_supplied);
    w.execute_op(V4AtomicOp::PontoonBridge, 1, 0, 0).unwrap();
    w.quarter = 22_583; // winter again
    w.step_quarter();
    assert!(w.polities[&1].army_supplied);

    // Sunzi 5 spies + confidence decay (step quarter to refresh limited edict pool)
    w.step_quarter();
    for (idx, op) in [
        V4AtomicOp::SpyLocal,
        V4AtomicOp::SpyInward,
        V4AtomicOp::SpyDouble,
        V4AtomicOp::SpyDoomed,
        V4AtomicOp::SpySurviving,
    ]
    .into_iter()
    .enumerate()
    {
        if idx == 3 {
            w.step_quarter();
        }
        w.execute_op(op, 1, 0, 2).unwrap();
    }
    assert_eq!(w.spies.len(), 5);
    assert!(w.spies.iter().any(|s| s.poisoned));
    let before_conf = w.spies[0].confidence_bps;
    w.step_quarter();
    assert!(w.spies[0].confidence_bps < before_conf);

    // Explainable Hezong utility & river diversion op
    let u = w.evaluate_hezong_utility(1, 2);
    assert!((-1_000..=1_000).contains(&u));
    w.execute_op(V4AtomicOp::RiverDiversionOp, 1, 0, 1).unwrap();
    assert_eq!(w.topology.diversion, RiverDiversionState::Suxukou602Bce);
    w.execute_op(V4AtomicOp::CanalCut, 1, 0, 1).unwrap();
    assert!(w.megaprojects.contains(&HydraulicMegaproject::Dujiangyan));
}
