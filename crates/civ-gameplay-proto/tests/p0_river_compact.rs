//! Phase 0 tests for dual-tally wooden contracts (`双联木契`), early insolvent-buyer
//! exclusion, integer SSP + Johnson min-cost flow (`mcf_ssp_johnson`), 3-tier priority
//! allocation, and the `<= 0.8 ms` flow solver performance budget (`A5`).

use civ_gameplay_proto::causal_world::{CausalCommand, StrategyWorldV2};
use civ_gameplay_proto::river_compact::{
    ContractTerms, DualTallyContract, FlowEdge, RouteRequest, TallyState, allocate_three_tier,
    mcf_ssp_johnson,
};
use civ_gameplay_proto::topology::{EdgeKind, GovernanceTopology, SettlementId, TopologyEdge};
use civ_protocol::v2::StrategicGood;
use std::collections::BTreeMap;
#[cfg(not(debug_assertions))]
use std::time::Instant;

#[test]
fn dual_tally_state_machine_and_tamper_rejection() {
    let mut c = DualTallyContract::new(ContractTerms {
        id: 1,
        from_polity: 2,
        to_polity: 1,
        from_site: 113,
        to_site: 101,
        good: StrategicGood::Timber,
        contracted_qty: 20,
        unit_price: 20,
        issued_q: 0,
        due_q: 1,
        priority_tier: 3,
    });
    assert_eq!(c.state, TallyState::Draft);
    // Cannot jump straight from Draft to Completed.
    assert!(c.transition_to(TallyState::Completed).is_err());
    c.transition_to(TallyState::Sent).unwrap();
    c.transition_to(TallyState::Countersigned).unwrap();
    c.transition_to(TallyState::AwaitingLoad).unwrap();
    c.transition_to(TallyState::InTransit).unwrap();
    c.delivered_qty = 12;
    c.lost_qty = 1;
    c.transition_to(TallyState::Partial).unwrap();
    assert!(c.is_verified_delivery());

    // Tampered right tally must fail verification!
    c.right_tally_hash ^= 0x1;
    assert!(!c.tallies_match());
    assert!(!c.is_verified_delivery());
    c.right_tally_hash ^= 0x1;
    c.transition_to(TallyState::Completed).unwrap();
    assert!(c.state.is_terminal());
    assert!(c.transition_to(TallyState::Defaulted).is_err());
}

#[test]
fn dushi_hubao_requires_matching_dual_tally_hash() {
    let mut w = StrategyWorldV2::create(600_030).unwrap();
    w.polities.get_mut(&1).unwrap().treasury = 10_000;
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Timber)
        .unwrap()
        .stock = 200;
    w.apply_command(CausalCommand::EstablishTradeRoute {
        peer_polity: 2,
        good: StrategicGood::Timber,
    })
    .unwrap();
    let route_id = w.trade_routes[0].id;
    w.apply_command(CausalCommand::BeginWork {
        settlement_id: 101,
        kind: 5,
        peer: 2,
    })
    .unwrap();
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    assert!(w.contracts[&route_id].is_verified_delivery());
    assert_eq!(w.works.active[&1].done, 1);
}

#[test]
fn insolvent_buyer_is_excluded_early_without_stealing_stock_from_solvent_peer() {
    let mut w = StrategyWorldV2::create(600_031).unwrap();
    for p in w.polities.values_mut() {
        p.ai_enabled = false;
    }
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Timber)
        .unwrap()
        .stock = 20;
    // Polity 1 is bankrupt (0 coins); Polity 3 is solvent (10,000 coins).
    w.polities.get_mut(&1).unwrap().treasury = 0;
    w.polities.get_mut(&3).unwrap().treasury = 10_000;

    w.apply_command_as(
        1,
        CausalCommand::EstablishTradeRoute {
            peer_polity: 2,
            good: StrategicGood::Timber,
        },
    )
    .unwrap();
    w.apply_command_as(
        3,
        CausalCommand::EstablishTradeRoute {
            peer_polity: 2,
            good: StrategicGood::Timber,
        },
    )
    .unwrap();
    let r_broke = w.trade_routes[0].id;
    let r_solvent = w.trade_routes[1].id;

    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    // Bankrupt buyer must be Defaulted early and receive 0.
    assert_eq!(w.contracts[&r_broke].state, TallyState::Defaulted);
    assert!(!w.last_shipments.contains_key(&r_broke));
    // Solvent buyer gets the ENTIRE 20 units (not half = 10!).
    assert_eq!(w.last_shipments[&r_solvent].sent, 20);
    assert!(w.contracts[&r_solvent].is_verified_delivery());
    assert_eq!(w.polities[&2].market.goods[&StrategicGood::Timber].stock, 0);
}

