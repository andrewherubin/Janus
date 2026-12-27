extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript progression rules.

const FIXTURE_PATH := "res://game/tests/parity/rewards_progression_cases.json"


func _make_merc(level: int = 1, xp: int = 0, class_type: String = "vanguard", state: String = "active") -> MercenaryData:
	var merc := MercenaryData.new("m1", class_type, "common", level)
	merc.xp = xp
	merc.state = state
	return merc


func _load_fixture() -> Dictionary:
	var file := FileAccess.open(FIXTURE_PATH, FileAccess.READ)
	assert_is_not_null(file)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(typeof(parsed) == TYPE_DICTIONARY)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


func _merc_from_case(item: Dictionary) -> MercenaryData:
	var merc := MercenaryData.new(
		str(item.get("uuid", "")),
		str(item.get("class_type", "vanguard")),
		"common",
		int(item.get("level", 1))
	)
	merc.xp = int(item.get("xp", 0))
	merc.state = str(item.get("state", "active"))
	return merc


func _string_array_matches(actual: Variant, expected: Array) -> bool:
	if typeof(actual) != TYPE_ARRAY:
		return false
	var actual_arr: Array = actual
	if actual_arr.size() != expected.size():
		return false
	for i in range(actual_arr.size()):
		if str(actual_arr[i]) != str(expected[i]):
			return false
	return true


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


func test_specialization_helpers_and_effects() -> void:
	assert_true(_string_array_matches(ProgressionRules.get_unlocked_specializations("vanguard", 1), []))
	assert_true(_string_array_matches(ProgressionRules.get_unlocked_specializations("vanguard", 5), ["shield_mastery"]))
	assert_true(_string_array_matches(ProgressionRules.get_unlocked_specializations("vanguard", 10), ["shield_mastery", "weapon_specialist"]))
	assert_true(_string_array_matches(ProgressionRules.newly_unlocked_specializations("vanguard", 1, 5), ["shield_mastery"]))
	assert_true(_string_array_matches(ProgressionRules.newly_unlocked_specializations("vanguard", 5, 4), []))
	assert_true(_string_array_matches(ProgressionRules.newly_unlocked_specializations("marksman", 9, 10), ["shot_specialist"]))
	assert_eq(ProgressionRules.specialization_xp_bonus_percent("marksman", 5), 5)
	assert_eq(ProgressionRules.specialization_xp_bonus_percent("marksman", 10), 15)
	assert_eq(ProgressionRules.get_specialization_effect("shield_mastery").get("name", ""), "Shield Mastery")
	assert_eq(int(ProgressionRules.get_specialization_effect("unknown_spec").get("xp_bonus_percent", -1)), 0)


func test_idempotency_guard_helper() -> void:
	assert_true(ProgressionRules.should_apply_mission_rewards(true, false))
	assert_false(ProgressionRules.should_apply_mission_rewards(true, true))
	assert_false(ProgressionRules.should_apply_mission_rewards(false, false))
	assert_false(ProgressionRules.should_apply_mission_rewards(false, true))


func test_player_level_and_add_xp() -> void:
	assert_eq(ProgressionRules.player_level_for_xp(-50), 1)
	assert_eq(ProgressionRules.player_level_for_xp(0), 1)
	assert_eq(ProgressionRules.player_level_for_xp(99), 1)
	assert_eq(ProgressionRules.player_level_for_xp(100), 2)
	assert_eq(ProgressionRules.player_level_for_xp(250), 3)
	var no_level := ProgressionRules.add_player_xp(0, 60)
	assert_eq(int(no_level["player_xp"]), 60)
	assert_eq(int(no_level["player_level"]), 1)
	assert_false(bool(no_level["leveled_up"]))
	var leveled := ProgressionRules.add_player_xp(60, 60)
	assert_eq(int(leveled["player_xp"]), 120)
	assert_eq(int(leveled["player_level"]), 2)
	assert_true(bool(leveled["leveled_up"]))
	var multi := ProgressionRules.add_player_xp(0, 500)
	assert_eq(int(multi["player_level"]), 4)


func test_shared_parity_fixture_mission_rewards() -> void:
	var fixture := _load_fixture()
	var cases: Array = fixture.get("mission_reward_cases", [])
	assert_true(cases.size() >= 5)
	for case_variant in cases:
		var case_data: Dictionary = case_variant
		var mercs: Array[MercenaryData] = []
		for item in case_data.get("mercenaries", []):
			mercs.append(_merc_from_case(item as Dictionary))
		var breakdown := ProgressionRules.calculate_mission_rewards(
			mercs,
			str(case_data.get("outcome", "")),
			float(case_data.get("reward_multiplier", 1.0)),
			bool(case_data.get("is_hard", false)),
			int(case_data.get("player_xp", 0)),
			float(case_data.get("bonus_xp_percent", 0.0))
		)
		var expected: Dictionary = case_data.get("expected", {})
		var case_name := str(case_data.get("name", ""))
		assert_eq(bool(breakdown.get("rewarded", false)), bool(expected.get("rewarded", false)), case_name)
		assert_in_delta(float(breakdown.get("mission_factor", 0.0)), float(expected.get("mission_factor", 0.0)), 0.0001, case_name)
		for key in [
			"extracted_count",
			"eligible_survivor_count",
			"merc_base_xp",
			"total_merc_xp",
			"total_player_xp",
			"player_xp_before",
			"player_xp_after",
			"player_level_before",
			"player_level_after",
			"level_ups",
		]:
			assert_eq(int(breakdown.get(key, -1)), int(expected.get(key, -2)), "%s:%s" % [case_name, key])
		assert_eq(bool(breakdown.get("player_leveled_up", false)), bool(expected.get("player_leveled_up", false)), case_name)
		var entries: Array = breakdown.get("mercenaries", [])
		var exp_entries: Array = expected.get("mercenaries", [])
		assert_eq(entries.size(), exp_entries.size(), case_name)
		for i in range(entries.size()):
			var actual: Dictionary = entries[i]
			var exp: Dictionary = exp_entries[i]
			for key in [
				"xp_gained",
				"xp_before",
				"xp_after",
				"level_before",
				"level_after",
				"specialization_bonus_percent",
			]:
				assert_eq(int(actual.get(key, -1)), int(exp.get(key, -2)), "%s:%s" % [case_name, key])
			assert_eq(str(actual.get("uuid", "")), str(exp.get("uuid", "")), case_name)
			assert_eq(bool(actual.get("leveled_up", false)), bool(exp.get("leveled_up", false)), case_name)
			assert_true(
				_string_array_matches(actual.get("newly_unlocked_specializations", []), exp.get("newly_unlocked_specializations", [])),
				"%s:newly" % case_name
			)
			assert_true(
				_string_array_matches(actual.get("unlocked_specializations", []), exp.get("unlocked_specializations", [])),
				"%s:unlocked" % case_name
			)


