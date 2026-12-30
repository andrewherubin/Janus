"""Procedural PBR zone materials and Cycles atlas baking for WW1 look-dev characters.

Each final character material group (Uniform 2K, Gear 1K, Skin 1K) is assembled
from several zone materials (wool, canvas, leather, steel, skin, eyes, brows...)
that are baked together into one atlas per group using Cycles headless.
"""
from __future__ import annotations

import math
import os
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Tuple

import bpy
import numpy as np
from mathutils import Vector

from common import clamp, log, smoothstep

try:
    from PIL import Image  # type: ignore  # optional; not installed on system python
except Exception:  # pragma: no cover
    Image = None


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_lin(hex_str: str, scale: float = 1.0) -> Tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r, g, b = (int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4))
    return (srgb_to_linear(r) * scale, srgb_to_linear(g) * scale, srgb_to_linear(b) * scale, 1.0)


def scale_color(col: Tuple[float, float, float, float], factor: float) -> Tuple[float, float, float, float]:
    return (col[0] * factor, col[1] * factor, col[2] * factor, 1.0)


class NodeBuilder:
    """Small helper to wire Blender shader nodes compactly."""

    def __init__(self, material: bpy.types.Material):
        self.mat = material
        self.mat.use_nodes = True
        self.nt = self.mat.node_tree
        self.nt.nodes.clear()
        self._x = -1400
        self._y = 0

    def _place(self, node):
        node.location = (self._x, self._y)
        self._x += 180
        if self._x > -200:
            self._x = -1400
            self._y -= 220
        return node

    def node(self, kind: str, **props):
        n = self.nt.nodes.new(kind)
        self._place(n)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def _in(self, socket, value):
        if value is None:
            return
        if hasattr(value, "is_output") or hasattr(value, "links"):
            self.nt.links.new(value, socket)
        else:
            if isinstance(value, (int, float)):
                socket.default_value = float(value)
            elif len(value) == 3:
                socket.default_value = (value[0], value[1], value[2])
            else:
                socket.default_value = value

    def rgb(self, color):
        n = self.node("ShaderNodeRGB")
        n.outputs[0].default_value = color
        return n.outputs[0]

    def value(self, val: float):
        n = self.node("ShaderNodeValue")
        n.outputs[0].default_value = float(val)
        return n.outputs[0]

    def mix(self, fac, a, b, blend: str = "MIX", clamp_fac: bool = True):
        n = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        n.clamp_factor = clamp_fac
        self._in(n.inputs[0], fac)
        self._in(n.inputs[6], a)
        self._in(n.inputs[7], b)
        return n.outputs[2]

    def mix_float(self, fac, a, b):
        n = self.node("ShaderNodeMix", data_type="FLOAT")
        n.clamp_factor = True
        self._in(n.inputs[0], fac)
        self._in(n.inputs[2], a)
        self._in(n.inputs[3], b)
        return n.outputs[0]

    def math(self, op: str, a, b=None, c=None, clamp: bool = False):
        n = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        self._in(n.inputs[0], a)
        if b is not None:
            self._in(n.inputs[1], b)
        if c is not None:
            self._in(n.inputs[2], c)
        return n.outputs[0]

    def map_range(self, value, from_min, from_max, to_min, to_max, clamp: bool = True):
        n = self.node("ShaderNodeMapRange")
        n.clamp = clamp
        self._in(n.inputs["Value"], value)
        n.inputs["From Min"].default_value = from_min
        n.inputs["From Max"].default_value = from_max
        n.inputs["To Min"].default_value = to_min
        n.inputs["To Max"].default_value = to_max
        return n.outputs["Result"]

    def color_ramp(self, fac, stops: Sequence[Tuple[float, Tuple[float, float, float, float]]]):
        n = self.node("ShaderNodeValToRGB")
        self._in(n.inputs["Fac"], fac)
        el = n.color_ramp.elements
        while len(el) > 1:
            el.remove(el[-1])
        el[0].position = stops[0][0]
        el[0].color = stops[0][1]
        for pos, col in stops[1:]:
            e = el.new(pos)
            e.color = col
        return n.outputs["Color"]

    def texcoord(self, kind: str = "Object"):
        n = self.node("ShaderNodeTexCoord")
        return n.outputs[kind]

    def mapping(self, vec, scale=(1, 1, 1), loc=(0, 0, 0), rot=(0, 0, 0)):
        n = self.node("ShaderNodeMapping")
        self._in(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Location"].default_value = loc
        n.inputs["Rotation"].default_value = rot
        return n.outputs["Vector"]

    def box_image(self, path: str, scale: float, colorspace: str = "sRGB", vec=None, blend: float = 0.3, non_color_if_data: bool = True):
        img = load_image_cached(path, colorspace=colorspace)
        n = self.node("ShaderNodeTexImage")
        n.image = img
        if vec is not None:
            n.projection = "BOX"
            n.projection_blend = blend
            n.image = img
            self._in(n.inputs["Vector"], vec)
        return n

    def uv_image(self, path: str, uv_layer: str = "UVMap", colorspace: str = "sRGB"):
        img = load_image_cached(path, colorspace=colorspace)
        uv = self.node("ShaderNodeUVMap", uv_map=uv_layer)
        tex = self.node("ShaderNodeTexImage")
        tex.image = img
        self.nt.links.new(uv.outputs["UV"], tex.inputs["Vector"])
        return tex

    def noise(self, vec, scale: float, detail: float = 4.0, roughness: float = 0.55, distortion: float = 0.0, label: str = ""):
        n = self.node("ShaderNodeTexNoise")
        self._in(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = roughness
        n.inputs["Distortion"].default_value = distortion
        return n.outputs["Fac"]

    def wave(self, vec, scale: float, distortion: float = 0.0, detail: float = 2.0, wave_type: str = "BANDS", bands_dir: str = "Z"):
        n = self.node("ShaderNodeTexWave", wave_type=wave_type, bands_direction=bands_dir)
        self._in(n.inputs["Vector"], vec)
        n.inputs["Scale"].default_value = scale
        n.inputs["Distortion"].default_value = distortion
        n.inputs["Detail"].default_value = detail
        return n.outputs["Fac"]

    def bump(self, height, strength: float = 0.3, distance: float = 0.02, normal=None):
        n = self.node("ShaderNodeBump")
        self._in(n.inputs["Height"], height)
        n.inputs["Strength"].default_value = strength
        n.inputs["Distance"].default_value = distance
        if normal is not None:
            self._in(n.inputs["Normal"], normal)
        return n.outputs["Normal"]

    def normal_map(self, image_tex_node, strength: float = 1.0, uv_layer: Optional[str] = None):
        if uv_layer:
            uv = self.node("ShaderNodeUVMap", uv_map=uv_layer)
            self.nt.links.new(uv.outputs["UV"], image_tex_node.inputs["Vector"])
        nm = self.node("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = strength
        self.nt.links.new(image_tex_node.outputs["Color"], nm.inputs["Color"])
        return nm.outputs["Normal"]

    def separate_xyz(self, vec):
        n = self.node("ShaderNodeSeparateXYZ")
        self._in(n.inputs["Vector"], vec)
        return n.outputs["X"], n.outputs["Y"], n.outputs["Z"]

    def rgb_to_bw(self, col):
        n = self.node("ShaderNodeRGBToBW")
        self._in(n.inputs["Color"], col)
        return n.outputs["Val"]


_IMAGE_CACHE: Dict[Tuple[str, str], bpy.types.Image] = {}


def load_image_cached(path: str, colorspace: str = "sRGB") -> bpy.types.Image:
    key = (os.path.abspath(path), colorspace)
    if key in _IMAGE_CACHE and _IMAGE_CACHE[key].name in bpy.data.images:
        return _IMAGE_CACHE[key]
    if not os.path.exists(path):
        raise FileNotFoundError(path)
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace if colorspace in ("sRGB", "Non-Color") else "sRGB"
    _IMAGE_CACHE[key] = img
    return img


@dataclass
class ZoneMaterial:
    name: str
    group: str
    material: bpy.types.Material
    principled: bpy.types.ShaderNodeBsdfPrincipled
    base_color: object
    roughness: object
    metallic: object
    normal: object
    alpha: object = None
    has_alpha: bool = False
    bake_target_node: Optional[bpy.types.ShaderNodeTexImage] = None
    emission_node: Optional[bpy.types.ShaderNodeEmission] = None
    output_node: Optional[bpy.types.ShaderNodeOutputMaterial] = None


class HavenTextures:
    def __init__(self, cache_root: str):
        self.cache_root = cache_root

    def path(self, slug: str, key: str) -> Optional[str]:
        d = os.path.join(self.cache_root, slug)
        for ext in (".jpg", ".png"):
            p = os.path.join(d, f"{slug}_{key}{ext}")
            if os.path.exists(p):
                return p
        return None

    def require(self, slug: str, keys: Sequence[str]) -> Dict[str, str]:
        out: Dict[str, str] = {}
        missing = []
        for k in keys:
            p = self.path(slug, k)
            if p is None:
                missing.append(k)
            else:
                out[k] = p
        if missing:
            log(f"WARNING: Poly Haven {slug} missing {missing} in {self.cache_root}; using procedural fallback")
        return out


def finalize_zone(name: str, group: str, nb: NodeBuilder, base_color, roughness, metallic, normal, alpha=None, has_alpha: bool = False) -> ZoneMaterial:
    bsdf = nb.node("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.5, 0.5, 0.5, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.7
    bsdf.inputs["Metallic"].default_value = 0.0
    nb._in(bsdf.inputs["Base Color"], base_color)
    nb._in(bsdf.inputs["Roughness"], roughness)
    nb._in(bsdf.inputs["Metallic"], metallic)
    nb._in(bsdf.inputs["Normal"], normal)
    if alpha is not None:
        nb._in(bsdf.inputs["Alpha"], alpha)
    out = nb.node("ShaderNodeOutputMaterial")
    nb.nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mat = nb.mat
    mat.name = name
    mat.use_backface_culling = True
    return ZoneMaterial(
        name=name,
        group=group,
        material=mat,
        principled=bsdf,
        base_color=base_color,
        roughness=roughness,
        metallic=metallic,
        normal=normal,
        alpha=alpha,
        has_alpha=has_alpha,
        output_node=out,
    )


def new_zone_material(name: str, group: str) -> Tuple[bpy.types.Material, NodeBuilder]:
    mat = bpy.data.materials.new(name)
    nb = NodeBuilder(mat)
    return mat, nb


# ---------------------------------------------------------------------------
# Zone builders
# ---------------------------------------------------------------------------


def make_cloth_zone(
    name: str,
    ph: HavenTextures,
    slug: str,
    tint_hex: str,
    rough_base: float = 0.88,
    tile_scale: float = 5.0,
    normal_strength: float = 1.15,
    dirt_amount: float = 0.45,
    dirt_hex: str = "#4a4136",
    ground_z: float = 0.0,
    group: str = "uniform",
    variation: float = 0.18,
    weave_bump: float = 0.25,
    weave_scale: float = 160.0,
    group_override: Optional[str] = None,
    sleeve_wear: float = 0.0,
) -> ZoneMaterial:
    mat, nb = new_zone_material(name, group_override or group)
    obj_co = nb.texcoord("Object")
    pos_co = nb.texcoord("Object")
    px, py, pz = nb.separate_xyz(pos_co)
    abs_px = nb.math("ABSOLUTE", px)
    mats = ph.require(slug, ("Diffuse", "nor_gl", "Rough"))
    vec = nb.mapping(obj_co, scale=(tile_scale, tile_scale, tile_scale))
    tint = hex_lin(tint_hex)

    if "Diffuse" in mats:
        diff_tex = nb.box_image(mats["Diffuse"], tile_scale, "sRGB", vec=vec)
        gray = nb.rgb_to_bw(diff_tex.outputs["Color"])
        # normalise source luminance around its mean and map onto the period tint
        gray_norm = nb.map_range(gray, 0.08, 0.68, 0.62, 1.32, clamp=True)
        tex_col = nb.mix(1.0, nb.rgb(scale_color(tint, 1.28)), nb.math("MULTIPLY", gray_norm, 1.0), blend="MULTIPLY")
    else:
        n = nb.noise(obj_co, tile_scale * 6.0, 6.0, 0.65)
        tex_col = nb.mix(n, nb.rgb(scale_color(tint, 0.75)), nb.rgb(scale_color(tint, 1.2)))

    # Large-scale fading / uneven dye
    fade_noise = nb.noise(obj_co, 2.2, 4.0, 0.55, 0.3)
    fade_fac = nb.map_range(fade_noise, 0.32, 0.68, 0.0, variation)
    col = nb.mix(fade_fac, tex_col, nb.rgb(scale_color(tint, 0.62)), blend="MIX")

    # Dirt / mud gradient at lower legs and splatter patches
    zlow = nb.map_range(pz, ground_z + 0.10, ground_z + 0.88, 1.0, 0.0)
    splat = nb.noise(obj_co, 7.0, 5.0, 0.62, 0.4)
    splat_mask = nb.map_range(splat, 0.48, 0.72, 0.0, 1.0)
    z_mask = nb.math("MULTIPLY", zlow, dirt_amount)
    patch_mask = nb.math("MULTIPLY", splat_mask, dirt_amount * 0.62)
    dirt_mask = nb.math("MAXIMUM", z_mask, patch_mask, clamp=True)
    dirt_mask = nb.math("MULTIPLY", dirt_mask, nb.map_range(nb.noise(obj_co, 22.0, 4.0, 0.6), 0.32, 0.68, 0.55, 1.15), clamp=True)
    col = nb.mix(dirt_mask, col, nb.rgb(hex_lin(dirt_hex)), blend="MIX")
    # Wet/dark staining bands
    stain = nb.noise(obj_co, 3.6, 5.0, 0.6, 0.7)
    stain_mask = nb.map_range(stain, 0.56, 0.74, 0.0, 0.34)
    col = nb.mix(stain_mask, col, nb.rgb(scale_color(tint, 0.40)), blend="MULTIPLY")
    # Soaked cloth at the lower legs and in damp patches: darker and glossier
    wet_noise = nb.noise(obj_co, 4.4, 5.0, 0.6, 0.8)
    wet_z = nb.map_range(pz, ground_z + 0.08, ground_z + 0.58, 0.90, 0.0)
    wet_patch = nb.map_range(wet_noise, 0.44, 0.70, 0.0, 0.62)
    wet_mask = nb.math("MAXIMUM", wet_z, wet_patch, clamp=True)
    wet_mask = nb.math("MULTIPLY", wet_mask, 0.68, clamp=True)
    col = nb.mix(wet_mask, col, nb.rgb(scale_color(hex_lin(dirt_hex), 0.66)), blend="MULTIPLY")
    # Coarse mud clods near the hem / lower legs
    clod_n = nb.noise(obj_co, 34.0, 4.0, 0.65, 1.3)
    clod_mask = nb.math("MULTIPLY", nb.map_range(clod_n, 0.58, 0.74, 0.0, 1.0), nb.map_range(pz, ground_z + 0.05, ground_z + 0.50, 1.0, 0.0), clamp=True)
    col = nb.mix(nb.math("MULTIPLY", clod_mask, 0.70), col, nb.rgb(hex_lin("#332b22")), blend="MIX")

    # Upper-body / back / sleeve mud splashes so the torso is not cleaner than the legs
    up_splash_n = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 0.85)), 5.4, 5.0, 0.66, 1.0)
    up_splash = nb.map_range(up_splash_n, 0.56, 0.74, 0.0, 1.0)
    up_bias = nb.map_range(pz, ground_z + 0.55, ground_z + 1.55, 1.0, 0.55)
    up_mask = nb.math("MULTIPLY", up_splash, up_bias, clamp=True)
    up_mask = nb.math("MULTIPLY", up_mask, nb.math("MULTIPLY", nb.map_range(nb.noise(obj_co, 27.0, 4.0, 0.62, 0.9), 0.34, 0.70, 0.45, 1.25), dirt_amount * 0.62, clamp=True), clamp=True)
    col = nb.mix(up_mask, col, nb.rgb(hex_lin(dirt_hex)), blend="MIX")
    up_clod = nb.map_range(nb.noise(obj_co, 40.0, 4.0, 0.66, 1.6), 0.62, 0.76, 0.0, 1.0)
    col = nb.mix(nb.math("MULTIPLY", nb.math("MULTIPLY", up_clod, up_bias), 0.30, clamp=True), col, nb.rgb(hex_lin("#2e2720")), blend="MIX")

    # Sleeve / forearm wear: crease shading, cuff dirt gradient, damp patches (tunic zones only)
    arm_mask = None
    arm_crease_mask = None
    arm_damp = None
    if sleeve_wear > 0.001:
        arm_mask = _m_mul(nb, nb.map_range(abs_px, 0.195, 0.265, 0.0, 1.0),
                          _m_band(nb, pz, 0.80, 0.90, 1.34, 1.44))
        arm_crease = nb.noise(nb.mapping(obj_co, scale=(2.6, 2.6, 8.5)), 24.0, 4.0, 0.62, 1.2)
        arm_crease_mask = _m_mul(nb, arm_mask, nb.map_range(arm_crease, 0.50, 0.76, 0.0, 1.0))
        col = _m_tint(nb, col, arm_crease_mask, 0.40 * sleeve_wear, "#2b2620")
        cuff_dirt_z = nb.map_range(pz, 0.80, 1.06, 1.0, 0.15)
        arm_dirt_noise = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 0.9)), 7.5, 5.0, 0.64, 1.0)
        arm_dirt_mask = _m_mul(nb, arm_mask, nb.map_range(arm_dirt_noise, 0.44, 0.72, 0.0, 1.0))
        arm_dirt_mask = _m_mul(nb, arm_dirt_mask, nb.math("MULTIPLY", cuff_dirt_z, 0.88 * sleeve_wear, clamp=True))
        col = nb.mix(arm_dirt_mask, col, nb.rgb(hex_lin(dirt_hex)), blend="MIX")
        arm_damp_n = nb.noise(nb.mapping(obj_co, scale=(1.4, 1.4, 1.0)), 4.6, 5.0, 0.6, 0.8)
        arm_damp = _m_mul(nb, arm_mask, nb.map_range(arm_damp_n, 0.44, 0.68, 0.0, 0.55))
        arm_damp = _m_mul(nb, arm_damp, nb.value(sleeve_wear))
        col = nb.mix(arm_damp, col, nb.rgb(scale_color(hex_lin(dirt_hex), 0.62)), blend="MULTIPLY")

    # Roughness
    if "Rough" in mats:
        rough_tex = nb.box_image(mats["Rough"], tile_scale, "Non-Color", vec=vec)
        r_gray = nb.rgb_to_bw(rough_tex.outputs["Color"])
        rough = nb.map_range(r_gray, 0.2, 0.8, rough_base - 0.10, clamp(rough_base + 0.08, 0.0, 1.0))
    else:
        rough = nb.value(rough_base)
    rvar = nb.noise(obj_co, 24.0, 4.0, 0.6, 0.5)
    rough = nb.math("ADD", rough, nb.map_range(rvar, 0.3, 0.7, -0.05, 0.07), clamp=True)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", dirt_mask, 0.05), clamp=True)
    rough = nb.math("SUBTRACT", rough, nb.math("MULTIPLY", wet_mask, 0.30), clamp=True)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", up_mask, 0.06), clamp=True)
    if arm_crease_mask is not None and arm_damp is not None:
        rough = nb.math("ADD", rough, _m_mul(nb, arm_crease_mask, nb.value(0.06)), clamp=True)
        rough = nb.math("SUBTRACT", rough, _m_mul(nb, arm_damp, nb.value(0.26)), clamp=True)

    # Normal: source normal map + procedural fabric weave bump
    normal = None
    if "nor_gl" in mats:
        ntex = nb.box_image(mats["nor_gl"], tile_scale, "Non-Color", vec=vec)
        normal = nb.normal_map(ntex, strength=normal_strength)
    weave = nb.noise(obj_co, weave_scale, 2.0, 0.5, 0.1)
    weave2 = nb.wave(obj_co, weave_scale * 0.28, distortion=1.2, detail=2.0, wave_type="BANDS", bands_dir="X")
    h = nb.math("ADD", nb.math("MULTIPLY", weave, 0.5), nb.math("MULTIPLY", weave2, 0.5))
    height_scale = 0.0009
    normal = nb.bump(h, strength=weave_bump, distance=height_scale, normal=normal)
    if sleeve_wear > 0.001 and arm_mask is not None and arm_crease_mask is not None:
        arm_fold_h = _m_add(nb, _m_mul(nb, arm_crease_mask, nb.value(0.70)), _m_mul(nb, arm_mask, nb.value(0.30)))
        normal = nb.bump(arm_fold_h, strength=0.40, distance=0.0013, normal=normal)

    metallic = nb.value(0.0)
    return finalize_zone(name, group_override or group, nb, col, rough, metallic, normal)


