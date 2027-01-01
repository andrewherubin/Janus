"""Fetch CC0 ambientCG texture sources used by the WW1 weapon look-dev baker.

Raw downloads are cached outside the repository (default:
%TEMP%/opencode/ww1_art_cache). Only the baked runtime maps derived from them
are committed under game/assets/eras/ww1/weapons/.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import tempfile
import urllib.request
import zipfile
from pathlib import Path

AMBIENTCG_BASE = "https://ambientcg.com/get?file={asset_id}_2K-JPG.zip"

SOURCES = {
    "Wood067": {
        "role": "walnut_stock",
        "page": "https://ambientcg.com/view?id=Wood067",
        "license": "CC0-1.0",
        "sha256": "cace817abff41053c8a5781609baca1dcaec769148bccf47f4e2cb56613d7c96",
    },
    "Wood049": {
        "role": "beech_worn_wood",
        "page": "https://ambientcg.com/view?id=Wood049",
        "license": "CC0-1.0",
        "sha256": "a9dd578788a1e05434d126f5cb66b15520f98f5108ac535790145905fc176c54",
    },
    "Metal032": {
        "role": "blued_steel",
        "page": "https://ambientcg.com/view?id=Metal032",
        "license": "CC0-1.0",
        "sha256": "4b8884843c490963d5734be036c35639d064e7a817eb61145322f69c6c19895a",
    },
    "Metal046B": {
        "role": "aged_dark_steel",
        "page": "https://ambientcg.com/view?id=Metal046B",
        "license": "CC0-1.0",
        "sha256": "b10bffa3d74ce925ee12b9425b077609a1775e1aeebdc2dab2a750c55b882521",
    },
    "Metal055A": {
        "role": "bare_worn_steel",
        "page": "https://ambientcg.com/view?id=Metal055A",
        "license": "CC0-1.0",
        "sha256": "f3d4d3e7b5fbe47ee311f760b22d81fbd677a824f04c2c93a9d9aaa57fc4614f",
    },
    "Metal048A": {
        "role": "brass_fittings",
        "page": "https://ambientcg.com/view?id=Metal048A",
        "license": "CC0-1.0",
        "sha256": "9de59c0c606592aa8ae13f35bf298cd9ff24efa08f72852e499208139cead1ec",
    },
    "Leather030": {
        "role": "leather_sling",
        "page": "https://ambientcg.com/view?id=Leather030",
        "license": "CC0-1.0",
        "sha256": "4060fd715c5afac0ddebf4675f9e2fd02fd53592d00731fbe214f6367eeeafd6",
    },
}

WANTED_MAPS = ("Color", "NormalGL", "Roughness")


def default_cache_dir() -> Path:
    override = os.environ.get("WW1_ART_CACHE")
    if override:
        return Path(override)
    return Path(tempfile.gettempdir()) / "opencode" / "ww1_art_cache"


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _download(url: str, target: Path) -> None:
    request = urllib.request.Request(url, headers={"User-Agent": "janus-ww1-art/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        target.write_bytes(response.read())


def _extract_maps(zip_path: Path, target_dir: Path, asset_id: str) -> dict:
    written = {}
    with zipfile.ZipFile(zip_path) as archive:
        for member in archive.namelist():
            stem = Path(member).name
            if f"_{asset_id}_" not in member and not stem.startswith(asset_id):
                continue
            for map_name in WANTED_MAPS:
                if stem.endswith(f"_{map_name}.jpg"):
                    out = target_dir / f"{asset_id}_{map_name}.jpg"
                    out.write_bytes(archive.read(member))
                    written[map_name] = out.name
    missing = [name for name in WANTED_MAPS if name not in written]
    if missing:
        raise RuntimeError(f"{asset_id}: zip missing maps {missing}")
    return written


def fetch(cache_dir: Path, only: list[str] | None = None) -> dict:
    cache_dir.mkdir(parents=True, exist_ok=True)
    summary = {"cache_dir": str(cache_dir), "assets": {}}
    for asset_id, meta in SOURCES.items():
        if only and asset_id not in only:
            continue
        asset_dir = cache_dir / asset_id
        zip_path = cache_dir / f"{asset_id}_2K-JPG.zip"
        url = AMBIENTCG_BASE.format(asset_id=asset_id)
        if not zip_path.is_file():
            _download(url, zip_path)
        digest = _sha256(zip_path)
        pinned = meta["sha256"]
        if pinned and digest != pinned:
            raise RuntimeError(f"{asset_id}: sha256 mismatch {digest} != {pinned}")
        asset_dir.mkdir(exist_ok=True)
        maps = _extract_maps(zip_path, asset_dir, asset_id)
        summary["assets"][asset_id] = {
            **meta,
            "sha256": digest,
            "zip_bytes": zip_path.stat().st_size,
            "url": url,
            "maps": maps,
        }
    (cache_dir / "sources.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    return summary


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=default_cache_dir())
    parser.add_argument("--only", nargs="*", default=None)
    args = parser.parse_args()
    summary = fetch(args.cache, args.only)
    for asset_id, info in summary["assets"].items():
        print(f"{asset_id}: sha256={info['sha256']} maps={sorted(info['maps'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
