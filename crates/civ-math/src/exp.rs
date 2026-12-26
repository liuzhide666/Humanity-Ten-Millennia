// Range reduction and coefficients adapted from Arm Optimized Routines v25.01
// (Copyright Arm Limited, MIT option). See licenses/Arm-optimized-routines.txt.
// Fused and unfused operations reproduce the observed glibc 2.41 FMA schedule.

include!("exp_table.rs");

const INV_LN2_N: f64 = f64::from_bits(0x40671547652b82fe);
const SHIFT: f64 = f64::from_bits(0x4338000000000000);
const NEG_LN2_HI_N: f64 = f64::from_bits(0xbf762e42fefa0000);
const NEG_LN2_LO_N: f64 = f64::from_bits(0xbd0cf79abc9e3b3a);
const C2: f64 = f64::from_bits(0x3fdffffffffffdbd);
const C3: f64 = f64::from_bits(0x3fc555555555543c);
const C4: f64 = f64::from_bits(0x3fa55555cf172b91);
const C5: f64 = f64::from_bits(0x3f81111167a4d017);
const MIN_NORMAL: f64 = f64::from_bits(0x0010000000000000);

/// Frozen reference exp value used by the market scarcity update.
#[must_use]
pub fn exp(x: f64) -> f64 {
    let absolute = x.abs();
    if absolute < f64::from_bits(0x3c90000000000000) {
        return 1.0 + x;
    }
    if x.is_nan() {
        return x + x;
    }
    if absolute >= 1024.0 {
        return if x.is_sign_negative() {
            0.0
        } else {
            f64::INFINITY
        };
    }

    let shifted = x.mul_add(INV_LN2_N, SHIFT);
    let reduced_index = shifted.to_bits();
    let k = shifted - SHIFT;
    let first_reduction = k.mul_add(NEG_LN2_HI_N, x);
    let reduced = k.mul_add(NEG_LN2_LO_N, first_reduction);
    let [tail, base] = SCALE_AND_TAIL[(reduced_index & 127) as usize];
    let scale_bits = base.wrapping_add(reduced_index << 45);
    let square = reduced * reduced;
    let quadratic = reduced.mul_add(C3, C2);
    let quartic = reduced.mul_add(C5, C4);
    let residual = quartic.mul_add(
        square * square,
        quadratic.mul_add(square, reduced + f64::from_bits(tail)),
    );

    if absolute < 512.0 {
        let scale = f64::from_bits(scale_bits);
        return scale.mul_add(residual, scale);
    }
    if x > 0.0 {
        let scale = f64::from_bits(scale_bits.wrapping_sub(1009u64 << 52));
        return scale.mul_add(residual, scale) * f64::from_bits(0x7f00000000000000);
    }

    let scale = f64::from_bits(scale_bits.wrapping_add(1022u64 << 52));
    let product = scale * residual;
    let mut sum = scale + product;
    if sum < 1.0 {
        let high = 1.0 + sum;
        let scaled_error = (scale - sum) + product;
        let error = ((1.0 - high) + sum) + scaled_error;
        sum = (high + error) - 1.0;
        if sum == 0.0 {
            return 0.0;
        }
    }
    sum * MIN_NORMAL
}
