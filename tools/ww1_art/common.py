"""Shared Blender geometry, rigging and measurement helpers for WW1 look-dev characters.

Runs inside Blender 4.2 LTS headless with the MPFB2 extension enabled.
All functions operate on Blender data in metres (Z up, character faces -Y).
"""
from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Callable, Dict, Iterable, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

TAU = math.pi * 2.0


def log(msg: str) -> None:
    print(f"[ww1art] {msg}")


def clamp(value: float, lo: float, hi: float) -> float:
    return lo if value < lo else hi if value > hi else value


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge0 == edge1:
        return 0.0 if x < edge0 else 1.0
    t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gauss(x: float, center: float, width: float) -> float:
    d = (x - center) / width
    return math.exp(-0.5 * d * d)


def piecewise(x: float, table: Sequence[Tuple[float, float]]) -> float:
    """Linear interpolation through sorted (x, y) pairs."""
    if x <= table[0][0]:
        return table[0][1]
    for i in range(len(table) - 1):
        x0, y0 = table[i]
        x1, y1 = table[i + 1]
        if x <= x1:
            t = (x - x0) / (x1 - x0) if x1 != x0 else 0.0
            return y0 + (y1 - y0) * t
    return table[-1][1]


def catmull_rom(points: Sequence[Vector], samples_per_segment: int = 6) -> List[Vector]:
    pts = [points[0]] + list(points) + [points[-1]]
    out: List[Vector] = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for j in range(samples_per_segment):
            t = j / samples_per_segment
            t2, t3 = t * t, t * t * t
            out.append(
                0.5
                * (
                    (2.0 * p1)
                    + (-p0 + p2) * t
                    + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                    + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
                )
            )
    out.append(Vector(points[-1]))
    return out


def sample_polyline(points: Sequence[Vector], steps: int) -> List[Vector]:
    """Resample a polyline at roughly equal arc-length steps."""
    lengths = [0.0]
    for i in range(1, len(points)):
        lengths.append(lengths[-1] + (points[i] - points[i - 1]).length)
    total = lengths[-1]
    if total <= 1e-9:
        return [Vector(points[0]) for _ in range(steps + 1)]
    out: List[Vector] = []
    seg = 0
    for i in range(steps + 1):
        target = total * i / steps
        while seg < len(points) - 2 and lengths[seg + 1] < target:
            seg += 1
        seg_len = lengths[seg + 1] - lengths[seg]
        f = (target - lengths[seg]) / seg_len if seg_len > 1e-9 else 0.0
        out.append(points[seg].lerp(points[seg + 1], clamp(f, 0.0, 1.0)))
    return out


def tangent_frame(tangent: Vector, up: Vector = Vector((0.0, 0.0, 1.0))) -> Tuple[Vector, Vector, Vector]:
    t = tangent.normalized()
    ref = up if abs(t.dot(up)) < 0.95 else Vector((0.0, 1.0, 0.0))
    side = t.cross(ref).normalized()
    normal = side.cross(t).normalized()
    return t, side, normal


def link_object(obj: bpy.types.Object, collection: Optional[bpy.types.Collection] = None) -> bpy.types.Object:
    col = collection or bpy.context.scene.collection
    if obj.name not in col.objects:
        col.objects.link(obj)
    return obj


def set_active(obj: bpy.types.Object, select_only: bool = True) -> None:
    if select_only:
        bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def mesh_from_pydata(
    name: str,
    verts: Sequence[Sequence[float]],
    faces: Sequence[Sequence[int]],
    smooth: bool = True,
) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.validate(verbose=False)
    me.update()
    for poly in me.polygons:
        poly.use_smooth = smooth
    obj = bpy.data.objects.new(name, me)
    link_object(obj)
    return obj


def grid_topology(nu: int, nv: int, wrap_u: bool = True, wrap_v: bool = False) -> Tuple[List[Tuple[int, int]], List[Tuple[int, int, int, int]]]:
    """Return (vert index map, quad faces) for an (nu x nv) grid."""
    idx = [(i, j) for j in range(nv) for i in range(nu)]
    lookup = {uv: n for n, uv in enumerate(idx)}
    faces: List[Tuple[int, int, int, int]] = []
    u_count = nu if wrap_u else nu - 1
    v_count = nv if wrap_v else nv - 1
    for j in range(v_count):
        j1 = (j + 1) % nv
        for i in range(u_count):
            i1 = (i + 1) % nu
            faces.append((lookup[(i, j)], lookup[(i1, j)], lookup[(i1, j1)], lookup[(i, j1)]))
    return idx, faces


