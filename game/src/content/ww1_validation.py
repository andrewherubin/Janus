"""Additive WW1 content loaders and strict validators (stdlib only)."""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, Iterable, List, Mapping, Optional, Sequence, Set, Tuple

DATA_DIR = Path(__file__).resolve().parents[2] / "data" / "ww1"

SIDES = ("british_commonwealth", "german_empire")
ANCHOR_SIDE = "british_commonwealth"
REQUIRED_ROLES = ("rifleman", "bomber", "sniper", "signaller")
REQUIRED_MISSION_IDS = ("ww1_over_the_top", "ww1_stand_to")
STANDARD_SECTOR_ID = "juniper_pocket"
STANDARD_MAP_ID = "ancre_trois_tilleuls"
STANDARD_SECTOR_SIZE_M = 1024.0
STANDARD_NOMINAL_POCKET_M = 256.0
STANDARD_WEAPON_ROSTER = (
    "smle_no1_mk3",
    "gewehr_98",
    "webley_mk6",
    "luger_p08",
    "lewis_gun",
    "mg08_15",
    "mills_no5",
    "stielhandgranate_m1917",
    "pattern_1907_bayonet",
    "trench_club",
)
WEAPON_CLASSES = ("bolt_rifle", "pistol", "shotgun", "lmg", "throwable", "melee")
FIREARM_CLASSES = ("bolt_rifle", "pistol", "shotgun", "lmg")
RELOAD_KINDS = ("clip", "detachable_mag", "pistol", "shotgun_shell", "mg_feed", "none")
MELEE_KINDS = ("bayonet", "club", "strike")
EQUIPMENT_IDS = {
    "wire_cutters",
    "demolition_satchel",
    "smoke_bomb",
    "field_telephone",
    "first_aid_satchel",
    "binoculars",
    "flare_pistol",
    "ammo_satchel",
    "scrim",
}
NODE_KINDS = (
    "fire_bay",
    "traverse",
    "strongpoint",
    "support_trench",
    "communication_trench",
    "dugout",
    "listening_post",
    "front_line",
    "rear_staging",
)
WIRE_GAP_KINDS = ("shell_cut", "intact")
LANE_KINDS = ("communication_trench", "sap", "crater_route")
LANDMARK_KINDS = (
    "ruined_farm",
    "flooded_crater_basin",
    "pillbox",
    "ruined_mill",
    "aid_post",
    "orchard",
    "sunken_road",
    "graveyard",
    "dugout",
    "mg_post",
    "well",
    "shattered_tree",
)
MISSION_KINDS = ("assault", "defense")
PHASES = ("prep", "barrage", "assault", "consolidate", "counterattack", "relief")
ASSAULT_PHASE_ORDER = ("prep", "barrage", "assault", "consolidate", "counterattack", "relief")
DEFENSE_PHASE_ORDER = ("prep", "assault", "consolidate", "counterattack", "relief")
OBJECTIVE_KINDS = ("clear_node", "capture_strongpoint", "bomb_dugout", "hold_node")
SIDE_SELECTORS = ("own", "enemy")
TIME_OF_DAY = ("dawn", "day", "dusk", "night")
WEATHER = ("overcast", "mist", "rain", "mud_rain")
REQUIRED_NODE_ROLES = ("front_line", "rear_staging", "front_bay_1", "front_bay_2", "front_strongpoint")

ADS_RAISE_RANGE = (0.30, 0.42)
ADS_LOWER_RANGE = (0.24, 0.34)
BOLT_CYCLE_RANGE = (0.60, 0.85)
SPRINT_ENTER_MAX = 0.25
SPRINT_OUT_MAX = 0.45
RELOAD_RANGES: Dict[str, Tuple[float, float]] = {
    "clip": (2.4, 3.0),
    "detachable_mag": (2.0, 2.6),
    "pistol": (1.3, 1.8),
    "shotgun_shell": (0.45, 0.65),
    "mg_feed": (4.0, 5.0),
}
MAX_SPAWN_TO_OBJECTIVE_M = 250.0
MAX_RELIEF_SECONDS = 90.0
MAX_MISSION_TIME_LIMIT_S = 1200.0
SYMMETRY_TOLERANCE = 0.05


class WW1ContentError(Exception):
    """Base error for WW1 content loading and validation."""


class WW1MissingFileError(WW1ContentError):
    """Required WW1 content file is missing."""


class WW1ValidationError(WW1ContentError):
    """WW1 content failed strict validation."""


def _fail(message: str) -> None:
    raise WW1ValidationError(message)


def _require_mapping(value: Any, label: str) -> Mapping[str, Any]:
    if not isinstance(value, dict):
        _fail(f"{label} must be an object")
    return value


def _require_list(value: Any, label: str, *, non_empty: bool = True) -> List[Any]:
    if not isinstance(value, list):
        _fail(f"{label} must be a list")
    if non_empty and not value:
        _fail(f"{label} must be a non-empty list")
    return value


def _require_str(mapping: Mapping[str, Any], key: str, label: str) -> str:
    value = mapping.get(key)
    if not isinstance(value, str) or not value.strip():
        _fail(f"{label} missing non-empty {key!r}")
    return value


def _require_number(
    mapping: Mapping[str, Any], key: str, label: str, *, optional: bool = False
) -> Optional[float]:
    if optional and (key not in mapping or mapping.get(key) is None):
        return None
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(float(value)):
        _fail(f"{label} {key!r} must be a finite number")
    return float(value)


def _require_int(mapping: Mapping[str, Any], key: str, label: str) -> int:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, int):
        _fail(f"{label} {key!r} must be an integer")
    return value


def _require_bool(mapping: Mapping[str, Any], key: str, label: str) -> bool:
    value = mapping.get(key)
    if not isinstance(value, bool):
        _fail(f"{label} {key!r} must be a boolean")
    return value


def _require_allowed(value: Any, allowed: Sequence[str], label: str) -> str:
    if not isinstance(value, str) or value not in allowed:
        _fail(f"{label} {value!r} not in {tuple(allowed)}")
    return value


def _require_range(value: float, low: float, high: float, label: str) -> None:
    if value < low - 1e-9 or value > high + 1e-9:
        _fail(f"{label} must be in [{low}, {high}], got {value}")


def _require_point(value: Any, label: str) -> Tuple[float, float]:
    if not isinstance(value, list) or len(value) != 2:
        _fail(f"{label} must be a [x, z] point")
    x, z = value
    for item in (x, z):
        if isinstance(item, bool) or not isinstance(item, (int, float)) or not math.isfinite(float(item)):
            _fail(f"{label} coordinates must be finite numbers")
    return float(x), float(z)


def _require_polyline(value: Any, label: str, *, min_points: int = 2) -> List[Tuple[float, float]]:
    points = _require_list(value, label)
    if len(points) < min_points:
        _fail(f"{label} needs at least {min_points} points")
    return [_require_point(point, f"{label}[{index}]") for index, point in enumerate(points)]


def _require_side(value: Any, label: str) -> str:
    return _require_allowed(value, SIDES, label)


def _mirror(point: Tuple[float, float]) -> Tuple[float, float]:
    return (-point[0], -point[1])


def _close(a: float, b: float, tolerance: float = SYMMETRY_TOLERANCE) -> bool:
    return abs(a - b) <= tolerance


def _points_close(a: Tuple[float, float], b: Tuple[float, float]) -> bool:
    return _close(a[0], b[0]) and _close(a[1], b[1])


def _load_json(filename: str, data_dir: Optional[Path]) -> Any:
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    path = base / filename
    if not path.is_file():
        raise WW1MissingFileError(f"WW1 content file not found: {path}")
    try:
        with path.open("r", encoding="utf-8") as handle:
            return json.load(handle)
    except json.JSONDecodeError as exc:
        raise WW1ContentError(f"Invalid JSON in {path}: {exc}") from exc


def _check_bounds(point: Tuple[float, float], half_x: float, half_z: float, label: str) -> None:
    if abs(point[0]) > half_x + 1e-9 or abs(point[1]) > half_z + 1e-9:
        _fail(f"{label} out of pocket bounds")


