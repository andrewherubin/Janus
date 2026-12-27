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
        # torso cross-sections only exist above the crotch; the skirt below the
        # hips is draped around both thighs using the measured leg envelopes
        self.anchor_profile = metrics.torso_at(self.anchor_z)
        leg_ext = []
        ry_vals = []
        cy_vals = []
        for side in (-1, 1):
            cx, cy, rx, ry = metrics.leg_at(side, params.hem_z + 0.015)
            leg_ext.append(abs(cx) + rx)
            ry_vals.append(ry)
            cy_vals.append(cy)
        hem_rx = max(leg_ext) + 0.006
        hem_ry = max(ry_vals) + 0.012
        hem_cy = sum(cy_vals) / len(cy_vals) - 0.006
        self.hem_profile = (0.0, hem_cy, hem_rx, hem_ry)

    def base(self, z: float) -> Tuple[float, float, float, float]:
        p = self.params
        ease = piecewise(z, p.ease_table)
        if z >= self.anchor_z:
            cx, cy, rx, ry = self.metrics.torso_at(z)
            return cx, cy, rx + ease, ry + ease
        t = clamp((self.anchor_z - z) / max(self.anchor_z - p.hem_z, 1e-4), 0.0, 1.0)
        ts = t * t * (3.0 - 2.0 * t)
        a = self.anchor_profile
        b = self.hem_profile
        cx = lerp(a[0], b[0], ts)
        cy = lerp(a[1], b[1], ts)
        rx = lerp(a[2], b[2], ts)
        ry = lerp(a[3], b[3], ts)
        # ease tapers toward the hem; the computed hem envelope already includes drape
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
        f += p.body_folds * math.sin(5.0 * theta + z * 14.0 + s) * smoothstep(p.hem_z + 0.04, p.hem_z + 0.2, z)
        f += 0.55 * p.body_folds * math.sin(9.0 * theta - z * 22.0 + 1.3 + s)
        # gentle horizontal tension creases below the belt and across the back
        f += 0.0010 * math.sin((z - 1.03) * 185.0) * gauss(z, 1.055, 0.045)
        f += 0.0008 * math.sin(theta * 4.0 + 1.0) * gauss(z, 1.25, 0.12)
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
            # bottom hem slightly wavy following skirt folds
            zz = z
            if zi == 0:
                zz = z + 0.004 * math.sin(6.0 * theta + 0.7 + p.seed)
            pt = surf.point(theta, zz)
            ring.append(Vector((pt.x, pt.y, zz)))
        rings.append(ring)
    obj = loft_object("TunicBody", rings, smooth=True)
    add_solidify(obj, p.thickness, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone)
    ctx.tunic_obj = obj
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
        rx = 0.062 + 0.004 * t
        ry = 0.068 + 0.004 * t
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
    base_offset: float = 0.0025,
    thickness: float = 0.0028,
) -> None:
    theta_c = math.radians(angle_deg)
    body = make_surface_patch(
        "Pocket", surf, theta_c, z_center, width, height,
        nu=7, nv=6, base_offset=base_offset, bulge=0.0042,
        bottom_curve=-0.004, top_curve=0.0,
    )
    add_solidify(body, thickness, offset=-1.0)
    recalc_normals(body)
    ctx.add(body, zone)

    # flap overlaps the top of the pocket and extends slightly wider
    z_flap_c = z_center + height * 0.5 - flap_height * 0.2
    flap = make_surface_patch(
        "PocketFlap", surf, theta_c, z_flap_c, width * 1.07, flap_height,
        nu=7, nv=5, base_offset=base_offset + 0.0042, bulge=0.0030,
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
                verts.append(surf.point(theta, z, base_offset + 0.008 + bump))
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
        p = surf.point(theta_c, zb, base_offset + 0.009)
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
        p = surf.point(theta, z, 0.0050)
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
        x = side * lerp(0.060, 0.176, t)
        y = cy - 0.022 + 0.012 * t - 0.020 * math.sin(math.pi * t)
        z_hit = None
        if bvh is not None:
            loc, _nrm, _idx, _dist = bvh.ray_cast(Vector((x, y, 2.05)), Vector((0.0, 0.0, -1.0)))
            if loc is not None:
                z_hit = loc.z
        if z_hit is None:
            z_hit = lerp(1.462, 1.405, smoothstep(0.0, 1.0, t))
        p = Vector((x, y, z_hit + 0.0038))
        pts.append(p)
        normals.append(Vector((0.12 * side, -0.05, 1.0)).normalized())
        widths.append(width * (1.0 - 0.16 * t))
    obj = ribbon_mesh("ShoulderStrap", pts, widths, normals, thickness=thickness)
    ctx.add(obj, zone)
    # button at collar end
    p0 = pts[0]
    add_button(ctx, "ShoulderStrapButton", p0, Vector((0.0, -0.3, 1.0)).normalized(), radius=0.0088, height=0.0035, zone=brass_zone(ctx))


def build_sleeves(ctx: BuildContext, zone: str, cuff_zone: Optional[str] = None, wrist_ease: float = 0.010, shoulder_ease: float = 0.014, segments: int = 14, stations: int = 12, thickness: float = 0.0035, cuff_band: bool = True, cuff_button: bool = True, cuff_len: float = 0.058) -> None:
    metrics = ctx.metrics
    for side in (-1, 1):
        arm = metrics.arms[side]
        shoulder: Vector = arm["shoulder"]  # type: ignore[assignment]
        elbow: Vector = arm["elbow"]  # type: ignore[assignment]
        wrist: Vector = arm["wrist"]  # type: ignore[assignment]
        radii_table: List[Tuple[float, float]] = arm["radii"]  # type: ignore[assignment]
        # smooth control points along arm (start inside tunic shoulder, end just before wrist)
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
        # local radius from measured body arm table
        def base_arm_radius(t: float) -> float:
            if radii_table:
                return piecewise(t, sorted(radii_table))
            return 0.056

        rings: List[List[Vector]] = []
        ts = [i / (stations - 1) for i in range(stations)]
        # cumulative path parameter ~ use index fraction (ctrl arc-length resampled)
        for si, p in enumerate(path):
            t = si / (stations - 1)
            if si == 0:
                tangent = path[1] - path[0]
            elif si == len(path) - 1:
                tangent = path[-1] - path[-2]
            else:
                tangent = path[si + 1] - path[si - 1]
            tangent.normalize()
            # frame with a stable up reference pointing roughly backward (+Y) when arm goes down
            ref = Vector((0.0, 1.0, 0.0))
            if abs(tangent.dot(ref)) > 0.92:
                ref = Vector((0.0, 0.0, 1.0))
            side_axis = tangent.cross(ref).normalized()
            up_axis = side_axis.cross(tangent).normalized()
            ease = lerp(shoulder_ease, wrist_ease, smoothstep(0.0, 0.45, t))
            # slight fullness at the bicep and blousing above cuff
            ease += 0.0035 * gauss(t, 0.32, 0.16)
            ease += 0.0035 * gauss(t, 0.88, 0.08)
            r0 = base_arm_radius(max(t, 0.03)) + ease
            ring: List[Vector] = []
            for i in range(segments):
                phi = 2.0 * math.pi * i / segments
                # elbow bunching creases on inner/back side and forearm wrinkles
                crease = 0.0020 * math.sin(phi * 3.0 + t * 22.0) * gauss(t, 0.52, 0.14)
                crease += 0.0014 * math.sin(phi * 2.0 - t * 34.0 + 0.5) * smoothstep(0.6, 0.95, t)
                crease += 0.0012 * math.sin(phi * 4.0 + t * 15.0) * gauss(t, 0.15, 0.12)
                # elongate along vertical radius so sleeves drape a bit
                rr = r0 + crease
                # rings slightly taller in the vertical axis
                dirv = side_axis * math.cos(phi) + up_axis * (math.sin(phi) * 1.035)
                ring.append(p + dirv * rr)
            rings.append(ring)
        obj = loft_object("Sleeve", rings, smooth=True, cap_start=True, cap_end=False)
        add_solidify(obj, thickness, offset=-1.0)
        recalc_normals(obj)
        ctx.add(obj, zone)

        # cuff band around wrist end
        if cuff_band:
            cuff_zone_name = cuff_zone or zone
            cuff_rings: List[List[Vector]] = []
            wdir = (path[-1] - path[-4]).normalized()
            p_end = path[-1]
            for cj in range(4):
                ct = cj / 3.0
                centre = p_end - wdir * (cuff_len * ct)
                if cj == 0:
                    tangent = wdir
                else:
                    tangent = wdir
                ref = Vector((0.0, 1.0, 0.0))
                if abs(tangent.dot(ref)) > 0.92:
                    ref = Vector((0.0, 0.0, 1.0))
                side_axis = tangent.cross(ref).normalized()
                up_axis = side_axis.cross(tangent).normalized()
                r_c = base_arm_radius(0.985) + wrist_ease + 0.0042 + 0.0008 * ct
                ring = []
                for i in range(segments):
                    phi = 2.0 * math.pi * i / segments
                    rr = r_c + 0.0008 * math.sin(phi * 3.0)
                    dirv = side_axis * math.cos(phi) + up_axis * (math.sin(phi) * 1.03)
                    ring.append(centre + dirv * rr)
                cuff_rings.append(ring)
            cuff_obj = loft_object("SleeveCuff", cuff_rings, smooth=True, cap_start=False, cap_end=False)
            add_solidify(cuff_obj, 0.0030, offset=-1.0)
            recalc_normals(cuff_obj)
            ctx.add(cuff_obj, cuff_zone_name)
            if cuff_button:
                # button on outer cuff
                ref = Vector((0.0, 1.0, 0.0))
                side_axis = wdir.cross(ref).normalized()
                up_axis = side_axis.cross(wdir).normalized()
                bdir = (side_axis * (0.7 * side) + up_axis * 0.5).normalized()
                bp = p_end - wdir * (cuff_len * 0.5) + bdir * (base_arm_radius(0.985) + wrist_ease + 0.005)
                add_button(ctx, "CuffButton", bp, bdir, radius=0.0075, height=0.0035, zone=brass_zone(ctx), segments=8)


def build_breeches(ctx: BuildContext, zone: str, hem_z: float, waist_z: float = 0.98, segments: int = 16, rings: int = 14, blouse_amp: float = 0.012, thickness: float = 0.0035) -> None:
    metrics = ctx.metrics
    for side in (-1, 1):
        ring_list: List[List[Vector]] = []
        for j in range(rings):
            t = j / (rings - 1)
            z = lerp(hem_z, waist_z, t)
            z_prof = min(z, 0.80)
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z_prof)
            # fitted thigh, gentle knee blouse hanging over the puttee/boot top
            ease = 0.012
            ease += 0.006 * gauss(z, 0.56, 0.075)
            ease += 0.004 * smoothstep(0.52, hem_z, z)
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
                fold = 0.0028 * math.sin(theta * 3.0 + z * 52.0 + (0.7 if side > 0 else 2.2)) * gauss(z, 0.55, 0.07)
                fold += 0.0015 * math.sin(theta * 5.0 - z * 30.0) * smoothstep(0.58, 0.85, z)
                fold += 0.0012 * math.sin(theta * 4.0 + z * 38.0 + 0.4) * gauss(z, 0.71, 0.10)
                # knee/thigh creases mostly on the back and inner leg
                back_w = 0.5 + 0.5 * math.cos(theta)
                fold += 0.0022 * math.sin(z * 95.0 + theta * 1.5) * gauss(z, 0.535, 0.045) * (0.4 + 0.6 * back_w)
                rr_x = rx + fold
                rr_y = ry + fold
                ring.append(Vector((cx + rr_x * sx, cy + rr_y * sy, z)))
            ring_list.append(ring)
        obj = loft_object("BreechesLeg", ring_list, smooth=True, cap_start=False, cap_end=True)
        add_solidify(obj, thickness, offset=-1.0)
        recalc_normals(obj)
        ctx.add(obj, zone)