def make_leather_zone(
    name: str,
    ph: HavenTextures,
    tint_hex: str,
    tile_scale: float = 11.0,
    rough_base: float = 0.58,
    normal_strength: float = 1.0,
    dirt_amount: float = 0.35,
    dirt_hex: str = "#4a4137",
    ground_z: float = 0.0,
    scuff: float = 0.35,
    group: str = "gear",
) -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    obj_co = nb.texcoord("Object")
    px, py, pz = nb.separate_xyz(obj_co)
    mats = ph.require("brown_leather", ("Diffuse", "nor_gl", "Rough"))
    vec = nb.mapping(obj_co, scale=(tile_scale, tile_scale, tile_scale))
    tint = hex_lin(tint_hex)
    if "Diffuse" in mats:
        tex = nb.box_image(mats["Diffuse"], tile_scale, "sRGB", vec=vec)
        gray = nb.rgb_to_bw(tex.outputs["Color"])
        gray_norm = nb.map_range(gray, 0.08, 0.66, 0.68, 1.32, clamp=True)
        col = nb.mix(1.0, nb.rgb(scale_color(tint, 1.25)), gray_norm, blend="MULTIPLY")
    else:
        col = nb.rgb(tint)
    # leather dye variation + worn edges/scuffs
    var = nb.noise(obj_co, 8.0, 4.0, 0.55, 0.6)
    col = nb.mix(nb.map_range(var, 0.35, 0.7, 0.0, 0.3), col, nb.rgb(scale_color(tint, 0.55)), blend="MIX")
    scuff_n = nb.noise(obj_co, 26.0, 5.0, 0.65, 1.0)
    scuff_mask = nb.map_range(scuff_n, 0.6, 0.75, 0.0, scuff)
    col = nb.mix(scuff_mask, col, nb.rgb(hex_lin("#7a6a52")), blend="MIX")
    # mud at low z + wet mud clods (Somme soup)
    zlow = nb.map_range(pz, ground_z + 0.03, ground_z + 0.48, 1.0, 0.0)
    dirt_n = nb.noise(obj_co, 9.0, 5.0, 0.6, 0.5)
    dirt_mask = nb.math("MULTIPLY", zlow, nb.map_range(dirt_n, 0.3, 0.7, 0.4, 1.0), clamp=True)
    dirt_mask = nb.math("MULTIPLY", dirt_mask, dirt_amount, clamp=True)
    col = nb.mix(dirt_mask, col, nb.rgb(hex_lin(dirt_hex)), blend="MIX")
    clod_n = nb.noise(obj_co, 30.0, 4.0, 0.65, 1.3)
    clod_mask = nb.math("MULTIPLY", nb.map_range(clod_n, 0.56, 0.72, 0.0, 1.0), zlow, clamp=True)
    col = nb.mix(nb.math("MULTIPLY", clod_mask, 0.75), col, nb.rgb(hex_lin("#342c23")), blend="MIX")
    mud_sheet = nb.map_range(nb.noise(obj_co, 12.0, 5.0, 0.66, 1.2), 0.54, 0.74, 0.0, 0.55)
    col = nb.mix(nb.math("MULTIPLY", nb.math("MULTIPLY", mud_sheet, zlow), 0.55, clamp=True), col, nb.rgb(hex_lin("#342b21")), blend="MIX")

    # Mud splashes / damp staining on straps, pouches, boots at any height
    spl_n = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 0.9)), 7.8, 5.0, 0.64, 1.0)
    spl_mask = nb.map_range(spl_n, 0.58, 0.76, 0.0, 1.0)
    spl_mask = nb.math("MULTIPLY", spl_mask, nb.math("MULTIPLY", nb.map_range(nb.noise(obj_co, 30.0, 4.0, 0.6, 1.1), 0.32, 0.70, 0.42, 1.2), dirt_amount * 0.72, clamp=True), clamp=True)
    col = nb.mix(spl_mask, col, nb.rgb(hex_lin(dirt_hex)), blend="MIX")
    wear_n = nb.noise(nb.mapping(obj_co, scale=(3.0, 1.0, 1.0)), 46.0, 4.0, 0.64, 1.2)
    col = nb.mix(nb.math("MULTIPLY", nb.map_range(wear_n, 0.62, 0.78, 0.0, 1.0), scuff * 0.55, clamp=True), col, nb.rgb(hex_lin("#8a7a62")), blend="MIX")

    if "Rough" in mats:
        rt = nb.box_image(mats["Rough"], tile_scale, "Non-Color", vec=vec)
        rgray = nb.rgb_to_bw(rt.outputs["Color"])
        rough = nb.map_range(rgray, 0.2, 0.8, rough_base - 0.12, rough_base + 0.16)
    else:
        rough = nb.value(rough_base)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", dirt_mask, 0.17), clamp=True)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", scuff_mask, 0.18), clamp=True)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", spl_mask, 0.16), clamp=True)
    wet_band = nb.map_range(pz, ground_z + 0.02, ground_z + 0.30, 1.0, 0.0)
    wet_sheet = nb.math("MAXIMUM", wet_band, nb.map_range(nb.noise(obj_co, 5.5, 4.0, 0.6, 0.8), 0.50, 0.72, 0.0, 0.85), clamp=True)
    wet_leather = nb.math("MULTIPLY", wet_sheet, nb.map_range(var, 0.35, 0.7, 0.25, 0.65), clamp=True)
    rough = nb.math("SUBTRACT", rough, nb.math("MULTIPLY", wet_leather, 0.20), clamp=True)

    normal = None
    if "nor_gl" in mats:
        nt = nb.box_image(mats["nor_gl"], tile_scale, "Non-Color", vec=vec)
        normal = nb.normal_map(nt, strength=normal_strength)
    grain = nb.noise(obj_co, 120.0, 3.0, 0.6)
    crease = nb.wave(obj_co, 38.0, distortion=2.4, detail=3.0, wave_type="BANDS", bands_dir="Z")
    crease2 = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 2.2)), 58.0, 4.0, 0.55, 1.1)
    h = nb.math("ADD", nb.math("MULTIPLY", grain, 0.30), nb.math("MULTIPLY", crease, 0.38))
    h = nb.math("ADD", h, nb.math("MULTIPLY", crease2, 0.32))
    normal = nb.bump(h, strength=0.34, distance=0.0014, normal=normal)
    return finalize_zone(name, group, nb, col, rough, nb.value(0.0), normal)


