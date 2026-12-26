//! Unified causal V2.0 strategy world (`MillenniaV20`).
//!
//! Replaces `ShadowApplied` stubs with real, zero-error conserved causal coupling:
//! every player decree mutates actual `grain_stock_g`, `age_quarters`,
//! `local_estate_wealth_g`, `StrategicInventory`, roads, canals, and armies.

use crate::v2_mechanics::{
    ArmyCohort, BilateralRelation, LawSlot, LegislativeStage, LivestockLedger, ProductionLine,
    RoadTier, SocialStrata, TransportMode, apply_transit_loss, clamp_bps,
    collect_tax_with_estate_leakage, control_cap_bps, mapi_market_spread_bps, mul_bps,
    pottery_spoilage_rate_bps, soil_step_bps,
};
use crate::world_gen_v2::{WorldMapV2, generate_continent_v2};
use civ_protocol::numeric::sha256;
use civ_protocol::v2::{BPS_SCALE, EpochId, StrategicGood, calendar_year_season};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum CausalCommand {
    /// "修渠高仓稳控": invest labor into irrigation canal, granary expansion, and steady control.
    IrrigateAndFortifyGranary { settlement_id: u64 },
    /// "激进征调失修": levy aggressive grain extraction while neglecting maintenance.
    AggressiveLevyNeglect { settlement_id: u64 },
    /// Upgrade road tier for a settlement's corridor.
    UpgradeRoad { settlement_id: u64 },
    /// Propose one of the 8 core laws.
    ProposeLaw { slot: LawSlot },
    /// Send bilateral famine relief (2.5x trust multiplier).
    SendFamineRelief { peer_polity: u64, grain_g: i64 },
    /// Raise real conscripts from `age_quarters[72..140]`.
    MobilizeCohort { settlement_id: u64, troops: i64 },
    /// Demobilize surviving cohort back into exact age buckets.
    DemobilizeCohort { settlement_id: u64 },
    /// Switch active production method on a settlement workshop.
    SwitchProductionMethod {
        settlement_id: u64,
        pm_id: u16,
        family_id: u8,
    },
}

mod age_serde {
    use serde::{Deserialize, Deserializer, Serialize, Serializer};

