extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript combat/revive capability rules (mirrors Python
## core combat tests; no class-based revive checks).


func test_damage_within_weapon_bounds() -> void:
	var weapon := WeaponData.new("rifle", "Rifle", 35, 45)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in range(200):
		var damage := CombatRules.calculate_base_damage(weapon, rng)
		assert_true(damage >= 35 and damage <= 45, "damage out of bounds: %s" % damage)


func test_damage_is_deterministic_with_seed() -> void:
	var weapon := WeaponData.new("rifle", "Rifle", 10, 100)
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 42
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 42
	var first: Array[int] = []
	var second: Array[int] = []
	for i in range(10):
		first.append(CombatRules.calculate_base_damage(weapon, rng_a))
		second.append(CombatRules.calculate_base_damage(weapon, rng_b))
	assert_eq(first, second)
	assert_true(first.size() > 1)


func test_armor_reduction_formula() -> void:
	assert_eq(CombatRules.apply_armor_reduction(100, 0), 100)
	assert_eq(CombatRules.apply_armor_reduction(100, 1), 75)
	assert_eq(CombatRules.apply_armor_reduction(100, 2), 50)
	assert_eq(CombatRules.apply_armor_reduction(100, 3), 25)
	assert_eq(CombatRules.apply_armor_reduction(100, 4), 1)
	assert_eq(CombatRules.apply_armor_reduction(10, 1), 7)


func test_friendly_fire_is_always_disabled() -> void:
	assert_false(CombatRules.check_friendly_fire("1", "2"))
	assert_false(CombatRules.check_friendly_fire("1", "1"))
	assert_false(CombatRules.check_friendly_fire("a", "b"))


func test_downed_threshold_is_below_25_percent() -> void:
	assert_false(CombatRules.is_downed_health(25, 100))
	assert_true(CombatRules.is_downed_health(24, 100))
	assert_true(CombatRules.is_downed_health(0, 100))
	assert_true(CombatRules.is_downed_health(17, 70))


func test_revive_health_result_costs_25_and_heals_up_to_50_capped() -> void:
	var standard := CombatRules.revive_health_result(100, 10, 100)
	assert_eq(int(standard.get("reviver_health", 0)), 75)
	assert_eq(int(standard.get("target_health", 0)), 60)
	assert_eq(int(standard.get("heal", 0)), 50)
	var capped := CombatRules.revive_health_result(100, 0, 40)
	assert_eq(int(capped.get("reviver_health", 0)), 75)
	assert_eq(int(capped.get("target_health", 0)), 40)
	assert_eq(int(capped.get("heal", 0)), 40)
	var low := CombatRules.revive_health_result(26, 0, 100)
	assert_eq(int(low.get("reviver_health", 0)), 1)


func test_capability_revive_requires_effective_aid_two_or_resolved_flag() -> void:
	assert_true(CombatRules.can_revive_capabilities({"aid": 2.0}))
	assert_true(CombatRules.can_revive_capabilities({"aid": 4.2}))
	assert_false(CombatRules.can_revive_capabilities({"aid": 1.99}))
	assert_false(CombatRules.can_revive_capabilities({}))
	assert_true(CombatRules.can_revive_resolved({"revive_capable": true}))
	assert_true(CombatRules.can_revive_resolved({"effective_capabilities": {"aid": 2.0}}))
	assert_false(CombatRules.can_revive_resolved({"effective_capabilities": {"aid": 1.0}}))
	assert_false(CombatRules.can_revive_resolved({}))
	assert_true(CombatRules.can_revive_profile({"revive_capable": true}))
	assert_true(CombatRules.can_revive_profile({"resolved_kit": {"effective_capabilities": {"aid": 3.0}}}))
	assert_true(CombatRules.can_revive_profile({"effective_capabilities": {"aid": 2.0}}))
	assert_false(CombatRules.can_revive_profile({"effective_capabilities": {"aid": 1.0}}))
	assert_true(CombatRules.can_revive_key("medic"))
	assert_true(CombatRules.can_revive_key("line+stretcher_bearer"))
	assert_true(CombatRules.can_revive_key("support"))
	assert_false(CombatRules.can_revive_key("line"))
	assert_false(CombatRules.can_revive_key(""))
	assert_in_delta(CombatRules.revive_channel_seconds(false), 4.0, 0.001)
	assert_in_delta(CombatRules.revive_channel_seconds(true), 3.0, 0.001)
	assert_in_delta(CombatRules.revive_channel_seconds({"has_stretcher_bearer": true}), 3.0, 0.001)
	assert_in_delta(CombatRules.revive_channel_seconds({"revive_channel_seconds": 2.5}), 2.5, 0.001)
	assert_in_delta(CombatRules.REVIVE_BLEEDOUT_SECONDS, 30.0, 0.001)
