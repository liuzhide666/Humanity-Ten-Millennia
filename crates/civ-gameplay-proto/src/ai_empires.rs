//! Autonomous multi-polity AI controller driving all non-player empires and rebel states.
//!
//! Each quarter every AI-enabled polity deterministically evaluates:
//! 1. Crisis response & historical event choice.
//! 2. HoI4 National Focus selection weighted by personality and urgency.
//! 3. Vic3 Law enactment proposals aligned to dominant stratum / crisis.
//! 4. Local economic investments (canals, roads, forts, granaries, PM upgrades).
//! 5. Vic3 trade route creation for expensive scarce goods.
//! 6. Diplomatic plays, alliances, famine relief, war mobilization, posture, and peace offers.

use crate::causal_world::{CausalCommand, StrategyWorldV2};
use crate::diplomacy_war_secession::{
    AiPersonality, PeaceTerms, PlayDemand, WarPosture, ai_peace_acceptance,
};
use crate::events_epochs_civ::find_event;
use crate::politics_vic3::ALL_LAW_SLOTS;
use crate::v2_mechanics::{LawSlot, StratumKind};
use civ_protocol::v2::StrategicGood;

/// Run one deterministic AI decision pass for every AI-enabled polity.
pub fn run_ai_quarter(world: &mut StrategyWorldV2) {
    let polity_ids: Vec<u64> = world
        .polities
        .iter()
        .filter(|(_, p)| p.ai_enabled)
        .map(|(&id, _)| id)
        .collect();

    for pid in polity_ids {
        // Skip dead/annexed polities with no nodes.
        let owned_nodes: Vec<u64> = world
            .nodes
            .iter()
            .filter(|(_, n)| n.owner_polity == pid)
            .map(|(&sid, _)| sid)
            .collect();
        if owned_nodes.is_empty() {
            continue;
        }
        let Some(pol_snap) = world.polities.get(&pid).cloned() else {
            continue;
        };

        // 1. Resolve any pending historical event deterministically.
        if let Some(ref evt_id) = pol_snap.active_event_id
            && let Some(evt) = find_event(evt_id)
        {
            let best_idx = (0..3)
                .max_by_key(|&i| {
                    let c = &evt.choices[i];
                    c.era_score * 5 + c.unity_bps / 20 + c.legitimacy_bps / 20 - c.radicals_bps / 15
                        + c.treasury / 10
                })
                .unwrap_or(0);
            let _ = world.apply_command_as(
                pid,
                CausalCommand::ResolveEvent {
                    event_id: evt_id.clone(),
                    choice_idx: best_idx,
                },
            );
        }

        let avg_grain: i64 = owned_nodes
            .iter()
            .map(|sid| world.nodes[sid].grain_stock_g)
            .sum::<i64>()
            / (owned_nodes.len() as i64).max(1);
        let famine_urgent = avg_grain < 14_000_000;
        let in_war = world
            .wars
            .iter()
            .any(|w| w.attackers.contains(&pid) || w.defenders.contains(&pid));
        let low_unity = pol_snap.unity_bps < 5000 || pol_snap.politics.radicals_bps > 4000;

        // 2. Pick National Focus if idle.
        if pol_snap.focus.active_id.is_none()
            && let Some(next_focus) = pol_snap.focus.pick_ai_focus(
                pol_snap.personality.preferred_focus_branch(),
                famine_urgent,
                in_war,
                low_unity,
            )
        {
            let _ = world.apply_command_as(
                pid,
                CausalCommand::SelectFocus {
                    focus_id: next_focus.to_string(),
                },
            );
        }

        // 3. Propose a law if none active, cooldown 0, and legitimacy >= 25%.
        if pol_snap.politics.active_enactment.is_none()
            && pol_snap.politics.cancel_cooldown_q == 0
            && pol_snap.legitimacy_bps >= 3000
            && world.quarter_index.is_multiple_of(2)
        {
            let target_slot = match (famine_urgent, in_war, pol_snap.personality) {
                (true, _, _) => Some(LawSlot::Storage),
                (_, true, _) => Some(LawSlot::Military),
                (_, _, AiPersonality::Mercantile | AiPersonality::Maritime) => Some(LawSlot::Trade),
                (_, _, AiPersonality::Scholarly) => Some(LawSlot::Education),
                (_, _, AiPersonality::Hegemonic) => Some(LawSlot::Power),
                _ => ALL_LAW_SLOTS
                    .iter()
                    .copied()
                    .find(|&s| pol_snap.politics.tier_of(s) < 2),
            };
            if let Some(slot) = target_slot {
                let cur_tier = pol_snap.politics.tier_of(slot);
                if cur_tier < 2 {
                    let _ = world.apply_command_as(
                        pid,
                        CausalCommand::StartLawEnactment {
                            slot,
                            target_tier: cur_tier + 1,
                        },
                    );
                }
            }
        }

        // 4. Local development actions (throttle to every 4 quarters to avoid spam).
        if world.quarter_index % 4 == (pid % 4) {
            if let Some(&target_node) = owned_nodes
                .iter()
                .find(|&&sid| !world.nodes[&sid].has_canal)
                && pol_snap.treasury >= 140
            {
                let _ = world.apply_command_as(
                    pid,
                    CausalCommand::IrrigateAndFortifyGranary {
                        settlement_id: target_node,
                    },
                );
            } else if let Some(&road_node) = owned_nodes.iter().find(|&&sid| {
                matches!(
                    world.nodes[&sid].road_tier,
                    crate::v2_mechanics::RoadTier::Trail
                        | crate::v2_mechanics::RoadTier::PackedEarth
                )
            }) && pol_snap.treasury >= 120
            {
                let _ = world.apply_command_as(
                    pid,
                    CausalCommand::UpgradeRoad {
                        settlement_id: road_node,
                    },
                );
            }
            if low_unity && pol_snap.politics.radicals_bps > 5000 {
                let _ = world.apply_command_as(
                    pid,
                    CausalCommand::SuppressMovement {
                        stratum: StratumKind::Peasants,
                    },
                );
            }
        }

        // 5. Dynamic trade route for scarce goods.
        if world.quarter_index % 6 == (pid % 6)
            && world.trade_routes.len() < 18
            && let Some(needed) = pol_snap.market.most_needed_good()
            && needed != StrategicGood::Grain
            && let Some(&partner) = world
                .polities
                .keys()
                .find(|&&other| other != pid && !world.are_at_war(pid, other))
        {
            let _ = world.apply_command_as(
                pid,
                CausalCommand::EstablishTradeRoute {
                    peer_polity: partner,
                    good: needed,
                },
            );
        }

        // 6. War management: mobilize troops when at war, demobilize when peaceful.
        if in_war {
            for &sid in owned_nodes.iter().take(2) {
                let troops = world.nodes[&sid].army.total_troops();
                if troops < 30 {
                    let _ = world.apply_command_as(
                        pid,
                        CausalCommand::MobilizeCohort {
                            settlement_id: sid,
                            troops: 20,
                        },
                    );
                }
            }
            // Check peace offer if warscore is extreme or exhaustion high.
            let war_ids: Vec<(u64, bool, i64, i64, i64)> = world
                .wars
                .iter()
                .filter(|w| w.attackers.contains(&pid) || w.defenders.contains(&pid))
                .map(|w| {
                    let is_att = w.attackers.contains(&pid);
                    let my_ws = if is_att {
                        w.warscore_bps
                    } else {
                        -w.warscore_bps
                    };
                    let my_ex = if is_att {
                        w.attacker_exhaustion_bps
                    } else {
                        w.defender_exhaustion_bps
                    };
                    let opp_ex = if is_att {
                        w.defender_exhaustion_bps
                    } else {
                        w.attacker_exhaustion_bps
                    };
                    (w.id, is_att, my_ws, my_ex, opp_ex)
                })
                .collect();
            for (wid, _is_att, my_ws, my_ex, opp_ex) in war_ids {
                if my_ws >= 4800 || my_ex >= 6500 {
                    let terms = if my_ws >= 5200 {
                        PeaceTerms::AnnexOccupied
                    } else if my_ws >= 2800 {
                        PeaceTerms::WarReparations
                    } else {
                        PeaceTerms::WhitePeace
                    };
                    if ai_peace_acceptance(my_ws, opp_ex, terms) >= 0 || my_ex >= 7500 {
                        let _ = world.apply_command_as(
                            pid,
                            CausalCommand::OfferPeace { war_id: wid, terms },
                        );
                    }
                } else {
                    let posture = if my_ws >= 1000 {
                        WarPosture::Besiege
                    } else if my_ex > 4500 {
                        WarPosture::Defend
                    } else {
                        WarPosture::Advance
                    };
                    let _ = world.apply_command_as(
                        pid,
                        CausalCommand::SetWarPosture {
                            war_id: wid,
                            posture,
                        },
                    );
                }
            }
        } else if world.quarter_index.is_multiple_of(4) {
            // Peaceful AI keeps modest garrisons and demobilizes excess war levies.
            for &sid in &owned_nodes {
                if world.nodes[&sid].army.total_troops() > 25 {
                    let _ = world.apply_command_as(
                        pid,
                        CausalCommand::DemobilizeCohort { settlement_id: sid },
                    );
                }
            }
        }

        // 7. Aggressive/ambitious AI periodically initiates a Vic3 Diplomatic Play!
        if !in_war
            && world.quarter_index >= 12
            && world.quarter_index % 16 == (pid % 16)
            && world
                .diplomatic_plays
                .iter()
                .filter(|p| !p.resolved)
                .count()
                < 3
            && matches!(
                pol_snap.personality,
                AiPersonality::Hegemonic | AiPersonality::Nomadic | AiPersonality::Revolutionary
            )
            && let Some(target_id) = world.polities.keys().copied().find(|&other| {
                other != pid
                        && other != 1 // give player breathing room unless player provokes or later
                        && world.nodes.values().any(|n| n.owner_polity == other)
                        && !world.are_allied(pid, other)
                        && !world.are_at_war(pid, other)
            })
        {
            let demand = match pol_snap.personality {
                AiPersonality::Nomadic => PlayDemand::ForceTribute,
                _ => PlayDemand::CedeFrontier,
            };
            let _ = world.apply_command_as(
                pid,
                CausalCommand::StartDiplomaticPlay {
                    target_polity: target_id,
                    demand,
                },
            );
        }

        // 8. Periodically send relief to the neediest non-war famine-struck peer
        // (preferring allies or trust >= 3000, strictly requiring peer avg_grain < 18M).
        if world.quarter_index % 12 == (pid % 12)
            && avg_grain > 24_000_000
            && world
                .nodes
                .get(&pol_snap.capital_node)
                .is_some_and(|n| n.grain_stock_g >= 1_000_000)
            && let Some(peer) = world
                .polities
                .keys()
                .copied()
                .filter(|&other| other != pid && !world.are_at_war(pid, other))
                .filter_map(|other| {
                    let other_nodes: Vec<i64> = world
                        .nodes
                        .values()
                        .filter(|n| n.owner_polity == other)
                        .map(|n| n.grain_stock_g)
                        .collect();
                    if other_nodes.is_empty() {
                        return None;
                    }
                    let peer_avg = (other_nodes.iter().copied().map(i128::from).sum::<i128>()
                        / (other_nodes.len() as i128))
                        .clamp(i128::from(i64::MIN), i128::from(i64::MAX))
                        as i64;
                    if peer_avg >= 18_000_000 {
                        return None;
                    }
                    let key = if pid <= other {
                        (pid, other)
                    } else {
                        (other, pid)
                    };
                    let rel = world.pairwise_relations.get(&key);
                    let trusted = rel.is_some_and(|r| r.allied || r.trust_bps >= 3000);
                    Some((!trusted, peer_avg, other))
                })
                .min()
                .map(|(_, _, other)| other)
        {
            let _ = world.apply_command_as(
                pid,
                CausalCommand::SendFamineRelief {
                    peer_polity: peer,
                    grain_g: 1_000_000,
                },
            );
        }

        // 9. Stage-1 (6000 BCE pre-feudal) decrees: advance society naturally based on personality.
        if world.quarter_index % 3 == (pid % 3) {
            use crate::v3_stage1_catalog::all_stage1_actions;
            use crate::v3_stage1_types::Stage1Domain;
            let pref_domain = match (famine_urgent, in_war, pol_snap.personality) {
                (true, _, _) => Stage1Domain::AgriSoil,
                (_, true, _) => Stage1Domain::MilitaryWar,
                (_, _, AiPersonality::Agrarian) => Stage1Domain::HydraulicStore,
                (_, _, AiPersonality::Hegemonic) => Stage1Domain::SlaveryCorvee,
                (_, _, AiPersonality::Mercantile | AiPersonality::Maritime) => {
                    Stage1Domain::BarterTrade
                }
                (_, _, AiPersonality::Scholarly) => Stage1Domain::RitualCalendar,
                (_, _, AiPersonality::Nomadic) => Stage1Domain::ForageDomestic,
                (_, _, AiPersonality::Revolutionary) => Stage1Domain::TribalLaw,
            };
            let cap_sid = pol_snap.capital_node;
            let cap_owned = world
                .nodes
                .get(&cap_sid)
                .is_some_and(|n| n.owner_polity == pid);
            if cap_owned {
                let cap_grain_t = world.nodes[&cap_sid].grain_stock_g / 1_000_000;
                let stock_of = |g: StrategicGood| -> i64 {
                    pol_snap.market.goods.get(&g).map(|x| x.stock).unwrap_or(0)
                };
                let is_eligible = |a: &&crate::v3_stage1_types::Stage1ActionDef| -> bool {
                    let e = &a.effect;
                    let need_t = a.treasury_cost.saturating_add((-e.treasury_delta).max(0));
                    let need_c = a.corvee_cost.saturating_add((-e.corvee_delta).max(0));
                    let need_g = a.grain_cost_t.saturating_add((-e.grain_delta_t).max(0));
                    let need_slv = (-e.slave_delta).max(0);
                    a.phase <= pol_snap.stage1.stage1_phase.saturating_add(1)
                        && !pol_snap.stage1.cooldowns.contains_key(a.id)
                        && !pol_snap.stage1.executed_ids.contains(a.id)
                        && !(e.build_wonder && world.nodes[&cap_sid].has_wonder)
                        && pol_snap.treasury >= need_t
                        && pol_snap.stage1.corvee_pool >= need_c
                        && pol_snap.stage1.slaves_total >= need_slv
                        && cap_grain_t >= need_g
                        && stock_of(StrategicGood::Timber) >= (-e.timber_delta).max(0)
                        && stock_of(StrategicGood::StoneClay) >= (-e.stone_delta).max(0)
                        && stock_of(StrategicGood::Copper) >= (-e.copper_delta).max(0)
                        && stock_of(StrategicGood::Tin) >= (-e.tin_delta).max(0)
                };
                let target_act = all_stage1_actions()
                    .iter()
                    .find(|a| a.domain == pref_domain && is_eligible(a))
                    .or_else(|| all_stage1_actions().iter().find(is_eligible));
                if let Some(act) = target_act {
                    let peer = world
                        .polities
                        .keys()
                        .copied()
                        .find(|&other| other != pid)
                        .unwrap_or(1);
                    let _ = world.apply_command_as(
                        pid,
                        CausalCommand::ExecuteStage1Action {
                            action_id: act.id.to_string(),
                            settlement_id: cap_sid,
                            peer_polity: peer,
                        },
                    );
                }
            }
        }
    }
}
