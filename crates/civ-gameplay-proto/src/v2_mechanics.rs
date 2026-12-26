//! V2.0 grand strategy mechanics catalog (`M-001`–`M-160`).
//!
//! Pure deterministic fixed-point (`i64`/`i128` bps & grams) math.
//! Zero `HashMap`, zero `#[allow]`, explicit `Option` for unknown/unobserved values.

use civ_protocol::v2::{BPS_SCALE, EpochId, StrategicGood};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Clamp a bps value into `[lo, hi]`.
#[must_use]
pub const fn clamp_bps(v: i64, lo: i64, hi: i64) -> i64 {
    if v < lo {
        lo
    } else if v > hi {
        hi
    } else {
        v
    }
}

/// Exact integer bps multiplication rounding toward zero: `value * bps / 10_000`.
#[must_use]
pub fn mul_bps(value: i64, bps: i64) -> i64 {
    ((i128::from(value) * i128::from(bps)) / i128::from(BPS_SCALE)) as i64
}

// ---------------------------------------------------------------------------
// A. Climate, Hydrology & Ecology (M-001..=M-015)
// ---------------------------------------------------------------------------

/// M-002: Holocene millennial climate offset in `[-1800, +1500] bps` (200-yr cycle spline).
#[must_use]
pub fn holocene_offset_bps(quarter_index: u64) -> i64 {
    let phase = ((quarter_index / 800) % 20) as i64;
    // Triangle wave spanning [-1800, +1500] smoothly with integer math.
    let raw = if phase <= 10 {
        -1800 + phase * 330
    } else {
        1500 - (phase - 10) * 330
    };
    clamp_bps(raw, -1800, 1500)
}

/// M-004: Spring flood peak coupled to upstream deforestation & dike level.
#[must_use]
pub fn flood_risk_bps(rain_excess_bps: i64, upstream_forest_bps: i64, dike_bps: i64) -> i64 {
    let deforest_penalty = if upstream_forest_bps < 3000 {
        2400
    } else {
        (10_000 - upstream_forest_bps) / 4
    };
    (rain_excess_bps + deforest_penalty - dike_bps).max(0)
}

/// M-006 & M-009: Soil fertility evolution with fallow rotation and irrigation salinization.
#[must_use]
pub fn soil_step_bps(
    fertility_bps: i64,
    salinity_bps: i64,
    fallow: bool,
    irrigated: bool,
    has_drainage: bool,
) -> (i64, i64) {
    let new_salinity = if !irrigated {
        salinity_bps
    } else if has_drainage {
        (salinity_bps - 80).max(0)
    } else {
        (salinity_bps + 15).min(4000)
    };
    let delta = if fallow {
        900
    } else {
        -150 - new_salinity / 20
    };
    let new_fert = clamp_bps(fertility_bps + delta, 2000, 12_000);
    (new_fert, new_salinity)
}

/// M-010: River siltation and channel avulsion check.
#[must_use]
pub const fn check_avulsion(silt_bps: i64, flood_bps: i64) -> bool {
    silt_bps > 8500 && flood_bps > 2000
}

/// M-012: Domestication / crop tier base yield (`kg/ha/yr`).
#[must_use]
pub const fn crop_tier_yield_kg_ha(tier: u8) -> i64 {
    match tier {
        0 => 560,
        1 => 820,
        2 => 1150,
        _ => 4200,
    }
}

/// M-013: Livestock herd asset ledger (`+800 bps/100 head`, `120kg` emergency slaughter).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct LivestockLedger {
    pub herd_head: i64,
}

impl LivestockLedger {
    #[must_use]
    pub const fn draft_bonus_bps(self) -> i64 {
        let hundreds = self.herd_head / 100;
        if hundreds <= 0 {
            0
        } else if hundreds * 800 > 4000 {
            4000
        } else {
            hundreds * 800
        }
    }

