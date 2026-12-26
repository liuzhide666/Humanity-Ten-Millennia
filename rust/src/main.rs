use civ_probe::{MAX_PROBE_BYTES, evaluate_probe};
use std::fs::File;
use std::io::{Read, Write};

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = std::env::args_os().collect();
    if args.len() != 4 || args[1] != "--probe" {
        return Err("usage: civ-probe --probe INPUT OUTPUT".into());
    }
    let mut bytes = Vec::new();
    File::open(&args[2])?
        .take((MAX_PROBE_BYTES + 1) as u64)
        .read_to_end(&mut bytes)?;
    let result = evaluate_probe(&bytes)?;
    File::create_new(&args[3])?.write_all(&result)?;
    Ok(())
}

fn main() -> std::process::ExitCode {
    match run() {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("probe: {error}");
            std::process::ExitCode::from(2)
        }
    }
}
