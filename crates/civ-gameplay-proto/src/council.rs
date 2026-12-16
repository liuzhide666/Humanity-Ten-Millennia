//! Bounded institutional proposals for the M1 council. No physical entity, account,
//! laborer, market price or production rule is written here. Every quantity below is
//! either a named planning target, research mark or shadow review cost.
use crate::decision::RejectReason;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum Measure {
    Housing,
    Granary,
    Road,
    Ford,
    Irrigation,
    SiteSurvey,
    CropShare,
    Labor(u8),
    Priority,
    Office,
    District,
    Assembly,
    Contribution,
    SettlementPolicy,
    MigrationPolicy,
    Research,
    CivicCharter,
}
impl Measure {
    pub fn parse(name: &str) -> Option<Self> {
        Some(match name {
            "housing" => Self::Housing,
            "granary" => Self::Granary,
            "road" => Self::Road,
            "ford" => Self::Ford,
            "irrigation" => Self::Irrigation,
            "site_survey" => Self::SiteSurvey,
            "crop_share" => Self::CropShare,
            "priority" => Self::Priority,
            "labor_farm" => Self::Labor(0),
            "labor_foraging" => Self::Labor(1),
            "labor_craft" => Self::Labor(2),
            "labor_build" => Self::Labor(3),
            "labor_public" => Self::Labor(4),
            "labor_knowledge" => Self::Labor(5),
            "office" => Self::Office,
            "district" => Self::District,
            "assembly" => Self::Assembly,
            "contribution" => Self::Contribution,
            "settlement_policy" => Self::SettlementPolicy,
            "migration_policy" => Self::MigrationPolicy,
            "research" => Self::Research,
            "civic_charter" => Self::CivicCharter,
            _ => return None,
        })
    }
    pub fn work(self) -> Option<u64> {
        Some(match self {
            Self::Housing => 2,
            Self::Granary => 3,
            Self::Road => 3,
            Self::Ford => 4,
            Self::Irrigation => 5,
            Self::SiteSurvey => 4,
            _ => return None,
        })
    }
    pub fn legal(self, value: i64) -> bool {
        match self {
            Self::CropShare => (1000..=9000).contains(&value),
            Self::Labor(k) => k < 6 && (100..=8000).contains(&value),
            Self::Priority => (0..=3).contains(&value),
            Self::Office
            | Self::District
            | Self::Assembly
            | Self::SettlementPolicy
            | Self::MigrationPolicy
            | Self::Research
            | Self::CivicCharter => (1..=3).contains(&value),
            Self::Contribution => (0..=2500).contains(&value),
            _ => value == 1,
        }
    }
    pub fn cost(self) -> i64 {
        match self {
            Self::Ford | Self::Irrigation => 4,
            Self::Housing | Self::Granary | Self::Road | Self::SiteSurvey => 3,
            Self::Priority | Self::Labor(_) => 1,
            _ => 2,
        }
    }
}
#[derive(Debug, Clone, Serialize)]
pub struct Review {
    pub kind: Measure,
    pub started_q: u64,
    pub required: u64,
    pub work: u64,
}
#[derive(Debug, Clone, Serialize)]
pub struct Council {
    pub scope: &'static str,
    pub active: Option<Review>,
    pub completed: BTreeMap<Measure, u64>,
    pub labor_bps: [i64; 6],
    pub crop_share_bps: i64,
    pub priority: i64,
    pub office: i64,
    pub district: i64,
    pub assembly: i64,
    pub contribution_proposal_bps: i64,
    pub settlement_policy: i64,
    pub migration_policy: i64,
    pub civic_charter: i64,
    pub research: i64,
    pub knowledge: [u64; 3],
    pub assessment: CivicAssessment,
}
#[derive(Default, Debug, Clone, Serialize, PartialEq, Eq)]
pub struct CivicAssessment {
    pub cultivation_ready: bool,
    pub residential_ready: bool,
    pub exchange_ready: bool,
    pub policy_ready: bool,
    pub charter_ready: bool,
}
impl Default for Council {
    fn default() -> Self {
        Self {
            scope: "RESEARCH_PLANS_NOT_PHYSICAL_CONSTRUCTION",
            active: None,
            completed: BTreeMap::new(),
            labor_bps: [4400, 1600, 1200, 1400, 800, 600],
            crop_share_bps: 5000,
            priority: 0,
            office: 0,
            district: 0,
            assembly: 0,
            contribution_proposal_bps: 0,
            settlement_policy: 0,
            migration_policy: 0,
            civic_charter: 0,
            research: 0,
            knowledge: [0; 3],
            assessment: CivicAssessment::default(),
        }
    }
}

