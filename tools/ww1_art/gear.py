"""Webbing, leather load-carriage and equipment builders for WW1 look-dev soldiers."""
from __future__ import annotations

import math
from typing import Callable, Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Matrix, Vector

from common import (
    BodyMetrics,
    box_object,
    clamp,
    cylinder_object,
    frame_matrix,
    gauss,
    lerp,
    loft_object,
    mesh_from_pydata,
    recalc_normals,
    ribbon_mesh,
    sample_polyline,
    smoothstep,
    piecewise,
    add_bevel,
    add_solidify,
    uv_sphere_parts,
)
from garments import BuildContext, TunicSurface, Part, _tube_ring


def add_belt_keepers(ctx: BuildContext, surf: TunicSurface, zone: str, z: float, width: float, angles_deg: Sequence[float], extra: float = 0.007, name: str = "BeltKeeper") -> None:
    for ang in angles_deg:
        theta = math.radians(ang)
        p = surf.point(theta, z, extra=extra + 0.0038, use_folds=False)
        n = surf.normal(theta, z)
        mat = frame_matrix(p + n * 0.0032, n, Vector((0.0, 0.0, 1.0)))
        loop = box_object(name, (0.014, 0.0075, width + 0.010), matrix=mat, bevel=0.0025, segments=1, smooth=True)
        ctx.add(loop, zone)


def belt_band(ctx: BuildContext, surf: TunicSurface, zone: str, z: float, width: float, extra: float = 0.007, thickness: float = 0.004, segments: int = 48, name: str = "Belt") -> List[Vector]:
    rings = []
    for dz, ex in ((-width * 0.5, 0.0), (0.0, 0.0015), (width * 0.5, 0.0)):
        ring = []
        for i in range(segments):
            theta = 2.0 * math.pi * i / segments
            ring.append(surf.point(theta, z + dz, extra=extra + ex, use_folds=False))
        rings.append(ring)
    obj = loft_object(name, rings, smooth=True)
    add_solidify(obj, thickness, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone)
    return [surf.point(2.0 * math.pi * i / segments, z, extra=extra, use_folds=False) for i in range(segments)]


def buckle_frame(ctx: BuildContext, surf: TunicSurface, zone: str, z: float, width: float = 0.062, height: float = 0.058, bar: float = 0.010, extra: float = 0.016, name: str = "BeltBuckle") -> None:
    p = surf.point(0.0, z, extra=extra, use_folds=False)
    n = surf.normal(0.0, z)
    outer = frame_matrix(p + n * 0.006, n, Vector((0, 0, 1)))
    # frame bars
    for sx, sz, sw, sh in (
        (0.0, height * 0.5 - bar * 0.5, width, bar),
        (0.0, -height * 0.5 + bar * 0.5, width, bar),
        (-width * 0.5 + bar * 0.5, 0.0, bar, height - bar * 2.0),
        (width * 0.5 - bar * 0.5, 0.0, bar, height - bar * 2.0),
        (0.0, 0.0, bar * 0.75, height - bar * 0.4),
    ):
        m = outer @ Matrix.Translation((sx, 0.0, sz))
        obj = box_object(name + "Bar", (sw, 0.008, sh), matrix=m, bevel=0.0025, segments=1, smooth=True)
        ctx.add(obj, zone)
    # belt tail + keeper loop + prong tip
    tail = box_object(name + "Tail", (0.040, 0.006, width * 0.86), matrix=outer @ Matrix.Translation((width * 0.5 + 0.024, -0.001, 0.0)), bevel=0.002, segments=1, smooth=True)
    ctx.add(tail, zone)
    keeper = box_object(name + "Keeper", (0.014, 0.012, height * 1.04), matrix=outer @ Matrix.Translation((width * 0.5 + 0.050, -0.0005, 0.0)), bevel=0.0025, segments=1, smooth=True)
    ctx.add(keeper, zone)
    prong = box_object(name + "Prong", (0.0052, 0.0050, height * 0.78), matrix=outer @ Matrix.Translation((0.0, 0.0045, 0.004)), bevel=0.0016, segments=1, smooth=True)
    ctx.add(prong, zone)


