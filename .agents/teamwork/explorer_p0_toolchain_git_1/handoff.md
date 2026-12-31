# Phase 0 Toolchain, Git, Offline-Cargo & CI-Gate Survey (`explorer_p0_toolchain_git_1`)

> **Executive Summary**: Commit `734c0766` (`origin/feat/river-live`) is present in the local SHA-256 Git object store and matches remote `refs/heads/feat/river-live`, but single-branch `remote.origin.fetch` prevented `origin/feat/river-live` from appearing as a local tracking ref. Rust `1.100.1` (`CARGO_HOME=/opt/cargo`) already caches **62 of 64** external registry crates (only Windows-target-only `getrandom@0.4.4` and `r-efi@7.2.0` are missing, causing `cargo metadata --locked --offline` to fail, while `static.crates.io` and `index.crates.io` both return HTTP 200), whereas **Godot 4.7.2, its export templates, and `rustup` `clippy` are NOT installed locally** (all reachable over network / `rustup`).

---

## 1. Observation

### 1.1 Git State & `4d23d1b..734c0766` Diff
- `git status -sb`:
  ```
  ## main...origin/main
  ?? .agents/
  ```
- Key `git config --list` entries:
  - `core.repositoryformatversion=1`
  - `extensions.objectformat=sha256`
  - `remote.origin.url=https://github.com/liuzhide666/Humanity-Ten-Millennia.git`
  - `remote.origin.fetch=+refs/heads/main:refs/remotes/origin/main` (single-branch fetch refspec!)
- Local branches (`git branch -a`): `feat/v2-sprint1-foundation`, `fix/v2-godot-probe-debounce`, `fix/v2-release-upload`, `fix/v3.0-theme-type`, `* main`; remotes: `origin/HEAD -> origin/main`, `origin/candidate/v2-a06-verify`, `origin/main`, `origin/proposal/v2-rng-equivalence`.
- Tags (`git tag -l`): `v2.0.0`, `v2.5.0`, `v3.0.0`.
- `git log -n 10 --oneline`: HEAD is `4d23d1b Merge pull request #8 from liuzhide666/fix/v3.0-theme-type`.
- `734c0766` & `origin/feat/river-live`:
  - `git rev-parse --verify 734c0766` → `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e` (`git cat-file -t 734c0766` → `commit`).
  - `git rev-parse --verify origin/feat/river-live` → `fatal: Needed a single revision` (no local remote-tracking ref yet).
  - `git ls-remote origin refs/heads/feat/river-live` → `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e	refs/heads/feat/river-live` (exact match; already up to date with remote!).
  - `git merge-base 4d23d1b 734c0766` → `4d23d1bd926f86b9a1e10244ee293bfe010a73e8a21f1723cb7775fcb420e080`.
- `git log --oneline 4d23d1b..734c0766` (9 linear commits):
  1. `9e81f0c test(map): capture five settlement, funding, relief, event and route counterexamples`
  2. `19c3b10 fix(council): validate actor, local costs, relief and events before writing; share decree eligibility`
  3. `3f34810 feat(map): reserve bilateral stock, settle real shipments and expose batch eligibility`
  4. `3d47bfa fix(world): settle available stores for military operations and test shortfalls`
  5. `2138cae feat(atlas): put domain actions, relief artwork, reports and contextual orders on the map with headless probes`
  6. `bc38ee9 fix(market): translate snapshot goods into command variants and exercise route and tariff buttons`
  7. `c82a9cd feat(works): couple local research and construction to corvee, bilateral shipments and seasonal accounts`
  8. `798a062 feat(production): link trained workshops, kiln inputs and measured storage losses`
  9. `734c076 feat(map): run a live quarter clock while inspecting the world, add seasonal overlays, work orders and accounts`
