"""Deterministic WW1 Juniper Trench 256 m pocket compiler (pure stdlib).

Compiles the 256 m (frontage) x 320 m (depth) playable pocket world inside the
`ancre_trois_tilleuls` 1024 m sector context from the approved sector layout
(`game/data/eras/ww1/sector_ancre_juniper.json`):

  game/assets/eras/ww1/pocket/pocket.height16.bin    513x641 uint16 0.5 m heightfield
  game/assets/eras/ww1/pocket/pocket.splat_hero.bin  512x640 RGBA8 (mud/clay/earth/wet)
  game/assets/eras/ww1/pocket/pocket.splat_extra.bin 512x640 RGBA8 (scorch/gravel/rubble/subsoil)
  game/assets/eras/ww1/pocket/pocket.terrain.bin     JPT1 4x5 chunked 1.28 m render mesh
  game/assets/eras/ww1/pocket/pocket.strip.bin       JTM1 0.25 m corridor strip mesh
  game/assets/eras/ww1/pocket/pocket.shadow.bin      JTM1 3.2 m shadow proxy
  game/assets/eras/ww1/pocket/pocket.apron.bin       JTM1 16 m outer apron ring
  game/assets/eras/ww1/pocket/pocket.water.bin       JTW1 separate water mesh (basin/craters/sumps)
  game/assets/eras/ww1/pocket/pocket.fixtures.json   runtime sampler parity fixtures
  game/assets/eras/ww1/pocket/pocket.meta.json       bounds, network, anchors, metrics
  game/assets/eras/ww1/pocket/pocket_kit.json        deterministic 42-module kit placement

The 8-layer terrain shader, 2K atlases, 512 detail LUT and HDRI sky stay shared
with the 128 m look-dev patch under `game/assets/eras/ww1/terrain/`.
"""

from __future__ import annotations

import argparse
import json
import math
import struct
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import pocket_field as pf  # noqa: E402
import build_terrain as bt  # noqa: E402

REPO_ROOT = SCRIPT_DIR.parents[1]
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "pocket"
SECTOR_PATH = REPO_ROOT / "game" / "data" / "eras" / "ww1" / "sector_ancre_juniper.json"
PREFIX = "pocket"


def _round_list(values: Sequence[float], nd: int = 4) -> List[float]:
    return [round(float(v), nd) for v in values]


