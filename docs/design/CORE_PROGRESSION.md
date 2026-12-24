# Progression System — XP Curve & Level Tracking

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

The `progression` module handles experience point accumulation, level progression, and specialization unlocks. Has **zero Godot dependencies**.

## XP Requirements Curve

Exponential XP curve: each level requires 50% more XP than the previous:

```gdscript
# Calculate XP needed for next level
func xp_needed_for_level(level: int) -> int:
	"""Calculate XP required to reach next level."""
	
	if level <= 1:
		return 100
	
	var exponent = level - 1
	var base_xp = 200
	return max(100, int(base_xp * pow(1.5, exponent)))
```

## Add XP & Level Up

```gdscript
# Add XP and check for level up
func add_xp(merc: Mercenary, amount: int) -> bool:
	"""Add XP to mercenary and trigger level up if needed."""
	
	var xp_needed = xp_needed_for_level(merc.level)
	merc.xp += amount
	
	if merc.xp >= xp_needed:
		# Level up logic
		var new_level = merc.level + 1
		Log.info("progression", "level_up", {
			"merc_uuid": merc.uuid,
			"old_level": merc.level,
			"new_level": new_level,
			"total_xp": merc.xp
		})
	
	return true
```

## Specialization Unlock

Specializations unlock at certain levels based on class:

```gdscript
# Specialization requirements by class and level
func get_specialization_requirements(class_type: String) -> Dictionary:
	"""Get specialization unlock thresholds per class."""
	
	if class_type == "vanguard":
		return {"shield_mastery": 5, "weapon_specialist": 10}
	elif class_type == "marksman":
		return {"aim_reflexes": 5, "shot_specialist": 10}
	elif class_type == "support":
		return {"heal_specialist": 5, "supply_master": 10}
	else:  # specialist
		return {"misc_mastery": 3, "specialist_ultimate": 6}

# Check if merc can unlock specialization
func check_specialization_unlock(merc: Mercenary, specialization_id: String) -> bool:
	"""Check if mercenary qualifies for specialization."""
	
	var requirements = get_specialization_requirements(merc.class_type)
	return merc.level >= requirements[specialization_id]
```

## Implementation Location

`game/src/core/progression.py` (pure GDScript, no engine deps)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
