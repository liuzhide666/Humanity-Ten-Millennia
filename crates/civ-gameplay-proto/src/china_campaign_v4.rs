//! V4.0 China Feudal Grand Strategy Campaign Engine (Phases 2–4: 6000 BCE – 1 CE).
//!
//! Integrates 6 institutional eras, 6 historical bookmarks, 5-state zero-reset dynastic cycle,
//! 12 interlocking law slots with second-order tradeoffs, 6 orthogonal Hundred Schools debates
//! with limited court promises, conserved magnate tax leakage, 8-character court rosters,
//! Sunzi 5 spies, Hezong/Lianheng explainable utility AI, 6 hydraulic megaprojects, pontoon
//! bridge logistics, and 6 scenarios (including the 3 V3.2 River Compact prototypes).

use crate::china_goods::{ChinaGood, ChinaGoodsLedger};
use crate::china_topo_216::{
    ChinaNodeState, ChinaTopology216, CoarseAgeBuckets, MAX_CORE_CHARS_PER_POLITY, SchoolV4,
    StratumV4, V4AtomicOp, shangji_factor_graph_suspicion, split_tax_conserved,
};
use crate::generated_china_216::{CHINA_216_NODES, RiverDiversionState};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

pub const TOTAL_CAMPAIGN_QUARTERS: u64 = 24_000;
pub const ERA_1_4_QUARTERS: u64 = 22_096; // 6000 BCE -> 476 BCE (5,524 yr * 4 q/yr)
pub const MAX_PROMISES_PER_SCHOOL: usize = 1;
pub const MAX_PROMISES_REALM: usize = 3;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[repr(u8)]
pub enum ChinaEra {
    E1NeolithicRiver = 1,
    E2JadeHydraulic = 2,
    E3XiaShangZhou = 3,
    E4SpringAutumn = 4,
    E5WarringStates = 5,
    E6QinHan = 6,
}

