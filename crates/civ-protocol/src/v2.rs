//! HTM-MILLENNIA-V2.0 protocol types: rulesets, manual step granularity,
//! ten-epoch timeline (6000 BCE - 2000 CE), strategic goods, biomes, and
//! V2 world configuration.

use crate::Checked;
use serde::{Deserialize, Serialize};

pub const V2_PROTOCOL_VERSION: &str = "HTM-MILLENNIA-V2.0";
pub const DEFAULT_MAP_SETTLEMENTS: usize = 64;
pub const MAX_QUARTER_INDEX: u64 = 40_000;
pub const START_YEAR: i32 = -6_000;
pub const CHECKPOINT_INTERVAL_QUARTERS: u64 = 400;
pub const BPS_SCALE: i64 = 10_000;

/// Simulation ruleset selector.
/// `FrozenV251` preserves exact QA1 / V2.5.1 regression parity;
/// `MillenniaV20` enables dual-mode stepping and full causal grand strategy.
#[derive(
    Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize,
)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum Ruleset {
    #[default]
    FrozenV251,
    MillenniaV20,
}

/// Player-selectable advancement granularity over the unified `quarter_index` clock.
#[derive(
    Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize,
)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum StepGranularity {
    #[default]
    Quarter,
    Year,
    FiveYears,
    Decade,
}

impl StepGranularity {
    #[must_use]
    pub const fn quarters(self) -> u64 {
        match self {
            Self::Quarter => 1,
            Self::Year => 4,
            Self::FiveYears => 20,
            Self::Decade => 40,
        }
    }

    #[must_use]
    pub const fn as_id(self) -> u8 {
        match self {
            Self::Quarter => 0,
            Self::Year => 1,
            Self::FiveYears => 2,
            Self::Decade => 3,
        }
    }

    #[must_use]
    pub const fn from_id(id: u8) -> Option<Self> {
        match id {
            0 => Some(Self::Quarter),
            1 => Some(Self::Year),
            2 => Some(Self::FiveYears),
            3 => Some(Self::Decade),
            _ => None,
        }
    }

    /// Next quarter index aligned to spring (`q % 4 == 0`) when transitioning
    /// from mid-year into annual/multi-year mode.
    #[must_use]
    pub const fn align_quarter(self, current_quarter: u64) -> u64 {
        match self {
            Self::Quarter => current_quarter,
            Self::Year | Self::FiveYears | Self::Decade => {
                let rem = current_quarter % 4;
                if rem == 0 {
                    current_quarter
                } else {
                    current_quarter + (4 - rem)
                }
            }
        }
    }

    #[must_use]
    pub const fn label_zh(self) -> &'static str {
        match self {
            Self::Quarter => "逐季 (0.25年)",
            Self::Year => "按年 (1年)",
            Self::FiveYears => "五年巡航",
            Self::Decade => "十年巡航",
        }
    }
}

/// Ten continuous non-resetting epochs covering 6000 BCE - 2000 CE.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum EpochId {
    E01NeolithicDawn,
    E02PotterySettlement,
    E03RiverCouncilHydraulic,
    E04BronzeOathCities,
    E05PolityCodesRites,
    E06IronAxialSchools,
    E07ClassicalEmpireSilk,
    E08FeudalManorMaritime,
    E09AgeOfSailEarlyModern,
    E10IndustrialModern,
}

impl EpochId {
    pub const ALL: [Self; 10] = [
        Self::E01NeolithicDawn,
        Self::E02PotterySettlement,
        Self::E03RiverCouncilHydraulic,
        Self::E04BronzeOathCities,
        Self::E05PolityCodesRites,
        Self::E06IronAxialSchools,
        Self::E07ClassicalEmpireSilk,
        Self::E08FeudalManorMaritime,
        Self::E09AgeOfSailEarlyModern,
        Self::E10IndustrialModern,
    ];

