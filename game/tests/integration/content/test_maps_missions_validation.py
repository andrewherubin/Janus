"""Content schema and cross-reference tests for the shared 2 km map, sites, and missions."""

from __future__ import annotations

import copy
import json
import math
from pathlib import Path

import pytest
from content.loaders import (
    DATA_DIR,
    LANDMARK_KINDS,
    MissingFileError,
    TerrainHeight,
    ValidationFailedError,
    WEATHER_PRESET_IDS,
    load_all_content,
    load_json,
    load_maps,
    load_missions,
    validate_elevation,
    validate_maps,
    validate_missions,
)
from core.contracts import generate_offering

REAL_DIR = DATA_DIR


@pytest.fixture
def real_maps():
    return copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))


@pytest.fixture
def real_missions():
    return copy.deepcopy(load_json("legacy_ww2_missions.json", REAL_DIR))


@pytest.fixture
def real_enemies():
    return copy.deepcopy(load_json("legacy_ww2_enemies.json", REAL_DIR))


@pytest.fixture
def real_eras():
    return copy.deepcopy(load_json("legacy_ww2_eras.json", REAL_DIR))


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
        assert game_map["half_extent"] == 1024.0
        assert game_map["ground_size"] == 2052.0
        assert game_map["outer_terrain_extent"] == 1536.0
        assert game_map["outer_terrain_step"] == 32.0
        assert len(game_map["sites"]) == 4
        assert game_map["crossroads"]["name"]
        assert len(game_map["roads"]) >= 40
        assert len(game_map["fields"]) >= 30
        assert len(game_map.get("hamlets", [])) == 6
        assert len(game_map["water"]["creek"]) >= 8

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
            ("outer_terrain_step", 1600.0),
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

    def test_hamlets_validation(self, real_maps):
        real_maps["wwii_shared_front"]["hamlets"][0]["name"] = "Checked Hamlet"
        validate_maps(real_maps)
        for bad_hamlets in ("bad", ["bad"]):
            broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
            _map(broken)["hamlets"] = bad_hamlets
            with pytest.raises(ValidationFailedError):
                validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["hamlets"][1]["id"] = _map(broken)["hamlets"][0]["id"]
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["hamlets"][0]["name"] = ""
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["hamlets"][0]["center"] = [2000.0, 0.0]
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["hamlets"][0]["yaw"] = "north"
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)

    def test_landmarks_validation(self, real_maps):
        real_maps["wwii_shared_front"]["landmarks"] = _map(real_maps)["landmarks"][:-1]
        validate_maps(real_maps)
        for bad_landmarks in ("bad", ["bad"]):
            broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
            _map(broken)["landmarks"] = bad_landmarks
            with pytest.raises(ValidationFailedError):
                validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["landmarks"][0]["id"] = ""
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["landmarks"][1]["id"] = _map(broken)["landmarks"][0]["id"]
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["landmarks"][0]["kind"] = "neon_arcade"
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["landmarks"][0]["center"] = [2000.0, 0.0]
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["landmarks"][0]["center"] = [0.0]
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(broken)["landmarks"][0]["yaw"] = "north"
        with pytest.raises(ValidationFailedError):
            validate_maps(broken)
        broken = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        del _map(broken)["landmarks"]
        validate_maps(broken)

    def test_real_map_landmarks_are_diverse_and_clear_of_water(self, real_maps, real_eras):
        validate_maps(real_maps, eras=real_eras)
        landmarks = _map(real_maps)["landmarks"]
        assert len(landmarks) == 56
        assert {item["kind"] for item in landmarks} == LANDMARK_KINDS - {
            "flooded_crater_basin", "pillbox", "ruined_mill", "orchard",
            "sunken_road", "graveyard", "dugout", "mg_post", "well", "shattered_tree",
        }
        assert len({item["id"] for item in landmarks}) == len(landmarks)
        pond = _map(real_maps)["water"]["pond"]
        px, pz = pond["center"]
        prx, prz = pond["radii"]
        half = float(_map(real_maps)["half_extent"])
        for landmark in landmarks:
            x, z = landmark["center"]
            assert abs(x) <= half - 2.0 and abs(z) <= half - 2.0
            # Landmarks stay outside the flooded pond basin.
            assert ((x - px) / (prx + 2.0)) ** 2 + ((z - pz) / (prz + 2.0)) ** 2 > 1.0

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
            ("center", [2000.0, 0.0]),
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
        bad[0]["center"] = [2000.0, 0.0]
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
        bad[0]["center"] = [2000.0, 0.0]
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
            {"pond": {"center": [0, 0], "radii": [3, 3]}, "creek": [[2000, 0], [1, 1]]},
            {"pond": {"center": [2000, 0], "radii": [3, 3]}, "creek": [[0, 0], [1, 1]]},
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
        original = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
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
            ("center", [2000.0, 0.0]),
            ("radius", 0),
            ("staging_center", [400.0, 400.0]),
            ("extraction", [400.0, 400.0]),
            ("insertion", []),
            ("insertion", [[-1200.0, 700.0]]),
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
        site["insertion"] = [[-1200.0, 900.0]]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        creek_point = _map(maps)["water"]["creek"][13]
        site = _site(maps, "woodland_bridge")
        site["insertion"] = [list(creek_point)]
        site["objectives"] = [list(creek_point), list(creek_point), list(creek_point)]
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)
        # A site placed directly on the pond also fails the water clearance.
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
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
            maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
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
        real_missions = copy.deepcopy(load_json("legacy_ww2_missions.json", REAL_DIR))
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
        real_missions = copy.deepcopy(load_json("legacy_ww2_missions.json", REAL_DIR))
        _mission(real_missions)["site_id"] = "missing_site"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_era_must_match_map(self, real_missions, real_maps, real_enemies, real_eras):
        _map(real_maps)["era"] = "cold_war"
        with pytest.raises(ValidationFailedError):
            validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_assault_and_defense_fields(self, real_missions, real_maps, real_enemies, real_eras):
        # Assault garrison must be sizable and sector-bounded.
        bad = copy.deepcopy(real_missions)
        _mission(bad)["assault"]["garrison_positions"] = _mission(bad)["assault"]["garrison_positions"][:7]
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        _mission(bad)["assault"]["garrison_positions"][0] = [2000.0, 2000.0]
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        _mission(bad)["assault"]["position"] = [2000.0, 2000.0]
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        _mission(bad)["assault"]["position"] = list(_map(real_maps)["water"]["pond"]["center"])
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        _mission(bad)["assault"]["radius"] = 0.0
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        del _mission(bad)["assault"]["label"]
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        # Optional defense waves/bonus validation.
        for mutation in (
            lambda m: m["defense"].__setitem__("waves", [4]),
            lambda m: m["defense"].__setitem__("waves", ["4", 5, 6]),
            lambda m: m["defense"].__setitem__("waves", [4, 5, 99]),
            lambda m: m["defense"].__setitem__("bonus_xp_percent", 1.5),
            lambda m: m["defense"].__setitem__("wave_delay_seconds", 0.0),
            lambda m: m.__setitem__("assault", "bad"),
            lambda m: m.__setitem__("defense", "bad"),
        ):
            bad = copy.deepcopy(real_missions)
            mutation(_mission(bad))
            with pytest.raises(ValidationFailedError):
                validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_real_missions_have_varied_local_objective_chains_camps_and_props(
        self, real_missions, real_maps, real_enemies, real_eras
    ):
        validate_missions(real_missions, maps=real_maps, enemies=real_enemies, eras=real_eras)
        all_kinds = set()
        all_props = set()
        sequences = set()
        for mission_id, mission in real_missions.items():
            template = mission["objective_template"]
            sequences.add(tuple(template))
            assert 4 <= len(template) <= 8
            assert template[-1] == "extract"
            assert len(mission["objectives"]) == len(template)
            assert any(entry.get("optional") for entry in mission["objectives"])
            site = _site(real_maps, mission["site_id"])
            camp = mission["camp"]
            assert len(camp["spawn_positions"]) >= 4
            for spawn in camp["spawn_positions"]:
                assert math.hypot(spawn[0] - site["staging_center"][0], spawn[1] - site["staging_center"][1]) <= camp["radius"]
            for entry in mission["objectives"]:
                all_kinds.add(entry["kind"])
                if entry.get("prop"):
                    all_props.add(entry["prop"])
                if entry["kind"] == "extract":
                    continue
                assert entry["position"] not in camp["spawn_positions"]
                if entry["kind"] == "clear":
                    assert len(entry["enemy_positions"]) >= 2
                if entry["kind"] == "defend":
                    assert 1.0 <= entry["duration_seconds"] <= 60.0
                if entry.get("enemy_positions"):
                    for enemy in entry["enemy_positions"]:
                        assert math.hypot(enemy[0] - entry["position"][0], enemy[1] - entry["position"][1]) <= 32.0
                        assert math.hypot(enemy[0] - site["staging_center"][0], enemy[1] - site["staging_center"][1]) > camp["radius"] + 10.0
            # Objective chain stays local to its own sector rather than crossing the 2 km map.
            positions = [entry["position"] for entry in mission["objectives"] if entry["kind"] != "extract"]
            for index, point in enumerate(positions):
                assert math.hypot(point[0] - site["center"][0], point[1] - site["center"][1]) <= site["radius"]
                for other in positions[:index]:
                    assert math.hypot(point[0] - other[0], point[1] - other[1]) >= 24.0
        assert len(sequences) == 4
        assert {"capture", "secure", "clear", "destroy", "recon", "retrieve", "defend", "extract"} <= all_kinds
        assert {"cache", "radio", "artillery", "truck", "intel", "observation", "signal", "checkpoint"} <= all_props

    def test_cross_validation_camp_and_objectives_schema_rejections(
        self, real_missions, real_maps, real_enemies, real_eras
    ):
        mutations = [
            lambda m: m.__setitem__("camp", "bad"),
            lambda m: m["camp"].__setitem__("radius", 4.0),
            lambda m: m["camp"].__setitem__("label", "x"),
            lambda m: m["camp"].__setitem__("spawn_positions", m["camp"]["spawn_positions"][:3]),
            lambda m: m["camp"].__setitem__("spawn_positions", [[0.0, 0.0]] * 4),
            lambda m: m["camp"].__setitem__("description", ""),
            lambda m: m.__setitem__("objectives", "bad"),
            lambda m: m.__setitem__("objectives", m["objectives"][:3]),
            lambda m: m["objectives"][0].__setitem__("kind", "unknown_kind"),
            lambda m: m["objectives"][0].__setitem__("kind", "recon"),
            lambda m: m["objectives"][0].__setitem__("description", "mismatched"),
            lambda m: m["objectives"][0].__setitem__("description", ""),
            lambda m: m["objectives"][0].__setitem__("prop", "spaceship"),
            lambda m: m["objectives"][0].__setitem__("optional", "yes"),
            lambda m: m["objectives"][0].__setitem__("radius", 0.0),
            lambda m: m["objectives"][0].__setitem__("hold_seconds", 99.0),
            lambda m: m["objectives"][-1].__setitem__("position", m["objectives"][0]["position"]),
            lambda m: m["objectives"][0].pop("position"),
            lambda m: m["objectives"][0].__setitem__("position", [2000.0, 2000.0]),
            lambda m: m["objectives"][0].__setitem__("position", list(_map(real_maps)["water"]["pond"]["center"])),
            lambda m: m["objectives"][0].__setitem__("position", list(m["objectives"][1]["position"])),
            lambda m: m["objectives"][0].__setitem__("position", list(_site(real_maps, "village_outskirts")["staging_center"])),
            lambda m: m["objectives"][0].__setitem__("enemy_positions", "bad"),
            lambda m: m["objectives"][0].__setitem__("enemy_positions", [[2000.0, 2000.0]]),
            lambda m: m["objectives"][0].__setitem__("enemy_positions", [m["objectives"][0]["position"]]),
            lambda m: m["objectives"][0].__setitem__("enemy_positions", [list(_site(real_maps, "village_outskirts")["staging_center"])]),
            lambda m: next(o for o in m["objectives"] if o["kind"] == "clear").__setitem__("enemy_positions", [[-680.0, 440.0]]),
        ]
        for mutate in mutations:
            bad = copy.deepcopy(real_missions)
            mutate(_mission(bad))
            with pytest.raises(ValidationFailedError):
                validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        defend_mutations = [
            lambda m: next(o for o in m["objectives"] if o["kind"] == "defend").pop("duration_seconds"),
            lambda m: next(o for o in m["objectives"] if o["kind"] == "defend").__setitem__("duration_seconds", 0.0),
        ]
        for mutate in defend_mutations:
            bad = copy.deepcopy(real_missions)
            mutate(bad["wwii_strongpoint"])
            with pytest.raises(ValidationFailedError):
                validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_optional_camp_and_objective_edge_cases(
        self, real_missions, real_maps, real_enemies, real_eras
    ):
        valid = copy.deepcopy(real_missions)
        del valid["wwii_patrol"]["camp"]["spawn_positions"]
        validate_missions(valid, maps=real_maps, enemies=real_enemies, eras=real_eras)
        valid = copy.deepcopy(real_missions)
        valid["wwii_patrol"]["camp"]["safe_radius"] = 30.0
        validate_missions(valid, maps=real_maps, enemies=real_enemies, eras=real_eras)
        invalid_mutations = [
            lambda m: m["camp"].__setitem__("safe_radius", 24.0),
            lambda m: m["camp"].__setitem__("description", "short"),
            lambda m: m["camp"].__setitem__(
                "spawn_positions",
                m["camp"]["spawn_positions"] + m["camp"]["spawn_positions"][:3],
            ),
            lambda m: m["camp"]["spawn_positions"].__setitem__(1, m["camp"]["spawn_positions"][0]),
            lambda m: m["objectives"][0].pop("label"),
            lambda m: m["objectives"][0].__setitem__(
                "enemy_positions", [m["objectives"][0]["enemy_positions"][0]] * 7
            ),
            lambda m: m["objectives"][0]["enemy_positions"].__setitem__(
                0, [m["objectives"][0]["position"][0] + 40.0, m["objectives"][0]["position"][1]]
            ),
            lambda m: m["objectives"][0]["enemy_positions"].__setitem__(
                1, list(m["objectives"][0]["enemy_positions"][0])
            ),
            lambda m: m["objectives"][-2].__setitem__(
                "position", [m["objectives"][-2]["position"][0] + 1.0, m["objectives"][-2]["position"][1]]
            ),
        ]
        for mutate in invalid_mutations:
            bad = copy.deepcopy(real_missions)
            mutate(_mission(bad))
            with pytest.raises(ValidationFailedError):
                validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_cross_validation_wrong_objective_count_or_template_kind_rejected(
        self, real_missions, real_maps, real_enemies, real_eras
    ):
        bad = copy.deepcopy(real_missions)
        _mission(bad)["objectives"] = _mission(bad)["objectives"][:2]
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        _mission(bad)["objective_template"][0] = "recon"
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)
        bad = copy.deepcopy(real_missions)
        _mission(bad)["objective_template"][-1] = "capture"
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)

    def test_road_and_water_clearance_helpers_reject_blocked_objective_positions(
        self, real_missions, real_maps, real_enemies, real_eras
    ):
        # Put a secondary objective directly on a main road and on the pond.
        bad = copy.deepcopy(real_missions)
        road = _map(real_maps)["roads"][0]
        midpoint = [(road["from"][0] + road["to"][0]) * 0.5, (road["from"][1] + road["to"][1]) * 0.5]
        _mission(bad)["objectives"][0]["position"] = midpoint
        with pytest.raises(ValidationFailedError):
            validate_missions(bad, maps=real_maps, enemies=real_enemies, eras=real_eras)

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
        assert list(content["eras"]) == ["ww1"]
        assert list(content["maps"]) == ["ancre_trois_tilleuls"]
        assert len(content["maps"]["ancre_trois_tilleuls"]["sites"]) == 1
        assert set(content["missions"]) == {"ww1_over_the_top", "ww1_stand_to"}
        assert len(content["weapons"]) == 10
        assert len(content["enemies"]) == 8



