# Phase 1 《八音》 Audio System Blueprint — `explorer_p1_audio_1`

> **Role**: READ-ONLY Explorer (`M1` Phase 1 — `216`节点底座与去AI壳, `36` audio items out of `296` Phase 1 / `114` total V4.0 audio budget)
> **Repo State Verified**: `feat/v4-china-feudal` @ `264c66e` (read-only inspection; zero repo files modified)
> **Primary Targets**: Master Plan §V, §VII, §VIII, redline `A8`, gates `G-ENG` / `G-DEAI`, zero `AudioStreamInteractive`.

---

## 1. Existing Audio Inventory & Audit Findings

### 1.1 Code & Bus Layout
| File | Key Symbols / Facts | Issues / Leaks Found |
|---|---|---|
| `godot-pre/default_bus_layout.tres` (33 lines) | 5 buses: `Master` (`0.0 dB`), `Music` (`-6.0 dB`), `Ambience` (`-9.0 dB`), `UI` (`-4.0 dB`), `Alerts` (`-3.0 dB`). No limiter/effects baked in. | No `Master` true-peak safety limiter. Note `audio_director.gd:52` converts default bus dB into `0–100%` slider values (`Music ≈ 50.1%`, `Ambience ≈ 35.5%`, `UI ≈ 63.1%`, `Alerts ≈ 70.8%`). |
| `godot-pre/view/audio_director.gd` (466 lines) | `AUDIO_ROOT` (`valley_012/audio/`), `RIVER_ROOT` (`river_a04/audio/`), `CUSTOM_ROOT` (`custom_audio/`), `KENNEY_ROOT` (`river_15/`). Exposes `BUSES`, `set_muted`, `get_volume`, `set_volume`, `set_river_arrangement`, `set_season_music`, `play_biome_ambience`, `set_ambience_distance`, `play_alert_deduped`, `play_ui_sfx`, `play_receipt`, `play_pottery_completed`, `play_post_commit_save_chime`, `set_epoch_music`, `play_stage1_track`, `play_custom_cue`, `begin_crisis_attenuation`, `end_crisis_attenuation`, `shutdown`. | **LEAK #1 (`:426-436`)**: `_play_custom_music_loop()` ALWAYS calls `_player("Music")` (`add_child(AudioStreamPlayer.new())`) and NEVER stops/retires previous `Music` players → unbounded overlapping node leak on every epoch/track switch. **LEAK #2 (`:73-90`)**: `shutdown()` does NOT kill `crisis_tween` and does NOT clear `stem_players`. **BUG #3 (`:364-369`)**: raw `.wav` load dumps full file bytes (incl. RIFF header) into `AudioStreamWAV.data` without header parsing. **BUG #4 (`:406-436`)**: `_try_play_stems()` / `_play_custom_music_loop()` never set `stream.loop = true` and do not coordinate with `_crossfade()` voices. **BUG #5**: zero `AudioStreamSynchronized`, zero hardware device clock / bar quantization, zero `AudioStreamPlayer3D` mono spatial rig or height-driven LPF. **OK**: zero `AudioStreamInteractive` references anywhere in repo (`rg` confirmed 0 hits). |
| `godot-pre/view/atlas.gd` | Instantiates `audio_director.gd` (`:53`), wires `cue_player = audio.sfx_player` (`:146`), gates startup music/ambience behind `if not has_smoke_fast:` (`:147-149`), connects `v2_desk.epoch_changed` (`:165`) and `v2_desk.sfx_requested` (`:166`), updates distance from `map_view.zoom` (`:329`), calls `audio.play_biome_ambience(...)` (`:839`), calls `audio.shutdown()` in `drain_and_quit()` (`:1184-1191`). | Must keep `if not has_smoke_fast:` gate so `--htm-smoke-fast` stays `<= 15 s` with zero looping `.ogg` decoders. Note `audio.shutting_down` guard in `drain_and_quit()` is already clean. |
| `godot-pre/view/v2_millennia_desk.gd` (`:576-589`, `:616`) | `DOMAIN_SFX` maps 12 domains to `sfx_s1_*` cues (all currently unbacked empty slots in `custom_audio/manifest.json`), emits `sfx_crisis_alert` on rejected commands. | None of `sfx_s1_*` exist on disk yet. |
| `crates/civ-protocol/src/v2.rs` (`:196-209`, `:273-281`) | Defines `audio_slot()` (`e01_neolithic`..`e10_industrial`) and `audio_biome()` (`amb_river`, `amb_wind`, `amb_forest`, `amb_steppe`, `amb_coast`). | Keep mapping compatible in manifest/director. |
| `crates/civ-gdext/src/world_bridge.rs` (`:985`) | Exposes `"epoch_audio": world.epoch.audio_slot()`. | No Rust changes needed for Phase 1 audio. |
| `godot-pre/export_presets.cfg` (`:8`, `:24`) | `include_filter` lists `custom_audio/*`, `valley_012/*.json`, `river_a04/CREDITS.md`, `v3_models/*.glb`, `map_reliefs/*.png`. | **Must add** `assets/packs/bayin_audio/*.ogg,assets/packs/bayin_audio/*.json,assets/packs/bayin_audio/*.md` to BOTH `[preset.0]` and `[preset.1]`. |
| `godot-pre/qa/{audio_probe,music_a04,audio_loop_capture}.gd` | Existing QA scripts tested by `tools/river_ci_client.py:42`. | **Must remain 100% backward-compatible** (preserve existing `audio_director.gd` public API, properties `low_pass`, `grass`, `sfx_player`, `alert_player`, `duck_db`, `current_track`, `fades`). |

