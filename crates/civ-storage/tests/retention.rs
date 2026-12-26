use civ_core::recording::RecordedWorld;
use civ_storage::vault::{
    Kind::{Auto, Manual},
    Vault,
};
use std::path::PathBuf;
fn dir(k: &str) -> PathBuf {
    let root = std::env::var_os("HTM_STORE_EVIDENCE")
        .map(PathBuf::from)
        .unwrap_or_else(std::env::temp_dir);
    root.join(format!(
        "retain-{k}-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ))
}
fn open(p: &std::path::Path) -> Vault {
    Vault::open(p, RecordedWorld::verify).unwrap()
}
fn state(q: u64) -> serde_json::Value {
    let mut w = RecordedWorld::new(1, 2026120601).unwrap();
    w.advance(q).unwrap();
    w.capture().unwrap()
}
#[test]
fn same_body_cannot_override_expected() {
    let mut v = open(&dir("cas"));
    let b = state(1);
    let g = v.save(&b, Auto, None).unwrap();
    for stale in [None, Some(g + 1)] {
        assert!(v.save(&b, Manual, stale).is_err(), "STALE_ACCEPTED");
    }
}
#[test]
fn pin_survives_restart_and_rotation() {
    let p = dir("pin");
    let mut v = open(&p);
    let b = state(1);
    let g = v.save(&b, Auto, None).unwrap();
    for k in [Manual, Manual, Auto] {
        assert_eq!(v.save(&b, k, Some(g)).unwrap(), g);
    }
    drop(v);
    let mut v = open(&p);
    for q in 2..=8 {
        v.save(&state(q), Auto, Some(q - 1)).unwrap();
        v.collect_autosaves(1).unwrap();
    }
    assert!(v.path(1, g).is_file(), "PIN_LOST");
    assert_eq!(v.read(1, g).unwrap(), b);
}
#[test]
fn three_ordinary_in_addition_to_active() {
    let mut v = open(&dir("quota"));
    for q in 1..=7 {
        v.save(
            &state(q),
            if q == 5 || q == 6 { Manual } else { Auto },
            v.active(1).unwrap(),
        )
        .unwrap();
        v.collect_autosaves(1).unwrap();
    }
    assert_eq!(
        v.candidates(1)
            .unwrap()
            .iter()
            .map(|x| x.0)
            .collect::<Vec<_>>(),
        [7, 6, 5, 4, 3, 2],
        "QUOTA"
    );
}
use civ_storage::vault::Phase;
use rusqlite::Connection;
use std::{fs, io};
fn db(p: &std::path::Path) -> Connection {
    Connection::open(p.join("vault.sqlite")).unwrap()
}
fn count(p: &std::path::Path, sql: &str) -> u64 {
    db(p).query_row(sql, [], |r| r.get(0)).unwrap()
}
#[test]
fn labels_transaction_abort_lock_and_reference_integrity() {
    let p = dir("labels");
    let mut v = open(&p);
    let b = state(1);
    v.save(&b, Auto, None).unwrap();
    assert!(Vault::open(&p, RecordedWorld::verify).is_err());
    for label in ["", " ", "a\0b", &"x".repeat(129)] {
        assert!(v.save_labeled(&b, Some(1), label).is_err());
    }
    assert!(
        v.save_checked(&b, Manual, Some(1), |phase| {
            if phase == Phase::BeforeCommit {
                Err(io::ErrorKind::Interrupted.into())
            } else {
                Ok(())
            }
        })
        .is_err()
    );
    assert_eq!(count(&p, "SELECT COUNT(*) FROM pinned_refs"), 0);
    for label in ["sun", "moon", "sun"] {
        assert_eq!(v.save_labeled(&b, Some(1), label).unwrap(), 1);
    }
    v.save(&state(2), Auto, Some(1)).unwrap();
    assert!(v.save_labeled(&state(2), Some(1), "stale").is_err());
    let copy = dir("copy");
    v.backup(&copy).unwrap();
    for root in [&p, &copy] {
        assert_eq!(count(root, "SELECT COUNT(*) FROM pinned_refs"), 2);
        assert_eq!(
            count(root, "SELECT COUNT(*) FROM pragma_foreign_key_check"),
            0
        );
        for sql in [
            "INSERT INTO retired VALUES('1',1)",
            "UPDATE generations SET kind='manual'",
            "DELETE FROM pinned_refs",
            "UPDATE pinned_refs SET g=2",
        ] {
            assert!(db(root).execute_batch(sql).is_err());
        }
    }
}
#[test]
fn damaged_ordinary_and_pinned_do_not_reduce_quota() {
    let p = dir("damage");
    let mut v = open(&p);
    for q in 1..=7 {
        v.save(&state(q), Auto, v.active(1).unwrap()).unwrap();
    }
    v.save(&state(7), Manual, Some(7)).unwrap();
    v.save(&state(8), Auto, Some(7)).unwrap();
    for n in [7, 6] {
        fs::write(v.path(1, n), b"damaged").unwrap();
    }
    assert_eq!(v.collect_autosaves(1).unwrap(), 2);
    for n in 3..=8 {
        assert!(v.path(1, n).exists());
    }
    assert_eq!(
        count(
            &p,
            "SELECT count(*) FROM retention_audit WHERE event='invalid'"
        ),
        2
    );
    fs::write(v.path(1, 8), b"damaged").unwrap();
    assert!(v.collect_autosaves(1).is_err());
    assert!(v.path(1, 8).exists());
    let child = RecordedWorld::restore(&v.read(1, 5).unwrap())
        .unwrap()
        .fork(2)
        .unwrap();
    v.save(
        &child.capture().unwrap(),
        civ_storage::vault::Kind::Recovery,
        None,
    )
    .unwrap();
    assert_eq!(v.read(2, 1).unwrap()["tick"], 5);
}
#[test]
fn post_retire_interruption_and_cleanup_retry() {
    let p = dir("clean");
    let mut v = open(&p);
    for q in 1..=5 {
        v.save(&state(q), Auto, v.active(1).unwrap()).unwrap();
    }
    let path = v.path(1, 1);
    assert!(
        v.collect_checked(1, || Err(io::ErrorKind::Interrupted.into()))
            .is_err()
    );
    assert!(path.is_file());
    assert!(v.read(1, 1).is_err());
    drop(v);
    let original = fs::read(&path).unwrap();
    fs::write(&path, b"tampered").unwrap();
    assert!(open(&p).collect_autosaves(1).is_err());
    assert!(path.exists());
    assert_eq!(
        count(
            &p,
            "SELECT count(*) FROM retention_audit WHERE event='retry'"
        ),
        1
    );
    fs::write(&path, original).unwrap();
    assert_eq!(open(&p).collect_autosaves(1).unwrap(), 1);
    assert_eq!(open(&p).collect_autosaves(1).unwrap(), 0);
    assert!(!path.exists());
    assert_eq!(open(&p).read(1, 5).unwrap(), state(5));
}
#[test]
fn revision_two_upgrade_and_failed_ddl_rollback() {
    for fail in [false, true] {
        let p = dir("upgrade");
        let mut v = open(&p);
        let b = state(1);
        v.save(&b, Auto, None).unwrap();
        let snap = v.path(1, 1);
        drop(v);
        let old = db(&p);
        old.execute_batch("DROP TRIGGER protect_retirement; DROP TABLE pinned_refs; DROP TABLE retention_audit; PRAGMA user_version=2;").unwrap();
        if fail {
            old.execute_batch("CREATE TABLE retention_audit(x)")
                .unwrap();
        }
        drop(old);
        if fail {
            assert!(Vault::open(&p, RecordedWorld::verify).is_err());
            assert_eq!(count(&p, "PRAGMA user_version"), 2);
            assert_eq!(
                count(
                    &p,
                    "SELECT count(*) FROM sqlite_schema WHERE name='pinned_refs'"
                ),
                0
            );
        } else {
            assert_eq!(open(&p).read(1, 1).unwrap(), b);
            assert_eq!(count(&p, "PRAGMA user_version"), 3);
        }
        let folder = fs::read_dir(&p)
            .unwrap()
            .flatten()
            .find(|e| {
                e.file_name()
                    .to_string_lossy()
                    .starts_with("before-index3-")
            })
            .unwrap()
            .path();
        assert!(folder.join("COPY_COMPLETE").is_file());
        assert!(
            folder
                .join("vault.sqlite")
                .metadata()
                .unwrap()
                .permissions()
                .readonly()
        );
        let file = folder.join("world-1").join(snap.file_name().unwrap());
        assert!(file.metadata().unwrap().permissions().readonly());
        assert_eq!(fs::read(&file).unwrap(), fs::read(&snap).unwrap());
    }
}
#[test]
fn checkpoint_set_and_ordinary_slots() {
    let p = dir("checkpoints");
    let mut v = open(&p);
    let mut w = RecordedWorld::new(1, 2026120601).unwrap();
    for tick in [1, 2, 3, 4, 400, 800, 1200, 1600, 2000] {
        w.advance(tick - w.world().tick()).unwrap();
        v.save(&w.capture().unwrap(), Auto, v.active(1).unwrap())
            .unwrap();
    }
    assert_eq!(v.collect_autosaves(1).unwrap(), 1);
    for g in 2..=9 {
        assert!(v.path(1, g).is_file());
    }
    assert_eq!(
        v.read(1, 9).unwrap()["snapshot"]["hashes"]["H_snapshot"],
        "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb"
    );
}
#[test]
fn kill_pin_or_gc_child() {
    let Some(p) = std::env::var_os("HTM_PIN_CHILD") else {
        return;
    };
    let mut v = open(&PathBuf::from(p));
    let mode = std::env::var("HTM_PIN_MODE").unwrap();
    if mode == "gc" {
        v.collect_checked(1, || std::process::exit(74)).unwrap();
    } else {
        v.save_checked(&state(1), Manual, Some(1), |phase| {
            if format!("{phase:?}") == mode {
                std::process::exit(74)
            }
            Ok(())
        })
        .unwrap();
    }
    panic!("boundary not reached");
}
#[test]
fn process_exit_either_side_of_pin_commit_and_after_retirement() {
    for mode in ["BeforeCommit", "Committed", "gc"] {
        let p = dir(mode);
        let mut v = open(&p);
        for q in 1..=if mode == "gc" { 5 } else { 1 } {
            v.save(&state(q), Auto, v.active(1).unwrap()).unwrap();
        }
        drop(v);
        let r = std::process::Command::new(std::env::current_exe().unwrap())
            .args(["--exact", "kill_pin_or_gc_child"])
            .env("HTM_PIN_CHILD", &p)
            .env("HTM_PIN_MODE", mode)
            .status()
            .unwrap();
        assert_eq!(r.code(), Some(74));
        let mut v = open(&p);
        assert_eq!(
            count(&p, "SELECT count(*) FROM pinned_refs"),
            u64::from(mode == "Committed")
        );
        if mode == "gc" {
            assert!(v.path(1, 1).exists());
            assert!(v.read(1, 1).is_err());
            assert_eq!(v.collect_autosaves(1).unwrap(), 1);
            assert_eq!(v.read(1, 5).unwrap(), state(5));
        } else {
            assert_eq!(v.read(1, 1).unwrap(), state(1));
        }
    }
}
