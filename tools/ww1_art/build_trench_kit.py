"""Build the WW1 modular trench kit as Blender-authored PBR GLB modules.

Run with Blender 4.2 LTS:
    blender --background --factory-startup --python tools/ww1_art/build_trench_kit.py

Outputs:
    game/assets/ww1/trench_kit/glb/<module>.glb (+ *_lod1.glb where useful)
    game/assets/ww1/trench_kit/textures/<material>_{albedo,normal,orm}.jpg
    game/assets/ww1/trench_kit/manifest.json
    game/assets/ww1/trench_kit/PROVENANCE.md

The script is deterministic: every module draws randomness from a PRNG seeded
with the module id. Geometry is original in-repo authoring; textures are
graded CC0 Poly Haven maps recorded with source URLs and hashes.
"""

from __future__ import annotations

import argparse
import json
import math
import random
import shutil
import struct
import sys
import zlib
from collections import OrderedDict
from datetime import date
from pathlib import Path
from typing import Callable, Dict, Iterable, List, Optional, Sequence, Tuple

import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import kit_textures  # noqa: E402
from kit_textures import MATERIAL_DEFS  # noqa: E402

REPO_ROOT = SCRIPT_DIR.parents[1]
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "ww1" / "trench_kit"
SOURCE_CACHE = Path(r"C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_kit_src")

Vec3 = Tuple[float, float, float]
Basis = Tuple[Vec3, Vec3, Vec3]
IDENTITY: Basis = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))

CORRUGATED_RIDGES_PER_TILE = 12.0
BRICK_TILE_M = MATERIAL_DEFS["brick"]["tile_m"]
BRICK_COURSES_PER_TILE = 15.0
BRICK_COURSE = BRICK_TILE_M / BRICK_COURSES_PER_TILE


# --------------------------------------------------------------------------
# vector / basis helpers
# --------------------------------------------------------------------------

def vadd(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vsub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vmul(a: Vec3, s: float) -> Vec3:
    return (a[0] * s, a[1] * s, a[2] * s)


def vdot(a: Vec3, b: Vec3) -> float:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vcross(a: Vec3, b: Vec3) -> Vec3:
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def vlen(a: Vec3) -> float:
    return math.sqrt(vdot(a, a))


def vnorm(a: Vec3) -> Vec3:
    length = vlen(a)
    if length < 1e-9:
        return (0.0, 0.0, 1.0)
    return (a[0] / length, a[1] / length, a[2] / length)


def vlerp(a: Vec3, b: Vec3, t: float) -> Vec3:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def rot_x(a: float) -> Basis:
    c, s = math.cos(a), math.sin(a)
    return ((1.0, 0.0, 0.0), (0.0, c, -s), (0.0, s, c))


def rot_y(a: float) -> Basis:
    c, s = math.cos(a), math.sin(a)
    return ((c, 0.0, s), (0.0, 1.0, 0.0), (-s, 0.0, c))


def rot_z(a: float) -> Basis:
    c, s = math.cos(a), math.sin(a)
    return ((c, -s, 0.0), (s, c, 0.0), (0.0, 0.0, 1.0))


def mat_mul(a: Basis, b: Basis) -> Basis:
    return tuple(
        tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3))
        for i in range(3)
    )  # type: ignore[return-value]


def mat_vec(a: Basis, v: Vec3) -> Vec3:
    return (
        a[0][0] * v[0] + a[0][1] * v[1] + a[0][2] * v[2],
        a[1][0] * v[0] + a[1][1] * v[1] + a[1][2] * v[2],
        a[2][0] * v[0] + a[2][1] * v[1] + a[2][2] * v[2],
    )


def euler_basis(rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> Basis:
    return mat_mul(rot_z(rz), mat_mul(rot_y(ry), rot_x(rx)))


def basis_along(xdir: Vec3, up: Vec3 = (0.0, 0.0, 1.0)) -> Basis:
    bx = vnorm(xdir)
    u = up
    if abs(vdot(bx, vnorm(u))) > 0.985:
        u = (1.0, 0.0, 0.0) if abs(bx[0]) < 0.8 else (0.0, 1.0, 0.0)
    bz = vnorm(vsub(u, vmul(bx, vdot(u, bx))))
    by = vcross(bz, bx)
    return (bx, by, bz)


def basis_from_vectors(bx: Vec3, by: Vec3, bz: Vec3) -> Basis:
    return (bx, by, bz)


def transform_point(p: Vec3, origin: Vec3, basis: Basis) -> Vec3:
    return (
        origin[0] + basis[0][0] * p[0] + basis[1][0] * p[1] + basis[2][0] * p[2],
        origin[1] + basis[0][1] * p[0] + basis[1][1] * p[1] + basis[2][1] * p[2],
        origin[2] + basis[0][2] * p[0] + basis[1][2] * p[1] + basis[2][2] * p[2],
    )


def poly_normal(pts: Sequence[Vec3]) -> Vec3:
    nx = ny = nz = 0.0
    count = len(pts)
    for i in range(count):
        a = pts[i]
        b = pts[(i + 1) % count]
        nx += (a[1] - b[1]) * (a[2] + b[2])
        ny += (a[2] - b[2]) * (a[0] + b[0])
        nz += (a[0] - b[0]) * (a[1] + b[1])
    return vnorm((nx, ny, nz))


def hash01(x: float, y: float, z: float, seed: int = 0) -> float:
    n = math.sin(x * 12.9898 + y * 78.233 + z * 37.719 + seed * 0.137) * 43758.5453
    return n - math.floor(n)


def value_noise(p: Vec3, seed: int = 0) -> float:
    x, y, z = p
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)
    fz = fz * fz * (3.0 - 2.0 * fz)

    def h(dx: int, dy: int, dz: int) -> float:
        return hash01(ix + dx, iy + dy, iz + dz, seed)

    x00 = h(0, 0, 0) + (h(1, 0, 0) - h(0, 0, 0)) * fx
    x10 = h(0, 1, 0) + (h(1, 1, 0) - h(0, 1, 0)) * fx
    x01 = h(0, 0, 1) + (h(1, 0, 1) - h(0, 0, 1)) * fx
    x11 = h(0, 1, 1) + (h(1, 1, 1) - h(0, 1, 1)) * fx
    y0 = x00 + (x10 - x00) * fy
    y1 = x01 + (x11 - x01) * fy
    return y0 + (y1 - y0) * fz


HEXA_FACES = (
    ("+x", (1, 3, 7, 5)),
    ("-x", (0, 4, 6, 2)),
    ("+y", (2, 6, 7, 3)),
    ("-y", (0, 1, 5, 4)),
    ("+z", (4, 5, 7, 6)),
    ("-z", (0, 2, 3, 1)),
)


def hexa_local(sx: float, sy: float, sz: float) -> List[Vec3]:
    return [
        (-sx, -sy, -sz), (sx, -sy, -sz), (-sx, sy, -sz), (sx, sy, -sz),
        (-sx, -sy, sz), (sx, -sy, sz), (-sx, sy, sz), (sx, sy, sz),
    ]


# --------------------------------------------------------------------------
# mesh builder
# --------------------------------------------------------------------------

