//! B1: Shadow-layer political entities (`Polity`) and ownership registry.
//!
//! All state here is explicitly tagged as isolated prototype shadow state and
//! never mutates frozen `MODEL V2.5.1` accounts (`C/P/A/R/U`).

use crate::topology::{
    BPS_SCALE, GovernanceTopology, Season, SettlementId, TopologyError, proximity_bps,
    step_control_bps, target_control_bps,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub struct PolityId(pub u64);

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum ControllerKind {
    Human,
    Ai,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum StrategicProfile {
    FoodSecurity,
    CooperativeNetwork,
    KnowledgeExpansion,
    StableGovernance,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct GovernanceAuthority {
    pub can_set_shadow_reserve_target: bool,
    pub can_propose_decree: bool,
    pub can_set_corridor_intent: bool,
    pub can_choose_situation_option: bool,
    pub can_configure_automation: bool,
}

impl GovernanceAuthority {
    #[must_use]
    pub const fn full_human() -> Self {
        Self {
            can_set_shadow_reserve_target: true,
            can_propose_decree: true,
            can_set_corridor_intent: true,
            can_choose_situation_option: true,
            can_configure_automation: true,
        }
    }

    #[must_use]
    pub const fn standard_ai() -> Self {
        Self {
            can_set_shadow_reserve_target: true,
            can_propose_decree: true,
            can_set_corridor_intent: true,
            can_choose_situation_option: true,
            // AI is strictly forbidden from altering human delegation rules.
            can_configure_automation: false,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum PolityError {
    DuplicatePolity(PolityId),
    EmptyMembers(PolityId),
    CapitalNotMember {
        polity: PolityId,
        capital: SettlementId,
    },
    SettlementAlreadyOwned {
        settlement: SettlementId,
        owner: PolityId,
    },
    UnknownSettlement(SettlementId),
    UnknownPolity(PolityId),
    LegitimacyOutOfBounds(i64),
    ControlOutOfBounds(i64),
    Topology(TopologyError),
}

impl From<TopologyError> for PolityError {
    fn from(value: TopologyError) -> Self {
        Self::Topology(value)
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ShadowPolity {
    pub id: PolityId,
    pub name: String,
    pub controller: ControllerKind,
    pub profile: StrategicProfile,
    pub capital: SettlementId,
    pub members: BTreeSet<SettlementId>,
    pub authority: GovernanceAuthority,
    /// Legitimacy in `0..=10000` bps.
    pub legitimacy_bps: i64,
    /// Per-member shadow control in `0..=10000` bps.
    pub control_bps: BTreeMap<SettlementId, i64>,
    /// Per-member approved shadow control modifier in `-5000..=5000` bps.
    pub control_modifier_bps: BTreeMap<SettlementId, i64>,
    /// Shadow reserve target ratio in `0..=10000` bps per settlement (PROPOSED prototype state).
    pub shadow_reserve_target_bps: BTreeMap<SettlementId, i64>,
}

impl ShadowPolity {
    #[must_use]
    pub fn owns(&self, settlement: SettlementId) -> bool {
        self.members.contains(&settlement)
    }

    #[must_use]
    pub fn mean_control_bps(&self) -> i64 {
        if self.members.is_empty() {
            return 0;
        }
        let sum: i128 = self
            .members
            .iter()
            .map(|s| i128::from(*self.control_bps.get(s).unwrap_or(&0)))
            .sum();
        (sum / (self.members.len() as i128)) as i64
    }
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct PolityRegistry {
    polities: BTreeMap<PolityId, ShadowPolity>,
    ownership: BTreeMap<SettlementId, PolityId>,
}

impl PolityRegistry {
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    pub fn register(
        &mut self,
        topology: &GovernanceTopology,
        polity: ShadowPolity,
    ) -> Result<(), PolityError> {
        if self.polities.contains_key(&polity.id) {
            return Err(PolityError::DuplicatePolity(polity.id));
        }
        if polity.members.is_empty() {
            return Err(PolityError::EmptyMembers(polity.id));
        }
        if !polity.members.contains(&polity.capital) {
            return Err(PolityError::CapitalNotMember {
                polity: polity.id,
                capital: polity.capital,
            });
        }
        if !(0..=BPS_SCALE).contains(&polity.legitimacy_bps) {
            return Err(PolityError::LegitimacyOutOfBounds(polity.legitimacy_bps));
        }
        for &s in &polity.members {
            if !topology.contains_node(s) {
                return Err(PolityError::UnknownSettlement(s));
            }
            if let Some(&owner) = self.ownership.get(&s) {
                return Err(PolityError::SettlementAlreadyOwned {
                    settlement: s,
                    owner,
                });
            }
            if let Some(&ctrl) = polity.control_bps.get(&s)
                && !(0..=BPS_SCALE).contains(&ctrl)
            {
                return Err(PolityError::ControlOutOfBounds(ctrl));
            }
        }
        for &s in &polity.members {
            self.ownership.insert(s, polity.id);
        }
        self.polities.insert(polity.id, polity);
        Ok(())
    }

    #[must_use]
    pub fn get(&self, id: PolityId) -> Option<&ShadowPolity> {
        self.polities.get(&id)
    }

    pub fn get_mut(&mut self, id: PolityId) -> Option<&mut ShadowPolity> {
        self.polities.get_mut(&id)
    }

    #[must_use]
    pub fn owner_of(&self, settlement: SettlementId) -> Option<PolityId> {
        self.ownership.get(&settlement).copied()
    }

    pub fn iter(&self) -> impl Iterator<Item = (&PolityId, &ShadowPolity)> {
        self.polities.iter()
    }

    /// Advance shadow control for all registered polities by one quarter.
    pub fn step_all_control(
        &mut self,
        topology: &mut GovernanceTopology,
        season: Season,
        alpha_bps: i64,
    ) -> Result<(), PolityError> {
        let ids: Vec<PolityId> = self.polities.keys().copied().collect();
        for id in ids {
            let capital = self.polities[&id].capital;
            let distances = topology.distances_from(capital, season)?.clone();
            let polity = self.polities.get_mut(&id).expect("polity exists");
            let members: Vec<SettlementId> = polity.members.iter().copied().collect();
            for s in members {
                let d = distances.get(&s).copied().flatten();
                let prox = proximity_bps(d);
                let modifier = polity.control_modifier_bps.get(&s).copied().unwrap_or(0);
                let target = target_control_bps(prox, modifier);
                let current = polity.control_bps.get(&s).copied().unwrap_or(prox);
                let next = step_control_bps(current, target, alpha_bps)?;
                polity.control_bps.insert(s, next);
            }
        }
        Ok(())
    }

    /// Build the default prototype scenario: River Bend League (Human: 101, 102, 105)
    /// vs Eastern Foothill Confederation (AI: 103, 104, 106).
    /// Explicitly labeled as prototype scenario data, not historical fact.
    pub fn scenario_river_polities(topology: &GovernanceTopology) -> Result<Self, PolityError> {
        let mut reg = Self::new();
        reg.register(
            topology,
            ShadowPolity {
                id: PolityId(1),
                name: "河湾共同体（原型剧本）".to_string(),
                controller: ControllerKind::Human,
                profile: StrategicProfile::FoodSecurity,
                capital: SettlementId(101),
                members: [SettlementId(101), SettlementId(102), SettlementId(105)]
                    .into_iter()
                    .collect(),
                authority: GovernanceAuthority::full_human(),
                legitimacy_bps: 7200,
                control_bps: [
                    (SettlementId(101), 10000),
                    (SettlementId(102), 7000),
                    (SettlementId(105), 8200),
                ]
                .into_iter()
                .collect(),
                control_modifier_bps: BTreeMap::new(),
                shadow_reserve_target_bps: [
                    (SettlementId(101), 3000),
                    (SettlementId(102), 2500),
                    (SettlementId(105), 2500),
                ]
                .into_iter()
                .collect(),
            },
        )?;
        reg.register(
            topology,
            ShadowPolity {
                id: PolityId(2),
                name: "东麓自治联盟（原型剧本）".to_string(),
                controller: ControllerKind::Ai,
                profile: StrategicProfile::CooperativeNetwork,
                capital: SettlementId(104),
                members: [SettlementId(103), SettlementId(104), SettlementId(106)]
                    .into_iter()
                    .collect(),
                authority: GovernanceAuthority::standard_ai(),
                legitimacy_bps: 6800,
                control_bps: [
                    (SettlementId(104), 10000),
                    (SettlementId(103), 7400),
                    (SettlementId(106), 6800),
                ]
                .into_iter()
                .collect(),
                control_modifier_bps: BTreeMap::new(),
                shadow_reserve_target_bps: [
                    (SettlementId(103), 2500),
                    (SettlementId(104), 3000),
                    (SettlementId(106), 2200),
                ]
                .into_iter()
                .collect(),
            },
        )?;
        Ok(reg)
    }
}
