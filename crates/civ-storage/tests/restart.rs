use civ_core::{
    recording::RecordedWorld,
    worker::{Action, Reply, RuntimeLimits, Worker},
};
use civ_storage::vault::{Kind, Vault};
use std::{
    fs,
    path::PathBuf,
    time::{Duration, Instant},
};
#[test]
fn pause_backpressure_cancel_and_restore() {
    let p = std::env::temp_dir().join(format!(
        "htm-cross-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let mut vault = Vault::open(&p, RecordedWorld::verify).unwrap();
    let mut expected = RecordedWorld::new(1, 2026120601).unwrap();
    let mut active = None;
    for threads in [1, 4] {
        let w = Worker::with_limits(
            RecordedWorld::new(1, 2026120601).unwrap().world().clone(),
            RuntimeLimits {
                threads,
                ..Default::default()
            },
            true,
        )
        .unwrap();
        let ask = |a| {
            w.request(a)
                .unwrap()
                .recv_timeout(Duration::from_secs(20))
                .unwrap()
        };
        ask(Action::Advance(500)).unwrap();
        let start = Instant::now();
        while w.render_snapshot().version < 64 {
            assert!(start.elapsed() < Duration::from_secs(20));
            std::thread::sleep(Duration::from_millis(2));
        }
        std::thread::sleep(Duration::from_millis(150));
        assert!(
            matches!(ask(Action::Status),Ok(Reply::Status(s)) if s.tick==64&&s.telemetry_blocked)
        );
        ask(Action::Pause).unwrap();
        assert!(ask(Action::Freeze).is_err());
        ask(Action::CancelRun).unwrap();
        let Reply::Frozen(world) = ask(Action::Freeze).unwrap() else {
            panic!()
        };
        let captured = RecordedWorld::from_view(&world).unwrap().capture().unwrap();
        if threads == 1 {
            expected.advance(64).unwrap();
        }
        assert_eq!(captured, expected.capture().unwrap());
        active = Some(vault.save(&captured, Kind::Manual, active).unwrap());
        let restored = RecordedWorld::restore(&vault.read(1, active.unwrap()).unwrap()).unwrap();
        assert_eq!(restored.capture().unwrap(), captured);
        let mut branch = restored.fork(threads as u64 + 2).unwrap();
        branch.advance(4).unwrap();
        vault
            .save(&branch.capture().unwrap(), Kind::Fork, None)
            .unwrap();
        assert!(
            matches!(ask(Action::Journal{from_quarter:0,from_event:0,limit:256}),Ok(Reply::Journal(page)) if page.quarters.len()==64)
        );
        ask(Action::Acknowledge(64)).unwrap();
        ask(Action::Resume).unwrap();
        assert_eq!(w.shutdown().unwrap().history().len(), 64);
    }
}
#[test]
fn resource_probe() {
    let Some(out) = std::env::var_os("HTM_LIFETIME") else {
        return;
    };
    let mut file = fs::File::create(PathBuf::from(out)).unwrap();
    use std::io::Write;
    let start = Instant::now();
    for cycle in 0..128 {
        let w = Worker::spawn_observed(RecordedWorld::new(1, cycle).unwrap().world().clone(), 64)
            .unwrap();
        w.request(Action::Advance(96))
            .unwrap()
            .recv()
            .unwrap()
            .unwrap();
        while w.render_snapshot().version < 64 {
            std::thread::sleep(Duration::from_millis(1));
            assert!(start.elapsed() < Duration::from_secs(240));
        }
        let Reply::Status(s) = w.request(Action::Status).unwrap().recv().unwrap().unwrap() else {
            panic!()
        };
        assert_eq!(s.remaining, 32);
        assert!(s.telemetry_blocked);
        assert_eq!(w.shutdown().unwrap().history().len(), 64);
        let mut data = serde_json::json!({"cycle":cycle,"elapsed_ms":start.elapsed().as_millis(),"remaining":s.remaining,"pending_telemetry":s.tick});
        if let Ok(status) = fs::read_to_string("/proc/self/status") {
            for l in status.lines().filter(|l| {
                l.starts_with("Threads:") || l.starts_with("VmRSS:") || l.starts_with("VmHWM:")
            }) {
                let mut fields = l.split_whitespace();
                let key = fields.next().unwrap().trim_end_matches(':');
                data[key] = fields.next().unwrap().parse::<u64>().unwrap().into();
            }
            data["fds"] = fs::read_dir("/proc/self/fd").unwrap().count().into();
        }
        writeln!(file, "{data}").unwrap();
    }
}
#[test]
fn measure_store() {
    let Ok(p) = std::env::var("HTM_STORE_CASE") else {
        return;
    };
    let q = std::env::var("HTM_TICK").unwrap().parse().unwrap();
    let mut world = RecordedWorld::new(1, 2026120601).unwrap();
    world.advance(q).unwrap();
    let body = world.capture().unwrap();
    let dir = PathBuf::from(p);
    let mut vault = Vault::open(&dir, RecordedWorld::verify).unwrap();
    let start = Instant::now();
    let g = vault.save(&body, Kind::Manual, None).unwrap();
    let save = start.elapsed().as_secs_f64() * 1000.;
    drop(vault);
    let start = Instant::now();
    let vault = Vault::open(&dir, RecordedWorld::verify).unwrap();
    let data = vault.read(1, g).unwrap();
    let load = start.elapsed().as_secs_f64() * 1000.;
    let start = Instant::now();
    RecordedWorld::verify(&data).unwrap();
    let verify = start.elapsed().as_secs_f64() * 1000.;
    let mut check = RecordedWorld::new(1, 2026120601).unwrap();
    let start = Instant::now();
    check.advance(q).unwrap();
    let replay = start.elapsed().as_secs_f64() * 1000.;
    assert_eq!(data, check.capture().unwrap());
    let snap = fs::metadata(vault.path(1, g)).unwrap().len();
    drop(vault);
    fs::write(dir.join("result.json"),serde_json::json!({"tick":q,"save_ms":save,"load_ms":load,"verify_ms":verify,"replay_ms":replay,"snap_bytes":snap,"db_bytes":fs::metadata(dir.join("vault.sqlite")).unwrap().len(),"hash":body["snapshot"]["hashes"]["H_snapshot"]}).to_string()).unwrap();
}
