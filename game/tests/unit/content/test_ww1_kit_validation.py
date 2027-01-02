"""Strict content loader validation tests for kit catalogs and mission/sector extensions."""

from __future__ import annotations

import copy
import json
from pathlib import Path
from typing import Any, Dict

import pytest

from content.era_profiles import (
    DEFAULT_KIT_PATTERNS_PATH,
    EraRegistry,
    load_era_profiles,
)
from content.loaders import (
    ContentError,
    MissingFileError,
    load_kit_patterns,
    validate_kit_patterns,
    ValidationFailedError,
)
from content.ww1_validation import (
    WW1ContentError,
    WW1MissingFileError,
    WW1ValidationError,
    load_all_ww1_content,
    load_ww1_kit,
    validate_ww1_kit,
    validate_ww1_missions,
    validate_ww1_sector,
)

ROOT = Path(__file__).resolve().parents[4]
WW1_DIR = ROOT / "game" / "data" / "eras" / "ww1"
PATTERNS_PATH = ROOT / "game" / "data" / "kit_patterns.json"
KIT_PATH = WW1_DIR / "kit_ww1.json"
SECTOR_PATH = WW1_DIR / "sector_ancre_juniper.json"
MISSIONS_PATH = WW1_DIR / "missions_ww1.json"
WEAPONS_PATH = ROOT / "game" / "data" / "weapons.json"
PATTERNS = json.loads(PATTERNS_PATH.read_text(encoding="utf-8"))
KIT = json.loads(KIT_PATH.read_text(encoding="utf-8"))
SECTOR = json.loads(SECTOR_PATH.read_text(encoding="utf-8"))
MISSIONS = json.loads(MISSIONS_PATH.read_text(encoding="utf-8"))
WEAPONS = json.loads(WEAPONS_PATH.read_text(encoding="utf-8"))


def _mutate(base: Dict[str, Any], path: tuple[Any, ...], value: Any) -> Dict[str, Any]:
    data = copy.deepcopy(base)
    target: Any = data
    for key in path[:-1]:
        target = target[key]
    target[path[-1]] = value
    return data


def _delete(base: Dict[str, Any], path: tuple[Any, ...]) -> Dict[str, Any]:
    data = copy.deepcopy(base)
    target: Any = data
    for key in path[:-1]:
        target = target[key]
    del target[path[-1]]
    return data


def _mission_mutate(mission_id: str, path: tuple[Any, ...], value: Any) -> Dict[str, Any]:
    base = copy.deepcopy(MISSIONS)
    target: Any = base["missions"][mission_id]
    for key in path[:-1]:
        target = target[key]
    target[path[-1]] = value
    return base


def _mission_delete(mission_id: str, path: tuple[Any, ...]) -> Dict[str, Any]:
    base = copy.deepcopy(MISSIONS)
    target: Any = base["missions"][mission_id]
    for key in path[:-1]:
        target = target[key]
    del target[path[-1]]
    return base