def build_puttees(ctx: BuildContext, zone: str, z0: float, z1: float, segments: int = 12, rings: int = 18, paste_amp: float = 0.0036, thickness: float = 0.0026, ease: float = 0.0045) -> None:
    """Snug spiral-wrapped wool puttees over the calf and shin."""
    metrics = ctx.metrics
    pitch = (z1 - z0) / 5.0
    for side in (-1, 1):
        ring_list: List[List[Vector]] = []
        for j in range(rings):
            t = j / (rings - 1)
            z = lerp(z0, z1, t)
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
            # wraps are slightly thicker over the calf belly and taper to the ankle
            calf = 0.0018 * gauss(z, 0.34, 0.09)
            rx = rx_b + ease + calf
            ry = ry_b + ease + calf
            ring: List[Vector] = []
            for i in range(segments):
                theta = 2.0 * math.pi * i / segments
                phase = (z - z0) / pitch + theta / (2.0 * math.pi)
                frac = phase - math.floor(phase)
                ridge = smoothstep(0.0, 0.30, frac) * (1.0 - 0.58 * smoothstep(0.72, 1.0, frac))
                rr_add = paste_amp * (ridge - 0.45)
                rr_add += 0.0007 * math.sin(frac * 2.0 * math.pi)
                sx = math.sin(theta)
                sy = -math.cos(theta)
                ring.append(Vector((cx + (rx + rr_add) * sx, cy + (ry + rr_add) * sy, z)))
            ring_list.append(ring)
        obj = loft_object("Puttee", ring_list, smooth=True, cap_start=False, cap_end=True)
        add_solidify(obj, thickness, offset=-1.0)
        recalc_normals(obj)
        ctx.add(obj, zone)
        # narrow top tape/hem band tucked just under the breeches blouse
        band_rings: List[List[Vector]] = []
        for bj in range(3):
            z = z1 + 0.002 - 0.016 * (1.0 - bj / 2.0)
            cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
            ring = []
            for i in range(segments):
                theta = 2.0 * math.pi * i / segments
                rr = 0.0016
                ring.append(Vector((cx + (rx_b + ease + 0.0030 + rr) * math.sin(theta), cy + (ry_b + ease + 0.0030 + rr) * (-math.cos(theta)), z)))
            band_rings.append(ring)
        band = loft_object("PutteeTopBand", band_rings, smooth=True)
        add_solidify(band, 0.0018, offset=-1.0)
        recalc_normals(band)
        ctx.add(band, zone)