class Builder:
    def __init__(self, module_id: str):
        self.module_id = module_id
        self.seed = zlib.crc32(module_id.encode("utf-8")) & 0x7FFFFFFF
        self.rng = random.Random(self.seed)
        self.verts: List[Vec3] = []
        self.faces: List[Tuple[int, ...]] = []
        self.face_mat: List[str] = []
        self.face_uv: List[List[Tuple[float, float]]] = []
        self.face_col: List[List[Tuple[float, float, float]]] = []
        self.face_smooth: List[bool] = []
        self.mats: List[str] = []
        self.mud_z = 0.42
        self.mud_depth = 0.40
        self.dark = 0.0
        self.mud_mult = 1.0

    # -- material bookkeeping ------------------------------------------------
    def use_mat(self, mat: str) -> None:
        if mat not in self.mats:
            self.mats.append(mat)

    # -- colour --------------------------------------------------------------
    def auto_color(
        self, p: Vec3, n: Vec3, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
        mud: float = 1.0, base: float = 1.0,
    ) -> Tuple[float, float, float]:
        n1 = value_noise((p[0] * 2.7, p[1] * 2.7, p[2] * 2.7), self.seed + 5)
        n2 = value_noise((p[0] * 9.0, p[1] * 9.0, p[2] * 9.0), self.seed + 17)
        shade = (0.72 + 0.27 * n1 + 0.06 * n2) * (0.88 + 0.12 * base)
        up = max(0.0, n[2])
        down = max(0.0, -n[2])
        shade *= (0.92 + 0.10 * up) * (1.0 - 0.22 * down)
        col = [tint[0] * shade, tint[1] * shade, tint[2] * shade]
        mz = self.mud_z
        md = max(self.mud_depth, 1e-4)
        if mud > 0.0 and mz > 0.0:
            t = (mz - p[2]) / md
            t = max(0.0, min(1.0, t))
            t = t * t * (3.0 - 2.0 * t) * mud * self.mud_mult
            patch = 0.62 + 0.38 * value_noise((p[0] * 4.3, p[1] * 4.3, 0.5), self.seed + 31)
            m = max(0.0, min(1.0, t * patch))
            mud_col = (0.55, 0.47, 0.37)
            col[0] *= (1.0 - m) + m * mud_col[0]
            col[1] *= (1.0 - m) + m * mud_col[1]
            col[2] *= (1.0 - m) + m * mud_col[2]
            wet = max(0.0, min(1.0, (mz * 1.15 - p[2]) / max(mz * 1.15, 1e-4))) * 0.16 * mud
            col[0] *= (1.0 - wet)
            col[1] *= (1.0 - wet)
            col[2] *= (1.0 - wet)
        if self.dark > 0.0:
            shade2 = 1.0 - self.dark
            col[0] *= shade2
            col[1] *= shade2
            col[2] *= shade2
        return (
            max(0.0, min(1.0, col[0])),
            max(0.0, min(1.0, col[1])),
            max(0.0, min(1.0, col[2])),
        )

    # -- low level faces -----------------------------------------------------
    def add_face(
        self, pts: Sequence[Vec3], mat: str, uvs: Optional[Sequence[Tuple[float, float]]] = None,
        smooth: bool = False, colors: Optional[Sequence[Tuple[float, float, float]]] = None,
        tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0, base: float = 1.0,
        normal: Optional[Vec3] = None,
    ) -> None:
        self.use_mat(mat)
        idxs = list(range(len(self.verts), len(self.verts) + len(pts)))
        self.verts.extend(pts)
        self.faces.append(tuple(idxs))
        self.face_mat.append(mat)
        n = normal if normal is not None else poly_normal(pts)
        if uvs is None:
            mdef = MATERIAL_DEFS[mat]
            tile = mdef["tile_m"]
            uvs = [((p[0] + p[1] * 0.37) / tile, (p[2] + p[1] * 0.61) / tile) for p in pts]
        self.face_uv.append([(float(u), float(v)) for u, v in uvs])
        if colors is None:
            colors = [self.auto_color(p, n, tint=tint, mud=mud, base=base) for p in pts]
        self.face_col.append([(float(c[0]), float(c[1]), float(c[2])) for c in colors])
        self.face_smooth.append(bool(smooth))

    def add_raw(
        self, verts: Sequence[Vec3], faces: Sequence[Tuple[int, ...]],
        face_uvs: Sequence[Sequence[Tuple[float, float]]], mat: str, smooth: bool = True,
        tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0, base: float = 1.0,
        colors: Optional[Sequence[Tuple[float, float, float]]] = None,
    ) -> None:
        self.use_mat(mat)
        offset = len(self.verts)
        self.verts.extend(verts)
        for f, uvs in zip(faces, face_uvs):
            pts = [self.verts[offset + i] for i in f]
            n = poly_normal(pts)
            self.faces.append(tuple(offset + i for i in f))
            self.face_mat.append(mat)
            self.face_uv.append([(float(u), float(v)) for u, v in uvs])
            if colors is None:
                self.face_col.append([self.auto_color(p, n, tint=tint, mud=mud, base=base) for p in pts])
            else:
                self.face_col.append([(float(c[0]), float(c[1]), float(c[2])) for c in colors])
            self.face_smooth.append(bool(smooth))

    # -- hexahedron / boxes / planks ----------------------------------------
    def add_hexa(
        self, local: Sequence[Vec3], origin: Vec3 = (0.0, 0.0, 0.0), basis: Optional[Basis] = None,
        mat: str = "timber", board: bool = False, skip: Iterable[str] = (), tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
        mud: float = 1.0, base: float = 1.0, uvo: Optional[Tuple[float, float]] = None,
        uv_scale: float = 1.0, band: Optional[int] = None, ubase: float = 0.0,
        uv_rect: Optional[Tuple[float, float, float, float]] = None, world_uv: Optional[str] = None,
        face_tint: Optional[Dict[str, Tuple[float, float, float]]] = None, smooth: bool = False,
        uv_swap: bool = False, skip_mat: Optional[str] = None,
    ) -> None:
        if basis is None:
            basis = IDENTITY
        skip_set = set(skip)
        world = [transform_point(p, origin, basis) for p in local]
        mdef = MATERIAL_DEFS[mat]
        tile = mdef["tile_m"]
        if uvo is None:
            uvo = (self.rng.random() * 3.0, self.rng.random() * 3.0)
        xs = [p[0] for p in local]
        ys = [p[1] for p in local]
        zs = [p[2] for p in local]
        minx, maxx = min(xs), max(xs)
        miny, maxy = min(ys), max(ys)
        minz, maxz = min(zs), max(zs)
        sx = max(maxx - minx, 1e-4)
        sy = max(maxy - miny, 1e-4)
        sz = max(maxz - minz, 1e-4)
        bands = int(mdef.get("plank_bands", 12))
        if board and band is None:
            band = self.rng.randrange(bands)
        for fname, idxs in HEXA_FACES:
            if fname in skip_set:
                continue
            pts = [world[i] for i in idxs]
            loc = [local[i] for i in idxs]
            uvs: List[Tuple[float, float]] = []
            if uv_rect is not None:
                ru0, rv0, ru1, rv1 = uv_rect
                for lx, ly, lz in loc:
                    if fname in ("+x", "-x"):
                        a, b = (ly - miny) / sy, (lz - minz) / sz
                    elif fname in ("+y", "-y"):
                        a, b = (lx - minx) / sx, (lz - minz) / sz
                    else:
                        a, b = (lx - minx) / sx, (ly - miny) / sy
                    uvs.append((ru0 + a * (ru1 - ru0), rv0 + b * (rv1 - rv0)))
            elif world_uv is not None:
                for p in pts:
                    if world_uv == "xz":
                        u, v = p[0], p[2]
                    elif world_uv == "yz":
                        u, v = p[1], p[2]
                    else:
                        u, v = p[0], p[1]
                    uvs.append((u / tile * uv_scale + uvo[0], v / tile * uv_scale + uvo[1]))
            elif board:
                band_c = (band + 0.5) / bands
                band_half = 0.30 / bands
                for lx, ly, lz in loc:
                    if fname in ("+x", "-x"):
                        u = ly / 0.9 + uvo[0]
                        v = band_c + ((lz - (minz + maxz) * 0.5) / sz) * band_half
                    elif fname in ("+y", "-y"):
                        u = (lx + ubase) / 0.9 + uvo[0]
                        v = band_c + ((lz - (minz + maxz) * 0.5) / sz) * band_half
                    else:
                        u = (lx + ubase) / 0.9 + uvo[0]
                        v = band_c + ((ly - (miny + maxy) * 0.5) / sy) * band_half
                    uvs.append((u * uv_scale, v))
            else:
                for lx, ly, lz in loc:
                    if fname in ("+x", "-x"):
                        u, v = ly, lz
                    elif fname in ("+y", "-y"):
                        u, v = lx, lz
                    else:
                        u, v = lx, ly
                    if uv_swap:
                        u, v = v, u
                    uvs.append((u / tile * uv_scale + uvo[0], v / tile * uv_scale + uvo[1]))
            ft = face_tint.get(fname, (1.0, 1.0, 1.0)) if face_tint else (1.0, 1.0, 1.0)
            t3 = (tint[0] * ft[0], tint[1] * ft[1], tint[2] * ft[2])
            self.add_face(pts, mat, uvs=uvs, smooth=smooth, tint=t3, mud=mud, base=base)

    def box(
        self, center: Vec3, size: Vec3, mat: str = "timber", basis: Optional[Basis] = None,
        **kw,
    ) -> None:
        local = hexa_local(size[0] * 0.5, size[1] * 0.5, size[2] * 0.5)
        self.add_hexa(local, center, basis, mat, **kw)

    def _plank_seg(
        self, p0: Vec3, p1: Vec3, w0: float, w1: float, thick: float, mat: str, up: Vec3,
        taper_start: float, taper_end: float, board: bool, band: Optional[int], ubase: float,
        skip_end: bool, **kw,
    ) -> None:
        basis = basis_along(vsub(p1, p0), up)
        length = vlen(vsub(p1, p0))
        hw0, hw1 = w0 * 0.5 * taper_start, w1 * 0.5 * taper_end
        ht0, ht1 = thick * 0.5 * taper_start, thick * 0.5 * taper_end
        local = [
            (0.0, -hw0, -ht0), (length, -hw1, -ht1), (0.0, hw0, -ht0), (length, hw1, -ht1),
            (0.0, -hw0, ht0), (length, -hw1, ht1), (0.0, hw0, ht0), (length, hw1, ht1),
        ]
        extra = kw.pop("skip_extra", ())
        skip = ["-x"] + (["+x"] if skip_end else [])
        if extra == "no_bottom":
            skip.append("-z")
        self.add_hexa(local, p0, basis, mat, board=board, skip=skip, band=band, ubase=ubase, **kw)

    def plank(
        self, p0: Vec3, p1: Vec3, width: float, thick: float, mat: str = "timber",
        up: Vec3 = (0.0, 0.0, 1.0), taper_start: float = 1.0, taper_end: float = 0.96,
        bend: float = 0.0, bend_normal: Optional[Vec3] = None, board: bool = True,
        skip_end: bool = False, **kw,
    ) -> None:
        basis = basis_along(vsub(p1, p0), up)
        band = kw.pop("band", None)
        if band is None and board:
            band = self.rng.randrange(int(MATERIAL_DEFS[mat].get("plank_bands", 12)))
        uvo = kw.pop("uvo", None)
        if uvo is None:
            uvo = (self.rng.random() * 3.0, self.rng.random() * 3.0)
        if abs(bend) < 1e-5:
            self._plank_seg(p0, p1, width, width, thick, mat, up, taper_start, taper_end, board, band, 0.0, skip_end, uvo=uvo, **kw)
            return
        bn = bend_normal if bend_normal is not None else basis[2]
        mid = vadd(vlerp(p0, p1, 0.5), vmul(bn, bend))
        length_half = vlen(vsub(mid, p0))
        self._plank_seg(p0, mid, width, width, thick, mat, up, taper_start, 1.0, board, band, 0.0, False, uvo=uvo, **kw)
        self._plank_seg(mid, p1, width, width, thick, mat, up, 1.0, taper_end, board, band, length_half, skip_end, uvo=uvo, **kw)

    # -- tubes / lofts -------------------------------------------------------
    def tube(
        self, points: Sequence[Vec3], radius: float, mat: str = "steel", sides: int = 4,
        caps: bool = False, closed: bool = False, radius_end: Optional[float] = None,
        grain_u: bool = False, uv_scale: float = 1.0, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
        mud: float = 1.0, uvo: Optional[Tuple[float, float]] = None, base: float = 1.0,
    ) -> None:
        n = len(points)
        if n < 2:
            return
        mdef = MATERIAL_DEFS[mat]
        tile = mdef["tile_m"]
        if uvo is None:
            uvo = (self.rng.random() * 3.0, self.rng.random() * 3.0)
        r_end = radius if radius_end is None else radius_end
        tangents: List[Vec3] = []
        for i in range(n):
            if closed:
                a = points[(i - 1) % n]
                b = points[(i + 1) % n]
            else:
                a = points[max(i - 1, 0)]
                b = points[min(i + 1, n - 1)]
            tangents.append(vnorm(vsub(b, a)))
        t0 = tangents[0]
        helper = (0.0, 0.0, 1.0) if abs(t0[2]) < 0.9 else (1.0, 0.0, 0.0)
        nrm = vnorm(vcross(t0, helper))
        normals: List[Vec3] = []
        for i in range(n):
            prev = nrm if i == 0 else normals[i - 1]
            t = tangents[i]
            nn = vsub(prev, vmul(t, vdot(prev, t)))
            if vlen(nn) < 1e-6:
                nn = vnorm(vcross(t, helper))
            nrm = vnorm(nn)
            normals.append(nrm)
        verts: List[Vec3] = []
        arc: List[float] = [0.0]
        for i in range(1, n):
            arc.append(arc[-1] + vlen(vsub(points[i], points[i - 1])))
        if closed:
            arc.append(arc[-1] + vlen(vsub(points[0], points[-1])))
        ring_indices: List[List[int]] = []
        for i in range(n):
            t = tangents[i]
            nn = normals[i]
            bb = vcross(t, nn)
            tt = i / max(n - 1, 1)
            r = radius + (r_end - radius) * tt
            ring: List[int] = []
            for j in range(sides):
                ang = 2.0 * math.pi * j / sides
                p = vadd(points[i], vadd(vmul(nn, math.cos(ang) * r), vmul(bb, math.sin(ang) * r)))
                ring.append(len(verts))
                verts.append(p)
            ring_indices.append(ring)
        faces: List[Tuple[int, ...]] = []
        face_uvs: List[List[Tuple[float, float]]] = []
        rings_total = n if closed else n - 1
        for i in range(rings_total):
            i2 = (i + 1) % n
            a_seg, b_seg = arc[i], arc[i + 1]
            for j in range(sides):
                j2 = (j + 1) % sides
                ia, ib = ring_indices[i][j], ring_indices[i][j2]
                ic, id_ = ring_indices[i2][j2], ring_indices[i2][j]
                faces.append((ia, ib, ic, id_))
                ua, ub = j / sides, (j + 1) / sides
                va = a_seg / tile * uv_scale + (uvo[1] if grain_u else uvo[0])
                vb = b_seg / tile * uv_scale + (uvo[1] if grain_u else uvo[0])
                if grain_u:
                    face_uvs.append([
                        (va, ua * uv_scale + uvo[0]), (va, ub * uv_scale + uvo[0]),
                        (vb, ub * uv_scale + uvo[0]), (vb, ua * uv_scale + uvo[0]),
                    ])
                else:
                    face_uvs.append([
                        (ua * uv_scale + uvo[0], va), (ub * uv_scale + uvo[0], va),
                        (ub * uv_scale + uvo[0], vb), (ua * uv_scale + uvo[0], vb),
                    ])
        if caps and not closed:
            for end_i, rev in ((0, True), (n - 1, False)):
                ring = ring_indices[end_i]
                idx = list(reversed(ring)) if rev else list(ring)
                pts = [verts[k] for k in idx]
                c = vnorm(poly_normal(pts))
                uvs = []
                for p in pts:
                    d1 = vdot(vsub(p, points[end_i]), normals[end_i]) / tile
                    d2 = vdot(vsub(p, points[end_i]), vcross(tangents[end_i], normals[end_i])) / tile
                    uvs.append((d1 + uvo[0], d2 + uvo[1]))
                faces.append(tuple(idx))
                face_uvs.append(uvs)
        # color per face from face normal, but smooth shading shares vertices
        offset = len(self.verts)
        self.verts.extend(verts)
        self.use_mat(mat)
        for f, uvs in zip(faces, face_uvs):
            pts = [self.verts[offset + k] for k in f]
            nrm_f = poly_normal(pts)
            self.faces.append(tuple(offset + k for k in f))
            self.face_mat.append(mat)
            self.face_uv.append(uvs)
            self.face_col.append([self.auto_color(p, nrm_f, tint=tint, mud=mud, base=base) for p in pts])
            self.face_smooth.append(True)

    def cylinder(
        self, p0: Vec3, p1: Vec3, r0: float, r1: float, mat: str = "timber", sides: int = 8,
        caps: bool = True, **kw,
    ) -> None:
        self.tube([p0, p1], r0, mat=mat, sides=sides, caps=caps, radius_end=r1, **kw)

    def loft(
        self, rings: Sequence[Sequence[Vec3]], mat: str, closed_ring: bool = True,
        cap_start: bool = True, cap_end: bool = True, smooth: bool = True,
        tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0,
        uv_scale: float = 1.0, uvo: Optional[Tuple[float, float]] = None, base: float = 1.0,
        colors: Optional[Sequence[Tuple[float, float, float]]] = None, v_direction: int = 1,
    ) -> None:
        mdef = MATERIAL_DEFS[mat]
        tile = mdef["tile_m"]
        if uvo is None:
            uvo = (self.rng.random() * 3.0, self.rng.random() * 3.0)
        r_count = len(rings)
        n = len(rings[0])
        verts: List[Vec3] = []
        for ring in rings:
            verts.extend(ring)
        # cumulative perimeter along first ring (closed)
        perim = [0.0]
        for j in range(1, n + (1 if closed_ring else 0)):
            a = rings[0][j - 1]
            b = rings[0][j % n]
            perim.append(perim[-1] + vlen(vsub(b, a)))
        # cumulative length along ring centroids
        centroids = []
        for ring in rings:
            cx = sum(p[0] for p in ring) / n
            cy = sum(p[1] for p in ring) / n
            cz = sum(p[2] for p in ring) / n
            centroids.append((cx, cy, cz))
        along = [0.0]
        for i in range(1, r_count):
            along.append(along[-1] + vlen(vsub(centroids[i], centroids[i - 1])))
        faces: List[Tuple[int, ...]] = []
        face_uvs: List[List[Tuple[float, float]]] = []
        seg_count = r_count if v_direction > 0 else r_count
        j_count = n if closed_ring else n - 1
        for i in range(r_count - 1):
            va = along[i] / tile * uv_scale + uvo[1]
            vb = along[i + 1] / tile * uv_scale + uvo[1]
            for j in range(j_count):
                a = i * n + j
                b = i * n + (j + 1) % n
                c = (i + 1) * n + (j + 1) % n
                d = (i + 1) * n + j
                faces.append((a, b, c, d))
                ua = perim[j] / tile * uv_scale + uvo[0]
                ub = perim[j + 1] / tile * uv_scale + uvo[0]
                face_uvs.append([(ua, va), (ub, va), (ub, vb), (ua, vb)])
        if cap_start and closed_ring:
            idx = list(reversed(range(n)))
            faces.append(tuple(idx))
            pts = [verts[k] for k in idx]
            c = centroids[0]
            face_uvs.append([((p[0] - c[0]) / tile + uvo[0], (p[1] - c[1]) / tile + uvo[1]) for p in pts])
        if cap_end and closed_ring:
            base = (r_count - 1) * n
            idx = [base + j for j in range(n)]
            faces.append(tuple(idx))
            pts = [verts[k] for k in idx]
            c = centroids[-1]
            face_uvs.append([((p[0] - c[0]) / tile + uvo[0], (p[2] - c[2]) / tile + uvo[1]) for p in pts])
        offset = len(self.verts)
        self.verts.extend(verts)
        self.use_mat(mat)
        for f, uvs in zip(faces, face_uvs):
            pts = [self.verts[offset + k] for k in f]
            nrm = poly_normal(pts)
            self.faces.append(tuple(offset + k for k in f))
            self.face_mat.append(mat)
            self.face_uv.append(uvs)
            if colors is not None and len(colors) == r_count:
                # per-ring uniform explicit colour
                ring_map: Dict[int, Tuple[float, float, float]] = {}
                for idx_pos, vi in enumerate(f):
                    ring_idx = (vi - 0) // n if vi >= 0 else 0
                    ring_map[idx_pos] = colors[min(ring_idx, r_count - 1)]
                fc = [
                    colors[min(((vi) // n), r_count - 1)] for vi in f
                ]
                self.face_col.append(fc)
            else:
                self.face_col.append([self.auto_color(p, nrm, tint=tint, mud=mud, base=base) for p in pts])
            self.face_smooth.append(bool(smooth))

    def rock(
        self, center: Vec3, size: Vec3, mat: str = "mud", seed: int = 0, sides: int = 6,
        tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0,
        basis: Optional[Basis] = None, flat_bottom: bool = True,
    ) -> None:
        rng = random.Random(self.seed * 31 + seed * 977 + 13)
        rx, ry, rz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        rings: List[List[Vec3]] = []
        profile = [(-0.78, 0.62, 0.0), (-0.25, 1.0, 0.02), (0.35, 0.92, 0.0), (0.80, 0.55, -0.02)]
        if flat_bottom:
            profile = [(-1.0, 0.74, 0.0), (-0.35, 1.0, 0.02), (0.32, 0.90, 0.0), (0.82, 0.52, -0.03)]
        for pi, (hz, rad, zoff) in enumerate(profile):
            ring: List[Vec3] = []
            for j in range(sides):
                ang = 2.0 * math.pi * (j + 0.35 * (pi % 2)) / sides
                r_j = rad * (0.86 + 0.28 * rng.random())
                p = (
                    math.cos(ang) * rx * r_j,
                    math.sin(ang) * ry * r_j,
                    (hz + (rng.random() - 0.5) * 0.22) * rz + zoff * rz,
                )
                if flat_bottom and pi == 0:
                    p = (p[0], p[1], max(p[2], -rz))
                if basis is not None:
                    p = transform_point(p, (0.0, 0.0, 0.0), basis)
                ring.append(vadd(center, p))
            rings.append(ring)
        self.loft(rings, mat, closed_ring=True, cap_start=flat_bottom, cap_end=True, smooth=False, tint=tint, mud=mud)

    def wavy_sheet(
        self, origin: Vec3, xdir: Vec3, ydir: Vec3, width: float, height: float, cycles: int,
        amp: float, mat: str = "corrugated_iron", ny: int = 2, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
        mud: float = 1.0, uvo: Optional[Tuple[float, float]] = None, uv_scale: float = 1.0,
        phase: float = 0.0, wave_taper: float = 1.0, warp: float = 0.0, skip_cells: Iterable[Tuple[int, int]] = (),
    ) -> None:
        bx = vnorm(xdir)
        by = vnorm(ydir)
        bn = vnorm(vcross(bx, by))
        mdef = MATERIAL_DEFS[mat]
        tile = mdef["tile_m"]
        if uvo is None:
            uvo = (self.rng.random() * 0.8, self.rng.random() * 0.8)
        nx = cycles * 2
        skip = set(skip_cells)
        grid: List[List[Vec3]] = []
        for i in range(nx + 1):
            t = i / nx
            wave = math.cos(math.pi * 2.0 * cycles * t + phase)
            taper = 1.0 + (wave_taper - 1.0) * (1.0 - math.sin(math.pi * t))
            col_pts: List[Vec3] = []
            for j in range(ny + 1):
                v = j / ny
                p = vadd(origin, vadd(vmul(xdir, t * width), vmul(ydir, v * height)))
                p = vadd(p, vmul(bn, amp * wave * taper + warp * math.sin(math.pi * v) * math.sin(math.pi * t)))
                col_pts.append(p)
            grid.append(col_pts)
        verts: List[Vec3] = []
        index: Dict[Tuple[int, int], int] = {}
        for i in range(nx + 1):
            for j in range(ny + 1):
                index[(i, j)] = len(verts)
                verts.append(grid[i][j])
        faces: List[Tuple[int, ...]] = []
        face_uvs: List[List[Tuple[float, float]]] = []
        for i in range(nx):
            for j in range(ny):
                if (i, j) in skip:
                    continue
                a = index[(i, j)]
                b = index[(i + 1, j)]
                c = index[(i + 1, j + 1)]
                d = index[(i, j + 1)]
                faces.append((a, b, c, d))
                u0_ = (i / nx) * width
                u1_ = ((i + 1) / nx) * width
                v0_ = (j / ny) * height
                v1_ = ((j + 1) / ny) * height
                ridge_u = (cycles / CORRUGATED_RIDGES_PER_TILE) * uv_scale
                uva = (u0_ / width * ridge_u + uvo[0], v0_ / tile * uv_scale + uvo[1])
                uvb = (u1_ / width * ridge_u + uvo[0], v0_ / tile * uv_scale + uvo[1])
                uvc = (u1_ / width * ridge_u + uvo[0], v1_ / tile * uv_scale + uvo[1])
                uvd = (u0_ / width * ridge_u + uvo[0], v1_ / tile * uv_scale + uvo[1])
                face_uvs.append([uva, uvb, uvc, uvd])
        self.add_raw(verts, faces, face_uvs, mat, smooth=True, tint=tint, mud=mud)

    # -- Blender object creation / export -----------------------------------
    def triangle_count(self) -> int:
        return sum(len(f) - 2 for f in self.faces)

    def to_object(self) -> bpy.types.Object:
        mesh = bpy.data.meshes.new(self.module_id)
        mesh.from_pydata(self.verts, [], [tuple(f) for f in self.faces])
        if len(mesh.polygons) != len(self.faces):
            raise RuntimeError(f"{self.module_id}: Blender dropped polygons ({len(mesh.polygons)} != {len(self.faces)})")
        mesh.update(calc_edges=True)
        for mat_name in self.mats:
            mesh.materials.append(get_blender_material(mat_name))
        mat_index = {m: i for i, m in enumerate(self.mats)}
        for i, poly in enumerate(mesh.polygons):
            poly.material_index = mat_index[self.face_mat[i]]
            poly.use_smooth = self.face_smooth[i]
        uv_layer = mesh.uv_layers.new(name="UVMap")
        loop_total = 0
        for i, poly in enumerate(mesh.polygons):
            uvs = self.face_uv[i]
            cols = self.face_col[i]
            if poly.loop_total != len(uvs):
                raise RuntimeError(f"{self.module_id}: loop count mismatch on polygon {i}")
            for k in range(poly.loop_total):
                uv_layer.data[poly.loop_start + k].uv = uvs[k]
            loop_total += poly.loop_total
        col_attr = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
        for i, poly in enumerate(mesh.polygons):
            cols = self.face_col[i]
            for k in range(poly.loop_total):
                c = cols[k]
                col_attr.data[poly.loop_start + k].color = (c[0], c[1], c[2], 1.0)
        try:
            mesh.color_attributes.active_color_name = "Col"
        except Exception:
            pass
        # Triangulate before export so tangents can be computed for normal maps.
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(self.module_id, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# --------------------------------------------------------------------------
# Blender materials / export
# --------------------------------------------------------------------------

def get_blender_material(name: str) -> bpy.types.Material:
    existing = bpy.data.materials.get(name)
    if existing is not None:
        return existing
    mdef = MATERIAL_DEFS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.8
    bsdf.inputs["Metallic"].default_value = 0.0
    mat.use_backface_culling = not mdef["double_sided"]
    mat["kit_material"] = name
    return mat


def export_glb(obj: bpy.types.Object, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.hide_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="NONE",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=True,
        export_animations=False,
        export_skins=False,
        export_morph=False,
        export_cameras=False,
        export_lights=False,
        export_extras=False,
        export_attributes=False,
    )


def mesh_stats(obj: bpy.types.Object) -> Dict:
    mesh = obj.data
    mesh.calc_loop_triangles()
    tris = len(mesh.loop_triangles)
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    # convert to Godot (Y-up) coordinates: (x, z, -y)
    gx = (min(xs), max(xs))
    gy = (min(zs), max(zs))
    gz = (-max(ys), -min(ys))
    return {
        "tris": tris,
        "verts": len(mesh.vertices),
        "bbox_min": [round(gx[0], 3), round(gy[0], 3), round(gz[0], 3)],
        "bbox_max": [round(gx[1], 3), round(gy[1], 3), round(gz[1], 3)],
        "dimensions_m": [round(gx[1] - gx[0], 3), round(gy[1] - gy[0], 3), round(gz[1] - gz[0], 3)],
    }


def glb_metrics(path: Path) -> Dict:
    """Authoritative tri/vertex/bounds metrics read back from the exported GLB."""
    data = path.read_bytes()
    offset = 12
    doc = None
    while offset < len(data):
        clen, ctype = struct.unpack_from("<II", data, offset)
        chunk = data[offset + 8: offset + 8 + clen]
        offset += 8 + clen
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk.decode("utf-8"))
    if doc is None:
        raise RuntimeError(f"no JSON chunk in {path}")
    acc = doc.get("accessors", [])
    tris = 0
    verts = 0
    mins = [1e9, 1e9, 1e9]
    maxs = [-1e9, -1e9, -1e9]
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            pos = acc[attrs["POSITION"]]
            verts += int(pos["count"])
            if "indices" in prim:
                tris += int(acc[prim["indices"]]["count"]) // 3
            else:
                tris += int(pos["count"]) // 3
            for i in range(3):
                mins[i] = min(mins[i], float(pos["min"][i]))
                maxs[i] = max(maxs[i], float(pos["max"][i]))
    return {
        "tris": tris,
        "verts": verts,
        "bbox_min": [round(v, 3) for v in mins],
        "bbox_max": [round(v, 3) for v in maxs],
        "dimensions_m": [round(maxs[i] - mins[i], 3) for i in range(3)],
    }


def make_lod1(obj: bpy.types.Object, name: str, ratio: float) -> Optional[bpy.types.Object]:
    lod = obj.copy()
    lod.data = obj.data.copy()
    lod.name = name
    lod.data.name = name
    bpy.context.scene.collection.objects.link(lod)
    mod = lod.modifiers.new("KilLodDecimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.ops.object.select_all(action="DESELECT")
    lod.select_set(True)
    bpy.context.view_layer.objects.active = lod
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return lod


# ==========================================================================
# shared kit geometry helpers
# ==========================================================================

def jitter_tint(rng: random.Random, lo: float = 0.88, hi: float = 1.0, warm: float = 0.05) -> Tuple[float, float, float]:
    v = lo + (hi - lo) * rng.random()
    w = 1.0 + warm * (rng.random() - 0.5) * 2.0
    return (min(1.0, v * w), v, min(1.0, v / w))


def add_sandbag(
    b: Builder, center: Vec3, yaw: float = 0.0, length: float = 0.62, width: float = 0.34,
    height: float = 0.20, slump: float = 0.025, bend: float = 0.015, pitch: float = 0.0,
    roll: float = 0.0, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0,
    torn_end: bool = False, deflate: float = 0.0, rng: Optional[random.Random] = None,
    seam: bool = True,
) -> None:
    rng = rng or b.rng
    ts = [-0.5, -0.27, 0.0, 0.27, 0.5]
    ws = [0.62 + 0.06 * rng.random(), 0.93, 1.0 + 0.05 * (rng.random() - 0.5), 0.94, 0.64 + 0.06 * rng.random()]
    hs = [0.56 + 0.06 * rng.random(), 0.86, 1.0, 0.88, 0.58 + 0.06 * rng.random()]
    if deflate > 0.0:
        hs = [max(0.28, h * (1.0 - deflate * (0.7 if i in (1, 3) else 1.0))) for i, h in enumerate(hs)]
    dz = [0.015 * rng.random(), -slump * 0.45, -slump, -slump * 0.45, 0.015 * rng.random()]
    # one end can droop (slumped bag)
    droop = rng.uniform(-0.025, 0.025)
    dz[4] += droop
    dz[0] -= droop * 0.6
    basis = euler_basis(pitch, roll, yaw)
    hexa = ((1.0, 0.0), (0.68, 0.90), (-0.68, 0.90), (-1.0, 0.0), (-0.72, -0.86), (0.72, -0.86))
    rings: List[List[Vec3]] = []
    for si, t in enumerate(ts):
        cx = t * length
        cy = -bend * (1.0 - (2.0 * t) ** 2) + rng.uniform(-0.008, 0.008)
        tw = (-0.20 if si == 0 else 0.20 if si == 4 else 0.07 * (si - 2))
        ct, stw = math.cos(tw), math.sin(tw)
        ring: List[Vec3] = []
        for j, (u, v) in enumerate(hexa):
            jit = 1.0 + (0.10 * (rng.random() - 0.5) if 0 < si < 4 else 0.0)
            # pinched tied corners: top corners pulled slightly inward at the ends
            uu, vv = u, v
            if si in (0, 4) and v > 0.5:
                uu *= 0.82
                vv += 0.10
            ru = uu * ct - vv * stw
            rv = uu * stw + vv * ct
            px = cx
            py = ru * width * 0.5 * ws[si] * jit
            pz = rv * height * 0.5 * hs[si] * jit + dz[si]
            ring.append(transform_point((px, py, pz), center, basis))
        rings.append(ring)
    uvo = (rng.random() * 2.0, rng.random() * 2.0)
    b.loft(
        rings, "burlap", closed_ring=True, cap_start=not torn_end, cap_end=True, smooth=True,
        tint=tint, mud=mud, uvo=uvo,
    )
    if seam and not torn_end:
        # stitched top seam ridge (2 quads = 4 tris) to break the smooth pillow highlight
        lift = mat_vec(basis, (0.0, 0.0, 0.013))
        cs = [vlerp(rings[i][1], rings[i][2], 0.5) for i in (1, 2, 3)]
        sides = [vmul(vnorm(vsub(rings[i][2], rings[i][1])), 0.030 + 0.004 * (i == 2)) for i in (1, 2, 3)]
        seam_tint = (tint[0] * 0.72, tint[1] * 0.70, tint[2] * 0.67)
        for k in range(2):
            a = vadd(vadd(cs[k], lift), sides[k])
            bb = vadd(vadd(cs[k], lift), vmul(sides[k], -1.0))
            c = vadd(vadd(cs[k + 1], lift), vmul(sides[k + 1], -1.0))
            d = vadd(vadd(cs[k + 1], lift), sides[k + 1])
            b.add_face([a, bb, c, d], "burlap", uvs=[(0.2 + k * 0.3, 0.2), (0.2 + k * 0.3, 0.26), (0.2 + (k + 1) * 0.3, 0.26), (0.2 + (k + 1) * 0.3, 0.2)],
                       smooth=True, tint=seam_tint, mud=mud, base=0.85)
    if torn_end:
        # open torn mouth with a drooping canvas flap and a dark interior patch
        ring = rings[0]
        inner = [vlerp(ring[j], rings[1][j], 0.35) for j in range(6)]
        b.add_face(list(reversed(inner)), "burlap", colors=[(0.06, 0.05, 0.04)] * 6)
        p_top_l, p_top_r = ring[2], ring[1]
        f1 = vadd(vadd(vmul(vsub(ring[1], ring[0]), 0.35), (0.0, 0.0, -0.05)), (-0.02, 0.0, 0.0))
        f2 = vadd(vadd(vmul(vsub(ring[2], ring[0]), 0.35), (0.0, 0.0, -0.09)), (-0.01, 0.0, 0.0))
        out = [vadd(p_top_l, (-0.16, -0.02, -0.10)), vadd(p_top_r, (-0.13, 0.03, -0.07))]
        b.add_face([p_top_l, p_top_r, out[1], out[0]], "burlap", tint=tuple(c * 0.85 for c in tint), mud=0.6)
        b.add_face([p_top_r, ring[0], f2, out[1]], "burlap", tint=tuple(c * 0.78 for c in tint), mud=0.6)


def add_sandbag_cluster(b: Builder, variant: str = "a") -> None:
    rng = b.rng
    b.mud_z = 0.28
    b.mud_depth = 0.32
    b.mud_mult = 1.3
    if variant in ("a", "b"):
        # two bottom bags end to end, one cap bag across the joint
        tx = jitter_tint(rng, 0.86, 0.98)
        add_sandbag(b, (-0.265, rng.uniform(-0.01, 0.01), 0.092), yaw=rng.uniform(-0.05, 0.05), tint=tx, rng=rng)
        add_sandbag(b, (0.265, rng.uniform(-0.01, 0.01), 0.090), yaw=rng.uniform(-0.06, 0.06), tint=jitter_tint(rng, 0.84, 0.98), rng=rng)
        if variant == "a":
            add_sandbag(b, (rng.uniform(-0.03, 0.03), rng.uniform(-0.025, 0.025), 0.255), yaw=rng.uniform(-0.10, 0.10), tint=jitter_tint(rng, 0.88, 1.0), rng=rng)
        else:
            add_sandbag(
                b, (0.07, -0.03, 0.250), yaw=0.30, pitch=-0.06, slump=0.035,
                tint=jitter_tint(rng, 0.72, 0.93), torn_end=True, rng=rng,
            )
    elif variant == "low":
        add_sandbag(b, (-0.28, 0.015, 0.088), yaw=-0.04, tint=jitter_tint(rng, 0.83, 0.95), deflate=0.12, rng=rng)
        add_sandbag(b, (0.27, -0.02, 0.084), yaw=0.07, tint=jitter_tint(rng, 0.82, 0.96), rng=rng)


def build_sandbag_single_a(b: Builder) -> None:
    b.mud_z = 0.18
    b.mud_depth = 0.22
    b.mud_mult = 1.25
    add_sandbag(b, (0.0, 0.0, 0.092), yaw=0.0, rng=b.rng)


def build_sandbag_cluster_parapet_a(b: Builder) -> None:
    add_sandbag_cluster(b, "a")


def build_sandbag_cluster_parapet_b(b: Builder) -> None:
    add_sandbag_cluster(b, "b")


def build_sandbag_cluster_low_a(b: Builder) -> None:
    add_sandbag_cluster(b, "low")


def build_sandbag_parapet_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.40
    b.mud_depth = 0.44
    b.mud_mult = 1.32
    # bottom course: 7 bags, heavily mud-stained
    for i in range(7):
        x = -1.80 + i * 0.60 + rng.uniform(-0.025, 0.025)
        add_sandbag(
            b, (x, rng.uniform(-0.025, 0.025), 0.088 + rng.uniform(-0.008, 0.012)),
            yaw=rng.uniform(-0.07, 0.07), length=rng.uniform(0.60, 0.65),
            tint=jitter_tint(rng, 0.68, 0.94), rng=rng, deflate=rng.uniform(0.0, 0.10),
        )
    # middle course: 6 bags, staggered
    for i in range(6):
        x = -1.50 + i * 0.60 + rng.uniform(-0.03, 0.03)
        add_sandbag(
            b, (x, rng.uniform(-0.03, 0.03), 0.252 + rng.uniform(-0.008, 0.012)),
            yaw=rng.uniform(-0.16, 0.16), length=rng.uniform(0.60, 0.65),
            tint=jitter_tint(rng, 0.72, 0.98), rng=rng,
        )
    # top course: 5 bags incl. one perpendicular header bag, a collapsed gap and a torn end
    top_specs = [(-1.62, 0.03, 0.05, False), (-1.00, -0.03, 1.26, False), (-0.32, 0.03, -0.10, False),
                 (0.28, -0.02, 0.14, False), (1.52, -0.03, 0.28, True)]
    for x, y, yaw, torn in top_specs:
        add_sandbag(
            b, (x, y, 0.412 + rng.uniform(-0.012, 0.012)),
            yaw=yaw + rng.uniform(-0.06, 0.06), pitch=rng.uniform(-0.04, 0.04),
            length=rng.uniform(0.58, 0.64), tint=jitter_tint(rng, 0.72, 0.96),
            slump=0.03, torn_end=torn, seam=not torn, rng=rng,
        )
    # a slumped bag that fell into the gap
    add_sandbag(
        b, (0.94, -0.12, 0.20), yaw=0.55, pitch=0.24, roll=0.35, slump=0.04,
        tint=jitter_tint(rng, 0.70, 0.82), deflate=0.2, rng=rng,
    )


def build_sandbag_parados_3m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.36
    b.mud_depth = 0.40
    b.mud_mult = 1.3
    for i in range(5):
        x = -1.24 + i * 0.61 + rng.uniform(-0.025, 0.025)
        add_sandbag(
            b, (x, rng.uniform(-0.03, 0.03), 0.086 + rng.uniform(-0.01, 0.01)),
            yaw=rng.uniform(-0.08, 0.08), length=rng.uniform(0.60, 0.65),
            tint=jitter_tint(rng, 0.74, 0.90), rng=rng, deflate=rng.uniform(0.0, 0.12),
        )
    for i in range(4):
        x = -1.25 + i * 0.62 + rng.uniform(-0.04, 0.04)
        add_sandbag(
            b, (x, rng.uniform(-0.04, 0.04), 0.248 + rng.uniform(-0.01, 0.015)),
            yaw=rng.uniform(-0.13, 0.13), pitch=rng.uniform(-0.05, 0.05),
            length=rng.uniform(0.58, 0.64), tint=jitter_tint(rng, 0.78, 0.95),
            torn_end=(i == 3), rng=rng, deflate=(0.16 if i == 3 else 0.0),
        )
    # two bags of a collapsed upper course at the left end (one laid as a header)
    add_sandbag(b, (-1.08, 0.02, 0.395), yaw=1.15, tint=jitter_tint(rng, 0.72, 0.93), rng=rng)
    add_sandbag(b, (-0.44, -0.05, 0.398), yaw=-0.22, tint=jitter_tint(rng, 0.76, 0.95), rng=rng)


def build_sandbag_pile_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.34
    b.mud_depth = 0.38
    b.mud_mult = 1.3
    # bottom layer: 4 bags, mixed orientation
    for (x, y, yaw) in [(-0.56, -0.10, 0.05), (0.04, -0.14, -0.08), (0.62, -0.06, 0.12), (-0.18, 0.28, 1.50)]:
        add_sandbag(b, (x + rng.uniform(-0.03, 0.03), y, 0.085), yaw=yaw + rng.uniform(-0.1, 0.1),
                    tint=jitter_tint(rng, 0.72, 0.88), rng=rng, deflate=rng.uniform(0.0, 0.12))
    # middle layer: 3 bags
    for (x, y, yaw) in [(-0.36, -0.06, -0.10), (0.28, -0.04, 0.14), (0.80, 0.14, 0.65)]:
        add_sandbag(b, (x + rng.uniform(-0.03, 0.03), y, 0.245), yaw=yaw + rng.uniform(-0.12, 0.12),
                    tint=jitter_tint(rng, 0.78, 0.94), rng=rng)
    # top: 2 bags, one slumped and torn
    add_sandbag(b, (-0.10, 0.0, 0.405), yaw=0.16, tint=jitter_tint(rng, 0.82, 0.96), rng=rng)
    add_sandbag(b, (0.50, 0.05, 0.398), yaw=-0.24, rng=rng, tint=jitter_tint(rng, 0.78, 0.92), torn_end=True)
    # one bag propped against the pile
    add_sandbag(b, (1.06, -0.20, 0.20), yaw=1.05, roll=-0.50, pitch=0.10, rng=rng,
                tint=jitter_tint(rng, 0.74, 0.88), deflate=0.10)


# --------------------------------------------------------------------------
# duckboards
# --------------------------------------------------------------------------

def add_duckboard(
    b: Builder, origin: Vec3 = (0.0, 0.0, 0.0), yaw: float = 0.0, pitch: float = 0.0,
    roll: float = 0.0, variant: str = "a", length: float = 2.4, width: float = 0.9,
    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0, rng: Optional[random.Random] = None,
) -> None:
    rng = rng or b.rng
    basis = euler_basis(roll, pitch, yaw)
    half = length * 0.5
    runner_y = width * 0.345
    # runners (two long rails under the slats)
    for side in (-1.0, 1.0):
        y = side * runner_y
        z0 = 0.036 + rng.uniform(-0.004, 0.004)
        z1 = 0.036 + rng.uniform(-0.006, 0.006)
        if variant == "c":
            z0 -= 0.012
            z1 += rng.uniform(-0.006, 0.01)
        p0 = transform_point((-half + 0.02, y, z0), origin, basis)
        p1 = transform_point((half - 0.02, y + rng.uniform(-0.01, 0.01), z1), origin, basis)
        b.plank(p0, p1, 0.078, 0.070, "timber", up=mat_vec(basis, (0.0, 0.0, 1.0)),
                taper_end=0.97, mud=mud, skip_extra="no_bottom", tint=tuple(c * 0.82 for c in tint))
    # slats (local X = slat length across the board, local Y = slat width along the duckboard)
    n_slats = 10
    slat_positions = [-1.045 + i * 0.232 for i in range(n_slats)]
    skip_idx = set()
    if variant == "b":
        skip_idx = {4, 7}
    for i, sx in enumerate(slat_positions):
        if i in skip_idx:
            continue
        if variant == "b" and i == 5:
            # snapped slat: two halved pieces kicked out of line
            for sgn, frac in ((-1.0, 0.52), (1.0, 0.42)):
                c_local = (sx + sgn * 0.02, sgn * 0.17, 0.073 + rng.uniform(-0.008, 0.006))
                c = transform_point(c_local, origin, basis)
                sb = mat_mul(basis, mat_mul(rot_z(math.pi * 0.5), euler_basis(0.16 * sgn, rng.uniform(-0.12, 0.12), 0.10 * sgn)))
                b.box(c, (width * frac, 0.135, 0.027), "timber", basis=sb, board=True, skip=("-z",),
                      tint=tuple(v * 0.9 for v in tint), mud=mud)
            continue
        w = 0.122 + 0.02 * rng.random()
        ln = width * (0.95 + 0.04 * rng.random())
        z = 0.073 + rng.uniform(-0.005, 0.005)
        if variant == "c":
            z -= rng.uniform(0.0, 0.012)
        jyaw = rng.uniform(-0.045, 0.045)
        jroll = rng.uniform(-0.055, 0.055) + (0.10 if variant == "c" and i in (2, 3) else 0.0)
        jpitch = rng.uniform(-0.035, 0.035)
        sb = mat_mul(basis, mat_mul(rot_z(math.pi * 0.5), euler_basis(jroll, jpitch, jyaw)))
        y_off = rng.uniform(-0.015, 0.015)
        c = transform_point((sx, y_off, z), origin, basis)
        t = tuple(c_ * (0.86 + 0.14 * rng.random()) for c_ in tint)
        b.box(c, (ln, w, 0.027), "timber", basis=sb, board=True, skip=("-z",), tint=t, mud=mud)
    if variant == "b":
        # splintered stub of the missing slat still nailed to one runner
        c = transform_point((0.30, -0.34, 0.082), origin, basis)
        b.box(c, (0.24, 0.13, 0.026), "timber",
              basis=mat_mul(basis, mat_mul(rot_z(math.pi * 0.5), euler_basis(0.0, 0.12, 0.08))),
              board=True, skip=("-z",), tint=tuple(v * 0.85 for v in tint), mud=mud)


def build_duckboard_2p4_a(b: Builder) -> None:
    b.mud_z = 0.09
    b.mud_depth = 0.15
    add_duckboard(b, variant="a", tint=(0.98, 0.96, 0.92), mud=0.85)


def build_duckboard_2p4_b_broken(b: Builder) -> None:
    b.mud_z = 0.10
    b.mud_depth = 0.16
    add_duckboard(b, variant="b", tint=(0.96, 0.94, 0.90), mud=0.85)


def build_duckboard_2p4_c_sunk(b: Builder) -> None:
    b.mud_z = 0.11
    b.mud_depth = 0.18
    add_duckboard(b, origin=(0.0, 0.0, -0.014), yaw=0.015, roll=0.11, pitch=-0.025, variant="c",
                  tint=(0.90, 0.88, 0.84), mud=1.05)


def build_duckboard_stack_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.14
    b.mud_depth = 0.2
    for layer in range(5):
        z = 0.078 + layer * 0.095
        yaw = rng.uniform(-0.09, 0.09) if layer else 0.0
        dx = rng.uniform(-0.12, 0.12) if layer else 0.0
        dy = rng.uniform(-0.05, 0.05) if layer else 0.0
        roll = rng.uniform(-0.035, 0.035)
        basis = euler_basis(roll, 0.0, yaw)
        # two runners per layer
        for side in (-1.0, 1.0):
            p0 = transform_point((-1.14 + dx, side * 0.30 + dy, z - 0.045), (0.0, 0.0, 0.0), basis)
            p1 = transform_point((1.14 + dx, side * 0.30 + dy, z - 0.045), (0.0, 0.0, 0.0), basis)
            b.plank(p0, p1, 0.075, 0.06, "timber", up=mat_vec(basis, (0.0, 0.0, 1.0)),
                    skip_extra="no_bottom", tint=jitter_tint(rng, 0.76, 0.9), mud=0.8, taper_end=0.97)
        # 6 slats per layer (long axis across the board, i.e. local Y of the stack)
        for i in range(6):
            sx = -0.95 + i * 0.38 + rng.uniform(-0.02, 0.02)
            c = transform_point((sx + dx, dy + rng.uniform(-0.02, 0.02), z), (0.0, 0.0, 0.0), basis)
            sb = mat_mul(basis, mat_mul(rot_z(math.pi * 0.5), euler_basis(rng.uniform(-0.04, 0.04), 0.0, rng.uniform(-0.035, 0.035))))
            b.box(c, (0.86 + rng.uniform(-0.03, 0.03), 0.135, 0.026), "timber", basis=sb, board=True,
                  skip=("-z",), tint=jitter_tint(rng, 0.76, 0.95), mud=0.8)


# --------------------------------------------------------------------------
# revetment panels (4-6 m, <= 400 tris each)
# --------------------------------------------------------------------------

def build_revet_timber_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.44
    b.mud_depth = 0.48
    h = 1.72
    # back posts
    for i, px in enumerate((-1.82, -0.93, -0.02, 0.90, 1.80)):
        top = h - 0.06 + rng.uniform(-0.10, 0.12) + (0.07 if i in (0, 4) else 0.0)
        lean = rng.uniform(-0.035, 0.035)
        p0 = (px, 0.032 + lean * 0.2, -0.04)
        p1 = (px + lean * 0.5, 0.032, top)
        b.plank(p0, p1, 0.115, 0.105, "timber", up=(0.0, 1.0, 0.0), taper_end=0.94,
                tint=jitter_tint(rng, 0.78, 0.94))
    # horizontal boards: rows with varied splits, one sagging, gaps at the top right
    rows = [
        (0.205, 0.335, [(-1.97, -0.30), (-0.27, 1.05), (1.08, 1.97)], 0.0),
        (0.585, 0.335, [(-1.97, 0.24), (0.27, 1.97)], 0.0),
        (0.965, 0.330, [(-1.97, -0.72), (-0.69, 0.66), (0.69, 1.49), (1.52, 1.97)], 0.0),
        (1.345, 0.325, [(-1.97, -0.06), (-0.03, 0.60), (0.97, 1.97)], 0.0),
    ]
    for ri, (zc, bh, spans, _) in enumerate(rows):
        for si, (xa, xb) in enumerate(spans):
            if not (xa < xb):
                continue
            z_left = zc + rng.uniform(-0.016, 0.016)
            z_right = zc + rng.uniform(-0.016, 0.016)
            y = -0.028 + rng.uniform(-0.008, 0.006)
            bend = 0.0
            if ri == 3 and si == 1:
                z_left -= 0.08
                bend = -0.035
            if ri == 2 and si == 0:
                z_right -= 0.04
                bend = 0.03
            p0 = (xa, y, z_left)
            p1 = (xb, y + rng.uniform(-0.008, 0.008), z_right)
            b.plank(p0, p1, bh * rng.uniform(0.95, 1.03), 0.038, "timber", up=(0.0, -1.0, 0.0),
                    taper_end=0.97, bend=bend, tint=jitter_tint(rng, 0.80, 0.99))
    # horizontal waling batten near the top on the face
    b.plank((-1.94, -0.062, 1.20), (1.94, -0.070, 1.17), 0.075, 0.034, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.95, tint=jitter_tint(rng, 0.72, 0.84))
    # leaning stakes at the base
    for x0 in (-1.25, 0.36):
        b.plank((x0, -0.22, 0.0), (x0 + 0.07, -0.062, 0.86), 0.075, 0.05, "timber", up=(0.0, -1.0, 0.0),
                taper_end=0.88, tint=jitter_tint(rng, 0.68, 0.8))
    # wedges / blocks at the foot of posts
    for xw in (-1.80, -0.02, 1.78):
        b.box((xw + rng.uniform(-0.03, 0.03), -0.075, 0.065), (0.20, 0.075, 0.11), "timber",
              basis=euler_basis(rng.uniform(-0.1, 0.1), 0.0, rng.uniform(-0.2, 0.2)),
              board=True, tint=jitter_tint(rng, 0.62, 0.78))


def build_revet_timber_6m_sag(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.44
    b.mud_depth = 0.48
    h = 1.74
    for i, px in enumerate((-2.86, -1.72, -0.58, 0.58, 1.72, 2.86)):
        top = h - 0.05 + rng.uniform(-0.11, 0.10) + (0.06 if i in (0, 5) else 0.0)
        lean = rng.uniform(-0.03, 0.03) + (0.03 if i in (2, 3) else 0.0)
        b.plank((px, 0.032, -0.04), (px + lean * 0.6, 0.032, top), 0.11, 0.10, "timber",
                up=(0.0, 1.0, 0.0), taper_end=0.94, tint=jitter_tint(rng, 0.76, 0.93))
    rows = [
        (0.205, 0.33, [(-2.97, -1.28), (-1.25, 0.42), (0.45, 1.92), (1.95, 2.97)]),
        (0.585, 0.33, [(-2.97, -0.34), (-0.31, 1.12), (1.15, 2.97)]),
        (0.965, 0.325, [(-2.97, -0.72), (-0.69, 0.68), (0.72, 2.97)]),
        (1.345, 0.32, [(-2.97, -0.04), (0.0, 0.70), (0.98, 1.90), (1.94, 2.97)]),
    ]
    for ri, (zc, bh, spans) in enumerate(rows):
        for si, (xa, xb) in enumerate(spans):
            zl = zc + rng.uniform(-0.018, 0.018)
            zr = zc + rng.uniform(-0.018, 0.018)
            y = -0.028 + rng.uniform(-0.006, 0.006)
            bend = 0.0
            if ri == 3 and si in (2, 3):
                # sagging, half-collapsed top boards in the middle-right bay
                zl = zc - (0.10 if si == 2 else 0.02)
                zr = zc - (0.16 if si == 2 else 0.10)
                bend = -0.10
            if ri == 2 and si == 1:
                bend = -0.045
            b.plank((xa, y, zl), (xb, y + rng.uniform(-0.006, 0.006), zr), bh * rng.uniform(0.95, 1.02), 0.038,
                    "timber", up=(0.0, -1.0, 0.0), bend=bend, taper_end=0.97,
                    tint=jitter_tint(rng, 0.79, 0.98))
    # behind braces
    for xa, xb in ((-2.78, -2.30), (0.10, 0.62), (2.35, 2.82)):
        b.plank((xa, 0.08, 1.42), (xb, 0.36, 0.0), 0.08, 0.045, "timber", up=(0.0, -1.0, 0.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.7, 0.82))
    # front batten
    b.plank((-2.94, -0.064, 1.22), (2.94, -0.072, 1.18), 0.075, 0.036, "timber", up=(0.0, -1.0, 0.0),
            bend=-0.04, taper_end=0.95, tint=jitter_tint(rng, 0.70, 0.82))
    for xw in (-2.80, 0.02, 2.82):
        b.box((xw + rng.uniform(-0.03, 0.03), -0.072, 0.06), (0.2, 0.075, 0.11), "timber",
              basis=euler_basis(0.0, 0.0, rng.uniform(-0.2, 0.2)), board=True, tint=jitter_tint(rng, 0.6, 0.76))


def _corrugated_panel(
    b: Builder, length: float, height: float, sheet_count: int, broken: bool, rng: random.Random,
) -> None:
    # frame posts behind the sheets
    post_n = 5 if length < 5.0 else 6
    xs = [-length * 0.5 + 0.16 + i * (length - 0.32) / (post_n - 1) for i in range(post_n)]
    for i, px in enumerate(xs):
        top = height + 0.02 + rng.uniform(-0.07, 0.12)
        lean = rng.uniform(-0.025, 0.025) + (0.09 if broken and i == 1 else 0.0)
        b.plank((px, 0.055, -0.04), (px + lean * 0.7, 0.055 + (0.04 if broken and i == 1 else 0.0), top),
                0.105, 0.10, "timber", up=(0.0, 1.0, 0.0), taper_end=0.94, tint=jitter_tint(rng, 0.74, 0.92))
    # sheets
    sheet_w = length / sheet_count
    for i in range(sheet_count):
        x0 = -length * 0.5 + i * sheet_w - 0.015
        w = sheet_w + 0.035
        h = height - 0.04 + rng.uniform(-0.10, 0.03)
        if broken and i == sheet_count - 1:
            h *= 0.78
        z0 = 0.025 + rng.uniform(-0.01, 0.015)
        lean_y = rng.uniform(-0.035, 0.035)
        lean_z = rng.uniform(-0.03, 0.03)
        origin = (x0, -0.012 + rng.uniform(-0.01, 0.01), z0)
        cycles = max(4, int(round(w * 7.6)))
        skip_cells = []
        if broken and i == 0:
            # torn lower-left corner
            skip_cells = [(0, 0), (1, 0), (0, 1)]
        if broken and i == sheet_count - 1:
            skip_cells = [(cycles * 2 - 1, 1), (cycles * 2 - 2, 1)]
        b.wavy_sheet(
            origin, (1.0, lean_y, lean_z * 0.3), (lean_y * 0.4, -0.035 + rng.uniform(-0.02, 0.02), 1.0),
            w, h, cycles, 0.021, "corrugated_iron", ny=2, tint=jitter_tint(rng, 0.84, 1.0),
            uvo=(rng.random() * 0.7, rng.random() * 0.6), phase=rng.uniform(-0.4, 0.4),
            skip_cells=skip_cells,
        )
    if broken:
        # peeled sheet leaning outward in front of the gap
        b.wavy_sheet(
            (length * 0.5 - 1.25, -0.22, 0.02), (1.03, 0.20, 0.0), (0.05, -0.42, 0.86),
            1.0, 1.15, 8, 0.02, "corrugated_iron", ny=1, tint=(0.82, 0.80, 0.78),
            uvo=(0.2, 0.3), skip_cells=[(0, 0), (15, 0)],
        )
    # top batten + brace
    b.plank((-length * 0.5 + 0.03, -0.075, height - 0.11), (length * 0.5 - 0.03, -0.08, height - 0.14),
            0.075, 0.034, "timber", up=(0.0, -1.0, 0.0), taper_end=0.96, tint=jitter_tint(rng, 0.7, 0.84))
    b.plank((length * 0.5 - 0.2, -0.17, 0.0), (-length * 0.5 + 0.35, -0.07, 0.92), 0.075, 0.045, "timber",
            up=(0.0, -1.0, 0.0), taper_end=0.92, tint=jitter_tint(rng, 0.68, 0.8))


def build_revet_corrugated_4m(b: Builder) -> None:
    b.mud_z = 0.38
    b.mud_depth = 0.42
    _corrugated_panel(b, 4.0, 1.76, 4, False, b.rng)


def build_revet_corrugated_broken_4m(b: Builder) -> None:
    b.mud_z = 0.40
    b.mud_depth = 0.44
    _corrugated_panel(b, 4.0, 1.74, 4, True, b.rng)


def build_revet_hurdle_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.38
    b.mud_depth = 0.42
    # vertical hazel stakes
    for i, px in enumerate((-1.84, -0.93, -0.02, 0.90, 1.82)):
        top = 1.68 + rng.uniform(-0.09, 0.11)
        lean = rng.uniform(-0.04, 0.04)
        b.cylinder((px, 0.03, -0.04), (px + lean * 0.7, 0.03, top), 0.064, 0.046, "timber",
                   sides=5, caps=True, grain_u=True, tint=jitter_tint(rng, 0.72, 0.9))
    # woven rods: 9 rows weaving front/behind the stakes (3 straight segments each)
    for ri in range(9):
        z = 0.14 + ri * 0.158 + rng.uniform(-0.018, 0.018)
        phase = ri % 2
        pts: List[Vec3] = []
        for k in range(4):
            x = -2.0 + k * (4.0 / 3.0)
            y = (-0.04 if ((k + phase) % 2 == 0) else 0.065) + rng.uniform(-0.01, 0.01)
            pts.append((x, y, z + rng.uniform(-0.02, 0.02)))
        b.tube(pts, 0.028 + 0.006 * rng.random(), "bark", sides=4, caps=True,
               radius_end=0.019 + 0.004 * rng.random(), grain_u=True, uvo=(rng.random() * 2, rng.random() * 2),
               tint=jitter_tint(rng, 0.72, 0.92))
    # one rear brace and one foot wedge
    b.plank((-1.78, 0.08, 1.30), (-1.25, 0.34, 0.0), 0.07, 0.042, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.94, tint=jitter_tint(rng, 0.68, 0.8))
    b.box((1.78, -0.06, 0.06), (0.18, 0.07, 0.10), "timber",
          basis=euler_basis(0.0, 0.0, rng.uniform(-0.2, 0.2)), board=True, tint=jitter_tint(rng, 0.6, 0.74))


# --------------------------------------------------------------------------
# fire-step, ladder, dugout
# --------------------------------------------------------------------------

def build_firestep_boards_3m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.30
    b.mud_depth = 0.34
    # stakes along the front face
    for i, x in enumerate((-1.37, -0.47, 0.46, 1.36)):
        top = 0.40 + rng.uniform(-0.025, 0.035)
        b.plank((x, -0.255, -0.02), (x + rng.uniform(-0.03, 0.03), -0.255 + rng.uniform(-0.01, 0.01), top),
                0.075, 0.07, "timber", up=(0.0, -1.0, 0.0), taper_end=0.92, tint=jitter_tint(rng, 0.72, 0.9))
    # front retaining boards (two rows, split unevenly)
    for zc, bh, spans in (
        (0.085, 0.155, [(-1.49, -0.24), (-0.21, 0.82), (0.84, 1.50)]),
        (0.248, 0.155, [(-1.50, -0.66), (-0.63, 0.56), (0.59, 1.50)]),
    ):
        for xa, xb in spans:
            zl = zc + rng.uniform(-0.012, 0.012)
            zr = zc + rng.uniform(-0.012, 0.012)
            b.plank((xa, -0.224, zl), (xb, -0.224 + rng.uniform(-0.008, 0.008), zr), bh * rng.uniform(0.94, 1.02),
                    0.032, "timber", up=(0.0, -1.0, 0.0), taper_end=0.97, tint=jitter_tint(rng, 0.76, 0.95))
    # tread boards running along X (4 boards across the 0.52 m depth)
    tread_rows = [(-0.165, 0.118), (-0.028, 0.126), (0.108, 0.122), (0.240, 0.116)]
    for ri, (y, w) in enumerate(tread_rows):
        z = 0.322 + rng.uniform(-0.007, 0.007)
        if ri == 2:
            spans = [(-1.5, 0.26), (0.31, 1.5)]
        elif ri == 3:
            spans = [(-1.5, 1.50)]
        else:
            spans = [(-1.5, -0.05), (-0.02, 1.5)]
        for xa, xb in spans:
            b.plank((xa, y, z + rng.uniform(-0.004, 0.004)), (xb, y + rng.uniform(-0.008, 0.008), z + rng.uniform(-0.006, 0.006)),
                    w * rng.uniform(0.94, 1.02), 0.034, "timber", up=(0.0, 0.0, 1.0), taper_end=0.97,
                    tint=jitter_tint(rng, 0.78, 0.98))
    # cross battens under the tread
    for xa in (-0.88, 0.86):
        b.plank((xa, -0.20, 0.286), (xa + rng.uniform(-0.02, 0.02), 0.28, 0.288), 0.065, 0.048, "timber",
                up=(0.0, 0.0, 1.0), taper_end=0.95, tint=jitter_tint(rng, 0.66, 0.8))
    # rear skirt board half sunk in the earth
    b.plank((-1.48, 0.292, 0.17), (1.48, 0.286, 0.16), 0.2, 0.036, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.96, tint=jitter_tint(rng, 0.6, 0.74))


def build_trench_ladder_2p4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.46
    b.mud_depth = 0.5
    height = 2.45
    # side rails
    for side in (-1.0, 1.0):
        x = side * 0.215
        b.plank((x, 0.0, -0.02), (x + rng.uniform(-0.015, 0.015), 0.012, height), 0.072, 0.046, "timber",
                up=(0.0, 1.0, 0.0), taper_start=1.0, taper_end=0.95, tint=jitter_tint(rng, 0.74, 0.92))
    # rungs + pegs
    for i in range(9):
        z = 0.27 + i * 0.245 + rng.uniform(-0.012, 0.012)
        y = 0.028 + rng.uniform(-0.006, 0.006)
        b.box((rng.uniform(-0.012, 0.012), y, z), (0.495 + rng.uniform(-0.02, 0.02), 0.046, 0.052), "timber",
              basis=euler_basis(rng.uniform(-0.03, 0.03), 0.0, rng.uniform(-0.025, 0.025)), board=True,
              tint=jitter_tint(rng, 0.74, 0.94))
        if i % 2 == 0:
            for side in (-1.0, 1.0):
                b.box((side * 0.215, y - 0.002, z), (0.088, 0.058, 0.07), "timber", board=True,
                      tint=jitter_tint(rng, 0.62, 0.78), mud=1.2)


def _cloth_panel(
    b: Builder, grid: List[List[Vec3]], mat: str = "burlap", tint: Tuple[float, float, float] = (0.8, 0.76, 0.66),
    uv_scale: float = 1.0, mud: float = 0.6, double_sided: bool = True, uvo: Tuple[float, float] = (0.0, 0.0),
) -> None:
    rows = len(grid)
    cols = len(grid[0])
    tile = MATERIAL_DEFS[mat]["tile_m"]
    # arcs for UVs
    us = [[0.0] * cols for _ in range(rows)]
    vs = [[0.0] * cols for _ in range(rows)]
    for i in range(rows):
        for j in range(1, cols):
            us[i][j] = us[i][j - 1] + vlen(vsub(grid[i][j], grid[i][j - 1])) / tile * uv_scale
    for i in range(1, rows):
        for j in range(cols):
            vs[i][j] = vs[i - 1][j] + vlen(vsub(grid[i][j], grid[i - 1][j])) / tile * uv_scale
    for i in range(rows - 1):
        for j in range(cols - 1):
            pts = [grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]]
            uvs = [(us[i][j] + uvo[0], vs[i][j] + uvo[1]), (us[i][j + 1] + uvo[0], vs[i][j] + uvo[1]),
                   (us[i][j + 1] + uvo[0], vs[i + 1][j] + uvo[1]), (us[i][j] + uvo[0], vs[i + 1][j] + uvo[1])]
            b.add_face(pts, mat, uvs=uvs, tint=tint, mud=mud, smooth=True)
            if double_sided:
                b.add_face(list(reversed(pts)), mat, uvs=list(reversed(uvs)),
                           tint=tuple(c * 0.82 for c in tint), mud=mud, smooth=True)


def build_dugout_entrance_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.52
    b.mud_depth = 0.58
    # ---- dark recess behind the opening ----
    dark = (0.022, 0.022, 0.020)
    for quad in (
        [(-0.70, 0.42, 0.0), (0.70, 0.42, 0.0), (0.70, 0.42, 1.80), (-0.70, 0.42, 1.80)],
        [(-0.70, -0.82, 0.0), (-0.70, 0.42, 0.0), (-0.70, 0.42, 1.80), (-0.70, -0.82, 1.80)],
        [(0.70, -0.82, 0.0), (0.70, 0.42, 0.0), (0.70, 0.42, 1.80), (0.70, -0.82, 1.80)],
        [(-0.70, -0.82, 0.0), (0.70, -0.82, 0.0), (0.70, 0.42, 0.0), (-0.70, 0.42, 0.0)],
    ):
        b.add_face(quad, "burlap", colors=[dark] * 4, smooth=False)
    # ---- timber frame ----
    for side in (-1.0, 1.0):
        x = side * 0.69
        b.plank((x, -0.83, -0.04), (x + side * 0.012, -0.83, 1.93), 0.175, 0.175, "timber", up=(0.0, 1.0, 0.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.70, 0.86))
        b.plank((x, 0.50, -0.04), (x, 0.50, 1.72), 0.15, 0.15, "timber", up=(0.0, 1.0, 0.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.62, 0.76))
        # side top beam front-to-back
        b.plank((x, -0.92, 1.76), (x, 0.56, 1.68), 0.12, 0.11, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.66, 0.8))
        # flanking wing boards on the outside of each post
        wx = side * 0.90
        for k in range(2):
            z0 = 0.05 + k * 0.92
            z1 = z0 + 0.86 + rng.uniform(-0.05, 0.03)
            b.plank((wx, -0.74, z0), (wx + side * rng.uniform(-0.015, 0.02), -0.74 + rng.uniform(-0.01, 0.01), z1),
                    0.23, 0.045, "timber", up=(0.0, -1.0, 0.0), taper_end=0.96,
                    tint=jitter_tint(rng, 0.68, 0.88))
        # knee brace under the lintel
        b.plank((side * 0.60, -0.95, 1.50), (side * 0.94, -0.95, 1.90), 0.085, 0.07, "timber",
                up=(0.0, -1.0, 0.0), taper_end=0.92, tint=jitter_tint(rng, 0.64, 0.78))
    # lintel
    b.plank((-1.04, -0.83, 1.985), (1.04, -0.83, 1.985), 0.215, 0.19, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.96, tint=jitter_tint(rng, 0.68, 0.84))
    # threshold + two steps inside
    b.plank((-0.88, -0.90, 0.065), (0.88, -0.90, 0.065), 0.13, 0.12, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.96, tint=jitter_tint(rng, 0.58, 0.72), mud=1.3)
    for sy, sz in ((-0.52, 0.055), (-0.18, 0.105)):
        b.box((rng.uniform(-0.04, 0.04), sy, sz), (1.22, 0.24, 0.055), "timber",
              basis=euler_basis(0.0, 0.0, rng.uniform(-0.02, 0.02)), board=True,
              tint=jitter_tint(rng, 0.56, 0.7), mud=1.3)
    # ---- corrugated pitched awning ----
    # front slope (eaves -> ridge), back slope (ridge -> rear eaves)
    b.wavy_sheet(
        (-1.08, -1.16, 1.855), (1.0, 0.01, 0.01), (0.015, 0.84, 0.33), 2.16, 1.30, 13, 0.021,
        "corrugated_iron", ny=1, tint=(0.94, 0.92, 0.90), uvo=(0.15, 0.25),
        skip_cells=[(0, 0), (1, 0)],
    )
    b.wavy_sheet(
        (-1.06, 1.02, 1.90), (1.0, 0.0, 0.0), (0.0, -0.86, 0.315), 2.12, 1.30, 13, 0.020,
        "corrugated_iron", ny=1, tint=(0.84, 0.82, 0.80), uvo=(0.55, 0.15),
    )
    # ridge batten and two purlins
    b.plank((-1.10, -0.06, 2.30), (1.10, -0.06, 2.30), 0.075, 0.055, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.95, tint=jitter_tint(rng, 0.64, 0.78))
    for py, pz in ((-0.52, 2.07), (0.50, 2.08)):
        b.plank((-1.08, py, pz), (1.08, py, pz), 0.06, 0.05, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.6, 0.74))
    # ---- hanging canvas flap (drawn to the left, dark gap on the right) ----
    cols, rows_n = 6, 5
    grid: List[List[Vec3]] = []
    for r in range(rows_n):
        row_pts: List[Vec3] = []
        v = r / (rows_n - 1)
        for c in range(cols):
            u = c / (cols - 1)
            x = -0.60 + u * 0.86
            z = 1.80 - v * (1.42 - 0.22 * u)
            fold = 0.055 * math.sin(u * 9.5 + r * 0.3) * (0.35 + 0.65 * v)
            pull = 0.20 * u * (0.2 + 0.8 * v)
            y = -0.865 - fold + pull
            row_pts.append((x + 0.03 * math.sin(v * 6.0), y, z))
        grid.append(row_pts)
    _cloth_panel(b, grid, "burlap", tint=(0.72, 0.68, 0.57), uv_scale=1.0, mud=0.9, uvo=(0.17, 0.31))
    # rolled top hem tied with a cord
    b.tube([(-0.60, -0.88, 1.80), (-0.15, -0.90, 1.79), (0.27, -0.88, 1.79)], 0.028, "burlap",
           sides=5, caps=True, tint=(0.66, 0.62, 0.52), mud=0.2)
    # ---- sandbags flanking the entrance ----
    add_sandbag(b, (-0.98, -0.98, 0.092), yaw=0.08, rng=rng, tint=jitter_tint(rng, 0.76, 0.9))
    add_sandbag(b, (0.97, -0.99, 0.09), yaw=-0.12, rng=rng, tint=jitter_tint(rng, 0.74, 0.88))


# --------------------------------------------------------------------------
# barbed wire / concertina belts (pure geometry, no alpha cards)
# --------------------------------------------------------------------------

def add_wire_picket(
    b: Builder, x: float, y: float, lean_x: float = 0.0, lean_y: float = 0.0, height: float = 1.28,
    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), base_z: float = -0.05,
) -> Vec3:
    top = (x + lean_x * height, y + lean_y * height, height)
    mid = (x + lean_x * height * 0.5, y + lean_y * height * 0.5, height * 0.5)
    b.tube([(x, y, base_z), mid, top], 0.024, "steel", sides=5, caps=True, radius_end=0.019,
           tint=tuple(c * 0.86 for c in tint))
    axis = vnorm(vsub(top, (x, y, base_z)))
    helper = (1.0, 0.0, 0.0) if abs(axis[0]) < 0.8 else (0.0, 1.0, 0.0)
    n1 = vnorm(vcross(axis, helper))
    n2 = vcross(axis, n1)
    for hz in (0.99, 1.24):
        c = vadd((x, y, 0.0), vmul(axis, hz / max(axis[2], 0.2)))
        if vlen(c) > 100.0:
            c = (x, y, hz)
        ring = [vadd(c, vadd(vmul(n1, math.cos(a) * 0.052), vmul(n2, math.sin(a) * 0.052))) for a in
                (i * 2.0 * math.pi / 6 for i in range(6))]
        b.tube(ring, 0.011, "steel", sides=3, closed=True, tint=tuple(c_ * 0.82 for c_ in tint))
    return top


def add_concertina(
    b: Builder, x0: float, x1: float, turns: float, radius: float, z_center: float, phase: float = 0.0,
    segs_per_turn: int = 12, wire_r: float = 0.016, wobble: float = 0.03, flatten: float = 0.0,
    flatten_center: float = 0.5, flatten_width: float = 0.22, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> List[Vec3]:
    n = int(round(turns * segs_per_turn))
    pts: List[Vec3] = []
    for i in range(n + 1):
        t = i / n
        ang = phase + 2.0 * math.pi * turns * t
        g = math.exp(-((t - flatten_center) / flatten_width) ** 2) * flatten
        rr = radius * (1.0 + wobble * math.sin(3.3 * ang + phase * 1.7))
        x = x0 + (x1 - x0) * t
        y = rr * math.cos(ang) * (1.0 + 0.28 * g)
        z = z_center * (1.0 - 0.82 * g) + rr * math.sin(ang) * (1.0 - 0.62 * g)
        z = max(z, 0.03)
        pts.append((x, y, z))
    b.tube(pts, wire_r, "steel", sides=3, caps=True, tint=tint)
    return pts


def add_wire_strand(b: Builder, x0: float, x1: float, y: float, z0: float, z1: float, sag: float = 0.05,
                    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), segments: int = 5,
                    barbs: int = 0, rng: Optional[random.Random] = None) -> None:
    pts = []
    for i in range(segments + 1):
        t = i / segments
        z = z0 + (z1 - z0) * t - sag * math.sin(math.pi * t)
        pts.append((x0 + (x1 - x0) * t, y + 0.04 * math.sin(t * 5.0), z))
    b.tube(pts, 0.013, "steel", sides=3, caps=True, tint=tint)
    if barbs > 0 and rng is not None:
        for k in range(barbs):
            t = (k + 0.5 + rng.uniform(-0.25, 0.25)) / barbs
            z = z0 + (z1 - z0) * t - sag * math.sin(math.pi * t)
            add_barb(b, (x0 + (x1 - x0) * t, y + 0.04 * math.sin(t * 5.0), z), rng, axis_hint=(1.0, 0.0, 0.0), size=0.065)


def add_barb(b: Builder, center: Vec3, rng: random.Random, axis_hint: Vec3 = (1.0, 0.0, 0.0), size: float = 0.07) -> None:
    ax = vnorm(axis_hint)
    helper = (0.0, 0.0, 1.0) if abs(ax[2]) < 0.85 else (0.0, 1.0, 0.0)
    u = vnorm(vcross(ax, helper))
    u = mat_vec(rot_x(rng.uniform(0.0, math.pi)), u)
    v = vcross(ax, u)
    a = vadd(center, vmul(u, size))
    b_ = vsub(center, vmul(u, size))
    c = vadd(center, vmul(v, 0.016))
    d = vsub(center, vmul(v, 0.016))
    for tri in ((a, b_, c), (a, d, b_)):
        b.add_face(tri, "steel", uvs=[(0.0, 0.0), (0.2, 0.0), (0.1, 0.15)], tint=(0.62, 0.60, 0.58), smooth=False)


def build_wire_picket_screw(b: Builder) -> None:
    b.mud_z = 0.34
    add_wire_picket(b, 0.0, 0.0, lean_x=0.04, lean_y=0.0)


def build_wire_belt_straight_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.3
    b.mud_depth = 0.34
    add_wire_picket(b, -1.86, 0.04, lean_x=0.05, lean_y=-0.02)
    add_wire_picket(b, 1.84, -0.03, lean_x=-0.04, lean_y=0.01)
    pts = add_concertina(b, -1.80, 1.80, 9.0, 0.30, 0.41, phase=0.3, segs_per_turn=8)
    for k in range(5, len(pts), 7):
        add_barb(b, pts[k], rng, axis_hint=(1.0, 0.0, 0.0), size=0.065)
    add_wire_strand(b, -1.84, 1.84, -0.16, 0.36, 0.34, sag=0.04, tint=(0.9, 0.88, 0.84), barbs=10, rng=rng)
    add_wire_strand(b, -1.84, 1.84, 0.13, 0.78, 0.80, sag=0.06, tint=(0.94, 0.92, 0.88), barbs=11, rng=rng)
    add_wire_strand(b, -1.84, 1.84, 0.02, 1.14, 1.10, sag=0.05, tint=(0.88, 0.86, 0.82), barbs=12, rng=rng)


def build_wire_belt_concertina_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.3
    b.mud_depth = 0.36
    for px, py in ((-1.84, 0.26), (-0.61, -0.26), (0.61, 0.26), (1.84, -0.26)):
        add_wire_picket(b, px, py, lean_x=rng.uniform(-0.05, 0.05), lean_y=-0.09 * (1.0 if py > 0 else -1.0) + rng.uniform(-0.03, 0.03))
    pts1 = add_concertina(b, -1.82, 1.82, 7.5, 0.38, 0.48, phase=0.2, segs_per_turn=8)
    pts2 = add_concertina(b, -1.80, 1.80, 6.5, 0.35, 0.47, phase=2.4, segs_per_turn=8, tint=(0.9, 0.88, 0.84))
    for k in range(4, len(pts1), 8):
        add_barb(b, pts1[k], rng, axis_hint=(1.0, 0.0, 0.0), size=0.065)
    for k in range(2, len(pts2), 9):
        add_barb(b, pts2[k], rng, axis_hint=(1.0, 0.0, 0.0), size=0.065)
    add_wire_strand(b, -1.84, 1.84, 0.0, 0.44, 0.42, sag=0.05, barbs=12, rng=rng)
    add_wire_strand(b, -1.84, 1.84, 0.22, 1.02, 1.02, sag=0.07, tint=(0.92, 0.9, 0.86), barbs=12, rng=rng)


def build_wire_belt_broken_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.3
    b.mud_depth = 0.36
    add_wire_picket(b, -1.86, 0.02, lean_x=0.02, lean_y=0.0)
    add_wire_picket(b, 1.86, 0.05, lean_x=-0.32, lean_y=0.10, height=1.2)
    pts = add_concertina(b, -1.80, 1.80, 8.0, 0.34, 0.43, phase=0.8, segs_per_turn=8, flatten=0.86,
                         flatten_center=0.52, flatten_width=0.20)
    for k in range(5, len(pts), 7):
        add_barb(b, pts[k], rng, axis_hint=(1.0, 0.0, 0.0), size=0.065)
    add_wire_strand(b, -1.84, -0.55, -0.10, 0.86, 0.52, sag=0.08, tint=(0.92, 0.9, 0.86), barbs=9, rng=rng)
    # snapped strand drooping to the ground
    b.tube([(0.55, 0.08, 0.64), (0.85, 0.26, 0.36), (1.15, 0.18, 0.10), (1.40, -0.12, 0.05)], 0.012,
           "steel", sides=3, caps=True, tint=(0.9, 0.88, 0.84))
    # tangled bent strands in the gap
    for x0, y0, x1, y1, zz in ((0.1, -0.2, 0.9, 0.15, 0.2), (0.35, 0.25, 1.25, -0.2, 0.14)):
        b.tube([(x0, y0, zz + 0.32), ((x0 + x1) * 0.5, (y0 + y1) * 0.5 + 0.10, zz + 0.06),
                (x1, y1, zz)], 0.011, "steel", sides=3, caps=True, tint=(0.86, 0.84, 0.8))
    pts2 = add_concertina(b, -0.2, 1.1, 1.5, 0.27, 0.16, phase=1.1, segs_per_turn=9, flatten=0.55,
                          flatten_center=0.5, flatten_width=0.4)
    for k in (4, 9, 14):
        if k < len(pts2):
            add_barb(b, pts2[k], rng, axis_hint=(1.0, 0.0, 0.0))


# --------------------------------------------------------------------------
# shell-crater rim debris (depressions are owned by the terrain heightfield)
# --------------------------------------------------------------------------

def add_brodie_helmet(
    b: Builder, center: Vec3, basis: Optional[Basis] = None, radius: float = 0.165,
    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 0.9,
) -> None:
    basis = basis or IDENTITY
    sides = 9
    prof = [(1.0, 0.002), (0.66, 0.014), (0.60, 0.040), (0.40, 0.082), (0.17, 0.108), (0.05, 0.118)]
    rings: List[List[Vec3]] = []
    for r_scale, z in prof:
        ring = []
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides + 0.12
            wob = 1.0 + (0.035 if r_scale > 0.9 else 0.0) * math.sin(ang * 3.0 + 0.7)
            p = (radius * r_scale * wob * math.cos(ang), radius * r_scale * wob * math.sin(ang), z)
            ring.append(transform_point(p, center, basis))
        rings.append(ring)
    b.loft(rings, "steel", closed_ring=True, cap_start=True, cap_end=True, smooth=True,
           tint=tint, mud=mud)


def add_canteen(
    b: Builder, center: Vec3, basis: Optional[Basis] = None, rng: Optional[random.Random] = None,
    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 0.8,
) -> None:
    basis = basis or IDENTITY
    rng = rng or b.rng
    # flattened kidney-shaped body: rings stacked along local Z
    prof = [(-0.115, 0.52), (-0.06, 0.92), (0.02, 1.0), (0.085, 0.84), (0.118, 0.55)]
    sides = 7
    rings: List[List[Vec3]] = []
    for z, rs in prof:
        ring = []
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides
            rx = 0.102 * rs
            ry = 0.048 * rs
            p = (math.cos(ang) * rx + 0.012 * math.cos(2 * ang), math.sin(ang) * ry, z + 0.01 * math.sin(ang))
            ring.append(transform_point(p, center, basis))
        rings.append(ring)
    b.loft(rings, "steel", closed_ring=True, cap_start=True, cap_end=True, smooth=True,
           tint=tuple(c * 0.86 for c in tint), mud=mud)
    # neck + stopper
    neck_top = transform_point((0.0, 0.0, 0.175), center, basis)
    neck_bot = transform_point((0.0, 0.0, 0.105), center, basis)
    b.tube([neck_bot, neck_top], 0.022, "steel", sides=5, caps=True, radius_end=0.020,
           tint=tuple(c * 0.78 for c in tint), mud=mud * 0.5)
    # cloth strap folded over the body
    p0 = transform_point((-0.11, -0.01, 0.115), center, basis)
    p1 = transform_point((0.02, -0.065, 0.14), center, basis)
    p2 = transform_point((0.11, -0.01, 0.06), center, basis)
    b.tube([p0, p1, p2], 0.018, "burlap", sides=4, caps=True, tint=(0.72, 0.68, 0.56), mud=mud)


def build_crater_rim_debris_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.36
    b.mud_depth = 0.4
    # broken planks and a snapped beam tossed around the crater lip (centre kept open)
    plank_specs = [
        (28.0, 1.25, 0.95, 0.20, 0.035, 0.10, 0.02, 0.04),
        (74.0, 1.48, 0.72, 0.16, 0.034, -0.06, 0.12, 0.0),
        (122.0, 1.18, 1.05, 0.19, 0.04, 0.04, -0.05, 0.06),
        (165.0, 1.50, 0.62, 0.15, 0.032, 0.14, 0.10, 0.0),
        (208.0, 1.32, 0.86, 0.18, 0.036, -0.12, -0.04, 0.05),
        (252.0, 1.52, 0.55, 0.14, 0.034, 0.08, 0.18, 0.0),
        (305.0, 1.22, 0.98, 0.2, 0.038, -0.05, 0.06, 0.07),
        (342.0, 1.56, 0.48, 0.13, 0.03, 0.16, -0.08, 0.0),
        (48.0, 1.32, 0.78, 0.15, 0.032, 0.10, -0.04, 0.03),
        (282.0, 1.46, 0.60, 0.14, 0.03, -0.06, 0.12, 0.0),
    ]
    for ang_deg, rad, length, width, thick, zlift, ztan, bend in plank_specs:
        ang = math.radians(ang_deg)
        rad += 0.14
        cx, cy = math.cos(ang) * rad, math.sin(ang) * rad
        yaw = ang + math.pi * 0.5 + rng.uniform(-0.7, 0.7)
        dx, dy = math.cos(yaw), math.sin(yaw)
        z0 = 0.022 + rng.uniform(0.0, 0.03)
        z1 = z0 + zlift
        p0 = (cx - dx * length * 0.5, cy - dy * length * 0.5, z0)
        p1 = (cx + dx * length * 0.5, cy + dy * length * 0.5, z1)
        tip = (cx + dx * (length * 0.5 + 0.10), cy + dy * (length * 0.5 + 0.08), z1 + 0.02)
        if rng.random() < 0.45:
            # snapped two-piece plank
            mid = vlerp(p0, p1, rng.uniform(0.45, 0.62))
            mid = (mid[0], mid[1], mid[2] + 0.03)
            b.plank(p0, mid, width, thick, "timber", up=(0.0, 0.0, 1.0), bend=bend, taper_end=0.9,
                    tint=jitter_tint(rng, 0.62, 0.82))
            b.plank(mid, p1, width * 0.94, thick, "timber", up=(0.0, 0.0, 1.0), taper_start=0.9, taper_end=0.82,
                    tint=jitter_tint(rng, 0.58, 0.76))
        elif rng.random() < 0.5:
            b.plank(p0, p1, width, thick, "timber", up=(0.0, 0.0, 1.0), bend=bend, taper_end=0.55,
                    tint=jitter_tint(rng, 0.62, 0.82))
        else:
            b.plank(p0, tip, width, thick, "timber", up=(0.0, 0.0, 1.0), bend=bend, taper_end=0.14,
                    tint=jitter_tint(rng, 0.6, 0.8))
    # leaning roof beam
    b.plank((-0.25, 1.18, 0.03), (0.42, 1.38, 0.52), 0.11, 0.10, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.8, tint=jitter_tint(rng, 0.58, 0.74), mud=0.7)
    # mud / chalk clods around the rim
    clods = [
        (-1.35, 0.25, 0.09, 0.42, 0.30, 0.22), (0.55, -1.35, 0.08, 0.36, 0.28, 0.20),
        (1.30, 0.52, 0.08, 0.38, 0.30, 0.20), (-0.45, -1.28, 0.07, 0.34, 0.26, 0.18),
        (0.28, 1.38, 0.08, 0.40, 0.28, 0.20), (-1.05, -0.72, 0.07, 0.32, 0.24, 0.17),
        (0.82, -1.22, 0.08, 0.34, 0.26, 0.19), (-1.34, 0.02, 0.07, 0.3, 0.24, 0.17),
    ]
    for i, (x, y, z, sx, sy, sz) in enumerate(clods):
        b.rock((x * 1.14, y * 1.14, z), (sx, sy, sz), "mud", seed=i + 3, sides=6, tint=jitter_tint(rng, 0.7, 0.9))
    # rusted Brodie helmet resting on a clod
    hb = mat_mul(rot_z(-0.7), mat_mul(rot_x(-0.42), rot_y(0.22)))
    add_brodie_helmet(b, (1.16, -1.08, 0.115), hb, radius=0.165, tint=(0.9, 0.88, 0.82), mud=0.9)
    # twisted sheet-metal scraps
    b.plank((-1.26, 0.92, 0.075), (-0.64, 1.18, 0.19), 0.11, 0.012, "steel", up=(0.0, 0.0, 1.0),
            bend=0.06, taper_end=0.72, board=False, tint=(0.9, 0.86, 0.8))
    b.plank((0.72, 1.04, 0.06), (1.28, 1.18, 0.11), 0.085, 0.012, "steel", up=(0.0, 0.0, 1.0),
            bend=-0.04, taper_end=0.8, board=False, tint=(0.86, 0.82, 0.76))


def build_crater_rim_debris_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.30
    b.mud_depth = 0.34
    # discarded sandbags: one deflated flat, one torn open
    add_sandbag(b, (-1.22, 0.56, 0.055), yaw=0.55, pitch=0.04, slump=0.02, deflate=0.62,
                tint=jitter_tint(rng, 0.68, 0.82), rng=rng)
    add_sandbag(b, (1.02, -0.82, 0.07), yaw=-0.85, pitch=0.06, roll=0.10, slump=0.03, deflate=0.28,
                torn_end=True, tint=jitter_tint(rng, 0.66, 0.80), rng=rng)
    add_sandbag(b, (1.46, 0.66, 0.05), yaw=1.9, deflate=0.72, tint=jitter_tint(rng, 0.60, 0.74), rng=rng)
    # canteen
    cb = mat_mul(rot_z(0.6), mat_mul(rot_x(1.15), rot_y(0.2)))
    add_canteen(b, (0.42, 1.36, 0.075), cb, rng=rng, tint=(0.92, 0.86, 0.78), mud=0.9)
    # twisted corrugated scrap sheets
    b.wavy_sheet((-1.78, -1.22, 0.03), (0.92, 0.36, 0.06), (0.10, 0.72, 0.36), 0.95, 0.82, 5, 0.02,
                 "corrugated_iron", ny=1, tint=(0.82, 0.8, 0.76), skip_cells=[(0, 0), (9, 0), (8, 0)])
    b.wavy_sheet((0.72, 1.24, 0.02), (0.86, -0.22, 0.04), (0.16, 0.42, 0.42), 0.86, 0.58, 4, 0.018,
                 "corrugated_iron", ny=1, tint=(0.76, 0.74, 0.7), skip_cells=[(0, 0)])
    b.wavy_sheet((-0.78, -1.62, 0.03), (-0.78, 0.18, 0.05), (-0.12, 0.5, 0.55), 0.78, 0.62, 4, 0.019,
                 "corrugated_iron", ny=1, tint=(0.8, 0.78, 0.74), skip_cells=[(7, 0)])
    # dented mess tin
    mb = mat_mul(rot_z(1.2), rot_x(0.15))
    b.box((1.58, -0.54, 0.06), (0.18, 0.13, 0.095), "steel", basis=mb, tint=(0.84, 0.82, 0.74), mud=1.2)
    b.tube([(1.50, -0.48, 0.10), (1.57, -0.53, 0.145), (1.64, -0.58, 0.10)], 0.010, "steel", sides=3,
           caps=True, tint=(0.8, 0.78, 0.7))


def build_crater_rim_rubble_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.26
    b.mud_depth = 0.3
    # tumbled bricks around the lip
    brick_slots = [(15, 1.35), (52, 1.15), (95, 1.45), (140, 1.2), (182, 1.52), (224, 1.3),
                   (262, 1.12), (300, 1.42), (338, 1.25), (70, 1.72), (120, 1.6), (200, 1.72),
                   (246, 1.58), (320, 1.66)]
    for k, (ang_deg, rad) in enumerate(brick_slots):
        ang = math.radians(ang_deg)
        rad += 0.16
        c = (math.cos(ang) * rad, math.sin(ang) * rad, 0.035 + rng.uniform(0.0, 0.03))
        sb = euler_basis(rng.uniform(-0.35, 0.35), rng.uniform(-0.3, 0.3), rng.uniform(0.0, 3.14))
        add_brick_unit(b, c, sb, rng, tint=jitter_tint(rng, 0.7, 0.94), mud=1.15)
    # plaster / chalk lumps and broken masonry chunks
    chunks = [(35, 1.62, 0.34, 0.26, 0.2), (118, 1.58, 0.42, 0.3, 0.24), (198, 1.62, 0.3, 0.24, 0.18),
              (286, 1.7, 0.38, 0.28, 0.22), (330, 1.58, 0.28, 0.22, 0.16), (240, 1.55, 0.36, 0.3, 0.2)]
    for i, (ang_deg, rad, sx, sy, sz) in enumerate(chunks):
        ang = math.radians(ang_deg)
        rad += 0.14
        c = (math.cos(ang) * rad, math.sin(ang) * rad, sz * 0.36)
        b.rock(c, (sx, sy, sz), "plaster", seed=i + 11, sides=5, tint=jitter_tint(rng, 0.72, 0.92))
    # two large broken wall lumps with brick-showing sides
    for (x, y, z, sx, sy, sz) in [(-1.42, -0.72, 0.12, 0.36, 0.3, 0.26), (1.24, 1.2, 0.11, 0.32, 0.28, 0.24)]:
        b.rock((x, y, z), (sx, sy, sz), "brick", seed=int(abs(x * 100)), sides=6, tint=(0.82, 0.8, 0.78), mud=1.1)
    # splintered timber ends
    for (x0, y0, x1, y1, z1) in [(-0.35, 1.55, -0.05, 1.95, 0.28), (1.5, -0.25, 1.86, -0.5, 0.16),
                                  (-1.48, 0.75, -1.82, 0.92, 0.14)]:
        b.plank((x0, y0, 0.03), (x1, y1, z1), 0.11, 0.036, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.2, tint=jitter_tint(rng, 0.6, 0.78))


# --------------------------------------------------------------------------
# shattered orchard trees (bark + exposed pale timber on splinter breaks)
# --------------------------------------------------------------------------

def _ring_xy(center: Vec3, radius: float, sides: int, phase: float = 0.0, irregular: float = 0.0,
             rng: Optional[random.Random] = None) -> List[Vec3]:
    pts: List[Vec3] = []
    for j in range(sides):
        ang = 2.0 * math.pi * j / sides + phase
        r = radius
        if irregular > 0.0 and rng is not None:
            r *= 1.0 + rng.uniform(-irregular, irregular)
        pts.append((center[0] + math.cos(ang) * r, center[1] + math.sin(ang) * r, center[2]))
    return pts


def _ring_x(center: Vec3, radius: float, sides: int, phase: float = 0.0, irregular: float = 0.0,
            rng: Optional[random.Random] = None) -> List[Vec3]:
    pts: List[Vec3] = []
    for j in range(sides):
        ang = 2.0 * math.pi * j / sides + phase
        r = radius
        if irregular > 0.0 and rng is not None:
            r *= 1.0 + rng.uniform(-irregular, irregular)
        pts.append((center[0], center[1] + math.cos(ang) * r, center[2] + math.sin(ang) * r))
    return pts


def _trunk_rings_xy(
    centers: List[Vec3], radii: List[float], sides: int, rng: random.Random, irregular: float = 0.08,
) -> List[List[Vec3]]:
    rings = []
    phase = rng.uniform(0.0, 0.4)
    for c, r in zip(centers, radii):
        rings.append(_ring_xy(c, r, sides, phase=phase, irregular=irregular, rng=rng))
    return rings


def _splinter_crown(
    b: Builder, base_ring: List[Vec3], base_z: float, rng: random.Random, height_range: Tuple[float, float],
    tall_every: int = 3, tall_extra: float = 0.35, shrink: float = 0.62, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
    mud: float = 0.0,
) -> List[Vec3]:
    n = len(base_ring)
    cx = sum(p[0] for p in base_ring) / n
    cy = sum(p[1] for p in base_ring) / n
    spike_ring: List[Vec3] = []
    for j, p in enumerate(base_ring):
        h = rng.uniform(*height_range)
        if j % tall_every == 0:
            h += tall_extra * rng.uniform(0.55, 1.0)
        f = shrink * rng.uniform(0.72, 1.2)
        spike_ring.append((cx + (p[0] - cx) * f, cy + (p[1] - cy) * f, base_z + h))
    # outer crown faces from the bark top ring to the jagged spike ring (pale broken timber)
    for j in range(n):
        j2 = (j + 1) % n
        pts = [base_ring[j], base_ring[j2], spike_ring[j2], spike_ring[j]]
        # keep UVs planar in XY/Z consistent
        uvs = [(q[0] / 0.8 + 0.3, q[2] / 0.8 + 0.1) for q in pts]
        b.add_face(pts, "timber", uvs=uvs, smooth=False, tint=tint, mud=mud)
    # inner recessed cap (darker, reads as the hollow heart of the break)
    inner = [(cx + (p[0] - cx) * 0.42, cy + (p[1] - cy) * 0.42, base_z + 0.015) for p in spike_ring]
    cap_pts = [inner[j] for j in range(n)]
    uvs = [(q[0] / 0.8 + 0.3, q[1] / 0.8 + 0.4) for q in cap_pts]
    b.add_face(cap_pts, "timber", uvs=uvs, smooth=False, tint=tuple(c * 0.62 for c in tint), mud=0.2)
    return spike_ring


def _add_roots(
    b: Builder, rng: random.Random, count: int, base_z: float, radius: float, length_range: Tuple[float, float],
    sides: int = 5, start_phase: float = 0.3, tint: Tuple[float, float, float] = (0.82, 0.8, 0.76),
) -> None:
    for k in range(count):
        ang = start_phase + k * (2.0 * math.pi / count) + rng.uniform(-0.25, 0.25)
        length = rng.uniform(*length_range)
        ca, sa = math.cos(ang), math.sin(ang)
        p0 = (ca * radius * 0.62, sa * radius * 0.62, base_z + 0.20)
        p1 = (ca * (radius * 0.95 + length * 0.45), sa * (radius * 0.95 + length * 0.45), base_z + 0.07 + rng.uniform(-0.02, 0.02))
        p2 = (ca * (radius + length), sa * (radius + length), -0.03)
        b.tube([p0, p1, p2], 0.085, "bark", sides=sides, caps=True, radius_end=0.032, grain_u=True,
               tint=tint, mud=1.3)


def _add_stub(
    b: Builder, origin: Vec3, direction: Vec3, length: float, r0: float, r1: float, rng: random.Random,
    sides: int = 5, tint: Tuple[float, float, float] = (0.86, 0.84, 0.8), bend: float = 0.04,
) -> None:
    d = vnorm(direction)
    n1 = vnorm(vcross(d, (0.0, 0.0, 1.0) if abs(d[2]) < 0.85 else (1.0, 0.0, 0.0)))
    mid = vadd(vadd(origin, vmul(d, length * 0.55)), vmul(n1, bend))
    end = vadd(origin, vmul(d, length))
    b.tube([origin, mid, end], r0, "bark", sides=sides, caps=True, radius_end=r1, grain_u=True, tint=tint)
    # pale splinter break at the tip
    tip = vadd(end, vmul(d, 0.07))
    b.tube([end, tip], r1 * 0.95, "timber", sides=sides, caps=True, radius_end=r1 * 0.25,
           grain_u=True, tint=(0.86, 0.82, 0.74))


def build_tree_stump_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.5
    b.mud_depth = 0.48
    sides = 9
    centers = [(0.0, 0.0, -0.06), (0.015, 0.01, 0.24), (0.02, -0.01, 0.50), (0.03, 0.0, 0.58)]
    radii = [0.37, 0.30, 0.275, 0.25]
    rings = _trunk_rings_xy(centers, radii, sides, rng, irregular=0.075)
    b.loft(rings[:3], "bark", closed_ring=True, cap_start=False, cap_end=False, smooth=True,
           tint=(0.95, 0.93, 0.9), mud=1.1)
    # stepped lip into the jagged break
    base_ring = rings[2]
    top_in = [(p[0] * 0.94, p[1] * 0.94, p[2] + 0.035) for p in base_ring]
    for j in range(sides):
        j2 = (j + 1) % sides
        b.add_face([base_ring[j], base_ring[j2], top_in[j2], top_in[j]],
                   "bark", uvs=[(j * 0.14, 0.9), ((j + 1) * 0.14, 0.9), ((j + 1) * 0.14, 0.97), (j * 0.14, 0.97)],
                   tint=(0.9, 0.88, 0.85), mud=1.0)
    _splinter_crown(b, top_in, 0.60, rng, (0.05, 0.19), tall_every=3, tall_extra=0.18, shrink=0.60,
                    tint=(0.92, 0.88, 0.8))
    # two loose splinters still attached at the rim
    b.plank((-0.12, 0.06, 0.56), (-0.20, 0.14, 0.93), 0.075, 0.05, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.12, tint=(0.9, 0.86, 0.78), mud=0.3)
    b.plank((0.10, -0.08, 0.55), (0.23, -0.16, 0.84), 0.06, 0.045, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.10, tint=(0.86, 0.82, 0.74), mud=0.3)
    _add_roots(b, rng, 5, 0.0, 0.30, (0.36, 0.58))


def build_tree_trunk_shattered_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.6
    b.mud_depth = 0.55
    sides = 10
    centers = [(0.0, 0.0, -0.08), (0.02, 0.01, 0.38), (0.07, 0.0, 0.95), (0.06, -0.04, 1.55),
               (0.12, -0.02, 2.12), (0.10, 0.02, 2.62), (0.14, 0.0, 2.98)]
    radii = [0.40, 0.33, 0.295, 0.27, 0.245, 0.215, 0.19]
    rings = _trunk_rings_xy(centers, radii, sides, rng, irregular=0.075)
    b.loft(rings, "bark", closed_ring=True, cap_start=False, cap_end=False, smooth=True,
           tint=(0.96, 0.94, 0.9), mud=1.05)
    base_ring = rings[-1]
    top_in = [(p[0] * 0.95, p[1] * 0.95, p[2] + 0.03) for p in base_ring]
    for j in range(sides):
        j2 = (j + 1) % sides
        b.add_face([base_ring[j], base_ring[j2], top_in[j2], top_in[j]],
                   "bark", uvs=[(j * 0.12, 0.95), ((j + 1) * 0.12, 0.95), ((j + 1) * 0.12, 1.01), (j * 0.12, 1.01)],
                   tint=(0.9, 0.88, 0.85), mud=0.6)
    _splinter_crown(b, top_in, 3.01, rng, (0.10, 0.28), tall_every=4, tall_extra=0.32, shrink=0.62,
                    tint=(0.92, 0.88, 0.8), mud=0.2)
    # broken branch stubs
    _add_stub(b, (0.26, -0.03, 1.72), (1.0, -0.25, 0.42), 0.62, 0.075, 0.045, rng)
    _add_stub(b, (-0.14, -0.22, 2.18), (-0.72, -0.55, 0.55), 0.52, 0.065, 0.038, rng)
    _add_stub(b, (0.10, 0.22, 2.55), (0.35, 0.82, 0.5), 0.42, 0.055, 0.034, rng)
    # loose splinters hanging at the crown
    b.plank((0.10, 0.02, 3.0), (-0.05, 0.12, 3.62), 0.085, 0.055, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.1, tint=(0.92, 0.88, 0.8), mud=0.15)
    b.plank((0.18, -0.04, 3.0), (0.34, -0.1, 3.48), 0.07, 0.05, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.1, tint=(0.88, 0.84, 0.76), mud=0.15)
    _add_roots(b, rng, 5, 0.0, 0.33, (0.40, 0.66))


def build_tree_trunk_leaning_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.56
    b.mud_depth = 0.52
    sides = 8
    centers = [(0.0, 0.0, -0.08), (0.14, 0.03, 0.38), (0.34, 0.08, 0.95), (0.52, 0.11, 1.50),
               (0.68, 0.14, 1.98), (0.80, 0.16, 2.30)]
    radii = [0.36, 0.30, 0.27, 0.235, 0.20, 0.175]
    rings = _trunk_rings_xy(centers, radii, sides, rng, irregular=0.08)
    b.loft(rings, "bark", closed_ring=True, cap_start=False, cap_end=False, smooth=True,
           tint=(0.94, 0.92, 0.88), mud=1.05)
    base_ring = rings[-1]
    cx = sum(p[0] for p in base_ring) / sides
    cy = sum(p[1] for p in base_ring) / sides
    top_in = [(cx + (p[0] - cx) * 0.94, cy + (p[1] - cy) * 0.94, p[2] + 0.03) for p in base_ring]
    for j in range(sides):
        j2 = (j + 1) % sides
        b.add_face([base_ring[j], base_ring[j2], top_in[j2], top_in[j]],
                   "bark", uvs=[(j * 0.15, 0.9), ((j + 1) * 0.15, 0.9), ((j + 1) * 0.15, 0.98), (j * 0.15, 0.98)],
                   tint=(0.9, 0.88, 0.84), mud=0.6)
    _splinter_crown(b, top_in, 2.33, rng, (0.08, 0.22), tall_every=4, tall_extra=0.24, shrink=0.62,
                    tint=(0.92, 0.88, 0.8), mud=0.2)
    _add_stub(b, (0.30, 0.05, 1.16), (-0.5, 0.85, 0.48), 0.55, 0.062, 0.038, rng)
    _add_stub(b, (0.60, 0.12, 1.78), (0.55, -0.75, 0.35), 0.46, 0.052, 0.032, rng)
    b.plank((0.78, 0.16, 2.28), (0.92, 0.22, 2.82), 0.075, 0.05, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.1, tint=(0.9, 0.86, 0.78), mud=0.15)
    _add_roots(b, rng, 4, 0.0, 0.30, (0.34, 0.56))


def build_tree_log_fallen_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.36
    b.mud_depth = 0.36
    sides = 8
    xs = [-2.05, -1.55, -1.0, -0.42, 0.18, 0.78, 1.32, 1.78, 2.04]
    radii = [0.25, 0.275, 0.27, 0.255, 0.245, 0.225, 0.205, 0.185, 0.165]
    rings: List[List[Vec3]] = []
    for i, (x, r) in enumerate(zip(xs, radii)):
        yc = 0.16 * math.sin(i * 0.85 + 0.3) - 0.05
        zc = r * 0.86 + 0.015
        rings.append(_ring_x((x, yc, zc), r, sides, phase=0.25, irregular=0.08, rng=rng))
    b.loft(rings, "bark", closed_ring=True, cap_start=True, cap_end=False, smooth=True,
           tint=(0.95, 0.93, 0.9), mud=1.05)
    # jagged broken end at +X
    end_ring = rings[-1]
    ey = sum(p[1] for p in end_ring) / sides
    ez = sum(p[2] for p in end_ring) / sides
    spikes: List[Vec3] = []
    for j, p in enumerate(end_ring):
        dx = rng.uniform(0.10, 0.38) + (0.18 if j % 3 == 0 else 0.0)
        spikes.append((p[0] + dx, ey + (p[1] - ey) * rng.uniform(0.70, 1.02), ez + (p[2] - ez) * rng.uniform(0.55, 0.9)))
    for j in range(sides):
        j2 = (j + 1) % sides
        pts = [end_ring[j], end_ring[j2], spikes[j2], spikes[j]]
        uvs = [(q[0] / 0.8 + 0.4, q[1] / 0.8 + 0.2) for q in pts]
        b.add_face(pts, "timber", uvs=uvs, smooth=False, tint=(0.92, 0.88, 0.8), mud=0.5)
    inner = [(p[0] + 0.03, ey + (p[1] - ey) * 0.35, ez + (p[2] - ez) * 0.35) for p in end_ring]
    b.add_face(inner, "timber", uvs=[(q[1] / 0.8 + 0.4, q[2] / 0.8 + 0.2) for q in inner], smooth=False,
               tint=(0.55, 0.5, 0.42), mud=0.2)
    # branch stubs on the upward face
    _add_stub(b, (0.55, -0.10, 0.46), (0.28, 0.42, 0.86), 0.55, 0.062, 0.036, rng)
    _add_stub(b, (-0.72, 0.02, 0.47), (-0.28, -0.55, 0.78), 0.48, 0.055, 0.032, rng)
    _add_stub(b, (1.42, -0.03, 0.36), (0.62, 0.22, 0.72), 0.42, 0.048, 0.028, rng)
    # snapped splinter at the -X root end
    b.plank((-2.0, 0.02, 0.20), (-2.34, 0.06, 0.46), 0.08, 0.06, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.1, tint=(0.88, 0.84, 0.76), mud=0.6)


def build_tree_branches_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.34
    b.mud_depth = 0.32
    for k in range(7):
        ang = rng.uniform(0.0, 2.0 * math.pi)
        length = rng.uniform(0.9, 1.7)
        sx, sy = math.cos(ang) * 0.25, math.sin(ang) * 0.2
        dx, dy = math.cos(ang + rng.uniform(-0.8, 0.8)), math.sin(ang + rng.uniform(-0.8, 0.8))
        px, py = -dy, dx
        r0 = rng.uniform(0.030, 0.044)
        pts: List[Vec3] = []
        for i in range(5):
            t = i / 4.0
            bend = math.sin(t * math.pi) * rng.uniform(-0.22, 0.22)
            x = sx + dx * length * t + px * bend
            y = sy + dy * length * t + py * bend
            z = 0.035 + max(0.0, 0.26 * math.sin(t * math.pi * 0.85) - 0.10 * t) + rng.uniform(-0.02, 0.02)
            if i == 0:
                z = 0.03
            pts.append((x, y, max(0.025, z)))
        b.tube(pts, r0, "bark", sides=5, caps=True, radius_end=0.012, grain_u=True,
               tint=jitter_tint(rng, 0.72, 0.92))
        if k % 2 == 0:
            # forked twig
            base = pts[2]
            pts2 = [base, vadd(base, (0.26 * dy + 0.1, -0.26 * dx, 0.14)),
                    vadd(base, (0.42 * dy + 0.05, -0.42 * dx - 0.08, 0.24))]
            b.tube(pts2, r0 * 0.6, "bark", sides=5, caps=True, radius_end=0.01, grain_u=True,
                   tint=jitter_tint(rng, 0.7, 0.88))


# --------------------------------------------------------------------------
# ruined farm masonry kit (brick + plaster, exposed brick courses)
# --------------------------------------------------------------------------

def brick_cell_uv(rng: random.Random) -> Tuple[float, float, float, float]:
    col = rng.randrange(8)
    row = rng.randrange(15)
    return (col / 8.0 + 0.016, row / 15.0 + 0.024, (col + 1) / 8.0 - 0.016, (row + 1) / 15.0 - 0.024)


def add_brick_unit(
    b: Builder, center: Vec3, basis: Optional[Basis] = None, rng: Optional[random.Random] = None,
    size: Tuple[float, float, float] = (0.23, 0.105, 0.072), tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
    mud: float = 1.0, jitter: float = 0.006, mat: str = "brick", uv_rect: Optional[Tuple[float, float, float, float]] = None,
) -> None:
    rng = rng or b.rng
    basis = basis or IDENTITY
    sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    local = []
    for p in hexa_local(sx, sy, sz):
        local.append((
            p[0] + rng.uniform(-jitter, jitter),
            p[1] + rng.uniform(-jitter, jitter),
            p[2] + rng.uniform(-jitter * 0.8, jitter * 0.8),
        ))
    b.add_hexa(local, center, basis, mat, uv_rect=uv_rect or brick_cell_uv(rng), tint=tint, mud=mud)


def _wall_basis(origin: Vec3, angle_rad: float) -> Tuple[Basis, Vec3]:
    return rot_z(angle_rad), origin


def _wall_hexa(
    b: Builder, basis: Basis, origin: Vec3, local: List[Vec3], mat: str, uvo: Tuple[float, float],
    tint: Tuple[float, float, float] = (1.0, 1.0, 1.0), mud: float = 1.0, skip: Iterable[str] = (),
    uv_scale: float = 1.0,
) -> None:
    b.add_hexa(local, origin, basis, mat, uvo=uvo, tint=tint, mud=mud, skip=skip, uv_scale=uv_scale)


def _box_local(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> List[Vec3]:
    return [
        (x0, y0, z0), (x1, y0, z0), (x0, y1, z0), (x1, y1, z0),
        (x0, y0, z1), (x1, y0, z1), (x0, y1, z1), (x1, y1, z1),
    ]


def build_brick_wall_run(
    b: Builder, basis: Basis, origin: Vec3, length: float, depth: float, top_profile: List[Tuple[float, float]],
    rng: random.Random, z_bottom: float = -0.06, opening: Optional[Tuple[float, float, float, float]] = None,
    uvo: Optional[Tuple[float, float]] = None, tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
    tooth_inset: float = 0.012,
) -> None:
    """Exposed brick wall built from course-aligned stepped teeth.

    top_profile: list of (x_end, top_height) running left to right from 0 to length.
    opening: (x0, x1, z0, z1) in wall-local coordinates.
    """
    if uvo is None:
        uvo = (rng.random(), rng.random())
    y0, y1 = -depth * 0.5, depth * 0.5
    x_prev = 0.0
    for x_end, top_h in top_profile:
        xa = max(0.0, x_prev - tooth_inset * 0.5)
        xb = min(length, x_end + tooth_inset * 0.5)
        x_prev = x_end
        if xb <= xa:
            continue
        top_h = max(BRICK_COURSE * 2, round(top_h / BRICK_COURSE) * BRICK_COURSE)
        # split around opening in X
        segments: List[Tuple[float, float, bool]] = []
        if opening is not None:
            ox0, ox1, oz0, oz1 = opening
            if xb <= ox0 or xa >= ox1:
                segments.append((xa, xb, False))
            else:
                if xa < ox0:
                    segments.append((xa, min(xb, ox0), False))
                ix0, ix1 = max(xa, ox0), min(xb, ox1)
                if ix1 > ix0:
                    segments.append((ix0, ix1, True))
                if xb > ox1:
                    segments.append((max(xa, ox1), xb, False))
        else:
            segments.append((xa, xb, False))
        for sx0, sx1, in_open in segments:
            if sx1 - sx0 < 0.02:
                continue
            dy0 = rng.uniform(-0.012, 0.012)
            dy1 = rng.uniform(-0.012, 0.012)
            jx0 = rng.uniform(-0.018, 0.018)
            jx1 = rng.uniform(-0.018, 0.018)
            if not in_open:
                tz = top_h + rng.uniform(-0.012, 0.012)
                local = [
                    (sx0, y0 + dy0, z_bottom), (sx1, y0 + dy1, z_bottom),
                    (sx0, y1 - dy0, z_bottom), (sx1, y1 - dy1, z_bottom),
                    (sx0 + jx0, y0 - 0.01 + dy0 * 0.5, tz), (sx1 + jx1, y0 - 0.01 + dy1 * 0.5, tz + rng.uniform(-0.01, 0.01)),
                    (sx0 + jx0, y1 + 0.01 - dy0 * 0.5, tz + rng.uniform(-0.01, 0.01)), (sx1 + jx1, y1 + 0.01 - dy1 * 0.5, tz),
                ]
                _wall_hexa(b, basis, origin, local, "brick", uvo, tint=tint, skip=("-z",))
            else:
                ox0, ox1, oz0, oz1 = opening  # type: ignore[misc]
                oz0c = max(BRICK_COURSE, round(oz0 / BRICK_COURSE) * BRICK_COURSE)
                oz1c = round(oz1 / BRICK_COURSE) * BRICK_COURSE
                if oz0c > z_bottom + 0.02:
                    local = _box_local(sx0, sx1, y0, y1, z_bottom, oz0c)
                    local[4] = (local[4][0] + jx0 * 0.3, y0 - 0.012, oz0c)
                    local[5] = (local[5][0] + jx1 * 0.3, y0 - 0.012, oz0c)
                    local[6] = (local[6][0] + jx0 * 0.3, y1 + 0.012, oz0c)
                    local[7] = (local[7][0] + jx1 * 0.3, y1 + 0.012, oz0c)
                    _wall_hexa(b, basis, origin, local, "brick", uvo, tint=tint, skip=("-z",))
                if top_h > oz1c + 0.02:
                    tz = top_h + rng.uniform(-0.01, 0.01)
                    local = _box_local(sx0, sx1, y0, y1, oz1c, tz)
                    local[0] = (local[0][0], y0 - 0.015, oz1c)
                    local[1] = (local[1][0], y0 - 0.015, oz1c)
                    local[2] = (local[2][0], y1 + 0.015, oz1c)
                    local[3] = (local[3][0], y1 + 0.015, oz1c)
                    _wall_hexa(b, basis, origin, local, "brick", uvo, tint=tint, skip=())


def _plaster_patch(
    b: Builder, basis: Basis, origin: Vec3, length_total: float, depth: float, face: str,
    x0: float, x1: float, z0: float, z1: float, cols: int, rows: int, mask: str,
    rng: random.Random, uvo: Tuple[float, float], tint: Tuple[float, float, float] = (1.0, 1.0, 1.0),
    thickness: float = 0.036,
) -> None:
    """Ragged plaster skin over brickwork; mask is a rows x cols string of '1'/'0' (top row first)."""
    if face == "front":
        ya, yb = -depth * 0.5 - thickness, -depth * 0.5 + 0.004
    else:
        ya, yb = depth * 0.5 - 0.004, depth * 0.5 + thickness
    cw = (x1 - x0) / cols
    ch = (z1 - z0) / rows
    for r in range(rows):
        for c in range(cols):
            idx = r * cols + c
            if idx >= len(mask) or mask[idx] != "1":
                continue
            cx0 = x0 + c * cw + rng.uniform(-0.02, 0.015)
            cx1 = x0 + (c + 1) * cw + rng.uniform(-0.015, 0.02)
            cz0 = z0 + (rows - 1 - r) * ch + rng.uniform(-0.02, 0.015)
            cz1 = z0 + (rows - r) * ch + rng.uniform(-0.015, 0.02)
            if r == rows - 1:
                cz0 = max(z0 - 0.04, cz0 - 0.02)
            if r == 0:
                cz1 = min(z1 + 0.03, cz1 + 0.015)
            if face == "front":
                yy0 = ya + rng.uniform(-0.01, 0.008)
                yy1 = yb
            else:
                yy0 = ya
                yy1 = yb + rng.uniform(-0.008, 0.01)
            local = _box_local(cx0, cx1, yy0, yy1, cz0, cz1)
            # chip the outer corners for a ragged plaster edge
            local[4] = (local[4][0] + rng.uniform(-0.02, 0.02), local[4][1], local[4][2] + rng.uniform(-0.015, 0.01))
            local[5] = (local[5][0] + rng.uniform(-0.02, 0.02), local[5][1], local[5][2] + rng.uniform(-0.015, 0.01))
            skip = ("-y",) if face == "front" else ("+y",)
            b.add_hexa(local, origin, basis, "plaster", uvo=uvo, tint=tint, mud=1.0, skip=skip)


def _wall_top_bricks(
    b: Builder, basis: Basis, origin: Vec3, rng: random.Random, spots: List[Tuple[float, float, float, float]],
    depth: float = 0.36,
) -> None:
    """Loose protruding bricks set on top of a wall; spots are (local_x, local_y, local_z, yaw)."""
    for (lx, ly, lz, yaw) in spots:
        sb = mat_mul(basis, euler_basis(rng.uniform(-0.1, 0.1), rng.uniform(-0.12, 0.12), yaw))
        c = transform_point((lx, ly, lz), origin, basis)
        add_brick_unit(b, c, sb, rng, tint=jitter_tint(rng, 0.72, 0.96), mud=0.9)


def build_ruin_wall_brick_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.78
    b.mud_depth = 0.8
    length, depth = 3.0, 0.36
    basis, origin = _wall_basis((-1.5, 0.0, 0.0), 0.0)
    uvo_wall = (0.13, 0.21)
    profile = [(0.36, 2.16), (0.72, 2.08), (1.04, 1.68), (1.44, 1.60), (1.74, 1.20),
               (2.04, 1.52), (2.38, 0.88), (2.68, 1.04), (3.0, 0.48)]
    build_brick_wall_run(b, basis, origin, length, depth, profile, rng, uvo=uvo_wall)
    # plaster remnants on the front (ragged hole exposing brick near the middle/top)
    _plaster_patch(b, basis, origin, length, depth, "front", 0.04, 1.86, 0.10, 1.86, 7, 7,
                   "1111100" "1111110" "1111111" "1110111" "1100111" "1110011" "1111010",
                   rng, (0.31, 0.62), tint=(0.95, 0.94, 0.9))
    # rubble-exposed plaster on the back side
    _plaster_patch(b, basis, origin, length, depth, "back", 0.10, 2.10, 0.12, 1.70, 7, 6,
                   "1111110" "1111011" "1110011" "1110111" "1111111" "0111110",
                   rng, (0.57, 0.38), tint=(0.86, 0.85, 0.82))
    _plaster_patch(b, basis, origin, length, depth, "back", 2.14, 2.94, 0.12, 0.86, 3, 3,
                   "110" "111" "101", rng, (0.57, 0.38), tint=(0.82, 0.81, 0.78))
    # loose/exposed bricks on broken steps
    spots = [
        (0.10, -depth * 0.5 + 0.05, 2.18, 0.05), (0.62, 0.02, 2.10, 0.30), (1.22, -0.04, 1.62, -0.15),
        (1.60, 0.06, 1.56, 0.42), (2.02, -depth * 0.5 + 0.04, 1.24, 0.1),
        (2.26, 0.03, 1.18, 0.55), (2.62, -0.03, 1.06, -0.2), (2.82, -depth * 0.5 + 0.05, 0.54, 0.25),
        (1.36, -depth * 0.5 - 0.05, 1.38, 0.18), (2.42, 0.08, 0.94, -0.4),
    ]
    _wall_top_bricks(b, basis, origin, rng, spots, depth)
    # fallen rubble at the foot of the wall
    for (lx, ly, lz, yaw) in [(0.55, -0.42, 0.075, 0.4), (1.15, -0.36, 0.06, 1.1), (2.62, -0.46, 0.08, 0.2),
                               (2.86, -0.30, 0.08, 1.4)]:
        sb = mat_mul(basis, euler_basis(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), yaw))
        add_brick_unit(b, transform_point((lx, ly, lz), origin, basis), sb, rng, tint=jitter_tint(rng, 0.65, 0.86), mud=1.2)
    for i, (lx, ly, lz, sz) in enumerate([(0.95, -0.42, 0.07, (0.34, 0.26, 0.2)), (2.42, -0.42, 0.08, (0.4, 0.3, 0.24)),
                                           (0.18, -0.4, 0.06, (0.28, 0.22, 0.17))]):
        b.rock(transform_point((lx, ly, lz), origin, basis), sz, "plaster", seed=i + 31, sides=5,
               tint=(0.88, 0.86, 0.82), mud=1.15)


def build_ruin_wall_corner_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.8
    b.mud_depth = 0.85
    depth = 0.36
    # wall A runs along X from the corner at (-1.8, 0.0) toward +X, with a broken window opening
    basis_a, origin_a = _wall_basis((-1.85, 0.18, 0.0), 0.0)
    prof_a = [(0.42, 2.24), (0.86, 2.16), (1.20, 1.92), (1.56, 1.84), (1.86, 1.44), (2.10, 1.12)]
    build_brick_wall_run(b, basis_a, origin_a, 2.10, depth, prof_a, rng, uvo=(0.23, 0.41),
                         opening=(0.62, 1.26, 0.82, 1.54))
    # plaster on front of wall A (leaving brick around the window and broken top)
    _plaster_patch(b, basis_a, origin_a, 2.10, depth, "front", 0.04, 0.60, 0.12, 1.96, 3, 6,
                   "110" "111" "111" "011" "111" "111", rng, (0.11, 0.72), tint=(0.92, 0.91, 0.87))
    _plaster_patch(b, basis_a, origin_a, 2.10, depth, "front", 1.28, 1.80, 0.12, 1.76, 3, 5,
                   "111" "110" "111" "011" "111", rng, (0.11, 0.72), tint=(0.88, 0.87, 0.83))
    _plaster_patch(b, basis_a, origin_a, 2.10, depth, "back", 0.10, 1.94, 0.12, 1.70, 5, 4,
                   "11110" "11111" "01111" "11101", rng, (0.44, 0.26), tint=(0.82, 0.81, 0.78))
    # window sill and lintel bricks, plus exposed bricks at broken steps
    spots_a = [
        (0.50, -0.13, 0.84, 0.05), (0.74, -0.14, 0.84, 0.1), (0.98, -0.13, 0.84, -0.06),
        (1.14, 0.04, 1.62, 0.35), (1.44, -0.10, 1.58, -0.12), (1.72, 0.02, 1.48, 0.22),
        (2.02, -0.08, 1.16, 0.3), (0.18, -0.12, 2.26, 0.15), (1.02, -0.16, 1.64, 0.2),
    ]
    _wall_top_bricks(b, basis_a, origin_a, rng, spots_a, depth)
    # wall B runs along local +Y of wall A => rotate +90 deg, from corner toward +Y (wall depth spans X)
    origin_b = transform_point((0.0, depth * 0.5 + 0.0, 0.0), origin_a, basis_a)
    basis_b = mat_mul(rot_z(math.pi * 0.5), basis_a)
    # local Y of wall B now maps to -X of wall A? align wall B so its local X runs along +Y world
    basis_b = mat_mul(basis_a, rot_z(math.pi * 0.5))
    prof_b = [(0.44, 2.24), (0.80, 2.08), (1.16, 1.76), (1.44, 1.28), (1.76, 0.80)]
    build_brick_wall_run(b, basis_b, origin_b, 1.76, depth, prof_b, rng, uvo=(0.37, 0.54))
    _plaster_patch(b, basis_b, origin_b, 1.76, depth, "front", 0.05, 1.38, 0.12, 1.78, 4, 5,
                   "1110" "1111" "1111" "0111" "1110", rng, (0.66, 0.19), tint=(0.9, 0.89, 0.85))
    _plaster_patch(b, basis_b, origin_b, 1.76, depth, "back", 0.12, 1.62, 0.12, 1.36, 4, 4,
                   "1111" "1110" "0111" "1111", rng, (0.79, 0.35), tint=(0.82, 0.81, 0.78))
    spots_b = [
        (0.22, -0.14, 2.26, 0.1), (0.62, 0.04, 2.12, -0.3), (1.02, -0.1, 1.80, 0.25),
        (1.34, 0.05, 1.32, 0.42), (1.62, -0.07, 0.84, -0.2),
    ]
    _wall_top_bricks(b, basis_b, origin_b, rng, spots_b, depth)
    # rubble at the foot (inside corner + outside)
    for (lx, ly, lz, yaw) in [(0.48, -0.44, 0.075, 0.5), (1.36, -0.40, 0.06, 1.2), (1.86, -0.2, 0.06, 0.3)]:
        sb = mat_mul(basis_a, euler_basis(0.1, 0.1, yaw))
        add_brick_unit(b, transform_point((lx, ly, lz), origin_a, basis_a), sb, rng,
                       tint=jitter_tint(rng, 0.66, 0.88), mud=1.2)
    for i, (lx, ly, lz, sz) in enumerate([(0.9, -0.46, 0.08, (0.38, 0.3, 0.23)), (1.44, -0.38, 0.06, (0.3, 0.24, 0.18))]):
        b.rock(transform_point((lx, ly, lz), origin_a, basis_a), sz, "plaster", seed=i + 71, sides=5,
               tint=(0.86, 0.85, 0.8), mud=1.15)


def build_ruin_wall_low_c(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.55
    b.mud_depth = 0.58
    length, depth = 2.4, 0.4
    basis, origin = _wall_basis((-1.2, 0.0, 0.0), 0.0)
    profile = [(0.40, 1.12), (0.72, 0.96), (1.06, 0.72), (1.38, 0.88), (1.76, 0.56), (2.04, 0.64), (2.40, 0.32)]
    build_brick_wall_run(b, basis, origin, length, depth, profile, rng, uvo=(0.61, 0.17))
    _plaster_patch(b, basis, origin, length, depth, "front", 0.06, 0.86, 0.12, 0.92, 4, 4,
                   "1110" "1111" "0111" "1110", rng, (0.22, 0.83), tint=(0.92, 0.9, 0.86))
    _plaster_patch(b, basis, origin, length, depth, "back", 1.12, 1.74, 0.12, 0.72, 3, 3,
                   "110" "111" "011", rng, (0.27, 0.49), tint=(0.84, 0.83, 0.79))
    _plaster_patch(b, basis, origin, length, depth, "front", 1.84, 2.34, 0.10, 0.54, 2, 2,
                   "11" "01", rng, (0.22, 0.83), tint=(0.86, 0.84, 0.8))
    spots = [
        (0.16, -0.12, 1.14, 0.12), (0.64, 0.04, 0.98, -0.25), (1.06, -0.08, 0.74, 0.3),
        (1.38, 0.1, 0.90, 0.4), (1.72, -0.12, 0.58, -0.18), (2.06, 0.0, 0.66, 0.22),
    ]
    _wall_top_bricks(b, basis, origin, rng, spots, depth)
    for (lx, ly, lz, yaw) in [(0.52, -0.46, 0.07, 0.6), (1.24, -0.44, 0.06, 1.3), (2.06, -0.42, 0.07, 0.2)]:
        sb = mat_mul(basis, euler_basis(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), yaw))
        add_brick_unit(b, transform_point((lx, ly, lz), origin, basis), sb, rng, tint=jitter_tint(rng, 0.66, 0.88), mud=1.2)
    b.rock(transform_point((1.66, -0.4, 0.07), origin, basis), (0.34, 0.26, 0.19), "plaster", seed=91, sides=5,
           tint=(0.86, 0.84, 0.8), mud=1.15)


def build_ruin_rubble_pile_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.34
    b.mud_depth = 0.36

    def mound(x: float, y: float) -> float:
        return 0.50 * max(0.0, 1.0 - (x / 1.15) ** 2 - (y / 0.72) ** 2) ** 0.85

    # tumbled bricks across the mound
    for k in range(16):
        ang = rng.uniform(0.0, 2.0 * math.pi)
        rr = math.sqrt(rng.random())
        x, y = math.cos(ang) * rr * 1.0, math.sin(ang) * rr * 0.58
        z = mound(x, y) + 0.055 + rng.uniform(0.0, 0.06)
        sb = euler_basis(rng.uniform(-0.6, 0.6), rng.uniform(-0.45, 0.45), rng.uniform(0.0, 3.14))
        add_brick_unit(b, (x, y, z), sb, rng, tint=jitter_tint(rng, 0.68, 0.94), mud=1.15)
    # plaster / mortar lumps
    lumps = [(-0.62, -0.18, 0.28), (0.42, 0.12, 0.31), (0.08, -0.28, 0.26), (-0.25, 0.26, 0.25),
             (0.86, -0.16, 0.24), (-0.95, 0.14, 0.22), (0.62, 0.3, 0.19)]
    for i, (x, y, sz) in enumerate(lumps):
        z = mound(x, y) * 0.7 + sz * 0.24
        b.rock((x, y, z), (sz * 1.25, sz, sz * 0.78), "plaster", seed=i + 51, sides=5,
               tint=jitter_tint(rng, 0.74, 0.94), mud=1.1)
    # broken timbers poking out of the heap
    b.plank((-0.86, 0.20, 0.10), (-0.24, 0.34, 0.44), 0.11, 0.04, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.25, tint=jitter_tint(rng, 0.58, 0.76), mud=0.9)
    b.plank((0.30, -0.30, 0.08), (0.92, -0.18, 0.22), 0.13, 0.045, "timber", up=(0.0, 1.0, 0.0),
            bend=0.03, taper_end=0.4, tint=jitter_tint(rng, 0.56, 0.74), mud=0.9)
    b.plank((-0.12, -0.10, 0.16), (0.16, 0.28, 0.58), 0.075, 0.05, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.12, tint=jitter_tint(rng, 0.6, 0.78), mud=0.8)
    # a few bricks spilling off the mound edges
    for (x, y, yaw) in [(-1.24, 0.18, 0.4), (1.28, -0.08, 1.0), (0.42, -0.72, 0.2), (-0.48, 0.7, 1.3)]:
        sb = euler_basis(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), yaw)
        add_brick_unit(b, (x, y, 0.05), sb, rng, tint=jitter_tint(rng, 0.64, 0.86), mud=1.25)


