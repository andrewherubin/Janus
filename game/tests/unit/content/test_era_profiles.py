"""Multi-era profile registry validation and resolution tests."""

from __future__ import annotations

import copy
import json
from pathlib import Path
from typing import Any, Callable, Dict, List

import pytest

from content.era_profiles import (
    CONTRACT_DESCRIPTOR_SCHEMA,
    HEX_COLOR_RE,
    LOADING_PLAN_SCHEMA,
    PROFILE_SCHEMA,
    PROFILES_SCHEMA,
    REQUIRED_ASSET_ROOTS,
    REQUIRED_CATALOG_KEYS,
    REQUIRED_COLOR_TOKENS,
    REQUIRED_COPY_TEXT_KEYS,
    REQUIRED_FONT_TOKENS,
    REQUIRED_GLYPH_TOKENS,
    REQUIRED_PRELOAD_KEYS,
    EraProfileError,
    EraProfileMissingFileError,
    EraProfileValidationError,
    EraRegistry,
    load_era_profiles,
    resolve_game_path,
    validate_era_profile,
    validate_era_profiles,
)
from core.contracts import ContractOption

ROOT = Path(__file__).resolve().parents[4]
FIXTURE_PATH = ROOT / "game" / "tests" / "fixtures" / "multi_era" / "synthetic_era_profiles.json"
PRODUCTION_PATH = ROOT / "game" / "data" / "era_profiles.json"


def _fixture() -> Dict[str, Any]:
    return json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))


def _base_profile() -> Dict[str, Any]:
    return copy.deepcopy(_fixture()["profiles"]["test_1918_front"])


def _set_path(data: Any, path: tuple[Any, ...], value: Any) -> None:
    target = data
    for key in path[:-1]:
        target = target[key]
    target[path[-1]] = value


def _del_path(data: Any, path: tuple[Any, ...]) -> None:
    target = data
    for key in path[:-1]:
        target = target[key]
    del target[path[-1]]


def _profile_with(path: tuple[Any, ...], value: Any) -> Dict[str, Any]:
    data = _base_profile()
    _set_path(data, path, value)
    return data


def _profile_without(path: tuple[Any, ...]) -> Dict[str, Any]:
    data = _base_profile()
    _del_path(data, path)
    return data


def _registry_with(path: tuple[Any, ...], value: Any) -> Dict[str, Any]:
    data = _fixture()
    _set_path(data, path, value)
    return data


def _registry_without(path: tuple[Any, ...]) -> Dict[str, Any]:
    data = _fixture()
    _del_path(data, path)
    return data