def validate_ww1_sector(data: Any) -> None:
    sector = _require_mapping(data, "sector")
    if sector.get("schema") != "janus-ww1-sector-v1":
        _fail("sector schema must be janus-ww1-sector-v1")
    sector_id = _require_str(sector, "id", "sector")
    if sector_id != STANDARD_SECTOR_ID:
        _fail(f"sector id must be {STANDARD_SECTOR_ID!r}")
    map_id = _require_str(sector, "map_id", "sector")
    if map_id != STANDARD_MAP_ID:
        _fail(f"sector map_id must be {STANDARD_MAP_ID!r}")
    _require_str(sector, "label", "sector")
    if sector.get("era") != "ww1":
        _fail("sector era must be ww1")
    if sector.get("anchor_side") != ANCHOR_SIDE:
        _fail("sector anchor_side must be british_commonwealth")
    sides = _require_list(sector.get("sides"), "sector sides")
    if len(sides) != len(SIDES) or set(sides) != set(SIDES):
        _fail("sector sides must list both ww1 sides")
    sector_size = _require_number(sector, "sector_size_m", "sector")
    frontage = _require_number(sector, "frontage_m", "sector")
    depth = _require_number(sector, "depth_m", "sector")
    nominal = _require_number(sector, "nominal_pocket_m", "sector")
    assert sector_size is not None and frontage is not None and depth is not None and nominal is not None
    if sector_size != STANDARD_SECTOR_SIZE_M:
        _fail(f"sector_size_m must be {STANDARD_SECTOR_SIZE_M}")
    if frontage <= 0.0 or depth <= 0.0 or nominal <= 0.0:
        _fail("sector dimensions must be positive")
    if frontage > sector_size + 1e-9 or depth > sector_size + 1e-9:
        _fail("pocket envelope exceeds sector_size_m")
    if nominal != STANDARD_NOMINAL_POCKET_M:
        _fail(f"nominal_pocket_m must be {STANDARD_NOMINAL_POCKET_M}")
    if nominal > min(frontage, depth) + 1e-9:
        _fail("nominal_pocket_m must fit inside pocket frontage/depth")
    half_x = frontage / 2.0
    half_z = depth / 2.0

    node_list = _require_list(sector.get("trench_nodes"), "sector trench_nodes")
    nodes: Dict[str, Dict[str, Any]] = {}
    nodes_by_role_side: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for index, raw in enumerate(node_list):
        node = _require_mapping(raw, f"trench_nodes[{index}]")
        node_id = _require_str(node, "id", f"trench_nodes[{index}]")
        if node_id in nodes:
            _fail(f"duplicate trench node id {node_id!r}")
        role = _require_str(node, "role", f"trench node {node_id}")
        side = _require_side(node.get("side"), f"trench node {node_id} side")
        kind = _require_allowed(node.get("kind"), NODE_KINDS, f"trench node {node_id} kind")
        pos = _require_point(node.get("pos"), f"trench node {node_id} pos")
        _check_bounds(pos, half_x, half_z, f"trench node {node_id}")
        _require_number(node, "yaw", f"trench node {node_id}")
        radius = _require_number(node, "radius_m", f"trench node {node_id}")
        assert radius is not None
        if radius <= 0.0 or radius > 20.0:
            _fail(f"trench node {node_id} radius_m out of range")
        defenders = _require_int(node, "defenders", f"trench node {node_id}")
        if defenders < 0 or defenders > 40:
            _fail(f"trench node {node_id} defenders out of range")
        clear_seconds = _require_number(node, "clear_seconds", f"trench node {node_id}")
        capture_seconds = _require_number(node, "capture_seconds", f"trench node {node_id}")
        assert clear_seconds is not None and capture_seconds is not None
        if clear_seconds < 0.0 or capture_seconds < 0.0:
            _fail(f"trench node {node_id} action durations must be non-negative")
        if clear_seconds > 240.0 or capture_seconds > 120.0:
            _fail(f"trench node {node_id} action durations out of range")
        if (role, side) in nodes_by_role_side:
            _fail(f"duplicate trench node role {role!r} on side {side!r}")
        nodes[node_id] = node
        nodes_by_role_side[(role, side)] = node
    for role in REQUIRED_NODE_ROLES:
        for side in SIDES:
            if (role, side) not in nodes_by_role_side:
                _fail(f"missing required trench node role {role!r} for side {side!r}")
    for role in {node["role"] for node in nodes.values()}:
        first = nodes_by_role_side.get((role, SIDES[0]))
        second = nodes_by_role_side.get((role, SIDES[1]))
        if first is None or second is None:
            _fail(f"trench node role {role!r} must exist on both sides")
        if first["kind"] != second["kind"]:
            _fail(f"trench node role {role!r} kind mismatch between sides")
        for field in ("defenders", "clear_seconds", "capture_seconds"):
            if abs(float(first[field]) - float(second[field])) > 1e-9:
                _fail(f"trench node role {role!r} {field} mismatch between sides")
        if not _close(float(first["radius_m"]), float(second["radius_m"])):
            _fail(f"trench node role {role!r} radius mismatch between sides")
        p1 = _require_point(first["pos"], "node pos")
        p2 = _require_point(second["pos"], "node pos")
        if not _points_close(_mirror(p1), p2):
            _fail(f"trench node role {role!r} positions are not side symmetric")
        y1 = float(first["yaw"])
        y2 = float(second["yaw"])
        if not _close((y1 - y2) % 360.0, 180.0, 0.5):
            _fail(f"trench node role {role!r} yaws are not side symmetric")

    links = _require_list(sector.get("trench_links"), "sector trench_links", non_empty=False)
    seen_links: Set[frozenset] = set()
    adjacency: Dict[str, Set[str]] = {node_id: set() for node_id in nodes}
    for index, raw in enumerate(links):
        pair = _require_list(raw, f"trench_links[{index}]")
        if len(pair) != 2:
            _fail(f"trench_links[{index}] must contain two node ids")
        a = _require_str({"id": pair[0]}, "id", f"trench_links[{index}][0]")
        b = _require_str({"id": pair[1]}, "id", f"trench_links[{index}][1]")
        if a == b:
            _fail(f"trench_links[{index}] links a node to itself")
        if a not in nodes or b not in nodes:
            _fail(f"trench_links[{index}] references unknown node")
        if nodes[a]["side"] != nodes[b]["side"]:
            _fail(f"trench_links[{index}] must connect nodes on the same side")
        key = frozenset((a, b))
        if key in seen_links:
            _fail(f"trench_links[{index}] duplicates an existing link")
        seen_links.add(key)
        adjacency[a].add(b)
        adjacency[b].add(a)
    for side in SIDES:
        side_ids = [node_id for node_id, node in nodes.items() if node["side"] == side]
        start_id = nodes_by_role_side[("rear_staging", side)]["id"]
        visited = {start_id}
        stack = [start_id]
        while stack:
            current = stack.pop()
            for neighbour in adjacency[current]:
                if neighbour not in visited:
                    visited.add(neighbour)
                    stack.append(neighbour)
        if any(node_id not in visited for node_id in side_ids):
            _fail(f"side {side!r} trench graph is not fully connected from rear_staging")

    wire_list = _require_list(sector.get("wire_belts"), "sector wire_belts")
    wires: Dict[str, Dict[str, Any]] = {}
    wires_by_role_side: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for index, raw in enumerate(wire_list):
        wire = _require_mapping(raw, f"wire_belts[{index}]")
        wire_id = _require_str(wire, "id", f"wire_belts[{index}]")
        if wire_id in wires:
            _fail(f"duplicate wire belt id {wire_id!r}")
        role = _require_str(wire, "role", f"wire {wire_id}")
        side = _require_side(wire.get("side"), f"wire {wire_id} side")
        _require_allowed(wire.get("gap_kind"), WIRE_GAP_KINDS, f"wire {wire_id} gap_kind")
        cut_seconds = _require_number(wire, "cut_seconds", f"wire {wire_id}")
        depth_m = _require_number(wire, "depth_m", f"wire {wire_id}")
        assert cut_seconds is not None and depth_m is not None
        if cut_seconds <= 0.0 or cut_seconds > 60.0:
            _fail(f"wire {wire_id} cut_seconds out of range")
        if depth_m <= 0.0 or depth_m > 25.0:
            _fail(f"wire {wire_id} depth_m out of range")
        points = _require_polyline(wire.get("polyline"), f"wire {wire_id} polyline")
        for point in points:
            _check_bounds(point, half_x, half_z, f"wire {wire_id}")
        if (role, side) in wires_by_role_side:
            _fail(f"duplicate wire role {role!r} on side {side!r}")
        wires[wire_id] = wire
        wires_by_role_side[(role, side)] = wire
    for role in {wire["role"] for wire in wires.values()}:
        w1 = wires_by_role_side.get((role, SIDES[0]))
        w2 = wires_by_role_side.get((role, SIDES[1]))
        if w1 is None or w2 is None:
            _fail(f"wire role {role!r} must exist on both sides")
        if w1["gap_kind"] != w2["gap_kind"]:
            _fail(f"wire role {role!r} gap_kind mismatch between sides")
        if not _close(float(w1["cut_seconds"]), float(w2["cut_seconds"])):
            _fail(f"wire role {role!r} cut_seconds mismatch between sides")
        if not _close(float(w1["depth_m"]), float(w2["depth_m"])):
            _fail(f"wire role {role!r} depth_m mismatch between sides")
        pts1 = sorted(
            _mirror(point) for point in _require_polyline(w1["polyline"], "wire polyline")
        )
        pts2 = sorted(_require_polyline(w2["polyline"], "wire polyline"))
        if len(pts1) != len(pts2) or any(
            not _points_close(a, b) for a, b in zip(pts1, pts2)
        ):
            _fail(f"wire role {role!r} geometry is not side symmetric")
    for side in SIDES:
        side_wires = [wire for wire in wires.values() if wire["side"] == side]
        gap_kinds = {wire["gap_kind"] for wire in side_wires}
        if "shell_cut" not in gap_kinds or "intact" not in gap_kinds:
            _fail(f"side {side!r} must have both shell_cut and intact wire belts")

    dugout_list = _require_list(sector.get("dugouts"), "sector dugouts")
    dugout_ids: Set[str] = set()
    dugouts_by_role_side: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for index, raw in enumerate(dugout_list):
        dugout = _require_mapping(raw, f"dugouts[{index}]")
        dugout_id = _require_str(dugout, "id", f"dugouts[{index}]")
        if dugout_id in dugout_ids:
            _fail(f"duplicate dugout id {dugout_id!r}")
        dugout_ids.add(dugout_id)
        role = _require_str(dugout, "role", f"dugout {dugout_id}")
        side = _require_side(dugout.get("side"), f"dugout {dugout_id} side")
        node_role = _require_str(dugout, "node_role", f"dugout {dugout_id}")
        if (node_role, side) not in nodes_by_role_side:
            _fail(f"dugout {dugout_id} references unknown node_role")
        entry = _require_point(dugout.get("entry_pos"), f"dugout {dugout_id} entry_pos")
        _check_bounds(entry, half_x, half_z, f"dugout {dugout_id}")
        plant = _require_number(dugout, "plant_seconds", f"dugout {dugout_id}")
        fuse = _require_number(dugout, "fuse_seconds", f"dugout {dugout_id}")
        assert plant is not None and fuse is not None
        if plant <= 0.0 or plant > 15.0:
            _fail(f"dugout {dugout_id} plant_seconds out of range")
        if fuse <= 0.0 or fuse > 20.0:
            _fail(f"dugout {dugout_id} fuse_seconds out of range")
        occupants = _require_int(dugout, "occupants", f"dugout {dugout_id}")
        if occupants < 0 or occupants > 20:
            _fail(f"dugout {dugout_id} occupants out of range")
        if (role, side) in dugouts_by_role_side:
            _fail(f"duplicate dugout role {role!r} on side {side!r}")
        dugouts_by_role_side[(role, side)] = dugout
    for role in {dugout["role"] for dugout in dugouts_by_role_side.values()}:
        d1 = dugouts_by_role_side.get((role, SIDES[0]))
        d2 = dugouts_by_role_side.get((role, SIDES[1]))
        if d1 is None or d2 is None:
            _fail(f"dugout role {role!r} must exist on both sides")
        if d1["node_role"] != d2["node_role"]:
            _fail(f"dugout role {role!r} node_role mismatch between sides")
        for field in ("plant_seconds", "fuse_seconds", "occupants"):
            if abs(float(d1[field]) - float(d2[field])) > 1e-9:
                _fail(f"dugout role {role!r} {field} mismatch between sides")
        e1 = _require_point(d1["entry_pos"], "dugout entry")
        e2 = _require_point(d2["entry_pos"], "dugout entry")
        if not _points_close(_mirror(e1), e2):
            _fail(f"dugout role {role!r} entry positions are not side symmetric")

    lane_list = _require_list(sector.get("spawn_lanes"), "sector spawn_lanes")
    lane_ids: Set[str] = set()
    lanes_by_role_side: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for index, raw in enumerate(lane_list):
        lane = _require_mapping(raw, f"spawn_lanes[{index}]")
        lane_id = _require_str(lane, "id", f"spawn_lanes[{index}]")
        if lane_id in lane_ids:
            _fail(f"duplicate spawn lane id {lane_id!r}")
        lane_ids.add(lane_id)
        role = _require_str(lane, "role", f"spawn lane {lane_id}")
        side = _require_side(lane.get("side"), f"spawn lane {lane_id} side")
        _require_allowed(lane.get("kind"), LANE_KINDS, f"spawn lane {lane_id} kind")
        pos = _require_point(lane.get("pos"), f"spawn lane {lane_id} pos")
        _check_bounds(pos, half_x, half_z, f"spawn lane {lane_id}")
        _require_number(lane, "yaw", f"spawn lane {lane_id}")
        if (role, side) in lanes_by_role_side:
            _fail(f"duplicate spawn lane role {role!r} on side {side!r}")
        lanes_by_role_side[(role, side)] = lane
    for role in {lane["role"] for lane in lanes_by_role_side.values()}:
        l1 = lanes_by_role_side.get((role, SIDES[0]))
        l2 = lanes_by_role_side.get((role, SIDES[1]))
        if l1 is None or l2 is None:
            _fail(f"spawn lane role {role!r} must exist on both sides")
        if l1["kind"] != l2["kind"]:
            _fail(f"spawn lane role {role!r} kind mismatch between sides")
        p1 = _require_point(l1["pos"], "lane pos")
        p2 = _require_point(l2["pos"], "lane pos")
        if not _points_close(_mirror(p1), p2):
            _fail(f"spawn lane role {role!r} positions are not side symmetric")
        if not _close((float(l1["yaw"]) - float(l2["yaw"])) % 360.0, 180.0, 0.5):
            _fail(f"spawn lane role {role!r} yaws are not side symmetric")

    crater_list = _require_list(sector.get("crater_lanes"), "sector crater_lanes")
    crater_ids: Set[str] = set()
    for index, raw in enumerate(crater_list):
        lane = _require_mapping(raw, f"crater_lanes[{index}]")
        lane_id = _require_str(lane, "id", f"crater_lanes[{index}]")
        if lane_id in crater_ids:
            _fail(f"duplicate crater lane id {lane_id!r}")
        crater_ids.add(lane_id)
        start = _require_point(lane.get("from"), f"crater lane {lane_id} from")
        end = _require_point(lane.get("to"), f"crater lane {lane_id} to")
        _check_bounds(start, half_x, half_z, f"crater lane {lane_id} from")
        _check_bounds(end, half_x, half_z, f"crater lane {lane_id} to")
        if _points_close(start, end):
            _fail(f"crater lane {lane_id} endpoints must differ")
        count = _require_int(lane, "crater_count", f"crater lane {lane_id}")
        if count < 1 or count > 200:
            _fail(f"crater lane {lane_id} crater_count out of range")
        exposure = _require_number(lane, "flare_exposure", f"crater lane {lane_id}")
        assert exposure is not None
        if exposure < 0.0 or exposure > 1.0:
            _fail(f"crater lane {lane_id} flare_exposure must be in [0, 1]")

    landmark_list = _require_list(sector.get("landmarks"), "sector landmarks")
    landmark_ids: Set[str] = set()
    for index, raw in enumerate(landmark_list):
        landmark = _require_mapping(raw, f"landmarks[{index}]")
        landmark_id = _require_str(landmark, "id", f"landmarks[{index}]")
        if landmark_id in landmark_ids:
            _fail(f"duplicate landmark id {landmark_id!r}")
        landmark_ids.add(landmark_id)
        _require_allowed(landmark.get("kind"), LANDMARK_KINDS, f"landmark {landmark_id} kind")
        pos = _require_point(landmark.get("pos"), f"landmark {landmark_id} pos")
        _check_bounds(pos, half_x, half_z, f"landmark {landmark_id}")


