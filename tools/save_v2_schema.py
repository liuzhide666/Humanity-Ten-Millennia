"""Produce the closed Draft 2020-12 transport schema for N04. Rust replay enforces semantics."""
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
baseline=json.loads((ROOT/'crates/civ-protocol/data/genesis-v251.json').read_bytes())
def obj(props,optional=()):
    return dict(type='object',properties=props,required=sorted(set(props)-set(optional)),additionalProperties=False)
def arr(item,low=0,high=2000):
    return dict(type='array',items=item,minItems=low,maxItems=high)
def ref(name):return {'$ref':'#/$defs/'+name}
def const(value):return dict(const=value)
def fields(keys,spec):return dict.fromkeys(keys.split(),spec)
def bounded(lo,hi):return dict(type='integer',minimum=lo,maximum=hi)
def string(regex):return dict(type='string',pattern='^'+regex+'$')
def union(*items):return {'oneOf':items}
def t(name):return {'type':name}
def nullable(schema):return union(t('null'),schema)

H=string('[0-9a-f]{64}')
F=string(r'-?0x(?:0\.0p\+0|[01]\.[0-9a-f]{13}p[+-][0-9]+)')
D=string(r'(?:0|[1-9][0-9]{0,38})')
U=string(r'(?:0|[1-9][0-9]{0,19})')
world=string('[1-9][0-9]{0,19}')
B=t('boolean')
I=bounded(0,2**63-1)
I64=bounded(-(2**63),2**63-1)
U64=bounded(0,2**64-1)
q=bounded(0,2000)
sites=baseline['state']['settlements']
ids=[s['settlement_id'] for s in sites]
siteid=dict(enum=list(map(str,ids)))
config=obj({k:(U64 if k=='world_seed' else B if k=='factor_granary_reserve' else const(v)) for k,v in baseline['config'].items()})
site=obj({**fields('arable_ha climate_w cultivated_ha forest_m3 knowledge_stock soil_fertility stone_deposit_kg stone_kg timber_m3 tools_units',F),
          **fields('crop_biomass_g grain_stock_g granary_cap_g',I),'name':dict(enum=[s['name'] for s in sites]),'settlement_id':dict(enum=ids),
          'age_quarters':arr(I,400,400),'inst':obj(fields('C P A R U',F)),'labor_alloc':obj(fields('agr build craft forage knowledge public',F))})
state=obj({'settlements':arr(ref('site'),6,6),'quarter_index':q,'grain_scarcity_index':F})
def ui(n):return obj({'kcal_intake_per_cap_day':F,'last_births':n,'last_deaths':n,'last_build_split':arr(F,3,3)})
snap={'hashes':obj(fields('H_X H_M H_snapshot',H)),'config':config,'state':state,'ui_telemetry':obj({str(i):ref('ui') for i in ids})}
cmd=obj({'world_id':U,'command_id':U,'command_type':const('TOGGLE_PUBLIC_RESERVE'),
       'target':union(obj({'scope':const('WORLD')}),obj({'scope':const('SETTLEMENT'),'settlement_id':U})),
       'submitted_quarter':U64,'effective_quarter':U64,'duration_quarters':I64,'payload':obj({'enabled':B}),
       'preconditions':obj({'reserve_enabled':nullable(B)})})
receipt=obj({'command_id':U,'world_id':world,'quarter':q,'status':dict(enum='QUEUED APPLIED REJECTED CANCELLED PARTIALLY_APPLIED'.split()),
             'reason_code':dict(enum='NONE WRONG_WORLD WORLD_TARGET_REQUIRED ID_CONFLICT NON_MONOTONIC_ID SUBMISSION_QUARTER_MISMATCH EFFECTIVE_IN_PAST INVALID_DURATION PRECONDITION_MISMATCH QUEUE_FULL UNKNOWN_COMMAND PLAYER_CANCELLED DURATION_ELAPSED WORLD_STOPPED'.split())})
event=union(*[obj({'quarter':q,'input':obj({'kind':const(kind),**extra}),'response':response}) for kind,extra,response in (
    ('Submit',{'command':ref('command')},ref('receipt')),('Cancel',{'id':U},ref('receipt')),('Fork',{'id':world},t('null')))])
