"""Rebuild one unmodified offline test ZIP. No network, no global installs."""
from pathlib import Path
import hashlib
import json
import os
import sys
import tempfile
import zipfile

HERE=Path(__file__).resolve().parent
def assemble(platform):
    package=json.loads((HERE/"archives.json").read_text("utf8"))[platform]
    dest=HERE/package["file"]
    if dest.exists() or dest.is_symlink():
        if not dest.is_symlink() and dest.is_file() and hashlib.sha256(dest.read_bytes()).hexdigest()==package["sha256"]:
            return dest
        raise FileExistsError("Move unexpected file away first: "+str(dest))
    with tempfile.TemporaryDirectory(dir=HERE) as root:
        stage=Path(root)/dest.name
        sha=hashlib.sha256()
        with stage.open("xb") as writer:
            for block in package["parts"]:
                data=(HERE/block["file"]).read_bytes()
                if len(data)!=block["bytes"] or hashlib.sha256(data).hexdigest()!=block["sha256"]:
                    raise ValueError(block["file"])
                writer.write(data)
                sha.update(data)
        if sha.hexdigest()!=package["sha256"] or stage.stat().st_size!=package["size"]:
            raise ValueError("unexpected output digest")
        with zipfile.ZipFile(stage) as z:
            if z.testzip() is not None or len(set(z.namelist()))!=141:
                raise ValueError("damaged archive")
            for row in z.read("SHA256SUMS").decode().splitlines():
                digest,member=row.split("  ./",1)
                if hashlib.sha256(z.read(member)).hexdigest()!=digest:
                    raise ValueError(member)
        os.link(stage,dest)
    return dest

if __name__=="__main__":
    platform=sys.argv[1] if len(sys.argv)>1 else ("Windows" if os.name=="nt" else "Linux")
    print(assemble(platform))
