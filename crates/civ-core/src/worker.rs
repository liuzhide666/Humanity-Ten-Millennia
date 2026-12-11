//! A single native owner serializes external actions at quarterly boundaries.
use crate::{
    Checked,
    runtime::{CancelToken, QuarterRecord, World, WorldStatus},
};
use civ_protocol::{
    command::{CommandEvent, PlayerCommand, Receipt, canonical_id},
    model::Hashes,
    numeric::sha256,
    render::RenderSnapshotV2,
};
use serde::Serialize;
use std::sync::{
    Arc, Mutex,
    mpsc::{self, Receiver, SyncSender, TryRecvError, TrySendError},
};
use std::thread::{self, JoinHandle};

const MAILBOX_CAPACITY: usize = 256;
const MAX_PAGE: usize = 256;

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
    Pause,
    Resume,
    CancelRun,
    Submit(PlayerCommand),
    CancelCommand(u64),
    Status,
    Audit,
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

#[derive(Serialize)]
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
    pub last_error: Option<String>,
}

#[derive(Serialize)]
#[serde(tag = "reply", content = "data", rename_all = "SCREAMING_SNAKE_CASE")]
pub enum Reply {
    Accepted,
    Receipt(Receipt),
    Status(Status),
    Audit(ScientificAudit),
    Journal(JournalPage),
}

pub type Ticket = Receiver<Checked<Reply>>;
type Request = (Action, SyncSender<Checked<Reply>>);

pub struct Worker {
    sender: Option<SyncSender<Request>>,
    render: Arc<Mutex<PublishedFrame>>,
    task: JoinHandle<World>,
}

impl Worker {
    pub fn spawn(world: World, telemetry_window: u64) -> Checked<Self> {
        Self::start(world, telemetry_window, false)
    }

    pub fn spawn_observed(world: World, telemetry_window: u64) -> Checked<Self> {
        Self::start(world, telemetry_window, true)
    }

    fn start(mut world: World, telemetry_window: u64, expanded: bool) -> Checked<Self> {
        if !(1..=4096).contains(&telemetry_window) {
            return Err("telemetry window outside supported range".into());
        }
        if expanded {
            world.enable_observation();
        }
        let render = Arc::new(Mutex::new(PublishedFrame::collect(&world, expanded)));
        let (sender, receiver) = mpsc::sync_channel(MAILBOX_CAPACITY);
        let frames = Arc::clone(&render);
        let acked = world.tick();
        let owner = Actor {
            world,
            window: telemetry_window,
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
            task,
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
            .join()
            .map_err(|_| "native world worker panicked".into())
    }
}

struct Actor {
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
        let cancel = CancelToken::default();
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
                Err(TryRecvError::Empty) => match self.world.advance(1, &cancel) {
                    Ok(report) => {
                        self.remaining -= report.committed;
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

    fn handle(&mut self, action: Action) -> Checked<Reply> {
        match action {
            Action::Advance(quarters) => {
                self.remaining = self
                    .remaining
                    .checked_add(quarters)
                    .ok_or("advance queue overflow")?;
                self.error = None;
            }
            Action::Pause => self.world.pause(),
            Action::Resume => self.world.resume(),
            Action::CancelRun => self.remaining = 0,
            Action::Submit(cmd) => return Ok(Reply::Receipt(self.world.submit(cmd))),
            Action::CancelCommand(id) => return Ok(Reply::Receipt(self.world.cancel_command(id))),
            Action::Status => {
                return Ok(Reply::Status(Status {
                    tick: self.world.tick(),
                    world: self.world.status(),
                    remaining: self.remaining,
                    telemetry_blocked: self.blocked(),
                    last_error: self.error.clone(),
                }));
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
