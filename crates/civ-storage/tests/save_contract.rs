use civ_core::recording::RecordedWorld;
use civ_storage::vault::{Kind, Vault};
use std::path::PathBuf;
fn test_dir(name: &str) -> PathBuf {
    let root = std::env::var_os("HTM_STORE_EVIDENCE")
        .map(PathBuf::from)
        .unwrap_or_else(std::env::temp_dir);
    root.join(format!(
        "htm-{name}-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ))
}
#[test]
fn actual_disk_reload_agrees_with_uninterrupted_science() {
    let dir = test_dir("reload");
    let mut world = RecordedWorld::new(1, 2026120601).unwrap();
    world.advance(8).unwrap();
    let mut v = Vault::open(&dir, RecordedWorld::verify).unwrap();
    let id = v
        .save(&world.capture().unwrap(), Kind::Manual, None)
        .unwrap();
    drop(v);
    let v = Vault::open(&dir, RecordedWorld::verify).unwrap();
    let mut restored = RecordedWorld::restore(&v.read(1, id).unwrap()).unwrap();
    restored.advance(8).unwrap();
    world.advance(8).unwrap();
    assert_eq!(restored.capture().unwrap(), world.capture().unwrap());
}
use civ_protocol::{
    command::{CommandType, PlayerCommand, Preconditions, ReservePayload, Target},
    numeric::{canonical, sha256},
};
use civ_storage::{frame, location, vault::Phase};
use serde_json::{Value as V, json};
use std::{fs, io, path::Path, process::Command};
fn open(p: &Path) -> Vault {
    Vault::open(p, RecordedWorld::verify).unwrap()
}
fn at(n: u64) -> RecordedWorld {
    let mut a = RecordedWorld::new(1, 2026120601).unwrap();
    a.advance(n).unwrap();
    a
}
fn state(n: u64) -> V {
    at(n).capture().unwrap()
}
fn policy(id: u64, start: u64) -> PlayerCommand {
    PlayerCommand {
        world_id: 1,
        command_id: id,
        command_type: CommandType::TogglePublicReserve,
        target: Target::World,
        submitted_quarter: 0,
        effective_quarter: start,
        duration_quarters: 3,
        payload: ReservePayload { enabled: false },
        preconditions: Preconditions {
            reserve_enabled: None,
        },
    }
}
fn continued(v: &Vault, id: u64, g: u64, final_q: u64) {
    let mut w = RecordedWorld::restore(&v.read(id, g).unwrap()).unwrap();
    w.advance(final_q - w.world().tick()).unwrap();
    assert_eq!(
        w.world().snapshot().unwrap().canonical_json(),
        at(final_q).world().snapshot().unwrap().canonical_json()
    );
}
#[test]
fn scheduled_commands_survive_fork_expiry_cancellation_and_retry() {
    let mut a = at(0);
    a.submit(policy(1, 7)).unwrap();
    a.submit(policy(2, 2)).unwrap();
    a.submit(policy(u64::MAX, 9)).unwrap();
    a.advance(3).unwrap();
    a.cancel(u64::MAX).unwrap();
    let mut vault = open(&test_dir("policies"));
    let body = a.capture().unwrap();
    assert_eq!(body["commands"][0]["command"]["command_id"], "2");
    let g = vault.save(&body, Kind::Manual, None).unwrap();
    assert!(vault.save(&body, Kind::Manual, None).is_err());
    assert_eq!(vault.save(&body, Kind::Manual, Some(g)).unwrap(), g);
    let mut b = RecordedWorld::restore(&vault.read(1, g).unwrap()).unwrap();
    let mut c = b.fork(8).unwrap();
    c.cancel(1).unwrap();
    c.advance(5).unwrap();
    let child = c.capture().unwrap();
    vault.save(&child, Kind::Fork, None).unwrap();
    assert_eq!(vault.read(8, 1).unwrap(), child);
    a.advance(5).unwrap();
    b.advance(5).unwrap();
    assert_eq!(a.capture().unwrap(), b.capture().unwrap());
    assert_ne!(
        a.world().config().factor_granary_reserve,
        c.world().config().factor_granary_reserve
    );
    assert!(vault.save(&a.capture().unwrap(), Kind::Auto, None).is_err());
    assert_eq!(vault.read(1, g).unwrap(), body);
}
#[test]
fn cannot_forge_even_after_rehash() {
    for k in ["history", "mods", "commands"] {
        let mut v = state(2);
        if k == "history" {
            v["history"]["rows"][0]["ledgers"]["births"] = json!("9999");
        } else if k == "mods" {
            v["mods"]["entries"] = json!(["unexpected"]);
        } else {
            v["commands"] = json!([{}]);
        }
        v[format!("H_{k}")] = json!(sha256(canonical(&v[k])));
        assert!(RecordedWorld::verify(&v).is_err());
    }
}
#[test]
fn process_termination_child() {
    let Some(dir) = std::env::var_os("HTM_TEST_CHILD_DIR") else {
        return;
    };
    let phase = std::env::var("HTM_TEST_CHILD_PHASE").unwrap();
    let mut v = open(Path::new(&dir));
    v.save_checked(&state(4), Kind::Auto, Some(1), |p| {
        if format!("{p:?}") == phase {
            std::process::exit(73)
        }
        Ok(())
    })
    .unwrap();
    panic!("phase not reached")
}
#[test]
fn interrupted_writer_including_uncommitted_sql_and_after_commit() {
    for phase in [
        Phase::HalfWritten,
        Phase::Flushed,
        Phase::Published,
        Phase::IndexWritten,
        Phase::BeforeCommit,
        Phase::Committed,
    ] {
        let dir = test_dir(&format!("crash-{phase:?}"));
        open(&dir).save(&state(2), Kind::Manual, None).unwrap();
        let status = Command::new(std::env::current_exe().unwrap())
            .args(["--exact", "process_termination_child", "--nocapture"])
            .env("HTM_TEST_CHILD_DIR", &dir)
            .env("HTM_TEST_CHILD_PHASE", format!("{phase:?}"))
            .status()
            .unwrap();
        assert_eq!(status.code(), Some(73));
        let mut v = open(&dir);
        let g = if phase == Phase::Committed { 2 } else { 1 };
        assert_eq!(v.active(1).unwrap(), Some(g));
        continued(&v, 1, g, 8);
        assert_eq!(v.save(&state(6), Kind::Manual, Some(g)).unwrap(), 3);
        continued(&v, 1, 3, 10);
    }
}
#[test]
fn full_disk_lock_and_permission_fail_without_advancing_pointer() {
    let dir = test_dir("full");
    let mut v = open(&dir);
    v.save(&state(2), Kind::Manual, None).unwrap();
    assert!(Vault::open(&dir, RecordedWorld::verify).is_err());
    for (phase, kind) in [
        (Phase::SpaceCheck, io::ErrorKind::StorageFull),
        (Phase::HalfWritten, io::ErrorKind::StorageFull),
        (Phase::Published, io::ErrorKind::PermissionDenied),
        (Phase::BeforeCommit, io::ErrorKind::Interrupted),
    ] {
        assert!(
            v.save_checked(&state(3), Kind::Auto, Some(1), |x| if x == phase {
                Err(io::Error::from(kind))
            } else {
                Ok(())
            })
            .is_err()
        );
        assert_eq!(v.active(1).unwrap(), Some(1));
        continued(&v, 1, 1, 6);
    }
}
#[test]
fn recover_older_valid_generation_to_new_branch_only() {
    let dir = test_dir("truncated");
    let mut v = open(&dir);
    v.save(&state(2), Kind::Manual, None).unwrap();
    v.save(&state(4), Kind::Auto, Some(1)).unwrap();
    let dest = v.path(1, 2);
    let mut bytes = fs::read(&dest).unwrap();
    bytes[19] ^= 1;
    fs::write(&dest, &bytes).unwrap();
    assert!(v.read(1, 2).is_err());
    fs::write(&dest, &bytes[..13]).unwrap();
    let candidates = v.candidates(1).unwrap();
    assert!(candidates[0].1.is_some() && candidates[1].1.is_none());
    let child = RecordedWorld::restore(&v.read(1, 1).unwrap())
        .unwrap()
        .fork(2)
        .unwrap();
    v.save(&child.capture().unwrap(), Kind::Recovery, None)
        .unwrap();
    assert_eq!(v.active(1).unwrap(), Some(2));
    assert_eq!(fs::metadata(&dest).unwrap().len(), 13);
    continued(&v, 2, 1, 9);
}
#[test]
fn actual_database_corruption_requires_a_separate_verified_backup() {
    let root = test_dir("corruption");
    let saved = test_dir("backup");
    let mut v = open(&root);
    v.save(&state(4), Kind::Manual, None).unwrap();
    v.backup(&saved).unwrap();
    drop(v);
    fs::write(root.join("vault.sqlite"), b"not a database").unwrap();
    assert!(Vault::open(&root, RecordedWorld::verify).is_err());
    continued(&open(&saved), 1, 1, 12);
}
#[test]
fn sqlite_timeline_and_command_mismatches_rejected() {
    for sql in [
        "UPDATE history SET grain_g=grain_g+1 WHERE q=2",
        "DELETE FROM history WHERE q=2",
        "DROP TRIGGER immutable_generation; UPDATE generations SET commands='[1]'",
        "DROP TRIGGER immutable_generation; UPDATE generations SET events='[1]'",
        "DROP TRIGGER forward_only; UPDATE worlds SET tick=1",
    ] {
        let root = test_dir("index");
        let mut v = open(&root);
        v.save(&state(4), Kind::Manual, None).unwrap();
        drop(v);
        let db = rusqlite::Connection::open(root.join("vault.sqlite")).unwrap();
        db.execute_batch("PRAGMA foreign_keys=OFF").unwrap();
        db.execute_batch(sql).unwrap();
        drop(db);
        if let Ok(v) = Vault::open(&root, RecordedWorld::verify) {
            assert!(v.read(1, 1).is_err(), "{sql}")
        }
    }
}
#[test]
fn strict_checksummed_single_frame_no_suffix_no_oversize_no_untrusted_path() {
    let encoded = frame::encode(&state(1), 1).unwrap();
    let start = 16 + u32::from_le_bytes(encoded[12..16].try_into().unwrap()) as usize;
    let mut cases = vec![
        encoded[..15].to_vec(),
        encoded[..encoded.len() - 1].to_vec(),
        [&encoded[..], &encoded[start..]].concat(),
        [&encoded[..], b"x"].concat(),
    ];
    for i in [0, 8, 10, 15, 20, start + 4, encoded.len() - 1] {
        let mut b = encoded.clone();
        b[i] ^= if i == start + 4 { 4 } else { 1 };
        cases.push(b)
    }
    for bytes in cases {
        assert!(frame::decode(&bytes, &sha256(&bytes)).is_err())
    }
    let dir = test_dir("path");
    fs::create_dir_all(&dir).unwrap();
    fs::write(dir.join(".portable"), b"").unwrap();
    assert_eq!(location::user_dir(&dir).unwrap(), dir.join("userdata"));
    assert!(Vault::open(&dir.join("../escape"), RecordedWorld::verify).is_err());
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink(dir.join("userdata"), dir.join("redirect")).unwrap();
        assert!(Vault::open(&dir.join("redirect"), RecordedWorld::verify).is_err());
    }
    #[cfg(windows)]
    {
        fs::remove_file(dir.join(".portable")).unwrap();
        let path = location::user_dir(&dir).unwrap();
        assert!(path.ends_with("Humanity-Ten-Millennia"));
    }
}
#[test]
fn autosave_rotation_preserves_recent_and_manual_generations() {
    let root = test_dir("rotate");
    let mut v = open(&root);
    let mut last = None;
    for i in 1..=6 {
        last = Some(
            v.save(
                &state(i),
                if i == 1 { Kind::Manual } else { Kind::Auto },
                last,
            )
            .unwrap(),
        );
    }
    assert_eq!(v.collect_autosaves(1).unwrap(), 1);
    assert_eq!(v.collect_autosaves(1).unwrap(), 0);
    for g in [1, 3, 4, 5, 6] {
        continued(&v, 1, g, 7);
    }
    assert!(!v.path(1, 2).exists());
    assert_eq!(v.list().unwrap(), [("1".to_string(), 6, 6)]);
}
#[test]
fn qa_h1_exact_source_and_v1_gaps_survive_migration_and_continuation() {
    let seed = 18446744073709551001u64;
    let mut w = RecordedWorld::new(1, seed).unwrap();
    w.advance(40).unwrap();
    let mut v = json!(w.world().snapshot().unwrap());
    for (k,x) in json!({"worldId":"qa-h1-migration-q40","gameVersion":"0.1.0-alpha.1","engineVersion":"0.1.0","modelVersion":"2.5.1","saveSchemaVersion":1,"rngProtocolVersion":1,"worldSeed":seed.to_string(),"currentTick":40,"revision":1}).as_object().unwrap(){v[k]=x.clone()}
    let raw = if let Some(h) = std::env::var_os("HTM_QA_H1") {
        fs::read(PathBuf::from(h).join("02_protocol/vectors/source_v1_q40.json")).unwrap()
    } else {
        canonical(&v).into_bytes()
    };
    assert_eq!(
        sha256(&raw),
        "37243cbd45158972e98f755c88fcf7beb49e1e08cd879663681922bd2fac96aa"
    );
    let dir = test_dir("migration");
    let mut vault = open(&dir);
    let source = dir.join("source.json");
    fs::write(&source, &raw).unwrap();
    let kept = vault.preserve_v1(&source).unwrap();
    let a = RecordedWorld::migrate(1, &kept).unwrap().capture().unwrap();
    assert_eq!(
        a["history"]["missing_ranges"],
        json!([{"start":0,"end_exclusive":40}])
    );
    assert_eq!(a["history"]["rows"], json!([]));
    vault.save(&a, Kind::Migration, None).unwrap();
    let mut r = RecordedWorld::restore(&vault.read(1, 1).unwrap()).unwrap();
    r.advance(7).unwrap();
    w.advance(7).unwrap();
    assert_eq!(
        r.world().snapshot().unwrap().canonical_json(),
        w.world().snapshot().unwrap().canonical_json()
    );
    assert_eq!(
        r.capture().unwrap()["history"]["rows"]
            .as_array()
            .unwrap()
            .len(),
        7
    );
    for (key, val) in [
        ("worldSeed", json!("18446744073709551616")),
        ("policyLog", json!([{}])),
        ("scheduledInterventions", json!([1])),
        ("mod", json!({})),
        ("revision", json!(0)),
    ] {
        let mut bad = v.clone();
        bad[key] = val;
        assert!(RecordedWorld::migrate(2, canonical(&bad).as_bytes()).is_err());
    }
    let duplicate = format!("{{\"revision\":1,{}", &canonical(&v)[1..]);
    assert!(RecordedWorld::migrate(1, duplicate.as_bytes()).is_err());
    assert_eq!(fs::read(&source).unwrap(), raw);
}

#[test]
fn five_century_verified_resume_at_1999_and_last_quarter() {
    let dir = test_dir("long");
    let mut v = open(&dir);
    let a = state(1999);
    v.save(&a, Kind::Manual, None).unwrap();
    drop(a);
    drop(v);
    let v = open(&dir);
    let mut w = RecordedWorld::restore(&v.read(1, 1).unwrap()).unwrap();
    w.advance(1).unwrap();
    assert_eq!(
        w.world().snapshot().unwrap().hashes.snapshot,
        "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb"
    );
    assert_eq!(w.world().history().len(), 2000);
}
