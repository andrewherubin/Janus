"""Generate the Janus 3D asset set (OBJ + MTL) deterministically.

All models are authored procedurally from shared material definitions so the
asset set can be regenerated and verified without third-party art tooling.
"""

from __future__ import annotations

import argparse
import contextlib
import math
from collections import OrderedDict
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "models"

Vec3 = Tuple[float, float, float]
Basis = Tuple[Vec3, Vec3, Vec3]
Tri = Tuple[Vec3, Vec3, Vec3]

# name -> (r, g, b, specular, shininess, alpha)
MATERIALS: Dict[str, Tuple[float, float, float, float, float, float]] = {
    "wood": (0.30, 0.20, 0.13, 0.06, 16.0, 1.0),
    "wood_light": (0.40, 0.28, 0.17, 0.06, 14.0, 1.0),
    "wood_dark": (0.18, 0.12, 0.08, 0.05, 12.0, 1.0),
    "wood_red": (0.30, 0.17, 0.12, 0.05, 10.0, 1.0),
    "steel": (0.24, 0.25, 0.25, 0.38, 55.0, 1.0),
    "steel_dark": (0.10, 0.11, 0.11, 0.30, 45.0, 1.0),
    "steel_light": (0.42, 0.43, 0.43, 0.45, 70.0, 1.0),
    "chrome": (0.55, 0.56, 0.56, 0.60, 80.0, 1.0),
    "brass": (0.58, 0.47, 0.24, 0.50, 70.0, 1.0),
    "copper": (0.45, 0.29, 0.17, 0.45, 60.0, 1.0),
    "glass_dark": (0.06, 0.09, 0.11, 0.55, 85.0, 1.0),
    "lens_amber": (0.64, 0.54, 0.30, 0.45, 60.0, 1.0),
    "skin": (0.62, 0.49, 0.38, 0.05, 14.0, 1.0),
    "skin_dark": (0.47, 0.35, 0.27, 0.05, 12.0, 1.0),
    "uniform_ally": (0.28, 0.30, 0.21, 0.03, 10.0, 1.0),
    "uniform_ally_dark": (0.20, 0.22, 0.15, 0.03, 8.0, 1.0),
    "uniform_enemy": (0.30, 0.31, 0.27, 0.03, 10.0, 1.0),
    "uniform_enemy_dark": (0.21, 0.22, 0.19, 0.03, 8.0, 1.0),
    "uniform_officer": (0.24, 0.26, 0.22, 0.04, 12.0, 1.0),
    "sleeve_ally": (0.26, 0.28, 0.20, 0.03, 8.0, 1.0),
    "sleeve_enemy": (0.28, 0.29, 0.25, 0.03, 8.0, 1.0),
    "helmet_ally": (0.24, 0.26, 0.20, 0.22, 36.0, 1.0),
    "helmet_enemy": (0.25, 0.27, 0.25, 0.26, 40.0, 1.0),
    "helmet_rim": (0.18, 0.20, 0.18, 0.22, 30.0, 1.0),
    "gear": (0.36, 0.32, 0.23, 0.04, 10.0, 1.0),
    "gear_dark": (0.25, 0.22, 0.16, 0.04, 8.0, 1.0),
    "leather": (0.28, 0.19, 0.11, 0.06, 18.0, 1.0),
    "leather_dark": (0.14, 0.10, 0.06, 0.08, 20.0, 1.0),
    "canvas": (0.42, 0.38, 0.27, 0.03, 8.0, 1.0),
    "canvas_dark": (0.29, 0.27, 0.20, 0.03, 8.0, 1.0),
    "glove": (0.37, 0.27, 0.17, 0.05, 12.0, 1.0),
    "glove_enemy": (0.26, 0.24, 0.20, 0.05, 12.0, 1.0),
    "sandbag": (0.45, 0.40, 0.29, 0.02, 6.0, 1.0),
    "sandbag_dark": (0.34, 0.30, 0.22, 0.02, 6.0, 1.0),
    "plaster": (0.55, 0.52, 0.44, 0.02, 6.0, 1.0),
    "plaster_dark": (0.42, 0.39, 0.33, 0.02, 6.0, 1.0),
    "roof": (0.26, 0.21, 0.17, 0.04, 10.0, 1.0),
    "roof_dark": (0.17, 0.14, 0.11, 0.04, 10.0, 1.0),
    "barrel_green": (0.22, 0.26, 0.21, 0.20, 30.0, 1.0),
    "metal_rust": (0.34, 0.21, 0.13, 0.12, 22.0, 1.0),
    "rock": (0.36, 0.35, 0.32, 0.03, 8.0, 1.0),
    "rock_dark": (0.25, 0.25, 0.23, 0.03, 8.0, 1.0),
    "bark": (0.23, 0.17, 0.12, 0.02, 6.0, 1.0),
    "pine": (0.15, 0.23, 0.15, 0.02, 6.0, 1.0),
    "pine_dark": (0.11, 0.17, 0.11, 0.02, 6.0, 1.0),
    "cloth_red": (0.40, 0.14, 0.12, 0.03, 8.0, 1.0),
    "cloth_olive": (0.31, 0.32, 0.22, 0.03, 8.0, 1.0),
    "cloth_white": (0.62, 0.60, 0.52, 0.03, 8.0, 1.0),
    "lamp_green": (0.28, 0.50, 0.32, 0.45, 60.0, 1.0),
    "lamp_red": (0.55, 0.22, 0.17, 0.45, 60.0, 1.0),
    "ember": (0.58, 0.35, 0.17, 0.20, 24.0, 1.0),
    "plank": (0.38, 0.27, 0.17, 0.05, 12.0, 1.0),
    "concrete": (0.45, 0.44, 0.40, 0.03, 8.0, 1.0),
    "concrete_dark": (0.32, 0.32, 0.30, 0.03, 8.0, 1.0),
    "brick": (0.40, 0.25, 0.19, 0.02, 6.0, 1.0),
    "brick_dark": (0.28, 0.18, 0.14, 0.02, 6.0, 1.0),
    "earth": (0.30, 0.25, 0.18, 0.02, 5.0, 1.0),
    "earth_dark": (0.20, 0.17, 0.12, 0.02, 5.0, 1.0),
    "charred": (0.11, 0.10, 0.09, 0.02, 5.0, 1.0),
    "moss": (0.20, 0.25, 0.17, 0.02, 5.0, 1.0),
    "straw": (0.46, 0.39, 0.25, 0.02, 5.0, 1.0),
    "straw_dark": (0.34, 0.29, 0.18, 0.02, 5.0, 1.0),
    "grass": (0.24, 0.29, 0.18, 0.02, 5.0, 1.0),
    "stone": (0.38, 0.37, 0.34, 0.03, 7.0, 1.0),
    "stone_dark": (0.28, 0.27, 0.25, 0.03, 7.0, 1.0),
}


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
    if length < 1.0e-8:
        return (0.0, 1.0, 0.0)
    return (a[0] / length, a[1] / length, a[2] / length)


def vmix(a: Vec3, b: Vec3, t: float) -> Vec3:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def basis_identity() -> Basis:
    return ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))


