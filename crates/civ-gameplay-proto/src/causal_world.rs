//! Unified causal V2.5 multi-polity grand strategy world (`MillenniaV20`).
//!
//! Combines:
//! - Victoria 3 dynamic 8-good market, MAPI local pricing, shortage cascade, tariffs & trade routes
//! - Victoria 3 Interest Groups, political movements, radicalism & 3-phase law enactment
//! - Hearts of Iron 4 35-node National Focus Tree DAG with mutual exclusion & AI selection
//! - Victoria 3 Diplomatic Plays (escalation, maneuvers, sway, back down)
//! - Frontline battles, sieges, war exhaustion, warscore & multi-clause peace treaties
//! - Civ 6 loyalty pressure, city flipping & dynamic secessionist/rebel polities
//! - Civ 6/7 Era Score, Dark/Normal/Golden/Heroic Ages, dedications, traditions & historical events
//! - Autonomous AI controller for every non-player polity (including rebel states)
//!
//! Strict zero-error conservation: every gram of grain and every citizen (including war casualties)
//! is accounted for with integer `i64`/`i128` bps math and deterministic `BTreeMap` iteration.

use crate::ai_empires::run_ai_quarter;
use crate::diplomacy_war_secession::{
    ActiveWar, AiPersonality, BattleCtx, DiplomaticPlay, PeaceTerms, PlayDemand, PolityState,
    SwayOffer, WarPosture, ai_peace_acceptance, compute_loyalty_delta_bps, resolve_battle_exchange,
};
use crate::events_epochs_civ::{EVENT_LIBRARY, age_loyalty_mult_bps, age_name_zh, find_event};
use crate::focus_tree_hoi4::FocusBranch;
use crate::market_vic3::{TradeRoute, base_price_of, local_price_coins, market_price_coins};
use crate::politics_vic3::law_slot_name_zh;
use crate::topology::SettlementId;
use crate::v2_mechanics::{
    ArmyCohort, BilateralRelation, LawSlot, LegislativeStage, LivestockLedger, ProductionLine,
    RoadTier, SocialStrata, StratumKind, TraditionTree, TransportMode, apply_transit_loss,
    clamp_bps, collect_tax_with_estate_leakage, control_cap_bps, mapi_market_spread_bps, mul_bps,
    pottery_spoilage_rate_bps, soil_step_bps,
};
use crate::v3_stage1_catalog::{find_stage1_action, stage1_calendar_zh};
use crate::v3_stage1_types::stage1_phase_name_zh;
use crate::world_gen_v2::{WorldMapV2, generate_continent_v2};
use civ_protocol::numeric::sha256;
use civ_protocol::v2::{BPS_SCALE, EpochId, StrategicGood, calendar_year_season};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet, VecDeque};

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum CausalCommand {
    ToggleKiln {
        settlement_id: u64,
    },
    BeginWork {
        settlement_id: u64,
        kind: u8,
        #[serde(default)]
        peer: u64,
    },
    AbandonWork,
    /// "修渠高仓稳控": invest labor into irrigation canal, granary expansion, and steady control.
    IrrigateAndFortifyGranary {
        settlement_id: u64,
    },
    /// "激进征调失修": levy aggressive grain extraction while neglecting maintenance.
    AggressiveLevyNeglect {
        settlement_id: u64,
    },
    /// Upgrade road tier for a settlement's corridor.
    UpgradeRoad {
        settlement_id: u64,
    },
    /// Build defensive stone fort on a settlement.
    BuildFort {
        settlement_id: u64,
    },
    /// Construct a monument / wonder on a settlement for major Era Score.
    BuildWonder {
        settlement_id: u64,
    },
    /// Legacy quick law step (kept compatible with V2.0 probes).
    ProposeLaw {
        slot: LawSlot,
    },
    /// Vic3 3-phase law enactment proposal.
    StartLawEnactment {
        slot: LawSlot,
        target_tier: u8,
    },
    /// Cancel active enactment (2-year / 8-quarter cooldown).
    CancelLawEnactment,
    /// Grant privilege to an Interest Group (`+1500 bps` clout).
    GrantPrivilege {
        stratum: StratumKind,
    },
    /// Suppress a restless political movement.
    SuppressMovement {
        stratum: StratumKind,
    },
    /// HoI4 National Focus selection.
    SelectFocus {
        focus_id: String,
    },
    /// Set tariff / subvention rate (`-2500..=5000 bps`) on a strategic good.
    SetTariff {
        good: StrategicGood,
        tariff_bps: i64,
    },
    /// Establish bilateral trade route.
    EstablishTradeRoute {
        peer_polity: u64,
        good: StrategicGood,
    },
    /// Toggle trade embargo against peer polity.
    ToggleEmbargo {
        peer_polity: u64,
    },
    /// Send bilateral famine relief (2.5x trust multiplier).
    SendFamineRelief {
        peer_polity: u64,
        grain_g: i64,
    },
    /// Sign alliance or defensive pact (requires trust >= 4200).
    SignAlliance {
        peer_polity: u64,
    },
    /// Initiate a Vic3-style Diplomatic Play.
    StartDiplomaticPlay {
        target_polity: u64,
        demand: PlayDemand,
    },
    /// Sway a third-party polity in an active Diplomatic Play.
    SwayInPlay {
        play_id: u64,
        third_party: u64,
        offer: SwayOffer,
    },
    /// Back down from an active Diplomatic Play, conceding the demand to avoid war.
    BackDownPlay {
        play_id: u64,
    },
    /// Directly declare war over a contested claim (high AE).
    DeclareWar {
        target_polity: u64,
        demand: PlayDemand,
    },
    /// Set theater posture in an active war.
    SetWarPosture {
        war_id: u64,
        posture: WarPosture,
    },
    /// Offer peace treaty terms in an active war.
    OfferPeace {
        war_id: u64,
        terms: PeaceTerms,
    },
    /// Raise real conscripts from `age_quarters[72..140]`.
    MobilizeCohort {
        settlement_id: u64,
        troops: i64,
    },
    /// Demobilize surviving cohort back into exact age buckets.
    DemobilizeCohort {
        settlement_id: u64,
    },
    /// Switch active production method on a settlement workshop.
    SwitchProductionMethod {
        settlement_id: u64,
        pm_id: u16,
        family_id: u8,
    },
    /// Resolve active historical event.
    ResolveEvent {
        event_id: String,
        choice_idx: usize,
    },
    /// Unlock one of the 7 Tradition Trees.
    UnlockTradition {
        tree: TraditionTree,
    },
    /// Select active Age Dedication.
    PickDedication {
        dedication_id: String,
    },
    /// Execute one of the 540 V3.0 Stage-1 (`6000 BCE` pre-feudal) actions.
    ExecuteStage1Action {
        action_id: String,
        settlement_id: u64,
        peer_polity: u64,
    },
    /// Switch active player-controlled polity.
    SwitchPlayerPolity {
        polity_id: u64,
    },
    /// Toggle AI assistance on the player polity.
    ToggleAutoPlay,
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

mod pair_rel_serde {
    use super::BilateralRelation;
    use serde::{Deserialize, Deserializer, Serialize, Serializer};
    use std::collections::BTreeMap;

    pub fn serialize<S: Serializer>(
        map: &BTreeMap<(u64, u64), BilateralRelation>,
        ser: S,
    ) -> Result<S::Ok, S::Error> {
        let entries: Vec<((u64, u64), &BilateralRelation)> =
            map.iter().map(|(&k, v)| (k, v)).collect();
        entries.serialize(ser)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(
        de: D,
    ) -> Result<BTreeMap<(u64, u64), BilateralRelation>, D::Error> {
        let entries = Vec::<((u64, u64), BilateralRelation)>::deserialize(de)?;
        Ok(entries.into_iter().collect())
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct NodeCausalState {
    pub settlement_id: u64,
    pub owner_polity: u64,
    #[serde(with = "age_serde")]
    pub age_quarters: [i64; 400],
    pub grain_stock_g: i64,
    pub granary_cap_g: i64,
    pub local_estate_wealth_g: i64,
    pub soil_fertility_bps: i64,
    pub salinity_bps: i64,
    pub control_bps: i64,
    pub proximity_bps: i64,
    /// Civ 6-style loyalty in `0..=10_000 bps` (`0` = rebels/flips!).
    pub loyalty_bps: i64,
    pub local_grain_price_coins: i64,
    pub has_canal: bool,
    pub has_drainage: bool,
    pub has_pottery: bool,
    pub has_wonder: bool,
    pub fort_level: u8,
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

fn mix64(mut x: u64) -> u64 {
    x = (x ^ (x >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    x = (x ^ (x >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    x ^ (x >> 31)
}

/// Actual, one-quarter bilateral settlement, in market units and coins.
#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct Shipment {
    pub sent: i64,
    pub delivered: i64,
    pub lost: i64,
    pub paid: i64,
    pub duty: i64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct StrategyWorldV2 {
    #[serde(default)]
    pub works: crate::river_works::Works,
    #[serde(default)]
    pub food_book: BTreeMap<u64, crate::river_works::FoodBook>,
    #[serde(default)]
    pub food_book_ring: VecDeque<BTreeMap<u64, crate::river_works::FoodBook>>,
    #[serde(default)]
    pub audit_log: VecDeque<crate::river_works::AuditReceipt>,
    #[serde(default)]
    pub contracts: BTreeMap<u64, crate::river_compact::DualTallyContract>,
    #[serde(default)]
    pub pending_grain_deltas: BTreeMap<u64, crate::river_works::PendingGrainDelta>,
    pub seed: u64,
    pub quarter_index: u64,
    pub epoch: EpochId,
    pub player_polity_id: u64,
    pub legitimacy_bps: i64,
    pub unity_bps: i64,
    pub map: WorldMapV2,
    pub nodes: BTreeMap<u64, NodeCausalState>,
    pub polities: BTreeMap<u64, PolityState>,
    pub strata: SocialStrata,
    pub laws: BTreeMap<LawSlot, LegislativeStage>,
    /// Legacy player-centric relations view (kept synced with bilateral matrix).
    pub relations: BTreeMap<u64, BilateralRelation>,
    /// Symmetric-keyed `(min_id, max_id)` bilateral relations matrix for all polities.
    #[serde(with = "pair_rel_serde")]
    pub pairwise_relations: BTreeMap<(u64, u64), BilateralRelation>,
    pub embargoes: BTreeSet<(u64, u64)>,
    pub trade_routes: Vec<TradeRoute>,
    #[serde(default)]
    pub last_shipments: BTreeMap<u64, Shipment>,
    pub diplomatic_plays: Vec<DiplomaticPlay>,
    pub wars: Vec<ActiveWar>,
    pub chronicle: Vec<String>,
    pub total_transit_loss_g: i64,
    pub total_war_casualties: i64,
    pub total_secessions: u32,
    pub total_wars_fought: u32,
    #[serde(default)]
    pub stage1_grain_net_g: i128,
    #[serde(default)]
    pub edict_grain_net_g: i128,
    #[serde(default)]
    pub next_voucher_id: u64,
    pub next_entity_id: u64,
    pub command_count: u64,
    pub ai_commands_executed: u64,
}

impl StrategyWorldV2 {
    pub fn create(seed: u64) -> Result<Self, String> {
        let map = generate_continent_v2(seed).map_err(|e| format!("{e:?}"))?;
        let polities = PolityState::default_six();
        let mut nodes = BTreeMap::new();
        for (&sid, meta) in &map.nodes {
            let mut age_quarters = [0i64; 400];
            for (slot, bucket) in age_quarters.iter_mut().enumerate().take(200) {
                *bucket = if slot < 100 { 2 } else { 1 };
            }
            let owner = meta.initial_polity_id.clamp(1, 6);
            let cap_id = polities[&owner].capital_node;
            let cap_meta = map.nodes.get(&SettlementId(cap_id)).unwrap_or(meta);
            let dist_from_cap = (meta.x - cap_meta.x).abs() + (meta.y - cap_meta.y).abs();
            let proximity_bps =
                clamp_bps(BPS_SCALE - i64::from(dist_from_cap) * 8, 2200, BPS_SCALE);
            let is_core = sid.0 == cap_id || dist_from_cap < 130;
            let control_bps = control_cap_bps(proximity_bps, is_core, 500, 1200);
            let mut goods = BTreeMap::new();
            goods.insert(StrategicGood::Timber, 120);
            goods.insert(StrategicGood::StoneClay, 80);
            nodes.insert(
                sid.0,
                NodeCausalState {
                    settlement_id: sid.0,
                    owner_polity: owner,
                    age_quarters,
                    grain_stock_g: 22_000_000,
                    granary_cap_g: 30_000_000,
                    local_estate_wealth_g: 0,
                    soil_fertility_bps: 8500,
                    salinity_bps: 0,
                    control_bps,
                    proximity_bps,
                    loyalty_bps: BPS_SCALE,
                    local_grain_price_coins: base_price_of(StrategicGood::Grain),
                    has_canal: sid.0 == cap_id,
                    has_drainage: false,
                    has_pottery: false,
                    has_wonder: false,
                    fort_level: if sid.0 == cap_id { 1 } else { 0 },
                    road_tier: if sid.0 == cap_id {
                        RoadTier::PackedEarth
                    } else {
                        RoadTier::Trail
                    },
                    market_access_bps: Some(clamp_bps(proximity_bps, 3000, BPS_SCALE)),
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
        let mut pairwise_relations = BTreeMap::new();
        for a in 1..=6u64 {
            for b in (a + 1)..=6u64 {
                pairwise_relations.insert((a, b), BilateralRelation::default());
            }
            if a > 1 {
                relations.insert(a, BilateralRelation::default());
            }
        }
        let mut world = Self {
            seed,
            quarter_index: 0,
            epoch: EpochId::E01NeolithicDawn,
            player_polity_id: 1,
            legitimacy_bps: 6600,
            unity_bps: 6400,
            map,
            nodes,
            polities,
            strata: SocialStrata::default(),
            laws: BTreeMap::new(),
            relations,
            pairwise_relations,
            embargoes: BTreeSet::new(),
            trade_routes: Vec::new(),
            last_shipments: BTreeMap::new(),
            diplomatic_plays: Vec::new(),
            wars: Vec::new(),
            chronicle: vec![format!(
                "{}：V3.0 第一阶段「大河初兴」（晚石器至早期奴隶主城邦，前封建千年节点）启幕，六大流域邦国初立。",
                stage1_calendar_zh(0)
            )],
            total_transit_loss_g: 0,
            total_war_casualties: 0,
            total_secessions: 0,
            total_wars_fought: 0,
            stage1_grain_net_g: 0,
            edict_grain_net_g: 0,
            next_voucher_id: 1,
            next_entity_id: 100,
            command_count: 0,
            works: Default::default(),
            food_book: Default::default(),
            food_book_ring: VecDeque::new(),
            audit_log: VecDeque::new(),
            contracts: BTreeMap::new(),
            pending_grain_deltas: BTreeMap::new(),
            ai_commands_executed: 0,
        };
        world.refresh_all_markets();
        Ok(world)
    }

    fn rel_key(a: u64, b: u64) -> (u64, u64) {
        if a <= b { (a, b) } else { (b, a) }
    }

    #[must_use]
    pub fn are_allied(&self, a: u64, b: u64) -> bool {
        self.pairwise_relations
            .get(&Self::rel_key(a, b))
            .is_some_and(|r| r.allied)
    }

    #[must_use]
    pub fn are_at_war(&self, a: u64, b: u64) -> bool {
        self.wars.iter().any(|w| {
            (w.attackers.contains(&a) && w.defenders.contains(&b))
                || (w.attackers.contains(&b) && w.defenders.contains(&a))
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

    pub(crate) fn log_chronicle(&mut self, msg: String) {
        let (yr, season) = calendar_year_season(self.quarter_index);
        let yr_txt = if yr < 0 {
            format!("前{}年", -yr)
        } else {
            format!("{}年", yr)
        };
        self.chronicle.push(format!("[{yr_txt}·{season}] {msg}"));
        if self.chronicle.len() > 80 {
            self.chronicle.remove(0);
        }
    }

    fn polity_name(&self, pid: u64) -> String {
        self.polities
            .get(&pid)
            .map(|p| p.name_zh.clone())
            .unwrap_or_else(|| format!("邦国#{pid}"))
    }

    fn sync_player_mirrors(&mut self) {
        let pid = self.player_polity_id;
        if let Some(p) = self.polities.get(&pid) {
            self.legitimacy_bps = p.legitimacy_bps;
            self.unity_bps = p.unity_bps;
            self.strata = p.politics.strata.clone();
            self.laws.clear();
            for (&slot, &tier) in &p.politics.enacted_tiers {
                if tier == 1 {
                    self.laws.insert(slot, LegislativeStage::Debate);
                } else if tier >= 2 {
                    self.laws.insert(slot, LegislativeStage::Enacted);
                }
            }
            if let Some(ref act) = p.politics.active_enactment {
                self.laws.insert(act.slot, LegislativeStage::Proposed);
            }
        }
        self.relations.clear();
        for &other in self.polities.keys() {
            if other != pid {
                let rel = self
                    .pairwise_relations
                    .get(&Self::rel_key(pid, other))
                    .copied()
                    .unwrap_or_default();
                self.relations.insert(other, rel);
            }
        }
    }

    /// Execute a player command acting as `self.player_polity_id`.
    pub fn apply_command(&mut self, cmd: CausalCommand) -> Result<(), String> {
        let pid = self.player_polity_id;
        self.apply_command_as(pid, cmd)
    }

    /// Pure eligibility check shared by the map, codex, AI and the commit path.
    pub fn check_stage1(
        &self,
        actor: u64,
        settlement_id: u64,
        peer_polity: u64,
        def: &crate::v3_stage1_types::Stage1ActionDef,
    ) -> Result<u64, String> {
        if !self.polities.contains_key(&actor) {
            return Err("无效执政邦".into());
        }
        let cap_id = self.polities[&actor].capital_node;
        let target_sid = if settlement_id == 0 {
            cap_id
        } else {
            settlement_id
        };
        if !self
            .nodes
            .get(&target_sid)
            .is_some_and(|n| n.owner_polity == actor)
        {
            return Err(format!("聚落 #{target_sid} 不属本邦管辖"));
        }
        let e = &def.effect;
        {
            let p = &self.polities[&actor];
            if def.phase > p.stage1.stage1_phase.saturating_add(1) {
                return Err(format!(
                    "社会阶段不足：需先达第 {} 期（当前第 {} 期）",
                    def.phase.saturating_sub(1),
                    p.stage1.stage1_phase
                ));
            }
            if let Some(&rem) = p.stage1.cooldowns.get(def.id)
                && rem > 0
            {
                return Err(format!("政令「{}」冷却中（尚余 {rem} 季）", def.title_zh));
            }
            if e.build_wonder && self.nodes[&target_sid].has_wonder {
                return Err(format!("聚落 #{target_sid} 已建有巨构奇观"));
            }
            if e.trust_bps != 0
                && (peer_polity == actor || !self.polities.contains_key(&peer_polity))
            {
                return Err("外交政令须指定有效的他邦对象".to_string());
            }
            let req_treasury = def.treasury_cost.saturating_add((-e.treasury_delta).max(0));
            if p.treasury < req_treasury {
                return Err(format!(
                    "国库不足：需 {req_treasury} 币（当前 {}）",
                    p.treasury
                ));
            }
            let req_corvee = def.corvee_cost.saturating_add((-e.corvee_delta).max(0));
            if p.stage1.corvee_pool < req_corvee {
                return Err(format!(
                    "徭役池不足：需 {req_corvee} 人力（当前 {}）",
                    p.stage1.corvee_pool
                ));
            }
            let req_slaves = (-e.slave_delta).max(0);
            if p.stage1.slaves_total < req_slaves {
                return Err(format!(
                    "奴隶劳力不足：需 {req_slaves} 名（当前 {}）",
                    p.stage1.slaves_total
                ));
            }
            let stock_of =
                |g: StrategicGood| -> i64 { p.market.goods.get(&g).map(|x| x.stock).unwrap_or(0) };
            let checks = [
                (StrategicGood::Timber, (-e.timber_delta).max(0), "木材"),
                (StrategicGood::StoneClay, (-e.stone_delta).max(0), "石陶"),
                (StrategicGood::Copper, (-e.copper_delta).max(0), "红铜"),
                (StrategicGood::Tin, (-e.tin_delta).max(0), "锡矿"),
            ];
            for (good, need, label) in checks {
                if need > 0 {
                    let have = stock_of(good);
                    if have < need {
                        return Err(format!("{label}库存不足：需 {need}（当前 {have}）"));
                    }
                }
            }
        }
        let grain_cost_g = def.grain_cost_t.max(0).saturating_mul(1_000_000);
        let grain_neg_fx_g = (-e.grain_delta_t).max(0).saturating_mul(1_000_000);
        let req_grain_g = grain_cost_g.saturating_add(grain_neg_fx_g);
        if req_grain_g > 0 && self.nodes[&target_sid].grain_stock_g < req_grain_g {
            return Err(format!(
                "仓粮不足：需 {:.1} 吨（当前 {:.1} 吨）",
                req_grain_g as f64 / 1_000_000.0,
                self.nodes[&target_sid].grain_stock_g as f64 / 1_000_000.0
            ));
        }
        Ok(target_sid)
    }

    fn check_local_order(&self, actor: u64, cmd: &CausalCommand) -> Result<(), String> {
        use CausalCommand::*;
        let (&id, price) = match cmd {
            IrrigateAndFortifyGranary { settlement_id } => (settlement_id, 60),
            UpgradeRoad { settlement_id } => (settlement_id, 55),
            BuildFort { settlement_id } => (settlement_id, 80),
            BuildWonder { settlement_id } => (settlement_id, 220),
            AggressiveLevyNeglect { settlement_id }
            | MobilizeCohort { settlement_id, .. }
            | DemobilizeCohort { settlement_id }
            | SwitchProductionMethod { settlement_id, .. } => (settlement_id, 0),
            _ => return Ok(()),
        };
        let n = self.nodes.get(&id).ok_or("聚落不存在")?;
        if n.owner_polity != actor {
            return Err("不能向他邦聚落下达内政命令".into());
        }
        if self.polities[&actor].treasury < price {
            return Err(format!("需国库 {price} 币"));
        }
        match cmd {
            BuildFort { .. } if n.fort_level >= 3 => Err("堡垒已满级".into()),
            UpgradeRoad { .. }
                if !matches!(n.road_tier, RoadTier::Trail | RoadTier::PackedEarth) =>
            {
                Err("已达本阶段道路上限".into())
            }
            IrrigateAndFortifyGranary { .. }
                if n.has_canal
                    && n.has_drainage
                    && n.has_pottery
                    && n.granary_cap_g >= 48_000_000 =>
            {
                Err("水渠和高仓已完工".into())
            }
            MobilizeCohort { troops, .. } if *troops <= 0 => Err("征兵数必须为正".into()),
            _ => Ok(()),
        }
    }

    /// Execute a real causal command on behalf of any polity (player or AI).
    pub fn apply_command_as(&mut self, actor: u64, cmd: CausalCommand) -> Result<(), String> {
        if !self.polities.contains_key(&actor)
            && !matches!(cmd, CausalCommand::SwitchPlayerPolity { .. })
        {
            return Err(format!("unknown actor polity {actor}"));
        }
        self.check_local_order(actor, &cmd)?;
        if (actor == self.player_polity_id && self.command_count == u64::MAX)
            || (actor != self.player_polity_id && self.ai_commands_executed == u64::MAX)
        {
            return Err("命令计数已达上限".into());
        }
        match cmd {
            CausalCommand::BeginWork {
                settlement_id,
                kind,
                peer,
            } => self.start_project(actor, settlement_id, kind, peer)?,
            CausalCommand::ToggleKiln { settlement_id } => {
                if self
                    .nodes
                    .get(&settlement_id)
                    .is_none_or(|n| n.owner_polity != actor)
                {
                    return Err("本邦聚落方可办理".into());
                }
                if !self.works.kilns.remove(&(actor, settlement_id)) {
                    if !self.works.finished.contains(&(actor, settlement_id, 6))
                        || self.nodes[&settlement_id].line.active_pm_id != 2
                    {
                        return Err("需在本地完成刻符授艺并使用工艺二".into());
                    }
                    self.works.kilns.insert((actor, settlement_id));
                }
            }
            CausalCommand::AbandonWork => {
                let job = self.works.active.remove(&actor).ok_or("没有在建项目")?;
                self.log_chronicle(format!("聚落 {} 停工，已付不退", job.site));
            }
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
                node.loyalty_bps = clamp_bps(node.loyalty_bps + 500, 0, BPS_SCALE);
                if let Some(p) = self.polities.get_mut(&actor) {
                    p.treasury = (p.treasury - 60).max(0);
                    p.legitimacy_bps = clamp_bps(p.legitimacy_bps + 350, 0, BPS_SCALE);
                    p.unity_bps = clamp_bps(p.unity_bps + 300, 0, BPS_SCALE);
                    p.civ.era_score += 2;
                }
            }
            CausalCommand::AggressiveLevyNeglect { settlement_id } => {
                let (estate_part, loss) = {
                    let node = self
                        .nodes
                        .get_mut(&settlement_id)
                        .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                    let levied = mul_bps(node.grain_stock_g, 2800);
                    let (state_part, estate_part) = collect_tax_with_estate_leakage(levied, 3500);
                    node.grain_stock_g -= estate_part;
                    node.local_estate_wealth_g += estate_part;
                    let (delivered, loss) = apply_transit_loss(state_part, TransportMode::Land);
                    node.grain_stock_g = node.grain_stock_g - state_part + delivered;
                    self.total_transit_loss_g += loss;
                    node.control_bps = clamp_bps(node.control_bps - 1200, 0, BPS_SCALE);
                    node.loyalty_bps = clamp_bps(node.loyalty_bps - 900, 0, BPS_SCALE);
                    node.soil_fertility_bps =
                        clamp_bps(node.soil_fertility_bps - 900, 2000, 12_000);
                    (estate_part, loss)
                };
                let vid = self.next_voucher_id;
                self.next_voucher_id = self.next_voucher_id.saturating_add(1);
                let delta = self.pending_grain_deltas.entry(settlement_id).or_default();
                delta.estate = delta.estate.saturating_add(estate_part);
                delta.edict = delta.edict.saturating_sub(loss);
                delta.transit_loss = delta.transit_loss.saturating_add(loss);
                delta.vouchers.push(crate::river_works::TransferVoucher {
                    id: vid,
                    quarter: self.quarter_index + 1,
                    from_polity: actor,
                    to_polity: actor,
                    from_site: settlement_id,
                    to_site: settlement_id,
                    sent_g: estate_part.saturating_add(loss),
                    delivered_g: 0,
                    loss_g: loss,
                    reason: "AGGRESSIVE_LEVY".to_string(),
                });
                if let Some(p) = self.polities.get_mut(&actor) {
                    p.legitimacy_bps = clamp_bps(p.legitimacy_bps - 900, 0, BPS_SCALE);
                    p.unity_bps = clamp_bps(p.unity_bps - 800, 0, BPS_SCALE);
                    p.politics.radicals_bps =
                        clamp_bps(p.politics.radicals_bps + 600, 0, BPS_SCALE);
                }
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
                node.control_bps = control_cap_bps(node.proximity_bps, true, 500, 1000);
                if let Some(p) = self.polities.get_mut(&actor) {
                    p.treasury = (p.treasury - 55).max(0);
                    p.civ.era_score += 2;
                }
            }
            CausalCommand::BuildFort { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                node.fort_level = (node.fort_level + 1).min(3);
                node.loyalty_bps = clamp_bps(node.loyalty_bps + 400, 0, BPS_SCALE);
                if let Some(p) = self.polities.get_mut(&actor) {
                    p.treasury = (p.treasury - 80).max(0);
                }
            }
            CausalCommand::BuildWonder { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                if node.has_wonder {
                    return Err("wonder already built in this settlement".to_string());
                }
                let pname = self.polity_name(actor);
                let nname = self.map.nodes[&SettlementId(settlement_id)].name_zh.clone();
                if let Some(p) = self.polities.get_mut(&actor) {
                    if p.treasury < 220 {
                        return Err("need 220 treasury to build wonder".to_string());
                    }
                    p.treasury -= 220;
                    p.civ.era_score += 24;
                    p.civ.wonders_built += 1;
                    p.legitimacy_bps = clamp_bps(p.legitimacy_bps + 500, 0, BPS_SCALE);
                }
                let node = self.nodes.get_mut(&settlement_id).expect("checked");
                node.has_wonder = true;
                node.loyalty_bps = BPS_SCALE;
                self.log_chronicle(format!("{pname}于「{nname}」落成不朽奇观，时代分暴涨！"));
            }
            CausalCommand::ProposeLaw { slot } => {
                let leg = self.polities[&actor].legitimacy_bps;
                let p = self.polities.get_mut(&actor).expect("checked");
                let cur = p.politics.tier_of(slot);
                let target = (cur + 1).min(2);
                if cur < 2 {
                    if p.politics.active_enactment.is_none() && p.politics.cancel_cooldown_q == 0 {
                        let _ = p.politics.start_enactment(slot, target, leg);
                    } else {
                        p.politics.enacted_tiers.insert(slot, target);
                    }
                }
            }
            CausalCommand::StartLawEnactment { slot, target_tier } => {
                let leg = self.polities[&actor].legitimacy_bps;
                let pname = self.polity_name(actor);
                let p = self.polities.get_mut(&actor).expect("checked");
                p.politics.start_enactment(slot, target_tier, leg)?;
                if actor == self.player_polity_id {
                    self.log_chronicle(format!(
                        "{pname}开启法典议案：{} -> 第{}阶。",
                        law_slot_name_zh(slot),
                        target_tier + 1
                    ));
                }
            }
            CausalCommand::CancelLawEnactment => {
                let p = self.polities.get_mut(&actor).expect("checked");
                p.politics.cancel_enactment();
            }
            CausalCommand::GrantPrivilege { stratum } => {
                let p = self.polities.get_mut(&actor).expect("checked");
                p.politics.grant_privilege(stratum);
            }
            CausalCommand::SuppressMovement { stratum } => {
                let p = self.polities.get_mut(&actor).expect("checked");
                p.politics.suppress_movement(stratum);
                p.legitimacy_bps = clamp_bps(p.legitimacy_bps - 250, 0, BPS_SCALE);
            }
            CausalCommand::SelectFocus { focus_id } => {
                let pname = self.polity_name(actor);
                let def = {
                    let p = self.polities.get_mut(&actor).expect("checked");
                    p.focus.start(&focus_id)?
                };
                if actor == self.player_polity_id {
                    self.log_chronicle(format!(
                        "{pname}启动国策「{}」（{} 季）。",
                        def.title_zh, def.duration_q
                    ));
                }
            }
            CausalCommand::SetTariff { good, tariff_bps } => {
                let p = self.polities.get_mut(&actor).expect("checked");
                p.market.set_tariff(good, tariff_bps);
            }
            CausalCommand::EstablishTradeRoute { peer_polity, good } => {
                if actor == peer_polity || !self.polities.contains_key(&peer_polity) {
                    return Err("invalid trade partner".to_string());
                }
                if self.epoch.index() == 0
                    && !matches!(
                        good,
                        StrategicGood::Timber
                            | StrategicGood::StoneClay
                            | StrategicGood::Copper
                            | StrategicGood::Tin
                    )
                {
                    return Err("第一阶段只开放木材、石陶、红铜与锡的商路".into());
                }
                if self.embargoes.contains(&Self::rel_key(actor, peer_polity)) {
                    return Err("trade blocked by embargo".to_string());
                }
                if self
                    .trade_routes
                    .iter()
                    .any(|r| r.from_polity == peer_polity && r.to_polity == actor && r.good == good)
                {
                    return Err("已有相同进口商路".into());
                }
                let id = self.next_entity_id;
                self.next_entity_id = id.checked_add(1).ok_or("商路编号耗尽")?;
                self.trade_routes.push(TradeRoute {
                    id,
                    from_polity: peer_polity,
                    to_polity: actor,
                    good,
                    volume: 25,
                    mode: TransportMode::River,
                    active: true,
                });
            }
            CausalCommand::ToggleEmbargo { peer_polity } => {
                if peer_polity == actor || !self.polities.contains_key(&peer_polity) {
                    return Err("无效他邦".into());
                }
                let key = Self::rel_key(actor, peer_polity);
                if !self.embargoes.remove(&key) {
                    self.embargoes.insert(key);
                }
                for route in &mut self.trade_routes {
                    if Self::rel_key(route.from_polity, route.to_polity) == key {
                        route.active = !self.embargoes.contains(&key);
                    }
                }
            }
            CausalCommand::SendFamineRelief {
                peer_polity,
                grain_g,
            } => {
                if peer_polity == actor || grain_g <= 0 {
                    return Err("须向他邦发送正量粮食".into());
                }
                if self.are_at_war(actor, peer_polity) {
                    return Err("交战邦国之间不可赈粮".into());
                }
                let capital = |pid| {
                    self.polities
                        .get(&pid)
                        .map(|p| p.capital_node)
                        .filter(|id| self.nodes.get(id).is_some_and(|n| n.owner_polity == pid))
                        .ok_or("无有效首府")
                };
                let cap_id = capital(actor)?;
                let peer_id = capital(peer_polity)?;
                if self.nodes[&cap_id].grain_stock_g < grain_g {
                    return Err("首府粮食不足".into());
                }
                let (delivered, loss) = apply_transit_loss(grain_g, TransportMode::River);
                if delivered <= 0 {
                    return Err("无有效到货".into());
                }
                let stock = self.nodes[&peer_id]
                    .grain_stock_g
                    .checked_add(delivered)
                    .ok_or("对方粮账溢出")?;
                let losses = self
                    .total_transit_loss_g
                    .checked_add(loss)
                    .ok_or("损耗累计溢出")?;
                self.nodes.get_mut(&cap_id).expect("checked").grain_stock_g -= grain_g;
                self.nodes.get_mut(&peer_id).expect("checked").grain_stock_g = stock;
                self.total_transit_loss_g = losses;
                let vid = self.next_voucher_id;
                self.next_voucher_id = self.next_voucher_id.saturating_add(1);
                let voucher = crate::river_works::TransferVoucher {
                    id: vid,
                    quarter: self.quarter_index + 1,
                    from_polity: actor,
                    to_polity: peer_polity,
                    from_site: cap_id,
                    to_site: peer_id,
                    sent_g: grain_g,
                    delivered_g: delivered,
                    loss_g: loss,
                    reason: "FAMINE_RELIEF".to_string(),
                };
                let out_delta = self.pending_grain_deltas.entry(cap_id).or_default();
                out_delta.aid_out = out_delta.aid_out.saturating_add(grain_g);
                out_delta.vouchers.push(voucher.clone());
                let in_delta = self.pending_grain_deltas.entry(peer_id).or_default();
                in_delta.aid_in = in_delta.aid_in.saturating_add(delivered);
                in_delta.transit_loss = in_delta.transit_loss.saturating_add(loss);
                in_delta.vouchers.push(voucher);
                let rel = self
                    .pairwise_relations
                    .entry(Self::rel_key(actor, peer_polity))
                    .or_default();
                rel.apply_famine_relief(600);
            }
            CausalCommand::SignAlliance { peer_polity } => {
                if actor == peer_polity || !self.polities.contains_key(&peer_polity) {
                    return Err("invalid alliance partner".to_string());
                }
                let key = Self::rel_key(actor, peer_polity);
                let rel = self
                    .pairwise_relations
                    .get(&key)
                    .cloned()
                    .unwrap_or_default();
                if rel.allied {
                    return Err("已结盟".into());
                }
                if rel.trust_bps < 4200 {
                    return Err("trust too low for alliance (need >= 42%)".to_string());
                }
                self.pairwise_relations.entry(key).or_default().allied = true;
                let a = self.polity_name(actor);
                let b = self.polity_name(peer_polity);
                self.log_chronicle(format!("{a}与{b}缔结同盟誓约！"));
            }
            CausalCommand::StartDiplomaticPlay {
                target_polity,
                demand,
            } => {
                if actor == target_polity || !self.polities.contains_key(&target_polity) {
                    return Err("invalid target polity".to_string());
                }
                if self.are_at_war(actor, target_polity) {
                    return Err("already at war".to_string());
                }
                let id = self.next_entity_id;
                self.next_entity_id += 1;
                let mut init_side = BTreeSet::new();
                init_side.insert(actor);
                let mut targ_side = BTreeSet::new();
                targ_side.insert(target_polity);
                // Raise AE on diplomatic play initiator.
                for &other in self.polities.keys() {
                    if other != actor {
                        let rel = self
                            .pairwise_relations
                            .entry(Self::rel_key(actor, other))
                            .or_default();
                        rel.ae_bps = clamp_bps(rel.ae_bps + 800, 0, BPS_SCALE);
                    }
                }
                let a = self.polity_name(actor);
                let b = self.polity_name(target_polity);
                self.diplomatic_plays.push(DiplomaticPlay {
                    id,
                    initiator: actor,
                    target: target_polity,
                    demand,
                    escalation: 20,
                    initiator_maneuvers: 100,
                    target_maneuvers: 100,
                    initiator_side: init_side,
                    target_side: targ_side,
                    resolved: false,
                    resolution_note: String::new(),
                });
                self.log_chronicle(format!(
                    "外交博弈：{a}向{b}提出「{}」，紧张度升至 20！",
                    demand.label_zh()
                ));
            }
            CausalCommand::SwayInPlay {
                play_id,
                third_party,
                offer,
            } => {
                if !self.polities.contains_key(&third_party) || actor == third_party {
                    return Err("第三方政体无效".into());
                }
                if matches!(offer, SwayOffer::CallAlly)
                    && !self
                        .pairwise_relations
                        .get(&Self::rel_key(actor, third_party))
                        .is_some_and(|r| r.allied)
                {
                    return Err("仅能号召现有盟友".into());
                }
                let Some(play) = self
                    .diplomatic_plays
                    .iter_mut()
                    .find(|p| p.id == play_id && !p.resolved)
                else {
                    return Err("active play not found".to_string());
                };
                if play.initiator_side.contains(&third_party)
                    || play.target_side.contains(&third_party)
                {
                    return Err("third party already committed".to_string());
                }
                let cost = match offer {
                    SwayOffer::CallAlly => 20,
                    SwayOffer::OfferTribute => 30,
                    SwayOffer::OfferCustomsUnion => 25,
                };
                if play.initiator_side.contains(&actor) && play.initiator_maneuvers >= cost {
                    play.initiator_maneuvers -= cost;
                    play.initiator_side.insert(third_party);
                } else if play.target_side.contains(&actor) && play.target_maneuvers >= cost {
                    play.target_maneuvers -= cost;
                    play.target_side.insert(third_party);
                } else {
                    return Err("insufficient maneuvers or not a participant".to_string());
                }
            }
            CausalCommand::BackDownPlay { play_id } => {
                let Some(idx) = self
                    .diplomatic_plays
                    .iter()
                    .position(|p| p.id == play_id && !p.resolved)
                else {
                    return Err("active play not found".to_string());
                };
                let play = self.diplomatic_plays[idx].clone();
                if actor != play.target {
                    return Err("only target can back down".to_string());
                }
                self.enforce_demand(play.initiator, play.target, play.demand);
                self.diplomatic_plays[idx].resolved = true;
                self.diplomatic_plays[idx].resolution_note = "目标屈服妥协".to_string();
                let a = self.polity_name(play.initiator);
                let b = self.polity_name(play.target);
                self.log_chronicle(format!("{b}在外交博弈中向{a}屈服，避免战争。"));
            }
            CausalCommand::DeclareWar {
                target_polity,
                demand,
            } => {
                if actor == target_polity || !self.polities.contains_key(&target_polity) {
                    return Err("invalid war target".to_string());
                }
                if self.are_at_war(actor, target_polity) {
                    return Err("already at war".to_string());
                }
                let mut att = BTreeSet::new();
                att.insert(actor);
                let mut def = BTreeSet::new();
                def.insert(target_polity);
                self.spawn_war(att, def, demand);
            }
            CausalCommand::SetWarPosture { war_id, posture } => {
                let Some(war) = self.wars.iter_mut().find(|w| w.id == war_id) else {
                    return Err("war not found".to_string());
                };
                if war.attackers.contains(&actor) {
                    war.attacker_posture = posture;
                } else if war.defenders.contains(&actor) {
                    war.defender_posture = posture;
                } else {
                    return Err("局外人不能指挥战区".into());
                }
            }
            CausalCommand::OfferPeace { war_id, terms } => {
                let Some(idx) = self.wars.iter().position(|w| w.id == war_id) else {
                    return Err("war not found".to_string());
                };
                let war = self.wars[idx].clone();
                let is_att = war.attackers.contains(&actor);
                let is_def = war.defenders.contains(&actor);
                if !is_att && !is_def {
                    return Err("not a belligerent".to_string());
                }
                let offerer_ws = if is_att {
                    war.warscore_bps
                } else {
                    -war.warscore_bps
                };
                let opp_ex = if is_att {
                    war.defender_exhaustion_bps
                } else {
                    war.attacker_exhaustion_bps
                };
                let my_ex = if is_att {
                    war.attacker_exhaustion_bps
                } else {
                    war.defender_exhaustion_bps
                };
                if ai_peace_acceptance(offerer_ws, opp_ex, terms) < 0 && my_ex < 7500 {
                    return Err(
                        "enemy refuses peace terms (need higher warscore or exhaustion)"
                            .to_string(),
                    );
                }
                let winner = if is_att {
                    *war.attackers.iter().next().unwrap_or(&actor)
                } else {
                    *war.defenders.iter().next().unwrap_or(&actor)
                };
                let loser = if is_att {
                    *war.defenders.iter().next().unwrap_or(&actor)
                } else {
                    *war.attackers.iter().next().unwrap_or(&actor)
                };
                match terms {
                    PeaceTerms::AnnexOccupied => {
                        self.transfer_frontier_node(winner, loser);
                        if let Some(node_id) = war.contested_node
                            && self
                                .nodes
                                .get(&node_id)
                                .is_some_and(|n| n.owner_polity == loser)
                        {
                            self.transfer_node(node_id, winner);
                        }
                    }
                    PeaceTerms::WarReparations => {
                        if let Some(lp) = self.polities.get_mut(&loser) {
                            let pay = 200.min(lp.treasury.max(0));
                            lp.treasury -= pay;
                            if let Some(wp) = self.polities.get_mut(&winner) {
                                wp.treasury += pay;
                            }
                        }
                    }
                    PeaceTerms::OpenMarketPeace => {
                        self.embargoes.remove(&Self::rel_key(winner, loser));
                        if let Some(wp) = self.polities.get_mut(&winner) {
                            wp.treasury += 120;
                        }
                    }
                    PeaceTerms::WhitePeace => {}
                }
                self.wars.remove(idx);
                let wn = self.polity_name(winner);
                let ln = self.polity_name(loser);
                self.log_chronicle(format!(
                    "战和缔约：{wn}与{ln}签署「{}」。",
                    terms.label_zh()
                ));
            }
            CausalCommand::MobilizeCohort {
                settlement_id,
                troops,
            } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                if node.army.mobilize(&mut node.age_quarters, troops) == 0 {
                    return Err("没有可征调人口".into());
                }
            }
            CausalCommand::DemobilizeCohort { settlement_id } => {
                let node = self
                    .nodes
                    .get_mut(&settlement_id)
                    .ok_or_else(|| format!("unknown settlement {settlement_id}"))?;
                if node.army.demobilize_all(&mut node.age_quarters) == 0 {
                    return Err("没有可复员兵员".into());
                }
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
                if !matches!(pm_id, 1 | 2) || family_id != 1 || node.line.active_pm_id == pm_id {
                    return Err("工艺编号无效或已采用".into());
                }
                node.line.switch_pm(pm_id, family_id);
            }
            CausalCommand::ResolveEvent {
                event_id,
                choice_idx,
            } => {
                if self.polities[&actor].active_event_id.as_deref() != Some(event_id.as_str()) {
                    return Err("本邦没有该待决事件".into());
                }
                let evt = find_event(&event_id).ok_or_else(|| "unknown event".to_string())?;
                let choice = evt
                    .choices
                    .get(choice_idx)
                    .ok_or_else(|| "invalid choice".to_string())?;
                let cap_id = self.polities[&actor].capital_node;
                if let Some(p) = self.polities.get_mut(&actor) {
                    p.treasury = (p.treasury + choice.treasury).max(0);
                    p.legitimacy_bps =
                        clamp_bps(p.legitimacy_bps + choice.legitimacy_bps, 0, BPS_SCALE);
                    p.unity_bps = clamp_bps(p.unity_bps + choice.unity_bps, 0, BPS_SCALE);
                    p.politics.radicals_bps =
                        clamp_bps(p.politics.radicals_bps + choice.radicals_bps, 0, BPS_SCALE);
                    p.civ.era_score += choice.era_score;
                    p.civ.civic_points += 4;
                    p.active_event_id = None;
                }
                let mut applied_grain_delta: i64 = 0;
                if let Some(node) = self.nodes.get_mut(&cap_id) {
                    if choice.grain_t != 0 {
                        let old_stock = i128::from(node.grain_stock_g);
                        let delta_i128 = i128::from(choice.grain_t).saturating_mul(1_000_000);
                        let next_stock = old_stock
                            .saturating_add(delta_i128)
                            .clamp(0, i128::from(i64::MAX))
                            as i64;
                        node.grain_stock_g = next_stock;
                        let exact_delta = i128::from(next_stock) - old_stock;
                        self.edict_grain_net_g = self.edict_grain_net_g.saturating_add(exact_delta);
                        applied_grain_delta = exact_delta as i64;
                    }
                    if choice.canal_capital {
                        node.has_canal = true;
                        node.has_drainage = true;
                    }
                    if choice.upgrade_capital_road {
                        node.road_tier = RoadTier::StonePaved;
                    }
                }
                if applied_grain_delta != 0 {
                    let vid = self.next_voucher_id;
                    self.next_voucher_id = self.next_voucher_id.saturating_add(1);
                    let delta = self.pending_grain_deltas.entry(cap_id).or_default();
                    delta.edict = delta.edict.saturating_add(applied_grain_delta);
                    delta.vouchers.push(crate::river_works::TransferVoucher {
                        id: vid,
                        quarter: self.quarter_index + 1,
                        from_polity: actor,
                        to_polity: actor,
                        from_site: cap_id,
                        to_site: cap_id,
                        sent_g: applied_grain_delta.abs(),
                        delivered_g: applied_grain_delta.max(0),
                        loss_g: 0,
                        reason: format!("EVENT:{event_id}:{choice_idx}"),
                    });
                }
                if actor == self.player_polity_id {
                    self.log_chronicle(format!(
                        "事件抉择「{}」：{}。",
                        evt.title_zh, choice.label_zh
                    ));
                }
            }
            CausalCommand::UnlockTradition { tree } => {
                let p = self.polities.get_mut(&actor).expect("checked");
                p.civ.unlock_tradition(tree)?;
            }
            CausalCommand::PickDedication { dedication_id } => {
                let p = self.polities.get_mut(&actor).expect("checked");
                p.civ.active_dedication = Some(dedication_id);
            }
            CausalCommand::ExecuteStage1Action {
                action_id,
                settlement_id,
                peer_polity,
            } => {
                let def = find_stage1_action(&action_id)
                    .ok_or_else(|| format!("未知政令编号：{action_id}"))?;
                let target_sid = self.check_stage1(actor, settlement_id, peer_polity, def)?;
                let e = &def.effect;
                let grain_cost_g = def.grain_cost_t.max(0).saturating_mul(1_000_000);
                let net_grain_i128 = i128::from(e.grain_delta_t)
                    .saturating_mul(1_000_000)
                    .saturating_sub(i128::from(grain_cost_g));
                let mut phase_up: Option<u8> = None;
                let mut built_wonder_now = false;
                let mut applied_s1_delta: i64 = 0;
                // Apply settlement-level mutations and record exact applied delta.
                if let Some(node) = self.nodes.get_mut(&target_sid) {
                    let old_stock = i128::from(node.grain_stock_g);
                    let next_stock = old_stock
                        .saturating_add(net_grain_i128)
                        .clamp(0, i128::from(i64::MAX)) as i64;
                    node.grain_stock_g = next_stock;
                    let applied_delta = i128::from(next_stock) - old_stock;
                    self.stage1_grain_net_g = self.stage1_grain_net_g.saturating_add(applied_delta);
                    applied_s1_delta = applied_delta as i64;
                    if e.granary_cap_t != 0 {
                        node.granary_cap_g = (node
                            .granary_cap_g
                            .saturating_add(e.granary_cap_t.saturating_mul(1_000_000)))
                        .max(5_000_000);
                    }
                    if e.soil_bps != 0 {
                        node.soil_fertility_bps =
                            clamp_bps(node.soil_fertility_bps + e.soil_bps, 2000, 12_000);
                    }
                    if e.salinity_bps != 0 {
                        node.salinity_bps = clamp_bps(node.salinity_bps + e.salinity_bps, 0, 9000);
                    }
                    if e.control_bps != 0 {
                        node.control_bps =
                            clamp_bps(node.control_bps + e.control_bps, 1000, BPS_SCALE);
                    }
                    if e.loyalty_bps != 0 {
                        node.loyalty_bps =
                            clamp_bps(node.loyalty_bps + e.loyalty_bps, 0, BPS_SCALE);
                    }
                    if e.army_org_bps != 0 {
                        node.army.org_bps =
                            clamp_bps(node.army.org_bps + e.army_org_bps, 1000, BPS_SCALE);
                    }
                    if e.build_canal {
                        node.has_canal = true;
                    }
                    if e.build_drainage {
                        node.has_drainage = true;
                    }
                    if e.build_pottery {
                        node.has_pottery = true;
                    }
                    if e.build_fort {
                        node.fort_level = (node.fort_level + 1).min(3);
                    }
                    if e.upgrade_road {
                        node.road_tier = match node.road_tier {
                            RoadTier::Trail => RoadTier::PackedEarth,
                            RoadTier::PackedEarth => RoadTier::StonePaved,
                            other => other,
                        };
                    }
                    if e.build_wonder && !node.has_wonder {
                        node.has_wonder = true;
                        built_wonder_now = true;
                    }
                }
                if applied_s1_delta != 0 {
                    let vid = self.next_voucher_id;
                    self.next_voucher_id = self.next_voucher_id.saturating_add(1);
                    let delta = self.pending_grain_deltas.entry(target_sid).or_default();
                    delta.edict = delta.edict.saturating_add(applied_s1_delta);
                    delta.vouchers.push(crate::river_works::TransferVoucher {
                        id: vid,
                        quarter: self.quarter_index + 1,
                        from_polity: actor,
                        to_polity: actor,
                        from_site: target_sid,
                        to_site: target_sid,
                        sent_g: applied_s1_delta.abs(),
                        delivered_g: applied_s1_delta.max(0),
                        loss_g: 0,
                        reason: format!("STAGE1:{action_id}"),
                    });
                }
                // Apply polity-level mutations.
                let pname = self.polity_name(actor);
                if let Some(p) = self.polities.get_mut(&actor) {
                    let old_phase = p.stage1.stage1_phase;
                    p.treasury = p
                        .treasury
                        .saturating_sub(def.treasury_cost)
                        .saturating_add(e.treasury_delta)
                        .max(0);
                    p.legitimacy_bps = clamp_bps(p.legitimacy_bps + e.legitimacy_bps, 0, BPS_SCALE);
                    p.unity_bps = clamp_bps(p.unity_bps + e.unity_bps, 0, BPS_SCALE);
                    p.politics.radicals_bps =
                        clamp_bps(p.politics.radicals_bps + e.radicals_bps, 0, BPS_SCALE);
                    p.politics.loyalists_bps =
                        clamp_bps(p.politics.loyalists_bps + e.loyalists_bps, 0, BPS_SCALE);
                    p.civ.era_score = p.civ.era_score.saturating_add(e.era_score);
                    p.civ.civic_points = p.civ.civic_points.saturating_add(e.civic_points).max(0);
                    if built_wonder_now {
                        p.civ.wonders_built = p.civ.wonders_built.saturating_add(1);
                    }
                    p.stage1.slaves_total =
                        p.stage1.slaves_total.saturating_add(e.slave_delta).max(0);
                    p.stage1.corvee_pool = p
                        .stage1
                        .corvee_pool
                        .saturating_sub(def.corvee_cost)
                        .saturating_add(e.corvee_delta)
                        .clamp(0, crate::v3_stage1_types::Stage1State::CORVEE_HARD_CAP);
                    p.stage1.temple_piety_bps =
                        clamp_bps(p.stage1.temple_piety_bps + e.piety_bps, 0, BPS_SCALE);
                    p.stage1.cowrie_credit =
                        p.stage1.cowrie_credit.saturating_add(e.cowrie_delta).max(0);
                    if e.token_upgrade && p.stage1.clay_token_level < 5 {
                        p.stage1.clay_token_level += 1;
                    }
                    if e.timber_delta != 0
                        && let Some(g) = p.market.goods.get_mut(&StrategicGood::Timber)
                    {
                        g.stock = g.stock.saturating_add(e.timber_delta).max(0);
                    }
                    if e.stone_delta != 0
                        && let Some(g) = p.market.goods.get_mut(&StrategicGood::StoneClay)
                    {
                        g.stock = g.stock.saturating_add(e.stone_delta).max(0);
                    }
                    if e.copper_delta != 0
                        && let Some(g) = p.market.goods.get_mut(&StrategicGood::Copper)
                    {
                        g.stock = g.stock.saturating_add(e.copper_delta).max(0);
                    }
                    if e.tin_delta != 0
                        && let Some(g) = p.market.goods.get_mut(&StrategicGood::Tin)
                    {
                        g.stock = g.stock.saturating_add(e.tin_delta).max(0);
                    }
                    p.stage1
                        .cooldowns
                        .insert(def.id.to_string(), def.cooldown_q.max(1));
                    p.stage1.executed_ids.insert(def.id.to_string());
                    p.stage1.total_executions = p.stage1.total_executions.saturating_add(1);
                    let next_phase = crate::v3_stage1_types::Stage1State::phase_for_executed_count(
                        p.stage1.executed_ids.len(),
                    );
                    p.stage1.stage1_phase = next_phase;
                    if next_phase > old_phase {
                        phase_up = Some(next_phase);
                    }
                }
                if e.trust_bps != 0
                    && peer_polity != actor
                    && self.polities.contains_key(&peer_polity)
                {
                    let rel = self
                        .pairwise_relations
                        .entry(Self::rel_key(actor, peer_polity))
                        .or_default();
                    rel.trust_bps = clamp_bps(rel.trust_bps + e.trust_bps, 0, BPS_SCALE);
                }
                if actor == self.player_polity_id {
                    self.log_chronicle(format!(
                        "{} {pname}颁行「{}」（{}）。",
                        stage1_calendar_zh(self.quarter_index),
                        def.title_zh,
                        def.domain.short_zh()
                    ));
                    if let Some(ph) = phase_up {
                        self.log_chronicle(format!(
                            "社会跃迁：{pname}迈入「{}」！",
                            stage1_phase_name_zh(ph)
                        ));
                    }
                }
            }
            CausalCommand::SwitchPlayerPolity { polity_id } => {
                if !self.polities.contains_key(&polity_id) {
                    return Err("unknown polity".to_string());
                }
                if let Some(old) = self.polities.get_mut(&self.player_polity_id) {
                    old.ai_enabled = true;
                }
                self.player_polity_id = polity_id;
                if let Some(newp) = self.polities.get_mut(&polity_id) {
                    newp.ai_enabled = false;
                }
                self.sync_player_mirrors();
            }
            CausalCommand::ToggleAutoPlay => {
                if let Some(p) = self.polities.get_mut(&self.player_polity_id) {
                    p.ai_enabled = !p.ai_enabled;
                }
            }
        }
        if actor == self.player_polity_id {
            self.command_count += 1;
        } else {
            self.ai_commands_executed += 1;
        }
        self.sync_player_mirrors();
        Ok(())
    }

    fn spawn_war(
        &mut self,
        attackers: BTreeSet<u64>,
        defenders: BTreeSet<u64>,
        demand: PlayDemand,
    ) {
        let id = self.next_entity_id;
        self.next_entity_id += 1;
        let contested = defenders.iter().find_map(|&pid| {
            self.nodes
                .values()
                .find(|n| n.owner_polity == pid)
                .map(|n| n.settlement_id)
        });
        // Auto-mobilize initial field armies so war immediately has real troops!
        for &pid in attackers.iter().chain(defenders.iter()) {
            let cap = self.polities.get(&pid).map(|p| p.capital_node);
            if let Some(cid) = cap
                && let Some(n) = self.nodes.get_mut(&cid)
                && n.army.total_troops() < 20
            {
                n.army.mobilize(&mut n.age_quarters, 35);
            }
        }
        let att_name = attackers
            .iter()
            .next()
            .map(|&p| self.polity_name(p))
            .unwrap_or_default();
        let def_name = defenders
            .iter()
            .next()
            .map(|&p| self.polity_name(p))
            .unwrap_or_default();
        self.wars.push(ActiveWar {
            id,
            attackers,
            defenders,
            demand,
            warscore_bps: 0,
            attacker_exhaustion_bps: 0,
            defender_exhaustion_bps: 0,
            attacker_posture: WarPosture::Advance,
            defender_posture: WarPosture::Defend,
            contested_node: contested,
            siege_progress_bps: 0,
            quarters_elapsed: 0,
            total_casualties: 0,
        });
        self.total_wars_fought = self.total_wars_fought.saturating_add(1);
        self.log_chronicle(format!(
            "战端开启：{att_name}向{def_name}宣战（目标：{}）！",
            demand.label_zh()
        ));
    }

    fn enforce_demand(&mut self, winner: u64, loser: u64, demand: PlayDemand) {
        match demand {
            PlayDemand::CedeFrontier | PlayDemand::LiberateSubject => {
                self.transfer_frontier_node(winner, loser);
            }
            PlayDemand::ForceTribute => {
                if let Some(lp) = self.polities.get_mut(&loser) {
                    let pay = 150.min(lp.treasury.max(0));
                    lp.treasury -= pay;
                    if let Some(wp) = self.polities.get_mut(&winner) {
                        wp.treasury += pay;
                    }
                }
            }
            PlayDemand::OpenMarket => {
                self.embargoes.remove(&Self::rel_key(winner, loser));
            }
        }
    }

    fn transfer_node(&mut self, sid: u64, new_owner: u64) {
        let Some(node) = self.nodes.get_mut(&sid) else {
            return;
        };
        let old_owner = node.owner_polity;
        if old_owner == new_owner {
            return;
        }
        self.works.kilns.remove(&(old_owner, sid));
        if self
            .works
            .active
            .get(&old_owner)
            .is_some_and(|job| job.site == sid)
        {
            self.works.active.remove(&old_owner);
            self.chronicle.push(format!(
                "Q{} · 聚落 {sid} 易主，工程中止",
                self.quarter_index
            ));
            if self.chronicle.len() > 80 {
                self.chronicle.remove(0);
            }
        }
        node.owner_polity = new_owner;
        // Civ 6 rule: captured city starts at 50% loyalty.
        node.loyalty_bps = 5000;
        node.control_bps = clamp_bps(node.control_bps - 1500, 1500, BPS_SCALE);
        // Ensure old owner updates capital if lost.
        let new_old_cap = self
            .nodes
            .values()
            .find(|n| n.owner_polity == old_owner)
            .map(|n| n.settlement_id);
        if let Some(old_p) = self.polities.get_mut(&old_owner)
            && old_p.capital_node == sid
            && let Some(nc) = new_old_cap
        {
            old_p.capital_node = nc;
        }
    }

    fn transfer_frontier_node(&mut self, winner: u64, loser: u64) {
        let loser_nodes: Vec<u64> = self
            .nodes
            .values()
            .filter(|n| n.owner_polity == loser)
            .map(|n| n.settlement_id)
            .collect();
        if loser_nodes.len() <= 1 {
            return;
        }
        let loser_cap = self.polities.get(&loser).map(|p| p.capital_node);
        if let Some(&sid) = loser_nodes.iter().find(|&&id| Some(id) != loser_cap) {
            self.transfer_node(sid, winner);
        }
    }

    fn spawn_secession(&mut self, origin_polity: u64, rebel_node_id: u64) {
        let new_id = self.next_entity_id;
        self.next_entity_id += 1;
        let origin_name = self.polity_name(origin_polity);
        let short = origin_name.chars().take(2).collect::<String>();
        let rebel_name = format!("{short}义军");
        self.polities.insert(
            new_id,
            PolityState {
                id: new_id,
                name_zh: rebel_name.clone(),
                color_hex: "#a82442".to_string(),
                personality: AiPersonality::Revolutionary,
                capital_node: rebel_node_id,
                treasury: 180,
                legitimacy_bps: 4800,
                unity_bps: 5600,
                is_rebel: true,
                origin_polity: Some(origin_polity),
                politics: Default::default(),
                market: Default::default(),
                focus: Default::default(),
                civ: Default::default(),
                stage1: crate::v3_stage1_types::Stage1State {
                    slaves_total: 0,
                    ..Default::default()
                },
                active_event_id: None,
                ai_enabled: true,
            },
        );
        self.transfer_node(rebel_node_id, new_id);
        if let Some(node) = self.nodes.get_mut(&rebel_node_id) {
            node.loyalty_bps = 8500;
            node.army.mobilize(&mut node.age_quarters, 30);
        }
        self.total_secessions = self.total_secessions.saturating_add(1);
        self.log_chronicle(format!(
            "天下裂变：{origin_name}失控，{rebel_name}据守聚落 #{rebel_node_id} 独立起兵！"
        ));
        let mut att = BTreeSet::new();
        att.insert(new_id);
        let mut def = BTreeSet::new();
        def.insert(origin_polity);
        self.spawn_war(att, def, PlayDemand::LiberateSubject);
    }

    // Reserve opening stock with dual-tally wooden contracts (`双联木契`), early
    // insolvent-buyer exclusion, and 3-tier capacity allocation (SSP+Johnson for
    // Tiers 1/2, Hamilton largest-remainder for Tier 3).
    fn settle_routes(&mut self) {
        use crate::river_compact::{
            ContractTerms, DualTallyContract, RouteRequest, TallyState, allocate_three_tier,
            buyer_can_afford_one_unit, good_priority_tier,
        };
        self.last_shipments.clear();
        self.contracts.clear();
        let mut cash = BTreeMap::new();
        let mut opening_stock: BTreeMap<(u64, StrategicGood), i64> = BTreeMap::new();
        for (&id, p) in &mut self.polities {
            cash.insert(id, p.treasury);
            p.market.tariff_revenue_last_q = 0;
            p.market.trade_income_last_q = 0;
            for (&good, st) in &p.market.goods {
                opening_stock.insert((id, good), st.stock.max(0));
            }
        }
        let is_winter = (self.quarter_index % 4) == 3;
        let mut requests: Vec<RouteRequest> = Vec::new();
        let mut routes_by_id: BTreeMap<u64, TradeRoute> = BTreeMap::new();

        // Track running remaining budget per buyer so partial-insolvent buyers
        // never reserve stock or corridor capacity they cannot pay for.
        let mut budget_remaining = cash.clone();
        let max_affordable_sent =
            |avail_cash: i64, route: &TradeRoute, unit_price: i64, tariff_bps: i64| -> (i64, i64) {
                let invoice = |sent: i64| -> Option<(i64, i64)> {
                    let (delivered, _) = TradeRoute {
                        volume: sent,
                        ..route.clone()
                    }
                    .delivered_and_loss();
                    let gross = delivered.checked_mul(unit_price)?;
                    let duty = mul_bps(gross, tariff_bps.clamp(-2500, 5000));
                    let paid = gross.checked_sub(duty)?;
                    Some((delivered, paid))
                };
                if avail_cash < 0 || route.volume <= 0 {
                    return (0, 0);
                }
                let mut lo = 0i64;
                let mut hi = route.volume;
                let mut best_sent = 0i64;
                let mut best_paid = 0i64;
                while lo <= hi {
                    let mid = lo + (hi - lo) / 2;
                    match invoice(mid) {
                        Some((delivered, paid)) if paid <= avail_cash => {
                            if mid == 0 || delivered > 0 {
                                best_sent = mid;
                                best_paid = paid.max(0);
                            }
                            lo = mid + 1;
                        }
                        _ => {
                            if mid == 0 {
                                break;
                            }
                            hi = mid - 1;
                        }
                    }
                }
                if best_sent > 0 {
                    match invoice(best_sent) {
                        Some((d, p)) if d > 0 && p <= avail_cash => (best_sent, best_paid),
                        _ => (0, 0),
                    }
                } else {
                    (0, 0)
                }
            };

        let mut active_routes: Vec<&TradeRoute> = self
            .trade_routes
            .iter()
            .filter(|r| {
                r.active
                    && r.from_polity != r.to_polity
                    && r.volume > 0
                    && !self
                        .embargoes
                        .contains(&Self::rel_key(r.from_polity, r.to_polity))
                    && self.polities.contains_key(&r.from_polity)
                    && self.polities.contains_key(&r.to_polity)
            })
            .collect();
        active_routes.sort_by_key(|r| (good_priority_tier(r.good), r.id));

        for r in active_routes {
            let from_site = self.polities[&r.from_polity].capital_node;
            let to_site = self.polities[&r.to_polity].capital_node;
            let unit_price = base_price_of(r.good);
            let tier = good_priority_tier(r.good);
            let mut contract = DualTallyContract::new(ContractTerms {
                id: r.id,
                from_polity: r.from_polity,
                to_polity: r.to_polity,
                from_site,
                to_site,
                good: r.good,
                contracted_qty: r.volume,
                unit_price,
                issued_q: self.quarter_index,
                due_q: self.quarter_index + 1,
                priority_tier: tier,
            });
            let _ = contract.transition_to(TallyState::Sent);
            let tariff_bps = self.polities[&r.to_polity]
                .market
                .goods
                .get(&r.good)
                .map(|g| g.tariff_bps)
                .unwrap_or(0);
            let avail_budget = budget_remaining.get(&r.to_polity).copied().unwrap_or(0);
            let (affordable_sent, reserved_paid) =
                if buyer_can_afford_one_unit(avail_budget, unit_price, tariff_bps) {
                    max_affordable_sent(avail_budget, r, unit_price, tariff_bps)
                } else {
                    (0, 0)
                };
            // Early insolvent-buyer exclusion & partial-budget cap: exclude unaffordable
            // volume before stock/ferry allocation so bankrupt or cash-tight buyers never
            // lock stock or ferry slots away from solvent peers.
            if affordable_sent <= 0 {
                let _ = contract.transition_to(TallyState::Defaulted);
                self.contracts.insert(r.id, contract);
                continue;
            }
            if let Some(b) = budget_remaining.get_mut(&r.to_polity) {
                *b = (*b - reserved_paid).max(0);
            }
            let _ = contract.transition_to(TallyState::Countersigned);
            let _ = contract.transition_to(TallyState::AwaitingLoad);
            self.contracts.insert(r.id, contract);
            routes_by_id.insert(r.id, r.clone());
            requests.push(RouteRequest {
                id: r.id,
                from_polity: r.from_polity,
                to_polity: r.to_polity,
                from_site,
                to_site,
                good: r.good,
                requested_qty: affordable_sent,
                priority_tier: tier,
            });
        }

        let alloc = allocate_three_tier(&self.map.topology, is_winter, &requests, &opening_stock);
        for (route_id, r) in routes_by_id {
            let sent = alloc.allocated.get(&route_id).copied().unwrap_or(0);
            let Some(contract) = self.contracts.get_mut(&route_id) else {
                continue;
            };
            if sent <= 0 {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            }
            let from = r.from_polity;
            let to = r.to_polity;
            let seller_stock = self.polities[&from]
                .market
                .goods
                .get(&r.good)
                .map(|g| g.stock)
                .unwrap_or(0);
            if seller_stock < sent {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            }
            let Some(import) = self.polities[&to].market.goods.get(&r.good) else {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            };
            let (delivered, lost) = TradeRoute {
                volume: sent,
                ..r.clone()
            }
            .delivered_and_loss();
            if delivered <= 0 || import.stock.checked_add(delivered).is_none() {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            }
            // Duty is withheld from the supplier's gross invoice, subsidy adds to it.
            let Some(gross) = delivered.checked_mul(base_price_of(r.good)) else {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            };
            let duty = mul_bps(gross, import.tariff_bps.clamp(-2500, 5000));
            let Some(paid) = gross.checked_sub(duty) else {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            };
            if cash[&to] < paid || self.polities[&from].treasury.checked_add(paid).is_none() {
                let _ = contract.transition_to(TallyState::Defaulted);
                continue;
            }
            let _ = contract.transition_to(TallyState::InTransit);
            contract.delivered_qty = delivered;
            contract.lost_qty = lost;
            let final_state = if sent >= r.volume {
                TallyState::Completed
            } else {
                TallyState::Partial
            };
            let _ = contract.transition_to(final_state);

            *cash.get_mut(&to).expect("buyer") -= paid;
            let seller = self.polities.get_mut(&from).expect("supplier");
            let seller_good = seller.market.goods.get_mut(&r.good).expect("reserved");
            debug_assert!(seller_good.stock >= sent);
            seller_good.stock -= sent;
            seller.treasury += paid;
            seller.market.trade_income_last_q =
                seller.market.trade_income_last_q.saturating_add(paid);
            let buyer = self.polities.get_mut(&to).expect("buyer");
            buyer.market.goods.get_mut(&r.good).expect("import").stock += delivered;
            buyer.treasury -= paid;
            buyer.market.tariff_revenue_last_q =
                buyer.market.tariff_revenue_last_q.saturating_add(duty);
            self.last_shipments.insert(
                r.id,
                Shipment {
                    sent,
                    delivered,
                    lost,
                    paid,
                    duty,
                },
            );
        }
    }

    fn refresh_all_markets(&mut self) {
        let epoch_idx = self.epoch.index();
        let pids: Vec<u64> = self.polities.keys().copied().collect();
        for pid in pids {
            let mut pop = 0i64;
            let mut grain_t = 0i64;
            let mut troops = 0i64;
            let mut has_iron = false;
            for n in self.nodes.values() {
                if n.owner_polity == pid {
                    pop += n.total_pop();
                    grain_t += n.grain_stock_g / 1_000_000;
                    troops += n.army.total_troops();
                    if n.line.active_pm_id >= 2 {
                        has_iron = true;
                    }
                }
            }
            if pop == 0 {
                continue;
            }
            let mapi_bonus = self.polities[&pid].politics.modifiers().mapi_bonus_bps;
            let p = self.polities.get_mut(&pid).expect("checked");
            p.market
                .refresh_orders(pop, grain_t, epoch_idx, has_iron, troops, mapi_bonus);
            let mkt_grain = p
                .market
                .goods
                .get(&StrategicGood::Grain)
                .map(|g| g.price_coins)
                .unwrap_or(20);
            let mapi = p.market.base_mapi_bps;
            for n in self.nodes.values_mut() {
                if n.owner_polity == pid {
                    let local_supply = (n.grain_stock_g / 1_000_000).max(1);
                    let local_demand = (n.total_pop() / 12).max(1);
                    let state_price =
                        market_price_coins(StrategicGood::Grain, local_demand, local_supply);
                    n.local_grain_price_coins = local_price_coins(mkt_grain, state_price, mapi);
                }
            }
        }
    }

    /// Advance one conserved quarter across ALL polities, AI, markets, politics, focuses,
    /// diplomatic plays, wars, loyalty pressure, secessions, and historical events.
    pub fn step_quarter(&mut self) -> Result<(i64, i64), String> {
        // 1. Conservation bracket starts BEFORE autonomous AI decisions.
        let pop_before = self.total_population();
        let cas_before = self.total_war_casualties;
        let wealth_before = self.total_grain_and_estate_g();
        let transit_loss_before = self.total_transit_loss_g;
        let stage1_net_before = self.stage1_grain_net_g;
        let edict_net_before = self.edict_grain_net_g;
        let mut produced_total: i128 = 0;
        let mut consumed_total: i128 = 0;
        let mut spoiled_total: i128 = 0;

        // 2. Run autonomous AI decisions inside the conservation bracket.
        run_ai_quarter(self);

        let winter_fallow = (self.quarter_index % 4) == 3;
        let polity_mods: BTreeMap<u64, (i64, i64, i64, i64, u64)> = self
            .polities
            .iter()
            .map(|(&pid, p)| {
                let m = p.politics.modifiers();
                let ded_farm = p
                    .civ
                    .active_dedication_def()
                    .map(|d| d.farm_bonus_bps)
                    .unwrap_or(0);
                (
                    pid,
                    (
                        m.farm_yield_bonus_bps + ded_farm,
                        m.spoilage_reduction_bps,
                        m.control_bonus_bps + p.stage1.accounting_control_bonus_bps(),
                        m.army_org_bonus_bps,
                        p.capital_node,
                    ),
                )
            })
            .collect();

        // 3. Per-settlement agriculture, tax leakage, consumption, spoilage & army supply.
        let fired = self.fire_kilns();
        let mut pending = std::mem::take(&mut self.pending_grain_deltas);
        let mut polity_tax_income: BTreeMap<u64, i64> = BTreeMap::new();
        let mut max_phase_gap_g: i64 = 0;
        let mut voucher_count: usize = 0;
        for node in self.nodes.values_mut() {
            let owner = node.owner_polity;
            let (farm_bonus, spoil_red, ctrl_bonus, _org_bonus, cap_id) =
                polity_mods.get(&owner).copied().unwrap_or((0, 0, 0, 0, 0));
            let pop = node.total_pop();
            let p_delta = pending.remove(&node.settlement_id).unwrap_or_default();
            let opening = node.grain_stock_g.saturating_sub(p_delta.net_stock_delta());
            voucher_count = voucher_count.saturating_add(p_delta.vouchers.len());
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
            let loyalty_penalty = if node.loyalty_bps < 2500 {
                -5000
            } else if node.loyalty_bps < 7500 {
                -2500
            } else {
                0
            };
            let base_prod_g = 3_600_000_i64;
            let prod_g = mul_bps(
                base_prod_g,
                clamp_bps(
                    node.soil_fertility_bps
                        + canal_bonus
                        + livestock_bonus
                        + farm_bonus
                        + loyalty_penalty,
                    2000,
                    22_000,
                ),
            );
            let eff_ctrl = clamp_bps(node.control_bps + ctrl_bonus, 0, BPS_SCALE);
            let (state_grain, estate_grain) = collect_tax_with_estate_leakage(prod_g, eff_ctrl);
            node.grain_stock_g = node.grain_stock_g.saturating_add(state_grain);
            node.local_estate_wealth_g = node.local_estate_wealth_g.saturating_add(estate_grain);
            produced_total += i128::from(prod_g);
            *polity_tax_income.entry(owner).or_insert(0) += (state_grain / 180_000).max(1);

            let demand_g = pop * 6_500;
            let eaten_g = demand_g.min(node.grain_stock_g);
            node.grain_stock_g -= eaten_g;
            consumed_total += i128::from(eaten_g);

            let spoil_yr_bps =
                (pottery_spoilage_rate_bps(node.has_pottery, false) - spoil_red).max(100);
            let inside = node.grain_stock_g.min(node.granary_cap_g);
            let outside = (node.grain_stock_g - node.granary_cap_g).max(0);
            let spoiled_g = mul_bps(inside, spoil_yr_bps / 4) + mul_bps(outside, 625);
            let kiln = fired.contains(&node.settlement_id);
            let protected = if kiln {
                mul_bps(inside, spoil_yr_bps / 4) / 4
            } else {
                0
            };
            let actual_spoil = (spoiled_g - protected).min(node.grain_stock_g);
            node.grain_stock_g -= actual_spoil;
            spoiled_total += i128::from(actual_spoil);

            let book = crate::river_works::FoodBook {
                kiln,
                protected,
                quarter: self.quarter_index + 1,
                start: opening,
                opening,
                aid_in: p_delta.aid_in,
                aid_out: p_delta.aid_out,
                freight_in: p_delta.freight_in,
                freight_out: p_delta.freight_out,
                freight_loss: p_delta.freight_loss,
                edict: p_delta.edict,
                transit_loss: p_delta.transit_loss,
                production: prod_g,
                estate: p_delta.estate.saturating_add(estate_grain),
                demand: demand_g,
                eaten: eaten_g,
                spoiled: actual_spoil,
                end: node.grain_stock_g,
                closing: node.grain_stock_g,
                vouchers: p_delta.vouchers,
            };
            let res = book.phase_residual_g().abs();
            if res > max_phase_gap_g {
                max_phase_gap_g = res;
            }
            self.food_book.insert(node.settlement_id, book);

            // Recompute real supply status before attrition tick.
            let garrison_need_g = node.army.total_troops().saturating_mul(2_000);
            let has_local_food =
                node.grain_stock_g >= garrison_need_g && (eaten_g >= demand_g || demand_g == 0);
            let supply_linked =
                node.settlement_id == cap_id || node.market_access_bps.unwrap_or(0) >= 2000;
            node.army.supplied = has_local_food && supply_linked;
            node.army.tick_supply();
            let _ = mapi_market_spread_bps(node.market_access_bps, 400);
        }

        self.settle_routes();
        self.settle_works();

        // 5. Advance Polity Treasury, Focus Trees, Law Enactments, Era Score & Random Events.
        let pids: Vec<u64> = self.polities.keys().copied().collect();
        let mut pending_secessions: Vec<(u64, u64)> = Vec::new();
        for pid in pids {
            let roll =
                mix64(self.seed ^ self.quarter_index.wrapping_mul(17) ^ pid.wrapping_mul(97));
            let tax = polity_tax_income.get(&pid).copied().unwrap_or(0);
            let (done_focus, rev_risk, enacted_law, cap_id, age_changed) = {
                let p = self.polities.get_mut(&pid).expect("checked");
                p.treasury = p.treasury.saturating_add(tax);
                p.civ.civic_points = p.civ.civic_points.saturating_add(1);
                p.stage1.tick_quarter();
                let (enacted, rev) = p.politics.tick_quarter(p.legitimacy_bps, p.unity_bps, roll);
                let done = p.focus.tick_quarter();
                if let Some(def) = done {
                    p.treasury = p.treasury.saturating_add(def.reward.treasury);
                    p.legitimacy_bps =
                        clamp_bps(p.legitimacy_bps + def.reward.legitimacy_bps, 0, BPS_SCALE);
                    p.unity_bps = clamp_bps(p.unity_bps + def.reward.unity_bps, 0, BPS_SCALE);
                    p.civ.era_score += def.reward.era_score;
                    if def.reward.mapi_bps != 0 {
                        p.market.base_mapi_bps =
                            clamp_bps(p.market.base_mapi_bps + def.reward.mapi_bps, 0, BPS_SCALE);
                    }
                    if let Some(g) = p.market.goods.get_mut(&StrategicGood::Timber) {
                        g.stock = g.stock.saturating_add(def.reward.timber);
                    }
                    if let Some(g) = p.market.goods.get_mut(&StrategicGood::Iron) {
                        g.stock = g.stock.saturating_add(def.reward.iron);
                    }
                    if let Some(g) = p.market.goods.get_mut(&StrategicGood::Coal) {
                        g.stock = g.stock.saturating_add(def.reward.coal);
                    }
                }
                // Spawn periodic historical event if none active.
                if p.active_event_id.is_none() && roll.is_multiple_of(14) {
                    let candidates: Vec<&str> = EVENT_LIBRARY
                        .iter()
                        .filter(|e| e.min_epoch <= self.epoch.index())
                        .map(|e| e.id)
                        .collect();
                    if !candidates.is_empty() {
                        let pick = candidates[(roll as usize / 13) % candidates.len()];
                        p.active_event_id = Some(pick.to_string());
                    }
                }
                let age_ch = p.civ.evaluate_epoch_transition(self.epoch);
                (done, rev, enacted, p.capital_node, age_ch)
            };
            if let Some(def) = done_focus {
                if def.reward.grain_t != 0 {
                    let mut exact_delta_i64: i64 = 0;
                    if let Some(n) = self.nodes.get_mut(&cap_id) {
                        let old_stock = i128::from(n.grain_stock_g);
                        let delta_i128 = i128::from(def.reward.grain_t).saturating_mul(1_000_000);
                        let next_stock = old_stock
                            .saturating_add(delta_i128)
                            .clamp(0, i128::from(i64::MAX))
                            as i64;
                        n.grain_stock_g = next_stock;
                        let exact = i128::from(next_stock) - old_stock;
                        self.edict_grain_net_g = self.edict_grain_net_g.saturating_add(exact);
                        exact_delta_i64 = exact as i64;
                    }
                    if exact_delta_i64 != 0
                        && let Some(fb) = self.food_book.get_mut(&cap_id)
                    {
                        let vid = self.next_voucher_id;
                        self.next_voucher_id = self.next_voucher_id.saturating_add(1);
                        fb.edict = fb.edict.saturating_add(exact_delta_i64);
                        fb.end = fb.end.saturating_add(exact_delta_i64);
                        fb.closing = fb.closing.saturating_add(exact_delta_i64);
                        fb.vouchers.push(crate::river_works::TransferVoucher {
                            id: vid,
                            quarter: self.quarter_index + 1,
                            from_polity: pid,
                            to_polity: pid,
                            from_site: cap_id,
                            to_site: cap_id,
                            sent_g: exact_delta_i64.abs(),
                            delivered_g: exact_delta_i64.max(0),
                            loss_g: 0,
                            reason: format!("FOCUS:{}", def.id),
                        });
                        voucher_count = voucher_count.saturating_add(1);
                        let res = fb.phase_residual_g().abs();
                        if res > max_phase_gap_g {
                            max_phase_gap_g = res;
                        }
                    }
                }
                if def.reward.army_org_bps != 0 {
                    for n in self.nodes.values_mut() {
                        if n.owner_polity == pid
                            && (n.settlement_id == cap_id || n.army.total_troops() > 0)
                        {
                            n.army.org_bps =
                                clamp_bps(n.army.org_bps + def.reward.army_org_bps, 0, BPS_SCALE);
                        }
                    }
                }
                if def.reward.canal_capital
                    && let Some(n) = self.nodes.get_mut(&cap_id)
                {
                    n.has_canal = true;
                    n.has_drainage = true;
                }
                if def.reward.upgrade_roads
                    && let Some(n) = self.nodes.get_mut(&cap_id)
                {
                    n.road_tier = RoadTier::StonePaved;
                }
                if def.reward.fort_frontier
                    && let Some(n) = self.nodes.get_mut(&cap_id)
                {
                    n.fort_level = (n.fort_level + 1).min(3);
                }
                if pid == self.player_polity_id {
                    let pn = self.polity_name(pid);
                    self.log_chronicle(format!("{pn}完成国策「{}」！", def.title_zh));
                }
            }
            if let Some((slot, tier)) = enacted_law
                && pid == self.player_polity_id
            {
                let pn = self.polity_name(pid);
                self.log_chronicle(format!(
                    "{pn}颁布新法典：{} 第{}阶生效！",
                    law_slot_name_zh(slot),
                    tier + 1
                ));
            }
            if let Some(new_age) = age_changed
                && pid == self.player_polity_id
            {
                self.log_chronicle(format!(
                    "纪元跃迁：{}进入「{}」！",
                    self.polity_name(pid),
                    age_name_zh(new_age)
                ));
            }
            if rev_risk
                && self.polities.len() < 12
                && let Some(rebel_sid) = self
                    .nodes
                    .values()
                    .find(|n| n.owner_polity == pid && n.settlement_id != cap_id)
                    .map(|n| n.settlement_id)
            {
                pending_secessions.push((pid, rebel_sid));
            }
        }

        // 6. Escalate Vic3 Diplomatic Plays -> War breaks out at escalation >= 100.
        let mut new_wars = Vec::new();
        for play in &mut self.diplomatic_plays {
            if play.resolved {
                continue;
            }
            play.escalation = play.escalation.saturating_add(20);
            if play.escalation >= 100 {
                play.resolved = true;
                play.resolution_note = "谈判破裂，全面开战".to_string();
                new_wars.push((
                    play.initiator_side.clone(),
                    play.target_side.clone(),
                    play.demand,
                ));
            }
        }
        for (att, def, demand) in new_wars {
            self.spawn_war(att, def, demand);
        }

        // 7. Resolve Active Wars: real frontline battle casualties + siege + warscore!
        let mut finished_wars = Vec::new();
        for idx in 0..self.wars.len() {
            let war = self.wars[idx].clone();
            let att_id = *war.attackers.iter().next().unwrap_or(&1);
            let def_id = *war.defenders.iter().next().unwrap_or(&2);
            let att_node_id = self
                .nodes
                .values()
                .find(|n| n.owner_polity == att_id && n.army.total_troops() > 0)
                .or_else(|| self.nodes.values().find(|n| n.owner_polity == att_id))
                .map(|n| n.settlement_id);
            let def_node_id = war
                .contested_node
                .filter(|id| self.nodes.get(id).is_some_and(|n| n.owner_polity == def_id))
                .or_else(|| {
                    self.nodes
                        .values()
                        .find(|n| n.owner_polity == def_id)
                        .map(|n| n.settlement_id)
                });
            if let (Some(anid), Some(dnid)) = (att_node_id, def_node_id) {
                let att_troops = self.nodes[&anid].army.total_troops();
                let def_troops = self.nodes[&dnid].army.total_troops();
                let att_org = self.nodes[&anid].army.org_bps;
                let def_org = self.nodes[&dnid].army.org_bps;
                let fort_lvl = self.nodes[&dnid].fort_level;
                let river_crossing = crate::river_compact::topology_has_river_crossing(
                    &self.map.topology,
                    anid,
                    dnid,
                );
                let (aloss, dloss, aorg_d, dorg_d) = resolve_battle_exchange(BattleCtx {
                    att_troops,
                    def_troops,
                    att_org_bps: att_org,
                    def_org_bps: def_org,
                    fort_level: fort_lvl,
                    river_crossing,
                    att_posture: war.attacker_posture,
                    def_posture: war.defender_posture,
                });
                let real_a = self
                    .nodes
                    .get_mut(&anid)
                    .expect("checked")
                    .army
                    .take_casualties(aloss);
                let real_d = self
                    .nodes
                    .get_mut(&dnid)
                    .expect("checked")
                    .army
                    .take_casualties(dloss);
                self.nodes.get_mut(&anid).expect("checked").army.org_bps =
                    (att_org - aorg_d).max(0);
                self.nodes.get_mut(&dnid).expect("checked").army.org_bps =
                    (def_org - dorg_d).max(0);
                self.total_war_casualties += real_a + real_d;

                let w = &mut self.wars[idx];
                w.quarters_elapsed += 1;
                w.contested_node = Some(dnid);
                w.total_casualties += real_a + real_d;
                w.attacker_exhaustion_bps =
                    clamp_bps(w.attacker_exhaustion_bps + 350 + real_a * 40, 0, BPS_SCALE);
                w.defender_exhaustion_bps =
                    clamp_bps(w.defender_exhaustion_bps + 350 + real_d * 40, 0, BPS_SCALE);
                let ws_shift = (real_d - real_a) * 180
                    + if w.attacker_posture == WarPosture::Besiege {
                        650
                    } else {
                        250
                    };
                w.warscore_bps = clamp_bps(w.warscore_bps + ws_shift, -BPS_SCALE, BPS_SCALE);
                if w.warscore_bps >= 500 || real_d >= real_a {
                    w.siege_progress_bps = clamp_bps(w.siege_progress_bps + 2200, 0, BPS_SCALE);
                }
                if w.siege_progress_bps >= BPS_SCALE || w.warscore_bps >= 7500 {
                    finished_wars.push((idx, att_id, def_id, dnid));
                } else if w.warscore_bps <= -7500 {
                    finished_wars.push((idx, def_id, att_id, anid));
                }
            } else {
                finished_wars.push((idx, att_id, def_id, 0));
            }
        }
        // Apply conquered wars from back to front so indices stay valid.
        finished_wars.sort_by_key(|a| std::cmp::Reverse(a.0));
        for (idx, winner, loser, seized_node) in finished_wars {
            if idx < self.wars.len() {
                self.wars.remove(idx);
                if seized_node > 0 {
                    self.transfer_node(seized_node, winner);
                }
                let wn = self.polity_name(winner);
                let ln = self.polity_name(loser);
                self.log_chronicle(format!("{wn}大败{ln}，夺取要邑并终结战事！"));
            }
        }

        // 8. Civ 6 Loyalty Pressure tick per node -> Flip / Secede if loyalty reaches 0!
        if self.quarter_index.is_multiple_of(2) {
            let pressure_snapshot: Vec<(u64, u64, i32, i32, i64, i64)> = self
                .nodes
                .values()
                .map(|n| {
                    let meta = &self.map.nodes[&SettlementId(n.settlement_id)];
                    let age_mult = self
                        .polities
                        .get(&n.owner_polity)
                        .map(|p| age_loyalty_mult_bps(p.civ.age))
                        .unwrap_or(BPS_SCALE);
                    let is_cap = self
                        .polities
                        .get(&n.owner_polity)
                        .is_some_and(|p| p.capital_node == n.settlement_id);
                    let weight = mul_bps(n.total_pop() * if is_cap { 2 } else { 1 }, age_mult);
                    (
                        n.settlement_id,
                        n.owner_polity,
                        meta.x,
                        meta.y,
                        weight,
                        n.army.total_troops(),
                    )
                })
                .collect();

            for (sid, owner, sx, sy, _w, garrison) in &pressure_snapshot {
                let mut dom_p = 0i64;
                let mut foreign_by_owner: BTreeMap<u64, i64> = BTreeMap::new();
                for (_osid, oowner, ox, oy, oweight, _) in &pressure_snapshot {
                    let dist = ((sx - ox).abs() + (sy - oy).abs()) / 28;
                    if dist >= 10 {
                        continue;
                    }
                    let exerted = (oweight * (10 - i64::from(dist))) / 10;
                    if oowner == owner {
                        dom_p += exerted;
                    } else {
                        *foreign_by_owner.entry(*oowner).or_insert(0) += exerted;
                    }
                }
                let best_foreign = foreign_by_owner.values().copied().max().unwrap_or(0);
                let (unity, radicals) = self
                    .polities
                    .get(owner)
                    .map(|p| (p.unity_bps, p.politics.radicals_bps))
                    .unwrap_or((6000, 1000));
                let delta =
                    compute_loyalty_delta_bps(dom_p, best_foreign, *garrison, unity, radicals);
                let node = self.nodes.get_mut(sid).expect("checked");
                node.loyalty_bps = clamp_bps(node.loyalty_bps + delta, 0, BPS_SCALE);
                if node.loyalty_bps == 0 && self.polities.len() < 12 {
                    pending_secessions.push((*owner, *sid));
                }
            }
        }

        pending_secessions.sort();
        pending_secessions.dedup_by_key(|pair| pair.1);
        for (origin, sid) in pending_secessions {
            if self.polities.len() < 12
                && self
                    .nodes
                    .get(&sid)
                    .is_some_and(|n| n.owner_polity == origin)
            {
                let owned_count = self
                    .nodes
                    .values()
                    .filter(|n| n.owner_polity == origin)
                    .count();
                if owned_count >= 3 {
                    self.spawn_secession(origin, sid);
                }
            }
        }

        // 9. Advance clock, refresh markets & sync mirrors.
        self.quarter_index += 1;
        let (year, _) = calendar_year_season(self.quarter_index);
        self.epoch = EpochId::from_year(year);
        self.refresh_all_markets();
        self.sync_player_mirrors();

        // 10. Strict zero-error conservation proof!
        let pop_after = self.total_population();
        let cas_after = self.total_war_casualties;
        let wealth_after = self.total_grain_and_estate_g();
        let transit_loss_delta =
            i128::from(self.total_transit_loss_g) - i128::from(transit_loss_before);
        let stage1_net_delta = self.stage1_grain_net_g - stage1_net_before;
        let edict_net_delta = self.edict_grain_net_g - edict_net_before;
        let pop_err = (pop_after + (cas_after - cas_before)) - pop_before;
        let grain_err = (wealth_after
            - (wealth_before + produced_total
                - consumed_total
                - spoiled_total
                - transit_loss_delta
                + stage1_net_delta
                + edict_net_delta)) as i64;

        // Retain bounded 32-quarter ledger ring and 80-entry audit log.
        self.food_book_ring.push_back(self.food_book.clone());
        while self.food_book_ring.len() > 32 {
            self.food_book_ring.pop_front();
        }
        self.audit_log.push_back(crate::river_works::AuditReceipt {
            quarter: self.quarter_index,
            pop_err,
            grain_err_g: grain_err,
            max_phase_gap_g,
            voucher_count,
            transit_loss_g: transit_loss_delta as i64,
            edict_net_g: (stage1_net_delta + edict_net_delta) as i64,
        });
        while self.audit_log.len() > 80 {
            self.audit_log.pop_front();
        }

        if pop_err != 0 || grain_err != 0 || max_phase_gap_g != 0 {
            return Err(format!(
                "causal world conservation error at q={}: pop_err={pop_err}, grain_err={grain_err}, phase_gap={max_phase_gap_g}",
                self.quarter_index
            ));
        }
        Ok((pop_err, grain_err))
    }

    /// Full-field deterministic state digest covering every mutable simulation field
    /// required for V3.1 save/load/resume equivalence (`A2`).
    #[must_use]
    pub fn state_digest_v2(&self) -> String {
        use std::fmt::Write as _;
        let mut buf = format!(
            "HTM-V3.1-FULL|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}|{}",
            self.seed,
            self.quarter_index,
            self.epoch.index(),
            self.player_polity_id,
            self.legitimacy_bps,
            self.unity_bps,
            self.map.map_hash,
            self.next_entity_id,
            self.next_voucher_id,
            self.command_count,
            self.ai_commands_executed,
            self.total_population(),
            self.total_war_casualties,
            self.total_grain_and_estate_g(),
            self.total_transit_loss_g,
            self.total_secessions,
            self.total_wars_fought,
            self.stage1_grain_net_g,
            self.edict_grain_net_g,
            self.polities.len(),
        );
        let _ = write!(
            buf,
            "|ST:{:?}|LW:{:?}|LR:{:?}|CH:{:?}|W:{:?}|FB:{:?}|SH:{:?}|CT:{:?}|PG:{:?}",
            self.strata,
            self.laws,
            self.relations,
            self.chronicle,
            self.works,
            self.food_book,
            self.last_shipments,
            self.contracts,
            self.pending_grain_deltas,
        );
        let _ = write!(buf, "|FBR:{}", self.food_book_ring.len());
        for snap in &self.food_book_ring {
            let _ = write!(buf, "|RS:{}", snap.len());
            for (&sid, fb) in snap {
                let _ = write!(buf, ":{sid}={fb:?}");
            }
        }
        let _ = write!(buf, "|AL:{}", self.audit_log.len());
        for receipt in &self.audit_log {
            let _ = write!(buf, ";{receipt:?}");
        }

        for p in self.polities.values() {
            let _ = write!(
                buf,
                "|P{}:{}:{}:{:?}:{}:{}:{}:{}:{}:{:?}:{}:{}:{}:{}:{}:{}:{}:{}:{:?}:{}:{}:{:?}:{:?}",
                p.id,
                p.name_zh,
                p.color_hex,
                p.personality,
                p.treasury,
                p.legitimacy_bps,
                p.unity_bps,
                p.ai_enabled,
                p.is_rebel,
                p.origin_polity,
                p.capital_node,
                p.politics.radicals_bps,
                p.politics.loyalists_bps,
                p.politics.cancel_cooldown_q,
                p.politics.laws_passed_count,
                p.civ.era_score,
                p.civ.civic_points,
                p.civ.wonders_built,
                p.civ.last_epoch_evaluated,
                p.stage1.slaves_total,
                p.stage1.corvee_pool,
                p.active_event_id,
                p.civ.active_dedication,
            );
            let _ = write!(
                buf,
                "|PS:{:?}|PM:{:?}|PL:{:?}:{:?}",
                p.politics.strata,
                p.politics.movements,
                p.politics.active_enactment,
                p.politics.enacted_tiers,
            );
            let _ = write!(
                buf,
                "|SC:{}:{}:{}:{}:{}:{:?}|EX:{:?}|FC:{:?}|CV:{:?}:{:?}:{:?}",
                p.stage1.temple_piety_bps,
                p.stage1.stage1_phase,
                p.stage1.cowrie_credit,
                p.stage1.clay_token_level,
                p.stage1.total_executions,
                p.stage1.cooldowns,
                p.stage1.executed_ids,
                p.focus,
                p.civ.age,
                p.civ.unlocked_traditions,
                p.civ.triumphs,
            );
            let _ = write!(
                buf,
                "|MP:{}:{:?}:{}:{}:{}",
                p.market.base_mapi_bps,
                p.market.customs_union_leader,
                p.market.trade_income_last_q,
                p.market.tariff_revenue_last_q,
                p.market.gdp_estimate,
            );
            for (&g, st) in &p.market.goods {
                let _ = write!(
                    buf,
                    "|G{g:?}:{}:{}:{}:{}:{}:{}:{}",
                    st.buy_orders,
                    st.sell_orders,
                    st.price_ratio_bps,
                    st.price_coins,
                    st.shortage_penalty_bps,
                    st.tariff_bps,
                    st.stock,
                );
            }
        }
        for (&(a, b), rel) in &self.pairwise_relations {
            let _ = write!(
                buf,
                "|R{a}-{b}:{}:{}:{}:{}",
                rel.trust_bps, rel.favors_owed_bps, rel.ae_bps, rel.allied
            );
        }
        let _ = write!(
            buf,
            "|EM:{:?}|TR:{:?}|DP:{:?}|WR:{:?}",
            self.embargoes, self.trade_routes, self.diplomatic_plays, self.wars
        );
        for n in self.nodes.values() {
            let _ = write!(
                buf,
                "|N{}:{}:{}:{}:{}:{}:{}:{}:{:?}:{}:{}:{}:{}:{}:{}:{}:{}:{}:{}:{}:{}:{}:{}:{:?}:{}:{}:{}:{:?}",
                n.settlement_id,
                n.owner_polity,
                n.grain_stock_g,
                n.granary_cap_g,
                n.local_estate_wealth_g,
                n.control_bps,
                n.proximity_bps,
                n.loyalty_bps,
                n.market_access_bps,
                n.local_grain_price_coins,
                n.has_canal,
                n.has_drainage,
                n.has_pottery,
                n.has_wonder,
                n.fort_level,
                n.road_tier.cost_bps(),
                n.soil_fertility_bps,
                n.salinity_bps,
                n.line.active_pm_id,
                n.line.family_id,
                n.line.efficiency_bps,
                n.line.level,
                n.livestock.herd_head,
                n.army.mobilized_by_slot,
                n.army.org_bps,
                n.army.equip_ratio_bps,
                n.army.supplied,
                n.goods,
            );
            buf.push_str("|AQ:");
            for (idx, &count) in n.age_quarters.iter().enumerate() {
                if count != 0 {
                    let _ = write!(buf, "{idx}={count},");
                }
            }
        }
        sha256(buf)
    }

    #[must_use]
    pub fn state_digest(&self) -> String {
        self.state_digest_v2()
    }

    /// Serialize full strategic state into checkpoint bytes (no `rusqlite`/`zstd` in this crate).
    pub fn to_checkpoint_bytes(&self) -> Result<Vec<u8>, String> {
        serde_json::to_vec(self).map_err(|e| format!("encode strategy checkpoint: {e}"))
    }

    /// Restore full strategic state from checkpoint bytes.
    pub fn from_checkpoint_bytes(bytes: &[u8]) -> Result<Self, String> {
        serde_json::from_slice(bytes).map_err(|e| format!("decode strategy checkpoint: {e}"))
    }

    /// Serialize a committed `CausalCommand` entry for `SaveVaultV3::append_cmd_log`.
    pub fn encode_cmd_log_entry(cmd: &CausalCommand) -> Result<Vec<u8>, String> {
        serde_json::to_vec(cmd).map_err(|e| format!("encode cmd_log entry: {e}"))
    }

    /// Deserialize a `CausalCommand` entry from `SaveVaultV3::load_cmd_log_*`.
    pub fn decode_cmd_log_entry(bytes: &[u8]) -> Result<CausalCommand, String> {
        serde_json::from_slice(bytes).map_err(|e| format!("decode cmd_log entry: {e}"))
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

    #[must_use]
    pub fn focus_branch_for(&self, polity_id: u64) -> FocusBranch {
        self.polities
            .get(&polity_id)
            .map(|p| p.personality.preferred_focus_branch())
            .unwrap_or(FocusBranch::Hydraulic)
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
        assert_eq!(
            steady.total_population() + steady.total_war_casualties,
            aggressive.total_population() + aggressive.total_war_casualties
        );
    }

    #[test]
    fn multi_polity_ai_plays_focus_laws_diplomacy_and_wars_with_zero_error() {
        let mut world = StrategyWorldV2::create(20261226).expect("world");
        // Drive player stability low to verify secession/revolution trigger can fire cleanly too.
        if let Some(p) = world.polities.get_mut(&1) {
            p.unity_bps = 2500;
            p.politics.radicals_bps = 8200;
        }
        for _ in 0..64 {
            assert_eq!(world.step_quarter().unwrap(), (0, 0));
        }
        assert!(
            world.ai_commands_executed > 20,
            "AI must actively govern empires"
        );
        assert!(
            world.total_wars_fought >= 1,
            "AI diplomatic plays must escalate to war"
        );
        assert!(
            world.total_secessions >= 1,
            "extreme radicals/low unity must trigger secession"
        );
        assert!(world.polities.len() >= 7, "rebel state must exist on map");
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

    #[test]
    fn stage1_all_12_domains_execute_with_zero_conservation_error() {
        use crate::v3_stage1_catalog::all_stage1_actions;
        use crate::v3_stage1_types::Stage1Domain;

        let mut world = StrategyWorldV2::create(6000).expect("world");
        // Ensure comfortable resources to test actions across all 12 domains.
        if let Some(p) = world.polities.get_mut(&1) {
            p.treasury = 5000;
            p.stage1.corvee_pool = 300;
        }
        if let Some(n) = world.nodes.get_mut(&101) {
            n.grain_stock_g = 80_000_000;
        }
        let digest_before = world.state_digest();
        // Pick first phase-0/1 action from each of the 12 domains.
        let mut first_id = String::new();
        for d in Stage1Domain::ALL {
            let act = all_stage1_actions()
                .iter()
                .find(|a| a.domain == d && a.phase <= 1)
                .expect("phase 0/1 action exists");
            if first_id.is_empty() {
                first_id = act.id.to_string();
            }
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: act.id.to_string(),
                    settlement_id: 101,
                    peer_polity: 2,
                })
                .unwrap_or_else(|e| panic!("action {} ({}) failed: {e}", act.id, act.title_zh));
        }
        // Cooldown must reject immediate repeat of the same action.
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: first_id,
                    settlement_id: 101,
                    peer_polity: 2,
                })
                .is_err()
        );
        // Must reject targeting enemy settlement.
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: "S1-002".to_string(),
                    settlement_id: 113,
                    peer_polity: 2,
                })
                .is_err()
        );
        assert_eq!(world.polities[&1].stage1.executed_ids.len(), 12);
        assert!(world.polities[&1].stage1.stage1_phase >= 1);
        assert_ne!(world.state_digest(), digest_before);
        for _ in 0..8 {
            assert_eq!(world.step_quarter().unwrap(), (0, 0));
        }
    }

    #[test]
    fn stage1_audit_fixes_block_exploits_and_ai_advances() {
        let mut world = StrategyWorldV2::create(600001).expect("world");
        // 1. Phase gating: Phase-5 decree rejected while in Phase 0.
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: "S1-215".to_string(),
                    settlement_id: 101,
                    peer_polity: 2,
                })
                .is_err()
        );
        // 2. Free-treasury slave exploit blocked when slaves_total < required.
        if let Some(p) = world.polities.get_mut(&1) {
            p.stage1.stage1_phase = 5;
            p.stage1.slaves_total = 0;
            p.stage1.corvee_pool = 0;
            if let Some(g) = p.market.goods.get_mut(&StrategicGood::Copper) {
                g.stock = 0;
            }
            if let Some(g) = p.market.goods.get_mut(&StrategicGood::Tin) {
                g.stock = 0;
            }
        }
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: "S1-237".to_string(),
                    settlement_id: 101,
                    peer_polity: 2,
                })
                .is_err()
        );
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: "S1-239".to_string(),
                    settlement_id: 101,
                    peer_polity: 2,
                })
                .is_err()
        );
        // 3. Negative copper/tin precondition blocked.
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: "S1-169".to_string(),
                    settlement_id: 101,
                    peer_polity: 2,
                })
                .is_err()
        );
        // 4. Invalid peer_polity blocked on diplomacy decree.
        assert!(
            world
                .apply_command(CausalCommand::ExecuteStage1Action {
                    action_id: "S1-406".to_string(),
                    settlement_id: 101,
                    peer_polity: 0,
                })
                .is_err()
        );
        // 5. All 5 AI polities escape phase 1 soft-lock with zero conservation error.
        let mut ai_world = StrategyWorldV2::create(600002).expect("ai world");
        for _ in 0..160 {
            assert_eq!(ai_world.step_quarter().unwrap(), (0, 0));
        }
        for pid in 2..=6u64 {
            assert!(
                ai_world.polities[&pid].stage1.stage1_phase >= 2,
                "AI polity {pid} stuck at phase {} ({} executed)",
                ai_world.polities[&pid].stage1.stage1_phase,
                ai_world.polities[&pid].stage1.executed_ids.len()
            );
        }
    }
}
