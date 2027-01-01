"""Pure rules tests for universal kit patterns, era manifests and resolution."""

from __future__ import annotations

import copy
import json
from pathlib import Path
from typing import Any, Dict

import pytest

from core import kit_patterns as kp

ROOT = Path(__file__).resolve().parents[4]
PATTERNS_PATH = ROOT / "game" / "data" / "kit_patterns.json"
WW1_KIT_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "kit_ww1.json"
SYNTHETIC_KIT_PATH = ROOT / "game" / "tests" / "fixtures" / "multi_era" / "synthetic_kit_test_1918.json"


def _load(path: Path) -> Dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


PATTERNS = _load(PATTERNS_PATH)
WW1 = _load(WW1_KIT_PATH)
SYNTHETIC = _load(SYNTHETIC_KIT_PATH)


def _recipe(**overrides: Any) -> Dict[str, Any]:
    recipe = {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0}
    recipe.update(overrides)
    return recipe


def _trait_catalog() -> Dict[str, Any]:
    return {
        "schema": "janus-company-traits-v1",
        "traits": {
            trait_id: {
                "id": trait_id,
                "label": trait_id.replace("_", " ").title(),
                "kind": spec["kind"],
                "capability_modifiers": dict(spec["modifiers"]),
                "capability_grants": dict(spec["grants"]),
            }
            for trait_id, spec in kp.SHARED_TRAITS.items()
        },
    }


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


def test_catalog_constants_and_validation() -> None:
    kp.validate_patterns(PATTERNS)
    assert len(PATTERNS["capabilities"]) == 14
    assert len(PATTERNS["mod_families"]) == 6
    assert len(PATTERNS["patterns"]) == 10
    assert len(PATTERNS["crew_task_templates"]) == 9
    assert kp.CAPABILITIES == tuple(cap["id"] for cap in PATTERNS["capabilities"])
    assert kp.MOD_FAMILY_IDS == tuple(PATTERNS["mod_families"].keys())
    assert kp.PATTERN_IDS == tuple(PATTERNS["patterns"].keys())
    assert kp.CREW_TASK_IDS == tuple(PATTERNS["crew_task_templates"].keys())
    # No era ids or concrete items in the shared catalog.
    raw = PATTERNS_PATH.read_text(encoding="utf-8")
    assert "ww1" not in raw
    assert "smle" not in raw


@pytest.mark.parametrize(
    "mutation",
    [
        ("schema",),
        ("capability_count",),
        ("mod_family_count",),
        ("pattern_count",),
        ("crew_task_template_count",),
        ("kit_tiers",),
        ("tier_caps", "max_tier_total_gain"),
        ("tier_caps", "max_tier_domain_gain"),
        ("capability_rating_range",),
        ("modifier_factor_clamp",),
        ("modifier_scale",),
        ("min_kit_items",),
        ("max_kit_items",),
        ("max_mods_per_kit",),
        ("max_traits",),
        ("black_powder_policies",),
        ("generic_sources",),
        ("capabilities",),
        ("mod_families",),
        ("patterns",),
        ("crew_task_templates",),
    ],
)
def test_catalog_rejects_bad_top_level_fields(mutation: tuple[Any, ...]) -> None:
    data = _mutate(PATTERNS, mutation, "bad")
    with pytest.raises(kp.KitPatternError):
        kp.validate_patterns(data)


def test_catalog_rejects_wrong_values_and_shapes() -> None:
    for path, value in [
        (("kit_tiers",), ["bad"]),
        (("capability_rating_range",), [0, 5]),
        (("modifier_factor_clamp",), [75, 120]),
        (("black_powder_policies",), ["issue"]),
        (("generic_sources",), ["baseline"]),
        (("capabilities",), [{"id": "assault", "label": "A", "kind": "combat"}]),
        (("mod_families",), {"sight": PATTERNS["mod_families"]["sight"]}),
        (("crew_task_templates",), {"hold_lane": PATTERNS["crew_task_templates"]["hold_lane"]}),
        (("mod_families", "sight"), []),
        (("patterns", "line"), []),
        (("crew_task_templates", "hold_lane"), []),
        (("capabilities", 0), []),
    ]:
        with pytest.raises(kp.KitPatternError):
            kp.validate_patterns(_mutate(PATTERNS, path, value))


def test_catalog_rejects_structural_errors() -> None:
    with pytest.raises(kp.KitPatternError):
        kp.validate_patterns([])
    with pytest.raises(kp.KitPatternError):
        kp.validate_patterns({"schema": kp.PATTERNS_SCHEMA})
    with pytest.raises(kp.KitPatternError):
        kp.validate_patterns(_mutate(PATTERNS, ("extra",), 1))
    mutations = [
        (("capabilities", 0, "id"), "bad"),
        (("capabilities", 0, "label"), ""),
        (("capabilities", 1, "id"), "assault"),
        (("capabilities", 0, "extra"), "x"),
        (("mod_families", "sight", "id"), "bad"),
        (("mod_families", "sight", "label"), ""),
        (("mod_families", "sight", "summary"), ""),
        (("mod_families", "sight", "modifiers"), {}),
        (("mod_families", "sight", "modifiers"), {"bad": 110}),
        (("mod_families", "sight", "modifiers"), {"precision": 0}),
        (("mod_families", "sight"), {"id": "sight"}),
        (("patterns", "line", "id"), "bad"),
        (("patterns", "line", "label"), ""),
        (("patterns", "line", "summary"), ""),
        (("patterns", "line", "core_caps"), {}),
        (("patterns", "line", "core_caps"), {"bad": 1}),
        (("patterns", "line", "core_caps"), {"assault": 7}),
        (("patterns", "line", "core_any"), [{}]),
        (("patterns", "line", "core_any"), [{"bad": 2}]),
        (("patterns", "line", "core_any"), [{"shield": 7}]),
        (("patterns", "line", "default_mods"), []),
        (("patterns", "line", "default_mods"), ["missing"]),
        (("crew_task_templates", "hold_lane", "id"), "bad"),
        (("crew_task_templates", "hold_lane", "purpose"), ""),
        (("crew_task_templates", "hold_lane", "fallback_model"), "none"),
        (("crew_task_templates", "hold_lane", "default_caps"), []),
        (("crew_task_templates", "hold_lane", "default_caps"), ["missing"]),
    ]
    for path, value in mutations:
        with pytest.raises(kp.KitPatternError):
            kp.validate_patterns(_mutate(PATTERNS, path, value))
    with pytest.raises(kp.KitPatternError):
        kp.validate_patterns(_mutate(PATTERNS, ("patterns",), []))
    with pytest.raises(kp.KitPatternError):
        kp.validate_patterns(_mutate(PATTERNS, ("patterns",), {"line": {}}))


