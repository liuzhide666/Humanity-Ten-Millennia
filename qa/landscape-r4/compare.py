"""Compare the Linux and Windows evidence archives and the actual window captures.
Requires Pillow. Call with absolute paths to unmodified GitHub Actions evidence zips.
"""
from pathlib import Path
import hashlib
import json
import sys
from zipfile import ZipFile
from io import BytesIO
from PIL import Image, ImageChops

def require(ok, msg):
    if not ok:
        raise ValueError(msg)

def verify(path, osname):
    print(osname, hashlib.sha256(Path(path).read_bytes()).hexdigest())
    def read(name):
        return json.loads(z.read(name))
    with ZipFile(path) as z:
        require(z.testzip() is None, 'CRC')
        proof = read('package-proof.json')
        require(proof['platform'] == osname and proof['native_loaded']
                and not proof['is_editor'] and proof['display']=='headless'
                and proof['pass'] and proof['received']==2000, 'runtime')
        require(read('smoke-fast-proof.json')['pass'], 'startup')
        native = z.read('front-native.log').decode('utf8').splitlines()
        require(sum(l.startswith('PASS ') for l in native)==81 and 'failures=0' in native, 'front')
        print('native assertions 81, packaged headless quarters', proof['received'])
        soak = z.read("front-soak.log").decode("utf8").splitlines()
        require("failures=0" in soak and "R3 quarters=24000" in soak, "campaign soak")
        print("\n".join(soak[-4:]))
        print(z.read('front-harvest.log').decode('utf8').strip().splitlines()[-1])
        for name, digest in proof['files'].items():
            print(digest, name)
        if osname=='Linux':
            frames = sorted(p for p in z.namelist() if p.startswith('front-frames/') and p.endswith('.png'))
            require(len(frames)==16, 'frame count')
            for name in frames:
                raw = z.read(name)
                require(Image.open(BytesIO(raw)).size == (1366,768), name)
                if int(Path(name).name[:2])>=7:
                    require((Path(__file__).parent / 'captures' / Path(name).name).read_bytes()==raw, name)
            def cut(i):
                return Image.open(BytesIO(z.read(frames[i-1]))).convert('RGB').crop((590,265,770,390))
            # Sample just the map subject. Do not infer actual orders from pixels.
            for i in [12,13,14]:
                delta = ImageChops.difference(cut(i),cut(i+1)).convert('L')
                changed = sum(delta.histogram()[16:])
                print('center crop', i, i+1, 'changed pixels (absolute RGB difference luma >=16)', changed)
                require(changed>250, 'no visible change')
        replays = read("replay-summary.json")
        require(len(replays)==4 and all(r["two_independent_processes"] for r in replays.values()), "replay evidence")
        print("replayed", {k:v["quarter"] for k,v in replays.items()})
        return proof['audit'], read('replay-summary.json'), read('epoch_routes.json')

linux = verify(sys.argv[1], 'Linux')
windows = verify(sys.argv[2], 'Windows')
for a,b,name in zip(linux, windows, ['science audit','replay summary','epoch routes']):
    require(a==b, name)
    print(name, 'matches')
