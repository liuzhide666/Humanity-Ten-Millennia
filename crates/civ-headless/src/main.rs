mod isolation;
use civ_core::rng::{self, RandomStream};
use civ_core::simulation::{run_branch, snapshot};
use civ_core::world::{Ledgers, RngIdentity, Row};
use civ_lab::run_all;
use civ_protocol::authority::Registry;
use civ_protocol::model::{Config, CoreState, Snapshot, Telemetry};
use civ_protocol::numeric::{canonical, decode_hex, py_hex};
use civ_protocol::workload::Workload;
use civ_storage::benchmark_transaction;
use serde::Deserialize;
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::fs::{self, OpenOptions};
use std::io::{self, BufWriter, Write};
use std::path::Path;
use std::time::Instant;

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const MAX_WORKLOAD: u64 = 32 * 1024 * 1024;

fn read_file(path: &str) -> Result<Vec<u8>> {
    use std::io::Read;
    let mut result = Vec::new();
    fs::File::open(path)?
        .take(MAX_WORKLOAD + 1)
        .read_to_end(&mut result)?;
    if result.len() as u64 > MAX_WORKLOAD {
        return Err("input exceeds prototype limit".into());
    }
    Ok(result)
}

fn new_output(path: impl AsRef<Path>) -> Result<BufWriter<fs::File>> {
    Ok(BufWriter::new(
        OpenOptions::new().create_new(true).write(true).open(path)?,
    ))
}

fn trace(args: &[String], registry: &Registry) -> Result<()> {
    if !(2..=4).contains(&args.len()) {
        return Err("--trace WORKLOAD OUTPUT_DIR [BRANCH] [QUARTERS]".into());
    }
    let workload = Workload::parse_with_registry(&read_file(&args[0])?, registry)?;
    let branch = args.get(2).map(|n| n.parse()).transpose()?.unwrap_or(0);
    let quarters = args
        .get(3)
        .map(|n| n.parse())
        .transpose()?
        .unwrap_or(workload.quarters());
    let path = Path::new(&args[1]);
    fs::create_dir(path)?;
    serde_json::to_writer(new_output(path.join("identity.json"))?, workload.binding())?;
    let mut timeline = new_output(path.join("timeline.jsonl"))?;
    writeln!(
        timeline,
        "{}",
        json!({"tick":0,"snapshot":workload.initial_snapshot(),"row":null,"ledgers":null,"rng":[]})
    )?;
    let mut csv = new_output(path.join("telemetry.csv"))?;
    write!(
        csv,
        "quarter,year_offset,season,total_pop,births,deaths,pop_err,total_grain_kg,grain_err_g,grain_scarcity_index,pop_weighted_kcal_day,distinct_archetypes_count\r\n"
    )?;
    let mut step = |state: &CoreState,
                    config: &Config,
                    ui: &[Telemetry],
                    row: &Row,
                    ledgers: &Ledgers,
                    rng: &[RngIdentity]| {
        let snapshot = snapshot(state, config, ui)?;
        let value = json!({"tick":state.quarter_index,"snapshot":snapshot,"row":row,"ledgers":ledgers,"rng":rng});
        writeln!(timeline, "{value}").map_err(|e| e.to_string())?;
        write!(
            csv,
            "{},{:?},{},{},{},{},{},{:?},{},{:?},{:?},{}\r\n",
            row.quarter,
            row.year_offset,
            row.season,
            row.total_pop,
            row.births,
            row.deaths,
            row.pop_err,
            row.total_grain_kg,
            row.grain_err_g,
            row.grain_scarcity_index,
            row.pop_weighted_kcal_day,
            row.distinct_archetypes_count
        )
        .map_err(|e| e.to_string())?;
        Ok(())
    };
    let outcome = run_branch(&workload, branch, quarters, false, Some(&mut step))?;
    let final_snapshot = outcome.snapshot()?;
    timeline.flush()?;
    csv.flush()?;
    let mut final_file = new_output(path.join("final.json"))?;
    writeln!(final_file, "{}", final_snapshot.canonical_json()?)?;
    final_file.flush()?;
    println!("{}", serde_json::to_string(&final_snapshot.hashes)?);
    Ok(())
}

#[derive(Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case", deny_unknown_fields)]
enum Operation {
    Raw,
    Uint32,
    Normal { loc: String, scale: String },
    Poisson { rate: String },
    Binomial { n: i64, p: String },
    BinomialVector { n: Vec<i64>, p: Vec<String> },
}

