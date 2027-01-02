"""Additive WW1 content loaders and strict validators (stdlib only)."""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, Iterable, List, Mapping, Optional, Sequence, Set, Tuple

DATA_DIR = Path(__file__).resolve().parents[2] / "data" / "eras" / "ww1"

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

KIT_SCHEMA = "janus-era-kit-v1"
KIT_PATTERNS_SCHEMA = "janus-kit-patterns-v1"
KIT_PATTERNS_PATH = DATA_DIR.parent.parent / "kit_patterns.json"
KIT_CAPABILITY_IDS = (
    "assault",
    "overwatch",
    "precision",
    "breach",
    "recon",
    "signal",
    "aid",
    "melee",
    "reach",
    "shield",
    "formation",
    "armor",
    "stealth",
    "supply",
)
KIT_MOD_FAMILY_IDS = ("sight", "grip", "load", "care", "field", "signal")
KIT_PATTERN_IDS = (
    "line",
    "marksman",
    "heavy",
    "skirmisher",
    "sapper",
    "signaller",
    "medic",
    "shield_anchor",
    "reach",
    "duelist",
)
KIT_WW1_PATTERNS = (
    "line",
    "marksman",
    "heavy",
    "skirmisher",
    "sapper",
    "signaller",
    "medic",
    "duelist",
)
KIT_CREW_TASK_IDS = (
    "hold_lane",
    "assault_point",
    "pick_target",
    "breach_obstacle",
    "scout_route",
    "call_support",
    "treat_casualty",
    "break_formation",
    "resupply",
)
KIT_WW1_CREW_TASKS = (
    "hold_lane",
    "assault_point",
    "pick_target",
    "breach_obstacle",
    "scout_route",
    "call_support",
    "treat_casualty",
    "resupply",
)
KIT_TIERS = ("issue", "veteran", "signature")
KIT_GENERIC_SOURCES = ("baseline", "field_store", "prop", "aid_post")
KIT_BLACK_POWDER_POLICIES = ("none", "siege_only", "issue")
KIT_ITEM_KINDS = ("weapon", "gear", "upgrade", "protection")
KIT_SLOT_ROLES = ("main", "offhand", "protection", "utility", "upgrade")
KIT_MANIFEST_FIELDS = (
    "schema",
    "era_id",
    "sides",
    "default_side",
    "tier_labels",
    "balance_policy",
    "black_powder",
    "supported_patterns",
    "pattern_fallbacks",
    "pattern_bindings",
    "items",
    "mod_bindings",
    "crew_tasks",
    "trait_domains",
    "visual_identity",
)
SHARED_TRAIT_DOMAINS = {
    "steady_nerves": ("overwatch", "precision"),
    "keen_eye": ("precision", "recon"),
    "strong_back": ("armor", "supply"),
    "quick_hands": ("melee", "supply"),
    "iron_gut": ("formation", "overwatch", "shield"),
    "field_wise": ("breach", "recon", "stealth"),
    "gentle_hands": ("aid",),
    "stretcher_bearer": ("aid",),
    "swift_step": ("assault", "stealth"),
    "short_sighted": ("precision", "recon"),
    "hard_of_hearing": ("recon", "signal"),
    "game_leg": ("assault", "stealth"),
    "by_the_book": ("assault", "overwatch"),
    "green": ("formation", "overwatch"),
    "shaky_hands": ("melee", "precision"),
    "loud_footed": ("recon", "stealth"),
}
DEED_IDS = (
    "took_strongpoint",
    "bombed_dugout",
    "held_the_line",
    "repelled_the_wave",
    "stopped_the_patrol",
    "recovered_orders",
    "reported_lanes",
    "hard_extraction",
    "wire_under_fire",
    "brought_home",
    "flawless_hold",
    "saved_ally",
    "no_one_left_behind",
)
SCALING_KEYS = ("1", "2", "3", "4", "5", "6", "7")
SCALING_FIELDS = (
    "wave_mult",
    "active_lanes",
    "lane_power_mult",
    "defender_mult",
    "frontage",
    "extra_parallel_sites",
)
MISSION_TOP_LEVEL_FIELDS = (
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
    "extraction_anchor",
    "objectives",
    "barrage",
    "phase_plan",
    "base_fee",
    "hard_fee",
    "optional_bonus",
    "optional_label",
    "risk",
    "intel",
    "hard_intel",
    "hard_modifiers",
    "player_scaling",
    "crew_tasks",
    "lanes",
    "field_stores",
    "support_calls",
    "withdraw",
    "deed_events",
)
HARD_MODIFIER_EFFECT_KEYS = (
    "wire_north_gap",
    "barrage_lift_offset_seconds",
    "garrison_bonus",
    "relief_seconds_delta",
    "patrol_size_delta",
)
DEED_EVENT_KEYS = (
    "capture_strongpoint",
    "bomb_dugout",
    "optional_objective",
    "hard_extraction",
    "wire_under_fire",
    "extracted_downed",
    "revive_ally",
    "all_extracted",
    "hold_objectives",
    "repel_wave",
    "stop_patrol",
    "flawless_hold",
)
SUPPORT_CALL_FIELDS = (
    "id",
    "label",
    "task_id",
    "caps",
    "threshold",
    "fast_seconds",
    "generic_seconds",
    "generic_source",
    "cooldown_seconds",
)
WITHDRAW_FIELDS = ("team_relief", "abandon_down", "disconnect_freeze", "late_join_rejected")
FIELD_STORE_SIDE_SELECTORS = ("own", "enemy")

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