def test_trait_catalog_validation_and_shapes() -> None:
    catalog = _trait_catalog()
    domains = kp.validate_trait_catalog(catalog)
    assert domains["stretcher_bearer"] == ("aid",)
    assert "precision" in domains["steady_nerves"]
    assert kp.validate_trait_catalog(lambda: {"traits": catalog["traits"]}) == domains
    list_catalog = {
        "traits": [
            {
                "id": trait_id,
                "kind": spec["kind"],
                "label": trait_id,
                "modifiers": dict(spec["modifiers"]),
                "grants": dict(spec["grants"]),
            }
            for trait_id, spec in kp.SHARED_TRAITS.items()
        ]
    }
    assert kp.validate_trait_catalog(list_catalog) == domains
    # Direct mapping form.
    direct = {
        trait_id: {
            "kind": spec["kind"],
            "label": trait_id,
            "modifiers": dict(spec["modifiers"]),
            "grants": dict(spec["grants"]),
        }
        for trait_id, spec in kp.SHARED_TRAITS.items()
    }
    assert kp.validate_trait_catalog(direct) == domains

    bad_catalogs = [
        [],
        {"schema": "bad"},
        _mutate(catalog, ("traits", "steady_nerves", "id"), "keen_eye"),
        _mutate(catalog, ("traits", "steady_nerves", "kind"), "odd"),
        _mutate(catalog, ("traits", "steady_nerves", "label"), ""),
        _mutate(catalog, ("traits", "steady_nerves", "capability_modifiers"), {}),
        _mutate(catalog, ("traits", "steady_nerves", "capability_modifiers"), {"bad": 110}),
        _mutate(catalog, ("traits", "steady_nerves", "capability_modifiers"), {"precision": 0}),
        _mutate(catalog, ("traits", "steady_nerves", "capability_grants"), {"bad": 1}),
        _mutate(catalog, ("traits", "steady_nerves", "capability_grants"), {"precision": -1}),
        _mutate(catalog, ("traits", "steady_nerves", "kind"), "flaw"),
        _delete(catalog, ("traits", "steady_nerves")),
    ]
    for bad in bad_catalogs:
        with pytest.raises(kp.KitPatternError):
            kp.validate_trait_catalog(bad)
    with pytest.raises(kp.KitPatternError):
        kp.validate_trait_catalog({"traits": [{"id": "x"}]})
    with pytest.raises(kp.KitPatternError):
        kp.validate_trait_catalog(_mutate(catalog, ("traits", "steady_nerves"), {"kind": "positive"}))


def test_validate_traits_errors() -> None:
    assert kp.validate_traits([]) == []
    assert kp.validate_traits(["steady_nerves", "keen_eye"]) == ["steady_nerves", "keen_eye"]
    for bad in (
        ["unknown"],
        ["steady_nerves", "steady_nerves"],
        ["steady_nerves", "keen_eye", "gentle_hands", "strong_back"],
        [""],
    ):
        with pytest.raises(kp.KitPatternError):
            kp.validate_traits(bad)


def test_validate_recipe_happy_and_errors() -> None:
    valid = kp.validate_recipe(_recipe(), patterns=PATTERNS)
    assert valid == _recipe()
    assert kp.validate_recipe(
        _recipe(mods=["load", "care"], wear=3),
        patterns=PATTERNS,
        manifest=WW1,
        trait_ids=["steady_nerves"],
        era_id="ww1",
        side="british_commonwealth",
    )["mods"] == ["load", "care"]
    # Forbidden concrete fields / slots / legacy fields.
    for extra in ({"items": ["x"]}, {"slots": {}}, {"primary": "smle_no1_mk3"}, {"equipment": []}):
        bad = _recipe()
        bad.update(extra)
        with pytest.raises(kp.KitPatternError):
            kp.validate_recipe(bad, patterns=PATTERNS)
    for path, value in [
        (("tier",), "elite"),
        (("wear",), -1),
        (("wear",), True),
        (("pattern_id",), "mounted"),
        (("pattern_id",), ""),
        (("mods",), ["sight", "sight"]),
        (("mods",), ["sight", "grip", "load"]),
        (("mods",), ["bogus"]),
        (("mods",), "sight"),
    ]:
        with pytest.raises(kp.KitPatternError):
            kp.validate_recipe(_mutate(_recipe(), path, value), patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_delete(_recipe(), ("wear",)), patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(), patterns=PATTERNS, trait_ids=["unknown"])
    assert kp.validate_recipe(_recipe())["pattern_id"] == "line"
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(pattern_id="missing_pattern"))
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(), patterns=PATTERNS, manifest=WW1, era_id="other", side="british_commonwealth")
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(), patterns=PATTERNS, manifest=WW1, era_id="ww1", side="other")
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(pattern_id="shield_anchor"), patterns=PATTERNS, manifest=WW1)
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(mods=["sight"]), patterns=PATTERNS, manifest={"era_id": "x", "sides": ["a"], "supported_patterns": ["line"], "mod_bindings": {}}, era_id="x", side="a")
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(), patterns=PATTERNS, manifest={"era_id": "x", "sides": ["a"], "supported_patterns": ["line"], "mod_bindings": "bad"}, era_id="x", side="a")
    with pytest.raises(kp.KitPatternError):
        kp.validate_recipe(_recipe(), patterns=PATTERNS, manifest="not-a-map")


def test_pattern_deployable_and_fallback_rules() -> None:
    assert kp.is_pattern_deployable("line", WW1) is True
    assert kp.is_pattern_deployable("shield_anchor", WW1) is False
    assert kp.is_pattern_deployable("heavy", SYNTHETIC) is True
    assert kp.is_pattern_deployable("reach", SYNTHETIC) is False
    assert kp.is_pattern_deployable("reach", {"supported_patterns": ["line"], "pattern_fallbacks": {"reach": "missing"}}) is False
    assert kp.is_pattern_deployable("line", {"supported_patterns": ["line"], "pattern_fallbacks": {"reach": "missing"}}) is True
    assert kp.is_pattern_deployable("line", {"supported_patterns": ["line"]}) is True


