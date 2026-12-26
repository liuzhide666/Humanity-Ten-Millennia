use crate::{Checked, numeric};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashSet};

pub const MODEL_ID: &str = "HTM_V01_UNIFIED_ACCOUNTS_V251";
pub const SLOTS: usize = 400;

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Config {
    pub model_identity: String,
    pub registry_version: String,
    pub world_seed: u64,
    #[serde(with = "numeric")]
    pub dt_years: f64,
    #[serde(with = "numeric")]
    pub kcal_demand_per_cap_q: f64,
    #[serde(with = "numeric")]
    pub kcal_per_kg_grain: f64,
    #[serde(with = "numeric")]
    pub kcal_per_kg_fresh: f64,
    #[serde(with = "numeric")]
    pub grain_yield_base_kg_ha_yr: f64,
    #[serde(with = "numeric")]
    pub grain_labor_cap_kg_worker_yr: f64,
    #[serde(with = "numeric")]
    pub forage_max_kg_yr: f64,
    #[serde(with = "numeric")]
    pub annual_spoilage_in: f64,
    #[serde(with = "numeric")]
    pub annual_spoilage_over: f64,
    #[serde(with = "numeric")]
    pub soil_rec_yr: f64,
    #[serde(with = "numeric")]
    pub soil_dep_yr: f64,
    #[serde(with = "numeric")]
    pub forest_regen_r_yr: f64,
    #[serde(with = "numeric")]
    pub forest_max_m3: f64,
    #[serde(with = "numeric")]
    pub tool_depreciation_q: f64,
    pub granary_max_cap_g: i64,
    #[serde(with = "numeric")]
    pub clim_ar1_rho: f64,
    #[serde(with = "numeric")]
    pub clim_sigma_q: f64,
    #[serde(with = "numeric")]
    pub fert_nat_yr: f64,
    pub repro_slot_lo: usize,
    pub repro_slot_hi: usize,
    pub work_slot_lo: usize,
    pub work_slot_hi: usize,
    #[serde(with = "numeric")]
    pub infant_mu_yr: f64,
    #[serde(with = "numeric")]
    pub child_mu_yr: f64,
    #[serde(with = "numeric")]
    pub adult_mu_yr: f64,
    #[serde(with = "numeric")]
    pub senior_mu_yr: f64,
    #[serde(with = "numeric")]
    pub open_399_mu_yr: f64,
    #[serde(with = "numeric")]
    pub famine_alpha: f64,
    #[serde(with = "numeric")]
    pub famine_gamma: f64,
    #[serde(with = "numeric")]
    pub starvation_threshold_ratio: f64,
    #[serde(with = "numeric")]
    pub starvation_max_mu_yr: f64,
    #[serde(with = "numeric")]
    pub crowding_k_mu: f64,
    #[serde(with = "numeric")]
    pub scarcity_adjust_k: f64,
    #[serde(with = "numeric")]
    pub scarcity_reversion_lambda: f64,
    #[serde(with = "numeric")]
    pub scarcity_clip_a: f64,
    #[serde(with = "numeric")]
    pub scarcity_min: f64,
    #[serde(with = "numeric")]
    pub scarcity_max: f64,
    #[serde(with = "numeric")]
    pub tool_timber_m3: f64,
    #[serde(with = "numeric")]
    pub tool_stone_kg: f64,
    #[serde(with = "numeric")]
    pub tool_max_per_worker_q: f64,
    #[serde(with = "numeric")]
    pub granary_timber_m3_per_ton: f64,
    #[serde(with = "numeric")]
    pub granary_stone_kg_per_ton: f64,
    #[serde(with = "numeric")]
    pub granary_labor_per_ton: f64,
    #[serde(with = "numeric")]
    pub quarry_stone_kg_per_worker_q: f64,
    #[serde(with = "numeric")]
    pub logging_timber_m3_per_worker_q: f64,
    #[serde(with = "numeric")]
    pub fuel_m3_per_cap_yr: f64,
    pub factor_granary_reserve: bool,
    pub factor_org_coord_bonus: bool,
    pub strict_assertions: bool,
}

