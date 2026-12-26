//! Hearts of Iron 4-style National Focus / Decision Tree DAG.
//!
//! 35 Chinese-named focuses across 5 branches × 7 tiers with real prerequisites,
//! mutually exclusive choices, multi-quarter durations, causal rewards, and AI weights.

use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum FocusBranch {
    Hydraulic,
    Industry,
    Statecraft,
    Commerce,
    Military,
}

impl FocusBranch {
    pub const ALL: [Self; 5] = [
        Self::Hydraulic,
        Self::Industry,
        Self::Statecraft,
        Self::Commerce,
        Self::Military,
    ];

    #[must_use]
    pub const fn name_zh(self) -> &'static str {
        match self {
            Self::Hydraulic => "农本水工",
            Self::Industry => "百工格物",
            Self::Statecraft => "法度集权",
            Self::Commerce => "商海远交",
            Self::Military => "强兵拓疆",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct FocusReward {
    pub grain_t: i64,
    pub treasury: i64,
    pub legitimacy_bps: i64,
    pub unity_bps: i64,
    pub era_score: i64,
    pub mapi_bps: i64,
    pub army_org_bps: i64,
    pub canal_capital: bool,
    pub upgrade_roads: bool,
    pub fort_frontier: bool,
    pub timber: i64,
    pub iron: i64,
    pub coal: i64,
}

#[derive(Clone, Copy, Debug)]
pub struct FocusDef {
    pub id: &'static str,
    pub title_zh: &'static str,
    pub desc_zh: &'static str,
    pub branch: FocusBranch,
    pub tier: u8,
    pub duration_q: u8,
    pub prereq: &'static [&'static str],
    pub mutually_exclusive: Option<&'static str>,
    pub reward: FocusReward,
}

const fn base_reward() -> FocusReward {
    FocusReward {
        grain_t: 0,
        treasury: 0,
        legitimacy_bps: 0,
        unity_bps: 0,
        era_score: 4,
        mapi_bps: 0,
        army_org_bps: 0,
        canal_capital: false,
        upgrade_roads: false,
        fort_frontier: false,
        timber: 0,
        iron: 0,
        coal: 0,
    }
}

pub const FOCUS_DEFS: [FocusDef; 35] = [
    // Branch 0: Hydraulic & Agrarian
    FocusDef {
        id: "HYD_1_DIKE",
        title_zh: "大河筑堤",
        desc_zh: "沿主河道夯筑防汛堤岸，稳固核心聚落耕作。",
        branch: FocusBranch::Hydraulic,
        tier: 0,
        duration_q: 4,
        prereq: &[],
        mutually_exclusive: None,
        reward: FocusReward {
            grain_t: 12,
            legitimacy_bps: 250,
            ..base_reward()
        },
    },
    FocusDef {
        id: "HYD_2_CANAL",
        title_zh: "广开渠网",
        desc_zh: "兴修干支灌溉渠系，首都与核心节点即刻受益。",
        branch: FocusBranch::Hydraulic,
        tier: 1,
        duration_q: 5,
        prereq: &["HYD_1_DIKE"],
        mutually_exclusive: Some("HYD_2_TERRACE"),
        reward: FocusReward {
            grain_t: 18,
            canal_capital: true,
            era_score: 8,
            ..base_reward()
        },
    },
    FocusDef {
        id: "HYD_2_TERRACE",
        title_zh: "梯田垦荒",
        desc_zh: "向丘陵台地开垦旱作梯田，避开低洼洪涝风险。",
        branch: FocusBranch::Hydraulic,
        tier: 1,
        duration_q: 5,
        prereq: &["HYD_1_DIKE"],
        mutually_exclusive: Some("HYD_2_CANAL"),
        reward: FocusReward {
            grain_t: 22,
            timber: 60,
            era_score: 8,
            ..base_reward()
        },
    },
    FocusDef {
        id: "HYD_3_POTTERY",
        title_zh: "陶窑贮粮",
        desc_zh: "普及密闭陶瓮贮谷，大幅降低仓内霉变损耗。",
        branch: FocusBranch::Hydraulic,
        tier: 2,
        duration_q: 4,
        prereq: &["HYD_1_DIKE"],
        mutually_exclusive: None,
        reward: FocusReward {
            grain_t: 16,
            unity_bps: 200,
            ..base_reward()
        },
    },
    FocusDef {
        id: "HYD_4_ROTATION",
        title_zh: "轮作复肥",
        desc_zh: "推行冬歇与豆谷轮作，减缓长期连作地力衰退。",
        branch: FocusBranch::Hydraulic,
        tier: 3,
        duration_q: 6,
        prereq: &["HYD_3_POTTERY"],
        mutually_exclusive: None,
        reward: FocusReward {
            grain_t: 26,
            era_score: 6,
            ..base_reward()
        },
    },
    FocusDef {
        id: "HYD_5_GRANARY",
        title_zh: "常平官仓",
        desc_zh: "设立跨流域官仓调剂体系，丰储荒赈稳定民心。",
        branch: FocusBranch::Hydraulic,
        tier: 4,
        duration_q: 6,
        prereq: &["HYD_4_ROTATION"],
        mutually_exclusive: None,
        reward: FocusReward {
            grain_t: 35,
            unity_bps: 450,
            legitimacy_bps: 300,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "HYD_6_MILLENNIA",
        title_zh: "万年丰稔",
        desc_zh: "建成贯穿大河的水工总枢，铸就千年农本基石。",
        branch: FocusBranch::Hydraulic,
        tier: 5,
        duration_q: 8,
        prereq: &["HYD_5_GRANARY"],
        mutually_exclusive: None,
        reward: FocusReward {
            grain_t: 60,
            legitimacy_bps: 600,
            unity_bps: 500,
            era_score: 18,
            ..base_reward()
        },
    },
    // Branch 1: Industry & Science
    FocusDef {
        id: "IND_1_COPPER",
        title_zh: "窑火冶铜",
        desc_zh: "勘探浅层铜矿并建设初级竖炉。",
        branch: FocusBranch::Industry,
        tier: 0,
        duration_q: 4,
        prereq: &[],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 180,
            timber: 40,
            ..base_reward()
        },
    },
    FocusDef {
        id: "IND_2_BRONZE",
        title_zh: "青铜铸器",
        desc_zh: "铜锡合铸礼器与农兵器具，开启青铜文明。",
        branch: FocusBranch::Industry,
        tier: 1,
        duration_q: 5,
        prereq: &["IND_1_COPPER"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 240,
            army_org_bps: 400,
            era_score: 9,
            ..base_reward()
        },
    },
    FocusDef {
        id: "IND_3_IRON",
        title_zh: "铁器普及",
        desc_zh: "高炉炼铁大幅提升深耕效率与兵甲品质。",
        branch: FocusBranch::Industry,
        tier: 2,
        duration_q: 6,
        prereq: &["IND_2_BRONZE"],
        mutually_exclusive: Some("IND_3_GUILD"),
        reward: FocusReward {
            iron: 120,
            army_org_bps: 500,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "IND_3_GUILD",
        title_zh: "百工行会",
        desc_zh: "鼓励民间手工作坊结社分工，提升市场活力。",
        branch: FocusBranch::Industry,
        tier: 2,
        duration_q: 6,
        prereq: &["IND_2_BRONZE"],
        mutually_exclusive: Some("IND_3_IRON"),
        reward: FocusReward {
            treasury: 380,
            mapi_bps: 450,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "IND_4_WATERMILL",
        title_zh: "水力锻机",
        desc_zh: "以水轮驱动锻锤与鼓风，产能成倍跃升。",
        branch: FocusBranch::Industry,
        tier: 3,
        duration_q: 6,
        prereq: &["IND_2_BRONZE"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 420,
            iron: 90,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "IND_5_COAL",
        title_zh: "煤炭炼焦",
        desc_zh: "开发深井煤矿替代木炭，突破古代能源上限。",
        branch: FocusBranch::Industry,
        tier: 4,
        duration_q: 7,
        prereq: &["IND_4_WATERMILL"],
        mutually_exclusive: None,
        reward: FocusReward {
            coal: 160,
            iron: 110,
            era_score: 12,
            ..base_reward()
        },
    },
    FocusDef {
        id: "IND_6_STEAM",
        title_zh: "蒸汽工场",
        desc_zh: "动力机械化席卷全境，迈入现代工业纪元。",
        branch: FocusBranch::Industry,
        tier: 5,
        duration_q: 8,
        prereq: &["IND_5_COAL"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 800,
            coal: 200,
            mapi_bps: 600,
            era_score: 20,
            ..base_reward()
        },
    },
    // Branch 2: Statecraft & Law
    FocusDef {
        id: "STA_1_COUNCIL",
        title_zh: "乡里公议",
        desc_zh: "凝聚氏族与聚落长老共识，奠定合法性基础。",
        branch: FocusBranch::Statecraft,
        tier: 0,
        duration_q: 4,
        prereq: &[],
        mutually_exclusive: None,
        reward: FocusReward {
            legitimacy_bps: 500,
            unity_bps: 350,
            ..base_reward()
        },
    },
    FocusDef {
        id: "STA_2_CENTRAL",
        title_zh: "郡县设官",
        desc_zh: "打破世袭封邑，由朝廷直接派驻流官收税。",
        branch: FocusBranch::Statecraft,
        tier: 1,
        duration_q: 6,
        prereq: &["STA_1_COUNCIL"],
        mutually_exclusive: Some("STA_2_FEUDAL"),
        reward: FocusReward {
            legitimacy_bps: 450,
            unity_bps: 500,
            upgrade_roads: true,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "STA_2_FEUDAL",
        title_zh: "封建盟誓",
        desc_zh: "以分封爵土换取地方豪族效忠与边防协同。",
        branch: FocusBranch::Statecraft,
        tier: 1,
        duration_q: 6,
        prereq: &["STA_1_COUNCIL"],
        mutually_exclusive: Some("STA_2_CENTRAL"),
        reward: FocusReward {
            unity_bps: 650,
            army_org_bps: 350,
            treasury: 200,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "STA_3_CODE",
        title_zh: "成文法典",
        desc_zh: "颁布铭文律典，明晰田契赋税与刑赏标准。",
        branch: FocusBranch::Statecraft,
        tier: 2,
        duration_q: 5,
        prereq: &["STA_1_COUNCIL"],
        mutually_exclusive: None,
        reward: FocusReward {
            legitimacy_bps: 600,
            unity_bps: 400,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "STA_4_POST",
        title_zh: "驿传邮路",
        desc_zh: "全境修筑驰道驿站，缩短中央政令与军报延时。",
        branch: FocusBranch::Statecraft,
        tier: 3,
        duration_q: 6,
        prereq: &["STA_3_CODE"],
        mutually_exclusive: None,
        reward: FocusReward {
            upgrade_roads: true,
            mapi_bps: 400,
            era_score: 8,
            ..base_reward()
        },
    },
    FocusDef {
        id: "STA_5_EXAMS",
        title_zh: "科举抡才",
        desc_zh: "以经义策论选拔寒门官僚，削弱门阀垄断。",
        branch: FocusBranch::Statecraft,
        tier: 4,
        duration_q: 6,
        prereq: &["STA_4_POST"],
        mutually_exclusive: None,
        reward: FocusReward {
            legitimacy_bps: 700,
            treasury: 320,
            era_score: 12,
            ..base_reward()
        },
    },
    FocusDef {
        id: "STA_6_CHARTER",
        title_zh: "立宪新政",
        desc_zh: "确立宪制框架平衡五大阶层，大幅遏制激进动荡。",
        branch: FocusBranch::Statecraft,
        tier: 5,
        duration_q: 8,
        prereq: &["STA_5_EXAMS"],
        mutually_exclusive: None,
        reward: FocusReward {
            legitimacy_bps: 1000,
            unity_bps: 900,
            era_score: 20,
            ..base_reward()
        },
    },
    // Branch 3: Commerce & Diplomacy
    FocusDef {
        id: "COM_1_MARKET",
        title_zh: "互市榷场",
        desc_zh: "开设边境定期集市，平抑稀缺物资价格。",
        branch: FocusBranch::Commerce,
        tier: 0,
        duration_q: 4,
        prereq: &[],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 240,
            mapi_bps: 350,
            ..base_reward()
        },
    },
    FocusDef {
        id: "COM_2_RIVERTRADE",
        title_zh: "河运漕纲",
        desc_zh: "统筹舟楫漕运，显著降低大宗物资转运损耗。",
        branch: FocusBranch::Commerce,
        tier: 1,
        duration_q: 5,
        prereq: &["COM_1_MARKET"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 320,
            grain_t: 15,
            mapi_bps: 400,
            era_score: 8,
            ..base_reward()
        },
    },
    FocusDef {
        id: "COM_3_ENVOYS",
        title_zh: "义赈邦交",
        desc_zh: "建立常设使节体系，以信义与救灾笼络诸邦。",
        branch: FocusBranch::Commerce,
        tier: 2,
        duration_q: 5,
        prereq: &["COM_2_RIVERTRADE"],
        mutually_exclusive: Some("COM_3_MERCANTILE"),
        reward: FocusReward {
            legitimacy_bps: 400,
            unity_bps: 300,
            treasury: 200,
            era_score: 9,
            ..base_reward()
        },
    },
    FocusDef {
        id: "COM_3_MERCANTILE",
        title_zh: "通商惠工",
        desc_zh: "减免商队厘金，依托价格信号驱动全国市场。",
        branch: FocusBranch::Commerce,
        tier: 2,
        duration_q: 5,
        prereq: &["COM_2_RIVERTRADE"],
        mutually_exclusive: Some("COM_3_ENVOYS"),
        reward: FocusReward {
            treasury: 480,
            mapi_bps: 600,
            era_score: 9,
            ..base_reward()
        },
    },
    FocusDef {
        id: "COM_4_UNION",
        title_zh: "关税同盟",
        desc_zh: "以货币与度量衡统一吸引邻邦融入共同市场。",
        branch: FocusBranch::Commerce,
        tier: 3,
        duration_q: 6,
        prereq: &["COM_2_RIVERTRADE"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 520,
            mapi_bps: 500,
            era_score: 12,
            ..base_reward()
        },
    },
    FocusDef {
        id: "COM_5_FLEET",
        title_zh: "远洋船政",
        desc_zh: "打造海船与三角洲深水港，连接海上贸易网。",
        branch: FocusBranch::Commerce,
        tier: 4,
        duration_q: 7,
        prereq: &["COM_4_UNION"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 680,
            timber: 80,
            era_score: 14,
            ..base_reward()
        },
    },
    FocusDef {
        id: "COM_6_HEGEMON",
        title_zh: "万国通好",
        desc_zh: "铸就大陆与海洋贸易总枢纽，尽揽四海财富。",
        branch: FocusBranch::Commerce,
        tier: 5,
        duration_q: 8,
        prereq: &["COM_5_FLEET"],
        mutually_exclusive: None,
        reward: FocusReward {
            treasury: 1200,
            legitimacy_bps: 500,
            mapi_bps: 700,
            era_score: 22,
            ..base_reward()
        },
    },
    // Branch 4: Military & Expansion
    FocusDef {
        id: "MIL_1_MILITIA",
        title_zh: "民兵戍守",
        desc_zh: "建立农闲演武与乡里烽燧，稳固边境警戒。",
        branch: FocusBranch::Military,
        tier: 0,
        duration_q: 4,
        prereq: &[],
        mutually_exclusive: None,
        reward: FocusReward {
            army_org_bps: 350,
            fort_frontier: true,
            ..base_reward()
        },
    },
    FocusDef {
        id: "MIL_2_STANDING",
        title_zh: "常备军制",
        desc_zh: "编练脱产职业军团，全面提升组织度与士气。",
        branch: FocusBranch::Military,
        tier: 1,
        duration_q: 5,
        prereq: &["MIL_1_MILITIA"],
        mutually_exclusive: Some("MIL_2_LEVY"),
        reward: FocusReward {
            army_org_bps: 700,
            iron: 50,
            era_score: 9,
            ..base_reward()
        },
    },
    FocusDef {
        id: "MIL_2_LEVY",
        title_zh: "全民皆兵",
        desc_zh: "扩大征召人口基数并加强边境坞堡守御。",
        branch: FocusBranch::Military,
        tier: 1,
        duration_q: 5,
        prereq: &["MIL_1_MILITIA"],
        mutually_exclusive: Some("MIL_2_STANDING"),
        reward: FocusReward {
            fort_frontier: true,
            unity_bps: 400,
            grain_t: 14,
            era_score: 9,
            ..base_reward()
        },
    },
    FocusDef {
        id: "MIL_3_FORTS",
        title_zh: "边塞筑堡",
        desc_zh: "在要隘山口构筑石城关隘，大幅削弱敌军攻势。",
        branch: FocusBranch::Military,
        tier: 2,
        duration_q: 5,
        prereq: &["MIL_1_MILITIA"],
        mutually_exclusive: None,
        reward: FocusReward {
            fort_frontier: true,
            unity_bps: 250,
            era_score: 8,
            ..base_reward()
        },
    },
    FocusDef {
        id: "MIL_4_ORDNANCE",
        title_zh: "军械统制",
        desc_zh: "统一弓弩与铁甲规格，压低战时装备缺口。",
        branch: FocusBranch::Military,
        tier: 3,
        duration_q: 6,
        prereq: &["MIL_3_FORTS"],
        mutually_exclusive: None,
        reward: FocusReward {
            iron: 100,
            army_org_bps: 600,
            era_score: 10,
            ..base_reward()
        },
    },
    FocusDef {
        id: "MIL_5_LOGISTICS",
        title_zh: "后勤辎重",
        desc_zh: "设立专职转运司与随军粮道，支撑远征围城。",
        branch: FocusBranch::Military,
        tier: 4,
        duration_q: 6,
        prereq: &["MIL_4_ORDNANCE"],
        mutually_exclusive: None,
        reward: FocusReward {
            upgrade_roads: true,
            army_org_bps: 650,
            era_score: 12,
            ..base_reward()
        },
    },
    FocusDef {
        id: "MIL_6_IMPERIUM",
        title_zh: "霸业宏图",
        desc_zh: "统合大陆诸路兵马，奠定万邦来朝的军事威慑。",
        branch: FocusBranch::Military,
        tier: 5,
        duration_q: 8,
        prereq: &["MIL_5_LOGISTICS"],
        mutually_exclusive: None,
        reward: FocusReward {
            army_org_bps: 1000,
            legitimacy_bps: 600,
            era_score: 22,
            ..base_reward()
        },
    },
];

#[must_use]
pub fn find_focus(id: &str) -> Option<&'static FocusDef> {
    FOCUS_DEFS.iter().find(|d| d.id == id)
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct FocusProgress {
    pub completed: BTreeSet<String>,
    pub active_id: Option<String>,
    pub elapsed_q: u8,
    pub total_q: u8,
}

impl FocusProgress {
    /// Returns `Ok(())` if `focus_id` can be started right now.
    pub fn can_start(&self, focus_id: &str) -> Result<&'static FocusDef, String> {
        let def = find_focus(focus_id).ok_or_else(|| format!("unknown focus {focus_id}"))?;
        if self.completed.contains(focus_id) {
            return Err("focus already completed".to_string());
        }
        if self.active_id.is_some() {
            return Err("another focus is already active".to_string());
        }
        if let Some(excl) = def.mutually_exclusive
            && self.completed.contains(excl)
        {
            return Err(format!("mutually exclusive with completed focus {excl}"));
        }
        for req in def.prereq {
            if !self.completed.contains(*req) {
                return Err(format!("missing prerequisite focus {req}"));
            }
        }
        Ok(def)
    }

    pub fn start(&mut self, focus_id: &str) -> Result<&'static FocusDef, String> {
        let def = self.can_start(focus_id)?;
        self.active_id = Some(focus_id.to_string());
        self.elapsed_q = 0;
        self.total_q = def.duration_q;
        Ok(def)
    }

    /// Advance active focus by 1 quarter. Returns completed `FocusDef` if finished.
    pub fn tick_quarter(&mut self) -> Option<&'static FocusDef> {
        let active = self.active_id.as_ref()?.clone();
        self.elapsed_q = self.elapsed_q.saturating_add(1);
        if self.elapsed_q >= self.total_q {
            self.active_id = None;
            self.elapsed_q = 0;
            self.total_q = 0;
            self.completed.insert(active.clone());
            find_focus(&active)
        } else {
            None
        }
    }

    /// HoI4-style AI weighted focus selection based on preferred branch & urgency flags.
    #[must_use]
    pub fn pick_ai_focus(
        &self,
        preferred: FocusBranch,
        famine_urgent: bool,
        war_urgent: bool,
        low_unity: bool,
    ) -> Option<&'static str> {
        if self.active_id.is_some() {
            return None;
        }
        let mut best: Option<(i64, &'static str)> = None;
        for def in &FOCUS_DEFS {
            if self.can_start(def.id).is_err() {
                continue;
            }
            let mut score = 100 - i64::from(def.tier) * 8;
            if def.branch == preferred {
                score += 65;
            }
            if famine_urgent && def.branch == FocusBranch::Hydraulic {
                score += 120;
            }
            if war_urgent && def.branch == FocusBranch::Military {
                score += 110;
            }
            if low_unity && def.branch == FocusBranch::Statecraft {
                score += 105;
            }
            if def.reward.upgrade_roads || def.reward.canal_capital {
                score += 25;
            }
            match best {
                None => best = Some((score, def.id)),
                Some((b_score, _)) if score > b_score => best = Some((score, def.id)),
                _ => {}
            }
        }
        best.map(|(_, id)| id)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dag_prerequisites_and_mutual_exclusion_enforce_strictly() {
        let mut fp = FocusProgress::default();
        assert!(fp.start("HYD_2_CANAL").is_err());
        assert!(fp.start("HYD_1_DIKE").is_ok());
        for _ in 0..3 {
            assert!(fp.tick_quarter().is_none());
        }
        let done = fp.tick_quarter().expect("HYD_1_DIKE completes on q4");
        assert_eq!(done.id, "HYD_1_DIKE");
        assert!(fp.start("HYD_2_CANAL").is_ok());
        for _ in 0..5 {
            let _ = fp.tick_quarter();
        }
        assert!(fp.start("HYD_2_TERRACE").is_err());
    }

    #[test]
    fn ai_selects_urgent_hydraulic_focus_during_famine() {
        let fp = FocusProgress::default();
        let picked = fp.pick_ai_focus(FocusBranch::Military, true, false, false);
        assert_eq!(picked, Some("HYD_1_DIKE"));
    }
}