# --------------------------------------------------------------------------
# supply props: crates, barrel, period petrol tin, pillbox embrasure
# --------------------------------------------------------------------------

def _add_crate(
    b: Builder, length: float, depth: float, height: float, rng: random.Random, planks_front: int = 3,
    lid_planks: int = 3, bands: int = 2, detail: float = 1.0,
) -> None:
    hx, hy = length * 0.5, depth * 0.5
    t = 0.022
    # bottom boards (flip boards along X)
    nb = 2
    for i in range(nb):
        y = -hy + (i + 0.5) * (depth / nb)
        b.plank((-hx + 0.01, y, 0.014), (hx - 0.01, y + rng.uniform(-0.005, 0.005), 0.014),
                depth / nb - 0.012, 0.022, "timber", up=(0.0, 0.0, 1.0), skip_extra="no_bottom",
                tint=jitter_tint(rng, 0.62, 0.78))
    # front and back walls (horizontal boards)
    for face, y in (("front", -hy + t * 0.5), ("back", hy - t * 0.5)):
        for i in range(planks_front):
            zc = 0.022 + (i + 0.5) * ((height - 0.044) / planks_front)
            bh = (height - 0.044) / planks_front - 0.010
            xa, xb = -hx + rng.uniform(0.0, 0.008), hx - rng.uniform(0.0, 0.008)
            b.plank((xa, y, zc + rng.uniform(-0.004, 0.004)), (xb, y, zc + rng.uniform(-0.004, 0.004)),
                    bh, t, "timber", up=(0.0, -1.0 if face == "front" else 1.0, 0.0),
                    tint=jitter_tint(rng, 0.76, 0.95))
    # end walls (horizontal boards running along Y)
    for side in (-1.0, 1.0):
        x = side * (hx - t * 0.5)
        for i in range(planks_front):
            zc = 0.022 + (i + 0.5) * ((height - 0.044) / planks_front)
            bh = (height - 0.044) / planks_front - 0.010
            b.plank((x, -hy + 0.026, zc), (x, hy - 0.026, zc + rng.uniform(-0.005, 0.005)),
                    bh, t, "timber", up=(side, 0.0, 0.0), tint=jitter_tint(rng, 0.72, 0.92))
    # lid boards
    lid_z = height - 0.011
    for i in range(lid_planks):
        y = -hy + (i + 0.5) * (depth / lid_planks)
        b.plank((-hx + 0.004, y, lid_z), (hx - 0.004, y + rng.uniform(-0.004, 0.004), lid_z),
                depth / lid_planks - 0.008, 0.022, "timber", up=(0.0, 0.0, 1.0),
                tint=jitter_tint(rng, 0.78, 0.97))
    # cross battens on the lid
    batten_xs = [-hx + 0.085, hx - 0.085] if detail >= 1.0 else [-hx + 0.09, hx - 0.09]
    for bx in batten_xs:
        b.plank((bx, -hy + 0.01, height + 0.012), (bx, hy - 0.01, height + 0.012), 0.058, 0.024, "timber",
                up=(0.0, 0.0, 1.0), taper_end=0.94, tint=jitter_tint(rng, 0.68, 0.84))
    # rope handles on the ends
    for side in (-1.0, 1.0):
        x0 = side * (hx + 0.002)
        pts = [(x0, -0.075, height * 0.66), (x0 + side * 0.055, -0.04, height * 0.52),
               (x0 + side * 0.060, 0.03, height * 0.52), (x0, 0.075, height * 0.66)]
        b.tube(pts, 0.013, "burlap", sides=4, caps=True, tint=(0.64, 0.58, 0.46), mud=0.5)
        b.box((x0, -0.055, height * 0.67), (0.03, 0.028, 0.036), "steel", tint=(0.8, 0.78, 0.72))
        b.box((x0, 0.055, height * 0.67), (0.03, 0.028, 0.036), "steel", tint=(0.8, 0.78, 0.72))
    # steel bands wrapping the crate
    if bands:
        for k in range(bands):
            bx = (-hx + 0.19 + k * (length - 0.38) / max(bands - 1, 1)) if bands > 1 else 0.0
            # top strip
            b.box((bx, 0.0, height + 0.006), (0.036, depth + 0.014, 0.008), "steel", tint=(0.78, 0.76, 0.72), mud=0.4)
            # front and back vertical strips
            for side in (-1.0, 1.0):
                b.box((bx, side * (hy + 0.008), height * 0.5), (0.036, 0.007, height + 0.006), "steel",
                      tint=(0.76, 0.74, 0.7), mud=1.0)


