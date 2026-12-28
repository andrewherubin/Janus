"""Integration tests - strict validation for company catalogs and identity updates."""

from __future__ import annotations

import copy
from pathlib import Path

import pytest

from content.loaders import (
    ContentError,
    ValidationFailedError,
    load_company_catalogs,
    load_company_rules,
    load_company_traits,
    load_deeds,
    validate_company_rules,
    validate_company_traits,
    validate_deeds,
)
from content.ww1_validation import (
    WW1ValidationError,
    load_ww1_identity,
    validate_ww1_identity,
)

ROOT = Path(__file__).resolve().parents[4]
DATA = ROOT / "game" / "data"


def _traits():
    return load_company_traits()


def _deeds():
    return load_deeds()


def _rules():
    return load_company_rules()


def _identity():
    return load_ww1_identity()


def _set(data, path, value):
    target = data
    for key in path[:-1]:
        target = target[key]
    target[path[-1]] = value


def _del(data, path):
    target = data
    for key in path[:-1]:
        target = target[key]
    del target[path[-1]]


def _mutated(base, path, value):
    data = copy.deepcopy(base)
    _set(data, path, value)
    return data


def _deleted(base, path):
    data = copy.deepcopy(base)
    _del(data, path)
    return data


class TestCompanyCatalogLoaders:
    def test_real_company_catalogs_load_and_validate(self):
        catalogs = load_company_catalogs()
        assert set(catalogs) == {"traits", "deeds", "rules"}
        traits = catalogs["traits"]
        deeds = catalogs["deeds"]
        rules = catalogs["rules"]
        assert traits["schema"] == "janus-company-traits-v1"
        assert len(traits["traits"]) == 16
        assert sum(1 for t in traits["traits"].values() if t["kind"] == "positive") == 9
        assert sum(1 for t in traits["traits"].values() if t["kind"] == "flaw") == 7
        assert sum(
            1 for t in traits["traits"].values() if t["kind"] == "flaw" and t["mild"]
        ) == 4
        assert deeds["schema"] == "janus-deeds-v1"
        assert len(deeds["deeds"]) == 13
        assert sum(1 for d in deeds["deeds"].values() if d["notable"]) == 8
        assert sum(1 for d in deeds["deeds"].values() if d["coop_only"]) == 2
        assert rules["schema"] == "janus-company-rules-v1"
        assert rules["ledger"]["starting_funds"] == 120
        assert rules["recruitment"]["tiers"]["renowned"]["cost"] == 140
        assert validate_company_traits(traits) is None
        assert validate_deeds(deeds) is None
        assert validate_company_rules(rules, traits) is None
        from content.loaders import load_json

        with pytest.raises(ContentError):
            load_json("missing_company_catalog.json")
        missing = Path(__file__).resolve().parent / "__missing__"
        with pytest.raises(ContentError):
            load_company_traits(missing)
        with pytest.raises(ContentError):
            load_deeds(missing)
        with pytest.raises(ContentError):
            load_company_rules(missing)


