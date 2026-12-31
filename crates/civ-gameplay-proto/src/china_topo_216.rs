//! V4.0 China-centered 216-node topology, river diversions, 20-bucket demography,
//! and bounded deterministic atomic operator engine (`<= 48` ops).
//!
//! Strictly deterministic (`BTreeMap`/`Vec`, integer math, zero floating-point state drift).

use crate::china_goods::ChinaGoodsLedger;
use crate::generated_china_216::{
    CHINA_216_EDGE_COUNT, CHINA_216_EDGES, CHINA_216_ID_MAX, CHINA_216_ID_MIN,
    CHINA_216_INITIAL_POLITY_COUNT, CHINA_216_NODE_COUNT, CHINA_216_NODES, CHINA_216_REGION_COUNT,
    CHINA_INITIAL_POLITIES, CHINA_REGIONS, CHINA_RIVER_DIVERSIONS, ChinaEdgeDef, ChinaEdgeKind,
    ChinaNodeDef, ChinaPolityInitDef, ChinaRegionDef, RiverDiversionState,
};
use serde::{Deserialize, Serialize};
use std::cmp::Reverse;
use std::collections::{BTreeMap, BTreeSet, BinaryHeap};

/// Hard architectural caps from the approved V4.0 master plan.
pub const MAX_CHINA_SIM_NODES: usize = 240;
pub const MAX_CHINA_POLITIES: usize = 48;
pub const AGE_BUCKET_COUNT: usize = 20;
pub const MAX_CORE_CHARS_PER_POLITY: usize = 8;

/// 20 coarse 5-year age buckets (`0..=4`, `5..=9`, ..., `95+`), reducing memory by 95% vs `[i64; 400]`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CoarseAgeBuckets {
    pub buckets: [i64; AGE_BUCKET_COUNT],
}

impl Default for CoarseAgeBuckets {
    fn default() -> Self {
        Self::new_seeded(300)
    }
}

impl CoarseAgeBuckets {
    /// Creates a realistic pre-modern stationary age pyramid summing to exactly `total_pop`.
    #[must_use]
    pub fn new_seeded(total_pop: i64) -> Self {
        const WEIGHTS: [i64; AGE_BUCKET_COUNT] = [
            14, 12, 11, 10, 9, 8, 7, 6, 5, 4, 4, 3, 2, 2, 1, 1, 1, 0, 0, 0,
        ];
        let mut buckets = [0_i64; AGE_BUCKET_COUNT];
        let target = total_pop.max(0);
        let sum_w: i64 = WEIGHTS.iter().sum();
        let mut assigned = 0_i64;
        for (i, w) in WEIGHTS.iter().enumerate() {
            let val = target.saturating_mul(*w) / sum_w;
            buckets[i] = val;
            assigned += val;
        }
        buckets[0] += target - assigned;
        Self { buckets }
    }

    #[must_use]
    pub fn total(&self) -> i64 {
        self.buckets
            .iter()
            .fold(0_i64, |acc, &x| acc.saturating_add(x))
    }

    #[must_use]
    pub fn labor_pool(&self) -> i64 {
        // Ages 15..=59 (buckets 3..=11)
        self.buckets[3..=11]
            .iter()
            .fold(0_i64, |acc, &x| acc.saturating_add(x))
    }

    /// Advances one quarter (`0.25 yr`), conserving exact integer population accounting.
    /// Returns `(births, deaths)`.
    pub fn step_quarter(&mut self, food_ratio_bps: i64, health_bonus_bps: i64) -> (i64, i64) {
        let adults_fertile: i64 = self.buckets[3..=8]
            .iter()
            .fold(0_i64, |acc, &x| acc.saturating_add(x));
        let birth_rate_bps = if food_ratio_bps >= 10_000 {
            115 + (health_bonus_bps / 50).clamp(-30, 40)
        } else if food_ratio_bps >= 7_000 {
            85
        } else {
            40
        };
        let births = (i128::from(adults_fertile) * i128::from(birth_rate_bps) / 10_000) as i64;

        let mut deaths = 0_i64;
        let famine_penalty = if food_ratio_bps < 10_000 {
            ((10_000 - food_ratio_bps) / 40).clamp(0, 180)
        } else {
            0
        };
        for (i, slot) in self.buckets.iter_mut().enumerate() {
            let base_mort_bps: i64 = match i {
                0 => 110,
                1..=2 => 25,
                3..=7 => 18,
                8..=11 => 42,
                12..=14 => 95,
                15..=17 => 180,
                _ => 320,
            };
            let mort_bps = (base_mort_bps + famine_penalty - health_bonus_bps / 20).clamp(5, 2_500);
            let d = (i128::from(*slot) * i128::from(mort_bps) / 10_000) as i64;
            *slot -= d;
            deaths = deaths.saturating_add(d);
        }

        // Shift 1/20th of each 5-year (20-quarter) cohort upward deterministically.
        for i in (1..AGE_BUCKET_COUNT).rev() {
            let aging = self.buckets[i - 1] / 20;
            self.buckets[i - 1] -= aging;
            self.buckets[i] = self.buckets[i].saturating_add(aging);
        }
        self.buckets[0] = self.buckets[0].saturating_add(births);
        (births, deaths)
    }

