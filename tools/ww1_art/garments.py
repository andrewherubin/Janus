"""Clothing, boots and helmet geometry builders for WW1 look-dev soldiers."""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Callable, Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Matrix, Vector

from common import (
    BodyMetrics,
    WeightSampler,
    add_bevel,
    add_solidify,
    box_object,
    frame_matrix,
    apply_modifier,
    clamp,
    cylinder_object,
    ellipse_ring,
    ensure_armature,
    loft_object,
    log,
    mesh_from_pydata,
    normalize_weight_dict,
    piecewise,
    recalc_normals,
    ribbon_mesh,
    sample_arm_center,
    sample_polyline,
    set_active,
    set_vertex_weights,
    smoothstep,
    transform_mesh,
    tri_count,
    weights_mix,
    weights_rigid,
    weights_transfer,
    gauss,
    lerp,
)
from materials import ZoneMaterial


@dataclass
class Part:
    obj: bpy.types.Object
    zone: str
    group: str


def brass_zone(ctx: "BuildContext") -> str:
    return "ger_brass" if "ger_brass" in ctx.zones else "gear_brass"


class BuildContext:
    def __init__(
        self,
        faction: str,
        metrics: BodyMetrics,
        rig: bpy.types.Object,
        sampler: WeightSampler,
        zones: Dict[str, ZoneMaterial],
        bodymesh: bpy.types.Object,
    ):
        self.faction = faction
        self.metrics = metrics
        self.rig = rig
        self.sampler = sampler
        self.zones = zones
        self.bodymesh = bodymesh
        self.parts: List[Part] = []
        self.tunic_obj: Optional[bpy.types.Object] = None

    def add(
        self,
        obj: bpy.types.Object,
        zone: str,
        weighting: str = "transfer",
        bone: Optional[str] = None,
        weights_fn: Optional[Callable[[Vector], Dict[str, float]]] = None,
        smooth: bool = True,
    ) -> bpy.types.Object:
        zm = self.zones[zone]
        obj.data.materials.clear()
        obj.data.materials.append(zm.material)
        if smooth:
            for p in obj.data.polygons:
                p.use_smooth = True
        if weighting == "transfer":
            weights_transfer(obj, self.sampler, self.rig)
        elif weighting == "rigid":
            weights_rigid(obj, self.rig, bone or "spine_02")
        elif weighting == "mix":
            assert weights_fn is not None
            weights_mix(obj, self.rig, weights_fn)
        elif weighting == "existing":
            for mod in list(obj.modifiers):
                if mod.type != "ARMATURE":
                    obj.modifiers.remove(mod)
            ensure_armature(obj, self.rig)
        else:
            raise ValueError(weighting)
        ensure_armature(obj, self.rig)
        self.parts.append(Part(obj, zone, zm.group))
        return obj


@dataclass
class TunicParams:
    hem_z: float
    top_z: float
    ease_table: List[Tuple[float, float]]
    skirt_folds: float = 0.010
    body_folds: float = 0.0020
    segments: int = 36
    rings: int = 17
    thickness: float = 0.0045
    seed: float = 0.0


class TunicSurface:
    def __init__(self, metrics: BodyMetrics, params: TunicParams):
        self.metrics = metrics
        self.params = params
        self.anchor_z = 0.86
        self.hip_bump = 0.034
        # torso cross-sections only exist above the crotch; below the hip anchor the
        # skirt is draped around both the hip section and the breeches/thigh envelopes
        raw = metrics.torso_at(self.anchor_z)
        self.anchor_raw = raw
        self.anchor_profile = (raw[0], raw[1], raw[2] + 0.036, raw[3] + 0.004)
        leg_ext = []
        leg_fronts = []
        leg_backs = []
        for side in (-1, 1):
            cx, cy, rx, ry = metrics.leg_at(side, params.hem_z + 0.015)
            leg_ext.append(abs(cx) + rx + 0.012 + 0.010)  # breeches ease + fold clearance
            leg_fronts.append(cy - ry - 0.012 - 0.010)
            leg_backs.append(cy + ry + 0.012 + 0.010)
        anchor_front = self.anchor_profile[1] - self.anchor_profile[3]
        anchor_back = self.anchor_profile[1] + self.anchor_profile[3]
        hem_rx = max(self.anchor_profile[2], max(leg_ext)) + 0.012
        hem_front = min(anchor_front - 0.006, min(leg_fronts) - 0.006)
        hem_back = max(anchor_back + 0.008, max(leg_backs) + 0.006)
        hem_cy = 0.5 * (hem_front + hem_back)
        hem_ry = 0.5 * (hem_back - hem_front)
        self.hem_profile = (0.0, hem_cy, hem_rx, hem_ry)

    def base(self, z: float) -> Tuple[float, float, float, float]:
        p = self.params
        ease = piecewise(z, p.ease_table)
        if z >= self.anchor_z:
            cx, cy, rx, ry = self.metrics.torso_at(z)
            hip = self.hip_bump * gauss(z, self.anchor_z + 0.005, 0.045)
            return cx, cy, rx + ease + hip, ry + ease + 0.004 * gauss(z, self.anchor_z + 0.005, 0.045)
        t = clamp((self.anchor_z - z) / max(self.anchor_z - p.hem_z, 1e-4), 0.0, 1.0)
        ts = t * t * (3.0 - 2.0 * t)
        a = self.anchor_profile
        b = self.hem_profile
        cx = lerp(a[0], b[0], ts)
        cy = lerp(a[1], b[1], ts)
        rx = lerp(a[2], b[2], ts)
        ry = lerp(a[3], b[3], ts)
        e = ease * (1.0 - ts) + 0.002 * ts
        return cx, cy, rx + e, ry + e

    def folds(self, theta: float, z: float) -> float:
        p = self.params
        anchor_z = self.anchor_z
        skirt = 1.0 - smoothstep(p.hem_z + 0.005, anchor_z + 0.10, z)
        s = p.seed
        f = skirt * (
            p.skirt_folds * math.sin(6.0 * theta + 0.7 + s)
            + 0.40 * p.skirt_folds * math.sin(11.0 * theta + 2.1 + s * 1.7)
            + 0.25 * p.skirt_folds * math.sin(3.0 * theta - 0.5 + s)
        )
        # torso drape: belt blousing, vertical back folds, shoulder-blade pull, underarm tension
        f += p.body_folds * math.sin(5.0 * theta + z * 14.0 + s) * smoothstep(p.hem_z + 0.04, p.hem_z + 0.2, z)
        f += 0.55 * p.body_folds * math.sin(9.0 * theta - z * 22.0 + 1.3 + s)
        back_w = max(0.0, -math.cos(theta)) ** 1.3
        side_w = abs(math.sin(theta)) ** 2.2
        f += 0.0024 * math.sin(theta * 8.0 + z * 9.0 + 0.9 + s) * back_w * smoothstep(0.83, 1.00, z)
        diag = math.sin(z * 24.0 + theta * 3.0 + 0.4 + s)
        f += 0.0018 * diag * gauss(z, 1.28, 0.085) * (0.35 + 0.65 * back_w)
        f += 0.0019 * math.sin(z * 58.0 + theta * 2.0 + 0.3) * side_w * gauss(z, 1.21, 0.075)
        # gathered cloth bunching just above the belt
        f += 0.0024 * math.sin((z - 1.045) * 155.0 + 1.2 * math.sin(theta * 2.0 + s)) * gauss(z, 1.075, 0.032)
        # chest / upper-back tension creases
        f += 0.0010 * math.sin((z - 1.03) * 185.0) * gauss(z, 1.055, 0.045)
        f += 0.0011 * math.sin(theta * 4.0 + 1.0) * gauss(z, 1.25, 0.12)
        return f


    def point(self, theta: float, z: float, extra: float = 0.0, use_folds: bool = True) -> Vector:
        cx, cy, rx, ry = self.base(z)
        fo = self.folds(theta, z) if use_folds else 0.0
        x = cx + (rx + fo + extra) * math.sin(theta)
        y = cy - (ry + fo + extra) * math.cos(theta)
        return Vector((x, y, z))

    def normal(self, theta: float, z: float) -> Vector:
        cx, cy, rx, ry = self.base(z)
        nx = math.sin(theta) / max(rx, 1e-4)
        ny = -math.cos(theta) / max(ry, 1e-4)
        n = Vector((nx, ny, 0.0))
        if n.length < 1e-8:
            return Vector((0.0, -1.0, 0.0))
        return n.normalized()


def make_tunic_body(ctx: BuildContext, surf: TunicSurface, zone: str) -> bpy.types.Object:
    p = surf.params
    zs = [lerp(p.hem_z, p.top_z, i / (p.rings - 1)) for i in range(p.rings)]
    rings: List[List[Vector]] = []
    for zi, z in enumerate(zs):
        ring: List[Vector] = []
        for i in range(p.segments):
            theta = 2.0 * math.pi * i / p.segments
            zz = z
            if zi == 0:
                zz = z + 0.004 * math.sin(6.0 * theta + 0.7 + p.seed)
            pt = surf.point(theta, zz)
            ring.append(Vector((pt.x, pt.y, zz)))
        rings.append(ring)
    obj = loft_object("TunicBody", rings, smooth=True, cap_end=True)
    add_solidify(obj, p.thickness, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone)
    ctx.tunic_obj = obj
    # centre-back and side seam ridges (read as stitched/joined panels in AO and closeups)
    seam_zs = [lerp(p.hem_z + 0.004, p.top_z - 0.02, i / 17.0) for i in range(18)]
    for seam_name, theta in (("TunicBackSeam", math.pi),):
        pts = [surf.point(theta, zz, extra=0.0012) for zz in seam_zs]
        ns = [surf.normal(theta, zz) for zz in seam_zs]
        seam = ribbon_mesh(seam_name, pts, [0.0065] * len(pts), ns, thickness=0.0018)
        ctx.add(seam, zone)
    return obj


