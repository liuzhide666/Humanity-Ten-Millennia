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

/// Explicit result of attempting to persist an immutable checkpoint.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum CheckpointSaveOutcome {
    Saved(CheckpointMeta),
    AlreadyIdentical(CheckpointMeta),
    Conflict { existing_sha256: String },
}

fn cmd_log_digest(world_id: &str, seq: u64, quarter: u64, raw_payload: &[u8]) -> String {
    let mut preimage = Vec::with_capacity(16 + 8 + world_id.len() + 8 + 8 + 8 + raw_payload.len());
    preimage.extend_from_slice(b"HTM-CMDLOG-V3.1\0");
    preimage.extend_from_slice(&(world_id.len() as u64).to_le_bytes());
    preimage.extend_from_slice(world_id.as_bytes());
    preimage.extend_from_slice(&seq.to_le_bytes());
    preimage.extend_from_slice(&quarter.to_le_bytes());
    preimage.extend_from_slice(&(raw_payload.len() as u64).to_le_bytes());
    preimage.extend_from_slice(raw_payload);
    sha256(&preimage)
}

fn append_cmd_log_inner(
    conn: &Connection,
    world_id: &str,
    seq: u64,
    quarter: u64,
    raw_payload: &[u8],
) -> Result<(), String> {
    let seq_i64 = i64::try_from(seq).map_err(|_| "seq exceeds i64::MAX".to_string())?;
    let q_i64 = i64::try_from(quarter).map_err(|_| "quarter exceeds i64::MAX".to_string())?;
    let digest = cmd_log_digest(world_id, seq, quarter, raw_payload);
    let existing: Option<(i64, String)> = conn
        .query_row(
            "SELECT quarter, sha256 FROM v3_cmd_log WHERE world_id=?1 AND seq=?2",
            params![world_id, seq_i64],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()
        .map_err(|e| format!("check existing cmd_log: {e}"))?;
    if let Some((prev_q, prev_digest)) = existing {
        if prev_q != q_i64 || prev_digest != digest {
            return Err(format!(
                "refusing to overwrite immutable cmd_log {world_id}#seq{seq}"
            ));
        }
        return Ok(());
    }
    let max_seq: Option<i64> = conn
        .query_row(
            "SELECT MAX(seq) FROM v3_cmd_log WHERE world_id=?1",
            params![world_id],
            |r| r.get(0),
        )
        .map_err(|e| format!("query latest cmd_seq: {e}"))?;
    let latest = match max_seq {
        None => 0,
        Some(v) if v >= 0 => v as u64,
        Some(v) => return Err(format!("negative cmd_log seq {v} for {world_id}")),
    };
    let expected_next = latest
        .checked_add(1)
        .ok_or_else(|| "cmd_log seq overflow".to_string())?;
    if seq != expected_next {
        return Err(format!(
            "non-contiguous cmd_log seq for {world_id}: expected {expected_next}, got {seq}"
        ));
    }
    conn.execute(
        "INSERT INTO v3_cmd_log (world_id, seq, quarter, sha256, raw_len, payload)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
        params![
            world_id,
            seq_i64,
            q_i64,
            digest,
            raw_payload.len() as i64,
            raw_payload
        ],
    )
    .map_err(|e| format!("insert cmd_log: {e}"))?;
    Ok(())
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
             CREATE TABLE IF NOT EXISTS v3_schema_info (
                 key TEXT PRIMARY KEY NOT NULL,
                 value TEXT NOT NULL
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_meta (
                 world_id TEXT PRIMARY KEY NOT NULL,
                 head_quarter INTEGER NOT NULL CHECK(head_quarter>=0),
                 parent_world_id TEXT,
                 parent_quarter INTEGER,
                 updated_at INTEGER NOT NULL DEFAULT 0
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_checkpoints (
                 world_id TEXT NOT NULL,
                 quarter INTEGER NOT NULL CHECK(quarter>=0),
                 sha256 TEXT NOT NULL CHECK(length(sha256)=64),
                 raw_len INTEGER NOT NULL CHECK(raw_len>=0),
                 payload BLOB NOT NULL,
                 PRIMARY KEY (world_id, quarter)
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_pinned_refs (
                 world_id TEXT NOT NULL,
                 quarter INTEGER NOT NULL CHECK(quarter>=0),
                 label TEXT NOT NULL,
                 PRIMARY KEY (world_id, label),
                 FOREIGN KEY (world_id, quarter) REFERENCES v3_checkpoints(world_id, quarter)
             ) STRICT;
             CREATE TABLE IF NOT EXISTS v3_cmd_log (
                 world_id TEXT NOT NULL,
                 seq INTEGER NOT NULL CHECK(seq>=0),
                 quarter INTEGER NOT NULL CHECK(quarter>=0),
                 sha256 TEXT NOT NULL CHECK(length(sha256)=64),
                 raw_len INTEGER NOT NULL CHECK(raw_len>=0),
                 payload BLOB NOT NULL,
                 PRIMARY KEY (world_id, seq)
             ) STRICT;
             PRAGMA user_version=3;",
        )
        .map_err(|e| format!("init SAVE V3 schema: {e}"))?;
        conn.execute(
            "INSERT OR REPLACE INTO v3_schema_info (key, value) VALUES ('schema_major', ?1), ('schema_minor', ?2)",
            params![
                SAVE_V3_SCHEMA_VERSION.to_string(),
                SAVE_V3_SCHEMA_MINOR.to_string()
            ],
        )
        .map_err(|e| format!("persist SAVE V3 schema version: {e}"))?;
        Ok(Self { conn })
    }

    /// Return the persisted `(schema_major, schema_minor)` tuple.
    pub fn schema_version(&self) -> Result<(u32, u32), String> {
        let major: String = self
            .conn
            .query_row(
                "SELECT value FROM v3_schema_info WHERE key='schema_major'",
                [],
                |r| r.get(0),
            )
            .map_err(|e| format!("read schema_major: {e}"))?;
        let minor: String = self
            .conn
            .query_row(
                "SELECT value FROM v3_schema_info WHERE key='schema_minor'",
                [],
                |r| r.get(0),
            )
            .map_err(|e| format!("read schema_minor: {e}"))?;
        let maj = major
            .parse::<u32>()
            .map_err(|e| format!("parse schema_major: {e}"))?;
        let min = minor
            .parse::<u32>()
            .map_err(|e| format!("parse schema_minor: {e}"))?;
        Ok((maj, min))
    }

    /// Commit an immutable checkpoint atomically, distinguishing an identical-quarter
    /// digest conflict from real storage/I/O errors.
    pub fn save_checkpoint_outcome(
        &mut self,
        world_id: &str,
        quarter: u64,
        raw_payload: &[u8],
    ) -> Result<CheckpointSaveOutcome, String> {
        let q_i64 = i64::try_from(quarter).map_err(|_| "quarter exceeds i64::MAX".to_string())?;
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
                params![world_id, q_i64],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("check existing checkpoint: {e}"))?;
        let already_identical = if let Some(prev_digest) = existing {
            if prev_digest != digest {
                return Ok(CheckpointSaveOutcome::Conflict {
                    existing_sha256: prev_digest,
                });
            }
            true
        } else {
            tx.execute(
                "INSERT INTO v3_checkpoints (world_id, quarter, sha256, raw_len, payload) VALUES (?1, ?2, ?3, ?4, ?5)",
                params![world_id, q_i64, digest, raw_payload.len() as i64, compressed],
            )
            .map_err(|e| format!("insert checkpoint: {e}"))?;
            false
        };
        tx.execute(
            "INSERT INTO v3_meta (world_id, head_quarter) VALUES (?1, ?2)
             ON CONFLICT(world_id) DO UPDATE SET head_quarter=MAX(head_quarter, excluded.head_quarter)",
            params![world_id, q_i64],
        )
        .map_err(|e| format!("update head_quarter: {e}"))?;
        tx.commit().map_err(|e| format!("commit SAVE V3 tx: {e}"))?;
        let meta = CheckpointMeta {
            world_id: world_id.to_string(),
            quarter,
            sha256_hex: digest,
            compressed_bytes: compressed.len(),
            pinned: false,
        };
        if already_identical {
            Ok(CheckpointSaveOutcome::AlreadyIdentical(meta))
        } else {
            Ok(CheckpointSaveOutcome::Saved(meta))
        }
    }

    /// Commit an immutable checkpoint atomically. Refuses to overwrite an existing
    /// checkpoint at the same `(world_id, quarter)` with different bytes.
    pub fn save_checkpoint(
        &mut self,
        world_id: &str,
        quarter: u64,
        raw_payload: &[u8],
    ) -> Result<CheckpointMeta, String> {
        match self.save_checkpoint_outcome(world_id, quarter, raw_payload)? {
            CheckpointSaveOutcome::Saved(meta) | CheckpointSaveOutcome::AlreadyIdentical(meta) => {
                Ok(meta)
            }
            CheckpointSaveOutcome::Conflict { .. } => Err(format!(
                "refusing to overwrite immutable checkpoint {world_id}@q{quarter}"
            )),
        }
    }

    /// Update head quarter pointer (for delta progress between 400-quarter segments).
    pub fn record_head_quarter(&mut self, world_id: &str, head_quarter: u64) -> Result<(), String> {
        let q_i64 =
            i64::try_from(head_quarter).map_err(|_| "head_quarter exceeds i64::MAX".to_string())?;
        self.conn
            .execute(
                "INSERT INTO v3_meta (world_id, head_quarter) VALUES (?1, ?2)
                 ON CONFLICT(world_id) DO UPDATE SET head_quarter=MAX(head_quarter, excluded.head_quarter)",
                params![world_id, q_i64],
            )
            .map_err(|e| format!("record head quarter: {e}"))?;
        Ok(())
    }

    /// Pin an anchor checkpoint so retention/pruning can never remove it.
    pub fn pin_anchor(&mut self, world_id: &str, quarter: u64, label: &str) -> Result<(), String> {
        let q_i64 = i64::try_from(quarter).map_err(|_| "quarter exceeds i64::MAX".to_string())?;
        self.conn
            .execute(
                "INSERT OR REPLACE INTO v3_pinned_refs (world_id, quarter, label) VALUES (?1, ?2, ?3)",
                params![world_id, q_i64, label],
            )
            .map_err(|e| format!("pin anchor: {e}"))?;
        Ok(())
    }

    /// Return `true` if `world_id` already has at least one row in `v3_checkpoints`.
    pub fn has_checkpoint(&self, world_id: &str) -> Result<bool, String> {
        let exists: bool = self
            .conn
            .query_row(
                "SELECT EXISTS(SELECT 1 FROM v3_checkpoints WHERE world_id=?1)",
                params![world_id],
                |r| r.get(0),
            )
            .map_err(|e| format!("check existing checkpoint for {world_id}: {e}"))?;
        Ok(exists)
    }

    /// Fork a parallel timeline starting from a pinned or existing checkpoint.
    /// Rejects forking into a `new_world_id` that already holds rows in `v3_meta`,
    /// `v3_checkpoints`, `v3_pinned_refs`, or `v3_cmd_log` so stale state can never
    /// leak into the fork.
    pub fn fork_timeline(
        &mut self,
        source_world_id: &str,
        source_quarter: u64,
        new_world_id: &str,
        label: &str,
    ) -> Result<(), String> {
        for (table, sql) in [
            ("v3_meta", "SELECT COUNT(*) FROM v3_meta WHERE world_id=?1"),
            (
                "v3_checkpoints",
                "SELECT COUNT(*) FROM v3_checkpoints WHERE world_id=?1",
            ),
            (
                "v3_pinned_refs",
                "SELECT COUNT(*) FROM v3_pinned_refs WHERE world_id=?1",
            ),
            (
                "v3_cmd_log",
                "SELECT COUNT(*) FROM v3_cmd_log WHERE world_id=?1",
            ),
        ] {
            let existing: i64 = self
                .conn
                .query_row(sql, params![new_world_id], |r| r.get(0))
                .map_err(|e| format!("check target fork {table}: {e}"))?;
            if existing > 0 {
                return Err(format!(
                    "fork target world_id '{new_world_id}' already has {existing} rows in {table}"
                ));
            }
        }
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
        if head < 0 {
            return Err(format!("negative head_quarter {head} for {world_id}"));
        }
        self.load_at(world_id, head as u64)
    }

    pub fn load_at(&self, world_id: &str, target_quarter: u64) -> Result<LoadedSaveV3, String> {
        let target_i64 = i64::try_from(target_quarter)
            .map_err(|_| "target_quarter exceeds i64::MAX".to_string())?;
        let row: (i64, String, i64, Vec<u8>) = self
            .conn
            .query_row(
                "SELECT quarter, sha256, raw_len, payload FROM v3_checkpoints
                 WHERE world_id=?1 AND quarter<=?2
                 ORDER BY quarter DESC LIMIT 1",
                params![world_id, target_i64],
                |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
            )
            .map_err(|e| format!("load checkpoint <= q{target_quarter}: {e}"))?;
        if row.0 < 0 || row.2 < 0 {
            return Err(format!(
                "corrupted checkpoint metadata for {world_id}@q{}",
                row.0
            ));
        }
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
            if q < 0 || raw_len < 0 {
                return Err(format!("negative checkpoint field at q{q}"));
            }
            let expected_len = usize::try_from(raw_len)
                .map_err(|_| format!("inspect_full invalid raw_len at q{q}"))?;
            let payload = zstd::bulk::decompress(&compressed, expected_len.saturating_add(1))
                .map_err(|e| format!("corrupted payload q{q}: {e}"))?;
            if payload.len() != expected_len {
                return Err(format!("inspect_full size mismatch at q{q}"));
            }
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

    /// Prune unpinned checkpoints strictly older than `keep_after_quarter`, always
    /// protecting `head_quarter` and the latest checkpoint `<= head_quarter` so
    /// pruning can never break `load_latest`.
    pub fn prune_unpinned(
        &mut self,
        world_id: &str,
        keep_after_quarter: u64,
    ) -> Result<usize, String> {
        let head_opt: Option<i64> = self
            .conn
            .query_row(
                "SELECT head_quarter FROM v3_meta WHERE world_id=?1",
                params![world_id],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("query head_quarter for prune: {e}"))?;
        let mut safe_cutoff = keep_after_quarter;
        if let Some(head_q) = head_opt
            && head_q >= 0
        {
            safe_cutoff = safe_cutoff.min(head_q as u64);
            let latest_cp: Option<i64> = self
                .conn
                .query_row(
                    "SELECT MAX(quarter) FROM v3_checkpoints WHERE world_id=?1 AND quarter<=?2",
                    params![world_id, head_q],
                    |r| r.get(0),
                )
                .optional()
                .map_err(|e| format!("query latest checkpoint for prune: {e}"))?
                .flatten();
            if let Some(cp_q) = latest_cp
                && cp_q >= 0
            {
                safe_cutoff = safe_cutoff.min(cp_q as u64);
            }
        }
        let deleted = self
            .conn
            .execute(
                "DELETE FROM v3_checkpoints
                 WHERE world_id=?1 AND quarter<?2
                   AND NOT EXISTS (
                       SELECT 1 FROM v3_pinned_refs p
                       WHERE p.world_id=v3_checkpoints.world_id AND p.quarter=v3_checkpoints.quarter
                   )",
                params![world_id, safe_cutoff as i64],
            )
            .map_err(|e| format!("prune unpinned: {e}"))?;
        Ok(deleted)
    }

    /// Append an immutable command-log payload at `(world_id, seq)` for intra-checkpoint replay.
    /// Rejects conflicting `(quarter, payload)` for an existing `(world_id, seq)` and rejects
    /// non-contiguous sequence gaps (`seq != latest_seq + 1`).
    pub fn append_cmd_log(
        &mut self,
        world_id: &str,
        seq: u64,
        quarter: u64,
        raw_payload: &[u8],
    ) -> Result<(), String> {
        append_cmd_log_inner(&self.conn, world_id, seq, quarter, raw_payload)
    }

    /// Atomically append a command-log entry and advance `head_quarter` inside one
    /// SQLite transaction so failures can never leave `v3_cmd_log` and `v3_meta` diverged.
    pub fn append_cmd_log_and_head(
        &mut self,
        world_id: &str,
        seq: u64,
        quarter: u64,
        head_quarter: u64,
        raw_payload: &[u8],
    ) -> Result<(), String> {
        let head_i64 =
            i64::try_from(head_quarter).map_err(|_| "head_quarter exceeds i64::MAX".to_string())?;
        let tx = self
            .conn
            .transaction()
            .map_err(|e| format!("begin cmd_log tx: {e}"))?;
        append_cmd_log_inner(&tx, world_id, seq, quarter, raw_payload)?;
        tx.execute(
            "INSERT INTO v3_meta (world_id, head_quarter) VALUES (?1, ?2)
             ON CONFLICT(world_id) DO UPDATE SET head_quarter=MAX(head_quarter, excluded.head_quarter)",
            params![world_id, head_i64],
        )
        .map_err(|e| format!("record head quarter: {e}"))?;
        tx.commit().map_err(|e| format!("commit cmd_log tx: {e}"))?;
        Ok(())
    }

    /// Load all command-log entries strictly after `after_quarter`, ordered by `seq ASC`,
    /// verifying domain-separated SHA-256, byte length, non-negative bounds, and strict
    /// contiguous `seq` ordering starting from `seq=1`.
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
    /// verifying domain-separated SHA-256, byte length, non-negative bounds, and strict
    /// contiguous `seq` ordering starting from `seq=1`.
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
        match max_seq {
            None => Ok(0),
            Some(v) if v >= 0 => Ok(v as u64),
            Some(v) => Err(format!("negative cmd_log seq {v} for {world_id}")),
        }
    }

    fn query_cmd_log(
        &self,
        sql: &str,
        world_id: &str,
        quarter_bound: u64,
    ) -> Result<Vec<(u64, u64, Vec<u8>)>, String> {
        let bound_i64 = i64::try_from(quarter_bound)
            .map_err(|_| "quarter_bound exceeds i64::MAX".to_string())?;
        let min_seq: Option<i64> = self
            .conn
            .query_row(
                "SELECT MIN(seq) FROM v3_cmd_log WHERE world_id=?1",
                params![world_id],
                |r| r.get(0),
            )
            .map_err(|e| format!("query min cmd_seq: {e}"))?;
        if let Some(first_seq) = min_seq
            && first_seq != 1
        {
            return Err(format!(
                "corrupted cmd_log {world_id}: missing leading seq=1 (first seq is {first_seq})"
            ));
        }
        let mut stmt = self
            .conn
            .prepare(sql)
            .map_err(|e| format!("prepare cmd_log query: {e}"))?;
        let rows = stmt
            .query_map(params![world_id, bound_i64], |r| {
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
        let mut prev_seq: Option<u64> = None;
        for entry in rows {
            let (seq, q, expected_sha, raw_len, payload) =
                entry.map_err(|e| format!("row cmd_log: {e}"))?;
            if seq < 0 || q < 0 || raw_len < 0 {
                return Err(format!(
                    "corrupted cmd_log {world_id}#seq{seq}: negative seq/quarter/length"
                ));
            }
            let seq_u = seq as u64;
            let q_u = q as u64;
            if let Some(prev) = prev_seq {
                if seq_u != prev.saturating_add(1) {
                    return Err(format!(
                        "corrupted cmd_log {world_id}: non-contiguous seq {prev} -> {seq_u}"
                    ));
                }
            } else if quarter_bound == 0 && seq_u != 1 {
                return Err(format!(
                    "corrupted cmd_log {world_id}: expected first seq=1 at q0, got {seq_u}"
                ));
            }
            if payload.len() != raw_len as usize {
                return Err(format!("cmd_log {world_id}#seq{seq_u} length mismatch"));
            }
            let computed = cmd_log_digest(world_id, seq_u, q_u, &payload);
            if computed != expected_sha {
                return Err(format!(
                    "corrupted cmd_log {world_id}#seq{seq_u}: domain-separated sha256 mismatch"
                ));
            }
            prev_seq = Some(seq_u);
            out.push((seq_u, q_u, payload));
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

    #[test]
    fn save_v3_hardening_schema_domain_sha_checks_seq_gaps_fork_and_prune() {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-save-v3-harden-{stamp}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("save_v3.sqlite");
        {
            let mut vault = SaveVaultV3::open(&db_path).expect("open");
            // 1. schema_minor persisted.
            assert_eq!(vault.schema_version().unwrap(), (3, 1));

            // 2. Non-contiguous seq gap rejected on append.
            vault.append_cmd_log("w4", 1, 5, b"c1").unwrap();
            vault.append_cmd_log("w4", 2, 6, b"c2").unwrap();
            vault.append_cmd_log("w4", 3, 6, b"c3").unwrap();
            assert!(vault.append_cmd_log("w4", 10, 7, b"gap").is_err());
            // Same seq/payload with DIFFERENT quarter must be rejected!
            assert!(vault.append_cmd_log("w4", 1, 999, b"c1").is_err());

            // 3. prune_unpinned protects head_quarter and its supporting checkpoint.
            vault.save_checkpoint("w4", 400, b"cp-400").unwrap();
            vault.record_head_quarter("w4", 500).unwrap();
            let deleted = vault.prune_unpinned("w4", 800).unwrap();
            assert_eq!(deleted, 0);
            assert_eq!(vault.load_latest("w4").unwrap().checkpoint_quarter, 400);

            // 4. CheckpointSaveOutcome distinguishes Conflict cleanly.
            let outcome = vault.save_checkpoint_outcome("w4", 400, b"other").unwrap();
            assert!(matches!(outcome, CheckpointSaveOutcome::Conflict { .. }));

            // 5. fork_timeline refuses target world_id with existing cmd_log rows.
            vault.append_cmd_log("w4-dirty", 1, 900, b"stale").unwrap();
            assert!(vault.fork_timeline("w4", 400, "w4-dirty", "fork").is_err());
            // Clean target succeeds.
            vault.fork_timeline("w4", 400, "w4-clean", "fork").unwrap();
            assert!(
                vault
                    .load_cmd_log_from_quarter("w4-clean", 0)
                    .unwrap()
                    .is_empty()
            );
        }

        // 6. SQLite CHECK rejects negative quarter / seq.
        let raw_conn = Connection::open(&db_path).unwrap();
        assert!(
            raw_conn
                .execute(
                    "INSERT INTO v3_cmd_log (world_id, seq, quarter, sha256, raw_len, payload)
                     VALUES ('w4', 4, -1, ?1, 2, X'6162')",
                    params!["0".repeat(64)],
                )
                .is_err()
        );
        assert!(
            raw_conn
                .execute(
                    "INSERT INTO v3_cmd_log (world_id, seq, quarter, sha256, raw_len, payload)
                     VALUES ('w4', -1, 1, ?1, 2, X'6162')",
                    params!["0".repeat(64)],
                )
                .is_err()
        );

        // 7. Domain-separated SHA-256 catches quarter tamper even when payload is untouched.
        raw_conn
            .execute(
                "UPDATE v3_cmd_log SET quarter=0 WHERE world_id='w4' AND seq=2",
                [],
            )
            .unwrap();
        drop(raw_conn);
        let vault = SaveVaultV3::open(&db_path).expect("reopen");
        assert!(vault.load_cmd_log_from_quarter("w4", 0).is_err());

        // 8. Deleting middle seq creates gap -> rejected on load.
        let raw_conn = Connection::open(&db_path).unwrap();
        raw_conn
            .execute(
                "UPDATE v3_cmd_log SET quarter=6 WHERE world_id='w4' AND seq=2",
                [],
            )
            .unwrap();
        raw_conn
            .execute("DELETE FROM v3_cmd_log WHERE world_id='w4' AND seq=2", [])
            .unwrap();
        drop(raw_conn);
        let vault = SaveVaultV3::open(&db_path).expect("reopen");
        assert!(vault.load_cmd_log_from_quarter("w4", 5).is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn save_v3_iteration3_fork_dirty_tables_leading_seq_inspect_raw_len_and_atomic_head() {
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("htm-save-v3-iter3-{stamp}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("save_v3.sqlite");
        {
            let mut vault = SaveVaultV3::open(&db_path).expect("open");
            vault.save_checkpoint("src", 400, b"source-cp").unwrap();

            // 1. fork_timeline rejects target with existing v3_checkpoints (0 cmd_log).
            vault
                .save_checkpoint("dirty-cp", 900, b"existing-cp")
                .unwrap();
            let err_cp = vault
                .fork_timeline("src", 400, "dirty-cp", "fork")
                .unwrap_err();
            assert!(
                err_cp.contains("v3_meta") || err_cp.contains("v3_checkpoints"),
                "unexpected error: {err_cp}"
            );

            // 2. fork_timeline rejects target with ONLY v3_meta row.
            vault.record_head_quarter("dirty-meta", 10).unwrap();
            assert!(
                vault
                    .fork_timeline("src", 400, "dirty-meta", "fork")
                    .unwrap_err()
                    .contains("v3_meta")
            );

            // 3. fork_timeline rejects target with ONLY v3_checkpoints row (no v3_meta).
            vault
                .conn
                .execute(
                    "INSERT INTO v3_checkpoints (world_id, quarter, sha256, raw_len, payload)
                     VALUES ('dirty-only-cp', 900, ?1, 2, X'6162')",
                    params!["0".repeat(64)],
                )
                .unwrap();
            assert!(
                vault
                    .fork_timeline("src", 400, "dirty-only-cp", "fork")
                    .unwrap_err()
                    .contains("v3_checkpoints")
            );

            // 4. fork_timeline rejects target with v3_pinned_refs row.
            vault
                .conn
                .execute(
                    "INSERT INTO v3_pinned_refs (world_id, quarter, label)
                     VALUES ('dirty-only-cp', 900, 'pin')",
                    [],
                )
                .unwrap();
            assert!(
                vault
                    .fork_timeline("src", 400, "dirty-only-cp", "fork")
                    .is_err()
            );

            // 5. append_cmd_log_and_head is atomic: failure on seq gap leaves head_quarter unchanged.
            vault
                .append_cmd_log_and_head("atom", 1, 5, 5, b"c1")
                .unwrap();
            vault
                .append_cmd_log_and_head("atom", 2, 6, 6, b"c2")
                .unwrap();
            vault
                .append_cmd_log_and_head("atom", 3, 7, 7, b"c3")
                .unwrap();
            assert!(
                vault
                    .append_cmd_log_and_head("atom", 9, 99, 99, b"gap")
                    .is_err()
            );
            let head_after_fail: i64 = vault
                .conn
                .query_row(
                    "SELECT head_quarter FROM v3_meta WHERE world_id='atom'",
                    [],
                    |r| r.get(0),
                )
                .unwrap();
            assert_eq!(head_after_fail, 7);
            assert!(vault.has_checkpoint("src").unwrap());
            assert!(!vault.has_checkpoint("atom").unwrap());
        }

        // 6. Deleting leading row seq=1 MUST fail load_cmd_log_from_quarter(0), (5), and since(0).
        let raw_conn = Connection::open(&db_path).unwrap();
        raw_conn
            .execute("DELETE FROM v3_cmd_log WHERE world_id='atom' AND seq=1", [])
            .unwrap();
        // 7. Tampering raw_len + 1 on v3_checkpoints MUST fail inspect_full as well as load_at.
        raw_conn
            .execute(
                "UPDATE v3_checkpoints SET raw_len = raw_len + 1 WHERE world_id='src' AND quarter=400",
                [],
            )
            .unwrap();
        drop(raw_conn);

        let vault = SaveVaultV3::open(&db_path).expect("reopen");
        assert!(vault.load_cmd_log_from_quarter("atom", 0).is_err());
        assert!(vault.load_cmd_log_from_quarter("atom", 6).is_err());
        assert!(vault.load_cmd_log_since("atom", 0).is_err());
        assert!(vault.load_at("src", 400).is_err());
        assert!(vault.inspect_full("src").is_err());

        let _ = std::fs::remove_dir_all(&dir);
    }
}
