//! `civ-gameplay-proto`: Isolated V0.1.2 Grand Strategy Gameplay Sandbox (`DEC-0016` Track B).
//!
//! Strictly read-only over frozen `civ-core` (`MODEL V2.5.1` / `RNG V1` / `QA1` / `SAVE V2`).

pub mod ai_empires;
pub mod ai_planner;
pub mod automation;
mod briefing;
pub mod causal_world;
pub mod china_campaign_v4;
pub mod china_goods;
pub mod china_topo_216;
pub mod council;
pub mod decision;
pub mod diplomacy_war_secession;
pub mod epoch_campaign;
pub mod events_epochs_civ;
pub mod focus_tree_hoi4;
pub mod generated_china_216;
pub mod generated_goods_v4;
mod grants;
pub mod ledger;
pub mod market_vic3;
pub mod politics_vic3;
pub mod polity;
pub mod replay;
pub mod river_compact;
pub mod river_works;
pub mod rng;
pub mod situation;
pub mod topology;
pub mod v2_mechanics;
pub mod v3_s1_group_a;
pub mod v3_s1_group_b;
pub mod v3_s1_group_c;
pub mod v3_s1_group_d;
pub mod v3_stage1_catalog;
pub mod v3_stage1_types;
pub mod world_gen_v2;

use crate::ai_planner::{FrozenSettlementSnapshot, FrozenWorldView};
use crate::topology::SettlementId;
use civ_core::runtime::World;
use std::collections::BTreeMap;

/// Read-only adapter from frozen `civ-core::runtime::World` into `FrozenWorldView`.
///
/// Never mutates `World`, never consumes `RNG V1`, and marks absent market spread
/// data explicitly as `None` (`UNKNOWN`) per `M1-S05`.
#[must_use]
pub fn observe_frozen_world(
    world: &World,
    world_seed: u64,
    science_hash: String,
) -> FrozenWorldView {
    let state = world.state();
    let last_obs = world.history().last().and_then(|q| q.observations.as_ref());
    let mut net_mig: BTreeMap<u64, i64> = BTreeMap::new();
    if let Some(obs) = last_obs {
        for m in &obs.migrations {
            *net_mig.entry(m.from_id).or_insert(0) -= i64::from(m.people);
            *net_mig.entry(m.to_id).or_insert(0) += i64::from(m.people);
        }
    }

    let mut settlements = BTreeMap::new();
    for (index, s) in state.settlements.iter().enumerate() {
        let (last_prod, last_mkt, last_cons, last_mig) = match last_obs {
            Some(obs) => {
                let sv = &obs.settlements[index];
                let prod = sv.grain_produced_g.parse::<i64>().ok();
                let cons = sv.grain_consumed_g.parse::<i64>().ok();
                let m_in = sv.market_in_g.parse::<i64>().ok();
                let m_out = sv.market_out_g.parse::<i64>().ok();
                let m_net = m_in.zip(m_out).map(|(i, o)| i.saturating_sub(o));
                let mig = Some(net_mig.get(&s.settlement_id).copied().unwrap_or(0));
                (prod, m_net, cons, mig)
            }
            None => (None, None, None, None),
        };
        let inst_bps = [
            (s.inst.central * 10_000.0).round() as i64,
            (s.inst.participation * 10_000.0).round() as i64,
            (s.inst.administration * 10_000.0).round() as i64,
            (s.inst.redistribution * 10_000.0).round() as i64,
            (s.inst.autonomy * 10_000.0).round() as i64,
        ];
        settlements.insert(
            SettlementId(s.settlement_id),
            FrozenSettlementSnapshot {
                settlement_id: SettlementId(s.settlement_id),
                population: s.population(),
                grain_stock_g: s.grain_stock_g,
                granary_cap_g: s.granary_cap_g,
                last_production_g: last_prod,
                last_market_net_g: last_mkt,
                last_consumption_g: last_cons,
                last_net_migration: last_mig,
                // No authoritative bilateral spread in frozen MODEL V2.5.1 -> explicit UNKNOWN.
                market_spread_bps: None,
                institutions_bps: inst_bps,
                granary_spoilage_bps: 200,
                overflow_spoilage_bps: 1500,
            },
        );
    }

    FrozenWorldView {
        world_id: world.world_id(),
        world_seed,
        quarter: world.tick(),
        science_snapshot_hash: science_hash,
        settlements,
    }
}
pub mod runtime;
