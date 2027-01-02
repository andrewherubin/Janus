"""Deterministic WW1 look-dev terrain patch compiler (pure Python stdlib).

Builds a 128 x 128 m patch at 0.5 m / 16-bit resolution containing a 30 m
crenellated fire-bay trench section, a communication trench approach, shell
craters, a muddy track, splat/control maps, water bodies and prebuilt meshes
for the Gate 1 look-dev lab. All geometry, masks and noise are deterministic
from SEED; no third-party packages are required.

Outputs (to --out, default game/assets/eras/ww1/terrain):
  terrain_patch_128m.height16.bin  257x257 little-endian uint16 heights
  terrain_patch_128m.meta.json     bounds, water bodies, trench metrics
  terrain_patch_128m.splat_hero.bin 512x512 RGBA8 [mud, clay, earth, wetness]
  terrain_patch_128m.splat_extra.bin 512x512 RGBA8 [scorch, gravel, rubble, subsoil]
  terrain_patch_128m.noise.bin     512x512 RGBA8 tileable detail normal/breakup wet LUT
  terrain_patch_128m.mesh.bin      heightfield render mesh (pos/normal/color/idx)
  terrain_patch_128m.strip.bin     corridor strip mesh along the trench corridor
  terrain_patch_128m.water.bin     separate depth-faded water/puddle mesh
  terrain_patch_128m.fixtures.json quantized-height parity fixtures
"""

from __future__ import annotations

import argparse
import json
import math
import struct
import zlib
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

SEED = 1916
PATCH_SIZE = 128.0
HALF = PATCH_SIZE * 0.5
CELL = 0.5
N = int(PATCH_SIZE / CELL) + 1
SPLAT_RES = 512
NOISE_RES = 512
MIN_H = -4.0
MAX_H = 6.0
MESH_MAGIC = b"JTM1"
DEFAULT_OUT = Path(__file__).resolve().parents[2] / "game" / "assets" / "eras" / "ww1" / "terrain"

# Trench cross-section parameters (metres); validated against WW1 standards.
BAY_DEPTH = 2.30
BAY_FLOOR_REAR = -0.72
BAY_FLOOR_FRONT = 0.56
BAY_STEP_H = 0.33
BAY_STEP_RUN = 0.10
BAY_STEP_WIDTH = 0.48
BAY_SLOPE_RUN = 0.58
BAY_TOP_REAR = BAY_FLOOR_REAR - BAY_SLOPE_RUN
BAY_TOP_FRONT = BAY_FLOOR_FRONT + BAY_STEP_RUN + BAY_STEP_WIDTH + BAY_SLOPE_RUN
PARAPET_WIDTH = 1.25
PARAPET_HEIGHT = 0.50
PARADOS_WIDTH = 1.00
PARADOS_HEIGHT = 0.28
COMM_DEPTH = 2.15
COMM_FLOOR_HALF = 0.52
COMM_SLOPE_RUN = 0.52
COMM_TOP = COMM_FLOOR_HALF + COMM_SLOPE_RUN
COMM_BERM_WIDTH = 0.65
COMM_BERM_HEIGHT = 0.22
CORRIDOR_FADE_IN = 1.20
CORRIDOR_FADE_OUT = 3.20
STRIP_LIMIT = 3.05
STRIP_OFFSET = 0.045


def clamp(v: float, lo: float, hi: float) -> float:
    if v < lo:
        return lo
    if v > hi:
        return hi
    return v


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def smoothstep(e0: float, e1: float, x: float) -> float:
    if e0 == e1:
        return 0.0 if x < e0 else 1.0
    t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------
# Deterministic value noise (no third-party libs)
# ---------------------------------------------------------------------------