class TestCompanyTraitsValidation:
    @pytest.mark.parametrize("bad", [[], "traits", None, {}])
    def test_top_level_rejections(self, bad):
        with pytest.raises(ValidationFailedError):
            validate_company_traits(bad)

    @pytest.mark.parametrize(
        "path,value",
        [
            (("schema",), "wrong"),
            (("max_traits",), 4),
            (("max_positives",), 3),
            (("max_mods",), 3),
            (("modifier_clamp_percent",), {"min": 70, "max": 125}),
            (("traits",), []),
            (("extra",), {}),
        ],
    )
    def test_header_rejections(self, path, value):
        with pytest.raises(ValidationFailedError):
            validate_company_traits(_mutated(_traits(), path, value))

    def test_missing_unknown_and_extra_trait_ids(self):
        traits = _traits()
        missing = copy.deepcopy(traits)
        del missing["traits"]["steady_nerves"]
        with pytest.raises(ValidationFailedError):
            validate_company_traits(missing)
        unknown = copy.deepcopy(traits)
        unknown["traits"]["laser_eyes"] = copy.deepcopy(unknown["traits"]["steady_nerves"])
        with pytest.raises(ValidationFailedError):
            validate_company_traits(unknown)

    @pytest.mark.parametrize(
        "path,value",
        [
            (("kind",), "neutral"),
            (("mild",), True),
            (("label",), "Wrong"),
            (("summary",), ""),
            (("capability_modifiers",), {}),
            (("capability_modifiers", "precision"), 110.0),
            (("capability_modifiers", "precision"), 120),
            (("capability_modifiers", "precision"), True),
            (("capability_modifiers", "energy"), 110),
            (("capability_grants",), []),
            (("capability_grants", "aid"), 2),
            (("capability_grants", "laser"), 1),
            (("capability_grants", "aid"), True),
            (("capability_grants", "aid"), -1),
            (("capability_grants", "aid"), 7),
            (("bolt_time",), 0.9),
        ],
    )
    def test_trait_field_rejections(self, path, value):
        traits = _traits()
        data = copy.deepcopy(traits)
        if path == ("capability_grants", "aid") and value == 2:
            # already 2 on stretcher_bearer; choose a modifier trait instead
            data["traits"]["gentle_hands"]["capability_grants"] = {"aid": value}
        else:
            _set(data["traits"]["steady_nerves"], path, value)
        with pytest.raises(ValidationFailedError):
            validate_company_traits(data)

    def test_trait_missing_fields_and_non_object(self):
        for field in ("kind", "mild", "label", "summary", "capability_modifiers", "capability_grants"):
            with pytest.raises(ValidationFailedError):
                validate_company_traits(
                    _deleted(_traits(), ("traits", "steady_nerves", field))
                )
        data = _traits()
        data["traits"]["steady_nerves"] = "bad"
        with pytest.raises(ValidationFailedError):
            validate_company_traits(data)

    def test_flaw_mild_and_label_and_grant_rules_cover_other_branches(self):
        with pytest.raises(ValidationFailedError):
            validate_company_traits(
                _mutated(_traits(), ("traits", "green", "mild"), True)
            )
        with pytest.raises(ValidationFailedError):
            validate_company_traits(
                _mutated(_traits(), ("traits", "short_sighted", "label"), "Nope")
            )
        with pytest.raises(ValidationFailedError):
            validate_company_traits(
                _mutated(_traits(), ("traits", "gentle_hands", "capability_grants"), {"aid": 1})
            )
        with pytest.raises(ValidationFailedError):
            validate_company_traits(
                _mutated(_traits(), ("traits", "gentle_hands", "capability_grants", "aid"), 1)
            )