#[test]
fn mcf_ssp_johnson_respects_edge_caps_costs_and_three_tier_priority() {
    let mut topo = GovernanceTopology::new();
    for s in [1u64, 2, 3] {
        topo.add_node(SettlementId(s)).unwrap();
    }
    // Cheap river edge 1->3 (cap 100, cost 100), expensive overland 1->2->3 (cap 100, cost 800).
    topo.add_edge(TopologyEdge {
        from: SettlementId(1),
        to: SettlementId(3),
        kind: EdgeKind::RiverDownstream,
        base_cost_bps: 100,
        winter_penalty_bps: 900,
    })
    .unwrap();
    topo.add_edge(TopologyEdge {
        from: SettlementId(1),
        to: SettlementId(2),
        kind: EdgeKind::OverlandTrack,
        base_cost_bps: 200,
        winter_penalty_bps: 0,
    })
    .unwrap();
    topo.add_edge(TopologyEdge {
        from: SettlementId(2),
        to: SettlementId(3),
        kind: EdgeKind::OverlandTrack,
        base_cost_bps: 200,
        winter_penalty_bps: 0,
    })
    .unwrap();

    // Direct solver check: negative cost triggers Bellman-Ford initialization cleanly.
    let res = mcf_ssp_johnson(
        3,
        &[
            FlowEdge {
                from: 0,
                to: 1,
                cap: 5,
                cost: -2,
            },
            FlowEdge {
                from: 1,
                to: 2,
                cap: 5,
                cost: 3,
            },
            FlowEdge {
                from: 0,
                to: 2,
                cap: 5,
                cost: 4,
            },
        ],
        0,
        2,
        7,
    );
    assert_eq!(res.total_flow, 7);
    assert_eq!(res.total_cost, 5 + 2 * 4);

    // 3-tier priority check: Tier 1 gets river edge before Tier 2 / Tier 3.
    let mut stock = BTreeMap::new();
    stock.insert((1, StrategicGood::Grain), 180);
    stock.insert((1, StrategicGood::Copper), 180);
    stock.insert((1, StrategicGood::Timber), 100);
    let reqs = vec![
        RouteRequest {
            id: 1,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Grain,
            requested_qty: 180,
            priority_tier: 1,
        },
        RouteRequest {
            id: 2,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Copper,
            requested_qty: 180,
            priority_tier: 2,
        },
        RouteRequest {
            id: 3,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Timber,
            requested_qty: 100,
            priority_tier: 3,
        },
    ];
    let summer = allocate_three_tier(&topo, false, &reqs, &stock);
    assert_eq!(summer.allocated[&1], 180);
    assert_eq!(summer.allocated[&2], 120); // residual: 200 river + 100 overland - 180 = 120
    assert_eq!(summer.allocated.get(&3).copied().unwrap_or(0), 0);

    // In winter river cap drops from 200 -> 120, overland 100 -> 80 (total 200).
    let winter = allocate_three_tier(&topo, true, &reqs, &stock);
    assert_eq!(winter.allocated[&1], 180);
    assert_eq!(winter.allocated[&2], 20);
    assert_eq!(winter.allocated.get(&3).copied().unwrap_or(0), 0);
}