def test_production_registry_resolves_ww1_profile_theme_copy_and_routing() -> None:
    raw = load_era_profiles()
    assert raw["schema"] == PROFILES_SCHEMA
    assert raw["default_era"] == "ww1"
    registry = EraRegistry.from_file()
    assert registry.default_era_id == "ww1"
    assert registry.era_ids() == ["ww1"]
    assert registry.has_era("ww1") is True
    assert registry.has_era("missing") is False
    profile = registry.profile()
    assert profile["schema"] == PROFILE_SCHEMA
    assert profile["era_id"] == "ww1"
    assert profile["world"]["year"] == 1916
    assert profile["world"]["sector_id"] == "ancre_trois_tilleuls"
    assert registry.copy_value("era_label") == "World War I"
    assert registry.copy_value("loading_title") == "Somme Deployment"
    assert registry.copy_value("missing_key", default="fallback") == "fallback"
    assert registry.copy_tokens()["date_label"] == "SEPTEMBER 1916"
    tokens = registry.theme_tokens()
    for key in REQUIRED_COLOR_TOKENS:
        assert HEX_COLOR_RE.match(tokens[key]), key
    assert registry.theme()["map_renderer"] == "trench_sector"
    assert registry.map_renderer() == "trench_sector"
    assert registry.map_config()["map_id"] == "ancre_trois_tilleuls"
    assert registry.default_side() == "british_commonwealth"
    assert registry.player_sides() == ["british_commonwealth", "german_empire"]
    assert registry.factions()["default_side"] == "british_commonwealth"
    assert set(registry.sides().keys()) == {"british_commonwealth", "german_empire"}
    unchecked = EraRegistry(raw, validate=False)
    assert unchecked.default_era_id == "ww1"
    british = registry.side("british_commonwealth")
    assert british["short_label"] == "BRITISH"
    assert british["color"] == "#AD8C4A"
    german = registry.side("german_empire", "ww1")
    assert german["label"] == "German Empire"
    with pytest.raises(EraProfileError):
        registry.side("unknown_side")
    assert registry.catalog_path("missions") == "res://game/data/missions.json"
    assert registry.catalog_path("roles") == "res://game/data/eras/ww1/roles_ww1.json"
    with pytest.raises(EraProfileError):
        registry.catalog_path("missing")
    assert registry.asset_root("characters") == "res://game/assets/eras/ww1/characters/"
    with pytest.raises(EraProfileError):
        registry.asset_root("missing")
    assert registry.audio_manifest() == "res://game/assets/eras/ww1/audio/ww1_audio_manifest.json"
    assert registry.save_config()["expected_schema"] == 4
    assert registry.save_config()["active_era_field"] == "active_era_id"
    assert registry.save_config()["hard_reset_below_schema"] == 4
    preload = registry.preload_manifest()
    assert set(preload.keys()) == set(REQUIRED_PRELOAD_KEYS)
    assert "res://game/data/eras.json" in preload["content"]

    missions = json.loads((ROOT / "game" / "data" / "missions.json").read_text(encoding="utf-8"))
    for mission_id, mission in missions.items():
        descriptor = registry.resolve_mission(mission)
        assert descriptor["schema"] == CONTRACT_DESCRIPTOR_SCHEMA
        assert descriptor["era_id"] == "ww1"
        assert descriptor["mission_id"] == mission_id
        assert descriptor["runtime_kind"] == "trench"
        assert descriptor["mission_scene"] == "res://game/src/ui/trench_mission.tscn"
        assert descriptor["map_renderer"] == "trench_sector"
        assert descriptor["map_id"] == "ancre_trois_tilleuls"
        assert descriptor["site_id"] == "juniper_pocket"
        assert descriptor["default_side"] == "british_commonwealth"
        assert descriptor["theme_id"] == "ww1_operations_table"
        assert descriptor["audio_bed"] == "ww1_front_ambience"
    mission = missions["ww1_over_the_top"]
    explicit = registry.resolve_mission(mission, runtime_kind="trench")
    assert explicit["runtime_kind"] == "trench"
    contract = ContractOption(id="ww1_over_the_top", era="ww1", mission_id="ww1_over_the_top")
    resolved = registry.resolve_contract(contract, mission)
    assert resolved["contract_id"] == "ww1_over_the_top"
    assert resolved["era_id"] == "ww1"
    assert resolved["mission_id"] == "ww1_over_the_top"
    assert resolved["player_side"] == "british_commonwealth"
    assert resolved["player_side_short"] == "BRITISH"
    assert resolved["runtime_kind"] == "trench"
    assert resolved["mission_scene"] == "res://game/src/ui/trench_mission.tscn"
    assert resolved["theme_id"] == "ww1_operations_table"
    assert resolved["faction_key"] == "british"
    assert resolved["risk"] == "standard"
    assert resolved["base_fee"] == 120
    assert resolved["fee"] == 120
    assert resolved["optional_bonus"] == 30
    assert resolved["optional_label"] == "optional objective"
    assert "reward_multiplier" not in resolved and "difficulty_hidden" not in resolved and "reward_hidden" not in resolved
    german_contract = ContractOption(
        id="ww1_stand_to", era="ww1", mission_id="ww1_stand_to",
        player_side="german_empire", is_hard=True,
    )
    german = registry.resolve_contract(german_contract, missions["ww1_stand_to"])
    assert german["player_side_short"] == "GERMAN"
    assert german["is_hard"] is True
    assert german["risk"] == "hard"
    assert german["base_fee"] == 180
    assert german["optional_bonus"] == 30
    assert "reward_multiplier" not in german
    assert "difficulty_hidden" not in german and "reward_hidden" not in german
    plan = registry.build_loading_plan(mission, contract)
    assert plan["schema"] == LOADING_PLAN_SCHEMA
    assert plan["title"] == "Somme Deployment"
    assert plan["era_id"] == "ww1"
    assert plan["runtime_kind"] == "trench"
    assert plan["mission_scene"] == "res://game/src/ui/trench_mission.tscn"
    assert plan["era_badge"] == "SOMME 1916"
    kinds = {unit["kind"] for unit in plan["units"]}
    assert kinds == set(REQUIRED_PRELOAD_KEYS)
    assert all(unit["path"].startswith("res://") for unit in plan["units"])
    assert resolve_game_path("res://game/data/missions.json", ROOT) == ROOT / "game" / "data" / "missions.json"
    assert resolve_game_path("res://game/data/", ROOT) == ROOT / "game" / "data"


