extends "res://tests/framework/test_case.gd"

## Shared Python/GDScript parity replay for kit resolution/coverage and
## Section Work rules using the committed golden fixtures.

const KitRulesScript = preload("res://game/src/rules/kit_rules.gd")
const SectionRulesScript = preload("res://game/src/rules/section_work_rules.gd")
const KIT_FIXTURE := "res://game/tests/parity/era_kit_cases.json"
const SECTION_FIXTURE := "res://game/tests/parity/section_work_cases.json"
const TOL := 1e-4


func _load_json(path: String) -> Variant:
	assert_true(FileAccess.file_exists(path), "missing file: %s" % path)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary or parsed is Array, "invalid JSON: %s" % path)
	return parsed


func _diff(actual: Variant, expected: Variant, path: String, errors: Array, tol: float = TOL) -> void:
	if expected == null:
		if actual != null:
			errors.append("%s: expected null got %s" % [path, str(actual)])
		return
	var expected_type: int = typeof(expected)
	if expected_type == TYPE_BOOL:
		if typeof(actual) != TYPE_BOOL or bool(actual) != bool(expected):
			errors.append("%s: expected bool %s got %s" % [path, str(expected), str(actual)])
		return
	if expected_type == TYPE_STRING:
		if typeof(actual) != TYPE_STRING or str(actual) != str(expected):
			errors.append("%s: expected '%s' got '%s'" % [path, str(expected), str(actual)])
		return
	if expected_type == TYPE_FLOAT or expected_type == TYPE_INT:
		var actual_type: int = typeof(actual)
		if actual_type != TYPE_FLOAT and actual_type != TYPE_INT:
			errors.append("%s: expected number %s got %s" % [path, str(expected), str(actual)])
			return
		if absf(float(actual) - float(expected)) > tol:
			errors.append("%s: expected %s got %s" % [path, str(expected), str(actual)])
		return
	if expected_type == TYPE_ARRAY:
		if typeof(actual) != TYPE_ARRAY:
			errors.append("%s: expected array got %s" % [path, str(actual)])
			return
		var actual_arr: Array = actual as Array
		var expected_arr: Array = expected as Array
		if actual_arr.size() != expected_arr.size():
			errors.append("%s: array size expected %d got %d" % [path, expected_arr.size(), actual_arr.size()])
			return
		for index in range(expected_arr.size()):
			_diff(actual_arr[index], expected_arr[index], "%s[%d]" % [path, index], errors, tol)
		return
	if expected_type == TYPE_DICTIONARY:
		if typeof(actual) != TYPE_DICTIONARY:
			errors.append("%s: expected dictionary got %s" % [path, str(actual)])
			return
		var actual_dict: Dictionary = actual as Dictionary
		var expected_dict: Dictionary = expected as Dictionary
		for key in expected_dict.keys():
			if not actual_dict.has(key):
				errors.append("%s: missing key %s" % [path, str(key)])
				continue
			_diff(actual_dict[key], expected_dict[key], "%s.%s" % [path, str(key)], errors, tol)
		for key in actual_dict.keys():
			if not expected_dict.has(key):
				errors.append("%s: unexpected key %s" % [path, str(key)])
		return
	errors.append("%s: unsupported expected type %d" % [path, expected_type])


func _assert_same(actual: Variant, expected: Variant, label: String) -> void:
	var errors: Array = []
	_diff(actual, expected, label, errors)
	if not errors.is_empty():
		fail("%s: %s" % [label, " | ".join(errors.slice(0, 6))])
	else:
		assert_true(true, label)