class TestElevationValidation:
    def test_real_map_elevation_schema_and_heights(self, real_maps, real_eras):
        validate_maps(real_maps, eras=real_eras)
        game_map = _map(real_maps)
        elevation = game_map["elevation"]
        assert elevation["cell_size"] == 16.0
        assert 20.0 <= elevation["max_grade_degrees"] <= 35.0
        assert len(elevation["hills"]) >= 4
        assert len(elevation["depressions"]) >= 1
        assert len(elevation["pads"]) >= 3
        model = TerrainHeight(game_map)
        assert model.has_elevation
        sites = game_map["sites"]
        heights = {
            site_id: model.height_at(*site["center"])
            for site_id, site in sites.items()
        }
        assert heights["hill_strongpoint"] > heights["village_outskirts"] + 6.0
        assert heights["village_outskirts"] > heights["woodland_bridge"] + 2.0
        pond = game_map["water"]["pond"]
        pond_height = model.height_at(*pond["center"])
        assert pond_height < heights["village_outskirts"] - 8.0
        assert model.pond_water_level() > pond_height
        assert model.creek_depth() > 0.5
        sample_heights = [
            model.height_at(x, z)
            for x in range(-1024, 1025, 128)
            for z in range(-1024, 1025, 128)
        ]
        assert max(sample_heights) - min(sample_heights) > 10.0
        assert model.height_at(0.0, 0.0) == model.height_at(0.0, 0.0)
        for site in sites.values():
            for key in ("staging_center", "extraction"):
                point = site[key]
                assert model.pad_flat_coverage(*point)
                assert model.slope_degrees_at(*point) <= model.max_grade_degrees + 0.1
            for list_key in ("objectives", "enemy_spawns", "reinforcement_spawns", "insertion"):
                for point in site[list_key]:
                    assert model.slope_degrees_at(*point) <= model.max_grade_degrees + 0.1
        assert model.slope_degrees_at(12.0, 12.0, 0.0) >= 0.0
        legacy = TerrainHeight({"sites": {}})
        assert not legacy.has_elevation
        assert legacy.height_at(40.0, -20.0) == 0.0
        assert legacy.slope_degrees_at(40.0, -20.0) == 0.0
        assert not legacy.pad_flat_coverage(0.0, 0.0)
        assert legacy.pond_water_level() == 0.0
        assert legacy.creek_depth() == 0.0

    def test_terrain_height_parity_fixture(self, real_maps):
        fixture_path = DATA_DIR.parent / "tests" / "parity" / "terrain_height_cases.json"
        fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
        assert fixture["map_id"] == "wwii_shared_front"
        model = TerrainHeight(_map(real_maps))
        assert len(fixture["cases"]) >= 15
        for case in fixture["cases"]:
            assert abs(model.height_at(case["x"], case["z"]) - case["height"]) <= fixture["tolerance"]

    def test_missing_elevation_remains_valid_flat_legacy(self, real_maps):
        del _map(real_maps)["elevation"]
        validate_maps(real_maps)
        model = TerrainHeight(_map(real_maps))
        assert not model.has_elevation
        assert model.height_at(0.0, 0.0) == 0.0

    @pytest.mark.parametrize("elevation", ["bad", {}, [], 3])
    def test_elevation_root_shape(self, real_maps, elevation):
        _map(real_maps)["elevation"] = elevation
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "field",
        ["cell_size", "max_grade_degrees", "base_height", "rolling", "hills"],
    )
    def test_elevation_requires_core_fields(self, real_maps, field):
        del _map(real_maps)["elevation"][field]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "field,value",
        [
            ("cell_size", 2.0),
            ("cell_size", 32.0),
            ("cell_size", "fine"),
            ("max_grade_degrees", 10.0),
            ("max_grade_degrees", 50.0),
            ("base_height", 50.0),
            ("base_height", float("nan")),
            ("base_height", float("inf")),
            ("rolling", "waves"),
            ("rolling", {}),
        ],
    )
    def test_elevation_core_value_bounds(self, real_maps, field, value):
        _map(real_maps)["elevation"][field] = value
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "key,value",
        [
            ("amplitude", -1.0),
            ("amplitude", 20.0),
            ("scale_x", 0.0),
            ("scale_z", 1.0),
            ("diagonal_scale", 0.0001),
            ("phase_x", 100.0),
            ("phase_z", "phase"),
            ("phase_diag", 99.0),
        ],
    )
    def test_elevation_rolling_validation(self, real_maps, key, value):
        _map(real_maps)["elevation"]["rolling"][key] = value
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize("hills", ["hills", [], ["bad"]])
    def test_elevation_hills_shape(self, real_maps, hills):
        _map(real_maps)["elevation"]["hills"] = hills
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "mutation",
        [
            ("id", ""),
            ("center", [2000.0, 0.0]),
            ("center", [0.0]),
            ("radius", 0.0),
            ("radius", 999.0),
            ("falloff", 0.0),
            ("falloff", "steep"),
            ("height", -1.0),
            ("height", 99.0),
            ("height", 35.0),
        ],
    )
    def test_elevation_hill_values(self, real_maps, mutation):
        hill = _map(real_maps)["elevation"]["hills"][0]
        hill[mutation[0]] = mutation[1]
        if mutation == ("height", 35.0):
            hill["falloff"] = 10.0
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_elevation_duplicate_hill_id_rejected(self, real_maps):
        hills = _map(real_maps)["elevation"]["hills"]
        duplicate = copy.deepcopy(hills[0])
        duplicate["center"] = [200.0, -200.0]
        hills.append(duplicate)
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_elevation_overlapping_hills_slope_rejected(self, real_maps):
        elevation = _map(real_maps)["elevation"]
        elevation["hills"] = [
            {"id": f"stack_{i}", "center": [20.0, 20.0], "radius": 1.0, "falloff": 100.0, "height": 8.0}
            for i in range(4)
        ]
        elevation["max_grade_degrees"] = 20.0
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize("depressions", ["bad", ["bad"]])
    def test_elevation_depressions_shape(self, real_maps, depressions):
        _map(real_maps)["elevation"]["depressions"] = depressions
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "mutation",
        [
            ("id", ""),
            ("center", [2000.0, 0.0]),
            ("radii", [0.0, 10.0]),
            ("radii", [500.0, 10.0]),
            ("depth", -1.0),
            ("depth", 20.0),
            ("falloff", 0.0),
            ("falloff", "wide"),
        ],
    )
    def test_elevation_depression_values(self, real_maps, mutation):
        depression = _map(real_maps)["elevation"]["depressions"][0]
        depression[mutation[0]] = mutation[1]
        if mutation == ("depth", 20.0):
            depression["falloff"] = 50.0
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_elevation_duplicate_depression_and_steep_slope(self, real_maps):
        depressions = _map(real_maps)["elevation"]["depressions"]
        duplicate = copy.deepcopy(depressions[0])
        duplicate["center"] = [300.0, -100.0]
        depressions.append(duplicate)
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        depressions = _map(maps)["elevation"]["depressions"]
        depressions[0]["depth"] = 10.0
        depressions[0]["falloff"] = 5.0
        _map(maps)["elevation"]["max_grade_degrees"] = 20.0
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)

    @pytest.mark.parametrize("pads", ["bad", ["bad"]])
    def test_elevation_pads_shape(self, real_maps, pads):
        _map(real_maps)["elevation"]["pads"] = pads
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    @pytest.mark.parametrize(
        "mutation",
        [
            ("id", ""),
            ("center", [2000.0, 0.0]),
            ("radius", 0.0),
            ("radius", 200.0),
            ("falloff", 0.0),
            ("falloff", 200.0),
        ],
    )
    def test_elevation_pad_values(self, real_maps, mutation):
        pad = _map(real_maps)["elevation"]["pads"][0]
        pad[mutation[0]] = mutation[1]
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_elevation_duplicate_pad_and_pad_radii_validation(self, real_maps):
        pads = _map(real_maps)["elevation"]["pads"]
        duplicate = copy.deepcopy(pads[0])
        duplicate["center"] = [100.0, 100.0]
        pads.append(duplicate)
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(maps)["elevation"]["pad_radii"] = "large"
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(maps)["elevation"]["pad_radii"]["spawn"] = 0.0
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(maps)["elevation"]["pad_falloff_factor"] = 5.0
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)

    def test_elevation_water_carve_validation(self, real_maps):
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(maps)["elevation"]["water_carve"] = "deep"
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)
        for key, value in [
            ("pond_depth", 20.0),
            ("pond_bank", 0.0),
            ("creek_depth", 20.0),
            ("creek_core_width", 0.0),
            ("creek_falloff", 0.0),
        ]:
            maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
            _map(maps)["elevation"]["water_carve"][key] = value
            with pytest.raises(ValidationFailedError):
                validate_maps(maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(maps)["elevation"]["water_carve"]["pond_depth"] = 5.0
        _map(maps)["elevation"]["water_carve"]["pond_bank"] = 1.0
        _map(maps)["elevation"]["max_grade_degrees"] = 20.0
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)
        maps = copy.deepcopy(load_json("legacy_ww2_maps.json", REAL_DIR))
        _map(maps)["elevation"]["water_carve"]["creek_depth"] = 4.0
        _map(maps)["elevation"]["water_carve"]["creek_falloff"] = 2.0
        _map(maps)["elevation"]["max_grade_degrees"] = 20.0
        with pytest.raises(ValidationFailedError):
            validate_maps(maps)

    def test_elevation_flat_relief_rejected(self, real_maps):
        elevation = _map(real_maps)["elevation"]
        elevation["base_height"] = 0.0
        elevation["rolling"]["amplitude"] = 0.0
        elevation["hills"] = [{"id": "tiny", "center": [0.0, 0.0], "radius": 10.0, "falloff": 20.0, "height": 0.1}]
        elevation["depressions"] = []
        elevation["water_carve"] = {"pond_depth": 0.0, "pond_bank": 8.0, "creek_depth": 0.0, "creek_core_width": 2.6, "creek_falloff": 13.0}
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_elevation_requires_site_anchors(self, real_maps):
        _map(real_maps)["sites"] = {}
        with pytest.raises(ValidationFailedError):
            validate_maps(real_maps)

    def test_validate_elevation_direct_helpers_cover_optional_defaults(self, real_maps):
        game_map = _map(real_maps)
        elevation = game_map["elevation"]
        del elevation["depressions"]
        del elevation["pads"]
        del elevation["pad_radii"]
        del elevation["pad_falloff_factor"]
        del elevation["water_carve"]
        validate_elevation(game_map, "Map")

    def test_terrain_height_matches_sampled_mesh_grid_and_protects_water(self, real_maps):
        game_map = _map(real_maps)
        model = TerrainHeight(game_map)
        assert model._mesh_steps == 128
        half = model.half_extent
        cell = model.cell_size
        steps = model._mesh_steps
        row = steps + 1
        for x, z in [(-559.7, 521.3), (402.4, 628.1), (0.2, -0.3), (777.7, 311.2), (-1018.5, 1019.1)]:
            fx = (x + half) / cell
            fz = (z + half) / cell
            ix = min(steps - 1, max(0, int(fx)))
            iz = min(steps - 1, max(0, int(fz)))
            u = fx - ix
            v = fz - iz
            i0 = iz * row + ix
            h00 = model._mesh_grid[i0]
            h10 = model._mesh_grid[i0 + 1]
            h01 = model._mesh_grid[i0 + row]
            h11 = model._mesh_grid[i0 + row + 1]
            if u + v <= 1.0:
                expected = h00 + u * (h10 - h00) + v * (h01 - h00)
            else:
                expected = h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)
            assert model.height_at(x, z) == pytest.approx(expected, abs=1.0e-9)
        # Outside the sampled playable grid the analytic height remains available.
        assert model.height_at(half + 12.0, 0.0) == pytest.approx(model._analytic_height(half + 12.0, 0.0), abs=1.0e-9)
        # Pond carving is protected from overlapping site pads: the interior basin
        # stays under water level instead of being raised by the nearby farm pad.
        pond = game_map["water"]["pond"]
        cx, cz = pond["center"]
        rx, rz = pond["radii"]
        water = model.pond_water_level()
        for frac in (0.5, 0.7, 0.82):
            for step in range(12):
                angle = step * math.pi / 6.0
                x = cx + math.cos(angle) * rx * frac
                z = cz + math.sin(angle) * rz * frac
                assert model.height_at(x, z) < water - 0.2
        assert model.height_at(460.0, 600.0) < 4.0
        pond_map = copy.deepcopy(game_map)
        pond_map["water"] = {"creek": pond_map["water"]["creek"]}
        creek_model = TerrainHeight(pond_map)
        assert creek_model.has_elevation
        creek_x, creek_z = pond_map["water"]["creek"][0]
        assert creek_model._water_protect_weight(creek_x, creek_z) > 0.0
        no_water = copy.deepcopy(game_map)
        no_water["water"] = {}
        dry_model = TerrainHeight(no_water)
        assert dry_model.pond_water_level() == 0.0
        assert dry_model._water_protect_weight(0.0, 0.0) == 0.0
        assert dry_model.height_at(0.0, 0.0) == pytest.approx(model.height_at(0.0, 0.0), abs=1.0e-9)
