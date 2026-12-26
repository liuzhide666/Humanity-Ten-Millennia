//! Immutable SAVE V2 capture, and replay-based verification for the approved six-site game.
//! No storage backend, file access or UI types in this module.
use crate::{
    Checked,
    runtime::{CancelToken, World},
};
use civ_protocol::{
    authority::{REGISTRY_SHA256, RNG_VERSION},
    command::{COMMAND_PROTOCOL, PlayerCommand, Receipt},
    model::{MODEL_ID, Snapshot},
    numeric::{canonical, py_hex, sha256},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value as V, json};

#[derive(Clone, Serialize, Deserialize)]
#[serde(tag = "kind", deny_unknown_fields)]
enum Input {
    Submit {
        command: PlayerCommand,
    },
    Cancel {
        #[serde(with = "civ_protocol::command::canonical_id")]
        id: u64,
    },
    Fork {
        #[serde(with = "civ_protocol::command::canonical_id")]
        id: u64,
    },
}
#[derive(Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Intent {
    quarter: u64,
    input: Input,
    response: Option<Receipt>,
}

#[derive(Clone)]
pub struct RecordedWorld {
    world: World,
    origin: u64,
    log: Vec<Intent>,
    snapshots: Vec<String>,
    legacy: Option<(V, String)>,
    missing: u64,
}
fn id(v: &V) -> Checked<u64> {
    let raw = v.as_str().ok_or("missing ID")?;
    let n = raw.parse::<u64>().map_err(|e| e.to_string())?;
    if n.to_string() != raw {
        return Err("invalid decimal identity".into());
    }
    Ok(n)
}
fn floats(v: &mut V) -> Checked<()> {
    match v {
        V::Number(n) if n.is_f64() => *v = V::String(py_hex(n.as_f64().ok_or("invalid float")?)?),
        V::Array(a) => {
            for x in a {
                floats(x)?
            }
        }
        V::Object(o) => {
            for x in o.values_mut() {
                floats(x)?
            }
        }
        _ => (),
    }
    Ok(())
}
fn digest(v: &V) -> String {
    sha256(canonical(v))
}
impl RecordedWorld {
    /// Reconstruct the desktop's submit-only intent stream on an I/O thread.
    /// A non-replayable input, partial history or a different origin fails closed.
    pub fn from_view(w: &World) -> Checked<Self> {
        if w.world_id() != 1
            || w.parent_world_id().is_some()
            || w.history().len() as u64 != w.tick()
            || !w.can_observe()
            || w.tick() > 2000
        {
            return Err("incompatible desktop observation".into());
        }
        let mut r = Self::new(1, w.config().world_seed)?;
        let mut seen = std::collections::BTreeSet::new();
        for event in w.command_events() {
            if seen.insert(event.command.command_id) {
                let n = event
                    .receipt
                    .quarter
                    .checked_sub(r.world.tick())
                    .ok_or("event order")?;
                r.advance(n)?;
                if r.submit(event.command.clone())? != event.receipt {
                    return Err("receipt differs".into());
                }
            }
        }
        r.advance(
            w.tick()
                .checked_sub(r.world.tick())
                .ok_or("intent after capture")?,
        )?;
        if w.snapshot()?.hashes != r.world.snapshot()?.hashes
            || w.command_events() != r.world.command_events()
        {
            return Err("command history or science differs".into());
        }
        for (x, y) in w.history().iter().zip(r.world.history()) {
            let encode = |row: &crate::runtime::QuarterRecord| {
                serde_json::to_vec(&(row, &row.rng)).map_err(|e| e.to_string())
            };
            if encode(x)? != encode(y)? {
                return Err(format!("history differs at Q{}", x.quarter));
            }
        }
        Ok(r)
    }