#[test]
#[cfg(not(debug_assertions))]
fn mcf_ssp_johnson_continent_benchmark_under_800us() {
    let w = StrategyWorldV2::create(600_032).unwrap();
    let sites: Vec<u64> = w.map.nodes.keys().map(|s| s.0).collect();
    let mut stock = BTreeMap::new();
    for p in 1..=6u64 {
        stock.insert((p, StrategicGood::Grain), 500);
        stock.insert((p, StrategicGood::Copper), 500);
    }
    let reqs = vec![
        RouteRequest {
            id: 1,
            from_polity: 1,
            to_polity: 2,
            from_site: sites[0],
            to_site: sites[15],
            good: StrategicGood::Grain,
            requested_qty: 80,
            priority_tier: 1,
        },
        RouteRequest {
            id: 2,
            from_polity: 2,
            to_polity: 3,
            from_site: sites[12],
            to_site: sites[28],
            good: StrategicGood::Grain,
            requested_qty: 80,
            priority_tier: 1,
        },
        RouteRequest {
            id: 3,
            from_polity: 3,
            to_polity: 4,
            from_site: sites[24],
            to_site: sites[40],
            good: StrategicGood::Copper,
            requested_qty: 60,
            priority_tier: 2,
        },
        RouteRequest {
            id: 4,
            from_polity: 4,
            to_polity: 5,
            from_site: sites[36],
            to_site: sites[55],
            good: StrategicGood::Copper,
            requested_qty: 60,
            priority_tier: 2,
        },
    ];
    // Warm up once, then measure median across 20 runs.
    let _ = allocate_three_tier(&w.map.topology, false, &reqs, &stock);
    let mut samples_us = Vec::with_capacity(20);
    for i in 0..20usize {
        let t0 = Instant::now();
        let res = allocate_three_tier(&w.map.topology, (i % 4) == 3, &reqs, &stock);
        let us = t0.elapsed().as_micros();
        assert!(res.allocated.values().sum::<i64>() > 0);
        samples_us.push(us);
    }
    samples_us.sort_unstable();
    let median_us = samples_us[samples_us.len() / 2];
    println!("MCF_SSP_JOHNSON_64NODE_MEDIAN_US={median_us}");
    assert!(
        median_us <= 800,
        "MCF median latency {median_us} us exceeds 800 us (0.8 ms) budget"
    );
}

#[test]
fn cross_seller_stock_is_strictly_isolated_in_allocator_and_live_world() {
    use civ_gameplay_proto::river_compact::allocate_three_tier;

    // 1. Direct allocator reproducer: P1 has 100 Copper, P2 has 0 Copper.
    let mut topo = GovernanceTopology::new();
    for s in [1u64, 2, 3, 4] {
        topo.add_node(SettlementId(s)).unwrap();
    }
    for (u, v) in [(1, 2), (2, 3), (3, 4), (1, 3), (2, 4)] {
        topo.add_edge(TopologyEdge {
            from: SettlementId(u),
            to: SettlementId(v),
            kind: EdgeKind::RiverDownstream,
            base_cost_bps: 100,
            winter_penalty_bps: 0,
        })
        .unwrap();
    }
    let mut stock = BTreeMap::new();
    stock.insert((1, StrategicGood::Copper), 100);
    stock.insert((2, StrategicGood::Copper), 0);
    let reqs = vec![
        RouteRequest {
            id: 1,
            from_polity: 1,
            to_polity: 4,
            from_site: 1,
            to_site: 4,
            good: StrategicGood::Copper,
            requested_qty: 1,
            priority_tier: 2,
        },
        RouteRequest {
            id: 2,
            from_polity: 2,
            to_polity: 3,
            from_site: 2,
            to_site: 3,
            good: StrategicGood::Copper,
            requested_qty: 100,
            priority_tier: 2,
        },
    ];
    let res = allocate_three_tier(&topo, false, &reqs, &stock);
    assert_eq!(res.allocated.get(&1).copied().unwrap_or(0), 1);
    assert_eq!(res.allocated.get(&2).copied().unwrap_or(0), 0);

    // 2. Live StrategyWorldV2 reproducer (P1=100 Copper, P2=0 Copper, P3<-P1, P4<-P2).
    let mut w = StrategyWorldV2::create(600_040).unwrap();
    for p in w.polities.values_mut() {
        p.ai_enabled = false;
        p.treasury = 10_000;
    }
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 100;
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 0;
    w.polities
        .get_mut(&3)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 0;
    w.polities
        .get_mut(&4)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 0;
    w.apply_command_as(
        3,
        CausalCommand::EstablishTradeRoute {
            peer_polity: 1,
            good: StrategicGood::Copper,
        },
    )
    .unwrap();
    w.apply_command_as(
        4,
        CausalCommand::EstablishTradeRoute {
            peer_polity: 2,
            good: StrategicGood::Copper,
        },
    )
    .unwrap();
    let r_legit = w.trade_routes[0].id;
    let r_empty = w.trade_routes[1].id;
    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    assert!(w.last_shipments.contains_key(&r_legit));
    assert!(!w.last_shipments.contains_key(&r_empty));
    assert_eq!(w.contracts[&r_empty].state, TallyState::Defaulted);
    assert!(w.polities[&2].market.goods[&StrategicGood::Copper].stock >= 0);
    assert_eq!(w.polities[&2].market.goods[&StrategicGood::Copper].stock, 0);
    assert_eq!(w.polities[&2].market.trade_income_last_q, 0);
}

