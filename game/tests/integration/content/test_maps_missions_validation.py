"""Content schema and cross-reference tests for the shared 1 km map, sites, and missions."""

from __future__ import annotations

import copy
import json
from pathlib import Path

import pytest
from content.loaders import (
    DATA_DIR,
    MissingFileError,
    ValidationFailedError,
    WEATHER_PRESET_IDS,
    load_all_content,
    load_json,
    load_maps,
    load_missions,
    validate_maps,
    validate_missions,
)
from core.contracts import generate_offering

REAL_DIR = DATA_DIR


@pytest.fixture
def real_maps():
    return copy.deepcopy(load_json("maps.json", REAL_DIR))


@pytest.fixture
def real_missions():
    return copy.deepcopy(load_json("missions.json", REAL_DIR))


@pytest.fixture
def real_enemies():
    return copy.deepcopy(load_json("enemies.json", REAL_DIR))


@pytest.fixture
def real_eras():
    return copy.deepcopy(load_json("eras.json", REAL_DIR))


def _map(maps):
    return maps["wwii_shared_front"]


def _site(maps, site_id="village_outskirts"):
    return _map(maps)["sites"][site_id]


def _mission(missions):
    return missions["wwii_patrol"]


class TestMapSchemaValidation:
    def test_real_map_dimensions_and_site_spread(self, real_maps, real_eras):
        validate_maps(real_maps, eras=real_eras)
        game_map = _map(real_maps)
        assert game_map["half_extent"] == 512.0
        assert game_map["ground_size"] == 1028.0
        assert game_map["outer_terrain_extent"] == 768.0
        assert game_map["outer_terrain_step"] == 16.0
        assert len(game_map["sites"]) == 4
        assert game_map["crossroads"]["name"]
        assert len(game_map["roads"]) >= 10
        assert len(game_map["fields"]) >= 8
        assert len(game_map["water"]["creek"]) >= 4

    @pytest.mark.parametrize("data", [[], {}, None, "map"])
    def test_maps_root_must_be_non_empty_object(self, data):
        with pytest.raises(ValidationFailedError):
            validate_maps(data)

    def test_map_entry_must_be_object(self):
        with pytest.raises(ValidationFailedError):
            validate_maps({"m": "not-an-object"})

    def test_map_id_must_match_key(self, real_maps):
        _map(real_maps)["id"] = "other"
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_map_era_must_exist_when_eras_supplied(self, real_maps, real_eras):
        _map(real_maps)["era"] = "unknown_era"
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps, eras=real_eras)

    @pytest.mark.parametrize(
        "field",
        [
            "id",
            "era",
            "name",
            "half_extent",
            "ground_size",
            "outer_terrain_extent",
            "outer_terrain_step",
            "crossroads",
            "roads",
            "fields",
            "mud_patches",
            "craters",
            "puddles",
            "water",
            "sites",
        ],
    )
    def test_map_requires_fields(self, real_maps, field):
        del _map(real_maps)[field]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "field,value",
        [
            ("half_extent", 0),
            ("half_extent", "wide"),
            ("ground_size", 500.0),
            ("outer_terrain_extent", 512.0),
            ("outer_terrain_step", 0),
            ("outer_terrain_step", 900.0),
            ("name", ""),
        ],
    )
    def test_map_numeric_and_text_bounds(self, real_maps, field, value):
        _map(real_maps)[field] = value
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "crossroads",
        [
            "bad",
            {"center": [0.0, 0.0]},
            {"center": [0.0, 0.0], "name": ""},
            {"center": [9999.0, 0.0], "name": "Crossroads"},
            {"center": [0.0], "name": "Crossroads"},
        ],
    )
    def test_crossroads_validation(self, real_maps, crossroads):
        _map(real_maps)["crossroads"] = crossroads
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "roads",
        [
            "bad",
            [],
            ["bad"],
            [{"id": "r1", "from": [0, 0], "to": [10, 0], "width": 4}, "dup"],
        ],
    )
    def test_roads_invalid_shapes(self, real_maps, roads):
        _map(real_maps)["roads"] = roads
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_roads_require_unique_id_and_valid_bounds_and_width(self, real_maps):
        roads = _map(real_maps)["roads"]
        _map(real_maps)["roads"] = [roads[0], dict(roads[0])]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(roads[:1])
        bad[0]["from"] = [9000.0, 0.0]
        _map(real_maps)["roads"] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(roads[:1])
        bad[0]["to"] = "north"
        _map(real_maps)["roads"] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(roads[:1])
        bad[0]["width"] = 0
        _map(real_maps)["roads"] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(roads[:1])
        bad[0]["id"] = ""
        _map(real_maps)["roads"] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "fields",
        [
            "bad",
            [],
            ["bad"],
        ],
    )
    def test_fields_invalid_shapes(self, real_maps, fields):
        _map(real_maps)["fields"] = fields
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "mutation",
        [
            ("center", [900.0, 0.0]),
            ("size", [0.0, 10.0]),
            ("yaw", "east"),
            ("kind", "neon_field"),
        ],
    )
    def test_fields_invalid_values(self, real_maps, mutation):
        field = _map(real_maps)["fields"][0]
        field[mutation[0]] = mutation[1]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize("collection", ["mud_patches", "puddles"])
    def test_mud_and_puddle_validation(self, real_maps, collection):
        items = _map(real_maps)[collection]
        _map(real_maps)[collection] = "bad"
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        _map(real_maps)[collection] = ["bad"]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(items)
        bad[0]["center"] = [999.0, 0.0]
        _map(real_maps)[collection] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(items)
        bad[0]["size"] = [1.0, 0.0]
        _map(real_maps)[collection] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(items)
        bad[0]["yaw"] = "x"
        _map(real_maps)[collection] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_crater_validation(self, real_maps):
        craters = _map(real_maps)["craters"]
        _map(real_maps)["craters"] = "bad"
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        _map(real_maps)["craters"] = ["bad"]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(craters)
        bad[0]["center"] = [899.0, 0.0]
        _map(real_maps)["craters"] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        bad = copy.deepcopy(craters)
        bad[0]["radius"] = 0
        _map(real_maps)["craters"] = bad
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "water",
        [
            "bad",
            {},
            {"pond": "bad", "creek": [[0, 0], [1, 1]]},
            {"pond": {"center": [0, 0], "radii": [0, 3]}, "creek": [[0, 0], [1, 1]]},
            {"pond": {"center": [0, 0], "radii": [3, 3]}, "creek": [[0, 0]]},
            {"pond": {"center": [0, 0], "radii": [3, 3]}, "creek": "bad"},
            {"pond": {"center": [0, 0], "radii": [3, 3]}, "creek": [[999, 0], [1, 1]]},
            {"pond": {"center": [999, 0], "radii": [3, 3]}, "creek": [[0, 0], [1, 1]]},
            {"pond": {"center": [0, 0], "radii": [3, 0]}, "creek": [[0, 0], [1, 1]]},
        ],
    )
    def test_water_validation(self, real_maps, water):
        _map(real_maps)["water"] = water
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize("sites", ["bad", {}, ["bad"], {"s": "bad"}])
    def test_sites_root_validation(self, real_maps, sites):
        _map(real_maps)["sites"] = sites
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_site_identity_and_required_fields(self, real_maps):
        site = _site(real_maps)
        site["id"] = "other"
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        real_maps = copy.deepcopy(real_maps)
        # Re-read a fresh fixture for each missing field via explicit copies.
        original = copy.deepcopy(load_json("maps.json", REAL_DIR))
        for field in (
            "id",
            "name",
            "landmark",
            "description",
            "setting",
            "staging_label",
            "profile",
            "center",
            "radius",
            "staging_center",
            "insertion",
            "objectives",
            "extraction",
            "enemy_spawns",
            "reinforcement_spawns",
        ):
            broken = copy.deepcopy(original)
            del _site(broken)[field]
            with pytest.raises(ValidationFailedError):
                validate_maps(broken)

    @pytest.mark.parametrize(
        "mutation",
        [
            ("profile", "castle"),
            ("center", [900.0, 0.0]),
            ("radius", 0),
            ("staging_center", [400.0, 400.0]),
            ("extraction", [400.0, 400.0]),
            ("insertion", []),
            ("insertion", [[-330.0, 700.0]]),
            ("objectives", []),
            ("enemy_spawns", []),
            ("reinforcement_spawns", []),
        ],
    )
    def test_site_point_and_field_validation(self, real_maps, mutation):
        _site(real_maps)[mutation[0]] = mutation[1]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_site_points_must_stay_inside_site_radius_and_out_of_water(self, real_maps):
        site = _site(real_maps)
        site["insertion"] = [[-900.0, 900.0]]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        maps = copy.deepcopy(load_json("maps.json", REAL_DIR))
        creek_point = _map(maps)["water"]["creek"][1]
        site = _site(maps, "woodland_bridge")
        site["insertion"] = [list(creek_point)]
        site["objectives"] = [list(creek_point), list(creek_point), list(creek_point)]
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)
        # A site placed directly on the pond also fails the water clearance.
        maps = copy.deepcopy(load_json("maps.json", REAL_DIR))
        pond_center = _map(maps)["water"]["pond"]["center"]
        site = _site(maps, "woodland_bridge")
        site["center"] = list(pond_center)
        site["staging_center"] = list(pond_center)
        site["insertion"] = [list(pond_center)]
        site["objectives"] = [list(pond_center), list(pond_center), list(pond_center)]
        site["extraction"] = list(pond_center)
        site["enemy_spawns"] = [list(pond_center)]
        site["reinforcement_spawns"] = [list(pond_center)]
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)

    def test_size_shape_rejected(self, real_maps):
        field = _map(real_maps)["fields"][0]
        field["size"] = "wide"
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_site_points_must_be_within_radius_for_each_anchor(self, real_maps):
        for field in ("staging_center", "objectives", "extraction", "enemy_spawns", "reinforcement_spawns"):
            maps = copy.deepcopy(load_json("maps.json", REAL_DIR))
            site = _site(maps)
            if field in ("objectives", "enemy_spawns", "reinforcement_spawns"):
                site[field] = [[-10.0, -10.0]]
            else:
                site[field] = [-10.0, -10.0]
            with pytest.raises(ValidationFailedError):
                validate_maps(maps)

    def test_overlapping_sites_are_rejected(self, real_maps):
        duplicate = copy.deepcopy(_site(real_maps))
        duplicate["id"] = "village_copy"
        _map(real_maps)["sites"]["village_copy"] = duplicate
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_invalid_creek_point_shape_passes_root_validation_but_fails_point(self, real_maps):
        _map(real_maps)["water"]["creek"] = [[0.0, 0.0], "bad"]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_load_maps_missing_and_cross_era(self, tmp_path, real_maps, real_eras):
        with pytest.raises(MissingFileError):
            load_maps(tmp_path)
        (tmp_path / "maps.json").write_text(json.dumps(real_maps), encoding="utf-8")
        (tmp_path / "eras.json").write_text(json.dumps({"other": {"name": "Other", "factions": ["a", "b"], "weapons": ["w"]}}), encoding="utf-8")
        with pytest.raises(ValidationFailedError):
            load_maps(tmp_path)