func test_kit_fixture_replays_gdscript_reference() -> void:
	var fixture: Dictionary = _load_json(KIT_FIXTURE) as Dictionary
	assert_eq(str(fixture["schema"]), "janus-era-kit-parity-v1")
	var patterns: Dictionary = _load_json(str(fixture["patterns_path"])) as Dictionary
	assert_true(KitRulesScript.validate_patterns(patterns).is_empty(), "patterns should validate")
	var manifests: Dictionary = {}
	var manifest_paths: Dictionary = fixture["manifests"] as Dictionary
	for key in manifest_paths.keys():
		manifests[str(key)] = _load_json(str(manifest_paths[key])) as Dictionary

	var constants: Dictionary = fixture["constants"] as Dictionary
	assert_eq(int(constants["capability_count"]), 14)
	assert_eq(int(constants["mod_family_count"]), 6)
	assert_eq(int(constants["pattern_count"]), 10)
	assert_eq(int(constants["crew_task_template_count"]), 9)
	assert_eq(int(constants["modifier_factor_min"]), 75)
	assert_eq(int(constants["modifier_factor_max"]), 125)
	assert_in_delta(float(constants["balance_max_total_gain"]), 0.2, 1e-9)
	assert_eq(int(constants["max_mods"]), 2)
	assert_eq(int(constants["max_traits"]), 3)

	for case in (fixture["modifier_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			KitRulesScript.combine_modifier_percent(entry["factors"]),
			entry["expected"],
			"modifier:%s" % str(entry["name"])
		)
	for case in (fixture["effective_rating_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			KitRulesScript.effective_rating(entry["base"], entry["factor_pct"]),
			entry["expected"],
			"effective:%s/%s" % [str(entry["base"]), str(entry["factor_pct"])]
		)
	for case in (fixture["threshold_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			KitRulesScript.threshold_met(entry["base"], entry["factor_pct"], entry["threshold"]),
			entry["expected"],
			"threshold:%s/%s/%s" % [str(entry["base"]), str(entry["factor_pct"]), str(entry["threshold"])]
		)
	for case in (fixture["trait_modifier_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		var actual: Variant = KitRulesScript.apply_trait_modifiers(
			entry["base_capabilities"],
			entry["trait_ids"],
			entry["mod_ids"],
			patterns
		)
		_assert_same(actual, entry["expected"], "traits:%s" % str(entry["name"]))
	for case in (fixture["resolve_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		var manifest: Dictionary = manifests[str(entry["manifest"])] as Dictionary
		var actual: Variant = KitRulesScript.resolve_kit(
			entry["recipe"],
			entry["trait_ids"],
			manifest,
			str(entry["era_id"]),
			str(entry["side"]),
			patterns,
			null,
			str(entry["merc_uuid"])
		)
		_assert_same(actual, entry["expected"], "resolve:%s" % str(entry["name"]))
	for case in (fixture["coverage_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		var manifest: Dictionary = manifests[str(entry["manifest"])] as Dictionary
		var players: Array = []
		for raw_spec in (entry["players"] as Array):
			var spec: Dictionary = raw_spec as Dictionary
			var resolved: Variant = KitRulesScript.resolve_kit(
				spec["recipe"],
				spec["trait_ids"],
				manifest,
				str(manifest["era_id"]),
				str(spec["side"]),
				patterns,
				null,
				str(spec["merc_uuid"])
			)
			assert_true(typeof(resolved) == TYPE_DICTIONARY and not (resolved as Dictionary).has("error"), "resolve for coverage failed")
			players.append(resolved)
		var actual: Variant = KitRulesScript.coverage_board(players, manifest, patterns)
		_assert_same(actual, entry["expected"], "coverage:%s" % str(entry["name"]))
	for case in (fixture["tier_delta_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		var actual: Variant = KitRulesScript.tier_power_delta(
			entry["issue"],
			entry["tier"],
			float(entry["max_total_gain"]),
			int(entry["max_domain_gain"])
		)
		_assert_same(actual, entry["expected"], "delta:%s" % str(entry["name"]))


func _tasks_by_id(manifest: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_task in (manifest["crew_tasks"] as Array):
		var task: Dictionary = raw_task as Dictionary
		out[str(task["id"])] = task
	return out


func test_section_fixture_replays_gdscript_reference() -> void:
	var fixture: Dictionary = _load_json(SECTION_FIXTURE) as Dictionary
	assert_eq(str(fixture["schema"]), "janus-section-work-parity-v1")
	var constants: Dictionary = fixture["constants"] as Dictionary
	assert_in_delta(float(constants["bleedout_seconds"]), 30.0, 1e-9)
	assert_in_delta(float(constants["revive_channel_standard_s"]), 4.0, 1e-9)
	assert_in_delta(float(constants["revive_channel_trait_s"]), 3.0, 1e-9)
	assert_in_delta(float(constants["abandon_down_hold_s"]), 3.0, 1e-9)
	assert_in_delta(float(constants["pin_threshold"]), 4.0, 1e-9)
	var table: Dictionary = fixture["scaling_table"] as Dictionary
	_assert_same(SectionRulesScript.SCALING_BRACKETS, table, "section.constants_table")
	var manifest_paths: Dictionary = fixture["manifests"] as Dictionary
	var ww1: Dictionary = _load_json(str(manifest_paths["ww1"])) as Dictionary
	var tasks := _tasks_by_id(ww1)
	var missions_doc: Dictionary = _load_json(str(fixture["missions_path"])) as Dictionary
	var missions: Dictionary = missions_doc["missions"] as Dictionary
	for mission_id in ["ww1_over_the_top", "ww1_stand_to"]:
		_assert_same((missions[mission_id] as Dictionary)["player_scaling"], table, "mission_scaling.%s" % mission_id)
	for case in (fixture["scaling_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.resolve_scaling(table, entry["player_count"]),
			entry["expected"],
			"scaling:%s" % str(entry["player_count"])
		)
	for case in (fixture["derive_roles_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.derive_roles(entry["capabilities"]),
			entry["expected"],
			"roles:%s" % str(entry["name"])
		)
	for case in (fixture["section_coverage_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.section_coverage(entry["players"]),
			entry["expected"],
			"coverage:%s" % str(entry["name"])
		)
	for case in (fixture["work_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		var task: Dictionary = tasks[str(entry["task_id"])] as Dictionary
		_assert_same(
			SectionRulesScript.resolve_work(entry["caps"], task),
			entry["expected_resolve"],
			"work:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.work_seconds(entry["caps"], task),
			entry["expected_seconds"],
			"seconds:%s" % str(entry["name"])
		)
	for case in (fixture["pin_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.pin_strength(entry["crew_caps"]),
			entry["expected_strength"],
			"pin:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.is_pinned(entry["crew_caps"]),
			entry["expected_pinned"],
			"pinned:%s" % str(entry["name"])
		)
	for case in (fixture["lane_power_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.lane_power(entry["capabilities"]),
			entry["expected"],
			"lane_power:%s" % str(entry["name"])
		)
	for case in (fixture["lane_coverage_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.lane_coverage(entry["defenders"], entry["lane_threats"], entry["lane_power_mult"]),
			entry["expected"],
			"lane_coverage:%s" % str(entry["name"])
		)
	for case in (fixture["breach_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.breach_pressure(entry["deficit"], entry["dt"]),
			entry["expected_pressure"],
			"breach_pressure:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.breach_accumulate(1.25, entry["deficit"], entry["dt"]),
			entry["expected_accumulate"],
			"breach_acc:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.lane_is_breached(entry["deficit"]),
			entry["expected_breached"],
			"breached:%s" % str(entry["name"])
		)
	for case in (fixture["revive_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		var resolved: Dictionary = entry["resolved"] as Dictionary
		_assert_same(
			SectionRulesScript.revive_capability(resolved),
			entry["expected_capability"],
			"revive_cap:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.revive_channel_s(resolved),
			entry["expected_channel"],
			"revive_channel:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.revive_profile(resolved),
			entry["expected_profile"],
			"revive_profile:%s" % str(entry["name"])
		)
	for case in (fixture["revive_validation_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.revive_validation(entry["reviver"], entry["target"], bool(entry["in_range"])),
			entry["expected"],
			"revive_validation:%s" % str(entry["name"])
		)
	for case in (fixture["revive_effect_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.apply_revive_effect(entry["reviver_hp"], entry["target_hp"], entry["target_max_hp"]),
			entry["expected"],
			"revive_effect"
		)
	for case in (fixture["bleedout_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.bleedout_remaining(entry["downed_at"], entry["now"]),
			entry["expected_remaining"],
			"bleedout:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.bleedout_expired(entry["downed_at"], entry["now"]),
			entry["expected_expired"],
			"bleedout_expired:%s" % str(entry["name"])
		)
	for case in (fixture["relief_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.relief_gate(entry["players"]),
			entry["expected_gate"],
			"relief_gate:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.can_abandon_down(entry["players"], bool(entry["hold_active"]), entry["hold_elapsed_seconds"]),
			entry["expected_abandon"],
			"abandon:%s" % str(entry["name"])
		)
		_assert_same(
			SectionRulesScript.relief_outcome(entry["players"], bool(entry["hold_active"]), entry["hold_elapsed_seconds"]),
			entry["expected_outcome"],
			"outcome:%s" % str(entry["name"])
		)
	for case in (fixture["credit_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.credits_aggregate(entry["events"], entry["peers"]),
			entry["expected"],
			"credits:%s" % str(entry["name"])
		)
	for case in (fixture["citation_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.citations_for(entry["team_events"], entry["credits"]),
			entry["expected"],
			"citations:%s" % str(entry["name"])
		)
	for case in (fixture["field_store_cases"] as Array):
		var entry: Dictionary = case as Dictionary
		_assert_same(
			SectionRulesScript.field_store_use(entry["store"], str(entry["item_id"]), str(entry["player_side"]), ww1),
			entry["expected"],
			"field_store:%s" % str(entry["name"])
		)
