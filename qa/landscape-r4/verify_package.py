"""Read GitHub artifact and matching evidence without running or extracting the game."""
import hashlib
import json
from io import BytesIO
from pathlib import Path
import sys
from zipfile import ZipFile


def sha(data):
    return hashlib.sha256(data).hexdigest()


def verify(game, evidence):
    with ZipFile(evidence) as logs:
        proof = json.loads(logs.read('package-proof.json'))
    print('Outer archive',sha(Path(game).read_bytes()))
    with ZipFile(game) as outer:
        archive, = [n for n in outer.namelist() if n.endswith('.zip')]
        digest, name = outer.read(archive+'.sha256').decode().split()
        data = outer.read(archive)
        if name != archive or digest != sha(data):
            raise ValueError('Bad package checksum')
        print(name, digest)
    with ZipFile(BytesIO(data)) as package:
        root = Path(name).stem + '/'
        if package.testzip() is not None or not proof['pass']:
            raise ValueError('ZIP or runtime failure')
        for filename, digest in proof['files'].items():
            if sha(package.read(root+filename)) != digest:
                raise ValueError(filename + ' did not match the tested file')
            print('MATCH', filename)
        pck = package.read(root+'Humanity.pck')
        for asset in ['ford.glb','pass.glb','stores.glb','village.glb','relief.webp']:
            if ('packs/shanhe/'+asset).encode() not in pck:
                raise ValueError(asset + ' import path missing from pack')
            print('PCK reference', asset)
        print('Checks passed',proof['platform'])


if __name__=='__main__':
    verify(*sys.argv[1:])
