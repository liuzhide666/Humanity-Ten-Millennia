//! NumPy 2.1.3 randomkit/Generator algorithms adapted to Rust (BSD-3-Clause).
//! Sources: numpy/random/src/distributions/distributions.c and _generator.pyx.

use crate::Checked;
use crate::pcg::Pcg64;
pub use crate::pcg::PcgState;
use crate::ziggurat::{CUTOFF, DENSITY, WIDTH};
use blake2b_simd::Params;
use serde::Serialize;

pub const CLIMATE: u64 = 1;
pub const DEMOGRAPHY: u64 = 2;

fn digest(person: &[u8], words: &[u64]) -> [u8; 16] {
    let mut bytes = [0u8; 32];
    for (word, packed) in words.iter().zip(bytes.as_chunks_mut::<8>().0.iter_mut()) {
        packed.copy_from_slice(&word.to_le_bytes());
    }
    Params::new()
        .hash_length(16)
        .personal(person)
        .hash(&bytes[..words.len() * 8])
        .as_bytes()
        .try_into()
        .expect("16 byte BLAKE2b digest")
}

pub fn derive_seed(world_seed: u64, stream: u64, quarter: u64, entity: u64) -> u128 {
    u128::from_le_bytes(digest(
        b"HTM_V01_RNG_251\0",
        &[world_seed, stream, quarter, entity],
    ))
}

pub fn tie_key(world_seed: u64, quarter: u64, entity: u64) -> [u8; 16] {
    digest(b"HTM_V01_TIE_251\0", &[world_seed, quarter, entity])
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize)]
pub struct BinomialCache {
    pub has_binomial: bool,
    pub nsave: i64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub psave: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub r: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub q: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub fm: f64,
    pub m: i64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub p1: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub xm: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub xl: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub xr: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub c: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub laml: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub lamr: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub p2: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub p3: f64,
    #[serde(serialize_with = "civ_protocol::numeric::serialize")]
    pub p4: f64,
}

pub struct RandomStream {
    generator: Pcg64,
    cache: BinomialCache,
    raw_words: u64,
}

impl RandomStream {
    pub fn from_entropy(entropy: u128) -> Self {
        Self {
            generator: Pcg64::from_entropy(entropy),
            cache: BinomialCache::default(),
            raw_words: 0,
        }
    }

    pub fn state(&self) -> PcgState {
        self.generator.state()
    }

    pub fn cache(&self) -> BinomialCache {
        self.cache
    }

    pub fn raw_words(&self) -> u64 {
        self.raw_words
    }

    pub fn peek_raw(&self) -> u64 {
        self.generator.clone().raw()
    }

    pub fn raw(&mut self) -> u64 {
        self.raw_words += 1;
        self.generator.raw()
    }

    pub fn next_u32(&mut self) -> u32 {
        if !self.generator.state().has_uint32 {
            self.raw_words += 1;
        }
        self.generator.next_u32()
    }

    fn uniform(&mut self) -> f64 {
        (self.raw() >> 11) as f64 * (1.0 / 9_007_199_254_740_992.0)
    }

    pub fn new_world(world_seed: u64, stream: u64, quarter: u64, entity: u64) -> Self {
        Self::from_entropy(derive_seed(world_seed, stream, quarter, entity))
    }

    pub fn normal(&mut self, loc: f64, scale: f64) -> Checked<f64> {
        if !loc.is_finite() || !scale.is_finite() || scale < 0.0 {
            return Err("Normal requires finite loc and nonnegative finite scale".into());
        }
        Ok(loc + scale * self.standard_normal())
    }

    fn standard_normal(&mut self) -> f64 {
        const TAIL: f64 = 3.654_152_885_361_009;
        const INVERSE_TAIL: f64 = 0.273_661_237_329_758_3;
        loop {
            let bits = self.raw();
            let layer = (bits & 255) as usize;
            let magnitude = (bits >> 9) & 0x000f_ffff_ffff_ffff;
            let x = magnitude as f64 * WIDTH[layer];
            let x = if bits & 256 == 0 { x } else { -x };
            if magnitude < CUTOFF[layer] {
                return x;
            }
            if layer == 0 {
                loop {
                    let a = -INVERSE_TAIL * civ_math::log1p(-self.uniform());
                    let b = -civ_math::log1p(-self.uniform());
                    if b + b > a * a {
                        return if (magnitude >> 8) & 1 == 1 {
                            -(TAIL + a)
                        } else {
                            TAIL + a
                        };
                    }
                }
            }
            if (DENSITY[layer - 1] - DENSITY[layer]) * self.uniform() + DENSITY[layer]
                < (-0.5 * x * x).exp()
            {
                return x;
            }
        }
    }

