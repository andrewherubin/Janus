# Progression System - XP Curve & Level Tracking

**Status:** Implemented - `game/src/core/progression.py` (pure Python, stdlib only)

## XP Curve

`xp_needed_for_level(level)` returns XP required to advance from `level` to
`level + 1` (minimum 100):

```
xp_needed_for_level(level) = max(100, int(100 * 1.5 ** (level - 1)))
```

Examples: level 1 -> 100, level 2 -> 150, level 3 -> 225, level 4 -> 337.

`total_xp_for_level(level)` returns cumulative XP needed to reach `level`
(`total_xp_for_level(1) == 0`).

## Add XP & Level Up

`add_xp(merc, amount)`:
- rejects negative amounts with `ValueError`
- adds XP and increments `merc.level` repeatedly while
  `merc.xp >= total_xp_for_level(merc.level + 1)`
- returns `True` if at least one level was gained, else `False`

## Specialization Unlocks

`get_specialization_requirements(class_type)` returns class thresholds:

| Class | Specializations (required level) |
|-------|----------------------------------|
| vanguard | shield_mastery 5, weapon_specialist 10 |
| marksman | aim_reflexes 5, shot_specialist 10 |
| support | heal_specialist 5, supply_master 10 |
| specialist (default) | misc_mastery 3, specialist_ultimate 6 |

`check_specialization_unlock(merc, spec_id)` is `True` only when the
specialization exists for that class and `merc.level` meets its threshold.

## Tests

`game/tests/unit/core/test_progression_xp.py`.

## Planned (Not Implemented)

- Level cap, XP rewards per mission, specialization abilities/effects
- Godot progression UI
