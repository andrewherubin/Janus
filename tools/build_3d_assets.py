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
        orientation = vdot(face_n, outward)
        scale = vlen(face_n) * vlen(outward)
        flip = orientation < 0.0
        if scale > 0.0 and abs(orientation) <= 1.0e-6 * scale:
            # Near-degenerate/twisted faces can flip sign from tiny libm
            # differences between platforms. Re-evaluate on an integer lattice
            # so winding stays byte-identical everywhere.
            def q(v: Vec3) -> Tuple[int, int, int]:
                return (int(round(v[0] * 100000.0)), int(round(v[1] * 100000.0)), int(round(v[2] * 100000.0)))

            q0, q1, q2 = q(p0), q(p1), q(p2)
            qn = (
                (q1[1] - q0[1]) * (q2[2] - q0[2]) - (q1[2] - q0[2]) * (q2[1] - q0[1]),
                (q1[2] - q0[2]) * (q2[0] - q0[0]) - (q1[0] - q0[0]) * (q2[2] - q0[2]),
                (q1[0] - q0[0]) * (q2[1] - q0[1]) - (q1[1] - q0[1]) * (q2[0] - q0[0]),
            )
            qo = q(outward)
            qd = qn[0] * qo[0] + qn[1] * qo[1] + qn[2] * qo[2]
            if qd != 0:
                flip = qd < 0
            else:
                flip = False
        if flip:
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

    def box_beveled(
        self,
        center: Vec3,
        size: Vec3,
        mat: str,
        bevel: float = 0.025,
        basis: Optional[Basis] = None,
    ) -> None:
        """Chamfered box (44 triangles) for stepped silhouettes and soft edges."""
        basis = basis or basis_identity()
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        b = min(bevel, hx * 0.45, hy * 0.45, hz * 0.45)
        if b <= 1.0e-5:
            self.box(center, size, mat, basis)
            return

        def tx(local: Vec3) -> Vec3:
            return vadd(center, apply_basis(basis, local))

        def ntx(local: Vec3) -> Vec3:
            return vnorm(apply_basis(basis, local))

        xp: Dict[Tuple[int, int, int], Vec3] = {}
        yp: Dict[Tuple[int, int, int], Vec3] = {}
        zp: Dict[Tuple[int, int, int], Vec3] = {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    key = (sx, sy, sz)
                    xp[key] = tx((sx * hx, sy * (hy - b), sz * (hz - b)))
                    yp[key] = tx((sx * (hx - b), sy * hy, sz * (hz - b)))
                    zp[key] = tx((sx * (hx - b), sy * (hy - b), sz * hz))
        for sx in (-1, 1):
            keys = [(sx, -1, -1), (sx, 1, -1), (sx, 1, 1), (sx, -1, 1)]
            self.quad([xp[k] for k in keys], mat, ntx((sx, 0.0, 0.0)))
        for sy in (-1, 1):
            keys = [(-1, sy, -1), (1, sy, -1), (1, sy, 1), (-1, sy, 1)]
            self.quad([yp[k] for k in keys], mat, ntx((0.0, sy, 0.0)))
        for sz in (-1, 1):
            keys = [(-1, -1, sz), (1, -1, sz), (1, 1, sz), (-1, 1, sz)]
            self.quad([zp[k] for k in keys], mat, ntx((0.0, 0.0, sz)))
        for sx in (-1, 1):
            for sy in (-1, 1):
                pts = [xp[(sx, sy, -1)], yp[(sx, sy, -1)], yp[(sx, sy, 1)], xp[(sx, sy, 1)]]
                self.quad(pts, mat, ntx((sx, sy, 0.0)))
        for sx in (-1, 1):
            for sz in (-1, 1):
                pts = [xp[(sx, -1, sz)], zp[(sx, -1, sz)], zp[(sx, 1, sz)], xp[(sx, 1, sz)]]
                self.quad(pts, mat, ntx((sx, 0.0, sz)))
        for sy in (-1, 1):
            for sz in (-1, 1):
                pts = [yp[(-1, sy, sz)], zp[(-1, sy, sz)], zp[(1, sy, sz)], yp[(1, sy, sz)]]
                self.quad(pts, mat, ntx((0.0, sy, sz)))
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    key = (sx, sy, sz)
                    self.tri(xp[key], yp[key], zp[key], mat, ntx((sx, sy, sz)))

    def ring(
        self,
        p0: Vec3,
        p1: Vec3,
        r_outer: float,
        r_inner: float,
        mat: str,
        segments: int = 12,
        inner_mat: Optional[str] = None,
        caps: bool = True,
    ) -> None:
        """Hollow tube / annulus with separate inner material for rims and bores."""
        axis_v = vsub(p1, p0)
        length = vlen(axis_v)
        if length < 1.0e-8 or r_outer <= r_inner:
            return
        axis = vmul(axis_v, 1.0 / length)
        ref = (0.0, 1.0, 0.0) if abs(axis[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = vnorm(vcross(axis, ref))
        v = vnorm(vcross(axis, u))
        inner = inner_mat or mat
        o0: List[Vec3] = []
        o1: List[Vec3] = []
        i0: List[Vec3] = []
        i1: List[Vec3] = []
        radials: List[Vec3] = []
        for k in range(segments):
            ang = 2.0 * math.pi * k / segments
            radial = vadd(vmul(u, math.cos(ang)), vmul(v, math.sin(ang)))
            radials.append(radial)
            o0.append(vadd(p0, vmul(radial, r_outer)))
            o1.append(vadd(p1, vmul(radial, r_outer)))
            i0.append(vadd(p0, vmul(radial, r_inner)))
            i1.append(vadd(p1, vmul(radial, r_inner)))
        for k in range(segments):
            j = (k + 1) % segments
            self.quad(
                [o0[k], o0[j], o1[j], o1[k]],
                mat,
                radials[k],
                (radials[k], radials[j], radials[j], radials[k]),
            )
            self.quad(
                [i0[j], i0[k], i1[k], i1[j]],
                inner,
                vmul(radials[k], -1.0),
                (vmul(radials[j], -1.0), vmul(radials[k], -1.0), vmul(radials[k], -1.0), vmul(radials[j], -1.0)),
            )
            if caps:
                self.quad([o0[j], o0[k], i0[k], i0[j]], inner, vmul(axis, -1.0))
                self.quad([o1[k], o1[j], i1[j], i1[k]], inner, axis)

    def lathe(
        self,
        center: Vec3,
        profile: Sequence[Tuple[float, float]],
        mat: str,
        segments: int = 14,
        smooth: bool = True,
        cap_bottom: bool = True,
        cap_top: bool = True,
    ) -> None:
        """Surface of revolution around Y using a (radius, y_offset) profile."""
        if len(profile) < 2:
            return
        cx, cy, cz = center
        radial: List[List[Vec3]] = []
        normals: List[List[Vec3]] = []
        for pi, (r, dy) in enumerate(profile):
            rr = max(r, 1.0e-4)
            rprev, yprev = profile[max(0, pi - 1)]
            rnext, ynext = profile[min(len(profile) - 1, pi + 1)]
            dr = rnext - rprev
            dyy = ynext - yprev
            nr, ny = dyy, -dr
            nlen = math.sqrt(nr * nr + ny * ny)
            if nlen < 1.0e-8:
                nr, ny = 1.0, 0.0
            else:
                nr, ny = nr / nlen, ny / nlen
            ring_pts: List[Vec3] = []
            ring_n: List[Vec3] = []
            for k in range(segments):
                ang = 2.0 * math.pi * k / segments
                ca, sa = math.cos(ang), math.sin(ang)
                ring_pts.append((cx + ca * rr, cy + dy, cz + sa * rr))
                ring_n.append(vnorm((ca * nr, ny, sa * nr)))
            radial.append(ring_pts)
            normals.append(ring_n)
        for pi in range(len(profile) - 1):
            r0 = radial[pi]
            r1 = radial[pi + 1]
            n0 = normals[pi]
            n1 = normals[pi + 1]
            for k in range(segments):
                j = (k + 1) % segments
                if smooth:
                    outward = vadd(n0[k], n1[j])
                    self.quad(
                        [r0[k], r0[j], r1[j], r1[k]],
                        mat,
                        outward,
                        (n0[k], n0[j], n1[j], n1[k]),
                    )
                else:
                    mid = (cx, cy + (profile[pi][1] + profile[pi + 1][1]) * 0.5, cz)
                    self.quad_auto([r0[k], r0[j], r1[j], r1[k]], mat, mid)
        if cap_bottom and profile[0][0] > 1.0e-4:
            rb = radial[0]
            base_c = (cx, cy + profile[0][1], cz)
            for k in range(segments):
                j = (k + 1) % segments
                self.tri(base_c, rb[k], rb[j], mat, (0.0, -1.0, 0.0))
        if cap_top and profile[-1][0] > 1.0e-4:
            rt = radial[-1]
            top_c = (cx, cy + profile[-1][1], cz)
            for k in range(segments):
                j = (k + 1) % segments
                self.tri(top_c, rt[k], rt[j], mat, (0.0, 1.0, 0.0))

    def _loft_grid(
        self,
        rings: Sequence[Sequence[Vec3]],
        centers: Sequence[Vec3],
        mat: str,
        smooth: bool = True,
        cap_start: Optional[Vec3] = None,
        cap_end: Optional[Vec3] = None,
        start_axis: Optional[Vec3] = None,
        end_axis: Optional[Vec3] = None,
    ) -> None:
        if len(rings) < 2:
            return
        seg = len(rings[0])
        if seg < 3:
            return
        nrows = len(rings)
        normals: List[List[Vec3]] = []
        for i in range(nrows):
            row: List[Vec3] = []
            i0 = max(0, i - 1)
            i1 = min(nrows - 1, i + 1)
            for j in range(seg):
                j0 = (j - 1) % seg
                j1 = (j + 1) % seg
                tu = vsub(rings[i][j1], rings[i][j0])
                tv = vsub(rings[i1][j], rings[i0][j])
                n = vcross(tv, tu)
                radial = vsub(rings[i][j], centers[i])
                if vlen(n) < 1.0e-9:
                    n = radial
                if vdot(n, radial) < 0.0:
                    n = vmul(n, -1.0)
                row.append(vnorm(n))
            normals.append(row)
        for i in range(nrows - 1):
            for j in range(seg):
                k = (j + 1) % seg
                p00, p01 = rings[i][j], rings[i][k]
                p10, p11 = rings[i + 1][j], rings[i + 1][k]
                n00, n01 = normals[i][j], normals[i][k]
                n10, n11 = normals[i + 1][j], normals[i + 1][k]
                outward = vadd(vadd(n00, n01), vadd(n10, n11))
                if smooth:
                    self.quad([p00, p01, p11, p10], mat, outward, (n00, n01, n11, n10))
                else:
                    mid = vmul(vadd(vadd(centers[i], centers[i + 1]), vadd(p00, p10)), 0.25)
                    self.quad_auto([p00, p01, p11, p10], mat, mid)
        if cap_start is not None and start_axis is not None:
            r0 = rings[0]
            for j in range(seg):
                k = (j + 1) % seg
                self.tri(cap_start, r0[j], r0[k], mat, vmul(start_axis, -1.0))
        if cap_end is not None and end_axis is not None:
            r1 = rings[-1]
            for j in range(seg):
                k = (j + 1) % seg
                self.tri(cap_end, r1[j], r1[k], mat, end_axis)

    def loft(
        self,
        rings: Sequence[Tuple[Vec3, float, float]],
        mat: str,
        segments: int = 16,
        smooth: bool = True,
        cap_bottom: bool = True,
        cap_top: bool = True,
    ) -> None:
        """Smooth surface lofted through elliptical rings ((center, rx, rz) around Y)."""
        if len(rings) < 2:
            return
        ring_pts: List[List[Vec3]] = []
        centers: List[Vec3] = []
        for center, rx, rz in rings:
            rx = max(rx, 1.0e-4)
            rz = max(rz, 1.0e-4)
            centers.append(center)
            pts: List[Vec3] = []
            for k in range(segments):
                ang = 2.0 * math.pi * k / segments
                pts.append((center[0] + math.cos(ang) * rx, center[1], center[2] + math.sin(ang) * rz))
            ring_pts.append(pts)
        start_axis = vnorm(vsub(centers[1], centers[0]))
        end_axis = vnorm(vsub(centers[-1], centers[-2]))
        self._loft_grid(
            ring_pts,
            centers,
            mat,
            smooth,
            centers[0] if cap_bottom else None,
            centers[-1] if cap_top else None,
            start_axis if cap_bottom else None,
            end_axis if cap_top else None,
        )

    def sweep(
        self,
        path: Sequence[Tuple[Vec3, float, float]],
        mat: str,
        segments: int = 12,
        smooth: bool = True,
        caps: bool = True,
        up_hint: Vec3 = (0.0, 1.0, 0.0),
    ) -> None:
        """Smooth tube following a polyline with per-point (center, r_u, r_v)."""
        if len(path) < 2:
            return
        centers = [p[0] for p in path]
        tangents: List[Vec3] = []
        for i in range(len(path)):
            if i == 0:
                t = vsub(centers[1], centers[0])
            elif i == len(path) - 1:
                t = vsub(centers[-1], centers[-2])
            else:
                t = vsub(centers[i + 1], centers[i - 1])
            tangents.append(vnorm(t))
        ref = vnorm(up_hint)
        if abs(vdot(tangents[0], ref)) > 0.95:
            ref = (1.0, 0.0, 0.0) if abs(tangents[0][0]) < 0.9 else (0.0, 0.0, 1.0)
        u = vnorm(vcross(ref, tangents[0]))
        ring_pts: List[List[Vec3]] = []
        for i, (center, ru, rv) in enumerate(path):
            t = tangents[i]
            if i > 0:
                u = vsub(u, vmul(t, vdot(u, t)))
                if vlen(u) < 1.0e-6:
                    ref2 = (1.0, 0.0, 0.0) if abs(t[0]) < 0.9 else (0.0, 1.0, 0.0)
                    u = vnorm(vcross(ref2, t))
                else:
                    u = vnorm(u)
            v = vnorm(vcross(t, u))
            ru = max(ru, 1.0e-4)
            rv = max(rv, 1.0e-4)
            pts: List[Vec3] = []
            for k in range(segments):
                ang = 2.0 * math.pi * k / segments
                radial = vadd(vmul(u, math.cos(ang) * ru), vmul(v, math.sin(ang) * rv))
                pts.append(vadd(center, radial))
            ring_pts.append(pts)
        self._loft_grid(
            ring_pts,
            centers,
            mat,
            smooth,
            centers[0] if caps else None,
            centers[-1] if caps else None,
            tangents[0] if caps else None,
            tangents[-1] if caps else None,
        )

    def squircle_sweep(
        self,
        path: Sequence[Tuple[Vec3, float, float]],
        mat: str,
        segments: int = 16,
        power: float = 3.0,
        smooth: bool = True,
        caps: bool = True,
        up_hint: Vec3 = (0.0, 1.0, 0.0),
    ) -> None:
        """Smooth tube following a polyline with superellipse cross-sections."""
        if len(path) < 2:
            return
        centers = [p[0] for p in path]
        tangents: List[Vec3] = []
        for i in range(len(path)):
            if i == 0:
                t = vsub(centers[1], centers[0])
            elif i == len(path) - 1:
                t = vsub(centers[-1], centers[-2])
            else:
                t = vsub(centers[i + 1], centers[i - 1])
            tangents.append(vnorm(t))
        ref = vnorm(up_hint)
        if abs(vdot(tangents[0], ref)) > 0.95:
            ref = (1.0, 0.0, 0.0) if abs(tangents[0][0]) < 0.9 else (0.0, 0.0, 1.0)
        u = vnorm(vcross(ref, tangents[0]))
        ring_pts: List[List[Vec3]] = []
        p = max(power, 2.0)
        exponent = 2.0 / p
        for i, (center, ru, rv) in enumerate(path):
            t = tangents[i]
            if i > 0:
                u = vsub(u, vmul(t, vdot(u, t)))
                if vlen(u) < 1.0e-6:
                    ref2 = (1.0, 0.0, 0.0) if abs(t[0]) < 0.9 else (0.0, 1.0, 0.0)
                    u = vnorm(vcross(ref2, t))
                else:
                    u = vnorm(u)
            v = vnorm(vcross(t, u))
            ru = max(ru, 1.0e-4)
            rv = max(rv, 1.0e-4)
            pts: List[Vec3] = []
            for k in range(segments):
                ang = 2.0 * math.pi * k / segments
                ca, sa = math.cos(ang), math.sin(ang)
                ex = (1.0 if ca >= 0.0 else -1.0) * (abs(ca) ** exponent)
                ey = (1.0 if sa >= 0.0 else -1.0) * (abs(sa) ** exponent)
                pts.append(vadd(center, vadd(vmul(u, ex * ru), vmul(v, ey * rv))))
            ring_pts.append(pts)
        self._loft_grid(
            ring_pts,
            centers,
            mat,
            smooth,
            centers[0] if caps else None,
            centers[-1] if caps else None,
            tangents[0] if caps else None,
            tangents[-1] if caps else None,
        )

    def faceted_rock(
        self,
        center: Vec3,
        radii: Vec3,
        mat: str,
        seed: int = 0,
        seg_u: int = 9,
        seg_v: int = 5,
        flat: bool = True,
    ) -> None:
        """Angular boulder with deterministic per-vertex displacement."""
        rx, ry, rz = radii
        rows: List[List[Vec3]] = []
        for vi in range(seg_v + 1):
            lat = -math.pi * 0.5 + math.pi * vi / seg_v
            cl, sl = math.cos(lat), math.sin(lat)
            row: List[Vec3] = []
            for ui in range(seg_u):
                lon = 2.0 * math.pi * ui / seg_u
                # Deterministic craggy displacement (no RNG state) that wraps in u.
                n = (
                    math.sin(lon * 3.0 + seed * 1.7 + vi * 0.9)
                    + math.sin(lon * 5.0 - seed * 0.9 + lat * 4.0) * 0.55
                    + math.cos(lat * 3.0 + seed * 0.4) * 0.35
                )
                scale = 1.0 + 0.11 * n
                local = (cl * math.cos(lon) * rx * scale, sl * ry * scale, cl * math.sin(lon) * rz * scale)
                row.append(vadd(center, local))
            rows.append(row)
        for vi in range(seg_v):
            r0 = rows[vi]
            r1 = rows[vi + 1]
            for ui in range(seg_u):
                uj = (ui + 1) % seg_u
                quad = [r0[ui], r0[uj], r1[uj], r1[ui]]
                mid = vmul(vadd(vadd(quad[0], quad[1]), vadd(quad[2], quad[3])), 0.25)
                outward = vsub(mid, center)
                if vi == 0:
                    self.tri(r0[ui], r1[ui], r1[uj], mat, outward)
                    self.tri(r0[ui], r1[uj], r0[uj], mat, outward)
                elif vi == seg_v - 1:
                    self.tri(r0[ui], r1[ui], r0[uj], mat, outward)
                    self.tri(r0[uj], r1[ui], r1[uj], mat, outward)
                elif flat:
                    self.tri(quad[0], quad[1], quad[2], mat, outward)
                    self.tri(quad[0], quad[2], quad[3], mat, outward)
                else:
                    self.quad(quad, mat, outward)


def _gun_screw_x(b: ObjBuilder, x: float, y: float, z: float, r: float, length: float = 0.007, mat: str = "steel_dark", segments: int = 8) -> None:
    b.cylinder((x - length * 0.5, y, z), (x + length * 0.5, y, z), r, r, mat, segments)


def _gun_screw_z(b: ObjBuilder, x: float, y: float, z: float, r: float, length: float = 0.006, mat: str = "steel_dark", segments: int = 8) -> None:
    b.cylinder((x, y, z - length * 0.5), (x, y, z + length * 0.5), r, r, mat, segments)


def _gun_band_z(b: ObjBuilder, center: Vec3, half_len: float, rx: float, ry: float, mat: str, segments: int = 16, power: float = 2.6) -> None:
    x, y, z = center
    b.squircle_sweep(
        [((x, y, z - half_len), rx * 0.92, ry * 0.92), ((x, y, z - half_len * 0.55), rx, ry), ((x, y, z + half_len * 0.55), rx, ry), ((x, y, z + half_len), rx * 0.92, ry * 0.92)],
        mat,
        segments,
        power,
    )


def _gun_trigger_guard(b: ObjBuilder, points: Sequence[Vec3], mat: str = "steel_dark", radius: float = 0.006, segments: int = 8, flat: float = 0.8) -> None:
    path = [(p, radius, radius * flat) for p in points]
    b.sweep(path, mat, segments, True, True, up_hint=(1.0, 0.0, 0.0))


def _gun_sling(b: ObjBuilder, points: Sequence[Tuple[Vec3, float]], mat: str = "leather", segments: int = 10, width: float = 0.013, thickness: float = 0.004) -> None:
    path = [(p, width, thickness) for p, w in points]
    b.sweep(path, mat, segments, True, True, up_hint=(1.0, 0.0, 0.0))


def _gun_rifle_m24(b: ObjBuilder, detail: bool = False) -> None:
    # Service rifle: sculpted walnut stock, rounded receiver, hooded sights, bolt, bands, sling.
    seg = 20 if detail else 14
    b.squircle_sweep(
        [
            ((0.0, -0.072, 0.452), 0.074, 0.116),
            ((0.0, -0.074, 0.435), 0.078, 0.124),
            ((0.0, -0.070, 0.400), 0.076, 0.122),
            ((0.0, -0.064, 0.340), 0.070, 0.106),
            ((0.0, -0.056, 0.270), 0.060, 0.084),
            ((0.0, -0.050, 0.205), 0.050, 0.064),
            ((0.0, -0.048, 0.155), 0.046, 0.058),
            ((0.0, -0.046, 0.110), 0.050, 0.062),
            ((0.0, -0.038, 0.040), 0.056, 0.066),
            ((0.0, -0.030, -0.060), 0.060, 0.066),
            ((0.0, -0.022, -0.200), 0.060, 0.062),
            ((0.0, -0.018, -0.360), 0.058, 0.056),
            ((0.0, -0.013, -0.500), 0.052, 0.050),
            ((0.0, -0.010, -0.565), 0.050, 0.046),
            ((0.0, -0.010, -0.582), 0.046, 0.042),
        ],
        "wood",
        seg,
        2.45,
    )
    # Butt plate with slightly rounded heel and toe.
    b.squircle_sweep(
        [((0.0, -0.074, 0.452), 0.077, 0.121), ((0.0, -0.074, 0.460), 0.076, 0.120), ((0.0, -0.074, 0.466), 0.070, 0.114)],
        "steel_dark",
        seg,
        2.45,
    )
    # Raised comb/cheek surface and lower walnut grip swell.
    b.squircle_sweep(
        [((0.0, 0.012, 0.235), 0.030, 0.010), ((0.0, 0.022, 0.305), 0.038, 0.013), ((0.0, 0.026, 0.385), 0.042, 0.013)],
        "wood_light",
        12,
        2.1,
    )
    if detail:
        b.squircle_sweep(
            [((0.0, -0.104, 0.115), 0.032, 0.010), ((0.0, -0.106, 0.165), 0.034, 0.012), ((0.0, -0.110, 0.205), 0.030, 0.010)],
            "wood_dark",
            12,
            2.1,
        )
    # Forend upper handguard and finger groove strips.
    b.squircle_sweep(
        [((0.0, 0.046, -0.105), 0.030, 0.018), ((0.0, 0.050, -0.220), 0.031, 0.020), ((0.0, 0.050, -0.360), 0.028, 0.018), ((0.0, 0.046, -0.455), 0.024, 0.014)],
        "wood_light",
        14,
        2.25,
    )
    for sx in (-0.012, 0.012):
        b.squircle_sweep(
            [((sx, -0.052, -0.150), 0.012, 0.006), ((sx, -0.046, -0.280), 0.013, 0.006), ((sx, -0.040, -0.450), 0.010, 0.005)],
            "wood_dark",
            8,
            2.0,
        )
    # Receiver body, front ring, rear bridge, clip guide and top raceway.
    b.squircle_sweep(
        [
            ((0.0, 0.044, 0.122), 0.029, 0.028),
            ((0.0, 0.044, 0.096), 0.036, 0.034),
            ((0.0, 0.044, 0.020), 0.040, 0.038),
            ((0.0, 0.044, -0.080), 0.040, 0.038),
            ((0.0, 0.043, -0.148), 0.039, 0.036),
            ((0.0, 0.040, -0.174), 0.033, 0.031),
        ],
        "steel_dark",
        seg,
        3.3,
    )
    b.squircle_sweep(
        [((0.0, 0.074, 0.098), 0.020, 0.010), ((0.0, 0.078, 0.010), 0.023, 0.011), ((0.0, 0.076, -0.120), 0.020, 0.010)],
        "steel",
        12,
        2.5,
    )
    b.ring((0.0, 0.043, -0.174), (0.0, 0.043, -0.150), 0.037, 0.030, "steel", seg, "steel_dark")
    b.box_beveled((0.0, 0.083, 0.055), (0.050, 0.020, 0.082), "steel_dark", 0.006)
    for sx in (-0.016, 0.016):
        b.box_beveled((sx, 0.100, 0.052), (0.007, 0.026, 0.022), "steel", 0.002)
    # Rear aperture sight ring and windage/elevation knobs (anchor: aperture center y=0.125, z=0.052).
    b.ring((0.0, 0.125, 0.043), (0.0, 0.125, 0.061), 0.0092, 0.0048, "steel_dark", 14, "charred")
    b.beam((0.0, 0.098, 0.082), (0.0, 0.116, 0.060), 0.028, 0.009, 0.034, 0.008, "steel")
    b.cylinder((0.026, 0.086, 0.055), (0.040, 0.086, 0.055), 0.012, 0.011, "steel_dark", 10)
    b.cylinder((0.040, 0.086, 0.055), (0.045, 0.086, 0.055), 0.009, 0.008, "steel", 10)
    # Bolt body, handle, knob, shroud and safety flag.
    b.cylinder((0.018, 0.064, 0.056), (0.056, 0.032, 0.086), 0.013, 0.011, "steel", 12)
    b.ellipsoid((0.064, 0.025, 0.096), (0.019, 0.018, 0.021), "steel_light", 12, 6)
    b.cylinder((0.020, 0.068, 0.102), (0.020, 0.068, 0.066), 0.017, 0.016, "steel_dark", 12)
    b.box_beveled((-0.018, 0.079, 0.086), (0.010, 0.026, 0.014), "steel_dark", 0.002)
    # Trigger guard, trigger, floorplate and action screws.
    _gun_trigger_guard(
        b,
        [
            (0.0, -0.068, -0.040),
            (0.0, -0.092, -0.032),
            (0.0, -0.100, 0.002),
            (0.0, -0.100, 0.052),
            (0.0, -0.092, 0.092),
            (0.0, -0.070, 0.112),
        ],
        "steel_dark",
        0.0065,
        10,
    )
    b.beam((0.0, -0.066, 0.040), (0.0, -0.086, 0.034), 0.010, 0.008, 0.008, 0.006, "steel")
    b.box_beveled((0.0, -0.108, 0.028), (0.054, 0.014, 0.162), "steel", 0.005)
    b.box_beveled((0.0, -0.110, 0.100), (0.036, 0.012, 0.032), "steel_dark", 0.003)
    for z in (-0.060, 0.015, 0.300):
        for sx in (-1.0, 1.0):
            _gun_screw_x(b, sx * (0.052 if z > 0.2 else 0.036), -0.030 if z > 0.2 else 0.030, z, 0.0055, 0.004, "steel_dark")
    # Barrel, gas cylinder, cleaning rod and muzzle crown/bore.
    b.cylinder((0.0, 0.038, -0.150), (0.0, 0.038, -0.760), 0.020, 0.0135, "steel_dark", seg)
    b.ring((0.0, 0.038, -0.760), (0.0, 0.038, -0.822), 0.017, 0.0115, "steel", seg, "steel_dark")
    b.ring((0.0, 0.038, -0.822), (0.0, 0.038, -0.862), 0.0165, 0.0082, "steel_light", seg, "steel_dark")
    b.cylinder((0.0, 0.038, -0.800), (0.0, 0.038, -0.858), 0.0078, 0.0078, "steel_dark", 12)
    b.cylinder((0.0, 0.006, -0.455), (0.0, 0.006, -0.785), 0.011, 0.010, "steel", 12)
    b.cylinder((0.0, 0.006, -0.785), (0.0, 0.006, -0.812), 0.015, 0.014, "steel_dark", 12)
    b.cylinder((0.0, 0.002, -0.455), (0.0, 0.002, -0.800), 0.006, 0.005, "steel", 8)
    # Front sight ramp, protective ears and post (anchor: post top y=0.125, z=-0.832).
    b.box_beveled((0.0, 0.078, -0.822), (0.042, 0.030, 0.088), "steel_dark", 0.005)
    for sx in (-0.018, 0.018):
        b.box_beveled((sx, 0.112, -0.832), (0.007, 0.052, 0.024), "steel", 0.002)
    b.box_beveled((0.0, 0.108, -0.832), (0.0055, 0.034, 0.014), "steel_light", 0.0015)
    b.box_beveled((0.0, 0.090, -0.860), (0.034, 0.036, 0.040), "steel_dark", 0.004)
    b.box_beveled((0.0, 0.008, -0.788), (0.036, 0.054, 0.050), "steel_dark", 0.005)
    # Barrel bands with screw lugs and band springs.
    for z, rx, ry in ((-0.255, 0.061, 0.062), (-0.425, 0.059, 0.058), (-0.565, 0.053, 0.051)):
        _gun_band_z(b, (0.0, -0.016, z), 0.017, rx, ry, "steel", seg, 2.45)
        b.box_beveled((0.0, -0.070, z), (0.026, 0.030, 0.028), "steel_dark", 0.004)
        _gun_screw_z(b, 0.0, -0.086, z, 0.0055, 0.010, "steel_dark")
        if detail:
            b.box_beveled((0.0, 0.014, z + 0.026), (0.010, 0.048, 0.006), "steel_dark", 0.0015)
    # Sling swivels, leather sling and brass keeper.
    b.ring((-0.004, -0.192, 0.338), (0.004, -0.192, 0.338), 0.015, 0.009, "steel_dark", 10)
    b.ring((-0.004, -0.060, -0.430), (0.004, -0.060, -0.430), 0.014, 0.008, "steel_dark", 10)
    _gun_sling(
        b,
        [
            ((0.0, -0.194, 0.330), 0.0),
            ((0.0, -0.222, 0.190), 0.0),
            ((0.0, -0.238, 0.010), 0.0),
            ((0.0, -0.225, -0.180), 0.0),
            ((0.0, -0.180, -0.345), 0.0),
            ((0.0, -0.070, -0.432), 0.0),
        ],
        "leather",
        10,
    )
    b.box_beveled((0.0, -0.158, 0.040), (0.020, 0.030, 0.036), "brass", 0.004)
    if detail:
        # Extra action pins, sling keepers, buttplate screws and rear sight knurling.
        for z in (0.060, 0.350):
            b.ellipsoid((0.0, -0.182 if z > 0.2 else 0.068, z), (0.006, 0.006, 0.004), "brass", 8, 4)
        for z in (-0.120, 0.010, 0.340):
            _gun_screw_z(b, 0.0, -0.052 if z < 0.2 else -0.074, z, 0.0045, 0.006, "steel")
        for z in (0.100, 0.150):
            b.box_beveled((0.0, -0.158, z), (0.030, 0.010, 0.016), "leather", 0.003)
        b.cylinder((0.0, 0.115, 0.062), (0.0, 0.115, 0.078), 0.005, 0.005, "steel_light", 8)
        for sx in (-0.030, 0.030):
            _gun_screw_x(b, sx, 0.044, -0.030, 0.0045, 0.004, "steel_light")
        b.box_beveled((0.0, -0.058, -0.470), (0.018, 0.008, 0.060), "steel", 0.002)


def _gun_pistol_1911(b: ObjBuilder, detail: bool = False) -> None:
    # Semi-automatic service pistol: rounded slide, bushing, frame, spur hammer, checkered walnut grips.
    seg = 20 if detail else 14
    # Slide body with rounded top and beveled lower edges.
    b.squircle_sweep(
        [
            ((0.0, 0.043, 0.022), 0.0165, 0.019),
            ((0.0, 0.044, 0.012), 0.019, 0.022),
            ((0.0, 0.044, -0.050), 0.019, 0.022),
            ((0.0, 0.044, -0.140), 0.018, 0.021),
            ((0.0, 0.044, -0.184), 0.015, 0.018),
        ],
        "steel_dark",
        seg,
        3.0,
    )
    b.squircle_sweep(
        [((0.0, 0.066, 0.014), 0.011, 0.006), ((0.0, 0.067, -0.080), 0.012, 0.006), ((0.0, 0.066, -0.178), 0.010, 0.005)],
        "steel",
        12,
        2.2,
    )
    # Side slide flats/rails.
    for sx in (-1.0, 1.0):
        b.box_beveled((sx * 0.0185, 0.040, -0.075), (0.004, 0.018, 0.170), "steel", 0.0015)
        for i in range(9 if detail else 7):
            z = -0.008 - i * 0.0072
            b.box_beveled((sx * 0.0202, 0.045, z), (0.0026, 0.028, 0.0034), "steel", 0.0008)
    # Ejection port, extractor and sight cuts.
    b.box_beveled((0.017, 0.052, -0.070), (0.006, 0.016, 0.060), "steel_dark", 0.002)
    b.box_beveled((0.018, 0.049, -0.075), (0.004, 0.012, 0.052), "charred", 0.002)
    b.box_beveled((0.019, 0.061, -0.075), (0.004, 0.004, 0.070), "steel", 0.001)
    # Rear sight and front blade (anchors: rear y=0.083 z=0.006, front y=0.0825 z=-0.180).
    b.box_beveled((0.0, 0.075, 0.006), (0.024, 0.012, 0.022), "steel_dark", 0.003)
    for sx in (-0.0065, 0.0065):
        b.box_beveled((sx, 0.0815, 0.006), (0.009, 0.010, 0.018), "steel", 0.002)
    b.box_beveled((0.0, 0.076, -0.180), (0.007, 0.013, 0.016), "steel", 0.002)
    # Barrel bushing, barrel, bore and recoil spring plug.
    b.ring((0.0, 0.036, -0.185), (0.0, 0.036, -0.203), 0.0175, 0.0112, "steel", seg, "steel_dark")
    b.cylinder((0.0, 0.036, -0.180), (0.0, 0.036, -0.206), 0.0118, 0.0112, "steel_dark", 14)
    b.cylinder((0.0, 0.036, -0.196), (0.0, 0.036, -0.210), 0.0088, 0.0088, "charred", 12)
    b.cylinder((0.0, 0.018, -0.150), (0.0, 0.018, -0.196), 0.0115, 0.0105, "steel_dark", 12)
    b.cylinder((0.0, 0.018, -0.196), (0.0, 0.018, -0.204), 0.0085, 0.008, "steel", 10)
    # Frame dust cover, rails, recoil spring housing and magazine well.
    b.squircle_sweep(
        [
            ((0.0, 0.012, 0.022), 0.0145, 0.010),
            ((0.0, 0.010, -0.050), 0.016, 0.011),
            ((0.0, 0.008, -0.120), 0.0155, 0.010),
            ((0.0, 0.006, -0.156), 0.013, 0.009),
        ],
        "steel",
        seg,
        3.0,
    )
    b.box_beveled((0.0, -0.004, -0.105), (0.026, 0.014, 0.080), "steel_dark", 0.004)
    b.box_beveled((0.0, -0.014, 0.002), (0.034, 0.036, 0.064), "steel_dark", 0.005)
    # Trigger guard, trigger, slide stop, magazine release, thumb and grip safeties.
    _gun_trigger_guard(
        b,
        [
            (0.0, -0.010, -0.086),
            (0.0, -0.046, -0.094),
            (0.0, -0.062, -0.070),
            (0.0, -0.064, -0.034),
            (0.0, -0.056, -0.006),
            (0.0, -0.024, 0.005),
        ],
        "steel_dark",
        0.0060,
        10,
        0.75,
    )
    b.beam((0.0, -0.026, -0.046), (0.0, -0.052, -0.038), 0.010, 0.008, 0.008, 0.006, "steel")
    b.cylinder((0.020, 0.030, -0.012), (0.027, 0.030, -0.012), 0.0085, 0.0075, "steel", 10)
    b.box_beveled((0.019, 0.038, -0.040), (0.008, 0.014, 0.040), "steel_dark", 0.002)
    b.cylinder((-0.020, 0.000, -0.020), (-0.028, 0.000, -0.020), 0.0085, 0.008, "steel", 10)
    b.box_beveled((-0.020, 0.004, -0.025), (0.008, 0.030, 0.014), "steel_dark", 0.002)
    b.box_beveled((0.0, -0.018, 0.024), (0.030, 0.034, 0.014), "steel_dark", 0.004)
    b.cylinder((0.0, 0.060, 0.026), (0.0, 0.076, 0.046), 0.012, 0.010, "steel_dark", 10)
    b.box_beveled((0.0, 0.082, 0.040), (0.014, 0.012, 0.026), "steel", 0.003)
    for sx in (-1.0, 1.0):
        b.cylinder((sx * 0.018, 0.034, 0.004), (sx * 0.024, 0.034, 0.004), 0.006, 0.0055, "steel_dark", 8)
    # Grip frame, mainspring housing, magazine baseplate and lanyard loop.
    b.squircle_sweep(
        [
            ((0.0, -0.030, 0.026), 0.024, 0.024),
            ((0.0, -0.070, 0.044), 0.026, 0.026),
            ((0.0, -0.112, 0.062), 0.027, 0.026),
            ((0.0, -0.146, 0.075), 0.027, 0.022),
        ],
        "steel_dark",
        seg,
        2.8,
    )
    b.squircle_sweep(
        [((0.0, -0.090, 0.066), 0.021, 0.018), ((0.0, -0.120, 0.078), 0.022, 0.016), ((0.0, -0.146, 0.086), 0.022, 0.010)],
        "steel",
        12,
        2.6,
    )
    b.box_beveled((0.0, -0.156, 0.076), (0.042, 0.012, 0.062), "steel_dark", 0.004)
    # Walnut grip panels with diamond checkering and medallions.
    for sx in (-1.0, 1.0):
        b.squircle_sweep(
            [
                ((sx * 0.021, -0.047, 0.030), 0.009, 0.021),
                ((sx * 0.023, -0.085, 0.046), 0.010, 0.023),
                ((sx * 0.024, -0.124, 0.062), 0.009, 0.022),
            ],
            "wood_dark",
            10,
            2.4,
        )
        if detail:
            for row in range(6):
                gy = -0.052 - row * 0.013
                gz = 0.033 + row * 0.0063
                gx = sx * (0.0298 + row * 0.0004)
                b.box_beveled((gx, gy, gz), (0.0035, 0.006, 0.030), "wood", 0.001, basis_from_euler(0.0, 0.0, 10.0 * sx))
        else:
            for row in range(4):
                gy = -0.058 - row * 0.017
                gz = 0.036 + row * 0.008
                b.box_beveled((sx * 0.030, gy, gz), (0.0035, 0.007, 0.034), "wood", 0.001, basis_from_euler(0.0, 0.0, 10.0 * sx))
        b.cylinder((sx * 0.026, -0.082, 0.046), (sx * 0.031, -0.082, 0.046), 0.0075, 0.0068, "steel", 10)
        b.box_beveled((sx * 0.031, -0.082, 0.046), (0.002, 0.003, 0.012), "steel_dark", 0.0006)
    b.ring((-0.011, -0.154, 0.068), (0.011, -0.160, 0.066), 0.011, 0.0065, "steel_dark", 10)
    if detail:
        for sx in (-1.0, 1.0):
            for z in (-0.030, -0.010):
                _gun_screw_x(b, sx * 0.019, 0.012, z, 0.0035, 0.003, "steel")
        b.box_beveled((0.0, -0.030, -0.150), (0.018, 0.006, 0.022), "steel", 0.0015)


def _gun_shotgun_12ga(b: ObjBuilder, detail: bool = False) -> None:
    # Pump trench shotgun: sculpted stock, rounded receiver, ribbed forend, vented heat shield, bead sight.
    seg = 20 if detail else 14
    b.squircle_sweep(
        [
            ((0.0, -0.070, 0.418), 0.068, 0.104),
            ((0.0, -0.074, 0.400), 0.078, 0.146),
            ((0.0, -0.072, 0.365), 0.076, 0.144),
            ((0.0, -0.064, 0.300), 0.068, 0.116),
            ((0.0, -0.054, 0.235), 0.056, 0.078),
            ((0.0, -0.046, 0.185), 0.046, 0.056),
            ((0.0, -0.038, 0.135), 0.043, 0.052),
            ((0.0, -0.032, 0.090), 0.048, 0.058),
            ((0.0, -0.028, 0.025), 0.056, 0.066),
        ],
        "wood",
        seg,
        2.35,
    )
    b.squircle_sweep(
        [((0.0, -0.070, 0.418), 0.073, 0.149), ((0.0, -0.070, 0.428), 0.071, 0.146), ((0.0, -0.070, 0.434), 0.064, 0.138)],
        "steel_dark",
        seg,
        2.35,
    )
    b.squircle_sweep(
        [((0.0, 0.018, 0.212), 0.030, 0.011), ((0.0, 0.028, 0.272), 0.038, 0.014), ((0.0, 0.034, 0.342), 0.043, 0.014)],
        "wood_light",
        12,
        2.2,
    )
    # Receiver body, top tang, ejection port, loading gate and bolt.
    b.squircle_sweep(
        [
            ((0.0, 0.016, 0.130), 0.027, 0.028),
            ((0.0, 0.016, 0.090), 0.034, 0.043),
            ((0.0, 0.016, 0.010), 0.037, 0.047),
            ((0.0, 0.014, -0.070), 0.036, 0.045),
            ((0.0, 0.008, -0.145), 0.033, 0.038),
            ((0.0, 0.004, -0.170), 0.030, 0.032),
        ],
        "steel_dark",
        seg,
        3.1,
    )
    b.squircle_sweep(
        [((0.0, 0.062, 0.124), 0.024, 0.008), ((0.0, 0.060, 0.040), 0.026, 0.009), ((0.0, 0.052, -0.100), 0.022, 0.008)],
        "steel",
        12,
        2.5,
    )
    b.box_beveled((0.024, 0.034, -0.055), (0.010, 0.030, 0.100), "steel_dark", 0.002)
    b.box_beveled((0.025, 0.034, -0.058), (0.006, 0.024, 0.088), "charred", 0.002)
    b.box_beveled((0.028, 0.048, -0.070), (0.006, 0.012, 0.070), "steel", 0.0015)
    b.box_beveled((0.0, -0.036, -0.045), (0.040, 0.012, 0.090), "steel", 0.003)
    # Exposed hammer, trigger guard and trigger.
    b.squircle_sweep(
        [((0.0, 0.060, 0.085), 0.014, 0.008), ((0.0, 0.074, 0.105), 0.012, 0.010), ((0.0, 0.080, 0.122), 0.010, 0.008)],
        "steel",
        10,
        2.2,
    )
    _gun_trigger_guard(
        b,
        [
            (0.0, -0.040, -0.030),
            (0.0, -0.070, -0.020),
            (0.0, -0.078, 0.020),
            (0.0, -0.076, 0.070),
            (0.0, -0.062, 0.104),
            (0.0, -0.040, 0.118),
        ],
        "steel_dark",
        0.0062,
        10,
    )
    b.beam((0.0, -0.038, 0.045), (0.0, -0.062, 0.038), 0.010, 0.008, 0.008, 0.006, "steel")
    # Barrel, bore, heat shield with vents, top rib and bead sight (anchor front y=0.095 z=-0.845).
    b.cylinder((0.0, 0.042, -0.145), (0.0, 0.042, -0.855), 0.023, 0.019, "steel_dark", seg)
    b.ring((0.0, 0.042, -0.845), (0.0, 0.042, -0.880), 0.022, 0.0155, "steel", seg, "steel_dark")
    b.cylinder((0.0, 0.042, -0.852), (0.0, 0.042, -0.878), 0.0152, 0.0152, "charred", 12)
    b.cylinder((0.0, 0.042, -0.255), (0.0, 0.042, -0.675), 0.034, 0.031, "steel_dark", seg, caps=False)
    for i in range(11 if detail else 9):
        z = -0.295 - i * 0.038
        b.ring((0.0, 0.042, z), (0.0, 0.042, z - 0.013), 0.038, 0.0335, "steel", 16, "steel_dark")
        if detail and i < 7:
            for ang in (0.78, 1.57, 2.36):
                hx = math.cos(ang) * 0.034
                hy = 0.042 + math.sin(ang) * 0.034
                b.ellipsoid((hx, hy, z - 0.025), (0.006, 0.006, 0.011), "charred", 8, 4, basis_from_euler(0.0, 0.0, math.degrees(ang)))
    b.box_beveled((0.0, 0.078, -0.470), (0.012, 0.012, 0.420), "steel", 0.003)
    b.box_beveled((0.0, 0.086, -0.842), (0.012, 0.016, 0.030), "steel_dark", 0.002)
    b.ellipsoid((0.0, 0.095, -0.845), (0.0052, 0.0052, 0.0052), "brass", 10, 5)
    # Rear ghost notch at the top tang (anchor rear y=0.077 z=0.095).
    for sx in (-0.009, 0.009):
        b.box_beveled((sx, 0.083, 0.095), (0.008, 0.014, 0.020), "steel", 0.002)
    b.box_beveled((0.0, 0.075, 0.095), (0.026, 0.008, 0.026), "steel_dark", 0.002)
    # Magazine tube, clamp rings, end cap, bayonet lug and action bars.
    b.cylinder((0.0, 0.006, -0.145), (0.0, 0.006, -0.790), 0.022, 0.020, "steel_dark", seg)
    b.ring((0.0, 0.006, -0.790), (0.0, 0.006, -0.818), 0.026, 0.017, "steel", seg, "steel_dark")
    for z in (-0.300, -0.620):
        b.box_beveled((0.0, 0.024, z), (0.064, 0.062, 0.028), "steel", 0.006)
        b.box_beveled((0.0, 0.046, z), (0.068, 0.014, 0.032), "steel_dark", 0.003)
        b.box_beveled((0.0, -0.002, z), (0.046, 0.022, 0.026), "steel_dark", 0.004)
        _gun_screw_x(b, 0.034, 0.024, z, 0.011, 0.006, "steel_dark", 6)
    b.box_beveled((0.0, 0.002, -0.824), (0.048, 0.070, 0.046), "steel_dark", 0.005)
    b.box_beveled((0.0, 0.046, -0.846), (0.030, 0.020, 0.034), "steel", 0.003)
    for sx in (-0.020, 0.020):
        b.beam((sx, 0.012, -0.405), (sx, 0.014, -0.230), 0.012, 0.024, 0.012, 0.024, "steel_dark")
    # Ribbed wooden pump forend with rounded contour and action tube.
    b.squircle_sweep(
        [
            ((0.0, 0.008, -0.405), 0.038, 0.032),
            ((0.0, 0.008, -0.425), 0.046, 0.040),
            ((0.0, 0.008, -0.500), 0.046, 0.040),
            ((0.0, 0.008, -0.575), 0.044, 0.038),
            ((0.0, 0.008, -0.598), 0.036, 0.030),
        ],
        "wood",
        seg,
        2.25,
    )
    for i in range(10 if detail else 8):
        z = -0.432 - i * 0.017
        _gun_band_z(b, (0.0, 0.008, z), 0.0055, 0.049 - i * 0.0005, 0.043, "wood_light", 14, 2.25)
    if detail:
        for z in (-0.450, -0.550):
            _gun_screw_x(b, 0.046, 0.008, z, 0.006, 0.004, "steel_dark")
    # Sling swivels, leather sling and brass keeper.
    b.ring((-0.004, -0.206, 0.330), (0.004, -0.206, 0.330), 0.015, 0.009, "steel_dark", 10)
    b.ring((-0.004, -0.060, -0.620), (0.004, -0.060, -0.620), 0.015, 0.009, "steel_dark", 10)
    _gun_sling(
        b,
        [
            ((0.0, -0.208, 0.322), 0.0),
            ((0.0, -0.240, 0.160), 0.0),
            ((0.0, -0.255, -0.040), 0.0),
            ((0.0, -0.240, -0.250), 0.0),
            ((0.0, -0.185, -0.440), 0.0),
            ((0.0, -0.062, -0.618), 0.0),
        ],
        "leather",
        10,
    )
    b.box_beveled((0.0, -0.168, 0.020), (0.020, 0.030, 0.036), "brass", 0.004)
    if detail:
        for sx in (-1.0, 1.0):
            for z in (-0.030, 0.040, 0.320):
                _gun_screw_x(b, sx * 0.036, 0.022 if z < 0.2 else -0.048, z, 0.0048, 0.004, "steel")
        for z in (0.075, 0.115):
            b.box_beveled((0.0, -0.174, z), (0.032, 0.010, 0.016), "leather", 0.003)


def _gun_mg_browning(b: ObjBuilder, detail: bool = False) -> None:
    # Medium machine gun: rounded water-cooled jacket, ventilated shroud, receiver, spade grips,
    # feed tray/belt, ammo box and folding bipod. Carry handle is the only wood_dark surface (ADS clearance).
    seg = 20 if detail else 14
    # Receiver body with rounded profile, side plates and rivets.
    b.squircle_sweep(
        [
            ((0.0, 0.020, 0.196), 0.044, 0.054),
            ((0.0, 0.020, 0.160), 0.049, 0.060),
            ((0.0, 0.020, 0.020), 0.052, 0.063),
            ((0.0, 0.020, -0.120), 0.050, 0.060),
            ((0.0, 0.022, -0.180), 0.045, 0.054),
        ],
        "steel_dark",
        seg,
        3.1,
    )
    for sx in (-1.0, 1.0):
        b.box_beveled((sx * 0.048, 0.018, 0.010), (0.007, 0.086, 0.250), "steel", 0.003)
        if detail:
            for z in (-0.090, -0.030, 0.030, 0.090, 0.140):
                for y in (-0.014, 0.050):
                    b.ellipsoid((sx * 0.052, y, z), (0.0045, 0.0045, 0.0045), "steel_dark", 8, 3)
    # Top cover, feed tray, latch and rear backplate.
    b.box_beveled((0.0, 0.086, -0.025), (0.084, 0.034, 0.265), "steel", 0.007)
    b.squircle_sweep(
        [((0.0, 0.102, 0.060), 0.032, 0.012), ((0.0, 0.104, -0.030), 0.034, 0.013), ((0.0, 0.100, -0.145), 0.028, 0.010)],
        "steel_dark",
        12,
        2.4,
    )
    b.box_beveled((0.0, 0.020, 0.196), (0.098, 0.132, 0.026), "steel", 0.006)
    b.box_beveled((0.0, 0.020, 0.212), (0.060, 0.080, 0.020), "steel_dark", 0.005)
    b.box_beveled((0.0, 0.052, -0.020), (0.108, 0.030, 0.140), "steel_dark", 0.005)
    # Spade grips (timber handles are 'wood' so ADS wood_dark clearance only hides the carry handle).
    for x in (-0.052, 0.052):
        b.cylinder((x, 0.026, 0.296), (x, 0.042, 0.296), 0.024, 0.024, "steel_dark", 12)
        b.squircle_sweep(
            [((x, 0.024, 0.296), 0.020, 0.020), ((x, -0.014, 0.296), 0.021, 0.021), ((x, -0.054, 0.296), 0.019, 0.019), ((x, -0.090, 0.296), 0.022, 0.022)],
            "wood",
            12,
            2.0,
        )
        b.cylinder((x, -0.084, 0.296), (x, -0.098, 0.296), 0.023, 0.021, "steel_dark", 12)
    b.box_beveled((0.0, 0.032, 0.296), (0.132, 0.026, 0.032), "steel_dark", 0.006)
    b.beam((0.0, -0.004, 0.286), (0.0, -0.052, 0.270), 0.014, 0.011, 0.012, 0.010, "steel")
    b.beam((0.0, -0.006, 0.312), (0.0, -0.054, 0.300), 0.012, 0.010, 0.010, 0.009, "steel")
    # Rear sight leaf with aperture (anchor rear y=0.132 z=0.070).
    b.box_beveled((0.0, 0.112, 0.070), (0.020, 0.034, 0.030), "steel_dark", 0.004)
    b.ring((0.0, 0.132, 0.060), (0.0, 0.132, 0.080), 0.0090, 0.0046, "steel", 12, "charred")
    b.cylinder((0.018, 0.122, 0.078), (0.030, 0.122, 0.078), 0.011, 0.010, "steel_dark", 10)
    b.box_beveled((0.0, 0.108, 0.090), (0.032, 0.016, 0.024), "steel", 0.003)
    # Barrel, water jacket, cooling rings, vents, booster and muzzle (muzzle at z=-1.085).
    b.cylinder((0.0, 0.030, -0.180), (0.0, 0.030, -0.980), 0.026, 0.021, "steel_dark", seg)
    b.squircle_sweep(
        [((0.0, 0.030, -0.215), 0.041, 0.041), ((0.0, 0.030, -0.245), 0.047, 0.047), ((0.0, 0.030, -0.770), 0.045, 0.045), ((0.0, 0.030, -0.800), 0.040, 0.040)],
        "steel_dark",
        seg,
        2.0,
    )
    ring_count = 11 if detail else 9
    for i in range(ring_count):
        z = -0.290 - i * (0.445 / (ring_count - 1))
        b.ring((0.0, 0.030, z), (0.0, 0.030, z - 0.017), 0.0545, 0.0455, "steel", seg, "steel_dark")
        if detail:
            for ang in (0.6, 1.57, 2.54, 3.5):
                hx = math.cos(ang) * 0.049
                hy = 0.030 + math.sin(ang) * 0.049
                b.ellipsoid((hx, hy, z - 0.0085), (0.0065, 0.0065, 0.010), "charred", 8, 4, basis_from_euler(0.0, 0.0, math.degrees(ang)))
    b.ring((0.0, 0.030, -0.800), (0.0, 0.030, -0.905), 0.040, 0.030, "steel", seg, "steel_dark")
    b.ring((0.0, 0.030, -0.970), (0.0, 0.030, -1.040), 0.034, 0.028, "steel", seg, "steel_dark")
    b.ring((0.0, 0.030, -1.040), (0.0, 0.030, -1.082), 0.032, 0.021, "steel_dark", seg, "charred")
    b.cylinder((0.0, 0.030, -1.060), (0.0, 0.030, -1.085), 0.018, 0.018, "charred", 12)
    for k in range(6):
        ang = k * math.pi / 3.0
        b.box_beveled((math.cos(ang) * 0.029, 0.030 + math.sin(ang) * 0.029, -1.040), (0.016, 0.010, 0.032), "charred", 0.002, basis_from_euler(0.0, 0.0, math.degrees(ang)))
    # Carry handle (wood_dark) on steel brackets above receiver.
    b.squircle_sweep(
        [((0.0, 0.128, 0.034), 0.017, 0.017), ((0.0, 0.130, -0.020), 0.018, 0.018), ((0.0, 0.128, -0.092), 0.018, 0.018), ((0.0, 0.126, -0.112), 0.016, 0.016)],
        "wood_dark",
        12,
        2.0,
    )
    for z in (0.028, -0.105):
        b.box_beveled((0.0, 0.104, z), (0.018, 0.044, 0.020), "steel_dark", 0.004)
    # Front sight tower with protective wings and steel post (anchor front y=0.119 z=-0.955).
    b.box_beveled((0.0, 0.084, -0.950), (0.036, 0.078, 0.040), "steel_dark", 0.005)
    for sx in (-0.020, 0.020):
        b.box_beveled((sx, 0.100, -0.955), (0.008, 0.056, 0.030), "steel", 0.002)
    b.box_beveled((0.0, 0.100, -0.955), (0.006, 0.038, 0.016), "steel_light", 0.0015)
    b.box_beveled((0.0, 0.018, -0.975), (0.048, 0.088, 0.040), "steel_dark", 0.006)
    # Feed tray cover latch, belt feed chute with brass cartridges and steel links.
    b.box_beveled((0.0, 0.042, -0.020), (0.112, 0.032, 0.132), "steel_dark", 0.005)
    b.beam((-0.052, 0.072, 0.042), (0.050, 0.072, -0.062), 0.050, 0.060, 0.050, 0.060, "gear_dark")
    for i in range(8):
        t = i / 7.0
        p = vmix((-0.062, 0.074, 0.042), (0.012, 0.096, -0.060), t)
        b.cylinder(vadd(p, (-0.014, 0.0, 0.0)), vadd(p, (0.014, 0.0, 0.0)), 0.0095, 0.0095, "brass", 10)
        b.box_beveled(vadd(p, (0.0, 0.0, 0.004)), (0.034, 0.020, 0.010), "steel_dark", 0.002)
    # Ammunition box with rounded edges, lid seam, latch, handle, stencil and hinged bracket.
    b.box_beveled((-0.160, -0.070, 0.045), (0.150, 0.180, 0.240), "barrel_green", 0.016)
    b.box_beveled((-0.160, -0.070, 0.166), (0.118, 0.106, 0.010), "canvas", 0.004)
    b.box_beveled((-0.160, -0.070, 0.171), (0.080, 0.030, 0.008), "uniform_ally_dark", 0.003)
    b.box_beveled((-0.160, 0.024, 0.045), (0.154, 0.022, 0.242), "metal_rust", 0.005)
    b.box_beveled((-0.160, -0.162, 0.045), (0.154, 0.020, 0.244), "steel_dark", 0.005)
    b.beam((-0.205, 0.042, 0.045), (-0.115, 0.042, 0.045), 0.026, 0.020, 0.026, 0.020, "steel")
    b.box_beveled((-0.160, 0.006, 0.168), (0.036, 0.044, 0.018), "steel_dark", 0.004)
    for sx in (-0.220, -0.100):
        b.beam((sx, 0.082, 0.050), (sx, 0.070, -0.040), 0.024, 0.016, 0.024, 0.016, "steel_dark")
    # Folding bipod with spring collars and spiked feet.
    for side in (-1.0, 1.0):
        p0 = (0.0, -0.018, -0.855)
        p1 = (side * 0.235, -0.335, -0.790)
        b.cylinder(p0, p1, 0.020, 0.016, "steel_dark", 12)
        b.cylinder(vmix(p0, p1, 0.22), vmix(p0, p1, 0.30), 0.022, 0.022, "steel", 10)
        b.cylinder((side * 0.235, -0.335, -0.790), (side * 0.235, -0.370, -0.790), 0.026, 0.022, "steel_dark", 10)
        b.box_beveled((side * 0.235, -0.378, -0.790), (0.056, 0.016, 0.066), "metal_rust", 0.004)
    b.box_beveled((0.0, -0.010, -0.855), (0.060, 0.050, 0.060), "steel", 0.006)
    if detail:
        for z in (-0.140, -0.060, 0.020, 0.110):
            for sx in (-0.044, 0.044):
                _gun_screw_x(b, sx, 0.062, z, 0.0045, 0.004, "steel_light")
        b.box_beveled((-0.160, 0.032, 0.045), (0.060, 0.008, 0.100), "barrel_green", 0.002)


def _gun_rifle_30cal(b: ObjBuilder, detail: bool = False) -> None:
    # Scoped marksman rifle: full stock, heavy barrel, top-mounted scope with turrets/lenses, sling.
    seg = 20 if detail else 14
    b.squircle_sweep(
        [
            ((0.0, -0.074, 0.452), 0.076, 0.118),
            ((0.0, -0.078, 0.430), 0.080, 0.126),
            ((0.0, -0.072, 0.390), 0.076, 0.120),
            ((0.0, -0.064, 0.330), 0.068, 0.102),
            ((0.0, -0.056, 0.260), 0.058, 0.080),
            ((0.0, -0.052, 0.200), 0.048, 0.060),
            ((0.0, -0.050, 0.145), 0.044, 0.054),
            ((0.0, -0.042, 0.080), 0.052, 0.062),
            ((0.0, -0.034, 0.010), 0.058, 0.066),
            ((0.0, -0.026, -0.080), 0.060, 0.064),
            ((0.0, -0.018, -0.240), 0.060, 0.058),
            ((0.0, -0.012, -0.430), 0.056, 0.052),
            ((0.0, -0.008, -0.600), 0.050, 0.046),
            ((0.0, -0.008, -0.672), 0.044, 0.040),
        ],
        "wood",
        seg,
        2.45,
    )
    b.squircle_sweep(
        [((0.0, -0.076, 0.452), 0.079, 0.123), ((0.0, -0.076, 0.462), 0.072, 0.115)],
        "steel_dark",
        seg,
        2.45,
    )
    b.squircle_sweep(
        [((0.0, 0.014, 0.220), 0.030, 0.010), ((0.0, 0.026, 0.290), 0.040, 0.014), ((0.0, 0.030, 0.380), 0.044, 0.014)],
        "wood_light",
        12,
        2.1,
    )
    b.squircle_sweep(
        [((0.0, 0.044, -0.100), 0.030, 0.019), ((0.0, 0.048, -0.250), 0.031, 0.020), ((0.0, 0.048, -0.470), 0.028, 0.018), ((0.0, 0.046, -0.610), 0.023, 0.013)],
        "wood_light",
        14,
        2.25,
    )
    for sx in (-0.012, 0.012):
        b.squircle_sweep(
            [((sx, -0.048, -0.140), 0.012, 0.006), ((sx, -0.042, -0.310), 0.013, 0.006), ((sx, -0.034, -0.540), 0.010, 0.005)],
            "wood_dark",
            8,
            2.0,
        )
    # Receiver, bolt, trigger group and floorplate.
    b.squircle_sweep(
        [
            ((0.0, 0.042, 0.120), 0.030, 0.028),
            ((0.0, 0.042, 0.090), 0.036, 0.034),
            ((0.0, 0.042, 0.010), 0.040, 0.038),
            ((0.0, 0.042, -0.100), 0.040, 0.038),
            ((0.0, 0.040, -0.180), 0.038, 0.034),
            ((0.0, 0.038, -0.210), 0.032, 0.030),
        ],
        "steel_dark",
        seg,
        3.3,
    )
    b.squircle_sweep(
        [((0.0, 0.074, 0.094), 0.020, 0.010), ((0.0, 0.078, 0.000), 0.023, 0.011), ((0.0, 0.076, -0.140), 0.020, 0.010)],
        "steel",
        12,
        2.5,
    )
    b.cylinder((0.018, 0.062, 0.054), (0.058, 0.030, 0.086), 0.013, 0.011, "steel", 12)
    b.ellipsoid((0.066, 0.024, 0.096), (0.019, 0.018, 0.021), "steel_light", 12, 6)
    b.cylinder((0.020, 0.068, 0.102), (0.020, 0.068, 0.066), 0.017, 0.016, "steel_dark", 12)
    b.box_beveled((-0.018, 0.079, 0.086), (0.010, 0.026, 0.014), "steel_dark", 0.002)
    _gun_trigger_guard(
        b,
        [
            (0.0, -0.068, -0.042),
            (0.0, -0.092, -0.034),
            (0.0, -0.100, 0.000),
            (0.0, -0.100, 0.052),
            (0.0, -0.092, 0.094),
            (0.0, -0.070, 0.114),
        ],
        "steel_dark",
        0.0065,
        10,
    )
    b.beam((0.0, -0.066, 0.040), (0.0, -0.086, 0.034), 0.010, 0.008, 0.008, 0.006, "steel")
    b.box_beveled((0.0, -0.110, 0.026), (0.054, 0.014, 0.170), "steel", 0.005)
    b.box_beveled((0.0, -0.112, 0.094), (0.036, 0.012, 0.034), "steel_dark", 0.003)
    # Heavy barrel, muzzle crown/bore, cleaning rod, bands and bayonet lug.
    b.cylinder((0.0, 0.036, -0.180), (0.0, 0.036, -0.960), 0.021, 0.013, "steel_dark", seg)
    b.ring((0.0, 0.036, -0.960), (0.0, 0.036, -1.020), 0.0175, 0.0115, "steel", seg, "steel_dark")
    b.ring((0.0, 0.036, -1.020), (0.0, 0.036, -1.058), 0.017, 0.008, "steel_light", seg, "steel_dark")
    b.cylinder((0.0, 0.036, -0.995), (0.0, 0.036, -1.054), 0.0076, 0.0076, "steel_dark", 12)
    b.cylinder((0.0, 0.004, -0.580), (0.0, 0.004, -0.980), 0.010, 0.009, "steel", 10)
    b.box_beveled((0.0, 0.008, -0.988), (0.036, 0.058, 0.048), "steel_dark", 0.005)
    b.box_beveled((0.0, 0.070, -0.985), (0.032, 0.022, 0.058), "steel_dark", 0.004)
    for sx in (-0.021, 0.021):
        b.box_beveled((sx, 0.090, -0.985), (0.008, 0.050, 0.058), "steel", 0.002)
    b.box_beveled((0.0, 0.110, -0.985), (0.050, 0.008, 0.058), "steel", 0.002)
    for z, rx, ry in ((-0.270, 0.062, 0.064), (-0.470, 0.060, 0.060), (-0.655, 0.052, 0.051)):
        _gun_band_z(b, (0.0, -0.014, z), 0.017, rx, ry, "steel", seg, 2.45)
        b.box_beveled((0.0, -0.070, z), (0.026, 0.030, 0.028), "steel_dark", 0.004)
    # Scope: tube, objective/ocular bells, lenses, turrets, rings and mounts (axis y=0.146).
    b.cylinder((0.0, 0.146, 0.180), (0.0, 0.146, -0.215), 0.0185, 0.0185, "steel_dark", seg)
    b.squircle_sweep(
        [((0.0, 0.146, -0.210), 0.020, 0.020), ((0.0, 0.146, -0.245), 0.026, 0.026), ((0.0, 0.146, -0.288), 0.032, 0.032), ((0.0, 0.146, -0.302), 0.031, 0.031)],
        "steel_dark",
        seg,
        2.1,
    )
    b.squircle_sweep(
        [((0.0, 0.146, 0.165), 0.020, 0.020), ((0.0, 0.146, 0.190), 0.025, 0.025), ((0.0, 0.146, 0.222), 0.024, 0.024), ((0.0, 0.146, 0.230), 0.022, 0.022)],
        "steel_dark",
        seg,
        2.1,
    )
    b.ring((0.0, 0.146, -0.302), (0.0, 0.146, -0.310), 0.031, 0.025, "steel", seg, "glass_dark")
    b.cylinder((0.0, 0.146, -0.300), (0.0, 0.146, -0.306), 0.025, 0.025, "glass_dark", 16)
    b.cylinder((0.0, 0.146, 0.222), (0.0, 0.146, 0.228), 0.023, 0.023, "glass_dark", 16)
    # Turrets with knurled caps.
    b.cylinder((0.0, 0.164, -0.040), (0.0, 0.190, -0.040), 0.016, 0.016, "steel", 12)
    b.cylinder((0.0, 0.190, -0.040), (0.0, 0.198, -0.040), 0.019, 0.019, "steel_dark", 12)
    b.cylinder((0.0, 0.198, -0.040), (0.0, 0.204, -0.040), 0.014, 0.013, "steel_light", 10)
    b.cylinder((0.018, 0.146, -0.040), (0.044, 0.146, -0.040), 0.015, 0.015, "steel", 12)
    b.cylinder((0.044, 0.146, -0.040), (0.052, 0.146, -0.040), 0.018, 0.018, "steel_dark", 12)
    for z in (-0.165, 0.090):
        b.ring((0.0, 0.146, z - 0.015), (0.0, 0.146, z + 0.015), 0.0245, 0.0195, "steel", seg, "steel_dark")
        b.box_beveled((0.0, 0.116, z), (0.030, 0.042, 0.032), "steel_dark", 0.004)
        b.box_beveled((0.0, 0.092, z), (0.054, 0.014, 0.042), "steel", 0.003)
        _gun_screw_x(b, 0.028, 0.092, z, 0.007, 0.004, "steel_dark")
    # Sling swivels, leather sling, brass keeper and detail screws.
    b.ring((-0.004, -0.200, 0.344), (0.004, -0.200, 0.344), 0.016, 0.009, "steel_dark", 10)
    b.ring((-0.004, -0.062, -0.530), (0.004, -0.062, -0.530), 0.015, 0.009, "steel_dark", 10)
    _gun_sling(
        b,
        [
            ((0.0, -0.202, 0.336), 0.0),
            ((0.0, -0.232, 0.180), 0.0),
            ((0.0, -0.248, -0.030), 0.0),
            ((0.0, -0.232, -0.250), 0.0),
            ((0.0, -0.178, -0.420), 0.0),
            ((0.0, -0.064, -0.528), 0.0),
        ],
        "leather",
        10,
    )
    b.box_beveled((0.0, -0.164, 0.040), (0.020, 0.030, 0.036), "brass", 0.004)
    if detail:
        for sx in (-0.034, 0.034):
            _gun_screw_x(b, sx, 0.042, -0.050, 0.0045, 0.004, "steel_light")
        for z in (-0.090, 0.025, 0.350):
            _gun_screw_z(b, 0.0, -0.060 if z < 0.2 else -0.078, z, 0.0045, 0.006, "steel")
        for z in (0.090, 0.130):
            b.box_beveled((0.0, -0.162, z), (0.030, 0.010, 0.016), "leather", 0.003)
        # Knurled turret rings.
        for k in range(8):
            ang = k * math.pi / 4.0
            b.box_beveled((math.cos(ang) * 0.019, 0.194, -0.040 + math.sin(ang) * 0.019), (0.0045, 0.005, 0.0045), "steel_dark", 0.001)




def _basis_axes(x_axis: Vec3, y_axis: Vec3, z_axis: Vec3) -> Basis:
    return (vnorm(x_axis), vnorm(y_axis), vnorm(z_axis))


def _orthonormal_frame(forward: Vec3, normal: Vec3) -> Tuple[Vec3, Vec3, Vec3]:
    f = vnorm(forward)
    n = vsub(vnorm(normal), vmul(f, vdot(vnorm(normal), f)))
    if vlen(n) < 1.0e-6:
        alt = (0.0, 1.0, 0.0) if abs(f[1]) < 0.9 else (1.0, 0.0, 0.0)
        n = vsub(alt, vmul(f, vdot(alt, f)))
    n = vnorm(n)
    across = vnorm(vcross(n, f))
    return across, n, f


def _profile_sample(
    profile: Sequence[Tuple[float, float, float, float, float]], y: float
) -> Tuple[float, float, float, float]:
    if y <= profile[0][0]:
        _cy, rx, rz, cx, cz = profile[0]
        return cx, cz, rx, rz
    if y >= profile[-1][0]:
        _cy, rx, rz, cx, cz = profile[-1]
        return cx, cz, rx, rz
    for i in range(len(profile) - 1):
        y0, rx0, rz0, cx0, cz0 = profile[i]
        y1, rx1, rz1, cx1, cz1 = profile[i + 1]
        if y0 <= y <= y1:
            t = (y - y0) / max(y1 - y0, 1.0e-6)
            return (
                cx0 + (cx1 - cx0) * t,
                cz0 + (cz1 - cz0) * t,
                rx0 + (rx1 - rx0) * t,
                rz0 + (rz1 - rz0) * t,
            )
    _cy, rx, rz, cx, cz = profile[-1]
    return cx, cz, rx, rz


def _profile_front(
    profile: Sequence[Tuple[float, float, float, float, float]], x: float, y: float, lift: float = 0.0
) -> float:
    cx, cz, rx, rz = _profile_sample(profile, y)
    u = max(-0.98, min(0.98, (x - cx) / max(rx, 1.0e-4)))
    return cz + rz * math.sqrt(max(0.0, 1.0 - u * u)) + lift


def _profile_back(
    profile: Sequence[Tuple[float, float, float, float, float]], x: float, y: float, lift: float = 0.0
) -> float:
    cx, cz, rx, rz = _profile_sample(profile, y)
    u = max(-0.98, min(0.98, (x - cx) / max(rx, 1.0e-4)))
    return cz - rz * math.sqrt(max(0.0, 1.0 - u * u)) - lift


def _fold(
    b: ObjBuilder,
    points: Sequence[Vec3],
    radius: float,
    mat: str,
    segments: int = 5,
) -> None:
    path = [(p, radius, radius * 0.80) for p in points]
    b.sweep(path, mat, segments, True, True)


def _button(b: ObjBuilder, x: float, y: float, z: float, r: float = 0.008, mat: str = "brass", detail: bool = False) -> None:
    b.cylinder((x, y, z - 0.002), (x, y, z + 0.0045), r, r * 0.90, mat, 8 if detail else 6)
    if detail:
        b.cylinder((x, y, z + 0.0045), (x, y, z + 0.0070), r * 0.66, r * 0.52, mat, 8)
        b.ring((x, y, z + 0.0005), (x, y, z + 0.0025), r * 1.12, r * 0.94, mat, 8, mat, caps=False)


def _ellipse_point(cx: float, cz: float, rx: float, rz: float, ang: float) -> Tuple[float, float, float]:
    return (cx + math.cos(ang) * rx, cz + math.sin(ang) * rz)


def _ellipse_yaw(nx: float, nz: float) -> float:
    return math.degrees(math.atan2(nx, nz))


def _strap(
    b: ObjBuilder,
    points: Sequence[Vec3],
    width: float,
    thick: float,
    mat: str,
    segments: int = 5,
) -> None:
    path = [(p, width * 0.5, thick * 0.5) for p in points]
    b.sweep(path, mat, segments, True, True)


def _buckle(
    b: ObjBuilder,
    center: Vec3,
    width: float,
    height: float,
    depth: float,
    frame_mat: str = "brass",
    inner_mat: str = "leather_dark",
    basis: Optional[Basis] = None,
) -> None:
    b.box_beveled(center, (width, height, depth), frame_mat, min(width, height) * 0.14, basis)
    inset = vadd(center, apply_basis(basis or basis_identity(), (0.0, 0.0, depth * 0.62)))
    b.box(inset, (width * 0.58, height * 0.54, depth * 0.34), inner_mat, basis)
    b.box(vadd(inset, apply_basis(basis or basis_identity(), (0.0, 0.0, depth * 0.24))), (width * 0.14, height * 0.72, depth * 0.28), frame_mat, basis)


def _rivet(b: ObjBuilder, pos: Vec3, r: float, mat: str = "brass", flat: bool = True) -> None:
    b.ellipsoid(pos, (r, r, r * (0.55 if flat else 0.85)), mat, 5, 3)


def _pouch(
    b: ObjBuilder,
    center: Vec3,
    yaw: float,
    body_mat: str,
    flap_mat: str,
    width: float = 0.060,
    height: float = 0.082,
    depth: float = 0.044,
    lod: bool = False,
) -> None:
    with b.placed(center, yaw):
        if lod:
            b.box((0.0, 0.0, 0.0), (width, height, depth), body_mat)
            b.box((0.0, height * 0.5 - 0.014, depth * 0.36), (width + 0.007, height * 0.36, depth * 0.76), flap_mat)
            b.cylinder((0.0, height * 0.5 - 0.020, depth * 0.74), (0.0, height * 0.5 - 0.020, depth * 0.82), 0.0055, 0.0050, "brass", 6)
        else:
            b.box_beveled((0.0, 0.0, 0.0), (width, height, depth), body_mat, 0.008)
            b.box((0.0, -height * 0.22, depth * 0.48), (width * 0.86, height * 0.42, 0.006), body_mat)
            b.box((0.0, height * 0.5 - 0.014, depth * 0.36), (width + 0.007, height * 0.38, depth * 0.78), flap_mat)
            b.box_beveled((0.0, height * 0.5 - 0.028, depth * 0.40), (width * 0.94, height * 0.20, depth * 0.75), body_mat, 0.004)
            _strap(b, [(-width * 0.16, height * 0.5 - 0.006, depth * 0.69), (-width * 0.16, height * 0.5 - 0.050, depth * 0.72)], 0.012, 0.007, "leather_dark", 4)
            b.cylinder((0.0, height * 0.5 - 0.036, depth * 0.72), (0.0, height * 0.5 - 0.036, depth * 0.84), 0.0058, 0.0050, "brass", 7)
            for sx in (-1.0, 1.0):
                b.box((sx * (width * 0.5 - 0.003), 0.0, 0.0), (0.007, height * 0.80, depth * 0.74), flap_mat)
                _rivet(b, (sx * width * 0.36, height * 0.16, depth * 0.53), 0.0034, "brass")
            b.box((0.0, 0.0, -depth * 0.48), (width * 0.44, height * 0.72, 0.012), "canvas_dark")
        # Belt loops behind the pouch.
        for sx in (-1.0, 1.0):
            b.box((sx * width * 0.28, height * 0.16, -depth * 0.50), (width * 0.22, height * 0.56, 0.012), "leather_dark")


def _add_hand(
    b: ObjBuilder,
    wrist: Vec3,
    palm: Vec3,
    forward: Vec3,
    palm_normal: Vec3,
    thumb_sign: float,
    glove: str,
    uniform_dark: str,
    curl: Tuple[float, float, float] = (0.18, 0.72, 1.16),
    scale: float = 1.0,
    gauntlet_len: float = 0.060,
    lod: bool = False,
) -> None:
    across, norm, fwd = _orthonormal_frame(forward, palm_normal)
    hand_basis = _basis_axes(across, norm, fwd)
    to_palm = vsub(palm, wrist)
    if vlen(to_palm) < 1.0e-5:
        to_palm = fwd
    axis = vnorm(to_palm)
    seg_hand = 8 if lod else 12
    # Layered leather gauntlet cuff with rolled edge, strap, buckle and brass studs.
    gauntlet_start = vsub(wrist, vmul(axis, gauntlet_len * scale))
    g_pts = [
        (gauntlet_start, 0.050 * scale, 0.047 * scale),
        (vmix(gauntlet_start, wrist, 0.22), 0.052 * scale, 0.048 * scale),
        (vmix(gauntlet_start, wrist, 0.58), 0.047 * scale, 0.044 * scale),
        (wrist, 0.044 * scale, 0.041 * scale),
        (vmix(wrist, palm, 0.52), 0.040 * scale, 0.029 * scale),
    ]
    b.sweep(g_pts, glove, seg_hand, True, True)
    b.sweep(
        [
            (vmix(gauntlet_start, wrist, 0.02), 0.053 * scale, 0.050 * scale),
            (vmix(gauntlet_start, wrist, 0.22), 0.054 * scale, 0.050 * scale),
        ],
        "leather_dark",
        seg_hand,
        True,
        True,
    )
    b.sweep(
        [
            (vmix(gauntlet_start, wrist, 0.42), 0.050 * scale, 0.047 * scale),
            (vmix(gauntlet_start, wrist, 0.56), 0.050 * scale, 0.046 * scale),
        ],
        "leather_dark",
        seg_hand,
        True,
        True,
    )
    if not lod:
        for t in (0.22, 0.36, 0.50):
            p = vmix(gauntlet_start, wrist, t)
            for k in (-1.0, 1.0):
                q = vadd(p, vadd(vmul(across, 0.048 * scale * k), vmul(norm, 0.012 * scale)))
                _rivet(b, q, 0.0042 * scale, "brass", False)
    buckle_c = vadd(vmix(gauntlet_start, wrist, 0.36), vadd(vmul(across, 0.040 * scale), vmul(norm, 0.024 * scale)))
    b.box(buckle_c, (0.024 * scale, 0.018 * scale, 0.012 * scale), "brass", hand_basis)
    b.box(vadd(buckle_c, vmul(norm, 0.007 * scale)), (0.013 * scale, 0.010 * scale, 0.006 * scale), "leather_dark", hand_basis)
    # Glove palm, heel pads, back-of-hand leather guard and knuckle pads.
    b.ellipsoid(palm, (0.044 * scale, 0.022 * scale, 0.055 * scale), glove, 10 if lod else 14, 5 if lod else 7, hand_basis)
    thenar = vadd(palm, vadd(vmul(across, 0.026 * thumb_sign * scale), vadd(vmul(fwd, 0.010 * scale), vmul(norm, 0.007 * scale))))
    b.ellipsoid(thenar, (0.022 * scale, 0.017 * scale, 0.031 * scale), glove, 8 if lod else 10, 4 if lod else 5, hand_basis)
    hypothenar = vadd(palm, vadd(vmul(across, -0.026 * thumb_sign * scale), vadd(vmul(fwd, -0.006 * scale), vmul(norm, 0.006 * scale))))
    b.ellipsoid(hypothenar, (0.017 * scale, 0.015 * scale, 0.032 * scale), glove, 7 if lod else 9, 4 if lod else 5, hand_basis)
    guard_c = vadd(palm, vadd(vmul(norm, -0.018 * scale), vmul(fwd, -0.003 * scale)))
    if lod:
        b.box(guard_c, (0.062 * scale, 0.012 * scale, 0.060 * scale), "leather_dark", hand_basis)
    else:
        b.box_beveled(guard_c, (0.062 * scale, 0.012 * scale, 0.060 * scale), "leather_dark", 0.005, hand_basis)
        b.box(vadd(palm, vadd(vmul(norm, 0.017 * scale), vmul(fwd, 0.006 * scale))), (0.046 * scale, 0.007 * scale, 0.050 * scale), "leather_dark", hand_basis)
        b.sweep(
            [
                (vadd(palm, vadd(vmul(across, -0.032 * scale), vadd(vmul(norm, 0.020 * scale), vmul(fwd, 0.010 * scale)))), 0.0024 * scale, 0.0020 * scale),
                (vadd(palm, vadd(vmul(across, 0.0), vadd(vmul(norm, 0.022 * scale), vmul(fwd, 0.028 * scale)))), 0.0024 * scale, 0.0020 * scale),
                (vadd(palm, vadd(vmul(across, 0.032 * scale), vadd(vmul(norm, 0.020 * scale), vmul(fwd, 0.010 * scale)))), 0.0024 * scale, 0.0020 * scale),
            ],
            "leather_dark",
            4,
            True,
            True,
        )
    for i in range(4):
        kx = (i - 1.5) * 0.0205 * scale
        kc = vadd(palm, vadd(vmul(across, kx), vadd(vmul(fwd, 0.041 * scale), vmul(norm, -0.010 * scale))))
        b.ellipsoid(kc, (0.012 * scale, 0.010 * scale, 0.014 * scale), "leather_dark", 6 if lod else 8, 3 if lod else 4, hand_basis)
    # Four articulated fingers with knuckle joints, rounded tips and leather fingertip guards.
    finger_lengths = (0.032, 0.026, 0.022)
    finger_scales = (0.92, 1.03, 1.0, 0.86)
    theta0 = curl[0]
    theta1 = curl[0] + curl[1]
    theta2 = curl[0] + curl[1] + curl[2]
    f_seg = 5 if lod else 7
    for i in range(4):
        ax = (i - 1.5) * 0.0205 * scale
        fs = finger_scales[i] * scale
        p0 = vadd(palm, vadd(vmul(across, ax), vadd(vmul(fwd, 0.045 * scale), vmul(norm, 0.002 * scale))))
        d0 = vadd(vmul(fwd, math.cos(theta0)), vmul(norm, math.sin(theta0)))
        d1 = vadd(vmul(fwd, math.cos(theta1)), vmul(norm, math.sin(theta1)))
        d2 = vadd(vmul(fwd, math.cos(theta2)), vmul(norm, math.sin(theta2)))
        p1 = vadd(p0, vmul(d0, finger_lengths[0] * fs))
        p2 = vadd(p1, vmul(d1, finger_lengths[1] * fs))
        p3 = vadd(p2, vmul(d2, finger_lengths[2] * fs))
        b.sweep(
            [
                (p0, 0.0122 * scale, 0.0116 * scale),
                (p1, 0.0118 * scale, 0.0110 * scale),
                (p2, 0.0102 * scale, 0.0096 * scale),
                (p3, 0.0078 * scale, 0.0073 * scale),
            ],
            glove,
            f_seg,
            True,
            True,
        )
        b.ellipsoid(p1, (0.0124 * scale, 0.0120 * scale, 0.0124 * scale), glove, 6 if lod else 8, 3 if lod else 4)
        b.ellipsoid(p2, (0.0108 * scale, 0.0104 * scale, 0.0108 * scale), glove, 6 if lod else 8, 3 if lod else 4)
        b.ellipsoid(p3, (0.0078 * scale, 0.0074 * scale, 0.0078 * scale), glove, 6 if lod else 8, 3 if lod else 4)
        if not lod:
            b.ellipsoid(vadd(p3, vmul(d2, -0.003 * scale)), (0.0068 * scale, 0.0062 * scale, 0.0072 * scale), "leather_dark", 7, 3)
    # Opposing thumb with knuckle joints, thenar guard and reinforced tip.
    t0 = vadd(palm, vadd(vmul(across, 0.036 * thumb_sign * scale), vadd(vmul(fwd, 0.012 * scale), vmul(norm, 0.010 * scale))))
    td0 = vnorm(vadd(vmul(across, 0.72 * thumb_sign), vadd(vmul(fwd, 0.48), vmul(norm, 0.40))))
    t1 = vadd(t0, vmul(td0, 0.026 * scale))
    td1 = vnorm(vadd(vmul(across, 0.22 * thumb_sign), vadd(vmul(fwd, 0.62), vmul(norm, 0.72))))
    t2 = vadd(t1, vmul(td1, 0.022 * scale))
    td2 = vnorm(vadd(vmul(across, -0.12 * thumb_sign), vadd(vmul(fwd, 0.48), vmul(norm, 0.84))))
    t3 = vadd(t2, vmul(td2, 0.018 * scale))
    b.sweep(
        [
            (t0, 0.0132 * scale, 0.0126 * scale),
            (t1, 0.0124 * scale, 0.0118 * scale),
            (t2, 0.0106 * scale, 0.0100 * scale),
            (t3, 0.0080 * scale, 0.0076 * scale),
        ],
        glove,
        5 if lod else 8,
        True,
        True,
    )
    b.ellipsoid(t1, (0.0134 * scale, 0.0128 * scale, 0.0134 * scale), glove, 6 if lod else 8, 3 if lod else 4)
    b.ellipsoid(t2, (0.0112 * scale, 0.0106 * scale, 0.0112 * scale), glove, 6 if lod else 8, 3 if lod else 4)
    b.ellipsoid(t3, (0.0082 * scale, 0.0078 * scale, 0.0082 * scale), glove, 6 if lod else 8, 3 if lod else 4)
    if not lod:
        b.ellipsoid(vadd(t3, vmul(td2, -0.002 * scale)), (0.0068 * scale, 0.0064 * scale, 0.0072 * scale), "leather_dark", 7, 3)
        b.ellipsoid(vadd(t1, vadd(vmul(norm, 0.010 * scale), vmul(across, 0.004 * thumb_sign * scale))), (0.015 * scale, 0.008 * scale, 0.019 * scale), "leather_dark", 7, 3, hand_basis)
    # Stitched glove seam across the back and leather pull tab.
    if not lod:
        seam_a = vadd(palm, vadd(vmul(across, -0.032 * scale), vadd(vmul(norm, -0.024 * scale), vmul(fwd, 0.006 * scale))))
        seam_b = vadd(palm, vadd(vmul(across, 0.032 * scale), vadd(vmul(norm, -0.024 * scale), vmul(fwd, 0.006 * scale))))
        b.sweep([(seam_a, 0.0024 * scale, 0.0024 * scale), (vmix(seam_a, seam_b, 0.5), 0.0024 * scale, 0.0024 * scale), (seam_b, 0.0024 * scale, 0.0024 * scale)], "leather_dark", 4, True, True)
        b.box(vadd(palm, vadd(vmul(fwd, 0.050 * scale), vmul(norm, -0.020 * scale))), (0.018 * scale, 0.007 * scale, 0.012 * scale), uniform_dark, hand_basis)
        b.ellipsoid(vadd(palm, vadd(vmul(across, 0.030 * scale), vmul(norm, 0.026 * scale))), (0.006 * scale, 0.005 * scale, 0.006 * scale), "brass", 6, 3)


def _add_view_arm(b: ObjBuilder, palm: Vec3, side: float) -> None:
    elbow = vadd(palm, (0.22 * side, -0.23, 0.34 if side > 0.0 else 0.27))
    cuff = vmix(palm, elbow, 0.16)
    fore_dir = vnorm(vsub(cuff, elbow))
    # Bunched sleeve from elbow to wrist with layered folds.
    b.sweep(
        [
            (elbow, 0.073, 0.073),
            (vmix(elbow, cuff, 0.18), 0.070, 0.066),
            (vmix(elbow, cuff, 0.36), 0.065, 0.060),
            (vmix(elbow, cuff, 0.56), 0.060, 0.055),
            (vmix(elbow, cuff, 0.74), 0.055, 0.051),
            (vmix(elbow, cuff, 0.90), 0.052, 0.048),
            (cuff, 0.050, 0.047),
        ],
        "sleeve_ally",
        14,
        True,
        True,
    )
    b.ellipsoid(elbow, (0.073, 0.070, 0.075), "sleeve_ally", 11, 6)
    for t, rad in ((0.14, 0.055), (0.28, 0.058), (0.43, 0.061), (0.58, 0.060), (0.72, 0.057), (0.85, 0.053)):
        p = vmix(cuff, elbow, t)
        b.cylinder(vadd(p, vmul(fore_dir, -0.010)), vadd(p, vmul(fore_dir, 0.010)), rad, rad, "sleeve_ally", 13, caps=False)
    for t, mat in ((0.24, "sleeve_ally"), (0.40, "sleeve_ally"), (0.56, "sleeve_ally"), (0.70, "uniform_ally_dark")):
        p = vmix(cuff, elbow, t)
        b.sweep(
            [
                (vadd(p, (0.0, 0.044 - t * 0.020, 0.030)), 0.0055, 0.0045),
                (vadd(p, (0.0, 0.010, 0.046 - t * 0.018)), 0.0058, 0.0046),
                (vadd(p, (0.0, -0.030 + t * 0.010, 0.036)), 0.0055, 0.0045),
            ],
            mat,
            5,
            True,
            True,
        )
    # Cuff bands, leather strap, wrist watch and brass button.
    b.cylinder(vmix(cuff, palm, -0.12), vmix(cuff, palm, 0.06), 0.051, 0.050, "uniform_ally_dark", 14, caps=False)
    b.cylinder(vmix(cuff, palm, 0.00), vmix(cuff, palm, 0.09), 0.053, 0.052, "leather_dark", 14, caps=False)
    b.cylinder(vmix(cuff, palm, 0.06), vmix(cuff, palm, 0.10), 0.050, 0.049, "uniform_ally_dark", 13, caps=False)
    watch_c = vadd(cuff, (0.045 * side, 0.012, -0.004))
    b.cylinder(watch_c, vadd(watch_c, (0.004 * side, 0.0, 0.0)), 0.022, 0.020, "steel_dark", 10)
    b.cylinder(vadd(watch_c, (0.003 * side, 0.0, 0.0)), vadd(watch_c, (0.006 * side, 0.0, 0.0)), 0.017, 0.016, "steel", 10)
    b.box(vadd(watch_c, (0.006 * side, 0.0, 0.0)), (0.003, 0.002, 0.020), "charred")
    b.box(vadd(cuff, (0.034 * side, 0.010, 0.014)), (0.016, 0.024, 0.018), "brass")
    # First-person gloved hand gripping the weapon.
    if side > 0.0:
        forward = vnorm((0.0, 0.08, -0.99))
        palm_normal = vnorm((-0.78, 0.46, 0.42))
        wrist = vadd(palm, (0.015, -0.050, 0.078))
    else:
        forward = vnorm((0.0, 0.06, -0.99))
        palm_normal = vnorm((0.20, 0.95, 0.22))
        wrist = vadd(palm, (-0.060, -0.038, 0.050))
    _add_hand(b, wrist, palm, forward, palm_normal, side, "glove", "uniform_ally_dark", (0.12, 0.66, 1.18), 1.0, 0.075)
    # Shoulder patch near the elbow with stitching.
    b.box(vadd(elbow, (-0.040 * side, 0.055, -0.010)), (0.044, 0.036, 0.016), "cloth_olive", basis_from_euler(0.0, 0.0, 25.0 * side))
    b.box(vadd(elbow, (-0.043 * side, 0.055, -0.020)), (0.030, 0.022, 0.006), "gear_dark", basis_from_euler(0.0, 0.0, 25.0 * side))


def _build_view_model(builder_name: str, gun_fn, right_palm: Vec3, left_palm: Vec3) -> ObjBuilder:
    b = ObjBuilder(builder_name)
    gun_fn(b)
    _add_view_arm(b, right_palm, 1.0)
    _add_view_arm(b, left_palm, -1.0)
    return b


def _head_profile(style: str) -> Tuple[Sequence[Tuple[float, float, float, float, float]], float, float]:
    if style == "ally":
        rx, jaw, chin = 0.086, 0.073, 0.031
        brow, nose = 0.010, 0.018
    elif style == "officer":
        rx, jaw, chin = 0.081, 0.066, 0.026
        brow, nose = 0.012, 0.015
    else:
        rx, jaw, chin = 0.084, 0.070, 0.028
        brow, nose = 0.011, 0.016
    profile = (
        (0.546, chin * 0.86, 0.036, 0.0, 0.030),
        (0.557, jaw * 0.60, 0.058, 0.0, 0.023),
        (0.570, jaw * 0.82, 0.073, 0.0, 0.015),
        (0.586, jaw * 0.94, 0.083, 0.0, 0.009),
        (0.604, rx * 0.955, 0.090, 0.0, 0.005),
        (0.624, rx * 0.975, 0.094, 0.0, 0.002),
        (0.646, rx, 0.097, 0.0, 0.0),
        (0.668, rx + 0.001, 0.099, 0.0, -0.001),
        (0.686, rx + 0.001, 0.100, 0.0, -0.002),
        (0.704, rx, 0.098, 0.0, -0.004),
        (0.720, rx - 0.001, 0.096, 0.0, -0.006),
        (0.736, rx - 0.005, 0.091, 0.0, -0.008),
        (0.752, rx - 0.014, 0.083, 0.0, -0.010),
        (0.766, rx - 0.032, 0.065, 0.0, -0.012),
        (0.777, rx - 0.058, 0.036, 0.0, -0.013),
    )
    return profile, brow, nose


def _add_head(b: ObjBuilder, style: str, lod: bool = False) -> None:
    profile, brow_h, nose_w = _head_profile(style)
    seg = 14 if lod else 20
    # Sculpted neck with sternocleidomastoid, throat and trapezius transitions.
    b.loft(
        [
            ((0.0, 0.420, 0.0), 0.062, 0.064),
            ((0.0, 0.445, -0.002), 0.056, 0.059),
            ((0.0, 0.474, -0.003), 0.051, 0.055),
            ((0.0, 0.505, -0.003), 0.048, 0.052),
            ((0.0, 0.535, -0.001), 0.049, 0.053),
            ((0.0, 0.560, 0.002), 0.052, 0.057),
        ],
        "skin",
        10 if lod else 16,
    )
    if not lod:
        for side in (-1.0, 1.0):
            _fold(
                b,
                [
                    (side * 0.042, 0.545, -0.014),
                    (side * 0.036, 0.510, 0.028),
                    (side * 0.018, 0.472, 0.048),
                    (side * 0.006, 0.446, 0.056),
                ],
                0.0062,
                "skin",
                5,
            )
            b.ellipsoid((side * 0.053, 0.446, -0.004), (0.030, 0.020, 0.033), "skin", 7, 4)
        b.ellipsoid((0.0, 0.503, 0.047), (0.013, 0.017, 0.011), "skin", 7, 4)
        b.ellipsoid((0.0, 0.478, 0.049), (0.009, 0.010, 0.008), "skin_dark", 6, 3)
    else:
        b.ellipsoid((0.0, 0.502, 0.046), (0.014, 0.018, 0.012), "skin", 7, 3)

    # Head mass: cranium, temples, cheek planes, jaw and chin.
    b.loft([((cx, cy, cz), rx, rz) for cy, rx, rz, cx, cz in profile], "skin", seg, True, True, True)
    jaw_rx = profile[3][1]
    chin_rx = profile[0][1]
    if not lod:
        # Chin and jawline refinement.
        b.ellipsoid((0.0, 0.549, 0.074), (chin_rx * 1.25, 0.020, 0.024), "skin", 9, 4)
        for side in (-1.0, 1.0):
            b.ellipsoid((side * jaw_rx * 0.74, 0.580, 0.044), (0.025, 0.032, 0.028), "skin", 8, 4, basis_from_euler(0.0, 0.0, -10.0 * side))
            # Zygomatic cheekbone and subtle hollow under it.
            b.ellipsoid((side * 0.052, 0.648, 0.060), (0.027, 0.017, 0.025), "skin", 8, 4, basis_from_euler(0.0, 0.0, -8.0 * side))
            b.ellipsoid((side * 0.050, 0.606, 0.066), (0.020, 0.024, 0.013), "skin", 7, 4, basis_from_euler(0.0, 0.0, 14.0 * side))
            if style in ("officer", "enemy"):
                b.ellipsoid((side * 0.049, 0.604, 0.068), (0.018, 0.025, 0.010), "skin_dark", 6, 3)
            # Nasolabial fold down from the nose wing.
            _fold(
                b,
                [
                    (side * 0.022, 0.624, 0.107),
                    (side * 0.033, 0.606, 0.094),
                    (side * 0.040, 0.588, 0.080),
                ],
                0.0034,
                "skin_dark",
                4,
            )
            # Ears: helix rim, antihelix ridge, concha bowl, tragus and lobe.
            ear_x = side * 0.087
            b.ellipsoid((ear_x, 0.656, -0.006), (0.013, 0.029, 0.020), "skin", 7, 4, basis_from_euler(0.0, -14.0 * side, 0.0))
            helix: List[Vec3] = []
            for k in range(9):
                ang = -math.pi * 0.62 + k * (math.pi * 1.42 / 8.0)
                helix.append((ear_x + side * (0.0075 + 0.0045 * math.cos(ang)), 0.656 + math.sin(ang) * 0.026, -0.006 + math.cos(ang) * 0.019 - 0.004))
            _fold(b, helix, 0.0042, "skin", 5)
            _fold(
                b,
                [
                    (ear_x + side * 0.010, 0.669, 0.001),
                    (ear_x + side * 0.012, 0.657, -0.011),
                    (ear_x + side * 0.010, 0.641, 0.000),
                ],
                0.0032,
                "skin_dark",
                4,
            )
            b.ellipsoid((ear_x + side * 0.011, 0.654, 0.001), (0.006, 0.015, 0.009), "skin_dark", 6, 3)
            b.ellipsoid((ear_x + side * 0.010, 0.647, 0.011), (0.005, 0.007, 0.005), "skin", 6, 3)
            b.ellipsoid((ear_x + side * 0.006, 0.632, -0.002), (0.008, 0.009, 0.010), "skin", 6, 3)
        # Philtrum and chin crease.
        b.ellipsoid((0.0, 0.611, 0.100), (0.0038, 0.010, 0.004), "skin_dark", 5, 3)
        b.ellipsoid((0.0, 0.568, 0.086), (0.018, 0.005, 0.006), "skin_dark", 6, 3)

    # Brows, sockets, eyeballs with iris/pupil, eyelids and eyelashes.
    for side in (-1.0, 1.0):
        b.ellipsoid((side * 0.032, 0.695, 0.086), (0.034, brow_h + 0.002, 0.017), "skin", 8, 4, basis_from_euler(0.0, 0.0, -8.0 * side))
        brow_pts = [
            (side * 0.012, 0.699, 0.102),
            (side * 0.031, 0.702, 0.100),
            (side * 0.054, 0.696, 0.090),
        ]
        b.sweep([(p, 0.0042, 0.0032) for p in brow_pts], "charred", 5 if lod else 6, True, True)
        b.ellipsoid((side * 0.033, 0.676, 0.087), (0.024, 0.013, 0.011), "skin_dark", 8 if lod else 10, 4)
        b.ellipsoid((side * 0.033, 0.676, 0.094), (0.0138, 0.0098, 0.0100), "cloth_white", 10 if lod else 12, 5)
        b.ellipsoid((side * 0.033, 0.676, 0.1005), (0.0063, 0.0063, 0.0042), "steel_dark", 8 if lod else 9, 4)
        b.ellipsoid((side * 0.033, 0.676, 0.1025), (0.0030, 0.0030, 0.0024), "charred", 6, 3)
        # Upper and lower eyelids wrap the eyeball; upper crease and lash line.
        upper = [
            (side * 0.019, 0.677, 0.095),
            (side * 0.026, 0.6855, 0.098),
            (side * 0.037, 0.6865, 0.097),
            (side * 0.047, 0.679, 0.091),
        ]
        lower = [
            (side * 0.020, 0.676, 0.095),
            (side * 0.027, 0.6675, 0.098),
            (side * 0.038, 0.6670, 0.097),
            (side * 0.047, 0.675, 0.091),
        ]
        b.sweep([(p, 0.0050, 0.0042) for p in upper], "skin", 5 if lod else 6, True, True)
        b.sweep([(p, 0.0042, 0.0036) for p in lower], "skin", 5 if lod else 6, True, True)
        if not lod:
            _fold(
                b,
                [
                    (side * 0.018, 0.688, 0.094),
                    (side * 0.032, 0.6955, 0.095),
                    (side * 0.048, 0.687, 0.089),
                ],
                0.0026,
                "skin_dark",
                4,
            )
            _fold(
                b,
                [
                    (side * 0.021, 0.683, 0.096),
                    (side * 0.030, 0.687, 0.100),
                    (side * 0.039, 0.687, 0.099),
                    (side * 0.045, 0.682, 0.095),
                ],
                0.0018,
                "charred",
                4,
            )
            # Under-eye bag.
            b.ellipsoid((side * 0.033, 0.663, 0.094), (0.014, 0.005, 0.006), "skin", 6, 3)
        # Sideburn and temple hair below the headgear edge.
        b.ellipsoid((side * 0.070, 0.652, -0.014), (0.014, 0.044, 0.030), "charred", 7 if lod else 8, 4)
        if not lod:
            b.ellipsoid((side * 0.062, 0.682, 0.020), (0.012, 0.022, 0.022), "charred", 6, 3)

    # Hair cap at the back/nape (mostly under the helmet/cap).
    b.ellipsoid((0.0, 0.694, -0.044), (0.079, 0.060, 0.060), "charred", 10 if lod else 14, 5 if lod else 7)
    if not lod:
        for side in (-1.0, 1.0):
            b.ellipsoid((side * 0.040, 0.606, -0.072), (0.040, 0.048, 0.027), "charred", 8, 4)
        b.ellipsoid((0.0, 0.604, -0.084), (0.052, 0.036, 0.022), "charred", 9, 4)

    # Nose bridge, dorsum, tip, wings, nostrils and columella.
    b.sweep(
        [
            ((0.0, 0.690, 0.094), nose_w * 0.58, 0.009),
            ((0.0, 0.672, 0.103), nose_w * 0.70, 0.010),
            ((0.0, 0.654, 0.111), nose_w * 0.82, 0.011),
            ((0.0, 0.638, 0.118), nose_w * 0.96, 0.012),
        ],
        "skin",
        8 if lod else 10,
        True,
        True,
    )
    b.ellipsoid((0.0, 0.630, 0.121), (nose_w, 0.0135, nose_w * 1.04), "skin", 8 if lod else 10, 4)
    for side in (-1.0, 1.0):
        b.ellipsoid((side * nose_w * 0.95, 0.627, 0.111), (nose_w * 0.54, 0.010, nose_w * 0.64), "skin", 7 if lod else 8, 4)
        b.ellipsoid((side * nose_w * 0.62, 0.6205, 0.115), (nose_w * 0.29, 0.0038, 0.0052), "skin_dark", 5 if lod else 6, 3)
    b.ellipsoid((0.0, 0.623, 0.115), (0.0045, 0.0065, 0.0055), "skin", 6, 3)

    # Lips: Cupid's bow upper lip, fuller lower lip, mouth line and corners.
    b.ellipsoid((0.0, 0.600, 0.0955), (0.022, 0.0052, 0.009), "skin_dark", 8 if lod else 9, 3)
    for side in (-1.0, 1.0):
        b.ellipsoid((side * 0.014, 0.6005, 0.096), (0.012, 0.0046, 0.008), "skin_dark", 7 if lod else 8, 3)
    b.ellipsoid((0.0, 0.5905, 0.0965), (0.021, 0.0092, 0.0105), "skin", 9 if lod else 11, 4)
    mouth_pts = [
        (-0.026, 0.5965, 0.1015),
        (-0.012, 0.5940, 0.1050),
        (0.0, 0.5935, 0.1060),
        (0.012, 0.5940, 0.1050),
        (0.026, 0.5965, 0.1015),
    ]
    b.sweep([(p, 0.0022, 0.0019) for p in mouth_pts], "skin_dark", 5, True, True)
    for side in (-1.0, 1.0):
        b.ellipsoid((side * 0.027, 0.596, 0.100), (0.004, 0.004, 0.004), "skin_dark", 5, 3)
    if style == "officer":
        for side in (-1.0, 1.0):
            b.ellipsoid((side * 0.016, 0.609, 0.104), (0.017, 0.0050, 0.0065), "charred", 6, 3, basis_from_euler(0.0, 0.0, -12.0 * side))
    elif style == "ally":
        b.ellipsoid((0.0, 0.567, 0.080), (0.027, 0.009, 0.015), "skin_dark", 6, 3)
        for side in (-1.0, 1.0):
            b.ellipsoid((side * 0.038, 0.578, 0.068), (0.018, 0.020, 0.014), "skin_dark", 6, 3)
    else:
        b.ellipsoid((0.0, 0.611, 0.103), (0.018, 0.0030, 0.0045), "skin_dark", 6, 3)
        b.ellipsoid((0.0, 0.568, 0.079), (0.024, 0.009, 0.015), "skin_dark", 6, 3)
        for side in (-1.0, 1.0):
            b.ellipsoid((side * 0.040, 0.580, 0.070), (0.018, 0.022, 0.014), "skin_dark", 6, 3)


def _helmet_net(b: ObjBuilder, base_y: float, radius_x: float, radius_z: float, dome_y: float, mat: str, lod: bool = False) -> None:
    count = 5 if lod else 9
    seg = 3 if lod else 4
    for k in range(count):
        ang = 2.0 * math.pi * k / count
        pts: List[Vec3] = []
        for t in range(6):
            f = t / 5.0
            lat = f * 1.32
            r = math.cos(lat)
            y = base_y + (dome_y - base_y) * math.sin(lat)
            if f == 0.0:
                y = base_y
            rx = radius_x * max(0.12, r)
            rz = radius_z * max(0.12, r)
            pts.append((math.cos(ang) * rx, y, math.sin(ang) * rz))
        b.sweep([(p, 0.0038, 0.0038) for p in pts], mat, seg, True, True)
    ring_lats = (0.26, 0.86) if lod else (0.16, 0.44, 0.72, 0.98)
    for lat in ring_lats:
        y = base_y + (dome_y - base_y) * math.sin(lat)
        rx = radius_x * math.cos(lat) + 0.004
        rz = radius_z * math.cos(lat) + 0.004
        b.loft(
            [((0.0, y - 0.007, 0.0), rx, rz), ((0.0, y + 0.007, 0.0), rx, rz)],
            mat,
            14 if lod else 20,
            True,
            False,
            False,
        )
    if not lod:
        # Knots where the net strands cross the horizontal cords.
        for ring_i, lat in enumerate((0.16, 0.44, 0.72)):
            y = base_y + (dome_y - base_y) * math.sin(lat)
            rx = radius_x * math.cos(lat)
            rz = radius_z * math.cos(lat)
            for k in range(count):
                ang = 2.0 * math.pi * k / count
                r_n = 0.0062 if ring_i == 1 else 0.0048
                b.ellipsoid((math.cos(ang) * rx, y, math.sin(ang) * rz), (r_n, r_n, r_n), mat, 5, 3)


def _add_helmet_ally(b: ObjBuilder, lod: bool = False) -> None:
    # Brodie helmet: shallow sculpted crown, wide downturned brim, rim band, rivets, net/scrim and chinstrap.
    seg = 16 if lod else 24
    crown = (
        (0.727, 0.116, 0.123),
        (0.738, 0.121, 0.128),
        (0.754, 0.120, 0.127),
        (0.772, 0.116, 0.123),
        (0.792, 0.108, 0.114),
        (0.812, 0.097, 0.102),
        (0.830, 0.082, 0.087),
        (0.848, 0.061, 0.065),
        (0.862, 0.036, 0.039),
        (0.870, 0.019, 0.021),
    )
    b.loft([((0.0, y, 0.0), rx, rz) for y, rx, rz in crown], "helmet_ally", seg, True, True, True)
    # Broad brim disc with rolled outer lip and underside shadow.
    b.ellipsoid((0.0, 0.733, 0.0), (0.205, 0.0135, 0.214), "helmet_ally", seg + 2 if not lod else 16, 6 if not lod else 4)
    if not lod:
        b.ellipsoid((0.0, 0.720, 0.0), (0.178, 0.018, 0.187), "helmet_ally", 18, 4, lat_max=0.0)
        for k in range(12):
            ang = 2.0 * math.pi * k / 12.0
            b.ellipsoid((math.cos(ang) * 0.199, 0.736, math.sin(ang) * 0.208), (0.0075, 0.0075, 0.0075), "steel_dark", 5, 3)
    b.loft(
        [
            ((0.0, 0.719, 0.0), 0.193, 0.201),
            ((0.0, 0.724, 0.0), 0.207, 0.216),
            ((0.0, 0.735, 0.0), 0.209, 0.218),
            ((0.0, 0.742, 0.0), 0.199, 0.208),
        ],
        "helmet_rim",
        seg,
        True,
        True,
        True,
    )
    # Cloth helmet band under the net and torn scrim/foliage strips.
    b.loft(
        [((0.0, 0.737, 0.0), 0.123, 0.130), ((0.0, 0.752, 0.0), 0.123, 0.130)],
        "cloth_olive",
        seg,
        True,
        False,
        False,
    )
    _helmet_net(b, 0.742, 0.125, 0.132, 0.869, "gear_dark", lod)
    if not lod:
        for k in range(5):
            ang = 0.6 + k * 1.25
            bx, bz = math.cos(ang) * 0.116, math.sin(ang) * 0.122
            b.box((bx, 0.797, bz), (0.028, 0.050, 0.010), "canvas_dark", basis_from_euler(0.0, math.degrees(ang) + 90.0, 0.0))
            b.box((math.cos(ang + 0.4) * 0.173, 0.735, math.sin(ang + 0.4) * 0.180), (0.028, 0.008, 0.060), "cloth_olive", basis_from_euler(0.0, math.degrees(ang + 0.4) + 90.0, 0.0))
    # Chinstrap, leather chincup and brass adjuster buckles.
    for side in (-1.0, 1.0):
        p0 = (side * 0.114, 0.724, 0.022)
        p1 = (side * 0.100, 0.676, 0.045)
        p2 = (side * 0.072, 0.612, 0.062)
        p3 = (side * 0.044, 0.562, 0.071)
        b.sweep([(p0, 0.0075, 0.0042), (p1, 0.0068, 0.0040), (p2, 0.0062, 0.0036), (p3, 0.0058, 0.0034)], "leather", 6 if lod else 7, True, True)
        b.box((side * 0.095, 0.664, 0.051), (0.020, 0.025, 0.014), "brass", basis_from_euler(0.0, 0.0, 12.0 * side))
    b.ellipsoid((0.0, 0.550, 0.070), (0.034, 0.012, 0.015), "leather_dark", 8 if lod else 10, 4)
    # Crown ventilation/rim lugs and front badge plate.
    b.ellipsoid((0.0, 0.757, 0.128), (0.026, 0.018, 0.017), "helmet_rim", 8, 4)
    b.box((0.0, 0.758, 0.145), (0.014, 0.012, 0.008), "steel_dark")


def _add_helmet_enemy(b: ObjBuilder, lod: bool = False) -> None:
    # Stahlhelm: tall dome, flared neck/ear skirt, rolled rim, visor lip, side lugs, rivets, chinstrap, net and scrim.
    seg = 16 if lod else 24
    shell = (
        (0.695, 0.152, 0.170),
        (0.708, 0.146, 0.162),
        (0.722, 0.139, 0.152),
        (0.740, 0.129, 0.140),
        (0.760, 0.122, 0.132),
        (0.784, 0.118, 0.127),
        (0.808, 0.110, 0.118),
        (0.830, 0.097, 0.104),
        (0.850, 0.076, 0.081),
        (0.866, 0.048, 0.052),
        (0.877, 0.022, 0.024),
    )
    b.loft([((0.0, y, -0.012 + (y - 0.695) * 0.18), rx, rz) for y, rx, rz in shell], "helmet_enemy", seg, True, True, True)
    b.loft(
        [
            ((0.0, 0.690, -0.012), 0.156, 0.176),
            ((0.0, 0.699, -0.011), 0.161, 0.181),
            ((0.0, 0.710, -0.008), 0.155, 0.171),
            ((0.0, 0.717, -0.006), 0.146, 0.160),
        ],
        "helmet_rim",
        seg,
        True,
        True,
        True,
    )
    # Forward visor lip and rolled edge.
    b.ellipsoid((0.0, 0.733, 0.134), (0.120, 0.014, 0.052), "helmet_enemy", seg - 2 if not lod else 14, 5 if not lod else 4)
    b.ellipsoid((0.0, 0.721, 0.148), (0.114, 0.009, 0.036), "helmet_rim", seg - 2 if not lod else 14, 4)
    for side in (-1.0, 1.0):
        b.ellipsoid((side * 0.143, 0.714, -0.020), (0.027, 0.036, 0.062), "helmet_enemy", 9 if lod else 12, 5)
        if not lod:
            b.ellipsoid((side * 0.133, 0.756, 0.006), (0.012, 0.016, 0.012), "steel_dark", 6, 3)
            b.cylinder((side * 0.133, 0.756, 0.006), (side * 0.147, 0.756, 0.006), 0.009, 0.007, "steel", 7)
            for k in range(3):
                ang = -0.55 + k * 0.55
                b.ellipsoid((side * (0.132 + 0.012 * math.cos(ang)), 0.730 + 0.020 * math.sin(ang), 0.050), (0.006, 0.006, 0.006), "steel_dark", 5, 3)
        p0 = (side * 0.132, 0.710, 0.005)
        p1 = (side * 0.112, 0.660, 0.040)
        p2 = (side * 0.082, 0.606, 0.060)
        p3 = (side * 0.045, 0.560, 0.072)
        b.sweep([(p0, 0.0072, 0.0040), (p1, 0.0066, 0.0038), (p2, 0.0060, 0.0036), (p3, 0.0056, 0.0034)], "leather", 6 if lod else 7, True, True)
        b.box((side * 0.100, 0.640, 0.053), (0.020, 0.023, 0.014), "brass", basis_from_euler(0.0, 0.0, 12.0 * side))
    b.ellipsoid((0.0, 0.550, 0.070), (0.034, 0.012, 0.015), "leather_dark", 8 if lod else 10, 4)
    b.loft(
        [((0.0, 0.746, 0.0), 0.128, 0.138), ((0.0, 0.760, 0.0), 0.128, 0.138)],
        "helmet_rim",
        seg,
        True,
        False,
        False,
    )
    _helmet_net(b, 0.768, 0.123, 0.132, 0.876, "gear_dark", lod)
    # Torn foliage netting strips in canvas/cloth tones around the crown and skirt.
    for side in (-1.0, 1.0):
        if lod:
            b.box((side * 0.055, 0.832, 0.064), (0.050, 0.016, 0.012), "canvas_dark", basis_from_euler(0.0, 0.0, -20.0 * side))
        else:
            b.box((side * 0.055, 0.834, 0.066), (0.052, 0.016, 0.012), "canvas_dark", basis_from_euler(0.0, 0.0, -20.0 * side))
            b.box((side * 0.092, 0.790, -0.015), (0.012, 0.040, 0.048), "canvas_dark", basis_from_euler(0.0, 0.0, 10.0 * side))
            b.box((side * 0.075, 0.812, 0.072), (0.040, 0.026, 0.010), "cloth_olive", basis_from_euler(0.0, 0.0, 28.0 * side))
            b.box((side * 0.145, 0.706, -0.018), (0.016, 0.030, 0.050), "canvas_dark", basis_from_euler(0.0, 0.0, 12.0 * side))


def _add_officer_cap(b: ObjBuilder, lod: bool = False) -> None:
    # Peaked officer cap: band, flared crown with front rise, piping, leather visor, cord, buttons, wreath and cockade.
    seg = 16 if lod else 24
    b.loft(
        [
            ((0.0, 0.735, 0.0), 0.090, 0.097),
            ((0.0, 0.752, 0.0), 0.092, 0.099),
            ((0.0, 0.764, 0.0), 0.096, 0.103),
            ((0.0, 0.774, 0.0), 0.102, 0.109),
        ],
        "uniform_enemy_dark",
        seg,
        True,
        True,
        True,
    )
    b.loft(
        [
            ((0.0, 0.768, 0.0), 0.101, 0.108),
            ((0.0, 0.784, 0.002), 0.122, 0.130),
            ((0.0, 0.806, 0.004), 0.139, 0.148),
            ((0.0, 0.828, 0.006), 0.146, 0.155),
            ((0.0, 0.844, 0.006), 0.142, 0.151),
            ((0.0, 0.851, 0.006), 0.128, 0.137),
        ],
        "uniform_officer",
        seg,
        True,
        True,
        True,
    )
    # Top crown dimple/crease and red piping rings.
    b.ellipsoid((0.0, 0.850, 0.006), (0.110, 0.012, 0.118), "uniform_officer", seg - 2 if not lod else 14, 4)
    for y, rx, rz in ((0.766, 0.096, 0.103), (0.775, 0.104, 0.111), (0.847, 0.126, 0.135)):
        b.loft(
            [((0.0, y - 0.0045, 0.0), rx, rz), ((0.0, y + 0.0045, 0.0), rx, rz)],
            "cloth_red",
            seg,
            True,
            False,
            False,
        )
    # Leather visor with rolled edge, underside shadow and stitched band.
    b.ellipsoid((0.0, 0.726, 0.109), (0.113, 0.011, 0.073), "leather_dark", seg, 6, basis_from_euler(-16.0, 0.0, 0.0))
    b.ellipsoid((0.0, 0.733, 0.132), (0.109, 0.006, 0.035), "leather", seg - 2, 4)
    if not lod:
        b.ellipsoid((0.0, 0.721, 0.112), (0.104, 0.006, 0.062), "leather_dark", 16, 3, basis_from_euler(-16.0, 0.0, 0.0))
    # Gold/silver chin cord with braided side runs and side buttons.
    b.sweep(
        [
            ((-0.092, 0.756, 0.070), 0.0050, 0.0050),
            ((-0.062, 0.753, 0.105), 0.0052, 0.0052),
            ((0.0, 0.750, 0.120), 0.0054, 0.0054),
            ((0.062, 0.753, 0.105), 0.0052, 0.0052),
            ((0.092, 0.756, 0.070), 0.0050, 0.0050),
        ],
        "brass",
        7 if not lod else 5,
        True,
        True,
    )
    if not lod:
        b.sweep(
            [
                ((-0.076, 0.764, 0.078), 0.0034, 0.0034),
                ((-0.052, 0.760, 0.107), 0.0034, 0.0034),
                ((0.0, 0.757, 0.123), 0.0034, 0.0034),
                ((0.052, 0.760, 0.107), 0.0034, 0.0034),
                ((0.076, 0.764, 0.078), 0.0034, 0.0034),
            ],
            "brass",
            5,
            True,
            True,
        )
    for side in (-1.0, 1.0):
        b.cylinder((side * 0.090, 0.754, 0.070), (side * 0.104, 0.754, 0.070), 0.013, 0.011, "brass", 9 if not lod else 7)
        if not lod:
            b.cylinder((side * 0.104, 0.754, 0.070), (side * 0.108, 0.754, 0.070), 0.009, 0.007, "brass", 8)
    # Cloth backing, brass wreath/eagle, cockade and top crest.
    b.box((0.0, 0.796, 0.134), (0.060, 0.044, 0.010), "cloth_red", basis_from_euler(-8.0, 0.0, 0.0))
    b.ellipsoid((0.0, 0.798, 0.142), (0.024, 0.025, 0.008), "brass", 10 if not lod else 8, 4, basis_from_euler(-8.0, 0.0, 0.0))
    if not lod:
        for side in (-1.0, 1.0):
            for k in range(4):
                ang = 0.4 + k * 0.32
                b.ellipsoid((side * 0.021 * math.sin(ang), 0.798 + 0.021 * math.cos(ang), 0.146), (0.0055, 0.0040, 0.0040), "brass", 5, 3)
    b.ellipsoid((0.0, 0.798, 0.148), (0.0135, 0.0135, 0.005), "cloth_white", 9, 4)
    b.ellipsoid((0.0, 0.798, 0.152), (0.0062, 0.0062, 0.0032), "charred", 7, 3)
    b.box((0.0, 0.826, 0.136), (0.046, 0.024, 0.008), "brass", basis_from_euler(-26.0, 0.0, 0.0))


def _add_shoulder_tabs(
    b: ObjBuilder, style: str, profile: Sequence[Tuple[float, float, float, float, float]], uniform_dark: str, lod: bool = False
) -> None:
    for side in (-1.0, 1.0):
        x = side * 0.143
        zf = _profile_front(profile, x, 0.402, 0.012)
        zb = _profile_back(profile, x, 0.402, 0.012)
        b.beam((x, 0.405, zf), (x, 0.432, 0.0), 0.043, 0.015, 0.041, 0.015, uniform_dark, (1.0, 0.0, 0.0))
        b.beam((x, 0.432, 0.0), (x, 0.405, zb), 0.041, 0.015, 0.043, 0.015, uniform_dark, (1.0, 0.0, 0.0))
        b.cylinder((x, 0.436, 0.0), (x, 0.444, 0.0), 0.0105, 0.0092, "brass", 8 if not lod else 6)
        if style == "officer":
            b.box((x, 0.408, zf), (0.034, 0.010, 0.010), "cloth_white")
            b.box((x, 0.418, (zf + 0.012) * 0.5), (0.032, 0.010, 0.010), "brass", basis_from_euler(-35.0, 0.0, 0.0))
            if not lod:
                _button(b, x, 0.398, zf + 0.004, 0.0060)
        elif style == "enemy":
            b.box((x, 0.410, zf), (0.032, 0.010, 0.008), "cloth_white")
            b.box((x, 0.420, (zf + 0.010) * 0.5), (0.030, 0.010, 0.008), "gear_dark", basis_from_euler(-35.0, 0.0, 0.0))
            if not lod:
                b.box((x, 0.404, zf + 0.002), (0.014, 0.014, 0.006), "cloth_white", basis_from_euler(0.0, 0.0, 0.0))
        else:
            b.box((x, 0.410, zf), (0.032, 0.010, 0.008), "cloth_olive")
            b.box((x, 0.420, (zf + 0.010) * 0.5), (0.028, 0.010, 0.008), "gear_dark", basis_from_euler(-35.0, 0.0, 0.0))
            if not lod:
                b.box((x, 0.404, zf + 0.002), (0.014, 0.012, 0.006), "cloth_olive")


def _add_tunic_details(
    b: ObjBuilder,
    style: str,
    profile: Sequence[Tuple[float, float, float, float, float]],
    uniform: str,
    uniform_dark: str,
    lod: bool,
) -> None:
    hem_y = profile[0][0]
    front_z = _profile_front(profile, 0.0, hem_y + 0.062, 0.006)
    if lod:
        b.box((0.0, hem_y + 0.060, front_z), (0.118, 0.112, 0.014), uniform)
    else:
        b.box_beveled((0.0, hem_y + 0.060, front_z), (0.120, 0.114, 0.015), uniform, 0.007)
        b.box((0.0, hem_y + 0.136, front_z - 0.002), (0.120, 0.008, 0.010), uniform_dark)
        # Hem crease and vent shadow.
        b.box((0.0, hem_y + 0.008, front_z - 0.002), (0.112, 0.008, 0.008), uniform_dark)
    for side in (-1.0, 1.0):
        b.box((side * 0.070, hem_y + 0.052, _profile_front(profile, side * 0.070, hem_y + 0.052, 0.002)), (0.012, 0.096, 0.010), uniform_dark)
    if style == "officer":
        b.box((0.0, hem_y + 0.070, _profile_back(profile, 0.0, hem_y + 0.070, 0.004)), (0.017, 0.145, 0.012), uniform_dark)
    else:
        b.box((0.0, hem_y + 0.060, _profile_back(profile, 0.0, hem_y + 0.060, 0.004)), (0.012, 0.120, 0.010), uniform_dark)
    # Side seams and pressed/cloth folds around waist, armpits and back.
    side_ys = (-0.150, -0.075, 0.0, 0.070, 0.145, 0.220, 0.300, 0.370) if not lod else (-0.150, 0.040, 0.240, 0.360)
    for side in (-1.0, 1.0):
        seam_pts: List[Vec3] = []
        for y in side_ys:
            cx, cz, rx, _rz = _profile_sample(profile, y)
            seam_pts.append((cx + side * rx * 0.985, y, cz))
        _fold(b, seam_pts, 0.0048, uniform_dark, 5 if not lod else 4)
        folds = (
            (0.060, 0.012, 0.105, 0.005, 0.0060),
            (0.100, 0.045, 0.135, 0.005, 0.0054),
            (0.155, 0.115, 0.160, 0.004, 0.0048),
            (-0.060, -0.110, 0.125, 0.004, 0.0052),
        ) if not lod else ((0.060, 0.012, 0.105, 0.005, 0.0060),)
        for y0, y1, x0, zoff, rad in folds:
            p0 = (side * x0, y0, _profile_front(profile, side * x0, y0, zoff))
            ym = (y0 + y1) * 0.5
            p1 = (side * (x0 - 0.020), ym, _profile_front(profile, side * (x0 - 0.020), ym, zoff + 0.002))
            p2 = (side * (x0 - 0.040), y1, _profile_front(profile, side * (x0 - 0.040), y1, zoff))
            _fold(b, [p0, p1, p2], rad, uniform if (y0 + 0.1) > 0.0 else uniform_dark, 5 if not lod else 4)
        if not lod:
            for y0, x0, rad in ((0.060, 0.095, 0.0052), (-0.070, 0.115, 0.0058), (0.210, 0.125, 0.0048)):
                p0 = (side * x0, y0, _profile_back(profile, side * x0, y0, 0.003))
                p1 = (side * (x0 - 0.015), y0 - 0.045, _profile_back(profile, side * (x0 - 0.015), y0 - 0.045, 0.005))
                p2 = (side * (x0 - 0.030), y0 - 0.080, _profile_back(profile, side * (x0 - 0.030), y0 - 0.080, 0.003))
                _fold(b, [p0, p1, p2], rad, uniform, 5)
    # High collar band, rolled edge, shirt V and folded lapels with collar tabs.
    b.loft(
        [
            ((0.0, 0.436, 0.0), 0.081, 0.084),
            ((0.0, 0.462, 0.0), 0.075, 0.079),
            ((0.0, 0.490, 0.0), 0.072, 0.076),
            ((0.0, 0.504, 0.0), 0.074, 0.078),
        ],
        uniform,
        seg_from_lod(lod),
        True,
        False,
        False,
    )
    b.loft(
        [((0.0, 0.446, 0.0), 0.080, 0.083), ((0.0, 0.500, 0.0), 0.072, 0.076)],
        uniform_dark,
        seg_from_lod(lod),
        True,
        True,
        False,
    )
    v_z = _profile_front(profile, 0.0, 0.405, 0.010)
    b.box((0.0, 0.420, v_z), (0.058, 0.062, 0.012), "gear_dark")
    if style == "officer":
        b.box((0.0, 0.428, v_z + 0.008), (0.042, 0.056, 0.010), "cloth_white")
        b.box((0.0, 0.438, v_z + 0.014), (0.016, 0.038, 0.008), "charred")
        _button(b, 0.0, 0.446, v_z + 0.018, 0.0055)
    else:
        _button(b, 0.0, 0.452, v_z + 0.008, 0.0050)
    for side in (-1.0, 1.0):
        lapel_a = (side * 0.020, 0.498, 0.082)
        lapel_b = (side * 0.052, 0.462, 0.105)
        lapel_c = (side * 0.076, 0.392, _profile_front(profile, side * 0.062, 0.392, 0.012))
        b.beam(lapel_a, lapel_b, 0.027, 0.012, 0.033, 0.012, uniform_dark, (0.0, 0.0, 1.0))
        b.beam(lapel_b, lapel_c, 0.033, 0.012, 0.019, 0.012, uniform_dark, (0.0, 0.0, 1.0))
        if not lod:
            b.beam(vadd(lapel_a, (0.0, 0.0, 0.006)), vadd(lapel_b, (0.0, 0.0, 0.006)), 0.009, 0.006, 0.010, 0.006, uniform, (0.0, 0.0, 1.0))
            b.sweep([(vadd(lapel_b, (0.0, 0.0, 0.009)), 0.0020, 0.0020), (vadd(lapel_c, (0.0, 0.0, 0.009)), 0.0020, 0.0020)], "cloth_white" if style == "officer" else uniform_dark, 4, True, True)
        b.box((side * 0.051, 0.474, 0.093), (0.028, 0.030, 0.010), uniform, basis_from_euler(0.0, 22.0 * side, 0.0))
        if style == "ally":
            b.box((side * 0.053, 0.476, 0.099), (0.016, 0.018, 0.008), "brass", basis_from_euler(0.0, 22.0 * side, 0.0))
        elif style == "enemy":
            b.box((side * 0.053, 0.474, 0.099), (0.018, 0.020, 0.008), "cloth_white", basis_from_euler(0.0, 22.0 * side, 0.0))
            if not lod:
                b.box((side * 0.053, 0.474, 0.104), (0.008, 0.012, 0.004), "cloth_olive", basis_from_euler(0.0, 22.0 * side, 0.0))
        else:
            b.box((side * 0.053, 0.478, 0.099), (0.019, 0.023, 0.008), "cloth_red", basis_from_euler(0.0, 22.0 * side, 0.0))
            if not lod:
                b.box((side * 0.053, 0.478, 0.104), (0.012, 0.015, 0.004), "cloth_white", basis_from_euler(0.0, 22.0 * side, 0.0))
        _button(b, side * 0.052, 0.464, 0.104, 0.0055)
    _add_shoulder_tabs(b, style, profile, uniform_dark, lod)
    # Front placket with raised edge seams, topstitching and buttons.
    placket_ys = (0.405, 0.330, 0.250, 0.165, 0.085, 0.005, -0.075, -0.155) if not lod else (0.405, 0.200, -0.045, -0.150)
    placket_pts = [(0.0, y, _profile_front(profile, 0.0, y, 0.0065)) for y in placket_ys]
    for i in range(len(placket_pts) - 1):
        p0, p1 = placket_pts[i], placket_pts[i + 1]
        b.beam(p0, p1, 0.036, 0.011, 0.036, 0.011, uniform_dark, (1.0, 0.0, 0.0))
        if not lod:
            b.beam(vadd(p0, (0.0, 0.0, 0.006)), vadd(p1, (0.0, 0.0, 0.006)), 0.024, 0.007, 0.024, 0.007, uniform, (1.0, 0.0, 0.0))
            for k in (-1.0, 1.0):
                _fold(b, [vadd(p0, (k * 0.016, 0.0, 0.004)), vadd(vmix(p0, p1, 0.5), (k * 0.016, 0.0, 0.004)), vadd(p1, (k * 0.016, 0.0, 0.004))], 0.0022, uniform_dark, 4)
    button_ys = (0.382, 0.332, 0.282, 0.228, 0.172, 0.116, 0.060, 0.004) if not lod else (0.360, 0.220, 0.060)
    for i, y in enumerate(button_ys):
        _button(b, 0.0, y, _profile_front(profile, 0.0, y, 0.014), 0.0090, detail=(not lod and i in (0, 2, 4)))
    # Chest and hip pockets with bellows pleat, scalloped flap, button and stitching.
    for side in (-1.0, 1.0):
        for y_c, w, h in ((0.292, 0.108, 0.108), (-0.048, 0.118, 0.112)):
            cx = side * (0.112 if y_c > 0.0 else 0.122)
            z_c = _profile_front(profile, cx, y_c, 0.006)
            yaw = -14.0 * side
            with b.placed((cx, y_c, z_c), yaw):
                if lod:
                    b.box((0.0, 0.0, 0.0), (w, h, 0.022), uniform)
                    b.box((0.0, h * 0.45, 0.003), (w + 0.008, 0.006, 0.010), uniform_dark)
                else:
                    b.box_beveled((0.0, 0.0, 0.0), (w, h, 0.023), uniform, 0.006)
                    b.box((0.0, 0.0, 0.011), (w * 0.86, 0.005, 0.006), uniform_dark)
                    b.box((0.0, 0.0, 0.012), (0.007, h * 0.82, 0.006), uniform)
                    b.box((0.0, h * 0.45, 0.003), (w + 0.008, 0.006, 0.010), uniform_dark)
                    for sx in (-1.0, 1.0):
                        _fold(b, [(sx * w * 0.48, h * 0.46, 0.010), (sx * w * 0.46, 0.0, 0.012), (sx * w * 0.48, -h * 0.46, 0.010)], 0.0022, uniform_dark, 4)
            flap_y = y_c + h * 0.35
            flap_z = _profile_front(profile, cx, flap_y, 0.017)
            with b.placed((cx, flap_y, flap_z), yaw):
                if lod:
                    b.box((0.0, 0.0, 0.0), (w + 0.010, 0.040, 0.018), uniform)
                else:
                    b.box_beveled((0.0, 0.0, 0.0), (w + 0.011, 0.042, 0.019), uniform, 0.006)
                    b.ellipsoid((0.0, -0.020, 0.002), (w * 0.50, 0.007, 0.010), uniform, 8, 3)
                    b.box((0.0, -0.019, 0.009), (w + 0.006, 0.005, 0.006), uniform_dark)
                    b.box((0.0, 0.008, 0.011), (w * 0.72, 0.004, 0.004), uniform_dark)
                _button(b, 0.0, -0.008, 0.017, 0.0075, detail=not lod)
    # Officer greatcoat double-breasted front overlap, seam and button rows.
    if style == "officer":
        edge_pts = [(0.055, y, _profile_front(profile, 0.055, y, 0.014)) for y in (0.392, 0.300, 0.200, 0.100, 0.0, -0.100, -0.200, -0.225)]
        for i in range(len(edge_pts) - 1):
            b.beam(edge_pts[i], edge_pts[i + 1], 0.012, 0.010, 0.012, 0.010, uniform_dark, (1.0, 0.0, 0.0))
        for y in (0.300, 0.160, 0.020, -0.120, -0.200):
            _button(b, 0.082, y, _profile_front(profile, 0.082, y, 0.017), 0.0085, detail=not lod)
            _button(b, 0.028, y, _profile_front(profile, 0.028, y, 0.017), 0.0085)
    # Belt, keepers, frame buckle with prong and belt holes.
    belt_y = 0.018
    belt_seg = seg_from_lod(lod)
    b.loft(
        [
            ((0.0, belt_y - 0.032, 0.0), 0.178, 0.129),
            ((0.0, belt_y - 0.023, 0.0), 0.183, 0.134),
            ((0.0, belt_y + 0.022, 0.0), 0.183, 0.134),
            ((0.0, belt_y + 0.032, 0.0), 0.178, 0.129),
        ],
        "leather_dark",
        belt_seg,
        True,
        False,
        False,
    )
    bz = _profile_front(profile, 0.0, belt_y, 0.018)
    _buckle(b, (0.0, belt_y, bz), 0.078, 0.054, 0.020, "brass", "leather_dark")
    if not lod:
        for xk in (0.055, 0.105, 0.155):
            for side in (-1.0, 1.0):
                kz = _profile_front(profile, side * xk, belt_y, 0.014)
                b.box((side * xk, belt_y, kz), (0.023, 0.064, 0.017), "leather")
                if xk < 0.12:
                    _rivet(b, (side * xk, belt_y, kz + 0.011), 0.0042, "brass")
        for side in (-1.0, 1.0):
            for k in range(3):
                hz = _profile_front(profile, side * 0.045, belt_y, 0.013)
                b.box((side * (0.036 + k * 0.012), belt_y, hz), (0.004, 0.004, 0.004), "leather_dark")
    # Belt pouches and ammo pouches with flaps/buckles.
    pouch_mats = ("gear", "leather") if style != "officer" else ("leather_dark", "leather")
    pouch_count = 3 if style == "enemy" else (2 if style != "officer" else 1)
    for side in (-1.0, 1.0):
        for i in range(pouch_count):
            ang = math.radians(90.0 - side * (26.0 + i * 36.0))
            px = math.cos(ang) * 0.184
            pz = math.sin(ang) * 0.136 + 0.010
            nx = math.cos(ang) / 0.184
            nz = math.sin(ang) / 0.136
            yaw = _ellipse_yaw(nx, nz)
            _pouch(b, (px, belt_y - 0.010, pz), yaw, pouch_mats[0], pouch_mats[1], 0.062 if style != "enemy" else 0.056, 0.086, 0.046, lod)
    # Y-straps / suspenders with leather adjusters, buckles and back cross strap.
    for side in (-1.0, 1.0):
        strap_pts = [
            (side * 0.095, 0.048, _profile_front(profile, side * 0.095, 0.048, 0.016)),
            (side * 0.104, 0.120, _profile_front(profile, side * 0.104, 0.120, 0.017)),
            (side * 0.112, 0.195, _profile_front(profile, side * 0.112, 0.195, 0.017)),
            (side * 0.110, 0.280, _profile_front(profile, side * 0.110, 0.280, 0.017)),
            (side * 0.108, 0.368, _profile_front(profile, side * 0.108, 0.368, 0.017)),
            (side * 0.104, 0.420, 0.030),
            (side * 0.108, 0.390, _profile_back(profile, side * 0.108, 0.390, 0.017)),
            (side * 0.110, 0.280, _profile_back(profile, side * 0.110, 0.280, 0.017)),
            (side * 0.110, 0.210, _profile_back(profile, side * 0.110, 0.210, 0.017)),
            (side * 0.100, 0.080, _profile_back(profile, side * 0.100, 0.080, 0.017)),
        ]
        _strap(b, strap_pts, 0.034, 0.013, "gear", 5 if lod else 6)
        if not lod:
            for k in (-0.012, 0.012):
                inner = [(p[0] + k, p[1], p[2] + 0.008) for p in strap_pts]
                _fold(b, inner, 0.0018, "gear_dark", 4)
        chest_y = 0.245
        chest_z = _profile_front(profile, side * 0.108, chest_y, 0.026)
        b.box((side * 0.108, chest_y, chest_z), (0.044, 0.030, 0.014), "leather", basis_from_euler(0.0, 0.0, -8.0 * side))
        _buckle(b, (side * 0.108, chest_y, chest_z + 0.010), 0.036, 0.026, 0.012, "brass", "leather_dark")
        if not lod:
            for yb in (0.130, 0.340):
                zb = _profile_front(profile, side * 0.110, yb, 0.025)
                b.box((side * 0.110, yb, zb), (0.044, 0.020, 0.012), "leather", basis_from_euler(0.0, 0.0, -4.0 * side))
                _rivet(b, (side * 0.110, yb, zb + 0.009), 0.0040, "brass")
    if not lod:
        back_y = 0.205
        cross_pts = [
            (-0.112, back_y, _profile_back(profile, -0.112, back_y, 0.020)),
            (-0.030, back_y + 0.024, _profile_back(profile, -0.030, back_y + 0.024, 0.025)),
            (0.030, back_y + 0.024, _profile_back(profile, 0.030, back_y + 0.024, 0.025)),
            (0.112, back_y, _profile_back(profile, 0.112, back_y, 0.020)),
        ]
        _strap(b, cross_pts, 0.030, 0.012, "gear", 5)
        b.box((0.0, back_y + 0.024, _profile_back(profile, 0.0, back_y + 0.024, 0.030)), (0.034, 0.034, 0.012), "leather")
        _rivet(b, (0.0, back_y + 0.024, _profile_back(profile, 0.0, back_y + 0.024, 0.040)), 0.0065, "brass")


def seg_from_lod(lod: bool) -> int:
    return 12 if lod else 22


def _add_soldier_body(b: ObjBuilder, uniform: str, uniform_dark: str, headgear: str, lod: bool = False) -> None:
    if headgear == "helmet_ally":
        style = "ally"
    elif headgear == "cap":
        style = "officer"
    else:
        style = "enemy"
    # Tunic / greatcoat body profile (cy, rx, rz, cx, cz).
    if style == "officer":
        profile_rows = (
            (-0.244, 0.216, 0.155, 0.0, 0.002),
            (-0.222, 0.213, 0.153, 0.0, 0.002),
            (-0.160, 0.205, 0.148, 0.0, 0.001),
            (-0.100, 0.194, 0.140, 0.0, 0.0),
            (-0.045, 0.180, 0.129, 0.0, 0.0),
            (-0.015, 0.174, 0.124, 0.0, 0.0),
            (0.020, 0.174, 0.123, 0.0, 0.0),
            (0.060, 0.180, 0.128, 0.0, 0.0),
            (0.100, 0.185, 0.133, 0.0, 0.0),
            (0.140, 0.193, 0.140, 0.0, 0.0),
            (0.175, 0.201, 0.145, 0.0, 0.0),
            (0.215, 0.209, 0.150, 0.0, 0.0),
            (0.260, 0.215, 0.152, 0.0, 0.0),
            (0.305, 0.220, 0.153, 0.0, 0.0),
            (0.345, 0.223, 0.150, 0.0, 0.0),
            (0.382, 0.226, 0.146, 0.0, 0.0),
            (0.408, 0.218, 0.137, 0.0, 0.0),
            (0.430, 0.195, 0.122, 0.0, 0.0),
            (0.446, 0.164, 0.105, 0.0, 0.0),
            (0.456, 0.132, 0.090, 0.0, 0.0),
        )
    else:
        profile_rows = (
            (-0.198, 0.205, 0.146, 0.0, 0.002),
            (-0.180, 0.203, 0.145, 0.0, 0.002),
            (-0.130, 0.197, 0.141, 0.0, 0.001),
            (-0.095, 0.191, 0.137, 0.0, 0.0),
            (-0.060, 0.184, 0.132, 0.0, 0.0),
            (-0.025, 0.175, 0.125, 0.0, 0.0),
            (0.010, 0.169, 0.121, 0.0, 0.0),
            (0.040, 0.171, 0.122, 0.0, 0.0),
            (0.075, 0.178, 0.128, 0.0, 0.0),
            (0.115, 0.187, 0.135, 0.0, 0.0),
            (0.155, 0.195, 0.141, 0.0, 0.0),
            (0.195, 0.204, 0.146, 0.0, 0.0),
            (0.235, 0.212, 0.151, 0.0, 0.0),
            (0.275, 0.218, 0.153, 0.0, 0.0),
            (0.310, 0.222, 0.152, 0.0, 0.0),
            (0.345, 0.225, 0.149, 0.0, 0.0),
            (0.380, 0.225, 0.145, 0.0, 0.0),
            (0.405, 0.216, 0.136, 0.0, 0.0),
            (0.428, 0.193, 0.121, 0.0, 0.0),
            (0.445, 0.160, 0.104, 0.0, 0.0),
            (0.455, 0.128, 0.088, 0.0, 0.0),
        )
    profile = profile_rows
    body_seg = 14 if lod else 24
    b.loft([((cx, cy, cz), rx, rz) for cy, rx, rz, cx, cz in profile], uniform, body_seg, True, True, True)
    _add_tunic_details(b, style, profile, uniform, uniform_dark, lod)
    # Gear and webbing: allied/enemy packs, bedrolls, tools and officer field kit.
    if style == "ally":
        pack_w, pack_h, pack_d = 0.300, 0.310, 0.145
        pack_y, pack_z = 0.255, -0.205
        b.box_beveled((0.0, pack_y, pack_z), (pack_w, pack_h, pack_d), "canvas_dark", 0.024 if not lod else 0.016)
        b.box_beveled((0.0, pack_y + 0.116, pack_z - 0.004), (pack_w + 0.014, 0.095, pack_d + 0.012), "canvas", 0.016 if not lod else 0.010)
        if lod:
            b.box((0.0, pack_y - 0.060, pack_z - 0.082), (0.220, 0.150, 0.060), "canvas")
        else:
            b.box_beveled((0.0, pack_y - 0.060, pack_z - 0.082), (0.220, 0.150, 0.060), "canvas", 0.014)
            b.box((0.0, pack_y - 0.060, pack_z - 0.114), (0.190, 0.012, 0.010), "gear_dark")
            b.box((0.0, pack_y + 0.070, pack_z - 0.076), (0.200, 0.010, 0.010), "gear_dark")
            for sx in (-0.070, 0.070):
                _button(b, sx, pack_y + 0.086, pack_z - 0.068, 0.0070)
        for side in (-1.0, 1.0):
            b.box((side * 0.118, pack_y, pack_z - 0.082), (0.032, 0.260, 0.020), "leather")
            if not lod:
                _buckle(b, (side * 0.118, pack_y + 0.070, pack_z - 0.095), 0.038, 0.032, 0.014, "brass", "leather_dark")
                b.box((side * 0.118, pack_y - 0.128, pack_z - 0.090), (0.040, 0.030, 0.014), "steel_dark")
            b.box((side * 0.160, pack_y - 0.010, pack_z - 0.014), (0.030, 0.175, 0.112), "gear")
            if not lod:
                b.box((side * 0.176, pack_y - 0.010, pack_z - 0.014), (0.006, 0.120, 0.090), "gear_dark")
        roll_seg = 10 if lod else 16
        b.cylinder((-0.188, 0.430, -0.205), (0.188, 0.430, -0.205), 0.056, 0.056, "canvas", roll_seg)
        if not lod:
            b.cylinder((-0.166, 0.430, -0.205), (0.166, 0.430, -0.205), 0.0575, 0.0575, "canvas_dark", 14, caps=False)
            for k in range(5):
                ang = 2.0 * math.pi * k / 5.0
                _fold(b, [(-0.165, 0.430 + math.sin(ang) * 0.056, -0.205 + math.cos(ang) * 0.056), (0.0, 0.430 + math.sin(ang + 0.2) * 0.058, -0.205 + math.cos(ang + 0.2) * 0.058), (0.165, 0.430 + math.sin(ang) * 0.056, -0.205 + math.cos(ang) * 0.056)], 0.0042, "canvas_dark", 4)
        for side in (-1.0, 1.0):
            b.cylinder((side * 0.170, 0.430, -0.205), (side * 0.198, 0.430, -0.205), 0.061, 0.061, "leather", roll_seg)
            if not lod:
                b.cylinder((side * 0.148, 0.430, -0.205), (side * 0.162, 0.430, -0.205), 0.059, 0.059, "leather_dark", 12, caps=False)
                _rivet(b, (side * 0.184, 0.446, -0.190), 0.0055, "brass", False)
        # Mess tin with lid and wire handle.
        b.ellipsoid((-0.080, 0.475, -0.182), (0.060, 0.044, 0.045), "steel", 8 if lod else 12, 4 if lod else 6)
        b.box((-0.080, 0.475, -0.150), (0.090, 0.060, 0.015), "steel_dark")
        if not lod:
            _fold(b, [(-0.128, 0.486, -0.198), (-0.080, 0.518, -0.190), (-0.032, 0.486, -0.198)], 0.0040, "steel_dark", 5)
        # Gas mask bag, canteen, entrenching tool, bayonet and Mills grenades.
        if lod:
            b.box((-0.125, -0.045, 0.120), (0.095, 0.132, 0.062), "canvas_dark")
            b.box((-0.125, 0.015, 0.154), (0.100, 0.036, 0.014), "canvas")
        else:
            b.box_beveled((-0.125, -0.045, 0.120), (0.095, 0.132, 0.062), "canvas_dark", 0.012)
            b.box((-0.125, 0.015, 0.154), (0.100, 0.036, 0.014), "canvas")
            _buckle(b, (-0.125, 0.015, 0.160), 0.040, 0.028, 0.012, "brass", "canvas_dark")
            b.sweep([((-0.172, 0.042, 0.118), 0.007, 0.004), ((-0.125, 0.046, 0.156), 0.007, 0.004), ((-0.078, 0.042, 0.118), 0.007, 0.004)], "leather", 5, True, True)
            _fold(b, [(-0.165, -0.098, 0.122), (-0.125, -0.110, 0.152), (-0.085, -0.098, 0.122)], 0.0042, "gear_dark", 3 + 2)
        b.ellipsoid((-0.212, -0.025, -0.030), (0.054, 0.088, 0.050), "gear", 8 if lod else 10, 4 if lod else 5)
        b.cylinder((-0.212, 0.058, -0.030), (-0.212, 0.104, -0.030), 0.025, 0.021, "steel_dark", 8 if lod else 9)
        b.cylinder((-0.212, 0.090, -0.030), (-0.212, 0.102, -0.030), 0.029, 0.029, "steel", 8 if lod else 9)
        if not lod:
            b.sweep([((-0.212, 0.072, -0.030), 0.007, 0.004), ((-0.246, 0.010, -0.030), 0.007, 0.004), ((-0.212, -0.050, -0.030), 0.007, 0.004)], "canvas_dark", 5, True, True)
        b.beam((0.165, -0.160, -0.112), (0.252, 0.070, -0.126), 0.028, 0.042, 0.028, 0.042, "wood")
        b.box((0.262, 0.092, -0.130), (0.092, 0.112, 0.045), "steel_dark")
        b.box((0.180, -0.082, -0.112), (0.046, 0.044, 0.030), "steel")
        b.box((0.275, 0.032, -0.124), (0.040, 0.070, 0.025), "wood_dark")
        b.beam((-0.160, -0.175, -0.048), (-0.140, 0.125, -0.120), 0.040, 0.022, 0.034, 0.020, "wood_dark")
        b.box((-0.186, 0.146, -0.122), (0.095, 0.072, 0.030), "steel_dark")
        if not lod:
            for side in (-1.0, 1.0):
                b.box((0.165 + side * 0.026, -0.150, -0.112), (0.012, 0.070, 0.030), "leather_dark")
        for side in (-1.0, 1.0):
            gx = side * 0.105
            gz = _profile_front(profile, gx, 0.045, 0.045)
            b.ellipsoid((gx, 0.060, gz), (0.031, 0.039, 0.030), "gear_dark", 7 if lod else 9, 4)
            b.cylinder((gx, 0.094, gz), (gx, 0.106, gz), 0.016, 0.014, "steel", 7)
            if not lod:
                b.box((gx, 0.031, gz + 0.018), (0.034, 0.010, 0.012), "brass")
                _fold(b, [(gx - 0.030, 0.060, gz + 0.010), (gx - 0.012, 0.060, gz + 0.030), (gx + 0.012, 0.060, gz + 0.030), (gx + 0.030, 0.060, gz + 0.010)], 0.0034, "gear_dark", 4)
                b.sweep([((gx + 0.014, 0.098, gz), 0.004, 0.004), ((gx + 0.024, 0.082, gz), 0.004, 0.004), ((gx + 0.018, 0.070, gz), 0.004, 0.004)], "steel", 4, True, True)
        # Chest bandolier with cartridge loops, buckle and stitching.
        band_pts = [
            (0.158, 0.400, 0.104),
            (0.095, 0.330, _profile_front(profile, 0.095, 0.330, 0.024)),
            (0.010, 0.255, _profile_front(profile, 0.010, 0.255, 0.024)),
            (-0.075, 0.180, _profile_front(profile, -0.075, 0.180, 0.023)),
            (-0.155, 0.112, _profile_front(profile, -0.155, 0.112, 0.018)),
        ]
        _strap(b, band_pts, 0.038, 0.016, "canvas_dark", 6)
        if not lod:
            _strap(b, [(p[0], p[1], p[2] + 0.008) for p in band_pts], 0.020, 0.010, "leather", 5)
            for i in range(7):
                t = 0.12 + i * 0.125
                p = vadd(band_pts[0], vmul(vsub(band_pts[4], band_pts[0]), t))
                pz = _profile_front(profile, p[0], p[1], 0.032)
                b.cylinder((p[0] - 0.010, p[1] + 0.006, pz), (p[0] + 0.010, p[1] + 0.006, pz), 0.0115, 0.0115, "brass", 7)
            _buckle(b, (0.054, 0.296, _profile_front(profile, 0.054, 0.296, 0.040)), 0.036, 0.030, 0.012, "brass", "leather_dark")
        b.box((-0.160, 0.360, _profile_front(profile, -0.160, 0.360, 0.020)), (0.054, 0.022, 0.012), "gear_dark")
        b.box((-0.160, 0.360, _profile_front(profile, -0.160, 0.360, 0.026)), (0.040, 0.012, 0.008), "cloth_olive")
        if not lod:
            for k in range(3):
                b.box((-0.160 + (k - 1) * 0.012, 0.372, _profile_front(profile, -0.160 + (k - 1) * 0.012, 0.372, 0.021)), (0.008, 0.014, 0.006), "cloth_olive", basis_from_euler(0.0, 0.0, 20.0 * (k - 1)))
            for side in (-1.0, 1.0):
                b.sweep([((-0.246, 0.012, -0.070), 0.008, 0.008), ((-0.266, 0.060, -0.090), 0.008, 0.008), ((-0.246, 0.100, -0.070), 0.008, 0.008)], "leather_dark", 5, True, True)
    elif style == "enemy":
        pack_w, pack_h, pack_d = 0.275, 0.270, 0.125
        pack_y, pack_z = 0.255, -0.195
        b.box_beveled((0.0, pack_y, pack_z), (pack_w, pack_h, pack_d), "canvas_dark", 0.020 if not lod else 0.012)
        b.box_beveled((0.0, pack_y + 0.100, pack_z - 0.004), (pack_w + 0.012, 0.085, pack_d + 0.010), "canvas", 0.014 if not lod else 0.008)
        if not lod:
            b.box((0.0, pack_y - 0.010, pack_z - 0.068), (0.190, 0.012, 0.010), "gear_dark")
            for sx in (-0.065, 0.065):
                _button(b, sx, pack_y + 0.074, pack_z - 0.062, 0.0070)
        for side in (-1.0, 1.0):
            b.box((side * 0.104, pack_y, pack_z - 0.072), (0.030, 0.235, 0.018), "leather")
            if not lod:
                _buckle(b, (side * 0.104, pack_y + 0.060, pack_z - 0.084), 0.038, 0.032, 0.014, "brass", "leather_dark")
            b.box((side * 0.148, pack_y, pack_z - 0.010), (0.030, 0.155, 0.100), "gear")
            if not lod:
                b.box((side * 0.164, pack_y, pack_z - 0.010), (0.006, 0.112, 0.080), "gear_dark")
        # Torn blanket roll, mess tin, gas mask canister and bread bag.
        b.cylinder((-0.172, 0.412, -0.200), (0.150, 0.412, -0.200), 0.060, 0.058, "canvas", 10 if lod else 16)
        if not lod:
            for k in range(4):
                ang = 2.0 * math.pi * k / 4.0
                _fold(b, [(-0.160, 0.412 + math.sin(ang) * 0.060, -0.200 + math.cos(ang) * 0.060), (0.0, 0.412 + math.sin(ang + 0.25) * 0.062, -0.200 + math.cos(ang + 0.25) * 0.062), (0.142, 0.412 + math.sin(ang) * 0.059, -0.200 + math.cos(ang) * 0.059)], 0.0044, "canvas_dark", 4)
        for side in (-1.0, 1.0):
            b.cylinder((side * 0.150, 0.412, -0.200), (side * 0.180, 0.412, -0.200), 0.065, 0.065, "leather", 9 if lod else 14)
            if not lod:
                b.cylinder((side * 0.132, 0.412, -0.200), (side * 0.146, 0.412, -0.200), 0.063, 0.063, "leather_dark", 12, caps=False)
        b.box((0.020, 0.435, -0.205), (0.095, 0.050, 0.050), "charred", basis_from_euler(0.0, 12.0, 6.0))
        b.ellipsoid((0.070, 0.475, -0.180), (0.056, 0.042, 0.044), "steel", 8 if lod else 11, 4 if lod else 5)
        b.box((0.070, 0.475, -0.150), (0.086, 0.058, 0.015), "steel_dark")
        b.cylinder((-0.218, -0.070, -0.100), (-0.210, 0.095, -0.130), 0.052, 0.052, "steel_dark", 9 if lod else 14)
        b.ellipsoid((-0.210, 0.108, -0.132), (0.045, 0.030, 0.045), "steel_dark", 8 if lod else 10, 4)
        b.box((-0.214, 0.025, -0.070), (0.028, 0.150, 0.020), "leather")
        if not lod:
            b.sweep([((-0.214, 0.118, -0.132), 0.006, 0.004), ((-0.214, 0.160, -0.120), 0.006, 0.004), ((-0.214, 0.190, -0.080), 0.006, 0.004), ((-0.214, 0.196, -0.040), 0.006, 0.004)], "canvas_dark", 5, True, True)
            _buckle(b, (-0.245, 0.030, -0.110), 0.034, 0.028, 0.012, "brass", "leather_dark")
        # Canteen, bread bag, entrenching tool, bayonet and stick grenades.
        b.ellipsoid((-0.212, -0.020, -0.018), (0.052, 0.088, 0.050), "gear", 8 if lod else 10, 4 if lod else 5)
        b.cylinder((-0.212, 0.062, -0.018), (-0.212, 0.106, -0.018), 0.025, 0.020, "steel_dark", 8)
        b.cylinder((-0.212, 0.092, -0.018), (-0.212, 0.104, -0.018), 0.028, 0.028, "steel", 8)
        if not lod:
            b.sweep([((-0.212, 0.074, -0.018), 0.006, 0.004), ((-0.244, 0.010, -0.018), 0.006, 0.004), ((-0.212, -0.050, -0.018), 0.006, 0.004)], "canvas_dark", 5, True, True)
        if lod:
            b.box((0.215, -0.005, 0.010), (0.060, 0.130, 0.120), "gear")
            b.box((0.220, 0.058, 0.010), (0.068, 0.038, 0.128), "canvas_dark")
        else:
            b.box_beveled((0.215, -0.005, 0.010), (0.060, 0.130, 0.120), "gear", 0.014)
            b.box((0.220, 0.058, 0.010), (0.068, 0.038, 0.128), "canvas_dark")
            _buckle(b, (0.222, 0.070, 0.074), 0.032, 0.026, 0.012, "brass", "leather_dark")
            b.box((0.188, -0.005, 0.010), (0.014, 0.100, 0.090), "canvas_dark")
        b.beam((0.155, -0.155, -0.104), (0.258, 0.072, -0.122), 0.030, 0.044, 0.030, 0.044, "wood")
        b.box((0.268, 0.094, -0.126), (0.092, 0.110, 0.045), "steel_dark")
        b.box((0.174, -0.084, -0.108), (0.048, 0.046, 0.030), "steel")
        b.box((0.280, 0.030, -0.124), (0.040, 0.070, 0.025), "wood_dark")
        b.beam((-0.162, -0.170, -0.058), (-0.150, 0.130, -0.122), 0.038, 0.020, 0.034, 0.020, "wood_dark")
        b.box((-0.194, 0.146, -0.122), (0.098, 0.070, 0.030), "steel_dark")
        if not lod:
            b.box((-0.194, 0.146, -0.140), (0.070, 0.040, 0.012), "leather_dark")
            for side in (-1.0, 1.0):
                b.sweep([((-0.160 + side * 0.006, 0.020, -0.116), 0.006, 0.004), ((-0.152 + side * 0.006, 0.090, -0.122), 0.006, 0.004), ((-0.154 + side * 0.006, 0.150, -0.126), 0.006, 0.004)], "leather_dark", 5, True, True)
        for side in (-1.0, 1.0):
            if lod and side > 0.0:
                continue
            gx = side * 0.112
            gz = _profile_front(profile, gx, 0.035, 0.044)
            b.cylinder((gx, 0.015, gz), (gx, 0.112, gz + 0.008), 0.013, 0.013, "wood", 7)
            b.cylinder((gx, 0.110, gz + 0.008), (gx, 0.162, gz + 0.011), 0.029, 0.025, "steel_dark", 8)
            if not lod:
                b.ellipsoid((gx, 0.114, gz + 0.008), (0.030, 0.014, 0.030), "steel", 8, 4)
                b.cylinder((gx, 0.010, gz), (gx, 0.018, gz), 0.016, 0.014, "steel", 7)
        # Chest Y-strap webbing, collar litzen and rank chevrons.
        band_pts = [
            (0.155, 0.392, 0.104),
            (0.090, 0.320, _profile_front(profile, 0.090, 0.320, 0.024)),
            (0.010, 0.250, _profile_front(profile, 0.010, 0.250, 0.024)),
            (-0.075, 0.180, _profile_front(profile, -0.075, 0.180, 0.023)),
            (-0.155, 0.112, _profile_front(profile, -0.155, 0.112, 0.018)),
        ]
        _strap(b, band_pts, 0.036, 0.014, "gear", 6)
        if not lod:
            for k in (-0.012, 0.012):
                _fold(b, [(p[0] + k, p[1], p[2] + 0.008) for p in band_pts], 0.0018, "gear_dark", 4)
            _buckle(b, (0.050, 0.290, _profile_front(profile, 0.050, 0.290, 0.040)), 0.036, 0.030, 0.012, "brass", "leather_dark")
        for i in range(4 if not lod else 2):
            t = 0.18 + i * 0.18
            p = vmix(band_pts[0], band_pts[-1], t)
            pz = _profile_front(profile, p[0], p[1], 0.030)
            b.box((p[0], p[1], pz), (0.040, 0.050, 0.022), "gear_dark", basis_from_euler(0.0, 0.0, 28.0))
            b.box((p[0], p[1] + 0.008, pz + 0.012), (0.026, 0.012, 0.008), "brass")
        b.box((0.150, 0.348, _profile_front(profile, 0.150, 0.348, 0.016)), (0.048, 0.018, 0.010), "cloth_white")
        b.box((0.150, 0.332, _profile_front(profile, 0.150, 0.332, 0.016)), (0.034, 0.028, 0.010), "charred")
        if not lod:
            b.box((0.176, 0.380, _profile_front(profile, 0.176, 0.380, 0.016)), (0.028, 0.055, 0.012), "gear_dark")
            b.box((0.176, 0.380, _profile_front(profile, 0.176, 0.380, 0.022)), (0.018, 0.040, 0.008), "cloth_olive")
    else:
        # Officer field kit: map case, rolled documents, binoculars, holster and canteen.
        if lod:
            b.box((0.0, 0.240, -0.205), (0.250, 0.220, 0.105), "leather")
            b.box((0.0, 0.325, -0.208), (0.260, 0.078, 0.112), "leather_dark")
        else:
            b.box_beveled((0.0, 0.240, -0.205), (0.250, 0.220, 0.105), "leather", 0.020)
            b.box_beveled((0.0, 0.325, -0.208), (0.260, 0.078, 0.112), "leather_dark", 0.012)
            b.box((0.0, 0.240, -0.148), (0.210, 0.012, 0.010), "leather_dark")
            b.box((0.0, 0.300, -0.146), (0.232, 0.010, 0.010), "leather_dark")
        for side in (-1.0, 1.0):
            if not lod:
                b.box((side * 0.090, 0.270, -0.266), (0.030, 0.160, 0.014), "leather_dark")
                _buckle(b, (side * 0.090, 0.300, -0.276), 0.042, 0.032, 0.012, "brass", "leather_dark")
                for yb in (0.180, 0.230, 0.280):
                    _rivet(b, (side * 0.120 if side > 0 else side * 0.120, yb, -0.254), 0.0042, "brass")
            b.box((side * 0.128, 0.240, -0.185), (0.026, 0.155, 0.086), "gear")
        b.cylinder((-0.140, 0.392, -0.190), (0.140, 0.392, -0.190), 0.045, 0.045, "wood", 10 if lod else 14)
        b.cylinder((-0.145, 0.392, -0.190), (-0.162, 0.392, -0.190), 0.050, 0.050, "leather", 10 if lod else 14)
        b.cylinder((0.145, 0.392, -0.190), (0.162, 0.392, -0.190), 0.050, 0.050, "leather", 10 if lod else 14)
        b.box((0.020, 0.392, -0.190), (0.018, 0.096, 0.096), "leather_dark")
        if not lod:
            for side in (-1.0, 1.0):
                _rivet(b, (side * 0.155, 0.392, -0.174), 0.0055, "brass", False)
        # Binoculars on chest strap and map case strap.
        b.beam((0.100, 0.390, 0.115), (-0.080, 0.285, _profile_front(profile, -0.080, 0.285, 0.020)), 0.026, 0.012, 0.026, 0.012, "leather", (0.0, 0.0, 1.0))
        for side in (-1.0, 1.0):
            bc = (side * 0.036, 0.278, _profile_front(profile, side * 0.036, 0.278, 0.034))
            b.cylinder(bc, (side * 0.036, 0.306, bc[2]), 0.024, 0.020, "steel_dark", 8 if lod else 10)
            if not lod:
                b.cylinder((side * 0.036, 0.283, bc[2]), (side * 0.036, 0.303, bc[2]), 0.023, 0.023, "brass", 8, caps=False)
                b.cylinder((side * 0.036, 0.266, bc[2]), (side * 0.036, 0.271, bc[2]), 0.026, 0.026, "steel_dark", 8)
        b.box((0.0, 0.290, _profile_front(profile, 0.0, 0.278, 0.030)), (0.040, 0.026, 0.030), "steel_dark")
        if not lod:
            _buckle(b, (0.0, 0.260, _profile_front(profile, 0.0, 0.260, 0.034)), 0.036, 0.028, 0.010, "brass", "leather_dark")
        # Canteen, map tube, holster, Sam Browne belt, cross strap and marker flags.
        b.ellipsoid((-0.215, -0.020, -0.020), (0.053, 0.088, 0.050), "gear", 8 if lod else 10, 4 if lod else 5)
        b.cylinder((-0.215, 0.062, -0.020), (-0.215, 0.106, -0.020), 0.025, 0.020, "steel_dark", 8)
        b.cylinder((0.185, -0.060, -0.075), (0.205, 0.205, -0.105), 0.034, 0.034, "wood", 9 if lod else 13)
        b.cylinder((0.205, 0.205, -0.105), (0.208, 0.232, -0.108), 0.038, 0.038, "leather", 9 if lod else 13)
        b.box((0.188, -0.060, -0.020), (0.062, 0.105, 0.045), "leather_dark", basis_from_euler(0.0, 0.0, 8.0))
        b.box((0.188, -0.025, 0.006), (0.044, 0.030, 0.018), "brass")
        if not lod:
            b.box((0.188, 0.000, 0.016), (0.030, 0.014, 0.008), "leather")
            _rivet(b, (0.210, -0.075, 0.000), 0.0055, "brass", False)
            _strap(b, [(0.158, 0.390, 0.068), (0.110, 0.300, _profile_front(profile, 0.110, 0.300, 0.024)), (0.040, 0.200, _profile_front(profile, 0.040, 0.200, 0.024)), (-0.050, 0.100, _profile_front(profile, -0.050, 0.100, 0.022)), (-0.145, 0.000, _profile_front(profile, -0.145, 0.000, 0.020))], 0.040, 0.013, "leather", 6)
            _buckle(b, (0.060, 0.232, _profile_front(profile, 0.060, 0.232, 0.036)), 0.042, 0.034, 0.012, "brass", "leather")
            _buckle(b, (0.183, -0.050, 0.036), 0.050, 0.040, 0.014, "brass", "leather_dark")
            b.box((0.183, 0.030, 0.024), (0.060, 0.070, 0.030), "leather", basis_from_euler(0.0, 0.0, 6.0))
        b.box((0.158, 0.380, 0.066), (0.062, 0.085, 0.040), "leather", basis_from_euler(0.0, 0.0, -8.0))
        if not lod:
            for k in range(3):
                _fold(
                    b,
                    [
                        (0.138 + k * 0.018, 0.060, _profile_front(profile, 0.138 + k * 0.018, 0.060, 0.022)),
                        (0.150 + k * 0.018, 0.110, 0.150),
                        (0.142 + k * 0.018, 0.160, 0.148),
                    ],
                    0.0045,
                    "cloth_red" if k == 0 else "cloth_white",
                    4,
                )
    # Head and headgear.
    _add_head(b, style, lod)
    if headgear == "helmet_ally":
        _add_helmet_ally(b, lod)
    elif headgear == "helmet_enemy":
        _add_helmet_enemy(b, lod)
    else:
        _add_officer_cap(b, lod)


def _add_boot_foot(b: ObjBuilder, sole_mat: str, boot_mat: str, lod: bool = False) -> None:
    # Welted boot: layered sole with heel block, tread lugs, toe cap, vamp, tongue, laces, eyelets and ankle strap.
    seg = 12 if lod else 18
    b.loft(
        [
            ((0.0, -0.806, 0.052), 0.066, 0.142),
            ((0.0, -0.814, 0.052), 0.064, 0.138),
            ((0.0, -0.822, 0.052), 0.060, 0.132),
        ],
        sole_mat,
        seg,
        True,
        True,
        True,
    )
    # Welt strip and stitched edge around the sole.
    b.loft(
        [
            ((0.0, -0.792, 0.052), 0.068, 0.144),
            ((0.0, -0.787, 0.052), 0.0695, 0.1455),
            ((0.0, -0.782, 0.052), 0.068, 0.144),
        ],
        "leather",
        seg,
        True,
        True,
        True,
    )
    b.box_beveled((0.0, -0.808, -0.052), (0.114, 0.030, 0.078), sole_mat, 0.008 if not lod else 0.004)
    if not lod:
        for i in range(4):
            z = 0.090 + i * 0.030
            for side in (-1.0, 1.0):
                b.box((side * 0.025, -0.830, z), (0.032, 0.010, 0.018), "charred")
        for i in range(2):
            z = -0.074 + i * 0.032
            for side in (-1.0, 1.0):
                b.box((side * 0.027, -0.830, z), (0.034, 0.010, 0.018), "charred")
        for k in range(12):
            ang = 2.0 * math.pi * k / 12.0
            b.ellipsoid((math.cos(ang) * 0.068, -0.790, 0.052 + math.sin(ang) * 0.144), (0.0050, 0.0030, 0.0050), "canvas_dark", 5, 3)
    # Foot volume, toe cap, heel counter, quarter panels and instep.
    b.ellipsoid((0.0, -0.752, 0.038), (0.060, 0.054, 0.110), boot_mat, 10 if lod else 14, 5 if lod else 7)
    b.ellipsoid((0.0, -0.770, 0.116), (0.061, 0.047, 0.071), boot_mat, 10 if lod else 14, 5 if lod else 7)
    if not lod:
        b.ellipsoid((0.0, -0.774, 0.158), (0.056, 0.036, 0.041), "leather_dark", 11, 5)
        b.sweep([((-0.056, -0.756, 0.124), 0.0030, 0.0030), ((0.0, -0.730, 0.150), 0.0032, 0.0032), ((0.056, -0.756, 0.124), 0.0030, 0.0030)], "leather_dark", 5, True, True)
        for side in (-1.0, 1.0):
            _fold(b, [(side * 0.060, -0.778, 0.080), (side * 0.060, -0.748, 0.070), (side * 0.056, -0.716, 0.030)], 0.0028, "leather_dark", 4)
    b.ellipsoid((0.0, -0.758, -0.052), (0.058, 0.058, 0.050), "leather_dark", 9 if lod else 12, 4 if lod else 6)
    b.ellipsoid((0.0, -0.740, 0.010), (0.059, 0.044, 0.072), boot_mat, 9 if lod else 12, 4 if lod else 6)
    # Tongue, laces, brass eyelets and stitching.
    b.beam((0.0, -0.700, 0.062), (0.0, -0.766, 0.106), 0.052, 0.014, 0.060, 0.014, "leather_dark", (1.0, 0.0, 0.0))
    lace_rows = 2 if lod else 6
    for i in range(lace_rows):
        t = i / (lace_rows - 1.0)
        y = -0.702 - t * 0.060
        z = 0.078 + t * 0.056
        b.beam((-0.032, y + 0.006, z), (0.032, y - 0.004, z + 0.013), 0.0072, 0.0052, 0.0072, 0.0052, "canvas_dark")
        b.beam((0.032, y + 0.006, z), (-0.032, y - 0.004, z + 0.013), 0.0072, 0.0052, 0.0072, 0.0052, "canvas_dark")
        for side in (-1.0, 1.0):
            b.ellipsoid((side * 0.035, y, z + 0.004), (0.0085, 0.0085, 0.0065), "brass", 5 if lod else 6, 3)
    if not lod:
        b.sweep([((-0.042, -0.718, 0.034), 0.0030, 0.0030), ((0.0, -0.758, 0.110), 0.0034, 0.0034), ((0.042, -0.718, 0.034), 0.0030, 0.0030)], "leather_dark", 5, True, True)
        b.sweep([((-0.014, -0.694, 0.084), 0.0026, 0.0026), ((-0.026, -0.706, 0.094), 0.0024, 0.0024), ((-0.040, -0.712, 0.090), 0.0020, 0.0020)], "canvas_dark", 4, True, True)
        b.sweep([((0.014, -0.694, 0.084), 0.0026, 0.0026), ((0.028, -0.706, 0.094), 0.0024, 0.0024), ((0.042, -0.712, 0.090), 0.0020, 0.0020)], "canvas_dark", 4, True, True)
    # Ankle strap around the boot with brass buckle.
    b.loft(
        [((0.0, -0.690, 0.002), 0.061, 0.066), ((0.0, -0.682, 0.002), 0.063, 0.068), ((0.0, -0.670, 0.002), 0.062, 0.067)],
        "leather_dark",
        11 if lod else 14,
        True,
        False,
        False,
    )
    b.box((0.040, -0.678, 0.050), (0.026, 0.028, 0.014), "brass", basis_from_euler(0.0, 20.0, 0.0))
    b.box((0.044, -0.678, 0.058), (0.012, 0.014, 0.006), "leather_dark", basis_from_euler(0.0, 20.0, 0.0))


def _add_puttees(b: ObjBuilder, uniform: str, uniform_dark: str, lod: bool = False) -> None:
    seg = 12 if lod else 18
    b.loft(
        [
            ((0.0, -0.452, 0.006), 0.068, 0.073),
            ((0.0, -0.490, 0.005), 0.070, 0.075),
            ((0.0, -0.530, 0.002), 0.066, 0.071),
            ((0.0, -0.580, -0.001), 0.060, 0.066),
            ((0.0, -0.625, -0.004), 0.055, 0.060),
            ((0.0, -0.662, -0.006), 0.050, 0.055),
            ((0.0, -0.694, -0.006), 0.048, 0.052),
        ],
        uniform_dark,
        seg,
        True,
        True,
        True,
    )
    # Spiral wrap ridges from knee to ankle with overlapping binding cords.
    turns = 2.35
    steps = 16 if lod else 30
    for phase, mat, turns_p, y0, y1 in ((0.0, uniform, turns, -0.462, -0.675), (0.5, uniform_dark, turns - 0.35, -0.484, -0.676)):
        pts: List[Vec3] = []
        for i in range(steps + 1):
            t = i / steps
            y = y0 + (y1 - y0) * t
            ang = math.pi * 1.1 + t * turns_p * 2.0 * math.pi + phase
            cx, cz = 0.0, 0.006 - t * 0.012
            rx, rz = 0.0715 - t * 0.0235, 0.0775 - t * 0.0255
            pts.append((cx + math.cos(ang) * rx, y, cz + math.sin(ang) * rz))
        b.sweep([(p, 0.0068, 0.0040) for p in pts], mat, 4, True, True)
    if not lod:
        for t in (0.20, 0.50, 0.78):
            y = -0.462 + (-0.675 + 0.462) * t
            rx, rz = 0.072 - t * 0.024, 0.078 - t * 0.026
            b.loft([((0.0, y - 0.005, 0.006 - t * 0.012), rx, rz), ((0.0, y + 0.005, 0.006 - t * 0.012), rx, rz)], "canvas_dark", 14, True, False, False)
    for y, rx, rz in ((-0.458, 0.071, 0.076), (-0.686, 0.051, 0.055)):
        b.loft([((0.0, y - 0.010, 0.0), rx, rz), ((0.0, y + 0.010, 0.0), rx, rz)], "canvas_dark", 11 if lod else 15, True, False, False)
    b.box((0.046, -0.468, 0.046), (0.025, 0.031, 0.019), "leather_dark", basis_from_euler(0.0, 35.0, 0.0))
    b.box((0.050, -0.468, 0.058), (0.019, 0.019, 0.010), "brass", basis_from_euler(0.0, 35.0, 0.0))
    if not lod:
        b.box((0.050, -0.468, 0.064), (0.010, 0.010, 0.006), "leather_dark", basis_from_euler(0.0, 35.0, 0.0))
        # Canvas gaiter tie and repair patch on the inner calf.
        b.box((-0.042, -0.690, 0.038), (0.032, 0.038, 0.020), "canvas_dark", basis_from_euler(0.0, -22.0, 0.0))


def _add_jackboot(b: ObjBuilder, lod: bool = False) -> None:
    # Tall leather marschstiefel: shaft, rolled top cuff, trouser blousing, straps, front seam and creases.
    seg = 12 if lod else 18
    shaft = (
        (-0.400, 0.075, 0.082),
        (-0.430, 0.071, 0.079),
        (-0.462, 0.068, 0.076),
        (-0.505, 0.064, 0.071),
        (-0.555, 0.060, 0.066),
        (-0.605, 0.056, 0.062),
        (-0.655, 0.053, 0.058),
        (-0.700, 0.052, 0.056),
        (-0.742, 0.054, 0.058),
    )
    b.loft([((0.0, y, 0.006 - (y + 0.400) * -0.015), rx, rz) for y, rx, rz in shaft], "leather", seg, True, True, True)
    b.loft(
        [((0.0, -0.420, 0.009), 0.079, 0.086), ((0.0, -0.402, 0.009), 0.082, 0.089), ((0.0, -0.392, 0.009), 0.078, 0.084)],
        "leather_dark",
        11 if lod else 15,
        True,
        False,
        False,
    )
    if not lod:
        for y, rx, rz in ((-0.445, 0.072, 0.079), (-0.488, 0.066, 0.073), (-0.545, 0.061, 0.067), (-0.598, 0.057, 0.063), (-0.642, 0.054, 0.060), (-0.686, 0.052, 0.057)):
            b.loft([((0.0, y - 0.007, 0.004), rx, rz), ((0.0, y + 0.007, 0.004), rx, rz)], "leather_dark", 15, True, False, False)
    # Top strap/buckle, ankle strap, front seam and leather creases across the shaft.
    b.box((0.046, -0.448, 0.047), (0.024, 0.030, 0.018), "leather_dark", basis_from_euler(0.0, 35.0, 0.0))
    b.box((0.050, -0.448, 0.058), (0.018, 0.018, 0.010), "brass", basis_from_euler(0.0, 35.0, 0.0))
    b.box((0.0, -0.690, 0.049), (0.030, 0.120, 0.016), "leather_dark")
    b.sweep([((0.0, -0.410, 0.087), 0.0032, 0.0032), ((0.0, -0.500, 0.078), 0.0032, 0.0032), ((0.0, -0.590, 0.069), 0.0032, 0.0032), ((0.0, -0.700, 0.058), 0.0030, 0.0030)], "leather_dark", 5, True, True)
    if not lod:
        for side in (-1.0, 1.0):
            for y, rad in ((-0.492, 0.0062), (-0.570, 0.0054), (-0.598, 0.0048), (-0.630, 0.0044)):
                b.sweep(
                    [
                        ((side * 0.062, y + 0.014, 0.020), rad, rad),
                        ((side * 0.048, y - 0.003, 0.052), rad, rad),
                        ((side * 0.022, y - 0.014, 0.071), rad * 0.85, rad * 0.85),
                    ],
                    "leather",
                    5,
                    True,
                    True,
                )
            _fold(b, [(side * 0.064, -0.430, 0.050), (side * 0.059, -0.560, 0.036), (side * 0.052, -0.680, 0.030)], 0.0026, "leather_dark", 4)
            _rivet(b, (side * 0.068, -0.420, 0.030), 0.0048, "brass", False)
            if side > 0:
                _buckle(b, (side * 0.072, -0.440, 0.040), 0.030, 0.030, 0.012, "brass", "leather_dark")


def _build_leg(b: ObjBuilder, uniform: str, uniform_dark: str, lod: bool = False) -> None:
    style = "ally" if uniform == "uniform_ally" else "enemy"
    # Trousers thigh, knee, calf and bloused hem with more sculpted rings.
    if style == "ally":
        rings = (
            (0.002, 0.094, 0.103, 0.0, 0.0),
            (-0.035, 0.096, 0.105, 0.0, 0.0),
            (-0.075, 0.095, 0.104, 0.0, 0.001),
            (-0.115, 0.093, 0.102, 0.0, 0.002),
            (-0.155, 0.091, 0.099, 0.0, 0.004),
            (-0.200, 0.087, 0.094, 0.0, 0.006),
            (-0.245, 0.083, 0.089, 0.0, 0.008),
            (-0.290, 0.078, 0.084, 0.0, 0.010),
            (-0.335, 0.074, 0.080, 0.0, 0.011),
            (-0.375, 0.071, 0.076, 0.0, 0.012),
            (-0.410, 0.069, 0.074, 0.0, 0.012),
            (-0.445, 0.066, 0.071, 0.0, 0.010),
            (-0.470, 0.061, 0.066, 0.0, 0.009),
            (-0.482, 0.056, 0.060, 0.0, 0.008),
        )
    else:
        rings = (
            (0.002, 0.096, 0.104, 0.0, 0.0),
            (-0.035, 0.097, 0.106, 0.0, 0.0),
            (-0.075, 0.096, 0.104, 0.0, 0.001),
            (-0.115, 0.093, 0.102, 0.0, 0.002),
            (-0.155, 0.090, 0.098, 0.0, 0.004),
            (-0.200, 0.086, 0.094, 0.0, 0.006),
            (-0.245, 0.084, 0.091, 0.0, 0.007),
            (-0.290, 0.080, 0.087, 0.0, 0.008),
            (-0.330, 0.078, 0.084, 0.0, 0.009),
            (-0.365, 0.080, 0.086, 0.0, 0.010),
            (-0.392, 0.082, 0.088, 0.0, 0.010),
            (-0.415, 0.080, 0.086, 0.0, 0.010),
            (-0.435, 0.074, 0.080, 0.0, 0.010),
            (-0.450, 0.066, 0.072, 0.0, 0.010),
        )
    prof: List[Tuple[float, float, float, float, float]] = list(rings)
    b.loft([((cx, cy, cz), rx, rz) for cy, rx, rz, cx, cz in prof], uniform, 14 if lod else 20, True, True, True)
    # Knee reinforcement patch and sculpted cloth folds.
    b.ellipsoid((0.0, -0.392, 0.071), (0.062, 0.075, 0.033), uniform_dark, 9 if lod else 12, 4 if lod else 6)
    if not lod:
        for y, rx, rz in ((-0.388, 0.061, 0.034), (-0.354, 0.058, 0.031), (-0.426, 0.057, 0.030)):
            b.loft([((0.0, y - 0.008, 0.104), rx, rz), ((0.0, y + 0.008, 0.104), rx, rz)], uniform, 12, True, False, False)
    for side in (-1.0, 1.0):
        folds = (
            (-0.080, -0.140, 0.0062, uniform),
            (-0.150, -0.210, 0.0056, uniform),
            (-0.235, -0.280, 0.0052, uniform),
            (-0.300, -0.350, 0.0054, uniform),
            (-0.360, -0.405, 0.0048, uniform_dark),
            (-0.430, -0.465, 0.0044, uniform),
        ) if not lod else ((-0.080, -0.135, 0.0058, uniform), (-0.300, -0.345, 0.0050, uniform), (-0.430, -0.465, 0.0044, uniform))
        for y0, y1, rad, mat in folds:
            p0 = (side * 0.042, y0, 0.085)
            p1 = (side * 0.027, (y0 + y1) * 0.5, 0.092)
            p2 = (side * 0.008, y1, 0.089)
            _fold(b, [p0, p1, p2], rad, mat, 4 if lod else 5)
        # Side seam and cargo/hip pocket with flap, pleat and button.
        seam_ys = (-0.030, -0.100, -0.180, -0.260, -0.340, -0.420, -0.460) if not lod else (-0.030, -0.240, -0.430)
        seam_pts: List[Vec3] = []
        for y in seam_ys:
            cx, cz, rx, rz = _profile_sample(prof, y)
            seam_pts.append((side * rx * 0.965, y, cz + 0.006))
        _fold(b, seam_pts, 0.0044, uniform_dark, 4 if lod else 5)
        if lod:
            b.box((side * 0.084, -0.150, 0.034), (0.028, 0.124, 0.098), uniform)
            b.box((side * 0.096, -0.096, 0.036), (0.014, 0.036, 0.102), uniform_dark, basis_from_euler(0.0, 0.0, -6.0 * side))
        else:
            b.box_beveled((side * 0.084, -0.150, 0.034), (0.028, 0.124, 0.098), uniform, 0.010)
            b.box((side * 0.099, -0.150, 0.034), (0.010, 0.088, 0.080), uniform_dark)
            b.box((side * 0.096, -0.096, 0.036), (0.014, 0.036, 0.102), uniform_dark, basis_from_euler(0.0, 0.0, -6.0 * side))
            b.box((side * 0.100, -0.180, 0.084), (0.008, 0.070, 0.008), uniform_dark)
            b.box((side * 0.101, -0.212, 0.050), (0.014, 0.012, 0.060), leather_stitch_mat())
            _fold(b, [(side * 0.090, -0.092, 0.038), (side * 0.084, -0.150, 0.090), (side * 0.090, -0.208, 0.038)], 0.0024, uniform_dark, 4)
        _button(b, side * 0.100, -0.090, 0.088, 0.0060, detail=not lod)
        # Back-of-knee creases and seat/hem folds.
        if not lod:
            for y0, y1 in ((-0.340, -0.300), (-0.375, -0.410), (-0.285, -0.250)):
                p0 = (-0.050, y0, -0.078)
                p1 = (0.0, (y0 + y1) * 0.5, -0.087)
                p2 = (0.050, y1, -0.078)
                _fold(b, [p0, p1, p2], 0.0052, uniform_dark if y0 < -0.35 else uniform, 5)
    if style == "ally":
        _add_puttees(b, uniform, uniform_dark, lod)
        _add_boot_foot(b, "leather_dark", "leather", lod)
        if not lod:
            # Canvas gaiter tie, ankle wrap and puttee tape end.
            b.box((-0.042, -0.690, 0.038), (0.032, 0.038, 0.020), "canvas_dark", basis_from_euler(0.0, -22.0, 0.0))
            _fold(b, [(0.048, -0.640, 0.040), (0.062, -0.655, 0.030), (0.050, -0.676, 0.024)], 0.0040, "canvas_dark", 4)
    else:
        _add_jackboot(b, lod)
        _add_boot_foot(b, "leather_dark", "leather", lod)
    # Hip strap, brass buckle and small torn cloth tie high on the thigh.
    b.loft(
        [((0.0, -0.100, 0.002), 0.094, 0.102), ((0.0, -0.092, 0.002), 0.096, 0.104), ((0.0, -0.084, 0.002), 0.095, 0.103)],
        "gear_dark",
        12 if lod else 16,
        True,
        False,
        False,
    )
    b.box((0.062, -0.092, 0.090), (0.032, 0.036, 0.018), "brass")
    if not lod:
        b.box((0.064, -0.092, 0.100), (0.014, 0.018, 0.008), "gear_dark")
        b.box((-0.030, -0.220, 0.086), (0.038, 0.050, 0.012), "charred", basis_from_euler(0.0, 0.0, 16.0))
        _fold(b, [(0.0, -0.010, 0.098), (0.008, -0.045, 0.102), (0.0, -0.080, 0.098)], 0.0034, uniform_dark, 4)


def leather_stitch_mat() -> str:
    return "leather_dark"


def _build_arm(b: ObjBuilder, side: float, sleeve: str, uniform_dark: str, glove: str, lod: bool = False) -> None:
    style = "ally" if sleeve == "sleeve_ally" else "enemy"
    if side > 0.0:
        elbow = (0.050, -0.280, 0.100)
        wrist = (-0.130, -0.180, 0.180)
        hand = (-0.150, -0.150, 0.210)
    else:
        elbow = (0.040, -0.260, 0.240)
        wrist = (0.280, -0.160, 0.440)
        hand = (0.360, -0.150, 0.480)
    origin = (0.0, 0.0, 0.0)
    arm_seg = 12 if lod else 18
    # Deltoid shoulder cap with epaulette seam and brass button.
    b.ellipsoid((0.004 * side, -0.012, 0.0), (0.084, 0.088, 0.086), sleeve, 12 if lod else 16, 6 if lod else 9)
    b.box((0.010 * side, 0.064, 0.004), (0.090, 0.023, 0.114), uniform_dark)
    b.cylinder((0.022 * side, 0.076, 0.008), (0.022 * side, 0.083, 0.008), 0.010, 0.009, "brass", 7 if lod else 8)
    if not lod:
        _fold(b, [(0.010 * side, 0.074, 0.050), (0.080 * side, 0.040, 0.030), (0.086 * side, -0.010, 0.020)], 0.0044, uniform_dark, 5)
        _fold(b, [(-0.040 * side, 0.050, 0.030), (-0.076 * side, 0.010, 0.012), (-0.080 * side, -0.040, 0.000)], 0.0040, uniform_dark, 5)
    # Sculpted upper arm: deltoid/biceps/triceps masses tapering to the elbow.
    upper_dir = vnorm(vsub(elbow, origin))
    upper_pts = [
        (vmix(origin, elbow, 0.10), 0.080, 0.078),
        (vmix(origin, elbow, 0.24), 0.077, 0.074),
        (vmix(origin, elbow, 0.40), 0.071, 0.068),
        (vmix(origin, elbow, 0.56), 0.065, 0.062),
        (vmix(origin, elbow, 0.72), 0.059, 0.057),
        (vmix(origin, elbow, 0.86), 0.056, 0.055),
        (vmix(origin, elbow, 0.96), 0.055, 0.054),
    ]
    b.sweep(upper_pts, sleeve, arm_seg, True, True)
    b.ellipsoid(elbow, (0.058, 0.059, 0.059), sleeve, 9 if lod else 13, 5 if lod else 7)
    # Biceps/triceps bulge and sleeve folds around the upper arm.
    b.ellipsoid(vmix(origin, elbow, 0.42), (0.070, 0.052, 0.064), sleeve, 8 if lod else 11, 4 if lod else 6, basis_from_euler(0.0, 0.0, 10.0 * side))
    upper_folds = ((0.22, 0.070, sleeve), (0.34, 0.067, sleeve), (0.48, 0.063, sleeve), (0.62, 0.059, sleeve), (0.76, 0.056, uniform_dark)) if not lod else ((0.24, 0.070, sleeve), (0.58, 0.059, sleeve), (0.78, 0.056, uniform_dark))
    for t, rad, mat in upper_folds:
        p = vmix(origin, elbow, t)
        b.cylinder(vadd(p, vmul(upper_dir, -0.012)), vadd(p, vmul(upper_dir, 0.012)), rad, rad, mat, 9 if lod else 12, caps=False)
    if not lod:
        for t in (0.30, 0.46, 0.62, 0.74):
            p = vmix(origin, elbow, t)
            lat = vnorm(vcross(upper_dir, (0.0, 0.0, 1.0)))
            q0 = vadd(p, vadd(vmul(lat, 0.036 * side), (0.0, 0.0, 0.046)))
            q1 = vadd(p, vadd(vmul(lat, -0.020 * side), (0.0, 0.0, 0.060)))
            _fold(b, [q0, q1, vadd(q1, (0.0, -0.018, -0.005))], 0.0050, sleeve if t != 0.46 else uniform_dark, 5)
    # Elbow reinforcement patch with seam and elbow-crease folds.
    if lod:
        b.box(vadd(elbow, (-0.020 * side, 0.004, -0.046)), (0.056, 0.078, 0.024), uniform_dark, basis_from_euler(12.0, 0.0, 20.0 * side))
    else:
        b.box_beveled(vadd(elbow, (-0.020 * side, 0.004, -0.046)), (0.058, 0.080, 0.025), uniform_dark, 0.006, basis_from_euler(12.0, 0.0, 20.0 * side))
        b.box(vadd(elbow, (-0.028 * side, 0.008, -0.059)), (0.039, 0.058, 0.012), sleeve, basis_from_euler(12.0, 0.0, 20.0 * side))
        for oy in (-0.034, 0.034):
            _fold(b, [vadd(elbow, (-0.050 * side, oy, -0.040)), vadd(elbow, (0.010 * side, oy, -0.058)), vadd(elbow, (0.044 * side, oy, -0.030))], 0.0024, uniform_dark, 4)
    # Sculpted forearm: brachioradialis bulge and wrist taper.
    fore_dir = vnorm(vsub(wrist, elbow))
    fore_pts = [
        (elbow, 0.056, 0.054),
        (vmix(elbow, wrist, 0.16), 0.062, 0.058),
        (vmix(elbow, wrist, 0.32), 0.060, 0.056),
        (vmix(elbow, wrist, 0.50), 0.055, 0.052),
        (vmix(elbow, wrist, 0.68), 0.050, 0.046),
        (vmix(elbow, wrist, 0.84), 0.046, 0.042),
        (wrist, 0.044, 0.041),
    ]
    b.sweep(fore_pts, sleeve, arm_seg, True, True)
    fore_folds = ((0.14, 0.058, sleeve), (0.30, 0.056, sleeve), (0.46, 0.052, sleeve), (0.62, 0.048, sleeve), (0.78, 0.045, uniform_dark)) if not lod else ((0.16, 0.058, sleeve), (0.56, 0.049, sleeve), (0.78, 0.045, uniform_dark))
    for t, rad, mat in fore_folds:
        p = vmix(elbow, wrist, t)
        b.cylinder(vadd(p, vmul(fore_dir, -0.010)), vadd(p, vmul(fore_dir, 0.010)), rad, rad, mat, 9 if lod else 12, caps=False)
    if not lod:
        for t in (0.26, 0.44, 0.62):
            p = vmix(elbow, wrist, t)
            lat = vnorm(vcross(fore_dir, (0.0, 0.0, 1.0)))
            _fold(b, [vadd(p, vmul(lat, 0.026)), vadd(p, vadd(vmul(lat, -0.018), vmul(fore_dir, 0.010))), vadd(p, vmul(lat, -0.042))], 0.0046, sleeve, 5)
    # Cuff, folded edge, leather strap with buckle, wrist watch and sleeve patch.
    b.sweep(
        [
            (vmix(wrist, elbow, 0.12), 0.046, 0.044),
            (vmix(wrist, elbow, 0.24), 0.049, 0.047),
            (vmix(wrist, elbow, 0.34), 0.048, 0.046),
            (wrist, 0.045, 0.043),
        ],
        uniform_dark,
        10 if lod else 14,
        True,
        True,
    )
    b.cylinder(vmix(wrist, elbow, 0.12), vmix(wrist, elbow, 0.22), 0.050, 0.050, "leather_dark", 9 if lod else 12, caps=False)
    if not lod:
        wc = vadd(vmix(wrist, elbow, 0.17), vadd(vmul(vnorm(vcross(fore_dir, (0.0, 1.0, 0.0))), 0.043), (0.0, 0.0, 0.0)))
        b.cylinder(wc, vadd(wc, vmul(fore_dir, 0.004)), 0.021, 0.019, "steel_dark", 10)
        b.cylinder(vadd(wc, vmul(fore_dir, 0.003)), vadd(wc, vmul(fore_dir, 0.007)), 0.016, 0.015, "steel", 10)
        b.box(vadd(wc, vmul(fore_dir, 0.009)), (0.003, 0.002, 0.018), "charred", basis_from_euler(0.0, 0.0, 0.0))
        b.box(vadd(vmix(wrist, elbow, 0.18), vmul(norm_from_axis(fore_dir), 0.046)), (0.016, 0.022, 0.016), "brass", basis_from_euler(0.0, 0.0, 0.0))
    patch_mat = "cloth_olive" if style == "ally" else "gear_dark"
    patch_p = vmix(origin, elbow, 0.68)
    b.box(vadd(patch_p, (0.048 * side, 0.0, 0.030)), (0.019, 0.050, 0.040), "gear_dark")
    for k in range(2 if not lod else 1):
        b.box(vadd(patch_p, (0.056 * side, 0.014 - k * 0.026, 0.030)), (0.010, 0.012, 0.034), patch_mat)
    if not lod:
        _fold(b, [vadd(patch_p, (0.056 * side, 0.032, 0.012)), vadd(patch_p, (0.060 * side, 0.000, 0.011)), vadd(patch_p, (0.056 * side, -0.032, 0.012))], 0.0040, "leather_dark", 4)
        # Shoulder sleeve seam and rank chevron.
        _fold(b, [(0.072 * side, 0.030, -0.010), (0.084 * side, -0.010, -0.006), (0.076 * side, -0.060, 0.004)], 0.0036, uniform_dark, 4)
    # Gloved hand gripping or supporting the weapon.
    if side > 0.0:
        forward = vnorm((-0.20, 0.34, 0.92))
        palm_normal = vnorm((-0.46, 0.80, 0.30))
        thumb = 1.0
        curl = (0.34, 0.86, 1.30)
    else:
        forward = vnorm((0.12, 0.10, 0.98))
        palm_normal = vnorm((0.05, 0.98, 0.10))
        thumb = -1.0
        curl = (0.22, 0.76, 1.22)
    _add_hand(b, wrist, hand, forward, palm_normal, thumb, glove, uniform_dark, curl, 1.0, 0.062, lod)
    b.ellipsoid(vadd(vmix(wrist, hand, 0.20), (0.032 * side, 0.014, 0.0)), (0.010, 0.010, 0.007), "brass", 6, 4)


def norm_from_axis(axis: Vec3) -> Vec3:
    return vnorm(vcross(axis, (0.0, 0.0, 1.0)))


def _prop_crate(b: ObjBuilder) -> None:
    # Supply crate: framed plank box, base at y=0, footprint ~1.2 x 0.9 x 0.95.
    b.box((0.0, 0.42, 0.0), (1.02, 0.72, 0.80), "wood_dark")
    # Horizontal side boards with slight gaps and alternating tones.
    for side in (-1.0, 1.0):
        for i in range(4):
            y = 0.16 + i * 0.178
            mat = "wood" if (i + (1 if side > 0 else 0)) % 2 == 0 else "wood_light"
            b.box((0.0, y, side * 0.415), (1.02, 0.156, 0.034), mat)
            b.box((side * 0.515, y, 0.0), (0.034, 0.156, 0.80), mat)
            for sx in (-0.40, 0.0, 0.40):
                b.ellipsoid((sx, y, side * 0.435), (0.012, 0.012, 0.008), "steel_dark", 5, 3)
                b.ellipsoid((side * 0.535, y, sx), (0.008, 0.012, 0.012), "steel_dark", 5, 3)
    # Lid planks with slight overhang.
    for i in range(4):
        x = -0.36 + i * 0.24
        b.box((x, 0.82, 0.0), (0.225, 0.05, 0.86), "wood_light" if i % 2 == 0 else "wood")
    # Vertical corner battens and diagonal braces on both front/back faces.
    for sx in (-0.56, 0.56):
        for sz in (-0.45, 0.45):
            b.box((sx, 0.43, sz), (0.070, 0.86, 0.070), "wood_dark")
            b.box((sx, 0.84, sz), (0.090, 0.034, 0.090), "steel_dark")
        for sz in (-0.452, 0.452):
            b.beam((sx - 0.46, 0.10, sz), (sx + 0.46, 0.76, sz), 0.060, 0.070, 0.060, 0.070, "wood_dark",
                   (0.0, 0.0, 1.0))
            b.beam((sx + 0.46, 0.10, sz), (sx - 0.46, 0.76, sz), 0.060, 0.070, 0.060, 0.070, "wood_dark",
                   (0.0, 0.0, 1.0))
            b.beam((sx - 0.46, 0.10, sz), (sx + 0.46, 0.76, sz), 0.045, 0.055, 0.045, 0.055, "wood",
                   (0.0, 0.0, 1.0))
    # Steel banding around the lid and base.
    for sy in (0.83, 0.06):
        for sz in (-0.452, 0.452):
            b.box((0.0, sy, sz), (1.16, 0.045, 0.018), "steel_dark")
        for sx in (-0.562, 0.562):
            b.box((sx, sy, 0.0), (0.018, 0.045, 0.90), "steel_dark")
    # Stencil plate, rope handles and small ammo tin tucked on top corner.
    b.box((0.0, 0.45, 0.466), (0.36, 0.20, 0.018), "canvas")
    b.box((0.0, 0.45, 0.476), (0.27, 0.035, 0.010), "uniform_ally_dark")
    b.box((-0.09, 0.42, 0.478), (0.07, 0.028, 0.008), "uniform_ally_dark")
    for sx in (-0.585, 0.585):
        b.cylinder((sx, 0.56, -0.16), (sx + (0.04 if sx > 0 else -0.04), 0.50, -0.16), 0.018, 0.018, "canvas_dark", 7)
        b.cylinder((sx + (0.04 if sx > 0 else -0.04), 0.50, -0.16), (sx, 0.44, -0.16), 0.018, 0.018, "canvas_dark", 7)
        b.box((sx * 0.94, 0.56, -0.16), (0.030, 0.070, 0.080), "steel_dark")
    b.box((0.38, 0.94, 0.04), (0.28, 0.15, 0.34), "barrel_green")
    b.box((0.38, 1.02, 0.04), (0.31, 0.025, 0.37), "steel_dark")
    b.beam((0.26, 1.01, 0.04), (0.50, 1.01, 0.04), 0.02, 0.03, 0.02, 0.03, "steel")
    b.box((0.38, 0.99, 0.215), (0.12, 0.030, 0.012), "brass")


def _sandbag_ellipsoid(b: ObjBuilder, center: Vec3, radii: Vec3, mat: str, yaw: float = 0.0) -> None:
    with b.placed(center, yaw):
        b.ellipsoid((0.0, 0.0, 0.0), radii, mat, 10, 6)
        # Pinched end seams read as tied burlap.
        for sx in (-1.0, 1.0):
            b.ellipsoid((sx * radii[0] * 0.42, 0.0, 0.0), (radii[0] * 0.12, radii[1] * 0.93, radii[2] * 0.84), "sandbag_dark", 7, 4)
            b.box((sx * radii[0] * 0.92, 0.0, 0.0), (radii[0] * 0.10, radii[1] * 0.55, radii[2] * 0.38), "canvas_dark")
            b.ring((sx * radii[0] * 0.74, 0.0, 0.0), (sx * radii[0] * 0.80, 0.0, 0.0), radii[1] * 0.86, radii[1] * 0.78, "canvas_dark", 8, caps=False)
        # Sagging fold ridge and stitched centre seam.
        b.box((0.0, radii[1] * 0.86, 0.0), (radii[0] * 1.15, radii[1] * 0.12, radii[2] * 0.20), "canvas_dark")
        b.box((0.0, -radii[1] * 0.72, 0.0), (radii[0] * 0.96, radii[1] * 0.10, radii[2] * 0.72), "sandbag_dark")


def _stone_band_x(
    b: ObjBuilder,
    x0: float,
    x1: float,
    z: float,
    y: float,
    height: float,
    depth: float,
    blocks: int,
    seed: int = 0,
    mat_a: str = "stone",
    mat_b: str = "stone_dark",
) -> None:
    step = (x1 - x0) / blocks
    for i in range(blocks):
        w = step * (0.93 + 0.06 * math.sin(i * 2.1 + seed))
        cx = x0 + step * (i + 0.5)
        mat = mat_a if (i + seed) % 2 == 0 else mat_b
        d = depth * (0.92 + 0.10 * math.cos(i * 1.7 + seed))
        jitter_y = 0.014 * math.sin(i * 1.9 + seed)
        b.box(
            (cx, y + jitter_y, z),
            (w, height, d),
            mat,
            basis_from_euler(0.0, 0.0, 1.6 * math.sin(i * 1.3 + seed)),
        )


def _stone_band_z(
    b: ObjBuilder,
    z0: float,
    z1: float,
    x: float,
    y: float,
    height: float,
    depth: float,
    blocks: int,
    seed: int = 0,
    mat_a: str = "stone",
    mat_b: str = "stone_dark",
) -> None:
    step = (z1 - z0) / blocks
    for i in range(blocks):
        w = step * (0.93 + 0.06 * math.cos(i * 1.8 + seed))
        cz = z0 + step * (i + 0.5)
        mat = mat_a if (i + seed) % 2 == 0 else mat_b
        d = depth * (0.92 + 0.10 * math.sin(i * 1.5 + seed))
        jitter_y = 0.014 * math.sin(i * 2.2 + seed)
        b.box(
            (x, y + jitter_y, cz),
            (d, height, w),
            mat,
            basis_from_euler(1.6 * math.sin(i * 1.1 + seed), 0.0, 0.0),
        )


def _add_arch_trim(
    b: ObjBuilder,
    center: Vec3,
    radius: float,
    thickness: float,
    depth: float,
    mat: str,
    segments: int = 7,
    z_side: float = 1.0,
) -> None:
    """Place stone voussoirs around a semicircular window/door head facing +/-Z."""
    cx, cy, cz = center
    arc = math.pi * radius / segments
    for i in range(segments):
        ang = math.pi * (i + 0.5) / segments
        deg = math.degrees(ang)
        px = cx + math.cos(ang) * (radius + thickness * 0.5)
        py = cy + math.sin(ang) * (radius + thickness * 0.5)
        pz = cz + z_side * depth * 0.35
        alt = mat if i % 2 == 0 else ("stone_dark" if mat == "stone" else "stone")
        b.box((px, py, pz), (thickness, arc * 1.06, depth), alt, basis_from_euler(0.0, 0.0, deg - 90.0))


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
    # 200L steel drum with rolled chimes, ribbed body, rust, bungs and stencilled hazard band.
    profile = (
        (0.300, 0.000),
        (0.326, 0.016),
        (0.330, 0.040),
        (0.330, 0.250),
        (0.344, 0.270),
        (0.330, 0.290),
        (0.330, 0.490),
        (0.344, 0.510),
        (0.330, 0.530),
        (0.330, 0.730),
        (0.344, 0.750),
        (0.330, 0.770),
        (0.330, 0.958),
        (0.326, 0.982),
        (0.300, 1.000),
    )
    b.lathe((0.0, 0.0, 0.0), profile, "barrel_green", 20, smooth=True, cap_bottom=True, cap_top=True)
    for y in (0.012, 0.270, 0.510, 0.750, 0.985):
        b.ring((0.0, y - 0.014, 0.0), (0.0, y + 0.014, 0.0), 0.349, 0.330, "steel_dark", 20)
    # Recessed top lid, rim, and bung caps.
    b.cylinder((0.0, 0.995, 0.0), (0.0, 1.006, 0.0), 0.310, 0.310, "barrel_green", 20)
    b.ring((0.0, 0.998, 0.0), (0.0, 1.010, 0.0), 0.342, 0.306, "steel_dark", 20)
    b.cylinder((0.135, 1.000, 0.155), (0.135, 1.036, 0.155), 0.046, 0.042, "steel_dark", 12)
    b.cylinder((0.135, 1.034, 0.155), (0.135, 1.044, 0.155), 0.030, 0.028, "metal_rust", 10)
    b.cylinder((-0.155, 1.000, -0.095), (-0.155, 1.024, -0.095), 0.026, 0.024, "steel", 10)
    b.cylinder((-0.155, 1.022, -0.095), (-0.155, 1.030, -0.095), 0.018, 0.016, "metal_rust", 8)
    # Rusted lower rim and a peeling rust patch band.
    b.ring((0.0, 0.045, 0.0), (0.0, 0.095, 0.0), 0.334, 0.328, "metal_rust", 20, caps=False)
    b.ring((0.0, 0.805, 0.0), (0.0, 0.905, 0.0), 0.333, 0.327, "metal_rust", 20, caps=False)
    b.ring((0.0, 0.590, 0.0), (0.0, 0.655, 0.0), 0.333, 0.327, "metal_rust", 20, caps=False)
    # Front hazard band and vertical welded seam.
    b.ring((0.0, 0.340, 0.0), (0.0, 0.455, 0.0), 0.336, 0.326, "cloth_white", 20, caps=False)
    b.box((0.0, 0.398, 0.332), (0.160, 0.060, 0.012), "charred")
    b.box((0.20, 0.52, 0.270), (0.018, 0.480, 0.020), "steel_dark", basis_from_euler(0.0, -35.0, 0.0))
    # Small dents / scratches around the body.
    for i in range(5):
        ang = math.radians(35.0 + i * 67.0)
        y = 0.18 + i * 0.145
        b.box((math.cos(ang) * 0.333, y, math.sin(ang) * 0.333), (0.022, 0.060, 0.014), "steel_dark",
              basis_from_euler(0.0, -math.degrees(ang) + 90.0, 12.0))


def _prop_hut(b: ObjBuilder) -> None:
    # Field hut: masonry plinth, plastered timber frame, open doorway, shuttered window and tiled roof.
    b.box((0.0, 0.06, 0.0), (2.72, 0.12, 2.34), "rock")
    _stone_band_x(b, -1.32, 1.32, 1.14, 0.075, 0.15, 0.16, 6, 3, "rock", "rock_dark")
    _stone_band_x(b, -1.32, 1.32, -1.14, 0.075, 0.15, 0.16, 6, 7, "rock_dark", "rock")
    _stone_band_z(b, -1.10, 1.10, 1.32, 0.075, 0.15, 0.16, 5, 5, "rock", "rock_dark")
    _stone_band_z(b, -1.10, 1.10, -1.32, 0.075, 0.15, 0.16, 5, 11, "rock_dark", "rock")
    # Back, side and front walls with doorway gap.
    b.box((0.0, 1.08, -1.06), (2.60, 1.98, 0.12), "plaster_dark")
    b.box((-1.24, 1.08, 0.0), (0.12, 1.98, 2.18), "plaster")
    b.box((1.24, 1.08, 0.0), (0.12, 1.98, 2.18), "plaster_dark")
    b.box((-0.85, 1.08, 1.06), (0.78, 1.98, 0.12), "plaster")
    b.box((0.85, 1.08, 1.06), (0.78, 1.98, 0.12), "plaster_dark")
    b.box((0.0, 1.90, 1.06), (0.96, 0.32, 0.12), "plaster")
    # Plaster loss exposing brickwork, cracked corners and shell scorching.
    b.box((-1.05, 0.62, 1.125), (0.46, 0.46, 0.025), "brick_dark", basis_from_euler(0.0, 0.0, 3.0))
    b.box((-0.82, 0.94, 1.128), (0.28, 0.22, 0.022), "brick")
    b.box((1.04, 1.65, 1.125), (0.42, 0.34, 0.025), "plaster_dark", basis_from_euler(0.0, 0.0, -4.0))
    b.box((1.10, 0.58, 1.126), (0.30, 0.26, 0.024), "brick_dark")
    b.box((-0.40, 1.98, 1.128), (0.36, 0.22, 0.024), "charred")
    b.box((0.42, 1.83, 1.130), (0.20, 0.26, 0.020), "brick")
    b.box((-1.30, 1.60, 0.35), (0.025, 0.42, 0.50), "brick_dark")
    b.box((-1.302, 1.25, 0.55), (0.022, 0.28, 0.32), "plaster_dark")
    b.box((1.302, 1.45, -0.45), (0.024, 0.36, 0.42), "brick")
    b.box((0.35, 1.60, -1.128), (0.55, 0.44, 0.024), "charred")
    b.box((-0.72, 1.20, -1.128), (0.34, 0.30, 0.022), "brick_dark")
    for i in range(3):
        b.box((-0.55 + i * 0.42, 2.05, -1.128), (0.28, 0.10, 0.026), "wood_dark")
    # Interior shadow recess, floorboards, threshold slab and an open plank door.
    b.box((0.0, 0.98, 0.78), (0.90, 1.84, 0.06), "charred")
    b.box((0.0, 0.10, 0.55), (0.88, 0.08, 0.86), "wood")
    for i in range(3):
        b.box((-0.28 + i * 0.28, 0.15, 0.55), (0.24, 0.04, 0.82), "wood_light")
    b.box((0.0, 0.08, 1.22), (1.10, 0.14, 0.50), "rock_dark")
    b.box((0.0, 0.17, 1.20), (0.98, 0.06, 0.38), "rock")
    with b.placed((0.48, 0.92, 1.16), -58.0):
        b.box((0.0, 0.0, 0.0), (0.78, 1.72, 0.07), "wood_dark")
        for sy in (-0.52, 0.0, 0.52):
            b.box((0.0, sy, 0.045), (0.68, 0.44, 0.025), "wood")
            b.box((0.0, sy + 0.18, 0.062), (0.72, 0.10, 0.020), "wood_dark")
        b.box((-0.32, 0.0, 0.05), (0.05, 1.58, 0.03), "wood_light")
        b.box((0.30, 0.0, 0.06), (0.05, 0.16, 0.03), "brass")
        for sy in (-0.66, 0.66):
            b.box((-0.39, sy, 0.05), (0.08, 0.12, 0.04), "steel_dark")
        b.beam((-0.30, 0.60, 0.05), (0.30, 0.36, 0.05), 0.04, 0.08, 0.04, 0.08, "wood_dark", (0.0, 0.0, 1.0))
    # Timber framing: sill, corner posts, mid rails, head beam, doorway frame and diagonal braces.
    for sx in (-1.26, 1.26):
        for sz in (-1.08, 1.08):
            b.box((sx, 1.04, sz), (0.13, 2.08, 0.13), "wood_dark")
        b.beam((sx, 0.10, -1.10), (sx, 0.10, 1.10), 0.10, 0.12, 0.10, 0.12, "wood_dark")
        b.beam((sx, 2.06, -1.12), (sx, 2.06, 1.12), 0.11, 0.13, 0.11, 0.13, "wood_dark")
        for y in (0.66, 1.34):
            b.beam((sx, y, 1.12), (sx, y, -1.12), 0.075, 0.10, 0.075, 0.10, "wood_dark")
        for sz0, sz1 in ((-0.98, -0.30), (0.30, 0.98)):
            b.beam((sx, 0.16, sz0), (sx, 0.60, sz1), 0.065, 0.075, 0.065, 0.075, "wood_dark", (1.0, 0.0, 0.0))
    b.beam((-1.30, 0.12, 1.08), (1.30, 0.12, 1.08), 0.10, 0.12, 0.10, 0.12, "wood_dark")
    b.beam((-1.30, 2.06, 1.08), (1.30, 2.06, 1.08), 0.12, 0.13, 0.12, 0.13, "wood_dark")
    b.beam((-1.30, 0.12, -1.08), (1.30, 0.12, -1.08), 0.10, 0.12, 0.10, 0.12, "wood_dark")
    b.beam((-1.30, 2.06, -1.08), (1.30, 2.06, -1.08), 0.12, 0.13, 0.12, 0.13, "wood_dark")
    for sx in (-0.50, 0.50):
        b.beam((sx, 0.10, 1.10), (sx, 1.82, 1.10), 0.10, 0.13, 0.10, 0.13, "wood_dark")
    b.beam((-0.56, 1.84, 1.10), (0.56, 1.84, 1.10), 0.12, 0.14, 0.12, 0.14, "wood_dark")
    for sx in (-0.82, 0.82):
        b.beam((sx, 0.16, 1.12), (sx, 0.80, 1.12), 0.07, 0.09, 0.07, 0.09, "wood_dark", (0.0, 0.0, 1.0))
    # Front and rear gables with exposed framing and an attic vent.
    for sz, out in ((-1.07, (0.0, 0.0, -1.0)), (1.07, (0.0, 0.0, 1.0))):
        b.tri((-1.34, 2.08, sz), (1.34, 2.08, sz), (0.0, 3.42, sz), "plaster_dark" if sz < 0 else "plaster", out)
        zf = sz + 0.045 * (1.0 if sz > 0 else -1.0)
        for side in (-1.0, 1.0):
            b.beam((0.0, 3.38, zf), (side * 1.28, 2.10, zf), 0.10, 0.11, 0.10, 0.11, "wood_dark", (0.0, 0.0, 1.0))
            b.beam((side * 1.06, 2.12, zf), (side * 0.30, 2.68, zf), 0.065, 0.075, 0.065, 0.075, "wood_dark", (0.0, 0.0, 1.0))
        b.box((0.0, 2.72, zf), (0.075, 1.22, 0.075), "wood_dark")
        b.box((0.0, 2.36, zf), (2.44, 0.085, 0.075), "wood_dark")
        if sz > 0:
            b.box((0.0, 2.58, zf + 0.02), (0.34, 0.34, 0.06), "wood_dark")
            b.box((0.0, 2.58, zf + 0.055), (0.24, 0.24, 0.035), "charred")
            b.box((0.0, 2.58, zf + 0.075), (0.035, 0.24, 0.02), "wood")
            b.box((0.0, 2.58, zf + 0.075), (0.24, 0.035, 0.02), "wood")
    # Tiled roof with ridge cap and exposed rafters.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 0.62, 2.88, 1.78, 2.74, 38.0, 8)
    b.cylinder((0.0, 3.46, -1.38), (0.0, 3.46, 1.38), 0.085, 0.085, "roof_dark", 10)
    for i in range(9):
        z = -1.26 + i * 0.315
        b.box((0.0, 3.52, z), (0.20, 0.075, 0.26), "roof" if i % 2 == 0 else "roof_dark")
    for i in range(6):
        z = -1.20 + i * 0.48
        for side in (-1.0, 1.0):
            b.beam((0.0, 3.40, z), (side * 1.30, 2.34, z), 0.06, 0.085, 0.06, 0.085, "wood_dark")
    # Side window with glass, muntins, sill, frame, hinges and shutters.
    b.box((1.305, 1.38, -0.15), (0.035, 0.58, 0.72), "glass_dark")
    for wy in (1.06, 1.70):
        b.box((1.335, wy, -0.15), (0.075, 0.085, 0.86), "wood_dark")
    for wz in (-0.53, 0.23):
        b.box((1.335, 1.38, wz), (0.075, 0.66, 0.075), "wood_dark")
    b.box((1.34, 1.38, -0.15), (0.065, 0.58, 0.055), "wood")
    b.box((1.34, 1.38, -0.15), (0.065, 0.055, 0.72), "wood")
    b.box((1.38, 1.02, -0.15), (0.18, 0.06, 0.94), "stone")
    b.box((1.365, 1.38, 0.34), (0.06, 0.60, 0.28), "wood_dark", basis_from_euler(0.0, 16.0, 0.0))
    b.box((1.365, 1.38, -0.64), (0.06, 0.60, 0.28), "wood_dark", basis_from_euler(0.0, -8.0, 4.0))
    for sy in (1.20, 1.56):
        b.box((1.40, sy, -0.64), (0.025, 0.03, 0.26), "wood")
    # Stovepipe with elbow, rust collar, rain cap and wall stays.
    b.cylinder((0.78, 2.20, -0.55), (0.78, 3.02, -0.55), 0.085, 0.080, "steel_dark", 12)
    b.cylinder((0.78, 2.95, -0.55), (0.78, 3.16, -0.55), 0.082, 0.078, "metal_rust", 12)
    b.cylinder((0.78, 3.16, -0.55), (0.78, 3.50, -0.55), 0.075, 0.070, "steel_dark", 12)
    b.ring((0.78, 3.50, -0.55), (0.78, 3.62, -0.55), 0.130, 0.070, "metal_rust", 12)
    b.cylinder((0.58, 3.62, -0.55), (0.98, 3.62, -0.55), 0.155, 0.155, "metal_rust", 12)
    b.cylinder((0.78, 3.62, -0.55), (0.78, 3.72, -0.55), 0.04, 0.02, "steel_dark", 8)
    for y in (2.48, 2.86):
        b.beam((0.78, y, -0.55), (1.24, y + 0.04, -0.55), 0.030, 0.030, 0.030, 0.030, "steel_dark")
    # Firewood stack, bucket and sandbags against the walls.
    for i in range(8):
        row = i % 2
        col = i // 2
        y = 0.12 + col * 0.145
        z = -0.56 + row * 0.15 + (col % 2) * 0.03
        b.cylinder((-1.44, y, z), (-1.06, y + 0.015, z + 0.01), 0.060, 0.055, "bark" if i % 3 else "wood_dark", 7)
    for sx in (-1.16, 1.16):
        _sandbag_ellipsoid(b, (sx, 0.17, 1.22), (0.28, 0.13, 0.22), "sandbag", 8.0 * sx)
        _sandbag_ellipsoid(b, (sx * 0.95, 0.40, 1.17), (0.26, 0.12, 0.21), "sandbag_dark", -5.0 * sx)
        _sandbag_ellipsoid(b, (sx * 0.78, 0.60, 1.14), (0.23, 0.11, 0.19), "sandbag", 4.0 * sx)
    b.cylinder((1.34, 0.10, 1.24), (1.34, 0.34, 1.24), 0.13, 0.15, "steel_dark", 12)
    b.ring((1.34, 0.34, 1.24), (1.34, 0.37, 1.24), 0.16, 0.13, "steel_dark", 12)


def _add_roof_slab(
    b: ObjBuilder,
    side: float,
    center_x: float,
    center_y: float,
    span: float,
    depth: float,
    slope_deg: float,
    ribs: int,
) -> None:
    """Add one tilted roof slope with layered tiles, eave trim and rafter ends."""
    with b.placed((center_x * side, center_y, 0.0), -0.0):
        slab_basis = basis_from_euler(0.0, 0.0, -slope_deg * side)
        # Structural deck beneath the tiles.
        b.box((0.0, 0.0, 0.0), (span * 0.99, 0.11, depth * 0.985), "roof_dark", slab_basis)
        b.box((0.0, 0.062, 0.0), (span * 0.97, 0.022, depth * 0.96), "roof", slab_basis)
        rows = max(4, ribs)
        cols = max(5, int(round(depth / 0.34)))
        row_h = span / rows
        tile_w = depth / cols
        for r in range(rows):
            x = -span * 0.5 + (r + 0.5) * row_h
            for c in range(cols):
                z = -depth * 0.5 + (c + 0.5) * tile_w + ((r % 2) * tile_w * 0.12)
                if abs(z) > depth * 0.47:
                    z = max(-depth * 0.47, min(depth * 0.47, z))
                mat = "roof" if (r + c) % 3 != 0 else "roof_dark"
                lift = 0.075 + 0.006 * ((rows - r) % 2)
                b.box(
                    (x, lift, z),
                    (row_h * 1.16, 0.036, tile_w * 0.91),
                    mat,
                    slab_basis,
                )
            # Shadow line under each tile course for a readable stepped silhouette.
            x_edge = -span * 0.5 + (r + 0.92) * row_h
            b.box((x_edge, 0.062, 0.0), (row_h * 0.16, 0.050, depth * 0.96), "roof_dark", slab_basis)
        # Eave fascia and exposed rafter tails at the downslope edge.
        eave_x = span * 0.5 + 0.01
        b.box((eave_x, -0.012, 0.0), (0.075, 0.145, depth * 1.01), "wood_dark", slab_basis)
        rafter_count = max(4, int(round(depth / 0.52)))
        for i in range(rafter_count):
            z = -depth * 0.45 + i * (depth * 0.90 / max(1, rafter_count - 1))
            b.box((eave_x - 0.05, -0.070, z), (0.22, 0.085, 0.070), "wood_dark", slab_basis)
        # Barge boards along both gable verges.
        for sz in (-1.0, 1.0):
            b.box((0.0, 0.020, sz * (depth * 0.5 + 0.012)), (span * 1.0, 0.115, 0.055), "wood_dark", slab_basis)


def _prop_watchtower(b: ObjBuilder) -> None:
    # Timber watchtower with splayed legs, braced frame, deck, railed catwalk and tiled canopy.
    for sx in (-0.82, 0.82):
        for sz in (-0.82, 0.82):
            b.beam((sx, 0.10, sz), (sx * 0.74, 2.62, sz * 0.74), 0.145, 0.145, 0.115, 0.115, "wood_dark")
            b.box((sx, 0.07, sz), (0.34, 0.10, 0.34), "concrete_dark")
            b.box((sx, 0.14, sz), (0.22, 0.10, 0.22), "steel_dark")
            b.box((sx, 1.36, sz * 1.0), (0.165, 0.070, 0.165), "steel_dark")
            b.box((sx * 0.85, 2.32, sz * 0.85), (0.155, 0.070, 0.155), "steel_dark")
    # Horizontal girts and crossed braces on all four sides.
    for y, inset in ((1.38, 0.78), (2.36, 0.74)):
        for a in (-1.0, 1.0):
            b.beam((-inset, y, a * inset), (inset, y, a * inset), 0.085, 0.10, 0.085, 0.10, "wood")
            b.beam((a * inset, y, -inset), (a * inset, y, inset), 0.085, 0.10, 0.085, 0.10, "wood")
    for y0, y1, inset0, inset1 in ((0.22, 1.36, 0.80, 0.79), (1.40, 2.34, 0.76, 0.73)):
        for a in (-1.0, 1.0):
            b.beam((-inset0, y0, a * inset0), (inset1, y1, a * inset1), 0.058, 0.075, 0.058, 0.075, "wood")
            b.beam((inset0, y0, a * inset0), (-inset1, y1, a * inset1), 0.058, 0.075, 0.058, 0.075, "wood")
            b.beam((a * inset0, y0, -inset0), (a * inset1, y1, -inset1), 0.058, 0.075, 0.058, 0.075, "wood")
            b.beam((a * inset0, y0, inset0), (a * inset1, y1, inset1), 0.058, 0.075, 0.058, 0.075, "wood")
    # Platform joists, deck frame, individual deck planks and edge rim beam.
    for sx in (-0.88, 0.88):
        for sz in (-0.88, 0.88):
            b.box((sx, 2.54, sz), (0.20, 0.11, 0.20), "wood_dark")
    for sz in (-0.94, 0.94):
        b.beam((-1.10, 2.58, sz), (1.10, 2.58, sz), 0.13, 0.11, 0.13, 0.11, "wood_dark")
    for sx in (-0.94, 0.94):
        b.beam((sx, 2.58, -1.10), (sx, 2.58, 1.10), 0.13, 0.11, 0.13, 0.11, "wood_dark")
    for i in range(9):
        x = -0.94 + i * 0.235
        mat = "wood_light" if i % 2 == 0 else "wood"
        b.box((x, 2.675, 0.0), (0.215, 0.050, 2.18), mat)
        b.ellipsoid((x, 2.706, -0.84), (0.014, 0.006, 0.014), "steel_dark", 5, 3)
        b.ellipsoid((x, 2.706, 0.84), (0.014, 0.006, 0.014), "steel_dark", 5, 3)
    # Railing posts, rails, knee braces and balusters with an opening on +Z.
    for sx in (-1.04, 0.0, 1.04):
        b.box((sx, 3.12, -1.04), (0.10, 0.85, 0.10), "wood_dark")
        b.beam((sx, 2.82, -1.04), (sx, 2.70, -0.84), 0.055, 0.055, 0.045, 0.045, "wood_dark")
    for sz in (-1.04, 0.0, 1.04):
        b.box((1.04, 3.12, sz), (0.10, 0.85, 0.10), "wood_dark")
        b.box((-1.04, 3.12, sz), (0.10, 0.85, 0.10), "wood_dark")
        b.beam((1.04, 2.82, sz), (0.84, 2.70, sz), 0.055, 0.055, 0.045, 0.045, "wood_dark")
        b.beam((-1.04, 2.82, sz), (-0.84, 2.70, sz), 0.055, 0.055, 0.045, 0.045, "wood_dark")
    for y in (2.96, 3.42):
        b.beam((-1.08, y, -1.04), (1.08, y, -1.04), 0.085, 0.075, 0.085, 0.075, "wood")
        b.beam((-1.08, y, 1.04), (-0.30, y, 1.04), 0.085, 0.075, 0.085, 0.075, "wood")
        b.beam((0.30, y, 1.04), (1.08, y, 1.04), 0.085, 0.075, 0.085, 0.075, "wood")
        b.beam((1.04, y, -1.08), (1.04, y, 1.08), 0.085, 0.075, 0.085, 0.075, "wood")
        b.beam((-1.04, y, -1.08), (-1.04, y, 1.08), 0.085, 0.075, 0.085, 0.075, "wood")
    for i in range(6):
        x = -0.86 + i * 0.345
        for y in (3.03, 3.30):
            b.box((x, y, -1.04), (0.048, 0.50, 0.045), "wood_light")
        for side in (-1.0, 1.0):
            b.box((side * 1.04, y, x), (0.045, 0.50, 0.048), "wood_light")
    for side in (-1.0, 1.0):
        for z in (-0.84, -0.42, 0.42, 0.84):
            b.box((side * 0.52, 3.16, 1.04), (0.048, 0.52, 0.045), "wood_light")
    # Roof posts, knee braces, tiled canopy slabs and ridge.
    for sx in (-0.98, 0.98):
        for sz in (-0.98, 0.98):
            b.beam((sx, 2.72, sz), (sx * 0.95, 4.02, sz * 0.95), 0.12, 0.12, 0.105, 0.105, "wood_dark")
            b.box((sx * 0.95, 4.02, sz * 0.95), (0.17, 0.08, 0.17), "steel_dark")
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 0.56, 4.44, 1.46, 2.44, 26.0, 5)
    b.cylinder((0.0, 4.78, -1.20), (0.0, 4.78, 1.20), 0.075, 0.075, "roof_dark", 10)
    for i in range(7):
        z = -1.08 + i * 0.36
        b.box((0.0, 4.84, z), (0.18, 0.06, 0.30), "roof" if i % 2 else "roof_dark")
    # Ladder on the front (+Z) side with stand-off brackets and steel rungs.
    for sx in (-0.24, 0.24):
        b.beam((sx, 0.05, 1.06), (sx, 2.78, 1.04), 0.070, 0.070, 0.062, 0.062, "wood")
    for i in range(8):
        y = 0.34 + i * 0.32
        b.box((0.0, y, 1.05), (0.52, 0.045, 0.065), "wood_light")
    for y in (0.95, 2.10):
        for sx in (-0.24, 0.24):
            b.beam((sx, y, 1.05), (sx, y, 0.76), 0.04, 0.04, 0.04, 0.04, "wood_dark")
    # Searchlight on a swivel bracket with lens, hood and guard bars.
    b.cylinder((0.64, 2.72, 0.62), (0.64, 3.30, 0.62), 0.038, 0.034, "steel_dark", 8)
    b.box((0.64, 3.18, 0.62), (0.12, 0.08, 0.12), "steel")
    b.cylinder((0.64, 3.24, 0.62), (0.64, 3.48, 0.62), 0.150, 0.185, "steel_dark", 14)
    b.ring((0.64, 3.48, 0.62), (0.64, 3.53, 0.62), 0.190, 0.160, "steel", 14, "lens_amber")
    b.cylinder((0.64, 3.482, 0.62), (0.64, 3.495, 0.62), 0.160, 0.160, "lens_amber", 14)
    for i in range(4):
        a = math.radians(i * 45.0)
        b.box((0.64 + math.cos(a) * 0.11, 3.53, 0.62 + math.sin(a) * 0.11), (0.022, 0.022, 0.24), "steel_dark",
              basis_from_euler(0.0, math.degrees(a) + 90.0, 0.0))
    b.cylinder((0.64, 3.23, 0.62), (0.64, 3.25, 0.62), 0.205, 0.190, "steel_dark", 14)
    # Sandbags on the platform edge and an ammo tin.
    for sx in (-0.52, 0.0, 0.52):
        _sandbag_ellipsoid(b, (sx, 2.87, 0.86), (0.27, 0.13, 0.20), "sandbag" if sx <= 0.0 else "sandbag_dark", 4.0 * sx)
    _sandbag_ellipsoid(b, (0.78, 2.88, -0.72), (0.27, 0.13, 0.20), "sandbag", -8.0)
    b.box((-0.62, 2.84, -0.52), (0.36, 0.22, 0.24), "barrel_green")
    b.box((-0.62, 2.97, -0.52), (0.39, 0.035, 0.27), "steel_dark")


def _prop_radio(b: ObjBuilder) -> None:
    # Field radio station on a supply table: transceiver, battery, handset, antenna, map and mug.
    # Table top, apron, legs, stretchers and foot pads.
    b.box_beveled((0.0, 0.44, 0.0), (1.00, 0.10, 0.64), "wood", 0.016)
    b.box((0.0, 0.385, 0.0), (0.88, 0.055, 0.52), "wood_dark")
    for sx in (-0.42, 0.42):
        for sz in (-0.24, 0.24):
            b.box((sx, 0.21, sz), (0.09, 0.42, 0.09), "wood_dark")
            b.box((sx, 0.02, sz), (0.14, 0.04, 0.14), "wood_dark")
            b.box((sx, 0.10, sz), (0.105, 0.035, 0.105), "steel_dark")
    b.beam((-0.44, 0.22, 0.25), (0.44, 0.22, 0.25), 0.06, 0.06, 0.06, 0.06, "wood_dark")
    b.beam((-0.44, 0.22, -0.25), (0.44, 0.22, -0.25), 0.06, 0.06, 0.06, 0.06, "wood_dark")
    b.beam((-0.42, 0.14, 0.24), (0.42, 0.14, 0.24), 0.045, 0.045, 0.045, 0.045, "wood_dark")
    b.beam((-0.42, 0.14, -0.24), (0.42, 0.14, -0.24), 0.045, 0.045, 0.045, 0.045, "wood_dark")
    # Drawer under the tabletop with brass pull.
    b.box((0.0, 0.335, 0.275), (0.56, 0.085, 0.045), "wood")
    b.box((0.0, 0.335, 0.305), (0.16, 0.024, 0.020), "brass")
    # Radio transceiver body with reinforced corners and front panel.
    b.box_beveled((0.0, 0.725, 0.0), (0.64, 0.48, 0.38), "barrel_green", 0.024)
    b.box((0.0, 0.725, 0.193), (0.59, 0.43, 0.030), "steel_dark")
    for sx in (-0.30, 0.30):
        for sy in (0.50, 0.95):
            b.box((sx, sy, 0.205), (0.040, 0.040, 0.016), "steel")
    # Tuning dial window, bezel, scale marks and needle.
    b.box((0.0, 0.895, 0.213), (0.44, 0.115, 0.022), "lens_amber")
    b.box((0.0, 0.895, 0.226), (0.36, 0.060, 0.012), "glass_dark")
    for i in range(9):
        x = -0.17 + i * 0.0425
        b.box((x, 0.895, 0.234), (0.006, 0.052, 0.004), "cloth_white")
    b.box((0.06, 0.895, 0.238), (0.008, 0.082, 0.005), "charred")
    for sx in (-0.23, 0.23):
        b.box((sx, 0.895, 0.228), (0.028, 0.13, 0.022), "steel_dark")
    # Knobs with pointer marks, guard rails, toggle switches and labels.
    for i in range(4):
        x = -0.22 + i * 0.146
        b.ring((x, 0.725, 0.210), (x, 0.725, 0.252), 0.036, 0.020, "steel_dark", 12)
        b.cylinder((x, 0.725, 0.230), (x, 0.725, 0.278), 0.030, 0.028, "brass", 12)
        b.box((x, 0.725, 0.284), (0.010, 0.040, 0.008), "steel_dark")
    for i in range(8):
        x = -0.21 + i * 0.060
        b.box((x, 0.595, 0.214), (0.026, 0.078, 0.020), "steel")
        b.cylinder((x, 0.632, 0.222), (x, 0.646, 0.242), 0.010, 0.008, "steel_dark", 6)
    b.box((0.20, 0.545, 0.226), (0.16, 0.050, 0.022), "steel")
    b.box((0.20, 0.545, 0.240), (0.11, 0.018, 0.010), "charred")
    b.box((-0.20, 0.510, 0.212), (0.13, 0.030, 0.016), "cloth_white")
    b.box((-0.20, 0.510, 0.222), (0.09, 0.010, 0.006), "charred")
    # Top carry handle, side vents, hinges and latches.
    for sx in (-0.20, 0.20):
        b.box((sx, 0.965, 0.0), (0.036, 0.05, 0.05), "steel_dark")
    b.cylinder((-0.18, 1.00, 0.0), (0.18, 1.00, 0.0), 0.030, 0.030, "leather_dark", 10)
    for i in range(5):
        b.box((-0.322, 0.62 + i * 0.058, 0.06), (0.022, 0.036, 0.17), "steel_dark")
    for sx in (-0.24, 0.24):
        b.box((sx, 0.955, -0.195), (0.080, 0.040, 0.030), "steel")
    # Battery cable, battery box and clamps.
    for k in range(6):
        t = k / 5.0
        p = vmix((-0.28, 0.55, -0.15), (-0.40, 0.26, -0.30), t)
        b.ellipsoid(p, (0.028, 0.028, 0.028), "leather_dark", 7, 4)
    b.box_beveled((-0.40, 0.28, -0.40), (0.36, 0.34, 0.26), "barrel_green", 0.018)
    b.box((-0.40, 0.46, -0.40), (0.39, 0.030, 0.29), "steel_dark")
    b.box((-0.40, 0.42, -0.535), (0.24, 0.060, 0.012), "cloth_white")
    for sx in (-0.52, -0.28):
        b.cylinder((sx, 0.48, -0.40), (sx, 0.53, -0.40), 0.028, 0.024, "brass", 8)
    b.beam((-0.40, 0.52, -0.40), (-0.26, 0.56, -0.22), 0.022, 0.022, 0.022, 0.022, "leather_dark")
    # Handset with earpiece, mouthpiece and coiled cord.
    b.box((0.39, 0.75, 0.04), (0.10, 0.28, 0.08), "steel_dark")
    for y, mat in ((0.86, "steel"), (0.64, "steel")):
        b.cylinder((0.39, y, 0.08), (0.39, y, 0.14), 0.062, 0.055, mat, 10)
        b.cylinder((0.39, y, 0.14), (0.39, y, 0.15), 0.044, 0.044, "charred", 10)
    b.beam((0.39, 0.88, 0.04), (0.39, 0.80, 0.04), 0.030, 0.04, 0.030, 0.04, "steel")
    for k in range(8):
        t = k / 7.0
        p = vmix((0.37, 0.57, 0.10), (0.29, 0.48, 0.02), t)
        b.ellipsoid(p, (0.024, 0.024, 0.024), "leather_dark", 7, 4)
        if k % 2 == 0:
            b.ring(vadd(p, (-0.012, 0.0, 0.0)), vadd(p, (0.012, 0.0, 0.0)), 0.036, 0.022, "leather_dark", 8)
    # Whip antenna mount, spring, mast, joints and tip ball.
    b.cylinder((0.26, 0.96, -0.10), (0.26, 1.16, -0.10), 0.050, 0.046, "steel_dark", 12)
    b.ring((0.26, 1.13, -0.10), (0.26, 1.19, -0.10), 0.060, 0.046, "steel", 12)
    for k in range(3):
        b.ring((0.26, 1.17 + k * 0.024, -0.10), (0.26, 1.19 + k * 0.024, -0.10), 0.032, 0.022, "steel", 9)
    b.cylinder((0.26, 1.20, -0.10), (0.27, 1.58, -0.115), 0.018, 0.014, "steel", 8)
    b.cylinder((0.27, 1.58, -0.115), (0.285, 2.06, -0.135), 0.012, 0.007, "steel", 8)
    b.ellipsoid((0.285, 2.08, -0.135), (0.020, 0.030, 0.020), "brass", 7, 4)
    # Desk clutter: logbook, folded map, pencil, mug, morse key and shell casing.
    b.box((-0.33, 0.502, 0.17), (0.20, 0.028, 0.15), "canvas")
    b.box((-0.33, 0.520, 0.17), (0.20, 0.012, 0.15), "canvas_dark")
    b.box((-0.33, 0.527, 0.17), (0.16, 0.010, 0.12), "cloth_white")
    b.box((0.20, 0.499, -0.17), (0.28, 0.018, 0.20), "cloth_olive", basis_from_euler(0.0, 8.0, 0.0))
    b.box((0.20, 0.512, -0.17), (0.22, 0.010, 0.15), "canvas", basis_from_euler(0.0, -6.0, 0.0))
    b.cylinder((0.08, 0.508, 0.23), (0.20, 0.512, 0.22), 0.008, 0.008, "wood_light", 6)
    b.cylinder((0.35, 0.49, 0.22), (0.35, 0.60, 0.22), 0.044, 0.048, "steel", 12)
    b.ring((0.35, 0.585, 0.22), (0.35, 0.610, 0.22), 0.050, 0.044, "steel_dark", 12)
    b.cylinder((0.35, 0.590, 0.22), (0.35, 0.601, 0.22), 0.041, 0.041, "glass_dark", 12)
    b.cylinder((0.35, 0.560, 0.22), (0.35, 0.610, 0.22), 0.018, 0.018, "steel", 6)
    b.box((0.10, 0.500, 0.14), (0.14, 0.030, 0.08), "steel_dark")
    b.cylinder((0.08, 0.515, 0.14), (0.08, 0.555, 0.14), 0.012, 0.010, "brass", 6)
    b.ellipsoid((0.13, 0.535, 0.14), (0.030, 0.018, 0.026), "brass", 7, 4)
    b.cylinder((-0.14, 0.492, 0.23), (-0.14, 0.520, 0.23), 0.020, 0.018, "brass", 8)
    b.cylinder((0.06, 0.505, -0.27), (0.06, 0.560, -0.27), 0.030, 0.028, "steel_dark", 8)


def _prop_flagpole(b: ObjBuilder) -> None:
    # Flag pole with stepped stone plinth, tapered timber mast, brass fittings and halyard, height ~3.05.
    for i in range(8):
        ang = math.radians(i * 45.0 + 22.5)
        mat = "rock" if i % 2 == 0 else "rock_dark"
        b.box((math.cos(ang) * 0.30, 0.08, math.sin(ang) * 0.30), (0.28, 0.16, 0.18), mat,
              basis_from_euler(0.0, -math.degrees(ang) + 90.0, 0.0))
    b.cylinder((0.0, 0.05, 0.0), (0.0, 0.17, 0.0), 0.34, 0.31, "rock", 14)
    b.cylinder((0.0, 0.17, 0.0), (0.0, 0.25, 0.0), 0.25, 0.21, "rock_dark", 14)
    b.cylinder((0.0, 0.24, 0.0), (0.0, 0.40, 0.0), 0.17, 0.14, "stone", 12)
    b.ring((0.0, 0.44, 0.0), (0.0, 0.62, 0.0), 0.135, 0.095, "steel_dark", 14)
    b.cylinder((0.0, 0.58, 0.0), (0.0, 0.70, 0.0), 0.125, 0.115, "steel_dark", 14)
    # Tapered wooden mast with iron bands and cleat.
    b.cylinder((0.0, 0.66, 0.0), (0.0, 2.92, 0.0), 0.066, 0.040, "wood", 12)
    for y in (1.02, 1.72, 2.42):
        b.ring((0.0, y, 0.0), (0.0, y + 0.055, 0.0), 0.070 - y * 0.008, 0.055 - y * 0.006, "steel_dark", 12)
    b.box((0.085, 0.98, 0.0), (0.12, 0.050, 0.050), "steel_dark")
    b.cylinder((0.11, 0.98, -0.06), (0.11, 0.98, 0.06), 0.018, 0.018, "brass", 8)
    b.box((0.095, 0.94, 0.0), (0.030, 0.060, 0.050), "brass")
    # Halyard rope running down the pole with a loop.
    b.cylinder((0.085, 2.80, 0.0), (0.098, 0.72, 0.02), 0.014, 0.014, "canvas", 6)
    b.cylinder((-0.02, 2.86, 0.0), (0.085, 2.80, 0.0), 0.015, 0.014, "canvas", 6)
    # Brass finial collar, ball and spear tip.
    b.ring((0.0, 2.90, 0.0), (0.0, 2.97, 0.0), 0.062, 0.034, "brass", 12)
    b.cylinder((0.0, 2.95, 0.0), (0.0, 3.03, 0.0), 0.048, 0.038, "brass", 12)
    b.ellipsoid((0.0, 3.08, 0.0), (0.062, 0.070, 0.062), "brass", 12, 7)
    b.cylinder((0.0, 3.14, 0.0), (0.0, 3.26, 0.0), 0.022, 0.004, "brass", 8)
    b.ring((0.0, 3.12, 0.0), (0.0, 3.16, 0.0), 0.032, 0.020, "brass", 10)
    # Stacked ammo crate and coiled rope at the base.
    b.box_beveled((0.36, 0.16, 0.26), (0.42, 0.30, 0.36), "wood", 0.014)
    b.box((0.36, 0.325, 0.26), (0.45, 0.04, 0.39), "wood_dark")
    for sx in (-0.20, 0.20):
        b.box((0.36 + sx, 0.16, 0.445), (0.045, 0.28, 0.02), "wood_dark")
    b.box((0.36, 0.16, 0.448), (0.16, 0.08, 0.014), "canvas")
    b.ring((-0.34, 0.04, 0.26), (-0.34, 0.13, 0.26), 0.16, 0.09, "canvas_dark", 12)
    b.ring((-0.34, 0.10, 0.26), (-0.34, 0.19, 0.26), 0.13, 0.075, "canvas_dark", 12)
    b.ellipsoid((0.0, 0.03, 0.38), (0.20, 0.05, 0.12), "grass", 8, 4)


def _prop_flag(b: ObjBuilder) -> None:
    # Cloth flag hinged at its left edge (x=0), centred on y=0, extending +X with wind ripple.
    cols, rows = 12, 5
    width, height = 1.10, 0.58
    grid = []
    for r in range(rows + 1):
        row = []
        for c in range(cols + 1):
            u = c / cols
            v = r / rows
            x = u * width
            taper = 1.0 - 0.07 * u
            y = (v - 0.5) * height * taper + math.sin(u * 6.4 + v * 1.5) * 0.012 * u
            z = (
                math.sin(u * math.pi * 2.4 + v * 0.9) * 0.085 * u
                + math.sin(u * 5.0 + v * 1.5) * 0.024
                + math.sin(v * math.pi * 3.0 + u * 4.0) * 0.012
            )
            row.append((x, y, z))
        grid.append(row)

    def mat_for(c: int, r: int) -> str:
        if r == 0:
            return "cloth_red"
        if 3 <= c <= 5 and 1 <= r <= 3:
            return "cloth_white"
        if r == rows - 1:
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
    # Reinforced hem strip and hanging tassel/frayed corners.
    for r in range(rows):
        b.cylinder((0.0, grid[r][0][1], 0.0), (0.0, grid[r + 1][0][1], 0.0), 0.025, 0.025, "canvas", 8)
        b.ring((0.0, grid[r][0][1] + 0.01, 0.0), (0.0, grid[r + 1][0][1] - 0.01, 0.0), 0.032, 0.024, "canvas_dark", 8, caps=False)
    for k in range(4):
        u = 0.97
        x = u * width
        y = -height * 0.46 + k * 0.035
        b.cylinder((x, y, 0.02), (x + 0.035, y - 0.05, 0.04), 0.008, 0.004, "cloth_olive", 5)


def _prop_beacon(b: ObjBuilder) -> None:
    # Extraction beacon: braced tripod mast, equipment case, armoured lamp cage, dish and cable drum.
    for ang in (0, 120, 240):
        a = math.radians(ang)
        foot = (math.cos(a) * 0.56, 0.0, math.sin(a) * 0.56)
        knee = (math.cos(a) * 0.32, 0.50, math.sin(a) * 0.32)
        b.beam(foot, knee, 0.075, 0.075, 0.062, 0.062, "steel_dark")
        b.beam(knee, (0.0, 0.96, 0.0), 0.062, 0.062, 0.050, 0.050, "steel_dark")
        b.box((foot[0], 0.055, foot[2]), (0.18, 0.11, 0.18), "steel_dark")
        b.cylinder((foot[0], 0.02, foot[2]), (foot[0], 0.18, foot[2]), 0.032, 0.020, "metal_rust", 8)
        b.box((knee[0], 0.50, knee[2]), (0.10, 0.08, 0.10), "steel")
    b.ring((0.0, 0.56, 0.0), (0.0, 0.62, 0.0), 0.30, 0.26, "steel", 16, caps=False)
    # Equipment case with lid, latches, hinges and stencilled label.
    b.box_beveled((0.0, 0.37, 0.0), (0.54, 0.36, 0.46), "barrel_green", 0.020)
    b.box((0.0, 0.572, 0.0), (0.57, 0.045, 0.49), "steel")
    b.box((0.0, 0.596, 0.0), (0.48, 0.022, 0.40), "barrel_green")
    b.box((0.0, 0.36, 0.236), (0.22, 0.10, 0.014), "canvas")
    b.box((0.0, 0.36, 0.246), (0.15, 0.030, 0.008), "uniform_ally_dark")
    for sx in (-0.20, 0.20):
        b.box((sx, 0.50, 0.245), (0.050, 0.070, 0.022), "steel_dark")
        b.box((sx, 0.50, 0.258), (0.024, 0.034, 0.010), "brass")
        b.cylinder((sx, 0.585, -0.243), (sx, 0.585, -0.225), 0.018, 0.018, "steel_dark", 8)
    b.beam((-0.16, 0.615, 0.0), (0.16, 0.615, 0.0), 0.028, 0.022, 0.028, 0.022, "steel_dark")
    for sx in (-0.15, 0.15):
        b.beam((sx, 0.59, 0.0), (sx, 0.615, 0.0), 0.022, 0.022, 0.022, 0.022, "steel_dark")
    # Control panel on the front with meter, toggle switches and indicator lamp.
    b.box((0.0, 0.40, 0.238), (0.22, 0.12, 0.030), "steel_dark")
    b.box((-0.05, 0.42, 0.258), (0.090, 0.060, 0.012), "lens_amber")
    b.box((-0.05, 0.42, 0.266), (0.070, 0.040, 0.008), "glass_dark")
    for i in range(3):
        b.cylinder((0.03 + i * 0.035, 0.41, 0.255), (0.03 + i * 0.035, 0.41, 0.278), 0.012, 0.010, "brass", 8)
    b.ellipsoid((0.08, 0.36, 0.262), (0.016, 0.016, 0.012), "lamp_green", 7, 4)
    # Mast, base collar, clamps, signal lamp cage and green lens.
    b.cylinder((0.0, 0.60, 0.0), (0.0, 0.86, 0.0), 0.105, 0.090, "steel_dark", 14)
    b.ring((0.0, 0.62, 0.0), (0.0, 0.68, 0.0), 0.125, 0.095, "steel", 14)
    b.cylinder((0.0, 0.86, 0.0), (0.0, 1.30, 0.0), 0.070, 0.062, "steel", 12)
    for y in (0.98, 1.16, 1.34):
        b.ring((0.0, y, 0.0), (0.0, y + 0.045, 0.0), 0.080, 0.060, "steel_dark", 12)
    b.cylinder((0.0, 1.30, 0.0), (0.0, 1.44, 0.0), 0.11, 0.15, "steel_dark", 14)
    b.cylinder((0.0, 1.44, 0.0), (0.0, 1.72, 0.0), 0.150, 0.150, "steel_dark", 14, caps=False)
    for i in range(8):
        a = math.radians(i * 45.0)
        b.beam((math.cos(a) * 0.155, 1.42, math.sin(a) * 0.155), (math.cos(a) * 0.155, 1.74, math.sin(a) * 0.155),
               0.022, 0.022, 0.022, 0.022, "steel")
    b.ring((0.0, 1.44, 0.0), (0.0, 1.50, 0.0), 0.166, 0.148, "steel", 14)
    b.ring((0.0, 1.68, 0.0), (0.0, 1.74, 0.0), 0.166, 0.148, "steel", 14)
    b.ellipsoid((0.0, 1.58, 0.0), (0.130, 0.155, 0.130), "lamp_green", 14, 9)
    b.cylinder((0.0, 1.73, 0.0), (0.0, 1.82, 0.0), 0.17, 0.055, "steel_dark", 14)
    b.cylinder((0.0, 1.82, 0.0), (0.0, 2.14, 0.0), 0.024, 0.014, "steel", 8)
    b.cylinder((0.0, 2.14, 0.0), (0.0, 2.30, 0.0), 0.016, 0.008, "steel_light", 8)
    # Red warning lamp at the mast head.
    b.ring((0.0, 2.26, 0.0), (0.0, 2.32, 0.0), 0.045, 0.020, "steel_dark", 10)
    b.ellipsoid((0.0, 2.36, 0.0), (0.042, 0.052, 0.042), "lamp_red", 9, 6)
    # Rotating radar dish with feed horn and support struts.
    b.cylinder((0.22, 1.20, 0.0), (0.42, 1.30, 0.0), 0.032, 0.030, "steel_dark", 8)
    b.box((0.44, 1.32, 0.0), (0.08, 0.08, 0.08), "steel")
    with b.placed((0.58, 1.40, 0.0)):
        b2 = basis_from_euler(0.0, 0.0, 24.0)
        b.cylinder((0.0, -0.07, 0.0), (0.0, 0.0, 0.0), 0.21, 0.26, "steel_light", 16)
        b.cylinder((0.0, 0.0, 0.0), (0.0, 0.05, 0.0), 0.26, 0.235, "steel_dark", 16)
        b.cylinder((0.0, 0.05, 0.0), (0.0, 0.24, 0.0), 0.014, 0.010, "steel", 6)
        b.ellipsoid((0.0, 0.255, 0.0), (0.040, 0.040, 0.040), "brass", 8, 5)
        for k in range(3):
            ang = math.radians(k * 120.0 + 30.0)
            b.beam((math.cos(ang) * 0.17, 0.02, math.sin(ang) * 0.17), (0.0, 0.24, 0.0), 0.014, 0.014, 0.010, 0.010, "steel_dark")
        for k in range(8):
            ang = math.radians(k * 45.0)
            b.box((math.cos(ang) * 0.24, -0.03, math.sin(ang) * 0.24), (0.032, 0.020, 0.032), "steel_dark",
                  basis_from_euler(0.0, -math.degrees(ang), 0.0))
    # Cable drum, sandbags, spare battery and ground mat around the base.
    _sandbag_ellipsoid(b, (-0.54, 0.15, 0.52), (0.30, 0.13, 0.22), "sandbag", 12.0)
    _sandbag_ellipsoid(b, (-0.16, 0.15, 0.64), (0.29, 0.13, 0.22), "sandbag_dark", -8.0)
    _sandbag_ellipsoid(b, (0.58, 0.15, 0.48), (0.28, 0.13, 0.21), "sandbag", 5.0)
    b.cylinder((0.50, 0.15, 0.42), (0.82, 0.15, 0.42), 0.080, 0.080, "leather_dark", 12)
    for sx in (0.80, 0.86):
        b.cylinder((sx, 0.42, 0.42), (sx + 0.02, 0.42, 0.42), 0.20, 0.20, "wood_dark", 14)
        b.ring((sx + 0.02, 0.42, 0.42), (sx + 0.06, 0.42, 0.42), 0.205, 0.12, "wood", 14)
    b.cylinder((0.79, 0.42, 0.42), (0.87, 0.42, 0.42), 0.11, 0.11, "steel_dark", 12)
    b.cylinder((0.25, 0.16, 0.0), (0.43, 0.18, 0.31), 0.018, 0.018, "leather_dark", 6)
    b.box((-0.34, 0.18, -0.50), (0.32, 0.26, 0.22), "barrel_green")
    b.box((-0.34, 0.32, -0.50), (0.35, 0.030, 0.25), "steel_dark")
    b.box((0.22, 0.12, -0.46), (0.34, 0.20, 0.24), "canvas_dark", basis_from_euler(0.0, 14.0, 0.0))


def _prop_pine_tree(b: ObjBuilder) -> None:
    # Layered spruce/pine: buttressed roots, tapering bark trunk, drooping jagged bough tiers.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.34, 0.0), 0.25, 0.16, "rock_dark", 10)
    for i in range(5):
        ang = math.radians(i * 72.0 + 18.0)
        b.beam((math.cos(ang) * 0.14, 0.30, math.sin(ang) * 0.14), (math.cos(ang) * 0.50, 0.0, math.sin(ang) * 0.50),
               0.11, 0.10, 0.045, 0.035, "bark", (0.0, 1.0, 0.0))
    b.cylinder((0.0, 0.10, 0.0), (0.0, 1.55, 0.0), 0.185, 0.105, "bark", 12)
    b.cylinder((0.0, 1.50, 0.0), (0.0, 4.20, 0.0), 0.108, 0.022, "bark", 10)
    for y_bark, r_bark in ((0.55, 0.155), (1.05, 0.132), (2.0, 0.094), (2.9, 0.072)):
        b.cylinder((0.0, y_bark, 0.0), (0.0, y_bark + 0.08, 0.0), r_bark, r_bark * 0.92, "bark", 10)
    tiers = (
        (1.38, 1.16, 1.62, 0.05, -0.04, "pine_dark"),
        (2.02, 1.00, 1.48, -0.04, 0.05, "pine"),
        (2.62, 0.84, 1.36, 0.05, 0.02, "pine_dark"),
        (3.20, 0.64, 1.24, -0.03, -0.03, "pine"),
        (3.74, 0.44, 1.02, 0.02, 0.02, "pine_dark"),
        (4.08, 0.25, 0.62, 0.0, 0.0, "pine"),
    )
    for i, (y, r, h, x, z, mat) in enumerate(tiers):
        with b.placed((x, y, z), i * 17.0):
            sides = 12
            apex = (0.0, h, 0.0)
            rim: List[Vec3] = []
            droop: List[Vec3] = []
            mid: List[Vec3] = []
            upper: List[Vec3] = []
            for s in range(sides):
                a = 2.0 * math.pi * s / sides
                jag = 1.0 + 0.13 * math.sin(a * 5.0 + i) + 0.07 * math.cos(a * 3.0 + i * 2.0)
                rr = r * jag
                rim.append((math.cos(a) * rr, -0.045 * (1 if s % 2 else 0), math.sin(a) * rr))
                droop.append((math.cos(a) * rr * 0.82, -0.16, math.sin(a) * rr * 0.82))
                mid.append((math.cos(a) * rr * 0.58, h * 0.44, math.sin(a) * rr * 0.58))
                upper.append((math.cos(a) * rr * 0.32, h * 0.74, math.sin(a) * rr * 0.32))
            for s in range(sides):
                t = (s + 1) % sides
                out = (rim[s][0], 0.35, rim[s][2])
                alt = mat if (s + i) % 3 != 0 else ("pine" if mat == "pine_dark" else "pine_dark")
                # Drooping needle skirt, outer rim, sloping bough faces and underside.
                b.tri(droop[s], droop[t], rim[t], alt, (rim[s][0], -0.1, rim[s][2]))
                b.tri(droop[s], rim[t], rim[s], alt, (rim[s][0], 0.25, rim[s][2]))
                b.tri(rim[s], rim[t], mid[t], mat, out)
                b.tri(rim[s], mid[t], mid[s], mat, out)
                b.tri(mid[s], mid[t], upper[t], alt, (mid[s][0], 0.5, mid[s][2]))
                b.tri(mid[s], upper[t], upper[s], alt, (mid[s][0], 0.6, mid[s][2]))
                b.tri(upper[s], upper[t], apex, mat, (upper[s][0], 0.7, upper[s][2]))
                b.tri(rim[t], rim[s], (0.0, h * 0.16, 0.0), "pine_dark", (rim[s][0], -0.65, rim[s][2]))
    # Bare lower branch stubs and roots / rocks at the base.
    for i in range(4):
        ang = math.radians(i * 90.0 + 35.0)
        p0 = (math.cos(ang) * 0.12, 0.85 + i * 0.07, math.sin(ang) * 0.12)
        p1 = (math.cos(ang) * 0.46, 0.92 + i * 0.08, math.sin(ang) * 0.46)
        p2 = (math.cos(ang + 0.4) * 0.58, 0.80 + i * 0.07, math.sin(ang + 0.4) * 0.58)
        b.beam(p0, p1, 0.045, 0.040, 0.026, 0.024, "bark", (0.0, 1.0, 0.0))
        b.beam(p1, p2, 0.024, 0.022, 0.010, 0.010, "bark", (0.0, 1.0, 0.0))
    b.faceted_rock((0.48, 0.11, 0.30), (0.22, 0.13, 0.17), "rock", 3, 8, 4)
    b.faceted_rock((-0.42, 0.09, -0.36), (0.17, 0.11, 0.15), "rock_dark", 7, 7, 4)
    b.ellipsoid((0.20, 0.05, 0.52), (0.26, 0.06, 0.18), "grass", 8, 4)
    b.ellipsoid((-0.24, 0.05, 0.46), (0.22, 0.06, 0.16), "grass", 8, 4)


def _prop_village_house(b: ObjBuilder) -> None:
    # Damaged two-storey village house: masonry plinth, half-timbered plaster walls, tiled roof,
    # chimney, shuttered windows, panelled door and shell damage. Footprint ~5.2 x 4.3, ridge ~4.9.
    b.box((0.0, 0.17, 0.0), (5.2, 0.34, 4.25), "rock")
    _stone_band_x(b, -2.60, 2.60, 2.11, 0.10, 0.26, 0.22, 9, 1, "rock", "rock_dark")
    _stone_band_x(b, -2.60, 2.60, -2.11, 0.10, 0.26, 0.22, 9, 4, "rock_dark", "rock")
    _stone_band_z(b, -2.08, 2.08, 2.58, 0.10, 0.26, 0.22, 7, 2, "rock", "rock_dark")
    _stone_band_z(b, -2.08, 2.08, -2.58, 0.10, 0.26, 0.22, 7, 6, "rock_dark", "rock")
    b.box((0.0, 0.39, 0.0), (5.02, 0.09, 4.08), "rock_dark")
    # Main plaster wall block and corner posts.
    b.box((0.0, 1.66, 0.0), (4.80, 2.46, 3.80), "plaster")
    b.box((0.0, 0.52, 0.0), (4.86, 0.12, 3.86), "rock_dark")
    for sx in (-2.38, 2.38):
        for sz in (-1.88, 1.88):
            b.box((sx, 1.67, sz), (0.19, 2.46, 0.19), "wood_dark")
            b.box((sx, 2.82, sz), (0.23, 0.12, 0.23), "steel_dark")
    # Floor-level, mid-storey and eave timber bands around the walls.
    for sz in (-1.93, 1.93):
        for y, h in ((0.66, 0.11), (2.20, 0.10), (2.84, 0.15)):
            b.box((0.0, y, sz), (4.90, h, 0.11), "wood_dark")
    for sx in (-2.44, 2.44):
        for y, h in ((0.66, 0.10), (2.20, 0.10), (2.84, 0.15)):
            b.box((sx, y, 0.0), (0.11, h, 3.88), "wood_dark")
    # Vertical studs and diagonal braces on front/rear/side walls (framing around openings).
    for sz in (-1.935, 1.935):
        for sx in (-2.04, -0.59, 0.62, 1.98):
            b.box((sx, 1.74, sz), (0.105, 2.10, 0.105), "wood_dark")
        for side in (-1.0, 1.0):
            b.beam((side * 2.28, 0.72, sz), (side * 1.86, 2.16, sz), 0.085, 0.095, 0.085, 0.095, "wood_dark", (0.0, 0.0, 1.0))
            b.beam((side * 0.50, 0.72, sz), (side * 0.78, 1.20, sz), 0.075, 0.085, 0.075, 0.085, "wood_dark", (0.0, 0.0, 1.0))
    for sx in (-2.425, 2.425):
        for sz in (-1.20, 0.0, 1.20):
            b.box((sx, 1.72, sz), (0.10, 2.08, 0.10), "wood_dark")
        b.beam((sx, 0.72, -1.82), (sx, 2.14, -1.38), 0.075, 0.085, 0.075, 0.085, "wood_dark", (1.0, 0.0, 0.0))
    # Exposed brickwork and plaster loss patches on front, rear and side walls.
    b.box((-2.05, 0.90, 1.925), (0.42, 0.46, 0.035), "brick_dark", basis_from_euler(0.0, 0.0, 3.0))
    b.box((-1.86, 1.26, 1.932), (0.28, 0.22, 0.028), "brick")
    b.box((2.10, 2.46, 1.928), (0.46, 0.34, 0.030), "plaster_dark", basis_from_euler(0.0, 0.0, -4.0))
    b.box((0.62, 2.50, 1.932), (0.28, 0.24, 0.028), "brick")
    b.box((-0.72, 2.57, 1.932), (0.30, 0.18, 0.028), "charred")
    b.box((1.96, 0.88, 1.928), (0.36, 0.40, 0.032), "brick_dark")
    for i in range(4):
        b.box((1.96, 0.72 + i * 0.105, 1.948), (0.38, 0.028, 0.018), "brick_dark")
    b.box((-0.90, 1.42, -1.925), (0.62, 0.52, 0.036), "brick", basis_from_euler(0.0, 0.0, -2.0))
    b.box((0.86, 1.44, -1.925), (0.72, 0.66, 0.036), "brick_dark", basis_from_euler(0.0, 0.0, 2.0))
    for i in range(5):
        b.box((0.86, 1.20 + i * 0.11, -1.946), (0.76, 0.028, 0.018), "brick_dark")
    b.box((1.10, 2.02, -1.932), (0.56, 0.24, 0.038), "charred")
    b.box((-2.425, 1.42, 0.92), (0.06, 1.34, 1.48), "brick")
    for i in range(6):
        b.box((-2.46, 0.86 + i * 0.22, 0.92), (0.03, 0.036, 1.38), "rock_dark")
    b.box((-2.43, 2.30, 0.36), (0.07, 0.42, 0.56), "plaster_dark")
    b.box((2.425, 1.90, -0.20), (0.06, 0.46, 0.62), "plaster_dark", basis_from_euler(0.0, 0.0, 3.0))
    # Front (+Z) door: stone step, timber frame, lintel, panelled door, knob and hinges.
    b.box((1.22, 1.38, 1.94), (1.20, 2.06, 0.11), "wood_dark")
    b.box((1.22, 2.44, 1.95), (1.34, 0.16, 0.16), "stone")
    for sx in (0.64, 1.80):
        b.box((sx, 1.36, 1.975), (0.11, 2.02, 0.15), "stone_dark")
    b.box((1.22, 1.36, 1.985), (0.94, 1.82, 0.06), "wood")
    for i in range(4):
        b.box((1.22, 0.66 + i * 0.44, 2.022), (0.72, 0.38, 0.025), "wood_dark")
    b.box((1.22, 2.16, 2.024), (0.76, 0.12, 0.032), "wood_dark")
    b.ellipsoid((1.58, 1.36, 2.04), (0.046, 0.046, 0.032), "brass", 8, 5)
    b.box((1.58, 1.33, 2.062), (0.016, 0.08, 0.014), "brass")
    for sy in (0.88, 1.84):
        b.box((0.79, sy, 2.035), (0.10, 0.11, 0.03), "steel_dark")
    b.box((1.22, 0.54, 2.032), (0.90, 0.045, 0.04), "steel_dark")
    b.box((1.22, 0.105, 2.26), (1.40, 0.19, 0.66), "rock")
    b.box((1.22, 0.020, 2.60), (1.62, 0.11, 0.44), "rock_dark")
    # Front windows: stone sills/lintels, frames, dark glass, muntins and panelled shutters.
    for wx, ww, wh in ((-1.40, 1.18, 1.34), (0.0, 0.92, 1.26)):
        b.box((wx, 1.72, 1.94), (ww + 0.14, wh + 0.14, 0.09), "wood_dark")
        b.box((wx, 1.72, 1.985), (ww, wh, 0.05), "glass_dark")
        b.box((wx, 1.72, 2.02), (0.055, wh, 0.03), "wood")
        for wy in (1.72 - wh * 0.25, 1.72 + wh * 0.25):
            if abs(wy - 1.72) > 0.1:
                b.box((wx, wy, 2.02), (ww, 0.045, 0.03), "wood")
        b.box((wx, 1.72, 2.02), (ww, 0.055, 0.03), "wood")
        b.box((wx, 1.72 - wh * 0.5 - 0.06, 2.02), (ww + 0.30, 0.09, 0.20), "stone")
        b.box((wx, 1.72 + wh * 0.5 + 0.07, 1.97), (ww + 0.26, 0.12, 0.12), "stone_dark")
        for side in (-1.0, 1.0):
            sx = wx + side * (ww * 0.5 + 0.30)
            b.box((sx, 1.72, 1.975), (0.32, wh + 0.08, 0.075), "wood_dark")
            for k in range(4):
                b.box((sx, 1.72 - wh * 0.32 + k * wh * 0.21, 2.018), (0.24, wh * 0.15, 0.022), "wood")
            for sy in (1.72 - wh * 0.34, 1.72 + wh * 0.34):
                b.box((sx - side * 0.16, sy, 2.025), (0.055, 0.11, 0.026), "steel_dark")
    # Flower box with muted greenery under the left front window.
    b.box((-1.40, 0.96, 2.10), (1.05, 0.16, 0.22), "wood")
    b.box((-1.40, 1.045, 2.10), (0.98, 0.035, 0.18), "earth_dark")
    for i in range(5):
        b.ellipsoid((-1.76 + i * 0.18, 1.10, 2.10), (0.11, 0.09, 0.10), "grass" if i % 2 else "pine", 7, 4)
    # Attic window in the front gable with frame and cross muntins.
    b.box((0.0, 3.56, 1.94), (0.72, 0.84, 0.09), "wood_dark")
    b.box((0.0, 3.56, 1.99), (0.52, 0.62, 0.05), "glass_dark")
    b.box((0.0, 3.56, 2.03), (0.05, 0.62, 0.03), "wood")
    b.box((0.0, 3.56, 2.03), (0.52, 0.05, 0.03), "wood")
    b.box((0.0, 3.12, 2.01), (0.86, 0.09, 0.16), "wood")
    # Gable triangles, king post, collar beam, rafters and damaged rear gable patch.
    for sz in (-1.89, 1.89):
        out = (0.0, 0.0, 1.0 if sz > 0.0 else -1.0)
        b.tri((-2.40, 2.86, sz), (2.40, 2.86, sz), (0.0, 4.66, sz), "plaster", out)
        zf = sz + 0.07 * (1.0 if sz > 0.0 else -1.0)
        b.beam((-2.30, 2.94, zf), (0.0, 4.72, zf), 0.11, 0.11, 0.11, 0.11, "wood_dark", (0.0, 0.0, 1.0))
        b.beam((2.30, 2.94, zf), (0.0, 4.72, zf), 0.11, 0.11, 0.11, 0.11, "wood_dark", (0.0, 0.0, 1.0))
        b.box((0.0, 3.78, zf), (0.12, 1.78, 0.09), "wood_dark")
        b.box((0.0, 3.22, zf), (4.55, 0.10, 0.09), "wood_dark")
        for side in (-1.0, 1.0):
            b.beam((side * 1.72, 2.94, zf), (side * 0.78, 3.74, zf), 0.075, 0.085, 0.075, 0.085, "wood_dark", (0.0, 0.0, 1.0))
            b.beam((side * 0.74, 3.76, zf), (side * 0.26, 4.36, zf), 0.075, 0.085, 0.075, 0.085, "wood_dark", (0.0, 0.0, 1.0))
        if sz < 0:
            b.box((-1.18, 3.44, zf - 0.04), (0.72, 0.52, 0.04), "brick_dark", basis_from_euler(0.0, 0.0, 5.0))
            b.box((-0.86, 3.72, zf - 0.05), (0.44, 0.30, 0.04), "charred")
            b.box((1.22, 3.36, zf - 0.03), (0.56, 0.42, 0.035), "plaster_dark")
    # Tiled roof with ridge tiles, damaged corner and exposed rafters.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 1.28, 3.86, 3.05, 4.62, 36.0, 9)
    b.cylinder((0.0, 4.82, -2.28), (0.0, 4.82, 2.28), 0.095, 0.095, "roof_dark", 12)
    for i in range(12):
        z = -2.14 + i * 0.39
        b.box((0.0, 4.88, z), (0.24, 0.085, 0.32), "roof" if i % 3 else "roof_dark")
    for i in range(8):
        z = -2.02 + i * 0.58
        for side in (-1.0, 1.0):
            b.beam((0.0, 4.72, z), (side * 2.44, 2.96, z), 0.075, 0.095, 0.070, 0.090, "wood_dark")
    # Chimney with stepped brick shoulders, flashing, cap, soot and clay pot.
    b.box((-1.55, 4.18, -1.05), (0.58, 1.94, 0.58), "brick")
    b.box((-1.55, 4.52, -1.05), (0.63, 0.08, 0.63), "brick_dark")
    b.box((-1.55, 4.98, -1.05), (0.70, 0.16, 0.70), "brick_dark")
    b.box((-1.55, 5.10, -1.05), (0.80, 0.10, 0.80), "rock_dark")
    b.cylinder((-1.55, 5.15, -1.05), (-1.55, 5.46, -1.05), 0.145, 0.125, "brick_dark", 12)
    b.ring((-1.55, 5.44, -1.05), (-1.55, 5.50, -1.05), 0.150, 0.105, "brick", 12)
    b.box((-1.55, 4.82, -0.76), (0.66, 0.045, 0.05), "steel_dark")
    b.box((-1.55, 5.34, -0.90), (0.26, 0.22, 0.02), "charred", basis_from_euler(0.0, 0.0, 8.0))
    for i in range(5):
        b.box((-1.55, 3.48 + i * 0.28, -1.05), (0.60, 0.032, 0.60), "brick_dark")
    # Side (+X) windows: two with frames, muntins, sills, lintels and opened shutters.
    for wz in (-0.95, 0.95):
        b.box((2.41, 1.68, wz), (0.09, 1.30, 1.07), "wood_dark")
        b.box((2.45, 1.68, wz), (0.05, 1.04, 0.84), "glass_dark")
        b.box((2.48, 1.68, wz), (0.03, 1.04, 0.055), "wood")
        b.box((2.48, 1.68, wz), (0.03, 0.055, 0.84), "wood")
        b.box((2.50, 1.04, wz), (0.18, 0.08, 1.24), "stone")
        b.box((2.46, 2.37, wz), (0.12, 0.12, 1.20), "stone_dark")
        b.box((2.455, 1.68, wz + 0.68), (0.07, 1.28, 0.34), "wood_dark")
        b.box((2.455, 1.68, wz - 0.68), (0.07, 1.28, 0.34), "wood_dark")
        for sy in (1.32, 1.68, 2.04):
            b.box((2.50, sy, wz + 0.68), (0.028, 0.045, 0.28), "wood")
            b.box((2.50, sy, wz - 0.68), (0.028, 0.045, 0.28), "wood")
    # West (-X) side window and damaged brick panel below another window opening.
    b.box((-2.41, 1.68, -0.85), (0.09, 1.30, 1.07), "wood_dark")
    b.box((-2.45, 1.68, -0.85), (0.05, 1.04, 0.84), "glass_dark")
    b.box((-2.48, 1.68, -0.85), (0.03, 1.04, 0.055), "wood")
    b.box((-2.48, 1.68, -0.85), (0.03, 0.055, 0.84), "wood")
    b.box((-2.50, 1.04, -0.85), (0.18, 0.08, 1.24), "stone")
    b.box((-2.46, 1.68, 0.20), (0.10, 1.32, 0.34), "wood_dark")
    b.box((-2.46, 1.68, 0.90), (0.10, 1.32, 1.48), "brick")
    for i in range(6):
        b.box((-2.46, 1.08 + i * 0.22, 0.90), (0.12, 0.036, 1.40), "brick_dark")
    b.box((-2.465, 2.40, 0.90), (0.16, 0.12, 1.56), "stone_dark")
    # Rear window with shutters, scorched plaster and exposed brick.
    b.box((-1.28, 1.70, -1.94), (1.20, 1.34, 0.09), "wood_dark")
    b.box((-1.28, 1.70, -1.99), (0.96, 1.10, 0.05), "glass_dark")
    b.box((-1.28, 1.70, -2.03), (0.06, 1.10, 0.03), "wood")
    b.box((-1.28, 1.70, -2.03), (0.96, 0.06, 0.03), "wood")
    b.box((-1.28, 1.00, -2.02), (1.20, 0.08, 0.20), "stone")
    for side in (-1.0, 1.0):
        b.box((-1.28 + side * 0.78, 1.70, -1.975), (0.30, 1.28, 0.07), "wood_dark")
        for k in range(3):
            b.box((-1.28 + side * 0.78, 1.34 + k * 0.36, -2.018), (0.23, 0.06, 0.02), "wood")
    b.box((0.72, 1.42, -1.93), (1.35, 1.35, 0.07), "brick_dark")
    b.box((1.05, 1.94, -1.97), (0.58, 0.22, 0.04), "charred")
    # Collapsed roof corner rafters, fallen beams, rubble and roof tiles at the +X eave.
    b.beam((2.25, 2.96, 1.55), (2.95, 2.36, 1.85), 0.10, 0.14, 0.075, 0.11, "wood_dark")
    b.beam((2.55, 3.20, 1.20), (3.10, 2.70, 1.45), 0.09, 0.11, 0.065, 0.085, "charred")
    b.box((2.78, 2.42, 2.05), (0.66, 0.10, 0.16), "roof_dark", basis_from_euler(12.0, 24.0, -20.0))
    b.box((2.92, 2.32, 1.72), (0.24, 0.06, 0.18), "roof", basis_from_euler(18.0, -31.0, 14.0))
    b.box((3.14, 2.20, 2.38), (0.20, 0.055, 0.16), "roof", basis_from_euler(9.0, 44.0, -22.0))
    b.box((2.95, 1.08, 2.24), (0.46, 0.18, 1.30), "charred", basis_from_euler(0.0, 0.0, 4.0))
    for pos, radii, mat in (
        ((2.62, 0.15, 2.42), (0.28, 0.13, 0.22), "brick_dark"),
        ((3.04, 0.12, 2.60), (0.22, 0.11, 0.18), "rock"),
        ((2.42, 0.10, 2.74), (0.18, 0.09, 0.15), "brick"),
        ((3.22, 0.09, 2.12), (0.18, 0.09, 0.14), "plaster_dark"),
        ((2.16, 0.10, 2.58), (0.16, 0.09, 0.14), "roof_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 5)
    # Rain gutter, downpipe, wall lantern and weathered moss at the plinth.
    b.cylinder((-2.52, 2.98, 2.34), (2.52, 2.98, 2.34), 0.075, 0.075, "steel_dark", 8, caps=False)
    for x in (-2.52, 0.0, 2.52):
        b.box((x, 2.90, 2.34), (0.08, 0.12, 0.12), "steel_dark")
    b.cylinder((2.42, 0.15, 2.34), (2.42, 2.94, 2.34), 0.055, 0.055, "metal_rust", 8)
    b.box((2.42, 0.08, 2.34), (0.14, 0.08, 0.14), "steel_dark")
    b.beam((2.05, 1.92, 1.98), (2.22, 1.92, 2.18), 0.035, 0.035, 0.035, 0.035, "steel_dark")
    b.box((2.22, 1.82, 2.20), (0.12, 0.20, 0.12), "steel_dark")
    b.box((2.22, 1.83, 2.26), (0.085, 0.15, 0.02), "lens_amber")
    for pos, radii, mat in (
        ((-2.30, 0.30, 1.96), (0.30, 0.10, 0.16), "moss"),
        ((-2.44, 0.26, -1.20), (0.22, 0.09, 0.30), "moss"),
        ((1.20, 0.28, 2.20), (0.26, 0.08, 0.12), "moss"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)


def _prop_ruin_wall(b: ObjBuilder) -> None:
    # Shell-damaged brick/plaster wall with a real window opening, jagged crest and rubble.
    b.box((0.0, 0.16, 0.0), (4.64, 0.32, 0.90), "rock_dark")
    _stone_band_x(b, -2.32, 2.32, 0.44, 0.13, 0.26, 0.16, 9, 2, "rock_dark", "rock")
    # Left pier framing a window opening at x -1.46..-0.58, y 1.14..2.10.
    b.box((-1.82, 1.46, 0.0), (0.72, 2.32, 0.66), "brick")
    b.box((-1.02, 0.78, 0.0), (0.86, 0.92, 0.64), "brick_dark")
    b.box((-1.02, 2.38, 0.0), (0.86, 0.56, 0.62), "brick")
    # Brick sill and lintel courses at the opening with pale stone sill.
    b.box((-1.02, 1.11, 0.0), (0.92, 0.11, 0.72), "rock")
    b.box((-1.02, 2.15, 0.0), (0.94, 0.11, 0.70), "brick_dark")
    for i in range(5):
        b.box((-1.36 + i * 0.17, 2.28 + (i % 2) * 0.035, 0.0), (0.155, 0.095, 0.70), "brick" if i % 2 else "brick_dark")
    # Broken stepped crest on the left pier.
    b.box((-1.86, 2.62, 0.0), (0.60, 0.22, 0.60), "brick_dark", basis_from_euler(0.0, 5.0, 4.0))
    b.box((-1.42, 2.72, 0.0), (0.36, 0.18, 0.56), "brick", basis_from_euler(0.0, -4.0, -5.0))
    b.box((-2.08, 2.50, 0.0), (0.28, 0.16, 0.58), "brick", basis_from_euler(0.0, 6.0, 7.0))
    # Plaster remnants on the left pier with exposed laths.
    b.box((-1.82, 1.24, 0.335), (0.64, 0.42, 0.04), "plaster_dark")
    b.box((-1.78, 1.78, 0.338), (0.46, 0.56, 0.035), "plaster", basis_from_euler(0.0, 0.0, -3.0))
    b.box((-1.64, 1.96, 0.360), (0.22, 0.32, 0.03), "plaster_dark", basis_from_euler(0.0, 0.0, 5.0))
    for i in range(4):
        b.box((-2.04 + i * 0.115, 1.02, 0.352), (0.040, 0.52, 0.025), "wood_dark")
    # Right lower broken chunk with plaster remnants and exposed brick ends.
    b.box((1.20, 1.02, 0.0), (1.94, 1.44, 0.64), "brick")
    b.box((1.18, 1.18, 0.330), (1.42, 0.88, 0.045), "plaster_dark")
    b.box((0.72, 1.24, 0.350), (0.50, 0.64, 0.032), "plaster")
    b.box((1.62, 1.42, 0.348), (0.42, 0.46, 0.038), "plaster_dark", basis_from_euler(0.0, 0.0, 4.0))
    b.box((1.72, 1.80, 0.0), (0.58, 0.42, 0.62), "brick_dark", basis_from_euler(0.0, 8.0, -7.0))
    b.box((1.08, 1.84, 0.0), (0.50, 0.34, 0.56), "brick", basis_from_euler(4.0, -5.0, 5.0))
    b.box((2.02, 1.54, 0.0), (0.34, 0.78, 0.58), "brick", basis_from_euler(0.0, 4.0, 10.0))
    b.box((2.30, 1.02, -0.05), (0.26, 1.34, 0.54), "brick_dark", basis_from_euler(0.0, -8.0, -3.0))
    b.box((2.20, 2.06, 0.0), (0.42, 0.28, 0.52), "brick", basis_from_euler(2.0, 10.0, 12.0))
    # Individual bricks and staggered courses along the broken top edges.
    for i in range(6):
        x = -1.96 + i * 0.16
        b.box((x, 2.55 + (i % 3) * 0.075, 0.04), (0.145, 0.105, 0.70), "brick_dark" if i % 2 else "brick",
              basis_from_euler(0.0, 0.0, 3.0 * math.sin(i * 1.4)))
    for i in range(5):
        x = 0.60 + i * 0.17
        b.box((x, 1.96 + (i % 2) * 0.055, 0.02), (0.152, 0.095, 0.60), "brick_dark" if i % 2 == 0 else "brick",
              basis_from_euler(0.0, 0.0, -4.0 * math.sin(i * 1.2)))
    for i in range(4):
        b.box((1.78 + i * 0.14, 2.22 + (i % 2) * 0.04, -0.02), (0.13, 0.09, 0.52), "brick" if i % 2 else "brick_dark",
              basis_from_euler(0.0, 0.0, 6.0))
    # Exposed rebar / iron window bars and broken timber lintel.
    for i in range(3):
        b.cylinder((-1.36 + i * 0.34, 1.16, 0.04), (-1.36 + i * 0.34, 2.10, 0.04), 0.018, 0.016, "steel_dark", 6)
    b.cylinder((-1.44, 1.64, 0.06), (-0.62, 1.64, 0.06), 0.018, 0.016, "steel_dark", 6)
    b.beam((-0.58, 2.10, 0.10), (1.04, 2.50, 0.40), 0.10, 0.13, 0.070, 0.095, "charred")
    b.beam((-0.70, 2.20, -0.12), (-1.42, 2.58, -0.34), 0.09, 0.11, 0.068, 0.08, "wood_dark")
    b.beam((0.58, 0.34, 0.30), (1.12, 1.96, 0.30), 0.075, 0.10, 0.065, 0.085, "charred", (0.0, 0.0, 1.0))
    # Charred ceiling joist stub and plaster fragments leaning at the base.
    b.box((-0.42, 2.62, -0.22), (0.56, 0.10, 0.12), "charred", basis_from_euler(14.0, -18.0, 24.0))
    b.box((0.30, 2.42, 0.28), (0.40, 0.07, 0.10), "wood_dark", basis_from_euler(-10.0, 32.0, -20.0))
    rubble = (
        ((-0.25, 0.20, 0.58), (0.32, 0.25, 0.25), "plaster", (8.0, 24.0, 12.0)),
        ((0.28, 0.16, 0.66), (0.24, 0.16, 0.20), "brick_dark", (-6.0, -18.0, 8.0)),
        ((0.92, 0.15, -0.60), (0.29, 0.15, 0.25), "rock_dark", (0.0, 12.0, -8.0)),
        ((-0.82, 0.13, 0.72), (0.20, 0.12, 0.17), "brick", (10.0, 30.0, 6.0)),
        ((2.40, 0.14, 0.24), (0.27, 0.15, 0.23), "rock", (0.0, -14.0, 10.0)),
        ((-2.36, 0.13, -0.34), (0.25, 0.14, 0.21), "brick_dark", (6.0, 22.0, -12.0)),
        ((0.20, 0.11, 0.82), (0.17, 0.10, 0.16), "rock_dark", (12.0, -8.0, 4.0)),
        ((1.54, 0.12, 0.58), (0.21, 0.12, 0.16), "brick", (-4.0, 8.0, 14.0)),
        ((-1.42, 0.10, -0.54), (0.20, 0.11, 0.17), "plaster_dark", (8.0, 18.0, 0.0)),
    )
    for pos, radii, mat, rot in rubble:
        b.box(pos, radii, mat, basis_from_euler(*rot))
    for pos, radii, mat in (
        ((-0.46, 0.10, 0.48), (0.14, 0.09, 0.12), "rock_dark"),
        ((1.02, 0.10, 0.66), (0.13, 0.08, 0.11), "brick_dark"),
        ((1.96, 0.09, -0.46), (0.15, 0.09, 0.12), "rock"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 5)
    b.ellipsoid((-0.64, 0.74, 0.34), (0.18, 0.24, 0.08), "moss", 8, 4)
    b.ellipsoid((1.72, 0.64, -0.34), (0.26, 0.16, 0.07), "moss", 8, 4)


def _prop_bunker(b: ObjBuilder) -> None:
    # Reinforced concrete pillbox: chamfered embrasure, steel-shuttered firing slit, armoured door,
    # roof overhang, reinforcement bars, earth camouflage and pitted concrete.
    b.box((0.0, 0.14, 0.0), (4.50, 0.28, 3.90), "concrete_dark")
    b.box((0.0, 0.31, 0.0), (4.28, 0.07, 3.68), "concrete")
    # Rear and side walls with slightly battered profiles.
    b.box((0.0, 1.20, -1.64), (4.04, 1.82, 0.44), "concrete")
    b.beam((-1.84, 0.32, 0.0), (-1.78, 2.12, 0.0), 0.46, 3.44, 0.42, 3.28, "concrete_dark")
    b.beam((1.84, 0.32, 0.0), (1.78, 2.12, 0.0), 0.46, 3.44, 0.42, 3.28, "concrete_dark")
    # Front wall with dark firing slit and concrete lintel/sill blocks.
    b.box((-1.38, 1.20, 1.68), (1.34, 1.82, 0.44), "concrete")
    b.box((1.38, 1.20, 1.68), (1.34, 1.82, 0.44), "concrete")
    b.box((0.0, 0.78, 1.70), (1.54, 0.76, 0.46), "concrete_dark")
    b.box((0.0, 1.86, 1.70), (1.56, 0.48, 0.48), "concrete")
    b.box((0.0, 1.40, 1.50), (1.50, 0.40, 0.08), "charred")
    b.box((0.0, 1.64, 1.94), (1.86, 0.10, 0.18), "concrete_dark")
    b.box((0.0, 1.18, 1.94), (1.80, 0.09, 0.16), "concrete")
    # Thick steel firing shutter sliding in side channels, hinge lugs and gun rest.
    b.ring((-0.84, 1.40, 1.86), (-0.84, 1.40, 1.90), 0.08, 0.045, "steel_dark", 10)
    b.box((-0.64, 1.40, 1.83), (0.48, 0.38, 0.055), "steel_dark")
    b.box((-0.64, 1.40, 1.865), (0.30, 0.055, 0.020), "steel")
    for sy in (1.26, 1.54):
        b.box((-0.82, sy, 1.87), (0.06, 0.06, 0.03), "steel")
    b.box((0.20, 1.20, 1.84), (0.46, 0.08, 0.10), "steel_dark")
    b.box((0.20, 1.24, 1.88), (0.32, 0.05, 0.06), "steel")
    # Formwork seam grooves, tie-hole plugs and pockmarks around the walls.
    for y in (0.62, 1.08, 1.56, 2.02):
        b.box((0.0, y, 1.905), (4.04, 0.030, 0.020), "concrete_dark")
        b.box((-1.875, y, 0.0), (0.025, 0.030, 3.26), "concrete_dark")
        b.box((1.875, y, 0.0), (0.025, 0.030, 3.26), "concrete_dark")
    for x in (-1.58, -1.06, -0.52, 0.52, 1.06, 1.58):
        b.cylinder((x, 0.56, 1.905), (x, 0.56, 1.935), 0.022, 0.022, "concrete_dark", 6)
        b.cylinder((x, 1.98, 1.905), (x, 1.98, 1.935), 0.022, 0.022, "concrete_dark", 6)
    for pos, radii in (
        ((-1.66, 1.58, 1.90), (0.10, 0.12, 0.04)),
        ((-1.56, 0.82, 1.90), (0.07, 0.08, 0.035)),
        ((1.60, 0.94, 1.90), (0.12, 0.09, 0.04)),
        ((1.42, 1.76, 1.90), (0.08, 0.10, 0.035)),
        ((0.42, 2.06, 1.90), (0.11, 0.07, 0.04)),
    ):
        b.ellipsoid(pos, radii, "concrete_dark", 8, 4)
    # Heavy roof slab with chamfered edge, overhang, scorched patch, earth layer, moss and vent pipe.
    b.box_beveled((0.0, 2.18, 0.0), (4.68, 0.36, 4.10), "concrete_dark", 0.075)
    b.box((0.0, 2.38, 0.0), (4.14, 0.07, 3.56), "concrete")
    b.box((-1.05, 2.42, 0.62), (1.35, 0.05, 1.10), "charred", basis_from_euler(0.0, 6.0, 0.0))
    b.ellipsoid((0.82, 2.40, -0.52), (1.08, 0.19, 0.85), "earth", 12, 5)
    b.ellipsoid((0.42, 2.52, -0.42), (0.66, 0.12, 0.52), "moss", 9, 4)
    b.ellipsoid((-1.42, 2.50, -0.90), (0.58, 0.12, 0.50), "earth", 9, 4)
    b.ellipsoid((-0.82, 2.60, 0.16), (0.30, 0.08, 0.26), "grass", 8, 4)
    b.cylinder((1.38, 2.34, -0.94), (1.38, 2.94, -0.94), 0.10, 0.085, "steel_dark", 10)
    b.ring((1.38, 2.92, -0.94), (1.38, 3.02, -0.94), 0.17, 0.10, "metal_rust", 12)
    b.cylinder((1.38, 2.86, -0.94), (1.38, 2.94, -0.94), 0.055, 0.045, "steel", 8)
    # Side observation slit on the -X wall with steel frame.
    b.box((-1.90, 1.72, -0.25), (0.12, 0.14, 0.78), "steel_dark")
    b.box((-1.94, 1.72, -0.25), (0.05, 0.075, 0.62), "charred")
    # Steel side door (+X) with frame, hinges, rivets, handle and step.
    b.box((2.09, 1.18, 0.36), (0.10, 1.62, 1.00), "steel_dark")
    b.box((2.14, 1.18, 0.36), (0.05, 1.38, 0.78), "metal_rust")
    for ry in (0.66, 1.18, 1.70):
        b.box((2.17, ry, 0.36), (0.035, 0.070, 0.80), "steel")
    for rz in (-0.04, 0.76):
        b.box((2.15, 1.18, rz), (0.045, 1.48, 0.070), "steel")
    for sy in (0.58, 1.78):
        b.box((2.20, sy, 0.00), (0.06, 0.16, 0.10), "steel_dark")
        b.cylinder((2.20, sy, -0.02), (2.20, sy, 0.03), 0.030, 0.030, "steel", 8)
    b.ring((2.16, 1.16, 0.66), (2.24, 1.16, 0.66), 0.075, 0.045, "steel", 10)
    b.box((2.17, 1.16, 0.58), (0.05, 0.06, 0.14), "steel_dark")
    for i in range(4):
        z = -0.02 + i * 0.24
        b.ellipsoid((2.172, 1.72, z), (0.020, 0.020, 0.020), "steel", 6, 4)
        b.ellipsoid((2.172, 0.66, z), (0.020, 0.020, 0.020), "steel", 6, 4)
    b.box((2.20, 0.17, 0.36), (0.42, 0.14, 1.14), "concrete")
    b.box((2.42, 0.08, 0.36), (0.34, 0.10, 0.92), "concrete_dark")
    # Sandbags and concrete rubble stacked against the front corners and door.
    for sx, mat, yaw in ((-1.62, "sandbag", 9.0), (-1.12, "sandbag_dark", -6.0), (1.48, "sandbag", 12.0), (1.96, "sandbag_dark", -8.0)):
        _sandbag_ellipsoid(b, (sx, 0.37, 2.10), (0.35, 0.15, 0.25), mat, yaw)
    for sx, mat, yaw in ((-1.38, "sandbag_dark", -4.0), (1.70, "sandbag", 5.0)):
        _sandbag_ellipsoid(b, (sx, 0.60, 2.06), (0.30, 0.13, 0.22), mat, yaw)
    for pos, radii, mat in (
        ((0.78, 0.14, 2.02), (0.28, 0.15, 0.22), "rock_dark"),
        ((-0.48, 0.11, 2.02), (0.22, 0.12, 0.18), "concrete"),
        ((0.96, 0.08, 2.26), (0.18, 0.09, 0.14), "concrete_dark"),
        ((-0.16, 0.08, 2.20), (0.16, 0.08, 0.13), "rock"),
        ((2.56, 0.10, 1.12), (0.22, 0.12, 0.18), "concrete_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 5)
    # Reinforcing bars curling out of the roof slab edge and a bent conduit.
    b.cylinder((1.64, 2.36, 1.92), (1.66, 2.66, 2.10), 0.024, 0.022, "steel_dark", 6)
    b.cylinder((1.66, 2.66, 2.10), (1.72, 2.72, 2.26), 0.022, 0.020, "steel_dark", 6)
    b.cylinder((-1.82, 2.36, 1.84), (-1.92, 2.58, 2.04), 0.024, 0.022, "steel_dark", 6)
    b.cylinder((-1.92,2.58,2.04), (-1.98, 2.62, 2.22), 0.022, 0.020, "steel_dark", 6)
    b.cylinder((-0.42, 2.36, -1.86), (-0.42, 2.74, -1.98), 0.030, 0.028, "metal_rust", 7)
    b.cylinder((-0.42, 2.74, -1.98), (0.12, 2.78, -2.04), 0.030, 0.028, "metal_rust", 7)
    # Small ventilation fan housing on the roof with slatted grille.
    b.box((1.48, 2.48, 0.56), (0.42, 0.25, 0.42), "steel_dark")
    b.box((1.48, 2.62, 0.56), (0.50, 0.05, 0.50), "metal_rust")
    for i in range(4):
        b.box((1.48 - 0.12 + i * 0.08, 2.36, 0.78), (0.035, 0.18, 0.025), "steel")


def _prop_trench(b: ObjBuilder) -> None:
    # Trench section: earth parapet, revetted timber wall, corrugated patches, sandbag lip,
    # duckboard floor and field clutter.
    for i, x in enumerate((-1.72, -0.86, 0.0, 0.86, 1.72)):
        b.faceted_rock((x, 0.21, -0.48), (0.76, 0.34, 0.44), "earth" if i % 2 == 0 else "earth_dark", i + 2, 9, 4)
        b.faceted_rock((x * 0.94, 0.47, -0.38), (0.58, 0.23, 0.32), "earth_dark" if i % 2 == 0 else "earth", i + 11, 9, 4)
    for x in (-2.16, 2.16):
        b.faceted_rock((x, 0.18, 0.04), (0.44, 0.28, 0.40), "earth_dark", 20, 8, 4)
    # Revetment backing and individual horizontal planks with gaps and nail heads.
    b.box((0.0, 0.50, -0.128), (4.10, 0.98, 0.05), "charred")
    for i, (y, mat, off) in enumerate(((0.21, "wood", 0.02), (0.46, "plank", -0.02), (0.71, "wood", 0.025), (0.95, "plank", -0.01))):
        b.box((off, y, -0.072), (4.06, 0.205, 0.065), mat)
        b.box((off, y + 0.025, -0.040), (4.04, 0.035, 0.018), "wood_dark" if i % 2 else "wood_light")
        for k in range(5):
            b.ellipsoid((-1.82 + k * 0.91, y, -0.032), (0.014, 0.014, 0.010), "steel_dark", 5, 3)
    # Vertical posts, base plates, diagonal braces and iron brackets.
    for x in (-2.04, -1.02, 0.0, 1.02, 2.04):
        b.box((x, 0.57, -0.010), (0.145, 1.16, 0.155), "wood_dark")
        b.box((x, 0.04, -0.005), (0.22, 0.08, 0.24), "steel_dark")
        b.box((x, 0.92, -0.015), (0.18, 0.065, 0.18), "steel")
        b.ellipsoid((x, 0.92, -0.105), (0.025, 0.025, 0.015), "steel_dark", 6, 4)
        b.ellipsoid((x, 0.20, -0.105), (0.025, 0.025, 0.015), "steel_dark", 6, 4)
    for x in (-1.53, 0.51):
        b.beam((x - 0.36, 0.12, 0.012), (x + 0.36, 0.98, 0.012), 0.065, 0.085, 0.060, 0.080, "wood_dark", (0.0, 0.0, 1.0))
        b.beam((x + 0.36, 0.12, 0.014), (x - 0.36, 0.98, 0.014), 0.060, 0.075, 0.055, 0.070, "wood", (0.0, 0.0, 1.0))
    # Corrugated sheets nailed over the planks with ridges.
    for x, w in ((-1.52, 0.88), (1.50, 0.84), (0.02, 0.52)):
        b.box((x, 0.66, 0.038), (w, 0.78, 0.032), "roof_dark")
        for k in range(7):
            rx = x - w * 0.43 + k * (w * 0.86 / 6.0)
            b.box((rx, 0.66, 0.062), (0.036, 0.76, 0.028), "roof")
        b.box((x, 1.05, 0.052), (w * 0.94, 0.035, 0.045), "roof_dark")
        for sx in (-w * 0.38, w * 0.38):
            b.ellipsoid((x + sx, 0.94, 0.080), (0.016, 0.016, 0.010), "steel_dark", 5, 3)
            b.ellipsoid((x + sx, 0.38, 0.080), (0.016, 0.016, 0.010), "steel_dark", 5, 3)
    # Sandbag lip rows crowning the parapet with a staggered second course.
    lip = (
        (-1.78, "sandbag", 3.0), (-1.16, "sandbag_dark", -4.0), (-0.52, "sandbag", 2.0),
        (0.14, "sandbag_dark", -3.0), (0.80, "sandbag", 4.0), (1.44, "sandbag_dark", -5.0),
        (1.88, "sandbag", 3.0),
    )
    for x, mat, yaw in lip:
        _sandbag_ellipsoid(b, (x, 1.14, 0.09), (0.34, 0.13, 0.23), mat, yaw)
    for x, mat, yaw in ((-1.46, "sandbag_dark", -3.0), (-0.22, "sandbag", 4.0), (1.14, "sandbag_dark", 2.0)):
        _sandbag_ellipsoid(b, (x, 1.36, 0.08), (0.32, 0.125, 0.22), mat, yaw)
    # Duckboard walkway: sump channel, runners, cross slats and mud.
    b.box((0.0, 0.025, 0.48), (4.12, 0.05, 0.82), "earth_dark")
    b.box((0.0, 0.055, 0.52), (3.86, 0.035, 0.52), "earth")
    for z in (0.20, 0.72):
        b.box((0.0, 0.095, z), (3.96, 0.075, 0.095), "wood_dark")
        for x in (-1.80, -0.60, 0.60, 1.80):
            b.box((x, 0.10, z), (0.10, 0.055, 0.13), "steel_dark")
    for i in range(12):
        x = -1.82 + i * 0.33
        mat = "wood_light" if i % 2 == 0 else "wood"
        b.box((x, 0.14, 0.46), (0.265, 0.045, 0.68), mat, basis_from_euler(0.0, 0.0, 0.0))
        b.ellipsoid((x, 0.166, 0.20), (0.012, 0.008, 0.012), "steel_dark", 5, 3)
        b.ellipsoid((x, 0.166, 0.72), (0.012, 0.008, 0.012), "steel_dark", 5, 3)
    # Stakes, wire, ammo tins, crate, loose helmet, rifle and periscope.
    for x in (-1.98, 1.98):
        b.cylinder((x, 0.02, 0.92), (x + 0.05, 0.72, 1.00), 0.038, 0.028, "wood_dark", 7)
        b.box((x + 0.04, 0.71, 1.00), (0.08, 0.04, 0.08), "metal_rust")
    for k in range(3):
        b.cylinder((-1.96, 0.56 + k * 0.09, 0.94), (-1.40, 0.50 + k * 0.09, 0.98), 0.011, 0.011, "steel_dark", 4, caps=False)
        b.cylinder((-1.40, 0.50 + k * 0.09, 0.98), (-0.84, 0.54 + k * 0.09, 0.95), 0.011, 0.011, "steel_dark", 4, caps=False)
    b.box((1.42, 0.30, 0.58), (0.46, 0.28, 0.30), "barrel_green")
    b.box((1.42, 0.455, 0.58), (0.50, 0.045, 0.34), "steel_dark")
    b.beam((1.19, 0.455, 0.58), (1.65, 0.455, 0.58), 0.035, 0.04, 0.035, 0.04, "steel", (0.0, 0.0, 1.0))
    b.box((1.92, 0.24, 0.76), (0.34, 0.22, 0.26), "wood", basis_from_euler(0.0, 16.0, 0.0))
    b.box((1.92, 0.36, 0.76), (0.37, 0.035, 0.29), "wood_dark", basis_from_euler(0.0, 16.0, 0.0))
    b.ellipsoid((-1.44, 0.22, 0.64), (0.16, 0.11, 0.18), "helmet_enemy", 12, 5)
    b.ellipsoid((-1.44, 0.16, 0.66), (0.19, 0.03, 0.21), "helmet_rim", 12, 4)
    b.beam((-0.82, 0.22, 0.78), (-0.34, 1.12, 0.02), 0.085, 0.070, 0.065, 0.055, "wood", (1.0, 0.0, 0.0))
    b.beam((-0.38, 1.08, 0.04), (-0.02, 1.68, -0.06), 0.028, 0.028, 0.018, 0.018, "steel_dark")
    b.cylinder((0.42, 0.34, 0.76), (0.42, 0.66, 0.76), 0.030, 0.026, "steel_dark", 8)
    b.box((0.42, 0.70, 0.76), (0.10, 0.14, 0.10), "steel_dark")
    b.box((0.42, 0.72, 0.82), (0.065, 0.085, 0.020), "glass_dark")
    b.ellipsoid((-0.96, 0.20, 0.36), (0.28, 0.07, 0.18), "earth_dark", 8, 4)


def _prop_rock_cluster(b: ObjBuilder) -> None:
    # Weathered boulder cluster: faceted bedrock, angular chunks, moss caps and grass at the base.
    b.faceted_rock((0.15, 0.50, 0.0), (0.82, 0.62, 0.70), "rock", 1, 10, 5)
    b.faceted_rock((0.50, 0.34, 0.34), (0.58, 0.44, 0.50), "rock_dark", 2, 9, 4)
    b.faceted_rock((-0.08, 0.80, 0.05), (0.50, 0.32, 0.44), "rock", 3, 9, 4)
    b.faceted_rock((-0.98, 0.28, 0.28), (0.48, 0.34, 0.42), "rock_dark", 4, 9, 4)
    b.faceted_rock((0.98, 0.24, -0.36), (0.42, 0.28, 0.38), "rock", 5, 8, 4)
    b.faceted_rock((-0.46, 0.11, 0.74), (0.22, 0.14, 0.18), "rock_dark", 6, 7, 3)
    b.faceted_rock((0.56, 0.10, -0.74), (0.24, 0.13, 0.18), "rock", 7, 7, 3)
    b.faceted_rock((-1.27, 0.09, -0.26), (0.18, 0.11, 0.15), "rock", 8, 7, 3)
    b.faceted_rock((0.24, 0.66, 0.58), (0.20, 0.16, 0.14), "rock", 9, 7, 3)
    b.faceted_rock((-0.72, 0.62, -0.38), (0.17, 0.13, 0.14), "rock_dark", 10, 7, 3)
    # Moss and lichen caps on sheltered top faces.
    b.faceted_rock((0.05, 0.99, 0.02), (0.38, 0.075, 0.31), "moss", 11, 9, 3)
    b.faceted_rock((-0.95, 0.54, 0.28), (0.24, 0.060, 0.21), "moss", 12, 8, 3)
    b.faceted_rock((0.88, 0.44, -0.34), (0.18, 0.045, 0.16), "moss", 13, 8, 3)
    # Cracked shards and grass tufts around the base.
    for pos, radii, mat in (
        ((0.62, 0.07, 0.72), (0.15, 0.08, 0.12), "rock_dark"),
        ((-0.78, 0.07, -0.62), (0.14, 0.07, 0.11), "rock"),
        ((1.28, 0.08, 0.42), (0.13, 0.07, 0.17), "rock_dark"),
    ):
        b.faceted_rock(pos, radii, mat, 14 + int(pos[0] * 10), 6, 3)
    for pos, radii, mat in (
        ((-0.42, 0.05, 0.92), (0.22, 0.055, 0.14), "grass"),
        ((0.98, 0.05, 0.48), (0.18, 0.05, 0.12), "grass"),
        ((-1.20, 0.04, 0.48), (0.16, 0.045, 0.12), "grass"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)


def _prop_fence(b: ObjBuilder) -> None:
    # Split-rail field fence: weathered posts, stacked rails, sagging wire, nails and weeds.
    for i, x in enumerate((-1.56, 0.0, 1.56)):
        yaw = (-4.0, 3.0, -2.0)[i]
        with b.placed((x, 0.0, 0.0), yaw):
            b.box_beveled((0.0, 0.58, 0.0), (0.15, 1.16, 0.15), "wood_dark", 0.018)
            b.box((0.0, 1.18, 0.0), (0.185, 0.055, 0.185), "wood")
            b.box((0.0, 0.04, 0.0), (0.22, 0.08, 0.22), "rock_dark")
            for sy in (0.50, 0.86):
                b.box((0.0, sy, 0.075), (0.13, 0.052, 0.024), "steel_dark")
                b.ellipsoid((0.0, sy, 0.095), (0.022, 0.022, 0.012), "steel", 6, 4)
    # Rails with slight sag, split texture strips and one broken rail dangling.
    b.box((0.0, 0.86, 0.0), (3.26, 0.085, 0.075), "wood", basis_from_euler(0.0, 0.0, 1.2))
    b.box((-0.10, 0.886, 0.033), (3.10, 0.014, 0.022), "wood_light", basis_from_euler(0.0, 0.0, 1.2))
    b.box((0.0, 0.50, 0.0), (3.24, 0.085, 0.075), "wood_dark", basis_from_euler(0.0, 0.0, -1.0))
    b.box((0.08, 0.516, 0.034), (3.06, 0.014, 0.020), "wood", basis_from_euler(0.0, 0.0, -1.0))
    b.box((-0.62, 1.05, 0.07), (1.86, 0.075, 0.060), "wood_light", basis_from_euler(0.0, 0.0, 2.0))
    b.beam((0.05, 0.52, 0.10), (1.42, 0.20, 0.17), 0.070, 0.095, 0.058, 0.080, "wood_dark", (0.0, 0.0, 1.0))
    b.box((1.48, 0.15, 0.17), (0.18, 0.06, 0.075), "wood", basis_from_euler(0.0, 0.0, -12.0))
    # Diagonal brace on the right bay and loose top rail stub.
    b.beam((0.06, 0.26, -0.06), (1.50, 0.78, -0.04), 0.070, 0.060, 0.055, 0.050, "wood", (0.0, 0.0, 1.0))
    b.box((-1.54, 0.70, -0.06), (0.74, 0.060, 0.060), "wood", basis_from_euler(0.0, 0.0, -8.0))
    # Nail plates, twisted wire loop and a rusty strand between posts.
    for x in (-1.56, 0.0, 1.56):
        for sy in (0.86, 0.50):
            b.box((x, sy, 0.058), (0.115, 0.050, 0.028), "steel_dark")
        b.box((x, 0.30, 0.040), (0.085, 0.032, 0.045), "steel_dark")
    b.cylinder((1.46, 0.98, 0.0), (1.68, 1.04, 0.06), 0.018, 0.018, "steel", 6)
    b.cylinder((-1.62, 0.34, 0.05), (0.02, 0.27, 0.09), 0.012, 0.012, "steel_dark", 4, caps=False)
    b.cylinder((0.02, 0.27, 0.09), (1.58, 0.32, 0.05), 0.012, 0.012, "steel_dark", 4, caps=False)
    for x in (-0.86, -0.18, 0.42, 1.06):
        b.box((x, 0.30, 0.075), (0.025, 0.060, 0.060), "steel_dark", basis_from_euler(25.0, 0.0, 40.0))
    # Weeds, stones and fallen rail splinter at the base.
    for pos, radii, mat in (
        ((-1.18, 0.06, 0.22), (0.26, 0.07, 0.15), "grass"),
        ((0.40, 0.05, -0.20), (0.22, 0.06, 0.13), "grass"),
        ((1.24, 0.06, 0.24), (0.20, 0.06, 0.12), "grass"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)
    for pos, radii, mat in (
        ((-1.02, 0.08, -0.18), (0.16, 0.09, 0.12), "rock_dark"),
        ((0.74, 0.07, 0.22), (0.13, 0.08, 0.10), "rock_dark"),
    ):
        b.faceted_rock(pos, radii, mat, 21, 6, 3)


def _prop_dead_tree(b: ObjBuilder) -> None:
    # Shell-shattered dead tree: charred butt, split tapering trunk, jagged limbs and splinters.
    b.faceted_rock((0.0, 0.13, 0.0), (0.38, 0.18, 0.34), "charred", 31, 9, 4)
    for ang in (0, 62, 128, 190, 252, 310):
        a = math.radians(ang)
        b.beam((math.cos(a) * 0.10, 0.15, math.sin(a) * 0.10), (math.cos(a) * 0.46, 0.0, math.sin(a) * 0.46),
               0.105, 0.085, 0.040, 0.035, "bark", (0.0, 1.0, 0.0))
    # Split lower trunk with torn bark strips.
    b.cylinder((0.0, 0.0, 0.0), (0.04, 0.78, 0.02), 0.24, 0.185, "charred", 12)
    b.cylinder((0.04, 0.72, 0.02), (0.07, 1.42, 0.035), 0.185, 0.150, "bark", 11)
    b.cylinder((0.07, 1.36, 0.035), (0.17, 2.70, 0.09), 0.150, 0.085, "bark", 10)
    b.cylinder((0.17, 2.66, 0.09), (0.24, 3.46, 0.125), 0.085, 0.012, "charred", 9, caps=False)
    for i in range(4):
        ang = math.radians(i * 97.0 + 20.0)
        y0 = 0.30 + i * 0.16
        b.beam((math.cos(ang) * 0.16, y0, math.sin(ang) * 0.16), (math.cos(ang) * 0.26, y0 + 0.52, math.sin(ang) * 0.26),
               0.060, 0.050, 0.035, 0.030, "charred" if i % 2 else "bark", (math.cos(ang), 0.0, math.sin(ang)))
    # Major broken limbs with secondary forks.
    limbs = (
        ((0.10, 1.72, 0.05), (0.82, 2.30, 0.22), (1.34, 2.48, 0.30), 0.078, 0.042, 0.020),
        ((0.09, 1.56, 0.04), (-0.58, 2.06, -0.14), (-1.05, 2.34, -0.24), 0.066, 0.034, 0.014),
        ((0.15, 2.26, 0.08), (0.48, 2.86, 0.16), (0.74, 3.22, 0.22), 0.052, 0.028, 0.010),
        ((0.18, 2.80, 0.10), (-0.22, 3.30, 0.00), (-0.48, 3.62, -0.06), 0.040, 0.022, 0.008),
        ((0.16, 2.36, 0.08), (-0.26, 2.74, 0.20), (-0.62, 2.88, 0.34), 0.042, 0.022, 0.008),
    )
    for p0, p1, p2, r0, r1, r2 in limbs:
        b.cylinder(p0, p1, r0, r1, "charred" if (r0 > 0.06) else "bark", 9, caps=False)
        b.cylinder(p1, p2, r1, r2, "bark" if (r0 > 0.06) else "charred", 8, caps=False)
    # Snapped branch stubs and hanging splinters.
    for i, (x, y, z, dx, dy, dz, mat) in enumerate((
        (0.12, 1.08, 0.05, 0.38, 0.26, 0.28, "bark"),
        (0.08, 1.30, 0.04, -0.34, 0.16, -0.28, "charred"),
        (0.14, 2.05, 0.07, 0.26, 0.34, -0.22, "charred"),
        (0.16, 2.48, 0.08, -0.22, 0.46, -0.12, "bark"),
        (0.20, 3.06, 0.10, 0.30, 0.22, -0.10, "charred"),
    )):
        b.beam((x, y, z), (x + dx, y + dy, z + dz), 0.050, 0.050, 0.070, 0.030, mat)
        b.beam((x + dx, y + dy, z + dz), (x + dx * 1.18, y + dy * 1.24, z + dz * 1.1), 0.028, 0.020, 0.006, 0.006, mat)
    # Splintered stumps and rubble at the base.
    b.cylinder((-0.28, 0.0, 0.20), (-0.42, 0.72, 0.29), 0.095, 0.022, "charred", 8, caps=False)
    b.cylinder((0.30, 0.0, -0.24), (0.38, 0.54, -0.34), 0.070, 0.018, "bark", 7, caps=False)
    for pos, radii, mat in (
        ((0.50, 0.09, 0.22), (0.18, 0.10, 0.15), "rock_dark"),
        ((-0.46, 0.08, -0.35), (0.15, 0.09, 0.13), "rock"),
        ((0.28, 0.07, 0.48), (0.12, 0.07, 0.10), "charred"),
    ):
        b.faceted_rock(pos, radii, mat, 41, 7, 3)
    b.beam((0.30, 0.14, 0.16), (1.02, 0.06, 0.52), 0.070, 0.060, 0.050, 0.045, "charred")


def _prop_barn(b: ObjBuilder) -> None:
    # Weathered timber barn: stone plinth, board-and-batten walls, great doors, hayloft with hoist,
    # tiled roof, rear lean-to and farm clutter. Footprint ~7.2 x 5.2, ridge ~5.3.
    b.box((0.0, 0.22, 0.0), (7.24, 0.44, 5.24), "rock")
    _stone_band_x(b, -3.58, 3.58, 2.52, 0.27, 0.38, 0.22, 13, 3, "stone", "stone_dark")
    _stone_band_x(b, -3.58, 3.58, -2.52, 0.27, 0.38, 0.22, 13, 8, "stone_dark", "stone")
    _stone_band_z(b, -2.52, 2.52, 3.56, 0.27, 0.38, 0.22, 9, 5, "stone", "stone_dark")
    _stone_band_z(b, -2.52, 2.52, -3.56, 0.27, 0.38, 0.22, 9, 11, "stone_dark", "stone")
    b.box((0.0, 0.47, 0.0), (7.0, 0.08, 5.0), "rock_dark")
    b.box((0.0, 1.66, 0.0), (6.8, 2.34, 4.8), "wood_dark")
    # Vertical board-and-batten siding on front, rear and both long walls with tonal variation.
    for side in (-1.0, 1.0):
        for i in range(17):
            x = -3.24 + i * 0.405
            mat = "wood" if (i + (1 if side > 0 else 0)) % 3 == 0 else "wood_dark"
            b.box((x, 1.66, side * 2.415), (0.060, 2.30, 0.030), mat)
        for i in range(12):
            z = -2.24 + i * 0.405
            b.box((side * 3.415, 1.66, z), (0.030, 2.30, 0.060), "wood" if i % 3 else "wood_dark")
    for y in (0.72, 1.14, 1.56, 1.98, 2.40, 2.78):
        for sz in (-2.43, 2.43):
            b.box((0.0, y, sz), (6.86, 0.060, 0.065), "wood")
        for sx in (-3.43, 3.43):
            b.box((sx, y, 0.0), (0.065, 0.060, 4.84), "wood")
    # Corner posts, iron corner straps, girts and diagonal knee braces.
    for sx in (-3.36, 3.36):
        for sz in (-2.36, 2.36):
            b.box((sx, 1.68, sz), (0.21, 2.44, 0.21), "wood_dark")
            for sy in (0.86, 1.64, 2.42):
                b.box((sx, sy, sz), (0.235, 0.070, 0.235), "steel_dark")
    for sz in (-2.39, 2.39):
        for side in (-1.0, 1.0):
            b.beam((side * 3.26, 0.62, sz), (side * 2.62, 2.52, sz), 0.080, 0.095, 0.075, 0.090, "wood_dark", (0.0, 0.0, 1.0))
            b.beam((side * 3.26, 2.54, sz), (side * 2.74, 2.76, sz), 0.075, 0.085, 0.070, 0.080, "wood_dark", (0.0, 0.0, 1.0))
    # Stone plinth blocks along the long walls, irregular tone and depth.
    for i in range(8):
        x = -3.0 + i * 0.86
        b.box((x, 0.31, 2.56), (0.74, 0.40, 0.11), "stone" if i % 2 == 0 else "stone_dark",
              basis_from_euler(0.0, 0.0, 1.5 * math.sin(i * 1.3)))
        b.box((x, 0.31, -2.56), (0.74, 0.40, 0.11), "stone_dark" if i % 2 == 0 else "stone",
              basis_from_euler(0.0, 0.0, -1.5 * math.cos(i * 1.1)))
    # Big front (+Z) double doorway: heavy frame, left plank door with Z-brace, right leaf hanging open.
    b.box((0.0, 1.30, 2.42), (2.50, 2.16, 0.12), "wood_dark")
    b.box((0.0, 1.30, 2.47), (2.28, 2.02, 0.070), "charred")
    b.box((0.0, 2.34, 2.47), (2.74, 0.16, 0.18), "wood_dark")
    b.box((0.0, 0.50, 2.52), (2.66, 0.16, 0.20), "wood_dark")
    for sx in (-1.22, 1.22):
        b.box((sx, 1.34, 2.49), (0.16, 2.12, 0.18), "wood_dark")
    for i in range(6):
        x = -0.93 + i * 0.19
        b.box((x, 1.28, 2.532), (0.172, 1.92, 0.035), "wood" if i % 2 == 0 else "wood_dark")
        b.ellipsoid((x, 2.16, 2.556), (0.014, 0.014, 0.010), "steel_dark", 5, 3)
        b.ellipsoid((x, 0.40, 2.556), (0.014, 0.014, 0.010), "steel_dark", 5, 3)
    b.beam((-1.08, 2.18, 2.566), (0.06, 0.36, 2.566), 0.095, 0.065, 0.095, 0.065, "wood_dark", (0.0, 0.0, 1.0))
    b.beam((0.06, 2.18, 2.566), (-1.08, 0.36, 2.566), 0.095, 0.065, 0.095, 0.065, "wood_dark", (0.0, 0.0, 1.0))
    for sy in (0.62, 1.92):
        b.box((-1.14, sy, 2.575), (0.18, 0.12, 0.035), "steel_dark")
        b.cylinder((-1.14, sy, 2.585), (-1.14, sy, 2.615), 0.032, 0.028, "steel", 7)
    with b.placed((1.18, 1.28, 2.64), -64.0):
        for i in range(6):
            x = -0.46 + i * 0.184
            b.box((x, 0.0, 0.0), (0.172, 1.92, 0.070), "wood" if i % 2 else "wood_dark")
        for sy in (-0.72, 0.0, 0.72):
            b.box((0.0, sy, 0.052), (1.02, 0.12, 0.035), "wood_dark")
        b.beam((-0.48, -0.60, 0.056), (0.48, 0.60, 0.056), 0.085, 0.065, 0.085, 0.065, "wood_dark", (0.0, 0.0, 1.0))
        b.ellipsoid((0.44, 0.10, 0.068), (0.036, 0.055, 0.036), "steel", 7, 4)
        for sy in (-0.72, 0.72):
            b.box((-0.52, sy, 0.0), (0.20, 0.12, 0.085), "steel_dark")
    # Sliding-door track, hangers and pulley above the doorway.
    b.beam((-1.46, 2.48, 2.58), (1.46, 2.48, 2.58), 0.075, 0.075, 0.075, 0.075, "steel_dark")
    for x in (-1.30, 1.30):
        b.box((x, 2.42, 2.62), (0.055, 0.16, 0.075), "steel_dark")
        b.cylinder((x, 2.42, 2.66), (x, 2.42, 2.70), 0.042, 0.042, "steel", 8)
    # Hayloft opening with hay spill, frame, hoist beam, pulley, rope and hook.
    b.box((0.0, 3.34, 2.41), (1.28, 1.22, 0.09), "wood_dark")
    b.box((0.0, 3.28, 2.462), (1.06, 0.98, 0.055), "charred")
    b.box((0.0, 3.94, 2.47), (1.38, 0.11, 0.14), "wood")
    for i in range(5):
        b.box((-0.40 + i * 0.20, 3.26, 2.496), (0.075, 1.06, 0.035), "wood_dark")
    b.ellipsoid((0.0, 3.18, 2.58), (0.56, 0.36, 0.27), "straw", 11, 6)
    b.ellipsoid((0.16, 3.02, 2.66), (0.38, 0.20, 0.22), "straw_dark", 9, 5)
    for i in range(6):
        b.cylinder((-0.36 + i * 0.14, 3.14, 2.66), (-0.44 + i * 0.17, 2.78, 2.76), 0.022, 0.014, "straw", 5, caps=False)
    b.beam((0.0, 4.02, 1.72), (0.0, 4.02, 3.14), 0.155, 0.175, 0.130, 0.155, "wood_dark")
    b.beam((0.0, 3.76, 2.86), (0.0, 4.02, 2.58), 0.10, 0.10, 0.09, 0.09, "wood_dark", (1.0, 0.0, 0.0))
    b.ring((-0.055, 3.82, 2.88), (0.055, 3.82, 2.88), 0.13, 0.085, "steel_dark", 12)
    b.cylinder((-0.070, 3.82, 2.88), (0.070, 3.82, 2.88), 0.032, 0.032, "steel", 8)
    b.cylinder((0.0, 3.82, 2.94), (0.0, 3.16, 2.96), 0.022, 0.022, "bark", 6)
    b.cylinder((0.0, 3.16, 2.96), (0.0, 2.94, 2.96), 0.016, 0.016, "steel_dark", 6)
    b.beam((-0.08, 2.92, 2.96), (0.08, 2.92, 2.96), 0.022, 0.022, 0.022, 0.022, "steel_dark")
    b.cylinder((0.08, 2.92, 2.96), (0.08, 2.80, 2.96), 0.020, 0.020, "steel_dark", 6)
    b.cylinder((0.08, 2.80, 2.96), (0.16, 2.74, 2.96), 0.020, 0.016, "steel_dark", 6)
    # Front and rear gables with vertical plank battens, king post and tie beam.
    for sz in (-2.43, 2.43):
        out = (0.0, 0.0, 1.0 if sz > 0.0 else -1.0)
        b.tri((-3.42, 2.82, sz), (3.42, 2.82, sz), (0.0, 5.14, sz), "wood_dark", out)
        for i in range(11):
            t = -0.88 + i * 0.176
            h_here = 2.32 * (1.0 - abs(t) / 0.88) if abs(t) < 0.88 else 0.10
            if h_here > 0.15:
                b.box((t * 3.42, 2.82 + h_here * 0.5, sz + (0.045 if sz > 0 else -0.045)),
                      (0.075, h_here * 0.94, 0.035), "wood" if i % 2 else "wood_dark")
        b.box((0.0, 2.88, sz + (0.08 if sz > 0 else -0.08)), (6.72, 0.16, 0.14), "wood")
        b.box((0.0, 3.66, sz + (0.08 if sz > 0 else -0.08)), (0.13, 1.66, 0.10), "wood")
        for side in (-1.0, 1.0):
            b.beam((side * 3.28, 2.92, sz + (0.09 if sz > 0 else -0.09)), (0.06, 5.10, sz + (0.09 if sz > 0 else -0.09)),
                   0.105, 0.105, 0.095, 0.095, "wood_dark", (0.0, 0.0, 1.0))
            b.beam((side * 1.86, 2.92, sz + (0.085 if sz > 0 else -0.085)), (side * 0.70, 4.30, sz + (0.085 if sz > 0 else -0.085)),
                   0.085, 0.090, 0.080, 0.085, "wood_dark", (0.0, 0.0, 1.0))
        if sz < 0:
            b.box((1.46, 3.60, sz - 0.05), (1.08, 0.74, 0.04), "charred", basis_from_euler(0.0, 0.0, -3.0))
            b.box((1.50, 3.94, sz - 0.06), (0.72, 0.30, 0.035), "wood_dark")
            b.box((-1.62, 3.44, sz - 0.04), (0.62, 0.52, 0.035), "brick_dark")
        else:
            b.box((2.50, 3.32, sz + 0.05), (0.44, 0.36, 0.035), "wood", basis_from_euler(0.0, 0.0, 4.0))
    # Tiled roof slopes, ridge tiles, weathered patch and exposed rafters.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 1.73, 4.04, 4.18, 5.86, 34.0, 11)
    b.cylinder((0.0, 5.22, -2.98), (0.0, 5.22, 2.98), 0.105, 0.105, "roof_dark", 12)
    for i in range(15):
        z = -2.80 + i * 0.40
        b.box((0.0, 5.28, z), (0.26, 0.09, 0.34), "roof" if i % 3 else "roof_dark")
    b.box((1.58, 4.66, 1.34), (1.62, 0.075, 1.42), "roof_dark", basis_from_euler(0.0, 12.0, -34.0))
    b.box((-1.60, 4.78, -1.62), (1.34, 0.060, 1.20), "metal_rust", basis_from_euler(0.0, -8.0, 34.0))
    for i in range(9):
        z = -2.50 + i * 0.62
        for side in (-1.0, 1.0):
            b.beam((0.0, 5.10, z), (side * 3.44, 2.86, z), 0.080, 0.100, 0.075, 0.095, "wood_dark")
    # Rear lean-to shed with sloped corrugated roof, plank door and firewood.
    b.box((0.0, 1.24, -3.02), (3.64, 1.82, 1.22), "wood")
    for i in range(9):
        x = -1.72 + i * 0.43
        b.box((x, 1.24, -3.64), (0.065, 1.80, 0.035), "wood_dark" if i % 2 else "wood")
    b.box((0.0, 1.20, -3.65), (1.88, 1.56, 0.070), "charred")
    for i in range(4):
        x = -0.66 + i * 0.44
        b.box((x, 1.20, -3.70), (0.42, 1.46, 0.035), "wood_dark" if i % 2 else "wood")
    b.box((0.46, 1.20, -3.72), (0.16, 0.10, 0.04), "steel_dark")
    with b.placed((0.0, 2.22, -3.12)):
        sb = basis_from_euler(-16.0, 0.0, 0.0)
        b.box((0.0, 0.0, 0.0), (4.06, 0.09, 1.62), "roof_dark", sb)
        for i in range(9):
            b.box((-1.76 + i * 0.44, 0.060, 0.0), (0.070, 0.035, 1.56), "roof", sb)
        b.box((0.0, 0.045, 0.80), (3.96, 0.09, 0.075), "wood_dark", sb)
    for sx in (-1.78, 1.78):
        b.beam((sx, 0.04, -3.62), (sx, 2.10, -3.62), 0.10, 0.10, 0.085, 0.085, "wood_dark")
    # Farm clutter: hay bales, cart wheel leaning on the wall, pitchfork, barrel and bucket.
    for i, (x, y, z, yaw) in enumerate(((-2.52, 0.72, 2.94, 8.0), (-1.78, 0.70, 3.12, -12.0), (-2.22, 1.38, 3.02, 4.0))):
        with b.placed((x, y, z), yaw):
            b.box_beveled((0.0, 0.0, 0.0), (0.88, 0.70, 0.64), "straw" if i != 1 else "straw_dark", 0.04)
            for zz in (-0.33, 0.33):
                b.box((0.0, 0.0, zz), (0.92, 0.055, 0.022), "bark")
            for k in range(4):
                b.box((-0.30 + k * 0.20, 0.355, 0.0), (0.032, 0.020, 0.62), "bark")
    b.cylinder((3.52, 0.62, 1.78), (3.66, 0.62, 1.78), 0.58, 0.58, "wood", 18)
    b.ring((3.52, 0.62, 1.78), (3.66, 0.62, 1.78), 0.585, 0.500, "wood_dark", 18)
    b.ring((3.50, 0.62, 1.78), (3.52, 0.62, 1.78), 0.60, 0.54, "steel_dark", 18)
    b.cylinder((3.50, 0.62, 1.78), (3.68, 0.62, 1.78), 0.11, 0.11, "steel_dark", 10)
    for ang in range(0, 180, 30):
        a = math.radians(ang)
        b.beam((3.60, 0.62, 1.78), (3.60, 0.62 + math.sin(a) * 0.52, 1.78 + math.cos(a) * 0.52), 0.045, 0.045, 0.040, 0.040, "wood_dark")
    b.beam((3.76, 0.20, 2.02), (3.46, 1.30, 2.26), 0.030, 0.032, 0.028, 0.030, "wood")
    b.beam((3.46, 1.30, 2.26), (3.38, 1.54, 2.30), 0.026, 0.026, 0.016, 0.016, "steel_dark")
    for k in range(3):
        b.cylinder((3.44 + k * 0.026, 1.32, 2.27), (3.36 + k * 0.03, 1.58, 2.31), 0.014, 0.006, "steel_dark", 5)
    b.cylinder((-3.60, 0.50, 1.60), (-3.60, 1.08, 1.60), 0.28, 0.28, "barrel_green", 16)
    b.ring((-3.60, 1.04, 1.60), (-3.60, 1.10, 1.60), 0.305, 0.275, "metal_rust", 16)
    for yb in (0.62, 0.86):
        b.ring((-3.60, yb, 1.60), (-3.60, yb + 0.04, 1.60), 0.292, 0.278, "steel_dark", 16)
    b.cylinder((-3.20, 0.13, 2.62), (-3.20, 0.38, 2.62), 0.13, 0.16, "steel_dark", 12)
    b.ring((-3.20, 0.38, 2.62), (-3.20, 0.42, 2.62), 0.17, 0.13, "steel_dark", 12)
    b.cylinder((2.82, 0.14, 3.14), (2.82, 0.40, 3.14), 0.12, 0.15, "wood_dark", 10)
    b.ring((2.82, 0.40, 3.14), (2.82, 0.44, 3.14), 0.16, 0.12, "steel", 10)
    b.ellipsoid((0.62, 0.12, 3.10), (0.42, 0.12, 0.30), "straw_dark", 8, 4)
    b.ellipsoid((-0.52, 0.10, 3.16), (0.36, 0.10, 0.26), "straw", 8, 4)


def _prop_chapel(b: ObjBuilder) -> None:
    # Village chapel: stone plinth, plastered nave with Gothic windows and buttresses, partly
    # shell-damaged tiled roof, entrance tower with arched portal, louvered belfry and banded spire.
    b.box((0.0, 0.26, 0.0), (5.24, 0.52, 7.22), "rock")
    _stone_band_x(b, -2.62, 2.62, 3.58, 0.26, 0.40, 0.22, 9, 2, "stone", "stone_dark")
    _stone_band_x(b, -2.62, 2.62, -3.58, 0.26, 0.40, 0.22, 9, 5, "stone_dark", "stone")
    _stone_band_z(b, -3.56, 3.56, 2.60, 0.26, 0.40, 0.22, 11, 3, "stone", "stone_dark")
    _stone_band_z(b, -3.56, 3.56, -2.60, 0.26, 0.40, 0.22, 11, 7, "stone_dark", "stone")
    b.box((0.0, 0.55, 0.0), (4.94, 0.11, 6.92), "stone_dark")
    # Nave walls with stone plinth course and corner quoins.
    b.box((0.0, 2.44, 0.0), (4.60, 3.78, 6.60), "plaster_dark")
    b.box((0.0, 1.42, 0.0), (4.68, 0.34, 6.68), "stone_dark")
    b.box((0.0, 4.32, 0.0), (4.70, 0.16, 6.70), "stone")
    for sx in (-2.32, 2.32):
        for sz in (-3.32, 3.32):
            b.box((sx, 2.46, sz), (0.29, 3.86, 0.29), "stone")
            for k in range(5):
                b.box((sx, 1.05 + k * 0.72, sz), (0.35, 0.34, 0.35), "stone_dark" if k % 2 else "stone")
    # Exposed plaster failure / brick patches on the nave walls.
    b.box((2.315, 1.14, -2.78), (0.045, 0.72, 0.58), "brick_dark")
    b.box((-2.315, 3.66, 2.30), (0.045, 0.48, 0.72), "charred")
    b.box((-2.315, 1.10, 1.24), (0.045, 0.60, 0.52), "brick")
    b.box((2.315, 1.96, -0.94), (0.045, 0.54, 0.60), "plaster", basis_from_euler(0.0, 0.0, 3.0))
    # Nave windows on both sides: stone surrounds, dark glass, mullions, transoms and pointed arches.
    for sz in (-1.95, 0.0, 1.95):
        for sx, sign in ((-2.33, -1.0), (2.33, 1.0)):
            b.box((sx, 2.62, sz), (0.11, 1.48, 0.90), "stone_dark")
            b.box((sx + sign * 0.045, 2.62, sz), (0.055, 1.24, 0.68), "glass_dark")
            b.box((sx + sign * 0.080, 2.62, sz), (0.030, 1.24, 0.055), "wood_dark")
            b.box((sx + sign * 0.080, 2.86, sz), (0.030, 0.055, 0.70), "wood_dark")
            b.box((sx + sign * 0.080, 2.34, sz), (0.030, 0.055, 0.70), "wood_dark")
            # Pointed arch: two inclined stone voussoirs meeting at the apex.
            top = 3.36
            y0 = 3.18
            left = (sx + sign * 0.030, y0, sz - 0.36)
            right = (sx + sign * 0.030, y0, sz + 0.36)
            apex = (sx + sign * 0.030, top + 0.28, sz)
            b.beam(left, apex, 0.14, 0.115, 0.14, 0.105, "stone", (1.0, 0.0, 0.0))
            b.beam(right, apex, 0.14, 0.115, 0.14, 0.105, "stone", (1.0, 0.0, 0.0))
            b.beam((sx + sign * 0.060, y0 - 0.04, sz - 0.26), (sx + sign * 0.060, y0 + 0.20, sz),
                   0.09, 0.060, 0.09, 0.050, "stone_dark", (1.0, 0.0, 0.0))
            b.beam((sx + sign * 0.060, y0 - 0.04, sz + 0.26), (sx + sign * 0.060, y0 + 0.20, sz),
                   0.09, 0.060, 0.09, 0.050, "stone_dark", (1.0, 0.0, 0.0))
            b.box((sx + sign * 0.065, 3.34, sz), (0.16, 0.16, 0.16), "stone", basis_from_euler(0.0, 0.0, 45.0))
            b.box((sx + sign * 0.070, 2.02, sz), (0.17, 0.10, 1.02), "stone")
    # Side buttresses with stepped weatherings and stone caps, set between the windows.
    for sx in (-2.50, 2.50):
        for sz in (-2.84, -0.98, 0.98, 2.84):
            b.box((sx, 1.52, sz), (0.40, 2.06, 0.54), "stone_dark")
            b.box((sx, 1.20, sz), (0.50, 0.58, 0.62), "stone")
            b.box((sx + (0.04 if sx > 0 else -0.04), 2.62, sz), (0.36, 0.16, 0.64), "stone", basis_from_euler(0.0, 0.0, 28.0 * (1 if sx > 0 else -1)))
            b.box((sx + (0.04 if sx > 0 else -0.04), 2.82, sz), (0.24, 0.26, 0.42), "stone_dark")
            b.cone((sx + (0.04 if sx > 0 else -0.04), 3.14, sz), 0.15, 0.36, "stone", 4)
            b.box((sx, 0.36, sz), (0.52, 0.34, 0.66), "rock")
    # Gable ends with exposed timber framing, tie beams and a round rear window.
    for sz in (-3.31, 3.31):
        out = (0.0, 0.0, 1.0 if sz > 0.0 else -1.0)
        b.tri((-2.32, 4.28, sz), (2.32, 4.28, sz), (0.0, 6.62, sz), "plaster_dark", out)
        zf = sz + (0.05 if sz > 0 else -0.05)
        b.beam((-2.28, 4.34, zf), (0.0, 6.54, zf), 0.12, 0.12, 0.12, 0.12, "wood_dark", (0.0, 0.0, 1.0))
        b.beam((2.28, 4.34, zf), (0.0, 6.54, zf), 0.12, 0.12, 0.12, 0.12, "wood_dark", (0.0, 0.0, 1.0))
        b.box((0.0, 5.30, zf), (0.11, 1.88, 0.10), "wood_dark")
        b.box((0.0, 4.60, zf), (4.28, 0.12, 0.10), "wood_dark")
        if sz < 0:
            b.ring((0.0, 5.36, zf - 0.04), (0.0, 5.36, zf + 0.05), 0.56, 0.40, "stone_dark", 16)
            b.cylinder((0.0, 5.36, zf + 0.02), (0.0, 5.36, zf + 0.06), 0.40, 0.40, "glass_dark", 16)
            b.box((0.0, 5.36, zf + 0.07), (0.05, 0.76, 0.035), "stone_dark")
            b.box((0.0, 5.36, zf + 0.07), (0.76, 0.05, 0.035), "stone_dark")
        else:
            b.box((0.0, 5.34, zf + 0.03), (0.50, 0.74, 0.06), "stone_dark")
            b.box((0.0, 5.34, zf + 0.065), (0.36, 0.54, 0.04), "glass_dark")
            b.box((0.0, 5.34, zf + 0.09), (0.04, 0.54, 0.03), "wood_dark")
    # Nave roof: tiled slopes, ridge tiles, cornice and a blown-out section with exposed rafters.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 1.24, 5.66, 3.14, 7.16, 38.0, 9)
    b.cylinder((0.0, 6.66, -3.70), (0.0, 6.66, 3.70), 0.115, 0.115, "roof_dark", 12)
    for i in range(14):
        z = -3.44 + i * 0.53
        b.box((0.0, 6.72, z), (0.26, 0.09, 0.38), "roof" if i % 3 else "roof_dark")
    b.box((2.22, 5.54, -1.62), (0.94, 0.105, 1.24), "roof_dark", basis_from_euler(0.0, 8.0, -36.0))
    b.box((1.98, 5.94, -1.62), (0.46, 0.46, 1.12), "charred", basis_from_euler(0.0, 8.0, -36.0))
    for i in range(5):
        z = -2.18 + i * 0.28
        b.beam((0.28, 6.36, z), (2.18, 4.82, z), 0.085, 0.105, 0.070, 0.085, "charred")
    b.beam((1.72, 4.98, 1.30), (2.76, 4.26, 1.86), 0.095, 0.125, 0.065, 0.085, "charred")
    b.beam((2.12, 5.52, 0.72), (2.72, 5.10, 1.02), 0.075, 0.090, 0.060, 0.075, "wood_dark")
    b.box((2.52, 4.54, 1.64), (0.28, 0.07, 0.22), "roof", basis_from_euler(22.0, 38.0, -30.0))
    b.box((2.86, 4.30, 1.94), (0.22, 0.06, 0.18), "roof_dark", basis_from_euler(12.0, -24.0, 18.0))
    # Entrance tower centred on the front (+Z): stepped plinth, quoins, string courses and portal.
    tower_z = 4.52
    b.box((0.0, 0.30, tower_z), (3.02, 0.60, 2.38), "rock")
    _stone_band_x(b, -1.50, 1.50, tower_z + 1.17, 0.30, 0.44, 0.20, 5, 6, "stone", "stone_dark")
    _stone_band_x(b, -1.50, 1.50, tower_z - 1.17, 0.30, 0.44, 0.20, 5, 2, "stone_dark", "stone")
    _stone_band_z(b, tower_z - 1.18, tower_z + 1.18, 1.51, 0.30, 0.44, 0.20, 4, 4, "stone", "stone_dark")
    _stone_band_z(b, tower_z - 1.18, tower_z + 1.18, -1.51, 0.30, 0.44, 0.20, 4, 8, "stone_dark", "stone")
    b.box((0.0, 3.16, tower_z), (2.70, 5.32, 2.06), "plaster")
    b.box((0.0, 1.90, tower_z), (2.77, 0.24, 2.13), "stone_dark")
    b.box((0.0, 4.42, tower_z), (2.78, 0.20, 2.14), "stone")
    for sx in (-1.32, 1.32):
        for sz in (tower_z - 1.00, tower_z + 1.00):
            b.box((sx, 3.18, sz), (0.30, 5.38, 0.30), "stone")
            for k in range(7):
                b.box((sx, 0.86 + k * 0.78, sz), (0.36, 0.32, 0.36), "stone_dark" if k % 2 else "stone")
    # Tower plaster damage patches and slit window.
    b.box((-1.36, 1.30, tower_z + 0.34), (0.045, 0.80, 0.52), "brick_dark")
    b.box((1.36, 2.72, tower_z - 0.42), (0.045, 0.64, 0.56), "plaster_dark", basis_from_euler(0.0, 0.0, -4.0))
    b.box((0.0, 3.18, tower_z + 1.035), (0.36, 0.86, 0.10), "stone_dark")
    b.box((0.0, 3.18, tower_z + 1.075), (0.20, 0.66, 0.06), "glass_dark")
    b.box((0.0, 3.18, tower_z + 1.11), (0.04, 0.66, 0.03), "wood_dark")
    # Arched doorway: stone jamb blocks, voussoirs around the arch, dark recess and studded oak doors.
    b.box((0.0, 1.46, tower_z + 1.05), (1.40, 2.28, 0.14), "stone_dark")
    b.box((0.0, 1.38, tower_z + 1.10), (1.00, 2.02, 0.10), "charred")
    b.cylinder((0.0, 2.34, tower_z + 1.10), (0.0, 2.34, tower_z + 1.16), 0.48, 0.48, "charred", 14)
    _add_arch_trim(b, (0.0, 2.34, tower_z + 1.05), 0.50, 0.24, 0.20, "stone_dark", 9, 1.0)
    b.box((0.0, 2.44, tower_z + 0.98), (1.42, 0.18, 0.22), "stone")
    for sx in (-0.62, 0.62):
        b.box((sx, 1.36, tower_z + 1.09), (0.16, 2.04, 0.17), "stone")
    # Two door leaves: vertical oak boards, iron strap hinges, studs and ring handles.
    for leaf in (-1.0, 1.0):
        cx = leaf * 0.235
        for i in range(5):
            zoff = cx + leaf * (-0.18 + i * 0.09)
            b.box((zoff, 1.34, tower_z + 1.15), (0.082, 1.98, 0.055), "wood" if i % 2 else "wood_dark")
        for sy in (0.66, 1.34, 2.02):
            b.box((cx, sy, tower_z + 1.185), (0.45, 0.085, 0.036), "steel_dark")
            for k in range(4):
                b.ellipsoid((cx - 0.16 + k * 0.107, sy, tower_z + 1.208), (0.020, 0.020, 0.014), "steel", 6, 4)
        b.ring((cx + leaf * 0.14, 1.24, tower_z + 1.20), (cx + leaf * 0.14, 1.24, tower_z + 1.23), 0.055, 0.030, "steel_dark", 10)
    b.box((0.0, 0.11, tower_z + 1.44), (1.78, 0.22, 0.74), "stone")
    b.box((0.0, 0.04, tower_z + 1.82), (2.08, 0.14, 0.56), "stone_dark")
    # Stone lantern bracket / cross plaque above the portal.
    b.box((0.0, 2.82, tower_z + 1.07), (0.14, 0.44, 0.06), "steel_dark")
    b.box((0.0, 2.90, tower_z + 1.07), (0.36, 0.12, 0.06), "steel_dark")
    b.ellipsoid((0.0, 2.86, tower_z + 1.11), (0.085, 0.11, 0.05), "brass", 8, 5)
    # Belfry openings with stone surrounds, timber louvres and a visible bell on all four faces.
    for face in range(4):
        ang = face * 90.0
        with b.placed((0.0, 0.0, tower_z), ang):
            b.box((0.0, 5.24, 1.04), (1.32, 1.36, 0.12), "stone_dark")
            b.box((0.0, 5.24, 1.09), (1.02, 1.08, 0.07), "charred")
            for k in range(6):
                b.box((0.0, 4.80 + k * 0.175, 1.15), (1.06, 0.105, 0.060), "wood" if k % 2 else "wood_dark",
                      basis_from_euler(-30.0, 0.0, 0.0))
            b.box((0.0, 4.70, 1.08), (1.26, 0.10, 0.14), "stone")
            b.box((0.0, 5.78, 1.08), (1.26, 0.10, 0.14), "stone")
            for sx in (-0.58, 0.58):
                b.box((sx, 5.24, 1.10), (0.11, 1.10, 0.14), "stone")
            if face in (0, 2):
                b.ellipsoid((0.0, 5.12, 0.20 * (1 if face == 0 else -1)), (0.20, 0.24, 0.20), "brass", 12, 7)
                b.cylinder((0.0, 5.36, 0.20 * (1 if face == 0 else -1)), (0.0, 5.48, 0.20 * (1 if face == 0 else -1)),
                           0.06, 0.03, "steel_dark", 8)
                b.cylinder((0.0, 4.92, 0.20 * (1 if face == 0 else -1)), (0.0, 4.84, 0.20 * (1 if face == 0 else -1)),
                           0.035, 0.022, "steel_dark", 6)
    # Tower cornice, corner pinnacles and octagonal banded spire with cross.
    b.box_beveled((0.0, 5.96, tower_z), (3.02, 0.24, 2.38), "stone", 0.05)
    b.box((0.0, 6.12, tower_z), (2.82, 0.10, 2.18), "stone_dark")
    for sx in (-1.30, 1.30):
        for sz in (tower_z - 0.98, tower_z + 0.98):
            b.box((sx, 6.22, sz), (0.30, 0.28, 0.30), "stone_dark")
            b.cone((sx, 6.56, sz), 0.19, 0.48, "stone", 4)
    b.cylinder((0.0, 6.10, tower_z), (0.0, 10.12, tower_z), 1.54, 0.020, "roof", 8, caps=True, smooth=False)
    for i, y in enumerate((6.24, 6.86, 7.48, 8.10, 8.72, 9.34, 9.86)):
        r_here = 1.54 * (1.0 - (y - 6.10) / 4.02 * 0.987) + 0.055
        r_in = max(0.03, r_here - 0.10)
        b.ring((0.0, y, tower_z), (0.0, y + 0.10, tower_z), r_here, r_in, "roof_dark" if i % 2 == 0 else "roof", 8)
    for k in range(8):
        ang = math.radians(k * 45.0 + 22.5)
        px = math.cos(ang) * 1.54
        pz = tower_z + math.sin(ang) * 1.54
        b.beam((px, 6.12, pz), (0.0, 10.12, tower_z), 0.060, 0.060, 0.020, 0.020, "steel_dark")
    # Spire damage: torn roof patch, charred laths and displaced shingles.
    b.box((0.86, 7.34, tower_z + 0.50), (0.48, 0.36, 0.10), "charred", basis_from_euler(10.0, 35.0, -32.0))
    b.beam((1.24, 6.42, tower_z + 0.62), (0.46, 8.10, tower_z + 0.34), 0.045, 0.045, 0.030, 0.030, "charred")
    b.box((1.38, 6.44, tower_z + 0.72), (0.30, 0.055, 0.20), "roof_dark", basis_from_euler(8.0, 40.0, -40.0))
    b.cylinder((0.0, 10.02, tower_z), (0.0, 10.38, tower_z), 0.055, 0.040, "steel_dark", 8)
    b.ellipsoid((0.0, 10.42, tower_z), (0.085, 0.085, 0.085), "brass", 10, 6)
    b.box((0.0, 10.62, tower_z), (0.62, 0.075, 0.075), "steel_dark")
    b.box((0.0, 10.84, tower_z), (0.075, 0.50, 0.075), "steel_dark")
    # Side aisle door on the -X wall with steps, small lantern and a leaning ladder.
    b.box((-2.33, 1.30, -2.72), (0.12, 1.75, 0.92), "stone_dark")
    b.box((-2.37, 1.26, -2.72), (0.06, 1.52, 0.68), "wood_dark")
    for i in range(3):
        b.box((-2.39, 1.26, -2.90 + i * 0.18), (0.04, 1.38, 0.14), "wood")
    b.box((-2.52, 0.07, -2.72), (0.62, 0.14, 1.12), "stone")
    b.box((-2.76, 0.03, -2.72), (0.38, 0.10, 1.34), "stone_dark")
    b.beam((-2.56, 2.52, -2.18), (-2.36, 2.52, -2.18), 0.04, 0.04, 0.04, 0.04, "steel_dark")
    b.box((-2.66, 2.40, -2.18), (0.13, 0.22, 0.13), "steel_dark")
    b.box((-2.66, 2.41, -2.24), (0.085, 0.16, 0.02), "lens_amber")
    # Ladder, pews visible in the doorway and rubble at the tower base and east roof fall.
    for sx in (-0.30, 0.30):
        b.beam((sx + 1.58, 0.04, 2.44), (sx + 1.92, 4.18, 1.44), 0.065, 0.065, 0.055, 0.055, "wood")
    for i in range(9):
        t = (i + 0.6) / 9.6
        px = 1.58 + 0.34 * t
        py = 0.10 + 4.04 * t
        pz = 2.44 - 0.96 * t
        b.box((px, py, pz), (0.54, 0.05, 0.065), "wood_light")
    b.box((0.0, 0.50, tower_z - 0.10), (1.20, 0.10, 0.42), "wood")
    b.beam((0.0, 0.82, tower_z - 0.30), (0.0, 0.82, tower_z + 0.08), 0.90, 0.10, 0.86, 0.10, "wood_dark")
    b.box((-0.32, 0.72, tower_z + 0.46), (0.96, 0.08, 0.34), "wood", basis_from_euler(0.0, 12.0, 8.0))
    for pos, radii, mat in (
        ((1.62, 0.18, tower_z + 1.40), (0.30, 0.17, 0.23), "brick_dark"),
        ((-1.46, 0.16, tower_z + 1.48), (0.25, 0.15, 0.21), "rock"),
        ((2.46, 0.16, -1.08), (0.33, 0.18, 0.25), "brick"),
        ((1.98, 0.13, -1.66), (0.23, 0.13, 0.19), "rock_dark"),
        ((2.94, 0.14, 1.86), (0.26, 0.15, 0.21), "plaster_dark"),
        ((2.62, 0.10, 2.22), (0.20, 0.11, 0.17), "roof_dark"),
        ((-1.96, 0.14, tower_z + 1.54), (0.24, 0.14, 0.19), "plaster"),
        ((0.84, 0.11, tower_z + 1.90), (0.18, 0.10, 0.15), "rock_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 5)
    for pos, radii, mat in (
        ((-2.72, 0.07, 1.34), (0.34, 0.08, 0.22), "moss"),
        ((2.64, 0.07, -2.30), (0.28, 0.08, 0.24), "moss"),
        ((2.40, 0.07, 3.06), (0.24, 0.07, 0.20), "moss"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)


def _prop_haystack(b: ObjBuilder) -> None:
    # Round thatched haystack with layered skirts, binding ropes, pitchfork and scattered straw.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.12, 0.0), 1.36, 1.28, "earth_dark", 16)
    profile = (
        (1.18, 0.08),
        (1.24, 0.20),
        (1.22, 0.46),
        (1.16, 0.82),
        (1.12, 1.18),
        (1.04, 1.52),
        (0.92, 1.86),
        (0.74, 2.18),
        (0.52, 2.48),
        (0.28, 2.72),
        (0.06, 2.92),
    )
    b.lathe((0.0, 0.0, 0.0), profile, "straw", 18, smooth=True, cap_bottom=False, cap_top=True)
    b.lathe((0.0, 0.0, 0.0), ((1.21, 0.10), (1.25, 0.19), (1.22, 0.33)), "straw_dark", 18, smooth=False, cap_bottom=False, cap_top=False)
    # Layered overhanging straw skirts and ragged thatch rows.
    for i, (y, r) in enumerate(((0.58, 1.19), (1.02, 1.14), (1.46, 1.07), (1.88, 0.93), (2.26, 0.72))):
        b.lathe((0.0, 0.0, 0.0), ((r * 0.92, y), (r * 1.04, y + 0.055), (r * 0.86, y + 0.16)), "straw_dark" if i % 2 == 0 else "straw",
                16, smooth=False, cap_bottom=False, cap_top=False)
    for i in range(8):
        ang = math.radians(i * 45.0 + 10.0)
        for k in range(3):
            y = 0.42 + k * 0.64
            r = 1.21 - y * 0.14
            b.beam((math.cos(ang) * r, y, math.sin(ang) * r), (math.cos(ang) * (r + 0.07), y - 0.26, math.sin(ang) * (r + 0.07)),
                   0.070, 0.040, 0.036, 0.022, "straw_dark" if (i + k) % 2 else "straw")
    # Binding ropes around the stack and a top cap knot.
    for y, r in ((0.96, 1.145), (1.72, 0.985)):
        b.ring((0.0, y, 0.0), (0.0, y + 0.040, 0.0), r + 0.035, r - 0.005, "bark", 18, caps=False)
    b.cylinder((0.0, 2.84, 0.0), (0.0, 3.02, 0.0), 0.16, 0.06, "straw_dark", 10)
    b.ring((0.0, 2.86, 0.0), (0.0, 2.92, 0.0), 0.18, 0.13, "bark", 10, caps=False)
    for i in range(5):
        ang = math.radians(i * 72.0 + 20.0)
        b.beam((math.cos(ang) * 0.07, 2.94, math.sin(ang) * 0.07), (math.cos(ang) * 0.32, 2.72, math.sin(ang) * 0.32),
               0.050, 0.035, 0.020, 0.016, "straw")
    # Tied pole / pitchfork leaning into the stack, base stumps and loose straw.
    b.cylinder((1.30, 0.02, 0.34), (0.96, 1.46, 0.28), 0.034, 0.028, "bark", 8)
    b.beam((0.96, 1.46, 0.28), (0.78, 1.56, 0.15), 0.040, 0.045, 0.022, 0.030, "steel_dark")
    for k in range(3):
        b.cylinder((0.78, 1.56, 0.15), (0.62 + k * 0.06, 1.62, 0.04 + k * 0.10), 0.014, 0.006, "steel_dark", 5)
    b.cylinder((-1.18, 0.02, -0.56), (-0.94, 1.32, -0.46), 0.035, 0.026, "wood_dark", 7)
    for pos, radii, mat in (
        ((1.20, 0.10, -0.42), (0.46, 0.11, 0.36), "straw_dark"),
        ((-1.08, 0.09, 0.66), (0.38, 0.10, 0.30), "straw"),
        ((0.28, 0.08, 1.24), (0.42, 0.09, 0.26), "straw_dark"),
        ((-0.56, 0.07, -1.18), (0.34, 0.08, 0.24), "straw"),
    ):
        b.ellipsoid(pos, radii, mat, 9, 4)
    for pos, radii, mat in (
        ((1.38, 0.14, 0.58), (0.22, 0.14, 0.18), "rock"),
        ((-1.34, 0.12, 0.22), (0.18, 0.12, 0.14), "rock_dark"),
        ((0.62, 0.12, -1.24), (0.20, 0.11, 0.16), "rock"),
    ):
        b.faceted_rock(pos, radii, mat, 51, 7, 3)
    for pos, radii, mat in (
        ((1.16, 0.05, 0.86), (0.24, 0.06, 0.16), "grass"),
        ((-1.18, 0.05, -0.76), (0.22, 0.06, 0.15), "grass"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)


def _prop_well(b: ObjBuilder) -> None:
    # Stone well: voussoir ring wall, black water, timber windlass frame, tiled roof and bucket.
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.19, 0.0), 1.20, 1.28, "stone_dark", 18)
    # Individual lower foundation blocks around the well mouth.
    for i in range(16):
        ang = math.radians(i * 22.5)
        mat = "stone" if i % 3 == 0 else ("rock" if i % 3 == 1 else "stone_dark")
        b.box((math.cos(ang) * 1.03, 0.12, math.sin(ang) * 1.03), (0.36, 0.20, 0.26), mat,
              basis_from_euler(0.0, -math.degrees(ang) + 90.0, 0.0))
    b.cylinder((0.0, 0.16, 0.0), (0.0, 0.86, 0.0), 0.92, 0.98, "stone", 18)
    b.cylinder((0.0, 0.20, 0.0), (0.0, 0.84, 0.0), 0.72, 0.74, "stone_dark", 18)
    for row in range(3):
        y = 0.32 + row * 0.21
        r = 0.965 + row * 0.018
        for i in range(12):
            mat = "stone" if (i + row) % 3 == 0 else ("stone_dark" if (i + row) % 3 == 1 else "rock")
            ang = math.radians(i * 30.0 + row * 10.0)
            b.box((math.cos(ang) * r, y, math.sin(ang) * r), (0.43, 0.175, 0.22), mat,
                  basis_from_euler(0.0, -math.degrees(ang) + 90.0, 1.5 * math.sin(i * 1.7)))
    b.cylinder((0.0, 0.84, 0.0), (0.0, 0.98, 0.0), 1.02, 1.00, "stone_dark", 18)
    b.ring((0.0, 0.90, 0.0), (0.0, 1.02, 0.0), 1.06, 0.62, "stone", 18)
    b.cylinder((0.0, 0.56, 0.0), (0.0, 0.68, 0.0), 0.72, 0.72, "glass_dark", 18)
    b.ring((0.0, 0.66, 0.0), (0.0, 0.72, 0.0), 0.76, 0.66, "stone_dark", 18)
    # Timber posts with braces, footings and iron straps.
    for sx in (-0.94, 0.94):
        b.box_beveled((sx, 1.42, 0.0), (0.17, 1.62, 0.17), "wood_dark", 0.02)
        b.box((sx, 0.24, 0.0), (0.28, 0.20, 0.28), "stone_dark")
        for sy in (0.86, 1.90):
            b.box((sx, sy, 0.0), (0.195, 0.065, 0.195), "steel_dark")
        b.beam((sx, 1.18, 0.0), (sx * 0.78, 1.62, 0.0), 0.060, 0.070, 0.055, 0.065, "wood_dark", (0.0, 0.0, 1.0))
        b.beam((sx, 1.18, 0.0), (sx * 0.78, 1.62, 0.0), 0.060, 0.070, 0.055, 0.065, "wood_dark", (1.0, 0.0, 0.0))
    b.beam((-1.02, 2.12, 0.0), (1.02, 2.12, 0.0), 0.17, 0.16, 0.17, 0.16, "wood_dark")
    b.beam((-0.96, 1.64, 0.0), (0.96, 1.64, 0.0), 0.12, 0.13, 0.12, 0.13, "wood")
    # Windlass drum, iron crank, spokes, rope and hanging bucket.
    b.cylinder((-0.98, 1.46, 0.0), (0.98, 1.46, 0.0), 0.085, 0.085, "wood", 12)
    for x in (-0.70, -0.24, 0.24, 0.70):
        b.ring((x - 0.025, 1.46, 0.0), (x + 0.025, 1.46, 0.0), 0.097, 0.080, "steel_dark", 12)
    b.ring((0.98, 1.46, 0.0), (1.06, 1.46, 0.0), 0.12, 0.055, "steel_dark", 12)
    b.cylinder((1.02, 1.46, 0.0), (1.26, 1.46, 0.0), 0.034, 0.032, "steel_dark", 10)
    b.beam((1.20, 1.46, 0.0), (1.36, 1.46, 0.16), 0.042, 0.052, 0.038, 0.048, "wood_dark")
    b.beam((1.20, 1.46, 0.0), (1.32, 1.46, -0.16), 0.042, 0.052, 0.038, 0.048, "wood_dark")
    b.cylinder((0.24, 1.46, 0.0), (0.24, 1.12, 0.0), 0.024, 0.022, "canvas_dark", 7)
    for k in range(4):
        b.ring((0.24, 1.12 - k * 0.035, 0.0), (0.24, 1.095 - k * 0.035, 0.0), 0.028, 0.018, "canvas_dark", 8, caps=False)
    # Wooden bucket with iron hoops and wire handle.
    b.lathe((0.24, 1.04, 0.0), ((0.14, -0.26), (0.16, -0.24), (0.185, 0.02), (0.17, 0.02)), "wood", 12, smooth=False, cap_bottom=True, cap_top=False)
    b.cylinder((0.24, 0.78, 0.0), (0.24, 0.80, 0.0), 0.17, 0.17, "wood", 12)
    for y in (0.82, 0.98):
        b.ring((0.24, y, 0.0), (0.24, y + 0.04, 0.0), 0.188, 0.168, "steel_dark", 12, caps=False)
    b.ring((0.10, 1.06, 0.0), (0.38, 1.06, 0.0), 0.11, 0.095, "steel_dark", 10, caps=False)
    # Small tiled pitched roof over the windlass with ridge tiles and rafters.
    for side in (-1.0, 1.0):
        _add_roof_slab(b, side, 0.64, 2.26, 1.48, 2.10, 30.0, 4)
    b.cylinder((0.0, 2.67, -1.09), (0.0, 2.63, 1.09), 0.062, 0.062, "roof_dark", 10)
    for i in range(6):
        z = -0.86 + i * 0.344
        b.box((0.0, 2.70, z), (0.16, 0.055, 0.26), "roof" if i % 2 == 0 else "roof_dark")
    for z in (-0.86, 0.0, 0.86):
        for side in (-1.0, 1.0):
            b.beam((0.0, 2.58, z), (side * 1.34, 2.16, z), 0.055, 0.070, 0.050, 0.065, "wood_dark")
    # Stone trough beside the well, bucket hook, moss and grass around the base.
    b.box_beveled((1.18, 0.30, 0.78), (0.42, 0.34, 1.02), "stone_dark", 0.035)
    b.box((1.18, 0.455, 0.78), (0.26, 0.045, 0.84), "glass_dark")
    b.box((1.18, 0.12, 0.78), (0.50, 0.10, 1.10), "stone")
    for pos, radii, mat in (
        ((-1.18, 0.12, 0.72), (0.27, 0.14, 0.23), "moss"),
        ((1.04, 0.10, -0.86), (0.25, 0.13, 0.21), "rock"),
        ((-0.88, 0.09, -0.94), (0.24, 0.12, 0.20), "rock_dark"),
        ((0.86, 0.08, 0.28), (0.18, 0.07, 0.15), "grass"),
        ((-1.06, 0.08, 0.18), (0.16, 0.07, 0.13), "grass"),
        ((-0.34, 0.97, 0.94), (0.42, 0.07, 0.20), "moss"),
    ):
        b.ellipsoid(pos, radii, mat, 9, 4)


def _prop_cart(b: ObjBuilder) -> None:
    # Two-wheel farm cart: plank bed, raked side boards, iron-tyred spoked wheels, shafts and load.
    for i in range(6):
        x = -0.50 + i * 0.20
        b.box((x, 0.87, 0.0), (0.188, 0.085, 2.32), "wood" if i % 2 == 0 else "wood_light")
    for z in (-1.18, -0.58, 0.0, 0.58, 1.18):
        b.box((0.0, 0.80, z), (1.22, 0.085, 0.095), "wood_dark")
    # Side boards, top rails, stakes and iron corner straps.
    for sx in (-0.61, 0.61):
        b.box((sx, 1.12, 0.0), (0.075, 0.43, 2.34), "wood_dark")
        b.box((sx, 1.42, 0.0), (0.12, 0.085, 2.40), "wood")
        for i in range(4):
            z = -0.88 + i * 0.586
            b.box((sx, 1.16, z), (0.14, 0.54, 0.085), "wood_dark")
            b.box((sx, 1.38, z), (0.18, 0.070, 0.11), "steel_dark")
        for i in range(3):
            b.box((sx + 0.02 * (1 if sx > 0 else -1), 0.96 + i * 0.16, -1.04), (0.035, 0.025, 2.10), "wood")
    for z in (-1.16, 1.16):
        b.box((0.0, 1.15, z), (1.30, 0.50, 0.085), "wood_dark")
        b.box((0.0, 1.43, z), (1.36, 0.085, 0.12), "wood")
        for sx in (-0.58, 0.58):
            b.box((sx, 1.15, z), (0.09, 0.54, 0.12), "wood_dark")
            b.box((sx, 1.38, z), (0.12, 0.06, 0.15), "steel_dark")
    # Axle, stub axles and two large spoked wheels with iron tyres and linchpins.
    b.cylinder((-0.98, 0.66, 0.05), (0.98, 0.66, 0.05), 0.078, 0.078, "steel_dark", 12)
    for sx in (-0.82, 0.82):
        outer = 0.84 if sx > 0 else -0.84
        b.ring((sx - 0.075, 0.66, 0.05), (sx + 0.075, 0.66, 0.05), 0.66, 0.58, "wood_dark", 18)
        b.ring((sx - 0.035, 0.66, 0.05), (sx + 0.035, 0.66, 0.05), 0.685, 0.635, "steel_dark", 18)
        b.ring((sx - 0.070, 0.66, 0.05), (sx + 0.070, 0.66, 0.05), 0.585, 0.545, "wood", 18)
        b.cylinder((sx - 0.105, 0.66, 0.05), (sx + 0.105, 0.66, 0.05), 0.115, 0.115, "steel_dark", 12)
        b.cylinder((sx - 0.125, 0.66, 0.05), (sx + 0.125, 0.66, 0.05), 0.075, 0.075, "wood", 10)
        b.cylinder((outer, 0.66, 0.05), (outer + (0.055 if sx > 0 else -0.055), 0.66, 0.05), 0.034, 0.030, "steel", 8)
        for k in range(10):
            a = k * math.pi / 10.0 + 0.12
            dy = math.sin(a) * 0.55
            dz = math.cos(a) * 0.55
            b.beam((sx, 0.66 - dy, 0.05 - dz), (sx, 0.66 + dy, 0.05 + dz), 0.048, 0.052, 0.042, 0.046, "wood_dark")
        for k in range(10):
            a = k * math.pi / 10.0 + 0.12
            b.ellipsoid((sx + (0.082 if sx > 0 else -0.082), 0.66 + math.sin(a) * 0.575, 0.05 + math.cos(a) * 0.575),
                        (0.020, 0.025, 0.025), "steel", 5, 3)
    # Shafts projecting toward +Z, crossbar, iron tips and prop leg with chain.
    for sx in (-0.42, 0.42):
        b.beam((sx, 0.92, 1.12), (sx * 0.82, 0.16, 3.36), 0.085, 0.095, 0.065, 0.075, "wood_dark")
        b.beam((sx * 0.85, 0.22, 3.16), (sx * 0.82, 0.16, 3.36), 0.075, 0.080, 0.065, 0.070, "steel_dark")
        b.box((sx * 0.82, 0.20, 2.90), (0.12, 0.12, 0.11), "steel_dark")
    b.beam((-0.39, 0.22, 2.82), (0.39, 0.22, 2.82), 0.065, 0.065, 0.065, 0.065, "wood")
    b.beam((0.0, 0.86, 1.24), (0.0, 0.20, 1.04), 0.075, 0.075, 0.060, 0.060, "wood")
    b.beam((0.0, 0.20, 1.04), (0.0, 0.60, 1.24), 0.028, 0.028, 0.022, 0.022, "steel_dark")
    # Sacks, hay load, tarp and tie cords.
    for pos, radii, mat in (
        ((-0.22, 1.38, -0.52), (0.38, 0.27, 0.50), "canvas"),
        ((0.24, 1.36, -0.34), (0.36, 0.25, 0.48), "canvas_dark"),
        ((0.02, 1.44, 0.28), (0.40, 0.26, 0.48), "canvas"),
        ((-0.10, 1.80, -0.20), (0.36, 0.24, 0.42), "canvas_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 11, 6)
        b.ring(vadd(pos, (0.0, 0.0, -radii[2] * 0.72)), vadd(pos, (0.0, 0.0, -radii[2] * 0.78)),
               radii[1] * 0.8, radii[1] * 0.68, "canvas_dark", 10, caps=False)
    b.ellipsoid((-0.16, 1.92, 0.38), (0.45, 0.23, 0.52), "straw", 11, 6)
    b.ellipsoid((0.20, 1.68, 0.78), (0.36, 0.21, 0.40), "straw_dark", 10, 5)
    for k in range(5):
        b.cylinder((-0.38 + k * 0.18, 1.86, 0.80), (-0.46 + k * 0.21, 1.58, 0.96), 0.020, 0.012, "straw", 5, caps=False)
    b.box((0.10, 1.56, -0.72), (0.86, 0.06, 0.78), "cloth_olive", basis_from_euler(-8.0, 6.0, 4.0))
    b.beam((-0.56, 1.44, -0.66), (-0.56, 1.44, 0.10), 0.04, 0.04, 0.04, 0.04, "canvas_dark")
    b.beam((0.56, 1.44, -0.66), (0.56, 1.44, 0.10), 0.04, 0.04, 0.04, 0.04, "canvas_dark")
    b.ring((0.61, 1.40, -1.02), (0.61, 1.40, -0.82), 0.09, 0.065, "steel_dark", 10)
    # Lantern hanging from the front board.
    b.beam((-0.60, 1.45, 1.22), (-0.78, 1.60, 1.30), 0.025, 0.025, 0.020, 0.020, "steel_dark")
    b.box((-0.78, 1.46, 1.30), (0.10, 0.17, 0.10), "steel_dark")
    b.box((-0.78, 1.46, 1.355), (0.070, 0.12, 0.015), "lens_amber")
    b.cylinder((-0.78, 1.54, 1.30), (-0.78, 1.60, 1.30), 0.020, 0.014, "steel_dark", 7)


def _prop_telegraph_pole(b: ObjBuilder) -> None:
    # Weathered timber telegraph pole: bark pole, concrete/earth base, twin crossarms with braces,
    # insulators, drooping wires, climbing pegs, repair bands and posters. Height ~7.3.
    b.cylinder((0.0, 0.0, 0.0), (0.03, 7.12, -0.02), 0.152, 0.100, "bark", 12)
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.44, 0.0), 0.25, 0.19, "earth_dark", 12)
    b.cylinder((0.0, 0.0, 0.0), (0.0, 0.12, 0.0), 0.30, 0.25, "earth_dark", 12)
    for ang in range(0, 360, 60):
        a = math.radians(ang)
        b.beam((math.cos(a) * 0.10, 0.12, math.sin(a) * 0.10), (math.cos(a) * 0.38, 0.0, math.sin(a) * 0.38),
               0.075, 0.070, 0.030, 0.025, "bark", (0.0, 1.0, 0.0))
    for pos, radii, mat in (
        ((0.18, 0.09, 0.14), (0.24, 0.12, 0.20), "grass"),
        ((-0.20, 0.08, -0.10), (0.20, 0.10, 0.17), "grass"),
        ((0.05, 0.12, -0.24), (0.16, 0.10, 0.14), "rock_dark"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)
    # Iron splice bands and climbing pegs alternating up the pole.
    for y in (1.66, 3.36, 5.06):
        b.ring((0.01, y, 0.0), (0.01, y + 0.085, 0.0), 0.148, 0.128, "metal_rust", 12)
    for i in range(11):
        y = 1.9 + i * 0.40
        side = 1.0 if i % 2 == 0 else -1.0
        b.beam((0.0, y, 0.0), (side * 0.23, y + 0.02, 0.05 * side), 0.028, 0.030, 0.022, 0.024, "steel_dark")
        b.ellipsoid((side * 0.23, y + 0.02, 0.05 * side), (0.030, 0.030, 0.030), "steel", 6, 4)
    # Twin crossarms with iron through-bolts, knee braces and insulators.
    for y, half in ((6.48, 0.98), (6.02, 0.74)):
        b.box_beveled((0.0, y, 0.0), (half * 2.0, 0.145, 0.125), "wood_dark", 0.018)
        b.box((0.0, y + 0.078, 0.0), (half * 2.04, 0.040, 0.155), "wood")
        b.cylinder((0.0, y, 0.0), (0.0, y + 0.12, 0.0), 0.030, 0.030, "steel_dark", 8)
        for sx in (-half * 0.76, half * 0.76):
            b.beam((sx, y - 0.06, 0.0), (0.03 * (1 if sx > 0 else -1), y - 0.50, 0.0), 0.052, 0.062, 0.040, 0.050, "wood")
            b.box((sx, y - 0.05, 0.068), (0.085, 0.085, 0.025), "steel_dark")
            b.ellipsoid((sx, y - 0.05, 0.086), (0.022, 0.022, 0.014), "steel", 6, 4)
        for sx in (-half * 0.90, -half * 0.34, half * 0.34, half * 0.90):
            b.cylinder((sx, y + 0.075, 0.0), (sx, y + 0.17, 0.0), 0.030, 0.022, "steel_dark", 8)
            # Glass insulator with petticoat rings and brass cap.
            b.ring((sx, y + 0.15, 0.0), (sx, y + 0.19, 0.0), 0.058, 0.026, "glass_dark", 10)
            b.ring((sx, y + 0.20, 0.0), (sx, y + 0.235, 0.0), 0.050, 0.022, "glass_dark", 10)
            b.ellipsoid((sx, y + 0.26, 0.0), (0.050, 0.048, 0.050), "glass_dark", 10, 5)
            b.cylinder((sx, y + 0.295, 0.0), (sx, y + 0.325, 0.0), 0.024, 0.018, "brass", 8)
        # Drooping wire stubs running to the next pole positions.
        for sr in (-1.0, 1.0):
            for sx in (half * 0.90, half * 0.34):
                x0 = sr * sx
                p1 = (x0 + sr * 0.32, y + 0.20, 0.12)
                p2 = (x0 + sr * 0.70, y - 0.10, 0.28)
                b.cylinder((x0, y + 0.25, 0.0), p1, 0.013, 0.012, "steel_dark", 5, caps=False)
                b.cylinder(p1, p2, 0.012, 0.010, "steel_dark", 5, caps=False)
    b.box((0.0, 6.78, 0.06), (0.26, 0.24, 0.18), "steel_dark")
    b.box((0.0, 6.78, 0.155), (0.18, 0.16, 0.025), "steel")
    b.box((0.0, 6.78, 0.170), (0.08, 0.08, 0.015), "cloth_white")
    # Old posters, repair notice and a bird box / bracket.
    b.box((0.0, 2.86, 0.148), (0.35, 0.47, 0.028), "cloth_white", basis_from_euler(0.0, 0.0, 3.0))
    b.box((0.02, 2.94, 0.164), (0.26, 0.12, 0.012), "cloth_red", basis_from_euler(0.0, 0.0, 3.0))
    b.box((-0.02, 2.76, 0.166), (0.24, 0.045, 0.010), "charred", basis_from_euler(0.0, 0.0, 3.0))
    b.box((0.0, 2.34, 0.146), (0.30, 0.34, 0.028), "canvas", basis_from_euler(0.0, 0.0, -2.0))
    b.box((0.015, 2.38, 0.164), (0.19, 0.09, 0.012), "charred")
    b.box((0.0, 3.36, 0.15), (0.24, 0.18, 0.035), "wood", basis_from_euler(0.0, 0.0, 2.0))
    b.box((0.10, 3.20, 0.16), (0.26, 0.025, 0.05), "wood_dark")
    b.box((-0.26, 3.14, 0.11), (0.20, 0.23, 0.16), "wood_dark", basis_from_euler(0.0, 12.0, 0.0))
    b.box((-0.26, 3.25, 0.11), (0.22, 0.035, 0.19), "wood", basis_from_euler(0.0, 12.0, 0.0))
    b.cylinder((-0.26, 3.13, 0.195), (-0.26, 3.13, 0.215), 0.038, 0.038, "charred", 8)


def _prop_tank_trap(b: ObjBuilder) -> None:
    # Steel hedgehog anti-tank obstacle: three crossed I-beams with weld plates, bolts and anchor feet.
    for i in range(3):
        ang = math.radians(i * 60.0)
        up = (math.sin(math.radians(56.0)) * math.cos(ang), math.cos(math.radians(56.0)),
              math.sin(math.radians(56.0)) * math.sin(ang))
        p0 = (-up[0] * 0.96, max(0.07, 0.62 - up[1] * 0.96), -up[2] * 0.96)
        p1 = (up[0] * 0.96, 0.62 + up[1] * 0.96, up[2] * 0.96)
        # Web and two flanges give a readable I-beam cross-section.
        b.beam(p0, p1, 0.060, 0.165, 0.060, 0.165, "steel_dark")
        side = vnorm(vcross(up, (0.0, 1.0, 0.0)))
        if vlen(side) < 0.1:
            side = (1.0, 0.0, 0.0)
        off0 = vadd(p0, vmul(side, 0.088))
        off1 = vadd(p1, vmul(side, 0.088))
        b.beam(vsub(p0, vmul(side, 0.088)), vsub(p1, vmul(side, 0.088)), 0.190, 0.030, 0.190, 0.030,
               "metal_rust" if i == 0 else "steel_dark")
        b.beam(off0, off1, 0.190, 0.030, 0.190, 0.030, "metal_rust" if i == 1 else "steel_dark")
        # End caps and stamped gusset plates near the feet.
        for p_end, sign in ((p0, -1.0), (p1, 1.0)):
            b.box(p_end, (0.20, 0.055, 0.20), "steel_dark", basis_from_euler(0.0, math.degrees(ang), 0.0))
            b.box(vadd(p_end, vmul(up, sign * -0.20)), (0.16, 0.16, 0.16), "metal_rust", basis_from_euler(14.0, math.degrees(ang), 0.0))
    # Welded centre block with bolt heads and gusset plates.
    b.box((0.0, 0.64, 0.0), (0.36, 0.34, 0.36), "steel_dark", basis_from_euler(12.0, 20.0, 18.0))
    b.box((0.0, 0.64, 0.0), (0.24, 0.42, 0.24), "metal_rust", basis_from_euler(28.0, 35.0, 8.0))
    for i in range(6):
        ang = i * 60.0
        a = math.radians(ang)
        b.ellipsoid((math.cos(a) * 0.24, 0.64 + (i % 2) * 0.06, math.sin(a) * 0.24), (0.036, 0.030, 0.036), "steel", 7, 4)
    # Anchor feet set into the earth with spikes and rocks.
    for i in range(3):
        ang = math.radians(i * 60.0 + 30.0)
        fx = math.cos(ang) * 0.96
        fz = math.sin(ang) * 0.96
        b.box((fx, 0.07, fz), (0.42, 0.09, 0.34), "metal_rust", basis_from_euler(0.0, -math.degrees(ang), 0.0))
        b.cylinder((fx * 0.86, 0.09, fz * 0.86), (fx * 0.86, 0.28, fz * 0.86), 0.034, 0.022, "steel_dark", 8)
        b.ellipsoid((fx * 0.90, 0.11, fz * 0.90), (0.085, 0.045, 0.085), "steel", 8, 4)
    for pos, radii, mat in (
        ((0.20, 0.09, -0.30), (0.18, 0.10, 0.15), "rock_dark"),
        ((-0.34, 0.08, 0.24), (0.15, 0.09, 0.13), "rock_dark"),
    ):
        b.faceted_rock(pos, radii, mat, 61, 7, 3)
    b.ellipsoid((-0.58, 0.05, -0.44), (0.24, 0.06, 0.16), "grass", 8, 4)
    b.ellipsoid((0.62, 0.05, 0.34), (0.20, 0.055, 0.14), "grass", 8, 4)


def _prop_barbed_wire(b: ObjBuilder) -> None:
    # Knotted wire entanglement: crossed timber pickets, sagging double strands, dense barbs and coils.
    for x in (-1.72, 0.0, 1.72):
        yaw = 6.0 if x == 0.0 else -5.0
        with b.placed((x, 0.0, 0.0), yaw):
            for side in (-1.0, 1.0):
                b.beam((0.0, 0.02, side * 0.37), (0.0, 1.36, -side * 0.37), 0.082, 0.088, 0.062, 0.068, "wood_dark")
                b.beam((0.0, 0.05, -side * 0.37), (0.0, 1.34, side * 0.37), 0.074, 0.080, 0.058, 0.062, "wood")
                b.box((0.0, 0.04, side * 0.37), (0.16, 0.08, 0.12), "steel_dark")
            b.box((0.0, 0.75, 0.0), (0.105, 0.095, 0.26), "steel_dark")
            b.box((0.0, 1.00, 0.0), (0.105, 0.095, 0.26), "steel_dark")
            b.ellipsoid((0.0, 0.75, 0.14), (0.028, 0.028, 0.016), "steel", 6, 4)
            b.ellipsoid((0.0, 1.00, -0.14), (0.028, 0.028, 0.016), "steel", 6, 4)
    # Horizontal wire strands with catenary sag and barbs every short span.
    spans = ((-1.72, -0.86), (-0.86, 0.0), (0.0, 0.86), (0.86, 1.72))
    for idx, (y, spread) in enumerate(((0.38, 0.22), (0.62, 0.14), (0.82, 0.10), (1.04, 0.17), (1.24, 0.12), (1.38, 0.05))):
        sag = 0.055 if idx % 2 == 0 else 0.038
        for x0, x1 in spans:
            z0 = spread + (0.035 if idx % 2 else -0.02)
            xm = (x0 + x1) * 0.5
            b.cylinder((x0, y, z0), (xm, y - sag, z0 * 0.94), 0.011, 0.011, "steel_dark", 4, caps=False)
            b.cylinder((xm, y - sag, z0 * 0.94), (x1, y, z0), 0.011, 0.011, "steel_dark", 4, caps=False)
            for t in (0.22, 0.44, 0.68, 0.88):
                px = x0 + (x1 - x0) * t
                pz = z0 * (0.94 + 0.06 * (1.0 - t))
                bend = -sag * (4.0 * t * (1.0 - t))
                b.box((px, y + bend, pz), (0.024, 0.070, 0.070), "steel_dark", basis_from_euler(30.0, 15.0 * t, 45.0))
                b.box((px + 0.018, y + bend + 0.012, pz + 0.012), (0.020, 0.055, 0.055), "steel", basis_from_euler(-28.0, 40.0, 45.0))
    # Diagonal bracing wires and short tie-backs at the pickets.
    for k in range(3):
        b.cylinder((-1.70, 0.45 + k * 0.26, 0.10), (-0.02, 0.52 + k * 0.28, -0.06), 0.010, 0.010, "steel_dark", 4, caps=False)
        b.cylinder((0.02, 0.52 + k * 0.28, 0.06), (1.70, 0.45 + k * 0.26, -0.10), 0.010, 0.010, "steel_dark", 4, caps=False)
    # Concertina wire coils lying in front of the pickets.
    for c in range(3):
        cx = -1.22 + c * 0.62
        b.ring((cx, 0.06 + c * 0.015, 0.52), (cx + 0.22, 0.07 + c * 0.015, 0.50), 0.22, 0.185, "steel_dark", 12, caps=False)
        b.ring((cx + 0.24, 0.07 + c * 0.015, 0.50), (cx + 0.46, 0.06 + c * 0.015, 0.52), 0.20, 0.168, "steel_dark", 12, caps=False)
    # Loose stakes, rocks and grass at the foot of the wire.
    b.beam((1.20, 0.03, 0.34), (1.46, 0.72, 0.42), 0.052, 0.052, 0.038, 0.038, "wood_dark")
    for pos, radii, mat in (
        ((1.38, 0.09, -0.34), (0.19, 0.10, 0.16), "rock"),
        ((-1.42, 0.08, -0.40), (0.16, 0.09, 0.13), "rock_dark"),
        ((0.46, 0.06, 0.74), (0.24, 0.06, 0.16), "grass"),
        ((-0.62, 0.06, -0.54), (0.22, 0.06, 0.15), "grass"),
    ):
        if mat == "grass":
            b.ellipsoid(pos, radii, mat, 8, 4)
        else:
            b.faceted_rock(pos, radii, mat, 71, 7, 3)


def _prop_artillery(b: ObjBuilder) -> None:
    # Towed field gun: spoked wheels with iron tyres, riveted shield, recoiling barrel, split trails,
    # limber box and spent casings. Muzzle toward -Z, base y=0.
    # Axle, wheel hubs and spoked wheels with tyres.
    b.cylinder((-0.92, 0.58, -0.18), (0.92, 0.58, -0.18), 0.070, 0.070, "steel_dark", 12)
    for sx in (-0.86, 0.86):
        outer_x = sx + (0.11 if sx > 0 else -0.11)
        b.ring((sx - 0.080, 0.58, -0.18), (sx + 0.080, 0.58, -0.18), 0.580, 0.480, "wood_dark", 20)
        b.ring((sx - 0.045, 0.58, -0.18), (sx + 0.045, 0.58, -0.18), 0.605, 0.555, "steel_dark", 20)
        b.ring((sx - 0.075, 0.58, -0.18), (sx + 0.075, 0.58, -0.18), 0.495, 0.445, "wood", 20)
        b.cylinder((sx - 0.125, 0.58, -0.18), (sx + 0.125, 0.58, -0.18), 0.110, 0.110, "steel_dark", 12)
        b.cylinder((sx - 0.140, 0.58, -0.18), (sx + 0.140, 0.58, -0.18), 0.070, 0.070, "wood", 10)
        b.ring((sx - 0.155, 0.58, -0.18), (sx - 0.125, 0.58, -0.18), 0.155, 0.068, "steel_dark", 12)
        b.ring((sx + 0.125, 0.58, -0.18), (sx + 0.155, 0.58, -0.18), 0.155, 0.068, "steel_dark", 12)
        b.cylinder((outer_x, 0.58, -0.18), (outer_x + (0.05 if sx > 0 else -0.05), 0.58, -0.18), 0.030, 0.024, "steel", 8)
        for k in range(10):
            a = k * math.pi / 10.0 + 0.08
            dy = math.sin(a) * 0.455
            dz = math.cos(a) * 0.455
            b.beam((sx, 0.58 - dy, -0.18 - dz), (sx, 0.58 + dy, -0.18 + dz), 0.052, 0.050, 0.045, 0.045, "wood_dark")
        for k in range(10):
            a = k * math.pi / 10.0 + 0.08
            b.ellipsoid((outer_x, 0.58 + math.sin(a) * 0.505, -0.18 + math.cos(a) * 0.505), (0.018, 0.024, 0.024), "steel", 5, 3)
        for sy in (-0.19, 0.19):
            b.box((sx, 0.58 + sy, 0.395), (0.11, 0.075, 0.10), "steel_dark")
    # Carriage cheeks, axle straps, rivets and elevating gear.
    for sx in (-0.34, 0.34):
        b.box_beveled((sx, 0.78, -0.08), (0.17, 0.44, 1.36), "steel_dark", 0.020, basis_from_euler(-4.0, 0.0, 0.0))
        b.box((sx, 0.93, -0.08), (0.11, 0.13, 1.12), "steel")
        for i in range(5):
            z = -0.58 + i * 0.25
            b.ellipsoid((sx + (0.10 if sx > 0 else -0.10), 0.86, z), (0.022, 0.022, 0.022), "steel", 6, 4)
            b.ellipsoid((sx + (0.10 if sx > 0 else -0.10), 0.64, z), (0.020, 0.020, 0.020), "metal_rust", 6, 4)
    b.box((0.0, 0.66, -0.18), (0.72, 0.16, 0.24), "steel_dark")
    b.cylinder((0.34, 0.72, -0.44), (0.48, 0.72, -0.44), 0.030, 0.030, "steel", 8)
    b.ring((0.48, 0.72, -0.44), (0.50, 0.72, -0.44), 0.135, 0.110, "steel_dark", 14)
    for k in range(3):
        a = math.radians(k * 120.0 + 20.0)
        b.cylinder((0.50, 0.72, -0.44), (0.60, 0.72 + math.sin(a) * 0.075, -0.44 + math.cos(a) * 0.075), 0.018, 0.016, "wood_dark", 6)
    b.box((0.36, 0.66, -0.32), (0.10, 0.22, 0.12), "steel_dark")
    # Recoil sleigh, cradle, barrel, hoops, breech block and muzzle.
    b.cylinder((0.0, 0.92, -0.18), (0.0, 0.98, -2.06), 0.090, 0.064, "steel_dark", 14)
    b.cylinder((0.0, 0.92, -0.48), (0.0, 0.96, -1.36), 0.096, 0.086, "steel_dark", 14)
    b.cylinder((0.0, 0.965, -1.36), (0.0, 1.01, -2.20), 0.088, 0.074, "steel", 14)
    for z in (-0.76, -1.10, -1.62, -2.02):
        b.ring((0.0, 1.01 + (z + 1.36) * -0.062, z - 0.035), (0.0, 1.01 + (z + 1.36) * -0.062, z + 0.035),
               0.100, 0.072, "steel_dark", 14)
    b.ring((0.0, 1.022, -2.20), (0.0, 1.024, -2.54), 0.108, 0.078, "steel_dark", 14)
    b.ring((0.0, 1.022, -2.54), (0.0, 1.022, -2.58), 0.086, 0.060, "steel", 14, "steel_dark")
    b.cylinder((0.0, 1.022, -2.56), (0.0, 1.022, -2.575), 0.060, 0.060, "charred", 12)
    b.cylinder((0.0, 0.84, 0.46), (0.0, 0.90, 0.12), 0.165, 0.150, "steel_dark", 14)
    b.box_beveled((0.0, 0.88, 0.50), (0.34, 0.30, 0.32), "steel", 0.035)
    b.cylinder((0.18, 0.90, 0.56), (0.36, 0.96, 0.64), 0.026, 0.024, "steel_dark", 8)
    b.ellipsoid((0.38, 0.97, 0.66), (0.05, 0.05, 0.05), "steel", 8, 5)
    b.box((0.0, 1.03, 0.50), (0.22, 0.06, 0.16), "steel_dark")
    # Recoil cylinder below the barrel and buffer.
    b.cylinder((0.0, 0.76, -0.58), (0.0, 0.84, -1.48), 0.058, 0.048, "steel_dark", 12)
    b.cylinder((0.0, 0.84, -1.48), (0.0, 0.86, -1.72), 0.036, 0.032, "steel", 10)
    b.ring((0.0, 0.84, -1.48), (0.0, 0.845, -1.52), 0.062, 0.034, "steel", 12)
    # Panoramic sight bracket and telescope on the left cheek.
    b.box((-0.40, 1.22, -0.40), (0.10, 0.34, 0.12), "steel_dark")
    b.cylinder((-0.44, 1.38, -0.48), (-0.44, 1.38, -0.86), 0.045, 0.040, "steel_dark", 10)
    b.ring((-0.44, 1.38, -0.86), (-0.44, 1.38, -0.90), 0.050, 0.032, "steel", 10)
    b.cylinder((-0.44, 1.38, -0.895), (-0.44, 1.38, -0.905), 0.032, 0.032, "glass_dark", 10)
    b.cylinder((-0.44, 1.38, -0.40), (-0.44, 1.38, -0.34), 0.052, 0.052, "leather_dark", 10)
    # Angled riveted gun shield with sight port, top lip, bent edge and battle damage.
    shield_rot = basis_from_euler(-14.0, 0.0, 0.0)
    b.box_beveled((0.0, 1.12, -0.92), (1.50, 1.04, 0.085), "steel_dark", 0.020, shield_rot)
    b.box((0.0, 1.68, -1.04), (1.62, 0.085, 0.23), "steel", shield_rot)
    b.box((0.0, 0.55, -0.80), (1.54, 0.075, 0.20), "steel", shield_rot)
    b.box((0.58, 1.24, -0.95), (0.22, 0.28, 0.10), "steel", shield_rot)
    b.box((0.58, 1.24, -1.00), (0.13, 0.18, 0.045), "charred", shield_rot)
    b.box((-0.56, 1.05, -0.90), (0.34, 0.22, 0.10), "metal_rust", shield_rot)
    b.box((0.0, 1.14, -0.86), (0.30, 0.46, 0.11), "charred", shield_rot)
    for sx in (-0.64, -0.22, 0.22, 0.64):
        for sy in (0.72, 1.20, 1.58):
            b.ellipsoid((sx, sy, -1.02 - (sy - 1.12) * 0.25), (0.024, 0.024, 0.018), "steel", 6, 4)
    for side in (-1.0, 1.0):
        b.box((side * 0.76, 1.12, -0.92), (0.045, 1.04, 0.14), "steel", shield_rot)
    # Split trails, spade plates, lifting handles and towing eye.
    for side in (-1.0, 1.0):
        b.beam((side * 0.26, 0.62, 0.12), (side * 0.92, 0.10, 2.06), 0.17, 0.16, 0.125, 0.12, "wood_dark")
        b.beam((side * 0.25, 0.68, 0.12), (side * 0.56, 0.38, 1.10), 0.085, 0.075, 0.070, 0.062, "steel_dark")
        for t in (0.28, 0.56, 0.84):
            p = vmix((side * 0.30, 0.58, 0.28), (side * 0.90, 0.14, 1.96), t)
            b.ring(vadd(p, (0.0, -0.015, 0.0)), vadd(p, (0.0, 0.015, 0.0)), 0.125 - t * 0.03, 0.095 - t * 0.02, "steel_dark", 12)
        b.box((side * 0.94, 0.17, 2.16), (0.44, 0.44, 0.095), "metal_rust", basis_from_euler(-28.0, 0.0, 0.0))
        b.box((side * 0.94, 0.13, 2.25), (0.52, 0.11, 0.20), "steel_dark", basis_from_euler(-10.0, 0.0, 14.0))
        b.cylinder((side * 0.72, 0.24, 1.62), (side * 0.72, 0.62, 1.72), 0.065, 0.065, "steel_dark", 9)
        b.ring((side * 0.42, 0.80, 0.82), (side * 0.42, 0.80, 0.98), 0.060, 0.035, "steel_dark", 10)
    b.ring((-0.10, 0.10, 2.12), (0.10, 0.10, 2.12), 0.10, 0.055, "steel_dark", 12)
    b.box((0.0, 0.20, 2.18), (0.36, 0.12, 0.20), "steel_dark")
    # Rammer staff and sponge with clips on the right trail.
    b.cylinder((0.72, 0.42, 0.46), (0.94, 0.22, 1.94), 0.032, 0.028, "wood", 8)
    b.ellipsoid((0.67, 0.45, 0.36), (0.075, 0.075, 0.11), "canvas", 10, 6)
    b.box((0.66, 0.44, 0.44), (0.05, 0.12, 0.06), "steel_dark")
    b.box((0.88, 0.22, 1.72), (0.05, 0.12, 0.06), "steel_dark")
    b.ellipsoid((0.96, 0.20, 1.98), (0.06, 0.06, 0.07), "steel_dark", 8, 5)
    # Ammunition limber box, stencils, latches and spent shell cases.
    b.box_beveled((1.54, 0.26, 0.42), (0.78, 0.48, 0.64), "wood_dark", 0.022)
    b.box((1.54, 0.52, 0.42), (0.82, 0.055, 0.68), "steel_dark")
    for sx in (1.22, 1.86):
        b.box((sx, 0.26, 0.42), (0.045, 0.44, 0.60), "wood")
        b.box((sx, 0.53, 0.42), (0.07, 0.035, 0.54), "steel")
    b.box((1.54, 0.27, 0.748), (0.48, 0.19, 0.018), "cloth_olive")
    b.box((1.54, 0.27, 0.760), (0.32, 0.045, 0.012), "cloth_white")
    for sx in (1.35, 1.73):
        b.box((sx, 0.46, 0.760), (0.07, 0.08, 0.03), "brass")
    b.beam((1.38, 0.58, 0.42), (1.70, 0.58, 0.42), 0.035, 0.030, 0.035, 0.030, "leather_dark")
    b.cylinder((-0.82, 0.12, 1.34), (0.82, 0.12, 1.34), 0.040, 0.040, "steel_dark", 8)
    for k in range(5):
        b.cylinder((1.26 + k * 0.15, 0.05, 1.10 + (k % 2) * 0.16), (1.26 + k * 0.15, 0.35, 1.10 + (k % 2) * 0.16), 0.040, 0.034, "brass", 9)
        b.ring((1.26 + k * 0.15, 0.33, 1.10 + (k % 2) * 0.16), (1.26 + k * 0.15, 0.36, 1.10 + (k % 2) * 0.16), 0.044, 0.030, "steel_dark", 9)
    # Entrenching tools, sandbags, spent casings and disturbed earth around the position.
    b.beam((-1.56, 0.74, 0.62), (-1.60, 0.08, 1.06), 0.045, 0.045, 0.038, 0.038, "wood")
    b.box((-1.62, 0.10, 1.10), (0.22, 0.34, 0.06), "steel_dark", basis_from_euler(-22.0, 0.0, 10.0))
    _sandbag_ellipsoid(b, (-1.48, 0.15, 0.42), (0.32, 0.14, 0.23), "sandbag", 14.0)
    _sandbag_ellipsoid(b, (-1.12, 0.15, 0.78), (0.30, 0.13, 0.22), "sandbag_dark", -10.0)
    _sandbag_ellipsoid(b, (-1.34, 0.38, 0.58), (0.29, 0.13, 0.21), "sandbag", 6.0)
    b.ellipsoid((-1.54, 0.10, 0.68), (0.30, 0.13, 0.22), "earth", 9, 4)
    b.ellipsoid((1.22, 0.08, 1.38), (0.26, 0.10, 0.20), "earth_dark", 8, 4)
    b.ellipsoid((0.86, 0.07, -1.56), (0.20, 0.08, 0.16), "charred", 8, 4)
    b.box((1.12, 0.17, 1.42), (0.42, 0.20, 0.30), "wood_dark", basis_from_euler(0.0, 18.0, 6.0))
    b.box((1.12, 0.29, 1.42), (0.44, 0.03, 0.32), "steel", basis_from_euler(0.0, 18.0, 6.0))


def _prop_wrecked_truck(b: ObjBuilder) -> None:
    # Burnt-out 3-ton cargo truck: ladder chassis, axles/springs, deflated tyres, collapsed cab
    # frame, bent fenders, flatbed with stowage and scattered debris. Length ~4.9 along Z.
    for sx in (-0.54, 0.54):
        b.box((sx, 0.60, 0.12), (0.12, 0.17, 4.44), "steel_dark")
        for z in (-1.76, -0.84, 0.18, 1.24, 2.06):
            b.box((sx, 0.60, z), (0.16, 0.21, 0.11), "steel_dark")
    for z in (-1.66, -0.72, 0.34, 1.38):
        b.box((0.0, 0.61, z), (1.04, 0.11, 0.10), "steel_dark")
    # Axles, differentials, leaf springs and running boards.
    for z in (-1.62, 1.34):
        b.cylinder((-0.98, 0.46, z), (0.98, 0.46, z), 0.075, 0.075, "steel_dark", 10)
        b.ellipsoid((0.0, 0.46, z), (0.22, 0.20, 0.22), "charred", 9, 5)
        for sx in (-0.74, 0.74):
            for k in range(3):
                b.beam((sx, 0.60 - k * 0.035, z - 0.50), (sx, 0.60 - k * 0.035, z + 0.50), 0.060, 0.030,
                       0.060, 0.030, "metal_rust")
    for sx in (-1.00, 1.00):
        b.box((sx, 0.84, -0.72), (0.30, 0.055, 1.58), "charred")
        b.box((sx * 1.03, 1.00, -0.72), (0.035, 0.32, 1.46), "metal_rust")
    # Wheels: rear pair and front pair, one collapsed and burnt to the rim.
    for sz in (-1.62, 1.34):
        for sx in (-0.96, 0.96):
            collapse = 0.18 if (sz > 0 and sx > 0) else 0.0
            cy = 0.46 - collapse
            b.ring((sx - 0.15, cy, sz), (sx + 0.15, cy, sz), 0.47, 0.385, "charred", 16)
            b.ring((sx - 0.17, cy, sz), (sx + 0.17, cy, sz), 0.495, 0.455, "metal_rust", 16)
            b.cylinder((sx - 0.18, cy, sz), (sx + 0.18, cy, sz), 0.235, 0.235, "metal_rust", 12)
            b.cylinder((sx - 0.21, cy, sz), (sx + 0.21, cy, sz), 0.105, 0.105, "steel_dark", 9)
            for k in range(5):
                a = math.radians(k * 72.0 + 15.0)
                b.cylinder((sx + (0.19 if sx > 0 else -0.19), cy + math.sin(a) * 0.15, sz + math.cos(a) * 0.15),
                           (sx + (0.21 if sx > 0 else -0.21), cy + math.sin(a) * 0.15, sz + math.cos(a) * 0.15),
                           0.022, 0.020, "steel", 6)
            # Torn tread strips hanging from the rim.
            for k in range(3):
                a = math.radians(k * 120.0 + 30.0)
                b.box((sx + (0.16 if sx > 0 else -0.16), cy + math.sin(a) * 0.49, sz + math.cos(a) * 0.49),
                      (0.12, 0.09, 0.14), "charred", basis_from_euler(0.0, -math.degrees(a), 18.0))
    # Bonnet/engine block, radiator shell, grille bars, headlight buckets and bent fenders.
    b.box_beveled((0.0, 1.12, -1.78), (1.56, 0.68, 1.22), "metal_rust", 0.04)
    b.box((0.0, 1.44, -1.72), (1.42, 0.12, 1.06), "charred")
    for i in range(3):
        b.box((0.0, 1.46, -1.78 + (i - 1) * 0.28), (1.30, 0.045, 0.055), "steel_dark")
    b.box((0.0, 1.12, -2.41), (1.48, 0.60, 0.07), "steel_dark")
    b.ring((0.0, 1.13, -2.41), (0.0, 1.13, -2.47), 0.36, 0.31, "metal_rust", 16)
    for i in range(7):
        b.box((-0.50 + i * 0.167, 1.12, -2.44), (0.070, 0.52, 0.055), "charred")
    b.box((0.0, 1.30, -2.47), (1.12, 0.055, 0.045), "steel_dark")
    b.box((0.0, 0.92, -2.47), (1.12, 0.055, 0.045), "steel_dark")
    b.cylinder((0.0, 1.43, -2.46), (0.0, 1.50, -2.50), 0.045, 0.040, "brass", 8)
    for sx in (-0.60, 0.60):
        b.cylinder((sx, 1.16, -2.46), (sx, 1.16, -2.54), 0.125, 0.115, "metal_rust", 12)
        b.cylinder((sx, 1.16, -2.54), (sx, 1.16, -2.56), 0.105, 0.105, "glass_dark", 12)
        b.box((sx, 1.24, -2.48), (0.18, 0.045, 0.11), "steel_dark")
    for sx in (-0.96, 0.96):
        b.beam((sx, 0.88, -1.50), (sx * 1.04, 1.02, -2.44), 0.32, 0.085, 0.22, 0.065, "charred")
        b.beam((sx, 0.86, -0.82), (sx, 0.96, -1.28), 0.30, 0.070, 0.26, 0.060, "charred")
    # Burned-out cab: floor, firewall, pillars, roof ribs, empty windscreen frame and hanging door.
    b.box((0.0, 0.96, -0.72), (1.66, 0.10, 1.02), "charred")
    b.box((0.0, 1.42, -0.78), (1.64, 1.02, 0.10), "metal_rust")
    b.box((0.0, 1.44, -1.24), (1.46, 0.76, 0.065), "charred")
    b.box((0.0, 1.80, -1.24), (1.50, 0.065, 0.075), "steel_dark")
    for sx in (-0.80, 0.80):
        b.box((sx, 1.92, -0.80), (0.095, 0.095, 1.00), "wood_dark")
        b.beam((sx, 1.30, -1.20), (sx * 0.94, 2.00, -0.82), 0.070, 0.075, 0.060, 0.065, "charred")
        b.beam((sx, 1.30, -0.32), (sx * 0.94, 2.00, -0.74), 0.065, 0.070, 0.055, 0.060, "charred")
        b.box((sx * 0.95, 1.58, -0.78), (0.060, 0.58, 0.060), "metal_rust")
    b.box((0.0, 2.02, -0.78), (1.74, 0.085, 1.06), "charred")
    for i in range(4):
        b.box((-0.56 + i * 0.375, 2.07, -0.78), (0.060, 0.065, 1.04), "steel_dark")
    b.box((0.0, 1.28, -1.18), (1.42, 0.08, 0.06), "steel_dark")
    b.ring((0.21, 1.58, -1.22), (0.21, 1.58, -1.16), 0.135, 0.085, "steel_dark", 12)
    b.cylinder((0.21, 1.58, -1.19), (0.21, 1.58, -1.17), 0.015, 0.015, "steel", 6)
    b.beam((0.21, 1.58, -1.19), (0.21, 1.50, -1.19), 0.025, 0.025, 0.025, 0.025, "steel_dark")
    b.box((0.0, 1.20, -0.30), (1.66, 0.72, 0.065), "metal_rust")
    b.box((-0.84, 1.44, -0.72), (0.065, 0.86, 0.82), "charred", basis_from_euler(0.0, 0.0, -9.0))
    b.box((-0.86, 1.44, -0.36), (0.055, 0.70, 0.68), "metal_rust", basis_from_euler(0.0, -6.0, -11.0))
    b.box((0.84, 1.38, -0.70), (0.060, 0.30, 0.72), "charred", basis_from_euler(12.0, 0.0, 18.0))
    # Bench seat springs and steering wheel.
    b.box((0.0, 1.30, -0.74), (1.30, 0.20, 0.46), "charred")
    for i in range(7):
        b.cylinder((-0.52 + i * 0.174, 1.36, -0.60), (-0.52 + i * 0.174, 1.48, -0.60), 0.030, 0.030, "steel_dark", 6)
    b.ring((0.42, 1.58, -0.98), (0.42, 1.58, -0.94), 0.17, 0.13, "wood_dark", 14)
    b.cylinder((0.42, 1.58, -0.98), (0.42, 1.28, -1.12), 0.032, 0.040, "steel_dark", 8)
    # Flatbed with plank decking, drop sides, stanchions, tailgate and spare wheel.
    b.box((0.0, 1.36, 0.94), (1.84, 0.10, 2.46), "charred")
    for i in range(6):
        x = -0.74 + i * 0.296
        b.box((x, 1.415, 0.94), (0.275, 0.035, 2.40), "charred" if i % 2 else "wood_dark")
        b.ellipsoid((x, 1.44, 2.08), (0.018, 0.012, 0.018), "steel_dark", 5, 3)
        b.ellipsoid((x, 1.44, -0.12), (0.018, 0.012, 0.018), "steel_dark", 5, 3)
    for sx in (-0.94, 0.94):
        b.box((sx, 1.60, 0.94), (0.075, 0.46, 2.42), "metal_rust")
        b.box((sx, 1.83, 0.94), (0.10, 0.065, 2.46), "steel_dark")
        for i in range(4):
            z = -0.02 + i * 0.64
            b.box((sx + (0.05 if sx > 0 else -0.05), 1.60, z), (0.095, 0.54, 0.09), "charred")
            b.ellipsoid((sx + (0.10 if sx > 0 else -0.10), 1.80, z), (0.022, 0.030, 0.022), "steel", 6, 4)
        for k in range(3):
            b.box((sx, 1.50 + k * 0.13, 0.94), (0.095, 0.042, 2.38), "steel_dark")
    b.box((0.0, 1.58, 2.18), (1.90, 0.48, 0.075), "charred")
    b.box((0.0, 1.82, 2.18), (1.94, 0.06, 0.09), "steel_dark")
    # Collapsed cargo, tarp, timber and a spare wheel.
    b.beam((-0.76, 1.48, 0.42), (0.42, 1.66, 1.22), 0.10, 0.085, 0.08, 0.07, "wood_dark")
    b.beam((-0.36, 1.48, 1.64), (0.54, 1.44, 2.02), 0.085, 0.080, 0.07, 0.07, "charred")
    b.beam((0.32, 1.50, 0.18), (0.88, 1.82, 0.74), 0.08, 0.075, 0.065, 0.060, "wood_dark")
    b.ellipsoid((0.28, 1.62, 1.02), (0.48, 0.21, 0.54), "canvas_dark", 11, 5)
    for k in range(4):
        b.cylinder((-0.34 + k * 0.18, 1.56, 1.12), (-0.18 + k * 0.18, 1.72, 1.30), 0.040, 0.032, "brass", 8)
    b.box((0.56, 1.50, 1.68), (0.46, 0.18, 0.34), "metal_rust", basis_from_euler(0.0, 22.0, 14.0))
    b.cylinder((0.96, 1.62, 1.86), (1.16, 1.62, 1.86), 0.42, 0.42, "charred", 16)
    b.ring((0.94, 1.62, 1.86), (0.98, 1.62, 1.86), 0.445, 0.395, "metal_rust", 16)
    b.cylinder((1.18, 1.62, 1.86), (1.24, 1.62, 1.86), 0.11, 0.11, "steel_dark", 8)
    # Scorched ground, dropped tailgate, tyre and debris around the truck.
    b.ellipsoid((0.0, 0.045, -0.2), (1.98, 0.075, 2.86), "charred", 12, 4)
    b.box((0.0, 0.10, 2.72), (1.74, 0.075, 0.90), "metal_rust", basis_from_euler(10.0, 4.0, 0.0))
    b.box((0.0, 0.135, 2.84), (1.60, 0.035, 0.78), "charred", basis_from_euler(10.0, 4.0, 0.0))
    b.ring((1.34, 0.11, 0.48), (1.58, 0.11, 0.48), 0.24, 0.16, "charred", 14)
    b.cylinder((1.50, 0.11, 0.48), (1.60, 0.11, 0.48), 0.12, 0.12, "metal_rust", 10)
    for pos, radii, mat in (
        ((1.42, 0.10, 0.48), (0.26, 0.12, 0.20), "rock_dark"),
        ((-1.34, 0.10, -1.02), (0.22, 0.11, 0.18), "charred"),
        ((1.18, 0.09, 2.52), (0.18, 0.10, 0.15), "rock_dark"),
        ((-1.16, 0.08, 2.28), (0.16, 0.09, 0.14), "metal_rust"),
    ):
        if mat == "rock_dark":
            b.faceted_rock(pos, radii, mat, 81, 7, 3)
        else:
            b.ellipsoid(pos, radii, mat, 8, 4)
    b.box((0.72, 0.16, 2.24), (0.52, 0.28, 0.38), "wood_dark", basis_from_euler(0.0, 22.0, 8.0))
    b.box((0.72, 0.32, 2.24), (0.54, 0.035, 0.40), "steel_dark", basis_from_euler(0.0, 22.0, 8.0))
    b.beam((-0.72, 0.12, 2.02), (-0.42, 0.10, 2.72), 0.075, 0.060, 0.050, 0.045, "charred")
    b.beam((0.22, 0.10, -2.58), (0.72, 0.08, -2.84), 0.080, 0.055, 0.050, 0.040, "metal_rust")
    b.ellipsoid((-1.42, 0.05, 0.94), (0.26, 0.06, 0.18), "grass", 8, 4)


def _prop_bush(b: ObjBuilder) -> None:
    # Low dense shrub: forked woody stems, layered leaf clumps, outer sprigs, moss and stones.
    stems = (
        ((-0.10, 0.0, 0.05), (-0.22, 0.44, 0.12), (-0.44, 0.68, 0.20)),
        ((0.14, 0.0, -0.04), (0.34, 0.40, -0.10), (0.52, 0.74, -0.18)),
        ((0.02, 0.0, 0.10), (0.04, 0.40, 0.34), (0.14, 0.78, 0.44)),
        ((-0.06, 0.0, -0.12), (-0.20, 0.36, -0.32), (-0.46, 0.62, -0.42)),
        ((0.18, 0.0, 0.12), (0.48, 0.26, 0.24), (0.72, 0.44, 0.28)),
    )
    for p0, p1, p2 in stems:
        b.cylinder(p0, p1, 0.048, 0.028, "bark", 7)
        b.cylinder(p1, p2, 0.028, 0.010, "bark", 6)
    clumps = (
        ((0.0, 0.60, 0.02), (0.64, 0.50, 0.58), "pine"),
        ((-0.44, 0.46, 0.20), (0.46, 0.38, 0.42), "pine_dark"),
        ((0.46, 0.50, -0.16), (0.48, 0.42, 0.44), "pine"),
        ((0.14, 0.84, 0.18), (0.42, 0.34, 0.40), "pine_dark"),
        ((-0.18, 0.76, -0.28), (0.44, 0.34, 0.40), "pine"),
        ((0.28, 0.34, 0.46), (0.36, 0.28, 0.34), "pine_dark"),
        ((-0.40, 0.34, -0.36), (0.32, 0.26, 0.30), "pine"),
        ((0.70, 0.30, 0.24), (0.30, 0.24, 0.32), "pine_dark"),
        ((-0.10, 0.34, 0.54), (0.34, 0.24, 0.28), "pine"),
        ((0.26, 0.56, -0.50), (0.32, 0.26, 0.30), "pine_dark"),
        ((-0.58, 0.62, -0.12), (0.28, 0.22, 0.28), "pine"),
    )
    for pos, radii, mat in clumps:
        b.ellipsoid(pos, radii, mat, 10, 6)
    # Outer leaf sprigs and small twig tips breaking up the silhouette.
    for i in range(14):
        ang = math.radians(i * 25.7 + 12.0)
        radius = 0.48 + 0.16 * math.sin(i * 1.7)
        y = 0.34 + 0.34 * (0.5 + 0.5 * math.cos(i * 2.1))
        mat = "pine" if i % 3 else "pine_dark"
        b.ellipsoid((math.cos(ang) * radius, y, math.sin(ang) * radius * 0.82),
                    (0.20 + 0.04 * math.sin(i), 0.13, 0.17), mat,
                    7, 4, basis_from_euler(15.0 * math.sin(i * 2.2), math.degrees(ang), 18.0 * math.cos(i)))
        if i % 4 == 0:
            b.cylinder((math.cos(ang) * radius * 0.7, y - 0.10, math.sin(ang) * radius * 0.6),
                       (math.cos(ang) * radius * 1.18, y + 0.06, math.sin(ang) * radius * 1.0), 0.016, 0.006, "bark", 5)
    # Moss/grass ground cover and stones at the base.
    b.ellipsoid((-0.70, 0.06, 0.50), (0.17, 0.08, 0.14), "moss", 8, 4)
    b.ellipsoid((0.56, 0.06, -0.54), (0.15, 0.07, 0.13), "rock_dark", 8, 4)
    b.ellipsoid((0.18, 0.05, 0.66), (0.22, 0.06, 0.15), "grass", 8, 4)
    b.ellipsoid((-0.42, 0.05, -0.62), (0.18, 0.05, 0.13), "moss", 8, 4)


def _prop_hedgerow(b: ObjBuilder) -> None:
    # Field boundary: earthen bank with dense hawthorn growth, gnarled branches, brambles and wire.
    for i, x in enumerate((-1.86, -1.12, -0.36, 0.42, 1.16, 1.86)):
        b.faceted_rock((x, 0.25, 0.02 if i % 2 else -0.02), (0.62, 0.36, 0.72), "earth" if i % 2 == 0 else "earth_dark", i + 3, 9, 4)
    for i, x in enumerate((-1.46, -0.72, 0.04, 0.80, 1.50)):
        b.faceted_rock((x, 0.20, 0.0), (0.72, 0.30, 0.84), "earth_dark" if i % 2 == 0 else "earth", i + 13, 9, 4)
    # Main foliage mass with varied lobes and an irregular top line.
    for i in range(11):
        x = -1.84 + i * 0.368
        y = 0.94 + (0.15 if i % 2 == 0 else -0.04) + 0.08 * math.sin(i * 1.9)
        z = 0.10 if i % 2 == 0 else -0.12
        mat = "pine" if i % 3 != 1 else "pine_dark"
        b.ellipsoid((x, y, z), (0.60, 0.58 + 0.08 * math.cos(i), 0.62), mat, 10, 6)
        b.ellipsoid((x + 0.16, y + 0.34, -z), (0.40, 0.38, 0.42), "pine_dark" if i % 2 == 0 else "pine", 9, 5)
        b.ellipsoid((x - 0.22, y - 0.30, z * 0.6), (0.36, 0.28, 0.44), mat, 8, 5)
    # Outer leaf clusters to break up the silhouette.
    for i in range(16):
        x = -1.96 + (i % 8) * 0.56 + (0.12 if i > 7 else 0.0)
        y = 1.24 + (i // 8) * 0.34 + 0.10 * math.sin(i * 2.3)
        z = -0.42 if i % 3 == 0 else (0.40 if i % 3 == 1 else 0.04)
        b.ellipsoid((x, y, z), (0.26, 0.20, 0.24), "pine" if i % 2 else "pine_dark", 8, 4,
                    basis_from_euler(12.0 * math.sin(i), 25.0 * math.cos(i), 0.0))
    # Gnarled stems, brambles and thorny twigs visible under the foliage.
    for i, x in enumerate((-1.58, -1.02, -0.38, 0.26, 0.88, 1.46, 1.88)):
        lean = 0.10 * math.sin(i * 1.7)
        b.cylinder((x, 0.34, 0.04), (x + lean, 1.40, -0.06), 0.060, 0.024, "bark", 7)
        b.beam((x, 0.74, 0.02), (x + 0.44 * (1 if i % 2 else -1), 1.10, 0.30), 0.036, 0.040, 0.018, 0.020, "bark")
        b.beam((x + lean, 1.06, -0.04), (x - 0.30 * (1 if i % 2 else -1), 1.44, -0.24), 0.026, 0.030, 0.012, 0.014, "bark")
    for i in range(7):
        x = -1.86 + i * 0.62
        b.cylinder((x, 0.48, 0.52), (x + 0.26, 0.86, 0.66), 0.026, 0.010, "bark", 5)
        b.cylinder((x + 0.08, 0.60, -0.44), (x + 0.32, 0.94, -0.62), 0.022, 0.008, "bark", 5)
    # Rusted wire strand, stones, moss and long grass at the foot of the bank.
    b.cylinder((-2.10, 0.72, 0.36), (0.0, 0.66, 0.42), 0.015, 0.015, "steel_dark", 5, caps=False)
    b.cylinder((0.0, 0.66, 0.42), (2.10, 0.70, 0.34), 0.015, 0.015, "steel_dark", 5, caps=False)
    for x in (-1.40, -0.42, 0.64, 1.56):
        b.box((x, 0.70, 0.40), (0.030, 0.070, 0.070), "steel_dark", basis_from_euler(28.0, 0.0, 40.0))
    for pos, radii, mat in (
        ((-1.96, 0.11, 0.68), (0.21, 0.12, 0.17), "rock"),
        ((1.92, 0.11, -0.62), (0.19, 0.11, 0.16), "moss"),
        ((0.62, 0.08, 0.78), (0.28, 0.07, 0.18), "grass"),
        ((-0.66, 0.08, -0.72), (0.26, 0.07, 0.17), "grass"),
        ((-1.10, 0.09, 0.64), (0.22, 0.07, 0.15), "grass"),
        ((1.26, 0.09, 0.62), (0.20, 0.07, 0.14), "grass"),
    ):
        if mat == "grass":
            b.ellipsoid(pos, radii, mat, 9, 4)
        else:
            b.faceted_rock(pos, radii, mat, 91, 8, 3)


def _prop_rubble_pile(b: ObjBuilder) -> None:
    # Collapsed masonry, brick scatter, plaster slabs, roof tiles and splintered timbers.
    b.faceted_rock((0.0, 0.20, 0.0), (1.28, 0.42, 0.90), "earth_dark", 101, 10, 4)
    # Large broken wall chunks and plaster slabs with rotated facets.
    chunks = (
        ((-0.52, 0.26, 0.18), (0.56, 0.22, 0.34), "brick", (8.0, 24.0, 12.0)),
        ((0.34, 0.30, -0.14), (0.60, 0.22, 0.34), "brick_dark", (-6.0, -18.0, 8.0)),
        ((0.64, 0.22, 0.34), (0.46, 0.18, 0.28), "brick", (14.0, 32.0, -8.0)),
        ((-0.14, 0.52, 0.06), (0.48, 0.20, 0.30), "plaster_dark", (6.0, 12.0, 18.0)),
        ((-0.88, 0.20, -0.32), (0.42, 0.17, 0.28), "brick_dark", (-10.0, 44.0, 4.0)),
        ((0.12, 0.24, 0.54), (0.36, 0.17, 0.26), "plaster", (12.0, -26.0, 10.0)),
        ((1.00, 0.18, -0.24), (0.40, 0.17, 0.27), "stone_dark", (0.0, 16.0, -12.0)),
        ((-0.64, 0.42, -0.44), (0.44, 0.16, 0.26), "plaster_dark", (-8.0, 12.0, -14.0)),
        ((0.62, 0.44, -0.36), (0.36, 0.15, 0.24), "brick", (10.0, -22.0, 16.0)),
    )
    for pos, size, mat, rot in chunks:
        b.box(pos, size, mat, basis_from_euler(*rot))
    # Individual bricks scattered across and around the heap with staggered orientations.
    for i in range(22):
        ang = i * 2.399
        rad = 0.30 + (i % 7) * 0.19
        x = math.cos(ang) * rad * 1.28
        z = math.sin(ang) * rad * 0.90
        y = 0.10 + (i % 5) * 0.075 + max(0.0, 0.26 - rad * 0.16)
        mat = "brick" if i % 3 else "brick_dark"
        b.box((x, y, z), (0.165, 0.070, 0.078), mat,
              basis_from_euler(24.0 * math.sin(i * 1.7), i * 37.0, 18.0 * math.cos(i * 2.1)))
    # Broken roof tiles, charred beams and splintered timber ends.
    tiles = (
        ((0.42, 0.46, 0.30), (0.66, 0.045, 0.48), "roof_dark", (16.0, 24.0, -12.0)),
        ((-0.36, 0.46, 0.34), (0.44, 0.042, 0.34), "roof", (-12.0, -34.0, 14.0)),
        ((0.12, 0.58, -0.32), (0.50, 0.040, 0.36), "roof_dark", (22.0, 8.0, 8.0)),
        ((0.82, 0.26, 0.54), (0.34, 0.038, 0.28), "roof", (8.0, 42.0, -20.0)),
    )
    for pos, size, mat, rot in tiles:
        b.box(pos, size, mat, basis_from_euler(*rot))
    for pos, size, rot in (
        ((-0.22, 0.48, -0.14), (1.02, 0.095, 0.115), (18.0, 28.0, 26.0)),
        ((0.18, 0.40, 0.36), (0.88, 0.085, 0.105), (-12.0, -40.0, 38.0)),
        ((-0.82, 0.22, 0.40), (0.72, 0.075, 0.090), (10.0, 32.0, -16.0)),
    ):
        b.box(pos, size, "charred", basis_from_euler(*rot))
    b.beam((0.26, 0.28, -0.26), (0.90, 0.72, -0.54), 0.070, 0.085, 0.042, 0.052, "charred")
    b.beam((-0.30, 0.22, 0.42), (-0.92, 0.54, 0.70), 0.060, 0.075, 0.035, 0.045, "wood_dark")
    for k in range(3):
        b.beam((0.86, 0.68, -0.50 + k * 0.06), (1.12, 0.76, -0.62 + k * 0.08), 0.020, 0.030, 0.006, 0.008, "charred")
    # Bent pipe/rebar, stones, dust mounds and plaster crumbs.
    b.cylinder((-1.12, 0.10, 0.16), (-0.54, 0.58, 0.42), 0.030, 0.026, "steel_dark", 7)
    b.cylinder((-0.54, 0.58, 0.42), (-0.28, 0.66, 0.32), 0.026, 0.024, "metal_rust", 7)
    for pos, radii, mat, seed in (
        ((-1.12, 0.11, 0.34), (0.22, 0.12, 0.18), "rock", 111),
        ((0.92, 0.12, 0.56), (0.24, 0.12, 0.19), "rock_dark", 112),
        ((0.30, 0.66, -0.06), (0.26, 0.17, 0.24), "brick_dark", 113),
        ((-0.62, 0.13, -0.64), (0.20, 0.10, 0.17), "brick", 114),
        ((-1.32, 0.09, -0.18), (0.18, 0.10, 0.15), "plaster", 115),
        ((1.18, 0.08, 0.02), (0.16, 0.09, 0.14), "plaster_dark", 116),
    ):
        b.faceted_rock(pos, radii, mat, seed, 7, 3)
    for pos, radii, mat in (
        ((-0.86, 0.07, 0.68), (0.30, 0.08, 0.18), "earth_dark"),
        ((0.74, 0.06, -0.72), (0.28, 0.07, 0.17), "earth"),
        ((1.24, 0.05, 0.44), (0.20, 0.06, 0.14), "grass"),
    ):
        b.ellipsoid(pos, radii, mat, 8, 4)


def _prop_grass_tuft(b: ObjBuilder) -> None:
    # Low clump of grass blades for MultiMesh scatter, base y=0, height ~0.56.
    b.ellipsoid((0.0, 0.025, 0.0), (0.15, 0.035, 0.14), "earth_dark", 7, 3)
    blades = (
        (0.0, 0.0, 0.0, 0.50, 0.14, 0.042, "grass"),
        (0.10, 0.04, 40.0, 0.40, -0.14, 0.036, "grass"),
        (-0.10, 0.06, 110.0, 0.44, 0.10, 0.034, "grass"),
        (0.04, -0.10, 70.0, 0.36, 0.18, 0.032, "straw_dark"),
        (-0.06, -0.08, 150.0, 0.52, 0.10, 0.040, "grass"),
        (0.16, -0.04, 20.0, 0.31, 0.20, 0.030, "grass"),
        (-0.15, 0.0, 90.0, 0.38, -0.12, 0.032, "grass"),
        (0.02, 0.15, 130.0, 0.29, 0.10, 0.028, "straw"),
        (-0.02, 0.02, 200.0, 0.56, 0.03, 0.036, "grass"),
        (0.13, 0.12, 55.0, 0.33, -0.16, 0.028, "grass"),
        (-0.15, 0.12, 165.0, 0.37, -0.10, 0.030, "grass"),
        (-0.04, -0.15, 250.0, 0.34, 0.14, 0.028, "straw_dark"),
        (0.19, 0.02, 300.0, 0.28, 0.12, 0.024, "grass"),
        (-0.18, -0.08, 230.0, 0.30, 0.16, 0.026, "straw"),
    )
    for bx, bz, yaw_deg, h, lean, width, mat in blades:
        a = math.radians(yaw_deg)
        side = (math.cos(a), 0.0, math.sin(a))
        lean_dir = (-math.sin(a), 0.0, math.cos(a))
        wx = side[0] * width * 0.5
        wz = side[2] * width * 0.5
        p0 = (bx - wx, 0.0, bz - wz)
        p1 = (bx + wx, 0.0, bz + wz)
        mid_c = (bx + lean_dir[0] * lean * 0.35, h * 0.52, bz + lean_dir[2] * lean * 0.35)
        mid_l = (mid_c[0] - wx * 0.78, mid_c[1], mid_c[2] - wz * 0.78)
        mid_r = (mid_c[0] + wx * 0.78, mid_c[1], mid_c[2] + wz * 0.78)
        tip = (bx + lean_dir[0] * lean, h, bz + lean_dir[2] * lean)
        out_base = (side[0], 0.25, side[2])
        for sign in (1.0, -1.0):
            out = (out_base[0] * sign, out_base[1], out_base[2] * sign)
            b.tri(p0, p1, mid_r, mat, out)
            b.tri(p0, mid_r, mid_l, mat, out)
            b.tri(mid_l, mid_r, tip, mat, out)
        if h > 0.42:
            # Occasional seed head on the tallest blades.
            b.ellipsoid((tip[0], tip[1] - 0.015, tip[2]), (0.016, 0.045, 0.016), "straw", 5, 3)
            b.cylinder((tip[0], tip[1] - 0.05, tip[2]), (tip[0], tip[1] + 0.03, tip[2]), 0.005, 0.004, "straw", 4)


def _prop_stone_wall(b: ObjBuilder) -> None:
    # Dry-stone field wall: earth core, irregular stacked courses, coping stones, gap and moss.
    b.box((0.0, 0.10, 0.0), (3.84, 0.20, 0.78), "earth_dark")
    for base_y, h, widths, offset in (
        (0.34, 0.29, (0.64, 0.58, 0.70, 0.52, 0.66, 0.70), 0.00),
        (0.64, 0.28, (0.52, 0.72, 0.60, 0.74, 0.56, 0.64), 0.16),
        (0.94, 0.26, (0.70, 0.58, 0.68, 0.62, 0.56), 0.06),
        (1.12, 0.20, (0.48, 0.60, 0.54, 0.44), 0.24),
    ):
        x = -1.92 + offset - 0.1
        for col_i, w in enumerate(widths):
            if x + w > 1.96:
                w = 1.96 - x
            if w <= 0.10:
                continue
            cx = x + w * 0.5
            x += w + 0.015
            mat_i = (int(base_y * 100) + col_i) % 4
            mat = "stone" if mat_i == 0 else ("stone_dark" if mat_i == 1 else "rock")
            jitter_y = 0.018 * math.sin(col_i * 2.3 + base_y * 9.0)
            depth = 0.66 - 0.04 * (col_i % 3) + 0.03 * math.sin(col_i * 1.7)
            zoff = 0.03 * math.sin(col_i * 1.4 + base_y * 4.0)
            # Main rounded fieldstone plus chipped corner chips.
            b.faceted_rock((cx, base_y + jitter_y, zoff), (w * 0.48, h * 0.56, depth * 0.5), mat,
                           200 + int(base_y * 100) * 7 + col_i, 8, 4)
            if col_i % 2 == 0:
                b.box((cx, base_y + jitter_y + h * 0.16, zoff), (w * 0.76, h * 0.52, depth * 0.84), mat,
                      basis_from_euler(0.0, 2.0 * math.sin(col_i), 2.0 * math.cos(col_i + base_y)))
            # Small infill chinking stones between larger blocks.
            if col_i % 2 == 1:
                b.faceted_rock((cx - w * 0.18, base_y - h * 0.28, depth * 0.34), (w * 0.13, h * 0.15, depth * 0.13),
                               "rock" if mat_i % 2 else "stone_dark", 260 + col_i, 6, 3)
    # Coping stones along the crest, leaving a broken gap around x=0.2..0.75.
    for i, x in enumerate((-1.58, -0.86, -0.16, 0.92, 1.58)):
        if i == 2:
            continue
        mat = "stone_dark" if i % 2 else "stone"
        b.box((x, 1.22 + 0.015 * math.sin(i * 1.9), 0.01 * (i - 2)), (0.68, 0.17, 0.76), mat,
              basis_from_euler(1.0 * math.cos(i), 0.0, 2.5 * math.sin(i * 1.4)))
        b.box((x, 1.32, 0.02), (0.52, 0.055, 0.62), "rock" if i % 2 else "stone_dark",
              basis_from_euler(0.0, 0.0, -1.8 * math.cos(i)))
    # Fallen stones and rubble below the gap and at the wall ends.
    for pos, radii, mat, seed in (
        ((0.36, 0.10, 0.54), (0.25, 0.15, 0.19), "stone", 301),
        ((0.56, 0.08, 0.56), (0.17, 0.11, 0.14), "rock", 302),
        ((0.18, 0.08, 0.60), (0.14, 0.10, 0.12), "stone_dark", 303),
        ((-0.54, 0.10, 0.50), (0.23, 0.13, 0.18), "stone", 304),
        ((1.96, 0.11, -0.24), (0.24, 0.14, 0.20), "stone_dark", 305),
        ((-1.98, 0.09, 0.30), (0.21, 0.11, 0.17), "rock", 306),
        ((0.24, 0.78, 0.36), (0.24, 0.12, 0.11), "stone_dark", 307),
        ((-0.60, 0.98, 0.22), (0.20, 0.11, 0.10), "rock", 308),
    ):
        b.faceted_rock(pos, radii, mat, seed, 7, 3)
    # Moss cushions, lichen patches and grass at the base.
    for pos, radii, mat in (
        ((-1.26, 0.98, 0.08), (0.36, 0.20, 0.34), "moss"),
        ((1.10, 0.92, -0.18), (0.30, 0.17, 0.30), "moss"),
        ((-0.46, 0.36, 0.34), (0.22, 0.16, 0.12), "moss"),
        ((0.96, 0.34, 0.32), (0.18, 0.12, 0.11), "moss"),
        ((-1.64, 0.20, 0.40), (0.14, 0.09, 0.10), "moss"),
    ):
        b.ellipsoid(pos, radii, mat, 9, 4)
    for pos, radii in (
        ((-1.44, 0.07, 0.50), (0.26, 0.07, 0.16)),
        ((1.42, 0.07, 0.48), (0.24, 0.07, 0.15)),
        ((0.02, 0.07, 0.52), (0.20, 0.06, 0.13)),
        ((-0.72, 0.06, -0.44), (0.20, 0.06, 0.13)),
    ):
        b.ellipsoid(pos, radii, "grass", 8, 4)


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


def _compose_full_soldier(b: ObjBuilder, style: str, gun_fn) -> None:
    if style == "ally":
        _add_soldier_body(b, "uniform_ally", "uniform_ally_dark", "helmet_ally", True)
        leg_uniform, leg_dark = "uniform_ally", "uniform_ally_dark"
        sleeve, arm_dark, glove = "sleeve_ally", "uniform_ally_dark", "glove"
    elif style == "officer":
        _add_soldier_body(b, "uniform_enemy", "uniform_enemy_dark", "cap", True)
        leg_uniform, leg_dark = "uniform_enemy", "uniform_enemy_dark"
        sleeve, arm_dark, glove = "sleeve_enemy", "uniform_enemy_dark", "glove_enemy"
    else:
        _add_soldier_body(b, "uniform_enemy", "uniform_enemy_dark", "helmet_enemy", True)
        leg_uniform, leg_dark = "uniform_enemy", "uniform_enemy_dark"
        sleeve, arm_dark, glove = "sleeve_enemy", "uniform_enemy_dark", "glove_enemy"
    for sx in (-0.125, 0.125):
        with b.placed((sx, 0.0, 0.0)):
            _build_leg(b, leg_uniform, leg_dark, True)
    with b.placed((-0.245, 0.37, 0.0)):
        _build_arm(b, -1.0, sleeve, arm_dark, glove, True)
    with b.placed((0.245, 0.37, 0.0)):
        _build_arm(b, 1.0, sleeve, arm_dark, glove, True)
    with b.placed((0.10, 0.24, 0.17), 180.0):
        gun_fn(b)


def _full_ally(b: ObjBuilder) -> None:
    _compose_full_soldier(b, "ally", _gun_rifle_m24)


def _full_enemy(b: ObjBuilder) -> None:
    _compose_full_soldier(b, "enemy", _gun_rifle_30cal)


def _full_officer(b: ObjBuilder) -> None:
    _compose_full_soldier(b, "officer", _gun_rifle_30cal)


def _view(name: str, gun_fn, right_palm: Vec3, left_palm: Vec3) -> "callable":
    def build() -> ObjBuilder:
        b = ObjBuilder(name)
        gun_fn(b)
        _add_view_arm(b, right_palm, 1.0)
        _add_view_arm(b, left_palm, -1.0)
        return b

    return build


def _view_gun(name: str, gun_fn) -> "callable":
    def build() -> ObjBuilder:
        b = ObjBuilder(name)
        gun_fn(b, True)
        return b

    return build


def build_registry() -> "OrderedDict[str, callable]":
    """Return model filename stem -> builder callable for the full asset set."""
    reg: "OrderedDict[str, callable]" = OrderedDict()

    # Weapon-only world meshes (muzzle points -Z, stock +Z).
    reg["rifle_m24"] = _part("rifle_m24", lambda b: _gun_rifle_m24(b, False))
    reg["pistol_1911"] = _part("pistol_1911", lambda b: _gun_pistol_1911(b, False))
    reg["mg_browning"] = _part("mg_browning", lambda b: _gun_mg_browning(b, False))
    reg["shotgun_12ga"] = _part("shotgun_12ga", lambda b: _gun_shotgun_12ga(b, False))
    reg["rifle_30cal"] = _part("rifle_30cal", lambda b: _gun_rifle_30cal(b, False))

    # High-detail first-person weapon meshes (gun only; rigged first-person arms
    # come from the selected mercenary's GLB character skeleton and PBR maps).
    reg["view_rifle_m24"] = _view_gun("view_rifle_m24", _gun_rifle_m24)
    reg["view_pistol_1911"] = _view_gun("view_pistol_1911", _gun_pistol_1911)
    reg["view_mg_browning"] = _view_gun("view_mg_browning", _gun_mg_browning)
    reg["view_shotgun_12ga"] = _view_gun("view_shotgun_12ga", _gun_shotgun_12ga)
    reg["view_rifle_30cal"] = _view_gun("view_rifle_30cal", _gun_rifle_30cal)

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
    # Deduplicate and sort vertex/UV/normal tables by their formatted keys so
    # output is byte-identical across platforms even when libm rounding changes
    # the order in which equal geometry is first encountered.
    verts_by_key: Dict[Tuple[str, str, str], Vec3] = {}
    norms_by_key: Dict[Tuple[str, str, str], Vec3] = {}
    uvs_by_key: Dict[Tuple[str, str], Tuple[float, float]] = {}
    raw_faces_by_mat: "OrderedDict[str, List[Tuple[Tuple[str, str, str], Tuple[str, str], Tuple[str, str], Tuple[str, str, str], Tuple[str, str], Tuple[str, str], Tuple[str, str, str], Tuple[str, str], Tuple[str, str]]]]" = (
        OrderedDict()
    )

    for mat, tris in b.tris.items():
        if mat not in MATERIALS:
            raise KeyError(f"unknown material: {mat}")
        out_raw = raw_faces_by_mat.setdefault(mat, [])
        for tri in tris:
            corner_keys = []
            for pos, normal in tri:
                if vlen(normal) < 1.0e-6:
                    normal = (0.0, 1.0, 0.0)
                n = vnorm(normal)
                vkey = (_fmt(pos[0]), _fmt(pos[1]), _fmt(pos[2]))
                verts_by_key.setdefault(vkey, pos)
                ax, ay, az = abs(n[0]), abs(n[1]), abs(n[2])
                longest = max(ax, ay, az)
                # Treat near-equal components as ties so tiny libm differences cannot
                # flip the projection axis between platforms.
                if ay >= longest - 1.0e-4:
                    u, v = pos[0], pos[2]
                elif ax >= longest - 1.0e-4:
                    u, v = pos[2], pos[1]
                else:
                    u, v = pos[0], pos[1]
                u *= 0.5
                v *= 0.5
                tkey = (_fmt(u), _fmt(v))
                uvs_by_key.setdefault(tkey, (u, v))
                nkey = (_fmt(n[0]), _fmt(n[1]), _fmt(n[2]))
                norms_by_key.setdefault(nkey, n)
                corner_keys.append((vkey, tkey, nkey))
            if len({corner_keys[0][0], corner_keys[1][0], corner_keys[2][0]}) < 3:
                continue
            out_raw.append(
                (
                    corner_keys[0][0], corner_keys[1][0], corner_keys[2][0],
                    corner_keys[0][1], corner_keys[1][1], corner_keys[2][1],
                    corner_keys[0][2], corner_keys[1][2], corner_keys[2][2],
                )
            )

    vkeys_sorted = sorted(verts_by_key.keys())
    tkeys_sorted = sorted(uvs_by_key.keys())
    nkeys_sorted = sorted(norms_by_key.keys())
    v_remap = {key: index + 1 for index, key in enumerate(vkeys_sorted)}
    t_remap = {key: index + 1 for index, key in enumerate(tkeys_sorted)}
    n_remap = {key: index + 1 for index, key in enumerate(nkeys_sorted)}
    verts = [verts_by_key[key] for key in vkeys_sorted]
    uvs = [uvs_by_key[key] for key in tkeys_sorted]
    norms = [norms_by_key[key] for key in nkeys_sorted]

    faces_by_mat: "OrderedDict[str, List[Tuple[int, int, int, int, int, int, int, int, int]]]" = OrderedDict()
    for mat, raw_faces in raw_faces_by_mat.items():
        out_faces = faces_by_mat.setdefault(mat, [])
        for entry in raw_faces:
            out_faces.append(
                (
                    v_remap[entry[0]], v_remap[entry[1]], v_remap[entry[2]],
                    t_remap[entry[3]], t_remap[entry[4]], t_remap[entry[5]],
                    n_remap[entry[6]], n_remap[entry[7]], n_remap[entry[8]],
                )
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
