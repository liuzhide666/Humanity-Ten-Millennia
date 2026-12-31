# Independent Verification & Adversarial Audit Report — Reviewer 2 (`reviewer_deai_upgrades_1`)

- **Handoff Type**: **Hard** (Independent Wave 4 Review Complete — Strictly Read-Only)
- **Reviewer**: `reviewer_deai_upgrades_1` (`teamwork_preview_reviewer`, roles: `reviewer`, `critic`)
- **Parent Agent**: `7c9dfebdd163d8b94a10768916703341`
- **Target Deliverables Audited**:
  1. `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/PLAN.md`
  2. `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/search_ledger.md`
  3. `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/debate_record.md`
  4. `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/worker_plan_drafter_1/handoff.md`

---

## Review Summary

**Verdict**: **`REQUEST_CHANGES`**  
**Overall Risk Assessment**: **MEDIUM** (Core architecture, arithmetic, factual grounding, and adversarial debate are high-quality and pass integrity checks with **zero fabrications / zero integrity violations**; however, `PLAN.md` has **3 Major actionable defects** in technical readability/ambiguity, Phase 0/2 executability & quarter-count arithmetic, and CI gate enforceability that should be fixed surgically before user approval.)

### Integrity Audit
- **Result**: **PASS (Zero Integrity Violations Detected)**.
- No fabricated URLs (`255/255` URLs across `R01–R31` in `search_ledger.md` match Wave 1 sources verbatim).
- No fabricated V3.2《河梁之约》prose or screenshots; dual-label factual boundary (`【已实证基线】` vs `【本规划架构延伸】`) is cleanly enforced.
- No falsified repo metrics; every sampled repository and zip claim was independently reproduced to exact counts/line numbers.
- No dummy/rubber-stamp debate; all 4 Wave 2 debaters ran concrete read-only forensic/benchmark checks and had real conflicts, vetoes, and concessions.

---

## 1. Observation (Direct Verified Facts & Tool Outputs)

All claims below were independently verified via read-only commands against `/home/antigravity/liuzhide666/Humanity-Ten-Millennia` and `/home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip`:

1. **Deliverable Sync & Read-Only Repo Cleanliness**:
   - `diff -q` confirmed `PLAN.md`, `debate_record.md`, and `search_ledger.md` in `teamwork_preview_orchestrator_planning_1/` are byte-identical to `worker_plan_drafter_1/`.
   - `git status -sb` -> `## main...origin/main` + `?? .agents/` only (zero tracked file modifications).
   - `git rev-parse --short HEAD` -> `4d23d1b`; `git ls-remote origin` confirms `refs/heads/feat/river-live` at `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`; `git log --oneline 4d23d1b..734c0766` returns exact **9 linear commits** (`9e81f0c..734c076`). Note: `refs/remotes/origin/feat/river-live` is not fetched as a local remote-tracking ref in `git show-ref`, though commit `734c0766` exists in `.git/objects`.

2. **Direct Codebase & Evidence Zip Cross-Verification**:
   - `mechanics_540_zh.json`: `540` actions, **`456/540 (84.4%)`** pure scalar (all 7 structural booleans false), **`190`** unique sign masks (**`64.8%`** collision), **`378/540 (70.0%)`** zero negative tradeoff (neither `good_stat < 0` nor `radicals/salinity > 0`).
   - `godot-pre/assets/packs/v3_models/`: **`12`** `.obj` files totaling `12,744` vertices / `4,248` faces; `stage1_materials.mtl` has **`7`** `^Ka ` lines (`12 × 7 = 84` warnings); `ziggurat_temple.obj` exists.
   - `Cargo.lock`: **`72`** `[[package]]` entries; `toml`/`ron` absent (`has toml/ron=False`).
   - `python3 -B tools/check_module_graph.py` exited `0`, locking 8 crates including `civ-storage -> civ-protocol`, `civ-gameplay-proto -> civ-core, civ-protocol`, `civ-gdext -> civ-core, civ-gameplay-proto, civ-protocol, civ-storage`, `civ-headless -> civ-core, civ-lab, civ-protocol, civ-storage`.
   - `crates/civ-storage/src/save_v3.rs`: `SaveVaultV3::save_checkpoint` accepts opaque `&[u8]` bytes (so `civ-gdext` can serialize `StrategyWorldV2` and persist via `SaveVaultV3` without violating `check_module_graph.py`); `grep -rn SaveVaultV3 crates` confirms **0 production callers** outside `save_v3.rs` tests.
   - `734c0766:crates/civ-gameplay-proto/src/causal_world.rs`: L1757 `run_ai_quarter(self);` precedes L1762 `wealth_before` and L1798 `let start = node.grain_stock_g;`.
   - `734c0766:tools/river_ci_client.py:55`: `BAD = re.compile(r"^(FAIL |SCRIPT ERROR:|ERROR:)|ObjectDB instances were leaked", re.M)` — does not match `WARNING:`.
   - `crates/civ-protocol/src/v2.rs`: L11 `START_YEAR = -8_000`, L189 `E08FeudalManorMaritime => "封建庄园与海陆网"`, L238–239 `Coal`, `Oil`.
   - `crates/civ-gameplay-proto/src/politics_vic3.rs`: L44 `立宪议会政体`, L47 `契约农场法`, L49 `摊丁入亩法`, L50 `累进财政税`, L61 `官学科举`, L65 `行省自治宪章`.
   - `HTM_V3.2_River_Compact_Evidence.zip`: exists, `56` entries, `import.log` has `84` `WARNING:` lines, `phase_gaps.csv` has `112` data rows (`113` incl. header, `pre,992000.0`), `site101.csv` has `1,200` data rows (`1,201` incl. header), `godot.log` ends at `Initialize godot-rust`, `offline-cargo.log` ends with `error: no matching package named 'serde' found`.