def make_metal_zone(
    name: str,
    ph: HavenTextures,
    tint_hex: str,
    metallic: float = 0.88,
    rough_base: float = 0.42,
    tile_scale: float = 14.0,
    paint: bool = False,
    dirt_amount: float = 0.3,
    ground_z: float = 0.0,
    worn_metal_hex: str = "#77756e",
    group: str = "gear",
) -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    obj_co = nb.texcoord("Object")
    px, py, pz = nb.separate_xyz(obj_co)
    slug = "rusty_painted_metal" if paint else "green_metal_rust"
    mats = ph.require(slug, ("Diffuse", "nor_gl", "Rough"))
    vec = nb.mapping(obj_co, scale=(tile_scale, tile_scale, tile_scale))
    tint = hex_lin(tint_hex)
    if "Diffuse" in mats:
        tex = nb.box_image(mats["Diffuse"], tile_scale, "sRGB", vec=vec)
        gray = nb.rgb_to_bw(tex.outputs["Color"])
        gray_norm = nb.map_range(gray, 0.06, 0.62, 0.62, 1.28, clamp=True)
        col = nb.mix(1.0, nb.rgb(scale_color(tint, 1.35)), gray_norm, blend="MULTIPLY")
    else:
        col = nb.rgb(tint)
    # Noise for paint chipping / worn bare steel exposure
    mottle = nb.noise(obj_co, 6.5, 5.0, 0.6, 0.8)
    col = nb.mix(nb.map_range(mottle, 0.32, 0.72, 0.0, 0.52), col, nb.rgb(scale_color(tint, 0.46)), blend="MIX")
    chip_n = nb.noise(obj_co, 19.0, 6.0, 0.7, 1.6)
    chip_n2 = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 1.6)), 46.0, 5.0, 0.68, 1.2)
    chip_mask = nb.map_range(chip_n, 0.55, 0.67, 0.0, 1.0)
    chip_mask = nb.math("MAXIMUM", chip_mask, nb.math("MULTIPLY", nb.map_range(chip_n2, 0.64, 0.74, 0.0, 1.0), 0.85, clamp=True), clamp=True)
    rust_halo = nb.math("MULTIPLY", nb.map_range(chip_n, 0.50, 0.64, 0.0, 1.0), 0.62 if paint else 0.35, clamp=True)
    col = nb.mix(rust_halo, col, nb.rgb(hex_lin("#4a3020")), blend="MIX")
    if paint:
        chip_mask = nb.math("MULTIPLY", chip_mask, 0.92)
    else:
        chip_mask = nb.math("MULTIPLY", chip_mask, 0.50)
    col = nb.mix(chip_mask, col, nb.rgb(hex_lin(worn_metal_hex)), blend="MIX")
    # Rust/damp streaks running down
    streak = nb.wave(obj_co, 26.0, distortion=2.6, detail=2.0, wave_type="BANDS", bands_dir="X")
    streak_mask = nb.map_range(nb.noise(obj_co, 11.0, 4.0, 0.6, 0.8), 0.5, 0.75, 0.0, 1.0)
    streak_mask = nb.math("MULTIPLY", streak_mask, nb.map_range(streak, 0.45, 0.8, 0.0, 0.45), clamp=True)
    col = nb.mix(streak_mask, col, nb.rgb(hex_lin("#4a3728")), blend="MIX")
    # Mud/dirt + wet mud splashes (helmet domes get splashes, drips and rim mud)
    zlow = nb.map_range(pz, ground_z + 0.10, ground_z + 0.85, 1.0, 0.0)
    splat = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 0.85)), 8.5, 5.0, 0.65, 0.9)
    splat2 = nb.noise(obj_co, 26.0, 4.0, 0.64, 1.5)
    dirtsplat = nb.map_range(splat, 0.42, 0.70, 0.0, 1.0)
    dirtsplat = nb.math("MULTIPLY", dirtsplat, nb.map_range(splat2, 0.30, 0.68, 0.45, 1.25), clamp=True)
    dirt_mask = nb.math("MAXIMUM", nb.math("MULTIPLY", zlow, dirt_amount), nb.math("MULTIPLY", dirtsplat, dirt_amount * 0.86), clamp=True)
    col = nb.mix(dirt_mask, col, nb.rgb(hex_lin("#3a3228")), blend="MIX")
    mud_clod = nb.map_range(nb.noise(obj_co, 36.0, 4.0, 0.66, 1.7), 0.60, 0.76, 0.0, 1.0)
    col = nb.mix(nb.math("MULTIPLY", nb.math("MULTIPLY", mud_clod, dirtsplat), 0.72, clamp=True), col, nb.rgb(hex_lin("#2f2820")), blend="MIX")
    wet_metal = nb.math("MULTIPLY", nb.map_range(splat, 0.36, 0.60, 0.0, 1.0), 0.42, clamp=True)
    col = nb.mix(wet_metal, col, nb.rgb(scale_color(tint, 0.55)), blend="MULTIPLY")

    if "Rough" in mats:
        rt = nb.box_image(mats["Rough"], tile_scale, "Non-Color", vec=vec)
        rgray = nb.rgb_to_bw(rt.outputs["Color"])
        rough = nb.map_range(rgray, 0.2, 0.8, rough_base - 0.12, rough_base + 0.15)
    else:
        rough = nb.value(rough_base)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", dirt_mask, 0.30), clamp=True)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", chip_mask, 0.10), clamp=True)
    rough = nb.math("SUBTRACT", rough, nb.math("MULTIPLY", wet_metal, 0.38), clamp=True)
    rough = nb.math("ADD", rough, nb.math("MULTIPLY", mud_clod, 0.12), clamp=True)
    metal_val = nb.mix_float(chip_mask, nb.value(metallic * (0.24 if paint else 0.55)), nb.value(metallic))
    metal_val = nb.math("MULTIPLY", metal_val, nb.math("SUBTRACT", 1.0, nb.math("MULTIPLY", dirt_mask, 0.88)), clamp=True)

    # box-projected normal maps stripe badly on curved domes; use procedural dents/scratches instead
    big_dents = nb.noise(obj_co, 7.5, 3.0, 0.55, 0.7)
    dents = nb.noise(obj_co, 18.0, 4.0, 0.55, 0.6)
    scratches = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 2.2)), 85.0, 3.0, 0.7, 2.0)
    h = nb.math("ADD", nb.math("MULTIPLY", big_dents, 0.45), nb.math("MULTIPLY", dents, 0.30))
    h = nb.math("ADD", h, nb.math("MULTIPLY", scratches, 0.25))
    normal = nb.bump(h, strength=0.30, distance=0.0016)
    return finalize_zone(name, group, nb, col, rough, metal_val, normal)