def test_resolve_kit_all_ww1_and_synthetic_patterns() -> None:
    for manifest in (WW1, SYNTHETIC):
        era_id = manifest["era_id"]
        for side in manifest["sides"]:
            for pattern in manifest["supported_patterns"]:
                for tier in kp.TIERS:
                    resolved = kp.resolve_kit(
                        _recipe(pattern_id=pattern, tier=tier),
                        [],
                        manifest,
                        era_id,
                        side,
                        patterns=PATTERNS,
                        merc_uuid="merc-x",
                    )
                    assert resolved["errors"] == []
                    assert resolved["era_id"] == era_id
                    assert resolved["side"] == side
                    assert resolved["pattern_id"] == pattern
                    assert resolved["fallback_used"] is False
                    assert resolved["revive_capable"] == (pattern == "medic")
                    assert resolved["revive_channel_seconds"] == 4.0
                    assert resolved["tier_label"] == manifest["tier_labels"][tier]
                    assert len(resolved["items"]) == len(resolved["labels"])
                    assert resolved["pattern_label"] in resolved["soft_labels"]
                    assert resolved["visual"]["tier_trim"] == manifest["visual_identity"][side]["tier_trim"][tier]
                    assert all(
                        isinstance(resolved["base_capabilities"][cap], int) for cap in kp.CAPABILITIES
                    )
                    assert set(resolved["effective_capabilities"]) == set(kp.CAPABILITIES)


def test_resolve_kit_traits_mods_clamps_and_labels() -> None:
    resolved = kp.resolve_kit(
        _recipe(pattern_id="line", mods=["care"], wear=2),
        ["stretcher_bearer"],
        WW1,
        "ww1",
        "british_commonwealth",
        patterns=PATTERNS,
    )
    assert resolved["base_capabilities"]["aid"] == 0
    assert resolved["base_with_grants"]["aid"] == 2
    assert resolved["modifier_factors"]["aid"] == 125
    assert resolved["effective_capabilities"]["aid"] == 2.5
    assert resolved["revive_capable"] is True
    assert resolved["revive_channel_seconds"] == 3.0
    assert resolved["has_stretcher_bearer"] is True
    assert resolved["active_trait_domains"] == ["aid"]
    assert "Stretcher-Bearer" in resolved["soft_labels"]
    assert resolved["mod_labels"] == ["Field Dressing"]

    clamped_high = kp.resolve_kit(
        _recipe(pattern_id="medic", tier="veteran", mods=["care"]),
        ["gentle_hands", "stretcher_bearer"],
        WW1,
        "ww1",
        "british_commonwealth",
        patterns=PATTERNS,
    )
    assert clamped_high["modifier_factors"]["aid"] == 125
    assert clamped_high["effective_capabilities"]["aid"] == 6.25
    clamped_low = kp.resolve_kit(
        _recipe(pattern_id="skirmisher"),
        ["loud_footed", "game_leg"],
        WW1,
        "ww1",
        "british_commonwealth",
        patterns=PATTERNS,
    )
    assert clamped_low["modifier_factors"]["stealth"] == 75
    assert clamped_low["effective_capabilities"]["stealth"] == 1.5

    fallback = kp.resolve_kit(
        _recipe(pattern_id="heavy", tier="veteran"),
        [],
        SYNTHETIC,
        "test_1918_front",
        "north_compact",
        patterns=PATTERNS,
    )
    assert fallback["pattern_id"] == "heavy"
    assert fallback["resolved_pattern_id"] == "line"
    assert fallback["fallback_used"] is True
    assert fallback["pattern_label"] == "Frontier Line"
    preview_default = kp.resolve_candidate_preview(
        _recipe(),
        [],
        SYNTHETIC,
        "test_1918_front",
        patterns=PATTERNS,
    )
    assert preview_default["side"] == "north_compact"
    preview_side = kp.resolve_candidate_preview(
        _recipe(),
        [],
        SYNTHETIC,
        "test_1918_front",
        "south_league",
        patterns=PATTERNS,
    )
    assert preview_side["side"] == "south_league"


def test_resolve_kit_rejections_cross_era_wrong_side_and_unknowns() -> None:
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], WW1, "other-era", "british_commonwealth", patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], WW1, "ww1", "other-side", patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(pattern_id="shield_anchor"), [], WW1, "ww1", "british_commonwealth", patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], "not-map", "ww1", "british_commonwealth", patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], {}, "ww1", "british_commonwealth", patterns=PATTERNS)

    # Missing territory/keys in manifest.
    no_binding = copy.deepcopy(WW1)
    del no_binding["pattern_bindings"]["line"]
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], no_binding, "ww1", "british_commonwealth", patterns=PATTERNS)
    wrong_kit_side = copy.deepcopy(WW1)
    del wrong_kit_side["pattern_bindings"]["line"]["kits"]["british_commonwealth"]
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], wrong_kit_side, "ww1", "british_commonwealth", patterns=PATTERNS)
    missing_tier = copy.deepcopy(WW1)
    del missing_tier["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["issue"]
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], missing_tier, "ww1", "british_commonwealth", patterns=PATTERNS)
    missing_items = copy.deepcopy(WW1)
    del missing_items["items"]
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], missing_items, "ww1", "british_commonwealth", patterns=PATTERNS)
    unknown_item = copy.deepcopy(WW1)
    unknown_item["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["issue"]["items"][0] = "missing_item"
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], unknown_item, "ww1", "british_commonwealth", patterns=PATTERNS)
    cross_era = copy.deepcopy(WW1)
    cross_era["items"]["smle_no1_mk3"]["era_id"] = "other_era"
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], cross_era, "ww1", "british_commonwealth", patterns=PATTERNS)
    wrong_side = copy.deepcopy(WW1)
    wrong_side["items"]["smle_no1_mk3"]["sides"] = ["german_empire"]
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], wrong_side, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_rating = copy.deepcopy(WW1)
    bad_rating["items"]["smle_no1_mk3"]["capabilities"]["assault"] = 7
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_rating, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_cap = copy.deepcopy(WW1)
    bad_cap["items"]["smle_no1_mk3"]["capabilities"]["laser"] = 2
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_cap, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_label = copy.deepcopy(WW1)
    bad_label["items"]["smle_no1_mk3"]["label"] = ""
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_label, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_caps_obj = copy.deepcopy(WW1)
    bad_caps_obj["items"]["smle_no1_mk3"]["capabilities"] = []
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_caps_obj, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_mod_binding = copy.deepcopy(WW1)
    bad_mod_binding["mod_bindings"]["load"]["label"] = ""
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(mods=["load"]), [], bad_mod_binding, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_mod_label_obj = copy.deepcopy(WW1)
    bad_mod_label_obj["mod_bindings"]["load"] = []
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(mods=["load"]), [], bad_mod_label_obj, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_visual = copy.deepcopy(WW1)
    del bad_visual["visual_identity"]["british_commonwealth"]
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_visual, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_tier_labels = copy.deepcopy(WW1)
    bad_tier_labels["tier_labels"]["issue"] = ""
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_tier_labels, "ww1", "british_commonwealth", patterns=PATTERNS)
    bad_pattern_label = copy.deepcopy(WW1)
    bad_pattern_label["pattern_bindings"]["line"]["label"] = ""
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), [], bad_pattern_label, "ww1", "british_commonwealth", patterns=PATTERNS)
    # Invalid fallback target in manifest.
    bad_fallback = copy.deepcopy(SYNTHETIC)
    bad_fallback["pattern_fallbacks"] = {"heavy": "missing"}
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(pattern_id="heavy"), [], bad_fallback, "test_1918_front", "north_compact", patterns=PATTERNS)
    bad_fallback_type = copy.deepcopy(SYNTHETIC)
    bad_fallback_type["pattern_fallbacks"] = []
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(pattern_id="heavy"), [], bad_fallback_type, "test_1918_front", "north_compact", patterns=PATTERNS)
    # Trait catalog shape unknown capability during resolution.
    bad_catalog = _trait_catalog()
    bad_catalog["traits"]["steady_nerves"]["capability_modifiers"]["laser"] = 110
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), ["steady_nerves"], WW1, "ww1", "british_commonwealth", patterns=PATTERNS, trait_catalog=bad_catalog)
    bad_grant_catalog = _trait_catalog()
    bad_grant_catalog["traits"]["stretcher_bearer"]["capability_grants"] = {"laser": 2}
    with pytest.raises(kp.KitPatternError):
        kp.resolve_kit(_recipe(), ["stretcher_bearer"], WW1, "ww1", "british_commonwealth", patterns=PATTERNS, trait_catalog=bad_grant_catalog)
    bad_base_catalog = _trait_catalog()
    bad_base_catalog["traits"]["steady_nerves"]["capability_modifiers"]["precision"] = 110
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({"precision": "bad"}, ["steady_nerves"])
    # Catalog/list trait specs direct forms.
    list_catalog = _trait_catalog()["traits"]
    assert kp.apply_trait_modifiers({"precision": 2}, ["steady_nerves"], trait_catalog=list_catalog)[
        "effective_capabilities"
    ]["precision"] == 2.2
    list_form = [dict(value, id=key) for key, value in list_catalog.items()]
    assert kp.apply_trait_modifiers({"precision": 2}, ["steady_nerves"], trait_catalog={"traits": list_form})[
        "effective_capabilities"
    ]["precision"] == 2.2