    pub fn new(origin: u64, seed: u64) -> Checked<Self> {
        if origin == 0 {
            return Err("world ID zero reserved".into());
        }
        let mut world = World::create(origin, seed)?;
        world.enable_observation();
        Ok(Self {
            world,
            origin,
            log: vec![],
            snapshots: vec![],
            legacy: None,
            missing: 0,
        })
    }
    pub fn world(&self) -> &World {
        &self.world
    }
    pub fn advance(&mut self, n: u64) -> Checked<()> {
        if n > 2000 - self.world.tick() {
            return Err("outside 500-year horizon".into());
        }
        for _ in 0..n {
            if self.world.advance(1, &CancelToken::default())?.committed != 1 {
                return Err("inactive world".into());
            }
            self.snapshots.push(self.world.snapshot()?.hashes.snapshot);
        }
        Ok(())
    }
    fn act(&mut self, input: Input) -> Checked<Option<Receipt>> {
        if self.log.len() >= 8192 {
            return Err("action log at capacity".into());
        }
        let quarter = self.world.tick();
        let response = match &input {
            Input::Submit { command } => Some(self.world.submit(command.clone())),
            Input::Cancel { id } => Some(self.world.cancel_command(*id)),
            Input::Fork { id } => {
                if *id == 0
                    || *id == self.origin
                    || self
                        .log
                        .iter()
                        .any(|e| matches!(e.input,Input::Fork{id:x} if x==*id))
                {
                    return Err("branch cycle or zero ID".into());
                }
                self.world = self.world.fork(*id)?;
                None
            }
        };
        self.log.push(Intent {
            quarter,
            input,
            response,
        });
        Ok(response)
    }
    pub fn submit(&mut self, command: PlayerCommand) -> Checked<Receipt> {
        self.act(Input::Submit { command })?
            .ok_or_else(|| "no receipt".into())
    }
    pub fn cancel(&mut self, id: u64) -> Checked<Receipt> {
        self.act(Input::Cancel { id })?
            .ok_or_else(|| "no receipt".into())
    }
    pub fn fork(&self, id: u64) -> Checked<Self> {
        let mut child = self.clone();
        child.act(Input::Fork { id })?;
        Ok(child)
    }
    pub fn capture(&self) -> Checked<V> {
        let mut rows = Vec::with_capacity(self.snapshots.len());
        for (record, h) in self.world.history().iter().zip(&self.snapshots) {
            let mut row = crate::journal_wire::quarter_wire(record)?;
            floats(&mut row)?;
            row["H_snapshot"] = json!(h);
            row["rng_sha256"] = json!(sha256(
                serde_json::to_vec(&record.rng).map_err(|e| e.to_string())?
            ));
            rows.push(row);
        }
        let mut commands = self.world.command_events().to_vec();
        commands.sort_by_key(|e| (e.command.effective_quarter, e.command.command_id));
        let gap = self.missing;
        let ranges = if gap == 0 {
            json!([])
        } else {
            json!([{"start":0,"end_exclusive":gap}])
        };
        let mut a = json!({
          "format_version":2,"game_version":"0.1.0-native","engine_version":env!("CARGO_PKG_VERSION"),
          "model_identity":MODEL_ID,"model_version":"2.5.1","registry_sha256":REGISTRY_SHA256,
          "world_id":self.world.world_id().to_string(),"origin_world_id":self.origin.to_string(),
          "parent_world_id":self.world.parent_world_id().map(|x|x.to_string()),
          "seed":self.world.config().world_seed.to_string(),"tick":self.world.tick(),
          "rng_protocol":RNG_VERSION,"command_protocol":COMMAND_PROTOCOL,"snapshot":self.world.snapshot()?,
          "commands":commands,
          "history":{"status":if gap==0{"COMPLETE"}else{"MISSING_IN_V1"},"missing_ranges":ranges,"rows":rows,"events":self.log},
          "mods":{"status":if self.legacy.is_some(){"MIGRATED_FROM_V1_UNVERIFIED"}else{"NONE"},"entries":[]},
          "migration":self.legacy.as_ref().map(|(v,h)|json!({"from":"SAVE_V1","source_file_sha256":h,"legacy_v1":v,"migrator":"HTM-N04-1"}))
        });
        for field in ["history", "commands", "mods"] {
            a[format!("H_{field}")] = json!(digest(&a[field]));
        }
        Ok(a)
    }
    pub fn verify(a: &V) -> Checked<()> {
        Self::restore(a).map(drop)
    }
    pub fn restore(a: &V) -> Checked<Self> {
        let tick = a["tick"]
            .as_u64()
            .filter(|&n| n <= 2000)
            .ok_or("invalid tick")?;
        let origin = id(&a["origin_world_id"])?;
        let parsed: Snapshot =
            serde_json::from_value(a["snapshot"].clone()).map_err(|e| e.to_string())?;
        parsed.validate()?;
        if parsed.state.quarter_index != tick
            || parsed.config.world_seed != id(&a["seed"])?
            || parsed.state.settlements.len() != 6
        {
            return Err("snapshot identity mismatch".into());
        }
        for f in ["history", "commands", "mods"] {
            if a[format!("H_{f}")] != digest(&a[f]) {
                return Err(format!("H_{f} mismatch"));
            }
        }
        let mut session = if a["migration"].is_null() {
            Self::new(origin, id(&a["seed"])?)?
        } else {
            let m = &a["migration"];
            Self::legacy(
                origin,
                m["legacy_v1"].clone(),
                m["source_file_sha256"]
                    .as_str()
                    .ok_or("missing source")?
                    .into(),
            )?
        };
        let events = a["history"]["events"]
            .as_array()
            .filter(|a| a.len() <= 8192)
            .ok_or("bad log")?;
        for e in events {
            let i: Intent = serde_json::from_value(e.clone()).map_err(|e| e.to_string())?;
            if i.quarter > tick {
                return Err("action beyond capture".into());
            }
            session.advance(
                i.quarter
                    .checked_sub(session.world.tick())
                    .ok_or("action before previous step")?,
            )?;
            if session.act(i.input)? != i.response {
                return Err("command receipt mismatch".into());
            }
        }
        session.advance(
            tick.checked_sub(session.world.tick())
                .ok_or("snapshot precedes migration")?,
        )?;
        if session.capture()? != *a {
            return Err("replay mismatch in payload, history, extensions or science".into());
        }
        Ok(session)
    }
    /// V1 is a deliberately small admission subset. Unsupported history is never discarded.
    pub fn migrate(origin: u64, raw: &[u8]) -> Checked<Self> {
        if raw.len() > 4 * 1024 * 1024 {
            return Err("legacy input too large".into());
        }
        let v: V = serde_json::from_slice(raw).map_err(|e| e.to_string())?;
        // Detect duplicate keys at every level before admission.
        reject_duplicate_keys(raw)?;
        Self::legacy(origin, v, sha256(raw))
    }
    fn legacy(origin: u64, v: V, hash: String) -> Checked<Self> {
        let allowed = [
            "worldId",
            "gameVersion",
            "engineVersion",
            "modelVersion",
            "saveSchemaVersion",
            "rngProtocolVersion",
            "worldSeed",
            "currentTick",
            "revision",
            "config",
            "state",
            "hashes",
            "ui_telemetry",
            "policyLog",
            "scheduledInterventions",
            "expectedRevision",
        ];
        let obj = v.as_object().ok_or("V1 root")?;
        let okver = |key: &str| {
            v[key].as_str().is_some_and(|s| {
                let (base, tail) = s.split_once('-').map_or((s, None), |(a, b)| (a, Some(b)));
                base.split('.').count() == 3
                    && base
                        .split('.')
                        .all(|x| !x.is_empty() && x.bytes().all(|c| c.is_ascii_digit()))
                    && tail.is_none_or(|t| {
                        !t.is_empty() && t.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'.')
                    })
            })
        };
        if hash.len() != 64
            || !hash
                .bytes()
                .all(|c| c.is_ascii_hexdigit() && !c.is_ascii_uppercase())
            || obj.keys().any(|k| !allowed.contains(&k.as_str()))
            || v["saveSchemaVersion"] != 1
            || v["rngProtocolVersion"] != 1
            || v["modelVersion"] != "2.5.1"
            || !okver("gameVersion")
            || !okver("engineVersion")
            || !v["worldId"]
                .as_str()
                .is_some_and(|s| (4..=64).contains(&s.chars().count()))
            || v["revision"].as_u64().unwrap_or(0) < 1
            || obj
                .get("expectedRevision")
                .is_some_and(|x| x.as_u64().unwrap_or(0) < 1)
            || ["policyLog", "scheduledInterventions"]
                .iter()
                .any(|key| obj.get(*key).is_some_and(|x| x != &json!([])))
        {
            return Err(
                "unsupported V1 fields, identity or interventions; original retained".into(),
            );
        }
        let tick = v["currentTick"].as_u64().ok_or("V1 tick")?;
        let mut session = Self::new(origin, id(&v["worldSeed"])?)?;
        session.advance(tick)?;
        let expected = json!(session.world.snapshot()?);
        for key in ["state", "config", "hashes", "ui_telemetry"] {
            if expected[key] != v[key] {
                return Err(format!("V1 {key} differs from approved replay"));
            }
        }
        session.missing = tick;
        session.snapshots.clear();
        session.world.discard_unobserved_v1_prefix();
        session.legacy = Some((v, hash));
        Ok(session)
    }
}

// Disallow repeated object keys at any depth even if both values are identical.
fn reject_duplicate_keys(bytes: &[u8]) -> Checked<()> {
    let mut stack: Vec<std::collections::HashSet<String>> = Vec::new();
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'{' => stack.push(Default::default()),
            b'}' => {
                stack.pop();
            }
            b'"' => {
                let start = i;
                i += 1;
                while i < bytes.len() && bytes[i] != b'"' {
                    if bytes[i] == 92 {
                        i += 1
                    }
                    i += 1;
                }
                let mut j = i + 1;
                while j < bytes.len() && bytes[j].is_ascii_whitespace() {
                    j += 1
                }
                if bytes.get(j) == Some(&b':') {
                    let k = serde_json::from_slice(&bytes[start..=i]).map_err(|e| e.to_string())?;
                    if !stack.last_mut().ok_or("key without object")?.insert(k) {
                        return Err("duplicate key".into());
                    }
                }
            }
            _ => (),
        }
        i += 1;
    }
    Ok(())
}