def pouch(
    ctx: BuildContext,
    surf: TunicSurface,
    body_zone: str,
    angle_deg: float,
    z_center: float,
    width: float,
    height: float,
    depth: float,
    cells: int = 0,
    flap_zone: Optional[str] = None,
    button_zone: str = "gear_brass",
    stud: bool = True,
    extra_out: float = 0.007,
    name: str = "Pouch",
) -> Vector:
    theta = math.radians(angle_deg)
    p_surface = surf.point(theta, z_center, extra=extra_out, use_folds=False)
    n = surf.normal(theta, z_center)
    up = Vector((0.0, 0.0, 1.0))
    origin = p_surface + n * (depth * 0.5 + 0.002)
    mat = frame_matrix(origin, n, up)
    body = box_object(name + "Body", (width, depth, height), matrix=mat, bevel=0.008, segments=2, smooth=True)
    ctx.add(body, body_zone)
    fz = flap_zone or body_zone
    # top lid
    lid = box_object(
        name + "Lid", (width * 1.035, depth * 1.05, 0.010),
        matrix=mat @ Matrix.Translation((0.0, 0.0, height * 0.5 + 0.003)),
        bevel=0.0035, segments=2, smooth=True,
    )
    ctx.add(lid, fz)
    flap_h = height * 0.52
    flap = box_object(
        name + "Flap", (width * 1.02, 0.009, flap_h),
        matrix=mat @ Matrix.Translation((0.0, depth * 0.5 + 0.004, height * 0.5 - flap_h * 0.5 - 0.002)),
        bevel=0.004, segments=1, smooth=True,
    )
    ctx.add(flap, fz)
    # rounded folded lip along the bottom of the flap + stitched border lines
    lip = box_object(
        name + "FlapLip", (width * 0.94, 0.0045, 0.0065),
        matrix=mat @ Matrix.Translation((0.0, depth * 0.5 + 0.0092, height * 0.5 - flap_h + 0.0035)),
        bevel=0.0022, segments=1, smooth=True,
    )
    ctx.add(lip, fz)
    for sx in (-1, 1):
        st = box_object(
            name + "FlapStitch", (0.0020, 0.0018, flap_h * 0.80),
            matrix=mat @ Matrix.Translation((sx * (width * 0.5 - 0.0085), depth * 0.5 + 0.0092, height * 0.5 - flap_h * 0.50)),
            bevel=0.0, segments=1, smooth=True,
        )
        ctx.add(st, fz)
    stb = box_object(
        name + "FlapStitchB", (width * 0.86, 0.0018, 0.0020),
        matrix=mat @ Matrix.Translation((0.0, depth * 0.5 + 0.0092, height * 0.5 - flap_h + 0.0085)),
        bevel=0.0, segments=1, smooth=True,
    )
    ctx.add(stb, fz)
    # short side flap shoulders wrapping to the lid
    for sx in (-1, 1):
        cheek = box_object(
            name + "FlapEdge", (0.008, depth * 0.9, flap_h * 0.82),
            matrix=mat @ Matrix.Translation((sx * (width * 0.5 + 0.003), -depth * 0.02, height * 0.5 - flap_h * 0.44)),
            bevel=0.0025, segments=1, smooth=True,
        )
        ctx.add(cheek, fz)
    # cartridge cells (German triple pouches) - narrow vertical ridge seams on the front
    if cells > 1:
        cell_w = (width - 0.02) / cells
        for c in range(cells + 1):
            x = -width * 0.5 + 0.01 + c * cell_w
            if c == 0 or c == cells:
                x = (width * 0.5 - 0.008) * (-1 if c == 0 else 1)
            seam = box_object(
                name + "CellSeam", (0.0065, 0.0025, height * 0.84),
                matrix=mat @ Matrix.Translation((x, depth * 0.5 + 0.0015, -height * 0.03)),
                bevel=0.0012, segments=1, smooth=True,
            )
            ctx.add(seam, fz)
    if stud:
        sp = mat @ Vector((0.0, depth * 0.5 + 0.011, height * 0.5 - flap_h * 0.55))
        sn = n
        btn = cylinder_object(name + "Stud", sp - sn * 0.002, sp + sn * 0.0052, 0.0092, 0.0078, segments=9, caps=True, smooth=True)
        ctx.add(btn, button_zone)
    return origin


def carriage_loop(
    ctx: BuildContext,
    surf: TunicSurface,
    zone: str,
    angle_deg: float,
    z_top: float,
    width: float = 0.030,
    drop: float = 0.10,
    extra_out: float = 0.006,
    name: str = "CarriageLoop",
) -> None:
    """Vertical strap loop hanging from a belt (for bayonet frogs, cradles, etc.)."""
    theta = math.radians(angle_deg)
    pts = []
    normals = []
    for i in range(6):
        t = i / 5.0
        z = lerp(z_top, z_top - drop, t)
        ex = extra_out + 0.003 * math.sin(math.pi * t)
        p = surf.point(theta, z, extra=ex, use_folds=False)
        pts.append(p)
        normals.append(surf.normal(theta, z))
    obj = ribbon_mesh(name, pts, [width] * len(pts), normals, thickness=0.0035)
    ctx.add(obj, zone)


def tie_strap(ctx: BuildContext, surf: TunicSurface, zone: str, angle_deg: float, z: float, width: float = 0.028, thickness: float = 0.0035, extra: float = 0.010, name: str = "TieStrap") -> None:
    theta = math.radians(angle_deg)
    n = surf.normal(theta, z)
    p = surf.point(theta, z, extra=extra, use_folds=False)
    # build as short ribbon along tangent for a clean wrap band
    tangent = Vector((math.cos(theta), math.sin(theta), 0.0)).normalized()
    pts = [surf.point(theta + (i - 3) * 0.04, z, extra=extra, use_folds=False) for i in range(7)]
    normals = [surf.normal(theta + (i - 3) * 0.04, z) for i in range(7)]
    obj = ribbon_mesh(name, pts, [width] * 7, normals, thickness=thickness)
    ctx.add(obj, zone)


def shoulder_strap_path(ctx: BuildContext, surf: TunicSurface, side: int, front_theta_deg: float, rear_theta_deg: float, x_over_top: float = 0.078, z_low: float = 1.06, z_high: float = 1.432, extra: float = 0.016, samples: int = 30) -> Tuple[List[Vector], List[Vector]]:
    """Path of a webbing/leather strap over one shoulder from front belt to rear belt."""
    from mathutils.bvhtree import BVHTree

    bvh = None
    if ctx.tunic_obj is not None:
        tv = [v.co.copy() for v in ctx.tunic_obj.data.vertices]
        tf = [tuple(p.vertices) for p in ctx.tunic_obj.data.polygons]
        bvh = BVHTree.FromPolygons(tv, tf)
    pts: List[Vector] = []
    nf = 10
    for i in range(nf):
        t = i / nf
        z = lerp(z_low, z_high, t)
        ang_deg = piecewise(t, [(0.0, front_theta_deg), (0.22, front_theta_deg - 4.0), (0.55, front_theta_deg - 5.5), (0.80, 30.0), (1.0, 46.0)])
        pts.append(surf.point(side * math.radians(ang_deg), z, extra=extra, use_folds=False))
    front_edge = pts[-1]
    nr = 10
    back_pts = []
    for i in range(nr + 1):
        t = i / nr
        z = lerp(z_high, z_low, t)
        alpha = piecewise(t, [(0.0, 46.0), (0.30, 30.0), (0.65, rear_theta_deg + 3.0), (1.0, rear_theta_deg)])
        theta = math.pi - side * math.radians(alpha)
        back_pts.append(surf.point(theta, z, extra=extra, use_folds=False))
    back_edge = back_pts[0]
    nb = 5
    x_top = 0.5 * (front_edge.x + back_edge.x)
    if abs(x_top) < 1e-4:
        x_top = side * x_over_top
    for i in range(1, nb):
        t = i / nb
        y = lerp(front_edge.y, back_edge.y, t)
        x = x_top
        z_surf = max(front_edge.z, back_edge.z)
        if bvh is not None:
            loc, _n, _idx, _d = bvh.ray_cast(Vector((x, y, 2.08)), Vector((0.0, 0.0, -1.0)))
            if loc is not None:
                z_surf = loc.z
        pts.append(Vector((x, y, z_surf + extra * 1.10 + 0.003 * math.sin(math.pi * t))))
    pts.extend(back_pts)
    path = sample_polyline(pts, samples)
    normals = []
    cy = surf.base(1.2)[1]
    for p in path:
        if p.z > z_high - 0.035:
            n = Vector((p.x * 0.6, (p.y - cy) * 0.35, 1.0))
        else:
            n = Vector((p.x * 1.1, (p.y - cy) * 0.6, 0.0))
        if n.length < 1e-5:
            n = Vector((0, 0, 1))
        normals.append(n.normalized())
    return path, normals