    pub fn poisson(&mut self, rate: f64) -> Checked<i64> {
        let limit = i64::MAX as f64 - 10.0 * (i64::MAX as f64).sqrt();
        if !(0.0..=limit).contains(&rate) {
            return Err("Poisson mean outside NumPy's int64 range".into());
        }
        if rate == 0.0 {
            return Ok(0);
        }
        if rate < 10.0 {
            let threshold = (-rate).exp();
            let mut product = 1.0;
            let mut count = 0;
            loop {
                product *= self.uniform();
                if product <= threshold {
                    return Ok(count);
                }
                count += 1;
            }
        }
        let log_rate = rate.ln();
        let b = 0.931 + 2.53 * rate.sqrt();
        let a = -0.059 + 0.02483 * b;
        let inverse_alpha = 1.1239 + 1.1328 / (b - 3.4);
        let quick_accept = 0.9277 - 3.6224 / (b - 2.0);
        loop {
            let u = self.uniform() - 0.5;
            let v = self.uniform();
            let distance = 0.5 - u.abs();
            // NumPy draws both uniforms before evaluating the singular endpoint.
            if distance == 0.0 {
                continue;
            }
            let estimate = ((2.0 * a / distance + b) * u + rate + 0.43).floor();
            if estimate < 0.0 || estimate >= 9_223_372_036_854_775_808.0 {
                continue;
            }
            let k = estimate as i64;
            if distance >= 0.07 && v <= quick_accept {
                return Ok(k);
            }
            if distance < 0.013 && v > distance {
                continue;
            }
            if v.ln() + inverse_alpha.ln() - (a / (distance * distance) + b).ln()
                <= -rate + (k as f64) * log_rate - log_gamma((k as i128 + 1) as f64)
            {
                return Ok(k);
            }
        }
    }

    pub fn binomial(&mut self, n: i64, p: f64) -> Checked<i64> {
        check_binomial(n, p)?;
        Ok(self.binomial_validated(n, p))
    }

    pub fn binomial_vector(&mut self, counts: &[i64], probabilities: &[f64]) -> Checked<Vec<i64>> {
        let length = match (counts.len(), probabilities.len()) {
            (a, b) if a == b => a,
            (1, b) => b,
            (a, 1) => a,
            _ => return Err("Binomial vector shapes do not broadcast".into()),
        };
        // NumPy checks both arrays before dispatch, including a broadcast scalar.
        if counts.iter().any(|&n| n < 0) || probabilities.iter().any(|p| !(0.0..=1.0).contains(p)) {
            return Err("invalid Binomial counts or probability".into());
        }
        let pairs = (0..length).map(|i| {
            (
                counts[if counts.len() == 1 { 0 } else { i }],
                probabilities[if probabilities.len() == 1 { 0 } else { i }],
            )
        });
        Ok(pairs.map(|(n, p)| self.binomial_validated(n, p)).collect())
    }

    fn binomial_validated(&mut self, n: i64, p: f64) -> i64 {
        if n == 0 || p == 0.0 {
            return 0;
        }
        let reflect = p > 0.5;
        let tail = if reflect { 1.0 - p } else { p };
        // In particular p=1 enters inversion with tail=0 and consumes one raw word.
        let value = if (n as f64) * tail <= 30.0 {
            self.inversion(n, tail)
        } else {
            self.btpe(n, tail)
        };
        if reflect { n - value } else { value }
    }

    fn inversion(&mut self, n: i64, p: f64) -> i64 {
        let c = &mut self.cache;
        if !c.has_binomial || c.nsave != n || c.psave != p {
            c.has_binomial = true;
            c.nsave = n;
            c.psave = p;
            c.q = 1.0 - p;
            c.r = ((n as f64) * c.q.ln()).exp();
            c.c = n as f64 * p;
            c.m = (n as f64).min(c.c + 10.0 * (c.c * c.q + 1.0).sqrt()) as i64;
        }
        let (q, mass, bound) = (c.q, c.r, c.m);
        let (mut count, mut weight, mut uniform) = (0, mass, self.uniform());
        while uniform > weight {
            count += 1;
            if count > bound {
                count = 0;
                weight = mass;
                uniform = self.uniform();
            } else {
                uniform -= weight;
                weight = ((n as i128 - count as i128 + 1) as f64 * p * weight) / (count as f64 * q);
            }
        }
        count
    }