def _m_add(nb: NodeBuilder, a, b):
    return nb.math("ADD", a, b, clamp=True)


def _m_sub(nb: NodeBuilder, a, b):
    return nb.math("SUBTRACT", a, b, clamp=True)


def _m_mul(nb: NodeBuilder, a, b):
    return nb.math("MULTIPLY", a, b, clamp=True)


def _m_band(nb: NodeBuilder, val, lo0: float, lo1: float, hi0: float, hi1: float):
    rise = nb.map_range(val, lo0, lo1, 0.0, 1.0)
    fall = nb.map_range(val, hi0, hi1, 1.0, 0.0)
    return _m_mul(nb, rise, fall)


def _m_ellipse(nb: NodeBuilder, dx, dy, dz, cx: float, cy: float, cz: float, rx: float, ry: float, rz: float, inner: float = 0.40, outer: float = 1.12):
    def sq(v, c, r):
        d = nb.math("SUBTRACT", v, c)
        return nb.math("MULTIPLY", nb.math("MULTIPLY", d, d), 1.0 / (r * r))
    d2 = _m_add(nb, _m_add(nb, sq(dx, cx, rx), sq(dy, cy, ry)), sq(dz, cz, rz))
    return nb.map_range(d2, inner, outer, 1.0, 0.0)


def _m_tint(nb: NodeBuilder, col, mask, amount: float, hex_col: str):
    fac = _m_mul(nb, mask, nb.value(amount))
    return nb.mix(fac, col, nb.rgb(hex_lin(hex_col)), blend="MIX")