def _validate_weapon_action(weapon_id: str, action: Any) -> None:
    entry = _require_mapping(action, f"weapon_actions[{weapon_id}]")
    label = f"weapon_actions[{weapon_id}]"
    weapon_class = _require_allowed(entry.get("weapon_class"), WEAPON_CLASSES, f"{label} weapon_class")
    capacity = _require_int(entry, "capacity", label)
    reserve = _require_int(entry, "reserve_ammo", label)
    if capacity < 0 or reserve < 0:
        _fail(f"{label} capacity/reserve_ammo must be non-negative")
    reload_kind = _require_allowed(entry.get("reload_kind"), RELOAD_KINDS, f"{label} reload_kind")
    reload_duration = _require_number(entry, "reload_duration", label)
    ads_raise = _require_number(entry, "ads_raise", label)
    ads_lower = _require_number(entry, "ads_lower", label)
    sprint_enter = _require_number(entry, "sprint_enter", label)
    sprint_out = _require_number(entry, "sprint_out_to_fire", label)
    fire_interval = _require_number(entry, "fire_interval", label)
    _require_allowed(entry.get("melee_kind"), MELEE_KINDS, f"{label} melee_kind")
    melee_duration = _require_number(entry, "melee_duration", label)
    throw_duration = _require_number(entry, "throw_duration", label, optional=True)
    fuse_seconds = _require_number(entry, "fuse_seconds", label, optional=True)
    bolt_cycle = _require_number(entry, "bolt_cycle", label, optional=True)
    assert (
        reload_duration is not None
        and ads_raise is not None
        and ads_lower is not None
        and sprint_enter is not None
        and sprint_out is not None
        and fire_interval is not None
        and melee_duration is not None
    )
    if throw_duration is not None and throw_duration <= 0.0:
        _fail(f"{label} throw_duration must be positive")
    if fuse_seconds is not None and fuse_seconds <= 0.0:
        _fail(f"{label} fuse_seconds must be positive")
    if melee_duration <= 0.0:
        _fail(f"{label} melee_duration must be positive")
    _require_range(ads_raise, ADS_RAISE_RANGE[0], ADS_RAISE_RANGE[1], f"{label} ads_raise")
    _require_range(ads_lower, ADS_LOWER_RANGE[0], ADS_LOWER_RANGE[1], f"{label} ads_lower")
    if sprint_enter <= 0.0 or sprint_enter > SPRINT_ENTER_MAX + 1e-9:
        _fail(f"{label} sprint_enter out of range")
    if sprint_out <= 0.0 or sprint_out > SPRINT_OUT_MAX + 1e-9:
        _fail(f"{label} sprint_out_to_fire out of range")
    if weapon_class in FIREARM_CLASSES:
        if capacity < 1:
            _fail(f"{label} firearm capacity must be positive")
        if reload_kind == "none":
            _fail(f"{label} firearm must define a reload kind")
        low, high = RELOAD_RANGES[reload_kind]
        _require_range(reload_duration, low, high, f"{label} reload_duration")
        if fire_interval <= 0.0:
            _fail(f"{label} fire_interval must be positive")
        if weapon_class == "bolt_rifle":
            if bolt_cycle is None:
                _fail(f"{label} bolt rifle requires bolt_cycle")
            _require_range(bolt_cycle, BOLT_CYCLE_RANGE[0], BOLT_CYCLE_RANGE[1], f"{label} bolt_cycle")
        elif bolt_cycle is not None:
            _fail(f"{label} only bolt_rifle may define bolt_cycle")
    else:
        if capacity != 0:
            _fail(f"{label} non-firearm capacity must be 0")
        if reserve != 0:
            _fail(f"{label} non-firearm reserve_ammo must be 0")
        if reload_kind != "none" or reload_duration != 0.0:
            _fail(f"{label} non-firearm must not reload")
        if bolt_cycle is not None:
            _fail(f"{label} non-firearm must not define bolt_cycle")
        if fire_interval != 0.0:
            _fail(f"{label} non-firearm fire_interval must be 0")


