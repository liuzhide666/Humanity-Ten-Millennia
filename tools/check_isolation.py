"""Compare each page as ordered events and quarters, ignoring only transport pagination."""
import json, sys, pathlib
from decimal import Decimal
def parse(s):
    return json.loads(s,parse_float=Decimal)
def check(a,b,path):
    if type(a)==type(b) and isinstance(a,dict) and a.keys()==b.keys():
        for k in a: check(a[k],b[k],path+'.'+k)
    elif type(a)==type(b) and isinstance(a,list) and len(a)==len(b):
        for i,(x,y) in enumerate(zip(a,b)):check(x,y,f'{path}[{i}]')
    elif type(a)!=type(b) or a!=b or (isinstance(a,Decimal) and a.is_signed()!=b.is_signed()):
        raise ValueError(f'first difference {path} {str(a)[:100]} {str(b)[:100]}')
ref=parse(pathlib.Path(sys.argv[1]).read_bytes())
seen=set()
for directory in sys.argv[2:]:
    p=pathlib.Path(directory)
    proof=parse((p/'proof.json').read_bytes())
    seen.add(proof['renderer'])
    assert not proof['failures']
    for key in ('tick','rng_streams'):
        assert proof['audit'][key]==int(proof['audit'][key])
        proof['audit'][key]=int(proof['audit'][key])
    check(ref['audit'],proof['audit'],'audit')
    qs=[];events=[]
    with (p/'proof-journal.jsonl').open('rb') as f:
        header=parse(next(f))
        for line in f:
            page=parse(line)['data']
            qs.extend(page['quarters']);events.extend(page['events'])
            assert (len(qs),len(events))==(page['next_quarter'],page['next_event'])
    assert len(qs)==2000 and len(events)==3
    check(ref['journal']['events'],events,'events')
    check(ref['journal']['quarters'],qs,'quarters')
    print(proof['renderer'],len(qs),len(events),proof['audit'])
assert seen=={'gl_compatibility','forward_plus'}