impl Config {
    pub fn validate(&self) -> Checked<()> {
        if self.model_identity != MODEL_ID || self.dt_years != 0.25 {
            return Err("unsupported frozen model or time step".into());
        }
        if self.repro_slot_lo > self.repro_slot_hi
            || self.repro_slot_hi > SLOTS
            || self.work_slot_lo > self.work_slot_hi
            || self.work_slot_hi > SLOTS
        {
            return Err("age range outside the frozen cohort array".into());
        }
        let positive = [
            self.kcal_demand_per_cap_q,
            self.kcal_per_kg_grain,
            self.forest_max_m3,
            self.starvation_threshold_ratio,
            self.granary_timber_m3_per_ton,
            self.granary_stone_kg_per_ton,
            self.granary_labor_per_ton,
            self.scarcity_min,
            self.scarcity_max,
        ];
        if positive.iter().any(|x| !x.is_finite() || *x <= 0.0)
            || self.scarcity_min > self.scarcity_max
            || self.scarcity_clip_a < 0.0
            || self.granary_max_cap_g < 0
            || !(0.0..=1.0).contains(&self.annual_spoilage_in)
            || !(0.0..=1.0).contains(&self.annual_spoilage_over)
        {
            return Err("configuration outside model math domains".into());
        }
        Ok(())
    }

