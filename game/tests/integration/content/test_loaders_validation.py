"""Integration tests - content loader validation and failure modes."""

from __future__ import annotations

import json

import pytest
from content.loaders import (
    ContentError,
    MissingFileError,
    ValidationFailedError,
    get_weapon_by_class,
    load_all_content,
    load_eras,
    load_missions,
    load_json,
    validate_enemies,
    validate_eras,
    validate_missions,
    validate_weapons,
)


class TestLoadJson:
    def test_missing_file_raises_missing_file_error(self, tmp_path):
        with pytest.raises(MissingFileError):
            load_json("missing.json", tmp_path)

    def test_invalid_json_raises_content_error(self, tmp_path):
        (tmp_path / "broken.json").write_text("{not json", encoding="utf-8")
        with pytest.raises(ContentError):
            load_json("broken.json", tmp_path)

    def test_valid_json_returns_parsed_data(self, tmp_path):
        payload = {"era": {"name": "Test"}}
        (tmp_path / "ok.json").write_text(json.dumps(payload), encoding="utf-8")
        assert load_json("ok.json", tmp_path) == payload


class TestEraValidation:
    @pytest.mark.parametrize("data", [[], {}, "eras", None])
    def test_eras_must_be_non_empty_object(self, data):
        with pytest.raises(ValidationFailedError):
            validate_eras(data)

    def test_era_entry_must_be_object(self):
        with pytest.raises(ValidationFailedError):
            validate_eras({"wwii": "not-an-object"})

    @pytest.mark.parametrize("missing_field", ["name", "factions", "weapons"])
    def test_era_requires_required_fields(self, missing_field):
        era = {"name": "WWII", "factions": ["allies", "axis"], "weapons": ["rifle"]}
        del era[missing_field]
        with pytest.raises(ValidationFailedError):
            validate_eras({"wwii": era})

    def test_era_requires_at_least_two_factions(self):
        with pytest.raises(ValidationFailedError):
            validate_eras({"wwii": {"name": "WWII", "factions": ["axis"], "weapons": ["rifle"]}})
        with pytest.raises(ValidationFailedError):
            validate_eras({"wwii": {"name": "WWII", "factions": "axis", "weapons": ["rifle"]}})

    def test_era_requires_weapons(self):
        with pytest.raises(ValidationFailedError):
            validate_eras({"wwii": {"name": "WWII", "factions": ["allies", "axis"], "weapons": []}})
        with pytest.raises(ValidationFailedError):
            validate_eras({"wwii": {"name": "WWII", "factions": ["allies", "axis"], "weapons": "rifle"}})

    def test_valid_era_passes(self):
        validate_eras(
            {"wwii": {"name": "WWII", "factions": ["allies", "axis"], "weapons": ["rifle"]}}
        )


class TestWeaponValidation:
    @pytest.mark.parametrize("data", [[], {}, None])
    def test_weapons_must_be_non_empty_object(self, data):
        with pytest.raises(ValidationFailedError):
            validate_weapons(data)

    def test_weapon_entry_must_be_object(self):
        with pytest.raises(ValidationFailedError):
            validate_weapons({"rifle": "not-an-object"})

    @pytest.mark.parametrize(
        "weapon",
        [
            {"damage_min": "10", "damage_max": 20},
            {"damage_min": 10, "damage_max": None},
            {"damage_min": 0, "damage_max": 20},
            {"damage_min": 20, "damage_max": 10},
        ],
    )
    def test_weapon_damage_bounds_must_be_valid_numbers(self, weapon):
        with pytest.raises(ValidationFailedError):
            validate_weapons({"rifle": weapon})

    def test_valid_weapon_passes(self):
        validate_weapons({"rifle": {"damage_min": 1, "damage_max": 1}})