def _hash2(ix: int, iz: int, seed: int) -> float:
    n = (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n ^= n >> 16
    return (n & 0xFFFFFF) / 16777216.0


def value_noise(x: float, z: float, seed: int) -> float:
    ix = math.floor(x)
    iz = math.floor(z)
    fx = x - ix
    fz = z - iz
    ux = fx * fx * (3.0 - 2.0 * fx)
    uz = fz * fz * (3.0 - 2.0 * fz)
    a = _hash2(ix, iz, seed)
    b = _hash2(ix + 1, iz, seed)
    c = _hash2(ix, iz + 1, seed)
    d = _hash2(ix + 1, iz + 1, seed)
    return lerp(lerp(a, b, ux), lerp(c, d, ux), uz)


def fbm(x: float, z: float, octaves: int, seed: int, gain: float = 0.5, lac: float = 2.03) -> float:
    total = 0.0
    amp = 1.0
    norm = 0.0
    fx = x
    fz = z
    for i in range(octaves):
        total += amp * value_noise(fx, fz, seed + i * 101)
        norm += amp
        amp *= gain
        fx = fx * lac + 17.3
        fz = fz * lac - 9.1
    return (total / norm) * 2.0 - 1.0


def periodic_value_noise(u: float, v: float, period: int, seed: int) -> float:
    ix = math.floor(u)
    iz = math.floor(v)
    fx = u - ix
    fz = v - iz
    ux = fx * fx * (3.0 - 2.0 * fx)
    uz = fz * fz * (3.0 - 2.0 * fz)
    x0 = ix % period
    x1 = (ix + 1) % period
    z0 = iz % period
    z1 = (iz + 1) % period
    a = _hash2(x0, z0, seed)
    b = _hash2(x1, z0, seed)
    c = _hash2(x0, z1, seed)
    d = _hash2(x1, z1, seed)
    return lerp(lerp(a, b, ux), lerp(c, d, ux), uz)


def tile_fbm(u: float, v: float, period: int, octaves: int, seed: int) -> float:
    total = 0.0
    amp = 1.0
    norm = 0.0
    p = period
    fu = u
    fv = v
    for i in range(octaves):
        total += amp * periodic_value_noise(fu, fv, p, seed + i * 37)
        norm += amp
        amp *= 0.5
        fu *= 2.0
        fv *= 2.0
        p *= 2
    return total / norm


# ---------------------------------------------------------------------------
# Trench grammar: 30 m crenellated fire-bay line + communication trench
# ---------------------------------------------------------------------------

@dataclass
class Segment:
    ax: float
    az: float
    bx: float
    bz: float
    kind: str  # bay | traverse | comm
    s0: float
    s1: float
    group: str  # main | comm
    tx: float = 0.0
    tz: float = 0.0
    length: float = 0.0

    def __post_init__(self) -> None:
        dx = self.bx - self.ax
        dz = self.bz - self.az
        self.length = math.hypot(dx, dz)
        self.tx = dx / self.length
        self.tz = dz / self.length


def build_segments() -> List[Segment]:
    fwd = 1.45
    rear = -1.45
    pts_main: List[Tuple[float, float, str, float, float]] = [
        (-14.30, fwd, "bay", 0.0, 1.0),
        (-12.30, fwd, "bay", 1.0, 1.0),
        (-9.20, fwd, "bay", 1.0, 1.0),
        (-7.40, rear, "traverse", 1.0, 1.0),
        (-6.30, rear, "traverse", 1.0, 1.0),
        (-4.50, fwd, "traverse", 1.0, 1.0),
        (0.60, fwd, "bay", 1.0, 1.0),
        (2.40, rear, "traverse", 1.0, 1.0),
        (3.50, rear, "traverse", 1.0, 1.0),
        (5.30, fwd, "traverse", 1.0, 1.0),
        (9.80, fwd, "bay", 1.0, 1.0),
        (12.40, fwd, "bay", 1.0, 0.0),
    ]
    segs: List[Segment] = []
    for i in range(len(pts_main) - 1):
        ax, az, kind_a, _, _ = pts_main[i]
        bx, bz, _, _, _ = pts_main[i + 1]
        segs.append(Segment(ax, az, bx, bz, kind_a, pts_main[i][3], pts_main[i + 1][3], "main"))
    pts_comm: List[Tuple[float, float, float, float]] = [
        (-8.95, -15.80, 0.0, 1.0),
        (-8.60, -13.20, 1.0, 1.0),
        (-8.10, -8.60, 1.0, 1.0),
        (-6.85, -1.45, 1.0, 1.0),
    ]
    for i in range(len(pts_comm) - 1):
        p = pts_comm[i]
        q = pts_comm[i + 1]
        segs.append(Segment(p[0], p[1], q[0], q[1], "comm", p[2], q[2], "comm"))
    return segs


SEGMENTS = build_segments()
MAIN_SEGS = [s for s in SEGMENTS if s.group == "main"]
COMM_SEGS = [s for s in SEGMENTS if s.group == "comm"]

SUMP_CENTERS = [(-10.75, 1.45), (-1.95, 1.45), (7.55, 1.45)]
SUMP_RU = 1.35
SUMP_RV = 0.42
SUMP_DEPTH = 0.20
SUMP_FILL = 0.13

TRACK_POLYLINE = [(-64.0, -27.0), (-38.0, -24.4), (-16.0, -23.2), (-9.2, -19.0), (-8.6, -14.4)]
TRACK_HALF_WIDTH = 1.55
RUIN_PATCHES = [(-26.0, -17.5, 4.2, 3.6, 0.22), (7.8, 3.55, 2.8, 1.15, 0.12)]


@dataclass
class Crater:
    cx: float
    cz: float
    radius: float
    depth: float
    rim: float
    fill: float  # 0 = dry, >0 fraction of depth filled with water
    scorch: float
    chalk: float
    phase: Tuple[float, float, float]
    hero: bool = False
    water_level: float = -999.0


def build_craters() -> Tuple[List[Crater], List[Crater]]:
    big_specs = [
        # cx, cz, radius, depth, rim, fill, scorch, chalk
        (6.6, 15.6, 3.60, 1.25, 0.34, 0.46, 0.35, 0.75),
        (-3.6, 18.5, 2.70, 0.95, 0.27, 0.42, 0.80, 0.45),
        (16.4, 22.4, 2.25, 0.80, 0.23, 0.00, 0.55, 0.65),
        (1.6, 27.2, 4.20, 1.45, 0.38, 0.50, 0.25, 0.85),
        (-12.6, 26.0, 2.50, 0.88, 0.25, 0.40, 0.70, 0.55),
        (10.4, 33.2, 3.05, 1.02, 0.29, 0.00, 0.45, 0.75),
        (-21.2, 14.8, 2.05, 0.72, 0.21, 0.00, 0.60, 0.40),
        (22.4, 12.2, 1.85, 0.64, 0.19, 0.52, 0.40, 0.60),
        (-2.8, 6.35, 1.60, 0.55, 0.17, 0.00, 0.35, 0.85),
        (7.6, 5.85, 1.20, 0.43, 0.13, 0.55, 0.60, 0.55),
        (-9.6, 7.60, 1.90, 0.66, 0.20, 0.00, 0.30, 0.70),
        (3.8, 8.30, 1.05, 0.38, 0.12, 0.00, 0.45, 0.60),
        (2.0, -12.4, 1.85, 0.56, 0.16, 0.38, 0.25, 0.50),
        (12.4, -18.6, 2.20, 0.70, 0.20, 0.00, 0.20, 0.45),
        (-2.6, -24.2, 1.45, 0.46, 0.13, 0.00, 0.15, 0.35),
        (18.4, -9.2, 1.35, 0.42, 0.12, 0.00, 0.30, 0.55),
        (-17.5, 34.6, 2.60, 0.86, 0.25, 0.45, 0.30, 0.60),
        (24.0, 34.0, 2.90, 0.95, 0.27, 0.00, 0.35, 0.65),
        (-28.0, 26.0, 2.10, 0.70, 0.20, 0.00, 0.25, 0.50),
        (33.0, 17.5, 2.35, 0.78, 0.22, 0.42, 0.30, 0.55),
    ]
    craters: List[Crater] = []
    for idx, spec in enumerate(big_specs):
        cx, cz, r, d, rim, fill, scorch, chalk = spec
        ph = (
            _hash2(idx, 1, SEED + 5) * 6.283,
            _hash2(idx, 2, SEED + 5) * 6.283,
            _hash2(idx, 3, SEED + 5) * 6.283,
        )
        craters.append(Crater(cx, cz, r, d, rim, fill, scorch, chalk, ph, hero=True))
    rng_state = SEED * 7919
    shell_holes: List[Crater] = []
    # deterministic scatter of small shell holes, denser in No Man's Land
    target = 86
    tries = 0
    while len(shell_holes) < target and tries < 4000:
        tries += 1
        rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
        u = (rng_state >> 8) % 10000 / 10000.0
        rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
        v = (rng_state >> 8) % 10000 / 10000.0
        rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
        w = (rng_state >> 8) % 10000 / 10000.0
        zone_pick = v
        if zone_pick < 0.68:
            z = 3.8 + u * 50.0
            x = -52.0 + ((rng_state >> 4) % 10000 / 10000.0) * 104.0
        elif zone_pick < 0.86:
            z = -30.0 + u * 26.0
            x = -48.0 + ((rng_state >> 4) % 10000 / 10000.0) * 96.0
        else:
            z = 54.0 + u * 8.0
            x = -56.0 + ((rng_state >> 4) % 10000 / 10000.0) * 112.0
        # keep away from the trench corridor
        tr = trench_eval(x, z)
        if tr["min_dist"] < 2.65:
            continue
        # keep away from existing craters to avoid extreme stacking
        if any(math.hypot(x - c.cx, z - c.cz) < (c.radius * 0.7 + 0.6) for c in craters + shell_holes):
            continue
        radius = 0.42 + w * 0.75
        depth = 0.16 + radius * 0.26
        rim = 0.05 + depth * 0.28
        ph = (
            _hash2(len(shell_holes), 11, SEED) * 6.283,
            _hash2(len(shell_holes), 12, SEED) * 6.283,
            _hash2(len(shell_holes), 13, SEED) * 6.283,
        )
        fill = 0.45 if (depth > 0.30 and _hash2(len(shell_holes), 14, SEED) > 0.72 and abs(z - 15.0) < 22.0) else 0.0
        scorch = 0.55 if _hash2(len(shell_holes), 15, SEED) > 0.62 else 0.0
        shell_holes.append(Crater(x, z, radius, depth, rim, fill, scorch, 0.35, ph, hero=False))
    # pick a subset of shell holes for water (keep 8 small puddles)
    water_small = 0
    for c in shell_holes:
        if c.fill > 0.0:
            if water_small < 8:
                water_small += 1
            else:
                c.fill = 0.0
    all_craters = craters + shell_holes
    for c in all_craters:
        if c.fill > 0.0:
            c.water_level = base_smooth(c.cx, c.cz) - c.depth * (1.0 - c.fill)
    return all_craters, shell_holes


# ---------------------------------------------------------------------------
# Height model
# ---------------------------------------------------------------------------

def base_smooth(x: float, z: float) -> float:
    h = 1.65
    h += 0.82 * math.sin(x * 0.045 + 0.6) * math.cos(z * 0.038 - 0.3)
    h += 0.42 * math.sin((x + z) * 0.071 + 1.3)
    h += 0.24 * math.cos((x - z) * 0.095 - 0.7)
    h += 0.12 * math.sin(x * 0.16 + z * 0.11)
    return h


def micro_delta(x: float, z: float) -> float:
    m = 0.125 * fbm(x * 0.42, z * 0.42, 4, SEED + 11)
    m += 0.046 * fbm(x * 1.45, z * 1.45, 3, SEED + 23)
    # heavier churn in No Man's Land, warp zones gently
    nml = smoothstep(2.5, 16.0, z)
    scale = 0.55 + 0.50 * nml + 0.10 * math.sin(x * 0.11 + z * 0.07)
    return m * scale


def _nearest(x: float, z: float, segs: Sequence[Segment]) -> Tuple[float, float, Segment, float]:
    best_dist = 1e9
    best_d = 0.0
    best_seg = segs[0]
    best_u = 0.0
    for seg in segs:
        wx = x - seg.ax
        wz = z - seg.az
        u_raw = wx * seg.tx + wz * seg.tz
        if u_raw <= 0.0:
            px = seg.ax
            pz = seg.az
            u = 0.0
            beyond = True
        elif u_raw >= seg.length:
            px = seg.bx
            pz = seg.bz
            u = seg.length
            beyond = True
        else:
            px = seg.ax + seg.tx * u_raw
            pz = seg.az + seg.tz * u_raw
            u = u_raw
            beyond = False
        rx = x - px
        rz = z - pz
        dist = math.hypot(rx, rz)
        if dist < best_dist:
            nx = -seg.tz
            nz = seg.tx
            signed = rx * nx + rz * nz
            if beyond:
                d = dist if signed >= 0.0 else -dist
            else:
                d = signed
            best_dist = dist
            best_d = d
            best_seg = seg
            best_u = u
    scale = best_seg.s0 + (best_seg.s1 - best_seg.s0) * (best_u / best_seg.length if best_seg.length > 0 else 0.0)
    return best_dist, best_d, best_seg, scale


def _mound(t: float, peak: float, a: float, b: float) -> float:
    if t <= 0.0 or t >= 1.0:
        return 0.0
    if t < peak:
        return (t / peak) ** a
    return ((1.0 - t) / (1.0 - peak)) ** b


def _soft_ramp(r: float) -> float:
    # S-curve eases the wall/floor and wall/rim creases so 0.25 m strip sampling stays clean
    r = clamp(r, 0.0, 1.0)
    return r * r * (3.0 - 2.0 * r)


def _main_profile(d: float, kind: str, scale: float) -> Tuple[float, float]:
    """Return (cut_delta<=0, spoil_delta>=0) for the fire-bay / traverse profile."""
    if scale <= 0.0:
        return 0.0, 0.0
    depth = BAY_DEPTH * scale
    step_h = BAY_STEP_H * scale
    if d < BAY_TOP_REAR or d > BAY_TOP_FRONT:
        # spoil mounds: parados (rear) and parapet (front)
        if d < BAY_TOP_REAR:
            t = (BAY_TOP_REAR - d) / PARADOS_WIDTH
            spoil = PARADOS_HEIGHT * scale * _mound(t, 0.30, 0.65, 1.35)
        else:
            t = (d - BAY_TOP_FRONT) / PARAPET_WIDTH
            spoil = PARAPET_HEIGHT * scale * _mound(t, 0.26, 0.62, 1.30)
        return 0.0, spoil
    if d <= BAY_FLOOR_REAR:
        r = (d - BAY_TOP_REAR) / (BAY_FLOOR_REAR - BAY_TOP_REAR)
        return -depth * _soft_ramp(r), 0.0
    if d <= BAY_FLOOR_FRONT:
        return -depth, 0.0
    step_riser_end = BAY_FLOOR_FRONT + BAY_STEP_RUN
    if d <= step_riser_end:
        r = (d - BAY_FLOOR_FRONT) / BAY_STEP_RUN
        return -depth + step_h * r, 0.0
    step_tread_end = step_riser_end + BAY_STEP_WIDTH
    if d <= step_tread_end:
        return -depth + step_h, 0.0
    r = (d - step_tread_end) / (BAY_TOP_FRONT - step_tread_end)
    return (-depth + step_h) * (1.0 - _soft_ramp(r)), 0.0


def _comm_profile(d: float, scale: float) -> Tuple[float, float]:
    if scale <= 0.0:
        return 0.0, 0.0
    depth = COMM_DEPTH * scale
    ad = abs(d)
    if ad <= COMM_FLOOR_HALF:
        return -depth, 0.0
    if ad <= COMM_TOP:
        r = (ad - COMM_FLOOR_HALF) / (COMM_TOP - COMM_FLOOR_HALF)
        return -depth * (1.0 - _soft_ramp(r)), 0.0
    t = (ad - COMM_TOP) / COMM_BERM_WIDTH
    return 0.0, COMM_BERM_HEIGHT * scale * _mound(t, 0.35, 0.65, 1.30)


def _edge_wobble(x: float, z: float, seed: int) -> float:
    n = value_noise(x * 0.30 + 3.1, z * 0.30 - 1.7, seed) - 0.5
    n += 0.30 * (value_noise(x * 0.78 - 2.3, z * 0.78 + 4.1, seed + 7) - 0.5)
    return n * 0.27


def trench_eval(x: float, z: float) -> Dict[str, float]:
    dist_m, d_m_raw, seg_m, sc_m = _nearest(x, z, MAIN_SEGS)
    dist_c, d_c_raw, seg_c, sc_c = _nearest(x, z, COMM_SEGS)
    # irregular dug edges: wobble the lateral profile coordinate slightly along the line
    d_m = d_m_raw + _edge_wobble(x, z, SEED + 61)
    d_c = d_c_raw + _edge_wobble(x, z, SEED + 67)
    cut_m, spoil_m = _main_profile(d_m, seg_m.kind, sc_m)
    cut_c, spoil_c = _comm_profile(d_c, sc_c)
    cut = min(cut_m, cut_c)
    spoil = max(spoil_m, spoil_c)
    return {
        "cut": cut,
        "spoil": spoil,
        "d_main": d_m,
        "dist_main": dist_m,
        "scale_main": sc_m,
        "kind_main": seg_m.kind,
        "d_comm": d_c,
        "dist_comm": dist_c,
        "scale_comm": sc_c,
        "min_dist": min(dist_m, dist_c),
        "cut_m": cut_m,
        "cut_c": cut_c,
    }


def sump_delta(x: float, z: float, active: bool) -> float:
    if not active:
        return 0.0
    best = 0.0
    for cx, cz in SUMP_CENTERS:
        qx = (x - cx) / SUMP_RU
        qz = (z - cz) / SUMP_RV
        q = qx * qx + qz * qz
        if q < 1.0:
            d = -SUMP_DEPTH * (1.0 - q) ** 1.4
            if d < best:
                best = d
    return best


CRATERS: List[Crater] = []
SHELL_HOLES: List[Crater] = []


def _crater_shape(theta: float, c: "Crater") -> float:
    return (
        1.0
        + 0.12 * math.sin(3.0 * theta + c.phase[0])
        + 0.07 * math.sin(5.0 * theta + c.phase[1])
        + 0.045 * math.sin(2.0 * theta + c.phase[2])
        + 0.030 * math.sin(7.0 * theta + 1.7 * c.phase[0])
        + 0.020 * math.sin(11.0 * theta + 1.3 * c.phase[1])
    )


def _crater_rim_angle(theta: float, c: "Crater") -> float:
    return 0.80 + 0.24 * math.sin(2.0 * theta + c.phase[1]) + 0.16 * math.sin(4.0 * theta + c.phase[2]) + 0.12 * math.sin(9.0 * theta + c.phase[0])


def crater_delta(x: float, z: float, c: Crater) -> float:
    dx = x - c.cx
    dz = z - c.cz
    rr = math.hypot(dx, dz)
    limit = c.radius * 2.75
    if rr > limit:
        return 0.0
    theta = math.atan2(dz, dx)
    shape = _crater_shape(theta, c)
    re = rr / (c.radius * shape)
    out = 0.0
    if re < 1.0:
        out -= c.depth * (1.0 - re * re) ** 1.25
    if 0.80 < re < 1.34:
        rim_t = (re - 0.80) / 0.54
        out += c.rim * _crater_rim_angle(theta, c) * math.sin(math.pi * rim_t)
    if 1.30 < re < 2.65:
        ap = 1.0 - (re - 1.30) / 1.35
        out += 0.30 * c.rim * ap * ap
        out += 0.08 * c.rim * ap * math.sin(theta * 7.0 + c.phase[1] + rr * 1.7 + 0.5 * math.sin(theta * 3.0 + c.phase[0]))
        gully = max(0.0, math.sin(theta * 9.0 + c.phase[2] + rr * 0.85))
        out -= 0.10 * c.rim * ap * gully * gully * gully
    return out


def corridor_fade(x: float, z: float) -> float:
    tr = trench_eval(x, z)
    return smoothstep(CORRIDOR_FADE_IN, CORRIDOR_FADE_OUT, tr["min_dist"])


def height_at(x: float, z: float) -> float:
    tr = trench_eval(x, z)
    corr = smoothstep(CORRIDOR_FADE_IN, CORRIDOR_FADE_OUT, tr["min_dist"])
    h = base_smooth(x, z)
    h += micro_delta(x, z) * (0.22 + 0.78 * corr)
    if corr > 0.0:
        cd = 0.0
        for c in CRATERS:
            if abs(x - c.cx) < c.radius * 2.8 and abs(z - c.cz) < c.radius * 2.8:
                cd += crater_delta(x, z, c)
        if cd != 0.0:
            h += cd * corr
    cut = tr["cut"]
    if cut < 0.0:
        on_floor = (tr["cut_m"] < 0.0 and _on_main_floor(tr)) or (tr["cut_c"] < 0.0 and abs(tr["d_comm"]) <= COMM_FLOOR_HALF + 0.02)
        h = base_smooth(x, z) + cut + sump_delta(x, z, on_floor)
        h += 0.012 * fbm(x * 2.2, z * 2.2, 2, SEED + 77)
        wall_w = 0.0
        wall_depth = BAY_DEPTH * tr["scale_main"]
        if tr["cut_m"] < 0.0 and tr["scale_main"] > 0.05:
            dm = tr["d_main"]
            if BAY_TOP_REAR <= dm < BAY_FLOOR_REAR or BAY_STEP_FRONT_EDGE < dm <= BAY_TOP_FRONT:
                wall_w = 1.0
        if tr["cut_c"] < 0.0 and tr["scale_comm"] > 0.05:
            ad = abs(tr["d_comm"])
            if COMM_FLOOR_HALF < ad <= COMM_TOP:
                wall_w = 1.0
                wall_depth = COMM_DEPTH * tr["scale_comm"]
        if wall_w > 0.0:
            # fade wall clumping to zero at the rim and at the floor joint
            edge_fade = smoothstep(0.0, 0.50, -cut) * smoothstep(0.0, 0.30, cut + wall_depth)
            clump = 0.060 * fbm(x * 2.5, z * 2.5, 2, SEED + 79) + 0.052 * fbm(x * 0.85, z * 0.85, 2, SEED + 81)
            h += wall_w * edge_fade * clump
    else:
        noise_mul = 0.80 + 0.30 * value_noise(x * 0.55, z * 0.55, SEED + 41) + 0.24 * fbm(x * 1.15, z * 1.15, 3, SEED + 43)
        h += tr["spoil"] * noise_mul
        clod_w = clamp(tr["spoil"] * 3.0, 0.0, 1.0)
        h += 0.075 * fbm(x * 2.3, z * 2.3, 2, SEED + 83) * clod_w
    return h


def _on_main_floor(tr: Dict[str, float]) -> bool:
    if tr["cut_m"] >= 0.0:
        return False
    return BAY_FLOOR_REAR <= tr["d_main"] <= BAY_STEP_FRONT_EDGE


BAY_STEP_FRONT_EDGE = BAY_FLOOR_FRONT + BAY_STEP_RUN + BAY_STEP_WIDTH


# ---------------------------------------------------------------------------
# Heightfield grid, quantization, sampling, normals, AO
# ---------------------------------------------------------------------------

def grid_to_world(i: int, j: int) -> Tuple[float, float]:
    return -HALF + i * CELL, -HALF + j * CELL


def build_heightfield() -> List[float]:
    global CRATERS, SHELL_HOLES
    CRATERS, SHELL_HOLES = build_craters()
    heights: List[float] = [0.0] * (N * N)
    for j in range(N):
        z = -HALF + j * CELL
        for i in range(N):
            x = -HALF + i * CELL
            heights[j * N + i] = height_at(x, z)
    return heights


def quantize_height(h: float) -> int:
    t = (h - MIN_H) / (MAX_H - MIN_H)
    return int(clamp(round(t * 65535.0), 0, 65535))


def dequantize_height(q: int) -> float:
    return MIN_H + (q / 65535.0) * (MAX_H - MIN_H)


def sample_bilinear(field: Sequence[float], x: float, z: float) -> float:
    fx = (x + HALF) / CELL
    fz = (z + HALF) / CELL
    ix = int(math.floor(fx))
    iz = int(math.floor(fz))
    ix = max(0, min(N - 2, ix))
    iz = max(0, min(N - 2, iz))
    tx = clamp(fx - ix, 0.0, 1.0)
    tz = clamp(fz - iz, 0.0, 1.0)
    h00 = field[iz * N + ix]
    h10 = field[iz * N + ix + 1]
    h01 = field[(iz + 1) * N + ix]
    h11 = field[(iz + 1) * N + ix + 1]
    return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)


