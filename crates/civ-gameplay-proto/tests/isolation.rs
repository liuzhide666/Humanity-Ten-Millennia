//! M1-G01. Compare the native unobserved kernel against a mounted observed World.
//! Run in release mode for the full scientific corpus. No changes to frozen crates.
use civ_core::{
    runtime::{CancelToken, World},
    simulation::{run_branch, snapshot},
    worker::{Action, Reply, Worker},
};
use civ_gameplay_proto::{
    ai_planner::{AiPlannerState, evaluate_settlement_forecast},
    decision::ActorId,
    observe_frozen_world,
    polity::{PolityId, PolityRegistry},
    rng::{ProtoRngDomain, derive_u64},
    situation::SituationEngine,
    topology::{EdgeKind, GovernanceTopology, Season, SettlementId, TopologyEdge},
};
use civ_protocol::{
    command::{CommandStatus, CommandType, PlayerCommand, Preconditions, ReservePayload, Target},
    numeric::sha256,
    workload::Workload,
};
use serde_json::{Value, json};
use std::{hint::black_box, path::Path};

fn fixture(name: &str) -> Value {
    let path = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../qa/native-fixtures")
        .join(format!("{name}.json"));
    serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap()
}

fn workload(name: &str) -> (Workload, usize) {
    let (input, branch) = if let Some(n) = name.strip_prefix("extra-seed-") {
        let mut input = fixture("bench-01-free");
        input["world_seed"] = json!(n);
        input["initial_snapshot"] = json!(
            World::create(1, n.parse().unwrap())
                .unwrap()
                .snapshot()
                .unwrap()
        );
        (input, 0)
    } else if let Some(n) = name.strip_prefix("reserve-branch-") {
        // Recreate BENCH-04 w4 from tools/reference_workloads.py::prepare.
        let mut input = fixture("bench-04-w2");
        input["worlds"] = json!(4);
        for q in [500, 1000] {
            input["interventions"]
                .as_array_mut()
                .unwrap()
                .push(json!([{"quarter":q,"factor_granary_reserve":false}]));
        }
        (input, n.parse().unwrap())
    } else {
        (fixture(name), 0)
    };
    (
        Workload::parse(&serde_json::to_vec(&input).unwrap()).unwrap(),
        branch,
    )
}

fn governance(count: usize) -> (GovernanceTopology, PolityRegistry) {
    let valley = GovernanceTopology::standard_valley_6();
    let base = PolityRegistry::scenario_river_polities(&valley).unwrap();
    if count == 6 {
        return (valley, base);
    }
    // Test-only shadow ownership over both halves of the synthetic graph.
    assert_eq!(count, 64);
    let mut topo = GovernanceTopology::new();
    let id = |i: u64| SettlementId(10000u64 + i % 64u64);
    for i in 0..64 {
        topo.add_node(id(i)).unwrap();
    }
    for i in 0..64 {
        for stride in [1, 7, 57, 63] {
            topo.add_edge(TopologyEdge {
                from: id(i),
                to: id(i + stride),
                kind: EdgeKind::OverlandTrack,
                base_cost_bps: 2400,
                winter_penalty_bps: 700,
            })
            .unwrap();
        }
    }
    let mut registry = PolityRegistry::new();
    for (pid, source) in base.iter() {
        let mut p = source.clone();
        let start = (pid.0 - 1) * 32;
        p.capital = id(start);
        p.members = (start..start + 32).map(id).collect();
        p.control_bps = p.members.iter().map(|&s| (s, 7000)).collect();
        p.control_modifier_bps.clear();
        p.shadow_reserve_target_bps = p.members.iter().map(|&s| (s, 2500)).collect();
        registry.register(&topo, p).unwrap();
    }
    (topo, registry)
}

