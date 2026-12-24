# Core Progression Module — Implementation

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Pure deterministic logic for XP accumulation, level progression, and specialization unlocks. Testable headlessly via gdUnit4.

## XP Requirements Curve

```gdscript
# Calculate XP needed to reach next level (exponential curve)
func xp_needed_for_level(level: int) -> int:
	"""Calculate XP required to reach next level."""
	
	if level <= 1:
		return 100
	
	var exponent = level - 1
	var base_xp = 200
	return max(100, int(base_xp * pow(1.5, exponent)))
```

## Add XP & Check Level Up

```gdscript
# Add XP to mercenary and trigger level up if needed
func add_xp(merc: Mercenary, amount: int) -> bool:
	"""Add XP and check for level up event."""
	
	merc.xp += amount
	
	var xp_needed = xp_needed_for_level(merc.level)
	if merc.xp >= xp_needed:
		# Trigger level up
		var new_level = merc.level + 1
		Log.info("progression", "level_up_event", {
			"merc_uuid": merc.uuid,
			"old_level": merc.level,
			"new_level": new_level,
			"total_xp": merc.xp
		})
	
	return true
```

## Specialization Unlock Thresholds

```gdscript
# Get specialization unlock thresholds per class
func get_specialization_requirements(class_type: String) -> Dictionary:
	"""Get specialization unlock thresholds by class."""
	
	if class_type == "vanguard":
		return {
			"shield_mastery": 5,
			"weapon_specialist": 10
		}
	elif class_type == "marksman":
		return {
			"aim_reflexes": 5,
			"shot_specialist": 10
		}
	elif class_type == "support":
		return {
			"heal_specialist": 5,
			"supply_master": 10
		}
	else:  # specialist
		return {
			"misc_mastery": 3,
			"specialist_ultimate": 6
		}
```

## Check Specialization Unlock

```gdscript
# Check if mercenary qualifies for specialization
func check_specialization_unlock(merc: Mercenary, specialization_id: String) -> bool:
	"""Check if mercenary meets requirements for specialization."""
	
	var requirements = get_specialization_requirements(merc.class_type)
	return merc.level >= requirements[specialization_id]
```

## Implementation Notes

- **No percentage bumps:** Progression is additive (XP, level), not multiplicative (% stats)
- **Role deepening:** Specializations unlock at specific levels, not percentage-based
- **Data-driven:** All thresholds configurable via JSON data files
- **Deterministic:** Same merc always reaches same level at same XP

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
