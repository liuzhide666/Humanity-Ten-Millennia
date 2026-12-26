use civ_core::{
    millennia,
    runtime::World,
    worker::{Action, Ticket, Worker},
};
use civ_gameplay_proto::{
    causal_world::{CausalCommand, StrategyWorldV2},
    epoch_campaign::EpochState,
};
use civ_protocol::{
    command::PlayerCommand,
    model::{Config, CoreState},
    v2::{StepGranularity, format_calendar_zh},
};
use godot::prelude::*;
use std::collections::VecDeque;
use std::sync::mpsc::TryRecvError;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct HtmWorld {
    worker: Option<Worker>,
    replies: VecDeque<Ticket>,
    disk: Option<crate::desktop_store::Task>,
    v2_state: Option<CoreState>,
    v2_config: Option<Config>,
    v2_granularity: u8,
    v2_causal: Option<StrategyWorldV2>,
}

impl Drop for HtmWorld {
    fn drop(&mut self) {
        if let Some(task) = self.disk.take() {
            let _ = task.join();
        }
    }
}

#[godot_api]
impl HtmWorld {
    #[func]
    fn vault_start(&mut self, op: GString, slot: i64, previous: GString) -> bool {
        use crate::desktop_store::Request;
        if self.disk.is_some() {
            return false;
        }
        let request = match op.to_string().as_str() {
            "LIST" => Request::List,
            "LOAD" if self.worker.is_none() => Request::Load,
            "SAVE" if (1..=3).contains(&slot) => {
                let value = previous.to_string();
                let expected = if value.is_empty() {
                    None
                } else {
                    let Ok(x) = value.parse::<u64>() else {
                        return false;
                    };
                    if value != x.to_string() || x == 0 {
                        return false;
                    }
                    Some(x)
                };
                let Some(worker) = &self.worker else {
                    return false;
                };
                let Ok(ticket) = worker.request(Action::Freeze) else {
                    return false;
                };
                Request::Save(ticket, expected)
            }
            _ => return false,
        };
        self.disk = crate::desktop_store::launch(slot, request).ok();
        self.disk.is_some()
    }

    #[func]
    fn vault_poll(&mut self) -> GString {
        if !self.disk.as_ref().is_some_and(|t| t.is_finished()) {
            return GString::new();
        }
        match self
            .disk
            .take()
            .unwrap()
            .join()
            .unwrap_or_else(|_| Err("storage task failed".into()))
        {
            Ok((meta, worker)) => {
                if let Some(restored) = worker {
                    self.worker = Some(restored);
                }
                serialize(&meta)
            }
            Err(detail) => serialize(&serde_json::json!({"kind":"ERROR","detail":detail})),
        }
    }

    #[func]
    fn open(&mut self, world_id: GString, seed: GString) -> bool {
        self.start(world_id, seed, false)
    }

    #[func]
    fn open_view(&mut self, world_id: GString, seed: GString) -> bool {
        self.start(world_id, seed, true)
    }

    #[func]
    fn read_render_v2(&self, previous_version: i64) -> GString {
        let Some(frame) = self.worker.as_ref().and_then(Worker::render_snapshot_v2) else {
            return GString::new();
        };
        if u64::try_from(previous_version).is_ok_and(|old| old >= frame.version) {
            return GString::new();
        }
        serialize(frame.as_ref())
    }

    #[func]
    fn audit_view(&mut self) -> bool {
        self.send(Action::Audit)
    }

    #[func]
    fn submit(&mut self, wire: GString) -> bool {
        if wire.len() > 4096 {
            return false;
        }
        match serde_json::from_str::<PlayerCommand>(&wire.to_string()) {
            Ok(command) => self.send(Action::Submit(command)),
            Err(_) => false,
        }
    }

    #[func]
    fn advance(&mut self, quarters: i64) -> bool {
        let Ok(quarters) = u64::try_from(quarters) else {
            return false;
        };
        self.send(Action::Advance(quarters))
    }

    #[func]
    fn pause(&mut self) -> bool {
        self.send(Action::Pause)
    }
    #[func]
    fn resume(&mut self) -> bool {
        self.send(Action::Resume)
    }
    #[func]
    fn cancel_run(&mut self) -> bool {
        self.send(Action::CancelRun)
    }
    #[func]
    fn status(&mut self) -> bool {
        self.send(Action::Status)
    }

    #[func]
    fn read_journal(&mut self, from_quarter: i64, from_event: i64, limit: i64) -> bool {
        let (Ok(from_quarter), Ok(from_event), Ok(limit)) = (
            u64::try_from(from_quarter),
            usize::try_from(from_event),
            usize::try_from(limit),
        ) else {
            return false;
        };
        self.send(Action::Journal {
            from_quarter,
            from_event,
            limit,
        })
    }

