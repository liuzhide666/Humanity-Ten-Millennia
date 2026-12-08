#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PcgState {
    pub state: u128,
    pub increment: u128,
    pub has_uint32: bool,
    pub uinteger: u32,
}

fn join(upper: u64, lower: u64) -> u128 {
    (u128::from(upper) << 64) | u128::from(lower)
}

#[derive(Clone)]
pub struct Pcg64 {
    state: u128,
    increment: u128,
    has_uint32: bool,
    uinteger: u32,
}

impl Pcg64 {
    pub fn from_entropy(mut entropy: u128) -> Self {
        // NumPy 2.1.3 SeedSequence, default pool, one unsigned 128-bit entropy integer.
        let mut pool = [0u32; 4];
        let mut key = 0x43b0d7e5u32;
        let mut hash_mix = |value: u32| {
            let value = value ^ key;
            key = key.wrapping_mul(0x931e8875);
            let mixed = value.wrapping_mul(key);
            mixed ^ (mixed >> 16)
        };
        for word in &mut pool {
            *word = hash_mix(entropy as u32);
            entropy >>= 32;
        }
        for source in 0..pool.len() {
            for dest in 0..pool.len() {
                if source == dest {
                    continue;
                }
                let left = pool[dest].wrapping_mul(0xca01f9dd);
                let right = hash_mix(pool[source]).wrapping_mul(0x4973f715);
                let value = left.wrapping_sub(right);
                pool[dest] = value ^ (value >> 16);
            }
        }
        key = 0x8b51f9dd;
        let mut packed = [0u64; 4];
        for index in 0..8 {
            let data = pool[index % pool.len()] ^ key;
            key = key.wrapping_mul(0x58f38ded);
            let data = data.wrapping_mul(key);
            packed[index / 2] |= u64::from(data ^ (data >> 16)) << (32 * (index % 2));
        }
        let increment = (join(packed[2], packed[3]) << 1) | 1;
        let state = increment.wrapping_add(join(packed[0], packed[1]));
        let mut rng = Self {
            state,
            increment,
            has_uint32: false,
            uinteger: 0,
        };
        rng.advance();
        rng
    }

    fn advance(&mut self) {
        let multiplier = join(2_549_297_995_355_413_924, 4_865_540_595_714_422_341);
        self.state = self
            .state
            .wrapping_mul(multiplier)
            .wrapping_add(self.increment);
    }

    pub fn raw(&mut self) -> u64 {
        self.advance();
        let upper = (self.state >> 64) as u64;
        (upper ^ self.state as u64).rotate_right((upper >> 58) as u32)
    }

    pub(crate) fn small_poisson(&mut self, rate: f64) -> u64 {
        if rate == 0.0 {
            return 0;
        }
        let threshold = (-rate).exp();
        let mut product = 1.0;
        let mut count = 0;
        loop {
            product *= (self.raw() >> 11) as f64 / (1u64 << 53) as f64;
            if product <= threshold {
                return count;
            }
            count += 1;
        }
    }

    pub fn state(&self) -> PcgState {
        PcgState {
            state: self.state,
            increment: self.increment,
            has_uint32: self.has_uint32,
            uinteger: self.uinteger,
        }
    }

    pub fn next_u32(&mut self) -> u32 {
        if self.has_uint32 {
            self.has_uint32 = false;
            return self.uinteger;
        }
        let raw = self.raw();
        self.uinteger = (raw >> 32) as u32;
        self.has_uint32 = true;
        raw as u32
    }
}
