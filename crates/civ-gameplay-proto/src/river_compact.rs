//! Dual-tally wooden contract (`双联木契`) state machine and deterministic
//! integer Successive Shortest Augmenting Path (SSP) + Johnson-potential
//! minimum-cost flow solver for river/ferry/corridor capacity competition.
//!
//! Zero external crates, zero `HashMap`/`HashSet`, zero `#[allow]`.

use crate::topology::{EdgeKind, GovernanceTopology, SettlementId};
use crate::v2_mechanics::mul_bps;
use civ_protocol::v2::StrategicGood;
use serde::{Deserialize, Serialize};
use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap};

/// Lifecycle state of a dual-tally wooden contract (`双联木契`).
#[derive(
    Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize,
)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum TallyState {
    #[default]
    Draft,
    Sent,
    Countersigned,
    AwaitingLoad,
    InTransit,
    Partial,
    Completed,
    Defaulted,
}

impl TallyState {
    #[must_use]
    pub const fn can_transition_to(self, next: Self) -> bool {
        matches!(
            (self, next),
            (Self::Draft, Self::Sent | Self::Defaulted)
                | (Self::Sent, Self::Countersigned | Self::Defaulted)
                | (Self::Countersigned, Self::AwaitingLoad | Self::Defaulted)
                | (Self::AwaitingLoad, Self::InTransit | Self::Defaulted)
                | (
                    Self::InTransit,
                    Self::Partial | Self::Completed | Self::Defaulted
                )
                | (Self::Partial, Self::Completed | Self::Defaulted)
        )
    }

    #[must_use]
    pub const fn is_terminal(self) -> bool {
        matches!(self, Self::Completed | Self::Defaulted)
    }

    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::Draft => "草拟",
            Self::Sent => "发出",
            Self::Countersigned => "回签",
            Self::AwaitingLoad => "待装",
            Self::InTransit => "在途",
            Self::Partial => "部分交割",
            Self::Completed => "完成",
            Self::Defaulted => "违约",
        }
    }
}

/// Deterministic 64-bit mixing hash for left/right tally seals.
#[must_use]
pub const fn compute_tally_hash(
    id: u64,
    from_polity: u64,
    to_polity: u64,
    good_discriminant: u64,
    contracted_qty: i64,
    issued_q: u64,
) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325_u64;
    let vals = [
        id,
        from_polity,
        to_polity,
        good_discriminant,
        contracted_qty as u64,
        issued_q,
    ];
    let mut i = 0;
    while i < vals.len() {
        h ^= vals[i];
        h = h.wrapping_mul(0x0000_0100_0000_01b3_u64);
        h ^= h >> 29;
        i += 1;
    }
    h
}

#[must_use]
pub const fn good_priority_tier(good: StrategicGood) -> u8 {
    match good {
        StrategicGood::Grain => 1,
        StrategicGood::Copper
        | StrategicGood::Tin
        | StrategicGood::Iron
        | StrategicGood::StoneClay => 2,
        StrategicGood::Timber | StrategicGood::Coal | StrategicGood::Oil => 3,
    }
}

#[must_use]
pub const fn good_id_u64(good: StrategicGood) -> u64 {
    match good {
        StrategicGood::Grain => 0,
        StrategicGood::Timber => 1,
        StrategicGood::StoneClay => 2,
        StrategicGood::Copper => 3,
        StrategicGood::Tin => 4,
        StrategicGood::Iron => 5,
        StrategicGood::Coal => 6,
        StrategicGood::Oil => 7,
    }
}

/// Bilateral dual-tally wooden contract (`双联木契`).
/// Left tally stays with the issuing office; right tally travels with the boat/buyer.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct DualTallyContract {
    pub id: u64,
    pub left_tally_hash: u64,
    pub right_tally_hash: u64,
    pub from_polity: u64,
    pub to_polity: u64,
    pub from_site: u64,
    pub to_site: u64,
    pub good: StrategicGood,
    pub contracted_qty: i64,
    pub delivered_qty: i64,
    pub lost_qty: i64,
    pub unit_price: i64,
    pub state: TallyState,
    pub issued_q: u64,
    pub due_q: u64,
    pub priority_tier: u8,
}