def make_collar(ctx: BuildContext, metrics: BodyMetrics, zone: str, height: float = 0.048, closed: bool = True, gap_deg: float = 0.0, thickness: float = 0.0035) -> bpy.types.Object:
    """Stand collar lofted around the neck base."""
    cx, cy, rx_body, ry_body = metrics.torso_at(metrics.height + metrics.ground_z - 0.26)
    # neck centre from head/neck bones
    neck = metrics.bone_heads.get("neck_01", Vector((0.0, -0.02, 1.45)))
    hb = metrics.bone_heads.get("head", Vector((0.0, -0.04, 1.56)))
    nx, ny = neck.x, (neck.y + hb.y) * 0.5 - 0.01
    base_z = neck.z - 0.015
    segs = 32
    gap = math.radians(gap_deg)
    rings_list: List[List[Vector]] = []
    nring = 5
    for j in range(nring):
        t = j / (nring - 1)
        z = base_z + height * t
        # collar sits slightly away from neck at top (a little flare)
        rx = 0.069 + 0.004 * t
        ry = 0.075 + 0.004 * t
        ring = []
        for i in range(segs):
            if closed:
                theta = 2.0 * math.pi * i / segs
            else:
                theta = gap * 0.5 + (2.0 * math.pi - gap) * i / (segs - 1)
            pt = Vector((nx + rx * math.sin(theta), ny - ry * math.cos(theta), z))
            # open collar slightly dips at the front
            if not closed:
                frontness = max(0.0, math.cos(theta))
                pt.z -= 0.012 * frontness * (1.0 - t)
            ring.append(pt)
        rings_list.append(ring)
    if closed:
        obj = loft_object("Collar", rings_list, smooth=True)
    else:
        nu = len(rings_list[0])
        nv = len(rings_list)
        verts = [v for ring in rings_list for v in ring]
        faces = []
        for j in range(nv - 1):
            for i in range(nu - 1):
                a = j * nu + i
                b = j * nu + i + 1
                c = (j + 1) * nu + i + 1
                d = (j + 1) * nu + i
                faces.append((a, b, c, d))
        obj = mesh_from_pydata("Collar", verts, faces, smooth=True)
    add_solidify(obj, thickness, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone)
    return obj


def add_button(ctx: BuildContext, name: str, pos: Vector, normal: Vector, radius: float = 0.0095, height: float = 0.0045, zone: str = "gear_brass", segments: int = 8) -> bpy.types.Object:
    n = normal.normalized()
    p0 = pos + n * 0.0005
    p1 = pos + n * (height + 0.0005)
    obj = cylinder_object(name, p0, p1, radius, radius * 0.92, segments=segments, caps=True, smooth=True)
    # subtle dome cap: pull outer rim in slightly
    return ctx.add(obj, zone)


def make_surface_patch(
    name: str,
    surf: TunicSurface,
    theta_center: float,
    z_center: float,
    arc_width: float,
    height: float,
    nu: int = 7,
    nv: int = 7,
    base_offset: float = 0.004,
    bulge: float = 0.005,
    bottom_curve: float = 0.0,
    top_curve: float = 0.0,
    point_fn: Optional[Callable[[float, float], Vector]] = None,
) -> bpy.types.Object:
    verts: List[Vector] = []
    for j in range(nv):
        v = j / (nv - 1)
        z = z_center - height * 0.5 + height * v
        for i in range(nu):
            u = i / (nu - 1)
            # local arc width converted to angle at current z
            cx, cy, rx, ry = surf.base(z)
            rmean = 0.5 * (rx + ry)
            dtheta = (u - 0.5) * arc_width / max(rmean, 0.05)
            theta = theta_center + dtheta
            zz = z
            if bottom_curve:
                zz += bottom_curve * (1.0 - v) * (abs(u - 0.5) * 2.0) ** 2
            if top_curve:
                zz += top_curve * v * (abs(u - 0.5) * 2.0) ** 2
            bulge_v = bulge * math.sin(math.pi * clamp(v, 0.0, 1.0)) * math.sin(math.pi * clamp(u, 0.0, 1.0)) ** 0.6
            if point_fn is not None:
                pt = point_fn(theta, zz, base_offset + bulge_v)
            else:
                pt = surf.point(theta, zz, base_offset + bulge_v)
            verts.append(pt)
    faces = []
    for j in range(nv - 1):
        for i in range(nu - 1):
            a = j * nu + i
            b = j * nu + i + 1
            c = (j + 1) * nu + i + 1
            d = (j + 1) * nu + i
            faces.append((a, b, c, d))
    obj = mesh_from_pydata(name, verts, faces, smooth=True)
    recalc_normals(obj)
    return obj


def add_pocket(
    ctx: BuildContext,
    surf: TunicSurface,
    zone: str,
    angle_deg: float,
    z_center: float,
    width: float,
    height: float,
    flap_height: float = 0.042,
    pleat: bool = False,
    button_zone: str = "gear_brass",
    button: bool = True,
    base_offset: float = 0.0045,
    thickness: float = 0.0020,
) -> None:
    theta_c = math.radians(angle_deg)
    body = make_surface_patch(
        "Pocket", surf, theta_c, z_center, width, height,
        nu=7, nv=6, base_offset=base_offset, bulge=0.0028,
        bottom_curve=-0.004, top_curve=0.0,
    )
    add_solidify(body, thickness, offset=-1.0)
    recalc_normals(body)
    ctx.add(body, zone)

    # flap overlaps the top of the pocket and extends slightly wider
    z_flap_c = z_center + height * 0.5 - flap_height * 0.2
    flap = make_surface_patch(
        "PocketFlap", surf, theta_c, z_flap_c, width * 1.07, flap_height,
        nu=7, nv=5, base_offset=base_offset + 0.0045, bulge=0.0018,
        bottom_curve=0.012, top_curve=0.0,
    )
    add_solidify(flap, thickness, offset=-1.0)
    recalc_normals(flap)
    ctx.add(flap, zone)

    if pleat:
        # box pleat ridge down the centre of the pocket
        verts = []
        for j in range(5):
            v = j / 4.0
            z = z_center - height * 0.42 + height * 0.84 * v
            for i in range(3):
                u = i / 2.0
                cx, cy, rx, ry = surf.base(z)
                rmean = 0.5 * (rx + ry)
                theta = theta_c + (u - 0.5) * 0.014 / max(rmean, 0.05)
                bump = 0.0025 * (1.0 - abs(u - 0.5) * 2.0)
                verts.append(surf.point(theta, z, base_offset + 0.0045 + bump))
        faces = []
        for j in range(4):
            for i in range(2):
                a = j * 3 + i
                faces.append((a, a + 1, a + 4, a + 3))
        pleat_obj = mesh_from_pydata("PocketPleat", verts, faces, smooth=True)
        recalc_normals(pleat_obj)
        add_solidify(pleat_obj, 0.0022, offset=1.0)
        ctx.add(pleat_obj, zone)

    if button:
        zb = z_center + height * 0.5 - flap_height * 0.55
        p = surf.point(theta_c, zb, base_offset + 0.0105)
        n = surf.normal(theta_c, zb)
        add_button(ctx, "PocketButton", p, n, radius=0.0088, height=0.0038, zone=button_zone)


def add_placket(ctx: BuildContext, surf: TunicSurface, zone: str, z0: float, z1: float, width: float, button_count: int, button_zone: str = "gear_brass", row_z_top: Optional[float] = None, thickness: float = 0.003) -> None:
    nv = 14
    nu = 3
    verts: List[Vector] = []
    for j in range(nv):
        v = j / (nv - 1)
        z = lerp(z0, z1, v)
        cx, cy, rx, ry = surf.base(z)
        for i in range(nu):
            u = i / (nu - 1)
            # offset the placket to one side slightly for a realistic overlap
            theta = math.radians(2.5) + (u - 0.5) * width / max(0.5 * (rx + ry), 0.05)
            verts.append(surf.point(theta, z, 0.0026))
    faces = []
    for j in range(nv - 1):
        for i in range(nu - 1):
            a = j * nu + i
            faces.append((a, a + 1, a + nu + 1, a + nu))
    obj = mesh_from_pydata("FrontPlacket", verts, faces, smooth=True)
    recalc_normals(obj)
    add_solidify(obj, thickness, offset=1.0)
    ctx.add(obj, zone)
    top = row_z_top if row_z_top is not None else z1 - 0.04
    for k in range(button_count):
        t = k / max(1, button_count - 1)
        z = lerp(z0 + 0.06, top, t)
        theta = math.radians(2.5)
        p = surf.point(theta, z, 0.0064)
        n = surf.normal(theta, z)
        add_button(ctx, "FrontButton", p, n, radius=0.0102, height=0.0048, zone=button_zone)


def add_shoulder_strap(ctx: BuildContext, surf: TunicSurface, side: int, zone: str, thickness: float = 0.003, width: float = 0.042) -> None:
    """Epaulette / shoulder strap running from collar to sleeve head over the shoulder."""
    from mathutils.bvhtree import BVHTree

    tun = ctx.tunic_obj
    bvh = None
    if tun is not None:
        tv = [v.co.copy() for v in tun.data.vertices]
        tf = [tuple(p.vertices) for p in tun.data.polygons]
        bvh = BVHTree.FromPolygons(tv, tf)
    pts: List[Vector] = []
    normals: List[Vector] = []
    widths: List[float] = []
    n = 10
    cy = surf.base(1.4)[1]
    for i in range(n):
        t = i / (n - 1)
        x = side * lerp(0.072, 0.172, t)
        y = cy - 0.022 + 0.012 * t - 0.020 * math.sin(math.pi * t)
        z_hit = None
        if bvh is not None:
            loc, _nrm, _idx, _dist = bvh.ray_cast(Vector((x, y, 2.05)), Vector((0.0, 0.0, -1.0)))
            if loc is not None:
                z_hit = loc.z
        if z_hit is None:
            z_hit = lerp(1.462, 1.405, smoothstep(0.0, 1.0, t))
        p = Vector((x, y, z_hit + 0.0032))
        pts.append(p)
        normals.append(Vector((0.12 * side, -0.05, 1.0)).normalized())
        widths.append(width * (1.0 - 0.16 * t))
    obj = ribbon_mesh("ShoulderStrap", pts, widths, normals, thickness=thickness)
    ctx.add(obj, zone)
    # button at collar end
    p0 = pts[0]
    add_button(ctx, "ShoulderStrapButton", p0 + Vector((0.0, 0.0, 0.0032)), Vector((0.0, -0.3, 1.0)).normalized(), radius=0.0088, height=0.0035, zone=brass_zone(ctx))


