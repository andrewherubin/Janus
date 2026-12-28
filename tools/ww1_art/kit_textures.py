"""CC0 texture sourcing and grading for the WW1 trench kit.

Runs inside Blender 4.2 LTS Python (uses bpy for image IO and numpy for
grading). Source downloads are cached outside the repository; only graded
albedo/normal/ORM maps are written to the asset folder. Deterministic
procedural detail (jute weave, rust streaks, damp streaks, repair stitches) is
applied on top of the CC0 sources; outputs remain CC0-1.0 derivatives.
"""

from __future__ import annotations

import hashlib
import json
import shutil
import urllib.request
from datetime import date
from pathlib import Path
from typing import Dict, List, Tuple

import bpy
import numpy as np

PH_API = "https://api.polyhaven.com"
PH_SITE = "https://polyhaven.com/a/"
USER_AGENT = "JanusLookDev/1.0 (WW1 trench kit texture fetch)"
LICENSE = "CC0-1.0"

# Shared material palette. tile_m is the physical size of one UV tile in the
# Blender-authored UVs; board_mode uses one horizontal plank band of the
# weathered_brown_planks source so a single board carries a single grain.
# `detail` selects the deterministic procedural detail pass applied after the
# colour grade (see _apply_detail).
MATERIAL_DEFS: Dict[str, Dict] = {
    "timber": {
        "label": "Weathered oak / trench timber",
        "source_id": "weathered_brown_planks",
        "tile_m": 1.0,
        "double_sided": False,
        "board_mode": True,
        "plank_bands": 12,
        "detail": "timber_wear",
        "grade": {
            "desat": 0.26, "contrast": 1.07, "pivot": 0.42,
            "gain": (1.06, 1.00, 0.87), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.50, 0.43, 0.34), "grime": 0.24,
            "damp_color": (0.36, 0.32, 0.25), "damp": 0.15,
            "rough_scale": 1.0, "rough_add": 0.03, "rough_noise": 0.16,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "corrugated_iron": {
        "label": "Oxidized corrugated sheet iron",
        "source_id": "worn_corrugated_iron",
        "tile_m": 1.5,
        "double_sided": True,
        "board_mode": False,
        "detail": "corrugated_rust",
        "grade": {
            "desat": 0.30, "contrast": 1.10, "pivot": 0.45,
            "gain": (0.94, 0.88, 0.77), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.50, 0.43, 0.34), "grime": 0.24,
            "damp_color": (0.34, 0.31, 0.27), "damp": 0.14,
            "rough_scale": 0.92, "rough_add": 0.04, "rough_noise": 0.14,
            "metal_scale": 0.50, "ao_boost": 1.0,
        },
    },
    "burlap": {
        "label": "Mud-stained hessian / sandbag canvas",
        "source_id": "hessian_380",
        "tile_m": 0.45,
        "double_sided": False,
        "board_mode": False,
        "detail": "burlap_weave",
        "grade": {
            "desat": 0.46, "contrast": 1.12, "pivot": 0.45,
            "gain": (0.66, 0.60, 0.47), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.42, 0.36, 0.28), "grime": 0.46,
            "damp_color": (0.28, 0.25, 0.20), "damp": 0.28,
            "rough_scale": 1.0, "rough_add": 0.06, "rough_noise": 0.12,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "mud": {
        "label": "Wet churned Somme mud / earth",
        "source_id": "brown_mud_02",
        "tile_m": 2.0,
        "double_sided": False,
        "board_mode": False,
        "grade": {
            "desat": 0.16, "contrast": 1.12, "pivot": 0.28,
            "gain": (1.00, 0.94, 0.84), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.46, 0.40, 0.32), "grime": 0.12,
            "damp_color": (0.28, 0.25, 0.20), "damp": 0.16,
            "rough_scale": 0.66, "rough_add": 0.0, "rough_noise": 0.22,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "brick": {
        "label": "Muted red-brown ruined brickwork",
        "source_id": "brick_wall_02",
        "tile_m": 1.2,
        "double_sided": False,
        "board_mode": False,
        "detail": "masonry_wear",
        "grade": {
            "desat": 0.42, "contrast": 1.08, "pivot": 0.42,
            "gain": (0.82, 0.76, 0.69), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.44, 0.39, 0.33), "grime": 0.34,
            "damp_color": (0.32, 0.29, 0.25), "damp": 0.20,
            "rough_scale": 1.0, "rough_add": 0.04, "rough_noise": 0.12,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "plaster": {
        "label": "Cracked, mud-washed farmhouse plaster",
        "source_id": "worn_cracked_plaster",
        "tile_m": 1.1,
        "double_sided": False,
        "board_mode": False,
        "detail": "plaster_wear",
        "grade": {
            "desat": 0.48, "contrast": 1.12, "pivot": 0.42,
            "gain": (1.02, 0.99, 0.91), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.48, 0.44, 0.37), "grime": 0.22,
            "damp_color": (0.36, 0.34, 0.29), "damp": 0.17,
            "rough_scale": 1.0, "rough_add": 0.03, "rough_noise": 0.12,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "steel": {
        "label": "Grey-brown rusted and parkerized steel (wire, pickets, cans, helmet)",
        "source_id": "rusty_metal_02",
        "tile_m": 0.5,
        "double_sided": False,
        "board_mode": False,
        "detail": "steel_rust",
        "grade": {
            "desat": 0.60, "contrast": 1.12, "pivot": 0.46,
            "gain": (0.58, 0.56, 0.52), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.34, 0.32, 0.29), "grime": 0.22,
            "damp_color": (0.28, 0.27, 0.25), "damp": 0.12,
            "rough_scale": 1.0, "rough_add": 0.12, "rough_noise": 0.14,
            "metal_scale": 0.30, "ao_boost": 1.0,
        },
    },
    "bark": {
        "label": "Shattered orchard bark (mossy brown-grey)",
        "source_id": "bark_brown_02",
        "tile_m": 0.8,
        "double_sided": False,
        "board_mode": False,
        "detail": "bark_wear",
        "grade": {
            "desat": 0.30, "contrast": 1.12, "pivot": 0.40,
            "gain": (0.92, 0.86, 0.74), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.44, 0.40, 0.33), "grime": 0.18,
            "damp_color": (0.30, 0.28, 0.23), "damp": 0.16,
            "rough_scale": 1.0, "rough_add": 0.03, "rough_noise": 0.12,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "concrete": {
        "label": "Weathered damp concrete / pillbox",
        "source_id": "concrete_wall_005",
        "tile_m": 1.5,
        "double_sided": False,
        "board_mode": False,
        "detail": "concrete_wear",
        "grade": {
            "desat": 0.28, "contrast": 1.10, "pivot": 0.45,
            "gain": (0.90, 0.88, 0.80), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.46, 0.44, 0.38), "grime": 0.36,
            "damp_color": (0.32, 0.32, 0.28), "damp": 0.24,
            "rough_scale": 1.0, "rough_add": 0.04, "rough_noise": 0.14,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
}

NORMAL_DETAIL_NOTE = (
    "OpenGL (+Y) tangent-space normal; CC0 source normal plus deterministic "
    "procedural detail (jute weave and repair stitches for burlap) or copied "
    "unmodified when the material has no normal detail pass"
)


def _sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _http_get(url: str, timeout: int = 90) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def _http_json(url: str, timeout: int = 45) -> Dict:
    return json.loads(_http_get(url, timeout=timeout).decode("utf-8"))


def _pick_url(files: Dict, key: str) -> str:
    node = files.get(key, {})
    for res in ("1k", "2k"):
        sub = node.get(res, {})
        if "jpg" in sub and "url" in sub["jpg"]:
            return sub["jpg"]["url"]
        if "png" in sub and "url" in sub["png"]:
            return sub["png"]["url"]
    raise KeyError(f"Poly Haven file key {key!r} has no 1k/2k jpg/png variant")


def _cached_source_files(src_dir: Path, sid: str) -> Dict[str, Dict]:
    out: Dict[str, Dict] = {}
    for role in ("diff", "nor_gl", "arm"):
        path = src_dir / f"{role}.jpg"
        out[role] = {
            "url": "",
            "file": f"{sid}/{role}.jpg",
            "bytes": path.stat().st_size,
            "sha256": _sha256(path),
        }
    return out


def fetch_sources(cache_root: Path, material_names: List[str] | None = None) -> Dict[str, Dict]:
    """Resolve 1K CC0 source maps (network download or offline cache) + metadata."""
    cache_root.mkdir(parents=True, exist_ok=True)
    meta_path = cache_root / "sources_meta.json"
    cached_meta: Dict[str, Dict] = {}
    if meta_path.is_file():
        try:
            cached_meta = json.loads(meta_path.read_text(encoding="utf-8"))
        except Exception:
            cached_meta = {}
    meta: Dict[str, Dict] = {}
    schema_cache: Dict[str, Tuple[Dict, Dict]] = {}
    for name in material_names or list(MATERIAL_DEFS):
        mdef = MATERIAL_DEFS[name]
        sid = mdef["source_id"]
        src_dir = cache_root / sid
        src_dir.mkdir(parents=True, exist_ok=True)
        local_ok = all(
            (src_dir / f"{role}.jpg").is_file() and (src_dir / f"{role}.jpg").stat().st_size >= 1024
            for role in ("diff", "nor_gl", "arm")
        )
        if local_ok and sid in cached_meta:
            record = dict(cached_meta[sid])
            record.setdefault("source", "Poly Haven")
            record.setdefault("source_id", sid)
            record.setdefault("source_url", PH_SITE + sid)
            record.setdefault("license", LICENSE)
            record.setdefault("license_url", "https://polyhaven.com/license")
            record.setdefault("name", sid)
            record.setdefault("authors", [])
            record.setdefault("author_roles", {})
            record.setdefault("downloaded", date.today().isoformat())
            files_meta = _cached_source_files(src_dir, sid)
            old_files = record.get("source_files", {})
            for role, entry in files_meta.items():
                if role in old_files and str(old_files[role].get("url", "")).startswith("https://"):
                    entry["url"] = old_files[role]["url"]
            record["source_files"] = files_meta
            record["cache_dir"] = str(src_dir)
            meta[name] = record
            continue
        if sid not in schema_cache:
            try:
                schema_cache[sid] = (
                    _http_json(f"{PH_API}/info/{sid}"),
                    _http_json(f"{PH_API}/files/{sid}"),
                )
            except Exception:
                if not local_ok:
                    raise
                fallback = dict(cached_meta.get(sid, {}))
                fallback.setdefault("source", "Poly Haven")
                fallback.setdefault("source_id", sid)
                fallback.setdefault("name", sid)
                fallback.setdefault("source_url", PH_SITE + sid)
                fallback.setdefault("license", LICENSE)
                fallback.setdefault("license_url", "https://polyhaven.com/license")
                fallback.setdefault("authors", [])
                fallback.setdefault("author_roles", {})
                fallback.setdefault("downloaded", date.today().isoformat())
                fallback["source_files"] = _cached_source_files(src_dir, sid)
                fallback["cache_dir"] = str(src_dir)
                meta[name] = fallback
                continue
        info, files = schema_cache[sid]
        wanted = {
            "diff": _pick_url(files, "Diffuse"),
            "nor_gl": _pick_url(files, "nor_gl"),
            "arm": _pick_url(files, "arm"),
        }
        files_meta = {}
        for role, url in wanted.items():
            dest = src_dir / f"{role}.jpg"
            if not dest.exists() or dest.stat().st_size < 1024:
                dest.write_bytes(_http_get(url))
            files_meta[role] = {
                "url": url,
                "file": f"{sid}/{role}.jpg",
                "bytes": dest.stat().st_size,
                "sha256": _sha256(dest),
            }
        authors = info.get("authors", {})
        record = {
            "source": "Poly Haven",
            "source_id": sid,
            "name": info.get("name", sid),
            "source_url": PH_SITE + sid,
            "license": LICENSE,
            "license_url": "https://polyhaven.com/license",
            "authors": sorted(authors.keys()),
            "author_roles": authors,
            "dimensions": info.get("dimensions"),
            "downloaded": date.today().isoformat(),
            "source_files": files_meta,
        }
        cached_meta[sid] = {k: v for k, v in record.items()}
        record["cache_dir"] = str(src_dir)
        meta[name] = record
    if cached_meta:
        meta_path.write_text(json.dumps(cached_meta, indent=2), encoding="utf-8", newline="\n")
    return meta


def _read_image(path: Path, non_color: bool = False) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)


def _write_jpg(arr: np.ndarray, path: Path) -> None:
    h, w = arr.shape[:2]
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(arr[..., :3], 0.0, 1.0)
    img = bpy.data.images.new(path.stem, width=w, height=h, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = str(path)
    img.file_format = "JPEG"
    img.save()
    bpy.data.images.remove(img)


def _tile_noise(size: int, seed: int, center_cycles: float, sigma_octaves: float = 0.75) -> np.ndarray:
    """Seamlessly tileable band-limited noise normalized to 0..1."""
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((size, size)).astype(np.float64)
    spec = np.fft.fft2(white)
    fy = np.fft.fftfreq(size)[:, None] * size
    fx = np.fft.fftfreq(size)[None, :] * size
    freq = np.sqrt(fx * fx + fy * fy)
    logf = np.log2(np.maximum(freq, 0.25))
    band = np.exp(-0.5 * ((logf - np.log2(center_cycles)) / sigma_octaves) ** 2)
    out = np.real(np.fft.ifft2(spec * band))
    std = float(out.std()) or 1.0
    out = (out - out.mean()) / std
    out = 1.0 / (1.0 + np.exp(-1.35 * out))  # soft 0..1
    lo, hi = float(out.min()), float(out.max())
    return ((out - lo) / max(hi - lo, 1e-6)).astype(np.float32)


def _aniso_noise(
    size: int, seed: int, center_cycles: float, along_cycles: float, sigma_octaves: float = 0.8,
    axis: str = "v",
) -> np.ndarray:
    """Seamlessly tileable streaked noise (streaks run along 'v' or 'u')."""
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((size, size)).astype(np.float64)
    spec = np.fft.fft2(white)
    fy = np.fft.fftfreq(size)[:, None] * size
    fx = np.fft.fftfreq(size)[None, :] * size
    across, along = (fx, fy) if axis == "v" else (fy, fx)
    band = np.exp(-0.5 * (np.log2(np.maximum(np.abs(across), 0.5)) - np.log2(center_cycles)) ** 2 / (sigma_octaves ** 2))
    band = band * np.exp(-0.5 * (along / max(along_cycles, 1e-3)) ** 2)
    out = np.real(np.fft.ifft2(spec * band))
    std = float(out.std()) or 1.0
    out = (out - out.mean()) / std
    out = 1.0 / (1.0 + np.exp(-1.35 * out))
    lo, hi = float(np.min(out)), float(np.max(out))
    return ((out - lo) / max(hi - lo, 1e-6)).astype(np.float32)


def _smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _grade_albedo(arr: np.ndarray, g: Dict, seed: int) -> np.ndarray:
    rgb = arr[..., :3].astype(np.float32)
    lum = (rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114)[..., None]
    out = lum + (rgb - lum) * (1.0 - g["desat"])
    out = (out - g["pivot"]) * g["contrast"] + g["pivot"]
    out = out * np.array(g["gain"], dtype=np.float32) + np.array(g["lift"], dtype=np.float32)
    n = out.shape[0]
    low = _tile_noise(n, seed + 11, 3.5, 0.8)[..., None]
    mid = _tile_noise(n, seed + 29, 18.0, 0.9)[..., None]
    fine = _tile_noise(n, seed + 53, 120.0, 0.8)[..., None]
    grime_col = np.array(g["grime_color"], dtype=np.float32)
    damp_col = np.array(g["damp_color"], dtype=np.float32)
    grime_mask = _smoothstep(0.46, 0.78, low * 0.65 + mid * 0.35)
    grime_mask *= (0.55 + 0.45 * fine)
    out = out * (1.0 + g["grime"] * grime_mask * (grime_col * 1.45 - 1.0))
    damp_mask = _smoothstep(0.62, 0.90, 1.0 - (low * 0.5 + mid * 0.5)) * (0.5 + 0.5 * fine)
    out = out * (1.0 + g["damp"] * damp_mask * (damp_col * 1.9 - 1.0))
    # subtle fine mottling so graded surfaces do not read as flat photo tiles
    out *= 0.94 + 0.12 * fine
    return np.clip(out, 0.0, 1.0)


def _grade_orm(arr: np.ndarray, g: Dict, seed: int) -> np.ndarray:
    orm = arr[..., :3].astype(np.float32).copy()
    n = orm.shape[0]
    low = _tile_noise(n, seed + 71, 4.0, 0.85)
    high = _tile_noise(n, seed + 97, 40.0, 0.9)
    rough = orm[..., 1] * g["rough_scale"] + g["rough_add"]
    rough += g["rough_noise"] * (low * 0.55 + high * 0.45 - 0.5)
    wet = _smoothstep(0.58, 0.86, low) * 0.30
    rough = rough * (1.0 - wet)
    orm[..., 1] = np.clip(rough, 0.05, 1.0)
    orm[..., 0] = np.clip(orm[..., 0] * g["ao_boost"], 0.0, 1.0)
    orm[..., 2] = np.clip(orm[..., 2] * g["metal_scale"], 0.0, 1.0)
    return orm


# ---------------------------------------------------------------------------
# deterministic procedural detail passes (applied after grading)
# ---------------------------------------------------------------------------

def _normal_from_height(height: np.ndarray, strength: float) -> Tuple[np.ndarray, np.ndarray]:
    gy, gx = np.gradient(height.astype(np.float64))
    nx = -gx * strength
    ny = gy * strength
    return nx.astype(np.float32), ny.astype(np.float32)


def _apply_normal_detail(normal: np.ndarray, dx: np.ndarray, dy: np.ndarray) -> np.ndarray:
    n = normal[..., :3].astype(np.float32) * 2.0 - 1.0
    n[..., 0] += dx
    n[..., 1] += dy
    length = np.sqrt(np.maximum((n * n).sum(axis=-1, keepdims=True), 1e-6))
    n = n / length
    out = np.ones_like(normal)
    out[..., :3] = n * 0.5 + 0.5
    return out


def _blend_col(albedo: np.ndarray, color: Tuple[float, float, float], mask: np.ndarray, strength: float = 1.0) -> None:
    col = np.array(color, dtype=np.float32)
    m = np.clip(mask * strength, 0.0, 1.0)[..., None]
    albedo[..., :3] = albedo[..., :3] * (1.0 - m) + col * m


def _detail_burlap(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    rng = np.random.default_rng(seed + 701)
    n_threads = 96
    u = (np.arange(w, dtype=np.float64) + 0.5) / w
    v = (np.arange(h, dtype=np.float64) + 0.5) / h
    U, V = np.meshgrid(u * n_threads, v * n_threads)
    iu = np.floor(U).astype(np.int64)
    iv = np.floor(V).astype(np.int64)
    fu = U - iu - 0.5
    fv = V - iv - 0.5
    tu = rng.uniform(0.72, 1.28, size=n_threads)
    tv = rng.uniform(0.72, 1.28, size=n_threads)
    # plain weave: each warp thread rises/falls over alternating weft threads
    warp_ridge = np.exp(-0.5 * (fu / 0.34) ** 2) * tu[iu % n_threads]
    weft_ridge = np.exp(-0.5 * (fv / 0.34) ** 2) * tv[iv % n_threads]
    warp_phase = 0.5 + 0.5 * np.cos(2.0 * np.pi * (V + 0.5 * (iu % 2)))
    weft_phase = 0.5 + 0.5 * np.cos(2.0 * np.pi * (U + 0.5 * (iv % 2)))
    warp_h = warp_ridge * (0.28 + 0.72 * warp_phase)
    weft_h = weft_ridge * (0.28 + 0.72 * weft_phase)
    height = np.maximum(warp_h, weft_h)
    slub = _tile_noise(h, seed + 711, 26.0, 0.9)
    fiber = _tile_noise(h, seed + 733, 150.0, 0.85)
    crease = _tile_noise(h, seed + 747, 4.2, 0.9)
    height = height * (0.78 + 0.42 * slub) + 0.14 * fiber
    height = height / max(float(height.max()), 1e-6)
    # sparse sewn repair patches: rows of pale darker stitches with raised thread
    stitch_mask = np.zeros((h, w), dtype=np.float32)
    stitch_dark = np.zeros((h, w), dtype=np.float32)
    for k in range(4):
        x0 = int(rng.integers(0, w))
        y0 = int(rng.integers(0, h))
        horiz = bool(rng.random() < 0.5)
        total = int(rng.integers(34, 86))
        dash = int(rng.integers(4, 8))
        gap = int(rng.integers(4, 8))
        thick = int(rng.integers(2, 4))
        ang_jit = rng.uniform(-0.18, 0.18)
        pos = 0.0
        while pos < total:
            for s in range(dash):
                t = pos + s
                x = x0 + (t if horiz else t * ang_jit)
                y = y0 + (t * ang_jit if horiz else t)
                xi = int(x) % w
                yi = int(y) % h
                for ty in range(-thick // 2, thick // 2 + 1):
                    for tx in range(-thick // 2, thick // 2 + 1):
                        xx = (xi + (tx if horiz else 0)) % w
                        yy = (yi + (ty if not horiz else 0)) % h
                        stitch_mask[yy, xx] = 1.0
                        stitch_dark[yy, xx] = 1.0
            pos += dash + gap
    height = np.clip(height * 0.86 + crease * 0.14 + stitch_mask * 0.22, 0.0, 1.0)
    dx, dy = _normal_from_height(height, 11.0)
    merged = _apply_normal_detail(normal, dx, dy)
    normal[...] = merged
    # albedo: weave shading, raised-thread highlight, slub colour, seam stitches
    weave_shade = 0.82 + 0.28 * height
    albedo[..., :3] *= weave_shade[..., None]
    warm = np.array([1.04, 1.0, 0.92], dtype=np.float32)
    albedo[..., :3] = albedo[..., :3] * (1.0 + 0.10 * (slub[..., None] - 0.5)) * warm
    _blend_col(albedo, (0.30, 0.25, 0.18), stitch_dark, 0.70)
    # darker gaps between threads
    gap_mask = 1.0 - np.clip(height * 1.15, 0.0, 1.0)
    albedo[..., :3] *= (1.0 - 0.14 * gap_mask[..., None])
    # ORM: occlusion in weave gaps, roughness variation on raised fibres
    orm[..., 0] = np.clip(orm[..., 0] * (0.80 + 0.24 * np.clip(height, 0.0, 1.0)), 0.0, 1.0)
    orm[..., 1] = np.clip(orm[..., 1] + (0.5 - height) * 0.16 - stitch_mask * 0.05, 0.05, 1.0)


def _detail_corrugated(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    streaks = _aniso_noise(h, seed + 811, 30.0, 1.6, axis="v")
    blotch = _tile_noise(h, seed + 823, 5.0, 0.9)
    rust = _smoothstep(0.48, 0.78, streaks * 0.72 + blotch * 0.38)
    _blend_col(albedo, (0.47, 0.28, 0.15), rust, 0.46)
    albedo[..., :3] *= (1.0 - 0.22 * rust[..., None])
    orm[..., 1] = np.clip(orm[..., 1] + 0.20 * rust, 0.05, 1.0)
    orm[..., 2] = np.clip(orm[..., 2] * (1.0 - 0.65 * rust), 0.0, 1.0)
    # subtle dent/buckle normal ripples
    ripple = _tile_noise(h, seed + 839, 7.0, 0.9)
    dx, dy = _normal_from_height(ripple, 5.0)
    normal[...] = _apply_normal_detail(normal, dx, dy)


def _detail_steel(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    streaks = _aniso_noise(h, seed + 911, 24.0, 1.3, axis="v")
    blotch = _tile_noise(h, seed + 919, 9.0, 0.9)
    rust = _smoothstep(0.50, 0.82, streaks * 0.65 + blotch * 0.45)
    _blend_col(albedo, (0.41, 0.33, 0.25), rust, 0.30)
    albedo[..., :3] *= (1.0 - 0.12 * rust[..., None])
    orm[..., 1] = np.clip(orm[..., 1] + 0.14 * rust, 0.05, 1.0)
    orm[..., 2] = np.clip(orm[..., 2] * (1.0 - 0.50 * rust), 0.0, 1.0)
    dx, dy = _normal_from_height(_tile_noise(h, seed + 929, 34.0, 0.9), 4.0)
    normal[...] = _apply_normal_detail(normal, dx, dy)


def _detail_timber(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    grain = _aniso_noise(h, seed + 1011, 42.0, 2.2, axis="u")
    damp = _aniso_noise(h, seed + 1019, 16.0, 1.1, axis="v")
    albedo[..., :3] *= (0.90 + 0.18 * grain[..., None])
    damp_mask = _smoothstep(0.56, 0.86, damp)
    _blend_col(albedo, (0.29, 0.26, 0.21), damp_mask, 0.26)
    orm[..., 1] = np.clip(orm[..., 1] - 0.10 * damp_mask + 0.04 * (grain - 0.5), 0.05, 1.0)
    dx, dy = _normal_from_height(grain, 3.5)
    normal[...] = _apply_normal_detail(normal, dx, dy)


def _detail_masonry(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    soot = _aniso_noise(h, seed + 1111, 9.0, 1.0, axis="v")
    salt = _tile_noise(h, seed + 1123, 12.0, 0.9)
    mask = _smoothstep(0.55, 0.86, soot * 0.65 + salt * 0.35)
    _blend_col(albedo, (0.30, 0.27, 0.24), mask, 0.28)
    pale = _smoothstep(0.68, 0.94, salt) * (1.0 - mask)
    _blend_col(albedo, (0.62, 0.58, 0.50), pale, 0.22)
    # slight mortar recess shading
    lum = albedo[..., :3].mean(axis=-1)
    edge = np.abs(np.gradient(lum)[0]) + np.abs(np.gradient(lum)[1])
    edge = np.clip(edge * 4.0, 0.0, 1.0)
    albedo[..., :3] *= (1.0 - 0.18 * edge[..., None])


def _detail_plaster(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    damp = _aniso_noise(h, seed + 1211, 13.0, 1.1, axis="v")
    moss = _tile_noise(h, seed + 1217, 7.0, 0.9)
    mask = _smoothstep(0.56, 0.88, damp * 0.6 + moss * 0.45)
    _blend_col(albedo, (0.36, 0.34, 0.29), mask, 0.30)
    albedo[..., :3] *= (0.90 + 0.16 * _tile_noise(h, seed + 1223, 18.0, 0.9)[..., None])
    silt = _smoothstep(0.62, 0.92, _aniso_noise(h, seed + 1229, 9.0, 0.9, axis="v"))
    _blend_col(albedo, (0.40, 0.37, 0.31), silt, 0.20)
    dx, dy = _normal_from_height(_tile_noise(h, seed + 1231, 44.0, 0.85), 4.0)
    normal[...] = _apply_normal_detail(normal, dx, dy)


def _detail_bark(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    ridge = _aniso_noise(h, seed + 1311, 30.0, 1.0, axis="v")
    lum = albedo[..., :3].mean(axis=-1, keepdims=True)
    albedo[..., :3] = albedo[..., :3] * (0.80 + 0.32 * ridge[..., None]) + (lum - lum.mean()) * 0.10
    orm[..., 0] = np.clip(orm[..., 0] * (0.82 + 0.18 * ridge), 0.0, 1.0)


def _detail_concrete(albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> None:
    h, w = albedo.shape[:2]
    streak = _aniso_noise(h, seed + 1411, 12.0, 0.9, axis="v")
    mask = _smoothstep(0.52, 0.84, streak)
    _blend_col(albedo, (0.32, 0.32, 0.28), mask, 0.30)
    orm[..., 1] = np.clip(orm[..., 1] - 0.08 * mask, 0.05, 1.0)


def _apply_detail(name: str, albedo: np.ndarray, orm: np.ndarray, normal: np.ndarray, seed: int) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    if name == "burlap_weave":
        _detail_burlap(albedo, orm, normal, seed)
    elif name == "corrugated_rust":
        _detail_corrugated(albedo, orm, normal, seed)
    elif name == "steel_rust":
        _detail_steel(albedo, orm, normal, seed)
    elif name == "timber_wear":
        _detail_timber(albedo, orm, normal, seed)
    elif name == "masonry_wear":
        _detail_masonry(albedo, orm, normal, seed)
    elif name == "plaster_wear":
        _detail_plaster(albedo, orm, normal, seed)
    elif name == "bark_wear":
        _detail_bark(albedo, orm, normal, seed)
    elif name == "concrete_wear":
        _detail_concrete(albedo, orm, normal, seed)
    return albedo, orm, normal


def process_materials(
    out_dir: Path,
    source_meta: Dict[str, Dict],
    material_names: List[str] | None = None,
    force: bool = False,
) -> Dict[str, Dict]:
    """Grade cached CC0 maps into committed albedo/normal/ORM JPGs."""
    tex_dir = out_dir / "textures"
    tex_dir.mkdir(parents=True, exist_ok=True)
    result: Dict[str, Dict] = {}
    for idx, name in enumerate(material_names or list(MATERIAL_DEFS)):
        mdef = MATERIAL_DEFS[name]
        grade = mdef["grade"]
        detail = mdef.get("detail")
        src_dir = Path(source_meta[name]["cache_dir"])
        albedo_path = tex_dir / f"{name}_albedo.jpg"
        normal_path = tex_dir / f"{name}_normal.jpg"
        orm_path = tex_dir / f"{name}_orm.jpg"
        seed = 1000 + idx * 131
        if force or not (albedo_path.exists() and normal_path.exists() and orm_path.exists()):
            diff = _read_image(src_dir / "diff.jpg")
            graded = _grade_albedo(diff, grade, seed)
            arm = _read_image(src_dir / "arm.jpg")
            orm = _grade_orm(arm, grade, seed)
            if detail:
                nor = _read_image(src_dir / "nor_gl.jpg", non_color=True)
                nor = np.clip(nor, 0.0, 1.0)
                graded, orm, nor = _apply_detail(detail, graded, orm, nor, seed)
                _write_jpg(graded, albedo_path)
                _write_jpg(orm, orm_path)
                _write_jpg(nor, normal_path)
            else:
                _write_jpg(graded, albedo_path)
                shutil.copyfile(src_dir / "nor_gl.jpg", normal_path)
                _write_jpg(orm, orm_path)
        entry = dict(source_meta[name])
        entry.pop("cache_dir", None)
        entry.update({
            "material": name,
            "label": mdef["label"],
            "tile_m": mdef["tile_m"],
            "double_sided": mdef["double_sided"],
            "detail_pass": detail or "none",
            "grading": {k: v for k, v in grade.items()},
            "outputs": {
                "albedo": {
                    "file": f"textures/{name}_albedo.jpg",
                    "sha256": _sha256(albedo_path),
                    "bytes": albedo_path.stat().st_size,
                    "note": "sRGB graded CC0 albedo (+ deterministic procedural detail pass)",
                },
                "normal": {
                    "file": f"textures/{name}_normal.jpg",
                    "sha256": _sha256(normal_path),
                    "bytes": normal_path.stat().st_size,
                    "note": NORMAL_DETAIL_NOTE,
                },
                "orm": {
                    "file": f"textures/{name}_orm.jpg",
                    "sha256": _sha256(orm_path),
                    "bytes": orm_path.stat().st_size,
                    "note": "R=AO, G=Roughness (wetness adjusted), B=Metallic (+ deterministic detail pass)",
                },
            },
        })
        result[name] = entry
    return result
