# Phase 0 Iteration 2 Target-Scoped Review Handoff (`reviewer_p0_assets_2`)

> **Branch**: `feat/v4-china-feudal` @ `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278`
> **Diff Reviewed**: `git diff c0a2dd2..fe7b13d1 -- tools/ godot-pre/ .github/` (7 files, `122 insertions(+), 21 deletions(-)`)
> **Verdict**: **`APPROVE`** (no Critical/Major findings; no integrity violations; 4 Minor non-blocking hardening notes)

---

## 1. Observation

### 1.1 Diff & Static Audit Findings
- **`godot-pre/view/atlas.gd`** (`+15 / -7`):
  - Line 62: `var _smoke_fast_mode := false`; line 130: `_smoke_fast_mode = has_smoke_fast`.
  - Lines 147–149: `if not has_smoke_fast:` gates `audio.set_season_music(0)` and `audio.play_biome_ambience("amb_river")`.
  - Lines 717–718 (`_frame()`): `if not _smoke_fast_mode: audio.set_season_music(season)`.
  - Lines 724–725 (`_frame()`): `if not _smoke_fast_mode and not overflow.is_empty() and not notice.visible and not landing.visible: audio.play_alert_deduped("storage")`.
  - Remaining audio calls in `atlas.gd` (lines 65, 161, 162, 165, 166, 835, 839, 878, 910, 946) are UI/overlay/receipt/export signal handlers unreachable in headless `--htm-smoke-fast`; line 329 (`map_view.camera_changed` → `audio.set_ambience_distance(...)`) only updates filter cutoff/gain without loading any `.ogg` stream (verified in `audio_director.gd:169-179`).
  - Lines 248–254: `res://assets/packs/v3_models/ziggurat_temple.glb` added to `forbidden` list alongside `.obj` and `.mtl`. Confirmed `godot-pre/assets/packs/v3_models/` has only 12 `.glb` + `models_manifest.json`, and `map_reliefs/` has only 12 `.png` (no `ziggurat_temple*`, `.obj`, `.mtl`).
  - Lines 277–285: `FoodBook` verification checks `if b.has("opening") and b.has("closing"):` and fails closed in `else:` by incrementing `residual_count += 1` and appending `"food_book entry %s missing opening/closing" % str(k)`. Formula matches `crates/civ-gameplay-proto/src/river_works.rs:191-198` (`opening + aid_in - aid_out + (freight_in - freight_out) + edict + production - estate - eaten - spoiled == closing`).
  - Lines 287, 291, 292: smoke save/load/resume switched from slot `9` to isolated slot `0`. `grep` found zero remaining `v2_causal_(save|load|resume)\(9\)` hits in `godot-pre/`, `tools/`, `.github/`.
  - Lines 135–138: bare `--script` early exit calls `node.free()` on `[drawer, audio, lab, v2_desk, metric_tip]` before `get_tree().quit(2)`. Checked all member `.new()` initializers in `atlas.gd` (`look` is `RefCounted` per `appearance.gd:1`; the freed 5 are the exact `Node`-derived initializers). `HtmWorld` inherits `RefCounted` (`crates/civ-gdext/src/world_bridge.rs:20`).
- **`tools/river_ci_client.py`** (`+22 / -6`):
  - Lines 55–59: `ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")` and `strip_ansi()`.
  - Lines 62–69: `BAD` / `IMPORT_BAD` with `re.M | re.I` matching `^\s*(?:FAIL |SCRIPT ERROR:|(?:USER )?ERROR:|(?:USER )?WARNING:)`, `ObjectDB instances were leaked`, `resources still in use at exit\.`, and `OBJ: Ambient light`.
  - Lines 111, 215, 267 apply `strip_ansi(...)`.
  - **Minor finding**: line 281 (`package-runtime.log` secondary check) calls `if BAD.search(log):` without `strip_ansi(log)` (though `run_checked` on line 278 already applied `BAD.search(strip_ansi(output))` to merged stdout/stderr).
  - Lines 254–258: bare `--script` asserts `"Exported release binary does not execute bare --script probes" in bare_text` (exact substring verified in `godot-pre/view/atlas.gd:134`).
