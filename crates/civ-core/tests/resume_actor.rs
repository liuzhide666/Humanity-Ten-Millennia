use civ_core::{
    recording::RecordedWorld,
    worker::{Action, Reply, RuntimeLimits, Worker},
};
#[test]
fn checkpoint_between_runtime_and_storage_has_no_quarter_gap() {
    let mut game = RecordedWorld::new(1, 2026120601).unwrap();
    game.advance(4).unwrap();
    let loaded = RecordedWorld::restore(&game.capture().unwrap()).unwrap();
    let w = Worker::with_limits(
        loaded.world().clone(),
        RuntimeLimits {
            threads: 4,
            telemetry_window: 4,
            ..Default::default()
        },
        true,
    )
    .unwrap();
    let ask = |a| {
        w.request(a)
            .unwrap()
            .recv_timeout(std::time::Duration::from_secs(5))
            .unwrap()
            .unwrap()
    };
    assert!(matches!(ask(Action::Status),Reply::Status(s) if s.telemetry_blocked));
    assert!(
        matches!(ask(Action::Journal{from_quarter:0,from_event:0,limit:4}),Reply::Journal(p) if p.next_quarter==4&&p.quarters.len()==4)
    );
    ask(Action::Acknowledge(4));
    ask(Action::Advance(4));
    game.advance(4).unwrap();
    let until = std::time::Instant::now() + std::time::Duration::from_secs(5);
    while w.render_snapshot().version != 8 {
        assert!(std::time::Instant::now() < until);
        std::thread::sleep(std::time::Duration::from_millis(1));
    }
    assert!(
        matches!(ask(Action::Audit),Reply::Audit(a) if a.hashes==game.world().snapshot().unwrap().hashes&&a.rng_streams==96)
    );
    assert_eq!(w.shutdown().unwrap().history().len(), 8);
}
