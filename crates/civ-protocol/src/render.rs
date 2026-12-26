//! Read-only N05-PRE wire views. These types are outside the scientific and save hashes.

use crate::command::canonical_id;
use serde::{Serialize, Serializer};

pub const RENDER_SNAPSHOT_V2: &str = "RENDER-SNAPSHOT-V2";
pub const QUARTER_TELEMETRY_V2: &str = "QUARTER-TELEMETRY-V2";
pub const JOURNAL_INTEGER_ENCODING: &str = "HTM-DECIMAL-I64-I128-V1";

#[derive(Debug, Serialize)]
pub struct RenderSnapshotV2 {
    pub protocol: &'static str,
    #[serde(with = "canonical_id")]
    pub world_id: u64,
    pub version: u64,
    pub population: String,
    pub grain_g: String,
    pub public_reserve: bool,
    pub grain_scarcity_index: f64,
    pub forest_capacity_m3: f64,
    pub season_next: u64,
    pub last_completed_quarter: Option<u64>,
    pub settlements: Vec<SettlementView>,
}

#[derive(Debug, Serialize)]
pub struct SettlementView {
    #[serde(with = "canonical_id")]
    pub id: u64,
    pub population: String,
    #[serde(serialize_with = "decimal_slots")]
    pub age_quarters: Vec<i64>,
    pub stocks: StocksView,
    pub climate_w: f64,
    pub soil_fertility: f64,
    pub institutions: [f64; 5],
    pub archetype: usize,
    pub next_labor_target: [f64; 6],
    pub last: Option<SettlementQuarterView>,
}

#[derive(Debug, Serialize)]
pub struct StocksView {
    pub grain_g: String,
    pub granary_capacity_g: String,
    pub crop_biomass_g: String,
    pub forest_m3: f64,
    pub timber_m3: f64,
    pub stone_deposit_kg: f64,
    pub stone_kg: f64,
    pub tools_units: f64,
    pub cultivated_ha: f64,
    pub arable_ha: f64,
    pub knowledge_stock: f64,
}

#[derive(Clone, Debug, Serialize)]
pub struct SettlementQuarterView {
    #[serde(with = "canonical_id")]
    pub id: u64,
    pub population_before: String,
    pub births: String,
    pub deaths: String,
    pub kcal_per_person_day: Option<f64>,
    pub labor_target: [f64; 6],
    pub actual_workers: [f64; 6],
    pub build_workers: [f64; 3],
    pub grain_produced_g: String,
    pub grain_consumed_g: String,
    pub grain_spoiled_g: String,
    pub market_in_g: String,
    pub market_out_g: String,
    pub granary_added_g: String,
}

#[derive(Clone, Debug, Serialize)]
pub struct MigrationEvent {
    #[serde(with = "canonical_id")]
    pub from_id: u64,
    #[serde(with = "canonical_id")]
    pub to_id: u64,
    pub people: u32,
    pub age_slot: usize,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct QuarterObservations {
    pub settlements: Vec<SettlementQuarterView>,
    pub migrations: Vec<MigrationEvent>,
}

fn decimal_slots<S: Serializer>(values: &[i64], serializer: S) -> Result<S::Ok, S::Error> {
    serializer.collect_seq(values.iter().map(i64::to_string))
}
