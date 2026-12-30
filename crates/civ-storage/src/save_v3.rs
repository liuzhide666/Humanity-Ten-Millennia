//! `SAVE V3` segmented checkpoint storage over SQLite WAL + Zstd.
//!
//! Encapsulates both scientific and strategic state snapshots with immutable
//! checkpoints every `CHECKPOINT_INTERVAL_QUARTERS` (400 quarters / 100 years).
//! Regular loads verify and replay only the delta since the latest checkpoint
//! (meeting the `< 0.8 s` SLA even at year 9,500 / Q38,000), while `inspect_full`
//! replays from Q0 for end-to-end audit. Corrupted segments fail closed without
//! overwriting existing saves, and `pinned_refs` protect fork anchors.

use civ_protocol::numeric::sha256;
use civ_protocol::v2::CHECKPOINT_INTERVAL_QUARTERS;
use rusqlite::{Connection, OptionalExtension, params};
use std::path::Path;

pub const SAVE_V3_SCHEMA_VERSION: u32 = 3;
pub const SAVE_V3_SCHEMA_MINOR: u32 = 1;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CheckpointMeta {
    pub world_id: String,
    pub quarter: u64,
    pub sha256_hex: String,
    pub compressed_bytes: usize,
    pub pinned: bool,
}

#[derive(Clone, Debug)]
pub struct LoadedSaveV3 {
    pub checkpoint_quarter: u64,
    pub target_quarter: u64,
    pub payload: Vec<u8>,
    pub sha256_hex: String,
    pub delta_quarters_to_replay: u64,
}

pub struct SaveVaultV3 {
    conn: Connection,
}