def test_modifier_math_helpers() -> None:
    assert kp.combine_modifier_percent([]) == 100
    assert kp.combine_modifier_percent([110]) == 110
    assert kp.combine_modifier_percent([110, 115]) == 125
    assert kp.combine_modifier_percent([125]) == 125
    assert kp.combine_modifier_percent([130]) == 125
    assert kp.combine_modifier_percent([70]) == 75
    assert kp.combine_modifier_percent([110, 80]) == 88
    with pytest.raises(kp.KitPatternError):
        kp.combine_modifier_percent([0])
    with pytest.raises(kp.KitPatternError):
        kp.combine_modifier_percent([True])
    assert kp.effective_rating(3, 110) == 3.3
    assert kp.effective_rating(2, 75) == 1.5
    with pytest.raises(kp.KitPatternError):
        kp.effective_rating("3", 100)
    with pytest.raises(kp.KitPatternError):
        kp.effective_rating(3, 100.5)
    assert kp.threshold_met(2, 100, 2) is True
    assert kp.threshold_met(2, 110, 2) is True
    assert kp.threshold_met(2, 99, 2) is False
    assert kp.threshold_met(1, 125, 2) is False
    with pytest.raises(kp.KitPatternError):
        kp.threshold_met("2", 100, 2)
    with pytest.raises(kp.KitPatternError):
        kp.threshold_met(2, 100.5, 2)


def test_apply_trait_modifiers_errors_and_shapes() -> None:
    applied = kp.apply_trait_modifiers(
        {"assault": 3, "precision": 2, "aid": 0},
        ["stretcher_bearer", "steady_nerves"],
        ["sight", "care"],
        patterns=PATTERNS,
    )
    assert applied["base_with_grants"]["aid"] == 2
    assert applied["effective_capabilities"]["aid"] == 2.5
    assert applied["effective_capabilities"]["precision"] == 2.5
    assert applied["factor_pct"]["precision"] == 125
    assert applied["factor_pct"]["assault"] == 100
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["steady_nerves"], ["sight", "grip", "load"], patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["steady_nerves"], ["bogus"], patterns=PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["unknown"], [])
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({"assault": True}, [], [])
    # Callable trait catalog is accepted by helper.
    assert kp.apply_trait_modifiers({"aid": 2}, ["stretcher_bearer"], trait_catalog=_trait_catalog)["effective_capabilities"]["aid"] == 2.2
    direct = _trait_catalog()["traits"]
    list_form = [dict(value, id=key) for key, value in direct.items()]
    assert kp.apply_trait_modifiers({"aid": 2}, ["stretcher_bearer"], trait_catalog={"traits": list_form})[
        "effective_capabilities"
    ]["aid"] == 2.2
    bad_spec_catalog = _trait_catalog()
    bad_spec_catalog["traits"]["steady_nerves"]["capability_modifiers"] = {"laser": 110}
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({"precision": 2}, ["steady_nerves"], trait_catalog=bad_spec_catalog)
    bare_grant_catalog = _trait_catalog()
    bare_grant_catalog["traits"]["stretcher_bearer"]["capability_grants"] = {"laser": 2}
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["stretcher_bearer"], trait_catalog=bare_grant_catalog)
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["steady_nerves"], trait_catalog="bad")
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["missing_trait"], trait_catalog={"traits": [{"id": "steady_nerves", "modifiers": {}}]})
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({}, ["steady_nerves"], trait_catalog={"traits": "bad"})


