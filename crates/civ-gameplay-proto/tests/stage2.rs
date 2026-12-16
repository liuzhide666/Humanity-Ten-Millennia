use civ_gameplay_proto::ledger::*;
#[test]
fn extrema() {
    let f = |delta| CausalFactor {
        label: "g".into(),
        delta,
        evidence_kind: "DIRECT_LEDGER_COMPONENT".into(),
    };
    assert_eq!(top_three_causes(vec![f(1), f(i64::MIN)])[0].delta, i64::MIN);
}
#[test]
fn budget() {
    let raw: Vec<_> = (0..4000)
        .rev()
        .map(|q| LedgerPoint {
            quarter: q,
            value: q as i64,
            is_crisis_event: q % 2 == 0,
            is_policy_event: false,
        })
        .collect();
    for b in [1, 2, 3, 200] {
        let d = lttb_with_mandatory_pins(&raw, b);
        assert_eq!(d.len(), b);
        assert_eq!(d[0].quarter, 0);
        if b > 1 {
            assert_eq!(d.last().unwrap().quarter, 3999)
        }
    }
}
#[test]
fn cli() {
    assert!(std::path::Path::new("src/bin/civ-proto-sim.rs").exists())
}
