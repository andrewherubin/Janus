"""Content loaders — load and validate game JSON data (pure Python)."""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

# loaders.py lives in game/src/content/, so game/ is parents[2].
DATA_DIR = Path(__file__).resolve().parents[2] / "data"

WEATHER_PRESET_IDS = {
    "overcast_dawn",
    "mud_rain",
    "dusk_ember",
    "misty_dawn",
    "overcast",
    "mist",
    "rain",
}
ACTIVE_ERA = "ww1"
WEAPON_TYPES = {"rifle", "pistol", "shotgun", "machine_gun", "throwable", "melee"}
ENEMY_SIDES = {"british_commonwealth", "german_empire"}
ENEMY_ROLES = {"rifleman", "bomber", "sniper", "signaller", "sergeant", "mg_gunner"}
SITE_PROFILES = {"village", "strongpoint", "depot", "farmstead"}
LANDMARK_KINDS = {
    "checkpoint",
    "field_kitchen",
    "aid_post",
    "supply_dump",
    "mortar_pit",
    "aa_post",
    "artillery_pit",
    "bivouac",
    "farmstead",
    "ruined_farm",
    "glider_wreck",
    "convoy",
    "roadside_shrine",
    "bocage_gate",
    "dugout_trench",
    "wreck_truck",
    "flooded_crater_basin",
    "pillbox",
    "ruined_mill",
    "orchard",
    "sunken_road",
    "graveyard",
    "dugout",
    "mg_post",
    "well",
    "shattered_tree",
}
FIELD_KINDS = {"field_olive", "field_dry", "field_green"}
SITE_BOUNDS_MARGIN = 6.0
MAP_FEATURE_MARGIN = 2.0
WEAPON_FIRE_MODES = {"single", "burst", "auto"}
KIT_PATTERNS_SCHEMA = "janus-kit-patterns-v1"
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
KIT_TIERS = ("issue", "veteran", "signature")
KIT_GENERIC_SOURCES = ("baseline", "field_store", "prop", "aid_post")
KIT_BLACK_POWDER_POLICIES = ("none", "siege_only", "issue")
ENEMY_AI_ROLES = {"infantry", "leader", "gunner"}
ENEMY_SQUAD_ROLES = {"leader", "assault", "support"}
SUPPORTED_OBJECTIVE_KINDS = {
    "capture",
    "secure",
    "clear",
    "destroy",
    "recon",
    "retrieve",
    "defend",
    "eliminate",
    "extract",
}
OBJECTIVE_PROP_IDS = {
    "checkpoint",
    "observation",
    "signal",
    "farmhouse",
    "station",
    "intel",
    "radio",
    "artillery",
    "cache",
    "truck",
    "flag",
    "bunker",
    "strongpoint",
}


class ContentError(Exception):
    """Base class for content errors."""


class MissingFileError(ContentError):
    """Required content file is missing."""


class ValidationFailedError(ContentError):
    """Content failed validation."""


def load_json(filename: str, data_dir: Optional[Path] = None) -> Any:
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    path = base / filename
    if not path.exists():
        raise MissingFileError(f"Content file not found: {path}")
    try:
        with path.open("r", encoding="utf-8") as handle:
            return json.load(handle)
    except json.JSONDecodeError as exc:
        raise ContentError(f"Invalid JSON in {path}: {exc}") from exc


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _require_number(value: Any, label: str) -> float:
    if not _is_number(value):
        raise ValidationFailedError(f"{label} must be numeric")
    return float(value)


def _require_positive(value: Any, label: str) -> float:
    number = _require_number(value, label)
    if number <= 0.0:
        raise ValidationFailedError(f"{label} must be positive")
    return number


def _require_text(mapping: Dict[str, Any], field: str, label: str) -> str:
    value = mapping.get(field)
    if not isinstance(value, str) or not value.strip():
        raise ValidationFailedError(f"{label} missing non-empty {field!r}")
    return value


def _require_point(value: Any, label: str) -> Tuple[float, float]:
    if not isinstance(value, (list, tuple)) or len(value) != 2:
        raise ValidationFailedError(f"{label} must be a [x, z] point")
    x = _require_number(value[0], f"{label} x")
    z = _require_number(value[1], f"{label} z")
    return x, z


def _require_size(value: Any, label: str) -> Tuple[float, float]:
    if not isinstance(value, (list, tuple)) or len(value) != 2:
        raise ValidationFailedError(f"{label} must be a [width, depth] size")
    return (
        _require_positive(value[0], f"{label} width"),
        _require_positive(value[1], f"{label} depth"),
    )


def _require_in_bounds(point: Tuple[float, float], limit: float, label: str) -> None:
    if abs(point[0]) > limit or abs(point[1]) > limit:
        raise ValidationFailedError(f"{label} out of map bounds")


def _require_points(
    values: Any,
    label: str,
    limit: float,
) -> List[Tuple[float, float]]:
    if not isinstance(values, list) or not values:
        raise ValidationFailedError(f"{label} must be a non-empty list of points")
    points: List[Tuple[float, float]] = []
    for index, raw in enumerate(values):
        point = _require_point(raw, f"{label}[{index}]")
        _require_in_bounds(point, limit, f"{label}[{index}]")
        points.append(point)
    return points


def _point_in_water(point: Tuple[float, float], water: Dict[str, Any]) -> bool:
    pond = water.get("pond", {})
    pond_center = _require_point(pond.get("center"), "pond center")
    radii = _require_size(pond.get("radii"), "pond radii")
    dx = (point[0] - pond_center[0]) / (radii[0] + 1.0)
    dz = (point[1] - pond_center[1]) / (radii[1] + 1.0)
    if dx * dx + dz * dz <= 1.0:
        return True
    creek = water.get("creek", [])
    creek_points = [_require_point(raw, f"creek[{i}]") for i, raw in enumerate(creek)]
    for i in range(len(creek_points) - 1):
        ax, az = creek_points[i]
        bx, bz = creek_points[i + 1]
        abx = bx - ax
        abz = bz - az
        denom = abx * abx + abz * abz
        t = 0.0 if denom <= 0.0 else max(0.0, min(1.0, ((point[0] - ax) * abx + (point[1] - az) * abz) / denom))
        cx = ax + abx * t
        cz = az + abz * t
        if math.hypot(point[0] - cx, point[1] - cz) <= 2.4:
            return True
    return False


def validate_eras(data: Any) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("eras.json must be a non-empty object")
    for era_id, era in data.items():
        if not isinstance(era, dict):
            raise ValidationFailedError(f"Era {era_id!r} must be an object")
        for field in ("name", "factions", "weapons"):
            if field not in era:
                raise ValidationFailedError(f"Era {era_id!r} missing {field!r}")
        if not isinstance(era["factions"], list) or len(era["factions"]) < 2:
            raise ValidationFailedError(f"Era {era_id!r} must define at least 2 factions")
        if not isinstance(era["weapons"], list) or not era["weapons"]:
            raise ValidationFailedError(f"Era {era_id!r} must define weapons")


def validate_weapons(data: Any) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("weapons.json must be a non-empty object")
    non_negative_fields = (
        "recoil",
        "recoil_vertical",
        "recoil_horizontal",
        "recoil_growth",
        "spread_hip",
        "spread_ads",
        "spread_move",
        "spread_bloom",
        "spread_max",
        "spread_recovery",
        "falloff_start",
        "bullet_drag",
    )
    for weapon_id, weapon in data.items():
        if not isinstance(weapon, dict):
            raise ValidationFailedError(f"Weapon {weapon_id!r} must be an object")
        dmg_min = weapon.get("damage_min")
        dmg_max = weapon.get("damage_max")
        if not isinstance(dmg_min, (int, float)) or not isinstance(dmg_max, (int, float)):
            raise ValidationFailedError(f"Weapon {weapon_id!r} needs numeric damage bounds")
        if dmg_min < 1 or dmg_max < dmg_min:
            raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid damage bounds")
        for field in non_negative_fields:
            if field in weapon:
                value = weapon[field]
                if isinstance(value, bool) or not isinstance(value, (int, float)) or value < 0:
                    raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid {field!r}")
        if "recoil_recovery" in weapon:
            value = weapon["recoil_recovery"]
            if isinstance(value, bool) or not isinstance(value, (int, float)) or value <= 0:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'recoil_recovery'")
        if "recoil_horizontal_bias" in weapon:
            value = weapon["recoil_horizontal_bias"]
            if (
                isinstance(value, bool)
                or not isinstance(value, (int, float))
                or not math.isfinite(float(value))
                or value < -1.0
                or value > 1.0
            ):
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'recoil_horizontal_bias'")
        if "falloff_min" in weapon:
            value = weapon["falloff_min"]
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not 0 <= value <= 1:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'falloff_min'")
        for field in ("range", "fire_rate", "reload_time", "bullet_speed", "bullet_gravity", "projectile_lifetime", "projectile_range"):
            if field in weapon:
                value = weapon[field]
                if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(float(value)) or value <= 0:
                    raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid {field!r}")
        if "magazine_size" in weapon:
            value = weapon["magazine_size"]
            if isinstance(value, bool) or not isinstance(value, int) or value < 1:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'magazine_size'")
        if "pellet_count" in weapon:
            value = weapon["pellet_count"]
            if isinstance(value, bool) or not isinstance(value, int) or value < 1:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'pellet_count'")
        if "automatic" in weapon and not isinstance(weapon["automatic"], bool):
            raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'automatic'")
        weapon_type = weapon.get("type")
        if weapon_type is not None and weapon_type not in WEAPON_TYPES:
            raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'type'")
        if "reserve_ammo" in weapon:
            value = weapon["reserve_ammo"]
            minimum_reserve = 0 if weapon_type in ("throwable", "melee") else 1
            if isinstance(value, bool) or not isinstance(value, int) or value < minimum_reserve:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'reserve_ammo'")
        if "burst_rounds" in weapon:
            value = weapon["burst_rounds"]
            if isinstance(value, bool) or not isinstance(value, int) or value < 1 or value > 10:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'burst_rounds'")
        if "fire_modes" in weapon:
            modes = weapon["fire_modes"]
            if not isinstance(modes, list) or not modes:
                raise ValidationFailedError(f"Weapon {weapon_id!r} 'fire_modes' must be a non-empty list")
            seen: List[str] = []
            for mode in modes:
                if not isinstance(mode, str) or mode not in WEAPON_FIRE_MODES or mode in seen:
                    raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'fire_modes'")
                seen.append(mode)
            expected_auto = "auto" in seen
            if "automatic" in weapon and not isinstance(weapon["automatic"], bool):
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'automatic'")
            if bool(weapon.get("automatic", False)) != expected_auto:
                raise ValidationFailedError(
                    f"Weapon {weapon_id!r} 'automatic' must match whether 'auto' is in 'fire_modes'"
                )


def validate_enemies(data: Any) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("enemies.json must be a non-empty object")
    for enemy_id, enemy in data.items():
        if not isinstance(enemy, dict):
            raise ValidationFailedError(f"Enemy {enemy_id!r} must be an object")
        for field in ("health", "armor_value"):
            if not isinstance(enemy.get(field), (int, float)):
                raise ValidationFailedError(f"Enemy {enemy_id!r} missing numeric {field!r}")
        if enemy["health"] <= 0:
            raise ValidationFailedError(f"Enemy {enemy_id!r} health must be positive")
        if "ai_role" in enemy:
            if not isinstance(enemy["ai_role"], str) or enemy["ai_role"] not in ENEMY_AI_ROLES:
                raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'ai_role'")
        if "squad_role" in enemy:
            if not isinstance(enemy["squad_role"], str) or enemy["squad_role"] not in ENEMY_SQUAD_ROLES:
                raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'squad_role'")
        if "side" in enemy and enemy["side"] not in ENEMY_SIDES:
            raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'side'")
        if "role" in enemy and enemy["role"] not in ENEMY_ROLES:
            raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'role'")
        if "era" in enemy and (not isinstance(enemy["era"], str) or not enemy["era"].strip()):
            raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'era'")
        if "weapon_id" in enemy and (not isinstance(enemy["weapon_id"], str) or not enemy["weapon_id"].strip()):
            raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'weapon_id'")
        if "kit" in enemy:
            kit = enemy["kit"]
            if not isinstance(kit, list) or any(not isinstance(item, str) or not item.strip() for item in kit):
                raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid 'kit'")
        for field, low, high in (
            ("fov_degrees", 30.0, 360.0),
            ("cover_radius", 0.0, 20.0),
            ("preferred_range", 1.0, 200.0),
            ("hearing_range", 5.0, 120.0),
            ("perception_gain", 0.25, 3.0),
        ):
            if field in enemy:
                value = enemy[field]
                if (
                    isinstance(value, bool)
                    or not isinstance(value, (int, float))
                    or not math.isfinite(float(value))
                    or float(value) < low
                    or float(value) > high
                ):
                    raise ValidationFailedError(f"Enemy {enemy_id!r} has invalid {field!r}")


