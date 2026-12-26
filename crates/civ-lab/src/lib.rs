//! Deterministic scheduling for the approved benchmark branches.

pub mod millennia_audit;

use civ_core::simulation::{RunState, run_branch};
use civ_protocol::{Checked, workload::Workload};
use rayon::prelude::*;

pub fn run_all(w: &Workload, pool: Option<&rayon::ThreadPool>) -> Checked<Vec<RunState>> {
    if let Some(pool) = pool {
        return pool.install(|| {
            if w.worlds() > 1 {
                let completed: Vec<_> = (0..w.worlds())
                    .into_par_iter()
                    .map(|i| run_branch(w, i, w.quarters(), true, None))
                    .collect();
                completed.into_iter().collect()
            } else {
                Ok(vec![run_branch(w, 0, w.quarters(), true, None)?])
            }
        });
    }
    (0..w.worlds())
        .map(|i| run_branch(w, i, w.quarters(), false, None))
        .collect()
}
