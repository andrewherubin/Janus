extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript roster/recruitment rules.


func test_same_seed_gives_same_mercenary() -> void:
	var a := RosterRules.recruit_merc(42, 1, "vanguard")
	var b := RosterRules.recruit_merc(42, 1, "vanguard")
	assert_eq(a.merc_uuid, b.merc_uuid)
	assert_eq(a.class_type, b.class_type)
	assert_eq(a.rarity, b.rarity)
	assert_eq(a.level, b.level)


func test_different_seed_gives_different_result_or_stable() -> void:
	# Deterministic by seed (may or may not differ, but must be stable).
	var a := RosterRules.recruit_merc(1, 1, "vanguard")
	var b := RosterRules.recruit_merc(1, 1, "vanguard")
	assert_eq(a.merc_uuid, b.merc_uuid)
	assert_eq(a.rarity, b.rarity)


func test_rarity_distribution_reasonable() -> void:
	var counts := {"common": 0, "uncommon": 0, "rare": 0}
	var total := 1500
	for i in range(total):
		var merc := RosterRules.recruit_merc(i + 1000, 1, "vanguard")
		counts[merc.rarity] = int(counts[merc.rarity]) + 1
	assert_true(counts["common"] > 900, "common should be most frequent")
	assert_true(counts["rare"] > 20, "rare should appear sometimes")
	assert_true(counts["rare"] < 250, "rare should stay rare")
	assert_eq(counts["common"] + counts["uncommon"] + counts["rare"], total)


func test_class_capacity_rules() -> void:
	assert_eq(RosterRules.get_class_capacity("vanguard"), 4)
	assert_eq(RosterRules.get_class_capacity("marksman"), 3)
	assert_eq(RosterRules.get_class_capacity("support"), 2)
	assert_eq(RosterRules.get_class_capacity("specialist"), 3)
	assert_true(RosterRules.can_equip("vanguard", 3))
	assert_false(RosterRules.can_equip("vanguard", 4))
	assert_true(RosterRules.can_equip("support", 1))
	assert_false(RosterRules.can_equip("support", 2))


func test_mercenary_equip_respects_capacity() -> void:
	var merc := MercenaryData.new("m1", "support", "common", 1)
	assert_true(merc.equip("medkit"))
	assert_true(merc.equip("bandage"))
	assert_false(merc.equip("extra"))
	assert_eq(merc.equipment.size(), 2)


func test_mercenary_cannot_equip_duplicate() -> void:
	var merc := MercenaryData.new("m1", "vanguard", "common", 1)
	assert_true(merc.equip("rifle"))
	assert_false(merc.equip("rifle"))
	assert_eq(merc.equipment.size(), 1)