def validate_maps(data: Any, eras: Optional[Dict[str, Any]] = None) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("maps.json must be a non-empty object")
    for map_id, map_def in data.items():
        if not isinstance(map_def, dict):
            raise ValidationFailedError(f"Map {map_id!r} must be an object")
        label = f"Map {map_id!r}"
        _require_text(map_def, "id", label)
        if map_def.get("id") != map_id:
            raise ValidationFailedError(f"{label} id field must match key")
        era = _require_text(map_def, "era", label)
        if eras is not None and era not in eras:
            raise ValidationFailedError(f"{label} references unknown era {era!r}")
        _require_text(map_def, "name", label)
        half_extent = _require_positive(map_def.get("half_extent"), f"{label} half_extent")
        ground_size = _require_positive(map_def.get("ground_size"), f"{label} ground_size")
        if ground_size < half_extent * 2.0:
            raise ValidationFailedError(f"{label} ground_size must cover the playable extent")
        outer_extent = _require_positive(map_def.get("outer_terrain_extent"), f"{label} outer_terrain_extent")
        if outer_extent <= half_extent:
            raise ValidationFailedError(f"{label} outer_terrain_extent must exceed half_extent")
        outer_step = _require_positive(map_def.get("outer_terrain_step"), f"{label} outer_terrain_step")
        if outer_step >= outer_extent:
            raise ValidationFailedError(f"{label} outer_terrain_step must be smaller than extent")
        feature_limit = half_extent - MAP_FEATURE_MARGIN
        site_limit = half_extent - SITE_BOUNDS_MARGIN

        crossroads = map_def.get("crossroads")
        if not isinstance(crossroads, dict):
            raise ValidationFailedError(f"{label} missing crossroads object")
        _require_in_bounds(_require_point(crossroads.get("center"), f"{label} crossroads center"), feature_limit, f"{label} crossroads center")
        _require_text(crossroads, "name", f"{label} crossroads")

        hamlets = map_def.get("hamlets", [])
        if not isinstance(hamlets, list):
            raise ValidationFailedError(f"{label} hamlets must be a list")
        hamlet_ids: set[str] = set()
        for i, hamlet in enumerate(hamlets):
            if not isinstance(hamlet, dict):
                raise ValidationFailedError(f"{label} hamlets[{i}] must be an object")
            hamlet_id = _require_text(hamlet, "id", f"{label} hamlets[{i}]")
            if hamlet_id in hamlet_ids:
                raise ValidationFailedError(f"{label} duplicate hamlet id {hamlet_id!r}")
            hamlet_ids.add(hamlet_id)
            _require_text(hamlet, "name", f"{label} hamlet {hamlet_id}")
            _require_in_bounds(_require_point(hamlet.get("center"), f"{label} hamlet {hamlet_id} center"), feature_limit, f"{label} hamlet {hamlet_id} center")
            _require_number(hamlet.get("yaw", 0.0), f"{label} hamlet {hamlet_id} yaw")

        landmarks = map_def.get("landmarks", [])
        if not isinstance(landmarks, list):
            raise ValidationFailedError(f"{label} landmarks must be a list")
        landmark_ids: set[str] = set()
        for i, landmark in enumerate(landmarks):
            if not isinstance(landmark, dict):
                raise ValidationFailedError(f"{label} landmarks[{i}] must be an object")
            landmark_id = _require_text(landmark, "id", f"{label} landmarks[{i}]")
            if landmark_id in landmark_ids:
                raise ValidationFailedError(f"{label} duplicate landmark id {landmark_id!r}")
            landmark_ids.add(landmark_id)
            if landmark.get("kind") not in LANDMARK_KINDS:
                raise ValidationFailedError(f"{label} landmark {landmark_id} has invalid kind")
            _require_in_bounds(_require_point(landmark.get("center"), f"{label} landmark {landmark_id} center"), feature_limit, f"{label} landmark {landmark_id} center")
            _require_number(landmark.get("yaw"), f"{label} landmark {landmark_id} yaw")

        roads = map_def.get("roads")
        if not isinstance(roads, list) or not roads:
            raise ValidationFailedError(f"{label} roads must be a non-empty list")
        road_ids: set[str] = set()
        for i, road in enumerate(roads):
            if not isinstance(road, dict):
                raise ValidationFailedError(f"{label} roads[{i}] must be an object")
            road_id = _require_text(road, "id", f"{label} roads[{i}]")
            if road_id in road_ids:
                raise ValidationFailedError(f"{label} duplicate road id {road_id!r}")
            road_ids.add(road_id)
            _require_in_bounds(_require_point(road.get("from"), f"{label} road {road_id} from"), feature_limit, f"{label} road {road_id} from")
            _require_in_bounds(_require_point(road.get("to"), f"{label} road {road_id} to"), feature_limit, f"{label} road {road_id} to")
            _require_positive(road.get("width"), f"{label} road {road_id} width")

        fields = map_def.get("fields")
        if not isinstance(fields, list) or not fields:
            raise ValidationFailedError(f"{label} fields must be a non-empty list")
        for i, field_def in enumerate(fields):
            if not isinstance(field_def, dict):
                raise ValidationFailedError(f"{label} fields[{i}] must be an object")
            _require_in_bounds(_require_point(field_def.get("center"), f"{label} fields[{i}] center"), feature_limit, f"{label} fields[{i}] center")
            _require_size(field_def.get("size"), f"{label} fields[{i}] size")
            _require_number(field_def.get("yaw"), f"{label} fields[{i}] yaw")
            if field_def.get("kind") not in FIELD_KINDS:
                raise ValidationFailedError(f"{label} fields[{i}] has invalid kind")

        for collection in ("mud_patches", "puddles"):
            items = map_def.get(collection)
            if not isinstance(items, list):
                raise ValidationFailedError(f"{label} {collection} must be a list")
            for i, item in enumerate(items):
                if not isinstance(item, dict):
                    raise ValidationFailedError(f"{label} {collection}[{i}] must be an object")
                _require_in_bounds(_require_point(item.get("center"), f"{label} {collection}[{i}] center"), feature_limit, f"{label} {collection}[{i}] center")
                _require_size(item.get("size"), f"{label} {collection}[{i}] size")
                _require_number(item.get("yaw"), f"{label} {collection}[{i}] yaw")

        craters = map_def.get("craters")
        if not isinstance(craters, list):
            raise ValidationFailedError(f"{label} craters must be a list")
        for i, crater in enumerate(craters):
            if not isinstance(crater, dict):
                raise ValidationFailedError(f"{label} craters[{i}] must be an object")
            _require_in_bounds(_require_point(crater.get("center"), f"{label} craters[{i}] center"), feature_limit, f"{label} craters[{i}] center")
            _require_positive(crater.get("radius"), f"{label} craters[{i}] radius")

        water = map_def.get("water")
        if not isinstance(water, dict) or not isinstance(water.get("pond"), dict):
            raise ValidationFailedError(f"{label} water must define a pond")
        pond = water["pond"]
        _require_in_bounds(_require_point(pond.get("center"), f"{label} pond center"), feature_limit, f"{label} pond center")
        _require_size(pond.get("radii"), f"{label} pond radii")
        creek = _require_points(water.get("creek"), f"{label} creek", feature_limit)
        if len(creek) < 2:
            raise ValidationFailedError(f"{label} creek must have at least 2 points")

        sites = map_def.get("sites")
        if not isinstance(sites, dict) or not sites:
            raise ValidationFailedError(f"{label} sites must be a non-empty object")
        resolved_sites: List[Tuple[str, Tuple[float, float], float]] = []
        for site_id, site in sites.items():
            if not isinstance(site, dict):
                raise ValidationFailedError(f"Site {site_id!r} must be an object")
            site_label = f"Site {site_id!r}"
            _require_text(site, "id", site_label)
            if site.get("id") != site_id:
                raise ValidationFailedError(f"{site_label} id field must match key")
            for field in ("name", "landmark", "description", "setting", "staging_label"):
                _require_text(site, field, site_label)
            if site.get("profile") not in SITE_PROFILES:
                raise ValidationFailedError(f"{site_label} has invalid profile")
            center = _require_point(site.get("center"), f"{site_label} center")
            _require_in_bounds(center, site_limit, f"{site_label} center")
            radius = _require_positive(site.get("radius"), f"{site_label} radius")
            site_points: List[Tuple[str, Tuple[float, float]]] = []
            staging = _require_point(site.get("staging_center"), f"{site_label} staging_center")
            site_points.append(("staging center", staging))
            insertion = _require_points(site.get("insertion"), f"{site_label} insertion", site_limit)
            for i, p in enumerate(insertion):
                site_points.append((f"insertion[{i}]", p))
            objectives = _require_points(site.get("objectives"), f"{site_label} objectives", site_limit)
            for i, p in enumerate(objectives):
                site_points.append((f"objective[{i}]", p))
            extraction = _require_point(site.get("extraction"), f"{site_label} extraction")
            _require_in_bounds(extraction, site_limit, f"{site_label} extraction")
            site_points.append(("extraction", extraction))
            enemies = _require_points(site.get("enemy_spawns"), f"{site_label} enemy_spawns", site_limit)
            for i, p in enumerate(enemies):
                site_points.append((f"enemy_spawn[{i}]", p))
            reinforcements = _require_points(site.get("reinforcement_spawns"), f"{site_label} reinforcement_spawns", site_limit)
            for i, p in enumerate(reinforcements):
                site_points.append((f"reinforcement[{i}]", p))
            for point_label, point in site_points:
                if math.hypot(point[0] - center[0], point[1] - center[1]) > radius:
                    raise ValidationFailedError(f"{site_label} {point_label} outside site radius")
                if _point_in_water(point, water):
                    raise ValidationFailedError(f"{site_label} {point_label} overlaps water")
            resolved_sites.append((site_id, center, radius))
        for i in range(len(resolved_sites)):
            for j in range(i + 1, len(resolved_sites)):
                id_a, center_a, radius_a = resolved_sites[i]
                id_b, center_b, radius_b = resolved_sites[j]
                if math.hypot(center_a[0] - center_b[0], center_a[1] - center_b[1]) < radius_a + radius_b:
                    raise ValidationFailedError(f"{label} sites {id_a!r} and {id_b!r} overlap")
        validate_elevation(map_def, label)


def _require_range(value: Any, label: str, low: float, high: float) -> float:
    number = _require_number(value, label)
    if not math.isfinite(number):
        raise ValidationFailedError(f"{label} must be finite")
    if number < low or number > high:
        raise ValidationFailedError(f"{label} must be between {low} and {high}")
    return number


def _validate_elevation_hills(elevation: Dict[str, Any], label: str, feature_limit: float, max_grade: float) -> None:
    hills = elevation.get("hills")
    if not isinstance(hills, list) or not hills:
        raise ValidationFailedError(f"{label} elevation hills must be a non-empty list")
    seen: set[str] = set()
    for index, hill in enumerate(hills):
        if not isinstance(hill, dict):
            raise ValidationFailedError(f"{label} elevation hills[{index}] must be an object")
        hill_id = _require_text(hill, "id", f"{label} elevation hills[{index}]")
        if hill_id in seen:
            raise ValidationFailedError(f"{label} duplicate elevation hill id {hill_id!r}")
        seen.add(hill_id)
        center = _require_point(hill.get("center"), f"{label} elevation hill {hill_id} center")
        _require_in_bounds(center, feature_limit, f"{label} elevation hill {hill_id} center")
        _require_range(hill.get("radius"), f"{label} elevation hill {hill_id} radius", 1.0, 400.0)
        falloff = _require_range(hill.get("falloff"), f"{label} elevation hill {hill_id} falloff", 1.0, 400.0)
        height = _require_range(hill.get("height"), f"{label} elevation hill {hill_id} height", 0.0, 35.0)
        if math.degrees(math.atan(1.5 * height / falloff)) > max_grade + 0.01:
            raise ValidationFailedError(f"{label} elevation hill {hill_id} slope exceeds max_grade_degrees")


def _validate_elevation_depressions(elevation: Dict[str, Any], label: str, feature_limit: float, max_grade: float) -> None:
    depressions = elevation.get("depressions", [])
    if not isinstance(depressions, list):
        raise ValidationFailedError(f"{label} elevation depressions must be a list")
    seen: set[str] = set()
    for index, depression in enumerate(depressions):
        if not isinstance(depression, dict):
            raise ValidationFailedError(f"{label} elevation depressions[{index}] must be an object")
        depression_id = _require_text(depression, "id", f"{label} elevation depressions[{index}]")
        if depression_id in seen:
            raise ValidationFailedError(f"{label} duplicate elevation depression id {depression_id!r}")
        seen.add(depression_id)
        center = _require_point(depression.get("center"), f"{label} elevation depression {depression_id} center")
        _require_in_bounds(center, feature_limit, f"{label} elevation depression {depression_id} center")
        rx, rz = _require_size(depression.get("radii"), f"{label} elevation depression {depression_id} radii")
        if rx > 400.0 or rz > 400.0:
            raise ValidationFailedError(f"{label} elevation depression {depression_id} radii too large")
        depth = _require_range(depression.get("depth"), f"{label} elevation depression {depression_id} depth", 0.0, 12.0)
        falloff = _require_range(depression.get("falloff"), f"{label} elevation depression {depression_id} falloff", 1.0, 400.0)
        if math.degrees(math.atan(1.5 * depth / falloff)) > max_grade + 0.01:
            raise ValidationFailedError(f"{label} elevation depression {depression_id} slope exceeds max_grade_degrees")


def _validate_elevation_pads(elevation: Dict[str, Any], label: str, feature_limit: float, max_grade: float) -> None:
    pads = elevation.get("pads", [])
    if not isinstance(pads, list):
        raise ValidationFailedError(f"{label} elevation pads must be a list")
    seen: set[str] = set()
    for index, pad in enumerate(pads):
        if not isinstance(pad, dict):
            raise ValidationFailedError(f"{label} elevation pads[{index}] must be an object")
        pad_id = _require_text(pad, "id", f"{label} elevation pads[{index}]")
        if pad_id in seen:
            raise ValidationFailedError(f"{label} duplicate elevation pad id {pad_id!r}")
        seen.add(pad_id)
        center = _require_point(pad.get("center"), f"{label} elevation pad {pad_id} center")
        _require_in_bounds(center, feature_limit, f"{label} elevation pad {pad_id} center")
        _require_range(pad.get("radius"), f"{label} elevation pad {pad_id} radius", 1.0, 120.0)
        _require_range(pad.get("falloff"), f"{label} elevation pad {pad_id} falloff", 1.0, 120.0)
    pad_radii = elevation.get("pad_radii", {})
    if not isinstance(pad_radii, dict):
        raise ValidationFailedError(f"{label} elevation pad_radii must be an object")
    for key in ("center", "staging", "objective", "extraction", "spawn"):
        if key in pad_radii:
            _require_range(pad_radii[key], f"{label} elevation pad_radii {key}", 1.0, 120.0)
    if "pad_falloff_factor" in elevation:
        _require_range(elevation["pad_falloff_factor"], f"{label} elevation pad_falloff_factor", 1.0, 3.0)
    if "water_carve" in elevation:
        water_carve = elevation["water_carve"]
        if not isinstance(water_carve, dict):
            raise ValidationFailedError(f"{label} elevation water_carve must be an object")
        carve_ranges = {
            "pond_depth": (0.0, 6.0),
            "pond_bank": (1.0, 30.0),
            "creek_depth": (0.0, 5.0),
            "creek_core_width": (0.5, 8.0),
            "creek_falloff": (1.0, 30.0),
        }
        for key, (low, high) in carve_ranges.items():
            if key in water_carve:
                _require_range(water_carve[key], f"{label} elevation water_carve {key}", low, high)
        pond_depth = float(water_carve.get("pond_depth", DEFAULT_WATER_CARVE["pond_depth"]))
        pond_bank = float(water_carve.get("pond_bank", DEFAULT_WATER_CARVE["pond_bank"]))
        creek_depth = float(water_carve.get("creek_depth", DEFAULT_WATER_CARVE["creek_depth"]))
        creek_falloff = float(water_carve.get("creek_falloff", DEFAULT_WATER_CARVE["creek_falloff"]))
        if math.degrees(math.atan(1.5 * pond_depth / pond_bank)) > max_grade + 0.01:
            raise ValidationFailedError(f"{label} elevation pond bank slope exceeds max_grade_degrees")
        if math.degrees(math.atan(1.5 * creek_depth / creek_falloff)) > max_grade + 0.01:
            raise ValidationFailedError(f"{label} elevation creek bank slope exceeds max_grade_degrees")


