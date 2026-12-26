"""Generate the Janus procedural texture set (PNG) deterministically.

All textures are synthesized from tileable value-noise fields using only the
Python standard library so the set can be regenerated and verified without
external art tooling or binary dependencies.

Conventions:
- ``<name>.png``: sRGB albedo.
- ``<name>_n.png``: tangent-space normal map derived from the height field.
- ``<name>_r.png``: grayscale roughness map (R=G=B).
- ``<name>_ao.png``: grayscale ambient-occlusion/cavity map (selected materials).
- ``<name>_m.png``: grayscale metallic map (metal and roof).
- ``sky_overcast.png``: 2:1 overcast sky panorama.
- ``smoke_puff.png``: RGBA soft smoke particle sprite.
"""

from __future__ import annotations

import argparse
import functools
import math
import struct
import zlib
from collections import OrderedDict
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "textures"

Period = Tuple[int, int]
CoordTables = Tuple[Tuple[int, ...], Tuple[int, ...], Tuple[float, ...], Tuple[int, ...], Tuple[int, ...], Tuple[float, ...]]
Bundle = "OrderedDict[str, Tuple[int, int, List[List[int]]]]"


def _hash_value(ix: int, iy: int, period: Period, seed: int) -> float:
    ix %= period[0]
    iy %= period[1]
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n ^= n >> 16
    return (n & 0xFFFFFF) / 16777215.0


@functools.lru_cache(maxsize=None)
def _lattice(px: int, py: int, seed: int) -> Tuple[Tuple[float, ...], ...]:
    return tuple(
        tuple(_hash_value(ix, iy, (px, py), seed) for ix in range(px))
        for iy in range(py)
    )


@functools.lru_cache(maxsize=None)
def _coord_tables(px: int, py: int, width: int, height: int, su: float, sv: float) -> CoordTables:
    x0s: List[int] = []
    x1s: List[int] = []
    txs: List[float] = []
    for ix in range(width):
        x = ((ix + 0.5) / width) * su * px
        x0 = math.floor(x)
        tx = x - x0
        tx = tx * tx * (3.0 - 2.0 * tx)
        i0 = x0 % px
        x0s.append(i0)
        x1s.append((i0 + 1) % px)
        txs.append(tx)
    y0s: List[int] = []
    y1s: List[int] = []
    tys: List[float] = []
    for iy in range(height):
        y = ((iy + 0.5) / height) * sv * py
        y0 = math.floor(y)
        ty = y - y0
        ty = ty * ty * (3.0 - 2.0 * ty)
        j0 = y0 % py
        y0s.append(j0)
        y1s.append((j0 + 1) % py)
        tys.append(ty)
    return tuple(x0s), tuple(x1s), tuple(txs), tuple(y0s), tuple(y1s), tuple(tys)


def _eval_fbm(
    width: int,
    height: int,
    period: Period,
    octaves: int,
    seed: int,
    gain: float = 0.5,
    su: float = 1.0,
    sv: float = 1.0,
) -> List[float]:
    acc = [[0.0] * width for _ in range(height)]
    amp = 1.0
    norm = 0.0
    px, py = period
    for oi in range(octaves):
        grid = _lattice(px, py, seed + oi * 97)
        x0s, x1s, txs, y0s, y1s, tys = _coord_tables(px, py, width, height, su, sv)
        for y in range(height):
            y0 = y0s[y]
            y1 = y1s[y]
            ty = tys[y]
            ra = grid[y0]
            rb = grid[y1]
            if ty == 0.0:
                row = list(ra)
            else:
                row = [ra[i] + (rb[i] - ra[i]) * ty for i in range(px)]
            prev = acc[y]
            acc[y] = [
                prev[x] + (row[x0s[x]] + (row[x1s[x]] - row[x0s[x]]) * txs[x]) * amp
                for x in range(width)
            ]
        norm += amp
        amp *= gain
        px *= 2
        py *= 2
    inv = 1.0 / norm
    return [v * inv for row in acc for v in row]


class _Tex:
    __slots__ = ("w", "h", "n", "_fields")

    def __init__(self, w: int, h: Optional[int] = None) -> None:
        self.w = w
        self.h = w if h is None else h
        self.n = self.w * self.h
        self._fields: Dict[Tuple[object, ...], List[float]] = {}

    def fbm(
        self,
        period: Period,
        octaves: int,
        seed: int,
        gain: float = 0.5,
        su: float = 1.0,
        sv: float = 1.0,
    ) -> List[float]:
        key = (period, octaves, seed, gain, su, sv)
        field = self._fields.get(key)
        if field is None:
            field = _eval_fbm(self.w, self.h, period, octaves, seed, gain, su, sv)
            self._fields[key] = field
        return field


def _sstep(e0: float, e1: float, x: float) -> float:
    if e0 == e1:
        return 0.0 if x < e0 else 1.0
    t = (x - e0) / (e1 - e0)
    if t <= 0.0:
        return 0.0
    if t >= 1.0:
        return 1.0
    return t * t * (3.0 - 2.0 * t)


def _sstep_arr(values: Sequence[float], e0: float, e1: float) -> List[float]:
    if e0 == e1:
        return [0.0 if v < e0 else 1.0 for v in values]
    inv = 1.0 / (e1 - e0)
    out: List[float] = []
    for v in values:
        t = (v - e0) * inv
        if t <= 0.0:
            out.append(0.0)
        elif t >= 1.0:
            out.append(1.0)
        else:
            out.append(t * t * (3.0 - 2.0 * t))
    return out


