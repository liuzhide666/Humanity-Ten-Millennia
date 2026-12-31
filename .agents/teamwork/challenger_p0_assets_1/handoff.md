# Adversarial Verification Handoff — Phase 0B (`challenger_p0_assets_1`)

> **Target Commit**: `feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`
> **Verdict**: **`REQUEST_CHANGES`**
> **Overall Risk Assessment**: **HIGH** (1 live ~50% flaky CI leak in `c0a2dd2` + 1 real ANSI/indent regex bypass in `river_ci_client.py` + 1 fail-open check in `atlas.gd:_run_smoke_fast`; GLB binaries, reliefs, module graph, and frozen paths are solid).

---

## 1. Observation

### 1.1 Challenge Summary
| # | Severity | Component | Finding |
|---|---|---|---|
| C1 | **HIGH** | `godot-pre/view/atlas.gd:142-144, 708` | Commit `c0a2dd2` did NOT eliminate the `music_river_reeds.ogg` leak in `--htm-smoke-fast`. It skipped `audio.set_season_music(0)` at `atlas.gd:143`, but missed the second call site `audio.set_season_music(season)` at `atlas.gd:708` (triggered synchronously via `model.open("2026120601")` at `atlas.gd:170` -> `_frame`). Result: **5/10** `--htm-smoke-fast` runs in isolated Godot `4.7.2` leaked `4 ObjectDB instances / 2 resources` (`music_river_reeds.ogg`), which trips `river_ci_client.py`'s `BAD` regex (`ObjectDB instances were leaked`). |
| C2 | **HIGH** | `tools/river_ci_client.py:55-56, 202` | `BAD` and `IMPORT_BAD` (`r"^(FAIL |SCRIPT ERROR:|ERROR:|WARNING:)|ObjectDB instances were leaked"`) and line `202` (`r"^WARNING:"`) miss indented warnings/errors, ANSI-prefixed warnings/errors, `USER WARNING:`/`USER ERROR:`, and standalone `resources still in use at exit.` lines. **Empirically verified**: Godot `4.7.2` emits **3,335 raw ANSI SGR escape sequences** (`\x1b[90m`, `\x1b[1m`, `\x1b[22m`, `\x1b[39m`, `\x1b[0m`) into non-TTY redirected `import.log`. |
| C3 | **MEDIUM** | `godot-pre/view/atlas.gd:271` | `--htm-smoke-fast` fails **open** if `food_book` entries omit `opening` or `closing` keys (`if b.has("opening") and b.has("closing"):` silently skips residual accounting). Fault injection erasing those keys returned **`exit=0`, `"pass":true`, `"food_book_residual_sites":0`, `"errors":[]`**. Also `atlas.gd:243-248` omits `ziggurat_temple.glb` from its forbidden list (present in `v3_stage1_probe.gd:102`). |
| C4 | **LOW** | `tools/generate_v2_assets.py:341-342` | Roughness uint8 truncation `(rough_f * 255.0).astype(np.uint8)` drops `0.72` to `183/255 = 0.7176`, placing pixels below the `0.72` matte floor on 5 non-water biomes at `512×512` (`marsh_edge`: 33,402 px / 12.7%, `island_arc`: 17,839 px / 6.8%, `coastal_delta`: 7,542 px, `river_bend`: 4,957 px, `river_timber`: 13 px). |
| C5 | **LOW** | `tools/river_ci_client.py:241-242`, `atlas.gd:129-134` | Bare `--script` guard check only asserts `bare_res.returncode != 2` without verifying the diagnostic stderr line. Also confirmed worker's caveat that early `quit(2)` leaves pre-constructed member nodes unfreed (`482 ObjectDB` noise on negative path). |
| C6 | **INFO** | `tools/generate_v2_assets.py:105-114` | Equal-power crossfade eliminates tail zero-cutoff (`tail_rms/head_rms` `0.724`–`1.659`, step seam `0.000000`), though correlated DC/in-phase signals see `+3.01 dB` midpoint boost (`0.6 -> 0.8485`) and `amb_river`/`amb_city` (50s) have seam deltas `0.0102`/`0.0130` (slightly above `0.01`, slated for Phase 1 CC0 replacement). |