def build_sleeves(ctx: BuildContext, zone: str, cuff_zone: Optional[str] = None, wrist_ease: float = 0.010, shoulder_ease: float = 0.014, segments: int = 14, stations: int = 12, thickness: float = 0.0035, cuff_band: bool = True, cuff_button: bool = True, cuff_len: float = 0.058) -> None:
    metrics = ctx.metrics
    for side in (-1, 1):
        arm = metrics.arms[side]
        shoulder: Vector = arm["shoulder"]  # type: ignore[assignment]
        elbow: Vector = arm["elbow"]  # type: ignore[assignment]
        wrist: Vector = arm["wrist"]  # type: ignore[assignment]
        radii_table: List[Tuple[float, float]] = arm["radii"]  # type: ignore[assignment]
        ctrl = [
            sample_arm_center(shoulder, elbow, wrist, -0.10),
            sample_arm_center(shoulder, elbow, wrist, 0.0),
            sample_arm_center(shoulder, elbow, wrist, 0.25),
            sample_arm_center(shoulder, elbow, wrist, 0.50),
            sample_arm_center(shoulder, elbow, wrist, 0.75),
            sample_arm_center(shoulder, elbow, wrist, 0.97),
        ]
        from common import catmull_rom

        path = sample_polyline(catmull_rom(ctrl, 8), stations - 1)

        def base_arm_radius(t: float) -> float:
            if radii_table:
                return piecewise(t, sorted(radii_table))
            return 0.056

        rings: List[List[Vector]] = []
        for si, p in enumerate(path):
            t = si / (stations - 1)
            if si == 0:
                tangent = path[1] - path[0]
            elif si == len(path) - 1:
                tangent = path[-1] - path[-2]
            else:
                tangent = path[si + 1] - path[si - 1]
            tangent.normalize()
            ref = Vector((0.0, 1.0, 0.0))
            if abs(tangent.dot(ref)) > 0.92:
                ref = Vector((0.0, 0.0, 1.0))
            side_axis = tangent.cross(ref).normalized()
            up_axis = side_axis.cross(tangent).normalized()
            ease = lerp(shoulder_ease, wrist_ease, smoothstep(0.0, 0.45, t))
            ease += 0.0040 * gauss(t, 0.32, 0.16)
            ease += 0.0048 * gauss(t, 0.88, 0.075)
            # natural adult male sleeve volume: thick wool over upper arm and forearm
            # muscle, tapering cleanly to a snug cuff (no thin rod at the elbow/wrist)
            bulk = 0.0042 * gauss(t, 0.24, 0.20) + 0.0052 * gauss(t, 0.72, 0.16) + 0.0030 * smoothstep(0.86, 0.98, t)
            shoulder_tuck = 0.74 + 0.26 * smoothstep(0.0, 0.18, t)
            r0 = (base_arm_radius(max(t, 0.03)) + ease + bulk) * shoulder_tuck
            ring: List[Vector] = []
            for i in range(segments):
                phi = 2.0 * math.pi * i / segments
                elbow = gauss(t, 0.52, 0.15)
                # sharper elbow compression bunching, forearm twists, upper-arm drape, cuff gathers
                crease = 0.0062 * (math.sin(phi * 3.0 + t * 24.0 + 0.4) + 0.45 * math.sin(phi * 5.0 - t * 33.0)) * elbow
                crease += 0.0044 * math.sin(phi * 2.0 - t * 38.0 + 0.5) * smoothstep(0.58, 0.96, t)
                crease += 0.0034 * math.sin(phi * 4.0 + t * 15.0 + 0.8) * gauss(t, 0.17, 0.13)
                crease += 0.0024 * math.sin(phi * 6.0 + t * 9.0 + 1.7) * gauss(t, 0.30, 0.18)
                crease += 0.0046 * math.sin(phi * 7.0 + 0.6 + (0.9 if side > 0 else 0.0)) * gauss(t, 0.905, 0.060)
                # axial compression rings at the elbow bend and above the cuff
                axial = gauss(t, 0.52, 0.085) + 0.75 * gauss(t, 0.865, 0.070)
                crease += 0.0024 * math.sin(t * 92.0 + math.sin(phi * 2.0) * 1.4 + 0.35) * axial
                crease += 0.0016 * math.sin(phi * 5.0 - t * 61.0 + 1.1) * gauss(t, 0.80, 0.10)
                rr = max(0.020, r0 + crease)
                dirv = side_axis * math.cos(phi) + up_axis * (math.sin(phi) * 1.035)
                ring.append(p + dirv * rr)
            rings.append(ring)
        obj = loft_object("Sleeve", rings, smooth=True, cap_start=True, cap_end=False)
        add_solidify(obj, thickness, offset=-1.0)
        recalc_normals(obj)
        ctx.add(obj, zone)

        if cuff_band:
            cuff_zone_name = cuff_zone or zone
            cuff_rings: List[List[Vector]] = []
            wdir = (path[-1] - path[-4]).normalized()
            p_end = path[-1]
            r_wrist_skin = base_arm_radius(0.985) + 0.0015
            # snug rolled cuff profile: (proximal offset s, radius offset over wrist skin); negative s overhangs wrist
            profile = [
                (-0.0200, 0.0036),
                (-0.0110, 0.0054),
                (-0.0035, 0.0092),
                (0.0040, 0.0100),
                (cuff_len * 0.55, 0.0114),
                (cuff_len, 0.0136),
            ]
            for cj, (s_off, r_off) in enumerate(profile):
                centre = p_end - wdir * s_off
                tangent = wdir
                ref = Vector((0.0, 1.0, 0.0))
                if abs(tangent.dot(ref)) > 0.92:
                    ref = Vector((0.0, 0.0, 1.0))
                side_axis = tangent.cross(ref).normalized()
                up_axis = side_axis.cross(tangent).normalized()
                r_c = r_wrist_skin + r_off
                ring = []
                for i in range(segments):
                    phi = 2.0 * math.pi * i / segments
                    # seated creases on the cuff + slight roll irregularity
                    fold = 0.0009 * math.sin(phi * 4.0 + cj * 0.9 + (0.5 if side > 0 else 1.7))
                    fold += 0.0007 * math.sin(phi * 7.0 + cj * 1.7)
                    fold += 0.0006 * math.sin(phi * 2.0 - cj * 1.1)
                    rr = r_c + fold
                    dirv = side_axis * math.cos(phi) + up_axis * (math.sin(phi) * 1.03)
                    ring.append(centre + dirv * rr)
                cuff_rings.append(ring)
            cuff_obj = loft_object("SleeveCuff", cuff_rings, smooth=True, cap_start=False, cap_end=False)
            add_solidify(cuff_obj, 0.0028, offset=-1.0)
            recalc_normals(cuff_obj)
            ctx.add(cuff_obj, cuff_zone_name)
            # cuff strap / keeper tab over the button side
            tab_rings: List[List[Vector]] = []
            ref = Vector((0.0, 1.0, 0.0))
            side_axis = wdir.cross(ref).normalized()
            up_axis = side_axis.cross(wdir).normalized()
            bdir = (side_axis * (0.7 * side) + up_axis * 0.5).normalized()
            zero = Vector((0.0, 0.0, 0.0))
            ang_c = math.atan2((bdir.dot(up_axis)) / 1.03, bdir.dot(side_axis))
            for s_off, rad_off in ((cuff_len * 0.30, 0.0128), (cuff_len * 0.66, 0.0138), (cuff_len * 0.92, 0.0148)):
                centre = p_end - wdir * s_off
                ring = []
                for k in range(5):
                    phi = ang_c + (-0.24 + 0.12 * k)
                    rr = r_wrist_skin + rad_off
                    dirv = side_axis * math.cos(phi) + up_axis * (math.sin(phi) * 1.03)
                    ring.append(centre + dirv * rr)
                tab_rings.append(ring)
            # build a two-sided strip (two rings along width edge) via ribbon-like quad grid
            tab_verts: List[Vector] = []
            for s_idx, ring in enumerate(tab_rings):
                for k in range(5):
                    tab_verts.append(ring[k])
            tab_faces: List[Tuple[int, ...]] = []
            for s_idx in range(len(tab_rings) - 1):
                for k in range(4):
                    a = s_idx * 5 + k
                    tab_faces.append((a, a + 1, a + 5 + 1, a + 5))
            tab = mesh_from_pydata("CuffStrap", tab_verts, tab_faces, smooth=True)
            recalc_normals(tab)
            add_solidify(tab, 0.0016, offset=1.0)
            recalc_normals(tab)
            ctx.add(tab, cuff_zone_name)
            if cuff_button:
                bp = p_end - wdir * (cuff_len * 0.5) + bdir * (r_wrist_skin + 0.0142)
                add_button(ctx, "CuffButton", bp, bdir, radius=0.0068, height=0.0032, zone=brass_zone(ctx), segments=8)