### 1.2 Current Audio Assets on Disk (Baseline Measurements)
Measured directly via `ffmpeg 6.1.1 -af ebur128=peak=true` and `f32le` endpoint checks:
- **`godot-pre/assets/packs/valley_012/audio/` (13 `.ogg` files — FROZEN, DO NOT EDIT)**:
  - Music (`64.0 s`): `music_morning_mist.ogg` (`-14.8 LUFS`, `-3.4 dBFS`, manifest `loop_seam_delta=0.19786`, raw decoded `|x[-1]-x[0]|=0.00148`), `music_harvest_work.ogg` (`-16.4 LUFS`, manifest `0.19489`), `music_winter_field.ogg` (`-15.3 LUFS`, manifest `0.15653`).
  - Ambience (`16.0 s`): `amb_river.ogg` (`-18.9 LUFS`, `-7.2 dBFS`, `|x[-1]-x[0]|=0.02810` FAIL), `amb_wetland.ogg` (`0.02287` FAIL), `amb_settlement_murmur.ogg` (`0.01494` FAIL), `amb_fields.ogg` (`0.01213` FAIL), `amb_wind.ogg` (`0.00227`), `amb_forest_birds.ogg` (`0.00273`).
  - SFX (`0.45–0.85 s`): `sfx_decree_seal.ogg` (`-19.3 LUFS`, `-4.3 dBFS`, `0.00331`), `sfx_crisis_alert.ogg` (`-12.9 LUFS`, `0.01841`), `sfx_human_takeover.ogg` (`-12.8 LUFS`, `0.02033`), `sfx_settlement_chime.ogg` (`-12.3 LUFS`, `0.01115`).
- **`godot-pre/assets/packs/river_a04/audio/` (7 `.ogg` files — DO NOT EDIT)**:
  - `music_river_reeds.ogg` (`60.0 s`, `-14.9 LUFS`, `-3.3 dBFS`, `|x[-1]-x[0]|=0.00386`), `music_river_paddles.ogg` (`60.0 s`, `0.00374`), `amb_highland_grass.ogg` (`24.0 s`, `0.00012`), `sfx_{queue,applied,refused,pottery}.ogg` (`0.66–0.68 s`, `0.00357–0.00499`).
  - Note: `river_a04/compose_river.py` imports `scipy` which is **MISSING** in this VM, so it is not reproducible locally without refactoring.
- **`godot-pre/assets/packs/river_15/` (4 Kenney CC0 `.ogg` UI files)**: `click_002.ogg`, `switch_002.ogg`, `confirmation_002.ogg`, `error_001.ogg`.
- **`godot-pre/assets/packs/custom_audio/manifest.json`**: schema `htm-custom-audio-manifest-v1`; ALL epoch/biome/cue slots are currently empty `""`.
- **`tools/generate_v2_assets.py`**: legacy AI-slop generator — raw `np.sin(...)` voices (`:117-145`), raw sine drone (`:166-170`), random 8-note motifs (`:179-186`), single-pole white-noise FFT ambience (`:238-257`), and sine arpeggio SFX with `np.roll(sig, 180)` (`:260-297`). Do NOT extend this file for 《八音》; build a clean dedicated pipeline.