def _clamp(x: float, lo: float, hi: float) -> float:
    return lo if x < lo else (hi if x > hi else x)


def _clip01(x: float) -> float:
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def _mix(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _to_byte(x: float) -> int:
    return int(max(0, min(255, round(_clip01(x) * 255.0))))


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
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 8))
    data += chunk(b"IEND", b"")
    return data


def _rgb_rows(r: Sequence[float], g: Sequence[float], b: Sequence[float], w: int, h: int) -> List[List[int]]:
    rows: List[List[int]] = []
    for y in range(h):
        start = y * w
        end = start + w
        row: List[int] = []
        for i in range(start, end):
            row.extend((_to_byte(r[i]), _to_byte(g[i]), _to_byte(b[i])))
        rows.append(row)
    return rows


def _gray_rows(values: Sequence[float], w: int, h: int) -> List[List[int]]:
    rows: List[List[int]] = []
    for y in range(h):
        start = y * w
        end = start + w
        row: List[int] = []
        for i in range(start, end):
            v = _to_byte(values[i])
            row.extend((v, v, v))
        rows.append(row)
    return rows


def _normal_rows(height: Sequence[float], w: int, h: int, strength: float) -> List[List[int]]:
    rows: List[List[int]] = []
    for y in range(h):
        up_base = ((y - 1) % h) * w
        down_base = ((y + 1) % h) * w
        base = y * w
        row: List[int] = []
        for x in range(w):
            left = height[base + (x - 1) % w]
            right = height[base + (x + 1) % w]
            up = height[up_base + x]
            down = height[down_base + x]
            dx = (right - left) * strength
            dy = (down - up) * strength
            nx, ny, nz = -dx, dy, 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            nx *= inv
            ny *= inv
            nz *= inv
            row.extend((_to_byte(nx * 0.5 + 0.5), _to_byte(ny * 0.5 + 0.5), _to_byte(nz * 0.5 + 0.5)))
        rows.append(row)
    return rows


def _ao_array(height: Sequence[float], w: int, h: int, strength: float) -> List[float]:
    out: List[float] = [1.0] * (w * h)
    for y in range(h):
        ym = ((y - 1) % h) * w
        yp = ((y + 1) % h) * w
        base = y * w
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            i = base + x
            avg = (
                height[base + xm] + height[base + xp]
                + height[ym + x] + height[yp + x]
                + height[ym + xm] + height[ym + xp]
                + height[yp + xm] + height[yp + xp]
            ) * 0.125
            cavity = (avg - height[i]) * strength * 5.0
            ao = 1.0 - cavity
            if cavity < 0.0:
                ao += cavity * 0.15
            out[i] = _clamp(ao, 0.30, 1.0)
    return out


def _bundle(
    name: str,
    w: int,
    h: int,
    r: Sequence[float],
    g: Sequence[float],
    b: Sequence[float],
    height: Sequence[float],
    normal_strength: float,
    rough: Sequence[float],
    ao_strength: Optional[float] = None,
    metal: Optional[Sequence[float]] = None,
) -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out[name] = (w, h, _rgb_rows(r, g, b, w, h))
    out[name + "_n"] = (w, h, _normal_rows(height, w, h, normal_strength))
    out[name + "_r"] = (w, h, _gray_rows([_clip01(v) for v in rough], w, h))
    if ao_strength is not None:
        out[name + "_ao"] = (w, h, _gray_rows(_ao_array(height, w, h, ao_strength), w, h))
    if metal is not None:
        out[name + "_m"] = (w, h, _gray_rows([_clip01(v) for v in metal], w, h))
    return out


def _add_stud(
    r: List[float],
    g: List[float],
    b: List[float],
    height: List[float],
    w: int,
    h: int,
    u: float,
    v: float,
    radius: float,
    tone: float = 0.10,
    bright: float = 0.12,
) -> None:
    px = u * w
    py = v * h
    rad_px = max(1, int(math.ceil(radius * w)))
    cx = int(round(px))
    cy = int(round(py))
    for dy in range(-rad_px, rad_px + 1):
        yy = (cy + dy) % h
        for dx in range(-rad_px, rad_px + 1):
            d = math.sqrt(dx * dx + dy * dy) / max(1.0, radius * w)
            if d > 1.0:
                continue
            xx = (cx + dx) % w
            i = yy * w + xx
            m = 1.0 - d * d
            r[i] = _clip01(r[i] + (tone + bright) * m - tone * m * 0.4)
            g[i] = _clip01(g[i] + (tone + bright) * m * 0.94)
            b[i] = _clip01(b[i] + (tone + bright) * m * 0.82)
            height[i] += 0.16 * m