def build_shoulder_strap(ctx: BuildContext, surf: TunicSurface, zone: str, side: int, front_theta: float, rear_theta: float, width: float = 0.044, thickness: float = 0.0038, extra: float = 0.016, name: str = "ShoulderStrapWeave") -> Tuple[List[Vector], List[Vector]]:
    path, normals = shoulder_strap_path(ctx, surf, side, front_theta, rear_theta, extra=extra)
    widths = [width * (1.0 + 0.06 * math.sin(math.pi * i / (len(path) - 1))) for i in range(len(path))]
    obj = ribbon_mesh(name, path, widths, normals, thickness=thickness)
    ctx.add(obj, zone)
    return path, normals


def buckle_small(ctx: BuildContext, pos: Vector, normal: Vector, zone: str, width: float = 0.036, height: float = 0.030, name: str = "StrapBuckle") -> None:
    n = normal.normalized()
    mat = frame_matrix(pos + n * 0.0065, n, Vector((0, 0, 1)))
    bar = 0.006
    for sx, sz, sw, sh in (
        (0.0, height * 0.5 - bar * 0.5, width, bar),
        (0.0, -height * 0.5 + bar * 0.5, width, bar),
        (-width * 0.5 + bar * 0.5, 0.0, bar, height - bar * 2.0),
        (width * 0.5 - bar * 0.5, 0.0, bar, height - bar * 2.0),
    ):
        obj = box_object(name, (sw, 0.006, sh), matrix=mat @ Matrix.Translation((sx, 0, sz)), bevel=0.0, segments=1, smooth=True)
        ctx.add(obj, zone)
    prong = box_object(name + "Prong", (bar * 0.62, 0.0052, height * 0.86), matrix=mat @ Matrix.Translation((0.0, 0.0018, 0.0)), bevel=0.0, segments=1, smooth=True)
    ctx.add(prong, zone)


def rounded_back_box(ctx: BuildContext, surf: TunicSurface, zone: str, z_center: float, width: float, height: float, depth: float, y_extra: float = 0.0, bevel: float = 0.022, name: str = "Pack", extra_back: float = 0.004) -> Tuple[Vector, Vector, Matrix]:
    cx, cy, rx, ry = surf.base(z_center)
    back_y = cy + ry + extra_back + y_extra
    origin = Vector((0.0, back_y + depth * 0.5, z_center))
    # local +Y points to the back (+Y), local Z up
    mat = frame_matrix(origin, Vector((0.0, 1.0, 0.0)), Vector((0, 0, 1)))
    body = box_object(name + "Body", (width, depth, height), matrix=mat, bevel=bevel, segments=3, smooth=True)
    ctx.add(body, zone)
    return origin, Vector((0.0, 1.0, 0.0)), mat


