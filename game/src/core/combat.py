"""Core combat and capability-revive rules - pure deterministic logic."""

from __future__ import annotations

import random
from dataclasses import dataclass
from typing import Any, Dict, Iterable, Mapping, Optional

DOWNED_THRESHOLD = 0.25
REVIVE_MAX_HEAL = 50
REVIVE_HEALTH_COST = 25
REVIVE_BLEEDOUT_SECONDS = 30.0
REVIVE_BLEED_SECONDS = REVIVE_BLEEDOUT_SECONDS
REVIVE_CHANNEL_STANDARD_S = 4.0
REVIVE_CHANNEL_TRAIT_S = 3.0
REVIVE_CHANNEL_SECONDS = REVIVE_CHANNEL_STANDARD_S
REVIVE_CHANNEL_STRETCHER_BEARER_SECONDS = REVIVE_CHANNEL_TRAIT_S
REVIVE_AID_THRESHOLD = 2.0
REVIVE_MIN_EFFECTIVE_AID = 2
REVIVE_ALLOW_SELF_REVIVE = False
ARMOR_REDUCTION_PER_POINT = 0.25

# Hit-location damage multipliers (mirror CombatBallistics in game/src/rules).
# A hit to the head is markedly more lethal than a limb hit so shot placement
# meaningfully changes time-to-kill; torso is the reference (1.0).
ZONE_HEAD_MULTIPLIER = 2.75
ZONE_TORSO_MULTIPLIER = 1.0
ZONE_ARM_MULTIPLIER = 0.70
ZONE_LEG_MULTIPLIER = 0.65
HEAD_ARMOR_FACTOR = 0.5

VALID_ZONES = ("head", "torso", "arm", "leg")
ZONE_MULTIPLIERS = {
    "head": ZONE_HEAD_MULTIPLIER,
    "torso": ZONE_TORSO_MULTIPLIER,
    "arm": ZONE_ARM_MULTIPLIER,
    "leg": ZONE_LEG_MULTIPLIER,
}


def zone_multiplier(zone: str) -> float:
    """Return the damage multiplier for a hit zone (defaults to torso)."""
    return float(ZONE_MULTIPLIERS.get(zone, ZONE_TORSO_MULTIPLIER))


def is_valid_zone(zone: str) -> bool:
    """Return True if zone is a recognised hit location."""
    return zone in VALID_ZONES


def distance_falloff(distance: float, falloff_start: float, weapon_range: float, falloff_min: float) -> float:
    """Linear damage falloff: 1.0 within falloff_start, falloff_min at/beyond range."""
    dist = max(0.0, float(distance))
    start = max(0.0, float(falloff_start))
    max_range = max(0.0, float(weapon_range))
    minimum = max(0.0, min(1.0, float(falloff_min)))
    if dist <= start:
        return 1.0
    if max_range <= start or dist >= max_range:
        return minimum
    t = (dist - start) / (max_range - start)
    return 1.0 + (minimum - 1.0) * t


def calculate_hit_damage(
    base_damage: int,
    zone: str,
    distance: float,
    weapon_range: float,
    falloff_start: float,
    falloff_min: float,
    armor_value: float = 0.0,
) -> int:
    """Calculate damage for a hit at a given zone and distance.

    Applies the zone multiplier, linear distance falloff and optional armour
    reduction, flooring at 1 damage so every hit still registers.
    """
    base = max(1, int(base_damage))
    mult = zone_multiplier(zone)
    falloff = distance_falloff(distance, falloff_start, weapon_range, falloff_min)
    scaled = max(1, int(float(base) * mult * falloff))
    if armor_value <= 0.0:
        return scaled
    effective_armor = float(armor_value) * (HEAD_ARMOR_FACTOR if zone == "head" else 1.0)
    reduced = float(scaled) - (float(scaled) * ARMOR_REDUCTION_PER_POINT * effective_armor)
    return max(1, int(reduced))


@dataclass
class Weapon:
    """Weapon stats used by combat rules."""

    id: str = "rifle"
    name: str = "Rifle"
    damage_min: int = 35
    damage_max: int = 45
    fire_rate: float = 0.25
    range: float = 80.0
    accuracy: float = 0.9

    def __post_init__(self) -> None:
        if self.damage_min < 1 or self.damage_max < self.damage_min:
            raise ValueError("Weapon damage bounds must satisfy 1 <= min <= max")


