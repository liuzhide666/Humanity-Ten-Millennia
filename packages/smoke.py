"""Run only in a disposable CI workspace after assemble.py has checked the SHA."""
from pathlib import Path
import zipfile, sys, subprocess, json
system=sys.argv[1]
if system not in ('Windows','Linux'): raise ValueError(system)
root=Path(f'HTM_0.1.1_{system}_x64')
if root.exists(): raise FileExistsError(root)
with zipfile.ZipFile(str(root)+'.zip') as z: z.extractall('.')
exe=(root/('Humanity.exe' if system=='Windows' else 'Humanity')).resolve()
exe.chmod(0o755)
log=Path('smoke.log').resolve()
subprocess.run([str(exe),'--headless','--log-file',str(log),'--','--htm-qa-export'],cwd=root,timeout=160,check=True)
result=next(json.loads(line) for line in log.read_text(encoding='utf-8').splitlines() if line.startswith('{"audit"'))
if not (result['pass'] and result['platform']==system and result['received']==2000 and result['native_loaded'] and result['audit']['rng_streams']==24000):
    raise ValueError(result)
print(result)
