"""Audit independent V5 processes. Never send commands to the main world."""
import gzip
import hashlib
import json
import subprocess
import sys
from collections import Counter
from pathlib import Path

EXE = Path(sys.argv[1]).resolve()
OUT = Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)
SEED = 2026120601
ROUTES = {
    'farm': ('agriculture', 1, 200, [(1,'reserve',4100)]),
    'district': ('autonomy', 3, 200, [(1,'link',4),(2,'institution',500)]),
    'steady': ('granary_crisis', 6, 350, [(307,'respond',2)]),
    'fast': ('granary_crisis', 6, 350, [(307,'respond',3)]),
    'study': ('granary_crisis', 6, 350, [(307,'research',1),(308,'priority',3),
                                        (320,'research',2),(332,'research',3)]),
    'works': ('granary_crisis', 6, 350, [(307,'labor_build',1800),(308,'priority',2),
                                        (309,'road',1),(310,'link',4),(312,'ford',1)]),
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def run(name, scenario, actor, turns, orders, seed=SEED):
    commands = []
    for idx, (q, act, value) in enumerate(orders):
        cmd = dict(command_id=idx+1, submitted_q=q-1, q=q, action=act, value=value)
        if act=='respond':
            cmd['situation_id']=21
        commands.append(cmd)
    request = dict(scenario=scenario, player=actor, seed=seed, turns=turns, commands=commands)
    raw = json.dumps(request, sort_keys=True).encode()
    (OUT/(name+'.input.json')).write_bytes(raw)
    def independent():
        return subprocess.check_output([str(EXE),'--replay',str(OUT/(name+'.input.json'))], timeout=90)
    first = independent()
    second = independent()
    if first!=second:
        (OUT/(name+'.diff.gz')).write_bytes(gzip.compress(second,mtime=0))
        raise ValueError('non-deterministic '+name)
    (OUT/(name+'.json.gz')).write_bytes(gzip.compress(first,compresslevel=3,mtime=0))
    state = json.loads(first)
    assert state['quarter']==turns and len(state['history'])==turns
    assert [t['q'] for t in state['trace']]==list(range(1,turns+1))
    assert state['input']==request and len(state['receipts'])==len(commands)
    result = {k:state[k] for k in ('hash','science_hash','parameter_sha256','protocol','receipts','outcome')}
    result.update(first=digest(first), second=digest(second))
    print(name, result['first'], [(r['id'],r['status']) for r in result['receipts']],flush=True)
    return state, result


def decisions(state):
    counts=Counter()
    gates=Counter()
    last_switch={}
    short=[]
    for item in state['trace']:
        assert {p['polity_id'] for p in item['ai']}==set(range(2,7))
        for p in item['ai']:
            key=p['polity_id']
            q=p['quarter']
            assert q==item['q']
            gates[p['rationale'].split('(')[0]]+=1
            counts['evaluations']+=1
            counts['candidates']+=len(p['candidates'])
            if p['previous_stance']!=p['chosen_stance']:
                emergency=p['emergency_override']
                counts['emergency_switches' if emergency else 'other_switches']+=1
                if not emergency and key in last_switch and q-last_switch[key]<4:
                    short.append([key,q,last_switch[key],p['rationale']])
                last_switch[key]=q
    return dict(counts=counts, gates=gates, non_emergency_changes_under_four=short)


report={'native_sha256':digest(EXE.read_bytes()),'routes':{},'seeds':{}}
anchor=None
for name,args in ROUTES.items():
    state,report['routes'][name]=run(name,*args)
    if args[0]=='granary_crisis':
        trace=[(t['science'],h['ledger']) for t,h in zip(state['trace'],state['history'])]
        if anchor is None:
            anchor=trace
        assert anchor==trace
        assert state['history'][305]['grain_g']==6703460
report['common_crisis_quarters']=len(anchor)
for seed in range(SEED,SEED+10):
    state,info=run(str(seed),'agriculture',1,100,[],seed)
    report['seeds'][seed]={**info,**decisions(state)}
(OUT/'checks.json').write_text(json.dumps(report,indent=2,ensure_ascii=False))
print('matched all independent process pairs')