def _build_ground_grass() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    patches = t.fbm((4, 4), 5, 101)
    clumps = t.fbm((16, 16), 3, 211)
    blades = t.fbm((72, 72), 2, 307, gain=0.6)
    dry = _sstep_arr(t.fbm((3, 3), 3, 401), 0.55, 0.78)
    soil = _sstep_arr(t.fbm((9, 9), 3, 503), 0.34, 0.20)
    mott = t.fbm((7, 7), 3, 601)
    base = [
        0.50 + (p - 0.5) * 0.34 + (c - 0.5) * 0.24 + (bl - 0.5) * 0.16 - s * 0.18 + (m - 0.5) * 0.10
        for p, c, bl, s, m in zip(patches, clumps, blades, soil, mott)
    ]
    r = [v * (0.80 + d * 0.36) for v, d in zip(base, dry)]
    g = [v * (0.94 + d * 0.08 + (m - 0.5) * 0.10) for v, d, m in zip(base, dry, mott)]
    b = [v * (0.70 + d * 0.12) for v, d in zip(base, dry)]
    hgt = [
        0.32 + c * 0.42 + bl * 0.32 + p * 0.16 - s * 0.22 + (m - 0.5) * 0.08
        for c, bl, p, s, m in zip(clumps, blades, patches, soil, mott)
    ]
    rough = [_clamp(0.88 + (bl - 0.5) * 0.10 + (d - 0.5) * 0.06 + s * 0.04, 0.6, 0.98) for bl, d, s in zip(blades, dry, soil)]
    return _bundle("ground_grass", w, h, r, g, b, hgt, 2.8, rough, ao_strength=2.2)


def _build_ground_mud() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    churn = t.fbm((4, 4), 5, 503)
    ruts = t.fbm((2, 22), 3, 601)
    ruts2 = t.fbm((22, 2), 2, 655)
    wet = _sstep_arr(t.fbm((5, 5), 3, 709), 0.44, 0.64)
    crack_field = t.fbm((8, 8), 3, 811)
    crack = [_sstep(0.040, 0.0, abs(v - 0.5)) for v in crack_field]
    pebbles = _sstep_arr(t.fbm((44, 44), 2, 907), 0.82, 0.94)
    fine = t.fbm((48, 48), 2, 1009)
    base = [
        0.43 + (c - 0.5) * 0.24 + (ru - 0.5) * 0.16 + (r2 - 0.5) * 0.08 + (f - 0.5) * 0.08
        - wt * 0.14 + pb * 0.16 - ck * 0.16 * (1.0 - wt)
        for c, ru, r2, f, wt, pb, ck in zip(churn, ruts, ruts2, fine, wet, pebbles, crack)
    ]
    r = [v * 1.03 for v in base]
    g = [v * 0.90 + wt * 0.02 for v, wt in zip(base, wet)]
    b = [v * 0.74 + wt * 0.04 for v, wt in zip(base, wet)]
    hgt = [
        0.38 + c * 0.36 + ru * 0.28 + r2 * 0.10 + pb * 0.34 - wt * 0.55 - ck * 0.18 * (1.0 - wt)
        for c, ru, r2, pb, wt, ck in zip(churn, ruts, ruts2, pebbles, wet, crack)
    ]
    rough = [
        _clamp(0.92 - wt * 0.50 + (f - 0.5) * 0.08 - pb * 0.04 + ck * 0.04 * (1.0 - wt), 0.22, 0.98)
        for wt, f, pb, ck in zip(wet, fine, pebbles, crack)
    ]
    return _bundle("ground_mud", w, h, r, g, b, hgt, 2.8, rough, ao_strength=1.5)


def _build_ground_dirt() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    dust = t.fbm((4, 4), 5, 1207)
    tracks = t.fbm((2, 22), 3, 1309)
    patches = t.fbm((6, 6), 3, 1409)
    grit = t.fbm((64, 64), 2, 1511)
    stones = _sstep_arr(t.fbm((36, 36), 2, 1607), 0.83, 0.94)
    twigs = _sstep_arr(t.fbm((56, 28), 2, 1709), 0.91, 0.97)
    base = [
        0.50 + (d - 0.5) * 0.30 + (tr - 0.5) * 0.18 + (p - 0.5) * 0.14 + (gr - 0.5) * 0.10 + st * 0.15 + tw * 0.08
        for d, tr, p, gr, st, tw in zip(dust, tracks, patches, grit, stones, twigs)
    ]
    r = [v * 1.06 for v in base]
    g = [v * 0.93 for v in base]
    b = [v * 0.77 for v in base]
    hgt = [
        0.30 + d * 0.35 + tr * 0.28 + gr * 0.18 + st * 0.42 + tw * 0.22 + p * 0.10
        for d, tr, gr, st, tw, p in zip(dust, tracks, grit, stones, twigs, patches)
    ]
    rough = [_clamp(0.92 + (gr - 0.5) * 0.08 - st * 0.06 + (p - 0.5) * 0.08, 0.6, 0.98) for gr, st, p in zip(grit, stones, patches)]
    return _bundle("ground_dirt", w, h, r, g, b, hgt, 2.6, rough)