def build_british_pack(ctx: BuildContext, surf: TunicSurface, canvas_zone: str, leather_zone: str, strap_zone: str, wool_zone: str, buckle_zone: str = "gear_brass") -> None:
    z_c = 1.19
    width, height, depth = 0.265, 0.205, 0.096
    origin, n, mat = rounded_back_box(ctx, surf, canvas_zone, z_c, width, height, depth, y_extra=0.010, name="BritishPack")
    flap_h = 0.115
    flap = box_object("PackFlap", (width * 1.03, 0.012, flap_h), matrix=mat @ Matrix.Translation((0.0, depth * 0.5 + 0.004, height * 0.5 - flap_h * 0.5)), bevel=0.005, segments=2, smooth=True)
    ctx.add(flap, canvas_zone)
    # folded flap lip + stitched edges
    lip = box_object("PackFlapLip", (width * 0.96, 0.006, 0.009), matrix=mat @ Matrix.Translation((0.0, depth * 0.5 + 0.0085, height * 0.5 - flap_h + 0.005)), bevel=0.0025, segments=1, smooth=True)
    ctx.add(lip, canvas_zone)
    for sx in (-1, 1):
        st = box_object("PackFlapStitch", (0.0022, 0.0020, flap_h * 0.84), matrix=mat @ Matrix.Translation((sx * (width * 0.5 - 0.008), depth * 0.5 + 0.0112, height * 0.5 - flap_h * 0.50)), bevel=0.0, segments=1, smooth=True)
        ctx.add(st, canvas_zone)
    stb = box_object("PackFlapStitchB", (width * 0.90, 0.0020, 0.0022), matrix=mat @ Matrix.Translation((0.0, depth * 0.5 + 0.0112, height * 0.5 - flap_h + 0.010)), bevel=0.0, segments=1, smooth=True)
    ctx.add(stb, canvas_zone)
    # slim side pockets with flaps on the pack flanks
    for sx in (-1, 1):
        px = sx * (width * 0.5 + 0.018)
        side = box_object("PackSidePocket", (0.040, depth * 0.72, height * 0.56), matrix=mat @ Matrix.Translation((px, 0.004, -height * 0.06)), bevel=0.008, segments=1, smooth=True)
        ctx.add(side, canvas_zone)
        sflap = box_object("PackSidePocketFlap", (0.043, 0.009, 0.034), matrix=mat @ Matrix.Translation((px, depth * 0.36 + 0.001, height * 0.185)), bevel=0.0, segments=1, smooth=True)
        ctx.add(sflap, canvas_zone)
    # two vertical leather straps with buckles and keepers
    for sx in (-1, 1):
        x = sx * width * 0.27
        pts = []
        normals = []
        for i in range(8):
            t = i / 7.0
            z_local = lerp(height * 0.5 + 0.012, -height * 0.20, t)
            y_local = depth * 0.5 + 0.013 - 0.012 * smoothstep(0.0, 0.25, t)
            p = mat @ Vector((x, y_local, z_local))
            pts.append(p)
            normals.append(Vector((0, 1, 0.15)).normalized())
        strap = ribbon_mesh("PackStrap", pts, [0.026] * len(pts), normals, thickness=0.0032)
        ctx.add(strap, leather_zone)
        bp = mat @ Vector((x, depth * 0.5 + 0.025, -height * 0.10))
        buckle_small(ctx, bp, n, buckle_zone, width=0.030, height=0.026, name="PackStrapBuckle")
        kp = mat @ Vector((x, depth * 0.5 + 0.021, -height * 0.155))
        keeper = box_object("PackStrapKeeper", (0.034, 0.006, 0.012), matrix=mat @ Matrix.Translation((x, depth * 0.5 + 0.020, -height * 0.155)), bevel=0.002, segments=1, smooth=True)
        ctx.add(keeper, leather_zone)
    # rolled greatcoat/blanket across the top
    roll_center = mat @ Vector((0.0, 0.020, height * 0.5 + 0.072))
    roll_r = 0.050
    roll_len = width + 0.075
    rings = []
    segs = 16
    stations = 10
    for i in range(stations):
        t = i / (stations - 1)
        x = (t - 0.5) * roll_len
        bulge = 1.0 + 0.08 * math.sin(math.pi * t)
        r = roll_r * bulge
        ring = []
        for j in range(segs):
            a = 2.0 * math.pi * j / segs
            fold = 1.0 + 0.045 * math.sin(a * 3.0 + t * 9.0) + 0.022 * math.sin(a * 5.0 - t * 13.0)
            ring.append(roll_center + Vector((x, math.cos(a) * r * fold, math.sin(a) * r * fold)))
        rings.append(ring)
    roll = loft_object("GreatcoatRoll", rings, smooth=True, cap_start=True, cap_end=True)
    recalc_normals(roll)
    ctx.add(roll, wool_zone)
    for sx in (-1, 1):
        cx = roll_center.x + sx * roll_len * 0.26
        ring_pts = []
        normals = []
        for j in range(15):
            a = 2.0 * math.pi * j / 14.0
            p = Vector((cx, roll_center.y + math.cos(a) * (roll_r + 0.006), roll_center.z + math.sin(a) * (roll_r + 0.006)))
            ring_pts.append(p)
            normals.append(Vector((0.0, math.cos(a), math.sin(a))).normalized())
        strap = ribbon_mesh("RollStrap", ring_pts, [0.022] * len(ring_pts), normals, thickness=0.003)
        ctx.add(strap, strap_zone)
        rb = Vector((cx, roll_center.y + roll_r + 0.011, roll_center.z - 0.004))
        buckle_small(ctx, rb, Vector((0.0, 1.0, 0.15)).normalized(), buckle_zone, width=0.028, height=0.022, name="RollStrapBuckle")


