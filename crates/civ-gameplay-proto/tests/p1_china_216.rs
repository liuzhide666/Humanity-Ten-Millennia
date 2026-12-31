//! Phase 1 verification suite: China 216-node topology, river diversions, 10 goods,
//! 20-bucket demography, conserved tax leak, Shangji integer factor graph, and binary bridge codec.

use civ_gameplay_proto::china_goods::{ChinaGood, ChinaGoodsLedger};
use civ_gameplay_proto::china_topo_216::{
    AGE_BUCKET_COUNT, ChinaNodeState, ChinaTopology216, CoarseAgeBuckets, MAX_CHINA_POLITIES,
    MAX_CHINA_SIM_NODES, MAX_CORE_CHARS_PER_POLITY, SchoolV4, StratumV4, V4AtomicOp,
    encode_china_dirty_delta, encode_china_nodes_binary, shangji_factor_graph_suspicion,
    split_tax_conserved,
};
use civ_gameplay_proto::generated_china_216::{
    CHINA_216_EDGE_COUNT, CHINA_216_NODE_COUNT, RiverDiversionState,
};
use std::collections::BTreeSet;

#[test]
fn china_216_topology_is_connected_and_deterministic() {
    assert_eq!(CHINA_216_NODE_COUNT, 216);
    const { assert!(CHINA_216_NODE_COUNT <= MAX_CHINA_SIM_NODES) };
    assert!(ChinaTopology216::initial_polities().len() <= MAX_CHINA_POLITIES);
    assert_eq!(ChinaTopology216::regions().len(), 13);
    assert_eq!(CHINA_216_EDGE_COUNT, 358);

    let mut topo = ChinaTopology216::default();
    assert!(topo.is_connected(), "baseline 216 graph must be connected");

    // Verify all 10 Chinese goods are present and Coal/Oil are absent.
    assert_eq!(ChinaGood::ALL.len(), 10);
    assert!(ChinaGood::from_code("coal").is_none());
    assert!(ChinaGood::from_code("oil").is_none());

    // Deterministic Yellow River diversions maintain full graph connectivity.
    assert!(topo.set_diversion(RiverDiversionState::Suxukou602Bce));
    assert!(topo.is_connected());
    assert!(topo.set_diversion(RiverDiversionState::Huzi132Bce));
    assert!(topo.is_connected());
    assert!(topo.set_diversion(RiverDiversionState::Baseline));

    // Shortest path & EU5-style river/road control propagation determinism.
    let (cost_a, path_a) = topo
        .shortest_path_cost(1001, 1050)
        .expect("path 1001->1050");
    let (cost_b, path_b) = topo.shortest_path_cost(1001, 1050).expect("repeat path");
    assert_eq!(cost_a, cost_b);
    assert_eq!(path_a, path_b);
    assert!(path_a.len() >= 2);

    let ctrl_a = topo.control_from_capital(1001, 0);
    let ctrl_b = topo.control_from_capital(1001, 500);
    assert_eq!(ctrl_a.len(), 216);
    assert_eq!(ctrl_a[&1001], 10_000);
    let sum_a: i64 = ctrl_a.values().sum();
    let sum_b: i64 = ctrl_b.values().sum();
    assert!(
        sum_b >= sum_a,
        "road bonus must not decrease aggregate control"
    );

    // Bounded enums & caps.
    assert_eq!(StratumV4::ALL.len(), 5);
    assert_eq!(SchoolV4::ALL.len(), 6);
    assert_eq!(MAX_CORE_CHARS_PER_POLITY, 8);
    assert_eq!(V4AtomicOp::RiverDiversionOp as u8, 48);
}

