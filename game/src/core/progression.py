"""Core progression module — XP curve, level tracking, specialization unlocks."""

from __future__ import annotations

from typing import Dict

from core.roster import Mercenary

BASE_XP = 100
XP_GROWTH = 1.5

SPECIALIZATION_REQUIREMENTS: Dict[str, Dict[str, int]] = {
    "vanguard": {"shield_mastery": 5, "weapon_specialist": 10},
    "marksman": {"aim_reflexes": 5, "shot_specialist": 10},
    "support": {"heal_specialist": 5, "supply_master": 10},
    "specialist": {"misc_mastery": 3, "specialist_ultimate": 6},
}


def xp_needed_for_level(level: int) -> int:
    """XP required to advance from ``level`` to ``level + 1``.

    Level 1: 100, level 2: 150, level 3: 225, ...
    """
    lvl = max(1, int(level))
    return max(BASE_XP, int(BASE_XP * (XP_GROWTH ** (lvl - 1))))


def total_xp_for_level(level: int) -> int:
    """Cumulative XP required to reach ``level`` (level 1 needs 0)."""
    lvl = max(1, int(level))
    return sum(xp_needed_for_level(i) for i in range(1, lvl))


def add_xp(merc: Mercenary, amount: int) -> bool:
    """Add XP and level up as many times as thresholds allow.

    Returns True if the mercenary gained at least one level.
    """
    if amount < 0:
        raise ValueError("amount must be non-negative")
    merc.xp += int(amount)
    leveled = False
    while merc.xp >= total_xp_for_level(merc.level + 1):
        merc.level += 1
        leveled = True
    return leveled


def get_specialization_requirements(class_type: str) -> Dict[str, int]:
    """Return specialization level thresholds for a class."""
    return dict(SPECIALIZATION_REQUIREMENTS.get(class_type, SPECIALIZATION_REQUIREMENTS["specialist"]))


def check_specialization_unlock(merc: Mercenary, specialization_id: str) -> bool:
    """True when the mercenary's level meets the specialization threshold."""
    requirements = get_specialization_requirements(merc.class_type)
    required_level = requirements.get(specialization_id)
    if required_level is None:
        return False
    return merc.level >= required_level