---

## 2. Local Tooling & Offline Reproducibility Assessment

| Tool / Library | Status | Details |
|---|---|---|
| `ffmpeg` / `ffprobe` | **INSTALLED** | `6.1.1-3ubuntu5` with `ebur128`, `loudnorm`, `astats`, `alimiter`, `acompressor`, `highpass`, `lowpass`, `bandpass`, `equalizer`, `anequalizer`, `firequalizer`, `aecho`, `afade`, `acrossfade`; encoders `libvorbis`, `libopus`, `flac`, `pcm_s16le`, `pcm_s24le`. |
| `python3` | **INSTALLED** | `3.12.16` with `numpy 2.5.5`, `wave`, `struct`, `math`, `json`, `tomllib` (stdlib). |
| `scipy`, `soundfile`, `pydub`, `librosa`, `sox`, `fluidsynth`, `timidity` | **MISSING** | Pure Python stdlib + `numpy` + `ffmpeg` is REQUIRED for zero-dependency reproducible builds. |
| `/usr/share/sounds/sf2/TimGM6mb.sf2` | Present | Unused (no `fluidsynth`/`timidity` CLI installed; GM soundfonts also lack authentic Zeng Houyi dual-tone bianzhong/bianqing/gudi). |
| Godot `4.7.2` | **CACHED** | `/home/antigravity/.cache/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64.zip` + export templates `.tpz` (not currently extracted on `PATH`). Supports `AudioStreamSynchronized` (introduced in Godot 4.3). |
| Network | `NET_OK 200` | However, per task & CI reproducibility rules, Phase 1 MUST NOT depend on arbitrary external downloads. **Primary strategy**: 100% deterministic, offline, CC0-1.0 self-authored physical-model & natural-texture synthesis pipeline (`tools/generate_bayin_audio.py`). `custom_audio/manifest.json` stays available for optional CI-audited CC0 recorded sample overrides. |

---

## 3. Phase 1 《八音》 Architecture Blueprint

### 3.1 New Frozen-Safe Pack Location
- Create **`godot-pre/assets/packs/bayin_audio/`** (NEVER touch `valley_012/`, `river_a04/`, or `river_15/`):
  - `*.ogg` (deterministic `libvorbis -q:a 5 -ar 44100 -fflags +bitexact`)
  - `audio_bayin_manifest.json` (schema `"htm-bayin-audio-manifest-v1"`)
  - `CREDITS.md` (CC0-1.0 local physical synthesis provenance, exact CLI reproduction command)

### 3.2 Dual-Deck `AudioStreamSynchronized` + Hardware Clock Quantizer (`audio_director.gd`)
Strictly **ZERO `AudioStreamInteractive`** (avoids Godot 4.7.2 bugs `#94538/#99384/#110216`).

1. **Fixed Pre-Allocated Player Pool (Zero Runtime Allocations / Zero Leaks)**:
   - Music Dual Deck (`bus = "Music"`): `deck_a: AudioStreamPlayer`, `deck_b: AudioStreamPlayer`. Each holds an `AudioStreamSynchronized` with 4 locked streams (`0: ambient`, `1: economy`, `2: tension`, `3: war`) sharing exact sample rate (`44100 Hz`), BPM, bar count, and exact PCM frame length (`0` inter-stem drift guaranteed by Godot mixer).
   - Ambience (`bus = "Ambience"`): `amb_deck_a`, `amb_deck_b`, `amb_grass` (existing 3-player bounded design kept for `music_a04.gd` compatibility).
   - UI SFX Ring Pool (`bus = "UI"`): fixed array `sfx_pool: Array[AudioStreamPlayer]` of size `4` (index rotates `0..3`; `sfx_player` points to `sfx_pool[0]` or most recently triggered player for `audio_probe.gd` / `music_a04.gd` compatibility).
   - Alerts (`bus = "Alerts"`): `alert_player` (1 persistent player).
   - 3D Spatial Pool (optional rig attached for wharf diorama, `bus = "Ambience"`): `spatial_pool: Array[AudioStreamPlayer3D]` of size `6`, accepting **strictly mono** streams (`stream.is_monophonic() == true` check or manifest `channels == 1` assertion), `attenuation_model = ATTENUATION_INVERSE_DISTANCE`, `unit_size = 8.0`, `max_distance = 64.0`, height-driven LPF cutoff (`lerpf(16000.0, 1400.0, clampf(listener_alt_ratio, 0.0, 1.0))` applied on `Ambience` bus `low_pass` or dedicated spatial filter bus `"SpatialAmbience"` sending to `"Ambience"` — keep `"Ambience"` bus index `2` and `"BUSES"` 5-element contract intact for `audio_probe.gd`!).
   - **Total child nodes**: strictly constant after `_ready()` (`10` 2D players + up to `6` 3D players when enabled). **Zero** `AudioStreamPlayer.new()` calls during gameplay!

