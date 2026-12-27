"""Integration tests - content loader validation and failure modes."""

from __future__ import annotations

import json

import pytest
from content.loaders import (
    ContentError,
    MissingFileError,
    ValidationFailedError,
    WEATHER_PRESET_IDS,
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
        validate_weapons({
            "rifle": {
                "damage_min": 1,
                "damage_max": 2,
                "automatic": True,
                "fire_modes": ["auto", "burst"],
                "reserve_ammo": 30,
                "burst_rounds": 4,
            }
        })

    @pytest.mark.parametrize(
        "extra",
        [
            {"fire_modes": []},
            {"fire_modes": ["auto"]},
            {"fire_modes": ["auto"], "automatic": False},
            {"fire_modes": ["single", "single"]},
            {"fire_modes": ["single", "invalid"]},
            {"reserve_ammo": 0},
            {"reserve_ammo": True},
            {"burst_rounds": 0},
            {"burst_rounds": 12},
        ],
    )
    def test_invalid_weapon_fire_mode_or_ammo_fields_rejected(self, extra):
        weapon = {"damage_min": 1, "damage_max": 2}
        weapon.update(extra)
        with pytest.raises(ValidationFailedError):
            validate_weapons({"rifle": weapon})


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
        validate_enemies({
            "soldier": {
                "health": 60,
                "armor_value": 1,
                "ai_role": "gunner",
                "squad_role": "support",
                "fov_degrees": 180,
                "cover_radius": 7.5,
                "preferred_range": 18,
                "hearing_range": 42,
                "perception_gain": 0.9,
            }
        })

    @pytest.mark.parametrize(
        "extra",
        [
            {"ai_role": "sniper"},
            {"ai_role": 3},
            {"squad_role": "sniper"},
            {"squad_role": 2},
            {"fov_degrees": 29},
            {"fov_degrees": 361},
            {"cover_radius": -1},
            {"cover_radius": 21},
            {"preferred_range": 0},
            {"preferred_range": "far"},
            {"hearing_range": 4.9},
            {"hearing_range": 120.1},
            {"perception_gain": 0.24},
            {"perception_gain": 3.01},
            {"perception_gain": "fast"},
        ],
    )
    def test_invalid_enemy_ai_fields_rejected(self, extra):
        enemy = {"health": 60, "armor_value": 1}
        enemy.update(extra)
        with pytest.raises(ValidationFailedError):
            validate_enemies({"soldier": enemy})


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
                        "era": "era",
                        "name": "M1",
                        "map_id": "test_map",
                        "site_id": "test_site",
                        "weather": "overcast_dawn",
                        "objective_template": ["capture", "extract"],
                        "enemy_ids": ["e"],
                    }
                }
            ),
            encoding="utf-8",
        )
        (tmp_path / "maps.json").write_text(
            json.dumps(
                {
                    "test_map": {
                        "id": "test_map",
                        "era": "era",
                        "name": "Test Map",
                        "half_extent": 80.0,
                        "ground_size": 164.0,
                        "outer_terrain_extent": 120.0,
                        "outer_terrain_step": 8.0,
                        "crossroads": {"center": [0.0, 0.0], "name": "Crossroads"},
                        "roads": [
                            {"id": "main", "from": [0.0, -70.0], "to": [0.0, 70.0], "width": 5.0}
                        ],
                        "fields": [
                            {
                                "center": [30.0, 30.0],
                                "size": [20.0, 16.0],
                                "yaw": 0.0,
                                "kind": "field_dry",
                            }
                        ],
                        "mud_patches": [
                            {"center": [10.0, 10.0], "size": [8.0, 5.0], "yaw": 0.0}
                        ],
                        "craters": [{"center": [-20.0, 20.0], "radius": 1.0}],
                        "puddles": [
                            {"center": [20.0, 20.0], "size": [1.5, 1.0], "yaw": 0.0}
                        ],
                        "water": {
                            "pond": {"center": [50.0, -50.0], "radii": [5.0, 3.0]},
                            "creek": [[60.0, 50.0], [50.0, 40.0]],
                        },
                        "sites": {
                            "test_site": {
                                "id": "test_site",
                                "name": "Test Sector",
                                "landmark": "Test landmark",
                                "description": "Test sector",
                                "setting": "Test setting",
                                "profile": "village",
                                "center": [0.0, 0.0],
                                "radius": 40.0,
                                "staging_center": [0.0, 20.0],
                                "staging_label": "Test staging",
                                "insertion": [[0.0, 20.0], [2.0, 20.0]],
                                "objectives": [[0.0, 0.0], [10.0, 10.0]],
                                "extraction": [10.0, 10.0],
                                "enemy_spawns": [[-10.0, -10.0]],
                                "reinforcement_spawns": [[-15.0, 15.0]],
                            }
                        },
                    }
                }
            ),
            encoding="utf-8",
        )
        content = load_all_content(tmp_path)
        assert set(content) == {"eras", "weapons", "enemies", "maps", "missions"}
        assert content["eras"]["era"]["name"] == "Era"
        assert content["weapons"]["w"]["damage_max"] == 2
        assert content["missions"]["m1"]["era"] == "era"
        assert content["enemies"]["e"]["health"] == 10
        assert content["maps"]["test_map"]["half_extent"] == 80.0