def loft_object(
    name: str,
    rings: Sequence[Sequence[Vector]],
    smooth: bool = True,
    cap_start: bool = False,
    cap_end: bool = False,
) -> bpy.types.Object:
    """Build a closed-in-U lofted mesh from a list of rings (each same length)."""
    nu = len(rings[0])
    nv = len(rings)
    verts: List[Vector] = []
    for ring in rings:
        verts.extend(ring)
    faces: List[Tuple[int, ...]] = []
    for j in range(nv - 1):
        for i in range(nu):
            i1 = (i + 1) % nu
            a = j * nu + i
            b = j * nu + i1
            c = (j + 1) * nu + i1
            d = (j + 1) * nu + i
            faces.append((a, b, c, d))
    if cap_start:
        c_idx = len(verts)
        verts.append(sum(rings[0], Vector()) / nu)
        for i in range(nu):
            faces.append((c_idx, (i + 1) % nu, i))
    if cap_end:
        c_idx = len(verts)
        verts.append(sum(rings[-1], Vector()) / nu)
        base = (nv - 1) * nu
        for i in range(nu):
            faces.append((c_idx, base + i, base + (i + 1) % nu))
    obj = mesh_from_pydata(name, verts, faces, smooth=smooth)
    recalc_normals(obj)
    return obj


