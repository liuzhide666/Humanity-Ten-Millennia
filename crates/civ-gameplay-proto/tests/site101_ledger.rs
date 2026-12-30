//! Rust regression mirror of `HTM_V3.2_River_Compact_Evidence.zip:verify.py`:
//! 12 seeds (`600001..=600012`) × 4 routes × 25 quarters (`Q0..=Q24`).
//!
//! Asserts:
//! - Byte-identical dual run (`state_digest_v2`, `grain_stock_g`, `food_book`).
//! - Q11 crossover: Route 1 (granary) overtakes Route 2 (rotation+hearing) on all 12 seeds.
//! - Zero unmet shortfall across all 12 seeds × 4 routes × 25 quarters.
//! - Zero unattributed `pre`/`post` cross-season gaps and `phase_residual_g() == 0`
//!   across ALL 64 settlements (eliminating the legacy 112 × `+992,000 g` phantom aid gap).
//! - R2 == R3 parity on Site 101 grain stock.

use civ_gameplay_proto::causal_world::{CausalCommand, StrategyWorldV2};
use std::collections::BTreeMap;

fn begin(site: u64, kind: u8) -> CausalCommand {
    CausalCommand::BeginWork {
        settlement_id: site,
        kind,
        peer: 0,
    }
}

#[derive(Debug, PartialEq, Eq)]
struct RouteRow {
    digest: String,
    site101_stock: i64,
    stocks: BTreeMap<u64, i64>,
    ends: BTreeMap<u64, i64>,
    unmet_101: i64,
}

fn run_route(seed: u64, route: usize) -> Vec<RouteRow> {
    let mut w = StrategyWorldV2::create(seed).expect("create world");
    let mut out = Vec::with_capacity(25);
    let mut prev_stocks: BTreeMap<u64, i64> = BTreeMap::new();
    for q in 0..25usize {
        if q > 0 {
            let (pop_err, grain_err) = w.step_quarter().expect("step_quarter");
            assert_eq!((pop_err, grain_err), (0, 0), "seed={seed} r={route} q={q}");
            assert_eq!(w.food_book.len(), 64);
            for (&sid, fb) in &w.food_book {
                assert_eq!(
                    fb.phase_residual_g(),
                    0,
                    "8-phase residual non-zero seed={seed} r={route} q={q} sid={sid}"
                );
                assert_eq!(
                    fb.opening, fb.start,
                    "opening/start mismatch seed={seed} r={route} q={q} sid={sid}"
                );
                assert_eq!(
                    fb.closing, fb.end,
                    "closing/end mismatch seed={seed} r={route} q={q} sid={sid}"
                );
                assert_eq!(
                    fb.end, w.nodes[&sid].grain_stock_g,
                    "post gap at seed={seed} r={route} q={q} sid={sid}"
                );
                if let Some(&prev_end) = prev_stocks.get(&sid) {
                    assert_eq!(
                        fb.start, prev_end,
                        "pre gap at seed={seed} r={route} q={q} sid={sid}"
                    );
                }
            }
        }
        let work_kind = match (route, q) {
            (1, 0) => Some(0),
            (1, 2) => Some(1),
            (2, 0) => Some(3),
            (2, 3) => Some(2),
            (3, 0) => Some(3),
            _ => None,
        };
        if let Some(k) = work_kind {
            w.apply_command(begin(101, k))
                .unwrap_or_else(|e| panic!("seed={seed} r={route} q={q} k={k}: {e}"));
        }
        let stocks: BTreeMap<u64, i64> = w
            .nodes
            .iter()
            .map(|(&sid, n)| (sid, n.grain_stock_g))
            .collect();
        let unmet_101 = if q > 0 {
            let b = &w.food_book[&101];
            (b.demand - b.eaten).max(0)
        } else {
            0
        };
        let ends: BTreeMap<u64, i64> = w.food_book.iter().map(|(&sid, fb)| (sid, fb.end)).collect();
        let site101_stock = w.nodes[&101].grain_stock_g;
        out.push(RouteRow {
            digest: w.state_digest_v2(),
            site101_stock,
            stocks: stocks.clone(),
            ends,
            unmet_101,
        });
        prev_stocks = stocks;
    }
    assert_eq!(w.food_book_ring.len(), 24);
    out
}

#[test]
fn site101_twelve_seeds_four_routes_zero_gaps_and_q11_crossover() {
    let mut crossovers = Vec::new();
    let mut total_shortfall: i128 = 0;

    for seed in 600_001..=600_012u64 {
        let mut series = Vec::with_capacity(4);
        for route in 0..4usize {
            let run_a = run_route(seed, route);
            let run_b = run_route(seed, route);
            assert_eq!(
                run_a, run_b,
                "non-deterministic dual run seed={seed} r={route}"
            );
            for row in &run_a {
                total_shortfall += i128::from(row.unmet_101);
            }
            series.push(run_a);
        }

        // All 4 routes share identical Q0 starting stock at Site 101.
        let q0_stock = series[0][0].site101_stock;
        assert!(series.iter().all(|s| s[0].site101_stock == q0_stock));

        // R2 == R3 parity on Site 101 grain stock across all 25 quarters.
        for q in 0..25usize {
            assert_eq!(
                series[2][q].site101_stock, series[3][q].site101_stock,
                "R2/R3 grain parity broken at seed={seed} q={q}"
            );
        }

        // Route 1 (granary) overtakes Route 2 (rotation + hearing) at Q11.
        let first_cross =
            (1..25).find(|&q| series[1][q].site101_stock > series[2][q].site101_stock);
        assert_eq!(
            first_cross,
            Some(11),
            "expected Q11 crossover for seed={seed}, got {first_cross:?}"
        );
        crossovers.push(first_cross.unwrap());
    }

    assert_eq!(total_shortfall, 0, "expected 0 unmet grain shortfall");
    assert_eq!(crossovers, vec![11; 12]);
}
