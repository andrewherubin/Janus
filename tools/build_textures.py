"""Generate the Janus procedural texture set (PNG) deterministically.

All textures are synthesized from tileable value-noise fields using only the
Python standard library so the set can be regenerated and verified without
external art tooling or binary dependencies.
"""

from __future__ import annotations

import argparse
import functools
import math
import struct
import zlib
from collections import OrderedDict
from pathlib import Path
from typing import Callable, Dict, List, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "textures"

Color3 = Tuple[float, float, float]
Row3 = List[int]
Period = Tuple[int, int]


def _hash_value(ix: int, iy: int, period: Period, seed: int) -> float:
    ix %= period[0]
    iy %= period[1]
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n ^= n >> 16
    return (n & 0xFFFFFF) / 16777215.0


@functools.lru_cache(maxsize=None)
def _lattice(px: int, py: int, seed: int) -> List[List[float]]:
    return [[_hash_value(ix, iy, (px, py), seed) for ix in range(px)] for iy in range(py)]


def _noise(u: float, v: float, period: Period, seed: int) -> float:
    px, py = period
    grid = _lattice(px, py, seed)
    x = u * px
    y = v * py
    x0 = math.floor(x)
    y0 = math.floor(y)
    tx = x - x0
    ty = y - y0
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    ix = x0 % px
    iy = y0 % py
    ix1 = (ix + 1) % px
    iy1 = (iy + 1) % py
    rowa = grid[iy]
    rowb = grid[iy1]
    a = rowa[ix]
    b = rowa[ix1]
    c = rowb[ix]
    d = rowb[ix1]
    top = a + (b - a) * tx
    bottom = c + (d - c) * tx
    return top + (bottom - top) * ty


