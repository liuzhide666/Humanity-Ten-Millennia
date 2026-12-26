use civ_math::log1p;

#[test]
fn repeats_the_first_state_differences_without_a_platform_log_call() {
    for (input, expected) in [
        (0x400c519a57707456, 0x3ff834cf314b2f16),
        (0x3fd636c00bfa3620, 0x3fd31194541070f4),
        (0x3fb40b4556c25f30, 0x3fb34c4ba11a14fc),
    ] {
        assert_eq!(log1p(f64::from_bits(input)).to_bits(), expected);
    }
}

#[test]
fn handles_signed_zero_subnormal_and_domain_boundaries() {
    for bits in [0, 1, 0x8000_0000_0000_0000, 0x8000_0000_0000_0001] {
        assert_eq!(log1p(f64::from_bits(bits)).to_bits(), bits);
    }
    assert_eq!(log1p(-1.0), f64::NEG_INFINITY);
    assert!(log1p(f64::NEG_INFINITY).is_nan());
    assert!(log1p(-1.0000000000000002).is_nan());
    assert!(log1p(f64::NAN).is_nan());
    assert_eq!(log1p(f64::INFINITY), f64::INFINITY);
}