    #[must_use]
    pub const fn index(self) -> usize {
        match self {
            Self::E01NeolithicDawn => 0,
            Self::E02PotterySettlement => 1,
            Self::E03RiverCouncilHydraulic => 2,
            Self::E04BronzeOathCities => 3,
            Self::E05PolityCodesRites => 4,
            Self::E06IronAxialSchools => 5,
            Self::E07ClassicalEmpireSilk => 6,
            Self::E08FeudalManorMaritime => 7,
            Self::E09AgeOfSailEarlyModern => 8,
            Self::E10IndustrialModern => 9,
        }
    }

    #[must_use]
    pub const fn start_year(self) -> i32 {
        match self {
            Self::E01NeolithicDawn => -6000,
            Self::E02PotterySettlement => -5000,
            Self::E03RiverCouncilHydraulic => -4500,
            Self::E04BronzeOathCities => -3200,
            Self::E05PolityCodesRites => -1800,
            Self::E06IronAxialSchools => -1100,
            Self::E07ClassicalEmpireSilk => -200,
            Self::E08FeudalManorMaritime => 600,
            Self::E09AgeOfSailEarlyModern => 1450,
            Self::E10IndustrialModern => 1780,
        }
    }

    #[must_use]
    pub const fn end_year(self) -> i32 {
        match self {
            Self::E01NeolithicDawn => -5000,
            Self::E02PotterySettlement => -4500,
            Self::E03RiverCouncilHydraulic => -3200,
            Self::E04BronzeOathCities => -1800,
            Self::E05PolityCodesRites => -1100,
            Self::E06IronAxialSchools => -200,
            Self::E07ClassicalEmpireSilk => 600,
            Self::E08FeudalManorMaritime => 1450,
            Self::E09AgeOfSailEarlyModern => 1780,
            Self::E10IndustrialModern => 2000,
        }
    }

    #[must_use]
    pub const fn title_zh(self) -> &'static str {
        match self {
            Self::E01NeolithicDawn => "新石器黎明",
            Self::E02PotterySettlement => "陶作与定居潮",
            Self::E03RiverCouncilHydraulic => "大河公议与水工",
            Self::E04BronzeOathCities => "青铜与盟誓城邑",
            Self::E05PolityCodesRites => "邦国法典与礼乐",
            Self::E06IronAxialSchools => "铁器与轴心百家",
            Self::E07ClassicalEmpireSilk => "古典帝国与丝路",
            Self::E08FeudalManorMaritime => "封建庄园与海陆网",
            Self::E09AgeOfSailEarlyModern => "大航海与早期近代",
            Self::E10IndustrialModern => "工业革命与现代纪元",
        }
    }

    #[must_use]
    pub const fn audio_slot(self) -> &'static str {
        match self {
            Self::E01NeolithicDawn => "e01_neolithic",
            Self::E02PotterySettlement => "e02_pottery",
            Self::E03RiverCouncilHydraulic => "e03_hydraulic",
            Self::E04BronzeOathCities => "e04_bronze",
            Self::E05PolityCodesRites => "e05_polity_codes",
            Self::E06IronAxialSchools => "e06_iron_axial",
            Self::E07ClassicalEmpireSilk => "e07_classical_silk",
            Self::E08FeudalManorMaritime => "e08_feudal_maritime",
            Self::E09AgeOfSailEarlyModern => "e09_age_of_sail",
            Self::E10IndustrialModern => "e10_industrial",
        }
    }

    #[must_use]
    pub const fn from_year(year: i32) -> Self {
        match year {
            ..=-5001 => Self::E01NeolithicDawn,
            -5000..=-4501 => Self::E02PotterySettlement,
            -4500..=-3201 => Self::E03RiverCouncilHydraulic,
            -3200..=-1801 => Self::E04BronzeOathCities,
            -1800..=-1101 => Self::E05PolityCodesRites,
            -1100..=-201 => Self::E06IronAxialSchools,
            -200..=599 => Self::E07ClassicalEmpireSilk,
            600..=1449 => Self::E08FeudalManorMaritime,
            1450..=1779 => Self::E09AgeOfSailEarlyModern,
            1780.. => Self::E10IndustrialModern,
        }
    }
}