def build_crate_ammo_a(b: Builder) -> None:
    b.mud_z = 0.26
    b.mud_depth = 0.28
    _add_crate(b, 0.66, 0.36, 0.31, b.rng, planks_front=3, lid_planks=3, bands=2)


def build_crate_grenade_b(b: Builder) -> None:
    b.mud_z = 0.28
    b.mud_depth = 0.3
    _add_crate(b, 0.84, 0.44, 0.33, b.rng, planks_front=4, lid_planks=4, bands=2)


def build_barrel_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.34
    b.mud_depth = 0.38
    sides = 14
    profile = [(-0.015, 0.272), (0.16, 0.300), (0.45, 0.335), (0.73, 0.302), (0.905, 0.276)]
    # stave shell: rings are CCW about +Z
    rings: List[List[Vec3]] = []
    phase = 0.1
    for z, r in profile:
        ring = []
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides + phase
            rr = r * (1.0 + rng.uniform(-0.012, 0.012))
            ring.append((math.cos(ang) * rr, math.sin(ang) * rr, z))
        rings.append(ring)
    # loft with per-ring uv scaled for vertical staves: u around (tile 1.0), v = z/0.9
    verts: List[Vec3] = []
    for ring in rings:
        verts.extend(ring)
    perim = [0.0]
    for j in range(sides + 1):
        a = rings[2][j % sides]
        b_ = rings[2][(j + 1) % sides]
        perim.append(perim[-1] + vlen(vsub(b_, a)))
    along = [0.0]
    for i in range(1, len(profile)):
        along.append(along[-1] + (profile[i][0] - profile[i - 1][0]))
    faces: List[Tuple[int, ...]] = []
    fuvs: List[List[Tuple[float, float]]] = []
    for i in range(len(profile) - 1):
        for j in range(sides):
            a = i * sides + j
            b_ = i * sides + (j + 1) % sides
            c = (i + 1) * sides + (j + 1) % sides
            d = (i + 1) * sides + j
            faces.append((a, b_, c, d))
            ua = perim[j] / 0.95 + 0.11
            ub = perim[j + 1] / 0.95 + 0.11
            va = along[i] / 0.95 + 0.23
            vb = along[i + 1] / 0.95 + 0.23
            fuvs.append([(ua, va), (ub, va), (ub, vb), (ua, vb)])
    # end caps
    faces.append(tuple(reversed(range(sides))))
    fuvs.append([(verts[k][0] + 0.5, verts[k][1] + 0.5) for k in reversed(range(sides))])
    top_base = (len(profile) - 1) * sides
    faces.append(tuple(top_base + j for j in range(sides)))
    fuvs.append([(verts[top_base + j][0] + 0.5, verts[top_base + j][1] + 0.5) for j in range(sides)])
    offset = len(b.verts)
    b.verts.extend(verts)
    b.use_mat("timber")
    for f, uvs in zip(faces, fuvs):
        pts = [b.verts[offset + k] for k in f]
        nrm = poly_normal(pts)
        b.faces.append(tuple(offset + k for k in f))
        b.face_mat.append("timber")
        b.face_uv.append(uvs)
        b.face_col.append([b.auto_color(p, nrm, tint=jitter_tint(rng, 0.72, 0.9), mud=1.0) for p in pts])
        b.face_smooth.append(True)
    # lid boards
    for x in (-0.145, 0.0, 0.145):
        b.plank((x, -0.225, 0.902), (x, 0.225, 0.902), 0.133, 0.026, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.98, tint=jitter_tint(rng, 0.7, 0.86))
    # iron hoops
    for hz, hr in ((0.125, 0.300), (0.315, 0.323), (0.60, 0.322), (0.80, 0.300)):
        hrings = []
        for zz in (hz - 0.023, hz + 0.023):
            ring = []
            for j in range(sides):
                ang = 2.0 * math.pi * j / sides + phase
                ring.append((math.cos(ang) * hr, math.sin(ang) * hr, zz))
            hrings.append(ring)
        b.loft(hrings, "steel", closed_ring=True, cap_start=False, cap_end=False, smooth=True,
               uv_scale=1.0, tint=jitter_tint(rng, 0.74, 0.9), mud=0.9)


