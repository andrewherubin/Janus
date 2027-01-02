"""Integration tests - additive WW1 content loaders and strict validation."""

from __future__ import annotations

import copy
import json
from pathlib import Path

import pytest
from content.ww1_validation import (
    WW1ContentError,
    WW1MissingFileError,
    WW1ValidationError,
    load_all_ww1_content,
    load_ww1_identity,
    load_ww1_missions,
    load_ww1_roles,
    load_ww1_sector,
    validate_ww1_active_orders,
    validate_ww1_identity,
    validate_ww1_missions,
    validate_ww1_roles,
    validate_ww1_sector,
)

ROOT = Path(__file__).resolve().parents[4]
SECTOR_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "sector_ancre_juniper.json"
ROLES_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "roles_ww1.json"
MISSIONS_PATH = ROOT / "game" / "data" / "eras" / "ww1" / "missions_ww1.json"
BASE_SECTOR = json.loads(SECTOR_PATH.read_text(encoding="utf-8"))
BASE_ROLES = json.loads(ROLES_PATH.read_text(encoding="utf-8"))
BASE_MISSIONS = json.loads(MISSIONS_PATH.read_text(encoding="utf-8"))
NODE_INDEX = {node["id"]: index for index, node in enumerate(BASE_SECTOR["trench_nodes"])}
WIRE_INDEX = {wire["id"]: index for index, wire in enumerate(BASE_SECTOR["wire_belts"])}
DUGOUT_INDEX = {dugout["id"]: index for index, dugout in enumerate(BASE_SECTOR["dugouts"])}
LANE_INDEX = {lane["id"]: index for index, lane in enumerate(BASE_SECTOR["spawn_lanes"])}
CRATER_INDEX = {
    lane["id"]: index for index, lane in enumerate(BASE_SECTOR["crater_lanes"])
}
LANDMARK_INDEX = {
    landmark["id"]: index for index, landmark in enumerate(BASE_SECTOR["landmarks"])
}
MISSION_BASE = BASE_MISSIONS["missions"]


def _sector():
    return copy.deepcopy(BASE_SECTOR)


def _roles():
    return copy.deepcopy(BASE_ROLES)


def _missions():
    return copy.deepcopy(BASE_MISSIONS)


def _set_path(data, path, value):
    target = data
    for key in path[:-1]:
        target = target[key]
    target[path[-1]] = value


def _del_path(data, path):
    target = data
    for key in path[:-1]:
        target = target[key]
    del target[path[-1]]


def _sector_with(path, value):
    data = _sector()
    _set_path(data, path, value)
    return data


def _sector_without(path):
    data = _sector()
    _del_path(data, path)
    return data


def _roles_with(path, value):
    data = _roles()
    _set_path(data, path, value)
    return data


def _missions_with(path, value, mission_id="ww1_over_the_top"):
    data = _missions()
    path = ("missions", mission_id, *path)
    _set_path(data, path, value)
    return data


def _missions_without(path, mission_id="ww1_over_the_top"):
    data = _missions()
    path = ("missions", mission_id, *path)
    _del_path(data, path)
    return data


class TestLoaders:
    def test_real_content_loads_and_validates(self):
        sector = load_ww1_sector()
        roles = load_ww1_roles()
        missions = load_ww1_missions(sector=sector, roles=roles)
        assert sector["id"] == "juniper_pocket"
        assert len(sector["trench_nodes"]) == 18
        assert len(sector["wire_belts"]) == 4
        assert len(sector["dugouts"]) == 2
        assert len(roles["roles"]) == 4
        assert len(roles["weapon_actions"]) == 10
        assert set(missions["missions"]) == {"ww1_over_the_top", "ww1_stand_to"}
        for mission in missions["missions"].values():
            assert mission["side_selectable"] is True
            assert set(mission["player_sides"]) == {"british_commonwealth", "german_empire"}
        combined = load_all_ww1_content()
        assert set(combined) == {"sector", "roles", "missions", "identity"}
        assert combined["sector"]["id"] == "juniper_pocket"
        identity = combined["identity"]
        assert identity["origin_eras"] == ["ww1"]
        assert "scottish_highlander" in identity["origins"]
        assert "british_commonwealth" not in identity["origins"]
        assert "feldgrau" in identity["uniform_palettes"]
        assert "khaki" in identity["uniform_palettes"]
        assert "stahlhelm" in identity["helmet_variants"]
        assert "brodie" in identity["helmet_variants"]
        roles_map = roles["roles"]
        assert {role: roles_map[role]["class_type"] for role in roles_map} == {
            "rifleman": "vanguard",
            "bomber": "specialist",
            "sniper": "marksman",
            "signaller": "support",
        }
        assert roles_map["rifleman"]["kit_by_side"] == {
            "british_commonwealth": ["mills_no5", "pattern_1907_bayonet"],
            "german_empire": ["stielhandgranate_m1917", "trench_club"],
        }
        assert roles_map["signaller"]["kit_by_side"]["german_empire"][0] == "luger_p08"
        assert "smle_no1_mk3" in roles_map["rifleman"]["weapons"]
        assert "gewehr_98" in roles_map["rifleman"]["weapons"]
        assert "lewis_gun" in roles["weapon_roster"]
        assert "mg08_15" in roles["weapon_roster"]
        assert roles["class_sides_primary"]["support"] == {
            "british_commonwealth": "webley_mk6",
            "german_empire": "luger_p08",
        }
        from content.loaders import load_all_content
        active = load_all_content()
        validate_ww1_active_orders(active["missions"], missions, sector, roles)

    def test_missing_file_and_invalid_json(self, tmp_path):
        with pytest.raises(WW1MissingFileError):
            load_ww1_sector(tmp_path)
        with pytest.raises(WW1MissingFileError):
            load_ww1_roles(tmp_path)
        with pytest.raises(WW1MissingFileError):
            load_ww1_missions(tmp_path)
        with pytest.raises(WW1MissingFileError):
            load_ww1_identity(tmp_path)
        (tmp_path / "sector_ancre_juniper.json").write_text("{not json", encoding="utf-8")
        with pytest.raises(WW1ContentError):
            load_ww1_sector(tmp_path)

    def test_validation_without_sector_context(self):
        validate_ww1_missions(_missions())
        validate_ww1_missions(_missions(), sector=_sector(), roles=None)
        validate_ww1_missions(_missions(), sector=None, roles=_roles())