def test_synthetic_second_era_resolves_with_zero_ww1_hardcodes() -> None:
    data = _fixture()
    validate_era_profiles(data)
    registry = EraRegistry(data)
    assert registry.default_era_id == "test_1918_front"
    assert registry.era_ids() == ["test_1918_front"]
    profile = registry.profile("test_1918_front")
    assert profile["world"]["year"] == 1918
    assert profile["world"]["region"] == "Synthetic Test Front"
    assert registry.copy_value("era_label") == "Test Era 1918"
    assert registry.copy_value("title") == "TEST COMMAND POST"
    assert registry.copy_value("date_label") == "NOVEMBER 1918"
    assert registry.copy_value("place_label") == "TEST SECTOR // SYNTHETIC"
    assert registry.copy_value("setting") == "Synthetic test sector, November 1918"
    assert registry.copy_value("loading_title") == "Test Deployment"
    assert registry.copy_tokens()["boot_tags"] == ["TEST ERA", "SYNTHETIC", "FIXTURE ONLY"]
    assert registry.theme()["id"] == "test_era_cartographic"
    assert registry.theme()["backdrop"] == "cartographic_table"
    assert registry.theme()["era_badge"] == "TEST 1918"
    assert registry.theme_tokens()["bg"] == "#101820"
    assert registry.map_renderer("test_1918_front") == "cartographic_grid"
    assert registry.map_config()["map_id"] == "test_sector_map"
    assert registry.default_side() == "north_compact"
    assert registry.player_sides() == ["north_compact", "south_league"]
    assert registry.side("north_compact")["short_label"] == "NORTH"
    assert registry.side("south_league")["color"] == "#D08848"
    assert registry.catalog_path("eras") == "res://game/data/eras/test_1918_front/eras.json"
    assert registry.catalog_path("roles") == "res://game/data/eras/test_1918_front/roles.json"
    assert registry.asset_root("characters") == "res://game/assets/eras/test_1918_front/characters/"
    assert registry.audio_manifest() == "res://game/assets/eras/test_1918_front/audio/manifest.json"
    assert registry.save_config()["expected_schema"] == 4
    assert registry.save_config()["era_scoped_fields"] == ["completions", "discovery", "unlocks", "onboarding_seen", "contracts_completed"]
    preload = registry.preload_manifest()
    assert preload["content"][0] == "res://game/data/eras/test_1918_front/era_profile.json"

    default_mission = registry.resolve_mission({"id": "test_assault_mission"})
    assert default_mission["era_id"] == "test_1918_front"
    assert default_mission["runtime_kind"] == "urban_field"
    assert default_mission["mission_scene"] == "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn"
    assert default_mission["map_id"] == "test_sector_map"
    assert default_mission["site_id"] == "test_pocket"
    assert default_mission["map_renderer"] == "cartographic_grid"
    assert default_mission["default_side"] == "north_compact"
    assault = registry.resolve_mission({"id": "test_assault_mission", "era": "test_1918_front", "kind": "assault"})
    assert assault["runtime_kind"] == "urban_field"
    defense = registry.resolve_mission({"id": "test_defense_mission", "kind": "defense"})
    assert defense["runtime_kind"] == "trench"
    assert defense["mission_scene"] == "res://game/tests/fixtures/multi_era/test_trench_runtime.tscn"
    override = registry.resolve_mission({"id": "test_assault_override_mission", "kind": "assault"})
    assert override["runtime_kind"] == "trench"
    by_id_only = registry.resolve_mission({"id": "test_assault_override_mission"}, "test_1918_front")
    assert by_id_only["runtime_kind"] == "trench"
    explicit = registry.resolve_mission({"id": "test_assault_mission", "kind": "assault"}, runtime_kind="trench")
    assert explicit["mission_scene"] == "res://game/tests/fixtures/multi_era/test_trench_runtime.tscn"
    def_override = registry.resolve_mission(
        {"id": "test_assault_mission", "kind": "defense", "runtime_kind": "urban_field"}
    )
    assert def_override["runtime_kind"] == "urban_field"
    with pytest.raises(EraProfileError):
        registry.resolve_mission({"id": "test_assault_mission", "runtime_kind": "unknown"})
    with pytest.raises(EraProfileError):
        registry.resolve_mission({"id": "test_assault_mission"}, runtime_kind="unknown")
    non_str_kind = registry.resolve_mission({"id": "test_assault_mission"}, runtime_kind=None)  # type: ignore[arg-type]
    assert non_str_kind["runtime_kind"] == "urban_field"
    with pytest.raises(EraProfileError):
        registry.resolve_mission({"id": "test_assault_mission", "era": "wrong_era"})
    with pytest.raises(EraProfileError):
        registry.resolve_mission({"id": "test_assault_mission", "era": "wrong_era"}, era_id="test_1918_front")

    contract = {
        "id": "test_assault_mission",
        "era": "test_1918_front",
        "mission_id": "test_assault_mission",
        "player_side": "",
        "is_hard": False,
    }
    resolved = registry.resolve_contract(contract, {"id": "test_assault_mission", "era": "test_1918_front", "kind": "assault"})
    assert resolved["era_id"] == "test_1918_front"
    assert resolved["player_side"] == "north_compact"
    assert resolved["player_side_label"] == "North Compact"
    assert resolved["player_side_short"] == "NORTH"
    assert resolved["player_side_color"] == "#4A8AD0"
    assert resolved["faction_key"] == "north"
    assert resolved["fee"] == 120
    assert resolved["optional_bonus"] == 30
    assert "reward_multiplier" not in resolved
    assert resolved["runtime_kind"] == "urban_field"
    assert resolved["theme_id"] == "test_era_cartographic"
    assert resolved["audio_bed"] == "test_front_ambience"
    assert resolved["mission_scene"].endswith("test_urban_runtime.tscn")
    south = registry.resolve_contract(
        ContractOption(
            id="test_defense_mission",
            era="test_1918_front",
            mission_id="test_defense_mission",
            player_side="south_league",
        ),
        {"id": "test_defense_mission", "kind": "defense"},
    )
    assert south["player_side_short"] == "SOUTH"
    assert south["runtime_kind"] == "trench"
    assert south["mission_scene"].endswith("test_trench_runtime.tscn")
    no_mission_id = registry.resolve_contract({"era": "test_1918_front", "player_side": "north_compact"}, {"id": "test_defense_mission", "kind": "defense"})
    assert no_mission_id["mission_id"] == "test_defense_mission"
    by_era_arg = registry.resolve_contract({"id": "c1", "mission_id": "test_assault_mission"}, era_id="test_1918_front")
    assert by_era_arg["era_id"] == "test_1918_front"
    mission_era_only = registry.resolve_contract({"id": "c2", "mission_id": "test_assault_mission"}, {"id": "test_assault_mission", "era": "test_1918_front"})
    assert mission_era_only["era_id"] == "test_1918_front"
    no_contract = registry.resolve_contract(None, {"id": "test_defense_mission", "kind": "defense"})
    assert no_contract["contract_id"] == ""
    assert no_contract["player_side"] == "north_compact"
    with pytest.raises(EraProfileError):
        registry.resolve_contract({"era": "test_1918_front", "player_side": "british_commonwealth"})
    with pytest.raises(EraProfileError):
        registry.resolve_contract({"era": "test_1918_front"}, {"id": "test_assault_mission", "era": "other"})

    plan = registry.build_loading_plan({"id": "test_assault_mission", "kind": "assault"})
    assert plan["title"] == "Test Deployment"
    assert plan["era_id"] == "test_1918_front"
    assert plan["runtime_kind"] == "urban_field"
    assert plan["mission_scene"].endswith("test_urban_runtime.tscn")
    assert plan["era_badge"] == "TEST 1918"
    assert plan["audio_bed"] == "test_front_ambience"
    plan_by_contract = registry.build_loading_plan(contract=contract)
    assert plan_by_contract["era_id"] == "test_1918_front"
    plan_by_era = registry.build_loading_plan({"id": "test_defense_mission", "kind": "defense"}, era_id="test_1918_front")
    assert plan_by_era["runtime_kind"] == "trench"
    stages = [unit["stage"] for unit in plan["units"]]
    assert "Reading local content tables" in stages
    assert resolve_game_path("res://game/tests/fixtures/multi_era/synthetic_era_profiles.json", ROOT) == FIXTURE_PATH


