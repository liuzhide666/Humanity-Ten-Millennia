"""Orthographic 2.5D cartographic reliefs baked directly from uncompressed GLB models.
Run with NumPy and Pillow. Deterministic supersampling, no game random stream.
"""
from __future__ import annotations

import json
from pathlib import Path
import struct

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / "godot-pre/assets/packs"
SRC = ROOT / "v3_models"
OUT = ROOT / "map_reliefs"
OUT.mkdir(exist_ok=True)


def unit(v: np.ndarray) -> np.ndarray:
    n = np.linalg.norm(v)
    return v / n if n > 1e-12 else v


def linear_to_srgb(rgb: np.ndarray) -> np.ndarray:
    c = np.clip(rgb, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * (c ** (1.0 / 2.4)) - 0.055)


def load_glb_triangles(path: Path) -> tuple[np.ndarray, list[tuple[list[int], np.ndarray]]]:
    raw = path.read_bytes()
    magic, version, total_len = struct.unpack_from("<4sII", raw, 0)
    if magic != b"glTF" or version != 2 or total_len != len(raw):
        raise ValueError(f"Invalid GLB header: {path.name}")
    json_len, json_type = struct.unpack_from("<I4s", raw, 12)
    if json_type != b"JSON":
        raise ValueError(f"Missing JSON chunk: {path.name}")
    gltf = json.loads(raw[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    bin_len, bin_type = struct.unpack_from("<I4s", raw, bin_off)
    if bin_type != b"BIN\x00":
        raise ValueError(f"Missing BIN chunk: {path.name}")
    bin_data = raw[bin_off + 8 : bin_off + 8 + bin_len]

    all_verts: list[np.ndarray] = []
    faces: list[tuple[list[int], np.ndarray]] = []
    offset = 0
    materials = gltf.get("materials", [])
    for prim in gltf["meshes"][0]["primitives"]:
        pacc = gltf["accessors"][prim["attributes"]["POSITION"]]
        pbv = gltf["bufferViews"][pacc["bufferView"]]
        pts = np.frombuffer(bin_data, dtype="<f4", count=pacc["count"] * 3, offset=pbv["byteOffset"]).reshape((-1, 3))
        iacc = gltf["accessors"][prim["indices"]]
        ibv = gltf["bufferViews"][iacc["bufferView"]]
        idtype = "<u4" if iacc["componentType"] == 5125 else "<u2"
        inds = np.frombuffer(bin_data, dtype=idtype, count=iacc["count"], offset=ibv["byteOffset"]).reshape((-1, 3))
        mat = materials[prim["material"]]
        lin_rgba = np.array(mat["pbrMetallicRoughness"]["baseColorFactor"][:3], dtype=float)
        albedo = linear_to_srgb(lin_rgba)
        all_verts.append(pts.astype(float))
        for tri in inds:
            faces.append(([int(tri[0]) + offset, int(tri[1]) + offset, int(tri[2]) + offset], albedo))
        offset += len(pts)

    return np.vstack(all_verts), faces


def bake(path: Path) -> None:
    vertices, faces = load_glb_triangles(path)
    camera = unit(np.array([0.63, 0.66, 1.0]))
    right = unit(np.cross([0, 1, 0], camera))
    screen = vertices @ np.stack([right, np.cross(right, camera), camera], axis=1)
    scale = 660.0 / np.ptp(screen[:, :2], axis=0).max()
    screen *= scale
    screen[:, :2] += 384.0 - (screen[:, :2].min(axis=0) + screen[:, :2].max(axis=0)) / 2.0
    depth = np.full((768, 768), -np.inf)
    pixels = np.zeros((768, 768, 4), dtype=np.uint8)
    light_dir = unit(np.array([-0.55, -0.84, 0.46]))
    for ids, albedo in faces:
        a, b, c = screen[ids]
        normal = np.cross(b - a, c - a)
        if abs(normal[2]) < 1e-7:
            continue
        norm = unit(normal) * np.sign(normal[2])
        shade = 0.53 + 0.72 * max(0.0, float(norm @ light_dir))
        rgb = np.clip((albedo * shade * [1.12, 1.04, 0.94] + [0.05, 0.04, 0.04]) * 255.0, 0, 255)
        x0, y0 = np.maximum(0, np.floor(np.min([a, b, c], axis=0)[:2]).astype(int))
        x1, y1 = np.minimum(768, np.ceil(np.max([a, b, c], axis=0)[:2]).astype(int))
        if x1 <= x0 or y1 <= y0:
            continue
        y, x = np.mgrid[y0:y1, x0:x1]
        u = ((x - a[0]) * (c[1] - a[1]) - (y - a[1]) * (c[0] - a[0])) / normal[2]
        v = ((y - a[1]) * (b[0] - a[0]) - (x - a[0]) * (b[1] - a[1])) / normal[2]
        z = a[2] + u * (b[2] - a[2]) + v * (c[2] - a[2])
        d = depth[y0:y1, x0:x1]
        mask = (u >= 0) & (v >= 0) & (u + v <= 1) & (z > d)
        d[mask] = z[mask]
        pixels[y0:y1, x0:x1][mask] = [*rgb, 255]
    relief = Image.fromarray(pixels)
    edge = relief.getchannel("A").filter(ImageFilter.MaxFilter(13))
    base = Image.new("RGBA", relief.size, (45, 35, 24))
    base.putalpha(edge)
    base.alpha_composite(relief)
    assert relief.getbbox()
    out_file = OUT / (path.stem + ".png")
    base.resize((192, 192), Image.Resampling.LANCZOS).save(out_file)
    print(f"[relief] {out_file.name}")


def main() -> int:
    models = sorted(SRC.glob("*.glb"))
    if not models:
        raise SystemExit(f"No .glb models found in {SRC}")
    for model in models:
        bake(model)
    stale = OUT / "ziggurat_temple.png"
    if stale.exists():
        stale.unlink()
        print(f"[relief] removed stale {stale.name}")
    print(f"DONE baked {len(models)} relief icons -> {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
