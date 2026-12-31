//! Deterministic seeded property/fuzz tests for Phase 0 `A1` zero-gram conservation,
//! 8-phase `FoodBook` reconciliation, `TransferVoucher` receipts, `ResolveEvent`/
//! `FocusReward` fixes, real `river_crossing`, and dynamic `army.supplied`.
//! Zero external crates (`proptest` not added -> `Cargo.lock` unchanged).

use civ_gameplay_proto::causal_world::{CausalCommand, StrategyWorldV2};
use civ_gameplay_proto::river_compact::topology_has_river_crossing;
use civ_gameplay_proto::topology::EdgeKind;
use std::collections::BTreeMap;

fn next_u64(state: &mut u64) -> u64 {
    let mut x = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    x
}

#[test]
fn forced_famine_relief_to_site101_closes_with_zero_gap_and_vouchers() {
    let mut w = StrategyWorldV2::create(600_001).expect("world");
    // Step once to establish Q1 closing stocks across all 64 nodes.
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    let prev_101 = w.food_book[&101].closing;
    let peer_cap = w.polities[&2].capital_node;
    let prev_peer = w.food_book[&peer_cap].closing;

    // Force the exact historical +992,000 g scenario: Polity 2 sends 1,000,000 g to Polity 1 (Site 101).
    w.apply_command_as(
        2,
        CausalCommand::SendFamineRelief {
            peer_polity: 1,
            grain_g: 1_000_000,
        },
    )
    .expect("relief");
    assert_eq!(w.step_quarter().unwrap(), (0, 0));

    let b101 = &w.food_book[&101];
    let bpeer = &w.food_book[&peer_cap];
    assert_eq!(b101.opening, prev_101, "zero pre-phase gap on recipient");
    assert_eq!(bpeer.opening, prev_peer, "zero pre-phase gap on sender");
    assert_eq!(b101.aid_in, 992_000);
    assert_eq!(b101.transit_loss, 8_000);
    assert_eq!(bpeer.aid_out, 1_000_000);
    assert_eq!(b101.phase_residual_g(), 0);
    assert_eq!(bpeer.phase_residual_g(), 0);
    assert_eq!(b101.closing, w.nodes[&101].grain_stock_g);
    assert_eq!(bpeer.closing, w.nodes[&peer_cap].grain_stock_g);
    assert!(
        b101.vouchers
            .iter()
            .any(|v| v.reason == "FAMINE_RELIEF" && v.delivered_g == 992_000 && v.loss_g == 8_000)
    );
    assert!(
        bpeer
            .vouchers
            .iter()
            .any(|v| v.reason == "FAMINE_RELIEF" && v.sent_g == 1_000_000)
    );
}

#[test]
fn resolve_event_and_focus_reward_apply_grain_mapi_and_org_without_gaps() {
    let mut w = StrategyWorldV2::create(600_005).expect("world");
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    let before_101 = w.food_book[&101].closing;

    // 1. ResolveEvent with positive grain_t (EVT_42KA_ARID choice 0 has grain_t = 10 -> +10M g).
    let evt_id = "EVT_42KA_ARID".to_string();
    w.polities.get_mut(&1).unwrap().active_event_id = Some(evt_id.clone());
    w.apply_command(CausalCommand::ResolveEvent {
        event_id: evt_id.clone(),
        choice_idx: 0,
    })
    .expect("resolve event");
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    let fb = &w.food_book[&101];
    assert_eq!(fb.opening, before_101);
    assert_eq!(fb.edict, 10_000_000);
    assert_eq!(fb.phase_residual_g(), 0);
    assert_eq!(fb.closing, w.nodes[&101].grain_stock_g);
    assert!(fb.vouchers.iter().any(|v| v.reason.starts_with("EVENT:")));

    // 2. FocusReward applies grain_t, mapi_bps, and army_org_bps while keeping post-phase gap 0.
    let mut w2 = StrategyWorldV2::create(600_006).expect("world2");
    w2.polities.get_mut(&1).unwrap().ai_enabled = false;
    // Start a hydraulic focus that awards grain_t > 0 (HYD_1_DIKE has grain_t = 12).
    w2.apply_command(CausalCommand::SelectFocus {
        focus_id: "HYD_1_DIKE".to_string(),
    })
    .expect("select focus");
    let total_q = w2.polities[&1].focus.total_q;
    let mut prev_end = w2.nodes[&101].grain_stock_g;
    let mut saw_focus_voucher = false;
    for _ in 0..total_q {
        assert_eq!(w2.step_quarter().unwrap(), (0, 0));
        let fb = &w2.food_book[&101];
        assert_eq!(fb.opening, prev_end);
        assert_eq!(fb.phase_residual_g(), 0);
        assert_eq!(fb.closing, w2.nodes[&101].grain_stock_g);
        if fb.vouchers.iter().any(|v| v.reason == "FOCUS:HYD_1_DIKE") {
            assert_eq!(fb.edict, 12_000_000);
            saw_focus_voucher = true;
        }
        prev_end = fb.closing;
    }
    assert!(
        saw_focus_voucher,
        "expected FOCUS:HYD_1_DIKE voucher on completion"
    );
    assert!(w2.polities[&1].focus.completed.contains("HYD_1_DIKE"));
}