def test_registry_loading_errors_and_resolution_fallback(tmp_path: Path) -> None:
    with pytest.raises(EraProfileMissingFileError):
        load_era_profiles(tmp_path)
    bad = tmp_path / "era_profiles.json"
    bad.write_text("{broken", encoding="utf-8")
    with pytest.raises(EraProfileError):
        load_era_profiles(tmp_path)
    good = tmp_path / "era_profiles.json"
    good.write_text(FIXTURE_PATH.read_text(encoding="utf-8"), encoding="utf-8")
    loaded = load_era_profiles(tmp_path)
    assert loaded["default_era"] == "test_1918_front"
    registry = EraRegistry.from_file(tmp_path)
    assert registry.default_era_id == "test_1918_front"
    empty = registry.resolve("")
    assert empty["era_id"] == "test_1918_front"
    assert empty["fallback_used"] is False
    known = registry.resolve("test_1918_front")
    assert known["fallback_used"] is False
    missing = registry.resolve("missing_era", allow_fallback=True)
    assert missing["era_id"] == "test_1918_front"
    assert missing["fallback_used"] is True
    assert missing["requested_era_id"] == "missing_era"
    with pytest.raises(EraProfileError):
        registry.resolve("missing_era")
    with pytest.raises(EraProfileError):
        registry.profile("missing_era")
    with pytest.raises(EraProfileError):
        registry.resolve_mission("not a mapping")  # type: ignore[arg-type]
    with pytest.raises(EraProfileError):
        resolve_game_path("game/data/foo.json", ROOT)
    with pytest.raises(EraProfileError):
        resolve_game_path("res://../escape.json", ROOT)
    with pytest.raises(EraProfileError):
        resolve_game_path("res://game\\data\\foo.json", ROOT)
    with pytest.raises(EraProfileError):
        resolve_game_path("res:///leading.json", ROOT)


