//! Single writer. Publish and verify an immutable file first; visibility is the committed DB pointer.
use crate::{
    Result,
    frame::{self, Decoded},
    location::{check_space, directory, plain, publish},
};
use civ_protocol::{
    Checked,
    numeric::{canonical, sha256},
};
use rusqlite::{Connection as Db, OptionalExtension, TransactionBehavior, params};
use serde_json::{Value as V, json};
use std::{
    fs::{self, File, OpenOptions},
    io::{Read, Write},
    path::{Path, PathBuf},
};

#[derive(Debug, Copy, Clone, PartialEq, Eq)]
pub enum Kind {
    Manual,
    Auto,
    Recovery,
    Migration,
    Fork,
}
#[derive(Debug, Copy, Clone, PartialEq, Eq)]
pub enum Phase {
    SpaceCheck,
    HalfWritten,
    Flushed,
    Published,
    IndexWritten,
    BeforeCommit,
    Committed,
}
pub type Verify = fn(&V) -> Checked<()>;
pub struct Vault {
    db: Db,
    root: PathBuf,
    verify: Verify,
    _guard: File,
}

fn text<'a>(v: &'a V, k: &str) -> Result<&'a str> {
    v[k].as_str()
        .ok_or_else(|| format!("expected string {k}").into())
}
fn hashes(v: &V) -> String {
    canonical(
        &json!({"science":v["snapshot"]["hashes"],"H_commands":v["H_commands"],"H_history":v["H_history"],"H_mods":v["H_mods"],"registry":v["registry_sha256"]}),
    )
}
fn index(db: &Db, id: &str, body: &V, insert: bool) -> Result<()> {
    let rows = body["history"]["rows"].as_array().ok_or("invalid rows")?;
    let tick = body["tick"].as_u64().ok_or("tick")?;
    let mut put = db.prepare_cached(
        "INSERT INTO history VALUES(?1,?2,?3,?4,?5,?6,?7) ON CONFLICT(id,q) DO NOTHING",
    )?;
    let mut has=db.prepare_cached("SELECT 1 FROM history WHERE id=?1 AND q=?2 AND season=?3 AND population=?4 AND grain_g=?5 AND h_snapshot=?6 AND h_row=?7")?;
    for row in rows {
        let q = row["quarter"].as_u64().ok_or("quarter")?;
        let pop = text(&row["row"], "total_pop")?.parse::<i64>()?;
        let grain = text(&row["row"], "total_grain_g")?.parse::<i64>()?;
        let h = sha256(canonical(row));
        let values = params![id, q, q % 4, pop, grain, text(row, "H_snapshot")?, h];
        if insert {
            put.execute(values)?;
        }
        if !has.exists(values)? {
            return Err(format!("history mismatch at {q}").into());
        }
    }
    let count: usize = db.query_row(
        "SELECT COUNT(*) FROM history WHERE id=?1 AND q<?2",
        params![id, tick],
        |r| r.get(0),
    )?;
    if rows.len() != count {
        return Err("quarter index count mismatch".into());
    }
    Ok(())
}
fn limited(p: &Path, max: u64) -> Result<Vec<u8>> {
    plain(p)?;
    let f = File::open(p)?;
    if !f.metadata()?.is_file() || f.metadata()?.len() > max {
        return Err("invalid file or oversized input".into());
    }
    let mut v = Vec::new();
    f.take(max + 1).read_to_end(&mut v)?;
    if v.len() as u64 > max {
        return Err("size limit".into());
    }
    Ok(v)
}
fn dbcheck(db: &Db) -> Result<()> {
    if db.query_row("PRAGMA quick_check", [], |r| r.get::<_, String>(0))? != "ok"
        || db.prepare("PRAGMA foreign_key_check")?.exists([])?
    {
        return Err("invalid SQLite index".into());
    }
    Ok(())
}
impl Vault {
    pub fn open(root: &Path, verify: Verify) -> Result<Self> {
        directory(root)?;
        let root = root.canonicalize()?;
        let path = root.join("vault.sqlite");
        for f in [
            "writer.lock",
            "vault.sqlite",
            "vault.sqlite-wal",
            "vault.sqlite-shm",
            "vault.sqlite-journal",
        ] {
            plain(&root.join(f))?
        }
        let guard = OpenOptions::new()
            .create(true)
            .truncate(false)
            .write(true)
            .read(true)
            .open(root.join("writer.lock"))?;
        guard.try_lock()?;
        let fresh = !path.try_exists()?;
        let db = Db::open(path)?;
        if !fresh && db.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? != 2 {
            return Err("unrecognized database; restore to new directory".into());
        }
        db.execute_batch("PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=5000; PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA wal_autocheckpoint=1000;")?;
        for (key, expected) in [
            ("journal_mode", "wal"),
            ("foreign_keys", "1"),
            ("synchronous", "2"),
            ("busy_timeout", "5000"),
        ] {
            let value: String = db
                .query_row(
                    &format!("SELECT CAST({key} AS TEXT) FROM pragma_{key}"),
                    [],
                    |r| r.get(0),
                )
                .or_else(|_| {
                    db.query_row(&format!("PRAGMA {key}"), [], |r| {
                        Ok(r.get::<_, i64>(0)?.to_string())
                    })
                })?;
            if value != expected {
                return Err(format!("SQLite {key} not active").into());
            }
        }
        if fresh {
            db.execute_batch("BEGIN IMMEDIATE")?;
            db.execute_batch(include_str!("schema.sql"))?;
            db.execute_batch("COMMIT")?;
        }
        dbcheck(&db)?;
        Ok(Self {
            db,
            root,
            verify,
            _guard: guard,
        })
    }
    pub fn active(&self, id: u64) -> Result<Option<u64>> {
        Ok(self
            .db
            .query_row(
                "SELECT active FROM worlds WHERE id=?",
                [id.to_string()],
                |r| r.get(0),
            )
            .optional()?)
    }
    pub fn list(&self) -> Result<Vec<(String, u64, u64)>> {
        let mut st = self
            .db
            .prepare("SELECT id,active,tick FROM worlds ORDER BY length(id),id")?;
        Ok(st
            .query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?
            .collect::<rusqlite::Result<_>>()?)
    }
    pub fn path(&self, id: u64, g: u64) -> PathBuf {
        self.root
            .join(format!("world-{id}"))
            .join(format!("{g:020}.ctmsnap"))
    }
    pub fn read(&self, id: u64, g: u64) -> Result<V> {
        let s = id.to_string();
        let (file_hash,tick):(String,u64)=self.db.query_row("SELECT h_file,tick FROM generations WHERE id=?1 AND g=?2 AND NOT EXISTS(SELECT 1 FROM retired WHERE id=?1 AND g=?2)",params![s,g],|r|Ok((r.get(0)?,r.get(1)?)))?;
        let Decoded {
            body,
            generation,
            h_save,
            size,
        } = frame::decode(&limited(&self.path(id, g), frame::FILE_CAP)?, &file_hash)?;
        let v = &body;
        if generation!=g || text(v,"world_id")?!=s || v["tick"]!=tick || !self.db.prepare("SELECT 1 FROM generations WHERE id=? AND g=? AND size=? AND h_save=? AND hashes=? AND commands=? AND events=? AND mods=? AND seed=? AND parent IS ? AND completeness=?")?.exists(
            params![s,g,size,h_save,hashes(v),canonical(&v["commands"]),canonical(&v["history"]["events"]),canonical(&v["mods"]),text(v,"seed")?,v["parent_world_id"].as_str(),text(&v["history"],"status")?])? {
            return Err("file / generation index mismatch".into())
        }
        if self.active(id)? == Some(g) {
            let valid=self.db.prepare("SELECT 1 FROM worlds WHERE id=? AND active=? AND tick=? AND active=(SELECT MAX(g) FROM generations WHERE id=?) AND NOT EXISTS(SELECT 1 FROM history WHERE id=? AND q>=?)")?.exists(params![s,g,tick,s,s,tick])?;
            if !valid {
                return Err("stale active generation".into());
            }
        }
        index(&self.db, &s, v, false)?;
        (self.verify)(v)?;
        Ok(body)
    }
    pub fn candidates(&self, id: u64) -> Result<Vec<(u64, Option<String>)>> {
        let mut st=self.db.prepare("SELECT g FROM generations WHERE id=?1 AND NOT EXISTS (SELECT 1 FROM retired WHERE retired.id=generations.id AND retired.g=generations.g) ORDER BY g DESC")?;
        let mut results = vec![];
        for g in st.query_map([id.to_string()], |r| r.get::<_, u64>(0))? {
            let g = g?;
            results.push((g, self.read(id, g).err().map(|e| e.to_string())));
        }
        Ok(results)
    }
    pub fn save(&mut self, v: &V, kind: Kind, expected: Option<u64>) -> Result<u64> {
        self.save_checked(v, kind, expected, |_| Ok(()))
    }
    /// The callback supports clean cancellation before COMMIT and crash-injection tests.
    /// On an error at Committed always reread active before retrying.
    pub fn save_checked(
        &mut self,
        v: &V,
        kind: Kind,
        expected: Option<u64>,
        mut hook: impl FnMut(Phase) -> std::io::Result<()>,
    ) -> Result<u64> {
        (self.verify)(v)?;
        let s = text(v, "world_id")?;
        let id = s.parse::<u64>()?;
        let tick = v["tick"].as_u64().ok_or("tick")?;
        let active = self.active(id)?;
        if let Some(current) = active {
            let prev = self.read(id, current)?;
            if prev == *v {
                return Ok(current);
            }
            let old = prev["history"]["events"].as_array().ok_or("old events")?;
            if prev["tick"].as_u64().ok_or("previous tick")? > tick
                || prev["seed"] != v["seed"]
                || prev["migration"] != v["migration"]
                || prev["origin_world_id"] != v["origin_world_id"]
                || !v["history"]["events"]
                    .as_array()
                    .ok_or("new events")?
                    .starts_with(old)
            {
                return Err("divergence requires an explicit branch".into());
            }
        }
        if active != expected {
            return Err("generation conflict".into());
        }
        let mut g = active.unwrap_or(0) + 1;
        let dir = self.root.join(format!("world-{id}"));
        directory(&dir)?;
        // The monotone high water mark includes both crash-orphans and pending files.
        for entry in fs::read_dir(&dir)? {
            let name = entry?.file_name();
            if let Some((n, suffix)) = name.to_string_lossy().split_once('.')
                && n.len() == 20
                && matches!(suffix, "tmp" | "ctmsnap")
            {
                let n = n.parse::<u64>()?;
                g = g.max(n.checked_add(1).ok_or("generation overflow")?);
            }
        }
        let dest = self.path(id, g);
        let tmp = dest.with_extension("tmp");
        let bytes = frame::encode(v, g)?;
        let file_hash = sha256(&bytes);
        let dbsize = self.root.join("vault.sqlite").metadata()?.len();
        hook(Phase::SpaceCheck)?;
        check_space(
            &dir,
            (bytes.len() as u64)
                .saturating_mul(3)
                .saturating_add(dbsize)
                .saturating_add(1024 * 1024),
        )?;
        let mut f = File::create_new(&tmp)?;
        let half = bytes.len() / 2;
        f.write_all(&bytes[..half])?;
        hook(Phase::HalfWritten)?;
        f.write_all(&bytes[half..])?;
        f.sync_all()?;
        drop(f);
        hook(Phase::Flushed)?;
        let decoded = frame::decode(&limited(&tmp, frame::FILE_CAP)?, &file_hash)?;
        if decoded.body != *v || decoded.generation != g {
            return Err("on-disk payload mismatch".into());
        }
        publish(&tmp, &dest)?;
        #[cfg(unix)]
        File::open(&self.root)?.sync_all()?;
        hook(Phase::Published)?;
        let tx = self
            .db
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        let prior: Option<u64> = tx
            .query_row("SELECT active FROM worlds WHERE id=?", [s], |r| r.get(0))
            .optional()?;
        if prior != expected {
            return Err("concurrent generation".into());
        }
        tx.execute(
            "INSERT INTO generations VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
            params![
                s,
                g,
                tick,
                format!("{kind:?}").to_lowercase(),
                decoded.size,
                decoded.h_save,
                file_hash,
                hashes(v),
                canonical(&v["commands"]),
                canonical(&v["history"]["events"]),
                canonical(&v["mods"]),
                text(v, "seed")?,
                v["parent_world_id"].as_str(),
                text(&v["history"], "status")?
            ],
        )?;
        index(&tx, s, v, true)?;
        hook(Phase::IndexWritten)?;
        tx.execute("INSERT INTO worlds VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET active=excluded.active,tick=excluded.tick",params![s,g,tick])?;
        hook(Phase::BeforeCommit)?;
        tx.commit()?;
        if let Err(e) = hook(Phase::Committed) {
            return Err(format!("generation {g} already committed; re-read active: {e}").into());
        }
        Ok(g)
    }
    /// Only generated auto-saves can retire. Manual snapshots and checkpoints stay pinned.
    /// Every branch is self-contained. Retirement commits before file deletion.
    pub fn collect_autosaves(&mut self, id: u64) -> Result<usize> {
        let key = id.to_string();
        let active = self.active(id)?.ok_or("world missing")?;
        self.read(id, active)?;
        let mut good = 0;
        let mut removable = vec![];
        for (g, error) in self.candidates(id)? {
            if error.is_some() {
                continue;
            }
            good += 1;
            if good>3 && self.db.prepare("SELECT 1 FROM generations WHERE id=? AND g=? AND kind='auto' AND tick%400<>0")?.exists(params![key,g])?{
                removable.push(g);
            }
        }
        let tx = self
            .db
            .transaction_with_behavior(TransactionBehavior::Immediate)?;
        for g in removable {
            tx.execute("INSERT INTO retired VALUES(?,?)", params![key, g])?;
        }
        tx.commit()?;
        let mut count = 0;
        let mut q = self
            .db
            .prepare("SELECT g,h_file FROM retired JOIN generations USING(id,g) WHERE id=?")?;
        for rec in q.query_map([key], |r| Ok((r.get::<_, u64>(0)?, r.get::<_, String>(1)?)))? {
            let (g, h) = rec?;
            let p = self.path(id, g);
            if g != active && p.try_exists()? && sha256(limited(&p, frame::FILE_CAP)?) == h {
                fs::remove_file(p)?;
                count += 1;
            }
        }
        Ok(count)
    }
    pub fn backup(&self, destination: &Path) -> Result<()> {
        directory(destination)?;
        let dst = destination.join("vault.sqlite");
        if fs::read_dir(destination)?.next().is_some() {
            return Err("backup requires an empty directory".into());
        }
        for (id, _, _) in self.list()? {
            let id = id.parse::<u64>()?;
            for (g, error) in self.candidates(id)? {
                if let Some(reason) = error {
                    return Err(reason.into());
                }
                let folder = destination.join(format!("world-{id}"));
                directory(&folder)?;
                let p = self.path(id, g);
                let mut f = File::create_new(folder.join(p.file_name().ok_or("filename")?))?;
                std::io::copy(&mut File::open(p)?, &mut f)?;
                f.sync_all()?;
            }
        }
        self.db.backup("main", &dst, None)?;
        let copy = Self::open(destination, self.verify)?;
        for (id, _, _) in copy.list()? {
            if copy.candidates(id.parse()?)?.iter().any(|r| r.1.is_some()) {
                return Err("invalid backup".into());
            }
        }
        Ok(())
    }
    pub fn preserve_v1(&self, source: &Path) -> Result<Vec<u8>> {
        let raw = limited(source, 4 * 1024 * 1024)?;
        let dir = self.root.join("legacy");
        directory(&dir)?;
        let p = dir.join(format!("{}.save-v1", sha256(&raw)));
        plain(&p)?;
        if !p.try_exists()? {
            let mut f = File::create_new(&p)?;
            f.write_all(&raw)?;
            f.sync_all()?;
            let mut perm = f.metadata()?.permissions();
            perm.set_readonly(true);
            f.set_permissions(perm)?;
        }
        if limited(&p, 4 * 1024 * 1024)? != raw {
            return Err("legacy backup mismatch".into());
        }
        Ok(raw)
    }
}
