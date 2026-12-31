# Phase 0B Independent Review Handoff — Assets, GLB, Export, CI & Smoke (`reviewer_p0_assets_1`)

> **Reviewed Target**: `feat/v4-china-feudal` @ `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264` (diff `734c0766..HEAD`)
> **Verdict**: **`APPROVE`** (0 Critical, 0 Major, 7 Minor non-blocking polish items; 0 integrity violations)

---

## Review Summary

**Verdict**: **APPROVE**

All Phase 0B deliverables in `tools/`, `godot-pre/`, and `.github/` faithfully satisfy `ORIGINAL_REQUEST.md` and `PROJECT.md`. All 12 uncompressed `.glb` models, `models_manifest.json` (`htm-v3-models-2`), 12 `192×192 RGBA` map reliefs (including visually distinct `liangzhu_jade_altar.png`), frozen `valley_012/models/` (19 GLBs), dual-preset `export_presets.cfg`, `river_ci_client.py` `WARNING:` gate + smoke/guard checks, `generate_v2_assets.py` matte PBR/loop/track updates, `atlas.gd` (`WelcomeV2Millennia` + genuine `_run_smoke_fast()` assertions), and `v3_model_gallery.gd` / `v3_stage1_probe.gd` / `v2_continent_map.gd` passed independent read-only inspection and Python validation.

---

## Findings

### [Minor] Finding 1 — `convert_v3_models_to_glb.py` lacks `--validate-only` and fails post-cleanup
- **What**: `tools/convert_v3_models_to_glb.py:790-867` has no CLI flag parser (`--validate-only` is ignored) and exits `1` when run now that source `.obj` files are deleted.
- **Where**: `tools/convert_v3_models_to_glb.py:804-807`
- **Why**: Direct invocation prints `Missing source OBJ: .../neolithic_pit_hut.obj` (`EXIT=1`), preventing quick standalone re-validation of committed GLBs without importing `validate_glb()` manually.
- **Suggestion**: Add `--validate-only` in Phase 1 (calling `validate_glb()` + manifest hash check on existing `.glb` files without needing `.obj` sources).

### [Minor] Finding 2 — Bare `--script` exit-2 early return leaks pre-constructed member nodes & CI skips stderr text check
- **What**: In `atlas.gd`, lines `15, 53–56` construct 5 `Node` children (`drawer`, `audio`, `lab`, `v2_desk`, `metric_tip`) before `_ready()`. Returning early at `atlas.gd:133-134` leaves them unparented, producing `ObjectDB instances were leaked` noise on stderr in the negative-path `package-bare-script.log`. Additionally, `tools/river_ci_client.py:241` checks only `bare_res.returncode != 2` without asserting the diagnostic string appears.
- **Where**: `godot-pre/view/atlas.gd:129-134`, `tools/river_ci_client.py:241-242`
- **Why**: Non-blocking because `PROJECT.md:65` only requires bare `--script` to print a diagnostic and exit `2` immediately (no `exit 124` hang), and normal play / `--htm-smoke-fast` / `--htm-qa-export` are unaffected. However, a generic exit-2 crash would pass the CI check, and leak noise obscures genuine regressions in negative-path logs.
- **Suggestion**: In Phase 1, free `[drawer, audio, lab, v2_desk, metric_tip]` (if valid) before `get_tree().quit(2)`, and assert `"Exported release binary does not execute bare --script probes"` in `bare_res.stdout`.

### [Minor] Finding 3 — Minor defensive gaps in `_run_smoke_fast()`
- **What**: (a) `atlas.gd:268` guards the 8-phase `FoodBook` residual check with `if b.has("opening") and b.has("closing"):` without an `else:` error branch; (b) `atlas.gd:244` forbidden list omits `ziggurat_temple.glb` (present in `v3_stage1_probe.gd:102`).
- **Where**: `godot-pre/view/atlas.gd:244-245`, `godot-pre/view/atlas.gd:268-272`
- **Why**: `opening` and `closing` are mandatory `i64` fields on `civ_gameplay_proto::river_works::FoodBook`, so this passes genuinely today, but omitting `else:` risks silent green if JSON keys ever drift.
- **Suggestion**: Append an error when `opening`/`closing` are absent and add `res://assets/packs/v3_models/ziggurat_temple.glb` to `forbidden`.

