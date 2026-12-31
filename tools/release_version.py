"""Derive release versions from git release tags.

Release versions are not stored in repository files. CI derives the next
version from existing ``v<base>-playtest.<N>`` tags on every merge to ``main``
and injects the generated version into the release package.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path
from typing import Iterable, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BASE_VERSION = "0.1.0"

_TAG_RE = re.compile(r"^v(?P<base>\d+(?:\.\d+)*)-playtest\.(?P<number>\d+)$")
_BASE_RE = re.compile(r"^\d+(?:\.\d+)*$")


def parse_release_tag(tag: str) -> Optional[Tuple[str, int]]:
    match = _TAG_RE.match(str(tag).strip())
    if match is None:
        return None
    return match.group("base"), int(match.group("number"))


def _base_key(base: str) -> Tuple[int, ...]:
    return tuple(int(part) for part in base.split("."))


def _validate_base(base: str) -> str:
    normalized = base.strip()
    if normalized.startswith("v"):
        normalized = normalized[1:]
    if not _BASE_RE.match(normalized):
        raise ValueError(f"invalid base version: {base!r}")
    return normalized


def latest_release_version(tags: Iterable[str]) -> Optional[str]:
    best_key: Optional[Tuple[Tuple[int, ...], int]] = None
    best_version: Optional[str] = None
    for raw_tag in tags:
        parsed = parse_release_tag(str(raw_tag))
        if parsed is None:
            continue
        base, number = parsed
        key = (_base_key(base), number)
        if best_key is None or key > best_key:
            best_key = key
            best_version = f"{base}-playtest.{number}"
    return best_version


def next_release_version(tags: Iterable[str], base: Optional[str] = None) -> str:
    selected_base = _validate_base(base) if base else None
    best_key: Optional[Tuple[Tuple[int, ...], int]] = None
    best_base = ""
    best_number = 0
    for raw_tag in tags:
        parsed = parse_release_tag(str(raw_tag))
        if parsed is None:
            continue
        tag_base, number = parsed
        if selected_base is not None and tag_base != selected_base:
            continue
        key = (_base_key(tag_base), number)
        if best_key is None or key > best_key:
            best_key = key
            best_base = tag_base
            best_number = number

    if selected_base is not None:
        chosen_base = selected_base
        next_number = best_number + 1
    elif best_key is not None:
        chosen_base = best_base
        next_number = best_number + 1
    else:
        chosen_base = DEFAULT_BASE_VERSION
        next_number = 1
    return f"{chosen_base}-playtest.{next_number}"


def next_release_tag(tags: Iterable[str], base: Optional[str] = None) -> str:
    return "v" + next_release_version(tags, base=base)


def git_tags(repo_root: Path) -> List[str]:
    try:
        proc = subprocess.run(
            ["git", "-C", str(repo_root), "tag", "--list"],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return []
    if proc.returncode != 0:
        return []
    return [line.strip() for line in proc.stdout.splitlines() if line.strip()]


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Derive Janus release versions from git release tags."
    )
    parser.add_argument(
        "--repo-root",
        default=str(REPO_ROOT),
        help="Repository root used to read git tags (default: tool repository root)",
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "--next",
        action="store_true",
        help="Print the next incremented playtest version for the highest tagged base",
    )
    mode.add_argument(
        "--latest",
        action="store_true",
        help="Print the highest existing playtest version from git tags",
    )
    parser.add_argument(
        "--base",
        default="",
        help="Optional base version (for example 0.2.0) to increment; defaults to the highest tagged base",
    )
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    tags = git_tags(Path(args.repo_root))
    try:
        if args.next:
            print(next_release_version(tags, base=args.base or None))
            return 0
        latest = latest_release_version(tags)
        if latest is None:
            print("FAIL release version: no v<base>-playtest.<N> tags found", file=sys.stderr)
            return 1
        print(latest)
        return 0
    except ValueError as exc:
        print(f"FAIL release version: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
