"""Verify public synthetic model outputs without optional mixed-license SQLite data."""
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
ENGINE = ROOT / 'research/reference-engine'
sys.path.insert(0, str(ENGINE))
import run_experiments as experiments


def tests(suite):
    for entry in suite:
        if isinstance(entry, unittest.TestSuite):
            yield from tests(entry)
        else:
            yield entry


all_tests = list(tests(unittest.defaultTestLoader.discover(str(ENGINE), pattern='test*.py')))
withheld = [test for test in all_tests if test.id().endswith('.test_19_cross_carrier_registry_sqlite_labor_sum_exact_100pct')]
if len(withheld) != 1:
    raise RuntimeError('Expected the one QA1 case requiring the private research SQLite database')
selected = [test for test in all_tests if test not in withheld]
print('Public verification excludes:', withheld[0].id(), flush=True)
result = unittest.TextTestRunner(verbosity=2).run(unittest.TestSuite(selected))
if not result.wasSuccessful():
    sys.exit(1)
with tempfile.TemporaryDirectory() as output:
    experiments.OUT_DIR = output
    experiments.generate_cross_engine_test_vectors()
    experiments.run_500yr_baseline()
    for name in ('cross_engine_test_vectors_v251.json', 'telemetry_500yr_baseline_v251.csv'):
        if (pathlib.Path(output) / name).read_bytes() != (ROOT / 'research/experiments' / name).read_bytes():
            raise AssertionError(name)
print(f'PASS: {len(selected)} exposed Python tests and byte-identical synthetic vectors and telemetry')
