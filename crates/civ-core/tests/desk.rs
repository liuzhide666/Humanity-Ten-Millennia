use civ_core::{
    recording::RecordedWorld,
    runtime::World,
    worker::{Action, Reply, Worker},
};
use civ_protocol::command::{CommandType, PlayerCommand, Preconditions, ReservePayload, Target};
fn queued() -> PlayerCommand {
    PlayerCommand {
        world_id: 1,
        command_id: 1,
        command_type: CommandType::TogglePublicReserve,
        target: Target::World,
        submitted_quarter: 0,
        effective_quarter: 1,
        duration_quarters: 4,
        payload: ReservePayload { enabled: false },
        preconditions: Preconditions {
            reserve_enabled: None,
        },
    }
}
#[test]
fn live_capture_preserves_a_queued_command_without_advancing_the_source() {
    let w = Worker::spawn_observed(World::create(1, u64::MAX).unwrap(), 64).unwrap();
    let send = |a| w.request(a).unwrap().recv().unwrap().unwrap();
    send(Action::Submit(queued()));
    let Reply::Frozen(state) = send(Action::Freeze) else {
        panic!()
    };
    let mut a = RecordedWorld::from_view(&state).unwrap();
    let mut b = RecordedWorld::restore(&a.capture().unwrap()).unwrap();
    a.advance(12).unwrap();
    assert_eq!(state.tick(), 0);
    b.advance(12).unwrap();
    assert_eq!(a.capture().unwrap(), b.capture().unwrap());
    let follow = RecordedWorld::from_view(a.world()).unwrap();
    assert_eq!(follow.capture().unwrap(), a.capture().unwrap());
    assert_eq!(a.world().command_events().len(), 3);
}
#[test]
fn refuse_forks_or_unrecorded_manual_cancellation() {
    let mut a = RecordedWorld::new(1, 10).unwrap();
    a.submit(queued()).unwrap();
    a.cancel(1).unwrap();
    assert!(RecordedWorld::from_view(a.world()).is_err());
    assert!(RecordedWorld::from_view(a.fork(2).unwrap().world()).is_err());
}