#[derive(Deserialize)]
#[serde(tag = "source", rename_all = "snake_case", deny_unknown_fields)]
enum Entropy {
    Direct {
        entropy: String,
    },
    World {
        seed: u64,
        stream: u64,
        quarter: u64,
        entity: u64,
    },
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Trial {
    identity: Entropy,
    operations: Vec<Operation>,
}

fn rng_state(stream: &RandomStream) -> Value {
    let s = stream.state();
    json!({"state":s.state.to_string(),"inc":s.increment.to_string(),"has_uint32":s.has_uint32,"uinteger":s.uinteger})
}

fn random_trials(path: &str) -> Result<()> {
    let inputs: Vec<Trial> = serde_json::from_slice(&read_file(path)?)?;
    let stdout = io::stdout().lock();
    let mut out = BufWriter::new(stdout);
    for trial in inputs {
        let (entropy, tie) = match trial.identity {
            Entropy::Direct { entropy } => (entropy.parse::<u128>()?, None),
            Entropy::World {
                seed,
                stream,
                quarter,
                entity,
            } => (
                rng::derive_seed(seed, stream, quarter, entity),
                Some(
                    rng::tie_key(seed, quarter, entity)
                        .into_iter()
                        .map(|b| format!("{b:02x}"))
                        .collect::<String>(),
                ),
            ),
        };
        let mut rng = RandomStream::from_entropy(entropy);
        let initial = rng_state(&rng);
        let mut rows = Vec::new();
        for op in trial.operations {
            let output = match op {
                Operation::Raw => json!(rng.raw().to_string()),
                Operation::Uint32 => json!(rng.next_u32()),
                Operation::Normal { loc, scale } => {
                    json!(py_hex(rng.normal(decode_hex(&loc)?, decode_hex(&scale)?)?)?)
                }
                Operation::Poisson { rate } => json!(rng.poisson(decode_hex(&rate)?)?),
                Operation::Binomial { n, p } => json!(rng.binomial(n, decode_hex(&p)?)?),
                Operation::BinomialVector { n, p } => {
                    let p = p
                        .iter()
                        .map(|s| decode_hex(s))
                        .collect::<civ_protocol::Checked<Vec<_>>>()?;
                    json!(rng.binomial_vector(&n, &p)?)
                }
            };
            rows.push(
                json!({"output":output,"state":rng_state(&rng),"cache":rng.cache(),
                "next_raw":rng.peek_raw().to_string(),"raw_words":rng.raw_words()}),
            );
        }
        writeln!(
            out,
            "{}",
            json!({"entropy":entropy.to_string(),"tie":tie,"initial":initial,"rows":rows})
        )?;
    }
    out.flush()?;
    Ok(())
}

#[cfg(target_os = "linux")]
fn peak_rss() -> Result<u64> {
    let proc = fs::read_to_string("/proc/self/status")?;
    let line = proc
        .lines()
        .find(|s| s.starts_with("VmHWM:"))
        .ok_or("missing process RSS high-water mark")?;
    Ok(line
        .split_whitespace()
        .nth(1)
        .ok_or("missing RSS value")?
        .parse::<u64>()?
        * 1024)
}

#[cfg(target_os = "windows")]
fn peak_rss() -> Result<u64> {
    #[repr(C)]
    struct Counters {
        size: u32,
        page_faults: u32,
        peak_working_set: usize,
        working_set: usize,
        peak_paged_pool: usize,
        paged_pool: usize,
        peak_nonpaged_pool: usize,
        nonpaged_pool: usize,
        pagefile: usize,
        peak_pagefile: usize,
    }
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetCurrentProcess() -> *mut core::ffi::c_void;
        fn K32GetProcessMemoryInfo(
            process: *mut core::ffi::c_void,
            c: *mut Counters,
            size: u32,
        ) -> i32;
    }
    let size = size_of::<Counters>() as u32;
    // PROCESS_MEMORY_COUNTERS is a C struct of integers.
    let mut counters: Counters = unsafe { std::mem::zeroed() };
    counters.size = size;
    let ok = unsafe { K32GetProcessMemoryInfo(GetCurrentProcess(), &mut counters, size) };
    if ok == 0 {
        return Err(io::Error::last_os_error().into());
    }
    Ok(counters.peak_working_set as u64)
}

#[cfg(not(any(target_os = "linux", target_os = "windows")))]
fn peak_rss() -> Result<u64> {
    Err("RSS measurement unsupported on this host".into())
}

fn ms(since: Instant) -> f64 {
    since.elapsed().as_secs_f64() * 1000.0
}

fn readiness(path: &str, thread_count: &str, start: Instant, registry: &Registry) -> Result<()> {
    let threads: usize = thread_count.parse()?;
    if !(1..=64).contains(&threads) {
        return Err("thread count outside supported range".into());
    }
    let raw = read_file(path)?;
    let work = Workload::parse_with_registry(&raw, registry)?;
    let _pool = (threads > 1)
        .then(|| rayon::ThreadPoolBuilder::new().num_threads(threads).build())
        .transpose()?;
    println!(
        "{}",
        json!({"startup_to_ready_ms":ms(start),"threads":threads,"case":work.case(),
        "settlements":work.settlements(),"worlds":work.worlds(),"workload_sha256":work.binding().workload_sha256})
    );
    Ok(())
}

