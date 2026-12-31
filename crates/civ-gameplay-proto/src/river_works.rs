//! Quarter jobs compete for the existing treasury, workshop stock and corvee.
//! No effects are applied in Godot; every change occurs in the strategy world.
use crate::causal_world::StrategyWorldV2;
use civ_protocol::v2::StrategicGood::Timber;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
pub struct Plan {
    pub title: &'static str,
    pub about: &'static str,
    pub cost: i64,
    pub wood: i64,
    pub labor: i64,
    pub seasons: u8,
}
const fn plan(
    title: &'static str,
    about: &'static str,
    cost: i64,
    wood: i64,
    labor: i64,
    seasons: u8,
) -> Plan {
    Plan {
        title,
        about,
        cost,
        wood,
        labor,
        seasons,
    }
}
pub const PLANS: [Plan; 7] = [
    plan("榫卯试制", "全邦解锁架空仓及烽台，人文 +3。", 32, 12, 4, 2),
    plan(
        "架空谷仓",
        "需榫卯。此地仓容 +12 吨，采用陶器储粮。",
        48,
        22,
        7,
        3,
    ),
    plan(
        "乡社听讼",
        "本地忠诚 +8 个百分点，全邦激进度 −4 个百分点。",
        28,
        4,
        6,
        2,
    ),
    plan(
        "轮作试田",
        "本地地力 +10 个百分点，盐碱度 −5 个百分点。",
        45,
        8,
        5,
        3,
    ),
    plan(
        "烽台联防",
        "需榫卯与本地驻军。堡垒 +1，部队组织度 +12 个百分点。",
        65,
        18,
        8,
        3,
    ),
    plan(
        "渡市互保",
        "本季必须与指定邦有实际到货才计工。完工互信 +6 个百分点。",
        40,
        10,
        4,
        2,
    ),
    plan(
        "刻符授艺",
        "需完成一项国策，且本地使用工艺二。人文 +8，工坊效率 +15 个百分点，开放陶瓮封藏。",
        52,
        8,
        5,
        3,
    ),
];
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Job {
    pub site: u64,
    pub kind: u8,
    pub done: u8,
    pub peer: u64,
    pub hold: String,
    pub since: u64,
}
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Works {
    #[serde(default)]
    pub kilns: BTreeSet<(u64, u64)>,
    pub active: BTreeMap<u64, Job>,
    pub finished: BTreeSet<(u64, u64, u8)>,
}
/// Double-entry receipt for an inter-settlement transfer, relief shipment, or edict delta.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct TransferVoucher {
    pub id: u64,
    pub quarter: u64,
    pub from_polity: u64,
    pub to_polity: u64,
    pub from_site: u64,
    pub to_site: u64,
    pub sent_g: i64,
    pub delivered_g: i64,
    pub loss_g: i64,
    pub reason: String,
}

/// Per-quarter conservation audit receipt retained in `StrategyWorldV2::audit_log`.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct AuditReceipt {
    pub quarter: u64,
    pub pop_err: i64,
    pub grain_err_g: i64,
    pub max_phase_gap_g: i64,
    pub voucher_count: usize,
    pub transit_loss_g: i64,
    pub edict_net_g: i64,
}

/// Intra-quarter grain movements buffered until flushed into the current quarter's `FoodBook`.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct PendingGrainDelta {
    pub aid_in: i64,
    pub aid_out: i64,
    pub freight_in: i64,
    pub freight_out: i64,
    pub freight_loss: i64,
    pub edict: i64,
    #[serde(default)]
    pub estate: i64,
    pub transit_loss: i64,
    pub vouchers: Vec<TransferVoucher>,
}

impl PendingGrainDelta {
    #[must_use]
    pub const fn net_stock_delta(&self) -> i64 {
        self.aid_in - self.aid_out + (self.freight_in - self.freight_out) + self.edict - self.estate
    }
}