3. **`PLAN.md` Quantitative, Arithmetic & Style Audit**:
   - Length: `Pure CJK = 6,542`, `Non-WS = 9,211`, `Raw = 9,364`, `Lines = 119` (matches `worker_plan_drafter_1/handoff.md` verbatim).
   - AI cliché scan across 29 Chinese/English filler phrases (`在历史的洪流中`, `悄然拉开帷幕`, `双刃剑`, `宛如画卷`, `深度赋能`, `全面提升`, `大幅提升`, `delve`, `tapestry`, etc.): **`0` hits**.
   - **Chinese-word technical numeral scan**: **`131` occurrences** in `PLAN.md`, including spoken-word versions (`三点一开发二版` L7, `独立三点二文字提案` L7, `三点一扩展` L13, `三点二正文截图` L109), spoken-word resolutions/metrics (`八千分辨率七百三十八兆溢出` L109, `总显存约二百四十兆，目标<=320 MB` L49, `十六点六毫秒` L49 vs `16.6 ms` L115, `一点五毫秒` L49/L104 vs `<1.5 ms` L115, `零点零四秒` L51/L105, `零点三毫秒` L37/L59, `十四点二毫秒`/`一百四十二毫秒` L33, `四千零九十六硬限` L37, `负六千历法` L103, `百零一号聚落` L7), and inconsistent/ambiguous BCE dates (`前七年师丹限田` L59; `前六千`/`前两千三`/`前一千二`/`前七七零`/`前三五六`/`前二零二` L19; `前六零二年`/`前一三二至一零九年` L39 vs `前一百二十七年` L27). Inspection of `worker_plan_drafter_1/DISPATCH.md:8` explains the root cause: a simultaneous triple length window (`6,400–7,400` pure CJK AND `8,000–9,400` non-WS AND `<= 9,900` raw) forced Chinese-word numeral substitution and stripping of backticks/spaces to keep `Pure CJK / Raw >= 69%`.
   - **2,120 Upgrade Arithmetic (Section 6, L71–93)**:
     - All `22` categories sum to **`2,120`**: Pillar I `1,560` + Pillar II `276` + Pillar III `114` + Pillar IV `170` = `2,120`.
     - Every single row's sub-item breakdown in Column 3 sums **100% exactly** to Column 2 (all 22 verified programmatically).
   - **Phase 0–4 Breakdown (Section 7, L103–107)**:
     - `128 + 296 + 548 + 576 + 572 = 2,120`; cumulative totals (`128 / 424 / 972 / 1,548 / 2,120`) and pillar column sums (`[1560, 276, 114, 170]`) are **100% exact**.
   - **Search Ledger (`search_ledger.md`)**: `31` rounds (`R01..R31`), `255` URLs (`250` unique), **`0`** URLs missing from Wave 1 `search_rounds.md`/`handoff.md`.

---

## 2. Findings & Adversarial Challenges

