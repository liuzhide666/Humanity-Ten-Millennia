use crate::{
    Checked,
    model::{Config, MODEL_ID, Snapshot},
    numeric::sha256,
};
use serde::Deserialize;
use std::sync::OnceLock;

pub const REGISTRY_SHA256: &str =
    "2763d2d11c15ecfc3443f557f12d01bd2bc814a20f64d698788752f91cfa08c6";
pub const REGISTRY_VERSION: &str = "v2.5.1";
pub const RNG_VERSION: u64 = 1;
pub const REGISTRY_BYTES: &[u8] = include_bytes!("../data/registry-v251.json");
const GENESIS_SHA256: &str = "681994f238698253c67ebc80fa8424cbc31330fc1d3c15a44eaf8c07c7959c52";
const GENESIS_BYTES: &[u8] = include_bytes!("../data/genesis-v251.json");

#[derive(Deserialize)]
struct RegistryHeader {
    model_identity: String,
    registry_version: String,
    rng_protocol_version: u64,
    submission_id: String,
}

/// An approved registry and its independently generated QA1 genesis projection.
pub struct Registry {
    genesis: Snapshot,
}

impl Registry {
    pub fn embedded() -> Checked<&'static Self> {
        static REGISTRY: OnceLock<Checked<Registry>> = OnceLock::new();
        REGISTRY
            .get_or_init(|| Self::verify(REGISTRY_BYTES))
            .as_ref()
            .map_err(String::clone)
    }

    pub fn verify(bytes: &[u8]) -> Checked<Self> {
        if sha256(bytes) != REGISTRY_SHA256 {
            return Err("registry file bytes do not match the approved QA1 digest".into());
        }
        let header: RegistryHeader =
            serde_json::from_slice(bytes).map_err(|err| err.to_string())?;
        if header.model_identity != MODEL_ID
            || header.registry_version != REGISTRY_VERSION
            || header.rng_protocol_version != RNG_VERSION
            || header.submission_id != "DEC-0009"
        {
            return Err("registry header does not match the approved model identity".into());
        }
        if sha256(GENESIS_BYTES) != GENESIS_SHA256 {
            return Err("approved genesis projection digest mismatch".into());
        }
        let genesis = Snapshot::parse(GENESIS_BYTES)?;
        if genesis.config.registry_version != header.registry_version
            || genesis.state.quarter_index != 0
        {
            return Err("genesis projection has incompatible registry identity".into());
        }
        Ok(Self { genesis })
    }

    pub fn baseline_config(&self, seed: u64) -> Config {
        let mut config = self.genesis.config.clone();
        config.world_seed = seed;
        config
    }

    pub fn genesis(&self, seed: u64) -> Checked<Snapshot> {
        let mut genesis = self.genesis.clone();
        genesis.config.world_seed = seed;
        genesis.hashes = Snapshot::compute_hashes(&genesis.state, &genesis.config)?;
        Ok(genesis)
    }

    pub fn verify_config(&self, snapshot: &Snapshot) -> Checked<()> {
        let expected = self.baseline_config(snapshot.config.world_seed);
        if snapshot.config.registry_version != REGISTRY_VERSION
            || Snapshot::hash_config(&snapshot.config)? != Snapshot::hash_config(&expected)?
        {
            return Err(
                "effective initial configuration is not approved for the frozen registry".into(),
            );
        }
        Ok(())
    }

    pub fn verify_genesis(&self, snapshot: &Snapshot, is_synthetic: bool) -> Checked<()> {
        let settlements = &snapshot.state.settlements;
        let default_ui = self
            .genesis
            .ui_telemetry
            .values()
            .next()
            .ok_or("missing approved initial telemetry")?;
        let (expected_hash, expected_ids): (&str, Vec<u64>) = if is_synthetic {
            let hash = match settlements.len() {
                64 => "badc032c67c29ff55d10ac412f6c77c1cbb718985eee6c086d7a8d49d3b248be",
                256 => "9a7f96b5391b7710f4c9c8c478e4688c7619fe8dc566defb632156e6a7822837",
                1024 => "9cce5880dc39bc6758cdd0b0ebad3016fed8ed7fcf2cf872566c1d2890f5bf96",
                _ => return Err("unapproved synthetic scenario size".into()),
            };
            (hash, (10_000..10_000 + settlements.len() as u64).collect())
        } else {
            (
                &self.genesis.hashes.state,
                self.genesis
                    .state
                    .settlements
                    .iter()
                    .map(|s| s.settlement_id)
                    .collect(),
            )
        };
        if snapshot.hashes.state != expected_hash
            || !settlements.iter().map(|s| s.settlement_id).eq(expected_ids)
            || snapshot.ui_telemetry.values().any(|ui| {
                ui.last_births != default_ui.last_births
                    || ui.last_deaths != default_ui.last_deaths
                    || ui.kcal_intake_per_cap_day.to_bits()
                        != default_ui.kcal_intake_per_cap_day.to_bits()
                    || ui.last_build_split.map(f64::to_bits)
                        != default_ui.last_build_split.map(f64::to_bits)
            })
        {
            return Err(
                "genesis state, settlement order or telemetry differs from the approved scenario"
                    .into(),
            );
        }
        Ok(())
    }
}