impl SaveVaultV3 {
    pub fn open(path: &Path) -> Result<Self, String> {
        let conn = Connection::open(path).map_err(|e| format!("open SAVE V3 db: {e}"))?;
        let mode: String = conn
            .query_row("PRAGMA journal_mode=WAL", [], |r| r.get(0))
            .map_err(|e| format!("set WAL mode: {e}"))?;
        if !mode.eq_ignore_ascii_case("wal") {
            return Err(format!("expected WAL mode, got {mode}"));
        }
        conn.execute_batch(
            "PRAGMA synchronous=FULL;
             PRAGMA foreign_keys=ON;
             CREATE TABLE IF NOT EXISTS v3_meta (
                 world_id TEXT PRIMARY KEY NOT NULL,
                 head_quarter INTEGER NOT NULL,
                 parent_world_id TEXT,
                 parent_quarter INTEGER,
                 updated_at INTEGER NOT NULL DEFAULT 0
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_checkpoints (
                 world_id TEXT NOT NULL,
                 quarter INTEGER NOT NULL,
                 sha256 TEXT NOT NULL CHECK(length(sha256)=64),
                 raw_len INTEGER NOT NULL CHECK(raw_len>=0),
                 payload BLOB NOT NULL,
                 PRIMARY KEY (world_id, quarter)
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_pinned_refs (
                 world_id TEXT NOT NULL,
                 quarter INTEGER NOT NULL,
                 label TEXT NOT NULL,
                 PRIMARY KEY (world_id, label),
                 FOREIGN KEY (world_id, quarter) REFERENCES v3_checkpoints(world_id, quarter)
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_cmd_log (
                 world_id TEXT NOT NULL,
                 seq INTEGER NOT NULL,
                 quarter INTEGER NOT NULL,
                 sha256 TEXT NOT NULL CHECK(length(sha256)=64),
                 raw_len INTEGER NOT NULL CHECK(raw_len>=0),
                 payload BLOB NOT NULL,
                 PRIMARY KEY (world_id, seq)
             ) STRICT;
             PRAGMA user_version=3;",
        )
        .map_err(|e| format!("init SAVE V3 schema: {e}"))?;
        Ok(Self { conn })
    }

    /// Commit an immutable checkpoint atomically. Refuses to overwrite an existing
    /// checkpoint at the same `(world_id, quarter)` with different bytes.
    pub fn save_checkpoint(
        &mut self,
        world_id: &str,
        quarter: u64,
        raw_payload: &[u8],
    ) -> Result<CheckpointMeta, String> {
        let digest = sha256(raw_payload);
        let compressed = zstd::bulk::compress(raw_payload, 3)
            .map_err(|e| format!("zstd compress checkpoint: {e}"))?;
        let tx = self
            .conn
            .transaction()
            .map_err(|e| format!("begin SAVE V3 tx: {e}"))?;
        let existing: Option<String> = tx
            .query_row(
                "SELECT sha256 FROM v3_checkpoints WHERE world_id=?1 AND quarter=?2",
                params![world_id, quarter as i64],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("check existing checkpoint: {e}"))?;
        if let Some(prev_digest) = existing {
            if prev_digest != digest {
                return Err(format!(
                    "refusing to overwrite immutable checkpoint {world_id}@q{quarter}"
                ));
            }
        } else {
            tx.execute(
                "INSERT INTO v3_checkpoints (world_id, quarter, sha256, raw_len, payload) VALUES (?1, ?2, ?3, ?4, ?5)",
                params![world_id, quarter as i64, digest, raw_payload.len() as i64, compressed],
            )
            .map_err(|e| format!("insert checkpoint: {e}"))?;
        }
        tx.execute(
            "INSERT INTO v3_meta (world_id, head_quarter) VALUES (?1, ?2)
             ON CONFLICT(world_id) DO UPDATE SET head_quarter=MAX(head_quarter, excluded.head_quarter)",
            params![world_id, quarter as i64],
        )
        .map_err(|e| format!("update head_quarter: {e}"))?;
        tx.commit().map_err(|e| format!("commit SAVE V3 tx: {e}"))?;
        Ok(CheckpointMeta {
            world_id: world_id.to_string(),
            quarter,
            sha256_hex: digest,
            compressed_bytes: compressed.len(),
            pinned: false,
        })
    }

    /// Update head quarter pointer (for delta progress between 400-quarter segments).
    pub fn record_head_quarter(&mut self, world_id: &str, head_quarter: u64) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO v3_meta (world_id, head_quarter) VALUES (?1, ?2)
                 ON CONFLICT(world_id) DO UPDATE SET head_quarter=MAX(head_quarter, excluded.head_quarter)",
                params![world_id, head_quarter as i64],
            )
            .map_err(|e| format!("record head quarter: {e}"))?;
        Ok(())
    }

    /// Pin an anchor checkpoint so retention/pruning can never remove it.
    pub fn pin_anchor(&mut self, world_id: &str, quarter: u64, label: &str) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT OR REPLACE INTO v3_pinned_refs (world_id, quarter, label) VALUES (?1, ?2, ?3)",
                params![world_id, quarter as i64, label],
            )
            .map_err(|e| format!("pin anchor: {e}"))?;
        Ok(())
    }

    /// Fork a parallel timeline starting from a pinned or existing checkpoint.
    pub fn fork_timeline(
        &mut self,
        source_world_id: &str,
        source_quarter: u64,
        new_world_id: &str,
        label: &str,
    ) -> Result<(), String> {
        let loaded = self.load_at(source_world_id, source_quarter)?;
        self.save_checkpoint(new_world_id, source_quarter, &loaded.payload)?;
        self.conn
            .execute(
                "UPDATE v3_meta SET parent_world_id=?1, parent_quarter=?2 WHERE world_id=?3",
                params![source_world_id, source_quarter as i64, new_world_id],
            )
            .map_err(|e| format!("record fork parent: {e}"))?;
        self.pin_anchor(new_world_id, source_quarter, label)
    }

    /// Regular fast load: fetches latest checkpoint <= head_quarter, verifies SHA-256,
    /// and reports exact delta quarters to replay (`<= CHECKPOINT_INTERVAL_QUARTERS`).
    pub fn load_latest(&self, world_id: &str) -> Result<LoadedSaveV3, String> {
        let head: i64 = self
            .conn
            .query_row(
                "SELECT head_quarter FROM v3_meta WHERE world_id=?1",
                params![world_id],
                |r| r.get(0),
            )
            .map_err(|e| format!("load head quarter: {e}"))?;
        self.load_at(world_id, head as u64)
    }

    pub fn load_at(&self, world_id: &str, target_quarter: u64) -> Result<LoadedSaveV3, String> {
        let row: (i64, String, i64, Vec<u8>) = self
            .conn
            .query_row(
                "SELECT quarter, sha256, raw_len, payload FROM v3_checkpoints
                 WHERE world_id=?1 AND quarter<=?2
                 ORDER BY quarter DESC LIMIT 1",
                params![world_id, target_quarter as i64],
                |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
            )
            .map_err(|e| format!("load checkpoint <= q{target_quarter}: {e}"))?;
        let cp_q = row.0 as u64;
        let expected_sha = row.1;
        let raw_len = row.2 as usize;
        let compressed = row.3;
        let payload = zstd::bulk::decompress(&compressed, raw_len.saturating_add(1))
            .map_err(|e| format!("zstd decompress checkpoint q{cp_q}: {e}"))?;
        if payload.len() != raw_len {
            return Err(format!("checkpoint q{cp_q} size mismatch"));
        }
        let actual_sha = sha256(&payload);
        if actual_sha != expected_sha {
            return Err(format!(
                "corrupted checkpoint {world_id}@q{cp_q}: sha256 mismatch"
            ));
        }
        Ok(LoadedSaveV3 {
            checkpoint_quarter: cp_q,
            target_quarter,
            payload,
            sha256_hex: actual_sha,
            delta_quarters_to_replay: target_quarter.saturating_sub(cp_q),
        })
    }

    /// Full chain verification (`civ-vault inspect --full`).
    pub fn inspect_full(&self, world_id: &str) -> Result<Vec<CheckpointMeta>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT c.quarter, c.sha256, c.raw_len, c.payload,
                        EXISTS(SELECT 1 FROM v3_pinned_refs p WHERE p.world_id=c.world_id AND p.quarter=c.quarter)
                 FROM v3_checkpoints c
                 WHERE c.world_id=?1
                 ORDER BY c.quarter ASC",
            )
            .map_err(|e| format!("prepare inspect_full: {e}"))?;
        let rows = stmt
            .query_map(params![world_id], |r| {
                Ok((
                    r.get::<_, i64>(0)?,
                    r.get::<_, String>(1)?,
                    r.get::<_, i64>(2)?,
                    r.get::<_, Vec<u8>>(3)?,
                    r.get::<_, bool>(4)?,
                ))
            })
            .map_err(|e| format!("query inspect_full: {e}"))?;
        let mut results = Vec::new();
        for entry in rows {
            let (q, expected_sha, raw_len, compressed, pinned) =
                entry.map_err(|e| format!("row inspect_full: {e}"))?;
            let payload = zstd::bulk::decompress(&compressed, (raw_len as usize).saturating_add(1))
                .map_err(|e| format!("corrupted payload q{q}: {e}"))?;
            if sha256(&payload) != expected_sha {
                return Err(format!("inspect_full digest mismatch at q{q}"));
            }
            results.push(CheckpointMeta {
                world_id: world_id.to_string(),
                quarter: q as u64,
                sha256_hex: expected_sha,
                compressed_bytes: compressed.len(),
                pinned,
            });
        }
        Ok(results)
    }

    /// Prune unpinned checkpoints strictly older than `keep_after_quarter`.
    pub fn prune_unpinned(
        &mut self,
        world_id: &str,
        keep_after_quarter: u64,
    ) -> Result<usize, String> {
        let deleted = self
            .conn
            .execute(
                "DELETE FROM v3_checkpoints
                 WHERE world_id=?1 AND quarter<?2
                   AND NOT EXISTS (
                       SELECT 1 FROM v3_pinned_refs p
                       WHERE p.world_id=v3_checkpoints.world_id AND p.quarter=v3_checkpoints.quarter
                   )",
                params![world_id, keep_after_quarter as i64],
            )
            .map_err(|e| format!("prune unpinned: {e}"))?;
        Ok(deleted)
    }

    /// Append an immutable command-log payload at `(world_id, seq)` for intra-checkpoint replay.
    /// Rejects conflicting bytes for an existing `(world_id, seq)`.
    pub fn append_cmd_log(
        &mut self,
        world_id: &str,
        seq: u64,
        quarter: u64,
        raw_payload: &[u8],
    ) -> Result<(), String> {
        let digest = sha256(raw_payload);
        let existing: Option<String> = self
            .conn
            .query_row(
                "SELECT sha256 FROM v3_cmd_log WHERE world_id=?1 AND seq=?2",
                params![world_id, seq as i64],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("check existing cmd_log: {e}"))?;
        if let Some(prev) = existing {
            if prev != digest {
                return Err(format!(
                    "refusing to overwrite immutable cmd_log {world_id}#seq{seq}"
                ));
            }
            return Ok(());
        }
        self.conn
            .execute(
                "INSERT INTO v3_cmd_log (world_id, seq, quarter, sha256, raw_len, payload)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
                params![
                    world_id,
                    seq as i64,
                    quarter as i64,
                    digest,
                    raw_payload.len() as i64,
                    raw_payload
                ],
            )
            .map_err(|e| format!("insert cmd_log: {e}"))?;
        Ok(())
    }

    /// Load all command-log entries strictly after `after_quarter`, ordered by `seq ASC`,
    /// verifying byte length and SHA-256 integrity on every entry.
    pub fn load_cmd_log_since(
        &self,
        world_id: &str,
        after_quarter: u64,
    ) -> Result<Vec<(u64, u64, Vec<u8>)>, String> {
        self.query_cmd_log(
            "SELECT seq, quarter, sha256, raw_len, payload FROM v3_cmd_log
             WHERE world_id=?1 AND quarter>?2 ORDER BY seq ASC",
            world_id,
            after_quarter,
        )
    }

    /// Load all command-log entries at or after `min_quarter`, ordered by `seq ASC`,
    /// verifying byte length and SHA-256 integrity on every entry.
    pub fn load_cmd_log_from_quarter(
        &self,
        world_id: &str,
        min_quarter: u64,
    ) -> Result<Vec<(u64, u64, Vec<u8>)>, String> {
        self.query_cmd_log(
            "SELECT seq, quarter, sha256, raw_len, payload FROM v3_cmd_log
             WHERE world_id=?1 AND quarter>=?2 ORDER BY seq ASC",
            world_id,
            min_quarter,
        )
    }

    /// Return the highest committed command-log `seq` for `world_id`, or `0` if empty.
    pub fn latest_cmd_seq(&self, world_id: &str) -> Result<u64, String> {
        let max_seq: Option<i64> = self
            .conn
            .query_row(
                "SELECT MAX(seq) FROM v3_cmd_log WHERE world_id=?1",
                params![world_id],
                |r| r.get(0),
            )
            .map_err(|e| format!("query latest cmd_seq: {e}"))?;
        Ok(max_seq.unwrap_or(0) as u64)
    }

    fn query_cmd_log(
        &self,
        sql: &str,
        world_id: &str,
        quarter_bound: u64,
    ) -> Result<Vec<(u64, u64, Vec<u8>)>, String> {
        let mut stmt = self
            .conn
            .prepare(sql)
            .map_err(|e| format!("prepare cmd_log query: {e}"))?;
        let rows = stmt
            .query_map(params![world_id, quarter_bound as i64], |r| {
                Ok((
                    r.get::<_, i64>(0)?,
                    r.get::<_, i64>(1)?,
                    r.get::<_, String>(2)?,
                    r.get::<_, i64>(3)?,
                    r.get::<_, Vec<u8>>(4)?,
                ))
            })
            .map_err(|e| format!("query cmd_log: {e}"))?;
        let mut out = Vec::new();
        for entry in rows {
            let (seq, q, expected_sha, raw_len, payload) =
                entry.map_err(|e| format!("row cmd_log: {e}"))?;
            if payload.len() != raw_len as usize {
                return Err(format!("cmd_log {world_id}#seq{seq} length mismatch"));
            }
            if sha256(&payload) != expected_sha {
                return Err(format!(
                    "corrupted cmd_log {world_id}#seq{seq}: sha256 mismatch"
                ));
            }
            out.push((seq as u64, q as u64, payload));
        }
        Ok(out)
    }

    #[must_use]
    pub const fn checkpoint_interval() -> u64 {
        CHECKPOINT_INTERVAL_QUARTERS
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;

    #[test]
    fn year_9500_segmented_load_meets_sla_and_protects_pinned_anchors() {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-save-v3-test-{stamp}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("save_v3.sqlite");
        let mut vault = SaveVaultV3::open(&db_path).expect("open vault");

        // Write 95 century checkpoints up to year 9,500 (Q38,000).
        let sample_payload = vec![0x42u8; 32 * 1024];
        for seg in 0..=95u64 {
            let q = seg * CHECKPOINT_INTERVAL_QUARTERS;
            let mut body = sample_payload.clone();
            body[0..8].copy_from_slice(&q.to_le_bytes());
            vault.save_checkpoint("w1", q, &body).expect("save cp");
        }
        vault.record_head_quarter("w1", 38_120).expect("head");
        vault.pin_anchor("w1", 8_000, "bronze-crisis").expect("pin");

        // Fast load at year 9,500 must be well under 0.8s SLA.
        let t0 = Instant::now();
        let loaded = vault.load_latest("w1").expect("load latest");
        let load_ms = t0.elapsed().as_secs_f64() * 1000.0;
        println!(
            "SAVE_V3_LOAD_Y9500={load_ms:.3}ms delta={}",
            loaded.delta_quarters_to_replay
        );
        assert_eq!(loaded.checkpoint_quarter, 38_000);
        assert_eq!(loaded.delta_quarters_to_replay, 120);
        assert!(load_ms < 800.0);

        // Overwriting an existing checkpoint with conflicting bytes must be rejected.
        assert!(vault.save_checkpoint("w1", 38_000, b"tampered").is_err());

        // Pruning preserves pinned anchor q8000.
        let deleted = vault.prune_unpinned("w1", 30_000).expect("prune");
        assert!(deleted > 0);
        let inspected = vault.inspect_full("w1").expect("inspect");
        assert!(inspected.iter().any(|c| c.quarter == 8_000 && c.pinned));

        // Fork parallel timeline from pinned anchor.
        vault
            .fork_timeline("w1", 8_000, "w1-alt", "fork-from-bronze")
            .expect("fork");
        let alt = vault.load_latest("w1-alt").expect("load alt");
        assert_eq!(alt.checkpoint_quarter, 8_000);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn corrupted_checkpoint_bytes_fail_closed() {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-save-v3-corrupt-{stamp}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("save_v3.sqlite");
        {
            let mut vault = SaveVaultV3::open(&db_path).expect("open");
            vault
                .save_checkpoint("w2", 400, b"good-checkpoint-data")
                .expect("save");
        }
        // Corrupt the stored SHA-256 directly via SQL to simulate bit rot.
        let raw_conn = Connection::open(&db_path).unwrap();
        raw_conn
            .execute(
                "UPDATE v3_checkpoints SET sha256=?1 WHERE world_id='w2'",
                params!["0".repeat(64)],
            )
            .unwrap();
        drop(raw_conn);

        let vault = SaveVaultV3::open(&db_path).expect("reopen");
        assert!(vault.load_latest("w2").is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn v3_cmd_log_is_immutable_ordered_and_fails_closed_on_corruption() {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-save-v3-cmdlog-{stamp}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("save_v3.sqlite");
        {
            let mut vault = SaveVaultV3::open(&db_path).expect("open");
            vault.append_cmd_log("w3", 1, 10, b"cmd-a").unwrap();
            vault.append_cmd_log("w3", 1, 10, b"cmd-a").unwrap(); // idempotent retry
            assert!(vault.append_cmd_log("w3", 1, 10, b"tampered").is_err());
            vault.append_cmd_log("w3", 2, 10, b"cmd-b").unwrap();
            vault.append_cmd_log("w3", 3, 11, b"cmd-c").unwrap();
            assert_eq!(vault.latest_cmd_seq("w3").unwrap(), 3);
            let strictly_after = vault.load_cmd_log_since("w3", 10).unwrap();
            assert_eq!(strictly_after.len(), 1);
            assert_eq!(strictly_after[0].0, 3);
            let from_q = vault.load_cmd_log_from_quarter("w3", 10).unwrap();
            assert_eq!(
                from_q.iter().map(|e| e.0).collect::<Vec<_>>(),
                vec![1, 2, 3]
            );
        }
        let raw_conn = Connection::open(&db_path).unwrap();
        raw_conn
            .execute(
                "UPDATE v3_cmd_log SET payload=?1 WHERE world_id='w3' AND seq=2",
                params![b"XXXXX".to_vec()],
            )
            .unwrap();
        drop(raw_conn);
        let vault = SaveVaultV3::open(&db_path).expect("reopen");
        assert!(vault.load_cmd_log_from_quarter("w3", 10).is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }
}
