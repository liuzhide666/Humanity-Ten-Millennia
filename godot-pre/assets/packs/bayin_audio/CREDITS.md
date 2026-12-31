# 《八音》 Phase 1 Audio Pack — Provenance & Credits

- **License**: CC0-1.0 (self-authored deterministic offline physical-model synthesis; zero third-party samples).
- **Generator**: `tools/generate_bayin_audio.py` (Python 3.12 stdlib + NumPy + FFmpeg `libvorbis`).
- **Exact Reproduction**:
  ```bash
  python3 -B tools/generate_bayin_audio.py
  python3 -B tools/verify_bayin_audio.py
  ```
- **Physical Models**:
  - **曾侯乙双音编钟 (Zeng Houyi Bianzhong)**: elliptical bronze shell split-doublet modal bank (`[1.000, 1.996, 2.758, 3.012, 4.115, 5.402, 6.720]`), orthogonal quadrupole *sui/gu* selectivity (`-21 dB` nodal suppression, major 3rd ratio `2^(4/12)`), leather-wrapped wood mallet transient.
  - **泗滨编磬 (Bianqing)**: free-free limestone bar bending modes (`[1.000, 2.756, 5.404, 8.933]`).
  - **贾湖骨笛 (Gudi)**: air-jet turbulence, chiff, cylindrical bore odd/even harmonics, rising scoop, delayed `4.8 Hz` vibrato.
  - **陶埙 (Xun)**: Helmholtz cavity resonator with ceramic soft roll-off.
  - **古瑟 (Se)**: block Karplus-Strong silk waveguide + paulownia soundboard multi-peak resonance.
  - **建鼓 (Jiangu)**: Bessel circular membrane modes (`[1.000, 1.593, 2.136, 2.295, 2.653, 2.918, 3.156]`), `+14%` tension glide, hollow wood barrel cavity.
  - **Watershed Ambiences (Mono)**: Minnaert water bubbles, dual-mode Aeolian gorge formants, reed/canopy bursts, pitch-swept bird calls, oar splashes, stick-slip timber creaks, syllabic-rate murmur formants.

- **Pack Size**: 3644978 bytes (3.48 MiB) across 32 `.ogg` files.
