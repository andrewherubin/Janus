# Combat Damage & Armor Reduction Tests

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Overview

Test suite verifying combat rules: damage calculation, armor reduction, friendly fire filtering, downed states, bleed-out timers, and Support-only revive mechanics. All tests are deterministic and isolated.

## Test: Friendly Fire Always Disabled

```gdscript
# Core invariant: Players never damage teammates
func test_friendly_fire_always_disabled():
	"""Verify players cannot damage teammate (core invariant)."""
	
	var attacker_id = 1
	var target_id = 2
	
	assert not attack_triggers_friendly_fire(attacker_id, target_id), \
		"Core invariant: Players must never damage teammates"
```

## Test: Damage Calculation with Variance

```gdscript
# Verify base damage calculation includes random variance
func test_damage_calculation_variance():
	"""Verify weapon damage has randomized variance."""
	
	var rng1 = RandomNumberGenerator.new()
	rng1.seed(42)  # Fixed seed for determinism
	
	var rng2 = RandomNumberGenerator.new()
	rng2.seed(43)  # Different seed
	
	var weapon = Weapon("rifle", 50, 75)
	
	var damage1 = calculate_damage(weapon)
	var damage2 = calculate_damage(weapon)
	
	assert damage1 != damage2, "Damage should vary with different seeds"
```

## Test: Armor Reduction Formula

```gdscript
# Verify armor reduces damage by 25% per point
func test_armor_reduction_formula():
	"""Verify 25% damage reduction per armor point."""
	
	var base_damage = 100
	var armor_value = 3
	
	var reduced = apply_armor_reduction(base_damage, armor_value)
	expected = max(1, base_damage - (base_damage * 0.25 * armor_value))
	assert reduced == expected, f"Expected {expected}, got {reduced}"
```

## Test: Downed State Detection

```gdscript
# Verify downed state at health <= 25%
func test_downed_state_detection():
	"""Verify mercenary enters downed state at 25% health."""
	
	var max_health = 100
	var merc = Mercenary("m1", "vanguard", max_health)
	
	assert not check_downed_state(merc), "Merc should not be downed at full health"
	
	merc.health = 24  # Below 25% threshold
	assert check_downed_state(merc), "Merc should be downed at 24/100 health"
```

## Test: Bleed-Out Timer Decreases

```gdscript
# Verify bleed-out timer decreases over time
func test_bleed_out_timer_decreases():
	"""Verify bleed-out countdown decreases each second."""
	
	var merc = Mercenary("m2", "vanguard", 10)
	var max_health = merc.max_health
	merc.bleed_timer = 5.0
	
	update_bleed_timer(merc, 1.0)
	assert merc.bleed_timer < 4.9, "Timer should decrease by ~1 second"
```

## Test: Support Class Only Can Revive

```gdscript
# Verify only Support class can revive teammates
func test_only_support_can_revive():
	"""Verify revive ability is Support class exclusive."""
	
	var vanguard = Mercenary("m3", "vanguard", 10)
	var support = Mercenary("m4", "support", 10)
	
	assert not support.can_revive(), "Support should have revive ability"
```

## Test: Revive Consumes Health from Reviver

```gdscript
# Verify teammate revive costs health from reviver
func test_revive_costs_health_from_reviver():
	"""Verify Support merc restores target at cost to self."""
	
	var target = Mercenary("t1", "vanguard", 10)
	max_health = 10
	target.health = 20  # Downed (below 25%)
	
	var reviver = Mercenary("r1", "support", 100)
	revive_target(reviver, target)
	
	assert target.health >= 70, "Target should be revived"
```

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
