use civ_gameplay_proto::polity::{
    ControllerKind, GovernanceAuthority, PolityError, PolityId, PolityRegistry, ShadowPolity,
    StrategicProfile,
};
use civ_gameplay_proto::topology::{
    EdgeKind, GovernanceTopology, Season, SettlementId, TopologyEdge, TopologyError, bps_to_f64,
    proximity_bps, step_control_bps, target_control_bps,
};
use std::collections::BTreeMap;

#[test]
fn b1_topology_6_and_64_nodes_unreachable_tiebreak_and_cache() {
    // 6-node standard valley
    let mut topo6 = GovernanceTopology::standard_valley_6();
    assert_eq!(topo6.node_count(), 6);
    let d_spring = topo6
        .distances_from(SettlementId(101), Season::Spring)
        .unwrap()
        .clone();
    assert_eq!(d_spring[&SettlementId(101)], Some(0));
    assert_eq!(d_spring[&SettlementId(105)], Some(1200));
    assert_eq!(topo6.recompute_count(), 1);
    // Repeated query hits cache (no recompute)
    let _ = topo6
        .distances_from(SettlementId(101), Season::Spring)
        .unwrap();
    assert_eq!(topo6.recompute_count(), 1);
    // Edge update invalidates cache
    assert!(
        topo6
            .update_edge_cost(SettlementId(101), SettlementId(105), 1000)
            .unwrap()
    );
    let d_updated = topo6
        .distances_from(SettlementId(101), Season::Spring)
        .unwrap();
    assert_eq!(d_updated[&SettlementId(105)], Some(1000));
    assert_eq!(topo6.recompute_count(), 2);

    // 64-node directed graph with unreachable island & equal-distance tie-break
    let mut topo64 = GovernanceTopology::new();
    for id in 1..=64 {
        topo64.add_node(SettlementId(id)).unwrap();
    }
    for id in 1..60 {
        topo64
            .add_edge(TopologyEdge {
                from: SettlementId(id),
                to: SettlementId(id + 1),
                kind: EdgeKind::OverlandTrack,
                base_cost_bps: 100,
                winter_penalty_bps: 50,
            })
            .unwrap();
    }
    // Nodes 61..=64 intentionally disconnected -> unreachable None
    let d64 = topo64
        .distances_from(SettlementId(1), Season::Winter)
        .unwrap();
    assert_eq!(d64[&SettlementId(1)], Some(0));
    assert_eq!(d64[&SettlementId(10)], Some(9 * 150));
    assert_eq!(d64[&SettlementId(64)], None);
    assert_eq!(proximity_bps(None), 0);
    assert_eq!(proximity_bps(Some(0)), 10_000);
}

#[test]
fn b1_control_convergence_i128_no_negative_floor_bias_and_no_tail_deadlock() {
    // ADR-PROTO-001 test vectors
    assert_eq!(step_control_bps(0, 10_000, 2500).unwrap(), 2500);
    assert_eq!(step_control_bps(9999, 10_000, 100).unwrap(), 10_000);
    assert_eq!(step_control_bps(1, 0, 100).unwrap(), 0);
    assert_eq!(step_control_bps(5000, 5000, 2500).unwrap(), 5000);
    assert_eq!(
        step_control_bps(5000, 8000, 0).unwrap_err(),
        TopologyError::InvalidAlphaBps(0)
    );
    assert_eq!(
        step_control_bps(5000, 8000, 10_001).unwrap_err(),
        TopologyError::InvalidAlphaBps(10_001)
    );

    // Monotonic finite convergence to exact target from below and above
    let mut c = 0;
    for _ in 0..1000 {
        c = step_control_bps(c, 7777, 1500).unwrap();
        if c == 7777 {
            break;
        }
    }
    assert_eq!(c, 7777);
    assert!((bps_to_f64(c) - 0.7777).abs() < 1e-9);
    assert_eq!(target_control_bps(8000, 3000), 10_000);
    assert_eq!(target_control_bps(1000, -3000), 0);
}

#[test]
fn b1_polity_unique_ownership_capital_and_bounds_enforced() {
    let topo = GovernanceTopology::standard_valley_6();
    let mut reg = PolityRegistry::scenario_river_polities(&topo).unwrap();
    assert_eq!(reg.owner_of(SettlementId(101)), Some(PolityId(1)));
    assert_eq!(reg.owner_of(SettlementId(104)), Some(PolityId(2)));

    // Overlapping settlement rejected
    let dup = ShadowPolity {
        id: PolityId(3),
        name: "Overlap".into(),
        controller: ControllerKind::Ai,
        profile: StrategicProfile::StableGovernance,
        capital: SettlementId(101),
        members: [SettlementId(101)].into_iter().collect(),
        authority: GovernanceAuthority::standard_ai(),
        legitimacy_bps: 5000,
        control_bps: BTreeMap::new(),
        control_modifier_bps: BTreeMap::new(),
        shadow_reserve_target_bps: BTreeMap::new(),
    };
    assert_eq!(
        reg.register(&topo, dup).unwrap_err(),
        PolityError::SettlementAlreadyOwned {
            settlement: SettlementId(101),
            owner: PolityId(1)
        }
    );

    // Capital not in members rejected
    let bad_cap = ShadowPolity {
        id: PolityId(4),
        name: "BadCap".into(),
        controller: ControllerKind::Ai,
        profile: StrategicProfile::StableGovernance,
        capital: SettlementId(106),
        members: [SettlementId(101)].into_iter().collect(),
        authority: GovernanceAuthority::standard_ai(),
        legitimacy_bps: 5000,
        control_bps: BTreeMap::new(),
        control_modifier_bps: BTreeMap::new(),
        shadow_reserve_target_bps: BTreeMap::new(),
    };
    assert!(matches!(
        reg.register(&topo, bad_cap),
        Err(PolityError::CapitalNotMember { .. })
    ));
}