class TestDeedsValidation:
    @pytest.mark.parametrize("bad", [[], "deeds", None, {}])
    def test_top_level_rejections(self, bad):
        with pytest.raises(ValidationFailedError):
            validate_deeds(bad)

    @pytest.mark.parametrize(
        "path,value",
        [
            (("schema",), "wrong"),
            (("extra",), []),
            (("deeds",), []),
        ],
    )
    def test_header_rejections(self, path, value):
        with pytest.raises(ValidationFailedError):
            validate_deeds(_mutated(_deeds(), path, value))

    def test_missing_and_unknown_deed_ids(self):
        missing = copy.deepcopy(_deeds())
        del missing["deeds"]["saved_ally"]
        with pytest.raises(ValidationFailedError):
            validate_deeds(missing)
        unknown = copy.deepcopy(_deeds())
        unknown["deeds"]["solo_hero"] = copy.deepcopy(unknown["deeds"]["saved_ally"])
        with pytest.raises(ValidationFailedError):
            validate_deeds(unknown)

    @pytest.mark.parametrize(
        "path,value",
        [
            (("label",), "Wrong Label"),
            (("description",), ""),
            (("notable",), True),
            (("solo",), False),
            (("coop_only",), True),
            (("extra",), 1),
        ],
    )
    def test_deed_field_rejections(self, path, value):
        with pytest.raises(ValidationFailedError):
            validate_deeds(_mutated(_deeds(), ("deeds", "took_strongpoint", path), value))

    def test_deed_missing_fields_and_non_object(self):
        for field in ("label", "description", "notable", "solo", "coop_only"):
            with pytest.raises(ValidationFailedError):
                validate_deeds(
                    _deleted(_deeds(), ("deeds", "took_strongpoint", field))
                )
        data = _deeds()
        data["deeds"]["took_strongpoint"] = "bad"
        with pytest.raises(ValidationFailedError):
            validate_deeds(data)

    def test_deed_other_flag_branches_and_solo_coop_conflict(self):
        with pytest.raises(ValidationFailedError):
            validate_deeds(
                _mutated(_deeds(), ("deeds", "saved_ally", "solo"), True)
            )
        with pytest.raises(ValidationFailedError):
            validate_deeds(
                _mutated(_deeds(), ("deeds", "saved_ally", "coop_only"), False)
            )
        with pytest.raises(ValidationFailedError):
            validate_deeds(
                _mutated(_deeds(), ("deeds", "recovered_orders", "notable"), False)
            )


