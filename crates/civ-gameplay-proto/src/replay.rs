//! B5: Isolated Prototype Replay Archive.
//!
//! Strictly separated from frozen `SAVE V2` (`crates/civ-storage`). Records
//! `schema_version`, `science_snapshot_hash`, independent `proto_rng_version`,
//! events, and command receipts with SHA-256 self-digest.

use crate::ai_planner::AiDecisionRecord;
use crate::decision::DecisionReceipt;
use crate::situation::SituationEvent;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

pub const PROTO_REPLAY_SCHEMA: &str = "HTM-PROTO-REPLAY-V1-ISOLATED";

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProtoReplayArchive {
    pub schema_version: String,
    pub scenario_name: String,
    pub world_id: u64,
    pub world_seed: u64,
    pub quarters_simulated: u64,
    /// Exact frozen `civ-core` snapshot hash proving zero scientific drift.
    pub science_snapshot_hash: String,
    pub proto_rng_version: u32,
    pub receipts: Vec<DecisionReceipt>,
    pub ai_decisions: Vec<AiDecisionRecord>,
    pub situation_events: Vec<SituationEvent>,
}

impl ProtoReplayArchive {
    /// Deterministic canonical SHA-256 digest of the prototype replay stream.
    #[must_use]
    pub fn canonical_sha256(&self) -> String {
        let json = serde_json::to_vec(self).expect("serializable replay archive");
        let digest = Sha256::digest(&json);
        let mut hex = String::with_capacity(64);
        for b in digest {
            use std::fmt::Write;
            let _ = write!(&mut hex, "{b:02x}");
        }
        hex
    }
}