    /// Conscripts or kills `count` people starting from adult brackets, returning actual delta.
    pub fn apply_loss(&mut self, mut count: i64) -> i64 {
        let mut removed = 0_i64;
        for i in (3..=11).chain(0..3).chain(12..AGE_BUCKET_COUNT) {
            if count <= 0 {
                break;
            }
            let take = self.buckets[i].min(count);
            self.buckets[i] -= take;
            count -= take;
            removed += take;
        }
        removed
    }
}

/// Active edge descriptor with diversion/canal toggles resolved.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ActiveEdge {
    pub from: u64,
    pub to: u64,
    pub kind: ChinaEdgeKind,
    pub capacity: i64,
    pub base_cost: i64,
    pub river_crossing: bool,
    pub distance_km: u16,
}

/// Runtime China 216-node topology graph.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChinaTopology216 {
    pub diversion: RiverDiversionState,
    pub built_canals: BTreeSet<(u64, u64)>,
}

impl Default for ChinaTopology216 {
    fn default() -> Self {
        Self {
            diversion: RiverDiversionState::Baseline,
            built_canals: BTreeSet::new(),
        }
    }
}

impl ChinaTopology216 {
    #[must_use]
    pub const fn nodes() -> &'static [ChinaNodeDef; CHINA_216_NODE_COUNT] {
        &CHINA_216_NODES
    }

    #[must_use]
    pub const fn regions() -> &'static [ChinaRegionDef; CHINA_216_REGION_COUNT] {
        &CHINA_REGIONS
    }

    #[must_use]
    pub const fn initial_polities() -> &'static [ChinaPolityInitDef; CHINA_216_INITIAL_POLITY_COUNT]
    {
        &CHINA_INITIAL_POLITIES
    }

    #[must_use]
    pub const fn base_edge_count() -> usize {
        CHINA_216_EDGE_COUNT
    }

    #[must_use]
    pub fn node_by_id(id: u64) -> Option<&'static ChinaNodeDef> {
        if !(CHINA_216_ID_MIN..=CHINA_216_ID_MAX).contains(&id) {
            return None;
        }
        CHINA_216_NODES.get((id - CHINA_216_ID_MIN) as usize)
    }

    #[must_use]
    pub fn disabled_edges(&self) -> BTreeSet<(u64, u64)> {
        let mut set = BTreeSet::new();
        let active_enabled: BTreeSet<(u64, u64)> = CHINA_RIVER_DIVERSIONS
            .iter()
            .filter(|d| d.state == self.diversion)
            .flat_map(|d| d.enable_edges.iter().map(|&(a, b)| (a.min(b), a.max(b))))
            .collect();
        for div in CHINA_RIVER_DIVERSIONS {
            if div.state == self.diversion {
                for &(a, b) in div.disable_edges {
                    set.insert((a.min(b), a.max(b)));
                }
            } else {
                for &(a, b) in div.enable_edges {
                    let key = (a.min(b), a.max(b));
                    if !active_enabled.contains(&key) {
                        set.insert(key);
                    }
                }
            }
        }
        set
    }

    #[must_use]
    pub fn active_edges(&self) -> Vec<ActiveEdge> {
        let disabled = self.disabled_edges();
        let mut out = Vec::with_capacity(CHINA_216_EDGES.len());
        for e in &CHINA_216_EDGES {
            let key = (e.from.min(e.to), e.from.max(e.to));
            if disabled.contains(&key) && !self.built_canals.contains(&key) {
                continue;
            }
            let canal_boost = i64::from(self.built_canals.contains(&key)) * 20;
            out.push(edge_to_active(e, canal_boost));
        }
        out
    }

    #[must_use]
    pub fn adjacency(&self) -> BTreeMap<u64, Vec<ActiveEdge>> {
        let mut adj: BTreeMap<u64, Vec<ActiveEdge>> = BTreeMap::new();
        for n in &CHINA_216_NODES {
            adj.insert(n.id, Vec::new());
        }
        for e in self.active_edges() {
            adj.entry(e.from).or_default().push(e);
            adj.entry(e.to).or_default().push(ActiveEdge {
                from: e.to,
                to: e.from,
                ..e
            });
        }
        adj
    }

    /// Verifies all 216 nodes are mutually reachable from node 1001.
    #[must_use]
    pub fn is_connected(&self) -> bool {
        let adj = self.adjacency();
        let mut seen = BTreeSet::new();
        let mut stack = vec![CHINA_216_ID_MIN];
        seen.insert(CHINA_216_ID_MIN);
        while let Some(cur) = stack.pop() {
            if let Some(nbrs) = adj.get(&cur) {
                for e in nbrs {
                    if seen.insert(e.to) {
                        stack.push(e.to);
                    }
                }
            }
        }
        seen.len() == CHINA_216_NODE_COUNT
    }

    /// Deterministic Dijkstra shortest transport cost between two nodes.
    #[must_use]
    pub fn shortest_path_cost(&self, start: u64, goal: u64) -> Option<(i64, Vec<u64>)> {
        if Self::node_by_id(start).is_none() || Self::node_by_id(goal).is_none() {
            return None;
        }
        let adj = self.adjacency();
        let mut dist: BTreeMap<u64, i64> = BTreeMap::new();
        let mut prev: BTreeMap<u64, u64> = BTreeMap::new();
        let mut heap: BinaryHeap<Reverse<(i64, u64)>> = BinaryHeap::new();
        dist.insert(start, 0);
        heap.push(Reverse((0, start)));
        while let Some(Reverse((d, u))) = heap.pop() {
            if u == goal {
                let mut path = vec![goal];
                let mut cur = goal;
                while let Some(&p) = prev.get(&cur) {
                    path.push(p);
                    cur = p;
                }
                path.reverse();
                return Some((d, path));
            }
            if d > dist.get(&u).copied().unwrap_or(i64::MAX) {
                continue;
            }
            if let Some(nbrs) = adj.get(&u) {
                for e in nbrs {
                    let nd = d.saturating_add(e.base_cost);
                    if nd < dist.get(&e.to).copied().unwrap_or(i64::MAX) {
                        dist.insert(e.to, nd);
                        prev.insert(e.to, u);
                        heap.push(Reverse((nd, e.to)));
                    }
                }
            }
        }
        None
    }

    /// Computes EU5-style river/road proximity control propagation from capital (`0..=10_000 bps`).
    #[must_use]
    pub fn control_from_capital(&self, capital: u64, road_bonus_bps: i64) -> BTreeMap<u64, i64> {
        let adj = self.adjacency();
        let mut cost_map: BTreeMap<u64, i64> = BTreeMap::new();
        let mut heap: BinaryHeap<Reverse<(i64, u64)>> = BinaryHeap::new();
        cost_map.insert(capital, 0);
        heap.push(Reverse((0, capital)));
        while let Some(Reverse((d, u))) = heap.pop() {
            if d > cost_map.get(&u).copied().unwrap_or(i64::MAX) {
                continue;
            }
            if let Some(nbrs) = adj.get(&u) {
                for e in nbrs {
                    let prox_cost = match e.kind {
                        ChinaEdgeKind::River => (i64::from(e.distance_km) * 3) / 2,
                        ChinaEdgeKind::Pass => i64::from(e.distance_km) * 4,
                        ChinaEdgeKind::Corridor => i64::from(e.distance_km) * 3,
                        ChinaEdgeKind::Land => i64::from(e.distance_km) * 2,
                    };
                    let eff = (prox_cost - road_bonus_bps / 20).max(5);
                    let nd = d.saturating_add(eff);
                    if nd < cost_map.get(&e.to).copied().unwrap_or(i64::MAX) {
                        cost_map.insert(e.to, nd);
                        heap.push(Reverse((nd, e.to)));
                    }
                }
            }
        }
        let mut ctrl = BTreeMap::new();
        for n in &CHINA_216_NODES {
            let d = cost_map.get(&n.id).copied().unwrap_or(20_000);
            let bps = (10_000 - d * 2).clamp(1_000, 10_000);
            ctrl.insert(n.id, bps);
        }
        ctrl
    }

    /// Switches Yellow River diversion state and returns whether graph remained fully connected.
    pub fn set_diversion(&mut self, state: RiverDiversionState) -> bool {
        self.diversion = state;
        self.is_connected()
    }
}

