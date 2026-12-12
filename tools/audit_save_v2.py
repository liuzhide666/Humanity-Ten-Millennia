"""Read-only external SAVE V2 verifier. Requires jsonschema and zstandard."""
import sys,sqlite3,json,hashlib,struct
from pathlib import Path
import jsonschema,zstandard

def sha(data):return hashlib.sha256(data).hexdigest()
def canon(x):return json.dumps(x,sort_keys=True,separators=(',',':'),ensure_ascii=True,allow_nan=False).encode('ascii')
def h(x):return sha(canon(x))
def check(test,detail):
    if not test:raise ValueError(detail)
def verify(db,validator,folder,world,g,tick,save_hash,file_hash):
    path=folder/f'world-{int(world)}'/f'{g:020}.ctmsnap'
    b=path.read_bytes()
    check(sha(b)==file_hash,'H_file')
    m,fmt,c,n=struct.unpack('<8sHHI',b[:16]);check((m,fmt,c)==(b'CTMSNAP\0',2,1) and 0<n<=65536,'prefix')
    header=json.loads(b[16:16+n]);frame=b[16+n:]
    details=zstandard.get_frame_parameters(frame)
    check(0<details.content_size<=536870912 and details.has_checksum and details.window_size<=134217728,'bounds')
    raw=zstandard.ZstdDecompressor().decompress(frame,allow_extra_data=False)
    data=json.loads(raw)
    check(raw==canon(data),'noncanonical')
    validator.validate(data)
    check(data.pop('H_save')==h(data)==save_hash,'H_save')
    for k in ['history','mods','commands']:check(h(data[k])==data['H_'+k],k)
    snap=data['snapshot'];x=h(snap['state']);model=h(snap['config']);hs=sha(f'{x}|{model}|{tick}'.encode())
    check(snap['hashes']==dict(H_X=x,H_M=model,H_snapshot=hs),'science')
    check(b[16:16+n]==canon(dict(world_id=world,generation_id=g,tick=tick,H_snapshot=hs,H_save=save_hash,uncompressed_size=len(raw))),'header')
    check(data['world_id']==world and data['tick']==snap['state']['quarter_index']==tick and data['generation_id']==g,'scope')
    check(data['seed']==str(snap['config']['world_seed']) and int(data['seed'])<2**64,'seed')
    commands=data['commands']
    check(commands==sorted(commands,key=lambda e:(e['command']['effective_quarter'],int(e['command']['command_id']))),'order')
    hist=data['history'];offset=0 if not hist['missing_ranges'] else hist['missing_ranges'][0]['end_exclusive']
    rows=db.execute("SELECT q,season,population,grain_g,h_snapshot,h_row FROM history WHERE id=? AND q<? ORDER BY q",(world,tick)).fetchall()
    check(len(rows)==len(hist['rows'])==tick-offset,'history')
    for j,(index,r) in enumerate(zip(rows,hist['rows'])):
        q=offset+j;l={k:int(v) for k,v in r['ledgers'].items()}
        check(index==(q,q%4,l['pop_after'],l['grain_after_g'],r['H_snapshot'],h(r)),'SQL history')
        check(r['quarter']==q and r['row']['season']==q%4 and l['pop_before']+l['births']-l['deaths']==l['pop_after'],'population')
        check(l['grain_before_g']+l['produced_g']-l['consumed_g']-l['spoiled_g']==l['grain_after_g'],'grain')
    if rows:check(rows[-1][4]==hs,'final quarter')
    return dict(world=world,generation=g,tick=tick,history_rows=len(rows),H_snapshot=hs,H_file=file_hash,H_save=save_hash)
if __name__=='__main__':
    schema=json.loads((Path(__file__).resolve().parents[1]/'qa/save-v2.schema.json').read_bytes())
    jsonschema.Draft202012Validator.check_schema(schema)
    validator=jsonschema.Draft202012Validator(schema)
    for directory in sys.argv[1:]:
        path=Path(directory)
        db=sqlite3.connect((path/'vault.sqlite').resolve().as_uri()+'?mode=ro&immutable=1',uri=True)
        check(not (path/'vault.sqlite-wal').exists() or (path/'vault.sqlite-wal').stat().st_size==0,'use a checkpointed offline copy')
        check(not db.execute('PRAGMA foreign_key_check').fetchall(),'foreign key')
        for row in db.execute("SELECT id,g,tick,h_save,h_file FROM generations WHERE (id,g) NOT IN (SELECT id,g FROM retired) ORDER BY id,g"):
            print(json.dumps({'path':str(path),**verify(db,validator,path,*row)}),flush=True)
        db.close()