/// Construction parameters for [`DualTallyContract::new`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ContractTerms {
    pub id: u64,
    pub from_polity: u64,
    pub to_polity: u64,
    pub from_site: u64,
    pub to_site: u64,
    pub good: StrategicGood,
    pub contracted_qty: i64,
    pub unit_price: i64,
    pub issued_q: u64,
    pub due_q: u64,
    pub priority_tier: u8,
}

/// Deterministic 64-bit mixing hash binding all immutable terms of a dual-tally contract.
#[must_use]
pub const fn compute_tally_seal(terms: ContractTerms) -> u64 {
    let mut h = 0xcbf2_9ce4_8422_2325_u64;
    let vals = [
        terms.id,
        terms.from_polity,
        terms.to_polity,
        terms.from_site,
        terms.to_site,
        good_id_u64(terms.good),
        terms.contracted_qty as u64,
        terms.unit_price as u64,
        terms.issued_q,
        terms.due_q,
        terms.priority_tier as u64,
    ];
    let mut i = 0;
    while i < vals.len() {
        h ^= vals[i];
        h = h.wrapping_mul(0x0000_0100_0000_01b3_u64);
        h ^= h >> 29;
        i += 1;
    }
    h
}

impl DualTallyContract {
    #[must_use]
    pub fn new(terms: ContractTerms) -> Self {
        let clamped_qty = terms.contracted_qty.max(0);
        let clamped_price = terms.unit_price.max(0);
        let clamped_tier = terms.priority_tier.clamp(1, 3);
        let normalized = ContractTerms {
            contracted_qty: clamped_qty,
            unit_price: clamped_price,
            priority_tier: clamped_tier,
            ..terms
        };
        let seal = compute_tally_seal(normalized);
        Self {
            id: normalized.id,
            left_tally_hash: seal,
            right_tally_hash: seal,
            from_polity: normalized.from_polity,
            to_polity: normalized.to_polity,
            from_site: normalized.from_site,
            to_site: normalized.to_site,
            good: normalized.good,
            contracted_qty: normalized.contracted_qty,
            delivered_qty: 0,
            lost_qty: 0,
            unit_price: normalized.unit_price,
            state: TallyState::Draft,
            issued_q: normalized.issued_q,
            due_q: normalized.due_q,
            priority_tier: normalized.priority_tier,
        }
    }

    pub fn transition_to(&mut self, next: TallyState) -> Result<(), String> {
        if !self.state.can_transition_to(next) {
            return Err(format!(
                "invalid tally transition {} -> {}",
                self.state.label_zh(),
                next.label_zh()
            ));
        }
        self.state = next;
        Ok(())
    }

    #[must_use]
    pub const fn tallies_match(&self) -> bool {
        self.left_tally_hash == self.right_tally_hash
    }

    #[must_use]
    pub const fn expected_tally_hash(&self) -> u64 {
        compute_tally_seal(ContractTerms {
            id: self.id,
            from_polity: self.from_polity,
            to_polity: self.to_polity,
            from_site: self.from_site,
            to_site: self.to_site,
            good: self.good,
            contracted_qty: self.contracted_qty,
            unit_price: self.unit_price,
            issued_q: self.issued_q,
            due_q: self.due_q,
            priority_tier: self.priority_tier,
        })
    }

    #[must_use]
    pub const fn is_verified_delivery(&self) -> bool {
        self.tallies_match()
            && self.left_tally_hash == self.expected_tally_hash()
            && self.from_polity != self.to_polity
            && self.contracted_qty > 0
            && self.delivered_qty > 0
            && self.lost_qty >= 0
            && self.delivered_qty <= self.contracted_qty
            && match self.delivered_qty.checked_add(self.lost_qty) {
                Some(total) => total <= self.contracted_qty,
                None => false,
            }
            && matches!(self.state, TallyState::Partial | TallyState::Completed)
    }
}

