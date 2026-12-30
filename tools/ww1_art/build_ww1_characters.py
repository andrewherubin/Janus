"""Headless Blender generator for the WW1 Gate 1 look-dev hero soldiers.

Usage (from repo root):
  blender --background --python tools/ww1_art/build_ww1_characters.py -- \
      --faction all --out game/assets/ww1/characters \
      --cache C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_char_cache/polyhaven

Requires Blender 4.2 LTS with MPFB2 2.0.18 and the MakeHuman CC0 system assets
installed in the user Blender profile. All output textures/GLBs/manifests are
written under `--out/<faction>/`.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import struct
import sys
import time
from typing import Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from bl_ext.user_default.mpfb.services.assetservice import AssetService
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService
from bl_ext.user_default.mpfb.entities.objectproperties import HumanObjectProperties

import common
import gear
import garments
import materials
from common import (
    BodyMetrics,
    WeightSampler,
    add_solidify,
    apply_modifier,
    clamp,
    ensure_armature,
    gauss,
    join_objects,
    lerp,
    log,
    mesh_from_pydata,
    normalize_weight_dict,
    recalc_normals,
    set_active,
    set_vertex_weights,
    smoothstep,
    tri_count,
)
from garments import BuildContext, TunicParams, TunicSurface
from materials import HavenTextures, ZoneMaterial

GEN_VERSION = "ww1-char-lookdev-1.2"

FACTION_SPECS: Dict[str, dict] = {
    "british": {
        "slug": "british_rifleman",
        "title": "British 1916 rifleman (1902 Pattern Service Dress)",
        "macros": {"gender": 0.0, "age": 0.60, "muscle": 0.63, "weight": 0.52, "height": 0.56, "proportions": 0.55, "african": 0.0, "asian": 0.0, "caucasian": 1.0},
        "skin_file": "middleage_caucasian_male.mhmat",
        "skin_tint": "#b6a997",
        "eye_file": "low-poly.mhclo",
        "brow_file": "eyebrow001.mhclo",
        "lash_file": "eyelashes01.mhclo",
        "hair_tint": "#3a2d21",
        "skin_grime": 0.34,
        "stubble": 0.36,
        "body_targets": [("measure-upperarm-length-incr", 0.50), ("measure-lowerarm-length-incr", 0.50)],
        "face_targets": [
            ("head-square", 0.55), ("chin-width-incr", 0.45), ("chin-prominent-incr", 0.25),
            ("nose-hump-incr", 0.55), ("nose-scale-horiz-incr", 0.30), ("nose-width2-incr", 0.25),
            ("l-cheek-bones-incr", 0.35), ("r-cheek-bones-incr", 0.35),
            ("forehead-temple-incr", 0.30), ("r-eye-bag-incr", 0.30),
            ("mouth-upperlip-volume-decr", 0.25),
        ],
        "face": {"lip_hex": "#7d564e", "cheek_red": 0.20, "eye_bag": 0.26, "moustache": 0.68, "scar": 0.65},
        "brow_highlight": "#6d5842",
        "lash_tint": "#211913",
    },
    "german": {
        "slug": "german_rifleman",
        "title": "German 1916 infantryman (M1910/15 feldgrau)",
        "macros": {"gender": 0.0, "age": 0.44, "muscle": 0.66, "weight": 0.51, "height": 0.595, "proportions": 0.52, "african": 0.0, "asian": 0.0, "caucasian": 1.0},
        "skin_file": "young_caucasian_male2.mhmat",
        "skin_tint": "#afa497",
        "eye_file": "low-poly.mhclo",
        "brow_file": "eyebrow004.mhclo",
        "lash_file": "eyelashes01.mhclo",
        "hair_tint": "#40332a",
        "skin_grime": 0.36,
        "stubble": 0.30,
        "body_targets": [("measure-upperarm-length-incr", 0.50), ("measure-lowerarm-length-incr", 0.50)],
        "face_targets": [
            ("head-oval", 0.45), ("chin-prominent-incr", 0.45), ("chin-height-incr", 0.25),
            ("l-cheek-volume-decr", 0.35), ("r-cheek-volume-decr", 0.35),
            ("l-cheek-bones-incr", 0.35), ("r-cheek-bones-incr", 0.35),
            ("nose-scale-depth-incr", 0.35), ("nose-scale-vert-incr", 0.30),
            ("l-ear-wing-incr", 0.35), ("r-ear-wing-incr", 0.35),
            ("mouth-upperlip-volume-decr", 0.30), ("forehead-trans-forward", 0.20),
        ],
        "face": {"lip_hex": "#7a544c", "cheek_red": 0.14, "eye_bag": 0.14, "moustache": 0.42, "scar": 0.0},
        "brow_highlight": "#6a5440",
        "lash_tint": "#221a14",
    },
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--faction", default="all", choices=["all", "british", "german"])
    ap.add_argument("--out", required=True)
    ap.add_argument("--cache", required=True)
    ap.add_argument("--no-fp-arms", action="store_true")
    ap.add_argument("--preview", action="store_true", help="skip Cycles bake/LODs; export flat-colour LOD0 for fast silhouette iteration")
    return ap.parse_args(argv)


def clear_scene() -> None:
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.images, bpy.data.node_groups):
        for item in list(coll):
            if item.users == 0:
                try:
                    coll.remove(item)
                except Exception:
                    pass
    # remove stray default primitives that can survive in some Blender states
    for o in list(bpy.data.objects):
        if o.name.lower().startswith(("icosphere", "cube", "sphere")):
            bpy.data.objects.remove(o, do_unlink=True)
    materials._IMAGE_CACHE.clear()
    bpy.context.scene.render.engine = "CYCLES"


def setup_mpfb_human(spec: dict) -> Tuple[bpy.types.Object, bpy.types.Object, Dict[str, str], Dict[str, bpy.types.Object]]:
    basemesh = HumanService.create_human()
    for key, val in spec["macros"].items():
        HumanObjectProperties.set_value(key, val, entity_reference=basemesh)
    TargetService.reapply_macro_details(basemesh)
    # distinct facial structure per faction via MPFB face targets (brow/cheek/nose/jaw/ears)
    for tname, tweight in list(spec.get("body_targets", [])) + list(spec.get("face_targets", [])):
        tpath = TargetService.target_full_path(tname)
        if tpath:
            TargetService.load_target(basemesh, tpath, weight=float(tweight), name=tname)
        else:
            log(f"WARNING: face target not found: {tname}")
    TargetService.bake_targets(basemesh)
    skin_path = AssetService.find_asset_absolute_path(spec["skin_file"], asset_subdir="skins")
    HumanService.set_character_skin(skin_path, basemesh, skin_type="GAMEENGINE")
    skin_diffuse = ""
    for m in bpy.data.materials:
        if m.name.startswith("Human.body") and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    skin_diffuse = bpy.path.abspath(n.image.filepath)
                    break
    rig = HumanService.add_builtin_rig(basemesh, "game_engine")
    aux: Dict[str, bpy.types.Object] = {}
    tex_paths: Dict[str, str] = {"skin": skin_diffuse}
    for key, subdir, fname, atype, mat_key in (
        ("eyes", "eyes", spec["eye_file"], "Eyes", "low-poly"),
        ("brows", "eyebrows", spec["brow_file"], "Eyebrows", None),
        ("lashes", "eyelashes", spec["lash_file"], "Eyelashes", None),
    ):
        path = AssetService.find_asset_absolute_path(fname, asset_subdir=subdir)
        before = set(o.name for o in bpy.data.objects)
        HumanService.add_mhclo_asset(path, basemesh, asset_type=atype, material_type="GAMEENGINE")
        new_names = [o.name for o in bpy.data.objects if o.name not in before]
        obj = bpy.data.objects.get(new_names[0]) if new_names else None
        if obj is None:
            log(f"WARNING: failed to add {key} asset {fname}")
            continue
        aux[key] = obj
        # remove subsurf to keep game density
        for mod in list(obj.modifiers):
            if mod.type != "ARMATURE":
                obj.modifiers.remove(mod)
        for m in obj.data.materials:
            if m and m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type == "TEX_IMAGE" and n.image:
                        tex_paths[key] = bpy.path.abspath(n.image.filepath)
                        break
    # rename rig after MPFB operations
    rig.name = "Armature"
    rig.data.name = "Armature"
    for o in bpy.data.objects:
        o.hide_set(False)
        o.hide_render = False
    bpy.context.view_layer.update()
    return basemesh, rig, tex_paths, aux


def build_zones(faction: str, ph: HavenTextures, tex_paths: Dict[str, str], metrics: BodyMetrics, spec: dict) -> Dict[str, ZoneMaterial]:
    gz = metrics.ground_z
    z: Dict[str, ZoneMaterial] = {}
    if faction == "british":
        z["brit_tunic"] = materials.make_cloth_zone("Brit_Tunic", ph, "poly_wool_herringbone", "#635c49", rough_base=0.93, tile_scale=5.0, weave_scale=170.0, weave_bump=0.42, dirt_amount=0.52, ground_z=gz, variation=0.22, sleeve_wear=0.68)
        z["brit_breeches"] = materials.make_cloth_zone("Brit_Breeches", ph, "poly_wool_herringbone", "#5e5746", rough_base=0.93, tile_scale=4.8, weave_scale=170.0, weave_bump=0.40, dirt_amount=0.50, ground_z=gz, variation=0.18)
        z["brit_puttee"] = materials.make_cloth_zone("Brit_Puttee", ph, "poly_wool_herringbone", "#716956", rough_base=0.93, tile_scale=6.4, weave_scale=195.0, weave_bump=0.52, dirt_amount=0.62, ground_z=gz, variation=0.16)
        z["brit_webbing"] = materials.make_cloth_zone("Brit_Webbing", ph, "hessian_380", "#8a8266", rough_base=0.86, tile_scale=8.0, weave_scale=220.0, weave_bump=0.46, dirt_amount=0.38, ground_z=gz, variation=0.14)
        z["brit_pack"] = materials.make_cloth_zone("Brit_Pack", ph, "hessian_380", "#7d775d", rough_base=0.87, tile_scale=6.8, weave_scale=200.0, weave_bump=0.42, dirt_amount=0.36, ground_z=gz, variation=0.15)
        z["brit_roll"] = materials.make_cloth_zone("Brit_Roll", ph, "poly_wool_herringbone", "#66604f", rough_base=0.94, tile_scale=4.4, weave_scale=165.0, weave_bump=0.38, dirt_amount=0.30, ground_z=gz, variation=0.16)
        z["brit_fp_sleeve"] = materials.make_cloth_zone("Brit_FP_Sleeve", ph, "poly_wool_herringbone", "#635c49", rough_base=0.93, tile_scale=6.6, weave_scale=220.0, weave_bump=0.66, dirt_amount=0.62, ground_z=gz, variation=0.24, group_override="fp_sleeve", sleeve_wear=0.90)
        z["brit_helmet"] = materials.make_metal_zone("Brit_BrodiePaint", ph, "#4b5242", metallic=0.34, rough_base=0.74, tile_scale=9.0, paint=True, dirt_amount=0.60, ground_z=gz, worn_metal_hex="#6f6c64")
        z["gear_leather_brown"] = materials.make_leather_zone("Gear_LeatherBrown", ph, "#634a35", tile_scale=11.0, rough_base=0.60, dirt_amount=0.40, ground_z=gz)
        z["gear_leather_black"] = materials.make_leather_zone("Gear_BootBlack", ph, "#3a312a", tile_scale=10.0, rough_base=0.64, dirt_amount=0.68, ground_z=gz, scuff=0.48)
        z["gear_leather_dark"] = materials.make_leather_zone("Gear_LeatherDark", ph, "#332a22", tile_scale=12.0, rough_base=0.58, dirt_amount=0.28, ground_z=gz)
        z["gear_canvas_strap"] = materials.make_cloth_zone("Gear_CanvasStrap", ph, "hessian_380", "#645d49", rough_base=0.90, tile_scale=14.0, weave_scale=260.0, weave_bump=0.42, dirt_amount=0.50, ground_z=gz, group_override="gear")
        z["gear_brass"] = materials.make_metal_zone("Gear_Brass", ph, "#8e7a4c", metallic=0.78, rough_base=0.46, tile_scale=20.0, paint=False, dirt_amount=0.34, ground_z=gz, worn_metal_hex="#7f6d42", group="gear")
        z["gear_steel"] = materials.make_metal_zone("Gear_Steel", ph, "#6b6f70", metallic=0.80, rough_base=0.46, tile_scale=18.0, paint=False, dirt_amount=0.38, ground_z=gz, worn_metal_hex="#8a8d90", group="gear")
        z["gear_wood"] = materials.make_leather_zone("Gear_Wood", ph, "#5a3d28", tile_scale=18.0, rough_base=0.58, dirt_amount=0.22, ground_z=gz, scuff=0.14)
    else:
        z["ger_tunic"] = materials.make_cloth_zone("Ger_Tunic", ph, "poly_wool_herringbone", "#545c54", rough_base=0.93, tile_scale=5.1, weave_scale=170.0, weave_bump=0.42, dirt_amount=0.52, ground_z=gz, variation=0.22, sleeve_wear=0.68)
        z["ger_fp_sleeve"] = materials.make_cloth_zone("Ger_FP_Sleeve", ph, "poly_wool_herringbone", "#545c54", rough_base=0.93, tile_scale=6.6, weave_scale=220.0, weave_bump=0.66, dirt_amount=0.62, ground_z=gz, variation=0.24, group_override="fp_sleeve", sleeve_wear=0.90)
        z["ger_breeches"] = materials.make_cloth_zone("Ger_Breeches", ph, "poly_wool_herringbone", "#575e58", rough_base=0.93, tile_scale=4.8, weave_scale=170.0, weave_bump=0.40, dirt_amount=0.50, ground_z=gz, variation=0.18)
        z["ger_canvas"] = materials.make_cloth_zone("Ger_Canvas", ph, "hessian_380", "#7a755f", rough_base=0.87, tile_scale=6.8, weave_scale=205.0, weave_bump=0.42, dirt_amount=0.40, ground_z=gz, variation=0.15)
        z["ger_felt"] = materials.make_cloth_zone("Ger_Felt", ph, "poly_wool_herringbone", "#706e61", rough_base=0.94, tile_scale=5.4, weave_scale=185.0, weave_bump=0.40, dirt_amount=0.38, ground_z=gz, variation=0.15)
        z["ger_helmet"] = materials.make_metal_zone("Ger_StahlhelmPaint", ph, "#4a524b", metallic=0.32, rough_base=0.74, tile_scale=9.0, paint=True, dirt_amount=0.60, ground_z=gz, worn_metal_hex="#6f716a")
        z["ger_leather"] = materials.make_leather_zone("Ger_LeatherBrown", ph, "#654d38", tile_scale=11.0, rough_base=0.58, dirt_amount=0.40, ground_z=gz)
        z["ger_leather_black"] = materials.make_leather_zone("Ger_JackbootLeather", ph, "#38302a", tile_scale=9.5, rough_base=0.62, dirt_amount=0.70, ground_z=gz, scuff=0.48)
        z["ger_leather_dark"] = materials.make_leather_zone("Ger_LeatherDark", ph, "#312824", tile_scale=12.0, rough_base=0.58, dirt_amount=0.28, ground_z=gz)
        z["ger_metal_steel"] = materials.make_metal_zone("Ger_Steel", ph, "#666a67", metallic=0.66, rough_base=0.56, tile_scale=16.0, paint=False, dirt_amount=0.46, ground_z=gz, worn_metal_hex="#848784", group="gear")
        z["ger_aluminium"] = materials.make_metal_zone("Ger_Aluminium", ph, "#949896", metallic=0.82, rough_base=0.42, tile_scale=18.0, paint=False, dirt_amount=0.30, ground_z=gz, worn_metal_hex="#a8aba8", group="gear")
        z["ger_brass"] = materials.make_metal_zone("Ger_Brass", ph, "#8a7648", metallic=0.78, rough_base=0.46, tile_scale=20.0, paint=False, dirt_amount=0.34, ground_z=gz, worn_metal_hex="#7f6d42", group="gear")
        z["ger_wood"] = materials.make_leather_zone("Ger_Wood", ph, "#563b25", tile_scale=18.0, rough_base=0.58, dirt_amount=0.22, ground_z=gz, scuff=0.14)

    # skin group
    eye_pts = list(metrics.eye_positions.values())
    eye_z = sum(p.z for p in eye_pts) / max(1, len(eye_pts)) if eye_pts else metrics.head_top - 0.087
    eye_x = sum(abs(p.x) for p in eye_pts) / max(1, len(eye_pts)) if eye_pts else 0.031
    eye_y = sum(p.y for p in eye_pts) / max(1, len(eye_pts)) if eye_pts else metrics.head_center.y - 0.070
    log(f"face landmarks eye_z={eye_z:.3f} eye_x={eye_x:.3f} eye_y={eye_y:.3f} head_y={metrics.head_center.y:.3f} top={metrics.head_top:.3f}")
    hair_params = {"center_y": metrics.head_center.y + 0.002, "eye_z": eye_z, "top": metrics.head_top, "tint": spec["hair_tint"]}
    face_params = dict(spec.get("face", {}))
    face_params.update({"center_y": metrics.head_center.y, "eye_z": eye_z, "eye_x": eye_x, "eye_y": eye_y, "top": metrics.head_top, "chin_eye_delta": 0.118})
    z["skin"] = materials.make_skin_zone("Skin", tex_paths["skin"], tint_hex=spec["skin_tint"], stubble=spec.get("stubble", 0.2), grime=spec["skin_grime"], ground_z=gz, hair_params=hair_params, face=face_params)
    z["skin_nail"] = materials.make_nail_zone("SkinNails", "#967a68" if faction == "british" else "#9a7f6d")
    z["skin_cuticle"] = materials.make_cuticle_zone("SkinCuticle")
    z["skin_nail_dirt"] = materials.make_nail_dirt_zone("SkinNailDirt")
    if "eyes" in tex_paths:
        z["eye"] = materials.make_eye_zone("Eyes", tex_paths["eyes"])
    if "brows" in tex_paths:
        z["brow"] = materials.make_alpha_card_zone("Brows", tex_paths["brows"], tint_hex=spec["hair_tint"], highlight_hex=spec.get("brow_highlight", "#6a5440"), alpha_boost=0.92)
    if "lashes" in tex_paths:
        z["lash"] = materials.make_alpha_card_zone("Lashes", tex_paths["lashes"], tint_hex=spec.get("lash_tint", "#241c15"), highlight_hex=spec["hair_tint"])
    return z


def extract_hair_shell(ctx: BuildContext, metrics: BodyMetrics, zone: str, y_back_offset: float = 0.042, z_high_abs: Optional[float] = None, z_low_abs: Optional[float] = None) -> Optional[bpy.types.Object]:
    body = ctx.bodymesh
    head_group = body.vertex_groups.get("head")
    if head_group is None:
        return None
    hc = metrics.head_center
    top = metrics.head_top
    eye_z = sum(p.z for p in metrics.eye_positions.values()) / max(1, len(metrics.eye_positions)) if metrics.eye_positions else top - 0.087
    z_low = z_low_abs if z_low_abs is not None else (eye_z - 0.090)
    z_high = z_high_abs if z_high_abs is not None else (eye_z + 0.050)
    me = body.data
    is_head = {}
    for v in me.vertices:
        w = sum(ge.weight for ge in v.groups if ge.group == head_group.index)
        is_head[v.index] = w > 0.45
    faces = []
    used = set()
    for p in me.polygons:
        vs = [me.vertices[i].co for i in p.vertices]
        c = sum(vs, Vector()) / len(vs)
        if not all(is_head[i] for i in p.vertices):
            continue
        if c.y > hc.y + y_back_offset and z_low < c.z < z_high:
            faces.append(tuple(p.vertices))
            used.update(p.vertices)
    if not faces:
        return None
    ordered = sorted(used)
    remap = {o: n for n, o in enumerate(ordered)}
    verts = []
    for oi in ordered:
        v = me.vertices[oi]
        verts.append(v.co + v.normal * 0.0024)
    obj = mesh_from_pydata("HairCap", verts, [tuple(remap[i] for i in f) for f in faces], smooth=True)
    recalc_normals(obj)
    cur_hair = tri_count(obj)
    dec = obj.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, 760.0 / max(cur_hair, 1))
    dec.use_collapse_triangulate = True
    apply_modifier(obj, dec)
    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    ctx.add(obj, zone, weighting="rigid", bone="head")
    return obj


def _clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def sculpt_hands(body: bpy.types.Object, rig: bpy.types.Object, weights: List[Dict[str, float]]) -> None:
    """Deterministic anatomical hand sculpt: knuckle bulges, tapered phalanges, joint creases, palm pads."""
    me = body.data
    bones = rig.data.bones
    finger_names = ("index", "middle", "ring", "pinky", "thumb")
    inv: Dict[str, Tuple[Matrix, float]] = {}
    knuckles: Dict[str, List[Vector]] = {}
    palm_ref: Dict[str, Tuple[Vector, Vector]] = {}
    for side in ("l", "r"):
        hb = bones.get(f"hand_{side}")
        if hb is None:
            continue
        hm = hb.matrix_local.copy()
        hinv = hm.inverted()
        inv[f"hand_{side}"] = (hinv, hb.length)
        ks: List[Vector] = []
        for fn in finger_names:
            for seg in (1, 2, 3):
                bn = f"{fn}_{seg:02d}_{side}"
                b = bones.get(bn)
                if b is not None:
                    inv[bn] = (b.matrix_local.inverted(), b.length)
            fb = bones.get(f"{fn}_01_{side}")
            if fb is not None:
                ks.append(hinv @ (fb.matrix_local.translation))
        knuckles[side] = ks
        tb = bones.get(f"thumb_01_{side}")
        pb = bones.get(f"pinky_01_{side}")
        if tb is not None and pb is not None:
            palm_ref[side] = (hinv @ tb.matrix_local.translation, hinv @ pb.matrix_local.translation)
    if not inv:
        return
    finger_set = tuple(b for b in inv if not b.startswith("hand_"))
    moves: List[Vector] = []
    for vi, v in enumerate(me.vertices):
        w = weights[vi]
        if not w:
            moves.append(Vector((0.0, 0.0, 0.0)))
            continue
        hand_w = 0.0
        for bn, wt in w.items():
            if bn.startswith(("hand_", "index_", "middle_", "ring_", "pinky_", "thumb_")):
                hand_w += wt
        if hand_w < 0.35:
            moves.append(Vector((0.0, 0.0, 0.0)))
            continue
        fade = smoothstep(0.35, 0.72, hand_w)
        delta_total = Vector((0.0, 0.0, 0.0))
        for bn, wt in w.items():
            if wt < 0.12 or bn not in inv:
                continue
            bmat_inv, blen = inv[bn]
            local = bmat_inv @ v.co
            dl = Vector((0.0, 0.0, 0.0))
            if bn in finger_set:
                fn, seg_str, side = bn.split("_")
                t = local.y / max(blen, 1e-4)
                if -0.45 <= t <= 1.55:
                    rr = math.hypot(local.x, local.z)
                    if rr > 1e-6:
                        if seg_str == "01":
                            base_amp = 0.105 if fn != "thumb" else 0.085
                        elif seg_str == "02":
                            base_amp = 0.082
                        else:
                            base_amp = 0.050
                        mid = math.sin(math.pi * _clamp01(t))
                        taper = 0.095 * mid
                        bulge = base_amp * math.exp(-((t - 0.10) / 0.25) ** 2)
                        bulge += 0.045 * math.exp(-((t - 1.02) / 0.17) ** 2)
                        if seg_str == "03":
                            bulge += 0.060 * math.exp(-((t - 0.86) / 0.18) ** 2)
                        groove = 0.060 * math.exp(-((t - 0.03) / 0.085) ** 2)
                        dorsal = 1.0 if local.z <= 0.0 else 0.62
                        if seg_str == "01":
                            scan = bulge * (0.60 + 0.50 * dorsal) - groove - taper
                        else:
                            scan = bulge - 0.55 * groove - taper
                        if t > 1.10:
                            scan *= max(0.0, 1.0 - (t - 1.10) / 0.40)
                        scale = max(0.80, min(1.24, 1.0 + scan))
                        dl.x = local.x * (scale - 1.0)
                        dl.z = local.z * (scale - 1.0)
                        # slight dorsal flattening of the volar pad / nose shaping at the tip
                        if seg_str == "03" and t > 0.70 and local.z > 0.0:
                            dl.z -= 0.00035 * math.exp(-((t - 0.90) / 0.22) ** 2)
            elif bn.startswith("hand_"):
                side = bn.split("_")[1]
                lx, ly, lz = local.x, local.y, local.z
                if -0.030 <= ly <= 0.115 and abs(lx) <= 0.095:
                    edge_fade = smoothstep(-0.030, 0.005, ly) * (1.0 - smoothstep(0.098, 0.112, ly))
                    side_fade = 1.0 - smoothstep(0.078, 0.094, abs(lx))
                    env = edge_fade * side_fade
                    if env > 0.001:
                        # dorsal knuckle ridge bumps at the four MCP joints
                        for k in knuckles.get(side, []):
                            d2 = ((lx - k.x) / 0.0105) ** 2 + ((ly - (k.y - 0.004)) / 0.0125) ** 2
                            g = math.exp(-d2) * env
                            if lz < 0.003:
                                dorsal_w = _clamp01(-lz / 0.004 + 0.35)
                                dl.z -= 0.0026 * g * dorsal_w
                                dl.x += -lx * 0.0004 * g * dorsal_w
                        # palmar thenar / hypothenar pads and slight palm hollow
                        if lz > -0.002:
                            palm_w = _clamp01((lz + 0.002) / 0.006) * env
                            refs = palm_ref.get(side)
                            if refs is not None:
                                tpos, ppos = refs
                                tc = Vector((tpos.x * 0.62, min(0.060, tpos.y * 0.35 + 0.036), lz))
                                pc = Vector((ppos.x * 0.66, min(0.062, ppos.y * 0.35 + 0.038), lz))
                                gt = math.exp(-(((lx - tc.x) / 0.021) ** 2 + ((ly - tc.y) / 0.026) ** 2))
                                gp = math.exp(-(((lx - pc.x) / 0.017) ** 2 + ((ly - pc.y) / 0.024) ** 2))
                                dl.z += (0.0034 * gt + 0.0027 * gp) * palm_w
                                gh = math.exp(-((lx / 0.018) ** 2 + ((ly - 0.056) / 0.020) ** 2))
                                dl.z -= 0.0008 * gh * palm_w
            if dl.length_squared > 0.0:
                bmat = rig.data.bones[bn].matrix_local
                delta_total += (bmat @ (local + dl) - v.co) * wt
        moves.append(delta_total * fade * 0.88)
    for vi, d in enumerate(moves):
        if d.length_squared > 0.0:
            me.vertices[vi].co += d
    me.update()


def build_hand_nails(ctx: BuildContext, zone: str = "skin_nail", cuticle_zone: str = "skin_cuticle", dirt_zone: str = "skin_nail_dirt") -> None:
    """Fingernail plates conformed to the distal phalanx surface, plus cuticle and free-edge dirt strips."""
    body = getattr(ctx, "cleaned_body", None)
    rig = ctx.rig
    if body is None:
        return
    me = body.data
    vg = {g.index: g.name for g in body.vertex_groups}
    for side in ("r", "l"):
        for fn in ("thumb", "index", "middle", "ring", "pinky"):
            bname = f"{fn}_03_{side}"
            bone = rig.data.bones.get(bname)
            if bone is None:
                continue
            M = bone.matrix_local.copy()
            Minv = M.inverted()
            pts = []
            for v in me.vertices:
                w = 0.0
                for ge in v.groups:
                    if vg.get(ge.group) == bname:
                        w = max(w, ge.weight)
                if w > 0.35:
                    pts.append(Minv @ v.co)
            if len(pts) < 8:
                continue
            xs = [p.x for p in pts]; ys = [p.y for p in pts]; zs = [p.z for p in pts]
            xmin, xmax = min(xs), max(xs)
            ymin_v, ymax_v = min(ys), max(ys)
            zmin, zmax = min(zs), max(zs)
            xc = 0.5 * (xmin + xmax)
            zc = 0.5 * (zmin + zmax)
            rx = max(0.0042, 0.5 * (xmax - xmin))
            rz = max(0.0032, 0.5 * (zmax - zmin))
            yspan = max(ymax_v - ymin_v, bone.length * 0.72)
            y0 = ymin_v + yspan * 0.42
            y1 = ymin_v + yspan * 0.90
            half_w = rx * 0.54
            dorsal = sorted(pts, key=lambda p: p.z)[: max(6, int(len(pts) * 0.55))]
            if fn == "thumb":
                dorsal = [p for p in pts if p.z <= zc - 0.05 * rz] or dorsal

            def surf_z(x: float, y: float) -> float:
                num = 0.0
                den = 0.0
                for p in dorsal:
                    dx = (p.x - x) / max(rx * 0.62, 1e-4)
                    dy = (p.y - y) / max(yspan * 0.20, 1e-4)
                    w = math.exp(-(dx * dx + dy * dy) * 1.7) + 1e-4
                    num += p.z * w
                    den += w
                zd = num / den
                side_term = max(0.06, 1.0 - ((x - xc) / max(rx, 1e-4)) ** 2)
                ze = zc - rz * math.sqrt(side_term)
                return max(ze - 0.0016, min(zd, ze + 0.0005))

            def nail_hw(v: float) -> float:
                base = 0.96 + 0.06 * math.sin(math.pi * v)
                tip = 1.0 - 0.26 * max(0.0, (v - 0.70) / 0.30) ** 2
                return half_w * base * tip

            nu, nv = 4, 4
            plate = []
            for j in range(nv):
                v = j / (nv - 1)
                y = y0 + (y1 - y0) * v
                for i in range(nu):
                    u = -1.0 + 2.0 * i / (nu - 1)
                    x = xc + u * nail_hw(v)
                    proud = 0.00020 + 0.00026 * math.sin(math.pi * v) * (1.0 - 0.4 * u * u) + 0.00009 * (1.0 - u * u)
                    plate.append(M @ Vector((x, y, surf_z(x, y) - proud)))
            faces = []
            for j in range(nv - 1):
                for i in range(nu - 1):
                    a = j * nu + i
                    faces.append((a, a + 1, a + nu + 1, a + nu))
            nail = mesh_from_pydata(f"Nail_{fn}_{side}", plate, faces, smooth=True)
            recalc_normals(nail)
            add_solidify(nail, 0.00032, offset=-1.0)
            recalc_normals(nail)
            ctx.add(nail, zone, weighting="rigid", bone=bname)

            # cuticle / proximal nail-fold ridge wrapping the base corners
            rows, cols = 2, 4
            cut_pts = []
            for j in range(rows):
                tr = j / (rows - 1)
                for i in range(cols):
                    u = -1.0 + 2.0 * i / (cols - 1)
                    sf = 1.0 + 0.11 * max(0.0, abs(u) - 0.62) / 0.38
                    x = xc + u * nail_hw(0.02) * sf
                    y = y0 + (0.0019 * (1.0 - tr) - 0.0005 * tr) * sf
                    cut_pts.append(M @ Vector((x, y, surf_z(x, y) - (0.00008 + 0.00016 * tr))))
            cut_faces = []
            for j in range(rows - 1):
                for i in range(cols - 1):
                    a = j * cols + i
                    cut_faces.append((a, a + 1, a + cols + 1, a + cols))
            cut = mesh_from_pydata(f"Cuticle_{fn}_{side}", cut_pts, cut_faces, smooth=True)
            recalc_normals(cut)
            ctx.add(cut, cuticle_zone, weighting="rigid", bone=bname)

            # dark free-edge / under-nail strip
            drows, dcols = 2, 3
            dirt_pts = []
            for j in range(drows):
                tr = j / (drows - 1)
                for i in range(dcols):
                    u = -1.0 + 2.0 * i / (dcols - 1)
                    x = xc + u * nail_hw(1.0) * 0.96
                    y = y1 + (0.0001 + 0.0016 * tr) * max(0.25, 1.0 - 0.55 * (u * u))
                    dirt_pts.append(M @ Vector((x, y, surf_z(x, y) - (0.00040 - 0.00020 * tr) * (1.0 - 0.3 * u * u) - 0.00008)))
            dirt_faces = []
            for j in range(drows - 1):
                for i in range(dcols - 1):
                    a = j * dcols + i
                    dirt_faces.append((a, a + 1, a + dcols + 1, a + dcols))
            dirt = mesh_from_pydata(f"NailDirt_{fn}_{side}", dirt_pts, dirt_faces, smooth=True)
            recalc_normals(dirt)
            ctx.add(dirt, dirt_zone, weighting="rigid", bone=bname)


def clean_body_for_export(ctx: BuildContext, zone: str = "skin", min_neck_z: float = 1.435) -> bpy.types.Object:
    body = ctx.bodymesh
    rig = ctx.rig
    me = body.data
    bone_names = {b.name for b in rig.data.bones}
    vg_names = {g.index: g.name for g in body.vertex_groups}
    body_group = body.vertex_groups.get("body")
    body_group_idx = body_group.index if body_group is not None else None
    deform_weights: List[Dict[str, float]] = []
    is_body: List[bool] = []
    for v in me.vertices:
        w: Dict[str, float] = {}
        in_body = False
        for ge in v.groups:
            nm = vg_names.get(ge.group, "")
            if nm in bone_names and ge.weight > 1e-5:
                w[nm] = ge.weight
            if body_group_idx is not None and ge.group == body_group_idx and ge.weight > 0.5:
                in_body = True
        deform_weights.append(w)
        is_body.append(in_body if body_group_idx is not None else bool(w))
    hand_prefixes = ("hand_", "index_", "middle_", "ring_", "pinky_", "thumb_")
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    orig_layer = bm.verts.layers.int.new("orig_idx")
    for v in bm.verts:
        v[orig_layer] = v.index
    kill = []
    for f in bm.faces:
        idxs = [v[orig_layer] for v in f.verts]
        # MPFB helper geometry (eyelids/teeth/hair/joint shells) is masked by the 'body' group
        if any(not is_body[i] for i in idxs) or any(not deform_weights[i] for i in idxs):
            kill.append(f)
            continue
        c = sum((v.co for v in f.verts), Vector()) / len(f.verts)
        keep = False
        for i in idxs:
            w = deform_weights[i]
            head_neck = w.get("head", 0.0) + w.get("neck_01", 0.0)
            hand = sum(val for k, val in w.items() if k.startswith(hand_prefixes))
            if head_neck > 0.5 and c.z > min_neck_z:
                keep = True
            if hand > 0.35:
                keep = True
        if not keep:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # tag face regions: 0 = head/neck, 1 = hands
    reg_layer = bm.faces.layers.int.new("region")
    for f in bm.faces:
        idxs = [v[orig_layer] for v in f.verts]
        is_head = False
        for i in idxs:
            w = deform_weights[i]
            if w.get("head", 0.0) + w.get("neck_01", 0.0) > 0.5:
                is_head = True
        f[reg_layer] = 0 if is_head else 1

    def extract_region(region_id: int, obj_name: str) -> bpy.types.Object:
        bm2 = bm.copy()
        bm2.faces.ensure_lookup_table()
        rl = bm2.faces.layers.int.get("region")
        kill_f = [f for f in bm2.faces if f[rl] != region_id]
        bmesh.ops.delete(bm2, geom=kill_f, context="FACES")
        loose2 = [v for v in bm2.verts if not v.link_faces]
        if loose2:
            bmesh.ops.delete(bm2, geom=loose2, context="VERTS")
        me2 = bpy.data.meshes.new(obj_name)
        bm2.to_mesh(me2)
        bm2.free()
        o2 = bpy.data.objects.new(obj_name, me2)
        bpy.context.scene.collection.objects.link(o2)
        for g in body.vertex_groups:
            o2.vertex_groups.new(name=g.name)
        return o2

    head_obj = extract_region(0, "BodyHead")
    hand_obj = extract_region(1, "BodyHands")
    bm.free()
    bpy.data.objects.remove(body, do_unlink=True)

    def decimate_region(o: bpy.types.Object, target: int) -> int:
        cur = tri_count(o)
        if cur > target:
            dec = o.modifiers.new("DecimateSkin", "DECIMATE")
            dec.ratio = max(0.05, target / float(cur))
            dec.use_collapse_triangulate = True
            set_active(o)
            bpy.ops.object.modifier_apply(modifier=dec.name)
        return tri_count(o)

    head_tris = decimate_region(head_obj, 6200)
    hand_tris = decimate_region(hand_obj, 4600)
    body = join_objects([head_obj, hand_obj], "Human")
    me = body.data
    log(f"body skin cropped/decimated: head_tris={head_tris} hand_tris={hand_tris} total={tri_count(body)}")
    # normalize weights to top 4 bone influences using the new object's group order
    vg_names2 = {g.index: g.name for g in body.vertex_groups}
    new_ws: List[Dict[str, float]] = []
    for v in me.vertices:
        w = {}
        for ge in v.groups:
            nm = vg_names2.get(ge.group, "")
            if nm in bone_names and ge.weight > 1e-5:
                w[nm] = ge.weight
        new_ws.append(normalize_weight_dict(w))
    set_vertex_weights(body, new_ws, rig, add_armature=False)
    sculpt_hands(body, rig, new_ws)
    for mod in list(body.modifiers):
        body.modifiers.remove(mod)
    for p in me.polygons:
        p.use_smooth = True
    ctx.add(body, zone, weighting="existing")
    ctx.cleaned_body = body
    return body


def bake_and_collapse_group(group_obj: bpy.types.Object, zones: Sequence[ZoneMaterial], group: str, size: int, tex_dir: str, prefix: str, has_alpha: bool, ao_samples: int = 12, jpeg_quality: int = 90, atlas_uv_layer: str = "UVMap", map_sizes: Optional[Dict[str, int]] = None) -> Tuple[bpy.types.Object, dict, bpy.types.Material]:
    # ensure object has the atlas UV layer active for unwrap/bake; source UV layers stay intact
    for m in list(group_obj.modifiers):
        if m.type == "ARMATURE":
            group_obj.modifiers.remove(m)
    group_obj.parent = None
    if atlas_uv_layer == "UVMap":
        if not group_obj.data.uv_layers:
            group_obj.data.uv_layers.new(name="UVMap")
    else:
        if group_obj.data.uv_layers.get(atlas_uv_layer) is None:
            group_obj.data.uv_layers.new(name=atlas_uv_layer)
    atlas_uv = group_obj.data.uv_layers.get(atlas_uv_layer)
    group_obj.data.uv_layers.active = atlas_uv
    atlas_uv.active_render = True
    smart_unwrap(group_obj)
    paths = materials.bake_material_group(group_obj, zones, group, size, tex_dir, prefix, has_alpha=has_alpha, ao_samples=ao_samples, jpeg_quality=jpeg_quality, map_sizes=map_sizes)
    mat = materials.make_baked_material(f"M_{prefix}", paths["albedo"], paths["normal"], paths["orm"], alpha_mode="MASK" if has_alpha else "OPAQUE")
    group_obj.data.materials.clear()
    group_obj.data.materials.append(mat)
    for p in group_obj.data.polygons:
        p.material_index = 0
    # all final meshes must share one atlas UV layer named UVMap so joins/exports are consistent
    if atlas_uv_layer != "UVMap":
        old_uv = group_obj.data.uv_layers.get("UVMap")
        kept = group_obj.data.uv_layers.get(atlas_uv_layer)
        if old_uv is not None:
            group_obj.data.uv_layers.remove(old_uv)
        atlas_uv = group_obj.data.uv_layers[0]
        atlas_uv.name = "UVMap"
        group_obj.data.uv_layers.active = atlas_uv
        atlas_uv.active_render = True
    return group_obj, paths, mat


def smart_unwrap(obj: bpy.types.Object) -> None:
    set_active(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    try:
        bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.0025, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    except Exception as exc:
        log(f"smart_project fallback: {exc}")
        bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.002)
    try:
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.0025)
    except Exception as exc:
        log(f"pack_islands skipped: {exc}")
    bpy.ops.object.mode_set(mode="OBJECT")


def duplicate_and_apply_transforms(obj: bpy.types.Object, name: str) -> bpy.types.Object:
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = name
    new.data.name = name
    for coll in bpy.context.scene.collection.children:
        pass
    if new.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(new)
    # bake world transform into mesh
    mw = obj.matrix_world.copy()
    new.parent = None
    new.matrix_world = Matrix.Identity(4)
    new.data.transform(mw)
    new.data.update()
    for mod in list(new.modifiers):
        new.modifiers.remove(mod)
    return new


def prepare_part_for_join(obj: bpy.types.Object) -> bpy.types.Object:
    mw = obj.matrix_world.copy()
    if mw != Matrix.Identity(4):
        obj.data.transform(mw)
        obj.data.update()
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    for mod in list(obj.modifiers):
        obj.modifiers.remove(mod)
    return obj


def clean_weights_all(obj: bpy.types.Object, rig: bpy.types.Object) -> None:
    bone_names = {b.name for b in rig.data.bones}
    vg_names = {g.index: g.name for g in obj.vertex_groups}
    new_ws: List[Dict[str, float]] = []
    for v in obj.data.vertices:
        w: Dict[str, float] = {}
        for ge in v.groups:
            nm = vg_names.get(ge.group, "")
            if nm in bone_names and ge.weight > 1e-5:
                w[nm] = ge.weight
        if not w:
            w = {"pelvis": 1.0}
        new_ws.append(normalize_weight_dict(w))
    set_vertex_weights(obj, new_ws, rig, add_armature=False)
    for m in list(obj.modifiers):
        if m.type == "ARMATURE":
            obj.modifiers.remove(m)
    ensure_armature(obj, rig)


def decimate_to(obj: bpy.types.Object, target_tris: int) -> int:
    cur = tri_count(obj)
    if cur <= target_tris:
        return cur
    ratio = clamp(target_tris / float(cur), 0.01, 1.0)
    mod = obj.modifiers.new("Decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    set_active(obj)
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    apply_modifier(obj, mod)
    return tri_count(obj)


def _remove_stray_meshes(keep: Sequence[bpy.types.Object]) -> None:
    keep_names = {o.name for o in keep}
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            continue
        if o.name in keep_names:
            continue
        # Remove any mesh not explicitly kept (stray primitives/accidental meshes).
        # Unlink from all collections first, then remove data-block.
        try:
            for c in list(o.users_collection):
                c.objects.unlink(o)
        except Exception:
            pass
        try:
            bpy.data.objects.remove(o, do_unlink=True)
        except ReferenceError:
            # Object may already be removed; ignore.
            pass


def export_glb(arm_obj: bpy.types.Object, meshes: Sequence[bpy.types.Object], path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    _remove_stray_meshes([arm_obj, *meshes])
    # Hide and unlink any stray meshes so they are never exported.
    for o in list(bpy.data.objects):
        if o in (arm_obj, *meshes):
            continue
        try:
            o.hide_set(True)
            o.hide_render = True
            for c in list(o.users_collection):
                c.objects.unlink(o)
        except Exception:
            pass
        try:
            bpy.data.objects.remove(o, do_unlink=True)
        except Exception:
            pass
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.hide_set(False)
    arm_obj.hide_render = False
    arm_obj.select_set(True)
    for m in meshes:
        m.hide_set(False)
        m.hide_render = False
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_animations=False,
        export_skins=True,
        export_morph=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_cameras=False,
        export_lights=False,
        export_extras=True,
    )
    log(f"exported {path} ({os.path.getsize(path)} bytes)")


def make_lod_material(src_mat: bpy.types.Material, name: str, albedo: str, normal: str, orm: str, alpha: bool) -> bpy.types.Material:
    return materials.make_baked_material(name, albedo, normal, orm, alpha_mode="MASK" if alpha else "OPAQUE")


def _remove_modifiers(obj: bpy.types.Object) -> None:
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)


def _crop_obj_by_weights(obj: bpy.types.Object, rig: bpy.types.Object, prefixes: Sequence[str], keep_mat_pred=None) -> None:
    bone_names = {b.name for b in rig.data.bones}
    vg = {g.index: g.name for g in obj.vertex_groups}
    keep_v = []
    for v in obj.data.vertices:
        w = 0.0
        for ge in v.groups:
            nm = vg.get(ge.group, "")
            if nm in bone_names and nm.startswith(tuple(prefixes)):
                w += ge.weight
        keep_v.append(w > 0.45)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    kill = []
    for f in bm.faces:
        if keep_mat_pred is not None and not keep_mat_pred(f.material_index):
            kill.append(f)
            continue
        if not all(keep_v[v.index] for v in f.verts):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def cap_open_boundaries(obj: bpy.types.Object) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.edges.ensure_lookup_table()
    boundary = [e for e in bm.edges if len(e.link_faces) == 1]
    if boundary:
        try:
            bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
        except Exception:
            bmesh.ops.triangle_fill(bm, edges=boundary, use_beauty=True)
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    ngons = [f for f in bm.faces if len(f.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def collect_fp_hand_sources(skin_objs: Sequence[bpy.types.Object], zones: Dict[str, ZoneMaterial], rig: bpy.types.Object) -> List[bpy.types.Object]:
    skin_mat = zones["skin"].material
    nail_mats = [zones[k].material for k in ("skin_nail", "skin_cuticle", "skin_nail_dirt") if k in zones]
    body = None
    nails = []
    for o in skin_objs:
        mats = [m for m in o.data.materials if m is not None]
        if skin_mat in mats:
            if body is None or len(o.data.polygons) > len(body.data.polygons):
                body = o
        elif any(m in mats for m in nail_mats):
            nails.append(o)
    if body is None:
        return []
    hand = body.copy()
    hand.data = body.data.copy()
    hand.name = "FPHandSource"
    hand.data.name = "FPHandSource"
    bpy.context.scene.collection.objects.link(hand)
    _remove_modifiers(hand)
    hand.parent = None
    hand.matrix_world = Matrix.Identity(4)
    _crop_obj_by_weights(hand, rig, ("hand_", "index_", "middle_", "ring_", "pinky_", "thumb_"))
    out = [hand]
    for n in nails:
        d = n.copy()
        d.data = n.data.copy()
        d.name = "FPNailSource"
        d.data.name = "FPNailSource"
        bpy.context.scene.collection.objects.link(d)
        _remove_modifiers(d)
        d.parent = None
        d.matrix_world = Matrix.Identity(4)
        out.append(d)
    log(f"fp hand sources: hand tris={tri_count(hand)} nails={len(nails)}")
    return out


FP_ARM_RADIUS = [
    (0.00, 0.0605), (0.10, 0.0598), (0.24, 0.0582), (0.38, 0.0556),
    (0.47, 0.0544), (0.52, 0.0556), (0.57, 0.0564), (0.63, 0.0552),
    (0.72, 0.0532), (0.80, 0.0504), (0.87, 0.0470), (0.92, 0.0442),
    (0.96, 0.0416), (0.985, 0.0400), (1.00, 0.0392),
]
FP_CUFF_PROFILE = [
    (-0.032, 0.0405), (-0.026, 0.0432), (-0.014, 0.0448), (-0.002, 0.0452),
    (0.008, 0.0442), (0.013, 0.0416), (0.0135, 0.0388), (0.010, 0.0362),
    (0.004, 0.0345), (-0.010, 0.0338), (-0.026, 0.0342), (-0.032, 0.0360),
]


def _fp_arm_bones(rig: bpy.types.Object, suffix: str) -> Tuple[Vector, Vector, Vector]:
    bones = rig.data.bones
    mw = rig.matrix_world
    shoulder = mw @ bones[f"upperarm_{suffix}"].head_local
    elbow = mw @ bones[f"lowerarm_{suffix}"].head_local
    wrist = mw @ bones[f"hand_{suffix}"].head_local
    return shoulder, elbow, wrist


def _fp_centerline_samples(shoulder: Vector, elbow: Vector, wrist: Vector, ts: Sequence[float]) -> List[Tuple[Vector, Vector]]:
    l1 = (elbow - shoulder).length
    l2 = (wrist - elbow).length
    total = l1 + l2
    e1 = (elbow - shoulder) / max(l1, 1e-9)
    e2 = (wrist - elbow) / max(l2, 1e-9)
    ctrl = [
        shoulder - e1 * 0.05,
        shoulder + e1 * (l1 * 0.34),
        shoulder + e1 * (l1 * 0.68),
        elbow,
        elbow + e2 * (l2 * 0.34),
        elbow + e2 * (l2 * 0.68),
        wrist,
        wrist + e2 * 0.03,
    ]
    poly = common.catmull_rom(ctrl, 10)
    cum = [0.0]
    for a, b in zip(poly, poly[1:]):
        cum.append(cum[-1] + (b - a).length)
    start_dist = (shoulder - poly[0]).length
    out: List[Tuple[Vector, Vector]] = []
    for t in ts:
        target = min(max(start_dist + t * total, 0.0), cum[-1])
        idx = 0
        while idx < len(cum) - 2 and cum[idx + 1] < target:
            idx += 1
        seg = cum[idx + 1] - cum[idx]
        f = (target - cum[idx]) / seg if seg > 1e-9 else 0.0
        pnt = poly[idx].lerp(poly[idx + 1], f)
        tan = (poly[idx + 1] - poly[idx]).normalized()
        out.append((pnt, tan))
    return out


def _assign_arm_weights(obj: bpy.types.Object, shoulder: Vector, elbow: Vector, wrist: Vector, suffix: str) -> None:
    l1 = (elbow - shoulder).length
    l2 = (wrist - elbow).length
    t0 = l1 / max(l1 + l2, 1e-9)
    vg_u = obj.vertex_groups.get(f"upperarm_{suffix}") or obj.vertex_groups.new(name=f"upperarm_{suffix}")
    vg_l = obj.vertex_groups.get(f"lowerarm_{suffix}") or obj.vertex_groups.new(name=f"lowerarm_{suffix}")
    for v in obj.data.vertices:
        _, t = common.project_to_chain(v.co, shoulder, elbow, wrist)
        wl = common.smoothstep(t0 - 0.10, t0 + 0.10, t)
        wu = 1.0 - wl
        if wu > 1e-4:
            vg_u.add([v.index], wu, "REPLACE")
        if wl > 1e-4:
            vg_l.add([v.index], wl, "REPLACE")


def _assign_lowerarm_weights(obj: bpy.types.Object, suffix: str) -> None:
    vg = obj.vertex_groups.get(f"lowerarm_{suffix}") or obj.vertex_groups.new(name=f"lowerarm_{suffix}")
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")


def _fp_cuff_frame(elbow: Vector, wrist: Vector):
    wdir = (wrist - elbow).normalized()
    ref = Vector((0.0, 0.0, 1.0))
    if abs(wdir.dot(ref)) > 0.92:
        ref = Vector((0.0, 1.0, 0.0))
    side_axis = wdir.cross(ref).normalized()
    up_axis = side_axis.cross(wdir).normalized()
    return wdir, side_axis, up_axis


def _fp_cuff_outer_radius(s_off: float) -> float:
    table = [(-0.032, 0.0405), (-0.026, 0.0432), (-0.014, 0.0448), (-0.002, 0.0452), (0.008, 0.0442), (0.013, 0.0416)]
    return common.piecewise(s_off, table)


def _make_fp_sleeve_side(rig: bpy.types.Object, suffix: str, side_sign: int, fp_mat: bpy.types.Material, name_prefix: str, segments: int = 24) -> List[bpy.types.Object]:
    shoulder, elbow, wrist = _fp_arm_bones(rig, suffix)
    ts = [0.030, 0.045] + [0.060 + i * (0.975 - 0.060) / 18.0 for i in range(19)]
    samples = _fp_centerline_samples(shoulder, elbow, wrist, ts)
    seed = 0.7 if side_sign > 0 else 2.4
    rings: List[List[Vector]] = []
    side_axis: Optional[Vector] = None
    up_axis: Optional[Vector] = None
    for ri, ((pnt, tan), t) in enumerate(zip(samples, ts)):
        if side_axis is None or up_axis is None:
            ref = Vector((0.0, 0.0, 1.0))
            if abs(tan.dot(ref)) > 0.92:
                ref = Vector((0.0, 1.0, 0.0))
            side_axis = tan.cross(ref).normalized()
            up_axis = side_axis.cross(tan).normalized()
        else:
            side_axis = side_axis - tan * side_axis.dot(tan)
            if side_axis.length < 1e-5:
                side_axis = tan.cross(Vector((0.0, 0.0, 1.0)))
            side_axis.normalize()
            up_axis = side_axis.cross(tan).normalized()
        cap_scale = 0.55 if ri == 0 else (0.88 if ri == 1 else 1.0)
        base_r = common.piecewise(t, FP_ARM_RADIUS) * cap_scale
        elbow_w = common.gauss(t, 0.53, 0.10)
        fore_w = common.smoothstep(0.42, 0.68, t)
        cuff_w = common.gauss(t, 0.955, 0.040)
        upper_w = common.gauss(t, 0.22, 0.16)
        seam_phi = 0.72 * math.pi + (0.0 if side_sign < 0 else 0.35)
        ring: List[Vector] = []
        for i in range(segments):
            phi = 2.0 * math.pi * i / segments
            fold = 0.0042 * math.sin(2.0 * phi + t * 8.0 + seed) * fore_w
            fold += 0.0028 * math.sin(3.0 * phi - t * 24.0 + 0.8 + seed) * elbow_w
            fold += 0.0018 * math.sin(5.0 * phi + t * 42.0 + 1.2) * elbow_w
            fold += 0.0028 * math.sin(4.0 * phi + t * 14.0 + 0.6 + seed) * upper_w
            fold += (0.0024 * math.sin(8.0 * phi + seed + 2.0) + 0.0015 * math.sin(11.0 * phi + 0.7 + seed)) * cuff_w
            fold += 0.0016 * math.sin(3.0 * phi - t * 52.0 + 0.9) * fore_w
            fold += 0.0016 * math.sin(2.0 * phi + t * 17.0 + 1.7) * (0.35 + 0.65 * elbow_w)
            dphi = ((phi - seam_phi + math.pi) % (2.0 * math.pi)) - math.pi
            fold += 0.0011 * math.exp(-(dphi / 0.085) ** 2)
            dg = abs(dphi) - 0.19
            fold -= 0.0006 * math.exp(-(dg / 0.045) ** 2)
            rr = max(0.028, base_r + fold)
            dirv = side_axis * (math.cos(phi) * 1.015) + up_axis * (math.sin(phi) * 0.985)
            ring.append(pnt + dirv * rr)
        rings.append(ring)
    obj = common.loft_object(f"{name_prefix}Sleeve", rings, smooth=True, cap_start=True, cap_end=True)
    obj.data.materials.append(fp_mat)
    _assign_arm_weights(obj, shoulder, elbow, wrist, suffix)
    return [obj]


def _make_fp_cuff_side(rig: bpy.types.Object, suffix: str, side_sign: int, fp_mat: bpy.types.Material, name_prefix: str, segments: int = 24) -> List[bpy.types.Object]:
    shoulder, elbow, wrist = _fp_arm_bones(rig, suffix)
    wdir, side_axis, up_axis = _fp_cuff_frame(elbow, wrist)
    seed = 0.7 if side_sign > 0 else 2.4
    prof = FP_CUFF_PROFILE
    nprof = len(prof)
    verts: List[Vector] = []
    for i in range(segments):
        phi = 2.0 * math.pi * i / segments
        radial = side_axis * (math.cos(phi) * 1.015) + up_axis * (math.sin(phi) * 0.985)
        for (s_off, r_base) in prof:
            fold = 0.00055 * math.sin(phi * 4.0 + seed + s_off * 90.0) + 0.00035 * math.sin(phi * 9.0 + 1.3 + s_off * 60.0)
            if s_off > 0.006:
                fold += 0.0008
            verts.append(wrist + wdir * s_off + radial * (r_base + fold))
    faces: List[Tuple[int, ...]] = []
    for i in range(segments):
        i1 = (i + 1) % segments
        for j in range(nprof):
            j1 = (j + 1) % nprof
            a = i * nprof + j
            b = i1 * nprof + j
            c = i1 * nprof + j1
            d = i * nprof + j1
            faces.append((a, b, c, d))
    obj = common.mesh_from_pydata(f"{name_prefix}Cuff", verts, faces, smooth=True)
    common.recalc_normals(obj)
    obj.data.materials.append(fp_mat)
    _assign_lowerarm_weights(obj, suffix)
    return [obj]


def _make_fp_strap_button_side(rig: bpy.types.Object, suffix: str, side_sign: int, fp_mat: bpy.types.Material, brass_mat: bpy.types.Material, name_prefix: str) -> List[bpy.types.Object]:
    shoulder, elbow, wrist = _fp_arm_bones(rig, suffix)
    wdir, side_axis, up_axis = _fp_cuff_frame(elbow, wrist)
    seed = 0.7 if side_sign > 0 else 2.4
    want = Vector((0.0, 0.68, 0.73))
    want = want - wdir * want.dot(wdir)
    if want.length < 1e-5:
        want = up_axis
    want.normalize()
    phi_b = math.atan2(want.dot(up_axis), want.dot(side_axis))
    # keeper strap patch over the outer/top cuff surface
    nu, nv = 6, 5
    s_vals = [-0.026 + i * (0.004 - (-0.026)) / (nv - 1) for i in range(nv)]
    phi_vals = [phi_b + (-0.27 + 0.54 * k / (nu - 1)) for k in range(nu)]
    verts: List[Vector] = []
    for s_off in s_vals:
        for phi in phi_vals:
            radial = side_axis * (math.cos(phi) * 1.015) + up_axis * (math.sin(phi) * 0.985)
            fold = 0.00055 * math.sin(phi * 4.0 + seed + s_off * 90.0) + 0.00035 * math.sin(phi * 9.0 + 1.3 + s_off * 60.0)
            r = _fp_cuff_outer_radius(s_off) + fold + 0.0013
            verts.append(wrist + wdir * s_off + radial * r)
    faces: List[Tuple[int, ...]] = []
    for iv in range(nv - 1):
        for iu in range(nu - 1):
            a = iv * nu + iu
            b = iv * nu + iu + 1
            c = (iv + 1) * nu + iu + 1
            d = (iv + 1) * nu + iu
            faces.append((a, b, c, d))
    strap = common.mesh_from_pydata(f"{name_prefix}CuffStrap", verts, faces, smooth=True)
    common.recalc_normals(strap)
    common.add_solidify(strap, 0.0014, offset=1.0)
    common.recalc_normals(strap)
    strap.data.materials.append(fp_mat)
    _assign_lowerarm_weights(strap, suffix)
    # brass button on the keeper strap / cuff outer face
    s_b = -0.0095
    r_b = _fp_cuff_outer_radius(s_b) + 0.0022
    radial_b = side_axis * (math.cos(phi_b) * 1.015) + up_axis * (math.sin(phi_b) * 0.985)
    centre_b = wrist + wdir * s_b + radial_b * r_b
    button = common.cylinder_object(f"{name_prefix}CuffButton", centre_b, centre_b + radial_b.normalized() * 0.0032, 0.0066, 0.0058, segments=10, caps=True, smooth=True)
    button.data.materials.append(brass_mat)
    _assign_lowerarm_weights(button, suffix)
    return [strap, button]


def build_fp_arms(lod0_obj: bpy.types.Object, rig: bpy.types.Object, out_path: str, armature: bpy.types.Object, zones: Dict[str, ZoneMaterial], fp_hand_sources: Sequence[bpy.types.Object], tex_dir: str, faction: str) -> Optional[dict]:
    if not fp_hand_sources:
        log("WARNING: no FP hand sources; skipping fp arms")
        return None
    # --- dedicated FP hand mesh: subdivided hand + source-res nails, baked to a 2K hand-only atlas ---
    hand_src = fp_hand_sources[0]
    hand_obj = hand_src.copy()
    hand_obj.data = hand_src.data.copy()
    hand_obj.name = "FPHand"
    hand_obj.data.name = "FPHand"
    bpy.context.scene.collection.objects.link(hand_obj)
    _remove_modifiers(hand_obj)
    hand_obj.parent = None
    hand_obj.matrix_world = Matrix.Identity(4)
    sub = hand_obj.modifiers.new("FpHandSubdiv", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    set_active(hand_obj)
    bpy.ops.object.modifier_apply(modifier=sub.name)
    if tri_count(hand_obj) > 4900:
        decimate_to(hand_obj, 4900)
    nail_objs = []
    for nsrc in fp_hand_sources[1:]:
        nd = nsrc.copy()
        nd.data = nsrc.data.copy()
        nd.name = "FPNail"
        nd.data.name = "FPNail"
        bpy.context.scene.collection.objects.link(nd)
        _remove_modifiers(nd)
        nd.parent = None
        nd.matrix_world = Matrix.Identity(4)
        nail_objs.append(nd)
    if nail_objs:
        hand_obj = join_objects([hand_obj] + nail_objs, "FPHand")
        _remove_modifiers(hand_obj)
        hand_obj.parent = None
        hand_obj.matrix_world = Matrix.Identity(4)
    if not hand_obj.data.uv_layers:
        hand_obj.data.uv_layers.new(name="UVMap")
    hand_obj.data.uv_layers[0].name = "UVMap"
    atl = hand_obj.data.uv_layers.new(name="AtlasUV")
    hand_obj.data.uv_layers.active = atl
    atl.active_render = True
    smart_unwrap(hand_obj)
    fp_zone_list = [zones["skin"]] + [zones[k] for k in ("skin_nail", "skin_cuticle", "skin_nail_dirt") if k in zones]
    fp_prefix = f"{faction}_fp_hand"
    fp_paths = materials.bake_material_group(
        hand_obj, fp_zone_list, "fp_hand", 2048, tex_dir, fp_prefix, has_alpha=False,
        ao_samples=12, jpeg_quality=92, map_sizes={"albedo": 2048, "normal": 2048, "orm": 512},
    )
    fp_hand_mat = materials.make_baked_material(f"M_{faction}_fp_hand", fp_paths["albedo"], fp_paths["normal"], fp_paths["orm"], alpha_mode="OPAQUE")
    old_uv = hand_obj.data.uv_layers.get("UVMap")
    if old_uv is not None and old_uv.name == "UVMap":
        hand_obj.data.uv_layers.remove(old_uv)
    atl2 = hand_obj.data.uv_layers.get("AtlasUV")
    if atl2 is not None:
        atl2.name = "UVMap"
        hand_obj.data.uv_layers.active = atl2
        atl2.active_render = True
    hand_obj.data.materials.clear()
    hand_obj.data.materials.append(fp_hand_mat)
    for p in hand_obj.data.polygons:
        p.material_index = 0
        p.use_smooth = True
    clean_weights_all(hand_obj, rig)
    # --- dedicated FP sleeves (built at FP resolution, not cropped/decimated from LOD0) ---
    fp_zone_key = "brit_fp_sleeve" if faction == "british" else "ger_fp_sleeve"
    brass_key = "ger_brass" if faction == "german" else "gear_brass"
    fp_sleeve_zone = zones[fp_zone_key]
    brass_zone = zones[brass_key]
    sleeve_parts: List[bpy.types.Object] = []
    for suffix, side_sign in (("r", -1), ("l", 1)):
        sleeve_parts.extend(_make_fp_sleeve_side(rig, suffix, side_sign, fp_sleeve_zone.material, f"FP_{suffix}"))
        sleeve_parts.extend(_make_fp_cuff_side(rig, suffix, side_sign, fp_sleeve_zone.material, f"FP_{suffix}"))
        sleeve_parts.extend(_make_fp_strap_button_side(rig, suffix, side_sign, fp_sleeve_zone.material, brass_zone.material, f"FP_{suffix}"))
    fp_sleeves = join_objects(sleeve_parts, "FPSleeves")
    fp_sleeves, fp_sleeve_paths, fp_sleeve_mat = bake_and_collapse_group(
        fp_sleeves, [fp_sleeve_zone, brass_zone], "fp_sleeve", 2048, tex_dir, f"{faction}_fp_sleeve",
        has_alpha=False, ao_samples=12, jpeg_quality=92, atlas_uv_layer="UVMap",
        map_sizes={"albedo": 2048, "normal": 2048, "orm": 512},
    )
    for o in (fp_sleeves, hand_obj):
        _remove_modifiers(o)
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
    arms = join_objects([fp_sleeves, hand_obj], "FPArms")
    cleanup_degenerate_geometry(arms)
    bm_arm = bmesh.new()
    bm_arm.from_mesh(arms.data)
    ngons_arm = [f for f in bm_arm.faces if len(f.verts) > 4]
    if ngons_arm:
        bmesh.ops.triangulate(bm_arm, faces=ngons_arm)
        bm_arm.to_mesh(arms.data)
        arms.data.update()
    bm_arm.free()
    for p in arms.data.polygons:
        p.use_smooth = True
    tris = tri_count(arms)
    mat_names = [m.name for m in arms.data.materials]
    ensure_armature(arms, rig)
    log(f"fp arms tris={tris} mats={mat_names}")
    export_glb(rig, [arms], out_path)
    bpy.data.objects.remove(arms, do_unlink=True)
    return {
        "tris": tris,
        "materials": mat_names,
        "textures": {k: os.path.basename(v) for k, v in fp_paths.items()},
        "sleeve_textures": {k: os.path.basename(v) for k, v in fp_sleeve_paths.items()},
    }


def glb_tri_count(path: str) -> int:
    """Triangle count of the first mesh's primitives as stored in the exported GLB."""
    with open(path, "rb") as f:
        data = f.read()
    length = struct.unpack("<I", data[8:12])[0]
    offset = 12
    gltf = None
    while offset < length:
        clen, ctype = struct.unpack("<2I", data[offset : offset + 8])
        if ctype == 0x4E4F534A:
            gltf = json.loads(data[offset + 8 : offset + 8 + clen].decode("utf-8"))
            break
        offset += 8 + clen
    if not gltf:
        return 0
    total = 0
    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if "indices" in prim:
                total += int(gltf["accessors"][prim["indices"]]["count"]) // 3
            elif "POSITION" in prim.get("attributes", {}):
                total += int(gltf["accessors"][prim["attributes"]["POSITION"]]["count"]) // 3
    return total


