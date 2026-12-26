// Derived from the Sun fdlibm log1p algorithm and its polynomial scheduling
// revision by Naohiko Shimizu (1997-08-25). See licenses/Sun-fdlibm.txt.
// The explicit fused operations reflect the measured glibc x86-64 FMA
// schedule. For the source, dispatch evidence, and scope see docs/qa/T1-math.md.

const LN2_HI: f64 = f64::from_bits(0x3fe62e42fee00000);
const LN2_LO: f64 = f64::from_bits(0x3dea39ef35793c76);
const POLY: [f64; 7] = [
    f64::from_bits(0x3fe5555555555593),
    f64::from_bits(0x3fd999999997fa04),
    f64::from_bits(0x3fd2492494229359),
    f64::from_bits(0x3fcc71c51d8e78af),
    f64::from_bits(0x3fc7466496cb03de),
    f64::from_bits(0x3fc39a09d078c69f),
    f64::from_bits(0x3fc2f112df3e5244),
];

/// Match the frozen reference under round-to-nearest-even with gradual
/// underflow. This is a value-level contract; caller floating exception flags
/// and errno are outside the simulation API.
#[must_use]
pub fn log1p(x: f64) -> f64 {
    let word = (x.to_bits() >> 32) as i32;
    let magnitude = word & 0x7fff_ffff;
    if !x.is_finite() {
        return if x == f64::NEG_INFINITY {
            f64::NAN
        } else {
            x + x
        };
    }
    if x == -1.0 {
        return f64::NEG_INFINITY;
    }
    if x < -1.0 {
        return f64::NAN;
    }
    if magnitude < 0x3e20_0000 {
        return if magnitude < 0x3c90_0000 {
            x
        } else {
            (-0.5f64).mul_add(x * x, x)
        };
    }

    let (exponent, correction, reduced, near_power_of_two) =
        if word < 0x3fda_827a && (word > 0 || word <= 0xbfd2_bec3u32 as i32) {
            (0, 0.0, x, false)
        } else {
            reduce(x, word)
        };
    let k = f64::from(exponent);
    let low = k.mul_add(LN2_LO, correction);
    if near_power_of_two && reduced == 0.0 {
        return if exponent == 0 {
            0.0
        } else {
            k.mul_add(LN2_HI, low)
        };
    }

    let half_square = (0.5 * reduced) * reduced;
    if near_power_of_two {
        let remainder = half_square * (-2.0f64 / 3.0).mul_add(reduced, 1.0);
        return if exponent == 0 {
            reduced - remainder
        } else {
            k.mul_add(LN2_HI, -((remainder - low) - reduced))
        };
    }

    let s = reduced / (2.0 + reduced);
    let z = s * s;
    let z2 = z * z;
    let z4 = z2 * z2;
    let z6 = z4 * z2;
    let [a, b, c, d, e, f, g] = POLY;
    let pair1 = z2 * z.mul_add(c, b);
    let pair2 = z4.mul_add(z.mul_add(e, d), z.mul_add(a, pair1));
    let remainder = z6.mul_add(z.mul_add(g, f), pair2);
    let term = s * (half_square + remainder);
    if exponent == 0 {
        reduced - (half_square - term)
    } else {
        k.mul_add(LN2_HI, -((half_square - (term + low)) - reduced))
    }
}

fn reduce(x: f64, high_word: i32) -> (i32, f64, f64, bool) {
    // The cutoff and exponent are defined on the rounded high word of 1+x.
    let add_one = high_word < 0x4340_0000;
    let u = if add_one { 1.0 + x } else { x };
    let part = (u.to_bits() >> 32) as i32;
    let mut exponent = (part >> 20) - 1023;
    let correction = if !add_one {
        0.0
    } else if exponent > 0 {
        (1.0 - (u - x)) / u
    } else {
        (x - (u - 1.0)) / u
    };
    let mantissa = part & 0x000f_ffff;
    let (normalized_high, remaining) = if mantissa < 0x0006_a09e {
        (mantissa | 0x3ff0_0000, mantissa)
    } else {
        exponent += 1;
        (mantissa | 0x3fe0_0000, (0x0010_0000 - mantissa) >> 2)
    };
    let low_word = u.to_bits() & u64::from(u32::MAX);
    let normalized = f64::from_bits((normalized_high as u64) << 32 | low_word);
    (exponent, correction, normalized - 1.0, remaining == 0)
}
