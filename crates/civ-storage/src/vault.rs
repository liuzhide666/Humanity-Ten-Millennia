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
fn immediate(db: &Db) -> Result<rusqlite::Transaction<'_>> {
    Ok(rusqlite::Transaction::new_unchecked(
        db,
        TransactionBehavior::Immediate,
    )?)
}
fn seal(p: &Path) -> Result<()> {
    let f = File::open(p)?;
    let mut mode = f.metadata()?.permissions();
    mode.set_readonly(true);
    fs::set_permissions(p, mode)?;
    Ok(())
}
#[cfg(unix)]
fn flush_dir(p: &Path) -> Result<()> {
    File::open(p)?.sync_all()?;
    Ok(())
}
#[cfg(not(unix))]
fn flush_dir(_: &Path) -> Result<()> {
    Ok(())
}

// Copy all live generations, including damaged bytes. Never hard-link the recovery copy.
fn before_upgrade(db: &Db, root: &Path) -> Result<()> {
    dbcheck(db)?;
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)?
        .as_nanos();
    let backup = root.join(format!("before-index3-{stamp}"));
    fs::create_dir(&backup)?;
    let dst = backup.join("vault.sqlite");
    db.backup("main", &dst, None)?;
    {
        let check = Db::open(&dst)?;
        dbcheck(&check)?;
        check.execute_batch("PRAGMA journal_mode=DELETE;")?;
    }
    File::options().write(true).open(&dst)?.sync_all()?;
    seal(&dst)?;
    let mut stmt=db.prepare("SELECT id,g FROM generations x WHERE NOT EXISTS(SELECT 1 FROM retired r WHERE r.id=x.id AND r.g=x.g)")?;
    for pair in stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, u64>(1)?)))? {
        let (s, g) = pair?;
        let id = s.parse::<u64>()?;
        if id.to_string() != s {
            return Err("noncanonical world".into());
        }
        let folder = format!("world-{id}");
        let file = format!("{g:020}.ctmsnap");
        let src = root.join(&folder).join(&file);
        plain(&src)?;
        if !src.try_exists()? {
            continue;
        }
        let bytes = limited(&src, frame::FILE_CAP)?;
        let target = backup.join(folder);
        directory(&target)?;
        let path = target.join(file);
        let mut writer = File::create_new(&path)?;
        writer.write_all(&bytes)?;
        writer.sync_all()?;
        drop(writer);
        if limited(&path, frame::FILE_CAP)? != bytes {
            return Err("backup mismatch".into());
        }
        seal(&path)?;
        flush_dir(&target)?;
    }
    let done = backup.join("COPY_COMPLETE");
    File::create_new(&done)?.sync_all()?;
    seal(&done)?;
    flush_dir(&backup)?;
    flush_dir(root)
}

