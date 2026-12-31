#!/usr/bin/env python3
"""Convert 11 China-compatible Stage-1 OBJ models to uncompressed glTF 2.0 (.glb)
and procedurally build `liangzhu_jade_altar.glb` (replacing `ziggurat_temple.obj`).

Pure Python stdlib (zero external 3D dependencies). Outputs:
  - 12 uncompressed .glb files (zero Draco/meshopt/KTX2 extensions)
  - TEXCOORD_0 with V flipped (v_gltf = 1.0 - v_obj)
  - Unit-length NORMAL vectors & outward CCW winding
  - Exact POSITION min/max & grounded min_y == 0.0
  - Excavated-pigment matte PBR materials (zero Ka ambient lines)
  - Updated models_manifest.json (schema: htm-v3-models-2)

Also validates all 12 resulting .glb files strictly.
"""

from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path
import struct
import sys
from typing import Dict, List, Sequence, Tuple

Vec3 = Tuple[float, float, float]
Vec2 = Tuple[float, float]

# Excavated-pigment matte PBR material table (aligned with Master Plan §5 & Phase 0 spec).
# Values: (sRGB hex, metallicFactor, roughnessFactor)
MATTE_MATERIALS: Dict[str, Tuple[str, float, float]] = {
    "rammed_earth": ("#B89568", 0.00, 0.92),  # loess ochre tamped earth
    "terracotta": ("#BD633D", 0.00, 0.84),    # unglazed cinnabar clay
    "stone": ("#9E998E", 0.00, 0.86),         # weathered limestone
    "timber": ("#7A5434", 0.00, 0.80),        # seasoned/hewn timber
    "thatch": ("#AD9456", 0.00, 0.96),        # aged reed/straw
    "bronze": ("#9F8347", 0.78, 0.62),        # patinated bronze (0.55..0.80 band)
    "jade_water": ("#4E8577", 0.04, 0.74),    # muted nephrite jade/water matte
    "jade_cong": ("#4E8577", 0.04, 0.74),     # carved Liangzhu nephrite jade cong/bi
}

# Ordered 12-exhibit manifest (ziggurat_temple replaced by liangzhu_jade_altar).
MODEL_SPECS: List[Dict[str, object]] = [
    {
        "id": "neolithic_pit_hut",
        "source": "obj",
        "title": "半地穴茅草居址",
        "phase": 0,
        "pbr_biome": "loess_terrace",
        "desc": "晚石器聚落常见半地穴圆形居室，木柱围护、茅草锥顶兼设烟孔，冬暖夏凉。",
    },
    {
        "id": "stilt_granary",
        "source": "obj",
        "title": "干栏式木桩公仓",
        "phase": 1,
        "pbr_biome": "dense_forest",
        "desc": "河姆渡与长江流域高脚干栏木仓，架空防潮防鼠并配活动木梯，守护初兴余粮。",
    },
    {
        "id": "pottery_kiln",
        "source": "obj",
        "title": "彩陶升焰窑址",
        "phase": 1,
        "pbr_biome": "loess_terrace",
        "desc": "双层陶窑控火烧制彩绘双耳瓶与灰陶储罐，标志着定居手工业与仓储革命。",
    },
    {
        "id": "irrigation_weir",
        "source": "obj",
        "title": "木石分水堰闸",
        "phase": 2,
        "pbr_biome": "river_bend",
        "desc": "大河冲积平原引洪灌溉枢纽，以夯土翼堤与活动木闸调配春汛来水。",
    },
    {
        "id": "palisade_tower",
        "source": "obj",
        "title": "木栅了望哨楼",
        "phase": 2,
        "pbr_biome": "dense_forest",
        "desc": "削尖圆木构成的环壕寨墙与角楼瞭望台，抵御游部突袭与保护牲畜。",
    },
    {
        "id": "rammed_earth_wall",
        "source": "obj",
        "title": "版筑夯土城垣",
        "phase": 3,
        "pbr_biome": "loess_terrace",
        "desc": "收分斜壁板筑城墙配过梁城门与泥砖垛口，象征酋邦向早期城邦跃迁。",
    },
    {
        "id": "jade_altar_terrace",
        "source": "obj",
        "title": "三层圆丘礼台",
        "phase": 3,
        "pbr_biome": "mountain_pass",
        "desc": "三重圆台石砌礼坛配四方仪仗石阶，顶端陈设礼玉柱与青铜火盆。",
    },
    {
        "id": "copper_foundry",
        "source": "obj",
        "title": "鼓风冶铜作坊",
        "phase": 3,
        "pbr_biome": "foothills",
        "desc": "铜石并用期封闭庭院冶炼炉，陶管鼓风铸造铜斧与铜锭储备。",
    },
    {
        "id": "liangzhu_jade_altar",
        "source": "procedural_liangzhu",
        "title": "良渚玉琮祭坛",
        "phase": 5,
        "pbr_biome": "alluvial_fan",
        "desc": "依反山与瑶山三色土祭坛形制所筑：方坛覆红土内院、四方石板踏道、四角礼柱与中空三节玉琮主器，前陈石案与双玉璧。",
    },
    {
        "id": "stone_quay_dock",
        "source": "obj",
        "title": "石砌河港码头",
        "phase": 4,
        "pbr_biome": "coastal_delta",
        "desc": "梯级青石河岸码头配系船石墩、木栈桥与遮阳货棚，支撑易物早市与漕运。",
    },
    {
        "id": "reed_river_boat",
        "source": "obj",
        "title": "束苇曲首河舟",
        "phase": 2,
        "pbr_biome": "marsh_edge",
        "desc": "弯月形捆扎芦苇平底驳船，前后翘首破浪，装载陶罐粮袋通航河网。",
    },
    {
        "id": "standing_stone_dial",
        "source": "obj",
        "title": "立石日晷观象圈",
        "phase": 4,
        "pbr_biome": "highland_steppe",
        "desc": "十二方位立石与中心测影方尖碑，校正春分夏至农时与汛期预警历法。",
    },
]