def test_shared_kit_patterns_loader_and_rejections(tmp_path: Path) -> None:
    patterns = load_kit_patterns()
    assert patterns["schema"] == "janus-kit-patterns-v1"
    assert len(patterns["capabilities"]) == 14
    assert len(patterns["mod_families"]) == 6
    assert len(patterns["patterns"]) == 10
    assert len(patterns["crew_task_templates"]) == 9
    with pytest.raises(MissingFileError):
        load_kit_patterns(tmp_path)
    (tmp_path / "kit_patterns.json").write_text("{not json", encoding="utf-8")
    with pytest.raises(ContentError):
        load_kit_patterns(tmp_path)
    for bad in ([], "bad", None):
        with pytest.raises(ValidationFailedError):
            validate_kit_patterns(bad)
    mutations = [
        (("schema",), "wrong"),
        (("capability_count",), 15),
        (("mod_family_count",), 5),
        (("pattern_count",), 9),
        (("crew_task_template_count",), 8),
        (("modifier_scale",), 10),
        (("min_kit_items",), 2),
        (("max_kit_items",), 8),
        (("max_mods_per_kit",), 3),
        (("max_traits",), 4),
        (("kit_tiers",), ["issue"]),
        (("black_powder_policies",), ["issue"]),
        (("generic_sources",), ["baseline"]),
        (("capability_rating_range",), [0, 5]),
        (("modifier_factor_clamp",), [75, 120]),
        (("tier_caps",), []),
        (("tier_caps", "max_tier_total_gain"), 0.3),
        (("tier_caps", "max_tier_domain_gain"), 2),
        (("capabilities",), []),
        (("capabilities", 0), []),
        (("capabilities", 0, "id"), ""),
        (("capabilities", 0, "kind"), ""),
        (("capabilities", 1, "id"), "assault"),
        (("mod_families", "sight", "id"), "wrong"),
        (("mod_families", "sight", "label"), ""),
        (("mod_families", "sight", "summary"), ""),
        (("mod_families", "sight", "modifiers"), {}),
        (("mod_families", "sight", "modifiers"), {"bad": 110}),
        (("mod_families", "sight", "modifiers"), {"precision": 0}),
        (("patterns", "line", "id"), "wrong"),
        (("patterns", "line", "label"), ""),
        (("patterns", "line", "summary"), ""),
        (("patterns", "line", "core_caps"), {}),
        (("patterns", "line", "core_caps"), {"bad": 1}),
        (("patterns", "line", "core_caps"), {"assault": 7}),
        (("patterns", "line", "core_any"), [{}]),
        (("patterns", "line", "core_any"), "bad"),
        (("patterns", "line", "default_mods"), []),
        (("patterns", "line", "default_mods"), ["missing"]),
        (("crew_task_templates", "hold_lane", "id"), "wrong"),
        (("crew_task_templates", "hold_lane", "fallback_model"), "none"),
        (("crew_task_templates", "hold_lane", "purpose"), ""),
        (("crew_task_templates", "hold_lane", "default_caps"), ["bad"]),
    ]
    for path, value in mutations:
        with pytest.raises(ValidationFailedError):
            validate_kit_patterns(_mutate(PATTERNS, path, value))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("extra",), 1))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_delete(PATTERNS, ("schema",)))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("mod_families", "sight"), {"id": "sight"}))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("mod_families", "extra"), {"id": "extra"}))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("patterns",), []))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("patterns", "line"), {"id": "line"}))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("crew_task_templates",), []))
    with pytest.raises(ValidationFailedError):
        validate_kit_patterns(_mutate(PATTERNS, ("crew_task_templates", "hold_lane"), {"id": "hold_lane"}))