fn pin(tx: &Db, id: &str, g: u64, label: &str) -> Result<()> {
    if label.trim().is_empty() || label.chars().count() > 128 || label.chars().any(char::is_control)
    {
        return Err("invalid pin label".into());
    }
    let args = params![id, g, label];
    tx.execute(
        "INSERT INTO pinned_refs VALUES(?,?,?) ON CONFLICT(id,g,label) DO NOTHING",
        args,
    )?;
    if !tx
        .prepare("SELECT 1 FROM pinned_refs WHERE id=? AND g=? AND label=?")?
        .exists(args)?
    {
        return Err("pin did not persist".into());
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
        let revision = db.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))?;
        if !fresh && !matches!(revision, 2 | 3) {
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
        if revision == 2 {
            before_upgrade(&db, &root)?;
        }
        if fresh || revision == 2 {
            let upgrade = immediate(&db)?;
            if fresh {
                upgrade.execute_batch(include_str!("schema.sql"))?;
            }
            upgrade.execute_batch(include_str!("retention.sql"))?;
            dbcheck(&upgrade)?;
            upgrade.commit()?;
        }
        dbcheck(&db)?;
        if db.query_row("SELECT count(*) FROM sqlite_schema WHERE type='trigger' AND name IN ('immutable_generation','protect_retirement','reject_late_pin','never_retire_active','forward_only','fixed_reference','no_implicit_unpin')",[],|r|r.get::<_,i64>(0))?!=7 {return Err("missing index guards".into());}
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
        hook: impl FnMut(Phase) -> std::io::Result<()>,
    ) -> Result<u64> {
        self.write(v, kind, expected, "manual", hook)
    }
    pub fn save_labeled(&mut self, v: &V, expected: Option<u64>, label: &str) -> Result<u64> {
        self.write(v, Kind::Manual, expected, label, |_| Ok(()))
    }
    fn write(
        &mut self,
        v: &V,
        kind: Kind,
        expected: Option<u64>,
        label: &str,
        mut hook: impl FnMut(Phase) -> std::io::Result<()>,
    ) -> Result<u64> {
        (self.verify)(v)?;
        let s = text(v, "world_id")?;
        let id = s.parse::<u64>()?;
        let tick = v["tick"].as_u64().ok_or("tick")?;
        let guard = immediate(&self.db)?;
        let active = self.active(id)?;
        if active != expected {
            return Err("generation conflict".into());
        }
        if let Some(current) = active {
            let prev = self.read(id, current)?;
            if prev == *v {
                if kind == Kind::Manual {
                    pin(&guard, s, current, label)?;
                }
                hook(Phase::BeforeCommit)?;
                guard.commit()?;
                hook(Phase::Committed)
                    .map_err(|e| format!("already committed; inspect pins: {e}"))?;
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
        guard.commit()?; // Fresh payload: check expected again after publishing the file.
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
        if kind == Kind::Manual {
            pin(&tx, s, g, label)?;
        }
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
    /// Protect the active generation *in addition* to three other verified ordinary autos.
    pub fn collect_autosaves(&mut self, id: u64) -> Result<usize> {
        self.collect_checked(id, || Ok(()))
    }
    pub fn collect_checked(
        &mut self,
        id: u64,
        after_retire: impl FnOnce() -> std::io::Result<()>,
    ) -> Result<usize> {
        let s = id.to_string();
        let tx = immediate(&self.db)?;
        let active = self.active(id)?.ok_or("world missing")?;
        let mut good = 0;
        let mut invalid_active = false;
        for (g, error) in self.candidates(id)? {
            if let Some(reason) = error {
                tx.execute(
                    "INSERT INTO retention_audit(id,g,event,detail) VALUES(?,?,'invalid',?)",
                    params![s, g, reason],
                )?;
                invalid_active |= g == active;
                continue;
            }
            if g!=active && tx.prepare("SELECT 1 FROM generations WHERE id=?1 AND g=?2 AND kind='auto' AND tick%400<>0 AND NOT EXISTS(SELECT 1 FROM pinned_refs WHERE id=?1 AND g=?2)")?.exists(params![s,g])? {
                good+=1;
                if good>3 && !invalid_active{
                    tx.execute("INSERT INTO retired VALUES(?,?)",params![s,g])?;
                    tx.execute("INSERT INTO retention_audit(id,g,event,detail) VALUES(?,?,'retired','ordinary overflow')",params![s,g])?;
                }
            }
        }
        tx.commit()?;
        if invalid_active {
            return Err("active invalid; inspect and recover to a new world".into());
        }
        after_retire()?;
        // Do not unlink an unverified legacy tombstone, an active, pinned or special generation.
        let tx = immediate(&self.db)?;
        let mut count = 0;
        let mut failed = false;
        let pending=tx.prepare("SELECT g,h_file FROM retired JOIN generations USING(id,g)
          WHERE id=?1 AND kind='auto' AND tick%400<>0 AND g<>(SELECT active FROM worlds WHERE id=?1)
          AND NOT EXISTS(SELECT 1 FROM pinned_refs p WHERE p.id=?1 AND p.g=retired.g)
          AND EXISTS(SELECT 1 FROM retention_audit a WHERE a.id=?1 AND a.g=retired.g AND a.event='retired')
          AND NOT EXISTS(SELECT 1 FROM retention_audit a WHERE a.id=?1 AND a.g=retired.g AND a.event='clean')")?
          .query_map([&s],|r|Ok((r.get::<_,u64>(0)?,r.get::<_,String>(1)?)))?.collect::<rusqlite::Result<Vec<_>>>()?;
        for (g, h) in pending {
            let p = self.path(id, g);
            let cleanup = (|| -> Result<&str> {
                plain(&p)?;
                if !p.try_exists()? {
                    return Ok("already absent");
                }
                if sha256(limited(&p, frame::FILE_CAP)?) != h {
                    return Err("H_file mismatch".into());
                }
                fs::remove_file(&p)?;
                flush_dir(p.parent().ok_or("folder")?)?;
                count += 1;
                Ok("removed")
            })();
            let (event, detail) = match cleanup {
                Ok(msg) => ("clean", msg.to_string()),
                Err(e) => {
                    failed = true;
                    ("retry", e.to_string())
                }
            };
            tx.execute(
                "INSERT INTO retention_audit(id,g,event,detail) VALUES(?,?,?,?)",
                params![s, g, event, detail],
            )?;
        }
        tx.commit()?;
        if failed {
            return Err("retirement committed; cleanup deferred, check retention_audit".into());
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