class TestEnemyValidation:
    @pytest.mark.parametrize("data", [[], {}, None])
    def test_enemies_must_be_non_empty_object(self, data):
        with pytest.raises(ValidationFailedError):
            validate_enemies(data)

    def test_enemy_entry_must_be_object(self):
        with pytest.raises(ValidationFailedError):
            validate_enemies({"soldier": "not-an-object"})

    @pytest.mark.parametrize(
        "enemy",
        [
            {"health": "60", "armor_value": 1},
            {"health": 60, "armor_value": "1"},
            {"health": 60},
            {"health": 0, "armor_value": 1},
            {"health": -10, "armor_value": 1},
        ],
    )
    def test_enemy_requires_numeric_and_positive_health(self, enemy):
        with pytest.raises(ValidationFailedError):
            validate_enemies({"soldier": enemy})

    def test_valid_enemy_passes(self):
        validate_enemies({"soldier": {"health": 1, "armor_value": 0}})


class TestLoadHelpers:
    def test_load_eras_from_custom_data_dir(self, tmp_path):
        era_file = {
            "test_era": {
                "id": "test_era",
                "name": "Test Era",
                "factions": ["a", "b"],
                "weapons": ["rifle"],
            }
        }
        (tmp_path / "eras.json").write_text(json.dumps(era_file), encoding="utf-8")
        assert load_eras(tmp_path) == era_file

    def test_load_all_content_returns_all_sections(self, tmp_path):
        (tmp_path / "eras.json").write_text(
            json.dumps({"era": {"name": "Era", "factions": ["a", "b"], "weapons": ["w"]}}),
            encoding="utf-8",
        )
        (tmp_path / "weapons.json").write_text(
            json.dumps({"w": {"name": "W", "damage_min": 1, "damage_max": 2}}),
            encoding="utf-8",
        )
        (tmp_path / "enemies.json").write_text(
            json.dumps({"e": {"name": "E", "health": 10, "armor_value": 0}}),
            encoding="utf-8",
        )
        (tmp_path / "missions.json").write_text(
            json.dumps(
                {
                    "m1": {
                        "id": "m1",
                        "era": "wwii",
                        "name": "M1",
                        "objective_template": ["capture", "extract"],
                        "enemy_ids": ["e"],
                    }
                }
            ),
            encoding="utf-8",
        )
        content = load_all_content(tmp_path)
        assert set(content) == {"eras", "weapons", "enemies", "missions"}
        assert content["eras"]["era"]["name"] == "Era"
        assert content["weapons"]["w"]["damage_max"] == 2
        assert content["missions"]["m1"]["era"] == "wwii"
        assert content["enemies"]["e"]["health"] == 10

    def test_get_weapon_by_class_maps_classes_and_defaults(self):
        support = get_weapon_by_class("support")
        assert support is not None and support["id"] == "pistol_1911"
        specialist = get_weapon_by_class("specialist")
        assert specialist is not None and specialist["id"] == "rifle_30cal"
        fallback = get_weapon_by_class("unknown_class")
        assert fallback is not None and fallback["id"] == "rifle_m24"

class TestMissionValidation:
    def test_validate_missions_rejects_non_dict(self):
        with pytest.raises(ValidationFailedError):
            validate_missions([])

    def test_validate_missions_rejects_empty(self):
        with pytest.raises(ValidationFailedError):
            validate_missions({})

    def test_validate_missions_rejects_missing_field(self):
        with pytest.raises(ValidationFailedError):
            validate_missions({"m1": {"id": "m1", "era": "wwii"}})

    def test_validate_missions_rejects_id_mismatch(self):
        with pytest.raises(ValidationFailedError):
            validate_missions(
                {
                    "m1": {
                        "id": "other",
                        "era": "wwii",
                        "name": "M1",
                        "objective_template": ["capture"],
                        "enemy_ids": ["e1"],
                    }
                }
            )

    def test_load_missions_from_custom_data_dir(self, tmp_path):
        missions = {
            "m1": {
                "id": "m1",
                "era": "wwii",
                "name": "M1",
                "objective_template": ["capture", "extract"],
                "enemy_ids": ["e1"],
            }
        }
        (tmp_path / "missions.json").write_text(json.dumps(missions), encoding="utf-8")
        from content.loaders import load_missions

        assert load_missions(tmp_path) == missions
