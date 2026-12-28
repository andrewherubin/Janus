"""Unit tests - strict v4 mercenary person, kit recipe, record and deeds fields."""

from __future__ import annotations

import copy
from pathlib import Path
from typing import Any, Dict

import pytest

from core import mercenary as merc_rules
from core import recruitment as recruitment_rules
from core.mercenary import (
    DeedEntry,
    KitRecipe,
    Look,
    Mercenary,
    MercenaryValidationError,
    Origin,
    Record,
    Scar,
    display_name,
    distinct_deed_ids,
    make_look,
    make_origin,
    max_health_for,
    sorted_trait_ids,
    trait_domains,
    validate_look,
    validate_mercenary,
    wounded_max_health,
)

ROOT = Path(__file__).resolve().parents[4]
DATA = ROOT / "game" / "data"


def _catalogs():
    return {
        "trait_catalog": recruitment_rules.default_traits_catalog(),
        "identity_catalog": recruitment_rules.default_identity_catalog(),
        "deeds_catalog": recruitment_rules.default_deeds_catalog(),
    }


def _person_dict() -> Dict[str, Any]:
    return {
        "uuid": "merc-0123456789abcdef",
        "name": "Eamon Falk",
        "nickname": "Dusty",
        "origin": {
            "era_id": "ww1",
            "origin_id": "glasgow_dockworker",
            "label": "Glasgow Dockworker",
            "background": "Hauled timber and cargo on the Clyde.",
        },
        "look": {
            "skin_tone": "deep",
            "age": "young",
            "build": "lean",
            "facial_hair": "stubble",
        },
        "recruit_tier": "founder",
        "traits": ["stretcher_bearer", "short_sighted"],
        "kit": {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0},
        "wounded": False,
        "deeds": [],
        "scars": [],
        "record": {
            "contracts": 0,
            "hard_contracts": 0,
            "extracted": 0,
            "hard_extracted": 0,
            "downed": 0,
            "optional_objectives": 0,
            "last_contract_id": None,
            "last_mission_id": None,
            "last_era_id": None,
            "last_side": None,
        },
    }


def _valid_merc() -> Mercenary:
    return Mercenary.from_dict(_person_dict())


class TestOriginAndLook:
    def test_origin_roundtrip_and_make_origin(self):
        origin = make_origin(
            "ww1",
            "glasgow_dockworker",
            {"label": "Glasgow Dockworker", "background": "Clyde docks."},
        )
        assert origin.to_dict() == {
            "era_id": "ww1",
            "origin_id": "glasgow_dockworker",
            "label": "Glasgow Dockworker",
            "background": "Clyde docks.",
        }
        assert Origin.from_dict(origin.to_dict()) == origin

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda d: d.pop("label"),
            lambda d: d.__setitem__("label", ""),
            lambda d: d.__setitem__("era_id", 3),
            lambda d: d.__setitem__("extra", "x"),
            lambda d: d.__setitem__("background", " "),
        ],
    )
    def test_origin_rejects_invalid(self, mutate):
        data = {
            "era_id": "ww1",
            "origin_id": "o",
            "label": "Origin",
            "background": "Background.",
        }
        mutate(data)
        with pytest.raises(MercenaryValidationError):
            Origin.from_dict(data)

    def test_origin_non_mapping_rejected(self):
        with pytest.raises(MercenaryValidationError):
            Origin.from_dict([])

    def test_make_origin_rejects_missing_catalog_fields(self):
        with pytest.raises(MercenaryValidationError):
            make_origin("ww1", "o", {"label": "", "background": "x"})

    def test_look_roundtrip_optional_fields(self):
        look = Look("fair", "young", "lean", "clean")
        assert look.to_dict() == {
            "skin_tone": "fair",
            "age": "young",
            "build": "lean",
            "facial_hair": "clean",
        }
        look_optional = Look(
            "fair",
            "young",
            "lean",
            "clean",
            accessory="scarf",
            face_seed=7,
        )
        payload = look_optional.to_dict()
        assert payload["accessory"] == "scarf"
        assert payload["face_seed"] == 7
        assert Look.from_dict(payload) == look_optional

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda d: d.pop("age"),
            lambda d: d.__setitem__("skin_tone", ""),
            lambda d: d.__setitem__("accessory", ""),
            lambda d: d.__setitem__("face_seed", -1),
            lambda d: d.__setitem__("face_seed", True),
            lambda d: d.__setitem__("extra", "x"),
        ],
    )
    def test_look_rejects_invalid(self, mutate):
        data = {"skin_tone": "fair", "age": "young", "build": "lean", "facial_hair": "clean"}
        mutate(data)
        with pytest.raises(MercenaryValidationError):
            Look.from_dict(data)

    def test_look_validates_identity_catalog_pools(self):
        catalog = recruitment_rules.default_identity_catalog()
        validate_look(Look("fair", "young", "lean", "clean"), catalog)
        with pytest.raises(MercenaryValidationError):
            validate_look(Look("neon", "young", "lean", "clean"), catalog)
        make_look("deep", "weathered", "broad", "beard", catalog)
        with pytest.raises(MercenaryValidationError):
            make_look("fair", "ageless", "lean", "clean", catalog)
        with pytest.raises(MercenaryValidationError):
            Look("", "young", "lean", "clean").validate()
        with pytest.raises(MercenaryValidationError):
            Look("fair", "", "lean", "clean").validate()
        with pytest.raises(MercenaryValidationError):
            Look("fair", "young", "", "clean").validate()
        with pytest.raises(MercenaryValidationError):
            Look("fair", "young", "lean", "").validate()


