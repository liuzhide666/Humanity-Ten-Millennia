use civ_core::rng::{RandomStream, derive_seed, tie_key};
use civ_protocol::numeric::{canonical, decode_hex, py_hex, rounded_account};

#[test]
fn numpy_edge_cases_preserve_the_next_raw_word() {
    let mut rng = RandomStream::from_entropy(42);
    let values = rng
        .binomial_vector(&[0, 7, 7, 0], &[0.25, 0.0, 1.0, 1.0])
        .unwrap();
    assert_eq!(values, [0, 0, 7, 0]);
    assert_eq!(rng.raw(), 8_095_878_257_575_067_585);

    let mut zeros = RandomStream::from_entropy(42);
    let before = zeros.state();
    assert_eq!(
        zeros
            .binomial_vector(&[0, 7, 0], &[0.25, 0.0, 1.0])
            .unwrap(),
        [0, 0, 0]
    );
    assert_eq!(zeros.state(), before);
    assert_eq!(
        RandomStream::from_entropy(42).binomial(60, 0.5).unwrap(),
        33
    );
    assert_eq!(
        RandomStream::from_entropy(42).binomial(61, 0.5).unwrap(),
        24
    );
    assert_eq!(
        RandomStream::from_entropy(42)
            .poisson(10.0f64.next_down())
            .unwrap(),
        15
    );
    assert_eq!(RandomStream::from_entropy(42).poisson(10.0).unwrap(), 13);
}

#[test]
fn digest_domains_and_unsigned_boundaries() {
    let expected = 44_661_104_129_655_868_946_473_514_177_617_888_254u128;
    assert_eq!(derive_seed(2026120601, 2, 0, 101), expected);
    let upper = derive_seed(u64::MAX, 2, u64::MAX, u64::MAX);
    assert_ne!(upper, derive_seed(u64::MAX - 1, 2, u64::MAX, u64::MAX));
    assert_ne!(upper.to_le_bytes(), tie_key(u64::MAX, u64::MAX, u64::MAX));
}

#[test]
fn python_numeric_codec_preserves_all_finite_bits() {
    for number in [
        -0.0f64,
        0.0,
        f64::from_bits(1),
        f64::MIN_POSITIVE,
        1.0 / 3.0,
        f64::MAX,
    ] {
        assert_eq!(
            decode_hex(&py_hex(number).unwrap()).unwrap().to_bits(),
            number.to_bits()
        );
    }
    assert_eq!(py_hex(-0.0).unwrap(), "-0x0.0p+0");
    assert_eq!(rounded_account(10.5).unwrap(), 10);
    assert_eq!(rounded_account(11.5).unwrap(), 12);
    assert!(rounded_account(2.0f64.powi(63)).is_err());
    assert!(rounded_account(f64::NAN).is_err());
    assert!(decode_hex("0x1p0").is_err());
    assert_eq!(
        canonical(&serde_json::json!({"冬🙂": "\u{007f}", "a": py_hex(-0.0).unwrap()})),
        r#"{"a":"-0x0.0p+0","\u51ac\ud83d\ude42":"\u007f"}"#
    );
}

#[test]
fn invalid_arrays_are_rejected_without_advancing_shared_cache() {
    let mut generator = RandomStream::from_entropy(2026120601);
    let before = generator.state();
    assert!(generator.binomial_vector(&[10, -1], &[0.5, 0.5]).is_err());
    assert!(
        generator
            .binomial_vector(&[20, 20], &[0.5, f64::NAN])
            .is_err()
    );
    assert_eq!(generator.state(), before);
    assert!(!generator.cache().has_binomial);
}