/// Early insolvency check: can the buyer pay for at least one delivered unit
/// after tariff/subvention adjustment? Used to exclude insolvent buyers BEFORE
/// reserving opening warehouse stock or ferry capacity.
#[must_use]
pub fn buyer_can_afford_one_unit(cash: i64, unit_price: i64, tariff_bps: i64) -> bool {
    buyer_affordable_qty(cash, unit_price, tariff_bps) >= 1
}

/// Return the maximum quantity the buyer can pay for given `cash`, `unit_price`,
/// and `tariff_bps` (withheld from gross invoice, subvention added).
#[must_use]
pub fn buyer_affordable_qty(cash: i64, unit_price: i64, tariff_bps: i64) -> i64 {
    if unit_price <= 0 {
        return i64::MAX;
    }
    if cash < 0 {
        return 0;
    }
    let duty = mul_bps(unit_price, tariff_bps.clamp(-2500, 5000));
    match unit_price.checked_sub(duty) {
        Some(net_unit) if net_unit <= 0 => i64::MAX,
        Some(net_unit) => cash / net_unit,
        None => 0,
    }
}

/// Return seasonal ferry/wharf slot capacity for a topology edge.
#[must_use]
pub const fn edge_capacity(kind: EdgeKind, is_winter: bool) -> i64 {
    match (kind, is_winter) {
        (EdgeKind::RiverDownstream, false) => 200,
        (EdgeKind::RiverDownstream, true) => 120,
        (EdgeKind::RiverUpstream, false) => 160,
        (EdgeKind::RiverUpstream, true) => 90,
        (EdgeKind::OverlandTrack, false) => 100,
        (EdgeKind::OverlandTrack, true) => 80,
        (EdgeKind::MountainPass, false) => 60,
        (EdgeKind::MountainPass, true) => 40,
    }
}

/// Return seasonal traversal cost in integer bps for a topology edge.
#[must_use]
pub const fn edge_cost_bps(base_cost_bps: u32, winter_penalty_bps: u32, is_winter: bool) -> i64 {
    (base_cost_bps as i64)
        + if is_winter {
            winter_penalty_bps as i64
        } else {
            0
        }
}

/// One directed edge in the integer min-cost flow network.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FlowEdge {
    pub from: usize,
    pub to: usize,
    pub cap: i64,
    pub cost: i64,
}

#[derive(Clone, Debug)]
struct RevEdge {
    to: usize,
    rev: usize,
    cap: i64,
    cost: i64,
    orig_edge: Option<usize>,
}

/// Output of `mcf_ssp_johnson`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct McfResult {
    pub total_flow: i64,
    pub total_cost: i64,
    pub edge_flows: Vec<i64>,
}