def make_skin_zone(
    name: str,
    skin_diffuse_path: str,
    group: str = "skin",
    tint_hex: str = "#ffffff",
    stubble: float = 0.0,
    grime: float = 0.28,
    ground_z: float = 0.0,
    hair_params: Optional[dict] = None,
    face: Optional[dict] = None,
) -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    tex = nb.uv_image(skin_diffuse_path, "UVMap", "sRGB")
    col = tex.outputs["Color"]
    tint = hex_lin(tint_hex)
    col = nb.mix(1.0, col, nb.rgb(tint), blend="MULTIPLY")
    obj_co = nb.texcoord("Object")
    px, py, pz = nb.separate_xyz(obj_co)
    abs_px = nb.math("ABSOLUTE", px)
    f = face or {}
    hp = hair_params or {}
    hc_y = float(f.get("center_y", hp.get("center_y", 0.0)))
    eye_z = float(f.get("eye_z", hp.get("eye_z", 1.56)))
    eye_x = float(f.get("eye_x", 0.031))
    eye_y = float(f.get("eye_y", hc_y - 0.070))
    top = float(f.get("top", hp.get("top", eye_z + 0.087)))
    chin_z = float(f.get("chin_z", eye_z - 0.118))
    lip_hex = str(f.get("lip_hex", "#7c544c"))
    cheek_red = float(f.get("cheek_red", 0.18))
    eye_bag = float(f.get("eye_bag", 0.24))
    moustache_w = float(f.get("moustache", 0.7))
    scar = float(f.get("scar", 0.0))
    front = nb.map_range(py, hc_y - 0.020, hc_y - 0.056, 0.0, 1.0)

    # --- skin colour variation: blotchy ruddiness, blood tone, freckle mottle ---
    blotch = nb.noise(obj_co, 6.5, 4.0, 0.58, 0.5)
    col = _m_tint(nb, col, nb.map_range(blotch, 0.40, 0.72, 0.0, 1.0), 0.20, "#8a5849")
    fine_var = nb.noise(obj_co, 27.0, 4.0, 0.62, 0.8)
    col = _m_tint(nb, col, nb.map_range(fine_var, 0.36, 0.70, 0.0, 1.0), 0.12, "#4a3a32")
    freckle = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 1.6)), 120.0, 2.0, 0.6, 0.0)
    col = _m_tint(nb, col, nb.map_range(freckle, 0.66, 0.78, 0.0, 1.0), 0.16 * cheek_red * 3.2, "#3a2a22")

    # --- regional facial colour: warm nose / cheeks / ears, cool eye sockets ---
    nose_mask = _m_mul(nb, nb.map_range(abs_px, 0.010, 0.022, 1.0, 0.0),
                       _m_mul(nb, _m_band(nb, pz, eye_z - 0.052, eye_z - 0.042, eye_z - 0.012, eye_z - 0.002), front))
    col = _m_tint(nb, col, nose_mask, 0.30, "#8f5a48")
    cheek_mask = _m_mul(nb, _m_band(nb, abs_px, 0.020, 0.032, 0.058, 0.076),
                        _m_mul(nb, _m_band(nb, pz, eye_z - 0.066, eye_z - 0.050, eye_z - 0.020, eye_z - 0.004), front))
    col = _m_tint(nb, col, cheek_mask, cheek_red, "#855346")
    ear_mask = _m_mul(nb, _m_band(nb, abs_px, 0.066, 0.078, 0.104, 0.118),
                      _m_band(nb, pz, eye_z - 0.060, eye_z - 0.044, eye_z + 0.030, eye_z + 0.048))
    col = _m_tint(nb, col, ear_mask, 0.24, "#875247")

    # --- eye-socket modelling: under-eye shadow, lid crease, lash lines, tear duct ---
    if True:
        # mirrored via abs_px: ellipse centred on +eye_x covers both eyes
        socket = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x, eye_y + 0.010, eye_z - 0.003, 0.026, 0.042, 0.017, 0.30, 1.15), front)
        col = _m_tint(nb, col, socket, 0.22 * (eye_bag / 0.24), "#3c302c")
        bag_line = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x, eye_y + 0.006, eye_z - 0.016, 0.021, 0.030, 0.0045, 0.25, 1.0), front)
        col = _m_tint(nb, col, bag_line, 0.26 * (eye_bag / 0.24), "#3a2d28")
        lash_up = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x, eye_y - 0.008, eye_z + 0.0085, 0.0225, 0.030, 0.0055, 0.25, 1.0), front)
        col = _m_tint(nb, col, lash_up, 0.62, "#241c17")
        lash_lo = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x, eye_y - 0.008, eye_z - 0.0095, 0.020, 0.028, 0.0032, 0.25, 1.0), front)
        col = _m_tint(nb, col, lash_lo, 0.36, "#2c211b")
        lid_crease = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x, eye_y - 0.004, eye_z + 0.0185, 0.0215, 0.028, 0.0036, 0.20, 1.0), front)
        col = _m_tint(nb, col, lid_crease, 0.30, "#46352e")
        tear = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x - 0.017, eye_y - 0.006, eye_z - 0.004, 0.0075, 0.014, 0.005, 0.25, 1.05), front)
        col = _m_tint(nb, col, tear, 0.46, "#8a544b")

    # --- lips: colour, vermilion border, lower-lip highlights, crease lines ---
    lip_x = nb.map_range(abs_px, 0.024, 0.033, 1.0, 0.0)
    lip_z = _m_band(nb, pz, eye_z - 0.074, eye_z - 0.068, eye_z - 0.055, eye_z - 0.050)
    lip_mask = _m_mul(nb, _m_mul(nb, lip_x, lip_z), front)
    col = _m_tint(nb, col, lip_mask, 0.58, lip_hex)
    lip_line = _m_mul(nb, _m_mul(nb, lip_x, _m_band(nb, pz, eye_z - 0.064, eye_z - 0.062, eye_z - 0.059, eye_z - 0.057)), front)
    col = _m_tint(nb, col, lip_line, 0.45, "#38241f")
    lip_hl = _m_mul(nb, _m_mul(nb, lip_x, _m_band(nb, pz, eye_z - 0.071, eye_z - 0.069, eye_z - 0.066, eye_z - 0.064)), front)
    col = _m_tint(nb, col, lip_hl, 0.20, "#a87064")

    # --- field grime / soot / mud flecks (hands, neck, cheeks, chin) ---
    grime_n = nb.noise(obj_co, 16.0, 5.0, 0.65, 1.2)
    grime_mask = nb.map_range(grime_n, 0.52, 0.76, 0.0, grime * 1.45)
    col = nb.mix(grime_mask, col, nb.rgb(hex_lin("#3d3227")), blend="MIX")
    mud_fleck = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 1.25)), 44.0, 5.0, 0.66, 1.8)
    mud_mask = _m_mul(nb, nb.map_range(mud_fleck, 0.67, 0.80, 0.0, 1.0), nb.value(min(1.0, grime * 1.25)))
    col = _m_tint(nb, col, mud_mask, 0.55, "#2d261f")
    # asymmetric cheek soot smear (one side of the face)
    smear_noise = nb.noise(nb.mapping(obj_co, scale=(0.4, 1.0, 1.8)), 30.0, 4.0, 0.62, 1.0)
    smear_mask = _m_mul(nb, _m_mul(nb, _m_band(nb, px, 0.016, 0.030, 0.056, 0.070),
                                      _m_band(nb, pz, eye_z - 0.070, eye_z - 0.054, eye_z - 0.020, eye_z - 0.006)), front)
    smear_mask = _m_mul(nb, smear_mask, nb.map_range(smear_noise, 0.42, 0.72, 0.0, 1.0))
    col = _m_tint(nb, col, smear_mask, 0.34, "#352b23")
    # hands / forearms: weathered tan, field grime, knuckle redness
    hand_mask = nb.map_range(abs_px, 0.30, 0.40, 0.0, 1.0)
    hand_grime = _m_mul(nb, hand_mask, nb.map_range(grime_n, 0.32, 0.72, 0.38, 1.0))
    hand_grime = _m_mul(nb, hand_grime, nb.value(0.72))
    col = nb.mix(hand_grime, col, nb.rgb(hex_lin("#3a2e23")), blend="MIX")
    hand_tan = _m_mul(nb, hand_mask, nb.map_range(blotch, 0.35, 0.70, 0.0, 1.0))
    col = _m_tint(nb, col, hand_tan, 0.26, "#8a5c44")
    hand_soot = _m_mul(nb, hand_mask, nb.map_range(mud_fleck, 0.64, 0.78, 0.0, 1.0))
    col = _m_tint(nb, col, hand_soot, 0.45, "#2a241e")
    # hand close-up detail: knuckle/palm creases hold dirt, tendons/veins read as subtle colour shifts
    hand_crease = nb.noise(nb.mapping(obj_co, scale=(1.8, 1.8, 0.55)), 92.0, 4.0, 0.62, 1.2)
    hand_tendon = nb.noise(nb.mapping(obj_co, scale=(2.4, 2.4, 0.42)), 25.0, 3.0, 0.55, 0.7)
    crease_mask = _m_mul(nb, hand_mask, nb.map_range(hand_crease, 0.52, 0.76, 0.0, 1.0))
    col = _m_tint(nb, col, crease_mask, 0.44, "#2e241b")
    tendon_mask = _m_mul(nb, hand_mask, nb.map_range(hand_tendon, 0.42, 0.70, 0.0, 1.0))
    col = _m_tint(nb, col, tendon_mask, 0.24, "#8a5a48")
    hand_micro = nb.noise(nb.mapping(obj_co, scale=(3.0, 3.0, 0.62)), 190.0, 3.0, 0.66, 1.0)
    micro_mask = _m_mul(nb, hand_mask, nb.map_range(hand_micro, 0.50, 0.76, 0.0, 1.0))
    col = _m_tint(nb, col, micro_mask, 0.28, "#33271f")
    hand_knuckle = nb.noise(nb.mapping(obj_co, scale=(2.2, 2.2, 0.9)), 38.0, 4.0, 0.60, 0.9)
    knuckle_mask = _m_mul(nb, hand_mask, nb.map_range(hand_knuckle, 0.54, 0.78, 0.0, 1.0))
    col = _m_tint(nb, col, knuckle_mask, 0.24, "#7c4e40")
    # small brow scar (British) breaks the symmetric doll face
    if scar > 0.001:
        scar_m = _m_mul(nb, _m_ellipse(nb, abs_px, py, pz, eye_x + 0.011, eye_y - 0.004, eye_z + 0.034, 0.019, 0.030, 0.0030, 0.25, 1.0), front)
        col = _m_tint(nb, col, scar_m, scar * 0.45, "#9a6b5d")

    # --- eye-area / lips / sweat / grime roughness ---
    rn = nb.noise(obj_co, 30.0, 4.0, 0.55, 0.5)
    rough = nb.map_range(rn, 0.25, 0.75, 0.52, 0.72)
    tz_fh = _m_mul(nb, _m_mul(nb, nb.map_range(abs_px, 0.045, 0.060, 1.0, 0.0),
                                    _m_band(nb, pz, eye_z + 0.026, eye_z + 0.040, top - 0.080, top - 0.066)), front)
    tz_nose = _m_mul(nb, _m_mul(nb, nb.map_range(abs_px, 0.008, 0.018, 1.0, 0.0),
                                   _m_band(nb, pz, eye_z - 0.030, eye_z - 0.022, eye_z + 0.004, eye_z + 0.014)), front)
    sweat_mask = _m_add(nb, tz_fh, _m_mul(nb, tz_nose, nb.value(0.8)))
    rough = nb.math("SUBTRACT", rough, _m_mul(nb, sweat_mask, nb.value(0.13)), clamp=True)
    wet_patch = nb.map_range(nb.noise(obj_co, 8.0, 4.0, 0.6, 0.7), 0.52, 0.74, 0.0, 1.0)
    rough = nb.math("SUBTRACT", rough, _m_mul(nb, wet_patch, nb.value(0.09)), clamp=True)
    eye_wet = _m_mul(nb, nb.map_range(abs_px, eye_x - 0.027, eye_x - 0.020, 1.0, 0.0) if False else _m_ellipse(nb, abs_px, py, pz, eye_x, eye_y + 0.004, eye_z - 0.002, 0.028, 0.042, 0.016, 0.30, 1.15), front)
    rough = nb.math("SUBTRACT", rough, _m_mul(nb, eye_wet, nb.value(0.10)), clamp=True)
    rough = nb.mix_float(lip_mask, rough, nb.value(0.42))
    rough = nb.math("ADD", rough, _m_mul(nb, lip_line, nb.value(0.10)), clamp=True)
    rough = nb.math("ADD", rough, _m_mul(nb, grime_mask, nb.value(0.08)), clamp=True)
    rough = nb.math("ADD", rough, _m_mul(nb, hand_grime, nb.value(0.05)), clamp=True)

    # --- stubble / moustache / beard shadow with per-faction style ---
    if stubble > 0.001:
        front_j = nb.map_range(py, hc_y - 0.070, hc_y - 0.020, 1.0, 0.0)
        jaw_z = _m_mul(nb,
                       nb.map_range(pz, eye_z - 0.112, eye_z - 0.094, 0.0, 1.0),
                       nb.map_range(pz, eye_z - 0.052, eye_z - 0.034, 1.0, 0.0))
        chin_box = _m_mul(nb,
                          nb.map_range(pz, chin_z - 0.002, chin_z + 0.010, 0.0, 1.0),
                          nb.map_range(pz, eye_z - 0.084, eye_z - 0.068, 1.0, 0.0))
        jaw_x = nb.map_range(abs_px, 0.058, 0.078, 1.0, 0.0)
        jaw = _m_mul(nb, _m_mul(nb, front_j, jaw_x), nb.math("MAXIMUM", jaw_z, chin_box))
        neck_beard = _m_mul(nb, _m_mul(nb, nb.map_range(pz, eye_z - 0.142, eye_z - 0.126, 0.0, 1.0),
                                       nb.map_range(pz, eye_z - 0.104, eye_z - 0.088, 1.0, 0.0)),
                             nb.map_range(abs_px, 0.045, 0.062, 1.0, 0.0))
        sideburn = _m_mul(nb, _m_mul(nb, _m_band(nb, abs_px, 0.058, 0.068, 0.072, 0.082),
                                     _m_band(nb, pz, eye_z - 0.052, eye_z - 0.038, eye_z + 0.036, eye_z + 0.050)),
                          nb.map_range(py, hc_y - 0.080, hc_y - 0.055, 1.0, 0.0))
        # moustache band between nose base and upper lip
        stache_z = _m_mul(nb, nb.map_range(pz, eye_z - 0.064, eye_z - 0.057, 0.0, 1.0),
                          nb.map_range(pz, eye_z - 0.046, eye_z - 0.036, 1.0, 0.0))
        stache_x = nb.map_range(abs_px, 0.030, 0.040, 1.0, 0.0)
        stache = _m_mul(nb, _m_mul(nb, _m_mul(nb, front_j, stache_x), stache_z), nb.value(moustache_w))
        beard = nb.math("MAXIMUM", nb.math("MAXIMUM", jaw, neck_beard), nb.math("MAXIMUM", sideburn, stache), clamp=True)
        stubble_n = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 0.55)), 90.0, 4.0, 0.6, 1.2)
        beard = _m_mul(nb, beard, nb.map_range(stubble_n, 0.22, 0.76, 0.45, 1.28))
        beard_mask = _m_mul(nb, beard, nb.value(stubble))
        stache_mask = _m_mul(nb, _m_mul(nb, stache, nb.map_range(stubble_n, 0.20, 0.72, 0.55, 1.25)), nb.value(stubble * 0.74))
        col = nb.mix(stache_mask, col, nb.rgb(hex_lin("#352d27")), blend="MIX")
        col = nb.mix(beard_mask, col, nb.rgb(hex_lin("#3a342d")), blend="MIX")
        rough = nb.math("ADD", rough, _m_mul(nb, beard_mask, nb.value(0.09)), clamp=True)
        stubble_h = _m_mul(nb, nb.noise(obj_co, 300.0, 2.0, 0.6, 0.2), nb.math("MAXIMUM", beard_mask, stache_mask, clamp=True))
        normal_stubble = stubble_h
    else:
        normal_stubble = None

    # --- procedural skin normal: pores, fine wrinkles, lip lines, stubble ---
    pores = nb.noise(obj_co, 520.0, 3.0, 0.66, 0.2)
    pores2 = nb.noise(obj_co, 210.0, 2.0, 0.6, 0.1)
    wrinkle = nb.noise(nb.mapping(obj_co, scale=(1.0, 1.0, 1.7)), 58.0, 4.0, 0.62, 1.3)
    rimple = nb.mapping(obj_co, scale=(1.6, 1.0, 3.0))
    crow = nb.noise(rimple, 105.0, 3.0, 0.6, 1.0)
    h = _m_add(nb, _m_mul(nb, pores, nb.value(0.50)), _m_mul(nb, pores2, nb.value(0.25)))
    h = _m_add(nb, h, _m_mul(nb, wrinkle, nb.value(0.25)))
    h = _m_add(nb, h, _m_mul(nb, crow, nb.value(0.12)))
    lip_wr = _m_mul(nb, nb.noise(nb.mapping(obj_co, scale=(3.2, 1.0, 1.0)), 150.0, 3.0, 0.6, 0.2), lip_mask)
    h = _m_add(nb, h, _m_mul(nb, lip_wr, nb.value(0.30)))
    if normal_stubble is not None:
        h = _m_add(nb, h, _m_mul(nb, normal_stubble, nb.value(0.42)))
    hand_h = _m_mul(nb, hand_mask, _m_add(nb, _m_mul(nb, nb.noise(nb.mapping(obj_co, scale=(1.9, 1.9, 0.42)), 68.0, 4.0, 0.6, 1.0), nb.value(0.55)),
                                               _m_mul(nb, nb.noise(nb.mapping(obj_co, scale=(2.6, 2.6, 0.5)), 30.0, 3.0, 0.55, 0.6), nb.value(0.45))))
    hand_h = _m_add(nb, hand_h, _m_mul(nb, _m_mul(nb, hand_micro, hand_mask), nb.value(0.55)))
    h = _m_add(nb, h, _m_mul(nb, hand_h, nb.value(0.80)))
    normal = nb.bump(h, strength=0.42, distance=0.0009)

    # --- cropped painted hair (nape, sideburns, around ears) ---
    if hair_params:
        hair_tint = hex_lin(str(hp.get("tint", "#3a2d21")))
        m_back = _m_mul(nb, nb.map_range(py, hc_y + 0.018, hc_y + 0.044, 0.0, 1.0),
                        nb.map_range(pz, eye_z - 0.100, eye_z - 0.060, 0.0, 1.0))
        m_side = _m_mul(nb, nb.map_range(py, hc_y - 0.030, hc_y + 0.000, 0.0, 1.0),
                        nb.map_range(pz, eye_z + 0.016, eye_z + 0.044, 0.0, 1.0))
        m_crown = _m_mul(nb, nb.map_range(pz, top - 0.120, top - 0.090, 0.0, 1.0),
                         nb.map_range(py, hc_y - 0.040, hc_y - 0.014, 0.0, 1.0))
        m_sideburn = _m_mul(nb, _m_band(nb, abs_px, 0.060, 0.070, 0.076, 0.084),
                            _m_band(nb, pz, eye_z - 0.038, eye_z - 0.026, eye_z + 0.026, eye_z + 0.040))
        m_sideburn = _m_mul(nb, m_sideburn, nb.map_range(py, hc_y - 0.075, hc_y - 0.045, 1.0, 0.0))
        mask = nb.math("MAXIMUM", nb.math("MAXIMUM", m_back, m_side), nb.math("MAXIMUM", m_crown, nb.math("MULTIPLY", m_sideburn, nb.value(0.82))), clamp=True)
        ear_y = _m_mul(nb, nb.map_range(py, hc_y - 0.044, hc_y - 0.030, 0.0, 1.0),
                       nb.map_range(py, hc_y + 0.022, hc_y + 0.036, 1.0, 0.0))
        ear_z = _m_mul(nb, nb.map_range(pz, eye_z - 0.052, eye_z - 0.036, 0.0, 1.0),
                       nb.map_range(pz, eye_z + 0.034, eye_z + 0.048, 1.0, 0.0))
        ear_x = nb.map_range(abs_px, 0.068, 0.078, 0.0, 1.0)
        ear_mask2 = _m_mul(nb, _m_mul(nb, ear_y, ear_z), ear_x)
        hair_mask = _m_mul(nb, mask, _m_sub(nb, nb.value(1.0), ear_mask2))
        streak_vec = nb.mapping(obj_co, scale=(150.0, 150.0, 22.0))
        streak = nb.noise(streak_vec, 1.0, 4.0, 0.66, 1.1)
        clump = nb.noise(obj_co, 60.0, 3.0, 0.6, 0.6)
        hair_mix = _m_mul(nb, streak, nb.map_range(clump, 0.3, 0.7, 0.7, 1.15))
        hair_col = nb.mix(hair_mix, nb.rgb(scale_color(hair_tint, 0.42)), nb.rgb(scale_color(hair_tint, 1.65)))
        col = nb.mix(hair_mask, col, hair_col)
        hair_rough = nb.map_range(streak, 0.3, 0.7, 0.56, 0.76)
        rough = nb.mix_float(hair_mask, rough, hair_rough)
        hair_h = _m_mul(nb, _m_add(nb, _m_mul(nb, streak, nb.value(0.7)), _m_mul(nb, clump, nb.value(0.3))), hair_mask)
        normal = nb.bump(hair_h, strength=0.55, distance=0.0016, normal=normal)

    return finalize_zone(name, group, nb, col, rough, nb.value(0.0), normal)