def extract_foot_shell(ctx: BuildContext, name: str, side: int, max_z: float = 0.165, offset: float = 0.010, sole_top: float = 0.030) -> bpy.types.Object:
    """Copy the body's foot geometry for one side into a boot upper shell."""
    body = ctx.bodymesh
    gnames = {g.index: g.name for g in body.vertex_groups}
    foot_bones = ("foot_l", "foot_r", "ball_l", "ball_r")
    foot_groups = {body.vertex_groups[n].index for n in foot_bones if body.vertex_groups.get(n)}
    me = body.data
    verts_ok: Dict[int, float] = {}
    for v in me.vertices:
        if v.co.x * side <= 0.0:
            continue
        if v.co.z > max_z:
            continue
        wsum = sum(ge.weight for ge in v.groups if ge.group in foot_groups)
        if wsum > 0.42:
            verts_ok[v.index] = wsum
    faces = []
    used = set()
    for p in me.polygons:
        if all(vi in verts_ok for vi in p.vertices):
            faces.append(tuple(p.vertices))
            used.update(p.vertices)
    remap = {old: new for new, old in enumerate(sorted(used))}
    new_verts = [body.data.vertices[i].co.copy() for i in sorted(used)]
    new_faces = [tuple(remap[i] for i in f) for f in faces]
    obj = mesh_from_pydata(name, new_verts, new_faces, smooth=True)
    # offset along vertex normals outward and clamp bottom onto sole
    obj.data.update()
    normals = [v.normal.copy() for v in obj.data.vertices]
    for v, n in zip(obj.data.vertices, normals):
        if n.length < 1e-6:
            continue
        v.co += n * offset
        if v.co.z < sole_top:
            v.co.z = sole_top
    obj.data.update()
    recalc_normals(obj)
    obj.data.calc_loop_triangles()
    cur = len(obj.data.loop_triangles)
    if cur > 950:
        dec = obj.modifiers.new("DecimateShell", "DECIMATE")
        dec.ratio = 950.0 / cur
        dec.use_collapse_triangulate = True
        set_active(obj)
        bpy.ops.object.modifier_apply(modifier=dec.name)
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