class TestIdentityValidation:
    def test_real_identity_loads(self):
        data = load_ww1_identity()
        validate_ww1_identity(data)
        assert data["schema"] == "janus-identity-v1"
        assert len(data["origins"]) >= 10
        assert len(data["first_names"]) >= 20
        assert len(data["last_names"]) >= 20
        assert len(data["callsigns"]) >= 20

    @pytest.mark.parametrize(
        "path,value",
        [
            (("schema",), "wrong"),
            (("era",), "ww2"),
            (("origin_eras",), []),
            (("origin_eras",), ["ww1", "ww1"]),
            (("origin_era_labels",), []),
            (("first_names",), []),
            (("first_names",), ["Ada", "Ada"]),
            (("last_names",), [""]),
            (("callsigns",), "not-list"),
            (("origins",), {}),
            (("origins", "scottish_highlander"), "bad"),
            (("origins", "scottish_highlander", "label"), ""),
            (("origins", "scottish_highlander", "background"), ""),
            (("skin_tones",), ["fair"]),
            (("skin_tone_colors",), {}),
            (("skin_tone_colors", "fair"), [2.0, 0.0, 0.0]),
            (("uniform_palettes",), []),
            (("uniform_palette_colors",), {}),
            (("helmet_variants",), ["brodie"]),
            (("helmet_labels",), {}),
            (("helmet_labels", "brodie"), ""),
            (("class_gear_variants",), {}),
            (("class_gear_variants", "support"), ["only_one"]),
            (("class_gear_variants", "support"), ["missing_gear"]),
            (("gear_labels",), {}),
            (("class_model_variants",), {}),
            (("class_model_variants", "support"), ""),
            (("class_role_titles",), {}),
            (("class_role_titles", "support"), ""),
            (("class_accents",), {}),
            (("class_accents", "support"), [2.0, 0.0, 0.0]),
        ],
    )
    def test_identity_rejections(self, path, value):
        import copy
        data = copy.deepcopy(load_ww1_identity())
        target = data
        for key in path[:-1]:
            target = target[key]
        target[path[-1]] = value
        with pytest.raises(WW1ValidationError):
            validate_ww1_identity(data)

    @pytest.mark.parametrize("bad", [[], "identity", None])
    def test_identity_non_object_rejected(self, bad):
        with pytest.raises(WW1ValidationError):
            validate_ww1_identity(bad)