def validate_elevation(map_def: Dict[str, Any], label: str) -> None:
    elevation = map_def.get("elevation")
    if elevation is None:
        return
    if not isinstance(elevation, dict) or not elevation:
        raise ValidationFailedError(f"{label} elevation must be a non-empty object")
    feature_limit = float(map_def["half_extent"]) - MAP_FEATURE_MARGIN
    _require_range(elevation.get("cell_size"), f"{label} elevation cell_size", 4.0, 16.0)
    max_grade = _require_range(elevation.get("max_grade_degrees"), f"{label} elevation max_grade_degrees", 20.0, 35.0)
    _require_range(elevation.get("base_height"), f"{label} elevation base_height", -20.0, 20.0)
    rolling = elevation.get("rolling")
    if not isinstance(rolling, dict):
        raise ValidationFailedError(f"{label} elevation rolling must be an object")
    rolling_ranges = {
        "amplitude": (0.0, 8.0),
        "scale_x": (0.001, 0.03),
        "scale_z": (0.001, 0.03),
        "diagonal_scale": (0.001, 0.03),
        "phase_x": (-6.2832, 6.2832),
        "phase_z": (-6.2832, 6.2832),
        "phase_diag": (-6.2832, 6.2832),
    }
    for key, (low, high) in rolling_ranges.items():
        _require_range(rolling.get(key), f"{label} elevation rolling {key}", low, high)
    _validate_elevation_hills(elevation, label, feature_limit, max_grade)
    _validate_elevation_depressions(elevation, label, feature_limit, max_grade)
    _validate_elevation_pads(elevation, label, feature_limit, max_grade)
    model = TerrainHeight(map_def)
    site_anchor_count = 0
    height_min = 1.0e9
    height_max = -1.0e9
    check_points: List[Tuple[str, Tuple[float, float]]] = []
    sites = map_def.get("sites") or {}
    for site_id in sorted(sites):
        site = sites[site_id]
        if not isinstance(site, dict):
            continue
        site_points: List[Tuple[str, Tuple[float, float]]] = [
            ("center", _require_point(site.get("center"), f"{label} site {site_id} center")),
            ("staging_center", _require_point(site.get("staging_center"), f"{label} site {site_id} staging_center")),
            ("extraction", _require_point(site.get("extraction"), f"{label} site {site_id} extraction")),
        ]
        for list_key in ("insertion", "objectives", "enemy_spawns", "reinforcement_spawns"):
            for index, raw in enumerate(site.get(list_key, [])):
                site_points.append((f"{list_key}[{index}]", _require_point(raw, f"{label} site {site_id} {list_key}[{index}]")))
        for point_name, point in site_points:
            site_anchor_count += 1
            if not model.pad_flat_coverage(point[0], point[1]):
                raise ValidationFailedError(f"{label} site {site_id} {point_name} is not on a graded terrain pad")
            if model.slope_degrees_at(point[0], point[1]) > max_grade + 0.5:
                raise ValidationFailedError(f"{label} site {site_id} {point_name} slope exceeds max_grade_degrees")
            check_points.append((f"site {site_id} {point_name}", point))
    if site_anchor_count == 0:
        raise ValidationFailedError(f"{label} elevation requires at least one site anchor")
    for raw_hill in elevation.get("hills", []):
        if not isinstance(raw_hill, dict):
            continue
        hill_id = str(raw_hill.get("id", ""))
        center = _require_point(raw_hill.get("center"), f"{label} elevation hill center")
        radius = float(raw_hill.get("radius", 1.0))
        falloff = float(raw_hill.get("falloff", 1.0))
        check_points.append((f"hill {hill_id} crest", center))
        ring_radius = radius + falloff * 0.5
        for step in range(4):
            angle = step * math.pi * 0.5
            check_points.append(
                (
                    f"hill {hill_id} flank {step}",
                    (center[0] + math.cos(angle) * ring_radius, center[1] + math.sin(angle) * ring_radius),
                )
            )
    half_extent = float(map_def["half_extent"])
    grid_step = max(64.0, half_extent / 4.0)
    for gx in range(-4, 5):
        for gz in range(-4, 5):
            x = gx * grid_step
            z = gz * grid_step
            if abs(x) > half_extent or abs(z) > half_extent:
                continue
            check_points.append((f"grid ({x:.0f},{z:.0f})", (x, z)))
    for raw_road in map_def.get("roads", []):
        if not isinstance(raw_road, dict):
            continue
        ax, az = _require_point(raw_road.get("from"), f"{label} road from")
        bx, bz = _require_point(raw_road.get("to"), f"{label} road to")
        length = math.hypot(bx - ax, bz - az)
        steps = max(2, int(math.ceil(length / 32.0)))
        for step in range(steps + 1):
            t = float(step) / float(steps)
            check_points.append((f"road {raw_road.get('id', '')} sample", (ax + (bx - ax) * t, az + (bz - az) * t)))
    for point_label, point in check_points:
        h = model.height_at(point[0], point[1])
        if not math.isfinite(h) or h < -25.0 or h > 60.0:
            raise ValidationFailedError(f"{label} elevation height out of range at {point_label}")
        height_min = min(height_min, h)
        height_max = max(height_max, h)
        if model.slope_degrees_at(point[0], point[1]) > max_grade + 1.0:
            raise ValidationFailedError(f"{label} elevation slope exceeds max_grade_degrees at {point_label}")
    if height_max - height_min < 2.0:
        raise ValidationFailedError(f"{label} elevation must provide real relief across the playable map")


def validate_missions(
    data: Any,
    maps: Optional[Dict[str, Any]] = None,
    enemies: Optional[Dict[str, Any]] = None,
    eras: Optional[Dict[str, Any]] = None,
) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("missions.json must be a non-empty object")
    bound_sites: Dict[Tuple[str, str], Tuple[str, bool]] = {}
    compositions: Dict[Tuple[str, str, Tuple[str, ...], Tuple[str, ...]], str] = {}
    for mission_id, mission in data.items():
        if not isinstance(mission, dict):
            raise ValidationFailedError(f"Mission {mission_id!r} must be an object")
        label = f"Mission {mission_id!r}"
        for field in ("id", "era", "name", "objective_template", "enemy_ids"):
            if field not in mission:
                raise ValidationFailedError(f"{label} missing field {field!r}")
        if mission.get("id") != mission_id:
            raise ValidationFailedError(f"{label} id field must match key")
        template = mission.get("objective_template")
        if not isinstance(template, list) or not template:
            raise ValidationFailedError(f"{label} objective_template must be a non-empty list")
        if any(not isinstance(kind, str) or not kind.strip() for kind in template):
            raise ValidationFailedError(f"{label} objective_template kinds must be non-empty strings")
        for kind in template:
            if kind not in SUPPORTED_OBJECTIVE_KINDS:
                raise ValidationFailedError(f"{label} has unsupported objective kind {kind!r}")
        descriptions = mission.get("objective_descriptions")
        if descriptions is not None:
            if (
                not isinstance(descriptions, list)
                or len(descriptions) != len(template)
                or any(not isinstance(desc, str) or not desc.strip() for desc in descriptions)
            ):
                raise ValidationFailedError(f"{label} objective_descriptions must match objective_template")
        enemy_ids = mission.get("enemy_ids")
        if not isinstance(enemy_ids, list) or not enemy_ids:
            raise ValidationFailedError(f"{label} enemy_ids must be a non-empty list")
        if any(not isinstance(enemy_id, str) or not enemy_id for enemy_id in enemy_ids):
            raise ValidationFailedError(f"{label} enemy_ids must be non-empty strings")
        weather = mission.get("weather")
        if weather is not None and (not isinstance(weather, str) or weather not in WEATHER_PRESET_IDS):
            raise ValidationFailedError(f"{label} has invalid weather preset")
        for optional_text in ("time_of_day", "setting"):
            raw_text = mission.get(optional_text)
            if raw_text is not None and (not isinstance(raw_text, str) or not raw_text.strip()):
                raise ValidationFailedError(f"{label} {optional_text} must be a non-empty string")
        map_id = mission.get("map_id")
        site_id = mission.get("site_id")
        for field_name, value in (("map_id", map_id), ("site_id", site_id)):
            if value is not None and (not isinstance(value, str) or not value):
                raise ValidationFailedError(f"{label} {field_name} must be a non-empty string")
        if enemies is not None:
            for enemy_id in enemy_ids:
                if enemy_id not in enemies:
                    raise ValidationFailedError(f"{label} references unknown enemy {enemy_id!r}")
        if eras is not None and mission.get("era") not in eras:
            raise ValidationFailedError(f"{label} references unknown era {mission.get('era')!r}")
        site_def: Optional[Dict[str, Any]] = None
        if maps is not None:
            if not isinstance(map_id, str) or not map_id or not isinstance(site_id, str) or not site_id:
                raise ValidationFailedError(f"{label} must bind map_id and site_id")
            map_def = maps.get(map_id)
            if not isinstance(map_def, dict):
                raise ValidationFailedError(f"{label} references unknown map {map_id!r}")
            site_def = (map_def.get("sites") or {}).get(site_id)
            if not isinstance(site_def, dict):
                raise ValidationFailedError(f"{label} references unknown site {site_id!r}")
            if mission.get("era") != map_def.get("era"):
                raise ValidationFailedError(f"{label} era does not match map era")
            if weather is None or not isinstance(weather, str) or weather not in WEATHER_PRESET_IDS:
                raise ValidationFailedError(f"{label} must bind a valid weather preset")
            if len(enemy_ids) > len(site_def.get("enemy_spawns", [])):
                raise ValidationFailedError(f"{label} has more enemies than site spawn anchors")
            site_key = (map_id, site_id)
            shared = mission.get("shared_sector") is True
            if site_key in bound_sites:
                previous_id, previous_shared = bound_sites[site_key]
                if not (shared and previous_shared):
                    raise ValidationFailedError(
                        f"{label} reuses site {site_id!r} already bound by {previous_id!r}"
                    )
            else:
                bound_sites[site_key] = (mission_id, shared)
        map_def_for_site = _map_for_site(maps, site_id) if maps is not None else None
        _validate_mission_camp(label, mission, site_def, map_def_for_site)
        _validate_mission_objectives(label, mission, site_def, map_def_for_site)
        _validate_mission_assault(label, mission, site_def, map_def_for_site)
        _validate_mission_defense(label, mission, site_def, map_def_for_site)
        _validate_mission_order_fields(label, mission, enemies)
        if maps is not None:
            composition = (map_id, weather, tuple(enemy_ids))
            if composition in compositions:
                raise ValidationFailedError(f"{label} duplicates another mission composition")
            compositions[composition] = mission_id


def _map_for_site(maps: Optional[Dict[str, Any]], site_id: Any) -> Optional[Dict[str, Any]]:
    if not isinstance(maps, dict) or not isinstance(site_id, str) or not site_id:
        return None
    for map_def in maps.values():
        if not isinstance(map_def, dict):
            continue
        sites = map_def.get("sites")
        if isinstance(sites, dict) and site_id in sites:
            return map_def
    return None


def _validate_site_point_list(
    points: Any,
    label: str,
    site_def: Optional[Dict[str, Any]],
    map_def: Optional[Dict[str, Any]],
    minimum: int,
    maximum: int,
) -> None:
    if not isinstance(points, list) or len(points) < minimum or len(points) > maximum:
        raise ValidationFailedError(f"{label} must be a list of {minimum}-{maximum} points")
    parsed: List[Tuple[float, float]] = []
    for index, raw in enumerate(points):
        parsed.append(_require_point(raw, f"{label}[{index}]"))
    if site_def is None or map_def is None:
        return
    center = _require_point(site_def.get("center"), f"{label} site center")
    radius = _require_positive(site_def.get("radius"), f"{label} site radius")
    water = map_def.get("water")
    half_extent = _require_positive(map_def.get("half_extent"), f"{label} map half_extent")
    for index, point in enumerate(parsed):
        if math.hypot(point[0] - center[0], point[1] - center[1]) > radius:
            raise ValidationFailedError(f"{label}[{index}] outside site radius")
        _require_in_bounds(point, half_extent, f"{label}[{index}]")
        if isinstance(water, dict) and _point_in_water(point, water):
            raise ValidationFailedError(f"{label}[{index}] overlaps water")


def _road_edge_clearance(point: Tuple[float, float], map_def: Dict[str, Any]) -> float:
    best = 1.0e9
    for raw_road in map_def.get("roads", []):
        if not isinstance(raw_road, dict):
            continue
        a = _require_point(raw_road.get("from"), "map road from")
        b = _require_point(raw_road.get("to"), "map road to")
        width = _require_positive(raw_road.get("width"), "map road width")
        distance, _ = _point_segment_distance(point[0], point[1], a[0], a[1], b[0], b[1])
        best = min(best, distance - width * 0.5)
    return best


def _water_clearance(point: Tuple[float, float], water: Dict[str, Any]) -> float:
    pond = water.get("pond", {})
    if isinstance(pond, dict) and pond:
        pond_center = _require_point(pond.get("center"), "pond center")
        rx, rz = _require_size(pond.get("radii"), "pond radii")
        dx = (point[0] - pond_center[0]) / rx
        dz = (point[1] - pond_center[1]) / rz
        pond_gap = (math.hypot(dx, dz) - 1.0) * min(rx, rz)
    else:
        pond_gap = 1.0e9
    creek = water.get("creek", [])
    creek_gap = 1.0e9
    if isinstance(creek, list) and len(creek) >= 2:
        creek_points = [_require_point(raw, f"creek[{i}]") for i, raw in enumerate(creek)]
        for i in range(len(creek_points) - 1):
            ax, az = creek_points[i]
            bx, bz = creek_points[i + 1]
            distance, _ = _point_segment_distance(point[0], point[1], ax, az, bx, bz)
            creek_gap = min(creek_gap, distance)
    return min(pond_gap, creek_gap)


def _mission_camp_radius(mission: Dict[str, Any]) -> float:
    camp = mission.get("camp")
    if isinstance(camp, dict) and _is_number(camp.get("radius")):
        return float(camp["radius"])
    return 22.0


def _mission_camp_safe_radius(mission: Dict[str, Any]) -> float:
    camp = mission.get("camp")
    if isinstance(camp, dict) and _is_number(camp.get("safe_radius")):
        return float(camp["safe_radius"])
    return _mission_camp_radius(mission) + 10.0


def _validate_mission_camp(
    label: str,
    mission: Dict[str, Any],
    site_def: Optional[Dict[str, Any]],
    map_def: Optional[Dict[str, Any]],
) -> None:
    camp = mission.get("camp")
    if camp is None:
        return
    if not isinstance(camp, dict):
        raise ValidationFailedError(f"{label} camp must be an object")
    camp_label = _require_text(camp, "label", f"{label} camp")
    if len(camp_label.strip()) < 4:
        raise ValidationFailedError(f"{label} camp label is too short")
    camp_description = _require_text(camp, "description", f"{label} camp")
    if len(camp_description.strip()) < 8:
        raise ValidationFailedError(f"{label} camp description is too short")
    radius = _require_range(camp.get("radius"), f"{label} camp radius", 8.0, 40.0)
    if "safe_radius" in camp:
        safe_radius = _require_range(camp.get("safe_radius"), f"{label} camp safe_radius", 12.0, 70.0)
        if safe_radius < radius + 4.0:
            raise ValidationFailedError(f"{label} camp safe_radius must clear camp radius")
    if "spawn_positions" not in camp:
        return
    spawns = camp.get("spawn_positions")
    if not isinstance(spawns, list) or not (4 <= len(spawns) <= 8):
        raise ValidationFailedError(f"{label} camp spawn_positions must contain 4-8 points")
    parsed: List[Tuple[float, float]] = []
    for index, raw in enumerate(spawns):
        point = _require_point(raw, f"{label} camp spawn_positions[{index}]")
        parsed.append(point)
    if site_def is None or map_def is None:
        return
    center = _require_point(site_def.get("staging_center"), f"{label} camp staging center")
    site_center = _require_point(site_def.get("center"), f"{label} camp site center")
    site_radius = _require_positive(site_def.get("radius"), f"{label} camp site radius")
    half_extent = _require_positive(map_def.get("half_extent"), f"{label} camp map half_extent")
    water = map_def.get("water")
    for index, point in enumerate(parsed):
        if math.hypot(point[0] - site_center[0], point[1] - site_center[1]) > site_radius:
            raise ValidationFailedError(f"{label} camp spawn_positions[{index}] outside site radius")
        _require_in_bounds(point, half_extent, f"{label} camp spawn_positions[{index}]")
        if math.hypot(point[0] - center[0], point[1] - center[1]) > max(1.0, radius - 0.5):
            raise ValidationFailedError(f"{label} camp spawn_positions[{index}] outside camp radius")
        if _road_edge_clearance(point, map_def) < 1.2:
            raise ValidationFailedError(f"{label} camp spawn_positions[{index}] overlaps road")
        if isinstance(water, dict) and _water_clearance(point, water) < 4.0:
            raise ValidationFailedError(f"{label} camp spawn_positions[{index}] overlaps water")
        for other_index in range(index):
            other = parsed[other_index]
            if math.hypot(point[0] - other[0], point[1] - other[1]) < 1.5:
                raise ValidationFailedError(f"{label} camp spawn_positions are too close together")


