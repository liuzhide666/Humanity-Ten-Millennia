use civ_core::{
    runtime::{World, WorldStatus},
    worker::{Action, Reply, Worker},
};
use civ_protocol::command::{
    CommandStatus, CommandType, PlayerCommand, Preconditions, ReservePayload, Target,
};
use std::time::{Duration, Instant};

fn request(worker: &Worker, action: Action) -> Reply {
    worker
        .request(action)
        .unwrap()
        .recv_timeout(Duration::from_secs(5))
        .unwrap()
        .unwrap()
}

fn wait_for(worker: &Worker, tick: u64) {
    let deadline = Instant::now() + Duration::from_secs(5);
    while worker.render_snapshot().version < tick {
        assert!(Instant::now() < deadline);
        std::thread::sleep(Duration::from_millis(1));
    }
    assert_eq!(worker.render_snapshot().version, tick);
}

#[test]
fn actor_keeps_history_and_pauses_for_reliable_telemetry_acknowledgment() {
    let worker = Worker::spawn(World::create(1, 2026120601).unwrap(), 3).unwrap();
    let initial = worker.render_snapshot();
    let cmd = PlayerCommand {
        world_id: 1,
        command_id: 1,
        command_type: CommandType::TogglePublicReserve,
        target: Target::World,
        submitted_quarter: 0,
        effective_quarter: 0,
        duration_quarters: -1,
        payload: ReservePayload { enabled: false },
        preconditions: Preconditions {
            reserve_enabled: None,
        },
    };
    assert!(
        matches!(request(&worker, Action::Submit(cmd)), Reply::Receipt(value) if value.status == CommandStatus::Queued)
    );
    request(&worker, Action::Advance(10));
    wait_for(&worker, 3);
    assert_eq!(initial.version, 0);
    assert!(matches!(request(&worker, Action::Status), Reply::Status(s) if s.telemetry_blocked));
    let rejected = worker
        .request(Action::Acknowledge(3))
        .unwrap()
        .recv_timeout(Duration::from_secs(5))
        .unwrap();
    assert!(rejected.is_err());
    let Reply::Journal(page) = request(
        &worker,
        Action::Journal {
            from_quarter: 0,
            from_event: 0,
            limit: 3,
        },
    ) else {
        panic!("journal reply expected")
    };
    assert_eq!(
        page.quarters.iter().map(|r| r.quarter).collect::<Vec<_>>(),
        [0, 1, 2]
    );
    assert_eq!(page.events.len(), 2);
    assert_eq!(page.events[1].receipt.status, CommandStatus::Applied);
    request(&worker, Action::Acknowledge(3));
    wait_for(&worker, 6);
    request(&worker, Action::Pause);
    assert!(
        matches!(request(&worker, Action::Status), Reply::Status(s) if s.world == WorldStatus::Paused)
    );
    assert!(
        matches!(request(&worker, Action::Journal { from_quarter: 0, from_event: 0, limit: 6 }),
        Reply::Journal(all) if all.quarters.len() == 6 && all.events.len() == 2)
    );
    request(&worker, Action::CancelRun);
    request(&worker, Action::Resume);
    assert!(matches!(request(&worker, Action::Status), Reply::Status(s) if s.remaining == 0));
    let stopped = worker.shutdown().unwrap();
    assert_eq!(stopped.status(), WorldStatus::Stopped);
    assert_eq!(stopped.history().len(), 6);
    assert_eq!(stopped.command_events().len(), 3);
}
