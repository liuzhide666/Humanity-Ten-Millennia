//! Victoria 3-style Interest Groups, Political Movements & 3-Phase Law Enactment.
//!
//! - 5 Interest Groups (`StratumKind`) with clout summing to `10_000 bps`, approval `-2..+2`, loyalists/radicals.
//! - 8 core Law Slots × 3 tiers (`0=Traditional`, `1=Reformed`, `2=Modern`) whose modifiers feed directly into simulation.
//! - 3-phase enactment checkpoint (`Introduction -> Debate -> Voting -> Enacted`), blocked when `legitimacy < 2500 bps`.
//! - Cancel cooldown of 8 quarters (2 years).
//! - Political movements with activism (`>5000` radicalizes; `>=7500` threatens revolution/secession!).

use crate::v2_mechanics::{LawSlot, SocialStrata, StratumKind, clamp_bps, mul_bps};
use civ_protocol::v2::BPS_SCALE;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

pub const ALL_LAW_SLOTS: [LawSlot; 8] = [
    LawSlot::Power,
    LawSlot::Land,
    LawSlot::Taxation,
    LawSlot::Storage,
    LawSlot::Trade,
    LawSlot::Military,
    LawSlot::Education,
    LawSlot::Frontier,
];

#[must_use]
pub const fn law_slot_name_zh(slot: LawSlot) -> &'static str {
    match slot {
        LawSlot::Power => "政权法度",
        LawSlot::Land => "土地田制",
        LawSlot::Taxation => "赋税制度",
        LawSlot::Storage => "仓储备荒",
        LawSlot::Trade => "商贸关税",
        LawSlot::Military => "兵役军制",
        LawSlot::Education => "文教格物",
        LawSlot::Frontier => "边疆治理",
    }
}

#[must_use]
pub const fn law_tier_name_zh(slot: LawSlot, tier: u8) -> &'static str {
    match (slot, tier) {
        (LawSlot::Power, 0) => "氏族长老制",
        (LawSlot::Power, 1) => "郡县中央集权",
        (LawSlot::Power, _) => "立宪议会政体",
        (LawSlot::Land, 0) => "世袭采邑田",
        (LawSlot::Land, 1) => "均田自耕制",
        (LawSlot::Land, _) => "契约农场法",
        (LawSlot::Taxation, 0) => "贡赋实物税",
        (LawSlot::Taxation, 1) => "摊丁入亩法",
        (LawSlot::Taxation, _) => "累进财政税",
        (LawSlot::Storage, 0) => "乡里社仓",
        (LawSlot::Storage, 1) => "常平官仓",
        (LawSlot::Storage, _) => "国家战略储备",
        (LawSlot::Trade, 0) => "闭关重农",
        (LawSlot::Trade, 1) => "重商榷关",
        (LawSlot::Trade, _) => "自由通商协定",
        (LawSlot::Military, 0) => "乡勇征发",
        (LawSlot::Military, 1) => "常备募兵制",
        (LawSlot::Military, _) => "义务全民动员",
        (LawSlot::Education, 0) => "私塾家学",
        (LawSlot::Education, 1) => "官学科举",
        (LawSlot::Education, _) => "国民公学体系",
        (LawSlot::Frontier, 0) => "羁縻土司",
        (LawSlot::Frontier, 1) => "设府流官",
        (LawSlot::Frontier, _) => "行省自治宪章",
    }
}

#[must_use]
pub const fn stratum_name_zh(kind: StratumKind) -> &'static str {
    match kind {
        StratumKind::Peasants => "庶民农社",
        StratumKind::Artisans => "工匠行会",
        StratumKind::Scholars => "士林书院",
        StratumKind::Warriors => "军功武弁",
        StratumKind::Elites => "豪族门阀",
    }
}

