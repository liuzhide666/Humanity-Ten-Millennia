//! Native world lifecycle. Player policy is staged before S0 and committed with S6.

use crate::{
    Checked,
    policy::Schedule,
    simulation::snapshot,
    world::{self, Ledgers, RngIdentity, Row},
};
use civ_protocol::{
    authority::Registry,
    command::{CommandEvent, PlayerCommand, Reason, Receipt, command_log_hash},
    model::{Config, CoreState, Snapshot, Telemetry},
    render::QuarterObservations,
    workload::Workload,
};
use serde::Serialize;
use std::sync::{
    Arc,
    atomic::{AtomicBool, Ordering},
};

#[derive(Clone, Default)]
pub struct CancelToken(Arc<AtomicBool>);

impl CancelToken {
    pub fn cancel(&self) {
        self.0.store(true, Ordering::Release);
    }
    pub fn is_cancelled(&self) -> bool {
        self.0.load(Ordering::Acquire)
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
pub enum AdvanceStop {
    Reached,
    Paused,
    Cancelled,
    Stopped,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
pub struct AdvanceReport {
    pub committed: u64,
    pub stop: AdvanceStop,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
pub enum WorldStatus {
    Running,
    Paused,
    Stopped,
}

#[derive(Clone, Serialize)]
pub struct QuarterRecord {
    pub quarter: u64,
    pub row: Row,
    pub ledgers: Ledgers,
    pub settlement_telemetry: Vec<(u64, Telemetry)>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub observations: Option<QuarterObservations>,
    #[serde(skip)]
    pub(crate) rng: Vec<RngIdentity>,
    pub public_reserve: bool,
}

#[derive(Clone)]
pub struct World {
    id: u64,
    parent: Option<u64>,
    start_config: Config,
    config: Config,
    state: CoreState,
    ui: Vec<Telemetry>,
    climate: Option<f64>,
    schedule: Schedule,
    history: Vec<QuarterRecord>,
    status: WorldStatus,
    observe: bool,
}

pub struct Checkpoint(World);

impl World {
    pub fn create(id: u64, seed: u64) -> Checked<Self> {
        let initial = Registry::embedded()?.genesis(seed)?;
        Ok(Self::from_approved(id, &initial, None))
    }

    pub fn load_genesis(id: u64, registry: &Registry, initial: &Snapshot) -> Checked<Self> {
        initial.validate()?;
        registry.verify_config(initial)?;
        registry.verify_genesis(initial, false)?;
        Ok(Self::from_approved(id, initial, None))
    }

    pub fn from_workload(id: u64, work: &Workload) -> Self {
        Self::from_approved(id, work.initial_snapshot(), work.climate())
    }

    fn from_approved(id: u64, start: &Snapshot, climate: Option<f64>) -> Self {
        let ui = start
            .state
            .settlements
            .iter()
            .map(|s| start.ui_telemetry[&s.settlement_id.to_string()])
            .collect();
        Self {
            id,
            parent: None,
            start_config: start.config.clone(),
            config: start.config.clone(),
            state: start.state.clone(),
            ui,
            climate,
            schedule: Schedule::default(),
            history: Vec::new(),
            status: WorldStatus::Running,
            observe: false,
        }
    }

    pub(crate) fn can_observe(&self) -> bool {
        self.history.iter().all(|q| q.observations.is_some())
    }

    pub(crate) fn discard_unobserved_v1_prefix(&mut self) {
        self.history.clear();
    }

    pub(crate) fn enable_observation(&mut self) {
        self.observe = true;
    }

    pub fn world_id(&self) -> u64 {
        self.id
    }
    pub fn parent_world_id(&self) -> Option<u64> {
        self.parent
    }
    pub fn tick(&self) -> u64 {
        self.state.quarter_index
    }
    pub fn status(&self) -> WorldStatus {
        self.status
    }
    pub fn state(&self) -> &CoreState {
        &self.state
    }
    pub fn config(&self) -> &Config {
        &self.config
    }
    pub fn history(&self) -> &[QuarterRecord] {
        &self.history
    }
    pub fn command_events(&self) -> &[CommandEvent] {
        self.schedule.events()
    }
    pub(crate) fn schedule_count(&self) -> usize {
        self.schedule.record_count()
    }
    pub fn receipt(&self, id: u64) -> Option<Receipt> {
        self.schedule.receipt(id)
    }

    pub fn command_hash(&self) -> Checked<String> {
        command_log_hash(self.command_events())
    }

    pub fn snapshot(&self) -> Checked<Snapshot> {
        snapshot(&self.state, &self.config, &self.ui)
    }

    pub fn pause(&mut self) {
        if self.status == WorldStatus::Running {
            self.status = WorldStatus::Paused;
        }
    }

    pub fn resume(&mut self) {
        if self.status == WorldStatus::Paused {
            self.status = WorldStatus::Running;
        }
    }

    pub fn stop(&mut self) {
        self.status = WorldStatus::Stopped;
        self.schedule.stop(self.id, self.tick());
    }

    pub fn submit(&mut self, command: PlayerCommand) -> Receipt {
        self.schedule.submit(
            self.id,
            self.tick(),
            self.status == WorldStatus::Stopped,
            command,
        )
    }

    pub fn cancel_command(&mut self, id: u64) -> Receipt {
        self.schedule
            .cancel(self.id, self.tick(), id, Reason::PlayerCancelled)
    }

    pub fn checkpoint(&self) -> Checkpoint {
        Checkpoint(self.clone())
    }
    pub fn restore(checkpoint: Checkpoint) -> Self {
        checkpoint.0
    }

    pub fn fork(&self, id: u64) -> Checked<Self> {
        if id == self.id || self.parent == Some(id) || self.status == WorldStatus::Stopped {
            return Err("fork requires an unused world identity and a live source".into());
        }
        let mut branch = self.clone();
        branch.parent = Some(self.id);
        branch.id = id;
        Ok(branch)
    }

    pub fn advance(&mut self, quarters: u64, cancel: &CancelToken) -> Checked<AdvanceReport> {
        for committed in 0..quarters {
            let reason = match self.status {
                WorldStatus::Paused => Some(AdvanceStop::Paused),
                WorldStatus::Stopped => Some(AdvanceStop::Stopped),
                WorldStatus::Running if cancel.is_cancelled() => Some(AdvanceStop::Cancelled),
                WorldStatus::Running => None,
            };
            if let Some(stop) = reason {
                return Ok(AdvanceReport { committed, stop });
            }
            self.commit_quarter(false)?;
        }
        Ok(AdvanceReport {
            committed: quarters,
            stop: AdvanceStop::Reached,
        })
    }

    pub(crate) fn commit_quarter(&mut self, parallel: bool) -> Checked<()> {
        let q = self.tick();
        let decision = self
            .schedule
            .evaluate(self.id, q, self.start_config.factor_granary_reserve);
        let mut config = self.config.clone();
        config.factor_granary_reserve = decision.enabled;
        let output = if self.observe {
            world::step_observed(&self.state, &config, self.climate, parallel)?
        } else {
            world::step(&self.state, &config, self.climate, parallel, false)?
        };
        let settlement_telemetry = output
            .state
            .settlements
            .iter()
            .zip(output.ui.iter().copied())
            .map(|(s, ui)| (s.settlement_id, ui))
            .collect();
        self.history.push(QuarterRecord {
            quarter: q,
            row: output.row,
            ledgers: output.ledgers,
            settlement_telemetry,
            observations: output.observations,
            rng: output.rng,
            public_reserve: config.factor_granary_reserve,
        });
        self.state = output.state;
        self.ui = output.ui;
        self.config = config;
        self.schedule.commit(decision);
        Ok(())
    }
}

#[cfg(test)]
mod interruption {
    use super::*;
    use crate::worker::{Action, Reply, Worker};
    use std::time::{Duration, Instant};

    #[test]
    fn invalid_s1_input_stops_grant_without_changing_either_world() {
        let mut failed = World::create(1, 22).unwrap();
        let expected = failed.snapshot().unwrap().hashes;
        failed.climate = Some(-1.0); // Private fixture. Never exposed by the admission API.
        let w = Worker::spawn(failed, 2).unwrap();
        let good = Worker::spawn(World::create(2, 22).unwrap(), 2).unwrap();
        let send = |w: &Worker, a| {
            w.request(a)
                .unwrap()
                .recv_timeout(Duration::from_secs(4))
                .unwrap()
                .unwrap()
        };
        send(&w, Action::Advance(2));
        send(&good, Action::Advance(2));
        let until = Instant::now() + Duration::from_secs(4);
        loop {
            std::thread::sleep(Duration::from_millis(1));
            if let Reply::Status(s) = send(&w, Action::Status)
                && s.last_error.as_deref() == Some("invalid forced climate")
                && good.render_snapshot().version == 2
            {
                assert_eq!((s.tick, s.remaining), (0, 0));
                break;
            }
            assert!(Instant::now() < until)
        }
        let stopped = w.shutdown().unwrap();
        assert_eq!(stopped.snapshot().unwrap().hashes, expected);
        assert!(stopped.history().is_empty());
        assert_eq!(good.shutdown().unwrap().history().len(), 2);
    }
}
