use civ_gameplay_proto::china_campaign_v4::{CHINA_BOOKMARKS, ChinaCampaignV4};
use civ_gameplay_proto::china_topo_216::V4AtomicOp;
fn start() -> ChinaCampaignV4 {
    ChinaCampaignV4::from_bookmark(CHINA_BOOKMARKS[0])
}
#[test]
fn orders_change_future_yield_but_do_not_rewrite_legacy() {
    let mut current = start();
    let mut control = current.clone();
    let mut legacy = current.clone();
    current.river_order(1, 0, 4).unwrap();
    legacy.execute_op(V4AtomicOp::CorveeDraft, 1, 0, 0).unwrap();
    for _ in 0..4 {
        current.step_river();
        control.step_river();
        legacy.step_shanhe();
    }
    assert!(current.nodes[0].grain_g < control.nodes[0].grain_g);
    assert_eq!(control.nodes[0].grain_g, legacy.nodes[0].grain_g);
    assert_eq!(current.total_grain_conservation_err_g, 0);
    assert_eq!(current.polities[&1].corvee_pool, 138);
    let mut other = start();
    other.polities.get_mut(&1).unwrap().agrarian_bps = 1139;
    let before = other.clone();
    assert!(other.river_order(1, 0, 4).is_err());
    assert_eq!(other, before);
    other.river_order(1, 0, 5).unwrap();
    other.river_order(1, 0, 4).unwrap();
}
#[test]
fn transfer_is_bilateral_guarded_and_balanced() {
    let mut w = start();
    let b = w
        .nodes
        .iter()
        .position(|n| n.polity_id == 1 && n.id != 1001)
        .unwrap();
    let foreign = w.nodes.iter().find(|n| n.polity_id != 1).unwrap().id;
    let to = w.nodes[b].id;
    let initial = w.clone();
    for t in [1001, foreign, 9999] {
        assert!(w.river_relay(1, 1001, t).is_err());
        assert_eq!(w, initial);
    }
    let before = w.total_grain_g();
    w.river_relay(1, 1001, to).unwrap();
    assert_eq!(w.nodes[0].grain_g, 21_000_000);
    assert_eq!(w.nodes[b].grain_g, 22_980_000);
    assert_eq!(w.total_grain_g() + 20_000, before);
    assert_eq!(w.polities[&1].edicts_remaining, 5);
    assert_eq!(w.polities[&1].corvee_pool, 118);
    for cause in 0..5 {
        let mut test = initial.clone();
        match cause {
            0 => test.nodes[0].grain_g = 1_000_000,
            1 => test.nodes[b].grain_g = 32_000_000,
            2 => test.polities.get_mut(&1).unwrap().edicts_remaining = 0,
            3 => test.polities.get_mut(&1).unwrap().corvee_pool = 1,
            _ => test.quarter = 24_000,
        }
        let old = test.clone();
        assert!(test.river_relay(1, 1001, to).is_err());
        assert_eq!(test, old);
    }
}
#[test]
fn all_sites_reconcile_and_shortfalls_are_real() {
    let mut w = start();
    w.nodes[0].grain_g = 0;
    for q in 1..=160 {
        w.step_river();
        assert_eq!(w.last_season.len(), 216);
        for n in &w.nodes {
            let f = &w.last_season[&n.id];
            assert_eq!(f.start + f.harvest - f.tax - f.eaten - f.spoiled, n.grain_g);
            assert!(f.eaten <= f.need);
        }
        if q == 1 {
            let f = &w.last_season[&1001];
            assert!(f.eaten < f.need);
        }
    }
}