class TestKitRecipe:
    def test_roundtrip_and_validation(self):
        recipe = KitRecipe("medic", "signature", ["care", "load"], 3)
        assert recipe.to_dict() == {
            "pattern_id": "medic",
            "tier": "signature",
            "mods": ["care", "load"],
            "wear": 3,
        }
        assert KitRecipe.from_dict(recipe.to_dict()) == recipe

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda d: d.__setitem__("pattern_id", "laser"),
            lambda d: d.__setitem__("tier", "gold"),
            lambda d: d.__setitem__("mods", "sight"),
            lambda d: d.__setitem__("mods", ["sight", "grip", "load"]),
            lambda d: d.__setitem__("mods", ["sight", "sight"]),
            lambda d: d.__setitem__("mods", ["laser"]),
            lambda d: d.__setitem__("wear", -1),
            lambda d: d.__setitem__("wear", True),
            lambda d: d.__setitem__("items", ["smle_no1_mk3"]),
            lambda d: d.__setitem__("slot", "primary"),
            lambda d: d.pop("wear"),
        ],
    )
    def test_recipe_rejects_invalid_and_item_fields(self, mutate):
        data = {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0}
        mutate(data)
        with pytest.raises(MercenaryValidationError):
            KitRecipe.from_dict(data)

    def test_recipe_validate_rejects_non_list_mods(self):
        recipe = KitRecipe(mods="sight")  # type: ignore[arg-type]
        with pytest.raises(MercenaryValidationError):
            recipe.validate()