def _build_plaster() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    stain = t.fbm((3, 3), 5, 1901)
    fine = t.fbm((18, 18), 3, 2003)
    streak = t.fbm((18, 3), 3, 2101)
    crack1 = [_sstep(0.022, 0.0, abs(v - 0.5)) for v in t.fbm((5, 5), 3, 2203)]
    crack2 = [_sstep(0.016, 0.0, abs(v - 0.5)) for v in t.fbm((9, 9), 2, 2309)]
    chips = _sstep_arr(t.fbm((4, 4), 3, 2411), 0.22, 0.10)
    soot = _sstep_arr(t.fbm((3, 3), 2, 2503), 0.58, 0.80)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for s, f, st, c1, c2, ch, so in zip(stain, fine, streak, crack1, crack2, chips, soot):
        ck = c1 if c1 > c2 else c2
        base = 0.72 + (s - 0.5) * 0.24 + (f - 0.5) * 0.14 + (st - 0.5) * 0.10
        base -= ck * 0.30
        if ch > 0.0:
            under = 0.40 + (f - 0.5) * 0.12 + (s - 0.5) * 0.08
            base = _mix(base, under, ch * 0.55)
        base *= 1.0 - so * 0.12
        r.append(base * 1.03)
        g.append(base * 0.96)
        b.append(base * 0.86)
        hgt.append(0.36 + f * 0.40 + s * 0.22 + st * 0.10 - ck * 0.95 - ch * 0.40 + so * 0.05)
        rough.append(_clamp(0.90 + (f - 0.5) * 0.10 + ch * 0.03 - so * 0.03, 0.65, 0.98))
    return _bundle("plaster", w, h, r, g, b, hgt, 2.4, rough, ao_strength=2.4)


def _build_brick() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    micro = t.fbm((24, 24), 3, 2609)
    stain = t.fbm((4, 4), 4, 2707)
    soot = _sstep_arr(t.fbm((3, 3), 2, 2803), 0.58, 0.80)
    eff = _sstep_arr(t.fbm((7, 7), 3, 2909), 0.62, 0.80)
    chip_noise = t.fbm((30, 30), 2, 3109)
    rows_n, cols_n = 10, 5
    mx, my = 0.050, 0.095
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        row_f = v * rows_n
        row_i = math.floor(row_f)
        fy = row_f - row_i
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            fu = u * cols_n + (0.5 if row_i % 2 == 0 else 0.0)
            col_i = math.floor(fu) % cols_n
            fx = fu - math.floor(fu)
            ex = min(fx, 1.0 - fx)
            ey = min(fy, 1.0 - fy)
            mi = micro[i]
            si = stain[i]
            so = soot[i]
            ef = eff[i]
            if ex < mx or ey < my:
                base = 0.55 + (mi - 0.5) * 0.16 + (si - 0.5) * 0.08 - so * 0.10 + ef * 0.06
                r.append(base * 0.98)
                g.append(base * 0.96)
                b.append(base * 0.90)
                hgt.append(0.24 + mi * 0.10 - so * 0.04)
                rough.append(_clamp(0.95 + (mi - 0.5) * 0.06, 0.82, 0.99))
            else:
                h1 = _hash_value(col_i, row_i, (cols_n, rows_n), 3001)
                h2 = _hash_value(col_i, row_i, (cols_n, rows_n), 3007)
                near_edge = 1.0 if (ex < mx * 2.6 or ey < my * 2.6) else 0.0
                chip = near_edge * _sstep(0.52, 0.72, chip_noise[i])
                tone = 0.82 + h1 * 0.28
                base = tone * (0.62 + (mi - 0.5) * 0.22 + (si - 0.5) * 0.12) - so * 0.10 + ef * 0.10 - chip * 0.10
                r.append(base * 1.07 * (0.96 + h2 * 0.10))
                g.append(base * 0.80 * (0.99 - h2 * 0.07))
                b.append(base * 0.67 * (1.0 - h2 * 0.05))
                hgt.append(0.58 + mi * 0.12 + (h1 - 0.5) * 0.06 - chip * 0.24)
                rough.append(_clamp(0.85 + (mi - 0.5) * 0.12 - ef * 0.08 + so * 0.05, 0.65, 0.98))
    return _bundle("brick", w, h, r, g, b, hgt, 3.4, rough, ao_strength=2.0)


def _build_concrete() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    mottle = t.fbm((4, 4), 5, 3301)
    grit = t.fbm((64, 64), 2, 3407)
    aggregate = _sstep_arr(t.fbm((40, 40), 2, 3503), 0.84, 0.94)
    pit = _sstep_arr(t.fbm((48, 48), 2, 3607), 0.86, 0.96)
    streak = t.fbm((14, 4), 3, 3701)
    crack = [_sstep(0.018, 0.0, abs(v - 0.52)) for v in t.fbm((6, 6), 3, 3803)]
    water = _sstep_arr(t.fbm((3, 3), 3, 3907), 0.55, 0.80)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            du = abs(u - math.floor(u * 2.0 + 0.5) / 2.0)
            dv = abs(v - math.floor(v * 2.0 + 0.5) / 2.0)
            seam = max(_sstep(0.014, 0.0, du), _sstep(0.014, 0.0, dv))
            mo = mottle[i]
            gr = grit[i]
            ag = aggregate[i]
            pi = pit[i]
            st = streak[i]
            ck = crack[i]
            wa = water[i]
            base = 0.66 + (mo - 0.5) * 0.26 + (gr - 0.5) * 0.12 + ag * 0.10 - pi * 0.14 - seam * 0.22 - ck * 0.24 - wa * 0.08
            base += (st - 0.5) * 0.08
            r.append(base * 1.00)
            g.append(base * 0.99)
            b.append(base * 0.95 + wa * 0.01)
            hgt.append(0.40 + mo * 0.35 + gr * 0.15 - pi * 0.50 - seam * 0.50 - ck * 0.50 + ag * 0.25)
            rough.append(_clamp(0.88 + (gr - 0.5) * 0.12 + pi * 0.06 - wa * 0.05, 0.68, 0.98))
    return _bundle("concrete", w, h, r, g, b, hgt, 2.6, rough, ao_strength=1.8)