def build_breeches(ctx: BuildContext, zone: str, hem_z: float, waist_z: float = 0.98, segments: int = 14, rings: int = 12, blouse_amp: float = 0.012, thickness: float = 0.0035) -> None:
    metrics = ctx.metrics
    for side in (-1, 1):
        ring_list: List[List[Vector]] = []
        for j in range(rings):
            t = j / (rings - 1)
            z = lerp(hem_z, waist_z, t)
            z_prof = min(z, 0.80)
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z_prof)
            if z > 0.80:
                th = smoothstep(0.80, 0.99, z)
                cx = lerp(cx, side * 0.052, th)
                cy = lerp(cy, -0.045, th)
                rx_b = lerp(rx_b, 0.060, th)
                ry_b = lerp(ry_b, 0.078, th)
            ease = 0.012
            ease += 0.006 * gauss(z, 0.56, 0.075)
            ease += 0.0045 * smoothstep(0.52, hem_z, z)
            ease = max(ease, 0.004)
            rx = rx_b + ease
            ry = ry_b + ease
            inner_limit = 0.004
            if side > 0:
                cx = max(cx, rx + inner_limit)
            else:
                cx = min(cx, -(rx + inner_limit))
            ring: List[Vector] = []
            for i in range(segments):
                theta = 2.0 * math.pi * i / segments
                sx = math.sin(theta)
                sy = -math.cos(theta)
                back_w = 0.5 + 0.5 * math.cos(theta)
                fold = 0.0044 * math.sin(theta * 3.0 + z * 56.0 + (0.7 if side > 0 else 2.2)) * gauss(z, 0.55, 0.075)
                fold += 0.0028 * math.sin(theta * 5.0 - z * 32.0 + 0.4) * smoothstep(0.58, 0.86, z)
                fold += 0.0022 * math.sin(theta * 4.0 + z * 40.0 + 0.4) * gauss(z, 0.71, 0.11)
                fold += 0.0044 * math.sin(z * 105.0 + theta * 1.5) * gauss(z, 0.535, 0.045) * (0.4 + 0.6 * back_w)
                # gathered hem where the breeches blouse over the puttees/jackboots
                fold += 0.0034 * math.sin(theta * 8.0 + (0.5 if side > 0 else 1.9)) * gauss(z, hem_z + 0.036, 0.032)
                # hip/seat tension folds
                fold += 0.0022 * math.sin(theta * 2.0 + z * 66.0) * smoothstep(0.72, 0.82, z)
                rr_x = rx + fold
                rr_y = ry + fold
                ring.append(Vector((cx + rr_x * sx, cy + rr_y * sy, z)))
            ring_list.append(ring)
        obj = loft_object("BreechesLeg", ring_list, smooth=True, cap_start=False, cap_end=True)
        add_solidify(obj, thickness, offset=-1.0)
        recalc_normals(obj)
        ctx.add(obj, zone)


def build_puttees(ctx: BuildContext, zone: str, z0: float, z1: float, segments: int = 9, rings: int = 13, paste_amp: float = 0.0044, thickness: float = 0.0026, ease: float = 0.0082) -> None:
    """Snug spiral-wrapped wool puttees with overlapping wrap edges and a tied tape."""
    metrics = ctx.metrics
    pitch = (z1 - z0) / 5.0
    for side in (-1, 1):
        ring_list: List[List[Vector]] = []
        for j in range(rings):
            t = j / (rings - 1)
            z = lerp(z0, z1, t)
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
            calf = 0.0015 * gauss(z, 0.34, 0.09)
            rx = rx_b + ease + calf
            ry = ry_b + ease + calf
            ring: List[Vector] = []
            for i in range(segments):
                theta = 2.0 * math.pi * i / segments
                phase = (z - z0) / pitch + theta / (2.0 * math.pi)
                frac = phase - math.floor(phase)
                # overlapping strip: abrupt outer edge with a tuck-under step at the end
                ridge = smoothstep(0.0, 0.14, frac) * (1.0 - 0.66 * smoothstep(0.80, 1.0, frac))
                rr_add = paste_amp * (ridge - 0.45)
                rr_add += 0.0010 * gauss(frac, 0.025, 0.045)
                rr_add += 0.0006 * math.sin(frac * 2.0 * math.pi)
                sx = math.sin(theta)
                sy = -math.cos(theta)
                ring.append(Vector((cx + (rx + rr_add) * sx, cy + (ry + rr_add) * sy, z)))
            ring_list.append(ring)
        obj = loft_object("Puttee", ring_list, smooth=True, cap_start=False, cap_end=True)
        add_solidify(obj, thickness, offset=-1.0)
        recalc_normals(obj)
        ctx.add(obj, zone)
        # narrow top tape/hem band tucked under the breeches blouse
        band_rings: List[List[Vector]] = []
        for bj in range(3):
            z = z1 + 0.002 - 0.016 * (1.0 - bj / 2.0)
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
            ring = []
            for i in range(segments):
                theta = 2.0 * math.pi * i / segments
                rr = 0.0020
                ring.append(Vector((cx + (rx_b + ease + 0.0032 + rr) * math.sin(theta), cy + (ry_b + ease + 0.0032 + rr) * (-math.cos(theta)), z)))
            band_rings.append(ring)
        band = loft_object("PutteeTopBand", band_rings, smooth=True)
        add_solidify(band, 0.0020, offset=-1.0)
        recalc_normals(band)
        ctx.add(band, zone)
        # tie tape wrapped diagonally below the top band, with an outer knot and two short hanging ends
        tie_rings: List[List[Vector]] = []
        for tj in range(3):
            tt = tj / 2.0
            z = z1 - 0.020 - 0.016 * tt
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
            ring = []
            for i in range(segments):
                theta = 2.0 * math.pi * i / segments
                # diagonal tape: thickness only inside a narrow spiral band
                phase = ((z - z0) / pitch + theta / (2.0 * math.pi)) * 1.0
                frac = phase - math.floor(phase)
                rr = 0.0026 + 0.0030 * smoothstep(0.02, 0.12, frac) * (1.0 - smoothstep(0.22, 0.55, frac))
                ring.append(Vector((cx + (rx_b + ease + rr) * math.sin(theta), cy + (ry_b + ease + rr) * (-math.cos(theta)), z)))
            tie_rings.append(ring)
        tie = loft_object("PutteeTie", tie_rings, smooth=True)
        add_solidify(tie, 0.0018, offset=-1.0)
        recalc_normals(tie)
        ctx.add(tie, zone)
        theta_out = side * math.pi * 0.5
        zk = z1 - 0.026
        cx, cy, rx_b, ry_b = metrics.leg_at(side, zk)
        kx = cx + (rx_b + ease + 0.0056) * math.sin(theta_out)
        ky = cy - (ry_b + ease + 0.0056) * math.cos(theta_out)
        kdir = Vector((math.sin(theta_out), -math.cos(theta_out), 0.0)).normalized()
        kmat = frame_matrix(Vector((kx, ky, zk)) + kdir * 0.004, kdir, Vector((0.0, 0.0, 1.0)))
        knot = box_object("PutteeKnot", (0.016, 0.009, 0.013), matrix=kmat, bevel=0.003, segments=1, smooth=True)
        ctx.add(knot, zone)
        # short tucked tie tab lying against the wrap (no stiff hanging fins)
        p0 = Vector((kx, ky, zk - 0.004)) + kdir * 0.004
        pts = [p0 - Vector((0.0, 0.0, 0.006)) + kdir * (0.0008 * i) for i in range(4)]
        pts = [p + Vector((0.0, 0.0, -0.008 * i)) for i, p in enumerate(pts)]
        tail = ribbon_mesh("PutteeTieEnd", pts, [0.0085, 0.0080, 0.0068, 0.0045], [kdir] * len(pts), thickness=0.0014)
        ctx.add(tail, zone)


def extract_foot_shell(ctx: BuildContext, name: str, side: int, max_z: float = 0.16, offset: float = 0.010, sole_top: float = 0.030, offset_top: Optional[float] = None, smooth_iters: int = 2, decimate_target: int = 1100, crease_amp: float = 0.0, crease_z: Tuple[float, float] = (0.04, 0.10), crease_y_max: float = 1.0, crease_seed: float = 0.0) -> bpy.types.Object:
    """Copy the continuous body foot/ankle/lower-leg surface for one side as a boot upper.

    Keeping the leg section continuous through the ankle avoids separate foot/shaft
    meshes that intersect or leave notches; the upper cut edge is always hidden under
    puttees or breeches. Optional crease_amp sculpts vamp/ankle compression folds.
    """
    body = ctx.bodymesh
    leg_prefixes = ("thigh_", "calf_", "foot_", "ball_")
    leg_groups = {body.vertex_groups[n].index for n in body.vertex_groups.keys() if n.startswith(leg_prefixes)}
    me = body.data
    body_vg = body.vertex_groups.get("body")
    body_idx = body_vg.index if body_vg is not None else -1
    verts_ok: Dict[int, float] = {}
    for v in me.vertices:
        if v.co.x * side <= 0.0 or v.co.z > max_z:
            continue
        if body_idx >= 0 and not any(ge.group == body_idx and ge.weight > 0.5 for ge in v.groups):
            continue
        wsum = sum(ge.weight for ge in v.groups if ge.group in leg_groups)
        if wsum > 0.30:
            verts_ok[v.index] = wsum
    faces = []
    used = set()
    for p in me.polygons:
        if all(vi in verts_ok for vi in p.vertices):
            faces.append(tuple(p.vertices))
            used.update(p.vertices)
    if not faces:
        return mesh_from_pydata(name, [], [], smooth=True)
    remap = {old: new for new, old in enumerate(sorted(used))}
    new_verts = [body.data.vertices[i].co.copy() for i in sorted(used)]
    new_faces = [tuple(remap[i] for i in f) for f in faces]
    obj = mesh_from_pydata(name, new_verts, new_faces, smooth=True)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for _ in range(max(0, smooth_iters)):
        bmesh.ops.smooth_vert(bm, verts=list(bm.verts), factor=0.38, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    top_off = offset if offset_top is None else offset_top
    normals = [v.normal.copy() for v in obj.data.vertices]
    for v, n in zip(obj.data.vertices, normals):
        if n.length > 1e-6:
            if offset_top is not None:
                t = smoothstep(0.075, max(max_z - 0.012, 0.085), v.co.z)
                off = lerp(offset, top_off, t)
            else:
                off = offset
            v.co += n * off
        if v.co.z < sole_top - 0.0025:
            v.co.z = sole_top - 0.0025
    obj.data.update()
    if crease_amp > 0.0:
        z_lo, z_hi = crease_z
        for v in obj.data.vertices:
            if z_lo - 0.02 < v.co.z < z_hi + 0.02 and v.co.y <= crease_y_max:
                zn = clamp((v.co.z - z_lo) / max(z_hi - z_lo, 1e-4), 0.0, 1.0)
                env = math.sin(math.pi * zn) ** 0.75
                wave = math.sin(zn * math.pi * 3.2 + 9.0 * v.co.y + crease_seed) + 0.4 * math.sin(zn * math.pi * 6.0 - 5.0 * v.co.y + crease_seed * 1.7)
                v.co += v.normal * (crease_amp * env * wave * 0.72)
        obj.data.update()
    recalc_normals(obj)
    obj.data.calc_loop_triangles()
    cur = len(obj.data.loop_triangles)
    if cur > decimate_target:
        dec = obj.modifiers.new("DecimateShell", "DECIMATE")
        dec.ratio = decimate_target / cur
        dec.use_collapse_triangulate = True
        set_active(obj)
        bpy.ops.object.modifier_apply(modifier=dec.name)
    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm2, verts=list(bm2.verts), dist=1e-5)
    bmesh.ops.recalc_face_normals(bm2, faces=list(bm2.faces))
    bm2.to_mesh(obj.data)
    bm2.free()
    obj.data.update()
    return obj