/// Deterministic integer Successive Shortest Augmenting Path (SSP) solver
/// using Johnson node potentials (`i128` to prevent `INF` collision and overflow)
/// and a min-heap Dijkstra pass with strict `(reduced_cost, node_idx, edge_idx)`
/// tie-breaking. Returns `Err` if a reachable negative-cost cycle exists.
pub fn mcf_ssp_johnson_checked(
    node_count: usize,
    edges: &[FlowEdge],
    source: usize,
    sink: usize,
    max_flow: i64,
) -> Result<McfResult, String> {
    if node_count == 0
        || source >= node_count
        || sink >= node_count
        || source == sink
        || max_flow <= 0
    {
        return Ok(McfResult {
            total_flow: 0,
            total_cost: 0,
            edge_flows: vec![0; edges.len()],
        });
    }

    let mut adj: Vec<Vec<RevEdge>> = vec![Vec::new(); node_count];
    let mut has_neg_cost = false;
    let mut edge_locs: Vec<(usize, usize)> = Vec::with_capacity(edges.len());

    for (idx, e) in edges.iter().enumerate() {
        if e.from >= node_count || e.to >= node_count || e.cap <= 0 {
            edge_locs.push((0, usize::MAX));
            continue;
        }
        if e.cost < 0 {
            has_neg_cost = true;
        }
        let fwd_idx = adj[e.from].len();
        let rev_idx = adj[e.to].len();
        adj[e.from].push(RevEdge {
            to: e.to,
            rev: rev_idx,
            cap: e.cap,
            cost: e.cost,
            orig_edge: Some(idx),
        });
        adj[e.to].push(RevEdge {
            to: e.from,
            rev: fwd_idx,
            cap: 0,
            cost: e.cost.checked_neg().ok_or("edge cost i64::MIN overflow")?,
            orig_edge: None,
        });
        edge_locs.push((e.from, fwd_idx));
    }

    // Johnson potentials in i128: any i64 edge cost is strictly below INF.
    const INF: i128 = 1_i128 << 100;
    let mut pi = vec![0_i128; node_count];
    if has_neg_cost {
        pi.fill(INF);
        pi[source] = 0;
        for _ in 0..node_count.saturating_sub(1) {
            let mut updated = false;
            for u in 0..node_count {
                if pi[u] >= INF {
                    continue;
                }
                for e in &adj[u] {
                    if e.cap > 0 {
                        let cand = pi[u].saturating_add(i128::from(e.cost));
                        if cand < pi[e.to] {
                            pi[e.to] = cand;
                            updated = true;
                        }
                    }
                }
            }
            if !updated {
                break;
            }
        }
        // Explicit negative-cost cycle detection pass over reachable residual edges.
        for u in 0..node_count {
            if pi[u] >= INF {
                continue;
            }
            for e in &adj[u] {
                if e.cap > 0 && pi[u].saturating_add(i128::from(e.cost)) < pi[e.to] {
                    return Err("negative-cost cycle detected in flow network".to_string());
                }
            }
        }
        for p in &mut pi {
            if *p >= INF {
                *p = 0;
            }
        }
    }

    let mut total_flow = 0i64;
    let mut total_cost = 0_i128;
    let mut dist = vec![INF; node_count];
    let mut prev_node = vec![usize::MAX; node_count];
    let mut prev_edge = vec![usize::MAX; node_count];
    let mut settled = vec![false; node_count];

    while total_flow < max_flow {
        dist.fill(INF);
        prev_node.fill(usize::MAX);
        prev_edge.fill(usize::MAX);
        settled.fill(false);
        dist[source] = 0;

        let mut heap: BinaryHeap<Reverse<(i128, usize, usize)>> = BinaryHeap::new();
        heap.push(Reverse((0, source, 0)));

        while let Some(Reverse((d, u, _tie))) = heap.pop() {
            if settled[u] || d != dist[u] {
                continue;
            }
            settled[u] = true;
            for (ei, e) in adj[u].iter().enumerate() {
                if e.cap <= 0 || settled[e.to] {
                    continue;
                }
                let rc = i128::from(e.cost)
                    .saturating_add(pi[u])
                    .saturating_sub(pi[e.to]);
                let nd = d.saturating_add(rc.max(0));
                if nd < dist[e.to] {
                    dist[e.to] = nd;
                    prev_node[e.to] = u;
                    prev_edge[e.to] = ei;
                    heap.push(Reverse((nd, e.to, ei)));
                }
            }
        }

        if dist[sink] >= INF {
            break;
        }

        for v in 0..node_count {
            if dist[v] < INF {
                pi[v] = pi[v].saturating_add(dist[v]);
            }
        }

        let mut push = max_flow - total_flow;
        let mut cur = sink;
        while cur != source {
            let u = prev_node[cur];
            let ei = prev_edge[cur];
            push = push.min(adj[u][ei].cap);
            cur = u;
        }

        cur = sink;
        while cur != source {
            let u = prev_node[cur];
            let ei = prev_edge[cur];
            let rev = adj[u][ei].rev;
            adj[u][ei].cap -= push;
            adj[cur][rev].cap += push;
            cur = u;
        }

        total_flow += push;
        let step_cost = i128::from(push).saturating_mul(pi[sink].saturating_sub(pi[source]));
        total_cost = total_cost.saturating_add(step_cost);
    }

    let mut edge_flows = vec![0i64; edges.len()];
    for (idx, &(u, ei)) in edge_locs.iter().enumerate() {
        if ei == usize::MAX {
            continue;
        }
        let e = &adj[u][ei];
        if e.orig_edge == Some(idx) {
            edge_flows[idx] = edges[idx].cap - e.cap;
        }
    }

    Ok(McfResult {
        total_flow,
        total_cost: total_cost.clamp(i128::from(i64::MIN), i128::from(i64::MAX)) as i64,
        edge_flows,
    })
}