def recalc_normals(obj: bpy.types.Object) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def apply_modifier(obj: bpy.types.Object, mod: bpy.types.Modifier) -> None:
    set_active(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def add_solidify(obj: bpy.types.Object, thickness: float, offset: float = -1.0, even: bool = True, rim: bool = True) -> None:
    if thickness <= 0.0:
        return
    mod = obj.modifiers.new("ClothSolidify", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = offset
    mod.use_even_offset = even
    mod.use_rim = rim
    mod.use_rim_only = False
    apply_modifier(obj, mod)


def add_bevel(obj: bpy.types.Object, width: float, segments: int = 2, angle_limit: float = math.radians(40.0)) -> None:
    if width <= 0.0:
        return
    mod = obj.modifiers.new("EdgeBevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = angle_limit
    mod.harden_normals = False
    apply_modifier(obj, mod)


def add_subsurf(obj: bpy.types.Object, levels: int = 1) -> None:
    mod = obj.modifiers.new("Subdiv", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    apply_modifier(obj, mod)


def join_objects(objs: Sequence[bpy.types.Object], name: str) -> bpy.types.Object:
    objs = [o for o in objs if o is not None]
    if not objs:
        raise ValueError(f"no objects to join for {name}")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    active = objs[0]
    bpy.context.view_layer.objects.active = active
    if len(objs) > 1:
        bpy.ops.object.join()
    active.name = name
    active.data.name = name
    return active


def duplicate_object(obj: bpy.types.Object, name: str) -> bpy.types.Object:
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = name
    new.data.name = name
    link_object(new)
    return new


def tri_count(obj: bpy.types.Object) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def make_material_slot(obj: bpy.types.Object, material: bpy.types.Material) -> None:
    obj.data.materials.clear()
    obj.data.materials.append(material)


def assign_zone_material(obj: bpy.types.Object, material: bpy.types.Material) -> None:
    make_material_slot(obj, material)


# ---------------------------------------------------------------------------
# Armature / skin weights
# ---------------------------------------------------------------------------


@dataclass
class WeightSampler:
    """Barycentric nearest-surface skin-weight sampler built from a reference body."""

    body_obj: bpy.types.Object
    rig: bpy.types.Object
    bone_names: set = field(default_factory=set)
    _verts: List[Vector] = field(default_factory=list)
    _tris: List[Tuple[int, int, int]] = field(default_factory=list)
    _weights: List[Dict[str, float]] = field(default_factory=list)
    _bvh: Optional[BVHTree] = None

    def build(self) -> "WeightSampler":
        self.bone_names = {b.name for b in self.rig.data.bones}
        gnames = {g.index: g.name for g in self.body_obj.vertex_groups}
        me = self.body_obj.data
        self._verts = [v.co.copy() for v in me.vertices]
        self._weights = []
        for v in me.vertices:
            d: Dict[str, float] = {}
            for ge in v.groups:
                name = gnames.get(ge.group, "")
                if name in self.bone_names and ge.weight > 1e-5:
                    d[name] = ge.weight
            self._weights.append(d)
        me.calc_loop_triangles()
        self._tris = [tuple(t.vertices) for t in me.loop_triangles]
        self._bvh = BVHTree.FromPolygons(self._verts, [tuple(t) for t in self._tris], all_triangles=True)
        return self

    def sample(self, point: Vector) -> Dict[str, float]:
        assert self._bvh is not None
        loc, _normal, index, _dist = self._bvh.find_nearest(point)
        if index is None:
            return {}
        i0, i1, i2 = self._tris[index]
        a, b, c = self._verts[i0], self._verts[i1], self._verts[i2]
        w0, w1, w2 = barycentric(loc, a, b, c)
        out: Dict[str, float] = {}
        for idx, bw in ((i0, w0), (i1, w1), (i2, w2)):
            if bw <= 1e-5:
                continue
            for bone, weight in self._weights[idx].items():
                out[bone] = out.get(bone, 0.0) + weight * bw
        return normalize_weight_dict(out)


def barycentric(p: Vector, a: Vector, b: Vector, c: Vector) -> Tuple[float, float, float]:
    v0 = b - a
    v1 = c - a
    v2 = p - a
    d00 = v0.dot(v0)
    d01 = v0.dot(v1)
    d11 = v1.dot(v1)
    d20 = v2.dot(v0)
    d21 = v2.dot(v1)
    denom = d00 * d11 - d01 * d01
    if abs(denom) < 1e-14:
        return (1.0, 0.0, 0.0)
    v = (d11 * d20 - d01 * d21) / denom
    w = (d00 * d21 - d01 * d20) / denom
    u = 1.0 - v - w
    return (clamp(u, 0.0, 1.0), clamp(v, 0.0, 1.0), clamp(w, 0.0, 1.0))


def normalize_weight_dict(d: Dict[str, float], max_influences: int = 4) -> Dict[str, float]:
    items = sorted(((k, v) for k, v in d.items() if v > 1e-5), key=lambda kv: -kv[1])[:max_influences]
    total = sum(v for _, v in items)
    if total <= 1e-9:
        return {}
    return {k: v / total for k, v in items}


def set_vertex_weights(obj: bpy.types.Object, weights: Sequence[Dict[str, float]], rig: bpy.types.Object, add_armature: bool = True) -> None:
    obj.vertex_groups.clear()
    groups: Dict[str, bpy.types.VertexGroup] = {}
    for vi, wd in enumerate(weights):
        wd = normalize_weight_dict(wd)
        for bone, weight in wd.items():
            vg = groups.get(bone)
            if vg is None:
                vg = obj.vertex_groups.new(name=bone)
                groups[bone] = vg
            vg.add([vi], weight, "REPLACE")
    if add_armature:
        ensure_armature(obj, rig)


def ensure_armature(obj: bpy.types.Object, rig: bpy.types.Object) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    for mod in obj.modifiers:
        if mod.type == "ARMATURE":
            mod.object = rig
            return
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig


def weights_transfer(obj: bpy.types.Object, sampler: WeightSampler, rig: bpy.types.Object) -> None:
    ws = [sampler.sample(v.co) for v in obj.data.vertices]
    set_vertex_weights(obj, ws, rig)


def weights_rigid(obj: bpy.types.Object, rig: bpy.types.Object, bone: str) -> None:
    set_vertex_weights(obj, [{bone: 1.0} for _ in obj.data.vertices], rig)


def weights_mix(obj: bpy.types.Object, rig: bpy.types.Object, fn: Callable[[Vector], Dict[str, float]]) -> None:
    set_vertex_weights(obj, [fn(v.co) for v in obj.data.vertices], rig)


# ---------------------------------------------------------------------------
# Body measurements
# ---------------------------------------------------------------------------


@dataclass
class BodyMetrics:
    height: float
    ground_z: float
    head_top: float
    head_center: Vector
    eye_positions: Dict[str, Vector]
    torso: Dict[float, Tuple[float, float, float, float]]
    legs: Dict[int, Dict[float, Tuple[float, float, float, float]]]
    arms: Dict[int, Dict[str, object]]
    bone_heads: Dict[str, Vector]
    bone_tails: Dict[str, Vector]

    def torso_at(self, z: float) -> Tuple[float, float, float, float]:
        keys = sorted(self.torso)
        if z <= keys[0]:
            return self.torso[keys[0]]
        if z >= keys[-1]:
            return self.torso[keys[-1]]
        for i in range(len(keys) - 1):
            z0, z1 = keys[i], keys[i + 1]
            if z0 <= z <= z1:
                t = (z - z0) / (z1 - z0)
                a, b = self.torso[z0], self.torso[z1]
                return tuple(lerp(a[k], b[k], t) for k in range(4))  # type: ignore[return-value]
        return self.torso[keys[-1]]

    def leg_at(self, side: int, z: float) -> Tuple[float, float, float, float]:
        table = self.legs[side]
        keys = sorted(table)
        if z <= keys[0]:
            return table[keys[0]]
        if z >= keys[-1]:
            return table[keys[-1]]
        for i in range(len(keys) - 1):
            z0, z1 = keys[i], keys[i + 1]
            if z0 <= z <= z1:
                t = (z - z0) / (z1 - z0)
                a, b = table[z0], table[z1]
                return tuple(lerp(a[k], b[k], t) for k in range(4))  # type: ignore[return-value]
        return table[keys[-1]]


def build_body_metrics(body_obj: bpy.types.Object, rig: bpy.types.Object) -> BodyMetrics:
    gnames = {g.index: g.name for g in body_obj.vertex_groups}
    me = body_obj.data
    body_vg = body_obj.vertex_groups.get("body")
    body_vg_idx = body_vg.index if body_vg is not None else None
    verts: List[Vector] = []
    weights: List[Dict[str, float]] = []
    for v in me.vertices:
        if body_vg_idx is not None and not any(ge.group == body_vg_idx and ge.weight > 0.5 for ge in v.groups):
            continue
        verts.append(v.co.copy())
        weights.append({gnames[ge.group]: ge.weight for ge in v.groups if ge.weight > 1e-4 and gnames[ge.group] in {b.name for b in rig.data.bones}})

    def wsum(w: Dict[str, float], pred: Callable[[str], bool]) -> float:
        return sum(val for k, val in w.items() if pred(k))

    arm_bones = ("clavicle_", "upperarm_", "lowerarm_", "hand_", "thumb_", "index_", "middle_", "ring_", "pinky_")
    leg_bones = ("thigh_", "calf_", "foot_", "ball_")

    torso_pts: List[Vector] = []
    leg_pts: Dict[int, List[Vector]] = {-1: [], 1: []}
    arm_pts: Dict[int, List[Vector]] = {-1: [], 1: []}
    arm_core_pts: Dict[int, List[Vector]] = {-1: [], 1: []}
    foot_pts: List[Vector] = []
    head_pts: List[Vector] = []
    for co, w in zip(verts, weights):
        if not w:
            continue
        arm_w = wsum(w, lambda k: k.startswith(("upperarm_", "lowerarm_", "hand_", "thumb_", "index_", "middle_", "ring_", "pinky_")))
        leg_w = wsum(w, lambda k: k.startswith(leg_bones))
        head_w = w.get("head", 0.0)
        if arm_w > 0.5:
            side = -1 if w.get("upperarm_l", 0) + w.get("lowerarm_l", 0) + w.get("hand_l", 0) > 0.01 else 1
            if co.x < 0:
                side = -1
            elif co.x > 0:
                side = 1
            arm_pts[side].append(co)
            finger_w = wsum(w, lambda k: k.startswith(("thumb_", "index_", "middle_", "ring_", "pinky_")))
            if finger_w < 0.12:
                arm_core_pts[side].append(co)
        elif leg_w > 0.5:
            side = -1 if co.x < 0 else 1
            leg_pts[side].append(co)
            if co.z < 0.12:
                foot_pts.append(co)
        elif head_w > 0.4:
            head_pts.append(co)
        else:
            torso_pts.append(co)

    ground_z = min((p.z for p in foot_pts), default=0.0)
    head_top = max(p.z for p in head_pts) if head_pts else max(p.z for p in verts)
    if head_pts:
        hmin = Vector((min(p.x for p in head_pts), min(p.y for p in head_pts), min(p.z for p in head_pts)))
        hmax = Vector((max(p.x for p in head_pts), max(p.y for p in head_pts), max(p.z for p in head_pts)))
        head_center = (hmin + hmax) * 0.5
    else:
        head_center = sum(head_pts, Vector()) / max(1, len(head_pts))

    eye_positions: Dict[str, Vector] = {}
    for side, group in (("l", "helper-l-eye"), ("r", "helper-r-eye")):
        vg = body_obj.vertex_groups.get(group)
        if vg:
            pts = [v.co.copy() for v in me.vertices if any(ge.group == vg.index and ge.weight > 0.5 for ge in v.groups)]
            if pts:
                eye_positions[side] = sum(pts, Vector()) / len(pts)

    torso: Dict[float, Tuple[float, float, float, float]] = {}
    z = 0.74
    while z <= 1.47:
        pts = [p for p in torso_pts if abs(p.z - z) < 0.022]
        if len(pts) >= 8:
            xs = [p.x for p in pts]
            ys = [p.y for p in pts]
            torso[round(z, 3)] = (
                0.5 * (min(xs) + max(xs)),
                0.5 * (min(ys) + max(ys)),
                0.5 * (max(xs) - min(xs)),
                0.5 * (max(ys) - min(ys)),
            )
        z += 0.03
    if not torso:
        torso[1.0] = (0.0, -0.04, 0.17, 0.12)

    legs: Dict[int, Dict[float, Tuple[float, float, float, float]]] = {-1: {}, 1: {}}
    for side in (-1, 1):
        z = 0.03
        while z <= 0.92:
            pts = [p for p in leg_pts[side] if abs(p.z - z) < 0.02]
            if len(pts) >= 6:
                xs = [p.x for p in pts]
                ys = [p.y for p in pts]
                legs[side][round(z, 3)] = (
                    0.5 * (min(xs) + max(xs)),
                    0.5 * (min(ys) + max(ys)),
                    0.5 * (max(xs) - min(xs)),
                    0.5 * (max(ys) - min(ys)),
                )
            z += 0.03
        if not legs[side]:
            legs[side][0.5] = (0.13 * side, -0.04, 0.07, 0.08)

    bone_heads: Dict[str, Vector] = {}
    bone_tails: Dict[str, Vector] = {}
    for b in rig.data.bones:
        bone_heads[b.name] = rig.matrix_world @ b.head_local
        bone_tails[b.name] = rig.matrix_world @ b.tail_local

    arms: Dict[int, Dict[str, object]] = {}
    for side, suffix in ((-1, "r"), (1, "l")):
        shoulder = bone_heads.get(f"upperarm_{suffix}", Vector((0.16 * side, -0.03, 1.36)))
        elbow = bone_heads.get(f"lowerarm_{suffix}", Vector((0.33 * side, -0.03, 1.17)))
        wrist = bone_heads.get(f"hand_{suffix}", Vector((0.45 * side, -0.18, 1.05)))
        hand_tip = bone_tails.get(f"hand_{suffix}", wrist + (wrist - elbow) * 0.5)
        arm_pts_side = arm_pts[side]
        arm_core = arm_core_pts[side]

        radii: List[Tuple[float, float]] = []
        for t in (0.05, 0.15, 0.25, 0.35, 0.45, 0.55, 0.65, 0.75, 0.85, 0.93):
            r_vals = []
            for p in arm_core:
                q = project_to_chain(p, shoulder, elbow, wrist)
                if abs(q[1] - t) < 0.055 and q[1] < 0.985:
                    d = (p - q[0]).length
                    if 0.020 < d < 0.095:
                        r_vals.append(d)
            if r_vals:
                r_vals.sort()
                radii.append((t, clamp(r_vals[int(len(r_vals) * 0.62)], 0.030, 0.088)))
        arms[side] = {
            "shoulder": shoulder,
            "elbow": elbow,
            "wrist": wrist,
            "hand_tip": hand_tip,
            "radii": radii,
            "points": arm_pts_side,
        }

    return BodyMetrics(
        height=head_top - ground_z,
        ground_z=ground_z,
        head_top=head_top,
        head_center=head_center,
        eye_positions=eye_positions,
        torso=torso,
        legs=legs,
        arms=arms,
        bone_heads=bone_heads,
        bone_tails=bone_tails,
    )


def sample_arm_center(shoulder: Vector, elbow: Vector, wrist: Vector, t: float) -> Vector:
    """t in [0,1] along shoulder->elbow->wrist polyline."""
    l1 = (elbow - shoulder).length
    l2 = (wrist - elbow).length
    total = l1 + l2
    d = t * total
    if d <= l1:
        return shoulder.lerp(elbow, d / max(l1, 1e-9))
    return elbow.lerp(wrist, (d - l1) / max(l2, 1e-9))


def project_to_chain(p: Vector, shoulder: Vector, elbow: Vector, wrist: Vector) -> Tuple[Vector, float]:
    l1 = (elbow - shoulder).length
    l2 = (wrist - elbow).length
    total = l1 + l2
    best_d = 1e9
    best_q = shoulder
    best_s = 0.0
    for a, b, s0 in ((shoulder, elbow, 0.0), (elbow, wrist, l1)):
        ab = b - a
        seg_len = ab.length
        if seg_len < 1e-9:
            continue
        s = clamp((p - a).dot(ab) / (seg_len * seg_len), 0.0, 1.0)
        q = a + ab * s
        dist = (p - q).length
        if dist < best_d:
            best_d = dist
            best_q = q
            best_s = s0 + s * seg_len
    return best_q, best_s / total


# ---------------------------------------------------------------------------
# Ribbon / box / cylinder primitives
# ---------------------------------------------------------------------------


def ribbon_mesh(
    name: str,
    points: Sequence[Vector],
    widths: Sequence[float],
    normals: Sequence[Vector],
    thickness: float = 0.004,
    smooth: bool = True,
) -> bpy.types.Object:
    """Create a strap ribbon along points; normals give outward surface direction.

    Normals are projected perpendicular to the path tangent and the side vector is
    carried continuously so the ribbon cannot twist or flip between segments.
    """
    n = len(points)
    verts: List[Vector] = []
    prev_side: Optional[Vector] = None
    for i in range(n):
        if i == 0:
            tangent = points[1] - points[0]
        elif i == n - 1:
            tangent = points[-1] - points[-2]
        else:
            tangent = points[i + 1] - points[i - 1]
        tangent.normalize()
        normal = normals[i].copy()
        normal -= tangent * normal.dot(tangent)
        if normal.length < 1e-5:
            if prev_side is not None:
                normal = prev_side.cross(tangent)
            else:
                normal = Vector((0.0, 0.0, 1.0))
            normal -= tangent * normal.dot(tangent)
        if normal.length < 1e-6:
            normal = Vector((1.0, 0.0, 0.0))
        normal.normalize()
        side = tangent.cross(normal)
        if side.length < 1e-6:
            side = prev_side.copy() if prev_side is not None else Vector((1.0, 0.0, 0.0))
        side.normalize()
        if prev_side is not None and side.dot(prev_side) < 0.0:
            side = -side
        prev_side = side.copy()
        half = widths[i] * 0.5
        verts.append(points[i] - side * half)
        verts.append(points[i] + side * half)
    faces: List[Tuple[int, ...]] = []
    for i in range(n - 1):
        a, b, c2, d = i * 2, i * 2 + 1, (i + 1) * 2 + 1, (i + 1) * 2
        faces.append((a, b, c2, d))
    obj = mesh_from_pydata(name, verts, faces, smooth=smooth)
    recalc_normals(obj)
    if thickness > 0:
        add_solidify(obj, thickness, offset=1.0)
    return obj


def box_object(
    name: str,
    size: Tuple[float, float, float],
    matrix: Optional[Matrix] = None,
    bevel: float = 0.0,
    segments: int = 2,
    smooth: bool = False,
) -> bpy.types.Object:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.update()
    for poly in me.polygons:
        poly.use_smooth = smooth
    obj = bpy.data.objects.new(name, me)
    link_object(obj)
    if matrix is not None:
        obj.data.transform(matrix)
        obj.data.update()
    if bevel > 0:
        add_bevel(obj, bevel, segments)
    return obj


def transform_mesh(obj: bpy.types.Object, matrix: Matrix) -> None:
    obj.data.transform(matrix)
    obj.data.update()


def frame_matrix(origin: Vector, outward: Vector, up: Vector = Vector((0.0, 0.0, 1.0))) -> Matrix:
    """Rotation matrix whose local +Y points along outward, +Z along up, +X across."""
    fwd = outward.normalized()
    upv = up.normalized()
    if abs(fwd.dot(upv)) > 0.97:
        upv = Vector((0.0, 1.0, 0.0))
    right = fwd.cross(upv)
    if right.length < 1e-6:
        right = Vector((1.0, 0.0, 0.0))
    right.normalize()
    real_up = right.cross(fwd).normalized()
    m = Matrix.Identity(4)
    m.col[0][:3] = right
    m.col[1][:3] = fwd
    m.col[2][:3] = real_up
    m.col[3][:3] = origin
    return m


def cylinder_object(
    name: str,
    p0: Vector,
    p1: Vector,
    radius0: float,
    radius1: Optional[float] = None,
    segments: int = 12,
    caps: bool = True,
    smooth: bool = True,
) -> bpy.types.Object:
    if radius1 is None:
        radius1 = radius0
    axis = p1 - p0
    length = axis.length
    if length < 1e-9:
        radius1 = radius0
        axis = Vector((0.0, 0.0, 1.0))
        length = 1e-4
    z = axis.normalized()
    x = z.cross(Vector((0.0, 1.0, 0.0)) if abs(z.y) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
    y = z.cross(x).normalized()
    rings = []
    for p, r in ((p0, radius0), (p1, radius1)):
        ring = []
        for i in range(segments):
            a = TAU * i / segments
            ring.append(p + x * (math.cos(a) * r) + y * (math.sin(a) * r))
        rings.append(ring)
    return loft_object(name, rings, smooth=smooth, cap_start=caps, cap_end=caps)


def extrude_polygon_object(
    name: str,
    poly2d: Sequence[Tuple[float, float]],
    z0: float,
    z1: float,
    smooth: bool = False,
) -> bpy.types.Object:
    from mathutils.geometry import tessellate_polygon

    n = len(poly2d)
    verts = [Vector((x, y, z0)) for x, y in poly2d] + [Vector((x, y, z1)) for x, y in poly2d]
    tris = tessellate_polygon([[Vector((x, y, 0.0)) for x, y in poly2d]])
    faces: List[Tuple[int, ...]] = []
    for a, b, c in tris:
        faces.append((a, c, b))
        faces.append((a + n, b + n, c + n))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, j + n, i + n))
    obj = mesh_from_pydata(name, verts, faces, smooth=smooth)
    recalc_normals(obj)
    return obj


def convex_hull_2d(points: Iterable[Tuple[float, float]]) -> List[Tuple[float, float]]:
    pts = sorted(set((round(x, 5), round(y, 5)) for x, y in points))
    if len(pts) <= 2:
        return pts

    def cross(o: Tuple[float, float], a: Tuple[float, float], b: Tuple[float, float]) -> float:
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower: List[Tuple[float, float]] = []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    upper: List[Tuple[float, float]] = []
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def ellipse_ring(
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    z: float,
    segments: int,
    radial_fn: Optional[Callable[[float, float], float]] = None,
    superellipse: float = 2.0,
) -> List[Vector]:
    """Ring around vertical axis. theta=0 points to front (-Y), theta=+90 deg -> +X."""
    out: List[Vector] = []
    for i in range(segments):
        theta = TAU * i / segments
        sx = math.sin(theta)
        sy = -math.cos(theta)
        if superellipse != 2.0:
            p = 2.0 / superellipse
            sx = math.copysign(abs(sx) ** p, sx)
            sy = math.copysign(abs(sy) ** p, sy)
        r_add = radial_fn(theta, z) if radial_fn else 0.0
        out.append(Vector((cx + (rx + r_add) * sx, cy + (ry + r_add) * sy, z)))
    return out


def uv_sphere_parts(center: Vector, radius: float, segments: int = 12, rings: int = 8) -> Tuple[List[Vector], List[Tuple[int, ...]]]:
    verts: List[Vector] = []
    faces: List[Tuple[int, ...]] = []
    # top + rings + bottom
    verts.append(center + Vector((0, 0, radius)))
    for r in range(1, rings):
        phi = math.pi * r / rings
        for s in range(segments):
            th = TAU * s / segments
            verts.append(
                center
                + Vector((math.sin(phi) * math.cos(th) * radius, math.sin(phi) * math.sin(th) * radius, math.cos(phi) * radius))
            )
    verts.append(center + Vector((0, 0, -radius)))
    bottom = len(verts) - 1
    for s in range(segments):
        faces.append((0, 1 + s, 1 + (s + 1) % segments))
    for r in range(rings - 2):
        base0 = 1 + r * segments
        base1 = 1 + (r + 1) * segments
        for s in range(segments):
            s1 = (s + 1) % segments
            faces.append((base0 + s, base1 + s, base1 + s1, base0 + s1))
    base = 1 + (rings - 2) * segments
    for s in range(segments):
        faces.append((bottom, base + (s + 1) % segments, base + s))
    return verts, faces