- `git diff --name-status 4d23d1b..734c0766` (**30 files changed, +2,797 insertions, -255 deletions**):
  - `M crates/civ-gameplay-proto/src/causal_world.rs` (+668/-ish net)
  - `M crates/civ-gameplay-proto/src/lib.rs`
  - `A crates/civ-gameplay-proto/src/river_works.rs`
  - `A crates/civ-gameplay-proto/tests/map_orders.rs`
  - `A crates/civ-gameplay-proto/tests/river_live.rs`
  - `M crates/civ-gdext/src/world_bridge.rs`
  - `A godot-pre/assets/packs/map_reliefs/{copper_foundry,irrigation_weir,jade_altar_terrace,neolithic_pit_hut,palisade_tower,pottery_kiln,rammed_earth_wall,reed_river_boat,standing_stone_dial,stilt_granary,stone_quay_dock,ziggurat_temple}.png` (12 PNGs)
  - `M godot-pre/project.godot`
  - `A godot-pre/qa/{live_map,map_layout,map_orders,map_paths}.gd` (4 probes)
  - `M godot-pre/view/atlas.gd`
  - `A godot-pre/view/map_orders.gd`
  - `M godot-pre/view/v2_continent_map.gd`
  - `M godot-pre/view/v2_millennia_desk.gd`
  - `M godot-pre/view/v3_actions_codex.gd`
  - `A tools/bake_map_reliefs.py`
  - `M tools/river_ci_client.py`
- No diff between `4d23d1b` and `734c0766` in `Cargo.toml`, `Cargo.lock`, `crates/*/Cargo.toml`, or `rust-toolchain.toml`.

### 1.2 Local Toolchains & System Resources
- **Resources**:
  - Disk: `/overlay` (`/`) `98G` total, `16G` used, **`78G` available** (18% used).
  - CPU: `4` cores (`nproc`).
  - RAM: `15Gi` total, `593Mi` used, **`15Gi` available**; Swap `8.0Gi` free.
- **Rust**:
  - `/opt/cargo/bin/rustc`: `rustc 1.100.1 (20ddd0171 2026-11-25)`, LLVM `23.1.5`, host `x86_64-unknown-linux-gnu`.
  - `/opt/cargo/bin/cargo`: `cargo 1.100.1 (3acc79c0c 2026-11-05)`.
  - `CARGO_HOME=/opt/cargo`, `RUSTUP_HOME=/opt/rustup`.
  - `rustup toolchain list`: `stable-x86_64-unknown-linux-gnu (default)`, `1.100.1-x86_64-unknown-linux-gnu (active)`.
  - `rustup target list --installed`: `x86_64-unknown-linux-gnu`.
  - `rustup component list --installed`: `cargo`, `rust-std`, `rustc`, `rustfmt` — **`clippy` is NOT installed** (`cargo clippy --version` → `error: 'cargo-clippy' is not installed for the toolchain '1.100.1-x86_64-unknown-linux-gnu'`; `rust-toolchain.toml` also omits `clippy`, listing only `components = ["rustfmt"]`).
  - `cargo vendor` IS built into Cargo (`cargo vendor --versioned-dirs [path]`), though no standalone `cargo-vendor` binary exists on `PATH`.
- **Godot 4.7.2 & Export Templates**:
  - **NOT installed anywhere** (`which godot godot4` missing; `find / -maxdepth 4 -iname '*godot*'` returned empty; `~/.local/share/godot/export_templates/` does not exist).
- **Python**:
  - `/opt/pyenv/versions/3.12.16/bin/python3` (`Python 3.12.16`).
  - Installed: `tomllib` (stdlib), `numpy 2.5.5`, `PIL`/`Pillow 13.0.0`, `struct`/`wave`/`hashlib`/`zlib`/`lzma`/`sqlite3` (stdlib).
  - Missing: `scipy`, `trimesh`, `pygltflib`, `soundfile`, `mutagen`, `pytest`, `pydub`, `librosa`, `matplotlib`, `shapely`, `geopandas`, `rasterio`, `pyyaml`, `jsonschema`.
- **System Binaries**:
  - Present: `ffmpeg 6.1.1-3ubuntu5` (`/usr/bin/ffmpeg`), `ffprobe 6.1.1-3ubuntu5` (`/usr/bin/ffprobe`), `Xvfb` (`/usr/bin/Xvfb`, `2:21.1.12-1ubuntu1.9`), Mesa `25.2.8-0ubuntu0.24.04.5` (`libegl-mesa0`, `libgl1-mesa-dri`, `libglu1-mesa`, `libglx-mesa0`, `mesa-libgallium`), `libvulkan1 1.3.275.0`, `node v22.23.5`, `npm 12.2.2`, `gzip 1.12`, `sha256sum 9.4`, `rg` (`/usr/bin/rg`), `gh` (`/opt/antigravity/bin/gh`, logged in to `github.com` as `liuzhide666`). Note: DO NOT run `gh release create`.
  - Missing: `blender`, `glxinfo`, `obj2gltf`, `git-lfs`, `zstd`.