def validate_ww1_roles(data: Any) -> None:
    roles_doc = _require_mapping(data, "roles")
    if roles_doc.get("schema") != "janus-ww1-roles-v1":
        _fail("roles schema must be janus-ww1-roles-v1")
    if roles_doc.get("era") != "ww1":
        _fail("roles era must be ww1")
    factions = _require_list(roles_doc.get("factions"), "roles factions")
    if len(factions) != len(SIDES) or set(factions) != set(SIDES):
        _fail("roles factions must list both ww1 sides")
    roster = _require_list(roles_doc.get("weapon_roster"), "roles weapon_roster")
    if len(roster) != len(set(roster)) or set(roster) != set(STANDARD_WEAPON_ROSTER):
        _fail("roles weapon_roster must match the ww1 standards roster")
    roles_map = _require_mapping(roles_doc.get("roles"), "roles map")
    if set(roles_map) != set(REQUIRED_ROLES):
        _fail("roles map must define exactly rifleman, bomber, sniper, signaller")
    for role_id in REQUIRED_ROLES:
        role = _require_mapping(roles_map[role_id], f"role {role_id}")
        _require_str(role, "label", f"role {role_id}")
        capacity = _require_int(role, "capacity", f"role {role_id}")
        if capacity < 1 or capacity > 8:
            _fail(f"role {role_id} capacity out of range")
        primary_by_side = _require_mapping(role.get("primary_by_side"), f"role {role_id} primary_by_side")
        if set(primary_by_side) != set(SIDES):
            _fail(f"role {role_id} primary_by_side must map both sides")
        for side in SIDES:
            _require_allowed(
                primary_by_side.get(side),
                list(STANDARD_WEAPON_ROSTER),
                f"role {role_id} primary for {side}",
            )
        weapons = _require_list(role.get("weapons"), f"role {role_id} weapons")
        if len(weapons) != len(set(weapons)):
            _fail(f"role {role_id} weapons contain duplicates")
        for weapon in weapons:
            _require_allowed(weapon, list(STANDARD_WEAPON_ROSTER), f"role {role_id} weapon")
        for side in SIDES:
            if primary_by_side[side] not in weapons:
                _fail(f"role {role_id} weapons must include primary for {side}")
        kit = _require_list(role.get("kit"), f"role {role_id} kit")
        if len(kit) != len(set(kit)):
            _fail(f"role {role_id} kit contains duplicates")
        allowed_kit = set(STANDARD_WEAPON_ROSTER) | EQUIPMENT_IDS
        for item in kit:
            _require_allowed(item, sorted(allowed_kit), f"role {role_id} kit item")
        kit_by_side = _require_mapping(role.get("kit_by_side"), f"role {role_id} kit_by_side")
        if set(kit_by_side) != set(SIDES):
            _fail(f"role {role_id} kit_by_side must map both sides")
        for side in SIDES:
            side_kit = _require_list(kit_by_side.get(side), f"role {role_id} kit_by_side[{side}]")
            if len(side_kit) != len(set(side_kit)):
                _fail(f"role {role_id} kit_by_side[{side}] contains duplicates")
            for item in side_kit:
                _require_allowed(item, sorted(allowed_kit), f"role {role_id} kit_by_side[{side}] item")
        class_type = _require_str(role, "class_type", f"role {role_id}")
        expected_class = ROLE_CLASS_MAP[role_id]
        if class_type != expected_class:
            _fail(f"role {role_id} must map to class slot {expected_class!r}")
        if capacity != CLASS_CAPACITIES[expected_class]:
            _fail(f"role {role_id} capacity must match class slot capacity {CLASS_CAPACITIES[expected_class]}")
        revive = _require_bool(role, "revive", f"role {role_id}")
        if revive != (role_id == "signaller"):
            _fail("only the signaller role may revive (support-only invariant)")
        cut_multiplier = _require_number(role, "wire_cut_multiplier", f"role {role_id}")
        solo_multiplier = _require_number(role, "solo_action_multiplier", f"role {role_id}")
        assert cut_multiplier is not None and solo_multiplier is not None
        if cut_multiplier <= 0.0 or cut_multiplier > 3.0:
            _fail(f"role {role_id} wire_cut_multiplier out of range")
        if solo_multiplier < 1.0 or solo_multiplier > 3.0:
            _fail(f"role {role_id} solo_action_multiplier out of range")

    actions = _require_mapping(roles_doc.get("weapon_actions"), "roles weapon_actions")
    if set(actions) != set(STANDARD_WEAPON_ROSTER):
        _fail("weapon_actions must define an override for every roster weapon")
    for weapon_id in STANDARD_WEAPON_ROSTER:
        _validate_weapon_action(weapon_id, actions[weapon_id])


