"""Procedural hard-surface geometry helpers for the WW1 weapon look-dev builder.

Runs inside Blender's bundled Python. All units are real-world metres.
Blender space: +X right, +Y forward (muzzle), +Z up. The glTF exporter maps
+Y to -Z so exported assets have muzzle -Z, stock +Z, +Y up.
"""

from __future__ import annotations

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

SRC_KEYS = ("wood", "wood2", "blued", "dark_steel", "brass", "leather", "iron", "bore")
SRC_INDEX = {key: idx for idx, key in enumerate(SRC_KEYS)}


def _bevel_rims(bm, bevel, segments=2, min_angle=0.6):
    if bevel <= 0:
        return
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > min_angle]
    if not edges:
        return
    bmesh.ops.bevel(
        bm,
        geom=edges,
        offset=bevel,
        offset_type="OFFSET",
        segments=segments,
        profile=0.5,
        affect="EDGES",
        clamp_overlap=True,
    )


def squircle_points(width, top, bot, power=3.4, segments=24):
    """Closed rounded-rectangle cross-section in the X-Z plane."""
    half_w = width * 0.5
    mid = (top + bot) * 0.5
    half_h = (top - bot) * 0.5
    pts = []
    exponent = 2.0 / power
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        ca = math.cos(angle)
        sa = math.sin(angle)
        x = half_w * math.copysign(abs(ca) ** exponent, ca)
        z = mid + half_h * math.copysign(abs(sa) ** exponent, sa)
        pts.append((x, z))
    return pts


def ellipse_points(width, top, bot, segments=20):
    return squircle_points(width, top, bot, power=2.0, segments=segments)


