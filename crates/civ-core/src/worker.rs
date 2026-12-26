//! A single native owner serializes external actions at quarterly boundaries.
use crate::{
    Checked,
    runtime::{QuarterRecord, World, WorldStatus},
};
use civ_protocol::{
    command::{CommandEvent, PlayerCommand, Receipt, canonical_id},
    model::Hashes,
    numeric::sha256,
    render::RenderSnapshotV2,
};
use rayon::{ThreadPool, ThreadPoolBuilder};
use serde::Serialize;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::{
    Arc, Mutex,
    mpsc::{self, Receiver, SyncSender, TryRecvError, TrySendError},
};
use std::thread::{self, JoinHandle};

const MAILBOX_CAPACITY: usize = 256;
const MAX_PAGE: usize = 256;

/// Actor limits bound pending requests separately from the reliable in-memory journal.
/// Reaching a limit rejects admission, never evicts history.
#[derive(Clone, Copy, Debug)]
pub struct RuntimeLimits {
    pub threads: usize,
    pub mailbox: usize,
    pub max_quarters: u64,
    pub max_command_ids: usize,
    pub telemetry_window: u64,
}
impl Default for RuntimeLimits {
    fn default() -> Self {
        Self {
            threads: 1,
            mailbox: MAILBOX_CAPACITY,
            max_quarters: 2000,
            max_command_ids: 8192,
            telemetry_window: 64,
        }
    }
}
impl RuntimeLimits {
    fn check(self, world: &World, expanded: bool) -> Checked<()> {
        if !matches!(self.threads, 1 | 4)
            || !(1..=MAILBOX_CAPACITY).contains(&self.mailbox)
            || !(1..=4096).contains(&self.telemetry_window)
            || !(1..=2000).contains(&self.max_quarters)
            || !(1..=8192).contains(&self.max_command_ids)
            || world.tick() > self.max_quarters
            || world.status() == WorldStatus::Stopped
            || world.tick() != world.history().len() as u64 // V1 gaps require an absolute-cursor reader.
            || (expanded && !world.can_observe())
            || world.schedule_count() > self.max_command_ids
        {
            return Err("unsupported runtime limits or incompatible checkpoint".into());
        }
        // Limit the retained settlement-quarter budget even on synthetic workloads.
        if (world.state().settlements.len() as u64).saturating_mul(self.max_quarters) > 409600 {
            return Err("journal budget exceeded".into());
        }
        Ok(())
    }
}

#[derive(Clone, Debug, Serialize)]
pub struct RenderSnapshot {
    #[serde(with = "canonical_id")]
    pub world_id: u64,
    pub version: u64,
    pub population: i64,
    pub grain_g: i64,
    pub public_reserve: bool,
}

impl RenderSnapshot {
    fn collect(world: &World) -> Self {
        let (population, grain_g) = world.history().last().map_or_else(
            || {
                (
                    world
                        .state()
                        .settlements
                        .iter()
                        .map(|s| s.population())
                        .sum(),
                    world
                        .state()
                        .settlements
                        .iter()
                        .map(|s| s.grain_stock_g)
                        .sum(),
                )
            },
            |q| (q.row.total_pop, q.ledgers.grain_after_g),
        );
        Self {
            world_id: world.world_id(),
            version: world.tick(),
            population,
            grain_g,
            public_reserve: world.config().factor_granary_reserve,
        }
    }
}

struct PublishedFrame {
    summary: Arc<RenderSnapshot>,
    view: Option<Arc<RenderSnapshotV2>>,
}

impl PublishedFrame {
    fn collect(world: &World, expanded: bool) -> Self {
        Self {
            summary: Arc::new(RenderSnapshot::collect(world)),
            view: expanded.then(|| Arc::new(crate::presentation::render(world))),
        }
    }
}

#[derive(Serialize)]
pub struct ScientificAudit {
    pub tick: u64,
    pub hashes: Hashes,
    pub rng_history_sha256: String,
    pub rng_streams: usize,
}

