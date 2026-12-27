"""PBR source materials, Cycles baking, texture packing and GLB export.

Runs inside Blender 4.2 LTS. Source look-dev maps are CC0 ambientCG 2K JPGs
(Color / NormalGL / Roughness) cached outside the repository by
fetch_cc0_textures.py. Bakes use Object-space tiling so grain/scale is in
real metres, independent of the final atlas UV layout.
"""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from ww1_geom import SRC_KEYS


# ---------------------------------------------------------------------------
# Graph helper
# ---------------------------------------------------------------------------

class G:
    def __init__(self, nt):
        self.nt = nt
        self.nodes = nt.nodes
        self.links = nt.links

    def n(self, kind, x=0, y=0, **props):
        node = self.nodes.new(kind)
        node.location = (x, y)
        for key, val in props.items():
            setattr(node, key, val)
        return node

    def feed(self, sock, val):
        if isinstance(val, bpy.types.NodeSocket):
            self.links.new(val, sock)
        elif isinstance(val, bpy.types.Node):
            self.links.new(val.outputs[0], sock)
        else:
            sock.default_value = val

    def math(self, op, a, b=None, c=None, clamp=False):
        node = self.n("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.feed(node.inputs[0], a)
        if b is not None:
            self.feed(node.inputs[1], b)
        if c is not None:
            self.feed(node.inputs[2], c)
        return node.outputs[0]

    def mix(self, blend, fac, a, b):
        node = self.n("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        self.feed(node.inputs[0], fac)
        self.feed(node.inputs[6], a)
        self.feed(node.inputs[7], b)
        return node.outputs[2]

    def mixf(self, fac, a, b):
        node = self.n("ShaderNodeMix", data_type="FLOAT")
        self.feed(node.inputs[0], fac)
        self.feed(node.inputs[2], a)
        self.feed(node.inputs[3], b)
        return node.outputs[0]

    def maprange(self, val, fmin, fmax, tmin, tmax, clamp=True):
        node = self.n("ShaderNodeMapRange", clamp=clamp)
        self.feed(node.inputs[0], val)
        self.feed(node.inputs[1], fmin)
        self.feed(node.inputs[2], fmax)
        self.feed(node.inputs[3], tmin)
        self.feed(node.inputs[4], tmax)
        return node.outputs[0]

    def hsv(self, color, value_socket=None, sat_socket=None):
        node = self.n("ShaderNodeHueSaturation")
        self.feed(node.inputs["Color"], color)
        if value_socket is not None:
            self.feed(node.inputs["Value"], value_socket)
        if sat_socket is not None:
            self.feed(node.inputs["Saturation"], sat_socket)
        return node.outputs["Color"]

    def box_tex(self, image, coord, scale, blend=0.0):
        mapping = self.n("ShaderNodeMapping")
        mapping.vector_type = "POINT"
        self.feed(mapping.inputs["Vector"], coord)
        mapping.inputs["Scale"].default_value = (scale, scale, scale)
        tex = self.n("ShaderNodeTexImage", image=image)
        tex.projection = "BOX"
        tex.projection_blend = blend
        self.feed(tex.inputs["Vector"], mapping.outputs[0])
        return tex

    def flat_tex(self, image, vector):
        tex = self.n("ShaderNodeTexImage", image=image)
        tex.projection = "FLAT"
        self.feed(tex.inputs["Vector"], vector)
        return tex

    def noise(self, coord, scale, detail=2.0, rough=0.55, distortion=0.0):
        node = self.n("ShaderNodeTexNoise")
        node.noise_dimensions = "3D"
        self.feed(node.inputs["Vector"], coord)
        node.inputs["Scale"].default_value = scale
        node.inputs["Detail"].default_value = detail
        node.inputs["Roughness"].default_value = rough
        node.inputs["Distortion"].default_value = distortion
        return node.outputs["Fac"]


# ---------------------------------------------------------------------------
# Source materials
# ---------------------------------------------------------------------------

def load_source_maps(cache_dir: Path) -> dict:
    maps = {}
    for asset_id in ("Wood067", "Wood049", "Metal032", "Metal046B", "Metal055A", "Metal048A", "Leather030"):
        maps[asset_id] = {}
        for map_name, colorspace in (("Color", "sRGB"), ("Roughness", "Non-Color")):
            path = cache_dir / asset_id / f"{asset_id}_{map_name}.jpg"
            img = bpy.data.images.load(str(path), check_existing=True)
            img.colorspace_settings.name = colorspace
            maps[asset_id][map_name] = img
    return maps


def _glass_common(g, tc, cfg):
    """Pointiness edge mask + AO crevice mask shared by all materials."""
    geo = g.n("ShaderNodeNewGeometry")
    edge = g.maprange(geo.outputs["Pointiness"], 0.512, 0.60, 0.0, 1.0)
    en = g.noise(tc.outputs["Object"], 38.0, 2.0, 0.55)
    edge_n = g.maprange(en, 0.30, 0.62, 0.0, 1.0)
    edge_mask = g.math("MULTIPLY", edge, edge_n, clamp=True)
    ao = g.n("ShaderNodeAmbientOcclusion")
    ao.samples = 6
    ao.only_local = True
    ao.inputs["Distance"].default_value = 0.035
    crev = g.math("SUBTRACT", 1.0, ao.outputs["AO"], clamp=True)
    crev = g.math("MULTIPLY", crev, crev, clamp=True)
    sep = g.n("ShaderNodeSeparateXYZ")
    g.feed(sep.inputs[0], tc.outputs["Object"])
    return edge_mask, crev, sep


def _apply_wear(g, tc, cfg, color, rough, metal, edge_mask, crev, sep, opts):
    mud_color = cfg.get("mud_color", (0.048, 0.036, 0.025, 1.0))
    mud_amount = cfg.get("mud_amount", 0.0) * opts.get("mud_scale", 1.0)
    edge_amt = opts.get("wear", 0.0)
    if edge_amt > 0:
        efac = g.math("MULTIPLY", edge_mask, edge_amt, clamp=True)
        color = g.mix("MIX", efac, color, opts["wear_color"])
        rough = g.mixf(efac, rough, opts["wear_rough"])
        metal = g.mixf(efac, metal, opts.get("wear_metal", metal))
    crev_amt = opts.get("crevice", 0.35)
    ccol = opts.get("crevice_color", (0.022, 0.018, 0.014, 1.0))
    cfac = g.math("MULTIPLY", crev, crev_amt, clamp=True)
    color = g.mix("MIX", cfac, color, ccol)
    rough = g.mixf(g.math("MULTIPLY", crev, min(crev_amt, 0.5), clamp=True), rough, 0.86)
    if mud_amount > 0:
        z = g.maprange(sep.outputs["Z"], cfg["mud_lo"], cfg["mud_hi"], 0.0, 1.0)
        mn = g.noise(tc.outputs["Object"], 17.0, 3.0, 0.62)
        mtex = g.maprange(mn, 0.36, 0.62, 0.0, 1.0)
        base = g.math("ADD", g.math("MULTIPLY", z, 0.95), g.math("MULTIPLY", crev, 0.35), clamp=True)
        mfac = g.math("MULTIPLY", g.math("MULTIPLY", base, mtex), mud_amount, clamp=True)
        color = g.mix("MIX", mfac, color, mud_color)
        rough = g.mixf(mfac, rough, 0.93)
        metal = g.mixf(mfac, metal, 0.0)
    return color, rough, metal


def _build_wood(g, maps, cfg):
    tc = g.n("ShaderNodeTexCoord")
    sep = g.n("ShaderNodeSeparateXYZ")
    g.feed(sep.inputs[0], tc.outputs["Object"])
    scale = cfg.get("wood_scale", 2.5)
    u = g.math("MULTIPLY", sep.outputs["Y"], scale)
    vraw = g.math("ADD", sep.outputs["Z"], g.math("MULTIPLY", sep.outputs["X"], 0.32))
    v = g.math("MULTIPLY", vraw, scale)
    comb = g.n("ShaderNodeCombineXYZ")
    g.feed(comb.inputs[0], u)
    g.feed(comb.inputs[1], v)
    u2 = g.math("ADD", g.math("MULTIPLY", u, 1.43), 0.37)
    v2 = g.math("ADD", g.math("MULTIPLY", v, 1.43), 0.19)
    comb2 = g.n("ShaderNodeCombineXYZ")
    g.feed(comb2.inputs[0], u2)
    g.feed(comb2.inputs[1], v2)
    c1 = g.flat_tex(maps["Wood067"]["Color"], comb.outputs[0])
    r1 = g.flat_tex(maps["Wood067"]["Roughness"], comb.outputs[0])
    c2 = g.flat_tex(maps["Wood049"]["Color"], comb2.outputs[0])
    col = g.mix("MIX", 0.42, c1.outputs["Color"], c2.outputs["Color"])
    col = g.mix("MULTIPLY", 1.0, col, cfg.get("wood_tint", (0.62, 0.48, 0.36, 1.0)))
    var_n = g.noise(tc.outputs["Object"], 4.5, 3.0, 0.55, distortion=0.4)
    var_v = g.maprange(var_n, 0.28, 0.72, 0.80, 1.14)
    col = g.hsv(col, value_socket=var_v)
    rough = g.maprange(r1.outputs["Color"], 0.0, 1.0, 0.42, 0.62)
    oil = g.maprange(g.noise(tc.outputs["Object"], 11.0, 2.0, 0.5), 0.38, 0.68, 0.0, 1.0)
    rough = g.mixf(g.math("MULTIPLY", oil, 0.55), rough, 0.38)
    metal = g.math("MULTIPLY", 0.0, 1.0)
    edge_mask, crev, sep_obj = _glass_common(g, tc, cfg)
    col, rough, metal = _apply_wear(
        g, tc, cfg, col, rough, metal, edge_mask, crev, sep_obj,
        {
            "wear": 0.42,
            "wear_color": cfg.get("wood_edge", (0.50, 0.37, 0.24, 1.0)),
            "wear_rough": 0.74,
            "crevice": 0.42,
            "crevice_color": (0.035, 0.024, 0.016, 1.0),
            "mud_scale": 1.0,
        },
    )
    bump1 = g.n("ShaderNodeBump")
    bump1.inputs["Strength"].default_value = 0.55
    bump1.inputs["Distance"].default_value = 0.0040
    g.feed(bump1.inputs["Height"], r1.outputs["Color"])
    micro = g.noise(tc.outputs["Object"], 95.0, 2.0, 0.6)
    bump2 = g.n("ShaderNodeBump")
    bump2.inputs["Strength"].default_value = 0.35
    bump2.inputs["Distance"].default_value = 0.0012
    g.feed(bump2.inputs["Height"], micro)
    g.feed(bump2.inputs["Normal"], bump1.outputs["Normal"])
    return col, rough, metal, bump2.outputs["Normal"]


def _build_steel(g, maps, cfg, *, tint, rough_lo, rough_hi, wear_amt, wear_color, wear_rough, crevice, scale=2.4, metal_base=1.0, hard=0.0, bump_strength=0.18, crevice_color=(0.02, 0.017, 0.014, 1.0), mud_scale=1.0, flat_mix=0.0, flat_color=(0.03, 0.034, 0.042, 1.0)):
    tc = g.n("ShaderNodeTexCoord")
    coord = tc.outputs["Object"]
    base_tex = g.box_tex(maps["Metal046B"]["Color"], coord, scale, 0.22)
    base_r = g.box_tex(maps["Metal046B"]["Roughness"], coord, scale, 0.22)
    wear_tex = g.box_tex(maps["Metal055A"]["Color"], coord, scale * 1.6, 0.25)
    wear_r = g.box_tex(maps["Metal055A"]["Roughness"], coord, scale * 1.6, 0.25)
    fine_tex = g.box_tex(maps["Metal032"]["Color"], coord, scale * 2.1, 0.25)
    col = g.mix("MULTIPLY", 1.0, base_tex.outputs["Color"], tint)
    if flat_mix > 0:
        col = g.mix("MIX", flat_mix, col, flat_color)
    if hard > 0:
        col = g.mix("MIX", hard, col, (0.045, 0.045, 0.05, 1.0))
    var_n = g.noise(coord, 7.0, 3.0, 0.55)
    col = g.hsv(col, value_socket=g.maprange(var_n, 0.3, 0.7, 0.80, 1.18))
    rough = g.maprange(base_r.outputs["Color"], 0.0, 1.0, rough_lo, rough_hi)
    metal = g.math("MULTIPLY", metal_base, 1.0)
    edge_mask, crev, sep_obj = _glass_common(g, tc, cfg)
    # worn edges show brighter bare steel sourced from Metal055A
    efac = g.math("MULTIPLY", edge_mask, wear_amt, clamp=True)
    wear_col = g.mix("MULTIPLY", 1.0, wear_tex.outputs["Color"], wear_color)
    col = g.mix("MIX", efac, col, wear_col)
    rough = g.mixf(efac, rough, wear_rough)
    col, rough, metal = _apply_wear(
        g, tc, cfg, col, rough, metal, edge_mask, crev, sep_obj,
        {"wear": 0.0, "crevice": crevice, "crevice_color": crevice_color, "mud_scale": mud_scale},
    )
    bump1 = g.n("ShaderNodeBump")
    bump1.inputs["Strength"].default_value = bump_strength * 2.2
    bump1.inputs["Distance"].default_value = 0.0017
    g.feed(bump1.inputs["Height"], fine_tex.outputs["Color"])
    scr = g.noise(coord, 70.0, 1.5, 0.5, distortion=1.8)
    bump2 = g.n("ShaderNodeBump")
    bump2.inputs["Strength"].default_value = 0.25
    bump2.inputs["Distance"].default_value = 0.0009
    g.feed(bump2.inputs["Height"], scr)
    g.feed(bump2.inputs["Normal"], bump1.outputs["Normal"])
    return col, rough, metal, bump2.outputs["Normal"]


def _build_brass(g, maps, cfg):
    tc = g.n("ShaderNodeTexCoord")
    coord = tc.outputs["Object"]
    base_tex = g.box_tex(maps["Metal048A"]["Color"], coord, 4.0, 0.25)
    base_r = g.box_tex(maps["Metal048A"]["Roughness"], coord, 4.0, 0.25)
    col = g.mix("MULTIPLY", 1.0, base_tex.outputs["Color"], (0.31, 0.24, 0.13, 1.0))
    col = g.mix("MIX", 0.35, col, (0.14, 0.108, 0.058, 1.0))
    rough = g.maprange(base_r.outputs["Color"], 0.0, 1.0, 0.42, 0.64)
    metal = g.math("MULTIPLY", 1.0, 1.0)
    edge_mask, crev, sep_obj = _glass_common(g, tc, cfg)
    col, rough, metal = _apply_wear(
        g, tc, cfg, col, rough, metal, edge_mask, crev, sep_obj,
        {
            "wear": 0.35,
            "wear_color": (0.42, 0.31, 0.14, 1.0),
            "wear_rough": 0.38,
            "crevice": 0.55,
            "crevice_color": (0.10, 0.085, 0.035, 1.0),
            "mud_scale": 0.6,
        },
    )
    bump = g.n("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.38
    bump.inputs["Distance"].default_value = 0.0012
    g.feed(bump.inputs["Height"], base_r.outputs["Color"])
    return col, rough, metal, bump.outputs["Normal"]


def _build_leather(g, maps, cfg):
    tc = g.n("ShaderNodeTexCoord")
    coord = tc.outputs["Object"]
    base_tex = g.box_tex(maps["Leather030"]["Color"], coord, 7.0, 0.25)
    base_r = g.box_tex(maps["Leather030"]["Roughness"], coord, 7.0, 0.25)
    col = g.mix("MULTIPLY", 1.0, base_tex.outputs["Color"], (0.235, 0.155, 0.095, 1.0))
    var_n = g.noise(coord, 9.0, 3.0, 0.6)
    col = g.hsv(col, value_socket=g.maprange(var_n, 0.3, 0.7, 0.72, 1.15))
    rough = g.maprange(base_r.outputs["Color"], 0.0, 1.0, 0.56, 0.78)
    metal = g.math("MULTIPLY", 0.0, 1.0)
    edge_mask, crev, sep_obj = _glass_common(g, tc, cfg)
    col, rough, metal = _apply_wear(
        g, tc, cfg, col, rough, metal, edge_mask, crev, sep_obj,
        {
            "wear": 0.50,
            "wear_color": (0.165, 0.105, 0.058, 1.0),
            "wear_rough": 0.80,
            "crevice": 0.50,
            "crevice_color": (0.016, 0.010, 0.007, 1.0),
            "mud_scale": 0.16,
        },
    )
    bump1 = g.n("ShaderNodeBump")
    bump1.inputs["Strength"].default_value = 0.80
    bump1.inputs["Distance"].default_value = 0.0030
    g.feed(bump1.inputs["Height"], base_tex.outputs["Color"])
    grain = g.noise(coord, 160.0, 2.0, 0.6)
    bump2 = g.n("ShaderNodeBump")
    bump2.inputs["Strength"].default_value = 0.42
    bump2.inputs["Distance"].default_value = 0.0009
    g.feed(bump2.inputs["Height"], grain)
    g.feed(bump2.inputs["Normal"], bump1.outputs["Normal"])
    return col, rough, metal, bump2.outputs["Normal"]


def _build_iron(g, maps, cfg):
    tc = g.n("ShaderNodeTexCoord")
    coord = tc.outputs["Object"]
    base_tex = g.box_tex(maps["Metal046B"]["Color"], coord, 3.4, 0.25)
    base_r = g.box_tex(maps["Metal046B"]["Roughness"], coord, 3.4, 0.25)
    wear_tex = g.box_tex(maps["Metal055A"]["Color"], coord, 6.0, 0.25)
    col = g.mix("MIX", 0.92, base_tex.outputs["Color"], (0.021, 0.020, 0.019, 1.0))
    var_n = g.noise(coord, 15.0, 3.0, 0.6)
    col = g.hsv(col, value_socket=g.maprange(var_n, 0.3, 0.7, 0.95, 1.05))
    rough = g.maprange(base_r.outputs["Color"], 0.0, 1.0, 0.60, 0.84)
    metal = g.math("MULTIPLY", 0.86, 1.0)
    edge_mask, crev, sep_obj = _glass_common(g, tc, cfg)
    efac = g.math("MULTIPLY", edge_mask, 0.36, clamp=True)
    wear_col = g.mix("MULTIPLY", 1.0, wear_tex.outputs["Color"], (0.46, 0.44, 0.42, 1.0))
    col = g.mix("MIX", efac, col, wear_col)
    rough = g.mixf(efac, rough, 0.48)
    metal = g.mixf(efac, metal, 0.95)
    col, rough, metal = _apply_wear(
        g, tc, cfg, col, rough, metal, edge_mask, crev, sep_obj,
        {"wear": 0.0, "crevice": 0.55, "crevice_color": (0.020, 0.017, 0.014, 1.0), "mud_scale": 1.1},
    )
    pit = g.n("ShaderNodeTexVoronoi", feature="F1")
    g.feed(pit.inputs["Vector"], coord)
    pit.inputs["Scale"].default_value = 190.0
    bump1 = g.n("ShaderNodeBump")
    bump1.inputs["Strength"].default_value = 0.60
    bump1.inputs["Distance"].default_value = 0.0020
    g.feed(bump1.inputs["Height"], pit.outputs["Distance"])
    fine = g.box_tex(maps["Metal032"]["Color"], coord, 9.0, 0.25)
    bump2 = g.n("ShaderNodeBump")
    bump2.inputs["Strength"].default_value = 0.45
    bump2.inputs["Distance"].default_value = 0.0014
    g.feed(bump2.inputs["Height"], fine.outputs["Color"])
    g.feed(bump2.inputs["Normal"], bump1.outputs["Normal"])
    return col, rough, metal, bump2.outputs["Normal"]


def _build_bore(g, maps, cfg):
    col = (0.012, 0.012, 0.013, 1.0)
    rough = g.math("MULTIPLY", 0.62, 1.0)
    metal = g.math("MULTIPLY", 0.55, 1.0)
    bump = g.n("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.0
    return col, rough, metal, bump.outputs["Normal"]


BUILDERS = {
    "wood": _build_wood,
    "wood2": _build_wood,
    "blued": lambda g, maps, cfg: _build_steel(
        g, maps, cfg, tint=cfg.get("blued_tint", (0.58, 0.65, 0.84, 1.0)), rough_lo=0.27, rough_hi=0.46,
        wear_amt=0.52, wear_color=(0.70, 0.72, 0.76, 1.0), wear_rough=0.32, crevice=0.34, scale=2.2,
        hard=cfg.get("blued_hard", 0.0), bump_strength=0.16, mud_scale=0.8, flat_mix=0.44, flat_color=(0.030, 0.034, 0.043, 1.0),
    ),
    "dark_steel": lambda g, maps, cfg: _build_steel(
        g, maps, cfg, tint=(0.34, 0.33, 0.35, 1.0), rough_lo=0.46, rough_hi=0.66,
        wear_amt=0.42, wear_color=(0.62, 0.62, 0.64, 1.0), wear_rough=0.36, crevice=0.48, scale=2.8,
        hard=cfg.get("dark_hard", 0.24), bump_strength=0.22, mud_scale=1.0, flat_mix=0.42, flat_color=(0.020, 0.020, 0.022, 1.0),
    ),
    "brass": _build_brass,
    "leather": _build_leather,
    "iron": _build_iron,
    "bore": _build_bore,
}


def make_src_materials(maps: dict, cfg: dict):
    """Create the eight source materials. Returns (materials dict, metallic sockets)."""
    materials = {}
    metal_sockets = {}
    for key in SRC_KEYS:
        mat = bpy.data.materials.new(f"src_{cfg['id']}_{key}")
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        g = G(nt)
        local_cfg = dict(cfg)
        if key == "wood2":
            local_cfg["wood_tint"] = (0.50, 0.40, 0.30, 1.0)
            local_cfg["wood_scale"] = 3.3
        col, rough, metal, normal = BUILDERS[key](g, maps, local_cfg)
        bsdf = g.n("ShaderNodeBsdfPrincipled")
        g.feed(bsdf.inputs["Base Color"], col)
        g.feed(bsdf.inputs["Roughness"], rough)
        g.feed(bsdf.inputs["Metallic"], metal)
        g.feed(bsdf.inputs["Normal"], normal)
        bsdf.inputs["IOR"].default_value = 1.5
        out = g.n("ShaderNodeOutputMaterial")
        g.links.new(bsdf.outputs[0], out.inputs["Surface"])
        # bake target image node (active node is what bake writes into)
        target = g.n("ShaderNodeTexImage")
        target.name = "BAKE_TARGET"
        nt.nodes.active = target
        # emission nodes for the EMIT colour (albedo) and metallic bakes
        em_color = g.n("ShaderNodeEmission")
        g.feed(em_color.inputs["Color"], col)
        em_color.inputs["Strength"].default_value = 1.0
        em_metal = g.n("ShaderNodeEmission")
        g.feed(em_metal.inputs["Color"], metal)
        em_metal.inputs["Strength"].default_value = 1.0
        materials[key] = mat
        metal_sockets[key] = (out, bsdf, em_color, em_metal)
    return materials, metal_sockets


# ---------------------------------------------------------------------------
# PNG writer / image helpers
# ---------------------------------------------------------------------------

def linear_to_srgb_u8(arr: np.ndarray) -> np.ndarray:
    arr = np.clip(arr, 0.0, 1.0)
    srgb = np.where(arr <= 0.0031308, arr * 12.92, 1.055 * np.power(arr, 1.0 / 2.4) - 0.055)
    return np.clip(np.rint(srgb * 255.0), 0, 255).astype(np.uint8)


def write_png(path: Path, rgb: np.ndarray) -> None:
    rgb = np.ascontiguousarray(rgb, dtype=np.uint8)
    h, w, _ = rgb.shape
    raw = rgb.reshape(h, w * 3)
    prev = np.zeros((w * 3,), dtype=np.uint8)
    body = bytearray()
    for y in range(h):
        row = raw[y]
        sub = row.copy()
        sub[3:] = row[3:] - row[:-3]
        up = row - prev
        options = ((0, row), (1, sub), (2, up))
        ftype, best = min(options, key=lambda item: int(np.abs(item[1].view(np.int8)).sum()))
        body.append(ftype)
        body.extend(best.tobytes())
        prev = row

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(body), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def downsample2(arr: np.ndarray) -> np.ndarray:
    h, w = arr.shape[:2]
    a = arr.astype(np.float32).reshape(h // 2, 2, w // 2, 2, -1).mean(axis=(1, 3))
    return a


def downsample_to(arr: np.ndarray, factor: int) -> np.ndarray:
    out = arr.astype(np.float32)
    for _ in range(factor.bit_length() - 1):
        out = downsample2(out)
    return out


def _img_pixels_linear(img) -> np.ndarray:
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    return buf.reshape(h, w, 4)


def _new_float_image(name: str, res: int, fill):
    img = bpy.data.images.new(name, res, res, alpha=False, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    arr = np.empty((res, res, 4), dtype=np.float32)
    arr[:, :, 0] = fill[0]
    arr[:, :, 1] = fill[1]
    arr[:, :, 2] = fill[2]
    arr[:, :, 3] = 1.0
    img.pixels.foreach_set(arr.reshape(-1))
    return img


def _set_bake_target(src_mats, image):
    for mat in src_mats.values():
        node = mat.node_tree.nodes.get("BAKE_TARGET")
        node.image = image
        mat.node_tree.nodes.active = node


def _set_emit_mode(src_mats, metal_sockets, mode: str):
    for key, mat in src_mats.items():
        out, bsdf, em_color, em_metal = metal_sockets[key]
        nt = mat.node_tree
        for link in list(nt.links):
            if link.to_node == out:
                nt.links.remove(link)
        if mode == "color":
            nt.links.new(em_color.outputs[0], out.inputs["Surface"])
        elif mode == "metal":
            nt.links.new(em_metal.outputs[0], out.inputs["Surface"])
        else:
            nt.links.new(bsdf.outputs[0], out.inputs["Surface"])


def bake_maps(node_objects, res: int, cfg: dict, maps: dict, log=print) -> dict:
    """Bake albedo/normal/roughness/AO/metallic for the given objects.

    Returns dict of uint8 arrays: albedo, normal, orm (H x W x 3).
    """
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.render.bake.margin = max(2, int(round(8 * res / 2048.0)))
    scene.render.bake.use_clear = False
    margin = scene.render.bake.margin
    if scene.world is None:
        scene.world = bpy.data.worlds.new("bake_world")
    scene.world.light_settings.distance = 0.06

    src_mats, metal_sockets = make_src_materials(maps, cfg)
    for obj in node_objects:
        slots = obj.data.materials
        if len(slots) < len(SRC_KEYS):
            for key in SRC_KEYS[len(slots):]:
                slots.append(src_mats[key])
        for idx, key in enumerate(SRC_KEYS):
            slots[idx] = src_mats[key]

    albedo_img = _new_float_image("bake_albedo", res, (0.0, 0.0, 0.0))
    normal_img = _new_float_image("bake_normal", res, (0.5, 0.5, 1.0))
    rough_img = _new_float_image("bake_rough", res, (0.5, 0.5, 0.5))
    ao_img = _new_float_image("bake_ao", res, (1.0, 1.0, 1.0))
    metal_img = _new_float_image("bake_metal", res, (0.0, 0.0, 0.0))

    def select_only(obj):
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj

    def run_pass(kind: str, image, samples: int, **kwargs):
        scene.cycles.samples = samples
        _set_bake_target(src_mats, image)
        for obj in node_objects:
            select_only(obj)
            bpy.ops.object.bake(type=kind, use_clear=False, margin=margin, **kwargs)

    log(f"[bake] {cfg['id']} res={res} objects={len(node_objects)}")
    _set_emit_mode(src_mats, metal_sockets, "color")
    run_pass("EMIT", albedo_img, 1)
    _set_emit_mode(src_mats, metal_sockets, "bsdf")
    log("  albedo done")
    run_pass("NORMAL", normal_img, 1)
    log("  normal done")
    run_pass("ROUGHNESS", rough_img, 1)
    log("  roughness done")
    _set_emit_mode(src_mats, metal_sockets, "metal")
    run_pass("EMIT", metal_img, 1)
    _set_emit_mode(src_mats, metal_sockets, "bsdf")
    log("  metallic done")
    run_pass("AO", ao_img, 12)
    log("  ao done")

    albedo_lin = _img_pixels_linear(albedo_img)[:, :, :3]
    normal = np.clip(_img_pixels_linear(normal_img)[:, :, :3], 0.0, 1.0)
    rough = np.clip(_img_pixels_linear(rough_img)[:, :, 0], 0.0, 1.0)
    ao = np.clip(_img_pixels_linear(ao_img)[:, :, 0], 0.0, 1.0)
    metal = np.clip(_img_pixels_linear(metal_img)[:, :, 0], 0.0, 1.0)

    albedo_u8 = linear_to_srgb_u8(np.flipud(albedo_lin))
    normal_u8 = np.clip(np.rint(np.flipud(normal) * 255.0), 0, 255).astype(np.uint8)
    orm = np.stack([np.flipud(ao), np.flipud(rough), np.flipud(metal)], axis=-1)
    orm_u8 = np.clip(np.rint(orm * 255.0), 0, 255).astype(np.uint8)

    # cleanup bake images/materials
    for img in (albedo_img, normal_img, rough_img, ao_img, metal_img):
        bpy.data.images.remove(img)
    return {"albedo": albedo_u8, "normal": normal_u8, "orm": orm_u8}


def save_texture_set(maps_u8: dict, out_dir: Path, base_name: str, px: int, suffix: str, log=print) -> dict:
    """Write albedo/normal/orm PNGs at the requested resolution (downsampling if needed)."""
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = {}
    albedo = maps_u8["albedo"]
    normal = maps_u8["normal"]
    orm = maps_u8["orm"]
    factor = albedo.shape[0] // px
    if factor > 1:
        albedo_d = np.clip(np.rint(downsample_to(albedo, factor)), 0, 255).astype(np.uint8)
        orm_d = np.clip(np.rint(downsample_to(orm, factor)), 0, 255).astype(np.uint8)
        normal_d = downsample_to(normal, factor)
        # renormalise tangent normal vectors after averaging, keeping Z in [0, 1]
        vector = normal_d / 255.0 * 2.0 - 1.0
        length = np.sqrt((vector ** 2).sum(axis=-1, keepdims=True))
        length[length < 1e-6] = 1.0
        vector = vector / length
        normal_d = np.clip(np.rint((vector * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    else:
        albedo_d, normal_d, orm_d = albedo, normal, orm
    for map_name, arr in (("albedo", albedo_d), ("normal", normal_d), ("orm", orm_d)):
        path = out_dir / f"{base_name}_{suffix}_{map_name}.png"
        write_png(path, arr)
        paths[map_name] = path
        log(f"  wrote {path.name} {arr.shape[1]}x{arr.shape[0]} {path.stat().st_size/1e6:.2f} MB")
    return paths


# ---------------------------------------------------------------------------
# Final material + export
# ---------------------------------------------------------------------------

def make_final_material(name: str, tex: dict, tex_rel_dir: str, roughness_scale: float = 1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    g = G(nt)
    bsdf = g.n("ShaderNodeBsdfPrincipled")
    out = g.n("ShaderNodeOutputMaterial")
    g.links.new(bsdf.outputs[0], out.inputs["Surface"])

    albedo_img = bpy.data.images.load(str(tex["albedo"].resolve()), check_existing=False)
    albedo_img.name = tex["albedo"].stem
    albedo_img.colorspace_settings.name = "sRGB"
    normal_img = bpy.data.images.load(str(tex["normal"].resolve()), check_existing=False)
    normal_img.name = tex["normal"].stem
    normal_img.colorspace_settings.name = "Non-Color"
    orm_img = bpy.data.images.load(str(tex["orm"].resolve()), check_existing=False)
    orm_img.name = tex["orm"].stem
    orm_img.colorspace_settings.name = "Non-Color"

    alb = g.n("ShaderNodeTexImage", image=albedo_img)
    g.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])
    orm = g.n("ShaderNodeTexImage", image=orm_img)
    sep = g.n("ShaderNodeSeparateColor")
    g.links.new(orm.outputs["Color"], sep.inputs[0])
    g.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
    g.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
    ntex = g.n("ShaderNodeTexImage", image=normal_img)
    nmap = g.n("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 1.0
    g.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
    g.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    group = bpy.data.node_groups.get("glTF Material Output")
    if group is None:
        group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gnode = g.n("ShaderNodeGroup")
    gnode.node_tree = group
    g.links.new(sep.outputs[0], gnode.inputs["Occlusion"])
    for node in nt.nodes:
        node.location = (node.location.x, node.location.y)
    return mat


def assign_final_material(objs, mat):
    for obj in objs:
        mesh = obj.data
        mesh.materials.clear()
        mesh.materials.append(mat)
        for poly in mesh.polygons:
            poly.material_index = 0


def export_glb(objs, out_path: Path) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_keep_originals=False,
        export_extras=False,
        export_animations=False,
        export_skins=False,
        export_cameras=False,
        export_lights=False,
    )