class TestDeedScarAndRecord:
    def test_deed_entry_roundtrip_and_rejections(self):
        entry = DeedEntry(
            "took_strongpoint", "c1", "m1", "ww1", "british_commonwealth", True
        )
        assert DeedEntry.from_dict(entry.to_dict()) == entry
        with pytest.raises(MercenaryValidationError):
            DeedEntry.from_dict({"deed_id": "x"})
        with pytest.raises(MercenaryValidationError):
            DeedEntry("", "c", "m", "ww1", "side").validate()
        with pytest.raises(MercenaryValidationError):
            DeedEntry("d", "c", "m", "ww1", "side", "yes").validate()  # type: ignore[arg-type]

    def test_scar_roundtrip_and_rejections(self):
        scar = Scar("m1", "c1", "Over the Top", "ww1", "british_commonwealth")
        assert Scar.from_dict(scar.to_dict()) == scar
        with pytest.raises(MercenaryValidationError):
            Scar.from_dict({"mission_id": "m"})
        with pytest.raises(MercenaryValidationError):
            Scar("m", "c", "", "ww1", "side").validate()

    def test_record_roundtrip_helpers_and_partial_defaults(self):
        record = Record()
        record.mark_served(
            hard=True,
            optional_objective=True,
            contract_id="c1",
            mission_id="m1",
            era_id="ww1",
            side="british_commonwealth",
        )
        record.mark_extracted(hard=True)
        record.mark_downed()
        assert record.to_dict()["contracts"] == 1
        assert record.to_dict()["hard_contracts"] == 1
        assert record.to_dict()["extracted"] == 1
        assert record.to_dict()["hard_extracted"] == 1
        assert record.to_dict()["downed"] == 1
        assert record.to_dict()["optional_objectives"] == 1
        assert record.last_contract_id == "c1"
        assert Record.from_dict(record.to_dict()) == record
        partial = Record.from_dict({"contracts": 2, "last_side": "german_empire"})
        assert partial.extracted == 0
        assert partial.last_side == "german_empire"
        assert Record.from_dict({}) == Record()

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda d: d.__setitem__("contracts", -1),
            lambda d: d.__setitem__("contracts", True),
            lambda d: d.__setitem__("contracts", "two"),
            lambda d: d.__setitem__("last_contract_id", ""),
            lambda d: d.__setitem__("last_mission_id", 3),
            lambda d: d.__setitem__("extra", 1),
        ],
    )
    def test_record_rejects_invalid(self, mutate):
        data = Record().to_dict()
        mutate(data)
        with pytest.raises(MercenaryValidationError):
            Record.from_dict(data)

    def test_record_non_mapping_rejected(self):
        with pytest.raises(MercenaryValidationError):
            Record.from_dict("bad")

    def test_record_validate_rejects_bad_attribute(self):
        record = Record()
        record.contracts = -1
        with pytest.raises(MercenaryValidationError):
            record.validate()
        record = Record()
        record.last_side = ""
        with pytest.raises(MercenaryValidationError):
            record.validate()


