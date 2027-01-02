use civ_core::{
    millennia,
    runtime::World,
    worker::{Action, Ticket, Worker},
};
use civ_gameplay_proto::{
    causal_world::{CausalCommand, StrategyWorldV2},
    china_campaign_v4::{CHINA_BOOKMARKS, ChinaCampaignV4},
    china_topo_216::{
        ChinaNodeState, V4AtomicOp, encode_china_dirty_delta, encode_china_nodes_binary,
    },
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
    v2_causal_slot: Option<i64>,
    v2_causal_cmd_seq: u64,
    v4_china: Option<ChinaCampaignV4>,
    v4_prev_nodes: Vec<ChinaNodeState>,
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
                self.v2_causal_slot = None;
                self.v2_causal_cmd_seq = 0;
                serialize(&out)
            }
            Err(err) => serialize(&serde_json::json!({"error": err})),
        }
    }

    /// One read-only batch. Empty string means eligible at this exact snapshot.
    #[func]
    fn map_order_checks(&self, site: i64, peer: i64) -> GString {
        let Some(w) = self.v2_causal.as_ref() else {
            return "{}".into();
        };
        let checks: std::collections::BTreeMap<_, _> =
            civ_gameplay_proto::v3_stage1_catalog::all_stage1_actions()
                .iter()
                .map(|a| {
                    (
                        a.id,
                        w.check_stage1(w.player_polity_id, site as u64, peer as u64, a)
                            .err()
                            .unwrap_or_default(),
                    )
                })
                .collect();
        serialize(&checks)
    }

    /// Advance the causal 64-node world by `quarters` (1, 4, 20, or 40).
    #[func]
    fn v2_causal_step(&mut self, quarters: i64) -> GString {
        let Some(world) = self.v2_causal.as_mut() else {
            return serialize(&serde_json::json!({"error": "V2 causal world not opened"}));
        };
        if !(1..=40).contains(&quarters) {
            return serialize(&serde_json::json!({"error":"步数必须在 1 至 40 之间"}));
        }
        let steps = quarters as usize;
        let pre_q = world.quarter_index;
        let mut staged = world.clone();
        let mut last_err = (0i64, 0i64);
        for _ in 0..steps {
            match staged.step_quarter() {
                Ok(err) => last_err = err,
                Err(msg) => return serialize(&serde_json::json!({"error": msg})),
            }
        }
        let digest = staged.state_digest_v2();
        let post_q = staged.quarter_index;
        if let Some(slot) = self.v2_causal_slot {
            let mut vault = match open_strategy_v3_vault(slot) {
                Ok(v) => v,
                Err(err) => return serialize(&serde_json::json!({"ok": false, "error": err})),
            };
            let rec = CmdLogRecord::Step {
                quarters: steps as u64,
                expected_digest: digest,
            };
            match persist_cmd_log_entry(
                &mut vault,
                slot,
                self.v2_causal_cmd_seq,
                pre_q,
                post_q,
                &rec,
            ) {
                Ok(next_seq) => self.v2_causal_cmd_seq = next_seq,
                Err(err) => return serialize(&serde_json::json!({"ok": false, "error": err})),
            }
        }
        *world = staged;
        let Some(world) = self.v2_causal.as_ref() else {
            return serialize(&serde_json::json!({"error": "V2 causal world missing"}));
        };
        serialize(&causal_snapshot_json(world, last_err, None))
    }

    /// Apply a real `CausalCommand` JSON payload to the 64-node world.
    #[func]
    fn works_checks(&self, site: i64, peer: i64) -> GString {
        let Some(world) = self.v2_causal.as_ref() else {
            return serialize(&Vec::<String>::new());
        };
        let rows: Vec<String> = (0..civ_gameplay_proto::river_works::PLANS.len())
            .map(|k| {
                world
                    .check_project(world.player_polity_id, site as u64, k as u8, peer as u64)
                    .err()
                    .unwrap_or_default()
            })
            .collect();
        serialize(&rows)
    }
    #[func]
    fn v2_causal_command(&mut self, wire: GString) -> GString {
        let Some(world) = self.v2_causal.as_mut() else {
            return serialize(&serde_json::json!({"error": "V2 causal world not opened"}));
        };
        let cmd: CausalCommand = match serde_json::from_str(&wire.to_string()) {
            Ok(parsed) => parsed,
            Err(err) => return serialize(&serde_json::json!({"error": err.to_string()})),
        };
        let mut candidate = world.clone();
        if let Err(err) = candidate.apply_command(cmd.clone()) {
            return serialize(&serde_json::json!({"error": err}));
        }
        let digest = candidate.state_digest_v2();
        let q = candidate.quarter_index;
        if let Some(slot) = self.v2_causal_slot {
            let mut vault = match open_strategy_v3_vault(slot) {
                Ok(v) => v,
                Err(err) => return serialize(&serde_json::json!({"ok": false, "error": err})),
            };
            let rec = CmdLogRecord::Command {
                cmd,
                expected_digest: digest,
            };
            match persist_cmd_log_entry(&mut vault, slot, self.v2_causal_cmd_seq, q, q, &rec) {
                Ok(next_seq) => self.v2_causal_cmd_seq = next_seq,
                Err(err) => return serialize(&serde_json::json!({"ok": false, "error": err})),
            }
        }
        *world = candidate;
        let Some(world) = self.v2_causal.as_ref() else {
            return serialize(&serde_json::json!({"error": "V2 causal world missing"}));
        };
        serialize(&causal_snapshot_json(world, (0, 0), Some("command")))
    }

    /// Save the active `StrategyWorldV2` into `SaveVaultV3` (V3.1 + `v3_cmd_log`) without
    /// touching frozen `SAVE V2` desktop slots. Slot `0` is reserved for isolated smoke tests;
    /// slots `1..=9` are player save slots.
    #[func]
    fn v2_causal_save(&mut self, slot: i64) -> GString {
        if !(0..=9).contains(&slot) {
            return serialize(&serde_json::json!({"ok": false, "error": "invalid strategy slot"}));
        }
        let Some(world) = self.v2_causal.as_ref() else {
            return serialize(
                &serde_json::json!({"ok": false, "error": "V2 causal world not opened"}),
            );
        };
        let mut vault = match open_strategy_v3_vault(slot) {
            Ok(v) => v,
            Err(err) => return serialize(&serde_json::json!({"ok": false, "error": err})),
        };
        match save_strategy_to_vault(&mut vault, slot, world) {
            Ok((seq, resp)) => {
                self.v2_causal_slot = Some(slot);
                self.v2_causal_cmd_seq = seq;
                serialize(&resp)
            }
            Err(err) => serialize(&serde_json::json!({"ok": false, "error": err})),
        }
    }

    /// Load the latest verified `SaveVaultV3` checkpoint (fails closed on SHA-256 or digest mismatch).
    #[func]
    fn v2_causal_load(&mut self, slot: i64) -> GString {
        self.load_strategy_slot(slot, false)
    }

    /// Resume the active strategy slot by loading the latest checkpoint and replaying all
    /// subsequent `v3_cmd_log` entries, failing closed on any digest mismatch or sequence gap.
    #[func]
    fn v2_causal_resume(&mut self, slot: i64) -> GString {
        self.load_strategy_slot(slot, true)
    }

    /// Return static catalog of HoI4 Focus Tree, Laws, Events, Traditions & Dedications.
    #[func]
    fn v2_static_catalog(&self) -> GString {
        use civ_gameplay_proto::{
            events_epochs_civ::{ALL_TRADITIONS, DEDICATIONS, EVENT_LIBRARY, tradition_name_zh},
            focus_tree_hoi4::{FOCUS_DEFS, FocusBranch},
            politics_vic3::{ALL_LAW_SLOTS, law_slot_name_zh, law_tier_name_zh},
        };
        let branches: Vec<serde_json::Value> = FocusBranch::ALL
            .iter()
            .enumerate()
            .map(|(i, b)| serde_json::json!({"index": i, "id": format!("{b:?}"), "name": b.name_zh()}))
            .collect();
        let focuses: Vec<serde_json::Value> = FOCUS_DEFS
            .iter()
            .map(|f| {
                serde_json::json!({
                    "id": f.id,
                    "title": f.title_zh,
                    "desc": f.desc_zh,
                    "branch": format!("{:?}", f.branch),
                    "branch_idx": FocusBranch::ALL.iter().position(|b| *b == f.branch).unwrap_or(0),
                    "tier": f.tier,
                    "duration_q": f.duration_q,
                    "prereq": f.prereq,
                    "excl": f.mutually_exclusive.unwrap_or(""),
                    "era_score": f.reward.era_score,
                    "treasury": f.reward.treasury,
                    "grain_t": f.reward.grain_t,
                })
            })
            .collect();
        let laws: Vec<serde_json::Value> = ALL_LAW_SLOTS
            .iter()
            .map(|&s| {
                serde_json::json!({
                    "slot": format!("{s:?}"),
                    "name": law_slot_name_zh(s),
                    "tiers": [law_tier_name_zh(s, 0), law_tier_name_zh(s, 1), law_tier_name_zh(s, 2)],
                })
            })
            .collect();
        let events: Vec<serde_json::Value> = EVENT_LIBRARY
            .iter()
            .map(|e| {
                let choices: Vec<serde_json::Value> = e
                    .choices
                    .iter()
                    .enumerate()
                    .map(|(idx, c)| {
                        serde_json::json!({
                            "idx": idx,
                            "label": c.label_zh,
                            "desc": c.desc_zh,
                        })
                    })
                    .collect();
                serde_json::json!({
                    "id": e.id,
                    "title": e.title_zh,
                    "body": e.body_zh,
                    "min_epoch": e.min_epoch,
                    "choices": choices,
                })
            })
            .collect();
        let traditions: Vec<serde_json::Value> = ALL_TRADITIONS
            .iter()
            .map(|&t| serde_json::json!({"id": format!("{t:?}"), "name": tradition_name_zh(t)}))
            .collect();
        let dedications: Vec<serde_json::Value> = DEDICATIONS
            .iter()
            .map(|d| serde_json::json!({"id": d.id, "title": d.title_zh, "desc": d.desc_zh}))
            .collect();
        serialize(&serde_json::json!({
            "branches": branches,
            "focuses": focuses,
            "laws": laws,
            "events": events,
            "traditions": traditions,
            "dedications": dedications,
        }))
    }

    /// Return the authoritative V3.0 Stage-1 catalog (540 pre-feudal actions + 12 domains + chronology note).
    #[func]
    fn v2_stage1_catalog(&self) -> GString {
        serialize(&civ_gameplay_proto::v3_stage1_catalog::stage1_catalog_json())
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
        if !(1..=40).contains(&quarters) {
            return serialize(&serde_json::json!({"error":"步数必须在 1 至 40 之间"}));
        }
        let steps = quarters as usize;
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

    /// Open a China 216-node V4 campaign from `CHINA_BOOKMARKS[bookmark_index]`.
    #[func]
    fn v4_china_open(&mut self, bookmark_index: i64) -> GString {
        if bookmark_index < 0 || (bookmark_index as usize) >= CHINA_BOOKMARKS.len() {
            return serialize(&serde_json::json!({
                "ok": false,
                "error": "invalid bookmark index",
                "count": CHINA_BOOKMARKS.len(),
            }));
        }
        let world = ChinaCampaignV4::from_bookmark(CHINA_BOOKMARKS[bookmark_index as usize]);
        self.v4_prev_nodes = world.nodes.clone();
        let summary = v4_china_summary_json(&world);
        self.v4_china = Some(world);
        serialize(&summary)
    }

    /// Step the active China 216-node campaign by `1..=40` quarters.
    #[func]
    fn v4_china_step(&mut self, quarters: i64) -> GString {
        self.advance_china(quarters, 1)
    }

    /// R2 reuses the legacy brake, command and accounting logic.
    #[func]
    fn v4_china_step_r2(&mut self, quarters: i64) -> GString {
        self.advance_china(quarters, 2)
    }

    #[func]
    fn v4_china_step_r3(&mut self, quarters: i64) -> GString {
        self.advance_china(quarters, 3)
    }

    #[func]
    fn v4_river_order(&mut self, actor: i64, site: i64, action: i64, target: i64) -> GString {
        let Some(w) = self.v4_china.as_mut() else {
            return serialize(&serde_json::json!({"ok":false}));
        };
        let result = (|| -> Result<(), String> {
            let owner = u16::try_from(actor).map_err(|_| "无效邦国")?;
            let id = u64::try_from(site).map_err(|_| "无效聚落")?;
            if action == 6 {
                return w.river_relay(owner, id, u64::try_from(target).map_err(|_| "无效目的地")?);
            }
            let i = w.nodes.iter().position(|n| n.id == id).ok_or("无效聚落")?;
            w.river_order(owner, i, action)
        })();
        match result {
            Ok(()) => serialize(&v4_china_summary_json(w)),
            Err(error) => serialize(&serde_json::json!({"ok":false,"error":error})),
        }
    }

    /// A fixed menu of local orders. Only the simulation may charge or change balances.
    #[func]
    fn v4_china_order(&mut self, actor: i64, site: i64, action: i64) -> GString {
        let Some(world) = self.v4_china.as_mut() else {
            return serialize(&serde_json::json!({"ok": false, "error": "no campaign"}));
        };
        let (Ok(owner), Ok(pid)) = (u16::try_from(actor), u64::try_from(site)) else {
            return serialize(&serde_json::json!({"ok": false, "error": "bad address"}));
        };
        let Some(index) = world.nodes.iter().position(|n| n.id == pid) else {
            return serialize(&serde_json::json!({"ok": false, "error": "unknown node"}));
        };
        let op = match action {
            0 => V4AtomicOp::SoilFertility,
            1 => V4AtomicOp::GranaryBuild,
            2 => V4AtomicOp::SalinityFlush,
            3 => V4AtomicOp::DikeReinforce,
            4 => V4AtomicOp::CorveeDraft,
            5 => V4AtomicOp::PriceStabilize,
            _ => return serialize(&serde_json::json!({"ok": false, "error": "bad order"})),
        };
        if world.quarter >= civ_gameplay_proto::china_campaign_v4::TOTAL_CAMPAIGN_QUARTERS {
            return serialize(&serde_json::json!({"ok": false, "error": "campaign ended"}));
        }
        match world.execute_op(op, owner, index, 0) {
            Ok(()) => serialize(&v4_china_summary_json(world)),
            Err(error) => serialize(&serde_json::json!({"ok": false, "error": error})),
        }
    }

    #[func]
    fn v4_china_site(&self, site: i64) -> GString {
        let Some(world) = self.v4_china.as_ref() else {
            return serialize(&serde_json::json!({"ok": false}));
        };
        let Ok(pid) = u64::try_from(site) else {
            return serialize(&serde_json::json!({"ok": false}));
        };
        let Some(node) = world.nodes.iter().find(|n| n.id == pid) else {
            return serialize(&serde_json::json!({"ok": false}));
        };
        let Some(pol) = world.polities.get(&node.polity_id) else {
            return serialize(&serde_json::json!({"ok": false}));
        };
        serialize(&serde_json::json!({
            "ok": true, "owner": node.polity_id, "realm": pol.name_zh, "farm":world.last_season.get(&pid),
            "soil": node.soil_bps, "salt": node.salinity_bps,
            "capacity": node.granary_cap_g, "agriculture": pol.agrarian_bps,
            "edicts": pol.edicts_remaining, "corvee": pol.corvee_pool,
            "treasury": pol.treasury_coin
        }))
    }

    /// Read-only JSON summary for the active China 216-node campaign.
    #[func]
    fn v4_china_summary(&self) -> GString {
        let Some(world) = self.v4_china.as_ref() else {
            return serialize(&serde_json::json!({
                "ok": false,
                "error": "V4 China campaign not opened",
            }));
        };
        serialize(&v4_china_summary_json(world))
    }

    /// Full `HTMV4BIN` binary snapshot (`16 B` header + `32 B × 216` nodes = `6,928 B`).
    #[func]
    fn v4_china_snapshot_bin(&mut self) -> PackedByteArray {
        let Some(world) = self.v4_china.as_ref() else {
            return PackedByteArray::new();
        };
        let bytes = encode_china_nodes_binary(&world.nodes);
        self.v4_prev_nodes = world.nodes.clone();
        PackedByteArray::from(bytes.as_slice())
    }

    /// Incremental `HTMV4BIN` binary delta of nodes changed since the last snapshot/delta upload.
    #[func]
    fn v4_china_dirty_delta(&mut self) -> PackedByteArray {
        let Some(world) = self.v4_china.as_ref() else {
            return PackedByteArray::new();
        };
        let bytes = encode_china_dirty_delta(&world.nodes, &self.v4_prev_nodes);
        self.v4_prev_nodes = world.nodes.clone();
        PackedByteArray::from(bytes.as_slice())
    }
}

