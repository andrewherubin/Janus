"""Content loaders — load and validate game JSON data (pure Python)."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Dict, Optional

# loaders.py lives in game/src/content/, so game/ is parents[2].
DATA_DIR = Path(__file__).resolve().parents[2] / "data"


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
        if "falloff_min" in weapon:
            value = weapon["falloff_min"]
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not 0 <= value <= 1:
                raise ValidationFailedError(f"Weapon {weapon_id!r} has invalid 'falloff_min'")
        for field in ("range", "fire_rate", "reload_time"):
            if field in weapon:
                value = weapon[field]
                if isinstance(value, bool) or not isinstance(value, (int, float)) or value <= 0:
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


def validate_missions(data: Any) -> None:
    if not isinstance(data, dict) or not data:
        raise ValidationFailedError("missions.json must be a non-empty object")
    for mission_id, mission in data.items():
        if not isinstance(mission, dict):
            raise ValidationFailedError(f"Mission {mission_id!r} must be an object")
        for field in ("id", "era", "name", "objective_template", "enemy_ids"):
            if field not in mission:
                raise ValidationFailedError(f"Mission {mission_id!r} missing field {field!r}")
        if mission.get("id") != mission_id:
            raise ValidationFailedError(f"Mission {mission_id!r} id field must match key")
        if not isinstance(mission.get("objective_template"), list) or not mission["objective_template"]:
            raise ValidationFailedError(f"Mission {mission_id!r} objective_template must be a non-empty list")
        if not isinstance(mission.get("enemy_ids"), list) or not mission["enemy_ids"]:
            raise ValidationFailedError(f"Mission {mission_id!r} enemy_ids must be a non-empty list")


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


def load_missions(data_dir: Optional[Path] = None) -> Dict[str, Any]:
    data = load_json("missions.json", data_dir)
    validate_missions(data)
    return data


def load_all_content(data_dir: Optional[Path] = None) -> Dict[str, Dict[str, Any]]:
    return {
        "eras": load_eras(data_dir),
        "weapons": load_weapons(data_dir),
        "enemies": load_enemies(data_dir),
        "missions": load_missions(data_dir),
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