def sample_triangle_height(field: Sequence[float], x: float, z: float) -> float:
    """Exact height on the rendered terrain mesh triangulation (matches winding splits)."""
    fx = clamp((x + HALF) / CELL, 0.0, float(N - 1) - 1e-6)
    fz = clamp((z + HALF) / CELL, 0.0, float(N - 1) - 1e-6)
    ix = int(math.floor(fx))
    iz = int(math.floor(fz))
    tx = fx - ix
    tz = fz - iz
    h00 = field[iz * N + ix]
    h10 = field[iz * N + ix + 1]
    h01 = field[(iz + 1) * N + ix]
    h11 = field[(iz + 1) * N + ix + 1]
    if tx + tz <= 1.0:
        return h00 + (h10 - h00) * tx + (h01 - h00) * tz
    return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


def compute_normals(heights: Sequence[float]) -> List[Tuple[float, float, float]]:
    normals: List[Tuple[float, float, float]] = [(0.0, 1.0, 0.0)] * (N * N)
    for j in range(N):
        jm = max(0, j - 1)
        jp = min(N - 1, j + 1)
        for i in range(N):
            im = max(0, i - 1)
            ip = min(N - 1, i + 1)
            dx = (heights[j * N + ip] - heights[j * N + im]) / ((ip - im) * CELL)
            dz = (heights[jp * N + i] - heights[jm * N + i]) / ((jp - jm) * CELL)
            nx = -dx
            ny = 1.0
            nz = -dz
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            normals[j * N + i] = (nx * inv, ny * inv, nz * inv)
    return normals


