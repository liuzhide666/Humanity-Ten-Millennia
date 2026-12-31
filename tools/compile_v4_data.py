#!/usr/bin/env python3
"""Deterministic Python 3.12 stdlib (tomllib) compiler for V4.0 data tables.

Reads:
  - data/china_216_topology.toml
  - data/china_goods.toml
  - data/banned_terms.toml
  - data/registry/p0_items.toml
  - data/registry/p1_items.toml (plus any future pN_items.toml if present)

Writes (deterministic sorted, SHA-256 stamped):
  - crates/civ-gameplay-proto/src/generated_china_216.rs
  - crates/civ-gameplay-proto/src/generated_goods_v4.rs
  - godot-pre/assets/packs/china_map/china_216_meta.json
  - data/compiled/v4_registry.json

Use --check to verify generated outputs on disk match TOML byte-for-byte.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
import tomllib
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
TOPO_TOML = DATA_DIR / "china_216_topology.toml"
GOODS_TOML = DATA_DIR / "china_goods.toml"
BANNED_TOML = DATA_DIR / "banned_terms.toml"
REGISTRY_DIR = DATA_DIR / "registry"

OUT_RS_TOPO = ROOT / "crates" / "civ-gameplay-proto" / "src" / "generated_china_216.rs"
OUT_RS_GOODS = ROOT / "crates" / "civ-gameplay-proto" / "src" / "generated_goods_v4.rs"
OUT_META_JSON = ROOT / "godot-pre" / "assets" / "packs" / "china_map" / "china_216_meta.json"
OUT_REG_JSON = DATA_DIR / "compiled" / "v4_registry.json"

KIND_ENUM = {
    "river": "ChinaEdgeKind::River",
    "pass": "ChinaEdgeKind::Pass",
    "corridor": "ChinaEdgeKind::Corridor",
    "land": "ChinaEdgeKind::Land",
}
DIVERSION_ENUM = {
    "Baseline": "RiverDiversionState::Baseline",
    "Suxukou602Bce": "RiverDiversionState::Suxukou602Bce",
    "Huzi132Bce": "RiverDiversionState::Huzi132Bce",
}


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def rust_str(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)


def load_toml(path: Path) -> tuple[dict, str]:
    raw = path.read_bytes()
    return tomllib.loads(raw.decode("utf-8")), sha256_bytes(raw)


def validate_topology(topo: dict, good_codes: set[str]) -> None:
    nodes = topo.get("nodes", [])
    edges = topo.get("edges", [])
    regions = topo.get("regions", [])
    polities = topo.get("initial_polities", [])
    diversions = topo.get("river_diversions", [])

    if len(nodes) != 216:
        raise ValueError(f"Expected 216 nodes, got {len(nodes)}")
    ids = [int(n["id"]) for n in nodes]
    expected_ids = list(range(1001, 1217))
    if sorted(ids) != expected_ids:
        raise ValueError("Node IDs must be exact contiguous 1001..=1216")
    names = [str(n["name_zh"]) for n in nodes]
    if len(set(names)) != 216:
        raise ValueError("Duplicate node name_zh detected")

    reg_ids = {int(r["id"]) for r in regions}
    if len(reg_ids) != 13:
        raise ValueError(f"Expected 9 regions + 4 corridors (13 total), got {len(reg_ids)}")
    pol_ids = {int(p["id"]) for p in polities}
    if not (1 <= len(pol_ids) <= 48):
        raise ValueError(f"Expected 1..=48 initial polities, got {len(pol_ids)}")

    id_set = set(ids)
    for n in nodes:
        if int(n["region_id"]) not in reg_ids:
            raise ValueError(f"Node {n['id']} references unknown region {n['region_id']}")
        if int(n["initial_polity_id"]) not in pol_ids:
            raise ValueError(f"Node {n['id']} references unknown polity {n['initial_polity_id']}")
        x, y = int(n["x"]), int(n["y"])
        u, v = float(n["u"]), float(n["v"])
        if not (-500 <= x <= 500 and -500 <= y <= 500):
            raise ValueError(f"Node {n['id']} x/y out of [-500,500]: ({x},{y})")
        if not (0.0 <= u <= 1.0 and 0.0 <= v <= 1.0):
            raise ValueError(f"Node {n['id']} u/v out of [0,1]: ({u},{v})")
        if str(n["resource_hint"]) not in good_codes:
            raise ValueError(f"Node {n['id']} resource_hint '{n['resource_hint']}' not in China goods")

    seen_edges: set[tuple[int, int]] = set()
    for e in edges:
        a, b = int(e["from"]), int(e["to"])
        if a == b:
            raise ValueError(f"Self-loop edge on node {a}")
        if a not in id_set or b not in id_set:
            raise ValueError(f"Edge ({a},{b}) references missing node")
        key = (min(a, b), max(a, b))
        if key in seen_edges:
            raise ValueError(f"Duplicate edge {key}")
        if str(e["kind"]) not in KIND_ENUM:
            raise ValueError(f"Invalid edge kind '{e['kind']}' on {key}")
        seen_edges.add(key)

    def check_connected(label: str, disabled: set[tuple[int, int]]) -> None:
        adj: dict[int, list[int]] = {i: [] for i in expected_ids}
        for a, b in seen_edges:
            if (a, b) in disabled:
                continue
            adj[a].append(b)
            adj[b].append(a)
        visited = {1001}
        q = deque([1001])
        while q:
            cur = q.popleft()
            for nxt in adj[cur]:
                if nxt not in visited:
                    visited.add(nxt)
                    q.append(nxt)
        if len(visited) != 216:
            raise ValueError(f"Graph disconnected in state {label}: {len(visited)}/216 reached")

    check_connected("base", set())
    for d in diversions:
        state = str(d["state"])
        if state not in DIVERSION_ENUM:
            raise ValueError(f"Unknown river diversion state: {state}")
        disabled = set()
        for pair in d.get("enable_edges", []):
            key = (min(int(pair[0]), int(pair[1])), max(int(pair[0]), int(pair[1])))
            if key not in seen_edges:
                raise ValueError(f"Diversion {state} enable_edge {key} not in base edges")
        for pair in d.get("disable_edges", []):
            key = (min(int(pair[0]), int(pair[1])), max(int(pair[0]), int(pair[1])))
            if key not in seen_edges:
                raise ValueError(f"Diversion {state} disable_edge {key} not in base edges")
            disabled.add(key)
        check_connected(state, disabled)


def validate_goods(goods_doc: dict) -> list[dict]:
    goods = sorted(goods_doc.get("goods", []), key=lambda g: int(g["id"]))
    if len(goods) != 10:
        raise ValueError(f"Expected 10 Chinese strategic goods, got {len(goods)}")
    for g in goods:
        code = str(g["code"])
        if code.lower() in {"coal", "oil"}:
            raise ValueError(f"Retired anachronistic good present: {code}")
        if int(g["priority_tier"]) not in (1, 2, 3):
            raise ValueError(f"Invalid priority_tier on good {code}")
    return goods


def gen_rust_goods(goods: list[dict], source_sha: str) -> str:
    lines = [
        "// @generated by tools/compile_v4_data.py — DO NOT EDIT MANUALLY.",
        f"// source: data/china_goods.toml (sha256: {source_sha})",
        "",
        "/// Static descriptor for a V4.0 Chinese strategic good.",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub struct ChinaGoodDef {",
        "    pub id: u8,",
        "    pub code: &'static str,",
        "    pub name_zh: &'static str,",
        "    pub base_price: i64,",
        "    pub priority_tier: u8,",
        "    pub weight_per_unit: i64,",
        "    pub era_unlock: u8,",
        "}",
        "",
        "pub const CHINA_GOOD_COUNT: usize = 10;",
        "",
        "pub const CHINA_GOODS_V4: [ChinaGoodDef; CHINA_GOOD_COUNT] = [",
    ]
    for g in goods:
        lines.append("    ChinaGoodDef {")
        lines.append(f"        id: {int(g['id'])},")
        lines.append(f"        code: {rust_str(str(g['code']))},")
        lines.append(f"        name_zh: {rust_str(str(g['name_zh']))},")
        lines.append(f"        base_price: {int(g['base_price'])},")
        lines.append(f"        priority_tier: {int(g['priority_tier'])},")
        lines.append(f"        weight_per_unit: {int(g['weight_per_unit'])},")
        lines.append(f"        era_unlock: {int(g['era_unlock'])},")
        lines.append("    },")
    lines.append("];")
    lines.append("")
    return "\n".join(lines)


def gen_rust_topo(topo: dict, source_sha: str) -> str:
    nodes = sorted(topo["nodes"], key=lambda n: int(n["id"]))
    edges = sorted(topo["edges"], key=lambda e: (min(int(e["from"]), int(e["to"])), max(int(e["from"]), int(e["to"]))))
    regions = sorted(topo["regions"], key=lambda r: int(r["id"]))
    polities = sorted(topo["initial_polities"], key=lambda p: int(p["id"]))
    diversions = topo["river_diversions"]

    lines = [
        "// @generated by tools/compile_v4_data.py — DO NOT EDIT MANUALLY.",
        f"// source: data/china_216_topology.toml (sha256: {source_sha})",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub enum ChinaEdgeKind {",
        "    River,",
        "    Pass,",
        "    Corridor,",
        "    Land,",
        "}",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]",
        "pub enum RiverDiversionState {",
        "    Baseline,",
        "    Suxukou602Bce,",
        "    Huzi132Bce,",
        "}",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub struct ChinaRegionDef {",
        "    pub id: u8,",
        "    pub code: &'static str,",
        "    pub name_zh: &'static str,",
        "}",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub struct ChinaPolityInitDef {",
        "    pub id: u16,",
        "    pub name_zh: &'static str,",
        "    pub capital_node_id: u64,",
        "}",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub struct ChinaNodeDef {",
        "    pub id: u64,",
        "    pub name_zh: &'static str,",
        "    pub region_id: u8,",
        "    pub x: i32,",
        "    pub y: i32,",
        "    pub u_bps: u16,",
        "    pub v_bps: u16,",
        "    pub elevation_m: i32,",
        "    pub basin: u8,",
        "    pub terrain: &'static str,",
        "    pub resource_hint: &'static str,",
        "    pub initial_polity_id: u16,",
        "    pub is_river_port: bool,",
        "    pub is_pass: bool,",
        "    pub is_mine: bool,",
        "    pub is_saltern: bool,",
        "}",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub struct ChinaEdgeDef {",
        "    pub from: u64,",
        "    pub to: u64,",
        "    pub kind: ChinaEdgeKind,",
        "    pub capacity_tier: u8,",
        "    pub river_crossing: bool,",
        "    pub distance_km: u16,",
        "}",
        "",
        "#[derive(Debug, Clone, Copy, PartialEq, Eq)]",
        "pub struct RiverDiversionDef {",
        "    pub state: RiverDiversionState,",
        "    pub year_bce: i32,",
        "    pub enable_edges: &'static [(u64, u64)],",
        "    pub disable_edges: &'static [(u64, u64)],",
        "}",
        "",
        "pub const CHINA_216_NODE_COUNT: usize = 216;",
        "pub const CHINA_216_ID_MIN: u64 = 1001;",
        "pub const CHINA_216_ID_MAX: u64 = 1216;",
        f"pub const CHINA_216_EDGE_COUNT: usize = {len(edges)};",
        f"pub const CHINA_216_REGION_COUNT: usize = {len(regions)};",
        f"pub const CHINA_216_INITIAL_POLITY_COUNT: usize = {len(polities)};",
        "",
        "pub const CHINA_REGIONS: [ChinaRegionDef; CHINA_216_REGION_COUNT] = [",
    ]
    for r in regions:
        lines.append(
            f"    ChinaRegionDef {{ id: {int(r['id'])}, code: {rust_str(str(r['code']))}, name_zh: {rust_str(str(r['name_zh']))} }},"
        )
    lines.append("];")
    lines.append("")
    lines.append("pub const CHINA_INITIAL_POLITIES: [ChinaPolityInitDef; CHINA_216_INITIAL_POLITY_COUNT] = [")
    for p in polities:
        lines.append(
            f"    ChinaPolityInitDef {{ id: {int(p['id'])}, name_zh: {rust_str(str(p['name_zh']))}, capital_node_id: {int(p['capital_node_id'])} }},"
        )
    lines.append("];")
    lines.append("")
    lines.append("pub static CHINA_216_NODES: [ChinaNodeDef; CHINA_216_NODE_COUNT] = [")
    for n in nodes:
        u_bps = max(0, min(10000, int(round(float(n["u"]) * 10000.0))))
        v_bps = max(0, min(10000, int(round(float(n["v"]) * 10000.0))))
        lines.append(
            "    ChinaNodeDef { "
            f"id: {int(n['id'])}, "
            f"name_zh: {rust_str(str(n['name_zh']))}, "
            f"region_id: {int(n['region_id'])}, "
            f"x: {int(n['x'])}, y: {int(n['y'])}, "
            f"u_bps: {u_bps}, v_bps: {v_bps}, "
            f"elevation_m: {int(n['elevation_m'])}, "
            f"basin: {int(n['basin'])}, "
            f"terrain: {rust_str(str(n['terrain']))}, "
            f"resource_hint: {rust_str(str(n['resource_hint']))}, "
            f"initial_polity_id: {int(n['initial_polity_id'])}, "
            f"is_river_port: {'true' if n['is_river_port'] else 'false'}, "
            f"is_pass: {'true' if n['is_pass'] else 'false'}, "
            f"is_mine: {'true' if n['is_mine'] else 'false'}, "
            f"is_saltern: {'true' if n['is_saltern'] else 'false'} "
            "},"
        )
    lines.append("];")
    lines.append("")
    lines.append("pub const CHINA_216_EDGES: [ChinaEdgeDef; CHINA_216_EDGE_COUNT] = [")
    for e in edges:
        a, b = min(int(e["from"]), int(e["to"])), max(int(e["from"]), int(e["to"]))
        lines.append(
            "    ChinaEdgeDef { "
            f"from: {a}, to: {b}, "
            f"kind: {KIND_ENUM[str(e['kind'])]}, "
            f"capacity_tier: {int(e['capacity_tier'])}, "
            f"river_crossing: {'true' if e['river_crossing'] else 'false'}, "
            f"distance_km: {int(e['distance_km'])} "
            "},"
        )
    lines.append("];")
    lines.append("")

    for idx, d in enumerate(diversions):
        en = ", ".join(f"({min(int(a), int(b))}, {max(int(a), int(b))})" for a, b in d.get("enable_edges", []))
        di = ", ".join(f"({min(int(a), int(b))}, {max(int(a), int(b))})" for a, b in d.get("disable_edges", []))
        lines.append(f"const DIVERSION_EN_{idx}: &[(u64, u64)] = &[{en}];")
        lines.append(f"const DIVERSION_DI_{idx}: &[(u64, u64)] = &[{di}];")

    lines.append("")
    lines.append(f"pub const CHINA_RIVER_DIVERSIONS: [RiverDiversionDef; {len(diversions)}] = [")
    for idx, d in enumerate(diversions):
        lines.append(
            "    RiverDiversionDef { "
            f"state: {DIVERSION_ENUM[str(d['state'])]}, "
            f"year_bce: {int(d['year_bce'])}, "
            f"enable_edges: DIVERSION_EN_{idx}, "
            f"disable_edges: DIVERSION_DI_{idx} "
            "},"
        )
    lines.append("];")
    lines.append("")
    return "\n".join(lines)


def gen_meta_json(topo: dict, goods: list[dict], topo_sha: str, goods_sha: str) -> str:
    payload = {
        "schema": "htm-v4-china-216-meta-1",
        "source_sha256": {
            "china_216_topology.toml": topo_sha,
            "china_goods.toml": goods_sha,
        },
        "projection": {
            "lon_min": topo["lon_min"],
            "lon_max": topo["lon_max"],
            "lat_min": topo["lat_min"],
            "lat_max": topo["lat_max"],
            "texture_width": 4096,
            "texture_height": 2048,
        },
        "node_count": 216,
        "id_min": 1001,
        "id_max": 1216,
        "regions": sorted(topo["regions"], key=lambda r: int(r["id"])),
        "initial_polities": sorted(topo["initial_polities"], key=lambda p: int(p["id"])),
        "goods": goods,
        "nodes": sorted(topo["nodes"], key=lambda n: int(n["id"])),
        "edges": sorted(
            topo["edges"],
            key=lambda e: (min(int(e["from"]), int(e["to"])), max(int(e["from"]), int(e["to"]))),
        ),
        "river_diversions": topo["river_diversions"],
    }
    return json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def gen_registry_json(banned_sha: str, topo_sha: str, goods_sha: str) -> str:
    reg_files = sorted(REGISTRY_DIR.glob("p*_items.toml"))
    if not reg_files:
        raise ValueError(f"No registry TOML files found in {REGISTRY_DIR}")
    file_hashes: dict[str, str] = {
        "banned_terms.toml": banned_sha,
        "china_216_topology.toml": topo_sha,
        "china_goods.toml": goods_sha,
    }
    items: list[dict] = []
    seen_ids: set[str] = set()
    for rf in reg_files:
        doc, fsha = load_toml(rf)
        file_hashes[f"registry/{rf.name}"] = fsha
        for item in doc.get("items", []):
            iid = str(item["id"])
            if iid in seen_ids:
                raise ValueError(f"Duplicate item id across registry files: {iid}")
            seen_ids.add(iid)
            items.append(item)
    items.sort(key=lambda it: (int(it["phase"]), str(it["id"])))

    counts_by_phase: dict[str, dict[str, int]] = {}
    for it in items:
        pk = str(int(it["phase"]))
        pil = str(it["pillar"])
        bucket = counts_by_phase.setdefault(pk, {"gameplay": 0, "visual": 0, "audio": 0, "algo_qa": 0, "total": 0})
        bucket[pil] = bucket.get(pil, 0) + 1
        bucket["total"] += 1

    payload = {
        "schema": "htm-v4-registry-1",
        "source_sha256": dict(sorted(file_hashes.items())),
        "total_items": len(items),
        "counts_by_phase": dict(sorted(counts_by_phase.items())),
        "items": items,
    }
    return json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def emit_or_check(targets: list[tuple[Path, bytes]], check: bool) -> int:
    drifts: list[str] = []
    for path, content in targets:
        if check:
            if not path.is_file():
                drifts.append(f"MISSING: {path.relative_to(ROOT)}")
            elif path.read_bytes() != content:
                drifts.append(f"DRIFT:   {path.relative_to(ROOT)}")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
            print(f"[wrote] {path.relative_to(ROOT)} ({len(content)} B, sha256={sha256_bytes(content)[:12]})")
    if check:
        if drifts:
            for d in drifts:
                print(d, file=sys.stderr)
            print("COMPILE_CHECK_FAIL", file=sys.stderr)
            return 1
        print(f"COMPILE_CHECK_PASS ({len(targets)} generated files match byte-for-byte)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="Verify generated files match TOML byte-for-byte")
    args = parser.parse_args()

    topo, topo_sha = load_toml(TOPO_TOML)
    goods_doc, goods_sha = load_toml(GOODS_TOML)
    _, banned_sha = load_toml(BANNED_TOML)

    goods = validate_goods(goods_doc)
    good_codes = {str(g["code"]) for g in goods}
    validate_topology(topo, good_codes)

    targets = [
        (OUT_RS_TOPO, gen_rust_topo(topo, topo_sha).encode("utf-8")),
        (OUT_RS_GOODS, gen_rust_goods(goods, goods_sha).encode("utf-8")),
        (OUT_META_JSON, gen_meta_json(topo, goods, topo_sha, goods_sha).encode("utf-8")),
        (OUT_REG_JSON, gen_registry_json(banned_sha, topo_sha, goods_sha).encode("utf-8")),
    ]
    return emit_or_check(targets, args.check)


if __name__ == "__main__":
    raise SystemExit(main())
