"""Fetch CC0 WW1 terrain texture sources and write provenance files.

Development-only tool (stdlib only). Downloads the Poly Haven / ambientCG
source files named in ``terrain_sources.json`` into a local cache outside the
repository, optionally runs the Godot atlas packer, and writes
``manifest.json`` + ``PROVENANCE.md`` next to the generated terrain assets.

Usage:
    python tools/ww1_art/fetch_terrain_textures.py \
        --cache C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_tex_src \
        --godot C:/Users/Andrew/Documents/Godot_v4.8-stable_win64_console.exe
    python tools/ww1_art/fetch_terrain_textures.py --offline --out game/assets/eras/ww1/terrain
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path
from typing import Any, Dict, List, Optional

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
SPEC_PATH = SCRIPT_DIR / "terrain_sources.json"
DEFAULT_OUT = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "terrain"
PACK_SCRIPT = SCRIPT_DIR / "pack_terrain_atlases.gd"
USER_AGENT = "JanusLookDevTerrainFetcher/1.0 (+local dev tool)"


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _download(url: str, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.is_file() and target.stat().st_size > 0:
        return
    tmp = target.with_suffix(target.suffix + ".part")
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=180) as response, tmp.open("wb") as handle:
        shutil.copyfileobj(response, handle)
    tmp.replace(target)


def _fetch_json(url: str) -> Dict[str, Any]:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.loads(response.read().decode("utf-8"))


def _fetch_polyhaven_layer(cache: Path, layer: Dict[str, Any]) -> Dict[str, Any]:
    asset = layer["provider_id"]
    res = layer["source_resolution"]
    layer_dir = cache / "polyhaven" / asset
    files_api = _fetch_json(f"https://api.polyhaven.com/files/{asset}")
    info = _fetch_json(f"https://api.polyhaven.com/info/{asset}")
    maps: Dict[str, Any] = {}
    for role, (map_name, fmt) in layer["polyhaven_maps"].items():
        node = files_api[map_name][res][fmt]
        url = node["url"]
        filename = url.rsplit("/", 1)[-1]
        target = layer_dir / filename
        _download(url, target)
        maps[role] = {
            "path": target.as_posix(),
            "file": filename,
            "url": url,
            "bytes": target.stat().st_size,
            "sha256": _sha256_file(target),
        }
    return {
        "provider": "Poly Haven",
        "asset": asset,
        "name": info.get("name", asset),
        "authors": sorted(info.get("authors", {}).keys()) or ["Poly Haven contributors"],
        "files": maps,
    }


def _fetch_acg_layer(cache: Path, layer: Dict[str, Any]) -> Dict[str, Any]:
    asset = layer["provider_id"]
    layer_dir = cache / "ambientcg" / asset
    zip_path = layer_dir / f"{asset}_{layer['source_resolution']}-JPG.zip"
    _download(layer["acg_zip"], zip_path)
    maps: Dict[str, Any] = {}
    with zipfile.ZipFile(zip_path) as archive:
        for role, member in layer["acg_members"].items():
            target = layer_dir / member
            if not target.is_file():
                with archive.open(member) as src, target.open("wb") as dst:
                    shutil.copyfileobj(src, dst)
            maps[role] = {
                "path": target.as_posix(),
                "file": member,
                "url": f"{layer['acg_zip']}#{member}",
                "bytes": target.stat().st_size,
                "sha256": _sha256_file(target),
            }
    return {
        "provider": "ambientCG",
        "asset": asset,
        "name": f"ambientCG {asset}",
        "authors": ["ambientCG (Lennart Demes)"],
        "zip_bytes": zip_path.stat().st_size,
        "zip_sha256": _sha256_file(zip_path),
        "files": maps,
    }


def _fetch_sky(cache: Path, sky: Dict[str, Any], out_dir: Path) -> Dict[str, Any]:
    asset = sky["id"]
    files_api = _fetch_json(f"https://api.polyhaven.com/files/{asset}")
    info = _fetch_json(f"https://api.polyhaven.com/info/{asset}")
    node = files_api["hdri"][sky["resolution"]][sky["format"]]
    filename = node["url"].rsplit("/", 1)[-1]
    cached = cache / "polyhaven" / asset / filename
    _download(node["url"], cached)
    target = out_dir / sky["output_name"]
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(cached, target)
    return {
        "provider": "Poly Haven",
        "asset": asset,
        "name": info.get("name", asset),
        "authors": sorted(info.get("authors", {}).keys()) or ["Poly Haven contributors"],
        "url": node["url"],
        "cached_path": cached.as_posix(),
        "output_file": sky["output_name"],
        "bytes": target.stat().st_size,
        "sha256": _sha256_file(target),
    }


def fetch_all(spec: Dict[str, Any], cache: Path, out_dir: Path) -> Dict[str, Any]:
    cache.mkdir(parents=True, exist_ok=True)
    out_dir.mkdir(parents=True, exist_ok=True)
    report: Dict[str, Any] = {"schema": "janus-ww1-terrain-fetch-v1", "layers": {}, "sky": None}
    for layer in spec["layers"]:
        if layer["provider"] == "Poly Haven":
            report["layers"][layer["id"]] = _fetch_polyhaven_layer(cache, layer)
        elif layer["provider"] == "ambientCG":
            report["layers"][layer["id"]] = _fetch_acg_layer(cache, layer)
        else:
            raise ValueError(f"unsupported provider {layer['provider']!r}")
        entry = report["layers"][layer["id"]]
        entry["authors"] = entry["authors"]
        print(f"fetched {layer['id']}: {entry['asset']} ({entry['provider']})")
    report["sky"] = _fetch_sky(cache, spec["sky"], out_dir)
    print(f"fetched sky: {spec['sky']['id']}")
    report_path = cache / "fetch_report.json"
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return report


def run_pack(godot: str, cache: Path, out_dir: Path) -> None:
    cmd = [
        godot,
        "--headless",
        "--path",
        str(REPO_ROOT),
        "--script",
        str(PACK_SCRIPT),
        "--",
        f"--cache={cache.as_posix()}",
        f"--out={out_dir.as_posix()}",
    ]
    print(" ".join(cmd))
    result = subprocess.run(cmd, cwd=str(REPO_ROOT), text=True, capture_output=True, timeout=600)
    if result.stdout.strip():
        print(result.stdout.strip())
    if result.returncode != 0:
        sys.stderr.write(result.stderr)
        raise SystemExit(f"atlas pack failed with exit {result.returncode}")


def write_provenance(spec: Dict[str, Any], report: Dict[str, Any], out_dir: Path) -> None:
    layers: List[Dict[str, Any]] = []
    for layer in spec["layers"]:
        entry = report["layers"][layer["id"]]
        layers.append(
            {
                "id": layer["id"],
                "role": layer["role"],
                "atlas_cell": layer["slot"],
                "label": layer["label"],
                "provider": layer["provider"],
                "asset_id": layer["provider_id"],
                "source_page": layer["source_page"],
                "license": layer["license"],
                "source_resolution": layer["source_resolution"],
                "pack_tint": layer.get("pack_tint", [1.0, 1.0, 1.0]),
                "pack_desaturate": layer.get("pack_desaturate", 0.0),
                "authors": entry["authors"],
                "fetched_files": [
                    {
                        "role": role,
                        "file": info["file"],
                        "url": info["url"],
                        "bytes": info["bytes"],
                        "sha256": info["sha256"],
                    }
                    for role, info in entry["files"].items()
                ],
            }
        )
    outputs: List[Dict[str, Any]] = []
    for path in sorted(out_dir.iterdir()):
        if not path.is_file():
            continue
        if path.name in {"manifest.json", "PROVENANCE.md"}:
            continue
        if path.suffix in {".import", ".uid"}:
            continue
        outputs.append(
            {
                "file": path.name,
                "bytes": path.stat().st_size,
                "sha256": _sha256_file(path),
            }
        )
    sky = report["sky"]
    manifest = {
        "schema": "janus-ww1-terrain-assets-v1",
        "generated": "2026-12-27",
        "license_policy": "CC0-1.0",
        "pipeline": [
            "tools/ww1_art/terrain_sources.json",
            "tools/ww1_art/fetch_terrain_textures.py",
            "tools/ww1_art/pack_terrain_atlases.gd",
            "tools/ww1_art/build_terrain.py",
        ],
        "atlas": spec["atlas"],
        "atlas_layout": {
            "hero_albedo_rough.png": {
                "size_px": 2048,
                "format": "2x2 cells, RGBA8, sRGB RGB albedo + linear A roughness",
                "cells": ["wet_mud", "chalk_clay", "broken_earth", "residual_grass"],
            },
            "hero_normal_height_ao.png": {
                "size_px": 2048,
                "format": "2x2 cells, RGBA8 linear: RG OpenGL normal XY, B height, A AO",
                "cells": ["wet_mud", "chalk_clay", "broken_earth", "residual_grass"],
            },
            "sec_albedo_rough.png": {
                "size_px": 2048,
                "format": "2x2 cells, RGBA8, sRGB RGB albedo (baked AO) + linear A roughness",
                "cells": ["scorched_earth", "gravel_ballast", "brick_rubble", "clay_subsoil"],
            },
        },
        "sky": {
            "id": sky["asset"],
            "provider": sky["provider"],
            "source_page": spec["sky"]["source_page"],
            "license": spec["sky"]["license"],
            "authors": sky["authors"],
            "resolution": spec["sky"]["resolution"],
            "url": sky["url"],
            "output_file": sky["output_file"],
            "bytes": sky["bytes"],
            "sha256": sky["sha256"],
        },
        "layers": layers,
        "outputs": outputs,
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")

    lines = [
        "# WW1 Terrain Look-Dev Asset Provenance",
        "",
        "All external texture and sky sources below are **CC0-1.0** (public domain",
        "dedication). They were downloaded by `tools/ww1_art/fetch_terrain_textures.py`",
        "from the official provider endpoints and packed into runtime atlases by",
        "`tools/ww1_art/pack_terrain_atlases.gd`. Raw downloads are not committed;",
        "`manifest.json` records every source URL, author, byte count and SHA-256.",
        "",
        "## Material layers",
        "",
        "| Layer | Role | Atlas cell | Source set | Provider | Author(s) | Licence | Source URL |",
        "|---|---|---|---|---|---|---|---|",
    ]
    for layer in layers:
        lines.append(
            "| `{id}` | {role} | {cell} | {label} | {provider} `{asset_id}` | {authors} | {license} | {url} |".format(
                id=layer["id"],
                role=layer["role"],
                cell=layer["atlas_cell"],
                label=layer["label"],
                provider=layer["provider"],
                asset_id=layer["asset_id"],
                authors=", ".join(layer["authors"]),
                license=layer["license"],
                url=layer["source_page"],
            )
        )
    lines += [
        "",
        "## Sky / HDRI",
        "",
        f"- `{sky['output_file']}` — Poly Haven `{sky['asset']}` ({', '.join(sky['authors'])}), "
        f"{spec['sky']['license']}, {spec['sky']['resolution']} Radiance HDR, {spec['sky']['source_page']}.",
        "",
        "## Generated outputs",
        "",
        "| File | Bytes | SHA-256 |",
        "|---|---:|---|",
    ]
    for item in outputs:
        lines.append(f"| `{item['file']}` | {item['bytes']} | `{item['sha256']}` |")
    lines += [
        "",
        "Packing notes: source sets are resized to a 992 px tileable core inside a",
        "1024 px atlas cell with a 16 px wrapped border (prevents mip bleed across",
        "cells); four cells form each 2048 px atlas. Art-direction pack grading",
        "(per-layer linear RGB tint and desaturation recorded above) plus secondary",
        "AO bake keep the palette grounded in overcast Somme mud/chalk tones; the",
        "grading is deterministic in `terrain_sources.json`. Hero albedo stores",
        "plus linear roughness in alpha. Hero normal stores OpenGL normal XY",
        "(reconstructed Z in the shader), displacement height and AO. Secondary",
        "albedo has AO multiplied in and roughness in alpha; no secondary normal",
        "map is sampled by the 8-sample terrain shader.",
        "",
        "No paid, cloud, CC-BY or unverified assets are used. Tools (Godot 4.8,",
        "Blender 4.2) are development tools only.",
        "",
    ]
    (out_dir / "PROVENANCE.md").write_text("\n".join(lines), encoding="utf-8", newline="\n")


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Fetch CC0 WW1 terrain sources and write provenance.")
    parser.add_argument("--cache", default=str(Path.home() / ".cache" / "janus-ww1-terrain-src"))
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--godot", default=None, help="Godot 4.8 console executable to run the atlas packer")
    parser.add_argument("--offline", action="store_true", help="Reuse cached fetch report without downloading")
    parser.add_argument("--no-pack", action="store_true")
    args = parser.parse_args(argv)

    spec = json.loads(SPEC_PATH.read_text(encoding="utf-8"))
    cache = Path(args.cache)
    out_dir = Path(args.out)
    if args.offline:
        report = json.loads((cache / "fetch_report.json").read_text(encoding="utf-8"))
        for layer_id, entry in report["layers"].items():
            for info in entry["files"].values():
                if not Path(info["path"]).is_file():
                    raise SystemExit(f"missing cached file {info['path']}")
        sky_output = out_dir / spec["sky"]["output_name"]
        if not sky_output.is_file():
            sky_output.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(Path(report["sky"]["cached_path"]), sky_output)
    else:
        report = fetch_all(spec, cache, out_dir)
    if not args.no_pack:
        if not args.godot:
            raise SystemExit("--godot is required unless --no-pack is given")
        run_pack(args.godot, cache, out_dir)
    write_provenance(spec, report, out_dir)
    print(f"wrote {out_dir / 'manifest.json'} and PROVENANCE.md")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
