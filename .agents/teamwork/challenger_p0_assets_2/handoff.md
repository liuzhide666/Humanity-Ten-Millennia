# Adversarial Verification Handoff — Phase 0 Iteration 2 (`challenger_p0_assets_2`)

> **Target Commit**: `feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d1a1e6d8496e69fe1057278`
> **Verdict**: **`APPROVE`** (with non-blocking hardening items recommended for Phase 1 CI polish)
> **Overall Risk Assessment**: **LOW** (all Phase 0 Iter 1 defects C1–C5 are empirically closed on real exported Godot `4.7.2`; only latent ANSI/CR regex hardening gaps, a `strip_ansi()` omission on `package-runtime.log`, and a `null`-field timeout edge case remain).

---

## 1. Observation

### 1.1 Challenge Summary
| # | Severity | Component | Finding | Status |
|---|---|---|---|---|
| R1 | **MEDIUM** | `tools/river_ci_client.py:55, 62-68` | `ANSI_RE = r"\x1b\[[0-9;]*[A-Za-z]"` and `BAD`/`IMPORT_BAD` pass **all** Iter 1 cases and have **0 false positives** on real Godot `4.7.2` `import.log`/`export.log`, but fail synthetic torture inputs using: (a) `\r` CR prefix (`Loading...\rWARNING:`), (b) OSC escapes (`\x1b]0;Godot\x07WARNING:`, `\x1b]0;Godot\x1b\\ERROR:`), (c) ITU T.416 colon-separated 256-color/truecolor SGR (`\x1b[38:5:214mWARNING:`, `\x1b[38:2::255:0:0mERROR:`), and (d) CSI private mode (`\x1b[?25lERROR:`). Real Godot `4.7.2` logs had `cr=0, osc=0, colon_sgr=0`, so this is latent, not active. | Non-blocking (Phase 1 polish) |
| R2 | **LOW** | `tools/river_ci_client.py:281` | `if BAD.search(log):raise ValueError(log[-3800:])` omits `strip_ansi(log)` on `package-runtime.log` (lines `111`, `215`, `254`, `267` all call `strip_ansi(...)`). | Non-blocking (Phase 1 polish) |
| R3 | **LOW** | `tools/river_ci_client.py:62-68` | Minor regex edge cases: `12 resources still in use at exit` (no period), `Resource still in use:` (`--verbose` wording), `[12:00] WARNING: timestamped`, and `\x0c`/`\x0b` prefixes slip; `re.I` makes `^\s*FAIL ` match benign `"  Fail rate: 0%"`. | Non-blocking (Phase 1 polish) |
| R4 | **LOW** | `godot-pre/view/atlas.gd:277-280` | Setting `opening`/`closing` to `null` (key present, non-numeric) triggers `SCRIPT ERROR: Invalid call. Nonexistent 'int' constructor.` at `atlas.gd:280` and hangs past timeout (caught by CI's 15s timeout + `SCRIPT ERROR`, not silent). | Non-blocking (Phase 1 polish) |
| R5 | **INFO** | `godot-pre/view/atlas.gd:135-138` | Confirmed worker's caveat: bare `--script` guard exits `2` in `0.859s` with the exact stderr diagnostic, leaving `464 ObjectDB instances / 7 resources / 10 Canvas / 152 CanvasItem RIDs` leaked on this negative-path synchronous `quit(2)`. | Expected caveat |

### 1.2 Task 1 — Exported Binary & 10× `--htm-smoke-fast --verbose` (PASS)
Staged from `git archive HEAD godot-pre` + read-only copy of `target/release/libciv_gdext.so` + cached Godot `4.7.2` editor & Linux release export template in an isolated `mktemp -d` (`chmod 700`) with isolated `XDG_DATA_HOME`/`XDG_CONFIG_HOME`/`XDG_CACHE_HOME`/`LOCALAPPDATA`/`APPDATA` and `HTM_ISOLATED_QA=1`:
- Godot version: `4.7.2.stable.official.ed1daf0bf`
- Cold `--import`: `exit=0`, `IMPORT_ELAPSED=10.04s`, `707` lines, `ansi=3335`, `cr=0`, `osc=0`, `colon_sgr=0`, `bad=False`, `imp=False`.
- `--export-release "Linux Desktop"`: `exit=0`, `EXPORT_ELAPSED=4.58s`, `524` lines, `ansi=2595`, `cr=0`, `osc=0`, `colon_sgr=0`, `bad=False`, `imp=False`.
- Packaged output: `Humanity` (`73,519,416 B`), `Humanity.pck` (`29,481,948 B`), `libciv_gdext.so` (`11,246,784 B`).
- 10 consecutive runs of exported `Humanity --headless --audio-driver Dummy --verbose -- --htm-smoke-fast`:
  - `RUN 01/10 PASS exit=0 dt=1.687s json_ok=True bad=False leak=False ogg=False`
  - `RUN 02/10 PASS exit=0 dt=2.242s json_ok=True bad=False leak=False ogg=False`
  - `RUN 03/10 PASS exit=0 dt=1.948s json_ok=True bad=False leak=False ogg=False`
  - `RUN 04/10 PASS exit=0 dt=1.647s json_ok=True bad=False leak=False ogg=False`
  - `RUN 05/10 PASS exit=0 dt=1.752s json_ok=True bad=False leak=False ogg=False`
  - `RUN 06/10 PASS exit=0 dt=1.657s json_ok=True bad=False leak=False ogg=False`
  - `RUN 07/10 PASS exit=0 dt=1.743s json_ok=True bad=False leak=False ogg=False`
  - `RUN 08/10 PASS exit=0 dt=1.781s json_ok=True bad=False leak=False ogg=False`
  - `RUN 09/10 PASS exit=0 dt=1.471s json_ok=True bad=False leak=False ogg=False`
  - `RUN 10/10 PASS exit=0 dt=1.745s json_ok=True bad=False leak=False ogg=False`
  - **`SMOKE_10X_EXPORTED=10/10`**; every run reported `checks={'food_book_residual_sites': 0, 'glbs_loaded': 12, 'htm_world': True, 'reliefs_loaded': 12, 'save_load_resume_ok': True, 'welcome_v2_millennia': True}`.
- Verbose inspection of `smoke_01.log`: `lines=199 ogg=False audio_ogg=False leak_words=[]` (zero `.ogg` files loaded at all).
- Isolated slot 0 verified: `data/Humanity-Ten-Millennia/strategy-v3/smoke-0/save_v3.sqlite` (`69,632 B`).

### 1.3 Task 2 — Fault Injection C & Variants (PASS)
- `FAULT_C_ERASE_OPENING_CLOSING` (editor headless, `b.erase("opening"); b.erase("closing")` in temp copy of `atlas.gd`):
  `exit=1 json_found=True pass=False residual=64 err_count=65` (`first_err: food_book entry 101 missing opening/closing`, `last_err: food_book 8-phase residual count=64`).
- `FAULT_C_EXPORTED_BINARY` (freshly exported Linux binary from fault-injected temp copy):
  `exit=1 json_found=True pass=False residual=64 err_count=65` (`first_err: food_book entry 101 missing opening/closing`).
- `FAULT_ZIGGURAT_GLB_FORBIDDEN` (dummy `ziggurat_temple.glb` added in temp copy):
  `exit=1 json_found=True pass=False residual=0 err_count=1` (`legacy asset leaked into export: res://assets/packs/v3_models/ziggurat_temple.glb`).
- `FAULT_C2_NULL_OPENING_CLOSING` (`b["opening"] = null; b["closing"] = null`):
  `TIMEOUT after 5s` (also `20s` in prior run) with `SCRIPT ERROR: Invalid call. Nonexistent 'int' constructor. at: _run_smoke_fast (res://view/atlas.gd:280)` (fails closed via CI timeout + `SCRIPT ERROR`, logged as R4).

### 1.4 Task 3 — Bare `--script` in Exported Binary (PASS)
- `BARE_SCRIPT exit=2 dt=0.859s diag_found=True diag_in_stderr=True`
- Exact stderr diagnostic:
  `ERROR: Exported release binary does not execute bare --script probes (would hang preview loop). Use \`-- --htm-smoke-fast\` or \`-- --htm-qa-export\`.`
- Negative-path exit leaks (confirmed caveat): `464 ObjectDB instances`, `7 resources`, `10 Canvas RIDs`, `152 CanvasItem RIDs`, `10 Viewport`, `1 DummyMesh`, `11 DummyTexture`.

### 1.5 Task 4 — Adversarial `river_ci_client.py` Regex Test (50 cases: 34 OK, 16 BREAK)
- **CAUGHT (all Iter 1 bypasses closed)**: `WARNING:`, `ERROR:`, `SCRIPT ERROR:`, `FAIL `, `USER WARNING:`, `USER ERROR:`, lowercase `warning:`/`error:`/`script error:`/`fail `, leading spaces/tabs/mixed, `4 ObjectDB instances were leaked at exit.`, `12 resources still in use at exit.`, `OBJ: Ambient light is deprecated`, ANSI 16-color SGR, ANSI 256-color semicolon SGR (`\x1b[38;5;196m`), inline split `WAR\x1b[1mNING:\x1b[0m`, nested leading spaces + SGR, CRLF `\r\nERROR:`.
- **ZERO FALSE POSITIVES** on real `import.log` (`707` lines / `3,335` ANSI escapes), real `export.log` (`524` lines / `2,595` ANSI escapes), and benign strings (`PASS ...`, JSON `"errors":[]`, `errors=0`, `Zero WARNING lines found in log`, `warning_log.gd`, ANSI-wrapped `PASS`, `No failure observed`, `failover_count=0`, `OBJ: Parsed 120 vertices`, `Zero fail cases found`).
- **SLIPPED (15 latent false negatives + 1 theoretical false positive)**:
  - Colon-separated SGR: `\x1b[38:5:214mWARNING:`, `\x1b[38:2::255:0:0mERROR:`
  - CSI private mode: `\x1b[?25lERROR:`
  - OSC escapes: `\x1b]0;Godot\x07WARNING:`, `\x1b]0;Godot\x1b\\ERROR:`
  - CR prefixes: `Loading...\rWARNING:`, `100%\rERROR:`, `done\rSCRIPT ERROR:`, `ok\rUSER ERROR:`, `tick\r  \x1b[33mWARNING:\x0m`
  - FF/VT prefixes: `first\x0cWARNING:`, `first\x0bERROR:`
  - Timestamp prefix: `[12:00] WARNING: timestamped`
  - Leak wording variants: `12 resources still in use at exit` (no period), `Resource still in use: res://foo.ogg (...)`
  - Benign false positive under `re.I`: `  Fail rate: 0%`
- Callsite audit:
  - `BAD.search(strip_ansi(import_log))` (`line 215`)
  - `IMPORT_BAD.search(strip_ansi(import_log))` (`line 215`)
  - `BAD.search(strip_ansi(smoke_text))` (`line 267`)
  - `BAD.search(log)` (`line 281` — **missing `strip_ansi()`**)

### 1.6 Task 5 — GLB Invariants, C4 Roughness Floor, Module Graph & Frozen Paths (PASS)
- `python3 -B tools/convert_v3_models_to_glb.py --validate-only`:
  `VALIDATE_ONLY_OK 12 GLBs (14058 verts, 4686 tris, 519096 B)`
- Independent stdlib binary GLB parser (`struct` + `json`) across all 12 GLBs:
  `ALL_12_GLBS_STRICT_OK 12 14058 4686 519096` (0 NaN, 0 OOB, 0 degenerate, 0 winding mismatch, 0 material PBR error, `min_y == 0.0`, exact SHA-256/bytes/bounds/counts, 0 extensionsUsed/Required, 4-byte aligned).
- `liangzhu_jade_altar.glb`:
  `{"file": "liangzhu_jade_altar.glb", "bytes": 74216, "verts": 2016, "tris": 672, "min_y": 0.0, "max_nrm_err": 2.8842144672580616e-08, "mats": ["rammed_earth", "terracotta", "stone", "timber", "jade_cong", "bronze"], "bmin": [-3.85, 0.0, -3.85], "bmax": [3.85, 3.88, 3.85]}`
- C4 roughness floor check (`512×512`, all 14 biomes): `C4_ROUGHNESS_FLOOR_CHECK biomes=14 total_below=0`.
- `python3 -B tools/check_module_graph.py`: exit `0`, all 8 crate edges valid.
- Frozen paths diff (`734c0766..HEAD`): empty (`0` files modified), `VALLEY_012_GLB_COUNT=19`.
- Temp scratch cleaned (`SCRATCH_CLEANED=OK`), working tree untouched (`?? .agents/`, `?? PROJECT.md`, `HEAD=fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`).

---

## 2. Logic Chain
1. Iter 1's HIGH blocker C1 (`music_river_reeds.ogg` leak in 5/10 runs via unguarded `atlas.gd:708`) is completely eliminated: guarding `_frame()` on `_smoke_fast_mode` yields **10/10** clean exported runs in `1.471s–2.242s` with `0` `.ogg` files loaded and `0` ObjectDB/resource leaks.
2. Iter 1's MEDIUM blocker C3 (fail-open `FoodBook` check + missing `ziggurat_temple.glb` forbidden check) is closed: erasing `opening`/`closing` now exits `1` with `pass=False` and `residual=64` in **both** editor and exported binaries, and injecting `ziggurat_temple.glb` exits `1` with `pass=False`.
3. Bare `--script` guard exits `2` in `0.859s` with the exact diagnostic on stderr.
4. Iter 1's HIGH blocker C2 is resolved for all real Godot `4.7.2` diagnostics (`ansi=3335` in `import.log`, `ansi=2595` in `export.log`, `cr=0, osc=0, colon_sgr=0`, 0 false positives, all standard/indented/`USER`/lowercase/leak patterns caught). The newly uncovered regex gaps (R1–R3) do not affect stock Godot `4.7.2` logs today and are cleanly deferred to Phase 1 hardening.
5. GLB validator, `liangzhu_jade_altar.glb` binary invariants, C4 roughness floor, module graph, and frozen paths all pass with zero regressions.

---

## 3. Unchallenged Areas & Caveats
- **`--htm-qa-export` (2,000-quarter full export runtime)** and **individual `res://qa/*.gd` probes** were not re-executed here (owned by CI / `worker_p0_remediate_1` / `reviewer_p0_full_2`; we verified cold `--import`, `--export-release`, bare `--script`, and 10× `--htm-smoke-fast --verbose` plus fault injections directly).
- **Windows Desktop export**: Not executed on Linux host.
- **Rust unit/integration tests & Cargo builds**: Deliberately skipped per dispatch rules (read-only on working tree; no concurrent Cargo builds).
- **Audio `generate_v2_assets.py --preset release` (`2048×2048`, `90s` stems)**: C4 was verified at `512×512` (identical `np.ceil` quantization path).
- **Scratch directory**: Staged under `<appDataDir>/scratch/teamwork_tmp/<conversation-id>/teamwork_probe.XXXXXX` via `TMPDIR` so both the explicit `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` contract and disk hygiene rules were satisfied; fully deleted after verification (`SCRATCH_CLEANED=OK`).

---

## 4. Conclusion
**Verdict: `APPROVE`**

Phase 0B remediation at `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` empirically clears every Iteration 1 defect (C1–C5) on real exported Godot `4.7.2` binaries. Recommend closing Phase 0B and folding these minor non-blocking hardening fixes into Phase 1 CI polish:
1. Broaden `strip_ansi()` in `tools/river_ci_client.py` to strip OSC (`\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)`), full CSI (`\x1b\[[0-?]*[ -/]*[@-~]`), and normalize `\r` / `\x0c` / `\x0b` to `\n`; use `strip_ansi(log)` on line `281`; make trailing `.` optional on `resources still in use at exit\.?` and tighten `FAIL ` case sensitivity.
2. In `godot-pre/view/atlas.gd:277`, check `b.get("opening") is int or b.get("opening") is float` (same for `closing`) so `null` values fail immediately instead of throwing an uncaught `int(null)` script error and hanging until CI timeout.

---

## 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD  # fe7b13d12ca5d31d015c82d92ff83d71d42d1a1e6d8496e69fe1057278
python3 -B "$REPO/tools/convert_v3_models_to_glb.py" --validate-only
python3 -B "$REPO/tools/check_module_graph.py"
git -C "$REPO" diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
```
And re-run exported `--htm-smoke-fast --verbose` 10× + bare `--script` + Fault Injection C against the cached Godot `4.7.2` archives in `/home/antigravity/.cache/godot-4.7.2/`.
**Invalidation conditions**: Any commit after `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` touching `godot-pre/view/atlas.gd`, `godot-pre/view/audio_director.gd`, `tools/river_ci_client.py`, `tools/convert_v3_models_to_glb.py`, `tools/generate_v2_assets.py`, or any asset under `godot-pre/assets/packs/v3_models/` or `map_reliefs/`.
