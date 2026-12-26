//! B5: Full Lossless Quarterly Ledger, LTTB Downsampling with Mandatory Extrema
//! & Event Pins (`M1-S08`), and Top-3 Evidence-Based Causal Attribution.

use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct LedgerPoint {
    pub quarter: u64,
    pub value: i64,
    pub is_crisis_event: bool,
    pub is_policy_event: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CausalFactor {
    pub label: String,
    pub delta: i64,
    /// `"DIRECT_LEDGER_COMPONENT"` or `"CORRELATED_OBSERVATION"` (never fabricated).
    pub evidence_kind: String,
}

/// Top-3 causal breakdown sorted by absolute magnitude; labels non-decomposable
/// signals explicitly as `"CORRELATED_OBSERVATION"`.
#[must_use]
pub fn top_three_causes(mut factors: Vec<CausalFactor>) -> Vec<CausalFactor> {
    factors.sort_by(|a, b| {
        b.delta
            .unsigned_abs()
            .cmp(&a.delta.unsigned_abs())
            .then_with(|| a.label.cmp(&b.label))
    });
    factors.truncate(3);
    factors
}

/// Largest-Triangle-Three-Buckets (LTTB) display downsampler augmented with
/// mandatory preserved indices (`M1-S08`):
/// - Where the budget permits, preserves first and last points.
/// - Where the budget permits, preserves global minimum (famine trough) and global maximum (peak).
/// - Where the budget permits, preserves crisis and policy event points.
/// - Raw series is never mutated or discarded.
#[must_use]
pub fn lttb_with_mandatory_pins(series: &[LedgerPoint], budget: usize) -> Vec<LedgerPoint> {
    if series.is_empty() || budget == 0 {
        return Vec::new();
    }
    // Conflicting samples: show the low value, union alerts, retain raw history separately.
    let mut sorted = series.to_vec();
    sorted.sort_by_key(|p| (p.quarter, p.value));
    sorted.dedup_by(|a, b| {
        if a.quarter != b.quarter {
            return false;
        }
        b.is_policy_event |= a.is_policy_event;
        b.is_crisis_event |= a.is_crisis_event;
        true
    });
    let series = &sorted[..];
    if series.len() <= budget {
        return series.to_vec();
    }

    let n = series.len();
    let mut mandatory = BTreeSet::new();
    mandatory.insert(0usize);
    mandatory.insert(n - 1);

    let mut min_idx = 0usize;
    let mut max_idx = 0usize;
    for (i, pt) in series.iter().enumerate() {
        if pt.value < series[min_idx].value {
            min_idx = i;
        }
        if pt.value > series[max_idx].value {
            max_idx = i;
        }
        if pt.is_crisis_event || pt.is_policy_event {
            mandatory.insert(i);
        }
    }
    mandatory.insert(min_idx);
    mandatory.insert(max_idx);

    // Run standard LTTB to fill remaining display budget smoothly.
    let mut selected = BTreeSet::new();
    for idx in [0, n - 1, min_idx, max_idx].into_iter().chain(mandatory) {
        if selected.len() == budget {
            break;
        }
        selected.insert(idx);
    }
    if selected.len() < budget {
        let lttb_target = budget;
        let bucket_size = ((n - 2) as f64) / ((lttb_target - 2) as f64);
        let mut a = 0usize;

        for i in 0..(lttb_target - 2) {
            let range_start = ((i as f64) * bucket_size).floor() as usize + 1;
            let range_end = ((((i + 1) as f64) * bucket_size).floor() as usize + 1).min(n - 1);

            let next_start = ((((i + 1) as f64) * bucket_size).floor() as usize + 1).min(n - 1);
            let next_end = ((((i + 2) as f64) * bucket_size).floor() as usize + 1).min(n);

            let (avg_x, avg_y) = if next_start < next_end {
                let count = (next_end - next_start) as f64;
                let sx: f64 = series[next_start..next_end]
                    .iter()
                    .map(|p| p.quarter as f64)
                    .sum();
                let sy: f64 = series[next_start..next_end]
                    .iter()
                    .map(|p| p.value as f64)
                    .sum();
                (sx / count, sy / count)
            } else {
                (series[n - 1].quarter as f64, series[n - 1].value as f64)
            };

            let ax = series[a].quarter as f64;
            let ay = series[a].value as f64;
            let mut best_idx = range_start;
            let mut best_area = -1.0_f64;

            for (idx, pt) in series.iter().enumerate().take(range_end).skip(range_start) {
                let bx = pt.quarter as f64;
                let by = pt.value as f64;
                let area = ((ax - avg_x) * (by - ay) - (ax - bx) * (avg_y - ay)).abs() * 0.5;
                if area > best_area {
                    best_area = area;
                    best_idx = idx;
                }
            }
            if selected.len() < budget {
                selected.insert(best_idx);
            }
            a = best_idx;
        }
    }

    selected.into_iter().map(|i| series[i].clone()).collect()
}