2. **Hardware Device Clock & Bar Quantizer**:
   - Compute hardware-compensated song position on active deck:
     ```gdscript
     func get_hardware_song_time(player: AudioStreamPlayer) -> float:
         if player == null or not player.playing:
             return 0.0
         var raw := player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
         return maxf(0.0, raw)
     ```
   - Track wrapped continuous timeline across loop boundaries using `bar_duration_sec = 4.0 * 60.0 / bpm` and `suite_duration_sec = bars * bar_duration_sec`.
   - Maintain monotonic guard against mix-buffer jitter; schedule pending deck switches (`queue_bayin_suite(suite_id, weights)`) to fire on the next bar boundary (`ceil(song_time / bar_duration_sec) * bar_duration_sec`).
   - Within a suite, adjust intensity weights (`ambient/economy/tension/war`) via `AudioStreamSynchronized.set_sync_stream_volume(i, linear_to_db(maxf(w, 0.0001)))` ramped smoothly with zero phase discontinuity.
   - Across suites, equal-power crossfade `deck_a` ↔ `deck_b` (`sin(θ)`/`cos(θ)` over `1` bar or `MUSIC_FADE_SEC = 2.0 s`), then `stop()` and `stream = null` on outgoing deck.
   - Simulated 10-minute (`600 s`) drift check: monotonic accumulator anchored to `suite_duration_sec` and hardware clock offset guarantees drift **`< 0.04 s`** over `600 s`.

3. **Leak & Bug Fixes Inside `audio_director.gd`**:
   - Rewrite `_play_custom_music_loop()` to route through the dual-deck crossfader instead of allocating orphan `AudioStreamPlayer` children.
   - Fix `shutdown()` to kill `crisis_tween`, `deck_tween`, `duck`, and ALL entries in `fades`; stop & null streams on `deck_a/b`, `amb_deck_a/b`, `amb_grass`, `sfx_pool`, `alert_player`, `stem_players`, `spatial_pool`; clear `tracks`, `source_streams`, `pottery_events`, `last_alert_time`.
   - Fix `_custom_stream()` `.wav` loading to parse RIFF/fmt/data chunks properly (or restrict runtime raw loading to `.ogg`/`.mp3` and use `ResourceLoader` for imported `.wav`).
   - Enforce `stream.loop = true` on all looping music/ambience streams in `bayin_audio`.
   - Preserve 100% compatibility with `audio_probe.gd`, `music_a04.gd`, and `audio_loop_capture.gd`.

4. **Bus Layout Safety (`default_bus_layout.tres`)**:
   - Keep all 5 bus indices/names unchanged (`0: Master`, `1: Music`, `2: Ambience`, `3: UI`, `4: Alerts`).
   - Add an `AudioEffectLimiter` (ceiling `-1.0 dB`, threshold `-1.5 dB`) on `Master` (index `0`) as final true-peak guardrail against summed stem/SFX peaks (`A8`). Verify `audio_probe.gd` continues passing.

### 3.3 Offline Physical Synthesis Pipeline (`tools/generate_bayin_audio.py`)
Pure Python 3.12 stdlib + `numpy 2.5.5` + `ffmpeg 6.1.1` (zero `scipy`!). Deterministic fixed per-asset seeds (`numpy.random.default_rng(seed)`).