def cleanup_degenerate_geometry(obj: bpy.types.Object) -> None:
    """Dissolve zero-area triangles and loose vertices left by stacked hardware/ribbon ends."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=list(bm.edges))
    bad = [f for f in bm.faces if f.calc_area() < 1e-9]
    if bad:
        bmesh.ops.delete(bm, geom=bad, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def read_haven_provenance(cache_root: str) -> List[dict]:
    out = []
    if not os.path.isdir(cache_root):
        return out
    for slug in sorted(os.listdir(cache_root)):
        meta_path = os.path.join(cache_root, slug, "meta.json")
        if os.path.isfile(meta_path):
            with open(meta_path, "r", encoding="utf-8") as f:
                meta = json.load(f)
            out.append(meta)
    return out


def write_provenance(out_dir: str, faction: str, spec: dict, cache_root: str, mpfb_skin: str) -> None:
    haven = read_haven_provenance(cache_root)
    used_slugs = ["poly_wool_herringbone", "hessian_380", "brown_leather", "rusty_painted_metal", "green_metal_rust"]
    haven = [m for m in haven if m.get("slug") in used_slugs]
    lic = f"""Janus WW1 look-dev character asset - {spec['title']}
====================================================================

Asset folder: game/assets/ww1/characters/{faction}
Generator:    tools/ww1_art/build_ww1_characters.py ({GEN_VERSION})
Authored:     2026-12-28 for the Gate 1 Look-Dev Lab (in-house, project-owned)

