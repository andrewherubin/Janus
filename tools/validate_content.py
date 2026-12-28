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
    load_company_catalogs,
    load_kit_patterns,
    load_legacy_ww2_content,
)
from content.era_profiles import (  # noqa: E402
    EraProfileError,
    EraRegistry,
    load_era_profiles,
    resolve_game_path,
)
from content.ww1_validation import (  # noqa: E402
    WW1ContentError,
    load_all_ww1_content,
    load_ww1_kit,
    validate_ww1_active_orders,
)


def _validate_era_profiles(eras: dict) -> str:
    registry = EraRegistry(load_era_profiles())
    checked = 0
    for era_id in registry.era_ids():
        if era_id not in eras:
            raise EraProfileError(f"era profile {era_id!r} is not present in eras.json")
        profile = registry.profile(era_id)
        for key, res_path in profile["content"]["catalogs"].items():
            catalog_path = resolve_game_path(res_path, REPO_ROOT)
            if not catalog_path.is_file():
                raise EraProfileError(
                    f"era profile {era_id!r} catalog {key!r} missing file {res_path}"
                )
        for key, res_path in profile["content"]["asset_roots"].items():
            root_path = resolve_game_path(res_path, REPO_ROOT)
            if not root_path.is_dir():
                raise EraProfileError(
                    f"era profile {era_id!r} asset root {key!r} missing directory {res_path}"
                )
        audio_path = resolve_game_path(profile["audio"]["manifest"], REPO_ROOT)
        if not audio_path.is_file():
            raise EraProfileError(
                f"era profile {era_id!r} audio manifest missing {profile['audio']['manifest']}"
            )
        checked += 1
    return f"profiles={checked}, default={registry.default_era_id}"


def main() -> int:
    failed = False
    content = None
    try:
        content = load_all_content()
        summary = ", ".join(f"{name}={len(items)}" for name, items in content.items())
        print(f"PASS content validation ({summary})")
    except ContentError as exc:
        print(f"FAIL content validation: {exc}")
        failed = True
    if content is not None:
        try:
            summary = _validate_era_profiles(content["eras"])
            print(f"PASS multi-era profile validation ({summary})")
        except EraProfileError as exc:
            print(f"FAIL multi-era profile validation: {exc}")
            failed = True
    try:
        patterns = load_kit_patterns()
        print(
            "PASS shared kit patterns validation "
            f"(capabilities={len(patterns['capabilities'])}, "
            f"mod_families={len(patterns['mod_families'])}, "
            f"patterns={len(patterns['patterns'])}, "
            f"crew_tasks={len(patterns['crew_task_templates'])})"
        )
    except ContentError as exc:
        print(f"FAIL shared kit patterns validation: {exc}")
        failed = True
    try:
        ww1 = load_all_ww1_content()
        sector = ww1["sector"]
        roles = ww1["roles"]
        missions = ww1["missions"]["missions"]
        identity = ww1["identity"]
        kit = load_ww1_kit()
        print(
            "PASS ww1 content validation "
            f"(sector={sector['id']}, nodes={len(sector['trench_nodes'])}, "
            f"wires={len(sector['wire_belts'])}, roles={len(roles['roles'])}, "
            f"weapons={len(roles['weapon_actions'])}, missions={len(missions)}, "
            f"origins={len(identity['origins'])}, kit_patterns={len(kit['supported_patterns'])}, "
            f"kit_items={len(kit['items'])}, crew_tasks={len(kit['crew_tasks'])})"
        )
    except WW1ContentError as exc:
        print(f"FAIL ww1 content validation: {exc}")
        failed = True
    try:
        company_catalogs = load_company_catalogs()
        traits = company_catalogs["traits"]
        deeds = company_catalogs["deeds"]
        rules = company_catalogs["rules"]
        print(
            "PASS company catalog validation "
            f"(traits={len(traits['traits'])}, deeds={len(deeds['deeds'])}, "
            f"tiers={len(rules['recruitment']['tiers'])})"
        )
    except ContentError as exc:
        print(f"FAIL company catalog validation: {exc}")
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