def build_boot_laces(ctx: BuildContext, shell: bpy.types.Object, side: int, zone: str, ground_z: float) -> None:
    """Simple laces and eyelet pairs across the instep of a boot shell."""
    # sample shell vertices along the top of the instep
    top_pts = [v.co.copy() for v in shell.data.vertices if v.co.z > ground_z + 0.055 and -0.10 < v.co.y < -0.01 and abs(v.co.x - side * 0.18) < 0.05]
    if not top_pts:
        return
    # approximate centreline & width per y slice, create 5 lace bars
    for k in range(5):
        y_target = lerp(-0.025, -0.085, k / 4.0)
        near = [p for p in top_pts if abs(p.y - y_target) < 0.012]
        if len(near) < 2:
            near = sorted(top_pts, key=lambda p: abs(p.y - y_target))[:6]
        if len(near) < 2:
            continue
        near_sorted = sorted(near, key=lambda p: p.x)
        left = near_sorted[0]
        right = near_sorted[-1]
        if abs(right.x - left.x) < 0.025:
            left.x -= 0.011
            right.x += 0.011
        # lift slightly above leather surface
        z = max(left.z, right.z) + 0.003
        p0 = Vector((left.x, y_target, z))
        p1 = Vector((right.x, y_target, z))
        lace = cylinder_object("BootLace", p0, p1, 0.0022, 0.0022, segments=5, caps=True, smooth=True)
        ctx.add(lace, zone)
        for p in (p0, p1):
            eye = cylinder_object("BootEyelet", p + Vector((0, 0, 0.001)), p + Vector((0, 0, 0.003)), 0.0042, 0.0042, segments=6, caps=True, smooth=True)
            ctx.add(eye, brass_zone(ctx) if ("ger_brass" in ctx.zones or "gear_brass" in ctx.zones) else zone)


