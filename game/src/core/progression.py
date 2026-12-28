"""Core progression module — XP curve, mission rewards, player level, specializations."""

from __future__ import annotations

import math
from typing import Any, Dict, List, Optional, Sequence

from core.roster import Mercenary

BASE_XP = 100
XP_GROWTH = 1.5

BASE_MISSION_XP = 120
BASE_PLAYER_XP = 60
HARD_MISSION_BONUS = 1.25
PARTIAL_PLAYER_XP_SCALE = 0.5

REWARD_OUTCOMES = ("completed", "partial")

SPECIALIZATION_REQUIREMENTS: Dict[str, Dict[str, int]] = {
    "vanguard": {"shield_mastery": 5, "weapon_specialist": 10},
    "marksman": {"aim_reflexes": 5, "shot_specialist": 10},
    "support": {"heal_specialist": 5, "supply_master": 10},
    "specialist": {"misc_mastery": 3, "specialist_ultimate": 6},
}

ROLE_TO_CLASS: Dict[str, str] = {
    "rifleman": "vanguard",
    "bomber": "specialist",
    "sniper": "marksman",
    "signaller": "support",
}

# Each unlocked specialization grants a small permanent mission-XP bonus for
# that mercenary. Bonuses are active starting with the next deployment after
# the unlock (the reward that unlocks a specialization uses the pre-reward
# level's bonus).
SPECIALIZATION_EFFECTS: Dict[str, Dict[str, Any]] = {
    "shield_mastery": {"name": "Shield Mastery", "xp_bonus_percent": 5},
    "weapon_specialist": {"name": "Weapon Specialist", "xp_bonus_percent": 10},
    "aim_reflexes": {"name": "Aim Reflexes", "xp_bonus_percent": 5},
    "shot_specialist": {"name": "Shot Specialist", "xp_bonus_percent": 10},
    "heal_specialist": {"name": "Heal Specialist", "xp_bonus_percent": 5},
    "supply_master": {"name": "Supply Master", "xp_bonus_percent": 10},
    "misc_mastery": {"name": "Misc Mastery", "xp_bonus_percent": 5},
    "specialist_ultimate": {"name": "Specialist Ultimate", "xp_bonus_percent": 10},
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


def get_specialization_effect(specialization_id: str) -> Dict[str, Any]:
    """Return the documented runtime effect for a specialization id."""
    effect = SPECIALIZATION_EFFECTS.get(specialization_id)
    if effect is None:
        return {"name": str(specialization_id), "xp_bonus_percent": 0}
    return dict(effect)


def get_unlocked_specializations(class_type: str, level: int) -> List[str]:
    """Return unlocked specialization ids in requirement-table order."""
    requirements = get_specialization_requirements(class_type)
    lvl = max(1, int(level))
    return [spec_id for spec_id, required in requirements.items() if lvl >= required]


def newly_unlocked_specializations(class_type: str, old_level: int, new_level: int) -> List[str]:
    """Return specialization ids unlocked between two levels, in table order."""
    before = set(get_unlocked_specializations(class_type, old_level))
    return [
        spec_id
        for spec_id in get_unlocked_specializations(class_type, new_level)
        if spec_id not in before
    ]


def specialization_xp_bonus_percent(class_type: str, level: int) -> int:
    """Total mission-XP bonus percent from specializations unlocked at ``level``."""
    total = 0
    for spec_id in get_unlocked_specializations(class_type, level):
        total += int(SPECIALIZATION_EFFECTS.get(spec_id, {}).get("xp_bonus_percent", 0))
    return total


def player_level_for_xp(total_xp: int) -> int:
    """Highest player level reached for the cumulative player XP total."""
    xp = max(0, int(total_xp))
    level = 1
    while xp >= total_xp_for_level(level + 1):
        level += 1
    return level


def add_player_xp(total_xp: int, amount: int) -> Dict[str, Any]:
    """Apply player XP and derive the resulting player level."""
    if amount < 0:
        raise ValueError("amount must be non-negative")
    before = max(0, int(total_xp))
    after = before + int(amount)
    before_level = player_level_for_xp(before)
    after_level = player_level_for_xp(after)
    return {
        "player_xp": after,
        "player_level": after_level,
        "gained": int(amount),
        "leveled_up": after_level > before_level,
    }


def _coerce_int(raw: Any, minimum: int) -> Optional[int]:
    if raw is None or isinstance(raw, bool):
        return None
    if isinstance(raw, int):
        value = raw
    elif isinstance(raw, float):
        if not math.isfinite(raw) or not raw.is_integer():
            return None
        value = int(raw)
    else:
        return None
    if value < minimum:
        return None
    return value


def normalize_player_progress(raw_xp: Any, raw_level: Any) -> Dict[str, int]:
    """Migrate/sanitize persisted player progression fields.

    Legacy saves stored only ``player_level``; missing/invalid XP is migrated to
    the minimum cumulative XP for that level. Invalid fields fall back to
    level 1 / 0 XP. Player level is always derived from the resulting XP total.
    """
    xp = _coerce_int(raw_xp, 0)
    level = _coerce_int(raw_level, 1)
    if xp is None:
        if level is not None:
            xp = total_xp_for_level(level)
        else:
            xp = 0
            level = 1
    derived = player_level_for_xp(xp)
    if level is not None and level > derived:
        xp = max(xp, total_xp_for_level(level))
        derived = player_level_for_xp(xp)
    return {"player_xp": int(xp), "player_level": int(derived)}


def should_apply_mission_rewards(mission_started: bool, reward_claimed: bool) -> bool:
    """Idempotency guard: rewards only apply once to a started deployment."""
    return bool(mission_started) and not bool(reward_claimed)


def calculate_mission_rewards(
    mercenaries: Sequence[Mercenary],
    outcome: str,
    reward_multiplier: float = 1.0,
    is_hard: bool = False,
    player_xp: int = 0,
    bonus_xp_percent: float = 0.0,
) -> Dict[str, Any]:
    """Deterministically calculate mission rewards without mutating state.

    Formula:
      - Only ``completed`` and ``partial`` outcomes reward anything.
      - ``mission_factor`` = 1.0 for completed; extracted / eligible survivors
        (non-dead roster members) for partial; 0.0 otherwise.
      - Per extracted survivor base XP = floor(120 * reward_multiplier *
        (1.25 if hard else 1.0) * (1 + bonus_xp_percent) * mission_factor), then
        increased by that mercenary's unlocked specialization XP bonus percent.
      - Player XP = floor(60 * reward_multiplier * hard bonus * (1 + bonus) *
        factor), where factor is 1.0 for completed and 0.5 * mission_factor for
        partial.
      - Dead, non-extracted and failed/all-dead/aborted mercenaries gain 0 XP.
      - ``bonus_xp_percent`` is the optional defended-position bonus earned by
        completing the stay-and-defend phase (0.0 by default).
    """
    xp_before = max(0, int(player_xp))
    level_before = player_level_for_xp(xp_before)
    multiplier = max(0.0, float(reward_multiplier))
    hard_bonus = HARD_MISSION_BONUS if is_hard else 1.0
    bonus = max(0.0, float(bonus_xp_percent))
    bonus_multiplier = 1.0 + bonus
    combined = multiplier * hard_bonus

    extracted_count = 0
    eligible_count = 0
    for merc in mercenaries:
        if merc.state == "extracted":
            extracted_count += 1
        if merc.state != "dead":
            eligible_count += 1

    rewarded = outcome in REWARD_OUTCOMES
    mission_factor = 0.0
    if outcome == "completed":
        if eligible_count > 0:
            mission_factor = 1.0
    elif outcome == "partial":
        if eligible_count > 0:
            mission_factor = min(1.0, extracted_count / eligible_count)

    player_factor = 0.0
    if outcome == "completed":
        if eligible_count > 0:
            player_factor = 1.0
    elif outcome == "partial":
        player_factor = PARTIAL_PLAYER_XP_SCALE * mission_factor

    merc_base_xp = 0
    if mission_factor > 0.0:
        merc_base_xp = int(math.floor(BASE_MISSION_XP * combined * mission_factor * bonus_multiplier))
    player_gain = 0
    if player_factor > 0.0:
        player_gain = int(math.floor(BASE_PLAYER_XP * combined * player_factor * bonus_multiplier))

    merc_entries: List[Dict[str, Any]] = []
    total_merc_xp = 0
    level_ups = 0
    unlock_events: List[Dict[str, str]] = []

    for merc in mercenaries:
        merc_xp_before = int(merc.xp)
        merc_level_before = int(merc.level)
        extracted = merc.state == "extracted"
        bonus_percent = specialization_xp_bonus_percent(merc.class_type, merc_level_before)
        xp_gained = 0
        if rewarded and extracted and merc_base_xp > 0:
            xp_gained = (merc_base_xp * (100 + bonus_percent)) // 100
        xp_after = merc_xp_before + xp_gained
        level_after = merc_level_before
        while xp_after >= total_xp_for_level(level_after + 1):
            level_after += 1
        newly = newly_unlocked_specializations(merc.class_type, merc_level_before, level_after)
        for spec_id in newly:
            unlock_events.append({"merc_uuid": merc.uuid, "specialization_id": spec_id})
        if level_after > merc_level_before:
            level_ups += 1
        total_merc_xp += xp_gained
        merc_entries.append(
            {
                "uuid": merc.uuid,
                "class_type": merc.class_type,
                "state": merc.state,
                "extracted": extracted,
                "xp_gained": xp_gained,
                "xp_before": merc_xp_before,
                "xp_after": xp_after,
                "level_before": merc_level_before,
                "level_after": level_after,
                "leveled_up": level_after > merc_level_before,
                "specialization_bonus_percent": bonus_percent,
                "unlocked_specializations": get_unlocked_specializations(
                    merc.class_type, level_after
                ),
                "newly_unlocked_specializations": newly,
            }
        )

    player_result = add_player_xp(xp_before, player_gain)
    player_after = int(player_result["player_xp"])
    player_level_after = int(player_result["player_level"])
    return {
        "outcome": outcome,
        "rewarded": rewarded,
        "reward_multiplier": multiplier,
        "is_hard": bool(is_hard),
        "hard_bonus": hard_bonus,
        "combined_multiplier": combined,
        "bonus_xp_percent": bonus,
        "bonus_multiplier": bonus_multiplier,
        "defense_bonus_applied": bonus > 0.0,
        "mission_factor": mission_factor,
        "player_factor": player_factor,
        "extracted_count": extracted_count,
        "eligible_survivor_count": eligible_count,
        "merc_base_xp": merc_base_xp,
        "total_merc_xp": total_merc_xp,
        "total_player_xp": player_gain,
        "player_xp_gained": player_gain,
        "player_xp_before": xp_before,
        "player_xp_after": player_after,
        "player_level_before": level_before,
        "player_level_after": player_level_after,
        "player_leveled_up": player_level_after > level_before,
        "level_ups": level_ups,
        "mercenaries": merc_entries,
        "newly_unlocked_specializations": unlock_events,
    }


def apply_mission_rewards(
    mercenaries: Sequence[Mercenary],
    outcome: str,
    reward_multiplier: float = 1.0,
    is_hard: bool = False,
    player_xp: int = 0,
    bonus_xp_percent: float = 0.0,
) -> Dict[str, Any]:
    """Calculate and apply mercenary XP rewards, returning the breakdown.

    Player XP/level are returned as ``player_xp_after`` / ``player_level_after``
    for the caller to persist. Failed/all-dead/aborted/unknown outcomes never
    mutate mercenaries and grant zero.
    """
    breakdown = calculate_mission_rewards(
        mercenaries,
        outcome,
        reward_multiplier=reward_multiplier,
        is_hard=is_hard,
        player_xp=player_xp,
        bonus_xp_percent=bonus_xp_percent,
    )
    entries = breakdown["mercenaries"]
    for merc, entry in zip(mercenaries, entries):
        gained = int(entry["xp_gained"])
        if gained > 0:
            add_xp(merc, gained)
    return breakdown