/// Eight-phase double-entry per-settlement quarterly grain ledger.
/// Legacy JSON keys (`start`, `end`, `production`, `estate`, `demand`, `eaten`,
/// `spoiled`, `kiln`, `protected`, `quarter`) are preserved verbatim.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct FoodBook {
    pub protected: i64,
    pub kiln: bool,
    pub quarter: u64,
    pub start: i64,
    #[serde(default)]
    pub opening: i64,
    #[serde(default)]
    pub aid_in: i64,
    #[serde(default)]
    pub aid_out: i64,
    #[serde(default)]
    pub freight_in: i64,
    #[serde(default)]
    pub freight_out: i64,
    #[serde(default)]
    pub freight_loss: i64,
    #[serde(default)]
    pub edict: i64,
    #[serde(default)]
    pub transit_loss: i64,
    pub production: i64,
    pub estate: i64,
    pub demand: i64,
    pub eaten: i64,
    pub spoiled: i64,
    pub end: i64,
    #[serde(default)]
    pub closing: i64,
    #[serde(default)]
    pub vouchers: Vec<TransferVoucher>,
}

impl FoodBook {
    /// Exact 8-phase double-entry closing balance residual (must equal `0`).
    #[must_use]
    pub const fn phase_residual_g(&self) -> i64 {
        let computed = self.opening + self.aid_in - self.aid_out
            + (self.freight_in - self.freight_out)
            + self.edict
            + self.production
            - self.estate
            - self.eaten
            - self.spoiled;
        self.closing - computed
    }
}
impl StrategyWorldV2 {
    // Reserve before trade. Site ID order is stable when several kilns share a market.
    pub(crate) fn fire_kilns(&mut self) -> BTreeSet<u64> {
        use civ_protocol::v2::StrategicGood::StoneClay;
        let mut fired = BTreeSet::new();
        for &(owner, id) in &self.works.kilns {
            if self.nodes.get(&id).is_none_or(|n| {
                n.owner_polity != owner || n.line.active_pm_id != 2 || n.grain_stock_g == 0
            }) {
                continue;
            }
            let Some(p) = self.polities.get_mut(&owner) else {
                continue;
            };
            let stock = &mut p.market.goods;
            if stock.get(&Timber).is_none_or(|g| g.stock < 2)
                || stock.get(&StoneClay).is_none_or(|g| g.stock < 3)
            {
                continue;
            }
            stock.get_mut(&Timber).unwrap().stock -= 2;
            stock.get_mut(&StoneClay).unwrap().stock -= 3;
            fired.insert(id);
        }
        fired
    }
    fn project_condition(&self, owner: u64, site: u64, kind: u8, peer: u64) -> Result<(), String> {
        let n = self.nodes.get(&site).ok_or("聚落不存在")?;
        if n.owner_polity != owner {
            return Err("已失去本地管辖权".into());
        }
        let p = self.polities.get(&owner).ok_or("执政邦不存在")?;
        match kind {
            1 | 4 if !self.works.finished.contains(&(owner, 0, 0)) => Err("先完成榫卯试制".into()),
            4 if n.fort_level >= 3 => Err("堡垒已满级".into()),
            4 if n.army.total_troops() == 0 => Err("等待本地驻军".into()),
            5 if peer == owner
                || !self.polities.contains_key(&peer)
                || !self
                    .trade_routes
                    .iter()
                    .any(|r| r.active && r.to_polity == owner && r.from_polity == peer) =>
            {
                Err("先选择有有效进口商路的他邦".into())
            }
            6 if p.focus.completed.is_empty() => Err("先完成任一国策".into()),
            6 if n.line.active_pm_id != 2 => Err("请在本地启用工艺二".into()),
            _ => Ok(()),
        }
    }
    pub fn check_project(&self, owner: u64, site: u64, kind: u8, peer: u64) -> Result<(), String> {
        let spec = PLANS.get(usize::from(kind)).ok_or("未知项目")?;
        self.project_condition(owner, site, kind, peer)?;
        if self.works.active.contains_key(&owner) {
            return Err("本邦工席已占用".into());
        }
        if self
            .works
            .finished
            .contains(&(owner, if kind == 0 { 0 } else { site }, kind))
        {
            return Err("已完成".into());
        }
        let p = &self.polities[&owner];
        if p.treasury < spec.cost {
            return Err("国库不足".into());
        }
        if p.market
            .goods
            .get(&Timber)
            .is_none_or(|g| g.stock < spec.wood)
        {
            return Err("木材不足".into());
        }
        Ok(())
    }
    pub(crate) fn start_project(
        &mut self,
        owner: u64,
        site: u64,
        kind: u8,
        peer: u64,
    ) -> Result<(), String> {
        self.check_project(owner, site, kind, peer)?;
        let spec = PLANS[usize::from(kind)];
        let p = self.polities.get_mut(&owner).unwrap();
        p.market.goods.get_mut(&Timber).unwrap().stock -= spec.wood;
        p.treasury -= spec.cost;
        self.works.active.insert(
            owner,
            Job {
                site,
                kind,
                done: 0,
                peer: if kind == 5 { peer } else { 0 },
                hold: String::new(),
                since: self.quarter_index,
            },
        );
        Ok(())
    }
    pub(crate) fn settle_works(&mut self) {
        for (owner, mut job) in std::mem::take(&mut self.works.active) {
            let Job {
                site, kind, peer, ..
            } = job;
            let spec = PLANS[usize::from(kind)];
            if self
                .nodes
                .get(&site)
                .is_none_or(|n| n.owner_polity != owner)
                || !self.polities.contains_key(&owner)
            {
                self.log_chronicle(format!("聚落 {site} 易主，{}中止", spec.title));
                continue;
            }
            let mut reason = self.project_condition(owner, site, kind, peer).err();
            if reason.is_none()
                && kind == 5
                && !self.trade_routes.iter().any(|r| {
                    r.active
                        && r.to_polity == owner
                        && r.from_polity == peer
                        && self
                            .last_shipments
                            .get(&r.id)
                            .is_some_and(|s| s.delivered > 0)
                        && self.contracts.get(&r.id).is_some_and(|c| {
                            c.from_polity == peer
                                && c.to_polity == owner
                                && c.is_verified_delivery()
                        })
                })
            {
                reason = Some("等待指定邦木契验讫到货".to_owned());
            }
            let p = self.polities.get_mut(&owner).unwrap();
            if reason.is_none() && p.stage1.corvee_pool < spec.labor {
                reason = Some("本季徭役不足".to_owned())
            }
            if let Some(msg) = reason {
                job.hold = msg;
                self.works.active.insert(owner, job);
                continue;
            }
            p.stage1.corvee_pool -= spec.labor;
            job.hold.clear();
            job.done += 1;
            if job.done < spec.seasons {
                self.works.active.insert(owner, job);
                continue;
            }
            let n = self.nodes.get_mut(&site).unwrap();
            match kind {
                0 => p.civ.civic_points = p.civ.civic_points.saturating_add(3),
                1 => {
                    n.granary_cap_g = n.granary_cap_g.saturating_add(12_000_000);
                    n.has_pottery = true;
                }
                2 => {
                    n.loyalty_bps = (n.loyalty_bps + 800).min(10000);
                    p.politics.radicals_bps = (p.politics.radicals_bps - 400).max(0);
                }
                3 => {
                    n.soil_fertility_bps = (n.soil_fertility_bps + 1000).min(12000);
                    n.salinity_bps = (n.salinity_bps - 500).max(0);
                }
                4 => {
                    n.fort_level += 1;
                    n.army.org_bps = (n.army.org_bps + 1200).min(10000);
                }
                5 => {
                    let rel = self
                        .pairwise_relations
                        .entry((owner.min(peer), owner.max(peer)))
                        .or_default();
                    rel.trust_bps = (rel.trust_bps + 600).min(10000);
                }
                6 => {
                    p.civ.civic_points = p.civ.civic_points.saturating_add(8);
                    n.line.efficiency_bps = (n.line.efficiency_bps + 1500).min(10000);
                }
                _ => unreachable!(),
            }
            self.works
                .finished
                .insert((owner, if kind == 0 { 0 } else { site }, kind));
            self.log_chronicle(format!("聚落 {site} · {}完工", spec.title));
        }
    }
}