_AO_DIRS = [(math.cos(k * math.pi / 4.0 + 0.2), math.sin(k * math.pi / 4.0 + 0.2)) for k in range(8)]
_AO_STEPS = [(0.75, 1.0), (1.6, 0.75), (3.1, 0.5)]


def compute_ao_field(heights: Sequence[float]) -> List[float]:
    ao: List[float] = [1.0] * (N * N)
    for j in range(N):
        z = -HALF + j * CELL
        for i in range(N):
            x = -HALF + i * CELL
            h = heights[j * N + i]
            occ = 0.0
            for dx, dz in _AO_DIRS:
                best = 0.0
                for radius, weight in _AO_STEPS:
                    sx = x + dx * radius
                    sz = z + dz * radius
                    hs = sample_bilinear(heights, clamp(sx, -HALF, HALF), clamp(sz, -HALF, HALF))
                    dh = hs - h
                    s = dh / math.sqrt(radius * radius + dh * dh)
                    if s * weight > best:
                        best = s * weight
                occ += best
            occ /= len(_AO_DIRS)
            val = 1.0 - clamp(occ * 1.35, 0.0, 0.80)
            ao[j * N + i] = val
    return ao


# ---------------------------------------------------------------------------
# Splat maps (512x512, 0.25 m/px)
# ---------------------------------------------------------------------------

def _polyline_dist(x: float, z: float, pts: Sequence[Tuple[float, float]]) -> float:
    best = 1e9
    for k in range(len(pts) - 1):
        ax, az = pts[k]
        bx, bz = pts[k + 1]
        dx = bx - ax
        dz = bz - az
        l2 = dx * dx + dz * dz
        t = 0.0
        if l2 > 0.0:
            t = clamp(((x - ax) * dx + (z - az) * dz) / l2, 0.0, 1.0)
        px = ax + dx * t
        pz = az + dz * t
        d = math.hypot(x - px, z - pz)
        if d < best:
            best = d
    return best


def build_splat(heights_quantized_field: Sequence[float], slopes: Sequence[float]) -> Tuple[bytearray, bytearray, Dict[str, float]]:
    res = SPLAT_RES
    n_px = res * res

    # Crater feature fields precomputed at splat resolution
    bowl = [0.0] * n_px
    rim = [0.0] * n_px
    apron = [0.0] * n_px
    scorch = [0.0] * n_px
    chalk = [0.0] * n_px

    for c in CRATERS:
        reach = c.radius * 2.7
        # splat pixel size = PATCH_SIZE / SPLAT_RES = 0.25 m
        px_size = PATCH_SIZE / SPLAT_RES
        ix0 = max(0, int(math.floor((c.cx - reach + HALF) / px_size)))
        ix1 = min(res - 1, int(math.ceil((c.cx + reach + HALF) / px_size)))
        iz0 = max(0, int(math.floor((c.cz - reach + HALF) / px_size)))
        iz1 = min(res - 1, int(math.ceil((c.cz + reach + HALF) / px_size)))
        for pz in range(iz0, iz1 + 1):
            z = -HALF + (pz + 0.5) * px_size
            dz = z - c.cz
            for px in range(ix0, ix1 + 1):
                x = -HALF + (px + 0.5) * px_size
                dx = x - c.cx
                rr = math.hypot(dx, dz)
                if rr > reach:
                    continue
                theta = math.atan2(dz, dx)
                shape = _crater_shape(theta, c)
                re = rr / (c.radius * shape)
                idx = pz * res + px
                if re < 1.05:
                    b = clamp(1.0 - re * re, 0.0, 1.0)
                    if b > bowl[idx]:
                        bowl[idx] = b
                if 0.70 < re < 1.36:
                    rim_ang = clamp(0.68 + 0.32 * _crater_rim_angle(theta, c), 0.35, 1.25)
                    rv = math.sin(math.pi * clamp((re - 0.70) / 0.66, 0.0, 1.0)) * rim_ang
                    rim[idx] = max(rim[idx], rv)
                    if c.chalk > 0.0:
                        chalk[idx] = max(chalk[idx], rv * c.chalk)
                if 1.20 < re < 2.70:
                    av = clamp(1.0 - (re - 1.20) / 1.50, 0.0, 1.0)
                    av = av * av * (3.0 - 2.0 * av)
                    apron[idx] = max(apron[idx], av)
                    if c.chalk > 0.0:
                        chalk[idx] = max(chalk[idx], av * c.chalk * 0.75)
                if c.scorch > 0.0 and re < 2.3:
                    sv = 1.0 - smoothstep(0.55, 2.2, re)
                    sv *= c.scorch
                    if sv > scorch[idx]:
                        scorch[idx] = sv

    water_bodies = collect_water_bodies()
    px_size = PATCH_SIZE / SPLAT_RES
    hero_px = bytearray(n_px * 4)
    extra_px = bytearray(n_px * 4)
    stats = {"mud": 0.0, "chalk": 0.0, "earth": 0.0, "grass": 0.0, "scorch": 0.0, "gravel": 0.0, "rubble": 0.0, "subsoil": 0.0, "wet": 0.0}

    for pz in range(res):
        z = -HALF + (pz + 0.5) * px_size
        for px in range(res):
            x = -HALF + (px + 0.5) * px_size
            idx = pz * res + px
            tr = trench_eval(x, z)
            d_m = tr["d_main"]
            sc_m = tr["scale_main"]
            d_c = tr["d_comm"]
            sc_c = tr["scale_comm"]
            cut = tr["cut"]
            n1 = value_noise(x * 0.085 + 1.3, z * 0.085 - 2.1, SEED + 201)
            n2 = value_noise(x * 0.21 - 4.7, z * 0.21 + 0.9, SEED + 202)
            n3 = value_noise(x * 0.47 + 9.1, z * 0.47 + 3.3, SEED + 203)
            n4 = value_noise(x * 1.35, z * 1.35, SEED + 204)
            ncomp = n1 * 0.55 + n2 * 0.30 + n3 * 0.15
            b = bowl[idx]
            r_ = rim[idx]
            a_ = apron[idx]
            ch = chalk[idx]
            sk = scorch[idx]
            sl = clamp(sample_slope(slopes, x, z), 0.0, 1.0)

            # --- background ground (outside trench) ---
            nml = smoothstep(2.3, 8.5, z + (ncomp - 0.5) * 4.0)
            rear = smoothstep(-7.0, -19.0, z + (ncomp - 0.5) * 5.0)
            rear_patch = smoothstep(0.60, 0.80, n1 * 0.55 + n2 * 0.45) * (1.0 - nml)
            earth_bg = 0.10 + 0.15 * rear + rear_patch * 0.55 + nml * (0.42 + 0.22 * n2) + a_ * 0.58 + r_ * 0.46 + ch * 0.20 + sl * 0.18
            mud_bg = 0.05 + rear_patch * 0.25 + nml * (0.26 + 0.26 * n3) + b * 0.80 + a_ * 0.12 + sl * 0.22
            chalk_bg = 0.02 + ch * 0.26 + r_ * 0.07 + a_ * 0.05 + sl * 0.10
            # Sparse, patchy flattened dead grass / stubble: mostly rear ground, little in NML
            patch = smoothstep(0.40, 0.68, ncomp * 0.70 + n4 * 0.30)
            away = smoothstep(-7.0, -21.0, z)
            grass_bg = (1.0 - nml) * (0.06 + 0.58 * away) * (0.20 + 0.80 * patch)
            grass_bg += nml * 0.16 * smoothstep(0.58, 0.82, n2 * 0.6 + n4 * 0.4)
            grass_bg *= 0.55 + 0.45 * n3
            grass_bg = max(0.0, grass_bg - 0.30 * a_ - 0.35 * b)

            # --- trench zone weights ---
            in_main = sc_m > 0.05 and tr["dist_main"] < 3.0
            in_comm = sc_c > 0.05 and tr["dist_comm"] < 2.2
            tw = 0.0
            tmud = tchalk = tearth = tgrass = 0.0
            if in_main:
                tw = 1.0 - smoothstep(2.35, 3.0, tr["dist_main"])
                if d_m < BAY_TOP_REAR:
                    # parados mound
                    tmud, tchalk, tearth, tgrass = 0.30, 0.12, 0.46, 0.12
                elif d_m < BAY_FLOOR_REAR:
                    # rear wall (rising from floor): wet churned mud/clay, less pale chalk
                    wall_frac = (d_m - BAY_TOP_REAR) / (BAY_FLOOR_REAR - BAY_TOP_REAR)
                    tmud, tchalk, tearth, tgrass = lerp(0.44, 0.78, wall_frac), lerp(0.34, 0.14, wall_frac), lerp(0.30, 0.20, wall_frac), 0.0
                elif d_m <= BAY_FLOOR_FRONT:
                    tmud, tchalk, tearth, tgrass = 0.86, 0.07, 0.07, 0.0
                elif d_m <= BAY_STEP_FRONT_EDGE:
                    tmud, tchalk, tearth, tgrass = 0.50, 0.16, 0.34, 0.0
                elif d_m <= BAY_TOP_FRONT:
                    rfrac = (d_m - BAY_STEP_FRONT_EDGE) / (BAY_TOP_FRONT - BAY_STEP_FRONT_EDGE)
                    tmud, tchalk, tearth, tgrass = lerp(0.62, 0.38, rfrac), lerp(0.20, 0.36, rfrac), lerp(0.28, 0.24, rfrac), 0.0
                else:
                    # parapet mound: dug earth with clayey spoil patches, little grass
                    pfresh = smoothstep(0.42, 0.80, n2 + 0.25 * n3)
                    tmud = 0.30 - 0.06 * pfresh
                    tchalk = 0.11 + 0.12 * pfresh + 0.04 * sl
                    tearth = 0.58 - 0.10 * pfresh
                    tgrass = 0.02 + 0.05 * (1.0 - pfresh) * smoothstep(2.0, 2.7, d_m)
            if in_comm:
                tw_c = 1.0 - smoothstep(1.65, 2.2, tr["dist_comm"])
                if tw_c > tw:
                    tw = tw_c
                    ad = abs(d_c)
                    if ad <= COMM_FLOOR_HALF + 0.02:
                        tmud, tchalk, tearth, tgrass = 0.86, 0.07, 0.07, 0.0
                    elif ad <= COMM_TOP:
                        rfrac = (ad - COMM_FLOOR_HALF) / (COMM_TOP - COMM_FLOOR_HALF)
                        tmud, tchalk, tearth, tgrass = lerp(0.66, 0.40, rfrac), lerp(0.18, 0.34, rfrac), lerp(0.26, 0.24, rfrac), 0.0
                    else:
                        tmud, tchalk, tearth, tgrass = 0.30, 0.12, 0.46, 0.12
            if tw > 0.0:
                earth_bg = lerp(earth_bg, tearth, tw)
                mud_bg = lerp(mud_bg, tmud, tw)
                chalk_bg = lerp(chalk_bg, tchalk, tw)
                grass_bg = lerp(grass_bg, tgrass, tw)
            # crater interior inside/near trench corridor (suppressed carve but splat follows terrain)
            earth_bg += a_ * 0.25 * (1.0 - tw)
            chalk_bg += ch * 0.25 * (1.0 - tw) + sl * 0.12
            # fine-scale breakup
            earth_bg *= 0.86 + 0.28 * n4
            mud_bg *= 0.86 + 0.28 * n3
            chalk_bg *= 0.86 + 0.28 * n4
            grass_bg *= 0.80 + 0.36 * n2
            earth_bg = max(0.0, earth_bg)
            mud_bg = max(0.0, mud_bg)
            chalk_bg = max(0.0, chalk_bg)
            grass_bg = max(0.0, grass_bg)
            tot = earth_bg + mud_bg + chalk_bg + grass_bg
            if tot < 1e-6:
                earth_bg, tot = 1.0, 1.0
            mud_w = mud_bg / tot
            chalk_w = chalk_bg / tot
            earth_w = earth_bg / tot
            grass_w = grass_bg / tot

            # --- secondary layers ---
            track_d = _polyline_dist(x, z, TRACK_POLYLINE)
            gravel_raw = (1.0 - smoothstep(TRACK_HALF_WIDTH * 0.55, TRACK_HALF_WIDTH * 1.35, track_d + (n3 - 0.5) * 0.6))
            gravel_raw *= 1.0 - smoothstep(0.0, 0.35, tw) * (1.0 if cut < -0.05 else 0.0)
            rubble_raw = 0.0
            for rx, rz, rw, rh, ang in RUIN_PATCHES:
                ca = math.cos(ang)
                sa = math.sin(ang)
                lx = ((x - rx) * ca + (z - rz) * sa) / rw
                lz = (-(x - rx) * sa + (z - rz) * ca) / rh
                q = math.sqrt(lx * lx + lz * lz) + (n4 - 0.5) * 0.45
                rubble_raw = max(rubble_raw, 1.0 - smoothstep(0.55, 1.05, q))
            # sparse gravel/pebble scatter on crater rims and ejecta aprons
            rim_scatter = (r_ * 0.72 + a_ * 0.40) * smoothstep(0.52, 0.84, n4 * 0.55 + n3 * 0.45)
            gravel_raw = max(gravel_raw, rim_scatter * 0.62)
            subsoil_raw = clamp(sl * 0.24 + ch * 0.28 * (0.5 + 0.5 * n2) + (a_ * 0.26 if n1 > 0.45 else 0.0), 0.0, 0.85)
            subsoil_raw *= 0.55 + 0.45 * n2
            scorch_raw = clamp(sk * 0.80 + (0.40 * smoothstep(0.62, 0.82, n1) * smoothstep(0.35, 0.75, nml) if b > 0.05 or a_ > 0.2 else 0.0), 0.0, 0.85)
            if cut < -0.1:
                scorch_raw *= 0.25
            gravel_raw = clamp(gravel_raw * 0.82, 0.0, 0.85)
            rubble_raw = clamp(rubble_raw * 0.84, 0.0, 0.85)
            # avoid secondary stacking too hard
            sec_sum = gravel_raw + rubble_raw + subsoil_raw + scorch_raw
            if sec_sum > 0.88:
                k = 0.88 / sec_sum
                gravel_raw *= k
                rubble_raw *= k
                subsoil_raw *= k
                scorch_raw *= k

            # --- wetness ---
            wet = 0.15 + 0.20 * n3 + 0.28 * nml * (mud_w + 0.4 * earth_w)
            if tw > 0.0:
                wet = lerp(wet, 0.34 + 0.52 * mud_w + 0.20 * n3, tw)
            wet += 0.60 * b
            wet += 0.45 * sl * 0.4
            near_water = 0.0
            for wb in water_bodies:
                if wb["kind"] == "crater":
                    q = math.hypot(x - wb["cx"], z - wb["cz"]) / wb["radius"]
                    if q < 1.25:
                        near_water = max(near_water, 1.0 - smoothstep(0.65, 1.25, q))
                else:
                    q = math.hypot((x - wb["cx"]) / (SUMP_RU + 0.45), (z - wb["cz"]) / (SUMP_RV + 0.35))
                    if q < 1.0:
                        near_water = max(near_water, 1.0 - smoothstep(0.55, 1.0, q))
            wet += 0.52 * near_water
            if cut < 0.0 and tw > 0.35:
                on_floor = (
                    (tr["cut_m"] < 0.0 and BAY_FLOOR_REAR - 0.12 <= d_m <= BAY_STEP_FRONT_EDGE + 0.12)
                    or (tr["cut_c"] < 0.0 and abs(d_c) <= COMM_FLOOR_HALF + 0.08)
                )
                if on_floor:
                    wet = max(wet, 0.86)
                else:
                    wet = max(wet, 0.50 + 0.22 * n3 + 0.06 * n4)
            wet = clamp(wet, 0.0, 1.0)

            o = idx * 4
            hero_px[o] = int(clamp(round(mud_w * 255.0), 0, 255))
            hero_px[o + 1] = int(clamp(round(chalk_w * 255.0), 0, 255))
            hero_px[o + 2] = int(clamp(round(earth_w * 255.0), 0, 255))
            hero_px[o + 3] = int(clamp(round(wet * 255.0), 0, 255))
            extra_px[o] = int(clamp(round(scorch_raw * 255.0), 0, 255))
            extra_px[o + 1] = int(clamp(round(gravel_raw * 255.0), 0, 255))
            extra_px[o + 2] = int(clamp(round(rubble_raw * 255.0), 0, 255))
            extra_px[o + 3] = int(clamp(round(subsoil_raw * 255.0), 0, 255))

            stats["mud"] += mud_w
            stats["chalk"] += chalk_w
            stats["earth"] += earth_w
            stats["grass"] += grass_w
            stats["scorch"] += scorch_raw
            stats["gravel"] += gravel_raw
            stats["rubble"] += rubble_raw
            stats["subsoil"] += subsoil_raw
            stats["wet"] += wet

    inv = 1.0 / n_px
    for k in stats:
        stats[k] = round(stats[k] * inv, 4)
    return hero_px, extra_px, stats