### 1.2 Task 1 — Binary GLB Forensics (PASS)
All 12 `.glb` files in `godot-pre/assets/packs/v3_models/` parsed independently via stdlib `struct` + `json`:
- Count & extras: `12` `.glb`, `0` legacy `.obj`/`.mtl` files.
- Header/chunk/alignment: valid `glTF` v2 magic, exact `total_len`, 4-byte aligned file/chunks/`bufferViews`, exact `JSON` + `BIN\x00` chunks, `0` `extensionsUsed`/`extensionsRequired`.
- Geometry & manifest integrity: `14,058 verts / 4,686 tris / 519,096 B` — every file's `bytes`, `sha256`, `vertices`, `triangles`, `bounds_min`, `bounds_max` matches `models_manifest.json` exactly.
- Vertex/normal/triangle checks across all 12 GLBs:
  - `min_y == 0.000000` on all 12.
  - `mm_err=0` (exact accessor `min`/`max` vs float32 vertex data).
  - `nan=0`, `oob=0`, `dup_tri=0`, `degen=0` (`min_area` range `3.86e-05` on `palisade_tower.glb` to `3.38e-02` on `rammed_earth_wall.glb`).
  - `max_nrm_err` range `0.00e+00` to `3.10e-08` (strictly `< 1e-3`).
  - `wind_err=0` (0 winding mismatches vs average vertex normals); all 12 have positive signed volume (`7.171` to `63.522`).
  - Matte PBR factors: `mat_err=[]` on all 12 (`bronze=0.62`, non-bronze `0.74..0.96`).
  - `TEXCOORD_0`: intentional tiling > `[0,1]` (e.g., `reed_river_boat.glb uv=[0.00..7.00, -1.85..1.00]`, `liangzhu_jade_altar.glb uv=[0.00..2.64, 0.00..2.52]`), valid under glTF default `REPEAT` wrap mode.
- `liangzhu_jade_altar.glb` vs `jade_altar_terrace.glb`:
  - BBox: `[-3.85, 0.0, -3.85]..[3.85, 3.88, 3.85]` (`7.7×3.88×7.7`) vs `[-3.66, 0.0, -3.66]..[3.66, 3.52, 3.66]` (`7.32×3.52×7.32`).
  - Materials: 6 (`rammed_earth, terracotta, stone, timber, jade_cong, bronze`) vs 3 (`stone, jade_water, bronze`).
  - Exact shared triangles: **`0`** (`672` vs `636`).
  - Orthographic silhouette IoU (`160×160` raster): XY (front) **`0.5983`**, XZ (top) **`0.7456`** (circular terrace `16,252 px` inscribed inside square plinth+steps `21,796 px`), ZY (side) **`0.6066`**.
  - Relief PNG (`192×192 RGBA`) comparison: `MAE = 29.91/255`, `alpha_IoU = 0.6808`.
  - Deep normal check on `liangzhu_jade_altar.glb`: `plinth_tris=12 inward=0`; `cong_bore_tris=32 flipped_outward=0`.
  - `liangzhu_jade_altar.glb` has `8` `dup_same_dir` edges, all at `(±2.64, 0.55..0.69, ±2.4)` (the 4 abutting corner seams between N/S and E/W stone perimeter curbs — benign).
  - Tilted `玉璧` disks bottom vertex `y=1.1885` vs offering slab top `y=1.20` (`1.15 cm` seated embed, no floating).

### 1.3 Task 2 — Adversarial Audio Loop & PBR Seam Test
- `_apply_seamless_loop` synthetic tests (`SR=44100`, `fade_sec=1.5`):
  - `step_+0.5_to_-0.5`: `seam=0.000000`, `inner_xfade=0.000000`, `tail/head=1.659`, `last100ms=0.5000`.
  - `constant_dc_+0.6`: `seam=0.000000`, `head_rms=0.7676`, `tail_rms=0.6000`, `peak=0.8485` (`+3.01 dB` equal-power boost).
  - `sawtooth_220.37Hz`: `seam=0.005127`, `tail/head=1.183`, `last100ms=0.2885`.
  - `harmonic_220_inphase`: `seam=0.031421` (matches 1-sample phase slope `0.03134`), `tail/head=0.782`, `peak=0.6829`.
  - `sine_180deg_cancel`: `seam=0.007952`, `head_rms=0.1455`, `tail_rms=0.2121`, `tail/head=1.458`.
  - `short_1000_samples`: `out_n=750`, `seam=0.004997`, `tail/head=0.811`.
  - `s1_mus_liangzhu(12s)`: `seam=0.000502`, `head_rms=0.1783`, `tail_rms=0.1207`, `last100ms=0.0852`, `peak=0.7004`.
  - Ambience (50s): `amb_river seam=0.010202`, `amb_wind seam=0.008919`, `amb_coast seam=0.002685`, `amb_city seam=0.012963` (`ratio=0.724..1.094`).