    #[func]
    fn acknowledge(&mut self, quarter: i64) -> bool {
        let Ok(through) = u64::try_from(quarter) else {
            return false;
        };
        self.send(Action::Acknowledge(through))
    }

    #[func]
    fn read_render(&self, previous_version: i64) -> GString {
        let Some(worker) = &self.worker else {
            return GString::new();
        };
        let frame = worker.render_snapshot();
        if u64::try_from(previous_version).is_ok_and(|old| old >= frame.version) {
            return GString::new();
        }
        serialize(frame.as_ref())
    }

    #[func]
    fn poll_reply(&mut self) -> GString {
        let Some(ticket) = self.replies.front() else {
            return GString::new();
        };
        match ticket.try_recv() {
            Err(TryRecvError::Empty) => GString::new(),
            response => {
                self.replies.pop_front();
                match response {
                    Ok(Ok(reply)) => serialize(&reply),
                    Ok(Err(error)) => {
                        serialize(&serde_json::json!({"reply": "ERROR", "data": error}))
                    }
                    Err(_) => serialize(
                        &serde_json::json!({"reply": "ERROR", "data": "native worker disconnected"}),
                    ),
                }
            }
        }
    }

    /// Execute a strategy trial directly in memory without spawning `civ-proto-sim`.
    #[func]
    fn run_strategy_trial(&self, wire: GString) -> GString {
        let raw = wire.to_string();
        if raw.len() > 4 * 1024 * 1024 {
            return serialize(&serde_json::json!({"error": "request exceeds 4 MiB"}));
        }
        let input: civ_gameplay_proto::runtime::Input = match serde_json::from_str(&raw) {
            Ok(parsed) => parsed,
            Err(err) => return serialize(&serde_json::json!({"error": err.to_string()})),
        };
        match civ_gameplay_proto::runtime::run(&input) {
            Ok(mut value) => {
                if let Some(obj) = value.as_object_mut() {
                    obj.remove("trace");
                    obj.remove("audit");
                }
                serialize(&value)
            }
            Err(err) => serialize(&serde_json::json!({"error": err})),
        }
    }

    /// Open a 64-settlement `Ruleset::MillenniaV20` world in memory.
    #[func]
    fn v2_open(&mut self, seed_wire: GString) -> bool {
        let raw = seed_wire.to_string();
        let Ok(seed) = raw.parse::<u64>() else {
            return false;
        };
        match millennia::create_64_settlement_world(seed) {
            Ok((state, config)) => {
                self.v2_state = Some(state);
                self.v2_config = Some(config);
                self.v2_granularity = 0;
                true
            }
            Err(err) => {
                godot_error!("V2 world creation failed: {err}");
                false
            }
        }
    }

    /// Set manual advancement granularity: 0=Quarter, 1=Year, 2=FiveYears, 3=Decade.
    #[func]
    fn v2_set_granularity(&mut self, granularity_id: i64) -> bool {
        let Ok(id) = u8::try_from(granularity_id) else {
            return false;
        };
        if StepGranularity::from_id(id).is_none() {
            return false;
        }
        self.v2_granularity = id;
        true
    }

    #[func]
    fn v2_calendar_zh(&self, quarter_index: i64, granularity_id: i64) -> GString {
        let Ok(q) = u64::try_from(quarter_index) else {
            return GString::new();
        };
        let gran = u8::try_from(granularity_id)
            .ok()
            .and_then(StepGranularity::from_id)
            .unwrap_or(StepGranularity::Quarter);
        GString::from(&format_calendar_zh(q, gran))
    }

    /// Step the in-memory 64-settlement V2.0 world by the requested granularity.
    #[func]
    fn v2_step_granularity(&mut self, granularity_id: i64) -> GString {
        let (Some(state), Some(config)) = (&self.v2_state, &self.v2_config) else {
            return serialize(&serde_json::json!({"error": "V2 world not initialized"}));
        };
        let gran = u8::try_from(granularity_id)
            .ok()
            .and_then(StepGranularity::from_id)
            .unwrap_or(StepGranularity::Quarter);
        match millennia::cruise_step_v2(state, config, gran, None, |_| false) {
            Ok((next_state, outcomes, stopped)) => {
                self.v2_state = Some(next_state);
                self.v2_granularity = gran.as_id();
                serialize(&serde_json::json!({
                    "ok": true,
                    "granularity": gran,
                    "stopped_by_guardrail": stopped,
                    "outcomes": outcomes,
                }))
            }
            Err(err) => serialize(&serde_json::json!({"error": err})),
        }
    }