def make_eye_zone(name: str, eye_texture_path: str, group: str = "skin") -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    tex = nb.uv_image(eye_texture_path, "UVMap", "sRGB")
    col = tex.outputs["Color"]
    lum = nb.rgb_to_bw(col)
    sclera = nb.map_range(lum, 0.34, 0.70, 0.0, 1.0)
    # off-white, slightly warm sclera so eyes stop reading as bright glass bulbs
    col = nb.mix(nb.math("MULTIPLY", sclera, 0.50, clamp=True), col, nb.rgb(hex_lin("#b3a698")), blend="MIX")
    # deepen iris/pupil contrast and add a dark limbal ring gradient
    iris = nb.math("SUBTRACT", 1.0, sclera, clamp=True)
    col = nb.mix(nb.math("MULTIPLY", iris, 0.24, clamp=True), col, nb.rgb(hex_lin("#1a110d")), blend="MIX")
    # wet cornea (iris) vs slightly satin sclera + clearcoat for a wet catchlight
    rough = nb.mix_float(sclera, nb.value(0.045), nb.value(0.24))
    z = finalize_zone(name, group, nb, col, rough, nb.value(0.0), None)
    return z


def make_alpha_card_zone(name: str, texture_path: str, tint_hex: str = "#2d241b", group: str = "skin", rough: float = 0.72, highlight_hex: Optional[str] = None, alpha_boost: float = 1.0) -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    tex = nb.uv_image(texture_path, "UVMap", "sRGB")
    gray = nb.rgb_to_bw(tex.outputs["Color"])
    # strand-wise two-tone tint: dark roots, lighter hair tips from the card's luminance
    dark = hex_lin(tint_hex)
    light = hex_lin(highlight_hex or "#6a5440")
    strand = nb.map_range(gray, 0.0, 0.55, 0.0, 1.0)
    col = nb.mix(strand, nb.rgb(scale_color(dark, 0.75)), nb.rgb(scale_color(light, 0.95)))
    obj_co = nb.texcoord("Object")
    nvar = nb.noise(obj_co, 140.0, 3.0, 0.6, 0.6)
    col = nb.mix(nb.map_range(nvar, 0.35, 0.68, 0.0, 0.35), col, nb.rgb(scale_color(light, 1.15)))
    alpha = tex.outputs["Alpha"]
    if alpha_boost != 1.0:
        alpha = nb.math("MULTIPLY", alpha, nb.value(alpha_boost), clamp=True)
    normal = nb.bump(nb.math("MULTIPLY", gray, 0.6), strength=0.45, distance=0.0012)
    z = finalize_zone(name, group, nb, col, nb.value(rough), nb.value(0.0), normal, alpha=alpha, has_alpha=True)
    return z


