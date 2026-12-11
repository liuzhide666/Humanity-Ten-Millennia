use civ_core::{
    runtime::{CancelToken, World},
    worker::{Action, Reply, Worker},
};
use std::time::{Duration, Instant};

fn send(worker: &Worker, action: Action) -> Reply {
    worker
        .request(action)
        .unwrap()
        .recv_timeout(Duration::from_secs(5))
        .unwrap()
        .unwrap()
}

#[test]
fn v2_is_lossless_at_quarter_zero_and_keeps_missing_flows_null() {
    let worker = Worker::spawn_observed(World::create(u64::MAX, 2026120601).unwrap(), 64).unwrap();
    let view = worker.render_snapshot_v2().unwrap();
    assert_eq!(view.version, 0);
    assert_eq!(view.population, "1200");
    assert_eq!(view.settlements.len(), 6);
    assert!(view.last_completed_quarter.is_none());
    for s in &view.settlements {
        assert_eq!(s.age_quarters.len(), 400);
        assert_eq!(s.age_quarters.iter().sum::<i64>().to_string(), s.population);
        assert!(s.last.is_none());
    }
    let wire = serde_json::to_value(view.as_ref()).unwrap();
    assert_eq!(wire["world_id"], u64::MAX.to_string());
    assert!(wire["settlements"][0]["age_quarters"][0].is_string());
    assert!(wire["settlements"][0]["stocks"]["grain_g"].is_string());
    worker.shutdown().unwrap();
}

#[test]
fn coalesced_views_keep_log_order_actual_accounts_and_scientific_hashes() {
    let mut plain = World::create(17, 2026120601).unwrap();
    plain.advance(12, &CancelToken::default()).unwrap();
    let worker = Worker::spawn_observed(World::create(17, 2026120601).unwrap(), 3).unwrap();
    assert!(matches!(
        send(&worker, Action::Advance(12)),
        Reply::Accepted
    ));
    let mut from = 0;
    let timeout = Instant::now() + Duration::from_secs(8);
    for to in [3, 6, 9, 12] {
        loop {
            let view = worker.render_snapshot_v2().unwrap();
            if view.version == to {
                break;
            }
            assert!(Instant::now() < timeout && view.version < to as u64);
            std::thread::sleep(Duration::from_millis(1));
        }
        let Reply::Journal(page) = send(
            &worker,
            Action::Journal {
                from_quarter: from,
                from_event: 0,
                limit: 16,
            },
        ) else {
            panic!("journal reply missing");
        };
        assert_eq!(page.next_quarter, to as u64);
        for (q, event) in (from..page.next_quarter).zip(page.quarters) {
            assert_eq!(event.quarter, q);
            let observed = event.observations.unwrap();
            assert_eq!(observed.settlements.len(), 6);
            assert_eq!(observed.migrations.len(), event.ledgers.migrations);
            let consumed: i64 = observed
                .settlements
                .iter()
                .map(|s| s.grain_consumed_g.parse::<i64>().unwrap())
                .sum();
            assert_eq!(consumed, event.ledgers.consumed_g);
        }
        from = page.next_quarter;
        assert!(matches!(
            send(&worker, Action::Acknowledge(from)),
            Reply::Accepted
        ));
    }
    let Reply::Audit(audit) = send(&worker, Action::Audit) else {
        panic!("audit missing");
    };
    assert_eq!(audit.tick, 12);
    assert_eq!(audit.rng_streams, 144);
    assert_eq!(audit.hashes, plain.snapshot().unwrap().hashes);
    worker.shutdown().unwrap();
}
