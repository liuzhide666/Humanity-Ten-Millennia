use civ_core::runtime::{AdvanceStop, CancelToken, World};
use civ_protocol::authority::{REGISTRY_BYTES, Registry};
use civ_protocol::command::{
    CommandStatus, CommandType, PlayerCommand, Preconditions, Reason, ReservePayload, Target,
};

const BASELINE: &str = "862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb";
const RESERVE_DISABLED: &str = "bd9b14785761e4814bd489ae76221ca9f23a55b84dc489c5a21e00ead943a50d";

fn world() -> World {
    World::create(1, 2026120601).unwrap()
}

fn reserve(id: u64, submitted: u64, effective: u64, duration: i64, enabled: bool) -> PlayerCommand {
    PlayerCommand {
        world_id: 1,
        command_id: id,
        command_type: CommandType::TogglePublicReserve,
        target: Target::World,
        submitted_quarter: submitted,
        effective_quarter: effective,
        duration_quarters: duration,
        payload: ReservePayload { enabled },
        preconditions: Preconditions {
            reserve_enabled: None,
        },
    }
}

#[test]
fn game_seed_and_initial_config_follow_approved_genesis() {
    let registry = Registry::verify(REGISTRY_BYTES).unwrap();
    let given = registry.genesis(u64::MAX).unwrap();
    let world = World::load_genesis(3, &registry, &given).unwrap();
    assert_eq!(world.snapshot().unwrap().hashes, given.hashes);
    assert_eq!(world.tick(), 0);
    let mut altered = given;
    altered.config.factor_org_coord_bonus = false;
    altered.hashes =
        civ_protocol::model::Snapshot::compute_hashes(&altered.state, &altered.config).unwrap();
    assert!(World::load_genesis(3, &registry, &altered).is_err());
}

#[test]
fn empty_command_stream_keeps_the_frozen_500_year_hash() {
    let mut world = world();
    let report = world.advance(2000, &CancelToken::default()).unwrap();
    assert_eq!(report.committed, 2000);
    assert_eq!(report.stop, AdvanceStop::Reached);
    assert_eq!(world.snapshot().unwrap().hashes.snapshot, BASELINE);
    assert_eq!(world.history().len(), 2000);
}

#[test]
fn retained_history_and_receipts_agree_with_the_reserve_experiment() {
    let mut world = world();
    let cmd = reserve(1, 0, 0, -1, false);
    assert_eq!(world.submit(cmd.clone()).status, CommandStatus::Queued);
    assert_eq!(world.submit(cmd).status, CommandStatus::Queued);
    assert_eq!(world.command_events().len(), 1);
    world.advance(2000, &CancelToken::default()).unwrap();
    assert_eq!(world.snapshot().unwrap().hashes.snapshot, RESERVE_DISABLED);
    assert_eq!(world.receipt(1).unwrap().status, CommandStatus::Applied);
    assert_eq!(world.history()[0].quarter, 0);
    assert_eq!(world.command_events().len(), 2);
    assert_eq!(world.command_events()[1].receipt.quarter, 0);
}

#[test]
fn finite_policy_expires_at_s0_and_pause_does_not_evolve() {
    let mut world = world();
    world.pause();
    let paused = world.advance(10, &CancelToken::default()).unwrap();
    assert_eq!((paused.stop, world.tick()), (AdvanceStop::Paused, 0));
    assert_eq!(
        world.submit(reserve(1, 0, 1, 1, false)).status,
        CommandStatus::Queued
    );
    world.resume();
    world.advance(1, &CancelToken::default()).unwrap();
    assert!(world.snapshot().unwrap().config.factor_granary_reserve);
    world.advance(1, &CancelToken::default()).unwrap();
    assert!(!world.snapshot().unwrap().config.factor_granary_reserve);
    world.advance(1, &CancelToken::default()).unwrap();
    assert!(world.snapshot().unwrap().config.factor_granary_reserve);
    assert_eq!(
        world.receipt(1).unwrap().reason_code,
        Reason::DurationElapsed
    );
}

#[test]
fn same_quarter_order_preconditions_and_cancellation_are_auditable() {
    let mut world = world();
    let first = reserve(8, 0, 0, -1, false);
    let mut second = reserve(12, 0, 0, -1, true);
    second.preconditions.reserve_enabled = Some(false);
    assert_eq!(world.submit(first.clone()).status, CommandStatus::Queued);
    assert_eq!(world.submit(second).status, CommandStatus::Queued);
    world.advance(1, &CancelToken::default()).unwrap();
    assert_eq!(world.receipt(12).unwrap().status, CommandStatus::Applied);
    assert_eq!(world.submit(first).status, CommandStatus::Applied);
    assert_eq!(
        world.submit(reserve(8, 1, 1, -1, true)).reason_code,
        Reason::IdConflict
    );
    assert_eq!(world.cancel_command(12).status, CommandStatus::Cancelled);
    assert_eq!(world.cancel_command(12).status, CommandStatus::Cancelled);
    world.advance(1, &CancelToken::default()).unwrap();
    assert!(!world.snapshot().unwrap().config.factor_granary_reserve);
    assert_eq!(world.command_events().len(), 5);
}