    /// Slaughter `count` animals for `120_000 g` grain-equivalent food each.
    pub fn emergency_slaughter(&mut self, count: i64) -> i64 {
        let taken = count.max(0).min(self.herd_head);
        self.herd_head -= taken;
        taken * 120_000
    }
}

/// M-014: Ore vein proven reserves and shaft depth tier (`1..=4`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct OreVein {
    pub good: StrategicGood,
    pub proven_reserve_t: i64,
    pub depth_tier: u8,
}

/// M-015: Industrial carbon emission feedback on climate volatility and adult mortality.
#[must_use]
pub const fn industrial_carbon_feedback_bps(coal_oil_burn_t: i64) -> (i64, i64) {
    let extra_sigma_bps = clamp_bps(coal_oil_burn_t / 10, 0, 1200);
    let adult_mu_penalty_bps = if coal_oil_burn_t > 2000 { 400 } else { 0 };
    (extra_sigma_bps, adult_mu_penalty_bps)
}

// ---------------------------------------------------------------------------
// B. Demography, Social Strata & Migration (M-016..=M-030)
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum StratumKind {
    Peasants,
    Artisans,
    Scholars,
    Warriors,
    Elites,
}

/// M-021 & M-084: Five social strata whose political clout sums strictly to `10_000 bps`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SocialStrata {
    pub clout_bps: BTreeMap<StratumKind, i64>,
    pub satisfaction_bps: BTreeMap<StratumKind, i64>,
}

impl Default for SocialStrata {
    fn default() -> Self {
        let mut clout_bps = BTreeMap::new();
        clout_bps.insert(StratumKind::Peasants, 3500);
        clout_bps.insert(StratumKind::Artisans, 1500);
        clout_bps.insert(StratumKind::Scholars, 1200);
        clout_bps.insert(StratumKind::Warriors, 1800);
        clout_bps.insert(StratumKind::Elites, 2000);
        let mut satisfaction_bps = BTreeMap::new();
        for &k in clout_bps.keys() {
            satisfaction_bps.insert(k, 5500);
        }
        Self {
            clout_bps,
            satisfaction_bps,
        }
    }
}

impl SocialStrata {
    #[must_use]
    pub fn total_clout_bps(&self) -> i64 {
        self.clout_bps.values().sum()
    }

    /// M-085: Grant estate privilege (`+1500 bps` clout rebalanced from others).
    pub fn grant_privilege(&mut self, target: StratumKind) {
        let gain = 1500;
        let current = self.clout_bps.get(&target).copied().unwrap_or(0);
        let actual = gain.min(10_000 - current);
        if actual <= 0 {
            return;
        }
        let mut left = actual;
        let others: Vec<StratumKind> = self
            .clout_bps
            .keys()
            .copied()
            .filter(|&k| k != target)
            .collect();
        for k in others {
            if left <= 0 {
                break;
            }
            let val = self.clout_bps.get(&k).copied().unwrap_or(0);
            let cut = (left / 4).max(1).min(val);
            self.clout_bps.insert(k, val - cut);
            left -= cut;
        }
        self.clout_bps.insert(target, current + (actual - left));
        let sat = self.satisfaction_bps.get(&target).copied().unwrap_or(5000);
        self.satisfaction_bps
            .insert(target, (sat + 1500).min(10_000));
    }
}

/// M-022: Standard of Living index (`55% grain + 20% goods + 15% housing + 10% order`).
#[must_use]
pub fn sol_score_bps(grain_bps: i64, goods_bps: i64, housing_bps: i64, order_bps: i64) -> i64 {
    let raw = (i128::from(clamp_bps(grain_bps, 0, 10_000)) * 55
        + i128::from(clamp_bps(goods_bps, 0, 10_000)) * 20
        + i128::from(clamp_bps(housing_bps, 0, 10_000)) * 15
        + i128::from(clamp_bps(order_bps, 0, 10_000)) * 10)
        / 100;
    raw as i64
}