def _validate_mission_objectives(
    label: str,
    mission: Dict[str, Any],
    site_def: Optional[Dict[str, Any]],
    map_def: Optional[Dict[str, Any]],
) -> None:
    objectives = mission.get("objectives")
    if objectives is None:
        return
    if not isinstance(objectives, list):
        raise ValidationFailedError(f"{label} objectives must be a list")
    template = mission.get("objective_template") or []
    if not (4 <= len(objectives) <= 8):
        raise ValidationFailedError(f"{label} objectives must contain 4-8 entries")
    if len(objectives) != len(template):
        raise ValidationFailedError(f"{label} objectives must match objective_template length")
    descriptions = mission.get("objective_descriptions")
    parsed_positions: List[Tuple[float, float]] = []
    radii: List[float] = []
    kinds: List[str] = []
    enemy_total = 0
    all_enemy_points: List[Tuple[float, float]] = []
    for index, raw in enumerate(objectives):
        if not isinstance(raw, dict):
            raise ValidationFailedError(f"{label} objectives[{index}] must be an object")
        obj_label = f"{label} objectives[{index}]"
        kind = _require_text(raw, "kind", obj_label)
        if kind not in SUPPORTED_OBJECTIVE_KINDS:
            raise ValidationFailedError(f"{obj_label} has unsupported kind {kind!r}")
        if index < len(template) and kind != template[index]:
            raise ValidationFailedError(f"{obj_label} kind does not match objective_template")
        description = _require_text(raw, "description", obj_label)
        if isinstance(descriptions, list) and index < len(descriptions) and description != descriptions[index]:
            raise ValidationFailedError(f"{obj_label} description does not match objective_descriptions")
        _require_text(raw, "label", obj_label)
        prop = raw.get("prop")
        if prop is not None and prop != "" and (not isinstance(prop, str) or prop not in OBJECTIVE_PROP_IDS):
            raise ValidationFailedError(f"{obj_label} has invalid prop id")
        if "optional" in raw and not isinstance(raw.get("optional"), bool):
            raise ValidationFailedError(f"{obj_label} optional must be a boolean")
        radius = _require_range(raw.get("radius"), f"{obj_label} radius", 4.0, 30.0)
        if kind == "extract":
            if index != len(objectives) - 1:
                raise ValidationFailedError(f"{obj_label} extract objective must be last")
            if "position" in raw:
                raise ValidationFailedError(f"{obj_label} extract must use site extraction")
            positions_value = None
        else:
            if kind == "extract":
                raise ValidationFailedError(f"{obj_label} only one extract objective allowed")
            if "position" not in raw:
                raise ValidationFailedError(f"{obj_label} missing position")
            positions_value = _require_point(raw.get("position"), f"{obj_label} position")
            parsed_positions.append(positions_value)
        radii.append(radius)
        kinds.append(kind)
        if "hold_seconds" in raw:
            _require_range(raw.get("hold_seconds"), f"{obj_label} hold_seconds", 0.0, 15.0)
        if kind in ("defend", "hold"):
            if "duration_seconds" not in raw:
                raise ValidationFailedError(f"{obj_label} defend duration_seconds required")
            _require_range(raw.get("duration_seconds"), f"{obj_label} duration_seconds", 1.0, 60.0)
        elif "duration_seconds" in raw:
            _require_range(raw.get("duration_seconds"), f"{obj_label} duration_seconds", 1.0, 60.0)
        enemies = raw.get("enemy_positions", [])
        if not isinstance(enemies, list) or len(enemies) > 6:
            raise ValidationFailedError(f"{obj_label} enemy_positions must be a list of at most 6 points")
        if kind == "clear" and len(enemies) < 2:
            raise ValidationFailedError(f"{obj_label} clear objective requires at least 2 enemy_positions")
        enemy_points: List[Tuple[float, float]] = []
        for enemy_index, enemy_raw in enumerate(enemies):
            enemy_point = _require_point(enemy_raw, f"{obj_label} enemy_positions[{enemy_index}]")
            enemy_points.append(enemy_point)
            if positions_value is not None:
                distance = math.hypot(enemy_point[0] - positions_value[0], enemy_point[1] - positions_value[1])
                if distance < 2.0 or distance > 32.0:
                    raise ValidationFailedError(f"{obj_label} enemy_positions[{enemy_index}] must stay near objective")
        enemy_total += len(enemy_points)
        all_enemy_points.extend(enemy_points)
        if site_def is None or map_def is None:
            continue
        site_center = _require_point(site_def.get("center"), f"{obj_label} site center")
        site_radius = _require_positive(site_def.get("radius"), f"{obj_label} site radius")
        half_extent = _require_positive(map_def.get("half_extent"), f"{obj_label} map half_extent")
        water = map_def.get("water")
        camp_center = _require_point(site_def.get("staging_center"), f"{obj_label} staging center")
        camp_radius = _mission_camp_radius(mission)
        if positions_value is not None:
            position = positions_value
            if math.hypot(position[0] - site_center[0], position[1] - site_center[1]) > site_radius:
                raise ValidationFailedError(f"{obj_label} position outside site radius")
            _require_in_bounds(position, half_extent, f"{obj_label} position")
            if isinstance(water, dict) and _water_clearance(position, water) < 8.0:
                raise ValidationFailedError(f"{obj_label} position overlaps water")
            final_entry_exempt_from_road = (
                index == len(objectives) - 2 and isinstance(mission.get("assault"), dict)
            )
            if not final_entry_exempt_from_road and _road_edge_clearance(position, map_def) < 4.0:
                raise ValidationFailedError(f"{obj_label} position overlaps road")
            if math.hypot(position[0] - camp_center[0], position[1] - camp_center[1]) < camp_radius + radius + 10.0:
                raise ValidationFailedError(f"{obj_label} position too close to allied camp")
        for enemy_index, enemy_point in enumerate(enemy_points):
            if math.hypot(enemy_point[0] - site_center[0], enemy_point[1] - site_center[1]) > site_radius:
                raise ValidationFailedError(f"{obj_label} enemy_positions[{enemy_index}] outside site radius")
            _require_in_bounds(enemy_point, half_extent, f"{obj_label} enemy_positions[{enemy_index}]")
            if isinstance(water, dict) and _water_clearance(enemy_point, water) < 6.0:
                raise ValidationFailedError(f"{obj_label} enemy_positions[{enemy_index}] overlaps water")
            if math.hypot(enemy_point[0] - camp_center[0], enemy_point[1] - camp_center[1]) < _mission_camp_safe_radius(mission) + 4.0:
                raise ValidationFailedError(f"{obj_label} enemy_positions[{enemy_index}] inside camp safe radius")
            for other_index in range(enemy_index):
                other = enemy_points[other_index]
                if math.hypot(enemy_point[0] - other[0], enemy_point[1] - other[1]) < 2.0:
                    raise ValidationFailedError(f"{obj_label} enemy_positions are too close together")
    if kinds and kinds[-1] != "extract":
        raise ValidationFailedError(f"{label} objectives must end with extract")
    if kinds.count("extract") != 1:
        raise ValidationFailedError(f"{label} objectives must contain exactly one extract")
    if enemy_total > 40:
        raise ValidationFailedError(f"{label} has too many objective garrison enemies")
    non_extract_count = len(objectives) - 1
    if non_extract_count < 4:
        raise ValidationFailedError(f"{label} needs at least 4 tactical objectives before extraction")
    if site_def is None or map_def is None:
        return
    key_index = non_extract_count - 1
    key_position = parsed_positions[key_index]
    site_center = _require_point(site_def.get("center"), f"{label} site center")
    site_radius = _require_positive(site_def.get("radius"), f"{label} site radius")
    half_extent = _require_positive(map_def.get("half_extent"), f"{label} map half_extent")
    water = map_def.get("water")
    camp_center = _require_point(site_def.get("staging_center"), f"{label} staging center")
    extraction = _require_point(site_def.get("extraction"), f"{label} extraction")
    assault = mission.get("assault")
    if isinstance(assault, dict) and "position" in assault:
        assault_pos = _require_point(assault.get("position"), f"{label} assault position")
        if math.hypot(key_position[0] - assault_pos[0], key_position[1] - assault_pos[1]) > 0.5:
            raise ValidationFailedError(f"{label} final objective must match assault position")
    for index, position in enumerate(parsed_positions):
        radius = radii[index]
        if index != key_index:
            if math.hypot(position[0] - key_position[0], position[1] - key_position[1]) < radius + radii[key_index] + 8.0:
                raise ValidationFailedError(f"{label} objectives[{index}] overlaps final objective clearance")
            if math.hypot(position[0] - extraction[0], position[1] - extraction[1]) < radius + 10.0:
                raise ValidationFailedError(f"{label} objectives[{index}] overlaps extraction")
            if math.hypot(position[0] - camp_center[0], position[1] - camp_center[1]) < _mission_camp_safe_radius(mission) + radius + 6.0:
                raise ValidationFailedError(f"{label} objectives[{index}] too close to camp safe radius")
            for anchor_index, anchor_raw in enumerate(site_def.get("objectives", [])[1:], start=1):
                anchor = _require_point(anchor_raw, f"{label} site objective anchor[{anchor_index}]")
                if math.hypot(position[0] - anchor[0], position[1] - anchor[1]) < radius + 6.0:
                    raise ValidationFailedError(f"{label} objectives[{index}] overlaps site dressing anchor")
        for other_index in range(index):
            other = parsed_positions[other_index]
            if math.hypot(position[0] - other[0], position[1] - other[1]) < radius + radii[other_index] + 8.0:
                raise ValidationFailedError(f"{label} objectives[{index}] overlaps objectives[{other_index}]")
    # All key points still need bounds/site/water sanity even for the finale.
    if math.hypot(key_position[0] - site_center[0], key_position[1] - site_center[1]) > site_radius:
        raise ValidationFailedError(f"{label} final objective outside site radius")
    _require_in_bounds(key_position, half_extent, f"{label} final objective")
    if isinstance(water, dict) and _water_clearance(key_position, water) < 8.0:
        raise ValidationFailedError(f"{label} final objective overlaps water")


def _validate_mission_assault(
    label: str,
    mission: Dict[str, Any],
    site_def: Optional[Dict[str, Any]],
    map_def: Optional[Dict[str, Any]],
) -> None:
    assault = mission.get("assault")
    if assault is None:
        return
    if not isinstance(assault, dict):
        raise ValidationFailedError(f"{label} assault must be an object")
    _require_text(assault, "label", f"{label} assault")
    if len(str(assault.get("label", "")).strip()) < 4:
        raise ValidationFailedError(f"{label} assault label is too short")
    if "position" in assault:
        position = _require_point(assault.get("position"), f"{label} assault position")
        if site_def is not None and map_def is not None:
            center = _require_point(site_def.get("center"), f"{label} assault site center")
            radius = _require_positive(site_def.get("radius"), f"{label} assault site radius")
            if math.hypot(position[0] - center[0], position[1] - center[1]) > radius:
                raise ValidationFailedError(f"{label} assault position outside site radius")
            half_extent = _require_positive(map_def.get("half_extent"), f"{label} assault map half_extent")
            _require_in_bounds(position, half_extent, f"{label} assault position")
            water = map_def.get("water")
            if isinstance(water, dict) and _point_in_water(position, water):
                raise ValidationFailedError(f"{label} assault position overlaps water")
    if "radius" in assault:
        _require_range(assault.get("radius"), f"{label} assault radius", 4.0, 80.0)
    if "leash_radius" in assault:
        _require_range(assault.get("leash_radius"), f"{label} assault leash_radius", 20.0, 140.0)
    garrison = assault.get("garrison_positions")
    _validate_site_point_list(
        garrison, f"{label} assault garrison_positions", site_def, map_def, minimum=8, maximum=24
    )


def _validate_mission_defense(
    label: str,
    mission: Dict[str, Any],
    site_def: Optional[Dict[str, Any]],
    map_def: Optional[Dict[str, Any]],
) -> None:
    defense = mission.get("defense")
    if defense is None:
        return
    if not isinstance(defense, dict):
        raise ValidationFailedError(f"{label} defense must be an object")
    waves = defense.get("waves")
    if not isinstance(waves, list) or not (2 <= len(waves) <= 4):
        raise ValidationFailedError(f"{label} defense waves must contain 2-4 waves")
    for index, raw_wave in enumerate(waves):
        if isinstance(raw_wave, bool) or not isinstance(raw_wave, int):
            raise ValidationFailedError(f"{label} defense waves[{index}] must be an integer")
        if raw_wave < 1 or raw_wave > 12:
            raise ValidationFailedError(f"{label} defense waves[{index}] must be between 1 and 12")
    if "wave_delay_seconds" in defense:
        _require_range(defense.get("wave_delay_seconds"), f"{label} defense wave_delay_seconds", 0.5, 60.0)
    if "bonus_xp_percent" in defense:
        _require_range(defense.get("bonus_xp_percent"), f"{label} defense bonus_xp_percent", 0.0, 1.0)
    if "label" in defense:
        _require_text(defense, "label", f"{label} defense")
    if "wave_spawn_positions" in defense:
        _validate_site_point_list(
            defense.get("wave_spawn_positions"),
            f"{label} defense wave_spawn_positions",
            site_def,
            map_def,
            minimum=2,
            maximum=16,
        )
        if site_def is not None and map_def is not None:
            camp_center = _require_point(site_def.get("staging_center"), f"{label} defense camp center")
            safe_radius = _mission_camp_safe_radius(mission)
            for index, raw in enumerate(defense.get("wave_spawn_positions", [])):
                point = _require_point(raw, f"{label} defense wave_spawn_positions[{index}]")
                if math.hypot(point[0] - camp_center[0], point[1] - camp_center[1]) < safe_radius + 4.0:
                    raise ValidationFailedError(
                        f"{label} defense wave_spawn_positions[{index}] inside camp safe radius"
                    )


