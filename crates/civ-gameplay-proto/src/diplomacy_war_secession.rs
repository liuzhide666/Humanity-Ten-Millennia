//! Multi-polity Diplomacy, Vic3 Diplomatic Plays, HoI4/EU4 Frontline War,
//! Multi-clause Peace Treaties, and Civ 6 Loyalty Pressure & Secession / Civil War.

use crate::events_epochs_civ::CivProgressState;
use crate::focus_tree_hoi4::{FocusBranch, FocusProgress};
use crate::market_vic3::PolityMarket;
use crate::politics_vic3::PolityPolitics;
use crate::v2_mechanics::{clamp_bps, mul_bps};
use crate::v3_stage1_types::Stage1State;
use civ_protocol::v2::BPS_SCALE;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum AiPersonality {
    Agrarian,
    Hegemonic,
    Mercantile,
    Scholarly,
    Nomadic,
    Maritime,
    Revolutionary,
}

impl AiPersonality {
    #[must_use]
    pub const fn preferred_focus_branch(self) -> FocusBranch {
        match self {
            Self::Agrarian => FocusBranch::Hydraulic,
            Self::Hegemonic => FocusBranch::Statecraft,
            Self::Mercantile | Self::Maritime => FocusBranch::Commerce,
            Self::Scholarly => FocusBranch::Industry,
            Self::Nomadic | Self::Revolutionary => FocusBranch::Military,
        }
    }

    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::Agrarian => "农本水利型",
            Self::Hegemonic => "法度霸权型",
            Self::Mercantile => "通商理财型",
            Self::Scholarly => "礼乐格物型",
            Self::Nomadic => "游牧铁骑型",
            Self::Maritime => "沧海航贸型",
            Self::Revolutionary => "义军叛藩型",
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct PolityState {
    pub id: u64,
    pub name_zh: String,
    pub color_hex: String,
    pub personality: AiPersonality,
    pub capital_node: u64,
    pub treasury: i64,
    pub legitimacy_bps: i64,
    pub unity_bps: i64,
    pub is_rebel: bool,
    pub origin_polity: Option<u64>,
    pub politics: PolityPolitics,
    pub market: PolityMarket,
    pub focus: FocusProgress,
    pub civ: CivProgressState,
    #[serde(default)]
    pub stage1: Stage1State,
    pub active_event_id: Option<String>,
    pub ai_enabled: bool,
}

impl PolityState {
    #[must_use]
    pub fn default_six() -> BTreeMap<u64, Self> {
        let specs: [(u64, &str, &str, AiPersonality, u64, i64); 6] = [
            (1, "西河盟邦", "#2f7d57", AiPersonality::Agrarian, 101, 420),
            (2, "中州王庭", "#b44332", AiPersonality::Hegemonic, 113, 480),
            (
                3,
                "东川商盟",
                "#c98a2c",
                AiPersonality::Mercantile,
                125,
                560,
            ),
            (4, "南江书院", "#3f6ea6", AiPersonality::Scholarly, 137, 440),
            (5, "北原铁骑", "#75528a", AiPersonality::Nomadic, 149, 360),
            (6, "沧海航城", "#2c8a99", AiPersonality::Maritime, 157, 520),
        ];
        let mut map = BTreeMap::new();
        for (id, name, color, personality, capital, treasury) in specs {
            map.insert(
                id,
                Self {
                    id,
                    name_zh: name.to_string(),
                    color_hex: color.to_string(),
                    personality,
                    capital_node: capital,
                    treasury,
                    legitimacy_bps: 6600,
                    unity_bps: 6400,
                    is_rebel: false,
                    origin_polity: None,
                    politics: PolityPolitics::default(),
                    market: PolityMarket::default(),
                    focus: FocusProgress::default(),
                    civ: CivProgressState::default(),
                    stage1: Stage1State::default(),
                    active_event_id: None,
                    ai_enabled: id != 1,
                },
            );
        }
        map
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum PlayDemand {
    CedeFrontier,
    ForceTribute,
    OpenMarket,
    LiberateSubject,
}

impl PlayDemand {
    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::CedeFrontier => "割让边邑",
            Self::ForceTribute => "强索岁币",
            Self::OpenMarket => "开放榷市",
            Self::LiberateSubject => "释放附庸",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum SwayOffer {
    CallAlly,
    OfferTribute,
    OfferCustomsUnion,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiplomaticPlay {
    pub id: u64,
    pub initiator: u64,
    pub target: u64,
    pub demand: PlayDemand,
    /// `0..=100`: `>= 100` breaks out into full war.
    pub escalation: u8,
    pub initiator_maneuvers: i64,
    pub target_maneuvers: i64,
    pub initiator_side: BTreeSet<u64>,
    pub target_side: BTreeSet<u64>,
    pub resolved: bool,
    pub resolution_note: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum WarPosture {
    Advance,
    Defend,
    Besiege,
}

impl WarPosture {
    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::Advance => "主动进攻",
            Self::Defend => "据险固守",
            Self::Besiege => "围城攻坚",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum PeaceTerms {
    WhitePeace,
    AnnexOccupied,
    WarReparations,
    OpenMarketPeace,
}

impl PeaceTerms {
    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::WhitePeace => "白和罢兵",
            Self::AnnexOccupied => "割让占领地",
            Self::WarReparations => "赔款纳贡",
            Self::OpenMarketPeace => "开市通商和约",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ActiveWar {
    pub id: u64,
    pub attackers: BTreeSet<u64>,
    pub defenders: BTreeSet<u64>,
    pub demand: PlayDemand,
    /// From attackers' perspective: `[-10000, +10000] bps` (100% = total attacker victory).
    pub warscore_bps: i64,
    pub attacker_exhaustion_bps: i64,
    pub defender_exhaustion_bps: i64,
    pub attacker_posture: WarPosture,
    pub defender_posture: WarPosture,
    pub contested_node: Option<u64>,
    pub siege_progress_bps: i64,
    pub quarters_elapsed: u32,
    pub total_casualties: i64,
}

/// Exact Civ 6 loyalty pressure delta in bps (`[-2000, +2000]`, i.e., `[-20, +20]` per quarter).
#[must_use]
pub fn compute_loyalty_delta_bps(
    domestic_pressure: i64,
    strongest_foreign_pressure: i64,
    garrison_troops: i64,
    unity_bps: i64,
    radicals_bps: i64,
) -> i64 {
    let dom = domestic_pressure.max(1);
    let foreign = strongest_foreign_pressure.max(0);
    let ratio_delta = if foreign > dom {
        let excess = ((i128::from(foreign - dom) * 1000) / i128::from(dom)) as i64;
        -excess.min(1800)
    } else {
        let lead = ((i128::from(dom - foreign) * 600) / i128::from(foreign.max(1))) as i64;
        lead.min(1200)
    };
    let garrison_bonus = if garrison_troops >= 15 {
        350
    } else if garrison_troops > 0 {
        150
    } else {
        0
    };
    let internal_mod = (unity_bps - 5000) / 10 - radicals_bps / 12;
    clamp_bps(ratio_delta + garrison_bonus + internal_mod, -2000, 2000)
}

#[derive(Clone, Copy, Debug)]
pub struct BattleCtx {
    pub att_troops: i64,
    pub def_troops: i64,
    pub att_org_bps: i64,
    pub def_org_bps: i64,
    pub fort_level: u8,
    pub river_crossing: bool,
    pub att_posture: WarPosture,
    pub def_posture: WarPosture,
}

/// Compute battle losses using HoI4-inspired org, combat width, terrain/fort defense, and supply.
/// Returns `(attacker_loss, defender_loss, att_org_drop, def_org_drop)`.
#[must_use]
pub fn resolve_battle_exchange(ctx: BattleCtx) -> (i64, i64, i64, i64) {
    if ctx.att_troops <= 0 || ctx.def_troops <= 0 {
        return (0, 0, 0, 0);
    }
    let width_cap = 45i64;
    let eff_att = ctx.att_troops.min(width_cap);
    let eff_def = ctx.def_troops.min(width_cap);
    let fort_mult = 10_000 + i64::from(ctx.fort_level) * 1800;
    let river_pen = if ctx.river_crossing { 8000 } else { 10_000 };
    let att_stance = match ctx.att_posture {
        WarPosture::Advance => 12_000,
        WarPosture::Besiege => 10_500,
        WarPosture::Defend => 7_500,
    };
    let def_stance = match ctx.def_posture {
        WarPosture::Defend => 12_200,
        WarPosture::Besiege => 9_500,
        WarPosture::Advance => 10_000,
    };
    let att_power = mul_bps(
        mul_bps(eff_att * 100, clamp_bps(ctx.att_org_bps, 1500, BPS_SCALE)),
        mul_bps(att_stance, river_pen),
    );
    let def_power = mul_bps(
        mul_bps(eff_def * 100, clamp_bps(ctx.def_org_bps, 1500, BPS_SCALE)),
        mul_bps(def_stance, fort_mult),
    );
    let def_loss = ((att_power / 1800).max(1)).min(ctx.def_troops);
    let att_loss = ((def_power / 1600).max(1)).min(ctx.att_troops);
    let att_org_drop = clamp_bps(500 + (def_loss * 120), 400, 3200);
    let def_org_drop = clamp_bps(500 + (att_loss * 120), 400, 3200);
    (att_loss, def_loss, att_org_drop, def_org_drop)
}

/// Evaluate whether AI accepts a peace treaty (`score >= 0`).
#[must_use]
pub fn ai_peace_acceptance(
    warscore_for_offerer_bps: i64,
    ai_exhaustion_bps: i64,
    terms: PeaceTerms,
) -> i64 {
    let demand_cost = match terms {
        PeaceTerms::WhitePeace => 0,
        PeaceTerms::OpenMarketPeace => 1800,
        PeaceTerms::WarReparations => 2600,
        PeaceTerms::AnnexOccupied => 4000,
    };
    warscore_for_offerer_bps + ai_exhaustion_bps / 2 - demand_cost
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn loyalty_drops_under_foreign_golden_pressure_and_high_radicals() {
        let delta = compute_loyalty_delta_bps(200, 600, 0, 3200, 6000);
        assert!(delta < -1000);
        let safe = compute_loyalty_delta_bps(600, 200, 25, 7500, 500);
        assert!(safe > 0);
    }

    #[test]
    fn battle_exchange_respects_forts_and_never_exceeds_troops() {
        let (a1, d1, _, _) = resolve_battle_exchange(BattleCtx {
            att_troops: 30,
            def_troops: 30,
            att_org_bps: 9000,
            def_org_bps: 9000,
            fort_level: 0,
            river_crossing: false,
            att_posture: WarPosture::Advance,
            def_posture: WarPosture::Defend,
        });
        let (a2, d2, _, _) = resolve_battle_exchange(BattleCtx {
            att_troops: 30,
            def_troops: 30,
            att_org_bps: 9000,
            def_org_bps: 9000,
            fort_level: 2,
            river_crossing: true,
            att_posture: WarPosture::Advance,
            def_posture: WarPosture::Defend,
        });
        assert!(a1 <= 30 && d1 <= 30 && a2 <= 30 && d2 <= 30);
        assert!(a2 >= a1);
        assert!(d2 <= d1);
    }
}