def make_nail_zone(name: str, tint_hex: str = "#b99f8c", group: str = "skin") -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    obj_co = nb.texcoord("Object")
    tint = hex_lin(tint_hex)
    n = nb.noise(obj_co, 55.0, 3.0, 0.55, 0.5)
    col = nb.mix(nb.map_range(n, 0.34, 0.72, 0.0, 0.42), nb.rgb(tint), nb.rgb(scale_color(tint, 0.78)))
    streak = nb.noise(nb.mapping(obj_co, scale=(1.4, 1.4, 6.0)), 140.0, 3.0, 0.52, 0.5)
    col = nb.mix(nb.map_range(streak, 0.40, 0.74, 0.0, 0.24), col, nb.rgb(scale_color(tint, 1.08)))
    grime = nb.noise(obj_co, 24.0, 3.0, 0.62, 0.6)
    col = nb.mix(nb.map_range(grime, 0.42, 0.80, 0.0, 0.40), col, nb.rgb(scale_color(tint, 0.54)))
    chips = nb.noise(nb.mapping(obj_co, scale=(5.0, 5.0, 0.9)), 80.0, 2.0, 0.6, 0.7)
    col = nb.mix(nb.map_range(chips, 0.62, 0.78, 0.0, 0.55), col, nb.rgb(hex_lin("#3a2e25")))
    rough = nb.map_range(nb.noise(obj_co, 34.0, 3.0, 0.55, 0.7), 0.3, 0.7, 0.34, 0.56)
    normal = nb.bump(_m_add(nb, nb.value(0.35), _m_mul(nb, streak, nb.value(0.65))), strength=0.26, distance=0.0005)
    return finalize_zone(name, group, nb, col, rough, nb.value(0.0), normal)


def make_cuticle_zone(name: str = "SkinCuticle", group: str = "skin") -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    obj_co = nb.texcoord("Object")
    base = hex_lin("#8a6c59")
    n = nb.noise(obj_co, 70.0, 3.0, 0.58, 0.6)
    col = nb.mix(nb.map_range(n, 0.30, 0.72, 0.0, 1.0), nb.rgb(scale_color(base, 1.12)), nb.rgb(scale_color(base, 0.60)))
    grime = nb.noise(obj_co, 180.0, 3.0, 0.62, 0.7)
    col = nb.mix(nb.map_range(grime, 0.44, 0.78, 0.0, 1.0), col, nb.rgb(hex_lin("#41342a")))
    rough = nb.map_range(n, 0.3, 0.7, 0.52, 0.72)
    normal = nb.bump(n, strength=0.32, distance=0.00035)
    return finalize_zone(name, group, nb, col, rough, nb.value(0.0), normal)


def make_nail_dirt_zone(name: str = "SkinNailDirt", group: str = "skin") -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    obj_co = nb.texcoord("Object")
    base = hex_lin("#30261f")
    n = nb.noise(obj_co, 95.0, 3.0, 0.62, 0.8)
    col = nb.mix(nb.map_range(n, 0.30, 0.74, 0.0, 1.0), nb.rgb(scale_color(base, 0.70)), nb.rgb(scale_color(base, 1.40)))
    rough = nb.map_range(n, 0.3, 0.7, 0.74, 0.92)
    normal = nb.bump(n, strength=0.25, distance=0.0003)
    return finalize_zone(name, group, nb, col, rough, nb.value(0.0), normal)


def make_hair_zone(name: str, tint_hex: str = "#3a2d22", group: str = "skin", rough: float = 0.68) -> ZoneMaterial:
    mat, nb = new_zone_material(name, group)
    obj_co = nb.texcoord("Object")
    tint = hex_lin(tint_hex)
    # Hair strand direction along z with fine streak noise
    vec = nb.mapping(obj_co, scale=(120.0, 120.0, 28.0))
    streak = nb.noise(vec, 1.0, 4.0, 0.65, 0.8)
    col = nb.mix(streak, nb.rgb(scale_color(tint, 0.6)), nb.rgb(scale_color(tint, 1.5)))
    rough_v = nb.map_range(streak, 0.3, 0.7, rough - 0.08, rough + 0.1)
    normal = nb.bump(streak, strength=0.5, distance=0.0012)
    return finalize_zone(name, group, nb, col, rough_v, nb.value(0.0), normal)


# ---------------------------------------------------------------------------
# Cycles baking
# ---------------------------------------------------------------------------


def image_to_numpy(img: bpy.types.Image) -> np.ndarray:
    w, h = img.size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    return arr.reshape((h, w, 4))


def numpy_to_image(name: str, arr: np.ndarray, colorspace: str = "sRGB", alpha: bool = True) -> bpy.types.Image:
    h, w = arr.shape[0], arr.shape[1]
    img = bpy.data.images.new(name, width=w, height=h, alpha=alpha, float_buffer=False)
    if colorspace != "sRGB":
        img.colorspace_settings.name = colorspace
    arr = np.clip(arr, 0.0, 1.0).astype(np.float32, copy=False)
    if arr.ndim == 3 and arr.shape[2] == 3:
        rgba = np.empty((h, w, 4), dtype=np.float32)
        rgba[:, :, :3] = arr
        rgba[:, :, 3] = 1.0
        img.pixels.foreach_set(rgba.reshape(-1))
        del rgba
    else:
        img.pixels.foreach_set(arr.reshape(-1))
    img.update()
    return img


def save_image(img: bpy.types.Image, path: str, quality: int = 90) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    ext = os.path.splitext(path)[1].lower()
    img.filepath_raw = path
    if ext in (".jpg", ".jpeg"):
        scene = bpy.context.scene
        scene.render.image_settings.file_format = "JPEG"
        scene.render.image_settings.quality = quality
        scene.render.image_settings.color_mode = "RGB"
        img.file_format = "JPEG"
    else:
        img.file_format = "PNG"
        img.filepath_raw = path
    img.save()
    log(f"saved {path} ({os.path.getsize(path)} bytes, {img.size[0]}x{img.size[1]})")