def build_ankle_boot(ctx: BuildContext, side: int, leather_zone: str, sole_zone: str = "gear_leather_black", lace_zone: Optional[str] = None, shaft_top: float = 0.155, ground_z: float = 0.0, sole_top: float = 0.032) -> None:
    shell = extract_foot_shell(ctx, f"BootFoot_{'L' if side>0 else 'R'}", side, max_z=0.16, offset=0.010, sole_top=sole_top)
    ctx.add(shell, leather_zone)
    build_boot_sole(ctx, shell, f"Boot_{'L' if side>0 else 'R'}_", sole_zone, sole_bottom=ground_z + 0.014, sole_top=sole_top, heel_bottom=ground_z, heel_len=0.078)
    # ankle shaft loft
    metrics = ctx.metrics
    rings = []
    n = 6
    for j in range(n):
        t = j / (n - 1)
        z = lerp(0.070, shaft_top, t)
        cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
        ease = 0.008 + 0.003 * smoothstep(0.08, 0.15, z)
        ring = []
        for i in range(14):
            theta = 2.0 * math.pi * i / 14
            crease = 0.0020 * math.sin(theta * 3.0 + z * 85.0) * gauss(z, 0.12, 0.04)
            ring.append(Vector((cx + (rx_b + ease + crease) * math.sin(theta), cy - (ry_b + ease + crease) * math.cos(theta), z + ground_z)))
        rings.append(ring)
    shaft = loft_object("BootShaft", rings, smooth=True, cap_start=False, cap_end=False)
    add_solidify(shaft, 0.004, offset=-1.0)
    recalc_normals(shaft)
    ctx.add(shaft, leather_zone)
    # toe cap seam ridge: duplicate toe faces slightly raised
    toe_faces = []
    ys = [v.co.y for v in shell.data.vertices]
    y_min = min(ys) if ys else -0.2
    for p in shell.data.polygons:
        if all(shell.data.vertices[vi].co.y < y_min + 0.075 for vi in p.vertices):
            toe_faces.append(tuple(p.vertices))
    if toe_faces:
        used = sorted({vi for f in toe_faces for vi in f})
        remap = {o: n_i for n_i, o in enumerate(used)}
        verts = []
        for oi in used:
            v = shell.data.vertices[oi]
            verts.append(v.co + v.normal * 0.0028)
        faces = [tuple(remap[i] for i in f) for f in toe_faces]
        toe = mesh_from_pydata("BootToeCap", verts, faces, smooth=True)
        recalc_normals(toe)
        toe.data.calc_loop_triangles()
        if len(toe.data.loop_triangles) > 320:
            dec = toe.modifiers.new("DecimateToe", "DECIMATE")
            dec.ratio = 320.0 / len(toe.data.loop_triangles)
            dec.use_collapse_triangulate = True
            set_active(toe)
            bpy.ops.object.modifier_apply(modifier=dec.name)
        ctx.add(toe, leather_zone)
    build_boot_laces(ctx, shell, side, lace_zone or leather_zone, ground_z)


