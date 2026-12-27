"""Download the CC0 Poly Haven PBR source maps used by the WW1 character look-dev bake.

The raw downloads stay outside the repository (default cache:
C:/Users/Andrew/AppData/Local/Temp/opencode/ww1_char_cache/polyhaven).
Only provenance metadata (URL, author, license, SHA-256) is recorded in the
committed manifests; the baked atlases are project outputs.

Usage:
  python tools/ww1_art/fetch_cc0_textures.py --cache <dir>
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import urllib.request
from typing import Dict, List

DEFAULT_CACHE = r"C:\Users\Andrew\AppData\Local\Temp\opencode\ww1_char_cache\polyhaven"
USER_AGENT = {"User-Agent": "JanusWW1Lookdev/1.0 (local offline asset pipeline)"}

# slug -> list of CC0 source maps consumed by materials.py
SOURCES: Dict[str, List[str]] = {
    "poly_wool_herringbone": ["Diffuse", "nor_gl", "Rough", "arm", "AO"],
    "brown_leather": ["Diffuse", "nor_gl", "Rough", "arm", "AO"],
    "hessian_380": ["Diffuse", "nor_gl", "Rough", "arm", "AO"],
    "rusty_painted_metal": ["Diffuse", "nor_gl", "Rough", "arm", "AO"],
    "green_metal_rust": ["Diffuse", "nor_gl", "Rough", "arm", "AO"],
    "fabric_pattern_07": ["nor_gl", "Rough", "arm", "AO"],
}


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers=USER_AGENT)
    with urllib.request.urlopen(req, timeout=40) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download(url: str, dst: str) -> None:
    if os.path.exists(dst):
        return
    req = urllib.request.Request(url, headers=USER_AGENT)
    with urllib.request.urlopen(req, timeout=120) as resp, open(dst, "wb") as f:
        while True:
            chunk = resp.read(1 << 16)
            if not chunk:
                break
            f.write(chunk)


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default=DEFAULT_CACHE)
    args = ap.parse_args()
    cache = os.path.abspath(args.cache)
    os.makedirs(cache, exist_ok=True)
    for slug, keys in SOURCES.items():
        info = fetch_json(f"https://api.polyhaven.com/info/{slug}")
        files = fetch_json(f"https://api.polyhaven.com/files/{slug}")
        outdir = os.path.join(cache, slug)
        os.makedirs(outdir, exist_ok=True)
        meta = {
            "slug": slug,
            "name": info.get("name"),
            "authors": info.get("authors"),
            "license": "CC0-1.0",
            "source_url": f"https://polyhaven.com/a/{slug}",
            "files": {},
        }
        for key in keys:
            entry = files.get(key)
            if not entry:
                continue
            variant = entry.get("2k", {})
            chosen = variant.get("jpg") or variant.get("png")
            if not chosen:
                continue
            url = chosen["url"]
            ext = os.path.splitext(url)[1]
            dst = os.path.join(outdir, f"{slug}_{key}{ext}")
            download(url, dst)
            meta["files"][key] = {
                "file": os.path.basename(dst),
                "url": url,
                "bytes": os.path.getsize(dst),
                "sha256": sha256_file(dst),
            }
            print(f"OK {slug} {key} {os.path.getsize(dst)} bytes")
        with open(os.path.join(outdir, "meta.json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(meta, f, indent=2)
            f.write("\n")
    print(f"CC0 source cache ready at {cache}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