def build_boot_sole(ctx: BuildContext, shell: bpy.types.Object, name_prefix: str, zone: str, sole_bottom: float = 0.012, sole_top: float = 0.034, heel_bottom: float = 0.0, heel_len: float = 0.082) -> bpy.types.Object:
    from common import convex_hull_2d, extrude_polygon_object

    pts = [(v.co.x, v.co.y) for v in shell.data.vertices if v.co.z < sole_top + 0.03]
    hull = convex_hull_2d(pts)
    cx = sum(p[0] for p in hull) / len(hull)
    cy = sum(p[1] for p in hull) / len(hull)
    expanded = []
    for x, y in hull:
        dx, dy = x - cx, y - cy
        d = math.hypot(dx, dy) or 1.0
        expanded.append((x + dx / d * 0.006, y + dy / d * 0.006))
    sole = extrude_polygon_object(name_prefix + "Sole", expanded, sole_bottom, sole_top, smooth=False)
    add_bevel(sole, 0.0035, segments=1, angle_limit=math.radians(55))
    recalc_normals(sole)
    ctx.add(sole, zone)

    # heel block under the rear of the foot
    y_max = max(p[1] for p in expanded)
    heel_pts = [(x, y) for x, y in expanded if y > y_max - heel_len]
    if len(heel_pts) >= 3:
        hx = sum(p[0] for p in heel_pts) / len(heel_pts)
        hy = y_max - heel_len * 0.48
        heel_poly = []
        for x, y in hull:
            if y > y_max - heel_len * 0.92:
                dx, dy = x - cx, y - cy
                d = math.hypot(dx, dy) or 1.0
                heel_poly.append((x + dx / d * 0.004, y + dy / d * 0.004))
        if len(heel_poly) >= 3:
            heel = extrude_polygon_object(name_prefix + "Heel", heel_poly, heel_bottom, sole_bottom + 0.006, smooth=False)
            add_bevel(heel, 0.0025, segments=1, angle_limit=math.radians(55))
            recalc_normals(heel)
            ctx.add(heel, zone)
    return sole


def _torus_object(name: str, center: Vector, normal: Vector, major_r: float, minor_r: float, seg_major: int = 6, seg_minor: int = 3) -> bpy.types.Object:
    n = normal.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(n.z) < 0.92 else Vector((1.0, 0.0, 0.0))
    u = n.cross(ref).normalized()
    v = n.cross(u).normalized()
    verts: List[Vector] = []
    faces: List[Tuple[int, ...]] = []
    for i in range(seg_major):
        a = 2.0 * math.pi * i / seg_major
        radial = u * math.cos(a) + v * math.sin(a)
        for j in range(seg_minor):
            b = 2.0 * math.pi * j / seg_minor
            verts.append(center + radial * (major_r + minor_r * math.cos(b)) + n * (minor_r * math.sin(b)))
    for i in range(seg_major):
        i1 = (i + 1) % seg_major
        for j in range(seg_minor):
            j1 = (j + 1) % seg_minor
            faces.append((i * seg_minor + j, i1 * seg_minor + j, i1 * seg_minor + j1, i * seg_minor + j1))
    obj = mesh_from_pydata(name, verts, faces, smooth=True)
    recalc_normals(obj)
    return obj


def _tube_ring(name: str, p0: Vector, p1: Vector, r_outer: float, r_inner: float, segs: int = 10) -> bpy.types.Object:
    axis = (p1 - p0).normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(axis.z) < 0.92 else Vector((1.0, 0.0, 0.0))
    u = axis.cross(ref).normalized()
    v = axis.cross(u).normalized()
    rings: List[List[Vector]] = []
    for base, r in ((p0, r_inner), (p0, r_outer), (p1, r_outer), (p1, r_inner)):
        rings.append([base + (u * math.cos(2.0 * math.pi * i / segs) + v * math.sin(2.0 * math.pi * i / segs)) * r for i in range(segs)])
    verts: List[Vector] = [pt for ring in rings for pt in ring]
    faces: List[Tuple[int, ...]] = []
    for j in range(4):
        j1 = (j + 1) % 4
        for i in range(segs):
            i1 = (i + 1) % segs
            faces.append((j * segs + i, j * segs + i1, j1 * segs + i1, j1 * segs + i))
    obj = mesh_from_pydata(name, verts, faces, smooth=True)
    recalc_normals(obj)
    return obj


def build_boot_laces(ctx: BuildContext, shell: bpy.types.Object, side: int, zone: str, ground_z: float, eyelet_zone: Optional[str] = None) -> None:
    """Crossed laces through 4 pairs of brass eyelets on a raised leather tongue."""
    from mathutils.bvhtree import BVHTree

    verts = [v.co.copy() for v in shell.data.vertices]
    polys = [tuple(p.vertices) for p in shell.data.polygons]
    bvh = BVHTree.FromPolygons(verts, polys)

    def hit(x: float, y: float):
        loc, nrm, _idx, _dist = bvh.ray_cast(Vector((x, y, 0.45)), Vector((0.0, 0.0, -1.0)))
        if loc is None:
            return None, None
        return loc, nrm.normalized()

    # centre of the foot at the instep from the shell top band
    cx0 = side * 0.180
    band_pts = [v.co.copy() for v in shell.data.vertices if v.co.z > ground_z + 0.034 and -0.150 < v.co.y < -0.075 and abs(v.co.x - cx0) < 0.060]
    if len(band_pts) < 8:
        return
    cx_mean = sum(p.x for p in band_pts) / len(band_pts)
    # find the instep ridge x for each row
    rows = [-0.088, -0.106, -0.124, -0.142]
    centres = []
    for y in rows:
        best_x = cx_mean
        best_z = -1.0
        for xi in range(11):
            x = cx_mean - 0.032 + 0.0064 * xi
            loc, _n = hit(x, y)
            if loc is not None and loc.z > best_z:
                best_z = loc.z
                best_x = x
        centres.append((best_x, y, best_z))

    # leather tongue following the instep ridge
    tongue_rows = [(c[0], c[1]) for c in centres]
    t_ys = [-0.078, -0.090, -0.104, -0.118, -0.132, -0.146, -0.156]
    prev_x = centres[0][0]
    tongue_verts: List[Vector] = []
    nu = 3
    for y in t_ys:
        # follow ridge x smoothly
        bx, _by, _bz = min(centres, key=lambda c: abs(c[1] - y))
        x_ridge = bx
        row: List[Vector] = []
        for iu in range(nu):
            x = x_ridge + (iu - 1) * 0.011
            loc, nrm = hit(x, y)
            if loc is None:
                loc, nrm = hit(x_ridge, y)
            if loc is None:
                row.append(Vector((x, y, ground_z + 0.05)))
            else:
                row.append(loc + nrm * 0.0012)
        tongue_verts.extend(row)
    tf: List[Tuple[int, ...]] = []
    for j in range(len(t_ys) - 1):
        for i in range(nu - 1):
            a = j * nu + i
            tf.append((a, a + 1, a + nu + 1, a + nu))
    tongue = mesh_from_pydata("BootTongue", tongue_verts, tf, smooth=True)
    recalc_normals(tongue)
    add_solidify(tongue, 0.0014, offset=1.0)
    ctx.add(tongue, zone)

    # eyelets either side of the tongue
    eyelets = {}
    for ri, (bx, y, bz) in enumerate(centres):
        for sgn in (-1, 1):
            x = bx + sgn * 0.0165
            loc, nrm = hit(x, y)
            if loc is None:
                continue
            p = loc + nrm * 0.0012
            eyelets[(ri, sgn)] = p
            if eyelet_zone is not None and eyelet_zone in ctx.zones:
                ring = _torus_object("BootEyelet", p + nrm * 0.0008, nrm, 0.0046, 0.0017, seg_major=6, seg_minor=2)
                ctx.add(ring, eyelet_zone)

    # crossed laces: X pairs between rows + bottom/top bars
    def lace(p0: Vector, p1: Vector, name: str = "BootLace") -> None:
        mid = (p0 + p1) * 0.5
        loc, nrm = hit(mid.x, mid.y)
        if loc is not None and nrm is not None:
            arch = loc + nrm * 0.0042
        else:
            arch = mid + Vector((0.0, 0.0, 0.006))
        lifted0 = p0 + Vector((0.0, 0.0, 0.0018))
        lifted1 = p1 + Vector((0.0, 0.0, 0.0018))
        seg = cylinder_object(name, lifted0, lifted1, 0.00165, 0.00165, segments=5, caps=True, smooth=True)
        ctx.add(seg, zone)

    for ri in range(len(rows)):
        pl = eyelets.get((ri, -1))
        pr = eyelets.get((ri, 1))
        if pl is not None and pr is not None:
            up_l = pl + Vector((0.0, 0.0, 0.0012))
            up_r = pr + Vector((0.0, 0.0, 0.0012))
            if ri in (0, len(rows) - 1):
                lace(up_l, up_r, "BootLace")
            if ri < len(rows) - 1:
                l0 = eyelets.get((ri, -1))
                r0 = eyelets.get((ri, 1))
                l1 = eyelets.get((ri + 1, -1))
                r1 = eyelets.get((ri + 1, 1))
                if l0 is not None and r1 is not None:
                    lace(l0 + Vector((0.0, 0.0, 0.0012)), r1 + Vector((0.0, 0.0, 0.0012)))
                if r0 is not None and l1 is not None:
                    lace(r0 + Vector((0.0, 0.0, 0.0012)), l1 + Vector((0.0, 0.0, 0.0012)))