def build_petrol_can_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.2
    b.mud_depth = 0.24
    oil_tint = (0.82, 0.9, 0.76)
    # lower body (roundedish rectangle, bottom face skipped)
    lower = _box_local(-0.15, 0.15, -0.08, 0.08, 0.0, 0.30)
    b.add_hexa(lower, (0, 0, 0), None, "steel", skip=("-z",), tint=oil_tint, mud=1.0, uvo=(0.2, 0.4))
    # chamfered shoulder
    shoulder = [
        (-0.15, -0.08, 0.30), (0.15, -0.08, 0.30), (-0.15, 0.08, 0.30), (0.15, 0.08, 0.30),
        (-0.105, -0.062, 0.38), (0.105, -0.062, 0.38), (-0.105, 0.062, 0.38), (0.105, 0.062, 0.38),
    ]
    b.add_hexa(shoulder, (0, 0, 0), None, "steel", skip=("-z",), tint=tuple(c * 0.94 for c in oil_tint), mud=0.8,
               uvo=(0.2, 0.4))
    # top plate
    b.box((0.0, 0.0, 0.386), (0.21, 0.124, 0.012), "steel", tint=tuple(c * 0.92 for c in oil_tint), mud=0.5)
    # embossed horizontal ribs on both wide faces
    for side in (-1.0, 1.0):
        for z in (0.11, 0.21):
            b.box((0.0, side * 0.083, z), (0.25, 0.012, 0.022), "steel", skip=(), tint=tuple(c * 0.9 for c in oil_tint), mud=0.9)
        # vertical seam bead on the narrow faces
        b.box((side * 0.154, 0.0, 0.155), (0.012, 0.11, 0.27), "steel", tint=tuple(c * 0.82 for c in oil_tint), mud=0.9)
    # fill cap + small spout cap
    b.cylinder((0.066, 0.0, 0.392), (0.066, 0.0, 0.428), 0.028, 0.026, "steel", sides=6, tint=(0.78, 0.76, 0.7), mud=0.3)
    b.cylinder((-0.062, 0.0, 0.392), (-0.062, 0.0, 0.418), 0.021, 0.019, "steel", sides=6, tint=(0.78, 0.76, 0.7), mud=0.3)
    # strap handle across the top
    b.tube([(-0.085, 0.0, 0.388), (-0.05, 0.0, 0.455), (0.02, 0.0, 0.46), (0.05, 0.0, 0.39)], 0.011,
           "steel", sides=4, caps=True, tint=(0.8, 0.78, 0.72), mud=0.2)