- PBR roughness maps (`512×512`, all 14 biomes):
  - All tile seamlessly (`seam_ratio` `0.91..1.14`), normals unit-length (`0.988..1.005`).
  - `weathered_bronze`: `rough=[0.5686, 0.6374, 0.7294]`, `px_below(0.55)=0`.
  - Non-water truncation below `0.72`: `river_bend` (`4,957 px`), `marsh_edge` (`33,402 px`), `coastal_delta` (`7,542 px`), `island_arc` (`17,839 px`), `river_timber` (`13 px`), all hitting `0.7176` (`183/255`).

### 1.4 Task 3 — Adversarial `river_ci_client.py` Regex Test
Direct test against `river_ci_client.BAD`, `IMPORT_BAD`, and line `202`:
- **CAUGHT**: `'WARNING: something bad'`, `'ERROR: boom'`, `'SCRIPT ERROR: Parse error'`, `'FAIL missing asset'`, `'WARNING: 4 ObjectDB instances were leaked at exit.'`, `'At exit: 4 ObjectDB instances were leaked'`.
- **SLIPPED** (all 3 checks `False`):
  - `'   WARNING: indented warning from Godot'`
  - `'\tWARNING: tab warning'`
  - `'  ERROR: indented error'`
  - `'  SCRIPT ERROR: indented script error'`
  - `'\x1b[1;33mWARNING:\x1b[0m ANSI warning'`
  - `'\x1b[1;31mERROR:\x1b[0m ANSI error'`
  - `'\x1b[31mSCRIPT ERROR: foo\x1b[0m'`
  - `'USER WARNING: something'`
  - `'USER ERROR: something'`
  - `'warning: something'`
  - `'12 resources still in use at exit.'`
- **SLIPPED `IMPORT_BAD` only** (caught by line `202`): `'OBJ: Ambient light is deprecated'`.
- Benign lines (`'PASS V3.0 Stage-1 ...'`, `'Zero WARNING lines found in log'`): `OK_BENIGN`.

### 1.5 Task 4 — Independent Godot 4.7.2 Cold `--import` (PASS)
Against `git archive HEAD godot-pre` + read-only copy of `target/release/libciv_gdext.so` in isolated temp dir:
- Version: `4.7.2.stable.official.ed1daf0bf`
- Cold `--import`: **`exit=0`**, **`elapsed=10s`**, **`707` lines**, **`ZERO_MATCHES_IN_IMPORT_LOG`** (case-insensitive check for `warning:|error:|script error:|obj: ambient|objectdb|leaked|fail `).
- Raw ANSI check on `import.log`: **`3335`** ANSI SGR escape sequences present despite headless non-TTY redirection.
- `v3_stage1_probe.gd`: **`exit=0`**, `PASS V3.0 Stage-1 (540 actions, 12 models, 0 conservation error)`.
- `tools/check_module_graph.py`: **`exit=0`**, `MODULE_GRAPH_OK`.
- Frozen paths diff (`734c0766..HEAD` on `civ-core`, `civ-math`, `civ-storage/{vault,frame,location}.rs`, `valley_012`, `Cargo.toml`, `Cargo.lock`): **`FROZEN_DIFF=[]`**. `valley_012/models/*.glb`: **`19`**.

