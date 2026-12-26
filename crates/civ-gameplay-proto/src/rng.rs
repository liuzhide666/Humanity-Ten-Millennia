//! Independent domain-separated deterministic RNG for `civ-gameplay-proto`.
//!
//! Fixes `M1-S07`: never uses SplitMix64 XOR/rotate mixing and never touches or
//! consumes the frozen scientific `RNG V1` stream in `civ-core`.

use blake2b_simd::Params;

pub const PROTO_RNG_VERSION: u32 = 1;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ProtoRngDomain {
    AiUtilityTieBreak = 1,
    SituationMtthRoll = 2,
    AgendaSeed = 3,
    DirectorPacing = 4,
}

impl ProtoRngDomain {
    const fn tag(self) -> &'static [u8] {
        match self {
            Self::AiUtilityTieBreak => b"HTM_PROTO_AI_TIE_V1",
            Self::SituationMtthRoll => b"HTM_PROTO_SIT_MTTH_V1",
            Self::AgendaSeed => b"HTM_PROTO_AGENDA_V1",
            Self::DirectorPacing => b"HTM_PROTO_DIRECTOR_V1",
        }
    }
}

/// Pure, stateless, domain-separated deterministic derivation using BLAKE2b-256.
///
/// Identical `(world_seed, domain, polity_id, quarter, action_id, draw_index)`
/// tuples produce byte-identical `u64` values across threads and platforms.
#[must_use]
pub fn derive_u64(
    world_seed: u64,
    domain: ProtoRngDomain,
    polity_id: u64,
    quarter: u64,
    action_id: u64,
    draw_index: u64,
) -> u64 {
    let mut state = Params::new().hash_length(32).to_state();
    state.update(&PROTO_RNG_VERSION.to_le_bytes());
    state.update(&(domain.tag().len() as u32).to_le_bytes());
    state.update(domain.tag());
    state.update(&world_seed.to_le_bytes());
    state.update(&polity_id.to_le_bytes());
    state.update(&quarter.to_le_bytes());
    state.update(&action_id.to_le_bytes());
    state.update(&draw_index.to_le_bytes());
    let digest = state.finalize();
    let bytes = digest.as_bytes();
    u64::from_le_bytes([
        bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
    ])
}

/// Uniform deterministic float in `[0.0, 1.0)` using the top 53 bits.
#[must_use]
pub fn derive_unit_f64(
    world_seed: u64,
    domain: ProtoRngDomain,
    polity_id: u64,
    quarter: u64,
    action_id: u64,
    draw_index: u64,
) -> f64 {
    let raw = derive_u64(
        world_seed, domain, polity_id, quarter, action_id, draw_index,
    );
    ((raw >> 11) as f64) * (1.0 / ((1u64 << 53) as f64))
}

/// Deterministic integer in `[0, bound)` via rejection-free 128-bit Lemire reduction.
#[must_use]
pub fn derive_bps(
    world_seed: u64,
    domain: ProtoRngDomain,
    polity_id: u64,
    quarter: u64,
    action_id: u64,
    draw_index: u64,
    bound: u64,
) -> u64 {
    if bound <= 1 {
        return 0;
    }
    let raw = derive_u64(
        world_seed, domain, polity_id, quarter, action_id, draw_index,
    );
    (((u128::from(raw)) * u128::from(bound)) >> 64) as u64
}