/// Deterministic integer Successive Shortest Augmenting Path (SSP) solver
/// using Johnson node potentials and a min-heap Dijkstra pass with strict
/// `(reduced_cost, node_idx, edge_idx)` tie-breaking.
/// Returns zero flow if the network contains a reachable negative-cost cycle.
#[must_use]
pub fn mcf_ssp_johnson(
    node_count: usize,
    edges: &[FlowEdge],
    source: usize,
    sink: usize,
    max_flow: i64,
) -> McfResult {
    mcf_ssp_johnson_checked(node_count, edges, source, sink, max_flow).unwrap_or(McfResult {
        total_flow: 0,
        total_cost: 0,
        edge_flows: vec![0; edges.len()],
    })
}

/// Demand request passed to the 3-tier capacity-constrained allocator.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RouteRequest {
    pub id: u64,
    pub from_polity: u64,
    pub to_polity: u64,
    pub from_site: u64,
    pub to_site: u64,
    pub good: StrategicGood,
    pub requested_qty: i64,
    pub priority_tier: u8,
}

/// Allocation outcome for a single route request.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AllocationResult {
    pub allocated: BTreeMap<u64, i64>,
    pub residual_edge_caps: BTreeMap<(u64, u64), i64>,
    pub mcf_cost: i64,
}

/// Compute initial residual edge capacities directly from `GovernanceTopology`.
#[must_use]
pub fn topology_edge_caps(
    topology: &GovernanceTopology,
    is_winter: bool,
) -> BTreeMap<(u64, u64), i64> {
    let mut caps = BTreeMap::new();
    for e in topology.all_edges() {
        caps.insert((e.from.0, e.to.0), edge_capacity(e.kind, is_winter));
    }
    caps
}