impl ChinaEra {
    #[must_use]
    pub const fn from_quarter(q: u64) -> Self {
        let year_bce = 6_000_i64 - (q as i64 / 4);
        if year_bce > 3_500 {
            Self::E1NeolithicRiver
        } else if year_bce > 1_900 {
            Self::E2JadeHydraulic
        } else if year_bce > 770 {
            Self::E3XiaShangZhou
        } else if year_bce > 475 {
            Self::E4SpringAutumn
        } else if year_bce > 221 {
            Self::E5WarringStates
        } else {
            Self::E6QinHan
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum DynasticPhase {
    Founding,
    Ascendancy,
    Consolidation,
    Turmoil,
    Realignment,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[repr(u8)]
pub enum LawSlotV4 {
    CentralPolity = 0,
    LandTenure = 1,
    TaxHousehold = 2,
    MilitaryMerit = 3,
    GranaryRelief = 4,
    CoinageMint = 5,
    StateMonopoly = 6,
    OfficialSelect = 7,
    PenalAudit = 8,
    StateIdeology = 9,
    HydraulicPass = 10,
    FrontierVassal = 11,
}

impl LawSlotV4 {
    pub const ALL: [LawSlotV4; 12] = [
        Self::CentralPolity,
        Self::LandTenure,
        Self::TaxHousehold,
        Self::MilitaryMerit,
        Self::GranaryRelief,
        Self::CoinageMint,
        Self::StateMonopoly,
        Self::OfficialSelect,
        Self::PenalAudit,
        Self::StateIdeology,
        Self::HydraulicPass,
        Self::FrontierVassal,
    ];
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum HydraulicMegaproject {
    Hangou,
    Honggou,
    Dujiangyan,
    ZhengguoCanal,
    BaiCanal,
    Lingqu,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum SpyKind {
    Local,
    Inward,
    Double,
    Doomed,
    Surviving,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SpyAgent {
    pub id: u64,
    pub owner_polity: u16,
    pub target_polity: u16,
    pub kind: SpyKind,
    pub confidence_bps: i64,
    pub poisoned: bool,
    pub active_quarters: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CourtCharacter {
    pub id: u64,
    pub name_zh: String,
    pub stratum: StratumV4,
    pub prestige: i64,
    pub talent: i64,
    pub loyalty: i64,
    pub has_leverage: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CourtPromise {
    pub school: SchoolV4,
    pub target_slot: LawSlotV4,
    pub due_quarter: u64,
    pub fulfilled: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PolityV4State {
    pub id: u16,
    pub name_zh: String,
    pub capital_node_id: u64,
    pub phase: DynasticPhase,
    pub legitimacy_bps: i64,
    pub edicts_remaining: u8,
    pub treasury_coin: i64,
    pub corvee_pool: i64,
    pub laws: [u8; 12],
    pub active_statutes: BTreeSet<u32>,
    /// 3-axis "霸王道杂之": coercion / ritual / agrarian (each 0..=10_000 bps).
    pub coercion_bps: i64,
    pub ritual_bps: i64,
    pub agrarian_bps: i64,
    pub school_influence: [i64; 6],
    pub promises: Vec<CourtPromise>,
    pub roster: Vec<CourtCharacter>,
    pub army_cohorts: i64,
    pub army_supplied: bool,
    pub has_tuntian: bool,
    pub has_pontoon: bool,
    pub hostages_held: BTreeSet<u16>,
    pub alliances: BTreeSet<u16>,
    pub war_targets: BTreeSet<u16>,
    pub merchant_state_licensed: bool,
    pub iron_brittle_penalty_bps: i64,
    pub merit_inflation_bps: i64,
}

impl PolityV4State {
    #[must_use]
    pub fn new(id: u16, name_zh: String, capital_node_id: u64) -> Self {
        let roster = vec![
            CourtCharacter {
                id: u64::from(id) * 100 + 1,
                name_zh: "冢宰".to_string(),
                stratum: StratumV4::ScholarsRitualists,
                prestige: 60,
                talent: 65,
                loyalty: 75,
                has_leverage: false,
            },
            CourtCharacter {
                id: u64::from(id) * 100 + 2,
                name_zh: "司马".to_string(),
                stratum: StratumV4::MilitaryNobility,
                prestige: 55,
                talent: 62,
                loyalty: 72,
                has_leverage: false,
            },
        ];
        Self {
            id,
            name_zh,
            capital_node_id,
            phase: DynasticPhase::Founding,
            legitimacy_bps: 7_500,
            edicts_remaining: 6,
            treasury_coin: 1_200,
            corvee_pool: 120,
            laws: [0; 12],
            active_statutes: BTreeSet::new(),
            coercion_bps: 3_500,
            ritual_bps: 4_000,
            agrarian_bps: 5_000,
            school_influence: [2_000, 1_500, 1_500, 1_500, 1_500, 2_000],
            promises: Vec::new(),
            roster,
            army_cohorts: 40,
            army_supplied: true,
            has_tuntian: false,
            has_pontoon: false,
            hostages_held: BTreeSet::new(),
            alliances: BTreeSet::new(),
            war_targets: BTreeSet::new(),
            merchant_state_licensed: false,
            iron_brittle_penalty_bps: 0,
            merit_inflation_bps: 0,
        }
    }

    pub fn add_promise(&mut self, promise: CourtPromise) -> Result<(), String> {
        let active_count = self.promises.iter().filter(|p| !p.fulfilled).count();
        if active_count >= MAX_PROMISES_REALM {
            return Err("realm court promise cap (3) reached".to_string());
        }
        let school_count = self
            .promises
            .iter()
            .filter(|p| p.school == promise.school && !p.fulfilled)
            .count();
        if school_count >= MAX_PROMISES_PER_SCHOOL {
            return Err("school court promise cap (1) reached".to_string());
        }
        self.promises.push(promise);
        Ok(())
    }

    pub fn recruit_character(&mut self, c: CourtCharacter) -> Result<(), String> {
        if self.roster.len() >= MAX_CORE_CHARS_PER_POLITY {
            return Err("core court roster cap (8) reached".to_string());
        }
        self.roster.push(c);
        Ok(())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct BookmarkDef {
    pub id: &'static str,
    pub title_zh: &'static str,
    pub start_quarter: u64,
    pub era: ChinaEra,
}

pub const CHINA_BOOKMARKS: [BookmarkDef; 6] = [
    BookmarkDef {
        id: "BM-6000",
        title_zh: "河梁晚石器",
        start_quarter: 0,
        era: ChinaEra::E1NeolithicRiver,
    },
    BookmarkDef {
        id: "BM-2300",
        title_zh: "良渚礼玉",
        start_quarter: 14_800,
        era: ChinaEra::E2JadeHydraulic,
    },
    BookmarkDef {
        id: "BM-1200",
        title_zh: "武丁商周",
        start_quarter: 19_200,
        era: ChinaEra::E3XiaShangZhou,
    },
    BookmarkDef {
        id: "BM-0770",
        title_zh: "春秋争霸",
        start_quarter: 20_920,
        era: ChinaEra::E4SpringAutumn,
    },
    BookmarkDef {
        id: "BM-0356",
        title_zh: "商鞅变法",
        start_quarter: 22_576,
        era: ChinaEra::E5WarringStates,
    },
    BookmarkDef {
        id: "BM-0202",
        title_zh: "汉初郡国",
        start_quarter: 23_192,
        era: ChinaEra::E6QinHan,
    },
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScenarioDef {
    pub id: &'static str,
    pub title_zh: &'static str,
    pub duration_quarters: u64,
    pub start_quarter: u64,
    pub focus_node_id: u64,
}

pub const CHINA_SCENARIOS: [ScenarioDef; 6] = [
    ScenarioDef {
        id: "SC-01",
        title_zh: "先修仓，还是先翻地",
        duration_quarters: 12,
        start_quarter: 0,
        focus_node_id: 1001,
    },
    ScenarioDef {
        id: "SC-02",
        title_zh: "渡口有三张契",
        duration_quarters: 8,
        start_quarter: 0,
        focus_node_id: 1020,
    },
    ScenarioDef {
        id: "SC-03",
        title_zh: "潮痕以下",
        duration_quarters: 24,
        start_quarter: 14_800,
        focus_node_id: 1085,
    },
    ScenarioDef {
        id: "SC-04",
        title_zh: "金道锡行",
        duration_quarters: 16,
        start_quarter: 19_200,
        focus_node_id: 1035,
    },
    ScenarioDef {
        id: "SC-05",
        title_zh: "合纵连横",
        duration_quarters: 24,
        start_quarter: 22_576,
        focus_node_id: 1001,
    },
    ScenarioDef {
        id: "SC-06",
        title_zh: "盐铁与瓠子",
        duration_quarters: 32,
        start_quarter: 23_472,
        focus_node_id: 1025,
    },
];

pub const MAX_ACTIVE_SPIES: usize = 32;

fn shanhe_elevation(id: u64) -> i32 {
    id.checked_sub(1001)
        .and_then(|offset| usize::try_from(offset).ok())
        .and_then(|index| CHINA_216_NODES.get(index))
        .filter(|site| site.id == id)
        .map_or(0, |site| site.elevation_m.clamp(0, 2000))
}

/// Full conserved China 216-node campaign world (`6000 BCE – 1 CE`).
/// The latest agricultural close, before any inter-site transfers.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SeasonAccount {
    pub start: i64,
    pub harvest: i64,
    pub tax: i64,
    pub eaten: i64,
    pub need: i64,
    pub spoiled: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChinaCampaignV4 {
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub last_season: BTreeMap<u64, SeasonAccount>,
    pub quarter: u64,
    pub topology: ChinaTopology216,
    pub nodes: Vec<ChinaNodeState>,
    pub polities: BTreeMap<u16, PolityV4State>,
    pub megaprojects: BTreeSet<HydraulicMegaproject>,
    pub spies: Vec<SpyAgent>,
    pub next_spy_id: u64,
    pub siltation_bps: i64,
    pub auto_brake_reason: Option<String>,
    pub cruise_step_quarters: u64,
    #[serde(default)]
    pub total_tax_grain_g: i128,
    #[serde(default)]
    pub tax_grain_dust_by_polity: BTreeMap<u16, i128>,
    pub total_grain_conservation_err_g: i128,
}

impl ChinaCampaignV4 {
    #[must_use]
    pub fn from_bookmark(bm: BookmarkDef) -> Self {
        let mut polities = BTreeMap::new();
        for p in ChinaTopology216::initial_polities() {
            polities.insert(
                p.id,
                PolityV4State::new(p.id, p.name_zh.to_string(), p.capital_node_id),
            );
        }
        let nodes = CHINA_216_NODES
            .iter()
            .map(|d| ChinaNodeState {
                id: d.id,
                polity_id: d.initial_polity_id,
                age: CoarseAgeBuckets::new_seeded(420 + i64::from(d.region_id) * 20),
                grain_g: 22_000_000,
                granary_cap_g: 32_000_000,
                soil_bps: 7_500,
                salinity_bps: 700,
                control_bps: 8_000,
                magnate_leak_g: 0,
                treasury_coin: 600,
                declared_grain_g: 22_000_000,
                declared_pop: 420 + i64::from(d.region_id) * 20,
                goods: ChinaGoodsLedger::default(),
            })
            .collect();
        Self {
            last_season: BTreeMap::new(),
            quarter: bm.start_quarter,
            topology: ChinaTopology216::default(),
            nodes,
            polities,
            megaprojects: BTreeSet::new(),
            spies: Vec::new(),
            next_spy_id: 1,
            siltation_bps: 1_200,
            auto_brake_reason: None,
            cruise_step_quarters: 1,
            total_tax_grain_g: 0,
            tax_grain_dust_by_polity: BTreeMap::new(),
            total_grain_conservation_err_g: 0,
        }
    }

    #[must_use]
    pub fn era(&self) -> ChinaEra {
        ChinaEra::from_quarter(self.quarter)
    }

    #[must_use]
    pub fn total_grain_g(&self) -> i128 {
        self.nodes.iter().map(|n| i128::from(n.grain_g)).sum()
    }

    #[must_use]
    pub fn total_magnate_leak_g(&self) -> i128 {
        self.nodes
            .iter()
            .map(|n| i128::from(n.magnate_leak_g))
            .sum()
    }

    #[must_use]
    pub fn total_population(&self) -> i64 {
        self.nodes
            .iter()
            .fold(0_i64, |acc, n| acc.saturating_add(n.age.total()))
    }

    /// Advances one atomic quarter (`0.25 yr`), conserving tax, grain, population, and spy decay.
    pub fn step_quarter(&mut self) {
        self.advance_season(1);
    }

    /// R2 production curve. Legacy journal entries still use step_quarter.
    pub fn step_shanhe(&mut self) {
        self.advance_season(2);
    }

    /// R3: only the new journal opcode opts into the agrarian modifier.
    pub fn step_river(&mut self) {
        self.advance_season(3);
    }

    pub fn river_order(&mut self, actor: u16, index: usize, action: i64) -> Result<(), String> {
        if self.quarter >= TOTAL_CAMPAIGN_QUARTERS {
            return Err("纪年已经结束".into());
        }
        let pol = self.polities.get(&actor).ok_or("无此邦国")?;
        let node = self
            .nodes
            .get(index)
            .filter(|n| n.polity_id == actor)
            .ok_or("非本邦聚落")?;
        let op = match action {
            0 if node.soil_bps < 10000 => V4AtomicOp::SoilFertility,
            1 => V4AtomicOp::GranaryBuild,
            2 if node.salinity_bps > 0 => V4AtomicOp::SalinityFlush,
            3 if self.siltation_bps > 0 => V4AtomicOp::DikeReinforce,
            4 if pol.agrarian_bps >= 1140 => V4AtomicOp::CorveeDraft,
            4 => return Err("农本不足，先平粜恢复".into()),
            5 if node.control_bps < 10000 || pol.agrarian_bps < 10000 => V4AtomicOp::PriceStabilize,
            _ => return Err("本令已无增益或不受支持".into()),
        };
        self.execute_op(op, actor, index, 0)
    }

    /// Instant domestic grain relief, accounted outside the farm phase.
    pub fn river_relay(&mut self, actor: u16, origin: u64, destination: u64) -> Result<(), String> {
        if self.quarter >= TOTAL_CAMPAIGN_QUARTERS || origin == destination {
            return Err("调粮地点或时机无效".into());
        }
        let find = |id| {
            self.nodes
                .iter()
                .position(|n| n.id == id && n.polity_id == actor)
                .ok_or("两地须同属本邦")
        };
        let a = find(origin)?;
        let b = find(destination)?;
        let retained = self.nodes[a]
            .age
            .total()
            .checked_mul(13000)
            .ok_or("人口超限")?;
        let left = self.nodes[a]
            .grain_g
            .checked_sub(1_000_000)
            .ok_or("库存不足")?;
        if left < retained {
            return Err("调出地须留足两季口粮".into());
        }
        let received = self.nodes[b]
            .grain_g
            .checked_add(980_000)
            .ok_or("接收地库存超限")?;
        if received > self.nodes[b].granary_cap_g {
            return Err("接收地余仓不足".into());
        }
        let p = self.polities.get_mut(&actor).ok_or("无此邦国")?;
        if p.edicts_remaining < 1 || p.corvee_pool < 2 {
            return Err("需要一令与两役".into());
        }
        p.edicts_remaining -= 1;
        p.corvee_pool -= 2;
        self.nodes[a].grain_g = left;
        self.nodes[b].grain_g = received;
        Ok(())
    }

    fn advance_season(&mut self, revision: u8) {
        let shanhe = revision >= 2;
        self.last_season.clear();
        self.auto_brake_reason = None;
        let season = self.quarter % 4;
        let is_winter = season == 3;
        let is_summer_flood = season == 1 && self.siltation_bps >= 5_500;
        let has_dujiangyan = self
            .megaprojects
            .contains(&HydraulicMegaproject::Dujiangyan);
        let has_zhengguo = self
            .megaprojects
            .contains(&HydraulicMegaproject::ZhengguoCanal);

        let before_grain = self.total_grain_g();
        let mut sum_harvest: i128 = 0;
        let mut sum_tax: i128 = 0;
        let mut sum_leak: i128 = 0;
        let mut sum_eaten: i128 = 0;
        let mut sum_spoiled: i128 = 0;

        for node in &mut self.nodes {
            let pop = i128::from(node.age.total());
            // Balancing units in grams, not historical yield estimates.
            // With old yields, even 100% fertility and zero salt produced
            // only 23,600 g after tax against 26,000 g of annual demand.
            let per_capita_harvest = match (shanhe, season) {
                (false, 2) => 16_000_i128,
                (false, _) => 4_500,
                (true, 2) => {
                    let meters = shanhe_elevation(node.id);
                    32_800 - 3 * i128::from(meters)
                }
                (true, _) => 5_600,
            };
            let harvest_base = (pop * per_capita_harvest * i128::from(node.soil_bps)) / 10_000;
            // At the initial agrarian index (50%) R3 matches R2 exactly.
            // +/- 1 percentage point of agrarian capacity changes yield by 0.5%.
            let harvest_base = if revision == 3 {
                let labor = i128::from(
                    self.polities[&node.polity_id]
                        .agrarian_bps
                        .clamp(1000, 10000),
                );
                harvest_base * (15000 + labor) / 20000
            } else {
                harvest_base
            };
            let sal_penalty = (harvest_base * i128::from(node.salinity_bps.min(5_000))) / 10_000;
            let gross_harvest = (harvest_base - sal_penalty)
                .max(0)
                .min(i128::from(i64::MAX)) as i64;
            if has_zhengguo && node.salinity_bps > 100 {
                node.salinity_bps = (node.salinity_bps - 25).max(100);
            }

            // Conserved tax split: state_tax + magnate_leak == gross_harvest / 5.
            // State tax is genuinely DEDUCTED from node grain before converting to treasury coin;
            // sub-coin remainder is preserved in tax_grain_dust_g until >= 50_000 g.
            let (state_tax, leak) = split_tax_conserved(gross_harvest / 5, node.control_bps);
            node.magnate_leak_g = node.magnate_leak_g.saturating_add(leak);
            let demand = pop * 6_500_i128;
            let avail_i128 = i128::from(node.grain_g) + i128::from(gross_harvest)
                - i128::from(state_tax)
                - i128::from(leak);
            let avail = avail_i128.max(0);
            let eaten = avail.min(demand);
            let after_eat = avail - eaten;
            let cap = i128::from(node.granary_cap_g.max(0));
            let overflow = (after_eat - cap).max(0);
            let spoiled = (after_eat.min(cap) * 180 + overflow * 1_200) / 10_000;
            let end_grain = (after_eat - spoiled).max(0).min(i128::from(i64::MAX)) as i64;

            if revision == 3 {
                self.last_season.insert(
                    node.id,
                    SeasonAccount {
                        start: node.grain_g,
                        harvest: gross_harvest,
                        tax: state_tax + leak,
                        eaten: eaten as i64,
                        need: demand as i64,
                        spoiled: spoiled as i64,
                    },
                );
            }
            sum_harvest += i128::from(gross_harvest);
            sum_tax += i128::from(state_tax);
            sum_leak += i128::from(leak);
            sum_eaten += eaten;
            sum_spoiled += spoiled;

            node.grain_g = end_grain;
            self.total_tax_grain_g += i128::from(state_tax);
            let dust_slot = self
                .tax_grain_dust_by_polity
                .entry(node.polity_id)
                .or_insert(0);
            let combined_tax = *dust_slot + i128::from(state_tax);
            let minted_coin = combined_tax / 50_000;
            *dust_slot = combined_tax % 50_000;
            node.treasury_coin = node
                .treasury_coin
                .saturating_add(minted_coin.min(i128::from(i64::MAX)) as i64);

            let food_ratio_bps = if demand > 0 {
                (eaten * 10_000 / demand) as i64
            } else {
                10_000
            };
            node.age.step_quarter(food_ratio_bps, 0);

            // Autumn Shangji reporting updates declared observables using only public tax estimates
            if season == 2 {
                let declared_est = (i128::from(end_grain)
                    * i128::from(node.control_bps.clamp(0, 10_000)))
                    / 10_000;
                node.declared_grain_g = declared_est.min(i128::from(i64::MAX)) as i64;
                node.declared_pop = node.age.total() - (node.age.total() / 20);
            }
        }

        let after_grain = self.total_grain_g();
        let expected_after =
            before_grain + sum_harvest - sum_tax - sum_leak - sum_eaten - sum_spoiled;
        self.total_grain_conservation_err_g += after_grain - expected_after;

        // Yellow River siltation & diversion trigger (Baseline -> Suxukou 602 BCE -> Huzi 132 BCE)
        let silt_inc = if has_dujiangyan { 4 } else { 10 };
        self.siltation_bps = (self.siltation_bps + silt_inc).min(10_000);
        if self.siltation_bps >= 8_500
            && self.topology.diversion == RiverDiversionState::Suxukou602Bce
        {
            self.topology.set_diversion(RiverDiversionState::Huzi132Bce);
            self.auto_brake_reason = Some("yellow_river_diversion_huzi".to_string());
        } else if self.siltation_bps >= 6_500
            && self.topology.diversion == RiverDiversionState::Baseline
        {
            self.topology
                .set_diversion(RiverDiversionState::Suxukou602Bce);
            self.auto_brake_reason = Some("yellow_river_diversion_suxukou".to_string());
        }

        // Logistics supply check, edict refresh & overdue court promise resolution
        let cur_q = self.quarter;
        for pol in self.polities.values_mut() {
            pol.edicts_remaining = 3 + (pol.laws[0] * 3).min(13);
            if !pol.war_targets.is_empty() && (is_winter || is_summer_flood) {
                pol.army_supplied = pol.has_pontoon || pol.has_tuntian;
                if !pol.army_supplied && self.auto_brake_reason.is_none() {
                    self.auto_brake_reason = Some("supply_line_interrupted".to_string());
                }
            } else {
                pol.army_supplied = true;
            }
            for prom in &mut pol.promises {
                if !prom.fulfilled && cur_q >= prom.due_quarter {
                    let slot_idx = prom.target_slot as usize;
                    if pol.laws.get(slot_idx).copied().unwrap_or(0) > 0 {
                        prom.fulfilled = true;
                        pol.legitimacy_bps = (pol.legitimacy_bps + 100).min(10_000);
                    } else {
                        prom.fulfilled = true;
                        pol.legitimacy_bps = (pol.legitimacy_bps - 120).max(1_000);
                    }
                }
            }
            if pol.promises.len() > 16 {
                pol.promises.retain(|p| !p.fulfilled);
            }
        }

        // Spy confidence decay & expiry pruning
        for spy in &mut self.spies {
            spy.active_quarters = spy.active_quarters.saturating_add(1);
            spy.confidence_bps = (spy.confidence_bps - 120).max(0);
        }
        self.spies
            .retain(|s| s.confidence_bps > 500 || s.active_quarters <= 16);

        self.quarter = self.quarter.saturating_add(1);
    }

    /// Executes a deterministic atomic V4 operator against the campaign state with hard tradeoffs.
    pub fn execute_op(
        &mut self,
        op: V4AtomicOp,
        polity_id: u16,
        node_idx: usize,
        param: i64,
    ) -> Result<(), String> {
        let Some(node_owner) = self.nodes.get(node_idx).map(|n| n.polity_id) else {
            return Err("invalid node index".to_string());
        };
        if node_owner != polity_id {
            return Err("polity does not control target node".to_string());
        }
        if !self.polities.contains_key(&polity_id) {
            return Err("invalid polity id".to_string());
        }
        if self.polities[&polity_id].edicts_remaining == 0 {
            return Err("no edicts remaining this quarter".to_string());
        }

        let (coin_cost, corvee_cost): (i64, i64) = match op {
            V4AtomicOp::CropYieldShift
            | V4AtomicOp::SoilFertility
            | V4AtomicOp::LivestockFertilizer => (0, 6),
            V4AtomicOp::GranaryBuild => (48, 0),
            V4AtomicOp::SalinityFlush => (0, 10),
            V4AtomicOp::KilnFire => (12, 0),
            V4AtomicOp::CanalCut | V4AtomicOp::DikeReinforce => (0, 18),
            V4AtomicOp::WharfExpand | V4AtomicOp::PassFortify => (30, 8),
            V4AtomicOp::MineOpen | V4AtomicOp::SalternOpen => (24, 12),
            V4AtomicOp::WorkshopUpgrade => (36, 4),
            V4AtomicOp::PontoonBridge => (80, 0),
            V4AtomicOp::BorderTuntian => (0, 16),
            V4AtomicOp::UnitRecruit => (40, 12),
            V4AtomicOp::CultureRitual => (16, 0),
            V4AtomicOp::RiverDiversionOp => (40, 20),
            V4AtomicOp::MintCoin
            | V4AtomicOp::SaltIronMonopoly
            | V4AtomicOp::PriceStabilize
            | V4AtomicOp::TaxRateAdjust
            | V4AtomicOp::CorveeDraft
            | V4AtomicOp::LandTenureRule
            | V4AtomicOp::LawSlotAdvance
            | V4AtomicOp::StatuteEnact
            | V4AtomicOp::SchoolDebate
            | V4AtomicOp::CourtPromise
            | V4AtomicOp::ShangjiAudit
            | V4AtomicOp::CensorReMeasure
            | V4AtomicOp::ConfiscateMagnate
            | V4AtomicOp::BribeOrPardon
            | V4AtomicOp::RecommendOfficial
            | V4AtomicOp::TuienSplit
            | V4AtomicOp::MilitaryDoctrine
            | V4AtomicOp::AllianceOath
            | V4AtomicOp::RoyalHostage
            | V4AtomicOp::HezongCoalition
            | V4AtomicOp::HeqinTribute
            | V4AtomicOp::PeaceTreaty
            | V4AtomicOp::SpyLocal
            | V4AtomicOp::SpyInward
            | V4AtomicOp::SpyDouble
            | V4AtomicOp::SpyDoomed
            | V4AtomicOp::SpySurviving
            | V4AtomicOp::CounterEspionage
            | V4AtomicOp::CalendarScript
            | V4AtomicOp::DelegationCharter => (0, 0),
        };
        {
            let pol = &self.polities[&polity_id];
            if pol.treasury_coin < coin_cost {
                return Err("insufficient treasury coin".to_string());
            }
            if pol.corvee_pool < corvee_cost {
                return Err("insufficient corvee pool".to_string());
            }
            if matches!(op, V4AtomicOp::CourtPromise) {
                let active_count = pol.promises.iter().filter(|p| !p.fulfilled).count();
                if active_count >= MAX_PROMISES_REALM {
                    return Err("realm court promise cap (3) reached".to_string());
                }
                let school = SchoolV4::ALL[(param.unsigned_abs() as usize) % 6];
                if pol
                    .promises
                    .iter()
                    .filter(|p| p.school == school && !p.fulfilled)
                    .count()
                    >= MAX_PROMISES_PER_SCHOOL
                {
                    return Err("school court promise cap (1) reached".to_string());
                }
            }
            if matches!(
                op,
                V4AtomicOp::SpyLocal
                    | V4AtomicOp::SpyInward
                    | V4AtomicOp::SpyDouble
                    | V4AtomicOp::SpyDoomed
                    | V4AtomicOp::SpySurviving
            ) && self.spies.len() >= MAX_ACTIVE_SPIES
            {
                return Err("active spy network cap (32) reached".to_string());
            }
        }
        let Some(pol) = self.polities.get_mut(&polity_id) else {
            return Err("invalid polity id".to_string());
        };
        let node = &mut self.nodes[node_idx];
        pol.edicts_remaining -= 1;
        pol.treasury_coin -= coin_cost;
        pol.corvee_pool -= corvee_cost;

        match op {
            V4AtomicOp::CropYieldShift
            | V4AtomicOp::SoilFertility
            | V4AtomicOp::LivestockFertilizer => {
                node.soil_bps = (node.soil_bps + 220).min(10_000);
            }
            V4AtomicOp::GranaryBuild => {
                node.granary_cap_g = node.granary_cap_g.saturating_add(4_000_000);
            }
            V4AtomicOp::SalinityFlush => {
                node.salinity_bps = (node.salinity_bps - 250).max(0);
            }
            V4AtomicOp::KilnFire => {
                let qty = node.goods.get(ChinaGood::LacquerWood).min(1);
                if qty > 0 {
                    node.goods.try_apply(ChinaGood::LacquerWood, -qty)?;
                }
                node.granary_cap_g = node.granary_cap_g.saturating_add(500_000);
            }
            V4AtomicOp::CanalCut | V4AtomicOp::DikeReinforce => {
                self.siltation_bps = (self.siltation_bps - 600).max(0);
                if param == 1 {
                    self.megaprojects.insert(HydraulicMegaproject::Dujiangyan);
                } else if param == 2 {
                    self.megaprojects
                        .insert(HydraulicMegaproject::ZhengguoCanal);
                }
            }
            V4AtomicOp::WharfExpand => {
                node.control_bps = (node.control_bps + 160).min(10_000);
                node.treasury_coin = node.treasury_coin.saturating_add(12);
            }
            V4AtomicOp::PassFortify => {
                node.control_bps = (node.control_bps + 200).min(10_000);
                pol.coercion_bps = (pol.coercion_bps + 100).min(10_000);
            }
            V4AtomicOp::MineOpen => {
                node.goods.try_apply(ChinaGood::CopperTin, 2)?;
            }
            V4AtomicOp::SalternOpen => {
                node.goods.try_apply(ChinaGood::Salt, 3)?;
            }
            V4AtomicOp::WorkshopUpgrade => {
                node.goods.try_apply(ChinaGood::Silk, 1)?;
                pol.agrarian_bps = (pol.agrarian_bps - 60).max(1_000);
            }
            V4AtomicOp::MintCoin => {
                pol.treasury_coin = pol.treasury_coin.saturating_add(45);
                pol.merit_inflation_bps = (pol.merit_inflation_bps + 120).min(5_000);
            }
            V4AtomicOp::SaltIronMonopoly => {
                pol.treasury_coin = pol.treasury_coin.saturating_add(160);
                pol.iron_brittle_penalty_bps = (pol.iron_brittle_penalty_bps + 250).min(2_500);
                pol.merchant_state_licensed = true;
            }
            V4AtomicOp::PriceStabilize => {
                node.control_bps = (node.control_bps + 120).min(10_000);
                pol.agrarian_bps = (pol.agrarian_bps + 120).min(10_000);
            }
            V4AtomicOp::TaxRateAdjust => {
                let delta = if param >= 0 { 150 } else { -150 };
                node.control_bps = (node.control_bps + delta).clamp(1_000, 10_000);
                pol.legitimacy_bps = (pol.legitimacy_bps - delta / 2).clamp(1_000, 10_000);
            }
            V4AtomicOp::CorveeDraft => {
                pol.corvee_pool = pol.corvee_pool.saturating_add(18);
                pol.agrarian_bps = (pol.agrarian_bps - 140).max(1_000);
            }
            V4AtomicOp::LandTenureRule => {
                node.soil_bps = (node.soil_bps + 120).min(10_000);
                pol.agrarian_bps = (pol.agrarian_bps + 150).min(10_000);
            }
            V4AtomicOp::LawSlotAdvance => {
                let slot = (param.unsigned_abs() as usize) % 12;
                if pol.laws[slot] < 4 {
                    pol.laws[slot] += 1;
                    // Real second-order tradeoff: centralization boosts coercion & lowers ritual cushion
                    pol.coercion_bps = (pol.coercion_bps + 300).min(10_000);
                    pol.ritual_bps = (pol.ritual_bps - 150).max(0);
                }
            }
            V4AtomicOp::StatuteEnact => {
                pol.active_statutes.insert(param.unsigned_abs() as u32);
                pol.legitimacy_bps = (pol.legitimacy_bps - 80).max(1_000);
            }
            V4AtomicOp::SchoolDebate => {
                let idx = (param.unsigned_abs() as usize) % 6;
                pol.school_influence[idx] = (pol.school_influence[idx] + 400).min(10_000);
            }
            V4AtomicOp::CourtPromise => {
                let school = SchoolV4::ALL[(param.unsigned_abs() as usize) % 6];
                pol.add_promise(CourtPromise {
                    school,
                    target_slot: LawSlotV4::LandTenure,
                    due_quarter: self.quarter + 8,
                    fulfilled: false,
                })?;
            }
            V4AtomicOp::ShangjiAudit | V4AtomicOp::CensorReMeasure => {
                // Strictly observable stock-vs-stock & ledger signals (ZERO peek of node.grain_g or leak):
                let expected_pop = (node.age.labor_pool().saturating_mul(2)).max(1);
                let pop_err = ((i128::from(expected_pop) - i128::from(node.declared_pop)) * 10_000
                    / i128::from(expected_pop))
                .clamp(-10_000, 10_000) as i64;
                let expected_stock = (i128::from(node.granary_cap_g.max(1))
                    * i128::from(node.control_bps.clamp(0, 10_000)))
                    / 10_000;
                let shangji_gap = if expected_stock > 0 {
                    ((expected_stock - i128::from(node.declared_grain_g)) * 10_000 / expected_stock)
                        .clamp(-10_000, 10_000) as i64
                } else {
                    0
                };
                let xiaolv_weight_err = (10_000 - node.control_bps).max(0);
                let tianlv_dispatch_err = node.salinity_bps.clamp(0, 10_000);
                let tally_freight_gap = self.siltation_bps.clamp(0, 10_000);
                let suspicion = shangji_factor_graph_suspicion(
                    shangji_gap,
                    xiaolv_weight_err,
                    tianlv_dispatch_err,
                    tally_freight_gap,
                    pop_err,
                );
                if suspicion >= 2_500 {
                    node.control_bps = (node.control_bps + 250).min(10_000);
                }
            }
            V4AtomicOp::ConfiscateMagnate => {
                let seized = node.magnate_leak_g / 2;
                node.magnate_leak_g -= seized;
                node.grain_g = node.grain_g.saturating_add(seized);
                pol.legitimacy_bps = (pol.legitimacy_bps - 150).max(1_000);
            }
            V4AtomicOp::BribeOrPardon => {
                pol.legitimacy_bps = (pol.legitimacy_bps + 120).min(10_000);
                pol.coercion_bps = (pol.coercion_bps - 180).max(0);
            }
            V4AtomicOp::RecommendOfficial => {
                pol.merit_inflation_bps = (pol.merit_inflation_bps + 80).min(5_000);
                node.control_bps = (node.control_bps + 140).min(10_000);
            }
            V4AtomicOp::TuienSplit => {
                pol.legitimacy_bps = (pol.legitimacy_bps + 200).min(10_000);
                pol.phase = DynasticPhase::Consolidation;
            }
            V4AtomicOp::UnitRecruit => {
                pol.army_cohorts = pol.army_cohorts.saturating_add(4);
            }
            V4AtomicOp::MilitaryDoctrine => {
                pol.coercion_bps = (pol.coercion_bps + 180).min(10_000);
                pol.army_cohorts = pol.army_cohorts.saturating_add(1);
            }
            V4AtomicOp::PontoonBridge => {
                pol.has_pontoon = true;
            }
            V4AtomicOp::BorderTuntian => {
                pol.has_tuntian = true;
            }
            V4AtomicOp::AllianceOath => {
                let target = (param.unsigned_abs() as u16).max(1);
                if target != polity_id {
                    pol.alliances.insert(target);
                }
            }
            V4AtomicOp::RoyalHostage => {
                let target = (param.unsigned_abs() as u16).max(1);
                if target != polity_id {
                    pol.hostages_held.insert(target);
                }
            }
            V4AtomicOp::HezongCoalition => {
                let target = (param.unsigned_abs() as u16).max(1);
                if target != polity_id {
                    pol.alliances.insert(target);
                    pol.ritual_bps = (pol.ritual_bps + 80).min(10_000);
                }
            }
            V4AtomicOp::HeqinTribute => {
                pol.legitimacy_bps = (pol.legitimacy_bps - 60).max(1_000);
                pol.ritual_bps = (pol.ritual_bps + 120).min(10_000);
            }
            V4AtomicOp::PeaceTreaty => {
                let target = (param.unsigned_abs() as u16).max(1);
                pol.war_targets.remove(&target);
            }
            V4AtomicOp::SpyLocal
            | V4AtomicOp::SpyInward
            | V4AtomicOp::SpyDouble
            | V4AtomicOp::SpyDoomed
            | V4AtomicOp::SpySurviving => {
                if self.spies.len() >= MAX_ACTIVE_SPIES {
                    return Err("active spy network cap (32) reached".to_string());
                }
                let kind = match op {
                    V4AtomicOp::SpyLocal => SpyKind::Local,
                    V4AtomicOp::SpyInward => SpyKind::Inward,
                    V4AtomicOp::SpyDouble => SpyKind::Double,
                    V4AtomicOp::SpyDoomed => SpyKind::Doomed,
                    _ => SpyKind::Surviving,
                };
                let spy_id = self.next_spy_id;
                self.next_spy_id += 1;
                self.spies.push(SpyAgent {
                    id: spy_id,
                    owner_polity: polity_id,
                    target_polity: (param.unsigned_abs() as u16).max(1),
                    kind,
                    confidence_bps: 7_500,
                    poisoned: op == V4AtomicOp::SpyDouble,
                    active_quarters: 0,
                });
            }
            V4AtomicOp::CounterEspionage => {
                self.spies
                    .retain(|s| !(s.target_polity == polity_id && s.confidence_bps < 4_500));
            }
            V4AtomicOp::CultureRitual => {
                pol.ritual_bps = (pol.ritual_bps + 220).min(10_000);
                pol.legitimacy_bps = (pol.legitimacy_bps + 90).min(10_000);
            }
            V4AtomicOp::CalendarScript => {
                node.goods.try_apply(ChinaGood::BambooSlips, 1)?;
                pol.school_influence[0] = (pol.school_influence[0] + 150).min(10_000);
            }
            V4AtomicOp::DelegationCharter => {
                node.control_bps = (node.control_bps + 110).min(10_000);
                pol.agrarian_bps = (pol.agrarian_bps + 80).min(10_000);
            }
            V4AtomicOp::RiverDiversionOp => {
                let target = match param.rem_euclid(3) {
                    1 => RiverDiversionState::Suxukou602Bce,
                    2 => RiverDiversionState::Huzi132Bce,
                    _ => RiverDiversionState::Baseline,
                };
                self.topology.set_diversion(target);
            }
        }
        Ok(())
    }

    /// Explainable deterministic Hezong/Lianheng utility scoring for AI coalition decisions.
    #[must_use]
    pub fn evaluate_hezong_utility(&self, polity_id: u16, target_threat: u16) -> i64 {
        let Some(p) = self.polities.get(&polity_id) else {
            return 0;
        };
        let Some(t) = self.polities.get(&target_threat) else {
            return 0;
        };
        let threat_delta = (t.army_cohorts - p.army_cohorts).max(0) * 12;
        let hostage_bonus = if p.hostages_held.contains(&target_threat) {
            150
        } else {
            0
        };
        let loyalty_penalty = if p.alliances.contains(&target_threat) {
            -200
        } else {
            0
        };
        (threat_delta + hostage_bonus + loyalty_penalty + (10_000 - p.legitimacy_bps) / 40)
            .clamp(-1_000, 1_000)
    }
}