fn edge_to_active(e: &ChinaEdgeDef, canal_boost: i64) -> ActiveEdge {
    let (base_cap, cost_mult) = match e.kind {
        ChinaEdgeKind::River => (40, 2),
        ChinaEdgeKind::Land => (24, 4),
        ChinaEdgeKind::Corridor => (16, 6),
        ChinaEdgeKind::Pass => (12, 8),
    };
    ActiveEdge {
        from: e.from,
        to: e.to,
        kind: e.kind,
        capacity: base_cap * i64::from(e.capacity_tier) + canal_boost,
        base_cost: (i64::from(e.distance_km) * cost_mult / 10).max(1),
        river_crossing: e.river_crossing,
        distance_km: e.distance_km,
    }
}

/// Canonical 5-slot evolutionary social class enum (arbitrated in Wave 2/4 plan).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[repr(u8)]
pub enum StratumV4 {
    /// 氏族社员 → 井田庶民 → 编户齐民 / 流民奴婢
    Commons = 0,
    /// 陶冶百工 → 官府工匠与市肆商贾（Era 5–6 以 `license_flag` 区分官营/私营）
    ArtisansMerchants = 1,
    /// 巫祝礼官 → 卿大夫士与稷下诸子 → 儒生察举官僚
    ScholarsRitualists = 2,
    /// 氏族武士 → 世卿车徒 → 军功爵与边塞将帅
    MilitaryNobility = 3,
    /// 酋邦头人 → 采邑封君 → 豪强地主与宗室王侯
    MagnatesElites = 4,
}

