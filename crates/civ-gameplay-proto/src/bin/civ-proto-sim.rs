use civ_gameplay_proto::runtime::{Input, run};
use serde_json::json;
fn execute() -> Result<(), String> {
    let Some(arg) = std::env::args().nth(1) else {
        for scenario in ["agriculture", "autonomy"] {
            let request = json!({"scenario":scenario,"player":1,"turns":40,"seed":2026120601,"commands":[{"q":1,"action":"reserve","value":if scenario=="autonomy"{2000}else{4000}},{"q":2,"action":"link","value":2},{"q":3,"action":"institution","value":500}]});
            let input = serde_json::from_value(request).map_err(|e| e.to_string())?;
            let a = run(&input)?;
            let b = run(&input)?;
            if a != b {
                return Err("replay divergence".into());
            }
            println!(
                "{scenario} DUAL_RUN=PASS REPLAY_SHA256={} SCIENCE_HASH={}",
                a["hash"], a["science_hash"]
            );
        }
        return Ok(());
    };
    let ui = arg.starts_with("hex:") || arg == "--ui-request";
    let bytes = if arg == "--ui-request" || arg == "--replay" {
        use std::io::Read;
        // Even 200 decisions can exceed CreateProcess's 32K command line limit.
        let mut bytes = Vec::new();
        const LIMIT: u64 = 4 * 1024 * 1024;
        let path = std::env::args_os().nth(2).ok_or("request path required")?;
        std::fs::File::open(path)
            .map_err(|_| "request file unavailable")?
            .take(LIMIT + 1)
            .read_to_end(&mut bytes)
            .map_err(|_| "request read failed")?;
        if bytes.len() as u64 > LIMIT {
            return Err("request exceeds 4 MiB".into());
        }
        bytes
    } else if let Some(s) = arg.strip_prefix("hex:") {
        if !s.len().is_multiple_of(2) || !s.is_ascii() {
            return Err("invalid hex".into());
        }
        (0..s.len())
            .step_by(2)
            .map(|i| u8::from_str_radix(&s[i..i + 2], 16).map_err(|e| e.to_string()))
            .collect::<Result<Vec<_>, _>>()?
    } else {
        arg.into_bytes()
    };
    let input: Input = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
    let mut v = run(&input)?;
    if ui {
        let obj = v.as_object_mut().unwrap();
        obj.remove("trace");
        obj.remove("audit");
        // OS.execute decodes stdout chunks independently on some platforms. JSON
        // escapes make every byte boundary safe, including surrogate pairs.
        use std::fmt::Write;
        let body = v.to_string();
        let mut text = String::with_capacity(body.len());
        for ch in body.chars() {
            if ch.is_ascii() {
                text.push(ch);
            } else {
                for unit in ch.encode_utf16(&mut [0; 2]) {
                    write!(&mut text, "\\u{unit:04x}").map_err(|e| e.to_string())?;
                }
            }
        }
        println!("{text}");
    } else {
        println!("{v}");
    }
    Ok(())
}
fn main() {
    if let Err(error) = execute() {
        println!("{}", json!({"error":error}));
        std::process::exit(1);
    }
}
