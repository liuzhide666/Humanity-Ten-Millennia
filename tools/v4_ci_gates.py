#!/usr/bin/env python3
"""V4.0 Five Anti-Cheat CI Gates v1 (G-UNIQ, G-ENG, G-CHRON, G-CONS, G-DEAI).

Usage:
  python3 -B tools/v4_ci_gates.py --phase 0
  python3 -B tools/v4_ci_gates.py --phase 1
  python3 -B tools/v4_ci_gates.py --check-all
  python3 -B tools/v4_ci_gates.py --self-test
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import struct
import sys
import tempfile
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
import prose_slop_linter as psl  # noqa: E402

DEFAULT_REGISTRY_JSON = ROOT / "data" / "compiled" / "v4_registry.json"
DEFAULT_BANNED_TOML = ROOT / "data" / "banned_terms.toml"
DEFAULT_V3_MODELS = ROOT / "godot-pre" / "assets" / "packs" / "v3_models"
DEFAULT_ATLAS_DIR = ROOT / "godot-pre" / "assets" / "packs" / "china_atlases"
DEFAULT_BAYIN_MANIFEST = ROOT / "godot-pre" / "assets" / "packs" / "bayin_audio" / "audio_bayin_manifest.json"
DEFAULT_GODOT_PRE = ROOT / "godot-pre"
DEFAULT_CRATES_DIR = ROOT / "crates"

CLOSED_ACCOUNTS = {
    "Granary",
    "AidTransit",
    "Freight",
    "Estate",
    "Treasury",
    "Population",
    "ArmyCohort",
    "ResourceStock",
    "TaxPool",
    "ExternalLoss",
}

EXPECTED_PHASE_COUNTS = {
    0: {"gameplay": 40, "visual": 28, "audio": 12, "algo_qa": 48, "total": 128},
    1: {"gameplay": 120, "visual": 96, "audio": 36, "algo_qa": 44, "total": 296},
    2: {"gameplay": 440, "visual": 56, "audio": 24, "algo_qa": 28, "total": 548},
    3: {"gameplay": 480, "visual": 48, "audio": 22, "algo_qa": 26, "total": 576},
    4: {"gameplay": 480, "visual": 48, "audio": 20, "algo_qa": 24, "total": 572},
}

SCALAR_ONLY_OP_IDS = {0, 999, 9999}
RUST_FN_DEF_RE = re.compile(r"\bfn\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")
GD_COMMENT_RE = re.compile(r"#.*$")
C_COMMENT_RE = re.compile(r"//.*$")

# Material roughness bands for G-DEAI
MATTE_BAND = (0.72, 0.96)
LACQUER_BAND = (0.34, 0.48)
BRONZE_BAND = (0.55, 0.80)
MAX_EMISSIVE = 0.35

# Audio thresholds for G-DEAI
MAX_LOOP_SEAM_DELTA = 0.01
MAX_TRUE_PEAK_DBTP = -1.0
LUFS_TARGETS = {
    "music": (-16.0, 2.0),
    "ambient": (-20.0, 2.0),
    "ambience": (-20.0, 2.0),
    "ui": (-18.0, 2.0),
    "sfx": (-18.0, 3.0),
}


def index_rust_functions(crates_dir: Path) -> set[str]:
    names: set[str] = set()
    if not crates_dir.is_dir():
        return names
    for rs in crates_dir.rglob("*.rs"):
        text = rs.read_text(encoding="utf-8", errors="replace")
        for m in RUST_FN_DEF_RE.finditer(text):
            names.add(m.group(1))
    return names


def tuple_fingerprint(op_id: int, tradeoff_id: int, target_id: int) -> str:
    canonical = f"{int(op_id)}:{int(tradeoff_id)}:{int(target_id)}".encode("ascii")
    return hashlib.sha256(canonical).hexdigest()


def gate_uniq(items: list[dict]) -> list[str]:
    """G-UNIQ: Pillar I strongly-typed tuple uniqueness, 0 pure scalar, 0 Q0 padding."""
    errors: list[str] = []
    seen: dict[str, str] = {}
    for it in items:
        if it.get("pillar") != "gameplay":
            continue
        iid = str(it.get("id", "<missing>"))
        era = int(it.get("era", 0))
        if era <= 0:
            errors.append(f"[G-UNIQ] {iid}: Q0/Era-0 padding forbidden (era={era})")
        op_id = it.get("op_enum_id")
        tr_id = it.get("tradeoff_enum_id")
        tg_id = it.get("rule_target_id")
        if not (isinstance(op_id, int) and isinstance(tr_id, int) and isinstance(tg_id, int)):
            errors.append(f"[G-UNIQ] {iid}: op_enum_id/tradeoff_enum_id/rule_target_id must be integers")
            continue
        if op_id in SCALAR_ONLY_OP_IDS:
            errors.append(f"[G-UNIQ] {iid}: pure-scalar or zero op_enum_id={op_id} forbidden")
        if tr_id <= 0:
            errors.append(f"[G-UNIQ] {iid}: missing/zero tradeoff_enum_id={tr_id}")
        if tg_id <= 0:
            errors.append(f"[G-UNIQ] {iid}: missing/zero rule_target_id={tg_id}")
        fp = tuple_fingerprint(op_id, tr_id, tg_id)
        if fp in seen:
            errors.append(
                f"[G-UNIQ] {iid}: tuple collision ({op_id},{tr_id},{tg_id}) with {seen[fp]}"
            )
        else:
            seen[fp] = iid
    return errors


def gate_eng(items: list[dict], current_phase: int, root: Path = ROOT) -> list[str]:
    """G-ENG: Pillars II-IV phased real non-stub artifact & verification check."""
    errors: list[str] = []
    for it in items:
        if it.get("pillar") not in {"visual", "audio", "algo_qa"}:
            continue
        phase = int(it.get("phase", 99))
        status = str(it.get("status", ""))
        if not (phase <= current_phase and status == "implemented"):
            continue
        iid = str(it.get("id", "<missing>"))
        art = str(it.get("artifact_path", "")).strip()
        vchk = str(it.get("verify_check", "")).strip()
        if not art:
            errors.append(f"[G-ENG] {iid}: missing artifact_path")
            continue
        if not vchk:
            errors.append(f"[G-ENG] {iid}: missing verify_check")
        full = root / art
        if not full.is_file():
            errors.append(f"[G-ENG] {iid}: missing artifact file '{art}'")
            continue
        size = full.stat().st_size
        if size <= 0:
            errors.append(f"[G-ENG] {iid}: empty stub artifact '{art}' (0 bytes)")
            continue
        sym = str(it.get("symbol_regex", "")).strip()
        if sym:
            # Binary files (e.g. .glb/.png/.ogg/.wav) skip text symbol regex if empty
            try:
                content = full.read_text(encoding="utf-8", errors="replace")
            except OSError as exc:
                errors.append(f"[G-ENG] {iid}: unreadable artifact '{art}': {exc}")
                continue
            if re.search(sym, content) is None:
                errors.append(f"[G-ENG] {iid}: symbol regex /{sym}/ not found in '{art}'")
    return errors


def _contains_term(text: str, term: str) -> bool:
    if term.isascii():
        return re.search(rf"(?<![A-Za-z0-9_]){re.escape(term)}(?![A-Za-z0-9_])", text, re.I) is not None
    return term in text


def gate_chron(items: list[dict], banned: dict) -> list[str]:
    """G-CHRON: acyclic prereq DAG, dep.era <= item.era, and banned anachronism/Near-East scan."""
    errors: list[str] = []
    by_id: dict[str, dict] = {str(it["id"]): it for it in items}

    # Check prereqs exist and satisfy dep.era <= item.era
    for it in items:
        iid = str(it["id"])
        era = int(it.get("era", 0))
        for dep_id in it.get("prereq_ids", []):
            dep_key = str(dep_id)
            if dep_key not in by_id:
                errors.append(f"[G-CHRON] {iid}: unknown prereq_id '{dep_key}'")
                continue
            dep_era = int(by_id[dep_key].get("era", 0))
            if dep_era > era:
                errors.append(
                    f"[G-CHRON] {iid} (era {era}): depends on future item {dep_key} (era {dep_era})"
                )

    # Cycle detection (3-color DFS)
    color: dict[str, int] = {}

    def dfs(node: str) -> None:
        state = color.get(node, 0)
        if state == 2:
            return
        if state == 1:
            errors.append(f"[G-CHRON] cyclic prerequisite DAG involving {node}")
            return
        color[node] = 1
        for dep_id in by_id[node].get("prereq_ids", []):
            dep_key = str(dep_id)
            if dep_key in by_id:
                dfs(dep_key)
        color[node] = 2

    for nid in sorted(by_id):
        if color.get(nid, 0) == 0:
            dfs(nid)

    # Banned anachronisms & Near-East terms
    whitelist = {
        (str(w.get("item_id")), str(w.get("term", "")).lower())
        for w in banned.get("whitelist_replace", [])
    }
    chron_terms = (
        list(banned.get("anachronisms_zh", []))
        + list(banned.get("anachronisms_en", []))
        + list(banned.get("near_east_zh", []))
        + list(banned.get("near_east_en", []))
    )
    era_forbidden_p2_plus: dict[int, tuple[str, ...]] = {
        1: ("生铁", "熟铁", "铁器", "铁锄", "铁犁", "铁剑", "铁甲", "井盐", "典当", "察举", "常平", "盐铁", "太学", "刺史", "太守", "颖川"),
        2: ("生铁", "熟铁", "铁器", "铁锄", "铁犁", "铁剑", "铁甲", "井盐", "典当", "察举", "常平", "盐铁", "太学", "刺史", "太守", "颖川"),
        3: ("井盐", "典当", "察举", "常平", "盐铁", "太学", "刺史", "太守", "颖川"),
        4: ("典当", "察举", "常平", "盐铁", "太学", "刺史", "太守", "颖川"),
        5: ("察举", "常平", "典当", "太学", "中朝", "推恩", "刺史", "颖川"),
        6: ("颖川",),
    }
    for it in items:
        iid = str(it["id"])
        era = int(it.get("era", 0))
        phase = int(it.get("phase", 0))
        text = " ".join(str(it.get(k, "")) for k in ("title_zh", "desc_zh", "cue_zh"))
        for term in chron_terms:
            if (iid, term.lower()) in whitelist:
                continue
            if _contains_term(text, term):
                errors.append(f"[G-CHRON] {iid}: banned chronological/Near-East term '{term}'")
        if phase >= 2:
            for term in era_forbidden_p2_plus.get(era, ()):
                if term in text:
                    errors.append(f"[G-CHRON] {iid} (era {era}): anachronism or typo '{term}'")
    return errors


def gate_cons(items: list[dict], rust_fns: set[str]) -> list[str]:
    """G-CONS: closed-enum source_account -> sink_account + verified rust_test_fn presence."""
    errors: list[str] = []
    for it in items:
        pillar = it.get("pillar")
        cat = it.get("category")
        if pillar != "gameplay" and cat != "SIMALG":
            continue
        iid = str(it.get("id", "<missing>"))
        src = str(it.get("source_account", ""))
        snk = str(it.get("sink_account", ""))
        if src not in CLOSED_ACCOUNTS:
            errors.append(f"[G-CONS] {iid}: invalid source_account '{src}'")
        if snk not in CLOSED_ACCOUNTS:
            errors.append(f"[G-CONS] {iid}: invalid sink_account '{snk}'")
        if int(it.get("phase", 0)) >= 2 and src and src == snk:
            errors.append(f"[G-CONS] {iid}: forbidden self-loop account transfer '{src} -> {snk}'")
        rfn = str(it.get("rust_test_fn", "")).strip()
        if not rfn:
            errors.append(f"[G-CONS] {iid}: missing rust_test_fn binding")
        elif rfn not in rust_fns:
            errors.append(f"[G-CONS] {iid}: rust_test_fn '{rfn}' not found in crates/")
    return errors


def _material_band(name: str) -> tuple[float, float]:
    low = name.lower()
    if "lacquer" in low:
        return LACQUER_BAND
    if "bronze" in low or "copper" in low or "metal" in low:
        return BRONZE_BAND
    return MATTE_BAND


def check_glb_materials(v3_dir: Path) -> list[str]:
    errors: list[str] = []
    if not v3_dir.is_dir():
        return [f"[G-DEAI] missing GLB directory: {v3_dir}"]
    glbs = sorted(v3_dir.glob("*.glb"))
    if not glbs:
        return [f"[G-DEAI] no .glb files found in {v3_dir}"]
    for glb in glbs:
        raw = glb.read_bytes()
        if len(raw) < 20:
            errors.append(f"[G-DEAI] {glb.name}: truncated GLB (<20 bytes)")
            continue
        magic, version, _ = struct.unpack_from("<III", raw, 0)
        if magic != 0x46546C67 or version != 2:
            errors.append(f"[G-DEAI] {glb.name}: invalid GLB header")
            continue
        clen, ctype = struct.unpack_from("<II", raw, 12)
        if ctype != 0x4E4F534A or 20 + clen > len(raw):
            errors.append(f"[G-DEAI] {glb.name}: missing JSON chunk")
            continue
        gltf = json.loads(raw[20 : 20 + clen].decode("utf-8"))
        for mat in gltf.get("materials", []):
            mname = str(mat.get("name", "<unnamed>"))
            pbr = mat.get("pbrMetallicRoughness", {})
            rough = float(pbr.get("roughnessFactor", 1.0))
            lo, hi = _material_band(mname)
            if not (lo <= rough <= hi):
                errors.append(
                    f"[G-DEAI] {glb.name}:{mname}: roughness={rough:.2f} outside [{lo:.2f}, {hi:.2f}]"
                )
            em = mat.get("emissiveFactor")
            if isinstance(em, list) and any(float(x) > MAX_EMISSIVE for x in em):
                errors.append(
                    f"[G-DEAI] {glb.name}:{mname}: emissiveFactor={em} exceeds {MAX_EMISSIVE:.2f}"
                )
    return errors


def check_atlas_materials(atlas_dir: Path) -> list[str]:
    errors: list[str] = []
    if not atlas_dir.is_dir():
        return []
    for mj in sorted(atlas_dir.glob("*manifest*.json")) + sorted(atlas_dir.glob("*materials*.json")):
        data = json.loads(mj.read_text(encoding="utf-8"))
        for mat in data.get("materials", []):
            mname = str(mat.get("name", "<unnamed>"))
            rough = float(mat.get("roughness", 0.85))
            lo, hi = _material_band(mname)
            if not (lo <= rough <= hi):
                errors.append(
                    f"[G-DEAI] {mj.name}:{mname}: roughness={rough:.2f} outside [{lo:.2f}, {hi:.2f}]"
                )
            em = float(mat.get("emissive", 0.0))
            if em > MAX_EMISSIVE:
                errors.append(f"[G-DEAI] {mj.name}:{mname}: emissive={em:.2f} > {MAX_EMISSIVE:.2f}")
    return errors


def check_no_audio_stream_interactive(godot_dir: Path) -> list[str]:
    errors: list[str] = []
    if not godot_dir.is_dir():
        return errors
    for ext in ("*.gd", "*.tscn", "*.tres", "*.gdshader"):
        for path in sorted(godot_dir.rglob(ext)):
            text = path.read_text(encoding="utf-8", errors="replace")
            for idx, line in enumerate(text.splitlines(), 1):
                stripped = GD_COMMENT_RE.sub("", line) if ext != "*.gdshader" else C_COMMENT_RE.sub("", line)
                if "AudioStreamInteractive" in stripped:
                    errors.append(
                        f"[G-DEAI] forbidden AudioStreamInteractive reference at {path}:{idx}"
                    )
    return errors


def check_bayin_audio_manifest(manifest_path: Path, required: bool) -> list[str]:
    if not manifest_path.is_file():
        if required:
            return [f"[G-DEAI] missing bayin audio manifest: {manifest_path}"]
        return []
    errors: list[str] = []
    doc = json.loads(manifest_path.read_text(encoding="utf-8"))
    raw_entries = doc.get("assets", doc.get("tracks", doc.get("entries", [])))
    if isinstance(raw_entries, dict):
        entries = [dict(v, id=k) for k, v in sorted(raw_entries.items()) if isinstance(v, dict)]
    else:
        entries = [e for e in raw_entries if isinstance(e, dict)]
    if not entries:
        return [f"[G-DEAI] {manifest_path.name}: no audio entries found"]
    for ent in entries:
        aid = str(ent.get("id", ent.get("file", "<unknown>")))
        if "loop_seam_delta" in ent and ent.get("loop", True):
            seam = float(ent["loop_seam_delta"])
            if seam >= MAX_LOOP_SEAM_DELTA:
                errors.append(
                    f"[G-DEAI] audio {aid}: loop_seam_delta={seam:.5f} >= {MAX_LOOP_SEAM_DELTA}"
                )
        peak = ent.get("true_peak_dbtp", ent.get("peak_dbtp"))
        if peak is not None and float(peak) > MAX_TRUE_PEAK_DBTP:
            errors.append(
                f"[G-DEAI] audio {aid}: true_peak_dbtp={float(peak):.2f} > {MAX_TRUE_PEAK_DBTP}"
            )
        cat = str(ent.get("bus", ent.get("kind", ent.get("category", "")))).lower()
        lufs = ent.get("lufs", ent.get("integrated_lufs"))
        if lufs is not None and cat in LUFS_TARGETS:
            tgt, tol = LUFS_TARGETS[cat]
            if abs(float(lufs) - tgt) > tol:
                errors.append(
                    f"[G-DEAI] audio {aid}: lufs={float(lufs):.2f} outside {tgt}±{tol}"
                )
        if ent.get("spatial_3d") or ent.get("is_spatial"):
            ch = int(ent.get("channels", 1))
            if ch != 1:
                errors.append(f"[G-DEAI] audio {aid}: spatial 3D source must be mono (channels={ch})")
    return errors


def gate_deai(
    items: list[dict],
    banned: dict,
    *,
    current_phase: int,
    v3_dir: Path = DEFAULT_V3_MODELS,
    atlas_dir: Path = DEFAULT_ATLAS_DIR,
    bayin_manifest: Path = DEFAULT_BAYIN_MANIFEST,
    godot_dir: Path = DEFAULT_GODOT_PRE,
) -> tuple[list[str], float]:
    errors: list[str] = []
    errors.extend(check_glb_materials(v3_dir))
    errors.extend(check_atlas_materials(atlas_dir))
    prose_errs, worst_jaccard = psl.lint_items(items, banned, max_jaccard=psl.DEFAULT_MAX_JACCARD)
    errors.extend(prose_errs)
    errors.extend(check_no_audio_stream_interactive(godot_dir))
    if current_phase >= 1:
        errors.extend(check_bayin_audio_manifest(bayin_manifest, required=True))
    return errors, worst_jaccard


def check_phase_counts(items: list[dict], current_phase: int) -> list[str]:
    errors: list[str] = []
    for ph in range(current_phase + 1):
        if ph not in EXPECTED_PHASE_COUNTS:
            continue
        expected = EXPECTED_PHASE_COUNTS[ph]
        subset = [it for it in items if int(it.get("phase", -1)) == ph]
        counts = {"gameplay": 0, "visual": 0, "audio": 0, "algo_qa": 0, "total": len(subset)}
        for it in subset:
            pil = str(it.get("pillar", ""))
            counts[pil] = counts.get(pil, 0) + 1
        if counts != expected:
            errors.append(f"[COUNT] phase {ph}: got {counts}, expected {expected}")
    return errors


def _make_fake_glb(path: Path, mat_name: str, roughness: float, emissive: list[float] | None = None) -> None:
    mat: dict = {
        "name": mat_name,
        "pbrMetallicRoughness": {"roughnessFactor": roughness, "metallicFactor": 0.0},
    }
    if emissive is not None:
        mat["emissiveFactor"] = emissive
    gltf = json.dumps({"asset": {"version": "2.0"}, "materials": [mat]}).encode("utf-8")
    pad = (4 - (len(gltf) % 4)) % 4
    gltf += b" " * pad
    header = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(gltf))
    chunk = struct.pack("<II", len(gltf), 0x4E4F534A) + gltf
    path.write_bytes(header + chunk)


def run_self_test() -> int:
    banned = psl.load_banned_terms(DEFAULT_BANNED_TOML)
    results: list[str] = []

    def expect_fail(label: str, errs: list[str], token: str) -> None:
        if not any(token in e for e in errs):
            raise AssertionError(f"self-test '{label}' did NOT catch {token}; got={errs}")
        results.append(f"PASS {label} -> caught {token}")

    # G-UNIQ negative cases
    expect_fail(
        "G-UNIQ duplicate tuple",
        gate_uniq([
            {"id": "A", "pillar": "gameplay", "era": 1, "op_enum_id": 10, "tradeoff_enum_id": 20, "rule_target_id": 30},
            {"id": "B", "pillar": "gameplay", "era": 1, "op_enum_id": 10, "tradeoff_enum_id": 20, "rule_target_id": 30},
        ]),
        "collision",
    )
    expect_fail(
        "G-UNIQ pure scalar",
        gate_uniq([{"id": "S", "pillar": "gameplay", "era": 1, "op_enum_id": 0, "tradeoff_enum_id": 20, "rule_target_id": 30}]),
        "pure-scalar",
    )
    expect_fail(
        "G-UNIQ Q0 padding",
        gate_uniq([{"id": "Q", "pillar": "gameplay", "era": 0, "op_enum_id": 10, "tradeoff_enum_id": 20, "rule_target_id": 30}]),
        "padding",
    )

    with tempfile.TemporaryDirectory(prefix="htm-gates-selftest-") as td:
        tmp = Path(td)
        # G-ENG negative cases
        (tmp / "empty.txt").write_bytes(b"")
        expect_fail(
            "G-ENG empty stub",
            gate_eng([{"id": "E1", "pillar": "visual", "phase": 1, "status": "implemented", "artifact_path": "empty.txt", "verify_check": "ok"}], 1, tmp),
            "empty stub",
        )
        expect_fail(
            "G-ENG missing file",
            gate_eng([{"id": "E2", "pillar": "algo_qa", "phase": 1, "status": "implemented", "artifact_path": "nope.rs", "verify_check": "ok"}], 1, tmp),
            "missing artifact",
        )
        # G-ENG phased exclusion
        planned_errs = gate_eng(
            [{"id": "E3", "pillar": "visual", "phase": 2, "status": "planned", "artifact_path": "nope.rs", "verify_check": "ok"}],
            1,
            tmp,
        )
        assert not planned_errs, f"planned future item should be ignored: {planned_errs}"
        results.append("PASS G-ENG planned phase>current excluded")

        # G-CHRON negative cases
        expect_fail(
            "G-CHRON cycle",
            gate_chron([
                {"id": "C1", "era": 1, "prereq_ids": ["C2"], "title_zh": "甲", "desc_zh": "修仓十石。", "cue_zh": ""},
                {"id": "C2", "era": 1, "prereq_ids": ["C1"], "title_zh": "乙", "desc_zh": "浚渠百步。", "cue_zh": ""},
            ], banned),
            "cyclic",
        )
        expect_fail(
            "G-CHRON future dep",
            gate_chron([
                {"id": "D1", "era": 1, "prereq_ids": ["D2"], "title_zh": "甲", "desc_zh": "修仓十石。", "cue_zh": ""},
                {"id": "D2", "era": 2, "prereq_ids": [], "title_zh": "乙", "desc_zh": "冶铜百斤。", "cue_zh": ""},
            ], banned),
            "future item",
        )
        expect_fail(
            "G-CHRON anachronism",
            gate_chron([{"id": "A1", "era": 1, "prereq_ids": [], "title_zh": "摊丁入亩", "desc_zh": "赋税折银十两。", "cue_zh": ""}], banned),
            "摊丁入亩",
        )
        expect_fail(
            "G-CHRON near-east",
            gate_chron([{"id": "A2", "era": 1, "prereq_ids": [], "title_zh": "祭台", "desc_zh": "建ziggurat高坛三丈。", "cue_zh": ""}], banned),
            "ziggurat",
        )

        # G-CONS negative cases
        expect_fail(
            "G-CONS bad account",
            gate_cons([{"id": "K1", "pillar": "gameplay", "category": "ECON", "source_account": "MagicSpawn", "sink_account": "Granary", "rust_test_fn": "real_fn"}], {"real_fn"}),
            "MagicSpawn",
        )
        expect_fail(
            "G-CONS missing rust_test_fn",
            gate_cons([{"id": "K2", "pillar": "gameplay", "category": "ECON", "source_account": "Granary", "sink_account": "Estate", "rust_test_fn": "ghost_test_fn"}], {"real_fn"}),
            "ghost_test_fn",
        )

        # G-DEAI negative cases
        v3 = tmp / "v3"
        v3.mkdir()
        _make_fake_glb(v3 / "bad_gloss.glb", "rammed_earth", 0.25, [0.9, 0.0, 0.0])
        gp = tmp / "godot"
        gp.mkdir()
        (gp / "bad.gd").write_text("var x = AudioStreamInteractive.new()\n", encoding="utf-8")
        bm = tmp / "audio_bayin_manifest.json"
        bm.write_text(json.dumps({
            "tracks": [
                {"id": "t1", "bus": "music", "loop_seam_delta": 0.19, "true_peak_dbtp": -0.2, "lufs": -10.0, "spatial_3d": True, "channels": 2}
            ]
        }), encoding="utf-8")
        deai_errs, _ = gate_deai(
            [
                {"id": "P1", "category": "TECH", "title_zh": "赋税", "desc_zh": "赋能闭环参考Vic3开凿渭水支渠灌溉百亩旱田增二十石。", "cue_zh": ""},
                {"id": "P2", "category": "TECH", "title_zh": "灌渠", "desc_zh": "开凿渭水支渠灌溉百亩旱田增二十石并设水官。", "cue_zh": ""},
                {"id": "P3", "category": "TECH", "title_zh": "灌渠", "desc_zh": "开凿渭水支渠灌溉百亩旱田增三十石并设水官。", "cue_zh": ""},
            ],
            banned,
            current_phase=1,
            v3_dir=v3,
            atlas_dir=tmp / "none",
            bayin_manifest=bm,
            godot_dir=gp,
        )
        for tok in ("roughness", "emissiveFactor", "AudioStreamInteractive", "loop_seam_delta", "true_peak_dbtp", "lufs", "mono", "[SLOP]", "[WALL]", "[JACCARD]"):
            expect_fail(f"G-DEAI {tok}", deai_errs, tok)

    for r in results:
        print(r)
    print(f"V4_CI_GATES_SELF_TEST_PASS ({len(results)}/{len(results)} negative/phased assertions)")
    return 0


def run_gates(registry_path: Path, banned_path: Path, current_phase: int) -> int:
    reg = json.loads(registry_path.read_text(encoding="utf-8"))
    banned = psl.load_banned_terms(banned_path)
    items = [it for it in reg.get("items", []) if int(it.get("phase", 99)) <= current_phase]
    rust_fns = index_rust_functions(DEFAULT_CRATES_DIR)

    count_errs = check_phase_counts(items, current_phase)
    uniq_errs = gate_uniq(items)
    eng_errs = gate_eng(items, current_phase, ROOT)
    chron_errs = gate_chron(items, banned)
    cons_errs = gate_cons(items, rust_fns)
    deai_errs, worst_j = gate_deai(items, banned, current_phase=current_phase)

    gates = [
        ("COUNT", count_errs),
        ("G-UNIQ", uniq_errs),
        ("G-ENG", eng_errs),
        ("G-CHRON", chron_errs),
        ("G-CONS", cons_errs),
        ("G-DEAI", deai_errs),
    ]
    total_errs = 0
    print(f"=== V4 CI GATES (phase={current_phase}, items={len(items)}, rust_fns={len(rust_fns)}, worst_jaccard={worst_j:.3f}) ===")
    for name, errs in gates:
        status = "PASS" if not errs else f"FAIL ({len(errs)})"
        print(f"  {name:8s}: {status}")
        for e in errs:
            print(f"    {e}")
        total_errs += len(errs)

    if total_errs:
        print(f"V4_CI_GATES_FAIL phase={current_phase} errors={total_errs}", file=sys.stderr)
        return 1
    print(f"V4_CI_GATES_PASS phase={current_phase} items={len(items)} errors=0")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", type=int, default=0)
    parser.add_argument("--check-all", action="store_true")
    parser.add_argument("--registry", type=Path, default=DEFAULT_REGISTRY_JSON)
    parser.add_argument("--banned", type=Path, default=DEFAULT_BANNED_TOML)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        return run_self_test()
    if args.check_all:
        reg = json.loads(args.registry.read_text(encoding="utf-8"))
        max_phase = max((int(it.get("phase", 0)) for it in reg.get("items", [])), default=0)
        return run_gates(args.registry, args.banned, max_phase)
    return run_gates(args.registry, args.banned, args.phase)


if __name__ == "__main__":
    raise SystemExit(main())