impl StratumV4 {
    pub const ALL: [StratumV4; 5] = [
        Self::Commons,
        Self::ArtisansMerchants,
        Self::ScholarsRitualists,
        Self::MilitaryNobility,
        Self::MagnatesElites,
    ];
}

/// 6 orthogonal Hundred Schools of Thought axes (儒/法/道/墨/兵/农).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[repr(u8)]
pub enum SchoolV4 {
    Ru = 0,
    Fa = 1,
    Dao = 2,
    Mo = 3,
    Bing = 4,
    Nong = 5,
}

impl SchoolV4 {
    pub const ALL: [SchoolV4; 6] = [
        Self::Ru,
        Self::Fa,
        Self::Dao,
        Self::Mo,
        Self::Bing,
        Self::Nong,
    ];
}

/// Bounded (`<= 48`) deterministic atomic operator enum driving all V4.0 gameplay items.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[repr(u8)]
pub enum V4AtomicOp {
    CropYieldShift = 1,
    GranaryBuild = 2,
    SoilFertility = 3,
    SalinityFlush = 4,
    KilnFire = 5,
    LivestockFertilizer = 6,
    CanalCut = 7,
    DikeReinforce = 8,
    WharfExpand = 9,
    PassFortify = 10,
    MineOpen = 11,
    SalternOpen = 12,
    WorkshopUpgrade = 13,
    MintCoin = 14,
    SaltIronMonopoly = 15,
    PriceStabilize = 16,
    TaxRateAdjust = 17,
    CorveeDraft = 18,
    LandTenureRule = 19,
    LawSlotAdvance = 20,
    StatuteEnact = 21,
    SchoolDebate = 22,
    CourtPromise = 23,
    ShangjiAudit = 24,
    CensorReMeasure = 25,
    ConfiscateMagnate = 26,
    BribeOrPardon = 27,
    RecommendOfficial = 28,
    TuienSplit = 29,
    UnitRecruit = 30,
    MilitaryDoctrine = 31,
    PontoonBridge = 32,
    BorderTuntian = 33,
    AllianceOath = 34,
    RoyalHostage = 35,
    HezongCoalition = 36,
    HeqinTribute = 37,
    PeaceTreaty = 38,
    SpyLocal = 39,
    SpyInward = 40,
    SpyDouble = 41,
    SpyDoomed = 42,
    SpySurviving = 43,
    CounterEspionage = 44,
    CultureRitual = 45,
    CalendarScript = 46,
    DelegationCharter = 47,
    RiverDiversionOp = 48,
}