def _fbm(
    u: float,
    v: float,
    period: Period,
    octaves: int,
    seed: int,
    gain: float = 0.5,
) -> float:
    total = 0.0
    amp = 1.0
    norm = 0.0
    px, py = period
    floor = math.floor
    for i in range(octaves):
        grid = _lattice(px, py, seed + i * 97)
        x = u * px
        y = v * py
        x0 = floor(x)
        y0 = floor(y)
        tx = x - x0
        ty = y - y0
        tx = tx * tx * (3.0 - 2.0 * tx)
        ty = ty * ty * (3.0 - 2.0 * ty)
        ix = x0 % px
        iy = y0 % py
        ix1 = ix + 1 if ix + 1 < px else 0
        iy1 = iy + 1 if iy + 1 < py else 0
        rowa = grid[iy]
        rowb = grid[iy1]
        top = rowa[ix] + (rowa[ix1] - rowa[ix]) * tx
        bottom = rowb[ix] + (rowb[ix1] - rowb[ix]) * tx
        total += (top + (bottom - top) * ty) * amp
        norm += amp
        amp *= gain
        px *= 2
        py *= 2
    return total / norm


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 == edge0:
        return 0.0 if x < edge0 else 1.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def _mix(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _to_byte(x: float) -> int:
    return int(max(0, min(255, round(_clamp01(x) * 255.0))))


def _encode_png(width: int, height: int, rows: Sequence[Sequence[int]], color_type: int = 2) -> bytes:
    def chunk(tag: bytes, payload: bytes) -> bytes:
        body = tag + payload
        return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    raw = bytearray()
    for row in rows:
        raw.append(0)
        raw.extend(row)
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    data += chunk(b"IEND", b"")
    return data


def _render(
    name: str,
    size: int,
    fn: Callable[[float, float], Color3],
    height_fn: Callable[[float, float], float] | None = None,
    normal_strength: float = 2.0,
) -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    rows: List[Row3] = []
    heights: List[List[float]] = []
    for y in range(size):
        v = y / size
        row: Row3 = []
        hrow: List[float] = []
        for x in range(size):
            u = x / size
            r, g, b = fn(u, v)
            row.extend((_to_byte(r), _to_byte(g), _to_byte(b)))
            if height_fn is not None:
                hrow.append(height_fn(u, v))
        rows.append(row)
        if height_fn is not None:
            heights.append(hrow)

    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out[name] = (size, size, rows)
    if height_fn is not None:
        normals: List[Row3] = []
        for y in range(size):
            row_n: Row3 = []
            for x in range(size):
                left = heights[y][(x - 1) % size]
                right = heights[y][(x + 1) % size]
                up = heights[(y - 1) % size][x]
                down = heights[(y + 1) % size][x]
                dx = (right - left) * normal_strength
                dy = (down - up) * normal_strength
                nx, ny, nz = -dx, dy, 1.0
                length = math.sqrt(nx * nx + ny * ny + nz * nz)
                nx /= length
                ny /= length
                nz /= length
                row_n.extend((_to_byte(nx * 0.5 + 0.5), _to_byte(ny * 0.5 + 0.5), _to_byte(nz * 0.5 + 0.5)))
            normals.append(row_n)
        out[name + "_n"] = (size, size, normals)
    return out


def _ground_grass(u: float, v: float) -> Color3:
    patches = _fbm(u, v, (4, 4), 4, 101)
    clumps = _fbm(u, v, (16, 16), 3, 211)
    blades = _noise(u, v, (96, 96), 307)
    dry = _smoothstep(0.58, 0.78, _fbm(u, v, (3, 3), 2, 401))
    base = 0.60 + patches * 0.26 + (clumps - 0.5) * 0.18 + (blades - 0.5) * 0.14
    r = base * (0.82 + dry * 0.34)
    g = base * (0.95 + dry * 0.06)
    b = base * (0.72 + dry * 0.10)
    return (r, g, b)


def _ground_grass_h(u: float, v: float) -> float:
    return _fbm(u, v, (16, 16), 3, 211) * 0.7 + _noise(u, v, (64, 64), 307) * 0.3


def _ground_mud(u: float, v: float) -> Color3:
    churn = _fbm(u, v, (4, 4), 4, 503)
    ruts = _noise(u, v, (3, 14), 601)
    wet = _smoothstep(0.30, 0.62, _fbm(u, v, (5, 5), 3, 709))
    pebble = _smoothstep(0.80, 0.92, _noise(u, v, (48, 48), 811))
    base = 0.62 + churn * 0.22 - wet * 0.24 + (ruts - 0.5) * 0.14
    base += pebble * 0.16
    r = base * 0.94
    g = base * 0.89
    b = base * 0.80
    return (r, g, b)


def _ground_mud_h(u: float, v: float) -> float:
    wet = _smoothstep(0.30, 0.62, _fbm(u, v, (5, 5), 3, 709))
    ruts = _noise(u, v, (3, 14), 601)
    return _fbm(u, v, (8, 8), 3, 503) * 0.6 + ruts * 0.3 - wet * 1.1


def _ground_dirt(u: float, v: float) -> Color3:
    dust = _fbm(u, v, (4, 4), 4, 907)
    tracks = _noise(u, v, (2, 18), 1009)
    grit = _noise(u, v, (72, 72), 1103)
    stones = _smoothstep(0.83, 0.94, _noise(u, v, (36, 36), 1201))
    base = 0.72 + (dust - 0.5) * 0.22 + (tracks - 0.5) * 0.16 + (grit - 0.5) * 0.12
    base += stones * 0.14
    r = base * 1.02
    g = base * 0.93
    b = base * 0.80
    return (r, g, b)


def _ground_dirt_h(u: float, v: float) -> float:
    tracks = _noise(u, v, (2, 18), 1009)
    stones = _smoothstep(0.83, 0.94, _noise(u, v, (36, 36), 1201))
    return _fbm(u, v, (10, 10), 3, 907) * 0.5 + tracks * 0.25 + stones * 0.7


def _plaster(u: float, v: float) -> Color3:
    stain = _fbm(u, v, (3, 3), 4, 1301)
    fine = _fbm(u, v, (18, 18), 3, 1409)
    crack_field = _fbm(u, v, (5, 5), 3, 1511)
    crack = _smoothstep(0.018, 0.0, abs(crack_field - 0.5))
    crack2 = _smoothstep(0.012, 0.0, abs(_fbm(u, v, (7, 7), 2, 1607) - 0.52))
    base = 0.80 + (stain - 0.5) * 0.22 + (fine - 0.5) * 0.12
    base -= max(crack, crack2) * 0.26
    r = base * 1.0
    g = base * 0.97
    b = base * 0.90
    return (r, g, b)


def _plaster_h(u: float, v: float) -> float:
    crack_field = _fbm(u, v, (5, 5), 3, 1511)
    crack = _smoothstep(0.018, 0.0, abs(crack_field - 0.5))
    return _fbm(u, v, (12, 12), 3, 1409) * 0.7 - crack * 0.9


def _brick(u: float, v: float) -> Color3:
    rows = 8
    cols = 4
    row_f = v * rows
    row_i = math.floor(row_f)
    fy = row_f - row_i
    fu = u * cols + (0.5 if row_i % 2 == 0 else 0.0)
    col_i = math.floor(fu)
    fx = fu - col_i
    mortar = 0.085
    edge_x = min(fx, 1.0 - fx)
    edge_y = min(fy, 1.0 - fy)
    if edge_x < mortar or edge_y < mortar * 1.6:
        base = 0.58 + _fbm(u, v, (16, 16), 2, 1709) * 0.12
        return (base * 0.96, base * 0.94, base * 0.88)
    tone = _hash_value(col_i, row_i, (cols, rows), 1811) * 0.22
    rough = _fbm(u, v, (20, 20), 3, 1901)
    base = 0.68 + tone + (rough - 0.5) * 0.18
    chip = _smoothstep(0.18, 0.0, edge_x - mortar) * 0.08
    base -= chip
    r = base * 1.04
    g = base * 0.86
    b = base * 0.76
    return (r, g, b)


def _brick_h(u: float, v: float) -> float:
    rows = 8
    cols = 4
    row_f = v * rows
    row_i = math.floor(row_f)
    fy = row_f - row_i
    fu = u * cols + (0.5 if row_i % 2 == 0 else 0.0)
    col_i = math.floor(fu)
    fx = fu - col_i
    edge_x = min(fx, 1.0 - fx)
    edge_y = min(fy, 1.0 - fy)
    if edge_x < 0.085 or edge_y < 0.136:
        return 0.25 + _noise(u, v, (24, 24), 1709) * 0.08
    return 0.72 + _fbm(u, v, (16, 16), 3, 1901) * 0.16


def _concrete(u: float, v: float) -> Color3:
    mottle = _fbm(u, v, (4, 4), 4, 2003)
    grit = _noise(u, v, (64, 64), 2101)
    pit = _smoothstep(0.86, 0.95, _noise(u, v, (40, 40), 2203))
    seam = _smoothstep(0.02, 0.0, min(abs((u * 2.0) % 1.0 - 0.0), abs((v * 2.0) % 1.0 - 0.0)))
    seam += _smoothstep(0.02, 0.0, min(abs((u * 2.0) % 1.0 - 1.0), abs((v * 2.0) % 1.0 - 1.0)))
    base = 0.78 + (mottle - 0.5) * 0.24 + (grit - 0.5) * 0.10 - pit * 0.18 - seam * 0.22
    r = base * 0.99
    g = base * 0.98
    b = base * 0.94
    return (r, g, b)


def _concrete_h(u: float, v: float) -> float:
    mottle = _fbm(u, v, (8, 8), 3, 2003)
    pit = _smoothstep(0.86, 0.95, _noise(u, v, (40, 40), 2203))
    return mottle * 0.7 - pit * 0.8


def _wood(u: float, v: float) -> Color3:
    grain = _fbm(u, v, (3, 26), 4, 2309)
    fine = _noise(u, v, (12, 64), 2411)
    rows = 4
    plank_f = v * rows
    plank_i = math.floor(plank_f)
    ply = plank_f - plank_i
    seam = _smoothstep(0.045, 0.0, min(ply, 1.0 - ply))
    plank_tone = (_hash_value(plank_i, 0, (1, rows), 2503) - 0.5) * 0.16
    knot_n = _noise(u, v, (4, 4), 2609)
    knot = _smoothstep(0.08, 0.0, abs(knot_n - 0.86))
    base = 0.74 + (grain - 0.5) * 0.26 + plank_tone + (fine - 0.5) * 0.08 - seam * 0.28 - knot * 0.14
    r = base * 1.02
    g = base * 0.88
    b = base * 0.72
    return (r, g, b)


def _wood_h(u: float, v: float) -> float:
    grain = _fbm(u, v, (3, 26), 4, 2309)
    rows = 4
    ply = (v * rows) - math.floor(v * rows)
    seam = _smoothstep(0.045, 0.0, min(ply, 1.0 - ply))
    return grain * 0.6 - seam * 0.9


def _roof(u: float, v: float) -> Color3:
    ribs = 0.5 + 0.5 * math.sin(u * math.tau * 16.0)
    weather = _fbm(u, v, (6, 4), 4, 2707)
    rust = _smoothstep(0.55, 0.78, _fbm(u, v, (4, 4), 3, 2803))
    streak = _noise(u, v, (14, 3), 2909)
    base = 0.60 + ribs * 0.20 + (weather - 0.5) * 0.22 + (streak - 0.5) * 0.08
    r = base * (0.90 + rust * 0.28)
    g = base * (0.88 - rust * 0.02)
    b = base * (0.82 - rust * 0.16)
    return (r, g, b)


def _roof_h(u: float, v: float) -> float:
    ribs = 0.5 + 0.5 * math.sin(u * math.tau * 16.0)
    return ribs * 0.8 + _fbm(u, v, (8, 4), 3, 2707) * 0.25


def _metal(u: float, v: float) -> Color3:
    brushed = _fbm(u, v, (18, 4), 3, 3001)
    panels = _smoothstep(0.02, 0.0, min(abs((u * 2.0) % 1.0), abs((v * 2.0) % 1.0)))
    panels += _smoothstep(0.02, 0.0, min(abs((u * 2.0) % 1.0 - 1.0), abs((v * 2.0) % 1.0 - 1.0)))
    rust_field = _fbm(u, v, (5, 5), 4, 3109)
    rust = _smoothstep(0.50, 0.74, rust_field)
    scratch = _smoothstep(0.96, 1.0, _noise(u, v, (40, 40), 3203))
    base = 0.70 + (brushed - 0.5) * 0.20 + (rust - 0.5) * 0.20 - panels * 0.16 + scratch * 0.16
    r = base * (0.98 + rust * 0.16)
    g = base * (0.96 - rust * 0.05)
    b = base * (0.93 - rust * 0.14)
    return (r, g, b)


def _metal_h(u: float, v: float) -> float:
    brushed = _fbm(u, v, (18, 4), 3, 3001)
    rust = _smoothstep(0.50, 0.74, _fbm(u, v, (5, 5), 4, 3109))
    return brushed * 0.5 + rust * 0.35


def _rock(u: float, v: float) -> Color3:
    base_n = _fbm(u, v, (4, 4), 4, 3301)
    ridge = 1.0 - abs(2.0 * _fbm(u, v, (6, 6), 4, 3407) - 1.0)
    cracks = _smoothstep(0.04, 0.0, abs(_fbm(u, v, (5, 5), 3, 3503) - 0.48))
    grain = _noise(u, v, (48, 48), 3607)
    base = 0.58 + base_n * 0.22 + ridge * 0.16 - cracks * 0.30 + (grain - 0.5) * 0.08
    r = base * 0.98
    g = base * 0.97
    b = base * 0.93
    return (r, g, b)


def _rock_h(u: float, v: float) -> float:
    ridge = 1.0 - abs(2.0 * _fbm(u, v, (6, 6), 4, 3407) - 1.0)
    cracks = _smoothstep(0.04, 0.0, abs(_fbm(u, v, (5, 5), 3, 3503) - 0.48))
    return ridge * 0.8 - cracks * 1.0


def _foliage(u: float, v: float) -> Color3:
    clump = _fbm(u, v, (6, 6), 4, 3701)
    needles = _noise(u, v, (64, 64), 3803)
    gaps = _smoothstep(0.32, 0.18, _fbm(u, v, (10, 10), 3, 3907))
    base = 0.58 + clump * 0.26 + (needles - 0.5) * 0.22 - gaps * 0.24
    r = base * 0.93
    g = base * 1.0
    b = base * 0.88
    return (r, g, b)


def _foliage_h(u: float, v: float) -> float:
    return _fbm(u, v, (12, 12), 3, 3701) * 0.6 + _noise(u, v, (48, 48), 3803) * 0.4


def _fabric(u: float, v: float) -> Color3:
    weave_u = 0.5 + 0.5 * math.sin(u * math.tau * 28.0)
    weave_v = 0.5 + 0.5 * math.sin(v * math.tau * 28.0)
    weave = (weave_u + weave_v) * 0.5
    stain = _fbm(u, v, (4, 4), 3, 4001)
    grit = _noise(u, v, (56, 56), 4103)
    base = 0.68 + weave * 0.12 + (stain - 0.5) * 0.18 + (grit - 0.5) * 0.10
    r = base * 1.0
    g = base * 0.96
    b = base * 0.88
    return (r, g, b)


def _fabric_h(u: float, v: float) -> float:
    weave_u = 0.5 + 0.5 * math.sin(u * math.tau * 28.0)
    weave_v = 0.5 + 0.5 * math.sin(v * math.tau * 28.0)
    return (weave_u + weave_v) * 0.5 + _noise(u, v, (40, 40), 4001) * 0.2


def _water(u: float, v: float) -> Color3:
    ripple = _fbm(u, v, (5, 5), 3, 4201)
    base = 0.42 + (ripple - 0.5) * 0.34
    return (base * 0.86, base * 0.94, base * 0.98)


def _water_h(u: float, v: float) -> float:
    w1 = math.sin((u * 4.0 + v * 2.0) * math.tau) * 0.25
    w2 = math.sin((u * -2.0 + v * 6.0) * math.tau) * 0.16
    return _fbm(u, v, (6, 6), 3, 4201) * 0.6 + w1 + w2


@functools.lru_cache(maxsize=None)
def _sky_rows() -> Tuple[int, int, List[List[int]]]:
    width, height = 768, 384
    rows: List[List[int]] = []
    for y in range(height):
        v = y / (height - 1)
        row: List[int] = []
        for x in range(width):
            u = x / width
            horizon = _smoothstep(0.56, 0.47, v)
            zenith = _smoothstep(0.50, 0.0, v)
            sky_r = _mix(0.70, 0.27, zenith)
            sky_g = _mix(0.67, 0.33, zenith)
            sky_b = _mix(0.60, 0.41, zenith)
            ground_r, ground_g, ground_b = _mix(0.36, 0.23, _smoothstep(0.52, 1.0, v)), _mix(0.35, 0.25, _smoothstep(0.52, 1.0, v)), _mix(0.30, 0.23, _smoothstep(0.52, 1.0, v))
            # Layered overcast cloud deck, stretched horizontally and wrapping in U.
            cloud = _fbm(u, v * 1.35, (3, 5), 5, 5003)
            detail = _fbm(u, v * 1.6, (9, 13), 4, 5101)
            cover = _smoothstep(0.36, 0.72, cloud * 0.72 + detail * 0.28)
            cloud_shade = _mix(0.44, 0.86, _smoothstep(0.1, 0.85, cloud * 0.6 + detail * 0.4))
            base_r = _mix(sky_r, ground_r, horizon)
            base_g = _mix(sky_g, ground_g, horizon)
            base_b = _mix(sky_b, ground_b, horizon)
            r = _mix(base_r, cloud_shade * 1.03, cover * 0.72)
            g = _mix(base_g, cloud_shade * 1.0, cover * 0.72)
            b = _mix(base_b, cloud_shade * 0.95, cover * 0.72)
            # Diffused low sun glow behind the cloud layer.
            sun_u, sun_v = 0.67, 0.447
            du = min(abs(u - sun_u), 1.0 - abs(u - sun_u))
            dv = (v - sun_v) * 0.62
            dist = math.sqrt(du * du * 2.4 + dv * dv)
            glow = math.exp(-dist * 11.0) * 0.55 + math.exp(-dist * 3.4) * 0.20
            r += glow * 0.75
            g += glow * 0.62
            b += glow * 0.40
            # Muted horizon haze band.
            haze = _smoothstep(0.62, 0.50, v) * _smoothstep(0.40, 0.50, v)
            r = _mix(r, 0.66, haze * 0.34)
            g = _mix(g, 0.63, haze * 0.34)
            b = _mix(b, 0.56, haze * 0.34)
            row.extend((_to_byte(r), _to_byte(g), _to_byte(b)))
        rows.append(row)
    return width, height, rows


@functools.lru_cache(maxsize=None)
def _smoke_puff_rows() -> Tuple[int, int, List[List[int]]]:
    size = 64
    rows: List[List[int]] = []
    for y in range(size):
        v = (y + 0.5) / size
        row: List[int] = []
        for x in range(size):
            u = (x + 0.5) / size
            dx = (u - 0.5) * 2.0
            dy = (v - 0.5) * 2.0
            dist = math.sqrt(dx * dx + dy * dy)
            noise = _fbm(u, v, (4, 4), 4, 6007)
            edge = 0.88 - noise * 0.42
            alpha = _smoothstep(edge, edge - 0.55, dist)
            alpha *= _smoothstep(1.0, 0.72, dist) * 0.85
            shade = 0.62 + noise * 0.28 - _smoothstep(0.5, 1.0, v) * 0.16
            row.extend((_to_byte(shade * 0.96), _to_byte(shade * 0.94), _to_byte(shade * 0.90), _to_byte(alpha)))
        rows.append(row)
    return size, size, rows


def _render_sky() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    width, height, rows = _sky_rows()
    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out["sky_overcast"] = (width, height, rows)
    return out


def _render_smoke() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    size, _, rows = _smoke_puff_rows()
    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out["smoke_puff"] = (size, size, rows)
    return out


TEXTURE_BUILDERS: "OrderedDict[str, Callable[[], OrderedDict[str, Tuple[int, int, List[List[int]]]]]]" = OrderedDict(
    [
        ("ground_grass", lambda: _render("ground_grass", 256, _ground_grass, _ground_grass_h, 2.4)),
        ("ground_mud", lambda: _render("ground_mud", 256, _ground_mud, _ground_mud_h, 2.4)),
        ("ground_dirt", lambda: _render("ground_dirt", 256, _ground_dirt, _ground_dirt_h, 2.2)),
        ("plaster", lambda: _render("plaster", 128, _plaster, _plaster_h, 2.0)),
        ("brick", lambda: _render("brick", 128, _brick, _brick_h, 3.0)),
        ("concrete", lambda: _render("concrete", 128, _concrete, _concrete_h, 2.0)),
        ("wood", lambda: _render("wood", 128, _wood, _wood_h, 2.2)),
        ("roof", lambda: _render("roof", 128, _roof, _roof_h, 2.6)),
        ("metal", lambda: _render("metal", 128, _metal, _metal_h, 1.8)),
        ("rock", lambda: _render("rock", 128, _rock, _rock_h, 2.8)),
        ("foliage", lambda: _render("foliage", 128, _foliage, _foliage_h, 2.2)),
        ("fabric", lambda: _render("fabric", 128, _fabric, _fabric_h, 1.6)),
        ("water", lambda: _render("water", 128, _water, _water_h, 2.0)),
        ("sky_overcast", _render_sky),
        ("smoke_puff", _render_smoke),
    ]
)


def texture_names() -> List[str]:
    """Return output file stems in deterministic generation order."""
    return list(render_assets().keys())


@functools.lru_cache(maxsize=None)
def render_assets() -> Dict[str, Tuple[int, int, int, List[List[int]]]]:
    """Render all textures once and return stem -> (width, height, color_type, rows)."""
    out: "OrderedDict[str, Tuple[int, int, int, List[List[int]]]]" = OrderedDict()
    for builder in TEXTURE_BUILDERS.values():
        for stem, (width, height, rows) in builder().items():
            color_type = 6 if stem == "smoke_puff" else 2
            out[stem] = (width, height, color_type, rows)
    return out


def build_all(out_dir: Path, check: bool = False) -> List[Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    assets = render_assets()
    written: List[Path] = []
    failures: List[str] = []
    for stem, (width, height, color_type, rows) in assets.items():
        path = out_dir / f"{stem}.png"
        encoded = _encode_png(width, height, rows, color_type)
        if check:
            if not path.exists() or path.read_bytes() != encoded:
                failures.append(str(path))
        else:
            path.write_bytes(encoded)
        written.append(path)
    if check and failures:
        raise SystemExit("Out-of-date generated textures:\n" + "\n".join(failures))
    return written


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate Janus deterministic procedural PNG textures.")
    parser.add_argument("--out", default=str(DEFAULT_OUT), help="Output directory (default: game/assets/textures)")
    parser.add_argument("--check", action="store_true", help="Verify files match generator output without writing")
    parser.add_argument("--list", action="store_true", help="List texture names")
    args = parser.parse_args(argv)
    if args.list:
        print("\n".join(texture_names()))
        return 0
    out_dir = Path(args.out)
    written = build_all(out_dir, check=args.check)
    verb = "Verified" if args.check else "Wrote"
    print(f"{verb} {len(written)} texture files in {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