def _build_wood() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    grain = t.fbm((3, 18), 4, 4001)
    fine = t.fbm((6, 64), 2, 4103)
    weather = t.fbm((4, 4), 3, 4303)
    crack = [_sstep(0.024, 0.0, abs(v - 0.5)) for v in t.fbm((4, 18), 2, 4501)]
    rows_n = 5
    knots = (
        (0.18, 0.11, 0.050, 0.020),
        (0.64, 0.53, 0.058, 0.024),
        (0.38, 0.87, 0.044, 0.017),
        (0.86, 0.30, 0.036, 0.014),
    )
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        plank_f = v * rows_n
        plank_i = math.floor(plank_f)
        ply = plank_f - plank_i
        seam = _sstep(0.040, 0.0, min(ply, 1.0 - ply))
        tone_off = (_hash_value(plank_i, 0, (rows_n, 1), 4311) - 0.5) * 0.16
        butt_u = 0.12 + _hash_value(plank_i, 1, (rows_n, 1), 4409) * 0.76
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            gval = grain[i] * 0.68 + fine[i] * 0.32
            du = abs(u - butt_u)
            du = min(du, 1.0 - du)
            butt = _sstep(0.006, 0.0, du)
            knot_m = 0.0
            for ku, kv, kr, kh in knots:
                dx = (u - ku) / kr
                dy = (v - kv) / kh
                d = math.sqrt(dx * dx + dy * dy)
                if d < 1.35:
                    m = _sstep(1.35, 0.55, d)
                    knob = m * (0.72 + 0.28 * math.cos(d * 18.0))
                    if knob > knot_m:
                        knot_m = knob
            ck = crack[i]
            base = 0.62 + (gval - 0.5) * 0.30 + tone_off + (weather[i] - 0.5) * 0.12 - seam * 0.34 - butt * 0.28 - ck * 0.12 - knot_m * 0.16
            r.append(base * 1.06)
            g.append(base * 0.86)
            b.append(base * 0.68)
            hgt.append(0.42 + gval * 0.32 + weather[i] * 0.10 - seam * 0.55 - butt * 0.45 - ck * 0.35 - knot_m * 0.18)
            rough.append(_clamp(0.84 + (fine[i] - 0.5) * 0.12 - knot_m * 0.05, 0.66, 0.98))
    # Iron nail heads at plank ends.
    for plank in range(rows_n):
        for nv in (0.24, 0.76):
            v = (plank + nv) / rows_n
            for nu in (0.055, 0.945):
                _add_stud(r, g, b, hgt, w, h, nu, v, 0.010, tone=-0.08, bright=0.14)
    return _bundle("wood", w, h, r, g, b, hgt, 2.2, rough, ao_strength=1.7)


def _build_roof() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    weather = t.fbm((5, 5), 4, 4701)
    fine = t.fbm((40, 40), 2, 4751)
    moss_field = _sstep_arr(t.fbm((4, 4), 3, 4801), 0.62, 0.82)
    lichen_field = _sstep_arr(t.fbm((7, 7), 3, 4851), 0.68, 0.84)
    rows_n, cols_n = 8, 6
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    metal: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        row_f = v * rows_n
        row_i = math.floor(row_f)
        fy = row_f - row_i
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            fu = u * cols_n + (0.5 if row_i % 2 == 0 else 0.0)
            col_i = math.floor(fu) % cols_n
            fx = fu - math.floor(fu)
            edge_x = _sstep(0.085, 0.0, min(fx, 1.0 - fx))
            edge_y = _sstep(0.115, 0.0, fy)
            lip = _sstep(0.78, 0.99, fy)
            h1 = _hash_value(col_i, row_i, (cols_n, rows_n), 4703)
            h2 = _hash_value(col_i, row_i, (cols_n, rows_n), 4709)
            tile_tone = (h1 - 0.5) * 0.22
            we = weather[i]
            fi = fine[i]
            body = 0.43 + tile_tone + (we - 0.5) * 0.18 + (fi - 0.5) * 0.10 - edge_x * 0.16 - edge_y * 0.22 + lip * 0.07
            rr = body * (1.00 + h2 * 0.06)
            gg = body * (0.93 - h2 * 0.03)
            bb = body * (0.85 - h2 * 0.04)
            ms = moss_field[i]
            if ms > 0.0:
                k = ms * 0.55
                rr = _mix(rr, 0.24 + fi * 0.12, k)
                gg = _mix(gg, 0.31 + fi * 0.12, k)
                bb = _mix(bb, 0.19 + fi * 0.08, k)
            lf = lichen_field[i] * 0.16
            rr += lf
            gg += lf * 1.06
            bb += lf * 0.74
            r.append(rr)
            g.append(gg)
            b.append(bb)
            hgt.append(0.44 + tile_tone * 0.45 + (fi - 0.5) * 0.10 - edge_x * 0.28 - edge_y * 0.42 + lip * 0.06 - ms * 0.08)
            rough.append(_clamp(0.78 + (we - 0.5) * 0.12 + ms * 0.10 + edge_y * 0.04, 0.58, 0.97))
            metal.append(_clip01(0.12 * (1.0 - ms) * (1.0 - edge_x * 0.5) + (we - 0.5) * 0.04))
    return _bundle("roof", w, h, r, g, b, hgt, 2.8, rough, ao_strength=2.0, metal=metal)