def srgb_hex_to_linear_rgba(hex_str: str) -> List[float]:
    h = hex_str.lstrip("#")
    r, g, b = (int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4))

    def to_lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return [round(to_lin(r), 6), round(to_lin(g), 6), round(to_lin(b), 6), 1.0]


def v_sub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_cross(a: Vec3, b: Vec3) -> Vec3:
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_dot(a: Vec3, b: Vec3) -> float:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_norm(v: Vec3) -> Vec3:
    ln = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if ln < 1e-12:
        return (0.0, 1.0, 0.0)
    return (v[0] / ln, v[1] / ln, v[2] / ln)


class GlbMesh:
    """Collects per-material triangles (POS, NORMAL, UV, INDICES) and packs uncompressed GLB 2.0."""

    def __init__(self, name: str) -> None:
        self.name = name
        # mat_name -> (positions, normals, uvs, indices)
        self.primitives: Dict[str, Tuple[List[Vec3], List[Vec3], List[Vec2], List[int]]] = {}

    def _bucket(self, mat_name: str) -> Tuple[List[Vec3], List[Vec3], List[Vec2], List[int]]:
        if mat_name not in self.primitives:
            self.primitives[mat_name] = ([], [], [], [])
        return self.primitives[mat_name]

    def add_tri(
        self,
        mat_name: str,
        p0: Vec3,
        p1: Vec3,
        p2: Vec3,
        uv0: Vec2,
        uv1: Vec2,
        uv2: Vec2,
        n0: Vec3 | None = None,
        n1: Vec3 | None = None,
        n2: Vec3 | None = None,
    ) -> None:
        geom_n = v_cross(v_sub(p1, p0), v_sub(p2, p0))
        geom_len = math.sqrt(v_dot(geom_n, geom_n))
        if geom_len < 1e-12:
            return
        flat_n = (geom_n[0] / geom_len, geom_n[1] / geom_len, geom_n[2] / geom_len)
        na = v_norm(n0) if n0 is not None else flat_n
        nb = v_norm(n1) if n1 is not None else flat_n
        nc = v_norm(n2) if n2 is not None else flat_n

        # Guarantee outward CCW winding matches average vertex normal.
        avg_n = (na[0] + nb[0] + nc[0], na[1] + nb[1] + nc[1], na[2] + nb[2] + nc[2])
        if v_dot(geom_n, avg_n) < 0.0:
            p1, p2 = p2, p1
            uv1, uv2 = uv2, uv1
            nb, nc = nc, nb

        pos, nrm, uvs, idx = self._bucket(mat_name)
        base = len(pos)
        pos.extend([p0, p1, p2])
        nrm.extend([na, nb, nc])
        uvs.extend([uv0, uv1, uv2])
        idx.extend([base, base + 1, base + 2])

    def add_quad(
        self,
        mat_name: str,
        p0: Vec3,
        p1: Vec3,
        p2: Vec3,
        p3: Vec3,
        u_scale: float = 1.0,
        v_scale: float = 1.0,
        flip_v: bool = False,
    ) -> None:
        if flip_v:
            uv0, uv1, uv2, uv3 = (0.0, v_scale), (u_scale, v_scale), (u_scale, 0.0), (0.0, 0.0)
        else:
            uv0, uv1, uv2, uv3 = (0.0, 0.0), (u_scale, 0.0), (u_scale, v_scale), (0.0, v_scale)
        self.add_tri(mat_name, p0, p1, p2, uv0, uv1, uv2)
        self.add_tri(mat_name, p0, p2, p3, uv0, uv2, uv3)

    def add_box(
        self,
        mat_name: str,
        cx: float,
        cy: float,
        cz: float,
        sx: float,
        sy: float,
        sz: float,
        uv_scale: float = 0.5,
        skip_bottom: bool = False,
    ) -> None:
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        p000 = (cx - hx, cy - hy, cz - hz)
        p100 = (cx + hx, cy - hy, cz - hz)
        p110 = (cx + hx, cy + hy, cz - hz)
        p010 = (cx - hx, cy + hy, cz - hz)
        p001 = (cx - hx, cy - hy, cz + hz)
        p101 = (cx + hx, cy - hy, cz + hz)
        p111 = (cx + hx, cy + hy, cz + hz)
        p011 = (cx - hx, cy + hy, cz + hz)
        self.add_quad(mat_name, p001, p101, p111, p011, sx * uv_scale, sy * uv_scale, flip_v=True)  # +Z
        self.add_quad(mat_name, p100, p000, p010, p110, sx * uv_scale, sy * uv_scale, flip_v=True)  # -Z
        self.add_quad(mat_name, p101, p100, p110, p111, sz * uv_scale, sy * uv_scale, flip_v=True)  # +X
        self.add_quad(mat_name, p000, p001, p011, p010, sz * uv_scale, sy * uv_scale, flip_v=True)  # -X
        self.add_quad(mat_name, p011, p111, p110, p010, sx * uv_scale, sz * uv_scale, flip_v=True)  # +Y
        if not skip_bottom:
            self.add_quad(mat_name, p000, p100, p101, p001, sx * uv_scale, sz * uv_scale, flip_v=True)  # -Y

    def add_tapered_box(
        self,
        mat_name: str,
        cx: float,
        y0: float,
        y1: float,
        cz: float,
        bx: float,
        bz: float,
        tx: float,
        tz: float,
        uv_scale: float = 0.35,
    ) -> None:
        hbx, hbz = bx * 0.5, bz * 0.5
        htx, htz = tx * 0.5, tz * 0.5
        h = y1 - y0
        p000 = (cx - hbx, y0, cz - hbz)
        p100 = (cx + hbx, y0, cz - hbz)
        p101 = (cx + hbx, y0, cz + hbz)
        p001 = (cx - hbx, y0, cz + hbz)
        p010 = (cx - htx, y1, cz - htz)
        p110 = (cx + htx, y1, cz - htz)
        p111 = (cx + htx, y1, cz + htz)
        p011 = (cx - htx, y1, cz + htz)
        self.add_quad(mat_name, p001, p101, p111, p011, bx * uv_scale, h * uv_scale, flip_v=True)  # +Z
        self.add_quad(mat_name, p100, p000, p010, p110, bx * uv_scale, h * uv_scale, flip_v=True)  # -Z
        self.add_quad(mat_name, p101, p100, p110, p111, bz * uv_scale, h * uv_scale, flip_v=True)  # +X
        self.add_quad(mat_name, p000, p001, p011, p010, bz * uv_scale, h * uv_scale, flip_v=True)  # -X
        self.add_quad(mat_name, p011, p111, p110, p010, tx * uv_scale, tz * uv_scale, flip_v=True)  # +Y
        self.add_quad(mat_name, p000, p100, p101, p001, bx * uv_scale, bz * uv_scale, flip_v=True)  # -Y

    def add_hollow_ring(
        self,
        mat_name: str,
        cx: float,
        y0: float,
        y1: float,
        cz: float,
        r_inner: float,
        r_outer: float,
        segs: int = 16,
        outer_square: bool = False,
        axis: str = "y",
        tilt_rad: float = 0.0,
        cap_top: bool = True,
        cap_bot: bool = True,
        include_inner: bool = True,
    ) -> None:
        """Build a watertight hollow annulus (circular bore, circular or square exterior).

        When axis == 'z', rotates the ring upright around X (with optional tilt_rad)
        to build leaning Liangzhu jade `玉璧` disks.
        """
        def xform(x: float, y: float, z: float) -> Vec3:
            if axis == "z":
                # Stand vertically facing +Z, then apply small tilt around X.
                rx = x
                ry = -z
                rz = y
                ct, st = math.cos(tilt_rad), math.sin(tilt_rad)
                ry2 = ry * ct - rz * st
                rz2 = ry * st + rz * ct
                return (cx + rx, cy_mid + ry2, cz + rz2)
            return (cx + x, y, cz + z)

        cy_mid = (y0 + y1) * 0.5
        if axis == "z":
            yl0 = -(y1 - y0) * 0.5
            yl1 = +(y1 - y0) * 0.5
        else:
            yl0, yl1 = y0, y1

        def outer_pt(ang: float, y: float) -> Vec3:
            c, s = math.cos(ang), math.sin(ang)
            if outer_square:
                m = max(abs(c), abs(s), 1e-9)
                return xform(r_outer * c / m, y, r_outer * s / m)
            return xform(r_outer * c, y, r_outer * s)

        def inner_pt(ang: float, y: float) -> Vec3:
            c, s = math.cos(ang), math.sin(ang)
            return xform(r_inner * c, y, r_inner * s)

        # Ensure angles align squarely with +/-X, +/-Z corners when outer_square is True.
        offset = math.pi / 4.0 if outer_square else 0.0
        for i in range(segs):
            a0 = offset + 2.0 * math.pi * i / segs
            a1 = offset + 2.0 * math.pi * (i + 1) / segs
            u0, u1 = i / segs, (i + 1) / segs

            ob0, ob1 = outer_pt(a0, yl0), outer_pt(a1, yl0)
            ot0, ot1 = outer_pt(a0, yl1), outer_pt(a1, yl1)
            ib0, ib1 = inner_pt(a0, yl0), inner_pt(a1, yl0)
            it0, it1 = inner_pt(a0, yl1), inner_pt(a1, yl1)

            # Outer wall (outward normal)
            self.add_tri(mat_name, ob0, ot1, ob1, (u0, 1.0), (u1, 0.0), (u1, 1.0))
            self.add_tri(mat_name, ob0, ot0, ot1, (u0, 1.0), (u0, 0.0), (u1, 0.0))
            if include_inner:
                # Inner bore wall (inward normal pointing toward center axis)
                self.add_tri(mat_name, ib0, ib1, it1, (u0, 1.0), (u1, 1.0), (u1, 0.0))
                self.add_tri(mat_name, ib0, it1, it0, (u0, 1.0), (u1, 0.0), (u0, 0.0))
            if cap_top:
                # Top cap ring (normal +Y in local frame)
                self.add_tri(mat_name, ot0, it1, ot1, (u0, 0.0), (u1, 1.0), (u1, 0.0))
                self.add_tri(mat_name, ot0, it0, it1, (u0, 0.0), (u0, 1.0), (u1, 1.0))
            if cap_bot:
                # Bottom cap ring (normal -Y in local frame)
                self.add_tri(mat_name, ob0, ob1, ib1, (u0, 1.0), (u1, 1.0), (u1, 0.0))
                self.add_tri(mat_name, ob0, ib1, ib0, (u0, 1.0), (u1, 0.0), (u0, 0.0))

    def add_inner_bore(
        self,
        mat_name: str,
        cx: float,
        y0: float,
        y1: float,
        cz: float,
        r_inner: float,
        segs: int = 16,
    ) -> None:
        """Build a continuous circular hollow bore tube facing inward."""
        for i in range(segs):
            a0 = 2.0 * math.pi * i / segs
            a1 = 2.0 * math.pi * (i + 1) / segs
            u0, u1 = i / segs, (i + 1) / segs
            ib0 = (cx + r_inner * math.cos(a0), y0, cz + r_inner * math.sin(a0))
            ib1 = (cx + r_inner * math.cos(a1), y0, cz + r_inner * math.sin(a1))
            it0 = (cx + r_inner * math.cos(a0), y1, cz + r_inner * math.sin(a0))
            it1 = (cx + r_inner * math.cos(a1), y1, cz + r_inner * math.sin(a1))
            self.add_tri(mat_name, ib0, ib1, it1, (u0, 1.0), (u1, 1.0), (u1, 0.0))
            self.add_tri(mat_name, ib0, it1, it0, (u0, 1.0), (u1, 0.0), (u0, 0.0))

    def ground_to_zero(self) -> float:
        min_y = min(v[1] for pos, _, _, _ in self.primitives.values() for v in pos)
        if abs(min_y) > 1e-7:
            for mat_name, (pos, nrm, uvs, idx) in self.primitives.items():
                self.primitives[mat_name] = (
                    [(p[0], p[1] - min_y, p[2]) for p in pos],
                    nrm,
                    uvs,
                    idx,
                )
        return min_y

    def export_glb(self, out_path: Path) -> Dict[str, object]:
        self.ground_to_zero()

        bin_buf = bytearray()
        buffer_views: List[Dict[str, object]] = []
        accessors: List[Dict[str, object]] = []
        gltf_materials: List[Dict[str, object]] = []
        gltf_primitives: List[Dict[str, object]] = []
        mat_index_map: Dict[str, int] = {}

        total_verts = 0
        total_tris = 0
        overall_min = [float("inf"), float("inf"), float("inf")]
        overall_max = [float("-inf"), float("-inf"), float("-inf")]

        def pad4() -> None:
            rem = len(bin_buf) % 4
            if rem:
                bin_buf.extend(b"\x00" * (4 - rem))

        for mat_name, (pos, nrm, uvs, idx) in self.primitives.items():
            if not idx:
                continue
            if mat_name not in mat_index_map:
                hex_col, metallic, roughness = MATTE_MATERIALS[mat_name]
                mat_index_map[mat_name] = len(gltf_materials)
                gltf_materials.append(
                    {
                        "name": mat_name,
                        "pbrMetallicRoughness": {
                            "baseColorFactor": srgb_hex_to_linear_rgba(hex_col),
                            "metallicFactor": metallic,
                            "roughnessFactor": roughness,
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

            # POSITION (VEC3 float32)
            pad4()
            pos_off = len(bin_buf)
            for v in pos:
                bin_buf.extend(struct.pack("<3f", *v))
            pos_len = len(bin_buf) - pos_off
            pos_bv = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": pos_off, "byteLength": pos_len, "target": 34962})
            pos_acc = len(accessors)
            accessors.append(
                {
                    "bufferView": pos_bv,
                    "componentType": 5126,
                    "count": len(pos),
                    "type": "VEC3",
                    "min": [struct.unpack("<f", struct.pack("<f", pmin[k]))[0] for k in range(3)],
                    "max": [struct.unpack("<f", struct.pack("<f", pmax[k]))[0] for k in range(3)],
                }
            )

            # NORMAL (VEC3 float32)
            pad4()
            nrm_off = len(bin_buf)
            for n in nrm:
                bin_buf.extend(struct.pack("<3f", *n))
            nrm_len = len(bin_buf) - nrm_off
            nrm_bv = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": nrm_off, "byteLength": nrm_len, "target": 34962})
            nrm_acc = len(accessors)
            accessors.append(
                {
                    "bufferView": nrm_bv,
                    "componentType": 5126,
                    "count": len(nrm),
                    "type": "VEC3",
                }
            )

            # TEXCOORD_0 (VEC2 float32, glTF top-left origin)
            pad4()
            uv_off = len(bin_buf)
            for uv in uvs:
                bin_buf.extend(struct.pack("<2f", *uv))
            uv_len = len(bin_buf) - uv_off
            uv_bv = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": uv_off, "byteLength": uv_len, "target": 34962})
            uv_acc = len(accessors)
            accessors.append(
                {
                    "bufferView": uv_bv,
                    "componentType": 5126,
                    "count": len(uvs),
                    "type": "VEC2",
                }
            )

            # INDICES (SCALAR u16 or u32)
            pad4()
            idx_off = len(bin_buf)
            use_u32 = len(pos) > 65535
            fmt = "<I" if use_u32 else "<H"
            for ii in idx:
                bin_buf.extend(struct.pack(fmt, ii))
            idx_len = len(bin_buf) - idx_off
            idx_bv = len(buffer_views)
            buffer_views.append({"buffer": 0, "byteOffset": idx_off, "byteLength": idx_len, "target": 34963})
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
                    "attributes": {
                        "POSITION": pos_acc,
                        "NORMAL": nrm_acc,
                        "TEXCOORD_0": uv_acc,
                    },
                    "indices": idx_acc,
                    "material": mat_index_map[mat_name],
                }
            )

        pad4()
        gltf = {
            "asset": {
                "version": "2.0",
                "generator": "HTM V4.0 Phase-0 v3_models Uncompressed GLB Pipeline",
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

        total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_buf)
        header = struct.pack("<4sII", b"glTF", 2, total_len)
        json_chunk = struct.pack("<I4s", len(json_bytes), b"JSON") + json_bytes
        bin_chunk = struct.pack("<I4s", len(bin_buf), b"BIN\x00") + bytes(bin_buf)
        payload = header + json_chunk + bin_chunk
        out_path.write_bytes(payload)

        return {
            "vertices": total_verts,
            "triangles": total_tris,
            "bytes": len(payload),
            "sha256": hashlib.sha256(payload).hexdigest(),
            "bounds_min": [round(overall_min[k], 4) for k in range(3)],
            "bounds_max": [round(overall_max[k], 4) for k in range(3)],
            "materials": list(mat_index_map.keys()),
        }


def parse_obj_to_glb_mesh(obj_path: Path, name: str) -> GlbMesh:
    verts: List[Vec3] = []
    uvs: List[Vec2] = []
    norms: List[Vec3] = []
    cur_mat = "rammed_earth"
    mesh = GlbMesh(name)

    for raw_line in obj_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("v "):
            p = line.split()
            verts.append((float(p[1]), float(p[2]), float(p[3])))
        elif line.startswith("vt "):
            p = line.split()
            # Flip V from OBJ bottom-left origin to glTF top-left origin.
            uvs.append((float(p[1]), 1.0 - float(p[2])))
        elif line.startswith("vn "):
            p = line.split()
            norms.append(v_norm((float(p[1]), float(p[2]), float(p[3]))))
        elif line.startswith("usemtl "):
            cur_mat = line.split(None, 1)[1].strip()
            if cur_mat not in MATTE_MATERIALS:
                raise ValueError(f"{obj_path.name}: unknown material {cur_mat!r}")
        elif line.startswith("f "):
            toks = line.split()[1:]
            corners = []
            for tok in toks:
                parts = tok.split("/")
                vi = int(parts[0]) - 1
                ti = int(parts[1]) - 1 if len(parts) >= 2 and parts[1] else -1
                ni = int(parts[2]) - 1 if len(parts) >= 3 and parts[2] else -1
                p = verts[vi]
                uv = uvs[ti] if 0 <= ti < len(uvs) else (0.0, 0.0)
                n = norms[ni] if 0 <= ni < len(norms) else None
                corners.append((p, uv, n))
            for i in range(1, len(corners) - 1):
                a, b, c = corners[0], corners[i], corners[i + 1]
                mesh.add_tri(cur_mat, a[0], b[0], c[0], a[1], b[1], c[1], a[2], b[2], c[2])

    return mesh


def build_liangzhu_jade_altar() -> GlbMesh:
    """Distinct Fanshan/Yaoshan rectangular earthen altar + 3-register hollow-bore jade cong.

    Architectural contrast vs circular `jade_altar_terrace.glb`:
      - Broad rectangular battered earthen plinth (`7.2 x 7.2` -> `6.6 x 6.6`, y=0.00..0.55)
      - Inner red-earth ritual square (`4.8 x 4.8`, y=0.55..0.85) with stone perimeter curb
      - Four cardinal 3-step stone flagstone approaches (width 1.2 m, low ceremonial steps)
      - Four corner timber ritual totem/banner posts with mortise caps (no ziggurat pilasters)
      - Central 3-register square-outside / circular-hollow-bore jade `玉琮` (y=0.85..3.65)
        with recessed horizontal neck bands and subtle corner mask ridges
      - Top bronze ritual brazier ring (y=3.65..3.88)
      - `+Z` stone offering slab with 2 flat leaning jade `玉璧` annular disks
    Target: ~520-680 triangles.
    """
    m = GlbMesh("liangzhu_jade_altar")

    # 1. Outer battered rammed-earth plinth (y=0.00..0.55, 7.2x7.2 -> 6.6x6.6)
    m.add_tapered_box("rammed_earth", 0.0, 0.0, 0.55, 0.0, 7.2, 7.2, 6.6, 6.6, uv_scale=0.35)

    # 2. Inner red-earth ritual square (y=0.55..0.85, 4.8x4.8) + 4 perimeter stone curbs
    m.add_box("terracotta", 0.0, 0.70, 0.0, 4.8, 0.30, 4.8, uv_scale=0.45, skip_bottom=True)
    curb_h, curb_w = 0.14, 0.24
    curb_y = 0.55 + curb_h * 0.5
    m.add_box("stone", 0.0, curb_y, 2.52, 5.28, curb_h, curb_w, skip_bottom=True)
    m.add_box("stone", 0.0, curb_y, -2.52, 5.28, curb_h, curb_w, skip_bottom=True)
    m.add_box("stone", 2.52, curb_y, 0.0, curb_w, curb_h, 4.80, skip_bottom=True)
    m.add_box("stone", -2.52, curb_y, 0.0, curb_w, curb_h, 4.80, skip_bottom=True)

    # 3. Four cardinal 3-step stone flagstone approaches (width 1.2 m, y=0.00..0.55)
    for ang_deg in (0, 90, 180, 270):
        ang = math.radians(ang_deg)
        sx, sz = math.sin(ang), math.cos(ang)
        along_x = ang_deg in (90, 270)
        for s in range(3):
            dist = 3.68 - s * 0.30
            step_h = 0.18 + s * 0.185
            step_depth = 0.34
            step_w = 1.20
            w_x = step_depth if along_x else step_w
            w_z = step_w if along_x else step_depth
            m.add_box("stone", sx * dist, step_h * 0.5, sz * dist, w_x, step_h, w_z, skip_bottom=True)

    # 4. Four corner timber ritual totem posts with mortise caps (y=0.55..2.35)
    for cx in (-2.95, 2.95):
        for cz in (-2.95, 2.95):
            m.add_box("timber", cx, 1.37, cz, 0.24, 1.64, 0.24, skip_bottom=True)
            m.add_box("timber", cx, 2.27, cz, 0.36, 0.16, 0.36, skip_bottom=False)

    # 5. Central 3-register hollow-bore square jade cong (y=0.85..3.65)
    # Single continuous circular hollow bore (16 segs) inside 3 proud square registers + 2 recessed neck bands.
    m.add_inner_bore("jade_cong", 0.0, 0.85, 3.65, 0.0, r_inner=0.42, segs=16)
    cong_layers = [
        (0.85, 1.65, 0.69, True, False),   # Register 1 (lower): shoulder top cap
        (1.65, 1.85, 0.61, False, False),  # Neck band 1
        (1.85, 2.65, 0.69, True, True),    # Register 2 (middle): top & bottom shoulder caps
        (2.65, 2.85, 0.61, False, False),  # Neck band 2
        (2.85, 3.65, 0.69, True, True),    # Register 3 (upper): rim top & bottom shoulder cap
    ]
    for y0, y1, r_out, c_top, c_bot in cong_layers:
        m.add_hollow_ring(
            "jade_cong", 0.0, y0, y1, 0.0,
            r_inner=0.42, r_outer=r_out, segs=8, outer_square=True,
            cap_top=c_top, cap_bot=c_bot, include_inner=False,
        )

    # Top bronze ritual brazier ring (hollow ring perched flush on upper cong rim, y=3.65..3.88)
    m.add_hollow_ring(
        "bronze", 0.0, 3.65, 3.88, 0.0,
        r_inner=0.38, r_outer=0.58, segs=12, outer_square=False,
        cap_top=True, cap_bot=False, include_inner=True,
    )

    # 6. Perimeter stone offering slab (+Z, top at y=1.20) & 2 flat leaning jade bi disks seated on slab
    m.add_box("stone", 0.0, 1.025, 1.72, 1.80, 0.35, 0.70, skip_bottom=True)
    m.add_hollow_ring("jade_cong", -0.46, 1.45, 1.53, 1.72, r_inner=0.11, r_outer=0.30, segs=8, outer_square=False, axis="z", tilt_rad=-0.22)
    m.add_hollow_ring("jade_cong", 0.46, 1.45, 1.53, 1.72, r_inner=0.11, r_outer=0.30, segs=8, outer_square=False, axis="z", tilt_rad=-0.22)

    return m


def validate_glb(glb_path: Path) -> Dict[str, object]:
    raw = glb_path.read_bytes()
    if len(raw) < 28:
        raise ValueError(f"{glb_path.name}: file too small ({len(raw)} B)")
    magic, version, total_len = struct.unpack_from("<4sII", raw, 0)
    if magic != b"glTF" or version != 2 or total_len != len(raw):
        raise ValueError(f"{glb_path.name}: bad GLB header magic={magic!r} v={version} len={total_len}/{len(raw)}")

    json_len, json_type = struct.unpack_from("<I4s", raw, 12)
    if json_type != b"JSON":
        raise ValueError(f"{glb_path.name}: first chunk is not JSON")
    gltf = json.loads(raw[20 : 20 + json_len].decode("utf-8"))

    bin_off = 20 + json_len
    bin_len, bin_type = struct.unpack_from("<I4s", raw, bin_off)
    if bin_type != b"BIN\x00":
        raise ValueError(f"{glb_path.name}: second chunk is not BIN")
    bin_data = raw[bin_off + 8 : bin_off + 8 + bin_len]

    for forbidden in ("extensionsUsed", "extensionsRequired"):
        if gltf.get(forbidden):
            raise ValueError(f"{glb_path.name}: forbidden extensions in {forbidden}: {gltf[forbidden]}")

    for mat in gltf.get("materials", []):
        pbr = mat["pbrMetallicRoughness"]
        mname = mat["name"]
        rough = float(pbr["roughnessFactor"])
        if mname == "bronze":
            if not (0.55 <= rough <= 0.80):
                raise ValueError(f"{glb_path.name}: bronze roughness {rough} outside [0.55, 0.80]")
        else:
            if rough < 0.72:
                raise ValueError(f"{glb_path.name}: matte material {mname} roughness {rough} < 0.72")

    min_y = float("inf")
    total_verts = 0
    total_tris = 0
    for prim in gltf["meshes"][0]["primitives"]:
        attrs = prim["attributes"]
        for req in ("POSITION", "NORMAL", "TEXCOORD_0"):
            if req not in attrs:
                raise ValueError(f"{glb_path.name}: missing {req}")
        pacc = gltf["accessors"][attrs["POSITION"]]
        pbv = gltf["bufferViews"][pacc["bufferView"]]
        pbytes = bin_data[pbv["byteOffset"] : pbv["byteOffset"] + pbv["byteLength"]]
        pts = list(struct.iter_unpack("<3f", pbytes))
        total_verts += len(pts)
        for k in range(3):
            actual_min = min(p[k] for p in pts)
            actual_max = max(p[k] for p in pts)
            if abs(actual_min - pacc["min"][k]) > 1e-5 or abs(actual_max - pacc["max"][k]) > 1e-5:
                raise ValueError(f"{glb_path.name}: POSITION min/max mismatch axis {k}")
        min_y = min(min_y, min(p[1] for p in pts))

        nacc = gltf["accessors"][attrs["NORMAL"]]
        nbv = gltf["bufferViews"][nacc["bufferView"]]
        nbytes = bin_data[nbv["byteOffset"] : nbv["byteOffset"] + nbv["byteLength"]]
        for nx, ny, nz in struct.iter_unpack("<3f", nbytes):
            ln = math.sqrt(nx * nx + ny * ny + nz * nz)
            if abs(ln - 1.0) > 1e-3:
                raise ValueError(f"{glb_path.name}: non-unit normal len={ln}")

        iacc = gltf["accessors"][prim["indices"]]
        total_tris += iacc["count"] // 3

    if abs(min_y) > 1e-5:
        raise ValueError(f"{glb_path.name}: model not grounded at y=0 (min_y={min_y})")

    return {
        "file": glb_path.name,
        "bytes": len(raw),
        "vertices": total_verts,
        "triangles": total_tris,
        "min_y": round(min_y, 6),
        "materials": [m["name"] for m in gltf.get("materials", [])],
    }


def validate_existing_manifest(v3_dir: Path) -> int:
    import hashlib

    manifest_path = v3_dir / "models_manifest.json"
    if not manifest_path.is_file():
        raise SystemExit(f"Missing manifest: {manifest_path}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("schema") != "htm-v3-models-2" or manifest.get("format") != "glb":
        raise SystemExit("Unexpected manifest schema/format")
    if manifest.get("compression") != "none" or manifest.get("count") != len(MODEL_SPECS):
        raise SystemExit(
            f"Unexpected manifest compression={manifest.get('compression')!r} "
            f"count={manifest.get('count')!r} (expected 'none', {len(MODEL_SPECS)})"
        )
    models = manifest.get("models", [])
    if len(models) != len(MODEL_SPECS):
        raise SystemExit(f"Expected {len(MODEL_SPECS)} models, got {len(models)}")
    expected_ids = {str(s["id"]) for s in MODEL_SPECS}
    seen_ids = set()
    total_verts = 0
    total_tris = 0
    total_bytes = 0
    for entry in models:
        mid = str(entry["id"])
        seen_ids.add(mid)
        glb_path = v3_dir / str(entry["file"])
        if not glb_path.is_file():
            raise SystemExit(f"Missing GLB: {glb_path}")
        raw = glb_path.read_bytes()
        digest = hashlib.sha256(raw).hexdigest()
        if len(raw) != int(entry["bytes"]) or digest != str(entry["sha256"]):
            raise SystemExit(f"Manifest byte/sha256 mismatch for {glb_path.name}")
        check = validate_glb(glb_path)
        if int(check["vertices"]) != int(entry["vertices"]) or int(check["triangles"]) != int(entry["triangles"]):
            raise SystemExit(f"Manifest geometry mismatch for {glb_path.name}")
        if list(check["materials"]) != list(entry["materials"]):
            raise SystemExit(f"Manifest materials mismatch for {glb_path.name}")
        if abs(float(check["min_y"])) > 1e-5:
            raise SystemExit(f"Grounding mismatch min_y={check['min_y']} for {glb_path.name}")
        total_verts += int(check["vertices"])
        total_tris += int(check["triangles"])
        total_bytes += len(raw)
        print(
            f"[ok]  {glb_path.name:28s} bytes={len(raw):6d} "
            f"verts={int(check['vertices']):4d} tris={int(check['triangles']):3d} "
            f"min_y={float(check['min_y']):.4f} mats={','.join(check['materials'])}"
        )
    if seen_ids != expected_ids:
        raise SystemExit(f"Model ID mismatch: missing={expected_ids - seen_ids} extra={seen_ids - expected_ids}")
    if (
        total_verts != int(manifest["total_vertices"])
        or total_tris != int(manifest["total_triangles"])
        or total_bytes != int(manifest["total_bytes"])
    ):
        raise SystemExit("Manifest aggregate totals mismatch")
    print(f"VALIDATE_ONLY_OK {len(models)} GLBs ({total_verts} verts, {total_tris} tris, {total_bytes} B)")
    return 0


def main() -> int:
    import argparse

    parser = argparse.ArgumentParser(description="Convert/validate V3 GLB building models.")
    parser.add_argument(
        "--validate-only",
        action="store_true",
        help="Validate shipped .glb files against models_manifest.json without requiring source .obj files.",
    )
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parents[1]
    v3_dir = repo_root / "godot-pre/assets/packs/v3_models"
    if not v3_dir.is_dir():
        raise SystemExit(f"Missing directory: {v3_dir}")
    if args.validate_only:
        return validate_existing_manifest(v3_dir)

    entries: List[Dict[str, object]] = []
    total_verts = 0
    total_tris = 0
    total_bytes = 0

    for spec in MODEL_SPECS:
        mid = str(spec["id"])
        source = str(spec["source"])
        if source == "obj":
            obj_path = v3_dir / f"{mid}.obj"
            if not obj_path.is_file():
                raise SystemExit(f"Missing source OBJ: {obj_path}")
            mesh = parse_obj_to_glb_mesh(obj_path, mid)
        elif source == "procedural_liangzhu":
            mesh = build_liangzhu_jade_altar()
        else:
            raise SystemExit(f"Unknown source type: {source}")

        glb_path = v3_dir / f"{mid}.glb"
        stats = mesh.export_glb(glb_path)
        check = validate_glb(glb_path)
        if mid == "liangzhu_jade_altar" and not (520 <= int(check["triangles"]) <= 680):
            raise SystemExit(
                f"liangzhu_jade_altar triangle count {check['triangles']} outside target 520..680"
            )

        total_verts += int(stats["vertices"])
        total_tris += int(stats["triangles"])
        total_bytes += int(stats["bytes"])
        entries.append(
            {
                "id": mid,
                "file": f"{mid}.glb",
                "title": spec["title"],
                "phase": spec["phase"],
                "pbr_biome": spec["pbr_biome"],
                "desc": spec["desc"],
                "vertices": stats["vertices"],
                "triangles": stats["triangles"],
                "bytes": stats["bytes"],
                "sha256": stats["sha256"],
                "bounds_min": stats["bounds_min"],
                "bounds_max": stats["bounds_max"],
                "materials": stats["materials"],
            }
        )
        print(
            f"[glb] {glb_path.name:28s} bytes={stats['bytes']:6d} "
            f"verts={stats['vertices']:4d} tris={stats['triangles']:3d} "
            f"min_y={check['min_y']:.4f} mats={','.join(check['materials'])}"
        )

    manifest = {
        "schema": "htm-v3-models-2",
        "format": "glb",
        "compression": "none",
        "count": len(entries),
        "total_vertices": total_verts,
        "total_triangles": total_tris,
        "total_bytes": total_bytes,
        "models": entries,
    }
    (v3_dir / "models_manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"DONE validated {len(entries)} uncompressed GLBs ({total_verts} verts, {total_tris} tris, {total_bytes} B)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
