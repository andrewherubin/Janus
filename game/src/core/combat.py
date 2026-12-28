"""Core combat rules — pure deterministic logic, no engine dependencies."""

from __future__ import annotations

import random
from dataclasses import dataclass
from typing import Any, Iterable, Mapping, Optional

from core.roster import Mercenary

# Downed when health is strictly below 25% of max health.
DOWNED_THRESHOLD = 0.25
# Support-class revive rules (legacy) and capability revive rules.
REVIVE_MAX_HEAL = 50
REVIVE_HEALTH_COST = 25
REVIVE_CHANNEL_SECONDS = 4.0
REVIVE_CHANNEL_STRETCHER_BEARER_SECONDS = 3.0
REVIVE_BLEED_SECONDS = 30.0
REVIVE_MIN_EFFECTIVE_AID = 2
REVIVE_ALLOW_SELF_REVIVE = False
ARMOR_REDUCTION_PER_POINT = 0.25


@dataclass
class Weapon:
    """Weapon stats used by the combat rules."""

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


# Alias used by earlier docs/tests.
calculate_damage = calculate_base_damage


def apply_armor_reduction(base_damage: int, armor_value: float) -> int:
    """Reduce damage by 25% per armor point, never below 1."""
    reduced = base_damage - (base_damage * ARMOR_REDUCTION_PER_POINT * armor_value)
    return max(1, int(reduced))


def check_friendly_fire(attacker_id: object, target_id: object) -> bool:
    """Core invariant: players never damage teammates."""
    return False


def check_downed_state(merc: Mercenary) -> bool:
    """True when the mercenary is downed (health below 25% of max)."""
    return merc.health < merc.max_health * DOWNED_THRESHOLD


is_downed = check_downed_state


def update_bleed_timer(merc: Mercenary, delta: float) -> None:
    """Decrease bleed-out timer; merc dies when it reaches zero."""
    merc.bleed_timer = max(0.0, merc.bleed_timer - delta)
    if merc.bleed_timer <= 0.0 and merc.state != "extracted":
        merc.state = "dead"


update_bleed_timer.__test__ = False  # type: ignore[attr-defined]


def check_revive_capability(merc: Mercenary) -> bool:
    """Legacy Support-class revive check retained until Phase 3 runtime wiring."""
    return merc.class_type == "support"


can_revive = check_revive_capability


def _trait_ids(traits_or_merc: Any) -> Iterable[str]:
    if traits_or_merc is None:
        return ()
    if isinstance(traits_or_merc, str):
        return (traits_or_merc,)
    if isinstance(traits_or_merc, Mapping):
        return tuple(str(key) for key in traits_or_merc.keys())
    traits = getattr(traits_or_merc, "traits", None)
    if isinstance(traits, (list, tuple, set)):
        return tuple(str(item) for item in traits)
    if isinstance(traits_or_merc, (list, tuple, set)):
        return tuple(str(item) for item in traits_or_merc)
    return ()


def revive_channel_seconds(traits_or_merc: Any = ()) -> float:
    """Return the revive channel time (4.0 s, or 3.0 s with Stretcher-Bearer)."""
    traits = set(_trait_ids(traits_or_merc))
    if "stretcher_bearer" in traits:
        return REVIVE_CHANNEL_STRETCHER_BEARER_SECONDS
    return REVIVE_CHANNEL_SECONDS


def can_revive_with_capabilities(
    effective_capabilities: Optional[Mapping[str, Any]] = None,
    traits: Any = (),
    *,
    reviver_uuid: str = "",
    target_uuid: str = "",
    reviver_alive: bool = True,
    target_downed: bool = True,
    target_alive: bool = True,
) -> bool:
    """Capability-gated revive: effective aid >= 2, never self-revive."""
    if not reviver_alive or not target_downed or not target_alive:
        return False
    if reviver_uuid and target_uuid and reviver_uuid == target_uuid:
        return False
    aid = 0
    if isinstance(effective_capabilities, Mapping):
        raw = effective_capabilities.get("aid", 0)
        if not isinstance(raw, bool) and isinstance(raw, (int, float)):
            aid = int(raw)
    if aid >= REVIVE_MIN_EFFECTIVE_AID:
        return True
    return "stretcher_bearer" in set(_trait_ids(traits))


capability_revive_allowed = can_revive_with_capabilities


def revive_timing(traits_or_merc: Any = ()) -> dict:
    return {
        "channel_seconds": revive_channel_seconds(traits_or_merc),
        "health_cost": REVIVE_HEALTH_COST,
        "heal": REVIVE_MAX_HEAL,
        "bleed_seconds": REVIVE_BLEED_SECONDS,
        "allow_self_revive": REVIVE_ALLOW_SELF_REVIVE,
    }


def revive_heal_amount(target_health: int, target_max_health: int) -> int:
    return min(REVIVE_MAX_HEAL, max(0, int(target_max_health) - int(target_health)))


def perform_revive(reviver: Mercenary, target: Mercenary) -> bool:
    """Revive a downed teammate. Reviver pays health if they are Support."""
    if not check_revive_capability(reviver):
        return False
    if reviver.state == "dead" or target.state == "dead":
        return False
    if not check_downed_state(target):
        return False
    if reviver.health <= REVIVE_HEALTH_COST:
        return False

    reviver.health -= REVIVE_HEALTH_COST
    heal = min(REVIVE_MAX_HEAL, target.max_health - target.health)
    target.health += heal
    return True


revive_target = perform_revive


def kill_merc(merc: Mercenary) -> None:
    """Mark a mercenary as permanently dead (permadeath)."""
    merc.health = 0
    merc.state = "dead"


def extract_merc(merc: Mercenary) -> None:
    """Mark a surviving mercenary as extracted."""
    if merc.state != "dead":
        merc.state = "extracted"