func test_shared_parity_fixture_player_progress() -> void:
	var fixture := _load_fixture()
	var cases: Array = fixture.get("player_progress_cases", [])
	assert_true(cases.size() >= 5)
	for case_variant in cases:
		var case_data: Dictionary = case_variant
		var actual := ProgressionRules.normalize_player_progress(case_data.get("raw_xp", null), case_data.get("raw_level", null))
		var expected: Dictionary = case_data.get("expected", {})
		assert_eq(int(actual.get("player_xp", -1)), int(expected.get("player_xp", -2)), str(case_data.get("name", "")))
		assert_eq(int(actual.get("player_level", -1)), int(expected.get("player_level", -2)), str(case_data.get("name", "")))
	var add_cases: Array = fixture.get("player_add_cases", [])
	for case_variant in add_cases:
		var case_data: Dictionary = case_variant
		var actual := ProgressionRules.add_player_xp(int(case_data.get("start", 0)), int(case_data.get("amount", 0)))
		assert_eq(int(actual.get("player_xp", -1)), int(case_data.get("expected_xp", -2)))
		assert_eq(int(actual.get("player_level", -1)), int(case_data.get("expected_level", -2)))
		assert_eq(bool(actual.get("leveled_up", false)), bool(case_data.get("leveled_up", false)))


func test_apply_mission_rewards_mutates_mercs_and_grants_zero_on_failure() -> void:
	var merc := _make_merc(1, 0, "vanguard", "extracted")
	var breakdown := ProgressionRules.apply_mission_rewards([merc], "completed", 1.0, false, 60)
	assert_eq(merc.xp, 120)
	assert_eq(merc.level, 2)
	assert_eq(int(breakdown.get("total_player_xp", 0)), 60)
	assert_eq(int(breakdown.get("player_xp_after", 0)), 120)
	assert_eq(int(breakdown.get("player_level_after", 0)), 2)
	assert_true(bool(breakdown.get("player_leveled_up", false)))

	var before_xp := merc.xp
	var before_level := merc.level
	var failed_breakdown := ProgressionRules.apply_mission_rewards([merc], "failed", 2.0, true, 120)
	assert_eq(merc.xp, before_xp)
	assert_eq(merc.level, before_level)
	assert_eq(int(failed_breakdown.get("total_merc_xp", -1)), 0)
	assert_eq(int(failed_breakdown.get("total_player_xp", -1)), 0)
	assert_eq(int(failed_breakdown.get("player_xp_after", -1)), 120)
	assert_false(bool(failed_breakdown.get("rewarded", true)))


func test_unlock_and_specialization_bonus_on_level_up() -> void:
	var merc := _make_merc(4, 700, "vanguard", "extracted")
	var breakdown := ProgressionRules.apply_mission_rewards([merc], "completed")
	assert_eq(merc.level, 5)
	var entry: Dictionary = (breakdown.get("mercenaries", []) as Array)[0]
	assert_true(_string_array_matches(entry.get("newly_unlocked_specializations", []), ["shield_mastery"]))
	assert_true(_string_array_matches(entry.get("unlocked_specializations", []), ["shield_mastery"]))
	var merc2 := _make_merc(5, 0, "marksman", "extracted")
	merc2.class_type = "marksman"
	var specialized := ProgressionRules.apply_mission_rewards([merc2], "completed")
	var entry2: Dictionary = (specialized.get("mercenaries", []) as Array)[0]
	assert_eq(int(entry2.get("specialization_bonus_percent", 0)), 5)
	assert_eq(int(entry2.get("xp_gained", 0)), 126)


func test_completed_greater_than_partial_player_xp() -> void:
	var m1 := _make_merc(1, 0, "vanguard", "extracted")
	var completed := ProgressionRules.calculate_mission_rewards([m1], "completed")
	var m2 := _make_merc(1, 0, "vanguard", "extracted")
	var reserve := _make_merc(1, 0, "marksman", "active")
	reserve.merc_uuid = "m3"
	var partial := ProgressionRules.calculate_mission_rewards([m2, reserve], "partial")
	assert_eq(int(completed.get("total_player_xp", 0)), 60)
	assert_eq(int(partial.get("total_player_xp", -1)), 15)
	assert_greater(int(completed.get("total_player_xp", 0)), int(partial.get("total_player_xp", 0)))