def build_jackboot(ctx: BuildContext, side: int, leather_zone: str, sole_zone: str = "gear_leather_black", shaft_top: float = 0.445, ground_z: float = 0.0, sole_top: float = 0.034) -> None:
    shell = extract_foot_shell(ctx, f"JackbootFoot_{'L' if side>0 else 'R'}", side, max_z=0.16, offset=0.012, sole_top=sole_top)
    ctx.add(shell, leather_zone)
    build_boot_sole(ctx, shell, f"Jackboot_{'L' if side>0 else 'R'}_", sole_zone, sole_bottom=ground_z + 0.014, sole_top=sole_top, heel_bottom=ground_z, heel_len=0.086)
    metrics = ctx.metrics
    rings = []
    n = 12
    for j in range(n):
        t = j / (n - 1)
        z = lerp(0.065, shaft_top, t)
        cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
        # stiff leather shaft: fits closer than puttees, flares slightly at top cuff
        ease = 0.0075 + 0.0015 * smoothstep(0.1, 0.25, z) + 0.0030 * smoothstep(shaft_top - 0.045, shaft_top, z)
        # skip the calf bulge slightly to keep a tailored shaft silhouette
        ring = []
        for i in range(14):
            theta = 2.0 * math.pi * i / 14
            # horizontal ankle creases and a couple of diagonal creases behind the knee
            crease = 0.0014 * math.sin(z * 150.0 + theta * 2.0) * gauss(z, 0.13, 0.045)
            crease += 0.0012 * math.sin(theta * 3.0 - z * 30.0) * gauss(z, 0.36, 0.05)
            rr = 1.0 + crease / max(rx_b + ease, 0.05)
            ring.append(Vector((cx + (rx_b + ease) * rr * math.sin(theta), cy - (ry_b + ease) * rr * math.cos(theta), z + ground_z)))
        rings.append(ring)
    shaft = loft_object("JackbootShaft", rings, smooth=True, cap_start=False, cap_end=False)
    add_solidify(shaft, 0.0036, offset=-1.0)
    recalc_normals(shaft)
    ctx.add(shaft, leather_zone)
    # top rim band
    rim_rings = []
    for j in range(3):
        z = shaft_top + ground_z - 0.010 + 0.006 * j
        cx, cy, rx_b, ry_b = metrics.leg_at(side, z)
        ease = 0.0115
        ring = []
        for i in range(14):
            theta = 2.0 * math.pi * i / 14
            ring.append(Vector((cx + (rx_b + ease) * math.sin(theta), cy - (ry_b + ease) * math.cos(theta), z)))
        rim_rings.append(ring)
    rim = loft_object("JackbootRim", rim_rings, smooth=True)
    add_solidify(rim, 0.003, offset=-1.0)
    recalc_normals(rim)
    ctx.add(rim, leather_zone)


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


