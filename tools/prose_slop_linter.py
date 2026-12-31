#!/usr/bin/env python3
"""Three-stage prose de-AI linter and pairwise character 3-gram Jaccard checker.

Stages:
  1. AI-slop cliché scan (from data/banned_terms.toml `ai_cliches_zh`).
  2. Competitor / fourth-wall term scan (from data/banned_terms.toml `competitor_terms`).
  3. 史笔简牍体 conciseness & concrete-grounding check (non-empty, bounded length,
     at least one numeric/unit/code/proper-artifact marker).
Plus:
  - Pairwise character 3-gram Jaccard similarity check within each category (<= max_jaccard).
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import tomllib
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_BANNED = ROOT / "data" / "banned_terms.toml"
CONCRETE_RE = re.compile(
    r"[0-9]|[一二三四五六七八九十百千万亿两]|[谷盐铜铁丝漆玉马车简石斗钱人季年户郡关仓渡契鼎钟磬鼓埙笛瑟]"
    r"|[A-Za-z_][A-Za-z0-9_./:-]{2,}"
)
STRIP_PUNCT_RE = re.compile(r"[\s，。；：、！？（）()《》「」『』“”\"'·—\-–/,.;:!?\[\]{}]")
MAX_DESC_LEN = 120
MIN_DESC_LEN = 8
DEFAULT_MAX_JACCARD = 0.65


def load_banned_terms(path: Path = DEFAULT_BANNED) -> dict:
    with path.open("rb") as f:
        return tomllib.load(f)


def normalize_for_ngram(text: str) -> str:
    return STRIP_PUNCT_RE.sub("", text).lower()


def char_ngrams(text: str, n: int = 3) -> set[str]:
    s = normalize_for_ngram(text)
    if len(s) < n:
        return {s} if s else set()
    return {s[i : i + n] for i in range(len(s) - n + 1)}


def jaccard(a: set[str], b: set[str]) -> float:
    if not a and not b:
        return 0.0
    union = len(a | b)
    return len(a & b) / union if union else 0.0


def _contains_term(text: str, term: str) -> bool:
    if term.isascii():
        return re.search(rf"(?<![A-Za-z0-9_]){re.escape(term)}(?![A-Za-z0-9_])", text, re.I) is not None
    return term in text


def lint_item_prose(item: dict, banned: dict) -> list[str]:
    errors: list[str] = []
    item_id = str(item.get("id", "<missing>"))
    title = str(item.get("title_zh", ""))
    desc = str(item.get("desc_zh", ""))
    cue = str(item.get("cue_zh", ""))
    combined = " ".join(part for part in (title, desc, cue) if part)

    whitelist = {
        (w.get("item_id"), str(w.get("term", "")).lower())
        for w in banned.get("whitelist_replace", [])
    }

    # Stage 1: AI-slop clichés
    for term in banned.get("ai_cliches_zh", []):
        if (item_id, term.lower()) in whitelist:
            continue
        if _contains_term(combined, term):
            errors.append(f"[SLOP] {item_id}: contains AI cliché '{term}'")

    # Stage 2: Competitor / fourth-wall terms
    for term in banned.get("competitor_terms", []):
        if (item_id, term.lower()) in whitelist:
            continue
        if _contains_term(combined, term):
            errors.append(f"[WALL] {item_id}: contains competitor/fourth-wall term '{term}'")

    # Stage 3: 史笔简牍体 conciseness & concrete-grounding check
    desc_clean = desc.strip()
    if len(desc_clean) < MIN_DESC_LEN:
        errors.append(f"[STYLE] {item_id}: desc_zh too short ({len(desc_clean)} < {MIN_DESC_LEN})")
    elif len(desc_clean) > MAX_DESC_LEN:
        errors.append(f"[STYLE] {item_id}: desc_zh too verbose ({len(desc_clean)} > {MAX_DESC_LEN})")
    if not title.strip():
        errors.append(f"[STYLE] {item_id}: empty title_zh")
    if desc_clean and not CONCRETE_RE.search(desc_clean):
        errors.append(f"[STYLE] {item_id}: desc_zh lacks concrete number/unit/artifact marker")
    if desc_clean.count("，") + desc_clean.count("。") + desc_clean.count("；") > 8:
        errors.append(f"[STYLE] {item_id}: desc_zh has excessive clauses (>8 punctuation breaks)")

    return errors


GAMEPLAY_TECH_UNIT_RE = re.compile(r"\d+\s*(?:bps|px|ms|Hz)\b", re.I)


def check_category_jaccard(
    items: list[dict],
    max_jaccard: float = DEFAULT_MAX_JACCARD,
) -> tuple[list[str], float]:
    by_cat: dict[str, list[tuple[str, set[str]]]] = defaultdict(list)
    seen_desc: dict[str, str] = {}
    errors: list[str] = []
    worst = 0.0
    for item in items:
        cat = str(item.get("category", "UNKNOWN"))
        item_id = str(item.get("id", "<missing>"))
        desc = str(item.get("desc_zh", ""))
        norm_desc = normalize_for_ngram(desc)
        if norm_desc:
            if norm_desc in seen_desc:
                errors.append(f"[DUP] {item_id}: exact duplicate desc_zh with {seen_desc[norm_desc]}")
            else:
                seen_desc[norm_desc] = item_id
        by_cat[cat].append((item_id, char_ngrams(desc, 3)))

    for cat in sorted(by_cat):
        entries = by_cat[cat]
        for i in range(len(entries)):
            id_a, ng_a = entries[i]
            for j in range(i + 1, len(entries)):
                id_b, ng_b = entries[j]
                sim = jaccard(ng_a, ng_b)
                if sim > worst:
                    worst = sim
                if sim > max_jaccard:
                    errors.append(
                        f"[JACCARD] {cat}: {id_a} vs {id_b} 3-gram Jaccard={sim:.3f} > {max_jaccard:.2f}"
                    )
    return errors, worst


def lint_items(
    items: list[dict],
    banned: dict,
    max_jaccard: float = DEFAULT_MAX_JACCARD,
) -> tuple[list[str], float]:
    errors: list[str] = []
    for item in items:
        errors.extend(lint_item_prose(item, banned))
        if item.get("pillar") == "gameplay" and int(item.get("phase", 0)) >= 2:
            desc = str(item.get("desc_zh", ""))
            if GAMEPLAY_TECH_UNIT_RE.search(desc):
                errors.append(f"[UNIT] {item.get('id', '<missing>')}: gameplay desc_zh leaks engineering unit")
    j_errs, worst = check_category_jaccard(items, max_jaccard=max_jaccard)
    errors.extend(j_errs)
    return errors, worst


def run_self_test() -> int:
    banned = load_banned_terms(DEFAULT_BANNED)
    cases = [
        ("ai_cliche", {"id": "T1", "category": "ECON", "title_zh": "新法", "desc_zh": "此法赋能漕运闭环并增谷10石。", "cue_zh": ""}, "[SLOP]"),
        ("competitor", {"id": "T2", "category": "ECON", "title_zh": "税法", "desc_zh": "参考Vic3市场机制征收10钱。", "cue_zh": ""}, "[WALL]"),
        ("too_long", {"id": "T3", "category": "ECON", "title_zh": "长句", "desc_zh": "谷" * 130, "cue_zh": ""}, "[STYLE]"),
        ("too_short", {"id": "T4", "category": "ECON", "title_zh": "短", "desc_zh": "无说明", "cue_zh": ""}, "[STYLE]"),
    ]
    for name, item, expected_tag in cases:
        errs = lint_item_prose(item, banned)
        if not any(expected_tag in e for e in errs):
            print(f"SELF-TEST FAIL ({name}): expected {expected_tag}, got {errs}", file=sys.stderr)
            return 1
    dup_errs, worst = check_category_jaccard([
        {"id": "A", "category": "TECH", "desc_zh": "开凿渭水支渠灌溉百亩旱田，年增粟米二十石。"},
        {"id": "B", "category": "TECH", "desc_zh": "开凿渭水支渠灌溉百亩旱田，年增粟米三十石。"},
    ])
    if not dup_errs or worst <= DEFAULT_MAX_JACCARD:
        print(f"SELF-TEST FAIL (jaccard): expected violation, got worst={worst:.3f}", file=sys.stderr)
        return 1
    clean = {"id": "OK", "category": "TECH", "title_zh": "陶窑护壁", "desc_zh": "以泥砌窑烧黑陶，省薪20%，降粮损150bps。", "cue_zh": "烟色转青"}
    if lint_item_prose(clean, banned):
        print(f"SELF-TEST FAIL (clean): unexpected errors {lint_item_prose(clean, banned)}", file=sys.stderr)
        return 1
    print(f"PROSE_LINTER_SELF_TEST_PASS (4 negative + 1 jaccard worst={worst:.3f} + 1 clean)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--banned", type=Path, default=DEFAULT_BANNED)
    parser.add_argument("--registry", type=Path, help="Compiled JSON registry path")
    parser.add_argument("--toml", type=Path, action="append", default=[], help="TOML registry file(s)")
    parser.add_argument("--max-jaccard", type=float, default=DEFAULT_MAX_JACCARD)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.self_test:
        return run_self_test()

    banned = load_banned_terms(args.banned)
    items: list[dict] = []
    if args.registry:
        data = json.loads(args.registry.read_text(encoding="utf-8"))
        items.extend(data.get("items", []))
    for tpath in args.toml:
        with tpath.open("rb") as f:
            items.extend(tomllib.load(f).get("items", []))
    if not items:
        print("No items supplied (use --toml, --registry, or --self-test).", file=sys.stderr)
        return 2

    errors, worst = lint_items(items, banned, max_jaccard=args.max_jaccard)
    if errors:
        for e in errors[:50]:
            print(e, file=sys.stderr)
        print(f"PROSE_LINTER_FAIL errors={len(errors)} worst_jaccard={worst:.3f}", file=sys.stderr)
        return 1
    print(f"PROSE_LINTER_PASS items={len(items)} worst_jaccard={worst:.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
