//! Quarter-level evidence for the isolated council. No writes and no core RNG access.
use super::{ai_planner::*, decision::*, ledger::*, topology::*};
use civ_core::runtime::World;
use serde_json::{Value, json};

/// These are *prototype* action points, not labor or food: no claim on the scientific ledger.
pub const CAPACITY: i64 = 8;
pub fn cost(payload: &DecisionPayload) -> i64 {
    match payload {
        DecisionPayload::ProposeInstitutionalDecree { .. } => 3,
        DecisionPayload::ProposeCouncilDecree { measure, .. } => measure.cost(),
        DecisionPayload::SetCorridorIntent { .. } => 2,
        DecisionPayload::ConfigureAutomation { .. } => 0,
        _ => 1,
    }
}

pub fn parameters() -> Value {
    json!({
        "schema":"RIVER-COUNCIL-5",
        "chapter":{"streak_required":crate::runtime::CHAPTER_Q,"requires":["completed_agenda","agenda_still_met","exchange_ready"],"agriculture":["cultivation_ready","residential_ready"],"autonomy":["policy_ready","charter_ready"]},
        "situations":{"model":"MedianHalfLife","food_evidence":"same-site deficit and both coverage measures below 2 quarters; all sites observed","while_triggered_modifier_bps":[0,-600,400],"cooldown_q":[8,12]},
        "docket":{"scope":"SHADOW_ONLY","works":["housing","granary","road","ford","irrigation","site_survey"],"duration_work":[2,3,3,4,5,4],"vote_cost":[3,3,3,4,4,3],"labor_min_bps":100,"labor_change_max_bps":8000,"initial_labor":[4400,1600,1200,1400,800,600],"knowledge_cap":100,"milestone":24,"office_review_period":4,"contribution_max_bps":2500,"material_effect":false},"scope":"HYPOTHESES_SHADOW_ONLY",
        "effort":{"cap":CAPACITY,"per_quarter":1,"reserve":1,"institution":3,"link":2,"respond":1,"automation":0},
        "forecast":{"flow":"previous observation repeated, fixed population, grain-only upper demand","grams_per_person":"ceil(n*187062500/3400) total","in_store_loss_bps":200,"overflow_loss_bps":1500,"horizons":[4,8,12],"order":["production","net_market","consumption","two_tier_loss"]},
        "thresholds":{"minimum_legitimacy_bps":2500,"movement_exception_bps":2500,"initial_guardrail_bps":10000,"ai_relative_switch_bps":1500,"minimum_dwell_q":4,"welfare_gap_bps":1500,"alert_gap_q":4,"agenda_increment_bps":500,"agenda_decline_bps":100},
        "ai":{"route":"minimum seasonal cost, then destination ID","study_benefit":[7200,1200],"study_cost":1100,"study_risk":350,"research_order":[1,2,3],"no_spend_on_held_target":true},"features":{"trade_price_spread":null,"corridor_congestion":null,"real_world_transfers":false}
    })
}

pub fn ledger(
    world: &World,
    previous: &FrozenWorldView,
    current: &FrozenWorldView,
    id: SettlementId,
) -> Result<Value, String> {
    let before = &previous.settlements[&id];
    let now = &current.settlements[&id];
    let observed = world
        .history()
        .last()
        .and_then(|x| x.observations.as_ref())
        .and_then(|o| o.settlements.iter().find(|s| s.id == id.0))
        .ok_or("no quarter observation")?;
    let n = |s: &str| {
        s.parse::<i64>()
            .map_err(|_| "non-integer frozen observation")
    };
    let production = n(&observed.grain_produced_g)?;
    let inflow = n(&observed.market_in_g)?;
    let outflow = n(&observed.market_out_g)?;
    let eaten = n(&observed.grain_consumed_g)?;
    let spoiled = n(&observed.grain_spoiled_g)?;
    let births = n(&observed.births)?;
    let deaths = n(&observed.deaths)?;
    let migration = now
        .last_net_migration
        .ok_or("missing migration observation")?;
    let net = inflow.checked_sub(outflow).ok_or("market overflow")?;
    let factors = [
        ("production", production),
        ("market_net", net),
        (
            "consumption",
            eaten.checked_neg().ok_or("consumption overflow")?,
        ),
        ("spoilage", spoiled.checked_neg().ok_or("loss overflow")?),
    ];
    let final_g = factors
        .iter()
        .fold(i128::from(before.grain_stock_g), |stock, (_, delta)| {
            stock + i128::from(*delta)
        });
    let final_pop = i128::from(before.population) + i128::from(births) - i128::from(deaths)
        + i128::from(migration);
    let reconciled =
        final_g == i128::from(now.grain_stock_g) && final_pop == i128::from(now.population);
    if !reconciled {
        return Err(format!(
            "quarter {} observation failed to reconcile on S{}",
            current.quarter, id.0
        ));
    }
    let components = factors
        .into_iter()
        .map(|(label, delta)| CausalFactor {
            label: label.into(),
            delta,
            evidence_kind: "DIRECT_LEDGER_COMPONENT".into(),
        })
        .collect::<Vec<_>>();
    let fc = evaluate_settlement_forecast(now);
    Ok(
        json!({"source":"QuarterObservations.SettlementQuarterView","settlement":id,"quarter":current.quarter,
        "opening_g":before.grain_stock_g, "closing_g":now.grain_stock_g, "production_g":production,
        "inflow_g":inflow,"outflow_g":outflow,"spoilage_g":spoiled,"consumption_g":eaten,
        "capacity_g":now.granary_cap_g,"theoretical_next_demand_g":fc.theoretical_demand_g,
        "opening_population":before.population,"closing_population":now.population,"births":births,"deaths":deaths,
        "kcal_per_day":observed.kcal_per_person_day,"net_migration":migration,
        "migration_evidence":"CORRELATED_OBSERVATION","migration_scope":"direct for population; no inferred cause of food changes",
        "workers":observed.actual_workers,"labor_target":observed.labor_target,"components":components,
        "top_factors":top_three_causes(components.clone()),"reconciled":reconciled}),
    )
}

/// Positive gap = a directly connected neighbor reports higher kcal per capita than home.
/// This is an explicitly limited research proxy for welfare, not a bilateral trade price.
pub fn welfare_gap(
    world: &World,
    topology: &GovernanceTopology,
    home: SettlementId,
) -> Option<i64> {
    let settlements = &world.history().last()?.observations.as_ref()?.settlements;
    let own = settlements
        .iter()
        .find(|s| s.id == home.0)?
        .kcal_per_person_day?;
    if !own.is_finite() || own <= 0.0 {
        return None;
    }
    let neighbor = settlements
        .iter()
        .filter(|s| topology.is_neighbor(home, SettlementId(s.id)))
        .filter_map(|s| s.kcal_per_person_day)
        .filter(|n| n.is_finite())
        .max_by(f64::total_cmp)?;
    Some(
        (((neighbor - own) / own) * 10000.)
            .round()
            .clamp(0., 100_000.) as i64,
    )
}

pub fn display_history(history: &[Value], budget: usize) -> Vec<LedgerPoint> {
    let raw = history
        .iter()
        .filter_map(|h| {
            Some(LedgerPoint {
                quarter: h["q"].as_u64()?,
                value: h["grain_g"].as_i64()?,
                is_crisis_event: h["event"].as_str().is_some_and(|s| !s.is_empty()),
                is_policy_event: h["decisions"].as_array().is_some_and(|a| !a.is_empty()),
            })
        })
        .collect::<Vec<_>>();
    lttb_with_mandatory_pins(&raw, budget)
}