#[test]
fn tier3_respects_multi_hop_residual_corridor_capacity() {
    let mut topo = GovernanceTopology::new();
    for s in [1u64, 2, 3] {
        topo.add_node(SettlementId(s)).unwrap();
    }
    // 2-hop winter MountainPass: cap 40 on 1->2 and 40 on 2->3, no direct 1->3 edge.
    topo.add_edge(TopologyEdge {
        from: SettlementId(1),
        to: SettlementId(2),
        kind: EdgeKind::MountainPass,
        base_cost_bps: 300,
        winter_penalty_bps: 200,
    })
    .unwrap();
    topo.add_edge(TopologyEdge {
        from: SettlementId(2),
        to: SettlementId(3),
        kind: EdgeKind::MountainPass,
        base_cost_bps: 300,
        winter_penalty_bps: 200,
    })
    .unwrap();
    let mut stock = BTreeMap::new();
    stock.insert((1, StrategicGood::Grain), 100);
    stock.insert((1, StrategicGood::Timber), 200);
    let reqs = vec![
        RouteRequest {
            id: 1,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Grain,
            requested_qty: 40,
            priority_tier: 1,
        },
        RouteRequest {
            id: 2,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Timber,
            requested_qty: 200,
            priority_tier: 3,
        },
    ];
    let winter = allocate_three_tier(&topo, true, &reqs, &stock);
    assert_eq!(winter.allocated[&1], 40);
    assert_eq!(winter.residual_edge_caps[&(1, 2)], 0);
    assert_eq!(winter.residual_edge_caps[&(2, 3)], 0);
    assert_eq!(winter.allocated.get(&2).copied().unwrap_or(0), 0);

    // Partial residual: Tier 1 consumes 25 -> Tier 3 may ship at most 15!
    let reqs_partial = vec![
        RouteRequest {
            id: 1,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Grain,
            requested_qty: 25,
            priority_tier: 1,
        },
        RouteRequest {
            id: 2,
            from_polity: 1,
            to_polity: 3,
            from_site: 1,
            to_site: 3,
            good: StrategicGood::Timber,
            requested_qty: 200,
            priority_tier: 3,
        },
    ];
    let partial = allocate_three_tier(&topo, true, &reqs_partial, &stock);
    assert_eq!(partial.allocated[&1], 25);
    assert_eq!(partial.allocated[&2], 15);
    assert_eq!(partial.residual_edge_caps[&(1, 2)], 0);
    assert_eq!(partial.residual_edge_caps[&(2, 3)], 0);
}