def build_pillbox_embrasure_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.62
    b.mud_depth = 0.62
    depth = 0.9
    hy = depth * 0.5
    uvo = (0.17, 0.29)
    c_tint = (0.96, 0.95, 0.92)
    # plinth base
    plinth = [
        (-1.42, -hy - 0.06, -0.05), (1.42, -hy - 0.06, -0.05), (-1.42, hy + 0.06, -0.05), (1.42, hy + 0.06, -0.05),
        (-1.38, -hy - 0.02, 0.20), (1.38, -hy - 0.02, 0.20), (-1.38, hy + 0.02, 0.20), (1.38, hy + 0.02, 0.20),
    ]
    b.add_hexa(plinth, (0, 0, 0), None, "concrete", skip=("-z",), uv_scale=1.0, uvo=uvo, tint=(0.86, 0.85, 0.82), mud=1.25)
    # main wall blocks around the embrasure (outer opening x +-0.50, z 1.08..1.40)
    blocks = [
        ("left", -1.36, -0.50, -hy, hy, 0.16, 1.92, True),
        ("right", 0.50, 1.36, -hy, hy, 0.16, 1.92, False),
        ("sill", -0.50, 0.50, -hy, hy, 0.16, 1.08, False),
        ("head", -0.50, 0.50, -hy, hy, 1.40, 1.92, False),
    ]
    for name, x0, x1, y0, y1, z0, z1, chip in blocks:
        local = _box_local(x0, x1, y0, y1, z0, z1)
        if chip:
            # spalled top-front-left corner and a chipped lower front edge
            local[4] = (x0 + 0.20, y0 + 0.10, z1 - 0.02)
            local[6] = (x0 + 0.05, y1, z1 - 0.14)
            local[7] = (x1, y1 - 0.04, z1 - 0.02)
            local[0] = (x0 + 0.06, y0 + 0.06, z0)
            local[2] = (x0 + 0.02, y1 - 0.05, z0)
        b.add_hexa(local, (0, 0, 0), None, "concrete", skip=("-z",) if z0 < 0.2 else (),
                   uv_scale=1.0, uvo=uvo, tint=c_tint, mud=1.0 if z0 > 0.2 else 1.15)
    # sloped roof cap / overhang with chamfered front
    roof = [
        (-1.42, -hy - 0.02, 1.92), (1.42, -hy - 0.02, 1.92), (-1.42, hy + 0.02, 1.92), (1.42, hy + 0.02, 1.92),
        (-1.38, -hy + 0.16, 2.04), (1.38, -hy + 0.16, 2.04), (-1.38, hy + 0.02, 2.02), (1.38, hy + 0.02, 2.02),
    ]
    b.add_hexa(roof, (0, 0, 0), None, "concrete", uv_scale=1.0, uvo=(0.17, 0.29), tint=(0.9, 0.89, 0.86), mud=0.4)
    # embrasure splay faces (double-sided quads): outer rect -> inner rect
    ox, oz0, oz1 = 0.50, 1.08, 1.40
    ix, iz0, iz1 = 0.285, 1.14, 1.36
    quads = [
        ([(-ox, -hy, oz0), (-ox, -hy, oz1), (-ix, hy, iz1), (-ix, hy, iz0)]),
        ([(ox, -hy, oz1), (ox, -hy, oz0), (ix, hy, iz0), (ix, hy, iz1)]),
        ([(-ox, -hy, oz1), (ox, -hy, oz1), (ix, hy, iz1), (-ix, hy, iz1)]),
        ([(ox, -hy, oz0), (-ox, -hy, oz0), (-ix, hy, iz0), (ix, hy, iz0)]),
    ]
    for q in quads:
        b.add_face(q, "concrete", uvs=[(p[0] / 1.5 + 0.3, (p[1] + p[2]) / 1.5 + 0.2) for p in q],
                   tint=(0.72, 0.71, 0.68), mud=0.5)
        b.add_face(list(reversed(q)), "concrete", uvs=[(p[0] / 1.5 + 0.3, (p[1] + p[2]) / 1.5 + 0.2) for p in reversed(q)],
                   tint=(0.66, 0.65, 0.62), mud=0.5)
    # dark inner recess beyond the embrasure (firing chamber darkness)
    b.add_face([(-ix, hy - 0.004, iz0), (ix, hy - 0.004, iz0), (ix, hy - 0.004, iz1), (-ix, hy - 0.004, iz1)],
               "concrete", uvs=[(0, 0), (0.4, 0), (0.4, 0.2), (0, 0.2)], colors=[(0.012, 0.012, 0.012)] * 4)
    # bent rebar poking from the spalled corner and lower front edge
    rebar_paths = [
        [(-1.16, -0.36, 1.94), (-1.02, -0.47, 2.02), (-0.90, -0.50, 1.94), (-0.86, -0.52, 1.84)],
        [(-1.20, -0.34, 1.83), (-1.04, -0.44, 1.88), (-0.94, -0.45, 1.80)],
        [(-1.34, -hy - 0.005, 0.86), (-1.31, -hy - 0.09, 0.80), (-1.28, -hy - 0.11, 0.68)],
        [(0.62, -hy - 0.006, 1.24), (0.66, -hy - 0.07, 1.30), (0.74, -hy - 0.08, 1.30)],
    ]
    for path in rebar_paths:
        b.tube(path, 0.013, "steel", sides=4, caps=True, tint=(0.78, 0.72, 0.64), mud=0.5)
    # concrete spall chunks and rubble at the foot
    chunks = [(1.18, -hy - 0.03, 1.70, 0.42, 0.16, 0.34, 2), (-0.2, -hy - 0.02, 0.50, 0.5, 0.14, 0.32, 5),
              (0.98, -hy - 0.36, 0.13, 0.46, 0.34, 0.26, 8), (-0.92, -hy - 0.32, 0.11, 0.34, 0.28, 0.2, 12),
              (0.28, -hy - 0.42, 0.09, 0.3, 0.22, 0.17, 15)]
    for x, y, z, sx, sy, sz, sd in chunks:
        b.rock((x, y, z), (sx, sy, sz), "concrete", seed=sd, sides=5, tint=jitter_tint(rng, 0.76, 0.92), mud=1.1)