def calculate_base_damage(weapon: Weapon, rng: Optional[random.Random] = None) -> int:
    """Calculate weapon damage with variance: damage_min..damage_max inclusive."""
    r = rng if rng is not None else random.Random()
    roll = r.uniform(weapon.damage_min, weapon.damage_max)
    return max(1, int(roll))


calculate_damage = calculate_base_damage


def apply_armor_reduction(base_damage: int, armor_value: float) -> int:
    """Reduce damage by 25% per armor point, never below 1."""
    reduced = base_damage - (base_damage * ARMOR_REDUCTION_PER_POINT * armor_value)
    return max(1, int(reduced))


def check_friendly_fire(attacker_id: Any, target_id: Any) -> bool:
    """Core invariant: players never damage teammates."""
    return False


def is_downed_health(health: int, max_health: int) -> bool:
    """Downed when health is strictly below 25% of max health."""
    return float(health) < float(max_health) * DOWNED_THRESHOLD


def revive_health_result(reviver_health: int, target_health: int, target_max_health: int) -> Dict[str, int]:
    heal = min(REVIVE_MAX_HEAL, max(0, int(target_max_health) - int(target_health)))
    return {
        "reviver_health": max(0, int(reviver_health) - REVIVE_HEALTH_COST),
        "target_health": int(target_health) + heal,
        "heal": heal,
    }


def can_revive_capabilities(capabilities: Optional[Mapping[str, Any]]) -> bool:
    if not isinstance(capabilities, Mapping):
        return False
    raw = capabilities.get("aid", 0.0)
    if isinstance(raw, bool) or not isinstance(raw, (int, float)):
        return False
    return float(raw) + 1e-9 >= REVIVE_AID_THRESHOLD


def can_revive_resolved(resolved: Any) -> bool:
    if not isinstance(resolved, Mapping) or not resolved:
        return False
    if bool(resolved.get("revive_capable", False)):
        return True
    caps = resolved.get("effective_capabilities", resolved.get("capabilities", {}))
    return isinstance(caps, Mapping) and can_revive_capabilities(caps)


def can_revive_profile(snapshot: Any) -> bool:
    if not isinstance(snapshot, Mapping) or not snapshot:
        return False
    if bool(snapshot.get("revive_capable", False)):
        return True
    resolved = snapshot.get("resolved_kit", {})
    if isinstance(resolved, Mapping) and can_revive_resolved(resolved):
        return True
    direct = snapshot.get("effective_capabilities", snapshot.get("capabilities", snapshot))
    return isinstance(direct, Mapping) and can_revive_capabilities(direct)


def can_revive_key(key: str) -> bool:
    text = str(key).strip().lower()
    return text in ("medic", "support") or "stretcher_bearer" in text


def revive_channel_seconds(has_stretcher_or_resolved: Any = False) -> float:
    if isinstance(has_stretcher_or_resolved, bool):
        return REVIVE_CHANNEL_TRAIT_S if has_stretcher_or_resolved else REVIVE_CHANNEL_STANDARD_S
    if isinstance(has_stretcher_or_resolved, Mapping):
        if "revive_channel_seconds" in has_stretcher_or_resolved:
            return float(has_stretcher_or_resolved.get("revive_channel_seconds", REVIVE_CHANNEL_STANDARD_S))
        if bool(has_stretcher_or_resolved.get("has_stretcher_bearer", False)):
            return REVIVE_CHANNEL_TRAIT_S
    return REVIVE_CHANNEL_STANDARD_S


def revive_timing(has_stretcher_or_resolved: Any = False) -> Dict[str, Any]:
    return {
        "channel_seconds": revive_channel_seconds(has_stretcher_or_resolved),
        "health_cost": REVIVE_HEALTH_COST,
        "heal": REVIVE_MAX_HEAL,
        "bleed_seconds": REVIVE_BLEEDOUT_SECONDS,
        "allow_self_revive": REVIVE_ALLOW_SELF_REVIVE,
    }


def revive_heal_amount(target_health: int, target_max_health: int) -> int:
    return min(REVIVE_MAX_HEAL, max(0, int(target_max_health) - int(target_health)))
