#!/usr/bin/env python3
"""Deterministic offline physical-model synthesis pipeline for 《八音》 (Phase 1).

Zero scipy/external Python deps: pure Python 3.12 stdlib + numpy + ffmpeg.
Produces 32 bit-exact CC0-1.0 OGG Vorbis assets in godot-pre/assets/packs/bayin_audio/:
  - 18 stereo bar-aligned music loops (44.1 kHz, -16.0 +/- 1.0 LUFS, <= -1.0 dBTP)
  -  6 mono circular ambience beds   (44.1 kHz, -20.0 +/- 1.0 LUFS, <= -1.0 dBTP)
  -  8 mono physical-model SFX       (44.1 kHz, -18.0 +/- 1.0 LUFS, <= -1.0 dBTP)
Plus audio_bayin_manifest.json (schema "htm-bayin-audio-manifest-v1") and CREDITS.md,
with every acoustic metric re-measured from the final decoded OGG files via ffmpeg.
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import re
import subprocess
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

import numpy as np

SR = 44100
REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "godot-pre" / "assets" / "packs" / "bayin_audio"
MANIFEST_PATH = OUT_DIR / "audio_bayin_manifest.json"
CREDITS_PATH = OUT_DIR / "CREDITS.md"

# Chinese pentatonic (宫商角徵羽) frequencies in Hz (C4 = 261.63, D4 = 293.66, etc.)
def note_hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


# ---------------------------------------------------------------------------
# Pure-NumPy Circular DSP Primitives (Zero scipy)
# ---------------------------------------------------------------------------

def circular_fft_bandpass(x: np.ndarray, low_hz: float, high_hz: float, slope: float = 2.0) -> np.ndarray:
    """Wrap-continuous smooth FFT bandpass filter on a 1D signal."""
    n = x.shape[0]
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    eps = 1e-9
    h = np.ones_like(freqs, dtype=np.float64)
    if low_hz > 0.0:
        h *= 1.0 / np.sqrt(1.0 + (low_hz / np.maximum(freqs, eps)) ** (2.0 * slope))
        h[0] = 0.0
    if high_hz < SR * 0.499:
        h *= 1.0 / np.sqrt(1.0 + (freqs / max(high_hz, eps)) ** (2.0 * slope))
    spec = np.fft.rfft(x) * h
    return np.fft.irfft(spec, n=n)


def circular_fft_lowpass(x: np.ndarray, cutoff_hz: float, slope: float = 2.0) -> np.ndarray:
    n = x.shape[0]
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    h = 1.0 / np.sqrt(1.0 + (freqs / max(cutoff_hz, 1.0)) ** (2.0 * slope))
    return np.fft.irfft(np.fft.rfft(x) * h, n=n)


def circular_fft_peaking(x: np.ndarray, center_hz: float, q: float, gain_db: float) -> np.ndarray:
    """Smooth parametric peaking EQ in frequency domain (wrap-continuous)."""
    if abs(gain_db) < 1e-4:
        return x
    n = x.shape[0]
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    gain_lin = 10.0 ** (gain_db / 20.0)
    bw = max(center_hz / max(q, 0.25), 5.0)
    bell = np.exp(-0.5 * ((freqs - center_hz) / (bw * 0.5)) ** 2)
    h = 1.0 + (gain_lin - 1.0) * bell
    return np.fft.irfft(np.fft.rfft(x) * h, n=n)


def paulownia_body(x: np.ndarray) -> np.ndarray:
    """Paulownia (梧桐) soundboard multi-peak cavity resonance for Gu-se."""
    y = x.copy()
    for f_res, q, gdb in ((140.0, 2.8, 7.5), (290.0, 3.2, 6.0), (520.0, 3.6, 4.5), (980.0, 3.0, 3.5)):
        y = circular_fft_peaking(y, f_res, q, gdb)
    return circular_fft_lowpass(y, 5800.0, slope=2.0)


def shaped_noise_burst(rng: np.random.Generator, n: int, low_hz: float, high_hz: float, env: np.ndarray) -> np.ndarray:
    raw = rng.standard_normal(n)
    filt = circular_fft_bandpass(raw, low_hz, high_hz, slope=2.0)
    peak = float(np.max(np.abs(filt))) + 1e-9
    return (filt / peak) * env


def equal_power_loop(buf: np.ndarray, xfade_sec: float = 2.0) -> np.ndarray:
    """Circular equal-power sin/cos crossfade from tail[N:N+X] into head[0:X].

    Supports shape (N+X,) mono or (N+X, 2) stereo. Produces length N with zero
    artificial fade-to-zero discontinuity.
    """
    x = int(round(xfade_sec * SR))
    n = buf.shape[0] - x
    if x <= 0 or n <= x:
        raise ValueError(f"Buffer length {buf.shape[0]} too short for xfade {x}")
    theta = np.linspace(0.0, 0.5 * np.pi, x, endpoint=False)
    s = np.sin(theta)
    c = np.cos(theta)
    out = buf[:n].copy()
    if out.ndim == 2:
        out[:x] = buf[:x] * s[:, None] + buf[n : n + x] * c[:, None]
    else:
        out[:x] = buf[:x] * s + buf[n : n + x] * c
    return out


def align_loop_to_min_slope(sig: np.ndarray, search_samples: int = 2205) -> np.ndarray:
    """Circularly rotate a seamless periodic loop to a natural zero-slope crossing.

    Preserves every sample, frequency, and RMS energy without any fade-to-zero.
    """
    n = sig.shape[0]
    w = min(search_samples, n // 4)
    if sig.ndim == 2:
        diffs = np.max(np.abs(sig[:w] - np.roll(sig, 1, axis=0)[:w]), axis=1)
    else:
        diffs = np.abs(sig[:w] - np.roll(sig, 1)[:w])
    best_k = int(np.argmin(diffs))
    return np.roll(sig, -best_k, axis=0)


def apply_shared_loop_alignment(tracks: dict[str, np.ndarray], offset_samples: int, search_samples: int = 11025) -> dict[str, np.ndarray]:
    """Rotate all stems in a suite by the exact same sample shift so inter-stem sync stays locked."""
    shifted = {k: np.roll(v, -offset_samples, axis=0) for k, v in tracks.items()}
    # Search a short window across the sum of all stems' boundary steps
    first = next(iter(shifted.values()))
    w = min(search_samples, first.shape[0] // 8)
    worst = np.zeros(w, dtype=np.float64)
    for arr in shifted.values():
        prev = np.roll(arr, 1, axis=0)
        step = np.max(np.abs(arr[:w] - prev[:w]), axis=1)
        worst = np.maximum(worst, step)
    best_k = int(np.argmin(worst))
    return {k: np.roll(v, -best_k, axis=0) for k, v in shifted.items()}


def circular_early_reverb(stereo: np.ndarray, space: str) -> np.ndarray:
    """Wrap-continuous early-reflection hall convolution (prime-spaced taps)."""
    if space == "valley":
        # Open Yellow River valley: subtle wide canyon air
        taps = ((0.037, 0.14, 0.08), (0.067, 0.07, 0.13), (0.113, 0.09, 0.05),
                (0.179, 0.04, 0.07), (0.251, 0.05, 0.03))
        wet_lp = 3400.0
    elif space == "stone_chamber":
        # Ritual jade earth/stone altar chamber
        taps = ((0.017, 0.18, 0.10), (0.029, 0.10, 0.17), (0.047, 0.14, 0.09),
                (0.073, 0.08, 0.12), (0.109, 0.09, 0.06), (0.157, 0.06, 0.07),
                (0.223, 0.04, 0.04))
        wet_lp = 4200.0
    else:
        # Timber bronze-bell court hall (编钟礼堂)
        taps = ((0.019, 0.21, 0.12), (0.031, 0.12, 0.20), (0.053, 0.16, 0.11),
                (0.079, 0.10, 0.15), (0.127, 0.11, 0.07), (0.173, 0.07, 0.09),
                (0.239, 0.06, 0.05), (0.311, 0.04, 0.04))
        wet_lp = 4800.0

    wet_l = np.zeros(stereo.shape[0], dtype=np.float64)
    wet_r = np.zeros(stereo.shape[0], dtype=np.float64)
    for delay_s, gl, gr in taps:
        shift = int(round(delay_s * SR))
        wet_l += gl * np.roll(stereo[:, 0], shift) + gr * 0.35 * np.roll(stereo[:, 1], shift + 7)
        wet_r += gr * np.roll(stereo[:, 1], shift) + gl * 0.35 * np.roll(stereo[:, 0], shift + 11)
    wet_l = circular_fft_lowpass(wet_l, wet_lp, slope=1.5)
    wet_r = circular_fft_lowpass(wet_r, wet_lp, slope=1.5)
    out = stereo.copy()
    out[:, 0] += wet_l * 0.62
    out[:, 1] += wet_r * 0.62
    return out


def pan_add(stereo: np.ndarray, start_idx: int, mono: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
    """Add mono event into stereo buffer with constant-power pan and modulo wrap."""
    n_total = stereo.shape[0]
    angle = (max(-1.0, min(1.0, pan)) + 1.0) * 0.25 * np.pi
    gl = gain * math.cos(angle)
    gr = gain * math.sin(angle)
    m = mono.shape[0]
    idx = start_idx % n_total
    if idx + m <= n_total:
        stereo[idx : idx + m, 0] += gl * mono
        stereo[idx : idx + m, 1] += gr * mono
    else:
        first = n_total - idx
        stereo[idx:n_total, 0] += gl * mono[:first]
        stereo[idx:n_total, 1] += gr * mono[:first]
        rem = m - first
        if rem > n_total:
            mono_wrap = mono[first:]
            for k in range(0, rem, n_total):
                chunk = mono_wrap[k : k + n_total]
                stereo[: chunk.shape[0], 0] += gl * chunk
                stereo[: chunk.shape[0], 1] += gr * chunk
        else:
            stereo[:rem, 0] += gl * mono[first:]
            stereo[:rem, 1] += gr * mono[first:]


def mono_add(buf: np.ndarray, start_idx: int, sig: np.ndarray, gain: float = 1.0) -> None:
    """Add mono event into mono buffer with modulo wrap."""
    n_total = buf.shape[0]
    m = sig.shape[0]
    idx = start_idx % n_total
    if idx + m <= n_total:
        buf[idx : idx + m] += gain * sig
    else:
        first = n_total - idx
        buf[idx:n_total] += gain * sig[:first]
        rem = m - first
        buf[:rem] += gain * sig[first : first + min(rem, n_total)]


# ---------------------------------------------------------------------------
# 《八音》 Physical Instrument Models
# ---------------------------------------------------------------------------

def bianzhong_strike(
    rng: np.random.Generator,
    f_sui: float,
    dur: float = 3.6,
    mode: str = "sui",
    interval_semitones: int = 4,
    vel: float = 1.0,
) -> np.ndarray:
    """Zeng Houyi dual-tone bronze elliptical shell modal synthesis.

    Orthogonal quadrupole doublet modes:
      - sui (正鼓音): strikes front face, suppresses gu family by -21 dB
      - gu  (侧鼓音): strikes side ridge, excites f_gu = f_sui * 2^(interval/12),
                      suppresses sui family by -21 dB
    """
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    f_gu = f_sui * (2.0 ** (interval_semitones / 12.0))
    ratios = (1.000, 1.996, 2.758, 3.012, 4.115, 5.402, 6.720)
    amps_base = (1.00, 0.42, 0.30, 0.23, 0.14, 0.085, 0.045)
    gamma0 = 0.85

    sui_gain = 1.0 if mode == "sui" else 10.0 ** (-21.0 / 20.0)
    gu_gain = 1.0 if mode == "gu" else 10.0 ** (-21.0 / 20.0)

    sig = np.zeros(n, dtype=np.float64)
    for fam_f, fam_g in ((f_sui, sui_gain), (f_gu, gu_gain)):
        for idx, (r, a) in enumerate(zip(ratios, amps_base)):
            f_k = fam_f * r
            if f_k >= SR * 0.45:
                continue
            df = float(rng.uniform(0.35, 1.30)) * (1.0 + 0.12 * idx)
            gamma = gamma0 * ((f_k / max(fam_f, 40.0)) ** 0.85) * (1.0 if fam_f < 400.0 else 1.15)
            ph1 = float(rng.uniform(0.0, 2.0 * np.pi))
            ph2 = float(rng.uniform(0.0, 2.0 * np.pi))
            # Slight metallic strike attack envelope (no hard click step)
            atk = 1.0 - np.exp(-t / (0.0022 + 0.0005 * idx))
            env = atk * np.exp(-gamma * t)
            doublet = 0.58 * np.sin(2.0 * np.pi * f_k * t + ph1) + 0.42 * np.sin(2.0 * np.pi * (f_k + df) * t + ph2)
            sig += fam_g * a * env * doublet

    # Leather-wrapped wooden mallet burst (280-2600 Hz, ~8 ms)
    m_len = min(n, int(0.012 * SR))
    mt = np.arange(m_len, dtype=np.float64) / SR
    m_env = np.exp(-((mt - 0.0025) / 0.0032) ** 2)
    mallet = shaped_noise_burst(rng, m_len, 280.0, 2600.0, m_env) * (0.34 if mode == "sui" else 0.42)
    sig[:m_len] += mallet
    # Smooth end release so finite SFX never pops
    tail = min(n // 8, int(0.04 * SR))
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    peak = float(np.max(np.abs(sig))) + 1e-9
    return (sig / peak) * vel


def bianqing_strike(rng: np.random.Generator, f0: float, dur: float = 2.0, vel: float = 1.0) -> np.ndarray:
    """Sibin limestone bar chime free-free transverse bending modes."""
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    base_ratios = (1.000, 2.756, 5.404, 8.933)
    amps = (1.00, 0.38, 0.17, 0.075)
    sig = np.zeros(n, dtype=np.float64)
    for idx, (r, a) in enumerate(zip(base_ratios, amps)):
        jitter = 1.0 if idx == 0 else float(rng.uniform(0.988, 1.012))
        f_k = f0 * r * jitter
        if f_k >= SR * 0.46:
            continue
        gamma = (1.45 if f0 < 600 else 1.85) * ((f_k / f0) ** 0.80)
        atk = 1.0 - np.exp(-t / 0.0011)
        ph = float(rng.uniform(0.0, 2.0 * np.pi))
        beat = float(rng.uniform(0.5, 1.8))
        sig += a * atk * np.exp(-gamma * t) * (
            0.78 * np.sin(2.0 * np.pi * f_k * t + ph) + 0.22 * np.sin(2.0 * np.pi * (f_k + beat) * t + ph * 0.7)
        )
    # Horn/hardwood mallet impulse (1200-6500 Hz)
    m_len = min(n, int(0.008 * SR))
    mt = np.arange(m_len, dtype=np.float64) / SR
    m_env = np.exp(-mt / 0.0018)
    sig[:m_len] += shaped_noise_burst(rng, m_len, 1200.0, 6500.0, m_env) * 0.36
    tail = min(n // 8, int(0.03 * SR))
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return (sig / (float(np.max(np.abs(sig))) + 1e-9)) * vel


def gudi_note(rng: np.random.Generator, f0: float, dur: float = 2.0, vel: float = 1.0, urgent: bool = False) -> np.ndarray:
    """Jiahu bone flute: air-jet turbulence, chiff, rising scoop, delayed vibrato."""
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    # Rising pitch scoop (-22 cents, 30 ms) + delayed 4.8 Hz vibrato + microtonal breath drift
    scoop_cents = -22.0 * np.exp(-t / 0.030)
    vib_depth = 11.0 if not urgent else 15.0
    vib_onset = np.clip((t - 0.16) / 0.22, 0.0, 1.0)
    vib_rate = 4.8 if not urgent else 5.6
    drift = circular_fft_lowpass(rng.standard_normal(n), 3.2, slope=2.0)
    drift = (drift / (float(np.std(drift)) + 1e-9)) * 4.5
    cents = scoop_cents + vib_onset * vib_depth * np.sin(2.0 * np.pi * vib_rate * t) + drift
    f_inst = f0 * (2.0 ** (cents / 1200.0))
    phase = 2.0 * np.pi * np.cumsum(f_inst) / SR

    # Cylindrical bore odd/even formant bank
    body = np.zeros(n, dtype=np.float64)
    harm_amps = (1.00, 0.44, 0.28, 0.14, 0.075, 0.035)
    for k, a in enumerate(harm_amps, start=1):
        if k * f0 >= SR * 0.44:
            continue
        body += a * np.sin(k * phase + float(rng.uniform(-0.2, 0.2)))

    # Subtle breath amplitude swell
    atk_t = 0.035 if urgent else 0.085
    rel_t = 0.12 if urgent else 0.26
    env = np.minimum(t / atk_t, 1.0) * np.minimum((dur - t) / rel_t, 1.0)
    env = np.clip(env, 0.0, 1.0) ** 1.35
    trem = 1.0 + 0.06 * vib_onset * np.sin(2.0 * np.pi * vib_rate * t + 0.5)

    # Air-jet turbulence excitation + chiff transient
    chiff_env = np.exp(-t / 0.019) * np.minimum(t / 0.004, 1.0)
    chiff = shaped_noise_burst(rng, n, 1200.0, 4800.0, chiff_env) * 0.42
    breath = shaped_noise_burst(rng, n, max(700.0, f0 * 1.4), min(5200.0, f0 * 7.5), env * 0.13)
    sig = body * env * trem + chiff + breath
    return (sig / (float(np.max(np.abs(sig))) + 1e-9)) * vel


def xun_note(rng: np.random.Generator, f0: float, dur: float = 3.2, vel: float = 1.0) -> np.ndarray:
    """Ceramic xun vessel ocarina: Helmholtz cavity resonator with soft warm breath."""
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    scoop = -14.0 * np.exp(-t / 0.055)
    vib_on = np.clip((t - 0.25) / 0.35, 0.0, 1.0)
    cents = scoop + vib_on * 7.5 * np.sin(2.0 * np.pi * 4.2 * t)
    phase = 2.0 * np.pi * np.cumsum(f0 * (2.0 ** (cents / 1200.0))) / SR

    # Dominant warm fundamental, strongly damped 2nd/3rd harmonics
    cavity = (
        1.00 * np.sin(phase)
        + 0.16 * np.sin(2.0 * phase + 0.4)
        + 0.065 * np.sin(3.0 * phase + 1.1)
    )
    atk_t = min(0.22, dur * 0.28)
    rel_t = min(0.45, dur * 0.35)
    env = np.sin(0.5 * np.pi * np.clip(t / atk_t, 0.0, 1.0)) * np.sin(
        0.5 * np.pi * np.clip((dur - t) / rel_t, 0.0, 1.0)
    )
    breath = shaped_noise_burst(rng, n, max(200.0, f0 * 0.85), min(2800.0, f0 * 2.55), env * 0.20)
    sig = circular_fft_lowpass(cavity * env + breath, max(900.0, f0 * 4.2), slope=2.2)
    return (sig / (float(np.max(np.abs(sig))) + 1e-9)) * vel


def se_pluck(rng: np.random.Generator, f0: float, dur: float = 2.6, vel: float = 1.0) -> np.ndarray:
    """Ancient Gu-se silk zither: block Karplus-Strong waveguide + paulownia body."""
    n = int(round(dur * SR))
    period_f = SR / max(f0, 55.0)
    p = max(4, int(round(period_f)))
    # Initial silk-finger pluck burst (warmly bandpassed)
    exc = rng.uniform(-1.0, 1.0, p)
    exc = circular_fft_lowpass(exc, min(3200.0, max(900.0, f0 * 6.5)), slope=1.5)
    exc -= float(np.mean(exc))
    exc /= float(np.max(np.abs(exc))) + 1e-9

    # Block-wise KS iteration (one period per loop step: ~100x faster than sample loop)
    # Silk damping factor + mild dispersion via 3-tap FIR smoothing
    damp = 0.992 - 0.004 * min(1.0, f0 / 600.0)
    kernel = np.array([0.16, 0.68, 0.16], dtype=np.float64) * damp
    out = np.zeros(n, dtype=np.float64)
    state = exc.copy()
    pos = 0
    while pos < n:
        take = min(p, n - pos)
        out[pos : pos + take] = state[:take]
        # Circular 3-tap lowpass + mild stiffness phase shift
        ext = np.concatenate([state[-1:], state, state[:1]])
        state = np.convolve(ext, kernel, mode="valid")
        pos += take

    # Apply paulownia soundboard multi-peak body resonance
    body = paulownia_body(out)
    t = np.arange(n, dtype=np.float64) / SR
    body *= np.exp(-0.55 * t)
    tail = min(n // 8, int(0.03 * SR))
    body[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return (body / (float(np.max(np.abs(body))) + 1e-9)) * vel


def jiangu_hit(rng: np.random.Generator, f0: float = 82.0, dur: float = 1.4, vel: float = 1.0) -> np.ndarray:
    """Jiangu ceremonial drum: Bessel circular membrane modes + tension glide + wood barrel."""
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    bessel = (1.000, 1.593, 2.136, 2.295, 2.653, 2.918, 3.156)
    amps = (1.00, 0.44, 0.28, 0.22, 0.16, 0.12, 0.085)
    # Tension pitch glide (+14% -> 0%, 40 ms)
    glide = 1.0 + 0.14 * np.exp(-t / 0.040)
    base_phase = 2.0 * np.pi * np.cumsum(f0 * glide) / SR

    sig = np.zeros(n, dtype=np.float64)
    for idx, (r, a) in enumerate(zip(bessel, amps)):
        gamma = (2.6 if idx == 0 else 3.8 + idx * 1.45) * (0.9 + 0.15 * (f0 / 82.0))
        atk = 1.0 - np.exp(-t / 0.0022)
        ph = float(rng.uniform(0.0, 2.0 * np.pi))
        sig += a * atk * np.exp(-gamma * t) * np.sin(r * base_phase + ph)

    # Hollow wooden barrel cavity resonance
    cavity = 0.28 * np.exp(-4.2 * t) * np.sin(2.0 * np.pi * (f0 * 1.12) * t)
    cavity += 0.14 * np.exp(-6.5 * t) * np.sin(2.0 * np.pi * (f0 * 2.21) * t)
    # Thick leather beater impulse
    m_len = min(n, int(0.025 * SR))
    mt = np.arange(m_len, dtype=np.float64) / SR
    beater = shaped_noise_burst(rng, m_len, 65.0, 680.0, np.exp(-mt / 0.0055)) * 0.55
    sig += cavity
    sig[:m_len] += beater
    tail = min(n // 8, int(0.03 * SR))
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return (sig / (float(np.max(np.abs(sig))) + 1e-9)) * vel


# ---------------------------------------------------------------------------
# Artifact & Water Physical SFX Builders (Mono)
# ---------------------------------------------------------------------------

def sfx_tally_split(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    dur = 0.65
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    # Stage 1: pre-snap wood fiber creak + main hardwood crack at 0.08 s
    for onset, gain, scale in ((0.03, 0.32, 1.15), (0.085, 1.0, 1.0), (0.21, 0.48, 0.92)):
        i0 = int(onset * SR)
        m = n - i0
        tl = t[:m]
        crack_env = np.exp(-tl / 0.0065)
        wood = shaped_noise_burst(rng, m, 650.0, 3800.0, crack_env) * 0.56
        for f_res, q_amp, dec in ((360.0, 0.58, 19.0), (740.0, 0.46, 26.0), (1240.0, 0.34, 38.0), (2120.0, 0.22, 54.0)):
            wood += q_amp * np.exp(-dec * tl) * np.sin(2.0 * np.pi * f_res * scale * tl + float(rng.uniform(0, 6.28)))
        sig[i0:] += gain * wood
    tail = int(0.03 * SR)
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return sig


def sfx_clay_seal_stamp(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    dur = 0.55
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    # Cushioned thud into wet clay
    clay_f = 92.0 * (1.0 + 0.18 * np.exp(-t / 0.018))
    clay_ph = 2.0 * np.pi * np.cumsum(clay_f) / SR
    sig += 0.85 * np.exp(-16.0 * t) * np.sin(clay_ph)
    sig += 0.42 * np.exp(-26.0 * t) * np.sin(2.0 * np.pi * 195.0 * t + 0.5)
    # Soft clay squish burst + stone/jade rim tap
    sig += shaped_noise_burst(rng, n, 120.0, 880.0, np.exp(-t / 0.022)) * 0.48
    i_tap = int(0.014 * SR)
    m = n - i_tap
    tl = t[:m]
    sig[i_tap:] += 0.26 * np.exp(-34.0 * tl) * np.sin(2.0 * np.pi * 1420.0 * tl)
    sig[i_tap:] += 0.18 * np.exp(-44.0 * tl) * np.sin(2.0 * np.pi * 2380.0 * tl + 0.9)
    sig[i_tap:] += shaped_noise_burst(rng, m, 1600.0, 4200.0, np.exp(-tl / 0.011)) * 0.22
    tail = int(0.03 * SR)
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return sig


def sfx_bamboo_scroll(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    dur = 0.75
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    # Cascaded bamboo slats unrolling across a desk
    onsets = np.linspace(0.02, 0.54, 14) + rng.uniform(-0.010, 0.010, 14)
    for k, on in enumerate(np.clip(onsets, 0.005, 0.65)):
        i0 = int(on * SR)
        m = min(n - i0, int(0.11 * SR))
        tl = t[:m]
        f_b = float(rng.uniform(620.0, 1450.0))
        slat = (
            0.55 * np.exp(-48.0 * tl) * np.sin(2.0 * np.pi * f_b * tl)
            + 0.34 * np.exp(-68.0 * tl) * np.sin(2.0 * np.pi * (f_b * 1.93) * tl + 0.4)
            + shaped_noise_burst(rng, m, 1100.0, 4400.0, np.exp(-tl / 0.004)) * 0.45
        )
        sig[i0 : i0 + m] += slat * (0.55 + 0.45 * math.sin(math.pi * k / 13.0))
    # Silk cord brush formant
    brush_env = np.sin(math.pi * np.clip(t / 0.66, 0.0, 1.0)) ** 1.6
    sig += shaped_noise_burst(rng, n, 1400.0, 3900.0, brush_env) * 0.14
    tail = int(0.03 * SR)
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return sig


def minnaert_bubble(rng: np.random.Generator, f0: float, dur: float = 0.09) -> np.ndarray:
    """Minnaert acoustic water bubble with slight upward chirp."""
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    f_t = f0 * (1.0 + 0.16 * (1.0 - np.exp(-t / 0.025)))
    ph = 2.0 * np.pi * np.cumsum(f_t) / SR
    env = np.minimum(t / 0.002, 1.0) * np.exp(-t / max(0.008, 22.0 / max(f0, 200.0)))
    return env * np.sin(ph + float(rng.uniform(0, 6.28)))


def sfx_water_sluice(seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    dur = 1.4
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    sig = np.zeros(n, dtype=np.float64)
    # Heavy timber gate stick-slip groan
    groan_env = np.exp(-((t - 0.16) / 0.13) ** 2)
    f_groan = 112.0 + 18.0 * np.sin(2.0 * np.pi * 6.5 * t)
    g_ph = 2.0 * np.pi * np.cumsum(f_groan) / SR
    groan = (0.65 * np.sin(g_ph) + 0.35 * np.sin(2.0 * g_ph + 0.5) + 0.20 * np.sin(3.0 * g_ph)) * groan_env
    sig += groan * 0.42
    # Turbulent sluice channel surge (band-shaped, not white noise)
    surge_env = np.clip((t - 0.12) / 0.22, 0.0, 1.0) * np.exp(-np.maximum(0.0, t - 0.34) / 0.62)
    sig += shaped_noise_burst(rng, n, 140.0, 1450.0, surge_env) * 0.68
    sig += shaped_noise_burst(rng, n, 420.0, 2400.0, surge_env * 0.55) * 0.36
    # Cascading Minnaert bubble swarm
    for _ in range(52):
        onset = float(rng.uniform(0.18, 1.18))
        fb = float(rng.uniform(320.0, 1950.0))
        bub = minnaert_bubble(rng, fb, float(rng.uniform(0.045, 0.11)))
        i0 = int(onset * SR)
        m = min(bub.shape[0], n - i0)
        sig[i0 : i0 + m] += float(rng.uniform(0.06, 0.16)) * bub[:m]
    tail = int(0.05 * SR)
    sig[-tail:] *= np.cos(np.linspace(0.0, 0.5 * np.pi, tail)) ** 2
    return sig


# ---------------------------------------------------------------------------
# Natural Mono Ambience Acoustic Beds (12.0 s Circular Equal-Power Loops)
# ---------------------------------------------------------------------------

def _circular_lfo(n: int, cycles: int, phase: float = 0.0) -> np.ndarray:
    t = np.linspace(0.0, 2.0 * np.pi * cycles, n, endpoint=False)
    return 0.5 + 0.5 * np.sin(t + phase)


def _circular_formant_noise(rng: np.random.Generator, n: int, centers: list[tuple[float, float, float]]) -> np.ndarray:
    """Wrap-continuous resonant formant bed built from narrowband FFT peaks."""
    raw = rng.standard_normal(n)
    spec = np.fft.rfft(raw)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    h = np.zeros_like(freqs, dtype=np.float64)
    for fc, bw, w in centers:
        h += w * np.exp(-0.5 * ((freqs - fc) / max(bw, 8.0)) ** 2)
    y = np.fft.irfft(spec * h, n=n)
    return y / (float(np.std(y)) + 1e-9)


def _bird_call(rng: np.random.Generator, f_start: float, f_end: float, dur: float = 0.24) -> np.ndarray:
    n = int(round(dur * SR))
    t = np.arange(n, dtype=np.float64) / SR
    ft = f_start + (f_end - f_start) * (t / dur) + 95.0 * np.sin(2.0 * np.pi * 16.0 * t)
    ph = 2.0 * np.pi * np.cumsum(ft) / SR
    env = np.sin(np.pi * t / dur) ** 1.8
    return env * (0.82 * np.sin(ph) + 0.18 * np.sin(2.0 * ph))


def make_ambience(name: str, seed: int, dur_sec: float = 12.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = int(round(dur_sec * SR))
    xf = 2.0
    n_ext = n + int(round(xf * SR))
    buf = np.zeros(n_ext, dtype=np.float64)

    if name == "amb_bayin_yellow_river":
        bed_lo = _circular_formant_noise(rng, n_ext, [(95.0, 38.0, 1.0), (210.0, 62.0, 0.72), (430.0, 110.0, 0.42)])
        bed_mid = _circular_formant_noise(rng, n_ext, [(680.0, 140.0, 0.6), (1180.0, 210.0, 0.35)])
        lfo1 = 0.62 + 0.38 * _circular_lfo(n_ext, 2, 0.4)
        lfo2 = 0.55 + 0.45 * _circular_lfo(n_ext, 3, 1.9)
        buf += 0.62 * bed_lo * lfo1 + 0.24 * bed_mid * lfo2
        for _ in range(135):
            bub = minnaert_bubble(rng, float(rng.uniform(400.0, 2350.0)), float(rng.uniform(0.05, 0.12)))
            mono_add(buf, int(rng.integers(0, n_ext)), bub, float(rng.uniform(0.04, 0.13)))

    elif name == "amb_bayin_yangtze_marsh":
        reeds = _circular_formant_noise(rng, n_ext, [(860.0, 180.0, 0.65), (1560.0, 240.0, 0.50), (2420.0, 290.0, 0.30)])
        water = _circular_formant_noise(rng, n_ext, [(160.0, 55.0, 0.8), (380.0, 95.0, 0.48)])
        gust = 0.38 + 0.62 * (_circular_lfo(n_ext, 2, 0.9) ** 1.5)
        buf += 0.44 * reeds * gust + 0.48 * water * (0.7 + 0.3 * _circular_lfo(n_ext, 3, 2.2))
        for _ in range(72):
            bub = minnaert_bubble(rng, float(rng.uniform(360.0, 1500.0)), float(rng.uniform(0.06, 0.14)))
            mono_add(buf, int(rng.integers(0, n_ext)), bub, float(rng.uniform(0.05, 0.12)))
        for _ in range(6):
            f0 = float(rng.uniform(1350.0, 2300.0))
            call = _bird_call(rng, f0, f0 * float(rng.uniform(0.80, 1.24)), float(rng.uniform(0.22, 0.38)))
            mono_add(buf, int(rng.integers(0, n_ext)), call, float(rng.uniform(0.09, 0.16)))

    elif name == "amb_bayin_loess_wind":
        body = _circular_formant_noise(rng, n_ext, [(92.0, 32.0, 1.0), (195.0, 48.0, 0.72), (340.0, 55.0, 0.50)])
        # Dual-mode Aeolian gorge formant whistles
        ae1 = _circular_formant_noise(rng, n_ext, [(420.0, 34.0, 1.0), (760.0, 46.0, 0.55)])
        ae2 = _circular_formant_noise(rng, n_ext, [(540.0, 28.0, 0.85), (960.0, 42.0, 0.45)])
        g1 = 0.28 + 0.72 * (_circular_lfo(n_ext, 2, 0.0) ** 1.7)
        g2 = 0.20 + 0.80 * (_circular_lfo(n_ext, 3, 2.4) ** 2.0)
        buf += 0.56 * body * (0.55 + 0.45 * g1) + 0.36 * ae1 * g1 + 0.24 * ae2 * g2

    elif name == "amb_bayin_mountain_forest":
        canopy = _circular_formant_noise(rng, n_ext, [(180.0, 60.0, 0.75), (560.0, 140.0, 0.62), (1380.0, 260.0, 0.35)])
        leaf = _circular_formant_noise(rng, n_ext, [(2100.0, 320.0, 0.55), (3300.0, 380.0, 0.28)])
        g = 0.42 + 0.58 * (_circular_lfo(n_ext, 2, 1.1) ** 1.4)
        buf += 0.52 * canopy * g + 0.20 * leaf * (_circular_lfo(n_ext, 4, 0.3) ** 1.6)
        # Sparse pitch-swept forest bird calls
        for _ in range(11):
            f_a = float(rng.uniform(1850.0, 3450.0))
            f_b = f_a * float(rng.uniform(0.76, 1.32))
            c = _bird_call(rng, f_a, f_b, float(rng.uniform(0.14, 0.29)))
            mono_add(buf, int(rng.integers(0, n_ext)), c, float(rng.uniform(0.10, 0.20)))

    elif name == "amb_bayin_steppe_frontier":
        plain = _circular_formant_noise(rng, n_ext, [(115.0, 36.0, 1.0), (265.0, 58.0, 0.78), (470.0, 75.0, 0.42)])
        grass = _circular_formant_noise(rng, n_ext, [(1240.0, 190.0, 0.6), (2350.0, 260.0, 0.42)])
        g = 0.34 + 0.66 * (_circular_lfo(n_ext, 2, 1.8) ** 1.5)
        g2 = 0.22 + 0.78 * (_circular_lfo(n_ext, 3, 0.6) ** 1.8)
        buf += 0.64 * plain * g + 0.26 * grass * g2

    elif name == "amb_bayin_wharf_bustle":
        # Water hull wash + syllabic-rate vocal formant murmur + oar splashes + timber creaks
        wash = _circular_formant_noise(rng, n_ext, [(145.0, 50.0, 0.78), (410.0, 105.0, 0.48)])
        murmur = _circular_formant_noise(rng, n_ext, [(380.0, 72.0, 0.8), (720.0, 110.0, 0.65), (1450.0, 165.0, 0.38)])
        syll = 0.35 + 0.65 * (_circular_lfo(n_ext, int(dur_sec * 3.5), 0.2) * _circular_lfo(n_ext, 5, 1.5))
        buf += 0.40 * wash * (0.65 + 0.35 * _circular_lfo(n_ext, 2, 0.8)) + 0.48 * murmur * syll
        # Rhythmic oar splash bursts (~every 2.0 s)
        for k in range(int(dur_sec // 2.0)):
            i0 = int((k * 2.0 + 0.4) * SR)
            m = int(0.45 * SR)
            tl = np.arange(m, dtype=np.float64) / SR
            splash = shaped_noise_burst(rng, m, 300.0, 1800.0, np.sin(np.pi * tl / 0.45) ** 1.5)
            mono_add(buf, i0, splash, 0.28)
            for _ in range(8):
                mono_add(buf, i0 + int(rng.uniform(0.05, 0.36) * SR), minnaert_bubble(rng, float(rng.uniform(420.0, 1650.0)), 0.06), 0.07)
        # Stick-slip boat hull creaks
        for k in range(4):
            i0 = int((k * 3.1 + 0.9) * SR)
            m = int(0.32 * SR)
            tl = np.arange(m, dtype=np.float64) / SR
            fc = 165.0 + 24.0 * np.sin(2.0 * np.pi * 7.5 * tl)
            ph = 2.0 * np.pi * np.cumsum(fc) / SR
            creak = np.sin(np.pi * tl / 0.32) ** 1.8 * (0.7 * np.sin(ph) + 0.3 * np.sin(2.0 * ph))
            mono_add(buf, i0, creak, 0.14)

    # Subtle natural outdoor air texture (shaped 1/f roll-off, keeps flatness << 0.35)
    air = circular_fft_bandpass(rng.standard_normal(n_ext), 120.0, 5200.0, slope=1.5)
    freqs = np.fft.rfftfreq(n_ext, 1.0 / SR)
    pink = 1.0 / np.sqrt(np.maximum(freqs, 20.0) / 100.0)
    air = np.fft.irfft(np.fft.rfft(air) * pink, n=n_ext)
    air /= float(np.std(air)) + 1e-9
    buf += 0.08 * air

    out = equal_power_loop(buf, xfade_sec=xf)
    return align_loop_to_min_slope(out, search_samples=int(0.5 * SR))


# ---------------------------------------------------------------------------
# Bar-Aligned Stereo 《八音》 Music Suite & Layer Composers
# ---------------------------------------------------------------------------

def _schedule_notes(
    stereo: np.ndarray,
    rng: np.random.Generator,
    events: list[tuple[float, str, float, float, float, float]],
    beat_sec: float,
) -> None:
    """events: list of (beat, inst, midi, dur_sec, gain, pan)."""
    for beat, inst, midi, dur, gain, pan in events:
        f = note_hz(midi)
        idx = int(round(beat * beat_sec * SR))
        if inst == "gudi":
            sig = gudi_note(rng, f, dur, vel=1.0, urgent=False)
        elif inst == "gudi_u":
            sig = gudi_note(rng, f, dur, vel=1.0, urgent=True)
        elif inst == "xun":
            sig = xun_note(rng, f, dur, vel=1.0)
        elif inst == "se":
            sig = se_pluck(rng, f, dur, vel=1.0)
        elif inst == "qing":
            sig = bianqing_strike(rng, f, dur, vel=1.0)
        elif inst == "zhong_s":
            sig = bianzhong_strike(rng, f, dur, mode="sui", interval_semitones=4, vel=1.0)
        elif inst == "zhong_g":
            sig = bianzhong_strike(rng, f, dur, mode="gu", interval_semitones=4, vel=1.0)
        elif inst == "drum":
            sig = jiangu_hit(rng, f, dur, vel=1.0)
        else:
            raise ValueError(inst)
        pan_add(stereo, idx, sig, gain=gain, pan=pan)


def make_music_track(name: str, seed: int, bpm: int, bars: int) -> np.ndarray:
    """Compose a bar-aligned stereo loop with exact frame length bars*4*60/bpm*SR."""
    rng = np.random.default_rng(seed)
    beat_sec = 60.0 / bpm
    total_beats = bars * 4
    dur_sec = total_beats * beat_sec
    n = int(round(dur_sec * SR))
    stereo = np.zeros((n, 2), dtype=np.float64)

    # Pentatonic palettes:
    # Gong (C): C4=60, D4=62, E4=64, G4=67, A4=69, C5=72, D5=74, E5=76
    # Shang (D): D4=62, E4=64, G4=67, A4=69, C5=72, D5=74
    events: list[tuple[float, str, float, float, float, float]] = []
    space = "timber_hall"

    if name.startswith("mus_e01_neolithic_"):
        space = "valley"
        stem = name.removeprefix("mus_e01_neolithic_")
        # 4 bars = 16 beats @ 60 BPM (16.0 s)
        events += [
            (0.0, "xun", 48, 3.8, 0.42, -0.15),
            (4.0, "xun", 55, 3.6, 0.36, 0.15),
            (8.0, "xun", 50, 3.8, 0.40, -0.12),
            (12.0, "xun", 48, 3.6, 0.38, 0.10),
        ]
        if stem == "ambient":
            events += [
                (1.0, "gudi", 67, 2.4, 0.56, 0.20),
                (4.5, "gudi", 69, 2.0, 0.50, -0.22),
                (8.5, "gudi", 64, 2.6, 0.54, 0.18),
                (12.5, "gudi", 60, 2.8, 0.52, -0.18),
            ]
        elif stem == "economy":
            for b, m in zip(range(0, 16), [60, 64, 67, 64, 62, 67, 69, 67, 64, 67, 72, 69, 67, 64, 62, 60]):
                events.append((float(b), "se", float(m), 2.1, 0.50, -0.25 if b % 2 == 0 else 0.25))
            events += [(2.0, "gudi", 72, 2.1, 0.42, 0.18), (10.0, "gudi", 69, 2.4, 0.44, -0.18)]
        elif stem == "tension":
            for b in (0.0, 3.0, 6.0, 8.0, 11.0, 14.0):
                events.append((b, "drum", 41, 1.3, 0.48, 0.0))
            events += [(1.5, "xun", 51, 3.1, 0.50, -0.25), (9.5, "xun", 53, 3.2, 0.50, 0.25),
                       (5.0, "gudi", 67, 1.9, 0.36, 0.12), (13.0, "gudi", 63, 2.0, 0.38, -0.12)]
        else:  # war
            for b in range(0, 16):
                if b % 4 == 0:
                    t_hit = 0.12 if b == 0 else float(b)
                    amp_hit = 0.56 if b == 0 else 0.74
                    events.append((t_hit, "drum", 38, 1.4, amp_hit, 0.0))
                elif b % 2 == 1:
                    events.append((float(b), "drum", 45, 0.9, 0.48, -0.15 if b % 4 == 1 else 0.15))
                if b in (0, 2, 6, 8, 10, 14):
                    events.append((float(b) + 0.5, "gudi_u", [72, 74, 69, 72, 76, 74][b // 3], 1.1, 0.46, 0.22))

    elif name.startswith("mus_e02_ritual_jade_"):
        space = "stone_chamber"
        stem = name.removeprefix("mus_e02_ritual_jade_")
        # 8 bars = 32 beats @ 80 BPM (24.0 s)
        for b, m in ((0, 50), (8, 55), (16, 52), (24, 50)):
            events.append((float(b), "xun", float(m), 4.6, 0.36, 0.0))
        if stem == "ambient":
            for b, m in ((1, 69), (6, 74), (10, 72), (15, 67), (18, 69), (23, 76), (26, 74), (30, 69)):
                events.append((float(b), "qing", float(m), 2.3, 0.55, -0.35 if b % 4 < 2 else 0.35))
        elif stem == "economy":
            for b in range(0, 32, 2):
                m = [62, 64, 67, 69, 72, 69, 67, 64][((b // 2) % 8)]
                events.append((float(b), "se", float(m), 2.0, 0.46, -0.28))
                if b % 4 == 0:
                    events.append((float(b), "qing", float(m + 12), 1.9, 0.36, 0.32))
                if b % 8 == 4:
                    events.append((float(b), "drum", 43, 1.1, 0.42, 0.0))
        elif stem == "tension":
            for b in range(0, 32):
                if b % 3 == 0:
                    events.append((float(b), "qing", float([74, 72, 69, 76][b % 4]), 1.6, 0.48, -0.3 if b % 2 else 0.3))
                if b % 8 == 0:
                    events.append((float(b), "drum", 40, 1.4, 0.48, 0.0))
            for b, m in ((4, 53), (12, 51), (20, 53), (28, 50)):
                events.append((float(b), "xun", float(m), 3.4, 0.42, -0.15))
        else:  # war
            for b in range(0, 32):
                if b % 4 == 0:
                    events.append((float(b), "drum", 38, 1.4, 0.80, 0.0))
                    events.append((float(b), "qing", 74.0 if b % 8 == 0 else 79.0, 1.7, 0.56, 0.25))
                elif b % 4 == 2:
                    events.append((float(b), "drum", 43, 1.0, 0.58, -0.18))
                elif b % 8 == 7:
                    events.append((float(b), "drum", 45, 0.9, 0.50, 0.18))

    elif name.startswith("mus_e03_bianzhong_court_"):
        space = "timber_hall"
        stem = name.removeprefix("mus_e03_bianzhong_court_")
        # 8 bars = 32 beats @ 80 BPM (24.0 s) — Zeng Houyi Dual-Tone Bronze Court!
        if stem == "ambient":
            for b, m in ((0, 50), (6, 57), (12, 55), (16, 50), (22, 62), (28, 57)):
                events.append((float(b), "zhong_s", float(m), 3.8, 0.56, -0.25 if b % 12 < 6 else 0.25))
            for b, m in ((2, 69), (10, 74), (18, 72), (26, 69)):
                events.append((float(b), "se", float(m), 2.8, 0.42, 0.30))
        elif stem == "economy":
            for b, m in ((0, 50), (4, 55), (8, 57), (12, 62), (16, 57), (20, 55), (24, 52), (28, 50)):
                events.append((float(b), "zhong_s", float(m), 3.2, 0.50, -0.32))
            for b in range(0, 32, 2):
                m = [62, 67, 69, 74, 72, 69, 67, 64][(b // 2) % 8]
                events.append((float(b), "se", float(m), 2.0, 0.44, 0.28))
            for b, m in ((2, 74), (14, 76), (22, 72)):
                events.append((float(b), "gudi", float(m), 2.2, 0.38, 0.08))
        elif stem == "tension":
            # Dual-tone *gu* major-3rd side strikes against *sui* + crisp *qing*
            for b in range(0, 32, 4):
                events.append((float(b), "zhong_s", 50.0 if b % 8 == 0 else 55.0, 3.0, 0.46, -0.35))
                events.append((float(b) + 2.0, "zhong_g", 50.0 if b % 8 == 0 else 55.0, 2.8, 0.54, 0.35))
                events.append((float(b) + 1.0, "qing", 74.0 if b % 8 == 0 else 76.0, 1.8, 0.38, 0.0))
        else:  # war
            for b in range(0, 32):
                if b % 4 == 0:
                    events.append((float(b), "drum", 38, 1.4, 0.80, 0.0))
                    events.append((float(b), "zhong_s", 50.0, 3.1, 0.56, -0.32))
                elif b % 4 == 2:
                    events.append((float(b), "drum", 43, 1.0, 0.55, 0.16))
                    events.append((float(b), "zhong_g", 50.0, 2.7, 0.50, 0.32))
                elif b % 8 == 7:
                    events.append((float(b), "qing", 79.0, 1.5, 0.42, 0.0))

    elif name == "mus_season_spring_sprout":
        space = "valley"
        for b, m in ((0, 64), (2, 67), (4, 69), (6, 72), (8, 69), (10, 67), (12, 64), (14, 62)):
            events.append((float(b), "se", float(m), 2.3, 0.50, -0.22 if b % 4 == 0 else 0.22))
        events += [(0.5, "gudi", 72, 2.6, 0.48, 0.18), (5.0, "gudi", 74, 2.4, 0.46, -0.18),
                   (9.0, "gudi", 76, 2.5, 0.48, 0.15), (13.0, "gudi", 72, 2.4, 0.44, -0.15)]

    elif name == "mus_season_summer_flood":
        space = "stone_chamber"
        for b, m in ((0, 50), (4, 53), (8, 55), (12, 50)):
            events.append((float(b), "xun", float(m), 3.6, 0.46, -0.12))
        for b in range(0, 16):
            if b % 2 == 0 or b in (3, 7, 11, 15):
                events.append((float(b), "qing", float([74, 72, 69, 77][b % 4]), 1.4, 0.46, 0.28 if b % 2 else -0.28))

    elif name == "mus_season_autumn_harvest":
        space = "timber_hall"
        for b, m in ((0, 48), (4, 55), (8, 57), (12, 55)):
            events.append((float(b), "zhong_s", float(m), 3.4, 0.56, -0.25))
        for b in range(0, 16):
            m = [60, 64, 67, 72, 69, 67, 64, 62][b % 8]
            events.append((float(b), "se", float(m), 1.9, 0.44, 0.28))

    elif name == "mus_season_winter_granary":
        space = "stone_chamber"
        for b, m in ((0, 45), (5, 48), (10, 45)):
            events.append((float(b), "xun", float(m), 4.6, 0.54, 0.0))
        for b, m in ((2, 69), (8, 72), (13, 67)):
            events.append((float(b), "qing", float(m), 2.5, 0.42, -0.25 if b < 8 else 0.25))

    elif name == "mus_court_debate_bed":
        space = "timber_hall"
        for b in range(0, 16, 2):
            if (b // 2) % 2 == 0:
                events.append((float(b), "zhong_s", 50.0, 2.8, 0.52, -0.35))
            else:
                events.append((float(b), "zhong_g", 50.0, 2.6, 0.52, 0.35))
            if b % 4 == 2:
                events.append((float(b) + 1.0, "qing", 74.0, 1.6, 0.40, 0.0))

    elif name == "mus_crisis_famine_drone":
        space = "stone_chamber"
        for b, m in ((0, 43), (4, 41), (8, 43), (12, 40)):
            events.append((float(b), "xun", float(m), 4.2, 0.56, -0.10 if b % 8 == 0 else 0.10))
        for b in (0.0, 6.0, 10.0, 14.0):
            events.append((b, "drum", 36, 1.4, 0.52, 0.0))

    _schedule_notes(stereo, rng, events, beat_sec)
    # Apply wrap-continuous early-reflection space
    stereo = circular_early_reverb(stereo, space)
    # Smooth very subtle tail-to-head wrap polish (only preserves exact length N)
    return stereo


# ---------------------------------------------------------------------------
# Encoding, Loudness Measurement & Verification Helpers
# ---------------------------------------------------------------------------

def _write_wav_f32(path: Path, data: np.ndarray) -> None:
    """Write IEEE 32-bit float WAV via stdlib + raw PCM for ffmpeg input."""
    import struct
    ch = 1 if data.ndim == 1 else data.shape[1]
    pcm = np.clip(data, -4.0, 4.0).astype("<f4").tobytes()
    byte_rate = SR * ch * 4
    block_align = ch * 4
    header = struct.pack(
        "<4sI4s4sIHHIIHH4sI",
        b"RIFF",
        36 + len(pcm),
        b"WAVE",
        b"fmt ",
        16,
        3,  # IEEE float
        ch,
        SR,
        byte_rate,
        block_align,
        32,
        b"data",
        len(pcm),
    )
    path.write_bytes(header + pcm)


def measure_ebur128(path: Path) -> tuple[float, float, float]:
    """Return (integrated_lufs, momentary_max_lufs, true_peak_dbtp) from ffmpeg."""
    proc = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
        capture_output=True,
        text=True,
        check=True,
    )
    text = proc.stderr
    m_i = re.findall(r"\bI:\s*(-?\d+(?:\.\d+)?)\s*LUFS", text)
    m_tp = re.findall(r"\bPeak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", text)
    m_m = re.findall(r"\bM:\s*(-?\d+(?:\.\d+)?)", text)
    integ = float(m_i[-1]) if m_i else -70.0
    tp = float(m_tp[-1]) if m_tp else -70.0
    mom_vals = [float(v) for v in m_m if float(v) > -69.0]
    mom_max = max(mom_vals) if mom_vals else integ
    return integ, mom_max, tp


def decode_ogg_f32(path: Path, channels: int) -> np.ndarray:
    proc = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-acodec", "pcm_f32le", "-ac", str(channels), "-ar", str(SR), "-"],
        capture_output=True,
        check=True,
    )
    arr = np.frombuffer(proc.stdout, dtype="<f4").astype(np.float64)
    if channels > 1:
        arr = arr.reshape(-1, channels)
    return arr


def spectral_flatness_mean(mono: np.ndarray) -> float:
    win = 2048
    hop = 1024
    if mono.shape[0] < win:
        return 0.0
    w = np.hanning(win)
    vals = []
    for i in range(0, mono.shape[0] - win + 1, hop):
        frame = mono[i : i + win] * w
        p = np.abs(np.fft.rfft(frame)) ** 2 + 1e-18
        if float(np.mean(p)) < 1e-12:
            continue
        geom = math.exp(float(np.mean(np.log(p))))
        arith = float(np.mean(p))
        vals.append(geom / arith)
    return float(np.mean(vals)) if vals else 0.0


def _soft_limit_zero_delay(sig: np.ndarray, ceiling_db: float = -1.55, knee_ratio: float = 0.72) -> np.ndarray:
    """Zero-delay smooth soft-knee limiter (preserves exact circular sample alignment)."""
    ceil = 10.0 ** (ceiling_db / 20.0)
    knee = ceil * knee_ratio
    span = ceil - knee
    mag = np.abs(sig)
    over = mag > knee
    if not np.any(over):
        return sig
    out = sig.copy()
    compressed = knee + span * np.tanh((mag[over] - knee) / max(span, 1e-9))
    out[over] = np.sign(sig[over]) * compressed
    return out


def encode_two_pass(
    raw: np.ndarray,
    out_ogg: Path,
    channels: int,
    target_lufs: float,
    tmp_dir: Path,
    is_loop: bool,
) -> dict:
    # Pre-scale peak to reasonable headroom (-3 dBFS) before first measurement
    peak = float(np.max(np.abs(raw))) + 1e-9
    sig = raw * (0.70 / peak)
    tmp_wav = tmp_dir / f"{out_ogg.stem}.wav"
    _write_wav_f32(tmp_wav, sig)
    m_i, _, _ = measure_ebur128(tmp_wav)
    gain_db = target_lufs - (m_i if m_i > -60.0 else -24.0)

    final_i = -70.0
    final_m = -70.0
    final_tp = 0.0
    for attempt in range(5):
        scale = 10.0 ** (gain_db / 20.0)
        limited = _soft_limit_zero_delay(sig * scale, ceiling_db=-1.55)
        _write_wav_f32(tmp_wav, limited)
        subprocess.run(
            [
                "ffmpeg", "-y", "-v", "error",
                "-i", str(tmp_wav),
                "-ac", str(channels),
                "-ar", str(SR),
                "-c:a", "libvorbis",
                "-q:a", "5",
                "-fflags", "+bitexact",
                "-map_metadata", "-1",
                str(out_ogg),
            ],
            check=True,
        )
        final_i, final_m, final_tp = measure_ebur128(out_ogg)
        err = target_lufs - final_i
        if abs(err) <= 0.45 and final_tp <= -1.05:
            break
        if final_tp > -1.05:
            gain_db -= (final_tp + 1.35)
        else:
            gain_db += err * (0.85 if attempt < 2 else 0.65)

    # Trim / measure directly from decoded final OGG
    decoded = decode_ogg_f32(out_ogg, channels)
    loop_seam = 0.0
    rms_delta = 0.0
    flatness = 0.0
    if is_loop:
        if channels == 2:
            loop_seam = float(np.max(np.abs(decoded[-1] - decoded[0])))
            w = min(int(0.1 * SR), decoded.shape[0] // 4)
            r0 = float(np.sqrt(np.mean(decoded[:w] ** 2)))
            r1 = float(np.sqrt(np.mean(decoded[-w:] ** 2)))
            rms_delta = abs(r1 - r0)
            flatness = spectral_flatness_mean(np.mean(decoded, axis=1))
        else:
            loop_seam = float(abs(decoded[-1] - decoded[0]))
            w = min(int(0.1 * SR), decoded.shape[0] // 4)
            r0 = float(np.sqrt(np.mean(decoded[:w] ** 2)))
            r1 = float(np.sqrt(np.mean(decoded[-w:] ** 2)))
            rms_delta = abs(r1 - r0)
            flatness = spectral_flatness_mean(decoded)
    else:
        flatness = spectral_flatness_mean(decoded if channels == 1 else np.mean(decoded, axis=1))

    raw_bytes = out_ogg.read_bytes()
    return {
        "file": out_ogg.name,
        "sha256": hashlib.sha256(raw_bytes).hexdigest(),
        "bytes": len(raw_bytes),
        "channels": channels,
        "sample_rate": SR,
        "frame_count": int(decoded.shape[0]),
        "duration_sec": round(float(decoded.shape[0]) / SR, 4),
        "integrated_lufs": round(final_i, 2),
        "momentary_max_lufs": round(final_m, 2),
        "true_peak_dbtp": round(final_tp, 2),
        "loop": is_loop,
        "loop_seam_delta": round(loop_seam, 6),
        "rms_100ms_delta": round(rms_delta, 6),
        "spectral_flatness": round(flatness, 5),
    }


@dataclass(frozen=True)
class AssetSpec:
    name: str
    category: str  # "music" | "ambience" | "sfx"
    channels: int
    target_lufs: float
    is_loop: bool
    seed: int
    model: str
    builder: Callable[[], np.ndarray]
    suite: str = ""
    stem: str = ""
    bpm: int = 0
    bars: int = 0


def build_specs() -> list[AssetSpec]:
    specs: list[AssetSpec] = []
    # 12 Suite Stems (e01: 60 BPM x 4 bars = 16s, e02/e03: 80 BPM x 8 bars = 24s)
    suites = [
        ("e01_neolithic", 60, 4, 1100, "gudi/xun/se/jiangu valley modal suite"),
        ("e02_ritual_jade", 80, 8, 1200, "bianqing/xun/se/jiangu stone-chamber suite"),
        ("e03_bianzhong_court", 80, 8, 1300, "bianzhong dual-tone/se/gudi/qing timber-hall suite"),
    ]
    stems = ("ambient", "economy", "tension", "war")
    for suite_id, bpm, bars, base_seed, model in suites:
        for s_idx, stem in enumerate(stems):
            name = f"mus_{suite_id}_{stem}"
            seed = base_seed + s_idx * 17
            specs.append(
                AssetSpec(
                    name=name,
                    category="music",
                    channels=2,
                    target_lufs=-16.0,
                    is_loop=True,
                    seed=seed,
                    model=model,
                    builder=lambda n=name, sd=seed, bp=bpm, br=bars: make_music_track(n, sd, bp, br),
                    suite=suite_id,
                    stem=stem,
                    bpm=bpm,
                    bars=bars,
                )
            )

    # 6 Dynamic Layer Tracks (60 BPM x 4 bars = 16s)
    layers = [
        ("mus_season_spring_sprout", 1401, "gudi + light gu-se pentatonic"),
        ("mus_season_summer_flood", 1419, "xun + urgent bianqing limestone"),
        ("mus_season_autumn_harvest", 1437, "bianzhong sui + gu-se waveguide"),
        ("mus_season_winter_granary", 1455, "low xun + sparse bianqing"),
        ("mus_court_debate_bed", 1473, "bianzhong sui/gu alternating + bianqing"),
        ("mus_crisis_famine_drone", 1491, "low xun Helmholtz + muted jiangu"),
    ]
    for name, seed, model in layers:
        specs.append(
            AssetSpec(
                name=name,
                category="music",
                channels=2,
                target_lufs=-16.0,
                is_loop=True,
                seed=seed,
                model=model,
                builder=lambda n=name, sd=seed: make_music_track(n, sd, 60, 4),
                bpm=60,
                bars=4,
            )
        )

    # 6 Mono 3D-ready Ambience Loops (12.0 s circular equal-power)
    ambiences = [
        ("amb_bayin_yellow_river", 2101, "river surge formants + eddy LFO + Minnaert bubbles"),
        ("amb_bayin_yangtze_marsh", 2119, "reed rustle formants + marsh lapping + heron calls"),
        ("amb_bayin_loess_wind", 2137, "dual-mode Aeolian gorge formant whistles"),
        ("amb_bayin_mountain_forest", 2155, "canopy gusts + leaf bursts + pitch-swept bird calls"),
        ("amb_bayin_steppe_frontier", 2173, "low plain wind formants + dry grass whispers"),
        ("amb_bayin_wharf_bustle", 2191, "oar splashes + hull creaks + syllabic murmur formants"),
    ]
    for name, seed, model in ambiences:
        specs.append(
            AssetSpec(
                name=name,
                category="ambience",
                channels=1,
                target_lufs=-20.0,
                is_loop=True,
                seed=seed,
                model=model,
                builder=lambda n=name, sd=seed: make_ambience(n, sd, 12.0),
            )
        )

    # 8 Mono Physical-Model SFX
    sfx_list = [
        ("sfx_bianzhong_sui", 3101, "Zeng Houyi elliptical bronze shell sui (正鼓音, D4)",
         lambda: bianzhong_strike(np.random.default_rng(3101), note_hz(62), dur=2.4, mode="sui", interval_semitones=4)),
        ("sfx_bianzhong_gu", 3119, "Zeng Houyi elliptical bronze shell gu (侧鼓音, F#4 major 3rd)",
         lambda: bianzhong_strike(np.random.default_rng(3119), note_hz(62), dur=2.2, mode="gu", interval_semitones=4)),
        ("sfx_bianqing_stone", 3137, "Sibin limestone bar bending modes (编磬)",
         lambda: bianqing_strike(np.random.default_rng(3137), note_hz(74), dur=1.8)),
        ("sfx_jiangu_drum", 3155, "Jiangu Bessel membrane + tension glide + wood barrel",
         lambda: jiangu_hit(np.random.default_rng(3155), f0=82.0, dur=1.4)),
        ("sfx_tally_split", 3173, "Hardwood dual-tally snap + hollow cavity rebound",
         lambda: sfx_tally_split(3173)),
        ("sfx_clay_seal_stamp", 3191, "Wet clay seal stamp thud + jade rim tap",
         lambda: sfx_clay_seal_stamp(3191)),
        ("sfx_bamboo_scroll", 3209, "Cascaded bamboo slats + silk cord brush",
         lambda: sfx_bamboo_scroll(3209)),
        ("sfx_water_sluice", 3227, "Timber sluice groan + Minnaert bubble surge",
         lambda: sfx_water_sluice(3227)),
    ]
    for name, seed, model, fn in sfx_list:
        specs.append(
            AssetSpec(
                name=name,
                category="sfx",
                channels=1,
                target_lufs=-18.0,
                is_loop=False,
                seed=seed,
                model=model,
                builder=fn,
            )
        )
    return specs


def main() -> None:
    t0 = time.monotonic()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    specs = build_specs()
    assets_meta: dict[str, dict] = {}
    suites_meta: dict[str, dict] = {}
    layers_list: list[str] = []
    amb_list: list[str] = []
    sfx_list: list[str] = []

    with tempfile.TemporaryDirectory(prefix="bayin_gen_") as tmp:
        tmp_dir = Path(tmp)
        # Pre-generate each music suite together so all 4 stems share an identical
        # natural sustain-phase loop cut point (zero inter-stem offset, low RMS/seam delta).
        pre_rendered: dict[str, np.ndarray] = {}
        suite_groups: dict[str, list[AssetSpec]] = {}
        for spec in specs:
            if spec.suite:
                suite_groups.setdefault(spec.suite, []).append(spec)
        for suite_id, group in suite_groups.items():
            raw_map = {sp.name: sp.builder() for sp in group}
            beat_sec = 60.0 / group[0].bpm
            offset_beats = 1.75 if suite_id == "e01_neolithic" else 0.65
            phrase_offset = int(round(offset_beats * beat_sec * SR))
            aligned = apply_shared_loop_alignment(raw_map, phrase_offset, search_samples=int(0.45 * SR))
            pre_rendered.update(aligned)

        for spec in specs:
            if spec.name in pre_rendered:
                raw = pre_rendered[spec.name]
            else:
                raw = spec.builder()
                if spec.category == "music":
                    beat_sec = 60.0 / spec.bpm
                    raw = align_loop_to_min_slope(
                        np.roll(raw, -int(round(0.60 * beat_sec * SR)), axis=0),
                        search_samples=int(0.25 * SR),
                    )
            if not np.all(np.isfinite(raw)):
                raise RuntimeError(f"Non-finite samples generated for {spec.name}")
            out_ogg = OUT_DIR / f"{spec.name}.ogg"
            meta = encode_two_pass(raw, out_ogg, spec.channels, spec.target_lufs, tmp_dir, spec.is_loop)
            meta["category"] = spec.category
            meta["synthesis_model"] = spec.model
            meta["seed"] = spec.seed
            if spec.bpm:
                meta["bpm"] = spec.bpm
                meta["bars"] = spec.bars
            assets_meta[spec.name] = meta

            if spec.suite:
                s = suites_meta.setdefault(
                    spec.suite,
                    {
                        "bpm": spec.bpm,
                        "bars": spec.bars,
                        "duration_sec": round(spec.bars * 4 * 60.0 / spec.bpm, 4),
                        "frame_count": meta["frame_count"],
                        "stems": {},
                    },
                )
                s["stems"][spec.stem] = out_ogg.name
            elif spec.category == "music":
                layers_list.append(spec.name)
            elif spec.category == "ambience":
                amb_list.append(spec.name)
            else:
                sfx_list.append(spec.name)

            print(
                f"[GEN] {out_ogg.name:36s} ch={meta['channels']} "
                f"dur={meta['duration_sec']:6.2f}s I={meta['integrated_lufs']:6.2f} LUFS "
                f"TP={meta['true_peak_dbtp']:6.2f} dBTP seam={meta['loop_seam_delta']:.5f} "
                f"flat={meta['spectral_flatness']:.4f} {meta['bytes']:7d}B"
            )

    total_bytes = sum(m["bytes"] for m in assets_meta.values())
    manifest = {
        "schema": "htm-bayin-audio-manifest-v1",
        "license": "CC0-1.0",
        "sample_rate": SR,
        "encoder": "ffmpeg libvorbis -q:a 5 -ar 44100 -fflags +bitexact -map_metadata -1",
        "phase": "phase1_m1",
        "counts": {
            "music": len(suites_meta) * 4 + len(layers_list),
            "ambience": len(amb_list),
            "sfx": len(sfx_list),
            "ogg_files": len(assets_meta),
            "engine_modules": 4,
            "phase1_total_items": 36,
            "planned_remaining_mus": 36,
            "planned_remaining_sfx": 42,
        },
        "suites": suites_meta,
        "layers": layers_list,
        "ambience": amb_list,
        "sfx": sfx_list,
        "engine_modules": [
            "bayin_dual_deck_engine",
            "bayin_hw_clock_quantizer",
            "bayin_spatial_mono_rig",
            "bayin_loudness_bus_layout",
        ],
        "assets": assets_meta,
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    credits = "\n".join([
        "# 《八音》 Phase 1 Audio Pack — Provenance & Credits",
        "",
        "- **License**: CC0-1.0 (self-authored deterministic offline physical-model synthesis; zero third-party samples).",
        "- **Generator**: `tools/generate_bayin_audio.py` (Python 3.12 stdlib + NumPy + FFmpeg `libvorbis`).",
        "- **Exact Reproduction**:",
        "  ```bash",
        "  python3 -B tools/generate_bayin_audio.py",
        "  python3 -B tools/verify_bayin_audio.py",
        "  ```",
        "- **Physical Models**:",
        "  - **曾侯乙双音编钟 (Zeng Houyi Bianzhong)**: elliptical bronze shell split-doublet modal bank (`[1.000, 1.996, 2.758, 3.012, 4.115, 5.402, 6.720]`), orthogonal quadrupole *sui/gu* selectivity (`-21 dB` nodal suppression, major 3rd ratio `2^(4/12)`), leather-wrapped wood mallet transient.",
        "  - **泗滨编磬 (Bianqing)**: free-free limestone bar bending modes (`[1.000, 2.756, 5.404, 8.933]`).",
        "  - **贾湖骨笛 (Gudi)**: air-jet turbulence, chiff, cylindrical bore odd/even harmonics, rising scoop, delayed `4.8 Hz` vibrato.",
        "  - **陶埙 (Xun)**: Helmholtz cavity resonator with ceramic soft roll-off.",
        "  - **古瑟 (Se)**: block Karplus-Strong silk waveguide + paulownia soundboard multi-peak resonance.",
        "  - **建鼓 (Jiangu)**: Bessel circular membrane modes (`[1.000, 1.593, 2.136, 2.295, 2.653, 2.918, 3.156]`), `+14%` tension glide, hollow wood barrel cavity.",
        "  - **Watershed Ambiences (Mono)**: Minnaert water bubbles, dual-mode Aeolian gorge formants, reed/canopy bursts, pitch-swept bird calls, oar splashes, stick-slip timber creaks, syllabic-rate murmur formants.",
        "",
        f"- **Pack Size**: {total_bytes} bytes ({total_bytes / (1024 * 1024):.2f} MiB) across 32 `.ogg` files.",
        "",
    ])
    CREDITS_PATH.write_text(credits, encoding="utf-8")

    elapsed = time.monotonic() - t0
    print(f"\nDONE: 32 OGG files + manifest + CREDITS.md generated in {elapsed:.1f}s ({total_bytes / (1024 * 1024):.2f} MiB)")


if __name__ == "__main__":
    main()