market=fields('births consumed_g deaths grain_after_g grain_before_g market_demand_g market_supply_g migrations pop_after pop_before produced_g spoiled_g traded_g',D)
measure=obj({**fields('births deaths total_grain_g total_pop',D),**fields('pop_err grain_err_g',const('0')),
             **fields('grain_scarcity_index pop_weighted_kcal_day year_offset',F),'quarter':q,'season':bounded(0,3),'distinct_archetypes_count':bounded(0,5)})
obs=obj({'id':siteid,**fields('population_before births deaths grain_consumed_g grain_produced_g grain_spoiled_g granary_added_g market_in_g market_out_g',D),
         'actual_workers':arr(F,6,6),'labor_target':arr(F,6,6),'build_workers':arr(F,3,3),'kcal_per_person_day':nullable(F)})
migrate=obj({'from_id':siteid,'to_id':siteid,'age_slot':bounded(0,399),'people':const(1)})
row=obj({'quarter':q,'public_reserve':B,'row':measure,'H_snapshot':H,'rng_sha256':H,'ledgers':obj(market),
         'observations':obj({'migrations':arr(migrate,0,6),'settlements':arr(ref('site_quarter'),6,6)}),
         'settlement_telemetry':arr(dict(type='array',prefixItems=[siteid,ui(D)],items=False,minItems=2),6,6)})
history=obj({'events':arr(ref('event'),0,8192),'rows':arr(ref('row')),
             'missing_ranges':arr(obj({'start':const(0),'end_exclusive':bounded(1,2000)}),0,1),
             'status':dict(enum=['COMPLETE','MISSING_IN_V1'])})
version=string(r'[0-9]+\.[0-9]+\.[0-9]+(?:-[a-zA-Z0-9.]+)?')
legacy=obj({**snap,'worldId':dict(type='string',minLength=4,maxLength=64),'gameVersion':version,'engineVersion':version,'modelVersion':const('2.5.1'),
            'worldSeed':U,'revision':bounded(1,2**64-1),'expectedRevision':bounded(1,2**64-1),'currentTick':q,'rngProtocolVersion':const(1),'saveSchemaVersion':const(1),
            'policyLog':const([]),'scheduledInterventions':const([])},['policyLog','scheduledInterventions','expectedRevision'])
schema={'$schema':'https://json-schema.org/draft/2020-12/schema','title':'HTM SAVE V2 N04 uncompressed payload',
        '$defs':{'site':site,'ui':ui(I),'command':cmd,'receipt':receipt,'site_quarter':obs,'event':event,'row':row,'legacy':legacy},
        **obj({'format_version':const(2),'game_version':const('0.1.0-native'),'engine_version':const('0.1.0'),'model_version':const('2.5.1'),
               'model_identity':const('HTM_V01_UNIFIED_ACCOUNTS_V251'),'registry_sha256':const('2763d2d11c15ecfc3443f557f12d01bd2bc814a20f64d698788752f91cfa08c6'),
               'generation_id':bounded(1,2**63-1),'tick':q,'world_id':world,'parent_world_id':nullable(world),'origin_world_id':world,'seed':U,
               'command_protocol':const('PLAYER-COMMAND-PROTOCOL-V1'),'rng_protocol':const(1),'snapshot':obj(snap),
               'commands':arr(obj({'command':ref('command'),'receipt':ref('receipt')}),0,24576),'history':history,
               'mods':obj({'entries':const([]),'status':dict(enum=['NONE','MIGRATED_FROM_V1_UNVERIFIED'])}),
               'migration':nullable(obj({'from':const('SAVE_V1'),'legacy_v1':ref('legacy'),'source_file_sha256':H,'migrator':const('HTM-N04-1')})),
               **fields('H_save H_history H_commands H_mods',H)})}
if __name__=='__main__':
    target=ROOT/'qa/save-v2.schema.json'
    target.write_text(json.dumps(schema,indent=2,sort_keys=True)+'\n')
