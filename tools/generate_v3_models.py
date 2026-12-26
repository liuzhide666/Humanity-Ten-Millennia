#!/usr/bin/env python3
"""Generate 12 distinct, historically grounded Stage-1 (6000 BCE pre-feudal)
3D architectural OBJ + MTL models with verified outward normals and UVs.

Placed in `godot-pre/assets/packs/v3_models/` (strictly separate from
`valley_012/models/` so frozen `landscape_probe.gd` count == 19 stays intact).
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import List, Tuple

Vec3 = Tuple[float, float, float]
Vec2 = Tuple[float, float]


class MeshBuilder:
    def __init__(self) -> None:
        self.verts: List[Vec3] = []
        self.uvs: List[Vec2] = []
        self.norms: List[Vec3] = []
        # List of (mat_name, [(vi, vti, vni), ...])
        self.faces: List[Tuple[str, List[Tuple[int, int, int]]]] = []
        self.current_mat = "clay"

    def mat(self, name: str) -> None:
        self.current_mat = name

    @staticmethod
    def _sub(a: Vec3, b: Vec3) -> Vec3:
        return (a[0] - b[0], a[1] - b[1], a[2] - b[2])

    @staticmethod
    def _cross(a: Vec3, b: Vec3) -> Vec3:
        return (
            a[1] * b[2] - a[2] * b[1],
            a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0],
        )

    @staticmethod
    def _norm(v: Vec3) -> Vec3:
        ln = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
        if ln < 1e-9:
            return (0.0, 1.0, 0.0)
        return (v[0] / ln, v[1] / ln, v[2] / ln)

    def tri(self, a: Vec3, b: Vec3, c: Vec3, ua: Vec2, ub: Vec2, uc: Vec2) -> None:
        n = self._norm(self._cross(self._sub(b, a), self._sub(c, a)))
        ni = len(self.norms) + 1
        self.norms.append(n)
        vi = len(self.verts) + 1
        self.verts.extend([a, b, c])
        ti = len(self.uvs) + 1
        self.uvs.extend([ua, ub, uc])
        self.faces.append((self.current_mat, [(vi, ti, ni), (vi + 1, ti + 1, ni), (vi + 2, ti + 2, ni)]))

    def quad(self, a: Vec3, b: Vec3, c: Vec3, d: Vec3, u_scale: float = 1.0, v_scale: float = 1.0) -> None:
        self.tri(a, b, c, (0.0, 0.0), (u_scale, 0.0), (u_scale, v_scale))
        self.tri(a, c, d, (0.0, 0.0), (u_scale, v_scale), (0.0, v_scale))

    def box(self, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, uv: float = 1.0) -> None:
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        p000 = (cx - hx, cy - hy, cz - hz)
        p100 = (cx + hx, cy - hy, cz - hz)
        p110 = (cx + hx, cy + hy, cz - hz)
        p010 = (cx - hx, cy + hy, cz - hz)
        p001 = (cx - hx, cy - hy, cz + hz)
        p101 = (cx + hx, cy - hy, cz + hz)
        p111 = (cx + hx, cy + hy, cz + hz)
        p011 = (cx - hx, cy + hy, cz + hz)
        self.quad(p001, p101, p111, p011, sx * uv, sy * uv)  # +Z
        self.quad(p100, p000, p010, p110, sx * uv, sy * uv)  # -Z
        self.quad(p101, p100, p110, p111, sz * uv, sy * uv)  # +X
        self.quad(p000, p001, p011, p010, sz * uv, sy * uv)  # -X
        self.quad(p011, p111, p110, p010, sx * uv, sz * uv)  # +Y
        self.quad(p000, p100, p101, p001, sx * uv, sz * uv)  # -Y

    def frustum(
        self,
        cx: float,
        y0: float,
        y1: float,
        cz: float,
        r0: float,
        r1: float,
        segs: int = 16,
        cap_top: bool = True,
        cap_bot: bool = False,
        rot: float = 0.0,
    ) -> None:
        for i in range(segs):
            a0 = rot + 2.0 * math.pi * i / segs
            a1 = rot + 2.0 * math.pi * (i + 1) / segs
            c0, s0 = math.cos(a0), math.sin(a0)
            c1, s1 = math.cos(a1), math.sin(a1)
            b0 = (cx + r0 * c0, y0, cz + r0 * s0)
            b1 = (cx + r0 * c1, y0, cz + r0 * s1)
            t1 = (cx + r1 * c1, y1, cz + r1 * s1)
            t0 = (cx + r1 * c0, y1, cz + r1 * s0)
            u0, u1 = i / segs * 2.0, (i + 1) / segs * 2.0
            self.tri(b0, t1, b1, (u0, 0.0), (u1, 1.0), (u1, 0.0))
            self.tri(b0, t0, t1, (u0, 0.0), (u0, 1.0), (u1, 1.0))
            if cap_top and r1 > 1e-4:
                self.tri((cx, y1, cz), t1, t0, (0.5, 0.5), (0.5 + 0.5 * c1, 0.5 + 0.5 * s1), (0.5 + 0.5 * c0, 0.5 + 0.5 * s0))
            if cap_bot and r0 > 1e-4:
                self.tri((cx, y0, cz), b0, b1, (0.5, 0.5), (0.5 + 0.5 * c0, 0.5 + 0.5 * s0), (0.5 + 0.5 * c1, 0.5 + 0.5 * s1))

    def tapered_box(
        self,
        cx: float,
        y0: float,
        y1: float,
        cz: float,
        sx0: float,
        sz0: float,
        sx1: float,
        sz1: float,
    ) -> None:
        hx0, hz0 = sx0 * 0.5, sz0 * 0.5
        hx1, hz1 = sx1 * 0.5, sz1 * 0.5
        b0 = (cx - hx0, y0, cz + hz0)
        b1 = (cx + hx0, y0, cz + hz0)
        b2 = (cx + hx0, y0, cz - hz0)
        b3 = (cx - hx0, y0, cz - hz0)
        t0 = (cx - hx1, y1, cz + hz1)
        t1 = (cx + hx1, y1, cz + hz1)
        t2 = (cx + hx1, y1, cz - hz1)
        t3 = (cx - hx1, y1, cz - hz1)
        self.quad(b0, b1, t1, t0, 2.0, 1.0)
        self.quad(b1, b2, t2, t1, 2.0, 1.0)
        self.quad(b2, b3, t3, t2, 2.0, 1.0)
        self.quad(b3, b0, t0, t3, 2.0, 1.0)
        self.quad(t0, t1, t2, t3, 2.0, 2.0)

    def gable_roof(self, cx: float, y_base: float, cz: float, sx: float, sz: float, h: float) -> None:
        hx, hz = sx * 0.5, sz * 0.5
        fl = (cx - hx, y_base, cz + hz)
        fr = (cx + hx, y_base, cz + hz)
        bl = (cx - hx, y_base, cz - hz)
        br = (cx + hx, y_base, cz - hz)
        rl = (cx - hx, y_base + h, cz)
        rr = (cx + hx, y_base + h, cz)
        self.quad(fl, fr, rr, rl, 2.5, 1.2)
        self.quad(br, bl, rl, rr, 2.5, 1.2)
        self.tri(bl, fl, rl, (0.0, 0.0), (1.0, 0.0), (0.5, 1.0))
        self.tri(fr, br, rr, (0.0, 0.0), (1.0, 0.0), (0.5, 1.0))

    def to_obj(self, mtl_name: str, obj_name: str) -> str:
        lines = [
            f"# Humanity Ten Millennia V3.0 Stage-1 model: {obj_name}",
            f"mtllib {mtl_name}",
            f"o {obj_name}",
        ]
        for vx, vy, vz in self.verts:
            lines.append(f"v {vx:.4f} {vy:.4f} {vz:.4f}")
        for u, v in self.uvs:
            lines.append(f"vt {u:.4f} {v:.4f}")
        for nx, ny, nz in self.norms:
            lines.append(f"vn {nx:.4f} {ny:.4f} {nz:.4f}")
        last_mat = None
        for mat, face in self.faces:
            if mat != last_mat:
                lines.append(f"usemtl {mat}")
                last_mat = mat
            fstr = " ".join(f"{vi}/{ti}/{ni}" for vi, ti, ni in face)
            lines.append(f"f {fstr}")
        return "\n".join(lines) + "\n"


def build_pit_hut() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("rammed_earth")
    m.frustum(0, 0.0, 0.35, 0, 2.45, 2.25, 20, cap_top=True, cap_bot=True)
    m.mat("timber")
    m.box(0.0, 0.55, 2.15, 1.15, 0.95, 0.95)
    m.box(0.0, 0.45, 2.66, 0.62, 0.78, 0.14)
    # Structural roof poles protruding around the conical ring.
    for i in range(10):
        ang = 2.0 * math.pi * i / 10.0
        m.box(2.15 * math.cos(ang), 0.42, 2.15 * math.sin(ang), 0.10, 0.55, 0.10)
    m.mat("thatch")
    m.frustum(0, 0.32, 2.65, 0, 2.68, 0.32, 20, cap_top=False)
    m.mat("terracotta")
    m.frustum(0, 2.55, 2.86, 0, 0.36, 0.28, 12, cap_top=True)
    return m


def build_stilt_granary() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("timber")
    for ix in (-1.6, 0.0, 1.6):
        for iz in (-1.1, 0.0, 1.1):
            m.frustum(ix, 0.0, 1.35, iz, 0.13, 0.11, 8, cap_top=True)
    # Raised deck platform & cross braces.
    m.box(0.0, 1.40, 0.0, 4.1, 0.18, 2.9)
    m.box(0.0, 0.65, 1.1, 3.3, 0.10, 0.10)
    m.box(0.0, 0.65, -1.1, 3.3, 0.10, 0.10)
    # Access ladder resting flush on ground plane y = 0.0.
    for lx in (-0.32, 0.32):
        m.box(lx, 0.78, 1.85, 0.08, 1.56, 0.08)
    for step in range(5):
        m.box(0.0, 0.24 + step * 0.29, 1.85, 0.62, 0.06, 0.08)
    m.mat("rammed_earth")
    m.box(0.0, 2.28, 0.0, 3.55, 1.62, 2.35)
    m.mat("timber")
    m.box(0.0, 2.15, 1.22, 0.76, 1.15, 0.10)
    m.mat("thatch")
    m.gable_roof(0.0, 3.05, 0.0, 4.35, 3.05, 1.35)
    return m


def build_pottery_kiln() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("stone")
    m.box(0.0, 0.12, 0.0, 4.8, 0.24, 3.8)
    m.mat("terracotta")
    m.frustum(-0.4, 0.24, 1.25, -0.1, 1.45, 1.35, 18, cap_top=True)
    m.frustum(-0.4, 1.25, 2.25, -0.1, 1.35, 0.78, 18, cap_top=True)
    m.frustum(-0.4, 2.25, 2.95, -0.1, 0.52, 0.36, 14, cap_top=True)
    # Firing tunnel arch.
    m.box(-0.4, 0.62, 1.45, 0.95, 0.76, 0.85)
    # Drying shelf & painted amphora jars.
    m.mat("timber")
    m.box(1.55, 0.65, 0.35, 1.25, 0.10, 1.85)
    for leg_z in (-0.45, 1.15):
        m.box(1.55, 0.38, leg_z, 1.10, 0.54, 0.10)
    m.mat("terracotta")
    for jz in (-0.25, 0.35, 0.95):
        m.frustum(1.55, 0.70, 1.12, jz, 0.18, 0.24, 10)
        m.frustum(1.55, 1.12, 1.34, jz, 0.24, 0.10, 10, cap_top=True)
    return m


def build_irrigation_weir() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("stone")
    # Stepped dam wall & flank buttresses.
    m.box(0.0, 0.42, 0.0, 6.2, 0.84, 1.25)
    m.box(0.0, 0.96, -0.25, 5.4, 0.38, 0.78)
    for px in (-2.4, -0.8, 0.8, 2.4):
        m.box(px, 1.15, 0.05, 0.58, 1.65, 1.55)
    m.mat("timber")
    # Sluice gate crossbeam & paddles.
    m.box(0.0, 1.88, 0.05, 5.6, 0.18, 0.32)
    m.box(-1.6, 1.05, 0.12, 0.88, 1.35, 0.14)
    m.box(1.6, 1.25, 0.12, 0.88, 1.25, 0.14)
    m.mat("rammed_earth")
    m.box(-3.6, 0.85, 0.0, 1.35, 1.70, 2.4)
    m.box(3.6, 0.85, 0.0, 1.35, 1.70, 2.4)
    m.mat("jade_water")
    m.box(0.0, 0.18, 1.45, 5.2, 0.24, 1.85)
    return m


def build_palisade_tower() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("timber")
    # Sharpened palisade stakes forming defensive ring arc.
    for i in range(-7, 8):
        x = i * 0.36
        z = -0.35 + 0.05 * (i * i) * 0.12
        h = 2.0 + (i % 2) * 0.28
        m.frustum(x, 0.0, h, z, 0.14, 0.13, 7)
        m.frustum(x, h, h + 0.42, z, 0.13, 0.01, 7)
    # Corner watchtower legs & deck.
    for lx in (-0.95, 0.95):
        for lz in (-0.95, 0.95):
            m.frustum(lx, 0.0, 3.85, lz - 0.9, 0.16, 0.13, 8)
    m.box(0.0, 2.65, -0.9, 2.35, 0.18, 2.35)
    m.box(0.0, 3.12, 0.22, 2.35, 0.78, 0.14)
    m.box(0.0, 3.12, -2.02, 2.35, 0.78, 0.14)
    m.mat("thatch")
    m.gable_roof(0.0, 3.88, -0.9, 2.75, 2.75, 1.15)
    return m


def build_rammed_earth_wall() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("rammed_earth")
    # Left & right battered rammed-earth city walls flanking a recessed gateway.
    m.tapered_box(-2.45, 0.0, 2.95, 0.0, 2.8, 1.9, 2.2, 1.25)
    m.tapered_box(2.45, 0.0, 2.95, 0.0, 2.8, 1.9, 2.2, 1.25)
    # Lintelled gateway bridge.
    m.tapered_box(0.0, 2.05, 3.45, 0.0, 2.4, 1.7, 2.1, 1.35)
    # Crenellations / mud-brick merlons along rampart.
    for mx in (-3.2, -2.3, -1.4, -0.45, 0.45, 1.4, 2.3, 3.2):
        h = 3.68 if abs(mx) < 1.0 else 3.22
        m.box(mx, h, 0.52, 0.52, 0.52, 0.36)
    m.mat("timber")
    # Heavy gatehouse beam posts.
    m.box(-0.98, 1.05, 0.72, 0.26, 2.10, 0.26)
    m.box(0.98, 1.05, 0.72, 0.26, 2.10, 0.26)
    m.box(0.0, 1.98, 0.72, 2.35, 0.24, 0.34)
    return m


def build_jade_altar_terrace() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("stone")
    m.frustum(0, 0.0, 0.72, 0, 3.55, 3.25, 24, cap_top=True, cap_bot=True)
    m.frustum(0, 0.72, 1.42, 0, 2.55, 2.25, 24, cap_top=True)
    m.frustum(0, 1.42, 2.05, 0, 1.55, 1.35, 24, cap_top=True)
    # Four cardinal ceremonial stairways.
    for ang_deg in (0, 90, 180, 270):
        ang = math.radians(ang_deg)
        sx, sz = math.sin(ang), math.cos(ang)
        for step in range(6):
            dist = 3.45 - step * 0.32
            h = 0.32 + step * 0.30
            m.box(sx * dist, h * 0.5, sz * dist, 0.92 if ang_deg in (0, 180) else 0.42, h, 0.42 if ang_deg in (0, 180) else 0.92)
    # Central jade cong ritual pillar & altar brazier.
    m.mat("jade_water")
    m.box(0.0, 2.75, 0.0, 0.78, 1.42, 0.78)
    m.frustum(0.0, 2.75, 3.52, 0.0, 0.32, 0.32, 16, cap_top=True)
    m.mat("bronze")
    m.frustum(0.0, 2.05, 2.26, 0.0, 0.68, 0.76, 16, cap_top=True)
    return m


def build_copper_foundry() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("rammed_earth")
    # Courtyard low mud-brick perimeter.
    m.box(0.0, 0.12, 0.0, 5.2, 0.24, 4.4)
    m.box(0.0, 0.65, -2.05, 5.2, 0.95, 0.34)
    m.box(-2.45, 0.65, -0.2, 0.34, 0.95, 3.8)
    # Domed clay shaft smelting furnace.
    m.mat("terracotta")
    m.frustum(-0.85, 0.24, 1.55, -0.55, 1.05, 0.85, 16, cap_top=True)
    m.frustum(-0.85, 1.55, 2.85, -0.55, 0.85, 0.38, 16, cap_top=True)
    m.mat("stone")
    # Casting workbench + stone axe mold.
    m.box(1.35, 0.68, 0.45, 1.55, 0.88, 1.15)
    m.mat("bronze")
    # Stacked oxhide-inspired copper ingots.
    for row in range(3):
        m.box(1.35, 1.18 + row * 0.14, 0.45, 0.95 - row * 0.12, 0.12, 0.52)
    m.box(-0.85, 0.55, 0.55, 0.55, 0.48, 0.58)
    m.mat("timber")
    # Bellows frame & ore rack.
    m.box(0.35, 0.55, -0.55, 0.95, 0.18, 0.45)
    return m


def build_ziggurat_temple() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("rammed_earth")
    # Monumental 3-tier stepped mud-brick ziggurat with battered slopes.
    m.tapered_box(0.0, 0.0, 1.85, 0.0, 6.8, 5.4, 6.1, 4.7)
    m.tapered_box(0.0, 1.85, 3.35, 0.0, 4.8, 3.7, 4.2, 3.15)
    m.tapered_box(0.0, 3.35, 4.55, 0.0, 3.1, 2.35, 2.7, 1.95)
    # Recessed pilaster buttresses on lower tier front face.
    for px in (-2.5, -1.6, 1.6, 2.5):
        m.box(px, 0.92, 2.58, 0.36, 1.78, 0.32)
    # Grand front ceremonial stair ramp + two angled side flights.
    m.mat("stone")
    for s in range(9):
        m.box(0.0, (s + 1) * 0.19, 3.65 - s * 0.24, 1.35, 0.22, 0.34)
    m.box(0.0, 2.48, 1.98, 0.95, 1.45, 0.72)
    # Crowning shrine sanctuary.
    m.mat("terracotta")
    m.box(0.0, 5.18, 0.0, 1.85, 1.25, 1.35)
    m.mat("bronze")
    m.box(0.0, 5.88, 0.0, 2.02, 0.18, 1.52)
    m.box(0.0, 5.02, 0.72, 0.56, 0.88, 0.12)
    return m


def build_stone_quay_dock() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("stone")
    # Stepped limestone quay platform descending toward the river.
    m.box(0.0, 0.75, -1.25, 5.8, 1.50, 2.2)
    m.box(0.0, 0.45, 0.25, 5.8, 0.90, 0.85)
    m.box(0.0, 0.22, 1.05, 5.8, 0.44, 0.75)
    # Mooring stone bollards.
    for bx in (-2.1, -0.7, 0.7, 2.1):
        m.frustum(bx, 1.50, 1.95, -0.35, 0.18, 0.14, 10, cap_top=True)
    m.mat("timber")
    # Jutting river pier planks + support pilings.
    m.box(0.0, 0.58, 2.45, 1.85, 0.16, 2.4)
    for px in (-0.75, 0.75):
        for pz in (1.75, 2.85, 3.45):
            m.frustum(px, 0.0, 1.15, pz, 0.11, 0.10, 8, cap_top=True)
    # Market awning posts & cargo crates.
    for ax in (-1.8, 0.0):
        m.box(ax, 2.35, -1.65, 0.12, 1.75, 0.12)
        m.box(ax, 2.35, -0.65, 0.12, 1.75, 0.12)
    m.mat("thatch")
    m.box(-0.9, 3.22, -1.15, 2.35, 0.14, 1.45)
    m.mat("terracotta")
    for jx in (1.25, 1.75, 2.25):
        m.frustum(jx, 1.50, 2.02, -1.25, 0.22, 0.14, 10, cap_top=True)
    return m


def build_reed_river_boat() -> MeshBuilder:
    m = MeshBuilder()
    # Thin river-water display base seated flush at y = 0.0.
    m.mat("jade_water")
    m.box(0.0, 0.05, 0.0, 7.0, 0.10, 2.8)
    m.mat("thatch")
    # Graceful crescent-shaped reed-bundle hull segments.
    segs = 12
    for i in range(segs):
        t0 = -1.0 + 2.0 * i / segs
        t1 = -1.0 + 2.0 * (i + 1) / segs
        tm = (t0 + t1) * 0.5
        x0, x1 = t0 * 3.1, t1 * 3.1
        y0 = 0.25 + (t0 * t0) * 1.15
        y1 = 0.25 + (t1 * t1) * 1.15
        w0 = max(0.18, 0.92 * (1.0 - t0 * t0 * 0.85))
        w1 = max(0.18, 0.92 * (1.0 - t1 * t1 * 0.85))
        cx = (x0 + x1) * 0.5
        cy = (y0 + y1) * 0.5
        length = abs(x1 - x0) + 0.08
        m.box(cx, cy, 0.0, length, 0.42 + (tm * tm) * 0.12, (w0 + w1))
    # Curled prow & stern finials.
    m.frustum(-3.05, 1.35, 2.15, 0.0, 0.26, 0.08, 10, cap_top=True)
    m.frustum(3.05, 1.35, 2.15, 0.0, 0.26, 0.08, 10, cap_top=True)
    m.mat("timber")
    # Deck planking, mast & cargo jars.
    m.box(0.0, 0.62, 0.0, 3.2, 0.10, 1.38)
    m.frustum(0.0, 0.65, 3.45, 0.0, 0.09, 0.06, 8, cap_top=True)
    m.box(0.0, 2.95, 0.0, 0.08, 0.08, 2.85)
    m.mat("terracotta")
    m.frustum(-0.8, 0.66, 1.25, 0.25, 0.22, 0.12, 10, cap_top=True)
    m.frustum(0.75, 0.66, 1.18, -0.22, 0.20, 0.11, 10, cap_top=True)
    return m


def build_standing_stone_dial() -> MeshBuilder:
    m = MeshBuilder()
    m.mat("stone")
    # Outer solar horizon stone ring base.
    m.frustum(0.0, 0.0, 0.28, 0.0, 3.85, 3.65, 24, cap_top=True, cap_bot=True)
    # 12 graduated solar solstice & equinox marker megaliths.
    for i in range(12):
        ang = 2.0 * math.pi * i / 12.0
        mx, mz = 3.15 * math.cos(ang), 3.15 * math.sin(ang)
        h = 2.35 if i % 3 == 0 else 1.45
        m.box(mx, 0.28 + h * 0.5, mz, 0.42, h, 0.34)
    # Tall central gnomon obelisk casting seasonal shadows.
    m.tapered_box(0.0, 0.28, 3.85, 0.0, 0.85, 0.85, 0.34, 0.34)
    m.mat("bronze")
    m.frustum(0.0, 3.85, 4.35, 0.0, 0.24, 0.02, 4, cap_top=False, rot=math.pi / 4.0)
    return m


MTL_CONTENT = """# Humanity Ten Millennia V3.0 Stage-1 Material Library
newmtl rammed_earth
Ka 0.22 0.18 0.13
Kd 0.72 0.59 0.42
Ks 0.08 0.07 0.06
Ns 12.0

