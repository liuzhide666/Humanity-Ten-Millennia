//! Produce an independent, unpaged command + quarter reference for actual desktop exports.
use super::{Result, new_output};
use civ_core::{recording::RecordedWorld, worker::JournalPage};
use civ_protocol::command::{CommandType, PlayerCommand, Preconditions, ReservePayload, Target};
use serde_json::json;
use std::io::Write;
pub fn run(path: &str) -> Result<()> {
    let mut w = RecordedWorld::new(1, 2026120601)?;
    w.submit(PlayerCommand {
        world_id: 1,
        command_id: 1,
        command_type: CommandType::TogglePublicReserve,
        target: Target::World,
        submitted_quarter: 0,
        effective_quarter: 0,
        duration_quarters: 4,
        payload: ReservePayload { enabled: false },
        preconditions: Preconditions {
            reserve_enabled: Some(true),
        },
    })?;
    w.advance(2000)?;
    let world = w.world();
    use civ_core::worker::{Action, Reply, Worker};
    let runtime = Worker::spawn_observed(world.clone(), 64)?;
    let Reply::Audit(audit) = runtime
        .request(Action::Audit)
        .map_err(|_| "mailbox")?
        .recv()??
    else {
        return Err("audit unavailable".into());
    };
    runtime.shutdown()?;
    let page = JournalPage {
        next_quarter: world.tick(),
        next_event: world.command_events().len(),
        quarters: world.history().to_vec(),
        events: world.command_events().to_vec(),
    };
    let mut out = new_output(path)?;
    serde_json::to_writer(&mut out, &json!({"audit":audit,"journal":page}))?;
    out.flush()?;
    Ok(())
}