/// Allocate a single priority tier (Tier 1 or Tier 2) across the topology graph
/// using `mcf_ssp_johnson_checked`. Solves strictly per `(good, from_polity)` so
/// distinct sellers of the same good can NEVER pool or steal each other's stock,
/// while consuming shared directed topology edge capacities deterministically.
fn allocate_tier_mcf(
    topology: &GovernanceTopology,
    is_winter: bool,
    requests: &[&RouteRequest],
    stock: &mut BTreeMap<(u64, StrategicGood), i64>,
    edge_caps: &mut BTreeMap<(u64, u64), i64>,
    allocated: &mut BTreeMap<u64, i64>,
) -> i64 {
    if requests.is_empty() {
        return 0;
    }

    // Group strictly by (good, from_polity) in deterministic order so distinct
    // sellers of the same commodity can never contaminate each other's stock.
    let mut by_seller_good: BTreeMap<(StrategicGood, u64), Vec<&RouteRequest>> = BTreeMap::new();
    for &req in requests {
        if req.requested_qty > 0 {
            by_seller_good
                .entry((req.good, req.from_polity))
                .or_default()
                .push(req);
        }
    }

    // Pre-index topology settlement IDs deterministically.
    let mut site_ids: Vec<u64> = topology
        .all_edges()
        .into_iter()
        .flat_map(|e| [e.from.0, e.to.0])
        .collect();
    for &req in requests {
        site_ids.push(req.from_site);
        site_ids.push(req.to_site);
    }
    site_ids.sort_unstable();
    site_ids.dedup();
    let site_idx: BTreeMap<u64, usize> =
        site_ids.iter().enumerate().map(|(i, &s)| (s, i)).collect();
    let n_sites = site_ids.len();
    let topo_edges: Vec<(u64, u64, usize, usize, i64)> = topology
        .all_edges()
        .into_iter()
        .filter_map(|e| {
            let u = *site_idx.get(&e.from.0)?;
            let v = *site_idx.get(&e.to.0)?;
            let cost = edge_cost_bps(e.base_cost_bps, e.winter_penalty_bps, is_winter);
            Some((e.from.0, e.to.0, u, v, cost))
        })
        .collect();

    let mut total_cost = 0i64;
    for ((good, seller_polity), mut reqs) in by_seller_good {
        let avail = stock
            .get(&(seller_polity, good))
            .copied()
            .unwrap_or(0)
            .max(0);
        if avail <= 0 {
            continue;
        }
        reqs.sort_by_key(|r| r.id);

        // Single seller supply node -> unique from_sites of this seller
        // -> topology graph (bounded by residual edge caps)
        // -> per-request demand node -> super-sink.
        let mut from_sites: Vec<u64> = reqs.iter().map(|r| r.from_site).collect();
        from_sites.sort_unstable();
        from_sites.dedup();

        let seller_node = n_sites;
        let req_node_base = seller_node + 1;
        let source = req_node_base + reqs.len();
        let sink = source + 1;
        let total_nodes = sink + 1;

        let mut flow_edges: Vec<FlowEdge> = Vec::new();
        let mut total_req_cap = 0i64;

        // Super-source -> seller supply node (exact seller stock cap).
        flow_edges.push(FlowEdge {
            from: source,
            to: seller_node,
            cap: avail,
            cost: 0,
        });
        // Seller supply node -> each origin site used by this seller.
        for from_site in from_sites {
            flow_edges.push(FlowEdge {
                from: seller_node,
                to: site_idx[&from_site],
                cap: avail,
                cost: 0,
            });
        }

        // Topology edges (residual capacity + seasonal cost).
        let topo_edge_start = flow_edges.len();
        for &(from_id, to_id, u, v, cost) in &topo_edges {
            let cap = edge_caps
                .get(&(from_id, to_id))
                .copied()
                .unwrap_or(0)
                .max(0);
            flow_edges.push(FlowEdge {
                from: u,
                to: v,
                cap,
                cost,
            });
        }
        let topo_edge_end = flow_edges.len();

        // Destination site -> request node -> super-sink.
        let mut req_edge_indices: Vec<(usize, u64)> = Vec::with_capacity(reqs.len());
        for (ri, r) in reqs.iter().enumerate() {
            let rn = req_node_base + ri;
            let req_cap = r.requested_qty.max(0);
            total_req_cap = total_req_cap.saturating_add(req_cap);
            flow_edges.push(FlowEdge {
                from: site_idx[&r.to_site],
                to: rn,
                cap: req_cap,
                cost: 0,
            });
            let sink_edge_idx = flow_edges.len();
            flow_edges.push(FlowEdge {
                from: rn,
                to: sink,
                cap: req_cap,
                cost: 0,
            });
            req_edge_indices.push((sink_edge_idx, r.id));
        }

        let max_push = total_req_cap.min(avail);
        let Ok(res) = mcf_ssp_johnson_checked(total_nodes, &flow_edges, source, sink, max_push)
        else {
            continue;
        };
        total_cost = total_cost.saturating_add(res.total_cost);

        // Deduct consumed topology edge capacities.
        for (offset, idx) in (topo_edge_start..topo_edge_end).enumerate() {
            let used = res.edge_flows[idx];
            if used > 0 {
                let (from_id, to_id, _, _, _) = topo_edges[offset];
                if let Some(c) = edge_caps.get_mut(&(from_id, to_id)) {
                    *c = (*c - used).max(0);
                }
            }
        }

        // Record per-request allocations and deduct this seller's own stock strictly.
        let mut seller_remaining = avail;
        for (sink_edge_idx, req_id) in req_edge_indices {
            let got = res.edge_flows[sink_edge_idx].clamp(0, seller_remaining);
            if got > 0 {
                seller_remaining -= got;
                *allocated.entry(req_id).or_insert(0) += got;
            }
        }
        if let Some(s) = stock.get_mut(&(seller_polity, good)) {
            *s = seller_remaining.max(0);
        }
    }

    total_cost
}