**Anti-AI-Slop Rules Enforced**:
- **NO** raw sine oscillators (every voice requires physical excitation + multi-mode inharmonic/cavity/waveguide resonator + body/room radiation).
- **NO** flat white-noise ambience (every ambience bed requires physically structured multi-layer acoustic events + time-varying resonant formants).
- **NO** tail zero-cutoff on loops (circular equal-power `sin/cos` crossfade of `2.0 s`, zero edge fade-to-zero!).
- **Spectral Flatness Screen**: verify ambience beds are NOT flat white noise (spectral flatness `< 0.35` on natural beds).
- **Loop Seam Verification**: decoded stereo/mono OGG wrap `max(|x[-1] - x[0]|) < 0.01`, plus 100 ms RMS delta & curvature check.

**Pure-NumPy DSP Primitives**:
- Circular FFT bandpass/peaking/shelving filters for loops (inherently wrap-continuous!).
- Vectorized biquad / state-variable filter (compiled loop over short blocks or overlap-add FFT) for transient bursts & dynamic sweeps.
- Circular early-reflection hall convolution (timber hall for `mus_e03`, stone/earth chamber for `mus_e02`, open river valley for `mus_e01`, 6–10 prime-spaced taps wrapping modulo `N`).

**《八音》 Physical Instrument Models**:
1. **曾侯乙双音编钟 (Zeng Houyi Dual-Tone Bianzhong)**:
   - Elliptical cross-section split-doublet shell modal bank:
     - *sui* (正鼓音, `f_sui`) ratios: `[1.000, 1.996, 2.758, 3.012, 4.115, 5.402]` (with close doublet beating `Δf ∈ [0.3, 1.4] Hz`).
     - *gu* (侧鼓音, `f_gu = f_sui * 2^(interval/12)`, `interval ∈ {3, 4}` minor/major 3rd): selectively excites orthogonal quadrupole modes while suppressing nodal partner by `-18 to -24 dB`.
     - Frequency-dependent exponential damping `γ_k = γ_0 * (f_k / f_0)^0.85`.
     - Excitation: bandpass-shaped leather-wrapped wooden mallet burst (`280–2600 Hz`, `6–10 ms`).
2. **泗滨编磬 (Bianqing Limestone Chime)**:
   - Free-free stone bar transverse bending modes `[1.000, 2.756, 5.404, 8.933]` (±1–2% slab jitter), horn/wood mallet impulse (`1200–6500 Hz`), glassy mineral decay.
3. **贾湖骨笛 (Gudi Bone Flute)**:
   - Air-jet turbulence excitation (`1200–4800 Hz` bandpass breath noise), cylindrical bore odd/even formant bank, chiff transient, rising pitch scoop (`-22 cents`, `30 ms`), delayed finger vibrato (`4.8 Hz`), microtonal breath jitter.
4. **陶埙 (Xun Vessel Ocarina)**:
   - Helmholtz cavity resonator: dominant warm fundamental, strongly damped 2nd/3rd harmonics, breath turbulence band centered near `1.0–2.4× f0`, ceramic soft low-pass roll-off.
5. **古瑟 (Se Silk Zither)**:
   - Karplus-Strong plucked-string waveguide (fractional delay + silk low-pass loop damping + stiff-string dispersion), shaped by paulownia soundboard multi-peak body resonance (`140, 290, 520, 980 Hz`).
6. **建鼓 (Jiangu Ceremonial Drum)**:
   - Stretched circular membrane Bessel-zero modes (`1.000, 1.593, 2.136, 2.295, 2.653, 2.918, 3.156`), tension pitch glide (`+14% → 0%`, `40 ms`), thick leather beater impulse, hollow wooden cavity resonance.

**Natural Ambience Acoustic Beds (Mono, 16.0 s circular loops)**:
- `amb_bayin_yellow_river.ogg`: layered low-mid river surge + slow eddy LFOs + randomized Minnaert water bubble/lap resonant pings (`400–2400 Hz`).
- `amb_bayin_yangtze_marsh.ogg`: reed-bed rustle clusters + soft lapping shoreline pings.
- `amb_bayin_loess_wind.ogg`: dual-mode Aeolian gorge formant whistles + circularly correlated gust envelope.
- `amb_bayin_mountain_forest.ogg`: canopy wind gusts + leaf-tip grain bursts + sparse pitch-swept bird formant calls.
- `amb_bayin_steppe_frontier.ogg`: cold low resonant plain wind + dry grass whispers.
- `amb_bayin_wharf_bustle.ogg`: rhythmic oar splash bursts + stick-slip boat-hull creaks + syllabic-rate (`3–5 Hz`) formant murmur.

