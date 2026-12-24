"""Core combat rules — pure deterministic logic, no engine dependencies."""

from __future__ import annotations

import random
from dataclasses import dataclass
from typing import Optional

from core.roster import Mercenary

# Downed when health is strictly below 25% of max health.
DOWNED_THRESHOLD = 0.25
# Support-class revive rules.
REVIVE_MAX_HEAL = 50
REVIVE_HEALTH_COST = 25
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
    """Only Support-class mercenaries can revive teammates."""
    return merc.class_type == "support"


can_revive = check_revive_capability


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