### [Minor] Finding 4 — `--htm-smoke-fast` writes to valid player save slot `9`
- **What**: `atlas.gd:277` calls `v2_causal_save(9)`. Slot `9` is a valid player slot in `crates/civ-gdext/src/world_bridge.rs:521` (`1..=9`).
- **Where**: `godot-pre/view/atlas.gd:277-284`
- **Why**: Safe under `tools/river_ci_client.py` because `XDG_DATA_HOME` is redirected to an isolated temp directory with `HTM_ISOLATED_QA="1"`. If a developer/player invokes the release binary locally with `-- --htm-smoke-fast`, it would overwrite their real slot `9` save.
- **Suggestion**: Gate the save/load/resume write on `HTM_ISOLATED_QA` or use a dedicated ephemeral smoke slot/path outside `1..=9`.

### [Minor] Finding 5 — `map_orders.gd` ledger line omits `freight_in` / `freight_out`
- **What**: The updated UI displays `aid_in`, `aid_out`, and `edict` alongside the caption `"双录八相零误差核对（含外援/政令/仓损）。"`, without displaying `freight_in` / `freight_out`.
- **Where**: `godot-pre/view/map_orders.gd:716-721`
- **Why**: Cosmetic display omission only; the underlying `FoodBook` math is intact.
- **Suggestion**: Include `freight_in` / `freight_out` when non-zero in Phase 1 UI polish.

### [Minor] Finding 6 — Stale release-notes and playtest doc strings referencing OBJ / ziggurat
- **What**: `.github/workflows/v3-release.yml:216` still reads `12 件全新 3D OBJ 建筑模型（12,708 顶点 / 4,236 三角面）`; `README_V2_PLAYTEST.md:9` still reads `12 件全新 3D .obj + .mtl 建筑模型... 三阶泥砖神塔`.
- **Where**: `.github/workflows/v3-release.yml:216`, `README_V2_PLAYTEST.md:9`
- **Why**: No functional impact (and line 131 of `v3-release.yml` only copies `models_manifest.json`), but misleading in future releases/docs.
- **Suggestion**: Update both strings during the next release/doc pass.

### [Minor] Finding 7 — `uint8` floor rounding in PBR roughness generation
- **What**: `int(0.72 * 255.0) = 183` yields `0.7176` on clamped pixels (vs `0.7200`).
- **Where**: `tools/generate_v2_assets.py:340-342`
- **Why**: Negligible `0.0024` rounding delta; already disclosed by `worker_p0_assets_ci_1`.
- **Suggestion**: Optionally use `np.ceil(rough_f * 255.0)` for exact `>= 0.72` pixel values.

---

## Verified Claims

