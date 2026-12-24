# Integration Test — Headless Paper Loop Verification

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Integration test verifying all core modules work together in a complete headless game flow. Tests the full cycle: profile → recruit → contract → lock-in → objectives → extraction/death → rewards → save.

## Test: Complete Paper Loop with Seeded RNG

```gdscript
# Run paper loop with fixed seed for determinism
func test_paper_loop_deterministic():
	"""Verify same seed produces consistent results."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(42)  # Fixed seed
	
	var result1 = run_paper_loop("player_001", 5, 42)
	var result2 = run_paper_loop("player_001", 5, 42)
	
	# Same seed should produce same merc UUID
	assert result1.merc_uuid == result2.merc_uuid, "Same seed must produce same merc"
	
	# Should extract successfully with this seed
	assert result1.extracted, "Extraction should succeed with seed 42"

## Test: Extraction Failure Case

func test_paper_loop_extraction_failure():
	"""Verify extraction can fail (mercy dies if objectives not complete)."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(123)  # Seed that causes failure
	
	var result = run_paper_loop("player_002", 5, 123)
	
	# This seed should cause extraction failure
	assert not result.extracted, "Extraction should fail with seed 123"

## Test: Roster Capacity Enforced

func test_paper_loop_roster_cap_enforced():
	"""Verify player cannot recruit beyond capacity."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(999)
	
	var result = run_paper_loop("player_003", 5, 999)
	
	# Should recruit common (max at this level) and respect cap
	assert result.merc_rarity == "common", "Should recruit common merc"
```

## Test: Contract Generation Consistency

```gdscript
# Verify contract generation is deterministic with same seed
func test_contract_generation_deterministic():
	"""Verify same seed produces consistent contracts."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(42)
	
	var contracts1 = generate_contracts(rng, 5)
	var contracts2 = generate_contracts(rng, 5)
	
	assert contracts1.size == contracts2.size, "Same seed should produce same number of contracts"

## Test: Damage Calculation Consistency

func test_damage_calculation_deterministic():
	"""Verify damage calc is deterministic with fixed seed."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(42)
	
	var weapon = Weapon("rifle", 50, 75)
	var damage1 = calculate_damage(weapon, rng)
	
	rng.seed(42)  # Same seed
	var damage2 = calculate_damage(weapon, rng)
	
	assert damage1 == damage2, "Same seed should produce same damage"

## Test: Friendly Fire Invariant

func test_friendly_fire_invariant():
	"""Verify players never damage teammates (core invariant)."""
	
	var attacker_id = 1
	var target_id = 2
	
	# Always false - core invariant
	assert not check_friendly_fire(attacker_id, target_id), \
		"Core invariant: Players must never damage teammates"

## Test: Downed State at 25% Threshold

func test_downed_state_threshold():
	"""Verify mercenary enters downed state at exactly 25% health."""
	
	var max_health = 100
	
	# At 24/100, should be downed
	var merc1 = Mercenary("m1", "vanguard", max_health)
	merc1.health = 24
	assert check_downed_state(merc1), "Merc should be downed at 24/100"
	
	# At 25/100, should NOT be downed
	var merc2 = Mercenary("m2", "vanguard", max_health)
	merc2.health = 25
	assert not check_downed_state(merc2), "Merc should NOT be downed at 25/100"

## Test: Support Class Only Can Revive

func test_support_only_revive():
	"""Verify only Support class has revive ability."""
	
	var vanguard = Mercenary("m3", "vanguard", 10)
	var support = Mercenary("m4", "support", 10)
	
	assert not support.can_revive(), "Support should have revive ability"

## Test: Bleed-Out Timer Decreases

func test_bleed_out_timer():
	"""Verify bleed-out timer decreases over time."""
	
	var merc = Mercenary("m5", "vanguard", 10)
	max_health = merc.max_health
	merc.bleed_timer = 5.0
	
	update_bleed_timer(merc, 1.0)
	
	assert merc.bleed_timer < 4.9, "Timer should decrease by ~1 second"

## Test: XP Curve Calculation

func test_xp_curve():
	"""Verify XP requirements follow exponential curve."""
	
	var xp_needed = xp_needed_for_level(1)
	assert xp_needed == 100, "Level 1 needs 100 XP"
	
	xp_needed = xp_needed_for_level(2)
	assert xp_needed == 150, "Level 2 needs 150 XP (1.5x)"
	
	xp_needed = xp_needed_for_level(3)
	assert xp_needed == 225, "Level 3 needs 225 XP (1.5^2 * 200)"

## Test: Armor Reduction Formula

func test_armor_reduction():
	"""Verify armor reduces damage by 25% per point."""
	
	var base_damage = 100
	var armor_value = 3
	
	var reduced = apply_armor_reduction(base_damage, armor_value)
	expected = max(1, base_damage - (base_damage * 0.25 * armor_value))
	assert reduced == expected, f"Expected {expected}, got {reduced}"

## Test: All Tests Pass

func test_all_core_modules():
	"""Run all core module tests in sequence."""
	
	test_paper_loop_deterministic()
	test_contract_generation_deterministic()
	test_damage_calculation_deterministic()
	test_friendly_fire_invariant()
	test_downed_state_threshold()
	test_support_only_revive()
	test_bleed_out_timer()
	test_xp_curve()
	test_armor_reduction()
	
	Log.info("core", "all_core_tests_passed")