def test_ww1_kit_loader_and_validation(tmp_path: Path) -> None:
    kit = load_ww1_kit(patterns=PATTERNS, weapons=WEAPONS)
    assert kit["era_id"] == "ww1"
    assert len(kit["supported_patterns"]) == 8
    assert set(kit["supported_patterns"]) == {
        "line",
        "marksman",
        "heavy",
        "skirmisher",
        "sapper",
        "signaller",
        "medic",
        "duelist",
    }
    assert "shield_anchor" not in kit["supported_patterns"]
    assert "reach" not in kit["supported_patterns"]
    assert kit["black_powder"] == "issue"
    assert len(kit["crew_tasks"]) == 8
    assert len(kit["mod_bindings"]) == 6
    assert len(kit["items"]) == 36
    validate_ww1_kit(kit, patterns=PATTERNS, weapons=WEAPONS)
    with pytest.raises(WW1MissingFileError):
        load_ww1_kit(tmp_path, patterns=PATTERNS, weapons=WEAPONS)
    (tmp_path / "kit_ww1.json").write_text("{bad", encoding="utf-8")
    with pytest.raises(WW1ContentError):
        load_ww1_kit(tmp_path, patterns=PATTERNS, weapons=WEAPONS)
    # Default patterns/weapons lookup from repo data.
    assert load_ww1_kit()["era_id"] == "ww1"

    bad_list = []
    for mutation in [
        (("schema",), "bad"),
        (("era_id",), "ww2"),
        (("sides",), ["british_commonwealth"]),
        (("default_side",), "german_empire"),
        (("black_powder",), "siege_only"),
        (("tier_labels",), {}),
        (("tier_labels", "issue"), ""),
        (("balance_policy",), []),
        (("balance_policy", "max_tier_total_gain"), 0.3),
        (("balance_policy", "max_tier_domain_gain"), 2),
        (("supported_patterns",), ["line"]),
        (("supported_patterns",), ["line", "line"]),
        (("supported_patterns",), ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "reach"]),
        (("pattern_fallbacks",), {"reach": "line"}),
        (("items",), {}),
        (("items", "smle_no1_mk3", "extra"), 1),
        (("items", "smle_no1_mk3", "label"), ""),
        (("items", "smle_no1_mk3", "era_id"), "other"),
        (("items", "smle_no1_mk3", "sides"), ["german_empire"]),
        (("items", "smle_no1_mk3", "sides"), ["british_commonwealth", "british_commonwealth"]),
        (("items", "smle_no1_mk3", "kind"), "magic"),
        (("items", "smle_no1_mk3", "slot_role"), "hat"),
        (("items", "smle_no1_mk3", "capabilities"), {}),
        (("items", "smle_no1_mk3", "capabilities"), {"bad": 1}),
        (("items", "smle_no1_mk3", "capabilities"), {"assault": 9}),
        (("items", "smle_no1_mk3", "firearm"), "yes"),
        (("items", "smle_no1_mk3", "asset_ref"), "game/x"),
        (("items", "smle_no1_mk3", "weapon_id"), "missing_weapon"),
        (("items", "smle_no1_mk3", "sides"), "bad"),
        (("items", "smle_no1_mk3", "capabilities"), []),
        (("pattern_bindings", "line", "label"), ""),
        (("pattern_bindings", "line", "signature"), ""),
        (("pattern_bindings", "line", "kits"), []),
        (("pattern_bindings", "line", "kits", "british_commonwealth"), {"issue": {"items": ["smle_no1_mk3"]}}),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue"), []),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "smle_no1_mk3", "mills_no5", "wire_cutters"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "missing"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "gewehr_98"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "wire_cutters", "bandolier"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "signature", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "wire_cutters", "bandolier"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "signal"), {"items": []}),
        (("items", "bandolier", "capabilities"), {"supply": 2}),
        (("items", "bandolier", "capabilities"), {"supply": 1, "armor": 1}),
        (("items", "bandolier", "kind"), "gear"),
        (("mod_bindings", "sight", "label"), ""),
        (("mod_bindings", "sight", "visual"), ""),
        (("mod_bindings", "sight", "summary"), ""),
        (("mod_bindings", "sight"), []),
        (("trait_domains",), []),
        (("trait_domains",), ["bad"]),
        (("trait_domains",), ["assault", "melee"]),
        (("crew_tasks",), []),
        (("crew_tasks", 0, "id"), "unknown"),
        (("crew_tasks", 1, "id"), "hold_lane"),
        (("crew_tasks", 0, "label"), ""),
        (("crew_tasks", 0, "caps"), []),
        (("crew_tasks", 0, "caps"), ["bad"]),
        (("crew_tasks", 0, "caps"), ["shield"]),
        (("crew_tasks", 0, "threshold"), 0),
        (("crew_tasks", 0, "threshold"), 7),
        (("crew_tasks", 0, "fast_seconds"), 0),
        (("crew_tasks", 0, "generic_seconds"), 6),
        (("crew_tasks", 0, "generic_source"), "magic"),
        (("crew_tasks", 0, "optional"), "no"),
        (("crew_tasks", 6, "optional"), False),
        (("crew_tasks", 0, "generic_source"), "aid_post"),
        (("visual_identity",), {"british_commonwealth": {}}),
        (("visual_identity", "british_commonwealth", "uniform"), ""),
        (("visual_identity", "british_commonwealth", "tier_trim"), {"issue": "x"}),
        (("visual_identity", "british_commonwealth", "tier_trim", "issue"), ""),
    ]:
        bad_list.append(_mutate(KIT, mutation[0], mutation[1]))
    bad_list.extend(
        [
            _delete(KIT, ("schema",)),
            _mutate(KIT, ("extra",), 1),
            _delete(KIT, ("pattern_bindings", "line")),
            _mutate(KIT, ("pattern_bindings", "line"), []),
            _mutate(KIT, ("items", "smle_no1_mk3"), []),
            _mutate(KIT, ("crew_tasks", 0), []),
            _mutate(KIT, ("visual_identity", "british_commonwealth"), []),
            _mutate(KIT, ("mod_bindings",), []),
        ]
    )
    for bad in bad_list:
        with pytest.raises(WW1ValidationError):
            validate_ww1_kit(bad, patterns=PATTERNS, weapons=WEAPONS)
    # Missing supported pattern definition in patterns doc.
    broken_patterns = copy.deepcopy(PATTERNS)
    del broken_patterns["patterns"]["line"]
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(KIT, patterns=broken_patterns, weapons=WEAPONS)
    bad_pattern_schema = copy.deepcopy(PATTERNS)
    bad_pattern_schema["schema"] = "wrong"
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(KIT, patterns=bad_pattern_schema)
    bad_pattern_shapes = copy.deepcopy(PATTERNS)
    bad_pattern_shapes["patterns"] = []
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(KIT, patterns=bad_pattern_shapes)
    bad_mod_families = copy.deepcopy(PATTERNS)
    bad_mod_families["mod_families"] = []
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(KIT, patterns=bad_mod_families)
    bad_family_shape = copy.deepcopy(PATTERNS)
    bad_family_shape["mod_families"]["sight"] = []
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(KIT, patterns=bad_family_shape)
    bad_mod_hook = copy.deepcopy(PATTERNS)
    bad_mod_hook["mod_families"]["sight"]["modifiers"] = {"reach": 115}
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(KIT, patterns=bad_mod_hook)
    # Non-dict kit.
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit([], patterns=PATTERNS)
    # Default patterns path missing simulation via missing data dir root is covered by load_ww1_kit.

    # Cross-era/wrong-side core contract in kit.
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(
            _mutate(KIT, ("items", "pattern_1907_bayonet", "capabilities"), {"melee": 0}),
            patterns=PATTERNS,
        )
    # Tier regression: make signature identical to veteran.
    regress = copy.deepcopy(KIT)
    regress["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["signature"]["items"] = list(
        regress["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["veteran"]["items"]
    )
    with pytest.raises(WW1ValidationError):
        validate_ww1_kit(regress, patterns=PATTERNS)


def test_ww1_sector_lanes_and_work_anchors_validation() -> None:
    validate_ww1_sector(SECTOR)
    assert len(SECTOR["lanes"]) == 4
    assert len(SECTOR["work_anchors"]) == 5
    mutations = [
        (("lanes",), []),
        (("lanes",), "bad"),
        (("lanes", 0), []),
        (("lanes", 0, "extra"), 1),
        (("lanes", 0, "kind"), "bogus"),
        (("lanes", 0, "anchor_role"), "missing_role"),
        (("lanes", 0, "spawn_lane_role"), "missing_lane"),
        (("lanes", 0, "base_weight"), 0),
        (("lanes", 0, "base_weight"), 2),
        (("lanes", 1, "id"), "lane_east"),
        (("work_anchors",), []),
        (("work_anchors", 0), []),
        (("work_anchors", 0, "extra"), 1),
        (("work_anchors", 0, "kind"), "bogus"),
        (("work_anchors", 0, "anchor_role"), "missing_role"),
        (("work_anchors", 1, "id"), "rear_staging_store"),
        (("lanes", 0), {"id": "x"}),
    ]
    for path, value in mutations:
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_mutate(SECTOR, path, value))
    with pytest.raises(WW1ValidationError):
        validate_ww1_sector(_mutate(SECTOR, ("extra",), 1))
    with pytest.raises(WW1ValidationError):
        validate_ww1_sector(_delete(SECTOR, ("lanes",)))
    with pytest.raises(WW1ValidationError):
        validate_ww1_sector(_delete(SECTOR, ("work_anchors",)))
    with pytest.raises(WW1ValidationError):
        validate_ww1_sector("bad")