    /// Deterministic read-only policy preview fork over the current V2.0 world.
    #[func]
    fn v2_preview_fork(&self, steps: i64, granary_reserve: bool) -> GString {
        let (Some(state), Some(config)) = (&self.v2_state, &self.v2_config) else {
            return serialize(&serde_json::json!({"error": "V2 world not initialized"}));
        };
        let count = usize::try_from(steps.clamp(1, 10)).unwrap_or(1);
        let mut forked = state.clone();
        let mut forked_cfg = config.clone();
        forked_cfg.factor_granary_reserve = granary_reserve;
        let mut deltas = Vec::with_capacity(count);
        for _ in 0..count {
            match millennia::annual_step_v2(&forked, &forked_cfg, None) {
                Ok(out) => {
                    deltas.push(out.outcome);
                    forked = out.state;
                }
                Err(err) => return serialize(&serde_json::json!({"error": err})),
            }
        }
        serialize(&serde_json::json!({
            "ok": true,
            "preview_only": true,
            "granary_reserve": granary_reserve,
            "outcomes": deltas,
        }))
    }

    #[func]
    fn v2_epoch_open(&self, q: i64, actor: i64, site: i64) -> GString {
        let (Ok(q), Ok(actor), Ok(site)) =
            (u64::try_from(q), u64::try_from(actor), u64::try_from(site))
        else {
            return serialize(&serde_json::json!({"error": "invalid epoch open args"}));
        };
        match EpochState::open(q, actor, site) {
            Some(state) => serialize(&state),
            None => serialize(&serde_json::json!({"error": "actor/site out of bounds"})),
        }
    }

    #[func]
    fn v2_epoch_step(&self, state_json: GString, plan_json: GString) -> GString {
        let state: EpochState = match serde_json::from_str(&state_json.to_string()) {
            Ok(s) => s,
            Err(err) => return serialize(&serde_json::json!({"error": err.to_string()})),
        };
        let plan: Vec<String> = match serde_json::from_str(&plan_json.to_string()) {
            Ok(p) => p,
            Err(err) => return serialize(&serde_json::json!({"error": err.to_string()})),
        };
        let refs: Vec<&str> = plan.iter().map(String::as_str).collect();
        if let Some(reason) = state.reason(&refs) {
            return serialize(&serde_json::json!({"error": reason}));
        }
        match state.step(&refs) {
            Some(next) => serialize(&next),
            None => serialize(&serde_json::json!({"error": "epoch step failed"})),
        }
    }

    /// Open a 64-node `StrategyWorldV2` causal sandbox in memory.
    #[func]
    fn v2_causal_open(&mut self, seed_wire: GString) -> GString {
        let Ok(seed) = seed_wire.to_string().parse::<u64>() else {
            return serialize(&serde_json::json!({"error": "invalid seed"}));
        };
        match StrategyWorldV2::create(seed) {
            Ok(world) => {
                let out = causal_snapshot_json(&world, (0, 0), None);
                self.v2_causal = Some(world);
                serialize(&out)
            }
            Err(err) => serialize(&serde_json::json!({"error": err})),
        }
    }

    /// Advance the causal 64-node world by `quarters` (1, 4, 20, or 40).
    #[func]
    fn v2_causal_step(&mut self, quarters: i64) -> GString {
        let Some(world) = self.v2_causal.as_mut() else {
            return serialize(&serde_json::json!({"error": "V2 causal world not opened"}));
        };
        let steps = quarters.clamp(1, 40) as usize;
        let mut last_err = (0i64, 0i64);
        for _ in 0..steps {
            match world.step_quarter() {
                Ok(err) => last_err = err,
                Err(msg) => return serialize(&serde_json::json!({"error": msg})),
            }
        }
        serialize(&causal_snapshot_json(world, last_err, None))
    }

    /// Apply a real `CausalCommand` JSON payload to the 64-node world.
    #[func]
    fn v2_causal_command(&mut self, wire: GString) -> GString {
        let Some(world) = self.v2_causal.as_mut() else {
            return serialize(&serde_json::json!({"error": "V2 causal world not opened"}));
        };
        let cmd: CausalCommand = match serde_json::from_str(&wire.to_string()) {
            Ok(parsed) => parsed,
            Err(err) => return serialize(&serde_json::json!({"error": err.to_string()})),
        };
        if let Err(err) = world.apply_command(cmd) {
            return serialize(&serde_json::json!({"error": err}));
        }
        serialize(&causal_snapshot_json(world, (0, 0), None))
    }