def build_boot_heel_iron(ctx: BuildContext, shell: bpy.types.Object, side: int, zone: str, ground_z: float) -> None:
    """Curved steel heel plate wrapped snugly around the rear sole edge."""
    pts_all = [v.co.copy() for v in shell.data.vertices if v.co.z < 0.070 and v.co.x * side > 0.0]
    if len(pts_all) < 12:
        return
    y_max = max(p.y for p in pts_all)
    rear = [p for p in pts_all if p.y > y_max - 0.032]
    cx = sum(p.x for p in rear) / len(rear)
    # fit an arc to the rear heel cross-section
    rx = max(0.028, 0.5 * (max(p.x for p in rear) - min(p.x for p in rear)) + 0.004)
    cy = y_max - 0.028
    ry = 0.028
    pts = []
    ns = []
    z0 = ground_z + 0.003
    for i in range(9):
        a = math.radians(-68.0 + 136.0 * i / 8.0)
        dx = math.sin(a)
        dy = math.cos(a)
        pts.append(Vector((cx + dx * rx, cy + dy * ry, z0 + 0.0025 * abs(dx))))
        ns.append(Vector((dx / rx, dy / ry, 0.18)).normalized())
    iron = ribbon_mesh("BootHeelIron", pts, [0.009] * len(pts), ns, thickness=0.0022)
    ctx.add(iron, zone)


def build_ankle_boot(ctx: BuildContext, side: int, leather_zone: str, sole_zone: str = "gear_leather_black", lace_zone: Optional[str] = None, shaft_top: float = 0.165, ground_z: float = 0.0, sole_top: float = 0.030, eyelet_zone: Optional[str] = "gear_brass", decimate_target: int = 800) -> None:
    # continuous foot/ankle upper with vamp crease folds; the top edge sits inside the puttees
    shell = extract_foot_shell(ctx, f"BootUpper_{'L' if side>0 else 'R'}", side, max_z=shaft_top, offset=0.011, sole_top=sole_top, offset_top=0.0045, smooth_iters=2, decimate_target=decimate_target, crease_amp=0.0022, crease_z=(0.036, 0.090), crease_y_max=-0.055, crease_seed=1.3 if side > 0 else 2.6)
    ctx.add(shell, leather_zone)
    build_boot_sole(ctx, shell, f"Boot_{'L' if side>0 else 'R'}_", sole_zone, sole_bottom=ground_z + 0.014, sole_top=sole_top, heel_bottom=ground_z, heel_len=0.078)
    build_boot_heel_iron(ctx, shell, side, "gear_steel" if "gear_steel" in ctx.zones else sole_zone, ground_z)
    build_boot_laces(ctx, shell, side, lace_zone or leather_zone, ground_z, eyelet_zone=eyelet_zone)


def build_jackboot(ctx: BuildContext, side: int, leather_zone: str, sole_zone: str = "gear_leather_black", shaft_top: float = 0.468, ground_z: float = 0.0, sole_top: float = 0.032, decimate_target: int = 1700) -> None:
    # tall continuous foot-to-calf leather upper with ankle crease folds; top edge sits inside the breeches blouse
    shell = extract_foot_shell(ctx, f"JackbootUpper_{'L' if side>0 else 'R'}", side, max_z=shaft_top, offset=0.010, sole_top=sole_top, offset_top=0.0060, smooth_iters=2, decimate_target=decimate_target, crease_amp=0.0026, crease_z=(0.040, 0.155), crease_y_max=1.0, crease_seed=0.8 if side > 0 else 2.1)
    ctx.add(shell, leather_zone)
    build_boot_sole(ctx, shell, f"Jackboot_{'L' if side>0 else 'R'}_", sole_zone, sole_bottom=ground_z + 0.014, sole_top=sole_top, heel_bottom=ground_z, heel_len=0.086)
    build_boot_heel_iron(ctx, shell, side, "ger_metal_steel" if "ger_metal_steel" in ctx.zones else sole_zone, ground_z)
    # rear shaft seam ridge from heel to the hidden top
    pts = []
    ns = []
    for i in range(7):
        z = lerp(ground_z + 0.085, shaft_top - 0.02, i / 6.0)
        cand = [v.co for v in shell.data.vertices if abs(v.co.z - z) < 0.022 and v.co.x * side > 0.0]
        if not cand:
            continue
        back = max(cand, key=lambda p: p.y)
        pts.append(Vector((back.x - side * 0.004, back.y + 0.0012, z)))
        ns.append(Vector((0.0, 1.0, 0.0)))
    if len(pts) >= 4:
        seam = ribbon_mesh("JackbootBackSeam", pts, [0.007] * len(pts), ns, thickness=0.0016)
        ctx.add(seam, leather_zone)


# ---------------------------------------------------------------------------
# Helmets
# ---------------------------------------------------------------------------


def _helmet_rim(z_rim_fn, rx: float, ry: float, cy: float, z_top: float, z_bottom_fn, v_values: Sequence[float], rad_table: Sequence[float], segments: int, name: str) -> Tuple[bpy.types.Object, List[List[Vector]]]:
    rings: List[List[Vector]] = []
    for vi, v in enumerate(v_values):
        f = piecewise(v, list(zip(v_values, rad_table)))
        ring: List[Vector] = []
        for i in range(segments):
            theta = 2.0 * math.pi * i / segments
            zb = z_bottom_fn(theta)
            # superellipse-ish rim shape with slight front visor extension
            sx = math.sin(theta)
            sy = -math.cos(theta)
            # squared-off front visor region for the Stahlhelm / round for Brodie handled by caller rx/ry
            x = rx * f * sx
            y = cy + ry * f * sy
            z = lerp(z_top, zb, v ** 0.92)
            ring.append(Vector((x, y, z)))
        rings.append(ring)
    obj = loft_object(name, rings, smooth=True, cap_start=True, cap_end=False)
    return obj, rings


def _strap_buckle(ctx: BuildContext, zone: str, center: Vector, normal: Vector, tangent: Vector, width: float = 0.020, height: float = 0.016, bar: float = 0.0028, thickness: float = 0.0032, name: str = "StrapBuckle") -> None:
    """Small rectangular strap buckle frame with a centre prong, aligned to a strap."""
    n = normal.normalized()
    t = tangent.normalized()
    mat = frame_matrix(center + n * 0.0020, n, t)
    for sx, sz, sw, sh in (
        (0.0, height * 0.5 - bar * 0.5, width, bar),
        (0.0, -height * 0.5 + bar * 0.5, width, bar),
        (-width * 0.5 + bar * 0.5, 0.0, bar, height - bar * 2.0),
        (width * 0.5 - bar * 0.5, 0.0, bar, height - bar * 2.0),
        (0.0, 0.0, bar * 0.62, height - bar * 0.5),
    ):
        m = mat @ Matrix.Translation((sx, 0.0, sz))
        part = box_object(name, (sw, thickness, sh), matrix=m, bevel=0.0, segments=1, smooth=True)
        ctx.add(part, zone, weighting="rigid", bone="head")


def _orient_faces_outward(obj: bpy.types.Object, center: Vector, up_bias: float = 0.35) -> None:
    """Flip all faces of an open shell so their normals point away from `center`."""
    me = obj.data
    if not me.polygons:
        return
    score = 0.0
    for p in me.polygons:
        c = p.center
        ref = Vector((c.x - center.x, c.y - center.y, up_bias * (c.z - center.z + 0.05)))
        if ref.length < 1e-6:
            ref = Vector((0.0, 0.0, 1.0))
        score += p.normal.dot(ref.normalized()) * p.area
    if score < 0.0:
        me.flip_normals()
        me.update()


