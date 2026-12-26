//! Exact deterministic Rust migration of `godot-pre/view/epoch_model.gd`.
//!
//! Preserves all 32 orders, 4 eras, 10 books, 6 site types, 3 cases,
//! legislative voting, trust/pact mechanics, exact food accounting, and
//! `E1|anchor|actions|sha256` replay encoding.

use civ_protocol::numeric::sha256;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

pub const ERAS: [&str; 4] = ["定居村社", "陶作聚落", "铸铜诸邦", "城邑会盟"];
pub const BOOKS: [&str; 10] = [
    "经济", "政治", "军事", "外交", "科技", "文化", "宗教", "法律", "社会", "民生",
];
pub const SITES: [&str; 6] = ["河湾", "黄土台地", "沼泽边缘", "山麓", "冲积扇", "高地草原"];
pub const LIMIT: usize = 32;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct OrderDef {
    pub key: &'static str,
    pub category: u8,
    pub title: &'static str,
    pub labor: i64,
    pub food: i64,
    pub goods: i64,
    pub ideas: i64,
}

pub const ORDERS: [OrderDef; 32] = [
    OrderDef {
        key: "field",
        category: 0,
        title: "合耕",
        labor: 2,
        food: 0,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "kiln",
        category: 0,
        title: "烧制陶器",
        labor: 2,
        food: 1,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "barter",
        category: 0,
        title: "以器换粮",
        labor: 1,
        food: 0,
        goods: 2,
        ideas: 0,
    },
    OrderDef {
        key: "workshop",
        category: 0,
        title: "设铸场",
        labor: 3,
        food: 3,
        goods: 3,
        ideas: 0,
    },
    OrderDef {
        key: "council",
        category: 1,
        title: "长老共议",
        labor: 3,
        food: 1,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "feast",
        category: 1,
        title: "召集诸户",
        labor: 2,
        food: 3,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "charter",
        category: 1,
        title: "盟誓建邑",
        labor: 3,
        food: 3,
        goods: 3,
        ideas: 2,
    },
    OrderDef {
        key: "guard",
        category: 2,
        title: "征调巡防",
        labor: 3,
        food: 2,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "wall",
        category: 2,
        title: "垒筑土围",
        labor: 2,
        food: 1,
        goods: 3,
        ideas: 0,
    },
    OrderDef {
        key: "standdown",
        category: 2,
        title: "归田轮休",
        labor: 1,
        food: 0,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "envoy",
        category: 3,
        title: "派遣使团",
        labor: 1,
        food: 0,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "pact",
        category: 3,
        title: "互保盟约",
        labor: 2,
        food: 1,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "teach",
        category: 3,
        title: "邀匠互学",
        labor: 2,
        food: 2,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "study",
        category: 4,
        title: "师徒传习",
        labor: 2,
        food: 1,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "wheel",
        category: 4,
        title: "试制陶轮",
        labor: 2,
        food: 0,
        goods: 2,
        ideas: 3,
    },
    OrderDef {
        key: "canal",
        category: 4,
        title: "引水分渠",
        labor: 3,
        food: 0,
        goods: 2,
        ideas: 3,
    },
    OrderDef {
        key: "bronze",
        category: 4,
        title: "试炼青铜",
        labor: 3,
        food: 2,
        goods: 4,
        ideas: 5,
    },
    OrderDef {
        key: "song",
        category: 5,
        title: "传唱河歌",
        labor: 1,
        food: 1,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "fair",
        category: 5,
        title: "百工会集",
        labor: 2,
        food: 1,
        goods: 2,
        ideas: 0,
    },
    OrderDef {
        key: "memory",
        category: 5,
        title: "刻录先例",
        labor: 2,
        food: 1,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "river",
        category: 6,
        title: "奉河祭",
        labor: 1,
        food: 2,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "hearth",
        category: 6,
        title: "守灶火",
        labor: 1,
        food: 0,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "rite",
        category: 6,
        title: "重申誓仪",
        labor: 1,
        food: 2,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "ration",
        category: 7,
        title: "均粮约",
        labor: 2,
        food: 0,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "watch",
        category: 7,
        title: "轮值令",
        labor: 2,
        food: 0,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "repeal",
        category: 7,
        title: "废除现法",
        labor: 1,
        food: 0,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "welcome",
        category: 8,
        title: "安置来户",
        labor: 2,
        food: 3,
        goods: 1,
        ideas: 0,
    },
    OrderDef {
        key: "mediate",
        category: 8,
        title: "调停争水",
        labor: 2,
        food: 0,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "school",
        category: 8,
        title: "开传习所",
        labor: 3,
        food: 3,
        goods: 3,
        ideas: 0,
    },
    OrderDef {
        key: "relief",
        category: 9,
        title: "济困",
        labor: 1,
        food: 3,
        goods: 0,
        ideas: 0,
    },
    OrderDef {
        key: "bin",
        category: 9,
        title: "架高粮仓",
        labor: 2,
        food: 0,
        goods: 2,
        ideas: 0,
    },
    OrderDef {
        key: "forage",
        category: 9,
        title: "沿岸采集",
        labor: 1,
        food: 0,
        goods: 0,
        ideas: 0,
    },
];