class TestCompanyRulesValidation:
    @pytest.mark.parametrize("bad", [[], "rules", None, {}])
    def test_top_level_rejections(self, bad):
        with pytest.raises(ValidationFailedError):
            validate_company_rules(bad)

    @pytest.mark.parametrize(
        "path,value",
        [
            (("schema",), "wrong"),
            (("max_roster",), 4),
            (("extra",), {}),
            (("trait_rules",), []),
            (("trait_rules", "max_traits"), 4),
            (("trait_rules", "max_positives"), 3),
            (("trait_rules", "max_flaws"), 3),
            (("trait_rules", "max_mods"), 3),
            (("trait_rules", "modifier_clamp_percent"), {"min": 70, "max": 125}),
            (("trait_rules", "disjoint_candidate_domains"), False),
            (("trait_rules", "no_duplicate_traits"), False),
            (("recruitment",), []),
            (("recruitment", "intake_count"), 2),
            (("recruitment", "emergency_refill_count"), 2),
            (("recruitment", "notice_candidates"), 3),
            (("recruitment", "notice_per_cycle"), 2),
            (("recruitment", "free_draft"), False),
            (("recruitment", "free_signing"), False),
            (("recruitment", "reroll_allowed"), True),
            (("recruitment", "notice_tiers"), ["contractor"]),
            (("recruitment", "volunteer_two_flaw_percent"), 40),
            (("recruitment", "volunteer_one_flaw_percent"), 60),
            (("recruitment", "tiers"), []),
            (("recruitment", "tiers", "founder"), "bad"),
            (("recruitment", "tiers", "founder", "label"), ""),
            (("recruitment", "tiers", "founder", "cost"), 10),
            (("recruitment", "tiers", "volunteer", "candidates"), 4),
            (("recruitment", "tiers", "specialist", "positives"), 1),
            (("recruitment", "tiers", "renowned", "flaws_min"), 2),
            (("recruitment", "tiers", "renowned", "mild_flaws_only"), False),
            (("recruitment", "tiers", "renowned", "mod_chance_percent"), 50),
            (("recruitment", "tiers", "renowned", "guaranteed_mods"), 0),
            (("recruitment", "tiers", "founder", "fixed_pattern"), "medic"),
            (
                ("recruitment", "tiers", "volunteer", "kit_tier_odds_percent"),
                {"issue": 70, "veteran": 32, "signature": 8},
            ),
            (("recruitment", "tiers", "volunteer", "pattern_choice"), "yes"),
            (("recruitment", "tiers", "contractor", "pattern_choice"), False),
            (("recruitment", "tiers", "contractor", "description"), ""),
            (("ledger",), []),
            (("ledger", "starting_funds"), 100),
            (("ledger", "standard_fee"), 100),
            (("ledger", "hard_fee"), 160),
            (("ledger", "hard_multiplier_percent"), 140),
            (("ledger", "optional_bonus"), 20),
            (("ledger", "wound_treatment_cost"), 20),
            (("ledger", "death_gratuity"), 20),
            (("ledger", "notice_cost_by_tier"), {"contractor": 30, "specialist": 80, "renowned": 140}),
            (("ledger", "no_debt"), False),
            (("ledger", "free_signing"), False),
            (("health",), {"fit_max": 100, "wounded_max": 50}),
            (("deeds",), []),
            (("deeds", "legend_min_extractions"), 2),
            (("deeds", "legend_min_distinct_deeds"), 2),
            (("deeds", "legend_min_notable_deeds"), 0),
            (("deeds", "remarkable_min_extractions"), 1),
            (("deeds", "remarkable_min_distinct_deeds"), 1),
            (("deeds", "veteran_min_extractions"), 0),
            (("pensions",), []),
            (("pensions", "veteran"), []),
            (("pensions", "legend"), []),
            (("pensions", "veteran", "cap"), 30),
            (("pensions", "legend", "cap"), 140),
            (("pensions", "veteran", "zero_extraction_pays"), 10),
            (("legacy",), []),
            (("legacy", "fixtures"), []),
            (("legacy", "fixtures", "oak_cabinet", "cost"), 30),
            (("legacy", "fixtures", "oak_cabinet", "label"), "Wrong"),
            (("legacy", "benevolent_fund", "increment"), 10),
            (("legacy", "benevolent_fund", "patron_tiers"), []),
            (("legacy", "benevolent_fund", "patron_tiers", 0), "bad"),
            (("legacy", "benevolent_fund", "patron_tiers", 0, "id"), ""),
            (("legacy", "benevolent_fund", "patron_tiers", 0, "label"), ""),
            (("legacy", "benevolent_fund", "patron_tiers", 0, "threshold"), 10),
            (("keepsakes",), []),
            (("keepsakes",), ["a", "a"]),
            (("keepsakes",), [""]),
            (("keepsakes",), "bad"),
            (("keepsake_labels",), {"only": "One"}),
            (("keepsake_labels", "engraved_pocket_watch"), ""),
            (("hard_modifiers",), []),
            (("hard_modifiers",), ["a", "a"]),
            (("hard_modifiers",), [""]),
            (("settlement_copy_keys",), []),
            (("settlement_copy_keys",), ["a", "a"]),
            (("settlement_copy_keys",), [1]),
            (("real_money",), True),
            (("ledger", "price_usd"), 5),
        ],
    )
    def test_rules_rejections(self, path, value):
        with pytest.raises(ValidationFailedError):
            validate_company_rules(_mutated(_rules(), path, value))

    def test_rules_missing_fields_and_nested_containers(self):
        for field in (
            "schema",
            "max_roster",
            "trait_rules",
            "recruitment",
            "ledger",
            "health",
            "deeds",
            "pensions",
            "legacy",
            "keepsakes",
            "keepsake_labels",
            "hard_modifiers",
            "settlement_copy_keys",
        ):
            with pytest.raises(ValidationFailedError):
                validate_company_rules(_deleted(_rules(), (field,)))
        for path in (
            ("trait_rules", "max_traits"),
            ("recruitment", "tiers", "founder", "cost"),
            ("ledger", "standard_fee"),
            ("deeds", "legend_min_extractions"),
            ("pensions", "veteran", "cap"),
            ("pensions", "legend", "base"),
            ("legacy", "fixtures", "oak_cabinet", "cost"),
            ("legacy", "benevolent_fund", "increment"),
            ("legacy", "benevolent_fund", "patron_tiers"),
        ):
            data = _rules()
            _del(data, path)
            with pytest.raises((ValidationFailedError, KeyError)):
                validate_company_rules(data)

    def test_rules_cross_validation_with_traits(self):
        traits = _traits()
        validate_company_rules(_rules(), traits)
        bad_traits = copy.deepcopy(traits)
        bad_traits["traits"]["steady_nerves"]["capability_modifiers"]["precision"] = 109
        with pytest.raises(ValidationFailedError):
            validate_company_rules(_rules(), bad_traits)