def build_brodie_helmet(ctx: BuildContext, zone: str, liner_zone: str, strap_zone: str, buckle_zone: str = "gear_brass") -> bpy.types.Object:
    m = ctx.metrics
    head_c = m.head_center
    top = m.head_top
    cy = head_c.y + 0.002
    # Brodie bowl geometry
    segs = 30
    bowl_rx, bowl_ry = 0.106, 0.117
    z_bowl_top = top + 0.018
    z_bowl_rim = top - 0.068
    bowl_h = z_bowl_top - z_bowl_rim
    bowl_phi = [0.10, 0.42, 0.80, 1.15, 1.42, math.pi / 2]
    rings: List[List[Vector]] = []
    for phi in bowl_phi:
        r = math.sin(phi)
        z = z_bowl_rim + bowl_h * math.cos(phi)
        ring: List[Vector] = []
        for i in range(segs):
            theta = 2.0 * math.pi * i / segs
            ring.append(Vector((bowl_rx * r * math.sin(theta), cy - bowl_ry * r * math.cos(theta), z)))
        rings.append(ring)
    # wide brim with droop; outer edge slightly elongated front/back
    brim_steps = 3
    for k in range(1, brim_steps + 1):
        t = k / brim_steps
        rx = lerp(bowl_rx, 0.158, t)
        ry = lerp(bowl_ry, 0.172, t)
        droop = 0.014 * (t ** 1.35) + 0.006 * t
        ring = []
        for i in range(segs):
            theta = 2.0 * math.pi * i / segs
            # slight upturn at the rear/sides, more droop front
            edge = 0.0035 * t * math.cos(theta * 2.0)
            ring.append(Vector((rx * math.sin(theta), cy - ry * math.cos(theta), z_bowl_rim - droop + edge)))
        rings.append(ring)
    # rolled rim lip curled back under
    lip_t = 1.0
    for lip in range(2):
        shrink = 0.0045 if lip == 0 else 0.009
        rx = 0.158 - shrink
        ry = 0.172 - shrink
        dz = -0.006 if lip == 0 else 0.001
        ring = []
        for i in range(segs):
            theta = 2.0 * math.pi * i / segs
            ring.append(Vector((rx * math.sin(theta), cy - ry * math.cos(theta), z_bowl_rim - 0.020 + dz)))
        rings.append(ring)
    obj = loft_object("BrodieHelmet", rings, smooth=True, cap_start=True, cap_end=False)
    add_solidify(obj, 0.0026, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone, weighting="rigid", bone="head")

    # leather liner band visible under the bowl
    liner_rings = []
    for j, z in enumerate((z_bowl_rim + 0.004, z_bowl_rim - 0.012)):
        r_x = bowl_rx - 0.008 - (0.006 if j else 0.0)
        r_y = bowl_ry - 0.008 - (0.006 if j else 0.0)
        liner_rings.append([Vector((r_x * math.sin(TAU_i / 24), cy - r_y * math.cos(TAU_i / 24), z)) for TAU_i in [2 * math.pi * i / 24 for i in range(24)]])
    liner = loft_object("BrodieLiner", liner_rings, smooth=True)
    add_solidify(liner, 0.0035, offset=-1.0)
    recalc_normals(liner)
    ctx.add(liner, liner_zone, weighting="rigid", bone="head")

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

    def shell_point(theta: float, frac: float, v: float, rim_scale: float = 1.0, z_offset: float = 0.0) -> Vector:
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
        return Vector((px, py, zz))

    v_values = [0.0, 0.035, 0.08, 0.14, 0.22, 0.31, 0.41, 0.51, 0.61, 0.71, 0.80, 0.88, 0.94, 0.975, 1.0]
    rad_table = [0.060, 0.24, 0.40, 0.54, 0.66, 0.76, 0.84, 0.90, 0.94, 0.955, 0.952, 0.945, 0.952, 0.972, 1.006]
    rings: List[List[Vector]] = []
    for vi, v in enumerate(v_values):
        f = rad_table[vi]
        rings.append([shell_point(2.0 * math.pi * i / segs, f, v) for i in range(segs)])
    # rolled under rim
    rings.append([shell_point(2.0 * math.pi * i / segs, 1.0, 1.0, rim_scale=0.992, z_offset=-0.006) for i in range(segs)])
    obj = loft_object("Stahlhelm", rings, smooth=True, cap_start=True, cap_end=False)
    add_solidify(obj, 0.0028, offset=-1.0)
    recalc_normals(obj)
    ctx.add(obj, zone, weighting="rigid", bone="head")

    # side ventilation lugs (M1916 pattern) at temple level
    for side in (-1, 1):
        theta = side * math.radians(76.0)
        p = shell_point(theta, 0.950, 0.86)
        n = Vector((p.x / (rx_rim ** 2), (p.y - cy) / (ry_rim ** 2), 0.0)).normalized()
        lug = cylinder_object("StahlhelmLug", p - n * 0.002, p + n * 0.012, 0.0115, 0.010, segments=10, caps=True, smooth=True)
        ctx.add(lug, lug_zone, weighting="rigid", bone="head")
        bolt = cylinder_object("StahlhelmLugBolt", p + n * 0.010, p + n * 0.014, 0.0045, 0.0040, segments=6, caps=True, smooth=True)
        ctx.add(bolt, buckle_zone, weighting="rigid", bone="head")

    # inner leather liner band peeking below the skirt
    liner_rings = []
    for j, off in enumerate((0.008, -0.002)):
        ring = []
        for i in range(28):
            theta = 2.0 * math.pi * i / 28
            f = 0.955 - 0.018 * j
            p = shell_point(theta, f, 1.0, rim_scale=0.985, z_offset=0.0)
            ring.append(Vector((p.x, p.y, z_bottom(theta) + off)))
        liner_rings.append(ring)
    liner = loft_object("StahlhelmLiner", liner_rings, smooth=True)
    add_solidify(liner, 0.0035, offset=-1.0)
    recalc_normals(liner)
    ctx.add(liner, liner_zone, weighting="rigid", bone="head")

    build_chinstrap(ctx, strap_zone, buckle_zone, top_z=z_bottom(math.pi * 0.5) - 0.012, half_w=rx_rim - 0.012, cy=cy)
    return obj