/// M-023: Maximum workers allowed to change profession per quarter.
#[must_use]
pub const fn literacy_transfer_cap(literacy_bps: i64) -> i64 {
    200 + clamp_bps(literacy_bps, 0, 10_000) / 5
}

/// M-029: Epidemic transmission along trade routes with border quarantine.
#[must_use]
pub const fn epidemic_transmission_bps(base_bps: i64, quarantined_quarters: u8) -> i64 {
    if quarantined_quarters >= 4 {
        let reduced = base_bps - 8500;
        if reduced > 0 { reduced } else { 0 }
    } else {
        base_bps
    }
}

/// M-028: Cultural affinity penalty on control cap when `< 4000 bps`.
#[must_use]
pub const fn cultural_affinity_control_mod_bps(affinity_bps: i64) -> i64 {
    if affinity_bps < 4000 { -2000 } else { 0 }
}

// ---------------------------------------------------------------------------
// C. Production, PMs & Strategic Goods (M-031..=M-048)
// ---------------------------------------------------------------------------

/// M-036: Eight-good physical inventory ledger (exact integer units).
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StrategicInventory {
    pub stock: BTreeMap<StrategicGood, i64>,
}

impl StrategicInventory {
    pub fn add(&mut self, good: StrategicGood, qty: i64) {
        let cur = self.stock.entry(good).or_insert(0);
        *cur = cur.saturating_add(qty).max(0);
    }

    #[must_use]
    pub fn get(&self, good: StrategicGood) -> i64 {
        self.stock.get(&good).copied().unwrap_or(0)
    }

    pub fn consume(&mut self, good: StrategicGood, qty: i64) -> i64 {
        let cur = self.get(good);
        let taken = qty.max(0).min(cur);
        self.stock.insert(good, cur - taken);
        taken
    }
}

/// M-032 & M-033: Production line with PM switching and HoI4-style efficiency retention.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProductionLine {
    pub active_pm_id: u16,
    pub family_id: u8,
    pub efficiency_bps: i64,
    pub level: u16,
}

impl ProductionLine {
    pub fn switch_pm(&mut self, new_pm_id: u16, new_family_id: u8) {
        if new_pm_id == self.active_pm_id {
            return;
        }
        let retained_bps = if new_family_id == self.family_id {
            7000
        } else {
            3500
        };
        self.efficiency_bps = clamp_bps(mul_bps(self.efficiency_bps, retained_bps), 2000, 10_000);
        self.active_pm_id = new_pm_id;
        self.family_id = new_family_id;
    }

    /// M-034: Economy of scale throughput bonus capped at `+4000 bps`.
    #[must_use]
    pub const fn scale_bonus_bps(self) -> i64 {
        let raw = (self.level.saturating_sub(1) as i64) * 250;
        if raw > 4000 { 4000 } else { raw }
    }
}

/// M-048: Shortage soft-landing penalty capped at `-7500 bps`.
#[must_use]
pub const fn shortage_penalty_bps(supplied_ratio_bps: i64) -> i64 {
    if supplied_ratio_bps >= BPS_SCALE {
        0
    } else {
        let deficit = BPS_SCALE - clamp_bps(supplied_ratio_bps, 0, BPS_SCALE);
        let raw = (deficit * 3) / 4;
        if raw > 7500 { -7500 } else { -raw }
    }
}

/// M-039 & M-040 & M-041 & M-042 helpers.
#[must_use]
pub const fn pottery_spoilage_rate_bps(has_pottery: bool, has_cold_chain: bool) -> i64 {
    if has_cold_chain {
        150
    } else if has_pottery {
        800
    } else {
        1200
    }
}

#[must_use]
pub const fn bronze_alloy_mod_bps(copper: i64, tin: i64) -> i64 {
    if copper >= 4 && tin >= 1 {
        0
    } else if copper > 0 {
        -4500
    } else {
        -10_000
    }
}