**Two-Pass Loudness Normalization & Verification**:
- Measure WAV master via `ffmpeg -af ebur128=peak=true`.
- Normalize to exact category target, apply safety soft-limiter (`alimiter=limit=-1.2dB:attack=5:release=50`), encode `libvorbis -q:a 5 -ar 44100 -fflags +bitexact`, then **re-measure the final decoded `.ogg`**:
  - Music (`mus_*.ogg`, stereo): **`-16.0 LUFS ± 1.0 LU`**, True Peak **`<= -1.0 dBTP`**, `loop_seam_delta < 0.01`.
  - Ambience (`amb_bayin_*.ogg`, **mono**): **`-20.0 LUFS ± 1.0 LU`**, True Peak **`<= -1.0 dBTP`**, `loop_seam_delta < 0.01`.
  - SFX (`sfx_*.ogg`, **mono**): **`-18.0 LUFS ± 1.0 LU`** (measured with `ebur128` integrated/momentary; short `< 0.5 s` percussive cues note exact integrated + momentary LUFS in manifest so gating never reports `-inf`), True Peak **`<= -1.0 dBTP`**.

---

## 4. Phase 1 `36` Audio Items Breakdown (`18 MUS` + `18 SFX`)

Matches Master Plan §VII–VIII (`36` Phase 1 audio items toward `114` total V4.0: `54 MUS + 60 SFX`). Remaining `36 MUS + 42 SFX = 78` stay `planned` for Phases 2–4.

### `MUS` — 18 Implemented Items (44.1 kHz Stereo, Bar-Aligned Seamless Loops, `-16.0 LUFS ± 1.0 LU`, `<= -1.0 dBTP`)
1. `mus_e01_neolithic_ambient.ogg` — 河梁晚石器 · 静谧 (骨笛/陶埙, 60 BPM, 8 bars = `32.0 s`)
2. `mus_e01_neolithic_economy.ogg` — 河梁晚石器 · 农作 (骨笛/陶埙/古瑟拨奏, `32.0 s`)
3. `mus_e01_neolithic_tension.ogg` — 河梁晚石器 · 旱涝 (陶埙低鸣/轻木鼓, `32.0 s`)
4. `mus_e01_neolithic_war.ogg` — 河梁晚石器 · 烽烟 (建鼓/骨笛急调, `32.0 s`)
5. `mus_e02_ritual_jade_ambient.ogg` — 玉礼水工 · 静谧 (编磬/低音埙, 60 BPM, `32.0 s`)
6. `mus_e02_ritual_jade_economy.ogg` — 玉礼水工 · 筑堤 (编磬/木鼓/古瑟, `32.0 s`)
7. `mus_e02_ritual_jade_tension.ogg` — 玉礼水工 · 祈年 (编磬碎击/埙, `32.0 s`)
8. `mus_e02_ritual_jade_war.ogg` — 玉礼水工 · 征伐 (建鼓/编磬重击, `32.0 s`)
9. `mus_e03_bianzhong_court_ambient.ogg` — 金声玉振 · 静谧 (曾侯乙双音编钟/古瑟, 60 BPM, `32.0 s`)
10. `mus_e03_bianzhong_court_economy.ogg` — 金声玉振 · 漕运 (编钟正鼓音/古瑟/骨笛, `32.0 s`)
11. `mus_e03_bianzhong_court_tension.ogg` — 金声玉振 · 朝议 (编钟侧鼓音三度张力/编磬, `32.0 s`)
12. `mus_e03_bianzhong_court_war.ogg` — 金声玉振 · 征战 (建鼓/双音编钟齐鸣, `32.0 s`)
13. `mus_season_spring_sprout.ogg` — 四时叠层 · 春耕 (骨笛+轻瑟, `16.0 s`)
14. `mus_season_summer_flood.ogg` — 四时叠层 · 夏汛 (埙+急磬, `16.0 s`)
15. `mus_season_autumn_harvest.ogg` — 四时叠层 · 秋收 (编钟+古瑟, `16.0 s`)
16. `mus_season_winter_granary.ogg` — 四时叠层 · 冬藏 (低埙+稀磬, `16.0 s`)
17. `mus_court_debate_bed.ogg` — 动态叠层 · 朝议对辩 (正/侧鼓交替+磬, `16.0 s`)
18. `mus_crisis_famine_drone.ogg` — 动态叠层 · 荒政危急 (低音陶埙+闷鼓余震, `16.0 s`)

