"""Verify the WW1 look-dev terrain patch, shaders, provenance and determinism.

Checks (stdlib only, runs from the repo root or anywhere):
  1. compiled terrain files exist with the expected schemas and sizes
  2. 16-bit 0.5 m heightfield parity fixtures reproduce the committed raster
  3. trench cross-section metrics meet the WW1 standards ranges
  4. meshes parse, match metadata triangle counts and keep shadow triangles <= 250k
  5. terrain shader stays <= 8 texture fetches with no procedural fbm/hash noise,
     is opaque single-material and covers 8 material layers (4 hero + 4 secondary)
  6. provenance manifest/output hashes are consistent and CC0-only
  7. regenerating the terrain with build_terrain.py into a temp dir is byte-identical

Usage:
    python tools/ww1_art/verify_terrain.py
    python tools/ww1_art/verify_terrain.py --skip-rebuild
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Dict, List

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
TERRAIN_DIR = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "terrain"
TERRAIN_SHADER = REPO_ROOT / "game" / "shaders" / "ww1" / "terrain_ww1.gdshader"
WATER_SHADER = REPO_ROOT / "game" / "shaders" / "ww1" / "water_puddle.gdshader"
PREFIX = "terrain_patch_128m"

MAX_TERRAIN_BYTES = 80 * 1024 * 1024
MAX_SHADER_FETCHES = 8
SHADOW_TRI_BUDGET = 250_000
TERRAIN_TRI_TYPICAL = 150_000


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _png_size(path: Path) -> tuple[int, int]:
    header = path.read_bytes()[:24]
    if header[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path.name} is not a PNG")
    width, height = struct.unpack(">II", header[16:24])
    return width, height


def _mesh_counts(path: Path, magic: bytes) -> tuple[int, int]:
    data = path.read_bytes()
    if data[:4] != magic:
        raise ValueError(f"{path.name}: bad magic {data[:4]!r}")
    vcount, icount = struct.unpack_from("<II", data, 4)
    color_bytes = vcount * 16 if magic == b"JTM1" else 0
    expected = 12 + vcount * 12 + vcount * 12 + color_bytes + icount * 4
    if len(data) != expected:
        raise ValueError(f"{path.name}: size {len(data)} != expected {expected}")
    return vcount, icount


def _check(condition: bool, message: str, errors: List[str]) -> None:
    if not condition:
        errors.append(message)


def verify_static(errors: List[str]) -> Dict[str, Any]:
    info: Dict[str, Any] = {}
    meta_path = TERRAIN_DIR / f"{PREFIX}.meta.json"
    _check(meta_path.is_file(), "missing terrain meta.json", errors)
    if not meta_path.is_file():
        return info
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    _check(meta.get("schema") == "janus-ww1-terrain-patch-v1", "bad terrain meta schema", errors)
    _check(meta.get("patch_size_m") == 128.0, "patch must be 128 m", errors)
    _check(meta.get("height_cell_m") == 0.5, "height resolution must be 0.5 m", errors)
    _check(meta.get("height_bits") == 16, "heightfield must be 16-bit", errors)
    n = int(meta.get("height_samples", 0))
    _check(n == 257, f"expected 257 height samples, got {n}", errors)

    # --- heightfield + fixtures ---
    hbin = TERRAIN_DIR / f"{PREFIX}.height16.bin"
    _check(hbin.is_file() and hbin.stat().st_size == 257 * 257 * 2, "height16.bin size mismatch", errors)
    q = list(struct.unpack(f"<{257 * 257}H", hbin.read_bytes())) if hbin.is_file() else []
    min_h = float(meta.get("height_min_m", -4.0))
    max_h = float(meta.get("height_max_m", 6.0))

    def deq(v: int) -> float:
        return min_h + (v / 65535.0) * (max_h - min_h)

    fixtures = json.loads((TERRAIN_DIR / f"{PREFIX}.fixtures.json").read_text(encoding="utf-8"))
    _check(len(fixtures.get("samples", [])) >= 64, "too few parity fixtures", errors)
    for sample in fixtures.get("samples", []):
        x = float(sample["x"])
        z = float(sample["z"])
        if "q" in sample:
            ix = int(round((x + 64.0) / 0.5))
            iz = int(round((z + 64.0) / 0.5))
            actual = q[iz * 257 + ix]
            _check(actual == int(sample["q"]), f"fixture mismatch at ({x},{z}): {actual} != {sample['q']}", errors)
        else:
            fx = (x + 64.0) / 0.5
            fz = (z + 64.0) / 0.5
            ix = max(0, min(255, int(fx)))
            iz = max(0, min(255, int(fz)))
            tx = fx - ix
            tz = fz - iz
            v00 = deq(q[iz * 257 + ix])
            v10 = deq(q[iz * 257 + ix + 1])
            v01 = deq(q[(iz + 1) * 257 + ix])
            v11 = deq(q[(iz + 1) * 257 + ix + 1])
            bil = (v00 * (1 - tx) + v10 * tx) * (1 - tz) + (v01 * (1 - tx) + v11 * tx) * tz
            _check(abs(bil - float(sample["bilinear_h"])) < 1e-3, f"bilinear fixture mismatch at ({x},{z})", errors)

    # --- trench metrics ---
    trench = meta.get("trench", {})
    measured = trench.get("measured", {})
    design = measured.get("design", {})
    grid = measured.get("grid_sampled", {})
    _check(2.1 <= float(design.get("bay_depth_m", 0)) <= 2.5, "bay depth outside 2.1-2.5 m", errors)
    _check(1.1 <= float(design.get("bay_floor_width_m", 0)) <= 1.3, "bay floor width outside 1.1-1.3 m", errors)
    _check(0.0 < float(design.get("fire_step_height_m", 9)) <= 0.34, "fire step must be <= 0.34 m", errors)
    _check(5.0 <= float(design.get("traverse_interval_m", 0)) <= 7.0, "traverse interval outside 5-7 m", errors)
    _check(float(design.get("parapet_height_m", 0)) > 0.0, "parapet height missing", errors)
    _check(float(design.get("parados_height_m", 0)) > 0.0, "parados height missing", errors)
    _check(2.0 <= float(design.get("comm_depth_m", 0)) <= 2.4, "communication trench depth out of range", errors)
    _check(2.1 <= float(grid.get("bay_depth_m", 0)) <= 2.5, "grid-sampled bay depth outside 2.1-2.5 m", errors)
    _check(float(grid.get("flat_floor_span_m", 0)) >= 1.0, "grid-sampled flat floor narrower than 1.0 m", errors)
    _check(0.25 <= float(grid.get("fire_step_tread_rise_m", 0)) <= 0.34, "grid-sampled fire step outside 0.25-0.34 m", errors)

    # --- meshes + triangle budgets ---
    verts = meta.get("vertices", {})
    mesh_v, mesh_i = _mesh_counts(TERRAIN_DIR / f"{PREFIX}.mesh.bin", b"JTM1")
    strip_v, strip_i = _mesh_counts(TERRAIN_DIR / f"{PREFIX}.strip.bin", b"JTM1")
    apron_v, apron_i = _mesh_counts(TERRAIN_DIR / f"{PREFIX}.apron.bin", b"JTM1")
    shadow_v, shadow_i = _mesh_counts(TERRAIN_DIR / f"{PREFIX}.shadow.bin", b"JTM1")
    water_v, water_i = _mesh_counts(TERRAIN_DIR / f"{PREFIX}.water.bin", b"JTW1")
    _check(mesh_i // 3 == int(verts.get("terrain_tris", -1)), "terrain mesh triangle count mismatch", errors)
    _check(strip_i // 3 == int(verts.get("strip_tris", -1)), "strip mesh triangle count mismatch", errors)
    _check(shadow_i // 3 == int(verts.get("shadow_proxy_tris", -1)), "shadow proxy triangle count mismatch", errors)
    _check(water_i // 3 == int(verts.get("water_tris", -1)), "water mesh triangle count mismatch", errors)
    _check(mesh_i // 3 <= TERRAIN_TRI_TYPICAL, f"terrain mesh {mesh_i // 3} tris exceeds typical {TERRAIN_TRI_TYPICAL}", errors)
    shadow_tris = (shadow_i // 3 + strip_i // 3) * 2  # 2 shadow splits
    _check(shadow_tris <= SHADOW_TRI_BUDGET, f"shadow triangles {shadow_tris} exceed {SHADOW_TRI_BUDGET}", errors)
    water_tris = water_i // 3
    info.update(
        {
            "terrain_tris": mesh_i // 3,
            "strip_tris": strip_i // 3,
            "apron_tris": apron_i // 3,
            "shadow_proxy_tris": shadow_i // 3,
            "shadow_tris_est_2_splits": shadow_tris,
            "water_tris": water_tris,
            "terrain_verts": mesh_v,
            "strip_verts": strip_v,
            "apron_verts": apron_v,
            "shadow_verts": shadow_v,
            "water_verts": water_v,
        }
    )

    # --- raw control textures ---
    for name, expected in (
        (f"{PREFIX}.splat_hero.bin", 512 * 512 * 4),
        (f"{PREFIX}.splat_extra.bin", 512 * 512 * 4),
        (f"{PREFIX}.noise.bin", 512 * 512 * 4),
    ):
        path = TERRAIN_DIR / name
        _check(path.is_file() and path.stat().st_size == expected, f"{name} size mismatch", errors)
    for name in ("hero_albedo_rough.png", "hero_normal_height_ao.png", "sec_albedo_rough.png"):
        path = TERRAIN_DIR / name
        _check(path.is_file(), f"missing atlas {name}", errors)
        if path.is_file():
            w, h = _png_size(path)
            _check(w <= 2048 and h <= 2048 and w == h == 2048, f"{name} must be a 2048 px atlas", errors)
    hdr = TERRAIN_DIR / "sky_overcast_soil_2k.hdr"
    _check(hdr.is_file() and hdr.stat().st_size > 100_000, "missing overcast HDRI", errors)

    # --- terrain shader structural budget ---
    text = TERRAIN_SHADER.read_text(encoding="utf-8")
    code = "\n".join(line.split("//", 1)[0] for line in text.splitlines())
    fetches = len(re.findall(r"\btexture(?:Grad|Lod)?\s*\(", code))
    _check(fetches <= MAX_SHADER_FETCHES, f"terrain shader has {fetches} texture fetches (max {MAX_SHADER_FETCHES})", errors)
    _check(len(re.findall(r"uniform\s+sampler2D\b", code)) <= MAX_SHADER_FETCHES, "too many terrain sampler uniforms", errors)
    for banned in ("fbm", "value_noise", "hash21", "hash31", "rand("):
        _check(banned not in code, f"terrain shader contains banned procedural noise symbol {banned!r}", errors)
    _check("blend_mix" in code and "depth_draw_opaque" in code, "terrain shader must be opaque blend_mix/depth_draw_opaque", errors)
    _check("discard" not in code, "terrain shader must not alpha/discard", errors)
    _check("height_blend" in code and "mix(alb_a.rgb, alb_b.rgb, tb)" in code, "terrain shader height blending missing", errors)
    _check(WATER_SHADER.is_file(), "missing separate water shader", errors)
    water_text = WATER_SHADER.read_text(encoding="utf-8")
    _check("hint_depth_texture" in water_text and "ALPHA" in water_text, "water shader must depth-fade shorelines", errors)
    _check("ssao_enabled = false" in (REPO_ROOT / "lookdev" / "trench_bay_lab.gd").read_text(encoding="utf-8"), "lab must keep SSAO off", errors)
    info["terrain_shader_fetches"] = fetches
    info["terrain_sampler_uniforms"] = len(re.findall(r"uniform\s+sampler2D\b", code))

    # --- provenance manifest ---
    manifest_path = TERRAIN_DIR / "manifest.json"
    _check(manifest_path.is_file(), "missing terrain manifest.json", errors)
    if manifest_path.is_file():
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        layers = manifest.get("layers", [])
        hero = [l for l in layers if l.get("role") == "hero"]
        secondary = [l for l in layers if l.get("role") == "secondary"]
        _check(len(hero) == 4, "expected 4 hero material layers", errors)
        _check(len(secondary) == 4, "expected 4 secondary material layers", errors)
        _check(8 <= len(layers) <= 10, "total material layers must be 8-10", errors)
        _check(len({l.get("atlas_cell") for l in hero}) == 4, "hero atlas cells must be unique", errors)
        for layer in layers:
            _check(layer.get("license") == "CC0-1.0", f"layer {layer.get('id')} is not CC0-1.0", errors)
            _check(bool(layer.get("source_page", "").startswith("https://")), f"layer {layer.get('id')} missing source URL", errors)
            _check(len(layer.get("authors", [])) > 0, f"layer {layer.get('id')} missing author", errors)
            for f in layer.get("fetched_files", []):
                _check(len(f.get("sha256", "")) == 64 and bool(f.get("url")), f"layer {layer.get('id')} file provenance incomplete", errors)
        sky = manifest.get("sky", {})
        _check(sky.get("license") == "CC0-1.0" and bool(sky.get("authors")), "sky provenance incomplete", errors)
        _check(sky.get("output_file") == "sky_overcast_soil_2k.hdr", "sky output filename mismatch", errors)
        outputs = manifest.get("outputs", [])
        listed = {o["file"] for o in outputs}
        for o in outputs:
            path = TERRAIN_DIR / o["file"]
            _check(path.is_file(), f"manifest output missing: {o['file']}", errors)
            if path.is_file():
                _check(path.stat().st_size == int(o["bytes"]), f"manifest size mismatch: {o['file']}", errors)
                _check(_sha256(path) == o["sha256"], f"manifest sha256 mismatch: {o['file']}", errors)
        for required in (
            f"{PREFIX}.height16.bin",
            f"{PREFIX}.mesh.bin",
            f"{PREFIX}.strip.bin",
            f"{PREFIX}.apron.bin",
            f"{PREFIX}.shadow.bin",
            f"{PREFIX}.water.bin",
            f"{PREFIX}.splat_hero.bin",
            f"{PREFIX}.splat_extra.bin",
            f"{PREFIX}.noise.bin",
            "hero_albedo_rough.png",
            "hero_normal_height_ao.png",
            "sec_albedo_rough.png",
            "sky_overcast_soil_2k.hdr",
        ):
            _check(required in listed, f"manifest outputs missing {required}", errors)
        _check((TERRAIN_DIR / "PROVENANCE.md").is_file(), "missing PROVENANCE.md", errors)
        info["layers"] = len(layers)
        info["sources"] = sorted({l.get("asset_id", "") for l in layers} | {sky.get("id", "")})

    total_bytes = sum(p.stat().st_size for p in TERRAIN_DIR.iterdir() if p.is_file())
    _check(total_bytes <= MAX_TERRAIN_BYTES, f"terrain directory {total_bytes} bytes exceeds {MAX_TERRAIN_BYTES}", errors)
    info["terrain_dir_bytes"] = total_bytes
    info["meta"] = meta
    return info


def verify_determinism(errors: List[str]) -> bool:
    generated = sorted(
        p.name
        for p in TERRAIN_DIR.iterdir()
        if p.is_file() and p.name not in {"manifest.json", "PROVENANCE.md"} and p.name.startswith(("terrain_patch_128m.", "hero_", "sec_", "sky_"))
    )
    with tempfile.TemporaryDirectory(prefix="janus_ww1_terrain_verify_") as tmp:
        out_dir = Path(tmp)
        result = subprocess.run(
            [sys.executable, str(SCRIPT_DIR / "build_terrain.py"), "--out", str(out_dir)],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            timeout=600,
        )
        if result.returncode != 0:
            errors.append(f"deterministic rebuild failed: {result.stderr.strip() or result.stdout.strip()}")
            return False
        for name in generated:
            if not name.startswith("terrain_patch_128m."):
                continue
            built = out_dir / name
            if not built.is_file():
                errors.append(f"rebuild missing {name}")
                continue
            committed = TERRAIN_DIR / name
            if built.read_bytes() != committed.read_bytes():
                errors.append(f"rebuild differs from committed file: {name}")
    return True


def main(argv: List[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify WW1 look-dev terrain assets, shaders and provenance.")
    parser.add_argument("--skip-rebuild", action="store_true", help="skip the deterministic regeneration check")
    args = parser.parse_args(argv)
    errors: List[str] = []
    info = verify_static(errors)
    if not args.skip_rebuild:
        verify_determinism(errors)
    if errors:
        print("FAIL terrain verification:")
        for error in errors:
            print(f"  - {error}")
        return 1
    meta = info.get("meta", {})
    measured = meta.get("trench", {}).get("measured", {})
    design = measured.get("design", {})
    grid = measured.get("grid_sampled", {})
    print("PASS WW1 terrain look-dev verification")
    print(
        f"  heightfield: 257x257 16-bit @ 0.5 m, range {meta.get('height_actual_min_m')}..{meta.get('height_actual_max_m')} m, "
        f"craters {meta.get('craters', {}).get('hero_count')} hero + {meta.get('craters', {}).get('shell_hole_count')} shell holes"
    )
    print(
        f"  trench design: depth {design.get('bay_depth_m')} m, floor {design.get('bay_floor_width_m')} m, "
        f"fire step {design.get('fire_step_height_m')} m, parapet {design.get('parapet_height_m')} m, parados {design.get('parados_height_m')} m, "
        f"traverse interval {design.get('traverse_interval_m')} m"
    )
    print(
        f"  trench grid-sampled: depth {grid.get('bay_depth_m')} m, flat floor {grid.get('flat_floor_span_m')} m, "
        f"fire-step tread rise {grid.get('fire_step_tread_rise_m')} m"
    )
    print(
        f"  meshes: terrain {info.get('terrain_tris')} tris, strip {info.get('strip_tris')}, apron {info.get('apron_tris')}, "
        f"shadow proxy {info.get('shadow_proxy_tris')}, water {info.get('water_tris')}, shadow est {info.get('shadow_tris_est_2_splits')} tris (2 splits)"
    )
    print(
        f"  shader: {info.get('terrain_shader_fetches')} texture fetches, {info.get('terrain_sampler_uniforms')} samplers, "
        f"{info.get('layers')} material layers; terrain dir {info.get('terrain_dir_bytes', 0) / (1024 * 1024):.1f} MB"
    )
    print(f"  deterministic rebuild: {'skipped' if args.skip_rebuild else 'byte-identical'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