SLOPE_FIELD: List[float] = []


def compute_slope_field(heights: Sequence[float], normals: Sequence[Tuple[float, float, float]]) -> List[float]:
    # steepness 0 (flat) .. 1 (vertical) from normal.y
    return [clamp(1.0 - ny, 0.0, 1.0) ** 0.7 for (_, ny, _) in normals]


def sample_slope(field: Sequence[float], x: float, z: float) -> float:
    return sample_bilinear(field, x, z)


# ---------------------------------------------------------------------------
# Noise LUT (512x512 RGBA8 tileable detail normal + breakup + wet mask)
# ---------------------------------------------------------------------------

def build_noise_lut() -> bytearray:
    """256x256 tileable detail LUT: RG = tangent-space detail normal XY (OpenGL,
    +Y = up in image), B = micro albedo/crack breakup, A = wet/roughness mask."""
    res = NOISE_RES
    count = res * res
    nrm_gain = 9.0

    def _stretch(values: List[float]) -> List[float]:
        lo = min(values)
        hi = max(values)
        span = max(hi - lo, 1e-6)
        return [(v - lo) / span for v in values]

    height = [0.0] * count
    brk = [0.0] * count
    wetmask = [0.0] * count
    for j in range(res):
        v = j / res
        for i in range(res):
            u = i / res
            o = j * res + i
            height[o] = tile_fbm(u, v, 18, 3, SEED + 301)
            brk[o] = tile_fbm(u + 0.13, v + 0.37, 24, 3, SEED + 302)
            wetmask[o] = tile_fbm(u + 0.51, v + 0.23, 11, 3, SEED + 303)
    height = _stretch(height)
    brk = _stretch(brk)
    wetmask = _stretch(wetmask)
    out = bytearray(count * 4)
    for j in range(res):
        jm = (j - 1) % res
        jp = (j + 1) % res
        for i in range(res):
            im = (i - 1) % res
            ip = (i + 1) % res
            dhdi = (height[j * res + ip] - height[j * res + im]) * 0.5
            dhdj = (height[jp * res + i] - height[jm * res + i]) * 0.5
            nx = -dhdi * nrm_gain
            ny = dhdj * nrm_gain
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + 1.0)
            o = (j * res + i) * 4
            out[o] = int(clamp(round((nx * inv * 0.5 + 0.5) * 255.0), 0, 255))
            out[o + 1] = int(clamp(round((ny * inv * 0.5 + 0.5) * 255.0), 0, 255))
            out[o + 2] = int(clamp(round(brk[j * res + i] * 255.0), 0, 255))
            out[o + 3] = int(clamp(round(wetmask[j * res + i] * 255.0), 0, 255))
    return out


# ---------------------------------------------------------------------------
# Water bodies and water mesh
# ---------------------------------------------------------------------------

def collect_water_bodies() -> List[Dict[str, float]]:
    bodies: List[Dict[str, float]] = []
    for cx, cz in SUMP_CENTERS:
        floor_base = base_smooth(cx, cz) - BAY_DEPTH
        level = floor_base - SUMP_DEPTH + SUMP_FILL
        bodies.append({"kind": "sump", "cx": cx, "cz": cz, "level": level, "radius": SUMP_RU, "ru": SUMP_RU, "rv": SUMP_RV})
    for c in CRATERS:
        if c.fill > 0.0:
            bodies.append({"kind": "crater", "cx": c.cx, "cz": c.cz, "level": c.water_level, "radius": c.radius * 1.55, "ru": c.radius * 1.55, "rv": c.radius * 1.55})
    return bodies