#[derive(Clone, Debug)]
pub enum Action {
    Advance(u64),
    /// Logical quarters per external clock pulse. Never skip a quarter.
    SetRate(u8),
    Pulse,
    Pause,
    Resume,
    CancelRun,
    Submit(PlayerCommand),
    CancelCommand(u64),
    Status,
    Audit,
    /// Local only. The GUI permits one outstanding capture.
    Freeze,
    Journal {
        from_quarter: u64,
        from_event: usize,
        limit: usize,
    },
    Acknowledge(u64),
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub enum MailboxError {
    QueueFull,
    Closed,
}

pub struct JournalPage {
    pub next_quarter: u64,
    pub next_event: usize,
    pub quarters: Vec<QuarterRecord>,
    pub events: Vec<CommandEvent>,
}

#[derive(Serialize)]
pub struct Status {
    pub tick: u64,
    pub world: WorldStatus,
    pub remaining: u64,
    pub telemetry_blocked: bool,
    pub rate: u8,
    pub last_error: Option<String>,
}

#[derive(Serialize)]
#[serde(tag = "reply", content = "data", rename_all = "SCREAMING_SNAKE_CASE")]
pub enum Reply {
    Accepted,
    Receipt(Receipt),
    Status(Status),
    Audit(ScientificAudit),
    #[serde(skip)]
    Frozen(Box<World>),
    Journal(JournalPage),
}

pub type Ticket = Receiver<Checked<Reply>>;
type Request = (Action, SyncSender<Checked<Reply>>);

pub struct Worker {
    sender: Option<SyncSender<Request>>,
    render: Arc<Mutex<PublishedFrame>>,
    task: Option<JoinHandle<World>>,
}

impl Worker {
    pub fn spawn(world: World, telemetry_window: u64) -> Checked<Self> {
        Self::with_limits(
            world,
            RuntimeLimits {
                telemetry_window,
                ..Default::default()
            },
            false,
        )
    }

    pub fn spawn_observed(world: World, telemetry_window: u64) -> Checked<Self> {
        Self::with_limits(
            world,
            RuntimeLimits {
                telemetry_window,
                ..Default::default()
            },
            true,
        )
    }

    pub fn with_limits(mut world: World, limits: RuntimeLimits, expanded: bool) -> Checked<Self> {
        limits.check(&world, expanded)?;
        let pool = if limits.threads == 1 {
            None
        } else {
            Some(
                ThreadPoolBuilder::new()
                    .num_threads(limits.threads)
                    .thread_name(|i| format!("htm-local-{i}"))
                    .build()
                    .map_err(|e| e.to_string())?,
            )
        };
        if expanded {
            world.enable_observation();
        }
        let render = Arc::new(Mutex::new(PublishedFrame::collect(&world, expanded)));
        let (sender, receiver) = mpsc::sync_channel(limits.mailbox);
        let frames = Arc::clone(&render);
        // New consumers must explicitly read and acknowledge restored quarters.
        let acked = 0;
        let owner = Actor {
            world,
            window: limits.telemetry_window,
            limits,
            pool,
            rate: 1,
            acked,
            delivered: acked,
            remaining: 0,
            error: None,
            expanded,
        };
        let task = thread::Builder::new()
            .name("htm-world-owner".into())
            .spawn(move || owner.run(&receiver, &frames))
            .map_err(|e| e.to_string())?;
        Ok(Self {
            sender: Some(sender),
            render,
            task: Some(task),
        })
    }

    pub fn request(&self, action: Action) -> Result<Ticket, MailboxError> {
        let sender = self.sender.as_ref().ok_or(MailboxError::Closed)?;
        let (reply, ticket) = mpsc::sync_channel(1);
        sender
            .try_send((action, reply))
            .map_err(|error| match error {
                TrySendError::Full(_) => MailboxError::QueueFull,
                TrySendError::Disconnected(_) => MailboxError::Closed,
            })?;
        Ok(ticket)
    }