def _validate_mission_order_fields(
    label: str,
    mission: Dict[str, Any],
    enemies: Optional[Dict[str, Any]],
) -> None:
    if "shared_sector" in mission and not isinstance(mission["shared_sector"], bool):
        raise ValidationFailedError(f"{label} shared_sector must be a boolean")
    player_sides: List[str] = []
    if "side_selectable" in mission:
        if not isinstance(mission["side_selectable"], bool):
            raise ValidationFailedError(f"{label} side_selectable must be a boolean")
        if mission["side_selectable"]:
            raw_sides = mission.get("player_sides")
            if (
                not isinstance(raw_sides, list)
                or len(raw_sides) != 2
                or set(raw_sides) != {"british_commonwealth", "german_empire"}
            ):
                raise ValidationFailedError(
                    f"{label} side_selectable mission must list both ww1 player_sides"
                )
            player_sides = [str(side) for side in raw_sides]
            anchor_side = mission.get("anchor_side")
            if anchor_side not in player_sides:
                raise ValidationFailedError(f"{label} anchor_side must be a selectable side")
            _require_text(mission, "sector_id", label)
    if mission.get("side_selectable") is True and "enemy_ids_by_player_side" not in mission:
        raise ValidationFailedError(f"{label} side_selectable mission requires enemy_ids_by_player_side")
    if "enemy_ids_by_player_side" in mission:
        mapping = mission["enemy_ids_by_player_side"]
        if not isinstance(mapping, dict) or not mapping:
            raise ValidationFailedError(f"{label} enemy_ids_by_player_side must be a non-empty object")
        expected_sides = set(player_sides) if player_sides else set(mapping)
        if set(mapping) != expected_sides:
            raise ValidationFailedError(f"{label} enemy_ids_by_player_side keys must match player_sides")
        for side, ids in mapping.items():
            if not isinstance(ids, list) or not ids or any(
                not isinstance(enemy_id, str) or not enemy_id for enemy_id in ids
            ):
                raise ValidationFailedError(
                    f"{label} enemy_ids_by_player_side[{side!r}] must be a non-empty list of ids"
                )
            if enemies is not None:
                for enemy_id in ids:
                    if enemy_id not in enemies:
                        raise ValidationFailedError(
                            f"{label} enemy_ids_by_player_side[{side!r}] references unknown enemy {enemy_id!r}"
                        )
    if "optional_objective_indices" in mission:
        indices = mission["optional_objective_indices"]
        template = mission.get("objective_template") or []
        if not isinstance(indices, list):
            raise ValidationFailedError(f"{label} optional_objective_indices must be a list")
        seen: set[int] = set()
        for raw_index in indices:
            if isinstance(raw_index, bool) or not isinstance(raw_index, int):
                raise ValidationFailedError(f"{label} optional_objective_indices must contain integers")
            if raw_index < 0 or raw_index >= len(template):
                raise ValidationFailedError(f"{label} optional objective index out of range")
            if raw_index in seen:
                raise ValidationFailedError(f"{label} optional objective index duplicated")
            if template[raw_index] == "extract":
                raise ValidationFailedError(f"{label} optional objective cannot be extract")
            seen.add(raw_index)


def validate_kit_patterns(data: Any) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("kit_patterns.json must be a non-empty object")
    allowed = {
        "schema",
        "capability_count",
        "mod_family_count",
        "pattern_count",
        "crew_task_template_count",
        "kit_tiers",
        "tier_caps",
        "capability_rating_range",
        "modifier_scale",
        "modifier_factor_clamp",
        "min_kit_items",
        "max_kit_items",
        "max_mods_per_kit",
        "max_traits",
        "black_powder_policies",
        "generic_sources",
        "capabilities",
        "mod_families",
        "patterns",
        "crew_task_templates",
    }
    extra = sorted(set(data.keys()) - allowed)
    if extra:
        raise ValidationFailedError(f"kit_patterns.json has unknown field(s): {extra}")
    missing = [key for key in allowed if key not in data]
    if missing:
        raise ValidationFailedError(f"kit_patterns.json missing field(s): {missing}")
    if data.get("schema") != KIT_PATTERNS_SCHEMA:
        raise ValidationFailedError(f"kit_patterns schema must be {KIT_PATTERNS_SCHEMA!r}")
    for key, expected in (
        ("capability_count", len(KIT_CAPABILITY_IDS)),
        ("mod_family_count", len(KIT_MOD_FAMILY_IDS)),
        ("pattern_count", len(KIT_PATTERN_IDS)),
        ("crew_task_template_count", len(KIT_CREW_TASK_IDS)),
        ("modifier_scale", 100),
        ("min_kit_items", 3),
        ("max_kit_items", 7),
        ("max_mods_per_kit", 2),
        ("max_traits", 3),
    ):
        value = data.get(key)
        if isinstance(value, bool) or not isinstance(value, int) or value != expected:
            raise ValidationFailedError(f"kit_patterns {key} must be {expected}")
    if data.get("kit_tiers") != list(KIT_TIERS):
        raise ValidationFailedError("kit_patterns kit_tiers mismatch")
    if data.get("black_powder_policies") != list(KIT_BLACK_POWDER_POLICIES):
        raise ValidationFailedError("kit_patterns black_powder_policies mismatch")
    if data.get("generic_sources") != list(KIT_GENERIC_SOURCES):
        raise ValidationFailedError("kit_patterns generic_sources mismatch")
    if data.get("capability_rating_range") != [0, 6]:
        raise ValidationFailedError("kit_patterns capability_rating_range must be [0, 6]")
    if data.get("modifier_factor_clamp") != [75, 125]:
        raise ValidationFailedError("kit_patterns modifier_factor_clamp must be [75, 125]")
    tier_caps = data.get("tier_caps")
    if not isinstance(tier_caps, dict) or set(tier_caps) != {
        "max_tier_total_gain",
        "max_tier_domain_gain",
    }:
        raise ValidationFailedError("kit_patterns tier_caps shape invalid")
    if tier_caps.get("max_tier_total_gain") != 0.2 or tier_caps.get("max_tier_domain_gain") != 1:
        raise ValidationFailedError("kit_patterns tier_caps must be 0.20 total and 1 domain")
    capabilities = data.get("capabilities")
    if not isinstance(capabilities, list) or len(capabilities) != len(KIT_CAPABILITY_IDS):
        raise ValidationFailedError("kit_patterns capabilities must list 14 entries")
    seen_caps: List[str] = []
    for index, raw in enumerate(capabilities):
        if not isinstance(raw, dict) or set(raw.keys()) != {"id", "label", "kind"}:
            raise ValidationFailedError(f"kit_patterns capability[{index}] shape invalid")
        for field in ("id", "label", "kind"):
            if not isinstance(raw.get(field), str) or not raw[field].strip():
                raise ValidationFailedError(f"kit_patterns capability[{index}] {field} invalid")
        if raw["id"] in seen_caps:
            raise ValidationFailedError(f"kit_patterns duplicate capability {raw['id']!r}")
        seen_caps.append(raw["id"])
    if set(seen_caps) != set(KIT_CAPABILITY_IDS):
        raise ValidationFailedError("kit_patterns capabilities mismatch canonical ids")
    families = data.get("mod_families")
    if not isinstance(families, dict) or set(families) != set(KIT_MOD_FAMILY_IDS):
        raise ValidationFailedError("kit_patterns mod_families must define 6 families")
    for family_id, raw in families.items():
        if not isinstance(raw, dict) or set(raw.keys()) != {"id", "label", "modifiers", "summary"}:
            raise ValidationFailedError(f"kit_patterns mod family {family_id} shape invalid")
        if raw.get("id") != family_id:
            raise ValidationFailedError(f"kit_patterns mod family {family_id} id mismatch")
        for field in ("label", "summary"):
            if not isinstance(raw.get(field), str) or not raw[field].strip():
                raise ValidationFailedError(f"kit_patterns mod family {family_id} {field} invalid")
        modifiers = raw.get("modifiers")
        if not isinstance(modifiers, dict) or not modifiers:
            raise ValidationFailedError(f"kit_patterns mod family {family_id} modifiers invalid")
        for cap, percent in modifiers.items():
            if cap not in KIT_CAPABILITY_IDS or isinstance(percent, bool) or not isinstance(percent, int) or percent <= 0:
                raise ValidationFailedError(f"kit_patterns mod family {family_id} modifier invalid")
    patterns = data.get("patterns")
    if not isinstance(patterns, dict) or set(patterns) != set(KIT_PATTERN_IDS):
        raise ValidationFailedError("kit_patterns patterns must define 10 patterns")
    affinity = set(KIT_CAPABILITY_IDS) | set(KIT_MOD_FAMILY_IDS)
    for pattern_id, raw in patterns.items():
        required = {"id", "label", "summary", "core_caps", "core_any", "default_mods"}
        if not isinstance(raw, dict) or set(raw.keys()) != required:
            raise ValidationFailedError(f"kit_patterns pattern {pattern_id} shape invalid")
        if raw.get("id") != pattern_id:
            raise ValidationFailedError(f"kit_patterns pattern {pattern_id} id mismatch")
        for field in ("label", "summary"):
            if not isinstance(raw.get(field), str) or not raw[field].strip():
                raise ValidationFailedError(f"kit_patterns pattern {pattern_id} {field} invalid")
        core_caps = raw.get("core_caps")
        if not isinstance(core_caps, dict) or not core_caps:
            raise ValidationFailedError(f"kit_patterns pattern {pattern_id} core_caps invalid")
        for cap, minimum in core_caps.items():
            if cap not in KIT_CAPABILITY_IDS or isinstance(minimum, bool) or not isinstance(minimum, int) or not 1 <= minimum <= 6:
                raise ValidationFailedError(f"kit_patterns pattern {pattern_id} core_caps invalid")
        core_any = raw.get("core_any")
        if not isinstance(core_any, list):
            raise ValidationFailedError(f"kit_patterns pattern {pattern_id} core_any invalid")
        for alternative in core_any:
            if not isinstance(alternative, dict) or not alternative:
                raise ValidationFailedError(f"kit_patterns pattern {pattern_id} core_any entry invalid")
            for cap, minimum in alternative.items():
                if cap not in KIT_CAPABILITY_IDS or isinstance(minimum, bool) or not isinstance(minimum, int) or not 1 <= minimum <= 6:
                    raise ValidationFailedError(f"kit_patterns pattern {pattern_id} core_any entry invalid")
        default_mods = raw.get("default_mods")
        if (
            not isinstance(default_mods, list)
            or not default_mods
            or len(set(default_mods)) != len(default_mods)
            or any(not isinstance(entry, str) or entry not in affinity for entry in default_mods)
        ):
            raise ValidationFailedError(f"kit_patterns pattern {pattern_id} default_mods invalid")
    templates = data.get("crew_task_templates")
    if not isinstance(templates, dict) or set(templates) != set(KIT_CREW_TASK_IDS):
        raise ValidationFailedError("kit_patterns crew_task_templates must define 9 templates")
    for task_id, raw in templates.items():
        if not isinstance(raw, dict) or set(raw.keys()) != {"id", "purpose", "default_caps", "fallback_model"}:
            raise ValidationFailedError(f"kit_patterns crew task template {task_id} shape invalid")
        if raw.get("id") != task_id or raw.get("fallback_model") != "generic_slower":
            raise ValidationFailedError(f"kit_patterns crew task template {task_id} values invalid")
        if not isinstance(raw.get("purpose"), str) or not raw["purpose"].strip():
            raise ValidationFailedError(f"kit_patterns crew task template {task_id} purpose invalid")
        caps = raw.get("default_caps")
        if (
            not isinstance(caps, list)
            or not caps
            or len(set(caps)) != len(caps)
            or any(not isinstance(cap, str) or cap not in KIT_CAPABILITY_IDS for cap in caps)
        ):
            raise ValidationFailedError(f"kit_patterns crew task template {task_id} default_caps invalid")


