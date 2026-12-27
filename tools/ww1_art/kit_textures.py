"""CC0 texture sourcing and grading for the WW1 trench kit.

Runs inside Blender 4.2 LTS Python (uses bpy for image IO and numpy for
grading). Source downloads are cached outside the repository; only graded
albedo/normal/ORM maps are written to the asset folder.
"""

from __future__ import annotations

import hashlib
import json
import os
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
MATERIAL_DEFS: Dict[str, Dict] = {
    "timber": {
        "label": "Weathered oak / trench timber",
        "source_id": "weathered_brown_planks",
        "tile_m": 1.0,
        "double_sided": False,
        "board_mode": True,
        "plank_bands": 12,
        "grade": {
            "desat": 0.26, "contrast": 1.05, "pivot": 0.42,
            "gain": (1.06, 1.00, 0.88), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.52, 0.45, 0.36), "grime": 0.20,
            "damp_color": (0.38, 0.34, 0.27), "damp": 0.13,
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
        "grade": {
            "desat": 0.32, "contrast": 1.08, "pivot": 0.45,
            "gain": (0.86, 0.80, 0.70), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.50, 0.44, 0.36), "grime": 0.22,
            "damp_color": (0.34, 0.31, 0.27), "damp": 0.14,
            "rough_scale": 0.84, "rough_add": 0.02, "rough_noise": 0.14,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "burlap": {
        "label": "Mud-stained hessian / sandbag canvas",
        "source_id": "hessian_380",
        "tile_m": 0.45,
        "double_sided": False,
        "board_mode": False,
        "grade": {
            "desat": 0.50, "contrast": 1.08, "pivot": 0.45,
            "gain": (0.46, 0.42, 0.33), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.42, 0.37, 0.30), "grime": 0.42,
            "damp_color": (0.30, 0.27, 0.22), "damp": 0.26,
            "rough_scale": 1.0, "rough_add": 0.05, "rough_noise": 0.12,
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
        "grade": {
            "desat": 0.36, "contrast": 1.06, "pivot": 0.42,
            "gain": (0.78, 0.70, 0.63), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.46, 0.41, 0.35), "grime": 0.28,
            "damp_color": (0.34, 0.31, 0.27), "damp": 0.18,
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
        "grade": {
            "desat": 0.42, "contrast": 1.10, "pivot": 0.42,
            "gain": (1.04, 1.01, 0.93), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.50, 0.46, 0.39), "grime": 0.18,
            "damp_color": (0.38, 0.36, 0.31), "damp": 0.14,
            "rough_scale": 1.0, "rough_add": 0.03, "rough_noise": 0.12,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "steel": {
        "label": "Parkerized and rusted steel (wire, pickets, cans, helmet)",
        "source_id": "rusty_metal_02",
        "tile_m": 0.5,
        "double_sided": False,
        "board_mode": False,
        "grade": {
            "desat": 0.34, "contrast": 1.14, "pivot": 0.46,
            "gain": (0.50, 0.47, 0.42), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.32, 0.29, 0.25), "grime": 0.22,
            "damp_color": (0.24, 0.23, 0.21), "damp": 0.14,
            "rough_scale": 0.92, "rough_add": 0.04, "rough_noise": 0.14,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
    "bark": {
        "label": "Shattered orchard bark (mossy brown-grey)",
        "source_id": "bark_brown_02",
        "tile_m": 0.8,
        "double_sided": False,
        "board_mode": False,
        "grade": {
            "desat": 0.30, "contrast": 1.09, "pivot": 0.40,
            "gain": (0.92, 0.86, 0.74), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.46, 0.42, 0.35), "grime": 0.16,
            "damp_color": (0.32, 0.30, 0.25), "damp": 0.14,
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
        "grade": {
            "desat": 0.28, "contrast": 1.08, "pivot": 0.45,
            "gain": (0.90, 0.88, 0.80), "lift": (0.0, 0.0, 0.0),
            "grime_color": (0.46, 0.44, 0.38), "grime": 0.32,
            "damp_color": (0.32, 0.32, 0.28), "damp": 0.22,
            "rough_scale": 1.0, "rough_add": 0.04, "rough_noise": 0.14,
            "metal_scale": 1.0, "ao_boost": 1.0,
        },
    },
}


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


def fetch_sources(cache_root: Path, material_names: List[str] | None = None) -> Dict[str, Dict]:
    """Download 1K CC0 source maps into the external cache and return metadata."""
    cache_root.mkdir(parents=True, exist_ok=True)
    meta: Dict[str, Dict] = {}
    schema_cache: Dict[str, Tuple[Dict, Dict]] = {}
    for name in material_names or list(MATERIAL_DEFS):
        mdef = MATERIAL_DEFS[name]
        sid = mdef["source_id"]
        if sid not in schema_cache:
            schema_cache[sid] = (
                _http_json(f"{PH_API}/info/{sid}"),
                _http_json(f"{PH_API}/files/{sid}"),
            )
        info, files = schema_cache[sid]
        src_dir = cache_root / sid
        src_dir.mkdir(parents=True, exist_ok=True)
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
        meta[name] = {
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
            "cache_dir": str(src_dir),
        }
    return meta


def _read_image(path: Path) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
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
        src_dir = Path(source_meta[name]["cache_dir"])
        albedo_path = tex_dir / f"{name}_albedo.jpg"
        normal_path = tex_dir / f"{name}_normal.jpg"
        orm_path = tex_dir / f"{name}_orm.jpg"
        seed = 1000 + idx * 131
        if force or not albedo_path.exists():
            diff = _read_image(src_dir / "diff.jpg")
            graded = _grade_albedo(diff, grade, seed)
            _write_jpg(graded, albedo_path)
        if force or not normal_path.exists():
            shutil.copyfile(src_dir / "nor_gl.jpg", normal_path)
        if force or not orm_path.exists():
            arm = _read_image(src_dir / "arm.jpg")
            orm = _grade_orm(arm, grade, seed)
            _write_jpg(orm, orm_path)
        entry = dict(source_meta[name])
        entry.pop("cache_dir", None)
        entry.update({
            "material": name,
            "label": mdef["label"],
            "tile_m": mdef["tile_m"],
            "double_sided": mdef["double_sided"],
            "grading": {k: v for k, v in grade.items()},
            "outputs": {
                "albedo": {
                    "file": f"textures/{name}_albedo.jpg",
                    "sha256": _sha256(albedo_path),
                    "bytes": albedo_path.stat().st_size,
                },
                "normal": {
                    "file": f"textures/{name}_normal.jpg",
                    "sha256": _sha256(normal_path),
                    "bytes": normal_path.stat().st_size,
                    "note": "OpenGL (+Y) tangent-space normal, copied from CC0 source without grading",
                },
                "orm": {
                    "file": f"textures/{name}_orm.jpg",
                    "sha256": _sha256(orm_path),
                    "bytes": orm_path.stat().st_size,
                    "note": "R=AO, G=Roughness (wetness adjusted), B=Metallic",
                },
            },
        })
        result[name] = entry
    return result