def build_brodie_helmet(ctx: BuildContext, zone: str, liner_zone: str, strap_zone: str, buckle_zone: str = "gear_brass", net_zone: str = "gear_canvas_strap", scrim_zone: str = "brit_webbing") -> bpy.types.Object:
    m = ctx.metrics
    head_c = m.head_center
    top = m.head_top
    cy = head_c.y + 0.002
    segs = 28
    bowl_rx, bowl_ry = 0.106, 0.117
    z_bowl_top = top + 0.018
    z_bowl_rim = top - 0.068
    bowl_h = z_bowl_top - z_bowl_rim

    def dent(theta: float, z: float) -> float:
        # shallow battle dents + slight rim wobble, deterministic
        d = 0.0
        for (t0, z0, amp, wt, wz) in (
            (0.9, top - 0.020, 0.0042, 0.55, 0.042),
            (2.6, top - 0.045, -0.0036, 0.48, 0.034),
            (4.5, top - 0.014, 0.0030, 0.62, 0.030),
            (5.7, z_bowl_rim + 0.010, -0.0026, 0.40, 0.030),
        ):
            dtheta = math.atan2(math.sin(theta - t0), math.cos(theta - t0))
            d += amp * math.exp(-0.5 * ((dtheta / wt) ** 2 + ((z - z0) / wz) ** 2))
        d += 0.0015 * math.sin(theta * 3.0 + 0.6)
        return d

    def bowl_point(theta: float, phi: float) -> Tuple[Vector, Vector]:
        r = math.sin(phi)
        z = z_bowl_rim + bowl_h * math.cos(phi)
        rad = Vector((math.sin(theta), -math.cos(theta), 0.0))
        dd = dent(theta, z)
        p = Vector((bowl_rx * r * rad.x, cy + bowl_ry * r * rad.y, z)) + rad * dd
        p.z += 0.35 * dd * math.cos(phi)
        return p, rad

    def brim_point(theta: float, t: float, z_off: float = 0.0) -> Tuple[Vector, Vector]:
        rx = lerp(bowl_rx, 0.158, t)
        ry = lerp(bowl_ry, 0.172, t)
        droop = 0.014 * (t ** 1.35) + 0.006 * t
        edge = 0.0035 * t * math.cos(theta * 2.0) + 0.0024 * math.sin(theta * 3.0 + 0.8) * (t ** 1.6)
        rad = Vector((math.sin(theta), -math.cos(theta), 0.0))
        dd = dent(theta, z_bowl_rim) * (1.0 - t)
        p = Vector((rx * rad.x, cy + ry * rad.y, z_bowl_rim - droop + edge + z_off)) + rad * dd
        return p, rad

    bowl_phi = [0.10, 0.42, 0.80, 1.15, 1.42, math.pi / 2]
    rings: List[List[Vector]] = [[bowl_point(2.0 * math.pi * i / segs, phi)[0] for i in range(segs)] for phi in bowl_phi]
    brim_steps = 4
    for k in range(1, brim_steps + 1):
        t = k / brim_steps
        rings.append([brim_point(2.0 * math.pi * i / segs, t)[0] for i in range(segs)])
    # rolled rim bead curled under the brim edge (slightly wavy from dents/wear)
    for lip, shrink in enumerate((0.0026, 0.0070)):
        ring = []
        for i in range(segs):
            theta = 2.0 * math.pi * i / segs
            rad = Vector((math.sin(theta), -math.cos(theta), 0.0))
            rx = 0.158 - shrink
            ry = 0.172 - shrink
            droop = 0.014 + 0.006 + 0.0026 * math.sin(theta * 3.0 + 0.8)
            dz = -0.0078 if lip == 0 else -0.0022
            ring.append(Vector((rx * rad.x, cy + ry * rad.y, z_bowl_rim - droop + dz)))
        rings.append(ring)
    obj = loft_object("BrodieHelmet", rings, smooth=True, cap_start=True, cap_end=False)
    add_solidify(obj, 0.0030, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone, weighting="rigid", bone="head")

    # leather liner band visible under the bowl (tucked inside the rim)
    liner_rings = []
    for j, (dz, shrink) in enumerate(((0.004, 0.007), (-0.010, 0.011), (-0.024, 0.017))):
        r_x = bowl_rx - shrink
        r_y = bowl_ry - shrink
        z = z_bowl_rim + dz
        liner_rings.append([Vector((r_x * math.sin(2.0 * math.pi * i / 24), cy - r_y * math.cos(2.0 * math.pi * i / 24), z)) for i in range(24)])
    liner = loft_object("BrodieLiner", liner_rings, smooth=True)
    add_solidify(liner, 0.0032, offset=-1.0)
    recalc_normals(liner)
    ctx.add(liner, liner_zone, weighting="rigid", bone="head")

    # --- scrim net draped over bowl and brim (thin hessian cords) ---
    if net_zone in ctx.zones:
        n_mer = 9
        for mi in range(n_mer):
            theta = 2.0 * math.pi * (mi + 0.5) / n_mer
            pts: List[Vector] = []
            ns: List[Vector] = []
            for phi in (0.42, 0.78, 1.12, 1.44):
                p, rad = bowl_point(theta, phi)
                pts.append(p + rad * 0.0026 + Vector((0.0, 0.0, 0.0016)))
                ns.append((rad + Vector((0.0, 0.0, 0.55))).normalized())
            for t in (0.30, 0.62, 0.92):
                p, rad = brim_point(theta, t)
                nrm = (Vector((0.0, 0.0, 1.0)) + rad * (0.25 + 0.55 * t)).normalized()
                pts.append(p + nrm * 0.0026)
                ns.append(nrm)
            cord = ribbon_mesh(f"BrodieNetMeridian{mi}", pts, [0.0030] * len(pts), ns, thickness=0.0)
            _orient_faces_outward(cord, Vector((0.0, cy, z_bowl_rim + 0.03)), up_bias=0.8)
            ctx.add(cord, net_zone, weighting="rigid", bone="head")
        n_ring_seg = 18
        for ri, phi in enumerate((0.72, 1.20)):
            pts = []
            ns = []
            for i in range(n_ring_seg + 1):
                theta = 2.0 * math.pi * i / n_ring_seg
                p, rad = bowl_point(theta, phi)
                pts.append(p + rad * 0.0028 + Vector((0.0, 0.0, 0.0018)))
                ns.append((rad + Vector((0.0, 0.0, 0.58))).normalized())
            ring = ribbon_mesh(f"BrodieNetRing{ri}", pts, [0.0028] * len(pts), ns, thickness=0.0)
            _orient_faces_outward(ring, Vector((0.0, cy, z_bowl_rim + 0.03)), up_bias=0.8)
            ctx.add(ring, net_zone, weighting="rigid", bone="head")
        pts = []
        ns = []
        t_b = 0.54
        for i in range(n_ring_seg + 1):
            theta = 2.0 * math.pi * i / n_ring_seg
            p, rad = brim_point(theta, t_b)
            nrm = (Vector((0.0, 0.0, 1.0)) + rad * (0.25 + 0.55 * t_b)).normalized()
            pts.append(p + nrm * 0.0027)
            ns.append(nrm)
        ring = ribbon_mesh("BrodieNetBrimRing", pts, [0.0029] * len(pts), ns, thickness=0.0)
        _orient_faces_outward(ring, Vector((0.0, cy, z_bowl_rim + 0.03)), up_bias=1.2)
        ctx.add(ring, net_zone, weighting="rigid", bone="head")

    # --- torn burlap scrim scraps tied over the net ---
    if scrim_zone in ctx.zones:
        scrim_specs = ((0.55, 0.86, 0.42, 0.30, 0.34), (2.85, 1.02, -0.34, 0.26, -0.22))
        for si, (th0, ph0, dth, dph, twist) in enumerate(scrim_specs):
            nu, nv = 5, 4
            verts: List[Vector] = []
            faces: List[Tuple[int, ...]] = []
            for iv in range(nv):
                v = iv / (nv - 1)
                for iu in range(nu):
                    u = iu / (nu - 1)
                    dth_j = dth * (u - 0.5) + 0.030 * math.sin(u * 9.0 + v * 5.0 + si) * (0.4 + 0.6 * abs(2.0 * u - 1.0))
                    dph_j = dph * (v - 0.5) + 0.026 * math.cos(v * 7.0 + u * 4.0 + si * 1.7) * abs(2.0 * v - 1.0)
                    theta = th0 + dth_j * math.cos(twist) - dph_j * math.sin(twist) * 1.6
                    phi = ph0 + dph_j * math.cos(twist) + dth_j * math.sin(twist) * 0.5
                    phi = clamp(phi, 0.40, math.pi * 0.5 - 0.035)
                    p, rad = bowl_point(theta, phi)
                    off = 0.0044 + 0.0026 * math.sin(math.pi * u) * math.sin(math.pi * v)
                    verts.append(p + rad * off + Vector((0.0, 0.0, 0.0040)))
            for iv in range(nv - 1):
                for iu in range(nu - 1):
                    a = iv * nu + iu
                    faces.append((a, a + 1, a + nu + 1, a + nu))
            patch = mesh_from_pydata(f"BrodieScrim{si}", verts, faces, smooth=True)
            recalc_normals(patch)
            _orient_faces_outward(patch, Vector((0.0, cy, z_bowl_rim + 0.02)), up_bias=0.8)
            add_solidify(patch, 0.0015, offset=1.0)
            ctx.add(patch, scrim_zone, weighting="rigid", bone="head")

    build_chinstrap(ctx, strap_zone, buckle_zone, top_z=z_bowl_rim - 0.006, half_w=bowl_rx - 0.004, cy=cy)
    return obj


