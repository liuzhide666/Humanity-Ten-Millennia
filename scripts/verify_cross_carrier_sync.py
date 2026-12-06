#!/usr/bin/env python3
import json, os, sqlite3, sys

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "research", "reference-engine"))
from engine import V01Config

reg = json.load(open(os.path.join(REPO, "packages/model-spec/v01_canonical_registry_v251.json"), encoding="utf-8"))
cfg = V01Config.from_registry()
conn = sqlite3.connect(os.path.join(REPO, "database/humanity_ten_millennia_db_v2.5.1.sqlite"))

# 1. Check labor allocation sum === 1.00 in both Registry and SQLite
reg_labor_sum = round(sum(v for k, v in reg["default_labor_allocation"].items() if k != "sum_check"), 6)
assert reg_labor_sum == 1.0, f"Registry labor sum != 1.0: {reg_labor_sum}"

db_labor = dict(conn.execute("SELECT item_id, baseline_value FROM v01_seed_calibration WHERE item_id LIKE 'V01_RATIO_OCC_%'").fetchall())
db_labor_sum = round(sum(db_labor.values()), 6)
assert db_labor_sum == 1.0, f"SQLite labor sum != 1.0: {db_labor_sum}"
assert abs(db_labor["V01_RATIO_OCC_AGR"] - (reg["default_labor_allocation"]["agr"] + reg["default_labor_allocation"]["forage"])) < 1e-9
for dbkey, regkey in [("V01_RATIO_OCC_BUILD", "build"), ("V01_RATIO_OCC_CRAFT", "craft"), ("V01_RATIO_OCC_PUB", "public"), ("V01_RATIO_OCC_KNOW", "knowledge")]:
    assert abs(db_labor[dbkey] - reg["default_labor_allocation"][regkey]) < 1e-9, dbkey

# 2. Check core parameters match across Registry, SQLite, and Python V01Config
checks = [
    ("PAR_AGR_YIELD_BASE", cfg.grain_yield_base_kg_ha_yr),
    ("PAR_AGR_LABOR_CAP", cfg.grain_labor_cap_kg_worker_yr),
    ("PAR_AGR_FORAGE_MAX_YR", cfg.forage_max_kg_yr),
    ("PAR_POP_FERT_NAT", cfg.fert_nat_yr),
    ("PAR_POP_STARVE_MU_MAX", cfg.starvation_max_mu_yr),
]
for pid, py_val in checks:
    db_val = conn.execute("SELECT baseline FROM model_parameters WHERE parameter_id = ?", (pid,)).fetchone()[0]
    assert abs(db_val - py_val) < 1e-9, f"Drift on {pid}: DB={db_val} vs PY={py_val}"

# 3. Verify QA-V24-03 original meaning is preserved (not overwritten)
qa24_03 = conn.execute("SELECT issue_summary FROM qa_findings WHERE qa_id = 'QA-V24-03'").fetchone()[0]
assert "参数不一致" in qa24_03 or "跨载体" in qa24_03, f"QA-V24-03 meaning overwritten: {qa24_03}"

conn.close()
print("CROSS_CARRIER_SYNC_OK: checked five occupation aggregates and five mapped model parameters; QA-V24-03 identity checked. Not an exhaustive cross-carrier certification.")