### [Major] Finding 1 — Excessive Chinese-Word Numerals & Stripped Code Formatting Degrade Technical Scannability and Create Date Ambiguity
- **What**: `PLAN.md` converts ~131 version tags, memory/latency metrics, IDs, and BCE dates into spoken Chinese words and omits inline code backticks and deliverable filenames (`search_ledger.md`, `debate_record.md`).
- **Where**: `PLAN.md` L5, L7, L13, L19, L24–27, L33, L37, L39, L49, L51, L59, L103–105, L109.
- **Why**: This crosses from stylistic preference into a **genuine engineering clarity defect**:
  1. **Ambiguity**: `前七年师丹限田式泄密博弈` (L59) reads as "first 7 years" rather than `7 BCE`; `百零一号聚落` (L7) obscures `Site 101` (`site101.csv`); `负六千历法` (L103) obscures `START_YEAR = -6000`.
  2. **Unprofessional / Unscannable Jargon**: `三点一开发二版` (L7), `独立三点二文字提案` (L7), `八千分辨率七百三十八兆溢出` (L109), and `严守兼容四千零九十六硬限` (L37) read like speech-to-text transcripts rather than a principal-architect technical spec.
  3. **Internal Inconsistency**: The exact same metrics switch formats mid-sentence or across sections (`总显存约二百四十兆，目标<=320 MB` L49; `十六点六毫秒` L49 vs `16.6 ms` L115; `一点五毫秒` L49/L104 vs `<1.5 ms` L115; `前六零二年` L39 vs `前一百二十七年` L27).
- **Suggestion**: Restore standard Arabic numerals for all version tags (`V3.1 dev.2`, `V3.2`, `V3.1`), technical metrics (`16.6 ms`, `1.5 ms`, `0.3 ms`, `0.04 s`, `4096`, `8K/738 MB`, `Site 101`, `START_YEAR = -6000`), and BCE dates (`6000 BCE`, `602 BCE`, `132–109 BCE`, `7 BCE`), restore explicit file references (`search_ledger.md`, `debate_record.md`, `StrategyWorldV2`, `HtmWorld`, `civ-protocol/src/v2.rs`), and relax the artificial `Pure CJK >= 6,400` ratio floor if needed (the user requested `大概 5000 字到 1 万字` in `ORIGINAL_REQUEST.md:13`, which is comfortably satisfied even with proper Arabic metrics).

### [Major] Finding 2 — Concrete Executability & Arithmetic Gaps in Phase 0, Phase 2, and Social Class Specification
- **What & Where**:
  1. **Phase 2 Era 1–4 Soak Quarter-Count Error (`PLAN.md:105`)**: Era 1–4 spans `6000 BCE` to `476 BCE` (`PLAN.md:22–25`), which is **5,524 years = `22,096` quarters** (at fixed `0.25 yr/quarter`). Yet Phase 2 (`一至四纪落地`) sets its soak gate at `一万六千季零崩溃` (**16,000 quarters = 4,000 years**, stopping at `2000 BCE` before Era 3 Xia/Shang/Western Zhou and Era 4 Spring & Autumn even begin!).
  2. **Unaddressed `offline-cargo.log` Remediation in Phase 0 (`PLAN.md:7, 14, 103`)**: Line 7 flags `离线编译缺包报错` (`offline-cargo.log` missing `serde`, because no `.cargo/config.toml` or vendored crates exist), yet Phase 0 (L14, L103) only promises "zero new third-party crates" and **never specifies how to fix the already-broken offline build** (Debater 1 explicitly put `cargo vendor` / CI cache lock in `G0`, which was dropped during synthesis).
  3. **12-vs-11 `.obj` Migration Contradiction (`PLAN.md:15`)**: Line 15 states `十二个旧模型（12,744V/4,248T）转为无压缩.glb...并下线穿帮ziggurat_temple.obj`. Since `ziggurat_temple.obj` is 1 of the 12 `.obj` files, it should state: convert the **11** China-compatible `.obj` models to uncompressed `.glb` and replace the 12th (`ziggurat_temple.obj`) with a China-authentic monument (e.g., Liangzhu jade altar / Taosi observatory), clearing all `12×7 = 84` `Ka` warnings.
  4. **Unresolved 5-vs-6 Social Class Enum (`PLAN.md:59` & `debate_record.md:29`)**: Wave 2 Debater 2 proposed **5** evolutionary social classes (folding merchants into magnates/artisans) while Debater 4 proposed **6** (separate `商贾行栈` slot). Neither `debate_record.md` nor `PLAN.md` arbitrated this conflict; `PLAN.md:59` only names `世卿、军功地主、豪强兼并与流民奴婢` without specifying the canonical enum slots replacing `politics_vic3.rs`'s 5 `InterestGroupId`s.
  5. **Remote Branch Fetch Note (`PLAN.md:7, 11`)**: `origin/feat/river-live` (`734c0766`) exists on `origin` and in local `.git/objects`, but is not currently a local tracking branch (`git show-ref`); Phase 0 kickoff should explicitly note `git fetch origin feat/river-live && git checkout -b <work-branch> 734c0766`.