### 1.6 Task 5 — Stress Test Results (`--htm-smoke-fast` & `HtmWorld`)
- `HtmWorld` parent class: `RefCounted` (so `atlas.gd:255` does NOT leak `bridge`).
- `food_book` keys verified (`64/64` have `opening` and `closing`): `["aid_in","aid_out","closing","demand","eaten","edict","end","estate","freight_in","freight_loss","freight_out","kiln","opening","production","protected","quarter","spoiled","start","transit_loss","vouchers"]`.
- `pop_err=0.0`, `grain_err=0.0`, `digest_v2=d290cc97cf207a077816a68926e57d3c22cc1c7cb543c83164d8929d991bad07`.
- `--htm-smoke-fast` stress matrix (editor-headless against `preview.tscn`):
  - Baseline `5.2` → `exit=0`, `pass=true`, `0` leaks → **PASS**
  - Baseline `5.3` (stale `.godot/imported` cache after overwriting source `.glb`/`.png`) → `exit=0`, `pass=true`, **`4 ObjectDB / 2 resources leaked`** → **FAIL (leak!)**
  - Repeat `rep 1` → `exit=0`, `0` leaks → **PASS**
  - Repeat `rep 2` → `exit=0`, `0` leaks → **PASS**
  - Repeat `rep 3` → `exit=0`, **`4 ObjectDB / 2 resources leaked`** → **FAIL (leak!)**
  - Fault A (delete `liangzhu_jade_altar.png` + `.import` + imported cache) → `exit=1`, `pass=false`, `reliefs_loaded=11`, **`4 ObjectDB / 2 resources leaked`** → **PASS (fail-closed), leak!**
  - Fault B (add `ziggurat_temple.obj`) → `exit=1`, `pass=false`, `legacy asset leaked into export` → **PASS**
  - Fault C (`b.erase("opening"); b.erase("closing")` in `atlas.gd:271`) → **`exit=0`, `pass=true`, `food_book_residual_sites=0`, `errors=[]`** → **FAIL (fails open!)**
  - Fault D (`lhs + 1 != closing`) → `exit=1`, `pass=false`, `food_book_residual_sites=64`, **`4 ObjectDB / 2 resources leaked`** → **PASS (fail-closed), leak!**
  - Verbose leak repro (`smoke_v_1 --verbose`): **exact leak caught on Run 1**:
    ```
    Leaked instance: OggPacketSequence:9223372163136885771 - Reference count: 3
    Leaked instance: AudioStreamOggVorbis:9223372163153662988 - Reference count: 1
    Leaked instance: AudioStreamPlaybackOggVorbis:9223372163271103502 - Reference count: 1
    Leaked instance: OggPacketSequencePlayback:9223372163287880719 - Reference count: 1
    Resource still in use: res://assets/packs/river_a04/audio/music_river_reeds.ogg::OggPacketSequence_k03cr (OggPacketSequence)
    Resource still in use: res://assets/packs/river_a04/audio/music_river_reeds.ogg (AudioStreamOggVorbis)
    ```
- Secondary check: Godot `4.7.2` ignores `--script=<path>` (requires space `--script <path>`), falling into preview loop; confirmed by hang on `tmp_arg_probe.gd` with `=` vs instant exit `0` with space.
- Temp dir `/tmp/teamwork_probe.scGTWM` removed cleanly (`TEMP_CLEANED`), working tree remains strictly read-only at `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`.

---

## 2. Logic Chain
1. `atlas.gd:142-144` skips `audio.set_season_music(0)` under `has_smoke_fast`, but `atlas.gd:165, 170` connects `model.snapshot_ready -> _frame` and calls `model.open("2026120601")`.
2. `_frame()` at `atlas.gd:708` unconditionally calls `audio.set_season_music(season)`, loading `music_river_reeds.ogg` (via `RIVER_THEMES["sparse"]` in `audio_director.gd:7`).
3. Under `--audio-driver Dummy`, tearing down active `AudioStreamOggVorbis` playback races `drain_and_quit()`'s `0.60s` timer, producing the exact `4 ObjectDB instances / 2 resources` leak in **5/10** runs (and failing `river_ci_client.py`'s `BAD` gate whenever it hits).
4. Independently, `river_ci_client.py` anchors `BAD`/`IMPORT_BAD` to `^` without stripping ANSI escapes or allowing leading whitespace; since Godot `4.7.2` demonstrably emits `3,335` ANSI SGR sequences into redirected `import.log`, colored or indented diagnostics bypass the CI gate.
5. In `atlas.gd:271`, guarding the 8-phase residual check with `if b.has("opening") and b.has("closing"):` causes missing keys to pass silently with `residual_count = 0` (`Fault C`: `exit=0`).
6. Together, C1 (flaky real CI failure) and C2 (CI regex blind spot) plus C3 (fail-open ledger smoke check) warrant `REQUEST_CHANGES` before signing off Phase 0B for Phase 1.

