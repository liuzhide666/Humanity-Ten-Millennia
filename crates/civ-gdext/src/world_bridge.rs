use civ_core::{
    runtime::World,
    worker::{Action, Ticket, Worker},
};
use civ_protocol::command::PlayerCommand;
use godot::prelude::*;
use std::collections::VecDeque;
use std::sync::mpsc::TryRecvError;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct HtmWorld {
    worker: Option<Worker>,
    replies: VecDeque<Ticket>,
    disk: Option<crate::desktop_store::Task>,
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