- **`tools/generate_v2_assets.py`** (`+1 / -1`):
  - Line 342: `rough = np.clip(np.ceil(rough_f * 255.0), 0, 255).astype(np.uint8)`.
  - `rough_min = 0.55 if name == "weathered_bronze" else 0.72` (line 340).
  - `0` checked-in `roughness.png` files under `godot-pre/assets/packs/`.
- **`tools/convert_v3_models_to_glb.py`** (`+66 / -0`):
  - Adds `--validate-only` flag calling `validate_existing_manifest(v3_dir)`.
  - Verifies manifest `schema == "htm-v3-models-2"`, `format == "glb"`, `len(models) == len(MODEL_SPECS)`, exact ID set, file existence, byte length, SHA-256, `validate_glb()` (magic/version/len, chunk types, no forbidden extensions, roughness floor `>= 0.72` matte / `[0.55, 0.80]` bronze, `POSITION`/`NORMAL`/`TEXCOORD_0`, min/max bounds, unit normals, `abs(min_y) <= 1e-5`), material lists, and aggregate totals.
  - **Minor finding**: does not explicitly assert `manifest.get("compression") == "none"` or `manifest.get("count") == len(MODEL_SPECS)`.
- **`godot-pre/view/time_scale_control.gd`** (`+7 / -5`):
  - Clamps `q := maxi(0, ...)` in `align_quarter` (line 26) and `format_calendar_zh` (line 37); `next_quarter` delegates to `align_quarter` (line 33).
  - **Minor pre-existing note**: `align_quarter` checks `if granularity_id == 0:` rather than `mode_by_id(granularity_id)["id"] == 0` for out-of-range granularity IDs.
- **`godot-pre/view/map_orders.gd`** (`+9 / -2`):
  - Lines 718–727: reads `freight_in` and `freight_out`, includes them in the non-zero display guard, and appends `漕运入 +%.3f` / `漕运出 −%.3f` when either is non-zero. Matches `FoodBook` fields in `river_works.rs`.
- **`.github/workflows/v3-release.yml:216`** (`+1 / -1`):
  - Updated to `12 件全新 3D GLB 建筑模型（14,058 顶点 / 4,686 三角面，含 liangzhu_jade_altar.glb）` — exact match to `models_manifest.json` and validator output.

### 1.2 Independent Execution Results (Verbatim)
- **`python3 -B tools/convert_v3_models_to_glb.py --validate-only`** (exit `0`):
  - `VALIDATE_ONLY_OK 12 GLBs (14058 verts, 4686 tris, 519096 B)` (all 12 GLBs `min_y=0.0000`).
- **`river_ci_client.py` synthetic regex & ANSI suite** (23 bad + 8 benign + CRLF + exact needle check):
  - `TESTED bad=23 benign=8 failed=1`
  - All 8 benign cases passed (0 false positives); CRLF+ANSI `WARNING:` caught; exact bare `--script` diagnostic string verified.
  - 22/23 bad cases caught (including indented `FAIL`, `SCRIPT ERROR:`, `(USER )?ERROR:`, `(USER )?WARNING:`, SGR/256-color ANSI escapes, `ObjectDB instances were leaked`, `resources still in use at exit.`, lowercase `warning:`, `OBJ: Ambient light`).
  - Only miss: `('MISS_BAD', '\x1b[?25lERROR: private mode ansi', '\x1b[?25lERROR: private mode ansi', False, False)` — `ANSI_RE` only matches `[0-9;]*[A-Za-z]`, not `?` private-mode CSI sequences.
- **`generate_v2_assets.py` roughness floor at `512×512` across all 14 biomes** (scratch dir created under `<appDataDir>/scratch/teamwork_tmp/0115df2623ec65b5ad2fb720039e6dcc` and removed, exit `0`):
  - Non-bronze (13 biomes): all `below_f=0 below_u8=0` (`u8>=184`; lowest actual min `184` = `0.721569` on `river_bend`, `marsh_edge`, `coastal_delta`, `island_arc`, `river_timber`).
  - `weathered_bronze`: `floor=0.55 (u8>=141) actual_min=146 (0.572549) max=187 below_f=0 below_u8=0`.
  - `ROUGHNESS_FLOOR_CHECK biomes=14 total_below=0`.
  - Float32/float64 boundary check: `0.72 → 184 (0.721569)`, `0.55 → 141 (0.552941)`.