def build_water_mesh(water_bodies: Sequence[Dict[str, float]], heights: Sequence[float]) -> Tuple[List[float], List[int], Dict[str, float]]:
    """Water quads on a 0.25 m grid; cells hidden by higher terrain depth-fail."""
    res = 0.25
    vertices: List[float] = []
    indices: List[int] = []
    area_total = 0.0
    for wb in water_bodies:
        level = wb["level"]
        radius = wb["radius"]
        if wb["kind"] == "crater":
            rx = radius
            rz = radius
        else:
            rx = wb["ru"] + 0.28
            rz = wb["rv"] + 0.30
        cx = wb["cx"]
        cz = wb["cz"]
        nx = max(2, int(math.ceil(2.0 * rx / res)))
        nz = max(2, int(math.ceil(2.0 * rz / res)))
        base_index = len(vertices) // 3
        x0 = cx - nx * res * 0.5
        z0 = cz - nz * res * 0.5
        corner_under = [[False] * (nx + 1) for _ in range(nz + 1)]
        for jz in range(nz + 1):
            z = z0 + jz * res
            for ix in range(nx + 1):
                x = x0 + ix * res
                hf = sample_bilinear(heights, clamp(x, -HALF, HALF), clamp(z, -HALF, HALF))
                corner_under[jz][ix] = hf < level + 0.05
        cell_under = [[False] * nx for _ in range(nz)]
        for jz in range(nz):
            for ix in range(nx):
                # include the cell if any corner is below the water line (+small shoreline margin)
                cell_under[jz][ix] = (
                    corner_under[jz][ix] or corner_under[jz][ix + 1]
                    or corner_under[jz + 1][ix] or corner_under[jz + 1][ix + 1]
                )
        used = [[False] * (nx + 1) for _ in range(nz + 1)]
        for jz in range(nz):
            for ix in range(nx):
                if cell_under[jz][ix]:
                    used[jz][ix] = used[jz][ix + 1] = used[jz + 1][ix] = used[jz + 1][ix + 1] = True
                    area_total += res * res
        index_map: Dict[Tuple[int, int], int] = {}
        for jz in range(nz + 1):
            for ix in range(nx + 1):
                if used[jz][ix]:
                    x = x0 + ix * res
                    z = z0 + jz * res
                    index_map[(ix, jz)] = base_index + len(index_map)
                    vertices.extend((x, level, z))
        for jz in range(nz):
            for ix in range(nx):
                if not cell_under[jz][ix]:
                    continue
                a = index_map[(ix, jz)]
                b = index_map[(ix, jz + 1)]
                c = index_map[(ix + 1, jz)]
                dd = index_map[(ix + 1, jz + 1)]
                indices.extend((a, c, b, b, c, dd))
    return vertices, indices, {"water_tris": len(indices) // 3, "water_area_m2": round(area_total, 2)}


# ---------------------------------------------------------------------------
# Meshes
# ---------------------------------------------------------------------------

def _pack_mesh(vertices: Sequence[Tuple[float, float, float]], normals: Sequence[Tuple[float, float, float]], colors: Sequence[Tuple[float, float, float, float]], indices: Sequence[int]) -> bytes:
    vcount = len(vertices)
    icount = len(indices)
    header = MESH_MAGIC + struct.pack("<II", vcount, icount)
    pos = bytearray()
    nor = bytearray()
    col = bytearray()
    for x, y, z in vertices:
        pos.extend(struct.pack("<fff", x, y, z))
    for nx, ny, nz in normals:
        nor.extend(struct.pack("<fff", nx, ny, nz))
    for r, g, b, a in colors:
        col.extend(struct.pack("<ffff", r, g, b, a))
    idx = struct.pack(f"<{icount}I", *indices) if icount else b""
    return bytes(header) + bytes(pos) + bytes(nor) + bytes(col) + idx


def build_terrain_mesh(heights: Sequence[float], normals: Sequence[Tuple[float, float, float]], ao: Sequence[float]) -> bytes:
    vertices: List[Tuple[float, float, float]] = []
    colors: List[Tuple[float, float, float, float]] = []
    for j in range(N):
        z = -HALF + j * CELL
        for i in range(N):
            x = -HALF + i * CELL
            vertices.append((x, heights[j * N + i], z))
            a = ao[j * N + i]
            colors.append((a, 1.0, 1.0, 1.0))
    # Cut a hole under the corridor strip so coarse 0.5 m heightfield triangles
    # can never poke through the 0.25 m strip along trench rims.
    hole_radius = 2.50
    hole = [False] * (N * N)
    for j in range(N):
        z = -HALF + j * CELL
        for i in range(N):
            x = -HALF + i * CELL
            ok_corr, d_corr = _in_corridor(x, z)
            hole[j * N + i] = ok_corr and d_corr < hole_radius
    indices: List[int] = []
    for j in range(N - 1):
        for i in range(N - 1):
            v00 = j * N + i
            v10 = j * N + i + 1
            v01 = (j + 1) * N + i
            v11 = (j + 1) * N + i + 1
            if hole[v00] and hole[v10] and hole[v01] and hole[v11]:
                continue
            # Godot front-face winding (clockwise viewed from above)
            indices.extend((v00, v10, v01, v10, v11, v01))
    return _pack_mesh(vertices, normals, colors, indices)


def _analytic_normal(x: float, z: float) -> Tuple[float, float, float]:
    e = 0.08
    hx1 = height_at(clamp(x + e, -HALF, HALF), z)
    hx0 = height_at(clamp(x - e, -HALF, HALF), z)
    hz1 = height_at(x, clamp(z + e, -HALF, HALF))
    hz0 = height_at(x, clamp(z - e, -HALF, HALF))
    dx = (hx1 - hx0) / (2.0 * e)
    dz = (hz1 - hz0) / (2.0 * e)
    nx, ny, nz = -dx, 1.0, -dz
    inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
    return nx * inv, ny * inv, nz * inv


def _in_corridor(x: float, z: float) -> Tuple[bool, float]:
    # Pure polyline distance (capsule): stable across ramp ends so the 0.5 m
    # terrain hole always sits strictly inside the 0.25 m strip coverage.
    tr = trench_eval(x, z)
    d = min(tr["dist_main"], tr["dist_comm"])
    return d < STRIP_LIMIT, d


def build_shadow_proxy(heights_q: Sequence[float], normals: Sequence[Tuple[float, float, float]]) -> Tuple[bytes, Dict[str, float]]:
    """1 m reduced-LOD terrain shadow proxy (~33k tris) so the 0.5 m render mesh never
    casts shadows directly; the 0.25 m corridor strip casts inside the corridor."""
    stride = 2
    m = (N - 1) // stride + 1
    vertices: List[Tuple[float, float, float]] = []
    nrm: List[Tuple[float, float, float]] = []
    colors: List[Tuple[float, float, float, float]] = []
    for jj in range(m):
        j = jj * stride
        z = -HALF + j * CELL
        for ii in range(m):
            i = ii * stride
            x = -HALF + i * CELL
            vertices.append((x, heights_q[j * N + i], z))
            nrm.append(normals[j * N + i])
            colors.append((1.0, 1.0, 1.0, 1.0))
    indices: List[int] = []
    for jj in range(m - 1):
        for ii in range(m - 1):
            cx = -HALF + (ii * stride + 1) * CELL
            cz = -HALF + (jj * stride + 1) * CELL
            ok_corr, d_corr = _in_corridor(cx, cz)
            if ok_corr and d_corr < 2.45:
                continue
            v00 = jj * m + ii
            v10 = v00 + 1
            v01 = (jj + 1) * m + ii
            v11 = v01 + 1
            indices.extend((v00, v10, v01, v10, v11, v01))
    return _pack_mesh(vertices, nrm, colors, indices), {"shadow_proxy_verts": len(vertices), "shadow_proxy_tris": len(indices) // 3}


def _normalize3(v: Tuple[float, float, float]) -> Tuple[float, float, float]:
    inv = 1.0 / math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    return v[0] * inv, v[1] * inv, v[2] * inv


def sample_normal_bilinear(field: Sequence[Tuple[float, float, float]], x: float, z: float) -> Tuple[float, float, float]:
    fx = (x + HALF) / CELL
    fz = (z + HALF) / CELL
    ix = max(0, min(N - 2, int(math.floor(fx))))
    iz = max(0, min(N - 2, int(math.floor(fz))))
    tx = clamp(fx - ix, 0.0, 1.0)
    tz = clamp(fz - iz, 0.0, 1.0)
    n00 = field[iz * N + ix]
    n10 = field[iz * N + ix + 1]
    n01 = field[(iz + 1) * N + ix]
    n11 = field[(iz + 1) * N + ix + 1]
    out = (
        lerp(lerp(n00[0], n10[0], tx), lerp(n01[0], n11[0], tx), tz),
        lerp(lerp(n00[1], n10[1], tx), lerp(n01[1], n11[1], tx), tz),
        lerp(lerp(n00[2], n10[2], tx), lerp(n01[2], n11[2], tx), tz),
    )
    return _normalize3(out)


def build_strip_mesh(ao_grid: Sequence[float], height_field: Sequence[float], normals_field: Sequence[Tuple[float, float, float]]) -> Tuple[bytes, Dict[str, float]]:
    """Smooth 0.25 m corridor strip mesh sampled from the analytic carve.

    Normals come from central differences of the strip's own height grid inside
    the corridor and blend to the terrain heightfield normals at the outer
    boundary so shading matches the terrain mesh seamlessly (no lip/halo seam).
    """
    res = 0.25
    xmin, xmax = -19.0, 16.0
    zmin, zmax = -20.0, 7.5
    nx = int(round((xmax - xmin) / res)) + 1
    nz = int(round((zmax - zmin) / res)) + 1
    inside = [[False] * nx for _ in range(nz)]
    corr_d = [[0.0] * nx for _ in range(nz)]
    blend_t = [[0.0] * nx for _ in range(nz)]
    heights = [[0.0] * nx for _ in range(nz)]
    for jz in range(nz):
        z = zmin + jz * res
        for ix in range(nx):
            x = xmin + ix * res
            ok, d_corr = _in_corridor(x, z)
            inside[jz][ix] = ok
            corr_d[jz][ix] = d_corr
            # Blend from the exact terrain-mesh triangle height at the corridor boundary
            # (seamless join, no lip/skirt fence) to the smooth analytic carve inside.
            h_tri = sample_triangle_height(height_field, clamp(x, -HALF, HALF), clamp(z, -HALF, HALF))
            y_an = height_at(x, z) + 0.030
            t = smoothstep(STRIP_LIMIT, 2.55, d_corr)
            blend_t[jz][ix] = t
            # Taper the lift to ~1.5 mm at the outer edge so the strip tucks under the
            # terrain mesh around its whole rim (no 6 mm lip highlight).
            heights[jz][ix] = lerp(h_tri, y_an, t) + 0.0015 * (1.0 - t)
    cell_on = [[False] * (nx - 1) for _ in range(nz - 1)]
    for jz in range(nz - 1):
        for ix in range(nx - 1):
            if inside[jz][ix] and inside[jz][ix + 1] and inside[jz + 1][ix] and inside[jz + 1][ix + 1]:
                cell_on[jz][ix] = True
    vert_used = [[False] * nx for _ in range(nz)]
    for jz in range(nz - 1):
        for ix in range(nx - 1):
            if cell_on[jz][ix]:
                vert_used[jz][ix] = vert_used[jz][ix + 1] = vert_used[jz + 1][ix] = vert_used[jz + 1][ix + 1] = True
    vertices: List[Tuple[float, float, float]] = []
    normals: List[Tuple[float, float, float]] = []
    colors: List[Tuple[float, float, float, float]] = []
    vmap: Dict[Tuple[int, int], int] = {}
    for jz in range(nz):
        z = zmin + jz * res
        jm = max(0, jz - 1)
        jp = min(nz - 1, jz + 1)
        for ix in range(nx):
            if not vert_used[jz][ix]:
                continue
            x = xmin + ix * res
            im = max(0, ix - 1)
            ip = min(nx - 1, ix + 1)
            dx = (heights[jz][ip] - heights[jz][im]) / ((ip - im) * res)
            dz = (heights[jp][ix] - heights[jm][ix]) / ((jp - jm) * res)
            nnx, nny, nnz = -dx, 1.0, -dz
            inv = 1.0 / math.sqrt(nnx * nnx + nny * nny + nnz * nnz)
            strip_n = (nnx * inv, nny * inv, nnz * inv)
            t = blend_t[jz][ix]
            nrm_out = strip_n
            if t < 0.999:
                terr_n = sample_normal_bilinear(normals_field, clamp(x, -HALF, HALF), clamp(z, -HALF, HALF))
                nrm_out = _normalize3((
                    lerp(terr_n[0], strip_n[0], t),
                    lerp(terr_n[1], strip_n[1], t),
                    lerp(terr_n[2], strip_n[2], t),
                ))
            vmap[(ix, jz)] = len(vertices)
            vertices.append((x, heights[jz][ix], z))
            normals.append(nrm_out)
            a = clamp(sample_bilinear(ao_grid, x, z) * 1.02, 0.0, 1.0)
            colors.append((a, 1.0, 1.0, 1.0))
    indices: List[int] = []
    for jz in range(nz - 1):
        for ix in range(nx - 1):
            if not cell_on[jz][ix]:
                continue
            v00 = vmap[(ix, jz)]
            v10 = vmap[(ix + 1, jz)]
            v01 = vmap[(ix, jz + 1)]
            v11 = vmap[(ix + 1, jz + 1)]
            indices.extend((v00, v10, v01, v10, v11, v01))
    info = {"strip_verts": len(vertices), "strip_tris": len(indices) // 3}
    return _pack_mesh(vertices, normals, colors, indices), info


def build_apron_mesh(heights_q: Sequence[float]) -> Tuple[bytes, Dict[str, float]]:
    """Coarse distant apron outside the 128 m patch.

    The apron keeps one 8 m cell ring tucked 0.45 m under the terrain mesh so
    its coarse edge never leaves a sky sliver/gap along the patch boundary; the
    overlap is continuous and blends out to rolling far terrain over 30 m.
    """
    step = 8.0
    extent = 192.0
    m = int(round(2.0 * extent / step)) + 1
    half = 64.0
    tuck = 0.45

    def coord(k: int) -> float:
        return -extent + k * step

    def apron_height(x: float, z: float) -> float:
        cx = clamp(x, -half, half)
        cz = clamp(z, -half, half)
        edge = sample_bilinear(heights_q, cx, cz) - tuck
        bd = max(abs(x) - half, abs(z) - half)
        if bd <= 0.0:
            return edge
        coarse = base_smooth(x, z) + 0.55 * micro_delta(x, z) + 1.7 * fbm(x * 0.021, z * 0.021, 3, SEED + 91)
        t = smoothstep(0.0, 30.0, bd)
        return lerp(edge, coarse, t)

    def cell_skipped(x0: float, x1: float, z0: float, z1: float) -> bool:
        inner = half - step
        return x0 >= -inner and x1 <= inner and z0 >= -inner and z1 <= inner

    grid: List[List[float]] = [[0.0] * m for _ in range(m)]
    for j in range(m):
        z = coord(j)
        for i in range(m):
            grid[j][i] = apron_height(coord(i), z)
    vertices: List[Tuple[float, float, float]] = []
    normals: List[Tuple[float, float, float]] = []
    colors: List[Tuple[float, float, float, float]] = []
    vmap: Dict[Tuple[int, int], int] = {}
    for j in range(m - 1):
        for i in range(m - 1):
            x0, x1 = coord(i), coord(i + 1)
            z0, z1 = coord(j), coord(j + 1)
            if cell_skipped(x0, x1, z0, z1):
                continue
            for (ii, jj) in ((i, j), (i + 1, j), (i, j + 1), (i + 1, j + 1)):
                if (ii, jj) in vmap:
                    continue
                ii0 = max(0, ii - 1)
                ii1 = min(m - 1, ii + 1)
                jj0 = max(0, jj - 1)
                jj1 = min(m - 1, jj + 1)
                dx = (grid[jj][ii1] - grid[jj][ii0]) / ((ii1 - ii0) * step)
                dz = (grid[jj1][ii] - grid[jj0][ii]) / ((jj1 - jj0) * step)
                nx, ny, nz = -dx, 1.0, -dz
                inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
                vmap[(ii, jj)] = len(vertices)
                vertices.append((coord(ii), grid[jj][ii], coord(jj)))
                normals.append((nx * inv, ny * inv, nz * inv))
                colors.append((1.0, 1.0, 1.0, 1.0))
    indices: List[int] = []
    for j in range(m - 1):
        for i in range(m - 1):
            x0, x1 = coord(i), coord(i + 1)
            z0, z1 = coord(j), coord(j + 1)
            if cell_skipped(x0, x1, z0, z1):
                continue
            v00 = vmap[(i, j)]
            v10 = vmap[(i + 1, j)]
            v01 = vmap[(i, j + 1)]
            v11 = vmap[(i + 1, j + 1)]
            indices.extend((v00, v10, v01, v10, v11, v01))
    return _pack_mesh(vertices, normals, colors, indices), {"apron_verts": len(vertices), "apron_tris": len(indices) // 3}


def build_water_bin(vertices: Sequence[float], indices: Sequence[int]) -> bytes:
    vcount = len(vertices) // 3
    header = b"JTW1" + struct.pack("<II", vcount, len(indices))
    pos = bytearray()
    nor = bytearray()
    for k in range(vcount):
        pos.extend(struct.pack("<fff", vertices[k * 3], vertices[k * 3 + 1], vertices[k * 3 + 2]))
        nor.extend(struct.pack("<fff", 0.0, 1.0, 0.0))
    idx = struct.pack(f"<{len(indices)}I", *indices) if indices else b""
    return header + bytes(pos) + bytes(nor) + idx


# ---------------------------------------------------------------------------
# PNG preview writer (8-bit RGBA, stdlib only)
# ---------------------------------------------------------------------------

def write_png_rgba(path: Path, width: int, height: int, rgba: bytes) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 4
    for row in range(height):
        raw.append(0)
        raw.extend(rgba[row * stride:(row + 1) * stride])
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
    data += chunk(b"IEND", b"")
    path.write_bytes(data)


def u16_preview(heights_q: Sequence[int]) -> bytes:
    vals = list(heights_q)
    lo = min(vals)
    hi = max(vals)
    span = float(max(hi - lo, 1))
    out = bytearray(N * N * 4)
    for idx, v in enumerate(vals):
        grey = int(clamp((v - lo) / span * 255.0, 0, 255))
        o = idx * 4
        out[o] = grey
        out[o + 1] = grey
        out[o + 2] = grey
        out[o + 3] = 255
    return bytes(out)


def splat_preview(hero_px: bytearray, extra_px: bytearray, res: int) -> bytes:
    out = bytearray(res * res * 4)
    for i in range(res * res):
        o = i * 4
        mud = hero_px[o] / 255.0
        chalk = hero_px[o + 1] / 255.0
        earth = hero_px[o + 2] / 255.0
        grass = max(0.0, 1.0 - mud - chalk - earth)
        wet = hero_px[o + 3] / 255.0
        r = mud * 70 + chalk * 200 + earth * 130 + grass * 80
        g = mud * 55 + chalk * 190 + earth * 95 + grass * 105
        b = mud * 45 + chalk * 160 + earth * 65 + grass * 60
        shade = 0.72 + 0.28 * wet
        scorch = extra_px[o] / 255.0
        rub = extra_px[o + 2] / 255.0
        r = lerp(r, 25, scorch * 0.7)
        g = lerp(g, 22, scorch * 0.7)
        b = lerp(b, 20, scorch * 0.7)
        r = lerp(r, 175, rub * 0.7)
        g = lerp(g, 168, rub * 0.7)
        b = lerp(b, 160, rub * 0.7)
        out[o] = int(clamp(r * shade, 0, 255))
        out[o + 1] = int(clamp(g * shade, 0, 255))
        out[o + 2] = int(clamp(b * shade, 0, 255))
        out[o + 3] = 255
    return bytes(out)


# ---------------------------------------------------------------------------
# Validation metrics + fixtures
# ---------------------------------------------------------------------------

def measure_trench(heights_q: Sequence[float]) -> Dict[str, object]:
    """Cross-section metrics: analytic design profile + what the 0.5 m grid samples."""
    cx = -3.60
    cz = 1.45
    floor_y = sample_bilinear(heights_q, cx, cz)
    ground_ref = base_smooth(cx, cz)
    ground_rear = sample_bilinear(heights_q, cx, cz - 3.1)
    ground_front = sample_bilinear(heights_q, cx, cz + 3.2)

    def _h(dz: float) -> float:
        return sample_bilinear(heights_q, cx, cz + dz)

    flat = [_h(k * 0.05) < floor_y + 0.16 for k in range(-40, 80)]
    flat_d = [k * 0.05 for k in range(-40, 80) if flat[k + 40]]
    floor_span = (max(flat_d) - min(flat_d)) if flat_d else 0.0
    step_h = _h(1.05) - floor_y  # tread grid row (front step tread centre)
    parapet_zone = [_h(BAY_TOP_FRONT + 0.05 + k * 0.08) for k in range(0, 15)]
    parados_zone = [_h(-(abs(BAY_TOP_REAR) + 0.05) - k * 0.08) for k in range(0, 12)]
    parapet_h = max(parapet_zone) - ground_front
    parados_h = max(parados_zone) - ground_rear
    depth_grid = ground_ref - floor_y
    # comm trench mid-point
    c_cut, c_spoil = _comm_profile(0.0, 1.0)
    c_depth = -c_cut
    design = {
        "bay_depth_m": BAY_DEPTH,
        "bay_floor_width_m": round(BAY_FLOOR_FRONT - BAY_FLOOR_REAR, 3),
        "fire_step_height_m": BAY_STEP_H,
        "fire_step_width_m": BAY_STEP_WIDTH,
        "parapet_height_m": PARAPET_HEIGHT,
        "parapet_width_m": PARAPET_WIDTH,
        "parados_height_m": PARADOS_HEIGHT,
        "parados_width_m": PARADOS_WIDTH,
        "comm_depth_m": round(c_depth, 3),
        "comm_floor_width_m": round(COMM_FLOOR_HALF * 2.0, 3),
        "traverse_interval_m": 6.9,
    }
    grid = {
        "bay_depth_m": round(depth_grid, 3),
        "flat_floor_span_m": round(floor_span, 3),
        "fire_step_tread_rise_m": round(step_h, 3),
        "parapet_crest_above_ground_m": round(parapet_h, 3),
        "parados_crest_above_ground_m": round(parados_h, 3),
        "note": "0.5 m heightfield sampling smears the 0.10 m step riser and wall faces; the 0.25 m corridor strip carries the crisp visual profile",
    }
    return {"design": design, "grid_sampled": grid}


def build_fixtures(heights_q: Sequence[int]) -> Dict[str, object]:
    samples = []
    # regular lattice + trench centreline points (quantized bilinear + nearest)
    for jz in range(8, N, 32):
        for ix in range(8, N, 32):
            x, z = grid_to_world(ix, jz)
            samples.append({"x": x, "z": z, "q": int(heights_q[jz * N + ix]), "h": round(dequantize_height(heights_q[jz * N + ix]), 5)})
    for px, pz in [(-1.95, 1.45), (-10.75, 1.45), (7.55, 1.45), (-7.0, -1.45), (-8.1, -8.6), (6.6, 15.6), (0.0, 24.0), (-30.0, -30.0)]:
        h = sample_bilinear([dequantize_height(q) for q in heights_q], px, pz)
        samples.append({"x": px, "z": pz, "bilinear_h": round(h, 5)})
    return {"schema": "janus-ww1-terrain-fixtures-v1", "patch_size_m": PATCH_SIZE, "cell_m": CELL, "min_h": MIN_H, "max_h": MAX_H, "samples": samples}


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Compile deterministic WW1 look-dev terrain patch.")
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--preview-dir", default=None)
    args = parser.parse_args(argv)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    import time

    t0 = time.time()
    heights = build_heightfield()
    t1 = time.time()
    q = [quantize_height(h) for h in heights]
    heights_q = [dequantize_height(v) for v in q]
    normals = compute_normals(heights_q)
    t2 = time.time()
    ao = compute_ao_field(heights_q)
    t3 = time.time()
    slopes = compute_slope_field(heights_q, normals)
    hero_px, extra_px, splat_stats = build_splat(heights_q, slopes)
    t4 = time.time()
    noise = build_noise_lut()
    t5 = time.time()
    water_bodies = collect_water_bodies()
    wv, wi, winfo = build_water_mesh(water_bodies, heights_q)
    t6 = time.time()
    terrain_mesh = build_terrain_mesh(heights_q, normals, ao)
    strip_mesh, strip_info = build_strip_mesh(ao, heights_q, normals)
    apron_mesh, apron_info = build_apron_mesh(heights_q)
    shadow_mesh, shadow_info = build_shadow_proxy(heights_q, normals)
    t7 = time.time()

    prefix = "terrain_patch_128m"
    (out_dir / f"{prefix}.height16.bin").write_bytes(struct.pack(f"<{N * N}H", *q))
    (out_dir / f"{prefix}.splat_hero.bin").write_bytes(bytes(hero_px))
    (out_dir / f"{prefix}.splat_extra.bin").write_bytes(bytes(extra_px))
    (out_dir / f"{prefix}.noise.bin").write_bytes(bytes(noise))
    (out_dir / f"{prefix}.mesh.bin").write_bytes(terrain_mesh)
    (out_dir / f"{prefix}.strip.bin").write_bytes(strip_mesh)
    (out_dir / f"{prefix}.apron.bin").write_bytes(apron_mesh)
    (out_dir / f"{prefix}.shadow.bin").write_bytes(shadow_mesh)
    (out_dir / f"{prefix}.water.bin").write_bytes(build_water_bin(wv, wi))
    (out_dir / f"{prefix}.fixtures.json").write_text(json.dumps(build_fixtures(q), indent=2) + "\n", encoding="utf-8", newline="\n")

    metrics = measure_trench(heights_q)
    meta = {
        "schema": "janus-ww1-terrain-patch-v1",
        "seed": SEED,
        "patch_size_m": PATCH_SIZE,
        "half_extent_m": HALF,
        "height_cell_m": CELL,
        "height_samples": N,
        "height_bits": 16,
        "height_min_m": MIN_H,
        "height_max_m": MAX_H,
        "height_actual_min_m": round(min(heights_q), 4),
        "height_actual_max_m": round(max(heights_q), 4),
        "height_mean_m": round(sum(heights_q) / len(heights_q), 4),
        "splat_res": SPLAT_RES,
        "splat_px_size_m": round(PATCH_SIZE / SPLAT_RES, 4),
        "splat_channels": {
            "hero": ["mud", "clay_chalk", "broken_earth", "wetness"],
            "extra": ["scorched_earth", "gravel_ballast", "brick_rubble", "clay_subsoil"],
            "note": "residual_grass (flattened dead stubble) weight is max(0, 1 - mud - clay_chalk - broken_earth); hero slot 1 is Poly Haven excavated_soil_wall 2K churned clay wall",
        },
        "noise_lut": {"res": NOISE_RES, "layout": "RG detail normal XY, B micro breakup, A wet/rough mask", "detail_tile_m": 2.17},
        "trench": {
            "hero_bay_length_along_x_m": 27.5,
            "fire_bay_lengths_m": [5.1, 5.1, 4.5],
            "traverse_spacing_m": [6.9, 6.9],
            "traverse_drop_m": 2.9,
            "bay_depth_design_m": BAY_DEPTH,
            "floor_width_design_m": round(BAY_FLOOR_FRONT - BAY_FLOOR_REAR, 3),
            "fire_step_design_m": BAY_STEP_H,
            "parapet_design_m": PARAPET_HEIGHT,
            "parados_design_m": PARADOS_HEIGHT,
            "comm_depth_design_m": COMM_DEPTH,
            "comm_floor_width_design_m": COMM_FLOOR_HALF * 2,
            "segments": len(SEGMENTS),
            "total_centerline_m": round(sum(s.length for s in SEGMENTS), 2),
            "measured": metrics,
        },
        "craters": {
            "hero_count": sum(1 for c in CRATERS if c.hero),
            "shell_hole_count": len(SHELL_HOLES),
            "water_crater_count": sum(1 for c in CRATERS if c.fill > 0.0),
        },
        "water": {
            "bodies": [
                {"kind": wb["kind"], "cx": round(wb["cx"], 3), "cz": round(wb["cz"], 3), "level": round(wb["level"], 4), "radius": round(wb["radius"], 3)}
                for wb in water_bodies
            ],
            **winfo,
        },
        "vertices": {
            "terrain": N * N,
            "terrain_tris": struct.unpack_from("<I", terrain_mesh, 8)[0] // 3,
            **strip_info,
            **apron_info,
            **shadow_info,
            **winfo,
        },
        "splat_stats": splat_stats,
    }
    (out_dir / f"{prefix}.meta.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8", newline="\n")

    if args.preview_dir:
        pdir = Path(args.preview_dir)
        pdir.mkdir(parents=True, exist_ok=True)
        write_png_rgba(pdir / "height_preview.png", N, N, u16_preview(q))
        write_png_rgba(pdir / "splat_preview.png", SPLAT_RES, SPLAT_RES, splat_preview(hero_px, extra_px, SPLAT_RES))

    print(f"terrain built in {time.time() - t0:.1f}s -> {out_dir}")
    print(f"  heights {min(heights_q):.2f}..{max(heights_q):.2f} m; trench metrics {metrics}")
    print(f"  water bodies {len(water_bodies)}, water tris {winfo['water_tris']}; strip {strip_info}")
    print(f"  splat stats {splat_stats}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
