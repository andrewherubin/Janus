"""Content loaders — load and validate game JSON data (pure Python)."""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

# loaders.py lives in game/src/content/, so game/ is parents[2].
DATA_DIR = Path(__file__).resolve().parents[2] / "data"

WEATHER_PRESET_IDS = {"overcast_dawn", "mud_rain", "dusk_ember", "misty_dawn"}
SITE_PROFILES = {"village", "strongpoint", "depot", "farmstead"}
FIELD_KINDS = {"field_olive", "field_dry", "field_green"}
SITE_BOUNDS_MARGIN = 6.0
MAP_FEATURE_MARGIN = 2.0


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


def validate_missions(
    data: Any,
    maps: Optional[Dict[str, Any]] = None,
    enemies: Optional[Dict[str, Any]] = None,
    eras: Optional[Dict[str, Any]] = None,
) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("missions.json must be a non-empty object")
    bound_sites: Dict[Tuple[str, str], str] = {}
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
            if len(site_def.get("objectives", [])) != len(template):
                raise ValidationFailedError(f"{label} objective count does not match site objectives")
            if len(enemy_ids) > len(site_def.get("enemy_spawns", [])):
                raise ValidationFailedError(f"{label} has more enemies than site spawn anchors")
            site_key = (map_id, site_id)
            if site_key in bound_sites:
                raise ValidationFailedError(
                    f"{label} reuses site {site_id!r} already bound by {bound_sites[site_key]!r}"
                )
            bound_sites[site_key] = mission_id
            composition = (map_id, weather, tuple(template), tuple(enemy_ids))
            if composition in compositions:
                raise ValidationFailedError(f"{label} duplicates another mission composition")
            compositions[composition] = mission_id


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
    "vanguard": "rifle_m24",
    "marksman": "shotgun_12ga",
    "support": "pistol_1911",
    "specialist": "rifle_30cal",
}


def get_weapon_by_class(class_type: str, data_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    weapon_id = WEAPON_BY_CLASS.get(class_type, "rifle_m24")
    return load_weapon_config(weapon_id, data_dir)