def test_active_trait_domains_and_soft_labels() -> None:
    assert kp.derive_active_trait_domains(
        ["strong_back", "stretcher_bearer"],
        {"supply": 3, "armor": 0, "aid": 2},
    ) == ["aid", "supply"]
    assert kp.derive_active_trait_domains(
        ["strong_back"],
        {"supply": 3, "armor": 4},
        trait_domains=["supply"],
    ) == ["supply"]
    with pytest.raises(kp.KitPatternError):
        kp.derive_active_trait_domains(["unknown"], {})
    with pytest.raises(kp.KitPatternError):
        kp.derive_active_trait_domains([], {}, trait_domains="bad")

    resolved = kp.resolve_kit(_recipe(pattern_id="line"), [], WW1, "ww1", "british_commonwealth", patterns=PATTERNS)
    labels = kp.derive_soft_labels(
        resolved["effective_capabilities"],
        WW1,
        patterns=PATTERNS,
        pattern_id="line",
        revive_capable=False,
    )
    assert labels[0] == "Line Rifleman"
    assert "Stretcher-Bearer" not in labels
    labels_with_revive = kp.derive_soft_labels(
        resolved["effective_capabilities"],
        WW1,
        patterns=PATTERNS,
        pattern_id="line",
        revive_capable=True,
    )
    assert "Stretcher-Bearer" in labels_with_revive
    only_label = kp.derive_soft_labels(resolved["effective_capabilities"], WW1, pattern_id="line")
    assert only_label == ["Line Rifleman"]
    assert kp.derive_soft_labels({}, WW1) == []
    bad_manifest = {"pattern_bindings": []}
    with pytest.raises(kp.KitPatternError):
        kp.derive_soft_labels({}, bad_manifest)
    no_binding_manifest = {"supported_patterns": ["line", "medic"], "pattern_bindings": {"medic": "bad"}}
    assert kp.derive_soft_labels({"aid": 4}, no_binding_manifest, patterns=PATTERNS) == []
    missing_binding_config = {
        "pattern_bindings": {"line": {"label": "L"}, "medic": {"label": "M"}},
        "supported_patterns": ["line", "medic"],
    }
    patterns_medic = copy.deepcopy(PATTERNS)
    assert kp.derive_soft_labels({"aid": 4}, missing_binding_config, patterns=patterns_medic, pattern_id="line") == ["L", "M"]
    # Shape check on pattern definitions via catalog partial.
    shape = {"supported_patterns": ["line", "medic"], "pattern_bindings": {"line": {"label": "L"}, "medic": {"label": ""}}}
    assert kp.derive_soft_labels({"aid": 4}, shape, patterns=patterns_medic, pattern_id="line") == ["L"]
    weird_patterns = copy.deepcopy(PATTERNS)
    weird_patterns["patterns"]["medic"]["core_caps"] = {"aid": 99}
    assert kp.derive_soft_labels({"aid": 4}, shape, patterns=weird_patterns, pattern_id="line", revive_capable=False) == ["L"]
    # Lines with missing pattern_defs entry skipped.
    partial_patterns = copy.deepcopy(PATTERNS)
    del partial_patterns["patterns"]["medic"]
    assert kp.derive_soft_labels(
        {"aid": 4}, shape, patterns=partial_patterns, pattern_id="line", revive_capable=True
    ) == ["L"]


def test_coverage_board_and_tier_delta() -> None:
    solo = kp.resolve_kit(_recipe(), [], WW1, "ww1", "british_commonwealth", patterns=PATTERNS, merc_uuid="P1")
    medic = kp.resolve_kit(_recipe(pattern_id="medic"), [], WW1, "ww1", "british_commonwealth", patterns=PATTERNS, merc_uuid="P2")
    board = kp.coverage_board([solo], WW1, patterns=PATTERNS)
    assert board["era_id"] == "ww1"
    assert len(board["rows"]) == 8
    rows = {row["task_id"]: row for row in board["rows"]}
    assert rows["hold_lane"]["generic_fallback"] is False
    assert rows["hold_lane"]["carriers"][0]["merc_uuid"] == "P1"
    assert rows["call_support"]["generic_fallback"] is True
    assert any("no qualified reviver" in warning for warning in board["warnings"])
    assert any("no fast" in warning for warning in board["warnings"])

    squad = kp.coverage_board([solo, medic], WW1, patterns=PATTERNS)
    treat_row = {row["task_id"]: row for row in squad["rows"]}["treat_casualty"]
    assert treat_row["optional"] is True
    assert treat_row["carriers"][0]["merc_uuid"] == "P2"
    assert "no qualified reviver: downed casualties cannot be recovered" not in squad["warnings"]

    no_treat = copy.deepcopy(WW1)
    no_treat["crew_tasks"] = [task for task in no_treat["crew_tasks"] if task["id"] != "treat_casualty"]
    board_no_treat = kp.coverage_board([solo], no_treat, patterns=PATTERNS)
    assert "no qualified reviver: downed casualties cannot be recovered" not in board_no_treat["warnings"]
    with pytest.raises(kp.KitPatternError):
        kp.coverage_board([solo], "bad")
    with pytest.raises(kp.KitPatternError):
        kp.coverage_board([solo], {"era_id": "x", "crew_tasks": ["bad"]})

    issue = solo["base_capabilities"]
    signature = kp.resolve_kit(_recipe(tier="signature"), [], WW1, "ww1", "british_commonwealth", patterns=PATTERNS)[
        "base_capabilities"
    ]
    delta = kp.tier_power_delta(issue, signature)
    assert delta["within_bounds"] is True
    blown = dict(issue)
    blown["assault"] = issue["assault"] + 2
    assert kp.tier_power_delta(issue, blown)["within_domain_cap"] is False
    regressed = dict(issue)
    regressed["assault"] = issue["assault"] - 1
    regressed["breach"] = issue["breach"] + 3
    bad_delta = kp.tier_power_delta(issue, regressed)
    assert bad_delta["monotonic"] is False
    total_breach = {cap: issue.get(cap, 0) for cap in kp.CAPABILITIES}
    total_breach["assault"] += 1
    total_breach["melee"] += 1
    total_breach["breach"] += 1
    total_breach["overwatch"] += 1
    big_delta = kp.tier_power_delta(issue, total_breach, max_total_gain=0.0)
    assert big_delta["within_total_cap"] is False
    assert big_delta["within_bounds"] is False


