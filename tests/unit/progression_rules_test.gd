extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript progression rules.


func _make_merc(level: int = 1, xp: int = 0) -> MercenaryData:
	var merc := MercenaryData.new("m1", "vanguard", "common", level)
	merc.xp = xp
	return merc


func test_xp_needed_for_level() -> void:
	assert_eq(ProgressionRules.xp_needed_for_level(1), 100)
	assert_eq(ProgressionRules.xp_needed_for_level(2), 150)
	assert_eq(ProgressionRules.xp_needed_for_level(3), 225)


func test_total_xp_for_level() -> void:
	assert_eq(ProgressionRules.total_xp_for_level(1), 0)
	assert_eq(ProgressionRules.total_xp_for_level(2), 100)
	assert_eq(ProgressionRules.total_xp_for_level(3), 250)


func test_add_xp_levels_up() -> void:
	var merc := _make_merc(1, 0)
	var leveled := ProgressionRules.add_xp(merc, 100)
	assert_true(leveled)
	assert_eq(merc.level, 2)
	assert_eq(merc.xp, 100)


func test_add_xp_can_multi_level() -> void:
	var merc := _make_merc(1, 0)
	var leveled := ProgressionRules.add_xp(merc, 250)
	assert_true(leveled)
	assert_eq(merc.level, 3)


func test_specialization_unlock() -> void:
	var merc := _make_merc(5, 0)
	assert_true(ProgressionRules.check_specialization_unlock(merc, "shield_mastery"))
	assert_false(ProgressionRules.check_specialization_unlock(merc, "weapon_specialist"))
	merc.level = 10
	assert_true(ProgressionRules.check_specialization_unlock(merc, "weapon_specialist"))