/// Which Interest Group champions reforming a slot upward vs defending status quo.
#[must_use]
pub const fn slot_reformer(slot: LawSlot) -> StratumKind {
    match slot {
        LawSlot::Power | LawSlot::Education => StratumKind::Scholars,
        LawSlot::Land | LawSlot::Storage => StratumKind::Peasants,
        LawSlot::Taxation | LawSlot::Trade => StratumKind::Artisans,
        LawSlot::Military | LawSlot::Frontier => StratumKind::Warriors,
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum EnactmentPhase {
    Introduction,
    Debate,
    Voting,
}

impl EnactmentPhase {
    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::Introduction => "议案初审",
            Self::Debate => "朝堂辩议",
            Self::Voting => "最终表决",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum CheckpointOutcome {
    Success,
    Advance,
    Debate,
    Stall,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ActiveEnactment {
    pub slot: LawSlot,
    pub target_tier: u8,
    pub phase: EnactmentPhase,
    pub progress_bps: i64,
    pub success_chance_bps: i64,
    pub advance_chance_bps: i64,
    pub debate_chance_bps: i64,
    pub stall_chance_bps: i64,
    pub setbacks: u8,
    pub last_outcome: Option<CheckpointOutcome>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct PoliticalMovement {
    pub stratum: StratumKind,
    pub target_slot: LawSlot,
    pub target_tier: u8,
    pub support_bps: i64,
    /// `0..=10000`: `>5000` radicalizes; `>=7500` threatens revolution/secession.
    pub activism_bps: i64,
}

/// Real mechanical modifiers derived from currently enacted law tiers.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct LawModifiers {
    pub control_bonus_bps: i64,
    pub mapi_bonus_bps: i64,
    pub tax_efficiency_bps: i64,
    pub spoilage_reduction_bps: i64,
    pub research_bonus_bps: i64,
    pub army_org_bonus_bps: i64,
    pub unity_bonus_bps: i64,
    pub farm_yield_bonus_bps: i64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct PolityPolitics {
    pub strata: SocialStrata,
    pub enacted_tiers: BTreeMap<LawSlot, u8>,
    pub active_enactment: Option<ActiveEnactment>,
    pub cancel_cooldown_q: u8,
    pub radicals_bps: i64,
    pub loyalists_bps: i64,
    pub movements: Vec<PoliticalMovement>,
    pub laws_passed_count: u32,
}

impl Default for PolityPolitics {
    fn default() -> Self {
        let mut enacted_tiers = BTreeMap::new();
        for slot in ALL_LAW_SLOTS {
            enacted_tiers.insert(slot, 0);
        }
        Self {
            strata: SocialStrata::default(),
            enacted_tiers,
            active_enactment: None,
            cancel_cooldown_q: 0,
            radicals_bps: 800,
            loyalists_bps: 1500,
            movements: Vec::new(),
            laws_passed_count: 0,
        }
    }
}

impl PolityPolitics {
    #[must_use]
    pub fn tier_of(&self, slot: LawSlot) -> u8 {
        self.enacted_tiers.get(&slot).copied().unwrap_or(0)
    }

    /// Aggregate active law modifiers actually feeding the simulation.
    #[must_use]
    pub fn modifiers(&self) -> LawModifiers {
        let p = i64::from(self.tier_of(LawSlot::Power));
        let l = i64::from(self.tier_of(LawSlot::Land));
        let tx = i64::from(self.tier_of(LawSlot::Taxation));
        let st = i64::from(self.tier_of(LawSlot::Storage));
        let tr = i64::from(self.tier_of(LawSlot::Trade));
        let m = i64::from(self.tier_of(LawSlot::Military));
        let ed = i64::from(self.tier_of(LawSlot::Education));
        let fr = i64::from(self.tier_of(LawSlot::Frontier));
        LawModifiers {
            control_bonus_bps: p * 600 + fr * 500,
            mapi_bonus_bps: tr * 700 + p * 250,
            tax_efficiency_bps: tx * 750,
            spoilage_reduction_bps: st * 220,
            research_bonus_bps: ed * 1200,
            army_org_bonus_bps: m * 700,
            unity_bonus_bps: p * 300 + fr * 350,
            farm_yield_bonus_bps: l * 900,
        }
    }

    /// Compute Vic3 enactment probabilities (`Success / Advance / Debate / Stall` summing to `10_000 bps`).
    #[must_use]
    pub fn compute_probabilities(
        &self,
        slot: LawSlot,
        legitimacy_bps: i64,
    ) -> (i64, i64, i64, i64) {
        let reformer = slot_reformer(slot);
        let support_clout = self
            .strata
            .clout_bps
            .get(&reformer)
            .copied()
            .unwrap_or(1500);
        let elite_clout = self
            .strata
            .clout_bps
            .get(&StratumKind::Elites)
            .copied()
            .unwrap_or(2000);
        let leg_factor = clamp_bps(legitimacy_bps, 2500, BPS_SCALE);
        let mut success = clamp_bps(support_clout + mul_bps(leg_factor, 1800) - 600, 500, 6200);
        let stall = clamp_bps(
            if reformer == StratumKind::Elites {
                800
            } else {
                elite_clout / 2 + self.radicals_bps / 3
            },
            500,
            4500,
        );
        // Ensure total <= 10_000.
        if success + stall > 8800 {
            success = 8800 - stall;
        }
        let rem = (BPS_SCALE - success - stall).max(0);
        let advance = (rem * 55) / 100;
        let debate = rem - advance;
        (success, advance, debate, stall)
    }

    /// Propose changing `slot` to `target_tier`. Blocked when `legitimacy_bps < 2500` or cooldown active.
    pub fn start_enactment(
        &mut self,
        slot: LawSlot,
        target_tier: u8,
        legitimacy_bps: i64,
    ) -> Result<(), String> {
        if target_tier > 2 {
            return Err("law tier must be 0..=2".to_string());
        }
        if self.tier_of(slot) == target_tier {
            return Err("law already at target tier".to_string());
        }
        if self.active_enactment.is_some() {
            return Err("another law is currently under enactment".to_string());
        }
        if self.cancel_cooldown_q > 0 {
            return Err(format!(
                "enactment cooldown active ({} quarters remaining)",
                self.cancel_cooldown_q
            ));
        }
        if legitimacy_bps < 2500 {
            return Err("legitimacy below 25% blocks law enactment".to_string());
        }
        let (success, advance, debate, stall) = self.compute_probabilities(slot, legitimacy_bps);
        self.active_enactment = Some(ActiveEnactment {
            slot,
            target_tier,
            phase: EnactmentPhase::Introduction,
            progress_bps: 0,
            success_chance_bps: success,
            advance_chance_bps: advance,
            debate_chance_bps: debate,
            stall_chance_bps: stall,
            setbacks: 0,
            last_outcome: None,
        });
        Ok(())
    }

    /// Cancel active enactment, triggering a 2-year (8-quarter) cooldown.
    pub fn cancel_enactment(&mut self) {
        if self.active_enactment.take().is_some() {
            self.cancel_cooldown_q = 8;
        }
    }

    /// Grant estate privilege (`+1500 bps` clout & satisfaction, slightly raises radicals among others).
    pub fn grant_privilege(&mut self, stratum: StratumKind) {
        self.strata.grant_privilege(stratum);
        self.loyalists_bps = clamp_bps(self.loyalists_bps + 350, 0, BPS_SCALE);
        self.radicals_bps = clamp_bps(self.radicals_bps + 120, 0, BPS_SCALE);
    }

    /// Suppress a restless stratum movement (`-1800 bps` activism at cost of legitimacy/radicals).
    pub fn suppress_movement(&mut self, stratum: StratumKind) {
        for mv in &mut self.movements {
            if mv.stratum == stratum {
                mv.activism_bps = clamp_bps(mv.activism_bps - 2200, 0, BPS_SCALE);
            }
        }
        let sat = self
            .strata
            .satisfaction_bps
            .get(&stratum)
            .copied()
            .unwrap_or(5000);
        self.strata
            .satisfaction_bps
            .insert(stratum, clamp_bps(sat - 800, 0, BPS_SCALE));
        self.radicals_bps = clamp_bps(self.radicals_bps + 250, 0, BPS_SCALE);
    }

    /// Advance law enactment checkpoint & political movements by one quarter.
    /// Returns `(law_enacted, revolutionary_risk_triggered)`.
    pub fn tick_quarter(
        &mut self,
        legitimacy_bps: i64,
        unity_bps: i64,
        seed_roll: u64,
    ) -> (Option<(LawSlot, u8)>, bool) {
        if self.cancel_cooldown_q > 0 {
            self.cancel_cooldown_q -= 1;
        }

        // Update radicals & loyalists smoothly from unity & legitimacy.
        let pressure = (5000 - unity_bps).max(0) / 15 + (4500 - legitimacy_bps).max(0) / 18;
        let relief = (unity_bps - 6200).max(0) / 25;
        self.radicals_bps = clamp_bps(self.radicals_bps + pressure - relief, 0, BPS_SCALE);
        if unity_bps >= 6500 && legitimacy_bps >= 6000 {
            self.loyalists_bps = clamp_bps(self.loyalists_bps + 120, 0, BPS_SCALE);
        } else {
            self.loyalists_bps = clamp_bps(self.loyalists_bps - 60, 0, BPS_SCALE);
        }

        // Update political movements from unhappy strata.
        self.movements.clear();
        for slot in [
            LawSlot::Land,
            LawSlot::Taxation,
            LawSlot::Power,
            LawSlot::Trade,
        ] {
            let stratum = slot_reformer(slot);
            let cur_tier = self.tier_of(slot);
            let sat = self
                .strata
                .satisfaction_bps
                .get(&stratum)
                .copied()
                .unwrap_or(5500);
            let clout = self.strata.clout_bps.get(&stratum).copied().unwrap_or(1000);
            if cur_tier < 2 && (sat < 5200 || self.radicals_bps > 2800) {
                let activism = clamp_bps(
                    (6000 - sat).max(0)
                        + mul_bps(self.radicals_bps, 6500)
                        + (5000 - unity_bps).max(0) / 2,
                    0,
                    BPS_SCALE,
                );
                if activism >= 1800 {
                    self.movements.push(PoliticalMovement {
                        stratum,
                        target_slot: slot,
                        target_tier: cur_tier + 1,
                        support_bps: clout,
                        activism_bps: activism,
                    });
                }
            }
        }
        // Movements above 50% activism escalate radicals; >=75% flag revolution risk.
        let mut rev_risk = false;
        for mv in &self.movements {
            if mv.activism_bps > 5000 {
                self.radicals_bps = clamp_bps(self.radicals_bps + 180, 0, BPS_SCALE);
            }
            if mv.activism_bps >= 7500 {
                rev_risk = true;
            }
        }

        // Advance active 3-phase law enactment.
        let mut enacted_now = None;
        if let Some(ref active) = self.active_enactment {
            let slot = active.slot;
            let (s, a, d, st) = self.compute_probabilities(slot, legitimacy_bps);
            let roll = (seed_roll % BPS_SCALE as u64) as i64;
            let outcome = if roll < s {
                CheckpointOutcome::Success
            } else if roll < s + a {
                CheckpointOutcome::Advance
            } else if roll < s + a + d {
                CheckpointOutcome::Debate
            } else {
                CheckpointOutcome::Stall
            };
            let mut next = active.clone();
            next.success_chance_bps = s;
            next.advance_chance_bps = a;
            next.debate_chance_bps = d;
            next.stall_chance_bps = st;
            next.last_outcome = Some(outcome);
            match outcome {
                CheckpointOutcome::Success => {
                    next.progress_bps = (next.progress_bps + 5200).min(BPS_SCALE);
                    next.phase = match next.phase {
                        EnactmentPhase::Introduction => EnactmentPhase::Debate,
                        EnactmentPhase::Debate => EnactmentPhase::Voting,
                        EnactmentPhase::Voting => EnactmentPhase::Voting,
                    };
                    if next.progress_bps >= BPS_SCALE {
                        enacted_now = Some((next.slot, next.target_tier));
                    }
                }
                CheckpointOutcome::Advance => {
                    next.progress_bps = (next.progress_bps + 3400).min(BPS_SCALE);
                    let reformer = slot_reformer(next.slot);
                    let sat = self
                        .strata
                        .satisfaction_bps
                        .get(&reformer)
                        .copied()
                        .unwrap_or(5500);
                    self.strata
                        .satisfaction_bps
                        .insert(reformer, clamp_bps(sat + 250, 0, BPS_SCALE));
                    if next.progress_bps >= BPS_SCALE {
                        enacted_now = Some((next.slot, next.target_tier));
                    }
                }
                CheckpointOutcome::Debate => {
                    next.progress_bps = (next.progress_bps + 1600).min(BPS_SCALE);
                }
                CheckpointOutcome::Stall => {
                    next.setbacks = next.setbacks.saturating_add(1);
                    if next.setbacks >= 3 {
                        self.active_enactment = None;
                        self.cancel_cooldown_q = 4;
                        self.radicals_bps = clamp_bps(self.radicals_bps + 300, 0, BPS_SCALE);
                        return (None, rev_risk);
                    }
                }
            }
            if let Some((eslot, etier)) = enacted_now {
                self.enacted_tiers.insert(eslot, etier);
                self.active_enactment = None;
                self.laws_passed_count = self.laws_passed_count.saturating_add(1);
                let reformer = slot_reformer(eslot);
                let sat = self
                    .strata
                    .satisfaction_bps
                    .get(&reformer)
                    .copied()
                    .unwrap_or(5500);
                self.strata
                    .satisfaction_bps
                    .insert(reformer, clamp_bps(sat + 1200, 0, BPS_SCALE));
                self.loyalists_bps = clamp_bps(self.loyalists_bps + 500, 0, BPS_SCALE);
                self.radicals_bps = clamp_bps(self.radicals_bps - 350, 0, BPS_SCALE);
            } else {
                self.active_enactment = Some(next);
            }
        }
        (enacted_now, rev_risk)
    }

    #[must_use]
    pub fn enacted_count(&self) -> usize {
        self.enacted_tiers.values().filter(|&&t| t > 0).count()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn vic3_enactment_probabilities_and_legitimacy_gate() {
        let mut pol = PolityPolitics::default();
        assert!(pol.start_enactment(LawSlot::Power, 1, 2000).is_err());
        assert!(pol.start_enactment(LawSlot::Power, 1, 6500).is_ok());
        let (s, a, d, st) = pol.compute_probabilities(LawSlot::Power, 6500);
        assert_eq!(s + a + d + st, BPS_SCALE);
        pol.cancel_enactment();
        assert_eq!(pol.cancel_cooldown_q, 8);
        assert!(pol.start_enactment(LawSlot::Land, 1, 6500).is_err());
    }

    #[test]
    fn enactment_completes_and_mutates_real_modifiers() {
        let mut pol = PolityPolitics::default();
        let before = pol.modifiers().control_bonus_bps;
        pol.start_enactment(LawSlot::Power, 1, 8000).unwrap();
        for _ in 0..4 {
            let _ = pol.tick_quarter(8000, 7000, 100);
        }
        assert_eq!(pol.tier_of(LawSlot::Power), 1);
        assert!(pol.modifiers().control_bonus_bps > before);
    }
}