#[must_use]
pub const fn iron_soil_cap_bps(has_iron_tools: bool) -> i64 {
    if has_iron_tools { 10_000 } else { 4500 }
}

/// M-047: Natural infrastructure wear on maintenance deficit (`-600 bps/yr`).
#[must_use]
pub const fn infra_condition_step_bps(condition_bps: i64, maintained: bool) -> i64 {
    if maintained {
        clamp_bps(condition_bps + 400, 0, 10_000)
    } else {
        clamp_bps(condition_bps - 600, 0, 10_000)
    }
}

// ---------------------------------------------------------------------------
// D. Storage, MAPI Market & Logistics (M-049..=M-063)
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum TransportMode {
    Land,
    River,
    Rail,
}

impl TransportMode {
    /// M-053: Exact transit consumption loss (`800 / 80 / 30 bps`).
    #[must_use]
    pub const fn loss_bps(self) -> i64 {
        match self {
            Self::Land => 800,
            Self::River => 80,
            Self::Rail => 30,
        }
    }
}

/// Deliver cargo conserving every single gram: `(delivered_g, transit_loss_g)`.
#[must_use]
pub fn apply_transit_loss(cargo_g: i64, mode: TransportMode) -> (i64, i64) {
    let loss = mul_bps(cargo_g.max(0), mode.loss_bps());
    let delivered = cargo_g.max(0) - loss;
    (delivered, loss)
}

/// M-051: Honest MAPI market spread. Returns `None` (`UNKNOWN`) if isolated.
#[must_use]
pub fn mapi_market_spread_bps(market_access_bps: Option<i64>, base_spread_bps: i64) -> Option<i64> {
    let access = market_access_bps?;
    let clamped = clamp_bps(access, 0, BPS_SCALE);
    let friction = BPS_SCALE - clamped;
    Some(base_spread_bps + mul_bps(base_spread_bps.max(100), friction))
}

/// M-054: Famine embargo freezes outgoing grain sales below `1.5` quarters (`15_000 bps`).
#[must_use]
pub const fn famine_embargo_active(cover_bps: i64) -> bool {
    cover_bps < 15_000
}

/// M-063: Blockade / raid conservation split (`70%` raider, `30%` destroyed).
#[must_use]
pub fn blockade_raid_split(seized_g: i64) -> (i64, i64) {
    let safe = seized_g.max(0);
    let raider = mul_bps(safe, 7000);
    let destroyed = safe - raider;
    (raider, destroyed)
}

// ---------------------------------------------------------------------------
// E. Spatial Topology & Control (M-064..=M-078)
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum RoadTier {
    Trail,
    PackedEarth,
    StonePaved,
    ImperialHighway,
    RailCorridor,
}

impl RoadTier {
    /// M-065: Directed edge traversal cost (`4000 -> 2600 -> 1600 -> 1000 -> 350 bps`).
    #[must_use]
    pub const fn cost_bps(self) -> u32 {
        match self {
            Self::Trail => 4000,
            Self::PackedEarth => 2600,
            Self::StonePaved => 1600,
            Self::ImperialHighway => 1000,
            Self::RailCorridor => 350,
        }
    }
}

/// M-066: EU5-style control cap from Dijkstra proximity.
#[must_use]
pub fn control_cap_bps(
    proximity_bps: i64,
    is_core: bool,
    seat_bonus_bps: i64,
    autonomy_bps: i64,
) -> i64 {
    let raw = mul_bps(proximity_bps, 7500) + if is_core { 2000 } else { 0 } + seat_bonus_bps
        - autonomy_bps;
    clamp_bps(raw, 0, BPS_SCALE)
}

/// M-068: Zero-sum tax split routing uncollected share directly to `local_estate_wealth_g`.
#[must_use]
pub fn collect_tax_with_estate_leakage(gross_g: i64, control_bps: i64) -> (i64, i64) {
    let safe = gross_g.max(0);
    let state_g = mul_bps(safe, clamp_bps(control_bps, 0, BPS_SCALE));
    let estate_g = safe - state_g;
    (state_g, estate_g)
}