def test_black_powder_policy_checks() -> None:
    kp.validate_black_powder_policy(WW1)
    kp.validate_black_powder_policy(SYNTHETIC)
    none_policy = copy.deepcopy(SYNTHETIC)
    none_policy["black_powder"] = "none"
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(none_policy)
    siege_policy = copy.deepcopy(WW1)
    siege_policy["black_powder"] = "siege_only"
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(siege_policy)
    bad_policy = copy.deepcopy(WW1)
    bad_policy["black_powder"] = "laser"
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_policy)
    bad_firearm = copy.deepcopy(WW1)
    bad_firearm["items"]["smle_no1_mk3"]["firearm"] = "yes"
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_firearm)
    bad_items = copy.deepcopy(WW1)
    bad_items["items"] = []
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_items)
    bad_bindings = copy.deepcopy(SYNTHETIC)
    bad_bindings["pattern_bindings"] = []
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_bindings)
    bad_binding_shape = copy.deepcopy(SYNTHETIC)
    bad_binding_shape["pattern_bindings"]["line"] = []
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_binding_shape)
    bad_kits = copy.deepcopy(SYNTHETIC)
    bad_kits["pattern_bindings"]["line"]["kits"] = []
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_kits)
    bad_side = copy.deepcopy(SYNTHETIC)
    bad_side["pattern_bindings"]["line"]["kits"]["north_compact"] = []
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_side)
    bad_tier = copy.deepcopy(SYNTHETIC)
    bad_tier["pattern_bindings"]["line"]["kits"]["north_compact"]["issue"] = []
    with pytest.raises(kp.KitPatternError):
        kp.validate_black_powder_policy(bad_tier)


def test_manifest_validation_happy_and_mutations() -> None:
    kp.validate_era_kit_manifest(WW1, PATTERNS)
    kp.validate_era_kit_manifest(SYNTHETIC, PATTERNS)
    kp.validate_era_kit_manifest(WW1, PATTERNS, trait_catalog=_trait_catalog())
    # Synthetic uses black_powder siege_only and allows unbound siege props.
    assert SYNTHETIC["black_powder"] == "siege_only"
    assert SYNTHETIC["items"]["test_bombard"]["firearm"] is True
    # No WW1 item ids or labels leak into the synthetic manifest.
    ww1_ids = set(WW1["items"])
    assert not (set(SYNTHETIC["items"]) & ww1_ids)
    assert "WW1" not in SYNTHETIC_KIT_PATH.read_text(encoding="utf-8")
    assert "ww1" not in SYNTHETIC_KIT_PATH.read_text(encoding="utf-8")

    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest("bad", PATTERNS)
    bad_manifest_fields = [
        (("schema",), "bad"),
        (("era_id",), ""),
        (("sides",), []),
        (("sides",), ["british_commonwealth", "british_commonwealth"]),
        (("default_side",), "missing"),
        (("tier_labels",), []),
        (("tier_labels", "issue"), ""),
        (("balance_policy",), []),
        (("balance_policy", "max_tier_total_gain"), 0.5),
        (("balance_policy", "max_tier_domain_gain"), 2),
        (("pattern_fallbacks",), {"line": "line"}),
        (("pattern_fallbacks",), {"missing": "line"}),
        (("pattern_fallbacks",), {"reach": "missing"}),
        (("items",), {}),
        (("items", "smle_no1_mk3", "extra"), 1),
        (("items", "smle_no1_mk3", "label"), ""),
        (("items", "smle_no1_mk3", "era_id"), "other"),
        (("items", "smle_no1_mk3", "sides"), ["british_commonwealth", "british_commonwealth"]),
        (("items", "smle_no1_mk3", "kind"), "magic"),
        (("items", "smle_no1_mk3", "slot_role"), "hat"),
        (("items", "smle_no1_mk3", "capabilities"), {}),
        (("items", "smle_no1_mk3", "capabilities"), {"bad": 1}),
        (("items", "smle_no1_mk3", "capabilities"), {"assault": 7}),
        (("items", "smle_no1_mk3", "firearm"), "yes"),
        (("items", "smle_no1_mk3", "asset_ref"), "game/assets/x"),
        (("items", "smle_no1_mk3", "weapon_id"), ""),
        (("pattern_bindings", "line", "label"), ""),
        (("pattern_bindings", "line", "signature"), ""),
        (("pattern_bindings", "line", "kits"), []),
        (("pattern_bindings", "line", "kits", "british_commonwealth"), {"issue": {"items": ["smle_no1_mk3"]}, "veteran": {"items": ["smle_no1_mk3"]}, "signature": {"items": ["smle_no1_mk3"]}}),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue"), []),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "smle_no1_mk3", "wire_cutters", "mills_no5"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "wire_cutters"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "missing"]),
        (("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "gewehr_98"]),
        (("mod_bindings", "sight", "label"), ""),
        (("mod_bindings", "sight", "visual"), ""),
        (("mod_bindings", "sight", "summary"), ""),
        (("mod_bindings", "sight"), []),
        (("trait_domains",), []),
        (("trait_domains",), ["bad"]),
        (("trait_domains",), ["supply"]),
        (("visual_identity",), {"british_commonwealth": {}}),
        (("visual_identity", "british_commonwealth", "uniform"), ""),
        (("visual_identity", "british_commonwealth", "tier_trim"), {"issue": "x"}),
        (("visual_identity", "british_commonwealth", "tier_trim", "issue"), ""),
    ]
    for path, value in bad_manifest_fields:
        with pytest.raises(kp.KitPatternError):
            kp.validate_era_kit_manifest(_mutate(WW1, path, value), PATTERNS)
    # Remove required keys and add unknown top-level.
    for field in kp.MANIFEST_FIELDS:
        with pytest.raises(kp.KitPatternError):
            kp.validate_era_kit_manifest(_delete(WW1, (field,)), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("extra",), 1), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("items",), []), PATTERNS)

    # Binding set mutations.
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_delete(WW1, ("pattern_bindings", "line")), PATTERNS)
    extra_binding = copy.deepcopy(WW1)
    extra_binding["pattern_bindings"]["reach"] = copy.deepcopy(WW1["pattern_bindings"]["line"])
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(extra_binding, PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("pattern_bindings", "line"), []), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("pattern_bindings", "line", "kits"), []), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_delete(WW1, ("pattern_bindings", "line", "kits", "german_empire")), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_delete(WW1, ("pattern_bindings", "line", "kits", "british_commonwealth", "issue")), PATTERNS)

    # Cross-era and wrong-side items referenced by kits.
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("items", "smle_no1_mk3", "era_id"), "other"), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(
            _mutate(WW1, ("pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"), ["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "gewehr_98"]),
            PATTERNS,
        )
    # Tier cap breach: add a second +1 upgrade in signature / swap upgrade for bigger item.
    cap_breach = copy.deepcopy(WW1)
    cap_breach["items"]["bandolier"]["capabilities"] = {"supply": 2}
    cap_breach["items"]["bandolier"]["label"] = "Bandolier"
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(cap_breach, PATTERNS)
    # Pattern core regression: downgrade line kit core.
    core_break = copy.deepcopy(WW1)
    core_break["items"]["pattern_1907_bayonet"]["capabilities"] = {"melee": 0}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(core_break, PATTERNS)
    # Non-upgrade added item, duplicate upgrade, tier regression.
    non_upgrade = copy.deepcopy(WW1)
    non_upgrade["items"]["smle_no1_mk3"]["sides"] = ["british_commonwealth", "german_empire"]
    non_upgrade["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["veteran"]["items"] = [
        "smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "wire_cutters", "section_map"
    ]
    # section_map is an upgrade so still valid structurally; use a gear item instead.
    non_upgrade["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["veteran"]["items"][4] = "smle_no1_mk3"
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(non_upgrade, PATTERNS)
    bad_upgrade_kind = copy.deepcopy(WW1)
    bad_upgrade_kind["items"]["bandolier"]["kind"] = "gear"
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(bad_upgrade_kind, PATTERNS)
    bad_upgrade_rating = copy.deepcopy(WW1)
    bad_upgrade_rating["items"]["bandolier"]["capabilities"] = {"supply": 2}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(bad_upgrade_rating, PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("items", "bandolier", "capabilities"), {"supply": 1, "armor": 1}), PATTERNS)
    # Issue kit containing an upgrade.
    issue_upgrade = copy.deepcopy(WW1)
    issue_upgrade["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["issue"]["items"] = [
        "smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "bandolier"
    ]
    issue_upgrade["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["veteran"]["items"] = [
        "smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "bandolier", "branch_extra"
    ]
    issue_upgrade["items"]["branch_extra"] = copy.deepcopy(issue_upgrade["items"]["section_map"])
    issue_upgrade["items"]["branch_extra"]["label"] = "Branch Extra"
    issue_upgrade["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["signature"]["items"] = [
        "smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "bandolier", "branch_extra", "section_map"
    ]
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(issue_upgrade, PATTERNS)
    # Upgrade +1 but not exactly one rating.
    multi_rating = copy.deepcopy(WW1)
    multi_rating["items"]["section_map"]["capabilities"] = {"recon": 1, "stealth": 1}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(multi_rating, PATTERNS)
    # Mod bindings coverage and shape.
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_delete(WW1, ("mod_bindings", "sight")), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("mod_bindings", "extra"), {"label": "x", "visual": "x", "summary": "x"}), PATTERNS)

    # Crew task mutations.
    crew_tasks = WW1["crew_tasks"]
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks",), crew_tasks[:-2]), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks",), []), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "id"), "unknown_task"), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 1, "id"), "hold_lane"), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "label"), ""), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "caps"), []), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "caps"), ["bad"]), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "caps"), ["shield"]), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "threshold"), 0), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "threshold"), 7), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "fast_seconds"), 0), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "generic_seconds"), 6), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "generic_source"), "magic"), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "optional"), "no"), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 6, "optional"), False), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0, "generic_source"), "aid_post"), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("crew_tasks", 0), {"id": "hold_lane"}), PATTERNS)

    # Trait hook failure via custom trait catalog with an extra unmapped trait.
    ghost_catalog = _trait_catalog()
    ghost_catalog["traits"]["ghost"] = {
        "id": "ghost",
        "label": "Ghost",
        "kind": "positive",
        "capability_modifiers": {"reach": 110},
        "capability_grants": {},
    }
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(WW1, PATTERNS, trait_catalog=ghost_catalog)
    # Mod family / item capability / pattern core hook failures through fixed-era variants.
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("trait_domains",), ["assault", "melee"]), PATTERNS)
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(SYNTHETIC, ("trait_domains",), ["assault", "melee"]), PATTERNS)
    # Wrong pattern definition core hook.
    bad_patterns = copy.deepcopy(PATTERNS)
    bad_patterns["patterns"]["line"]["core_caps"] = {"assault": 2, "melee": 2, "reach": 2}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(WW1, bad_patterns)
    bad_mod_family = copy.deepcopy(PATTERNS)
    bad_mod_family["mod_families"]["sight"]["modifiers"] = {"reach": 115}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(SYNTHETIC, bad_mod_family)
    # Non-issue policy with bound firearm is rejected.
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(_mutate(WW1, ("black_powder",), "siege_only"), PATTERNS)
    # Missing definition in patterns is rejected early.
    incomplete_patterns = copy.deepcopy(PATTERNS)
    del incomplete_patterns["patterns"]["line"]
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(WW1, incomplete_patterns)
    # Missing pattern key triggers schema/supported handling.
    bad_shape = copy.deepcopy(WW1)
    bad_shape["pattern_bindings"]["line"]["kits"]["british_commonwealth"]["issue"] = {}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(bad_shape, PATTERNS)