    pub fn render_snapshot(&self) -> Arc<RenderSnapshot> {
        Arc::clone(&self.render.lock().expect("render slot lock").summary)
    }

    pub fn render_snapshot_v2(&self) -> Option<Arc<RenderSnapshotV2>> {
        self.render.lock().expect("render slot lock").view.clone()
    }

    /// Disconnect the queue, resolve admitted requests, then stop at a safe boundary.
    pub fn shutdown(mut self) -> Checked<World> {
        self.sender.take();
        self.task
            .take()
            .ok_or("worker already stopped")?
            .join()
            .map_err(|_| "native world worker panicked".into())
    }
}

impl Drop for Worker {
    fn drop(&mut self) {
        // Replies have independent one-element channels. Dropping the caller
        // cannot make a sender wait indefinitely. No render lock held on join.
        self.sender.take();
        if let Some(task) = self.task.take() {
            let _ = task.join();
        }
    }
}
struct Actor {
    limits: RuntimeLimits,
    pool: Option<ThreadPool>,
    rate: u8,
    world: World,
    window: u64,
    acked: u64,
    delivered: u64,
    remaining: u64,
    error: Option<String>,
    expanded: bool,
}

impl Actor {
    fn blocked(&self) -> bool {
        self.world.tick() - self.acked >= self.window
    }

    fn can_step(&self) -> bool {
        self.remaining > 0 && self.world.status() == WorldStatus::Running && !self.blocked()
    }

    fn run(mut self, receiver: &Receiver<Request>, render: &Mutex<PublishedFrame>) -> World {
        loop {
            let available = if self.can_step() {
                receiver.try_recv()
            } else {
                receiver.recv().map_err(|_| TryRecvError::Disconnected)
            };
            match available {
                Ok((action, response)) => {
                    let _ = response.send(self.handle(action));
                }
                Err(TryRecvError::Empty) => match self.step_safely() {
                    Ok(()) => {
                        self.remaining -= 1;
                        let next = PublishedFrame::collect(&self.world, self.expanded);
                        *render.lock().expect("render slot lock") = next;
                    }
                    Err(error) => {
                        self.error = Some(error);
                        self.remaining = 0;
                    }
                },
                Err(TryRecvError::Disconnected) => {
                    self.world.stop();
                    return self.world;
                }
            }
        }
    }