def _sector_node_lookup(sector: Mapping[str, Any]) -> Dict[Tuple[str, str], Mapping[str, Any]]:
    lookup: Dict[Tuple[str, str], Mapping[str, Any]] = {}
    for node in sector["trench_nodes"]:
        lookup[(str(node["role"]), str(node["side"]))] = node
    return lookup


def _sector_dugout_lookup(sector: Mapping[str, Any]) -> Dict[Tuple[str, str], Mapping[str, Any]]:
    lookup: Dict[Tuple[str, str], Mapping[str, Any]] = {}
    for dugout in sector.get("dugouts", []):
        lookup[(str(dugout["role"]), str(dugout["side"]))] = dugout
    return lookup


def _sector_lane_roles(sector: Mapping[str, Any], side: str) -> Set[str]:
    return {
        str(lane["role"])
        for lane in sector.get("spawn_lanes", [])
        if str(lane["side"]) == side
    }


def _resolve_selector_side(selector: str, player_side: str) -> str:
    if selector == "own":
        return player_side
    return opponent_side(player_side)


def opponent_side(side: str) -> str:
    return SIDES[1] if side == SIDES[0] else SIDES[0]


def _distance(a: Sequence[float], b: Sequence[float]) -> float:
    return math.hypot(float(a[0]) - float(b[0]), float(a[1]) - float(b[1]))


def _barrage_lift_time(
    barrage: Mapping[str, Any], nml_depth: float
) -> Tuple[float, float]:
    start_ahead = float(barrage["start_ahead_m"])
    speed = float(barrage["speed_mps"])
    safety = float(barrage["safety_margin_m"])
    offset = float(barrage.get("lift_offset_seconds", 0.0))
    lift_target = nml_depth - safety
    elapsed = 0.0
    line = start_ahead
    for hold in barrage.get("holds", []):
        at_m = float(hold["at_m"])
        elapsed += (at_m - line) / speed
        line = at_m
        elapsed += float(hold["hold_seconds"])
    elapsed += (lift_target - line) / speed
    return elapsed + offset, lift_target