    pub fn spoilage_inside(&self) -> f64 {
        1.0 - (1.0 - self.annual_spoilage_in).powf(0.25)
    }
    pub fn spoilage_over(&self) -> f64 {
        1.0 - (1.0 - self.annual_spoilage_over).powf(0.25)
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Institutions {
    #[serde(rename = "C", with = "numeric")]
    pub central: f64,
    #[serde(rename = "P", with = "numeric")]
    pub participation: f64,
    #[serde(rename = "A", with = "numeric")]
    pub administration: f64,
    #[serde(rename = "R", with = "numeric")]
    pub redistribution: f64,
    #[serde(rename = "U", with = "numeric")]
    pub autonomy: f64,
}

impl Institutions {
    pub fn archetype(self) -> usize {
        if self.central >= 0.55 && self.administration >= 0.50 {
            0
        } else if self.central >= 0.45 && self.redistribution >= 0.50 && self.participation < 0.45 {
            1
        } else if self.participation >= 0.60 && self.autonomy >= 0.60 && self.administration >= 0.30
        {
            2
        } else if self.autonomy >= 0.65 && self.central < 0.30 {
            3
        } else {
            4
        }
    }
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Labor {
    #[serde(with = "numeric")]
    pub agr: f64,
    #[serde(with = "numeric")]
    pub forage: f64,
    #[serde(with = "numeric")]
    pub craft: f64,
    #[serde(with = "numeric")]
    pub build: f64,
    #[serde(with = "numeric")]
    pub public: f64,
    #[serde(with = "numeric")]
    pub knowledge: f64,
}

impl Labor {
    pub fn values(self) -> [f64; 6] {
        [
            self.agr,
            self.forage,
            self.craft,
            self.build,
            self.public,
            self.knowledge,
        ]
    }

    pub fn from_values([agr, forage, craft, build, public, knowledge]: [f64; 6]) -> Self {
        Self {
            agr,
            forage,
            craft,
            build,
            public,
            knowledge,
        }
    }

    pub fn normalized(self) -> Self {
        let values = self.values().map(|value| value.max(0.0));
        let sum = values.iter().fold(0.0, |sum, value| sum + *value);
        if sum <= 0.0 {
            Self::from_values([0.0; 6])
        } else {
            Self::from_values(values.map(|value| value / sum))
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Settlement {
    pub settlement_id: u64,
    pub name: String,
    #[serde(with = "numeric")]
    pub arable_ha: f64,
    #[serde(with = "numeric")]
    pub cultivated_ha: f64,
    #[serde(with = "numeric")]
    pub soil_fertility: f64,
    #[serde(with = "numeric")]
    pub forest_m3: f64,
    #[serde(with = "numeric")]
    pub timber_m3: f64,
    #[serde(with = "numeric")]
    pub stone_deposit_kg: f64,
    #[serde(with = "numeric")]
    pub stone_kg: f64,
    #[serde(with = "numeric")]
    pub tools_units: f64,
    #[serde(with = "numeric")]
    pub knowledge_stock: f64,
    pub crop_biomass_g: i64,
    pub granary_cap_g: i64,
    pub grain_stock_g: i64,
    pub age_quarters: Vec<i64>,
    #[serde(with = "numeric")]
    pub climate_w: f64,
    pub inst: Institutions,
    pub labor_alloc: Labor,
}

impl Settlement {
    pub fn population(&self) -> i64 {
        self.age_quarters.iter().copied().sum()
    }

    pub fn validate(&self) -> Checked<()> {
        if self.age_quarters.len() != SLOTS
            || self.age_quarters.iter().any(|&x| x < 0)
            || self
                .age_quarters
                .iter()
                .map(|&x| i128::from(x))
                .sum::<i128>()
                > i128::from(i64::MAX)
            || [self.crop_biomass_g, self.granary_cap_g, self.grain_stock_g]
                .iter()
                .any(|&x| x < 0)
        {
            return Err(format!(
                "invalid integer account in settlement {}",
                self.settlement_id
            ));
        }
        let stocks = [
            self.arable_ha,
            self.cultivated_ha,
            self.soil_fertility,
            self.forest_m3,
            self.timber_m3,
            self.stone_deposit_kg,
            self.stone_kg,
            self.tools_units,
            self.knowledge_stock,
            self.climate_w,
        ];
        if stocks.iter().any(|x| !x.is_finite() || *x < 0.0) {
            return Err(format!(
                "invalid stock or finite state in settlement {}",
                self.settlement_id
            ));
        }
        Ok(())
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CoreState {
    pub quarter_index: u64,
    #[serde(with = "numeric")]
    pub grain_scarcity_index: f64,
    pub settlements: Vec<Settlement>,
}

#[derive(Clone, Copy, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Telemetry {
    #[serde(with = "numeric")]
    pub kcal_intake_per_cap_day: f64,
    pub last_births: i64,
    pub last_deaths: i64,
    #[serde(with = "build_split")]
    pub last_build_split: [f64; 3],
}

mod build_split {
    use super::*;
    use serde::{Deserializer, Serializer};

    pub fn serialize<S: Serializer>(values: &[f64; 3], serializer: S) -> Result<S::Ok, S::Error> {
        let values = values
            .iter()
            .copied()
            .map(numeric::py_hex)
            .collect::<Checked<Vec<_>>>()
            .map_err(serde::ser::Error::custom)?;
        values.serialize(serializer)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(deserializer: D) -> Result<[f64; 3], D::Error> {
        let [labor, logging, quarry] = <[String; 3]>::deserialize(deserializer)?;
        let decode = |s: &str| numeric::decode_hex(s).map_err(serde::de::Error::custom);
        Ok([decode(&labor)?, decode(&logging)?, decode(&quarry)?])
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Hashes {
    #[serde(rename = "H_X")]
    pub state: String,
    #[serde(rename = "H_M")]
    pub model: String,
    #[serde(rename = "H_snapshot")]
    pub snapshot: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Snapshot {
    pub config: Config,
    pub state: CoreState,
    #[serde(deserialize_with = "unique_telemetry")]
    pub ui_telemetry: BTreeMap<String, Telemetry>,
    pub hashes: Hashes,
}

fn unique_telemetry<'de, D: serde::Deserializer<'de>>(
    deserializer: D,
) -> Result<BTreeMap<String, Telemetry>, D::Error> {
    struct Visitor;
    impl<'de> serde::de::Visitor<'de> for Visitor {
        type Value = BTreeMap<String, Telemetry>;

        fn expecting(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            formatter.write_str("telemetry with one entry per settlement ID")
        }

        fn visit_map<M: serde::de::MapAccess<'de>>(
            self,
            mut map: M,
        ) -> Result<Self::Value, M::Error> {
            let mut values = BTreeMap::new();
            while let Some((key, value)) = map.next_entry()? {
                if values.insert(key, value).is_some() {
                    return Err(serde::de::Error::custom(
                        "duplicate telemetry settlement ID",
                    ));
                }
            }
            Ok(values)
        }
    }
    deserializer.deserialize_map(Visitor)
}

fn json<T: Serialize>(value: T) -> Checked<serde_json::Value> {
    serde_json::to_value(value).map_err(|e| e.to_string())
}

fn canonical_state(state: &CoreState) -> Checked<serde_json::Value> {
    let mut value = json(state)?;
    if !state.settlements.is_sorted_by_key(|s| s.settlement_id) {
        let items = value["settlements"]
            .as_array_mut()
            .expect("serialized settlements are an array");
        items.sort_unstable_by_key(|s| s["settlement_id"].as_u64().expect("uint64 ID"));
    }
    Ok(value)
}

impl Snapshot {
    pub fn hash_config(config: &Config) -> Checked<String> {
        Ok(numeric::sha256(numeric::canonical(&json(config)?)))
    }

    pub fn compute_hashes(state: &CoreState, config: &Config) -> Checked<Hashes> {
        let state_hash = numeric::sha256(numeric::canonical(&canonical_state(state)?));
        let model = Self::hash_config(config)?;
        let snapshot = numeric::sha256(format!("{state_hash}|{model}|{}", state.quarter_index));
        Ok(Hashes {
            state: state_hash,
            model,
            snapshot,
        })
    }

    pub fn canonical_json(&self) -> Checked<String> {
        Ok(numeric::canonical(
            &serde_json::json!({"state": canonical_state(&self.state)?,
            "config": json(&self.config)?, "hashes": json(&self.hashes)?, "ui_telemetry": json(&self.ui_telemetry)?}),
        ))
    }

    pub fn validate(&self) -> Checked<()> {
        self.config.validate()?;
        if !self.state.grain_scarcity_index.is_finite()
            || self.state.grain_scarcity_index <= 0.0
            || self.state.settlements.is_empty()
            || self.state.settlements.len() != self.ui_telemetry.len()
            || self.ui_telemetry.values().any(|ui| {
                ui.last_births < 0
                    || ui.last_deaths < 0
                    || !ui.kcal_intake_per_cap_day.is_finite()
                    || ui.kcal_intake_per_cap_day < 0.0
                    || ui
                        .last_build_split
                        .iter()
                        .any(|value| !value.is_finite() || *value < 0.0)
            })
        {
            return Err("invalid scarcity index or telemetry cardinality".into());
        }
        let mut ids = HashSet::with_capacity(self.state.settlements.len());
        for settlement in &self.state.settlements {
            settlement.validate()?;
            if !ids.insert(settlement.settlement_id)
                || !self
                    .ui_telemetry
                    .contains_key(&settlement.settlement_id.to_string())
            {
                return Err("duplicate settlement or missing telemetry".into());
            }
        }
        if Self::compute_hashes(&self.state, &self.config)? != self.hashes {
            return Err("snapshot integrity hash mismatch".into());
        }
        Ok(())
    }

    pub fn parse(bytes: &[u8]) -> Checked<Self> {
        let snapshot: Self = serde_json::from_slice(bytes).map_err(|e| e.to_string())?;
        snapshot.validate()?;
        Ok(snapshot)
    }
}
