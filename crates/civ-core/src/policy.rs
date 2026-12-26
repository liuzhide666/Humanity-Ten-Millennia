use civ_protocol::command::{CommandEvent, CommandStatus, PlayerCommand, Reason, Receipt, Target};
use std::collections::{BTreeMap, BTreeSet};

const CAPACITY: usize = 256;
type Order = (u64, u64);

#[derive(Clone, Copy)]
struct Lease {
    enabled: bool,
    expires: Option<u64>,
}

#[derive(Clone, Default)]
pub(crate) struct Schedule {
    records: BTreeMap<u64, (PlayerCommand, Receipt)>,
    queued: BTreeSet<Order>,
    active: BTreeMap<Order, Lease>,
    events: Vec<CommandEvent>,
}

pub(crate) struct SeasonPolicy {
    active: BTreeMap<Order, Lease>,
    ready: Vec<Order>,
    updates: Vec<Receipt>,
    pub enabled: bool,
}

fn receipt(
    world_id: u64,
    command_id: u64,
    quarter: u64,
    status: CommandStatus,
    reason_code: Reason,
) -> Receipt {
    Receipt {
        world_id,
        command_id,
        quarter,
        status,
        reason_code,
    }
}

impl Schedule {
    pub fn record_count(&self) -> usize {
        self.records.len()
    }
    pub fn submit(
        &mut self,
        world: u64,
        quarter: u64,
        stopped: bool,
        command: PlayerCommand,
    ) -> Receipt {
        let id = command.command_id;
        let reject = |reason| receipt(world, id, quarter, CommandStatus::Rejected, reason);
        if command.world_id != world {
            return reject(Reason::WrongWorld);
        }
        if let Some((registered, latest)) = self.records.get(&id) {
            return if registered == &command {
                *latest
            } else {
                reject(Reason::IdConflict)
            };
        }
        if id == 0
            || self
                .records
                .last_key_value()
                .is_some_and(|(last, _)| id <= *last)
        {
            return reject(Reason::NonMonotonicId);
        }
        let valid_duration = match command.duration_quarters {
            -1 => true,
            duration if duration > 0 => command
                .effective_quarter
                .checked_add(duration as u64)
                .is_some(),
            _ => false,
        };
        let reason = if stopped {
            Reason::WorldStopped
        } else if command.target != Target::World {
            Reason::WorldTargetRequired
        } else if command.submitted_quarter != quarter {
            Reason::SubmissionQuarterMismatch
        } else if command.effective_quarter < quarter {
            Reason::EffectiveInPast
        } else if !valid_duration {
            Reason::InvalidDuration
        } else {
            Reason::None
        };
        let response = if reason != Reason::None {
            reject(reason)
        } else {
            if self.queued.len() + self.active.len() >= CAPACITY {
                return reject(Reason::QueueFull);
            }
            self.queued.insert((command.effective_quarter, id));
            receipt(world, id, quarter, CommandStatus::Queued, Reason::None)
        };
        self.events.push(CommandEvent {
            command: command.clone(),
            receipt: response,
        });
        self.records.insert(id, (command, response));
        response
    }

    pub fn cancel(&mut self, world: u64, quarter: u64, id: u64, reason: Reason) -> Receipt {
        let Some((command, latest)) = self.records.get(&id) else {
            return receipt(
                world,
                id,
                quarter,
                CommandStatus::Rejected,
                Reason::UnknownCommand,
            );
        };
        let order = (command.effective_quarter, id);
        if !self.queued.remove(&order) && self.active.remove(&order).is_none() {
            return *latest;
        }
        let update = receipt(world, id, quarter, CommandStatus::Cancelled, reason);
        self.record(update);
        update
    }

    pub fn stop(&mut self, world: u64, quarter: u64) {
        let ids: Vec<_> = self
            .queued
            .iter()
            .chain(self.active.keys())
            .map(|&(_, id)| id)
            .collect();
        for id in ids {
            self.cancel(world, quarter, id, Reason::WorldStopped);
        }
    }

    pub fn evaluate(&self, world: u64, quarter: u64, baseline: bool) -> SeasonPolicy {
        let enabled = |active: &BTreeMap<Order, Lease>| {
            active
                .last_key_value()
                .map_or(baseline, |(_, lease)| lease.enabled)
        };
        let mut active = self.active.clone();
        let mut updates = Vec::new();
        active.retain(|&(_, id), lease| {
            let live = lease.expires.is_none_or(|end| end > quarter);
            if !live {
                updates.push(receipt(
                    world,
                    id,
                    quarter,
                    CommandStatus::Cancelled,
                    Reason::DurationElapsed,
                ));
            }
            live
        });
        let ready: Vec<_> = self.queued.range(..=(quarter, u64::MAX)).copied().collect();
        for &(effective, id) in &ready {
            let cmd = &self.records[&id].0;
            if cmd
                .preconditions
                .reserve_enabled
                .is_some_and(|expected| expected != enabled(&active))
            {
                updates.push(receipt(
                    world,
                    id,
                    quarter,
                    CommandStatus::Rejected,
                    Reason::PreconditionMismatch,
                ));
                continue;
            }
            let expires =
                (cmd.duration_quarters > 0).then(|| effective + cmd.duration_quarters as u64);
            active.insert(
                (effective, id),
                Lease {
                    enabled: cmd.payload.enabled,
                    expires,
                },
            );
            updates.push(receipt(
                world,
                id,
                quarter,
                CommandStatus::Applied,
                Reason::None,
            ));
        }
        SeasonPolicy {
            enabled: enabled(&active),
            active,
            ready,
            updates,
        }
    }

    pub fn commit(&mut self, decision: SeasonPolicy) {
        self.active = decision.active;
        for entry in decision.ready {
            self.queued.remove(&entry);
        }
        for update in decision.updates {
            self.record(update);
        }
    }

    pub fn receipt(&self, id: u64) -> Option<Receipt> {
        self.records.get(&id).map(|(_, latest)| *latest)
    }

    pub fn events(&self) -> &[CommandEvent] {
        &self.events
    }

    fn record(&mut self, update: Receipt) {
        let (command, latest) = self
            .records
            .get_mut(&update.command_id)
            .expect("registered policy");
        *latest = update;
        self.events.push(CommandEvent {
            command: command.clone(),
            receipt: update,
        });
    }
}