# ==========================================================================
# module registry
# ==========================================================================

def col_box(sx: float, sy: float, sz: float, cx: float = 0.0, cy: Optional[float] = None, cz: float = 0.0,
            note: str = "") -> Dict:
    out = {"shape": "box", "size": [sx, sy, sz], "center": [cx, sy * 0.5 if cy is None else cy, cz]}
    if note:
        out["note"] = note
    return out


def col_cyl(radius: float, height: float, cx: float = 0.0, cy: Optional[float] = None, cz: float = 0.0,
            note: str = "") -> Dict:
    out = {"shape": "cylinder", "radius": radius, "height": height,
           "center": [cx, height * 0.5 if cy is None else cy, cz]}
    if note:
        out["note"] = note
    return out


BUDGET_LIMITS = {
    "revetment_panel": 400,
    "sandbag_cluster": 180,
    "duckboard": 140,
    "repeated_module": 1500,
    "unique_ruin_piece": 5000,
}

MODULE_SPECS: List[Dict] = [
    # ---- revetment panels ----
    {
        "id": "revet_timber_4m", "category": "revetment", "builder": build_revet_timber_4m,
        "budget": "revetment_panel",
        "description": "4 m weathered timber revetment panel: five leaning posts, four lapped board courses with sagging/missing top boards, waling batten, leaning stakes and foot wedges.",
        "colliders": [col_box(4.05, 1.70, 0.34, cx=0.0, cz=0.02)], "collision_note": "single box blocking wall",
    },
    {
        "id": "revet_timber_6m_sag", "category": "revetment", "builder": build_revet_timber_6m_sag,
        "budget": "revetment_panel",
        "description": "6 m timber revetment with six posts, bent/sagging top boards over the middle-right bay, rear braces and a mud-stained base.",
        "colliders": [col_box(6.05, 1.70, 0.42, cx=0.0, cz=0.0)], "collision_note": "single box blocking wall",
    },
    {
        "id": "revet_corrugated_4m", "category": "revetment", "builder": build_revet_corrugated_4m,
        "budget": "revetment_panel",
        "description": "4 m oxidized corrugated-iron revetment: four lapped wavy sheets (8 ridges/m geometry) nailed to five timber posts with top batten and diagonal brace.",
        "colliders": [col_box(4.05, 1.72, 0.30, cx=0.0, cz=0.02)], "collision_note": "single box blocking wall",
    },
    {
        "id": "revet_corrugated_broken_4m", "category": "revetment", "builder": build_revet_corrugated_broken_4m,
        "budget": "revetment_panel",
        "description": "4 m damaged corrugated revetment: torn sheet corners, peeled sheet leaning outward, kicked post and exposed timber frame.",
        "colliders": [col_box(4.05, 1.60, 0.42, cx=0.0, cz=0.05)], "collision_note": "single box blocking wall (peeled sheet included)",
    },
    {
        "id": "revet_hurdle_4m", "category": "revetment", "builder": build_revet_hurdle_4m,
        "budget": "revetment_panel",
        "description": "4 m woven hurdle/wattle revetment: five round timber stakes, eight rows of woven bark rods, rear braces and foot wedges.",
        "colliders": [col_box(4.05, 1.62, 0.28, cx=0.0, cz=0.02)], "collision_note": "single box blocking wall",
    },
    # ---- sandbags ----
    {
        "id": "sandbag_single_a", "category": "sandbags", "builder": build_sandbag_single_a,
        "budget": "sandbag_cluster",
        "description": "Single slumped hessian sandbag (six-sided pillow loft, pinched tied ends, sag and bow), 0.62 x 0.34 x 0.20 m.",
        "colliders": [col_box(0.60, 0.19, 0.34, cx=0.0, cz=0.0)], "collision_note": "one box; scatter or low detail",
    },
    {
        "id": "sandbag_cluster_parapet_a", "category": "sandbags", "builder": build_sandbag_cluster_parapet_a,
        "budget": "sandbag_cluster",
        "description": "Three-bag parapet cluster: two bottom bags end to end plus one cap bag, irregular yaw/slump, 1.15 m module width.",
        "colliders": [col_box(1.12, 0.34, 0.36, cx=0.0, cz=0.0)], "collision_note": "one box covering the 3-bag course",
    },
    {
        "id": "sandbag_cluster_parapet_b", "category": "sandbags", "builder": build_sandbag_cluster_parapet_b,
        "budget": "sandbag_cluster",
        "description": "Staggered three-bag cluster with leaning, torn-open cap bag (open mouth, dark interior, drooping canvas flap).",
        "colliders": [col_box(1.12, 0.32, 0.38, cx=0.0, cz=0.0)], "collision_note": "one box covering the 3-bag course",
    },
    {
        "id": "sandbag_cluster_low_a", "category": "sandbags", "builder": build_sandbag_cluster_low_a,
        "budget": "sandbag_cluster",
        "description": "Two-bag low course cluster (slightly deflated bags) for parados or exposed wall tops, 1.15 m module width.",
        "colliders": [col_box(1.12, 0.19, 0.35, cx=0.0, cz=0.0)], "collision_note": "one box covering the 2-bag course",
    },
    {
        "id": "sandbag_parapet_4m", "category": "sandbags", "builder": build_sandbag_parapet_4m,
        "budget": "repeated_module",
        "description": "4 m three-course sandbag parapet run (19 bags): mud-dark bottom course, staggered middle course, top course with a collapsed gap, torn bag and fallen bag.",
        "colliders": [col_box(4.0, 0.52, 0.46, cx=0.0, cz=0.0)], "collision_note": "one box; gap at +X is cosmetic only",
    },
    {
        "id": "sandbag_parados_3m", "category": "sandbags", "builder": build_sandbag_parados_3m,
        "budget": "repeated_module",
        "description": "3 m two-course parados wall with a partial collapsed third course at the left end and a deflated torn end bag.",
        "colliders": [col_box(3.0, 0.44, 0.46, cx=0.0, cz=0.0)], "collision_note": "one box; lower parados profile",
    },
    {
        "id": "sandbag_pile_a", "category": "sandbags", "builder": build_sandbag_pile_a,
        "budget": "repeated_module",
        "description": "Supply heap of ten mixed-orientation sandbags with one torn-top bag and one bag propped against the pile.",
        "colliders": [col_box(2.1, 0.50, 1.05, cx=0.15, cz=0.05)], "collision_note": "one coarse box",
    },
    # ---- duckboards ----
    {
        "id": "duckboard_2p4_a", "category": "duckboards", "builder": build_duckboard_2p4_a,
        "budget": "duckboard",
        "description": "2.4 x 0.9 m duckboard, ten uneven timber slats on two runners, wet/mud vertex staining.",
        "colliders": [col_box(2.4, 0.09, 0.90, cx=0.0, cz=0.0)], "collision_note": "one thin walkable box",
    },
    {
        "id": "duckboard_2p4_b_broken", "category": "duckboards", "builder": build_duckboard_2p4_b_broken,
        "budget": "duckboard",
        "description": "2.4 m broken duckboard: missing slats, one snapped slat kicked out of line, splintered slat stub on a runner.",
        "colliders": [col_box(2.4, 0.09, 0.90, cx=0.0, cz=0.0)], "collision_note": "one thin walkable box",
    },
    {
        "id": "duckboard_2p4_c_sunk", "category": "duckboards", "builder": build_duckboard_2p4_c_sunk,
        "budget": "duckboard",
        "description": "2.4 m mud-sunk, tilted duckboard variant with rolled and depressed slats.",
        "colliders": [col_box(2.4, 0.10, 0.90, cx=0.0, cz=0.0)], "collision_note": "one thin walkable box",
    },
    {
        "id": "duckboard_stack_a", "category": "duckboards", "builder": build_duckboard_stack_a,
        "budget": "repeated_module",
        "description": "Askew stack of five duckboard layers (simplified six-slat boards) for supply dumps and trench revetment stores.",
        "colliders": [col_box(2.35, 0.52, 0.95, cx=0.0, cz=0.0)], "collision_note": "one box",
    },
    # ---- trench fixtures ----
    {
        "id": "firestep_boards_3m", "category": "trench_fixtures", "builder": build_firestep_boards_3m,
        "budget": "repeated_module",
        "description": "3 m timber fire-step: four riser stakes, two rows of front retaining boards, four tread boards (one split/repaired) on cross battens and a rear skirt board. Front faces +Z in Godot.",
        "colliders": [col_box(3.0, 0.34, 0.54, cx=0.0, cy=0.17, cz=0.0)], "collision_note": "one 0.34 m step box as traversal hint",
    },
    {
        "id": "trench_ladder_2p4m", "category": "trench_fixtures", "builder": build_trench_ladder_2p4m,
        "budget": "repeated_module",
        "description": "2.45 m timber trench ladder: two side rails, nine rungs with lashing blocks, mud-dark feet.",
        "colliders": [col_box(0.50, 2.45, 0.12, cx=0.0, cz=0.0)], "collision_note": "thin vertical box; ladder traversal volumes belong to gameplay",
    },
    {
        "id": "dugout_entrance_a", "category": "trench_fixtures", "builder": build_dugout_entrance_a,
        "budget": "repeated_module",
        "description": "Dugout entrance: heavy timber frame and wing boards, pitched double-slope corrugated awning with ridge/purlins, dark recessed throat, double-sided burlap flap drawn aside, threshold/steps and two flanking sandbags.",
        "colliders": [
            col_box(0.36, 2.02, 1.9, cx=-0.86, cy=1.01, cz=0.02, note="left flank"),
            col_box(0.36, 2.02, 1.9, cx=0.86, cy=1.01, cz=0.02, note="right flank"),
            col_box(2.1, 0.30, 1.9, cx=0.0, cy=1.98, cz=0.02, note="lintel and awning"),
        ],
        "collision_note": "flank + lintel boxes leave the central doorway (x -0.6..0.6, y 0..1.8) open; +Z is the entrance",
    },
    # ---- wire ----
    {
        "id": "wire_picket_screw", "category": "wire", "builder": build_wire_picket_screw,
        "budget": "repeated_module",
        "description": "Single leaning screw picket with two wire eyes (pure geometry, 5-sided shaft).",
        "colliders": [col_cyl(0.05, 1.28, cx=0.0, cz=0.0)], "collision_note": "thin cylinder; wire strands usually block before pickets",
    },
    {
        "id": "wire_belt_straight_4m", "category": "wire", "builder": build_wire_belt_straight_4m,
        "budget": "repeated_module",
        "description": "4 m straight wire belt: two screw pickets, one 4.5-turn concertina coil (3-sided tube helix), three sagging strands and barbs. No alpha cards; resolution-independent, 1 material.",
        "colliders": [col_box(4.0, 1.15, 0.78, cx=0.0, cz=0.0)], "collision_note": "blocking box; strand-level collision omitted",
    },
    {
        "id": "wire_belt_concertina_4m", "category": "wire", "builder": build_wire_belt_concertina_4m,
        "budget": "repeated_module",
        "description": "4 m double-coil concertina belt: six pickets, two interleaved helix coils, two strands and barbs.",
        "colliders": [col_box(4.0, 1.25, 0.96, cx=0.0, cz=0.0)], "collision_note": "blocking box; strand-level collision omitted",
    },
    {
        "id": "wire_belt_broken_4m", "category": "wire", "builder": build_wire_belt_broken_4m,
        "budget": "repeated_module",
        "description": "4 m cut/collapsed wire belt: flattened main coil, kicked picket, snapped strand, tangle and low mini-coil forming a traversable gap on the -Z side of the right half.",
        "colliders": [col_box(2.1, 1.05, 0.9, cx=-0.92, cy=0.52, cz=0.0, note="intact left half")],
        "collision_note": "intact left half only; right half is the gameplay wire gap",
    },
    # ---- crater rim debris ----
    {
        "id": "crater_rim_debris_a", "category": "crater_debris", "builder": build_crater_rim_debris_a,
        "budget": "repeated_module",
        "description": "Shell-crater lip debris ring (inner radius kept clear for the terrain depression): eight broken/tapered planks, leaning roof beam, six mud clods, rusted Brodie helmet and two twisted steel strips.",
        "colliders": [], "collision_note": "decorative; rim/depression collision is owned by the terrain heightfield",
    },
    {
        "id": "crater_rim_debris_b", "category": "crater_debris", "builder": build_crater_rim_debris_b,
        "budget": "repeated_module",
        "description": "Crater lip kit debris: two deflated/torn sandbags plus a third flat bag, dented canteen with strap, three twisted corrugated scraps and a dented mess tin.",
        "colliders": [], "collision_note": "decorative; rim/depression collision is owned by the terrain heightfield",
    },
    {
        "id": "crater_rim_rubble_a", "category": "crater_debris", "builder": build_crater_rim_rubble_a,
        "budget": "repeated_module",
        "description": "Crater lip masonry debris ring: ten tumbled bricks, six plaster lumps, two broken wall lumps and three splintered timber ends.",
        "colliders": [], "collision_note": "decorative; rim/depression collision is owned by the terrain heightfield",
    },
    # ---- shattered orchard trees ----
    {
        "id": "tree_stump_a", "category": "trees", "builder": build_tree_stump_a,
        "budget": "unique_ruin_piece",
        "description": "Shattered orchard tree stump, 0.9 m: flared roots, jagged splinter crown with recessed heart, two attached splinters, bark + pale timber materials.",
        "colliders": [col_cyl(0.34, 0.72, cx=0.0, cz=0.0)], "collision_note": "one cylinder",
    },
    {
        "id": "tree_trunk_shattered_a", "category": "trees", "builder": build_tree_trunk_shattered_a,
        "budget": "unique_ruin_piece",
        "description": "Standing shattered orchard trunk, 3.7 m incl. splinter crown: bent tapering trunk, root flares, three broken branch stubs and hanging splinters.",
        "colliders": [col_cyl(0.33, 2.6, cx=0.06, cz=0.0, note="lower trunk"), col_box(0.7, 0.8, 0.7, cx=0.1, cy=3.0, cz=0.0, note="splinter crown")],
        "collision_note": "trunk cylinder + crown box (2 primitives)",
    },
    {
        "id": "tree_trunk_leaning_b", "category": "trees", "builder": build_tree_trunk_leaning_b,
        "budget": "unique_ruin_piece",
        "description": "Leaning shattered trunk, 2.8 m, leaning ~18 deg toward +X: broken branch stubs, splinter crown, attached splinter, four root flares.",
        "colliders": [col_cyl(0.32, 2.1, cx=0.34, cz=-0.08, note="leaning trunk approximation")],
        "collision_note": "one cylinder centred on the leaning trunk",
    },
    {
        "id": "tree_log_fallen_a", "category": "trees", "builder": build_tree_log_fallen_a,
        "budget": "unique_ruin_piece",
        "description": "Fallen shattered log, 4.4 m along X: curved tapering trunk with jagged splintered end, pale inner break, three broken branch stubs.",
        "colliders": [col_box(4.4, 0.5, 0.66, cx=0.05, cz=0.06)], "collision_note": "one coarse box",
    },
    {
        "id": "tree_branches_a", "category": "trees", "builder": build_tree_branches_a,
        "budget": "repeated_module",
        "description": "Tangle of seven fallen orchard branches with fork twigs and broken ends, ~2.9 m footprint.",
        "colliders": [], "collision_note": "low decorative scatter; no collider",
    },
    # ---- ruins ----
    {
        "id": "ruin_wall_brick_a", "category": "ruins", "builder": build_ruin_wall_brick_a,
        "budget": "unique_ruin_piece",
        "description": "Broken farmhouse brick wall fragment, 3.0 m long x 2.2 m high x 0.36 m thick: course-aligned stepped brick teeth, ragged plaster remnants front/back exposing brick, loose protruding bricks and foot rubble.",
        "colliders": [col_box(3.0, 1.65, 0.44, cx=0.0, cy=0.82, cz=0.0)], "collision_note": "one box; broken lower right end is below the box top and still blocked",
    },
    {
        "id": "ruin_wall_corner_b", "category": "ruins", "builder": build_ruin_wall_corner_b,
        "budget": "unique_ruin_piece",
        "description": "L-shaped ruined farmhouse corner: 2.1 m brick wall with broken window opening plus 1.76 m return wall, plaster remnants, loose bricks and rubble.",
        "colliders": [
            col_box(2.1, 1.85, 0.42, cx=-0.80, cy=0.92, cz=-0.18, note="wall A along X"),
            col_box(0.42, 1.85, 1.76, cx=-1.85, cy=0.92, cz=-1.24, note="wall B along -Z"),
        ],
        "collision_note": "two boxes (wall A, wall B); window opening has no separate collider",
    },
    {
        "id": "ruin_wall_low_c", "category": "ruins", "builder": build_ruin_wall_low_c,
        "budget": "unique_ruin_piece",
        "description": "Low collapsed brick wall fragment, 2.4 m long x 1.1 m max height: stepped broken top, worn plaster patches, exposed bricks and foot rubble (waist-high cover).",
        "colliders": [col_box(2.4, 0.75, 0.46, cx=0.0, cy=0.37, cz=0.0)], "collision_note": "one low cover box",
    },
    {
        "id": "ruin_rubble_pile_a", "category": "ruins", "builder": build_ruin_rubble_pile_a,
        "budget": "repeated_module",
        "description": "Farmhouse rubble heap, ~2.6 x 1.5 x 0.6 m: sixteen tumbled bricks, plaster/mortar lumps and protruding broken timbers.",
        "colliders": [col_box(2.3, 0.42, 1.35, cx=0.0, cy=0.21, cz=0.0)], "collision_note": "one low box; walkable as low debris",
    },
    # ---- supplies ----
    {
        "id": "crate_ammo_a", "category": "supplies", "builder": build_crate_ammo_a,
        "budget": "repeated_module",
        "description": "Small-arms ammunition crate, 0.66 x 0.36 x 0.31 m: planked box, lid battens, rope handles on iron eyes and two steel wrapping bands.",
        "colliders": [col_box(0.66, 0.34, 0.36, cx=0.0, cz=0.0)], "collision_note": "one box",
    },
    {
        "id": "crate_grenade_b", "category": "supplies", "builder": build_crate_grenade_b,
        "budget": "repeated_module",
        "description": "Long grenade/ordnance crate, 0.84 x 0.44 x 0.33 m: planked box, lid battens, rope handles, steel bands.",
        "colliders": [col_box(0.84, 0.36, 0.44, cx=0.0, cz=0.0)], "collision_note": "one box",
    },
    {
        "id": "barrel_a", "category": "supplies", "builder": build_barrel_a,
        "budget": "repeated_module",
        "description": "Coopered timber barrel, 0.67 m dia x 0.92 m: bulged 14-sided stave shell, plank lid, four iron hoops.",
        "colliders": [col_cyl(0.335, 0.90, cx=0.0, cz=0.0)], "collision_note": "one cylinder",
    },
    {
        "id": "petrol_can_a", "category": "supplies", "builder": build_petrol_can_a,
        "budget": "repeated_module",
        "description": "Period two-gallon petrol/oil tin, 0.30 x 0.16 x 0.46 m: chamfered shoulder, embossed side ribs, fill cap, spout cap and strap handle; olive-drab parkerized tint.",
        "colliders": [col_box(0.31, 0.42, 0.17, cx=0.0, cz=0.0)], "collision_note": "one box",
    },
    # ---- fortification ----
    {
        "id": "pillbox_embrasure_a", "category": "fortification", "builder": build_pillbox_embrasure_a,
        "budget": "repeated_module",
        "description": "Reinforced-concrete pillbox wall section with splayed MG embrasure, 2.84 m wide x 2.04 m high x 0.9 m deep: chipped corners, formwork plinth, bent rebar stubs and concrete rubble; firing side faces +Z.",
        "colliders": [col_box(2.76, 1.95, 1.0, cx=0.0, cy=0.98, cz=0.0)], "collision_note": "one solid box; firing slit is visual/cover cue only",
    },
]