#[test]
fn partial_insolvency_caps_demand_without_leaking_stock_to_solvent_peer() {
    let mut w = StrategyWorldV2::create(600_041).unwrap();
    for p in w.polities.values_mut() {
        p.ai_enabled = false;
    }
    w.polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 250;
    // Polity 1 has only 40 coins (enough for 1 Copper after tariff/subvention); Polity 3 has 10,000.
    w.polities.get_mut(&1).unwrap().treasury = 40;
    w.polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .tariff_bps = 3500;
    w.polities.get_mut(&3).unwrap().treasury = 10_000;

    w.apply_command_as(
        1,
        CausalCommand::EstablishTradeRoute {
            peer_polity: 2,
            good: StrategicGood::Copper,
        },
    )
    .unwrap();
    w.apply_command_as(
        3,
        CausalCommand::EstablishTradeRoute {
            peer_polity: 2,
            good: StrategicGood::Copper,
        },
    )
    .unwrap();
    // Crank route volumes to match challenger reproducer.
    for r in &mut w.trade_routes {
        r.volume = 250;
    }
    let r_tight = w.trade_routes[0].id;
    let r_solvent = w.trade_routes[1].id;

    // Baseline with P1 bankrupt (0 coins) measures exact corridor cap to P3.
    let mut w_zero = StrategyWorldV2::create(600_041).unwrap();
    for p in w_zero.polities.values_mut() {
        p.ai_enabled = false;
    }
    w_zero
        .polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 250;
    w_zero.polities.get_mut(&1).unwrap().treasury = 0;
    w_zero
        .polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .tariff_bps = 3500;
    w_zero.polities.get_mut(&3).unwrap().treasury = 10_000;
    w_zero
        .apply_command_as(
            1,
            CausalCommand::EstablishTradeRoute {
                peer_polity: 2,
                good: StrategicGood::Copper,
            },
        )
        .unwrap();
    w_zero
        .apply_command_as(
            3,
            CausalCommand::EstablishTradeRoute {
                peer_polity: 2,
                good: StrategicGood::Copper,
            },
        )
        .unwrap();
    for r in &mut w_zero.trade_routes {
        r.volume = 250;
    }
    let r_solvent_zero = w_zero.trade_routes[1].id;
    assert_eq!(w_zero.step_quarter().unwrap(), (0, 0));
    let baseline_solvent = w_zero
        .last_shipments
        .get(&r_solvent_zero)
        .map(|s| s.sent)
        .unwrap_or(0);

    assert_eq!(w.step_quarter().unwrap(), (0, 0));
    let tight_sent = w.last_shipments.get(&r_tight).map(|s| s.sent).unwrap_or(0);
    let solvent_sent = w
        .last_shipments
        .get(&r_solvent)
        .map(|s| s.sent)
        .unwrap_or(0);
    assert_eq!(
        tight_sent, 1,
        "tight buyer with 40 coins at net price 29 must reserve and buy exactly 1 unit"
    );
    assert_ne!(w.contracts[&r_tight].state, TallyState::Defaulted);
    assert!(
        solvent_sent >= baseline_solvent - tight_sent,
        "solvent buyer lost capacity beyond tight buyer's affordable shipment: got {solvent_sent}, baseline {baseline_solvent}, tight {tight_sent}"
    );
    assert_eq!(
        w.polities[&2].market.goods[&StrategicGood::Copper].stock,
        250 - tight_sent - solvent_sent
    );

    // Stock-bound case (100 Copper <= corridor cap): P1 buys 1, P3 buys all remaining 99.
    let mut w_cap = StrategyWorldV2::create(600_041).unwrap();
    for p in w_cap.polities.values_mut() {
        p.ai_enabled = false;
    }
    w_cap
        .polities
        .get_mut(&2)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .stock = 100;
    w_cap.polities.get_mut(&1).unwrap().treasury = 40;
    w_cap
        .polities
        .get_mut(&1)
        .unwrap()
        .market
        .goods
        .get_mut(&StrategicGood::Copper)
        .unwrap()
        .tariff_bps = 3500;
    w_cap.polities.get_mut(&3).unwrap().treasury = 10_000;
    w_cap
        .apply_command_as(
            1,
            CausalCommand::EstablishTradeRoute {
                peer_polity: 2,
                good: StrategicGood::Copper,
            },
        )
        .unwrap();
    w_cap
        .apply_command_as(
            3,
            CausalCommand::EstablishTradeRoute {
                peer_polity: 2,
                good: StrategicGood::Copper,
            },
        )
        .unwrap();
    for r in &mut w_cap.trade_routes {
        r.volume = 100;
    }
    assert_eq!(w_cap.step_quarter().unwrap(), (0, 0));
    let cap_tight = w_cap
        .last_shipments
        .get(&w_cap.trade_routes[0].id)
        .map(|s| s.sent)
        .unwrap_or(0);
    let cap_solvent = w_cap
        .last_shipments
        .get(&w_cap.trade_routes[1].id)
        .map(|s| s.sent)
        .unwrap_or(0);
    assert_eq!(
        w_cap.polities[&2].market.goods[&StrategicGood::Copper].stock,
        0
    );
    assert!(cap_tight <= 1, "tight buyer got {cap_tight}");
    assert!(cap_solvent >= 99, "solvent buyer got {cap_solvent}");
    assert_eq!(cap_tight + cap_solvent, 100);
}

