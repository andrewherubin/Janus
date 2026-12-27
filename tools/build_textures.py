"""Generate the Janus procedural texture set (PNG) deterministically.

All textures are synthesized from tileable value-noise fields using only the
Python standard library so the set can be regenerated and verified without
external art tooling or binary dependencies.

Conventions:
- ``<name>.png``: sRGB albedo with muted, weathered grounded palettes.
- ``<name>_n.png``: tangent-space normal map derived from the height field.
- ``<name>_r.png``: grayscale roughness map (R=G=B), wet/glossy areas darker.
- ``<name>_ao.png``: grayscale ambient-occlusion/cavity map (12 materials).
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
        ym2 = ((y - 2) % h) * w
        yp2 = ((y + 2) % h) * w
        base = y * w
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            xm2 = (x - 2) % w
            xp2 = (x + 2) % w
            i = base + x
            hv = height[i]
            avg = (
                height[base + xm] + height[base + xp]
                + height[ym + x] + height[yp + x]
                + height[ym + xm] + height[ym + xp]
                + height[yp + xm] + height[yp + xp]
            ) * 0.125
            avg_far = (
                height[base + xm2] + height[base + xp2]
                + height[ym2 + x] + height[yp2 + x]
                + height[ym2 + xm2] + height[ym2 + xp2]
                + height[yp2 + xm2] + height[yp2 + xp2]
            ) * 0.125
            cavity = (avg - hv) * strength * 5.8 + (avg_far - hv) * strength * 2.2
            ao = 1.0 - cavity
            if cavity < 0.0:
                ao += cavity * 0.12
            out[i] = _clamp(ao, 0.26, 1.0)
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


def _tint_blob(
    r: List[float],
    g: List[float],
    b: List[float],
    w: int,
    h: int,
    u: float,
    v: float,
    radius: float,
    tr: float,
    tg: float,
    tb: float,
    strength: float,
) -> None:
    cx = int(round(u * w))
    cy = int(round(v * h))
    rad_px = max(1, int(math.ceil(radius * w)))
    for dy in range(-rad_px, rad_px + 1):
        yy = (cy + dy) % h
        for dx in range(-rad_px, rad_px + 1):
            d = math.sqrt(dx * dx + dy * dy) / max(1.0, radius * w)
            if d >= 1.0:
                continue
            t = 1.0 - d
            m = strength * t * t * (3.0 - 2.0 * t)
            xx = (cx + dx) % w
            i = yy * w + xx
            r[i] = _clip01(_mix(r[i], tr, m))
            g[i] = _clip01(_mix(g[i], tg, m))
            b[i] = _clip01(_mix(b[i], tb, m))


def _build_ground_grass() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    patches = t.fbm((5, 5), 5, 101)
    clumps = t.fbm((14, 14), 4, 211)
    blades = t.fbm((84, 24), 2, 307, gain=0.55)
    blades2 = t.fbm((24, 84), 2, 313, gain=0.55)
    fine = t.fbm((64, 64), 2, 409)
    dry = _sstep_arr(t.fbm((4, 4), 3, 401), 0.52, 0.78)
    bare = _sstep_arr(t.fbm((7, 7), 4, 503), 0.37, 0.21)
    damp = _sstep_arr(t.fbm((3, 3), 3, 601), 0.56, 0.78)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for p, c, bl, b2, f, d, ba, wt in zip(patches, clumps, blades, blades2, fine, dry, bare, damp):
        tone = 0.45 + (p - 0.5) * 0.22 + (c - 0.5) * 0.20 + (f - 0.5) * 0.08
        blade = ((bl * 0.6 + b2 * 0.4) - 0.5) * 0.14
        rr = tone * (0.84 + (p - 0.5) * 0.16 + (c - 0.5) * 0.10) + blade * 0.85
        gg = tone * (1.00 + (p - 0.5) * 0.10 + (c - 0.5) * 0.08) + blade
        bb = tone * (0.68 + (p - 0.5) * 0.12) + blade * 0.55
        if d > 0.0:
            dr = 0.52 + (c - 0.5) * 0.12 + (f - 0.5) * 0.08
            dg = 0.47 + (c - 0.5) * 0.10 + (f - 0.5) * 0.07
            db = 0.32 + (c - 0.5) * 0.07 + (f - 0.5) * 0.05
            k = d * 0.55
            rr = _mix(rr, dr, k)
            gg = _mix(gg, dg, k)
            bb = _mix(bb, db, k)
        if ba > 0.0:
            sr = 0.33 + (f - 0.5) * 0.10 + (c - 0.5) * 0.08
            sg = 0.26 + (f - 0.5) * 0.08 + (c - 0.5) * 0.06
            sb = 0.19 + (f - 0.5) * 0.06 + (c - 0.5) * 0.04
            k = ba * 0.82
            rr = _mix(rr, sr, k)
            gg = _mix(gg, sg, k)
            bb = _mix(bb, sb, k)
        rr *= 1.0 - wt * 0.16
        gg *= 1.0 - wt * 0.12
        bb *= 1.0 - wt * 0.10
        speck = (f - 0.5) * 0.05
        r.append(_clip01(rr + speck))
        g.append(_clip01(gg + speck))
        b.append(_clip01(bb + speck))
        hgt.append(0.30 + c * 0.34 + (bl * 0.5 + b2 * 0.5) * 0.36 + p * 0.12 - ba * 0.26 - wt * 0.08 + (f - 0.5) * 0.08)
        rough.append(_clamp(0.88 + (f - 0.5) * 0.10 + d * 0.05 - wt * 0.15 - ba * 0.02, 0.62, 0.98))
    return _bundle("ground_grass", w, h, r, g, b, hgt, 5.0, rough, ao_strength=2.2)


def _build_ground_mud() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    churn = t.fbm((5, 5), 5, 503)
    ruts = t.fbm((2, 26), 3, 601)
    ruts2 = t.fbm((26, 2), 2, 655)
    wet = _sstep_arr(t.fbm((4, 4), 4, 709), 0.44, 0.66)
    puddle = _sstep_arr(t.fbm((3, 3), 3, 711), 0.54, 0.70)
    crack_field = t.fbm((9, 9), 3, 811)
    crack_patch = t.fbm((4, 4), 3, 815)
    dry_crust = _sstep_arr(t.fbm((7, 7), 3, 821), 0.52, 0.72)
    pebbles = _sstep_arr(t.fbm((44, 44), 2, 907), 0.83, 0.95)
    fine = t.fbm((56, 56), 2, 1009)
    clay = t.fbm((8, 8), 3, 1013)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for k_i in range(len(churn)):
        ch = churn[k_i]
        ru = ruts[k_i]
        r2 = ruts2[k_i]
        wt = wet[k_i]
        pd = puddle[k_i]
        ckf = crack_field[k_i]
        dc = dry_crust[k_i]
        pb = pebbles[k_i]
        f = fine[k_i]
        cl = clay[k_i]
        ck = _sstep(0.015, 0.0, abs(ckf + (f - 0.5) * 0.05 - 0.5)) * _sstep(0.44, 0.66, crack_patch[k_i]) * dc
        depth = _clamp(ch * 0.55 + ru * 0.30 + r2 * 0.15, 0.0, 1.0)
        rr = _mix(0.44, 0.27, depth)
        gg = _mix(0.38, 0.23, depth)
        bb = _mix(0.31, 0.19, depth)
        if dc > 0.0:
            k = dc * 0.62 * (1.0 - wt * 0.75)
            rr = _mix(rr, 0.49 + (f - 0.5) * 0.10, k)
            gg = _mix(gg, 0.41 + (f - 0.5) * 0.08, k)
            bb = _mix(bb, 0.30 + (f - 0.5) * 0.06, k)
        if cl > 0.58:
            k = _sstep(0.58, 0.78, cl) * 0.25
            rr = _mix(rr, 0.34, k)
            gg = _mix(gg, 0.32, k)
            bb = _mix(bb, 0.27, k)
        if wt > 0.0:
            rr = _mix(rr, 0.16, wt * 0.58)
            gg = _mix(gg, 0.14, wt * 0.58)
            bb = _mix(bb, 0.11, wt * 0.58)
        if pd > 0.0:
            k = pd * 0.55
            rr = _mix(rr, 0.095, k)
            gg = _mix(gg, 0.095, k)
            bb = _mix(bb, 0.085, k)
        if ck > 0.0:
            k = ck * 0.55 * (1.0 - wt * 0.85)
            rr *= 1.0 - k * 0.48
            gg *= 1.0 - k * 0.48
            bb *= 1.0 - k * 0.42
        if pb > 0.0:
            k = pb * 0.80
            rr = _mix(rr, 0.43, k)
            gg = _mix(gg, 0.40, k)
            bb = _mix(bb, 0.34, k)
        micro = (f - 0.5) * 0.05
        r.append(_clip01(rr + micro))
        g.append(_clip01(gg + micro))
        b.append(_clip01(bb + micro))
        hgt.append(
            0.38 + ch * 0.30 + ru * 0.24 + r2 * 0.08 + pb * 0.30 + dc * 0.08
            - wt * 0.24 - pd * 0.30 - ck * 0.20 * (1.0 - wt) + (f - 0.5) * 0.06
        )
        rough.append(
            _clamp(
                0.90 - wt * 0.34 - pd * 0.36 + dc * 0.05 - pb * 0.06 + ck * 0.04 + (f - 0.5) * 0.08,
                0.10,
                0.98,
            )
        )
    return _bundle("ground_mud", w, h, r, g, b, hgt, 5.0, rough, ao_strength=1.8)


def _build_ground_dirt() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    dust = t.fbm((5, 5), 5, 1207)
    tracks = t.fbm((2, 24), 3, 1309)
    patches = t.fbm((7, 7), 3, 1409)
    grit = t.fbm((64, 64), 2, 1511)
    stones = _sstep_arr(t.fbm((40, 40), 2, 1607), 0.80, 0.93)
    twigs = _sstep_arr(t.fbm((64, 24), 2, 1709), 0.92, 0.97)
    crack_field = t.fbm((11, 11), 3, 1711)
    crack_patch = t.fbm((4, 4), 3, 1713)
    dry = _sstep_arr(t.fbm((4, 4), 3, 1717), 0.52, 0.76)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for k_i in range(len(dust)):
        d = dust[k_i]
        tr = tracks[k_i]
        p = patches[k_i]
        gr = grit[k_i]
        st = stones[k_i]
        tw = twigs[k_i]
        cf = crack_field[k_i]
        dy = dry[k_i]
        ck = _sstep(0.015, 0.0, abs(cf + (gr - 0.5) * 0.06 - 0.5)) * _sstep(0.44, 0.66, crack_patch[k_i]) * dy
        tone = 0.45 + (d - 0.5) * 0.24 + (tr - 0.5) * 0.16 + (p - 0.5) * 0.14 + (gr - 0.5) * 0.10
        rr = _mix(tone * 0.90, 0.52, dy * 0.35)
        gg = _mix(tone * 0.84, 0.46, dy * 0.35)
        bb = _mix(tone * 0.68, 0.34, dy * 0.35)
        if st > 0.0:
            k = st * 0.80
            rr = _mix(rr, 0.48, k)
            gg = _mix(gg, 0.45, k)
            bb = _mix(bb, 0.39, k)
        if tw > 0.0:
            k = tw * 0.80
            rr = _mix(rr, 0.22, k)
            gg = _mix(gg, 0.17, k)
            bb = _mix(bb, 0.11, k)
        if ck > 0.0:
            dim = 1.0 - ck * 0.34
            rr *= dim
            gg *= dim
            bb *= dim
        if tr > 0.62:
            k = _sstep(0.62, 0.82, tr) * 0.14
            rr *= 1.0 - k
            gg *= 1.0 - k
            bb *= 1.0 - k
        r.append(_clip01(rr))
        g.append(_clip01(gg))
        b.append(_clip01(bb))
        hgt.append(
            0.30 + d * 0.34 + tr * 0.24 + gr * 0.20 + st * 0.38 + tw * 0.18 + p * 0.10
            - ck * 0.20 + (dy - 0.5) * 0.08
        )
        rough.append(
            _clamp(
                0.92 + (gr - 0.5) * 0.10 - st * 0.06 + (p - 0.5) * 0.08
                - dy * 0.05 + ck * 0.03 - _sstep(0.58, 0.80, tr) * 0.08,
                0.68,
                0.98,
            )
        )
    return _bundle("ground_dirt", w, h, r, g, b, hgt, 4.8, rough, ao_strength=1.6)


def _build_plaster() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    stain = t.fbm((3, 3), 5, 1901)
    damp = _sstep_arr(t.fbm((4, 4), 4, 1913), 0.50, 0.74)
    fine = t.fbm((48, 48), 3, 2003)
    trowel = t.fbm((10, 10), 3, 2007)
    streak = t.fbm((16, 3), 3, 2101)
    crack1 = t.fbm((6, 6), 3, 2203)
    crack2 = t.fbm((12, 12), 2, 2309)
    crack_patch = t.fbm((4, 4), 3, 2251)
    chips = _sstep_arr(t.fbm((5, 5), 3, 2411), 0.30, 0.17)
    soot = _sstep_arr(t.fbm((3, 3), 3, 2503), 0.62, 0.82)
    efflor = _sstep_arr(t.fbm((9, 9), 3, 2551), 0.68, 0.84)
    chip_edge = t.fbm((32, 32), 2, 2561)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    rows_n, cols_n = 12, 6
    for y in range(h):
        v = (y + 0.5) / h
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            s = stain[i]
            f = fine[i]
            tr = trowel[i]
            st = streak[i]
            ck1 = _sstep(0.013, 0.0, abs(crack1[i] + (f - 0.5) * 0.05 - 0.5))
            ck2 = _sstep(0.008, 0.0, abs(crack2[i] + (tr - 0.5) * 0.04 - 0.5)) * 0.65
            ck = (ck1 if ck1 > ck2 else ck2) * _sstep(0.44, 0.66, crack_patch[i])
            ch_raw = chips[i] + (chip_edge[i] - 0.5) * 0.10
            ch = _sstep(0.22, 0.42, ch_raw)
            so = soot[i]
            ef = efflor[i]
            da = damp[i]
            base = 0.60 + (s - 0.5) * 0.22 + (tr - 0.5) * 0.10 + (f - 0.5) * 0.10 + (st - 0.5) * 0.08
            rr = base * 1.02
            gg = base * 0.98
            bb = base * 0.89
            if da > 0.0:
                k = da * 0.34
                rr = _mix(rr, 0.41, k)
                gg = _mix(gg, 0.42, k)
                bb = _mix(bb, 0.38, k)
            if ef > 0.0:
                k = ef * 0.18
                rr = _mix(rr, rr + 0.10, k)
                gg = _mix(gg, gg + 0.10, k)
                bb = _mix(bb, bb + 0.09, k)
            if so > 0.0:
                dim = 1.0 - so * 0.22
                rr *= dim
                gg *= dim
                bb *= dim
            if ch > 0.0:
                row_i = math.floor(v * rows_n)
                fu = u * cols_n + (0.5 if row_i % 2 == 0 else 0.0)
                col_i = math.floor(fu) % cols_n
                fx = fu - math.floor(fu)
                fy = (v * rows_n) - row_i
                h1 = _hash_value(col_i, row_i, (cols_n, rows_n), 2601)
                mortar_line = 1.0 if (min(fx, 1.0 - fx) < 0.09 or min(fy, 1.0 - fy) < 0.14) else 0.0
                if mortar_line > 0.0:
                    ur, ug, ub = 0.43 + (f - 0.5) * 0.10, 0.40 + (f - 0.5) * 0.08, 0.34 + (f - 0.5) * 0.06
                else:
                    ur = (0.36 + h1 * 0.10) * (0.94 + (f - 0.5) * 0.14)
                    ug = (0.24 + h1 * 0.07) * (0.94 + (f - 0.5) * 0.14)
                    ub = (0.18 + h1 * 0.05) * (0.94 + (f - 0.5) * 0.14)
                k = ch * 0.92
                rr = _mix(rr, ur, k)
                gg = _mix(gg, ug, k)
                bb = _mix(bb, ub, k)
            if ck > 0.0:
                dim = 1.0 - ck * 0.42
                rr *= dim
                gg *= dim
                bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            hgt.append(
                0.42 + tr * 0.28 + s * 0.18 + f * 0.10 + st * 0.06
                - ck * 0.62 - ch * (0.66 + f * 0.20) - so * 0.05 + ef * 0.03
            )
            rough.append(
                _clamp(
                    0.89 + (f - 0.5) * 0.10 - da * 0.18 - ch * 0.04 - so * 0.04 + ck * 0.04 - ef * 0.03,
                    0.56,
                    0.98,
                )
            )
    return _bundle("plaster", w, h, r, g, b, hgt, 4.4, rough, ao_strength=2.4)


def _build_brick() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    micro = t.fbm((48, 48), 3, 2609)
    stain = t.fbm((4, 4), 4, 2707)
    soot = _sstep_arr(t.fbm((3, 3), 3, 2803), 0.56, 0.80)
    eff = _sstep_arr(t.fbm((7, 7), 3, 2909), 0.68, 0.86)
    damp = _sstep_arr(t.fbm((5, 5), 3, 2951), 0.54, 0.78)
    chip_noise = t.fbm((28, 28), 3, 3109)
    mortar_noise = t.fbm((40, 40), 2, 3113)
    moss = _sstep_arr(t.fbm((8, 8), 3, 3121), 0.68, 0.86)
    edge_noise = t.fbm((48, 48), 2, 3137)
    rows_n, cols_n = 10, 5
    mx, my = 0.042, 0.078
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
            jitter = (edge_noise[i] - 0.5) * 0.042
            ex = min(fx, 1.0 - fx) + jitter
            ey = min(fy, 1.0 - fy) + jitter * 0.55
            mo = micro[i]
            si = stain[i]
            so = soot[i]
            ef = eff[i]
            da = damp[i]
            ms = moss[i]
            if ex < mx or ey < my:
                base = 0.42 + (mo - 0.5) * 0.14 + (mortar_noise[i] - 0.5) * 0.10 + (si - 0.5) * 0.08
                base *= 1.0 - so * 0.22
                rr = base * 1.00
                gg = base * 0.96
                bb = base * 0.88
                if ms > 0.0:
                    k = ms * 0.56
                    rr = _mix(rr, 0.25, k)
                    gg = _mix(gg, 0.30, k)
                    bb = _mix(bb, 0.21, k)
                if da > 0.0:
                    k = da * 0.28
                    rr = _mix(rr, 0.31, k)
                    gg = _mix(gg, 0.31, k)
                    bb = _mix(bb, 0.28, k)
                r.append(_clip01(rr))
                g.append(_clip01(gg))
                b.append(_clip01(bb))
                hgt.append(0.26 + mo * 0.08 + mortar_noise[i] * 0.06 - ms * 0.04 + si * 0.03)
                rough.append(_clamp(0.93 + (mo - 0.5) * 0.06 + ms * 0.03 - da * 0.12, 0.78, 0.99))
            else:
                h1 = _hash_value(col_i, row_i, (cols_n, rows_n), 3001)
                h2 = _hash_value(col_i, row_i, (cols_n, rows_n), 3007)
                near_edge = 1.0 if (ex < mx * 2.7 or ey < my * 2.7) else 0.0
                chip = near_edge * _sstep(0.50, 0.72, chip_noise[i])
                if h2 < 0.18:
                    br, bg, bb0 = 0.24, 0.21, 0.18
                elif h2 < 0.40:
                    br, bg, bb0 = 0.34, 0.31, 0.27
                elif h2 < 0.78:
                    br, bg, bb0 = 0.40, 0.27, 0.21
                else:
                    br, bg, bb0 = 0.43, 0.37, 0.30
                tone = 0.86 + h1 * 0.26
                mod = 1.0 + (mo - 0.5) * 0.26 + (si - 0.5) * 0.14
                rr = br * tone * mod * 1.02
                gg = bg * tone * mod * 0.99
                bb = bb0 * tone * mod * 0.96
                if chip > 0.0:
                    k = chip * 0.62
                    rr = _mix(rr, 0.47, k)
                    gg = _mix(gg, 0.35, k)
                    bb = _mix(bb, 0.28, k)
                if so > 0.0:
                    dim = 1.0 - so * 0.30
                    rr *= dim
                    gg *= dim
                    bb *= dim
                if ef > 0.0:
                    k = ef * 0.14
                    rr = _mix(rr, rr + 0.11, k)
                    gg = _mix(gg, gg + 0.11, k)
                    bb = _mix(bb, bb + 0.10, k)
                if da > 0.0:
                    k = da * 0.26
                    rr = _mix(rr, 0.29, k)
                    gg = _mix(gg, 0.29, k)
                    bb = _mix(bb, 0.27, k)
                if ms > 0.0 and near_edge > 0.0:
                    k = ms * 0.38
                    rr = _mix(rr, 0.26, k)
                    gg = _mix(gg, 0.30, k)
                    bb = _mix(bb, 0.21, k)
                r.append(_clip01(rr))
                g.append(_clip01(gg))
                b.append(_clip01(bb))
                hgt.append(
                    0.58 + mo * 0.12 + (h1 - 0.5) * 0.06 - chip * 0.30
                    + (mortar_noise[i] - 0.5) * 0.05 + so * 0.01
                )
                rough.append(
                    _clamp(
                        0.86 + (mo - 0.5) * 0.12 - ef * 0.06 - da * 0.14 + so * 0.05 + chip * 0.03,
                        0.64,
                        0.98,
                    )
                )
    return _bundle("brick", w, h, r, g, b, hgt, 5.0, rough, ao_strength=2.2)


def _build_concrete() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    mottle = t.fbm((4, 4), 5, 3301)
    grit = t.fbm((64, 64), 2, 3407)
    aggregate = _sstep_arr(t.fbm((44, 44), 2, 3503), 0.85, 0.95)
    pit = _sstep_arr(t.fbm((52, 52), 2, 3607), 0.87, 0.96)
    streak = t.fbm((16, 3), 3, 3701)
    crack = t.fbm((6, 6), 3, 3803)
    crack_patch = t.fbm((4, 4), 3, 3811)
    damp = _sstep_arr(t.fbm((4, 4), 3, 3907), 0.58, 0.80)
    pores = t.fbm((96, 96), 2, 3911)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for y in range(h):
        v = (y + 0.5) / h
        dv = abs(v - math.floor(v * 2.0 + 0.5) / 2.0)
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / w
            du = abs(u - math.floor(u * 2.0 + 0.5) / 2.0)
            seam = max(_sstep(0.013, 0.0, du), _sstep(0.013, 0.0, dv))
            mo = mottle[i]
            gr = grit[i]
            ag = aggregate[i]
            pi = pit[i]
            st = streak[i]
            ck = _sstep(0.010, 0.0, abs(crack[i] + (gr - 0.5) * 0.06 - 0.52)) * _sstep(0.44, 0.66, crack_patch[i])
            da = damp[i]
            po = pores[i]
            base = 0.47 + (mo - 0.5) * 0.22 + (gr - 0.5) * 0.10 + (po - 0.5) * 0.06
            rr = base * 1.00
            gg = base * 0.99
            bb = base * 0.95
            if ag > 0.0:
                k = ag * 0.30
                rr = _mix(rr, 0.57, k)
                gg = _mix(gg, 0.56, k)
                bb = _mix(bb, 0.52, k)
            if pi > 0.0:
                k = pi * 0.50
                rr = _mix(rr, 0.24, k)
                gg = _mix(gg, 0.24, k)
                bb = _mix(bb, 0.23, k)
            if st > 0.56:
                k = _sstep(0.56, 0.80, st) * 0.34
                rr = _mix(rr, 0.37, k)
                gg = _mix(gg, 0.36, k)
                bb = _mix(bb, 0.32, k)
            if da > 0.0:
                k = da * 0.42
                rr = _mix(rr, 0.31, k)
                gg = _mix(gg, 0.33, k)
                bb = _mix(bb, 0.30, k)
            if ck > 0.0:
                dim = 1.0 - ck * 0.36
                rr *= dim
                gg *= dim
                bb *= dim
            if seam > 0.0:
                dim = 1.0 - seam * 0.30
                rr *= dim
                gg *= dim
                bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            hgt.append(
                0.42 + mo * 0.30 + gr * 0.14 - pi * 0.46 - seam * 0.44 - ck * 0.46
                + ag * 0.22 + (po - 0.5) * 0.14
            )
            rough.append(
                _clamp(
                    0.87 + (gr - 0.5) * 0.12 + pi * 0.08 - da * 0.20 - ag * 0.04 + ck * 0.04 + seam * 0.03,
                    0.58,
                    0.98,
                )
            )
    return _bundle("concrete", w, h, r, g, b, hgt, 4.2, rough, ao_strength=2.0)


def _build_wood() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    grain = t.fbm((3, 24), 4, 4001)
    fine = t.fbm((6, 96), 2, 4103)
    weather = t.fbm((4, 4), 4, 4303)
    stain = t.fbm((5, 5), 3, 4313)
    damp = _sstep_arr(t.fbm((6, 6), 3, 4511), 0.64, 0.84)
    crack = [_sstep(0.022, 0.0, abs(v - 0.5)) for v in t.fbm((4, 28), 3, 4501)]
    rows_n = 5
    knots = (
        (0.18, 0.11, 0.050, 0.020),
        (0.64, 0.53, 0.058, 0.024),
        (0.38, 0.87, 0.044, 0.017),
        (0.86, 0.30, 0.036, 0.014),
        (0.72, 0.73, 0.032, 0.012),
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
        seam = _sstep(0.038, 0.0, min(ply, 1.0 - ply))
        tone_off = (_hash_value(plank_i, 0, (rows_n, 1), 4311) - 0.5) * 0.14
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
                dxk = (u - ku) / kr
                dyk = (v - kv) / kh
                d = math.sqrt(dxk * dxk + dyk * dyk)
                if d < 1.35:
                    m = _sstep(1.35, 0.55, d)
                    knob = m * (0.72 + 0.28 * math.cos(d * 18.0))
                    if knob > knot_m:
                        knot_m = knob
            we = weather[i]
            st = stain[i]
            da = damp[i]
            ck = crack[i]
            base = 0.39 + (gval - 0.5) * 0.28 + tone_off + (we - 0.5) * 0.14 + (st - 0.5) * 0.08
            # Weathered brown-grey timber with silvered exposed faces.
            rr = base * (0.98 + (we - 0.5) * 0.06)
            gg = base * (0.86 + (we - 0.5) * 0.04)
            bb = base * 0.72
            if we > 0.56:
                k = _sstep(0.56, 0.82, we) * 0.34
                rr = _mix(rr, base * 1.05, k)
                gg = _mix(gg, base * 1.01, k)
                bb = _mix(bb, base * 0.94, k)
            if da > 0.0:
                k = da * 0.30
                rr = _mix(rr, 0.22, k)
                gg = _mix(gg, 0.24, k)
                bb = _mix(bb, 0.18, k)
            dim = 1.0 - seam * 0.62 - butt * 0.52 - ck * 0.32 - knot_m * 0.28 + (fine[i] - 0.5) * 0.06
            rr *= dim
            gg *= dim
            bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            hgt.append(
                0.42 + gval * 0.32 + we * 0.10 - seam * 0.55 - butt * 0.45
                - ck * 0.40 - knot_m * 0.20 + (fine[i] - 0.5) * 0.06
            )
            rough.append(_clamp(0.84 + (fine[i] - 0.5) * 0.12 - knot_m * 0.06 - da * 0.14 + seam * 0.05, 0.64, 0.98))
    for plank in range(rows_n):
        for nv in (0.24, 0.76):
            v = (plank + nv) / rows_n
            for nu in (0.055, 0.945):
                _tint_blob(r, g, b, w, h, nu, v, 0.016, 0.24, 0.13, 0.08, 0.50)
                _add_stud(r, g, b, hgt, w, h, nu, v, 0.009, tone=-0.08, bright=0.14)
    return _bundle("wood", w, h, r, g, b, hgt, 4.0, rough, ao_strength=1.9)


def _build_roof() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    weather = t.fbm((5, 5), 4, 4701)
    fine = t.fbm((48, 48), 2, 4751)
    moss_field = _sstep_arr(t.fbm((4, 4), 3, 4801), 0.60, 0.82)
    lichen_field = _sstep_arr(t.fbm((7, 7), 3, 4851), 0.66, 0.84)
    soot = _sstep_arr(t.fbm((3, 3), 3, 4863), 0.58, 0.80)
    crack = [_sstep(0.028, 0.0, abs(v - 0.5)) for v in t.fbm((10, 10), 3, 4871)]
    rows_n, cols_n = 9, 7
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
            we = weather[i]
            fi = fine[i]
            edge_noise = (fi - 0.5) * 0.045
            edge_x = _sstep(0.095 + edge_noise, 0.0, min(fx, 1.0 - fx))
            edge_y = _sstep(0.115 + edge_noise, 0.0, fy)
            lip = _sstep(0.74, 0.99, fy)
            h1 = _hash_value(col_i, row_i, (cols_n, rows_n), 4703)
            h2 = _hash_value(col_i, row_i, (cols_n, rows_n), 4709)
            h3 = _hash_value(col_i, row_i, (cols_n, rows_n), 4711)
            if h3 < 0.30:
                tr, tg, tb = 0.29, 0.30, 0.30
            elif h3 < 0.46:
                tr, tg, tb = 0.24, 0.21, 0.19
            else:
                tr, tg, tb = 0.37, 0.26, 0.21
            tone = 0.84 + h1 * 0.30
            mod = 1.0 + (we - 0.5) * 0.24 + (fi - 0.5) * 0.10 + (h2 - 0.5) * 0.14
            rr = tr * tone * mod
            gg = tg * tone * mod
            bb = tb * tone * mod
            chip = 0.0
            if edge_x > 0.35 and edge_y > 0.25:
                chip = edge_x * edge_y * _sstep(0.40, 0.72, fi + h2 * 0.35)
            if chip > 0.0:
                k = chip * 0.55
                rr = _mix(rr, 0.24, k)
                gg = _mix(gg, 0.23, k)
                bb = _mix(bb, 0.21, k)
            ms = moss_field[i]
            if ms > 0.0:
                k = ms * 0.58
                rr = _mix(rr, 0.22, k)
                gg = _mix(gg, 0.27, k)
                bb = _mix(bb, 0.18, k)
            so = soot[i]
            if so > 0.0:
                dim = 1.0 - so * 0.26
                rr *= dim
                gg *= dim
                bb *= dim
            lf = lichen_field[i] * 0.22
            if lf > 0.0:
                rr = _mix(rr, 0.46, lf)
                gg = _mix(gg, 0.48, lf)
                bb = _mix(bb, 0.40, lf)
            dim = 1.0 - edge_x * 0.16 - edge_y * 0.20 + lip * 0.05
            rr *= dim
            gg *= dim
            bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            ck = crack[i]
            hgt.append(
                0.44 + (h1 - 0.5) * 0.20 + (fi - 0.5) * 0.08 - edge_x * 0.26 - edge_y * 0.40
                + lip * 0.06 - ms * 0.08 - chip * 0.16 - ck * 0.24 + (we - 0.5) * 0.08
            )
            rough.append(
                _clamp(
                    0.78 + (we - 0.5) * 0.14 + ms * 0.12 + edge_y * 0.03 - so * 0.06 + lf * 0.04 + chip * 0.05,
                    0.58,
                    0.97,
                )
            )
            metal.append(
                _clip01(
                    0.10 * (1.0 - ms) * (1.0 - edge_x * 0.5) * (1.0 - so * 0.5)
                    + (we - 0.5) * 0.05 + chip * 0.16 + edge_y * 0.04
                )
            )
    return _bundle("roof", w, h, r, g, b, hgt, 4.6, rough, ao_strength=2.0, metal=metal)


def _build_metal() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    brushed = t.fbm((4, 48), 3, 5001)
    brushed2 = t.fbm((24, 8), 2, 5101)
    rust_field = t.fbm((5, 5), 5, 5201)
    rust_detail = t.fbm((32, 32), 3, 5303)
    paint_field = t.fbm((6, 6), 4, 5351)
    scratch = _sstep_arr(t.fbm((96, 24), 2, 5407), 0.94, 1.0)
    stain = t.fbm((4, 14), 3, 5503)
    pitted = _sstep_arr(t.fbm((56, 56), 2, 5601), 0.88, 0.97)
    patina = _sstep_arr(t.fbm((7, 7), 3, 5611), 0.62, 0.82)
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
            br = brushed[i]
            br2 = brushed2[i]
            rf = rust_field[i]
            rd = rust_detail[i]
            pf = paint_field[i]
            sc = scratch[i]
            st = stain[i]
            pi = pitted[i]
            pa = patina[i]
            near_edge = max(_sstep(0.045, 0.0, du), _sstep(0.045, 0.0, dv))
            rust = _clamp(_sstep(0.53, 0.78, rf + near_edge * 0.10) * (0.72 + rd * 0.46), 0.0, 1.0)
            bare = _clamp(
                _sstep(0.66, 0.86, pf * 0.82 + near_edge * 0.30 + sc * 0.42 + (br - 0.5) * 0.16)
                * (1.0 - rust * 0.85),
                0.0,
                1.0,
            )
            paint = _clip01(1.0 - rust - bare)
            # Dark painted steel, bare scuffed steel and muted rust.
            paint_r = 0.28 + (br - 0.5) * 0.09 + (st - 0.5) * 0.08
            paint_g = 0.30 + (br - 0.5) * 0.08 + (st - 0.5) * 0.07
            paint_b = 0.28 + (br2 - 0.5) * 0.07 + (st - 0.5) * 0.06
            steel_r = 0.46 + (br - 0.5) * 0.14
            steel_g = 0.47 + (br - 0.5) * 0.14
            steel_b = 0.46 + (br2 - 0.5) * 0.12
            rust_t = 0.56 + (rd - 0.5) * 0.58
            rust_r = _mix(0.27, 0.43, rust_t)
            rust_g = _mix(0.17, 0.26, rust_t)
            rust_b = _mix(0.10, 0.15, rust_t)
            if pa > 0.0:
                k = pa * 0.24 * paint
                paint_r = _mix(paint_r, 0.25, k)
                paint_g = _mix(paint_g, 0.30, k)
                paint_b = _mix(paint_b, 0.26, k)
            rr = paint_r * paint + steel_r * bare + rust_r * rust
            gg = paint_g * paint + steel_g * bare + rust_g * rust
            bb = paint_b * paint + steel_b * bare + rust_b * rust
            if sc > 0.0:
                rr += sc * 0.08
                gg += sc * 0.08
                bb += sc * 0.07
            if pi > 0.0:
                k = pi * 0.40 * rust
                rr = _mix(rr, 0.17, k)
                gg = _mix(gg, 0.12, k)
                bb = _mix(bb, 0.08, k)
            dim = 1.0 - seam * 0.46
            rr *= dim
            gg *= dim
            bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            hgt.append(
                0.40 + br * 0.12 + br2 * 0.08 + rust * 0.30 + bare * 0.04
                - seam * 0.40 - pi * 0.22 + sc * 0.05 + (rd - 0.5) * 0.10
            )
            rough.append(
                _clamp(
                    0.54 * paint + 0.34 * bare + 0.90 * rust
                    + (br - 0.5) * 0.08 + pi * 0.08 - sc * 0.10 + seam * 0.16,
                    0.26,
                    0.97,
                )
            )
            metal.append(_clamp(0.08 * paint + 0.92 * bare + 0.03 * rust + sc * 0.12 - seam * 0.05, 0.0, 1.0))
    rivet_uv = (
        (0.03, 0.03), (0.47, 0.03), (0.53, 0.03), (0.97, 0.03),
        (0.03, 0.47), (0.97, 0.47), (0.03, 0.53), (0.97, 0.53),
        (0.47, 0.47), (0.53, 0.47), (0.47, 0.53), (0.53, 0.53),
        (0.03, 0.97), (0.47, 0.97), (0.53, 0.97), (0.97, 0.97),
    )
    for ru, rv in rivet_uv:
        _tint_blob(r, g, b, w, h, ru, rv, 0.018, 0.26, 0.17, 0.11, 0.34)
        _add_stud(r, g, b, hgt, w, h, ru, rv, 0.012, tone=0.02, bright=0.07)
    return _bundle("metal", w, h, r, g, b, hgt, 4.0, rough, ao_strength=1.8, metal=metal)


def _build_rock() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 512
    t = _Tex(w, h)
    base_n = t.fbm((4, 4), 5, 6001)
    ridged_raw = t.fbm((6, 6), 4, 6101)
    ridge = [1.0 - abs(2.0 * v - 1.0) for v in ridged_raw]
    fracture = t.fbm((7, 7), 3, 6203)
    fracture2 = t.fbm((14, 14), 2, 6211)
    fracture_patch = t.fbm((4, 4), 3, 6217)
    grain = t.fbm((80, 80), 2, 6307)
    lichen_field = t.fbm((7, 7), 3, 6401)
    warp = t.fbm((3, 3), 3, 6501)
    sediment = t.fbm((4, 18), 3, 6511)
    damp = _sstep_arr(t.fbm((5, 5), 3, 6521), 0.62, 0.82)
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
            phase = v * 7.0 + (warp[i] - 0.5) * 1.1 + 0.20 * math.sin(u * math.tau * 2.0)
            band = 0.5 + 0.5 * math.sin(phase * math.tau)
            bn = base_n[i]
            rg = ridge[i]
            ck_raw = fracture[i] * 0.68 + fracture2[i] * 0.32
            ck = _sstep(0.012, 0.0, abs(ck_raw + (grain[i] - 0.5) * 0.06 - 0.49)) * _sstep(0.42, 0.64, fracture_patch[i])
            gr = grain[i]
            sed = sediment[i]
            lf = _sstep(0.66, 0.82, lichen_field[i])
            da = damp[i]
            base = 0.34 + (bn - 0.5) * 0.18 + (rg - 0.5) * 0.16 + (band - 0.5) * 0.11 + (gr - 0.5) * 0.14
            rr = base * (0.98 + band * 0.04 + (sed - 0.5) * 0.12)
            gg = base * (0.94 + (sed - 0.5) * 0.09)
            bb = base * (0.86 - band * 0.02 + (sed - 0.5) * 0.05)
            if da > 0.0:
                k = da * 0.28
                rr = _mix(rr, 0.22, k)
                gg = _mix(gg, 0.21, k)
                bb = _mix(bb, 0.18, k)
            if lf > 0.0:
                k = lf * 0.42
                rr = _mix(rr, 0.40, k)
                gg = _mix(gg, 0.44, k)
                bb = _mix(bb, 0.34, k)
            dim = 1.0 - ck * 0.36 + (gr - 0.5) * 0.10
            rr *= dim
            gg *= dim
            bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            hgt.append(
                0.28 + bn * 0.24 + rg * 0.40 + band * 0.10 - ck * 0.34
                + gr * 0.16 + (sed - 0.5) * 0.08 + lf * 0.04
            )
            rough.append(_clamp(0.89 + (gr - 0.5) * 0.10 + lf * 0.06 - da * 0.14 + ck * 0.03, 0.68, 0.99))
    return _bundle("rock", w, h, r, g, b, hgt, 5.4, rough, ao_strength=2.2)


def _build_foliage() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    clump = t.fbm((8, 8), 4, 6501)
    leaves_a = t.fbm((48, 16), 2, 6601, gain=0.55)
    leaves_b = t.fbm((16, 48), 2, 6607, gain=0.55)
    leaves_c = t.fbm((64, 32), 2, 6609, gain=0.55)
    fine = t.fbm((64, 64), 2, 6611)
    gaps = _sstep_arr(t.fbm((16, 16), 3, 6801), 0.38, 0.22)
    highlight = _sstep_arr(t.fbm((18, 18), 3, 6901), 0.66, 0.84)
    dry = _sstep_arr(t.fbm((5, 5), 3, 7001), 0.56, 0.78)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for c, la, lb, lc, f, gp, hl, d in zip(clump, leaves_a, leaves_b, leaves_c, fine, gaps, highlight, dry):
        lv = la * 0.40 + lb * 0.32 + lc * 0.28
        tone = 0.32 + (c - 0.5) * 0.26 + (lv - 0.5) * 0.34 + (f - 0.5) * 0.10
        rr = tone * 0.86 + hl * 0.055
        gg = tone * 0.98 + hl * 0.050
        bb = tone * 0.68 + hl * 0.030
        if d > 0.0:
            k = d * 0.52
            rr = _mix(rr, 0.40 + (f - 0.5) * 0.09, k)
            gg = _mix(gg, 0.34 + (f - 0.5) * 0.07, k)
            bb = _mix(bb, 0.20 + (f - 0.5) * 0.04, k)
        dim = 1.0 - gp * 0.62
        rr *= dim
        gg *= dim
        bb *= dim
        r.append(_clip01(rr))
        g.append(_clip01(gg))
        b.append(_clip01(bb))
        hgt.append(0.34 + c * 0.28 + lv * 0.48 - gp * 0.58 + hl * 0.08 + (f - 0.5) * 0.06)
        rough.append(_clamp(0.87 + (lv - 0.5) * 0.14 + gp * 0.08 + d * 0.03, 0.66, 0.98))
    return _bundle("foliage", w, h, r, g, b, hgt, 4.4, rough, ao_strength=2.0)


def _build_fabric() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    warp = t.fbm((32, 4), 2, 7101)
    weft = t.fbm((4, 32), 2, 7201)
    slub = t.fbm((8, 8), 3, 7251)
    stain = t.fbm((4, 4), 4, 7301)
    fold = t.fbm((3, 6), 3, 7401)
    grit = t.fbm((64, 64), 2, 7501)
    wear = t.fbm((6, 6), 3, 7511)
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
            wu = math.sin(u * math.tau * 32.0 + (warp[i] - 0.5) * 2.8 + (slub[i] - 0.5) * 0.9)
            wv = math.sin(v * math.tau * 32.0 + (weft[i] - 0.5) * 2.8 + (slub[i] - 0.5) * 0.9)
            weave = (wu * 0.40 + wv * 0.40 + wu * wv * 0.20) * 0.5 + 0.5
            we = wear[i]
            st = stain[i]
            base = 0.41 + (weave - 0.5) * 0.13 + (st - 0.5) * 0.19 + (fold[i] - 0.5) * 0.16 + (grit[i] - 0.5) * 0.09 + (slub[i] - 0.5) * 0.10
            rr = base * (1.00 + (we - 0.5) * 0.06)
            gg = base * 0.95
            bb = base * 0.80
            if we > 0.60:
                k = _sstep(0.60, 0.84, we) * 0.20
                rr = _mix(rr, base * 1.02, k)
                gg = _mix(gg, base * 0.99, k)
                bb = _mix(bb, base * 0.90, k)
            if st > 0.62:
                dim = 1.0 - _sstep(0.62, 0.86, st) * 0.22
                rr *= dim
                gg *= dim
                bb *= dim
            r.append(_clip01(rr))
            g.append(_clip01(gg))
            b.append(_clip01(bb))
            hgt.append(
                weave * 0.52 + fold[i] * 0.22 + grit[i] * 0.11 + slub[i] * 0.10
                + stain[i] * 0.05
            )
            rough.append(_clamp(0.88 + (grit[i] - 0.5) * 0.10 + (weave - 0.5) * 0.04 - st * 0.03, 0.70, 0.98))
    return _bundle("fabric", w, h, r, g, b, hgt, 2.6, rough, ao_strength=1.3)


def _build_water() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    w = h = 256
    t = _Tex(w, h)
    ripple = t.fbm((6, 6), 4, 7601)
    ripple2 = t.fbm((14, 14), 3, 7701)
    currents = t.fbm((3, 8), 3, 7801)
    fine = t.fbm((48, 48), 2, 7811)
    foam = _sstep_arr(t.fbm((36, 36), 2, 7901), 0.90, 0.97)
    scum = _sstep_arr(t.fbm((6, 6), 2, 8001), 0.64, 0.80)
    sediment = t.fbm((4, 4), 3, 8011)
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
            w1 = math.sin((u * 4.0 + v * 2.0) * math.tau) * 0.13
            w2 = math.sin((u * -2.0 + v * 6.0) * math.tau) * 0.09
            w3 = math.sin((u * 6.0 - v * 4.0) * math.tau) * 0.045
            ri = ripple[i]
            r2 = ripple2[i]
            cu = currents[i]
            se = sediment[i]
            fi = fine[i]
            base = 0.24 + (ri - 0.5) * 0.18 + (r2 - 0.5) * 0.09 + (cu - 0.5) * 0.12
            rr = base * 0.84 + se * 0.05
            gg = base * 0.96 + se * 0.025
            bb = base * 0.86
            sc = scum[i]
            if sc > 0.0:
                k = sc * 0.32
                rr = _mix(rr, 0.24, k)
                gg = _mix(gg, 0.28, k)
                bb = _mix(bb, 0.19, k)
            fo = foam[i]
            if fo > 0.0:
                k = fo * 0.42
                rr = _mix(rr, 0.42, k)
                gg = _mix(gg, 0.44, k)
                bb = _mix(bb, 0.41, k)
            micro = (fi - 0.5) * 0.04
            r.append(_clip01(rr + micro))
            g.append(_clip01(gg + micro))
            b.append(_clip01(bb + micro))
            hgt.append(0.40 + ri * 0.38 + r2 * 0.12 + w1 + w2 + w3 + cu * 0.08 + fo * 0.08)
            rough.append(
                _clamp(
                    0.12 + cu * 0.10 + ri * 0.06 + sc * 0.14 + fo * 0.12 + (fi - 0.5) * 0.04,
                    0.06,
                    0.42,
                )
            )
    return _bundle("water", w, h, r, g, b, hgt, 4.4, rough)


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
        sky_r = _mix(0.55, 0.26, z)
        sky_g = _mix(0.54, 0.31, z)
        sky_b = _mix(0.51, 0.35, z)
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
                cloud_val = cl * 0.68 + de * 0.32
                cover = _sstep(0.32, 0.70, cloud_val)
                shade_base = _sstep(0.14, 0.88, cl * 0.52 + de * 0.36 + wi * 0.12)
                # Soft overcast layer: muted slate bellies, pale grey edges.
                shade_r = _mix(0.27, 0.66, shade_base) - (1.0 - wi) * 0.04
                shade_g = _mix(0.29, 0.66, shade_base) - (1.0 - wi) * 0.04
                shade_b = _mix(0.32, 0.63, shade_base) - (1.0 - wi) * 0.04
                du = abs(u - sun_u)
                if du > 0.5:
                    du = 1.0 - du
                dv = (v - sun_v) * 0.62
                dist = math.sqrt(du * du * 2.4 + dv * dv)
                glow = math.exp(-dist * 9.0) * 0.36 + math.exp(-dist * 3.1) * 0.16
                shade_r += glow * 0.22
                shade_g += glow * 0.18
                shade_b += glow * 0.11
                r = _mix(sky_r, shade_r, cover * 0.82)
                g = _mix(sky_g, shade_g, cover * 0.82)
                b = _mix(sky_b, shade_b, cover * 0.82)
                # Muted pale sun break leaking through thinner cloud.
                r += glow * 0.50 * (1.0 - cover * 0.30)
                g += glow * 0.43 * (1.0 - cover * 0.30)
                b += glow * 0.27 * (1.0 - cover * 0.30)
                r = _mix(r, 0.59, haze * 0.30)
                g = _mix(g, 0.58, haze * 0.30)
                b = _mix(b, 0.54, haze * 0.30)
                if v > 0.52:
                    gf = ground_field[i]
                    gr = 0.32 + (gf - 0.5) * 0.12 - below * 0.09
                    gg = 0.32 + (gf - 0.5) * 0.10 - below * 0.08
                    gb = 0.28 + (gf - 0.5) * 0.08 - below * 0.07
                    dr = _sstep(0.52, 0.68, v)
                    r = _mix(r, gr, dr)
                    g = _mix(g, gg, dr)
                    b = _mix(b, gb, dr)
            else:
                gf = ground_field[i]
                r = 0.26 + (gf - 0.5) * 0.11 - (v - 0.62) * 0.15
                g = 0.26 + (gf - 0.5) * 0.09 - (v - 0.62) * 0.13
                b = 0.22 + (gf - 0.5) * 0.07 - (v - 0.62) * 0.10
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
            warp_r = rad + (a - 0.5) * 0.58 + (b - 0.5) * 0.32 + (0.10 * math.sin(dx * 3.1 + dy * 1.7))
            warp_r += (u - 0.5) * 0.14
            density = _sstep(0.98, 0.36, warp_r)
            density *= 0.64 + 0.36 * _sstep(0.16, 0.84, c * 0.55 + b * 0.45)
            alpha = _clip01(density * (1.04 + (a - 0.5) * 0.52 + (b - 0.5) * 0.24))
            alpha *= 0.90
            alpha = min(alpha, 0.86)
            shade = 0.57 + (a - 0.5) * 0.34 + (b - 0.5) * 0.18 + (0.5 - v) * 0.08 - rad * 0.06
            shade = _clamp(shade, 0.26, 0.90)
            row.extend(
                (
                    _to_byte(shade * 0.98),
                    _to_byte(shade * 0.97),
                    _to_byte(shade * 0.93),
                    _to_byte(alpha),
                )
            )
        rows.append(row)
    out: "OrderedDict[str, Tuple[int, int, List[List[int]]]]" = OrderedDict()
    out["smoke_puff"] = (w, h, rows)
    return out


def _build_skin() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable neutral skin detail: mottled tone, pores, fine wrinkles, freckles and grime.
    w = h = 512
    t = _Tex(w, h)
    mottle = t.fbm((4, 4), 4, 8101)
    tone = t.fbm((10, 10), 3, 8203)
    pores = t.fbm((96, 96), 2, 8303, gain=0.6)
    wrinkles = t.fbm((20, 20), 3, 8407)
    freckles = _sstep_arr(t.fbm((28, 28), 2, 8501), 0.70, 0.86)
    grime = _sstep_arr(t.fbm((6, 6), 3, 8603), 0.60, 0.82)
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
            fold = math.sin((u * 6.0 + v * 3.0) * math.tau + (wrinkles[i] - 0.5) * 4.0)
            crease = max(0.0, fold) * (wrinkles[i] * 0.6 + 0.4)
            base = (
                0.82
                + (mottle[i] - 0.5) * 0.085
                + (tone[i] - 0.5) * 0.05
                + (pores[i] - 0.5) * 0.045
                - freckles[i] * 0.055
                - grime[i] * 0.035
                - crease * 0.03
            )
            r.append(base * 1.02)
            g.append(base * 0.985)
            b.append(base * 0.955)
            hgt.append(pores[i] * 0.34 + wrinkles[i] * 0.24 + mottle[i] * 0.18 - crease * 0.14 + freckles[i] * 0.04)
            rough.append(
                _clamp(
                    0.60 + (mottle[i] - 0.5) * 0.12 + (pores[i] - 0.5) * 0.08 + grime[i] * 0.10 + crease * 0.04 - (tone[i] - 0.5) * 0.08,
                    0.38,
                    0.88,
                )
            )
    return _bundle("char_skin", w, h, r, g, b, hgt, 1.0, rough, ao_strength=0.8)


def _build_wool() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable wool serge: diagonal twill weave, fibers, slubs, faint fading and mud stains.
    w = h = 512
    t = _Tex(w, h)
    fiber = t.fbm((128, 128), 2, 8701, gain=0.6)
    slub = t.fbm((24, 24), 3, 8803)
    wear = t.fbm((5, 5), 3, 8903)
    grime = _sstep_arr(t.fbm((4, 4), 4, 9001), 0.56, 0.80)
    dust = t.fbm((12, 12), 3, 9103)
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
            twill = 0.5 + 0.5 * math.sin((u * 76.0 + v * 76.0) * math.tau + (slub[i] - 0.5) * 1.8)
            cross = 0.5 + 0.5 * math.sin((u * 152.0 - v * 152.0) * math.tau + (fiber[i] - 0.5) * 1.6)
            weave = twill * 0.60 + cross * 0.40
            base = (
                0.79
                + (weave - 0.5) * 0.065
                + (fiber[i] - 0.5) * 0.075
                + (slub[i] - 0.5) * 0.085
                + (wear[i] - 0.5) * 0.08
                - grime[i] * 0.11
                + (dust[i] - 0.5) * 0.035
            )
            r.append(base * 1.01)
            g.append(base * 0.99)
            b.append(base * 0.93)
            hgt.append(weave * 0.36 + fiber[i] * 0.28 + slub[i] * 0.20 + wear[i] * 0.10)
            rough.append(
                _clamp(0.87 + (weave - 0.5) * 0.06 + grime[i] * 0.05 + (fiber[i] - 0.5) * 0.06 - (wear[i] - 0.5) * 0.05, 0.72, 0.98)
            )
    return _bundle("char_wool", w, h, r, g, b, hgt, 1.1, rough, ao_strength=1.0)


def _build_leather() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable worn leather/boot grain: pebbled grain, creases, cracks, scuffs and polish variation.
    w = h = 512
    t = _Tex(w, h)
    grain = t.fbm((36, 36), 3, 9203)
    creases = t.fbm((8, 8), 3, 9303)
    fine = t.fbm((96, 96), 2, 9403, gain=0.6)
    crack_field = t.fbm((16, 16), 2, 9501)
    cracks = [_sstep(0.055, 0.0, abs(v - 0.5)) for v in crack_field]
    scuff_field = t.fbm((12, 12), 3, 9601)
    scuffs = _sstep_arr(scuff_field, 0.68, 0.84)
    dirt = _sstep_arr(t.fbm((4, 4), 3, 9703), 0.58, 0.82)
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    for i in range(w * h):
        base = (
            0.73
            + (grain[i] - 0.5) * 0.18
            + (creases[i] - 0.5) * 0.10
            + (fine[i] - 0.5) * 0.06
            - cracks[i] * 0.20
            - scuffs[i] * 0.14
            + dirt[i] * 0.05
        )
        r.append(base * 1.02)
        g.append(base * 0.97)
        b.append(base * 0.91)
        hgt.append(grain[i] * 0.42 + (1.0 - cracks[i]) * 0.26 + creases[i] * 0.22 + scuffs[i] * 0.08)
        rough.append(
            _clamp(
                0.54 + (grain[i] - 0.5) * 0.18 + scuffs[i] * 0.24 + dirt[i] * 0.14 + cracks[i] * 0.10 + (creases[i] - 0.5) * 0.10,
                0.30,
                0.95,
            )
        )
    return _bundle("char_leather", w, h, r, g, b, hgt, 1.5, rough, ao_strength=1.2)


def _build_canvas_webbing() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable coarse canvas/webbing: plain basket weave, coarse fibers, stains and dust.
    w = h = 256
    t = _Tex(w, h)
    fiber = t.fbm((64, 64), 2, 9803, gain=0.6)
    slub = t.fbm((12, 12), 3, 9901)
    wear = t.fbm((4, 4), 3, 10003)
    dirt = _sstep_arr(t.fbm((5, 5), 3, 10103), 0.56, 0.82)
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
            wu = 0.5 + 0.5 * math.sin((u * 64.0 + v * (2.0 if int(v * 64.0) % 2 == 0 else -2.0)) * math.tau)
            wv = 0.5 + 0.5 * math.sin((v * 64.0 + u * (2.0 if int(u * 64.0) % 2 == 0 else -2.0)) * math.tau)
            weave = wu * 0.5 + wv * 0.5
            base = (
                0.77
                + (weave - 0.5) * 0.07
                + (fiber[i] - 0.5) * 0.075
                + (slub[i] - 0.5) * 0.085
                + (wear[i] - 0.5) * 0.07
                - dirt[i] * 0.11
            )
            r.append(base * 1.02)
            g.append(base * 0.99)
            b.append(base * 0.92)
            hgt.append(weave * 0.38 + fiber[i] * 0.28 + slub[i] * 0.18 + wear[i] * 0.12)
            rough.append(_clamp(0.90 + (weave - 0.5) * 0.05 + dirt[i] * 0.05 - (fiber[i] - 0.5) * 0.05, 0.78, 0.98))
    return _bundle("char_canvas", w, h, r, g, b, hgt, 1.1, rough, ao_strength=1.0)


def _build_helmet_paint() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable painted steel helmet: matte paint mottling, scratches, paint chips, scuffs and rust dust.
    w = h = 512
    t = _Tex(w, h)
    paint = t.fbm((6, 6), 4, 10203)
    micro = t.fbm((64, 64), 2, 10303, gain=0.6)
    dust = t.fbm((10, 10), 3, 10403)
    scratches = [
        _sstep(0.020, 0.0, abs(v - 0.5))
        for v in t.fbm((64, 5), 2, 10501)
    ]
    scratches_cross = [
        _sstep(0.016, 0.0, abs(v - 0.5))
        for v in t.fbm((5, 64), 2, 10601)
    ]
    chip_field = t.fbm((22, 22), 3, 10703)
    chip_mask = _sstep_arr(t.fbm((4, 4), 3, 10801), 0.52, 0.72)
    chips = [max(0.0, (c - 0.72) / 0.16) * m for c, m in zip(chip_field, chip_mask)]
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    metal: List[float] = []
    for i in range(w * h):
        scratch = min(1.0, scratches[i] * 0.8 + scratches_cross[i] * 0.7)
        chip = min(1.0, chips[i])
        paint_tone = 0.78 + (paint[i] - 0.5) * 0.10 + (micro[i] - 0.5) * 0.045 + (dust[i] - 0.5) * 0.07
        base = paint_tone - chip * 0.06 + chip * 0.22 + scratch * 0.14
        r.append(base * 1.01 + chip * 0.04)
        g.append(base * 1.00 + chip * 0.04)
        b.append(base * 0.97 + chip * 0.05)
        hgt.append(paint[i] * 0.30 + micro[i] * 0.20 + dust[i] * 0.10 + chip * 0.26 - scratch * 0.34)
        rough.append(_clamp(0.50 + (paint[i] - 0.5) * 0.16 + dust[i] * 0.26 + chip * 0.20 - scratch * 0.18, 0.24, 0.94))
        metal.append(_clamp(0.14 + chip * 0.78 + scratch * 0.55 + (paint[i] - 0.5) * 0.08, 0.05, 1.0))
    return _bundle("char_helmet_paint", w, h, r, g, b, hgt, 1.2, rough, ao_strength=1.0, metal=metal)


def _build_weapon_wood() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable oiled gunstock wood: grain lines, pores, handling wear, dents and grime.
    w = h = 256
    t = _Tex(w, h)
    grain = t.fbm((4, 48), 3, 10903)
    fine = t.fbm((8, 128), 2, 11003, gain=0.6)
    rings = t.fbm((3, 16), 3, 11101)
    wear = t.fbm((5, 5), 3, 11203)
    grime = _sstep_arr(t.fbm((6, 6), 3, 11303), 0.58, 0.84)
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
            wave = 0.5 + 0.5 * math.sin((u * 4.0 + rings[i] * 1.4) * math.tau + (grain[i] - 0.5) * 3.0)
            streak = 0.5 + 0.5 * math.sin((v * 28.0 + rings[i] * 2.0) * math.tau)
            base = (
                0.73
                + (wave - 0.5) * 0.11
                + (streak - 0.5) * 0.08
                + (grain[i] - 0.5) * 0.10
                + (fine[i] - 0.5) * 0.06
                + (wear[i] - 0.5) * 0.08
                - grime[i] * 0.09
            )
            r.append(base * 1.015)
            g.append(base * 0.985)
            b.append(base * 0.93)
            hgt.append(wave * 0.28 + grain[i] * 0.34 + fine[i] * 0.24 + wear[i] * 0.14)
            rough.append(_clamp(0.54 + (wave - 0.5) * 0.20 + grime[i] * 0.20 + (fine[i] - 0.5) * 0.12 - (wear[i] - 0.5) * 0.10, 0.26, 0.95))
    return _bundle("char_weapon_wood", w, h, r, g, b, hgt, 1.1, rough, ao_strength=1.0)


def _build_weapon_steel() -> "OrderedDict[str, Tuple[int, int, List[List[int]]]]":
    # Tileable blued/phosphated gun steel: brushed grain, edge wear, oil sheen, fine scratches and rust specks.
    w = h = 256
    t = _Tex(w, h)
    brushed = t.fbm((64, 4), 2, 11403, gain=0.6)
    grain = t.fbm((32, 16), 3, 11503)
    wear = t.fbm((6, 6), 3, 11603)
    scratch_field = t.fbm((48, 3), 2, 11701)
    scratches = [_sstep(0.022, 0.0, abs(v - 0.5)) for v in scratch_field]
    rust_field = t.fbm((14, 14), 3, 11803)
    rust = [max(0.0, (r - 0.70) / 0.20) * m for r, m in zip(rust_field, t.fbm((4, 4), 3, 11903))]
    r: List[float] = []
    g: List[float] = []
    b: List[float] = []
    hgt: List[float] = []
    rough: List[float] = []
    metal: List[float] = []
    for i in range(w * h):
        scratch = min(1.0, scratches[i])
        rust_i = min(1.0, rust[i])
        base = 0.69 + (brushed[i] - 0.5) * 0.16 + (grain[i] - 0.5) * 0.10 + (wear[i] - 0.5) * 0.10 + scratch * 0.12 - rust_i * 0.10
        r.append(base * 0.99 + rust_i * 0.05)
        g.append(base * 1.00)
        b.append(base * 1.03 - rust_i * 0.02)
        hgt.append(brushed[i] * 0.28 + grain[i] * 0.24 + wear[i] * 0.18 - scratch * 0.30 + rust_i * 0.22)
        rough.append(_clamp(0.36 + (brushed[i] - 0.5) * 0.20 + (wear[i] - 0.5) * 0.16 + rust_i * 0.34 - scratch * 0.12, 0.18, 0.94))
        metal.append(_clamp(0.76 + (wear[i] - 0.5) * 0.18 - rust_i * 0.48 + scratch * 0.12, 0.15, 1.0))
    return _bundle("char_weapon_steel", w, h, r, g, b, hgt, 1.0, rough, ao_strength=0.9, metal=metal)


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
        ("char_skin", _build_skin),
        ("char_wool", _build_wool),
        ("char_leather", _build_leather),
        ("char_canvas", _build_canvas_webbing),
        ("char_helmet_paint", _build_helmet_paint),
        ("char_weapon_wood", _build_weapon_wood),
        ("char_weapon_steel", _build_weapon_steel),
    ]
)

AO_TEXTURES = {
    "ground_grass", "ground_mud", "ground_dirt", "plaster", "brick", "concrete", "wood", "roof", "metal", "rock", "foliage", "fabric",
    "char_skin", "char_wool", "char_leather", "char_canvas", "char_helmet_paint", "char_weapon_wood", "char_weapon_steel",
}
METAL_TEXTURES = {"roof", "metal", "char_helmet_paint", "char_weapon_steel"}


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