def build_stahlhelm(ctx: BuildContext, zone: str, liner_zone: str, strap_zone: str, lug_zone: str, buckle_zone: str = "gear_steel") -> bpy.types.Object:
    m = ctx.metrics
    head_c = m.head_center
    top = m.head_top
    cy = head_c.y + 0.003
    eye_z = sum(p.z for p in m.eye_positions.values()) / max(1, len(m.eye_positions)) if m.eye_positions else top - 0.087
    segs = 36
    z_top = top + 0.016
    rx_rim, ry_rim = 0.112, 0.150

    def z_bottom(theta: float) -> float:
        c = math.cos(theta)
        z_front = eye_z + 0.030
        z_side = eye_z - 0.040
        z_back = eye_z - 0.075
        if c >= 0.0:
            t = smoothstep(0.0, 1.0, c)
            return lerp(z_side, z_front, t ** 0.95)
        t = smoothstep(0.0, 1.0, -c)
        return lerp(z_side, z_back, t ** 0.9)

    def dent(theta: float, v: float) -> float:
        d = 0.0
        for (t0, v0, amp, wt, wv) in (
            (0.70, 0.55, 0.0040, 0.42, 0.16),
            (2.90, 0.44, -0.0034, 0.50, 0.14),
            (4.90, 0.68, 0.0028, 0.38, 0.15),
            (5.90, 0.86, -0.0022, 0.35, 0.08),
        ):
            dtheta = math.atan2(math.sin(theta - t0), math.cos(theta - t0))
            d += amp * math.exp(-0.5 * ((dtheta / wt) ** 2 + ((v - v0) / wv) ** 2))
        d += 0.0013 * math.sin(theta * 4.0 + 0.9)
        return d

    def shell_point(theta: float, frac: float, v: float, rim_scale: float = 1.0, z_offset: float = 0.0, apply_dents: bool = True) -> Vector:
        sx = math.sin(theta)
        sy = -math.cos(theta)
        zb = z_bottom(theta)
        cp = max(0.0, math.cos(theta))
        cn = max(0.0, -math.cos(theta))
        px = rx_rim * frac * sx
        py = cy + ry_rim * frac * sy
        visor_w = smoothstep(0.55, 1.0, v)
        py -= 0.020 * visor_w * (cp ** 5)
        py += 0.012 * visor_w * (cn ** 2)
        z_extra = -0.007 * visor_w * (cp ** 4)
        zz = lerp(z_top, zb, v) + z_extra + z_offset
        if rim_scale != 1.0:
            px *= rim_scale
            py = cy + (py - cy) * rim_scale
        if apply_dents and frac > 0.35:
            dd = dent(theta, v) * smoothstep(0.35, 0.62, frac)
            px += sx * dd
            py += sy * dd
            zz += 0.30 * dd * max(0.0, 1.0 - v)
        return Vector((px, py, zz))

    # stepped M1916 rim: shell tapers slightly then flares out into the rolled/stamped edge
    v_values = [0.0, 0.035, 0.08, 0.14, 0.22, 0.31, 0.41, 0.51, 0.61, 0.71, 0.80, 0.88, 0.935, 0.958, 0.974, 0.988, 1.0]
    rad_table = [0.060, 0.24, 0.40, 0.54, 0.66, 0.76, 0.84, 0.90, 0.94, 0.955, 0.952, 0.946, 0.948, 0.962, 0.986, 1.006, 1.010]
    rings: List[List[Vector]] = []
    for vi, v in enumerate(v_values):
        f = rad_table[vi]
        rings.append([shell_point(2.0 * math.pi * i / segs, f, v) for i in range(segs)])
    # rolled-under rim + inner step lip
    rings.append([shell_point(2.0 * math.pi * i / segs, 1.0, 1.0, rim_scale=0.996, z_offset=-0.0075) for i in range(segs)])
    rings.append([shell_point(2.0 * math.pi * i / segs, 1.0, 1.0, rim_scale=0.972, z_offset=-0.0050) for i in range(segs)])
    obj = loft_object("Stahlhelm", rings, smooth=True, cap_start=True, cap_end=False)
    add_solidify(obj, 0.0028, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone, weighting="rigid", bone="head")

    # side ventilation lugs (M1916 pattern): hollow tube lug + dark vent recess + retaining bolt
    for side in (-1, 1):
        theta = side * math.radians(76.0)
        p = shell_point(theta, 0.950, 0.835, apply_dents=False)
        n = Vector((p.x / (rx_rim ** 2), (p.y - cy) / (ry_rim ** 2), 0.0)).normalized()
        lug = _tube_ring("StahlhelmLug", p - n * 0.003, p + n * 0.011, 0.0118, 0.0070, segs=10)
        ctx.add(lug, lug_zone, weighting="rigid", bone="head")
        recess = cylinder_object("StahlhelmLugVent", p + n * 0.004, p + n * 0.0104, 0.0062, 0.0062, segments=10, caps=True, smooth=False)
        ctx.add(recess, liner_zone, weighting="rigid", bone="head")
        bolt = cylinder_object("StahlhelmLugBolt", p + n * 0.0095, p + n * 0.0145, 0.0046, 0.0040, segments=6, caps=True, smooth=True)
        ctx.add(bolt, buckle_zone, weighting="rigid", bone="head")
        # small liner rivet where the chinstrap anchors above the temple
        theta_r = side * math.radians(62.0)
        pr = shell_point(theta_r, 0.940, 0.900, apply_dents=False)
        nr = Vector((pr.x / (rx_rim ** 2), (pr.y - cy) / (ry_rim ** 2), 0.0)).normalized()
        rivet = cylinder_object("StahlhelmLinerRivet", pr - nr * 0.001, pr + nr * 0.004, 0.0040, 0.0032, segments=6, caps=True, smooth=True)
        ctx.add(rivet, buckle_zone, weighting="rigid", bone="head")

    # inner leather liner band tucked below/inside the rim (not piping on top of the rim)
    liner_rings = []
    for j, (off, rscale) in enumerate(((-0.0040, 0.956), (-0.015, 0.946))):
        ring = []
        for i in range(28):
            theta = 2.0 * math.pi * i / 28
            p = shell_point(theta, 0.950, 1.0, rim_scale=rscale, z_offset=0.0, apply_dents=False)
            ring.append(Vector((p.x, p.y, z_bottom(theta) + off)))
        liner_rings.append(ring)
    liner = loft_object("StahlhelmLiner", liner_rings, smooth=True)
    add_solidify(liner, 0.0022, offset=-1.0)
    recalc_normals(liner)
    ctx.add(liner, liner_zone, weighting="rigid", bone="head")

    build_chinstrap(ctx, strap_zone, buckle_zone, top_z=z_bottom(math.pi * 0.5) - 0.012, half_w=rx_rim - 0.012, cy=cy)
    return obj


def build_chinstrap(ctx: BuildContext, strap_zone: str, buckle_zone: str, top_z: float, half_w: float, cy: float, back_y: float = 0.0) -> None:
    """Leather chinstrap following the jawline beneath the chin with frame buckle and keeper."""
    m = ctx.metrics
    eye_z = sum(p.z for p in m.eye_positions.values()) / max(1, len(m.eye_positions)) if m.eye_positions else m.head_top - 0.087
    chin_y = cy - 0.085
    chin_z = eye_z - 0.103
    body = ctx.bodymesh
    if body is not None:
        head_vg = body.vertex_groups.get("head")
        body_vg = body.vertex_groups.get("body")
        if head_vg is not None and body_vg is not None:
            hi, bi = head_vg.index, body_vg.index
            z_lo, z_hi = eye_z - 0.125, eye_z - 0.020
            pts = []
            for v in body.data.vertices:
                co = v.co
                if abs(co.x) > 0.050 or not (z_lo < co.z < z_hi):
                    continue
                wh = 0.0
                wb = 0.0
                for ge in v.groups:
                    if ge.group == hi:
                        wh = ge.weight
                    elif ge.group == bi:
                        wb = ge.weight
                if wh > 0.5 and wb > 0.5 and co.y < m.head_center.y - 0.045:
                    pts.append(co.copy())
            if pts:
                lowest = min(p.z for p in pts)
                low_band = [p for p in pts if p.z < lowest + 0.030]
                chin_z = lowest - 0.002
                chin_y = min(p.y for p in low_band) - 0.005
    n = 32
    y_start = cy - 0.005
    path: List[Vector] = []
    for i in range(n + 1):
        phi = -math.pi * 0.5 + math.pi * i / n
        s = math.sin(phi)
        c = max(0.0, math.cos(phi))
        x = half_w * s * (0.90 + 0.10 * (1.0 - c))
        y = y_start + (chin_y - y_start) * (c ** 1.25)
        z = top_z + (chin_z - top_z) * (c ** 1.60)
        path.append(Vector((x, y, z)))
    normals = []
    axis_y = cy - 0.025
    for p in path:
        nrm_v = Vector((p.x, p.y - axis_y, 0.30 * (p.z - chin_z)))
        if nrm_v.length < 1e-5:
            nrm_v = Vector((0.0, -1.0, 0.0))
        normals.append(nrm_v.normalized())
    widths = [0.0150 + 0.0022 * math.sin(math.pi * i / n) for i in range(n + 1)]
    strap = ribbon_mesh("Chinstrap", path, widths, normals, thickness=0.0028)
    ctx.add(strap, strap_zone, weighting="rigid", bone="head")
    # frame buckle on the wearer's left jaw + leather keeper loop beside it
    bi = int(n * 0.30)
    bp = path[bi]
    nrm = normals[bi]
    tang = (path[bi + 1] - path[bi - 1]).normalized()
    _strap_buckle(ctx, buckle_zone, bp + nrm * 0.0020, nrm, tang, width=0.0185, height=0.0150, bar=0.0026, thickness=0.0030, name="ChinstrapBuckle")
    ki = min(n - 1, bi + 3)
    kp = path[ki]
    kn = normals[ki]
    kt = (path[ki + 1] - path[ki - 1]).normalized()
    kmat = frame_matrix(kp + kn * 0.0032, kn, kt)
    keeper = box_object("ChinstrapKeeper", (widths[ki] + 0.004, 0.0036, 0.010), matrix=kmat, bevel=0.0016, segments=1, smooth=True)
    ctx.add(keeper, strap_zone, weighting="rigid", bone="head")
    # stitched strap end tab past the buckle
    ei = min(n - 1, bi - 3)
    ep = path[ei]
    en = normals[ei]
    et = (path[ei + 1] - path[ei - 1]).normalized()
    emat = frame_matrix(ep + en * 0.0018, en, et)
    tab = box_object("ChinstrapTab", (0.016, 0.0022, 0.022), matrix=emat, bevel=0.0012, segments=1, smooth=True)
    ctx.add(tab, strap_zone, weighting="rigid", bone="head")