class NodeBuilder:
    """Accumulates primitives into one bmesh node with per-face source materials."""

    def __init__(self, name: str, pivot=(0.0, 0.0, 0.0), sharp_angle=40.0):
        self.name = name
        self.pivot = Vector(pivot)
        self.bm = bmesh.new()
        self.sharp_angle = math.radians(sharp_angle)

    def _merge(self, bm, mat, smooth=True, recalc=True, sharp=True):
        if recalc:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if sharp:
            for e in bm.edges:
                if len(e.link_faces) == 2:
                    e.smooth = e.calc_face_angle(0.0) <= self.sharp_angle
        tmp = bpy.data.meshes.new("_prim_tmp")
        bm.to_mesh(tmp)
        bm.free()
        prev = len(self.bm.faces)
        self.bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
        self.bm.faces.ensure_lookup_table()
        mat_idx = SRC_INDEX[mat]
        for face in self.bm.faces[prev:]:
            face.material_index = mat_idx
            face.smooth = smooth

    def add_box(self, mat, center, size, bevel=0.002, segments=2, rot=None):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        if bevel > 0:
            bmesh.ops.bevel(
                bm,
                geom=list(bm.edges),
                offset=bevel,
                offset_type="OFFSET",
                segments=segments,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        if rot is not None:
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=rot, verts=bm.verts)
        bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
        self._merge(bm, mat)

    def add_cyl(self, mat, p0, p1, r0, r1=None, segs=20, bevel=0.0, bevel_segs=2, caps=True):
        p0 = Vector(p0)
        p1 = Vector(p1)
        axis = p1 - p0
        length = axis.length
        if length <= 1e-9:
            return
        if r1 is None:
            r1 = r0
        bm = bmesh.new()
        bmesh.ops.create_cone(
            bm,
            cap_ends=caps,
            cap_tris=False,
            segments=segs,
            radius1=r0,
            radius2=r1,
            depth=length,
        )
        if bevel > 0 and caps:
            _bevel_rims(bm, bevel, bevel_segs)
        quat = Vector((0, 0, 1)).rotation_difference(axis.normalized())
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=quat.to_matrix(), verts=bm.verts)
        bmesh.ops.translate(bm, vec=(p0 + p1) * 0.5, verts=bm.verts)
        self._merge(bm, mat)

    def add_sphere(self, mat, center, radius, u_segs=16, v_segs=10, scale=(1.0, 1.0, 1.0)):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=u_segs, v_segments=v_segs, radius=radius)
        if scale != (1.0, 1.0, 1.0):
            bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
        bmesh.ops.translate(bm, vec=Vector(center), verts=bm.verts)
        self._merge(bm, mat)

    def add_lathe_y(self, mat, profile, segs=24, x0=0.0, z0=0.0, smooth=True):
        """Revolve a (y, radius) profile around the line x=x0, z=z0 parallel to Y."""
        bm = bmesh.new()
        rings = []
        for y, radius in profile:
            if radius <= 1e-6:
                rings.append([bm.verts.new((x0, y, z0))])
            else:
                ring = []
                for j in range(segs):
                    a = 2.0 * math.pi * j / segs
                    ring.append(bm.verts.new((x0 + radius * math.cos(a), y, z0 + radius * math.sin(a))))
                rings.append(ring)
        for i in range(len(rings) - 1):
            ra, rb = rings[i], rings[i + 1]
            if len(ra) == 1 and len(rb) == 1:
                continue
            if len(ra) == 1:
                for j in range(segs):
                    bm.faces.new((ra[0], rb[j], rb[(j + 1) % segs]))
            elif len(rb) == 1:
                for j in range(segs):
                    bm.faces.new((ra[j], ra[(j + 1) % segs], rb[0]))
            else:
                for j in range(segs):
                    bm.faces.new((ra[j], ra[(j + 1) % segs], rb[(j + 1) % segs], rb[j]))
        self._merge(bm, mat, smooth=smooth)

    def add_loft_y(self, mat, sections, cap_start=True, cap_end=True, smooth=True):
        """Loft cross-sections along Y. sections: [(y, [(x, z), ...]), ...]."""
        bm = bmesh.new()
        rings = []
        for y, pts in sections:
            rings.append([bm.verts.new((x, y, z)) for x, z in pts])
        n = len(rings[0])
        for i in range(len(rings) - 1):
            ra, rb = rings[i], rings[i + 1]
            for j in range(n):
                bm.faces.new((ra[j], ra[(j + 1) % n], rb[(j + 1) % n], rb[j]))
        if cap_start:
            bm.faces.new(tuple(reversed(rings[0])))
        if cap_end:
            bm.faces.new(tuple(rings[-1]))
        self._merge(bm, mat, smooth=smooth)

    def add_extrude_x(self, mat, outline_yz, x0, x1, bevel=0.0, segments=2, smooth=True):
        """Extrude a closed (y, z) outline between planes x=x0 and x=x1."""
        bm = bmesh.new()
        side_a = [bm.verts.new((x0, y, z)) for y, z in outline_yz]
        side_b = [bm.verts.new((x1, y, z)) for y, z in outline_yz]
        n = len(outline_yz)
        for j in range(n):
            bm.faces.new((side_a[j], side_a[(j + 1) % n], side_b[(j + 1) % n], side_b[j]))
        bm.faces.new(tuple(reversed(side_a)))
        bm.faces.new(tuple(side_b))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0:
            bmesh.ops.bevel(
                bm,
                geom=list(bm.edges),
                offset=bevel,
                offset_type="OFFSET",
                segments=segments,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        self._merge(bm, mat, smooth=smooth)

    def add_loft_z(self, mat, sections, cap_start=True, cap_end=True, smooth=True):
        """Loft cross-sections along Z. sections: [(z, [(x, y), ...]), ...]."""
        bm = bmesh.new()
        rings = []
        for z, pts in sections:
            rings.append([bm.verts.new((x, y, z)) for x, y in pts])
        n = len(rings[0])
        for i in range(len(rings) - 1):
            ra, rb = rings[i], rings[i + 1]
            for j in range(n):
                bm.faces.new((ra[j], ra[(j + 1) % n], rb[(j + 1) % n], rb[j]))
        if cap_start:
            bm.faces.new(tuple(reversed(rings[0])))
        if cap_end:
            bm.faces.new(tuple(rings[-1]))
        self._merge(bm, mat, smooth=smooth)

    def add_extrude_y(self, mat, outline_xz, y0, y1, bevel=0.0, segments=2, smooth=True):
        """Extrude a closed (x, z) outline between planes y=y0 and y=y1."""
        bm = bmesh.new()
        ring_a = [bm.verts.new((x, y0, z)) for x, z in outline_xz]
        ring_b = [bm.verts.new((x, y1, z)) for x, z in outline_xz]
        n = len(outline_xz)
        for j in range(n):
            bm.faces.new((ring_a[j], ring_a[(j + 1) % n], ring_b[(j + 1) % n], ring_b[j]))
        bm.faces.new(tuple(reversed(ring_a)))
        bm.faces.new(tuple(ring_b))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0:
            bmesh.ops.bevel(
                bm,
                geom=list(bm.edges),
                offset=bevel,
                offset_type="OFFSET",
                segments=segments,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        self._merge(bm, mat, smooth=smooth)

    def add_extrude_z(self, mat, outline_xy, z0, z1, bevel=0.0, segments=2, smooth=True):
        bm = bmesh.new()
        ring_a = [bm.verts.new((x, y, z0)) for x, y in outline_xy]
        ring_b = [bm.verts.new((x, y, z1)) for x, y in outline_xy]
        n = len(outline_xy)
        for j in range(n):
            bm.faces.new((ring_a[j], ring_a[(j + 1) % n], ring_b[(j + 1) % n], ring_b[j]))
        bm.faces.new(tuple(reversed(ring_a)))
        bm.faces.new(tuple(ring_b))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0:
            bmesh.ops.bevel(
                bm,
                geom=list(bm.edges),
                offset=bevel,
                offset_type="OFFSET",
                segments=segments,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
        self._merge(bm, mat, smooth=smooth)

    def add_tube(self, mat, points, radius_fn, segs=10, caps=True):
        """Sweep a circular cross-section along a polyline (list of Vector)."""
        pts = [Vector(p) for p in points]
        bm = bmesh.new()
        rings = []
        prev_normal = None
        for i, p in enumerate(pts):
            if i == 0:
                tangent = (pts[1] - pts[0]).normalized()
            elif i == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                tangent = (pts[i + 1] - pts[i - 1]).normalized()
            if prev_normal is None:
                ref = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
                normal = tangent.cross(ref).normalized()
            else:
                normal = (prev_normal - tangent * prev_normal.dot(tangent)).normalized()
            binormal = tangent.cross(normal).normalized()
            prev_normal = normal
            t = i / (len(pts) - 1)
            radius = radius_fn(t) if callable(radius_fn) else radius_fn
            ring = []
            for j in range(segs):
                a = 2.0 * math.pi * j / segs
                ring.append(bm.verts.new(p + (normal * math.cos(a) + binormal * math.sin(a)) * radius))
            rings.append(ring)
        for i in range(len(rings) - 1):
            ra, rb = rings[i], rings[i + 1]
            for j in range(segs):
                bm.faces.new((ra[j], ra[(j + 1) % segs], rb[(j + 1) % segs], rb[j]))
        if caps:
            bm.faces.new(tuple(reversed(rings[0])))
            bm.faces.new(tuple(rings[-1]))
        self._merge(bm, mat)

    def add_ribbon(self, mat, points, width, thickness, width_axis=(0, 1, 0), closed=False):
        """Sweep a flat rectangular strap along a polyline."""
        pts = [Vector(p) for p in points]
        waxis = Vector(width_axis).normalized()
        bm = bmesh.new()
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                tangent = (pts[1] - pts[0]).normalized()
            elif i == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                tangent = (pts[i + 1] - pts[i - 1]).normalized()
            side = (waxis - tangent * waxis.dot(tangent)).normalized()
            normal = tangent.cross(side).normalized()
            hw = width * 0.5
            ht = thickness * 0.5
            corners = [
                p + side * hw + normal * ht,
                p - side * hw + normal * ht,
                p - side * hw - normal * ht,
                p + side * hw - normal * ht,
            ]
            rings.append([bm.verts.new(c) for c in corners])
        count = len(rings) if closed else len(rings) - 1
        for i in range(count):
            ra = rings[i]
            rb = rings[(i + 1) % len(rings)]
            for j in range(4):
                bm.faces.new((ra[j], ra[(j + 1) % 4], rb[(j + 1) % 4], rb[j]))
        if not closed:
            bm.faces.new(tuple(reversed(rings[0])))
            bm.faces.new(tuple(rings[-1]))
        self._merge(bm, mat)

    def add_torus(self, mat, center, axis, major_r, minor_r, major_segs=20, minor_segs=8, scale=(1.0, 1.0)):
        axis = Vector(axis).normalized()
        center = Vector(center)
        ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        u = axis.cross(ref).normalized()
        v = axis.cross(u).normalized()
        bm = bmesh.new()
        rings = []
        for i in range(major_segs):
            a = 2.0 * math.pi * i / major_segs
            radial = u * math.cos(a) * scale[0] + v * math.sin(a) * scale[1]
            ring_center = center + radial * major_r
            rdir = radial.normalized()
            ring = []
            for j in range(minor_segs):
                b = 2.0 * math.pi * j / minor_segs
                ring.append(bm.verts.new(ring_center + rdir * (minor_r * math.cos(b)) + axis * (minor_r * math.sin(b))))
            rings.append(ring)
        for i in range(major_segs):
            ra = rings[i]
            rb = rings[(i + 1) % major_segs]
            for j in range(minor_segs):
                bm.faces.new((ra[j], ra[(j + 1) % minor_segs], rb[(j + 1) % minor_segs], rb[j]))
        self._merge(bm, mat)

    def add_screw(self, mat, center, axis, radius, height=0.0025, slot_rot=0.0, segs=14):
        axis = Vector(axis).normalized()
        center = Vector(center)
        self.add_cyl(mat, center, center + axis * height, radius, radius, segs=segs, bevel=0.0006, bevel_segs=1)
        # dark slot recess across the screw head
        slot_dir = Vector((math.cos(slot_rot), math.sin(slot_rot), 0.0))
        slot_dir = (slot_dir - axis * slot_dir.dot(axis))
        if slot_dir.length < 1e-5:
            slot_dir = Vector((1, 0, 0))
        slot_dir.normalize()
        side = axis.cross(slot_dir).normalized()
        rot = Matrix((slot_dir, side, axis)).transposed()
        self.add_box("bore", center + axis * (height - 0.0002), (radius * 1.9, max(radius * 0.26, 0.0009), 0.0012), bevel=0.0002, segments=1, rot=rot)

    def tri_estimate(self):
        return sum(max(len(f.verts) - 2, 1) for f in self.bm.faces)

    def to_object(self, src_materials):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name + "_mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()
        for key in SRC_KEYS:
            mesh.materials.append(src_materials[key])
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        pivot = self.pivot
        mesh.transform(Matrix.Translation(-pivot))
        obj.location = pivot
        return obj


def catmull_rom(points, samples_per_segment=8):
    pts = [Vector(p) for p in points]
    if len(pts) < 2:
        return pts
    ext = [pts[0] + (pts[0] - pts[1])] + pts + [pts[-1] + (pts[-1] - pts[-2])]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(samples_per_segment):
            t = s / samples_per_segment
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
    out.append(pts[-1])
    return out
