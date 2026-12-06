import copy,json,pathlib,unittest,sqlite3
from jsonschema import Draft202012Validator
from engine import V01Config, create_world_from_registry, serialize_snapshot,deserialize_snapshot
ROOT=pathlib.Path(__file__).resolve().parents[2]
class HandoffQA(unittest.TestCase):
    def setUp(self):
        self.raw=serialize_snapshot(create_world_from_registry(),V01Config.from_registry());self.payload=json.loads(self.raw)
        self.payload.update(worldId='test_world',gameVersion='0.1.0-alpha.1',engineVersion='0.1.0',modelVersion='2.5.1',saveSchemaVersion=1,rngProtocolVersion=1,worldSeed='2026120601',currentTick=0,revision=1)
        self.schema=json.loads((ROOT/'packages/protocol/save_schema_v1.json').read_text());self.v=Draft202012Validator(self.schema)
    def test_real_serialized_envelope(self):
        Draft202012Validator.check_schema(self.schema);self.v.validate(self.payload)
    def test_missing_core_state(self):
        del self.payload['state']['settlements'][0]['arable_ha'];self.assertFalse(self.v.is_valid(self.payload))
    def test_invalid_resource_float(self):
        self.payload['state']['settlements'][0]['stone_kg']='not-a-float';self.assertFalse(self.v.is_valid(self.payload))
    def test_missing_config(self):
        del self.payload['config']['clim_sigma_q'];self.assertFalse(self.v.is_valid(self.payload))
    def test_bad_telemetry(self):
        self.payload['ui_telemetry']['101']['last_deaths']=-1;self.assertFalse(self.v.is_valid(self.payload))
    def test_invalid_seed(self):
        self.payload['worldSeed']='18446744073709551616';self.assertFalse(self.v.is_valid(self.payload))
    def test_tampered_core_hash(self):
        x=json.loads(self.raw);x['state']['settlements'][0]['grain_stock_g']+=1
        with self.assertRaises(ValueError):deserialize_snapshot(json.dumps(x))
