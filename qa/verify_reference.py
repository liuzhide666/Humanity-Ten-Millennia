"""Reproduce checked-in scientific output without overwriting it."""
import hashlib, json, pathlib, tempfile, sys, sqlite3, shutil
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'research/reference-engine'))
import run_experiments as exp
with tempfile.TemporaryDirectory() as tmp:
    exp.OUT_DIR=tmp
    exp.generate_cross_engine_test_vectors()
    exp.run_500yr_baseline()
    for name in ('cross_engine_test_vectors_v251.json','telemetry_500yr_baseline_v251.csv'):
        assert (pathlib.Path(tmp)/name).read_bytes()==(ROOT/'research/experiments'/name).read_bytes(), name
    name='report_500yr_baseline_v251.json'
    actual=json.loads((pathlib.Path(tmp)/name).read_text()); expected=json.loads((ROOT/'research/experiments'/name).read_text())
    for k in ('python_version','numpy_version','platform'):
        actual.pop(k);expected.pop(k)
    assert actual==expected
with sqlite3.connect(ROOT/'database/humanity_ten_millennia_db_v2.5.1.sqlite') as db:
    assert db.execute('pragma integrity_check').fetchall()==[('ok',)]
    assert db.execute('pragma foreign_key_check').fetchall()==[]
print('PASS: baseline and vectors reproduced, SQLite integrity/FK checks passed')
