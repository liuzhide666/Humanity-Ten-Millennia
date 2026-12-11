use crate::runtime::World;
use civ_protocol::render::{RENDER_SNAPSHOT_V2, RenderSnapshotV2, SettlementView, StocksView};

pub fn render(world: &World) -> RenderSnapshotV2 {
    let last = world.history().last();
    let observations = last.and_then(|quarter| quarter.observations.as_ref());
    let state = world.state();
    let settlements = state
        .settlements
        .iter()
        .enumerate()
        .map(|(index, s)| SettlementView {
            id: s.settlement_id,
            population: s.population().to_string(),
            age_quarters: s.age_quarters.clone(),
            stocks: StocksView {
                grain_g: s.grain_stock_g.to_string(),
                granary_capacity_g: s.granary_cap_g.to_string(),
                crop_biomass_g: s.crop_biomass_g.to_string(),
                forest_m3: s.forest_m3,
                timber_m3: s.timber_m3,
                stone_deposit_kg: s.stone_deposit_kg,
                stone_kg: s.stone_kg,
                tools_units: s.tools_units,
                cultivated_ha: s.cultivated_ha,
                arable_ha: s.arable_ha,
                knowledge_stock: s.knowledge_stock,
            },
            climate_w: s.climate_w,
            soil_fertility: s.soil_fertility,
            institutions: [
                s.inst.central,
                s.inst.participation,
                s.inst.administration,
                s.inst.redistribution,
                s.inst.autonomy,
            ],
            archetype: s.inst.archetype(),
            next_labor_target: s.labor_alloc.values(),
            last: observations.map(|o| o.settlements[index].clone()),
        })
        .collect();
    RenderSnapshotV2 {
        protocol: RENDER_SNAPSHOT_V2,
        world_id: world.world_id(),
        version: world.tick(),
        population: state
            .settlements
            .iter()
            .map(|s| i128::from(s.population()))
            .sum::<i128>()
            .to_string(),
        grain_g: state
            .settlements
            .iter()
            .map(|s| i128::from(s.grain_stock_g))
            .sum::<i128>()
            .to_string(),
        public_reserve: world.config().factor_granary_reserve,
        grain_scarcity_index: state.grain_scarcity_index,
        forest_capacity_m3: world.config().forest_max_m3,
        season_next: world.tick() % 4,
        last_completed_quarter: last.map(|q| q.quarter),
        settlements,
    }
}