/// Eight generational strategic goods (M-036).
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum StrategicGood {
    Grain,
    Timber,
    StoneClay,
    Copper,
    Tin,
    Iron,
    Coal,
    Oil,
}

impl StrategicGood {
    pub const ALL: [Self; 8] = [
        Self::Grain,
        Self::Timber,
        Self::StoneClay,
        Self::Copper,
        Self::Tin,
        Self::Iron,
        Self::Coal,
        Self::Oil,
    ];
}

/// Ten terrain/biome kinds across the 64-node continent.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum BiomeKind {
    RiverBend,
    AlluvialFan,
    LoessTerrace,
    MarshEdge,
    Foothills,
    HighlandSteppe,
    DenseForest,
    CoastalDelta,
    IslandArc,
    MountainPass,
}

impl BiomeKind {
    #[must_use]
    pub const fn audio_biome(self) -> &'static str {
        match self {
            Self::RiverBend | Self::AlluvialFan | Self::MarshEdge => "amb_river",
            Self::LoessTerrace | Self::Foothills | Self::MountainPass => "amb_wind",
            Self::DenseForest => "amb_forest",
            Self::HighlandSteppe => "amb_steppe",
            Self::CoastalDelta | Self::IslandArc => "amb_coast",
        }
    }
}

/// V2.0 world configuration envelope.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct V2WorldConfig {
    pub protocol: String,
    pub ruleset: Ruleset,
    pub settlement_count: usize,
    pub default_granularity: StepGranularity,
    pub allow_manual_granularity_switch: bool,
    pub max_quarter_index: u64,
    pub start_year: i32,
}

impl Default for V2WorldConfig {
    fn default() -> Self {
        Self {
            protocol: V2_PROTOCOL_VERSION.to_string(),
            ruleset: Ruleset::MillenniaV20,
            settlement_count: DEFAULT_MAP_SETTLEMENTS,
            default_granularity: StepGranularity::Quarter,
            allow_manual_granularity_switch: true,
            max_quarter_index: MAX_QUARTER_INDEX,
            start_year: START_YEAR,
        }
    }
}

impl V2WorldConfig {
    pub fn validate(&self) -> Checked<()> {
        if self.protocol != V2_PROTOCOL_VERSION {
            return Err(format!("unsupported V2 protocol: {}", self.protocol));
        }
        if !(6..=128).contains(&self.settlement_count) {
            return Err(format!(
                "settlement_count {} out of bounds [6, 128]",
                self.settlement_count
            ));
        }
        if self.max_quarter_index == 0 || self.max_quarter_index > MAX_QUARTER_INDEX {
            return Err(format!(
                "max_quarter_index {} out of bounds [1, {}]",
                self.max_quarter_index, MAX_QUARTER_INDEX
            ));
        }
        Ok(())
    }
}

/// Convert unified `quarter_index` to `(signed_year, season_index 0..=3)`.
/// Year 0 does not exist historically; `-1` (1 BCE) is followed by `1` (1 CE).
#[must_use]
pub const fn calendar_year_season(quarter_index: u64) -> (i32, usize) {
    let raw_year = START_YEAR + (quarter_index / 4) as i32;
    let year = if raw_year >= 0 {
        raw_year + 1
    } else {
        raw_year
    };
    let season = (quarter_index % 4) as usize;
    (year, season)
}

