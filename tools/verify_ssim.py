#!/usr/bin/env python3
"""Deterministic SSIM visual-regression comparator for 12 fixed-camera renders (A7).

Usage:
  python3 -B tools/verify_ssim.py --baseline dir_a --candidate dir_b [--min-ssim 0.992]
  python3 -B tools/verify_ssim.py --self-test
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image


def _box_mean(img: np.ndarray, k: int = 11) -> np.ndarray:
    pad = k // 2
    padded = np.pad(img, ((pad, pad), (pad, pad)), mode="reflect")
    h, w = img.shape
    acc = np.zeros_like(img, dtype=np.float64)
    for dy in range(k):
        for dx in range(k):
            acc += padded[dy : dy + h, dx : dx + w]
    return acc / float(k * k)


def compute_ssim(a: np.ndarray, b: np.ndarray, mask: np.ndarray | None = None) -> float:
    """Computes windowed 11x11 luminance SSIM on two aligned RGB/L float32 images in [0, 1]."""
    if a.shape != b.shape:
        raise ValueError(f"Image shape mismatch: {a.shape} vs {b.shape}")
    if a.ndim == 3:
        la = (0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]).astype(np.float64)
        lb = (0.2126 * b[..., 0] + 0.7152 * b[..., 1] + 0.0722 * b[..., 2]).astype(np.float64)
    else:
        la = a.astype(np.float64)
        lb = b.astype(np.float64)
    c1 = 0.01 ** 2
    c2 = 0.03 ** 2
    k = min(11, la.shape[0], la.shape[1])
    if k % 2 == 0:
        k = max(1, k - 1)
    mu_a = _box_mean(la, k)
    mu_b = _box_mean(lb, k)
    var_a = np.maximum(0.0, _box_mean(la * la, k) - mu_a * mu_a)
    var_b = np.maximum(0.0, _box_mean(lb * lb, k) - mu_b * mu_b)
    cov = _box_mean(la * lb, k) - mu_a * mu_b
    num = (2.0 * mu_a * mu_b + c1) * (2.0 * cov + c2)
    den = (mu_a * mu_a + mu_b * mu_b + c1) * (var_a + var_b + c2)
    ssim_map = np.where(den > 0.0, num / den, 1.0)
    if mask is not None:
        valid = mask > 0.5
        return float(np.mean(ssim_map[valid])) if np.any(valid) else 1.0
    return float(np.mean(ssim_map))


def load_img(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0


def run_self_test() -> int:
    rng = np.random.default_rng(2026)
    base = rng.uniform(0.1, 0.9, (64, 64, 3)).astype(np.float32)
    tiny = np.clip(base + rng.normal(0.0, 0.002, base.shape).astype(np.float32), 0.0, 1.0)
    bad = np.clip(base + 0.35, 0.0, 1.0)
    localized = base.copy()
    localized[16:32, 16:32, :] = 0.0
    assert compute_ssim(base, base) == 1.0
    assert compute_ssim(base, tiny) >= 0.992
    assert compute_ssim(base, bad) < 0.85
    assert compute_ssim(base, localized) < 0.96
    print("VERIFY_SSIM_SELF_TEST_PASS")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--baseline", type=Path)
    ap.add_argument("--candidate", type=Path)
    ap.add_argument("--min-ssim", type=float, default=0.992)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()
    if args.self_test:
        return run_self_test()
    if not args.baseline or not args.candidate:
        ap.error("--baseline and --candidate are required unless --self-test is set")
    bfiles = sorted(args.baseline.glob("*.png"))
    if not bfiles:
        print(json.dumps({"min_ssim": args.min_ssim, "failed": 1, "error": "no baseline PNG files found", "frames": []}, indent=2))
        return 1
    report = []
    failed = 0
    for bfile in bfiles:
        cfile = args.candidate / bfile.name
        if not cfile.is_file():
            report.append({"file": bfile.name, "error": "missing candidate"})
            failed += 1
            continue
        score = compute_ssim(load_img(bfile), load_img(cfile))
        ok = score >= args.min_ssim
        if not ok:
            failed += 1
        report.append({"file": bfile.name, "ssim": round(score, 6), "pass": ok})
    print(json.dumps({"min_ssim": args.min_ssim, "failed": failed, "frames": report}, indent=2))
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