- Frozen paths untouched (`crates/civ-core/`, `crates/civ-math/`, `crates/civ-storage/src/{vault,frame,location}.rs`, `godot-pre/assets/packs/valley_012/`, `Cargo.toml`, `Cargo.lock`) → `git diff --name-only 734c0766..HEAD -- ...` → **PASS** (zero output)
- `valley_012/models/` exact 19 frozen GLBs untouched → `ls -1 godot-pre/assets/packs/valley_012/models/ | wc -l` + git diff → **PASS** (`19`)
- Zero `.obj`/`.mtl` files remain in `v3_models/` → Python glob check → **PASS** (`[]`)
- All 12 GLBs valid glTF 2.0 binary (`glTF`, v2, JSON/BIN 4-byte aligned, zero trailing bytes, no `extensionsUsed`/`extensionsRequired`, exact `POSITION` min/max, `min_y == 0.0`, unit normals, zero degenerate triangles, zero flipped winding, matte PBR roughness `bronze=0.62`, others `0.74..0.96`) → independent Python byte-level parser → **PASS** (all 12)
- 11 converted GLBs preserve exact triangle count and apply `v_gltf = 1.0 - v_obj` V-flip → cross-checked vs `git show 734c0766:godot-pre/assets/packs/v3_models/<id>.obj` → **PASS** (all 11)
- `models_manifest.json` (`htm-v3-models-2`, `glb`, `none`) exact SHA-256, bytes, vertices, triangles, bounds, materials, totals (`14058 / 4686 / 519096`) → independent Python check → **PASS**
- 12 map reliefs (`192×192 RGBA`, non-empty bbox) match GLB stems; `ziggurat_temple.png` removed → independent Pillow check → **PASS**
- `liangzhu_jade_altar.png` vs `jade_altar_terrace.png` distinct, authentic silhouettes, seated `玉璧` disks → `view_file` visual inspection → **PASS**
- No `ziggurat` / `阶梯神塔` / `神塔` remains outside frozen `civ-core` RNG / `THIRD-PARTY.md` / `docs/qa/T1-math.md` / `compare_random_v1.py` / deprecation comments / negative test guards (except minor stale `README_V2_PLAYTEST.md:9`) → `grep -rni` → **PASS**
- `export_presets.cfg` includes `map_reliefs/*.png`, `v3_models/*.glb`, `v3_models/*.json` and excludes `*.obj,*.mtl` on BOTH Linux and Windows presets → `view_file` → **PASS**
- `river_ci_client.py` blocks `^WARNING:` in `BAD`/`IMPORT_BAD`, checks `"OBJ: Ambient light"` in `import.log`, runs `--htm-smoke-fast` (`timeout=15`, `BAD` checked on both stdio and `--log-file`), runs bare `--script` (`timeout=10`, checks exit `2`) → `view_file` → **PASS**
- `generate_v2_assets.py` `weathered_bronze` roughness `0.65`, non-water biomes `>= 0.76`, `s1_mus_liangzhu` replaces `s1_mus_ziggurat`, `_apply_seamless_loop` uses equal-power overlap-add returning `core = stereo[:-fade]` with no tail zero-cutoff (`head_rms=0.4297`, `tail_rms=0.3536`, `wrap_delta=0.024405 <= 1.5*max_step`, `last_100_max=0.5000`) → imported & tested in Python → **PASS**
- `atlas.gd` preserves `WelcomeV2Millennia` verbatim (`L1254`) and `_run_smoke_fast()` assertions are genuine (not stubbed) → `view_file` + verified `FoodBook` struct fields in `river_works.rs` → **PASS**
- `python3 -B tools/check_module_graph.py` → exit `0` → **PASS**
- Zero stray `.obj` / `stage1_materials.mtl` runtime references in `godot-pre/`, `tools/`, `.github/` → `grep -rn` → **PASS**

---

## 5-Component Handoff Report

### 1. Observation
- `git rev-parse HEAD` returned `c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264`; `git status --short` showed only untracked `.agents/` and `PROJECT.md`.
- `git diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock` returned empty output.
- Independent Python byte-level GLB check printed `LEGACY_OBJ_MTL: []`, `OK` for all 12 `.glb` files (`deg=0 flip=0`, `min_y=0.00000`, `OBJ_VFLIP_OK` for all 11 converted models, `PROCEDURAL_OK` for `liangzhu_jade_altar.glb`), `MANIFEST_TOTALS_OK verts=14058 tris=4686 bytes=519096`, and `RELIEFS_OK count=12 all 192x192 RGBA non-empty`.
- Visual inspection via `view_file` confirmed `liangzhu_jade_altar.png` renders a rectangular battered earthen plinth, cinnabar inner square, 4 cardinal 3-step stone approaches, 4 corner timber totem posts, 3-register hollow-bore square `玉琮` with bronze top ring, and stone offering slab with 2 seated `玉璧` disks — distinctly different from the circular 3-tier `jade_altar_terrace.png`.
- Python import test of `tools/generate_v2_assets.py` confirmed `BIOME_CHECK bronze=0.65 nonwater_min=0.76 count=14`, `s1_mus_liangzhu` replacing `s1_mus_ziggurat`, and `LOOP_TEST len=374850 head_rms=0.4297 tail_rms=0.3536 wrap_delta=0.024405 max_step=0.033922 last_100_max=0.5000`.
- `python3 -B tools/convert_v3_models_to_glb.py --validate-only` printed `Missing source OBJ: /home/antigravity/liuzhide666/Humanity-Ten-Millennia/godot-pre/assets/packs/v3_models/neolithic_pit_hut.obj` and `EXIT=1`.
- `python3 -B tools/check_module_graph.py` exited `0` with all 8 crate edges matching `PROJECT.md`.
- `godot-pre/view/atlas.gd:1254` contains `v2_btn.name = "WelcomeV2Millennia"`; lines `184–303` contain genuine `_run_smoke_fast()` checks.
- `godot-pre/export_presets.cfg:8-9,24-25` match the required include/exclude filters on both Linux and Windows presets.
- `crates/civ-gdext/src/world_bridge.rs:521` validates `1..=9` for `v2_causal_save(slot)`.
- `crates/civ-gameplay-proto/src/river_works.rs:152-172` defines mandatory `i64` `opening` (and `closing`, verified via `causal_world.rs:2078,2172`) on `FoodBook`.