    fn btpe(&mut self, n: i64, p: f64) -> i64 {
        let c = &mut self.cache;
        if !c.has_binomial || c.nsave != n || c.psave != p {
            c.nsave = n;
            c.psave = p;
            c.has_binomial = true;
            c.r = p.min(1.0 - p);
            c.q = 1.0 - c.r;
            c.fm = n as f64 * c.r + c.r;
            c.m = c.fm.floor() as i64;
            c.p1 = (2.195 * (n as f64 * c.r * c.q).sqrt() - 4.6 * c.q).floor() + 0.5;
            c.xm = c.m as f64 + 0.5;
            c.xl = c.xm - c.p1;
            c.xr = c.xm + c.p1;
            c.c = 0.134 + 20.5 / (15.3 + c.m as f64);
            let a = (c.fm - c.xl) / (c.fm - c.xl * c.r);
            c.laml = a * (1.0 + a / 2.0);
            let a = (c.xr - c.fm) / (c.xr * c.q);
            c.lamr = a * (1.0 + a / 2.0);
            c.p2 = c.p1 * (1.0 + 2.0 * c.c);
            c.p3 = c.p2 + c.c / c.laml;
            c.p4 = c.p3 + c.c / c.lamr;
        }
        let c = *c;
        let variance = n as f64 * c.r * c.q;
        loop {
            let u = self.uniform() * c.p4;
            let mut v = self.uniform();
            let y;
            if u <= c.p1 {
                return (c.xm - c.p1 * v + u).floor() as i64;
            }
            if u <= c.p2 {
                let x = c.xl + (u - c.p1) / c.c;
                v = v * c.c + 1.0 - (c.m as f64 - x + 0.5).abs() / c.p1;
                if v > 1.0 {
                    continue;
                }
                y = x.floor() as i64;
            } else if u <= c.p3 {
                if v == 0.0 {
                    continue;
                }
                y = (c.xl + v.ln() / c.laml).floor() as i64;
                if y < 0 {
                    continue;
                }
                v = v * (u - c.p2) * c.laml;
            } else {
                if v == 0.0 {
                    continue;
                }
                y = (c.xr - v.ln() / c.lamr).floor() as i64;
                if y > n {
                    continue;
                }
                v = v * (u - c.p3) * c.lamr;
            }
            if accepts_btpe(n, y, v, variance, c) {
                return y;
            }
        }
    }
}

fn check_binomial(n: i64, p: f64) -> Checked<()> {
    if n < 0 || !(0.0..=1.0).contains(&p) {
        return Err("invalid Binomial counts or probability".into());
    }
    Ok(())
}

fn log_gamma(x: f64) -> f64 {
    const COEFFICIENTS: [f64; 10] = [
        8.333333333333333e-2,
        -2.777777777777778e-3,
        7.936507936507937e-4,
        -5.952380952380952e-4,
        8.417508417508418e-4,
        -1.917526917526918e-3,
        6.410_256_410_256_41e-3,
        -2.955065359477124e-2,
        1.796443723688307e-1,
        -1.39243221690590,
    ];
    if x == 1.0 || x == 2.0 {
        return 0.0;
    }
    let n = (7.0 - x).max(0.0) as i64;
    let mut y = x + n as f64;
    let inv = 1.0 / y;
    let inverse_square = inv * inv;
    let mut series = COEFFICIENTS[9];
    for coefficient in COEFFICIENTS[..9].iter().rev() {
        series = series * inverse_square + coefficient;
    }
    let mut result = series / y + 0.5 * 1.8378770664093453 + (y - 0.5) * y.ln() - y;
    for _ in 0..n {
        result -= (y - 1.0).ln();
        y -= 1.0;
    }
    result
}

fn stirling_tail(x: f64) -> f64 {
    let square = x * x;
    (13680.0 - (462.0 - (132.0 - (99.0 - 140.0 / square) / square) / square) / square)
        / x
        / 166320.0
}

fn accepts_btpe(n: i64, y: i64, v: f64, variance: f64, c: BinomialCache) -> bool {
    let k = y.abs_diff(c.m);
    if k <= 20 || k as f64 >= variance / 2.0 - 1.0 {
        let bias = c.r / c.q;
        let a = bias * (n as i128 + 1) as f64;
        let mut ratio = 1.0;
        if c.m < y {
            for i in c.m + 1..=y {
                ratio *= a / i as f64 - bias;
            }
        } else if c.m > y {
            for i in y + 1..=c.m {
                ratio /= a / i as f64 - bias;
            }
        }
        return v <= ratio;
    }
    let distance = k as f64;
    let rho = (distance / variance)
        * ((distance * (distance / 3.0 + 0.625) + 0.16666666666666666) / variance + 0.5);
    let t = (-(k as i128) * k as i128) as f64 / (2.0 * variance);
    let log_v = v.ln();
    if log_v < t - rho {
        return true;
    }
    if log_v > t + rho {
        return false;
    }
    let x1 = (y as i128 + 1) as f64;
    let f1 = (c.m as i128 + 1) as f64;
    let z = (n as i128 + 1 - c.m as i128) as f64;
    let w = (n as i128 - y as i128 + 1) as f64;
    log_v
        <= c.xm * (f1 / x1).ln()
            + ((n - c.m) as f64 + 0.5) * (z / w).ln()
            + (y as i128 - c.m as i128) as f64 * (w * c.r / (x1 * c.q)).ln()
            + stirling_tail(f1)
            + stirling_tail(z)
            + stirling_tail(x1)
            + stirling_tail(w)
}
