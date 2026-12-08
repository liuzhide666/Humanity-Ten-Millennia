//! PLAYER-COMMAND-PROTOCOL-V1. The approved slice changes world-wide public reserve policy.

use crate::{
    Checked,
    numeric::{canonical, sha256},
};
use serde::{Deserialize, Serialize};

pub const COMMAND_PROTOCOL: &str = "PLAYER-COMMAND-PROTOCOL-V1";
pub const RESERVE_POLICY_RULE: &str = "HTM-V251-WORLD-PUBLIC-RESERVE-V1";

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum CommandType {
    TogglePublicReserve,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(
    tag = "scope",
    rename_all = "SCREAMING_SNAKE_CASE",
    deny_unknown_fields
)]
pub enum Target {
    World,
    Settlement {
        #[serde(with = "canonical_id")]
        settlement_id: u64,
    },
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Preconditions {
    pub reserve_enabled: Option<bool>,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(deny_unknown_fields)]
pub struct ReservePayload {
    pub enabled: bool,
}

#[derive(Clone, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(deny_unknown_fields)]
pub struct PlayerCommand {
    #[serde(with = "canonical_id")]
    pub world_id: u64,
    #[serde(with = "canonical_id")]
    pub command_id: u64,
    pub command_type: CommandType,
    pub target: Target,
    pub submitted_quarter: u64,
    pub effective_quarter: u64,
    pub duration_quarters: i64,
    pub payload: ReservePayload,
    pub preconditions: Preconditions,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum CommandStatus {
    Queued,
    Applied,
    PartiallyApplied,
    Rejected,
    Cancelled,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum Reason {
    None,
    WrongWorld,
    WorldTargetRequired,
    IdConflict,
    NonMonotonicId,
    SubmissionQuarterMismatch,
    EffectiveInPast,
    InvalidDuration,
    PreconditionMismatch,
    QueueFull,
    UnknownCommand,
    PlayerCancelled,
    DurationElapsed,
    WorldStopped,
}

#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Receipt {
    #[serde(with = "canonical_id")]
    pub world_id: u64,
    #[serde(with = "canonical_id")]
    pub command_id: u64,
    pub quarter: u64,
    pub status: CommandStatus,
    pub reason_code: Reason,
}

#[derive(Clone, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(deny_unknown_fields)]
pub struct CommandEvent {
    pub command: PlayerCommand,
    pub receipt: Receipt,
}

pub fn command_log_hash(events: &[CommandEvent]) -> Checked<String> {
    let log = serde_json::to_value((COMMAND_PROTOCOL, RESERVE_POLICY_RULE, events))
        .map_err(|e| e.to_string())?;
    Ok(sha256(canonical(&log)))
}

pub mod canonical_id {
    use serde::{Deserialize, Deserializer, Serializer};

    pub fn serialize<S: Serializer>(id: &u64, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_str(&id.to_string())
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(reader: D) -> Result<u64, D::Error> {
        let wire = String::deserialize(reader)?;
        let id: u64 = wire.parse().map_err(serde::de::Error::custom)?;
        if wire != id.to_string() {
            return Err(serde::de::Error::custom(
                "uint64 ID is not canonical decimal",
            ));
        }
        Ok(id)
    }
}