*(Estimated total OGG size at q5 ~120–160 kbps VBR: 18 music loops = 480 s ≈ `7.2–9.5 MB`, or use `16.0 s` 4-bar loops for `mus_e01–e03` if repo budget requires `< 5 MB` — recommend `24.0 s` (6 bars @ 60 BPM or 8 bars @ 80 BPM) for e01–e03 and `16.0 s` for layers → ~`5.5–6.5 MB`, keeping CI generation fast `< 25 s`!)*

### `SFX` — 18 Implemented Items (14 Mono `.ogg` + 4 Engine/QA Items)
**Mono 3D-Ready Watershed Ambience Loops (`16.0 s`, `-20.0 LUFS ± 1.0 LU`, `<= -1.0 dBTP`, `loop_seam_delta < 0.01`, `channels=1`)**:
1. `amb_bayin_yellow_river.ogg` — 黄河河埠涛声
2. `amb_bayin_yangtze_marsh.ogg` — 江汉云梦泽苇荡
3. `amb_bayin_loess_wind.ogg` — 黄土高原峡风
4. `amb_bayin_mountain_forest.ogg` — 秦岭巴蜀林涛
5. `amb_bayin_steppe_frontier.ogg` — 阴山河西朔风
6. `amb_bayin_wharf_bustle.ogg` — 河埠渡口市井

**Mono Physical-Model 《八音》 & Artifact SFX (`-18.0 LUFS ± 1.0 LU`, `<= -1.0 dBTP`, `channels=1`)**:
7. `sfx_bianzhong_sui.ogg` — 曾侯乙双音编钟 · 正鼓音 (*sui*, `2.4 s`)
8. `sfx_bianzhong_gu.ogg` — 曾侯乙双音编钟 · 侧鼓音 (*gu*, `2.2 s`)
9. `sfx_bianqing_stone.ogg` — 泗滨浮磬 · 编磬 (`1.8 s`)
10. `sfx_jiangu_drum.ogg` — 建鼓 · 礼乐大鼓 (`1.4 s`)
11. `sfx_tally_split.ogg` — 双联木契 · 掰合 (`0.65 s`)
12. `sfx_clay_seal_stamp.ogg` — 封泥盖印 · 政令 (`0.55 s`)
13. `sfx_bamboo_scroll.ogg` — 竹简展卷 · 翻检 (`0.75 s`)
14. `sfx_water_sluice.ogg` — 水门启闭 · 泄洪 (`1.4 s`)

**Engine, Bus, Clock & Spatialization Modules (4 items, verified by `bayin_audio_probe.gd` & `G-ENG`)**:
15. `bayin_dual_deck_engine` — Dual-deck `AudioStreamSynchronized` in `godot-pre/view/audio_director.gd` (zero `AudioStreamInteractive`, zero player leaks)
16. `bayin_hw_clock_quantizer` — Hardware device clock (`get_time_since_last_mix()` / `get_output_latency()`) bar quantizer (`< 0.04 s` drift / 10 min)
17. `bayin_spatial_mono_rig` — Fixed 6-voice `AudioStreamPlayer3D` mono pool with distance attenuation & height-driven LPF
18. `bayin_loudness_bus_layout` — `default_bus_layout.tres` `-1.0 dB` master safety limiter + crisis attenuation/ducking + leak-free `shutdown()`

---

## 5. Automated Verification Gates (`G-ENG`, `G-DEAI`, `A8`)