class TestMercenaryStrictV4:
    def test_roundtrip_display_name_and_health(self):
        catalogs = _catalogs()
        merc = Mercenary.from_dict(_person_dict(), **catalogs)
        assert merc.display_name() == 'Eamon Falk "Dusty"'
        assert display_name(merc) == 'Eamon Falk "Dusty"'
        merc.nickname = ""
        assert merc.display_name() == "Eamon Falk"
        merc.nickname = "Dusty"
        assert wounded_max_health(merc) == 100
        assert wounded_max_health(True) == 70
        assert wounded_max_health(False) == 100
        assert max_health_for(merc) == 100
        merc.wounded = True
        assert merc.effective_max_health() == 70
        assert max_health_for(merc) == 70
        assert Mercenary.from_dict(merc.to_dict(), **catalogs) == merc
        merc.deeds.append(
            DeedEntry(
                "took_strongpoint",
                "c1",
                "m1",
                "ww1",
                "british_commonwealth",
                False,
            )
        )
        merc.deeds.append(
            DeedEntry(
                "took_strongpoint",
                "c2",
                "m1",
                "ww1",
                "british_commonwealth",
                False,
            )
        )
        assert distinct_deed_ids(merc) == ["took_strongpoint"]
        assert merc.distinct_deeds() == ["took_strongpoint"]
        assert merc.has_trait("stretcher_bearer") is True
        assert merc.has_trait("missing") is False

    def test_from_dict_rejects_legacy_fields_and_unknown_keys(self):
        catalogs = _catalogs()
        for field_name, value in (
            ("rarity", "rare"),
            ("level", 3),
            ("xp", 40),
            ("class_type", "marksman"),
            ("equipment", []),
            ("callsign", "Ghost"),
            ("role", "rifleman"),
            ("unknown_field", 1),
        ):
            data = _person_dict()
            data[field_name] = value
            with pytest.raises(MercenaryValidationError):
                Mercenary.from_dict(data, **catalogs)

    @pytest.mark.parametrize(
        "mutate",
        [
            lambda d: d.pop("nickname"),
            lambda d: d.__setitem__("uuid", "merc-1"),
            lambda d: d.__setitem__("uuid", "person-1"),
            lambda d: d.__setitem__("name", ""),
            lambda d: d.__setitem__("nickname", ""),
            lambda d: d.__setitem__("origin", "bad"),
            lambda d: d.__setitem__("look", "bad"),
            lambda d: d.__setitem__("recruit_tier", "legend"),
            lambda d: d.__setitem__("traits", "steady_nerves"),
            lambda d: d.__setitem__("traits", ["steady_nerves"]),
            lambda d: d.__setitem__("traits", ["steady_nerves"] * 2),
            lambda d: d.__setitem__("traits", ["steady_nerves", "missing_trait"]),
            lambda d: d.__setitem__("traits", ["steady_nerves", "keen_eye"]),
            lambda d: d.__setitem__("traits", ["steady_nerves", "keen_eye", "swift_step", "green"]),
            lambda d: d.__setitem__("traits", ["steady_nerves", 3]),
            lambda d: d.__setitem__("kit", "bad"),
            lambda d: d.__setitem__("wounded", "no"),
            lambda d: d.__setitem__("deeds", "bad"),
            lambda d: d.__setitem__("deeds", ["bad"]),
            lambda d: d.__setitem__(
                "deeds",
                [
                    {
                        "deed_id": "took_strongpoint",
                        "contract_id": "c",
                        "mission_id": "m",
                        "era_id": "ww1",
                        "side": "s",
                    }
                ],
            ),
            lambda d: d.__setitem__("scars", "bad"),
            lambda d: d.__setitem__("scars", ["bad"]),
            lambda d: d.__setitem__("record", "bad"),
        ],
    )
    def test_from_dict_rejects_invalid_person_shape(self, mutate):
        data = _person_dict()
        mutate(data)
        with pytest.raises(MercenaryValidationError):
            Mercenary.from_dict(data, **_catalogs())

    def test_traits_and_deeds_catalog_validation(self):
        data = _person_dict()
        data["traits"] = ["steady_nerves", "missing_trait"]
        with pytest.raises(MercenaryValidationError):
            Mercenary.from_dict(data, trait_catalog=recruitment_rules.default_traits_catalog())
        data = _person_dict()
        data["deeds"] = [
            {
                "deed_id": "unknown_deed",
                "contract_id": "c",
                "mission_id": "m",
                "era_id": "ww1",
                "side": "s",
                "hard": False,
            }
        ]
        with pytest.raises(MercenaryValidationError):
            Mercenary.from_dict(data, deeds_catalog=recruitment_rules.default_deeds_catalog())
        data = _person_dict()
        data["traits"] = ["steady_nerves", "keen_eye"]
        # Two positives are allowed; unknown trait kind in a synthetic catalog fails.
        bad_catalog = {
            "traits": {
                "steady_nerves": {"kind": "weird"},
                "keen_eye": {"kind": "positive"},
            }
        }
        data["traits"] = ["steady_nerves", "keen_eye"]
        with pytest.raises(MercenaryValidationError):
            Mercenary.from_dict(data, trait_catalog=bad_catalog)

    def test_validate_mercenary_rejects_wrong_objects_and_bad_kit(self):
        with pytest.raises(MercenaryValidationError):
            validate_mercenary("bad")  # type: ignore[arg-type]
        merc = _valid_merc()
        merc.kit = "bad"  # type: ignore[assignment]
        with pytest.raises(MercenaryValidationError):
            merc.validate()
        merc = _valid_merc()
        merc.origin = "bad"  # type: ignore[assignment]
        with pytest.raises(MercenaryValidationError):
            merc.validate()
        merc = _valid_merc()
        merc.look = "bad"  # type: ignore[assignment]
        with pytest.raises(MercenaryValidationError):
            merc.validate()
        merc = _valid_merc()
        merc.record = "bad"  # type: ignore[assignment]
        with pytest.raises(MercenaryValidationError):
            merc.validate()
        merc = _valid_merc()
        merc.deeds = ["bad"]  # type: ignore[list-item]
        with pytest.raises(MercenaryValidationError):
            merc.validate()
        merc = _valid_merc()
        merc.scars = ["bad"]  # type: ignore[list-item]
        with pytest.raises(MercenaryValidationError):
            merc.validate()

    def test_catalog_helpers(self):
        traits = recruitment_rules.default_traits_catalog()
        assert trait_domains("stretcher_bearer", traits) == ["aid"]
        assert trait_domains("missing", traits) == []
        assert trait_domains("steady_nerves", {}) == []
        positives = sorted_trait_ids(traits, "positive")
        flaws = sorted_trait_ids(traits, "flaw")
        assert len(positives) == 9
        assert len(flaws) == 7
        assert positives == sorted(positives)
        assert merc_rules.MAX_TRAITS == 3