    fn step_safely(&mut self) -> Checked<()> {
        // Computing on immutable S0 inputs stages the policy and all output
        // before the infallible S6 swap. A failed calculation consumes no grant.
        let world = &mut self.world;
        catch_unwind(AssertUnwindSafe(|| match &self.pool {
            Some(pool) => pool.install(|| world.commit_quarter(true)),
            None => world.commit_quarter(false),
        }))
        .map_err(|_| "quarter computation panicked before publication".to_string())?
    }
    fn grant(&mut self, quarters: u64) -> Checked<()> {
        let free = self.limits.max_quarters - self.world.tick() - self.remaining;
        if quarters == 0 || quarters > free {
            return Err("outside the retained quarter budget".into());
        }
        self.remaining += quarters;
        self.error = None;
        Ok(())
    }
    fn handle(&mut self, action: Action) -> Checked<Reply> {
        match action {
            Action::Advance(quarters) => self.grant(quarters)?,
            Action::SetRate(rate) => {
                if !matches!(rate, 1 | 2 | 4 | 8 | 16 | 32 | 64) {
                    return Err("unsupported rate".into());
                }
                self.rate = rate;
            }
            Action::Pulse => {
                if self.world.status() == WorldStatus::Running {
                    self.grant(self.rate.into())?
                }
            }
            Action::Pause => self.world.pause(),
            Action::Resume => self.world.resume(),
            Action::CancelRun => self.remaining = 0,
            Action::Submit(cmd) => {
                if self.world.schedule_count() >= self.limits.max_command_ids
                    && self.world.receipt(cmd.command_id).is_none()
                {
                    return Err("command journal full; no command admitted".into());
                }
                return Ok(Reply::Receipt(self.world.submit(cmd)));
            }
            Action::CancelCommand(id) => return Ok(Reply::Receipt(self.world.cancel_command(id))),
            Action::Status => {
                return Ok(Reply::Status(Status {
                    tick: self.world.tick(),
                    world: self.world.status(),
                    remaining: self.remaining,
                    telemetry_blocked: self.blocked(),
                    rate: self.rate,
                    last_error: self.error.clone(),
                }));
            }
            Action::Freeze => {
                if !self.expanded || self.remaining != 0 || self.error.is_some() {
                    return Err("save requires an idle observed world".into());
                }
                return Ok(Reply::Frozen(Box::new(self.world.clone())));
            }
            Action::Audit => {
                if !self.expanded {
                    return Err("scientific view audit requires an observed world".into());
                }
                let rng: Vec<_> = self.world.history().iter().map(|q| &q.rng).collect();
                let bytes = serde_json::to_vec(&rng).map_err(|error| error.to_string())?;
                return Ok(Reply::Audit(ScientificAudit {
                    tick: self.world.tick(),
                    hashes: self.world.snapshot()?.hashes,
                    rng_history_sha256: sha256(&bytes),
                    rng_streams: rng.iter().map(|events| events.len()).sum(),
                }));
            }
            Action::Journal {
                from_quarter,
                from_event,
                limit,
            } => {
                let from = usize::try_from(from_quarter)
                    .map_err(|_| "quarter cursor outside addressable history")?;
                if from > self.world.history().len()
                    || from_event > self.world.command_events().len()
                    || !(1..=MAX_PAGE).contains(&limit)
                {
                    return Err("invalid journal cursor or page length".into());
                }
                let last = (from + limit).min(self.world.history().len());
                let last_event = (from_event + limit).min(self.world.command_events().len());
                let next_quarter = last as u64;
                if from_quarter <= self.delivered {
                    self.delivered = self.delivered.max(next_quarter);
                }
                return Ok(Reply::Journal(JournalPage {
                    next_quarter,
                    next_event: last_event,
                    quarters: self.world.history()[from..last].to_vec(),
                    events: self.world.command_events()[from_event..last_event].to_vec(),
                }));
            }
            Action::Acknowledge(through) => {
                if through > self.delivered || through < self.acked {
                    return Err("cannot acknowledge an unread or earlier telemetry prefix".into());
                }
                self.acked = through;
            }
        }
        Ok(Reply::Accepted)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn saturated_mailbox_rejects_retryably_and_drains_every_accepted_ticket() {
        let w = World::create(4, 7).unwrap();
        let render = Arc::new(Mutex::new(PublishedFrame::collect(&w, false)));
        let (sender, receiver) = mpsc::sync_channel(1);
        let (gate, wait) = mpsc::channel();
        let frames = render.clone();
        let task = thread::spawn(move || {
            wait.recv().unwrap();
            Actor {
                world: w,
                window: 1,
                acked: 0,
                delivered: 0,
                remaining: 0,
                error: None,
                expanded: false,
                pool: None,
                rate: 1,
                limits: Default::default(),
            }
            .run(&receiver, &frames)
        });
        let worker = Worker {
            sender: Some(sender),
            task: Some(task),
            render,
        };
        let accepted = worker.request(Action::Pause).unwrap();
        assert_eq!(
            worker.request(Action::Status).unwrap_err(),
            MailboxError::QueueFull
        );
        gate.send(()).unwrap();
        assert!(matches!(accepted.recv().unwrap(), Ok(Reply::Accepted)));
        assert!(
            matches!(worker.request(Action::Status).unwrap().recv().unwrap(), Ok(Reply::Status(s)) if s.world==WorldStatus::Paused)
        );
        assert_eq!(worker.shutdown().unwrap().tick(), 0);
    }
}