def test_mission_and_sector_kit_extensions_validate() -> None:
    validate_ww1_missions(MISSIONS, sector=SECTOR)
    validate_ww1_missions(MISSIONS, sector=SECTOR, kit=KIT)
    combined = load_all_ww1_content()
    assert set(combined) == {"sector", "roles", "missions", "identity"}
    # Every mission includes exact scaling bracket table and 8 crew tasks.
    for mission_id in ("ww1_over_the_top", "ww1_stand_to"):
        mission = MISSIONS["missions"][mission_id]
        assert list(mission["player_scaling"]) == ["1", "2", "3", "4", "5", "6", "7"]
        assert len(mission["crew_tasks"]) == 8
        assert len(mission["field_stores"]) == 2
        assert mission["withdraw"]["abandon_down"]["hold_seconds"] == 3.0
        assert "difficulty_hidden" not in mission
        assert "reward_hidden" not in mission
        assert "reward_multiplier" not in mission

    mission_bad = []
    for path, value in [
        (("base_fee",), 0),
        (("hard_fee",), 100),
        (("optional_bonus",), -1),
        (("optional_label",), ""),
        (("risk",), "nightmare"),
        (("intel",), ""),
        (("hard_intel",), ""),
        (("hard_modifiers",), []),
        (("hard_modifiers", 0), []),
        (("hard_modifiers", 0, "extra"), 1),
        (("hard_modifiers", 1, "id"), "no_preliminary_barrage"),
        (("hard_modifiers", 0, "effects"), {}),
        (("hard_modifiers", 0, "effects", "enemy_hp"), 2),
        (("hard_modifiers", 0, "effects", "wire_north_gap"), "bogus"),
        (("hard_modifiers", 1, "effects", "garrison_bonus"), -1),
        (("hard_modifiers", 2, "effects", "relief_seconds_delta"), "soon"),
        (("hard_modifiers", 0, "effects"), ["bad"]),
        (("player_scaling",), {}),
        (("player_scaling",), {"1": {}}),
        (("player_scaling", "1", "wave_mult"), 0),
        (("player_scaling", "1", "active_lanes"), 0),
        (("player_scaling", "1", "extra_parallel_sites"), -1),
        (("player_scaling", "1", "enemy_hp"), 2),
        (("player_scaling", "2", "wave_mult"), 0.1),
        (("player_scaling", "2", "defender_mult"), 0.1),
        (("player_scaling", "2", "active_lanes"), 0),
        (("player_scaling", "2", "frontage"), 0),
        (("player_scaling", "2", "extra_parallel_sites"), -1),
        (("player_scaling", "7", "active_lanes"), 5),
        (("crew_tasks", 0, "id"), "unknown_task"),
        (("crew_tasks", 0, "label"), ""),
        (("crew_tasks", 0, "caps"), []),
        (("crew_tasks", 0, "caps"), ["bad"]),
        (("crew_tasks", 0, "threshold"), 0),
        (("crew_tasks", 0, "fast_seconds"), 0),
        (("crew_tasks", 0, "generic_seconds"), 6.0),
        (("crew_tasks", 0, "generic_source"), "magic"),
        (("crew_tasks", 0, "optional"), "no"),
        (("crew_tasks", 6, "optional"), False),
        (("lanes",), []),
        (("lanes", 0, "extra"), 1),
        (("lanes", 0, "lane_id"), "missing_lane"),
        (("lanes", 0, "anchor_role"), "front_line"),
        (("lanes", 0, "weight"), 0),
        (("lanes", 0, "weight"), 0.5),
        (("lanes", 1, "lane_id"), "lane_east"),
        (("field_stores",), []),
        (("field_stores", 0, "extra"), 1),
        (("field_stores", 1, "id"), "assembly_store"),
        (("field_stores", 0, "anchor_id"), "missing_anchor"),
        (("field_stores", 0, "side_selector"), "any"),
        (("field_stores", 0, "items"), []),
        (("field_stores", 0, "items", 0, "item_id"), "missing_item"),
        (("field_stores", 0, "items", 0, "item_id"), "smle_no1_mk3"),
        (("field_stores", 0, "items", 0, "uses"), 0),
        (("field_stores", 0, "items", 0, "use_seconds"), 0),
        (("field_stores", 0, "items", 0, "task_id"), "missing_task"),
        (("field_stores", 0, "items", 0, "extra"), 1),
        (("field_stores", 0, "items", 1, "item_id"), "wire_cutters"),
        (("support_calls",), []),
        (("support_calls", 0, "extra"), 1),
        (("support_calls", 0, "label"), ""),
        (("support_calls", 0, "task_id"), "missing_task"),
        (("support_calls", 0, "caps"), []),
        (("support_calls", 0, "caps"), ["bad"]),
        (("support_calls", 0, "threshold"), 0),
        (("support_calls", 0, "fast_seconds"), 0),
        (("support_calls", 0, "generic_seconds"), 4.0),
        (("support_calls", 0, "cooldown_seconds"), 0),
        (("support_calls", 0, "generic_source"), "magic"),
        (("withdraw",), []),
        (("withdraw", "extra"), True),
        (("withdraw", "team_relief"), []),
        (("withdraw", "team_relief", "requires_all_living"), False),
        (("withdraw", "team_relief", "allow_single_yank"), True),
        (("withdraw", "abandon_down"), []),
        (("withdraw", "abandon_down", "hold_seconds"), 2.0),
        (("withdraw", "abandon_down", "downed_outcome"), "dead"),
        (("withdraw", "abandon_down", "no_auto_abandon"), False),
        (("withdraw", "abandon_down", "permadeath"), False),
        (("withdraw", "disconnect_freeze"), False),
        (("withdraw", "late_join_rejected"), False),
        (("deed_events",), {}),
        (("deed_events", "unknown_event"), ["hard_extraction"]),
        (("deed_events", "capture_strongpoint"), []),
        (("deed_events", "capture_strongpoint"), ["missing_deed"]),
        (("deed_events", "capture_strongpoint"), ["took_strongpoint", "took_strongpoint"]),
    ]:
        mission_bad.append(_mission_mutate("ww1_over_the_top", path, value))
    for bad in mission_bad:
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(bad, sector=SECTOR, kit=KIT)
    # Unknown top-level field / forbidden hidden fields / legacy player multiplier.
    for forbidden in ("difficulty_hidden", "reward_hidden", "reward_multiplier", "player_level", "extra"):
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _mission_mutate("ww1_over_the_top", (forbidden,), True),
                sector=SECTOR,
                kit=KIT,
            )
    # Missing required metadata fields.
    for field in (
        "base_fee",
        "hard_fee",
        "optional_bonus",
        "optional_label",
        "risk",
        "intel",
        "hard_intel",
        "hard_modifiers",
        "player_scaling",
        "crew_tasks",
        "lanes",
        "field_stores",
        "support_calls",
        "withdraw",
        "deed_events",
    ):
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _mission_delete("ww1_over_the_top", (field,)), sector=SECTOR, kit=KIT
            )
    # Mission crew task must match kit manifest.
    mismatch = _mission_mutate("ww1_over_the_top", ("crew_tasks", 0, "fast_seconds"), 7.0)
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(mismatch, sector=SECTOR, kit=KIT)
    missing_task = copy.deepcopy(MISSIONS)
    missing_task["missions"]["ww1_over_the_top"]["crew_tasks"] = missing_task["missions"]["ww1_over_the_top"]["crew_tasks"][:-1]
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(missing_task, sector=SECTOR, kit=KIT)
    # Field-store cross-era/wrong-side validation against kit manifest.
    cross_era_kit = copy.deepcopy(KIT)
    cross_era_kit["items"]["wire_cutters"]["era_id"] = "other_era"
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(MISSIONS, sector=SECTOR, kit=cross_era_kit)
    wrong_side_kit = copy.deepcopy(KIT)
    wrong_side_kit["items"]["wire_cutters"]["sides"] = ["british_commonwealth"]
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(MISSIONS, sector=SECTOR, kit=wrong_side_kit)
    # Sector lane mismatch (when sector has fewer lanes than mission scaling needs).
    short_sector = copy.deepcopy(SECTOR)
    short_sector["lanes"] = short_sector["lanes"][:3]
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(MISSIONS, sector=short_sector, kit=KIT)
    # Support call task must exist in kit tasks.
    bad_kit_tasks = copy.deepcopy(KIT)
    bad_kit_tasks["crew_tasks"] = bad_kit_tasks["crew_tasks"][:-1]
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(MISSIONS, sector=SECTOR, kit=bad_kit_tasks)
    # Non-object mission inputs.
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(
            _mission_mutate("ww1_over_the_top", ("hard_modifiers", 0, "effects"), "bad"),
            sector=SECTOR,
            kit=KIT,
        )


