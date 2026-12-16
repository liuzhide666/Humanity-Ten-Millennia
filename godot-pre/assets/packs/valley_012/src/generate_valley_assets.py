#!/usr/bin/env python3
"""Procedural glTF 2.0 (.glb) 3D asset generator for 《文明纪元》V0.1.2「河谷诸邦」.

Generates archaeological-naturalism Neolithic/river-valley architectural & natural props
with valid binary glTF 2.0 structure (magic, version 2, JSON + BIN chunks, normals,
exact POSITION min/max, PBR metallic-roughness materials, ground-plane y=0 pivots).

License: CC0-1.0 (Original procedural geometry authored for HTM V0.1.2 Track C1).
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import struct
from pathlib import Path
from typing import Dict, List, Tuple

Vec3 = Tuple[float, float, float]


class MeshBuilder:
    """Multi-material triangle mesh builder exporting strict glTF 2.0 (.glb)."""

    def __init__(self, name: str) -> None:
        self.name = name
        # material_name -> (rgba, roughness, metallic)
        self.materials: Dict[str, Tuple[Tuple[float, float, float, float], float, float]] = {}
        # material_name -> (positions, normals, indices)
        self.primitives: Dict[str, Tuple[List[Vec3], List[Vec3], List[int]]] = {}

    def register_material(
        self,
        mat_name: str,
        hex_rgb: str,
        roughness: float = 0.88,
        metallic: float = 0.0,
    ) -> None:
        h = hex_rgb.lstrip("#")
        r = int(h[0:2], 16) / 255.0
        g = int(h[2:4], 16) / 255.0
        b = int(h[4:6], 16) / 255.0
        # Convert sRGB to linear for glTF 2.0 baseColorFactor
        def srgb_to_lin(c: float) -> float:
            return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

        self.materials[mat_name] = (
            (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0),
            roughness,
            metallic,
        )
        if mat_name not in self.primitives:
            self.primitives[mat_name] = ([], [], [])

    def _add_tri(self, mat_name: str, a: Vec3, b: Vec3, c: Vec3) -> None:
        ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
        nx = uy * vz - uz * vy
        ny = uz * vx - ux * vz
        nz = ux * vy - uy * vx
        length = math.sqrt(nx * nx + ny * ny + nz * nz)
        if length < 1e-9:
            return
        n = (nx / length, ny / length, nz / length)
        pos, nrm, idx = self.primitives[mat_name]
        base = len(pos)
        pos.extend([a, b, c])
        nrm.extend([n, n, n])
        idx.extend([base, base + 1, base + 2])

    def add_quad(self, mat_name: str, a: Vec3, b: Vec3, c: Vec3, d: Vec3) -> None:
        self._add_tri(mat_name, a, b, c)
        self._add_tri(mat_name, a, c, d)

    def add_box(
        self,
        mat_name: str,
        cx: float,
        cy: float,
        cz: float,
        sx: float,
        sy: float,
        sz: float,
    ) -> None:
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        x0, x1 = cx - hx, cx + hx
        y0, y1 = cy - hy, cy + hy
        z0, z1 = cz - hz, cz + hz
        # +Y top
        self.add_quad(mat_name, (x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0))
        # -Y bottom
        self.add_quad(mat_name, (x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1))
        # +Z front
        self.add_quad(mat_name, (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))
        # -Z back
        self.add_quad(mat_name, (x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0))
        # +X right
        self.add_quad(mat_name, (x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1))
        # -X left
        self.add_quad(mat_name, (x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0))

    def add_frustum(
        self,
        mat_name: str,
        cx: float,
        y0: float,
        cz: float,
        r0: float,
        r1: float,
        height: float,
        segments: int = 10,
        cap_bottom: bool = True,
        cap_top: bool = True,
    ) -> None:
        y1 = y0 + height
        ring0: List[Vec3] = []
        ring1: List[Vec3] = []
        for i in range(segments):
            ang = 2.0 * math.pi * i / segments
            ca, sa = math.cos(ang), math.sin(ang)
            ring0.append((cx + r0 * ca, y0, cz + r0 * sa))
            ring1.append((cx + r1 * ca, y1, cz + r1 * sa))
        for i in range(segments):
            j = (i + 1) % segments
            if r1 > 1e-5:
                self.add_quad(mat_name, ring0[i], ring1[i], ring1[j], ring0[j])
            else:
                self._add_tri(mat_name, ring0[j], ring0[i], (cx, y1, cz))
            if cap_bottom and r0 > 1e-5:
                self._add_tri(mat_name, (cx, y0, cz), ring0[i], ring0[j])
            if cap_top and r1 > 1e-5:
                self._add_tri(mat_name, (cx, y1, cz), ring1[j], ring1[i])

    def add_gable_roof(
        self,
        mat_name: str,
        cx: float,
        y0: float,
        cz: float,
        width_x: float,
        length_z: float,
        roof_h: float,
    ) -> None:
        hx, hz = width_x * 0.5, length_z * 0.5
        y1 = y0 + roof_h
        # Slopes
        self.add_quad(
            mat_name,
            (cx - hx, y0, cz + hz),
            (cx, y1, cz + hz),
            (cx, y1, cz - hz),
            (cx - hx, y0, cz - hz),
        )
        self.add_quad(
            mat_name,
            (cx, y1, cz + hz),
            (cx + hx, y0, cz + hz),
            (cx + hx, y0, cz - hz),
            (cx, y1, cz - hz),
        )
        # Gable triangles
        self._add_tri(mat_name, (cx - hx, y0, cz + hz), (cx + hx, y0, cz + hz), (cx, y1, cz + hz))
        self._add_tri(mat_name, (cx + hx, y0, cz - hz), (cx - hx, y0, cz - hz), (cx, y1, cz - hz))

    def add_faceted_rock(
        self,
        mat_name: str,
        cx: float,
        y0: float,
        cz: float,
        rx: float,
        ry: float,
        rz: float,
        seed: int = 1,
    ) -> None:
        # Low-poly irregular octo-prism rock grounded at y0
        rings = [
            (y0, 0.72),
            (y0 + ry * 0.42, 1.0),
            (y0 + ry * 0.84, 0.62),
        ]
        segs = 7
        pts: List[List[Vec3]] = []
        for ri, (yy, scale) in enumerate(rings):
            ring: List[Vec3] = []
            for i in range(segs):
                ang = 2.0 * math.pi * i / segs + ri * 0.25
                jitter = 0.84 + 0.30 * math.sin(seed * 7.1 + i * 2.3 + ri * 1.9)
                ring.append(
                    (
                        cx + math.cos(ang) * rx * scale * jitter,
                        yy,
                        cz + math.sin(ang) * rz * scale * jitter,
                    )
                )
            pts.append(ring)
        apex = (cx + 0.05 * rx * math.sin(seed), y0 + ry, cz)
        base_c = (cx, y0, cz)
        for i in range(segs):
            j = (i + 1) % segs
            self._add_tri(mat_name, base_c, pts[0][i], pts[0][j])
            self.add_quad(mat_name, pts[0][i], pts[1][i], pts[1][j], pts[0][j])
            self.add_quad(mat_name, pts[1][i], pts[2][i], pts[2][j], pts[1][j])
            self._add_tri(mat_name, pts[2][j], pts[2][i], apex)

    def export_glb(self, out_path: Path) -> Dict[str, object]:
        bin_buf = bytearray()
        buffer_views = []
        accessors = []
        gltf_materials = []
        gltf_primitives = []

        mat_index_map: Dict[str, int] = {}
        total_verts = 0
        total_tris = 0
        overall_min = [float("inf"), float("inf"), float("inf")]
        overall_max = [float("-inf"), float("-inf"), float("-inf")]

        def pad4() -> None:
            rem = len(bin_buf) % 4
            if rem:
                bin_buf.extend(b"\x00" * (4 - rem))

        for mat_name, (pos, nrm, idx) in self.primitives.items():
            if not idx:
                continue
            if mat_name not in mat_index_map:
                rgba, rough, metal = self.materials[mat_name]
                mat_index_map[mat_name] = len(gltf_materials)
                gltf_materials.append(
                    {
                        "name": mat_name,
                        "pbrMetallicRoughness": {
                            "baseColorFactor": [round(x, 6) for x in rgba],
                            "metallicFactor": metal,
                            "roughnessFactor": rough,
                        },
                        "doubleSided": False,
                    }
                )

            pmin = [min(v[k] for v in pos) for k in range(3)]
            pmax = [max(v[k] for v in pos) for k in range(3)]
            for k in range(3):
                overall_min[k] = min(overall_min[k], pmin[k])
                overall_max[k] = max(overall_max[k], pmax[k])
            total_verts += len(pos)
            total_tris += len(idx) // 3

            # Positions
            pad4()
            pos_off = len(bin_buf)
            for v in pos:
                bin_buf.extend(struct.pack("<3f", *v))
            pos_len = len(bin_buf) - pos_off
            pos_bv = len(buffer_views)
            buffer_views.append(
                {"buffer": 0, "byteOffset": pos_off, "byteLength": pos_len, "target": 34962}
            )
            pos_acc = len(accessors)
            accessors.append(
                {
                    "bufferView": pos_bv,
                    "componentType": 5126,
                    "count": len(pos),
                    "type": "VEC3",
                    "min": [round(x, 6) for x in pmin],
                    "max": [round(x, 6) for x in pmax],
                }
            )

            # Normals
            pad4()
            nrm_off = len(bin_buf)
            for n in nrm:
                bin_buf.extend(struct.pack("<3f", *n))
            nrm_len = len(bin_buf) - nrm_off
            nrm_bv = len(buffer_views)
            buffer_views.append(
                {"buffer": 0, "byteOffset": nrm_off, "byteLength": nrm_len, "target": 34962}
            )
            nrm_acc = len(accessors)
            accessors.append(
                {
                    "bufferView": nrm_bv,
                    "componentType": 5126,
                    "count": len(nrm),
                    "type": "VEC3",
                }
            )

            # Indices (UNSIGNED_SHORT if <= 65535 else UNSIGNED_INT)
            pad4()
            idx_off = len(bin_buf)
            use_u32 = len(pos) > 65535
            for ii in idx:
                bin_buf.extend(struct.pack("<I" if use_u32 else "<H", ii))
            idx_len = len(bin_buf) - idx_off
            idx_bv = len(buffer_views)
            buffer_views.append(
                {"buffer": 0, "byteOffset": idx_off, "byteLength": idx_len, "target": 34963}
            )
            idx_acc = len(accessors)
            accessors.append(
                {
                    "bufferView": idx_bv,
                    "componentType": 5125 if use_u32 else 5123,
                    "count": len(idx),
                    "type": "SCALAR",
                }
            )

            gltf_primitives.append(
                {
                    "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc},
                    "indices": idx_acc,
                    "material": mat_index_map[mat_name],
                }
            )

        pad4()
        gltf = {
            "asset": {
                "version": "2.0",
                "generator": "HTM V0.1.2 Procedural Valley Asset Pipeline (CC0-1.0)",
            },
            "scene": 0,
            "scenes": [{"name": self.name, "nodes": [0]}],
            "nodes": [{"name": self.name, "mesh": 0}],
            "meshes": [{"name": self.name, "primitives": gltf_primitives}],
            "materials": gltf_materials,
            "accessors": accessors,
            "bufferViews": buffer_views,
            "buffers": [{"byteLength": len(bin_buf)}],
        }
        json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(json_bytes) % 4 != 0:
            json_bytes += b" "

        total_length = 12 + 8 + len(json_bytes) + 8 + len(bin_buf)
        header = struct.pack("<4sII", b"glTF", 2, total_length)
        chunk0 = struct.pack("<I4s", len(json_bytes), b"JSON") + json_bytes
        chunk1 = struct.pack("<I4s", len(bin_buf), b"BIN\x00") + bytes(bin_buf)

        out_path.parent.mkdir(parents=True, exist_ok=True)
        raw = header + chunk0 + chunk1
        out_path.write_bytes(raw)
        sha = hashlib.sha256(raw).hexdigest()
        return {
            "name": self.name,
            "file": out_path.name,
            "bytes": len(raw),
            "sha256": sha,
            "vertices": total_verts,
            "triangles": total_tris,
            "bounds_min": [round(x, 4) for x in overall_min],
            "bounds_max": [round(x, 4) for x in overall_max],
        }


def register_valley_palette(b: MeshBuilder) -> None:
    b.register_material("fired_clay", "#A6563A", roughness=0.87)
    b.register_material("dark_glaze", "#392F24", roughness=0.87)  # shadow inside unglazed earthenware
    b.register_material("pale_plank", "#A17A4C", roughness=0.85)
    b.register_material("reed_flower", "#B78859", roughness=0.91)
    b.register_material("rammed_earth", "#9E8464", roughness=0.94)
    b.register_material("dark_loam", "#6D5B45", roughness=0.96)
    b.register_material("thatch", "#BFA46F", roughness=0.92)
    b.register_material("aged_timber", "#6E5239", roughness=0.88)
    b.register_material("stone_slate", "#7A7B75", roughness=0.90)
    b.register_material("clay_kiln", "#B16D4A", roughness=0.89)
    b.register_material("foliage_willow", "#5C7654", roughness=0.86)
    b.register_material("foliage_pine", "#3D5542", roughness=0.88)
    b.register_material("foliage_oak", "#6D8052", roughness=0.86)
    b.register_material("reed_olive", "#7A8759", roughness=0.89)
    b.register_material("grain_gold", "#C9A85B", roughness=0.91)


def build_all_assets(out_dir: Path) -> List[Dict[str, object]]:
    records: List[Dict[str, object]] = []

    def emit(name: str, category: str, fn) -> None:
        mb = MeshBuilder(name)
        register_valley_palette(mb)
        fn(mb)
        meta = mb.export_glb(out_dir / f"{name}.glb")
        meta["category"] = category
        records.append(meta)

    def pot(b: MeshBuilder, x: float, y: float, z: float, size: float = 1) -> None:
        # Open silhouette with a contrasting interior; one about 40 cm high in proxy scale.
        b.add_frustum("fired_clay", x, y, z, 0.10*size, 0.19*size, 0.21*size, 8, cap_top=False)
        b.add_frustum("fired_clay", x, y+0.21*size, z, 0.19*size, 0.11*size, 0.10*size, 8, False, False)
        b.add_frustum("fired_clay", x, y+0.31*size, z, 0.11*size, 0.14*size, 0.04*size, 8, False)
        b.add_frustum("dark_glaze", x, y+0.351*size, z, 0.094*size, 0.094*size, 0.004*size, 8, False)

    # --- 8 Base Neolithic Architecture Meshes ---
    def make_round_house(b: MeshBuilder) -> None:
        b.add_frustum("dark_loam", 0, 0.0, 0, 1.35, 1.30, 0.14, 12)
        b.add_frustum("rammed_earth", 0, 0.14, 0, 1.12, 1.05, 0.92, 12)
        b.add_frustum("thatch", 0, 0.98, 0, 1.38, 0.0, 1.05, 12, cap_top=False)
        b.add_box("aged_timber", 0.0, 0.50, 1.08, 0.42, 0.72, 0.14)

        pot(b, 0.58, 0.14, 1.01, 0.86)
        for side in (-1, 1):
            b.add_box("aged_timber", side*0.26, 0.51, 1.09, 0.06, 0.82, 0.09)
        b.add_box("pale_plank", 0, 0.94, 1.12, 0.71, 0.08, 0.13)
        b.add_frustum("aged_timber", 0, 1.99, 0, 0.10, 0.03, 0.18, 6)

    def make_longhouse(b: MeshBuilder) -> None:
        b.add_box("dark_loam", 0, 0.08, 0, 2.3, 0.16, 4.2)
        b.add_box("rammed_earth", 0, 0.68, 0, 2.0, 1.04, 3.8)
        b.add_gable_roof("thatch", 0, 1.15, 0, 2.5, 4.15, 1.05)
        for z in (-1.6, 0.0, 1.6):
            b.add_box("aged_timber", -1.04, 0.68, z, 0.14, 1.06, 0.14)
            b.add_box("aged_timber", 1.04, 0.68, z, 0.14, 1.06, 0.14)

        b.add_box("aged_timber", 0, 2.18, 0, 0.16, 0.13, 4.33)
        for side in (-1,1):
            b.add_box("aged_timber", side*1.10, 1.19, 0, 0.12, 0.12, 4.12)
        for k in range(5):
            b.add_box("aged_timber" if k%2 else "pale_plank", (k-2)*0.11, 0.64, 1.935, 0.10, 0.92, 0.06)
        pot(b, 0.62, 0.16, 1.92)

    def make_semi_subterranean(b: MeshBuilder) -> None:
        b.add_frustum("dark_loam", 0, 0.0, 0, 1.55, 1.25, 0.34, 10)
        b.add_frustum("thatch", 0, 0.30, 0, 1.36, 0.0, 0.92, 10, cap_top=False)
        b.add_box("aged_timber", 0.0, 0.36, 1.15, 0.48, 0.50, 0.40)

        for k in range(3):
            b.add_box("stone_slate", 0, 0.07+0.08*k, 1.48-0.11*k, 0.52, 0.13, 0.16)
        b.add_box("aged_timber", 0, 0.63, 1.15, 0.63, 0.09, 0.44)

    def make_granary_shed(b: MeshBuilder) -> None:
        for sx in (-0.65, 0.65):
            for sz in (-0.85, 0.85):
                b.add_frustum("aged_timber", sx, 0.0, sz, 0.10, 0.09, 0.62, 6)
        b.add_box("aged_timber", 0, 0.66, 0, 1.65, 0.10, 2.05)
        b.add_box("rammed_earth", 0, 1.18, 0, 1.48, 0.94, 1.82)
        b.add_gable_roof("thatch", 0, 1.62, 0, 1.92, 2.15, 0.72)

        # Winnowing mat, raised sill and a separate external ladder.
        b.add_box("reed_olive", 0, 1.15, 0.924, 0.58, 0.77, 0.042)
        b.add_box("aged_timber", 0, 2.33, 0, 0.13, 0.11, 2.19)
        for sx in (-0.2,0.2):
            b.add_box("aged_timber", sx, 0.37, 1.1, 0.055, 0.74, 0.06)
        for k in range(3):
            b.add_box("pale_plank", 0, 0.14+0.21*k, 1.11, 0.44, 0.067, 0.08)

    def make_threshing_floor(b: MeshBuilder) -> None:
        b.add_frustum("rammed_earth", 0, 0.0, 0, 2.10, 2.05, 0.10, 14)
        b.add_frustum("grain_gold", 0.45, 0.10, -0.30, 0.62, 0.0, 0.42, 8, cap_top=False)
        b.add_frustum("grain_gold", -0.55, 0.10, 0.40, 0.45, 0.0, 0.30, 8, cap_top=False)
        for i in range(6):
            ang = 2.0 * math.pi * i / 6.0
            b.add_faceted_rock(
                "stone_slate", math.cos(ang) * 1.95, 0.0, math.sin(ang) * 1.95, 0.22, 0.18, 0.18, i
            )

    def make_workshop(b: MeshBuilder) -> None:
        b.add_box("dark_loam", 0, 0.07, 0, 2.4, 0.14, 2.0)
        b.add_frustum("clay_kiln", -0.55, 0.14, 0.0, 0.68, 0.30, 0.95, 10)
        b.add_frustum("clay_kiln", -0.55, 1.05, 0.0, 0.24, 0.18, 0.42, 8)
        for sx in (0.15, 1.05):
            for sz in (-0.75, 0.75):
                b.add_box("aged_timber", sx, 0.64, sz, 0.10, 1.0, 0.10)
        b.add_gable_roof("thatch", 0.60, 1.12, 0.0, 1.25, 1.85, 0.45)

        pot(b,0.19,0.14,-0.43,1.1)
        pot(b,0.69,0.14,-0.36,0.65)
        b.add_box("pale_plank", 0.61, 0.52, 0.42, 0.73, 0.09, 0.42)
        for x in (0.31,0.91):
            b.add_box("aged_timber", x, 0.31, 0.42, 0.074, 0.37, 0.28)
        pot(b,0.72,0.57,0.4,0.73)

    def make_wooden_bridge(b: MeshBuilder) -> None:
        b.add_box("aged_timber", 0, 0.46, 0, 3.6, 0.14, 1.25)
        for x in (-1.5, -0.5, 0.5, 1.5):
            b.add_frustum("aged_timber", x, 0.0, -0.52, 0.09, 0.08, 0.95, 6)
            b.add_frustum("aged_timber", x, 0.0, 0.52, 0.09, 0.08, 0.95, 6)
        b.add_box("aged_timber", 0, 0.88, -0.52, 3.3, 0.07, 0.07)
        b.add_box("aged_timber", 0, 0.88, 0.52, 3.3, 0.07, 0.07)

        for i in range(13):
            b.add_box("pale_plank", (i-6)*0.268, 0.562, 0, 0.237, 0.067, 0.96)

    def make_palisade_fence(b: MeshBuilder) -> None:
        for i in range(9):
            x = (i - 4) * 0.28
            h = 1.28 + 0.12 * math.sin(i * 1.7)
            b.add_frustum("aged_timber", x, 0.0, 0.0, 0.11, 0.09, h * 0.82, 6)
            b.add_frustum("aged_timber", x, h * 0.82, 0.0, 0.09, 0.0, h * 0.18, 6, cap_top=False)
        b.add_box("aged_timber", 0, 0.45, 0.09, 2.45, 0.09, 0.07)
        b.add_box("aged_timber", 0, 0.92, 0.09, 2.45, 0.09, 0.07)

    # --- Natural Biome Props ---
    def make_tree_willow(b: MeshBuilder) -> None:
        b.add_frustum("aged_timber", 0, 0.0, 0, 0.20, 0.11, 1.35, 7)
        b.add_frustum("foliage_willow", 0, 1.05, 0, 1.15, 0.52, 1.05, 9)
        b.add_frustum("foliage_willow", 0.25, 1.55, -0.15, 0.82, 0.0, 0.78, 8, cap_top=False)

    def make_tree_pine(b: MeshBuilder) -> None:
        b.add_frustum("aged_timber", 0, 0.0, 0, 0.16, 0.08, 1.20, 6)
        b.add_frustum("foliage_pine", 0, 0.85, 0, 0.95, 0.0, 1.25, 8, cap_top=False)
        b.add_frustum("foliage_pine", 0, 1.55, 0, 0.72, 0.0, 1.15, 8, cap_top=False)
        b.add_frustum("foliage_pine", 0, 2.15, 0, 0.45, 0.0, 0.90, 7, cap_top=False)

    def make_tree_oak(b: MeshBuilder) -> None:
        b.add_frustum("aged_timber", 0, 0.0, 0, 0.22, 0.14, 1.25, 7)
        b.add_faceted_rock("foliage_oak", 0.0, 1.05, 0.0, 1.05, 1.15, 1.02, 11)
        b.add_faceted_rock("foliage_oak", -0.45, 1.25, 0.30, 0.68, 0.75, 0.65, 17)

    def make_shrub_bush(b: MeshBuilder) -> None:
        b.add_faceted_rock("foliage_willow", 0.0, 0.0, 0.0, 0.58, 0.52, 0.55, 21)
        b.add_faceted_rock("foliage_oak", 0.30, 0.0, 0.22, 0.40, 0.38, 0.36, 29)

    def make_grass_tuft(b: MeshBuilder) -> None:
        for i in range(5):
            ang = 2.0 * math.pi * i / 5.0
            b.add_frustum(
                "reed_olive",
                math.cos(ang) * 0.16,
                0.0,
                math.sin(ang) * 0.16,
                0.07,
                0.0,
                0.38 + 0.08 * (i % 2),
                4,
                cap_top=False,
            )

    def make_reed_clump(b: MeshBuilder) -> None:
        for i in range(7):
            ang = 2.0 * math.pi * i / 7.0
            r = 0.08 + 0.18 * (i % 3) * 0.5
            b.add_frustum(
                "reed_olive",
                math.cos(ang) * r,
                0.0,
                math.sin(ang) * r,
                0.04,
                0.0,
                0.85 + 0.18 * (i % 3),
                4,
                cap_top=False,
            )

        for i in (1, 2, 5):
            ang = 2.0*math.pi*i/7.0
            r = 0.08+0.18*(i%3)*0.5
            b.add_frustum("reed_flower", math.cos(ang)*r, 0.8+0.18*(i%3), math.sin(ang)*r, 0.037, 0.013, 0.13, 4, False)

    def make_rock_boulder(b: MeshBuilder) -> None:
        b.add_faceted_rock("stone_slate", 0.0, 0.0, 0.0, 0.85, 0.68, 0.72, 3)

    def make_rock_scree(b: MeshBuilder) -> None:
        for i, (x, z, s) in enumerate([(-0.4, -0.2, 0.35), (0.3, 0.1, 0.28), (0.0, 0.4, 0.24), (0.5, -0.35, 0.20)]):
            b.add_faceted_rock("stone_slate", x, 0.0, z, s, s * 0.65, s * 0.85, 40 + i)

    def make_rock_ledge(b: MeshBuilder) -> None:
        b.add_faceted_rock("stone_slate", 0.0, 0.0, 0.0, 1.45, 0.42, 0.85, 55)

    def make_rock_pebble_cluster(b: MeshBuilder) -> None:
        for i in range(5):
            ang = 2.0 * math.pi * i / 5.0
            b.add_faceted_rock("stone_slate", math.cos(ang) * 0.32, 0.0, math.sin(ang) * 0.28, 0.14, 0.09, 0.12, 70 + i)

    def make_field_terrace(b: MeshBuilder) -> None:
        b.add_box("dark_loam", 0, 0.06, 0, 2.2, 0.12, 2.2)
        for i in range(-3, 4):
            b.add_box("grain_gold", i * 0.28, 0.16, 0.0, 0.12, 0.10, 2.0)

        for x in (-1.03,1.03):
            b.add_box("rammed_earth", x, 0.143, 0.0, 0.095, 0.065, 2.06)

    emit("round_house", "architecture", make_round_house)
    emit("longhouse", "architecture", make_longhouse)
    emit("semi_subterranean", "architecture", make_semi_subterranean)
    emit("granary_shed", "architecture", make_granary_shed)
    emit("threshing_floor", "architecture", make_threshing_floor)
    emit("workshop", "architecture", make_workshop)
    emit("wooden_bridge", "architecture", make_wooden_bridge)
    emit("palisade_fence", "architecture", make_palisade_fence)
    emit("tree_willow", "vegetation", make_tree_willow)
    emit("tree_pine", "vegetation", make_tree_pine)
    emit("tree_oak", "vegetation", make_tree_oak)
    emit("shrub_bush", "vegetation", make_shrub_bush)
    emit("grass_tuft", "vegetation", make_grass_tuft)
    emit("reed_clump", "vegetation", make_reed_clump)
    emit("rock_boulder", "geology", make_rock_boulder)
    emit("rock_scree", "geology", make_rock_scree)
    emit("rock_ledge", "geology", make_rock_ledge)
    emit("rock_pebble_cluster", "geology", make_rock_pebble_cluster)
    emit("field_terrace", "agriculture", make_field_terrace)
    return records


def validate_glb(path: Path) -> Tuple[bool, str]:
    raw = path.read_bytes()
    if len(raw) < 28:
        return False, "too small"
    magic, version, length = struct.unpack("<4sII", raw[:12])
    if magic != b"glTF" or version != 2 or length != len(raw):
        return False, f"invalid header magic={magic} ver={version} len={length}/{len(raw)}"
    c0_len, c0_type = struct.unpack("<I4s", raw[12:20])
    if c0_type != b"JSON":
        return False, f"chunk0 not JSON: {c0_type}"
    gltf = json.loads(raw[20 : 20 + c0_len].decode("utf-8"))
    c1_off = 20 + c0_len
    c1_len, c1_type = struct.unpack("<I4s", raw[c1_off : c1_off + 8])
    if c1_type != b"BIN\x00":
        return False, f"chunk1 not BIN: {c1_type}"
    if gltf["buffers"][0]["byteLength"] != c1_len:
        return False, "BIN byteLength mismatch"
    if not gltf["meshes"] or not gltf["meshes"][0]["primitives"]:
        return False, "empty mesh"
    return True, "OK"


def main() -> None:
    pack_dir = Path(__file__).resolve().parent.parent
    models_dir = pack_dir / "models"
    records = build_all_assets(models_dir)

    for rec in records:
        ok, msg = validate_glb(models_dir / str(rec["file"]))
        assert ok, f"GLB validation failed for {rec['file']}: {msg}"
        rec["glb_validation"] = msg

    manifest = {
        "pack_id": "valley_012",
        "version": "0.1.2-proto.2",
        "aesthetic_direction": "archaeological_naturalism",
        "license": "CC0-1.0",
        "asset_count": len(records),
        "total_triangles": sum(int(r["triangles"]) for r in records),
        "assets": records,
    }
    (pack_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    credits = {
        "pack": "valley_012",
        "license": "CC0-1.0",
        "author": "HTM V0.1.2 Local Procedural Pipeline (editable Python source)",
        "source_script": "res://assets/packs/valley_012/src/generate_valley_assets.py",
        "third_party_assets": [],
        "compliance_note": "100% original procedural glTF 2.0 (.glb) assets; zero proprietary/ripped assets; editable source archived alongside compiled binaries.",
    }
    (pack_dir / "credits_and_licenses.json").write_text(
        json.dumps(credits, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    print(f"Generated and validated {len(records)} glTF 2.0 (.glb) assets ({manifest['total_triangles']} triangles total).")


if __name__ == "__main__":
    main()
