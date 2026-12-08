//! Exercise the unchanged QA1 carrier contracts from an independently restored tree.
use civ_protocol::authority::Registry;
use rusqlite::{Connection, OpenFlags};
use std::path::PathBuf;

fn qa1() -> PathBuf {
    PathBuf::from(
        std::env::var_os("QA1_ROOT").expect("set QA1_ROOT to the verified frozen checkout"),
    )
}

#[test]
#[ignore = "requires QA1_ROOT and the frozen SQL carrier"]
fn qa1_18_d1_rejects_revision_storage_and_owner_counterexamples() {
    let source =
        std::fs::read_to_string(qa1().join("database/migrations/0001_init_d1_schema.sql")).unwrap();
    let db = Connection::open_in_memory().unwrap();
    db.execute_batch("PRAGMA foreign_keys=ON;").unwrap();
    db.execute_batch(&source).unwrap();
    db.execute_batch("INSERT INTO users (user_id) VALUES ('u1'), ('u2');")
        .unwrap();
    let add_world = "INSERT INTO worlds (world_id, owner_user_id, title, game_version, engine_version, model_version,
                  save_schema_version, world_seed, current_tick, current_revision, model_config_hash, data_pack_hash,
                  world_state_hash, snapshot_hash, payload_storage, payload_json, r2_object_key)
            VALUES (?1,'u1','T','0.1.0-alpha.1','1.0.0','2.5.1',1,'123',0,?2,'a','b','c','d',?3,?4,NULL)";
    db.execute(
        add_world,
        rusqlite::params!["w1", 1, "D1_INLINE", Some("{}")],
    )
    .unwrap();
    assert!(
        db.execute(
            add_world,
            rusqlite::params!["w2", -1, "D1_INLINE", Some("{}")]
        )
        .is_err()
    );
    assert!(
        db.execute(
            add_world,
            rusqlite::params!["w3", 1, "R2_OBJECT", None::<&str>]
        )
        .is_err()
    );
    assert!(db.execute("INSERT INTO world_conflict_branches
       (branch_id, source_world_id, owner_user_id, base_revision, client_snapshot_hash, payload_json)
       VALUES ('b1','w1','u2',1,'h','{}')", []).is_err());
}

#[test]
#[ignore = "requires QA1_ROOT and the frozen read-only research database"]
fn qa1_19_labor_carriers_sum_to_100_percent() {
    let path = qa1().join("database/humanity_ten_millennia_db_v2.5.1.sqlite");
    let db = Connection::open_with_flags(path, OpenFlags::SQLITE_OPEN_READ_ONLY).unwrap();
    let mut read = db
        .prepare(
            "SELECT baseline_value FROM v01_seed_calibration WHERE item_id LIKE 'V01_RATIO_OCC_%'",
        )
        .unwrap();
    let db_sum: f64 = read
        .query_map([], |r| r.get::<_, f64>(0))
        .unwrap()
        .map(Result::unwrap)
        .sum();
    let start = Registry::embedded().unwrap().genesis(0).unwrap();
    assert_eq!((db_sum * 1_000_000.0).round() as i64, 1_000_000);
    assert!(start.state.settlements.iter().all(|s| {
        s.labor_alloc
            .values()
            .map(|v| (v * 100.0).round() as i64)
            .iter()
            .sum::<i64>()
            == 100
    }));
}