def basis_from_euler(rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> Basis:
    rx_r, ry_r, rz_r = math.radians(rx), math.radians(ry), math.radians(rz)
    cx, sx = math.cos(rx_r), math.sin(rx_r)
    cy, sy = math.cos(ry_r), math.sin(ry_r)
    cz, sz = math.cos(rz_r), math.sin(rz_r)
    # R = Rz * Ry * Rx; columns are local axes in world space.
    m00 = cz * cy
    m01 = cz * sy * sx - sz * cx
    m02 = cz * sy * cx + sz * sx
    m10 = sz * cy
    m11 = sz * sy * sx + cz * cx
    m12 = sz * sy * cx - cz * sx
    m20 = -sy
    m21 = cy * sx
    m22 = cy * cx
    return ((m00, m10, m20), (m01, m11, m21), (m02, m12, m22))


def apply_basis(basis: Basis, v: Vec3) -> Vec3:
    return (
        basis[0][0] * v[0] + basis[1][0] * v[1] + basis[2][0] * v[2],
        basis[0][1] * v[0] + basis[1][1] * v[1] + basis[2][1] * v[2],
        basis[0][2] * v[0] + basis[1][2] * v[1] + basis[2][2] * v[2],
    )


class ObjBuilder:
    """Collect geometry grouped by material and emit OBJ + MTL files."""

    def __init__(self, name: str) -> None:
        self.name = name
        self.tris: "OrderedDict[str, List[Tuple[Tuple[Vec3, Vec3], Tuple[Vec3, Vec3], Tuple[Vec3, Vec3]]]]" = (
            OrderedDict()
        )
        self._xbasis: Basis = basis_identity()
        self._xoffset: Vec3 = (0.0, 0.0, 0.0)

    def _add(self, mat: str, tri: Tuple[Tuple[Vec3, Vec3], Tuple[Vec3, Vec3], Tuple[Vec3, Vec3]]) -> None:
        if mat not in MATERIALS:
            raise KeyError(f"unknown material: {mat}")
        basis = self._xbasis
        offset = self._xoffset
        placed = []
        for pos, normal in tri:
            moved = vadd(apply_basis(basis, pos), offset)
            rotated = vnorm(apply_basis(basis, normal))
            placed.append((moved, rotated))
        self.tris.setdefault(mat, []).append((placed[0], placed[1], placed[2]))

    @contextlib.contextmanager
    def placed(self, offset: Vec3 = (0.0, 0.0, 0.0), yaw_deg: float = 0.0):
        """Temporarily place subsequently emitted geometry with a rigid transform."""
        local_basis = basis_from_euler(0.0, yaw_deg, 0.0)
        prev_basis, prev_offset = self._xbasis, self._xoffset
        self._xbasis = (
            apply_basis(prev_basis, local_basis[0]),
            apply_basis(prev_basis, local_basis[1]),
            apply_basis(prev_basis, local_basis[2]),
        )
        self._xoffset = vadd(prev_offset, apply_basis(prev_basis, offset))
        try:
            yield
        finally:
            self._xbasis, self._xoffset = prev_basis, prev_offset

    def tri(
        self,
        p0: Vec3,
        p1: Vec3,
        p2: Vec3,
        mat: str,
        outward: Vec3,
        normals: Optional[Tuple[Vec3, Vec3, Vec3]] = None,
    ) -> None:
        face_n = vcross(vsub(p1, p0), vsub(p2, p0))
        if vlen(face_n) < 1.0e-10:
            return
        if vdot(face_n, outward) < 0.0:
            p1, p2 = p2, p1
            if normals is not None:
                normals = (normals[0], normals[2], normals[1])
            face_n = vmul(face_n, -1.0)
        flat = vnorm(face_n)
        if normals is None:
            normals = (flat, flat, flat)
        self._add(mat, ((p0, normals[0]), (p1, normals[1]), (p2, normals[2])))

    def quad(
        self,
        points: Sequence[Vec3],
        mat: str,
        outward: Vec3,
        normals: Optional[Sequence[Vec3]] = None,
    ) -> None:
        if normals is None:
            n2 = (outward, outward, outward, outward)
            self.tri(points[0], points[1], points[2], mat, outward, None)
            self.tri(points[0], points[2], points[3], mat, outward, None)
            return
        self.tri(points[0], points[1], points[2], mat, outward, (normals[0], normals[1], normals[2]))
        self.tri(points[0], points[2], points[3], mat, outward, (normals[0], normals[2], normals[3]))

    def quad_auto(self, points: Sequence[Vec3], mat: str, center_hint: Vec3) -> None:
        face_center = vmul(vadd(vadd(points[0], points[1]), vadd(points[2], points[3])), 0.25)
        outward = vsub(face_center, center_hint)
        if vlen(outward) < 1.0e-8:
            outward = vcross(vsub(points[1], points[0]), vsub(points[2], points[0]))
        self.quad(points, mat, outward)

    def box(self, center: Vec3, size: Vec3, mat: str, basis: Optional[Basis] = None) -> None:
        ax, ay, az = basis or basis_identity()
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        ux, uy, uz = vmul(ax, hx), vmul(ay, hy), vmul(az, hz)
        for normal, offset, u, v in (
            (ax, ux, uz, uy),
            (vmul(ax, -1.0), vmul(ux, -1.0), uz, uy),
            (ay, uy, ux, uz),
            (vmul(ay, -1.0), vmul(uy, -1.0), ux, uz),
            (az, uz, ux, uy),
            (vmul(az, -1.0), vmul(uz, -1.0), ux, uy),
        ):
            fc = vadd(center, offset)
            pts = [
                vsub(vsub(fc, u), v),
                vsub(vadd(fc, u), v),
                vadd(vadd(fc, u), v),
                vadd(vsub(fc, u), v),
            ]
            self.quad_auto(pts, mat, center)

    def beam(
        self,
        p0: Vec3,
        p1: Vec3,
        w0: float,
        h0: float,
        w1: float,
        h1: float,
        mat: str,
        side_hint: Vec3 = (1.0, 0.0, 0.0),
    ) -> None:
        axis = vnorm(vsub(p1, p0))
        side = vsub(side_hint, vmul(axis, vdot(side_hint, axis)))
        if vlen(side) < 1.0e-5:
            alt = (0.0, 0.0, 1.0) if abs(axis[2]) < 0.9 else (0.0, 1.0, 0.0)
            side = vsub(alt, vmul(axis, vdot(alt, axis)))
        side = vnorm(side)
        up = vnorm(vcross(side, axis))
        center = vmix(p0, p1, 0.5)
        b = [
            vadd(vadd(p0, vmul(side, -w0 * 0.5)), vmul(up, -h0 * 0.5)),
            vadd(vadd(p0, vmul(side, w0 * 0.5)), vmul(up, -h0 * 0.5)),
            vadd(vadd(p0, vmul(side, w0 * 0.5)), vmul(up, h0 * 0.5)),
            vadd(vadd(p0, vmul(side, -w0 * 0.5)), vmul(up, h0 * 0.5)),
        ]
        t = [
            vadd(vadd(p1, vmul(side, -w1 * 0.5)), vmul(up, -h1 * 0.5)),
            vadd(vadd(p1, vmul(side, w1 * 0.5)), vmul(up, -h1 * 0.5)),
            vadd(vadd(p1, vmul(side, w1 * 0.5)), vmul(up, h1 * 0.5)),
            vadd(vadd(p1, vmul(side, -w1 * 0.5)), vmul(up, h1 * 0.5)),
        ]
        self.quad_auto(b, mat, center)
        self.quad_auto(t, mat, center)
        for k in range(4):
            n = (k + 1) % 4
            self.quad_auto([b[k], b[n], t[n], t[k]], mat, center)

    def cylinder(
        self,
        p0: Vec3,
        p1: Vec3,
        r0: float,
        r1: float,
        mat: str,
        segments: int = 10,
        caps: bool = True,
        smooth: bool = True,
    ) -> None:
        axis_v = vsub(p1, p0)
        length = vlen(axis_v)
        if length < 1.0e-8:
            return
        axis = vmul(axis_v, 1.0 / length)
        ref = (0.0, 1.0, 0.0) if abs(axis[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = vnorm(vcross(axis, ref))
        v = vnorm(vcross(axis, u))
        ring0: List[Vec3] = []
        ring1: List[Vec3] = []
        norms: List[Vec3] = []
        for i in range(segments):
            ang = 2.0 * math.pi * i / segments
            radial = vadd(vmul(u, math.cos(ang)), vmul(v, math.sin(ang)))
            ring0.append(vadd(p0, vmul(radial, r0)))
            ring1.append(vadd(p1, vmul(radial, r1)))
            n = vnorm(vadd(vmul(radial, length), vmul(axis, r0 - r1)))
            norms.append(n)
        center = vmix(p0, p1, 0.5)
        for i in range(segments):
            j = (i + 1) % segments
            if smooth:
                self.quad(
                    [ring0[i], ring0[j], ring1[j], ring1[i]],
                    mat,
                    vsub(vadd(ring0[i], ring1[j]), center),
                    (norms[i], norms[j], norms[j], norms[i]),
                )
            else:
                self.quad_auto([ring0[i], ring0[j], ring1[j], ring1[i]], mat, center)
        if caps:
            if r0 > 1.0e-4:
                for i in range(segments):
                    j = (i + 1) % segments
                    self.tri(p0, ring0[i], ring0[j], mat, vmul(axis, -1.0))
            if r1 > 1.0e-4:
                for i in range(segments):
                    j = (i + 1) % segments
                    self.tri(p1, ring1[i], ring1[j], mat, axis)

    def ellipsoid(
        self,
        center: Vec3,
        radii: Vec3,
        mat: str,
        seg_u: int = 10,
        seg_v: int = 6,
        basis: Optional[Basis] = None,
        lat_min: float = -math.pi * 0.5,
        lat_max: float = math.pi * 0.5,
    ) -> None:
        basis = basis or basis_identity()
        rx, ry, rz = max(radii[0], 1.0e-4), max(radii[1], 1.0e-4), max(radii[2], 1.0e-4)
        rows: List[List[Tuple[Vec3, Vec3]]] = []
        for vi in range(seg_v + 1):
            lat = lat_min + (lat_max - lat_min) * vi / seg_v
            cl, sl = math.cos(lat), math.sin(lat)
            row: List[Tuple[Vec3, Vec3]] = []
            for ui in range(seg_u):
                lon = 2.0 * math.pi * ui / seg_u
                local = (cl * math.cos(lon), sl, cl * math.sin(lon))
                pos = vadd(center, apply_basis(basis, (local[0] * rx, local[1] * ry, local[2] * rz)))
                n_local = vnorm((local[0] / rx, local[1] / ry, local[2] / rz))
                row.append((pos, vnorm(apply_basis(basis, n_local))))
            rows.append(row)
        for vi in range(seg_v):
            r0 = rows[vi]
            r1 = rows[vi + 1]
            for ui in range(seg_u):
                uj = (ui + 1) % seg_u
                p00, n00 = r0[ui]
                p01, n01 = r0[uj]
                p10, n10 = r1[ui]
                p11, n11 = r1[uj]
                outward = vsub(vmul(vadd(vadd(p00, p01), vadd(p10, p11)), 0.25), center)
                if abs(math.sin(lat_min)) > 0.999999 and vi == 0:
                    self.tri(p00, p10, p11, mat, outward, (n00, n10, n11))
                elif abs(math.sin(lat_max)) > 0.999999 and vi == seg_v - 1:
                    self.tri(p00, p10, p01, mat, outward, (n00, n10, n01))
                else:
                    self.quad(
                        [p00, p01, p11, p10],
                        mat,
                        outward,
                        (n00, n01, n11, n10),
                    )

    def cone(
        self,
        center: Vec3,
        radius: float,
        height: float,
        mat: str,
        sides: int = 9,
    ) -> None:
        base = (center[0], center[1] - height * 0.5, center[2])
        apex = (center[0], center[1] + height * 0.5, center[2])
        self.cylinder(base, apex, radius, 0.02, mat, sides, caps=True, smooth=False)


def _gun_rifle_m24(b: ObjBuilder) -> None:
    # Stock and wooden furniture.
    b.beam((0.0, -0.050, 0.10), (0.0, -0.075, 0.40), 0.072, 0.10, 0.078, 0.17, "wood")
    b.beam((0.0, -0.028, 0.0), (0.0, -0.050, 0.12), 0.060, 0.075, 0.066, 0.086, "wood_light")
    b.beam((0.0, -0.012, -0.05), (0.0, 0.004, -0.52), 0.062, 0.075, 0.052, 0.055, "wood")
    b.beam((0.0, 0.002, -0.06), (0.0, 0.018, -0.50), 0.046, 0.035, 0.042, 0.030, "wood_light")
    b.beam((0.0, -0.075, 0.40), (0.0, -0.075, 0.417), 0.080, 0.176, 0.080, 0.176, "steel_dark")
    b.beam((0.0, 0.070, -0.20), (0.0, 0.064, -0.52), 0.050, 0.034, 0.046, 0.030, "wood_light")
    b.beam((0.0, -0.146, 0.26), (0.0, -0.146, 0.40), 0.050, 0.012, 0.044, 0.012, "leather")
    # Receiver, bolt, and barrel.
    b.box((0.0, 0.035, -0.03), (0.060, 0.082, 0.29), "steel_dark")
    b.box((0.0, 0.083, 0.015), (0.044, 0.020, 0.19), "steel")
    b.cylinder((0.030, 0.050, 0.09), (0.066, 0.036, 0.10), 0.012, 0.010, "steel", 8)
    b.cylinder((0.014, 0.047, -0.10), (0.014, 0.045, -0.78), 0.010, 0.009, "steel", 8)
    b.cylinder((0.0, 0.040, -0.17), (0.0, 0.038, -0.86), 0.018, 0.012, "steel_dark", 10)
    b.cylinder((0.0, 0.038, -0.86), (0.0, 0.038, -0.885), 0.015, 0.014, "steel_light", 10)
    b.cylinder((0.0, 0.006, -0.50), (0.0, 0.006, -0.80), 0.022, 0.017, "steel", 10)
    b.box((0.0, 0.020, -0.82), (0.042, 0.078, 0.045), "steel_dark")
    b.box((0.0, 0.075, -0.85), (0.012, 0.050, 0.020), "steel_dark")
    b.box((0.0, 0.036, -0.856), (0.034, 0.020, 0.014), "steel")
    b.box((0.0, 0.094, 0.092), (0.046, 0.020, 0.036), "steel_dark")
    b.box((0.0, 0.108, 0.094), (0.020, 0.018, 0.006), "steel_dark")
    # Trigger group, magazine floor plate, sling swivels.
    b.box((0.0, -0.072, 0.00), (0.050, 0.018, 0.13), "steel")
    b.beam((0.0, -0.074, 0.02), (0.0, -0.074, 0.115), 0.018, 0.012, 0.018, 0.012, "steel_dark")
    b.beam((0.0, -0.034, 0.022), (0.0, -0.072, 0.020), 0.016, 0.012, 0.016, 0.012, "steel_dark")
    b.beam((0.0, -0.034, 0.114), (0.0, -0.072, 0.115), 0.016, 0.012, 0.016, 0.012, "steel_dark")
    b.beam((0.0, -0.026, 0.064), (0.0, -0.050, 0.058), 0.012, 0.010, 0.012, 0.010, "steel_dark")
    b.cylinder((-0.024, -0.040, -0.47), (0.024, -0.040, -0.47), 0.011, 0.011, "steel_dark", 8)
    b.cylinder((-0.022, -0.135, 0.31), (0.022, -0.135, 0.31), 0.011, 0.011, "steel_dark", 8)


def _gun_pistol_1911(b: ObjBuilder) -> None:
    b.beam((0.0, 0.043, -0.185), (0.0, 0.043, 0.018), 0.034, 0.042, 0.036, 0.044, "steel_dark")
    b.beam((0.0, 0.024, -0.185), (0.0, 0.024, 0.018), 0.030, 0.016, 0.032, 0.016, "steel")
    b.cylinder((0.0, 0.032, -0.175), (0.0, 0.032, -0.202), 0.014, 0.011, "steel", 10)
    b.cylinder((0.0, 0.032, -0.188), (0.0, 0.032, -0.172), 0.020, 0.020, "steel_light", 10)
    b.beam((0.0, -0.005, -0.135), (0.0, -0.005, 0.022), 0.032, 0.036, 0.034, 0.038, "steel")
    b.beam((0.0, -0.024, 0.014), (0.0, -0.138, 0.070), 0.038, 0.050, 0.042, 0.055, "steel_dark")
    b.beam((0.0, -0.042, 0.028), (0.0, -0.126, 0.068), 0.047, 0.044, 0.049, 0.047, "wood_dark")
    b.box((0.0, -0.004, -0.080), (0.034, 0.010, 0.085), "steel_dark")
    b.beam((0.0, -0.022, -0.078), (0.0, -0.060, -0.070), 0.012, 0.011, 0.012, 0.011, "steel_dark")
    b.beam((0.0, -0.060, -0.074), (0.0, -0.060, -0.020), 0.012, 0.011, 0.012, 0.011, "steel_dark")
    b.beam((0.0, -0.060, -0.024), (0.0, -0.020, -0.016), 0.012, 0.011, 0.012, 0.011, "steel_dark")
    b.beam((0.0, -0.036, -0.042), (0.0, -0.055, -0.036), 0.010, 0.009, 0.010, 0.009, "steel_dark")
    b.beam((0.0, 0.062, 0.026), (0.0, 0.086, 0.048), 0.016, 0.020, 0.014, 0.014, "steel_dark")
    b.box((0.0, 0.068, -0.172), (0.008, 0.014, 0.016), "steel_dark")
    b.box((0.0, 0.069, -0.004), (0.026, 0.013, 0.014), "steel_dark")
    b.box((0.018, 0.025, -0.030), (0.006, 0.020, 0.035), "steel")
    for i in range(4):
        z = -0.008 + i * 0.010
        b.box((0.0, 0.043, z), (0.037, 0.040, 0.004), "steel")
    b.cylinder((-0.010, -0.030, 0.062), (0.016, -0.040, 0.060), 0.010, 0.010, "steel_dark", 8)


def _gun_shotgun_12ga(b: ObjBuilder) -> None:
    b.beam((0.0, -0.052, 0.12), (0.0, -0.080, 0.40), 0.066, 0.095, 0.072, 0.155, "wood")
    b.beam((0.0, -0.026, 0.02), (0.0, -0.052, 0.13), 0.055, 0.070, 0.062, 0.085, "wood_light")
    b.beam((0.0, -0.080, 0.40), (0.0, -0.080, 0.417), 0.074, 0.160, 0.074, 0.160, "steel_dark")
    b.box((0.0, 0.020, -0.015), (0.055, 0.080, 0.26), "steel_dark")
    b.box((0.030, 0.026, -0.010), (0.006, 0.032, 0.085), "steel")
    b.cylinder((0.0, 0.045, -0.14), (0.0, 0.040, -0.86), 0.022, 0.019, "steel_dark", 10)
    b.box((0.0, 0.064, -0.50), (0.014, 0.012, 0.70), "steel")
    b.cylinder((0.0, 0.005, -0.14), (0.0, 0.005, -0.75), 0.020, 0.018, "steel_dark", 10)
    b.cylinder((0.0, 0.005, -0.75), (0.0, 0.005, -0.79), 0.023, 0.020, "steel", 10)
    b.cylinder((0.0, 0.005, -0.38), (0.0, 0.005, -0.56), 0.040, 0.040, "wood", 12)
    for z in (-0.40, -0.44, -0.48, -0.52):
        b.cylinder((0.0, 0.005, z), (0.0, 0.005, z - 0.022), 0.043, 0.043, "wood_light", 12)
    b.ellipsoid((0.0, 0.074, -0.855), (0.012, 0.012, 0.020), "brass", 6, 4)
    b.beam((0.0, -0.034, 0.02), (0.0, -0.075, 0.115), 0.018, 0.012, 0.018, 0.012, "steel_dark")
    b.beam((0.0, -0.010, 0.020), (0.0, -0.036, 0.020), 0.016, 0.012, 0.016, 0.012, "steel_dark")
    b.beam((0.0, -0.010, 0.115), (0.0, -0.075, 0.115), 0.016, 0.012, 0.016, 0.012, "steel_dark")
    b.beam((0.0, -0.030, 0.062), (0.0, -0.054, 0.056), 0.012, 0.010, 0.012, 0.010, "steel_dark")
    b.box((0.0, -0.012, -0.03), (0.042, 0.030, 0.10), "steel")


def _gun_mg_browning(b: ObjBuilder) -> None:
    b.box((0.0, 0.020, 0.0), (0.092, 0.120, 0.36), "steel_dark")
    b.box((0.0, 0.090, -0.02), (0.080, 0.030, 0.28), "steel")
    b.box((0.0, 0.020, 0.190), (0.098, 0.132, 0.026), "steel")
    b.cylinder((0.0, 0.030, -0.19), (0.0, 0.030, -1.02), 0.027, 0.023, "steel_dark", 12)
    b.cylinder((0.0, 0.030, -1.02), (0.0, 0.030, -1.085), 0.032, 0.028, "steel", 12)
    b.cylinder((0.0, 0.030, -0.27), (0.0, 0.030, -0.78), 0.046, 0.043, "steel_dark", 12)
    for i in range(6):
        z = -0.32 - i * 0.075
        b.cylinder((0.0, 0.030, z), (0.0, 0.030, z - 0.030), 0.050, 0.050, "steel", 12)
    b.cylinder((0.0, 0.036, -0.12), (0.0, 0.036, -0.36), 0.010, 0.010, "steel_dark", 8)
    b.box((0.0, 0.070, 0.10), (0.042, 0.055, 0.030), "steel_dark")
    b.box((0.0, 0.090, -0.96), (0.014, 0.060, 0.020), "steel_dark")
    # Spade grips and trigger.
    for x in (-0.046, 0.046):
        b.cylinder((x, 0.070, 0.300), (x, -0.025, 0.300), 0.018, 0.020, "wood_dark", 10)
        b.cylinder((x, 0.070, 0.300), (x, 0.058, 0.300), 0.024, 0.024, "steel_dark", 10)
    b.beam((-0.060, 0.084, 0.300), (0.060, 0.084, 0.300), 0.028, 0.022, 0.028, 0.022, "steel_dark")
    b.beam((0.0, 0.050, 0.290), (0.0, 0.000, 0.270), 0.012, 0.010, 0.012, 0.010, "steel_dark")
    # Ammo box and belt.
    b.box((-0.135, -0.070, 0.035), (0.140, 0.170, 0.230), "barrel_green")
    b.box((-0.135, 0.020, 0.035), (0.146, 0.022, 0.236), "metal_rust")
    b.beam((-0.120, 0.055, 0.005), (-0.030, 0.095, -0.045), 0.036, 0.014, 0.036, 0.014, "gear_dark")
    for i in range(4):
        t = i / 3.0
        p = vmix((-0.118, 0.062, 0.000), (-0.036, 0.098, -0.042), t)
        b.cylinder(vadd(p, (-0.012, 0.0, 0.0)), vadd(p, (0.012, 0.0, 0.0)), 0.010, 0.010, "brass", 8)
    # Bipod.
    b.cylinder((0.0, -0.020, -0.88), (0.235, -0.340, -0.80), 0.012, 0.010, "steel_dark", 8)
    b.cylinder((0.0, -0.020, -0.88), (-0.235, -0.340, -0.80), 0.012, 0.010, "steel_dark", 8)
    b.cylinder((0.235, -0.340, -0.80), (0.235, -0.365, -0.80), 0.026, 0.024, "steel_dark", 8)
    b.cylinder((-0.235, -0.340, -0.80), (-0.235, -0.365, -0.80), 0.026, 0.024, "steel_dark", 8)


def _gun_rifle_30cal(b: ObjBuilder) -> None:
    b.beam((0.0, -0.052, 0.11), (0.0, -0.078, 0.42), 0.074, 0.105, 0.080, 0.175, "wood")
    b.beam((0.0, -0.030, 0.0), (0.0, -0.052, 0.12), 0.060, 0.078, 0.066, 0.088, "wood_dark")
    b.beam((0.0, -0.012, -0.05), (0.0, 0.004, -0.64), 0.064, 0.078, 0.052, 0.056, "wood")
    b.beam((0.0, 0.002, -0.07), (0.0, 0.018, -0.62), 0.048, 0.036, 0.040, 0.030, "wood_light")
    b.beam((0.0, -0.078, 0.42), (0.0, -0.078, 0.437), 0.082, 0.180, 0.082, 0.180, "steel_dark")
    b.box((0.0, 0.036, -0.04), (0.062, 0.084, 0.30), "steel_dark")
    b.box((0.0, 0.084, 0.03), (0.044, 0.018, 0.21), "steel")
    b.cylinder((0.0, 0.040, -0.18), (0.0, 0.038, -1.02), 0.018, 0.012, "steel_dark", 10)
    b.cylinder((0.0, 0.038, -1.02), (0.0, 0.038, -1.05), 0.016, 0.015, "steel_light", 10)
    b.box((0.0, 0.080, -1.00), (0.012, 0.050, 0.018), "steel_dark")
    b.cylinder((0.028, 0.050, 0.075), (0.072, 0.036, 0.060), 0.013, 0.010, "steel", 8)
    # Scope with mounts, bells, and lenses.
    b.cylinder((0.0, 0.142, 0.15), (0.0, 0.142, -0.21), 0.027, 0.027, "steel_dark", 12)
    b.cylinder((0.0, 0.142, -0.20), (0.0, 0.142, -0.27), 0.030, 0.039, "steel_dark", 12)
    b.cylinder((0.0, 0.142, 0.15), (0.0, 0.142, 0.20), 0.030, 0.034, "steel_dark", 12)
    b.cylinder((0.0, 0.142, -0.272), (0.0, 0.142, -0.276), 0.035, 0.035, "glass_dark", 12)
    b.cylinder((0.0, 0.142, 0.200), (0.0, 0.142, 0.204), 0.030, 0.030, "glass_dark", 12)
    b.cylinder((0.0, 0.165, -0.02), (0.0, 0.190, -0.02), 0.016, 0.016, "steel", 8)
    b.cylinder((0.030, 0.142, -0.02), (0.052, 0.142, -0.02), 0.014, 0.014, "steel", 8)
    b.box((0.0, 0.106, -0.10), (0.032, 0.045, 0.030), "steel_dark")
    b.box((0.0, 0.106, 0.07), (0.032, 0.045, 0.030), "steel_dark")
    # Trigger group and sling.
    b.box((0.0, -0.072, 0.01), (0.050, 0.018, 0.13), "steel")
    b.beam((0.0, -0.034, 0.022), (0.0, -0.072, 0.020), 0.016, 0.012, 0.016, 0.012, "steel_dark")
    b.beam((0.0, -0.034, 0.112), (0.0, -0.072, 0.114), 0.016, 0.012, 0.016, 0.012, "steel_dark")
    b.beam((0.0, -0.074, 0.02), (0.0, -0.074, 0.114), 0.018, 0.012, 0.018, 0.012, "steel_dark")
    b.beam((0.0, -0.026, 0.064), (0.0, -0.050, 0.058), 0.012, 0.010, 0.012, 0.010, "steel_dark")
    b.beam((0.0, -0.145, 0.27), (0.0, -0.145, 0.42), 0.050, 0.012, 0.044, 0.012, "leather")


def _add_view_arm(b: ObjBuilder, palm: Vec3, side: float) -> None:
    elbow = vadd(palm, (0.22 * side, -0.23, 0.34 if side > 0.0 else 0.27))
    cuff = vmix(palm, elbow, 0.12)
    b.cylinder(cuff, elbow, 0.041, 0.064, "sleeve_ally", 10)
    b.ellipsoid(elbow, (0.066, 0.066, 0.066), "sleeve_ally", 8, 5)
    b.cylinder(palm, cuff, 0.040, 0.045, "uniform_ally_dark", 10)
    b.ellipsoid(palm, (0.044, 0.052, 0.056), "glove", 9, 5)
    for i in range(4):
        finger = vadd(palm, (-0.028, -0.036 + i * 0.018, -0.014))
        b.ellipsoid(finger, (0.017, 0.012, 0.032), "glove", 7, 4)
    thumb = vadd(palm, (0.026, 0.024, 0.002))
    b.ellipsoid(thumb, (0.016, 0.020, 0.030), "glove", 7, 4)
    b.box(vadd(elbow, (-0.02 * side, 0.01, -0.02)), (0.036, 0.045, 0.036), "uniform_ally_dark",
          basis_from_euler(0.0, 0.0, 35.0 * side))


def _build_view_model(builder_name: str, gun_fn, right_palm: Vec3, left_palm: Vec3) -> ObjBuilder:
    b = ObjBuilder(builder_name)
    gun_fn(b)
    _add_view_arm(b, right_palm, 1.0)
    _add_view_arm(b, left_palm, -1.0)
    return b


def _add_soldier_body(b: ObjBuilder, uniform: str, uniform_dark: str, headgear: str) -> None:
    # Torso: waist, chest, and shoulder yoke.
    b.beam((0.0, -0.04, 0.0), (0.0, 0.20, 0.0), 0.34, 0.20, 0.40, 0.23, uniform)
    b.beam((0.0, 0.19, 0.0), (0.0, 0.40, 0.0), 0.40, 0.23, 0.46, 0.25, uniform)
    b.beam((0.0, 0.36, 0.0), (0.0, 0.43, 0.0), 0.48, 0.26, 0.42, 0.24, uniform)
    # Belt, buckle, and front pouches.
    b.beam((0.0, -0.03, 0.0), (0.0, 0.03, 0.0), 0.36, 0.215, 0.36, 0.215, "leather_dark")
    b.box((0.0, 0.0, 0.108), (0.055, 0.038, 0.022), "brass")
    for x in (-0.13, -0.065, 0.065, 0.13):
        b.box((x, -0.005, 0.112), (0.050, 0.055, 0.036), "gear")
        b.box((x, 0.020, 0.130), (0.050, 0.012, 0.012), "leather")
    # Cross straps and shoulder straps.
    b.beam((-0.12, 0.04, 0.118), (-0.15, 0.37, 0.100), 0.026, 0.014, 0.028, 0.014, "gear")
    b.beam((0.12, 0.04, 0.118), (0.15, 0.37, 0.100), 0.026, 0.014, 0.028, 0.014, "gear")
    b.beam((-0.14, 0.36, 0.105), (-0.13, 0.43, -0.10), 0.028, 0.016, 0.030, 0.016, "gear")
    b.beam((0.14, 0.36, 0.105), (0.13, 0.43, -0.10), 0.028, 0.016, 0.030, 0.016, "gear")
    # Collar and neck.
    b.cylinder((0.0, 0.425, 0.0), (0.0, 0.475, 0.0), 0.088, 0.078, uniform_dark, 10)
    b.cylinder((0.0, 0.46, 0.0), (0.0, 0.54, 0.0), 0.054, 0.052, "skin", 10)
    # Head with simple face detail.
    b.ellipsoid((0.0, 0.635, 0.008), (0.122, 0.145, 0.128), "skin", 12, 7)
    b.ellipsoid((0.0, 0.565, 0.045), (0.090, 0.065, 0.085), "skin", 10, 5)
    b.ellipsoid((0.0, 0.625, 0.140), (0.028, 0.042, 0.030), "skin", 8, 4)
    for x in (-0.055, 0.055):
        b.ellipsoid((x, 0.663, 0.124), (0.026, 0.011, 0.012), "uniform_enemy_dark", 6, 3)
    for x in (-0.127, 0.127):
        b.ellipsoid((x, 0.632, 0.0), (0.024, 0.044, 0.024), "skin", 6, 4)
    # Headgear variants.
    if headgear == "helmet_ally":
        b.ellipsoid((0.0, 0.710, 0.0), (0.178, 0.122, 0.198), "helmet_ally", 12, 6, lat_min=-0.25)
        b.ellipsoid((0.0, 0.650, 0.0), (0.198, 0.030, 0.218), "helmet_ally", 12, 4)
        b.beam((0.0, 0.635, -0.10), (0.0, 0.520, -0.10), 0.025, 0.016, 0.025, 0.016, "gear_dark")
    elif headgear == "helmet_enemy":
        b.ellipsoid((0.0, 0.712, 0.0), (0.180, 0.120, 0.202), "helmet_enemy", 12, 6, lat_min=-0.22)
        b.ellipsoid((0.0, 0.655, -0.010), (0.205, 0.048, 0.225), "helmet_enemy", 12, 4)
        b.ellipsoid((0.0, 0.652, 0.135), (0.150, 0.020, 0.055), "helmet_rim", 10, 4)
        b.beam((0.0, 0.625, -0.12), (0.0, 0.505, -0.09), 0.025, 0.016, 0.025, 0.016, "gear_dark")
    else:
        b.cylinder((0.0, 0.715, -0.005), (0.0, 0.770, -0.005), 0.145, 0.155, "uniform_officer", 12)
        b.cylinder((0.0, 0.765, -0.005), (0.0, 0.800, -0.005), 0.160, 0.150, "uniform_officer", 12)
        b.ellipsoid((0.0, 0.802, 0.000), (0.155, 0.032, 0.170), "uniform_officer", 12, 4)
        b.ellipsoid((0.0, 0.745, 0.155), (0.118, 0.016, 0.092), "leather_dark", 10, 4)
        b.box((0.0, 0.778, 0.152), (0.028, 0.028, 0.014), "brass")
        b.cylinder((0.0, 0.715, -0.005), (0.0, 0.738, -0.005), 0.150, 0.150, "gear_dark", 12)
    # Backpack, bedroll, and canteen.
    b.beam((0.0, 0.105, -0.190), (0.0, 0.385, -0.190), 0.300, 0.135, 0.325, 0.145, "canvas_dark")
    b.beam((0.0, 0.310, -0.265), (0.0, 0.395, -0.255), 0.305, 0.028, 0.290, 0.025, "canvas")
    b.cylinder((-0.185, 0.420, -0.205), (0.185, 0.420, -0.205), 0.054, 0.054, "canvas", 10)
    b.cylinder((-0.190, 0.420, -0.205), (-0.170, 0.420, -0.205), 0.059, 0.059, "leather", 10)
    b.cylinder((0.170, 0.420, -0.205), (0.190, 0.420, -0.205), 0.059, 0.059, "leather", 10)
    b.box((-0.12, 0.23, -0.270), (0.030, 0.25, 0.020), "leather")
    b.box((0.12, 0.23, -0.270), (0.030, 0.25, 0.020), "leather")
    b.ellipsoid((-0.205, -0.010, -0.020), (0.050, 0.082, 0.045), "gear", 8, 5)
    b.cylinder((-0.205, 0.060, -0.020), (-0.205, 0.095, -0.020), 0.020, 0.018, "steel_dark", 8)
    # Side arm pouch and map case.
    b.box((0.200, 0.020, 0.015), (0.036, 0.10, 0.11), "gear")
    b.beam((0.0, 0.220, 0.116), (0.0, 0.320, 0.112), 0.16, 0.018, 0.16, 0.018, uniform_dark)
    b.box((0.0, 0.135, 0.122), (0.052, 0.052, 0.020), "gear_dark")
    if headgear == "cap":
        b.box((0.10, 0.345, 0.128), (0.055, 0.020, 0.014), "brass")
        b.beam((-0.12, 0.32, 0.124), (0.12, 0.32, 0.124), 0.02, 0.012, 0.02, 0.012, "brass")


def _build_leg(b: ObjBuilder, uniform: str, uniform_dark: str) -> None:
    b.cylinder((0.0, -0.01, 0.0), (0.0, -0.36, 0.012), 0.092, 0.078, uniform, 10)
    b.ellipsoid((0.0, -0.37, 0.014), (0.078, 0.068, 0.088), uniform_dark, 8, 5)
    b.cylinder((0.0, -0.38, 0.008), (0.0, -0.67, -0.010), 0.074, 0.056, uniform, 10)
    b.cylinder((0.0, -0.57, -0.002), (0.0, -0.695, -0.012), 0.067, 0.060, "leather", 10)
    b.cylinder((0.0, -0.595, -0.003), (0.0, -0.611, -0.004), 0.070, 0.070, "gear_dark", 10)
    b.cylinder((0.0, -0.655, -0.008), (0.0, -0.671, -0.010), 0.066, 0.066, "gear_dark", 10)
    b.ellipsoid((0.0, -0.735, 0.040), (0.072, 0.056, 0.130), "leather_dark", 9, 5)
    b.ellipsoid((0.0, -0.750, 0.108), (0.066, 0.042, 0.090), "leather_dark", 9, 5)
    b.box((0.0, -0.786, 0.045), (0.132, 0.028, 0.270), "leather_dark")
    b.box((0.0, -0.760, -0.055), (0.105, 0.080, 0.045), "leather_dark")
    b.box((0.0, -0.100, 0.010), (0.155, 0.022, 0.160), "gear_dark")


def _build_arm(b: ObjBuilder, side: float, sleeve: str, uniform_dark: str, glove: str) -> None:
    if side > 0.0:
        elbow = (0.050, -0.280, 0.100)
        wrist = (-0.130, -0.180, 0.180)
        hand = (-0.150, -0.150, 0.210)
    else:
        elbow = (0.040, -0.260, 0.240)
        wrist = (0.280, -0.160, 0.440)
        hand = (0.360, -0.150, 0.480)
    b.ellipsoid((0.0, 0.0, 0.0), (0.088, 0.080, 0.088), sleeve, 10, 5)
    b.cylinder((0.0, 0.0, 0.0), elbow, 0.070, 0.058, sleeve, 10)
    b.ellipsoid(elbow, (0.060, 0.060, 0.062), sleeve, 8, 5)
    b.cylinder(elbow, wrist, 0.058, 0.043, sleeve, 10)
    b.cylinder(wrist, vmix(elbow, wrist, 0.25), 0.044, 0.048, uniform_dark, 10)
    b.ellipsoid(hand, (0.044, 0.048, 0.058), glove, 9, 5)
    for i in range(4):
        offset = -0.034 + i * 0.017
        b.ellipsoid(
            vadd(hand, (-0.030 * side, 0.010 + offset * 0.25, 0.030 + offset * 0.5)),
            (0.017, 0.013, 0.036),
            glove,
            7,
            4,
        )
    b.ellipsoid(vadd(hand, (0.026, 0.028, -0.012)), (0.017, 0.022, 0.030), glove, 7, 4)
    b.box(vadd(vmix((0.0, 0.0, 0.0), elbow, 0.55), (0.040 * side, 0.0, 0.020)), (0.030, 0.070, 0.040),
          uniform_dark)


def _prop_crate(b: ObjBuilder) -> None:
    # Supply crate, base at y=0, footprint 1.2 x 0.9 x 0.95.
    b.box((0.0, 0.43, 0.0), (1.08, 0.78, 0.84), "wood_dark")
    for sy in (0.16, 0.43, 0.70):
        for sz in (-0.44, 0.44):
            b.box((0.0, sy, sz), (1.16, 0.17, 0.045), "wood")
            b.box((0.0, sy + 0.045, sz * 1.08), (1.0, 0.025, 0.018), "wood_light")
        for sx in (-0.55, 0.55):
            b.box((sx, sy, 0.0), (0.045, 0.17, 0.88), "wood")
    for sx in (-0.30, 0.0, 0.30):
        b.box((sx, 0.86, 0.0), (0.27, 0.05, 0.90), "wood_light")
    for sx in (-0.56, 0.56):
        for sz in (-0.45, 0.45):
            b.box((sx, 0.435, sz), (0.065, 0.86, 0.065), "steel_dark")
            b.box((sx, 0.855, sz), (0.08, 0.035, 0.08), "steel")
    for sz in (-0.45, 0.45):
        b.beam((-0.52, 0.78, sz), (0.52, 0.78, sz), 0.06, 0.07, 0.06, 0.07, "steel_dark")
        b.beam((-0.52, 0.10, sz), (0.52, 0.10, sz), 0.06, 0.06, 0.06, 0.06, "steel_dark")
    # Stencil plate and rope handles.
    b.box((0.0, 0.45, 0.465), (0.36, 0.20, 0.018), "canvas")
    b.box((0.0, 0.45, 0.475), (0.27, 0.035, 0.010), "uniform_ally_dark")
    for sx in (-0.585, 0.585):
        b.cylinder((sx, 0.56, -0.16), (sx + (0.04 if sx > 0 else -0.04), 0.50, -0.16), 0.018, 0.018, "canvas_dark", 7)
        b.cylinder((sx + (0.04 if sx > 0 else -0.04), 0.50, -0.16), (sx, 0.44, -0.16), 0.018, 0.018, "canvas_dark", 7)
    # Small ammo tin tucked on top corner.
    b.box((0.38, 0.96, 0.04), (0.28, 0.15, 0.34), "barrel_green")
    b.box((0.38, 1.04, 0.04), (0.31, 0.025, 0.37), "steel_dark")
    b.beam((0.26, 1.03, 0.04), (0.50, 1.03, 0.04), 0.02, 0.03, 0.02, 0.03, "steel")


def _sandbag_ellipsoid(b: ObjBuilder, center: Vec3, radii: Vec3, mat: str, yaw: float = 0.0) -> None:
    with b.placed(center, yaw):
        b.ellipsoid((0.0, 0.0, 0.0), radii, mat, 10, 6)
        # Pinched end seams read as tied burlap.
        for sx in (-1.0, 1.0):
            b.ellipsoid((sx * radii[0] * 0.42, 0.0, 0.0), (radii[0] * 0.12, radii[1] * 0.92, radii[2] * 0.82), "sandbag_dark", 7, 4)
            b.box((sx * radii[0] * 0.92, 0.0, 0.0), (radii[0] * 0.10, radii[1] * 0.55, radii[2] * 0.38), "canvas_dark")
        b.box((0.0, radii[1] * 0.86, 0.0), (radii[0] * 1.15, radii[1] * 0.12, radii[2] * 0.20), "canvas_dark")


def _prop_sandbag(b: ObjBuilder) -> None:
    # Staggered sandbag wall along X, base at y=0, about 2.2 x 0.9 x 0.8.
    rows = [
        (-0.72, 0.16, -0.16, 0.0, "sandbag"),
        (-0.24, 0.16, 0.14, 4.0, "sandbag_dark"),
        (0.24, 0.16, 0.14, -3.0, "sandbag"),
        (0.72, 0.16, -0.16, 6.0, "sandbag_dark"),
        (-0.56, 0.42, 0.16, -5.0, "sandbag_dark"),
        (0.02, 0.42, 0.10, 2.0, "sandbag"),
        (0.60, 0.42, -0.10, -4.0, "sandbag_dark"),
        (-0.32, 0.66, -0.04, 4.0, "sandbag"),
        (0.34, 0.66, 0.00, -3.0, "sandbag_dark"),
        (0.0, 0.84, 0.02, 1.0, "sandbag"),
    ]
    for x, y, z, yaw, mat in rows:
        _sandbag_ellipsoid(b, (x, y, z), (0.32, 0.145, 0.26), mat, yaw)
    # Loose tie cords and a few loose stones at the base.
    for x, z in ((-0.9, 0.28), (0.9, -0.26), (0.1, 0.36)):
        b.cylinder((x, 0.04, z), (x + 0.10, 0.09, z + 0.04), 0.016, 0.014, "canvas_dark", 6)
    b.ellipsoid((1.12, 0.09, 0.20), (0.16, 0.10, 0.13), "rock", 8, 5)
    b.ellipsoid((-1.12, 0.08, -0.18), (0.13, 0.09, 0.11), "rock_dark", 8, 5)


def _prop_barrel(b: ObjBuilder) -> None:
    # 200L steel drum, radius 0.34, height 1.0, base at y=0.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 1.0, 0.0), 0.33, 0.33, "barrel_green", 16)
    for y in (0.03, 0.28, 0.52, 0.76, 0.97):
        b.cylinder((0.0, y - 0.03, 0.0), (0.0, y + 0.03, 0.0), 0.352, 0.352, "steel_dark", 16)
    b.cylinder((0.0, 0.985, 0.0), (0.0, 1.005, 0.0), 0.335, 0.335, "metal_rust", 16)
    b.cylinder((0.0, 0.72, 0.0), (0.0, 0.90, 0.0), 0.336, 0.336, "metal_rust", 16)
    b.cylinder((0.14, 1.005, 0.16), (0.14, 1.035, 0.16), 0.045, 0.042, "steel_dark", 10)
    b.cylinder((-0.16, 1.005, -0.10), (-0.16, 1.025, -0.10), 0.025, 0.024, "steel", 8)
    # Front hazard band.
    b.cylinder((0.0, 0.34, 0.0), (0.0, 0.46, 0.0), 0.339, 0.339, "cloth_white", 16)


def _prop_hut(b: ObjBuilder) -> None:
    # Field hut with open doorway, pitched roof, stovepipe and timber framing.
    b.box((0.0, 0.06, 0.0), (2.72, 0.12, 2.34), "rock")
    # Back and side walls.
    b.box((0.0, 1.05, -1.06), (2.60, 1.98, 0.12), "plaster_dark")
    b.box((-1.24, 1.05, 0.0), (0.12, 1.98, 2.18), "plaster")
    b.box((1.24, 1.05, 0.0), (0.12, 1.98, 2.18), "plaster_dark")
    # Front wall with doorway gap (opening x -0.45..0.45, y 0..1.78).
    b.box((-0.85, 1.05, 1.06), (0.78, 1.98, 0.12), "plaster")
    b.box((0.85, 1.05, 1.06), (0.78, 1.98, 0.12), "plaster_dark")
    b.box((0.0, 1.88, 1.06), (0.94, 0.32, 0.12), "plaster")
    # Dark interior recess, floorboards, and an open door.
    b.box((0.0, 0.96, 0.78), (0.90, 1.84, 0.06), "wood_dark")
    b.box((0.0, 0.10, 0.55), (0.88, 0.08, 0.86), "wood")
    for i in range(3):
        b.box((-0.28 + i * 0.28, 0.15, 0.55), (0.24, 0.04, 0.82), "wood_light")
    with b.placed((0.48, 0.92, 1.16), -58.0):
        b.box((0.0, 0.0, 0.0), (0.78, 1.72, 0.07), "wood_dark")
        b.box((0.0, 0.34, 0.045), (0.72, 0.10, 0.02), "wood")
        b.box((0.0, -0.34, 0.045), (0.72, 0.10, 0.02), "wood")
        b.box((0.30, 0.0, 0.06), (0.05, 0.16, 0.03), "brass")
    # Timber framing: sill, corner posts, header, braces.
    for sx in (-1.26, 1.26):
        for sz in (-1.08, 1.08):
            b.box((sx, 1.02, sz), (0.12, 2.04, 0.12), "wood_dark")
        b.beam((sx, 0.10, -1.10), (sx, 0.10, 1.10), 0.10, 0.12, 0.10, 0.12, "wood_dark")
        b.beam((sx, 2.02, -1.12), (sx, 2.02, 1.12), 0.11, 0.13, 0.11, 0.13, "wood_dark")
        b.beam((sx, 0.86, 1.10), (sx, 0.86, -1.10), 0.08, 0.10, 0.08, 0.10, "wood_dark")
        b.beam((sx, 1.36, 1.12), (sx, 1.36, -1.12), 0.08, 0.10, 0.08, 0.10, "wood_dark")
    b.beam((-1.30, 0.12, 1.08), (1.30, 0.12, 1.08), 0.10, 0.12, 0.10, 0.12, "wood_dark")
    b.beam((-1.30, 2.02, 1.08), (1.30, 2.02, 1.08), 0.12, 0.13, 0.12, 0.13, "wood_dark")
    b.beam((-0.48, 0.10, 1.10), (-0.48, 1.80, 1.10), 0.09, 0.11, 0.09, 0.11, "wood_dark")
    b.beam((0.48, 0.10, 1.10), (0.48, 1.80, 1.10), 0.09, 0.11, 0.09, 0.11, "wood_dark")
    b.beam((-0.48, 1.80, 1.10), (0.48, 1.80, 1.10), 0.10, 0.11, 0.10, 0.11, "wood_dark")
    # Side window with dark glass and cross frame.
    b.box((1.305, 1.35, -0.15), (0.035, 0.58, 0.72), "glass_dark")
    for wy in (1.06, 1.64):
        b.box((1.325, wy, -0.15), (0.06, 0.07, 0.82), "wood_dark")
    for wz in (-0.53, 0.23):
        b.box((1.325, 1.35, wz), (0.06, 0.64, 0.07), "wood_dark")
    b.box((1.33, 1.35, -0.15), (0.06, 0.58, 0.05), "wood_dark")
    b.box((1.33, 1.35, -0.15), (0.06, 0.05, 0.72), "wood_dark")
    # Pitched roof slabs + ridge + battens.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 0.62, 2.84, 1.72, 2.66, 38.0, 8)
    b.cylinder((0.0, 3.43, -1.36), (0.0, 3.43, 1.36), 0.085, 0.085, "roof_dark", 8)
    for i in range(7):
        z = -1.28 + i * 0.42
        for side in (-1.0, 1.0):
            b.beam((0.0, 3.44, z), (side * 1.44, 2.42, z), 0.055, 0.06, 0.055, 0.06, "wood_dark")
    # Stovepipe and cap.
    b.cylinder((0.78, 2.20, -0.55), (0.78, 3.62, -0.55), 0.085, 0.075, "steel_dark", 10)
    b.cylinder((0.78, 3.62, -0.55), (0.78, 3.70, -0.55), 0.13, 0.13, "metal_rust", 10)
    # Sandbags stacked against front corners.
    for sx in (-1.16, 1.16):
        _sandbag_ellipsoid(b, (sx, 0.16, 1.18), (0.28, 0.13, 0.22), "sandbag", 8.0 * sx)
        _sandbag_ellipsoid(b, (sx * 0.95, 0.38, 1.14), (0.26, 0.12, 0.21), "sandbag_dark", -5.0 * sx)


def _add_roof_slab(b: ObjBuilder, side: float, center_x: float, center_y: float, span: float, depth: float, slope_deg: float, ribs: int) -> None:
    """Add one tilted corrugated roof panel."""
    with b.placed((center_x * side, center_y, 0.0)):
        slab_basis = basis_from_euler(0.0, 0.0, -slope_deg * side)
        b.box((0.0, 0.0, 0.0), (span, 0.12, depth), "roof", slab_basis)
        b.box((0.0, 0.065, 0.0), (span * 0.99, 0.025, depth * 0.98), "roof_dark", slab_basis)
        if ribs > 0:
            for i in range(ribs):
                z = -depth * 0.46 + i * (depth * 0.92 / max(1, ribs - 1))
                b.box((0.0, 0.09, z), (span * 0.97, 0.03, 0.045), "roof_dark", slab_basis)


def _prop_watchtower(b: ObjBuilder) -> None:
    # Timber watchtower, base at y=0, footprint ~2.0 x 2.0, roof peak ~4.6.
    for sx in (-0.82, 0.82):
        for sz in (-0.82, 0.82):
            b.beam((sx, 0.0, sz), (sx * 0.72, 2.62, sz * 0.72), 0.13, 0.13, 0.11, 0.11, "wood_dark")
            b.box((sx, 0.06, sz), (0.22, 0.12, 0.22), "steel_dark")
    # Cross braces on all four sides.
    for y0, y1, inset in ((0.35, 1.40, 0.78), (1.35, 2.45, 0.72)):
        for a in (-1.0, 1.0):
            b.beam((-inset, y0, a * inset), (inset, y1, a * inset), 0.055, 0.07, 0.055, 0.07, "wood")
            b.beam((inset, y0, a * inset), (-inset, y1, a * inset), 0.055, 0.07, 0.055, 0.07, "wood")
            b.beam((a * inset, y0, -inset), (a * inset, y1, inset), 0.055, 0.07, 0.055, 0.07, "wood")
            b.beam((a * inset, y0, inset), (a * inset, y1, -inset), 0.055, 0.07, 0.055, 0.07, "wood")
    # Platform deck and joists.
    b.box((0.0, 2.62, 0.0), (2.24, 0.14, 2.24), "wood")
    for i in range(7):
        x = -0.90 + i * 0.30
        b.box((x, 2.705, 0.0), (0.26, 0.035, 2.16), "wood_light")
    for sx in (-0.88, 0.88):
        for sz in (-0.88, 0.88):
            b.box((sx, 2.54, sz), (0.18, 0.10, 0.18), "wood_dark")
    # Railing posts and rails.
    for sx in (-1.04, 0.0, 1.04):
        b.box((sx, 3.12, -1.04), (0.10, 0.82, 0.10), "wood_dark")
    for sz in (-1.04, 0.0, 1.04):
        b.box((1.04, 3.12, sz), (0.10, 0.82, 0.10), "wood_dark")
        if abs(sz) > 0.1:
            b.box((-1.04, 3.12, sz), (0.10, 0.82, 0.10), "wood_dark")
    for y in (2.96, 3.42):
        b.beam((-1.08, y, -1.04), (1.08, y, -1.04), 0.08, 0.07, 0.08, 0.07, "wood")
        b.beam((-1.08, y, 1.04), (-0.30, y, 1.04), 0.08, 0.07, 0.08, 0.07, "wood")
        b.beam((0.30, y, 1.04), (1.08, y, 1.04), 0.08, 0.07, 0.08, 0.07, "wood")
        b.beam((1.04, y, -1.08), (1.04, y, 1.08), 0.08, 0.07, 0.08, 0.07, "wood")
        b.beam((-1.04, y, -1.08), (-1.04, y, 1.08), 0.08, 0.07, 0.08, 0.07, "wood")
    # Roof posts and corrugated canopy.
    for sx in (-0.98, 0.98):
        for sz in (-0.98, 0.98):
            b.beam((sx, 2.72, sz), (sx * 0.94, 4.02, sz * 0.94), 0.11, 0.11, 0.10, 0.10, "wood_dark")
    for side in (-1.0, 1.0):
        with b.placed((side * 0.56, 4.30, 0.0)):
            b2 = basis_from_euler(0.0, 0.0, -24.0 * side)
            b.box((0.0, 0.0, 0.0), (1.44, 0.09, 2.38), "roof", b2)
            b.box((0.0, 0.055, 0.0), (1.42, 0.025, 2.34), "roof_dark", b2)
    b.cylinder((0.0, 4.60, -1.18), (0.0, 4.60, 1.18), 0.065, 0.065, "wood_dark", 8)
    # Ladder on the front (+Z) side.
    for sx in (-0.22, 0.22):
        b.beam((sx, 0.05, 1.06), (sx, 2.62, 1.06), 0.065, 0.065, 0.060, 0.060, "wood")
    for i in range(7):
        y = 0.36 + i * 0.34
        b.box((0.0, y, 1.05), (0.50, 0.055, 0.065), "wood_light")
    # Searchlight on the platform corner.
    b.cylinder((0.64, 2.78, 0.62), (0.64, 3.28, 0.62), 0.035, 0.035, "steel_dark", 8)
    b.cylinder((0.64, 3.20, 0.62), (0.64, 3.46, 0.62), 0.15, 0.18, "steel_dark", 12)
    b.cylinder((0.64, 3.46, 0.62), (0.64, 3.49, 0.62), 0.175, 0.175, "lens_amber", 12)
    # Sandbags on platform edge.
    for sx in (-0.52, 0.0, 0.52):
        _sandbag_ellipsoid(b, (sx, 2.88, 0.86), (0.27, 0.13, 0.20), "sandbag" if sx <= 0.0 else "sandbag_dark", 4.0 * sx)


def _prop_radio(b: ObjBuilder) -> None:
    # Field radio station on a supply table, base at y=0, about 1.0 x 2.0 x 0.7.
    b.box((0.0, 0.44, 0.0), (0.96, 0.10, 0.60), "wood")
    for sx in (-0.42, 0.42):
        for sz in (-0.24, 0.24):
            b.box((sx, 0.21, sz), (0.09, 0.42, 0.09), "wood_dark")
            b.box((sx, 0.02, sz), (0.13, 0.04, 0.13), "wood_dark")
    b.beam((-0.44, 0.22, 0.25), (0.44, 0.22, 0.25), 0.06, 0.06, 0.06, 0.06, "wood_dark")
    # Radio transceiver body with front panel.
    b.box((0.0, 0.72, 0.0), (0.62, 0.46, 0.36), "barrel_green")
    b.box((0.0, 0.72, 0.19), (0.58, 0.42, 0.035), "steel_dark")
    b.box((0.0, 0.90, 0.215), (0.42, 0.09, 0.02), "lens_amber")
    b.box((0.0, 0.90, 0.230), (0.33, 0.035, 0.01), "glass_dark")
    # Knobs, switches, speaker grille.
    for i in range(4):
        x = -0.21 + i * 0.14
        b.cylinder((x, 0.70, 0.205), (x, 0.70, 0.255), 0.032, 0.028, "brass", 10)
        b.box((x, 0.70, 0.258), (0.010, 0.036, 0.008), "steel_dark")
    for i in range(7):
        b.box((-0.18 + i * 0.06, 0.58, 0.215), (0.025, 0.075, 0.018), "steel")
    b.box((0.20, 0.55, 0.228), (0.16, 0.05, 0.02), "steel")
    # Carry handle, side vents, battery cable.
    b.beam((-0.18, 0.96, 0.0), (0.18, 0.96, 0.0), 0.035, 0.035, 0.035, 0.035, "steel_dark")
    for i in range(3):
        b.box((-0.32, 0.62 + i * 0.09, 0.10), (0.025, 0.035, 0.16), "steel_dark")
    b.cylinder((-0.28, 0.52, -0.15), (-0.44, 0.20, -0.28), 0.025, 0.025, "leather_dark", 7)
    b.box((-0.38, 0.30, -0.38), (0.34, 0.32, 0.24), "barrel_green")
    b.box((-0.38, 0.47, -0.38), (0.37, 0.03, 0.27), "steel_dark")
    # Handset hanging on the side.
    b.box((0.37, 0.73, 0.06), (0.11, 0.30, 0.08), "steel_dark")
    for y in (0.81, 0.65):
        b.ellipsoid((0.37, y, 0.12), (0.055, 0.070, 0.055), "steel_dark", 8, 5)
    b.cylinder((0.36, 0.58, 0.10), (0.30, 0.46, 0.02), 0.020, 0.020, "leather_dark", 7)
    # Whip antenna mast and coil.
    b.cylinder((0.26, 0.95, -0.10), (0.26, 1.15, -0.10), 0.045, 0.045, "steel_dark", 10)
    b.cylinder((0.26, 1.15, -0.10), (0.28, 2.05, -0.13), 0.018, 0.010, "steel", 8)
    b.ellipsoid((0.28, 2.07, -0.13), (0.025, 0.035, 0.025), "brass", 6, 4)
    # Logbook, mug, and map folio.
    b.box((-0.34, 0.505, 0.16), (0.20, 0.025, 0.15), "canvas")
    b.cylinder((0.34, 0.49, 0.20), (0.34, 0.59, 0.20), 0.042, 0.046, "steel", 10)
    b.cylinder((0.34, 0.59, 0.20), (0.34, 0.60, 0.20), 0.038, 0.038, "glass_dark", 10)
    b.box((0.20, 0.505, -0.16), (0.26, 0.02, 0.18), "cloth_olive")


def _prop_flagpole(b: ObjBuilder) -> None:
    # Flag pole with stone base, base at y=0, height ~3.0.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.14, 0.0), 0.34, 0.30, "rock", 12)
    b.cylinder((0.0, 0.14, 0.0), (0.0, 0.22, 0.0), 0.24, 0.20, "rock_dark", 12)
    b.cylinder((0.0, 0.20, 0.0), (0.0, 0.48, 0.0), 0.15, 0.11, "steel_dark", 12)
    b.cylinder((0.0, 0.45, 0.0), (0.0, 2.92, 0.0), 0.060, 0.042, "wood", 10)
    b.cylinder((0.0, 2.90, 0.0), (0.0, 2.98, 0.0), 0.052, 0.075, "brass", 10)
    b.ellipsoid((0.0, 3.04, 0.0), (0.075, 0.085, 0.075), "brass", 9, 5)
    b.box((0.09, 0.66, 0.0), (0.11, 0.05, 0.05), "brass")
    b.cylinder((0.10, 0.63, 0.0), (0.10, 0.44, 0.0), 0.018, 0.018, "canvas", 6)
    # Stacked ammo crate at base.
    b.box((0.36, 0.16, 0.18), (0.40, 0.30, 0.34), "wood")
    b.box((0.36, 0.33, 0.18), (0.42, 0.04, 0.36), "wood_dark")


def _prop_flag(b: ObjBuilder) -> None:
    # Cloth flag hinged at its left edge (x=0), centered on y=0, extends +X.
    cols, rows = 8, 4
    width, height = 1.10, 0.58
    grid = []
    for r in range(rows + 1):
        row = []
        for c in range(cols + 1):
            u = c / cols
            v = r / rows
            x = u * width
            y = (v - 0.5) * height * (1.0 - 0.06 * u)
            z = math.sin(u * math.pi * 2.4 + v * 0.8) * 0.075 * u + math.sin(u * 5.0) * 0.02
            row.append((x, y, z))
        grid.append(row)
    def mat_for(c: int, r: int) -> str:
        if r == 0:
            return "cloth_red"
        if 2 <= c <= 4 and 1 <= r <= 2:
            return "cloth_white"
        return "cloth_olive"
    for r in range(rows):
        for c in range(cols):
            pts = [grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]]
            mat = mat_for(c, r)
            # Slight double-sided thickness so both sides render.
            for flip in (False, True):
                p = list(reversed(pts)) if flip else pts
                n = vnorm(vcross(vsub(p[1], p[0]), vsub(p[2], p[0])))
                if n[2] * (1 if not flip else -1) < 0.0:
                    n = vmul(n, -1.0)
                b.quad(p, mat, n)
    # Sleeve hoops attaching the cloth to the pole.
    for r in range(rows):
        b.cylinder((0.0, grid[r][0][1], 0.0), (0.0, grid[r + 1][0][1], 0.0), 0.025, 0.025, "canvas", 8)


def _prop_beacon(b: ObjBuilder) -> None:
    # Extraction beacon mast with tripod, lamp, dish and supply box, base y=0.
    for ang in (0, 120, 240):
        a = math.radians(ang)
        foot = (math.cos(a) * 0.52, 0.0, math.sin(a) * 0.52)
        b.beam(foot, (0.0, 0.86, 0.0), 0.07, 0.07, 0.055, 0.055, "steel_dark")
        b.box((foot[0], 0.05, foot[2]), (0.16, 0.10, 0.16), "steel_dark")
    b.box((0.0, 0.36, 0.0), (0.52, 0.34, 0.44), "barrel_green")
    b.box((0.0, 0.55, 0.0), (0.56, 0.04, 0.48), "steel")
    b.cylinder((0.0, 0.82, 0.0), (0.0, 1.02, 0.0), 0.11, 0.12, "steel_dark", 12)
    b.cylinder((0.0, 1.02, 0.0), (0.0, 1.42, 0.0), 0.075, 0.065, "steel", 12)
    # Signal lamp cage and green lens.
    b.cylinder((0.0, 1.42, 0.0), (0.0, 1.70, 0.0), 0.14, 0.14, "steel_dark", 12)
    for i in range(6):
        a = math.radians(i * 60)
        b.beam((math.cos(a) * 0.14, 1.42, math.sin(a) * 0.14), (math.cos(a) * 0.14, 1.70, math.sin(a) * 0.14), 0.025, 0.025, 0.025, 0.025, "steel")
    b.ellipsoid((0.0, 1.56, 0.0), (0.125, 0.145, 0.125), "lamp_green", 12, 7)
    b.cylinder((0.0, 1.70, 0.0), (0.0, 1.80, 0.0), 0.16, 0.06, "steel_dark", 12)
    b.cylinder((0.0, 1.80, 0.0), (0.0, 2.26, 0.0), 0.022, 0.012, "steel", 8)
    b.ellipsoid((0.0, 2.28, 0.0), (0.035, 0.045, 0.035), "lamp_red", 7, 4)
    # Rotating radar dish on the side.
    b.cylinder((0.24, 1.22, 0.0), (0.42, 1.30, 0.0), 0.030, 0.030, "steel_dark", 8)
    with b.placed((0.56, 1.36, 0.0), 0.0):
        b2 = basis_from_euler(0.0, 0.0, 24.0)
        b.cylinder((0.0, -0.05, 0.0), (0.0, 0.03, 0.0), 0.23, 0.27, "steel_light", 14)
        b.cylinder((0.0, 0.03, 0.0), (0.0, 0.05, 0.0), 0.24, 0.24, "steel_dark", 14)
        b.cylinder((0.0, 0.05, 0.0), (0.0, 0.23, 0.0), 0.012, 0.010, "steel", 6)
        b.ellipsoid((0.0, 0.23, 0.0), (0.035, 0.035, 0.035), "brass", 6, 4)
    # Sandbag and cable drum around the base.
    _sandbag_ellipsoid(b, (-0.52, 0.15, 0.50), (0.30, 0.13, 0.22), "sandbag", 12.0)
    _sandbag_ellipsoid(b, (-0.14, 0.15, 0.62), (0.29, 0.13, 0.22), "sandbag_dark", -8.0)
    b.cylinder((0.46, 0.15, 0.40), (0.78, 0.15, 0.40), 0.075, 0.075, "leather_dark", 10)
    b.cylinder((0.79, 0.42, 0.40), (0.81, 0.42, 0.40), 0.20, 0.20, "wood_dark", 12)
    b.cylinder((0.83, 0.42, 0.40), (0.85, 0.42, 0.40), 0.20, 0.20, "wood_dark", 12)
    b.cylinder((0.80, 0.42, 0.40), (0.84, 0.42, 0.40), 0.11, 0.11, "steel_dark", 10)


def _prop_pine_tree(b: ObjBuilder) -> None:
    # Layered pine, base at y=0, about 2.1 wide and 4.3 tall.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.36, 0.0), 0.24, 0.16, "rock_dark", 8)
    b.cylinder((0.0, 0.10, 0.0), (0.0, 1.55, 0.0), 0.20, 0.11, "bark", 10)
    b.cylinder((0.0, 1.50, 0.0), (0.0, 4.20, 0.0), 0.115, 0.025, "bark", 9)
    for i, (y, r, h, x, z, mat) in enumerate((
        (1.45, 1.10, 1.55, 0.04, -0.03, "pine_dark"),
        (2.15, 0.94, 1.45, -0.05, 0.05, "pine"),
        (2.80, 0.76, 1.35, 0.05, 0.02, "pine_dark"),
        (3.40, 0.56, 1.25, -0.02, -0.04, "pine"),
        (3.96, 0.36, 0.95, 0.02, 0.01, "pine_dark"),
    )):
        with b.placed((x, y, z), i * 17.0):
            # Conical skirt with a drooping rim, built from radial wedges.
            sides = 10
            apex = (0.0, h, 0.0)
            rim = []
            for s in range(sides):
                a = 2.0 * math.pi * s / sides
                rr = r * (0.92 + 0.10 * math.sin(a * 3.0 + i))
                rim.append((math.cos(a) * rr, 0.0, math.sin(a) * rr))
            mid = []
            for s in range(sides):
                a = 2.0 * math.pi * s / sides
                rr = r * 0.58
                mid.append((math.cos(a) * rr, h * 0.48, math.sin(a) * rr))
            for s in range(sides):
                t = (s + 1) % sides
                b.tri(rim[s], rim[t], mid[t], mat, (rim[s][0], 0.3, rim[s][2]))
                b.tri(rim[s], mid[t], mid[s], mat, (rim[s][0], 0.4, rim[s][2]))
                b.tri(mid[s], mid[t], apex, mat, (mid[s][0], 0.6, mid[s][2]))
                # underside so the skirt reads as thick foliage from below
                b.tri(rim[t], rim[s], (0.0, h * 0.22, 0.0), "pine_dark", (rim[s][0], -0.6, rim[s][2]))
    # Small rocks and roots at the base.
    b.ellipsoid((0.45, 0.09, 0.28), (0.20, 0.12, 0.16), "rock", 8, 5)
    b.ellipsoid((-0.40, 0.08, -0.34), (0.16, 0.10, 0.14), "rock_dark", 8, 5)


def _prop_village_house(b: ObjBuilder) -> None:
    # Damaged two-storey village house, base at y=0, footprint ~5.2 x 4.3, ridge ~5.3.
    b.box((0.0, 0.18, 0.0), (5.2, 0.36, 4.25), "rock")
    b.box((0.0, 0.40, 0.0), (5.0, 0.08, 4.05), "rock_dark")
    # Main plaster wall block.
    b.box((0.0, 1.65, 0.0), (4.8, 2.46, 3.8), "plaster")
    # Plinth band, corner posts, and floor-level timber band.
    b.box((0.0, 0.52, 0.0), (4.86, 0.12, 3.86), "rock_dark")
    for sx in (-2.38, 2.38):
        for sz in (-1.88, 1.88):
            b.box((sx, 1.66, sz), (0.18, 2.44, 0.18), "wood_dark")
    for sz in (-1.93, 1.93):
        b.box((0.0, 2.84, sz), (4.9, 0.14, 0.10), "wood_dark")
        b.box((0.0, 0.66, sz), (4.8, 0.10, 0.08), "wood_dark")
    for sx in (-2.44, 2.44):
        b.box((sx, 2.84, 0.0), (0.10, 0.14, 3.86), "wood_dark")
        b.box((sx, 0.66, 0.0), (0.08, 0.10, 3.8), "wood_dark")
    # Gable triangles, ridge beams, and exposed rafters.
    for sz in (-1.89, 1.89):
        out = (0.0, 0.0, 1.0 if sz > 0.0 else -1.0)
        b.tri((-2.40, 2.85, sz), (2.40, 2.85, sz), (0.0, 4.76, sz), "plaster", out)
        zf = sz + 0.07 * (1.0 if sz > 0.0 else -1.0)
        b.beam((-2.30, 2.94, zf), (0.0, 4.70, zf), 0.11, 0.11, 0.11, 0.11, "wood_dark", (0.0, 0.0, 1.0))
        b.beam((2.30, 2.94, zf), (0.0, 4.70, zf), 0.11, 0.11, 0.11, 0.11, "wood_dark", (0.0, 0.0, 1.0))
        b.box((0.0, 3.78, zf), (0.12, 1.78, 0.09), "wood_dark")
        b.box((0.0, 3.22, zf), (4.55, 0.10, 0.09), "wood_dark")
    # Pitched roof with dark ribs, ridge cap, and chimney.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 1.28, 3.86, 3.05, 4.62, 36.0, 11)
    b.cylinder((0.0, 4.80, -2.28), (0.0, 4.80, 2.28), 0.095, 0.095, "roof_dark", 10)
    b.box((-1.55, 4.20, -1.05), (0.55, 1.92, 0.55), "brick")
    b.box((-1.55, 5.20, -1.05), (0.66, 0.12, 0.66), "rock_dark")
    b.box((-1.55, 4.42, -1.05), (0.60, 0.08, 0.60), "brick_dark")
    # Front (+Z) door with frame, panels, step, and knob.
    b.box((1.22, 1.38, 1.94), (1.16, 2.02, 0.11), "wood_dark")
    b.box((1.22, 1.36, 1.99), (0.92, 1.82, 0.06), "wood")
    b.box((1.22, 0.95, 2.03), (0.68, 0.54, 0.025), "wood_dark")
    b.box((1.22, 1.66, 2.03), (0.68, 0.54, 0.025), "wood_dark")
    b.ellipsoid((1.58, 1.34, 2.04), (0.045, 0.045, 0.030), "brass", 7, 4)
    b.box((1.22, 0.10, 2.28), (1.36, 0.18, 0.62), "rock")
    b.box((1.22, 0.02, 2.58), (1.55, 0.12, 0.42), "rock_dark")
    # Front windows and open shutters with muntins.
    for wx in (-1.40,):
        b.box((wx, 1.70, 1.94), (1.23, 1.38, 0.09), "wood_dark")
        b.box((wx, 1.70, 1.99), (0.98, 1.12, 0.05), "glass_dark")
        b.box((wx, 1.70, 2.03), (0.06, 1.12, 0.03), "wood")
        b.box((wx, 1.70, 2.03), (0.98, 0.06, 0.03), "wood")
        b.box((wx - 0.74, 1.70, 1.96), (0.32, 1.26, 0.07), "wood_dark")
        b.box((wx + 0.74, 1.70, 1.96), (0.32, 1.26, 0.07), "wood_dark")
        for sy in (1.35, 1.70, 2.05):
            b.box((wx - 0.74, sy, 2.00), (0.26, 0.045, 0.025), "wood")
            b.box((wx + 0.74, sy, 2.00), (0.26, 0.045, 0.025), "wood")
    b.box((0.0, 1.70, 1.94), (0.95, 1.30, 0.08), "wood_dark")
    b.box((0.0, 1.70, 1.98), (0.76, 1.08, 0.05), "glass_dark")
    b.box((0.0, 1.70, 2.02), (0.05, 1.08, 0.03), "wood")
    b.box((0.0, 1.70, 2.02), (0.76, 0.05, 0.03), "wood")
    # Attic window in the front gable.
    b.box((0.0, 3.55, 1.94), (0.66, 0.78, 0.09), "wood_dark")
    b.box((0.0, 3.55, 1.99), (0.46, 0.56, 0.05), "glass_dark")
    b.box((0.0, 3.55, 2.03), (0.05, 0.56, 0.03), "wood")
    # Side windows (+X has two, -X has one) and exposed damaged brickwork.
    for wz in (-0.95, 0.95):
        b.box((2.41, 1.68, wz), (0.09, 1.28, 1.05), "wood_dark")
        b.box((2.45, 1.68, wz), (0.05, 1.02, 0.84), "glass_dark")
        b.box((2.48, 1.68, wz), (0.03, 1.02, 0.055), "wood")
        b.box((2.48, 1.68, wz), (0.03, 0.055, 0.84), "wood")
    b.box((-2.41, 1.68, -0.85), (0.09, 1.28, 1.05), "wood_dark")
    b.box((-2.45, 1.68, -0.85), (0.05, 1.02, 0.84), "glass_dark")
    b.box((-2.48, 1.68, -0.85), (0.03, 1.02, 0.055), "wood")
    b.box((-2.48, 1.68, -0.85), (0.03, 0.055, 0.84), "wood")
    b.box((-2.42, 1.42, 0.92), (0.06, 1.32, 1.48), "brick")
    b.box((-2.44, 1.42, 0.92), (0.03, 0.075, 1.36), "brick_dark")
    b.box((-2.44, 1.76, 0.92), (0.03, 0.075, 1.36), "brick_dark")
    b.box((-2.42, 2.28, 0.34), (0.07, 0.42, 0.55), "plaster_dark")
    # Rear window and scorched rear plaster patch.
    b.box((-1.28, 1.70, -1.94), (1.18, 1.32, 0.09), "wood_dark")
    b.box((-1.28, 1.70, -1.99), (0.94, 1.08, 0.05), "glass_dark")
    b.box((-1.28, 1.70, -2.03), (0.06, 1.08, 0.03), "wood")
    b.box((-1.28, 1.70, -2.03), (0.94, 0.06, 0.03), "wood")
    b.box((0.72, 1.42, -1.93), (1.35, 1.35, 0.07), "brick_dark")
    b.box((1.05, 1.94, -1.97), (0.58, 0.22, 0.04), "charred")
    # Collapsed roof corner rafters and a fallen beam on the +X eave.
    b.beam((2.25, 2.96, 1.55), (2.95, 2.36, 1.85), 0.09, 0.13, 0.07, 0.10, "wood_dark")
    b.beam((2.55, 3.20, 1.20), (3.10, 2.70, 1.45), 0.08, 0.10, 0.06, 0.08, "charred")
    b.box((2.78, 2.42, 2.05), (0.62, 0.10, 0.14), "roof_dark", basis_from_euler(12.0, 24.0, -20.0))


def _prop_ruin_wall(b: ObjBuilder) -> None:
    # Broken brick and plaster wall with a real window opening, length ~4.6, height ~2.9.
    b.box((0.0, 0.15, 0.0), (4.6, 0.30, 0.88), "rock_dark")
    # Left pier with window gap (x -1.46..-0.58, y 1.14..2.10).
    b.box((-1.82, 1.42, 0.0), (0.72, 2.24, 0.68), "brick")
    b.box((-1.02, 0.72, 0.0), (0.86, 0.84, 0.68), "brick_dark")
    b.box((-1.02, 2.34, 0.0), (0.86, 0.48, 0.68), "brick")
    b.box((-1.02, 2.61, 0.0), (0.58, 0.18, 0.60), "brick_dark", basis_from_euler(0.0, 6.0, 4.0))
    b.box((-1.82, 1.02, 0.36), (0.76, 0.10, 0.06), "rock")
    b.box((-1.82, 2.22, 0.35), (0.70, 0.46, 0.05), "plaster_dark")
    b.box((-1.52, 1.66, 0.355), (0.16, 1.02, 0.03), "plaster_dark")
    # Right lower broken chunk with plaster remnants.
    b.box((1.20, 0.95, 0.0), (1.92, 1.32, 0.66), "brick")
    b.box((1.18, 1.12, 0.34), (1.42, 0.88, 0.05), "plaster_dark")
    b.box((0.72, 1.18, 0.345), (0.50, 0.65, 0.035), "plaster")
    b.box((1.72, 1.66, 0.0), (0.56, 0.38, 0.62), "brick_dark", basis_from_euler(0.0, 8.0, -7.0))
    b.box((1.08, 1.70, 0.0), (0.48, 0.30, 0.58), "brick", basis_from_euler(4.0, -5.0, 5.0))
    b.box((1.95, 1.42, 0.0), (0.30, 0.68, 0.58), "brick", basis_from_euler(0.0, 4.0, 10.0))
    # Exposed brick courses along broken top edges.
    for i in range(4):
        b.box((-1.86 + i * 0.16, 2.58 + (i % 2) * 0.07, 0.0), (0.13, 0.12, 0.72), "brick_dark")
    for i in range(3):
        b.box((0.62 + i * 0.17, 1.88 + (i % 2) * 0.05, 0.0), (0.14, 0.10, 0.62), "brick_dark")
    # Charred beam jutting out of the wall and rubble at the base.
    b.beam((-0.58, 2.04, 0.08), (1.02, 2.46, 0.42), 0.10, 0.13, 0.07, 0.09, "charred")
    b.beam((-0.70, 2.14, -0.12), (-1.42, 2.52, -0.34), 0.09, 0.11, 0.07, 0.08, "wood_dark")
    rubble = (
        ((-0.25, 0.14, 0.55), (0.30, 0.15, 0.24), "rock"),
        ((0.28, 0.12, 0.62), (0.22, 0.12, 0.20), "brick_dark"),
        ((0.92, 0.13, -0.58), (0.28, 0.14, 0.24), "rock_dark"),
        ((-0.82, 0.11, 0.68), (0.18, 0.10, 0.16), "brick"),
        ((2.40, 0.13, 0.22), (0.26, 0.14, 0.22), "rock"),
        ((-2.36, 0.12, -0.32), (0.24, 0.13, 0.20), "brick_dark"),
        ((0.20, 0.09, 0.78), (0.16, 0.09, 0.15), "rock_dark"),
    )
    for pos, radii, mat in rubble:
        b.ellipsoid(pos, radii, mat, 8, 5)


def _prop_bunker(b: ObjBuilder) -> None:
    # Reinforced concrete pillbox with embrasure, steel door, and roof lip.
    b.box((0.0, 0.14, 0.0), (4.45, 0.28, 3.85), "concrete_dark")
    # Rear and side walls.
    b.box((0.0, 1.17, -1.62), (4.0, 1.78, 0.44), "concrete")
    b.box((-1.84, 1.17, 0.0), (0.44, 1.78, 3.42), "concrete_dark")
    b.box((1.84, 1.17, 0.0), (0.44, 1.78, 3.42), "concrete_dark")
    # Front wall with dark firing slit.
    b.box((-1.36, 1.17, 1.68), (1.34, 1.78, 0.44), "concrete")
    b.box((1.36, 1.17, 1.68), (1.34, 1.78, 0.44), "concrete")
    b.box((0.0, 0.76, 1.68), (1.52, 0.74, 0.44), "concrete_dark")
    b.box((0.0, 1.84, 1.68), (1.52, 0.44, 0.44), "concrete")
    b.box((0.0, 1.38, 1.52), (1.48, 0.40, 0.08), "steel_dark")
    b.box((0.0, 1.36, 1.91), (1.76, 0.09, 0.16), "concrete_dark")
    # Heavy roof slab with overhang, earth/scorched patch, and vent pipe.
    b.box((0.0, 2.14, 0.0), (4.62, 0.34, 4.02), "concrete_dark")
    b.box((0.0, 2.33, 0.0), (4.10, 0.06, 3.50), "concrete")
    b.box((-1.05, 2.37, 0.62), (1.35, 0.05, 1.10), "charred")
    b.ellipsoid((0.72, 2.36, -0.55), (1.05, 0.18, 0.82), "earth", 10, 4)
    b.ellipsoid((0.38, 2.48, -0.42), (0.62, 0.11, 0.50), "moss", 8, 3)
    b.cylinder((1.36, 2.28, -0.92), (1.36, 2.92, -0.92), 0.10, 0.085, "steel_dark", 9)
    b.cylinder((1.36, 2.92, -0.92), (1.36, 3.00, -0.92), 0.16, 0.14, "metal_rust", 9)
    # Steel side door (+X) with frame and rivets.
    b.box((2.07, 1.16, 0.36), (0.08, 1.52, 0.92), "steel_dark")
    b.box((2.10, 1.16, 0.36), (0.04, 1.30, 0.72), "metal_rust")
    for ry in (0.62, 1.16, 1.70):
        b.box((2.12, ry, 0.36), (0.03, 0.06, 0.74), "steel")
    b.ellipsoid((2.14, 1.14, 0.02), (0.03, 0.06, 0.06), "steel_light", 6, 4)
    # Sandbags and concrete rubble against the front corners.
    for sx, mat in ((-1.62, "sandbag"), (-1.12, "sandbag_dark"), (1.48, "sandbag"), (1.94, "sandbag_dark")):
        _sandbag_ellipsoid(b, (sx, 0.36, 2.06), (0.34, 0.15, 0.25), mat, 8.0 * sx)
    b.ellipsoid((0.78, 0.12, 2.02), (0.26, 0.13, 0.22), "rock_dark", 8, 5)
    b.ellipsoid((-0.48, 0.10, 2.00), (0.20, 0.11, 0.17), "concrete", 8, 5)
    # Reinforcing bars curling out of the roof slab edge.
    b.cylinder((1.65, 2.30, 1.88), (1.66, 2.62, 2.04), 0.022, 0.020, "steel_dark", 6)
    b.cylinder((-1.82, 2.30, 1.80), (-1.90, 2.54, 1.98), 0.022, 0.020, "steel_dark", 6)


def _prop_trench(b: ObjBuilder) -> None:
    # Trench parapet with revetment wall, sandbag lip, and duckboard walkway.
    for i, x in enumerate((-1.70, -0.85, 0.0, 0.85, 1.70)):
        b.ellipsoid((x, 0.20, -0.46), (0.72, 0.32, 0.42), "earth" if i % 2 == 0 else "earth_dark", 9, 5)
        b.ellipsoid((x * 0.92, 0.42, -0.38), (0.56, 0.22, 0.32), "earth_dark" if i % 2 == 0 else "earth", 8, 4)
    # Timber revetment backing and three horizontal planks.
    b.box((0.0, 0.50, -0.12), (4.08, 0.98, 0.08), "wood_dark")
    for y, mat, off in ((0.25, "wood", 0.02), (0.58, "plank", -0.02), (0.89, "wood", 0.03)):
        b.box((off, y, -0.065), (4.06, 0.27, 0.07), mat)
    # Vertical posts and cross braces.
    for x in (-2.00, -1.00, 0.0, 1.00, 2.00):
        b.box((x, 0.55, 0.00), (0.13, 1.10, 0.14), "wood_dark")
        b.box((x, 0.04, 0.02), (0.19, 0.08, 0.22), "steel_dark")
    for x in (-1.52, 0.52):
        b.beam((x - 0.34, 0.14, 0.01), (x + 0.34, 0.96, 0.01), 0.06, 0.08, 0.06, 0.08, "wood_dark", (0.0, 0.0, 1.0))
    # Corrugated sheet patches nailed over the planks.
    for x, w in ((-1.50, 0.86), (1.48, 0.82)):
        b.box((x, 0.62, 0.01), (w, 0.74, 0.035), "roof_dark")
        for k in range(5):
            rx = x - w * 0.4 + k * (w * 0.8 / 4.0)
            b.box((rx, 0.62, 0.035), (0.035, 0.72, 0.025), "roof")
    # Sandbag row crowning the parapet.
    lip = (
        (-1.76, "sandbag", 2.0), (-1.14, "sandbag_dark", -4.0), (-0.50, "sandbag", 3.0),
        (0.16, "sandbag_dark", -2.0), (0.82, "sandbag", 5.0), (1.46, "sandbag_dark", -6.0),
        (1.86, "sandbag", 2.0),
    )
    for x, mat, yaw in lip:
        _sandbag_ellipsoid(b, (x, 1.11, 0.09), (0.34, 0.13, 0.23), mat, yaw)
    # Duckboard walkway with runners and cross slats.
    b.box((0.0, 0.03, 0.46), (4.06, 0.06, 0.78), "earth_dark")
    for z in (0.20, 0.72):
        b.box((0.0, 0.095, z), (3.94, 0.07, 0.10), "wood_dark")
    for i in range(10):
        x = -1.78 + i * 0.395
        b.box((x, 0.135, 0.46), (0.27, 0.045, 0.66), "wood_light" if i % 2 == 0 else "wood")
    # Stakes, ammo tin, and a loose helmet at the ends of the position.
    for x in (-1.96, 1.96):
        b.cylinder((x, 0.02, 0.90), (x + 0.05, 0.64, 0.98), 0.035, 0.028, "wood_dark", 7)
    b.box((1.43, 0.30, 0.56), (0.46, 0.28, 0.30), "barrel_green")
    b.box((1.43, 0.455, 0.56), (0.50, 0.045, 0.34), "steel_dark")
    b.beam((1.20, 0.455, 0.56), (1.66, 0.455, 0.56), 0.035, 0.04, 0.035, 0.04, "steel", (0.0, 0.0, 1.0))
    b.ellipsoid((-1.42, 0.21, 0.62), (0.15, 0.10, 0.17), "helmet_enemy", 10, 4)


def _prop_rock_cluster(b: ObjBuilder) -> None:
    # Cluster of weathered boulders with moss caps, footprint ~2.6 x 2.0, height ~1.2.
    b.ellipsoid((0.15, 0.52, 0.0), (0.80, 0.60, 0.68), "rock", 11, 6, basis_from_euler(0.0, 24.0, 8.0))
    b.ellipsoid((0.45, 0.36, 0.32), (0.55, 0.42, 0.48), "rock_dark", 10, 5, basis_from_euler(6.0, -18.0, 0.0))
    b.ellipsoid((-0.08, 0.80, 0.05), (0.48, 0.30, 0.42), "rock", 10, 5, basis_from_euler(0.0, 12.0, -8.0))
    b.ellipsoid((-0.95, 0.28, 0.28), (0.46, 0.32, 0.40), "rock_dark", 9, 5, basis_from_euler(0.0, 40.0, 0.0))
    b.ellipsoid((0.98, 0.24, -0.35), (0.40, 0.27, 0.36), "rock", 9, 5, basis_from_euler(0.0, -20.0, 6.0))
    b.ellipsoid((-0.45, 0.10, 0.72), (0.20, 0.12, 0.16), "rock_dark", 8, 4)
    b.ellipsoid((0.55, 0.10, -0.72), (0.22, 0.12, 0.17), "rock", 8, 4)
    b.ellipsoid((-1.25, 0.09, -0.25), (0.16, 0.10, 0.14), "rock", 8, 4)
    b.ellipsoid((0.05, 0.98, 0.02), (0.38, 0.07, 0.31), "moss", 9, 4)
    b.ellipsoid((-0.93, 0.53, 0.28), (0.23, 0.055, 0.20), "moss", 8, 4)


def _prop_fence(b: ObjBuilder) -> None:
    # Split-rail wooden fence segment, length ~3.3, height ~1.2.
    for i, x in enumerate((-1.56, 0.0, 1.56)):
        yaw = (-4.0, 3.0, -2.0)[i]
        with b.placed((x, 0.0, 0.0), yaw):
            b.box((0.0, 0.57, 0.0), (0.15, 1.14, 0.15), "wood_dark")
            b.box((0.0, 1.16, 0.0), (0.18, 0.06, 0.18), "wood")
            b.box((0.0, 0.04, 0.0), (0.20, 0.08, 0.20), "rock_dark")
    # Rails with slight sag and one broken rail dangling.
    b.box((0.0, 0.86, 0.0), (3.26, 0.10, 0.075), "wood", basis_from_euler(0.0, 0.0, 1.2))
    b.box((0.0, 0.50, 0.0), (3.24, 0.10, 0.075), "wood_dark", basis_from_euler(0.0, 0.0, -1.0))
    b.box((-0.62, 1.05, 0.07), (1.86, 0.08, 0.06), "wood_light", basis_from_euler(0.0, 0.0, 2.0))
    b.beam((0.05, 0.52, 0.10), (1.42, 0.20, 0.17), 0.075, 0.10, 0.060, 0.085, "wood_dark", (0.0, 0.0, 1.0))
    # Nail plates and a tied wire loop.
    for x in (-1.56, 0.0, 1.56):
        b.box((x, 0.86, 0.05), (0.12, 0.05, 0.03), "steel_dark")
        b.box((x, 0.50, 0.05), (0.12, 0.05, 0.03), "steel_dark")
    b.cylinder((1.50, 0.98, 0.0), (1.68, 1.04, 0.06), 0.018, 0.018, "steel", 6)


def _prop_dead_tree(b: ObjBuilder) -> None:
    # Shell-shattered dead tree, base at y=0, height ~3.7.
    b.ellipsoid((0.0, 0.13, 0.0), (0.36, 0.17, 0.32), "charred", 9, 4)
    for ang in (0, 90, 180, 270):
        a = math.radians(ang)
        b.beam((math.cos(a) * 0.10, 0.14, math.sin(a) * 0.10), (math.cos(a) * 0.42, 0.0, math.sin(a) * 0.42), 0.11, 0.08, 0.05, 0.04, "bark", (0.0, 1.0, 0.0))
    b.cylinder((0.0, 0.0, 0.0), (0.06, 1.38, 0.03), 0.23, 0.15, "charred", 10)
    b.cylinder((0.06, 1.34, 0.03), (0.17, 2.72, 0.09), 0.15, 0.085, "bark", 9)
    b.cylinder((0.17, 2.68, 0.09), (0.23, 3.42, 0.12), 0.085, 0.02, "charred", 8, caps=False)
    # Broken limb stubs and jagged splinters.
    b.cylinder((0.13, 1.92, 0.06), (0.84, 2.48, 0.27), 0.072, 0.026, "charred", 8, caps=False)
    b.cylinder((0.84, 2.48, 0.27), (1.18, 2.62, 0.36), 0.026, 0.012, "bark", 7, caps=False)
    b.cylinder((0.11, 1.62, 0.05), (-0.62, 2.18, -0.16), 0.062, 0.020, "charred", 8, caps=False)
    b.cylinder((-0.62, 2.18, -0.16), (-0.96, 2.42, -0.22), 0.020, 0.008, "bark", 6, caps=False)
    b.cylinder((0.16, 2.32, 0.08), (0.52, 3.02, 0.18), 0.050, 0.018, "charred", 8, caps=False)
    b.cylinder((0.19, 2.86, 0.10), (-0.24, 3.38, -0.02), 0.038, 0.014, "charred", 7, caps=False)
    b.cylinder((0.08, 1.10, 0.04), (0.46, 1.42, 0.40), 0.055, 0.075, "bark", 8)
    # Splintered stumps and rubble at the base.
    b.cylinder((-0.26, 0.0, 0.18), (-0.38, 0.62, 0.26), 0.09, 0.025, "charred", 8, caps=False)
    b.ellipsoid((0.48, 0.08, 0.20), (0.17, 0.09, 0.14), "rock_dark", 7, 4)
    b.ellipsoid((-0.44, 0.07, -0.33), (0.14, 0.08, 0.12), "rock", 7, 4)


def _prop_barn(b: ObjBuilder) -> None:
    # Timber barn, base at y=0, footprint ~7.2 x 5.2, ridge ~5.9.
    b.box((0.0, 0.22, 0.0), (7.2, 0.44, 5.2), "rock")
    b.box((0.0, 0.46, 0.0), (7.0, 0.08, 5.0), "rock_dark")
    b.box((0.0, 1.64, 0.0), (6.8, 2.34, 4.8), "wood_dark")
    # Weatherboard battens and corner posts.
    for y in (0.72, 1.14, 1.56, 1.98, 2.40):
        for sz in (-2.43, 2.43):
            b.box((0.0, y, sz), (6.84, 0.06, 0.06), "wood")
        for sx in (-3.43, 3.43):
            b.box((sx, y, 0.0), (0.06, 0.06, 4.84), "wood")
    for sx in (-3.36, 3.36):
        for sz in (-2.36, 2.36):
            b.box((sx, 1.66, sz), (0.20, 2.42, 0.20), "wood_dark")
    # Stone plinth blocks along the long walls.
    for i in range(8):
        x = -3.0 + i * 0.86
        b.box((x, 0.30, 2.56), (0.72, 0.38, 0.10), "stone" if i % 2 == 0 else "stone_dark")
        b.box((x, 0.30, -2.56), (0.72, 0.38, 0.10), "stone_dark" if i % 2 == 0 else "stone")
    # Big front (+Z) double doors, one leaf hanging open.
    b.box((0.0, 1.28, 2.42), (2.36, 2.06, 0.10), "wood_dark")
    b.box((-0.58, 1.28, 2.47), (1.10, 1.94, 0.08), "wood")
    b.beam((-1.06, 2.20, 2.52), (0.06, 0.36, 2.52), 0.10, 0.05, 0.10, 0.05, "wood_dark", (0.0, 0.0, 1.0))
    b.beam((0.06, 2.20, 2.52), (-1.06, 0.36, 2.52), 0.10, 0.05, 0.10, 0.05, "wood_dark", (0.0, 0.0, 1.0))
    with b.placed((1.16, 1.28, 2.62), -66.0):
        b.box((0.0, 0.0, 0.0), (1.08, 1.92, 0.08), "wood")
        b.box((0.0, 0.55, 0.05), (0.98, 0.10, 0.03), "wood_dark")
        b.box((0.0, -0.55, 0.05), (0.98, 0.10, 0.03), "wood_dark")
        b.box((0.42, -0.02, 0.07), (0.06, 0.16, 0.03), "steel_dark")
    # Loft opening with hay spill and hoist beam.
    b.box((0.0, 3.36, 2.41), (1.22, 1.16, 0.08), "wood_dark")
    b.box((0.0, 3.30, 2.46), (1.02, 0.92, 0.05), "charred")
    b.ellipsoid((0.0, 3.20, 2.56), (0.54, 0.34, 0.26), "straw", 9, 5)
    b.beam((0.0, 3.92, 1.80), (0.0, 3.92, 3.05), 0.14, 0.16, 0.12, 0.14, "wood_dark")
    b.cylinder((0.0, 3.86, 2.84), (0.0, 3.42, 2.84), 0.025, 0.022, "bark", 6)
    # Front gable in vertical planks and exposed tie beam.
    for sz in (-2.41, 2.41):
        out = (0.0, 0.0, 1.0 if sz > 0.0 else -1.0)
        b.tri((-3.42, 2.82, sz), (3.42, 2.82, sz), (0.0, 5.08, sz), "wood_dark", out)
    b.box((0.0, 2.88, 2.45), (6.7, 0.16, 0.14), "wood")
    # Pitched roof with weathered patches and ridge cap.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 1.88, 3.96, 4.14, 5.86, 34.0, 12)
    b.cylinder((0.0, 5.58, -2.96), (0.0, 5.58, 2.96), 0.10, 0.10, "roof_dark", 10)
    b.box((1.42, 4.52, 1.30), (1.72, 0.08, 1.46), "roof_dark", basis_from_euler(0.0, 12.0, -34.0))
    b.box((-1.56, 4.70, -1.62), (1.30, 0.06, 1.18), "metal_rust", basis_from_euler(0.0, -8.0, 34.0))
    # Rear lean-to shed.
    b.box((0.0, 1.22, -3.02), (3.6, 1.80, 1.20), "wood")
    b.box((0.0, 1.20, -3.64), (2.8, 1.48, 0.08), "charred")
    with b.placed((0.0, 2.20, -3.10)):
        b.box((0.0, 0.0, 0.0), (4.0, 0.10, 1.56), "roof", basis_from_euler(-16.0, 0.0, 0.0))
        for i in range(6):
            b.box((-1.7 + i * 0.68, 0.08, 0.0), (0.04, 0.05, 1.50), "roof_dark", basis_from_euler(-16.0, 0.0, 0.0))
    # Farm clutter: hay bales, barrels, cart wheel leaning on wall.
    for i, (x, y, z, yaw) in enumerate(((-2.5, 0.42, 2.92, 8.0), (-1.8, 0.40, 3.10, -12.0), (-2.2, 1.08, 3.02, 4.0))):
        with b.placed((x, y, z), yaw):
            b.box((0.0, 0.0, 0.0), (0.86, 0.70, 0.62), "straw" if i != 1 else "straw_dark")
            b.box((0.0, 0.0, 0.315), (0.90, 0.06, 0.02), "bark")
            b.box((0.0, 0.0, -0.315), (0.90, 0.06, 0.02), "bark")
    b.cylinder((3.52, 0.62, 1.78), (3.66, 0.62, 1.78), 0.58, 0.58, "wood", 14)
    b.cylinder((3.52, 0.62, 1.78), (3.68, 0.62, 1.78), 0.46, 0.46, "wood_dark", 14)
    b.cylinder((3.50, 0.62, 1.78), (3.70, 0.62, 1.78), 0.10, 0.10, "steel_dark", 8)
    for ang in range(0, 180, 30):
        a = math.radians(ang)
        b.beam((3.60, 0.62, 1.78), (3.60, 0.62 + math.sin(a) * 0.52, 1.78 + math.cos(a) * 0.52), 0.045, 0.045, 0.045, 0.045, "wood_dark")
    b.cylinder((-3.60, 0.50, 1.60), (-3.60, 1.08, 1.60), 0.28, 0.28, "barrel_green", 14)
    b.cylinder((-3.60, 1.06, 1.60), (-3.60, 1.10, 1.60), 0.30, 0.30, "metal_rust", 14)


def _prop_chapel(b: ObjBuilder) -> None:
    # Village chapel with entrance tower, base at y=0, footprint ~5.2 x 9.2, spire ~11.2.
    b.box((0.0, 0.26, 0.0), (5.2, 0.52, 7.2), "rock")
    b.box((0.0, 0.54, 0.0), (4.9, 0.10, 6.9), "rock_dark")
    # Nave walls.
    b.box((0.0, 2.42, 0.0), (4.6, 3.78, 6.6), "plaster_dark")
    b.box((0.0, 1.42, 0.0), (4.66, 0.34, 6.66), "stone_dark")
    for sx in (-2.32, 2.32):
        for sz in (-3.32, 3.32):
            b.box((sx, 2.44, sz), (0.26, 3.84, 0.26), "stone")
    # Nave windows: tall narrow arched openings on both sides.
    for sz in (-1.95, 0.0, 1.95):
        for sx, sign in ((-2.33, -1.0), (2.33, 1.0)):
            b.box((sx, 2.62, sz), (0.10, 1.42, 0.86), "stone_dark")
            b.box((sx + sign * 0.04, 2.60, sz), (0.05, 1.20, 0.64), "glass_dark")
            b.box((sx + sign * 0.07, 2.60, sz), (0.03, 1.22, 0.055), "wood_dark")
            b.box((sx + sign * 0.07, 2.86, sz), (0.03, 0.055, 0.66), "wood_dark")
            b.box((sx, 3.39, sz), (0.12, 0.16, 0.98), "stone")
    # Gable ends and pitched roof, partly shell-damaged.
    for sz in (-3.31, 3.31):
        out = (0.0, 0.0, 1.0 if sz > 0.0 else -1.0)
        b.tri((-2.32, 4.28, sz), (2.32, 4.28, sz), (0.0, 6.62, sz), "plaster_dark", out)
        b.beam((-2.28, 4.34, sz + (0.05 if sz > 0 else -0.05)), (0.0, 6.54, sz + (0.05 if sz > 0 else -0.05)), 0.12, 0.12, 0.12, 0.12, "wood_dark", (0.0, 0.0, 1.0))
        b.beam((2.28, 4.34, sz + (0.05 if sz > 0 else -0.05)), (0.0, 6.54, sz + (0.05 if sz > 0 else -0.05)), 0.12, 0.12, 0.12, 0.12, "wood_dark", (0.0, 0.0, 1.0))
    for side in (-1.0, 1.0):
        with b.placed((side * 1.34, 5.42, 0.0)):
            slab_basis = basis_from_euler(0.0, 0.0, -38.0 * side)
            b.box((0.0, 0.0, 0.0), (3.14, 0.12, 7.16), "roof", slab_basis)
            for i in range(11):
                z = -3.3 + i * 0.66
                b.box((0.0, 0.075, z), (3.04, 0.04, 0.07), "roof_dark", slab_basis)
    b.cylinder((0.0, 6.62, -3.72), (0.0, 6.62, 3.72), 0.11, 0.11, "roof_dark", 10)
    # Blown-out roof section on the east slope exposing rafters.
    b.box((2.16, 5.58, -1.62), (0.92, 0.10, 1.20), "roof_dark", basis_from_euler(0.0, 8.0, -36.0))
    for i in range(4):
        z = -2.16 + i * 0.36
        b.beam((0.32, 6.42, z), (2.24, 4.78, z), 0.08, 0.10, 0.07, 0.08, "charred")
    b.box((1.72, 5.02, -1.62), (0.48, 0.44, 1.10), "charred")
    b.beam((1.72, 4.86, 1.40), (2.76, 4.14, 1.86), 0.09, 0.12, 0.06, 0.08, "charred")
    # Entrance tower centred on the front (+Z), with doorway, louvered belfry and spire.
    tower_z = 4.52
    b.box((0.0, 0.30, tower_z), (2.98, 0.60, 2.34), "rock")
    b.box((0.0, 3.14, tower_z), (2.70, 5.30, 2.06), "plaster")
    b.box((0.0, 1.90, tower_z), (2.76, 0.24, 2.12), "stone_dark")
    for sx in (-1.32, 1.32):
        for sz in (tower_z - 1.00, tower_z + 1.00):
            b.box((sx, 3.16, sz), (0.28, 5.34, 0.28), "stone")
    # Dark arched doorway with stone surround and steps.
    b.box((0.0, 1.46, tower_z + 1.05), (1.38, 2.24, 0.12), "stone_dark")
    b.box((0.0, 1.38, tower_z + 1.10), (0.96, 1.98, 0.08), "charred")
    b.cylinder((-0.48, 2.34, tower_z + 1.10), (0.48, 2.34, tower_z + 1.10), 0.48, 0.48, "stone_dark", 12)
    b.cylinder((-0.36, 2.32, tower_z + 1.14), (0.36, 2.32, tower_z + 1.14), 0.36, 0.36, "charred", 12)
    b.box((0.0, 0.10, tower_z + 1.40), (1.72, 0.20, 0.72), "stone")
    b.box((0.0, 0.03, tower_z + 1.76), (2.04, 0.14, 0.54), "stone_dark")
    # Belfry openings with timber louvres on all four faces.
    for face in range(4):
        ang = face * 90.0
        with b.placed((0.0, 0.0, tower_z), ang):
            b.box((0.0, 5.22, 1.05), (1.24, 1.28, 0.10), "stone_dark")
            b.box((0.0, 5.22, 1.09), (0.96, 1.04, 0.06), "charred")
            for k in range(4):
                b.box((0.0, 4.82 + k * 0.26, 1.14), (1.0, 0.09, 0.05), "wood", basis_from_euler(-28.0, 0.0, 0.0))
            b.box((0.0, 5.94, 0.0), (2.86, 0.22, 2.22), "stone")
    # Octagonal spire with cross, slightly skewed by shell damage.
    b.cylinder((0.0, 6.02, tower_z), (0.0, 10.12, tower_z), 1.52, 0.02, "roof", 8, caps=True, smooth=False)
    b.cylinder((0.0, 6.02, tower_z), (0.0, 6.16, tower_z), 1.60, 1.60, "roof_dark", 8)
    b.cylinder((0.0, 10.02, tower_z), (0.0, 10.86, tower_z), 0.045, 0.035, "steel_dark", 6)
    b.box((0.0, 10.56, tower_z), (0.56, 0.07, 0.07), "steel_dark")
    b.box((0.0, 10.72, tower_z), (0.07, 0.50, 0.07), "steel_dark")
    # Side buttresses and rubble at the tower base.
    for sx in (-2.52, 2.52):
        for sz in (-2.2, 0.0, 2.2):
            b.box((sx, 1.56, sz), (0.34, 2.10, 0.52), "stone_dark")
            b.box((sx + (0.08 if sx > 0 else -0.08), 2.62, sz), (0.28, 0.20, 0.60), "stone")
    for pos, radii, mat in (
        ((1.56, 0.18, tower_z + 1.36), (0.28, 0.16, 0.22), "brick_dark"),
        ((-1.44, 0.16, tower_z + 1.44), (0.24, 0.14, 0.20), "rock"),
        ((2.42, 0.16, -1.08), (0.32, 0.17, 0.24), "brick"),
        ((1.96, 0.12, -1.62), (0.22, 0.12, 0.18), "rock_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 5)
    # Simple wooden pews / debris visible through the open doorway.
    b.box((0.0, 0.50, tower_z - 0.10), (1.20, 0.10, 0.42), "wood")
    b.beam((0.0, 0.82, tower_z - 0.30), (0.0, 0.82, tower_z + 0.08), 0.90, 0.10, 0.86, 0.10, "wood_dark")


def _prop_haystack(b: ObjBuilder) -> None:
    # Round haystack, base y=0, about 2.4 wide and 2.9 tall.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.12, 0.0), 1.30, 1.24, "earth_dark", 12)
    b.cylinder((0.0, 0.10, 0.0), (0.0, 0.42, 0.0), 1.16, 1.08, "straw_dark", 12)
    b.ellipsoid((0.0, 1.20, 0.0), (1.12, 0.98, 1.12), "straw", 12, 7)
    b.cylinder((0.0, 1.86, 0.0), (0.0, 2.88, 0.0), 1.02, 0.06, "straw_dark", 12, caps=True, smooth=True)
    b.ellipsoid((0.0, 2.70, 0.0), (0.34, 0.24, 0.34), "straw", 8, 4)
    # Tied poles / pitchfork leaning into the stack and loose straw.
    b.cylinder((1.26, 0.02, 0.34), (0.92, 1.42, 0.28), 0.032, 0.026, "bark", 6)
    b.beam((0.92, 1.42, 0.28), (0.78, 1.50, 0.16), 0.035, 0.04, 0.02, 0.03, "steel_dark")
    b.ellipsoid((1.16, 0.10, -0.42), (0.42, 0.10, 0.34), "straw_dark", 8, 4)
    b.ellipsoid((-1.02, 0.08, 0.62), (0.36, 0.09, 0.28), "straw", 8, 4)


def _prop_well(b: ObjBuilder) -> None:
    # Stone well with timber frame and little pitched roof.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.18, 0.0), 1.18, 1.26, "stone_dark", 14)
    b.cylinder((0.0, 0.16, 0.0), (0.0, 0.88, 0.0), 0.92, 0.98, "stone", 14)
    for i in range(10):
        a = math.radians(i * 36.0)
        rr = 0.98
        b.box((math.cos(a) * rr, 0.52, math.sin(a) * rr), (0.40, 0.30, 0.22), "stone_dark" if i % 2 else "rock", basis_from_euler(0.0, -math.degrees(a) + 90.0, 0.0))
    b.cylinder((0.0, 0.86, 0.0), (0.0, 0.96, 0.0), 1.02, 1.00, "stone_dark", 14)
    b.cylinder((0.0, 0.58, 0.0), (0.0, 0.64, 0.0), 0.74, 0.74, "glass_dark", 14)
    # Timber posts, windlass and roof.
    for sx in (-0.92, 0.92):
        b.box((sx, 1.42, 0.0), (0.16, 1.60, 0.16), "wood_dark")
        b.beam((sx, 1.15, 0.0), (sx, 2.08, 0.0), 0.02, 0.02, 0.02, 0.02, "wood_dark")
    b.cylinder((-1.04, 1.44, 0.0), (1.04, 1.44, 0.0), 0.075, 0.075, "wood", 10)
    b.cylinder((1.02, 1.44, 0.0), (1.20, 1.44, 0.0), 0.032, 0.030, "steel_dark", 8)
    b.beam((1.14, 1.44, 0.0), (1.36, 1.44, 0.16), 0.04, 0.05, 0.04, 0.05, "steel_dark")
    b.cylinder((0.28, 1.44, 0.0), (0.28, 1.18, 0.0), 0.022, 0.022, "canvas_dark", 6)
    b.cylinder((0.28, 1.00, 0.0), (0.28, 1.18, 0.0), 0.16, 0.14, "wood", 10)
    b.cylinder((0.28, 0.99, 0.0), (0.28, 1.02, 0.0), 0.13, 0.13, "glass_dark", 10)
    for side in (-1.0, 1.0):
        with b.placed((side * 0.62, 2.28, 0.0)):
            sb = basis_from_euler(0.0, 0.0, -30.0 * side)
            b.box((0.0, 0.0, 0.0), (1.42, 0.09, 2.06), "roof", sb)
            for i in range(5):
                b.box((0.0, 0.06, -0.82 + i * 0.41), (1.36, 0.035, 0.05), "roof_dark", sb)
    b.cylinder((0.0, 2.62, -1.08), (0.0, 2.62, 1.08), 0.06, 0.06, "roof_dark", 8)
    b.ellipsoid((-1.18, 0.12, 0.72), (0.26, 0.13, 0.22), "moss", 8, 4)
    b.ellipsoid((1.04, 0.10, -0.84), (0.24, 0.12, 0.20), "rock", 8, 4)


def _prop_cart(b: ObjBuilder) -> None:
    # Two-wheel farm cart loaded with sacks and hay, length ~3.8 along +Z shafts.
    b.box((0.0, 0.86, 0.0), (1.20, 0.12, 2.30), "wood")
    for sx in (-0.60, 0.60):
        b.box((sx, 1.14, 0.0), (0.08, 0.52, 2.30), "wood_dark")
        b.box((sx, 1.42, 0.0), (0.12, 0.08, 2.36), "wood")
    for sz in (-1.15, 1.15):
        b.box((0.0, 1.16, sz), (1.26, 0.50, 0.08), "wood_dark")
        b.box((0.0, 1.42, sz), (1.32, 0.08, 0.12), "wood")
    # Axle and two large spoked wheels.
    b.cylinder((-0.90, 0.66, 0.05), (0.90, 0.66, 0.05), 0.075, 0.075, "steel_dark", 10)
    for sx in (-0.82, 0.82):
        b.cylinder((sx - 0.08, 0.66, 0.05), (sx + 0.08, 0.66, 0.05), 0.66, 0.66, "wood_dark", 16)
        b.cylinder((sx - 0.10, 0.66, 0.05), (sx + 0.10, 0.66, 0.05), 0.56, 0.56, "wood", 16)
        b.cylinder((sx - 0.12, 0.66, 0.05), (sx + 0.12, 0.66, 0.05), 0.12, 0.12, "steel_dark", 10)
        for k in range(6):
            a = k * math.pi / 6.0
            dy = math.sin(a) * 0.54
            dz = math.cos(a) * 0.54
            b.beam((sx, 0.66 - dy, 0.05 - dz), (sx, 0.66 + dy, 0.05 + dz), 0.055, 0.055, 0.055, 0.055, "wood_dark")
    # Shafts projecting toward +Z and a prop leg.
    for sx in (-0.42, 0.42):
        b.beam((sx, 0.92, 1.12), (sx * 0.82, 0.16, 3.36), 0.08, 0.09, 0.06, 0.07, "wood_dark")
    b.beam((0.0, 0.34, 1.24), (0.0, 0.22, 1.02), 0.07, 0.07, 0.06, 0.06, "wood")
    # Sacks and hay load.
    for pos, radii, mat in (
        ((-0.22, 1.36, -0.48), (0.38, 0.26, 0.52), "canvas"),
        ((0.24, 1.34, -0.34), (0.36, 0.24, 0.50), "canvas_dark"),
        ((0.0, 1.54, 0.34), (0.42, 0.28, 0.54), "canvas"),
        ((-0.16, 1.76, 0.1), (0.46, 0.22, 0.52), "straw"),
        ((0.18, 1.62, 0.72), (0.36, 0.20, 0.38), "straw_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 10, 5)
    b.beam((-0.56, 1.30, -0.55), (-0.56, 1.30, 0.55), 0.04, 0.04, 0.04, 0.04, "canvas_dark")


def _prop_telegraph_pole(b: ObjBuilder) -> None:
    # Weathered timber telegraph pole with twin crossarms and insulators, height ~7.3.
    b.cylinder((0.0, 0.0, 0.0), (0.03, 7.10, -0.02), 0.15, 0.100, "bark", 10)
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.46, 0.0), 0.24, 0.19, "earth_dark", 10)
    b.ellipsoid((0.16, 0.06, 0.12), (0.20, 0.10, 0.18), "grass", 7, 4)
    # Crossarms and braces.
    for y, half in ((6.48, 0.95), (6.02, 0.72)):
        b.box((0.0, y, 0.0), (half * 2.0, 0.13, 0.12), "wood_dark")
        b.box((0.0, y + 0.07, 0.0), (half * 2.04, 0.035, 0.15), "wood")
        for sx in (-half * 0.72, half * 0.72):
            b.beam((sx, y - 0.05, 0.0), (0.02 * (1 if sx > 0 else -1), y - 0.48, 0.0), 0.05, 0.06, 0.04, 0.05, "wood")
    b.box((0.0, 6.78, 0.05), (0.24, 0.22, 0.16), "steel_dark")
    # Insulators and drooping wire stubs.
    for y, half in ((6.56, 0.90), (6.10, 0.68)):
        for sx in (-half, -half * 0.38, half * 0.38, half):
            b.cylinder((sx, y + 0.06, 0.0), (sx, y + 0.20, 0.0), 0.032, 0.026, "glass_dark", 7)
            b.ellipsoid((sx, y + 0.22, 0.0), (0.050, 0.042, 0.050), "glass_dark", 7, 4)
        for side in (-1.0, 1.0):
            b.cylinder((side * half, y + 0.14, 0.0), (side * (half + 0.62), y - 0.22, 0.14), 0.012, 0.012, "steel_dark", 4)
    # Climbing pegs, old poster board and a repaired metal band.
    for i in range(5):
        side = 1.0 if i % 2 == 0 else -1.0
        b.beam((0.0, 2.0 + i * 0.55, 0.0), (side * 0.20, 2.06 + i * 0.55, 0.06), 0.025, 0.025, 0.02, 0.02, "steel_dark")
    b.cylinder((0.0, 4.34, 0.0), (0.0, 4.46, 0.0), 0.135, 0.132, "metal_rust", 10)
    b.box((0.0, 2.86, 0.14), (0.34, 0.46, 0.025), "cloth_white", basis_from_euler(0.0, 0.0, 3.0))
    b.box((0.0, 2.36, 0.14), (0.30, 0.34, 0.025), "canvas", basis_from_euler(0.0, 0.0, -2.0))


def _prop_tank_trap(b: ObjBuilder) -> None:
    # Steel hedgehog anti-tank obstacle, three crossed I-beams, base y=0, height ~1.25.
    for i in range(3):
        ang = math.radians(i * 60.0)
        # Beam tilted through the centre at ~55 degrees, rotated around Y.
        up = (math.sin(math.radians(56.0)) * math.cos(ang), math.cos(math.radians(56.0)), math.sin(math.radians(56.0)) * math.sin(ang))
        p0 = (-up[0] * 0.92, 0.06 - up[1] * 0.92 + 0.62, -up[2] * 0.92)
        p1 = (up[0] * 0.92, 0.06 + up[1] * 0.92 + 0.62, up[2] * 0.92)
        p0 = (p0[0], max(0.06, p0[1]), p0[2])
        p1 = (p1[0], p1[1], p1[2])
        # Three plates per beam suggest an I-profile silhouette.
        b.beam(p0, p1, 0.16, 0.13, 0.16, 0.13, "metal_rust" if i == 0 else "steel_dark")
        b.beam((p0[0] + 0.02, p0[1], p0[2] + 0.02), (p1[0] + 0.02, p1[1], p1[2] + 0.02), 0.20, 0.04, 0.20, 0.04, "steel_dark")
        b.beam((p0[0] - 0.02, p0[1], p0[2] - 0.02), (p1[0] - 0.02, p1[1], p1[2] - 0.02), 0.20, 0.04, 0.20, 0.04, "metal_rust")
    # Weld plates at the centre and anchor feet at the ends.
    b.box((0.0, 0.66, 0.0), (0.34, 0.34, 0.34), "steel_dark", basis_from_euler(12.0, 20.0, 18.0))
    for i in range(3):
        ang = math.radians(i * 60.0 + 30.0)
        fx = math.cos(ang) * 0.92
        fz = math.sin(ang) * 0.92
        b.box((fx, 0.06, fz), (0.34, 0.10, 0.30), "metal_rust", basis_from_euler(0.0, -math.degrees(ang), 0.0))
    b.ellipsoid((0.18, 0.08, -0.22), (0.16, 0.08, 0.14), "rock_dark", 7, 4)


def _prop_barbed_wire(b: ObjBuilder) -> None:
    # Knotted wire entanglement segment along X, length ~3.8, height ~1.4.
    for x in (-1.72, 0.0, 1.72):
        yaw = 6.0 if x == 0.0 else -5.0
        with b.placed((x, 0.0, 0.0), yaw):
            for side in (-1.0, 1.0):
                b.beam((0.0, 0.02, side * 0.36), (0.0, 1.34, -side * 0.36), 0.075, 0.075, 0.06, 0.06, "wood_dark")
                b.beam((0.0, 0.04, -side * 0.36), (0.0, 1.32, side * 0.36), 0.07, 0.07, 0.055, 0.055, "wood")
            b.box((0.0, 0.76, 0.0), (0.08, 0.08, 0.22), "steel_dark")
            b.box((0.0, 0.98, 0.0), (0.08, 0.08, 0.22), "steel_dark")
    # Horizontal wire strands with sag between posts.
    for y, spread in ((0.48, 0.20), (0.78, 0.12), (1.08, 0.18), (1.30, 0.08)):
        for k, (x0, x1) in enumerate(((-1.72, -0.86), (-0.86, 0.0), (0.0, 0.86), (0.86, 1.72))):
            sag = 0.06 if y > 0.6 else -0.04
            b.cylinder((x0, y, spread), ((x0 + x1) * 0.5, y - sag, spread * 0.9), 0.011, 0.011, "steel_dark", 4, caps=False)
            b.cylinder(((x0 + x1) * 0.5, y - sag, spread * 0.9), (x1, y, spread), 0.011, 0.011, "steel_dark", 4, caps=False)
            for bx in (0.28, 0.72):
                px = x0 + (x1 - x0) * bx
                b.box((px, y - sag * 0.7, spread * 0.92), (0.025, 0.070, 0.070), "steel_dark", basis_from_euler(30.0, 0.0, 45.0))
    # A couple of loose wire coils near the ground.
    for k in range(3):
        b.cylinder((-1.22 + k * 0.10, 0.045 + k * 0.025, 0.46), (-0.94 + k * 0.10, 0.045 + k * 0.025, 0.46), 0.20, 0.20, "steel_dark", 10, caps=False)
    b.ellipsoid((1.34, 0.07, -0.32), (0.18, 0.08, 0.15), "rock", 7, 4)


def _prop_artillery(b: ObjBuilder) -> None:
    # Towed field gun, muzzle toward -Z, base y=0, about 1.9 wide and 3.7 long.
    # Axle, wheels, and spoked rims.
    b.cylinder((-0.86, 0.58, -0.18), (0.86, 0.58, -0.18), 0.065, 0.065, "steel_dark", 10)
    for sx in (-0.86, 0.86):
        b.cylinder((sx - 0.085, 0.58, -0.18), (sx + 0.085, 0.58, -0.18), 0.58, 0.58, "wood_dark", 16)
        b.cylinder((sx - 0.10, 0.58, -0.18), (sx + 0.10, 0.58, -0.18), 0.50, 0.50, "wood", 16)
        b.cylinder((sx - 0.12, 0.58, -0.18), (sx + 0.12, 0.58, -0.18), 0.10, 0.10, "steel_dark", 10)
        for k in range(6):
            a = k * math.pi / 6.0
            dy = math.sin(a) * 0.48
            dz = math.cos(a) * 0.48
            b.beam((sx, 0.58 - dy, -0.18 - dz), (sx, 0.58 + dy, -0.18 + dz), 0.05, 0.05, 0.05, 0.05, "wood_dark")
    # Carriage cheeks and cradle.
    for sx in (-0.34, 0.34):
        b.box((sx, 0.78, -0.08), (0.16, 0.42, 1.34), "steel_dark", basis_from_euler(-4.0, 0.0, 0.0))
        b.box((sx, 0.92, -0.08), (0.10, 0.12, 1.10), "steel")
    b.cylinder((0.0, 0.92, -0.18), (0.0, 0.99, -2.06), 0.085, 0.060, "steel_dark", 12)
    b.cylinder((0.0, 0.99, -2.06), (0.0, 1.01, -2.34), 0.095, 0.082, "steel", 12)
    b.cylinder((0.0, 0.82, 0.48), (0.0, 0.92, 0.14), 0.16, 0.15, "steel_dark", 12)
    b.cylinder((0.0, 1.02, -2.16), (0.0, 1.04, -2.52), 0.115, 0.105, "steel_dark", 12)
    # Angled gun shield with sight port and top lip.
    b.box((0.0, 1.12, -0.92), (1.46, 1.02, 0.075), "steel_dark", basis_from_euler(-14.0, 0.0, 0.0))
    b.box((0.0, 1.67, -1.04), (1.56, 0.08, 0.22), "steel", basis_from_euler(-14.0, 0.0, 0.0))
    b.box((0.56, 1.22, -0.95), (0.20, 0.26, 0.09), "steel", basis_from_euler(-14.0, 0.0, 0.0))
    b.box((-0.52, 1.06, -0.90), (0.34, 0.20, 0.10), "metal_rust", basis_from_euler(-14.0, 0.0, 0.0))
    b.box((0.0, 1.16, -0.86), (0.30, 0.44, 0.10), "charred", basis_from_euler(-14.0, 0.0, 0.0))
    # Split trails and spades.
    for side in (-1.0, 1.0):
        b.beam((side * 0.26, 0.62, 0.12), (side * 0.92, 0.10, 2.06), 0.16, 0.14, 0.12, 0.11, "wood_dark")
        b.beam((side * 0.25, 0.68, 0.12), (side * 0.56, 0.38, 1.10), 0.08, 0.07, 0.07, 0.06, "steel_dark")
        b.box((side * 0.94, 0.16, 2.16), (0.42, 0.42, 0.09), "metal_rust", basis_from_euler(-28.0, 0.0, 0.0))
        b.cylinder((side * 0.72, 0.24, 1.62), (side * 0.72, 0.62, 1.72), 0.065, 0.065, "steel_dark", 8)
    # Ammunition limber box and spent shell cases beside the gun.
    b.box((1.52, 0.24, 0.42), (0.76, 0.46, 0.62), "wood_dark")
    b.box((1.52, 0.49, 0.42), (0.80, 0.05, 0.66), "steel_dark")
    b.box((1.52, 0.24, 0.74), (0.46, 0.16, 0.02), "cloth_olive")
    for k in range(4):
        b.cylinder((1.26 + k * 0.16, 0.05, 1.08 + (k % 2) * 0.14), (1.26 + k * 0.16, 0.34, 1.08 + (k % 2) * 0.14), 0.036, 0.032, "brass", 8)
    b.ellipsoid((-1.54, 0.10, 0.68), (0.26, 0.12, 0.20), "earth", 8, 4)


def _prop_wrecked_truck(b: ObjBuilder) -> None:
    # Burnt-out 3-ton cargo truck, length ~4.9 along Z, width ~2.2, height ~2.35.
    b.box((0.0, 0.64, 0.0), (1.46, 0.16, 4.42), "steel_dark")
    b.box((0.0, 0.72, -1.66), (1.72, 0.18, 1.42), "metal_rust")
    # Wheels: rear pair and front pair, one collapsed/tilted.
    for sz in (-1.62, 1.34):
        for sx in (-0.96, 0.96):
            collapse = 0.18 if (sz > 0 and sx > 0) else 0.0
            b.cylinder((sx - 0.14, 0.46 - collapse, sz), (sx + 0.14, 0.46 - collapse, sz), 0.48, 0.48, "charred", 14)
            b.cylinder((sx - 0.16, 0.46 - collapse, sz), (sx + 0.16, 0.46 - collapse, sz), 0.24, 0.24, "metal_rust", 10)
    # Bonnet/engine block, grille bars, bent fenders.
    b.box((0.0, 1.12, -1.78), (1.56, 0.68, 1.22), "metal_rust")
    b.box((0.0, 1.44, -1.72), (1.42, 0.12, 1.06), "charred")
    for i in range(5):
        b.box((-0.56 + i * 0.28, 1.08, -2.38), (0.08, 0.52, 0.05), "charred")
    b.box((0.0, 1.12, -2.41), (1.46, 0.58, 0.06), "steel_dark")
    for sx in (-0.96, 0.96):
        b.cylinder((sx, 0.86, -1.86), (sx, 0.94, -2.44), 0.24, 0.20, "charred", 10)
    # Burned-out cab: frame, roof ribs, empty windscreen, door.
    b.box((0.0, 1.42, -0.78), (1.64, 1.12, 0.96), "metal_rust")
    b.box((0.0, 1.44, -1.27), (1.46, 0.72, 0.06), "charred")
    for sx in (-0.80, 0.80):
        b.box((sx, 1.96, -0.80), (0.10, 0.10, 1.02), "wood_dark")
        b.beam((sx, 1.30, -1.20), (sx * 0.94, 2.02, -0.82), 0.07, 0.07, 0.06, 0.06, "charred")
    b.box((0.0, 2.02, -0.78), (1.72, 0.08, 1.04), "charred")
    b.box((0.0, 1.20, -0.30), (1.66, 0.72, 0.06), "metal_rust")
    b.box((-0.84, 1.44, -0.72), (0.06, 0.86, 0.82), "charred", basis_from_euler(0.0, 0.0, -9.0))
    # Flatbed with drop sides, charred stowage and spare wheel.
    b.box((0.0, 1.36, 0.94), (1.86, 0.10, 2.46), "charred")
    for sx in (-0.94, 0.94):
        b.box((sx, 1.60, 0.94), (0.08, 0.48, 2.42), "metal_rust")
        for i in range(4):
            b.box((sx, 1.62, -0.02 + i * 0.64), (0.11, 0.52, 0.09), "steel_dark")
    b.box((0.0, 1.60, 2.18), (1.90, 0.48, 0.08), "charred")
    b.beam((-0.76, 1.48, 0.42), (0.42, 1.64, 1.22), 0.10, 0.08, 0.08, 0.07, "wood_dark")
    b.beam((-0.36, 1.48, 1.64), (0.54, 1.44, 2.02), 0.08, 0.08, 0.07, 0.07, "charred")
    b.ellipsoid((0.28, 1.62, 1.02), (0.46, 0.20, 0.52), "canvas_dark", 8, 4)
    b.cylinder((0.96, 1.62, 1.86), (1.16, 1.62, 1.86), 0.42, 0.42, "charred", 12)
    # Scorched ground, dropped tailgate and debris.
    b.ellipsoid((0.0, 0.05, -0.2), (1.94, 0.08, 2.80), "charred", 10, 4)
    b.box((0.0, 0.10, 2.62), (1.72, 0.07, 0.86), "metal_rust", basis_from_euler(10.0, 4.0, 0.0))
    b.ellipsoid((1.36, 0.10, 0.48), (0.26, 0.12, 0.20), "rock_dark", 7, 4)
    b.ellipsoid((-1.34, 0.10, -1.02), (0.22, 0.11, 0.18), "charred", 7, 4)
    b.box((0.72, 0.16, 2.24), (0.52, 0.28, 0.38), "wood_dark", basis_from_euler(0.0, 22.0, 8.0))


def _prop_bush(b: ObjBuilder) -> None:
    # Low dense shrub, footprint ~1.8 x 1.6, height ~1.2.
    for sx, sz in ((-0.22, 0.12), (0.34, -0.10), (0.04, 0.36), (-0.34, -0.32)):
        b.cylinder((sx * 0.4, 0.0, sz * 0.4), (sx * 0.65, 0.66, sz * 0.65), 0.045, 0.022, "bark", 6)
    clumps = (
        ((0.0, 0.58, 0.02), (0.62, 0.50, 0.56), "pine"),
        ((-0.42, 0.46, 0.20), (0.44, 0.38, 0.42), "pine_dark"),
        ((0.42, 0.50, -0.16), (0.48, 0.42, 0.44), "pine"),
        ((0.14, 0.82, 0.18), (0.40, 0.34, 0.38), "pine_dark"),
        ((-0.16, 0.74, -0.28), (0.42, 0.34, 0.38), "pine"),
        ((0.26, 0.34, 0.44), (0.34, 0.28, 0.32), "pine_dark"),
        ((-0.38, 0.34, -0.34), (0.30, 0.26, 0.28), "pine"),
        ((0.68, 0.28, 0.22), (0.28, 0.24, 0.30), "pine_dark"),
    )
    for pos, radii, mat in clumps:
        b.ellipsoid(pos, radii, mat, 9, 5)
    b.ellipsoid((-0.68, 0.06, 0.50), (0.16, 0.08, 0.13), "moss", 7, 4)
    b.ellipsoid((0.56, 0.06, -0.54), (0.14, 0.07, 0.12), "rock_dark", 7, 4)


def _prop_hedgerow(b: ObjBuilder) -> None:
    # Field boundary bank with dense hawthorn growth, length ~4.2, height ~1.8.
    b.ellipsoid((0.0, 0.34, 0.0), (2.10, 0.54, 0.78), "earth", 10, 5)
    b.ellipsoid((0.0, 0.20, 0.0), (2.18, 0.34, 0.92), "earth_dark", 10, 4)
    for i, x in enumerate((-1.72, -1.18, -0.58, 0.02, 0.62, 1.22, 1.74)):
        y = 0.98 + (0.16 if i % 2 == 0 else 0.0)
        z = 0.12 if i % 2 == 0 else -0.10
        b.ellipsoid((x, y, z), (0.62, 0.62 if i != 3 else 0.50, 0.64), "pine" if i % 3 != 1 else "pine_dark", 9, 5)
        b.ellipsoid((x + 0.18, y + 0.34, -z), (0.40, 0.38, 0.42), "pine_dark" if i % 2 == 0 else "pine", 8, 4)
    # Stems, bramble tangles and a rusted wire strand.
    for x in (-1.42, -0.34, 0.72, 1.56):
        b.cylinder((x, 0.42, 0.05), (x + 0.08, 1.32, -0.06), 0.06, 0.025, "bark", 6)
    b.cylinder((-2.08, 0.72, 0.30), (2.08, 0.68, 0.26), 0.014, 0.014, "steel_dark", 4, caps=False)
    b.ellipsoid((-1.94, 0.10, 0.68), (0.20, 0.11, 0.16), "rock", 7, 4)
    b.ellipsoid((1.90, 0.10, -0.62), (0.18, 0.10, 0.15), "moss", 7, 4)


def _prop_rubble_pile(b: ObjBuilder) -> None:
    # Collapsed masonry and timber rubble, footprint ~2.6 x 1.8, height ~0.9.
    b.ellipsoid((0.0, 0.20, 0.0), (1.24, 0.40, 0.86), "earth_dark", 10, 5)
    bricks = (
        ((-0.52, 0.24, 0.18), (0.52, 0.20, 0.30), "brick", (8.0, 24.0, 12.0)),
        ((0.34, 0.28, -0.14), (0.58, 0.20, 0.32), "brick_dark", (-6.0, -18.0, 8.0)),
        ((0.62, 0.20, 0.34), (0.44, 0.17, 0.26), "brick", (14.0, 32.0, -8.0)),
        ((-0.14, 0.48, 0.06), (0.46, 0.18, 0.28), "plaster_dark", (6.0, 12.0, 18.0)),
        ((-0.86, 0.18, -0.32), (0.40, 0.16, 0.26), "brick_dark", (-10.0, 44.0, 4.0)),
        ((0.12, 0.22, 0.52), (0.34, 0.16, 0.24), "plaster", (12.0, -26.0, 10.0)),
        ((0.98, 0.16, -0.24), (0.38, 0.16, 0.25), "stone_dark", (0.0, 16.0, -12.0)),
    )
    for pos, size, mat, rot in bricks:
        b.box(pos, size, mat, basis_from_euler(*rot))
    for pos, size, rot in (
        ((-0.22, 0.46, -0.14), (0.98, 0.09, 0.11), (18.0, 28.0, 26.0)),
        ((0.18, 0.38, 0.34), (0.86, 0.08, 0.10), (-12.0, -40.0, 38.0)),
    ):
        b.box(pos, size, "charred", basis_from_euler(*rot))
    b.box((0.42, 0.42, 0.28), (0.64, 0.045, 0.50), "roof_dark", basis_from_euler(16.0, 24.0, -12.0))
    for pos, radii, mat in (
        ((-1.08, 0.10, 0.34), (0.20, 0.10, 0.16), "rock"),
        ((0.88, 0.10, 0.52), (0.22, 0.11, 0.17), "rock_dark"),
        ((0.26, 0.60, -0.06), (0.24, 0.16, 0.22), "brick_dark"),
        ((-0.60, 0.12, -0.62), (0.18, 0.09, 0.15), "brick"),
    ):
        b.ellipsoid(pos, radii, mat, 7, 4)


def _prop_grass_tuft(b: ObjBuilder) -> None:
    # Low clump of grass blades for MultiMesh scatter, base y=0, height ~0.55.
    blades = (
        (0.0, 0.0, 0.0, 0.46, 0.16, 0.04, "grass"),
        (0.10, 0.04, 40.0, 0.38, -0.14, 0.035, "grass"),
        (-0.10, 0.06, 110.0, 0.42, 0.10, 0.032, "grass"),
        (0.04, -0.10, 70.0, 0.34, 0.18, 0.030, "straw_dark"),
        (-0.06, -0.08, 150.0, 0.50, 0.10, 0.038, "grass"),
        (0.16, -0.04, 20.0, 0.30, 0.20, 0.028, "grass"),
        (-0.15, 0.0, 90.0, 0.36, -0.12, 0.030, "grass"),
        (0.02, 0.15, 130.0, 0.28, 0.10, 0.026, "straw"),
        (-0.02, 0.02, 200.0, 0.52, 0.04, 0.036, "grass"),
    )
    for bx, bz, yaw_deg, h, lean, width, mat in blades:
        a = math.radians(yaw_deg)
        wx = math.cos(a) * width * 0.5
        wz = math.sin(a) * width * 0.5
        p0 = (bx - wx, 0.0, bz - wz)
        p1 = (bx + wx, 0.0, bz + wz)
        tip = (bx + math.sin(a) * lean, h, bz + math.cos(a) * lean)
        mid_l = ((p0[0] * 0.55 + tip[0] * 0.45) - wx * 0.35, h * 0.48, (p0[2] * 0.55 + tip[2] * 0.45) - wz * 0.35)
        mid_r = ((p1[0] * 0.55 + tip[0] * 0.45) + wx * 0.35, h * 0.48, (p1[2] * 0.55 + tip[2] * 0.45) + wz * 0.35)
        side = (wz, 0.0, -wx)
        for sign in (1.0, -1.0):
            out = (side[0] * sign, 0.2, side[2] * sign)
            b.tri(p0, p1, mid_r, mat, out)
            b.tri(p0, mid_r, mid_l, mat, out)
            b.tri(mid_l, mid_r, tip, mat, out)


def _prop_stone_wall(b: ObjBuilder) -> None:
    # Dry-stone field wall segment, length ~3.8, height ~1.05, thickness ~0.7.
    b.box((0.0, 0.10, 0.0), (3.82, 0.20, 0.76), "earth_dark")
    courses = (
        (0.34, 0.28, (0.76, 0.74, 0.78, 0.72, 0.76)),
        (0.64, 0.27, (0.66, 0.78, 0.72, 0.84, 0.76)),
        (0.93, 0.25, (0.74, 0.82, 0.72, 0.78, 0.70)),
    )
    for row_i, (y, h, widths) in enumerate(courses):
        x = -1.88
        for col_i, w in enumerate(widths):
            cx = x + w * 0.5
            x += w
            jitter = 0.03 if (row_i + col_i) % 2 == 0 else -0.02
            mat = "stone" if (row_i + col_i) % 3 == 0 else ("stone_dark" if (row_i + col_i) % 3 == 1 else "rock")
            b.box((cx, y + jitter, (0.03 if col_i % 2 else -0.03)), (w + 0.03, h, 0.64 - (0.04 if col_i % 2 else 0.0)), mat, basis_from_euler(0.0, 2.0 if col_i % 2 else -2.0, 1.5 if row_i % 2 else -1.5))
    # Coping stones and gap where stones have fallen.
    for i, x in enumerate((-1.55, -0.82, 0.18, 0.94, 1.60)):
        if i == 2:
            continue
        b.box((x, 1.09, 0.0), (0.66, 0.16, 0.74), "stone_dark" if i % 2 else "stone", basis_from_euler(0.0, 0.0, 3.0 if i % 2 else -2.0))
    for pos, radii, mat in (
        ((-0.54, 0.10, 0.52), (0.26, 0.12, 0.20), "stone"),
        ((1.96, 0.11, -0.24), (0.24, 0.13, 0.19), "stone_dark"),
        ((-1.98, 0.09, 0.30), (0.20, 0.10, 0.17), "rock"),
    ):
        b.ellipsoid(pos, radii, mat, 7, 4)
    b.ellipsoid((-1.26, 0.96, 0.06), (0.34, 0.22, 0.34), "moss", 8, 4)
    b.ellipsoid((1.10, 0.88, -0.20), (0.28, 0.18, 0.30), "moss", 8, 4)


# Shared soldier part definitions and composition helpers.


def _part(name: str, fn) -> "callable":
    def build() -> ObjBuilder:
        b = ObjBuilder(name)
        fn(b)
        return b

    return build


def _ally_torso(b: ObjBuilder) -> None:
    _add_soldier_body(b, "uniform_ally", "uniform_ally_dark", "helmet_ally")


def _enemy_torso(b: ObjBuilder) -> None:
    _add_soldier_body(b, "uniform_enemy", "uniform_enemy_dark", "helmet_enemy")


def _officer_torso(b: ObjBuilder) -> None:
    _add_soldier_body(b, "uniform_enemy", "uniform_enemy_dark", "cap")


def _ally_leg(b: ObjBuilder) -> None:
    _build_leg(b, "uniform_ally", "uniform_ally_dark")


def _enemy_leg(b: ObjBuilder) -> None:
    _build_leg(b, "uniform_enemy", "uniform_enemy_dark")


def _ally_arm_l(b: ObjBuilder) -> None:
    _build_arm(b, -1.0, "sleeve_ally", "uniform_ally_dark", "glove")


def _ally_arm_r(b: ObjBuilder) -> None:
    _build_arm(b, 1.0, "sleeve_ally", "uniform_ally_dark", "glove")


def _enemy_arm_l(b: ObjBuilder) -> None:
    _build_arm(b, -1.0, "sleeve_enemy", "uniform_enemy_dark", "glove_enemy")


def _enemy_arm_r(b: ObjBuilder) -> None:
    _build_arm(b, 1.0, "sleeve_enemy", "uniform_enemy_dark", "glove_enemy")


def _compose_soldier(
    b: ObjBuilder,
    torso_fn,
    leg_fn,
    arm_l_fn,
    arm_r_fn,
    gun_fn,
) -> None:
    torso_fn(b)
    for sx in (-0.125, 0.125):
        with b.placed((sx, 0.0, 0.0)):
            leg_fn(b)
    with b.placed((-0.245, 0.37, 0.0)):
        arm_l_fn(b)
    with b.placed((0.245, 0.37, 0.0)):
        arm_r_fn(b)
    with b.placed((0.10, 0.24, 0.17), 180.0):
        gun_fn(b)


def _full_ally(b: ObjBuilder) -> None:
    _compose_soldier(b, _ally_torso, _ally_leg, _ally_arm_l, _ally_arm_r, _gun_rifle_m24)


def _full_enemy(b: ObjBuilder) -> None:
    _compose_soldier(b, _enemy_torso, _enemy_leg, _enemy_arm_l, _enemy_arm_r, _gun_rifle_30cal)


def _full_officer(b: ObjBuilder) -> None:
    _compose_soldier(b, _officer_torso, _enemy_leg, _enemy_arm_l, _enemy_arm_r, _gun_rifle_30cal)


def _view(name: str, gun_fn, right_palm: Vec3, left_palm: Vec3) -> "callable":
    def build() -> ObjBuilder:
        b = ObjBuilder(name)
        gun_fn(b)
        _add_view_arm(b, right_palm, 1.0)
        _add_view_arm(b, left_palm, -1.0)
        return b

    return build


def build_registry() -> "OrderedDict[str, callable]":
    """Return model filename stem -> builder callable for the full asset set."""
    reg: "OrderedDict[str, callable]" = OrderedDict()

    # Weapon-only meshes (muzzle points -Z, stock +Z).
    reg["rifle_m24"] = _part("rifle_m24", _gun_rifle_m24)
    reg["pistol_1911"] = _part("pistol_1911", _gun_pistol_1911)
    reg["mg_browning"] = _part("mg_browning", _gun_mg_browning)
    reg["shotgun_12ga"] = _part("shotgun_12ga", _gun_shotgun_12ga)
    reg["rifle_30cal"] = _part("rifle_30cal", _gun_rifle_30cal)

    # First-person view models with baked arms and hands.
    reg["view_rifle_m24"] = _view("view_rifle_m24", _gun_rifle_m24, (0.0, -0.075, 0.07), (0.0, -0.030, -0.38))
    reg["view_pistol_1911"] = _view("view_pistol_1911", _gun_pistol_1911, (0.0, -0.085, 0.055), (-0.035, -0.070, 0.070))
    reg["view_mg_browning"] = _view("view_mg_browning", _gun_mg_browning, (0.055, 0.055, 0.295), (-0.055, 0.055, 0.295))
    reg["view_shotgun_12ga"] = _view("view_shotgun_12ga", _gun_shotgun_12ga, (0.0, -0.075, 0.07), (0.0, -0.020, -0.38))
    reg["view_rifle_30cal"] = _view("view_rifle_30cal", _gun_rifle_30cal, (0.0, -0.075, 0.065), (0.0, -0.030, -0.40))

    # Modular soldier parts and complete display/corpse figures.
    reg["ally_torso"] = _part("ally_torso", _ally_torso)
    reg["ally_leg"] = _part("ally_leg", _ally_leg)
    reg["ally_arm_l"] = _part("ally_arm_l", _ally_arm_l)
    reg["ally_arm_r"] = _part("ally_arm_r", _ally_arm_r)
    reg["enemy_torso"] = _part("enemy_torso", _enemy_torso)
    reg["enemy_leg"] = _part("enemy_leg", _enemy_leg)
    reg["enemy_arm_l"] = _part("enemy_arm_l", _enemy_arm_l)
    reg["enemy_arm_r"] = _part("enemy_arm_r", _enemy_arm_r)
    reg["officer_torso"] = _part("officer_torso", _officer_torso)
    reg["soldier_ally"] = _part("soldier_ally", _full_ally)
    reg["soldier_enemy"] = _part("soldier_enemy", _full_enemy)
    reg["soldier_officer"] = _part("soldier_officer", _full_officer)

    # Environment props (origin at ground level unless noted).
    reg["crate"] = _part("crate", _prop_crate)
    reg["sandbag"] = _part("sandbag", _prop_sandbag)
    reg["barrel"] = _part("barrel", _prop_barrel)
    reg["hut"] = _part("hut", _prop_hut)
    reg["watchtower"] = _part("watchtower", _prop_watchtower)
    reg["radio"] = _part("radio", _prop_radio)
    reg["flagpole"] = _part("flagpole", _prop_flagpole)
    reg["flag"] = _part("flag", _prop_flag)
    reg["beacon"] = _part("beacon", _prop_beacon)
    reg["pine_tree"] = _part("pine_tree", _prop_pine_tree)
    reg["village_house"] = _part("village_house", _prop_village_house)
    reg["ruin_wall"] = _part("ruin_wall", _prop_ruin_wall)
    reg["bunker"] = _part("bunker", _prop_bunker)
    reg["trench"] = _part("trench", _prop_trench)
    reg["rock_cluster"] = _part("rock_cluster", _prop_rock_cluster)
    reg["fence"] = _part("fence", _prop_fence)
    reg["dead_tree"] = _part("dead_tree", _prop_dead_tree)
    reg["barn"] = _part("barn", _prop_barn)
    reg["chapel"] = _part("chapel", _prop_chapel)
    reg["haystack"] = _part("haystack", _prop_haystack)
    reg["well"] = _part("well", _prop_well)
    reg["cart"] = _part("cart", _prop_cart)
    reg["telegraph_pole"] = _part("telegraph_pole", _prop_telegraph_pole)
    reg["tank_trap"] = _part("tank_trap", _prop_tank_trap)
    reg["barbed_wire"] = _part("barbed_wire", _prop_barbed_wire)
    reg["artillery"] = _part("artillery", _prop_artillery)
    reg["wrecked_truck"] = _part("wrecked_truck", _prop_wrecked_truck)
    reg["bush"] = _part("bush", _prop_bush)
    reg["hedgerow"] = _part("hedgerow", _prop_hedgerow)
    reg["rubble_pile"] = _part("rubble_pile", _prop_rubble_pile)
    reg["grass_tuft"] = _part("grass_tuft", _prop_grass_tuft)
    reg["stone_wall"] = _part("stone_wall", _prop_stone_wall)
    return reg


def _fmt(value: float) -> str:
    # Bias away from decimal rounding boundaries so libm differences between
    # platforms do not flip the last formatted digit (or dedup keys).
    adjusted = value + 1.0e-9 if value >= 0.0 else value - 1.0e-9
    text = f"{adjusted:.5f}".rstrip("0").rstrip(".")
    if text in ("-0", ""):
        return "0"
    return text


def render_obj(b: ObjBuilder) -> "tuple[str, str]":
    """Render OBJ + MTL text for a builder without touching the filesystem."""
    verts: List[Vec3] = []
    norms: List[Vec3] = []
    uvs: List[Tuple[float, float]] = []
    v_index: Dict[Tuple[str, str, str], int] = {}
    n_index: Dict[Tuple[str, str, str], int] = {}
    t_index: Dict[Tuple[str, str], int] = {}
    faces_by_mat: "OrderedDict[str, List[Tuple[int, int, int, int, int, int, int, int, int]]]" = OrderedDict()

    def add_vert(p: Vec3) -> int:
        key = (_fmt(p[0]), _fmt(p[1]), _fmt(p[2]))
        idx = v_index.get(key)
        if idx is None:
            idx = len(verts) + 1
            v_index[key] = idx
            verts.append(p)
        return idx

    def add_norm(n: Vec3) -> int:
        key = (_fmt(n[0]), _fmt(n[1]), _fmt(n[2]))
        idx = n_index.get(key)
        if idx is None:
            idx = len(norms) + 1
            n_index[key] = idx
            norms.append(n)
        return idx

    def add_uv(p: Vec3, n: Vec3) -> int:
        ax, ay, az = abs(n[0]), abs(n[1]), abs(n[2])
        longest = max(ax, ay, az)
        # Treat near-equal components as ties so tiny libm differences cannot
        # flip the projection axis between platforms.
        if ay >= longest - 1.0e-4:
            u, v = p[0], p[2]
        elif ax >= longest - 1.0e-4:
            u, v = p[2], p[1]
        else:
            u, v = p[0], p[1]
        u *= 0.5
        v *= 0.5
        key = (_fmt(u), _fmt(v))
        idx = t_index.get(key)
        if idx is None:
            idx = len(uvs) + 1
            t_index[key] = idx
            uvs.append((u, v))
        return idx

    for mat, tris in b.tris.items():
        if mat not in MATERIALS:
            raise KeyError(f"unknown material: {mat}")
        out_faces = faces_by_mat.setdefault(mat, [])
        for tri in tris:
            idxs = []
            for pos, normal in tri:
                if vlen(normal) < 1.0e-6:
                    normal = (0.0, 1.0, 0.0)
                n = vnorm(normal)
                idxs.append((add_vert(pos), add_uv(pos, n), add_norm(n)))
            if len({i for i, _, _ in idxs}) < 3:
                continue
            out_faces.append(
                (idxs[0][0], idxs[1][0], idxs[2][0], idxs[0][1], idxs[1][1], idxs[2][1], idxs[0][2], idxs[1][2], idxs[2][2])
            )

    used_mats = [m for m, f in faces_by_mat.items() if f]
    obj_lines = [f"mtllib {b.name}.mtl", f"o {b.name}", f"# Janus procedural asset: {b.name}"]
    obj_lines.extend(f"v {_fmt(x)} {_fmt(y)} {_fmt(z)}" for x, y, z in verts)
    obj_lines.append("s off")
    obj_lines.extend(f"vt {_fmt(u)} {_fmt(v)}" for u, v in uvs)
    obj_lines.extend(f"vn {_fmt(x)} {_fmt(y)} {_fmt(z)}" for x, y, z in norms)
    for mat in used_mats:
        obj_lines.append(f"usemtl {mat}")
        for a, b_, c, ta, tb, tc, na, nb, nc in faces_by_mat[mat]:
            obj_lines.append(f"f {a}/{ta}/{na} {b_}/{tb}/{nb} {c}/{tc}/{nc}")

    mtl_lines: List[str] = [f"# Janus materials for {b.name}"]
    for mat in used_mats:
        r, g, b_, spec, shininess, alpha = MATERIALS[mat]
        mtl_lines.extend(
            [
                f"newmtl {mat}",
                f"Kd {r:.6f} {g:.6f} {b_:.6f}",
                f"Ks {spec:.6f} {spec:.6f} {spec:.6f}",
                f"Ns {shininess:.2f}",
                f"d {alpha:.3f}",
                "illum 2",
            ]
        )
        if mat in ("lamp_green", "lamp_red", "ember"):
            mtl_lines.append(f"Ke {r * 0.45:.6f} {g * 0.45:.6f} {b_ * 0.45:.6f}")
        mtl_lines.append("")
    return "\n".join(obj_lines) + "\n", "\n".join(mtl_lines) + "\n"


def build_all(out_dir: Path, check: bool = False) -> List[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    written: List[Path] = []
    failures: List[str] = []
    for stem, builder in build_registry().items():
        obj_text, mtl_text = render_obj(builder())
        for suffix, text in ((".obj", obj_text), (".mtl", mtl_text)):
            path = out_dir / f"{stem}{suffix}"
            if check:
                if not path.exists() or path.read_text(encoding="utf-8") != text:
                    failures.append(str(path))
            else:
                path.write_text(text, encoding="utf-8", newline="\n")
            written.append(path)
    if check and failures:
        raise SystemExit("Out-of-date generated 3D assets:\n" + "\n".join(failures))
    return written


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Generate Janus deterministic OBJ/MTL 3D assets.")
    parser.add_argument("--out", default=str(DEFAULT_OUT), help="Output directory (default: game/assets/models)")
    parser.add_argument("--check", action="store_true", help="Verify files match generator output without writing")
    parser.add_argument("--list", action="store_true", help="List model names")
    args = parser.parse_args(argv)
    if args.list:
        print("\n".join(build_registry().keys()))
        return 0
    out_dir = Path(args.out)
    written = build_all(out_dir, check=args.check)
    verb = "Verified" if args.check else "Wrote"
    print(f"{verb} {len(written)} model files in {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