#[test]
fn deterministic_multi_seed_fuzz_preserves_eight_phase_conservation() {
    for seed in 700_001..=700_016u64 {
        let mut rng = seed ^ 0x9e37_79b9_7f4a_7c15;
        let mut w = StrategyWorldV2::create(seed).expect("world");
        let mut prev_stocks: BTreeMap<u64, i64> = w
            .nodes
            .iter()
            .map(|(&sid, n)| (sid, n.grain_stock_g))
            .collect();

        for q in 0..40usize {
            // Issue varied deterministic commands across relief, levy, trade, focus, works.
            let roll = next_u64(&mut rng) % 6;
            match roll {
                0 => {
                    let peer = 2 + (next_u64(&mut rng) % 5);
                    let _ = w.apply_command(CausalCommand::SendFamineRelief {
                        peer_polity: peer,
                        grain_g: 500_000,
                    });
                }
                1 => {
                    let _ = w
                        .apply_command(CausalCommand::AggressiveLevyNeglect { settlement_id: 101 });
                }
                2 => {
                    let _ = w.apply_command(CausalCommand::IrrigateAndFortifyGranary {
                        settlement_id: 101,
                    });
                }
                3 => {
                    let evt = w.polities[&1].active_event_id.clone();
                    if let Some(id) = evt {
                        let choice_idx = (next_u64(&mut rng) % 3) as usize;
                        let _ = w.apply_command(CausalCommand::ResolveEvent {
                            event_id: id,
                            choice_idx,
                        });
                    }
                }
                4 => {
                    let _ = w.apply_command(CausalCommand::BeginWork {
                        settlement_id: 101,
                        kind: (next_u64(&mut rng) % 4) as u8,
                        peer: 0,
                    });
                }
                _ => {}
            }

            let (pop_err, grain_err) = w
                .step_quarter()
                .unwrap_or_else(|e| panic!("seed={seed} q={q}: {e}"));
            assert_eq!((pop_err, grain_err), (0, 0));
            assert!(w.food_book_ring.len() <= 32);
            assert!(w.audit_log.len() <= 80);

            for (&sid, fb) in &w.food_book {
                assert_eq!(fb.phase_residual_g(), 0, "seed={seed} q={q} sid={sid}");
                assert_eq!(
                    fb.opening, prev_stocks[&sid],
                    "pre gap seed={seed} q={q} sid={sid}"
                );
                assert_eq!(
                    fb.closing, w.nodes[&sid].grain_stock_g,
                    "post gap seed={seed} q={q} sid={sid}"
                );
                prev_stocks.insert(sid, fb.closing);
            }
        }
        assert_eq!(w.food_book_ring.len(), 32);
    }
}

#[test]
fn real_river_crossing_and_dynamic_army_supply_attrition() {
    let mut w = StrategyWorldV2::create(600_010).expect("world");
    // Find a direct river edge and a direct overland edge in generated topology.
    let river_edge = w
        .map
        .topology
        .all_edges()
        .into_iter()
        .find(|e| matches!(e.kind, EdgeKind::RiverDownstream | EdgeKind::RiverUpstream))
        .expect("river edge exists");
    let r_from = river_edge.from.0;
    let r_to = river_edge.to.0;
    assert!(topology_has_river_crossing(&w.map.topology, r_from, r_to));

    if let Some(land_edge) = w
        .map
        .topology
        .all_edges()
        .into_iter()
        .find(|e| matches!(e.kind, EdgeKind::OverlandTrack | EdgeKind::MountainPass))
    {
        let l_from = land_edge.from.0;
        let l_to = land_edge.to.0;
        assert!(!topology_has_river_crossing(&w.map.topology, l_from, l_to));
    }

    // Starve Site 101 with a mobilized cohort -> army.supplied becomes false and org drops.
    w.apply_command(CausalCommand::MobilizeCohort {
        settlement_id: 101,
        troops: 40,
    })
    .expect("mobilize");
    let org_before = w.nodes[&101].army.org_bps;
    w.nodes.get_mut(&101).unwrap().grain_stock_g = 0;
    w.nodes.get_mut(&101).unwrap().soil_fertility_bps = 2000;
    // Also reduce control so local state grain is below demand.
    w.nodes.get_mut(&101).unwrap().control_bps = 0;
    w.polities.get_mut(&1).unwrap().stage1.clay_token_level = 0;
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    assert!(!w.nodes[&101].army.supplied);
    assert!(w.nodes[&101].army.org_bps < org_before);
}

#[test]
fn war_enemy_relief_rejected_and_aggressive_levy_books_estate_phase() {
    let mut w = StrategyWorldV2::create(600_011).expect("world");
    for p in w.polities.values_mut() {
        p.ai_enabled = false;
    }
    // 1. AggressiveLevyNeglect books estate_part into fb.estate and only loss into fb.edict.
    let estate_before = w.nodes[&101].local_estate_wealth_g;
    w.apply_command(CausalCommand::AggressiveLevyNeglect { settlement_id: 101 })
        .expect("levy");
    let estate_delta = w.nodes[&101].local_estate_wealth_g - estate_before;
    assert!(estate_delta > 0);
    let pending = &w.pending_grain_deltas[&101];
    assert_eq!(pending.estate, estate_delta);
    assert_eq!(pending.edict, -pending.transit_loss);
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    let fb = &w.food_book[&101];
    assert_eq!(fb.phase_residual_g(), 0);
    assert!(fb.estate >= estate_delta);
    assert_eq!(fb.edict, -fb.transit_loss);

    // 2. SendFamineRelief to a war enemy must be rejected cleanly.
    w.apply_command(CausalCommand::DeclareWar {
        target_polity: 2,
        demand: civ_gameplay_proto::diplomacy_war_secession::PlayDemand::OpenMarket,
    })
    .expect("declare war");
    assert!(w.are_at_war(1, 2));
    assert!(
        w.apply_command(CausalCommand::SendFamineRelief {
            peer_polity: 2,
            grain_g: 500_000,
        })
        .is_err()
    );
}