/// Find a deterministic shortest directed residual path with `cap > 0` on every edge,
/// returning `(path_edges, bottleneck_cap)`. Returns `None` if unreachable.
fn shortest_residual_path(
    edge_caps: &BTreeMap<(u64, u64), i64>,
    from_site: u64,
    to_site: u64,
) -> Option<(Vec<(u64, u64)>, i64)> {
    if from_site == to_site {
        return Some((Vec::new(), i64::MAX));
    }
    // Build adjacency list from strictly positive residual edges in deterministic sorted order.
    let mut adj: BTreeMap<u64, Vec<u64>> = BTreeMap::new();
    for (&(u, v), &cap) in edge_caps {
        if cap > 0 {
            adj.entry(u).or_default().push(v);
        }
    }
    let mut parent: BTreeMap<u64, u64> = BTreeMap::new();
    let mut queue = std::collections::VecDeque::new();
    queue.push_back(from_site);
    parent.insert(from_site, from_site);
    let mut found = false;
    while let Some(u) = queue.pop_front() {
        if u == to_site {
            found = true;
            break;
        }
        if let Some(nexts) = adj.get(&u) {
            for &v in nexts {
                if let std::collections::btree_map::Entry::Vacant(e) = parent.entry(v) {
                    e.insert(u);
                    queue.push_back(v);
                }
            }
        }
    }
    if !found {
        return None;
    }
    let mut edges_rev = Vec::new();
    let mut cur = to_site;
    let mut bottleneck = i64::MAX;
    while cur != from_site {
        let prev = parent[&cur];
        let cap = edge_caps.get(&(prev, cur)).copied().unwrap_or(0);
        if cap <= 0 {
            return None;
        }
        bottleneck = bottleneck.min(cap);
        edges_rev.push((prev, cur));
        cur = prev;
    }
    edges_rev.reverse();
    Some((edges_rev, bottleneck))
}

/// Three-tier deterministic capacity allocator:
/// - Tier 1 (relief / tribute / military grain): SSP + Johnson min-cost flow per `(good, seller)`.
/// - Tier 2 (strategic metals / stone & clay): SSP + Johnson min-cost flow over residual caps.
/// - Tier 3 (merchant trade routes): Hamilton largest-remainder bounded strictly by residual
///   corridor paths (direct or multi-hop BFS over `cap > 0` edges; `0` if disconnected/saturated).
#[must_use]
pub fn allocate_three_tier(
    topology: &GovernanceTopology,
    is_winter: bool,
    requests: &[RouteRequest],
    opening_stock: &BTreeMap<(u64, StrategicGood), i64>,
) -> AllocationResult {
    let mut stock = opening_stock.clone();
    let mut edge_caps = topology_edge_caps(topology, is_winter);
    let mut allocated: BTreeMap<u64, i64> = BTreeMap::new();
    let mut mcf_cost = 0i64;

    let tier1: Vec<&RouteRequest> = requests.iter().filter(|r| r.priority_tier <= 1).collect();
    let tier2: Vec<&RouteRequest> = requests.iter().filter(|r| r.priority_tier == 2).collect();
    mcf_cost = mcf_cost.saturating_add(allocate_tier_mcf(
        topology,
        is_winter,
        &tier1,
        &mut stock,
        &mut edge_caps,
        &mut allocated,
    ));
    mcf_cost = mcf_cost.saturating_add(allocate_tier_mcf(
        topology,
        is_winter,
        &tier2,
        &mut stock,
        &mut edge_caps,
        &mut allocated,
    ));

    // Tier 3 (merchant): Hamilton largest-remainder sorted by (-(n % total), contract_id).
    let mut groups: BTreeMap<(u64, StrategicGood), Vec<&RouteRequest>> = BTreeMap::new();
    for r in requests {
        if r.priority_tier >= 3 && r.requested_qty > 0 {
            groups.entry((r.from_polity, r.good)).or_default().push(r);
        }
    }
    for ((source, good), routes) in groups {
        let avail = stock.get(&(source, good)).copied().unwrap_or(0).max(0);
        if avail <= 0 {
            continue;
        }
        let total: i128 = routes.iter().map(|r| i128::from(r.requested_qty)).sum();
        if total <= 0 {
            continue;
        }
        let supply = total.min(i128::from(avail));
        let mut left = supply;
        let mut shares: Vec<(i128, u64, i64, &RouteRequest)> = routes
            .into_iter()
            .map(|r| {
                let n = supply * i128::from(r.requested_qty);
                left -= n / total;
                (-(n % total), r.id, (n / total) as i64, r)
            })
            .collect();
        shares.sort_by_key(|s| (s.0, s.1));
        for (i, (_, _, q, r)) in shares.into_iter().enumerate() {
            let mut want = q + i64::from(i < left as usize);
            let mut got = 0i64;
            if r.from_site == r.to_site {
                got = want.max(0);
            } else {
                // Push across deterministic shortest residual paths until satisfied or saturated.
                while want > 0 {
                    let Some((path, bottleneck)) =
                        shortest_residual_path(&edge_caps, r.from_site, r.to_site)
                    else {
                        break;
                    };
                    let take = want.min(bottleneck).max(0);
                    if take <= 0 {
                        break;
                    }
                    for edge in path {
                        if let Some(cap) = edge_caps.get_mut(&edge) {
                            *cap = (*cap - take).max(0);
                        }
                    }
                    want -= take;
                    got += take;
                }
            }
            if got > 0 {
                *allocated.entry(r.id).or_insert(0) += got;
                if let Some(s) = stock.get_mut(&(source, good)) {
                    *s = (*s - got).max(0);
                }
            }
        }
    }

    AllocationResult {
        allocated,
        residual_edge_caps: edge_caps,
        mcf_cost,
    }
}