def build_chinstrap(ctx: BuildContext, strap_zone: str, buckle_zone: str, top_z: float, half_w: float, cy: float, back_y: float = 0.0) -> None:
    """Leather chinstrap following the jawline beneath the chin."""
    from common import catmull_rom

    m = ctx.metrics
    eye_z = sum(p.z for p in m.eye_positions.values()) / max(1, len(m.eye_positions)) if m.eye_positions else m.head_top - 0.087
    chin_y = cy - 0.085
    chin_z = eye_z - 0.103
    # derive the chin curve from the actual head surface so the strap sits in front of the jaw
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
                # front-of-face vertices only (excludes the neck below the jaw)
                if wh > 0.5 and wb > 0.5 and co.y < m.head_center.y - 0.045:
                    pts.append(co.copy())
            if pts:
                lowest = min(p.z for p in pts)
                low_band = [p for p in pts if p.z < lowest + 0.030]
                chin_z = lowest - 0.002
                chin_y = min(p.y for p in low_band) - 0.005
    jaw_y = (cy + chin_y) * 0.5 - 0.004
    chin_side_y = lerp(jaw_y, chin_y, 0.55)
    ctrl = [
        Vector((-half_w, cy - 0.005, top_z)),
        Vector((-half_w * 0.98, cy - 0.032, top_z - 0.048)),
        Vector((-half_w * 0.74, jaw_y, chin_z + 0.030)),
        Vector((-half_w * 0.34, chin_side_y, chin_z + 0.008)),
        Vector((0.0, chin_y, chin_z)),
        Vector((half_w * 0.34, chin_side_y, chin_z + 0.008)),
        Vector((half_w * 0.74, jaw_y, chin_z + 0.030)),
        Vector((half_w * 0.98, cy - 0.032, top_z - 0.048)),
        Vector((half_w, cy - 0.005, top_z)),
    ]
    path = sample_polyline(catmull_rom(ctrl, 8), 26)
    normals = []
    axis_y = cy - 0.020
    for p in path:
        n = Vector((p.x, p.y - axis_y, 0.42 * (p.z - chin_z)))
        if n.length < 1e-5:
            n = Vector((0.0, -1.0, 0.0))
        normals.append(n.normalized())
    widths = [0.0150 + 0.0022 * math.sin(math.pi * i / (len(path) - 1)) for i in range(len(path))]
    strap = ribbon_mesh("Chinstrap", path, widths, normals, thickness=0.0026)
    ctx.add(strap, strap_zone, weighting="rigid", bone="head")
    bp = ctrl[2]
    nrm = Vector((bp.x, bp.y - axis_y, 0.2)).normalized()
    buckle = cylinder_object("ChinstrapBuckle", bp + nrm * 0.002, bp + nrm * 0.007, 0.0078, 0.0078, segments=8, caps=True, smooth=False)
    ctx.add(buckle, buckle_zone, weighting="rigid", bone="head")