def _validate_error(data: Any, match: str | None = None) -> None:
    with pytest.raises(EraProfileValidationError) as excinfo:
        validate_era_profiles(data)
    if match is not None:
        assert match in str(excinfo.value)


def test_validate_era_profiles_rejects_registry_level_errors() -> None:
    _validate_error([], "must be an object")
    _validate_error(_registry_with(("schema",), "wrong"), "schema must be")
    _validate_error(_registry_without(("schema",)), "schema must be")
    _validate_error(_registry_with(("default_era",), ""), "default_era")
    _validate_error(_registry_without(("default_era",)), "default_era")
    _validate_error(_registry_with(("profiles",), []), "profiles must be an object")
    _validate_error(_registry_with(("profiles",), {}), "profiles must be non-empty")
    _validate_error(_registry_with(("profiles",), {"": _base_profile()}), "empty profile key")
    _validate_error(_registry_with(("default_era",), "missing_era"), "default_era")
    _validate_error(_registry_with(("profiles", "test_1918_front"), []), "must be an object")
    mismatch = _registry_with(("profiles", "test_1918_front", "era_id"), "other")
    _validate_error(mismatch, "must match its registry key")


def _default_side_not_player() -> Dict[str, Any]:
    data = _base_profile()
    data["factions"]["sides"]["neutral_side"] = {
        "label": "Neutral",
        "short_label": "NEUTRAL",
        "color": "#888888",
    }
    data["factions"]["default_side"] = "neutral_side"
    return data