#[must_use]
pub fn find_order(key: &str) -> Option<&'static OrderDef> {
    ORDERS.iter().find(|o| o.key == key)
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogEntry {
    pub actions: Vec<String>,
    pub story: String,
    pub food: [i64; 8],
    pub due: i64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct EpochState {
    pub anchor: String,
    pub q: u64,
    pub actor: u64,
    pub site: u64,
    pub peer: u64,
    pub era: usize,
    pub round: usize,
    pub food: i64,
    pub goods: i64,
    pub ideas: i64,
    pub song: i64,
    pub voice: i64,
    pub unity: i64,
    pub guard: i64,
    pub walls: i64,
    pub tired: i64,
    pub faith: String,
    pub law: String,
    pub bill: String,
    pub trust: i64,
    pub pact: i64,
    pub friends: i64,
    pub peer_food: i64,
    pub peer_goods: i64,
    pub homes: i64,
    pub hunger: i64,
    pub lost: i64,
    pub craft: BTreeSet<String>,
    pub foraged: bool,
    pub case: String,
    pub age: i64,
    pub cool: i64,
    pub resolved: i64,
    pub log: Vec<LogEntry>,
    pub ending: String,
}

impl EpochState {
    /// Open a deterministic campaign anchored to `(q, actor, site)`.
    #[must_use]
    pub fn open(q: u64, actor: u64, site: u64) -> Option<Self> {
        if !(1..=6).contains(&actor) || !(1..=6).contains(&site) {
            return None;
        }
        let anchor = sha256(format!("[{q},{actor}]"));
        let peer = site % 6 + 1;
        let bonus_food = if matches!(site, 1 | 5) { 2 } else { 0 };
        let bonus_goods = if matches!(site, 2 | 4) { 2 } else { 0 };
        Some(Self {
            anchor,
            q,
            actor,
            site,
            peer,
            era: 0,
            round: 0,
            food: 12 + bonus_food,
            goods: 5 + bonus_goods,
            ideas: 0,
            song: 0,
            voice: 55,
            unity: 54,
            guard: 0,
            walls: 0,
            tired: 0,
            faith: String::new(),
            law: String::new(),
            bill: String::new(),
            trust: 30,
            pact: 0,
            friends: 0,
            peer_food: 14,
            peer_goods: 3,
            homes: 0,
            hunger: 0,
            lost: 0,
            craft: BTreeSet::new(),
            foraged: false,
            case: String::new(),
            age: 0,
            cool: 0,
            resolved: 0,
            log: Vec::new(),
            ending: String::new(),
        })
    }

    #[must_use]
    pub fn labor(&self) -> i64 {
        5 + self.homes + i64::from(self.law == "council")
            - i64::from(self.tired >= 3)
            - i64::from(self.unity < 30)
    }

    #[must_use]
    pub fn defense(&self) -> i64 {
        self.guard
            + self.walls * 2
            + 3 * i64::from(self.pact > 0)
            + 2 * i64::from(self.law == "watch")
            + i64::from(self.era >= 2)
            + i64::from(self.site == 6)
    }

    #[must_use]
    pub fn threat(&self) -> i64 {
        3 + (self.round / 8) as i64 + i64::from(self.era >= 2)
    }

    #[must_use]
    pub fn price(&self) -> i64 {
        4 + i64::from(self.trust >= 50)
            + i64::from(self.craft.contains("fair"))
            + i64::from(matches!(self.peer, 1 | 5))
    }

    #[must_use]
    pub fn capacity(&self) -> i64 {
        if self.craft.contains("bin") { 40 } else { 24 }
    }

    #[must_use]
    pub fn threshold(&self, bill: &str) -> i64 {
        (if bill == "council" { 50 } else { 55 }) - 10 * i64::from(self.craft.contains("memory"))
    }

    #[must_use]
    pub fn reason(&self, plan: &[&str]) -> Option<String> {
        if !self.ending.is_empty() {
            return Some("本局已经结束".into());
        }
        if plan.len() > 2 {
            return Some("每季仅两席".into());
        }
        let mut used_cats = Vec::new();
        let mut legal = false;
        let mut fee = [0i64; 4];
        for &k in plan {
            let Some(def) = find_order(k) else {
                return Some("未知指令".into());
            };
            if used_cats.contains(&def.category) {
                return Some("同领域仅一案".into());
            }
            used_cats.push(def.category);
            if self.craft.contains(k) {
                return Some("已完成".into());
            }
            if matches!(k, "council" | "watch" | "ration" | "repeal") {
                if legal {
                    return Some("立法只占一席".into());
                }
                legal = true;
                if k != "repeal" && (!self.bill.is_empty() || k == self.law) {
                    return Some("已有在审或生效法案".into());
                }
            }
            match k {
                "repeal" if self.law.is_empty() && self.bill.is_empty() => {
                    return Some("无可废条款".into());
                }
                "pact" if self.trust < 50 || self.pact > 0 => {
                    return Some("须信任 50 且无旧约".into());
                }
                "teach" if self.pact == 0 => return Some("须有生效盟约".into()),
                "barter" if self.peer_food - self.price() < 5 => {
                    return Some("邻邦须自留 5 粮，拒绝换出".into());
                }
                "charter"
                    if self.era != 2
                        || self.voice < 60
                        || self.law.is_empty()
                        || self.pact == 0
                        || plan.contains(&"repeal") =>
                {
                    return Some("须铸铜、民望 60、现法与盟约".into());
                }
                "school" if self.era < 1 => return Some("须陶作期".into()),
                "bronze" if !self.craft.contains("wheel") || !self.craft.contains("canal") => {
                    return Some("须陶轮与水渠".into());
                }
                "workshop" if self.era < 2 => return Some("须铸铜期".into()),
                "memory" if self.song < 4 => return Some("须传唱 4".into()),
                "welcome" if self.homes >= 2 => return Some("安置地已满".into()),
                "wall" if self.walls >= 2 => return Some("土围已合拢".into()),
                "guard" if self.tired >= 4 => return Some("巡守疲劳，须轮休".into()),
                "standdown" if self.guard == 0 && self.tired == 0 => {
                    return Some("暂无巡守".into());
                }
                "river" | "hearth" if self.faith == k => return Some("已奉此礼".into()),
                "rite" if self.faith.is_empty() => return Some("请先选信俗".into()),
                _ => {}
            }
            fee[0] += def.labor;
            fee[1] += def.food;
            fee[2] += def.goods;
            fee[3] += def.ideas;
        }
        let avail = [self.labor(), self.food, self.goods, self.ideas];
        let names = ["工", "粮", "器", "学识"];
        for j in 0..4 {
            if fee[j] > avail[j] {
                return Some(format!(
                    "缺 {} {} · 同季产出下季可用",
                    fee[j] - avail[j],
                    names[j]
                ));
            }
        }
        None
    }

    pub fn step(&self, plan: &[&str]) -> Option<Self> {
        if self.reason(plan).is_some() {
            return None;
        }
        let mut x = self.clone();
        let mut a: Vec<&str> = plan.to_vec();
        a.sort_unstable();
        let mut fee = [0i64; 4];
        for &k in &a {
            let d = find_order(k)?;
            fee[0] += d.labor;
            fee[1] += d.food;
            fee[2] += d.goods;
            fee[3] += d.ideas;
        }
        x.food -= fee[1];
        x.goods -= fee[2];
        x.ideas -= fee[3];
        let phase = self.round % 4;
        let mut notes: Vec<String> = Vec::new();
        let mut harvest = 3 + i64::from(matches!(self.site, 1 | 3 | 5));
        if a.contains(&"field") {
            harvest += [5, 7, 9, 4][phase] + 2 * i64::from(self.craft.contains("canal"));
        }
        if a.contains(&"forage") {
            harvest += if self.foraged { 1 } else { 3 };
        }
        x.foraged = a.contains(&"forage");
        let mut incoming = 0i64;
        x.guard = (self.guard - 2).max(0);

        for &k in &a {
            if matches!(
                k,
                "canal"
                    | "wheel"
                    | "bronze"
                    | "charter"
                    | "school"
                    | "fair"
                    | "memory"
                    | "workshop"
                    | "bin"
            ) {
                x.craft.insert(k.to_string());
            }
            match k {
                "kiln" => x.goods += 3 + 2 * i64::from(self.craft.contains("wheel")),
                "wall" => x.walls += 1,
                "guard" => {
                    x.guard = 4;
                    x.tired += 2;
                }
                "standdown" => {
                    x.guard = 0;
                    x.tired = 0;
                    harvest += 3;
                    x.voice += 3;
                }
                "council" | "ration" | "watch" => x.bill = k.to_string(),
                "repeal" => {
                    x.law.clear();
                    x.bill.clear();
                    x.voice -= 3;
                }
                "feast" => {
                    x.voice += 12;
                    x.unity += 3;
                }
                "envoy" => {
                    x.peer_goods += 1;
                    x.trust += 22 + 8 * i64::from(self.craft.contains("fair"));
                }
                "pact" => {
                    x.pact = 4;
                    x.peer_goods += 1;
                    x.peer_food += 1;
                    notes.push("盟约成立".into());
                }
                "teach" => {
                    x.ideas += 4;
                    x.trust += 4;
                    x.peer_goods += 1;
                    x.peer_food += 2;
                }
                "study" => x.ideas += 3 + i64::from(self.song >= 4),
                "song" => {
                    x.song += 2;
                    x.unity += 3;
                }
                "fair" => {
                    x.song += 3;
                    x.trust += 8;
                }
                "hearth" | "river" => x.faith = k.to_string(),
                "rite" => {
                    x.song += 1;
                    x.unity += 9;
                }
                "welcome" => x.homes += 1,
                "mediate" => {
                    x.unity += 10;
                    x.voice += 4;
                    x.tired = (x.tired - 1).max(0);
                }
                "relief" => {
                    x.unity += 8;
                    x.voice += 6;
                }
                "wheel" => x.era = 1,
                "bronze" => x.era = 2,
                "charter" => x.era = 3,
                _ => {}
            }
        }
        if x.era != self.era {
            notes.push(format!("进入{}", ERAS[x.era]));
        }
        if self.craft.contains("workshop") {
            x.goods += 1;
        }
        if self.craft.contains("school") && matches!(phase, 0 | 2) {
            x.ideas += 1;
        }
        x.food += harvest;
        if a.contains(&"barter") {
            incoming = self.price();
            x.food += incoming;
            x.peer_food -= incoming;
            x.peer_goods += 2;
            notes.push(format!("以器换粮 {incoming}"));
        }
        let due = 5 + self.homes + i64::from(x.guard > 0) + i64::from(self.law == "watch")
            - i64::from(self.law == "ration")
            + i64::from(self.craft.contains("workshop"));
        let eaten = x.food.min(due);
        x.food -= eaten;
        if eaten < due {
            x.hunger += 1;
            x.voice -= 8;
            x.unity -= 9;
            notes.push(format!("缺粮 {}", due - eaten));
        }
        if self.law == "ration" {
            x.voice -= 1;
        }
        let mut tribute = 0i64;
        let mut loss = 0i64;
        match phase {
            0 => {
                let raw = (5
                    - 4 * i64::from(x.craft.contains("canal"))
                    - 2 * i64::from(x.faith == "river"))
                .max(0);
                loss = x.food.min(raw);
                if x.faith == "river" {
                    if x.food > loss {
                        tribute += 1;
                        x.food -= 1;
                        x.unity += 4;
                    } else {
                        x.unity -= 5;
                        notes.push("失祭".into());
                    }
                }
                notes.push(format!("春汛损粮 {loss}"));
            }
            1 => {
                if x.goods >= 1 && x.peer_goods >= 1 && x.trust >= 40 {
                    x.ideas += 1;
                    notes.push("夏市学识 +1".into());
                } else {
                    notes.push("夏市未成行".into());
                }
            }
            2 => {
                let gap = (self.threat() - x.defense()).max(0);
                loss = x.food.min(gap * 2);
                x.voice -= gap * 2;
                if gap > 0 {
                    x.lost += 1;
                    notes.push(format!("渡口失守，损粮 {loss}"));
                } else {
                    notes.push("守住渡口".into());
                }
            }
            _ => {
                loss = if x.craft.contains("bin") {
                    0
                } else {
                    x.food.min(2)
                };
                if x.faith == "hearth" {
                    if x.goods > 0 {
                        x.goods -= 1;
                        x.unity += 6;
                    } else {
                        x.unity -= 5;
                        notes.push("失祭".into());
                    }
                }
                notes.push(format!("冬仓湿损 {loss}"));
            }
        }
        x.food -= loss;
        if x.pact > 0 {
            x.pact -= 1;
            if x.pact == 0 {
                if x.food >= 2 {
                    x.food -= 2;
                    x.peer_food += 2;
                    tribute += 2;
                    x.friends += 1;
                    x.trust += 8;
                    notes.push("交粮 2，践约".into());
                } else {
                    x.trust -= 32;
                    x.voice -= 6;
                    notes.push("毁约，信任 -32".into());
                }
            }
        }
        resolve_case(self, &mut x, &a, &mut notes);
        if !self.bill.is_empty() && !a.contains(&"repeal") {
            let votes = if self.bill == "ration" {
                x.unity
            } else {
                x.voice
            };
            let need = self.threshold(&self.bill);
            let passed = votes >= need;
            if passed {
                x.law = self.bill.clone();
            }
            let bill_title = find_order(&self.bill).map_or("无", |o| o.title);
            notes.push(format!(
                "{bill_title}{} {votes}/{need}",
                if passed { "通过" } else { "失效" }
            ));
            x.bill.clear();
        }
        x.peer_food = (x.peer_food + [0, 1, 5, -1][phase]).clamp(0, 24);
        x.peer_goods = (x.peer_goods - 1).max(0);
        x.trust = x.trust.clamp(0, 100);
        x.voice = x.voice.clamp(0, 100);
        x.unity = x.unity.clamp(0, 100);
        let overflow = (x.food - x.capacity()).max(0);
        loss += overflow;
        x.food = x.food.min(x.capacity());

        // Exact food conservation check.
        if x.food != self.food - fee[1] + harvest + incoming - eaten - loss - tribute {
            return None;
        }
        x.round += 1;
        if x.unity == 0 || x.voice == 0 {
            x.ending = "诸户离散".into();
        } else if x.round == LIMIT {
            x.ending = if x.hunger >= 5 {
                "饥年相继"
            } else if x.era == 3 && x.friends >= 2 {
                "诸城共约"
            } else if x.song >= 10 && x.unity >= 70 {
                "河歌长传"
            } else if x.era >= 2 && x.lost <= 1 {
                "铜垒安澜"
            } else if x.hunger == 0 {
                "仓实民安"
            } else {
                "各守乡土"
            }
            .into();
        }
        x.log.push(LogEntry {
            actions: a.into_iter().map(str::to_string).collect(),
            story: notes.join(" · "),
            food: [
                self.food, fee[1], harvest, incoming, eaten, loss, tribute, x.food,
            ],
            due,
        });
        Some(x)
    }

    #[must_use]
    pub fn encode(&self) -> String {
        let rows: Vec<String> = self
            .log
            .iter()
            .map(|item| {
                if item.actions.is_empty() {
                    "-".into()
                } else {
                    item.actions.join(",")
                }
            })
            .collect();
        let body = format!("E1|{}|{}", self.anchor, rows.join("/"));
        let digest = sha256(&body);
        format!("{body}|{digest}")
    }

    #[must_use]
    pub fn decode(initial: &Self, code: &str) -> Option<Self> {
        if initial.round != 0 || code.len() > 1500 {
            return None;
        }
        let bits: Vec<&str> = code.split('|').collect();
        if bits.len() != 4 || bits[0] != "E1" || bits[1] != initial.anchor {
            return None;
        }
        let body = format!("E1|{}|{}", bits[1], bits[2]);
        if sha256(&body) != bits[3] {
            return None;
        }
        let mut s = initial.clone();
        if !bits[2].is_empty() {
            let rows: Vec<&str> = bits[2].split('/').collect();
            if rows.len() > LIMIT {
                return None;
            }
            for item in rows {
                let actions: Vec<&str> = if item == "-" {
                    Vec::new()
                } else {
                    item.split(',').collect()
                };
                s = s.step(&actions)?;
            }
        }
        (s.encode() == code).then_some(s)
    }
}

fn case_def(name: &str) -> Option<(&'static str, &'static str, &'static str)> {
    match name {
        "poor" => Some(("空釜之夜", "relief", "field")),
        "ford" => Some(("渡口余烬", "wall", "guard")),
        "craft" => Some(("陶纹之争", "memory", "fair")),
        _ => None,
    }
}

fn resolve_case(prev: &EpochState, next: &mut EpochState, a: &[&str], notes: &mut Vec<String>) {
    if !prev.case.is_empty() {
        let Some((title, first_k, second_k)) = case_def(&prev.case) else {
            return;
        };
        if a.contains(&first_k) || a.contains(&second_k) {
            let first = a.contains(&first_k);
            if first {
                next.unity += 7;
                notes.push(format!("{title} · 团结 +7"));
            } else {
                next.voice += 6;
                notes.push(format!("{title} · 民望 +6"));
            }
            next.resolved += 1;
        } else if prev.age == 0 {
            next.age = 1;
            notes.push(format!("{title}未决"));
            return;
        } else {
            next.unity -= 7;
            next.voice -= 6;
            notes.push(format!("{title}失期"));
        }
        next.case.clear();
        next.cool = 3;
    } else if prev.cool > 0 {
        next.cool -= 1;
    } else if next.round < LIMIT - 1 {
        if next.hunger > prev.hunger {
            next.case = "poor".into();
        } else if next.lost > prev.lost && next.walls < 2 {
            next.case = "ford".into();
        } else if next.song >= 4
            && next.era >= 1
            && !next.craft.contains("memory")
            && !next.craft.contains("fair")
        {
            next.case = "craft".into();
        }
        if !next.case.is_empty() {
            next.age = 0;
            if let Some((title, _, _)) = case_def(&next.case) {
                notes.push(format!("{title}起议"));
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run_path(start: &EpochState, path: &[&[&str]], expected_ending: &str) -> EpochState {
        let mut s = start.clone();
        for idx in 0..LIMIT {
            if !s.ending.is_empty() {
                break;
            }
            let plan = path[idx % path.len()];
            let r = s
                .step(plan)
                .unwrap_or_else(|| panic!("step {idx} {plan:?} failed: {:?}", s.reason(plan)));
            let f = r.log.last().expect("log").food;
            assert_eq!(f[0] - f[1] + f[2] + f[3] - f[4] - f[5] - f[6], f[7]);
            assert!(r.food >= 0 && r.goods >= 0 && r.ideas >= 0 && r.food <= r.capacity());
            s = r;
        }
        assert_eq!(s.ending, expected_ending);
        assert_eq!(EpochState::decode(start, &s.encode()), Some(s.clone()));
        assert!(s.step(&[]).is_none());
        s
    }

    #[test]
    fn reproduces_all_four_epoch_paths_equivalently() {
        let start = EpochState::open(306, 1, 1).expect("open");
        run_path(
            &start,
            &[
                &["field", "song"],
                &["field", "song"],
                &["field", "guard"],
                &["field", "standdown"],
            ],
            "河歌长传",
        );
        run_path(
            &start,
            &[&["field", "song"], &["field", "mediate"]],
            "河歌长传",
        );
        let mut route: Vec<&[&str]> = vec![
            &["field", "study"],
            &["wheel", "field"],
            &["field", "guard"],
            &["standdown", "study"],
            &["field", "canal"],
            &["kiln", "study"],
            &["field", "envoy"],
            &["field", "pact"],
            &["kiln", "teach"],
            &["bronze", "field"],
            &["field", "guard"],
            &["standdown", "council"],
            &["field", "feast"],
            &["kiln", "study"],
            &["field", "pact"],
            &["field", "charter"],
            &["kiln", "song"],
            &["field", "song"],
            &["field", "memory"],
            &["field", "school"],
            &["kiln", "mediate"],
            &["workshop", "forage"],
        ];
        route.extend(std::iter::repeat_n(&["field", "mediate"][..], 10));
        let cities_site = (1..=6u64)
            .find(|&site| {
                let mut st = EpochState::open(306, 1, site).unwrap();
                route.iter().take(16).all(|p| {
                    st.step(p).is_some_and(|n| {
                        st = n;
                        true
                    })
                })
            })
            .expect("at least one site completes cities route");
        run_path(
            &EpochState::open(306, 1, cities_site).unwrap(),
            &route,
            "诸城共约",
        );
        run_path(&start, &[&[]], "诸户离散");
    }

    #[test]
    fn verifies_case_voting_order_invariance_and_actor_binding() {
        let start = EpochState::open(306, 1, 2).expect("open site 2");
        // Order invariance
        assert_eq!(
            start.step(&["field", "song"]),
            start.step(&["song", "field"])
        );
        // Same domain conflict
        assert!(start.step(&["field", "kiln"]).is_none());
        // Shortage triggers case (site 2 starts with 12 food, harvest 3 -> starves on q2)
        let hung = start.step(&["feast"]).unwrap().step(&["study"]).unwrap();
        assert_eq!(hung.case, "poor");
        let solved = hung.step(&["field"]).unwrap();
        assert_eq!(solved.resolved, 1);
        assert_eq!(solved.cool, 3);
        let ignored = hung.step(&[]).unwrap().step(&[]).unwrap();
        assert_eq!(ignored.resolved, 0);
        assert_eq!(ignored.cool, 3);
        // Legislative vote
        let bill = start.step(&["ration"]).unwrap();
        assert_eq!(bill.step(&["field"]).unwrap().law, "");
        assert_eq!(bill.step(&["mediate"]).unwrap().law, "ration");
        // Pact default breaks trust
        let mut low = start.step(&["envoy"]).unwrap().step(&["pact"]).unwrap();
        for _ in 0..3 {
            low = low.step(&[]).unwrap();
        }
        assert_eq!(low.pact, 0);
        assert_eq!(low.friends, 0);
        assert!(low.trust < 30);
        // Actor binding mismatch rejected
        let other = EpochState::open(306, 2, 2).expect("other");
        assert!(EpochState::decode(&other, &solved.encode()).is_none());
    }
}
