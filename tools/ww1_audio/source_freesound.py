"""Dev-only Freesound CC0 sourcing helper for the WW1 audio foundation.

Verifies each requested Freesound sound page is licensed Creative Commons 0
(CC0 1.0), records provenance metadata, and downloads the public HQ preview
MP3 into a cache directory outside the repository. Committed outputs are
converted WAV/OGG assets plus tools/ww1_audio/sources.json; raw downloads must
never be committed.

Usage:
    python tools/ww1_audio/source_freesound.py --requests tools/ww1_audio/source_requests.json --out tools/ww1_audio/sources.json --cache-dir C:/path/outside/repo
"""

from __future__ import annotations

import argparse
import hashlib
import html as html_lib
import json
import re
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional

CC0_URL = "http://creativecommons.org/publicdomain/zero/1.0/"
CC0_URL_HTTPS = "https://creativecommons.org/publicdomain/zero/1.0/"
USER_AGENT = "Mozilla/5.0 (compatible; JanusAudioSourcing/1.0; +https://github.com/)"


def _utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _fetch_bytes(url: str, timeout: int = 40) -> bytes:
    last_error: Optional[Exception] = None
    for attempt in range(5):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(request, timeout=timeout) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            last_error = error
            if error.code in (429, 503):
                time.sleep(5.0 * (attempt + 1))
                continue
            raise
        except Exception as error:  # noqa: BLE001 - retry transient network errors
            last_error = error
            time.sleep(2.0 * (attempt + 1))
    raise RuntimeError(f"failed to fetch {url}: {last_error}")


def _extract(pattern: str, text: str, default: str = "") -> str:
    match = re.search(pattern, text, re.S)
    if not match:
        return default
    return html_lib.unescape(" ".join(match.group(1).split()))


def inspect_page(page_url: str) -> Dict[str, Any]:
    raw = _fetch_bytes(page_url)
    page = raw.decode("utf-8", "replace")
    is_cc0 = (
        f'href="{CC0_URL}"' in page
        and "Creative Commons 0" in page
        and "publicdomain/zero/1.0" in page
    )
    preview_match = re.search(
        r"https://cdn\.freesound\.org/previews/\d+/\d+_\d+-hq\.mp3", page
    )
    preview_url = preview_match.group(0) if preview_match else ""
    title = _extract(r'<meta property="og:title" content="([^"]+)"', page)
    if not title:
        title = _extract(r"<title>([^<]+)</title>", page)
    description = _extract(
        r'<meta name="description" content="([^"]+)"', page
    )
    license_href = _extract(
        r'href="([^"]*publicdomain/zero/1\.0[^"]*)"', page
    )
    return {
        "license_cc0_verified": bool(is_cc0),
        "license_url": license_href.replace("https://", "http://"),
        "preview_url": preview_url,
        "title": title,
        "description": description[:280],
    }


def download_preview(
    preview_url: str, cache_dir: Path, freesound_id: int
) -> Dict[str, Any]:
    target = cache_dir / f"fs_{freesound_id}.mp3"
    if not target.exists() or target.stat().st_size < 1024:
        data = _fetch_bytes(preview_url, timeout=90)
        if len(data) < 1024:
            raise RuntimeError(f"preview too small for {freesound_id}")
        target.write_bytes(data)
    data = target.read_bytes()
    if data[:3] != b"ID3" and data[0] != 0xFF:
        raise RuntimeError(f"not an mp3 payload for {freesound_id}")
    return {
        "cache_filename": target.name,
        "original_bytes": len(data),
        "original_sha256": hashlib.sha256(data).hexdigest(),
    }


def source_freesound(
    requests: List[Dict[str, Any]],
    cache_dir: Path,
    out_path: Path,
    delay_s: float = 1.4,
    resume: bool = True,
) -> List[Dict[str, Any]]:
    cache_dir.mkdir(parents=True, exist_ok=True)
    existing: Dict[str, Dict[str, Any]] = {}
    if resume and out_path.exists():
        try:
            previous = json.loads(out_path.read_text(encoding="utf-8"))
            for entry in previous:
                existing[str(entry["source_id"])] = entry
        except (json.JSONDecodeError, KeyError, TypeError):
            existing = {}
    results: List[Dict[str, Any]] = []
    failures: List[str] = []
    for request in requests:
        source_id = str(request["source_id"])
        freesound_id = int(request["freesound_id"])
        uploader = str(request["uploader"])
        page_url = f"https://freesound.org/people/{uploader}/sounds/{freesound_id}/"
        previous = existing.get(source_id)
        if (
            previous
            and previous.get("license_cc0_verified")
            and previous.get("original_sha256")
            and (cache_dir / str(previous.get("cache_filename", ""))).exists()
        ):
            results.append(previous)
            continue
        try:
            page = inspect_page(page_url)
            if not page["license_cc0_verified"]:
                failures.append(f"{source_id}: license is not verified CC0 on {page_url}")
                time.sleep(delay_s)
                continue
            if not page["preview_url"]:
                failures.append(f"{source_id}: no HQ preview URL found on {page_url}")
                time.sleep(delay_s)
                continue
            download = download_preview(page["preview_url"], cache_dir, freesound_id)
            entry: Dict[str, Any] = {
                "source_id": source_id,
                "freesound_id": freesound_id,
                "uploader": uploader,
                "intended_use": request.get("intended_use", ""),
                "title": page["title"],
                "description": page["description"],
                "page_url": page_url,
                "license": "CC0-1.0",
                "license_url": page["license_url"],
                "license_cc0_verified": True,
                "page_verified_utc": _utc_now(),
                "preview_url": page["preview_url"],
                "preview_format": "mp3_hq",
                **download,
            }
            results.append(entry)
            print(f"OK {source_id} fs={freesound_id} bytes={download['original_bytes']}")
        except Exception as error:  # noqa: BLE001 - report and continue batch
            failures.append(f"{source_id}: {error}")
            print(f"FAIL {source_id}: {error}")
        time.sleep(delay_s)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(
        json.dumps(results, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    if failures:
        print("Failures:", file=sys.stderr)
        for failure in failures:
            print(f"  {failure}", file=sys.stderr)
    print(f"Wrote {len(results)} verified CC0 sources to {out_path}")
    return results


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--requests", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--cache-dir", type=Path, required=True)
    parser.add_argument("--delay", type=float, default=1.4)
    parser.add_argument("--no-resume", action="store_true")
    args = parser.parse_args()
    requests = json.loads(args.requests.read_text(encoding="utf-8"))
    results = source_freesound(
        requests,
        args.cache_dir,
        args.out,
        delay_s=args.delay,
        resume=not args.no_resume,
    )
    return 0 if results else 1


if __name__ == "__main__":
    raise SystemExit(main())