### 1.3 Offline Rust Dependency Availability & Network Reachability
- `CARGO_HOME=/opt/cargo` contains `/opt/cargo/registry/{cache,index,src}` (sparse index `index.crates.io-1949cf8c6b5b557f` with `dl: https://static.crates.io/crates`, `api: https://crates.io`). No `vendor/` or `.cargo/config.toml` exists in the repo working tree or in `734c0766`.
- `734c0766:Cargo.toml` defines 8 workspace members (`civ-protocol`, `civ-math`, `civ-core`, `civ-gameplay-proto`, `civ-headless`, `civ-gdext`, `civ-lab`, `civ-storage`), `exclude = ["rust", "rust-bridge"]`, `resolver = "3"`, `edition = "2024"`, `rust-version = "1.100"`, `[profile.release] overflow-checks = true`, workspace deps `rayon = "=1.11.0"`, `serde = "=1.0.228" (derive)`, `serde_json = "=1.0.149" (arbitrary_precision)`.
- `734c0766:Cargo.lock` contains **72 total packages**: 8 workspace crates + **64 external registry crates** (0 git crates).
- Comparison against `/opt/cargo/registry/cache/index.crates.io-1949cf8c6b5b557f/*.crate`:
  - **62 of 64 external crates ARE cached** (including `serde@1.0.228`, `serde_core`, `serde_derive`, `serde_json@1.0.149`, `rayon@1.11.0`, `blake2b_simd@1.0.4`, `sha2@0.10.9`, `rusqlite@0.37.0`, `libsqlite3-sys@0.35.0`, `zstd@0.13.3`, `zstd-sys@2.2.1+zstd.1.6.0`, `godot@0.5.6`, `godot-*@0.5.6`, `gdextension-api@0.5.2`, `glam@0.32.1`, `libc@0.2.191`, etc.). Note `proptest` is **NOT** in `Cargo.lock` yet.
  - **2 of 64 external crates are MISSING** from cache: `getrandom@0.4.4` and `r-efi@7.2.0`.
  - Why? `jobserver@0.1.36/Cargo.toml:75-77` declares `[target."cfg(windows)".dependencies.getrandom] version = "0.4" features = ["std"]`, and `getrandom@0.4.4` depends on `r-efi@7.2.0` (Windows/UEFI-only transitive deps; Linux x86_64 builds don't compile them, **but** `cargo metadata --format-version 1 --locked --offline` fails with `error: failed to download getrandom v0.4.4` because Cargo metadata checks all lockfile targets!).
  - Notice `python3 -B tools/check_module_graph.py` passes `--no-deps`, so it **SUCCEEDED** offline on `main` right now!
- Evidence zip `offline-cargo.log` discrepancy explained:
  - In `HTM_V3.2_River_Compact_Evidence.zip:offline-cargo.log`, the earlier reporter saw `error: no matching package named serde found` (likely because their sandbox didn't set `CARGO_HOME=/opt/cargo` or had an empty registry index). In THIS VM, `/opt/cargo` has `se/rd/serde`, `ge/tr/getrandom`, and `r-/ef/r-efi` in `.cache/` and 62/64 `.crate` files unpacked in `/opt/cargo/registry/src/`.
- **Live Network Reachability**:
  - `https://index.crates.io/config.json` → **HTTP/2 200**
  - `https://static.crates.io/crates/serde/serde-1.0.228.crate` → **HTTP/2 200**
  - `https://static.crates.io/crates/getrandom/getrandom-0.4.4.crate` → **HTTP/2 200**
  - `https://static.crates.io/crates/r-efi/r-efi-7.2.0.crate` → **HTTP/2 200**
  - `https://github.com/godotengine/godot/releases/tag/4.7.2-stable` → **HTTP/2 200**
  - `https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip` → **HTTP/2 302** (redirects to release asset CDN)
  - `https://crates.io/api/v1/crates/serde` → **HTTP/2 403** (API WAF, irrelevant to Cargo sparse index/downloads)

### 1.4 CI Gates, Module Graph & Canonical Build/Export Scripts at `734c0766`
- **`tools/check_module_graph.py`** (runs `cargo metadata --format-version 1 --no-deps --locked --offline`):
  - Exact allowed local dependency graph:
    - `civ-protocol` → `{}`
    - `civ-math` → `{}`
    - `civ-core` → `{civ-protocol, civ-math}`
    - `civ-gameplay-proto` → `{civ-core, civ-protocol}`
    - `civ-storage` → `{civ-protocol}` (`civ-core` only in `dev-dependencies`)
    - `civ-lab` → `{civ-core, civ-protocol}`
    - `civ-headless` → `{civ-core, civ-protocol, civ-storage, civ-lab}`
    - `civ-gdext` → `{civ-core, civ-gameplay-proto, civ-protocol, civ-storage}`
  - Forbidden external crates:
    - `civ-protocol`, `civ-core`, `civ-gameplay-proto`: MUST NOT depend on `{godot, rusqlite, zstd, civ-probe}`
    - All crates except `civ-gdext`: MUST NOT depend on `{godot, godot-core, godot-ffi}`
    - `civ-gdext`: MUST NOT depend on `{rusqlite, zstd, zstd-sys}`
- **`tools/river_ci_client.py` line 55 (`BAD` regex)**:
  - Verbatim line 55:
    ```python
    BAD = re.compile(r"^(FAIL |SCRIPT ERROR:|ERROR:)|ObjectDB instances were leaked", re.M)
    ```
  - Used at line 90 (`run_checked` for `--import` and all 22 `PROBES`) and line 227 (exported runtime `package-runtime.log`). **Does NOT match `WARNING:`** (so all 84 `WARNING: OBJ: Ambient light for material '...' is ignored in PBR` lines in `import.log` pass silently!).
  - SHA-512 pins for Godot 4.7.2 archives are at lines 21–25; SHA-256 pins for export templates are at lines 26–30 (`linux_release.x86_64`, `windows_release_x86_64.exe`, `windows_release_x86_64_console.exe`).
  - Note: lines 155–161 package `godot-pre` using **`git archive --format=tar HEAD godot-pre`** — meaning uncommitted working-tree changes are NOT tested by `river_ci_client.py` unless committed first!
- **`godot-pre/export_presets.cfg`**:
  - Both `[preset.0]` (`Linux Desktop`, line 8) and `[preset.1]` (`Windows Desktop`, line 24) `include_filter` omit `assets/packs/map_reliefs/*.png` (Wait: `export_filter="all_resources"` imports PNGs via `.import`, whereas non-imported files need `include_filter`; adding `assets/packs/map_reliefs/*.png` guarantees explicit inclusion alongside `v2_pbr/**/*.png` and `v3_models/*`!).
  - `godot-pre/view/v2_continent_map.gd:64-66` loads all 12 `res://assets/packs/map_reliefs/<piece>.png` including `ziggurat_temple`.
  - `godot-pre/assets/packs/v3_models/` has 12 `.obj` + `stage1_materials.mtl` (7 materials with `Ka`) + `models_manifest.json`. `ziggurat_temple` is also referenced in `models_manifest.json:89-90`, `v2_continent_map.gd:64`, and `tools/generate_v3_models.py:349,507`.
- **Evidence zip `import.log` & `godot.log`**:
  - `import.log`: 804 lines, exact **84** `WARNING: OBJ: Ambient light for material '...' is ignored in PBR` lines.
  - `godot.log`: 1 line (`Initialize godot-rust (API v4.7.stable.official, runtime v4.7.2.stable.official, safeguards balanced)`); `README.md` notes it timed out at 65 s (`exit 124`) when running an exported binary directly with a script.
  - In `734c0766`, exported binary QA runs via `-- --htm-qa-export` (`godot-pre/view/atlas.gd:165-169` → `godot-pre/qa/package_probe.gd`), where `package_probe.gd:15` has a 90 s internal deadline (`Time.get_ticks_msec()+90000`) and `river_ci_client.py:224-225` uses `timeout=130`.
- **Canonical CI Commands (`.github/workflows/v3-release.yml` at `734c0766`)**:
  1. `python3 -B tools/check_module_graph.py`
  2. `cargo fmt --all --check`
  3. `cargo clippy --workspace --locked --release --all-targets -- -D warnings`
  4. `cargo build --workspace --locked --release` (artifacts: `libciv_gdext.so`, `civ-vault`, `civ-headless`, `civ-proto-sim`)
  5. `cargo test --workspace --locked --release -- --nocapture`
  6. `cargo run --locked --release -p civ-gameplay-proto --bin civ-proto-sim`
  7. `python3 -B tools/generate_v2_assets.py --out staging/extra-assets --preset release` (requires `ffmpeg`, `numpy`, `Pillow` — all 3 installed!)
  8. `python3 -B tools/river_ci_client.py godot-pre staging/binaries staging/evidence --export-run --extra-assets staging/extra-assets --package-out "$pkg"` (note: supports `--editor-archive` and `--template-archive` to avoid re-downloading!)

---

## 2. Logic Chain
1. Because `git ls-remote origin refs/heads/feat/river-live` matches local object `734c0766efe2d643...` (`Obs 1.1`), the repo does NOT need a re-clone or rebase; fetching `feat/river-live` into an explicit remote-tracking ref and creating `feat/v4-china-feudal` at `734c0766` cleanly sets up the Phase 0 baseline.
2. Because `CARGO_HOME=/opt/cargo` already holds 62/64 `.crate` files and `static.crates.io` returns HTTP 200 (`Obs 1.3`), the offline failure is solely the 2 missing Windows/UEFI-target crates (`getrandom@0.4.4`, `r-efi@7.2.0`). Running `cargo fetch --locked` once downloads those 2 tiny crates into `/opt/cargo` (making `--offline` succeed for `cargo metadata`, `build`, and `test`), and optionally running `cargo vendor` (avoiding bloating git unless intentionally vendored/cached) gives full air-gapped reproducibility.
3. Because `clippy` is absent from the local `1.100.1` toolchain and `rust-toolchain.toml` omits it (`Obs 1.2`), running `rustup component add --toolchain 1.100.1-x86_64-unknown-linux-gnu clippy` (and adding `"clippy"` to `rust-toolchain.toml`) is required to run the canonical zero-waiver Clippy gate locally.
4. Because Godot 4.7.2 and its Linux export template are absent locally while GitHub releases return HTTP 302 (`Obs 1.2, 1.3`), Phase 0 can cache `Godot_v4.7.2-stable_linux.x86_64.zip` and `Godot_v4.7.2-stable_export_templates.tpz` in `<appDataDir>/scratch/teamwork_tmp/` (or `~/.cache/godot-4.7.2/`), verify them against the SHA-512 pins in `tools/river_ci_client.py:21-25`, and pass `--editor-archive` / `--template-archive` to `river_ci_client.py`.
5. Because `tools/river_ci_client.py:55` lacks `WARNING:` in `BAD` (`Obs 1.4`), adding `WARNING:` catches all 84 OBJ `Ka` warnings (and any future shader/import warnings) immediately. That MUST be paired with converting the 11+1 `.obj` models in `v3_models/` to uncompressed `.glb` (and replacing `ziggurat_temple` with `liangzhu_jade_altar.glb` + updating `models_manifest.json`, `v2_continent_map.gd:64`, `v3_model_gallery.gd`, `v3_stage1_probe.gd`, and `map_reliefs/`).
6. Because `proptest` is not in `Cargo.lock` (`Obs 1.3`), Phase 0 should avoid adding uncached external crates unless fetched/locked intentionally — deterministic property/fuzz loops over `BTreeMap`/seed arrays using std + existing `civ-core`/`blake2b_simd` satisfy zero-new-crate offline compliance (`A10`) while still proving `A1` conservation across thousands of seeds.

---

## 3. Caveats
- **Strict read-only**: No commands were run that modified the working tree, `.cargo/`, `/opt/cargo/`, or git refs (`cargo build`, `cargo test`, `cargo fetch`, `rustup component add`, `git fetch`, `git checkout` were NOT executed).
- **Godot 4.7.2 download speed/size**: Release ZIP/TPZ reachability was verified via `curl -sI` (`HTTP/2 302` to asset CDN); full download size (~1 GB for export templates) and SHA-512 verification were not executed during this read-only survey.
- **No `obj2gltf` / `blender` / `trimesh` / `pygltflib` locally**: Converting `11` `.obj` models + authoring `liangzhu_jade_altar.glb` in Phase 0 will need either a small stdlib Python glTF 2.0 binary (`.glb`) writer (clean, deterministic, uncompressed buffers + JSON chunk — easy with Python `struct` + `json` + `numpy` already installed!) or installing `pygltflib`/`trimesh` if permitted.
- **Existing `river_ci_client.py` packages `HEAD`**: Remember `git archive --format=tar HEAD godot-pre` (`river_ci_client.py:156`) only exports **committed** `godot-pre/` files — workers must commit before running `river_ci_client.py` (or pass `--extra-assets`).
- **Minor `zstd` CLI absence**: `zstd` CLI is missing, though Rust `zstd = "=0.13.3"` (`zstd-sys`) is cached in `/opt/cargo` and builds natively.
- **GitHub Releases**: Per `ORIGINAL_REQUEST.md`, DO NOT run `gh release create` inside the VM; releases must go through PR/GitHub Actions `github.token`.

---

## 4. Conclusion — Concrete Phase 0 Worker Strategy

Execute these exact steps in order (all disk-safe; `78G` disk and `15Gi` RAM available):

### Step 0.1 — Branch Setup (SHA-256 Git)
```bash
git fetch origin '+refs/heads/feat/river-live:refs/remotes/origin/feat/river-live'
git checkout -b feat/v4-china-feudal 734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e
git rev-parse HEAD   # must equal 734c0766...
```

### Step 0.2 — Rust Toolchain & Offline Dependency Closure
```bash
# 1. Install missing clippy component for pinned toolchain 1.100.1
rustup component add --toolchain 1.100.1-x86_64-unknown-linux-gnu clippy
# Optional repo hygiene: add "clippy" to rust-toolchain.toml components = ["rustfmt", "clippy"]

# 2. Fetch the 2 missing Windows/UEFI-only crates (getrandom@0.4.4, r-efi@7.2.0) into /opt/cargo
cargo fetch --locked

# 3. Verify full offline metadata & module graph
cargo metadata --format-version 1 --locked --offline >/dev/null
python3 -B tools/check_module_graph.py

# 4. (Recommended for strict air-gapped reproducibility, if repo policy allows vendoring outside git or committed)
# Note: keep target/ and large caches out of git; check size before deciding whether to commit vendor/ vs CI cache
mkdir -p .cargo
cargo vendor --locked vendor > .cargo/config.toml
# Or if NOT committing vendor/ (~60-100 MB), use CARGO_HOME=/opt/cargo + --offline after step 2.
```
*Note*: Do NOT add `proptest` or other new crates in Phase 0; keep `Cargo.lock` unchanged (`A10`) and write deterministic seeded property tests using existing workspace crates.

### Step 0.3 — Godot 4.7.2 & Export Templates (Cached Outside Repo)
```bash
GODOT_CACHE=/home/antigravity/.cache/godot-4.7.2
mkdir -p "$GODOT_CACHE"
curl -fL -o "$GODOT_CACHE/Godot_v4.7.2-stable_linux.x86_64.zip" \
  https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip
curl -fL -o "$GODOT_CACHE/Godot_v4.7.2-stable_export_templates.tpz" \
  https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
# Verify SHA-512 pins matching tools/river_ci_client.py:22,24:
sha512sum "$GODOT_CACHE/Godot_v4.7.2-stable_linux.x86_64.zip"
# Expect: 9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65
sha512sum "$GODOT_CACHE/Godot_v4.7.2-stable_export_templates.tpz"
# Expect: ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
```

### Step 0.4 — CI Gate, Export Preset & Smoke Fixes (Code Changes for Worker)
1. **`tools/river_ci_client.py:55`**: Update `BAD` regex to also catch `WARNING:`:
   ```python
   BAD = re.compile(r"^(FAIL |SCRIPT ERROR:|ERROR:|WARNING:)|ObjectDB instances were leaked", re.M)
   ```
   (Verify line 90 and line 227 both use `BAD.search(...)`; verify zero false positives after `.glb` migration.)
2. **`godot-pre/export_presets.cfg:8` and `:24`**: Add `assets/packs/map_reliefs/*.png` to `include_filter` on both `Linux Desktop` and `Windows Desktop`.
3. **`godot-pre/assets/packs/v3_models/` (`11+1` `.glb` migration)**:
   - Use pure Python stdlib (`struct` + `json`) to emit clean uncompressed glTF 2.0 `.glb` files (no external compression extensions, zero `Ka` directives) for the 11 Chinese-compatible models + new `liangzhu_jade_altar.glb` replacing `ziggurat_temple.obj`.
   - Remove `.obj` and `stage1_materials.mtl` from `godot-pre/assets/packs/v3_models/` (and update `map_reliefs/ziggurat_temple.png` → `liangzhu_jade_altar.png`, `models_manifest.json`, `v2_continent_map.gd:64`, `v3_model_gallery.gd`, `v3_stage1_probe.gd`).
   - Run clean cold `--import` (`rm -rf` temp `.godot/` or let `river_ci_client.py` extract from `git archive HEAD`) and assert **0 `WARNING:` and 0 `ERROR:`**.
4. **Export smoke (`exit 124` root cause)**:
   - Ensure exported binary tests always pass `-- --htm-qa-export` (never bare `--script` to a release export), tighten `package_probe.gd:15` deadline / add deterministic failure exit codes, and run under `tools/river_ci_client.py --export-run` asserting exit 0 in `<= 15 s` (`A4`).

### Step 0.5 — Canonical Phase 0 Verification Sequence
```bash
python3 -B tools/check_module_graph.py
cargo fmt --all --check
cargo clippy --workspace --locked --release --all-targets -- -D warnings
cargo build --workspace --locked --release
cargo test --workspace --locked --release -- --nocapture
cargo run --locked --release -p civ-gameplay-proto --bin civ-proto-sim
# Stage binaries + assets, commit changes first (git archive HEAD!), then run:
python3 -B tools/generate_v2_assets.py --out staging/extra-assets --preset release
python3 -B tools/river_ci_client.py godot-pre staging/binaries staging/evidence \
  --editor-archive "$GODOT_CACHE/Godot_v4.7.2-stable_linux.x86_64.zip" \
  --template-archive "$GODOT_CACHE/Godot_v4.7.2-stable_export_templates.tpz" \
  --export-run --extra-assets staging/extra-assets --package-out dist/HTM_V3.2_Linux_x64
```

---

## 5. Verification Method
Any agent can independently verify these findings (read-only) with:
```bash
git status -sb && git config --get extensions.objectformat && git config --get-all remote.origin.fetch
git ls-remote origin refs/heads/feat/river-live
git cat-file -t 734c0766 && git diff --name-status 4d23d1b..734c0766 | wc -l
rustc --version --verbose && rustup component list --installed
echo "CARGO_HOME=$CARGO_HOME" && ls /opt/cargo/registry/cache/index.crates.io-*/*.crate | wc -l
cargo metadata --format-version 1 --locked --offline 2>&1 | tail -n 5
python3 -B tools/check_module_graph.py
git show 734c0766:tools/river_ci_client.py | sed -n '55p'
git show 734c0766:godot-pre/export_presets.cfg | grep include_filter
curl -sI --max-time 5 https://static.crates.io/crates/getrandom/getrandom-0.4.4.crate | head -n 1
curl -sI --max-time 5 https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip | head -n 1
```
**Invalidation conditions**: Findings change if `origin/feat/river-live` moves past `734c0766`, if `rustup` installs `clippy`, if Godot 4.7.2 is preinstalled, or if `/opt/cargo` cache or `Cargo.lock` changes.
