//! Offline candidate console. Each invocation reacquires the lock and verifies an immutable generation.
use civ_core::recording::RecordedWorld;
use civ_protocol::{
    command::{CommandType, PlayerCommand, Preconditions, ReservePayload, Target},
    numeric::canonical,
};
use civ_storage::{
    location,
    vault::{Kind, Vault},
};
use serde_json::json;
use std::{env, fs::File, io::Write, path::PathBuf};
type R<T> = Result<T, Box<dyn std::error::Error>>;
fn main() -> R<()> {
    let mut a = env::args().skip(1);
    let root=match a.next().as_deref(){
    Some("@user")=>location::user_dir(env::current_exe()?.parent().ok_or("executable path")?)?,
    Some(dir)=>PathBuf::from(dir),
    None=>return Err("civ-vault ROOT|@user new|list|show|advance|run|save|reserve|cancel|fork|recover|migrate|export|backup|inspect".into())
 };
    let op = a.next().ok_or("operation required")?;
    let mut v = Vault::open(&root, RecordedWorld::verify)?;
    if op == "list" {
        println!("{}", json!(v.list()?));
        return Ok(());
    }
    if op == "backup" {
        v.backup(&PathBuf::from(a.next().ok_or("target missing")?))?;
        println!("backup verified");
        return Ok(());
    }
    let id: u64 = a.next().ok_or("world ID required")?.parse()?;
    if op == "inspect" {
        println!("{}", json!(v.candidates(id)?));
        return Ok(());
    }
    if op == "collect" {
        println!("{}", v.collect_autosaves(id)?);
        return Ok(());
    }
    let mut current = v.active(id)?;
    let mut kind = Kind::Manual;
    let mut w = match op.as_str() {
        "new" | "migrate" => {
            if current.is_some() {
                return Err("world already exists".into());
            }
            let arg = a.next().ok_or("seed or V1 file required")?;
            if op == "new" {
                RecordedWorld::new(id, arg.parse()?)?
            } else {
                kind = Kind::Migration;
                let raw = v.preserve_v1(&PathBuf::from(arg))?;
                RecordedWorld::migrate(id, &raw)?
            }
        }
        "recover" | "fork" => {
            let g = if op == "recover" {
                kind = Kind::Recovery;
                a.next().ok_or("verified generation required")?.parse()?
            } else {
                kind = Kind::Fork;
                current.ok_or("unknown parent")?
            };
            let child = a.next().ok_or("new world ID required")?.parse()?;
            if v.active(child)?.is_some() {
                return Err("branch ID in use".into());
            }
            current = None;
            RecordedWorld::restore(&v.read(id, g)?)?.fork(child)?
        }
        _ => RecordedWorld::restore(&v.read(id, current.ok_or("unknown world")?)?)?,
    };
    match op.as_str() {
        "advance" => w.advance(a.next().ok_or("quarters required")?.parse()?)?,
        "run" => {
            let mut left: u64 = a.next().ok_or("quarters required")?.parse()?;
            let cadence: u64 = a.next().ok_or("autosave interval required")?.parse()?;
            if cadence == 0 || left > 2000 - w.world().tick() {
                return Err("invalid autosave window".into());
            }
            while left > 0 {
                let n = left.min(cadence).min(400 - w.world().tick() % 400);
                w.advance(n)?;
                left -= n;
                let g = v.save(&w.capture()?, Kind::Auto, current)?;
                current = Some(g);
                println!("{}", json!({"auto_generation":g,"tick":w.world().tick()}));
                if g > 3 {
                    v.collect_autosaves(id)?;
                }
            }
        }
        "reserve" => {
            let cmd = PlayerCommand {
                world_id: id,
                command_id: a.next().ok_or("command ID")?.parse()?,
                command_type: CommandType::TogglePublicReserve,
                target: Target::World,
                submitted_quarter: w.world().tick(),
                effective_quarter: a.next().ok_or("effective quarter")?.parse()?,
                duration_quarters: a.next().ok_or("duration")?.parse()?,
                payload: ReservePayload {
                    enabled: a.next().ok_or("true or false")?.parse()?,
                },
                preconditions: Preconditions {
                    reserve_enabled: None,
                },
            };
            println!("{}", json!(w.submit(cmd)?))
        }
        "cancel" => println!(
            "{}",
            json!(w.cancel(a.next().ok_or("command ID")?.parse()?)?)
        ),
        "export" => {
            let path = PathBuf::from(a.next().ok_or("export path")?);
            let mut f = File::create_new(path)?;
            let x = w.capture()?;
            f.write_all(canonical(&json!({"world_id":x["world_id"],"history":x["history"],"commands":x["commands"],"H_history":x["H_history"],"H_commands":x["H_commands"]})).as_bytes())?;
            f.sync_all()?;
            return Ok(());
        }
        "new" | "migrate" | "fork" | "recover" | "show" | "save" => (),
        _ => return Err("unknown operation".into()),
    }
    let data = w.capture()?;
    let g = if matches!(op.as_str(), "show" | "run") {
        current.ok_or("unknown world")?
    } else {
        if op == "save"
            && let Some(label) = a.next()
        {
            v.save_labeled(&data, current, &label)?
        } else {
            v.save(&data, kind, current)?
        }
    };
    println!(
        "{}",
        json!({"world":data["world_id"],"parent":data["parent_world_id"],"generation":g,"tick":data["tick"],"population":w.world().state().settlements.iter().map(|s|s.population()).sum::<i64>(),"H_snapshot":data["snapshot"]["hashes"]["H_snapshot"],"H_history":data["H_history"],"H_commands":data["H_commands"]})
    );
    Ok(())
}
