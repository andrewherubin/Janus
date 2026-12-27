"""Validate all game content JSON files through the production loaders."""

from __future__ import annotations

import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = REPO_ROOT / "game" / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from content.environment_assets import (  # noqa: E402
    EnvironmentAssetError,
    load_environment_assets,
)
from content.loaders import ContentError, load_all_content  # noqa: E402


def main() -> int:
    failed = False
    try:
        content = load_all_content()
        summary = ", ".join(f"{name}={len(items)}" for name, items in content.items())
        print(f"PASS content validation ({summary})")
    except ContentError as exc:
        print(f"FAIL content validation: {exc}")
        failed = True
    try:
        assets = load_environment_assets()
        print(
            "PASS environment assets validation "
            f"(textures={assets.texture_count}, models={assets.model_count}, "
            f"roles={len(assets.texture_roles)}, categories={len(assets.model_categories)}, "
            f"bytes={assets.total_bytes}, budget={assets.max_total_bytes})"
        )
    except EnvironmentAssetError as exc:
        print(f"FAIL environment asset validation: {exc}")
        failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
