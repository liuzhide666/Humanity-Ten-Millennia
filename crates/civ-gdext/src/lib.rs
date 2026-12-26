use civ_core::simulation::run_branch_controlled;
use civ_protocol::Checked;
use civ_protocol::workload::Workload;
use godot::prelude::*;
use serde_json::json;
use std::sync::{
    Arc,
    atomic::{AtomicBool, AtomicU64, Ordering},
};
use std::thread::JoinHandle;

mod desktop_store;
mod world_bridge;

struct Job {
    tick: Arc<AtomicU64>,
    cancelled: Arc<AtomicBool>,
    task: JoinHandle<Checked<String>>,
}

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct HtmScience {
    job: Option<Job>,
}

impl Drop for HtmScience {
    fn drop(&mut self) {
        if let Some(job) = &self.job {
            job.cancelled.store(true, Ordering::Relaxed);
        }
    }
}

#[godot_api]
impl HtmScience {
    #[func]
    fn start(&mut self, workload: PackedByteArray) -> bool {
        if self.job.is_some() || workload.len() > 32 * 1024 * 1024 {
            return false;
        }
        let input = workload.to_vec();
        let tick = Arc::new(AtomicU64::new(0));
        let cancelled = Arc::new(AtomicBool::new(false));
        let stage = Arc::clone(&tick);
        let cancel = Arc::clone(&cancelled);
        let task = std::thread::Builder::new().name("htm-quarter-simulation".into()).spawn(move || {
            // Only native bytes and synchronization flags cross into this thread.
            let work = Workload::parse(&input)?;
            let finished = run_branch_controlled(&work, 0, work.quarters(), false, None, |q| {
                stage.store(q, Ordering::Release);
                !cancel.load(Ordering::Relaxed)
            })?;
            let last_row = finished.last_row.clone();
            let snapshot = finished.snapshot()?;
            let regions: Vec<_> = snapshot.state.settlements.iter().map(|s| json!({"id":s.settlement_id,"name":s.name,
                "population":s.population(),"grain_g":s.grain_stock_g,"climate":s.climate_w})).collect();
            Ok(json!({"case":work.case(),"tick":snapshot.state.quarter_index,"population":regions.iter().map(|s| s["population"].as_i64().unwrap()).sum::<i64>(),
                "settlements":regions.len(),"hash":snapshot.hashes.snapshot,"ledger":last_row,"regions":regions}).to_string())
        });
        match task {
            Ok(task) => {
                self.job = Some(Job {
                    tick,
                    cancelled,
                    task,
                });
                true
            }
            Err(error) => {
                godot_error!("Cannot start the native quarterly thread: {error}");
                false
            }
        }
    }

    #[func]
    fn quarter(&self) -> i64 {
        self.job
            .as_ref()
            .map_or(0, |job| job.tick.load(Ordering::Acquire) as i64)
    }

    #[func]
    fn poll(&mut self) -> GString {
        if !self.job.as_ref().is_some_and(|job| job.task.is_finished()) {
            return GString::new();
        }
        let job = self.job.take().expect("finished job exists");
        // is_finished guarantees this join does not hold the main thread through simulation.
        let result = job.task.join();
        match result {
            Ok(Ok(output)) => GString::from(&output),
            Ok(Err(error)) => GString::from(&json!({"error":error}).to_string()),
            Err(_) => GString::from("{\"error\":\"quarterly worker panicked\"}"),
        }
    }

    #[func]
    fn cancel(&self) {
        if let Some(job) = &self.job {
            job.cancelled.store(true, Ordering::Relaxed);
        }
    }
}

struct Extension;

// Godot only calls this thin registered wrapper on its scene thread.
#[gdextension]
unsafe impl ExtensionLibrary for Extension {}
