"""Build the WW1 modular trench kit as Blender-authored PBR GLB modules.

Run with Blender 4.2 LTS:
    blender --background --factory-startup --python tools/ww1_art/build_trench_kit.py

Outputs:
    game/assets/eras/ww1/trench_kit/glb/<module>.glb (+ *_lod1.glb where useful)
    game/assets/eras/ww1/trench_kit/textures/<material>_{albedo,normal,orm}.jpg
    game/assets/eras/ww1/trench_kit/manifest.json
    game/assets/eras/ww1/trench_kit/PROVENANCE.md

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
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "trench_kit"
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
        skip_end: bool = False, bend_steps: int = 1, **kw,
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
        segs = max(2, int(bend_steps) + 1)
        mid = vadd(vlerp(p0, p1, 0.5), vmul(bn, bend))
        ctrl = vsub(vmul(mid, 2.0), vmul(vadd(p0, p1), 0.5))
        pts: List[Vec3] = []
        for i in range(segs + 1):
            t = i / segs
            q = vadd(vadd(vmul(p0, (1.0 - t) * (1.0 - t)), vmul(ctrl, 2.0 * t * (1.0 - t))), vmul(p1, t * t))
            pts.append(q)
        arc = 0.0
        for i in range(segs):
            seg_len = vlen(vsub(pts[i + 1], pts[i]))
            self._plank_seg(
                pts[i], pts[i + 1], width, width, thick, mat, up,
                taper_start if i == 0 else 1.0, taper_end if i == segs - 1 else 1.0,
                board, band, arc, skip_end if i == segs - 1 else False, uvo=uvo, **kw,
            )
            arc += seg_len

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
        color_mul: Optional[Sequence[float]] = None,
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
                fc = [colors[min((vi // n), r_count - 1)] for vi in f]
                if color_mul is not None:
                    fc = [
                        (min(1.0, max(0.0, c[0] * color_mul[int(vi)])),
                         min(1.0, max(0.0, c[1] * color_mul[int(vi)])),
                         min(1.0, max(0.0, c[2] * color_mul[int(vi)])))
                        for c, vi in zip(fc, f)
                    ]
                self.face_col.append(fc)
            elif color_mul is not None:
                fc = []
                for p, vi in zip(pts, f):
                    c = self.auto_color(p, nrm, tint=tint, mud=mud, base=base)
                    m = color_mul[int(vi)]
                    fc.append((min(1.0, max(0.0, c[0] * m)), min(1.0, max(0.0, c[1] * m)), min(1.0, max(0.0, c[2] * m))))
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
        dents: Sequence[Tuple[float, float, float, float, float]] = (), buckle: float = 0.0,
        edge_warp: float = 0.0, lean_z: float = 0.0, twist: float = 0.0,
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
                disp = 0.0
                for (du, dv, ru, rv, depth) in dents:
                    e = ((t - du) / max(ru, 1e-4)) ** 2 + ((v - dv) / max(rv, 1e-4)) ** 2
                    disp += depth * math.exp(-e)
                p = vadd(p, vmul(bn, disp))
                if abs(buckle) > 1e-6:
                    p = vadd(p, vmul(bn, buckle * math.sin(math.pi * v) * math.sin(math.pi * 1.5 * t + phase * 0.7)))
                if abs(edge_warp) > 1e-6:
                    p = vadd(p, vmul(bn, edge_warp * (v ** 2) * math.sin(math.pi * 2.0 * 1.3 * t + phase)))
                if abs(lean_z) > 1e-6:
                    p = (p[0], p[1], p[2] + lean_z * t * (0.4 + 0.6 * v))
                if abs(twist) > 1e-6:
                    p = vadd(p, vmul(bn, twist * (v - 0.5) * (t - 0.5) * 4.0))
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
    seam: bool = True, stations: int = 4, sides: int = 8, seam_ribbon: bool = False,
    ears: bool = True, fill_spill: bool = False,
) -> None:
    rng = rng or b.rng
    sides = max(sides, 6)
    stations = max(3, int(stations))
    top_i = sides // 4 if (sides % 4 == 0) else (sides - 1) // 2
    if stations == 4:
        ts = [-0.5, -0.16, 0.17, 0.5]
    elif stations == 3:
        ts = [-0.5, 0.0, 0.5]
    else:
        ts = [-0.5 + i / (stations - 1) for i in range(stations)]
        ts[1] = ts[1] - 0.02
        ts[-2] = ts[-2] + 0.02
    half_l, half_w, half_h = length * 0.5, width * 0.5, height * 0.5
    basis = euler_basis(pitch, roll, yaw)
    p_shape = 0.70
    # asymmetric end pinch and mid bulge
    end_ws = [rng.uniform(0.50, 0.64), rng.uniform(0.50, 0.64)]
    end_hs = [rng.uniform(0.44, 0.60), rng.uniform(0.44, 0.60)]
    bulge_w = rng.uniform(0.99, 1.09)
    bulge_h = rng.uniform(0.96, 1.06)
    droop_sign = -1.0 if rng.random() < 0.5 else 1.0
    twist_amt = rng.uniform(0.02, 0.11) * droop_sign
    ear_lens = [rng.uniform(0.028, 0.050), rng.uniform(0.028, 0.050)]
    ear_lifts = [rng.uniform(0.020, 0.040), rng.uniform(0.020, 0.040)]
    noise_seed = rng.randrange(1, 10000)
    rings: List[List[Vec3]] = []
    color_mul: List[float] = []
    local_rings: List[List[Vec3]] = []
    for si, t in enumerate(ts):
        edge = 1.0 - min(1.0, abs(2.0 * t)) ** 0.85
        end_idx = 0 if t < 0.0 else 1
        ws = end_ws[end_idx] * (1.0 - edge) + bulge_w * edge
        hs = end_hs[end_idx] * (1.0 - edge) + bulge_h * edge
        if deflate > 0.0:
            hs *= max(0.24, 1.0 - deflate * (0.35 + 0.65 * edge))
            ws *= 1.0 + 0.16 * deflate * edge
        sag_dz = -slump * edge * (1.0 + 0.35 * deflate)
        zc = -half_h + half_h * hs + sag_dz
        yc = -bend * edge
        tw = twist_amt * edge * (1.0 + 0.4 * edge)
        ct, st = math.cos(tw), math.sin(tw)
        ring_local: List[Vec3] = []
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides
            cu, su = math.cos(ang), math.sin(ang)
            u = math.copysign(abs(cu) ** p_shape, cu)
            v = math.copysign(abs(su) ** p_shape, su)
            is_end = (si == 0 or si == stations - 1)
            lump = 1.0 + (rng.uniform(-0.055, 0.055) if not is_end else rng.uniform(-0.03, 0.03))
            # low-frequency lumpy fill
            lump += 0.05 * (value_noise((t * 3.1, u * 1.7, v * 1.7), noise_seed) - 0.5)
            uu = u * lump
            vv = v * lump
            # flatten weighted lower face a little
            if vv < 0.0:
                vv *= 0.86
            # pinched-tied ears at both ends: top ridge vertex extends & lifts
            px = t * length
            pz = vv * half_h * hs
            py = uu * half_w * ws
            if is_end:
                # pull the end ring inward except the tied ear at the top
                if j != top_i:
                    py *= 0.90
                    pz *= 0.88
                if ears and j == top_i:
                    sign = 1.0 if si == stations - 1 else -1.0
                    px += sign * ear_lens[end_idx]
                    pz += ear_lifts[end_idx] * 0.55
                    py *= 0.55
                # tuck top corners toward the seam ridge
                if j in (top_i - 1, top_i + 1):
                    py *= 0.84
                    pz -= 0.012 * hs
            elif seam and j == top_i:
                pz += 0.012 * edge + 0.006
                if seam_ribbon:
                    pz += 0.007
            # rotate ring slightly around X for slumped twist
            py2 = py * ct - pz * st
            pz2 = py * st + pz * ct + zc
            local = (px, yc + py2, pz2)
            ring_local.append(local)
            ring = transform_point(local, center, basis)
            rings.append(ring) if False else None
        rings.append([transform_point(p, center, basis) for p in ring_local])
        local_rings.append(ring_local)
        for j in range(sides):
            ang = 2.0 * math.pi * j / sides
            v_norm = math.sin(ang)
            m = 0.78 + 0.24 * (0.5 + 0.5 * v_norm)
            m *= 0.94 + 0.08 * value_noise((t * 4.0, math.cos(ang) * 1.5, math.sin(ang) * 1.5), noise_seed + 7)
            if v_norm > 0.35:
                m *= 1.06
            if v_norm < -0.35:
                m *= 0.88
            if seam and j == top_i:
                m *= 0.86
            elif seam and j in (top_i - 1, top_i + 1):
                m *= 0.93
            if 0 < si < stations - 1 and j in (top_i - 1, top_i + 1):
                m *= 0.95
            if si == 0 and torn_end:
                m *= 0.86
            color_mul.append(m)
    uvo = (rng.random() * 2.0, rng.random() * 2.0)
    b.loft(
        rings, "burlap", closed_ring=True, cap_start=not torn_end, cap_end=True, smooth=True,
        tint=tint, mud=mud, uvo=uvo, color_mul=color_mul,
    )
    # ribbed stitched seam ribbon (alternating light/dark relief dashes)
    if seam_ribbon and not torn_end and stations >= 4:
        lift = mat_vec(basis, (0.0, 0.0, 0.010))
        rows: List[Tuple[Vec3, Vec3]] = []
        for si in range(stations):
            top_p = rings[si][top_i]
            # adjacent ridge edge points for width direction
            a = rings[si][(top_i - 1) % sides]
            c = rings[si][(top_i + 1) % sides]
            across = vnorm(vsub(c, a))
            row_a = vadd(vadd(top_p, lift), vmul(across, 0.020))
            row_c = vadd(vadd(top_p, lift), vmul(across, -0.020))
            rows.append((row_a, row_c))
        for si in range(stations - 1):
            ra0, rc0 = rows[si]
            ra1, rc1 = rows[si + 1]
            seam_tint = tuple(min(1.0, v * (1.0 if si % 2 == 0 else 0.74) ) for v in tint)
            pts = [ra0, rc0, rc1, ra1]
            b.add_face(pts, "burlap", smooth=True, tint=seam_tint, mud=mud * 0.8, base=0.86)
    if torn_end:
        ring0 = rings[0]
        c0 = [sum(p[k] for p in ring0) / sides for k in range(3)]
        # dark interior diamond inside the pinched mouth
        inner_ids = [0, top_i, sides // 2, (top_i + sides // 2 + sides // 4) % sides]
        ids_diamond = [0, top_i, sides // 2, (sides * 3) // 4]
        pts = []
        for k in ids_diamond:
            p = ring0[k]
            pts.append(tuple(c0[i] + (p[i] - c0[i]) * 0.86 for i in range(3)))
        dark_col = (max(0.03, 0.055 * tint[0]), max(0.025, 0.045 * tint[1]), max(0.02, 0.035 * tint[2]))
        b.add_face(list(reversed(pts)), "burlap", uvs=[(0.1, 0.1), (0.3, 0.1), (0.3, 0.3), (0.1, 0.3)],
                   colors=[dark_col] * 4, smooth=False)
        # drooping torn canvas flap over the mouth
        top_l = ring0[(top_i + 1) % sides]
        top_r = ring0[(top_i - 1) % sides]
        outward = mat_vec(basis, (1.0, 0.0, 0.0))
        flap_a = vadd(vadd(top_l, vmul(outward, 0.085)), mat_vec(basis, (0.0, 0.035, -0.065)))
        flap_b = vadd(vadd(top_r, vmul(outward, 0.060)), mat_vec(basis, (0.0, -0.025, -0.095)))
        b.add_face([top_l, top_r, flap_b, flap_a], "burlap", smooth=True, tint=tuple(c * 0.86 for c in tint), mud=mud * 0.7)
        if fill_spill:
            sp0 = vadd(vadd(ring0[(sides // 2)], vmul(outward, 0.02)), mat_vec(basis, (0.0, 0.0, -0.025)))
            sp1 = vadd(sp0, mat_vec(basis, (0.02, 0.10, -0.005)))
            sp2 = vadd(sp0, mat_vec(basis, (0.015, -0.08, 0.005)))
            sp3 = vadd(vadd(ring0[(sides // 2)], vmul(outward, 0.09)), mat_vec(basis, (0.0, 0.0, -0.02)))
            b.add_face([sp0, sp1, sp3], "burlap", smooth=False, tint=(0.62, 0.55, 0.42), mud=1.4)
            b.add_face([sp0, sp3, sp2], "burlap", smooth=False, tint=(0.58, 0.51, 0.39), mud=1.4)


def add_sandbag_cluster(b: Builder, variant: str = "a") -> None:
    rng = b.rng
    b.mud_z = 0.28
    b.mud_depth = 0.32
    b.mud_mult = 1.3
    if variant in ("a", "b"):
        # two bottom bags end to end, one cap bag across the joint
        tx = jitter_tint(rng, 0.80, 0.96)
        add_sandbag(b, (-0.265, rng.uniform(-0.01, 0.01), 0.094), yaw=rng.uniform(-0.06, 0.06),
                    length=rng.uniform(0.60, 0.64), width=rng.uniform(0.33, 0.36), stations=4,
                    tint=tx, rng=rng, seam_ribbon=False)
        add_sandbag(b, (0.265, rng.uniform(-0.01, 0.01), 0.092), yaw=rng.uniform(-0.07, 0.07),
                    length=rng.uniform(0.60, 0.64), width=rng.uniform(0.33, 0.36), stations=4,
                    tint=jitter_tint(rng, 0.78, 0.96), rng=rng, seam_ribbon=False)
        if variant == "a":
            add_sandbag(b, (rng.uniform(-0.03, 0.03), rng.uniform(-0.025, 0.025), 0.262), yaw=rng.uniform(-0.11, 0.11),
                        length=rng.uniform(0.59, 0.64), stations=4, tint=jitter_tint(rng, 0.84, 1.0), rng=rng,
                        seam_ribbon=False)
        else:
            add_sandbag(
                b, (0.07, -0.03, 0.258), yaw=0.30, pitch=-0.06, slump=0.035, stations=4,
                tint=jitter_tint(rng, 0.70, 0.92), torn_end=True, rng=rng, fill_spill=True,
            )
    elif variant == "low":
        add_sandbag(b, (-0.28, 0.015, 0.090), yaw=-0.04, tint=jitter_tint(rng, 0.80, 0.94), deflate=0.14,
                    stations=5, rng=rng, seam_ribbon=False)
        add_sandbag(b, (0.27, -0.02, 0.086), yaw=0.07, tint=jitter_tint(rng, 0.78, 0.96), stations=5, rng=rng)
    elif variant == "single":
        pass


def build_sandbag_single_a(b: Builder) -> None:
    b.mud_z = 0.18
    b.mud_depth = 0.22
    b.mud_mult = 1.25
    add_sandbag(b, (0.0, 0.0, 0.094), yaw=0.0, rng=b.rng, stations=5, seam_ribbon=True)


def build_sandbag_cluster_parapet_a(b: Builder) -> None:
    add_sandbag_cluster(b, "a")


def build_sandbag_cluster_parapet_b(b: Builder) -> None:
    add_sandbag_cluster(b, "b")


def build_sandbag_cluster_low_a(b: Builder) -> None:
    add_sandbag_cluster(b, "low")


def build_sandbag_parapet_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.42
    b.mud_depth = 0.46
    b.mud_mult = 1.34
    # bottom course: 7 bags, heavily mud-stained, 8-sided 4-station lofts
    for i in range(7):
        x = -1.80 + i * 0.60 + rng.uniform(-0.025, 0.025)
        add_sandbag(
            b, (x, rng.uniform(-0.03, 0.03), 0.090 + rng.uniform(-0.008, 0.012)),
            yaw=rng.uniform(-0.09, 0.09), length=rng.uniform(0.59, 0.65), width=rng.uniform(0.33, 0.37),
            stations=4, tint=jitter_tint(rng, 0.64, 0.94), rng=rng, deflate=rng.uniform(0.0, 0.12),
        )
    # middle course: 6 bags, staggered, 5-station lofts with seam relief
    for i in range(6):
        x = -1.50 + i * 0.60 + rng.uniform(-0.03, 0.03)
        add_sandbag(
            b, (x, rng.uniform(-0.035, 0.035), 0.258 + rng.uniform(-0.008, 0.012)),
            yaw=rng.uniform(-0.18, 0.18), length=rng.uniform(0.59, 0.65), width=rng.uniform(0.33, 0.37),
            stations=5, tint=jitter_tint(rng, 0.70, 0.98), rng=rng,
            seam_ribbon=(i in (1, 3, 4)),
        )
    # top course: 5 bags incl. one perpendicular header bag, a collapsed gap and a torn end
    top_specs = [(-1.62, 0.03, 0.05, False), (-1.00, -0.03, 1.26, False), (-0.32, 0.03, -0.10, False),
                 (0.28, -0.02, 0.14, False), (1.52, -0.03, 0.28, True)]
    for si, (x, y, yaw, torn) in enumerate(top_specs):
        add_sandbag(
            b, (x, y, 0.418 + rng.uniform(-0.012, 0.012)),
            yaw=yaw + rng.uniform(-0.07, 0.07), pitch=rng.uniform(-0.05, 0.05),
            length=rng.uniform(0.58, 0.64), width=rng.uniform(0.32, 0.36),
            tint=jitter_tint(rng, 0.70, 0.98), slump=0.03, stations=5,
            torn_end=torn, seam=not torn, seam_ribbon=(not torn), fill_spill=torn, rng=rng,
        )
    # a slumped bag that fell into the gap, plus a deflated bag at the foot
    add_sandbag(
        b, (0.94, -0.14, 0.205), yaw=0.55, pitch=0.24, roll=0.35, slump=0.04, stations=4,
        tint=jitter_tint(rng, 0.66, 0.82), deflate=0.22, rng=rng,
    )
    add_sandbag(
        b, (-0.60, -0.33, 0.082), yaw=0.18, pitch=0.06, roll=-0.05, deflate=0.52, slump=0.02,
        stations=4, tint=jitter_tint(rng, 0.62, 0.8), rng=rng,
    )


def build_sandbag_parados_3m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.38
    b.mud_depth = 0.42
    b.mud_mult = 1.32
    for i in range(5):
        x = -1.24 + i * 0.61 + rng.uniform(-0.025, 0.025)
        add_sandbag(
            b, (x, rng.uniform(-0.035, 0.035), 0.090 + rng.uniform(-0.01, 0.01)),
            yaw=rng.uniform(-0.09, 0.09), length=rng.uniform(0.59, 0.65), width=rng.uniform(0.33, 0.37),
            stations=5, tint=jitter_tint(rng, 0.70, 0.90), rng=rng, deflate=rng.uniform(0.0, 0.14),
        )
    for i in range(4):
        x = -1.25 + i * 0.62 + rng.uniform(-0.04, 0.04)
        add_sandbag(
            b, (x, rng.uniform(-0.045, 0.045), 0.256 + rng.uniform(-0.012, 0.015)),
            yaw=rng.uniform(-0.15, 0.15), pitch=rng.uniform(-0.06, 0.06),
            length=rng.uniform(0.58, 0.64), width=rng.uniform(0.32, 0.36),
            stations=5, tint=jitter_tint(rng, 0.74, 0.98),
            torn_end=(i == 3), fill_spill=(i == 3), rng=rng, deflate=(0.18 if i == 3 else 0.0),
            seam_ribbon=(i in (0, 2)),
        )
    # two bags of a collapsed upper course at the left end (one laid as a header)
    add_sandbag(b, (-1.08, 0.02, 0.405), yaw=1.15, stations=5, tint=jitter_tint(rng, 0.70, 0.93), rng=rng)
    add_sandbag(b, (-0.44, -0.06, 0.405), yaw=-0.22, stations=5, tint=jitter_tint(rng, 0.74, 0.96), rng=rng,
                seam_ribbon=True)


def build_sandbag_pile_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.36
    b.mud_depth = 0.40
    b.mud_mult = 1.32
    # bottom layer: 4 bags, mixed orientation
    for (x, y, yaw) in [(-0.56, -0.10, 0.05), (0.04, -0.14, -0.08), (0.62, -0.06, 0.12), (-0.18, 0.28, 1.50)]:
        add_sandbag(b, (x + rng.uniform(-0.03, 0.03), y, 0.088), yaw=yaw + rng.uniform(-0.12, 0.12),
                    length=rng.uniform(0.59, 0.65), stations=5, tint=jitter_tint(rng, 0.68, 0.88), rng=rng,
                    deflate=rng.uniform(0.0, 0.14))
    # middle layer: 3 bags
    for (x, y, yaw) in [(-0.36, -0.06, -0.10), (0.28, -0.04, 0.14), (0.80, 0.14, 0.65)]:
        add_sandbag(b, (x + rng.uniform(-0.03, 0.03), y, 0.252), yaw=yaw + rng.uniform(-0.14, 0.14),
                    length=rng.uniform(0.58, 0.64), stations=5, tint=jitter_tint(rng, 0.74, 0.94), rng=rng)
    # top: 2 bags, one slumped and torn
    add_sandbag(b, (-0.10, 0.0, 0.415), yaw=0.16, stations=5, tint=jitter_tint(rng, 0.80, 0.97), rng=rng,
                seam_ribbon=True)
    add_sandbag(b, (0.50, 0.05, 0.408), yaw=-0.24, stations=5, rng=rng, tint=jitter_tint(rng, 0.74, 0.92),
                torn_end=True, fill_spill=True)
    # one bag propped against the pile
    add_sandbag(b, (1.06, -0.20, 0.205), yaw=1.05, roll=-0.50, pitch=0.10, stations=5, rng=rng,
                tint=jitter_tint(rng, 0.72, 0.88), deflate=0.12)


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
    # nail heads over the runners on a few slats + small half-sunk mud clumps
    nail_slat_ids = [1, 5, 8] if variant != "b" else [0, 3, 6]
    for idx in nail_slat_ids:
        sx = slat_positions[idx]
        z_slat = 0.073 + (0.015 if variant != "c" else 0.004)
        for side in (-1.0, 1.0):
            c_nail = transform_point((sx, side * runner_y, z_slat), origin, basis)
            n_nail = mat_vec(basis, (0.0, 0.0, 1.0))
            add_nail_head(b, c_nail, normal=n_nail, size=0.013, tint=(0.30, 0.27, 0.24), mat="timber")
    clod_specs = [((0.62, -0.38, 0.035), 0.045, 0.030), ((-0.42, 0.36, 0.040), 0.052, 0.032)]
    if variant == "c":
        clod_specs.append(((0.05, -0.33, 0.028), 0.060, 0.030))
    for ci, (loc, rad, hh) in enumerate(clod_specs):
        rng_c = random.Random(b.seed + 91 + ci)
        verts_c: List[Vec3] = []
        for k in range(3):
            ang = 2.0 * math.pi * (k + 0.3) / 3.0 + rng_c.uniform(-0.3, 0.3)
            r_j = rad * (0.75 + 0.5 * rng_c.random())
            lp = (loc[0] + math.cos(ang) * r_j, loc[1] + math.sin(ang) * r_j, loc[2] - 0.015)
            verts_c.append(transform_point(lp, origin, basis))
        apex_lp = (loc[0] + rng_c.uniform(-0.01, 0.01), loc[1] + rng_c.uniform(-0.01, 0.01), loc[2] + hh)
        verts_c.append(transform_point(apex_lp, origin, basis))
        for (fa, fb, fc) in ((0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)):
            b.add_face([verts_c[fa], verts_c[fb], verts_c[fc]], "timber", tint=(0.42, 0.36, 0.28), mud=1.4,
                       smooth=False, base=0.9)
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

def add_nail_head(
    b: Builder, center: Vec3, normal: Vec3 = (0.0, -1.0, 0.0), size: float = 0.020,
    tint: Tuple[float, float, float] = (0.26, 0.23, 0.20), mat: str = "timber",
    thickness: float = 0.004,
) -> None:
    n = vnorm(normal)
    helper = (0.0, 0.0, 1.0) if abs(n[2]) < 0.9 else (1.0, 0.0, 0.0)
    u = vnorm(vcross(n, helper))
    v = vcross(n, u)
    c = vadd(center, vmul(n, thickness))
    pts = [vadd(c, vmul(u, size)), vadd(c, vmul(v, size * 0.78)),
           vsub(c, vmul(u, size)), vsub(c, vmul(v, size * 0.78))]
    b.add_face(pts, mat, tint=tint, mud=0.7, smooth=False, base=0.82)


def add_revet_footing_bag(b: Builder, x: float, y: float, yaw: float = 0.0, rng: Optional[random.Random] = None,
                          tint: Tuple[float, float, float] = (0.66, 0.6, 0.5), z: float = 0.072) -> None:
    add_sandbag(b, (x, y, z), yaw=yaw, length=0.56, width=0.33, height=0.19, deflate=0.42, slump=0.018,
                stations=3, tint=tint, rng=rng, seam_ribbon=False, mud=1.35)


def build_revet_timber_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.44
    b.mud_depth = 0.48
    # back posts, uneven heights and lean
    for i, px in enumerate((-1.82, -0.93, -0.02, 0.90, 1.80)):
        top = 1.68 + rng.uniform(-0.14, 0.12) + (0.06 if i in (0, 4) else 0.0)
        lean = rng.uniform(-0.045, 0.045)
        b.plank((px, 0.036 + lean * 0.2, -0.05), (px + lean * 0.6, 0.034, top), 0.115, 0.105, "timber",
                up=(0.0, 1.0, 0.0), taper_end=0.94, tint=jitter_tint(rng, 0.76, 0.94))
    # four uneven board courses: irregular lengths, gaps, overlapping lapped repair board, warped sagging boards
    rows = [
        (0.205, 0.325, [(-1.97, -0.30), (-0.27, 1.02), (1.07, 1.97)]),
        (0.595, 0.320, [(-1.96, 0.24), (0.30, 1.97)]),
        (0.975, 0.315, [(-1.97, -0.70), (-0.65, 0.64), (0.72, 1.52), (1.64, 1.86)]),
        (1.350, 0.305, [(-1.96, -0.52), (-0.45, 0.63), (0.76, 1.36)]),
    ]
    for ri, (zc, bh, spans) in enumerate(rows):
        for si, (xa, xb) in enumerate(spans):
            zl = zc + rng.uniform(-0.025, 0.025)
            zr = zc + rng.uniform(-0.030, 0.025)
            y = -0.030 + rng.uniform(-0.008, 0.005)
            bend = 0.0
            bend_steps = 1
            if ri == 3 and si == 0:
                zl -= 0.10
                zr -= 0.07
                bend = -0.050
                bend_steps = 2
            elif ri == 3 and si == 2:
                zl -= 0.02
                zr -= 0.10
                bend = -0.040
            elif ri == 2 and si == 1:
                zr -= 0.05
                bend = 0.030
            if ri == 1 and si == 1:
                xb = 1.88
            b.plank((xa, y, zl), (xb, y + rng.uniform(-0.012, 0.012), zr), bh * rng.uniform(0.92, 1.03), 0.040,
                    "timber", up=(0.0, -1.0, 0.0), taper_end=rng.choice((0.90, 0.96, 0.99)),
                    bend=bend, bend_steps=bend_steps, tint=jitter_tint(rng, 0.74, 0.99))
    # lapped repair board nailed over the lower courses
    b.plank((-1.36, -0.063, 0.36), (0.26, -0.060, 0.405), 0.16, 0.032, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.90, bend=0.022, bend_steps=1, tint=jitter_tint(rng, 0.68, 0.86))
    # upper waling batten (sagging) and short lower batten
    b.plank((-1.94, -0.060, 1.20), (1.94, -0.068, 1.16), 0.075, 0.034, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.95, bend=-0.035, bend_steps=2, tint=jitter_tint(rng, 0.68, 0.82))
    b.plank((0.55, -0.058, 0.75), (1.80, -0.060, 0.73), 0.060, 0.03, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.90, tint=jitter_tint(rng, 0.64, 0.78))
    # leaning stakes + wedges
    for x0 in (-1.25, 0.36):
        b.plank((x0, -0.23, 0.0), (x0 + 0.07, -0.064, 0.88), 0.075, 0.05, "timber", up=(0.0, -1.0, 0.0),
                taper_end=0.88, bend=0.025, tint=jitter_tint(rng, 0.64, 0.78))
    for xw in (-1.80, 1.78):
        b.box((xw + rng.uniform(-0.03, 0.03), -0.078, 0.062), (0.20, 0.075, 0.11), "timber",
              basis=euler_basis(rng.uniform(-0.1, 0.1), 0.0, rng.uniform(-0.2, 0.2)),
              board=True, tint=jitter_tint(rng, 0.58, 0.74))
    # nail heads on waling / lapped boards
    for (nx, nz, ny) in ((-1.62, 1.20, -0.078), (-0.60, 1.19, -0.078), (0.35, 1.18, -0.078), (1.55, 1.16, -0.078),
                         (-1.10, 0.38, -0.082), (-0.50, 0.385, -0.082), (0.10, 0.39, -0.082),
                         (0.80, 0.75, -0.076), (1.30, 0.74, -0.076)):
        add_nail_head(b, (nx, ny, nz), normal=(0.0, -1.0, 0.0), size=0.019, tint=(0.28, 0.25, 0.21))
    add_revet_footing_bag(b, -0.78, -0.16, yaw=0.22, rng=rng)


def build_revet_timber_6m_sag(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.44
    b.mud_depth = 0.48
    for i, px in enumerate((-2.86, -1.72, -0.58, 0.58, 1.72, 2.86)):
        top = 1.68 + rng.uniform(-0.15, 0.10) + (0.05 if i in (0, 5) else 0.0)
        lean = rng.uniform(-0.035, 0.035) + (0.035 if i in (2, 3) else 0.0)
        b.plank((px, 0.034, -0.05), (px + lean * 0.7, 0.032, top), 0.11, 0.10, "timber",
                up=(0.0, 1.0, 0.0), taper_end=0.94, tint=jitter_tint(rng, 0.74, 0.93))
    rows = [
        (0.195, 0.325, [(-2.97, -1.30), (-1.27, 0.38), (0.41, 1.90), (1.94, 2.97)]),
        (0.585, 0.320, [(-2.96, -0.38), (-0.35, 1.10), (1.14, 2.97)]),
        (0.970, 0.315, [(-2.97, -0.74), (-0.70, 0.66), (0.70, 2.97)]),
        (1.350, 0.305, [(-2.95, -0.08), (-0.05, 0.68), (1.02, 2.97)]),
    ]
    for ri, (zc, bh, spans) in enumerate(rows):
        for si, (xa, xb) in enumerate(spans):
            zl = zc + rng.uniform(-0.022, 0.022)
            zr = zc + rng.uniform(-0.025, 0.022)
            y = -0.030 + rng.uniform(-0.007, 0.005)
            bend = 0.0
            bend_steps = 1
            if ri == 3 and si == 1:
                zl -= 0.13
                zr -= 0.19
                bend = -0.11
                bend_steps = 2
            elif ri == 3 and si == 2:
                zl -= 0.05
                zr -= 0.15
                bend = -0.085
                bend_steps = 2
            elif ri == 2 and si == 1:
                zr -= 0.08
                bend = -0.045
            b.plank((xa, y, zl), (xb, y + rng.uniform(-0.010, 0.010), zr), bh * rng.uniform(0.92, 1.02), 0.038,
                    "timber", up=(0.0, -1.0, 0.0), bend=bend, bend_steps=bend_steps, taper_end=0.96,
                    tint=jitter_tint(rng, 0.74, 0.98))
    # behind braces
    for xa, xb in ((-2.72, -2.22), (2.30, 2.80)):
        b.plank((xa, 0.08, 1.42), (xb, 0.36, 0.0), 0.08, 0.045, "timber", up=(0.0, -1.0, 0.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.68, 0.82))
    # front batten sagging with the boards + short repair batten
    b.plank((-2.94, -0.064, 1.22), (2.94, -0.070, 1.17), 0.075, 0.036, "timber", up=(0.0, -1.0, 0.0),
            bend=-0.05, bend_steps=2, taper_end=0.95, tint=jitter_tint(rng, 0.66, 0.82))
    b.plank((-2.25, -0.062, 0.74), (-0.35, -0.065, 0.72), 0.06, 0.03, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.88, bend=0.03, tint=jitter_tint(rng, 0.62, 0.78))
    for xw in (-2.80, 2.82):
        b.box((xw + rng.uniform(-0.03, 0.03), -0.076, 0.06), (0.2, 0.075, 0.11), "timber",
              basis=euler_basis(0.0, 0.0, rng.uniform(-0.2, 0.2)), board=True, tint=jitter_tint(rng, 0.58, 0.76))
    for (nx, nz, ny) in ((-2.50, 1.21, -0.080), (-1.20, 1.20, -0.080), (0.15, 1.19, -0.080), (1.40, 1.18, -0.080),
                         (2.55, 1.17, -0.080), (-1.90, 0.74, -0.078), (-0.80, 0.74, -0.078)):
        add_nail_head(b, (nx, ny, nz), normal=(0.0, -1.0, 0.0), size=0.019, tint=(0.28, 0.25, 0.21))
    add_revet_footing_bag(b, 1.10, -0.15, yaw=-0.16, rng=rng)


def _corrugated_panel(
    b: Builder, length: float, height: float, sheet_count: int, broken: bool, rng: random.Random,
) -> None:
    # frame posts behind the sheets
    post_n = 5 if length < 5.0 else 6
    xs = [-length * 0.5 + 0.16 + i * (length - 0.32) / (post_n - 1) for i in range(post_n)]
    for i, px in enumerate(xs):
        top = height + 0.02 + rng.uniform(-0.09, 0.12)
        lean = rng.uniform(-0.035, 0.035) + (0.10 if broken and i == 1 else 0.0)
        b.plank((px, 0.062, -0.05), (px + lean * 0.7, 0.062 + (0.05 if broken and i == 1 else 0.0), top),
                0.105, 0.10, "timber", up=(0.0, 1.0, 0.0), taper_end=0.94, tint=jitter_tint(rng, 0.70, 0.92))
    # lapped wavy sheets with dents, buckles and warped/torn edges
    sheet_w = length / sheet_count
    for i in range(sheet_count):
        x0 = -length * 0.5 + i * sheet_w - 0.018
        w = sheet_w + 0.042
        h = height - 0.04 + rng.uniform(-0.12, 0.05)
        if broken and i == sheet_count - 1:
            h *= 0.76
        z0 = 0.025 + rng.uniform(-0.015, 0.02)
        lean_y = rng.uniform(-0.045, 0.045)
        lean_z = rng.uniform(-0.04, 0.04)
        origin = (x0, -0.022 + rng.uniform(-0.015, 0.015), z0)
        cycles = max(4, int(round(w * 7.0)))
        skip_cells = []
        if broken and i == 0:
            skip_cells = [(0, 0), (1, 0), (0, 1)]
        if broken and i == sheet_count - 1:
            skip_cells = [(cycles * 2 - 1, 1), (cycles * 2 - 2, 1)]
        if not broken and i == 1:
            skip_cells = [(0, 1)]
        dents = []
        # 1-2 localized dents/buckled impacts per sheet
        for _ in range(2 if rng.random() < 0.6 else 1):
            dents.append((rng.uniform(0.15, 0.85), rng.uniform(0.25, 0.8), rng.uniform(0.14, 0.28), rng.uniform(0.25, 0.5),
                          rng.uniform(-0.065, 0.055)))
        b.wavy_sheet(
            origin, (1.0, lean_y, lean_z * 0.3), (lean_y * 0.4, -0.045 + rng.uniform(-0.025, 0.025), 1.0),
            w, h, cycles, 0.021, "corrugated_iron", ny=2, tint=jitter_tint(rng, 0.84, 1.0),
            uvo=(rng.random() * 0.7, rng.random() * 0.6), phase=rng.uniform(-0.4, 0.4),
            skip_cells=skip_cells, dents=dents, buckle=rng.uniform(-0.035, 0.045),
            edge_warp=rng.uniform(-0.04, 0.05), lean_z=rng.uniform(-0.025, 0.03),
        )
    if broken:
        # peeled sheet leaning outward in front of the gap + torn scrap flap
        b.wavy_sheet(
            (length * 0.5 - 1.25, -0.24, 0.02), (1.03, 0.22, 0.0), (0.05, -0.44, 0.86),
            1.0, 1.15, 6, 0.02, "corrugated_iron", ny=1, tint=(0.82, 0.80, 0.78),
            uvo=(0.2, 0.3), skip_cells=[(0, 0), (11, 0)], dents=[(0.5, 0.75, 0.3, 0.4, -0.08)],
            edge_warp=0.05,
        )
        b.wavy_sheet(
            (-length * 0.5 + 0.8, -0.20, 0.015), (0.72, 0.30, 0.04), (0.06, 0.42, 0.72),
            0.62, 0.55, 4, 0.018, "corrugated_iron", ny=1, tint=(0.78, 0.76, 0.72),
            uvo=(0.45, 0.2), skip_cells=[(0, 0)], dents=[(0.5, 0.5, 0.35, 0.45, 0.05)],
        )
    # top batten + brace + low waling batten
    b.plank((-length * 0.5 + 0.03, -0.082, height - 0.11), (length * 0.5 - 0.03, -0.088, height - 0.14),
            0.075, 0.034, "timber", up=(0.0, -1.0, 0.0), bend=-0.02, taper_end=0.96, tint=jitter_tint(rng, 0.68, 0.84))
    b.plank((-length * 0.5 + 0.05, -0.080, 0.56), (length * 0.5 - 0.10, -0.083, 0.54), 0.058, 0.03, "timber",
            up=(0.0, -1.0, 0.0), taper_end=0.92, tint=jitter_tint(rng, 0.64, 0.78))
    b.plank((length * 0.5 - 0.2, -0.185, 0.0), (-length * 0.5 + 0.35, -0.082, 0.92), 0.075, 0.045, "timber",
            up=(0.0, -1.0, 0.0), taper_end=0.92, tint=jitter_tint(rng, 0.64, 0.8))
    # nail / washer rows along the lapped sheet edges and battens
    nail_rows = (0.18, 0.86, height - 0.16) if not broken else (0.20, height - 0.18)
    for i in range(sheet_count):
        nx = -length * 0.5 + (i + 0.5) * sheet_w
        for nz in nail_rows:
            add_nail_head(b, (nx + rng.uniform(-0.06, 0.06), -0.043 + rng.uniform(-0.01, 0.008), nz),
                          normal=(0.0, -1.0, 0.0), size=0.017, tint=(0.42, 0.30, 0.22))
    add_revet_footing_bag(b, (-0.85 if not broken else 0.65), -0.19, yaw=0.15, rng=rng)


def build_revet_corrugated_4m(b: Builder) -> None:
    b.mud_z = 0.40
    b.mud_depth = 0.44
    _corrugated_panel(b, 4.0, 1.76, 4, False, b.rng)


def build_revet_corrugated_broken_4m(b: Builder) -> None:
    b.mud_z = 0.42
    b.mud_depth = 0.46
    _corrugated_panel(b, 4.0, 1.74, 4, True, b.rng)


def build_revet_hurdle_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.40
    b.mud_depth = 0.44
    # vertical hazel stakes, uneven height/lean
    stake_xs = (-1.84, -1.10, -0.36, 0.38, 1.12, 1.84)
    for i, px in enumerate(stake_xs):
        top = 1.60 + rng.uniform(-0.10, 0.14)
        lean = rng.uniform(-0.055, 0.055)
        b.cylinder((px, 0.035, -0.06), (px + lean * 0.7, 0.035 + rng.uniform(-0.015, 0.015), top), 0.064, 0.044,
                   "timber", sides=5, caps=True, grain_u=True, tint=jitter_tint(rng, 0.68, 0.9))
    # woven rods: 8 rows weaving over/under the stakes (4-segment tubes), varied thickness/droop
    for ri in range(8):
        z0 = 0.15 + ri * 0.180 + rng.uniform(-0.022, 0.022)
        phase = ri % 2
        pts: List[Vec3] = []
        xa = -2.0 + rng.uniform(-0.02, 0.04)
        xb = 2.0 + rng.uniform(-0.04, 0.02)
        if ri == 7:
            xb = 1.25 + rng.uniform(-0.15, 0.15)
        for k in range(5):
            x = xa + (xb - xa) * (k / 4.0)
            y = (0.058 if ((k + phase) % 2 == 0) else -0.062) + rng.uniform(-0.012, 0.012)
            droop = -0.05 * math.sin(math.pi * k / 4.0) * (0.4 + 0.15 * ri)
            pts.append((x, y, z0 + droop + rng.uniform(-0.025, 0.025)))
        b.tube(pts, 0.026 + 0.007 * rng.random(), "bark", sides=3, caps=True,
               radius_end=0.018 + 0.005 * rng.random(), grain_u=True, uvo=(rng.random() * 2, rng.random() * 2),
               tint=jitter_tint(rng, 0.70, 0.94))
    # two snapped rod ends poking out near the top right
    for (p0, p1) in (((1.42, -0.03, 1.50), (1.92, -0.11, 1.55)), ((1.55, 0.02, 1.36), (1.98, 0.06, 1.30))):
        b.tube([p0, p1], 0.021, "bark", sides=3, caps=True, radius_end=0.008, grain_u=True,
               tint=jitter_tint(rng, 0.62, 0.8))
    # rear brace, foot wedge and low binder rod
    b.plank((-1.78, 0.08, 1.30), (-1.25, 0.34, 0.0), 0.07, 0.042, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.94, tint=jitter_tint(rng, 0.66, 0.8))
    b.box((1.78, -0.065, 0.06), (0.18, 0.07, 0.10), "timber",
          basis=euler_basis(0.0, 0.0, rng.uniform(-0.2, 0.2)), board=True, tint=jitter_tint(rng, 0.58, 0.74))
    add_revet_footing_bag(b, 0.62, -0.15, yaw=-0.18, rng=rng)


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
    # ---- modeled timber-lined interior (dark but readable, not a flat void) ----
    dark_line = (0.54, 0.48, 0.40)
    dark_back = (0.40, 0.35, 0.29)
    # back wall horizontal lining boards + dark backing plane
    for i in range(4):
        zc = 0.24 + i * 0.42 + rng.uniform(-0.015, 0.015)
        b.plank((-0.66, 0.415 + rng.uniform(-0.012, 0.012), zc), (0.66, 0.415 + rng.uniform(-0.012, 0.012), zc + rng.uniform(-0.02, 0.02)),
                0.455, 0.032, "timber", up=(0.0, -1.0, 0.0), taper_end=0.97, tint=dark_back, base=0.42, mud=0.35)
    b.add_face([(-0.68, 0.45, 0.0), (0.68, 0.45, 0.0), (0.68, 0.45, 1.84), (-0.68, 0.45, 1.84)], "burlap",
               colors=[(0.018, 0.016, 0.014)] * 4, smooth=False)
    # side wall lining boards inside the posts
    for side in (-1.0, 1.0):
        lx = side * 0.625
        for i in range(4):
            zc = 0.25 + i * 0.41 + rng.uniform(-0.015, 0.015)
            b.plank((lx, -0.80, zc), (lx, 0.41, zc + rng.uniform(-0.03, 0.03)), 0.43, 0.032, "timber",
                    up=(side, 0.0, 0.0), taper_end=0.96, tint=dark_line, base=0.40, mud=0.4)
        # a low rear bearer along each interior wall
        b.plank((side * 0.60, -0.78, 0.14), (side * 0.60, 0.40, 0.13), 0.065, 0.06, "timber",
                up=(side, 0.0, 0.0), tint=(0.5, 0.45, 0.37), base=0.5, mud=0.6)
    # floor boards inside the steps
    for i in range(2):
        yy = -0.16 + i * 0.30
        b.plank((-0.58, yy, 0.085), (0.58, yy, 0.075), 0.27, 0.04, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.96, tint=(0.47, 0.42, 0.34), base=0.48, mud=1.1)
    # ceiling joists under the awning
    for jy in (-0.56, -0.12, 0.32):
        b.plank((-0.63, jy, 1.775), (0.63, jy + rng.uniform(-0.02, 0.02), 1.77), 0.075, 0.065, "timber",
                up=(0.0, 0.0, 1.0), taper_end=0.96, tint=(0.46, 0.41, 0.34), base=0.5, mud=0.3)
    # interior shelf/bench plank on the left wall
    b.plank((-0.61, -0.25, 0.56), (-0.23, -0.25, 0.55), 0.20, 0.035, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.94, tint=(0.5, 0.44, 0.36), base=0.55, mud=0.6)
    # ---- timber frame ----
    for side in (-1.0, 1.0):
        x = side * 0.69
        b.plank((x, -0.83, -0.04), (x + side * 0.012, -0.83, 1.93), 0.175, 0.175, "timber", up=(0.0, 1.0, 0.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.68, 0.86))
        b.plank((x, 0.50, -0.04), (x, 0.50, 1.72), 0.15, 0.15, "timber", up=(0.0, 1.0, 0.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.60, 0.76))
        # side top beam front-to-back
        b.plank((x, -0.92, 1.76), (x, 0.56, 1.68), 0.12, 0.11, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.95, tint=jitter_tint(rng, 0.64, 0.8))
        # flanking wing boards on the outside of each post
        wx = side * 0.90
        for k in range(2):
            z0 = 0.05 + k * 0.92
            z1 = z0 + 0.86 + rng.uniform(-0.05, 0.03)
            b.plank((wx, -0.74, z0), (wx + side * rng.uniform(-0.015, 0.02), -0.74 + rng.uniform(-0.01, 0.01), z1),
                    0.23, 0.045, "timber", up=(0.0, -1.0, 0.0), taper_end=0.96,
                    tint=jitter_tint(rng, 0.66, 0.88))
        # knee brace under the lintel
        b.plank((side * 0.60, -0.95, 1.50), (side * 0.94, -0.95, 1.90), 0.085, 0.07, "timber",
                up=(0.0, -1.0, 0.0), taper_end=0.92, tint=jitter_tint(rng, 0.62, 0.78))
    # lintel + iron strap brackets + nails
    b.plank((-1.04, -0.83, 1.985), (1.04, -0.83, 1.985), 0.215, 0.19, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.96, tint=jitter_tint(rng, 0.66, 0.84))
    for side in (-1.0, 1.0):
        b.box((side * 0.69, -0.935, 1.92), (0.20, 0.018, 0.075), "timber", tint=(0.30, 0.27, 0.24), mud=0.5, base=0.8)
        for nz in (0.35, 0.95, 1.55):
            add_nail_head(b, (side * 0.69, -0.920, nz), normal=(0.0, -1.0, 0.0), size=0.022,
                          tint=(0.30, 0.27, 0.24))
    # threshold + two steps inside
    b.plank((-0.88, -0.90, 0.065), (0.88, -0.90, 0.065), 0.13, 0.12, "timber", up=(0.0, -1.0, 0.0),
            taper_end=0.96, tint=jitter_tint(rng, 0.58, 0.72), mud=1.3)
    for sy, sz in ((-0.52, 0.055), (-0.18, 0.105)):
        b.box((rng.uniform(-0.04, 0.04), sy, sz), (1.22, 0.24, 0.055), "timber",
              basis=euler_basis(0.0, 0.0, rng.uniform(-0.02, 0.02)), board=True,
              tint=jitter_tint(rng, 0.54, 0.7), mud=1.3)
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
                taper_end=0.95, tint=jitter_tint(rng, 0.58, 0.74))
    # sandbag roof weights lying on the awning slopes
    roof_bags = [
        (-0.62, -0.52, 2.205, 0.10, 0.372, False),
        (0.46, -0.55, 2.195, -0.14, 0.372, True),
        (-0.06, -0.90, 2.075, 0.05, 0.370, False),
        (-0.18, -0.12, 2.370, -0.06, 0.080, False),
    ]
    for (bx, by, bz, byaw, bpitch, btorn) in roof_bags:
        add_sandbag(b, (bx, by, bz), yaw=byaw, pitch=bpitch, length=0.60, width=0.35, height=0.19,
                    deflate=rng.uniform(0.05, 0.18), stations=4, torn_end=btorn,
                    tint=jitter_tint(rng, 0.62, 0.82), rng=rng, seam_ribbon=False)
    # ---- hanging canvas flap (drawn to the left, interior visible on the right) ----
    cols, rows_n = 6, 5
    grid: List[List[Vec3]] = []
    for r in range(rows_n):
        row_pts: List[Vec3] = []
        v = r / (rows_n - 1)
        for c in range(cols):
            u = c / (cols - 1)
            x = -0.62 + u * 0.84
            z = 1.80 - v * (1.42 - 0.24 * u)
            fold = 0.060 * math.sin(u * 9.5 + r * 0.3) * (0.35 + 0.65 * v)
            pull = 0.20 * u * (0.2 + 0.8 * v)
            y = -0.865 - fold + pull
            row_pts.append((x + 0.03 * math.sin(v * 6.0), y, z))
        grid.append(row_pts)
    _cloth_panel(b, grid, "burlap", tint=(0.72, 0.68, 0.57), uv_scale=1.0, mud=0.9, uvo=(0.17, 0.31))
    # rolled top hem tied with a cord
    b.tube([(-0.62, -0.88, 1.80), (-0.16, -0.90, 1.79), (0.26, -0.88, 1.79)], 0.028, "burlap",
           sides=5, caps=True, tint=(0.66, 0.62, 0.52), mud=0.2)
    # second short canvas curtain hanging on the right jamb, half drawn
    g2: List[List[Vec3]] = []
    for r in range(4):
        row_pts = []
        v = r / 3.0
        for c in range(3):
            u = c / 2.0
            x = 0.28 + u * 0.32
            z = 1.78 - v * (1.05 - 0.25 * u)
            fold = 0.035 * math.sin(u * 7.0 + r * 0.6) * (0.3 + 0.7 * v)
            row_pts.append((x, -0.855 - fold + 0.10 * u * v, z))
        g2.append(row_pts)
    _cloth_panel(b, g2, "burlap", tint=(0.56, 0.52, 0.43), uv_scale=1.0, mud=0.7, uvo=(0.41, 0.12))
    # ---- sandbags flanking the entrance ----
    add_sandbag(b, (-0.98, -0.98, 0.094), yaw=0.08, stations=4, rng=rng, tint=jitter_tint(rng, 0.72, 0.9))
    add_sandbag(b, (0.97, -0.99, 0.092), yaw=-0.12, stations=4, rng=rng, tint=jitter_tint(rng, 0.70, 0.88))


# --------------------------------------------------------------------------
# barbed wire / concertina belts (pure geometry, no alpha cards)
# --------------------------------------------------------------------------

def add_base_clod(
    b: Builder, x: float, y: float, radius: float = 0.10, height: float = 0.07, z: float = 0.0,
    seed: int = 0, tint: Tuple[float, float, float] = (0.48, 0.41, 0.32), sides: int = 5,
    mat: str = "steel",
) -> None:
    rng = random.Random(seed * 977 + b.seed * 31 + 7)
    rings: List[List[Vec3]] = []
    for (hz, rr) in ((0.0, 1.0), (0.55, 0.82), (1.0, 0.48)):
        ring: List[Vec3] = []
        for j in range(sides):
            ang = 2.0 * math.pi * (j + 0.3 * (hz > 0.8)) / sides
            r = radius * rr * (0.82 + 0.34 * rng.random())
            ring.append((x + math.cos(ang) * r, y + math.sin(ang) * r, z - 0.025 + hz * height + rng.uniform(-0.005, 0.006)))
        rings.append(ring)
    b.loft(rings, mat, closed_ring=True, cap_start=False, cap_end=True, smooth=False,
           tint=tint, mud=1.5, base=1.0, uvo=(rng.random() * 2.0, rng.random() * 2.0))



def add_wire_picket(
    b: Builder, x: float, y: float, lean_x: float = 0.0, lean_y: float = 0.0, height: float = 1.28,
    tint: Tuple[float, float, float] = (0.90, 0.92, 0.94), base_z: float = -0.05,
    rng: Optional[random.Random] = None, loops: int = 2, clod: bool = True, seed: int = 0,
    bend: float = 0.0, loop_rot: float = 0.0,
) -> Vec3:
    rng = rng or b.rng
    base = (x, y, base_z)
    top = (x + lean_x * height, y + lean_y * height, height)
    axis = vnorm(vsub(top, base))
    side_v = vnorm(vcross(axis, (0.0, 0.0, 1.0))) if abs(axis[2]) < 0.95 else (1.0, 0.0, 0.0)
    mid = vadd(vlerp(base, top, 0.52), vmul(side_v, bend))
    # twisted square-ish picket shaft: 5-sided, heavier at the ground, chisel tip
    b.tube([base, mid, top], 0.018, "steel", sides=5, caps=True, radius_end=0.012,
           tint=tint, base=2.0, mud=1.2)
    helper = (1.0, 0.0, 0.0) if abs(axis[0]) < 0.8 else (0.0, 1.0, 0.0)
    n1 = vnorm(vcross(axis, helper))
    n2 = vcross(axis, n1)
    # auger-style twisted lower blade ribs (two short angled fins near the ground)
    for k, frac in enumerate((0.10, 0.19)):
        c0 = vlerp(base, top, frac)
        d = 0.048
        a = vadd(vadd(c0, vmul(n1, d)), vmul(axis, 0.025))
        a2 = vadd(vsub(c0, vmul(n1, d)), vmul(axis, -0.02))
        c = vadd(c0, vmul(n2, 0.016 * (1 if k == 0 else -1)))
        b.add_face([a, a2, c], "steel", tint=tint, base=2.0, mud=1.2, smooth=False)
        b.add_face([a2, a, c], "steel", tint=tint, base=2.0, mud=1.2, smooth=False)
    # vertical wire eye loops near the top (ring planes contain the shaft axis)
    for li in range(loops):
        hz = height * (0.78 + 0.17 * li / max(loops - 1, 1)) if loops > 1 else height * 0.86
        along = (hz - base_z) / max(axis[2], 0.2)
        c = vadd(base, vmul(axis, along))
        side_dir = n1 if li % 2 == 0 else vnorm(vadd(n1, n2))
        off = vadd(vmul(side_dir, 0.034 + (0.006 if li % 2 else 0.0)),
                   vmul(n2, 0.010 * math.sin(loop_rot + li * 0.7)))
        ring_c = vadd(c, off)
        ring = []
        for pi in range(6):
            a = 2.0 * math.pi * pi / 6.0 + 0.2 * li
            ring.append(vadd(ring_c, vadd(vmul(side_dir, math.cos(a) * 0.036), vmul(axis, math.sin(a) * 0.036))))
        b.tube(ring, 0.0075, "steel", sides=3, closed=True, tint=tuple(c_ * 0.96 for c_ in tint), base=2.0)
    if clod:
        add_base_clod(b, x, y, radius=0.085, height=0.058, z=0.0, seed=seed + 3, tint=(0.42, 0.36, 0.28))
    return top


def add_concertina(
    b: Builder, x0: float, x1: float, turns: float, radius: float, z_center: float, phase: float = 0.0,
    segs_per_turn: int = 8, wire_r: float = 0.013, wobble: float = 0.13, flatten: float = 0.0,
    flatten_center: float = 0.5, flatten_width: float = 0.22, tint: Tuple[float, float, float] = (0.90, 0.92, 0.94),
    rng: Optional[random.Random] = None, sag: float = 0.05, tilt: float = 0.0, axe: float = 0.0,
    loop_jitter: float = 0.0,
) -> List[Vec3]:
    rng = rng or b.rng
    n = max(8, int(round(turns * segs_per_turn)))
    pts: List[Vec3] = []
    for i in range(n + 1):
        t = i / n
        # non-uniform pitch: coils bunch, snag and drift instead of a perfect spring
        warp_t = t + 0.015 * math.sin(2.0 * math.pi * 2.3 * t + phase * 0.7) + 0.006 * math.sin(2.0 * math.pi * 4.7 * t + phase)
        ang = phase + 2.0 * math.pi * turns * warp_t
        g = math.exp(-((t - flatten_center) / flatten_width) ** 2) * flatten
        wob = (wobble * 0.55 * math.sin(3.3 * ang + phase * 1.7)
               + wobble * 0.55 * math.sin(1.7 * ang + 2.4 * t * 2.0 * math.pi + phase)
               + loop_jitter * math.sin(7.1 * ang + 1.3))
        rr = radius * (1.0 + wob)
        # snagged / pulled-out loop bumps
        rr *= 1.0 + 0.20 * math.exp(-((t - 0.38) / 0.035) ** 2) * (1.0 if math.sin(ang) > 0 else 0.3)
        rr *= 1.0 - 0.14 * math.exp(-((t - 0.71) / 0.045) ** 2)
        x = x0 + (x1 - x0) * t + 0.045 * math.sin(2.0 * math.pi * 1.6 * t + phase * 0.9) * min(1.0, t * 6.0, (1.0 - t) * 6.0)
        if abs(tilt) > 1e-6:
            x += tilt * math.sin(ang + phase) * (0.35 + 0.65 * abs(2.0 * t - 1.0))
        if abs(axe) > 1e-6:
            x += axe * math.sin(math.pi * t) * math.sin(2.0 * math.pi * 1.4 * t + phase)
        zc = z_center - sag * math.sin(math.pi * t) ** 1.5 - 0.02 * math.sin(4.2 * t + phase)
        y = rr * math.cos(ang) * (1.0 + 0.26 * g + 0.04 * math.sin(5.0 * t + phase))
        z = zc + rr * math.sin(ang) * (1.0 - 0.58 * g)
        floor = wire_r * 0.8
        if z < floor:
            z = floor + (z - floor) * 0.12
        pts.append((x, y, z))
    b.tube(pts, wire_r, "steel", sides=3, caps=True, tint=tint, base=2.0, mud=1.1)
    return pts


def add_wire_strand(
    b: Builder, x0: float, x1: float, y: float, z0: float, z1: float, sag: float = 0.05,
    tint: Tuple[float, float, float] = (0.90, 0.92, 0.94), segments: int = 6, barbs: int = 0,
    rng: Optional[random.Random] = None, wire_r: float = 0.0105, y_wobble: float = 0.04,
    step: int = 0, y1: Optional[float] = None,
) -> List[Vec3]:
    rng = rng or b.rng
    pts: List[Vec3] = []
    y_end = y if y1 is None else y1
    for i in range(segments + 1):
        t = i / segments
        z = z0 + (z1 - z0) * t - sag * math.sin(math.pi * t) ** 1.2
        yy = y + (y_end - y) * t + y_wobble * math.sin(t * 5.0 + step)
        pts.append((x0 + (x1 - x0) * t, yy, max(z, 0.025)))
    b.tube(pts, wire_r, "steel", sides=3, caps=True, tint=tint, base=2.0, mud=1.1)
    if barbs > 0:
        for k in range(barbs):
            t = (k + 0.5 + rng.uniform(-0.28, 0.28)) / barbs
            t = max(0.02, min(0.98, t))
            seg_f = t * segments
            si = min(int(seg_f), segments - 1)
            ft = seg_f - si
            p = vlerp(pts[si], pts[si + 1], ft)
            add_barb(b, p, rng, axis_hint=vnorm(vsub(pts[si + 1], pts[si])), size=rng.uniform(0.055, 0.078))
    return pts


def add_barb(b: Builder, center: Vec3, rng: random.Random, axis_hint: Vec3 = (1.0, 0.0, 0.0), size: float = 0.07) -> None:
    ax = vnorm(axis_hint)
    helper = (0.0, 0.0, 1.0) if abs(ax[2]) < 0.85 else (0.0, 1.0, 0.0)
    u = vnorm(vcross(ax, helper))
    u = mat_vec(rot_x(rng.uniform(0.0, math.pi)), u)
    v = vcross(ax, u)
    tint = (0.88, 0.87, 0.84)
    width = 0.016
    # two crossed 3D spurs (4 tris) read as twisted barbs from any angle
    for (a_dir, b_dir) in ((u, v), (v, u)):
        tip1 = vadd(center, vmul(a_dir, size))
        tip2 = vsub(center, vmul(a_dir, size * 0.82))
        s1 = vadd(center, vmul(b_dir, width))
        s2 = vsub(center, vmul(b_dir, width))
        b.add_face([tip1, s1, tip2, s2], "steel", tint=tint, base=2.0, smooth=False)


def build_wire_picket_screw(b: Builder) -> None:
    b.mud_z = 0.34
    add_wire_picket(b, 0.0, 0.0, lean_x=0.045, lean_y=-0.01, rng=b.rng, loops=3, clod=True, bend=0.025)


def build_wire_belt_straight_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.3
    b.mud_depth = 0.34
    picks = [(-1.86, 0.06, 0.04, -0.02, 1.30), (-0.62, -0.06, -0.03, 0.02, 1.22),
             (0.62, 0.05, 0.02, -0.01, 1.28), (1.86, -0.05, -0.05, 0.01, 1.24)]
    for k, (px, py, lx, ly, ph) in enumerate(picks):
        add_wire_picket(b, px, py, lean_x=lx, lean_y=ly, height=ph, rng=rng, loops=2, seed=k, bend=rng.uniform(-0.02, 0.02))
    # five sagging straight strands at uneven heights + barbs
    strand_specs = [
        (-0.20, 0.26, 0.24, 0.055), (0.01, 0.50, 0.47, 0.055), (0.17, 0.74, 0.75, 0.065),
        (-0.13, 0.96, 0.94, 0.050), (0.06, 1.15, 1.13, 0.060),
    ]
    for si, (yy, z0, z1, sag) in enumerate(strand_specs):
        add_wire_strand(b, -1.85, 1.85, yy, z0, z1, sag=sag, tint=(0.90, 0.92, 0.94),
                        segments=6, barbs=7, rng=rng, step=si, y_wobble=0.035 + 0.01 * (si % 2))
    # two diagonal stay/tie wires and a low snagged strand
    add_wire_strand(b, -1.80, 0.55, -0.20, 0.98, 0.30, sag=0.06, segments=5, barbs=4, rng=rng,
                    step=2, wire_r=0.009, y1=0.20)
    add_wire_strand(b, 1.82, -0.55, 0.22, 1.02, 0.28, sag=0.07, segments=5, barbs=4, rng=rng,
                    step=4, wire_r=0.009, y1=-0.20)
    add_wire_strand(b, -1.5, 1.55, 0.14, 0.10, 0.12, sag=0.03, segments=7, barbs=5, rng=rng,
                    step=1, wire_r=0.009, y_wobble=0.08)
    # a short loose spring-off caught on the lower wire near the left picket
    pts = add_concertina(b, -1.55, -0.95, 1.15, 0.15, 0.20, phase=0.7, segs_per_turn=7, wire_r=0.010,
                         wobble=0.22, flatten=0.35, flatten_center=0.5, flatten_width=0.35, rng=rng, tilt=0.05)
    for k in range(4, len(pts), 6):
        add_barb(b, pts[k], rng, axis_hint=(1.0, 0.2, 0.0), size=0.06)


def build_wire_belt_concertina_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.3
    b.mud_depth = 0.36
    picks = [(-1.85, 0.24, 0.03, -0.10, 1.24), (-0.93, -0.24, -0.04, 0.09, 1.30), (0.0, 0.25, 0.02, -0.11, 1.26),
             (0.93, -0.24, 0.04, 0.10, 1.28), (1.85, 0.24, -0.03, -0.10, 1.22)]
    for k, (px, py, lx, ly, ph) in enumerate(picks):
        add_wire_picket(b, px, py, lean_x=lx, lean_y=ly, height=ph, rng=rng, loops=2, seed=k + 10,
                        loop_rot=0.5 * k, bend=rng.uniform(-0.025, 0.025))
    pts1 = add_concertina(b, -1.82, 1.82, 5.4, 0.37, 0.47, phase=0.2, segs_per_turn=10, wire_r=0.0125,
                          wobble=0.11, sag=0.065, tilt=0.035, rng=rng)
    pts2 = add_concertina(b, -1.80, 1.80, 4.6, 0.34, 0.45, phase=2.4, segs_per_turn=10, wire_r=0.0115,
                          wobble=0.12, sag=0.085, tint=(0.86, 0.88, 0.90), tilt=-0.03, rng=rng,
                          flatten=0.12, flatten_center=0.6, flatten_width=0.25)
    for k in range(3, len(pts1), 6):
        add_barb(b, pts1[k], rng, axis_hint=(1.0, 0.0, 0.0), size=rng.uniform(0.058, 0.078))
    for k in range(5, len(pts2), 7):
        add_barb(b, pts2[k], rng, axis_hint=(1.0, 0.0, 0.0), size=rng.uniform(0.055, 0.075))
    add_wire_strand(b, -1.84, 1.84, 0.02, 0.46, 0.43, sag=0.06, barbs=8, rng=rng, step=1)
    add_wire_strand(b, -1.84, 1.84, 0.24, 1.02, 1.0, sag=0.08, tint=(0.88, 0.90, 0.92), barbs=8, rng=rng, step=3)
    # snagged loop pulled out over the front-right picket
    snag_pts = [(-0.45, 0.36, 0.66), (-0.20, 0.48, 0.72), (0.06, 0.34, 0.86), (0.18, 0.18, 0.98), (0.10, 0.02, 1.01)]
    b.tube(snag_pts, 0.011, "steel", sides=3, caps=True, tint=(0.90, 0.92, 0.94), base=2.0)
    add_barb(b, vlerp(snag_pts[1], snag_pts[2], 0.4), rng, axis_hint=(1.0, 0.4, 0.0), size=0.07)


def build_wire_belt_broken_4m(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.3
    b.mud_depth = 0.36
    add_wire_picket(b, -1.86, 0.02, lean_x=0.03, lean_y=-0.01, rng=rng, loops=2, seed=21)
    add_wire_picket(b, 1.86, 0.05, lean_x=-0.36, lean_y=0.12, height=1.18, rng=rng, loops=2, seed=22, bend=0.05)
    add_wire_picket(b, 0.42, -0.20, lean_x=-0.22, lean_y=0.20, height=0.88, rng=rng, loops=2, seed=23, bend=0.04)
    pts = add_concertina(b, -1.80, 1.80, 6.2, 0.34, 0.43, phase=0.8, segs_per_turn=9, wire_r=0.012,
                         wobble=0.14, flatten=0.88, flatten_center=0.54, flatten_width=0.22, rng=rng,
                         sag=0.09, tilt=0.045)
    for k in range(4, len(pts), 7):
        add_barb(b, pts[k], rng, axis_hint=(1.0, 0.0, 0.0), size=rng.uniform(0.056, 0.078))
    add_wire_strand(b, -1.84, -0.55, -0.10, 0.90, 0.50, sag=0.09, barbs=7, rng=rng, step=1)
    # snapped strand drooping and curling to the ground
    snap = [(0.50, 0.10, 0.68), (0.80, 0.28, 0.42), (1.10, 0.20, 0.14), (1.36, -0.10, 0.05), (1.52, -0.22, 0.08)]
    b.tube(snap, 0.010, "steel", sides=3, caps=True, tint=(0.90, 0.92, 0.94), base=2.0)
    add_barb(b, snap[1], rng, axis_hint=vnorm(vsub(snap[2], snap[0])), size=0.065)
    add_barb(b, snap[2], rng, axis_hint=vnorm(vsub(snap[3], snap[1])), size=0.06)
    # tangled bent strands and cut wire curls in the gap
    for wi, (x0, y0, x1, y1, zz) in enumerate(((0.05, -0.22, 0.92, 0.16, 0.20), (0.32, 0.26, 1.28, -0.22, 0.14),
                                               (-0.2, 0.2, 0.55, -0.12, 0.30))):
        mid = ((x0 + x1) * 0.5, (y0 + y1) * 0.5 + (0.12 if wi != 1 else -0.10), zz + 0.16)
        b.tube([(x0, y0, zz + 0.34), mid, (x1, y1, zz)], 0.010, "steel", sides=3, caps=True,
               tint=(0.88, 0.90, 0.92), base=2.0)
        add_barb(b, mid, rng, axis_hint=(1.0, 0.0, 0.2), size=0.06)
    pts2 = add_concertina(b, -0.28, 1.12, 1.75, 0.26, 0.17, phase=1.1, segs_per_turn=9, wire_r=0.011,
                          wobble=0.16, flatten=0.58, flatten_center=0.5, flatten_width=0.42, rng=rng, sag=0.02)
    for k in (3, 7, 11):
        if k < len(pts2):
            add_barb(b, pts2[k], rng, axis_hint=(1.0, 0.2, 0.0), size=0.065)
    # loose cut wire curls near the kicked picket
    for ci, (cx, cy, cz, rr2) in enumerate(((1.45, 0.22, 0.06, 0.11), (-0.35, -0.30, 0.05, 0.09), (0.72, 0.34, 0.06, 0.10))):
        ring_pts = []
        for pi in range(9):
            a = 2.0 * math.pi * pi / 8.0
            ring_pts.append((cx + math.cos(a) * rr2 * (1.0 + 0.18 * math.sin(a * 2 + ci)), cy + math.sin(a) * rr2 * 1.3,
                             cz + 0.035 * pi / 8.0 + 0.02 * math.sin(a * 3 + ci)))
        b.tube(ring_pts, 0.009, "steel", sides=3, caps=True, tint=(0.88, 0.89, 0.90), base=2.0)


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


def add_half_buried_clod(
    b: Builder, x: float, y: float, size: Tuple[float, float, float], mat: str, seed: int,
    tint: Tuple[float, float, float] = (0.8, 0.78, 0.74), mud: float = 1.3, sides: int = 5,
    embed: float = 0.18, rz: Optional[float] = None,
) -> None:
    sz = size[2]
    zc = sz * (0.5 - embed * 1.9)
    c = (x, y, max(0.02, zc))
    if rz is not None:
        basis = euler_basis(0.0, 0.0, rz)
    else:
        basis = euler_basis(0.0, 0.0, 0.0)
    b.rock(c, size, mat, seed=seed, sides=sides, tint=tint, mud=mud, basis=basis)


def add_tin_can(
    b: Builder, center: Vec3, basis: Basis, radius: float = 0.045, height: float = 0.10,
    mat: str = "steel", tint: Tuple[float, float, float] = (0.86, 0.82, 0.74), mud: float = 1.1,
) -> None:
    c = transform_point((0.0, 0.0, -height * 0.5), center, basis)
    t = transform_point((0.0, 0.0, height * 0.5), center, basis)
    b.tube([c, t], radius, mat, sides=7, caps=True, radius_end=radius * 0.94, tint=tint, mud=mud)


def add_twisted_scrap(
    b: Builder, p0: Vec3, p1: Vec3, width: float, mat: str = "steel", bend: float = 0.05,
    tint: Tuple[float, float, float] = (0.82, 0.78, 0.7),
) -> None:
    b.plank(p0, p1, width, 0.012, mat, up=(0.0, 0.0, 1.0), bend=bend, bend_steps=1, taper_end=0.55,
            board=False, tint=tint, mud=1.2)


def build_crater_rim_debris_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.34
    b.mud_depth = 0.40
    # irregular debris clusters on the crater lip (gaps and bunches, not a regular ring).
    # Pieces are sunk below z=0 so they stay embedded on uneven rim slopes.
    plank_specs = [
        # (x, y, length, width, thick, z0, z1, yaw_deg, bend, kind)
        (-1.02, -1.18, 1.30, 0.19, 0.038, -0.075, 0.045, 28.0, 0.06, "snap"),
        (-0.66, -1.36, 1.05, 0.17, 0.034, -0.065, 0.075, -14.0, -0.05, "full"),
        (-1.24, -0.72, 0.92, 0.16, 0.032, -0.085, 0.020, 74.0, 0.04, "stub"),
        (1.30, 0.72, 1.38, 0.20, 0.038, -0.080, 0.055, 148.0, -0.06, "snap"),
        (1.58, 0.32, 0.96, 0.15, 0.030, -0.070, 0.030, 108.0, 0.05, "stub"),
        (0.34, 1.52, 1.22, 0.18, 0.036, -0.090, 0.025, 64.0, 0.05, "full"),
        (-0.22, 1.58, 0.88, 0.16, 0.032, -0.075, 0.050, 106.0, -0.04, "snap"),
        (-1.56, 0.34, 1.05, 0.16, 0.034, -0.080, 0.035, 164.0, 0.05, "stub"),
    ]
    for pi, (cx, cy, length, width, thick, z0, z1, yaw_deg, bend, kind) in enumerate(plank_specs):
        yaw = math.radians(yaw_deg)
        dx, dy = math.cos(yaw), math.sin(yaw)
        p0 = (cx - dx * length * 0.5, cy - dy * length * 0.5, z0)
        p1 = (cx + dx * length * 0.5, cy + dy * length * 0.5, z1)
        if kind == "snap":
            mid = vlerp(p0, p1, rng.uniform(0.42, 0.60))
            mid = (mid[0], mid[1], max(-0.05, mid[2]) + 0.045)
            b.plank(p0, mid, width, thick, "timber", up=(0.0, 0.0, 1.0), bend=bend, taper_end=0.88,
                    tint=jitter_tint(rng, 0.60, 0.82), mud=1.35)
            b.plank(mid, p1, width * 0.92, thick, "timber", up=(0.0, 0.0, 1.0), taper_start=0.88, taper_end=0.45,
                    tint=jitter_tint(rng, 0.56, 0.76), mud=1.35)
        elif kind == "stub":
            b.plank(p0, p1, width, thick, "timber", up=(0.0, 0.0, 1.0), bend=bend, taper_end=0.22,
                    tint=jitter_tint(rng, 0.60, 0.80), mud=1.35)
        else:
            b.plank(p0, p1, width, thick, "timber", up=(0.0, 0.0, 1.0), bend=bend, taper_end=0.78,
                    tint=jitter_tint(rng, 0.62, 0.84), mud=1.35)
    # leaning snapped roof beam half-sunk in the left cluster
    b.plank((-0.94, 1.10, -0.09), (-0.30, 1.36, 0.42), 0.115, 0.10, "timber", up=(0.0, 0.0, 1.0),
            bend=0.06, taper_end=0.42, tint=jitter_tint(rng, 0.56, 0.74), mud=1.2)
    b.plank((-0.30, 1.36, 0.42), (0.04, 1.48, 0.24), 0.10, 0.085, "timber", up=(0.0, 0.0, 1.0),
            taper_start=0.55, taper_end=0.18, tint=jitter_tint(rng, 0.54, 0.72), mud=1.1)
    # half-buried mud/chalk clods bunched near the timber and scattered sparsely
    clod_specs = [
        (-0.92, -1.30, (0.40, 0.32, 0.30), "mud", (0.78, 0.72, 0.64), 0.26),
        (-1.30, -0.96, (0.34, 0.44, 0.26), "mud", (0.70, 0.66, 0.60), 0.20),
        (-0.46, -1.64, (0.30, 0.26, 0.20), "mud", (0.86, 0.84, 0.78), 0.22),
        (-1.60, -0.48, (0.28, 0.24, 0.18), "mud", (0.74, 0.68, 0.60), 0.30),
        (1.46, 0.50, (0.42, 0.34, 0.30), "mud", (0.80, 0.76, 0.68), 0.18),
        (1.12, 1.08, (0.30, 0.36, 0.22), "mud", (0.72, 0.68, 0.62), 0.28),
        (1.72, 0.08, (0.26, 0.24, 0.18), "mud", (0.86, 0.84, 0.80), 0.24),
        (0.22, 1.48, (0.36, 0.30, 0.24), "mud", (0.76, 0.72, 0.66), 0.16),
        (0.78, 1.42, (0.24, 0.28, 0.17), "mud", (0.84, 0.82, 0.76), 0.26),
        (-0.22, 1.80, (0.28, 0.22, 0.17), "mud", (0.74, 0.70, 0.64), 0.22),
        (-1.78, 0.30, (0.24, 0.22, 0.16), "mud", (0.80, 0.78, 0.72), 0.30),
    ]
    for ci, (x, y, sz, m, tint, rz) in enumerate(clod_specs):
        add_half_buried_clod(b, x, y, sz, m, seed=ci + 3, tint=tint, mud=1.35, sides=5, embed=0.20, rz=rz)
    # rusted Brodie helmet pressed into the mud and a crushed tin
    hb = mat_mul(rot_z(-0.7), mat_mul(rot_x(-0.46), rot_y(0.22)))
    add_brodie_helmet(b, (1.22, -1.02, 0.052), hb, radius=0.165, tint=(0.9, 0.88, 0.82), mud=1.25)
    add_tin_can(b, (0.92, -1.24, 0.06), mat_mul(rot_z(0.8), rot_x(1.35)), 0.045, 0.11,
                tint=(0.84, 0.80, 0.72), mud=1.25)
    # twisted sheet-metal scraps half-hidden in the clods
    add_twisted_scrap(b, (-1.34, 0.86, -0.04), (-0.66, 1.14, 0.13), 0.10, bend=0.055, tint=(0.86, 0.82, 0.76))
    add_twisted_scrap(b, (0.72, 1.22, -0.05), (1.28, 0.96, 0.10), 0.085, bend=-0.045, tint=(0.80, 0.76, 0.7))
    add_twisted_scrap(b, (1.54, -0.24, -0.04), (1.82, 0.24, 0.09), 0.07, bend=0.04, tint=(0.82, 0.78, 0.72))
    # additional half-sunk clods and short debris tucked into the clusters
    for ci, (x, y, sz, tint, rz) in enumerate([
        (-0.56, -1.52, (0.32, 0.26, 0.20), (0.86, 0.84, 0.78), 0.4),
        (-1.52, -0.92, (0.26, 0.30, 0.17), (0.72, 0.68, 0.62), 0.8),
        (1.32, 0.98, (0.34, 0.28, 0.22), (0.80, 0.76, 0.68), 0.2),
        (1.02, -1.48, (0.22, 0.24, 0.15), (0.84, 0.82, 0.76), 1.1),
        (0.26, 1.28, (0.28, 0.24, 0.18), (0.74, 0.70, 0.64), 0.6),
    ]):
        add_half_buried_clod(b, x, y, sz, "mud", seed=ci + 71, tint=tint, mud=1.38, sides=5, embed=0.24, rz=rz)
    b.plank((-1.10, -0.92, -0.055), (-0.42, -0.70, 0.095), 0.16, 0.032, "timber", up=(0.0, 0.0, 1.0),
            bend=0.03, taper_end=0.40, tint=jitter_tint(rng, 0.58, 0.78), mud=1.4)
    b.plank((1.22, 0.48, -0.050), (1.62, 0.98, 0.085), 0.14, 0.030, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.30, tint=jitter_tint(rng, 0.56, 0.76), mud=1.4)
    add_tin_can(b, (-0.78, -0.98, 0.055), mat_mul(rot_z(1.7), rot_x(0.18)), 0.040, 0.095,
                tint=(0.78, 0.75, 0.68), mud=1.4)


def build_crater_rim_debris_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.30
    b.mud_depth = 0.36
    # discarded sandbags sunk into the mud in two clusters
    add_sandbag(b, (-1.16, 0.62, 0.055), yaw=0.55, pitch=0.05, deflate=0.66, stations=4,
                tint=jitter_tint(rng, 0.64, 0.80), rng=rng, mud=1.5)
    add_sandbag(b, (1.04, 0.88, 0.062), yaw=-0.82, pitch=0.08, roll=0.10, deflate=0.34, stations=4,
                torn_end=True, tint=jitter_tint(rng, 0.62, 0.78), rng=rng, mud=1.5)
    add_sandbag(b, (1.32, 0.60, 0.052), yaw=1.42, deflate=0.72, stations=3,
                tint=jitter_tint(rng, 0.58, 0.74), rng=rng, mud=1.5)
    add_sandbag(b, (0.42, 1.48, 0.058), yaw=0.18, pitch=0.04, deflate=0.50, stations=4,
                tint=jitter_tint(rng, 0.62, 0.76), rng=rng, mud=1.5)
    # canteen, mess tin, tin cans and a folded canvas scrap
    cb = mat_mul(rot_z(0.6), mat_mul(rot_x(1.30), rot_y(0.2)))
    add_canteen(b, (0.36, 1.22, 0.045), cb, rng=rng, tint=(0.92, 0.86, 0.78), mud=1.35)
    mb = mat_mul(rot_z(1.2), rot_x(0.18))
    b.box((1.42, -0.46, 0.045), (0.18, 0.13, 0.095), "steel", basis=mb, tint=(0.84, 0.82, 0.74), mud=1.4)
    b.tube([(1.34, -0.40, 0.09), (1.41, -0.45, 0.135), (1.48, -0.50, 0.09)], 0.010, "steel", sides=3,
           caps=True, tint=(0.8, 0.78, 0.7), mud=1.3)
    add_tin_can(b, (-0.62, -1.50, 0.055), mat_mul(rot_z(0.4), rot_x(1.45)), 0.042, 0.10,
                tint=(0.82, 0.78, 0.7), mud=1.4)
    add_tin_can(b, (-1.54, -0.44, 0.050), mat_mul(rot_z(2.1), rot_x(0.12)), 0.038, 0.09,
                tint=(0.74, 0.72, 0.66), mud=1.45)
    # folded flat burlap scrap under a sandbag edge
    b.plank((-0.86, -1.34, 0.018), (-0.36, -1.56, 0.030), 0.24, 0.012, "burlap", up=(0.0, 0.0, 1.0),
            bend=0.02, taper_end=0.8, board=False, tint=(0.58, 0.54, 0.44), mud=1.45)
    # twisted corrugated scrap sheets bent and half buried in clusters
    b.wavy_sheet((-1.82, -1.20, -0.035), (0.94, 0.38, 0.10), (0.10, 0.72, 0.36), 0.95, 0.82, 5, 0.02,
                 "corrugated_iron", ny=1, tint=(0.82, 0.8, 0.76), skip_cells=[(0, 0), (9, 0), (8, 0)],
                 dents=[(0.5, 0.5, 0.35, 0.4, 0.07)], edge_warp=0.05)
    b.wavy_sheet((0.72, 1.28, -0.040), (0.86, -0.22, 0.08), (0.16, 0.42, 0.42), 0.86, 0.58, 4, 0.018,
                 "corrugated_iron", ny=1, tint=(0.76, 0.74, 0.7), skip_cells=[(0, 0)],
                 dents=[(0.4, 0.5, 0.4, 0.4, -0.06)])
    b.wavy_sheet((-0.78, -1.64, -0.030), (-0.78, 0.18, 0.09), (-0.12, 0.5, 0.55), 0.78, 0.62, 4, 0.019,
                 "corrugated_iron", ny=1, tint=(0.8, 0.78, 0.74), skip_cells=[(7, 0)],
                 dents=[(0.5, 0.5, 0.4, 0.4, 0.05)])
    # stray barbed wire curl
    curl = []
    for i in range(9):
        a = 2.0 * math.pi * i / 8.0
        curl.append((1.72 + math.cos(a) * 0.16, -0.12 + math.sin(a) * 0.20, 0.035 + 0.05 * i / 8.0))
    b.tube(curl, 0.010, "steel", sides=3, caps=True, tint=(0.88, 0.89, 0.90), base=2.0, mud=1.3)
    # extra kit scraps half buried near the clusters
    add_sandbag(b, (-0.56, -0.86, 0.052), yaw=0.24, pitch=0.05, deflate=0.58, stations=3,
                tint=jitter_tint(rng, 0.58, 0.74), rng=rng, mud=1.5)
    add_sandbag(b, (-1.36, 0.14, 0.050), yaw=-0.45, deflate=0.70, stations=3,
                tint=jitter_tint(rng, 0.56, 0.72), rng=rng, mud=1.5)
    b.wavy_sheet((-1.68, 0.42, -0.030), (0.72, 0.46, 0.07), (0.08, 0.44, 0.40), 0.72, 0.52, 4, 0.017,
                 "corrugated_iron", ny=1, tint=(0.76, 0.74, 0.70), skip_cells=[(0, 0)],
                 dents=[(0.5, 0.5, 0.4, 0.4, 0.05)])
    add_tin_can(b, (-0.18, 1.22, 0.052), mat_mul(rot_z(0.5), rot_x(0.18)), 0.040, 0.095,
                tint=(0.78, 0.75, 0.68), mud=1.45)
    add_tin_can(b, (1.74, 0.72, 0.048), mat_mul(rot_z(2.4), rot_x(1.45)), 0.038, 0.09,
                tint=(0.74, 0.72, 0.66), mud=1.45)


def build_crater_rim_rubble_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.26
    b.mud_depth = 0.32
    # tumbled bricks half-sunk in three irregular clusters
    brick_specs = [
        (-1.38, -0.72, 0.028), (-1.10, -0.98, 0.020), (-0.78, -0.62, 0.045), (-1.56, -0.32, 0.015),
        (-0.52, -1.16, 0.030), (-1.02, -0.30, 0.020),
        (1.08, 0.82, 0.025), (1.36, 0.62, 0.045), (0.72, 1.02, 0.015), (1.60, 0.34, 0.030),
        (1.22, 1.12, 0.010),
        (0.02, 1.56, 0.025), (-0.36, 1.34, 0.040), (0.38, 1.68, 0.018), (-0.62, 1.58, 0.010),
        (1.52, -0.48, 0.020), (1.74, -0.18, 0.030), (-1.68, 0.68, 0.015),
    ]
    for k, (x, y, zz) in enumerate(brick_specs):
        sb = euler_basis(rng.uniform(-0.55, 0.55), rng.uniform(-0.45, 0.45), rng.uniform(0.0, 3.14))
        add_brick_unit(b, (x, y, zz), sb, rng, size=(0.235, 0.115, 0.072), jitter=0.014,
                       tint=jitter_tint(rng, 0.66, 0.94), mud=1.4)
    # broken plaster / mortar lumps and big wall chunks half buried
    chunks = [
        (-1.22, -0.46, (0.36, 0.30, 0.26), "plaster"), (-0.86, -1.28, (0.30, 0.24, 0.20), "plaster"),
        (-1.62, -0.72, (0.26, 0.22, 0.17), "plaster"), (0.96, 0.58, (0.40, 0.32, 0.24), "plaster"),
        (1.54, 0.72, (0.28, 0.24, 0.18), "plaster"), (0.54, 1.30, (0.34, 0.28, 0.22), "plaster"),
        (-0.16, 1.64, (0.30, 0.24, 0.18), "plaster"), (1.52, -0.68, (0.32, 0.26, 0.20), "plaster"),
        (-1.34, -0.94, (0.52, 0.40, 0.34), "brick"), (1.18, 0.96, (0.50, 0.42, 0.34), "brick"),
        (-0.28, 1.52, (0.42, 0.34, 0.28), "brick"),
    ]
    for ci, (x, y, sz, mat) in enumerate(chunks):
        tint = jitter_tint(rng, 0.70, 0.94) if mat == "plaster" else (0.82, 0.78, 0.74)
        add_half_buried_clod(b, x, y, sz, mat, seed=ci + 11, tint=tint, mud=1.35, sides=5, embed=0.24,
                             rz=rng.uniform(0.0, 3.14))
    # splintered timber ends poking out of the rubble
    for (x0, y0, x1, y1, z1) in [(-0.35, 1.48, -0.05, 1.86, 0.26), (1.46, -0.22, 1.82, -0.46, 0.14),
                                  (-1.48, 0.72, -1.84, 0.88, 0.12), (1.12, 0.46, 1.42, 0.26, 0.18)]:
        b.plank((x0, y0, -0.06), (x1, y1, z1), 0.11, 0.036, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.20, tint=jitter_tint(rng, 0.58, 0.78), mud=1.4)
    # denser half-sunk bricks and broken chunks filling the three clusters
    for k, (x, y, zz) in enumerate([(-1.12, -0.70, 0.018), (-0.74, -0.92, 0.024), (1.44, 0.94, 0.020),
                                    (0.92, 0.72, 0.026), (-0.08, 1.70, 0.016), (1.28, -0.36, 0.020),
                                    (0.28, 1.40, 0.030), (-1.46, 0.92, 0.014)]):
        sb = euler_basis(rng.uniform(-0.5, 0.5), rng.uniform(-0.4, 0.4), rng.uniform(0.0, 3.14))
        add_brick_unit(b, (x, y, zz), sb, rng, size=(0.235, 0.115, 0.072), jitter=0.014,
                       tint=jitter_tint(rng, 0.64, 0.92), mud=1.42)
    for ci, (x, y, sz, mat) in enumerate([
        (-1.34, -1.10, (0.28, 0.24, 0.18), "plaster"), (0.80, 1.12, (0.30, 0.26, 0.20), "plaster"),
        (1.68, 0.48, (0.26, 0.22, 0.17), "plaster"), (-0.52, 1.72, (0.34, 0.28, 0.22), "brick"),
    ]):
        add_half_buried_clod(b, x, y, sz, mat, seed=ci + 101,
                             tint=jitter_tint(rng, 0.68, 0.92) if mat == "plaster" else (0.80, 0.76, 0.72),
                             mud=1.38, sides=5, embed=0.26, rz=rng.uniform(0.0, 3.14))
    b.plank((-1.58, -0.42, -0.045), (-1.02, -0.68, 0.12), 0.10, 0.032, "timber", up=(0.0, 0.0, 1.0),
            bend=0.025, taper_end=0.32, tint=jitter_tint(rng, 0.56, 0.76), mud=1.4)


def build_debris_scatter_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.16
    b.mud_depth = 0.24
    # small half-buried clod/timber/tin scatter for crater lips and trench feet
    clods = [(-0.42, -0.12, (0.30, 0.26, 0.22), 0.2), (0.34, 0.18, (0.24, 0.30, 0.18), 0.6),
             (0.06, -0.36, (0.22, 0.20, 0.16), 1.0), (0.56, -0.20, (0.20, 0.18, 0.14), 1.4)]
    for ci, (x, y, sz, rz) in enumerate(clods):
        add_half_buried_clod(b, x, y, sz, "mud", seed=ci + 41, tint=jitter_tint(rng, 0.72, 0.9), mud=1.4,
                             sides=5, embed=0.26, rz=rz)
    b.plank((-0.66, 0.24, -0.035), (-0.16, 0.48, 0.105), 0.14, 0.032, "timber", up=(0.0, 0.0, 1.0),
            bend=0.03, taper_end=0.35, tint=jitter_tint(rng, 0.58, 0.78), mud=1.4)
    b.plank((0.22, -0.02, -0.03), (0.78, 0.28, 0.055), 0.12, 0.03, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.70, tint=jitter_tint(rng, 0.60, 0.80), mud=1.4)
    add_tin_can(b, (-0.10, 0.30, 0.045), mat_mul(rot_z(0.9), rot_x(1.40)), 0.045, 0.105,
                tint=(0.84, 0.80, 0.72), mud=1.35)
    mb = mat_mul(rot_z(-0.5), rot_x(0.2))
    b.box((0.42, -0.46, 0.036), (0.16, 0.12, 0.085), "steel", basis=mb, tint=(0.80, 0.78, 0.70), mud=1.4)
    add_twisted_scrap(b, (0.14, 0.46, -0.03), (0.54, 0.60, 0.075), 0.075, bend=0.04, tint=(0.82, 0.78, 0.72))


def build_debris_scatter_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.16
    b.mud_depth = 0.24
    brick_specs = [(-0.38, -0.18, 0.020, 0.4), (-0.10, -0.34, 0.032, 1.4), (0.30, -0.12, 0.018, 2.2),
                   (-0.50, 0.24, 0.026, 0.9), (0.06, 0.30, 0.036, 0.1), (0.44, 0.22, 0.016, 1.8),
                   (-0.16, 0.06, 0.042, 2.7)]
    for k, (x, y, zz, yaw) in enumerate(brick_specs):
        sb = euler_basis(rng.uniform(-0.4, 0.4), rng.uniform(-0.35, 0.35), yaw)
        add_brick_unit(b, (x, y, zz), sb, rng, size=(0.235, 0.115, 0.072), jitter=0.012,
                       tint=jitter_tint(rng, 0.66, 0.94), mud=1.4)
    chunks = [(-0.62, -0.44, (0.30, 0.24, 0.19)), (0.54, -0.36, (0.26, 0.24, 0.17)),
              (0.62, 0.52, (0.24, 0.20, 0.15)), (-0.24, 0.54, (0.20, 0.18, 0.13))]
    for ci, (x, y, sz) in enumerate(chunks):
        add_half_buried_clod(b, x, y, sz, "plaster", seed=ci + 57, tint=jitter_tint(rng, 0.72, 0.94), mud=1.35,
                             sides=5, embed=0.26, rz=rng.uniform(0.0, 3.14))
    b.plank((-0.72, 0.08, -0.04), (-0.18, 0.32, 0.095), 0.105, 0.03, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.28, tint=jitter_tint(rng, 0.58, 0.78), mud=1.4)
    b.plank((0.36, 0.02, -0.035), (0.74, -0.12, 0.060), 0.09, 0.028, "timber", up=(0.0, 0.0, 1.0),
            taper_end=0.5, tint=jitter_tint(rng, 0.6, 0.8), mud=1.4)


# --------------------------------------------------------------------------
# shattered orchard trees (bark shell + pale splintered heartwood, charred breaks)
# --------------------------------------------------------------------------

def _avg_ring(ring: Sequence[Vec3]) -> Vec3:
    n = len(ring)
    return (sum(p[0] for p in ring) / n, sum(p[1] for p in ring) / n, sum(p[2] for p in ring) / n)


def _scale_ring(ring: Sequence[Vec3], cx: float, cy: float, s: float, z_off: float = 0.0,
                wobble: float = 0.0, rng: Optional[random.Random] = None) -> List[Vec3]:
    out: List[Vec3] = []
    for p in ring:
        k = s * (1.0 + (rng.uniform(-wobble, wobble) if (rng is not None and wobble > 0.0) else 0.0))
        z = p[2] + z_off + (rng.uniform(-0.015, 0.015) if rng is not None else 0.0)
        out.append((cx + (p[0] - cx) * k, cy + (p[1] - cy) * k, z))
    return out


def _trunk_shell(
    b: Builder, centers: List[Vec3], radii: List[float], sides: int, rng: random.Random,
    jag_profile: List[float], split_col: Optional[int] = None, char: float = 0.0,
    lobe_amp: float = 0.0, lobes: int = 5, tint: Tuple[float, float, float] = (0.96, 0.93, 0.88),
    mud: float = 1.0, uv_scale: float = 1.0, char_start: float = 0.25, seed: int = 0,
) -> List[List[Vec3]]:
    phase = rng.uniform(0.0, 0.6)
    n = len(centers)
    rings: List[List[Vec3]] = []
    color_mul: List[float] = []
    for i, (c, r0) in enumerate(zip(centers, radii)):
        t = i / max(n - 1, 1)
        edge = max(0.0, t - char_start) / max(1e-4, 1.0 - char_start)
        ring: List[Vec3] = []
        for j in range(sides):
            ang = phase + 2.0 * math.pi * j / sides
            r = r0 * (1.0 + 0.055 * rng.uniform(-1.0, 1.0))
            if lobe_amp > 0.0 and i <= 2:
                w = (1.0, 0.48, 0.14)[i]
                lobe = 0.5 + 0.5 * math.cos(lobes * (ang - phase * 0.7) + 0.5)
                r *= 1.0 + lobe_amp * w * (lobe ** 1.6)
            split_d = 99
            if split_col is not None and i >= max(1, n // 3):
                split_d = min((j - split_col) % sides, (split_col - j) % sides)
                if split_d == 0:
                    r *= 1.0 - 0.26 * (t ** 0.7)
                elif split_d == 1:
                    r *= 1.0 - 0.11 * (t ** 0.7)
            z = c[2] + (jag_profile[j] if i == n - 1 else 0.0)
            if i == n - 1:
                r *= 0.95
            p = (c[0] + math.cos(ang) * r, c[1] + math.sin(ang) * r, z)
            ring.append(p)
            m = 1.0
            if char > 0.0:
                nz = value_noise((p[0] * 2.4, p[1] * 2.4, p[2] * 1.3), seed + 3)
                m *= 1.0 - char * (edge ** 1.5) * (0.62 + 0.38 * nz)
            if split_d == 0:
                m *= 0.68
            elif split_d == 1:
                m *= 0.86
            if i == 0:
                m *= 0.80
            if i == n - 1:
                m *= 0.90
            color_mul.append(max(0.25, m))
        rings.append(ring)
    b.loft(rings, "bark", closed_ring=True, cap_start=False, cap_end=False, smooth=True,
           tint=tint, mud=mud, uv_scale=uv_scale, color_mul=color_mul)
    return rings


def _hollow_break_cap(
    b: Builder, top_ring: List[Vec3], rng: random.Random, sides: int, hollow_depth: float = 0.45,
    rim_scale: float = 0.78, deep_scale: float = 0.48, rim_tint: Tuple[float, float, float] = (0.88, 0.84, 0.74),
    wall_tint: Tuple[float, float, float] = (0.34, 0.29, 0.22), deep_tint: Tuple[float, float, float] = (0.14, 0.12, 0.10),
    mud: float = 0.35, outer_rim: bool = True, deep_z_off: float = 0.0,
) -> Tuple[List[Vec3], List[Vec3]]:
    cx, cy, cz = _avg_ring(top_ring)
    inner = _scale_ring(top_ring, cx, cy, rim_scale, z_off=-0.015, wobble=0.02, rng=rng)
    deep = _scale_ring(top_ring, cx, cy, deep_scale, z_off=-(hollow_depth + 0.015) + deep_z_off, wobble=0.08, rng=rng)
    n = sides
    # rim thickness (broken pale wood wall)
    if outer_rim:
        for j in range(n):
            j2 = (j + 1) % n
            pts = [top_ring[j], top_ring[j2], inner[j2], inner[j]]
            uvs = [(p[0] / 0.8, p[1] / 0.8) for p in pts]
            b.add_face(pts, "timber", uvs=[(u, v) for u, v in uvs], tint=rim_tint, mud=mud, smooth=False, base=0.95)
    # inner dark hollow wall
    for j in range(n):
        j2 = (j + 1) % n
        pts = [inner[j], inner[j2], deep[j2], deep[j]]
        uvs = [(p[2] / 0.8, (j / n) * 0.8) for p in pts]
        b.add_face(pts, "timber", uvs=uvs, tint=wall_tint, mud=mud * 0.6, smooth=False, base=0.72)
    # deep dark bottom
    uvs = [(p[0] / 0.8 + 0.2, p[1] / 0.8 + 0.2) for p in deep]
    b.add_face(deep, "timber", uvs=uvs, tint=deep_tint, mud=0.1, smooth=False, base=0.55)
    return inner, deep


def _add_shard(
    b: Builder, base: Vec3, direction: Vec3, length: float, width: float, thick: float, rng: random.Random,
    tint: Tuple[float, float, float] = (0.90, 0.85, 0.74), bend: float = 0.05, mud: float = 0.25,
    mat: str = "timber", up_hint: Optional[Vec3] = None, taper_end: float = 0.06,
) -> None:
    d = vnorm(direction)
    if up_hint is None:
        radial = vnorm((base[0], base[1], 0.0)) if (abs(base[0]) + abs(base[1])) > 1e-4 else (1.0, 0.0, 0.0)
        up = radial if abs(vdot(radial, d)) < 0.9 else (0.0, 1.0, 0.0)
    else:
        up = up_hint
    p0 = vadd(base, vmul(d, -0.03))
    p1 = vadd(base, vmul(d, length))
    b.plank(p0, p1, width, thick, mat, up=up, taper_start=0.9, taper_end=taper_end,
            bend=bend if abs(bend) > 1e-5 else 0.0, bend_steps=1, tint=tint, mud=mud, base=0.92)


def _add_roots(
    b: Builder, rng: random.Random, count: int, base_z: float, radius: float, length_range: Tuple[float, float],
    sides: int = 4, start_phase: float = 0.3, tint: Tuple[float, float, float] = (0.82, 0.8, 0.76),
    lobes: int = 5, mud: float = 1.2, surface_roots: int = 2,
) -> None:
    angles: List[float] = []
    base_ang = start_phase + rng.uniform(-0.2, 0.2)
    for k in range(count):
        ang = base_ang + k * (2.0 * math.pi / count) + rng.uniform(-0.45, 0.45)
        angles.append(ang)
        length = rng.uniform(*length_range) * rng.uniform(0.72, 1.08)
        ca, sa = math.cos(ang), math.sin(ang)
        # buttress root emerging from the trunk base and mostly hugging the ground
        p0 = (ca * radius * 0.42, sa * radius * 0.42, base_z + 0.20 + rng.uniform(-0.03, 0.04))
        p1 = (ca * (radius * 0.88 + length * 0.30) - sa * rng.uniform(-0.10, 0.10),
              sa * (radius * 0.88 + length * 0.30) + ca * rng.uniform(-0.10, 0.10),
              base_z + 0.050 + rng.uniform(-0.02, 0.02))
        p2 = (ca * (radius * 0.96 + length * 0.68), sa * (radius * 0.96 + length * 0.68), base_z - 0.010)
        p3 = (ca * (radius * 0.92 + length), sa * (radius * 0.92 + length), base_z - 0.085)
        r0 = rng.uniform(0.070, 0.105) * (0.85 + radius * 0.35)
        b.tube([p0, p1, p2, p3], r0, "bark", sides=sides, caps=True, radius_end=0.022, grain_u=True,
               tint=jitter_tint(rng, 0.64, 0.84), mud=mud)
    for k in range(surface_roots):
        ang = angles[(k * 2 + 1) % max(len(angles), 1)] + rng.uniform(-0.35, 0.35)
        length = rng.uniform(length_range[0] * 0.65, length_range[1] * 0.90)
        ca, sa = math.cos(ang), math.sin(ang)
        p0 = (ca * radius * 0.55, sa * radius * 0.55, base_z + 0.11)
        p1 = (ca * (radius * 0.9 + length * 0.45) - sa * 0.10, sa * (radius * 0.9 + length * 0.45) + ca * 0.08, base_z + 0.025)
        p2 = (ca * (radius * 0.9 + length) + sa * 0.12, sa * (radius * 0.9 + length) - ca * 0.10, base_z - 0.065)
        b.tube([p0, p1, p2], 0.040, "bark", sides=4, caps=True, radius_end=0.014, grain_u=True,
               tint=jitter_tint(rng, 0.62, 0.82), mud=1.3)


def _add_stub(
    b: Builder, origin: Vec3, direction: Vec3, length: float, r0: float, r1: float, rng: random.Random,
    sides: int = 5, tint: Tuple[float, float, float] = (0.86, 0.84, 0.8), bend: float = 0.05,
    collar: bool = True, mud: float = 0.4,
) -> None:
    d = vnorm(direction)
    n1 = vnorm(vcross(d, (0.0, 0.0, 1.0) if abs(d[2]) < 0.85 else (1.0, 0.0, 0.0)))
    n2 = vcross(d, n1)
    if collar:
        c0 = vsub(origin, vmul(d, min(0.09, length * 0.22)))
        c1 = vadd(origin, vmul(d, min(0.17, length * 0.34)))
        b.tube([c0, vadd(c1, vmul(n1, 0.012))], r0 * 1.38, "bark", sides=sides + 1, caps=True,
               radius_end=r0 * 1.02, grain_u=True, tint=jitter_tint(rng, 0.72, 0.88), mud=mud)
    p1 = vadd(vadd(origin, vmul(d, length * 0.55)), vmul(n1, bend))
    p2 = vadd(origin, vmul(d, length))
    b.tube([origin, p1, p2], r0, "bark", sides=sides, caps=True, radius_end=r1, grain_u=True, tint=tint, mud=mud)
    # torn pale splinters at the broken tip (short irregular tapered tubes)
    for k in range(3):
        dir2 = vnorm(vadd(d, vadd(vmul(n1, rng.uniform(-0.45, 0.45)), vmul(n2, rng.uniform(-0.45, 0.45)))))
        lp = max(0.05, length * rng.uniform(0.12, 0.28) * (1.0 - 0.22 * k))
        q0 = vadd(p2, vmul(dir2, -0.025))
        q1 = vadd(p2, vmul(dir2, lp))
        b.tube([q0, q1], r1 * 0.88, "timber", sides=3, caps=True, radius_end=0.004, grain_u=True,
               tint=(0.88, 0.84, 0.74), mud=0.2)


def _jag_profile(sides: int, rng: random.Random, lo: float, hi: float, peaks: int = 3) -> List[float]:
    prof: List[float] = []
    phase = rng.uniform(0.0, 2.0 * math.pi)
    heights = [rng.uniform(0.55, 1.0) for _ in range(peaks)]
    for j in range(sides):
        ang = 2.0 * math.pi * j / sides
        base = 0.35 + 0.65 * max(0.0, math.sin(peaks * ang * 0.5 + phase) ** 2)
        v = lo + (hi - lo) * base * rng.uniform(0.75, 1.05)
        prof.append(v)
    return prof


def _shatter_shards(
    b: Builder, top_ring: List[Vec3], rng: random.Random, specs: List[Tuple[int, float, float, float, float]],
    tint: Tuple[float, float, float] = (0.90, 0.85, 0.74), mud: float = 0.25,
) -> None:
    # specs: (ring_index, radial_out, length, width, thick)
    n = len(top_ring)
    for (ri, radial, length, width, thick) in specs:
        base = top_ring[ri % n]
        out = vnorm((base[0], base[1], 0.0)) if (abs(base[0]) + abs(base[1])) > 1e-4 else (1.0, 0.0, 0.0)
        direction = vnorm(vadd((out[0] * radial, out[1] * radial, 1.0), (rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), 0.0)))
        _add_shard(b, base, direction, length, width, thick, rng, tint=tint,
                   bend=rng.uniform(-0.09, 0.09), mud=mud, up_hint=out)


def build_tree_stump_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.5
    b.mud_depth = 0.48
    sides = 12
    centers = [(0.0, 0.0, -0.10), (0.015, 0.01, 0.20), (0.02, -0.01, 0.44), (0.03, 0.0, 0.56)]
    radii = [0.42, 0.32, 0.29, 0.265]
    jag = _jag_profile(sides, rng, 0.03, 0.22, peaks=3)
    split_col = rng.randrange(sides)
    shell = _trunk_shell(b, centers, radii, sides, b.rng, jag, split_col=split_col, char=0.42,
                         lobe_amp=0.30, lobes=5, tint=(0.95, 0.92, 0.88), mud=1.1, seed=11)
    top = shell[-1]
    inner, _ = _hollow_break_cap(b, top, rng, sides, hollow_depth=0.40, rim_tint=(0.86, 0.82, 0.72),
                                 wall_tint=(0.30, 0.26, 0.20), mud=0.6)
    _shatter_shards(b, top, rng, [
        (split_col, 0.25, 0.30, 0.115, 0.06),
        ((split_col + 3) % sides, 0.55, 0.42, 0.095, 0.055),
        ((split_col + 7) % sides, -0.15, 0.20, 0.125, 0.05),
        ((split_col + 9) % sides, 0.35, 0.27, 0.085, 0.045),
    ], mud=0.3)
    # pale splinters from the hollow heart
    _add_shard(b, inner[1], (0.08, 0.02, 1.0), 0.36, 0.090, 0.050, rng, tint=(0.88, 0.84, 0.74), bend=0.06, mud=0.2)
    _add_shard(b, inner[6], (-0.05, 0.06, 1.0), 0.25, 0.070, 0.045, rng, tint=(0.84, 0.80, 0.70), bend=-0.05, mud=0.2)
    _add_roots(b, rng, 4, 0.0, 0.31, (0.30, 0.50), start_phase=0.3, tint=(0.8, 0.78, 0.74), lobes=5, surface_roots=0)


def build_tree_trunk_shattered_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.6
    b.mud_depth = 0.55
    sides = 14
    centers = [(0.0, 0.0, -0.12), (0.015, 0.01, 0.30), (0.05, 0.0, 0.80), (0.065, -0.03, 1.32),
               (0.09, -0.045, 1.80), (0.115, -0.03, 2.22), (0.125, -0.015, 2.56), (0.13, 0.0, 2.74)]
    radii = [0.44, 0.34, 0.305, 0.285, 0.262, 0.238, 0.216, 0.198]
    jag = _jag_profile(sides, rng, 0.05, 0.42, peaks=4)
    split_col = rng.randrange(sides)
    shell = _trunk_shell(b, centers, radii, sides, b.rng, jag, split_col=split_col, char=0.58,
                         lobe_amp=0.30, lobes=5, tint=(0.96, 0.93, 0.88), mud=1.05, seed=17, uv_scale=1.0)
    top = shell[-1]
    inner, _ = _hollow_break_cap(b, top, rng, sides, hollow_depth=0.62, rim_tint=(0.88, 0.83, 0.72),
                                 wall_tint=(0.32, 0.27, 0.20), mud=0.35)
    _shatter_shards(b, top, rng, [
        (split_col, 0.28, 0.62, 0.150, 0.075),
        ((split_col + 2) % sides, 0.50, 0.74, 0.120, 0.070),
        ((split_col + 5) % sides, 0.18, 0.40, 0.155, 0.065),
        ((split_col + 8) % sides, 0.40, 0.54, 0.105, 0.060),
        ((split_col + 11) % sides, -0.08, 0.34, 0.130, 0.055),
    ], mud=0.25)
    # pale core splinters rising from inside the hollow
    _add_shard(b, inner[2], (0.10, 0.03, 1.0), 0.52, 0.115, 0.065, rng, tint=(0.90, 0.85, 0.74), bend=0.08, mud=0.2)
    _add_shard(b, inner[8], (-0.04, 0.08, 1.0), 0.38, 0.090, 0.055, rng, tint=(0.86, 0.81, 0.70), bend=-0.06, mud=0.2)
    # broken branch stubs with bark collars
    _add_stub(b, (0.26, -0.03, 1.62), (1.0, -0.25, 0.30), 0.52, 0.076, 0.044, rng, sides=5,
              tint=(0.86, 0.84, 0.8), bend=0.05)
    _add_stub(b, (-0.15, -0.22, 2.08), (-0.72, -0.55, 0.32), 0.44, 0.066, 0.038, rng, sides=5,
              tint=(0.84, 0.82, 0.78), bend=-0.04)
    _add_stub(b, (0.10, 0.22, 2.42), (0.35, 0.82, 0.34), 0.38, 0.054, 0.032, rng, sides=5,
              tint=(0.82, 0.80, 0.76), bend=0.03)
    _add_roots(b, rng, 5, 0.0, 0.33, (0.36, 0.60), start_phase=0.25, tint=(0.82, 0.80, 0.76), lobes=5, surface_roots=1)


def build_tree_trunk_leaning_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.56
    b.mud_depth = 0.52
    sides = 12
    centers = [(0.0, 0.0, -0.12), (0.10, 0.02, 0.28), (0.28, 0.06, 0.82), (0.46, 0.10, 1.34),
               (0.62, 0.13, 1.80), (0.76, 0.15, 2.12), (0.86, 0.17, 2.34)]
    radii = [0.40, 0.31, 0.28, 0.25, 0.222, 0.196, 0.176]
    jag = _jag_profile(sides, rng, 0.04, 0.34, peaks=3)
    split_col = rng.randrange(sides)
    shell = _trunk_shell(b, centers, radii, sides, b.rng, jag, split_col=split_col, char=0.44,
                         lobe_amp=0.28, lobes=5, tint=(0.94, 0.91, 0.86), mud=1.05, seed=23)
    top = shell[-1]
    inner, _ = _hollow_break_cap(b, top, rng, sides, hollow_depth=0.44, rim_tint=(0.86, 0.81, 0.71),
                                 wall_tint=(0.30, 0.26, 0.20), mud=0.35)
    _shatter_shards(b, top, rng, [
        (split_col, 0.28, 0.46, 0.125, 0.060),
        ((split_col + 3) % sides, 0.46, 0.58, 0.095, 0.055),
        ((split_col + 7) % sides, 0.10, 0.30, 0.115, 0.050),
        ((split_col + 10) % sides, 0.30, 0.40, 0.080, 0.045),
    ], mud=0.25)
    _add_shard(b, inner[3], (0.10, 0.04, 1.0), 0.34, 0.085, 0.050, rng, tint=(0.88, 0.84, 0.73), bend=0.06, mud=0.2)
    _add_stub(b, (0.30, 0.05, 1.14), (-0.5, 0.85, 0.32), 0.44, 0.062, 0.038, rng, sides=5, bend=0.04)
    _add_stub(b, (0.58, 0.12, 1.72), (0.55, -0.75, 0.24), 0.38, 0.052, 0.032, rng, sides=5, bend=-0.03)
    _add_roots(b, rng, 4, 0.0, 0.31, (0.30, 0.52), start_phase=0.15, tint=(0.8, 0.78, 0.74), lobes=5, surface_roots=1)


def build_tree_log_fallen_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.36
    b.mud_depth = 0.38
    sides = 10
    xs = [-2.05, -1.62, -1.12, -0.55, 0.06, 0.66, 1.22, 1.70, 2.02]
    radii = [0.265, 0.285, 0.278, 0.262, 0.250, 0.232, 0.214, 0.196, 0.176]
    phase = rng.uniform(0.0, 0.4)
    rings: List[List[Vec3]] = []
    for i, (x, r) in enumerate(zip(xs, radii)):
        yc = 0.16 * math.sin(i * 0.75 + 0.3) - 0.05
        zc = r * 0.86 + 0.015
        ring: List[Vec3] = []
        for j in range(sides):
            ang = phase + 2.0 * math.pi * j / sides
            rr = r * (1.0 + 0.075 * rng.uniform(-1.0, 1.0))
            if i == 0:
                rr *= 1.0 + 0.22 * (0.5 + 0.5 * math.cos(4.0 * (ang - phase) + 0.4)) ** 1.5
            ring.append((x, yc + math.cos(ang) * rr, zc + math.sin(ang) * rr))
        rings.append(ring)
    # end cap at root end (bark) - slight ragged edge
    b.loft(rings, "bark", closed_ring=True, cap_start=True, cap_end=False, smooth=True,
           tint=(0.95, 0.93, 0.9), mud=1.05)
    # hollow jagged break at +X end
    end_ring = rings[-1]
    ex = sum(p[0] for p in end_ring) / sides
    ey = sum(p[1] for p in end_ring) / sides
    ez = sum(p[2] for p in end_ring) / sides
    jagged_end: List[Vec3] = []
    for j, p in enumerate(end_ring):
        k = 0.86 + 0.10 * rng.uniform(-1.0, 1.0)
        jagged_end.append((p[0] + rng.uniform(0.02, 0.12), ey + (p[1] - ey) * k, ez + (p[2] - ez) * k))
    # rim bridge + hollow well along X: construct rings perpendicular to X in local coordinates
    # outer rim = jagged_end; inner rim scaled towards (ey,ez); deep ring deeper inside -X
    inner_rim = [(p[0], ey + (p[1] - ey) * 0.78, ez + (p[2] - ez) * 0.78) for p in jagged_end]
    deep_ring = [(p[0] - 0.45, ey + (p[1] - ey) * 0.50, ez + (p[2] - ez) * 0.50) for p in jagged_end]
    for j in range(sides):
        j2 = (j + 1) % sides
        # rim thickness faces (pale timber) facing mostly +X/outward
        pts = [jagged_end[j], inner_rim[j], inner_rim[j2], jagged_end[j2]]
        b.add_face(pts, "timber", uvs=[(p[0] / 0.8, p[2] / 0.8) for p in pts], tint=(0.88, 0.83, 0.72),
                   mud=0.35, smooth=False, base=0.95)
        ptw = [inner_rim[j], deep_ring[j], deep_ring[j2], inner_rim[j2]]
        b.add_face(ptw, "timber", uvs=[(p[0] / 0.8, p[2] / 0.8) for p in ptw], tint=(0.32, 0.27, 0.20),
                   mud=0.15, smooth=False, base=0.72)
    b.add_face(list(reversed(deep_ring)), "timber", uvs=[(p[1] / 0.8, p[2] / 0.8) for p in reversed(deep_ring)],
               tint=(0.14, 0.12, 0.10), smooth=False, base=0.55)
    # long splinters extending out of the break along +X
    shard_specs = [(0, 0.22, 0.62, 0.10, 0.055), (3, 0.96, 0.86, 0.085, 0.05), (5, -0.10, 0.44, 0.12, 0.055),
                   (7, 0.52, 0.66, 0.075, 0.045), (9, 0.05, 0.36, 0.09, 0.045)]
    for (ri, radial, length, width, thick) in shard_specs:
        base = jagged_end[ri % sides]
        out_y = (base[1] - ey)
        out_z = (base[2] - ez)
        direction = vnorm((1.0, out_y * 1.2 + radial * 0.08, out_z * 1.2 + 0.03 + radial * 0.05))
        up = vnorm((0.0, out_y, out_z + 0.2)) if (abs(out_y) + abs(out_z)) > 1e-4 else (0.0, 0.0, 1.0)
        _add_shard(b, base, direction, length, width, thick, rng, tint=(0.88, 0.83, 0.72),
                   bend=rng.uniform(-0.07, 0.07), mud=0.35, up_hint=up)
    # branch stubs on the upward face
    _add_stub(b, (0.50, -0.10, 0.47), (0.28, 0.42, 0.86), 0.55, 0.060, 0.034, rng, sides=5, bend=0.04)
    _add_stub(b, (-0.74, 0.02, 0.47), (-0.28, -0.55, 0.78), 0.48, 0.052, 0.030, rng, sides=5, bend=-0.03)
    _add_stub(b, (1.35, -0.02, 0.38), (0.58, 0.22, 0.74), 0.44, 0.046, 0.026, rng, sides=5, bend=0.03)
    # ragged root-end splinter cluster at -X
    _add_shard(b, rings[0][2], (-1.0, 0.12, 0.28), 0.30, 0.075, 0.05, rng, tint=(0.80, 0.76, 0.66), bend=0.05, mud=0.6)


def build_tree_branches_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.34
    b.mud_depth = 0.32
    for k in range(8):
        ang = rng.uniform(0.0, 2.0 * math.pi)
        length = rng.uniform(0.85, 1.75)
        sx, sy = math.cos(ang) * 0.26, math.sin(ang) * 0.20
        dx, dy = math.cos(ang + rng.uniform(-0.8, 0.8)), math.sin(ang + rng.uniform(-0.8, 0.8))
        px, py = -dy, dx
        r0 = rng.uniform(0.032, 0.048)
        pts: List[Vec3] = []
        for i in range(5):
            t = i / 4.0
            bend = math.sin(t * math.pi) * rng.uniform(-0.22, 0.22)
            x = sx + dx * length * t + px * bend
            y = sy + dy * length * t + py * bend
            z = 0.035 + max(0.0, 0.28 * math.sin(t * math.pi * 0.85) - 0.10 * t) + rng.uniform(-0.02, 0.02)
            if i == 0:
                z = 0.028
            if i == 4:
                z = max(0.04, z - 0.05)
            pts.append((x, y, max(0.022, z)))
        b.tube(pts, r0, "bark", sides=5, caps=True, radius_end=0.013, grain_u=True,
               tint=jitter_tint(rng, 0.72, 0.92), mud=1.25)
        # knuckle/collar near the thick end
        p0k = vlerp(pts[0], pts[1], 0.15)
        p1k = vlerp(pts[0], pts[1], 0.42)
        b.tube([p0k, p1k], r0 * 1.34, "bark", sides=5, caps=True, radius_end=r0 * 1.02, grain_u=True,
               tint=jitter_tint(rng, 0.68, 0.86), mud=1.1)
        # pale broken splinter at the tip
        tip_dir = vnorm(vsub(pts[4], pts[3]))
        b.tube([pts[4], vadd(pts[4], vmul(tip_dir, rng.uniform(0.05, 0.14)))], 0.012, "timber", sides=3,
               caps=True, radius_end=0.002, tint=(0.86, 0.82, 0.72), mud=0.4)
        if k % 2 == 0:
            base = pts[2]
            tw_dx, tw_dy = dy * 0.9 + 0.15, -dx * 0.9
            pts2 = [base, vadd(base, (tw_dx * 0.26, tw_dy * 0.26, 0.14)),
                    vadd(base, (tw_dx * 0.44, tw_dy * 0.44, 0.24))]
            b.tube(pts2, r0 * 0.58, "bark", sides=4, caps=True, radius_end=0.010, grain_u=True,
                   tint=jitter_tint(rng, 0.7, 0.88), mud=0.9)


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
    thickness: float = 0.030, profile: Optional[List[Tuple[float, float]]] = None,
    opening: Optional[Tuple[float, float, float, float]] = None,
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
            th = thickness + rng.uniform(-0.007, 0.012)
            if face == "front":
                py1, py2 = -depth * 0.5 - th, -depth * 0.5 + 0.004
            else:
                py1, py2 = depth * 0.5 - 0.004, depth * 0.5 + th
            if face == "front":
                yy0 = py1 + rng.uniform(-0.01, 0.008)
                yy1 = py2
            else:
                yy0 = py1
                yy1 = py2 + rng.uniform(-0.008, 0.01)
            # clip the cell to the solid wall silhouette / window opening so no plaster floats
            if profile is not None:
                ok = True
                for (qx, qz) in ((cx0, cz0), (cx1, cz0), (cx1, cz1), (cx0, cz1), ((cx0 + cx1) * 0.5, (cz0 + cz1) * 0.5)):
                    if qx < -0.01 or qx > length_total + 0.01 or qz < 0.02 or qz > _wall_top_at(profile, qx) - 0.004:
                        ok = False
                        break
                    if opening is not None:
                        ox0, ox1, oz0, oz1 = opening
                        if ox0 < qx < ox1 and oz0 < qz < oz1:
                            ok = False
                            break
                if not ok:
                    continue
            local = _box_local(cx0, cx1, yy0, yy1, cz0, cz1)
            # chip all four outer corners for a ragged plaster edge
            local[4] = (local[4][0] + rng.uniform(-0.025, 0.025), local[4][1], local[4][2] + rng.uniform(-0.02, 0.012))
            local[5] = (local[5][0] + rng.uniform(-0.025, 0.025), local[5][1], local[5][2] + rng.uniform(-0.02, 0.012))
            local[0] = (local[0][0] + rng.uniform(-0.022, 0.022), local[0][1], local[0][2] + rng.uniform(-0.012, 0.018))
            local[1] = (local[1][0] + rng.uniform(-0.022, 0.022), local[1][1], local[1][2] + rng.uniform(-0.012, 0.018))
            skip = ("+y",) if face == "front" else ("-y",)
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


def _local_pt(basis: Basis, origin: Vec3, p: Vec3) -> Vec3:
    return transform_point(p, origin, basis)


def _wall_beam(
    b: Builder, basis: Basis, origin: Vec3, p0: Vec3, p1: Vec3, width: float, thick: float,
    rng: random.Random, bend: float = 0.0, taper_end: float = 0.85, tint: Optional[Tuple[float, float, float]] = None,
) -> None:
    up = mat_vec(basis, (0.0, 0.0, 1.0))
    b.plank(_local_pt(basis, origin, p0), _local_pt(basis, origin, p1), width, thick, "timber",
            up=up, bend=bend, bend_steps=1 if abs(bend) > 1e-5 else 1, taper_end=taper_end,
            tint=tint or jitter_tint(rng, 0.58, 0.78), mud=1.0)


def _protruding_bricks(
    b: Builder, basis: Basis, origin: Vec3, rng: random.Random,
    specs: List[Tuple[float, float, float, float, float, float]],
) -> None:
    # specs: (local_x, local_y_face, local_z, yaw, tilt, size_scale)
    for (lx, ly, lz, yaw, tilt, sc) in specs:
        sb = mat_mul(basis, euler_basis(rng.uniform(-0.15, 0.15) + tilt, rng.uniform(-0.12, 0.12), yaw))
        c = transform_point((lx, ly, lz), origin, basis)
        add_brick_unit(b, c, sb, rng, size=(0.235 * sc, 0.108 * sc, 0.072 * sc), jitter=0.012,
                       tint=jitter_tint(rng, 0.68, 0.96), mud=1.05)


def _wall_cavity(
    b: Builder, basis: Basis, origin: Vec3, depth: float, face: str, lx: float, lz: float,
    w: float, h: float, rng: random.Random,
) -> None:
    y = -depth * 0.5 - 0.004 if face == "front" else depth * 0.5 + 0.004
    pts = [
        transform_point((lx - w * 0.5, y, lz), origin, basis),
        transform_point((lx + w * 0.5, y, lz), origin, basis),
        transform_point((lx + w * 0.42, y, lz + h), origin, basis),
        transform_point((lx - w * 0.45, y, lz + h), origin, basis),
    ]
    if face != "front":
        pts = list(reversed(pts))
    dark = (0.11 + rng.uniform(-0.02, 0.02), 0.085, 0.065)
    b.add_face(pts, "brick", colors=[dark] * 4, smooth=False)


def _wall_top_at(profile: List[Tuple[float, float]], x: float) -> float:
    for (xe, th) in profile:
        if x <= xe + 1e-6:
            return max(BRICK_COURSE * 2.0, round(th / BRICK_COURSE) * BRICK_COURSE)
    xe, th = profile[-1]
    return max(BRICK_COURSE * 2.0, round(th / BRICK_COURSE) * BRICK_COURSE)


def _wall_point_ok(profile: List[Tuple[float, float]], opening: Optional[Tuple[float, float, float, float]],
                   x: float, z: float, radius: float = 0.07) -> bool:
    if z - radius < 0.03:
        return False
    top = _wall_top_at(profile, x)
    if z + radius > top - 0.015:
        return False
    if opening is not None:
        ox0, ox1, oz0, oz1 = opening
        if ox0 - radius <= x <= ox1 + radius and oz0 - radius <= z <= oz1 + radius:
            return False
    return True


def _profile_top_brick_specs(
    profile: List[Tuple[float, float]], rng: random.Random,
) -> List[Tuple[float, float, float, float, float, float]]:
    specs: List[Tuple[float, float, float, float, float, float]] = []
    prev = 0.0
    for (xe, th) in profile:
        xa = prev
        prev = xe
        if xe - xa < 0.10:
            continue
        top = max(BRICK_COURSE * 2.0, round(th / BRICK_COURSE) * BRICK_COURSE)
        n = 2 if ((xe - xa) > 0.34 and rng.random() < 0.55) else 1
        for k in range(n):
            lx = xa + (xe - xa) * ((k + 0.5 + rng.uniform(-0.22, 0.22)) / n)
            lx = min(max(lx, xa + 0.07), xe - 0.07)
            specs.append((lx, rng.uniform(-0.11, 0.11), top - 0.016 + rng.uniform(-0.012, 0.006),
                          rng.uniform(-0.38, 0.38), rng.uniform(-0.16, 0.16), rng.uniform(0.86, 1.04)))
    return specs


def _filter_face_specs(
    profile: List[Tuple[float, float]], opening: Optional[Tuple[float, float, float, float]],
    depth: float, rng: random.Random, spots: List[Tuple[float, float]],
) -> List[Tuple[float, float, float, float, float, float]]:
    out: List[Tuple[float, float, float, float, float, float]] = []
    for (lx, lz) in spots:
        if not _wall_point_ok(profile, opening, lx, lz, radius=0.10):
            continue
        out.append((lx, -depth * 0.5 - rng.uniform(0.028, 0.048), lz, rng.uniform(-0.22, 0.22),
                    rng.uniform(-0.18, 0.18), rng.uniform(0.9, 1.0)))
    return out


def _filtered_cavities(
    profile: List[Tuple[float, float]], opening: Optional[Tuple[float, float, float, float]],
    depth: float, rng: random.Random, spots: List[Tuple[float, float, float, float, str]],
) -> List[Tuple[float, float, float, float, str]]:
    out = []
    for (lx, lz, w, h, face) in spots:
        if _wall_point_ok(profile, opening, lx, lz + h * 0.5, radius=0.08):
            out.append((lx, lz, w, h, face))
    return out


def add_brick_unit_rel(b: Builder, basis: Basis, origin: Vec3, lx: float, ly: float, lz: float, rng: random.Random,
                       size: Tuple[float, float, float] = (0.23, 0.108, 0.072), yaw: Optional[float] = None,
                       tint: Optional[Tuple[float, float, float]] = None, mud: float = 1.15) -> None:
    sb = mat_mul(basis, euler_basis(rng.uniform(-0.25, 0.25), rng.uniform(-0.2, 0.2),
                                    yaw if yaw is not None else rng.uniform(0.0, 3.14)))
    add_brick_unit(b, transform_point((lx, ly, lz), origin, basis), sb, rng, size=size,
                   tint=tint or jitter_tint(rng, 0.66, 0.94), mud=mud)


def build_ruin_wall_brick_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.78
    b.mud_depth = 0.82
    length, depth = 3.0, 0.40
    basis, origin = _wall_basis((-1.5, 0.0, 0.0), 0.0)
    uvo_wall = (0.13, 0.21)
    opening = (0.68, 1.08, 0.78, 1.40)
    profile = [
        (0.20, 2.32), (0.36, 2.24), (0.50, 1.98), (0.64, 2.10), (0.82, 1.80), (1.00, 1.68),
        (1.16, 1.46), (1.30, 1.26), (1.46, 1.54), (1.64, 1.66), (1.82, 1.74), (1.98, 1.32),
        (2.16, 1.58), (2.34, 1.86), (2.52, 1.32), (2.68, 1.00), (2.86, 0.72), (3.00, 0.42),
    ]
    build_brick_wall_run(b, basis, origin, length, depth, profile, rng, uvo=uvo_wall, tooth_inset=0.018,
                         opening=opening)
    # broken timber lintel over the window + projecting broken joist
    _wall_beam(b, basis, origin, (0.58, -depth * 0.5 - 0.03, 1.46), (1.20, -depth * 0.5 - 0.02, 1.44), 0.14, 0.10,
               rng, bend=0.02, taper_end=0.45, tint=(0.52, 0.46, 0.38))
    _wall_beam(b, basis, origin, (2.36, -0.02, 1.72), (2.92, -0.16, 1.98), 0.11, 0.09, rng, bend=-0.03,
               taper_end=0.25, tint=(0.5, 0.44, 0.36))
    # ragged plaster remnants: front left/middle + low right island, and back
    _plaster_patch(b, basis, origin, length, depth, "front", 0.03, 1.74, 0.10, 1.86, 7, 7,
                   "1111100" "1111110" "1111111" "1110111" "1100111" "1110011" "1111100",
                   rng, (0.31, 0.62), tint=(0.95, 0.94, 0.90), thickness=0.042, profile=profile, opening=opening)
    _plaster_patch(b, basis, origin, length, depth, "front", 1.76, 2.36, 0.10, 0.88, 3, 3,
                   "110" "111" "011", rng, (0.19, 0.44), tint=(0.90, 0.88, 0.84), thickness=0.044, profile=profile, opening=opening)
    _plaster_patch(b, basis, origin, length, depth, "back", 0.08, 2.16, 0.12, 1.66, 7, 6,
                   "1111110" "1111011" "1110011" "1100111" "1111111" "0111110",
                   rng, (0.57, 0.38), tint=(0.86, 0.85, 0.82), thickness=0.038, profile=profile, opening=opening)
    _plaster_patch(b, basis, origin, length, depth, "back", 2.28, 2.94, 0.10, 0.80, 3, 3,
                   "110" "111" "101", rng, (0.57, 0.38), tint=(0.82, 0.81, 0.78), profile=profile, opening=opening)
    # dark missing-brick cavities on exposed faces (kept inside solid wall)
    cav = _filtered_cavities(profile, opening, depth, rng, [
        (1.32, 1.02, 0.22, 0.13, "front"), (2.10, 0.62, 0.24, 0.14, "front"),
        (1.70, 1.90, 0.20, 0.12, "front"), (1.10, 0.42, 0.22, 0.12, "back"),
        (2.62, 0.56, 0.20, 0.11, "back"),
    ])
    for (lx, lz, w, h, face) in cav:
        _wall_cavity(b, basis, origin, depth, face, lx, lz, w, h, rng)
    # protruding bricks: automatically set on each top step + verified face relief bricks
    protr = _profile_top_brick_specs(profile, rng)
    sill_spots = [(0.64, 0.72), (0.86, 0.71), (1.08, 0.70)]
    for (lx, lz) in sill_spots:
        protr.append((lx, -depth * 0.5 - 0.03, lz, rng.uniform(-0.08, 0.08), 0.0, 1.0))
    protr += _filter_face_specs(profile, opening, depth, rng, [
        (0.58, 1.78), (1.20, 1.84), (1.46, 0.92), (1.86, 1.04), (2.44, 0.58), (0.40, 1.10),
        (0.96, 1.52), (2.66, 1.22), (2.14, 1.36), (0.18, 1.86),
    ])
    _protruding_bricks(b, basis, origin, rng, protr)
    # fallen rubble and plaster chunks at the foot
    for k, (lx, ly, lz) in enumerate([(0.42, -0.46, 0.055), (0.78, -0.36, 0.045), (1.08, -0.52, 0.060),
                                      (1.52, -0.34, 0.050), (1.78, -0.44, 0.045), (2.24, -0.40, 0.055),
                                      (2.58, -0.50, 0.048), (2.86, -0.34, 0.058), (1.32, -0.60, 0.040)]):
        add_brick_unit_rel(b, basis, origin, lx, ly, lz, rng, tint=jitter_tint(rng, 0.62, 0.86), mud=1.25)
    for i, (lx, ly, lz, sz) in enumerate([(0.62, -0.44, 0.060, (0.36, 0.28, 0.21)), (1.36, -0.46, 0.055, (0.30, 0.24, 0.18)),
                                          (2.16, -0.40, 0.060, (0.42, 0.32, 0.24)), (2.88, -0.44, 0.050, (0.26, 0.22, 0.16))]):
        b.rock(_local_pt(basis, origin, (lx, ly, lz)), sz, "plaster" if i != 2 else "brick", seed=i + 31, sides=5,
               tint=(0.86, 0.84, 0.80) if i != 2 else (0.78, 0.75, 0.71), mud=1.2)


def build_ruin_wall_corner_b(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.8
    b.mud_depth = 0.86
    depth = 0.40
    # wall A along X from corner (-1.85, 0.18) toward +X, broken window opening
    basis_a, origin_a = _wall_basis((-1.85, 0.18, 0.0), 0.0)
    opening = (0.64, 1.26, 0.84, 1.54)
    prof_a = [
        (0.18, 2.36), (0.34, 2.26), (0.50, 2.12), (0.62, 2.20), (0.86, 1.98), (1.02, 1.86),
        (1.20, 1.74), (1.34, 1.52), (1.52, 1.62), (1.68, 1.44), (1.84, 1.28), (1.98, 1.10), (2.10, 0.82),
    ]
    build_brick_wall_run(b, basis_a, origin_a, 2.10, depth, prof_a, rng, uvo=(0.23, 0.41), tooth_inset=0.018,
                         opening=opening)
    _wall_beam(b, basis_a, origin_a, (0.54, -depth * 0.5 - 0.035, 1.60), (1.34, -depth * 0.5 - 0.025, 1.57),
               0.15, 0.105, rng, bend=0.025, taper_end=0.40, tint=(0.52, 0.46, 0.38))
    _plaster_patch(b, basis_a, origin_a, 2.10, depth, "front", 0.03, 0.60, 0.12, 1.98, 3, 6,
                   "110" "111" "111" "011" "111" "111", rng, (0.11, 0.72), tint=(0.92, 0.91, 0.87),
                   thickness=0.044, profile=prof_a, opening=opening)
    _plaster_patch(b, basis_a, origin_a, 2.10, depth, "front", 1.28, 1.84, 0.12, 1.72, 3, 5,
                   "111" "110" "111" "011" "100", rng, (0.11, 0.72), tint=(0.88, 0.87, 0.83),
                   thickness=0.042, profile=prof_a, opening=opening)
    _plaster_patch(b, basis_a, origin_a, 2.10, depth, "back", 0.08, 1.94, 0.12, 1.72, 5, 4,
                   "11110" "11111" "01111" "11001", rng, (0.44, 0.26), tint=(0.82, 0.81, 0.78), profile=prof_a, opening=opening)
    cav_a = _filtered_cavities(prof_a, opening, depth, rng, [
        (1.46, 0.96, 0.22, 0.13, "front"), (0.38, 0.62, 0.20, 0.12, "front"),
        (1.68, 0.42, 0.20, 0.12, "back"),
    ])
    for (lx, lz, w, h, face) in cav_a:
        _wall_cavity(b, basis_a, origin_a, depth, face, lx, lz, w, h, rng)
    protr_a = _profile_top_brick_specs(prof_a, rng)
    for (lx, lz) in [(0.60, 0.79), (0.84, 0.78), (1.08, 0.78), (1.28, 0.79)]:
        if _wall_point_ok(prof_a, opening, lx, lz - 0.04, radius=0.02):
            protr_a.append((lx, -depth * 0.5 - 0.035, lz, rng.uniform(-0.08, 0.08), 0.0, 1.0))
    for lz in (1.02, 1.28, 1.50):
        for lx in (0.60, 1.30):
            if _wall_point_ok(prof_a, opening, lx, lz, radius=0.05):
                protr_a.append((lx, -depth * 0.5 - 0.035, lz, 0.0, rng.uniform(-0.08, 0.08), 0.92))
    protr_a += _filter_face_specs(prof_a, opening, depth, rng, [
        (0.34, 1.30), (1.56, 0.96), (1.82, 0.72), (0.42, 0.42), (1.50, 1.34), (1.94, 1.02),
    ])
    _protruding_bricks(b, basis_a, origin_a, rng, protr_a)
    # wall B along the return
    origin_b = transform_point((0.0, depth * 0.5, 0.0), origin_a, basis_a)
    basis_b = mat_mul(basis_a, rot_z(math.pi * 0.5))
    prof_b = [(0.20, 2.34), (0.36, 2.22), (0.52, 2.06), (0.70, 1.88), (0.88, 1.66), (1.04, 1.44),
              (1.20, 1.22), (1.40, 1.00), (1.58, 0.78), (1.76, 0.52)]
    build_brick_wall_run(b, basis_b, origin_b, 1.76, depth, prof_b, rng, uvo=(0.37, 0.54), tooth_inset=0.018)
    _plaster_patch(b, basis_b, origin_b, 1.76, depth, "front", 0.05, 1.40, 0.12, 1.80, 4, 5,
                   "1110" "1111" "1111" "0111" "1110", rng, (0.66, 0.19), tint=(0.90, 0.89, 0.85),
                   thickness=0.044, profile=prof_b, opening=None)
    _plaster_patch(b, basis_b, origin_b, 1.76, depth, "back", 0.12, 1.62, 0.12, 1.38, 4, 4,
                   "1111" "1110" "0111" "1111", rng, (0.79, 0.35), tint=(0.82, 0.81, 0.78), profile=prof_b, opening=None)
    for (lx, lz, w, h, face) in _filtered_cavities(prof_b, None, depth, rng, [
            (1.16, 1.12, 0.20, 0.12, "front"), (0.66, 0.56, 0.22, 0.13, "back")]):
        _wall_cavity(b, basis_b, origin_b, depth, face, lx, lz, w, h, rng)
    protr_b = _profile_top_brick_specs(prof_b, rng)
    protr_b += _filter_face_specs(prof_b, None, depth, rng, [(0.42, 1.40), (0.98, 0.96), (1.34, 0.64)])
    _protruding_bricks(b, basis_b, origin_b, rng, protr_b)
    # rubble at the foot (inside corner + outside)
    for (lx, ly, lz) in [(0.46, -0.46, 0.055), (0.74, -0.36, 0.045), (1.34, -0.42, 0.055), (1.64, -0.34, 0.045),
                         (1.88, -0.22, 0.050), (0.20, -0.52, 0.040)]:
        add_brick_unit_rel(b, basis_a, origin_a, lx, ly, lz, rng, tint=jitter_tint(rng, 0.62, 0.88), mud=1.25)
    for (lx, ly, lz) in [(0.28, -0.44, 0.050), (0.98, -0.40, 0.045), (1.56, -0.36, 0.050)]:
        add_brick_unit_rel(b, basis_b, origin_b, lx, ly, lz, rng, tint=jitter_tint(rng, 0.62, 0.86), mud=1.25)
    for i, (lx, ly, lz, sz) in enumerate([(0.92, -0.48, 0.065, (0.40, 0.32, 0.24)), (1.48, -0.42, 0.055, (0.30, 0.24, 0.18)),
                                          (0.34, -0.50, 0.050, (0.26, 0.22, 0.16))]):
        b.rock(_local_pt(basis_a, origin_a, (lx, ly, lz)), sz, "plaster" if i != 0 else "brick", seed=i + 71, sides=5,
               tint=(0.86, 0.85, 0.80) if i != 0 else (0.78, 0.75, 0.71), mud=1.2)


def build_ruin_wall_low_c(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.55
    b.mud_depth = 0.6
    length, depth = 2.4, 0.42
    basis, origin = _wall_basis((-1.2, 0.0, 0.0), 0.0)
    profile = [(0.18, 1.16), (0.34, 1.04), (0.50, 0.90), (0.66, 0.98), (0.82, 0.74), (1.02, 0.60),
               (1.18, 0.42), (1.34, 0.66), (1.50, 0.82), (1.66, 0.96), (1.82, 0.70), (2.02, 0.52),
               (2.20, 0.64), (2.40, 0.30)]
    build_brick_wall_run(b, basis, origin, length, depth, profile, rng, uvo=(0.61, 0.17), tooth_inset=0.018)
    _plaster_patch(b, basis, origin, length, depth, "front", 0.05, 0.88, 0.10, 0.94, 4, 4,
                   "1110" "1111" "0111" "1110", rng, (0.22, 0.83), tint=(0.92, 0.90, 0.86), thickness=0.044, profile=profile, opening=None)
    _plaster_patch(b, basis, origin, length, depth, "back", 1.10, 1.78, 0.10, 0.74, 3, 3,
                   "110" "111" "011", rng, (0.27, 0.49), tint=(0.84, 0.83, 0.79), profile=profile, opening=None)
    _plaster_patch(b, basis, origin, length, depth, "front", 1.86, 2.30, 0.09, 0.52, 2, 2,
                   "11" "01", rng, (0.22, 0.83), tint=(0.86, 0.84, 0.80), profile=profile, opening=None)
    for (lx, lz, w, h, face) in _filtered_cavities(profile, None, depth, rng, [
            (1.26, 0.30, 0.20, 0.11, "front"), (0.68, 0.62, 0.22, 0.12, "back"),
            (1.98, 0.28, 0.18, 0.10, "front")]):
        _wall_cavity(b, basis, origin, depth, face, lx, lz, w, h, rng)
    protr = _profile_top_brick_specs(profile, rng)
    protr += _filter_face_specs(profile, None, depth, rng, [(0.42, 0.62), (1.08, 0.58), (1.92, 0.40)])
    _protruding_bricks(b, basis, origin, rng, protr)
    _wall_beam(b, basis, origin, (1.12, -0.12, 0.20), (1.64, -0.30, 0.38), 0.11, 0.075, rng, bend=0.03,
               taper_end=0.30, tint=(0.5, 0.44, 0.36))
    for (lx, ly, lz) in [(0.44, -0.48, 0.052), (0.78, -0.38, 0.045), (1.28, -0.44, 0.050), (1.66, -0.40, 0.048),
                         (2.08, -0.42, 0.052), (2.30, -0.32, 0.040)]:
        add_brick_unit_rel(b, basis, origin, lx, ly, lz, rng, tint=jitter_tint(rng, 0.64, 0.88), mud=1.25)
    for i, (lx, ly, lz, sz) in enumerate([(0.54, -0.46, 0.055, (0.34, 0.26, 0.19)), (1.54, -0.42, 0.050, (0.40, 0.30, 0.22)),
                                          (2.06, -0.42, 0.045, (0.26, 0.22, 0.16))]):
        b.rock(_local_pt(basis, origin, (lx, ly, lz)), sz, "plaster" if i != 1 else "brick", seed=i + 91, sides=5,
               tint=(0.86, 0.84, 0.80) if i != 1 else (0.78, 0.75, 0.71), mud=1.2)


def build_ruin_rubble_pile_a(b: Builder) -> None:
    rng = b.rng
    b.mud_z = 0.36
    b.mud_depth = 0.40

    def mound(x: float, y: float) -> float:
        return 0.46 * max(0.0, 1.0 - (x / 1.15) ** 2 - (y / 0.72) ** 2) ** 0.85

    # low collapsed mortar/earth base mound so nothing floats above the ground
    for i, (mx, my, msz, mtint) in enumerate([
        (0.0, 0.0, (2.10, 1.28, 0.52), (0.62, 0.58, 0.52)),
        (-0.62, 0.18, (1.00, 0.72, 0.34), (0.56, 0.52, 0.46)),
        (0.64, -0.14, (1.06, 0.70, 0.36), (0.58, 0.54, 0.48)),
        (0.10, 0.34, (1.10, 0.56, 0.30), (0.54, 0.50, 0.44)),
    ]):
        b.rock((mx, my, msz[2] * 0.30), msz, "plaster" if i else "brick", seed=i + 131, sides=7,
               tint=mtint, mud=1.35, flat_bottom=True)
    # tumbled bricks across the mound
    for k in range(26):
        ang = rng.uniform(0.0, 2.0 * math.pi)
        rr = math.sqrt(rng.random())
        x, y = math.cos(ang) * rr * 1.02, math.sin(ang) * rr * 0.60
        z = mound(x, y) + 0.050 + rng.uniform(0.0, 0.075)
        sb = euler_basis(rng.uniform(-0.65, 0.65), rng.uniform(-0.5, 0.5), rng.uniform(0.0, 3.14))
        add_brick_unit(b, (x, y, z), sb, rng, size=(0.235, 0.108, 0.072), jitter=0.012,
                       tint=jitter_tint(rng, 0.66, 0.94), mud=1.25)
    # plaster / mortar lumps of varied size
    lumps = [(-0.72, -0.18, 0.30), (0.46, 0.14, 0.33), (0.10, -0.30, 0.27), (-0.30, 0.30, 0.26),
             (0.92, -0.16, 0.25), (-1.02, 0.14, 0.22), (0.66, 0.34, 0.20), (0.16, 0.44, 0.22),
             (-0.48, -0.44, 0.22), (0.60, -0.42, 0.20), (-0.12, 0.02, 0.34), (1.06, 0.16, 0.18)]
    for i, (x, y, sz) in enumerate(lumps):
        z = mound(x, y) * 0.72 + sz * 0.26 + 0.02
        b.rock((x, y, z), (sz * 1.28, sz, sz * 0.78), "plaster", seed=i + 51, sides=5,
               tint=jitter_tint(rng, 0.70, 0.94), mud=1.22)
    # larger broken wall chunks with brick texture
    for i, (x, y, sz) in enumerate([(-0.38, 0.12, (0.52, 0.42, 0.34)), (0.44, -0.12, (0.46, 0.38, 0.30)),
                                    (-0.82, 0.02, (0.36, 0.30, 0.24))]):
        b.rock((x, y, mound(x, y) * 0.65 + sz[2] * 0.20), sz, "brick", seed=i + 151, sides=6,
               tint=(0.78, 0.74, 0.70), mud=1.25)
    # broken timbers poking out of the heap
    b.plank((-0.92, 0.20, 0.09), (-0.24, 0.34, 0.48), 0.11, 0.04, "timber", up=(0.0, 1.0, 0.0),
            bend=0.03, taper_end=0.25, tint=jitter_tint(rng, 0.56, 0.76), mud=1.0)
    b.plank((0.30, -0.30, 0.07), (0.98, -0.18, 0.24), 0.13, 0.045, "timber", up=(0.0, 1.0, 0.0),
            bend=0.03, taper_end=0.35, tint=jitter_tint(rng, 0.54, 0.74), mud=1.0)
    b.plank((-0.12, -0.10, 0.16), (0.16, 0.28, 0.62), 0.075, 0.05, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.10, tint=jitter_tint(rng, 0.58, 0.78), mud=0.9)
    b.plank((0.62, 0.22, 0.13), (1.22, 0.28, 0.34), 0.10, 0.04, "timber", up=(0.0, 1.0, 0.0),
            bend=-0.02, taper_end=0.22, tint=jitter_tint(rng, 0.56, 0.74), mud=1.0)
    b.plank((-0.76, -0.34, 0.10), (-0.24, -0.46, 0.28), 0.085, 0.035, "timber", up=(0.0, 1.0, 0.0),
            taper_end=0.30, tint=jitter_tint(rng, 0.56, 0.74), mud=1.05)
    # bricks spilling off the mound edges
    for (x, y, yaw) in [(-1.24, 0.18, 0.4), (1.28, -0.08, 1.0), (0.42, -0.74, 0.2), (-0.48, 0.72, 1.3),
                        (1.04, 0.52, 2.1), (-1.02, -0.56, 1.9), (0.04, 0.78, 2.6), (-1.36, -0.16, 0.8)]:
        sb = euler_basis(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), yaw)
        add_brick_unit(b, (x, y, 0.045), sb, rng, size=(0.235, 0.108, 0.072), jitter=0.012,
                       tint=jitter_tint(rng, 0.62, 0.86), mud=1.3)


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
    # metal corner protectors (top and bottom corners)
    corner_tint = (0.68, 0.64, 0.58)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            for cz, half_z in ((0.020, 0.038), (height - 0.020, 0.038)):
                b.box((sx * (hx - 0.010), sy * (hy - 0.010), cz), (0.052, 0.052, half_z * 2.0), "steel",
                      tint=corner_tint, mud=0.85, base=0.92)
    # painted stencil markings (geometric block glyphs) on front, back and ends
    paint = (0.17, 0.15, 0.12)

    def _stencil(x0: float, x1: float, z0: float, z1: float, face: str) -> None:
        if face == "front":
            y = -hy - 0.0015
            pts = [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]
        elif face == "back":
            y = hy + 0.0015
            pts = [(x1, y, z0), (x0, y, z0), (x0, y, z1), (x1, y, z1)]
        elif face == "right":
            x = hx + 0.0015
            pts = [(x, x0, z0), (x, x1, z0), (x, x1, z1), (x, x0, z1)]
        else:
            x = -hx - 0.0015
            pts = [(x, x1, z0), (x, x0, z0), (x, x0, z1), (x, x1, z1)]
        b.add_face(pts, "timber", tint=paint, mud=0.45, base=0.62, smooth=False)

    # front: rectangular stencil block + blocky "F"-like glyph + lot bar
    z_mid = height * 0.66
    _stencil(-hx + 0.10, -hx + 0.10 + (width_stencil := min(0.18, length * 0.24)), z_mid - 0.055, z_mid - 0.032, "front")
    _stencil(-hx + 0.10, -hx + 0.10 + width_stencil, z_mid + 0.032, z_mid + 0.055, "front")
    _stencil(-hx + 0.10, -hx + 0.10 + 0.020, z_mid - 0.055, z_mid + 0.055, "front")
    _stencil(-hx + 0.10 + width_stencil - 0.020, -hx + 0.10 + width_stencil, z_mid - 0.055, z_mid + 0.055, "front")
    gx = -hx + 0.10 + width_stencil + 0.06
    _stencil(gx, gx + 0.022, z_mid - 0.050, z_mid + 0.050, "front")
    _stencil(gx, gx + 0.090, z_mid + 0.030, z_mid + 0.050, "front")
    _stencil(gx, gx + 0.075, z_mid - 0.006, z_mid + 0.012, "front")
    _stencil(gx, gx + 0.060, z_mid - 0.050, z_mid - 0.032, "front")
    # back: simpler lot marks
    _stencil(-hx + 0.12, -hx + 0.30, z_mid - 0.010, z_mid + 0.010, "back")
    _stencil(-hx + 0.12, -hx + 0.12 + 0.020, z_mid - 0.040, z_mid + 0.040, "back")
    _stencil(-hx + 0.20, -hx + 0.20 + 0.020, z_mid - 0.040, z_mid + 0.040, "back")
    # end labels
    for face in ("left", "right"):
        _stencil(-0.055, 0.055, height * 0.58, height * 0.74, face)
        _stencil(-0.035, 0.035, height * 0.42, height * 0.46, face)
    # nail heads on lid battens / end boards
    for bx in batten_xs:
        for by in (-hy + 0.06, hy - 0.06):
            add_nail_head(b, (bx + rng.uniform(-0.008, 0.008), by, height + 0.025), normal=(0.0, 0.0, 1.0),
                          size=0.015, tint=(0.34, 0.31, 0.28), mat="timber")
    for sx in (-1.0, 1.0):
        for lz in (height * 0.35, height * 0.72):
            add_nail_head(b, (sx * (hx + 0.002), -hy + 0.08, lz), normal=(sx, 0.0, 0.0), size=0.013,
                          tint=(0.34, 0.31, 0.28), mat="timber")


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
    # iron hoops: four body hoops + top/bottom chime hoops
    hoops = [(0.050, 0.278, 0.017), (0.125, 0.300, 0.021), (0.315, 0.323, 0.023), (0.600, 0.322, 0.023),
             (0.800, 0.300, 0.021), (0.866, 0.280, 0.016)]
    for hi, (hz, hr, hh) in enumerate(hoops):
        hrings = []
        for zz in (hz - hh, hz + hh):
            ring = []
            for j in range(sides):
                ang = 2.0 * math.pi * j / sides + phase
                ring.append((math.cos(ang) * hr, math.sin(ang) * hr, zz))
            hrings.append(ring)
        b.loft(hrings, "steel", closed_ring=True, cap_start=False, cap_end=False, smooth=True,
               uv_scale=1.0, tint=jitter_tint(rng, 0.72, 0.9), mud=0.9)
    # lid cross battens
    for lx in (-0.10, 0.10):
        b.plank((lx, -0.215, 0.915), (lx, 0.215, 0.915), 0.055, 0.022, "timber", up=(0.0, 0.0, 1.0),
                taper_end=0.94, tint=jitter_tint(rng, 0.64, 0.8))
    # wooden bung in the side, mouth rim stave nails/rivets on front hoop faces
    bung_ang = math.radians(-96.0)
    bx, by = math.cos(bung_ang) * 0.292, math.sin(bung_ang) * 0.292
    b.tube([(bx * 0.86, by * 0.86, 0.53), (bx * 1.13, by * 1.13, 0.53)], 0.034, "timber", sides=6, caps=True,
           radius_end=0.029, tint=(0.54, 0.47, 0.38), mud=0.8)
    for hi in (1, 2, 3, 4):
        hz, hr, hh = hoops[hi]
        for deg in (-128.0, -96.0, -64.0):
            ang = math.radians(deg)
            p = (math.cos(ang) * (hr + 0.004), math.sin(ang) * (hr + 0.004), hz)
            n = (math.cos(ang), math.sin(ang), 0.0)
            add_nail_head(b, p, normal=n, size=0.014, tint=(0.30, 0.28, 0.25), mat="steel")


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
        "description": "4 m weathered timber revetment panel (396 tris): five leaning posts, four uneven lapped board courses with sagging/warped boards and gaps, lapped repair board, sagging waling battens, nail heads, leaning stakes, wedges and a slumped sandbag footing.",
        "colliders": [col_box(4.05, 1.70, 0.40, cx=0.0, cz=0.04)], "collision_note": "single box blocking wall (footing bag included)",
    },
    {
        "id": "revet_timber_6m_sag", "category": "revetment", "builder": build_revet_timber_6m_sag,
        "budget": "revetment_panel",
        "description": "6 m timber revetment (392 tris) with six posts, irregular lapped courses, multi-segment bent/sagging top boards over the middle-right bay, rear braces, nail heads and a mud-stained sandbag footing.",
        "colliders": [col_box(6.05, 1.70, 0.48, cx=0.0, cz=0.04)], "collision_note": "single box blocking wall (footing bag included)",
    },
    {
        "id": "revet_corrugated_4m", "category": "revetment", "builder": build_revet_corrugated_4m,
        "budget": "revetment_panel",
        "description": "4 m oxidized corrugated-iron revetment (380 tris): four lapped dented/buckled wavy sheets with warped torn edges, nail/washer rows, five timber posts, top/low battens, diagonal brace and a sandbag footing.",
        "colliders": [col_box(4.05, 1.72, 0.36, cx=0.0, cz=0.04)], "collision_note": "single box blocking wall",
    },
    {
        "id": "revet_corrugated_broken_4m", "category": "revetment", "builder": build_revet_corrugated_broken_4m,
        "budget": "revetment_panel",
        "description": "4 m damaged corrugated revetment (398 tris): dented sheets with torn corners, peeled sheet leaning outward, torn scrap flap, kicked post, exposed frame, nail rows and a sandbag footing.",
        "colliders": [col_box(4.05, 1.60, 0.46, cx=0.0, cz=0.05)], "collision_note": "single box blocking wall (peeled sheet included)",
    },
    {
        "id": "revet_hurdle_4m", "category": "revetment", "builder": build_revet_hurdle_4m,
        "budget": "revetment_panel",
        "description": "4 m woven hurdle/wattle revetment (386 tris): six uneven hazel stakes, eight drooping over-under woven bark rods with snapped ends, rear brace, foot wedge and a sandbag footing.",
        "colliders": [col_box(4.05, 1.62, 0.34, cx=0.0, cz=0.04)], "collision_note": "single box blocking wall",
    },
    # ---- sandbags ----
    {
        "id": "sandbag_single_a", "category": "sandbags", "builder": build_sandbag_single_a,
        "budget": "sandbag_cluster",
        "description": "Single slumped hessian sandbag: 8-sided superellipse loft with pinched tied ears, seam ridge, flattened weighted base, asymmetric sag/twist and 5-station ribbed stitched seam ribbon, ~0.71 x 0.36 x 0.21 m incl. ears.",
        "colliders": [col_box(0.68, 0.20, 0.35, cx=0.0, cz=0.0)], "collision_note": "one box; scatter or low detail",
    },
    {
        "id": "sandbag_cluster_parapet_a", "category": "sandbags", "builder": build_sandbag_cluster_parapet_a,
        "budget": "sandbag_cluster",
        "description": "Three-bag parapet cluster (180 tris): two bottom bags end to end plus one cap bag, 8-sided pinched-ear lofts with seam ridges, irregular yaw/slump/twist and 1.22 m module width.",
        "colliders": [col_box(1.22, 0.32, 0.36, cx=0.0, cz=0.0)], "collision_note": "one box covering the 3-bag course",
    },
    {
        "id": "sandbag_cluster_parapet_b", "category": "sandbags", "builder": build_sandbag_cluster_parapet_b,
        "budget": "sandbag_cluster",
        "description": "Staggered three-bag cluster with leaning, torn-open cap bag (open mouth, dark interior, drooping canvas flap, spilled fill lip), 180 tris.",
        "colliders": [col_box(1.22, 0.33, 0.38, cx=0.0, cz=0.0)], "collision_note": "one box covering the 3-bag course",
    },
    {
        "id": "sandbag_cluster_low_a", "category": "sandbags", "builder": build_sandbag_cluster_low_a,
        "budget": "sandbag_cluster",
        "description": "Two-bag low course cluster (slightly deflated 5-station bags) for parados or exposed wall tops, 1.25 m module width, 152 tris.",
        "colliders": [col_box(1.22, 0.20, 0.38, cx=0.0, cz=0.0)], "collision_note": "one box covering the 2-bag course",
    },
    {
        "id": "sandbag_parapet_4m", "category": "sandbags", "builder": build_sandbag_parapet_4m,
        "budget": "repeated_module",
        "description": "4 m three-course sandbag parapet run (20 bags, hero firing line): mud-dark bottom course, staggered 5-station middle/top courses with ribbed stitched seam ribbons, collapsed gap, torn open bag with spill lip and a deflated foot bag.",
        "colliders": [col_box(4.05, 0.55, 0.50, cx=0.0, cz=0.0)], "collision_note": "one box; gap at +X is cosmetic only",
    },
    {
        "id": "sandbag_parados_3m", "category": "sandbags", "builder": build_sandbag_parados_3m,
        "budget": "repeated_module",
        "description": "3 m two-course parados wall (11 five-station bags) with stitched seam ribbons, a partial collapsed third course at the left end and a deflated torn end bag with spill lip.",
        "colliders": [col_box(3.1, 0.50, 0.50, cx=0.0, cz=0.0)], "collision_note": "one box; lower parados profile",
    },
    {
        "id": "sandbag_pile_a", "category": "sandbags", "builder": build_sandbag_pile_a,
        "budget": "repeated_module",
        "description": "Supply heap of ten mixed-orientation 5-station sandbags with pinched ears, seam ribbons, one torn-top bag with spill lip and one bag propped against the pile.",
        "colliders": [col_box(2.1, 0.52, 1.08, cx=0.15, cz=0.05)], "collision_note": "one coarse box",
    },
    # ---- duckboards ----
    {
        "id": "duckboard_2p4_a", "category": "duckboards", "builder": build_duckboard_2p4_a,
        "budget": "duckboard",
        "description": "2.4 x 0.9 m duckboard: ten uneven timber slats on two runners, nail heads over the runners, two half-sunk mud clods, wet/mud vertex staining.",
        "colliders": [col_box(2.4, 0.09, 0.90, cx=0.0, cz=0.0)], "collision_note": "one thin walkable box",
    },
    {
        "id": "duckboard_2p4_b_broken", "category": "duckboards", "builder": build_duckboard_2p4_b_broken,
        "budget": "duckboard",
        "description": "2.4 m broken duckboard: missing slats, one snapped slat kicked out of line, splintered slat stub on a runner, nail heads and mud clods.",
        "colliders": [col_box(2.4, 0.09, 0.90, cx=0.0, cz=0.0)], "collision_note": "one thin walkable box",
    },
    {
        "id": "duckboard_2p4_c_sunk", "category": "duckboards", "builder": build_duckboard_2p4_c_sunk,
        "budget": "duckboard",
        "description": "2.4 m mud-sunk, tilted duckboard variant with rolled/depressed slats, nail heads and three mud clods.",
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
        "description": "Dugout entrance (1,020 tris): heavy timber frame/wing boards, pitched double-slope corrugated awning with ridge/purlins weighted by four roof sandbags, modeled dark timber-lined interior (boarded side/back walls, joists, floor, shelf), two burlap flaps, threshold/steps and two flanking sandbags.",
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
        "description": "Single leaning screw picket (143 tris): 5-sided shaft with auger blade fins, three wire eye loops, slight bend and a mud clod at the base; grey-brown rusted steel, pure geometry.",
        "colliders": [col_cyl(0.07, 1.30, cx=0.0, cz=0.0)], "collision_note": "thin cylinder; wire strands usually block before pickets",
    },
    {
        "id": "wire_belt_straight_4m", "category": "wire", "builder": build_wire_belt_straight_4m,
        "budget": "repeated_module",
        "description": "4 m straight wire belt (946 tris): four screw pickets with wire-eye loops and base clods, five uneven sagging barbed strands, two diagonal tie wires, a low snagged strand and a short loose coil; 1 steel material, no alpha cards.",
        "colliders": [col_box(4.0, 1.24, 0.80, cx=0.0, cz=0.0)], "collision_note": "blocking box; strand-level collision omitted",
    },
    {
        "id": "wire_belt_concertina_4m", "category": "wire", "builder": build_wire_belt_concertina_4m,
        "budget": "repeated_module",
        "description": "4 m concertina belt (1,356 tris): five screw pickets with eye loops/base clods, two irregular sagging/snagged coils with bunched pitch and flattened loops, barbs, two sagging strands and a snagged-out loop; 1 steel material, no alpha cards.",
        "colliders": [col_box(4.0, 1.26, 0.90, cx=0.0, cz=0.0)], "collision_note": "blocking box; strand-level collision omitted",
    },
    {
        "id": "wire_belt_broken_4m", "category": "wire", "builder": build_wire_belt_broken_4m,
        "budget": "repeated_module",
        "description": "4 m cut/collapsed wire belt (868 tris): flattened sagging main coil, kicked/fallen pickets, snapped drooping strand, bent wire tangle, low collapsed mini-coil and ground curls forming a traversable gap on the right half; 1 steel material.",
        "colliders": [col_box(2.1, 1.05, 0.9, cx=-0.92, cy=0.52, cz=0.0, note="intact left half")],
        "collision_note": "intact left half only; right half is the gameplay wire gap",
    },
    # ---- crater rim debris ----
    {
        "id": "crater_rim_debris_a", "category": "crater_debris", "builder": build_crater_rim_debris_a,
        "budget": "repeated_module",
        "description": "Shell-crater lip debris in three irregular clusters (not a regular ring), half-buried for sloped rims: snapped/splintered planks, leaning broken roof beam, 16 half-sunk mud/chalk clods, rusted Brodie helmet, three crushed tins/scraps and twisted steel strips.",
        "colliders": [], "collision_note": "decorative; rim/depression collision is owned by the terrain heightfield",
    },
    {
        "id": "crater_rim_debris_b", "category": "crater_debris", "builder": build_crater_rim_debris_b,
        "budget": "repeated_module",
        "description": "Crater lip kit debris in two irregular clusters, half-buried for sloped rims: six deflated/torn sandbags (sunk), canteen with strap, dented mess tin, four tins, folded burlap scrap, four bent corrugated scraps and a barbed-wire curl.",
        "colliders": [], "collision_note": "decorative; rim/depression collision is owned by the terrain heightfield",
    },
    {
        "id": "crater_rim_rubble_a", "category": "crater_debris", "builder": build_crater_rim_rubble_a,
        "budget": "repeated_module",
        "description": "Crater lip masonry debris in three irregular half-buried clusters: 26 tumbled/broken bricks, 14 plaster/mortar lumps, four larger wall chunks and five splintered timber ends.",
        "colliders": [], "collision_note": "decorative; rim/depression collision is owned by the terrain heightfield",
    },
    {
        "id": "debris_scatter_a", "category": "crater_debris", "builder": build_debris_scatter_a,
        "budget": "repeated_module",
        "description": "Small half-buried debris scatter for crater lips and trench feet: four mud clods, two splintered timber ends, a crushed mess tin, a dented tin can and a twisted steel scrap.",
        "colliders": [], "collision_note": "decorative; no collider",
    },
    {
        "id": "debris_scatter_b", "category": "crater_debris", "builder": build_debris_scatter_b,
        "budget": "repeated_module",
        "description": "Small half-buried masonry scatter for ruins and crater lips: seven tumbled bricks, four plaster chunks and two splintered timber ends.",
        "colliders": [], "collision_note": "decorative; no collider",
    },
    # ---- shattered orchard trees ----
    {
        "id": "tree_stump_a", "category": "trees", "builder": build_tree_stump_a,
        "budget": "unique_ruin_piece",
        "description": "Shattered orchard tree stump (410 tris): lobe-flared bark shell with split crack and charred jagged rim, hollow dark heartwood with pale timber splinter shards, buttress/surface roots and bark+timber materials.",
        "colliders": [col_cyl(0.34, 0.72, cx=0.0, cz=0.0)], "collision_note": "one cylinder",
    },
    {
        "id": "tree_trunk_shattered_a", "category": "trees", "builder": build_tree_trunk_shattered_a,
        "budget": "unique_ruin_piece",
        "description": "Standing shattered orchard trunk, ~4.0 m incl. splinters (842 tris): bent 14-sided bark trunk with root buttress lobes, vertical split crack, charred jagged hollow break, pale timber splinter shards, three collared broken branch stubs and surface roots.",
        "colliders": [col_cyl(0.33, 2.6, cx=0.06, cz=0.0, note="lower trunk"), col_box(0.8, 1.0, 0.8, cx=0.1, cy=3.35, cz=0.0, note="splinter crown")],
        "collision_note": "trunk cylinder + crown box (2 primitives)",
    },
    {
        "id": "tree_trunk_leaning_b", "category": "trees", "builder": build_tree_trunk_leaning_b,
        "budget": "unique_ruin_piece",
        "description": "Leaning shattered orchard trunk, ~3.2 m incl. splinters, leaning toward +X (602 tris): lobe-flared bark trunk with split crack, charred hollow break with pale timber shards, two collared broken branch stubs and roots.",
        "colliders": [col_cyl(0.32, 2.2, cx=0.36, cz=-0.08, note="leaning trunk approximation")],
        "collision_note": "one cylinder centred on the leaning trunk",
    },
    {
        "id": "tree_log_fallen_a", "category": "trees", "builder": build_tree_log_fallen_a,
        "budget": "unique_ruin_piece",
        "description": "Fallen shattered orchard log, ~5.3 m along X incl. splinters (546 tris): curved tapering bark trunk with flared root end, hollow jagged broken end, pale timber splinters, three collared branch stubs and a root-end splinter cluster.",
        "colliders": [col_box(5.1, 0.5, 0.66, cx=0.02, cz=0.06)], "collision_note": "one coarse box",
    },
    {
        "id": "tree_branches_a", "category": "trees", "builder": build_tree_branches_a,
        "budget": "repeated_module",
        "description": "Tangle of eight fallen orchard branches (640 tris) with knuckle collars, fork twigs and pale broken splinter tips, ~3.5 m footprint.",
        "colliders": [], "collision_note": "low decorative scatter; no collider",
    },
    # ---- ruins ----
    {
        "id": "ruin_wall_brick_a", "category": "ruins", "builder": build_ruin_wall_brick_a,
        "budget": "unique_ruin_piece",
        "description": "Broken farmhouse brick wall fragment (~1,490 tris): 18-step jagged broken silhouette with a ragged window opening, broken timber lintel/joist, ragged front/back plaster remnants exposing brick, dark missing-brick cavities, protruding/loose bricks and foot rubble.",
        "colliders": [col_box(3.0, 1.75, 0.46, cx=0.0, cy=0.87, cz=0.0)], "collision_note": "one box; window opening and broken ends are visual/cosmetic only and still blocked",
    },
    {
        "id": "ruin_wall_corner_b", "category": "ruins", "builder": build_ruin_wall_corner_b,
        "budget": "unique_ruin_piece",
        "description": "L-shaped ruined farmhouse corner (~1,470 tris): jagged 2.1 m window wall + 1.76 m return wall, broken timber lintel, ragged plaster remnants, missing-brick cavities, window sill/jamb bricks, protruding loose bricks and two-sided foot rubble.",
        "colliders": [
            col_box(2.1, 1.85, 0.42, cx=-0.80, cy=0.92, cz=-0.18, note="wall A along X"),
            col_box(0.42, 1.85, 1.76, cx=-1.85, cy=0.92, cz=-1.24, note="wall B along -Z"),
        ],
        "collision_note": "two boxes (wall A, wall B); window opening has no separate collider",
    },
    {
        "id": "ruin_wall_low_c", "category": "ruins", "builder": build_ruin_wall_low_c,
        "budget": "unique_ruin_piece",
        "description": "Low collapsed brick wall fragment (~664 tris): 14-step jagged broken top, ragged plaster patches, missing-brick cavities, protruding loose bricks, broken timber batten and foot rubble (waist-high cover).",
        "colliders": [col_box(2.4, 0.75, 0.48, cx=0.0, cy=0.37, cz=0.0)], "collision_note": "one low cover box",
    },
    {
        "id": "ruin_rubble_pile_a", "category": "ruins", "builder": build_ruin_rubble_pile_a,
        "budget": "repeated_module",
        "description": "Farmhouse rubble heap (1,260 tris), ~2.9 x 1.7 x 0.75 m: low collapsed mortar/earth base mound (no floating pieces), 26 tumbled bricks, 12 plaster/mortar lumps, three larger wall chunks, five broken timbers and edge-spilled bricks.",
        "colliders": [col_box(2.3, 0.42, 1.35, cx=0.0, cy=0.21, cz=0.0)], "collision_note": "one low box; walkable as low debris",
    },
    # ---- supplies ----
    {
        "id": "crate_ammo_a", "category": "supplies", "builder": build_crate_ammo_a,
        "budget": "repeated_module",
        "description": "Small-arms ammunition crate (504 tris), 0.81 x 0.39 x 0.36 m: planked box, lid battens, rope handles on iron eyes, two steel wrapping bands, metal corner protectors, painted geometric stencil markings on front/back/ends and nail heads.",
        "colliders": [col_box(0.66, 0.34, 0.36, cx=0.0, cz=0.0)], "collision_note": "one box",
    },
    {
        "id": "crate_grenade_b", "category": "supplies", "builder": build_crate_grenade_b,
        "budget": "repeated_module",
        "description": "Long grenade/ordnance crate (554 tris), 0.99 x 0.47 x 0.38 m: planked box, lid battens, rope handles, steel bands, metal corner protectors, painted stencil markings and nail heads.",
        "colliders": [col_box(0.84, 0.36, 0.44, cx=0.0, cz=0.0)], "collision_note": "one box",
    },
    {
        "id": "barrel_a", "category": "supplies", "builder": build_barrel_a,
        "budget": "repeated_module",
        "description": "Coopered timber barrel (398 tris), 0.67 m dia x 0.94 m: bulged 14-sided stave shell, plank lid with cross battens, six iron hoops incl. chime hoops, side bung and hoop rivets.",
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
            f"roughness scale {g['rough_scale']} with wet patches; procedural detail pass: {m.get('detail_pass', 'none')} "
            f"(normals are CC0 source + deterministic detail where noted, otherwise copied unmodified)."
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
            "sources": "Poly Haven CC0-1.0 1K JPG with deterministic in-house procedural detail passes (jute weave + repair stitches, rust/damp streaks, grain/grain-edge wear); outputs remain CC0-1.0 derivatives",
            "formats": "albedo sRGB JPG, normal OpenGL JPG, ORM (R=AO, G=Roughness, B=Metallic) JPG",
            "detail_passes": {n: m.get("detail_pass", "none") for n, m in mat_meta.items()},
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

