#!/usr/bin/env python3
"""Independent decoded-OGG acoustic verifier for Phase 1 《八音》 audio pack.

Checks SHA-256, byte sizes, ffprobe sample rate & channel counts, finite PCM,
ebur128 integrated LUFS & true peak dBTP, loop seam delta, 100 ms RMS continuity,
spectral flatness (anti-white-noise), suite stem frame alignment, Zeng Houyi
dual-tone FFT split & inharmonic partials, and zero AudioStreamInteractive in godot-pre/.
"""

from __future__ import annotations

import hashlib
import json
import math
import re
import subprocess
import sys
from pathlib import Path

import numpy as np

SR = 44100
REPO_ROOT = Path(__file__).resolve().parent.parent
PACK_DIR = REPO_ROOT / "godot-pre" / "assets" / "packs" / "bayin_audio"
MANIFEST_PATH = PACK_DIR / "audio_bayin_manifest.json"
GODOT_DIR = REPO_ROOT / "godot-pre"


def ffprobe_stream(path: Path) -> tuple[int, int]:
    proc = subprocess.run(
        [
            "ffprobe", "-v", "error", "-select_streams", "a:0",
            "-show_entries", "stream=sample_rate,channels",
            "-of", "json", str(path),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    info = json.loads(proc.stdout)["streams"][0]
    return int(info["sample_rate"]), int(info["channels"])


def measure_ebur128(path: Path) -> tuple[float, float, float]:
    proc = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
        capture_output=True,
        text=True,
        check=True,
    )
    txt = proc.stderr
    m_i = re.findall(r"\bI:\s*(-?\d+(?:\.\d+)?)\s*LUFS", txt)
    m_tp = re.findall(r"\bPeak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", txt)
    m_m = re.findall(r"\bM:\s*(-?\d+(?:\.\d+)?)", txt)
    integ = float(m_i[-1]) if m_i else float("nan")
    tp = float(m_tp[-1]) if m_tp else float("nan")
    mom_vals = [float(v) for v in m_m if float(v) > -69.0]
    mom_max = max(mom_vals) if mom_vals else integ
    return integ, mom_max, tp


def decode_f32(path: Path, channels: int) -> np.ndarray:
    proc = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-acodec", "pcm_f32le",
         "-ac", str(channels), "-ar", str(SR), "-"],
        capture_output=True,
        check=True,
    )
    arr = np.frombuffer(proc.stdout, dtype="<f4").astype(np.float64)
    if channels > 1:
        arr = arr.reshape(-1, channels)
    return arr


def spectral_flatness(mono: np.ndarray) -> float:
    win = 2048
    hop = 1024
    w = np.hanning(win)
    vals = []
    for i in range(0, mono.shape[0] - win + 1, hop):
        p = np.abs(np.fft.rfft(mono[i : i + win] * w)) ** 2 + 1e-18
        mean_p = float(np.mean(p))
        if mean_p < 1e-12:
            continue
        vals.append(math.exp(float(np.mean(np.log(p)))) / mean_p)
    return float(np.mean(vals)) if vals else 0.0


def find_fft_peaks(mono: np.ndarray, top_k: int = 20) -> list[tuple[float, float]]:
    """Return sorted (freq_hz, mag_db_rel_peak) spectral peaks from early sustain."""
    # Analyze first 1.2 s after initial mallet transient (20 ms -> 1.22 s)
    i0 = int(0.02 * SR)
    n = min(mono.shape[0] - i0, 65536)
    seg = mono[i0 : i0 + n] * np.hanning(n)
    nfft = 131072
    mag = np.abs(np.fft.rfft(seg, n=nfft))
    freqs = np.fft.rfftfreq(nfft, 1.0 / SR)
    peak_global = float(np.max(mag)) + 1e-12
    # Local maxima with min spacing ~18 Hz
    min_bins = max(1, int(18.0 / (SR / nfft)))
    peaks: list[tuple[float, float]] = []
    order = np.argsort(mag)[::-1]
    for idx in order:
        if idx == 0 or idx >= len(mag) - 1:
            continue
        if mag[idx] < mag[idx - 1] or mag[idx] < mag[idx + 1]:
            continue
        f = float(freqs[idx])
        if f < 80.0 or f > 8000.0:
            continue
        if any(abs(f - pf) < 18.0 for pf, _ in peaks):
            continue
        db = 20.0 * math.log10(float(mag[idx]) / peak_global)
        peaks.append((f, db))
        if len(peaks) >= top_k:
            break
    return peaks