/// Format calendar label matching `time_scale_control.gd`.
#[must_use]
pub fn format_calendar_zh(quarter_index: u64, granularity: StepGranularity) -> String {
    let (year, season) = calendar_year_season(quarter_index);
    let era_year = if year < 0 {
        format!("公元前 {} 年", year.unsigned_abs())
    } else {
        format!("公元 {} 年", year)
    };
    match granularity {
        StepGranularity::Quarter => {
            let s = ["春", "夏", "秋", "冬"][season];
            format!("{era_year} · {s}")
        }
        StepGranularity::Year | StepGranularity::FiveYears | StepGranularity::Decade => {
            format!("{era_year} · 岁次")
        }
    }
}

/// Extended command types for `PLAYER-COMMAND-PROTOCOL-V2`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum CommandTypeV2 {
    SetReserveTarget,
    SetLaborAlloc,
    SwitchProductionMethod,
    QueueConstruction,
    HaltConstruction,
    UpgradeInfrastructure,
    SetTradeCompact,
    SetDiplomacyAction,
    ProposeLaw,
    GrantEstatePrivilege,
    SwitchResearch,
    AdvanceEpoch,
    SetTheaterPosture,
    MobilizeOrDemobilize,
    ChooseSituationPath,
    SetDelegation,
    TakeoverNow,
    CreateBranchAnchor,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_config_and_constants_valid() {
        let cfg = V2WorldConfig::default();
        assert_eq!(cfg.settlement_count, 64);
        assert_eq!(cfg.ruleset, Ruleset::MillenniaV20);
        assert!(cfg.allow_manual_granularity_switch);
        assert_eq!(cfg.max_quarter_index, 40_000);
        assert!(cfg.validate().is_ok());
    }

    #[test]
    fn calendar_formatting_handles_bce_ce_and_granularity() {
        assert_eq!(
            format_calendar_zh(0, StepGranularity::Quarter),
            "公元前 6000 年 · 春"
        );
        assert_eq!(
            format_calendar_zh(3, StepGranularity::Quarter),
            "公元前 6000 年 · 冬"
        );
        assert_eq!(
            format_calendar_zh(4, StepGranularity::Year),
            "公元前 5999 年 · 岁次"
        );
        assert_eq!(
            format_calendar_zh(23_999, StepGranularity::Quarter),
            "公元前 1 年 · 冬"
        );
        // Quarter 24000 == year 0 raw -> 公元 1 年
        assert_eq!(
            format_calendar_zh(24_000, StepGranularity::Quarter),
            "公元 1 年 · 春"
        );
        assert_eq!(
            format_calendar_zh(31_996, StepGranularity::Decade),
            "公元 2000 年 · 岁次"
        );
    }

    #[test]
    fn step_granularity_alignment_and_roundtrip() {
        for g in [
            StepGranularity::Quarter,
            StepGranularity::Year,
            StepGranularity::FiveYears,
            StepGranularity::Decade,
        ] {
            assert_eq!(StepGranularity::from_id(g.as_id()), Some(g));
        }
        assert_eq!(StepGranularity::Quarter.align_quarter(5), 5);
        assert_eq!(StepGranularity::Year.align_quarter(4), 4);
        assert_eq!(StepGranularity::Year.align_quarter(5), 8);
        assert_eq!(StepGranularity::FiveYears.align_quarter(7), 8);
        assert_eq!(StepGranularity::Decade.align_quarter(1), 4);
    }

    #[test]
    fn epoch_timeline_covers_ten_millennia_contiguously() {
        assert_eq!(EpochId::ALL.len(), 10);
        assert_eq!(EpochId::ALL[0].start_year(), -6000);
        assert_eq!(EpochId::ALL[9].end_year(), 2000);
        for pair in EpochId::ALL.windows(2) {
            assert_eq!(pair[0].end_year(), pair[1].start_year());
        }
        assert_eq!(EpochId::from_year(-6000), EpochId::E01NeolithicDawn);
        assert_eq!(EpochId::from_year(-5000), EpochId::E02PotterySettlement);
        assert_eq!(EpochId::from_year(1999), EpochId::E10IndustrialModern);
    }
}