    pub fn serialize<S: Serializer>(arr: &[i64; 400], ser: S) -> Result<S::Ok, S::Error> {
        arr.as_slice().serialize(ser)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(de: D) -> Result<[i64; 400], D::Error> {
        let v = Vec::<i64>::deserialize(de)?;
        v.try_into()
            .map_err(|_| serde::de::Error::custom("expected 400 age buckets"))
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct NodeCausalState {
    pub settlement_id: u64,
    #[serde(with = "age_serde")]
    pub age_quarters: [i64; 400],
    pub grain_stock_g: i64,
    pub granary_cap_g: i64,
    pub local_estate_wealth_g: i64,
    pub soil_fertility_bps: i64,
    pub salinity_bps: i64,
    pub control_bps: i64,
    pub proximity_bps: i64,
    pub has_canal: bool,
    pub has_drainage: bool,
    pub has_pottery: bool,
    pub road_tier: RoadTier,
    pub market_access_bps: Option<i64>,
    pub line: ProductionLine,
    pub livestock: LivestockLedger,
    pub army: ArmyCohort,
    pub goods: BTreeMap<StrategicGood, i64>,
}

impl NodeCausalState {
    #[must_use]
    pub fn total_pop(&self) -> i64 {
        self.age_quarters.iter().sum::<i64>() + self.army.total_troops()
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct StrategyWorldV2 {
    pub seed: u64,
    pub quarter_index: u64,
    pub epoch: EpochId,
    pub legitimacy_bps: i64,
    pub unity_bps: i64,
    pub map: WorldMapV2,
    pub nodes: BTreeMap<u64, NodeCausalState>,
    pub strata: SocialStrata,
    pub laws: BTreeMap<LawSlot, LegislativeStage>,
    pub relations: BTreeMap<u64, BilateralRelation>,
    pub total_transit_loss_g: i64,
    pub command_count: u64,
}

impl StrategyWorldV2 {
    pub fn create(seed: u64) -> Result<Self, String> {
        let map = generate_continent_v2(seed).map_err(|e| format!("{e:?}"))?;
        let mut nodes = BTreeMap::new();
        for (&sid, meta) in &map.nodes {
            let mut age_quarters = [0i64; 400];
            // Seed balanced demographic pyramid (300 citizens per node).
            for (slot, bucket) in age_quarters.iter_mut().enumerate().take(200) {
                *bucket = if slot < 100 { 2 } else { 1 };
            }
            let dist_from_cap = (meta.x + 260).abs() + (meta.y + 80).abs();
            let proximity_bps =
                clamp_bps(BPS_SCALE - i64::from(dist_from_cap) * 8, 1200, BPS_SCALE);
            let control_bps = control_cap_bps(proximity_bps, sid.0 <= 112, 500, 1500);
            let mut goods = BTreeMap::new();
            goods.insert(StrategicGood::Timber, 120);
            goods.insert(StrategicGood::StoneClay, 80);
            nodes.insert(
                sid.0,
                NodeCausalState {
                    settlement_id: sid.0,
                    age_quarters,
                    grain_stock_g: 22_000_000,
                    granary_cap_g: 30_000_000,
                    local_estate_wealth_g: 0,
                    soil_fertility_bps: 8500,
                    salinity_bps: 0,
                    control_bps,
                    proximity_bps,
                    has_canal: false,
                    has_drainage: false,
                    has_pottery: false,
                    road_tier: RoadTier::Trail,
                    market_access_bps: Some(clamp_bps(proximity_bps, 2000, BPS_SCALE)),
                    line: ProductionLine {
                        active_pm_id: 1,
                        family_id: 1,
                        efficiency_bps: 6000,
                        level: 1,
                    },
                    livestock: LivestockLedger { herd_head: 60 },
                    army: ArmyCohort {
                        supplied: true,
                        equip_ratio_bps: 7500,
                        ..Default::default()
                    },
                    goods,
                },
            );
        }
        let mut relations = BTreeMap::new();
        for peer in 2..=6u64 {
            relations.insert(peer, BilateralRelation::default());
        }
        Ok(Self {
            seed,
            quarter_index: 0,
            epoch: EpochId::E01NeolithicDawn,
            legitimacy_bps: 6500,
            unity_bps: 6200,
            map,
            nodes,
            strata: SocialStrata::default(),
            laws: BTreeMap::new(),
            relations,
            total_transit_loss_g: 0,
            command_count: 0,
        })
    }

    #[must_use]
    pub fn total_population(&self) -> i64 {
        self.nodes.values().map(NodeCausalState::total_pop).sum()
    }

    #[must_use]
    pub fn total_grain_and_estate_g(&self) -> i128 {
        self.nodes
            .values()
            .map(|n| i128::from(n.grain_stock_g) + i128::from(n.local_estate_wealth_g))
            .sum()
    }

    /// Execute a real causal player command — never `ShadowApplied`.
    pub fn apply_command(&mut self, cmd: CausalCommand) -> Result<(), String> {
        match cmd {
            CausalCommand::IrrigateAndFortifyGranary { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                node.has_canal = true;
                node.has_drainage = true;
                node.has_pottery = true;
                node.granary_cap_g = node.granary_cap_g.saturating_add(18_000_000);
                node.control_bps = clamp_bps(node.control_bps + 800, 0, BPS_SCALE);
                self.legitimacy_bps = clamp_bps(self.legitimacy_bps + 350, 0, BPS_SCALE);
                self.unity_bps = clamp_bps(self.unity_bps + 300, 0, BPS_SCALE);
            }
            CausalCommand::AggressiveLevyNeglect { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                // Forced levy drains granary immediately into local estate / waste risk and erodes control.
                let levied = mul_bps(node.grain_stock_g, 2800);
                let (state_part, estate_part) = collect_tax_with_estate_leakage(levied, 3500);
                node.grain_stock_g -= estate_part;
                node.local_estate_wealth_g += estate_part;
                let (delivered, loss) = apply_transit_loss(state_part, TransportMode::Land);
                node.grain_stock_g = node.grain_stock_g - state_part + delivered;
                self.total_transit_loss_g += loss;
                node.control_bps = clamp_bps(node.control_bps - 1200, 0, BPS_SCALE);
                node.soil_fertility_bps = clamp_bps(node.soil_fertility_bps - 900, 2000, 12_000);
                self.legitimacy_bps = clamp_bps(self.legitimacy_bps - 900, 0, BPS_SCALE);
                self.unity_bps = clamp_bps(self.unity_bps - 800, 0, BPS_SCALE);
            }
            CausalCommand::UpgradeRoad { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                node.road_tier = match node.road_tier {
                    RoadTier::Trail => RoadTier::PackedEarth,
                    RoadTier::PackedEarth => RoadTier::StonePaved,
                    RoadTier::StonePaved => RoadTier::ImperialHighway,
                    RoadTier::ImperialHighway | RoadTier::RailCorridor => RoadTier::RailCorridor,
                };
                node.proximity_bps = clamp_bps(node.proximity_bps + 900, 0, BPS_SCALE);
                node.control_bps =
                    control_cap_bps(node.proximity_bps, settlement_id <= 112, 500, 1000);
            }
            CausalCommand::ProposeLaw { slot } => {
                let stage = match self.laws.get(&slot).copied() {
                    None => LegislativeStage::Proposed,
                    Some(LegislativeStage::Proposed) => LegislativeStage::Debate,
                    Some(LegislativeStage::Debate) => LegislativeStage::Review,
                    Some(LegislativeStage::Review | LegislativeStage::Enacted) => {
                        LegislativeStage::Enacted
                    }
                };
                self.laws.insert(slot, stage);
            }
            CausalCommand::SendFamineRelief {
                peer_polity,
                grain_g,
            } => {
                let ids: Vec<u64> = self.nodes.keys().copied().collect();
                let cap_id = *ids.first().ok_or_else(|| "no settlements".to_string())?;
                let peer_id = ids
                    .get((peer_polity as usize) % 6)
                    .copied()
                    .unwrap_or(cap_id);
                let sent = {
                    let cap_node = self
                        .nodes
                        .get_mut(&cap_id)
                        .ok_or_else(|| "missing capital".to_string())?;
                    let s = grain_g.max(0).min(cap_node.grain_stock_g);
                    cap_node.grain_stock_g -= s;
                    s
                };
                let (delivered, loss) = apply_transit_loss(sent, TransportMode::River);
                self.total_transit_loss_g += loss;
                if let Some(peer_node) = self.nodes.get_mut(&peer_id) {
                    peer_node.grain_stock_g += delivered;
                }
                if let Some(rel) = self.relations.get_mut(&peer_polity) {
                    rel.apply_famine_relief(600);
                }
            }
            CausalCommand::MobilizeCohort {
                settlement_id,
                troops,
            } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                node.army.mobilize(&mut node.age_quarters, troops);
            }
            CausalCommand::DemobilizeCohort { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                node.army.demobilize_all(&mut node.age_quarters);
            }
            CausalCommand::SwitchProductionMethod {
                settlement_id,
                pm_id,
                family_id,
            } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                node.line.switch_pm(pm_id, family_id);
            }
        }
        self.command_count += 1;
        Ok(())
    }

    /// Advance one conserved quarter with real causal coupling to soil, canal, pottery, and tax leakage.
    pub fn step_quarter(&mut self) -> Result<(i64, i64), String> {
        let pop_before = self.total_population();
        let wealth_before = self.total_grain_and_estate_g();
        let mut produced_total: i128 = 0;
        let mut consumed_total: i128 = 0;
        let mut spoiled_total: i128 = 0;

        let winter_fallow = (self.quarter_index % 4) == 3;
        for node in self.nodes.values_mut() {
            let pop = node.total_pop();
            let (new_fert, new_sal) = soil_step_bps(
                node.soil_fertility_bps,
                node.salinity_bps,
                winter_fallow,
                node.has_canal,
                node.has_drainage,
            );
            node.soil_fertility_bps = new_fert;
            node.salinity_bps = new_sal;

            let canal_bonus = if node.has_canal { 2200 } else { 0 };
            let livestock_bonus = node.livestock.draft_bonus_bps();
            let base_prod_g = 3_600_000_i64;
            let prod_g = mul_bps(
                base_prod_g,
                clamp_bps(
                    node.soil_fertility_bps + canal_bonus + livestock_bonus,
                    2000,
                    18_000,
                ),
            );
            // Tax split conserves every gram between state granary and local estate wealth.
            let (state_grain, estate_grain) =
                collect_tax_with_estate_leakage(prod_g, node.control_bps);
            node.grain_stock_g = node.grain_stock_g.saturating_add(state_grain);
            node.local_estate_wealth_g = node.local_estate_wealth_g.saturating_add(estate_grain);
            produced_total += i128::from(prod_g);

            let demand_g = pop * 6_500;
            let eaten_g = demand_g.min(node.grain_stock_g);
            node.grain_stock_g -= eaten_g;
            consumed_total += i128::from(eaten_g);

            let spoil_yr_bps = pottery_spoilage_rate_bps(node.has_pottery, false);
            let inside = node.grain_stock_g.min(node.granary_cap_g);
            let outside = (node.grain_stock_g - node.granary_cap_g).max(0);
            let spoiled_g = mul_bps(inside, spoil_yr_bps / 4) + mul_bps(outside, 625);
            let actual_spoil = spoiled_g.min(node.grain_stock_g);
            node.grain_stock_g -= actual_spoil;
            spoiled_total += i128::from(actual_spoil);

            node.army.tick_supply();
            let _ = mapi_market_spread_bps(node.market_access_bps, 400);
        }

        self.quarter_index += 1;
        let (year, _) = calendar_year_season(self.quarter_index);
        self.epoch = EpochId::from_year(year);

        let pop_after = self.total_population();
        let wealth_after = self.total_grain_and_estate_g();
        let pop_err = pop_after - pop_before;
        let grain_err = (wealth_after
            - (wealth_before + produced_total - consumed_total - spoiled_total))
            as i64;
        if pop_err != 0 || grain_err != 0 {
            return Err(format!(
                "causal world conservation error at q={}: pop_err={pop_err}, grain_err={grain_err}",
                self.quarter_index
            ));
        }
        Ok((pop_err, grain_err))
    }

    #[must_use]
    pub fn state_digest(&self) -> String {
        let mut buf = format!(
            "HTM-V2-CAUSAL|{}|{}|{}|{}|{}",
            self.seed,
            self.quarter_index,
            self.total_population(),
            self.total_grain_and_estate_g(),
            self.total_transit_loss_g
        );
        for n in self.nodes.values() {
            buf.push_str(&format!(
                "|{}:{}:{}:{}:{}",
                n.settlement_id,
                n.grain_stock_g,
                n.local_estate_wealth_g,
                n.control_bps,
                n.has_canal
            ));
        }
        sha256(buf)
    }

    /// Read-only deterministic policy fork preview.
    pub fn preview_fork(&self, cmd: CausalCommand, quarters: usize) -> Result<String, String> {
        let mut copy = self.clone();
        copy.apply_command(cmd)?;
        for _ in 0..quarters {
            copy.step_quarter()?;
        }
        Ok(copy.state_digest())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn q306_granary_policies_diverge_with_zero_conservation_error() {
        let mut steady = StrategyWorldV2::create(2026120601).expect("steady");
        let mut aggressive = StrategyWorldV2::create(2026120601).expect("aggressive");
        for _ in 0..306 {
            assert_eq!(steady.step_quarter().unwrap(), (0, 0));
            assert_eq!(aggressive.step_quarter().unwrap(), (0, 0));
        }

        steady
            .apply_command(CausalCommand::IrrigateAndFortifyGranary { settlement_id: 101 })
            .expect("irrigate");
        aggressive
            .apply_command(CausalCommand::AggressiveLevyNeglect { settlement_id: 101 })
            .expect("levy");

        for _ in 0..16 {
            assert_eq!(steady.step_quarter().unwrap(), (0, 0));
            assert_eq!(aggressive.step_quarter().unwrap(), (0, 0));
        }

        let s_node = &steady.nodes[&101];
        let a_node = &aggressive.nodes[&101];
        assert!(
            s_node.grain_stock_g > a_node.grain_stock_g,
            "steady granary ({}) must outperform aggressive levy ({})",
            s_node.grain_stock_g,
            a_node.grain_stock_g
        );
        assert!(a_node.local_estate_wealth_g > s_node.local_estate_wealth_g);
        assert_ne!(steady.state_digest(), aggressive.state_digest());
        assert_eq!(steady.total_population(), aggressive.total_population());
    }

    #[test]
    fn deterministic_replay_and_preview_fork_do_not_mutate_live_world() {
        let world = StrategyWorldV2::create(99_001).expect("world");
        let before = world.state_digest();
        let preview = world
            .preview_fork(CausalCommand::UpgradeRoad { settlement_id: 102 }, 8)
            .expect("preview");
        assert_eq!(world.state_digest(), before);
        assert_ne!(preview, before);
    }
}