### 2. Logic Chain
1. Zero diff on frozen paths + exact 19 frozen GLBs + clean module graph proves Phase 0B preserved all frozen scientific/asset contracts.
2. Independent binary parsing of all 12 `.glb` files cross-checked against both `models_manifest.json` and baseline `734c0766` `.obj` sources proves the uncompressed glTF 2.0 migration, V-flip, winding, normals, grounding, and matte PBR values are authentic and exact.
3. Visual inspection of the baked reliefs confirms `liangzhu_jade_altar.png` has an authentic, non-duplicate silhouette distinct from `jade_altar_terrace.png` with clean `玉璧` contact.
4. Code inspection and Python tests of `generate_v2_assets.py`, `river_ci_client.py`, `export_presets.cfg`, `atlas.gd`, `v3_model_gallery.gd`, `v3_stage1_probe.gd`, and `v2_continent_map.gd` confirm the 84-warning `Ka` elimination, genuine `WARNING:` gating, real equal-power seamless audio looping, and non-stubbed `--htm-smoke-fast` assertions.
5. The bare `--script` early-return ObjectDB leak noise, missing `--validate-only` flag, `if b.has(...)` guard, slot-9 usage, missing `freight_in`/`freight_out` UI line, `int(0.72*255)` rounding, and stale release-note/playtest text are all Minor non-blocking items that do not compromise Phase 0B correctness or integrity.

### 3. Caveats
- Did **not** re-run the full Godot 4.7.2 CI/export pipeline (`river_ci_client.py --export-run`) or any Cargo build/test (per dispatch scope: read-only secondary review; `reviewer_p0_full_1` owns the full Rust suite). Runtime proof numbers in `worker_p0_assets_ci_1/handoff.md` (`import.log`, `22/22` probes, `2.301 s` smoke-fast, `0.621 s` bare `--script`, `2,000q` `package-proof.json`) were cross-checked against the exact code paths that produced them, not re-executed here.
- Windows Desktop export preset was reviewed statically; no Windows runtime exists on this Linux host.
- Pre-existing `tools/generate_v2_assets.py` ambience FFT seam delta (`0.016029` reported by worker) is unchanged in scope and deferred to Phase 1《八音》.

### 4. Conclusion
**Verdict: `APPROVE`**. Phase 0B assets, uncompressed `11+1` `.glb` pack, relief icons, export presets, CI warning gate, seamless loop fix, and `--htm-smoke-fast` / bare `--script` guards are sound, authentic, and contract-compliant. Recommend carrying the 7 Minor findings above as Phase 1 hardening/polish tasks.

### 5. Verification Method
```bash
REPO=/home/antigravity/liuzhide666/Humanity-Ten-Millennia
git -C "$REPO" rev-parse HEAD  # c0a2dd203d0d8b5c8e6c6f3f2d8730a5d90b7e3a4c9e85922eb24e73bc50d264
git -C "$REPO" diff --name-only 734c0766..HEAD -- crates/civ-core/ crates/civ-math/ crates/civ-storage/src/vault.rs crates/civ-storage/src/frame.rs crates/civ-storage/src/location.rs godot-pre/assets/packs/valley_012/ Cargo.toml Cargo.lock
python3 -B "$REPO/tools/check_module_graph.py"
# Inspect godot-pre/assets/packs/map_reliefs/{liangzhu_jade_altar,jade_altar_terrace}.png
# Run independent GLB/manifest/OBJ-V-flip/relief Python script against godot-pre/assets/packs/v3_models/
```
**Invalidation conditions**: Any commit modifying `godot-pre/`, `tools/`, or `.github/workflows/v3-release.yml` invalidates this review for the modified paths.