- **Suggestion**:
  - Fix Phase 2 soak gate to `22,096` quarters (or `22,100` quarters covering full Era 1–4 `6000–476 BCE`).
  - Add explicit Phase 0 offline Cargo remediation (`cargo vendor` + `.cargo/config.toml` or locked CI cache policy, per Debater 1 G0).
  - Fix Line 15 to "11 China-compatible `.obj` -> uncompressed `.glb` + replace `ziggurat_temple.obj` (12th)".
  - Explicitly arbitrate and list the canonical social class enum (e.g., 5 or 6 fixed era-evolving slots) in both `debate_record.md` and `PLAN.md:59`.

### [Major] Finding 3 — CI Anti-Padding & De-AI Gates (`G-UNIQ`, `G-ENG`, `G-CONS`, `G-CHRON`, `G-DEAI`) Have Enforceability & Bypass Loopholes
- **What & Where**: `PLAN.md:95` and `PLAN.md:118` (`A9`).
- **Challenges & Failure Modes**:
  1. **`G-ENG` Phase-Gating Deadlock / Stub-Padding Attack**: `PLAN.md:95` mandates that all `560` engineering/art/audio items bind to in-repo artifact paths and machine-checked metrics, while Phase 0–4 delivers `88 -> 264 -> 372 -> 468 -> 560` items progressively. Without explicit phase-gating (`phase <= current_phase` & `status == implemented` must resolve to real non-stub artifacts; future-phase entries remain `planned` and excluded from current-phase count), Phase 0 CI either fails on 472 unbuilt artifacts or pressures developers into creating 472 dummy stub files!
  2. **`G-UNIQ` Specification Omission & Bypass Vector**: `PLAN.md:95` omits the fingerprint formula and blurs Pillar I (`1,560` gameplay items -> `G-UNIQ`) vs Pillars II–IV (`560` engineering items -> `G-ENG`). Furthermore, hashing free-text `tradeoff_tag` strings (from Debater 4's draft formula) allows padding bypass by trivially renaming `tradeoff_tag` across identical operator payloads. `G-UNIQ` must hash **canonical typed operator tuples (`<= 48` op enum) + typed tradeoff enum + canonical unlock/rule target**, not arbitrary prose strings.
  3. **`G-CONS` Static vs Dynamic Coupling**: Static `source_account -> sink_account` declarations in TOML cannot detect integer rounding/truncation/clamping leaks inside the `<= 48` Rust operators. `PLAN.md` should explicitly bind `G-CONS` (static schema declaration) to per-operator `proptest` zero-gram conservation tests (`A1`).
  4. **`G-CHRON` & `G-DEAI` Concrete Thresholds**: `PLAN.md:95` should retain `G-CHRON` DAG era-monotonicity checking (an Era `k` item cannot depend on an Era `> k` tag) and `G-DEAI` N-gram template similarity check (`Jaccard <= 0.65`) so the gates are self-contained and enforceable directly from `PLAN.md`.
- **Suggestion**: Tighten Section 6 (`PLAN.md:95`) with a concise, unambiguous 5-gate contract adding: (a) Pillar I (`G-UNIQ` typed op+tradeoff tuple hash) vs Pillars II–IV (`G-ENG` phase-gated real-artifact binding), (b) `G-CHRON` DAG era-order check, (c) `G-CONS` static source/sink + per-operator `proptest` pairing, and (d) `G-DEAI` template Jaccard threshold.

---

## 3. Logic Chain & Verified Claims

| Claim Audited | Independent Verification Method | Result |
|---|---|---|
| `PLAN.md` has 0 AI clichés / filler buzzwords | Regex scan across 29 CN/EN AI cliché terms + full line-by-line read | **PASS** (0 hits; crisp `史笔简牍` register) |
| `PLAN.md` reads cleanly as a principal-architect blueprint | Scanned all 131 Chinese-word technical numerals & compared vs `debate_record.md` | **FAIL** (Finding 1: `三点一开发二版`, `八千分辨率七百三十八兆`, `前七年`, `负六千历法`, inconsistent `十六点六毫秒` vs `16.6 ms`) |
| 22 categories sum to 2,120 & avoid "+1% passive stat" padding | Programmatic Python verification of all 22 rows + all 22 Column-3 sub-splits + cross-check vs `mechanics_540_zh.json` | **PASS** (`1,560+276+114+170=2,120`; all 22 sub-splits exact; `<=130` old hooks folded into Era 1–2 with 0 double-counting) |
| Phase 0–4 sums match 2,120 across all 4 pillars | Python row/column/cumulative sum verification | **PASS** (`128+296+548+576+572=2,120`, columns `[1560,276,114,170]`) |
| Old 540 Stage-1 stats (`84.4%` scalar, `70.0%` zero tradeoff, `64.8%` collision) | Direct Python audit of `godot-pre/assets/packs/v3_data/mechanics_540_zh.json` | **PASS** (`456/540`, `378/540`, `190` unique masks) |
| 5 CI gates (`G-UNIQ`, `G-CHRON`, `G-CONS`, `G-ENG`, `G-DEAI`) are enforceable & complete | Adversarial bypass + Phase 0–3 CI execution walkthrough | **FAIL** (Finding 3: `G-ENG` phase-gating gap, `G-UNIQ` typed-hash spec, `G-CONS` runtime pairing) |
| `debate_record.md` is genuinely adversarial & faithfully reflected in `PLAN.md` | Cross-checked all 4 Wave 2 debater handoffs against `debate_record.md` and `PLAN.md` | **PARTIAL PASS** (Genuinely adversarial with empirical scripts & 8 vetoes; 1 unarbitrated conflict: 5 vs 6 social classes; Debater 1 G0 offline-cargo fix dropped) |
| `search_ledger.md` 31 rounds (`R01–R31`) have zero fabricated URLs | Scripted verbatim check of all 255 URLs against Wave 1 `search_rounds.md`/`handoff.md` | **PASS** (`31` rounds, `0` missing/fabricated URLs) |
| `PLAN.md` Phase 0–4 is executable tomorrow against real Rust/Godot repo | Checked `check_module_graph.py`, `save_v3.rs`, `734c0766` refs, `v2.rs`, `politics_vic3.rs`, `v3_models/`, `Cargo.lock`, zip logs | **FAIL** (Finding 2: Phase 2 `16,000` vs `22,096` quarter math, missing `offline-cargo` fix, 12-vs-11 `.obj` contradiction, missing class enum) |

---

## 4. Caveats

1. **Read-Only Planning Boundary**: Per strict non-negotiable constraints, no `cargo build`, `cargo test`, or Godot headless runtime commands were executed, and no files outside `.agents/teamwork/reviewer_deai_upgrades_1/` were modified.
2. **Analytical Performance/VRAM Projections**: SSP runtime (`<= 0.8 ms/quarter`), total tick (`<= 2.5 ms`), 24,000-quarter soak (`<= 60 s`), and `gl_compatibility` VRAM (`~240 MB`, `<= 320 MB`) are analytically grounded in Wave 2 Python stress models and texture math, and must be empirically calibrated on target hardware in Phase 0–1.
3. **External V3.2 Prose Boundary**: Confirmed absent on disk; if the user supplies a standalone V3.2《河梁之约》prose document at approval time, Phase 0 `双联木契` and local 3D wharf details must be reconciled against it.

---

## 5. Conclusion & Actionable Revision Checklist

The planning team produced an exceptionally grounded, honest, zero-fabrication architecture: the 31-round research ledger, 4-way empirical debate, 2,120 non-redundant upgrade arithmetic, `<= 48` deterministic operator design, `Python 3.12 tomllib` zero-new-crate compiler, and dual-label factual integrity are all **verified and strong**.

However, I issue **`REQUEST_CHANGES`** until the following **4 concise, surgical fixes** are applied to `PLAN.md` (and item #3 mirrored in `debate_record.md`):

1. **Fix technical readability & ambiguity (Finding 1)**: Replace spoken Chinese-word version tags, metrics, IDs, and BCE dates (`三点一开发二版`, `独立三点二文字提案`, `八千分辨率七百三十八兆`, `前七年`, `负六千历法`, `百零一号聚落`, `十六点六毫秒`, `一点五毫秒`, `零点零四秒`, `零点三毫秒`, `四千零九十六`, etc.) with consistent Arabic numerals (`V3.1 dev.2`, `V3.2`, `8K/738 MB`, `7 BCE`, `START_YEAR = -6000`, `Site 101`, `16.6 ms`, `1.5 ms`, `0.04 s`, `0.3 ms`, `4096`), and add explicit references to `search_ledger.md`, `debate_record.md`, `StrategyWorldV2`, `HtmWorld`, and `civ-protocol/src/v2.rs`. (Keep total length cleanly inside the user's 5,000–10,000 字 target without distorting numbers into Chinese words.)
2. **Fix Phase 2 soak math & Phase 0 executability (Finding 2)**:
   - Update Phase 2 (`一至四纪落地`) soak gate from `16,000` quarters to **`22,096` quarters** (covering full `6000–476 BCE` at `0.25 yr/quarter`).
   - Add explicit Phase 0 remediation for `offline-cargo.log` (`cargo vendor` + `.cargo/config.toml` or locked CI cache policy).
   - Correct Line 15 from "convert 12 old `.obj` to `.glb` and retire `ziggurat_temple.obj`" to "convert **11** China-compatible `.obj` to uncompressed `.glb` and replace the 12th (`ziggurat_temple.obj`)".
   - Note the exact `734c0766` branch kickoff (`git fetch origin feat/river-live`).
3. **Arbitrate and specify canonical social class enum (Finding 2.4)**: Resolve Debater 2 (5 classes) vs Debater 4 (6 classes) in `debate_record.md` and list the exact canonical evolutionary class slots in `PLAN.md` Section 5.
4. **Close CI gate loopholes (Finding 3)**: In `PLAN.md` Section 6, explicitly state (a) `G-ENG` phase-gating (`phase <= current_phase` non-stub artifact check), (b) `G-UNIQ` Pillar I typed operator+tradeoff enum hash (blocking free-text `tradeoff_tag` bypass), (c) `G-CHRON` DAG era-order check, (d) `G-CONS` static source/sink paired with per-operator `proptest` (`A1`), and (e) `G-DEAI` template Jaccard threshold (`<= 0.65`).

---

## 6. Verification Method

Run the following read-only verification commands from `/home/antigravity/liuzhide666/Humanity-Ten-Millennia` to reproduce every observation in this report:

```bash
# 1. Verify PLAN.md arithmetic, Phase 0-4 sums, AI clichés, and Chinese-word numeral count
python3 - <<'PY'
import re, pathlib
base = pathlib.Path("/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1")
plan = (base / "PLAN.md").read_text(encoding="utf-8")
cat_rows = re.findall(r'^\|(?:玩法|视听|声景|算法)·([A-Z0-9]+)[^|]*\|(\d+)\|', plan, re.M)
assert len(cat_rows) == 22 and sum(int(v) for _, v in cat_rows) == 2120
phase_rows = re.findall(r'^\|(?:零|一|二|三|四)期\|[^|]*\|(\d+)/(\d+)/(\d+)/(\d+)（(\d+)/([\d,]+)）\|', plan, re.M)
assert len(phase_rows) == 5 and [sum(int(r[i]) for r in phase_rows) for i in range(4)] == [1560, 276, 114, 170]
# Verify Phase 2 Era 1-4 quarter count mismatch: (6000 - 476) * 4 = 22096 != 16000
assert (6000 - 476) * 4 == 22096
cn_nums = re.findall(r'[一二三四五六七八九十百千万零两]+(?:点[零一二三四五六七八九]+)?(?:毫秒|秒|兆|像素|帧|季|年|项|个|套|条|次|对|克|行|轮|纪|类|阶|槽|人|件|环|趟|组|国|点|分位)', plan)
print(f"22 cats=2120 OK, 5 phases=2120 OK, Era 1-4 quarters=22096 (PLAN says 16000), CN-word numerals={len(cn_nums)}")
PY

# 2. Verify repository facts, module graph, and read-only cleanliness
python3 -B tools/check_module_graph.py
git status --short
git log --oneline 4d23d1b..734c0766 | wc -l  # expects 9
```

**Invalidation Conditions**: Once `PLAN.md` and `debate_record.md` are revised to address Findings 1–3, re-run the arithmetic, length (`5,000–10,000` 字), de-AI, and executability checks to confirm all 4 checklist items are resolved before issuing `APPROVE`.