def test_mission_validation_without_sector_context_accepts_extensions() -> None:
    validate_ww1_missions(MISSIONS)
    validate_ww1_missions(MISSIONS, kit=KIT)
    bad = _mission_mutate("ww1_over_the_top", ("lanes", 0, "anchor_role"), "")
    with pytest.raises(WW1ValidationError):
        validate_ww1_missions(bad)


def test_era_registry_kit_paths_and_loading_plan() -> None:
    registry = EraRegistry.from_file()
    assert registry.kit_manifest_path() == "res://game/data/eras/ww1/kit_ww1.json"
    assert registry.kit_patterns_path() == "res://game/data/kit_patterns.json"
    assert registry.catalog_path("kit") == "res://game/data/eras/ww1/kit_ww1.json"
    plan = registry.build_loading_plan(
        {"id": "ww1_over_the_top", "era": "ww1", "kind": "assault"}
    )
    assert plan["kit_manifest"] == "res://game/data/eras/ww1/kit_ww1.json"
    assert plan["kit_patterns"] == "res://game/data/kit_patterns.json"
    content_paths = {unit["path"] for unit in plan["units"]}
    assert "res://game/data/kit_patterns.json" in content_paths
    assert "res://game/data/eras/ww1/kit_ww1.json" in content_paths
    raw = load_era_profiles()
    del raw["profiles"]["ww1"]["content"]["catalogs"]["kit_patterns"]
    fallback_registry = EraRegistry(raw)
    assert fallback_registry.kit_patterns_path() == DEFAULT_KIT_PATTERNS_PATH
    synthetic_raw = json.loads(
        (ROOT / "game" / "tests" / "fixtures" / "multi_era" / "synthetic_era_profiles.json").read_text(
            encoding="utf-8"
        )
    )
    synthetic_registry = EraRegistry(synthetic_raw)
    assert (
        synthetic_registry.kit_manifest_path()
        == "res://game/tests/fixtures/multi_era/synthetic_kit_test_1918.json"
    )
    synthetic_plan = synthetic_registry.build_loading_plan(
        {"id": "test_assault_mission", "era": "test_1918_front", "kind": "assault"}
    )
    assert synthetic_plan["kit_manifest"].endswith("synthetic_kit_test_1918.json")
    assert synthetic_plan["kit_patterns"] == "res://game/data/kit_patterns.json"