#[test]
fn dual_tally_rejects_forged_zero_hashes_and_mcf_handles_extreme_cost_and_neg_cycle() {
    use civ_gameplay_proto::river_compact::{mcf_ssp_johnson_checked, topology_has_river_crossing};

    // 1. Negative contracted_qty hashes clamped 0 consistently.
    let c_neg = DualTallyContract::new(ContractTerms {
        id: 10,
        from_polity: 1,
        to_polity: 2,
        from_site: 1,
        to_site: 2,
        good: StrategicGood::Grain,
        contracted_qty: -5,
        unit_price: 20,
        issued_q: 1,
        due_q: 2,
        priority_tier: 1,
    });
    assert_eq!(c_neg.contracted_qty, 0);
    assert_eq!(c_neg.left_tally_hash, c_neg.expected_tally_hash());
    assert!(!c_neg.is_verified_delivery());

    // 2. Forged matching 0==0 hashes + mismatched from_polity + delivered > contracted rejected.
    let mut forged = DualTallyContract::new(ContractTerms {
        id: 11,
        from_polity: 1,
        to_polity: 2,
        from_site: 1,
        to_site: 2,
        good: StrategicGood::Timber,
        contracted_qty: 10,
        unit_price: 20,
        issued_q: 1,
        due_q: 2,
        priority_tier: 3,
    });
    forged.transition_to(TallyState::Sent).unwrap();
    forged.transition_to(TallyState::Countersigned).unwrap();
    forged.transition_to(TallyState::AwaitingLoad).unwrap();
    forged.transition_to(TallyState::InTransit).unwrap();
    forged.delivered_qty = 100;
    forged.left_tally_hash = 0;
    forged.right_tally_hash = 0;
    forged.from_polity = 999;
    forged.transition_to(TallyState::Completed).unwrap();
    assert!(!forged.is_verified_delivery());

    // 3. mcf_ssp_johnson_checked handles extreme i64::MAX/4 cost without INF collision.
    let hi_cost = i64::MAX / 4;
    let hi = mcf_ssp_johnson_checked(
        2,
        &[FlowEdge {
            from: 0,
            to: 1,
            cap: 5,
            cost: hi_cost,
        }],
        0,
        1,
        5,
    )
    .expect("extreme positive cost must succeed");
    assert_eq!(hi.total_flow, 5);

    // 4. Negative-cost cycle is explicitly rejected.
    let neg_cyc = mcf_ssp_johnson_checked(
        3,
        &[
            FlowEdge {
                from: 0,
                to: 1,
                cap: 5,
                cost: 1,
            },
            FlowEdge {
                from: 1,
                to: 2,
                cap: 5,
                cost: -5,
            },
            FlowEdge {
                from: 2,
                to: 1,
                cap: 5,
                cost: 1,
            },
        ],
        0,
        2,
        5,
    );
    assert!(neg_cyc.is_err());

    // 5. topology_has_river_crossing is symmetric (undirected BFS).
    let mut asym = GovernanceTopology::new();
    for s in [1u64, 2, 3] {
        asym.add_node(SettlementId(s)).unwrap();
    }
    asym.add_edge(TopologyEdge {
        from: SettlementId(1),
        to: SettlementId(2),
        kind: EdgeKind::RiverDownstream,
        base_cost_bps: 100,
        winter_penalty_bps: 0,
    })
    .unwrap();
    asym.add_edge(TopologyEdge {
        from: SettlementId(2),
        to: SettlementId(3),
        kind: EdgeKind::OverlandTrack,
        base_cost_bps: 100,
        winter_penalty_bps: 0,
    })
    .unwrap();
    assert!(topology_has_river_crossing(&asym, 1, 3));
    assert!(topology_has_river_crossing(&asym, 3, 1));
}

