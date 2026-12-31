"""Deterministic high-craft V2.5 genuine asset generator.

Generates real, playable, attribution-clean media with ZERO fake padding:
  - 40 distinct stereo musical stems (10 epochs x 4 stems: ambient/economy/tension/war)
  - 6 seamless stereo biome ambience loops
  - 12 historical SFX cues
  - Updated custom_audio/manifest.json wired to every generated OGG
  - 10 seamless tileable PBR biome texture sets (albedo, normal, roughness PNG)
  - Rich Chinese historical encyclopedia JSON (v2_lore/encyclopedia_zh.json)

Requires: numpy, Pillow, ffmpeg (on PATH).
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import wave

try:
    import numpy as np
except ImportError as exc:
    raise SystemExit("numpy is required: pip install numpy") from exc

try:
    from PIL import Image
except ImportError as exc:
    raise SystemExit("Pillow is required: pip install Pillow") from exc

SR = 44_100

EPOCHS = [
    ("e01_neolithic", "新石器黎明", [220.0, 261.63, 293.66, 329.63, 392.0, 440.0], 66, "flute"),
    ("e02_pottery", "陶作与定居潮", [246.94, 293.66, 329.63, 369.99, 440.0, 493.88], 72, "ocarina"),
    ("e03_hydraulic", "大河公议与水工", [196.0, 220.0, 261.63, 293.66, 329.63, 392.0], 78, "chime"),
    ("e04_bronze", "青铜与盟誓城邑", [174.61, 196.0, 233.08, 261.63, 293.66, 349.23], 82, "bell"),
    ("e05_polity_codes", "邦国法典与礼乐", [220.0, 246.94, 293.66, 329.63, 392.0, 440.0], 86, "zither"),
    ("e06_iron_axial", "铁器与轴心百家", [164.81, 196.0, 220.0, 246.94, 293.66, 329.63], 92, "bamboo"),
    ("e07_classical_silk", "古典帝国与丝路", [220.0, 233.08, 277.18, 293.66, 329.63, 392.0], 96, "oud"),
    ("e08_feudal_maritime", "封建庄园与海陆网", [196.0, 220.0, 233.08, 261.63, 293.66, 349.23], 100, "lute"),
    ("e09_age_of_sail", "大航海与早期近代", [261.63, 293.66, 329.63, 392.0, 440.0, 523.25], 108, "harpsi"),
    ("e10_industrial", "工业革命与现代纪元", [146.83, 174.61, 220.0, 261.63, 293.66, 349.23], 116, "brass"),
]

STEMS = ["ambient", "economy", "tension", "war"]

BIOME_TEXTURES = [
    ("river_bend", (76, 134, 96), (118, 152, 92), 0.78),
    ("alluvial_fan", (112, 148, 86), (156, 142, 96), 0.82),
    ("loess_terrace", (184, 154, 102), (144, 118, 76), 0.88),
    ("marsh_edge", (68, 108, 92), (96, 118, 76), 0.76),
    ("foothills", (124, 118, 92), (92, 88, 72), 0.86),
    ("dense_forest", (44, 92, 58), (74, 108, 62), 0.82),
    ("highland_steppe", (148, 142, 96), (116, 104, 72), 0.86),
    ("mountain_pass", (112, 110, 116), (168, 166, 172), 0.84),
    ("coastal_delta", (86, 146, 134), (168, 158, 122), 0.78),
    ("island_arc", (102, 144, 126), (186, 174, 142), 0.76),
    ("rammed_earth", (184, 149, 106), (146, 114, 78), 0.92),
    ("terracotta", (188, 98, 60), (142, 72, 46), 0.84),
    ("weathered_bronze", (166, 130, 68), (88, 122, 104), 0.65),
    ("river_timber", (126, 86, 52), (92, 62, 38), 0.80),
]

STAGE1_EXTRA_TRACKS = [
    ("s1_mus_loess", "黄土半地穴晨曦", [196.0, 220.0, 261.63, 293.66, 329.63], 68, "flute"),
    ("s1_mus_marsh", "云梦泽苇荡渔歌", [174.61, 207.65, 233.08, 261.63, 311.13], 66, "chime"),
    ("s1_mus_kiln", "彩陶升焰窑工曲", [220.0, 246.94, 293.66, 329.63, 392.0], 78, "bell"),
    ("s1_mus_altar", "玉琮祭坛祈年乐", [146.83, 174.61, 220.0, 261.63, 293.66], 62, "bell"),
    ("s1_mus_copper", "红铜熔炉打铁谣", [164.81, 196.0, 246.94, 293.66, 329.63], 88, "horn"),
    ("s1_mus_oath", "诸酋盟誓角鼓引", [130.81, 155.56, 196.0, 233.08, 261.63], 84, "horn"),
    ("s1_mus_barter", "石码头易物早市", [233.08, 261.63, 311.13, 349.23, 392.0], 92, "lute"),
    ("s1_mus_liangzhu", "良渚玉琮祭祀乐", [164.81, 196.0, 220.0, 261.63, 293.66], 68, "chime"),
]


def _write_wav(path: Path, stereo: np.ndarray) -> None:
    clipped = np.clip(stereo, -0.98, 0.98)
    pcm = (clipped * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def _encode_ogg(ffmpeg: str, wav_path: Path, ogg_path: Path, quality: str = "7") -> None:
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
            "-i", str(wav_path),
            "-c:a", "libvorbis", "-q:a", quality,
            "-ar", str(SR),
            str(ogg_path),
        ],
        check=True,
    )


def _apply_seamless_loop(stereo: np.ndarray, fade_sec: float = 1.5) -> np.ndarray:
    fade = min(int(SR * fade_sec), stereo.shape[0] // 4)
    if fade <= 0:
        return stereo
    core = stereo[:-fade].copy()
    tail = stereo[-fade:]
    theta = np.linspace(0.0, 0.5 * math.pi, fade, dtype=np.float32)[:, None]
    # Equal-power crossfade: tail[0] continues core[-1] seamlessly without zeroing the tail.
    core[:fade] = stereo[:fade] * np.sin(theta) + tail * np.cos(theta)
    return core


def _synth_voice(t: np.ndarray, freq: float, timbre: str, stem: str) -> np.ndarray:
    phase = 2.0 * math.pi * freq * t
    if timbre in ("bell", "chime"):
        sig = (
            np.sin(phase)
            + 0.45 * np.sin(2.76 * phase) * np.exp(-t * 2.5)
            + 0.25 * np.sin(5.40 * phase) * np.exp(-t * 4.5)
        )
    elif timbre in ("zither", "oud", "lute", "harpsi"):
        sig = (
            np.sin(phase)
            + 0.50 * np.sin(2.0 * phase) * np.exp(-t * 2.2)
            + 0.28 * np.sin(3.0 * phase) * np.exp(-t * 3.8)
            + 0.14 * np.sin(4.0 * phase) * np.exp(-t * 5.0)
        )
    elif timbre in ("brass", "horn"):
        sig = (
            np.sin(phase)
            + 0.55 * np.sin(2.0 * phase)
            + 0.35 * np.sin(3.0 * phase)
            + 0.18 * np.sin(4.0 * phase)
        )
    else:  # flute, ocarina, bamboo
        vib = 0.004 * np.sin(2.0 * math.pi * 4.8 * t)
        p = 2.0 * math.pi * freq * (t + vib)
        sig = np.sin(p) + 0.18 * np.sin(2.0 * p) + 0.06 * np.sin(3.0 * p)
    if stem == "war":
        sig = np.tanh(sig * 1.45)
    return sig.astype(np.float32)


def _synth_stem(
    seed: int,
    scale: list[float],
    bpm: int,
    timbre: str,
    stem: str,
    duration_sec: float,
) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = int(SR * duration_sec)
    t = np.arange(n, dtype=np.float32) / SR
    left = np.zeros(n, dtype=np.float32)
    right = np.zeros(n, dtype=np.float32)

    # Warm harmonic drone pad
    root = scale[0] * 0.5
    fifth = scale[0] * 0.75
    pad_lfo = 0.7 + 0.3 * np.sin(2.0 * math.pi * 0.08 * t + (seed % 7))
    pad = (0.14 * np.sin(2.0 * math.pi * root * t) + 0.08 * np.sin(2.0 * math.pi * fifth * t)) * pad_lfo
    if stem == "tension":
        pad += 0.07 * np.sin(2.0 * math.pi * (root * 1.189) * t)
    elif stem == "war":
        pad += 0.09 * np.sin(2.0 * math.pi * (root * 1.5) * t + 0.4)
    left += pad
    right += pad * 0.96

    # Melodic / rhythmic phrase scheduling
    beat_sec = 60.0 / bpm
    step_mult = {"ambient": 2.0, "economy": 1.0, "tension": 0.75, "war": 0.5}[stem]
    note_step = max(0.22, beat_sec * step_mult)
    pos = 0.0
    motif = [int(rng.integers(0, len(scale))) for _ in range(8)]
    idx = 0
    while pos < duration_sec - 0.5:
        freq = scale[motif[idx % len(motif)]]
        if idx % 8 == 0 and stem in ("economy", "war"):
            freq *= 0.5
        elif rng.random() < 0.25:
            freq = scale[int(rng.integers(0, len(scale)))]
        idx += 1
        if stem == "ambient" and rng.random() < 0.32:
            pos += note_step
            continue
        ndur = min(note_step * (1.8 if stem == "ambient" else 1.25), duration_sec - pos)
        start = int(pos * SR)
        m = int(ndur * SR)
        if m <= 32 or start + m > n:
            break
        nt = np.arange(m, dtype=np.float32) / SR
        atk = min(int(SR * (0.16 if stem == "ambient" else 0.025)), m // 3)
        env = np.exp(-nt * (1.4 if stem == "ambient" else 2.6))
        if atk > 0:
            env[:atk] *= np.linspace(0.0, 1.0, atk, dtype=np.float32)
        voice = _synth_voice(nt, freq, timbre, stem) * env * 0.26
        pan = float(0.25 + 0.5 * rng.random())
        left[start : start + m] += voice * (1.0 - pan * 0.65)
        right[start : start + m] += voice * (0.35 + pan * 0.65)
        pos += note_step

    # Rhythmic low drum pulse for economy / tension / war
    if stem in ("economy", "tension", "war"):
        drum_gap = beat_sec * (2.0 if stem == "economy" else (1.0 if stem == "tension" else 0.5))
        dp = 0.0
        while dp < duration_sec - 0.3:
            ds = int(dp * SR)
            dm = min(int(SR * 0.24), n - ds)
            if dm > 32:
                dt = np.arange(dm, dtype=np.float32) / SR
                df = 95.0 * np.exp(-dt * 12.0) + 42.0
                drum = np.sin(2.0 * math.pi * np.cumsum(df) / SR) * np.exp(-dt * 11.0)
                amp = 0.20 if stem == "economy" else (0.28 if stem == "tension" else 0.36)
                left[ds : ds + dm] += drum * amp
                right[ds : ds + dm] += drum * amp
            dp += drum_gap

    # Gentle stereo feedback echo shimmer
    delay = int(SR * 0.32)
    if n > delay:
        left[delay:] += 0.22 * right[:-delay]
        right[delay:] += 0.22 * left[:-delay]

    stereo = np.stack([left, right], axis=1)
    stereo = _apply_seamless_loop(stereo)
    peak = float(np.max(np.abs(stereo))) or 1.0
    target_rms = 0.16
    rms = float(np.sqrt(np.mean(stereo**2))) or 1e-6
    gain = min(target_rms / rms, 0.89 / peak)
    return (stereo * gain).astype(np.float32)


def _synth_ambience(kind: str, seed: int, duration_sec: float) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = int(SR * duration_sec)
    white_l = rng.standard_normal(n).astype(np.float32)
    white_r = rng.standard_normal(n).astype(np.float32)
    # One-pole smoothing for lush pink/brown water/wind noise
    alpha = {"amb_river": 0.04, "amb_wind": 0.025, "amb_forest": 0.07,
             "amb_steppe": 0.03, "amb_coast": 0.02, "amb_city": 0.09}[kind]
    # Vectorized FFT low-pass for speed and zero loop overhead
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    cutoff = 250.0 + alpha * 18000.0
    filt = 1.0 / np.sqrt(1.0 + (freqs / cutoff) ** 2)
    l = np.fft.irfft(np.fft.rfft(white_l) * filt, n=n).astype(np.float32)
    r = np.fft.irfft(np.fft.rfft(white_r) * filt, n=n).astype(np.float32)
    t = np.arange(n, dtype=np.float32) / SR
    swell = 0.65 + 0.35 * np.sin(2.0 * math.pi * (0.14 if kind == "amb_coast" else 0.09) * t)
    stereo = np.stack([l * swell, r * swell], axis=1)
    stereo = _apply_seamless_loop(stereo, 2.0)
    peak = float(np.max(np.abs(stereo))) or 1.0
    return (stereo * (0.28 / peak)).astype(np.float32)


def _synth_sfx(kind: str, seed: int) -> np.ndarray:
    n = int(SR * (2.2 if kind in ("sfx_epoch_advance", "sfx_wonder_built", "sfx_peace_bells") else 1.2))
    t = np.arange(n, dtype=np.float32) / SR
    freqs_map = {
        "sfx_epoch_advance": [261.63, 329.63, 392.0, 523.25],
        "sfx_crisis_alert": [146.83, 155.56, 220.0],
        "sfx_decree_seal": [180.0, 95.0],
        "sfx_treaty_signed": [293.66, 369.99, 440.0],
        "sfx_battle_horn": [130.81, 196.0],
        "sfx_step_year": [392.0, 523.25],
        "sfx_war_declared": [110.0, 146.83, 164.81],
        "sfx_peace_bells": [329.63, 392.0, 493.88, 659.25],
        "sfx_law_enacted": [261.63, 392.0, 523.25],
        "sfx_wonder_built": [220.0, 277.18, 329.63, 440.0, 659.25],
        "sfx_secession_drum": [98.0, 73.42],
        "sfx_focus_done": [349.23, 440.0, 523.25],
        "sfx_s1_pottery": [392.0, 587.33, 783.99],
        "sfx_s1_stone_axe": [164.81, 110.0],
        "sfx_s1_cowrie": [1046.5, 1318.5, 1567.98, 1760.0],
        "sfx_s1_slave_drum": [82.41, 65.41, 82.41],
        "sfx_s1_bronze_pour": [220.0, 293.66, 440.0],
        "sfx_s1_oracle_crack": [698.46, 880.0, 349.23],
        "sfx_s1_harvest_flute": [329.63, 392.0, 523.25, 440.0],
        "sfx_s1_oath_horn": [130.81, 174.61, 261.63],
        "sfx_s1_flood_warn": [146.83, 138.59, 110.0],
        "sfx_s1_canal_sluice": [196.0, 246.94, 329.63],
        "sfx_s1_clay_seal": [220.0, 146.83],
        "sfx_s1_temple_gong": [110.0, 220.0, 329.63, 440.0],
    }
    sig = np.zeros(n, dtype=np.float32)
    notes = freqs_map.get(kind, [261.63])
    for i, f in enumerate(notes):
        offset = i * 0.11
        env = np.where(t >= offset, np.exp(-(t - offset) * 2.2), 0.0)
        sig += np.sin(2.0 * math.pi * f * t) * env * 0.25
    stereo = np.stack([sig, np.roll(sig, 180)], axis=1)
    peak = float(np.max(np.abs(stereo))) or 1.0
    return (stereo * (0.72 / peak)).astype(np.float32)


def _tileable_fbm(res: int, seed: int, octaves: int = 5) -> np.ndarray:
    """Fast tileable spectral fractal noise in [0, 1] using FFT."""
    rng = np.random.default_rng(seed)
    phase = rng.uniform(0.0, 2.0 * math.pi, (res, res // 2 + 1))
    amp = rng.normal(0.0, 1.0, (res, res // 2 + 1))
    ky = np.fft.fftfreq(res)[:, None] * res
    kx = np.fft.rfftfreq(res)[None, :] * res
    r = np.sqrt(kx * kx + ky * ky)
    r[0, 0] = 1.0
    # Smooth multi-octave spectral slope matching 1/f^beta terrain
    beta = 1.35 + (octaves - 4) * 0.15
    spec = amp * np.exp(1j * phase) / (r**beta)
    spec[0, 0] = 0.0
    field = np.fft.irfft2(spec, s=(res, res)).astype(np.float32)
    lo, hi = float(field.min()), float(field.max())
    return (field - lo) / max(1e-6, hi - lo)


def _generate_pbr_set(out_dir: Path, name: str, c1: tuple[int, int, int], c2: tuple[int, int, int], rough_base: float, res: int, seed: int) -> None:
    folder = out_dir / name
    folder.mkdir(parents=True, exist_ok=True)
    h = _tileable_fbm(res, seed, octaves=5)
    detail = _tileable_fbm(res, seed + 101, octaves=6)
    blend = np.clip(0.68 * h + 0.32 * detail, 0.0, 1.0)[..., None]
    col1 = np.array(c1, dtype=np.float32)
    col2 = np.array(c2, dtype=np.float32)
    albedo = np.clip(col1 * (1.0 - blend) + col2 * blend + (detail[..., None] - 0.5) * 26.0, 0, 255).astype(np.uint8)
    Image.fromarray(albedo, "RGB").save(folder / "albedo.png", "PNG", compress_level=3)

    # Tangent-space normal map from wrapped height gradients
    dx = np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)
    dy = np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)
    strength = 4.5
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack([(nx / norm * 0.5 + 0.5), (ny / norm * 0.5 + 0.5), (nz / norm * 0.5 + 0.5)], axis=-1)
    Image.fromarray(np.clip(normal * 255.0, 0, 255).astype(np.uint8), "RGB").save(folder / "normal.png", "PNG", compress_level=3)

    rough_min = 0.55 if name == "weathered_bronze" else 0.72
    rough_f = np.clip(rough_base + (detail - 0.5) * 0.16, rough_min, 0.98)
    rough = np.clip(np.ceil(rough_f * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(rough, "L").save(folder / "roughness.png", "PNG", compress_level=3)


def _generate_lore_json(out_dir: Path) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    lore = {
        "schema": "htm-encyclopedia-zh-v2.5",
        "epochs": [
            {"id": eid, "title": title, "timbre": timbre, "summary": f"{title}见证了人类在灌溉、法度、商贸与军事组织上的重大跃迁。"}
            for eid, title, _, _, timbre in EPOCHS
        ],
        "basins": [
            {"name": "西河流域", "role": "农本发源地，冲积肥沃，适合优先修筑干渠与常平官仓。"},
            {"name": "中州大河", "role": "四战之地，交通枢纽，易成霸权争夺焦点。"},
            {"name": "东川盆地", "role": "手工业与商贸重镇，宜发展百工行会与通商协定。"},
            {"name": "南江谷地", "role": "书院林立，文教昌盛，学者阶层权势显著。"},
            {"name": "北原高地", "role": "关隘险峻，畜牧发达，骑兵机动性强但粮仓易受旱灾考验。"},
            {"name": "沧海三角洲", "role": "深水港湾与海岛链，大航海纪元可掌控全球商路。"},
        ],
        "mechanics_notes": {
            "market": "采用维多利亚 3 价格公式：base * (1 + 0.75 * clamp((买单-卖单)/min(买单,卖单), -1, 1))，结合 MAPI 混合全国市场价与本地州价。",
            "politics": "五大利益集团权势总和严格等于 10,000 bps；合法性低于 25% 禁止发起新立法；激进度 >=75% 触发独立革命。",
            "focus": "参照钢铁雄心 4 架构：五分支 35 项国策 DAG，支持前置依赖、互斥锁与 AI 加权自选。",
            "loyalty": "参照文明 6 忠诚度压力公式：人口 × (10 - 距离) × 时代倍率，归零即独立建军叛藩。",
        },
    }
    (out_dir / "encyclopedia_zh.json").write_text(json.dumps(lore, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True, help="Output assets/packs root directory")
    parser.add_argument("--preset", choices=["fast", "release"], default="release")
    args = parser.parse_args()

    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise SystemExit("ffmpeg is required on PATH")

    stem_dur = 12.0 if args.preset == "fast" else 90.0
    amb_dur = 10.0 if args.preset == "fast" else 50.0
    tex_res = 512 if args.preset == "fast" else 2048
    ogg_q = "6" if args.preset == "fast" else "8"

    audio_root = args.out / "custom_audio"
    pbr_root = args.out / "v2_pbr"
    lore_root = args.out / "v2_lore"
    audio_root.mkdir(parents=True, exist_ok=True)
    pbr_root.mkdir(parents=True, exist_ok=True)

    manifest: dict = {
        "schema": "htm-custom-audio-manifest-v1",
        "target_lufs": -16.0,
        "crisis_attenuation_db": -10.0,
        "crisis_attenuation_sec": 24.0,
        "fallback_pack": "valley_012",
        "epochs": {},
        "biomes": {},
        "cues": {},
    }

    with tempfile.TemporaryDirectory(prefix="htm-audio-") as tmp:
        tmp_dir = Path(tmp)
        for ei, (eid, title, scale, bpm, timbre) in enumerate(EPOCHS):
            stems_map = {}
            for si, stem in enumerate(STEMS):
                wav_p = tmp_dir / f"{eid}_{stem}.wav"
                rel = f"{eid}_{stem}.ogg"
                ogg_p = audio_root / rel
                data = _synth_stem(1000 + ei * 37 + si * 7, scale, bpm, timbre, stem, stem_dur)
                _write_wav(wav_p, data)
                _encode_ogg(ffmpeg, wav_p, ogg_p, quality=ogg_q)
                stems_map[stem] = rel
                wav_p.unlink(missing_ok=True)
            manifest["epochs"][eid] = {"title": title, "file": stems_map["ambient"], "stems": stems_map}
            print(f"[audio] Generated epoch {eid} (4 stems)")

        for bi, bname in enumerate(("amb_river", "amb_wind", "amb_forest", "amb_steppe", "amb_coast", "amb_city")):
            wav_p = tmp_dir / f"{bname}.wav"
            rel = f"{bname}.ogg"
            _write_wav(wav_p, _synth_ambience(bname, 5000 + bi * 19, amb_dur))
            _encode_ogg(ffmpeg, wav_p, audio_root / rel, quality=ogg_q)
            manifest["biomes"][bname] = rel
            wav_p.unlink(missing_ok=True)

        for ti, (tid, title, scale, bpm, timbre) in enumerate(STAGE1_EXTRA_TRACKS):
            wav_p = tmp_dir / f"{tid}.wav"
            rel = f"{tid}.ogg"
            data = _synth_stem(7000 + ti * 41, scale, bpm, timbre, "ambient", stem_dur)
            _write_wav(wav_p, data)
            _encode_ogg(ffmpeg, wav_p, audio_root / rel, quality=ogg_q)
            manifest.setdefault("stage1_tracks", {})[tid] = {"title": title, "file": rel}
            wav_p.unlink(missing_ok=True)
            print(f"[audio] Generated Stage-1 track {tid}")

        sfx_names = [
            "sfx_epoch_advance", "sfx_crisis_alert", "sfx_decree_seal", "sfx_treaty_signed",
            "sfx_battle_horn", "sfx_step_year", "sfx_war_declared", "sfx_peace_bells",
            "sfx_law_enacted", "sfx_wonder_built", "sfx_secession_drum", "sfx_focus_done",
            "sfx_s1_pottery", "sfx_s1_stone_axe", "sfx_s1_cowrie", "sfx_s1_slave_drum",
            "sfx_s1_bronze_pour", "sfx_s1_oracle_crack", "sfx_s1_harvest_flute", "sfx_s1_oath_horn",
            "sfx_s1_flood_warn", "sfx_s1_canal_sluice", "sfx_s1_clay_seal", "sfx_s1_temple_gong",
        ]
        for si, sname in enumerate(sfx_names):
            wav_p = tmp_dir / f"{sname}.wav"
            rel = f"{sname}.ogg"
            _write_wav(wav_p, _synth_sfx(sname, 9000 + si * 11))
            _encode_ogg(ffmpeg, wav_p, audio_root / rel, quality=ogg_q)
            manifest["cues"][sname] = rel
            wav_p.unlink(missing_ok=True)

    (audio_root / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    for bi, (bname, c1, c2, rough) in enumerate(BIOME_TEXTURES):
        _generate_pbr_set(pbr_root, bname, c1, c2, rough, tex_res, 2000 + bi * 53)
        print(f"[pbr] Generated {bname} ({tex_res}x{tex_res} albedo/normal/roughness)")

    _generate_lore_json(lore_root)
    total_bytes = sum(p.stat().st_size for p in args.out.rglob("*") if p.is_file())
    print(f"DONE preset={args.preset} total_generated={total_bytes / (1024*1024):.2f} MiB in {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
