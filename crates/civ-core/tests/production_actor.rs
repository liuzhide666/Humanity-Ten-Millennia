use civ_core::{
    runtime::{CancelToken, World},
    worker::{Action, Reply, Worker},
};
use std::time::{Duration, Instant};
fn ask(w: &Worker, a: Action) -> Result<Reply, String> {
    w.request(a)
        .unwrap()
        .recv_timeout(Duration::from_secs(8))
        .unwrap()
}
fn wait(w: &Worker, n: u64) {
    let deadline = Instant::now() + Duration::from_secs(8);
    while w.render_snapshot().version < n {
        std::thread::sleep(Duration::from_millis(1));
        assert!(Instant::now() < deadline)
    }
}
#[test]
fn restoring_does_not_acknowledge_history_on_behalf_of_a_new_reader() {
    let mut world = World::create(71, 123).unwrap();
    world.advance(4, &CancelToken::default()).unwrap();
    let w = Worker::spawn(world, 4).unwrap();
    assert!(matches!(ask(&w,Action::Status),Ok(Reply::Status(s)) if s.telemetry_blocked));
    assert!(ask(&w, Action::Acknowledge(4)).is_err());
    assert!(
        matches!(ask(&w,Action::Journal{from_quarter:0,from_event:0,limit:4}),Ok(Reply::Journal(p)) if p.quarters.len()==4)
    );
    ask(&w, Action::Acknowledge(4)).unwrap();
    ask(&w, Action::Advance(1)).unwrap();
    wait(&w, 5);
    assert_eq!(w.shutdown().unwrap().history().len(), 5);
}
#[test]
fn impossible_or_empty_grants_do_not_poison_the_next_request() {
    let w = Worker::spawn(World::create(2, 1).unwrap(), 1).unwrap();
    for n in [0, u64::MAX] {
        assert!(ask(&w, Action::Advance(n)).is_err())
    }
    ask(&w, Action::Advance(1)).unwrap();
    wait(&w, 1);
    assert_eq!(w.shutdown().unwrap().tick(), 1);
}
use civ_core::worker::RuntimeLimits;
use civ_protocol::workload::Workload;
#[test]
fn isolated_pools_fast_slow_and_cancel_produce_the_same_prefix() {
    let input = Workload::parse(include_bytes!(
        "../../../qa/native-fixtures/bench-03-n64.json"
    ))
    .unwrap();
    let start = |threads| {
        Worker::with_limits(
            World::from_workload(threads as u64, &input),
            RuntimeLimits {
                threads,
                telemetry_window: 16,
                max_quarters: 64,
                ..Default::default()
            },
            true,
        )
        .unwrap()
    };
    let slow = start(1);
    let fast = start(4);
    ask(&slow, Action::Pause).unwrap();
    ask(&slow, Action::Pulse).unwrap();
    assert!(matches!(ask(&slow,Action::Status),Ok(Reply::Status(s)) if s.remaining==0));
    ask(&slow, Action::Resume).unwrap();
    assert!(ask(&fast, Action::SetRate(3)).is_err());
    ask(&fast, Action::SetRate(32)).unwrap();
    ask(&fast, Action::Pulse).unwrap();
    for _ in 0..16 {
        ask(&slow, Action::Pulse).unwrap();
    }
    wait(&fast, 16);
    wait(&slow, 16);
    ask(&fast, Action::CancelRun).unwrap();
    let audit = |w| serde_json::to_value(ask(w, Action::Audit).unwrap()).unwrap();
    assert_eq!(audit(&fast), audit(&slow));
    let a = fast.shutdown().unwrap();
    let b = slow.shutdown().unwrap();
    assert_eq!(a.tick(), 16);
    assert_eq!(
        serde_json::to_vec(a.history()).unwrap(),
        serde_json::to_vec(b.history()).unwrap()
    );
}
#[test]
fn bounded_actor_survives_repeated_close_with_pending_tickets() {
    for _ in 0..24 {
        let w = Worker::with_limits(
            World::create(3, 77).unwrap(),
            RuntimeLimits {
                mailbox: 1,
                max_quarters: 3,
                ..Default::default()
            },
            false,
        )
        .unwrap();
        ask(&w, Action::Pause).unwrap();
        ask(&w, Action::Advance(3)).unwrap();
        assert!(ask(&w, Action::Advance(1)).is_err());
        let ticket = w.request(Action::Status).unwrap();
        drop(w);
        assert!(
            matches!(ticket.recv().unwrap(),Ok(Reply::Status(s)) if s.tick==0 && s.remaining==3)
        );
    }
}
#[test]
fn arbitrary_threads_and_limits_are_rejected() {
    for limits in [
        RuntimeLimits {
            threads: 16,
            ..Default::default()
        },
        RuntimeLimits {
            mailbox: 0,
            ..Default::default()
        },
        RuntimeLimits {
            max_quarters: 2001,
            ..Default::default()
        },
    ] {
        assert!(Worker::with_limits(World::create(1, 1).unwrap(), limits, false).is_err())
    }
}
