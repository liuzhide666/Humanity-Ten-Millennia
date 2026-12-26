#!/usr/bin/env python3
"""Procedural source vs shipped GLBs. Extents include posts, pots, braces and decking."""
from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib,json,sys,shutil,subprocess,struct
ROOT=Path(__file__).resolve().parents[1]/"godot-pre/assets/packs/valley_012"
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def winding():
    # Normals in glTF are read independently of texture checks. Top faces on the
    # caps should point up and each closed primitive must have positive signed volume.
    import runpy
    generator=runpy.run_path(str(ROOT/"src/generate_valley_assets.py"))
    maker=generator['MeshBuilder']
    failures=[]
    for kind,args in [
        ("box",(0,1,0,2,2,2)), ("frustum",(0,0,0,1,0.5,2,10)),
        ("frustum",(0,0,0,1,0,2,10)), ("faceted_rock",(0,0,0,1,1,1,5))]:
        m=maker("probe")
        m.register_material("test","#937854")
        getattr(m,"add_"+kind)("test",*args)
        pts,normals,indices=m.primitives["test"]
        volume=0
        for i in range(0,len(indices),3):
            (ax,ay,az),(bx,by,bz),(cx,cy,cz)=[pts[j] for j in indices[i:i+3]]
            volume+=(ax*(by*cz-bz*cy)+ay*(bz*cx-bx*cz)+az*(bx*cy-by*cx))/6
        print("ORIENTATION",kind,round(volume,5))
        if volume<=0 or not all(n[1]<0 for n,p in zip(normals,pts) if p==(0,0,0)):failures.append(kind)
    assert not failures, ("inward normals",failures)

def main():
    winding()
    manifest=json.loads((ROOT/"manifest.json").read_text())
    with TemporaryDirectory() as tmp:
        d=Path(tmp)
        (d/"src").mkdir();(d/"models").mkdir()
        script=d/"src/generate_valley_assets.py"
        shutil.copyfile(ROOT/"src/generate_valley_assets.py",script)
        subprocess.run([sys.executable,str(script)],check=True)
        assert digest(d/"manifest.json")==digest(ROOT/"manifest.json")
        assert manifest["asset_count"]==19
        count=0
        for spec in manifest["assets"]:
            name=spec["file"]
            p=ROOT/"models"/name
            assert digest(d/"models"/name)==digest(p)==spec["sha256"]
            b=p.read_bytes()
            _,v,n,k,_=struct.unpack_from("<4sIIII",b)
            assert v==2 and len(b)==n
            obj=json.loads(b[20:20+k])
            assert len(obj["meshes"])==1
            used={obj["materials"][item["material"]]["name"] for item in obj["meshes"][0]["primitives"]}
            if name in {"workshop.glb","longhouse.glb","round_house.glb"}:
                assert "fired_clay" in used and "dark_glaze" in used, (name,"missing pottery")
            if name=="wooden_bridge.glb": assert "pale_plank" in used
            if name=="reed_clump.glb": assert "reed_flower" in used
            if name=="granary_shed.glb": assert "reed_olive" in used
            if name=="semi_subterranean.glb":assert "stone_slate" in used
            assert min(spec["bounds_min"][1],0)>-0.95
            count+=spec['triangles']
            print(name,spec["triangles"],'triangles',digest(p))
        assert count==manifest["total_triangles"] and count<=5200
        print('REPRODUCED',count,'triangles, 19 model bytes and material identities; no claim of final art.')
if __name__=="__main__":main()
