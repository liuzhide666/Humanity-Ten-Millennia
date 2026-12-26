//! Stable wire identities. Input order never grants priority. Only the runtime decides when
//! commands become eligible; payloads are interpreted as of that quarter, not at submission.
use super::Order;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};

// All generated IDs survive Godot's JSON double representation exactly. Separate explicit,
// legacy and engine-generated namespaces. Invalid explicit IDs never become engine IDs.
pub(super) const ENGINE_START: u64 = 1 << 51;
const LEGACY_START: u64 = 1 << 50;
type Envelope = (u64, Order);
#[derive(Default)]
pub(super) struct Orders {
    inbox: BTreeMap<u64, BTreeMap<u64, BTreeSet<Order>>>,
    identities: BTreeMap<u64, Option<Order>>,
    scheduled: BTreeMap<u64, Vec<Envelope>>,
    pub log: Vec<Value>,
}

impl Orders {
    pub fn new(rows: &[Order]) -> Result<Self, String> {
        let mut out = Self::default();
        for row in rows {
            let id = if let Some(id) = row.command_id {
                id
            } else {
                // Legacy input is a content-addressed intent. If two distinct payloads ever
                // hash to the same truncated ID they are rejected, not merged or renumbered.
                // Preserve the V4 identity of unextended legacy requests.
                let encoded = if row.destination.is_none() && row.threshold_bps.is_none() {
                    serde_json::to_vec(&(row.q, &row.action, row.value, row.situation_id))
                } else {
                    serde_json::to_vec(&(
                        row.q,
                        &row.action,
                        row.value,
                        row.situation_id,
                        row.destination,
                        row.threshold_bps,
                    ))
                }
                .map_err(|e| e.to_string())?;
                let hash = Sha256::digest(encoded);
                LEGACY_START
                    | (u64::from_be_bytes(hash[..8].try_into().unwrap()) & (LEGACY_START - 1))
            };
            let sent = row.submitted_q.unwrap_or(0);
            if sent > 2000 {
                return Err("submission beyond simulation horizon".to_string());
            }
            out.inbox
                .entry(sent)
                .or_default()
                .entry(id)
                .or_default()
                .insert(row.clone());
        }
        Ok(out)
    }

    pub fn admit(&mut self, now: u64, receipts: &mut Vec<Value>) -> bool {
        let Some(submissions) = self.inbox.remove(&now) else {
            return false;
        };
        let mut takeover = false;
        for (id, orders) in submissions {
            // A spoofed engine/legacy number must not invalidate a legitimate legacy row.
            let conflict = orders
                .iter()
                .filter(|o| o.command_id.is_none() || id < LEGACY_START)
                .count()
                > 1;
            for order in orders {
                let mut record = json!({"id":id,"q":order.q,"action":order.action,"submitted_q":now,"stage":"RuntimeSchedule"});
                let control = order.action == "takeover_now";
                let reason = if id == 0 {
                    Some("ZeroCommandId")
                } else if order.command_id.is_some() && id >= LEGACY_START {
                    Some("ReservedCommandId")
                } else if conflict {
                    self.identities.entry(id).or_insert(None);
                    Some("DuplicateIdPayloadMismatch")
                } else if let Some(prior) = self.identities.get(&id) {
                    if prior.as_ref().is_some_and(|old| {
                        old.q == order.q
                            && old.action == order.action
                            && old.value == order.value
                            && old.situation_id == order.situation_id
                            && old.destination == order.destination
                            && old.threshold_bps == order.threshold_bps
                    }) {
                        record["status"] = json!("RetryAcknowledged");
                        self.log.push(record);
                        continue;
                    }
                    Some("DuplicateIdPayloadMismatch")
                } else if control {
                    if order.command_id.is_none() || order.submitted_q.is_none() {
                        Some("MissingControlIdentity")
                    } else if order.q != now || now == 0 {
                        Some("WrongQuarter")
                    } else if order.value != 1
                        || order.destination.is_some()
                        || order.threshold_bps.is_some()
                        || order.situation_id.is_some()
                    {
                        Some("ValueOutOfBounds")
                    } else {
                        None
                    }
                } else if order.q <= now {
                    Some("WrongQuarter")
                } else {
                    None
                };
                if let Some(why) = reason {
                    record["reason"] = json!(why);
                    record["status"] = json!("Rejected");
                    receipts.push(record.clone());
                } else if control {
                    record["stage"] = json!("RuntimeControl");
                    record["status"] = json!("TakeoverApplied");
                    record["reason"] = json!("ManualTakeover");
                    self.identities.insert(id, Some(order));
                    receipts.push(record.clone());
                    takeover = true;
                } else {
                    record["reason"] = json!("AwaitingEffectiveQuarter");
                    record["status"] = json!("Queued");
                    self.identities.insert(id, Some(order.clone()));
                    self.scheduled.entry(order.q).or_default().push((id, order));
                }
                self.log.push(record);
            }
        }
        takeover
    }
    pub fn resume(&mut self, q: u64, paused: bool, receipts: &mut Vec<Value>) -> bool {
        let mut resumed = false;
        if let Some(due) = self.scheduled.get_mut(&q) {
            due.sort_unstable();
            due.retain(|(id,o)|{
                if o.action!="resume" {return true}
                let allowed=paused && !resumed && o.value==1;
                receipts.push(json!({"id":id,"q":q,"action":o.action,"submitted_q":o.submitted_q.unwrap_or(0),
                   "status":if allowed {"Resumed"}else{"Rejected"},
                   "reason":if allowed{"ManualTakeover"}else if o.value!=1{"ValueOutOfBounds"}else{"NotPaused"}}));
                resumed|=allowed;
                false
            });
        }
        resumed
    }
    pub fn due(&mut self, q: u64) -> Vec<Envelope> {
        self.scheduled.remove(&q).unwrap_or_default()
    }
    pub fn pending(&self, receipts: &mut Vec<Value>) {
        for rows in self.scheduled.values() {
            for (id, o) in rows {
                receipts.push(json!({"id":id,"q":o.q,"action":o.action,"submitted_q":o.submitted_q.unwrap_or(0),
                 "status":"Queued","reason":"AwaitingEffectiveQuarter","stage":"RuntimeSchedule"}));
            }
        }
    }
}