def _validate_mission(
    mission_id: str,
    data: Any,
    sector: Optional[Mapping[str, Any]],
    roles: Optional[Mapping[str, Any]],
) -> None:
    mission = _require_mapping(data, f"mission {mission_id}")
    label = f"mission {mission_id}"
    if mission.get("id") != mission_id:
        _fail(f"{label} id must match key")
    _require_str(mission, "name", label)
    kind = _require_allowed(mission.get("kind"), MISSION_KINDS, f"{label} kind")
    sector_id = _require_str(mission, "sector_id", label)
    if sector is not None and sector_id != sector["id"]:
        _fail(f"{label} references unknown sector {sector_id!r}")
    if mission.get("side_selectable") is not True:
        _fail(f"{label} must be side_selectable")
    player_sides = _require_list(mission.get("player_sides"), f"{label} player_sides")
    if len(player_sides) != len(SIDES) or set(player_sides) != set(SIDES):
        _fail(f"{label} player_sides must list both sides")
    anchor_side = _require_side(mission.get("anchor_side"), f"{label} anchor_side")
    if anchor_side != ANCHOR_SIDE:
        _fail(f"{label} anchor_side must be british_commonwealth")
    if sector is not None and anchor_side != sector["anchor_side"]:
        _fail(f"{label} anchor_side must match sector anchor_side")
    _require_allowed(mission.get("time_of_day"), TIME_OF_DAY, f"{label} time_of_day")
    _require_allowed(mission.get("weather"), WEATHER, f"{label} weather")
    time_limit = _require_number(mission, "time_limit_seconds", label)
    assert time_limit is not None
    if time_limit <= 0.0 or time_limit > MAX_MISSION_TIME_LIMIT_S:
        _fail(f"{label} time_limit_seconds out of range")
    spawn_role = _require_str(mission, "spawn_role", label)
    relief_anchor = _require_mapping(mission.get("relief_anchor"), f"{label} relief_anchor")
    relief_role = _require_str(relief_anchor, "role", f"{label} relief_anchor")
    relief_selector = _require_allowed(
        relief_anchor.get("side_selector"), SIDE_SELECTORS, f"{label} relief_anchor side_selector"
    )

    objectives = _require_list(mission.get("objectives"), f"{label} objectives")
    objective_kinds: List[str] = []
    seen_targets: Set[Tuple[str, str]] = set()
    nodes = _sector_node_lookup(sector) if sector is not None else None
    dugouts = _sector_dugout_lookup(sector) if sector is not None else None
    for index, raw in enumerate(objectives):
        objective = _require_mapping(raw, f"{label} objectives[{index}]")
        obj_kind = _require_allowed(objective.get("kind"), OBJECTIVE_KINDS, f"{label} objectives[{index}] kind")
        role = _require_str(objective, "role", f"{label} objectives[{index}]")
        selector = _require_allowed(
            objective.get("side_selector"), SIDE_SELECTORS, f"{label} objectives[{index}] side_selector"
        )
        objective_kinds.append(obj_kind)
        if kind == "assault":
            if selector != "enemy":
                _fail(f"{label} assault objectives must target the enemy side")
            if obj_kind == "hold_node":
                _fail(f"{label} assault objectives cannot hold nodes")
        else:
            if selector != "own":
                _fail(f"{label} defense objectives must target the own side")
            if obj_kind != "hold_node":
                _fail(f"{label} defense objectives must be hold_node")
        target_key = (obj_kind if obj_kind != "bomb_dugout" else "dugout", role)
        if target_key in seen_targets:
            _fail(f"{label} duplicate objective {role!r}")
        seen_targets.add(target_key)
        if nodes is not None and dugouts is not None:
            side = _resolve_selector_side(selector, ANCHOR_SIDE)
            if obj_kind == "bomb_dugout":
                dugout = dugouts.get((role, side))
                if dugout is None:
                    _fail(f"{label} objective dugout {role!r} missing on side {side!r}")
                node_role = str(dugout["node_role"])
                if (node_role, side) not in nodes:
                    _fail(f"{label} objective dugout node missing")
            else:
                node = nodes.get((role, side))
                if node is None:
                    _fail(f"{label} objective node {role!r} missing on side {side!r}")
                if obj_kind in ("clear_node", "capture_strongpoint") and float(node["clear_seconds"]) <= 0.0:
                    _fail(f"{label} objective node {role!r} needs clear_seconds > 0")
                if obj_kind == "capture_strongpoint" and float(node["capture_seconds"]) <= 0.0:
                    _fail(f"{label} strongpoint {role!r} needs capture_seconds > 0")
    if kind == "assault":
        if "capture_strongpoint" not in objective_kinds:
            _fail(f"{label} assault requires a capture_strongpoint objective")
        if "bomb_dugout" not in objective_kinds:
            _fail(f"{label} assault requires a bomb_dugout objective")

    phase_plan = _require_list(mission.get("phase_plan"), f"{label} phase_plan")
    expected_order = ASSAULT_PHASE_ORDER if kind == "assault" else DEFENSE_PHASE_ORDER
    phase_names: List[str] = []
    phase_entries: Dict[str, Mapping[str, Any]] = {}
    for index, raw in enumerate(phase_plan):
        entry = _require_mapping(raw, f"{label} phase_plan[{index}]")
        phase_name = _require_allowed(entry.get("phase"), PHASES, f"{label} phase_plan[{index}] phase")
        if phase_name in phase_entries:
            _fail(f"{label} duplicate phase {phase_name!r}")
        phase_names.append(phase_name)
        phase_entries[phase_name] = entry
        label_phase = f"{label} phase {phase_name}"
        if phase_name in ("prep", "consolidate", "relief"):
            duration = _require_number(entry, "duration_seconds", label_phase)
            assert duration is not None
            if duration <= 0.0:
                _fail(f"{label_phase} duration_seconds must be positive")
            if phase_name == "relief" and duration > MAX_RELIEF_SECONDS + 1e-9:
                _fail(f"{label_phase} duration must be <= {MAX_RELIEF_SECONDS}s")
            if "trigger" in entry or "waves" in entry:
                _fail(f"{label_phase} must not define trigger or waves")
        elif phase_name == "barrage":
            if entry.get("trigger") != "barrage_lift":
                _fail(f"{label_phase} trigger must be barrage_lift")
            if "duration_seconds" in entry and entry.get("duration_seconds") is not None:
                _fail(f"{label_phase} is driven by the barrage schedule not a duration")
        elif phase_name == "assault":
            if kind == "assault":
                if entry.get("trigger") != "objectives_complete":
                    _fail(f"{label_phase} trigger must be objectives_complete")
                if entry.get("duration_seconds") is not None:
                    _fail(f"{label_phase} assault trigger phase cannot set duration_seconds")
                max_seconds = _require_number(entry, "max_seconds", label_phase, optional=True)
                if max_seconds is not None and max_seconds <= 0.0:
                    _fail(f"{label_phase} max_seconds must be positive")
            else:
                duration = _require_number(entry, "duration_seconds", label_phase)
                assert duration is not None
                if duration <= 0.0:
                    _fail(f"{label_phase} duration_seconds must be positive")
                if "trigger" in entry and entry.get("trigger") is not None:
                    _fail(f"{label_phase} defense assault phase cannot define trigger")
        elif phase_name == "counterattack":
            warning = _require_number(entry, "warning_seconds", label_phase)
            assert warning is not None
            if warning < 0.0 or warning > 120.0:
                _fail(f"{label_phase} warning_seconds out of range")
            if entry.get("duration_seconds") is not None or entry.get("trigger") is not None:
                _fail(f"{label_phase} cannot define duration_seconds or trigger")
            waves = _require_list(entry.get("waves"), f"{label_phase} waves")
            lane_lookup = _sector_lane_roles(sector, SIDES[0]) & _sector_lane_roles(sector, SIDES[1]) if sector is not None else None
            for wave_index, raw_wave in enumerate(waves):
                wave = _require_mapping(raw_wave, f"{label_phase} waves[{wave_index}]")
                delay = _require_number(wave, "delay_seconds", f"{label_phase} waves[{wave_index}]")
                repel = _require_number(wave, "repel_seconds", f"{label_phase} waves[{wave_index}]")
                size = _require_int(wave, "size", f"{label_phase} waves[{wave_index}]")
                assert delay is not None and repel is not None
                if delay < 0.0 or delay > 120.0:
                    _fail(f"{label_phase} waves[{wave_index}] delay_seconds out of range")
                if repel <= 0.0 or repel > 180.0:
                    _fail(f"{label_phase} waves[{wave_index}] repel_seconds out of range")
                if size < 1 or size > 20:
                    _fail(f"{label_phase} waves[{wave_index}] size out of range")
                lane_roles = _require_list(
                    wave.get("lane_roles"), f"{label_phase} waves[{wave_index}] lane_roles"
                )
                if len(lane_roles) != len(set(lane_roles)):
                    _fail(f"{label_phase} waves[{wave_index}] lane_roles contain duplicates")
                for lane_role in lane_roles:
                    if not isinstance(lane_role, str) or not lane_role:
                        _fail(f"{label_phase} waves[{wave_index}] lane_roles invalid")
                    if lane_lookup is not None and lane_role not in lane_lookup:
                        _fail(f"{label_phase} waves[{wave_index}] references unknown lane role {lane_role!r}")

    if tuple(phase_names) != expected_order:
        _fail(f"{label} phase_plan must be {expected_order}, got {tuple(phase_names)}")

    barrage_raw = mission.get("barrage")
    nml_depth: Optional[float] = None
    nodes = _sector_node_lookup(sector) if sector is not None else None
    if nodes is not None:
        own_front = nodes.get(("front_line", ANCHOR_SIDE))
        enemy_front = nodes.get(("front_line", opponent_side(ANCHOR_SIDE)))
        if own_front is None or enemy_front is None:
            _fail("sector missing front_line anchors")
        assert own_front is not None and enemy_front is not None
        nml_depth = _distance(own_front["pos"], enemy_front["pos"])
    barrage_lift_seconds = 0.0
    if kind == "assault":
        barrage = _require_mapping(barrage_raw, f"{label} barrage")
        start_ahead = _require_number(barrage, "start_ahead_m", f"{label} barrage")
        speed = _require_number(barrage, "speed_mps", f"{label} barrage")
        safety = _require_number(barrage, "safety_margin_m", f"{label} barrage")
        offset = _require_number(barrage, "lift_offset_seconds", f"{label} barrage")
        assert start_ahead is not None and speed is not None and safety is not None and offset is not None
        if start_ahead < 0.0 or start_ahead > 120.0:
            _fail(f"{label} barrage start_ahead_m out of range")
        if speed <= 0.0 or speed > 10.0:
            _fail(f"{label} barrage speed_mps out of range")
        if safety < 0.0 or offset < 0.0:
            _fail(f"{label} barrage safety_margin_m/lift_offset_seconds must be non-negative")
        holds = _require_list(barrage.get("holds", []), f"{label} barrage holds", non_empty=False)
        previous_at = start_ahead
        lift_target = (nml_depth - safety) if nml_depth is not None else None
        if lift_target is not None and lift_target <= start_ahead + 1e-9:
            _fail(f"{label} barrage lift target must exceed start_ahead_m")
        for hold_index, raw_hold in enumerate(holds):
            hold = _require_mapping(raw_hold, f"{label} barrage holds[{hold_index}]")
            at_m = _require_number(hold, "at_m", f"{label} barrage holds[{hold_index}]")
            hold_seconds = _require_number(
                hold, "hold_seconds", f"{label} barrage holds[{hold_index}]"
            )
            assert at_m is not None and hold_seconds is not None
            if hold_seconds <= 0.0 or hold_seconds > 60.0:
                _fail(f"{label} barrage holds[{hold_index}] hold_seconds out of range")
            if at_m <= previous_at + 1e-9:
                _fail(f"{label} barrage holds must be strictly increasing above start_ahead_m")
            if lift_target is not None and at_m >= lift_target - 1e-9:
                _fail(f"{label} barrage hold must be before the lift target")
            previous_at = at_m
        if nml_depth is not None:
            barrage_lift_seconds, lift_target_value = _barrage_lift_time(barrage, nml_depth)
            wire_list = sector.get("wire_belts", []) if sector is not None else []
            for wire in wire_list:
                if str(wire.get("side")) != opponent_side(ANCHOR_SIDE):
                    continue
                points = wire.get("polyline", [])
                mid = (
                    sum(float(point[0]) for point in points) / len(points),
                    sum(float(point[1]) for point in points) / len(points),
                )
                attacker_front = nodes[("front_line", ANCHOR_SIDE)]["pos"]
                defender_front = nodes[("front_line", opponent_side(ANCHOR_SIDE))]["pos"]
                ax = float(defender_front[0]) - float(attacker_front[0])
                az = float(defender_front[1]) - float(attacker_front[1])
                length = math.hypot(ax, az)
                distance_ahead = (
                    (mid[0] - float(attacker_front[0])) * (ax / length)
                    + (mid[1] - float(attacker_front[1])) * (az / length)
                )
                if str(wire.get("gap_kind")) == "shell_cut" and distance_ahead > lift_target_value + 1e-6:
                    _fail(f"{label} shell_cut wire lies beyond the barrage lift line")
    elif barrage_raw is not None:
        _fail(f"{label} defense mission must not define a creeping barrage")

    counter_wave_total = 0.0
    for entry in phase_plan:
        if entry.get("phase") == "counterattack":
            counter_wave_total += float(entry["warning_seconds"])
            for wave in entry["waves"]:
                counter_wave_total += float(wave["delay_seconds"]) + float(wave["repel_seconds"])
    fixed_total = 0.0
    for entry in phase_plan:
        phase_name = entry["phase"]
        if phase_name in ("prep", "consolidate", "relief"):
            fixed_total += float(entry["duration_seconds"])
        elif phase_name == "assault":
            if kind == "defense":
                fixed_total += float(entry["duration_seconds"])
            elif entry.get("max_seconds") is not None:
                fixed_total += float(entry["max_seconds"])
        elif phase_name == "barrage":
            fixed_total += barrage_lift_seconds
    fixed_total += counter_wave_total
    if fixed_total > time_limit + 1e-6:
        _fail(f"{label} time_limit_seconds is shorter than its scheduled phases")

    if sector is not None and nodes is not None:
        dugout_lookup = _sector_dugout_lookup(sector)
        for player_side in SIDES:
            spawn_node = nodes.get((spawn_role, player_side))
            if spawn_node is None:
                _fail(f"{label} spawn_role {spawn_role!r} missing for side {player_side!r}")
            spawn_pos = spawn_node["pos"]
            relief_side = _resolve_selector_side(relief_selector, player_side)
            relief_node = nodes.get((relief_role, relief_side))
            if relief_node is None:
                _fail(f"{label} relief_anchor role {relief_role!r} missing")
            if _distance(spawn_pos, relief_node["pos"]) > MAX_SPAWN_TO_OBJECTIVE_M + 1e-6:
                _fail(f"{label} relief anchor exceeds max spawn distance")
            for objective in objectives:
                side = _resolve_selector_side(str(objective["side_selector"]), player_side)
                if objective["kind"] == "bomb_dugout":
                    dugout = dugout_lookup.get((str(objective["role"]), side))
                    if dugout is None:
                        _fail(f"{label} dugout objective missing for side {side!r}")
                    target_pos = dugout["entry_pos"]
                else:
                    node = nodes.get((str(objective["role"]), side))
                    if node is None:
                        _fail(f"{label} node objective missing for side {side!r}")
                    target_pos = node["pos"]
                if _distance(spawn_pos, target_pos) > MAX_SPAWN_TO_OBJECTIVE_M + 1e-6:
                    _fail(f"{label} objective {objective['role']!r} exceeds max spawn distance")


