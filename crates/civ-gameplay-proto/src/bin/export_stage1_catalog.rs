//! Exports the authoritative V3.0 Stage-1 catalog (540 actions) to JSON.

use std::fs;
use std::path::PathBuf;

fn main() {
    let out = std::env::args()
        .nth(1)
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("godot-pre/assets/packs/v3_data/mechanics_540_zh.json"));
    if let Some(parent) = out.parent() {
        fs::create_dir_all(parent).expect("create output dir");
    }
    let val = civ_gameplay_proto::v3_stage1_catalog::stage1_catalog_json();
    let encoded = serde_json::to_string_pretty(&val).expect("serialize stage1 catalog");
    fs::write(&out, encoded).expect("write stage1 catalog json");
    println!(
        "Exported {} Stage-1 actions to {}",
        civ_gameplay_proto::v3_stage1_catalog::stage1_action_count(),
        out.display()
    );
}