def load_kit_patterns(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("kit_patterns.json", data_dir)
    validate_kit_patterns(data)
    return data


def load_eras(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("eras.json", data_dir)
    validate_eras(data)
    return data


def load_weapons(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("weapons.json", data_dir)
    validate_weapons(data)
    return data


def load_enemies(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("enemies.json", data_dir)
    validate_enemies(data)
    return data


def load_maps(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    data = load_json("maps.json", data_dir)
    eras = load_eras(data_dir) if (base / "eras.json").exists() else None
    validate_maps(data, eras=eras)
    return data


def load_missions(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    data = load_json("missions.json", data_dir)
    maps = load_maps(data_dir) if (base / "maps.json").exists() else None
    enemies = load_enemies(data_dir) if (base / "enemies.json").exists() else None
    eras = load_eras(data_dir) if (base / "eras.json").exists() else None
    validate_missions(data, maps=maps, enemies=enemies, eras=eras)
    return data


def load_all_content(data_dir: Optional[Path] = None) -> Dict[str, Dict[str, Any]]:
    eras = load_eras(data_dir)
    weapons = load_weapons(data_dir)
    enemies = load_enemies(data_dir)
    maps = load_maps(data_dir)
    validate_maps(maps, eras=eras)
    missions = load_json("missions.json", data_dir)
    validate_missions(missions, maps=maps, enemies=enemies, eras=eras)
    return {
        "eras": eras,
        "weapons": weapons,
        "enemies": enemies,
        "maps": maps,
        "missions": missions,
    }


def load_era_config(era_id: str, data_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    return load_eras(data_dir).get(era_id)


def load_weapon_config(weapon_id: str, data_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    return load_weapons(data_dir).get(weapon_id)


def load_enemy_config(enemy_id: str, data_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    return load_enemies(data_dir).get(enemy_id)


WEAPON_BY_CLASS = {
    "vanguard": "smle_no1_mk3",
    "marksman": "smle_no1_mk3",
    "support": "webley_mk6",
    "specialist": "smle_no1_mk3",
}
WEAPON_BY_CLASS_BY_SIDE = {
    "vanguard": {"british_commonwealth": "smle_no1_mk3", "german_empire": "gewehr_98"},
    "marksman": {"british_commonwealth": "smle_no1_mk3", "german_empire": "gewehr_98"},
    "support": {"british_commonwealth": "webley_mk6", "german_empire": "luger_p08"},
    "specialist": {"british_commonwealth": "smle_no1_mk3", "german_empire": "gewehr_98"},
}
PLAYER_SIDES = ("british_commonwealth", "german_empire")


def get_weapon_by_class(
    class_type: str,
    data_dir: Optional[Path] = None,
    player_side: str = "british_commonwealth",
) -> Optional[Dict[str, Any]]:
    by_side = WEAPON_BY_CLASS_BY_SIDE.get(class_type, WEAPON_BY_CLASS_BY_SIDE["vanguard"])
    weapon_id = by_side.get(player_side, WEAPON_BY_CLASS.get(class_type, "smle_no1_mk3"))
    return load_weapon_config(weapon_id, data_dir)


def load_legacy_ww2_content(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    """Load the temporary legacy WW2 catalogs still used by the legacy mission scene."""
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    files = {
        "eras": "legacy_ww2_eras.json",
        "weapons": "legacy_ww2_weapons.json",
        "enemies": "legacy_ww2_enemies.json",
        "maps": "legacy_ww2_maps.json",
        "missions": "legacy_ww2_missions.json",
    }
    loaded = {key: load_json(name, base) for key, name in files.items()}
    validate_eras(loaded["eras"])
    validate_weapons(loaded["weapons"])
    validate_enemies(loaded["enemies"])
    validate_maps(loaded["maps"], eras=loaded["eras"])
    validate_missions(
        loaded["missions"],
        maps=loaded["maps"],
        enemies=loaded["enemies"],
        eras=loaded["eras"],
    )
    return loaded



COMPANY_CAPABILITY_DOMAINS = (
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
COMPANY_TRAIT_IDS = (
    "steady_nerves",
    "keen_eye",
    "strong_back",
    "quick_hands",
    "iron_gut",
    "field_wise",
    "gentle_hands",
    "stretcher_bearer",
    "swift_step",
    "short_sighted",
    "hard_of_hearing",
    "game_leg",
    "by_the_book",
    "green",
    "shaky_hands",
    "loud_footed",
)
COMPANY_TRAIT_SPEC = {
    "steady_nerves": ("positive", False, "Steady Nerves", {"precision": 110, "overwatch": 110}, {}),
    "keen_eye": ("positive", False, "Keen Eye", {"precision": 108, "recon": 115}, {}),
    "strong_back": ("positive", False, "Strong Back", {"armor": 112, "supply": 108}, {}),
    "quick_hands": ("positive", False, "Quick Hands", {"melee": 110, "supply": 108}, {}),
    "iron_gut": ("positive", False, "Iron Gut", {"overwatch": 110, "formation": 110, "shield": 108}, {}),
    "field_wise": ("positive", False, "Field Wise", {"breach": 112, "stealth": 108, "recon": 105}, {}),
    "gentle_hands": ("positive", False, "Gentle Hands", {"aid": 118}, {}),
    "stretcher_bearer": ("positive", False, "Stretcher-Bearer", {"aid": 110}, {"aid": 2}),
    "swift_step": ("positive", False, "Swift Step", {"stealth": 110, "assault": 105}, {}),
    "short_sighted": ("flaw", True, "Short-Sighted", {"precision": 88, "recon": 90}, {}),
    "hard_of_hearing": ("flaw", True, "Hard of Hearing", {"signal": 90, "recon": 85}, {}),
    "game_leg": ("flaw", True, "Game Leg", {"stealth": 88, "assault": 92}, {}),
    "by_the_book": ("flaw", True, "By the Book", {"overwatch": 106, "assault": 90}, {}),
    "green": ("flaw", False, "Green", {"formation": 88, "overwatch": 90}, {}),
    "shaky_hands": ("flaw", False, "Shaky Hands", {"precision": 88, "melee": 90}, {}),
    "loud_footed": ("flaw", False, "Loud-Footed", {"stealth": 80, "recon": 90}, {}),
}
COMPANY_DEED_IDS = (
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
COMPANY_DEED_SPEC = {
    "took_strongpoint": ("Took the Strongpoint", False, True, False),
    "bombed_dugout": ("Bombed the Dugout", False, True, False),
    "held_the_line": ("Held the Line", False, True, False),
    "repelled_the_wave": ("Repelled the Wave", False, True, False),
    "stopped_the_patrol": ("Stopped the Patrol", False, True, False),
    "recovered_orders": ("Recovered the Orders", True, True, False),
    "reported_lanes": ("Reported the Lanes", True, True, False),
    "hard_extraction": ("Hard Extraction", True, True, False),
    "wire_under_fire": ("Cut Wire Under Fire", True, True, False),
    "brought_home": ("Brought Home", True, True, False),
    "flawless_hold": ("Flawless Hold", True, True, False),
    "saved_ally": ("Brought Them Back", True, False, True),
    "no_one_left_behind": ("No One Left Behind", True, False, True),
}
COMPANY_RECRUIT_TIER_IDS = ("founder", "volunteer", "contractor", "specialist", "renowned")
COMPANY_TIER_SPEC = {
    "founder": (0, 1, 1, 1, 1, False, 0, 0, {"issue": 100, "veteran": 0, "signature": 0}, "line"),
    "volunteer": (0, 3, 1, 1, 2, False, 0, 0, {"issue": 60, "veteran": 32, "signature": 8}, None),
    "contractor": (40, 2, 1, 1, 1, False, 10, 0, {"issue": 20, "veteran": 50, "signature": 30}, None),
    "specialist": (80, 2, 2, 1, 1, False, 35, 0, {"issue": 20, "veteran": 50, "signature": 30}, None),
    "renowned": (140, 2, 2, 1, 1, True, 100, 1, {"issue": 20, "veteran": 50, "signature": 30}, None),
}
COMPANY_RULES_TOP_KEYS = (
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
)
COMPANY_FORBIDDEN_MONETIZATION_KEYS = (
    "real_money",
    "real_money_price",
    "price_usd",
    "premium_currency",
    "paid_currency",
    "time_limit_seconds",
    "cooldown_seconds",
    "wait_seconds",
)


def _company_exact_keys(mapping: Dict[str, Any], allowed: tuple, label: str) -> None:
    unknown = sorted(str(key) for key in mapping.keys() if key not in allowed)
    if unknown:
        raise ValidationFailedError(f"{label} contains unknown field(s): {', '.join(unknown)}")
    missing = [key for key in allowed if key not in mapping]
    if missing:
        raise ValidationFailedError(f"{label} missing field(s): {', '.join(missing)}")


def _company_int(value: Any, label: str, *, minimum: int = 0) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        raise ValidationFailedError(f"{label} must be an integer >= {minimum}")
    return value


def _company_forbidden_keys(value: Any, label: str) -> None:
    if isinstance(value, dict):
        for key, item in value.items():
            if str(key) in COMPANY_FORBIDDEN_MONETIZATION_KEYS:
                raise ValidationFailedError(f"{label} contains forbidden monetization/time field {key!r}")
            _company_forbidden_keys(item, label)
    elif isinstance(value, list):
        for item in value:
            _company_forbidden_keys(item, label)


def validate_company_traits(data: Any) -> None:
    if not isinstance(data, dict):
        raise ValidationFailedError("company_traits.json must be an object")
    _company_forbidden_keys(data, "company traits")
    _company_exact_keys(
        data,
        ("schema", "max_traits", "max_positives", "max_mods", "modifier_clamp_percent", "traits"),
        "company_traits.json",
    )
    if data.get("schema") != "janus-company-traits-v1":
        raise ValidationFailedError("company_traits schema must be janus-company-traits-v1")
    if data.get("max_traits") != 3:
        raise ValidationFailedError("company_traits max_traits must be 3")
    if data.get("max_positives") != 2:
        raise ValidationFailedError("company_traits max_positives must be 2")
    if data.get("max_mods") != 2:
        raise ValidationFailedError("company_traits max_mods must be 2")
    clamp = data.get("modifier_clamp_percent")
    if clamp != {"min": 75, "max": 125}:
        raise ValidationFailedError("company_traits modifier_clamp_percent must be 75-125")
    traits = data.get("traits")
    if not isinstance(traits, dict):
        raise ValidationFailedError("company_traits traits must be an object")
    if set(traits) != set(COMPANY_TRAIT_IDS):
        missing = sorted(set(COMPANY_TRAIT_IDS) - set(traits))
        unknown = sorted(set(traits) - set(COMPANY_TRAIT_IDS))
        raise ValidationFailedError(
            f"company_traits trait ids must match canonical catalog (missing={missing}, unknown={unknown})"
        )
    positives = 0
    flaws = 0
    mild_flaws = 0
    rough_flaws = 0
    for trait_id, trait in traits.items():
        label = f"trait {trait_id}"
        if not isinstance(trait, dict):
            raise ValidationFailedError(f"{label} must be an object")
        _company_exact_keys(
            trait,
            ("kind", "mild", "label", "summary", "capability_modifiers", "capability_grants"),
            label,
        )
        expected_kind, expected_mild, expected_label, expected_mods, expected_grants = COMPANY_TRAIT_SPEC[trait_id]
        if trait.get("kind") != expected_kind:
            raise ValidationFailedError(f"{label} kind must be {expected_kind!r}")
        if trait.get("mild") is not expected_mild:
            raise ValidationFailedError(f"{label} mild must be {expected_mild!r}")
        if trait.get("label") != expected_label:
            raise ValidationFailedError(f"{label} label must be {expected_label!r}")
        if not isinstance(trait.get("summary"), str) or not trait["summary"].strip():
            raise ValidationFailedError(f"{label} missing non-empty summary")
        modifiers = trait.get("capability_modifiers")
        if not isinstance(modifiers, dict) or not modifiers:
            raise ValidationFailedError(f"{label} capability_modifiers must be a non-empty object")
        for domain, percent in modifiers.items():
            if domain not in COMPANY_CAPABILITY_DOMAINS:
                raise ValidationFailedError(f"{label} has unknown capability domain {domain!r}")
            if isinstance(percent, bool) or not isinstance(percent, int) or not 50 <= percent <= 200:
                raise ValidationFailedError(f"{label} modifier {domain} must be an integer percent")
        if modifiers != expected_mods:
            raise ValidationFailedError(f"{label} capability_modifiers must match canonical values")
        grants = trait.get("capability_grants")
        if not isinstance(grants, dict):
            raise ValidationFailedError(f"{label} capability_grants must be an object")
        for domain, amount in grants.items():
            if domain not in COMPANY_CAPABILITY_DOMAINS:
                raise ValidationFailedError(f"{label} grant has unknown capability domain {domain!r}")
            if isinstance(amount, bool) or not isinstance(amount, int) or amount < 0 or amount > 6:
                raise ValidationFailedError(f"{label} grant {domain} must be an integer 0-6")
        if grants != expected_grants:
            raise ValidationFailedError(f"{label} capability_grants must match canonical values")
        if expected_kind == "positive":
            positives += 1
        else:
            flaws += 1
            if expected_mild:
                mild_flaws += 1
            else:
                rough_flaws += 1
    if positives != 9 or flaws != 7 or mild_flaws != 4 or rough_flaws != 3:
        raise ValidationFailedError(
            "company_traits must contain 9 positives and 7 flaws (4 mild, 3 rough)"
        )


def validate_deeds(data: Any) -> None:
    if not isinstance(data, dict):
        raise ValidationFailedError("deeds.json must be an object")
    _company_forbidden_keys(data, "deeds")
    _company_exact_keys(data, ("schema", "deeds"), "deeds.json")
    if data.get("schema") != "janus-deeds-v1":
        raise ValidationFailedError("deeds schema must be janus-deeds-v1")
    deeds = data.get("deeds")
    if not isinstance(deeds, dict):
        raise ValidationFailedError("deeds must be an object")
    if set(deeds) != set(COMPANY_DEED_IDS):
        missing = sorted(set(COMPANY_DEED_IDS) - set(deeds))
        unknown = sorted(set(deeds) - set(COMPANY_DEED_IDS))
        raise ValidationFailedError(
            f"deeds must match canonical 13 deed ids (missing={missing}, unknown={unknown})"
        )
    notable_count = 0
    coop_count = 0
    for deed_id, deed in deeds.items():
        label = f"deed {deed_id}"
        if not isinstance(deed, dict):
            raise ValidationFailedError(f"{label} must be an object")
        _company_exact_keys(
            deed,
            ("label", "description", "notable", "solo", "coop_only"),
            label,
        )
        expected_label, expected_notable, expected_solo, expected_coop = COMPANY_DEED_SPEC[deed_id]
        if deed.get("label") != expected_label:
            raise ValidationFailedError(f"{label} label must be {expected_label!r}")
        if not isinstance(deed.get("description"), str) or not deed["description"].strip():
            raise ValidationFailedError(f"{label} missing non-empty description")
        for key, expected in (
            ("notable", expected_notable),
            ("solo", expected_solo),
            ("coop_only", expected_coop),
        ):
            if deed.get(key) is not expected:
                raise ValidationFailedError(f"{label} {key} must be {expected!r}")
        if deed["solo"] and deed["coop_only"]:
            raise ValidationFailedError(f"{label} cannot be both solo and coop_only")
        if expected_notable:
            notable_count += 1
        if expected_coop:
            coop_count += 1
    if notable_count != 8 or coop_count != 2:
        raise ValidationFailedError("deeds must contain 8 notable and 2 co-op-only deeds")


def validate_company_rules(data: Any, traits_data: Any = None) -> None:
    if not isinstance(data, dict):
        raise ValidationFailedError("company_rules.json must be an object")
    _company_forbidden_keys(data, "company rules")
    _company_exact_keys(data, COMPANY_RULES_TOP_KEYS, "company_rules.json")
    if data.get("schema") != "janus-company-rules-v1":
        raise ValidationFailedError("company_rules schema must be janus-company-rules-v1")
    if data.get("max_roster") != 3:
        raise ValidationFailedError("company_rules max_roster must be 3")
    trait_rules = data.get("trait_rules")
    if not isinstance(trait_rules, dict):
        raise ValidationFailedError("company_rules trait_rules must be an object")
    _company_exact_keys(
        trait_rules,
        (
            "max_traits",
            "max_positives",
            "max_flaws",
            "max_mods",
            "modifier_clamp_percent",
            "disjoint_candidate_domains",
            "no_duplicate_traits",
        ),
        "company_rules trait_rules",
    )
    if trait_rules.get("max_traits") != 3 or trait_rules.get("max_positives") != 2:
        raise ValidationFailedError("company_rules trait caps must be max_traits 3 / max_positives 2")
    if trait_rules.get("max_flaws") != 2 or trait_rules.get("max_mods") != 2:
        raise ValidationFailedError("company_rules trait caps must be max_flaws 2 / max_mods 2")
    if trait_rules.get("modifier_clamp_percent") != {"min": 75, "max": 125}:
        raise ValidationFailedError("company_rules modifier clamp must be 75-125")
    if trait_rules.get("disjoint_candidate_domains") is not True:
        raise ValidationFailedError("company_rules candidate trait domains must be disjoint")
    if trait_rules.get("no_duplicate_traits") is not True:
        raise ValidationFailedError("company_rules must forbid duplicate traits")

    recruitment = data.get("recruitment")
    if not isinstance(recruitment, dict):
        raise ValidationFailedError("company_rules recruitment must be an object")
    _company_exact_keys(
        recruitment,
        (
            "intake_count",
            "notice_candidates",
            "notice_per_cycle",
            "emergency_refill_count",
            "free_draft",
            "free_signing",
            "reroll_allowed",
            "notice_tiers",
            "volunteer_two_flaw_percent",
            "volunteer_one_flaw_percent",
            "tiers",
        ),
        "company_rules recruitment",
    )
    if recruitment.get("intake_count") != 3 or recruitment.get("emergency_refill_count") != 3:
        raise ValidationFailedError("company_rules intake/emergency refill count must be 3")
    if recruitment.get("notice_candidates") != 2 or recruitment.get("notice_per_cycle") != 1:
        raise ValidationFailedError("company_rules notice must be 2 candidates once per cycle")
    if recruitment.get("free_draft") is not True or recruitment.get("free_signing") is not True:
        raise ValidationFailedError("company_rules free draft and free signing must be true")
    if recruitment.get("reroll_allowed") is not False:
        raise ValidationFailedError("company_rules must forbid reroll")
    if recruitment.get("notice_tiers") != ["contractor", "specialist", "renowned"]:
        raise ValidationFailedError("company_rules notice_tiers must be contractor/specialist/renowned")
    if recruitment.get("volunteer_two_flaw_percent") != 35 or recruitment.get("volunteer_one_flaw_percent") != 65:
        raise ValidationFailedError("company_rules volunteer flaw odds must be 65/35")
    tiers = recruitment.get("tiers")
    if not isinstance(tiers, dict) or set(tiers) != set(COMPANY_RECRUIT_TIER_IDS):
        raise ValidationFailedError("company_rules recruitment tiers must match Founder..Renowned")
    for tier_id in COMPANY_RECRUIT_TIER_IDS:
        tier = tiers[tier_id]
        label = f"company_rules tier {tier_id}"
        if not isinstance(tier, dict):
            raise ValidationFailedError(f"{label} must be an object")
        _company_exact_keys(
            tier,
            (
                "label",
                "cost",
                "candidates",
                "positives",
                "flaws_min",
                "flaws_max",
                "mild_flaws_only",
                "mod_chance_percent",
                "guaranteed_mods",
                "kit_tier_odds_percent",
                "fixed_pattern",
                "pattern_choice",
                "obtained",
                "description",
            ),
            label,
        )
        expected = COMPANY_TIER_SPEC[tier_id]
        cost, candidates, positives, fmin, fmax, mild_only, mod_chance, guaranteed, odds, fixed = expected
        if not isinstance(tier.get("label"), str) or not tier["label"].strip():
            raise ValidationFailedError(f"{label} missing label")
        checks = (
            ("cost", cost),
            ("candidates", candidates),
            ("positives", positives),
            ("flaws_min", fmin),
            ("flaws_max", fmax),
            ("mild_flaws_only", mild_only),
            ("mod_chance_percent", mod_chance),
            ("guaranteed_mods", guaranteed),
            ("fixed_pattern", fixed),
        )
        for key, expected_value in checks:
            if tier.get(key) != expected_value:
                raise ValidationFailedError(f"{label} {key} must be {expected_value!r}")
        if tier.get("kit_tier_odds_percent") != odds:
            raise ValidationFailedError(f"{label} kit tier odds must match canonical values")
        if not isinstance(tier.get("pattern_choice"), bool):
            raise ValidationFailedError(f"{label} pattern_choice must be boolean")
        if tier_id in ("contractor", "specialist", "renowned") and tier.get("pattern_choice") is not True:
            raise ValidationFailedError(f"{label} paid notice must guarantee pattern choice")
        if not isinstance(tier.get("description"), str) or not tier["description"].strip():
            raise ValidationFailedError(f"{label} missing description")
        if sum(int(v) for v in tier["kit_tier_odds_percent"].values()) != 100:
            raise ValidationFailedError(f"{label} kit tier odds must total 100")

    ledger = data.get("ledger")
    if not isinstance(ledger, dict):
        raise ValidationFailedError("company_rules ledger must be an object")
    _company_exact_keys(
        ledger,
        (
            "starting_funds",
            "standard_fee",
            "hard_fee",
            "hard_multiplier_percent",
            "optional_bonus",
            "wound_treatment_cost",
            "death_gratuity",
            "notice_cost_by_tier",
            "no_debt",
            "free_signing",
        ),
        "company_rules ledger",
    )
    expected_ledger = {
        "starting_funds": 120,
        "standard_fee": 120,
        "hard_fee": 180,
        "hard_multiplier_percent": 150,
        "optional_bonus": 30,
        "wound_treatment_cost": 15,
        "death_gratuity": 15,
        "no_debt": True,
        "free_signing": True,
    }
    for key, expected_value in expected_ledger.items():
        if ledger.get(key) != expected_value:
            raise ValidationFailedError(f"company_rules ledger.{key} must be {expected_value!r}")
    if ledger.get("notice_cost_by_tier") != {"contractor": 40, "specialist": 80, "renowned": 140}:
        raise ValidationFailedError("company_rules notice_cost_by_tier must be 40/80/140")
    # No debt/no negative funds invariant.
    for key in ("starting_funds", "standard_fee", "hard_fee", "optional_bonus", "wound_treatment_cost", "death_gratuity"):
        _company_int(ledger.get(key), f"company_rules ledger.{key}")

    health = data.get("health")
    if health != {"fit_max": 100, "wounded_max": 70}:
        raise ValidationFailedError("company_rules health must be fit_max 100 / wounded_max 70")

    deeds = data.get("deeds")
    if not isinstance(deeds, dict):
        raise ValidationFailedError("company_rules deeds must be an object")
    _company_exact_keys(
        deeds,
        (
            "legend_min_extractions",
            "legend_min_distinct_deeds",
            "legend_min_notable_deeds",
            "remarkable_min_extractions",
            "remarkable_min_distinct_deeds",
            "veteran_min_extractions",
        ),
        "company_rules deeds",
    )
    if (
        deeds.get("legend_min_extractions") != 3
        or deeds.get("legend_min_distinct_deeds") != 3
        or deeds.get("legend_min_notable_deeds") != 1
        or deeds.get("remarkable_min_extractions") != 2
        or deeds.get("remarkable_min_distinct_deeds") != 2
        or deeds.get("veteran_min_extractions") != 1
    ):
        raise ValidationFailedError("company_rules deed/Legend thresholds must match canonical values")

    pensions = data.get("pensions")
    if not isinstance(pensions, dict):
        raise ValidationFailedError("company_rules pensions must be an object")
    _company_exact_keys(pensions, ("veteran", "legend"), "company_rules pensions")
    veteran = pensions.get("veteran")
    legend = pensions.get("legend")
    if not isinstance(veteran, dict) or not isinstance(legend, dict):
        raise ValidationFailedError("company_rules pension blocks must be objects")
    _company_exact_keys(
        veteran,
        ("cap", "per_extra_after_first", "per_hard_extraction", "zero_extraction_pays"),
        "company_rules pensions.veteran",
    )
    _company_exact_keys(
        legend,
        ("base", "per_extraction", "per_hard_extraction", "per_distinct_deed", "cap"),
        "company_rules pensions.legend",
    )
    if (
        veteran != {
            "cap": 40,
            "per_extra_after_first": 10,
            "per_hard_extraction": 10,
            "zero_extraction_pays": 0,
        }
        or legend != {
            "base": 40,
            "per_extraction": 15,
            "per_hard_extraction": 10,
            "per_distinct_deed": 5,
            "cap": 150,
        }
    ):
        raise ValidationFailedError("company_rules pension formulas/caps must match canonical values")
    if veteran["cap"] <= 0 or legend["cap"] <= 0 or veteran["zero_extraction_pays"] != 0:
        raise ValidationFailedError("company_rules pension policy invariants failed")

    legacy = data.get("legacy")
    if not isinstance(legacy, dict):
        raise ValidationFailedError("company_rules legacy must be an object")
    _company_exact_keys(legacy, ("fixtures", "benevolent_fund"), "company_rules legacy")
    fixtures = legacy.get("fixtures")
    if not isinstance(fixtures, dict):
        raise ValidationFailedError("company_rules legacy.fixtures must be an object")
    expected_fixtures = {
        "oak_cabinet": {"label": "Oak Memorial Cabinet", "cost": 40},
        "regimental_silver": {"label": "Regimental Silver", "cost": 60},
        "trench_map_table": {"label": "Trench Map Table", "cost": 80},
    }
    if fixtures != expected_fixtures:
        raise ValidationFailedError("company_rules legacy fixtures must match 40/60/80 canonical entries")
    fund = legacy.get("benevolent_fund")
    if not isinstance(fund, dict):
        raise ValidationFailedError("company_rules legacy.benevolent_fund must be an object")
    _company_exact_keys(fund, ("increment", "patron_tiers"), "company_rules benevolent_fund")
    if fund.get("increment") != 25:
        raise ValidationFailedError("company_rules benevolent fund increment must be 25")
    tiers_fund = fund.get("patron_tiers")
    if not isinstance(tiers_fund, list) or len(tiers_fund) != 4:
        raise ValidationFailedError("company_rules benevolent fund needs 4 patron tiers")
    thresholds = []
    for index, entry in enumerate(tiers_fund):
        if not isinstance(entry, dict):
            raise ValidationFailedError(f"benevolent patron tier {index} must be an object")
        _company_exact_keys(entry, ("id", "label", "threshold"), f"benevolent patron tier {index}")
        if not isinstance(entry.get("id"), str) or not entry["id"].strip():
            raise ValidationFailedError("benevolent patron tier missing id")
        if not isinstance(entry.get("label"), str) or not entry["label"].strip():
            raise ValidationFailedError("benevolent patron tier missing label")
        thresholds.append(_company_int(entry.get("threshold"), "benevolent patron threshold"))
    if thresholds != [25, 50, 100, 250]:
        raise ValidationFailedError("benevolent patron thresholds must be 25/50/100/250")

    keepsakes = data.get("keepsakes")
    if (
        not isinstance(keepsakes, list)
        or not keepsakes
        or any(not isinstance(item, str) or not item.strip() for item in keepsakes)
        or len(set(keepsakes)) != len(keepsakes)
    ):
        raise ValidationFailedError("company_rules keepsakes must be unique non-empty strings")
    labels = data.get("keepsake_labels")
    if not isinstance(labels, dict) or set(labels) != set(keepsakes):
        raise ValidationFailedError("company_rules keepsake_labels must match keepsakes")
    for key, label in labels.items():
        if not isinstance(label, str) or not label.strip():
            raise ValidationFailedError(f"company_rules keepsake label {key!r} must be non-empty")
    for key in ("hard_modifiers", "settlement_copy_keys"):
        values = data.get(key)
        if (
            not isinstance(values, list)
            or not values
            or any(not isinstance(item, str) or not item.strip() for item in values)
            or len(set(values)) != len(values)
        ):
            raise ValidationFailedError(f"company_rules {key} must be unique non-empty strings")

    if traits_data is not None:
        validate_company_traits(traits_data)
        trait_domains = set()
        for trait in traits_data["traits"].values():
            trait_domains.update(trait["capability_modifiers"].keys())
            trait_domains.update(trait["capability_grants"].keys())
        if not trait_domains or any(domain not in COMPANY_CAPABILITY_DOMAINS for domain in trait_domains):
            raise ValidationFailedError("company_traits reference unknown capability domains")


def load_company_traits(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("company_traits.json", data_dir)
    validate_company_traits(data)
    return data


def load_deeds(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("deeds.json", data_dir)
    validate_deeds(data)
    return data


def load_company_rules(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("company_rules.json", data_dir)
    base = Path(data_dir) if data_dir is not None else DATA_DIR
    traits = load_company_traits(data_dir) if (base / "company_traits.json").exists() else None
    validate_company_rules(data, traits)
    return data


def load_company_catalogs(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    traits = load_company_traits(data_dir)
    deeds = load_deeds(data_dir)
    rules = load_company_rules(data_dir)
    validate_company_rules(rules, traits)
    return {"traits": traits, "deeds": deeds, "rules": rules}


DEFAULT_CELL_SIZE = 8.0
DEFAULT_MAX_GRADE_DEGREES = 34.0
DEFAULT_PAD_FALLOFF_FACTOR = 1.4
DEFAULT_PAD_RADII = {
    "center": 38.0,
    "staging": 22.0,
    "objective": 14.0,
    "extraction": 12.0,
    "spawn": 4.5,
}
DEFAULT_ROLLING = {
    "amplitude": 2.0,
    "scale_x": 0.0063,
    "scale_z": 0.0051,
    "diagonal_scale": 0.0042,
    "phase_x": 0.7,
    "phase_z": -0.4,
    "phase_diag": 1.9,
}
DEFAULT_WATER_CARVE = {
    "pond_depth": 2.6,
    "pond_bank": 8.0,
    "creek_depth": 2.1,
    "creek_core_width": 2.6,
    "creek_falloff": 13.0,
}
ROAD_CORE_MARGIN = 0.8
ROAD_SHOULDER = 12.0
TERRAIN_GRID_CELL = 32.0


def _smoothstep(t: float) -> float:
    clamped = 0.0 if t <= 0.0 else (1.0 if t >= 1.0 else t)
    return clamped * clamped * (3.0 - 2.0 * clamped)


def _point_segment_distance(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> Tuple[float, float]:
    abx = bx - ax
    abz = bz - az
    denom = abx * abx + abz * abz
    if denom <= 1.0e-12:
        return math.hypot(px - ax, pz - az), 0.0
    t = ((px - ax) * abx + (pz - az) * abz) / denom
    t = 0.0 if t <= 0.0 else (1.0 if t >= 1.0 else t)
    cx = ax + abx * t
    cz = az + abz * t
    return math.hypot(px - cx, pz - cz), t


def _xy_from_point(value: Any) -> Tuple[float, float]:
    if isinstance(value, (list, tuple)) and len(value) >= 2:
        return float(value[0]), float(value[1])
    return 0.0, 0.0


class TerrainHeight:
    """Analytic deterministic height sampler for a map definition."""

    def __init__(self, map_def: Dict[str, Any]) -> None:
        elevation = map_def.get("elevation")
        self.has_elevation = isinstance(elevation, dict) and bool(elevation)
        self.half_extent = float(map_def.get("half_extent", 1024.0))
        self.cell_size = DEFAULT_CELL_SIZE
        self.max_grade_degrees = DEFAULT_MAX_GRADE_DEGREES
        self.base_height = 0.0
        self._mesh_steps = 0
        self._mesh_grid: List[float] = []
        self.rolling: Dict[str, float] = dict(DEFAULT_ROLLING)
        self.hills: List[Dict[str, Any]] = []
        self.depressions: List[Dict[str, Any]] = []
        self.explicit_pads: List[Dict[str, Any]] = []
        self.pad_radii: Dict[str, float] = dict(DEFAULT_PAD_RADII)
        self.pad_falloff_factor = DEFAULT_PAD_FALLOFF_FACTOR
        self.water_carve: Dict[str, float] = dict(DEFAULT_WATER_CARVE)
        self.pond: Dict[str, Any] = {}
        self.creek: List[Tuple[float, float]] = []
        self.roads: List[Dict[str, Any]] = []
        self.pads: List[Dict[str, Any]] = []
        self.pond_floor = 0.0
        self._road_grid: Dict[Tuple[int, int], List[int]] = {}
        self._pad_grid: Dict[Tuple[int, int], List[int]] = {}
        raw_sites = map_def.get("sites")
        self._sites: Dict[str, Dict[str, Any]] = raw_sites if isinstance(raw_sites, dict) else {}
        if not self.has_elevation:
            return
        elev = elevation  # type: ignore[assignment]
        self.cell_size = float(elev.get("cell_size", DEFAULT_CELL_SIZE))
        self.max_grade_degrees = float(elev.get("max_grade_degrees", DEFAULT_MAX_GRADE_DEGREES))
        self.base_height = float(elev.get("base_height", 0.0))
        rolling = elev.get("rolling")
        if isinstance(rolling, dict):
            for key, fallback in DEFAULT_ROLLING.items():
                self.rolling[key] = float(rolling.get(key, fallback))
        else:
            self.rolling = dict(DEFAULT_ROLLING)
        for raw in elev.get("hills", []):
            if not isinstance(raw, dict):
                continue
            cx, cz = _xy_from_point(raw.get("center"))
            self.hills.append(
                {
                    "id": str(raw.get("id", "")),
                    "cx": cx,
                    "cz": cz,
                    "radius": float(raw.get("radius", 1.0)),
                    "falloff": float(raw.get("falloff", 1.0)),
                    "height": float(raw.get("height", 0.0)),
                }
            )
        self.hills.sort(key=lambda item: item["id"])
        for raw in elev.get("depressions", []):
            if not isinstance(raw, dict):
                continue
            cx, cz = _xy_from_point(raw.get("center"))
            radii = raw.get("radii", [1.0, 1.0])
            rx = float(radii[0]) if isinstance(radii, (list, tuple)) and len(radii) >= 2 else 1.0
            rz = float(radii[1]) if isinstance(radii, (list, tuple)) and len(radii) >= 2 else 1.0
            self.depressions.append(
                {
                    "id": str(raw.get("id", "")),
                    "cx": cx,
                    "cz": cz,
                    "rx": rx,
                    "rz": rz,
                    "depth": float(raw.get("depth", 0.0)),
                    "falloff": float(raw.get("falloff", 1.0)),
                }
            )
        self.depressions.sort(key=lambda item: item["id"])
        pad_radii = elev.get("pad_radii")
        if isinstance(pad_radii, dict):
            for key, fallback in DEFAULT_PAD_RADII.items():
                self.pad_radii[key] = float(pad_radii.get(key, fallback))
        self.pad_falloff_factor = float(elev.get("pad_falloff_factor", DEFAULT_PAD_FALLOFF_FACTOR))
        for raw in elev.get("pads", []):
            if not isinstance(raw, dict):
                continue
            cx, cz = _xy_from_point(raw.get("center"))
            radius = float(raw.get("radius", 1.0))
            falloff = float(raw.get("falloff", radius * self.pad_falloff_factor))
            self.explicit_pads.append(
                {
                    "id": str(raw.get("id", "")),
                    "cx": cx,
                    "cz": cz,
                    "radius": radius,
                    "falloff": falloff,
                }
            )
        water_carve = elev.get("water_carve")
        if isinstance(water_carve, dict):
            for key, fallback in DEFAULT_WATER_CARVE.items():
                self.water_carve[key] = float(water_carve.get(key, fallback))
        else:
            self.water_carve = dict(DEFAULT_WATER_CARVE)

        water = map_def.get("water")
        if isinstance(water, dict):
            pond = water.get("pond")
            if isinstance(pond, dict):
                pcx, pcz = _xy_from_point(pond.get("center"))
                radii = pond.get("radii", [1.0, 1.0])
                prx = float(radii[0]) if isinstance(radii, (list, tuple)) and len(radii) >= 2 else 1.0
                prz = float(radii[1]) if isinstance(radii, (list, tuple)) and len(radii) >= 2 else 1.0
                self.pond = {"cx": pcx, "cz": pcz, "rx": prx, "rz": prz}
            creek = water.get("creek")
            if isinstance(creek, list):
                self.creek = [_xy_from_point(point) for point in creek if isinstance(point, (list, tuple))]

        for raw_road in map_def.get("roads", []):
            if not isinstance(raw_road, dict):
                continue
            ax, az = _xy_from_point(raw_road.get("from", raw_road.get("a")))
            bx, bz = _xy_from_point(raw_road.get("to", raw_road.get("b")))
            self.roads.append(
                {
                    "id": str(raw_road.get("id", "")),
                    "ax": ax,
                    "az": az,
                    "bx": bx,
                    "bz": bz,
                    "width": float(raw_road.get("width", 4.0)),
                }
            )
        self.roads.sort(key=lambda item: item["id"])
        self._prepare()

    def _raw_land(self, x: float, z: float) -> float:
        rolling = self.rolling
        h = self.base_height
        h += rolling["amplitude"] * (
            math.sin(x * rolling["scale_x"] + rolling["phase_x"])
            * math.cos(z * rolling["scale_z"] + rolling["phase_z"])
            + 0.45 * math.sin((x + z) * rolling["diagonal_scale"] + rolling["phase_diag"])
        )
        for hill in self.hills:
            dx = x - hill["cx"]
            dz = z - hill["cz"]
            limit = hill["radius"] + hill["falloff"]
            if hill["falloff"] > 0.0:
                dist_sq = dx * dx + dz * dz
                if dist_sq < limit * limit:
                    s = (limit - math.sqrt(dist_sq)) / hill["falloff"]
                    h += hill["height"] * _smoothstep(s)
        for depression in self.depressions:
            ex = (x - depression["cx"]) / depression["rx"]
            ez = (z - depression["cz"]) / depression["rz"]
            avg_r = max(1.0, (depression["rx"] + depression["rz"]) * 0.5)
            band = depression["falloff"] / avg_r
            if band > 0.0:
                limit_e = 1.0 + band
                e_sq = ex * ex + ez * ez
                if e_sq < limit_e * limit_e:
                    s = (limit_e - math.sqrt(e_sq)) / band
                    h -= depression["depth"] * _smoothstep(s)
        return h

    def _pond_weight(self, x: float, z: float) -> float:
        if not self.pond:
            return 0.0
        rx = self.pond["rx"]
        rz = self.pond["rz"]
        if rx <= 0.0 or rz <= 0.0:
            return 0.0
        ex = (x - self.pond["cx"]) / rx
        ez = (z - self.pond["cz"]) / rz
        band = self.water_carve["pond_bank"] / max(1.0, min(rx, rz))
        if band <= 0.0:
            return 0.0
        limit_e = 1.0 + band
        e_sq = ex * ex + ez * ez
        if e_sq >= limit_e * limit_e:
            return 0.0
        return _smoothstep((limit_e - math.sqrt(e_sq)) / band)

    def _creek_weight(self, x: float, z: float) -> float:
        if len(self.creek) < 2:
            return 0.0
        core = self.water_carve["creek_core_width"]
        falloff = self.water_carve["creek_falloff"]
        limit = core + falloff
        if falloff <= 0.0:
            return 0.0
        best = 0.0
        for i in range(len(self.creek) - 1):
            ax, az = self.creek[i]
            bx, bz = self.creek[i + 1]
            if x < min(ax, bx) - limit or x > max(ax, bx) + limit:
                continue
            if z < min(az, bz) - limit or z > max(az, bz) + limit:
                continue
            dist, _t = _point_segment_distance(x, z, ax, az, bx, bz)
            if dist < limit:
                w = _smoothstep((limit - dist) / falloff)
                if w > best:
                    best = w
        return best

    def _raw_height(self, x: float, z: float) -> float:
        if not self.has_elevation:
            return 0.0
        h = self._raw_land(x, z)
        pond_w = self._pond_weight(x, z)
        if pond_w > 0.0:
            h = h * (1.0 - pond_w) + self.pond_floor * pond_w
        creek_w = self._creek_weight(x, z)
        if creek_w > 0.0:
            h -= self.water_carve["creek_depth"] * creek_w
        return h

    def _prepare(self) -> None:
        if not self.has_elevation:
            return
        if self.pond and self.pond["rx"] > 0.0 and self.pond["rz"] > 0.0:
            self.pond_floor = self._raw_land(self.pond["cx"], self.pond["cz"]) - self.water_carve["pond_depth"]
        pads: List[Dict[str, Any]] = []
        for pad in self.explicit_pads:
            pads.append(dict(pad))
        sites = self._sites
        for site_id in sorted(sites):
            site = sites[site_id]
            if not isinstance(site, dict):
                continue
            center = _xy_from_point(site.get("center"))
            pads.append(self._derived_pad(f"site:{site_id}:center", center, "center"))
            staging = _xy_from_point(site.get("staging_center", site.get("center")))
            pads.append(self._derived_pad(f"site:{site_id}:staging", staging, "staging"))
            for index, raw in enumerate(site.get("objectives", [])):
                pads.append(self._derived_pad(f"site:{site_id}:objective:{index}", _xy_from_point(raw), "objective"))
            extraction = _xy_from_point(site.get("extraction", site.get("center")))
            pads.append(self._derived_pad(f"site:{site_id}:extraction", extraction, "extraction"))
            for index, raw in enumerate(site.get("enemy_spawns", [])):
                pads.append(self._derived_pad(f"site:{site_id}:enemy:{index}", _xy_from_point(raw), "spawn"))
            for index, raw in enumerate(site.get("reinforcement_spawns", [])):
                pads.append(self._derived_pad(f"site:{site_id}:reinforcement:{index}", _xy_from_point(raw), "spawn"))
        pads.sort(key=lambda item: item["id"])
        for pad in pads:
            pad["target"] = self._raw_height(pad["cx"], pad["cz"])
        self.pads = pads
        self._build_grids()
        self._build_mesh_grid()

    def _build_mesh_grid(self) -> None:
        self._mesh_steps = max(4, int(round(self.half_extent * 2.0 / max(0.001, self.cell_size))))
        self._mesh_grid = []
        for iz in range(self._mesh_steps + 1):
            z = -self.half_extent + float(iz) * self.cell_size
            for ix in range(self._mesh_steps + 1):
                x = -self.half_extent + float(ix) * self.cell_size
                self._mesh_grid.append(self._analytic_height(x, z))

    def _build_grids(self) -> None:
        self._road_grid = {}
        self._pad_grid = {}
        for index, road in enumerate(self.roads):
            limit = road["width"] * 0.5 + ROAD_CORE_MARGIN + ROAD_SHOULDER
            min_x = min(road["ax"], road["bx"]) - limit
            max_x = max(road["ax"], road["bx"]) + limit
            min_z = min(road["az"], road["bz"]) - limit
            max_z = max(road["az"], road["bz"]) + limit
            for cx in range(int(math.floor(min_x / TERRAIN_GRID_CELL)), int(math.floor(max_x / TERRAIN_GRID_CELL)) + 1):
                for cz in range(int(math.floor(min_z / TERRAIN_GRID_CELL)), int(math.floor(max_z / TERRAIN_GRID_CELL)) + 1):
                    self._road_grid.setdefault((cx, cz), []).append(index)
        for index, pad in enumerate(self.pads):
            limit = pad["radius"] + pad["falloff"]
            cx0 = int(math.floor((pad["cx"] - limit) / TERRAIN_GRID_CELL))
            cx1 = int(math.floor((pad["cx"] + limit) / TERRAIN_GRID_CELL))
            cz0 = int(math.floor((pad["cz"] - limit) / TERRAIN_GRID_CELL))
            cz1 = int(math.floor((pad["cz"] + limit) / TERRAIN_GRID_CELL))
            for cx in range(cx0, cx1 + 1):
                for cz in range(cz0, cz1 + 1):
                    self._pad_grid.setdefault((cx, cz), []).append(index)

    def _derived_pad(self, pad_id: str, center: Tuple[float, float], kind: str) -> Dict[str, Any]:
        radius = self.pad_radii[kind]
        return {
            "id": pad_id,
            "cx": center[0],
            "cz": center[1],
            "radius": radius,
            "falloff": radius * self.pad_falloff_factor,
        }

    def _apply_roads(self, x: float, z: float, h: float) -> float:
        bucket = self._road_grid.get((int(math.floor(x / TERRAIN_GRID_CELL)), int(math.floor(z / TERRAIN_GRID_CELL))))
        if not bucket:
            return h
        for index in bucket:
            road = self.roads[index]
            dist, t = _point_segment_distance(x, z, road["ax"], road["az"], road["bx"], road["bz"])
            core = road["width"] * 0.5 + ROAD_CORE_MARGIN
            limit = core + ROAD_SHOULDER
            if dist >= limit:
                continue
            center_x = road["ax"] + (road["bx"] - road["ax"]) * t
            center_z = road["az"] + (road["bz"] - road["az"]) * t
            road_y = self._raw_height(center_x, center_z)
            if dist <= core:
                weight = 1.0
            else:
                weight = _smoothstep((limit - dist) / ROAD_SHOULDER)
            h = h * (1.0 - weight) + road_y * weight
        return h

    def _apply_pads(self, x: float, z: float, h: float) -> float:
        bucket = self._pad_grid.get((int(math.floor(x / TERRAIN_GRID_CELL)), int(math.floor(z / TERRAIN_GRID_CELL))))
        if not bucket:
            return h
        for index in bucket:
            pad = self.pads[index]
            dx = x - pad["cx"]
            dz = z - pad["cz"]
            radius = pad["radius"]
            falloff = pad["falloff"]
            limit = radius + falloff
            dist_sq = dx * dx + dz * dz
            if dist_sq >= limit * limit:
                continue
            dist = math.sqrt(dist_sq)
            if dist <= radius:
                weight = 1.0
            elif falloff <= 0.0:
                weight = 0.0
            else:
                weight = _smoothstep((limit - dist) / falloff)
            h = h * (1.0 - weight) + pad["target"] * weight
        return h

    def _water_protect_weight(self, x: float, z: float) -> float:
        protect = 0.0
        pond = self.pond
        if pond and pond["rx"] > 0.0 and pond["rz"] > 0.0:
            band = self.water_carve["pond_bank"] / max(1.0, min(pond["rx"], pond["rz"]))
            if band > 0.0:
                ex = (x - pond["cx"]) / pond["rx"]
                ez = (z - pond["cz"]) / pond["rz"]
                e = math.sqrt(ex * ex + ez * ez)
                start = 1.0 + band
                end = start + 0.35
                if e <= start:
                    protect = 1.0
                elif e < end:
                    protect = _smoothstep((end - e) / 0.35)
        if protect < 1.0:
            creek_w = self._creek_weight(x, z)
            if creek_w > 0.0:
                protect = max(protect, min(1.0, creek_w * 1.4))
        return protect

    def _analytic_height(self, x: float, z: float) -> float:
        if not self.has_elevation:
            return 0.0
        h_raw = self._raw_height(x, z)
        h = self._apply_roads(x, z, h_raw)
        h = self._apply_pads(x, z, h)
        protect = self._water_protect_weight(x, z)
        if protect > 0.0:
            h = h * (1.0 - protect) + h_raw * protect
        return h

    def _mesh_height(self, x: float, z: float) -> float:
        steps = self._mesh_steps
        fx = (x + self.half_extent) / self.cell_size
        fz = (z + self.half_extent) / self.cell_size
        if 0.0 <= fx <= float(steps) and 0.0 <= fz <= float(steps):
            ix = min(steps - 1, max(0, int(math.floor(fx))))
            iz = min(steps - 1, max(0, int(math.floor(fz))))
            u = min(1.0, max(0.0, fx - float(ix)))
            v = min(1.0, max(0.0, fz - float(iz)))
            row = steps + 1
            i0 = iz * row + ix
            h00 = self._mesh_grid[i0]
            h10 = self._mesh_grid[i0 + 1]
            h01 = self._mesh_grid[i0 + row]
            h11 = self._mesh_grid[i0 + row + 1]
            if u + v <= 1.0:
                return h00 + u * (h10 - h00) + v * (h01 - h00)
            return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)
        return self._analytic_height(x, z)

    def height_at(self, x: float, z: float) -> float:
        if not self.has_elevation:
            return 0.0
        if self._mesh_steps <= 0 or not self._mesh_grid:
            return self._analytic_height(x, z)
        return self._mesh_height(x, z)

    def slope_degrees_at(self, x: float, z: float, sample: float = 1.5) -> float:
        if sample <= 0.0:
            sample = 1.5
        dx = (self.height_at(x + sample, z) - self.height_at(x - sample, z)) / (2.0 * sample)
        dz = (self.height_at(x, z + sample) - self.height_at(x, z - sample)) / (2.0 * sample)
        return math.degrees(math.atan(math.hypot(dx, dz)))

    def pad_flat_coverage(self, x: float, z: float) -> bool:
        for pad in self.pads:
            if math.hypot(x - pad["cx"], z - pad["cz"]) <= pad["radius"] + 1.0e-6:
                return True
        return False

    def pond_water_level(self) -> float:
        if not self.has_elevation:
            return 0.0
        if not self.pond:
            return 0.0
        return self.pond_floor + self.water_carve["pond_depth"] * 0.54

    def creek_depth(self) -> float:
        if not self.has_elevation:
            return 0.0
        return self.water_carve["creek_depth"]