def _build_metal() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    brushed = t.fbm((4, 36), 3, 5001)
    brushed2 = t.fbm((12, 8), 2, 5101)
    rust_field = t.fbm((5, 5), 5, 5201)
    rust_detail = t.fbm((24, 24), 2, 5303)
    scratch = _sstep_arr(t.fbm((64, 16), 2, 5407), 0.95, 1.0)
    stain = t.fbm((4, 4), 3, 5503)
    pitted = _sstep_arr(t.fbm((48, 48), 2, 5601), 0.88, 0.97)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    metal: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            du = abs(u - math.floor(u * 2.0 + 0.5) / 2.0)
            dv = abs(v - math.floor(v * 2.0 + 0.5) / 2.0)
            seam = max(_sstep(0.012, 0.0, du), _sstep(0.012, 0.0, dv))
            rb = _sstep(0.56, 0.78, rust_field[i])
            rust = _clamp(rb * (0.78 + rust_detail[i] * 0.44), 0.0, 1.0)
            br = brushed[i]
            br2 = brushed2[i]
            sc = scratch[i]
            st = stain[i]
            pi = pitted[i]
            base = 0.50 + (br - 0.5) * 0.18 + (br2 - 0.5) * 0.10 + (st - 0.5) * 0.12 - seam * 0.26 + sc * 0.14 - pi * 0.12
            r.append(base * (1.0 + rust * 0.36))
            g.append(base * (1.0 + rust * 0.04))
            b.append(base * (1.0 - rust * 0.32))
            hgt.append(0.40 + br * 0.15 + br2 * 0.10 + rust * 0.32 + sc * 0.08 - seam * 0.40 - pi * 0.20)
            rough.append(_clamp(0.48 + rust * 0.38 + (br - 0.5) * 0.10 + st * 0.08 + pi * 0.08 - sc * 0.08, 0.28, 0.96))
            metal.append(_clamp(0.78 * (1.0 - rust * 0.78) + sc * 0.10, 0.0, 1.0))
    # Raised panel rivets along seams and corners.
    rivet_uv = (
        (0.03, 0.03), (0.47, 0.03), (0.53, 0.03), (0.97, 0.03),
        (0.03, 0.47), (0.97, 0.47), (0.03, 0.53), (0.97, 0.53),
        (0.47, 0.47), (0.53, 0.47), (0.47, 0.53), (0.53, 0.53),
        (0.03, 0.97), (0.47, 0.97), (0.53, 0.97), (0.97, 0.97),
    )
    for ru, rv in rivet_uv:
        _add_stud(r, g, b, hgt, w, h, ru, rv, 0.014, tone=0.02, bright=0.16)
    return _bundle("metal", w, h, r, g, b, hgt, 1.8, rough, ao_strength=1.6, metal=metal)


def _build_rock() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    base_n = t.fbm((4, 4), 5, 6001)
    ridged_raw = t.fbm((6, 6), 4, 6101)
    ridge = [1.0 - abs(2.0 * v - 1.0) for v in ridged_raw]
    crack = [_sstep(0.035, 0.0, abs(v - 0.48)) for v in t.fbm((5, 5), 3, 6203)]
    grain = t.fbm((48, 48), 2, 6307)
    lichen_field = t.fbm((7, 7), 3, 6401)
    warp = t.fbm((3, 3), 3, 6501)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            phase = v * 6.0 + (warp[i] - 0.5) * 0.9 + 0.25 * math.sin(u * math.tau * 2.0)
            band = 0.5 + 0.5 * math.sin(phase * math.tau)
            bn = base_n[i]
            rg = ridge[i]
            ck = crack[i]
            gr = grain[i]
            lf = _sstep(0.66, 0.82, lichen_field[i])
            base = 0.46 + (bn - 0.5) * 0.18 + (rg - 0.5) * 0.16 + (band - 0.5) * 0.12 + (gr - 0.5) * 0.08 - ck * 0.24
            rr = base * 1.04 + band * 0.02
            gg = base * 0.99
            bb = base * 0.92
            if lf > 0.0:
                k = lf * 0.35
                rr = _mix(rr, 0.47, k)
                gg = _mix(gg, 0.51, k)
                bb = _mix(bb, 0.40, k)
            r.append(rr)
            g.append(gg)
            b.append(bb)
            hgt.append(0.30 + bn * 0.25 + rg * 0.42 + band * 0.10 - ck * 0.45 + gr * 0.08)
            rough.append(_clamp(0.90 + (gr - 0.5) * 0.10 + lf * 0.05, 0.7, 0.99))
    return _bundle("rock", w, h, r, g, b, hgt, 3.0, rough, ao_strength=2.0)


