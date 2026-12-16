"""Find existing, live event windows without editing a science setting or one observation."""
import sys, json, subprocess
from pathlib import Path
def run(binary,start,end,output):
    rows=[]
    for seed in range(start,end+1):
        spec=dict(scenario='autonomy',turns=200,seed=seed,player=1,commands=[])
        x=json.loads(subprocess.check_output([binary,json.dumps(spec)]))
        events=[{'q':t['q'],'kind':s['kind'],'owner':s['polity_id'],'id':s['id']} for t in x['trace'] for s in t['situations'] if s['phase']=='Escalating']
        rows.append({'seed':seed,'script':spec['scenario'],'digest':x['hash'],'science':x['science_hash'],'escalating':events[:12]})
        if events or seed%10==0:print(seed,len(events),events[:1],flush=True)
    output.write_text(json.dumps(rows,indent=2)+'\n')
if __name__=="__main__":
    run(sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),Path(sys.argv[4]))
