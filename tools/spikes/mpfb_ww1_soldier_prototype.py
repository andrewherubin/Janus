"""Spike-only Blender/MPFB2 prototype for a WW1 British soldier blockout.

Run inside Blender 4.2+ with the MPFB extension and the makehuman_system_assets
pack installed:
  blender --background --python tools/spikes/mpfb_ww1_soldier_prototype.py -- \
      --out <dir> --pbr <polyhaven_1k_jpg_dir>

Not a production asset generator. It validates the MPFB base body, game_engine
rig (53 bones with fingers), CC0 PBR material binding and glTF export path.
"""
from __future__ import annotations

import argparse
import math
import os
import sys
import importlib

import bmesh
import bpy
from mathutils import Matrix, Vector


def dynamic_import(absolute_package_str: str, key: str):
    for amod in sys.modules:
        if amod.endswith(absolute_package_str):
            return getattr(importlib.import_module(amod), key)
    raise ValueError(f"module not found: {absolute_package_str}")


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    parser.add_argument("--pbr", required=True)
    return parser.parse_args(argv)


ARGS = parse_args()
OS = os
PBR = ARGS.pbr
OUT = ARGS.out
HAS_PBR = all(OS.path.exists(OS.path.join(PBR, name)) for name in (
    "poly_wool_herringbone_diff.jpg",
    "brown_leather_diff.jpg",
    "fabric_pattern_07_col_2_diff.jpg",
    "green_metal_rust_diff.jpg",
))

HumanService = dynamic_import("mpfb.services.humanservice", "HumanService")
AssetService = dynamic_import("mpfb.services.assetservice", "AssetService")
ExportService = dynamic_import("mpfb.services.exportservice", "ExportService")
ObjectService = dynamic_import("mpfb.services.objectservice", "ObjectService")
TargetService = dynamic_import("mpfb.services.targetservice", "TargetService")
HumanObjectProperties = dynamic_import("mpfb.entities.objectproperties", "HumanObjectProperties")


def make_tinted(src: str, dst: str, tint: tuple[float, float, float]) -> str:
    img = bpy.data.images.load(src)
    px = list(img.pixels)
    tr, tg, tb = tint
    for i in range(0, len(px), 4):
        px[i] = min(1.0, px[i] * tr)
        px[i + 1] = min(1.0, px[i + 1] * tg)
        px[i + 2] = min(1.0, px[i + 2] * tb)
    out = bpy.data.images.new(OS.path.basename(dst), img.size[0], img.size[1], alpha=False)
    out.pixels = px
    out.filepath_raw = dst
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(img)
    return dst