    /// Read-only deterministic fork preview digest for a candidate `CausalCommand`.
    #[func]
    fn v2_causal_preview(&self, wire: GString, quarters: i64) -> GString {
        let Some(world) = self.v2_causal.as_ref() else {
            return serialize(&serde_json::json!({"error": "V2 causal world not opened"}));
        };
        let cmd: CausalCommand = match serde_json::from_str(&wire.to_string()) {
            Ok(parsed) => parsed,
            Err(err) => return serialize(&serde_json::json!({"error": err.to_string()})),
        };
        let steps = quarters.clamp(1, 40) as usize;
        match world.preview_fork(cmd, steps) {
            Ok(digest) => serialize(&serde_json::json!({
                "ok": true,
                "preview_only": true,
                "live_digest": world.state_digest(),
                "fork_digest": digest,
                "quarters": steps,
            })),
            Err(err) => serialize(&serde_json::json!({"error": err})),
        }
    }
}

fn causal_snapshot_json(
    world: &StrategyWorldV2,
    last_err: (i64, i64),
    note: Option<&str>,
) -> serde_json::Value {
    let mut basins = vec![serde_json::json!({}); 6];
    let mut basin_pop = [0i64; 6];
    let mut basin_grain = [0i128; 6];
    let mut basin_estate = [0i128; 6];
    let mut basin_nodes = [0usize; 6];
    let mut sample_nodes = Vec::with_capacity(64);
    for (&sid, node) in &world.nodes {
        let meta = &world.map.nodes[&civ_gameplay_proto::topology::SettlementId(sid)];
        let b = (meta.basin as usize).min(5);
        basin_pop[b] += node.total_pop();
        basin_grain[b] += i128::from(node.grain_stock_g);
        basin_estate[b] += i128::from(node.local_estate_wealth_g);
        basin_nodes[b] += 1;
        sample_nodes.push(serde_json::json!({
            "id": sid,
            "name": meta.name_zh,
            "basin": b,
            "pop": node.total_pop(),
            "grain_g": node.grain_stock_g,
            "estate_g": node.local_estate_wealth_g,
            "control_bps": node.control_bps,
            "soil_bps": node.soil_fertility_bps,
            "salinity_bps": node.salinity_bps,
            "canal": node.has_canal,
            "road": format!("{:?}", node.road_tier),
            "troops": node.army.total_troops(),
        }));
    }
    let names = civ_gameplay_proto::world_gen_v2::BASINS;
    for b in 0..6 {
        basins[b] = serde_json::json!({
            "index": b,
            "name": names[b].name_zh,
            "nodes": basin_nodes[b],
            "pop": basin_pop[b],
            "grain_t": (basin_grain[b] as f64) / 1_000_000.0,
            "estate_t": (basin_estate[b] as f64) / 1_000_000.0,
        });
    }
    serde_json::json!({
        "ok": true,
        "seed": world.seed.to_string(),
        "quarter": world.quarter_index,
        "calendar_zh": format_calendar_zh(world.quarter_index, StepGranularity::Quarter),
        "epoch_index": world.epoch.index(),
        "epoch_title": world.epoch.title_zh(),
        "epoch_audio": world.epoch.audio_slot(),
        "legitimacy_bps": world.legitimacy_bps,
        "unity_bps": world.unity_bps,
        "total_pop": world.total_population(),
        "total_grain_and_estate_g": world.total_grain_and_estate_g().to_string(),
        "total_transit_loss_g": world.total_transit_loss_g,
        "pop_err": last_err.0,
        "grain_err_g": last_err.1,
        "commands": world.command_count,
        "laws_count": world.laws.len(),
        "digest": world.state_digest(),
        "basins": basins,
        "nodes": sample_nodes,
        "note": note.unwrap_or(""),
    })
}

impl HtmWorld {
    fn start(&mut self, world_id: GString, seed: GString, expanded: bool) -> bool {
        if self.worker.is_some() {
            return false;
        }
        let id = world_id.to_string();
        let seed = seed.to_string();
        let (Ok(world_id), Ok(world_seed)) = (id.parse::<u64>(), seed.parse::<u64>()) else {
            return false;
        };
        if id != world_id.to_string() || seed != world_seed.to_string() {
            return false;
        }
        let worker = World::create(world_id, world_seed).and_then(|world| {
            if expanded {
                Worker::spawn_observed(world, 64)
            } else {
                Worker::spawn(world, 64)
            }
        });
        match worker {
            Ok(worker) => {
                self.worker = Some(worker);
                true
            }
            Err(error) => {
                godot_error!("Native world creation failed: {error}");
                false
            }
        }
    }

    fn send(&mut self, action: Action) -> bool {
        let Some(worker) = &self.worker else {
            return false;
        };
        if self.replies.len() >= 256 {
            return false;
        }
        match worker.request(action) {
            Ok(ticket) => {
                self.replies.push_back(ticket);
                true
            }
            Err(_) => false,
        }
    }
}

fn serialize(value: &impl serde::Serialize) -> GString {
    match serde_json::to_string(value) {
        Ok(wire) => GString::from(&wire),
        Err(error) => {
            godot_error!("Native JSON encoding failed: {error}");
            GString::new()
        }
    }
}