class TestRealContentMapBindings:
    def test_real_content_has_four_missions_on_one_shared_map(self):
        content = load_all_content()
        maps = content["maps"]
        missions = content["missions"]
        assert list(maps) == ["wwii_shared_front"]
        game_map = maps["wwii_shared_front"]
        assert game_map["half_extent"] == 1024.0
        assert game_map["ground_size"] == 2052.0
        assert len(game_map["sites"]) == 4
        assert len(missions) == 4
        bound_sites = set()
        bound_positions = set()
        for mission_id, mission in missions.items():
            assert mission["map_id"] == "wwii_shared_front"
            site = game_map["sites"][mission["site_id"]]
            bound_sites.add(mission["site_id"])
            template = mission["objective_template"]
            assert 4 <= len(template) <= 8
            assert template[-1] == "extract"
            assert len(set(template[:-1])) >= 3
            assert len(mission["objective_descriptions"]) == len(template)
            assert len(mission["objectives"]) == len(template)
            assert sum(1 for entry in mission["objectives"] if entry.get("optional")) >= 1
            assert mission["camp"]["radius"] >= 12.0
            assert len(mission["camp"]["spawn_positions"]) >= 4
            assault = mission["assault"]
            defense = mission["defense"]
            assert len(site["objectives"]) == 3
            assert len(assault["garrison_positions"]) >= 8
            assert 4.0 <= assault["radius"] <= 30.0
            assert len(defense["waves"]) == 3
            assert defense["waves"] == sorted(defense["waves"])
            assert 0.0 < defense["bonus_xp_percent"] <= 1.0
            assert len(defense.get("wave_spawn_positions", [])) >= 4
            assert mission["weather"] in WEATHER_PRESET_IDS
            assert len(mission["enemy_ids"]) <= len(site["enemy_spawns"])
            key_positions = (
                tuple(site["staging_center"]),
                tuple(site["extraction"]),
                tuple(site["objectives"][0]),
            )
            assert key_positions not in bound_positions, f"{mission_id} reuses another mission's coordinates"
            bound_positions.add(key_positions)
            assert tuple(assault["position"]) not in {
                tuple(other["assault"]["position"]) for other in missions.values() if other is not mission
            }
        assert len(bound_sites) == 4
        assert {m["weather"] for m in missions.values()} == {
            "overcast_dawn",
            "mud_rain",
            "dusk_ember",
            "misty_dawn",
        }
        assert {m["enemy_ids"][0] for m in missions.values()} != {missions["wwii_patrol"]["enemy_ids"][0]}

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