def test_manifest_extra_branches_and_coverage_warnings() -> None:
    # core_any fails when neither alternative is met.
    bad_shield = copy.deepcopy(SYNTHETIC)
    bad_shield["items"]["field_shield"]["capabilities"] = {"formation": 2, "melee": 1}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(bad_shield, PATTERNS)
    # Missing required item field.
    missing_item_field = copy.deepcopy(WW1)
    del missing_item_field["items"]["smle_no1_mk3"]["kind"]
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(missing_item_field, PATTERNS)
    # Wrong-side item bound in a kit.
    wrong_side = copy.deepcopy(WW1)
    wrong_side["pattern_bindings"]["line"]["kits"]["german_empire"]["issue"]["items"] = [
        "smle_no1_mk3",
        "trench_club",
        "stielhandgranate_m1917",
        "wire_cutters",
    ]
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(wrong_side, PATTERNS)
    # Item capability domain outside trait_domains.
    missing_domain = copy.deepcopy(WW1)
    missing_domain["items"]["flare_pistol"]["capabilities"] = {"reach": 2}
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(missing_domain, PATTERNS)
    # Upgrade item adding +2 triggers the per-domain cap breach.
    domain_breach = copy.deepcopy(WW1)
    domain_breach["items"]["section_map"]["capabilities"] = {"recon": 2}
    with pytest.raises(kp.KitPatternError, match="per-domain"):
        kp.validate_era_kit_manifest(domain_breach, PATTERNS)
    # Tier sets must strictly add one upgrade per step.
    not_subset = copy.deepcopy(SYNTHETIC)
    not_subset["pattern_bindings"]["marksman"]["kits"]["north_compact"]["veteran"]["items"] = [
        "long_rifle",
        "up_precision",
        "binocular",
        "satchel",
    ]
    with pytest.raises(kp.KitPatternError):
        kp.validate_era_kit_manifest(not_subset, PATTERNS)
    diff_two = copy.deepcopy(SYNTHETIC)
    diff_two["pattern_bindings"]["line"]["kits"]["north_compact"]["signature"]["items"] = [
        "front_rifle_n",
        "bayonet",
        "satchel",
        "entrenching_tool",
        "up_recon",
        "up_assault",
        "up_melee",
    ]
    with pytest.raises(kp.KitPatternError, match="one upgrade per tier step"):
        kp.validate_era_kit_manifest(diff_two, PATTERNS)
    # Tiny valid-core manifest exceeds the total tier gain cap (issue sum 4 -> 5 > 4.8).
    tiny = {
        "schema": kp.ERA_KIT_SCHEMA,
        "era_id": "tiny_era",
        "sides": ["a"],
        "default_side": "a",
        "tier_labels": {"issue": "Issue", "veteran": "Veteran", "signature": "Signature"},
        "balance_policy": {"max_tier_total_gain": 0.2, "max_tier_domain_gain": 1},
        "black_powder": "issue",
        "supported_patterns": ["line"],
        "pattern_fallbacks": {},
        "items": {
            "w": {
                "label": "W",
                "sides": ["a"],
                "era_id": "tiny_era",
                "kind": "weapon",
                "slot_role": "main",
                "capabilities": {"assault": 2, "melee": 2},
            },
            "g0": {
                "label": "G0",
                "sides": ["a"],
                "era_id": "tiny_era",
                "kind": "gear",
                "slot_role": "utility",
                "capabilities": {"supply": 0},
            },
            "g1": {
                "label": "G1",
                "sides": ["a"],
                "era_id": "tiny_era",
                "kind": "gear",
                "slot_role": "utility",
                "capabilities": {"supply": 0},
            },
            "u1": {
                "label": "U1",
                "sides": ["a"],
                "era_id": "tiny_era",
                "kind": "upgrade",
                "slot_role": "upgrade",
                "capabilities": {"supply": 1},
            },
            "u2": {
                "label": "U2",
                "sides": ["a"],
                "era_id": "tiny_era",
                "kind": "upgrade",
                "slot_role": "upgrade",
                "capabilities": {"recon": 1},
            },
        },
        "pattern_bindings": {
            "line": {
                "label": "Line",
                "signature": "Line",
                "kits": {
                    "a": {
                        "issue": {"items": ["w", "g0", "g1"]},
                        "veteran": {"items": ["w", "g0", "g1", "u1"]},
                        "signature": {"items": ["w", "g0", "g1", "u1", "u2"]},
                    }
                },
            }
        },
        "mod_bindings": {
            family_id: {"label": family_id, "visual": "v", "summary": "s"}
            for family_id in kp.MOD_FAMILY_IDS
        },
        "crew_tasks": [],
        "trait_domains": ["assault", "melee", "supply", "recon"],
        "visual_identity": {
            "a": {
                "uniform": "u",
                "headgear": "h",
                "palette": "p",
                "insignia": "i",
                "tier_trim": {"issue": "i", "veteran": "v", "signature": "s"},
            }
        },
    }
    with pytest.raises(kp.KitPatternError, match="total gain"):
        kp.validate_era_kit_manifest(tiny, PATTERNS)

    # coverage_board: non-integer warning seconds and pre-carrier reviver warning.
    time_modified = copy.deepcopy(WW1)
    for task in time_modified["crew_tasks"]:
        if task["id"] == "call_support":
            task["generic_seconds"] = 14.25
    solo = kp.resolve_kit(_recipe(), [], WW1, "ww1", "british_commonwealth", patterns=PATTERNS)
    board = kp.coverage_board([solo], time_modified, patterns=PATTERNS)
    assert any("14.25s" in warning for warning in board["warnings"])
    manual_reviver = {
        "merc_uuid": "X",
        "pattern_label": "Manual",
        "effective_capabilities": {"aid": 4.0},
        "revive_capable": False,
    }
    board2 = kp.coverage_board([manual_reviver], WW1, patterns=PATTERNS)
    assert "no qualified reviver: downed casualties cannot be recovered" in board2["warnings"]
    # Direct trait spec mapping with schema key.
    specs = kp._trait_specs(
        {
            "schema": "x",
            "steady_nerves": {"modifiers": {"precision": 110}, "grants": {}},
        }
    )
    assert specs["steady_nerves"]["modifiers"] == {"precision": 110}
    # Invalid direct trait spec shapes are tolerated by helper but fail on usage.
    assert kp._trait_specs({"traits": [{"id": "x", "modifiers": {}}]})["x"]["modifiers"] == {}
    with pytest.raises(kp.KitPatternError):
        kp._trait_specs({"traits": "bad"})
    # Unknown capability in mod family modifiers is rejected during application.
    bad_patterns = copy.deepcopy(PATTERNS)
    bad_patterns["mod_families"]["sight"]["modifiers"] = {"laser": 115}
    with pytest.raises(kp.KitPatternError):
        kp.apply_trait_modifiers({"precision": 2}, [], ["sight"], patterns=bad_patterns)