def _build_foliage() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    clump = t.fbm((6, 6), 4, 6501)
    leaves = t.fbm((24, 24), 2, 6601)
    gaps = _sstep_arr(t.fbm((10, 10), 3, 6801), 0.34, 0.20)
    highlight = _sstep_arr(t.fbm((14, 14), 3, 6901), 0.62, 0.80)
    dry = _sstep_arr(t.fbm((5, 5), 2, 7001), 0.68, 0.84)
    base = [
        0.47 + (c - 0.5) * 0.30 + (lv - 0.5) * 0.24 - gp * 0.20 + hl * 0.10
        for c, lv, gp, hl in zip(clump, leaves, gaps, highlight)
    ]
    r = [v * (0.90 + d * 0.18) for v, d in zip(base, dry)]
    g = [v * 1.02 for v in base]
    b = [v * (0.76 - d * 0.06) for v, d in zip(base, dry)]
    hgt = [0.38 + c * 0.32 + lv * 0.38 - gp * 0.55 + hl * 0.08 for c, lv, gp, hl in zip(clump, leaves, gaps, highlight)]
    rough = [_clamp(0.88 + (lv - 0.5) * 0.12 + gp * 0.06, 0.68, 0.98) for lv, gp in zip(leaves, gaps)]
    return _bundle("foliage", w, h, r, g, b, hgt, 2.8, rough, ao_strength=2.0)


def _build_fabric() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    warp = t.fbm((32, 4), 2, 7101)
    weft = t.fbm((4, 32), 2, 7201)
    stain = t.fbm((4, 4), 4, 7301)
    fold = t.fbm((3, 6), 3, 7401)
    grit = t.fbm((64, 64), 2, 7501)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            weave_u = 0.5 + 0.5 * math.sin(u * math.tau * 32.0 + (warp[i] - 0.5) * 2.2)
            weave_v = 0.5 + 0.5 * math.sin(v * math.tau * 32.0 + (weft[i] - 0.5) * 2.2)
            weave = 0.5 * (weave_u + weave_v)
            base = 0.56 + (weave - 0.5) * 0.16 + (stain[i] - 0.5) * 0.18 + (fold[i] - 0.5) * 0.16 + (grit[i] - 0.5) * 0.10
            r.append(base * 1.02)
            g.append(base * 0.98)
            b.append(base * 0.88)
            hgt.append(weave * 0.55 + fold[i] * 0.18 + grit[i] * 0.08 + stain[i] * 0.10)
            rough.append(_clamp(0.88 + (grit[i] - 0.5) * 0.10, 0.7, 0.98))
    return _bundle("fabric", w, h, r, g, b, hgt, 1.8, rough, ao_strength=1.4)


def _build_water() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    ripple = t.fbm((5, 5), 3, 7601)
    ripple2 = t.fbm((9, 9), 2, 7701)
    currents = t.fbm((3, 6), 3, 7801)
    foam = _sstep_arr(t.fbm((32, 32), 2, 7901), 0.88, 0.96)
    scum = _sstep_arr(t.fbm((6, 6), 2, 8001), 0.64, 0.80)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            w1 = math.sin((u * 4.0 + v * 2.0) * math.tau) * 0.16
            w2 = math.sin((u * -2.0 + v * 6.0) * math.tau) * 0.10
            w3 = math.sin((u * 6.0 - v * 4.0) * math.tau) * 0.05
            base = 0.36 + (ripple[i] - 0.5) * 0.26 + (ripple2[i] - 0.5) * 0.10 + (currents[i] - 0.5) * 0.14
            rr = base * 0.88 + scum[i] * 0.10 + foam[i] * 0.22
            gg = base * 0.98 + scum[i] * 0.08 + foam[i] * 0.22
            bb = base * 1.00 + scum[i] * 0.02 + foam[i] * 0.20
            r.append(rr)
            g.append(gg)
            b.append(bb)
            hgt.append(0.40 + ripple[i] * 0.40 + ripple2[i] * 0.12 + w1 + w2 + w3 + foam[i] * 0.10 + currents[i] * 0.10)
            rough.append(_clamp(0.12 + currents[i] * 0.10 + ripple[i] * 0.08 + scum[i] * 0.10 - foam[i] * 0.04, 0.06, 0.34))
    return _bundle("water", w, h, r, g, b, hgt, 2.8, rough)


