//! Civ 6/7-style Era Score, Golden/Dark/Heroic Ages, Dedications, 7 Tradition Trees,
//! 4 Triumphs, and curated branching Historical Events & Situations.

use crate::v2_mechanics::{AgeState, TraditionTree, TriumphKind};
use civ_protocol::v2::EpochId;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct DedicationDef {
    pub id: &'static str,
    pub title_zh: &'static str,
    pub desc_zh: &'static str,
    pub farm_bonus_bps: i64,
    pub trade_bonus_bps: i64,
    pub army_org_bps: i64,
    pub loyalty_bonus_bps: i64,
}

pub const DEDICATIONS: [DedicationDef; 4] = [
    DedicationDef {
        id: "DED_ABUNDANCE",
        title_zh: "丰年劝农",
        desc_zh: "全境农产 +12%，增强仓储备荒能力。",
        farm_bonus_bps: 1200,
        trade_bonus_bps: 0,
        army_org_bps: 0,
        loyalty_bonus_bps: 150,
    },
    DedicationDef {
        id: "DED_SILK_ROADS",
        title_zh: "商旅不绝",
        desc_zh: "市场通达度 +8%，贸易税收增长。",
        farm_bonus_bps: 0,
        trade_bonus_bps: 800,
        army_org_bps: 0,
        loyalty_bonus_bps: 100,
    },
    DedicationDef {
        id: "DED_MARTIAL_VIGOR",
        title_zh: "尚武靖边",
        desc_zh: "军团组织度 +8%，驻军维稳效率提高。",
        farm_bonus_bps: 0,
        trade_bonus_bps: 0,
        army_org_bps: 800,
        loyalty_bonus_bps: 200,
    },
    DedicationDef {
        id: "DED_HARMONY",
        title_zh: "礼乐归心",
        desc_zh: "全境忠诚压力 +350 bps，压制边疆离心倾向。",
        farm_bonus_bps: 0,
        trade_bonus_bps: 0,
        army_org_bps: 0,
        loyalty_bonus_bps: 350,
    },
];

pub const ALL_TRADITIONS: [TraditionTree; 7] = [
    TraditionTree::AgrarianHydraulic,
    TraditionTree::ArtisanCraft,
    TraditionTree::RitesClan,
    TraditionTree::MaritimeCommerce,
    TraditionTree::Martial,
    TraditionTree::LawAdmin,
    TraditionTree::Cosmopolitan,
];

#[must_use]
pub const fn tradition_name_zh(tree: TraditionTree) -> &'static str {
    match tree {
        TraditionTree::AgrarianHydraulic => "水工农政",
        TraditionTree::ArtisanCraft => "百工营造",
        TraditionTree::RitesClan => "礼乐文教",
        TraditionTree::MaritimeCommerce => "航海商贸",
        TraditionTree::Martial => "边塞军略",
        TraditionTree::LawAdmin => "法度御民",
        TraditionTree::Cosmopolitan => "万国通好",
    }
}

#[must_use]
pub const fn age_loyalty_mult_bps(age: AgeState) -> i64 {
    match age {
        AgeState::Dark => 5_000,
        AgeState::Normal => 10_000,
        AgeState::Golden => 15_000,
        AgeState::Heroic => 17_500,
    }
}

#[must_use]
pub const fn age_name_zh(age: AgeState) -> &'static str {
    match age {
        AgeState::Dark => "黑暗时代",
        AgeState::Normal => "寻常纪元",
        AgeState::Golden => "黄金盛世",
        AgeState::Heroic => "英雄时代",
    }
}