/// Deterministic helper checking whether a direct topology edge between two sites
/// is a river edge (or falling back to checking shortest undirected path river crossings).
#[must_use]
pub fn topology_has_river_crossing(
    topology: &GovernanceTopology,
    from_sid: u64,
    to_sid: u64,
) -> bool {
    let from = SettlementId(from_sid);
    let to = SettlementId(to_sid);
    if from == to {
        return false;
    }
    let edges = topology.all_edges();
    // 1. Direct edge check (either direction).
    for e in &edges {
        if (e.from == from && e.to == to) || (e.from == to && e.to == from) {
            return matches!(e.kind, EdgeKind::RiverDownstream | EdgeKind::RiverUpstream);
        }
    }
    // 2. Non-adjacent pair: canonicalized undirected BFS shortest hop path so
    // `(a, b)` and `(b, a)` always produce the exact same result even on equal-hop ties.
    let mut adj: BTreeMap<u64, Vec<(u64, bool)>> = BTreeMap::new();
    for e in &edges {
        let is_river = matches!(e.kind, EdgeKind::RiverDownstream | EdgeKind::RiverUpstream);
        adj.entry(e.from.0).or_default().push((e.to.0, is_river));
        adj.entry(e.to.0).or_default().push((e.from.0, is_river));
    }
    for links in adj.values_mut() {
        links.sort_by_key(|&(n, _)| n);
    }
    let (start, goal) = (from_sid.min(to_sid), from_sid.max(to_sid));
    let mut queue = std::collections::VecDeque::new();
    let mut seen: BTreeMap<u64, bool> = BTreeMap::new();
    queue.push_back((start, false));
    seen.insert(start, false);
    while let Some((u, crossed)) = queue.pop_front() {
        if u == goal {
            return crossed;
        }
        if let Some(links) = adj.get(&u) {
            for &(v, is_river) in links {
                if let std::collections::btree_map::Entry::Vacant(e) = seen.entry(v) {
                    let next_crossed = crossed || is_river;
                    e.insert(next_crossed);
                    queue.push_back((v, next_crossed));
                }
            }
        }
    }
    false
}