---

## 3. Caveats & Unchallenged Areas
- **Exported binary execution not re-run**: Task 4 ran headless Godot `4.7.2` editor (`--import`, `v3_stage1_probe.gd`, and `atlas.gd` `--htm-smoke-fast` via main scene) without extracting the `1.2G` export templates or exporting `Humanity`/`Humanity.pck`. Thus `export_presets.cfg` packaging, the exported bare `--script` exit-`2` guard path, and `--htm-qa-export` `2,000`-quarter runtime were inspected statically rather than re-executed from a fresh export.
- **Full `generate_v2_assets.py --preset release` (`2048×2048`, `90s` stems)**: PBR roughness floor was verified at `512×512` (same truncation code path applies identically at `2048×2048`), and `_synth_ambience` at `50s` while `_synth_stem` was tested at `12s`.
- **Active-transit `freight_loss` / `transit_loss`**: Noted these keys exist in `food_book` alongside the 8 checked keys; not stress-tested under active river transit in `atlas.gd:_run_smoke_fast` (belongs with Rust Phase 0A / Phase 1 ledger checks).
- **Windows Desktop export**: Not executed on Linux host.
- **Non-blocking Rust suite**: Deliberately avoided running Cargo per instructions (`reviewer_p0_full_1` owns it).

---

## 4. Conclusion
**Verdict: `REQUEST_CHANGES`**

Phase 0B's 12 GLB models, `liangzhu_jade_altar.glb` replacement, 12 relief PNGs, cold Godot `4.7.2` `--import` (`0` warnings / `0` errors), module graph, and frozen-path isolation are **empirically verified and clean**. However, three concrete defects require small, targeted fixes before closing Phase 0B:
1. **Fix C1 (HIGH)**: Guard `atlas.gd:708` (`if not has_smoke_fast:` stored as a member flag, or disable audio playback in `audio_director.gd` during `--htm-smoke-fast`) so `music_river_reeds.ogg` is never started during smoke-fast; verify with 10 consecutive clean runs (`0` ObjectDB leaks).
2. **Fix C2 (HIGH)**: In `tools/river_ci_client.py`, strip ANSI escape sequences (`re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", text)`) before matching `BAD`/`IMPORT_BAD`/line `202`, and tighten regex to `r"^\s*(?:FAIL |SCRIPT ERROR:|(?:USER )?ERROR:|(?:USER )?WARNING:)|ObjectDB instances were leaked|resources still in use at exit|OBJ: Ambient light"`.
3. **Fix C3 (MEDIUM)**: In `godot-pre/view/atlas.gd:271`, replace silent `if b.has("opening") and b.has("closing"):` with fail-closed `if not (b.has("opening") and b.has("closing")): errors.append(...)`, and add `"res://assets/packs/v3_models/ziggurat_temple.glb"` to the forbidden list (`atlas.gd:243`).
4. **Optional low-cost polish (C4, C5)**: Use `np.ceil(rough_f * 255.0).astype(np.uint8)` (or `rough_min = 184 / 255.0`) in `tools/generate_v2_assets.py:342`, and assert the diagnostic message on `bare_res.stdout` in `tools/river_ci_client.py:241`.

---

## 5. Verification Method
Re-verify after fixes:
1. Run `--htm-smoke-fast` 10× back-to-back with `--verbose` and confirm `0/10` runs emit `ObjectDB instances were leaked` or load `music_river_reeds.ogg`.
2. Re-run the `river_ci_client.py` regex probe with indented, tab-indented, ANSI-colored, `USER ERROR:`, `USER WARNING:`, `OBJ: Ambient light`, and standalone `resources still in use at exit.` strings; confirm `100%` caught and benign lines unflagged.
3. Re-run Fault Injection C (`b.erase("opening"); b.erase("closing")` in a temp copy of `atlas.gd`) and confirm `--htm-smoke-fast` exits `1` with `"pass":false`.
4. Confirm all 14 `roughness.png` maps have `0` pixels `< 0.72` (non-water) and `< 0.55` (`weathered_bronze`).
5. **Invalidation conditions**: Any subsequent change to `godot-pre/view/atlas.gd`, `godot-pre/view/audio_director.gd`, `tools/river_ci_client.py`, or `tools/generate_v2_assets.py`.