#[test]
fn dual_tally_rejects_every_tampered_field_and_invalid_lost_qty() {
    let make_valid = || {
        let mut c = DualTallyContract::new(ContractTerms {
            id: 77,
            from_polity: 2,
            to_polity: 1,
            from_site: 113,
            to_site: 101,
            good: StrategicGood::Timber,
            contracted_qty: 20,
            unit_price: 35,
            issued_q: 3,
            due_q: 5,
            priority_tier: 2,
        });
        c.transition_to(TallyState::Sent).unwrap();
        c.transition_to(TallyState::Countersigned).unwrap();
        c.transition_to(TallyState::AwaitingLoad).unwrap();
        c.transition_to(TallyState::InTransit).unwrap();
        c.delivered_qty = 15;
        c.lost_qty = 5;
        c.transition_to(TallyState::Completed).unwrap();
        assert!(c.is_verified_delivery());
        c
    };

    let mut c = make_valid();
    c.unit_price += 1;
    assert!(!c.is_verified_delivery(), "tampered unit_price must fail");

    let mut c = make_valid();
    c.due_q += 1;
    assert!(!c.is_verified_delivery(), "tampered due_q must fail");

    let mut c = make_valid();
    c.from_site = 999;
    assert!(!c.is_verified_delivery(), "tampered from_site must fail");

    let mut c = make_valid();
    c.to_site = 999;
    assert!(!c.is_verified_delivery(), "tampered to_site must fail");

    let mut c = make_valid();
    c.priority_tier = 1;
    assert!(
        !c.is_verified_delivery(),
        "tampered priority_tier must fail"
    );

    let mut c = make_valid();
    c.issued_q += 1;
    assert!(!c.is_verified_delivery(), "tampered issued_q must fail");

    let mut c = make_valid();
    c.id += 1;
    assert!(!c.is_verified_delivery(), "tampered id must fail");

    let mut c = make_valid();
    c.good = StrategicGood::Copper;
    assert!(!c.is_verified_delivery(), "tampered good must fail");

    let mut c = make_valid();
    c.contracted_qty = 25;
    assert!(
        !c.is_verified_delivery(),
        "tampered contracted_qty must fail"
    );

    let mut c = make_valid();
    c.lost_qty = 6; // 15 + 6 = 21 > 20
    assert!(
        !c.is_verified_delivery(),
        "delivered_qty + lost_qty > contracted_qty must fail"
    );

    let mut c = make_valid();
    c.lost_qty = -1;
    assert!(!c.is_verified_delivery(), "negative lost_qty must fail");

    let mut c = make_valid();
    c.lost_qty = i64::MAX; // checked_add overflow
    assert!(
        !c.is_verified_delivery(),
        "delivered_qty + lost_qty overflow must fail"
    );
}

#[test]
fn priority_tier_zero_is_handled_as_tier_one() {
    let mut topo = GovernanceTopology::new();
    for s in [1u64, 2] {
        topo.add_node(SettlementId(s)).unwrap();
    }
    topo.add_edge(TopologyEdge {
        from: SettlementId(1),
        to: SettlementId(2),
        kind: EdgeKind::RiverDownstream,
        base_cost_bps: 100,
        winter_penalty_bps: 0,
    })
    .unwrap();
    let mut stock = BTreeMap::new();
    stock.insert((1, StrategicGood::Grain), 50);
    let reqs = vec![RouteRequest {
        id: 1,
        from_polity: 1,
        to_polity: 2,
        from_site: 1,
        to_site: 2,
        good: StrategicGood::Grain,
        requested_qty: 30,
        priority_tier: 0,
    }];
    let res = allocate_three_tier(&topo, false, &reqs, &stock);
    assert_eq!(res.allocated.get(&1).copied().unwrap_or(0), 30);
}

#[test]
fn topology_has_river_crossing_is_symmetric_across_all_64_node_pairs() {
    use civ_gameplay_proto::river_compact::topology_has_river_crossing;

    let w = StrategyWorldV2::create(600_079).expect("world");
    let sites: Vec<u64> = w.map.nodes.keys().map(|s| s.0).collect();
    assert_eq!(
        topology_has_river_crossing(&w.map.topology, 112, 151),
        topology_has_river_crossing(&w.map.topology, 151, 112),
        "(112, 151) must be symmetric"
    );
    for i in 0..sites.len() {
        for j in (i + 1)..sites.len() {
            let a = sites[i];
            let b = sites[j];
            assert_eq!(
                topology_has_river_crossing(&w.map.topology, a, b),
                topology_has_river_crossing(&w.map.topology, b, a),
                "asymmetric river crossing for ({a}, {b})"
            );
        }
    }
}
