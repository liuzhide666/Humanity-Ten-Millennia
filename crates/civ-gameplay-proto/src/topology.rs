//! B1: Directed non-negative governance topology, deterministic Dijkstra,
//! cache invalidation, proximity, and `i128` fixed-point control convergence.
//!
//! Edges represent *prototype governance cost* only, never real transport or
//! bilateral grain transfer in frozen `MODEL V2.5.1`.

use serde::{Deserialize, Serialize};
use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap};

pub const BPS_SCALE: i64 = 10_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub struct SettlementId(pub u64);

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum Season {
    Spring = 0,
    Summer = 1,
    Autumn = 2,
    Winter = 3,
}

impl Season {
    #[must_use]
    pub const fn from_quarter(quarter: u64) -> Self {
        match quarter % 4 {
            0 => Self::Spring,
            1 => Self::Summer,
            2 => Self::Autumn,
            _ => Self::Winter,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum EdgeKind {
    RiverDownstream,
    RiverUpstream,
    OverlandTrack,
    MountainPass,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct TopologyEdge {
    pub from: SettlementId,
    pub to: SettlementId,
    pub kind: EdgeKind,
    /// Non-negative governance traversal cost in bps (0..=100_000).
    pub base_cost_bps: u32,
    /// Optional seasonal additive penalty in bps (non-negative).
    pub winter_penalty_bps: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum TopologyError {
    DuplicateNode(SettlementId),
    UnknownNode(SettlementId),
    SelfLoop(SettlementId),
    DuplicateDirectedEdge(SettlementId, SettlementId),
    CostOutOfBounds {
        from: SettlementId,
        to: SettlementId,
        cost: u32,
    },
    InvalidAlphaBps(i64),
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CachedDistances {
    pub topology_version: u64,
    pub season: Season,
    pub capital: SettlementId,
    /// Shortest governance cost from capital; `None` if unreachable.
    pub distances: BTreeMap<SettlementId, Option<u64>>,
}

mod pair_cache_serde {
    use super::{CachedDistances, Season, SettlementId};
    use serde::{Deserialize, Deserializer, Serialize, Serializer};
    use std::collections::BTreeMap;

    pub fn serialize<S: Serializer>(
        map: &BTreeMap<(SettlementId, Season), CachedDistances>,
        ser: S,
    ) -> Result<S::Ok, S::Error> {
        let entries: Vec<((SettlementId, Season), &CachedDistances)> =
            map.iter().map(|(&k, v)| (k, v)).collect();
        entries.serialize(ser)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(
        de: D,
    ) -> Result<BTreeMap<(SettlementId, Season), CachedDistances>, D::Error> {
        let entries = Vec::<((SettlementId, Season), CachedDistances)>::deserialize(de)?;
        Ok(entries.into_iter().collect())
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct GovernanceTopology {
    version: u64,
    nodes: BTreeMap<SettlementId, ()>,
    adjacency: BTreeMap<SettlementId, Vec<TopologyEdge>>,
    #[serde(with = "pair_cache_serde")]
    cache: BTreeMap<(SettlementId, Season), CachedDistances>,
    recompute_count: u64,
}

impl Default for GovernanceTopology {
    fn default() -> Self {
        Self::new()
    }
}

impl GovernanceTopology {
    pub const MAX_EDGE_COST_BPS: u32 = 100_000;

    #[must_use]
    pub fn new() -> Self {
        Self {
            version: 1,
            nodes: BTreeMap::new(),
            adjacency: BTreeMap::new(),
            cache: BTreeMap::new(),
            recompute_count: 0,
        }
    }

    #[must_use]
    pub const fn version(&self) -> u64 {
        self.version
    }

    #[must_use]
    pub const fn recompute_count(&self) -> u64 {
        self.recompute_count
    }

    #[must_use]
    pub fn all_edges(&self) -> Vec<&TopologyEdge> {
        self.adjacency.values().flat_map(|v| v.iter()).collect()
    }

    #[must_use]
    pub fn is_neighbor(&self, from: SettlementId, to: SettlementId) -> bool {
        self.adjacency
            .get(&from)
            .is_some_and(|links| links.iter().any(|e| e.to == to))
    }

    #[must_use]
    pub fn contains_node(&self, id: SettlementId) -> bool {
        self.nodes.contains_key(&id)
    }

    #[must_use]
    pub fn node_count(&self) -> usize {
        self.nodes.len()
    }

    pub fn add_node(&mut self, id: SettlementId) -> Result<(), TopologyError> {
        if self.nodes.contains_key(&id) {
            return Err(TopologyError::DuplicateNode(id));
        }
        self.nodes.insert(id, ());
        self.adjacency.insert(id, Vec::new());
        self.invalidate_cache();
        Ok(())
    }

    pub fn add_edge(&mut self, edge: TopologyEdge) -> Result<(), TopologyError> {
        if edge.from == edge.to {
            return Err(TopologyError::SelfLoop(edge.from));
        }
        if !self.nodes.contains_key(&edge.from) {
            return Err(TopologyError::UnknownNode(edge.from));
        }
        if !self.nodes.contains_key(&edge.to) {
            return Err(TopologyError::UnknownNode(edge.to));
        }
        if edge.base_cost_bps > Self::MAX_EDGE_COST_BPS
            || edge.winter_penalty_bps > Self::MAX_EDGE_COST_BPS
        {
            return Err(TopologyError::CostOutOfBounds {
                from: edge.from,
                to: edge.to,
                cost: edge.base_cost_bps.max(edge.winter_penalty_bps),
            });
        }
        let list = self.adjacency.entry(edge.from).or_default();
        if list.iter().any(|e| e.to == edge.to) {
            return Err(TopologyError::DuplicateDirectedEdge(edge.from, edge.to));
        }
        list.push(edge);
        // Keep deterministic outgoing edge order by destination SettlementId.
        list.sort_by_key(|e| e.to);
        self.invalidate_cache();
        Ok(())
    }

    pub fn update_edge_cost(
        &mut self,
        from: SettlementId,
        to: SettlementId,
        new_base_cost_bps: u32,
    ) -> Result<bool, TopologyError> {
        if new_base_cost_bps > Self::MAX_EDGE_COST_BPS {
            return Err(TopologyError::CostOutOfBounds {
                from,
                to,
                cost: new_base_cost_bps,
            });
        }
        let Some(list) = self.adjacency.get_mut(&from) else {
            return Err(TopologyError::UnknownNode(from));
        };
        let Some(edge) = list.iter_mut().find(|e| e.to == to) else {
            return Err(TopologyError::UnknownNode(to));
        };
        if edge.base_cost_bps == new_base_cost_bps {
            return Ok(false);
        }
        edge.base_cost_bps = new_base_cost_bps;
        self.invalidate_cache();
        Ok(true)
    }

    fn invalidate_cache(&mut self) {
        self.version = self.version.saturating_add(1);
        self.cache.clear();
    }

    /// Deterministic Dijkstra with stable `(distance, node_id)` tie-breaking.
    /// Cached per `(capital, season, topology_version)`.
    pub fn distances_from(
        &mut self,
        capital: SettlementId,
        season: Season,
    ) -> Result<&BTreeMap<SettlementId, Option<u64>>, TopologyError> {
        if !self.nodes.contains_key(&capital) {
            return Err(TopologyError::UnknownNode(capital));
        }
        let key = (capital, season);
        let hit = self
            .cache
            .get(&key)
            .is_some_and(|c| c.topology_version == self.version);
        if !hit {
            let mut dist: BTreeMap<SettlementId, Option<u64>> =
                self.nodes.keys().map(|&id| (id, None)).collect();
            let mut heap: BinaryHeap<Reverse<(u64, SettlementId)>> = BinaryHeap::new();
            dist.insert(capital, Some(0));
            heap.push(Reverse((0, capital)));

            while let Some(Reverse((d, u))) = heap.pop() {
                if dist.get(&u).copied().flatten().is_some_and(|best| d > best) {
                    continue;
                }
                if let Some(edges) = self.adjacency.get(&u) {
                    for e in edges {
                        let seasonal = if season == Season::Winter {
                            u64::from(e.winter_penalty_bps)
                        } else {
                            0
                        };
                        let w = u64::from(e.base_cost_bps).saturating_add(seasonal);
                        let nd = d.saturating_add(w);
                        let better = match dist.get(&e.to).copied().flatten() {
                            None => true,
                            Some(old) => nd < old,
                        };
                        if better {
                            dist.insert(e.to, Some(nd));
                            heap.push(Reverse((nd, e.to)));
                        }
                    }
                }
            }
            self.recompute_count = self.recompute_count.saturating_add(1);
            self.cache.insert(
                key,
                CachedDistances {
                    topology_version: self.version,
                    season,
                    capital,
                    distances: dist,
                },
            );
        }
        Ok(&self.cache[&key].distances)
    }

    /// Standard 6-settlement Neolithic River Valley topology aligned with `map_static.json`
    /// (`101` 河湾, `102` 黄土台地, `103` 沼泽边缘, `104` 山麓, `105` 冲积扇, `106` 高地草原).
    #[must_use]
    pub fn standard_valley_6() -> Self {
        let mut topo = Self::new();
        for id in 101..=106 {
            topo.add_node(SettlementId(id)).expect("unique 6 nodes");
        }
        let edges = [
            // River mainstem & alluvial links (lower cost)
            (101, 105, EdgeKind::RiverDownstream, 1200, 300),
            (105, 101, EdgeKind::RiverUpstream, 1600, 400),
            (101, 103, EdgeKind::RiverDownstream, 1800, 500),
            (103, 101, EdgeKind::RiverUpstream, 2200, 600),
            // Overland & terrace links
            (101, 102, EdgeKind::OverlandTrack, 2400, 700),
            (102, 101, EdgeKind::OverlandTrack, 2400, 700),
            (101, 104, EdgeKind::OverlandTrack, 2900, 800),
            (104, 101, EdgeKind::OverlandTrack, 2900, 800),
            (102, 105, EdgeKind::OverlandTrack, 2600, 700),
            (105, 102, EdgeKind::OverlandTrack, 2600, 700),
            (103, 104, EdgeKind::OverlandTrack, 2300, 600),
            (104, 103, EdgeKind::OverlandTrack, 2300, 600),
            // Highland steppe passes (higher winter penalty)
            (102, 106, EdgeKind::MountainPass, 3200, 1200),
            (106, 102, EdgeKind::MountainPass, 3200, 1200),
            (104, 106, EdgeKind::MountainPass, 2800, 1100),
            (106, 104, EdgeKind::MountainPass, 2800, 1100),
        ];
        for (from, to, kind, base_cost_bps, winter_penalty_bps) in edges {
            topo.add_edge(TopologyEdge {
                from: SettlementId(from),
                to: SettlementId(to),
                kind,
                base_cost_bps,
                winter_penalty_bps,
            })
            .expect("valid valley edge");
        }
        topo
    }
}

/// Prototype proximity: `P_i = max(0, 10000 - D_i)`; unreachable -> `0`, capital (`D=0`) -> `10000`.
#[must_use]
pub fn proximity_bps(distance: Option<u64>) -> i64 {
    match distance {
        None => 0,
        Some(d) => (BPS_SCALE as u64).saturating_sub(d) as i64,
    }
}

/// Target control: `C* = clamp(P_i + approved_modifier_bps, 0, 10000)`.
#[must_use]
pub fn target_control_bps(proximity: i64, approved_modifier_bps: i64) -> i64 {
    proximity
        .saturating_add(approved_modifier_bps)
        .clamp(0, BPS_SCALE)
}

/// Exact `i128` convergence step (ADR-PROTO-001):
/// `diff = C* - C`;
/// if `diff == 0` -> `C`;
/// else `step = sign(diff) * min(|diff|, max(1, floor(|diff| * alpha_bps / 10000)))`.
///
/// Guarantees no negative floor bias and zero tail-end deadlock.
pub fn step_control_bps(current: i64, target: i64, alpha_bps: i64) -> Result<i64, TopologyError> {
    if !(1..=BPS_SCALE).contains(&alpha_bps) {
        return Err(TopologyError::InvalidAlphaBps(alpha_bps));
    }
    let c = i128::from(current.clamp(0, BPS_SCALE));
    let t = i128::from(target.clamp(0, BPS_SCALE));
    let diff = t - c;
    if diff == 0 {
        return Ok(c as i64);
    }
    let abs_diff = diff.abs();
    let raw_mag = (abs_diff * i128::from(alpha_bps)) / i128::from(BPS_SCALE);
    let step_mag = abs_diff.min(raw_mag.max(1));
    let next = if diff > 0 { c + step_mag } else { c - step_mag };
    Ok(next.clamp(0, i128::from(BPS_SCALE)) as i64)
}

/// Equivalent continuous `[0.0, 1.0]` export for read-only inspection against f64 specs.
#[must_use]
pub fn bps_to_f64(bps: i64) -> f64 {
    (bps as f64) / (BPS_SCALE as f64)
}
