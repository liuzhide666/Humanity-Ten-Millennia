use crate::world::{self, Ledgers, RngIdentity, Row};
use civ_protocol::{
    Checked,
    model::{Config, CoreState, Snapshot, Telemetry},
    workload::Workload,
};

pub struct RunState {
    pub state: CoreState,
    pub config: Config,
    pub ui: Vec<Telemetry>,
    pub max_pop_error: i64,
    pub max_grain_error_g: i64,
    pub last_row: Option<Row>,
}

impl RunState {
    pub fn snapshot(self) -> Checked<Snapshot> {
        snapshot(&self.state, &self.config, &self.ui)
    }
}

pub fn snapshot(state: &CoreState, config: &Config, ui: &[Telemetry]) -> Checked<Snapshot> {
    let ui = state
        .settlements
        .iter()
        .zip(ui)
        .map(|(s, t)| (s.settlement_id.to_string(), *t))
        .collect();
    let hashes = Snapshot::compute_hashes(state, config)?;
    Ok(Snapshot {
        state: state.clone(),
        config: config.clone(),
        ui_telemetry: ui,
        hashes,
    })
}

type Observer<'a> = dyn FnMut(&CoreState, &Config, &[Telemetry], &Row, &Ledgers, &[RngIdentity]) -> Checked<()>
    + 'a;

pub fn run_branch(
    w: &Workload,
    branch: usize,
    quarters: u64,
    parallel: bool,
    observe: Option<&mut Observer<'_>>,
) -> Checked<RunState> {
    run_branch_controlled(w, branch, quarters, parallel, observe, |_| true)
}

pub fn run_branch_controlled(
    w: &Workload,
    branch: usize,
    quarters: u64,
    parallel: bool,
    mut observe: Option<&mut Observer<'_>>,
    mut advance: impl FnMut(u64) -> bool,
) -> Checked<RunState> {
    let plan = w.plan(branch)?;
    if quarters > w.quarters() {
        return Err("quarter count exceeds workload".into());
    }
    let mut config = w.initial_snapshot().config.clone();
    let mut state = w.initial_snapshot().state.clone();
    let mut ui = state
        .settlements
        .iter()
        .map(|s| w.initial_snapshot().ui_telemetry[&s.settlement_id.to_string()])
        .collect();
    let climate = w.climate();
    let mut events = plan.iter().peekable();
    let mut max_pop_error = 0;
    let mut max_grain_error_g = 0;
    let mut last_row = None;
    for quarter in 0..quarters {
        if !advance(quarter) {
            return Err("cancelled at a quarterly boundary".into());
        }
        if let Some(event) = events.next_if(|e| e.quarter == quarter) {
            config.factor_granary_reserve = event.factor_granary_reserve;
        }
        let next = world::step(&state, &config, climate, parallel, observe.is_some())
            .map_err(|e| format!("branch {branch}, quarter {quarter}: {e}"))?;
        max_pop_error = max_pop_error.max(next.row.pop_err.saturating_abs());
        max_grain_error_g = max_grain_error_g.max(next.row.grain_err_g.saturating_abs());
        state = next.state;
        ui = next.ui;
        if let Some(visit) = &mut observe {
            visit(&state, &config, &ui, &next.row, &next.ledgers, &next.rng)?;
        }
        last_row = Some(next.row);
    }
    advance(state.quarter_index);
    Ok(RunState {
        state,
        config,
        ui,
        max_pop_error,
        max_grain_error_g,
        last_row,
    })
}