fn v4_china_summary_json(world: &ChinaCampaignV4) -> serde_json::Value {
    serde_json::json!({
        "ok": true,
        "quarter": world.quarter,
        "era": format!("{:?}", world.era()),
        "nodes_count": world.nodes.len(),
        "capacities": world.nodes.iter().map(|n| (n.id, n.granary_cap_g)).collect::<std::collections::BTreeMap<_, _>>(),
        "polities_count": world.polities.len(),
        "total_pop": world.total_population(),
        "total_grain_g": world.total_grain_g().to_string(),
        "total_magnate_leak_g": world.total_magnate_leak_g().to_string(),
        "conservation_err_g": world.total_grain_conservation_err_g.to_string(),
        "siltation_bps": world.siltation_bps,
        "megaprojects_count": world.megaprojects.len(),
        "active_spies": world.spies.len(),
        "brake": world.auto_brake_reason,
    })
}

fn causal_snapshot_json(
    world: &StrategyWorldV2,
    last_err: (i64, i64),
    note: Option<&str>,
) -> serde_json::Value {
    use civ_gameplay_proto::{
        events_epochs_civ::{age_name_zh, find_event},
        market_vic3::{base_price_of, good_name_zh},
        politics_vic3::{ALL_LAW_SLOTS, law_slot_name_zh, law_tier_name_zh, stratum_name_zh},
    };
    use civ_protocol::v2::StrategicGood;

    let mut basins = vec![serde_json::json!({}); 6];
    let mut basin_pop = [0i64; 6];
    let mut basin_grain = [0i128; 6];
    let mut basin_estate = [0i128; 6];
    let mut basin_nodes = [0usize; 6];
    let mut sample_nodes = Vec::with_capacity(64);
    let mut polity_pop: std::collections::BTreeMap<u64, i64> = std::collections::BTreeMap::new();
    let mut polity_nodes: std::collections::BTreeMap<u64, usize> =
        std::collections::BTreeMap::new();
    let mut polity_troops: std::collections::BTreeMap<u64, i64> = std::collections::BTreeMap::new();

    for (&sid, node) in &world.nodes {
        let meta = &world.map.nodes[&civ_gameplay_proto::topology::SettlementId(sid)];
        let b = (meta.basin as usize).min(5);
        basin_pop[b] += node.total_pop();
        basin_grain[b] += i128::from(node.grain_stock_g);
        basin_estate[b] += i128::from(node.local_estate_wealth_g);
        basin_nodes[b] += 1;
        *polity_pop.entry(node.owner_polity).or_insert(0) += node.total_pop();
        *polity_nodes.entry(node.owner_polity).or_insert(0) += 1;
        *polity_troops.entry(node.owner_polity).or_insert(0) += node.army.total_troops();
        sample_nodes.push(serde_json::json!({
            "id": sid,
            "name": meta.name_zh,
            "basin": b,
            "biome": format!("{:?}", meta.biome),
            "x": meta.x,
            "y": meta.y,
            "elev": meta.elevation_m,
            "owner": node.owner_polity,
            "pop": node.total_pop(),
            "grain_g": node.grain_stock_g,
            "capacity_g": node.granary_cap_g,
            "pottery": node.has_pottery,
            "estate_g": node.local_estate_wealth_g,
            "control_bps": node.control_bps,
            "loyalty_bps": node.loyalty_bps,
            "local_grain_price": node.local_grain_price_coins,
            "soil_bps": node.soil_fertility_bps,
            "salinity_bps": node.salinity_bps,
            "canal": node.has_canal,
            "wonder": node.has_wonder,
            "fort": node.fort_level,
            "road": format!("{:?}", node.road_tier),
            "troops": node.army.total_troops(),
            "org_bps": node.army.org_bps,
            "pm_id": node.line.active_pm_id,
            "eff_bps":node.line.efficiency_bps,
        }));
    }

    let mut edges = Vec::new();
    for e in world.map.topology.all_edges() {
        if e.from.0 < e.to.0 {
            edges.push(serde_json::json!([
                e.from.0,
                e.to.0,
                format!("{:?}", e.kind)
            ]));
        }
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

    let polities_json: Vec<serde_json::Value> = world
        .polities
        .values()
        .map(|p| {
            let goods_arr: Vec<serde_json::Value> = StrategicGood::ALL
                .iter()
                .filter_map(|&g| {
                    let st = p.market.goods.get(&g)?;
                    Some(serde_json::json!({
                        "id": format!("{g:?}"),
                        "name": good_name_zh(g),
                        "base": base_price_of(g),
                        "price": st.price_coins,
                        "ratio_bps": st.price_ratio_bps,
                        "buy": st.buy_orders,
                        "sell": st.sell_orders,
                        "shortage_bps": st.shortage_penalty_bps,
                        "tariff_bps": st.tariff_bps,
                        "stock": st.stock,
                    }))
                })
                .collect();
            let ig_arr: Vec<serde_json::Value> = p
                .politics
                .strata
                .clout_bps
                .iter()
                .map(|(&k, &clout)| {
                    let sat = p.politics.strata.satisfaction_bps.get(&k).copied().unwrap_or(5000);
                    serde_json::json!({
                        "id": format!("{k:?}"),
                        "name": stratum_name_zh(k),
                        "clout_bps": clout,
                        "sat_bps": sat,
                    })
                })
                .collect();
            let law_tiers: Vec<serde_json::Value> = ALL_LAW_SLOTS
                .iter()
                .map(|&s| {
                    let tier = p.politics.tier_of(s);
                    serde_json::json!({
                        "slot": format!("{s:?}"),
                        "name": law_slot_name_zh(s),
                        "tier": tier,
                        "tier_name": law_tier_name_zh(s, tier),
                    })
                })
                .collect();
            let active_law = p.politics.active_enactment.as_ref().map(|a| {
                serde_json::json!({
                    "slot": format!("{:?}", a.slot),
                    "name": law_slot_name_zh(a.slot),
                    "target_tier": a.target_tier,
                    "phase": a.phase.label_zh(),
                    "progress_bps": a.progress_bps,
                    "success_bps": a.success_chance_bps,
                    "advance_bps": a.advance_chance_bps,
                    "debate_bps": a.debate_chance_bps,
                    "stall_bps": a.stall_chance_bps,
                    "setbacks": a.setbacks,
                })
            });
            let movements: Vec<serde_json::Value> = p
                .politics
                .movements
                .iter()
                .map(|mv| {
                    serde_json::json!({
                        "stratum": format!("{:?}", mv.stratum),
                        "stratum_name": stratum_name_zh(mv.stratum),
                        "slot_name": law_slot_name_zh(mv.target_slot),
                        "support_bps": mv.support_bps,
                        "activism_bps": mv.activism_bps,
                    })
                })
                .collect();
            let active_evt = p.active_event_id.as_deref().and_then(find_event).map(|e| {
                serde_json::json!({
                    "id": e.id,
                    "title": e.title_zh,
                    "body": e.body_zh,
                })
            });
            let rel_player = if p.id == world.player_polity_id {
                None
            } else {
                let (a, b) = if p.id < world.player_polity_id {
                    (p.id, world.player_polity_id)
                } else {
                    (world.player_polity_id, p.id)
                };
                world.pairwise_relations.get(&(a, b)).map(|r| {
                    serde_json::json!({
                        "trust_bps": r.trust_bps,
                        "favors_bps": r.favors_owed_bps,
                        "ae_bps": r.ae_bps,
                        "allied": r.allied,
                        "at_war": world.are_at_war(world.player_polity_id, p.id),
                        "embargo": world.embargoes.contains(&(a, b)),
                    })
                })
            };
            let stage1_json = serde_json::json!({
                "slaves": p.stage1.slaves_total,
                "corvee": p.stage1.corvee_pool,
                "piety_bps": p.stage1.temple_piety_bps,
                "cowrie": p.stage1.cowrie_credit,
                "token_level": p.stage1.clay_token_level,
                "token_bonus_bps": p.stage1.accounting_control_bonus_bps(),
                "phase": p.stage1.stage1_phase,
                "phase_name": civ_gameplay_proto::v3_stage1_types::stage1_phase_name_zh(p.stage1.stage1_phase),
                "executed_count": p.stage1.executed_ids.len(),
                "total_execs": p.stage1.total_executions,
                "executed_ids": p.stage1.executed_ids.iter().cloned().collect::<Vec<_>>(),
                "cooldowns": p.stage1.cooldowns,
            });
            serde_json::json!({
                "id": p.id,
                "name": p.name_zh,
                "color": p.color_hex,
                "personality": p.personality.label_zh(),
                "capital": p.capital_node,
                "treasury": p.treasury,
                "legitimacy_bps": p.legitimacy_bps,
                "unity_bps": p.unity_bps,
                "radicals_bps": p.politics.radicals_bps,
                "loyalists_bps": p.politics.loyalists_bps,
                "cooldown_q": p.politics.cancel_cooldown_q,
                "is_rebel": p.is_rebel,
                "ai_enabled": p.ai_enabled,
                "nodes": polity_nodes.get(&p.id).copied().unwrap_or(0),
                "pop": polity_pop.get(&p.id).copied().unwrap_or(0),
                "troops": polity_troops.get(&p.id).copied().unwrap_or(0),
                "gdp": p.market.gdp_estimate,
                "mapi_bps": p.market.base_mapi_bps,
                "tariff_rev": p.market.tariff_revenue_last_q,
                "age": age_name_zh(p.civ.age),
                "era_score": p.civ.era_score,
                "civic_points": p.civ.civic_points,
                "wonders": p.civ.wonders_built,
                "dedication": p.civ.active_dedication.clone().unwrap_or_default(),
                "traditions": p.civ.unlocked_traditions.iter().map(|t| format!("{t:?}")).collect::<Vec<_>>(),
                "focus_active": p.focus.active_id.clone().unwrap_or_default(),
                "focus_elapsed": p.focus.elapsed_q,
                "focus_total": p.focus.total_q,
                "focus_completed": p.focus.completed.iter().cloned().collect::<Vec<_>>(),
                "goods": goods_arr,
                "igs": ig_arr,
                "law_tiers": law_tiers,
                "active_law": active_law,
                "movements": movements,
                "active_event": active_evt,
                "rel_to_player": rel_player,
                "stage1": stage1_json,
            })
        })
        .collect();

    let plays_json: Vec<serde_json::Value> = world
        .diplomatic_plays
        .iter()
        .filter(|p| !p.resolved)
        .map(|p| {
            serde_json::json!({
                "id": p.id,
                "initiator": p.initiator,
                "target": p.target,
                "demand": p.demand.label_zh(),
                "escalation": p.escalation,
                "init_maneuvers": p.initiator_maneuvers,
                "targ_maneuvers": p.target_maneuvers,
                "init_side": p.initiator_side.iter().copied().collect::<Vec<_>>(),
                "targ_side": p.target_side.iter().copied().collect::<Vec<_>>(),
            })
        })
        .collect();

    let wars_json: Vec<serde_json::Value> = world
        .wars
        .iter()
        .map(|w| {
            serde_json::json!({
                "id": w.id,
                "attackers": w.attackers.iter().copied().collect::<Vec<_>>(),
                "defenders": w.defenders.iter().copied().collect::<Vec<_>>(),
                "demand": w.demand.label_zh(),
                "warscore_bps": w.warscore_bps,
                "att_ex_bps": w.attacker_exhaustion_bps,
                "def_ex_bps": w.defender_exhaustion_bps,
                "att_posture": w.attacker_posture.label_zh(),
                "def_posture": w.defender_posture.label_zh(),
                "contested_node": w.contested_node.unwrap_or(0),
                "siege_bps": w.siege_progress_bps,
                "quarters": w.quarters_elapsed,
                "casualties": w.total_casualties,
            })
        })
        .collect();

    let routes_json: Vec<serde_json::Value> = world
        .trade_routes
        .iter()
        .map(|r| {
            serde_json::json!({
                "id": r.id,
                "from": r.from_polity,
                "to": r.to_polity,
                "good": good_name_zh(r.good),
                "volume": r.volume,
                "shipment": world.last_shipments.get(&r.id),
                "active": r.active,
            })
        })
        .collect();

    let mut out = serde_json::json!({
        "ok": true,
        "seed": world.seed.to_string(),
        "quarter": world.quarter_index,
        "calendar_zh": format_calendar_zh(world.quarter_index, StepGranularity::Quarter),
        "stage1_calendar_zh": civ_gameplay_proto::v3_stage1_catalog::stage1_calendar_zh(world.quarter_index),
        "stage1_action_total": civ_gameplay_proto::v3_stage1_catalog::stage1_action_count(),
        "stage1_grain_net_g": world.stage1_grain_net_g.to_string(),
        "epoch_index": world.epoch.index(),
        "epoch_title": world.epoch.title_zh(),
        "epoch_audio": world.epoch.audio_slot(),
        "player_polity_id": world.player_polity_id,
        "legitimacy_bps": world.legitimacy_bps,
        "unity_bps": world.unity_bps,
        "total_pop": world.total_population(),
        "total_grain_and_estate_g": world.total_grain_and_estate_g().to_string(),
        "total_transit_loss_g": world.total_transit_loss_g,
        "total_war_casualties": world.total_war_casualties,
        "total_secessions": world.total_secessions,
        "total_wars_fought": world.total_wars_fought,
        "ai_commands": world.ai_commands_executed,
        "residual_checked": note != Some("command") && world.quarter_index>0,
        "pop_err": last_err.0,
        "grain_err_g": last_err.1,
        "commands": world.command_count,
        "laws_count": world.laws.len(),
        "digest": world.state_digest(),
        "basins": basins,
        "nodes": sample_nodes,
        "edges": edges,
        "polities": polities_json,
        "plays": plays_json,
        "wars": wars_json,
        "trade_routes": routes_json,
        "works": world.works,
        "plans": civ_gameplay_proto::river_works::PLANS,
        "food_book": world.food_book,
        "chronicle": world.chronicle,
        "note": note.unwrap_or(""),
    });
    if let Some(obj) = out.as_object_mut() {
        obj.insert(
            "digest_v2".into(),
            serde_json::json!(world.state_digest_v2()),
        );
        obj.insert(
            "food_book_ring_len".into(),
            serde_json::json!(world.food_book_ring.len()),
        );
        obj.insert(
            "audit_log_len".into(),
            serde_json::json!(world.audit_log.len()),
        );
        obj.insert("contracts".into(), serde_json::json!(world.contracts));
    }
    out
}

impl HtmWorld {
    fn advance_china(&mut self, quarters: i64, revision: u8) -> GString {
        if !(1..=40).contains(&quarters) {
            return serialize(&serde_json::json!({
                "ok": false,
                "error": "quarters must be in 1..=40",
            }));
        }
        let Some(world) = self.v4_china.as_mut() else {
            return serialize(&serde_json::json!({
                "ok": false,
                "error": "V4 China campaign not opened",
            }));
        };
        for _ in 0..(quarters as usize) {
            if world.quarter >= civ_gameplay_proto::china_campaign_v4::TOTAL_CAMPAIGN_QUARTERS {
                break;
            }
            if revision == 3 {
                world.step_river();
            } else if revision == 2 {
                world.step_shanhe();
            } else {
                world.step_quarter();
            }
            if world.auto_brake_reason.is_some() {
                break;
            }
        }
        serialize(&v4_china_summary_json(world))
    }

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

    fn load_strategy_slot(&mut self, slot: i64, replay_cmd_log: bool) -> GString {
        if !(0..=9).contains(&slot) {
            return serialize(&serde_json::json!({"ok": false, "error": "invalid strategy slot"}));
        }
        let vault = match open_strategy_v3_vault(slot) {
            Ok(v) => v,
            Err(err) => return serialize(&serde_json::json!({"ok": false, "error": err})),
        };
        match load_strategy_from_vault(&vault, slot, replay_cmd_log) {
            Ok((world, last_seq, replayed)) => {
                let mut snap = causal_snapshot_json(&world, (0, 0), Some("loaded"));
                if let Some(obj) = snap.as_object_mut() {
                    obj.insert("slot".into(), serde_json::json!(slot));
                    obj.insert("replayed_entries".into(), serde_json::json!(replayed));
                    obj.insert("cmd_seq".into(), serde_json::json!(last_seq));
                }
                self.v2_causal = Some(world);
                self.v2_causal_slot = Some(slot);
                self.v2_causal_cmd_seq = last_seq;
                serialize(&snap)
            }
            Err(err) => serialize(&serde_json::json!({"ok": false, "error": err})),
        }
    }
}

#[derive(serde::Serialize, serde::Deserialize)]
struct CheckpointEnvelope {
    version: u32,
    digest_v2: String,
    cmd_seq: u64,
    world_bytes: Vec<u8>,
}

#[derive(serde::Serialize, serde::Deserialize)]
enum CmdLogRecord {
    Command {
        cmd: CausalCommand,
        expected_digest: String,
    },
    Step {
        quarters: u64,
        expected_digest: String,
    },
    Snapshot {
        expected_digest: String,
        world_bytes: Vec<u8>,
    },
}

fn strategy_world_id(slot: i64) -> String {
    if slot == 0 {
        "strategy-smoke-0".to_string()
    } else {
        format!("strategy-slot-{slot}")
    }
}

fn persist_cmd_log_entry(
    vault: &mut civ_storage::save_v3::SaveVaultV3,
    slot: i64,
    current_seq: u64,
    cmd_quarter: u64,
    head_quarter: u64,
    rec: &CmdLogRecord,
) -> Result<u64, String> {
    let wid = strategy_world_id(slot);
    let next_seq = current_seq
        .checked_add(1)
        .ok_or_else(|| "cmd_log seq overflow".to_string())?;
    let raw = serde_json::to_vec(rec).map_err(|e| format!("encode cmd_log record: {e}"))?;
    vault.append_cmd_log_and_head(&wid, next_seq, cmd_quarter, head_quarter, &raw)?;
    Ok(next_seq)
}

fn save_strategy_to_vault(
    vault: &mut civ_storage::save_v3::SaveVaultV3,
    slot: i64,
    world: &StrategyWorldV2,
) -> Result<(u64, serde_json::Value), String> {
    use civ_storage::save_v3::CheckpointSaveOutcome;
    let wid = strategy_world_id(slot);
    let digest = world.state_digest_v2();
    let q = world.quarter_index;
    let existing_head_quarter = if vault.has_checkpoint(&wid)? {
        let latest = vault.load_latest(&wid)?;
        let latest_env: CheckpointEnvelope = serde_json::from_slice(&latest.payload)
            .map_err(|e| format!("decode existing checkpoint for slot {slot}: {e}"))?;
        let latest_world = StrategyWorldV2::from_checkpoint_bytes(&latest_env.world_bytes)?;
        if latest_world.seed != world.seed {
            return Err(format!(
                "refusing to save into slot {slot} quarter {q}: seed mismatch ({} != {})",
                latest_world.seed, world.seed
            ));
        }
        Some(latest.target_quarter)
    } else {
        None
    };
    let world_bytes = world.to_checkpoint_bytes()?;
    let cur_seq = vault.latest_cmd_seq(&wid)?;
    let env = CheckpointEnvelope {
        version: 31,
        digest_v2: digest.clone(),
        cmd_seq: cur_seq,
        world_bytes: world_bytes.clone(),
    };
    let env_bytes =
        serde_json::to_vec(&env).map_err(|e| format!("encode checkpoint envelope: {e}"))?;
    match vault.save_checkpoint_outcome(&wid, q, &env_bytes)? {
        CheckpointSaveOutcome::Saved(meta) | CheckpointSaveOutcome::AlreadyIdentical(meta) => {
            vault.record_head_quarter(&wid, q)?;
            Ok((
                cur_seq,
                serde_json::json!({
                    "ok": true,
                    "slot": slot,
                    "quarter": q,
                    "seq": cur_seq,
                    "sha256": meta.sha256_hex,
                    "digest_v2": digest,
                }),
            ))
        }
        CheckpointSaveOutcome::Conflict { .. } => {
            if let Some(head_q) = existing_head_quarter
                && q < head_q
            {
                return Err(format!(
                    "refusing to save conflicting snapshot into slot {slot} at quarter {q} behind head_quarter {head_q}"
                ));
            }
            // Confirm the existing checkpoint at this quarter also belongs to the same world seed
            // before intentionally appending a mid-quarter snapshot into `v3_cmd_log`.
            let existing = vault.load_at(&wid, q)?;
            let existing_env: CheckpointEnvelope = serde_json::from_slice(&existing.payload)
                .map_err(|e| format!("decode existing checkpoint at q{q}: {e}"))?;
            let existing_world = StrategyWorldV2::from_checkpoint_bytes(&existing_env.world_bytes)?;
            if existing_world.seed != world.seed {
                return Err(format!(
                    "refusing to overwrite slot {slot} quarter {q}: seed mismatch ({} != {})",
                    existing_world.seed, world.seed
                ));
            }
            let next_seq = cur_seq
                .checked_add(1)
                .ok_or_else(|| "cmd_log seq overflow".to_string())?;
            let rec = CmdLogRecord::Snapshot {
                expected_digest: digest.clone(),
                world_bytes,
            };
            let raw =
                serde_json::to_vec(&rec).map_err(|e| format!("encode snapshot record: {e}"))?;
            vault.append_cmd_log_and_head(&wid, next_seq, q, q, &raw)?;
            Ok((
                next_seq,
                serde_json::json!({
                    "ok": true,
                    "slot": slot,
                    "quarter": q,
                    "seq": next_seq,
                    "digest_v2": digest,
                    "cmd_log_snapshot": true,
                }),
            ))
        }
    }
}

fn load_strategy_from_vault(
    vault: &civ_storage::save_v3::SaveVaultV3,
    slot: i64,
    replay_cmd_log: bool,
) -> Result<(StrategyWorldV2, u64, usize), String> {
    let wid = strategy_world_id(slot);
    let loaded = vault.load_latest(&wid)?;
    let env: CheckpointEnvelope =
        serde_json::from_slice(&loaded.payload).map_err(|e| e.to_string())?;
    let mut world = StrategyWorldV2::from_checkpoint_bytes(&env.world_bytes)?;
    if world.state_digest_v2() != env.digest_v2 {
        return Err("checkpoint state_digest_v2 mismatch".to_string());
    }
    let latest_seq_in_log = vault.latest_cmd_seq(&wid)?;
    let mut last_seq = env.cmd_seq;
    let mut replayed = 0usize;
    if replay_cmd_log {
        let entries = vault.load_cmd_log_from_quarter(&wid, loaded.checkpoint_quarter)?;
        for (seq, _q, raw) in entries {
            if seq <= env.cmd_seq {
                continue;
            }
            let expected_seq = last_seq
                .checked_add(1)
                .ok_or_else(|| "cmd_log seq overflow".to_string())?;
            if seq != expected_seq {
                return Err(format!(
                    "non-contiguous cmd_log seq during resume: expected {expected_seq}, got {seq}"
                ));
            }
            let rec: CmdLogRecord = serde_json::from_slice(&raw)
                .map_err(|err| format!("decode cmd_log seq={seq}: {err}"))?;
            match rec {
                CmdLogRecord::Command {
                    cmd,
                    expected_digest,
                } => {
                    world
                        .apply_command(cmd)
                        .map_err(|err| format!("replay command seq={seq} failed: {err}"))?;
                    if world.state_digest_v2() != expected_digest {
                        return Err(format!("replay digest mismatch after command seq={seq}"));
                    }
                }
                CmdLogRecord::Step {
                    quarters,
                    expected_digest,
                } => {
                    for _ in 0..quarters {
                        world
                            .step_quarter()
                            .map_err(|err| format!("replay step seq={seq} failed: {err}"))?;
                    }
                    if world.state_digest_v2() != expected_digest {
                        return Err(format!("replay digest mismatch after step seq={seq}"));
                    }
                }
                CmdLogRecord::Snapshot {
                    expected_digest,
                    world_bytes,
                } => {
                    world = StrategyWorldV2::from_checkpoint_bytes(&world_bytes)
                        .map_err(|err| format!("decode snapshot seq={seq}: {err}"))?;
                    if world.state_digest_v2() != expected_digest {
                        return Err(format!("snapshot digest mismatch at seq={seq}"));
                    }
                }
            }
            last_seq = seq;
            replayed += 1;
        }
    } else {
        let entries_after = vault.load_cmd_log_from_quarter(&wid, loaded.checkpoint_quarter)?;
        let has_unreplayed_cmd = entries_after.iter().any(|(seq, _, _)| *seq > env.cmd_seq);
        if loaded.target_quarter > loaded.checkpoint_quarter
            || latest_seq_in_log > env.cmd_seq
            || has_unreplayed_cmd
        {
            return Err(format!(
                "slot {slot} has unreplayed state beyond checkpoint q{} (head q{}, cmd_seq {} > {}); use v2_causal_resume({slot}) instead of v2_causal_load({slot})",
                loaded.checkpoint_quarter, loaded.target_quarter, latest_seq_in_log, env.cmd_seq
            ));
        }
        last_seq = env.cmd_seq;
    }
    Ok((world, last_seq, replayed))
}

fn open_strategy_v3_vault(slot: i64) -> Result<civ_storage::save_v3::SaveVaultV3, String> {
    let exe = std::env::current_exe().map_err(|e| format!("current_exe: {e}"))?;
    let exe_dir = exe
        .parent()
        .ok_or_else(|| "executable parent missing".to_string())?;
    let folder = if slot == 0 {
        "smoke-0".to_string()
    } else {
        format!("slot-{slot}")
    };
    let dir = civ_storage::location::user_dir(exe_dir)
        .map_err(|e| e.to_string())?
        .join("strategy-v3")
        .join(folder);
    std::fs::create_dir_all(&dir).map_err(|e| format!("create strategy-v3 dir: {e}"))?;
    civ_storage::save_v3::SaveVaultV3::open(&dir.join("save_v3.sqlite"))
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

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_vault(tag: &str) -> (std::path::PathBuf, civ_storage::save_v3::SaveVaultV3) {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-wb-{tag}-{stamp}"));
        std::fs::create_dir_all(&dir).unwrap();
        let vault = civ_storage::save_v3::SaveVaultV3::open(&dir.join("save_v3.sqlite")).unwrap();
        (dir, vault)
    }

    #[test]
    fn dirty_load_fails_closed_cross_seed_and_rewind_snapshots_rejected() {
        let (dir, mut vault) = temp_vault("seq-seed");
        let mut w = StrategyWorldV2::create(600_050).unwrap();
        for _ in 0..5 {
            w.step_quarter().unwrap();
        }
        let (seq0, _) = save_strategy_to_vault(&mut vault, 1, &w).unwrap();
        assert_eq!(seq0, 0);

        // Clean checkpoint with no unreplayed log entries loads normally via v2_causal_load.
        let (clean_cp, clean_seq, clean_replayed) =
            load_strategy_from_vault(&vault, 1, false).unwrap();
        assert_eq!(clean_replayed, 0);
        assert_eq!(clean_seq, 0);
        assert_eq!(clean_cp.state_digest_v2(), w.state_digest_v2());

        // Apply a command and a step on slot 1 (advancing head_quarter to Q6, seq=2).
        let cmd1 = CausalCommand::SelectFocus {
            focus_id: "HYD_1_DIKE".into(),
        };
        w.apply_command(cmd1.clone()).unwrap();
        let rec1 = CmdLogRecord::Command {
            cmd: cmd1,
            expected_digest: w.state_digest_v2(),
        };
        let seq1 =
            persist_cmd_log_entry(&mut vault, 1, seq0, w.quarter_index, w.quarter_index, &rec1)
                .unwrap();
        assert_eq!(seq1, 1);

        let pre_q = w.quarter_index;
        w.step_quarter().unwrap();
        let rec2 = CmdLogRecord::Step {
            quarters: 1,
            expected_digest: w.state_digest_v2(),
        };
        let seq2 =
            persist_cmd_log_entry(&mut vault, 1, seq1, pre_q, w.quarter_index, &rec2).unwrap();
        assert_eq!(seq2, 2);

        // Challenge 1 regression: plain v2_causal_load(1) MUST fail closed when Q6 log entries
        // exist beyond the Q5 checkpoint instead of binding a stale world to seq=2.
        let load_err = load_strategy_from_vault(&vault, 1, false).unwrap_err();
        assert!(
            load_err.contains("v2_causal_resume"),
            "expected resume guidance, got: {load_err}"
        );

        // Resume remains completely uncorrupted after the rejected plain load.
        let (resumed_after_reject, resumed_seq_0, resumed_count_0) =
            load_strategy_from_vault(&vault, 1, true).unwrap();
        assert_eq!(resumed_seq_0, 2);
        assert_eq!(resumed_count_0, 2);
        assert_eq!(resumed_after_reject.state_digest_v2(), w.state_digest_v2());

        // Challenge 2 regression: saving a DIFFERENT seed into slot 1 at Q6 (or Q5) MUST fail closed.
        let mut foreign_q6 = StrategyWorldV2::create(999_999).unwrap();
        for _ in 0..6 {
            foreign_q6.step_quarter().unwrap();
        }
        let cross_q_err = save_strategy_to_vault(&mut vault, 1, &foreign_q6).unwrap_err();
        assert!(
            cross_q_err.contains("seed mismatch"),
            "expected seed mismatch, got: {cross_q_err}"
        );

        let mut foreign_q5 = StrategyWorldV2::create(999_999).unwrap();
        for _ in 0..5 {
            foreign_q5.step_quarter().unwrap();
        }
        assert!(save_strategy_to_vault(&mut vault, 1, &foreign_q5).is_err());

        // Challenge 3 regression: Conflict Snapshot at Q5 while head_quarter=6 MUST fail closed
        // so resume never rewinds behind head_quarter.
        let mut w_q5 = StrategyWorldV2::create(600_050).unwrap();
        for _ in 0..5 {
            w_q5.step_quarter().unwrap();
        }
        w_q5.apply_command(CausalCommand::SetTariff {
            good: civ_protocol::v2::StrategicGood::Copper,
            tariff_bps: 900,
        })
        .unwrap();
        let rewind_err = save_strategy_to_vault(&mut vault, 1, &w_q5).unwrap_err();
        assert!(
            rewind_err.contains("behind head_quarter"),
            "expected rewind rejection, got: {rewind_err}"
        );

        // Next command persisted using resumed_seq_0 succeeds cleanly (seq=3) and resumes identically.
        w.apply_command(CausalCommand::SetTariff {
            good: civ_protocol::v2::StrategicGood::Timber,
            tariff_bps: 1200,
        })
        .unwrap();
        let rec3 = CmdLogRecord::Command {
            cmd: CausalCommand::SetTariff {
                good: civ_protocol::v2::StrategicGood::Timber,
                tariff_bps: 1200,
            },
            expected_digest: w.state_digest_v2(),
        };
        let seq3 = persist_cmd_log_entry(
            &mut vault,
            1,
            resumed_seq_0,
            w.quarter_index,
            w.quarter_index,
            &rec3,
        )
        .unwrap();
        assert_eq!(seq3, 3);

        let (resumed, resumed_seq, resumed_count) =
            load_strategy_from_vault(&vault, 1, true).unwrap();
        assert_eq!(resumed_seq, 3);
        assert_eq!(resumed_count, 3);
        assert_eq!(resumed.state_digest_v2(), w.state_digest_v2());

        // Saving a clean Q6 checkpoint enables plain v2_causal_load(1) again.
        let (q6_seq, _) = save_strategy_to_vault(&mut vault, 1, &w).unwrap();
        assert_eq!(q6_seq, 3);
        let (loaded_q6, loaded_q6_seq, loaded_q6_replayed) =
            load_strategy_from_vault(&vault, 1, false).unwrap();
        assert_eq!(loaded_q6_seq, 3);
        assert_eq!(loaded_q6_replayed, 0);
        assert_eq!(loaded_q6.state_digest_v2(), w.state_digest_v2());

        // Same-quarter Conflict Snapshot at head_quarter (Q6 == head_quarter 6) with SAME seed succeeds!
        let mut w_q6_alt = w.clone();
        w_q6_alt
            .apply_command(CausalCommand::SetTariff {
                good: civ_protocol::v2::StrategicGood::Copper,
                tariff_bps: 900,
            })
            .unwrap();
        let (snap_seq, snap_resp) = save_strategy_to_vault(&mut vault, 1, &w_q6_alt).unwrap();
        assert_eq!(snap_seq, 4);
        assert_eq!(snap_resp["cmd_log_snapshot"], serde_json::json!(true));
        let (resumed_alt, resumed_alt_seq, _) = load_strategy_from_vault(&vault, 1, true).unwrap();
        assert_eq!(resumed_alt_seq, 4);
        assert_eq!(resumed_alt.quarter_index, 6);
        assert_eq!(resumed_alt.state_digest_v2(), w_q6_alt.state_digest_v2());

        // Error propagation: writing with stale seq=0 fails loudly instead of swallowing!
        let err = persist_cmd_log_entry(&mut vault, 1, 0, w.quarter_index, w.quarter_index, &rec3);
        assert!(err.is_err());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn smoke_slot_zero_uses_isolated_world_id() {
        assert_eq!(strategy_world_id(0), "strategy-smoke-0");
        assert_eq!(strategy_world_id(9), "strategy-slot-9");
    }
}
