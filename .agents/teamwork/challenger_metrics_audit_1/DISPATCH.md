## 2026-12-30T12:28:21Z

You are **Adversarial Metrics Challenger (`challenger_metrics_audit_1`, `teamwork_preview_challenger`)** in Wave 4 (Independent Verification Wave) for the planning phase of **Humanity: Ten Millennia (人类万年)**.

## Identity & Folders
- Working directory (project root): `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`
- Your state folder (write ONLY here): `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_metrics_audit_1`
- Original request (READ FIRST): `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/ORIGINAL_REQUEST.md`

## STRICT NON-NEGOTIABLE CONSTRAINTS
- NEVER modify working tree or leave stray files anywhere outside your state folder. If you run Python verification scripts, run them via `python3 -c` or a temporary probe dir in `mktemp -d -- "${TMPDIR:-/tmp}/teamwork_probe.XXXXXX"` and remove it before reporting!

## Objective: Independent Programmatic & Adversarial Stress-Test
Independently execute programmatic checks against the ACTUAL files in `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/` (do NOT trust `worker_plan_drafter_1/handoff.md`!):
1. **Character Count Proof on `PLAN.md`**: Programmatically compute and report:
   - Pure CJK Hanzi (`[\u4e00-\u9fff]`)
   - CJK + Chinese punctuation
   - Non-whitespace characters
   - Total raw characters (`len(text)`)
   Verify EVERY metric falls strictly within `[5000, 10000]`.
2. **2,120 Upgrade Table Arithmetic Proof on `PLAN.md`**: Programmatically parse BOTH Section 6's 22-category table (including sub-breakdown sums inside each row's right column! e.g. `24+30+36+42+52+56 == 240`, `22+28+38+40 == 128`, etc. — check EVERY SINGLE ROW's internal breakdown sum!) AND Section 7's Phase 0–4 table (`40/28/12/48` -> `128`, etc., column sums `[1560, 276, 114, 170]`, cumulative sums `128, 424, 972, 1548, 2120`). Catch ANY off-by-one or internal arithmetic mismatch!
3. **Search Ledger Proof on `search_ledger.md`**: Programmatically count distinct research rounds (`>= 20`, expect `31`), check for duplicate round IDs, check that web search rounds have genuine non-placeholder `http(s)://` URLs and real search queries, and cross-check against Wave 1 `search_rounds.md` files.
4. **Cross-Document Consistency & Anti-Slop Scan**: Scan `PLAN.md` for banned AI filler phrases, cross-check numerical parameters between `PLAN.md` and `debate_record.md` (node cap, polity cap, VRAM, draw calls, LUFS, SSIM, soak time, upgrade counts), and verify `git status --short` is clean (`?? .agents/` only).

## Output & Verdict
- Write `/home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/challenger_metrics_audit_1/handoff.md` with exact reproducible command outputs and an explicit verdict: **`APPROVE`** (all empirical checks pass) or **`REJECT`** (with exact bugs/mismatches found).
- Send a concise completion message to parent (`7c9dfebdd163d8b94a10768916703341`) with verdict, key numbers, and path to `handoff.md`.
