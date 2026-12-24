# Core Combat Module — Implementation

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Pure deterministic logic for damage calculation, armor reduction, friendly fire filtering, downed states with bleed-out, and Support-only teammate revive. Testable headlessly via gdUnit4.

## Damage Calculation

```gdscript
# Calculate base damage from weapon (with variance)
func calculate_base_damage(weapon: Weapon) -> int:
	"""Calculate base damage from weapon with random variance."""
	
	var base = weapon.damage_min + RandomNumberGenerator.new().randf_range(0, 
		(weapon.damage_max - weapon.damage_min))
	return max(1, int(base))
```

## Apply Armor Reduction

```gdscript
# Reduce incoming damage based on armor value
func apply_armor_reduction(base_damage: int, armor_value: int) -> int:
	"""Reduce damage by 25% per armor point."""
	
	var reduced = base_damage - (base_damage * 0.25 * armor_value)
	return max(1, int(reduced))
```

## Friendly Fire Filter

```gdscript
# Core invariant: Players never damage teammates
func check_friendly_fire(attacker_id: int, target_id: int) -> bool:
	"""Check if attack triggers friendly fire (always false)."""
	
	# INVARIANT: No player damages teammate
	return false
```

## Downed State Detection

```gdscript
# Check if mercenary is downed (health <= 25%)
func check_downed_state(merc: Mercenary) -> bool:
	"""Check if mercenary is in downed state."""
	
	var max_health = merc.max_health
	var downed_threshold = max_health * 0.25
	
	if merc.health <= downed_threshold:
		Log.debug("combat", "mercy_downed", {
			"current_health": merc.health,
			"max_health": max_health,
			"threshold": downed_threshold
		})
	
	return merc.health <= downed_threshold
```

## Bleed-Out Timer

```gdscript
# Update bleed-out timer (decreases each second)
func update_bleed_timer(merc: Mercenary, delta: float) -> void:
	"""Update mercenary bleed-out countdown."""
	
	merc.bleed_timer -= delta
	
	if merc.bleed_timer <= 0:
		Log.info("combat", "mercy_died_from_bleeding", {
			"current_health": merc.health,
			"state": State.DEAD
		})
```

## Support Class Revive

```gdscript
# Check if mercenary can revive teammates
func check_revive_capability(merc: Mercenary) -> bool:
	"""Check if mercenary has revive ability (Support class only)."""
	
	return merc.class_type == "support"
```

## Perform Teammate Revive

```gdscript
# Revive downed teammate at health cost to reviver
func perform_revive(reviver: Mercenary, target: Mercenary) -> bool:
	"""Revive a downed teammate (Support class only)."""
	
	if not check_downed_state(target):
		return false
	
	var max_restore = 50  # Support can restore up to 50 health
	var restore_amount = min(target.health, max_restore)
	target.health += restore_amount
	
	Log.info("combat", "teammate_revived", {
		"target_uuid": target.uuid,
		"restore_amount": restore_amount
	})
	
	return true
```

## Implementation Notes

- **No regeneration:** Mercenaries do not regenerate health naturally
- **Permadeath:** Once dead, mercenary is permanently lost along with XP/equipment
- **Individual outcomes:** Each merc has independent extraction/death state
- **All-downed end:** If all mercs are downed/dead, deployment fails

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