#[must_use]
pub const fn triumph_name_zh(t: TriumphKind) -> &'static str {
    match t {
        TriumphKind::AbundantRealm => "万年丰稔盛世",
        TriumphKind::GreatInquiry => "百科学宫巨匠",
        TriumphKind::HarmoniousAll => "万国商贸霸主",
        TriumphKind::UnifiedDominion => "大一统寰宇",
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct EventChoice {
    pub label_zh: &'static str,
    pub desc_zh: &'static str,
    pub grain_t: i64,
    pub treasury: i64,
    pub legitimacy_bps: i64,
    pub unity_bps: i64,
    pub radicals_bps: i64,
    pub era_score: i64,
    pub canal_capital: bool,
    pub upgrade_capital_road: bool,
}

#[derive(Clone, Copy, Debug)]
pub struct EventDef {
    pub id: &'static str,
    pub title_zh: &'static str,
    pub body_zh: &'static str,
    pub min_epoch: usize,
    pub choices: [EventChoice; 3],
}

pub const EVENT_LIBRARY: [EventDef; 16] = [
    EventDef {
        id: "EVT_42KA_ARID",
        title_zh: "四千年大旱与季风南退",
        body_zh: "上游降雨连年骤减，冲积扇出现干裂迹象。各聚落首领齐聚议事堂，争论开渠引水还是减税歇民。",
        min_epoch: 0,
        choices: [
            EventChoice {
                label_zh: "兴修干渠引深水",
                desc_zh: "耗资 180，首都即刻建渠并获时代分",
                grain_t: 10,
                treasury: -180,
                legitimacy_bps: 400,
                unity_bps: 200,
                radicals_bps: -200,
                era_score: 10,
                canal_capital: true,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "开仓平籴赈灾",
                desc_zh: "增粮 15t 安定民心，降低激进度",
                grain_t: 15,
                treasury: -80,
                legitimacy_bps: 250,
                unity_bps: 350,
                radicals_bps: -400,
                era_score: 6,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "强征余粮保王畿",
                desc_zh: "得粮 20t 但激化地方离心",
                grain_t: 20,
                treasury: 50,
                legitimacy_bps: -450,
                unity_bps: -500,
                radicals_bps: 600,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_FLOOD_AVULSION",
        title_zh: "大河改道与淤泥危机",
        body_zh: "春汛洪峰携大量泥沙冲毁旧堤，下游数处渡口被迫改道。",
        min_epoch: 0,
        choices: [
            EventChoice {
                label_zh: "联合治水加固石堤",
                desc_zh: "国库 -220，换取长久凝聚与声望",
                grain_t: 8,
                treasury: -220,
                legitimacy_bps: 500,
                unity_bps: 450,
                radicals_bps: -300,
                era_score: 12,
                canal_capital: true,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "疏浚旧道迁移低村",
                desc_zh: "稳妥过渡，微损粮储",
                grain_t: -8,
                treasury: -60,
                legitimacy_bps: 150,
                unity_bps: 150,
                radicals_bps: 0,
                era_score: 5,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "听任豪族自筑私圩",
                desc_zh: "节省开支但削弱中央控制",
                grain_t: 0,
                treasury: 120,
                legitimacy_bps: -300,
                unity_bps: -400,
                radicals_bps: 350,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_POTTERY_BOOM",
        title_zh: "彩陶工坊与定居潮",
        body_zh: "窑火温度与胎土工艺突破，耐储陶瓮风靡各流域集市。",
        min_epoch: 1,
        choices: [
            EventChoice {
                label_zh: "官督民窑统一规制",
                desc_zh: "增加国库与时代分",
                grain_t: 6,
                treasury: 200,
                legitimacy_bps: 200,
                unity_bps: 150,
                radicals_bps: 0,
                era_score: 8,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "补贴农家广置粮瓮",
                desc_zh: "大幅增加粮储与民众满意度",
                grain_t: 22,
                treasury: -100,
                legitimacy_bps: 300,
                unity_bps: 300,
                radicals_bps: -350,
                era_score: 8,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "开放陶贸远销诸邦",
                desc_zh: "国库大幅增长",
                grain_t: 0,
                treasury: 320,
                legitimacy_bps: 100,
                unity_bps: 0,
                radicals_bps: 100,
                era_score: 9,
                canal_capital: false,
                upgrade_capital_road: true,
            },
        ],
    },
    EventDef {
        id: "EVT_BRONZE_SHORTAGE",
        title_zh: "青铜时代锡矿断供",
        body_zh: "远处锡矿商队因战乱中断，铜匠行会呼吁另辟商路或改铸简器。",
        min_epoch: 2,
        choices: [
            EventChoice {
                label_zh: "出资护商重启锡道",
                desc_zh: "提升道路与国力",
                grain_t: 0,
                treasury: -180,
                legitimacy_bps: 300,
                unity_bps: 200,
                radicals_bps: -150,
                era_score: 10,
                canal_capital: false,
                upgrade_capital_road: true,
            },
            EventChoice {
                label_zh: "以礼器换邻邦余锡",
                desc_zh: "稳妥解决危机",
                grain_t: -6,
                treasury: 60,
                legitimacy_bps: 100,
                unity_bps: 100,
                radicals_bps: 0,
                era_score: 5,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "融毁旧礼器铸兵",
                desc_zh: "激怒士林但获急用财政",
                grain_t: 0,
                treasury: 260,
                legitimacy_bps: -400,
                unity_bps: -300,
                radicals_bps: 450,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_LAND_GINI",
        title_zh: "兼并加剧与流民潮",
        body_zh: "豪族门阀大肆吞并自耕田亩，失地农户聚啸乡里，动荡暗流涌动。",
        min_epoch: 2,
        choices: [
            EventChoice {
                label_zh: "清丈田亩抑兼并",
                desc_zh: "压制激进但触动豪族",
                grain_t: 14,
                treasury: -90,
                legitimacy_bps: 450,
                unity_bps: 350,
                radicals_bps: -600,
                era_score: 10,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "设官屯安置流民",
                desc_zh: "缓和矛盾扩增粮食",
                grain_t: 18,
                treasury: -140,
                legitimacy_bps: 250,
                unity_bps: 250,
                radicals_bps: -350,
                era_score: 7,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "默许庄园吸纳佃户",
                desc_zh: "短时增税但激化社会裂痕",
                grain_t: 0,
                treasury: 340,
                legitimacy_bps: -500,
                unity_bps: -600,
                radicals_bps: 800,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_AXIAL_DEBATE",
        title_zh: "轴心百家论政",
        body_zh: "各派学者齐聚王畿书院，围绕礼制、法治与兼爱展开旷世大辩论。",
        min_epoch: 4,
        choices: [
            EventChoice {
                label_zh: "崇法强政整肃吏治",
                desc_zh: "合法性与凝聚大增",
                grain_t: 0,
                treasury: 100,
                legitimacy_bps: 600,
                unity_bps: 550,
                radicals_bps: -200,
                era_score: 12,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "兼收并蓄资助百科学宫",
                desc_zh: "获取高额时代分",
                grain_t: 0,
                treasury: -160,
                legitimacy_bps: 400,
                unity_bps: 300,
                radicals_bps: -400,
                era_score: 18,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "斥异端独尊古礼",
                desc_zh: "稳固旧秩序",
                grain_t: 5,
                treasury: 80,
                legitimacy_bps: 350,
                unity_bps: 150,
                radicals_bps: 250,
                era_score: 5,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_PLAGUE_CARAVAN",
        title_zh: "商队疫疠与封关令",
        body_zh: "跨流域驼队带入罕见时疫，医者建议立即封锁渡口实行检疫。",
        min_epoch: 3,
        choices: [
            EventChoice {
                label_zh: "严行封关检疫隔离",
                desc_zh: "牺牲短期贸易保平安",
                grain_t: -5,
                treasury: -160,
                legitimacy_bps: 350,
                unity_bps: 300,
                radicals_bps: -250,
                era_score: 9,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "广设义庄施药救济",
                desc_zh: "耗资较高但民心大振",
                grain_t: -8,
                treasury: -240,
                legitimacy_bps: 550,
                unity_bps: 500,
                radicals_bps: -500,
                era_score: 12,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "维持通商保关税",
                desc_zh: "税入增长但激化民怨",
                grain_t: 0,
                treasury: 260,
                legitimacy_bps: -400,
                unity_bps: -450,
                radicals_bps: 650,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_STEPPE_RAID",
        title_zh: "北原骑兵叩关",
        body_zh: "草原旱象迫使游牧部落南下劫掠边境仓城，边塞告急！",
        min_epoch: 2,
        choices: [
            EventChoice {
                label_zh: "筑塞发兵正面迎击",
                desc_zh: "耗费军费换取威望",
                grain_t: -6,
                treasury: -200,
                legitimacy_bps: 500,
                unity_bps: 400,
                radicals_bps: -200,
                era_score: 12,
                canal_capital: false,
                upgrade_capital_road: true,
            },
            EventChoice {
                label_zh: "互市和亲羁縻边民",
                desc_zh: "以利换和稳固后方",
                grain_t: -12,
                treasury: -120,
                legitimacy_bps: 100,
                unity_bps: 200,
                radicals_bps: -150,
                era_score: 6,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "坚壁清野弃外郭",
                desc_zh: "保全实力但损声望",
                grain_t: 10,
                treasury: 40,
                legitimacy_bps: -450,
                unity_bps: -400,
                radicals_bps: 450,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_SILK_BOOM",
        title_zh: "丝路通商与胡商云集",
        body_zh: "东西商道畅通无阻，异域珍宝与冶铁技术源源不断涌入都城。",
        min_epoch: 5,
        choices: [
            EventChoice {
                label_zh: "扩建市舶司与官道",
                desc_zh: "巨额财政与时代分",
                grain_t: 0,
                treasury: 380,
                legitimacy_bps: 300,
                unity_bps: 250,
                radicals_bps: -200,
                era_score: 14,
                canal_capital: false,
                upgrade_capital_road: true,
            },
            EventChoice {
                label_zh: "广邀异邦工匠传艺",
                desc_zh: "时代分飙升",
                grain_t: 6,
                treasury: 160,
                legitimacy_bps: 250,
                unity_bps: 200,
                radicals_bps: -100,
                era_score: 18,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "加重关税充盈内帑",
                desc_zh: "立刻敛财",
                grain_t: 0,
                treasury: 520,
                legitimacy_bps: -150,
                unity_bps: -150,
                radicals_bps: 250,
                era_score: 4,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_MARITIME_CHART",
        title_zh: "沧海海图与季风帆影",
        body_zh: "三角洲水手绘制出精确海岸与季风航线，远洋贸利令人垂涎。",
        min_epoch: 7,
        choices: [
            EventChoice {
                label_zh: "资助官船队远航",
                desc_zh: "巨额收益与时代分",
                grain_t: 10,
                treasury: 420,
                legitimacy_bps: 400,
                unity_bps: 300,
                radicals_bps: -200,
                era_score: 18,
                canal_capital: false,
                upgrade_capital_road: true,
            },
            EventChoice {
                label_zh: "颁发海商特许状",
                desc_zh: "民间共赢增税",
                grain_t: 0,
                treasury: 580,
                legitimacy_bps: 200,
                unity_bps: 100,
                radicals_bps: 0,
                era_score: 12,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "海禁防倭安内",
                desc_zh: "稳固控制但错失商机",
                grain_t: 6,
                treasury: -80,
                legitimacy_bps: 100,
                unity_bps: 200,
                radicals_bps: 250,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_INDUSTRIAL_STRIKE",
        title_zh: "煤烟工场与劳工请愿",
        body_zh: "蒸汽机轰鸣下的新兴城镇爆发工潮，行会要求改善工时与口粮配给。",
        min_epoch: 8,
        choices: [
            EventChoice {
                label_zh: "颁布工坊保护条例",
                desc_zh: "平息动荡赢得忠诚",
                grain_t: -8,
                treasury: -200,
                legitimacy_bps: 550,
                unity_bps: 600,
                radicals_bps: -700,
                era_score: 14,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "拨粮平价抚恤工人",
                desc_zh: "折中化解矛盾",
                grain_t: -12,
                treasury: -90,
                legitimacy_bps: 200,
                unity_bps: 250,
                radicals_bps: -300,
                era_score: 7,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "派兵弹压恢复开工",
                desc_zh: "保住产出但激化革命",
                grain_t: 0,
                treasury: 280,
                legitimacy_bps: -600,
                unity_bps: -650,
                radicals_bps: 900,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_MANDATE_OMEN",
        title_zh: "天象异动与正统之争",
        body_zh: "罕见彗星划过夜空，各地百姓议论纷纷，宗室与学者争相诠释天命。",
        min_epoch: 0,
        choices: [
            EventChoice {
                label_zh: "大赦天下轻徭薄赋",
                desc_zh: "大幅降低激进",
                grain_t: -4,
                treasury: -120,
                legitimacy_bps: 500,
                unity_bps: 450,
                radicals_bps: -500,
                era_score: 10,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "修纂史册标榜历代功绩",
                desc_zh: "提升正统与时代分",
                grain_t: 0,
                treasury: -150,
                legitimacy_bps: 600,
                unity_bps: 300,
                radicals_bps: -150,
                era_score: 14,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "厉行宵禁禁绝流言",
                desc_zh: "短期威慑",
                grain_t: 0,
                treasury: 60,
                legitimacy_bps: -250,
                unity_bps: -200,
                radicals_bps: 400,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_WONDER_VISION",
        title_zh: "巨构奇观筹建动议",
        body_zh: "大匠呈上雄伟纪念碑与大运河总闸蓝图，可留名青史，然耗资不菲。",
        min_epoch: 1,
        choices: [
            EventChoice {
                label_zh: "拨巨款兴建国家奇观",
                desc_zh: "时代分暴涨 +25",
                grain_t: -10,
                treasury: -350,
                legitimacy_bps: 750,
                unity_bps: 600,
                radicals_bps: -300,
                era_score: 25,
                canal_capital: true,
                upgrade_capital_road: true,
            },
            EventChoice {
                label_zh: "简化工程兼顾民生",
                desc_zh: "性价比均衡",
                grain_t: 0,
                treasury: -140,
                legitimacy_bps: 350,
                unity_bps: 250,
                radicals_bps: -150,
                era_score: 12,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "搁置奇观扩充军费",
                desc_zh: "蓄力战备",
                grain_t: 0,
                treasury: 150,
                legitimacy_bps: -100,
                unity_bps: 0,
                radicals_bps: 100,
                era_score: 2,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_HARVEST_FESTIVAL",
        title_zh: "社稷大稔与万邦祝捷",
        body_zh: "风调雨顺喜获丰收，粮仓充盈，四方使者云集祝贺。",
        min_epoch: 0,
        choices: [
            EventChoice {
                label_zh: "举国同庆巩固凝聚",
                desc_zh: "忠诚提升激进大减",
                grain_t: 12,
                treasury: -60,
                legitimacy_bps: 400,
                unity_bps: 550,
                radicals_bps: -550,
                era_score: 10,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "尽数入仓备荒",
                desc_zh: "粮储大幅增加",
                grain_t: 32,
                treasury: 0,
                legitimacy_bps: 200,
                unity_bps: 200,
                radicals_bps: -200,
                era_score: 7,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "出口余粮换取白银",
                desc_zh: "财政大幅充盈",
                grain_t: 0,
                treasury: 340,
                legitimacy_bps: 150,
                unity_bps: 100,
                radicals_bps: 0,
                era_score: 8,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_SCHOLAR_REFUGEES",
        title_zh: "邻邦流亡学者来投",
        body_zh: "战乱与饥荒驱使一批通晓历法与算术的贤士越境避难，请求栖身。",
        min_epoch: 1,
        choices: [
            EventChoice {
                label_zh: "礼聘入太学供养",
                desc_zh: "时代分 +16",
                grain_t: -6,
                treasury: -120,
                legitimacy_bps: 350,
                unity_bps: 250,
                radicals_bps: -200,
                era_score: 16,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "委派治水与校历",
                desc_zh: "兼顾实用与声望",
                grain_t: 8,
                treasury: -60,
                legitimacy_bps: 250,
                unity_bps: 200,
                radicals_bps: -150,
                era_score: 11,
                canal_capital: true,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "遣返以示善意邻邦",
                desc_zh: "省钱但损声望",
                grain_t: 0,
                treasury: 80,
                legitimacy_bps: -200,
                unity_bps: -100,
                radicals_bps: 150,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
    EventDef {
        id: "EVT_ROAD_BANDITS",
        title_zh: "官道绿林与商路阻塞",
        body_zh: "山区驿道频遭流寇劫掠，商队纷纷绕行，粮价陡然飙升。",
        min_epoch: 0,
        choices: [
            EventChoice {
                label_zh: "整修官道设卡清剿",
                desc_zh: "道路升级恢复商贸",
                grain_t: 0,
                treasury: -140,
                legitimacy_bps: 300,
                unity_bps: 350,
                radicals_bps: -300,
                era_score: 8,
                canal_capital: false,
                upgrade_capital_road: true,
            },
            EventChoice {
                label_zh: "招安改编充作戍卒",
                desc_zh: "低成本化解危机",
                grain_t: -5,
                treasury: -60,
                legitimacy_bps: 100,
                unity_bps: 200,
                radicals_bps: -250,
                era_score: 5,
                canal_capital: false,
                upgrade_capital_road: false,
            },
            EventChoice {
                label_zh: "加收护路税任商自保",
                desc_zh: "短期增财但激起民怨",
                grain_t: 0,
                treasury: 190,
                legitimacy_bps: -350,
                unity_bps: -350,
                radicals_bps: 450,
                era_score: 0,
                canal_capital: false,
                upgrade_capital_road: false,
            },
        ],
    },
];

#[must_use]
pub fn find_event(id: &str) -> Option<&'static EventDef> {
    EVENT_LIBRARY.iter().find(|e| e.id == id)
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct CivProgressState {
    pub era_score: i64,
    pub civic_points: i64,
    pub age: AgeState,
    pub last_epoch_evaluated: EpochId,
    pub active_dedication: Option<String>,
    pub unlocked_traditions: BTreeSet<TraditionTree>,
    pub triumphs: Vec<TriumphKind>,
    pub wonders_built: u32,
}

impl Default for CivProgressState {
    fn default() -> Self {
        Self {
            era_score: 12,
            civic_points: 10,
            age: AgeState::Normal,
            last_epoch_evaluated: EpochId::E01NeolithicDawn,
            active_dedication: Some("DED_ABUNDANCE".to_string()),
            unlocked_traditions: BTreeSet::new(),
            triumphs: Vec::new(),
            wonders_built: 0,
        }
    }
}

impl CivProgressState {
    /// Evaluate Civ 6/7 Age transition when entering a new Epoch.
    pub fn evaluate_epoch_transition(&mut self, epoch: EpochId) -> Option<AgeState> {
        if epoch == self.last_epoch_evaluated {
            return None;
        }
        let threshold_dark = 20 + (epoch.index() as i64) * 14;
        let threshold_golden = 42 + (epoch.index() as i64) * 22;
        let prev_dark = self.age == AgeState::Dark;
        self.age = if self.era_score >= threshold_golden {
            if prev_dark {
                AgeState::Heroic
            } else {
                AgeState::Golden
            }
        } else if self.era_score < threshold_dark {
            AgeState::Dark
        } else {
            AgeState::Normal
        };
        self.last_epoch_evaluated = epoch;
        Some(self.age)
    }

    pub fn unlock_tradition(&mut self, tree: TraditionTree) -> Result<(), String> {
        if self.unlocked_traditions.contains(&tree) {
            return Err("tradition already unlocked".to_string());
        }
        let cost = 15 + (self.unlocked_traditions.len() as i64) * 12;
        if self.civic_points < cost {
            return Err(format!(
                "need {cost} civic points (have {})",
                self.civic_points
            ));
        }
        self.civic_points -= cost;
        self.unlocked_traditions.insert(tree);
        self.era_score += 8;
        Ok(())
    }

    #[must_use]
    pub fn active_dedication_def(&self) -> Option<&'static DedicationDef> {
        let id = self.active_dedication.as_deref()?;
        DEDICATIONS.iter().find(|d| d.id == id)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dark_to_golden_becomes_heroic_age() {
        let mut st = CivProgressState {
            era_score: 5,
            ..Default::default()
        };
        assert_eq!(
            st.evaluate_epoch_transition(EpochId::E02PotterySettlement),
            Some(AgeState::Dark)
        );
        st.era_score = 120;
        assert_eq!(
            st.evaluate_epoch_transition(EpochId::E03RiverCouncilHydraulic),
            Some(AgeState::Heroic)
        );
        assert_eq!(age_loyalty_mult_bps(st.age), 17_500);
    }
}
