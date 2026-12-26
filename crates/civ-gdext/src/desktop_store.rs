//! Only plain data and native worker handles cross this boundary. Never hold a Godot value here.
use civ_core::{
    recording::RecordedWorld,
    worker::{Reply, Ticket, Worker},
};
use civ_storage::{
    location,
    vault::{Kind, Vault},
};
use serde_json::{Value, json};
use std::{
    env,
    error::Error,
    thread::{self, JoinHandle},
};
type Output = (Value, Option<Worker>);
pub type Task = JoinHandle<Result<Output, String>>;

pub enum Request {
    List,
    Load,
    Save(Ticket, Option<u64>),
}

pub fn launch(slot: i64, request: Request) -> std::io::Result<Task> {
    thread::Builder::new()
        .name("htm-desk-io".into())
        .spawn(move || perform(slot, request).map_err(|e| e.to_string()))
}

fn perform(slot: i64, request: Request) -> Result<Output, Box<dyn Error>> {
    let root = location::user_dir(env::current_exe()?.parent().ok_or("executable path")?)?
        .join("desktop-v2");
    let path = |n: i64| root.join(format!("slot-{n}"));
    let open = |n| Vault::open(&path(n), RecordedWorld::verify);
    if matches!(request, Request::List) {
        let mut list = Vec::new();
        for n in 1..=3 {
            let info = (|| -> Result<Value, Box<dyn Error>> {
                let db = path(n).join("vault.sqlite");
                if !path(n).try_exists()? {
                    return Ok(Value::Null);
                }
                if !db.try_exists()? {
                    return Err("missing database".into());
                }
                let v = open(n)?;
                Ok(match v.list()?.iter().find(|row| row.0 == "1") {
                    Some((_, g, t)) => json!({"generation":g.to_string(),"tick":t}),
                    None => Value::Null,
                })
            })()
            .unwrap_or_else(|e| json!({"error":e.to_string()}));
            list.push(info);
        }
        return Ok((json!({"kind":"LIST","slots":list}), None));
    }
    if !(1..=3).contains(&slot) {
        return Err("invalid desktop slot".into());
    }
    let dir = path(slot);
    if dir.try_exists()? && !dir.join("vault.sqlite").try_exists()? {
        return Err("missing database".into());
    }
    match request {
        Request::Save(ticket, expected) => {
            let Reply::Frozen(w) = ticket.recv()?? else {
                return Err("no live checkpoint".into());
            };
            let save = RecordedWorld::from_view(&w)?.capture()?;
            let mut v = open(slot)?;
            if v.active(1)? != expected {
                return Err("slot changed; reload or select empty slot".into());
            }
            let g = v.save(&save, Kind::Manual, expected)?;
            Ok((
                json!({"kind":"SAVED","tick":w.tick(),"generation":g.to_string(),"slot":slot,"hash":save["snapshot"]["hashes"]["H_snapshot"]}),
                None,
            ))
        }
        Request::Load => {
            if !dir.try_exists()? {
                return Err("empty slot".into());
            }
            let v = open(slot)?;
            let g = v.active(1)?.ok_or("no committed generation")?;
            let body = v.read(1, g)?;
            let w = RecordedWorld::restore(&body)?;
            if RecordedWorld::from_view(w.world())?.capture()? != body {
                return Err("this save requires the vault CLI".into());
            }
            let last = w
                .world()
                .command_events()
                .iter()
                .map(|e| e.command.command_id)
                .max()
                .unwrap_or(0);
            if last >= i64::MAX as u64 {
                return Err("command ID exceeds visual counter range".into());
            }
            let out = json!({"kind":"LOADED","tick":w.world().tick(),"slot":slot,"generation":g.to_string(),"command_id":last.to_string(),"hash":body["snapshot"]["hashes"]["H_snapshot"]});
            Ok((out, Some(Worker::spawn_observed(w.world().clone(), 64)?)))
        }
        Request::List => unreachable!(),
    }
}
