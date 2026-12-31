#!/usr/bin/env python3
"""Offline deterministic China 216-node map raster & matte atlas compiler (Phase 1).

Generates strictly `gl_compatibility`-safe (`<= 4096`) lossless assets:
  - godot-pre/assets/packs/china_map/province_id_rg8.png   (4096x2048 RG8 nearest-neighbor ID map)
  - godot-pre/assets/packs/china_map/dem_height.png        (4096x2048 L16/L8-compatible elevation DEM)
  - godot-pre/assets/packs/china_map/flow_bathymetry.png   (2048x1024 RGBA8 flow vector + bathymetry + floodplain)
  - godot-pre/assets/packs/china_atlases/atlases_manifest.json (6 shared 2K matte PBR ORM atlas specs)

Zero external network calls; uses Python 3.12 stdlib + NumPy + Pillow.
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
META_JSON = ROOT / "godot-pre" / "assets" / "packs" / "china_map" / "china_216_meta.json"
OUT_MAP = ROOT / "godot-pre" / "assets" / "packs" / "china_map"
OUT_ATLAS = ROOT / "godot-pre" / "assets" / "packs" / "china_atlases"


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build_china_maps(meta: dict) -> dict:
    OUT_MAP.mkdir(parents=True, exist_ok=True)
    nodes = meta["nodes"]
    # Build coarse 512x256 Voronoi + organic jitter, then nearest-upscale 8x to exact 4096x2048
    cw, ch = 512, 256
    yy, xx = np.mgrid[0:ch, 0:cw].astype(np.float32)
    u = (xx + 0.5) / cw
    v = (yy + 0.5) / ch

    # Deterministic organic shoreline/domain warp so borders feel natural, not straight hexagons
    warp_x = 0.012 * np.sin(v * 23.0 + u * 7.0) + 0.006 * np.cos(u * 41.0 - v * 17.0)
    warp_y = 0.012 * np.cos(u * 19.0 - v * 11.0) + 0.006 * np.sin(v * 37.0 + u * 13.0)
    uw = np.clip(u + warp_x, 0.0, 1.0)
    vw = np.clip(v + warp_y, 0.0, 1.0)

    nx = np.array([float(n["u"]) for n in nodes], dtype=np.float32)
    ny = np.array([float(n["v"]) for n in nodes], dtype=np.float32)
    nids = np.array([int(n["id"]) for n in nodes], dtype=np.uint16)
    nelev = np.array([float(n.get("elevation_m", 200)) for n in nodes], dtype=np.float32)

    # Chunked nearest-neighbor Voronoi (fast, low memory)
    best_dist = np.full((ch, cw), 1e9, dtype=np.float32)
    second_dist = np.full((ch, cw), 1e9, dtype=np.float32)
    best_idx = np.zeros((ch, cw), dtype=np.int32)
    for i in range(len(nodes)):
        d2 = (uw - nx[i]) ** 2 + ((vw - ny[i]) * 0.72) ** 2
        closer = d2 < best_dist
        second_dist = np.where(closer, best_dist, np.minimum(second_dist, d2))
        best_dist = np.where(closer, d2, best_dist)
        best_idx = np.where(closer, i, best_idx)

    # Ocean mask on far southeast coast
    ocean_mask = (uw > 0.78 + 0.09 * np.sin(vw * 9.0)) & (vw > 0.44 - 0.14 * (uw - 0.78)) & (best_dist > 0.0022)
    ocean_mask |= (uw > 0.90) & (vw > 0.25) & (best_dist > 0.0018)

    # Encode 16-bit ID into RG8 (R = low byte, G = high byte, 0 = sea)
    pid_grid = nids[best_idx].copy()
    pid_grid[ocean_mask] = 0

    rg_small = np.zeros((ch, cw, 3), dtype=np.uint8)
    rg_small[..., 0] = (pid_grid & 0xFF).astype(np.uint8)
    rg_small[..., 1] = ((pid_grid >> 8) & 0xFF).astype(np.uint8)
    rg_small[..., 2] = 0
    id_img = Image.fromarray(rg_small, mode="RGB").resize((4096, 2048), resample=Image.NEAREST)
    id_path = OUT_MAP / "province_id_rg8.png"
    id_img.save(id_path, format="PNG", compress_level=6)

    # Elevation DEM (4096x2048): smooth macro Chinese topography + node elevations
    elev = nelev[best_idx] * 0.55
    # Tibetan plateau west lift, Qinling spine, Loess plateau, coastal plain drop
    tibet = np.exp(-(((uw - 0.16) / 0.19) ** 2 + ((vw - 0.56) / 0.24) ** 2)) * 3200.0
    loess = np.exp(-(((uw - 0.44) / 0.14) ** 2 + ((vw - 0.34) / 0.12) ** 2)) * 900.0
    qinling = np.exp(-(((uw - 0.42) / 0.12) ** 2 + ((vw - 0.52) / 0.045) ** 2)) * 1200.0
    micro = 140.0 * np.sin(uw * 31.0) * np.cos(vw * 27.0) + 70.0 * np.sin(uw * 73.0 + vw * 59.0)
    dem = np.clip(elev + tibet + loess + qinling + micro, 0.0, 4800.0)
    dem[ocean_mask] = 0.0
    dem_u8 = np.clip((dem / 4800.0) * 255.0, 0, 255).astype(np.uint8)
    dem_img = Image.fromarray(dem_u8, mode="L").resize((4096, 2048), resample=Image.BILINEAR)
    dem_path = OUT_MAP / "dem_height.png"
    dem_img.save(dem_path, format="PNG", compress_level=6)

    # Flow vector + bathymetry + floodplain mask (2048x1024 RGBA8)
    # R: flow_x (128 neutral), G: flow_y (128 neutral), B: bathymetry/depth, A: floodplain/river proximity
    yr_center = 0.34 + 0.06 * np.sin((uw - 0.25) * 9.0)
    yz_center = 0.62 + 0.04 * np.cos((uw - 0.20) * 8.0)
    yr_dist = np.abs(vw - yr_center)
    yz_dist = np.abs(vw - yz_center)
    river_prox = np.maximum(
        np.exp(-((yr_dist / 0.018) ** 2)) * ((uw > 0.22) & (uw < 0.84)),
        np.exp(-((yz_dist / 0.020) ** 2)) * ((uw > 0.24) & (uw < 0.88)),
    )
    depth = np.where(ocean_mask, np.clip(180.0 + (uw - 0.75) * 280.0, 90, 255), np.clip(river_prox * 190.0, 0, 255))
    floodplain = np.clip(np.exp(-((yr_dist / 0.055) ** 2)) * 200.0 + np.exp(-((yz_dist / 0.06) ** 2)) * 180.0, 0, 255)
    floodplain[ocean_mask] = 0

    flow_rgba = np.zeros((ch, cw, 4), dtype=np.uint8)
    flow_rgba[..., 0] = np.clip(128 + 90 * (river_prox + ocean_mask.astype(np.float32) * 0.3), 0, 255).astype(np.uint8)
    flow_rgba[..., 1] = np.clip(128 + 30 * np.cos(uw * 11.0), 0, 255).astype(np.uint8)
    flow_rgba[..., 2] = depth.astype(np.uint8)
    flow_rgba[..., 3] = floodplain.astype(np.uint8)
    flow_img = Image.fromarray(flow_rgba, mode="RGBA").resize((2048, 1024), resample=Image.BILINEAR)
    flow_path = OUT_MAP / "flow_bathymetry.png"
    flow_img.save(flow_path, format="PNG", compress_level=6)

    return {
        "province_id_rg8": {"file": id_path.name, "size": [4096, 2048], "sha256": sha256_file(id_path)},
        "dem_height": {"file": dem_path.name, "size": [4096, 2048], "sha256": sha256_file(dem_path)},
        "flow_bathymetry": {"file": flow_path.name, "size": [2048, 1024], "sha256": sha256_file(flow_path)},
    }


def build_matte_atlases_manifest() -> Path:
    OUT_ATLAS.mkdir(parents=True, exist_ok=True)
    materials = [
        {"name": "rammed_earth_loess", "albedo_hex": "#A8875A", "roughness": 0.90, "metallic": 0.0, "emissive": 0.0, "ao_strength": 0.85, "basis_format": "ORM_RGTC_2K"},
        {"name": "grey_brick_han", "albedo_hex": "#6E706A", "roughness": 0.84, "metallic": 0.0, "emissive": 0.0, "ao_strength": 0.80, "basis_format": "ORM_RGTC_2K"},
        {"name": "raw_timber_cedar", "albedo_hex": "#7D5F42", "roughness": 0.82, "metallic": 0.0, "emissive": 0.0, "ao_strength": 0.78, "basis_format": "ORM_RGTC_2K"},
        {"name": "terracotta_unbaked", "albedo_hex": "#9E5E42", "roughness": 0.86, "metallic": 0.0, "emissive": 0.0, "ao_strength": 0.80, "basis_format": "ORM_RGTC_2K"},
        {"name": "lacquer_chu_black_red", "albedo_hex": "#7A2820", "roughness": 0.42, "metallic": 0.02, "emissive": 0.0, "ao_strength": 0.65, "basis_format": "ORM_RGTC_2K"},
        {"name": "patinated_bronze_ding", "albedo_hex": "#6E7B64", "roughness": 0.66, "metallic": 0.72, "emissive": 0.0, "ao_strength": 0.75, "basis_format": "ORM_RGTC_2K"},
        {"name": "mineral_azurite_stone", "albedo_hex": "#3B6275", "roughness": 0.88, "metallic": 0.0, "emissive": 0.0, "ao_strength": 0.82, "basis_format": "ORM_RGTC_2K"},
        {"name": "bamboo_slip_parchment", "albedo_hex": "#EAE0C8", "roughness": 0.78, "metallic": 0.0, "emissive": 0.0, "ao_strength": 0.60, "basis_format": "ORM_RGTC_2K"},
    ]
    manifest = {
        "schema": "htm-v4-china-atlases-1",
        "max_texture_dim": 2048,
        "vram_budget_mb": 320,
        "materials": materials,
        "atlases": [
            {"id": "atlas_earth_masonry", "resolution": 2048, "channels": "ORM+RGTC", "slots": ["rammed_earth_loess", "grey_brick_han"]},
            {"id": "atlas_timber_thatch", "resolution": 2048, "channels": "ORM+RGTC", "slots": ["raw_timber_cedar", "bamboo_slip_parchment"]},
            {"id": "atlas_ceramic_lacquer", "resolution": 2048, "channels": "ORM+RGTC", "slots": ["terracotta_unbaked", "lacquer_chu_black_red"]},
            {"id": "atlas_bronze_jade", "resolution": 2048, "channels": "ORM+RGTC", "slots": ["patinated_bronze_ding", "mineral_azurite_stone"]},
            {"id": "atlas_terrain_river", "resolution": 2048, "channels": "ORM+RGTC", "slots": ["rammed_earth_loess", "mineral_azurite_stone"]},
            {"id": "atlas_han_roof_tile", "resolution": 2048, "channels": "ORM+RGTC", "status": "procedural_spec", "slots": ["grey_brick_han", "raw_timber_cedar"]},
        ],
    }
    path = OUT_ATLAS / "atlases_manifest.json"
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return path


def main() -> int:
    if not META_JSON.is_file():
        print(f"Missing {META_JSON}; run tools/compile_v4_data.py first", file=sys.stderr)
        return 1
    meta = json.loads(META_JSON.read_text(encoding="utf-8"))
    maps = build_china_maps(meta)
    atlas_path = build_matte_atlases_manifest()
    print(json.dumps({"maps": maps, "atlas_manifest": str(atlas_path)}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