# ==========================================================================
# manifest / provenance / main
# ==========================================================================

def _sha256_file(path: Path) -> str:
    import hashlib
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def write_provenance(out_dir: Path, manifest: Dict) -> None:
    lines: List[str] = []
    lines.append("# Trench Kit Provenance")
    lines.append("")
    lines.append("Generated by `tools/ww1_art/build_trench_kit.py` on " + manifest["generated"] + ".")
    lines.append("")
    lines.append("## Geometry and UVs")
    lines.append("")
    lines.append("- All meshes, UV layouts and vertex colours (`COLOR_0`) are original in-repo work generated procedurally by the scripted Blender 4.2.9 LTS pipeline; no third-party 3D models are used.")
    lines.append("- GLB files contain geometry, normals, tangents, UV1 and vertex colours only. Textures are shared externally by material name from `textures/` and are bound at runtime from `manifest.json`.")
    lines.append("- Blender 4.2.9 LTS and Godot 4.8 are development tools only (GPL / MIT); neither is a runtime dependency of the game.")
    lines.append("")
    lines.append("## CC0 texture sources (Poly Haven)")
    lines.append("")
    lines.append("| Material | Poly Haven asset | Authors | License | Source URL |")
    lines.append("|---|---|---|---|---|")
    for name, m in manifest["materials"].items():
        lines.append(
            f"| `{name}` | {m['name']} (`{m['source_id']}`) | {', '.join(m['authors'])} | {m['license']} | {m['source_url']} |"
        )
    lines.append("")
    lines.append("All source assets are CC0-1.0 from Poly Haven (https://polyhaven.com/license). Attribution is not required; authors are credited above.")
    lines.append("")
    lines.append("### Source files, hashes and processing")
    lines.append("")
    for name, m in manifest["materials"].items():
        lines.append(f"#### `{name}` - {m['label']}")
        lines.append("")
        lines.append(f"- Source page: {m['source_url']} (downloaded {m['downloaded']}; raw 1K JPGs kept outside the repo in the local cache).")
        lines.append(f"- UV tile size: {m['tile_m']} m; double-sided: {str(m['double_sided']).lower()}.")
        for role, f in m["source_files"].items():
            lines.append(f"- Source `{role}`: {f['url']} (sha256 `{f['sha256']}`, {f['bytes']} bytes).")
        out = m["outputs"]
        lines.append(f"- Graded albedo: `{out['albedo']['file']}` (sha256 `{out['albedo']['sha256']}`, {out['albedo']['bytes']} bytes).")
        lines.append(f"- OpenGL normal: `{out['normal']['file']}` (sha256 `{out['normal']['sha256']}`, {out['normal']['bytes']} bytes).")
        lines.append(f"- ORM (AO/Roughness/Metallic): `{out['orm']['file']}` (sha256 `{out['orm']['sha256']}`, {out['orm']['bytes']} bytes).")
        g = m["grading"]
        lines.append(
            f"- Grading: desaturate {g['desat']}, contrast {g['contrast']}, gain {g['gain']}, grime {g['grime']}, damp {g['damp']}, "
            f"roughness scale {g['rough_scale']} with wet patches; normal map copied unmodified."
        )
        lines.append("")
    lines.append("## Derived outputs")
    lines.append("")
    lines.append("- Graded textures are derivative works of the CC0 sources above and remain CC0-1.0.")
    lines.append("- Module lists, triangle counts, bounds, budgets and collider hints live in `manifest.json`.")
    lines.append("- This kit is Gate 1 look-dev material only; it is not a Gate 4 content-lock or performance sign-off.")
    lines.append("")
    (out_dir / "PROVENANCE.md").write_text("\n".join(lines), encoding="utf-8", newline="\n")


def parse_args(argv: List[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(prog="build_trench_kit.py")
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--only", default="")
    parser.add_argument("--skip-textures", action="store_true")
    parser.add_argument("--refresh-textures", action="store_true")
    parser.add_argument("--only-textures", action="store_true")
    parser.add_argument("--no-lod1", action="store_true")
    parser.add_argument("--no-manifest", action="store_true")
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    return parser.parse_args(argv)


def main() -> int:
    args = parse_args(sys.argv)
    out_dir = Path(args.out)
    glb_dir = out_dir / "glb"
    glb_dir.mkdir(parents=True, exist_ok=True)

    # reset Blender scene
    bpy.ops.wm.read_factory_settings(use_empty=True)

    source_meta = kit_textures.fetch_sources(SOURCE_CACHE)
    mat_meta = kit_textures.process_materials(out_dir, source_meta, force=args.refresh_textures)
    if args.only_textures:
        print(f"TEXTURES_OK {len(mat_meta)} materials -> {out_dir / 'textures'}")
        return 0

    only = [s.strip() for s in args.only.split(",") if s.strip()]
    specs = [s for s in MODULE_SPECS if not only or s["id"] in only]
    modules: List[Dict] = []
    for spec in specs:
        mod_id = spec["id"]
        b = Builder(mod_id)
        spec["builder"](b)
        obj = b.to_object()
        mesh_tris = mesh_stats(obj)["tris"]
        glb_rel = f"glb/{mod_id}.glb"
        glb_path = out_dir / glb_rel
        export_glb(obj, glb_path)
        stats = glb_metrics(glb_path)
        lod1_info = None
        if spec.get("lod1", True) and not args.no_lod1 and spec["category"] != "wire" and mesh_tris >= 340:
            ratio = 0.5
            lod = make_lod1(obj, mod_id + "_lod1", ratio)
            lod_mesh_tris = mesh_stats(lod)["tris"]
            if 24 <= lod_mesh_tris < mesh_tris * 0.82:
                lod_rel = f"glb/{mod_id}_lod1.glb"
                lod_path = out_dir / lod_rel
                export_glb(lod, lod_path)
                lod_stats = glb_metrics(lod_path)
                lod1_info = {
                    "glb": lod_rel, "tris": lod_stats["tris"], "verts": lod_stats["verts"],
                    "dimensions_m": lod_stats["dimensions_m"],
                    "ratio": ratio, "glb_bytes": lod_path.stat().st_size,
                    "note": "Decimate collapse of LOD0; no separate LOD2 (LOD0 already within far-instance budget)",
                }
            bpy.data.objects.remove(lod, do_unlink=True)
        limit = BUDGET_LIMITS[spec["budget"]]
        entry = {
            "id": mod_id,
            "category": spec["category"],
            "description": spec["description"],
            "glb": glb_rel,
            "glb_bytes": glb_path.stat().st_size,
            "tris": stats["tris"],
            "verts": stats["verts"],
            "dimensions_m": stats["dimensions_m"],
            "bbox_min": stats["bbox_min"],
            "bbox_max": stats["bbox_max"],
            "materials": list(b.mats),
            "material_slots": len(b.mats),
            "budget": {"kind": spec["budget"], "tris_max": limit, "ok": stats["tris"] <= limit},
            "lod1": lod1_info,
            "colliders": spec["colliders"],
            "collision_note": spec["collision_note"],
        }
        modules.append(entry)
        flag = "OK" if stats["tris"] <= limit else "OVER"
        print(f"[{flag}] {mod_id}: tris={stats['tris']}/{limit} verts={stats['verts']} mats={b.mats} dims={stats['dimensions_m']} glb={glb_path.stat().st_size}B lod1={lod1_info['tris'] if lod1_info else '-'}")
        obj_mesh = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if obj_mesh.users == 0:
            bpy.data.meshes.remove(obj_mesh)

    if args.no_manifest or only:
        print(f"BUILT_OK {len(modules)} modules (manifest not rewritten)")
        return 0

    manifest = {
        "schema": "janus-ww1-trench-kit-manifest-v1",
        "era": "ww1",
        "kit": "trench_kit",
        "status": "gate-1-lookdev-assets",
        "generated": date.today().isoformat(),
        "standards_ref": "docs/design/ww1_standards.json",
        "generator": {
            "script": "tools/ww1_art/build_trench_kit.py",
            "texture_module": "tools/ww1_art/kit_textures.py",
            "validator": "tools/ww1_art/validate_trench_kit.py",
            "blender": "4.2.9 LTS",
            "seed_policy": "per-module PRNG seeded with crc32(module_id); deterministic rebuild",
        },
        "conventions": {
            "units": "metres",
            "blender_axes": "+X right/length, +Y back (away from viewer), +Z up; fronts face -Y",
            "gltf_godot_axes": "+X right, +Y up, +Z front (Blender -Y); glTF export uses Y-up",
            "origin": "bottom centre of the footprint at ground level (z=0 Blender / y=0 Godot), unless notes say otherwise",
            "uv": "UV1 in material tile units (1.0 = one texture repeat); world/prop scale in materials[].tile_m",
            "vertex_colors": "COLOR_0 multiplies albedo (linear): baked AO/gradient, damp darkening and mud staining toward the base",
            "texture_binding": "GLBs reference material names only (no embedded images); bind shared textures from materials{} by material name",
            "lod_naming": "LOD0 is glb/<id>.glb; optional LOD1 is glb/<id>_lod1.glb",
        },
        "texture_policy": {
            "max_resolution_px": 1024,
            "sources": "Poly Haven CC0-1.0 1K JPG; graded albedo/ORM, unmodified OpenGL normal",
            "formats": "albedo sRGB JPG, normal OpenGL JPG, ORM (R=AO, G=Roughness, B=Metallic) JPG",
            "double_sided_materials": [n for n, m in mat_meta.items() if m["double_sided"]],
        },
        "budgets": {
            "source": "docs/design/ww1_standards.json terrain.trench_kit",
            "revetment_panel_tris_max": 400,
            "sandbag_cluster_tris_max": 180,
            "duckboard_tris_max": 140,
            "repeated_module_tris_max": 1500,
            "unique_ruin_piece_tris_max": 5000,
            "colliders_per_module_max": 4,
            "material_slots_per_module_max": 3,
            "notes": "All modules stay within their per-module tri budget and <=3 material slots. Wire is pure geometry (no alpha cards, no transparency overdraw). LOD1 is provided for modules >=340 tris except wire; small modules and all <=180-tri sandbag/duckboard pieces omit LOD1 because LOD0 is already below far-instance budgets.",
        },
        "summary": {
            "module_count": len(modules),
            "total_tris_lod0": sum(m["tris"] for m in modules),
            "total_glb_bytes": sum(m["glb_bytes"] for m in modules),
            "total_lod1_glb_bytes": sum(m["lod1"]["glb_bytes"] for m in modules if m["lod1"]),
            "lod1_count": sum(1 for m in modules if m["lod1"]),
            "over_budget": [m["id"] for m in modules if not m["budget"]["ok"]],
            "max_material_slots": max(m["material_slots"] for m in modules),
            "max_colliders_per_module": max(len(m["colliders"]) for m in modules),
            "categories": sorted({m["category"] for m in modules}),
        },
        "materials": mat_meta,
        "modules": modules,
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")
    write_provenance(out_dir, manifest)
    texture_bytes = sum(
        f.stat().st_size for f in (out_dir / "textures").glob("*.jpg")
    )
    print(f"MANIFEST_OK modules={len(modules)} tris={manifest['summary']['total_tris_lod0']} glb_bytes={manifest['summary']['total_glb_bytes']} texture_bytes={texture_bytes} over_budget={manifest['summary']['over_budget']}")
    return 0


if __name__ == "__main__":
    exit_code = main()
    if exit_code:
        sys.exit(exit_code)

