"""Validate all game content JSON files through the production loaders."""

from __future__ import annotations

import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = REPO_ROOT / "game" / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from content.loaders import ContentError, load_all_content  # noqa: E402


def main() -> int:
    try:
        content = load_all_content()
    except ContentError as exc:
        print(f"FAIL content validation: {exc}")
        return 1

    summary = ", ".join(f"{name}={len(items)}" for name, items in content.items())
    print(f"PASS content validation ({summary})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