newmtl terracotta
Ka 0.24 0.12 0.08
Kd 0.74 0.39 0.24
Ks 0.12 0.10 0.08
Ns 20.0

newmtl stone
Ka 0.18 0.18 0.17
Kd 0.62 0.60 0.56
Ks 0.15 0.15 0.14
Ns 26.0

newmtl timber
Ka 0.16 0.11 0.07
Kd 0.48 0.33 0.20
Ks 0.08 0.07 0.06
Ns 10.0

newmtl thatch
Ka 0.20 0.17 0.10
Kd 0.68 0.58 0.34
Ks 0.04 0.04 0.03
Ns 6.0

newmtl bronze
Ka 0.22 0.17 0.08
Kd 0.78 0.60 0.28
Ks 0.62 0.52 0.30
Ns 64.0

newmtl jade_water
Ka 0.10 0.20 0.18
Kd 0.28 0.62 0.56
Ks 0.42 0.54 0.50
Ns 48.0
"""

SPECS = [
    ("neolithic_pit_hut", "半地穴茅草居址", 0, "loess_terrace", "晚石器聚落常见半地穴圆形居室，木柱围护、茅草锥顶兼设烟孔，冬暖夏凉。", build_pit_hut),
    ("stilt_granary", "干栏式木桩公仓", 1, "dense_forest", "河姆渡与长江流域高脚干栏木仓，架空防潮防鼠并配活动木梯，守护初兴余粮。", build_stilt_granary),
    ("pottery_kiln", "彩陶升焰窑址", 1, "loess_terrace", "双层陶窑控火烧制彩绘双耳瓶与灰陶储罐，标志着定居手工业与仓储革命。", build_pottery_kiln),
    ("irrigation_weir", "木石分水堰闸", 2, "river_bend", "大河冲积平原引洪灌溉枢纽，以夯土翼堤与活动木闸调配春汛来水。", build_irrigation_weir),
    ("palisade_tower", "木栅了望哨楼", 2, "dense_forest", "削尖圆木构成的环壕寨墙与角楼瞭望台，抵御游部突袭与保护牲畜。", build_palisade_tower),
    ("rammed_earth_wall", "版筑夯土城垣", 3, "loess_terrace", "收分斜壁板筑城墙配过梁城门与泥砖垛口，象征酋邦向早期城邦跃迁。", build_rammed_earth_wall),
    ("jade_altar_terrace", "三层玉琮祭坛", 3, "mountain_pass", "良渚风格三重圆台祭坛与四方石阶，顶端伫立玉琮礼柱与青铜火盆。", build_jade_altar_terrace),
    ("copper_foundry", "鼓风冶铜作坊", 3, "foothills", "铜石并用期封闭庭院冶炼炉，陶管鼓风铸造铜斧与牛皮形铜锭储备。", build_copper_foundry),
    ("ziggurat_temple", "三阶泥砖神塔", 5, "alluvial_fan", "乌鲁克/苏美尔风格层叠泥砖圣塔，三重祭道直抵山顶神庙，彰显早期奴隶城邦秩序。", build_ziggurat_temple),
    ("stone_quay_dock", "石砌河港码头", 4, "coastal_delta", "梯级青石河岸码头配系船石墩、木栈桥与遮阳货棚，支撑易物早市与漕运。", build_stone_quay_dock),
    ("reed_river_boat", "束苇曲首河舟", 2, "marsh_edge", "弯月形捆扎芦苇平底驳船，前后翘首破浪，装载陶罐粮袋通航河网。", build_reed_river_boat),
    ("standing_stone_dial", "立石日晷观象圈", 4, "highland_steppe", "十二方位立石与中心测影方尖碑，校正春分夏至农时与汛期预警历法。", build_standing_stone_dial),
]


def main() -> int:
    out_dir = Path("godot-pre/assets/packs/v3_models")
    out_dir.mkdir(parents=True, exist_ok=True)
    mtl_name = "stage1_materials.mtl"
    (out_dir / mtl_name).write_text(MTL_CONTENT, encoding="utf-8")

    entries = []
    total_verts = 0
    total_tris = 0
    for key, title, phase, pbr_biome, desc, builder in SPECS:
        mesh = builder()
        obj_path = out_dir / f"{key}.obj"
        obj_path.write_text(mesh.to_obj(mtl_name, key), encoding="utf-8")
        nv = len(mesh.verts)
        nt = len(mesh.faces)
        total_verts += nv
        total_tris += nt
        entries.append({
            "id": key,
            "file": f"{key}.obj",
            "title": title,
            "phase": phase,
            "pbr_biome": pbr_biome,
            "desc": desc,
            "vertices": nv,
            "triangles": nt,
        })
        print(f"[model] {key}.obj  verts={nv}  tris={nt}")

    manifest = {
        "schema": "htm-v3-models-1",
        "mtl": mtl_name,
        "count": len(entries),
        "total_vertices": total_verts,
        "total_triangles": total_tris,
        "models": entries,
    }
    (out_dir / "models_manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"DONE {len(entries)} Stage-1 3D models ({total_verts} verts, {total_tris} tris) -> {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
