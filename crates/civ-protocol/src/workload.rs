use crate::Checked;
use crate::authority::{REGISTRY_SHA256, RNG_VERSION, Registry};
use crate::model::{MODEL_ID, Snapshot};
use crate::numeric::{decode_hex, sha256};
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

#[derive(Clone, Copy, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Intervention {
    pub quarter: u64,
    pub factor_granary_reserve: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WorkloadInput {
    case: String,
    #[serde(deserialize_with = "Deserialize::deserialize")]
    forced_climate_f64_hex: Option<String>,
    initial_snapshot: Snapshot,
    interventions: Vec<Vec<Intervention>>,
    model_identity: String,
    #[serde(deserialize_with = "Deserialize::deserialize")]
    observational_graph: Option<Vec<[u64; 2]>>,
    quarters: u64,
    registry_sha256: String,
    rng_protocol: u64,
    settlements: usize,
    synthetic_engineering_scenario: bool,
    workload_identity: String,
    world_seed: String,
    worlds: usize,
}

#[derive(Serialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum Scenario {
    Frozen,
    FixedClimateDiagnostic,
    SyntheticStress,
    ReserveExperiment,
}

#[derive(Serialize)]
pub struct Binding {
    pub model_identity: &'static str,
    pub registry_sha256: &'static str,
    pub rng_protocol: u64,
    pub workload_sha256: String,
    pub initial_config_sha256: String,
    pub scenario: Scenario,
}

pub struct Workload {
    input: WorkloadInput,
    binding: Binding,
    climate: Option<f64>,
}

impl Workload {
    pub fn parse(raw: &[u8]) -> Checked<Self> {
        Self::parse_with_registry(raw, Registry::embedded()?)
    }

    pub fn parse_with_registry(raw: &[u8], registry: &Registry) -> Checked<Self> {
        let w: WorkloadInput = serde_json::from_slice(raw).map_err(|e| e.to_string())?;
        if w.registry_sha256 != REGISTRY_SHA256
            || w.model_identity != MODEL_ID
            || w.rng_protocol != RNG_VERSION
        {
            return Err("workload registry, model or randomness identity does not match the approved registry".into());
        }
        w.initial_snapshot.validate()?;
        registry.verify_config(&w.initial_snapshot)?;
        let climate = w
            .forced_climate_f64_hex
            .as_deref()
            .map(decode_hex)
            .transpose()?;
        let scenario = match (
            w.case.as_str(),
            w.settlements,
            w.quarters,
            w.worlds,
            climate,
        ) {
            ("BENCH-01", 6, 12, 1, Some(1.0)) => Scenario::FixedClimateDiagnostic,
            ("BENCH-01", 6, 12, 1, None) | ("BENCH-02", 6, 2000, 1, None) => Scenario::Frozen,
            ("BENCH-03", 64 | 256 | 1024, 400, 1, None) => Scenario::SyntheticStress,
            ("BENCH-04", 6, 2000, 2..=4, None) => Scenario::ReserveExperiment,
            _ => {
                return Err("unsupported workload dimensions or fixed-climate intervention".into());
            }
        };
        let synthetic = matches!(scenario, Scenario::SyntheticStress);
        if w.initial_snapshot.state.quarter_index != 0
            || w.workload_identity != "HTM-N01-WORKLOAD-CANDIDATE-V1"
            || w.world_seed != w.initial_snapshot.config.world_seed.to_string()
            || w.initial_snapshot.state.settlements.len() != w.settlements
            || w.interventions.len() != w.worlds
            || w.synthetic_engineering_scenario != synthetic
            || w.observational_graph.is_some() != synthetic
        {
            return Err("workload identity, shape or registry metadata mismatch".into());
        }
        registry.verify_genesis(&w.initial_snapshot, synthetic)?;
        if !matches!(scenario, Scenario::ReserveExperiment)
            && w.interventions.iter().any(|plan| !plan.is_empty())
        {
            return Err("reserve interventions require the approved experiment scenario".into());
        }
        if w.interventions.iter().any(|plan| {
            !plan
                .windows(2)
                .all(|pair| pair[0].quarter < pair[1].quarter)
                || plan.iter().any(|e| e.quarter >= w.quarters)
        }) {
            return Err("interventions must be strictly ordered and within the workload".into());
        }
        if let Some(graph) = &w.observational_graph {
            let approved: BTreeSet<_> = (0..w.settlements as u64)
                .flat_map(|i| {
                    [1, 7].map(|stride| {
                        let j = (i + stride) % w.settlements as u64;
                        [10_000 + i.min(j), 10_000 + i.max(j)]
                    })
                })
                .collect();
            if !graph.iter().copied().eq(approved) {
                return Err(
                    "observational graph does not match the approved synthetic scenario".into(),
                );
            }
        }
        let binding = Binding {
            model_identity: MODEL_ID,
            registry_sha256: REGISTRY_SHA256,
            rng_protocol: RNG_VERSION,
            workload_sha256: sha256(raw),
            initial_config_sha256: w.initial_snapshot.hashes.model.clone(),
            scenario,
        };
        Ok(Self {
            input: w,
            binding,
            climate,
        })
    }

    pub fn case(&self) -> &str {
        &self.input.case
    }
    pub fn quarters(&self) -> u64 {
        self.input.quarters
    }
    pub fn settlements(&self) -> usize {
        self.input.settlements
    }
    pub fn worlds(&self) -> usize {
        self.input.worlds
    }
    pub fn initial_snapshot(&self) -> &Snapshot {
        &self.input.initial_snapshot
    }
    pub fn plan(&self, branch: usize) -> Checked<&[Intervention]> {
        self.input
            .interventions
            .get(branch)
            .map(Vec::as_slice)
            .ok_or_else(|| "no such branch".into())
    }
    pub fn binding(&self) -> &Binding {
        &self.binding
    }
    pub fn climate(&self) -> Option<f64> {
        self.climate
    }
}