/// Core 4-account conserved settlement slice used by the V4.0 China 216-node runtime.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChinaNodeState {
    pub id: u64,
    pub polity_id: u16,
    pub age: CoarseAgeBuckets,
    pub grain_g: i64,
    pub granary_cap_g: i64,
    pub soil_bps: i64,
    pub salinity_bps: i64,
    pub control_bps: i64,
    pub magnate_leak_g: i64,
    pub treasury_coin: i64,
    pub declared_grain_g: i64,
    pub declared_pop: i64,
    pub goods: ChinaGoodsLedger,
}

/// Applies an integer tax extraction obeying exact conservation: `state_tax + magnate_leak == surplus`.
#[must_use]
pub fn split_tax_conserved(surplus: i64, control_bps: i64) -> (i64, i64) {
    let clamped_surplus = surplus.max(0);
    let clamped_ctrl = control_bps.clamp(0, 10_000);
    let state_tax = (i128::from(clamped_surplus) * i128::from(clamped_ctrl) / 10_000) as i64;
    let magnate_leak = clamped_surplus - state_tax;
    (state_tax, magnate_leak)
}

/// Deterministic integer Bayesian factor-graph Shangji audit posterior (3 belief iterations).
///
/// Strictly consumes only the 5 observable physical residuals (never peeks hidden ground truth!).
/// Outputs suspicion score in `0..=10_000 bps`.
#[must_use]
pub fn shangji_factor_graph_suspicion(
    shangji_gap_bps: i64,
    xiaolv_weight_err_bps: i64,
    tianlv_dispatch_err_bps: i64,
    tally_freight_gap_bps: i64,
    salt_pop_ratio_err_bps: i64,
) -> i64 {
    let residuals = [
        (shangji_gap_bps.saturating_abs().min(10_000), 28_i64),
        (xiaolv_weight_err_bps.saturating_abs().min(10_000), 22_i64),
        (tianlv_dispatch_err_bps.saturating_abs().min(10_000), 16_i64),
        (tally_freight_gap_bps.saturating_abs().min(10_000), 18_i64),
        (salt_pop_ratio_err_bps.saturating_abs().min(10_000), 16_i64),
    ];
    let mut belief_bps = 1_500_i64; // neutral prior 15%
    for _round in 0..3 {
        let mut msg = 0_i64;
        for (res, w) in residuals {
            msg += (res * w) / 100;
        }
        belief_bps = ((belief_bps * 45 + msg * 55) / 100).clamp(0, 10_000);
    }
    belief_bps
}

/// Compact 32-byte-per-node binary snapshot encoder for zero-stutter Godot bridge uploads (`< 1.5 ms`).
#[must_use]
pub fn encode_china_nodes_binary(nodes: &[ChinaNodeState]) -> Vec<u8> {
    let mut buf = Vec::with_capacity(16 + nodes.len() * 32);
    buf.extend_from_slice(b"HTMV4BIN");
    buf.extend_from_slice(&(nodes.len() as u32).to_le_bytes());
    buf.extend_from_slice(&1_u32.to_le_bytes()); // format version
    for n in nodes {
        buf.extend_from_slice(&(n.id as u32).to_le_bytes());
        buf.extend_from_slice(&n.polity_id.to_le_bytes());
        buf.extend_from_slice(&(n.control_bps.clamp(0, 10_000) as u16).to_le_bytes());
        buf.extend_from_slice(&n.age.total().to_le_bytes());
        buf.extend_from_slice(&n.grain_g.to_le_bytes());
        buf.extend_from_slice(&n.treasury_coin.to_le_bytes());
    }
    buf
}

/// Computes deterministic dirty-node binary delta packet comparing current nodes vs previous digest slice.
#[must_use]
pub fn encode_china_dirty_delta(nodes: &[ChinaNodeState], prev: &[ChinaNodeState]) -> Vec<u8> {
    let mut changed = Vec::new();
    for (idx, cur) in nodes.iter().enumerate() {
        if prev.get(idx) != Some(cur) {
            changed.push(cur.clone());
        }
    }
    encode_china_nodes_binary(&changed)
}