def validate_ww1_missions(
    data: Any,
    sector: Optional[Mapping[str, Any]] = None,
    roles: Optional[Mapping[str, Any]] = None,
) -> None:
    doc = _require_mapping(data, "missions")
    if doc.get("schema") != "janus-ww1-missions-v1":
        _fail("missions schema must be janus-ww1-missions-v1")
    if doc.get("era") != "ww1":
        _fail("missions era must be ww1")
    missions = _require_mapping(doc.get("missions"), "missions map")
    for mission_id in REQUIRED_MISSION_IDS:
        if mission_id not in missions:
            _fail(f"missions map missing required mission {mission_id!r}")
    for mission_id, raw in missions.items():
        _validate_mission(str(mission_id), raw, sector, roles)


IDENTITY_SCHEMA = "janus-identity-v1"
ROLE_CLASS_MAP = {
    "rifleman": "vanguard",
    "bomber": "specialist",
    "sniper": "marksman",
    "signaller": "support",
}
CLASS_CAPACITIES = {"vanguard": 4, "marksman": 3, "support": 2, "specialist": 3}


WW1_MODERN_CALLSIGNS = (
    "Aces", "Badger", "Bishop", "Cinder", "Cobra", "Dingo", "Echo", "Falcon",
    "Ghost", "Grizzly", "Havoc", "Hawk", "Jackal", "Kodiak", "Lancer",
    "Maverick", "Moose", "Nitro", "Nomad", "Onyx", "Ranger", "Reaper",
    "Striker", "Talon", "Titan", "Vandal", "Viper", "Whiskey", "Wraith",
    "Yeti", "Zephyr",
)
IDENTITY_VISUAL_SIDES = ("british_commonwealth", "german_empire")


def _validate_identity_pool(
    doc: Mapping[str, Any],
    key: str,
    minimum: int,
    *,
    forbidden: Sequence[str] = (),
) -> List[str]:
    values = _require_list(doc.get(key), f"identity {key}")
    if len(values) < minimum or len(set(values)) != len(values):
        _fail(f"identity {key} must contain at least {minimum} unique strings")
    if any(not isinstance(value, str) or not value.strip() for value in values):
        _fail(f"identity {key} entries must be non-empty strings")
    if forbidden and any(value in forbidden for value in values):
        _fail(f"identity {key} must use period nicknames, not modern callsigns")
    return values


def validate_ww1_identity(data: Any) -> None:
    doc = _require_mapping(data, "identity")
    if doc.get("schema") != IDENTITY_SCHEMA:
        _fail(f"identity schema must be {IDENTITY_SCHEMA}")
    if doc.get("era") != "ww1":
        _fail("identity era must be ww1")
    origin_eras = _require_list(doc.get("origin_eras"), "identity origin_eras")
    if origin_eras != ["ww1"]:
        _fail("identity origin_eras must be ['ww1']")
    labels = _require_mapping(doc.get("origin_era_labels"), "identity origin_era_labels")
    if not isinstance(labels.get("ww1"), str) or not labels["ww1"].strip():
        _fail("identity origin_era_labels must label ww1")
    for list_key, minimum in (
        ("first_names", 20),
        ("last_names", 20),
        ("callsigns", 20),
    ):
        _validate_identity_pool(doc, list_key, minimum, forbidden=WW1_MODERN_CALLSIGNS)
    nicknames = _validate_identity_pool(doc, "nicknames", 20, forbidden=WW1_MODERN_CALLSIGNS)
    if "callsigns" in doc and set(doc["callsigns"]) != set(nicknames):
        _fail("identity callsigns must mirror period nicknames")
    for list_key, minimum in (
        ("skin_tones", 4),
        ("ages", 2),
        ("builds", 2),
        ("facial_hair", 2),
        ("uniform_palettes", 4),
        ("helmet_variants", 2),
    ):
        _validate_identity_pool(doc, list_key, minimum)
    look = _require_mapping(doc.get("look"), "identity look")
    if set(look) != {"skin_tones", "ages", "builds", "facial_hair"}:
        _fail("identity look must define skin_tones, ages, builds and facial_hair")
    for look_key, top_key, minimum in (
        ("skin_tones", "skin_tones", 4),
        ("ages", "ages", 2),
        ("builds", "builds", 2),
        ("facial_hair", "facial_hair", 2),
    ):
        pool = look.get(look_key)
        if (
            not isinstance(pool, list)
            or len(pool) < minimum
            or len(set(pool)) != len(pool)
            or any(not isinstance(value, str) or not value.strip() for value in pool)
        ):
            _fail(f"identity look.{look_key} must contain at least {minimum} unique strings")
        if list(doc.get(top_key, [])) != pool:
            _fail(f"identity {top_key} must mirror look.{look_key}")
    visual = _require_mapping(doc.get("visual_identity"), "identity visual_identity")
    if set(visual) != set(IDENTITY_VISUAL_SIDES):
        _fail("identity visual_identity must map both ww1 sides")
    for side, entry in visual.items():
        side_entry = _require_mapping(entry, f"identity visual_identity[{side}]")
        if set(side_entry) != {"uniform", "headgear", "palette", "insignia", "tier_trim"}:
            _fail(f"identity visual_identity[{side}] must define uniform/headgear/palette/insignia/tier_trim")
        for key in ("uniform", "headgear", "palette", "insignia"):
            if not isinstance(side_entry.get(key), str) or not side_entry[key].strip():
                _fail(f"identity visual_identity[{side}].{key} must be non-empty")
        trim = _require_mapping(
            side_entry.get("tier_trim"), f"identity visual_identity[{side}].tier_trim"
        )
        if set(trim) != {"issue", "veteran", "signature"}:
            _fail(f"identity visual_identity[{side}].tier_trim must cover issue/veteran/signature")
        for tier_key, value in trim.items():
            if not isinstance(value, str) or not value.strip():
                _fail(f"identity visual_identity[{side}].tier_trim[{tier_key}] must be non-empty")
    if "legacy_transitional_fields" in doc:
        legacy = _require_list(
            doc.get("legacy_transitional_fields"), "identity legacy_transitional_fields"
        )
        if any(not isinstance(value, str) or not value.strip() for value in legacy):
            _fail("identity legacy_transitional_fields entries must be non-empty strings")
        if len(set(legacy)) != len(legacy):
            _fail("identity legacy_transitional_fields contains duplicates")
    origins = _require_mapping(doc.get("origins"), "identity origins")
    if len(origins) < 10:
        _fail("identity origins must define at least 10 entries")
    for origin_id, entry in origins.items():
        origin = _require_mapping(entry, f"identity origin {origin_id}")
        _require_str(origin, "label", f"identity origin {origin_id}")
        _require_str(origin, "background", f"identity origin {origin_id}")
    skin_colors = _require_mapping(doc.get("skin_tone_colors"), "identity skin_tone_colors")
    if set(skin_colors) != set(doc["skin_tones"]):
        _fail("identity skin_tone_colors must match skin_tones")
    palette_colors = _require_mapping(
        doc.get("uniform_palette_colors"), "identity uniform_palette_colors"
    )
    if set(palette_colors) != set(doc["uniform_palettes"]):
        _fail("identity uniform_palette_colors must match uniform_palettes")
    for color_key, color_name in (("skin_tone_colors", "skin"), ("uniform_palette_colors", "palette")):
        for name, color in doc[color_key].items():
            if (
                not isinstance(color, list)
                or len(color) != 3
                or any(
                    isinstance(channel, bool)
                    or not isinstance(channel, (int, float))
                    or not 0.0 <= float(channel) <= 1.0
                    for channel in color
                )
            ):
                _fail(f"identity {color_key}[{name}] must be an RGB triple in [0, 1]")
    helmet_labels = _require_mapping(doc.get("helmet_labels"), "identity helmet_labels")
    if set(helmet_labels) != set(doc["helmet_variants"]):
        _fail("identity helmet_labels must match helmet_variants")
    for variant, label in helmet_labels.items():
        if not isinstance(label, str) or not label.strip():
            _fail(f"identity helmet label for {variant!r} must be non-empty")
    class_gear = _require_mapping(doc.get("class_gear_variants"), "identity class_gear_variants")
    gear_labels = _require_mapping(doc.get("gear_labels"), "identity gear_labels")
    if set(class_gear) != set(CLASS_CAPACITIES):
        _fail("identity class_gear_variants must cover all four class slots")
    for class_type, variants in class_gear.items():
        _require_list(variants, f"identity class_gear_variants[{class_type}]")
        if len(variants) < 2:
            _fail(f"identity class_gear_variants[{class_type}] needs at least 2 variants")
        for variant in variants:
            if variant not in gear_labels:
                _fail(f"identity gear variant {variant!r} has no label")
    for key, expected in (
        ("class_model_variants", CLASS_CAPACITIES),
        ("class_role_titles", CLASS_CAPACITIES),
        ("class_accents", CLASS_CAPACITIES),
    ):
        table = _require_mapping(doc.get(key), f"identity {key}")
        if set(table) != set(expected):
            _fail(f"identity {key} must cover all four class slots")
    for class_type, model_variant in doc["class_model_variants"].items():
        if not isinstance(model_variant, str) or not model_variant.strip():
            _fail(f"identity class_model_variants[{class_type}] must be non-empty")
    for class_type, title in doc["class_role_titles"].items():
        if not isinstance(title, str) or not title.strip():
            _fail(f"identity class_role_titles[{class_type}] must be non-empty")
    for class_type, accent in doc["class_accents"].items():
        if (
            not isinstance(accent, list)
            or len(accent) != 3
            or any(
                isinstance(channel, bool)
                or not isinstance(channel, (int, float))
                or not 0.0 <= float(channel) <= 1.0
                for channel in accent
            )
        ):
            _fail(f"identity class_accents[{class_type}] must be an RGB triple in [0, 1]")