License of generated output
---------------------------
The character mesh geometry, UV atlases, baked PBR textures (albedo, normal,
ORM) and manifest in this folder are original project work released under
CC0-1.0 (public domain dedication) alongside the CC0-derived inputs below.

Third-party inputs (all CC0-1.0, no attribution required)
---------------------------------------------------------
1. MPFB2 2.0.18 for Blender 4.2 (tool: GPLv3; generated human meshes and rigs
   are CC0). Source: https://github.com/makehumancommunity/mpfb2 and
   https://extensions.blender.org/add-ons/mpfb/
2. MakeHuman system assets (CC0), unpacked locally:
   - Skin: {spec['skin_file']} (middleage/young caucasian male diffuse)
   - Eyes: {spec['eye_file']} ({spec['eye_file'].replace('.mhclo','')} / brown_eye.png)
   - Eyebrows: {spec['brow_file']}
   - Eyelashes: {spec['lash_file']}
   Source: https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html
3. Poly Haven PBR texture sets (CC0-1.0), downloaded to a local cache and
   baked into the atlases; see PROVENANCE.md / manifest.json for URLs, authors
   and SHA-256 hashes:
   - poly_wool_herringbone (wool service dress / feldgrau / puttees)
   - hessian_380 (webbing, packs, canvas straps, bread bag)
   - brown_leather (boots, belts, straps, pouches, scabbards)
   - rusty_painted_metal (painted Brodie / Stahlhelm steel)
   - green_metal_rust (brass, steel, aluminium fittings)
   Source: https://polyhaven.com/textures