class TestMissionBindingValidation:
    def test_real_missions_are_unique_and_bound(self, real_missions, real_maps, real_enemies, real_eras):
        validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)
        assert len(real_missions) == 4
        sites = set()
        staging = set()
        weather = set()
        for mission_id, mission in real_missions.items():
            assert mission["map_id"] == "wwii_shared_front"
            assert mission["site_id"] in _map(real_maps)["sites"]
            assert mission["weather"] in {
                "overcast_dawn",
                "mud_rain",
                "dusk_ember",
                "misty_dawn",
            }
            assert len(mission["objective_descriptions"]) == len(mission["objective_template"])
            site = _site(real_maps, mission["site_id"])
            assert len(mission["enemy_ids"]) == len(site["enemy_spawns"])
            sites.add(mission["site_id"])
            staging.add(tuple(site["staging_center"]))
            weather.add(mission["weather"])
        assert sites == {"village_outskirts", "hill_strongpoint", "supply_depot", "woodland_bridge"}
        assert len(staging) == 4
        assert len(weather) == 4

    def test_contract_offering_still_binds_four_real_missions(self, real_missions):
        mission_ids = sorted(real_missions)
        options = generate_offering(1, rng=__import__("random").Random(11), count=3, mission_ids=mission_ids)
        assert len(options) == 3
        assert len({option.mission_id for option in options}) == 3
        assert {option.mission_id for option in options} <= set(mission_ids)

    def test_standalone_legacy_mission_without_map_fields_remains_valid(self):
        validate_missions(
            {
                "legacy": {
                    "id": "legacy",
                    "era": "wwii",
                    "name": "Legacy",
                    "objective_template": ["capture", "extract"],
                    "enemy_ids": ["german_soldier"],
                }
            }
        )

    def test_mission_with_descriptions_passes(self, real_missions, real_maps, real_enemies, real_eras):
        validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    @pytest.mark.parametrize("data", [[], {}, None])
    def test_missions_root_must_be_non_empty_object(self, data):
        with pytest.raises(ValidationFailedError):
            validate_missions(data)

    def test_mission_entry_must_be_object(self):
        with pytest.raises(ValidationFailedError):
            validate_missions({"m": "bad"})

    @pytest.mark.parametrize("field", ["id", "era", "name", "objective_template", "enemy_ids"])
    def test_mission_requires_fields(self, real_missions, field):
        del _mission(real_missions)[field]
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    def test_mission_id_mismatch(self, real_missions):
        _mission(real_missions)["id"] = "other"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    @pytest.mark.parametrize(
        "template",
        ["bad", [], [""], [123]],
    )
    def test_objective_template_validation(self, real_missions, template):
        _mission(real_missions)["objective_template"] = template
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    @pytest.mark.parametrize(
        "descriptions",
        [
            "bad",
            ["one"],
            ["a", "", "c"],
            ["a", 2, "c"],
        ],
    )
    def test_objective_descriptions_match_template(self, real_missions, descriptions):
        _mission(real_missions)["objective_descriptions"] = descriptions
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    @pytest.mark.parametrize("enemy_ids", ["bad", [], [""], [1]])
    def test_enemy_ids_list_validation(self, real_missions, enemy_ids):
        _mission(real_missions)["enemy_ids"] = enemy_ids
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    def test_enemy_ids_cross_reference(self, real_missions, real_enemies):
        _mission(real_missions)["enemy_ids"] = ["unknown_enemy"]
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, enemies=real_enemies)

    @pytest.mark.parametrize("weather", ["foggy", "", 3, True])
    def test_weather_validation(self, real_missions, weather):
        _mission(real_missions)["weather"] = weather
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    @pytest.mark.parametrize("field,value", [("time_of_day", ""), ("time_of_day", 4), ("setting", " "), ("setting", None)])
    def test_optional_time_and_setting_validation(self, real_missions, field, value):
        if value is None:
            del _mission(real_missions)[field]
            validate_missions(real_missions)
            return
        _mission(real_missions)[field] = value
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    @pytest.mark.parametrize("field,value", [("map_id", ""), ("map_id", 3), ("site_id", ""), ("site_id", 3)])
    def test_map_and_site_id_types(self, real_missions, field, value):
        _mission(real_missions)[field] = value
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions)

    def test_unknown_era_with_eras(self, real_missions, real_eras):
        _mission(real_missions)["era"] = "future"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, eras=real_eras)

    def test_cross_validation_requires_binding_fields(self, real_missions, real_maps, real_enemies, real_eras):
        del _mission(real_missions)["map_id"]
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)
        real_missions = copy.deepcopy(load_json("missions.json", REAL_DIR))
        del _mission(real_missions)["site_id"]
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_missing_weather_rejected(self, real_missions, real_maps, real_enemies, real_eras):
        del _mission(real_missions)["weather"]
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_unknown_map_and_site(self, real_missions, real_maps, real_enemies, real_eras):
        _mission(real_missions)["map_id"] = "missing_map"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)
        real_missions = copy.deepcopy(load_json("missions.json", REAL_DIR))
        _mission(real_missions)["site_id"] = "missing_site"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_era_must_match_map(self, real_missions, real_maps, real_enemies, real_eras):
        _map(real_maps)["era"] = "cold_war"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_objective_count_mismatch(self, real_missions, real_maps, real_enemies, real_eras):
        site = _site(real_maps)
        site["objectives"] = site["objectives"][:2]
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_too_many_enemies(self, real_missions, real_maps, real_enemies, real_eras):
        _mission(real_missions)["enemy_ids"] = ["german_soldier"] * 6
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_duplicate_site_binding(self, real_missions, real_maps, real_enemies, real_eras):
        duplicate = copy.deepcopy(_mission(real_missions))
        duplicate["id"] = "wwii_patrol_copy"
        duplicate["name"] = "Copy Patrol"
        duplicate["weather"] = "mud_rain"
        real_missions["wwii_patrol_copy"] = duplicate
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_duplicate_composition_rejected(self, real_missions, real_maps, real_enemies, real_eras):
        real_missions["wwii_strongpoint"]["weather"] = "overcast_dawn"
        real_missions["wwii_strongpoint"]["enemy_ids"] = list(real_missions["wwii_patrol"]["enemy_ids"])
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_load_missions_cross_validates_when_maps_present(self, tmp_path, real_missions, real_maps, real_enemies, real_eras):
        (tmp_path / "missions.json").write_text(json.dumps(real_missions), encoding="utf-8")
        (tmp_path / "maps.json").write_text(json.dumps(real_maps), encoding="utf-8")
        (tmp_path / "enemies.json").write_text(json.dumps(real_enemies), encoding="utf-8")
        (tmp_path / "eras.json").write_text(json.dumps(real_eras), encoding="utf-8")
        assert load_missions(tmp_path) == real_missions
        broken = copy.deepcopy(real_missions)
        _mission(broken)["site_id"] = "missing_site"
        (tmp_path / "missions.json").write_text(json.dumps(broken), encoding="utf-8")
        with pytest.raises(ValidationFailedError):
            load_missions(tmp_path)

    def test_load_missions_missing_file(self, tmp_path):
        with pytest.raises(MissingFileError):
            load_missions(tmp_path)

    def test_load_all_content_missing_maps_file(self, tmp_path):
        load_json_min = {
            "eras.json": {"wwii": {"name": "WWII", "factions": ["a", "b"], "weapons": ["w"]}},
            "weapons.json": {"w": {"name": "W", "damage_min": 1, "damage_max": 2}},
            "enemies.json": {"e": {"name": "E", "health": 10, "armor_value": 0}},
            "missions.json": {
                "m": {
                    "id": "m",
                    "era": "wwii",
                    "name": "M",
                    "objective_template": ["capture"],
                    "enemy_ids": ["e"],
                }
            },
        }
        for name, payload in load_json_min.items():
            (tmp_path / name).write_text(json.dumps(payload), encoding="utf-8")
        with pytest.raises(MissingFileError):
            load_all_content(tmp_path)

    def test_real_content_loads_with_maps_section(self):
        content = load_all_content(REAL_DIR)
        assert set(content) == {"eras", "weapons", "enemies", "maps", "missions"}
        assert len(content["maps"]["wwii_shared_front"]["sites"]) == 4
        assert len(content["missions"]) == 4
