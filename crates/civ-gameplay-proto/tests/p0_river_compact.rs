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