1. **`tools/verify_bayin_audio.py`** (new standalone verifier, exit `1` on any failure):
   - Verifies SHA-256 & byte length of every file in `audio_bayin_manifest.json` (`18` music + `6` ambience + `8` SFX = `32` `.ogg` files).
   - Decodes every `.ogg` via `ffmpeg` and asserts finite PCM, exact `44100 Hz`, exact channel count (`2` for music, **`1` (mono)** for all `amb_bayin_*` and `sfx_*`).
   - Runs `ffmpeg -af ebur128=peak=true` and asserts:
     - Music: `-16.0 ± 1.0 LUFS`, True Peak `<= -1.0 dBTP`
     - Ambience: `-20.0 ± 1.0 LUFS`, True Peak `<= -1.0 dBTP`
     - SFX: `-18.0 ± 1.0 LUFS` (integrated; documented fallback to momentary max only if `< 0.4 s`), True Peak `<= -1.0 dBTP`
   - Asserts `loop_seam_delta = max(|x[-1] - x[0]|) < 0.01` on all `24` looping assets (`18` music + `6` ambience) plus `100 ms` RMS continuity.
   - Anti-white-noise check: asserts spectral flatness `< 0.35` on all ambience beds.
   - Zeng Houyi dual-tone check: verifies via FFT on `sfx_bianzhong_sui.ogg` vs `sfx_bianzhong_gu.ogg` that peak frequencies differ by a musical major/minor 3rd ratio (`1.18–1.27`, ~3–4 semitones) and contain >= 3 inharmonic partials.
   - Static repo check: asserts `0` occurrences of `AudioStreamInteractive` in `godot-pre/`.
2. **`godot-pre/qa/bayin_audio_probe.gd`** (run via Godot 4.7.2 `--headless --audio-driver Dummy`):
   - Loads `audio_bayin_manifest.json`, builds dual-deck `AudioStreamSynchronized` suites for `e01/e02/e03`.
   - Performs 30 rapid suite & stem switches while verifying `audio.get_child_count()` stays strictly bounded (zero player leaks!).
   - Exercises hardware clock quantizer simulation over `600 s` (`10 min`) with synthetic ±15 ms frame/mix jitter and asserts cumulative drift `< 0.04 s`.
   - Asserts mono enforcement (`is_monophonic()` or manifest check) on `spatial_pool` and monotonic height-driven LPF cutoff.
   - Verifies `shutdown()` kills `crisis_tween`, `duck`, `fades`, `deck_tween` and nulls all player streams.
3. **Existing regressions**: `audio_probe.gd`, `music_a04.gd`, and exported `--htm-smoke-fast` (`<= 15 s`, exit `0`, zero leaks, zero looping OGG started during smoke).

---

## 6. Recommended Exclusive File Ownership (Phase 1 Audio Worker)

Assign a single exclusive-ownership Worker (`worker_p1_audio_1`) to:
- **NEW** `tools/generate_bayin_audio.py`
- **NEW** `tools/verify_bayin_audio.py`
- **NEW** `godot-pre/assets/packs/bayin_audio/` (`32` `.ogg` files, `audio_bayin_manifest.json`, `CREDITS.md`)
- **NEW** `godot-pre/qa/bayin_audio_probe.gd`
- **EDIT** `godot-pre/view/audio_director.gd` (dual-deck `AudioStreamSynchronized`, fixed player pools, HW clock quantizer, 3D mono spatial API, leak/WAV/shutdown fixes; 100% API compat with `audio_probe.gd` & `music_a04.gd`)
- **EDIT** `godot-pre/default_bus_layout.tres` (add `Master` limiter `-1.0 dB` ceiling; preserve all 5 bus indices/names)
- **COORDINATION** with `export_presets.cfg` owner (append `assets/packs/bayin_audio/*.ogg,assets/packs/bayin_audio/*.json,assets/packs/bayin_audio/*.md` to both `[preset.0]` and `[preset.1]` `include_filter`)
- **COORDINATION** with `atlas.gd` owner (optional: wire `audio.set_bayin_suite(...)` & manifest check in `_run_smoke_fast` without starting audio loops; preserve `if not has_smoke_fast:` gate at `:147`).

**STRICT DO-NOT-TOUCH**:
- `godot-pre/assets/packs/valley_012/` (FROZEN)
- `godot-pre/assets/packs/river_a04/`
- `godot-pre/assets/packs/river_15/`
- `tools/generate_v2_assets.py` (deprecated legacy generator; leave intact until full Phase 4 cleanup if any)
- All `crates/` Rust files (zero Rust edits needed for Phase 1 audio).