No paid, cloud, login-gated, CC-BY, BBC RemArc, Sonniss or AI-generated
assets are used. Tools (Blender, MPFB2, Godot) are development tools only.
"""
    with open(os.path.join(out_dir, "LICENSE.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(lic)
    lines = [f"# Provenance - {spec['title']}", "", "Generated by `tools/ww1_art/build_ww1_characters.py` (reproducible headless Blender 4.2.9 LTS + MPFB2 2.0.18).", ""]
    lines += ["## Inputs", "", f"- **MPFB2 2.0.18** (GPLv3 tool; CC0 output) - https://github.com/makehumancommunity/mpfb2", f"- **MakeHuman system assets (CC0)** - skin `{spec['skin_file']}`, eyes `{spec['eye_file']}`, eyebrows `{spec['brow_file']}`, eyelashes `{spec['lash_file']}` - https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html", ""]
    lines += ["## Poly Haven CC0 PBR source maps (baked into atlases)", ""]
    for meta in haven:
        authors = ", ".join(f"{k} ({v})" for k, v in (meta.get("authors") or {}).items())
        lines.append(f"### {meta.get('slug')} - {meta.get('name')}")
        lines.append(f"- Source: {meta.get('source_url')} - License: CC0-1.0 - Authors: {authors}")
        for key, info in (meta.get("files") or {}).items():
            lines.append(f"  - {key}: {info.get('url')} ({info.get('bytes')} bytes, sha256 `{info.get('sha256')}`)")
        lines.append("")
    lines += ["## Output QA", "", "- All geometry, clothing, webbing, helmets and boots custom-authored in Blender Python (no offset-body recolour, no stock MakeHuman civilian clothes).", "- Baked 2K/1K PBR atlases generated from procedural zone shaders layered over the CC0 source maps.", "- Finger-grip presets (rifle trigger grip, fore-end support, relaxed, crate rest, Mills hold, FP grip) live in `../grip_poses.json` (CC0-1.0 JSON, regenerated by `tools/ww1_art/build_grip_poses.py`).", "- See `manifest.json` for measured triangle counts, bones, materials, texture sizes and SHA-256 hashes.", "- Gate 2 has NOT passed; this is a Gate 1 look-dev candidate."]
    with open(os.path.join(out_dir, "PROVENANCE.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


PREVIEW_COLORS = {
    "tunic": (0.36, 0.31, 0.21), "breeches": (0.33, 0.29, 0.21), "puttee": (0.40, 0.35, 0.25),
    "webbing": (0.50, 0.45, 0.31), "pack": (0.44, 0.40, 0.29), "roll": (0.35, 0.31, 0.23),
    "helmet": (0.24, 0.27, 0.20), "canvas": (0.45, 0.42, 0.33), "felt": (0.38, 0.37, 0.32),
    "leather": (0.27, 0.18, 0.11), "boot": (0.11, 0.095, 0.08), "dark": (0.12, 0.10, 0.085),
    "brass": (0.52, 0.40, 0.18), "steel": (0.35, 0.37, 0.38), "aluminium": (0.55, 0.56, 0.55),
    "wood": (0.28, 0.18, 0.10), "skin": (0.64, 0.48, 0.37), "eye": (0.85, 0.83, 0.80),
    "brow": (0.10, 0.07, 0.05), "lash": (0.06, 0.05, 0.04), "hair": (0.14, 0.10, 0.07),
}


def _preview_material(zone: str) -> bpy.types.Material:
    key = zone.lower()
    color = (0.35, 0.33, 0.28)
    for needle, col in PREVIEW_COLORS.items():
        if needle in key:
            color = col
            break
    name = "PV_" + zone
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
        bsdf.inputs["Roughness"].default_value = 0.78
        bsdf.inputs["Metallic"].default_value = 0.0
    mat.use_backface_culling = True
    return mat


def export_preview(ctx: BuildContext, rig: bpy.types.Object, out_dir: str, spec: dict, faction: str) -> None:
    objs = []
    for p in ctx.parts:
        o = p.obj
        prepare_part_for_join(o)
        clean_weights_all(o, rig)
        o.data.materials.clear()
        o.data.materials.append(_preview_material(p.zone))
        for poly in o.data.polygons:
            poly.material_index = 0
        objs.append(o)
    mesh = join_objects(objs, f"{faction}_preview")
    for m in list(mesh.modifiers):
        mesh.modifiers.remove(m)
    mesh.parent = None
    clean_weights_all(mesh, rig)
    path = os.path.join(out_dir, f"{spec['slug']}_lod0.glb")
    export_glb(rig, [mesh], path)
    log(f"preview tris={tri_count(mesh)} file={path}")


def build_faction(faction: str, out_root: str, cache_root: str, args: argparse.Namespace) -> None:
    t0 = time.time()
    spec = FACTION_SPECS[faction]
    out_dir = os.path.abspath(os.path.join(out_root, faction))
    tex_dir = os.path.join(out_dir, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    clear_scene()
    log(f"=== building {faction} ({spec['title']}) ===")
    basemesh, rig, tex_paths, aux = setup_mpfb_human(spec)
    metrics = common.build_body_metrics(basemesh, rig)
    log(f"metrics height={metrics.height:.3f} ground_z={metrics.ground_z:.3f} head_top={metrics.head_top:.3f} head_center=({metrics.head_center.x:.3f},{metrics.head_center.y:.3f},{metrics.head_center.z:.3f})")
    log(f"torso keys {sorted(metrics.torso)[:4]}..{sorted(metrics.torso)[-4:]}")
    sampler = WeightSampler(basemesh, rig).build()
    ph = HavenTextures(cache_root)
    zones = build_zones(faction, ph, tex_paths, metrics, spec)
    ctx = BuildContext(faction, metrics, rig, sampler, zones, basemesh)

    # --- head accessories into skin group ---
    for key, zone_name in (("eyes", "eye"), ("brows", "brow"), ("lashes", "lash")):
        if key in aux and zone_name in zones:
            o = aux[key]
            for mod in list(o.modifiers):
                if mod.type != "ARMATURE":
                    o.modifiers.remove(mod)
            ctx.add(o, zone_name, weighting="rigid", bone="head")

    # --- garments and gear ---
    gz = metrics.ground_z
    if faction == "british":
        tunic_params = TunicParams(
            hem_z=0.786,
            top_z=1.452,
            ease_table=[(0.786, 0.006), (0.86, 0.014), (0.92, 0.013), (0.98, 0.011), (1.04, 0.009), (1.10, 0.011), (1.16, 0.014), (1.22, 0.015), (1.28, 0.015), (1.34, 0.013), (1.38, 0.011), (1.42, 0.009), (1.452, 0.005)],
            skirt_folds=0.010,
            body_folds=0.0028,
            segments=32,
            rings=16,
            seed=0.35,
        )
        surf = TunicSurface(metrics, tunic_params)
        garments.make_tunic_body(ctx, surf, "brit_tunic")
        garments.make_collar(ctx, metrics, "brit_tunic", height=0.038, closed=True)
        garments.add_placket(ctx, surf, "brit_tunic", z0=0.792, z1=1.450, width=0.042, button_count=5, button_zone="gear_brass")
        garments.add_pocket(ctx, surf, "brit_tunic", angle_deg=-44.0, z_center=1.275, width=0.100, height=0.118, flap_height=0.042, pleat=True)
        garments.add_pocket(ctx, surf, "brit_tunic", angle_deg=44.0, z_center=1.275, width=0.100, height=0.118, flap_height=0.042, pleat=True)
        garments.add_pocket(ctx, surf, "brit_tunic", angle_deg=-46.0, z_center=0.900, width=0.122, height=0.140, flap_height=0.046, pleat=True)
        garments.add_pocket(ctx, surf, "brit_tunic", angle_deg=46.0, z_center=0.900, width=0.122, height=0.140, flap_height=0.046, pleat=True)
        for side in (-1, 1):
            garments.add_shoulder_strap(ctx, surf, side, "brit_tunic", width=0.040)
        garments.build_sleeves(ctx, "brit_tunic", cuff_zone="brit_tunic", wrist_ease=0.012, shoulder_ease=0.016, cuff_band=True, cuff_button=True, cuff_len=0.050)
        garments.build_breeches(ctx, "brit_breeches", hem_z=0.456, waist_z=0.98)
        garments.build_puttees(ctx, "brit_puttee", z0=0.140, z1=0.490)
        for side in (-1, 1):
            garments.build_ankle_boot(ctx, side, "gear_leather_black", sole_zone="gear_leather_black", lace_zone="gear_leather_dark", shaft_top=0.165, ground_z=gz, sole_top=0.030, eyelet_zone="gear_brass")
        garments.build_brodie_helmet(ctx, "brit_helmet", liner_zone="gear_leather_dark", strap_zone="gear_leather_brown", buckle_zone="gear_brass", net_zone="gear_canvas_strap", scrim_zone="brit_webbing")
        gear.build_british_ammo_belt(ctx, surf, "brit_webbing", "gear_leather_brown", "gear_brass", "brit_webbing")
        gear.build_british_pack(ctx, surf, "brit_pack", "gear_leather_brown", "brit_webbing", "brit_roll", buckle_zone="gear_brass")
        gear.build_haversack_and_bottle(ctx, surf, "brit_webbing", "gear_leather_brown", "gear_steel", "brit_webbing")
        gear.build_bayonet_frog(ctx, surf, "gear_leather_brown", "gear_steel", "gear_wood", angle_deg=-104.0)
    else:
        tunic_params = TunicParams(
            hem_z=0.796,
            top_z=1.456,
            ease_table=[(0.796, 0.006), (0.86, 0.015), (0.92, 0.014), (0.98, 0.012), (1.04, 0.010), (1.10, 0.012), (1.16, 0.014), (1.22, 0.016), (1.28, 0.016), (1.34, 0.014), (1.38, 0.012), (1.42, 0.009), (1.456, 0.005)],
            skirt_folds=0.009,
            body_folds=0.0026,
            segments=32,
            rings=16,
            seed=1.45,
        )
        surf = TunicSurface(metrics, tunic_params)
        garments.make_tunic_body(ctx, surf, "ger_tunic")
        garments.make_collar(ctx, metrics, "ger_tunic", height=0.040, closed=True)
        garments.add_placket(ctx, surf, "ger_tunic", z0=0.802, z1=1.454, width=0.044, button_count=8, button_zone="ger_brass", row_z_top=1.398)
        garments.add_pocket(ctx, surf, "ger_tunic", angle_deg=-43.0, z_center=1.265, width=0.095, height=0.122, flap_height=0.046, pleat=False, button_zone="ger_brass")
        garments.add_pocket(ctx, surf, "ger_tunic", angle_deg=43.0, z_center=1.265, width=0.095, height=0.122, flap_height=0.046, pleat=False, button_zone="ger_brass")
        garments.add_pocket(ctx, surf, "ger_tunic", angle_deg=-45.0, z_center=0.915, width=0.122, height=0.140, flap_height=0.046, pleat=False, button_zone="ger_brass")
        garments.add_pocket(ctx, surf, "ger_tunic", angle_deg=45.0, z_center=0.915, width=0.122, height=0.140, flap_height=0.046, pleat=False, button_zone="ger_brass")
        for side in (-1, 1):
            garments.add_shoulder_strap(ctx, surf, side, "ger_tunic", width=0.040)
        garments.build_sleeves(ctx, "ger_tunic", cuff_zone="ger_tunic", wrist_ease=0.012, shoulder_ease=0.016, cuff_band=True, cuff_button=True, cuff_len=0.046)
        garments.build_breeches(ctx, "ger_breeches", hem_z=0.436, waist_z=0.98)
        for side in (-1, 1):
            garments.build_jackboot(ctx, side, "ger_leather_black", sole_zone="ger_leather_black", shaft_top=0.494, ground_z=gz, sole_top=0.032)
        garments.build_stahlhelm(ctx, "ger_helmet", liner_zone="ger_leather_dark", strap_zone="ger_leather", lug_zone="ger_helmet", buckle_zone="ger_metal_steel")
        gear.build_german_y_straps(ctx, surf, "ger_leather", "ger_metal_steel")
        gear.build_german_belt_kit(ctx, surf, "ger_leather", "ger_leather_dark", "ger_canvas", "ger_felt", "ger_metal_steel", "ger_aluminium", "ger_canvas")

    clean_body_for_export(ctx, "skin")
    build_hand_nails(ctx, "skin_nail", "skin_cuticle", "skin_nail_dirt")
    log(f"parts built: {len(ctx.parts)} tris={sum(tri_count(p.obj) for p in ctx.parts)}")
    for p in sorted(ctx.parts, key=lambda p: -tri_count(p.obj))[:48]:
        log(f"  part {p.obj.name:24s} zone={p.zone:20s} tris={tri_count(p.obj)}")

    if args.preview:
        export_preview(ctx, rig, out_dir, spec, faction)
        return

    # --- split parts into final material groups ---
    groups: Dict[str, List[garments.Part]] = {"uniform": [], "gear": [], "skin": []}
    for p in ctx.parts:
        groups[p.group].append(p)

    prepared: Dict[str, List[bpy.types.Object]] = {}
    for gname, plist in groups.items():
        objs = []
        for p in plist:
            o = p.obj
            prepare_part_for_join(o)
            clean_weights_all(o, rig)
            objs.append(o)
        prepared[gname] = objs
    fp_hand_sources = collect_fp_hand_sources(prepared["skin"], zones, rig)

    # For LOD2 combined atlas: duplicate all pre-bake objects and join them
    lod2_parts = []
    for gname in ("uniform", "gear", "skin"):
        for o in prepared[gname]:
            dup = o.copy()
            dup.data = o.data.copy()
            dup.name = o.name + "_l2"
            dup.data.name = dup.name
            bpy.context.scene.collection.objects.link(dup)
            for mod in list(dup.modifiers):
                dup.modifiers.remove(mod)
            dup.parent = None
            dup.matrix_world = Matrix.Identity(4)
            lod2_parts.append(dup)

    # join groups
    joined: Dict[str, bpy.types.Object] = {}
    for gname in ("uniform", "gear", "skin"):
        objs = prepared[gname]
        if gname == "skin":
            # keep original UVMap for skin/brow/eye texture sampling; add atlas UV layer
            for o in objs:
                if not o.data.uv_layers:
                    o.data.uv_layers.new(name="UVMap")
                o.data.uv_layers[0].name = "UVMap"
            j = join_objects(objs, "SkinGroup")
            # create AtlasUV as second layer
            atl = j.data.uv_layers.new(name="AtlasUV")
            j.data.uv_layers.active = atl
            atl.active_render = True
            joined[gname] = j
        else:
            j = join_objects(objs, f"{gname.capitalize()}Group")
            joined[gname] = j
        log(f"joined {gname}: tris={tri_count(joined[gname])} materials={[m.name for m in joined[gname].data.materials]}")

    # combined LOD2 source
    lod2_src = join_objects(lod2_parts, "LOD2CombinedSource")
    for m in list(lod2_src.modifiers):
        lod2_src.modifiers.remove(m)
    lod2_src.parent = None
    for o in lod2_src.data.polygons:
        o.use_smooth = True

    # --- bake atlases ---
    bake_sizes = {"uniform": 2048, "gear": 1024, "skin": 2048}
    map_sizes = {
        "uniform": {"albedo": 2048, "normal": 2048, "orm": 512},
        "gear": {"albedo": 1024, "normal": 1024, "orm": 512},
        "skin": {"albedo": 2048, "normal": 2048, "orm": 512},
    }
    prefixes = {
        "uniform": f"{faction}_uniform",
        "gear": f"{faction}_gear",
        "skin": f"{faction}_skin",
    }
    group_zones = {
        "uniform": [z for z in zones.values() if z.group == "uniform"],
        "gear": [z for z in zones.values() if z.group == "gear"],
        "skin": [z for z in zones.values() if z.group == "skin"],
    }
    all_zone_list = list(zones.values())

    # Combined LOD2 atlas first (1K)
    log("baking combined LOD2 atlas (1024)...")
    lod2_tex_prefix = f"{faction}_lod2"
    for m in list(lod2_src.modifiers):
        lod2_src.modifiers.remove(m)
    lod2_src.parent = None
    if not lod2_src.data.uv_layers:
        lod2_src.data.uv_layers.new(name="UVMap")
    old_l2_uv = lod2_src.data.uv_layers.get("UVMap")
    if lod2_src.data.uv_layers.get("AtlasUV") is None:
        l2_atlas = lod2_src.data.uv_layers.new(name="AtlasUV")
    else:
        l2_atlas = lod2_src.data.uv_layers.get("AtlasUV")
    lod2_src.data.uv_layers.active = l2_atlas
    l2_atlas.active_render = True
    smart_unwrap(lod2_src)
    lod2_paths = materials.bake_material_group(lod2_src, all_zone_list, "lod2", 1024, tex_dir, lod2_tex_prefix, has_alpha=True, ao_samples=8, jpeg_quality=86, map_sizes={"albedo": 1024, "normal": 1024, "orm": 512})
    lod2_mat = materials.make_baked_material(f"M_{faction}_LOD2", lod2_paths["albedo"], lod2_paths["normal"], lod2_paths["orm"], alpha_mode="MASK")
    lod2_src.data.materials.clear()
    lod2_src.data.materials.append(lod2_mat)
    for p in lod2_src.data.polygons:
        p.material_index = 0
    old_l2_uv_now = lod2_src.data.uv_layers.get("UVMap")
    if old_l2_uv_now is not None:
        lod2_src.data.uv_layers.remove(old_l2_uv_now)
    l2_atlas = lod2_src.data.uv_layers[0]
    l2_atlas.name = "UVMap"
    lod2_src.data.uv_layers.active = l2_atlas
    l2_atlas.active_render = True

    baked_mats: Dict[str, bpy.types.Material] = {}
    tex_paths_out: Dict[str, Dict[str, str]] = {}
    for gname in ("uniform", "gear", "skin"):
        size = bake_sizes[gname]
        has_alpha = gname == "skin"
        log(f"baking {gname} atlas ({size})...")
        # for skin object ensure active render uv is AtlasUV and original UVMap preserved
        obj = joined[gname]
        if gname == "skin":
            atl = obj.data.uv_layers.get("AtlasUV")
            atl.active = True
            atl.active_render = True
        _, paths, mat = bake_and_collapse_group(obj, group_zones[gname], gname, size, tex_dir, prefixes[gname], has_alpha=has_alpha, ao_samples=12, jpeg_quality=90, atlas_uv_layer=("AtlasUV" if gname == "skin" else "UVMap"), map_sizes=map_sizes[gname])
        baked_mats[gname] = mat
        tex_paths_out[gname] = paths

    # --- assemble LOD0 single mesh with 3 material slots ---
    final_objs = [joined["uniform"], joined["gear"], joined["skin"]]
    lod0 = join_objects(final_objs, f"{faction}_lod0")
    # material slot order should be uniform, gear, skin; join keeps existing slot order
    log(f"LOD0 pre-clean tris={tri_count(lod0)} mats={[m.name for m in lod0.data.materials]}")
    # strip modifiers/parents, clean weights, reattach rig
    for m in list(lod0.modifiers):
        lod0.modifiers.remove(m)
    lod0.parent = None
    clean_weights_all(lod0, rig)
    cleanup_degenerate_geometry(lod0)
    for p in lod0.data.polygons:
        p.use_smooth = True
    # rename baked materials cleanly
    mats_sorted = list(lod0.data.materials)
    for m in mats_sorted:
        if m is None:
            continue
    lod0_tris = tri_count(lod0)
    log(f"LOD0 final tris={lod0_tris} mats={[m.name for m in lod0.data.materials]}")

    # --- LOD1: decimate to ~13k, 1K downscaled per-original materials ---
    lod1 = lod0.copy()
    lod1.data = lod0.data.copy()
    lod1.name = f"{faction}_lod1"
    lod1.data.name = lod1.name
    bpy.context.scene.collection.objects.link(lod1)
    lod1.parent = None
    for m in list(lod1.modifiers):
        lod1.modifiers.remove(m)
    target_lod1 = 13200
    actual_lod1 = decimate_to(lod1, target_lod1)
    if actual_lod1 > 15000 or actual_lod1 < 10000:
        log(f"LOD1 target missed ({actual_lod1}); retrying")
        # decimate further if over
        if actual_lod1 > 15000:
            actual_lod1 = decimate_to(lod1, 13000)
    ensure_armature(lod1, rig)
    # LOD1 1K textures
    lod1_mats = []
    for m in list(lod1.data.materials):
        gname = "uniform" if "uniform" in m.name.lower() else ("gear" if "gear" in m.name.lower() else "skin")
        p = tex_paths_out[gname]
        if gname == "uniform":
            alb = materials.downscale_image(p["albedo"], os.path.join(tex_dir, f"lod1_{prefixes[gname]}_albedo.jpg"), 1024, is_srgb=True)
            nor = materials.downscale_image(p["normal"], os.path.join(tex_dir, f"lod1_{prefixes[gname]}_normal.jpg"), 1024, is_srgb=False)
            orm = p["orm"]
        elif gname == "skin":
            alb = materials.downscale_image(p["albedo"], os.path.join(tex_dir, f"lod1_{prefixes[gname]}_albedo.png"), 1024, is_srgb=True)
            nor = materials.downscale_image(p["normal"], os.path.join(tex_dir, f"lod1_{prefixes[gname]}_normal.jpg"), 1024, is_srgb=False)
            orm = p["orm"]
        else:
            alb, nor, orm = p["albedo"], p["normal"], p["orm"]
        nm = materials.make_baked_material(f"M_{faction}_{gname}_LOD1", alb, nor, orm, alpha_mode="MASK" if gname == "skin" else "OPAQUE")
        lod1_mats.append((m, nm))
    for old, new in lod1_mats:
        idx = list(lod1.data.materials).index(old)
        lod1.data.materials[idx] = new
    log(f"LOD1 tris={actual_lod1} mats={[m.name for m in lod1.data.materials]}")

    # --- LOD2: decimate combined-atlas source to ~5k, single material ---
    lod2 = duplicate_and_apply_transforms(lod2_src, f"{faction}_lod2")
    for m in list(lod2.modifiers):
        lod2.modifiers.remove(m)
    lod2.parent = None
    # reassign weights from source before decimation? lod2_src has vertex groups copied; duplicates keep groups
    clean_weights_all(lod2, rig)
    actual_lod2 = decimate_to(lod2, 5200)
    if actual_lod2 > 6000:
        actual_lod2 = decimate_to(lod2, 5000)
    ensure_armature(lod2, rig)
    cleanup_degenerate_geometry(lod2)
    for p in lod2.data.polygons:
        p.use_smooth = True
    log(f"LOD2 tris={tri_count(lod2)} mats={[m.name for m in lod2.data.materials]}")

    # --- LOD0 size guard: if above 35k, gently trim extras on lod1/lod2 logic only; leave LOD0 authored ---
    # --- exports ---
    arm_export = rig
    lod0_path = os.path.join(out_dir, f"{spec['slug']}_lod0.glb")
    lod1_path = os.path.join(out_dir, f"{spec['slug']}_lod1.glb")
    lod2_path = os.path.join(out_dir, f"{spec['slug']}_lod2.glb")
    export_glb(arm_export, [lod0], lod0_path)
    export_glb(arm_export, [lod1], lod1_path)
    export_glb(arm_export, [lod2], lod2_path)
    lod0_tris = glb_tri_count(lod0_path)
    actual_lod1 = glb_tri_count(lod1_path)
    actual_lod2 = glb_tri_count(lod2_path)

    # --- FP arms from LOD0 ---
    fp_tris = None
    fp_info = None
    fp_path = os.path.join(out_dir, f"{spec['slug']}_fp_arms.glb")
    if not args.no_fp_arms:
        fp_info = build_fp_arms(lod0, rig, fp_path, arm_export, zones, fp_hand_sources, tex_dir, faction)
        if fp_info is not None and os.path.exists(fp_path):
            fp_tris = glb_tri_count(fp_path)
            fp_info["tris"] = fp_tris

    # remove LOD helpers before manifest? keep objects but count
    # texture stats from files
    def tex_stats() -> List[dict]:
        out = []
        for root, _dirs, files in os.walk(tex_dir):
            for fn in sorted(files):
                if fn.lower().endswith((".jpg", ".jpeg", ".png")):
                    p = os.path.join(root, fn)
                    out.append({"file": os.path.relpath(p, out_dir).replace("\\", "/"), "bytes": os.path.getsize(p), "sha256": sha256_file(p)})
        return out

    bone_names = [b.name for b in rig.data.bones]
    finger_bones = [b for b in bone_names if b.startswith(("thumb_", "index_", "middle_", "ring_", "pinky_"))]
    files = []
    for p in (lod0_path, lod1_path, lod2_path, fp_path):
        if os.path.exists(p):
            files.append({"file": os.path.basename(p), "bytes": os.path.getsize(p), "sha256": sha256_file(p)})
    manifest = {
        "schema": "janus-ww1-character-lookdev-v1",
        "generator": GEN_VERSION,
        "generated_local_date": "2026-12-28",
        "faction": faction,
        "slug": spec["slug"],
        "title": spec["title"],
        "status": "gate1_lookdev_candidate_gate2_not_passed",
        "license": "CC0-1.0",
        "provenance_file": "PROVENANCE.md",
        "license_file": "LICENSE.txt",
        "skeleton": {
            "rig_preset": "MPFB2 game_engine",
            "bone_count": len(bone_names),
            "finger_bone_count": len(finger_bones),
            "weight_influences_max": 4,
            "root_bone": "Root",
            "humanoid_mapping_notes": {
                "Root": "Root", "pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest",
                "neck_01": "Neck", "head": "Head", "clavicle_l": "LeftShoulder", "upperarm_l": "LeftUpperArm",
                "lowerarm_l": "LeftLowerArm", "hand_l": "LeftHand", "upperarm_r": "RightUpperArm", "lowerarm_r": "RightLowerArm",
                "hand_r": "RightHand", "thigh_l": "LeftUpperLeg", "calf_l": "LeftLowerLeg", "foot_l": "LeftFoot",
                "ball_l": "LeftToes", "thigh_r": "RightUpperLeg", "calf_r": "RightLowerLeg", "foot_r": "RightFoot",
                "ball_r": "RightToes", "note": "Map remaining 30 finger bones by finger name + segment (index_01_l -> LeftIndexProximal ...); bone names are MPFB game_engine lower_snake_case. Verify in Godot SkeletonProfileHumanoid/BoneMap.",
            },
            "bone_names": bone_names,
        },
        "lods": {
            "lod0": {"file": os.path.basename(lod0_path), "triangles": lod0_tris, "materials": len(lod0.data.materials), "material_names": [m.name for m in lod0.data.materials], "texture_px_max": 2048, "map_sizes_px": {"uniform": "2048 albedo/normal, 512 ORM", "gear": "1024 albedo/normal, 512 ORM", "skin": "2048 albedo/normal, 512 ORM"}, "distance_m": "0-15"},
            "lod1": {"file": os.path.basename(lod1_path), "triangles": actual_lod1, "materials": len(lod1.data.materials), "material_names": [m.name for m in lod1.data.materials], "texture_px_max": 1024, "distance_m": "15-35"},
            "lod2": {"file": os.path.basename(lod2_path), "triangles": actual_lod2, "materials": len(lod2.data.materials), "material_names": [m.name for m in lod2.data.materials], "texture_px_max": 1024, "distance_m": "35-70"},
            "shadow_proxy": {"status": "optional_not_authored_in_first_pass_separate_glb", "note": "LOD2 single-material mesh may serve as shadow caster; dedicated 0.8-1.5k 1-material proxy pending."},
            "lod3_impostor": {"status": "deferred_pending_gate2"},
            "fp_arms": {"file": os.path.basename(fp_path) if fp_tris else None, "triangles": fp_tris, "materials": 2 if fp_tris else 0, "material_names": fp_info["materials"] if fp_info else [], "texture_px_max": 2048, "note": "Dedicated first-person sleeves (smooth welded loft with folds, rolled cuff/keeper strap/brass button) + sculpted-nail hand mesh from the same 53-bone rig; 2 material slots = dedicated 2K FP sleeve atlas (albedo/normal 2048, ORM 512; wool serge weave, sleeve wear/dirt/damp, brass button) + dedicated 2K FP hand atlas (albedo/normal 2048, ORM 512)." if fp_tris else "deferred"},
        },
        "materials": {
            "lod0_slots": [m.name for m in lod0.data.materials],
            "lod0_textures": {
                g: {
                    "albedo": os.path.basename(p["albedo"]), "normal": os.path.basename(p["normal"]), "orm": os.path.basename(p["orm"]),
                } for g, p in tex_paths_out.items()
            },
            "fp_hand_textures": fp_info["textures"] if fp_info else {},
            "fp_sleeve_textures": fp_info.get("sleeve_textures", {}) if fp_info else {},
            "note": "ORM = R AO, G roughness, B metallic. Skin albedo is RGBA PNG with alpha scissor for brows/lashes. fp_hand_textures and fp_sleeve_textures are the dedicated baked 2K FP hand and FP sleeve atlases embedded in fp_arms.glb.",
        },
        "files": files,
        "textures": tex_stats(),
        "provenance": {
            "mpfb_version": "2.0.18",
            "blender_version": "4.2.9 LTS",
            "makehuman_system_assets": "CC0-1.0",
            "skin": spec["skin_file"], "eyes": spec["eye_file"], "eyebrows": spec["brow_file"], "eyelashes": spec["lash_file"],
            "polyhaven": read_haven_provenance(cache_root),
            "authored_geometry": "tools/ww1_art (project-owned, CC0-1.0)",
            "generated_date_local": "2026-12-28",
        },
        "build_time_s": round(time.time() - t0, 1),
    }
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    write_provenance(out_dir, faction, spec, cache_root, spec["skin_file"])
    log(f"wrote manifest/provenance for {faction}; total time {time.time()-t0:.1f}s")


def main() -> None:
    args = parse_args()
    out_root = os.path.abspath(args.out)
    cache_root = os.path.abspath(args.cache)
    os.makedirs(out_root, exist_ok=True)
    factions = ["british", "german"] if args.faction == "all" else [args.faction]
    for f in factions:
        build_faction(f, out_root, cache_root, args)
    log("DONE")


if __name__ == "__main__":
    main()