/// M-070: Five-tier urbanization district slots (`4 -> 12`).
#[must_use]
pub const fn urbanization_slots(tier: u8) -> usize {
    match tier {
        0 => 4,
        1 => 6,
        2 => 8,
        3 => 10,
        _ => 12,
    }
}

// ---------------------------------------------------------------------------
// F. Orders Budget, Eight Core Law Codes & Estates (M-079..=M-094)
// ---------------------------------------------------------------------------

/// M-079: Old World orders budget (`2 + leg/2500 + admin/3000`, clamped `2..=12`).
#[must_use]
pub const fn orders_budget(legitimacy_bps: i64, admin_bps: i64) -> i64 {
    let raw = 2
        + clamp_bps(legitimacy_bps, 0, BPS_SCALE) / 2500
        + clamp_bps(admin_bps, 0, BPS_SCALE) / 3000;
    if raw < 2 {
        2
    } else if raw > 12 {
        12
    } else {
        raw
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum LawSlot {
    Power,
    Land,
    Taxation,
    Storage,
    Trade,
    Military,
    Education,
    Frontier,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum LegislativeStage {
    Proposed,
    Debate,
    Review,
    Enacted,
}

/// M-090: Generational renown inheritance decaying by `1/2, 1/3, 1/4`.
#[must_use]
pub const fn dynastic_renown_inherit(prev: [i64; 3]) -> i64 {
    prev[0] / 2 + prev[1] / 3 + prev[2] / 4
}

// ---------------------------------------------------------------------------
// G–H. Knowledge, Ten Epochs, Traditions & Triumphs (M-095..=M-122)
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum AgeState {
    Dark,
    Normal,
    Golden,
    Heroic,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum TraditionTree {
    AgrarianHydraulic,
    ArtisanCraft,
    RitesClan,
    MaritimeCommerce,
    Martial,
    LawAdmin,
    Cosmopolitan,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum TriumphKind {
    AbundantRealm,
    GreatInquiry,
    HarmoniousAll,
    UnifiedDominion,
}

/// M-097: Neighbor catch-up discount capped at `60%` (`6000 bps`).
#[must_use]
pub const fn neighbor_catchup_discount_bps(known_neighbors: usize) -> i64 {
    let raw = (known_neighbors as i64) * 1500;
    if raw > 6000 { 6000 } else { raw }
}

/// M-100: Cross-era backward catch-up cost floor (`2500 bps`).
#[must_use]
pub const fn era_catchup_cost_bps(eras_behind: u8) -> i64 {
    let discounted = BPS_SCALE - (eras_behind as i64) * 2500;
    if discounted < 2500 { 2500 } else { discounted }
}

/// M-107: Communication/decree delay from `2` quarters down to `0`.
#[must_use]
pub const fn decree_delay_quarters(comm_tier: u8) -> u64 {
    match comm_tier {
        0 => 2,
        1 => 1,
        _ => 0,
    }
}

/// M-119: Millennial relic aura (`+500 bps` per 1000 years survived).
#[must_use]
pub const fn relic_aura_bps(age_years: u64) -> i64 {
    ((age_years / 1000) * 500) as i64
}

/// M-110: Pioneer bonus upon first entering a new epoch.
#[must_use]
pub const fn epoch_pioneer_bonus(_epoch: EpochId, first_in_world: bool) -> (i64, i64) {
    if first_in_world { (3000, 1500) } else { (0, 0) }
}

// ---------------------------------------------------------------------------
// I–K. Situations, Diplomacy & Conscription Military (M-123..=M-160)
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum IntelTier {
    Unknown,
    RangeOnly,
    Exact,
}

/// M-146: Honest intelligence visibility tiers (`<2500 UNKNOWN`, `>=5000 range`, `>=8000 exact`).
#[must_use]
pub const fn intel_tier(spy_network_bps: i64) -> IntelTier {
    if spy_network_bps >= 8000 {
        IntelTier::Exact
    } else if spy_network_bps >= 5000 {
        IntelTier::RangeOnly
    } else {
        IntelTier::Unknown
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum CasusBelli {
    Reconquest,
    Annexation,
    NoCasusBelli,
}

impl CasusBelli {
    /// M-140: AE multiplier (`25% / 100% / 180%`).
    #[must_use]
    pub const fn ae_multiplier_bps(self) -> i64 {
        match self {
            Self::Reconquest => 2500,
            Self::Annexation => 10_000,
            Self::NoCasusBelli => 18_000,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct BilateralRelation {
    pub trust_bps: i64,
    pub favors_owed_bps: i64,
    pub ae_bps: i64,
    pub allied: bool,
}

impl Default for BilateralRelation {
    fn default() -> Self {
        Self {
            trust_bps: 3000,
            favors_owed_bps: 0,
            ae_bps: 0,
            allied: false,
        }
    }
}

impl BilateralRelation {
    /// M-136 & M-144: Famine relief diplomacy grants `2.5x` trust & favors.
    pub fn apply_famine_relief(&mut self, base_gain_bps: i64) {
        let boosted = (base_gain_bps * 5) / 2;
        self.trust_bps = clamp_bps(self.trust_bps + boosted, 0, BPS_SCALE);
        self.favors_owed_bps = clamp_bps(self.favors_owed_bps + boosted, 0, BPS_SCALE);
    }

    #[must_use]
    pub const fn can_ally(self) -> bool {
        self.trust_bps >= 5000
    }
}

/// M-139: Coalition triggers when 3+ polities have `AE >= 5000 bps`.
#[must_use]
pub fn coalition_triggered(relations: &[BilateralRelation]) -> bool {
    relations.iter().filter(|r| r.ae_bps >= 5000).count() >= 3
}

/// M-149: Real conscription pulling exact citizens from `age_quarters[72..140]`
/// and returning them to the exact same source buckets on demobilization.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ArmyCohort {
    pub mobilized_by_slot: BTreeMap<usize, i64>,
    pub org_bps: i64,
    pub equip_ratio_bps: i64,
    pub supplied: bool,
}

impl ArmyCohort {
    pub fn total_troops(&self) -> i64 {
        self.mobilized_by_slot.values().sum()
    }

    /// Mobilize up to `requested` soldiers from `age_quarters[72..140]`. Zero duplication!
    pub fn mobilize(&mut self, age_quarters: &mut [i64; 400], requested: i64) -> i64 {
        let mut remaining = requested.max(0);
        let mut taken_total = 0i64;
        for (slot, bucket) in age_quarters.iter_mut().enumerate().take(140).skip(72) {
            if remaining <= 0 {
                break;
            }
            if *bucket <= 0 {
                continue;
            }
            let take = remaining.min(*bucket);
            *bucket -= take;
            *self.mobilized_by_slot.entry(slot).or_insert(0) += take;
            remaining -= take;
            taken_total += take;
        }
        if self.total_troops() > 0 && self.org_bps == 0 {
            self.org_bps = BPS_SCALE;
        }
        taken_total
    }

    /// Demobilize every surviving soldier back into their exact age buckets.
    pub fn demobilize_all(&mut self, age_quarters: &mut [i64; 400]) -> i64 {
        let mut returned = 0i64;
        for (&slot, &count) in &self.mobilized_by_slot {
            age_quarters[slot] += count;
            returned += count;
        }
        self.mobilized_by_slot.clear();
        self.org_bps = 0;
        returned
    }

    /// Deduct battle casualties directly from mobilized age buckets.
    /// Returns exact number of casualties removed (tracked in `total_war_casualties`).
    pub fn take_casualties(&mut self, requested: i64) -> i64 {
        let mut remaining = requested.max(0);
        let mut removed = 0i64;
        let keys: Vec<usize> = self.mobilized_by_slot.keys().copied().collect();
        for slot in keys {
            if remaining <= 0 {
                break;
            }
            if let Some(count) = self.mobilized_by_slot.get_mut(&slot) {
                let loss = remaining.min(*count);
                *count -= loss;
                remaining -= loss;
                removed += loss;
                if *count == 0 {
                    self.mobilized_by_slot.remove(&slot);
                }
            }
        }
        if self.total_troops() == 0 {
            self.org_bps = 0;
        }
        removed
    }

    /// M-152: Supply-cut attrition (`-3500 bps` org per quarter).
    pub fn tick_supply(&mut self) {
        if !self.supplied {
            self.org_bps = (self.org_bps - 3500).max(0);
        } else {
            self.org_bps = (self.org_bps + 1200).min(BPS_SCALE);
        }
    }
}

/// M-159: Clamped peace treaty warscore in `[-100, +100]`.
#[must_use]
pub const fn clamp_warscore(score: i64) -> i64 {
    clamp_bps(score, -100, 100)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tax_leakage_and_transit_loss_conserve_every_gram() {
        let (state_g, estate_g) = collect_tax_with_estate_leakage(1_000_003, 6250);
        assert_eq!(state_g + estate_g, 1_000_003);

        for mode in [
            TransportMode::Land,
            TransportMode::River,
            TransportMode::Rail,
        ] {
            let (delivered, loss) = apply_transit_loss(500_017, mode);
            assert_eq!(delivered + loss, 500_017);
        }

        let (raider, destroyed) = blockade_raid_split(99_999);
        assert_eq!(raider + destroyed, 99_999);
    }

    #[test]
    fn conscription_and_demobilization_conserve_exact_population() {
        let mut buckets = [0i64; 400];
        buckets[80] = 50;
        buckets[100] = 30;
        let pop_before: i64 = buckets.iter().sum();

        let mut cohort = ArmyCohort {
            supplied: true,
            equip_ratio_bps: 8000,
            ..Default::default()
        };
        let raised = cohort.mobilize(&mut buckets, 65);
        assert_eq!(raised, 65);
        assert_eq!(
            buckets.iter().sum::<i64>() + cohort.total_troops(),
            pop_before
        );

        cohort.supplied = false;
        cohort.tick_supply();
        assert_eq!(cohort.org_bps, 6500);

        let returned = cohort.demobilize_all(&mut buckets);
        assert_eq!(returned, 65);
        assert_eq!(buckets.iter().sum::<i64>(), pop_before);
        assert_eq!(buckets[80], 50);
        assert_eq!(buckets[100], 30);
    }

    #[test]
    fn honest_mapi_and_intel_return_unknown_when_unobserved() {
        assert_eq!(mapi_market_spread_bps(None, 500), None);
        assert!(mapi_market_spread_bps(Some(8000), 500).is_some());
        assert_eq!(intel_tier(1500), IntelTier::Unknown);
        assert_eq!(intel_tier(5000), IntelTier::RangeOnly);
        assert_eq!(intel_tier(8500), IntelTier::Exact);
    }

    #[test]
    fn social_strata_and_coalition_invariants() {
        let mut strata = SocialStrata::default();
        assert_eq!(strata.total_clout_bps(), BPS_SCALE);
        strata.grant_privilege(StratumKind::Elites);
        assert_eq!(strata.total_clout_bps(), BPS_SCALE);

        let rels = [
            BilateralRelation {
                ae_bps: 5200,
                ..Default::default()
            },
            BilateralRelation {
                ae_bps: 6000,
                ..Default::default()
            },
            BilateralRelation {
                ae_bps: 5000,
                ..Default::default()
            },
        ];
        assert!(coalition_triggered(&rels));
        assert_eq!(orders_budget(10_000, 10_000), 9);
    }
}
