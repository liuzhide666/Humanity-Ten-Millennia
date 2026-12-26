//! V3.0 Stage 1 (`6000 BCE` starting first-millennium arc: Late Neolithic ->
//! Early Slave-Owner City-States, strictly pre-Feudal) types and conserved ledger.
//!
//! Historical note: Real-world archaeology places early Neolithic farming villages
//! (Peiligang/Yangshao/Hemudu/Ubaid) around 6000–4500 BCE and urban slave-owning
//! Bronze Age states (Uruk/Sumer/Old Kingdom/Shang) around 3500–1200 BCE. This
//! playable Stage 1 compresses the complete pre-feudal civilizational arc into
//! the first 1,000-year node for rich, cohesive player progression.

use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum Stage1Domain {
    ForageDomestic,
    AgriSoil,
    HydraulicStore,
    CraftMetallurgy,
    BuildMonument,
    SlaveryCorvee,
    RitualCalendar,
    TribalLaw,
    BarterTrade,
    DiplomacyOath,
    MilitaryWar,
    LoreHealthMig,
}

impl Stage1Domain {
    pub const ALL: [Self; 12] = [
        Self::ForageDomestic,
        Self::AgriSoil,
        Self::HydraulicStore,
        Self::CraftMetallurgy,
        Self::BuildMonument,
        Self::SlaveryCorvee,
        Self::RitualCalendar,
        Self::TribalLaw,
        Self::BarterTrade,
        Self::DiplomacyOath,
        Self::MilitaryWar,
        Self::LoreHealthMig,
    ];

    #[must_use]
    pub const fn name_zh(self) -> &'static str {
        match self {
            Self::ForageDomestic => "采集渔猎与驯化",
            Self::AgriSoil => "农耕休耕与地力",
            Self::HydraulicStore => "大河水工与仓储",
            Self::CraftMetallurgy => "陶作石木与青铜",
            Self::BuildMonument => "村社营建与巨构",
            Self::SlaveryCorvee => "奴隶徭役与阶层",
            Self::RitualCalendar => "祭祀神权与历法",
            Self::TribalLaw => "部落公议与早法",
            Self::BarterTrade => "易物早市与漕运",
            Self::DiplomacyOath => "血盟朝贡与邦交",
            Self::MilitaryWar => "部落武装与掠俘",
            Self::LoreHealthMig => "史诗医疗与迁徙",
        }
    }

    #[must_use]
    pub const fn short_zh(self) -> &'static str {
        match self {
            Self::ForageDomestic => "采猎驯化",
            Self::AgriSoil => "农耕地力",
            Self::HydraulicStore => "水工仓储",
            Self::CraftMetallurgy => "陶石青铜",
            Self::BuildMonument => "营建巨构",
            Self::SlaveryCorvee => "奴隶徭役",
            Self::RitualCalendar => "祭祀历法",
            Self::TribalLaw => "公议早法",
            Self::BarterTrade => "易物早市",
            Self::DiplomacyOath => "血盟外交",
            Self::MilitaryWar => "武装掠俘",
            Self::LoreHealthMig => "史诗医疗",
        }
    }
}

#[must_use]
pub const fn stage1_phase_name_zh(phase: u8) -> &'static str {
    match phase {
        0 => "晚石器聚落",
        1 => "新石器定居",
        2 => "陶作水利期",
        3 => "铜石并用期",
        4 => "酋邦盟誓期",
        _ => "早期奴隶城邦",
    }
}

/// Real mechanical deltas executed when a player triggers a Stage 1 action.
/// All grain & population changes flow through conserved ledgers (`0` drift).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Stage1Effect {
    pub grain_delta_t: i64,
    pub granary_cap_t: i64,
    pub soil_bps: i64,
    pub salinity_bps: i64,
    pub control_bps: i64,
    pub loyalty_bps: i64,
    pub treasury_delta: i64,
    pub legitimacy_bps: i64,
    pub unity_bps: i64,
    pub radicals_bps: i64,
    pub loyalists_bps: i64,
    pub era_score: i64,
    pub civic_points: i64,
    pub slave_delta: i64,
    pub corvee_delta: i64,
    pub piety_bps: i64,
    pub cowrie_delta: i64,
    pub timber_delta: i64,
    pub stone_delta: i64,
    pub copper_delta: i64,
    pub tin_delta: i64,
    pub army_org_bps: i64,
    pub trust_bps: i64,
    pub token_upgrade: bool,
    pub build_canal: bool,
    pub build_drainage: bool,
    pub build_pottery: bool,
    pub build_fort: bool,
    pub upgrade_road: bool,
    pub build_wonder: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Stage1ActionDef {
    pub id: &'static str,
    pub domain: Stage1Domain,
    /// `0=晚石器`, `1=新石器定居`, `2=陶作水利`, `3=铜石并用`, `4=酋邦盟誓`, `5=奴隶主城邦`.
    pub phase: u8,
    pub title_zh: &'static str,
    pub desc_zh: &'static str,
    pub treasury_cost: i64,
    pub grain_cost_t: i64,
    pub corvee_cost: i64,
    pub cooldown_q: u32,
    pub effect: Stage1Effect,
}

