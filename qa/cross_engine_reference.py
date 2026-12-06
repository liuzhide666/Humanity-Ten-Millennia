"""Independent DEC-0009 trajectories for the browser-port comparison."""
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / 'research/reference-engine'))
from engine import (V01Config, create_world_from_registry, step_quarter, hash_full_snapshot,
                    _encode_core_state_dict)


def plain(value):
    if isinstance(value, dict):
        return {k: plain(v) for k, v in value.items()}
    if isinstance(value, list):
        return [plain(v) for v in value]
    if isinstance(value, str) and value.startswith(('0x', '-0x')):
        return float.fromhex(value)
    return value


report = []
for case in json.load(sys.stdin):
    config = V01Config.from_registry(int(case['seed']))
    world = create_world_from_registry(config)
    summaries, states = [], {}
    for q in range(1, case['quarters'] + 1):
        summaries.append(step_quarter(world, config, forced_climate_w=case.get('climate')))
        if case['quarters'] == 12 or q % 100 == 0:
            states[q] = plain(_encode_core_state_dict(world))
    report.append({'summaries': summaries, 'states': states, 'hashes': hash_full_snapshot(world, config)})
json.dump(report, sys.stdout, allow_nan=False, separators=(',', ':'))
