"""Integration tests - content loader validation and failure modes."""

from __future__ import annotations

import copy
import json

import pytest
from content.loaders import (
    ContentError,
    MissingFileError,
    ValidationFailedError,
    load_legacy_ww2_content,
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
    def test_real_content_has_two_ww1_orders_on_shared_ancre_map(self):
        content = load_all_content()
        maps = content["maps"]
        missions = content["missions"]
        assert list(maps) == ["ancre_trois_tilleuls"]
        game_map = maps["ancre_trois_tilleuls"]
        assert game_map["era"] == "ww1"
        assert game_map["half_extent"] == 512.0
        assert game_map["ground_size"] == 1028.0
        assert list(game_map["sites"]) == ["juniper_pocket"]
        site = game_map["sites"]["juniper_pocket"]
        assert site["setting"].startswith("Somme/Ancre")
        assert len(missions) == 2
        assert set(missions) == {"ww1_over_the_top", "ww1_stand_to"}
        for mission_id, mission in missions.items():
            assert mission["era"] == "ww1"
            assert mission["map_id"] == "ancre_trois_tilleuls"
            assert mission["site_id"] == "juniper_pocket"
            assert mission["sector_id"] == "juniper_pocket"
            assert mission["shared_sector"] is True
            assert mission["side_selectable"] is True
            assert set(mission["player_sides"]) == {"british_commonwealth", "german_empire"}
            assert mission["anchor_side"] == "british_commonwealth"
            template = mission["objective_template"]
            assert 4 <= len(template) <= 8
            assert template[-1] == "extract"
            assert len(mission["objective_descriptions"]) == len(template)
            assert len(mission["enemy_ids"]) <= len(site["enemy_spawns"])
            assert set(mission["enemy_ids_by_player_side"]) == {"british_commonwealth", "german_empire"}
            assert mission["weather"] in WEATHER_PRESET_IDS
            for side, enemy_ids in mission["enemy_ids_by_player_side"].items():
                assert enemy_ids
                for enemy_id in enemy_ids:
                    enemy = content["enemies"][enemy_id]
                    assert enemy["side"] != side, "opposition must come from the other side"
            assert mission["optional_objective_indices"]
        assert {m["weather"] for m in missions.values()} == {"overcast_dawn", "misty_dawn"}
        assert set(content["eras"]) == {"ww1"}
        assert content["eras"]["ww1"]["active"] is True
        assert {f["id"] for f in content["eras"]["ww1"]["factions"]} == {
            "british_commonwealth",
            "german_empire",
        }
        assert len(content["weapons"]) == 10
        assert len(content["enemies"]) == 12

    def test_get_weapon_by_class_maps_classes_and_defaults(self):
        support = get_weapon_by_class("support")
        assert support is not None and support["id"] == "webley_mk6"
        german_support = get_weapon_by_class("support", player_side="german_empire")
        assert german_support is not None and german_support["id"] == "luger_p08"
        specialist = get_weapon_by_class("specialist")
        assert specialist is not None and specialist["id"] == "smle_no1_mk3"
        fallback = get_weapon_by_class("unknown_class")
        assert fallback is not None and fallback["id"] == "smle_no1_mk3"
        legacy = load_legacy_ww2_content()
        assert len(legacy["weapons"]) == 5
        assert len(legacy["missions"]) == 4



class TestWW1ActiveLoaderValidation:
    def test_throwable_and_melee_allow_zero_reserve_ammo(self):
        validate_weapons({
            "grenade": {
                "type": "throwable",
                "damage_min": 70,
                "damage_max": 110,
                "reserve_ammo": 0,
                "fire_modes": ["single"],
                "automatic": False,
            },
            "bayonet": {
                "type": "melee",
                "damage_min": 50,
                "damage_max": 70,
                "reserve_ammo": 0,
            },
        })
        with pytest.raises(ValidationFailedError):
            validate_weapons({
                "rifle": {
                    "type": "rifle",
                    "damage_min": 40,
                    "damage_max": 60,
                    "reserve_ammo": 0,
                }
            })
        with pytest.raises(ValidationFailedError):
            validate_weapons({"blade": {"type": "laser", "damage_min": 1, "damage_max": 2}})

    def test_enemy_side_role_kit_fields_are_strict(self):
        validate_enemies({
            "german_rifleman": {
                "health": 64,
                "armor_value": 1.5,
                "side": "german_empire",
                "role": "rifleman",
                "era": "ww1",
                "weapon_id": "gewehr_98",
                "kit": ["stielhandgranate_m1917", "trench_club"],
            }
        })
        for extra in (
            {"side": "french"},
            {"role": "medic"},
            {"era": ""},
            {"weapon_id": ""},
            {"kit": "not-a-list"},
            {"kit": [""]},
        ):
            enemy = {"health": 60, "armor_value": 1}
            enemy.update(extra)
            with pytest.raises(ValidationFailedError):
                validate_enemies({"enemy": enemy})

    def test_shared_sector_missions_allow_same_site_but_unshared_duplicates_reject(self):
        contacts = {
            "m1": {
                "id": "m1",
                "era": "ww1",
                "name": "M1",
                "objective_template": ["clear", "extract"],
                "enemy_ids": ["german_rifleman"],
                "weather": "overcast_dawn",
                "side_selectable": True,
                "player_sides": ["british_commonwealth", "german_empire"],
                "anchor_side": "british_commonwealth",
                "sector_id": "juniper_pocket",
                "shared_sector": True,
                "enemy_ids_by_player_side": {
                    "british_commonwealth": ["german_rifleman"],
                    "german_empire": ["british_rifleman"],
                },
            }
        }
        validate_missions(contacts)
        # Shared-sector missions may bind the same map/site when both opt in.
        maps = {
            "m": {
                "id": "m",
                "era": "wwii",
                "sites": {"s": {"id": "s", "enemy_spawns": [[0.0, 0.0]]}},
            }
        }
        enemies = {"e": {"health": 10, "armor_value": 1}}
        shared_pair = {
            "a": {
                "id": "a", "era": "wwii", "name": "A",
                "objective_template": ["capture", "extract"], "enemy_ids": ["e"],
                "map_id": "m", "site_id": "s", "weather": "overcast_dawn",
                "shared_sector": True,
            },
            "b": {
                "id": "b", "era": "wwii", "name": "B",
                "objective_template": ["capture", "extract"], "enemy_ids": ["e"],
                "map_id": "m", "site_id": "s", "weather": "mud_rain",
                "shared_sector": True,
            },
        }
        validate_missions(shared_pair, maps=maps, enemies=enemies)
        # Legacy unshared missions are still rejected on duplicate map/site binding.
        unshared = copy.deepcopy(shared_pair)
        unshared["a"].pop("shared_sector")
        unshared["b"].pop("shared_sector")
        with pytest.raises(ValidationFailedError):
            validate_missions(unshared, maps=maps, enemies=enemies)

    def test_order_field_validation_rejects_bad_side_templates(self):
        base = {
            "m1": {
                "id": "m1", "era": "ww1", "name": "M1",
                "objective_template": ["clear", "extract"],
                "enemy_ids": ["german_rifleman"],
                "side_selectable": True,
                "player_sides": ["british_commonwealth", "german_empire"],
                "anchor_side": "british_commonwealth",
                "sector_id": "juniper_pocket",
                "enemy_ids_by_player_side": {
                    "british_commonwealth": ["german_rifleman"],
                    "german_empire": ["british_rifleman"],
                },
                "optional_objective_indices": [0],
            }
        }
        validate_missions(base)
        for mutation in (
            lambda m: m.__setitem__("side_selectable", "yes"),
            lambda m: m.__setitem__("player_sides", ["british_commonwealth"]),
            lambda m: m.__setitem__("anchor_side", "french"),
            lambda m: m.pop("sector_id"),
            lambda m: m.pop("enemy_ids_by_player_side"),
            lambda m: m.__setitem__("enemy_ids_by_player_side", {"british_commonwealth": ["german_rifleman"]}),
            lambda m: m.__setitem__("enemy_ids_by_player_side", {"british_commonwealth": [], "german_empire": ["british_rifleman"]}),
            lambda m: m.__setitem__("optional_objective_indices", [1]),
            lambda m: m.__setitem__("optional_objective_indices", [5]),
            lambda m: m.__setitem__("optional_objective_indices", ["0"]),
            lambda m: m.__setitem__("optional_objective_indices", [0, 0]),
            lambda m: m.__setitem__("shared_sector", "yes"),
        ):
            data = {"m1": copy.deepcopy(base["m1"])}
            mutation(data["m1"])
            with pytest.raises(ValidationFailedError):
                validate_missions(data)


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