/// Persistent per-polity Stage 1 social, labor, ritual & proto-money state.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Stage1State {
    /// Abstract enslaved labor cohort tracked independently from free `age_quarters`
    /// so `total_population()` conservation remains exact (`0` phantom citizens).
    pub slaves_total: i64,
    /// Available seasonal corvée labor-units drawn from free commoners & dependents.
    pub corvee_pool: i64,
    /// Temple piety & ancestral ritual authority (`0..=10_000 bps`).
    pub temple_piety_bps: i64,
    /// Proto-currency reserve (cowrie shells, salt cakes, weighed copper bars).
    pub cowrie_credit: i64,
    /// Clay token / bullae accounting tier (`0..=5`, directly reduces tax leakage!).
    pub clay_token_level: u8,
    /// Current social evolution sub-phase (`0..=5`, strictly pre-feudal).
    pub stage1_phase: u8,
    /// Per-action remaining cooldown in quarters.
    pub cooldowns: BTreeMap<String, u32>,
    /// Distinct actions enacted at least once.
    pub executed_ids: BTreeSet<String>,
    /// Total cumulative executions across the polity's history.
    pub total_executions: u32,
}

impl Default for Stage1State {
    fn default() -> Self {
        Self {
            slaves_total: 12,
            corvee_pool: 40,
            temple_piety_bps: 4200,
            cowrie_credit: 60,
            clay_token_level: 0,
            stage1_phase: 0,
            cooldowns: BTreeMap::new(),
            executed_ids: BTreeSet::new(),
            total_executions: 0,
        }
    }
}

impl Stage1State {
    /// Unified hard ceiling for `corvee_pool` across ticks and decrees.
    pub const CORVEE_SOFT_CAP: i64 = 120;
    pub const CORVEE_HARD_CAP: i64 = 400;

    /// Single authoritative mapping from distinct executed decree count to Stage-1 sub-phase.
    #[must_use]
    pub const fn phase_for_executed_count(count: usize) -> u8 {
        if count >= 110 {
            5
        } else if count >= 75 {
            4
        } else if count >= 45 {
            3
        } else if count >= 24 {
            2
        } else if count >= 10 {
            1
        } else {
            0
        }
    }

    pub fn tick_quarter(&mut self) {
        let mut expired = Vec::new();
        for (id, cd) in &mut self.cooldowns {
            if *cd <= 1 {
                expired.push(id.clone());
            } else {
                *cd -= 1;
            }
        }
        for id in expired {
            self.cooldowns.remove(&id);
        }
        // Replenish baseline seasonal corvée pool gently up to the soft cap (120).
        if self.corvee_pool < Self::CORVEE_SOFT_CAP {
            let bonus = (self.slaves_total.max(0) / 12).min(24);
            self.corvee_pool = self
                .corvee_pool
                .saturating_add(6 + bonus)
                .min(Self::CORVEE_SOFT_CAP);
        }
        // Advance sub-phase naturally based on distinct actions completed (strictly pre-feudal!).
        self.stage1_phase = Self::phase_for_executed_count(self.executed_ids.len());
    }

    /// Tax leakage reduction unlocked by clay tokens / bullae accounting (`+220 bps/tier`, max `1100 bps`).
    #[must_use]
    pub const fn accounting_control_bonus_bps(&self) -> i64 {
        let clamped = if self.clay_token_level > 5 {
            5
        } else {
            self.clay_token_level
        };
        (clamped as i64) * 220
    }
}