def _profile_mutations() -> List[tuple[str, Dict[str, Any]]]:
    mutations: List[tuple[str, Dict[str, Any]]] = [
        ("schema", _profile_with(("schema",), "bad")),
        ("era_id_empty", _profile_with(("era_id",), "")),
        ("world_missing", _profile_without(("world",))),
        ("world_not_object", _profile_with(("world",), [])),
        ("period", _profile_with(("world", "period"), "")),
        ("region", _profile_with(("world", "region"), "")),
        ("sector", _profile_with(("world", "sector_id"), "")),
        ("year_missing", _profile_without(("world", "year"))),
        ("year_bool", _profile_with(("world", "year"), True)),
        ("year_str", _profile_with(("world", "year"), "1918")),
        ("copy_missing", _profile_without(("copy",))),
        ("copy_field", _profile_with(("copy", "tagline"), "")),
        ("boot_tags_missing", _profile_without(("copy", "boot_tags"))),
        ("boot_tags_not_list", _profile_with(("copy", "boot_tags"), "TAG")),
        ("boot_tags_empty", _profile_with(("copy", "boot_tags"), [])),
        ("boot_tags_item", _profile_with(("copy", "boot_tags"), ["OK", ""])),
        ("boot_tags_duplicate", _profile_with(("copy", "boot_tags"), ["A", "A"])),
        ("theme_missing", _profile_without(("theme",))),
        ("theme_id", _profile_with(("theme", "id"), "")),
        ("theme_backdrop", _profile_with(("theme", "backdrop"), "")),
        ("theme_emblem", _profile_with(("theme", "emblem"), "")),
        ("theme_badge", _profile_with(("theme", "era_badge"), "")),
        ("theme_audio_bed", _profile_with(("theme", "audio_bed"), "")),
        ("tokens_missing", _profile_without(("theme", "tokens"))),
        ("tokens_not_object", _profile_with(("theme", "tokens"), [])),
        ("tokens_missing_key", _profile_without(("theme", "tokens", "bg"))),
        ("tokens_bad_hex", _profile_with(("theme", "tokens", "bg"), "#XYZ")),
        ("fonts_missing", _profile_without(("theme", "fonts"))),
        ("font_missing", _profile_without(("theme", "fonts", "display"))),
        ("font_zero", _profile_with(("theme", "fonts", "display"), 0)),
        ("font_bool", _profile_with(("theme", "fonts", "display"), True)),
        ("glyphs_missing", _profile_without(("theme", "glyphs"))),
        ("glyph_missing", _profile_without(("theme", "glyphs", "company"))),
        ("factions_missing", _profile_without(("factions",))),
        ("sides_missing", _profile_without(("factions", "sides"))),
        ("sides_not_object", _profile_with(("factions", "sides"), [])),
        ("sides_empty", _profile_with(("factions", "sides"), {})),
        (
            "side_id_empty",
            _profile_with(
                (
                    "factions",
                    "sides",
                ),
                {"": {"label": "X", "short_label": "X", "color": "#112233"}},
            ),
        ),
        ("side_not_object", _profile_with(("factions", "sides", "north_compact"), [])),
        ("side_label", _profile_with(("factions", "sides", "north_compact", "label"), "")),
        ("side_short", _profile_with(("factions", "sides", "north_compact", "short_label"), "")),
        ("side_color", _profile_with(("factions", "sides", "north_compact", "color"), "blue")),
        ("side_faction_key", _profile_with(("factions", "sides", "north_compact", "faction_key"), "")),
        ("side_order", _profile_with(("factions", "sides", "north_compact", "order"), True)),
        ("player_sides_missing", _profile_without(("factions", "player_sides"))),
        ("player_sides_not_list", _profile_with(("factions", "player_sides"), "north_compact")),
        ("player_sides_empty", _profile_with(("factions", "player_sides"), [])),
        ("player_sides_unknown", _profile_with(("factions", "player_sides"), ["unknown"])),
        ("default_side_missing", _profile_without(("factions", "default_side"))),
        ("default_side_not_player", _default_side_not_player()),
        ("content_missing", _profile_without(("content",))),
        ("pack_id", _profile_with(("content", "pack_id"), "")),
        ("layout", _profile_with(("content", "layout"), "")),
        ("data_root_not_res", _profile_with(("content", "data_root"), "game/data/")),
        ("data_root_not_string", _profile_with(("content", "data_root"), 123)),
        ("catalogs_missing", _profile_without(("content", "catalogs"))),
        ("catalogs_not_object", _profile_with(("content", "catalogs"), [])),
        ("catalogs_missing_key", _profile_without(("content", "catalogs", "identity"))),
        ("catalogs_bad_path", _profile_with(("content", "catalogs", "maps"), "res://../maps.json")),
        ("asset_roots_missing", _profile_without(("content", "asset_roots"))),
        ("asset_root_missing", _profile_without(("content", "asset_roots", "audio"))),
        ("asset_root_bad_path", _profile_with(("content", "asset_roots", "audio"), "/assets/audio")),
        ("manifests_not_object", _profile_with(("content", "manifests"), [])),
        ("manifests_bad_path", _profile_with(("content", "manifests", "audio"), "res://")),
        ("provenance_not_list", _profile_with(("content", "provenance"), "res://game/a.md")),
        ("provenance_bad_path", _profile_with(("content", "provenance"), ["res://../a.md"])),
        ("map_missing", _profile_without(("map",))),
        ("map_renderer_missing", _profile_without(("map", "renderer"))),
        ("map_renderer_mismatch", _profile_with(("map", "renderer"), "other_renderer")),
        ("map_id", _profile_with(("map", "map_id"), "")),
        ("map_sector", _profile_with(("map", "sector_id"), "")),
        ("map_region", _profile_with(("map", "region_label"), "")),
        ("map_date", _profile_with(("map", "date_label"), "")),
        ("map_label", _profile_with(("map", "sector_label"), "")),
        ("audio_missing", _profile_without(("audio",))),
        ("audio_manifest_missing", _profile_without(("audio", "manifest"))),
        ("audio_manifest_bad", _profile_with(("audio", "manifest"), "res://../audio.json")),
        ("audio_schema", _profile_with(("audio", "schema"), "")),
        ("audio_runtime", _profile_with(("audio", "runtime_module"), "")),
        ("audio_bus", _profile_with(("audio", "bus_profile"), "")),
        ("audio_bed", _profile_with(("audio", "ambience_bed"), "")),
        ("audio_ui", _profile_with(("audio", "ui_profile"), "")),
        ("runtime_missing", _profile_without(("runtime",))),
        ("runtime_kind_missing", _profile_without(("runtime", "kind"))),
        ("runtime_scenes_missing", _profile_without(("runtime", "mission_runtime_scenes"))),
        ("runtime_scenes_not_object", _profile_with(("runtime", "mission_runtime_scenes"), [])),
        ("runtime_scenes_empty", _profile_with(("runtime", "mission_runtime_scenes"), {})),
        (
            "runtime_scene_key_empty",
            _profile_with(
                ("runtime", "mission_runtime_scenes"),
                {"": "res://game/a.tscn", "urban_field": "res://game/b.tscn"},
            ),
        ),
        ("runtime_scene_suffix", _profile_with(("runtime", "mission_runtime_scenes", "urban_field"), "res://game/a.txt")),
        ("runtime_scene_bad_path", _profile_with(("runtime", "mission_runtime_scenes", "urban_field"), "res://../a.tscn")),
        ("runtime_kind_unknown", _profile_with(("runtime", "kind"), "missing_kind")),
        ("mission_ids_missing", _profile_without(("runtime", "mission_ids"))),
        ("mission_ids_not_list", _profile_with(("runtime", "mission_ids"), "m1")),
        ("mission_ids_empty", _profile_with(("runtime", "mission_ids"), [])),
        ("mission_ids_duplicate", _profile_with(("runtime", "mission_ids"), ["m1", "m1"])),
        ("mission_ids_item", _profile_with(("runtime", "mission_ids"), [""])),
        ("default_mission_missing", _profile_without(("runtime", "default_mission_id"))),
        ("default_mission_unknown", _profile_with(("runtime", "default_mission_id"), "missing")),
        ("mission_kind_runtime_not_object", _profile_with(("runtime", "mission_kind_runtime"), [])),
        (
            "mission_kind_runtime_key_empty",
            _profile_with(
                ("runtime", "mission_kind_runtime"),
                {"": "urban_field", "assault": "urban_field"},
            ),
        ),
        (
            "mission_kind_runtime_unknown_kind",
            _profile_with(("runtime", "mission_kind_runtime"), {"assault": "missing"}),
        ),
        (
            "mission_override_key_empty",
            _profile_with(("runtime", "mission_overrides"), {"": "trench"}),
        ),
        (
            "mission_override_unknown_kind",
            _profile_with(("runtime", "mission_overrides"), {"m1": "missing"}),
        ),
        ("legacy_scene_bad", _profile_with(("runtime", "legacy_fallback_scene"), "res://game/a.txt")),
        ("preload_missing", _profile_without(("runtime", "preload"))),
        ("preload_not_object", _profile_with(("runtime", "preload"), [])),
        ("preload_key_missing", _profile_without(("runtime", "preload", "shaders"))),
        ("preload_not_list", _profile_with(("runtime", "preload", "shaders"), "res://game/a.gdshader")),
        ("preload_content_empty", _profile_with(("runtime", "preload", "content"), [])),
        ("preload_bad_path", _profile_with(("runtime", "preload", "audio"), ["res://../a.ogg"])),
        ("save_missing", _profile_without(("save",))),
        ("save_expected_missing", _profile_without(("save", "expected_schema"))),
        ("save_expected_bool", _profile_with(("save", "expected_schema"), True)),
        ("save_expected_zero", _profile_with(("save", "expected_schema"), 0)),
        ("save_reset_missing", _profile_without(("save", "hard_reset_below_schema"))),
        ("save_reset_negative", _profile_with(("save", "hard_reset_below_schema"), -1)),
        ("save_reset_high", _profile_with(("save", "hard_reset_below_schema"), 5)),
        ("save_active_field", _profile_with(("save", "active_era_field"), "")),
        ("save_global_required", _profile_with(("save", "company_global_fields"), [])),
        ("save_global_missing", _profile_without(("save", "company_global_fields"))),
        ("save_scoped_missing", _profile_without(("save", "era_scoped_fields"))),
        ("save_scoped_not_list", _profile_with(("save", "era_scoped_fields"), "completions")),
    ]
    return mutations