def build_haversack_and_bottle(ctx: BuildContext, surf: TunicSurface, canvas_zone: str, leather_zone: str, metal_zone: str, strap_zone: str, buckle_zone: str = "gear_brass") -> None:
    # water bottle in khaki canvas cover on one hip
    theta = math.radians(112.0)
    z = 0.94
    p = surf.point(theta, z, extra=0.024, use_folds=False)
    n = surf.normal(theta, z)
    centre = p + n * 0.028
    rings = []
    segs = 16
    for j in range(9):
        t = j / 8.0
        a = math.pi * t
        zz = math.cos(a) * 0.068
        rr = math.sin(a)
        ring = []
        for i in range(segs):
            th = 2.0 * math.pi * i / segs
            lx = math.cos(th) * 0.044 * rr * (1.0 + 0.03 * math.sin(th * 3.0 + j * 0.9))
            ly = math.sin(th) * 0.030 * rr
            tangent = Vector((math.cos(theta), math.sin(theta), 0.0)).normalized()
            ring.append(centre + tangent * lx + n * ly + Vector((0, 0, zz)))
        rings.append(ring)
    bottle = loft_object("WaterBottle", rings, smooth=True)
    bm = bmesh.new(); bm.from_mesh(bottle.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(bottle.data); bm.free()
    ctx.add(bottle, canvas_zone)
    neck_base = centre + Vector((0, 0, 0.064))
    neck = cylinder_object("WaterBottleNeck", neck_base, neck_base + Vector((0, 0, 0.024)), 0.016, 0.015, segments=10, caps=True, smooth=True)
    ctx.add(neck, metal_zone)
    cork = cylinder_object("WaterBottleStopper", neck_base + Vector((0, 0, 0.022)), neck_base + Vector((0, 0, 0.038)), 0.014, 0.016, segments=10, caps=True, smooth=True)
    ctx.add(cork, leather_zone)
    # canvas shoulder cradle with two crossing leather ties and a buckle
    carriage_loop(ctx, surf, strap_zone, 112.0, z_top=1.03, width=0.026, drop=0.22, extra_out=0.008, name="BottleCradle")
    tie_strap(ctx, surf, leather_zone, 112.0, z=0.990, width=0.020, extra=0.022, name="BottleStrap")
    tie_strap(ctx, surf, leather_zone, 112.0, z=0.905, width=0.018, extra=0.022, name="BottleStrapLow")
    tb = surf.point(math.radians(112.0), 0.948, extra=0.058, use_folds=False)
    buckle_small(ctx, tb, surf.normal(math.radians(112.0), 0.948), buckle_zone, width=0.020, height=0.018, name="BottleStrapBuckle")

    # haversack on opposite rear hip (canvas satchel with pleats, flap strap and buckle)
    theta2 = math.radians(-148.0)
    z2 = 0.950
    p2 = surf.point(theta2, z2, extra=0.010, use_folds=False)
    n2 = surf.normal(theta2, z2)
    mat = frame_matrix(p2 + n2 * 0.025, n2, Vector((0, 0, 1)))
    satchel = box_object("Haversack", (0.160, 0.046, 0.150), matrix=mat, bevel=0.013, segments=3, smooth=True)
    ctx.add(satchel, canvas_zone)
    for sx in (-1, 1):
        pleat = box_object("HaversackPleat", (0.010, 0.008, 0.112), matrix=mat @ Matrix.Translation((sx * 0.050, 0.024, -0.004)), bevel=0.0, segments=1, smooth=True)
        ctx.add(pleat, canvas_zone)
        gusset = box_object("HaversackGusset", (0.010, 0.040, 0.132), matrix=mat @ Matrix.Translation((sx * 0.082, 0.002, 0.0)), bevel=0.0, segments=1, smooth=True)
        ctx.add(gusset, canvas_zone)
    flap = box_object("HaversackFlap", (0.165, 0.010, 0.074), matrix=mat @ Matrix.Translation((0.0, 0.025, 0.042)), bevel=0.005, segments=2, smooth=True)
    ctx.add(flap, canvas_zone)
    flap_lip = box_object("HaversackFlapLip", (0.150, 0.005, 0.007), matrix=mat @ Matrix.Translation((0.0, 0.0295, 0.009)), bevel=0.0022, segments=1, smooth=True)
    ctx.add(flap_lip, canvas_zone)
    # vertical leather closure strap from the flap down to the buckle
    strap_pts = [mat @ Vector((0.0, 0.0312 - 0.004 * t, lerp(0.072, -0.008, t))) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
    closure = ribbon_mesh("HaversackStrap", strap_pts, [0.020] * len(strap_pts), [n2] * len(strap_pts), thickness=0.0028)
    ctx.add(closure, leather_zone)
    buckle_small(ctx, mat @ Vector((0.0, 0.033, 0.016)), n2, buckle_zone, width=0.026, height=0.022, name="HaversackBuckle")
    carriage_loop(ctx, surf, leather_zone, -148.0, z_top=1.03, width=0.024, drop=0.13, extra_out=0.008, name="HaversackStrap")


def build_bayonet_frog(ctx: BuildContext, surf: TunicSurface, leather_zone: str, metal_zone: str, wood_zone: str, angle_deg: float = -104.0) -> None:
    theta = math.radians(angle_deg)
    # frog loop on belt
    carriage_loop(ctx, surf, leather_zone, angle_deg, z_top=1.035, width=0.042, drop=0.080, extra_out=0.007, name="BayonetFrog")
    z_mid = 0.93
    p = surf.point(theta, z_mid, extra=0.026, use_folds=False)
    n = surf.normal(theta, z_mid)
    up = Vector((0, 0, 1))
    mat = frame_matrix(p, n, up)
    # leather frog body over the scabbard throat
    frog = box_object("BayonetFrogBody", (0.050, 0.026, 0.115), matrix=mat @ Matrix.Translation((0, 0, 0.0)), bevel=0.008, segments=2, smooth=True)
    ctx.add(frog, leather_zone)
    # bayonet scabbard hanging down the thigh
    scab_rings = []
    for j, (dz, r) in enumerate(((0.045, 0.017), (0.0, 0.0175), (-0.16, 0.0155), (-0.30, 0.0135), (-0.365, 0.005))):
        ring = []
        for i in range(8):
            a = 2.0 * math.pi * i / 8
            ring.append(mat @ Vector((math.cos(a) * r, math.sin(a) * r * 0.78, dz)))
        scab_rings.append(ring)
    scab = loft_object("BayonetScabbard", scab_rings, smooth=True, cap_start=True, cap_end=True)
    recalc_normals(scab)
    ctx.add(scab, leather_zone)
    # chape (metal tip)
    chape = cylinder_object("BayonetChape", mat @ Vector((0, 0, -0.34)), mat @ Vector((0, 0, -0.385)), 0.014, 0.006, segments=8, caps=True, smooth=True)
    ctx.add(chape, metal_zone)
    # bayonet handle and crossguard protruding above the frog
    handle = cylinder_object("BayonetHandle", mat @ Vector((0, 0, 0.055)), mat @ Vector((0, 0, 0.165)), 0.0145, 0.0125, segments=10, caps=True, smooth=True)
    ctx.add(handle, wood_zone)
    pommel = cylinder_object("BayonetPommel", mat @ Vector((0, 0, 0.163)), mat @ Vector((0, 0, 0.180)), 0.015, 0.013, segments=10, caps=True, smooth=True)
    ctx.add(pommel, metal_zone)
    guard = box_object("BayonetGuard", (0.060, 0.018, 0.010), matrix=mat @ Matrix.Translation((0, 0, 0.050)), bevel=0.003, segments=1, smooth=True)
    ctx.add(guard, metal_zone)
    muzzle_ring = cylinder_object("BayonetMuzzleRing", mat @ Vector((0.031, 0, 0.050)), mat @ Vector((0.031, 0, 0.032)), 0.012, 0.012, segments=8, caps=True, smooth=True)
    ctx.add(muzzle_ring, metal_zone)


def build_german_y_straps(ctx: BuildContext, surf: TunicSurface, leather_zone: str, metal_zone: str) -> None:
    from mathutils.bvhtree import BVHTree

    extra = 0.016
    bvh = None
    if ctx.tunic_obj is not None:
        tv = [v.co.copy() for v in ctx.tunic_obj.data.vertices]
        tf = [tuple(p.vertices) for p in ctx.tunic_obj.data.polygons]
        bvh = BVHTree.FromPolygons(tv, tf)
    cy_mid = surf.base(1.2)[1]
    cx_pad, cy_pad, rx_pad, ry_pad = surf.base(1.20)
    pad_center = Vector((0.0, cy_pad + ry_pad + extra + 0.003, 1.205))
    for side in (-1, 1):
        pts: List[Vector] = []
        nf = 10
        for i in range(nf):
            t = i / nf
            z = lerp(1.06, 1.432, t)
            ang = piecewise(t, [(0.0, 22.0), (0.25, 18.0), (0.55, 17.0), (0.80, 30.0), (1.0, 46.0)])
            pts.append(surf.point(side * math.radians(ang), z, extra=extra, use_folds=False))
        front_edge = pts[-1]
        back_pts: List[Vector] = []
        nr = 8
        for i in range(nr + 1):
            t = i / nr
            z = lerp(1.432, 1.285, t)
            alpha = piecewise(t, [(0.0, 46.0), (0.45, 34.0), (1.0, 20.0)])
            theta = math.pi - side * math.radians(alpha)
            back_pts.append(surf.point(theta, z, extra=extra, use_folds=False))
        back_edge = back_pts[0]
        x_top = 0.5 * (front_edge.x + back_edge.x)
        for i in range(1, 4):
            t = i / 4.0
            y = lerp(front_edge.y, back_edge.y, t)
            x = x_top
            z_surf = max(front_edge.z, back_edge.z)
            if bvh is not None:
                loc, _n, _idx, _d = bvh.ray_cast(Vector((x, y, 2.08)), Vector((0.0, 0.0, -1.0)))
                if loc is not None:
                    z_surf = loc.z
            pts.append(Vector((x, y, z_surf + extra * 1.08 + 0.003 * math.sin(math.pi * t))))
        pts.extend(back_pts)
        last = back_pts[-1]
        # converge on the back pad sides, staying clear of the canister spine column
        for i in range(1, 4):
            t = i / 3.0
            p = last.lerp(pad_center + Vector((side * 0.036, 0.0, 0.0)), t)
            p.y += 0.003 * math.sin(math.pi * t)
            pts.append(p)
        path = sample_polyline(pts, 34)
        normals = []
        for p in path:
            if p.z > 1.39:
                n = Vector((p.x * 0.6, (p.y - cy_mid) * 0.35, 1.0))
            else:
                n = Vector((p.x * 0.9, (p.y - cy_mid) * 0.65, 0.15))
            if n.length < 1e-5:
                n = Vector((0, 1, 0))
            normals.append(n.normalized())
        obj = ribbon_mesh("YStrap", path, [0.040] * len(path), normals, thickness=0.0036)
        ctx.add(obj, leather_zone)
        idx = int(len(path) * 0.30)
        buckle_small(ctx, path[idx], normals[idx], metal_zone, width=0.014, height=0.024, name="YStrapBuckle")

        # lower rear strap: from the outer edge of the back pad down/outward around the canister to the rear belt
        rear_theta = math.pi - side * math.radians(27.0)
        belt_back = surf.point(rear_theta, 1.055, extra=extra, use_folds=False)
        lower = []
        nl = []
        pad_edge = pad_center + Vector((side * 0.040, 0.002, -0.014))
        for i in range(10):
            t = i / 9.0
            p = pad_edge.lerp(belt_back, t)
            cx2, cy2, rx2, ry2 = surf.base(p.z)
            surf_y = cy2 + ry2 + extra + 0.001
            # bow outward around the canister lower body so it never clips the canister
            side_bow = side * 0.050 * math.sin(math.pi * t)
            p.x = pad_edge.x + (belt_back.x - pad_edge.x) * t + side_bow
            p.y = max(p.y, surf_y) + 0.004 * math.sin(math.pi * t)
            lower.append(p)
            nl.append(Vector((p.x * 0.7, 1.0, 0.12)).normalized())
        low_obj = ribbon_mesh("YStrapRear", lower, [0.036] * len(lower), nl, thickness=0.0036)
        ctx.add(low_obj, leather_zone)

    mat = frame_matrix(pad_center, Vector((0, 1, 0)), Vector((0, 0, 1)))
    pad = box_object("YStrapBackPad", (0.094, 0.014, 0.056), matrix=mat, bevel=0.009, segments=2, smooth=True)
    ctx.add(pad, leather_zone)
    # cross stitch on the pad + two rivets
    for ang in (-38.0, 38.0):
        st = box_object("YStrapPadStitch", (0.078, 0.002, 0.0022), matrix=mat @ Matrix.Rotation(math.radians(ang), 4, "Y"), bevel=0.0, segments=1, smooth=True)
        ctx.add(st, leather_zone)
    ring = cylinder_object("YStrapRing", pad_center + Vector((0, 0.010, -0.042)), pad_center + Vector((0, 0.017, -0.042)), 0.018, 0.018, segments=12, caps=True, smooth=True)
    ctx.add(ring, metal_zone)


def build_german_belt_kit(ctx: BuildContext, surf: TunicSurface, leather_zone: str, leather_dark_zone: str, canvas_zone: str, felt_zone: str, metal_zone: str, aluminium_zone: str, strap_zone: str) -> None:
    z_belt = 1.045
    belt_band(ctx, surf, leather_zone, z_belt, width=0.054, extra=0.0072, thickness=0.0046, name="GermanBelt")
    buckle_frame(ctx, surf, metal_zone, z_belt, width=0.058, height=0.058, bar=0.010, extra=0.012, name="GermanBuckle")
    add_belt_keepers(ctx, surf, leather_zone, z_belt, 0.054, (-88.0, -9.0, 9.0, 88.0, 160.0, -160.0), extra=0.0072, name="GermanBeltKeeper")
    # two large triple-cell ammunition pouches either side of the buckle
    for ang, zc in ((-39.0, 0.990), (39.0, 0.990)):
        pouch(ctx, surf, leather_zone, ang, zc, width=0.136, height=0.126, depth=0.056, cells=3, button_zone=metal_zone, stud=True, extra_out=0.008, name="AmmoPouch")
    # bread bag on the left rear hip (canvas with pleats, leather straps and buckles)
    theta = math.radians(122.0)
    z_b = 0.925
    p = surf.point(theta, z_b, extra=0.010, use_folds=False)
    n = surf.normal(theta, z_b)
    mat = frame_matrix(p + n * 0.031, n, Vector((0, 0, 1)))
    bread = box_object("BreadBag", (0.190, 0.058, 0.175), matrix=mat, bevel=0.020, segments=3, smooth=True)
    ctx.add(bread, canvas_zone)
    for sx in (-1, 1):
        pleat = box_object("BreadBagPleat", (0.012, 0.010, 0.124), matrix=mat @ Matrix.Translation((sx * 0.058, 0.029, -0.008)), bevel=0.0, segments=1, smooth=True)
        ctx.add(pleat, canvas_zone)
        gus = box_object("BreadBagGusset", (0.010, 0.050, 0.150), matrix=mat @ Matrix.Translation((sx * 0.097, 0.0, 0.0)), bevel=0.0, segments=1, smooth=True)
        ctx.add(gus, canvas_zone)
    flap = box_object("BreadBagFlap", (0.195, 0.010, 0.085), matrix=mat @ Matrix.Translation((0.0, 0.033, 0.048)), bevel=0.005, segments=2, smooth=True)
    ctx.add(flap, canvas_zone)
    flap_lip = box_object("BreadBagFlapLip", (0.176, 0.005, 0.008), matrix=mat @ Matrix.Translation((0.0, 0.0375, 0.010)), bevel=0.0025, segments=1, smooth=True)
    ctx.add(flap_lip, canvas_zone)
    for sx in (-1, 1):
        st_pts = [mat @ Vector((sx * 0.058, 0.0435 - 0.005 * min(t * 3.0, 1.0), lerp(0.086, -0.012, t))) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
        st = ribbon_mesh("BreadBagStrap", st_pts, [0.018] * len(st_pts), [n] * len(st_pts), thickness=0.0028)
        ctx.add(st, leather_zone)
        buckle_small(ctx, mat @ Vector((sx * 0.058, 0.0438, 0.004)), n, metal_zone, width=0.024, height=0.020, name="BreadBagBuckle")
    carriage_loop(ctx, surf, leather_zone, 122.0, z_top=1.035, width=0.028, drop=0.13, extra_out=0.010, name="BreadBagStrapLoop")

    # canteen on right rear hip (felt-covered kidney bottle + metal cup and cover flap)
    theta2 = math.radians(-112.0)
    z_c = 0.955
    p2 = surf.point(theta2, z_c, extra=0.008, use_folds=False)
    n2 = surf.normal(theta2, z_c)
    tangent2 = Vector((math.cos(theta2), math.sin(theta2), 0.0)).normalized()
    centre = p2 + n2 * 0.030
    rings = []
    segs = 16
    for j in range(8):
        t = j / 7.0
        a = math.pi * t
        zz = math.cos(a) * 0.068
        rr = math.sin(a)
        ring = []
        for i in range(segs):
            th = 2.0 * math.pi * i / segs
            lx = math.cos(th) * 0.062 * rr
            ly = math.sin(th) * 0.032 * rr * (1.0 + 0.04 * math.sin(th * 3.0 + j * 0.8))
            ring.append(centre + tangent2 * lx + n2 * ly + Vector((0, 0, zz)))
        rings.append(ring)
    canteen = loft_object("Canteen", rings, smooth=True)
    bm = bmesh.new(); bm.from_mesh(canteen.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(canteen.data); bm.free()
    ctx.add(canteen, felt_zone)
    # felt cover seam band + drawstring around the shoulder of the canteen
    seam_ring = []
    for i in range(17):
        a = 2.0 * math.pi * i / 16.0
        seam_ring.append(centre + tangent2 * math.cos(a) * 0.061 + n2 * math.sin(a) * 0.0315 + Vector((0, 0, 0.030)))
    seam_ns = [(tangent2 * math.cos(2.0 * math.pi * i / 16.0) + n2 * math.sin(2.0 * math.pi * i / 16.0)).normalized() for i in range(17)]
    seam_band = ribbon_mesh("CanteenCoverSeam", seam_ring, [0.010] * 17, seam_ns, thickness=0.0016)
    ctx.add(seam_band, strap_zone)
    cup_base = centre + Vector((0, 0, 0.070))
    cup = cylinder_object("CanteenCup", cup_base, cup_base + Vector((0, 0, 0.030)), 0.036, 0.039, segments=12, caps=True, smooth=True)
    ctx.add(cup, aluminium_zone)
    lid = cylinder_object("CanteenLid", cup_base + Vector((0, 0, 0.030)), cup_base + Vector((0, 0, 0.040)), 0.037, 0.032, segments=12, caps=True, smooth=True)
    ctx.add(lid, aluminium_zone)
    carrying_loop = [cup_base + tangent2 * math.cos(2.0 * math.pi * i / 12.0) * 0.041 + n2 * math.sin(2.0 * math.pi * i / 12.0) * 0.041 + Vector((0, 0, 0.012)) for i in range(13)]
    loop_ns = [(tangent2 * math.cos(2.0 * math.pi * i / 12.0) + n2 * math.sin(2.0 * math.pi * i / 12.0)).normalized() for i in range(13)]
    canteen_strap = ribbon_mesh("CanteenCupStrap", carrying_loop, [0.010] * 13, loop_ns, thickness=0.0018)
    ctx.add(canteen_strap, leather_dark_zone)
    carriage_loop(ctx, surf, leather_zone, -112.0, z_top=1.035, width=0.026, drop=0.115, extra_out=0.010, name="CanteenLoop")
    tie_strap(ctx, surf, leather_dark_zone, -112.0, z=1.002, width=0.020, extra=0.024, name="CanteenStrap")

    # gas-mask canister (Bereitschaftsbüchse) worn on the back OUTSIDE the Y-straps,
    # centred on the spine with visible clearance from the back pad/ring (no clipped brown wedge)
    cx, cy, rx, ry = surf.base(1.16)
    can_x = 0.0
    can_r = 0.058
    can_y = cy + ry + 0.104
    z0, z1 = 1.090, 1.302
    can = cylinder_object("GasMaskCanister", Vector((can_x, can_y, z0)), Vector((can_x, can_y, z1)), can_r, can_r, segments=20, caps=False, smooth=True)
    ctx.add(can, metal_zone)
    can_top = cylinder_object("GasMaskCanisterLid", Vector((can_x, can_y, z1 - 0.002)), Vector((can_x, can_y, z1 + 0.017)), can_r + 0.003, can_r - 0.002, segments=20, caps=True, smooth=True)
    ctx.add(can_top, metal_zone)
    can_lid_ring = _tube_ring("GasMaskCanisterLidRim", Vector((can_x, can_y, z1 + 0.002)), Vector((can_x, can_y, z1 + 0.010)), can_r + 0.0045, can_r + 0.0015, segs=20)
    ctx.add(can_lid_ring, metal_zone)
    can_bottom = cylinder_object("GasMaskCanisterBase", Vector((can_x, can_y, z0 - 0.012)), Vector((can_x, can_y, z0 + 0.002)), can_r - 0.002, can_r + 0.001, segments=20, caps=True, smooth=True)
    ctx.add(can_bottom, metal_zone)
    # metal carrying handle loop on top of the lid
    handle_pts = [Vector((can_x + math.cos(math.pi * (0.10 + 0.80 * i / 6.0)) * 0.032, can_y, z1 + 0.019 + 0.022 * math.sin(math.pi * i / 6.0))) for i in range(7)]
    handle_ns = [Vector((0.0, 0.0, 1.0))] * 7
    handle = ribbon_mesh("GasMaskCanisterHandle", handle_pts, [0.011] * 7, handle_ns, thickness=0.0032)
    ctx.add(handle, metal_zone)
    # two canvas retention bands around the canister + vertical saddle straps on the back face with buckles
    for zz in (1.125, 1.262):
        band_pts = []
        band_ns = []
        for i in range(21):
            a = 2.0 * math.pi * i / 20.0
            band_pts.append(Vector((can_x + math.cos(a) * (can_r + 0.0015), can_y + math.sin(a) * (can_r + 0.0015), zz)))
            band_ns.append(Vector((math.cos(a), math.sin(a), 0.0)).normalized())
        band = ribbon_mesh("CanisterBand", band_pts, [0.020] * len(band_pts), band_ns, thickness=0.0024)
        ctx.add(band, strap_zone)
    for sx in (-1, 1):
        sxp = can_x + sx * 0.026
        pts = [Vector((sxp, can_y + can_r + 0.004, lerp(z0 - 0.020, z1 + 0.020, t))) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
        saddle = ribbon_mesh("CanisterSaddleStrap", pts, [0.020] * 5, [Vector((0, 1, 0))] * 5, thickness=0.0032)
        ctx.add(saddle, leather_zone)
        buckle_small(ctx, Vector((sxp, can_y + can_r + 0.007, z0 + 0.020)), Vector((0, 1, 0)), metal_zone, width=0.024, height=0.020, name="CanisterStrapBuckle")
        # short strap from the canister bottom edge forward/down to the rear belt
        belt_pt = surf.point(math.radians(180.0 - sx * 16.0), 1.055, extra=0.010, use_folds=False)
        low_pts = [Vector((sxp, can_y - 0.006, z0 - 0.004)), Vector((sxp * 1.4, can_y - 0.050, z0 - 0.050)), belt_pt + Vector((sx * 0.012, 0.004, 0.0))]
        low_strap = ribbon_mesh("CanisterBeltStrap", sample_polyline(low_pts, 5), [0.022] * 6, [Vector((0, 1, 0.3)).normalized()] * 6, thickness=0.0032)
        ctx.add(low_strap, strap_zone)


def build_british_ammo_belt(ctx: BuildContext, surf: TunicSurface, canvas_zone: str, leather_zone: str, metal_zone: str, strap_zone: str) -> None:
    z_belt = 1.045
    belt_band(ctx, surf, canvas_zone, z_belt, width=0.054, extra=0.0068, thickness=0.0048, name="WebbingBelt")
    buckle_frame(ctx, surf, metal_zone, z_belt, width=0.058, height=0.058, bar=0.010, extra=0.012, name="WebbingBuckle")
    add_belt_keepers(ctx, surf, canvas_zone, z_belt, 0.054, (-52.0, -8.0, 8.0, 52.0, 150.0, -122.0), extra=0.0068, name="WebbingKeeper")
    # five basic pouches: two left front, two right front, one left rear
    for ang, zc in ((-24.0, 0.982), (-76.0, 0.982), (24.0, 0.982), (76.0, 0.982), (-142.0, 0.982)):
        pouch(ctx, surf, canvas_zone, ang, zc, width=0.098, height=0.112, depth=0.052, cells=0, button_zone=metal_zone, stud=True, extra_out=0.007, name="BasicPouch")
    # cross straps over both shoulders
    for side in (-1, 1):
        path, normals = build_shoulder_strap(ctx, surf, strap_zone, side, front_theta=23.0, rear_theta=27.0, width=0.044, thickness=0.0036, extra=0.016, name="WebbingShoulderStrap")
        idx = int(len(path) * 0.26)
        buckle_small(ctx, path[idx], normals[idx], metal_zone, width=0.030, height=0.026, name="WebbingAdjuster")
        idx2 = int(len(path) * 0.78)
        buckle_small(ctx, path[idx2], normals[idx2], metal_zone, width=0.030, height=0.026, name="WebbingAdjuster")


