"""Programmatic non-blank / foreground check for character-probe diagnostic PNGs.

Pure Python stdlib. Verifies every diagnostic image (`*_grip_*.png` at
1920x1080 or 1600x900) is a readable, non-blank image with foreground content,
and that the probe's own geometry check (projected hand/weapon target points in
frame) recorded in `probe_results.json` passed for every diagnostic shot.
PNGs are unfiltered in parallel worker processes (bounded stdlib decode).

Usage:
  python lookdev/characters_probe/check_shots.py --shots <dir> [--json-out <file>]
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import struct
import sys
import zlib
from pathlib import Path
from typing import Dict, List, Tuple


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def decode_png(path: Path) -> Tuple[int, int, int, bytes]:
    """Decode a non-interlaced 8-bit RGB/RGBA PNG into (w, h, channels, pixel bytes)."""
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path.name}: not a PNG")
    pos = 8
    width = height = bit_depth = color_type = interlace = 0
    idat: List[bytes] = []
    while pos + 8 <= len(data):
        (length,) = struct.unpack(">I", data[pos : pos + 4])
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, _comp, _filt, interlace = struct.unpack(">IIBBBBB", chunk)
        elif ctype == b"IDAT":
            idat.append(chunk)
        elif ctype == b"IEND":
            break
    if bit_depth != 8 or interlace != 0 or color_type not in (2, 6):
        raise ValueError(f"{path.name}: unsupported PNG format depth={bit_depth} type={color_type} interlace={interlace}")
    channels = 3 if color_type == 2 else 4
    stride = width * channels
    raw = zlib.decompress(b"".join(idat))
    out = bytearray(height * stride)
    prev = bytearray(stride)
    src = 0
    for y in range(height):
        ftype = raw[src]
        src += 1
        line = bytearray(raw[src : src + stride])
        src += stride
        if ftype == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif ftype == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif ftype == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ftype == 4:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                up = prev[i]
                upleft = prev[i - channels] if i >= channels else 0
                line[i] = (line[i] + _paeth(left, up, upleft)) & 0xFF
        elif ftype != 0:
            raise ValueError(f"{path.name}: unsupported PNG filter {ftype}")
        out[y * stride : (y + 1) * stride] = line
        prev = line
    return width, height, channels, bytes(out)


def analyze_png(path: Path) -> Dict[str, object]:
    w, h, ch, pix = decode_png(path)
    step = max(1, w // 480)
    lumas: List[float] = []
    uniq = set()
    border_rgb: List[Tuple[int, int, int]] = []
    sample_border = max(2, min(w, h) // 100)

    def rgb_at(x: int, y: int) -> Tuple[int, int, int]:
        off = (y * w + x) * ch
        return pix[off], pix[off + 1], pix[off + 2]

    grid: List[List[float]] = []
    for y in range(0, h, step):
        row: List[float] = []
        for x in range(0, w, step):
            r, g, b = rgb_at(x, y)
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            row.append(lum)
            lumas.append(lum)
            uniq.add(((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4))
            if x < sample_border or y < sample_border or x >= w - sample_border or y >= h - sample_border:
                border_rgb.append((r, g, b))
        grid.append(row)
    n = float(len(lumas))
    mean = sum(lumas) / n
    std = (sum((v - mean) ** 2 for v in lumas) / n) ** 0.5
    # border median colour -> foreground fraction (pixels far from border colour)
    if border_rgb:
        br = sorted(p[0] for p in border_rgb)[len(border_rgb) // 2]
        bg = sorted(p[1] for p in border_rgb)[len(border_rgb) // 2]
        bb = sorted(p[2] for p in border_rgb)[len(border_rgb) // 2]
        fg = 0
        total = 0
        for y in range(0, h, step):
            for x in range(0, w, step):
                r, g, b = rgb_at(x, y)
                if abs(r - br) + abs(g - bg) + abs(b - bb) > 84:
                    fg += 1
                total += 1
        fg_frac = fg / max(1, total)
    else:
        fg_frac = 0.0
    # edge/detail fraction on the downsampled luma grid
    edges = 0
    cells = 0
    for j in range(len(grid) - 1):
        row = grid[j]
        nxt = grid[j + 1]
        for i in range(len(row) - 1):
            dx = abs(row[i + 1] - row[i])
            dy = abs(nxt[i] - row[i])
            if dx > 0.035 or dy > 0.035:
                edges += 1
            cells += 1
    edge_frac = edges / max(1, cells)
    nonblank = ((w == 1920 and h == 1080) or (w == 1600 and h == 900)) and std >= 0.015 and len(uniq) >= 20
    foreground = fg_frac >= 0.02 or edge_frac >= 0.04
    return {
        "file": path.name,
        "w": w,
        "h": h,
        "mean_luma": round(mean, 4),
        "std_luma": round(std, 4),
        "unique_colors": len(uniq),
        "fg_frac": round(fg_frac, 4),
        "edge_frac": round(edge_frac, 4),
        "nonblank": bool(nonblank),
        "foreground": bool(foreground),
        "pass": bool(nonblank and foreground),
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--shots", required=True)
    ap.add_argument("--prefix", default="")
    ap.add_argument("--json-out", default="")
    args = ap.parse_args()
    shots = Path(args.shots)
    files = sorted(p for p in shots.glob("*_grip_*.png") if p.name.startswith(("1920x1080_", "1600x900_")))
    errors: List[str] = []
    reports: List[Dict[str, object]] = []
    if not files:
        errors.append(f"no diagnostic images matching *grip*.png in {shots}")
    workers = min(8, max(1, os.cpu_count() or 1))
    if len(files) > 1 and workers > 1:
        with concurrent.futures.ProcessPoolExecutor(max_workers=workers) as pool:
            reports = list(pool.map(analyze_png, files))
    else:
        reports = [analyze_png(p) for p in files]
    for p, r in zip(files, reports):
        if not r["pass"]:
            errors.append(f"{p.name}: pixel check failed {r}")
    res_path = shots / "probe_results.json"
    if res_path.is_file():
        res = json.loads(res_path.read_text(encoding="utf-8"))
        diag_shots = {}
        for info in res.get("shots", []):
            entry = info.get("diag", {})
            if not entry.get("diagnostic"):
                continue
            name = Path(str(info.get("file", ""))).stem
            diag_shots[name] = entry
        names = {p.stem for p in files}
        for name in sorted(diag_shots):
            if name not in names and name.startswith(("1920x1080_", "1600x900_")):
                errors.append(f"{name}: recorded in probe_results diagnostics but PNG missing")
        for p in files:
            entry = diag_shots.get(p.stem)
            if entry is None:
                errors.append(f"{p.name}: missing probe_results geometry diag entry")
                continue
            if not entry.get("pass") or int(entry.get("in_frame", 0)) < 1 or int(entry.get("check_points", 0)) < 1:
                errors.append(f"{p.name}: geometry/framing check failed {entry}")
            if not entry.get("nonblank"):
                errors.append(f"{p.name}: probe nonblank check failed {entry}")
    else:
        errors.append("probe_results.json missing")
    out = {"ok": not errors, "count": len(reports), "errors": errors, "images": reports}
    print(json.dumps(out, indent=2))
    if args.json_out:
        Path(args.json_out).write_text(json.dumps(out, indent=2), encoding="utf-8")
    return 0 if not errors else 1


if __name__ == "__main__":
    raise SystemExit(main())
