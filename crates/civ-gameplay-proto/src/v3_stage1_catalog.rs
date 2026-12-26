//! Aggregated V3.0 Stage 1 (`6000 BCE` starting first millennium, Late Neolithic ->
//! Early Slave-Owner City-States, strictly pre-feudal) catalog of **540 playable actions**
//! across 12 domains (45 unique actions per domain).

use crate::v3_s1_group_a::group_a_actions;
use crate::v3_s1_group_b::group_b_actions;
use crate::v3_s1_group_c::group_c_actions;
use crate::v3_s1_group_d::group_d_actions;
use crate::v3_stage1_types::{Stage1ActionDef, Stage1Domain};
use std::sync::OnceLock;

/// Honest chronological framing displayed in the UI codex and exported JSON metadata.
pub const STAGE1_CHRONOLOGY_NOTE_ZH: &str = concat!(
    "历史年表说明：现实考古中，裴李岗/仰韶/河姆渡/欧贝德等早期农耕村落约在公元前6000—前4500年，",
    "而乌鲁克/苏美尔/古王国/商早期等青铜城市与奴隶主城邦多在公元前3500—前1200年形成。",
    "本版「第一阶段：大河初兴（公元前6000年启幕）」在玩法上将晚石器至早期奴隶主城邦的完整前封建演进压缩入首个千年节点，",
    "严禁出现分封采邑、骑士庄园、科举、火药与蒸汽铁路等后世机制。"
);

/// All 540 distinct, individually playable Stage 1 actions.
#[must_use]
pub fn all_stage1_actions() -> &'static [Stage1ActionDef] {
    static CATALOG: OnceLock<Vec<Stage1ActionDef>> = OnceLock::new();
    CATALOG
        .get_or_init(|| {
            let mut all = Vec::with_capacity(540);
            all.extend(group_a_actions());
            all.extend(group_b_actions());
            all.extend(group_c_actions());
            all.extend(group_d_actions());
            all
        })
        .as_slice()
}

/// Look up a Stage 1 action by exact ID (`S1-001`..`S1-540`).
#[must_use]
pub fn find_stage1_action(id: &str) -> Option<&'static Stage1ActionDef> {
    all_stage1_actions().iter().find(|a| a.id == id)
}

/// Total number of Stage 1 playable actions.
#[must_use]
pub fn stage1_action_count() -> usize {
    all_stage1_actions().len()
}

/// Filter Stage 1 actions by domain.
#[must_use]
pub fn stage1_actions_in_domain(domain: Stage1Domain) -> Vec<&'static Stage1ActionDef> {
    all_stage1_actions()
        .iter()
        .filter(|a| a.domain == domain)
        .collect()
}

/// Compute human-readable Stage 1 display date (`公元前 6000 年春` ..).
/// Purely presentation layer so `civ_protocol::v2::calendar_year_season` stays frozen for V2.5 compat.
#[must_use]
pub fn stage1_calendar_zh(quarter_index: u64) -> String {
    let years_elapsed = quarter_index / 4;
    let season = match quarter_index % 4 {
        0 => "春",
        1 => "夏",
        2 => "秋",
        _ => "冬",
    };
    let year_bce = 6000_i64.saturating_sub(i64::try_from(years_elapsed).unwrap_or(i64::MAX));
    if year_bce > 0 {
        format!("公元前 {year_bce} 年{season}")
    } else {
        format!("公元 {} 年{season}", 1_i64.saturating_sub(year_bce))
    }
}

