//! A bounded study window cut from an observed frozen-world trajectory.
//! No observations, settlement inputs, clocks, or thresholds are fabricated or edited.
use crate::situation::{SituationEvent, SituationKind, SituationPhase, SituationState};
use serde::Serialize;

pub const NAME: &str = "granary_crisis";
pub const SEED: u64 = 2026120601;
pub const PLAYER: u64 = 6;
pub const OPEN: u64 = 306;
pub const END: u64 = 350;
pub const ENTRY_SHA: &str = "30ec01c11e089d90104690f05a910157e657b7ca2efc1148e6c0adbb7677e626";

#[derive(Debug, Default, Serialize)]
pub struct GranaryCase {
    onset_q: Option<u64>,
    peak_bps: i64,
    first_response_q: Option<u64>,
    last_approach: Option<u32>,
    climax_q: Option<u64>,
    pub first_resolved_q: Option<u64>,
    reason: Option<String>,
}

impl GranaryCase {
    pub fn observe(
        &mut self,
        q: u64,
        state: &SituationState,
        events: &[SituationEvent],
        science_sha: &str,
    ) -> Result<(), String> {
        if q < OPEN || self.first_resolved_q.is_some() {
            return Ok(());
        }
        if q == OPEN {
            if science_sha != ENTRY_SHA
                || !events.iter().any(|event| {
                    event.polity_id == state.polity_id
                        && event.kind == SituationKind::ProlongedDroughtGranaryCrisis
                        && event.to_phase == SituationPhase::Escalating
                })
            {
                return Err(
                    "calibrated granary opening does not match the observed trajectory".into(),
                );
            }
            self.onset_q = Some(q);
        }
        self.peak_bps = self.peak_bps.max(state.progress_bps);
        if state.response_chosen {
            self.first_response_q.get_or_insert(q);
            self.last_approach = Some(state.selected_approach);
        }
        match state.phase {
            SituationPhase::Climax => {
                self.climax_q.get_or_insert(q);
            }
            SituationPhase::Resolved => {
                self.first_resolved_q = Some(q);
                self.reason = Some(state.last_status_note.clone());
            }
            _ => {}
        }
        Ok(())
    }
}
