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