def make_pbr(name: str, diff: str, nor: str, rough: str, tint=None, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metallic
    if tint is not None:
        base = make_tinted(OS.path.join(PBR, diff), OS.path.join(PBR, name + "_diff_tint.png"), tint)
    else:
        base = OS.path.join(PBR, diff)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(base)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    ntex = nt.nodes.new("ShaderNodeTexImage")
    ntex.image = bpy.data.images.load(OS.path.join(PBR, nor))
    ntex.image.colorspace_settings.name = "Non-Color"
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    rtex = nt.nodes.new("ShaderNodeTexImage")
    rtex.image = bpy.data.images.load(OS.path.join(PBR, rough))
    rtex.image.colorspace_settings.name = "Non-Color"
    nt.links.new(rtex.outputs["Color"], bsdf.inputs["Roughness"])
    return mat


def set_active(obj) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def wsum(weights: dict[str, float], prefixes: list[str]) -> float:
    return sum(val for k, val in weights.items() if any(k == p or k.startswith(p) for p in prefixes))


def vertex_weights(obj) -> list[dict[str, float]]:
    gnames = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        d = {}
        for ge in v.groups:
            if ge.weight > 0.0001:
                d[gnames.get(ge.group, "")] = ge.weight
        out.append(d)
    return out


def max_weights(ws: list[dict[str, float]]) -> dict[str, float]:
    w: dict[str, float] = {}
    for d in ws:
        for k, val in d.items():
            w[k] = max(w.get(k, 0.0), val)
    return w


def shell_from_body(basemesh, rig, name: str, keep_fn, offset: float, mat, solidify: float):
    obj = basemesh.copy()
    obj.data = basemesh.data.copy()
    obj.name = name
    obj.data.name = name
    bpy.context.scene.collection.objects.link(obj)
    for mod in list(obj.modifiers):
        if mod.type in ("MASK", "SUBSURF"):
            obj.modifiers.remove(mod)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    weights = vertex_weights(obj)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    kill = []
    for f in bm.faces:
        c = Vector((0.0, 0.0, 0.0))
        for v in f.verts:
            c += v.co
        c /= len(f.verts)
        if not keep_fn(c, [weights[v.index] for v in f.verts]):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    if solidify > 0:
        mod = obj.modifiers.new("Solidify", "SOLIDIFY")
        mod.thickness = solidify
        mod.offset = -1.0
        set_active(obj)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for mod in obj.modifiers:
        if mod.type == "ARMATURE":
            mod.name = "Armature"
            mod.object = rig
    return obj


def link_bone(obj, rig, bone: str, mat=None, smooth: bool = True) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    if mat is not None:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    vg = obj.vertex_groups.new(name=bone)
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True


def new_obj_from_bm(name: str, bm, rig, bone: str, mat, smooth: bool = True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    link_bone(obj, rig, bone, mat, smooth)
    return obj


def ellipse_ring_bm(bm, cx, cy, rx, ry, z, height, thick, n=36) -> None:
    outer0, outer1, inner0, inner1 = [], [], [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        sx, sy = math.sin(a), -math.cos(a)
        outer0.append(bm.verts.new((cx + (rx + thick) * sx, cy + (ry + thick) * sy, z - height / 2)))
        outer1.append(bm.verts.new((cx + (rx + thick) * sx, cy + (ry + thick) * sy, z + height / 2)))
        inner0.append(bm.verts.new((cx + rx * sx, cy + ry * sy, z - height / 2)))
        inner1.append(bm.verts.new((cx + rx * sx, cy + ry * sy, z + height / 2)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((outer0[i], outer0[j], outer1[j], outer1[i]))
        bm.faces.new((inner0[j], inner0[i], inner1[i], inner1[j]))
        bm.faces.new((outer1[i], outer1[j], inner1[j], inner1[i]))
        bm.faces.new((outer0[j], outer0[i], inner0[i], inner0[j]))


def main() -> None:
    OS.makedirs(OUT, exist_ok=True)
    basemesh = HumanService.create_human()
    for key, val in (("african", 0.0), ("asian", 0.0), ("caucasian", 1.0), ("gender", 0.0),
                     ("age", 0.62), ("muscle", 0.64), ("weight", 0.50), ("height", 0.58),
                     ("proportions", 0.55)):
        HumanObjectProperties.set_value(key, val, entity_reference=basemesh)
    TargetService.reapply_macro_details(basemesh)
    TargetService.bake_targets(basemesh)
    skin_path = AssetService.find_asset_absolute_path("middleage_caucasian_male.mhmat", asset_subdir="skins")
    HumanService.set_character_skin(skin_path, basemesh, skin_type="GAMEENGINE")
    rig = HumanService.add_builtin_rig(basemesh, "game_engine")
    for subdir, fname, atype in (
        ("eyes", "low-poly.mhclo", "Eyes"),
        ("eyebrows", "eyebrow001.mhclo", "Eyebrows"),
        ("eyelashes", "eyelashes01.mhclo", "Eyelashes"),
    ):
        path = AssetService.find_asset_absolute_path(fname, asset_subdir=subdir)
        if path:
            HumanService.add_mhclo_asset(path, basemesh, asset_type=atype, material_type="GAMEENGINE")

    if HAS_PBR:
        mat_wool = make_pbr("spike_wool_khaki", "poly_wool_herringbone_diff.jpg", "poly_wool_herringbone_nor_gl.jpg",
                            "poly_wool_herringbone_rough.jpg", tint=(1.12, 0.94, 0.64))
        mat_puttee = make_pbr("spike_puttee", "poly_wool_herringbone_diff.jpg", "poly_wool_herringbone_nor_gl.jpg",
                              "poly_wool_herringbone_rough.jpg", tint=(0.95, 0.86, 0.62))
        mat_webbing = make_pbr("spike_webbing", "fabric_pattern_07_col_2_diff.jpg", "fabric_pattern_07_nor_gl.jpg",
                               "fabric_pattern_07_rough.jpg", tint=(0.86, 0.84, 0.58))
        mat_webbing_dark = make_pbr("spike_webbing_dark", "fabric_pattern_07_col_2_diff.jpg",
                                    "fabric_pattern_07_nor_gl.jpg", "fabric_pattern_07_rough.jpg",
                                    tint=(0.62, 0.60, 0.42))
        mat_leather = make_pbr("spike_leather", "brown_leather_diff.jpg", "brown_leather_nor_gl.jpg",
                               "brown_leather_rough.jpg")
        mat_helmet = make_pbr("spike_helmet_green", "green_metal_rust_diff.jpg", "green_metal_rust_nor_gl.jpg",
                              "green_metal_rust_rough.jpg", tint=(0.95, 1.02, 0.72), metallic=0.25)
    else:
        mat_wool = bpy.data.materials.new("spike_wool_khaki")
        mat_puttee = mat_webbing = mat_webbing_dark = mat_leather = mat_helmet = mat_wool

    body_idx = next((g.index for g in basemesh.vertex_groups if g.name == "body"), -1)
    bodyverts = []
    for v in basemesh.data.vertices:
        if any(ge.group == body_idx and ge.weight > 0.5 for ge in v.groups):
            bodyverts.append(v)
    z_top = max(v.co.z for v in bodyverts)
    head_ys = [v.co.y for v in bodyverts if v.co.z > z_top - 0.12]
    head_y = sum(head_ys) / len(head_ys)
    print(f"SPIKE body z_top={z_top:.3f} head_y={head_y:.3f} bodyverts={len(bodyverts)}")

    def keep_tunic(c, ws):
        w = max_weights(ws)
        if wsum(w, ["body"]) < 0.5 or c.z < 0.74 or c.z > 1.535:
            return False
        if wsum(w, ["head", "neck_01"]) > 0.25 and c.z > 1.46:
            return False
        if wsum(w, ["hand_l", "hand_r", "index_0", "middle_0", "pinky_0", "ring_0", "thumb_0"]) > 0.30:
            return False
        return True

    def keep_breeches(c, ws):
        w = max_weights(ws)
        if wsum(w, ["body"]) < 0.5 or c.z < 0.43 or c.z > 1.03:
            return False
        return wsum(w, ["spine", "clavicle", "upperarm", "lowerarm", "hand"]) <= 0.35

    def keep_puttees(c, ws):
        w = max_weights(ws)
        if wsum(w, ["body"]) < 0.5 or c.z < 0.115 or c.z > 0.465:
            return False
        return wsum(w, ["calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r"]) >= 0.25

    def keep_boots(c, ws):
        w = max_weights(ws)
        if wsum(w, ["body"]) < 0.5 or c.z > 0.125:
            return False
        return wsum(w, ["foot_l", "foot_r", "ball_l", "ball_r"]) >= 0.4

    def keep_body(c, ws):
        w = max_weights(ws)
        if wsum(w, ["body"]) < 0.5:
            return False
        if wsum(w, ["head"]) > 0.35 and c.z > 1.44:
            return True
        if wsum(w, ["neck_01"]) > 0.35 and c.z > 1.50:
            return True
        return wsum(w, ["hand_l", "hand_r", "index_0", "middle_0", "pinky_0", "ring_0", "thumb_0"]) > 0.5

    tunic = shell_from_body(basemesh, rig, "Tunic", keep_tunic, 0.026, mat_wool, 0.006)
    shell_from_body(basemesh, rig, "Breeches", keep_breeches, 0.020, mat_wool, 0.005)
    puttees = shell_from_body(basemesh, rig, "Puttees", keep_puttees, 0.015, mat_puttee, 0.004)
    shell_from_body(basemesh, rig, "Boots", keep_boots, 0.012, mat_leather, 0.005)

    weights = vertex_weights(basemesh)
    bm = bmesh.new()
    bm.from_mesh(basemesh.data)
    kill = []
    for f in bm.faces:
        c = Vector((0.0, 0.0, 0.0))
        for v in f.verts:
            c += v.co
        c /= len(f.verts)
        if not keep_body(c, [weights[v.index] for v in f.verts]):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(basemesh.data)
    bm.free()
    basemesh.data.update()

    z_helmet_base = z_top - 0.045
    seg = 40
    profile = [
        (0.0001, 0.140), (0.030, 0.137), (0.060, 0.128), (0.090, 0.108), (0.110, 0.082),
        (0.121, 0.052), (0.124, 0.025), (0.134, 0.008), (0.158, -0.012), (0.170, -0.024),
        (0.168, -0.029), (0.155, -0.020), (0.130, -0.004), (0.1215, 0.012), (0.118, 0.040),
        (0.108, 0.075), (0.088, 0.103), (0.058, 0.123), (0.030, 0.131), (0.0001, 0.135),
    ]
    bm = bmesh.new()
    rings = []
    cy = head_y + 0.005
    for r, z in profile:
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ring.append(bm.verts.new((r * math.cos(a), cy + r * math.sin(a), z_helmet_base + z)))
        rings.append(ring)
    bm.verts.ensure_lookup_table()
    for ri in range(len(rings)):
        r0 = rings[ri]
        r1 = rings[(ri + 1) % len(rings)]
        for i in range(seg):
            j = (i + 1) % seg
            try:
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            except ValueError:
                pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    new_obj_from_bm("BrodieHelmet", bm, rig, "head", mat_helmet)

    def torso_at(z: float):
        xs, ys = [], []
        for v in tunic.data.vertices:
            if abs(v.co.z - z) < 0.035 and abs(v.co.x) < 0.24:
                xs.append(v.co.x)
                ys.append(v.co.y)
        if not xs:
            return (0.0, 0.0, 0.18, 0.13)
        return (0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys)),
                0.5 * (max(xs) - min(xs)), 0.5 * (max(ys) - min(ys)))

    belt_z = 1.045
    bcx, bcy, brx, bry = torso_at(belt_z)
    bm = bmesh.new()
    ellipse_ring_bm(bm, bcx, bcy, brx + 0.004, bry + 0.004, belt_z, 0.055, 0.010)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    new_obj_from_bm("WebbingBelt", bm, rig, "spine_02", mat_webbing_dark)

    bm = bmesh.new()
    for theta_deg in (-52, -22, 22, 52):
        th = math.radians(theta_deg)
        sx, sy = math.sin(th), -math.cos(th)
        px = bcx + (brx + 0.036) * sx
        py = bcy + (bry + 0.036) * sy
        mat = Matrix.Translation((px, py, belt_z - 0.02)) @ Matrix.Rotation(-th, 4, "Z")
        w, d, h = 0.082, 0.046, 0.115
        res = bmesh.ops.create_cube(bm, size=1.0)
        vs = res["verts"]
        bmesh.ops.scale(bm, vec=(w, d, h), verts=vs)
        res2 = bmesh.ops.create_cube(bm, size=1.0)
        vs2 = res2["verts"]
        bmesh.ops.scale(bm, vec=(w * 1.06, d * 1.18, 0.055), verts=vs2)
        for v in vs2:
            v.co.z += h * 0.34
        for v in vs + vs2:
            v.co = mat @ v.co
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    new_obj_from_bm("WebbingPouches", bm, rig, "spine_02", mat_webbing, smooth=False)

    def add_strap(name: str, side: int):
        cu = bpy.data.curves.new(name, "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = 0.011
        cu.bevel_resolution = 2
        cu.resolution_u = 4
        sp = cu.splines.new("NURBS")
        sx = side * 0.078
        fx, fy = bcx + side * (brx * 0.48), bcy - bry - 0.028
        bx, by = bcx + side * (brx * 0.46), bcy + bry + 0.028
        pts = [
            (fx, fy, belt_z + 0.01), (sx, bcy - bry - 0.030, belt_z + 0.17),
            (sx, bcy - bry - 0.024, belt_z + 0.33), (sx, bcy - bry * 0.55, belt_z + 0.455),
            (sx, bcy, belt_z + 0.495), (sx, bcy + bry * 0.55, belt_z + 0.455),
            (sx, bcy + bry + 0.022, belt_z + 0.33), (sx, bcy + bry + 0.030, belt_z + 0.17),
            (bx, by, belt_z + 0.01),
        ]
        sp.points.add(len(pts) - 1)
        for i, p in enumerate(pts):
            sp.points[i].co = (p[0], p[1], p[2], 1.0)
        sp.use_endpoint_u = True
        obj = bpy.data.objects.new(name, cu)
        bpy.context.scene.collection.objects.link(obj)
        set_active(obj)
        bpy.ops.object.convert(target="MESH")
        obj = bpy.context.view_layer.objects.active
        link_bone(obj, rig, "spine_02", mat_webbing_dark)
        return obj

    add_strap("WebbingStrapL", -1)
    add_strap("WebbingStrapR", 1)

    leg_pts = [v.co.copy() for v in puttees.data.vertices]
    for side in (-1, 1):
        for bz in (0.17, 0.24, 0.31, 0.38, 0.43):
            pts = [p for p in leg_pts if abs(p.z - bz) < 0.02 and (p.x * side) > 0.01]
            if not pts:
                continue
            cx2 = 0.5 * (min(p.x for p in pts) + max(p.x for p in pts))
            cy2 = 0.5 * (min(p.y for p in pts) + max(p.y for p in pts))
            rx2 = 0.5 * (max(p.x for p in pts) - min(p.x for p in pts)) + 0.004
            ry2 = 0.5 * (max(p.y for p in pts) - min(p.y for p in pts)) + 0.004
            bm = bmesh.new()
            ellipse_ring_bm(bm, cx2, cy2, rx2 - 0.004, ry2 - 0.004, bz, 0.018, 0.012, n=18)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            new_obj_from_bm("PutteeBand", bm, rig, "calf_l" if side < 0 else "calf_r", mat_webbing_dark)

    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH" and obj.parent is not None:
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    print(f"SPIKE scene tris={total} objects={len([o for o in bpy.context.scene.objects if o.type == 'MESH' and o.parent is not None])}")

    export_root = ExportService.create_character_copy(basemesh, name_suffix="_export")
    export_basemesh = ObjectService.find_object_of_type_amongst_nearest_relatives(export_root, "Basemesh")
    ExportService.bake_modifiers_remove_helpers(
        export_basemesh, bake_masks=True, bake_subdiv=True, remove_helpers=True, also_proxy=True)
    bpy.ops.object.select_all(action="DESELECT")
    export_root.select_set(True)
    for child in ObjectService.get_list_of_children(export_root):
        child.select_set(True)
    bpy.context.view_layer.objects.active = export_root
    out_path = OS.path.join(OUT, "mpfb_ww1_kit.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True, export_yup=True,
        export_apply=True, export_animations=False, export_skins=True, export_morph=False,
        export_materials="EXPORT", export_image_format="AUTO")
    print(f"SPIKE wrote {out_path} bytes={OS.path.getsize(out_path)}")


main()