def test_trait_and_mod_helpers_in_builtin_mode() -> None:
    assert kp._trait_specs()["stretcher_bearer"]["grants"] == {"aid": 2}
    assert kp._mod_family_modifiers()["sight"] == {"precision": 115}
    assert kp._pattern_defs() == {}
    assert kp._trait_specs(callable_catalog)["steady_nerves"]["modifiers"]["precision"] == 110


def test_merged_company_traits_catalog_matches_kit_trait_domains() -> None:
    company_traits_path = ROOT / "game" / "data" / "company_traits.json"
    if not company_traits_path.exists():
        pytest.skip("Phase 1A company_traits catalog not present")
    catalog = json.loads(company_traits_path.read_text(encoding="utf-8"))
    domains = kp.validate_trait_catalog(catalog)
    assert domains == {
        trait_id: tuple(sorted(values))
        for trait_id, values in kp.SHARED_TRAIT_DOMAINS.items()
    }
    kp.validate_era_kit_manifest(WW1, PATTERNS, trait_catalog=catalog)
    kp.validate_era_kit_manifest(SYNTHETIC, PATTERNS, trait_catalog=catalog)
    applied = kp.apply_trait_modifiers(
        {"aid": 2}, ["stretcher_bearer"], ["care"], patterns=PATTERNS, trait_catalog=catalog
    )
    assert applied["factor_pct"]["aid"] == 125


def callable_catalog() -> Dict[str, Any]:
    return _trait_catalog()