def _validate_sector_lanes_and_anchors(
    sector: Mapping[str, Any],
    nodes_by_role_side: Mapping[Tuple[str, str], Mapping[str, Any]],
    lanes_by_role_side: Mapping[Tuple[str, str], Mapping[str, Any]],
) -> None:
    lane_entries = _require_list(sector.get("lanes"), "sector lanes")
    if len(lane_entries) < 3 or len(lane_entries) > 4:
        _fail("sector lanes must define 3-4 lanes")
    seen_lane_ids: Set[str] = set()
    for index, raw in enumerate(lane_entries):
        lane = _require_mapping(raw, f"sector lanes[{index}]")
        if set(lane.keys()) != {"id", "kind", "anchor_role", "spawn_lane_role", "base_weight"}:
            _fail(f"sector lanes[{index}] has invalid fields")
        lane_id = _require_str(lane, "id", f"sector lanes[{index}]")
        if lane_id in seen_lane_ids:
            _fail(f"sector lanes duplicate id {lane_id!r}")
        seen_lane_ids.add(lane_id)
        _require_allowed(lane.get("kind"), LANE_KINDS, f"sector lane {lane_id} kind")
        anchor_role = _require_str(lane, "anchor_role", f"sector lane {lane_id}")
        spawn_lane_role = _require_str(lane, "spawn_lane_role", f"sector lane {lane_id}")
        for side in SIDES:
            if (anchor_role, side) not in nodes_by_role_side:
                _fail(f"sector lane {lane_id} anchor role {anchor_role!r} missing for {side!r}")
            if (spawn_lane_role, side) not in lanes_by_role_side:
                _fail(f"sector lane {lane_id} spawn lane role {spawn_lane_role!r} missing for {side!r}")
        weight = _require_number(lane, "base_weight", f"sector lane {lane_id}")
        assert weight is not None
        if weight <= 0.0 or weight > 1.0:
            _fail(f"sector lane {lane_id} base_weight out of range")
    anchor_entries = _require_list(sector.get("work_anchors"), "sector work_anchors")
    seen_anchor_ids: Set[str] = set()
    for index, raw in enumerate(anchor_entries):
        anchor = _require_mapping(raw, f"sector work_anchors[{index}]")
        if set(anchor.keys()) != {"id", "kind", "anchor_role"}:
            _fail(f"sector work_anchors[{index}] has invalid fields")
        anchor_id = _require_str(anchor, "id", f"sector work_anchors[{index}]")
        if anchor_id in seen_anchor_ids:
            _fail(f"sector work_anchors duplicate id {anchor_id!r}")
        seen_anchor_ids.add(anchor_id)
        _require_allowed(
            anchor.get("kind"),
            ("field_store", "prop", "aid_post"),
            f"sector work anchor {anchor_id} kind",
        )
        anchor_role = _require_str(anchor, "anchor_role", f"sector work anchor {anchor_id}")
        for side in SIDES:
            if (anchor_role, side) not in nodes_by_role_side:
                _fail(f"sector work anchor {anchor_id} role {anchor_role!r} missing for {side!r}")


def validate_ww1_sector(data: Any) -> None:
    sector = _require_mapping(data, "sector")
    allowed_top = {
        "schema",
        "id",
        "map_id",
        "label",
        "era",
        "anchor_side",
        "sides",
        "sector_size_m",
        "frontage_m",
        "depth_m",
        "nominal_pocket_m",
        "trench_nodes",
        "trench_links",
        "wire_belts",
        "dugouts",
        "spawn_lanes",
        "crater_lanes",
        "landmarks",
        "lanes",
        "work_anchors",
    }
    extra_top = sorted(str(key) for key in set(sector.keys()) - allowed_top)
    if extra_top:
        _fail(f"sector has unknown field(s): {extra_top}")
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
    _validate_sector_lanes_and_anchors(sector, nodes_by_role_side, lanes_by_role_side)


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