fn compare(name: &str, expected: &Value) -> (u64, usize) {
    let (work, branch) = workload(name);
    let initial = Worker::spawn_observed(World::from_workload(1, &work), 64).unwrap();
    let Reply::Frozen(mut world) = initial
        .request(Action::Freeze)
        .unwrap()
        .recv()
        .unwrap()
        .unwrap()
    else {
        panic!("missing observed freeze")
    };
    initial.shutdown().unwrap();
    assert_eq!(
        world.snapshot().unwrap().canonical_json().unwrap(),
        work.initial_snapshot().canonical_json().unwrap()
    );
    for event in work.plan(branch).unwrap() {
        let receipt = world.submit(PlayerCommand {
            world_id: 1,
            command_id: 1,
            command_type: CommandType::TogglePublicReserve,
            target: Target::World,
            submitted_quarter: 0,
            effective_quarter: event.quarter,
            duration_quarters: -1,
            payload: ReservePayload {
                enabled: event.factor_granary_reserve,
            },
            preconditions: Preconditions {
                reserve_enabled: None,
            },
        });
        assert_eq!(receipt.status, CommandStatus::Queued);
    }
    let (mut topology, mut registry) = governance(work.settlements());
    let mut situations =
        SituationEngine::for_polities(&registry.iter().map(|(_, p)| p).collect::<Vec<_>>());
    let mut planner = AiPlannerState::default();
    let mut command = 0;
    let cancel = CancelToken::default();
    let mut streams = Vec::new();
    let reference = run_branch(
        &work,
        branch,
        work.quarters(),
        false,
        Some(&mut |state, config, ui, row, ledgers, rng| {
            world.advance(1, &cancel)?;
            let q = state.quarter_index;
            assert_eq!(world.tick(), q, "{name}");
            let reference = snapshot(state, config, ui)?;
            let view =
                observe_frozen_world(&world, config.world_seed, world.snapshot()?.hashes.snapshot);
            assert_eq!(view.settlements.len(), work.settlements());
            for s in view.settlements.values() {
                assert!(
                    s.last_production_g.is_some() && registry.owner_of(s.settlement_id).is_some()
                );
                black_box(evaluate_settlement_forecast(s));
            }
            registry
                .step_all_control(&mut topology, Season::from_quarter(view.quarter), 2500)
                .unwrap();
            for (pid, p) in registry.iter() {
                black_box(situations.step_quarter(&view, p));
                black_box(derive_u64(
                    view.world_seed,
                    ProtoRngDomain::AgendaSeed,
                    pid.0,
                    q,
                    0,
                    0,
                ));
            }
            black_box(planner.plan_quarter(
                &view,
                &registry,
                registry.get(PolityId(2)).unwrap(),
                ActorId(22),
                &mut command,
            ));
            let mounted = world.snapshot()?;
            let record = world.history().last().unwrap();
            assert_eq!(record.quarter, row.quarter);
            assert_eq!(record.public_reserve, config.factor_granary_reserve);
            assert_eq!(mounted.hashes, reference.hashes, "{name} q{q}");
            assert!(
                serde_json::to_vec(&(&mounted, &record.row, &record.ledgers)).unwrap()
                    == serde_json::to_vec(&(&reference, row, ledgers)).unwrap(),
                "{name} q{q} byte drift"
            );
            streams.push(rng.to_vec());
            Ok(())
        }),
    )
    .unwrap();
    assert_eq!(
        (reference.max_pop_error, reference.max_grain_error_g),
        (0, 0)
    );
    let row = reference.last_row.as_ref().unwrap();
    assert_eq!(row.total_pop, expected[2].as_i64().unwrap());
    assert_eq!(
        (row.total_grain_kg * 1000.).round() as i64,
        expected[3].as_i64().unwrap()
    );
    assert_eq!(
        world.snapshot().unwrap().canonical_json().unwrap(),
        reference.snapshot().unwrap().canonical_json().unwrap()
    );
    let worker = Worker::spawn_observed(*world, 64).unwrap();
    let Reply::Audit(audit) = worker
        .request(Action::Audit)
        .unwrap()
        .recv()
        .unwrap()
        .unwrap()
    else {
        panic!("missing audit")
    };
    worker.shutdown().unwrap();
    assert_eq!(audit.tick, expected[0].as_u64().unwrap());
    assert_eq!(audit.rng_streams, expected[1].as_u64().unwrap() as usize);
    assert_eq!(audit.hashes.snapshot, expected[4].as_str().unwrap());
    // QuarterRecord.rng is private. Audit hashes serde_json for the complete ordered
    // nested Vec<Vec<RngIdentity>>, including quarter boundaries and all fields.
    assert_eq!(
        audit.rng_streams,
        streams.iter().map(Vec::len).sum::<usize>()
    );
    assert_eq!(
        audit.rng_history_sha256,
        sha256(serde_json::to_vec(&streams).unwrap())
    );
    println!("{name} {}", serde_json::to_string(&audit).unwrap());
    (audit.tick, audit.rng_streams)
}

#[test]
fn m1_g01_zero_science_drift() {
    // integrated-linux.cases in qa-rechecked-portable.json, source SHA-256
    // 376414ec7e9ce8393ed8103213c14d7dc1fe051024d1421902795346b9a7d630.
    let cases: Value = serde_json::from_str(include_str!("isolation/expected.json")).unwrap();
    let cases = cases.as_object().unwrap();
    assert_eq!(cases.len(), 10);
    let mut totals = (0, 0);
    for (name, expected) in cases {
        let (quarters, streams) = compare(name, expected);
        totals.0 += quarters;
        totals.1 += streams;
    }
    assert_eq!(totals, (8460, 147848));
    println!("M1-G01 trajectories=10 quarters=8460 rng_records=147848");
}