def _resize_atlas(arr: np.ndarray, target: int) -> np.ndarray:
    h, w = arr.shape[0], arr.shape[1]
    if w <= target:
        return arr
    factor = max(1, w // target)
    if factor * target != w:
        return arr
    channels = arr.shape[2]
    return arr.reshape(target, factor, target, factor, channels).mean(axis=(1, 3))


def composite_atlases(group: str, raw: Dict[str, bpy.types.Image], out_dir: str, prefix: str, size: int, has_alpha: bool, jpeg_quality: int = 90, map_sizes: Optional[Dict[str, int]] = None) -> Dict[str, str]:
    albedo = image_to_numpy(raw["albedo"])
    rough = image_to_numpy(raw["rough"])
    metal = image_to_numpy(raw["metal"])
    ao = image_to_numpy(raw["ao"])
    sizes = {"albedo": size, "normal": size, "orm": size}
    if map_sizes:
        sizes.update({k: v for k, v in map_sizes.items() if v})
    paths: Dict[str, str] = {}
    albedo_rgb = albedo[:, :, :3].copy()
    if has_alpha:
        alpha = image_to_numpy(raw["alpha"])
        mask = alpha[:, :, 0]
        # brows/lashes cards -> alpha; solid skin remains opaque
        albedo_rgba = np.ones((size, size, 4), dtype=np.float32)
        albedo_rgba[:, :, :3] = albedo_rgb
        albedo_rgba[:, :, 3] = mask
        albedo_rgba = _resize_atlas(albedo_rgba, sizes["albedo"])
        img = numpy_to_image(f"{prefix}_albedo_final", albedo_rgba, "sRGB", alpha=True)
        path = os.path.join(out_dir, f"{prefix}_albedo.png")
        save_image(img, path, jpeg_quality)
        paths["albedo"] = path
    else:
        albedo_rgb = _resize_atlas(albedo_rgb, sizes["albedo"])
        img = numpy_to_image(f"{prefix}_albedo_final", albedo_rgb, "sRGB", alpha=False)
        path = os.path.join(out_dir, f"{prefix}_albedo.jpg")
        save_image(img, path, jpeg_quality)
        paths["albedo"] = path

    normal = image_to_numpy(raw["normal"])[:, :, :3].copy()
    normal = _resize_atlas(normal, sizes["normal"])
    img_n = numpy_to_image(f"{prefix}_normal_final", normal, "Non-Color", alpha=False)
    path_n = os.path.join(out_dir, f"{prefix}_normal.jpg")
    save_image(img_n, path_n, 94)
    paths["normal"] = path_n

    orm = np.ones((size, size, 4), dtype=np.float32)
    orm[:, :, 0] = np.clip(ao[:, :, 0] * 0.55 + 0.45, 0.0, 1.0)
    orm[:, :, 1] = np.clip(rough[:, :, 0], 0.02, 1.0)
    orm[:, :, 2] = np.clip(metal[:, :, 0], 0.0, 1.0)
    orm = _resize_atlas(orm, sizes["orm"])
    img_orm = numpy_to_image(f"{prefix}_orm_final", orm, "Non-Color", alpha=False)
    path_orm = os.path.join(out_dir, f"{prefix}_orm.jpg")
    save_image(img_orm, path_orm, 92)
    paths["orm"] = path_orm
    return paths


def _set_zone_target(zm: ZoneMaterial, img: bpy.types.Image) -> None:
    nt = zm.material.node_tree
    if zm.bake_target_node is None:
        node = nt.nodes.new("ShaderNodeTexImage")
        node.name = "BAKE_TARGET"
        node.label = "BAKE_TARGET"
        zm.bake_target_node = node
    zm.bake_target_node.image = img
    for n in nt.nodes:
        n.select = False
    zm.bake_target_node.select = True
    nt.nodes.active = zm.bake_target_node


def _zone_output_mode(zm: ZoneMaterial, mode: str) -> None:
    nt = zm.material.node_tree
    out = zm.output_node
    if out is None:
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    if mode == "normal" or mode == "ao":
        nt.links.new(zm.principled.outputs["BSDF"], out.inputs["Surface"])
        return
    if zm.emission_node is None:
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Strength"].default_value = 1.0
        zm.emission_node = em
    em = zm.emission_node
    for link in list(em.inputs["Color"].links):
        nt.links.remove(link)
    if mode == "albedo":
        nt.links.new(zm.base_color, em.inputs["Color"])
    elif mode == "rough":
        nt.links.new(zm.roughness, em.inputs["Color"])
    elif mode == "metal":
        nt.links.new(zm.metallic, em.inputs["Color"])
    elif mode == "alpha":
        if zm.alpha is not None:
            nt.links.new(zm.alpha, em.inputs["Color"])
        else:
            em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def bake_material_group(
    obj: bpy.types.Object,
    zones: Sequence[ZoneMaterial],
    group: str,
    size: int,
    out_dir: str,
    prefix: str,
    has_alpha: bool = False,
    ao_samples: int = 12,
    jpeg_quality: int = 90,
    map_sizes: Optional[Dict[str, int]] = None,
) -> Dict[str, str]:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 12
    scene.render.bake.use_clear = True
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.normal_space = "TANGENT"
    scene.render.bake.normal_r = "POS_X"
    scene.render.bake.normal_g = "POS_Y"
    scene.render.bake.normal_b = "POS_Z"
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    scene.render.bake.use_pass_color = True

    # isolate the group object for baking
    hidden = []
    for o in bpy.context.scene.objects:
        if o is obj:
            continue
        if not o.hide_render:
            o.hide_render = True
            hidden.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    w, h = size, size
    raw_names = ["albedo", "rough", "metal", "normal", "ao"] + (["alpha"] if has_alpha else [])
    raw: Dict[str, bpy.types.Image] = {}
    for nm in raw_names:
        img = bpy.data.images.new(f"{prefix}_{nm}_raw", width=w, height=h, alpha=False, float_buffer=False)
        if nm not in ("albedo",):
            img.colorspace_settings.name = "Non-Color"
        raw[nm] = img

    def do_bake(pass_name: str, mode: str, samples: int = 1):
        img = raw[pass_name]
        for zm in zones:
            _set_zone_target(zm, img)
            _zone_output_mode(zm, mode)
        scene.cycles.samples = samples
        img.pixels.foreach_set(np.zeros(w * h * 4, dtype=np.float32))
        if pass_name == "normal":
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=12, use_clear=True)
        elif pass_name == "ao":
            bpy.ops.object.bake(type="AO", margin=12, use_clear=True)
        else:
            bpy.ops.object.bake(type="EMIT", margin=12, use_clear=True)

    do_bake("albedo", "albedo", 1)
    do_bake("rough", "rough", 1)
    do_bake("metal", "metal", 1)
    do_bake("normal", "normal", 4)
    do_bake("ao", "ao", ao_samples)
    if has_alpha:
        do_bake("alpha", "alpha", 1)

    paths = composite_atlases(group, raw, out_dir, prefix, size, has_alpha, jpeg_quality, map_sizes=map_sizes)

    # free large raw images to keep memory stable across many bakes
    for nm, img in list(raw.items()):
        try:
            if img.name in bpy.data.images:
                bpy.data.images.remove(img)
        except Exception:
            pass
    raw.clear()

    for o in hidden:
        o.hide_render = False
    return paths


def make_baked_material(name: str, albedo_path: str, normal_path: str, orm_path: str, alpha_mode: str = "OPAQUE") -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is not None:
        bpy.data.materials.remove(mat)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (500, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb = nt.nodes.new("ShaderNodeTexImage")
    alb.image = load_image_cached(albedo_path, "sRGB")
    alb.image.colorspace_settings.name = "sRGB"
    alb.location = (-520, 260)
    nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])

    ntex = nt.nodes.new("ShaderNodeTexImage")
    ntex.image = load_image_cached(normal_path, "Non-Color")
    ntex.image.colorspace_settings.name = "Non-Color"
    ntex.location = (-520, -20)
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.location = (-220, -20)
    nmap.inputs["Strength"].default_value = 1.0
    nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    orm = nt.nodes.new("ShaderNodeTexImage")
    orm.image = load_image_cached(orm_path, "Non-Color")
    orm.image.colorspace_settings.name = "Non-Color"
    orm.location = (-520, -300)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.location = (-220, -300)
    nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # glTF settings group for occlusion
    group = bpy.data.node_groups.get("glTF Material Output")
    if group is None:
        group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gnode = nt.nodes.new("ShaderNodeGroup")
    gnode.node_tree = group
    gnode.location = (180, -320)
    nt.links.new(sep.outputs["Red"], gnode.inputs["Occlusion"])

    if alpha_mode != "OPAQUE":
        # explicit alpha-clip math node so the glTF exporter emits alphaMode MASK
        clip = nt.nodes.new("ShaderNodeMath")
        clip.operation = "GREATER_THAN"
        clip.inputs[1].default_value = 0.35
        clip.location = (-40, -120)
        nt.links.new(alb.outputs["Alpha"], clip.inputs[0])
        nt.links.new(clip.outputs[0], bsdf.inputs["Alpha"])
    mat["alpha_mode"] = alpha_mode
    mat.use_backface_culling = True
    return mat


def downscale_image(src_path: str, dst_path: str, size: int, is_srgb: bool = True) -> str:
    """Downscale atlas with Blender's image API + box filter in numpy."""
    img = bpy.data.images.load(src_path, check_existing=False)
    arr = image_to_numpy(img)
    h, w = arr.shape[0], arr.shape[1]
    factor = w // size
    if factor > 1:
        arr = arr.reshape(size, factor, size, factor, 4).mean(axis=(1, 3))
    out = bpy.data.images.new(os.path.basename(dst_path), width=size, height=size, alpha=True, float_buffer=False)
    if not is_srgb:
        out.colorspace_settings.name = "Non-Color"
    else:
        out.colorspace_settings.name = "sRGB"
    out.pixels.foreach_set(arr.astype(np.float32).reshape(-1))
    out.update()
    save_image(out, dst_path, 90)
    bpy.data.images.remove(img)
    return dst_path

