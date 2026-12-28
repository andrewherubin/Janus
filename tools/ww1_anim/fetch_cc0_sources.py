"""Fetch the pinned free CC0 Quaternius Universal Animation Library packs.

Downloads the free Standard archives from the author's itch.io pages (no
account/login, no payment) into a local cache outside the repository, verifies
their SHA-256 hashes and extracts them. Raw archives are never committed.

Usage:
  python tools/ww1_anim/fetch_cc0_sources.py --cache C:/Users/Andrew/.cache/janus-tools/cc0/animations
"""

from __future__ import annotations

import argparse
import hashlib
import http.cookiejar
import json
import re
import sys
import urllib.parse
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/120 Safari/537.36"
)


@dataclass(frozen=True)
class PackSpec:
    key: str
    title: str
    slug: str
    archive_name: str
    expected_sha256: str
    expected_bytes: int
    page_url: str
    licence: str
    author: str


PACKS: Dict[str, PackSpec] = {
    "ual1": PackSpec(
        key="ual1",
        title="Universal Animation Library (Standard, free tier)",
        slug="universal-animation-library",
        archive_name="Universal Animation Library[Standard].zip",
        expected_sha256="cc73fc4e495b82958207316596317a3f40b9fa38065bde1027937452da537724",
        expected_bytes=15904933,
        page_url="https://quaternius.itch.io/universal-animation-library",
        licence="CC0-1.0",
        author="Quaternius",
    ),
    "ual2": PackSpec(
        key="ual2",
        title="Universal Animation Library 2 (Standard, free tier)",
        slug="universal-animation-library-2",
        archive_name="Universal Animation Library 2[Standard].zip",
        expected_sha256="4008ea208a604773a2b2177d965f0f5d3195498b5bf838c3f5785d68e95f2a68",
        expected_bytes=18735003,
        page_url="https://quaternius.itch.io/universal-animation-library-2",
        licence="CC0-1.0",
        author="Quaternius",
    ),
}


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _opener() -> urllib.request.OpenerDirector:
    jar = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
    opener.addheaders = [("User-Agent", USER_AGENT)]
    return opener


def _fetch(opener: urllib.request.OpenerDirector, url: str, data: Optional[dict] = None) -> bytes:
    body = urllib.parse.urlencode(data).encode("utf-8") if data is not None else None
    with opener.open(urllib.request.Request(url, data=body), timeout=120) as response:
        return response.read()


def _resolve_download_url(opener: urllib.request.OpenerDirector, spec: PackSpec) -> str:
    page = _fetch(opener, spec.page_url).decode("utf-8", "replace")
    csrf_match = re.search(r'name="csrf_token" value="([^"]+)"', page)
    if not csrf_match:
        raise RuntimeError(f"csrf_token not found on {spec.page_url}")
    payload = _fetch(
        opener,
        f"https://quaternius.itch.io/{spec.slug}/download_url",
        {"csrf_token": csrf_match.group(1)},
    ).decode("utf-8", "replace")
    return str(json.loads(payload)["url"])


def _upload_id_for(download_page: str, archive_name: str) -> str:
    index = download_page.find(archive_name)
    if index < 0:
        raise RuntimeError(f"archive {archive_name!r} not listed on download page")
    window = download_page[max(0, index - 2000): index + 2000]
    ids = re.findall(r'data-upload_id="(\d+)"', window)
    if not ids:
        raise RuntimeError(f"no upload id found near {archive_name!r}")
    return ids[0]


def download_pack(spec: PackSpec, cache_dir: Path) -> Path:
    cache_dir.mkdir(parents=True, exist_ok=True)
    archive = cache_dir / spec.archive_name
    if archive.is_file() and _sha256_file(archive) == spec.expected_sha256:
        print(f"CACHED {spec.key}: {archive}")
    else:
        opener = _opener()
        download_url = _resolve_download_url(opener, spec)
        page = _fetch(opener, download_url).decode("utf-8", "replace")
        upload_id = _upload_id_for(page, spec.archive_name)
        csrf = re.search(r'name="csrf_token" value="([^"]+)"', page)
        if not csrf:
            raise RuntimeError("csrf_token missing on download page")
        file_payload = _fetch(
            opener,
            f"https://quaternius.itch.io/{spec.slug}/file/{upload_id}?source=game_download",
            {"csrf_token": csrf.group(1)},
        ).decode("utf-8", "replace")
        file_url = str(json.loads(file_payload)["url"])
        data = _fetch(opener, file_url)
        archive.write_bytes(data)
        digest = _sha256_file(archive)
        if digest != spec.expected_sha256:
            archive.unlink()
            raise RuntimeError(
                f"sha256 mismatch for {spec.key}: got {digest}, expected {spec.expected_sha256}"
            )
        print(f"DOWNLOADED {spec.key}: {archive} ({len(data)} bytes)")
    extract_dir = cache_dir / spec.archive_name.replace(".zip", "")
    if not extract_dir.exists():
        with zipfile.ZipFile(archive) as zf:
            zf.extractall(extract_dir)
        print(f"EXTRACTED {spec.key}: {extract_dir}")
    return archive


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--cache",
        default=r"C:\Users\Andrew\.cache\janus-tools\cc0\animations",
        help="Local cache directory outside the repository.",
    )
    parser.add_argument("--packs", nargs="*", default=["ual1", "ual2"], choices=sorted(PACKS))
    args = parser.parse_args(argv)
    cache_dir = Path(args.cache)
    for key in args.packs:
        spec = PACKS[key]
        archive = download_pack(spec, cache_dir)
        print(
            f"VERIFIED {key}: sha256={spec.expected_sha256} bytes={archive.stat().st_size} "
            f"licence={spec.licence}"
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