#[test]
fn china_goods_transfer_conserves_units_and_prevents_overdraft() {
    let mut a = ChinaGoodsLedger::default();
    let mut b = ChinaGoodsLedger::default();
    a.try_apply(ChinaGood::CopperTin, 500).unwrap();
    let (delivered, loss) =
        ChinaGoodsLedger::transfer_conserved(&mut a, &mut b, ChinaGood::CopperTin, 200, 150)
            .unwrap();
    assert_eq!(delivered + loss, 200);
    assert_eq!(a.get(ChinaGood::CopperTin), 300);
    assert_eq!(b.get(ChinaGood::CopperTin), delivered);
    assert!(
        ChinaGoodsLedger::transfer_conserved(&mut a, &mut b, ChinaGood::CopperTin, 400, 0).is_err()
    );
    assert_eq!(a.get(ChinaGood::CopperTin), 300);
    assert_eq!(b.get(ChinaGood::CopperTin), delivered);
}

#[test]
fn coarse_20_bucket_demography_ages_and_conserves_population() {
    assert_eq!(AGE_BUCKET_COUNT, 20);
    let mut pop = CoarseAgeBuckets::new_seeded(1_000);
    assert_eq!(pop.total(), 1_000);
    let before = pop.total();
    let (births, deaths) = pop.step_quarter(10_000, 0);
    assert_eq!(pop.total(), before + births - deaths);

    let mut famine = CoarseAgeBuckets::new_seeded(1_000);
    let (fb, fd) = famine.step_quarter(4_000, 0);
    assert!(fd >= deaths, "famine mortality must be >= baseline");
    assert!(fb <= births, "famine births must be <= baseline");
    assert_eq!(famine.total(), 1_000 + fb - fd);

    let removed = famine.apply_loss(250);
    assert_eq!(removed, 250);
    assert_eq!(famine.total(), 1_000 + fb - fd - 250);
}

#[test]
fn conserved_tax_split_and_shangji_factor_graph_invariants() {
    for surplus in [0_i64, 1, 99, 10_000, 1_234_567] {
        for ctrl in [0_i64, 2_500, 5_000, 7_777, 10_000] {
            let (tax, leak) = split_tax_conserved(surplus, ctrl);
            assert_eq!(tax + leak, surplus);
            assert!(tax >= 0 && leak >= 0);
        }
    }

    let clean = shangji_factor_graph_suspicion(0, 0, 0, 0, 0);
    let fraud = shangji_factor_graph_suspicion(4_000, 3_500, 2_000, 3_000, 2_500);
    assert!(fraud > clean && fraud <= 10_000);
    // Symmetric sign invariance on physical residuals.
    assert_eq!(
        shangji_factor_graph_suspicion(-2_000, 1_000, -500, 800, -300),
        shangji_factor_graph_suspicion(2_000, -1_000, 500, -800, 300)
    );
}

#[test]
fn binary_bridge_codec_and_dirty_delta_roundtrip() {
    let mut nodes: Vec<ChinaNodeState> = ChinaTopology216::nodes()
        .iter()
        .map(|d| ChinaNodeState {
            id: d.id,
            polity_id: d.initial_polity_id,
            age: CoarseAgeBuckets::new_seeded(400),
            grain_g: 22_000_000,
            granary_cap_g: 30_000_000,
            soil_bps: 7_500,
            salinity_bps: 800,
            control_bps: 8_200,
            magnate_leak_g: 0,
            treasury_coin: 1_000,
            declared_grain_g: 22_000_000,
            declared_pop: 400,
            goods: ChinaGoodsLedger::default(),
        })
        .collect();
    let full = encode_china_nodes_binary(&nodes);
    assert_eq!(&full[0..8], b"HTMV4BIN");
    assert_eq!(full.len(), 16 + 216 * 32);

    let prev = nodes.clone();
    assert_eq!(encode_china_dirty_delta(&nodes, &prev).len(), 16);

    nodes[3].grain_g += 500;
    nodes[42].treasury_coin -= 120;
    let delta = encode_china_dirty_delta(&nodes, &prev);
    assert_eq!(delta.len(), 16 + 2 * 32);

    let unique_ids: BTreeSet<u64> = nodes.iter().map(|n| n.id).collect();
    assert_eq!(unique_ids.len(), 216);
}