def _render_sky() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w, h = 1024, 512
    t = _Tex(w, h)
    cloud = t.fbm((4, 7), 5, 5003)
    detail = t.fbm((9, 14), 4, 5101)
    wisps = t.fbm((18, 32), 3, 5203)
    ground_field = t.fbm((4, 10), 3, 5303)
    rows: List[List[int]] = []
    sun_u, sun_v = 0.67, 0.447
    for y in range(h):
        v = (y + 0.5) / h
        z = _sstep(0.52, 0.0, v)
        sky_r = _mix(0.68, 0.30, z)
        sky_g = _mix(0.66, 0.36, z)
        sky_b = _mix(0.61, 0.44, z)
        below = _sstep(0.52, 0.92, v)
        haze = _sstep(0.62, 0.50, v) * _sstep(0.42, 0.50, v)
        row: List[int] = []
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            cl = cloud[i]
            de = detail[i]
            wi = wisps[i]
            if v <= 0.62:
                cloud_val = cl * 0.70 + de * 0.30
                cover = _sstep(0.34, 0.68, cloud_val)
                shade_base = _sstep(0.15, 0.88, cl * 0.55 + de * 0.45)
                shade = _mix(0.34, 0.80, shade_base) - (1.0 - wi) * 0.06
                du = abs(u - sun_u)
                if du > 0.5:
                    du = 1.0 - du
                dv = (v - sun_v) * 0.62
                dist = math.sqrt(du * du * 2.4 + dv * dv)
                glow = math.exp(-dist * 9.0) * 0.42 + math.exp(-dist * 3.1) * 0.20
                shade += glow * 0.28
                r = sky_r + (shade * 1.01 - sky_r) * cover * 0.78
                g = sky_g + (shade * 0.98 - sky_g) * cover * 0.78
                b = sky_b + (shade * 0.94 - sky_b) * cover * 0.78
                # Warm diffused sun glow leaking through thinner cloud.
                r += glow * 0.66 * (1.0 - cover * 0.25)
                g += glow * 0.56 * (1.0 - cover * 0.25)
                b += glow * 0.36 * (1.0 - cover * 0.25)
                # Muted horizon haze band.
                r = _mix(r, 0.66, haze * 0.34)
                g = _mix(g, 0.63, haze * 0.34)
                b = _mix(b, 0.56, haze * 0.34)
                if v > 0.52:
                    gf = ground_field[i]
                    gr = 0.34 + (gf - 0.5) * 0.14 - below * 0.10
                    gg = 0.33 + (gf - 0.5) * 0.12 - below * 0.09
                    gb = 0.28 + (gf - 0.5) * 0.10 - below * 0.07
                    dr = _sstep(0.52, 0.68, v)
                    r = _mix(r, gr, dr)
                    g = _mix(g, gg, dr)
                    b = _mix(b, gb, dr)
            else:
                gf = ground_field[i]
                r = 0.28 + (gf - 0.5) * 0.12 - (v - 0.62) * 0.16
                g = 0.27 + (gf - 0.5) * 0.10 - (v - 0.62) * 0.14
                b = 0.23 + (gf - 0.5) * 0.08 - (v - 0.62) * 0.11
            row.extend((_to_byte(r), _to_byte(g), _to_byte(b)))
        rows.append(row)
    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out["sky_overcast"] = (w, h, rows)
    return out


def _render_smoke() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 128
    t = _Tex(w, h)
    n1 = t.fbm((4, 4), 4, 6007)
    n2 = t.fbm((9, 9), 3, 6101)
    n3 = t.fbm((16, 16), 3, 6203)
    rows: List[List[int]] = []
    for y in range(h):
        v = (y + 0.5) / h
        dy = (v - 0.5) * 2.0
        row: List[int] = []
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            dx = (u - 0.5) * 2.0
            rad = math.sqrt(dx * dx + dy * dy)
            a = n1[i]
            b = n2[i]
            c = n3[i]
            arg = 1.02 - rad * (0.84 + 0.18 * (a - 0.5)) + (a - 0.5) * 0.55 + (b - 0.5) * 0.28
            alpha = _sstep(0.35, 0.98, arg)
            alpha *= _sstep(1.16, 0.70, rad)
            alpha *= 0.88 + 0.12 * _sstep(0.2, 0.8, c)
            alpha = min(alpha, 0.93)
            shade = 0.56 + (a - 0.5) * 0.38 + (b - 0.5) * 0.16 + (0.5 - v) * 0.10 - rad * 0.08
            shade = _clamp(shade, 0.22, 0.93)
            row.extend((_to_byte(shade * 0.98), _to_byte(shade * 0.97), _to_byte(shade * 0.93), _to_byte(alpha)))
        rows.append(row)
    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out["smoke_puff"] = (w, h, rows)
    return out


TEXTURE_BUILDERS: "OrderedDict[str, Callable[[], OrderedDict[str, Tuple[int, int, List[List[int]]]]]]" = OrderedDict(
    [
        ("ground_grass", _build_ground_grass),
        ("ground_mud", _build_ground_mud),
        ("ground_dirt", _build_ground_dirt),
        ("plaster", _build_plaster),
        ("brick", _build_brick),
        ("concrete", _build_concrete),
        ("wood", _build_wood),
        ("roof", _build_roof),
        ("metal", _build_metal),
        ("rock", _build_rock),
        ("foliage", _build_foliage),
        ("fabric", _build_fabric),
        ("water", _build_water),
    ]
)

AO_TEXTURES = {"ground_grass", "ground_mud", "plaster", "brick", "concrete", "wood", "roof", "metal", "rock", "foliage", "fabric"}
METAL_TEXTURES = {"roof", "metal"}


def texture_names() -> List[str]:
    """Return output file stems in deterministic generation order."""
    names: List[str] = []
    for base in TEXTURE_BUILDERS:
        names.extend((base, base + "_n", base + "_r"))
        if base in AO_TEXTURES:
            names.append(base + "_ao")
        if base in METAL_TEXTURES:
            names.append(base + "_m")
    names.extend(("sky_overcast", "smoke_puff"))
    return names


@functools.lru_cache(maxsize=None)
def render_assets() -> Dict[str, Tuple[int, int, int, List[List[int]]]]:
    """Render all textures once and return stem -> (width, height, color_type, rows)."""
    out: "OrderedDict[str, Tuple[int, int, int, List[List[int]]]]" = OrderedDict()
    for builder in TEXTURE_BUILDERS.values():
        for stem, (width, height, rows) in builder().items():
            out[stem] = (width, height, 2, rows)
    for stem, (width, height, rows) in _render_sky().items():
        out[stem] = (width, height, 2, rows)
    for stem, (width, height, rows) in _render_smoke().items():
        out[stem] = (width, height, 6, rows)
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
