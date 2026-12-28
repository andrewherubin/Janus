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
from content.loaders import (  # noqa: E402
    ContentError,
    load_all_content,
    load_legacy_ww2_content,
)
from content.ww1_validation import (  # noqa: E402
    WW1ContentError,
    load_all_ww1_content,
    validate_ww1_active_orders,
)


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
        ww1 = load_all_ww1_content()
        sector = ww1["sector"]
        roles = ww1["roles"]
        missions = ww1["missions"]["missions"]
        identity = ww1["identity"]
        print(
            "PASS ww1 content validation "
            f"(sector={sector['id']}, nodes={len(sector['trench_nodes'])}, "
            f"wires={len(sector['wire_belts'])}, roles={len(roles['roles'])}, "
            f"weapons={len(roles['weapon_actions'])}, missions={len(missions)}, "
            f"origins={len(identity['origins'])})"
        )
    except WW1ContentError as exc:
        print(f"FAIL ww1 content validation: {exc}")
        failed = True
    try:
        legacy = load_legacy_ww2_content()
        print(
            "PASS legacy migration content validation "
            f"(maps={len(legacy['maps'])}, missions={len(legacy['missions'])})"
        )
    except ContentError as exc:
        print(f"FAIL legacy migration content validation: {exc}")
        failed = True
    try:
        active = load_all_content()
        ww1 = load_all_ww1_content()
        validate_ww1_active_orders(active["missions"], ww1["missions"], ww1["sector"], ww1["roles"])
        print(
            "PASS ww1 active order binding "
            f"(missions={len(active['missions'])}, map={next(iter(active['maps']))})"
        )
    except (ContentError, WW1ContentError) as exc:
        print(f"FAIL ww1 active order binding: {exc}")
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