def measure_trench(field: pf.Field, sp: pf.WorldSpec) -> Dict[str, Any]:
    """Measure the compiled strip/trench cross-section against WW1 standards."""
    front = next(pl for pl in sp.polylines if pl.id == "british_front_line")
    # collect bay segments (horizontal, kind bay, full scale)
    bays: List[Tuple[float, float, float]] = []
    for seg in front.segments:
        if (seg.kind == "bay" and abs(seg.tz) < 1e-6 and seg.length >= 3.0
                and seg.scale0 >= 0.999 and seg.scale1 >= 0.999):
            bays.append(((seg.ax + seg.bx) * 0.5, seg.az, seg.length))
    depths: List[float] = []
    widths: List[float] = []
    steps: List[float] = []
    for cx, cz, _L in bays:
        # facing -z: d positive toward -z, floor spans d[-0.72, 0.56]
        floor_h = field.ground_height(cx, cz)
        # undisturbed reference ground outside the trench spoil (rear first, then front, else analytic)
        sp_w = pf.spec()
        g_ref = None
        for (rx, rz) in ((cx, cz + 3.6), (cx, cz - 4.2)):
            csr = pf.corridor_sample(sp_w, rx, rz)
            if csr.cut >= 0.0 and csr.spoil <= 0.02:
                g_ref = field.ground_height(rx, rz)
                break
        if g_ref is None:
            g_ref = pf.base_spur(cx, cz) + pf.micro_sym(cx, cz)
        depths.append(g_ref - floor_h)
        # floor span along lateral scan where height within 7 cm of floor
        lo = None
        hi = None
        for k in range(-70, 70):
            d = k * 0.02
            h = field.ground_height(cx, cz - d)
            if abs(h - floor_h) <= 0.07:
                if lo is None:
                    lo = d
                hi = d
        widths.append((hi - lo) if lo is not None and hi is not None else 0.0)
        # fire step tread centre at d=+0.90 (toward NML = -z; tread spans 0.66..1.14)
        tread_h = field.ground_height(cx, cz - 0.90)
        steps.append(tread_h - floor_h)
    # traverse spacing from traverse rear segments along x
    trav_x: List[float] = []
    for seg in front.segments:
        if seg.kind == "traverse" and abs(seg.tz) < 1e-6 and seg.az > 90.0:
            trav_x.append((seg.ax + seg.bx) * 0.5)
    trav_x.sort()
    spacing = [trav_x[i + 1] - trav_x[i] for i in range(len(trav_x) - 1)] if len(trav_x) > 1 else [0.0]
    # comm trench depth/floor at mid of comm center front polyline
    comm_pl = next(pl for pl in sp.polylines if pl.id == "british_comm_center_front")
    lens = pf.polyline_lengths(comm_pl.points)
    cxm, czm, ctx, ctz = pf.polyline_sample(comm_pl.points, lens[-1] * 0.30)
    cnx, cnz = -ctz, ctx
    comm_floor = field.ground_height(cxm, czm)
    cnx, cnz = -ctz, ctx
    comm_ref = 0.5 * (
        field.ground_height(cxm + cnx * 4.5, czm + cnz * 4.5)
        + field.ground_height(cxm - cnx * 4.5, czm - cnz * 4.5)
    )
    lo = None
    hi = None
    for k in range(-45, 45):
        d = k * 0.02
        h = field.ground_height(cxm + cnx * d, czm + cnz * d)
        if abs(h - comm_floor) <= 0.07:
            if lo is None:
                lo = d
            hi = d
    comm_width = (hi - lo) if lo is not None and hi is not None else 0.0
    comm_depth = comm_ref - comm_floor

    def med(vals: Sequence[float]) -> float:
        s = sorted(vals)
        return s[len(s) // 2] if s else 0.0

    design = {
        "bay_depth_m": pf.bt.BAY_DEPTH,
        "bay_floor_width_m": round(pf.bt.BAY_FLOOR_FRONT - pf.bt.BAY_FLOOR_REAR, 3),
        "fire_step_height_m": pf.POCKET_STEP_H,
        "fire_step_width_m": pf.bt.BAY_STEP_WIDTH,
        "parapet_height_m": pf.bt.PARAPET_HEIGHT,
        "parapet_width_m": pf.bt.PARAPET_WIDTH,
        "parados_height_m": pf.bt.PARADOS_HEIGHT,
        "parados_width_m": pf.bt.PARADOS_WIDTH,
        "comm_depth_m": pf.COMM_DEPTH,
        "comm_floor_width_m": round(pf.COMM_HALF * 2.0, 3),
        "sap_depth_m": pf.SAP_DEPTH,
        "strongpoint_depth_m": pf.STRONG_DEPTH,
        "traverse_interval_m": round(pf.TRAVERSE_PERIOD, 3),
    }
    measured = {
        "bay_count": len(bays),
        "bay_depth_median_m": round(med(depths), 3),
        "bay_depth_min_m": round(min(depths), 3) if depths else 0.0,
        "bay_depth_max_m": round(max(depths), 3) if depths else 0.0,
        "floor_width_median_m": round(med(widths), 3),
        "floor_width_min_m": round(min(widths), 3) if widths else 0.0,
        "fire_step_median_m": round(med(steps), 3),
        "fire_step_max_m": round(max(steps), 3) if steps else 0.0,
        "traverse_spacing_median_m": round(med(spacing), 3),
        "traverse_spacing_min_m": round(min(spacing), 3) if spacing else 0.0,
        "traverse_spacing_max_m": round(max(spacing), 3) if spacing else 0.0,
        "comm_depth_measured_m": round(comm_depth, 3),
        "comm_floor_width_measured_m": round(comm_width, 3),
    }
    return {"design": design, "measured": measured}


def _fire_lip_anchors(sectors: Dict[str, Any]) -> List[Tuple[float, float, float, float]]:
    """Fire-position lips from the sector combat nodes (both sides). The facing
    points toward No Man's Land: British face -Z, German face +Z (mirrored)."""
    fire_roles = {
        "front_bay_1", "front_bay_2", "front_traverse", "front_strongpoint",
        "front_dugout_position", "listening_post",
    }
    face = {pf.SIDE_BRITISH: (0.0, -1.0), pf.SIDE_GERMAN: (0.0, 1.0)}
    out: List[Tuple[float, float, float, float]] = []
    for node in sectors.get("trench_nodes", []):
        if str(node.get("role", "")) not in fire_roles:
            continue
        pos = node.get("pos", [0.0, 0.0])
        fx, fz = face.get(str(node.get("side", "")), (0.0, -1.0))
        out.append((float(pos[0]), float(pos[1]), fx, fz))
    return out


def build_all(out_dir: Path, preview_dir: Optional[Path] = None, with_kit: bool = True,
              hf_cache: Optional[Path] = None) -> Dict[str, Any]:
    t0 = time.time()
    sp = pf.spec()
    sectors_fire = json.loads(SECTOR_PATH.read_text(encoding="utf-8"))
    pf.register_fire_lips(_fire_lip_anchors(sectors_fire))
    timings: Dict[str, float] = {}

    t = time.time()
    if hf_cache is not None and hf_cache.is_file():
        raw = hf_cache.read_bytes()
        q = list(struct.unpack(f"<{pf.NX * pf.NZ}H", raw))
        hq = [pf.dequantize_height(v) for v in q]
    else:
        q, hq = pf.build_heightfield()
        if hf_cache is not None:
            hf_cache.parent.mkdir(parents=True, exist_ok=True)
            hf_cache.write_bytes(struct.pack(f"<{pf.NX * pf.NZ}H", *q))
    timings["heightfield_s"] = round(time.time() - t, 2)

    t = time.time()
    mesh_heights = pf.mesh_grid_heights(hq)
    mesh_normals = pf._central_normals_grid(mesh_heights, pf.MESH_NX, pf.MESH_NZ, pf.MESH_CELL, pf.X_MIN, pf.Z_MIN)
    ao_grid = pf.compute_ao_grid(mesh_heights, pf.MESH_NX, pf.MESH_NZ, pf.MESH_CELL, pf.X_MIN, pf.Z_MIN)
    timings["normals_ao_s"] = round(time.time() - t, 2)

    t = time.time()
    strip_bytes, strip_info = pf.build_strip_mesh(mesh_heights, ao_grid, mesh_normals)
    timings["strip_s"] = round(time.time() - t, 2)

    t = time.time()
    terrain_bytes, terrain_info = pf.build_terrain_chunks(mesh_heights, mesh_normals, ao_grid)
    shadow_bytes, shadow_info = pf.build_shadow_proxy(hq)
    apron_bytes, apron_info = pf.build_apron(hq)
    timings["terrain_meshes_s"] = round(time.time() - t, 2)

    t = time.time()
    water_bytes, water_info = pf.build_water(hq)
    timings["water_s"] = round(time.time() - t, 2)

    t = time.time()
    hero_px, extra_px, splat_stats, splat_info = pf.build_splat(hq)
    timings["splat_s"] = round(time.time() - t, 2)

    # ---- write compiled binaries ----
    out_dir.mkdir(parents=True, exist_ok=True)
    height_bytes = struct.pack(f"<{pf.NX * pf.NZ}H", *q)
    (out_dir / f"{PREFIX}.height16.bin").write_bytes(height_bytes)
    (out_dir / f"{PREFIX}.splat_hero.bin").write_bytes(hero_px)
    (out_dir / f"{PREFIX}.splat_extra.bin").write_bytes(extra_px)
    (out_dir / f"{PREFIX}.terrain.bin").write_bytes(terrain_bytes)
    (out_dir / f"{PREFIX}.strip.bin").write_bytes(strip_bytes)
    (out_dir / f"{PREFIX}.shadow.bin").write_bytes(shadow_bytes)
    (out_dir / f"{PREFIX}.apron.bin").write_bytes(apron_bytes)
    (out_dir / f"{PREFIX}.water.bin").write_bytes(water_bytes)

    # ---- runtime-parity field + kit layout ----
    field = pf.Field(height_bytes, strip_bytes)
    t = time.time()
    kit_layout: Optional[Dict[str, Any]] = None
    if with_kit:
        import pocket_layout as pl  # local import: layout depends on field
        kit_layout = pl.build_kit_layout(field)
        (out_dir / f"{PREFIX}_kit.json").write_text(json.dumps(kit_layout, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")
    timings["kit_layout_s"] = round(time.time() - t, 2)

    traversal_anchors = kit_layout.get("traversal_anchors", []) if kit_layout else []
    anchors = kit_layout.get("anchors", []) if kit_layout else []
    extra_pts = [(a["pos"][0], a["pos"][2]) for a in (anchors[:40] + traversal_anchors[:20])]

    t = time.time()
    fixtures = pf.build_fixtures(field, extra_pts)
    (out_dir / f"{PREFIX}.fixtures.json").write_text(json.dumps(fixtures, indent=1) + "\n", encoding="utf-8", newline="\n")
    timings["fixtures_s"] = round(time.time() - t, 2)

    trench_metrics = measure_trench(field, sp)

    # ---- meta ----
    sectors = json.loads(SECTOR_PATH.read_text(encoding="utf-8"))
    network = []
    for pl in sp.polylines:
        network.append({
            "id": pl.id,
            "side": pl.side,
            "family": pl.family,
            "points": [[round(x, 3), round(z, 3)] for (x, z) in pl.points],
            "kinds": list(pl.kinds),
            "scales": [[round(a, 3), round(b, 3)] for (a, b) in pl.scales],
            "length_m": round(sum(s.length for s in pl.segments), 2),
        })
    total_len = sum(item["length_m"] for item in network)
    meta: Dict[str, Any] = {
        "schema": "janus-ww1-pocket-meta-v1",
        "generator": "tools/ww1_art/build_pocket.py",
        "seed": pf.SEED,
        "sector_id": sectors.get("id", "juniper_pocket"),
        "map_id": sectors.get("map_id", "ancre_trois_tilleuls"),
        "label": sectors.get("label", "Juniper Trench"),
        "bounds": {
            "x_min": pf.X_MIN, "x_max": pf.X_MAX, "z_min": pf.Z_MIN, "z_max": pf.Z_MAX,
            "size_x_m": pf.SIZE_X, "size_z_m": pf.SIZE_Z,
            "nominal_playable_pocket_m": 256,
            "note": "256 m frontage x 320 m depth sector-derived playable envelope; coordinates match sector_ancre_juniper.json node positions (pocket local = sector pos).",
        },
        "sector_context": {
            "sector_size_m": sectors.get("sector_size_m", 1024),
            "frontage_m": sectors.get("frontage_m", 320),
            "depth_m": sectors.get("depth_m", 420),
            "nominal_pocket_m": sectors.get("nominal_pocket_m", 256),
            "mapping": "pocket local [x,z] == sector_ancre_juniper.json node pos; the 1024 m sector is centred on the same origin at its No Man's Land midpoint (sector z band 430-700 maps to local z 0).",
        },
        "sides": {
            "anchor_side": pf.SIDE_BRITISH,
            "player_sides": [pf.SIDE_BRITISH, pf.SIDE_GERMAN],
            "mirror_transform": "rotate 180 deg about +Y at pocket origin: (x, y, z) -> (-x, y, -z)",
            "british_line": "z=+90 facing -Z (No Man's Land); player facing yaw 0 deg",
            "german_line": "z=-90 facing +Z (No Man's Land); player facing yaw 180 deg",
            "german_geometry": "180-degree rotation of British side network/wire/dugouts/strongpoint/aid post; side kit counts are identical.",
        },
        "heightfield": {
            "file": f"{PREFIX}.height16.bin",
            "nx": pf.NX, "nz": pf.NZ, "cell_m": pf.CELL, "bits": 16,
            "min_h": pf.MIN_H, "max_h": pf.MAX_H,
            "actual_min_m": round(min(hq), 4), "actual_max_m": round(max(hq), 4),
            "mean_m": round(sum(hq) / len(hq), 4),
            "row_major": "index = iz * nx + ix; x = x_min + ix*cell; z = z_min + iz*cell",
        },
        "render_grid": {
            "file": f"{PREFIX}.terrain.bin",
            "format": "JPT1",
            "mesh_cell_m": pf.MESH_CELL, "nx": pf.MESH_NX, "nz": pf.MESH_NZ,
            "chunk_size_m": pf.CHUNK_SIZE, "chunks_x": pf.CHUNK_X, "chunks_z": pf.CHUNK_Z,
            "triangulation": "per cell diagonal (i+1,j)-(i,j+1); tx+tz<=1 uses v00/v10/v01 else v11",
            **terrain_info,
        },
        "strip": {"file": f"{PREFIX}.strip.bin", "format": "JTM1", **strip_info},
        "shadow_proxy": {"file": f"{PREFIX}.shadow.bin", "format": "JTM1", "cell_m": pf.SHADOW_CELL, **shadow_info},
        "apron": {"file": f"{PREFIX}.apron.bin", "format": "JTM1", "step_m": pf.APRON_STEP, **apron_info},
        "water": {"file": f"{PREFIX}.water.bin", "format": "JTW1", **water_info},
        "splat": {
            "hero_file": f"{PREFIX}.splat_hero.bin", "extra_file": f"{PREFIX}.splat_extra.bin",
            "channels": {
                "hero": ["mud", "clay_chalk", "broken_earth", "wetness"],
                "extra": ["scorched_earth", "gravel_ballast", "brick_rubble", "clay_subsoil"],
            },
            **splat_info,
            "stats": splat_stats,
            "shared_assets": {
                "hero_albedo": "res://game/assets/eras/ww1/terrain/hero_albedo_rough.png",
                "hero_normal": "res://game/assets/eras/ww1/terrain/hero_normal_height_ao.png",
                "sec_albedo": "res://game/assets/eras/ww1/terrain/sec_albedo_rough.png",
                "noise_lut": "res://game/assets/eras/ww1/terrain/terrain_patch_128m.noise.bin",
                "sky": "res://game/assets/eras/ww1/terrain/sky_overcast_soil_2k.hdr",
            },
        },
        "trench": {
            "total_centerline_m": round(total_len, 1),
            "polylines": network,
            "strongpoint_bastion": {
                "british_center": [60.0, 96.0], "british_footprint_m": [13.2, 8.0], "german_center": [-60.0, -96.0],
            },
            "fire_bay_centres_british_x": [round(28.0 + k * pf.TRAVERSE_PERIOD, 3) for k in range(-16, 9)],
            "dugout_entry_british": [44.0, 82.5],
            "dugout_entry_german": [-44.0, -82.5],
            "**": None,
            "design_vs_measured": trench_metrics,
            "standards": {
                "bay_depth_m_range": [2.1, 2.5], "floor_width_m_range": [1.1, 1.3],
                "fire_step_max_m": 0.34, "traverse_interval_m_range": [5.0, 7.0],
                "capsule_radius_m": 0.3, "floor_snap_m": 0.35, "max_floor_angle_deg": 46.0,
            },
        },
        "craters": {
            "count": len(sp.craters),
            "hero_count": sum(1 for c in sp.craters if c.hero),
            "scatter_count": sum(1 for c in sp.craters if c.tag in ("scatter", "rear")),
            "lane_count": sum(1 for c in sp.craters if c.tag.startswith("lane_")),
            "flooded_count": sum(1 for c in sp.craters if c.fill > 0.0),
            "basin_level_m": sp.basin_level,
            "crater_lanes": [
                {"id": "crater_lane_north", "from": [40.0, 50.0], "to": [-30.0, -50.0], "crater_count": 16},
                {"id": "crater_lane_south", "from": [-50.0, 50.0], "to": [20.0, -50.0], "crater_count": 14},
            ],
        },
        "road": {"id": "sunken_road_ancre", "points": [list(p) for p in pf.ROAD_POINTS], "depth_m": pf.ROAD_DEPTH, "floor_width_m": pf.ROAD_HALF * 2.0},
        "cellars": pf.CELLARS,
        "sumps": [{"x": s.x, "z": s.z, "radius": s.radius, "depth": s.depth, "side": s.side} for s in sp.sumps],
        "water_bodies": water_info["bodies"],
        "landmarks": sectors.get("landmarks", []),
        "traversal_anchors": traversal_anchors,
        "anchors": anchors,
        "fixtures": f"{PREFIX}.fixtures.json",
        "symmetry": {
            "transform": "rotate_180_about_y_origin",
            "matrix": [[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0]],
            "yaw_offset_deg": 180.0,
        },
        "budgets": {
            "terrain_tris_typical_max": 150000,
            "terrain_tris_worst_max": 300000,
            "terrain_render_total_tris": terrain_info["terrain_tris"] + strip_info["strip_tris"] + apron_info["apron_tris"],
            "shadow_estimate_tris_2_splits": (shadow_info["shadow_proxy_tris"] + strip_info["strip_tris"]) * 2,
            "visible_kit_instances_max": 8000,
        },
    }
    meta["trench"].pop("**", None)
    if kit_layout:
        meta["kit"] = {
            "file": f"{PREFIX}_kit.json",
            "instance_count": kit_layout["instance_count"],
            "section_counts": kit_layout["section_counts"],
            "module_counts": kit_layout["module_counts"],
            "side_counts": kit_layout["side_counts"],
            "triangle_total_lod0": kit_layout["triangle_total_lod0"],
            "shadow_triangle_total": kit_layout["shadow_triangle_total"],
            "walk_corridor": kit_layout.get("walk_corridor", {}),
            "wire_gaps": kit_layout.get("wire_gaps", []),
            "modes": kit_layout.get("modes", []),
        }
    if preview_dir is not None:
        preview_dir.mkdir(parents=True, exist_ok=True)
        bt.write_png_rgba(preview_dir / "height_preview.png", pf.NX, pf.NZ, _u16_preview(q))
        bt.write_png_rgba(preview_dir / "splat_preview.png", pf.SPLAT_W, pf.SPLAT_H, _splat_preview(hero_px, extra_px, pf.SPLAT_W, pf.SPLAT_H))
    # Committed meta stays timing-free so a clean rebuild is byte-identical.
    # Build timings are printed by the CLI and returned in memory only.
    (out_dir / f"{PREFIX}.meta.json").write_text(json.dumps(meta, indent=1) + "\n", encoding="utf-8", newline="\n")
    meta["timings"] = timings
    meta["total_build_s"] = round(time.time() - t0, 2)
    return meta


def _u16_preview(q: Sequence[int]) -> bytes:
    lo = min(q)
    hi = max(q)
    span = float(max(hi - lo, 1))
    out = bytearray(pf.NX * pf.NZ * 4)
    for idx, v in enumerate(q):
        grey = int(pf.clamp((v - lo) / span * 255.0, 0, 255))
        o = idx * 4
        out[o] = grey
        out[o + 1] = grey
        out[o + 2] = grey
        out[o + 3] = 255
    return bytes(out)


def _splat_preview(hero_px: bytes, extra_px: bytes, res_w: int, res_h: int) -> bytes:
    out = bytearray(res_w * res_h * 4)
    for i in range(res_w * res_h):
        o = i * 4
        mud = hero_px[o] / 255.0
        clay = hero_px[o + 1] / 255.0
        earth = hero_px[o + 2] / 255.0
        grass = max(0.0, 1.0 - mud - clay - earth)
        wet = hero_px[o + 3] / 255.0
        r = mud * 70 + clay * 200 + earth * 130 + grass * 80
        g = mud * 55 + clay * 190 + earth * 95 + grass * 105
        b = mud * 45 + clay * 160 + earth * 65 + grass * 60
        shade = 0.72 + 0.28 * wet
        scorch = extra_px[o] / 255.0
        rub = extra_px[o + 2] / 255.0
        r = pf.lerp(r, 25, scorch * 0.7)
        g = pf.lerp(g, 22, scorch * 0.7)
        b = pf.lerp(b, 20, scorch * 0.7)
        r = pf.lerp(r, 175, rub * 0.7)
        g = pf.lerp(g, 168, rub * 0.7)
        b = pf.lerp(b, 160, rub * 0.7)
        out[o] = int(pf.clamp(r * shade, 0, 255))
        out[o + 1] = int(pf.clamp(g * shade, 0, 255))
        out[o + 2] = int(pf.clamp(b * shade, 0, 255))
        out[o + 3] = 255
    return bytes(out)


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Compile deterministic WW1 Juniper Trench pocket terrain.")
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--preview-dir", default=None)
    parser.add_argument("--no-kit", action="store_true")
    parser.add_argument("--hf-cache", default=None, help="dev-only heightfield cache path (never used for committed build)")
    args = parser.parse_args(argv)
    meta = build_all(
        Path(args.out),
        Path(args.preview_dir) if args.preview_dir else None,
        with_kit=not args.no_kit,
        hf_cache=Path(args.hf_cache) if args.hf_cache else None,
    )
    v = meta["render_grid"]
    s = meta["strip"]
    print(f"pocket built in {meta['total_build_s']}s -> {args.out}")
    print(f"  heightfield {meta['heightfield']['nx']}x{meta['heightfield']['nz']} @ {meta['heightfield']['cell_m']} m, range {meta['heightfield']['actual_min_m']}..{meta['heightfield']['actual_max_m']} m")
    print(f"  meshes: terrain {v['terrain_tris']} tris ({v['terrain_chunks']} chunks), strip {s['strip_tris']}, apron {meta['apron']['apron_tris']}, shadow {meta['shadow_proxy']['shadow_proxy_tris']}, water {meta['water']['water_tris']}")
    print(f"  trench: {meta['trench']['design_vs_measured']['measured']}")
    print(f"  splat stats: {meta['splat']['stats']}")
    if "kit" in meta:
        print(f"  kit: {meta['kit']['instance_count']} instances, {meta['kit']['triangle_total_lod0']} tris, sections {meta['kit']['section_counts']}")
    print(f"  timings: {meta['timings']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