- **`python3 -B tools/check_module_graph.py`** (exit `0`): all 8 crate edges valid.
- **Frozen paths diff** (`git diff --name-only 734c0766..fe7b13d1 -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock`): empty (`0` modified); `valley_012/models/*.glb` count = `19`.
- **Cleanliness**: `git status --short` shows only `?? .agents/` and `?? PROJECT.md`; scratch directory removed (`CLEAN_OK`).

---

## 2. Logic Chain
1. Every target change requested in Phase 0 Iteration 2 across `tools/`, `godot-pre/`, and `.github/` is minimal, genuine, and matches the contract in `PROJECT.md`.
2. Independent execution confirmed `12/12` GLBs validate cleanly with `min_y == 0` and exact totals matching both `models_manifest.json` and `.github/workflows/v3-release.yml:216`, and confirmed `0` pixels below roughness floor across all `14` biomes at `512×512` (including worst-case float32/float64 boundaries).
3. `atlas.gd` gates all `.ogg`-loading audio paths reachable in `_smoke_fast_mode`, fails closed on missing `FoodBook` `opening`/`closing`, forbids `ziggurat_temple.glb`, uses isolated slot `0`, and frees all 5 `Node`-derived member initializers before bare `--script` `quit(2)`.
4. Adversarial regex testing uncovered two Minor defense-in-depth gaps in `tools/river_ci_client.py` (`ANSI_RE` omits `?` private-mode CSI bytes; line 281 omits `strip_ansi(log)` after `run_checked` already stripped merged stdio). Neither compromises Phase 0 CI against Godot's actual SGR output or represents a regression.
5. No integrity violations, hardcoded outputs, facades, or frozen-path edits were found.

---

## 3. Caveats
- Did **not** re-run Cargo builds/tests or the Godot 4.7.2 export/10× smoke-fast binary (out of scope for this target-scoped review; read-only rule forbids concurrent Cargo builds). Those are covered by `worker_p0_remediate_1` and primary verifier runs.
- Scratch dir was placed under `<appDataDir>/scratch/teamwork_tmp/0115df2623ec65b5ad2fb720039e6dcc` (per system disk hygiene policy) and deleted cleanly before handoff.
- Non-blocking Minor hardening items for Phase 1 follow-up:
  1. `tools/river_ci_client.py:55`: broaden `ANSI_RE` to `r"\x1b\[[0-?]*[ -/]*[@-~]"` (full ECMA-48 CSI).
  2. `tools/river_ci_client.py:281`: change `if BAD.search(log):` to `if BAD.search(strip_ansi(log)):` for consistency with lines 111/215/267.
  3. `tools/convert_v3_models_to_glb.py:797`: assert `manifest.get("compression") == "none"` and `manifest.get("count") == len(MODEL_SPECS)`.
  4. `godot-pre/view/time_scale_control.gd:27`: compare `mode_by_id(granularity_id)["id"] == 0` instead of raw `granularity_id == 0` for invalid IDs (pre-existing).

---

## 4. Conclusion
**Verdict: `APPROVE`.** All 7 reviewed files in `c0a2dd2..fe7b13d1 -- tools/ godot-pre/ .github/` correctly address their Phase 0 Iteration 1 findings, pass independent Python/static/adversarial verification with zero blockers and zero integrity violations, and preserve all frozen contracts. The 4 Minor notes above can be folded opportunistically into Phase 1.

---

## 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" diff c0a2dd2..fe7b13d1 -- tools/ godot-pre/ .github/
python3 -B "$REPO/tools/check_module_graph.py"
python3 -B "$REPO/tools/convert_v3_models_to_glb.py" --validate-only
# Re-run synthetic river_ci_client regex & 14-biome 512x512 roughness floor probes using scratch dir outside /tmp
git -C "$REPO" diff --name-only 734c0766..fe7b13d1 -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
```
**Invalidation conditions**: Any commit after `fe7b13d12ca5d31d015c82d92ff83d71d42d11e39d1a1e6d8496e69fe1057278` modifying any of the 7 reviewed files or `godot-pre/assets/packs/{v3_models,map_reliefs}/`.