/// Serialize the complete 540-action catalog (plus 12 domain descriptors & chronology note)
/// into a single authoritative JSON value shared by Godot UI, probes, and offline inspection.
#[must_use]
pub fn stage1_catalog_json() -> serde_json::Value {
    let domains: Vec<serde_json::Value> = Stage1Domain::ALL
        .iter()
        .enumerate()
        .map(|(i, d)| {
            let count = all_stage1_actions()
                .iter()
                .filter(|a| a.domain == *d)
                .count();
            serde_json::json!({
                "index": i,
                "id": format!("{d:?}"),
                "name": d.name_zh(),
                "short": d.short_zh(),
                "count": count,
            })
        })
        .collect();

    let phases: Vec<serde_json::Value> = (0u8..=5)
        .map(|p| {
            serde_json::json!({
                "id": p,
                "name": crate::v3_stage1_types::stage1_phase_name_zh(p),
            })
        })
        .collect();

    let actions: Vec<serde_json::Value> = all_stage1_actions()
        .iter()
        .map(|a| {
            let e = &a.effect;
            let fx = serde_json::json!({
                "grain_t": e.grain_delta_t,
                "cap_t": e.granary_cap_t,
                "soil": e.soil_bps,
                "salinity": e.salinity_bps,
                "control": e.control_bps,
                "loyalty": e.loyalty_bps,
                "treasury": e.treasury_delta,
                "legitimacy": e.legitimacy_bps,
                "unity": e.unity_bps,
                "radicals": e.radicals_bps,
                "loyalists": e.loyalists_bps,
                "era": e.era_score,
                "civic": e.civic_points,
                "slave": e.slave_delta,
                "corvee": e.corvee_delta,
                "piety": e.piety_bps,
                "cowrie": e.cowrie_delta,
                "timber": e.timber_delta,
                "stone": e.stone_delta,
                "copper": e.copper_delta,
                "tin": e.tin_delta,
                "org": e.army_org_bps,
                "trust": e.trust_bps,
                "token": e.token_upgrade,
                "canal": e.build_canal,
                "drainage": e.build_drainage,
                "pottery": e.build_pottery,
                "fort": e.build_fort,
                "road": e.upgrade_road,
                "wonder": e.build_wonder,
            });
            serde_json::json!({
                "id": a.id,
                "domain": format!("{:?}", a.domain),
                "domain_name": a.domain.short_zh(),
                "phase": a.phase,
                "phase_name": crate::v3_stage1_types::stage1_phase_name_zh(a.phase),
                "title": a.title_zh,
                "desc": a.desc_zh,
                "treasury_cost": a.treasury_cost,
                "grain_cost_t": a.grain_cost_t,
                "corvee_cost": a.corvee_cost,
                "cooldown_q": a.cooldown_q,
                "fx": fx,
            })
        })
        .collect();

    serde_json::json!({
        "schema": "htm-v3-stage1-catalog-1",
        "start_year_bce": 6000,
        "end_stage_label": "晚石器聚落 → 早期奴隶城邦（前封建第一千年节点）",
        "chronology_note": STAGE1_CHRONOLOGY_NOTE_ZH,
        "total_actions": actions.len(),
        "domains": domains,
        "phases": phases,
        "actions": actions,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::{BTreeMap, BTreeSet};

    fn has_any_real_effect(a: &Stage1ActionDef) -> bool {
        let e = &a.effect;
        e.grain_delta_t != 0
            || e.granary_cap_t != 0
            || e.soil_bps != 0
            || e.salinity_bps != 0
            || e.control_bps != 0
            || e.loyalty_bps != 0
            || e.treasury_delta != 0
            || e.legitimacy_bps != 0
            || e.unity_bps != 0
            || e.radicals_bps != 0
            || e.loyalists_bps != 0
            || e.era_score != 0
            || e.civic_points != 0
            || e.slave_delta != 0
            || e.corvee_delta != 0
            || e.piety_bps != 0
            || e.cowrie_delta != 0
            || e.timber_delta != 0
            || e.stone_delta != 0
            || e.copper_delta != 0
            || e.tin_delta != 0
            || e.army_org_bps != 0
            || e.trust_bps != 0
            || e.token_upgrade
            || e.build_canal
            || e.build_drainage
            || e.build_pottery
            || e.build_fort
            || e.upgrade_road
            || e.build_wonder
    }

    #[test]
    fn catalog_has_540_unique_pre_feudal_actions_with_real_effects() {
        let all = all_stage1_actions();
        assert_eq!(all.len(), 540, "expected exactly 540 Stage-1 actions");

        let mut ids = BTreeSet::new();
        let mut titles = BTreeSet::new();
        let mut per_domain: BTreeMap<Stage1Domain, usize> = BTreeMap::new();
        let forbidden = [
            "分封",
            "采邑",
            "骑士",
            "庄园领主",
            "蒸汽机",
            "火药",
            "科举",
            "铁炮",
            "铁路",
            "火绳枪",
            "公爵",
            "封臣",
            "骑士团",
            "资本主义",
            "包铁",
            "铁犁",
            "铁剑",
            "铁甲",
            "钢铁",
            "铸铁",
            "封建",
            "诸侯",
            "郡县",
            "皇帝",
            "丞相",
            "纸币",
            "印刷",
            "指南针",
            "丝绸之路",
            "瓷器",
            "马镫",
            "叛藩",
            "附庸",
            "骑兵",
            "汇票",
            "银两",
            "弓弩",
            "弩台",
            "纹章",
            "商帮",
            "南洋",
        ];

        for a in all {
            assert!(ids.insert(a.id), "duplicate action id: {}", a.id);
            assert!(
                titles.insert(a.title_zh),
                "duplicate title: {} ({})",
                a.title_zh,
                a.id
            );
            assert!(!a.title_zh.trim().is_empty(), "empty title on {}", a.id);
            assert!(!a.desc_zh.trim().is_empty(), "empty desc on {}", a.id);
            assert!(a.phase <= 5, "invalid phase {} on {}", a.phase, a.id);
            assert!(a.cooldown_q >= 1, "cooldown must be >= 1 on {}", a.id);
            assert!(
                a.treasury_cost >= 0 && a.grain_cost_t >= 0 && a.corvee_cost >= 0,
                "negative cost on {}",
                a.id
            );
            assert!(
                !(a.treasury_cost > 0 && a.effect.treasury_delta < 0),
                "double-charged treasury on {} (tc={}, tr={})",
                a.id,
                a.treasury_cost,
                a.effect.treasury_delta
            );
            if a.treasury_cost == 0
                && a.grain_cost_t == 0
                && a.corvee_cost == 0
                && a.effect.treasury_delta > 0
            {
                assert!(
                    a.effect.slave_delta < 0
                        || a.effect.corvee_delta < 0
                        || a.effect.timber_delta < 0
                        || a.effect.stone_delta < 0
                        || a.effect.copper_delta < 0
                        || a.effect.tin_delta < 0
                        || a.effect.grain_delta_t < 0,
                    "unchecked zero-cost free treasury loop on {}",
                    a.id
                );
            }
            assert!(has_any_real_effect(a), "no-op action {}", a.id);
            for bad in forbidden {
                assert!(
                    !a.title_zh.contains(bad) && !a.desc_zh.contains(bad),
                    "anachronism '{bad}' found in {} ({}): {}",
                    a.id,
                    a.title_zh,
                    a.desc_zh
                );
            }
            *per_domain.entry(a.domain).or_insert(0) += 1;
        }

        for d in Stage1Domain::ALL {
            assert_eq!(
                per_domain.get(&d).copied().unwrap_or(0),
                45,
                "domain {:?} should have exactly 45 actions",
                d
            );
        }
        assert!(find_stage1_action("S1-001").is_some());
        assert!(find_stage1_action("S1-540").is_some());
        assert!(find_stage1_action("S1-541").is_none());
    }
}
