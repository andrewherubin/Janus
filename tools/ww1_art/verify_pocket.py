"""Verify the compiled WW1 Juniper Trench pocket world (pure stdlib).

Checks:
  1. compiled file schemas/sizes, meshes parse and budgets (terrain tris,
     render total, shadow estimate, water, splat, shared shader 8-fetch rule)
  2. trench cross-section metrics vs WW1 standards (depth/floor/step/traverse)
  3. runtime sampler fixtures (heightfield / terrain mesh / strip / ground)
  4. anchors + traversal anchors validated against core movement rules
  5. capsule (0.3 m radius, 0.35 m floor snap, 46 deg floor) walkability along
     every trench centreline, wire-gap crossing lane, sunken road and cellars
  6. placed 42-module kit grounding, side symmetry (180-degree rotation),
     walk-corridor clearance and wire-gap clearance
  7. byte-identical deterministic rebuild (optional --skip-rebuild)

Usage:
    python tools/ww1_art/verify_pocket.py
    python tools/ww1_art/verify_pocket.py --skip-rebuild
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
for p in (str(SCRIPT_DIR), str(REPO_ROOT / "game" / "src")):
    if p not in sys.path:
        sys.path.insert(0, p)

import pocket_field as pf  # noqa: E402
from core import ww1_movement as movement  # noqa: E402

POCKET_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "pocket"
KIT_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "trench_kit"
TERRAIN_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "terrain"
STANDARDS_PATH = REPO_ROOT / "docs" / "design" / "ww1_standards.json"
SHADER_PATH = REPO_ROOT / "game" / "shaders" / "ww1" / "terrain_ww1.gdshader"
PREFIX = "pocket"
TOL = 1e-3
CAPSULE_RADIUS = 0.3
FLOOR_SNAP = 0.35
MAX_FLOOR_ANGLE = 46.0


def _sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _mesh_counts(data: bytes, magic: bytes) -> Tuple[int, int]:
    if data[:4] != magic:
        raise ValueError(f"bad magic {data[:4]!r} expected {magic!r}")
    vcount, icount = struct.unpack_from("<II", data, 4)
    color_bytes = vcount * 16 if magic == b"JTM1" else 0
    expected = 12 + vcount * 12 + vcount * 12 + color_bytes + icount * 4
    if len(data) != expected:
        raise ValueError(f"size {len(data)} != expected {expected}")
    return vcount, icount


def _jpt1_counts(data: bytes) -> Tuple[int, int, int]:
    if data[:4] != b"JPT1":
        raise ValueError("bad JPT1 magic")
    nchunks, total_tris = struct.unpack_from("<II", data, 4)
    off = 12
    tris = 0
    for _ in range(nchunks):
        ix, iz, vcount, icount = struct.unpack_from("<hhII", data, off)
        off += 12
        off += vcount * 40 + icount * 4
        tris += icount // 3
    if off != len(data):
        raise ValueError("JPT1 trailing/short bytes")
    if tris != total_tris:
        raise ValueError("JPT1 tri total mismatch")
    return nchunks, total_tris, off


def _load_json(path: Path, errors: List[str], label: str) -> Dict[str, Any]:
    if not path.is_file():
        errors.append(f"{label}: missing {path.name}")
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"{label}: invalid JSON ({exc})")
        return {}
    if not isinstance(data, dict):
        errors.append(f"{label}: root must be object")
        return {}
    return data


def _check(errors: List[str], cond: bool, msg: str) -> bool:
    if not cond:
        errors.append(msg)
    return bool(cond)


def _polyline_floor_point(pl: pf.Polyline, s: float) -> Tuple[float, float, float, float]:
    px, pz, tx, tz = pf.polyline_sample(pl.points, s)
    if pl.family in ("front", "support"):
        nx, nz = -tz, tx
        if nx * pl.facing[0] + nz * pl.facing[1] < 0.0:
            nx, nz = -nx, -nz
        if abs(nx * pl.facing[0] + nz * pl.facing[1]) < 1e-6:
            bestd = 1e9
            nx, nz = 0.0, 0.0
            for seg in pl.segments:
                ux, uz = px - seg.ax, pz - seg.az
                t = max(0.0, min(seg.length, ux * seg.tx + uz * seg.tz))
                d = math.hypot(px - (seg.ax + seg.tx * t), pz - (seg.az + seg.tz * t))
                if d < bestd:
                    bestd = d
                    nx, nz = seg.nx, seg.nz
        off = (pf.bt.BAY_FLOOR_REAR + pf.bt.BAY_FLOOR_FRONT) * 0.5
        return px + nx * off, pz + nz * off, nx, nz
    return px, pz, -tz, tx


def _slope_ok(field: pf.Field, x: float, z: float) -> Tuple[bool, float, float]:
    h = field.ground_height(x, z)
    s = field.slope_deg(x, z)
    return s <= MAX_FLOOR_ANGLE + 1e-6, s, h


def verify_static(pocket_dir: Path, kit_dir: Path, check_walk_clearance: bool = True) -> Tuple[List[str], Dict[str, Any]]:
    errors: List[str] = []
    summary: Dict[str, Any] = {}
    meta = _load_json(pocket_dir / f"{PREFIX}.meta.json", errors, "pocket meta")
    fixtures = _load_json(pocket_dir / f"{PREFIX}.fixtures.json", errors, "pocket fixtures")
    kit = _load_json(pocket_dir / f"{PREFIX}_kit.json", errors, "pocket kit")
    standards = json.loads(STANDARDS_PATH.read_text(encoding="utf-8"))
    kit_manifest = json.loads((kit_dir / "manifest.json").read_text(encoding="utf-8"))
    modules = {m["id"]: m for m in kit_manifest["modules"]}
    if not meta or not fixtures or not kit:
        return errors, summary

    _check(errors, meta.get("schema") == "janus-ww1-pocket-meta-v1", "meta schema mismatch")
    _check(errors, kit.get("schema") == "janus-ww1-pocket-kit-v1", "kit schema mismatch")
    _check(errors, fixtures.get("schema") == "janus-ww1-pocket-fixtures-v1", "fixtures schema mismatch")
    bounds = meta["bounds"]
    _check(errors, bounds["size_x_m"] == 256.0 and bounds["size_z_m"] == 320.0, "pocket bounds must be 256 x 320 m")
    _check(errors, meta["sides"]["player_sides"] == ["british_commonwealth", "german_empire"], "pocket must support both player sides")
    _check(errors, meta["sides"]["anchor_side"] == "british_commonwealth", "anchor side mismatch")
    _check(errors, meta["symmetry"]["matrix"] == [[-1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, -1.0]], "symmetry matrix mismatch")

    # ---- binaries ----
    height_path = pocket_dir / f"{PREFIX}.height16.bin"
    strip_path = pocket_dir / f"{PREFIX}.strip.bin"
    if not _check(errors, height_path.is_file(), "missing height16.bin"):
        return errors, summary
    height_bytes = height_path.read_bytes()
    _check(errors, len(height_bytes) == pf.NX * pf.NZ * 2, f"height16 size {len(height_bytes)} != {pf.NX * pf.NZ * 2}")
    strip_bytes = strip_path.read_bytes() if strip_path.is_file() else b""
    if strip_bytes:
        sv, si = _mesh_counts(strip_bytes, b"JTM1")
    else:
        sv, si = 0, 0
        errors.append("missing strip.bin")
    try:
        nchunks, terrain_tris, _ = _jpt1_counts((pocket_dir / f"{PREFIX}.terrain.bin").read_bytes())
    except Exception as exc:
        errors.append(f"terrain container parse failed: {exc}")
        nchunks, terrain_tris = 0, 0
    shadow_v, shadow_i = _mesh_counts((pocket_dir / f"{PREFIX}.shadow.bin").read_bytes(), b"JTM1")
    apron_v, apron_i = _mesh_counts((pocket_dir / f"{PREFIX}.apron.bin").read_bytes(), b"JTM1")
    water_v, water_i = _mesh_counts((pocket_dir / f"{PREFIX}.water.bin").read_bytes(), b"JTW1")
    terrain_std = standards["terrain"]
    budget_typical = int(terrain_std["terrain_tris_typical_max"])
    budget_worst = int(terrain_std["terrain_tris_worst_max"])
    strip_tris = si // 3
    apron_tris = apron_i // 3
    shadow_tris = shadow_i // 3
    water_tris = water_i // 3
    render_total = terrain_tris + strip_tris + apron_tris
    shadow_est = (shadow_tris + strip_tris) * 2
    _check(errors, terrain_tris <= budget_typical, f"terrain mesh {terrain_tris} tris > typical {budget_typical}")
    _check(errors, render_total <= budget_worst, f"terrain render total {render_total} tris > hard cap {budget_worst}")
    _check(errors, shadow_est <= int(standards["render_budget"]["primitives"]["shadow_triangles_max"]),
           f"shadow estimate {shadow_est} > 250k")
    _check(errors, water_tris > 0, "water mesh empty")
    _check(errors, nchunks == 20, f"expected 20 terrain chunks, got {nchunks}")
    meta_v = meta["render_grid"]
    _check(errors, meta_v["terrain_tris"] == terrain_tris, "meta terrain tri mismatch")
    _check(errors, meta["strip"]["strip_tris"] == strip_tris, "meta strip tri mismatch")
    _check(errors, meta["shadow_proxy"]["shadow_proxy_tris"] == shadow_tris, "meta shadow tri mismatch")
    _check(errors, meta["apron"]["apron_tris"] == apron_tris, "meta apron tri mismatch")
    _check(errors, meta["water"]["water_tris"] == water_tris, "meta water tri mismatch")
    for name in ("splat_hero.bin", "splat_extra.bin"):
        p = pocket_dir / f"{PREFIX}.{name}"
        _check(errors, p.is_file() and p.stat().st_size == pf.SPLAT_W * pf.SPLAT_H * 4, f"{name} size mismatch")
    splat_stats = meta["splat"]["stats"]
    _check(errors, 0.65 <= splat_stats["mud"] + splat_stats["clay"] + splat_stats["earth"] + splat_stats["grass"] <= 1.35, "splat hero weights not normalized")
    _check(errors, 0.15 <= splat_stats["wet"] <= 0.65, f"splat wet mean {splat_stats['wet']} out of range")
    for key in ("hero_albedo", "hero_normal", "sec_albedo", "noise_lut", "sky"):
        rel = meta["splat"]["shared_assets"][key]
        if rel.startswith("res://"):
            rel = rel[len("res://"):]
        _check(errors, (REPO_ROOT / rel).is_file(), f"shared reference asset missing: {rel}")

    # ---- shared terrain shader ----
    shader_text = SHADER_PATH.read_text(encoding="utf-8")
    code = "\n".join(line.split("//", 1)[0] for line in shader_text.splitlines())
    import re
    fetches = len(re.findall(r"\btexture(?:Grad|Lod)?\s*\(", code))
    _check(errors, fetches <= int(terrain_std["shader_texture_samples_max"]), f"terrain shader fetches {fetches} > 8")
    for banned in ("fbm", "value_noise", "hash21", "hash31", "rand("):
        _check(errors, banned not in code, f"terrain shader contains banned noise {banned!r}")
    _check(errors, "depth_draw_opaque" in code, "terrain shader must be opaque")
    _check(errors, "discard" not in code, "terrain shader must not discard")
    _check(errors, "ALPHA" not in code, "terrain shader must not write alpha")
    _check(errors, "patch_min" in code and "patch_extent" in code, "terrain shader missing rectangular pocket bounds")
    summary.update({"terrain_tris": terrain_tris, "strip_tris": strip_tris, "apron_tris": apron_tris, "render_total_tris": render_total,
                    "shadow_tris_est": shadow_est, "water_tris": water_tris, "chunks": nchunks, "shader_fetches": fetches})

    # ---- trench metrics ----
    tv = meta["trench"]["design_vs_measured"]
    design = tv["design"]
    meas = tv["measured"]
    _check(errors, 2.1 <= design["bay_depth_m"] <= 2.5, "bay depth design outside 2.1-2.5 m")
    _check(errors, 1.1 <= design["bay_floor_width_m"] <= 1.3, "bay floor width design outside 1.1-1.3 m")
    _check(errors, 0.0 < design["fire_step_height_m"] <= 0.34, "fire step design must be <= 0.34 m")
    _check(errors, 5.0 <= design["traverse_interval_m"] <= 7.0, "traverse interval design outside 5-7 m")
    _check(errors, 2.0 <= design["comm_depth_m"] <= 2.4, "comm depth design outside 2.0-2.4 m")
    _check(errors, 2.1 <= meas["bay_depth_median_m"] <= 2.5, f"measured bay depth median {meas['bay_depth_median_m']} outside 2.1-2.5")
    _check(errors, 1.0 <= meas["floor_width_median_m"] <= 1.35, f"measured floor width median {meas['floor_width_median_m']} outside 1.0-1.35")
    _check(errors, meas["fire_step_max_m"] <= 0.34, f"measured fire step max {meas['fire_step_max_m']} > 0.34")
    _check(errors, 5.0 <= meas["traverse_spacing_median_m"] <= 7.0, "measured traverse spacing outside 5-7 m")
    _check(errors, 2.0 <= meas["comm_depth_measured_m"] <= 2.4, "measured comm depth outside 2.0-2.4 m")
    _check(errors, 1.0 <= meas["comm_floor_width_measured_m"] <= 1.35, "measured comm floor width outside 1.0-1.35 m")
    summary["trench_measured"] = meas

    # ---- runtime-parity field ----
    field = pf.Field(height_bytes, strip_bytes)
    # meta network must match pocket_field deterministic network
    sp = pf.spec()
    meta_ids = [p["id"] for p in meta["trench"]["polylines"]]
    _check(errors, meta_ids == [p.id for p in sp.polylines], "meta network polyline list drift")
    _check(errors, abs(meta["trench"]["total_centerline_m"] - sum(p["length_m"] for p in meta["trench"]["polylines"])) < 2.0, "network length mismatch")
    # fixtures parity
    samples = fixtures.get("samples", [])
    _check(errors, len(samples) >= 80, f"too few fixtures ({len(samples)})")
    worst = {"height": 0.0, "terrain": 0.0, "strip": 0.0, "ground": 0.0, "slope": 0.0}
    for s in samples:
        x, z = float(s["x"]), float(s["z"])
        h = field.height_bilinear(x, z)
        t = field.terrain_height(x, z)
        st = field.strip_height(x, z)
        g = field.ground_height(x, z)
        sl = field.slope_deg(x, z)
        worst["height"] = max(worst["height"], abs(h - float(s["height"])))
        worst["terrain"] = max(worst["terrain"], abs(t - float(s["terrain"])))
        worst["ground"] = max(worst["ground"], abs(g - float(s["ground"])))
        worst["slope"] = max(worst["slope"], abs(sl - float(s["slope_deg"])))
        if s.get("strip") is None:
            _check(errors, st != st, f"fixture ({x},{z}) expected no strip triangle")
        else:
            if st == st:
                worst["strip"] = max(worst["strip"], abs(st - float(s["strip"])))
            else:
                errors.append(f"fixture ({x},{z}) missing strip triangle")
    for key, val in worst.items():
        _check(errors, val <= (0.05 if key == "slope" else TOL * 3), f"fixture parity drift {key}={val:.5f}")
    summary["fixture_worst_delta"] = {k: round(v, 6) for k, v in worst.items()}

    # ---- anchors & traversal ----
    anchors = kit.get("anchors", [])
    _check(errors, len(anchors) >= 30, f"too few anchors ({len(anchors)})")
    anchor_ids = {a["id"] for a in anchors}
    for need in ("british_front_line", "german_front_line", "british_front_strongpoint", "german_front_strongpoint",
                 "british_rear_staging", "german_rear_staging", "british_front_dugout", "german_front_dugout",
                 "ferme_des_trois_tilleuls", "juniper_pillbox", "aid_post_dugout", "ruined_mill_ancre", "flooded_crater_basin"):
        _check(errors, need in anchor_ids, f"missing anchor {need}")
    bad_anchor = 0
    for a in anchors:
        px, py, pz = a["pos"]
        gh = field.ground_height(px, pz)
        _check(errors, abs(gh - py) <= 0.02, f"anchor {a['id']} y {py} != ground {gh:.4f}")
        if a["category"] in ("trench_node", "spawn_lane", "dugout"):
            ok, slope, _ = _slope_ok(field, px, pz)
            _check(errors, a["walkable"] and ok, f"anchor {a['id']} not walkable (slope {slope:.1f})")
            if not ok or slope > MAX_FLOOR_ANGLE:
                bad_anchor += 1
            _check(errors, a["slope_deg"] <= MAX_FLOOR_ANGLE + 0.05, f"anchor {a['id']} slope {a['slope_deg']}")
            _check(errors, a["snap_error_m"] <= 6.5, f"anchor {a['id']} snap error {a['snap_error_m']} too far")
    _check(errors, bad_anchor == 0, f"{bad_anchor} trench anchors not walkable")
    traversal = kit.get("traversal_anchors", [])
    kinds = {}
    for a in traversal:
        kind = a["kind"]
        kinds[kind] = kinds.get(kind, 0) + 1
        px, py, pz = a["pos"]
        _check(errors, abs(field.ground_height(px, pz) - py) <= 0.06, f"traversal anchor {a['id']} not grounded")
        ok, slope, _ = _slope_ok(field, px, pz)
        _check(errors, ok, f"traversal anchor {a['id']} floor slope {slope:.1f} > 46")
        predicted = movement.classify_traversal(
            float(a["height_m"]), clearance_m=float(a["clearance_m"]), gap_m=float(a["gap_m"]),
            floor_angle_deg=slope, has_ladder=bool(a["has_ladder"]),
        )
        _check(errors, predicted == kind, f"traversal anchor {a['id']} classifies as {predicted}, expected {kind}")
        try:
            movement.validate_traversal_geometry(
                kind, height_m=float(a["height_m"]), clearance_m=float(a["clearance_m"]),
                gap_m=float(a["gap_m"]), floor_angle_deg=slope, has_ladder=bool(a["has_ladder"]),
            )
        except ValueError as exc:
            errors.append(f"traversal anchor {a['id']} invalid: {exc}")
        if kind == "vault":
            tx, tz = a["land_pos"][0], a["land_pos"][2]
            h_land = field.ground_height(tx, tz)
            _check(errors, abs((h_land - py) - float(a["height_m"])) <= 0.22,
                   f"vault anchor {a['id']} measured height {h_land - py:.2f} != stored {a['height_m']}")
        if kind == "ladder":
            _check(errors, 0.5 <= float(a["height_m"]) <= 6.0, f"ladder anchor {a['id']} height out of range")
            tx, ty, tz = a["top"]
            _check(errors, ty > py + 1.5, f"ladder anchor {a['id']} top not above foot")
    _check(errors, kinds.get("ladder", 0) >= 8, f"expected >= 8 ladder anchors, got {kinds.get('ladder', 0)}")
    _check(errors, kinds.get("vault", 0) >= 4, f"expected >= 4 vault anchors, got {kinds.get('vault', 0)}")
    summary["anchors"] = len(anchors)
    summary["traversal_anchors"] = kinds

    # ---- kit placement checks ----
    insts = kit.get("instances", [])
    _check(errors, len(insts) == kit.get("instance_count"), "kit instance count mismatch")
    _check(errors, len(insts) <= int(terrain_std["trench_kit"]["visible_multimesh_instances_max"]), f"kit instances {len(insts)} > 8000")
    tri_total = 0
    tri_shadow = 0
    for inst in insts:
        mid = inst["m"]
        if mid not in modules:
            errors.append(f"unknown kit module {mid}")
            continue
        tri_total += int(modules[mid]["tris"])
        if inst["sh"]:
            tri_shadow += int(modules[mid]["tris"])
    _check(errors, tri_total == kit.get("triangle_total_lod0"), "kit tri total mismatch")
    _check(errors, tri_shadow == kit.get("shadow_triangle_total"), "kit shadow tri total mismatch")
    _check(errors, len(kit.get("module_counts", {})) <= 42, "kit module variety exceeds 42")
    summary["kit_instances"] = len(insts)
    summary["kit_tris"] = tri_total
    summary["kit_shadow_tris"] = tri_shadow
    summary["kit_modules_used"] = len(kit.get("module_counts", {}))

    # grounding (origin + bottom footprint corners)
    embed_modules = {"dugout_entrance_a", "pillbox_embrasure_a"}
    bury_ok_prefixes = ("revet_", "ruin_wall", "ruin_rubble", "sandbag_parapet", "sandbag_parados", "tree_log", "wire_belt")
    revet_prefixes = ("revet_",)
    ground_fail = 0
    worst_float = (-1e9, "")
    worst_bury = (1e9, "")
    for idx, inst in enumerate(insts):
        mid = inst["m"]
        mod = modules.get(mid)
        if mod is None:
            continue
        px, py, pz = inst["p"]
        b = inst["b"]
        xa = (b[0], b[1], b[2])
        ya = (b[3], b[4], b[5])
        za = (b[6], b[7], b[8])
        if mid.startswith("crater_rim_"):
            # crater-rim debris rings are centred on the shell hole and supported
            # by the median rim height (not by the crater bowl bottom).
            vals = []
            rr = float(inst.get("ring_r", 1.25))
            for kk in range(12):
                ang = kk * math.tau / 12.0
                vals.append(field.ground_height(px + math.cos(ang) * rr, pz + math.sin(ang) * rr))
            vals.sort()
            ring_y = vals[len(vals) // 2]
            if abs(ring_y - py) > 0.26:
                ground_fail += 1
                if ground_fail <= 16:
                    errors.append(f"kit {mid} at ({px:.1f},{pz:.1f}) rim support gap {py - ring_y:.2f}")
            continue
        g0 = field.ground_height(px, pz)
        dy = py - g0
        sink_ok = -0.40 <= dy <= 0.08
        if not sink_ok:
            ground_fail += 1
            if ground_fail <= 16:
                errors.append(f"kit {mid} at ({px:.1f},{pz:.1f}) origin y offset {dy:.2f} outside [-0.40, 0.08]")
        if mid in embed_modules:
            continue
        bb_min = mod.get("bbox_min", [-0.5, -0.05, -0.5])
        bb_max = mod.get("bbox_max", [0.5, 0.5, 0.5])
        # sample bottom footprint: centre + 4 corners at bbox bottom y
        by = float(bb_min[1])
        bury_min = -2.20 if mid.startswith(revet_prefixes) else (-1.35 if mid.startswith(bury_ok_prefixes) else -0.95)
        for lx, lz in ((0.0, 0.0), (bb_min[0] * 0.85, bb_min[2] * 0.85), (bb_max[0] * 0.85, bb_min[2] * 0.85),
                       (bb_min[0] * 0.85, bb_max[2] * 0.85), (bb_max[0] * 0.85, bb_max[2] * 0.85)):
            vx = lx * xa[0] + by * ya[0] + lz * za[0] + px
            vy = lx * xa[1] + by * ya[1] + lz * za[1] + py
            vz = lx * xa[2] + by * ya[2] + lz * za[2] + pz
            gap = vy - field.ground_height(vx, vz)
            if gap > worst_float[0]:
                worst_float = (gap, mid)
            if gap < worst_bury[0]:
                worst_bury = (gap, mid)
            if gap > 0.40 or gap < bury_min:
                ground_fail += 1
                if ground_fail <= 16:
                    errors.append(f"kit {mid} at ({px:.1f},{pz:.1f}) bottom corner gap {gap:.2f} (grounding)")
    summary["grounding_worst_float_m"] = round(worst_float[0], 3)
    summary["grounding_worst_bury_m"] = round(worst_bury[0], 3)

    # side symmetry (180-degree rotation): exact mirror instance multiset
    brit = [i for i in insts if i["side"] == "british_commonwealth"]
    germ = [i for i in insts if i["side"] == "german_empire"]
    _check(errors, len(brit) == len(germ), f"side symmetry count mismatch B={len(brit)} G={len(germ)}")
    _check(errors, len(brit) > 100, "side layer unexpectedly small")
    german_index: Dict[Tuple[str, int, int], List[Dict[str, Any]]] = {}
    for inst in germ:
        p = inst["p"]
        key = (inst["m"], int(round(-p[0] * 20)), int(round(-p[2] * 20)))
        german_index.setdefault(key, []).append(inst)
    sym_bad = 0
    sym_y_max = 0.0
    for inst in brit:
        p = inst["p"]
        key = (inst["m"], int(round(p[0] * 20)), int(round(p[2] * 20)))
        cand = german_index.get(key, [])
        found = False
        for g in cand:
            # mirrored y is re-grounded on the neutral NML terrain (craters are asymmetric)
            if abs(g["p"][1] - p[1]) > 0.6:
                continue
            sym_y_max = max(sym_y_max, abs(g["p"][1] - p[1]))
            gb = g["b"]
            b = inst["b"]
            # mirrored axes: (-x, y, -z) components per column
            expect = [-b[0], b[1], -b[2], -b[3], b[4], -b[5], -b[6], b[7], -b[8]]
            if all(abs(gb[k] - expect[k]) <= 0.004 for k in range(9)):
                found = True
                break
        if not found:
            sym_bad += 1
            if sym_bad <= 6:
                errors.append(f"asymmetric british kit instance {inst['m']} at {p}")
    _check(errors, sym_bad == 0, f"{sym_bad} British kit instances lack a 180-degree German twin")
    for side in ("british_commonwealth", "german_empire"):
        for sec in ("front_line", "support_line", "communication", "saps", "strongpoint", "wire_belts", "aid_post", "dugouts"):
            cb = sum(1 for i in brit if i["s"] == sec)
            cg = sum(1 for i in germ if i["s"] == sec)
            _check(errors, cb == cg, f"section {sec} side count mismatch B={cb} G={cg}")
    summary["side_counts"] = {"british_commonwealth": len(brit), "german_empire": len(germ), "neutral": len(insts) - len(brit) - len(germ)}
    summary["symmetry_max_y_replay_m"] = round(sym_y_max, 3)

    # collider lookup for clearance checks
    blocker_lookup: Dict[Tuple[int, int], List[Tuple[int, Dict[str, Any]]]] = {}
    floor_ok = set(kit.get("floor_ok_modules", []))
    for idx, inst in enumerate(insts):
        mod = modules.get(inst["m"])
        if mod is None or inst["m"] in floor_ok or not mod.get("colliders"):
            continue
        maxr = 0.0
        for c in mod["colliders"]:
            if c["shape"] == "box":
                maxr = max(maxr, 0.5 * math.hypot(c["size"][0], c["size"][2]))
            elif c["shape"] == "cylinder":
                maxr = max(maxr, float(c["radius"]))
        cell = int(math.ceil(maxr + 1.0))
        cx = int(math.floor(inst["p"][0] / 4.0))
        cz = int(math.floor(inst["p"][2] / 4.0))
        for dx in range(-cell, cell + 1):
            for dz in range(-cell, cell + 1):
                blocker_lookup.setdefault((cx + dx, cz + dz), []).append((idx, inst))

    def capsule_blockers(x: float, floor_y: float, z: float, radius: float, module_filter=None) -> List[str]:
        hits: List[str] = []
        cx = int(math.floor(x / 4.0))
        cz = int(math.floor(z / 4.0))
        seen = set()
        for idx, inst in blocker_lookup.get((cx, cz), []):
            if idx in seen:
                continue
            seen.add(idx)
            mid = inst["m"]
            if module_filter is not None and not module_filter(mid):
                continue
            mod = modules[mid]
            p = inst["p"]
            b = inst["b"]
            xa = (b[0], b[1], b[2])
            ya = (b[3], b[4], b[5])
            za = (b[6], b[7], b[8])
            # world -> instance local (axes include the uniform instance scale)
            sc = math.sqrt(xa[0] * xa[0] + xa[1] * xa[1] + xa[2] * xa[2]) or 1.0
            vx, vy, vz = x - p[0], floor_y + 0.9 - p[1], z - p[2]
            inv_s2 = 1.0 / (sc * sc)
            lx = (vx * xa[0] + vy * xa[1] + vz * xa[2]) * inv_s2
            ly = (vx * ya[0] + vy * ya[1] + vz * ya[2]) * inv_s2
            lz = (vx * za[0] + vy * za[1] + vz * za[2]) * inv_s2
            for c in mod["colliders"]:
                if c["shape"] == "box":
                    cxx, cyy, czz = c["center"]
                    sx, sy, sz = c["size"]
                    dx = max(abs(lx - cxx) - sx * 0.5, 0.0) * sc
                    dz = max(abs(lz - czz) - sz * 0.5, 0.0) * sc
                    # world vertical overlap of the collider
                    ylo = p[1]
                    yhi = p[1]
                    for ox in (-0.5 * sx, 0.5 * sx):
                        for oy in (-0.5 * sy, 0.5 * sy):
                            for oz in (-0.5 * sz, 0.5 * sz):
                                wy = (cxx + ox) * xa[1] + (cyy + oy) * ya[1] + (czz + oz) * za[1] + p[1]
                                ylo = min(ylo, wy)
                                yhi = max(yhi, wy)
                elif c["shape"] == "cylinder":
                    cxx, cyy, czz = c["center"]
                    rad = float(c["radius"])
                    height = float(c["height"])
                    dx = max(abs(lx - cxx) - rad, 0.0) * sc
                    dz = max(abs(lz - czz) - rad, 0.0) * sc
                    ylo = p[1] + cyy - height * 0.5
                    yhi = p[1] + cyy + height * 0.5
                else:
                    continue
                if ylo > floor_y + 1.72 or yhi < floor_y + 0.04:
                    continue
                if math.hypot(dx, dz) < radius - 0.02:
                    hits.append(f"{mid}@{p[0]:.1f},{p[2]:.1f}")
        return hits

    # ---- capsule walkability + corridor clearance ----
    ranges = kit.get("walk_ranges", {})
    walk_bad = 0
    clear_bad = 0
    n_walk = 0
    clear_examples: List[str] = []
    clear_examples_mod: Dict[str, str] = {}
    clear_by_module: Dict[str, int] = {}
    for pl in sp.polylines:
        rg = ranges.get(pl.id)
        if not rg:
            continue
        lens = pf.polyline_lengths(pl.points)
        for (s0, s1) in rg:
            s = s0
            while s <= s1 + 1e-9:
                wx, wz, nx, nz = _polyline_floor_point(pl, s)
                h = field.ground_height(wx, wz)
                slope = field.slope_deg(wx, wz)
                n_walk += 1
                if slope > MAX_FLOOR_ANGLE + 0.05:
                    walk_bad += 1
                    if walk_bad <= 8:
                        errors.append(f"walk slope {slope:.1f} deg > 46 at {pl.id} s={s:.2f} ({wx:.1f},{wz:.1f})")
                # capsule ring: floor snap <= 0.35 m at radius 0.3 m
                for k in range(8):
                    ang = k * math.tau / 8.0
                    rx = wx + math.cos(ang) * CAPSULE_RADIUS
                    rz = wz + math.sin(ang) * CAPSULE_RADIUS
                    rh = field.ground_height(rx, rz)
                    if abs(rh - h) > FLOOR_SNAP + 0.02:
                        walk_bad += 1
                        if walk_bad <= 8:
                            errors.append(f"capsule ring step {rh - h:+.2f} at {pl.id} s={s:.2f} ({wx:.1f},{wz:.1f})")
                        break
                if check_walk_clearance:
                    hits = capsule_blockers(wx, h, wz, CAPSULE_RADIUS)
                    if hits:
                        clear_bad += 1
                        for hname in hits:
                            mname = hname.split("@")[0]
                            clear_by_module[mname] = clear_by_module.get(mname, 0) + 1
                            if mname not in clear_examples_mod:
                                clear_examples_mod[mname] = f"{pl.id} s={s:.1f} ({wx:.1f},{wz:.1f}) hit {hname}"
                        if len(clear_examples) < 10:
                            clear_examples.append(f"{pl.id} s={s:.1f} ({wx:.1f},{wz:.1f}) hit {hits[0]}")
                s += 0.5
    _check(errors, walk_bad == 0, f"{walk_bad} capsule walkability failures along trench centreline")
    if check_walk_clearance:
        top_mods = dict(sorted(clear_by_module.items(), key=lambda kv: -kv[1])[:8])
        _check(errors, clear_bad == 0, f"{clear_bad} walk-corridor clearance violations {top_mods}: {clear_examples_mod}")
    summary["walk_samples"] = n_walk
    summary["walk_clearance_violations"] = clear_bad
    summary["walk_clearance_by_module"] = dict(sorted(clear_by_module.items(), key=lambda kv: -kv[1])[:12])

    # ---- wire gap crossing lane + sunken road lane ----
    lanes = {l["id"]: l for l in kit.get("crossing_lanes", [])}
    _check(errors, "north_gap_lane" in lanes, "missing north_gap_lane")
    gap_bad = 0
    gap_wire = 0
    if "north_gap_lane" in lanes:
        pts = [tuple(p) for p in lanes["north_gap_lane"]["points"]]
        lens = pf.polyline_lengths(pts)
        total = lens[-1]
        s = 0.0
        prev_h = None
        while s <= total + 1e-9:
            px, pz, tx, tz = pf.polyline_sample(pts, s)
            nx, nz = -tz, tx
            h = field.ground_height(px, pz)
            slope = field.slope_deg(px, pz)
            if slope > MAX_FLOOR_ANGLE + 0.05:
                gap_bad += 1
                if gap_bad <= 6:
                    errors.append(f"wire-gap lane slope {slope:.1f} at s={s:.1f} ({px:.1f},{pz:.1f})")
            # capsule ring step vs snap (0.3 m radius)
            for k in range(4):
                ang = k * math.pi / 2.0
                rh = field.ground_height(px + math.cos(ang) * CAPSULE_RADIUS, pz + math.sin(ang) * CAPSULE_RADIUS)
                if abs(rh - h) > FLOOR_SNAP + 0.05:
                    gap_bad += 1
                    if gap_bad <= 6:
                        errors.append(f"wire-gap lane capsule step {rh - h:+.2f} at ({px:.1f},{pz:.1f})")
                    break
            if prev_h is not None and abs(h - prev_h) > 0.42:
                gap_bad += 1
                if gap_bad <= 6:
                    errors.append(f"wire-gap lane step {h - prev_h:+.2f} at ({px:.1f},{pz:.1f})")
            prev_h = h
            # wire modules must stay clear of the crossing lane
            hits = capsule_blockers(px, h, pz, 0.75, module_filter=lambda m: m.startswith("wire_"))
            if hits:
                gap_wire += 1
                if gap_wire <= 6:
                    errors.append(f"wire blocks crossing lane at ({px:.1f},{pz:.1f}): {hits[0]}")
            s += 0.35
    _check(errors, gap_bad == 0, f"{gap_bad} wire-gap crossing lane walkability failures")
    _check(errors, gap_wire == 0, f"{gap_wire} wire-on-crossing-lane violations")
    summary["crossing_lane_ok"] = gap_bad == 0 and gap_wire == 0

    road_bad = 0
    road_clear = 0
    pts = list(pf.ROAD_POINTS)
    lens = pf.polyline_lengths(pts)
    total = lens[-1]
    s = 0.0
    prev_h = None
    while s <= total + 1e-9:
        px, pz, tx, tz = pf.polyline_sample(pts, s)
        nx, nz = -tz, tx
        h = field.ground_height(px, pz)
        slope = field.slope_deg(px, pz)
        if slope > MAX_FLOOR_ANGLE + 0.05:
            road_bad += 1
            if road_bad <= 6:
                errors.append(f"sunken road slope {slope:.1f} at s={s:.1f} ({px:.1f},{pz:.1f})")
        for k in range(4):
            ang = k * math.pi / 2.0
            rh = field.ground_height(px + math.cos(ang) * CAPSULE_RADIUS, pz + math.sin(ang) * CAPSULE_RADIUS)
            if abs(rh - h) > FLOOR_SNAP + 0.03:
                road_bad += 1
                if road_bad <= 6:
                    errors.append(f"sunken road capsule step {rh - h:+.2f} at ({px:.1f},{pz:.1f})")
                break
        if prev_h is not None and abs(h - prev_h) > 0.38:
            road_bad += 1
            if road_bad <= 6:
                errors.append(f"sunken road step {h - prev_h:+.2f} at ({px:.1f},{pz:.1f})")
        prev_h = h
        if check_walk_clearance:
            hits = capsule_blockers(px, h, pz, 0.75)
            if hits:
                road_clear += 1
                if road_clear <= 6:
                    errors.append(f"sunken road blocked at ({px:.1f},{pz:.1f}): {hits[0]}")
        s += 0.5
    _check(errors, road_bad == 0, f"{road_bad} sunken road walkability failures")
    _check(errors, road_clear == 0, f"{road_clear} sunken road clearance violations")
    summary["sunken_road_ok"] = road_bad == 0 and road_clear == 0

    # ---- cellars: enterable ramp + floor ----
    cellar_bad = 0
    for cel in pf.CELLARS:
        yaw = math.radians(cel["yaw_deg"])
        hx, hz = cel["hx"], cel["hz"]
        rl = cel["ramp_len"]
        # path from ramp top (local hx+rl,0) to floor centre (0,0)
        path = [(hx + rl + 0.4, 0.0), (hx + 0.05, 0.0), (hx * 0.5, 0.0), (0.0, 0.0)]
        prev = None
        for i in range(41):
            t = i / 40.0
            # walk from ramp entry to floor centre along a polyline
            if t <= 0.5:
                u = t / 0.5
                lx = (hx + rl + 0.2) + ((hx + 0.05) - (hx + rl + 0.2)) * u
            else:
                u = (t - 0.5) / 0.5
                lx = (hx + 0.05) * (1.0 - u)
            dx, dz = pf.rot2(lx, 0.0, yaw)
            wx, wz = cel["x"] + dx, cel["z"] + dz
            h = field.ground_height(wx, wz)
            slope = field.slope_deg(wx, wz)
            if prev is not None and h - prev > 0.2:
                cellar_bad += 1
                if cellar_bad <= 6:
                    errors.append(f"cellar {cel['id']} ramp step {h - prev:+.2f} at t={t:.2f}")
            prev = h
            if i > 4 and slope > 42.0:
                cellar_bad += 1
                if cellar_bad <= 6:
                    errors.append(f"cellar {cel['id']} ramp slope {slope:.1f} at t={t:.2f}")
            # lateral capsule clearance on the flat/ramp path
            side_dx, side_dz = pf.rot2(0.0, 0.32, yaw)
            for sgn in (-1.0, 1.0):
                hside = field.ground_height(wx + side_dx * sgn, wz + side_dz * sgn)
                if abs(hside - h) > FLOOR_SNAP and i < 34:
                    cellar_bad += 1
                    if cellar_bad <= 6:
                        errors.append(f"cellar {cel['id']} side step {hside - h:+.2f} at t={t:.2f}")
                    break
        fy = field.ground_height(cel["x"], cel["z"])
        _check(errors, fy < pf.base_spur(cel["x"], cel["z"]) - 1.2, f"cellar {cel['id']} floor not excavated ({fy:.2f})")
    _check(errors, cellar_bad == 0, f"{cellar_bad} cellar entry/floor walkability failures")
    summary["cellars_ok"] = cellar_bad == 0

    # ---- coverage of 42-module kit / symmetry anchors ----
    ids_required = {"revet_timber_4m", "revet_corrugated_4m", "duckboard_2p4_a", "sandbag_parapet_4m",
                    "sandbag_parados_3m", "firestep_boards_3m", "trench_ladder_2p4m", "dugout_entrance_a",
                    "wire_belt_concertina_4m", "wire_picket_screw", "pillbox_embrasure_a", "ruin_wall_brick_a",
                    "ruin_wall_corner_b", "ruin_wall_low_c", "ruin_rubble_pile_a", "tree_stump_a",
                    "tree_trunk_shattered_a", "crater_rim_debris_a", "debris_scatter_a", "debris_scatter_b",
                    "crate_ammo_a", "barrel_a"}
    used = set(kit.get("module_counts", {}).keys())
    missing = sorted(ids_required - used)
    _check(errors, not missing, f"kit layout missing required module types: {missing}")
    summary["kit_required_modules_used"] = len(ids_required)

    return errors, summary


def verify_determinism(pocket_dir: Path, errors: List[str]) -> bool:
    with tempfile.TemporaryDirectory(prefix="janus_pocket_verify_") as tmp:
        out_dir = Path(tmp)
        result = subprocess.run(
            [sys.executable, str(SCRIPT_DIR / "build_pocket.py"), "--out", str(out_dir)],
            cwd=str(REPO_ROOT), capture_output=True, text=True, timeout=900,
        )
        if result.returncode != 0:
            errors.append(f"deterministic rebuild failed: {result.stderr.strip() or result.stdout.strip()}")
            return False
        built = sorted(p.name for p in out_dir.iterdir() if p.is_file())
        committed = sorted(p.name for p in pocket_dir.iterdir() if p.is_file())
        if built != committed:
            errors.append(f"rebuild file list differs: {set(built) ^ set(committed)}")
        for name in committed:
            bp = out_dir / name
            cp = pocket_dir / name
            if not bp.is_file():
                errors.append(f"rebuild missing {name}")
                continue
            if bp.read_bytes() != cp.read_bytes():
                errors.append(f"rebuild differs byte-for-byte: {name}")
    return True


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Verify the compiled WW1 Juniper Trench pocket world.")
    parser.add_argument("--skip-rebuild", action="store_true")
    parser.add_argument("--dir", default=str(POCKET_DIR))
    parser.add_argument("--kit-dir", default=str(KIT_DIR))
    args = parser.parse_args(argv)
    errors: List[str] = []
    summary: Dict[str, Any] = {}
    try:
        errors, summary = verify_static(Path(args.dir), Path(args.kit_dir))
    except Exception as exc:  # noqa: BLE001
        errors.append(f"verification crashed: {type(exc).__name__}: {exc}")
    if not args.skip_rebuild:
        verify_determinism(Path(args.dir), errors)
    if errors:
        print(f"FAIL pocket verification ({len(errors)} errors)")
        for err in errors[:60]:
            print(f"  - {err}")
        if len(errors) > 60:
            print(f"  ... {len(errors) - 60} more")
        return 1
    print("PASS WW1 Juniper Trench pocket verification")
    print(
        f"  terrain: {summary.get('terrain_tris')} tris ({summary.get('chunks')} chunks), strip {summary.get('strip_tris')}, "
        f"apron {summary.get('apron_tris')} -> render total {summary.get('render_total_tris')} (<=300k); "
        f"shadow est {summary.get('shadow_tris_est')} (<=250k); water {summary.get('water_tris')} tris; shader {summary.get('shader_fetches')} fetches"
    )
    print(f"  trench measured: {summary.get('trench_measured')}")
    print(f"  fixtures worst delta: {summary.get('fixture_worst_delta')}")
    print(f"  anchors: {summary.get('anchors')}, traversal: {summary.get('traversal_anchors')}")
    print(
        f"  kit: {summary.get('kit_instances')} instances, {summary.get('kit_tris')} tris "
        f"(shadow subset {summary.get('kit_shadow_tris')}), {summary.get('kit_modules_used')} module types; "
        f"sides {summary.get('side_counts')}"
    )
    print(
        f"  grounding worst float {summary.get('grounding_worst_float_m')} m / bury {summary.get('grounding_worst_bury_m')} m; "
        f"walk samples {summary.get('walk_samples')} (clearance violations {summary.get('walk_clearance_violations')}); "
        f"crossing lane ok={summary.get('crossing_lane_ok')}, road ok={summary.get('sunken_road_ok')}, cellars ok={summary.get('cellars_ok')}"
    )
    if summary.get("walk_clearance_by_module"):
        print(f"  clearance by module: {summary.get('walk_clearance_by_module')}")
    print(f"  deterministic rebuild: {'skipped' if args.skip_rebuild else 'byte-identical'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