class TestActiveOrderValidation:
    def _active(self):
        from content.loaders import load_all_content
        data = load_all_content()
        return data["missions"], data["eras"], data["weapons"], data["enemies"], data["maps"]

    def test_real_active_orders_bind_to_ww1_sector(self):
        orders, _, _, _, _ = self._active()
        ww1 = load_all_ww1_content()
        validate_ww1_active_orders(orders, ww1["missions"], ww1["sector"], ww1["roles"])
        for mission_id, order in orders.items():
            assert order["side_selectable"] is True
            assert set(order["player_sides"]) == {"british_commonwealth", "german_empire"}
            assert order["sector_id"] == "juniper_pocket"
            assert order["map_id"] == "ancre_trois_tilleuls"
            assert order["site_id"] == "juniper_pocket"
            assert order["ww1_mission_id"] == mission_id
            assert order["objective_template"][-1] == "extract"
            assert len(order["objective_descriptions"]) == len(order["objective_template"])
            assert order["optional_objective_indices"]

    @pytest.mark.parametrize(
        "mutator",
        [
            lambda o, w: o["ww1_over_the_top"].__setitem__("era", "wwii"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("sector_id", "other"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("map_id", "other"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("site_id", "other"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("kind", "defense"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("ww1_mission_id", "other"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("side_selectable", False),
            lambda o, w: o["ww1_over_the_top"].__setitem__("player_sides", ["british_commonwealth"]),
            lambda o, w: o["ww1_over_the_top"].__setitem__("anchor_side", "german_empire"),
            lambda o, w: o["ww1_over_the_top"].__setitem__("objective_template", ["clear", "extract"]),
            lambda o, w: o["ww1_over_the_top"].__setitem__("objective_descriptions", ["one"]),
            lambda o, w: o["ww1_over_the_top"].__setitem__("optional_objective_indices", [6]),
            lambda o, w: o["ww1_over_the_top"].__setitem__("optional_objective_indices", ["bad"]),
            lambda o, w: o["ww1_over_the_top"].__setitem__("enemy_ids_by_player_side", {}),
            lambda o, w: o["ww1_over_the_top"].__setitem__("enemy_ids", ["german_rifleman"]),
            lambda o, w: o.pop("ww1_stand_to"),
        ],
    )
    def test_active_order_binding_rejections(self, mutator):
        import copy
        orders, _, _, _, _ = self._active()
        bad = copy.deepcopy(orders)
        ww1 = load_all_ww1_content()
        mutator(bad, ww1)
        with pytest.raises(WW1ValidationError):
            validate_ww1_active_orders(bad, ww1["missions"], ww1["sector"], ww1["roles"])


class TestSectorValidation:
    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("schema",), "wrong"),
            (("id",), "other"),
            (("map_id",), "other"),
            (("label",), ""),
            (("era",), "ww2"),
            (("anchor_side",), "german_empire"),
            (("sides",), ["british_commonwealth"]),
            (("sides",), ["british_commonwealth", "british_commonwealth"]),
            (("sides",), "both"),
            (("sector_size_m",), 1025),
            (("frontage_m",), 0),
            (("depth_m",), -1),
            (("nominal_pocket_m",), 512),
            (("frontage_m",), 2000),
            (("frontage_m",), 200),
            (("trench_nodes",), []),
            (("trench_nodes",), "nodes"),
            (("wire_belts",), []),
            (("dugouts",), []),
            (("spawn_lanes",), []),
            (("crater_lanes",), []),
            (("landmarks",), []),
            (("trench_links",), "links"),
        ],
    )
    def test_sector_top_level_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_non_object_rejected(self):
        for bad in ([], "sector", None):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(bad)

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("trench_nodes", 0), "not-object"),
            (("trench_nodes", NODE_INDEX["british_front_line"], "id"), ""),
            (("trench_nodes", NODE_INDEX["british_front_line"], "id"), "british_rear_staging"),
            (("trench_nodes", NODE_INDEX["british_front_line"], "role"), ""),
            (("trench_nodes", NODE_INDEX["british_front_line"], "side"), "french"),
            (("trench_nodes", NODE_INDEX["british_front_line"], "kind"), "castle"),
            (("trench_nodes", NODE_INDEX["british_front_line"], "pos"), [0]),
            (("trench_nodes", NODE_INDEX["british_front_line"], "pos"), ["x", 0]),
            (("trench_nodes", NODE_INDEX["british_front_line"], "pos"), [999, 0]),
            (("trench_nodes", NODE_INDEX["british_front_line"], "yaw"), "north"),
            (("trench_nodes", NODE_INDEX["british_front_line"], "radius_m"), 0),
            (("trench_nodes", NODE_INDEX["british_front_line"], "radius_m"), 21),
            (("trench_nodes", NODE_INDEX["british_front_line"], "defenders"), True),
            (("trench_nodes", NODE_INDEX["british_front_line"], "defenders"), -1),
            (("trench_nodes", NODE_INDEX["british_front_line"], "defenders"), 41),
            (("trench_nodes", NODE_INDEX["british_front_line"], "clear_seconds"), -1),
            (("trench_nodes", NODE_INDEX["british_front_line"], "clear_seconds"), 241),
            (("trench_nodes", NODE_INDEX["british_front_line"], "capture_seconds"), -1),
            (("trench_nodes", NODE_INDEX["british_front_line"], "capture_seconds"), 121),
            (("trench_nodes", NODE_INDEX["british_front_line"], "clear_seconds"), "long"),
        ],
    )
    def test_sector_node_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_node_missing_fields(self):
        for field in ("id", "role", "side", "kind", "pos", "yaw", "radius_m", "defenders",
                      "clear_seconds", "capture_seconds"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(
                    _sector_without(("trench_nodes", NODE_INDEX["british_front_line"], field))
                )
        for field in ("trench_nodes", "wire_belts", "dugouts", "spawn_lanes", "crater_lanes",
                      "landmarks", "trench_links"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(_sector_without((field,)))

    def test_sector_role_and_wire_completeness_gaps(self):
        sector = _sector()
        sector["trench_nodes"] = [
            node for node in sector["trench_nodes"] if node["role"] != "front_traverse"
            or node["side"] != "german_empire"
        ]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(sector)
        sector = _sector()
        for wire in sector["wire_belts"]:
            wire["gap_kind"] = "intact"
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(sector)
        sector = _sector()
        for dugout in sector["dugouts"]:
            if dugout["side"] == "german_empire":
                dugout["node_role"] = "front_bay_1"
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(sector)

    def test_sector_duplicate_ids_and_roles(self):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_line"], "id"), "british_front_line")
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_line"], "role"), "rear_staging")
            )

    def test_sector_required_roles_and_symmetry(self):
        sector = _sector()
        del sector["trench_nodes"][NODE_INDEX["british_front_line"]]
        del sector["trench_nodes"][NODE_INDEX["german_front_line"] - 1]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(sector)
        data = _sector()
        data["trench_nodes"] = [
            node for node in data["trench_nodes"] if node["id"] != "german_front_line"
        ]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_line"], "kind"), "fire_bay")
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_bay_1"], "defenders"), 2)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_bay_1"], "clear_seconds"), 31)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_bay_1"], "capture_seconds"), 1)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_bay_1"], "radius_m"), 6)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_bay_1"], "pos"), [28, -90])
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("trench_nodes", NODE_INDEX["german_front_bay_1"], "yaw"), 180)
            )

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("trench_links", 0), ["only_one"]),
            (("trench_links", 0), [1, 2]),
            (("trench_links", 0), ["british_front_line", "british_front_line"]),
            (("trench_links", 0), ["british_front_line", "missing"]),
            (("trench_links", 0), ["british_front_line", "german_front_line"]),
            (("trench_links", 1), ["british_support_trench", "british_rear_staging"]),
        ],
    )
    def test_sector_link_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_disconnected_graph_rejected(self):
        sector = _sector()
        sector["trench_links"] = [
            link for link in sector["trench_links"] if link[1] != "british_listening_post"
        ]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(sector)

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("wire_belts", 0), "not-object"),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "id"), ""),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "id"), "german_wire_north"),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "role"), ""),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "side"), "french"),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "gap_kind"), "mined"),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "cut_seconds"), 0),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "cut_seconds"), 61),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "depth_m"), 0),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "depth_m"), 26),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "polyline"), [[0, 0]]),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "polyline"), [[0, 0], [999, 0]]),
            (("wire_belts", WIRE_INDEX["british_wire_north"], "polyline"), "not-list"),
        ],
    )
    def test_sector_wire_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_wire_missing_fields_and_duplicates(self):
        for field in ("id", "role", "side", "gap_kind", "cut_seconds", "depth_m", "polyline"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(
                    _sector_without(("wire_belts", WIRE_INDEX["british_wire_north"], field))
                )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("wire_belts", WIRE_INDEX["german_wire_north"], "role"), "wire_south")
            )
        data = _sector()
        data["wire_belts"] = [w for w in data["wire_belts"] if w["id"] != "german_wire_north"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("wire_belts", WIRE_INDEX["german_wire_north"], "gap_kind"), "intact")
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("wire_belts", WIRE_INDEX["german_wire_north"], "cut_seconds"), 10)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("wire_belts", WIRE_INDEX["german_wire_north"], "depth_m"), 9)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("wire_belts", WIRE_INDEX["german_wire_north"], "polyline"), [[-30, 60], [-95, 60]])
            )
        data = _sector()
        data["wire_belts"] = [w for w in data["wire_belts"] if w["id"] != "german_wire_south"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("dugouts", 0), "not-object"),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "id"), ""),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "id"), "german_front_dugout"),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "role"), ""),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "side"), "french"),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "node_role"), "missing_role"),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "entry_pos"), [999, 0]),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "plant_seconds"), 0),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "plant_seconds"), 16),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "fuse_seconds"), 0),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "fuse_seconds"), 21),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "occupants"), -1),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "occupants"), 21),
            (("dugouts", DUGOUT_INDEX["british_front_dugout"], "occupants"), True),
        ],
    )
    def test_sector_dugout_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_dugout_missing_fields_and_symmetry(self):
        for field in ("id", "role", "side", "node_role", "entry_pos", "plant_seconds",
                      "fuse_seconds", "occupants"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(
                    _sector_without(("dugouts", DUGOUT_INDEX["british_front_dugout"], field))
                )
        data = _sector()
        duplicate = copy.deepcopy(data["dugouts"][0])
        duplicate["id"] = "british_front_dugout_duplicate"
        data["dugouts"].append(duplicate)
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)
        data = _sector()
        data["dugouts"] = [d for d in data["dugouts"] if d["id"] != "german_front_dugout"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("dugouts", DUGOUT_INDEX["german_front_dugout"], "node_role"), "missing")
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("dugouts", DUGOUT_INDEX["german_front_dugout"], "plant_seconds"), 4)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("dugouts", DUGOUT_INDEX["german_front_dugout"], "fuse_seconds"), 4)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("dugouts", DUGOUT_INDEX["german_front_dugout"], "occupants"), 3)
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("dugouts", DUGOUT_INDEX["german_front_dugout"], "entry_pos"), [-44, 82])
            )

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("spawn_lanes", 0), "not-object"),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "id"), ""),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "id"), "german_sap_head"),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "role"), ""),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "side"), "french"),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "kind"), "tunnel"),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "pos"), [999, 0]),
            (("spawn_lanes", LANE_INDEX["british_sap_head"], "yaw"), "south"),
        ],
    )
    def test_sector_lane_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_lane_missing_fields_and_symmetry(self):
        for field in ("id", "role", "side", "kind", "pos", "yaw"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(
                    _sector_without(("spawn_lanes", LANE_INDEX["british_sap_head"], field))
                )
        data = _sector()
        duplicate = copy.deepcopy(data["spawn_lanes"][0])
        duplicate["id"] = "british_lane_duplicate"
        data["spawn_lanes"].append(duplicate)
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)
        data = _sector()
        data["spawn_lanes"] = [l for l in data["spawn_lanes"] if l["id"] != "german_sap_head"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(data)
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("spawn_lanes", LANE_INDEX["german_sap_head"], "kind"), "crater_route")
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("spawn_lanes", LANE_INDEX["german_sap_head"], "pos"), [-15, 55])
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(
                _sector_with(("spawn_lanes", LANE_INDEX["german_sap_head"], "yaw"), 180)
            )

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("crater_lanes", 0), "not-object"),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "id"), ""),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "id"), "crater_lane_south"),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "from"), [0]),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "from"), [999, 0]),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "to"), [40, 50]),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "crater_count"), 0),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "crater_count"), 201),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "crater_count"), True),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "flare_exposure"), -0.1),
            (("crater_lanes", CRATER_INDEX["crater_lane_north"], "flare_exposure"), 1.1),
        ],
    )
    def test_sector_crater_lane_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_crater_lane_missing_fields(self):
        for field in ("id", "from", "to", "crater_count", "flare_exposure"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(
                    _sector_without(("crater_lanes", CRATER_INDEX["crater_lane_north"], field))
                )

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("landmarks", 0), "not-object"),
            (("landmarks", LANDMARK_INDEX["sunken_road_ancre"], "id"), ""),
            (("landmarks", LANDMARK_INDEX["sunken_road_ancre"], "id"), "ruined_mill_ancre"),
            (("landmarks", LANDMARK_INDEX["sunken_road_ancre"], "kind"), "castle"),
            (("landmarks", LANDMARK_INDEX["sunken_road_ancre"], "pos"), [999, 0]),
        ],
    )
    def test_sector_landmark_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_sector(_sector_with(path, value))

    def test_sector_landmark_missing_fields(self):
        for field in ("id", "kind", "pos"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_sector(
                    _sector_without(("landmarks", LANDMARK_INDEX["sunken_road_ancre"], field))
                )


class TestRolesValidation:
    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("schema",), "wrong"),
            (("era",), "ww2"),
            (("factions",), ["british_commonwealth"]),
            (("factions",), ["british_commonwealth", "british_commonwealth"]),
            (("factions",), "both"),
            (("weapon_roster",), []),
            (("weapon_roster",), list(BASE_ROLES["weapon_roster"]) + ["duplicate"]),
            (("weapon_roster",), BASE_ROLES["weapon_roster"][:5]),
            (("roles",), []),
            (("roles", "extra_role"), {}),
            (("roles", "rifleman"), "not-object"),
            (("roles", "rifleman", "label"), ""),
            (("roles", "rifleman", "capacity"), 0),
            (("roles", "rifleman", "capacity"), 9),
            (("roles", "rifleman", "capacity"), True),
            (("roles", "rifleman", "primary_by_side"), []),
            (("roles", "rifleman", "primary_by_side"), {"british_commonwealth": "smle_no1_mk3"}),
            (("roles", "rifleman", "primary_by_side", "british_commonwealth"), "musket"),
            (("roles", "rifleman", "weapons"), []),
            (("roles", "rifleman", "weapons"), ["smle_no1_mk3", "smle_no1_mk3"]),
            (("roles", "rifleman", "weapons"), ["musket"]),
            (("roles", "rifleman", "weapons"), ["mills_no5"]),
            (("roles", "rifleman", "kit"), []),
            (("roles", "rifleman", "kit"), ["mills_no5", "mills_no5"]),
            (("roles", "rifleman", "kit"), ["death_ray"]),
            (("roles", "rifleman", "revive"), "yes"),
            (("roles", "rifleman", "revive"), True),
            (("roles", "signaller", "revive"), False),
            (("roles", "rifleman", "wire_cut_multiplier"), 0),
            (("roles", "rifleman", "wire_cut_multiplier"), 4),
            (("roles", "rifleman", "wire_cut_multiplier"), "fast"),
            (("roles", "rifleman", "solo_action_multiplier"), 0.5),
            (("roles", "rifleman", "solo_action_multiplier"), 4),
            (("roles", "rifleman", "class_type"), "support"),
            (("roles", "rifleman", "class_type"), ""),
            (("roles", "rifleman", "class_type"), 3),
            (("roles", "rifleman", "capacity"), 3),
        ],
    )
    def test_roles_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(_roles_with(path, value))

    def test_roles_missing_fields_and_documents(self):
        for bad in ([], "roles", None):
            with pytest.raises(WW1ValidationError):
                validate_ww1_roles(bad)
        for key in ("schema", "era", "factions", "weapon_roster", "roles", "weapon_actions"):
            data = _roles()
            del data[key]
            with pytest.raises(WW1ValidationError):
                validate_ww1_roles(data)
        data = _roles()
        del data["roles"]["rifleman"]["capacity"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(data)
        data = _roles()
        del data["weapon_actions"]["smle_no1_mk3"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(data)

    @pytest.mark.parametrize(
        ("weapon_id", "field", "value"),
        [
            ("smle_no1_mk3", "weapon_class", "laser"),
            ("smle_no1_mk3", "capacity", 0),
            ("smle_no1_mk3", "capacity", -1),
            ("smle_no1_mk3", "capacity", True),
            ("smle_no1_mk3", "reserve_ammo", -1),
            ("smle_no1_mk3", "reserve_ammo", False),
            ("smle_no1_mk3", "reload_kind", "magic"),
            ("smle_no1_mk3", "reload_kind", "none"),
            ("smle_no1_mk3", "reload_duration", 1.0),
            ("smle_no1_mk3", "reload_duration", "slow"),
            ("smle_no1_mk3", "ads_raise", 0.2),
            ("smle_no1_mk3", "ads_lower", 0.5),
            ("smle_no1_mk3", "sprint_enter", 0.0),
            ("smle_no1_mk3", "sprint_enter", 0.3),
            ("smle_no1_mk3", "sprint_out_to_fire", 0.0),
            ("smle_no1_mk3", "sprint_out_to_fire", 0.5),
            ("smle_no1_mk3", "fire_interval", 0.0),
            ("smle_no1_mk3", "bolt_cycle", None),
            ("smle_no1_mk3", "bolt_cycle", 0.5),
            ("smle_no1_mk3", "melee_kind", "spike"),
            ("smle_no1_mk3", "melee_duration", 0.0),
            ("smle_no1_mk3", "throw_duration", 0.0),
            ("smle_no1_mk3", "fuse_seconds", 0.0),
            ("smle_no1_mk3", "ads_raise", "wide"),
            ("webley_mk6", "bolt_cycle", 0.7),
            ("webley_mk6", "reload_kind", "detachable_mag"),
            ("mills_no5", "capacity", 1),
            ("mills_no5", "reserve_ammo", 1),
            ("mills_no5", "reload_kind", "clip"),
            ("mills_no5", "reload_duration", 0.1),
            ("mills_no5", "bolt_cycle", 0.7),
            ("mills_no5", "fire_interval", 0.1),
            ("mills_no5", "reload_kind", "bogus"),
        ],
    )
    def test_weapon_action_rejections(self, weapon_id, field, value):
        data = _roles()
        data["weapon_actions"][weapon_id][field] = value
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(data)

    def test_weapon_action_missing_and_extra_fields(self):
        data = _roles()
        del data["weapon_actions"]["smle_no1_mk3"]["ads_raise"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(data)
        data = _roles()
        data["weapon_actions"]["smle_no1_mk3"] = "not-object"
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(data)
        data = _roles()
        data["weapon_actions"]["smle_no1_mk3"]["bolt_cycle"] = None
        with pytest.raises(WW1ValidationError):
            validate_ww1_roles(data)


class TestMissionValidation:
    def test_mission_document_rejections(self):
        for bad in ([], "missions", None):
            with pytest.raises(WW1ValidationError):
                validate_ww1_missions(bad, sector=_sector())
        for key, value in (
            ("schema", "wrong"),
            ("era", "ww2"),
            ("missions", []),
        ):
            data = _missions()
            data[key] = value
            with pytest.raises(WW1ValidationError):
                validate_ww1_missions(data, sector=_sector())
        data = _missions()
        del data["missions"]["ww1_stand_to"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("id",), "other"),
            (("name",), ""),
            (("kind",), "raid"),
            (("sector_id",), "other"),
            (("side_selectable",), False),
            (("side_selectable",), "yes"),
            (("player_sides",), ["british_commonwealth"]),
            (("player_sides",), ["british_commonwealth", "british_commonwealth"]),
            (("player_sides",), "both"),
            (("anchor_side",), "french"),
            (("anchor_side",), "german_empire"),
            (("time_of_day",), "noon"),
            (("weather",), "snow"),
            (("time_limit_seconds",), 0),
            (("time_limit_seconds",), 1201),
            (("time_limit_seconds",), "long"),
            (("spawn_role",), ""),
            (("relief_anchor",), []),
            (("relief_anchor", "role"), ""),
            (("relief_anchor", "side_selector"), "nobody"),
        ],
    )
    def test_mission_field_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(path, value), sector=_sector(), roles=_roles()
            )

    def test_mission_missing_fields(self):
        for field in (
            "id",
            "name",
            "kind",
            "sector_id",
            "side_selectable",
            "player_sides",
            "anchor_side",
            "time_of_day",
            "weather",
            "time_limit_seconds",
            "spawn_role",
            "relief_anchor",
            "objectives",
            "phase_plan",
        ):
            with pytest.raises(WW1ValidationError):
                validate_ww1_missions(
                    _missions_without((field,)), sector=_sector()
                )
        data = _missions_without(("barrage",))
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
    def test_mission_not_object_and_spawn_missing(self):
        data = _missions()
        data["missions"]["ww1_over_the_top"] = "not-object"
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(("spawn_role",), "missing_role"), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(("relief_anchor", "role"), "missing_role"), sector=_sector()
            )

    @pytest.mark.parametrize(
        ("mission_id", "path", "value"),
        [
            ("ww1_over_the_top", ("objectives",), []),
            ("ww1_over_the_top", ("objectives",), "objectives"),
            ("ww1_over_the_top", ("objectives", 0), "not-object"),
            ("ww1_over_the_top", ("objectives", 0, "kind"), "raid"),
            ("ww1_over_the_top", ("objectives", 0, "role"), ""),
            ("ww1_over_the_top", ("objectives", 0, "side_selector"), "nobody"),
            ("ww1_over_the_top", ("objectives", 0, "side_selector"), "own"),
            ("ww1_over_the_top", ("objectives", 0, "kind"), "hold_node"),
            ("ww1_over_the_top", ("objectives", 0, "role"), "missing_role"),
            ("ww1_over_the_top", ("objectives", 0, "role"), "front_dugout"),
            ("ww1_stand_to", ("objectives", 0, "side_selector"), "enemy"),
            ("ww1_stand_to", ("objectives", 0, "kind"), "clear_node"),
            ("ww1_stand_to", ("objectives", 0, "role"), "missing_role"),
            ("ww1_over_the_top", ("objectives", 4, "kind"), "clear_node"),
        ],
    )
    def test_mission_objective_rejections(self, mission_id, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(path, value, mission_id=mission_id), sector=_sector()
            )

    def test_mission_objective_coverage_and_duplicates(self):
        data = _missions()
        objectives = data["missions"]["ww1_over_the_top"]["objectives"]
        objectives[:] = [o for o in objectives if o["kind"] != "bomb_dugout"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        data = _missions()
        objectives = data["missions"]["ww1_over_the_top"]["objectives"]
        objectives[:] = [o for o in objectives if o["kind"] != "capture_strongpoint"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        data = _missions()
        objectives = data["missions"]["ww1_stand_to"]["objectives"]
        objectives[0]["role"] = "front_traverse"
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        data = _missions()
        objectives = data["missions"]["ww1_over_the_top"]["objectives"]
        objectives.append(dict(objectives[0]))
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        data = _missions()
        sector = _sector()
        for node in sector["trench_nodes"]:
            if node["role"] == "front_bay_1":
                node["clear_seconds"] = 0
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=sector)
        sector = _sector()
        for node in sector["trench_nodes"]:
            if node["role"] == "front_strongpoint":
                node["capture_seconds"] = 0
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)
        sector = _sector()
        for dugout in sector["dugouts"]:
            dugout["node_role"] = "missing_role"
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)
        sector = _sector()
        sector["dugouts"] = [d for d in sector["dugouts"] if d["id"] != "german_front_dugout"]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)

    @pytest.mark.parametrize(
        ("mission_id", "path", "value"),
        [
            ("ww1_over_the_top", ("phase_plan",), []),
            ("ww1_over_the_top", ("phase_plan",), "phases"),
            ("ww1_over_the_top", ("phase_plan", 0), "not-object"),
            ("ww1_over_the_top", ("phase_plan", 0, "phase"), "siesta"),
            ("ww1_over_the_top", ("phase_plan", 0, "duration_seconds"), 0),
            ("ww1_over_the_top", ("phase_plan", 0, "duration_seconds"), "long"),
            ("ww1_over_the_top", ("phase_plan", 0, "trigger"), "barrage_lift"),
            ("ww1_over_the_top", ("phase_plan", 0, "waves"), []),
            ("ww1_over_the_top", ("phase_plan", 1, "trigger"), "objectives_complete"),
            ("ww1_over_the_top", ("phase_plan", 1, "duration_seconds"), 10),
            ("ww1_over_the_top", ("phase_plan", 2, "trigger"), "barrage_lift"),
            ("ww1_over_the_top", ("phase_plan", 2, "duration_seconds"), 10),
            ("ww1_over_the_top", ("phase_plan", 2, "max_seconds"), 0),
            ("ww1_over_the_top", ("phase_plan", 3, "duration_seconds"), 0),
            ("ww1_over_the_top", ("phase_plan", 5, "duration_seconds"), 91),
            ("ww1_over_the_top", ("phase_plan", 4, "warning_seconds"), -1),
            ("ww1_over_the_top", ("phase_plan", 4, "warning_seconds"), 121),
            ("ww1_over_the_top", ("phase_plan", 4, "warning_seconds"), "soon"),
            ("ww1_over_the_top", ("phase_plan", 4, "duration_seconds"), 10),
            ("ww1_over_the_top", ("phase_plan", 4, "trigger"), "barrage_lift"),
            ("ww1_over_the_top", ("phase_plan", 4, "waves"), []),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0), "not-object"),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "delay_seconds"), -1),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "delay_seconds"), 121),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "repel_seconds"), 0),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "repel_seconds"), 181),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "size"), 0),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "size"), 21),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "size"), True),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "lane_roles"), []),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "lane_roles"), ["a", "a"]),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "lane_roles"), [""]),
            ("ww1_over_the_top", ("phase_plan", 4, "waves", 0, "lane_roles"), ["missing_lane"]),
            ("ww1_stand_to", ("phase_plan", 1, "duration_seconds"), 0),
            ("ww1_stand_to", ("phase_plan", 1, "trigger"), "barrage_lift"),
            ("ww1_stand_to", ("phase_plan", 0, "duration_seconds"), 0),
            ("ww1_over_the_top", ("phase_plan", 1), {"phase": "prep", "duration_seconds": 10}),
            ("ww1_over_the_top", ("phase_plan", 5), {"phase": "prep", "duration_seconds": 20}),
        ],
    )
    def test_mission_phase_rejections(self, mission_id, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(path, value, mission_id=mission_id), sector=_sector()
            )

    def test_mission_phase_missing_fields(self):
        for field in ("phase",):
            with pytest.raises(WW1ValidationError):
                validate_ww1_missions(
                    _missions_without(("phase_plan", 0, field)), sector=_sector()
                )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_without(("phase_plan", 0, "duration_seconds")), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_without(("phase_plan", 2, "trigger")), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_without(("phase_plan", 4, "warning_seconds")), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_without(("phase_plan", 4, "waves")), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_without(("phase_plan", 4, "waves", 0, "lane_roles")), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_without(("phase_plan", 4, "waves", 0, "size")), sector=_sector()
            )

    def test_mission_valid_variants_for_optional_fields(self):
        validate_ww1_missions(
            _missions_with(("barrage", "holds"), [{"at_m": 80.0, "hold_seconds": 5.0}]),
            sector=_sector(),
        )
        data = _missions()
        del data["missions"]["ww1_over_the_top"]["phase_plan"][2]["max_seconds"]
        validate_ww1_missions(data, sector=_sector())
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions(), sector=_sector_with(("anchor_side",), "german_empire")
            )
        sector = _sector()
        sector["trench_nodes"] = [
            node for node in sector["trench_nodes"] if node["role"] != "front_line"
        ]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)
        sector = _sector()
        sector["dugouts"] = [
            dugout for dugout in sector["dugouts"] if dugout["side"] != "british_commonwealth"
        ]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)
        sector = _sector()
        sector["trench_nodes"] = [
            node for node in sector["trench_nodes"]
            if not (node["role"] == "front_bay_1" and node["side"] == "british_commonwealth")
        ]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)

    def test_mission_phase_order_and_missing_phase(self):
        data = _missions()
        plan = data["missions"]["ww1_over_the_top"]["phase_plan"]
        plan[0], plan[1] = plan[1], plan[0]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        data = _missions()
        plan = data["missions"]["ww1_stand_to"]["phase_plan"]
        plan.pop(2)
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())
        data = _missions()
        data["missions"]["ww1_over_the_top"]["phase_plan"].append(
            {"phase": "relief", "duration_seconds": 10}
        )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(data, sector=_sector())

    @pytest.mark.parametrize(
        ("path", "value"),
        [
            (("barrage",), "not-object"),
            (("barrage", "start_ahead_m"), -1),
            (("barrage", "start_ahead_m"), 121),
            (("barrage", "speed_mps"), 0),
            (("barrage", "speed_mps"), 11),
            (("barrage", "safety_margin_m"), -1),
            (("barrage", "lift_offset_seconds"), -1),
            (("barrage", "holds"), "holds"),
            (("barrage", "holds"), ["not-object"]),
            (("barrage", "holds"), [{"at_m": 80, "hold_seconds": 0}]),
            (("barrage", "holds"), [{"at_m": 80, "hold_seconds": 61}]),
            (("barrage", "holds"), [{"at_m": 25, "hold_seconds": 5}]),
            (("barrage", "holds"), [{"at_m": 80, "hold_seconds": 5}, {"at_m": 80, "hold_seconds": 5}]),
            (("barrage", "holds"), [{"at_m": 165, "hold_seconds": 5}]),
            (("barrage", "safety_margin_m"), 170),
            (("barrage", "holds"), [{"at_m": "x", "hold_seconds": 5}]),
        ],
    )
    def test_mission_barrage_rejections(self, path, value):
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions_with(path, value), sector=_sector())

    def test_mission_barrage_missing_fields_and_defense_forbidden(self):
        for field in ("start_ahead_m", "speed_mps", "safety_margin_m", "lift_offset_seconds"):
            with pytest.raises(WW1ValidationError):
                validate_ww1_missions(
                    _missions_without(("barrage", field)), sector=_sector()
                )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(("barrage",), {"start_ahead_m": 25, "speed_mps": 1.05,
                                              "safety_margin_m": 15, "lift_offset_seconds": 2},
                               mission_id="ww1_stand_to"),
                sector=_sector(),
            )

    def test_mission_barrage_wire_and_time_limit_checks(self):
        sector = _sector()
        for wire in sector["wire_belts"]:
            if wire["id"] == "german_wire_north":
                wire["polyline"] = [[-60, -80]]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(("time_limit_seconds",), 500), sector=_sector()
            )
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(("time_limit_seconds",), 500, mission_id="ww1_stand_to"),
                sector=_sector(),
            )

    def test_mission_spawn_distance_checks(self):
        sector = _sector()
        for node in sector["trench_nodes"]:
            if node["id"] == "german_front_bay_1":
                node["pos"] = [0, -200]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector)
        sector2 = _sector()
        for node in sector2["trench_nodes"]:
            if node["id"] == "german_front_strongpoint":
                node["pos"] = [0, -200]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector2)
        sector3 = _sector()
        for dugout in sector3["dugouts"]:
            if dugout["id"] == "german_front_dugout":
                dugout["entry_pos"] = [0, -200]
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(_missions(), sector=sector3)
        with pytest.raises(WW1ValidationError):
            validate_ww1_missions(
                _missions_with(("spawn_role",), "missing_role", mission_id="ww1_stand_to"),
                sector=_sector(),
            )
