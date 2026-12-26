//! Native SAVE V2 storage plus the isolated benchmark transaction.
pub mod frame;
pub mod location;
pub mod save_v3;
pub mod vault;

use civ_protocol::numeric::sha256;
use std::{
    fs,
    path::PathBuf,
    time::{Instant, SystemTime, UNIX_EPOCH},
};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

struct TempDatabase(PathBuf);

impl TempDatabase {
    fn create() -> Result<Self> {
        let stamp = SystemTime::now().duration_since(UNIX_EPOCH)?.as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-n01-{}-{stamp}", std::process::id()));
        fs::create_dir(&dir)?;
        Ok(Self(dir))
    }
}

impl Drop for TempDatabase {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

pub fn benchmark_transaction(payload: &str, n: usize) -> Result<(f64, usize)> {
    let temporary = TempDatabase::create()?;
    let path = temporary.0.join("bench.sqlite");
    let mut conn = rusqlite::Connection::open(&path)?;
    let journal: String = conn.query_row("PRAGMA journal_mode=WAL", [], |row| row.get(0))?;
    if journal != "wal" {
        return Err("SQLite did not enable WAL mode".into());
    }
    conn.execute_batch("PRAGMA synchronous=FULL; CREATE TABLE probe_snapshot (id INTEGER PRIMARY KEY, world_count INTEGER NOT NULL, sha TEXT NOT NULL, payload BLOB NOT NULL) STRICT;")?;
    let start = Instant::now();
    let compressed = zstd::bulk::compress(payload.as_bytes(), 3)?;
    let digest = sha256(payload);
    let tx = conn.transaction()?;
    tx.execute(
        "INSERT INTO probe_snapshot (id,world_count,sha,payload) VALUES (1,?1,?2,?3)",
        rusqlite::params![n, digest, compressed],
    )?;
    tx.commit()?;
    let commit = start.elapsed().as_secs_f64() * 1000.0;

    // Verify the committed payload with a separate connection.
    let readback =
        rusqlite::Connection::open_with_flags(&path, rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    let (stored_worlds, stored_digest, bytes): (usize, String, Vec<u8>) = readback.query_row(
        "SELECT world_count,sha,payload FROM probe_snapshot WHERE id=1",
        [],
        |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
    )?;
    if stored_worlds != n
        || stored_digest != digest
        || zstd::bulk::decompress(&bytes, payload.len())? != payload.as_bytes()
    {
        return Err("committed snapshot failed readback".into());
    }
    Ok((commit, bytes.len()))
}