#[test]
fn rejected_commands_do_not_change_the_science_and_valid_ids_can_be_retried() {
    let mut world = world();
    let mut bad = reserve(1, 0, 0, -1, false);
    bad.target = Target::Settlement { settlement_id: 101 };
    assert_eq!(world.submit(bad).reason_code, Reason::WorldTargetRequired);
    let mut guarded = reserve(2, 0, 0, -1, false);
    guarded.preconditions.reserve_enabled = Some(false);
    assert_eq!(world.submit(guarded).status, CommandStatus::Queued);
    assert_eq!(
        world.submit(reserve(3, 0, 0, 0, false)).reason_code,
        Reason::InvalidDuration
    );
    assert_eq!(
        world.submit(reserve(4, 0, 0, -1, true)).status,
        CommandStatus::Queued
    );
    world.cancel_command(4);
    world.advance(1, &CancelToken::default()).unwrap();
    assert_eq!(
        world.receipt(2).unwrap().reason_code,
        Reason::PreconditionMismatch
    );
    let mut control = World::create(2, 2026120601).unwrap();
    control.advance(1, &CancelToken::default()).unwrap();
    assert_eq!(
        world.snapshot().unwrap().hashes,
        control.snapshot().unwrap().hashes
    );
}

#[test]
fn checkpoint_fork_cancel_and_safe_shutdown_preserve_committed_history() {
    let mut parent = world();
    parent.submit(reserve(7, 0, 2, -1, false));
    parent.advance(1, &CancelToken::default()).unwrap();
    let old_hash = parent.snapshot().unwrap().hashes;
    let mut child = parent.fork(2).unwrap();
    assert_eq!(child.parent_world_id(), Some(1));
    child.cancel_command(7);
    child.advance(3, &CancelToken::default()).unwrap();
    assert!(child.snapshot().unwrap().config.factor_granary_reserve);
    assert_eq!(parent.snapshot().unwrap().hashes, old_hash);
    assert_eq!(parent.receipt(7).unwrap().status, CommandStatus::Queued);
    let mut restored = World::restore(parent.checkpoint());
    let cancel = CancelToken::default();
    cancel.cancel();
    assert_eq!(
        restored.advance(2, &cancel).unwrap().stop,
        AdvanceStop::Cancelled
    );
    assert_eq!(restored.tick(), 1);
    restored.advance(3, &CancelToken::default()).unwrap();
    assert!(!restored.snapshot().unwrap().config.factor_granary_reserve);
    restored.stop();
    assert_eq!(
        restored.advance(1, &CancelToken::default()).unwrap().stop,
        AdvanceStop::Stopped
    );
    assert_eq!(restored.history().len(), 4);
}

#[test]
fn saturated_command_queue_rejects_without_consuming_the_retry_id() {
    let mut world = world();
    for id in 1..=256 {
        assert_eq!(
            world.submit(reserve(id, 0, 1, 1, false)).status,
            CommandStatus::Queued
        );
    }
    let next = reserve(257, 0, 1, 1, true);
    assert_eq!(world.submit(next.clone()).reason_code, Reason::QueueFull);
    assert!(world.receipt(257).is_none());
    world.cancel_command(1);
    assert_eq!(world.submit(next).status, CommandStatus::Queued);
}

#[test]
fn canonical_wire_ids_cover_full_uint64_and_reject_aliases() {
    let input = reserve(u64::MAX, 0, 0, -1, false);
    let wire = serde_json::to_string(&input).unwrap();
    assert!(wire.contains("\"command_id\":\"18446744073709551615\""));
    assert_eq!(serde_json::from_str::<PlayerCommand>(&wire).unwrap(), input);
    for invalid in ["01", "+1", "18446744073709551616"] {
        assert!(
            serde_json::from_str::<PlayerCommand>(&wire.replace("18446744073709551615", invalid))
                .is_err()
        );
    }
    assert!(
        serde_json::from_str::<PlayerCommand>(
            &wire.replace("\"18446744073709551615\"", "18446744073709551615")
        )
        .is_err()
    );
}

#[test]
fn zero_id_and_unknown_target_do_not_admit_a_policy() {
    let mut world = world();
    let before = world.snapshot().unwrap().hashes;
    assert_eq!(
        world.submit(reserve(0, 0, 0, 1, false)).reason_code,
        Reason::NonMonotonicId
    );
    let mut unknown = reserve(1, 0, 0, 1, false);
    unknown.target = Target::Settlement {
        settlement_id: u64::MAX,
    };
    assert_eq!(
        world.submit(unknown).reason_code,
        Reason::WorldTargetRequired
    );
    assert_eq!(world.cancel_command(9).reason_code, Reason::UnknownCommand);
    assert_eq!(world.snapshot().unwrap().hashes, before);

    let mut malformed = serde_json::to_value(reserve(2, 0, 0, 1, false)).unwrap();
    malformed["payload"]["enabled"] = serde_json::json!("false");
    assert!(serde_json::from_value::<PlayerCommand>(malformed).is_err());
}