impl Council {
    /// Hold 100 bp per sector plus the slider target, apportion the balance by
    /// remaining previous weights. Largest remainders use ascending sector IDs.
    fn apportion(&mut self, sector: usize, target: i64) {
        let mut revised = [100; 6];
        revised[sector] = target;
        let mut balance = 10000 - target - 500;
        let mut weights = self.labor_bps.map(|n| n - 100);
        let mut active: Vec<usize> = (0..6).filter(|i| *i != sector).collect();
        loop {
            let mut denom: i64 = active.iter().map(|&i| weights[i]).sum();
            if denom == 0 {
                weights = [1; 6];
                denom = active.len() as i64;
            }
            // A second sector can exceed its 80% cap after a different slider drops.
            // Saturate first and redistribute the rest by the same deterministic rule.
            if let Some(&full) = active
                .iter()
                .find(|&&i| balance * weights[i] > 7900 * denom)
            {
                revised[full] = 8000;
                balance -= 7900;
                active.retain(|&i| i != full);
                continue;
            }
            let mut rest = Vec::new();
            let mut left = balance;
            for &i in &active {
                let numerator = balance * weights[i];
                let share = numerator / denom;
                revised[i] += share;
                left -= share;
                rest.push((std::cmp::Reverse(numerator % denom), i));
            }
            rest.sort_unstable();
            for (_, index) in rest.into_iter().take(left as usize) {
                revised[index] += 1;
            }
            break;
        }
        self.labor_bps = revised;
    }
    pub fn propose(&mut self, kind: Measure, value: i64, q: u64) -> Result<(), RejectReason> {
        if !kind.legal(value) {
            return Err(RejectReason::ValueOutOfBounds);
        }
        if let Some(required) = kind.work() {
            if self.active.is_some() {
                return Err(RejectReason::ProjectInProgress);
            }
            if self.completed.contains_key(&kind) {
                return Err(RejectReason::AlreadyReviewed);
            }
            if kind == Measure::Ford && !self.completed.contains_key(&Measure::Road) {
                return Err(RejectReason::RequiresRoadPlan);
            }
            if kind == Measure::SiteSurvey && !self.completed.contains_key(&Measure::Housing) {
                return Err(RejectReason::RequiresHousingPlan);
            }
            self.active = Some(Review {
                kind,
                started_q: q,
                work: 0,
                required,
            });
        } else {
            match kind {
                Measure::CropShare => self.crop_share_bps = value,
                Measure::Labor(i) => self.apportion(i as usize, value),
                Measure::Priority => self.priority = value,
                Measure::Office => self.office = value,
                Measure::District => self.district = value,
                Measure::Assembly => self.assembly = value,
                Measure::Contribution => self.contribution_proposal_bps = value,
                Measure::SettlementPolicy => self.settlement_policy = value,
                Measure::MigrationPolicy => self.migration_policy = value,
                Measure::Research => self.research = value,
                Measure::CivicCharter => self.civic_charter = value,
                _ => return Err(RejectReason::UnauthorizedAction),
            }
        }
        Ok(())
    }
    pub fn step(
        &mut self,
        q: u64,
        effort: &mut i64,
        connected: bool,
        administration: i64,
        autonomy: i64,
    ) -> Vec<String> {
        let mut events = vec![];
        if let Some(task) = &mut self.active
            && q > task.started_q
        {
            if *effort > 0 {
                // No work on the proposing tick. One real shadow point per review step.
                *effort -= 1;
                task.work += if self.priority == 2 && self.labor_bps[3] >= 1500 {
                    2
                } else {
                    1
                };
                if task.work >= task.required {
                    self.completed.insert(task.kind, q);
                    events.push(format!("ReviewComplete:{:?}", task.kind));
                    self.active = None;
                }
            } else {
                events.push("AwaitingGovernanceCapacity".into());
            }
        }
        if self.research > 0 {
            let points = &mut self.knowledge[(self.research - 1) as usize];
            let before = *points;
            *points = (*points
                + 1
                + u64::from(self.priority == 3)
                + u64::from(self.labor_bps[5] >= 1200))
            .min(100);
            if before < 24 && *points >= 24 {
                events.push(format!("ResearchMilestone:{}", self.research));
            }
        }
        let previous = self.assessment.clone();
        self.assessment = CivicAssessment {
            cultivation_ready: self.completed.contains_key(&Measure::Irrigation)
                && self.completed.contains_key(&Measure::Granary)
                && self.labor_bps[0] >= 4500
                && self.crop_share_bps >= 5500,
            residential_ready: self.completed.contains_key(&Measure::SiteSurvey)
                && self.settlement_policy == 1
                && self.migration_policy == 1,
            exchange_ready: self.completed.contains_key(&Measure::Ford) && connected,
            policy_ready: self.office > 0
                && self.district > 0
                && self.assembly > 0
                && self.contribution_proposal_bps <= 1500
                && (administration > 0 || autonomy > 0),
            charter_ready: self.civic_charter > 0 && self.assembly > 0 && self.knowledge[2] >= 24,
        };
        if previous != self.assessment {
            events.push("ReadinessChanged".into())
        }
        events
    }
}
