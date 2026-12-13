"""Restore one vetted 0.1.1 portable archive with Python 3.10+. Never overwrite files."""
import argparse
from pathlib import Path
import hashlib, zipfile, tempfile, os, shutil
p=argparse.ArgumentParser()
p.add_argument("platform",choices=["Windows","Linux"])
args=p.parse_args()
src=Path(__file__).resolve().parent
name=f"HTM_0.1.1_{args.platform}_x64.zip"
expected={s.split()[1]:s.split()[0] for s in (src/"SHA256SUMS.txt").read_text().splitlines()}[name]
out=Path.cwd()/name
h=hashlib.sha256()
with tempfile.TemporaryDirectory(dir=out.parent) as t:
    tmp=Path(t)/name
    with tmp.open("wb") as w:
        for i,f in enumerate(sorted(src.glob(name+".part*"))):
            if f.name!=name+f".part{i:02d}":
                raise ValueError("Unexpected segment "+f.name)
            data=f.read_bytes()
            h.update(data)
            w.write(data)
    if h.hexdigest()!=expected: raise ValueError("SHA-256 mismatch")
    with zipfile.ZipFile(tmp) as z:
        if z.testzip(): raise ValueError("Bad ZIP")
    with out.open("xb") as dst, tmp.open("rb") as s:
        shutil.copyfileobj(s,dst)
print(h.hexdigest(),out.name)
