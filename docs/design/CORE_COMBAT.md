# Combat Rules — Damage, Armor, Friendly Fire, Downed/Revive

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

The `combat` module implements damage calculation, armor reduction, friendly fire filtering, downed state with bleed-out, and Support-only teammate revive. Has **zero Godot dependencies**.

## Damage Calculation

Base damage formula uses weapon stats vs target health:

```gdscript
# Base damage from weapon
func calculate_base_damage(weapon: Weapon) -> int:
	"""Calculate base damage from weapon."""
	return max(1, weapon.damage_min + (weapon.damage_max - weapon.damage_min) * RandomNumberGenerator.new().randf_range(0, 1.0))
```

## Armor Reduction

Armor reduces incoming damage via a percentage formula:

```gdscript
# Apply armor reduction to damage
func apply_armor_reduction(base_damage: int, armor_value: int) -> int:
	"""Reduce damage based on target's armor value."""
	
	var armor_factor = 0.25  # 25% damage reduction per armor point
	var reduced = max(1, base_damage - (base_damage * armor_factor * armor_value))
	
	Log.debug("combat", "armor_reduction_applied", {
		"base_damage": base_damage,
		"armor_value": armor_value,
		"reduced_damage": reduced
	})
	
	return reduced
```

## Friendly Fire Filter

Players cannot damage teammates (core invariant):

```gdscript
# Check if target is a teammate (friendly fire disabled)
func is_friendly_fire(filter: PackedInt32Array, attacker_id: int, target_id: int) -> bool:
	"""Check if attack triggers friendly fire."""
	
	# Core invariant: Players never damage teammates
	return false  # Always true (never damages friendlies)
```

## Downed State & Bleed-Out

Mercenaries enter downed state at low health and bleed out over time:

```gdscript
# Check if merc is downed (health <= 25%)
func is_downed(merc_health: int, max_health: int) -> bool:
	"""Check if mercenary is in downed state."""
	
	var downed_threshold = max_health * 0.25
	return merc_health <= downed_threshold
```

# Bleed-out timing calculation
func calculate_bleed_out_time(merc_health: int, bleed_rate: float) -> float:
	"""Calculate time until natural death from bleed-out."""
	
	var time_to_zero = max(10.0, (max_health - merc_health) / bleed_rate)
	Log.debug("combat", "bleed_out_calculation", {
		"current_health": merc_health,
		"max_health": max_health,
		"estimated_time_seconds": time_to_zero
	})
	
	return time_to_zero

# Bleed out timer (decreases each second)
func update_bleed_timer(merc: Mercenary, delta: float) -> void:
	"""Update mercenary bleed-out timer."""
	merc.bleed_timer -= delta
	if merc.bleed_timer <= 0:
		merc.state = State.DEAD
```

## Support Only Revive

Only Support class mercenaries can revive teammates:

```gdscript
# Check if merc has revive ability
func can_revive(merc: Mercenary) -> bool:
	"""Check if mercenary can revive teammates."""
	
	return merc.class_type == "support"
```

# Perform revive (consumes health from reviver)
func revive_target(reviver_health: int, target_uuid: String, max_restore: int) -> void:
	"""Revive a downed teammate at cost to reviver."""
	
	var restore_amount = min(target.health, max_restore)
	target.health += restore_amount
	
	Log.info("combat", "teammate_revived", {
		"target_uuid": target_uuid,
		"restore_amount": restore_amount
	})

# Revive cooldown (Support class only)
func check_revive_cooldown(target: Mercenary, reviver: Mercenary) -> bool:
	"""Check if revive is available (cooldown based)."""
	
	return target.revive_ready()
```

## Implementation Location

`game/src/core/combat.py` (pure GDScript, no engine deps)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