fn bench(args: &[String], start: Instant, registry: &Registry) -> Result<()> {
    if args.len() != 11 {
        return Err(
            "--bench CASE --settlements N --quarters Q --worlds W --threads T --workload FILE"
                .into(),
        );
    }
    let case = &args[0];
    let mut options = BTreeMap::new();
    for pair in args[1..].chunks_exact(2) {
        if options.insert(pair[0].as_str(), pair[1].as_str()).is_some() {
            return Err("duplicate bench option".into());
        }
    }
    let value = |key| options.get(key).copied().ok_or("missing benchmark option");
    let n = value("--settlements")?.parse::<usize>()?;
    let q = value("--quarters")?.parse::<u64>()?;
    let w = value("--worlds")?.parse::<usize>()?;
    let threads = value("--threads")?.parse::<usize>()?;
    let raw = read_file(value("--workload")?)?;
    let workload = Workload::parse_with_registry(&raw, registry)?;
    if case != workload.case()
        || (n, q, w)
            != (
                workload.settlements(),
                workload.quarters(),
                workload.worlds(),
            )
        || !(1..=64).contains(&threads)
    {
        return Err("requested benchmark shape or threads do not match supported workload".into());
    }
    let pool = (threads > 1)
        .then(|| rayon::ThreadPoolBuilder::new().num_threads(threads).build())
        .transpose()?;
    let startup_to_ready_ms = ms(start);
    let sim = Instant::now();
    let runs = run_all(&workload, pool.as_ref())?;
    let pure_sim_ms = ms(sim);

    let serialization = Instant::now();
    let ledgers: Vec<_> = runs
        .iter()
        .map(|r| [r.max_pop_error, r.max_grain_error_g])
        .collect();
    let snapshots: Vec<_> = runs
        .into_iter()
        .map(|run| run.snapshot())
        .collect::<civ_protocol::Checked<_>>()?;
    let hashes: Vec<_> = snapshots
        .iter()
        .map(|s| s.hashes.snapshot.clone())
        .collect();
    let encoded = snapshots
        .iter()
        .map(Snapshot::canonical_json)
        .collect::<civ_protocol::Checked<Vec<_>>>()?;
    let payload = format!("[{}]", encoded.join(","));
    let serialize_ms = ms(serialization);
    let deserialization = Instant::now();
    let restored: Vec<Snapshot> = serde_json::from_str(&payload)?;
    for snapshot in &restored {
        snapshot.validate()?;
    }
    let deserialize_ms = ms(deserialization);
    if restored
        .iter()
        .map(|s| &s.hashes.snapshot)
        .ne(hashes.iter())
    {
        return Err("serialization changed world identity".into());
    }
    let (storage_commit_ms, compressed_bytes) = benchmark_transaction(&payload, w)?;
    println!(
        "{}",
        json!({"case":case,"settlements":n,"quarters":q,"worlds":w,"threads":threads,"workload_sha256":workload.binding().workload_sha256,
        "binding":workload.binding(),
        "timings_ms":{"startup_to_ready_ms":startup_to_ready_ms,"pure_sim_ms":pure_sim_ms,"serialize_ms":serialize_ms,
        "deserialize_ms":deserialize_ms,"storage_commit_ms":storage_commit_ms},"peak_rss_bytes":peak_rss()?,
        "final_snapshot_hashes": hashes,"max_ledger_errors":ledgers,"serialized_bytes":payload.len(),
        "compressed_bytes":compressed_bytes,"storage":"Zstd level 3 / SQLite WAL FULL transaction + verified digest readback"})
    );
    Ok(())
}

fn dispatch(args: &[String], start: Instant) -> Result<()> {
    let explicit;
    let (registry, args) = match args {
        [flag, path, rest @ ..] if flag == "--registry" => {
            explicit = Registry::verify(&read_file(path)?)?;
            (&explicit, rest)
        }
        _ => (Registry::embedded()?, args),
    };
    match args.split_first() {
        Some((mode, [path])) if mode == "--isolation" => isolation::run(path),
        Some((mode, rest)) if mode == "--bench" => bench(rest, start, registry),
        Some((mode, rest)) if mode == "--trace" => trace(rest, registry),
        Some((mode, [path])) if mode == "--rng" => random_trials(path),
        Some((mode, [path, threads])) if mode == "--ready" => readiness(path, threads, start, registry),
        Some((mode, [path])) if mode == "--canonical" => read_file(path).and_then(|raw| {
            let value: Value = serde_json::from_slice(&raw)?;
            println!("{}", canonical(&value));
            Ok(())
        }),
        _ => Err("civ-headless --bench ... | --trace WORKLOAD OUTPUT_DIR [BRANCH] [QUARTERS] | --rng SUITE | --ready WORKLOAD THREADS | --canonical JSON".into()),
    }
}

fn main() -> std::process::ExitCode {
    let start = Instant::now();
    let args: Vec<_> = std::env::args().skip(1).collect();
    match dispatch(&args, start) {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("civ-headless: {e}");
            std::process::ExitCode::from(2)
        }
    }
}