def _default_kit_patterns_doc() -> Dict[str, Any]:
    if not KIT_PATTERNS_PATH.is_file():
        raise WW1MissingFileError(f"Shared kit patterns file not found: {KIT_PATTERNS_PATH}")
    try:
        data = json.loads(KIT_PATTERNS_PATH.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise WW1ContentError(f"Invalid JSON in {KIT_PATTERNS_PATH}: {exc}") from exc
    if not isinstance(data, dict):
        raise WW1ValidationError("kit_patterns.json must be an object")
    return data


def _kit_pattern_defs(patterns: Mapping[str, Any]) -> Dict[str, Dict[str, Any]]:
    if patterns.get("schema") != KIT_PATTERNS_SCHEMA:
        _fail("kit patterns schema must be janus-kit-patterns-v1")
    raw = patterns.get("patterns")
    if not isinstance(raw, dict):
        _fail("kit patterns missing patterns map")
    return {str(key): dict(value) for key, value in raw.items() if isinstance(value, dict)}


def _kit_core_met(definition: Mapping[str, Any], caps: Mapping[str, int]) -> bool:
    core_caps = definition.get("core_caps")
    if not isinstance(core_caps, dict) or not core_caps:
        return False
    for cap, minimum in core_caps.items():
        if int(caps.get(cap, 0)) < int(minimum):
            return False
    core_any = definition.get("core_any", [])
    if isinstance(core_any, list) and core_any:
        if not any(
            isinstance(alternative, dict)
            and all(int(caps.get(cap, 0)) >= int(minimum) for cap, minimum in alternative.items())
            for alternative in core_any
        ):
            return False
    return True


def _kit_tier_caps(item_ids: Iterable[str], items: Mapping[str, Mapping[str, Any]]) -> Dict[str, int]:
    totals: Dict[str, int] = {}
    for item_id in item_ids:
        item = items[item_id]
        caps = item.get("capabilities", {})
        if not isinstance(caps, dict):
            continue
        for cap, rating in caps.items():
            totals[str(cap)] = totals.get(str(cap), 0) + int(rating)
    return {cap: min(6, max(0, totals.get(cap, 0))) for cap in KIT_CAPABILITY_IDS}


def _validate_kit_item(item_id: str, item: Any, era_id: str, sides: Sequence[str], weapons: Optional[Mapping[str, Any]]) -> Dict[str, Any]:
    entry = _require_mapping(item, f"kit item {item_id}")
    allowed_fields = {
        "label",
        "sides",
        "era_id",
        "kind",
        "capabilities",
        "slot_role",
        "weapon_id",
        "asset_ref",
        "firearm",
    }
    required = {"label", "sides", "era_id", "kind", "capabilities", "slot_role"}
    extra = sorted(set(entry.keys()) - allowed_fields)
    if extra:
        _fail(f"kit item {item_id} has unknown field(s): {extra}")
    missing = [field for field in required if field not in entry]
    if missing:
        _fail(f"kit item {item_id} missing field(s): {missing}")
    _require_str(entry, "label", f"kit item {item_id}")
    if entry.get("era_id") != era_id:
        _fail(f"kit item {item_id} cross-era {entry.get('era_id')!r} != {era_id!r}")
    item_sides = _require_list(entry.get("sides"), f"kit item {item_id} sides")
    if not item_sides or len(set(item_sides)) != len(item_sides):
        _fail(f"kit item {item_id} sides must be a non-empty unique list")
    for side in item_sides:
        _require_allowed(side, sides, f"kit item {item_id} side")
    _require_allowed(entry.get("kind"), KIT_ITEM_KINDS, f"kit item {item_id} kind")
    _require_allowed(entry.get("slot_role"), KIT_SLOT_ROLES, f"kit item {item_id} slot_role")
    caps = _require_mapping(entry.get("capabilities"), f"kit item {item_id} capabilities")
    if not caps:
        _fail(f"kit item {item_id} capabilities must be non-empty")
    for cap, rating in caps.items():
        if cap not in KIT_CAPABILITY_IDS:
            _fail(f"kit item {item_id} unknown capability {cap!r}")
        if isinstance(rating, bool) or not isinstance(rating, int) or not 0 <= rating <= 6:
            _fail(f"kit item {item_id} capability {cap} rating must be 0..6")
    if "firearm" in entry and not isinstance(entry.get("firearm"), bool):
        _fail(f"kit item {item_id} firearm must be boolean")
    if "weapon_id" in entry:
        weapon_id = _require_str(entry, "weapon_id", f"kit item {item_id}")
        if weapons is not None and weapon_id not in weapons:
            _fail(f"kit item {item_id} references unknown weapon id {weapon_id!r}")
    if "asset_ref" in entry:
        asset_ref = _require_str(entry, "asset_ref", f"kit item {item_id}")
        if not asset_ref.startswith("res://"):
            _fail(f"kit item {item_id} asset_ref must be a res:// path")
    return entry


def validate_ww1_kit(
    data: Any,
    *,
    patterns: Optional[Mapping[str, Any]] = None,
    weapons: Optional[Mapping[str, Any]] = None,
) -> None:
    kit = _require_mapping(data, "kit_ww1")
    extra = sorted(set(kit.keys()) - set(KIT_MANIFEST_FIELDS))
    if extra:
        _fail(f"kit_ww1 has unknown field(s): {extra}")
    missing = [field for field in KIT_MANIFEST_FIELDS if field not in kit]
    if missing:
        _fail(f"kit_ww1 missing field(s): {missing}")
    if kit.get("schema") != KIT_SCHEMA:
        _fail(f"kit_ww1 schema must be {KIT_SCHEMA!r}")
    if kit.get("era_id") != "ww1":
        _fail("kit_ww1 era_id must be ww1")
    sides = _require_list(kit.get("sides"), "kit_ww1 sides")
    if len(sides) != len(SIDES) or set(sides) != set(SIDES):
        _fail("kit_ww1 sides must list both ww1 sides")
    if kit.get("default_side") != ANCHOR_SIDE:
        _fail("kit_ww1 default_side must be british_commonwealth")
    if kit.get("black_powder") != "issue":
        _fail("kit_ww1 black_powder must be issue")
    tier_labels = _require_mapping(kit.get("tier_labels"), "kit_ww1 tier_labels")
    if set(tier_labels) != set(KIT_TIERS):
        _fail("kit_ww1 tier_labels must cover issue/veteran/signature")
    for tier in KIT_TIERS:
        _require_str(tier_labels, tier, "kit_ww1 tier_labels")
    balance = _require_mapping(kit.get("balance_policy"), "kit_ww1 balance_policy")
    if set(balance) != {"max_tier_total_gain", "max_tier_domain_gain"}:
        _fail("kit_ww1 balance_policy shape invalid")
    total_gain = balance.get("max_tier_total_gain")
    if isinstance(total_gain, bool) or not isinstance(total_gain, (int, float)) or abs(float(total_gain) - 0.2) > 1e-9:
        _fail("kit_ww1 balance_policy max_tier_total_gain must be 0.20")
    if balance.get("max_tier_domain_gain") != 1 or isinstance(balance.get("max_tier_domain_gain"), bool):
        _fail("kit_ww1 balance_policy max_tier_domain_gain must be 1")
    patterns_doc = patterns if patterns is not None else _default_kit_patterns_doc()
    definitions = _kit_pattern_defs(patterns_doc)
    for pattern_id in KIT_PATTERN_IDS:
        if pattern_id not in definitions:
            _fail(f"kit patterns missing definition for {pattern_id!r}")
    mod_families = _require_mapping(patterns_doc.get("mod_families"), "kit patterns mod_families")
    supported = _require_list(kit.get("supported_patterns"), "kit_ww1 supported_patterns")
    if len(supported) != len(set(supported)) or set(supported) != set(KIT_WW1_PATTERNS):
        _fail("kit_ww1 supported_patterns must be the 8 WW1 patterns")
    for pattern_id in supported:
        _require_allowed(pattern_id, KIT_PATTERN_IDS, "kit_ww1 supported pattern")
    fallbacks = _require_mapping(kit.get("pattern_fallbacks"), "kit_ww1 pattern_fallbacks")
    if fallbacks:
        _fail("kit_ww1 pattern_fallbacks must be empty for the WW1 slice")
    items_raw = _require_mapping(kit.get("items"), "kit_ww1 items")
    if not items_raw:
        _fail("kit_ww1 items must be non-empty")
    items: Dict[str, Dict[str, Any]] = {}
    for item_id, raw in items_raw.items():
        items[str(item_id)] = _validate_kit_item(str(item_id), raw, "ww1", SIDES, weapons)
    bindings = _require_mapping(kit.get("pattern_bindings"), "kit_ww1 pattern_bindings")
    if set(bindings) != set(supported):
        _fail("kit_ww1 pattern_bindings must cover exactly supported_patterns")
    for pattern_id in supported:
        binding = _require_mapping(bindings[pattern_id], f"kit binding {pattern_id}")
        if set(binding.keys()) != {"label", "signature", "kits"}:
            _fail(f"kit binding {pattern_id} has invalid fields")
        _require_str(binding, "label", f"kit binding {pattern_id}")
        _require_str(binding, "signature", f"kit binding {pattern_id}")
        kits = _require_mapping(binding.get("kits"), f"kit binding {pattern_id} kits")
        if set(kits) != set(SIDES):
            _fail(f"kit binding {pattern_id} kits must cover both sides")
        definition = definitions[pattern_id]
        for side in SIDES:
            side_kits = _require_mapping(kits[side], f"kit binding {pattern_id} {side}")
            if set(side_kits) != set(KIT_TIERS):
                _fail(f"kit binding {pattern_id} {side} must bind all 3 tiers")
            tier_caps: Dict[str, Dict[str, int]] = {}
            tier_item_lists: Dict[str, List[str]] = {}
            for tier in KIT_TIERS:
                tier_doc = _require_mapping(side_kits[tier], f"kit binding {pattern_id} {side} {tier}")
                if set(tier_doc.keys()) != {"items"}:
                    _fail(f"kit binding {pattern_id} {side} {tier} has invalid fields")
                item_ids = _require_list(tier_doc.get("items"), f"kit binding {pattern_id} {side} {tier} items")
                if not 3 <= len(item_ids) <= 7:
                    _fail(f"kit binding {pattern_id} {side} {tier} must bind 3-7 items")
                if len(set(item_ids)) != len(item_ids):
                    _fail(f"kit binding {pattern_id} {side} {tier} has duplicate items")
                for item_id in item_ids:
                    if not isinstance(item_id, str) or item_id not in items:
                        _fail(f"kit binding {pattern_id} {side} {tier} unknown item {item_id!r}")
                    item = items[item_id]
                    if item["era_id"] != "ww1":
                        _fail(f"kit binding {pattern_id} {side} {tier} cross-era item {item_id}")
                    if side not in item["sides"]:
                        _fail(f"kit binding {pattern_id} {side} {tier} wrong-side item {item_id}")
                caps = _kit_tier_caps(item_ids, items)
                if not _kit_core_met(definition, caps):
                    _fail(f"kit binding {pattern_id} {side} {tier} fails pattern core contract")
                tier_caps[tier] = caps
                tier_item_lists[tier] = list(item_ids)
            issue_items = set(tier_item_lists["issue"])
            vet_items = set(tier_item_lists["veteran"])
            sig_items = set(tier_item_lists["signature"])
            if any(items[item_id]["kind"] == "upgrade" for item_id in issue_items):
                _fail(f"kit binding {pattern_id} {side} issue tier must not include upgrades")
            if not (issue_items < vet_items < sig_items):
                _fail(f"kit binding {pattern_id} {side} tiers must add upgrades monotonically")
            if len(vet_items - issue_items) != 1 or len(sig_items - vet_items) != 1:
                _fail(f"kit binding {pattern_id} {side} must add one upgrade per tier step")
            for extra_id in (vet_items - issue_items) | (sig_items - vet_items):
                upgrade = items[extra_id]
                if upgrade["kind"] != "upgrade":
                    _fail(f"kit binding {pattern_id} {side} tier addition {extra_id} must be an upgrade item")
                ratings = list(upgrade["capabilities"].values())
                if len(ratings) != 1 or ratings[0] != 1:
                    _fail(f"kit binding {pattern_id} {side} upgrade {extra_id} must add +1 to one capability")
            issue_caps = tier_caps["issue"]
            for tier in ("veteran", "signature"):
                tier_cap = tier_caps[tier]
                issue_total = sum(issue_caps.values())
                tier_total = sum(tier_cap.values())
                if tier_total > issue_total * 1.2 + 1e-9:
                    _fail(f"kit binding {pattern_id} {side} {tier} exceeds tier total gain cap")
                for cap in KIT_CAPABILITY_IDS:
                    delta = tier_cap[cap] - issue_caps[cap]
                    if delta < 0:
                        _fail(f"kit binding {pattern_id} {side} {tier} regresses {cap}")
                    if delta > 1:
                        _fail(f"kit binding {pattern_id} {side} {tier} exceeds +1 on {cap}")
            for cap in KIT_CAPABILITY_IDS:
                if tier_caps["signature"][cap] < tier_caps["veteran"][cap]:
                    _fail(f"kit binding {pattern_id} {side} signature regresses below veteran on {cap}")
    mod_bindings = _require_mapping(kit.get("mod_bindings"), "kit_ww1 mod_bindings")
    if set(mod_bindings) != set(KIT_MOD_FAMILY_IDS):
        _fail("kit_ww1 mod_bindings must cover all 6 families")
    for family_id, raw in mod_bindings.items():
        binding = _require_mapping(raw, f"kit mod binding {family_id}")
        if set(binding.keys()) != {"label", "visual", "summary"}:
            _fail(f"kit mod binding {family_id} has invalid fields")
        for field in ("label", "visual", "summary"):
            _require_str(binding, field, f"kit mod binding {family_id}")
    trait_domains = _require_list(kit.get("trait_domains"), "kit_ww1 trait_domains")
    if not trait_domains or len(set(trait_domains)) != len(trait_domains):
        _fail("kit_ww1 trait_domains must be a non-empty unique list")
    for cap in trait_domains:
        _require_allowed(cap, KIT_CAPABILITY_IDS, "kit_ww1 trait_domain")
    domain_set = set(str(cap) for cap in trait_domains)
    for pattern_id in supported:
        for cap in definitions[pattern_id].get("core_caps", {}):
            if cap not in domain_set:
                _fail(f"kit_ww1 pattern {pattern_id} core capability {cap!r} missing from trait_domains")
    for item_id, item in items.items():
        for cap, rating in item["capabilities"].items():
            if int(rating) > 0 and cap not in domain_set:
                _fail(f"kit_ww1 item {item_id} capability {cap!r} missing from trait_domains")
    for family_id in KIT_MOD_FAMILY_IDS:
        family = _require_mapping(mod_families.get(family_id), f"kit mod family {family_id}")
        modifiers = _require_mapping(family.get("modifiers"), f"kit mod family {family_id} modifiers")
        if not (set(modifiers) & domain_set):
            _fail(f"kit_ww1 mod family {family_id} has no hook in trait_domains")
    for trait_id, domains in SHARED_TRAIT_DOMAINS.items():
        if not (set(domains) & domain_set):
            _fail(f"kit_ww1 trait {trait_id} has no hook in trait_domains")
    tasks = _require_list(kit.get("crew_tasks"), "kit_ww1 crew_tasks")
    if len(tasks) != len(KIT_WW1_CREW_TASKS):
        _fail("kit_ww1 crew_tasks must define 8 tasks")
    seen_tasks: Set[str] = set()
    for index, raw in enumerate(tasks):
        task = _require_mapping(raw, f"kit_ww1 crew_tasks[{index}]")
        required = {
            "id",
            "label",
            "caps",
            "threshold",
            "fast_seconds",
            "generic_seconds",
            "generic_source",
            "optional",
        }
        if set(task.keys()) != required:
            _fail(f"kit_ww1 crew_tasks[{index}] has invalid fields")
        task_id = _require_str(task, "id", f"kit_ww1 crew_tasks[{index}]")
        if task_id not in KIT_CREW_TASK_IDS or task_id in seen_tasks:
            _fail(f"kit_ww1 crew_tasks invalid or duplicate id {task_id!r}")
        seen_tasks.add(task_id)
        _require_str(task, "label", f"kit_ww1 crew task {task_id}")
        caps = _require_list(task.get("caps"), f"kit_ww1 crew task {task_id} caps")
        if not caps or len(set(caps)) != len(caps):
            _fail(f"kit_ww1 crew task {task_id} caps invalid")
        for cap in caps:
            _require_allowed(cap, KIT_CAPABILITY_IDS, f"kit_ww1 crew task {task_id} cap")
        if not (set(caps) & domain_set):
            _fail(f"kit_ww1 crew task {task_id} has no hook in trait_domains")
        threshold = _require_number(task, "threshold", f"kit_ww1 crew task {task_id}")
        fast = _require_number(task, "fast_seconds", f"kit_ww1 crew task {task_id}")
        generic = _require_number(task, "generic_seconds", f"kit_ww1 crew task {task_id}")
        assert threshold is not None and fast is not None and generic is not None
        if threshold <= 0.0 or threshold > 6.0:
            _fail(f"kit_ww1 crew task {task_id} threshold out of range")
        if fast <= 0.0 or generic <= fast:
            _fail(f"kit_ww1 crew task {task_id} generic_seconds must exceed fast_seconds")
        _require_allowed(
            task.get("generic_source"),
            KIT_GENERIC_SOURCES,
            f"kit_ww1 crew task {task_id} generic_source",
        )
        optional = task.get("optional")
        if not isinstance(optional, bool):
            _fail(f"kit_ww1 crew task {task_id} optional must be boolean")
        if task_id == "treat_casualty" and not optional:
            _fail("kit_ww1 treat_casualty must be optional; revive is never required")
        if not optional and task.get("generic_source") == "aid_post":
            _fail(f"kit_ww1 required crew task {task_id} cannot rely only on aid_post")
    if seen_tasks != set(KIT_WW1_CREW_TASKS):
        _fail("kit_ww1 crew_tasks must be the 8 WW1 tasks")
    visual = _require_mapping(kit.get("visual_identity"), "kit_ww1 visual_identity")
    if set(visual) != set(SIDES):
        _fail("kit_ww1 visual_identity must cover both sides")
    for side in SIDES:
        side_visual = _require_mapping(visual[side], f"kit_ww1 visual_identity[{side}]")
        if set(side_visual.keys()) != {"uniform", "headgear", "palette", "insignia", "tier_trim"}:
            _fail(f"kit_ww1 visual_identity[{side}] has invalid fields")
        for field in ("uniform", "headgear", "palette", "insignia"):
            _require_str(side_visual, field, f"kit_ww1 visual_identity[{side}]")
        trim = _require_mapping(side_visual.get("tier_trim"), f"kit_ww1 visual_identity[{side}] tier_trim")
        if set(trim) != set(KIT_TIERS):
            _fail(f"kit_ww1 visual_identity[{side}] tier_trim must cover all tiers")
        for tier in KIT_TIERS:
            _require_str(trim, tier, f"kit_ww1 visual_identity[{side}] tier_trim")


def load_ww1_kit(
    data_dir: Optional[Path] = None,
    *,
    patterns: Optional[Mapping[str, Any]] = None,
    weapons: Optional[Mapping[str, Any]] = None,
) -> Dict[str, Any]:
    data = _load_json("kit_ww1.json", data_dir)
    if patterns is None:
        patterns_doc = _default_kit_patterns_doc()
    else:
        patterns_doc = patterns
    if weapons is None:
        weapons_path = (Path(data_dir) if data_dir is not None else DATA_DIR).parent / "weapons.json"
        if weapons_path.is_file():
            weapons_doc = json.loads(weapons_path.read_text(encoding="utf-8"))
        else:
            weapons_doc = None
    else:
        weapons_doc = weapons
    validate_ww1_kit(data, patterns=patterns_doc, weapons=weapons_doc)
    return data


def _validate_mission_contract(label: str, mission: Mapping[str, Any]) -> None:
    base_fee = _require_int(mission, "base_fee", label)
    hard_fee = _require_int(mission, "hard_fee", label)
    optional_bonus = _require_int(mission, "optional_bonus", label)
    if base_fee <= 0 or hard_fee < base_fee or optional_bonus < 0:
        _fail(f"{label} fee/optional terms invalid")
    for field in ("optional_label", "intel", "hard_intel"):
        _require_str(mission, field, label)
    _require_allowed(mission.get("risk"), ("standard", "hard"), f"{label} risk")
    modifiers = _require_list(mission.get("hard_modifiers"), f"{label} hard_modifiers")
    if not modifiers:
        _fail(f"{label} hard_modifiers must be non-empty")
    seen_ids: Set[str] = set()
    for index, raw in enumerate(modifiers):
        modifier = _require_mapping(raw, f"{label} hard_modifiers[{index}]")
        if set(modifier.keys()) != {"id", "label", "effects"}:
            _fail(f"{label} hard_modifiers[{index}] has invalid fields")
        modifier_id = _require_str(modifier, "id", f"{label} hard_modifiers[{index}]")
        if modifier_id in seen_ids:
            _fail(f"{label} hard_modifiers duplicate id {modifier_id!r}")
        seen_ids.add(modifier_id)
        _require_str(modifier, "label", f"{label} hard modifier {modifier_id}")
        effects = _require_mapping(modifier.get("effects"), f"{label} hard modifier {modifier_id} effects")
        if not effects:
            _fail(f"{label} hard modifier {modifier_id} effects must be non-empty")
        for key, value in effects.items():
            if key not in HARD_MODIFIER_EFFECT_KEYS:
                _fail(f"{label} hard modifier {modifier_id} unknown effect {key!r}")
            if key == "wire_north_gap":
                _require_allowed(value, WIRE_GAP_KINDS, f"{label} hard modifier {modifier_id} wire_north_gap")
            elif key in ("garrison_bonus", "patrol_size_delta"):
                if isinstance(value, bool) or not isinstance(value, int) or value < 0:
                    _fail(f"{label} hard modifier {modifier_id} {key} must be a non-negative integer")
            else:
                if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(float(value)):
                    _fail(f"{label} hard modifier {modifier_id} {key} must be numeric")


def _validate_mission_scaling(label: str, scaling: Any, sector: Optional[Mapping[str, Any]]) -> None:
    table = _require_mapping(scaling, f"{label} player_scaling")
    keys = list(table.keys())
    if any(not isinstance(key, str) for key in keys) or set(keys) != set(SCALING_KEYS):
        _fail(f"{label} player_scaling must define exact keys 1..7")
    previous: Optional[Mapping[str, Any]] = None
    sector_lane_count = len(sector.get("lanes", [])) if isinstance(sector, Mapping) else 0
    for key in SCALING_KEYS:
        bracket = _require_mapping(table[key], f"{label} player_scaling[{key}]")
        if set(bracket.keys()) != set(SCALING_FIELDS):
            _fail(f"{label} player_scaling[{key}] has invalid fields")
        for field in ("wave_mult", "lane_power_mult", "defender_mult"):
            value = _require_number(bracket, field, f"{label} player_scaling[{key}]")
            assert value is not None
            if value <= 0.0:
                _fail(f"{label} player_scaling[{key}].{field} must be positive")
        for field in ("active_lanes", "frontage"):
            value = _require_int(bracket, field, f"{label} player_scaling[{key}]")
            if value < 1:
                _fail(f"{label} player_scaling[{key}].{field} out of range")
        extra_sites = _require_int(bracket, "extra_parallel_sites", f"{label} player_scaling[{key}]")
        if extra_sites < 0:
            _fail(f"{label} player_scaling[{key}].extra_parallel_sites out of range")
        if sector_lane_count and int(bracket["active_lanes"]) > sector_lane_count:
            _fail(f"{label} player_scaling[{key}] active_lanes exceeds sector lanes")
        if previous is not None:
            for field in ("wave_mult", "defender_mult"):
                if float(bracket[field]) + 1e-9 < float(previous[field]):
                    _fail(f"{label} player_scaling {field} must be non-decreasing")
            for field in ("active_lanes", "frontage", "extra_parallel_sites"):
                if int(bracket[field]) < int(previous[field]):
                    _fail(f"{label} player_scaling {field} must be non-decreasing")
        previous = bracket


def _validate_mission_crew_tasks(
    label: str,
    mission: Mapping[str, Any],
    kit: Optional[Mapping[str, Any]],
) -> None:
    tasks = _require_list(mission.get("crew_tasks"), f"{label} crew_tasks")
    if len(tasks) != len(KIT_WW1_CREW_TASKS):
        _fail(f"{label} crew_tasks must define 8 tasks")
    parsed: Dict[str, Dict[str, Any]] = {}
    required = {
        "id",
        "label",
        "caps",
        "threshold",
        "fast_seconds",
        "generic_seconds",
        "generic_source",
        "optional",
    }
    for index, raw in enumerate(tasks):
        task = _require_mapping(raw, f"{label} crew_tasks[{index}]")
        if set(task.keys()) != required:
            _fail(f"{label} crew_tasks[{index}] has invalid fields")
        task_id = _require_str(task, "id", f"{label} crew_tasks[{index}]")
        if task_id not in KIT_CREW_TASK_IDS or task_id in parsed:
            _fail(f"{label} crew_tasks invalid or duplicate id {task_id!r}")
        _require_str(task, "label", f"{label} crew task {task_id}")
        caps = _require_list(task.get("caps"), f"{label} crew task {task_id} caps")
        if not caps or len(set(caps)) != len(caps):
            _fail(f"{label} crew task {task_id} caps invalid")
        for cap in caps:
            _require_allowed(cap, KIT_CAPABILITY_IDS, f"{label} crew task {task_id} cap")
        threshold = _require_number(task, "threshold", f"{label} crew task {task_id}")
        fast = _require_number(task, "fast_seconds", f"{label} crew task {task_id}")
        generic = _require_number(task, "generic_seconds", f"{label} crew task {task_id}")
        assert threshold is not None and fast is not None and generic is not None
        if threshold <= 0.0 or threshold > 6.0:
            _fail(f"{label} crew task {task_id} threshold out of range")
        if fast <= 0.0 or generic <= fast:
            _fail(f"{label} crew task {task_id} generic fallback must be slower than fast")
        _require_allowed(
            task.get("generic_source"),
            KIT_GENERIC_SOURCES,
            f"{label} crew task {task_id} generic_source",
        )
        optional = task.get("optional")
        if not isinstance(optional, bool):
            _fail(f"{label} crew task {task_id} optional must be boolean")
        if task_id == "treat_casualty" and not optional:
            _fail(f"{label} treat_casualty must be optional; revive is never required")
        parsed[task_id] = dict(task)
    if set(parsed) != set(KIT_WW1_CREW_TASKS):
        _fail(f"{label} crew_tasks must be the 8 WW1 tasks")
    if kit is not None:
        kit_tasks = {
            str(task.get("id")): dict(task)
            for task in kit.get("crew_tasks", [])
            if isinstance(task, Mapping)
        }
        if set(kit_tasks) != set(parsed):
            _fail(f"{label} crew_tasks must match kit manifest task ids")
        for task_id, task in parsed.items():
            if kit_tasks.get(task_id) != task:
                _fail(f"{label} crew task {task_id} must match kit manifest definition")


def _validate_mission_lanes(
    label: str,
    mission: Mapping[str, Any],
    sector: Optional[Mapping[str, Any]],
) -> None:
    lanes = _require_list(mission.get("lanes"), f"{label} lanes")
    if not 1 <= len(lanes) <= 4:
        _fail(f"{label} lanes must contain 1-4 entries")
    sector_lanes: Dict[str, Mapping[str, Any]] = {}
    if isinstance(sector, Mapping):
        for raw in sector.get("lanes", []):
            if isinstance(raw, Mapping):
                sector_lanes[str(raw.get("id"))] = raw
    seen_ids: Set[str] = set()
    for index, raw in enumerate(lanes):
        lane = _require_mapping(raw, f"{label} lanes[{index}]")
        if set(lane.keys()) != {"lane_id", "weight", "anchor_role"}:
            _fail(f"{label} lanes[{index}] has invalid fields")
        lane_id = _require_str(lane, "lane_id", f"{label} lanes[{index}]")
        if lane_id in seen_ids:
            _fail(f"{label} lanes duplicate lane_id {lane_id!r}")
        seen_ids.add(lane_id)
        weight = _require_number(lane, "weight", f"{label} lane {lane_id}")
        assert weight is not None
        if weight <= 0.0:
            _fail(f"{label} lane {lane_id} weight must be positive")
        anchor_role = _require_str(lane, "anchor_role", f"{label} lane {lane_id}")
        if isinstance(sector, Mapping):
            if lane_id not in sector_lanes:
                _fail(f"{label} lane {lane_id} unknown in sector")
            sector_lane = sector_lanes[lane_id]
            if anchor_role != sector_lane.get("anchor_role"):
                _fail(f"{label} lane {lane_id} anchor_role must match sector lane")
            if abs(weight - float(sector_lane.get("base_weight", 0.0))) > 1e-9:
                _fail(f"{label} lane {lane_id} weight must match sector base_weight")


def _validate_field_store_item_entry(
    label: str,
    entry: Mapping[str, Any],
    kit: Optional[Mapping[str, Any]],
    player_sides: Sequence[str],
    seen_items: Set[str],
) -> None:
    allowed = {"item_id", "uses", "use_seconds", "task_id"}
    required = {"item_id", "uses", "use_seconds"}
    extra = sorted(set(entry.keys()) - allowed)
    if extra:
        _fail(f"{label} has unknown field(s): {extra}")
    missing = [field for field in required if field not in entry]
    if missing:
        _fail(f"{label} missing field(s): {missing}")
    item_id = _require_str(entry, "item_id", label)
    if item_id in seen_items:
        _fail(f"{label} duplicate item_id {item_id!r}")
    seen_items.add(item_id)
    uses = _require_int(entry, "uses", label)
    if uses < 1:
        _fail(f"{label} uses must be >= 1")
    use_seconds = _require_number(entry, "use_seconds", label)
    assert use_seconds is not None
    if use_seconds <= 0.0:
        _fail(f"{label} use_seconds must be positive")
    if "task_id" in entry:
        _require_allowed(entry.get("task_id"), KIT_CREW_TASK_IDS, f"{label} task_id")
    if kit is not None:
        kit_items = kit.get("items", {})
        item = kit_items.get(item_id) if isinstance(kit_items, Mapping) else None
        if not isinstance(item, Mapping):
            _fail(f"{label} references unknown or cross-era item {item_id!r}")
        if item.get("era_id") != kit.get("era_id"):
            _fail(f"{label} item {item_id} cross-era")
        item_sides = item.get("sides", [])
        for side in player_sides:
            if side not in item_sides:
                _fail(f"{label} item {item_id} wrong-side for {side!r}")


def _validate_mission_field_stores(
    label: str,
    mission: Mapping[str, Any],
    kit: Optional[Mapping[str, Any]],
    sector: Optional[Mapping[str, Any]],
) -> None:
    stores = _require_list(mission.get("field_stores"), f"{label} field_stores")
    if not 1 <= len(stores) <= 2:
        _fail(f"{label} must define 1-2 field stores")
    sector_anchor_ids: Set[str] = set()
    if isinstance(sector, Mapping):
        for raw in sector.get("work_anchors", []):
            if isinstance(raw, Mapping):
                sector_anchor_ids.add(str(raw.get("id")))
    seen_ids: Set[str] = set()
    player_sides = [str(side) for side in mission.get("player_sides", [])]
    for index, raw in enumerate(stores):
        store = _require_mapping(raw, f"{label} field_stores[{index}]")
        required = {"id", "label", "anchor_id", "side_selector", "items"}
        if set(store.keys()) != required:
            _fail(f"{label} field_stores[{index}] has invalid fields")
        store_id = _require_str(store, "id", f"{label} field_stores[{index}]")
        if store_id in seen_ids:
            _fail(f"{label} duplicate field store id {store_id!r}")
        seen_ids.add(store_id)
        store_label = f"{label} field store {store_id}"
        _require_str(store, "label", store_label)
        anchor_id = _require_str(store, "anchor_id", store_label)
        _require_allowed(store.get("side_selector"), FIELD_STORE_SIDE_SELECTORS, f"{store_label} side_selector")
        if isinstance(sector, Mapping):
            if anchor_id not in sector_anchor_ids:
                _fail(f"{store_label} anchor_id {anchor_id!r} unknown in sector")
        entries = _require_list(store.get("items"), f"{store_label} items")
        if not entries:
            _fail(f"{store_label} items must be non-empty")
        seen_items: Set[str] = set()
        for item_index, raw_item in enumerate(entries):
            item_entry = _require_mapping(raw_item, f"{store_label} items[{item_index}]")
            _validate_field_store_item_entry(
                f"{store_label} items[{item_index}]",
                item_entry,
                kit,
                player_sides,
                seen_items,
            )


def _validate_mission_support_calls(
    label: str,
    mission: Mapping[str, Any],
    kit: Optional[Mapping[str, Any]],
) -> None:
    calls = _require_list(mission.get("support_calls"), f"{label} support_calls")
    if not 1 <= len(calls) <= 2:
        _fail(f"{label} support_calls must define 1-2 calls")
    seen_ids: Set[str] = set()
    for index, raw in enumerate(calls):
        call = _require_mapping(raw, f"{label} support_calls[{index}]")
        if set(call.keys()) != set(SUPPORT_CALL_FIELDS):
            _fail(f"{label} support_calls[{index}] has invalid fields")
        call_id = _require_str(call, "id", f"{label} support_calls[{index}]")
        if call_id in seen_ids:
            _fail(f"{label} support_calls duplicate id {call_id!r}")
        seen_ids.add(call_id)
        _require_str(call, "label", f"{label} support call {call_id}")
        task_id = _require_str(call, "task_id", f"{label} support call {call_id}")
        _require_allowed(task_id, KIT_CREW_TASK_IDS, f"{label} support call {call_id} task_id")
        caps = _require_list(call.get("caps"), f"{label} support call {call_id} caps")
        if not caps or len(set(caps)) != len(caps):
            _fail(f"{label} support call {call_id} caps invalid")
        for cap in caps:
            _require_allowed(cap, KIT_CAPABILITY_IDS, f"{label} support call {call_id} cap")
        threshold = _require_number(call, "threshold", f"{label} support call {call_id}")
        fast = _require_number(call, "fast_seconds", f"{label} support call {call_id}")
        generic = _require_number(call, "generic_seconds", f"{label} support call {call_id}")
        cooldown = _require_number(call, "cooldown_seconds", f"{label} support call {call_id}")
        assert threshold is not None and fast is not None and generic is not None and cooldown is not None
        if threshold <= 0.0 or threshold > 6.0:
            _fail(f"{label} support call {call_id} threshold out of range")
        if fast <= 0.0 or generic <= fast:
            _fail(f"{label} support call {call_id} generic_seconds must exceed fast_seconds")
        if cooldown <= 0.0:
            _fail(f"{label} support call {call_id} cooldown_seconds must be positive")
        _require_allowed(
            call.get("generic_source"),
            KIT_GENERIC_SOURCES,
            f"{label} support call {call_id} generic_source",
        )
        if kit is not None:
            kit_tasks = {
                str(task.get("id")) for task in kit.get("crew_tasks", []) if isinstance(task, Mapping)
            }
            if task_id not in kit_tasks:
                _fail(f"{label} support call {call_id} task_id must exist in kit tasks")


def _validate_mission_withdraw(label: str, withdraw: Any) -> None:
    doc = _require_mapping(withdraw, f"{label} withdraw")
    if set(doc.keys()) != set(WITHDRAW_FIELDS):
        _fail(f"{label} withdraw has invalid fields")
    team_relief = _require_mapping(doc.get("team_relief"), f"{label} withdraw team_relief")
    if set(team_relief.keys()) != {"requires_all_living", "allow_single_yank"}:
        _fail(f"{label} withdraw team_relief has invalid fields")
    if team_relief.get("requires_all_living") is not True or team_relief.get("allow_single_yank") is not False:
        _fail(f"{label} withdraw team_relief must require all living and block single yank")
    abandon = _require_mapping(doc.get("abandon_down"), f"{label} withdraw abandon_down")
    if set(abandon.keys()) != {"hold_seconds", "downed_outcome", "no_auto_abandon", "permadeath"}:
        _fail(f"{label} withdraw abandon_down has invalid fields")
    hold = _require_number(abandon, "hold_seconds", f"{label} withdraw abandon_down")
    assert hold is not None
    if abs(hold - 3.0) > 1e-9:
        _fail(f"{label} withdraw abandon_down hold_seconds must be 3.0")
    if abandon.get("downed_outcome") != "left_behind":
        _fail(f"{label} withdraw abandon_down downed_outcome must be left_behind")
    if abandon.get("no_auto_abandon") is not True or abandon.get("permadeath") is not True:
        _fail(f"{label} withdraw abandon_down must be explicit and permadeath")
    if doc.get("disconnect_freeze") is not True or doc.get("late_join_rejected") is not True:
        _fail(f"{label} withdraw disconnect_freeze/late_join_rejected must be true")


def _validate_mission_deed_events(label: str, mission: Mapping[str, Any]) -> None:
    events = _require_mapping(mission.get("deed_events"), f"{label} deed_events")
    if not events:
        _fail(f"{label} deed_events must be non-empty")
    for event_name, raw_ids in events.items():
        if not isinstance(event_name, str) or event_name not in DEED_EVENT_KEYS:
            _fail(f"{label} deed_events unknown event {event_name!r}")
        deed_ids = _require_list(raw_ids, f"{label} deed_events[{event_name}]")
        if not deed_ids or len(set(deed_ids)) != len(deed_ids):
            _fail(f"{label} deed_events[{event_name}] must be a non-empty unique list")
        for deed_id in deed_ids:
            _require_allowed(deed_id, DEED_IDS, f"{label} deed_events[{event_name}] deed")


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
    kit: Optional[Mapping[str, Any]] = None,
) -> None:
    mission = _require_mapping(data, f"mission {mission_id}")
    label = f"mission {mission_id}"
    extra_fields = sorted(str(key) for key in set(mission.keys()) - set(MISSION_TOP_LEVEL_FIELDS))
    if extra_fields:
        _fail(f"{label} has unknown field(s): {extra_fields}")
    for forbidden in ("difficulty_hidden", "reward_hidden", "reward_multiplier", "player_level"):
        if forbidden in mission:
            _fail(f"{label} must not carry hidden/player-level field {forbidden!r}")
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
    extraction_anchor = _require_mapping(
        mission.get("extraction_anchor"), f"{label} extraction_anchor"
    )
    extraction_role = _require_str(
        extraction_anchor, "role", f"{label} extraction_anchor"
    )
    extraction_selector = _require_allowed(
        extraction_anchor.get("side_selector"),
        SIDE_SELECTORS,
        f"{label} extraction_anchor side_selector",
    )
    extraction_radius = _require_number(
        extraction_anchor, "radius_m", f"{label} extraction_anchor"
    )
    assert extraction_radius is not None
    if extraction_radius < 4.0 or extraction_radius > 20.0:
        _fail(f"{label} extraction_anchor radius_m out of range")
    _require_str(extraction_anchor, "label", f"{label} extraction_anchor")
    if spawn_role != "rear_staging":
        _fail(f"{label} spawn_role must be rear_staging")
    if extraction_role != "rear_staging":
        _fail(f"{label} extraction_anchor must use rear_staging")
    if extraction_selector != "own":
        _fail(f"{label} extraction_anchor must target own side")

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
            extraction_side = _resolve_selector_side(extraction_selector, player_side)
            extraction_node = nodes.get((extraction_role, extraction_side))
            if extraction_node is None:
                _fail(f"{label} extraction_anchor role {extraction_role!r} missing")
            # Rear staging spawn and extraction must be safely behind the front line.
            front_node = nodes.get(("front_line", player_side))
            if front_node is not None:
                spawn_z = float(spawn_node["pos"][1])
                front_z = float(front_node["pos"][1])
                behind = (spawn_z > front_z) if front_z >= 0.0 else (spawn_z < front_z)
                if not behind or abs(spawn_z - front_z) < 25.0:
                    _fail(f"{label} spawn must be at least 25 m behind own front line")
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

    _validate_mission_contract(label, mission)
    _validate_mission_scaling(label, mission.get("player_scaling"), sector)
    _validate_mission_crew_tasks(label, mission, kit)
    _validate_mission_lanes(label, mission, sector)
    _validate_mission_field_stores(label, mission, kit, sector)
    _validate_mission_support_calls(label, mission, kit)
    _validate_mission_withdraw(label, mission.get("withdraw"))
    _validate_mission_deed_events(label, mission)


def validate_ww1_missions(
    data: Any,
    sector: Optional[Mapping[str, Any]] = None,
    roles: Optional[Mapping[str, Any]] = None,
    kit: Optional[Mapping[str, Any]] = None,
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
        _validate_mission(str(mission_id), raw, sector, roles, kit)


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
    kit: Optional[Mapping[str, Any]] = None,
) -> Dict[str, Any]:
    data = _load_json("missions_ww1.json", data_dir)
    validate_ww1_missions(data, sector=sector, roles=roles, kit=kit)
    return data


def load_all_ww1_content(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    sector = load_ww1_sector(data_dir)
    roles = load_ww1_roles(data_dir)
    kit = load_ww1_kit(data_dir)
    missions = load_ww1_missions(data_dir, sector=sector, roles=roles, kit=kit)
    identity = load_ww1_identity(data_dir)
    return {"sector": sector, "roles": roles, "missions": missions, "identity": identity}