def check_repo_no_interactive() -> list[str]:
    errs: list[str] = []
    exts = {".gd", ".tscn", ".tres", ".cfg", ".godot"}
    for path in sorted(GODOT_DIR.rglob("*")):
        if not path.is_file() or path.suffix not in exts:
            continue
        if ".godot" in path.parts:
            continue
        txt = path.read_text(encoding="utf-8", errors="ignore")
        if "AudioStreamInteractive" in txt:
            errs.append(f"Forbidden AudioStreamInteractive reference in {path.relative_to(REPO_ROOT)}")
    return errs


def main() -> int:
    errors: list[str] = []
    if not MANIFEST_PATH.exists():
        print(f"FAIL: missing manifest {MANIFEST_PATH}")
        return 1
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    if manifest.get("schema") != "htm-bayin-audio-manifest-v1":
        errors.append(f"Invalid schema: {manifest.get('schema')}")

    assets = manifest.get("assets", {})
    ogg_files = sorted(PACK_DIR.glob("*.ogg"))
    if len(ogg_files) != 32 or len(assets) != 32:
        errors.append(f"Expected 32 OGG files & manifest entries, got {len(ogg_files)} files / {len(assets)} entries")

    cat_counts = {"music": 0, "ambience": 0, "sfx": 0}
    target_map = {"music": -16.0, "ambience": -20.0, "sfx": -18.0}
    expected_ch = {"music": 2, "ambience": 1, "sfx": 1}

    sui_pcm: np.ndarray | None = None
    gu_pcm: np.ndarray | None = None

    print("file                                 cat       ch   dur(s)   LUFS    dBTP     seam    rmsΔ    flat   status")
    print("-" * 108)
    for name, entry in sorted(assets.items()):
        path = PACK_DIR / entry["file"]
        cat = entry["category"]
        cat_counts[cat] = cat_counts.get(cat, 0) + 1
        asset_errs: list[str] = []

        if not path.exists():
            errors.append(f"{name}: missing file {path}")
            continue

        raw_bytes = path.read_bytes()
        sha = hashlib.sha256(raw_bytes).hexdigest()
        if sha != entry["sha256"]:
            asset_errs.append(f"sha256 mismatch")
        if len(raw_bytes) != entry["bytes"]:
            asset_errs.append(f"byte length mismatch ({len(raw_bytes)} != {entry['bytes']})")

        sr, ch = ffprobe_stream(path)
        if sr != SR:
            asset_errs.append(f"sample_rate={sr} != {SR}")
        if ch != expected_ch[cat]:
            asset_errs.append(f"channels={ch} != {expected_ch[cat]}")

        pcm = decode_f32(path, ch)
        if not np.all(np.isfinite(pcm)):
            asset_errs.append("non-finite PCM")
        if pcm.size == 0:
            asset_errs.append("empty PCM")

        integ, mom_max, tp = measure_ebur128(path)
        lufs_check = integ if math.isfinite(integ) and integ > -60.0 else mom_max
        target = target_map[cat]
        if not math.isfinite(lufs_check) or abs(lufs_check - target) > 1.0:
            asset_errs.append(f"LUFS {lufs_check:.2f} outside {target:.1f}+/-1.0")
        if not math.isfinite(tp) or tp > -1.0:
            asset_errs.append(f"true peak {tp:.2f} > -1.0 dBTP")

        seam = 0.0
        rms_delta = 0.0
        if entry["loop"]:
            if ch == 2:
                seam = float(np.max(np.abs(pcm[-1] - pcm[0])))
            else:
                seam = float(abs(pcm[-1] - pcm[0]))
            w = min(int(0.1 * SR), pcm.shape[0] // 4)
            r0 = float(np.sqrt(np.mean(pcm[:w] ** 2)))
            r1 = float(np.sqrt(np.mean(pcm[-w:] ** 2)))
            r_mean = float(np.sqrt(np.mean(pcm ** 2))) + 1e-9
            rms_delta = abs(r1 - r0)
            if seam >= 0.01:
                asset_errs.append(f"loop_seam_delta={seam:.5f} >= 0.01")
            if rms_delta > max(0.08, 0.75 * r_mean):
                asset_errs.append(f"100ms RMS jump={rms_delta:.5f} (mean={r_mean:.5f})")

        mono = np.mean(pcm, axis=1) if ch == 2 else pcm
        flat = spectral_flatness(mono)
        if cat == "ambience" and flat >= 0.35:
            asset_errs.append(f"spectral_flatness={flat:.4f} >= 0.35 (white-noise risk)")

        if name == "sfx_bianzhong_sui":
            sui_pcm = mono
        elif name == "sfx_bianzhong_gu":
            gu_pcm = mono

        status = "PASS" if not asset_errs else "FAIL(" + "; ".join(asset_errs) + ")"
        for e in asset_errs:
            errors.append(f"{name}: {e}")
        dur = pcm.shape[0] / SR
        print(
            f"{entry['file']:36s} {cat:9s} {ch:2d}  {dur:6.2f}  {lufs_check:6.2f}  {tp:6.2f}  "
            f"{seam:7.5f}  {rms_delta:6.4f}  {flat:6.4f}  {status}"
        )

    if cat_counts != {"music": 18, "ambience": 6, "sfx": 8}:
        errors.append(f"Category counts mismatch: {cat_counts}")

    # Suite frame-count alignment check
    for suite_id, sdata in sorted(manifest.get("suites", {}).items()):
        frame_counts = set()
        for stem_name, fname in sdata.get("stems", {}).items():
            key = Path(fname).stem
            if key not in assets:
                errors.append(f"Suite {suite_id} missing stem {fname}")
                continue
            frame_counts.add(assets[key]["frame_count"])
        if len(frame_counts) != 1:
            errors.append(f"Suite {suite_id} mismatched stem frame counts: {frame_counts}")
        else:
            print(f"[SUITE] {suite_id:24s} aligned exact frame_count={next(iter(frame_counts))} bpm={sdata['bpm']} bars={sdata['bars']}")

    # Zeng Houyi dual-tone FFT check
    if sui_pcm is None or gu_pcm is None:
        errors.append("Missing sfx_bianzhong_sui or sfx_bianzhong_gu for FFT check")
    else:
        sui_peaks = find_fft_peaks(sui_pcm, top_k=24)
        gu_peaks = find_fft_peaks(gu_pcm, top_k=24)
        # Lowest strong peak (>= -12 dB) is fundamental
        f_sui = min((f for f, db in sui_peaks if db >= -12.0), default=0.0)
        f_gu = min((f for f, db in gu_peaks if db >= -12.0), default=0.0)
        ratio = (f_gu / f_sui) if f_sui > 0.0 else 0.0
        inharmonics = []
        for f, db in sui_peaks:
            if db < -30.0 or f <= f_sui * 1.1:
                continue
            mult = f / f_sui
            nearest_int = round(mult)
            if abs(mult - nearest_int) > 0.03:
                inharmonics.append((round(f, 1), round(mult, 3), round(db, 1)))
        print(f"[FFT] Zeng Houyi sui f0={f_sui:.2f} Hz, gu f0={f_gu:.2f} Hz, ratio={ratio:.4f} (expected 1.18-1.27)")
        print(f"[FFT] Inharmonic partials (> -30 dB): {len(inharmonics)} -> {inharmonics[:6]}")
        if not (1.18 <= ratio <= 1.27):
            errors.append(f"Zeng Houyi dual-tone ratio {ratio:.4f} outside [1.18, 1.27]")
        if len(inharmonics) < 3:
            errors.append(f"Zeng Houyi sui has only {len(inharmonics)} inharmonic partials (< 3)")

    # Zero AudioStreamInteractive static scan
    interactive_errs = check_repo_no_interactive()
    errors.extend(interactive_errs)
    if not interactive_errs:
        print("[STATIC] godot-pre/ AudioStreamInteractive occurrences: 0 (PASS)")

    if errors:
        print("\nVERIFICATION FAILED:")
        for err in errors:
            print(f"  - {err}")
        return 1
    print("\nALL BAYIN AUDIO VERIFICATION CHECKS PASSED (32/32 OGG, 0 errors).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