def validate_ww1_active_orders(
    orders: Any,
    missions: Any,
    sector: Any,
    roles: Any,
) -> None:
    """Validate the active mission/order templates against WW1 sector and raw missions."""
    order_map = _require_mapping(orders, "active missions")
    raw_map = _require_mapping(
        _require_mapping(missions, "ww1 missions").get("missions"), "ww1 missions map"
    )
    sector_map = _require_mapping(sector, "sector")
    roles_map = _require_mapping(roles, "roles")
    if set(order_map) != set(raw_map):
        _fail("active mission orders must map exactly to the WW1 raw missions")
    for mission_id, raw_order in order_map.items():
        order = _require_mapping(raw_order, f"active mission {mission_id}")
        raw_mission = _require_mapping(raw_map[mission_id], f"ww1 mission {mission_id}")
        if order.get("id") != mission_id:
            _fail(f"active mission {mission_id} id must match key")
        if order.get("era") != "ww1":
            _fail(f"active mission {mission_id} era must be ww1")
        if order.get("sector_id") != sector_map.get("id"):
            _fail(f"active mission {mission_id} must bind shared sector {sector_map.get('id')!r}")
        if order.get("map_id") != sector_map.get("map_id"):
            _fail(f"active mission {mission_id} must bind sector map_id")
        if order.get("site_id") != sector_map.get("id"):
            _fail(f"active mission {mission_id} must bind sector pocket site")
        if order.get("ww1_mission_id") != raw_mission.get("id"):
            _fail(f"active mission {mission_id} must reference its raw WW1 mission")
        if order.get("kind") != raw_mission.get("kind"):
            _fail(f"active mission {mission_id} kind must match raw mission kind")
        if order.get("side_selectable") is not True:
            _fail(f"active mission {mission_id} must be side_selectable")
        sides = _require_list(order.get("player_sides"), f"active mission {mission_id} player_sides")
        if set(sides) != set(SIDES) or len(sides) != len(SIDES):
            _fail(f"active mission {mission_id} player_sides must list both sides")
        if order.get("anchor_side") != sector_map.get("anchor_side"):
            _fail(f"active mission {mission_id} anchor_side must match sector anchor_side")
        template = _require_list(order.get("objective_template"), f"active mission {mission_id} objective_template")
        if not 4 <= len(template) <= 8:
            _fail(f"active mission {mission_id} objective_template must have 4-8 entries")
        if template[-1] != "extract":
            _fail(f"active mission {mission_id} objective_template must end with extract")
        if any(not isinstance(kind, str) or not kind.strip() for kind in template):
            _fail(f"active mission {mission_id} objective template kinds must be strings")
        descriptions = _require_list(
            order.get("objective_descriptions"), f"active mission {mission_id} objective_descriptions"
        )
        if len(descriptions) != len(template):
            _fail(f"active mission {mission_id} objective_descriptions must match template")
        optional_indices = order.get("optional_objective_indices", [])
        if not isinstance(optional_indices, list):
            _fail(f"active mission {mission_id} optional_objective_indices must be a list")
        for index in optional_indices:
            if isinstance(index, bool) or not isinstance(index, int) or not 0 <= index < len(template) - 1:
                _fail(f"active mission {mission_id} has invalid optional objective index")
        enemy_by_side = _require_mapping(
            order.get("enemy_ids_by_player_side"),
            f"active mission {mission_id} enemy_ids_by_player_side",
        )
        if set(enemy_by_side) != set(SIDES):
            _fail(f"active mission {mission_id} enemy_ids_by_player_side must map both sides")
        for player_side, enemy_ids in enemy_by_side.items():
            ids = _require_list(enemy_ids, f"active mission {mission_id} enemy_ids[{player_side}]")
            if not ids or any(not isinstance(enemy_id, str) or not enemy_id.strip() for enemy_id in ids):
                _fail(f"active mission {mission_id} enemy_ids[{player_side}] must be non-empty strings")
        default_enemies = _require_list(order.get("enemy_ids"), f"active mission {mission_id} enemy_ids")
        if default_enemies != enemy_by_side.get(order.get("anchor_side")):
            _fail(f"active mission {mission_id} default enemy_ids must equal the anchor side opponent pool")
        if not roles_map.get("roles"):
            _fail("roles map must not be empty")


def load_ww1_identity(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = _load_json("identity_ww1.json", data_dir)
    validate_ww1_identity(data)
    return data


def load_ww1_sector(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = _load_json("sector_ancre_juniper.json", data_dir)
    validate_ww1_sector(data)
    return data


def load_ww1_roles(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = _load_json("roles_ww1.json", data_dir)
    validate_ww1_roles(data)
    return data


def load_ww1_missions(
    data_dir: Optional[Path] = None,
    *,
    sector: Optional[Mapping[str, Any]] = None,
    roles: Optional[Mapping[str, Any]] = None,
) -> Dict[str, Any]:
    data = _load_json("missions_ww1.json", data_dir)
    validate_ww1_missions(data, sector=sector, roles=roles)
    return data


def load_all_ww1_content(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    sector = load_ww1_sector(data_dir)
    roles = load_ww1_roles(data_dir)
    missions = load_ww1_missions(data_dir, sector=sector, roles=roles)
    identity = load_ww1_identity(data_dir)
    return {"sector": sector, "roles": roles, "missions": missions, "identity": identity}
