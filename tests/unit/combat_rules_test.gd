extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript combat rules (mirrors Python core combat tests).


func _make_merc(
	p_uuid: String = "m1", p_class: String = "vanguard", p_max_health: int = 100, p_health: int = 100
) -> MercenaryData:
	var merc := MercenaryData.new(p_uuid, p_class, "common", 1)
	merc.max_health = p_max_health
	merc.health = p_health
	return merc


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
	var merc := _make_merc("m1", "vanguard", 100, 25)
	assert_false(CombatRules.is_downed(merc))
	merc.health = 24
	assert_true(CombatRules.is_downed(merc))
	merc.health = 0
	assert_true(CombatRules.is_downed(merc))


func test_bleed_out_timer_decreases_and_kills() -> void:
	var merc := _make_merc()
	merc.bleed_timer = 5.0
	CombatRules.update_bleed_timer(merc, 2.0)
	assert_in_delta(merc.bleed_timer, 3.0, 0.001)
	assert_ne(merc.state, "dead")
	CombatRules.update_bleed_timer(merc, 3.0)
	assert_in_delta(merc.bleed_timer, 0.0, 0.001)
	assert_eq(merc.state, "dead")


func test_only_support_can_revive() -> void:
	assert_true(CombatRules.can_revive(_make_merc("s", "support")))
	assert_false(CombatRules.can_revive(_make_merc("v", "vanguard")))


func test_support_revive_restores_target_and_costs_health() -> void:
	var target := _make_merc("t1", "vanguard", 100, 10)
	var reviver := _make_merc("r1", "support", 100, 100)
	assert_true(CombatRules.perform_revive(reviver, target))
	assert_eq(target.health, 60)
	assert_eq(reviver.health, 75)


func test_non_support_cannot_revive() -> void:
	var target := _make_merc("t1", "vanguard", 100, 10)
	var reviver := _make_merc("r1", "vanguard", 100, 100)
	assert_false(CombatRules.perform_revive(reviver, target))
	assert_eq(target.health, 10)


func test_cannot_revive_non_downed_target() -> void:
	var target := _make_merc("t1", "vanguard", 100, 80)
	var reviver := _make_merc("r1", "support", 100, 100)
	assert_false(CombatRules.perform_revive(reviver, target))


func test_reviver_with_too_low_health_cannot_revive() -> void:
	var target := _make_merc("t1", "vanguard", 100, 10)
	var reviver := _make_merc("r1", "support", 100, 25)
	assert_false(CombatRules.perform_revive(reviver, target))


func test_dead_reviver_or_target_cannot_revive() -> void:
	var target := _make_merc("t1", "vanguard", 100, 10)
	var dead_reviver := _make_merc("r1", "support", 100, 100)
	dead_reviver.state = "dead"
	assert_false(CombatRules.perform_revive(dead_reviver, target))

	var dead_target := _make_merc("t2", "vanguard", 100, 0)
	dead_target.state = "dead"
	var reviver := _make_merc("r2", "support", 100, 100)
	assert_false(CombatRules.perform_revive(reviver, dead_target))


func test_extract_dead_merc_stays_dead() -> void:
	var merc := _make_merc("dead")
	merc.state = "dead"
	CombatRules.extract_merc(merc)
	assert_eq(merc.state, "dead")
	var alive := _make_merc("alive")
	CombatRules.extract_merc(alive)
	assert_eq(alive.state, "extracted")