class TestIdentityCatalogUpdate:
    def test_real_identity_new_fields_present(self):
        data = _identity()
        assert data["schema"] == "janus-identity-v1"
        assert data["identity_schema"] == "janus-identity-v1"
        assert len(data["nicknames"]) >= 20
        assert "Nitro" not in data["nicknames"]
        assert data["nicknames"] == data["callsigns"]
        assert set(data["look"]) == {"skin_tones", "ages", "builds", "facial_hair"}
        assert data["look"]["skin_tones"] == data["skin_tones"]
        assert data["look"]["ages"] == data["ages"]
        assert data["look"]["builds"] == data["builds"]
        assert data["look"]["facial_hair"] == data["facial_hair"]
        assert set(data["visual_identity"]) == {"british_commonwealth", "german_empire"}
        for side in ("british_commonwealth", "german_empire"):
            entry = data["visual_identity"][side]
            assert set(entry) == {"uniform", "headgear", "palette", "insignia", "tier_trim"}
            assert set(entry["tier_trim"]) == {"issue", "veteran", "signature"}
        assert "class_gear_variants" in data["legacy_transitional_fields"]
        # Transitional legacy fields remain for unmigrated Phase 2 UI/tests.
        assert "class_gear_variants" in data
        assert "class_model_variants" in data
        assert "class_role_titles" in data
        assert "class_accents" in data

    @pytest.mark.parametrize(
        "path,value",
        [
            (("schema",), "wrong"),
            (("nicknames",), "not-list"),
            (("nicknames",), ["Dusty"]),
            (("nicknames",), ["Dusty", "Dusty"]),
            (("nicknames",), ["Nitro"]),
            (("callsigns",), ["Dusty"]),
            (("look",), []),
            (("look",), {}),
            (("look", "skin_tones"), ["fair", "light", "olive"]),
            (("look", "ages"), ["young"]),
            (("look", "builds"), ["lean"]),
            (("look", "facial_hair"), []),
            (("look", "ages"), ["young", "young"]),
            (("ages",), ["young", "seasoned"]),
            (("builds",), ["lean"]),
            (("facial_hair",), ["clean"]),
            (("visual_identity",), {}),
            (("visual_identity", "british_commonwealth"), "bad"),
            (("visual_identity", "british_commonwealth", "uniform"), ""),
            (("visual_identity", "british_commonwealth", "headgear"), ""),
            (("visual_identity", "british_commonwealth", "palette"), ""),
            (("visual_identity", "british_commonwealth", "insignia"), ""),
            (("visual_identity", "british_commonwealth", "tier_trim"), {}),
            (("visual_identity", "british_commonwealth", "tier_trim", "issue"), ""),
            (("legacy_transitional_fields",), "bad"),
            (("legacy_transitional_fields",), [""]),
            (("legacy_transitional_fields",), ["a", "a"]),
        ],
    )
    def test_new_identity_field_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_identity(_mutated(_identity(), path, value))

    def test_identity_missing_new_fields_rejected(self):
        for path in (
            ("nicknames",),
            ("look",),
            ("look", "skin_tones"),
            ("visual_identity",),
            ("visual_identity", "german_empire", "tier_trim", "signature"),
        ):
            with pytest.raises(WW1ValidationError):
                validate_ww1_identity(_deleted(_identity(), path))


class TestLoadersCompanyWiring:
    def test_validate_content_company_function_imports(self):
        # Ensure the production validation wiring resolves through loaders.
        catalogs = load_company_catalogs(DATA)
        assert catalogs["traits"]["schema"] == "janus-company-traits-v1"