@pytest.mark.parametrize("label,profile", _profile_mutations(), ids=[label for label, _ in _profile_mutations()])
def test_validate_era_profile_rejects_invalid_variants(label: str, profile: Dict[str, Any]) -> None:
    with pytest.raises(EraProfileValidationError):
        validate_era_profile(profile, "test_1918_front")


def test_validate_era_profile_accepts_fixture_and_optional_blocks() -> None:
    profile = _base_profile()
    validate_era_profile(profile, "test_1918_front")
    validate_era_profile(profile)
    # Optional manifests/provenance/faction extras/legacy scene/runtime maps are valid.
    extra = _base_profile()
    extra["content"]["provenance"] = ["res://game/assets/eras/test_1918_front/PROVENANCE.md"]
    extra["factions"]["sides"]["north_compact"]["order"] = 2
    extra["factions"]["sides"]["north_compact"]["faction_key"] = "north_key"
    extra["runtime"]["legacy_fallback_scene"] = "res://game/src/ui/mission.tscn"
    validate_era_profile(extra, "test_1918_front")
    # Sides without optional faction_key/order and optional content/runtime maps validate too.
    minimal = _base_profile()
    minimal["factions"]["sides"]["south_league"].pop("order")
    minimal["factions"]["sides"]["south_league"].pop("faction_key")
    minimal["content"].pop("manifests")
    minimal["runtime"].pop("mission_kind_runtime")
    minimal["runtime"].pop("mission_overrides")
    validate_era_profile(minimal, "test_1918_front")
    # Base fixture has no provenance/manifests optional extras except manifests.
    assert PRODUCTION_PATH.is_file()
