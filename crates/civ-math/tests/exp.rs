#[test]
fn reserve_market_residue_matches_measured_fma_reference() {
    for (argument, answer) in [
        (0x3fcd1103acf8df7a, 0x3ff414340949ab1a),
        (0xbfcd198f71de4667, 0x3fe97e23a2fd35d5),
    ] {
        assert_eq!(civ_math::exp(f64::from_bits(argument)).to_bits(), answer);
    }
}

#[test]
fn exp_handles_zeros_and_extreme_values() {
    assert_eq!(civ_math::exp(0.0), 1.0);
    assert_eq!(civ_math::exp(-0.0), 1.0);
    assert_eq!(civ_math::exp(-1024.0), 0.0);
    assert_eq!(civ_math::exp(1024.0), f64::INFINITY);
    assert_eq!(civ_math::exp(f64::NEG_INFINITY), 0.0);
    assert_eq!(civ_math::exp(f64::INFINITY), f64::INFINITY);
    assert!(civ_math::exp(f64::NAN).is_nan());
}
