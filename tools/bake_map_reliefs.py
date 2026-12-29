"""Orthographic 2.5D cartographic reliefs from the project's editable OBJ / MTL.
Run with NumPy and Pillow. Deterministic supersampling, no game random stream.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / 'godot-pre/assets/packs'
SRC = ROOT / 'v3_models'
OUT = ROOT / 'map_reliefs'
OUT.mkdir(exist_ok=True)
materials = {}
for line in (SRC / 'stage1_materials.mtl').read_text().splitlines():
    if line.startswith("newmtl "):
        key = line.split()[1]
    if line.startswith("Kd "):
        materials[key] = np.array(line.split()[1:], float)
def unit(v):
    return v / np.linalg.norm(v)
def bake(path):
    points, faces = [], []
    for line in path.read_text().splitlines():
        if line.startswith("v "):
            points.append(list(map(float, line.split()[1:])))
        if line.startswith("usemtl "):
            color = materials[line.split()[1]]
        if line.startswith("f "):
            faces.append(([int(i.split('/')[0])-1 for i in line.split()[1:]], color))
    vertices = np.array(points)
    camera = unit(np.array([.63, .66, 1.]))
    right = unit(np.cross([0,1,0], camera))
    screen = vertices @ np.stack([right, np.cross(right,camera), camera], axis=1)
    scale = 660 / np.ptp(screen[:,:2],axis=0).max()
    screen *= scale
    screen[:,:2] += 384 - (screen[:,:2].min(axis=0)+screen[:,:2].max(axis=0))/2
    depth = np.full((768,768),-np.inf)
    pixels = np.zeros((768,768,4), dtype=np.uint8)
    for ids, albedo in faces:
        a,b,c = screen[ids]
        normal = np.cross(b-a,c-a)
        if abs(normal[2]) < 1e-7:
            continue
        norm = unit(normal) * np.sign(normal[2])
        shade = .53 + .72 * max(0, norm @ unit(np.array([-.55,-.84,.46])))
        rgb = np.clip((albedo*shade*[1.12,1.04,.94]+[.05,.04,.04])*255,0,255)
        x0,y0 = np.floor(np.min([a,b,c],axis=0)[:2]).astype(int)
        x1,y1 = np.ceil(np.max([a,b,c],axis=0)[:2]).astype(int)
        y,x = np.mgrid[y0:y1,x0:x1]
        u=((x-a[0])*(c[1]-a[1])-(y-a[1])*(c[0]-a[0]))/normal[2]
        v=((y-a[1])*(b[0]-a[0])-(x-a[0])*(b[1]-a[1]))/normal[2]
        z=a[2]+u*(b[2]-a[2])+v*(c[2]-a[2])
        d=depth[y0:y1,x0:x1]
        mask=(u>=0)&(v>=0)&(u+v<=1)&(z>d)
        d[mask]=z[mask]
        pixels[y0:y1,x0:x1][mask]=[*rgb,255]
    relief=Image.fromarray(pixels)
    edge=relief.getchannel('A').filter(ImageFilter.MaxFilter(13))
    base=Image.new("RGBA",relief.size,(45,35,24))
    base.putalpha(edge)
    base.alpha_composite(relief)
    assert relief.getbbox()
    base.resize((192,192),Image.Resampling.LANCZOS).save(OUT/(path.stem+".png"))
for model in sorted(SRC.glob('*.obj')):
    bake(model)
