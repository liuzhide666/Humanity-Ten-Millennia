//! Observer wire only. The science and CSV serializers retain their original representations.

use crate::{runtime::QuarterRecord, worker::JournalPage};
use civ_protocol::render::{JOURNAL_INTEGER_ENCODING, QUARTER_TELEMETRY_V2};
use serde::{Serialize, Serializer, ser::SerializeStruct};
use serde_json::{Value, json};

fn amount(value: impl Into<i128>) -> Result<String, &'static str> {
    let value = value.into();
    if value < 0 {
        return Err("negative amount in committed quarter telemetry");
    }
    Ok(value.to_string())
}

pub(crate) fn quarter_wire(q: &QuarterRecord) -> Result<Value, &'static str> {
    let l = &q.ledgers;
    let r = &q.row;
    let settlement_telemetry = q
        .settlement_telemetry
        .iter()
        .map(|(id, t)| {
            Ok(json!([id.to_string(), {
                "last_births": amount(t.last_births)?,
                "last_deaths": amount(t.last_deaths)?,
                "kcal_intake_per_cap_day": t.kcal_intake_per_cap_day,
                "last_build_split": t.last_build_split,
            }]))
        })
        .collect::<Result<Vec<_>, &'static str>>()?;
    Ok(json!({
        "quarter": q.quarter,
        "public_reserve": q.public_reserve,
        "row": {
            "quarter": r.quarter,
            "year_offset": r.year_offset,
            "season": r.season,
            "total_pop": amount(r.total_pop)?,
            "births": amount(r.births)?,
            "deaths": amount(r.deaths)?,
            "total_grain_g": amount(l.grain_after_g)?,
            "pop_err": r.pop_err.to_string(),
            "grain_err_g": r.grain_err_g.to_string(),
            "grain_scarcity_index": r.grain_scarcity_index,
            "pop_weighted_kcal_day": r.pop_weighted_kcal_day,
            "distinct_archetypes_count": r.distinct_archetypes_count,
        },
        "ledgers": {
            "pop_before": amount(l.pop_before)?,
            "pop_after": amount(l.pop_after)?,
            "births": amount(l.births)?,
            "deaths": amount(l.deaths)?,
            "migrations": l.migrations.to_string(),
            "grain_before_g": amount(l.grain_before_g)?,
            "grain_after_g": amount(l.grain_after_g)?,
            "produced_g": amount(l.produced_g)?,
            "consumed_g": amount(l.consumed_g)?,
            "spoiled_g": amount(l.spoiled_g)?,
            "market_demand_g": amount(l.market_demand_g)?,
            "market_supply_g": amount(l.market_supply_g)?,
            "traded_g": amount(l.traded_g)?,
        },
        "settlement_telemetry": settlement_telemetry,
        "observations": q.observations,
    }))
}

impl Serialize for JournalPage {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        let quarters = self
            .quarters
            .iter()
            .map(quarter_wire)
            .collect::<Result<Vec<_>, _>>()
            .map_err(serde::ser::Error::custom)?;
        let mut page = serializer.serialize_struct("QuarterTelemetryV2Page", 6)?;
        page.serialize_field("protocol", QUARTER_TELEMETRY_V2)?;
        page.serialize_field("integer_encoding", JOURNAL_INTEGER_ENCODING)?;
        page.serialize_field("next_quarter", &self.next_quarter)?;
        page.serialize_field("next_event", &self.next_event)?;
        page.serialize_field("quarters", &quarters)?;
        page.serialize_field("events", &self.events)?;
        page.end()
    }
}
