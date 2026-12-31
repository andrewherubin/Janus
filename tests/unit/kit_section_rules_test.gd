extends "res://tests/framework/test_case.gd"

## GDScript unit and negative tests for KitRules and SectionWorkRules.

const KitRulesScript = preload("res://game/src/rules/kit_rules.gd")
const SectionRulesScript = preload("res://game/src/rules/section_work_rules.gd")
const PATTERNS_PATH := "res://game/data/kit_patterns.json"
const WW1_PATH := "res://game/data/eras/ww1/kit_ww1.json"
const SYNTHETIC_PATH := "res://game/tests/fixtures/multi_era/synthetic_kit_test_1918.json"
const MISSIONS_PATH := "res://game/data/eras/ww1/missions_ww1.json"


func _load_json(path: String) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary or parsed is Array, "invalid JSON: %s" % path)
	return parsed


func _mutate(base: Dictionary, path: Array, value: Variant) -> Dictionary:
	var data: Dictionary = base.duplicate(true)
	var target: Variant = data
	for index in range(path.size() - 1):
		if typeof(target) == TYPE_ARRAY:
			target = (target as Array)[int(path[index])]
		else:
			target = (target as Dictionary)[str(path[index])]
	if typeof(target) == TYPE_ARRAY:
		(target as Array)[int(path[path.size() - 1])] = value
	else:
		(target as Dictionary)[str(path[path.size() - 1])] = value
	return data


func _err(dict: Variant) -> String:
	if typeof(dict) == TYPE_DICTIONARY and (dict as Dictionary).has("error"):
		return str((dict as Dictionary)["error"])
	return ""


func test_kit_validation_and_resolution_errors() -> void:
	var patterns: Dictionary = _load_json(PATTERNS_PATH) as Dictionary
	var ww1: Dictionary = _load_json(WW1_PATH) as Dictionary
	var synthetic: Dictionary = _load_json(SYNTHETIC_PATH) as Dictionary
	assert_eq(KitRulesScript.validate_patterns(patterns).size(), 0)
	assert_true(KitRulesScript.validate_patterns([]).size() > 0)
	assert_true(KitRulesScript.validate_patterns(_mutate(patterns, ["schema"], "wrong")).size() > 0)
	assert_true(KitRulesScript.validate_patterns(_mutate(patterns, ["capability_count"], 15)).size() > 0)
	assert_true(KitRulesScript.validate_patterns(_mutate(patterns, ["capabilities"], [])).size() > 0)
	assert_true(KitRulesScript.validate_patterns(_mutate(patterns, ["patterns", "line", "core_caps"], {})).size() > 0)
	assert_true(
		(
			(
				KitRulesScript
				. validate_patterns(_mutate(patterns, ["mod_families", "sight", "modifiers"], {"precision": 0}))
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_patterns(_mutate(patterns, ["crew_task_templates", "hold_lane", "default_caps"], ["bad"]))
				. size()
			)
			> 0
		)
	)
	assert_true(KitRulesScript.validate_patterns(_mutate(patterns, ["extra"], 1)).size() > 0)

	var trait_catalog: Dictionary = {
		"traits":
		{
			"steady_nerves":
			{"id": "steady_nerves", "kind": "positive", "label": "Steady", "modifiers": {"precision": 110}},
		}
	}
	assert_true(typeof(KitRulesScript.validate_trait_catalog(trait_catalog)) == TYPE_DICTIONARY)
	var builtin_trait_count := (KitRulesScript.SHARED_TRAITS as Dictionary).size()
	assert_eq(builtin_trait_count, 16)
	var recipe: Dictionary = {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0}
	assert_true(typeof(KitRulesScript.validate_recipe(recipe, patterns)) == TYPE_DICTIONARY)
	assert_false((KitRulesScript.validate_recipe(recipe, patterns) as Dictionary).has("error"))
	assert_true(
		(KitRulesScript.validate_recipe(_mutate(recipe, ["pattern_id"], "line"), patterns) as Dictionary).has(
			"pattern_id"
		)
	)
	var forbidden := recipe.duplicate(true)
	forbidden["items"] = ["smle_no1_mk3"]
	assert_true(not _err(KitRulesScript.validate_recipe(forbidden, patterns)).is_empty())
	assert_true(not _err(KitRulesScript.validate_recipe(_mutate(recipe, ["tier"], "elite"), patterns)).is_empty())
	assert_true(
		not _err(KitRulesScript.validate_recipe(_mutate(recipe, ["mods"], ["sight", "sight"]), patterns)).is_empty()
	)
	assert_true(
		not (
			_err(KitRulesScript.validate_recipe(_mutate(recipe, ["mods"], ["sight", "grip", "load"]), patterns))
			. is_empty()
		)
	)
	assert_true(not _err(KitRulesScript.validate_recipe(_mutate(recipe, ["mods"], ["bogus"]), patterns)).is_empty())
	assert_true(
		not _err(KitRulesScript.validate_recipe(_mutate(recipe, ["pattern_id"], "missing"), patterns)).is_empty()
	)
	assert_true(
		not (
			_err(
				KitRulesScript.validate_recipe(
					_mutate(recipe, ["pattern_id"], "shield_anchor"), patterns, ww1, null, "ww1", "british_commonwealth"
				)
			)
			. is_empty()
		)
	)
	assert_true(
		not (
			_err(KitRulesScript.validate_recipe(recipe, patterns, ww1, null, "other", "british_commonwealth"))
			. is_empty()
		)
	)

	assert_eq(KitRulesScript.validate_era_kit_manifest(ww1, patterns).size(), 0)
	assert_eq(KitRulesScript.validate_era_kit_manifest(synthetic, patterns).size(), 0)
	assert_true(KitRulesScript.validate_era_kit_manifest([], patterns).size() > 0)
	assert_true(KitRulesScript.validate_era_kit_manifest(_mutate(ww1, ["schema"], "wrong"), patterns).size() > 0)
	assert_true(KitRulesScript.validate_era_kit_manifest(_mutate(ww1, ["extra"], 1), patterns).size() > 0)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(_mutate(ww1, ["items", "smle_no1_mk3", "era_id"], "other"), patterns)
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(
					_mutate(ww1, ["items", "smle_no1_mk3", "sides"], ["german_empire"]), patterns
				)
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(
					_mutate(ww1, ["items", "smle_no1_mk3", "capabilities"], {"assault": 9}), patterns
				)
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(_mutate(ww1, ["items", "smle_no1_mk3", "kind"], "magic"), patterns)
				. size()
			)
			> 0
		)
	)
	assert_true(
		KitRulesScript.validate_era_kit_manifest(_mutate(ww1, ["black_powder"], "siege_only"), patterns).size() > 0
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(
					_mutate(ww1, ["items", "section_map", "capabilities"], {"recon": 2}), patterns
				)
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(
					_mutate(
						ww1,
						["pattern_bindings", "line", "kits", "british_commonwealth", "issue", "items"],
						["smle_no1_mk3", "pattern_1907_bayonet", "mills_no5", "gewehr_98"]
					),
					patterns
				)
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(_mutate(ww1, ["crew_tasks", 6, "optional"], false), patterns)
				. size()
			)
			> 0
		)
	)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(_mutate(ww1, ["crew_tasks", 0, "generic_seconds"], 5.0), patterns)
				. size()
			)
			> 0
		)
	)
	assert_true(
		KitRulesScript.validate_era_kit_manifest(_mutate(ww1, ["trait_domains"], ["assault"]), patterns).size() > 0
	)
	assert_true(KitRulesScript.validate_era_kit_manifest(_mutate(ww1, ["mod_bindings"], {}), patterns).size() > 0)
	assert_true(
		(
			(
				KitRulesScript
				. validate_era_kit_manifest(
					_mutate(ww1, ["visual_identity", "british_commonwealth", "uniform"], ""), patterns
				)
				. size()
			)
			> 0
		)
	)

	var resolved: Dictionary = KitRulesScript.resolve_kit(
		recipe, [], ww1, "ww1", "british_commonwealth", patterns, null, "merc-1"
	)
	assert_false(resolved.has("error"))
	assert_eq(str(resolved["pattern_label"]), "Line Rifleman")
	assert_eq(int(resolved["base_capabilities"]["assault"]), 5)
	var fallback: Dictionary = KitRulesScript.resolve_kit(
		{"pattern_id": "heavy", "tier": "issue", "mods": [], "wear": 0},
		[],
		synthetic,
		"test_1918_front",
		"north_compact",
		patterns,
		null,
		"fallback"
	)
	assert_eq(bool(fallback["fallback_used"]), true)
	assert_eq(str(fallback["resolved_pattern_id"]), "line")
	assert_eq(str(fallback["pattern_label"]), "Frontier Line")
	assert_true(
		not _err(KitRulesScript.resolve_kit(recipe, [], ww1, "other", "british_commonwealth", patterns)).is_empty()
	)
	assert_true(not _err(KitRulesScript.resolve_kit(recipe, [], ww1, "ww1", "other", patterns)).is_empty())
	assert_true(
		not (
			_err(
				KitRulesScript.resolve_kit(
					_mutate(recipe, ["pattern_id"], "shield_anchor"), [], ww1, "ww1", "british_commonwealth", patterns
				)
			)
			. is_empty()
		)
	)
	var cross_era := _mutate(ww1, ["items", "smle_no1_mk3", "era_id"], "other")
	assert_true(
		not _err(KitRulesScript.resolve_kit(recipe, [], cross_era, "ww1", "british_commonwealth", patterns)).is_empty()
	)
	var wrong_side := _mutate(ww1, ["items", "smle_no1_mk3", "sides"], ["german_empire"])
	assert_true(
		not _err(KitRulesScript.resolve_kit(recipe, [], wrong_side, "ww1", "british_commonwealth", patterns)).is_empty()
	)
	var no_fallback := _mutate(synthetic, ["pattern_fallbacks"], {})
	assert_true(
		not (
			_err(
				KitRulesScript.resolve_kit(
					{"pattern_id": "heavy", "tier": "issue", "mods": [], "wear": 0},
					[],
					no_fallback,
					"test_1918_front",
					"north_compact",
					patterns
				)
			)
			. is_empty()
		)
	)

	# Modifier clamp and trait grant effects.
	var stretcher: Dictionary = KitRulesScript.resolve_kit(
		{"pattern_id": "line", "tier": "issue", "mods": ["care"], "wear": 0},
		["stretcher_bearer"],
		ww1,
		"ww1",
		"british_commonwealth",
		patterns
	)
	assert_eq(bool(stretcher["revive_capable"]), true)
	assert_in_delta(float(stretcher["revive_channel_seconds"]), 3.0, 1e-9)
	assert_in_delta(float(stretcher["effective_capabilities"]["aid"]), 2.5, 1e-6)
	assert_eq(int(stretcher["modifier_factors"]["aid"]), 125)
	assert_true((stretcher["active_trait_domains"] as Array).has("aid"))
	var clamped: Dictionary = KitRulesScript.resolve_kit(
		{"pattern_id": "skirmisher", "tier": "issue", "mods": [], "wear": 0},
		["loud_footed", "game_leg"],
		ww1,
		"ww1",
		"british_commonwealth",
		patterns
	)
	assert_eq(int(clamped["modifier_factors"]["stealth"]), 75)
	assert_in_delta(float(clamped["effective_capabilities"]["stealth"]), 1.5, 1e-6)

	var applied: Variant = KitRulesScript.apply_trait_modifiers({"aid": 2}, ["stretcher_bearer"], ["care"], patterns)
	assert_eq(int((applied as Dictionary)["factor_pct"]["aid"]), 125)
	assert_true(not _err(KitRulesScript.apply_trait_modifiers({"aid": 2}, ["missing_trait"], [], patterns)).is_empty())
	assert_true(not _err(KitRulesScript.apply_trait_modifiers({"aid": "bad"}, [], [], patterns)).is_empty())
	assert_true(not _err(KitRulesScript.apply_trait_modifiers({"aid": 2}, [], ["bogus"], patterns)).is_empty())
	assert_eq(int(KitRulesScript.combine_modifier_percent([70])), 75)
	assert_eq(int(KitRulesScript.combine_modifier_percent([130])), 125)
	assert_true(not _err(KitRulesScript.combine_modifier_percent([0])).is_empty())
	assert_in_delta(float(KitRulesScript.effective_rating(3, 110)), 3.3, 1e-9)
	assert_true(not _err(KitRulesScript.effective_rating("3", 100)).is_empty())
	assert_eq(bool(KitRulesScript.threshold_met(2, 100, 2)), true)
	assert_eq(bool(KitRulesScript.threshold_met(2, 99, 2)), false)
	assert_true(not _err(KitRulesScript.threshold_met(2, 100.5, 2)).is_empty())
	assert_true(
		(
			(KitRulesScript.derive_active_trait_domains(["strong_back"], {"supply": 2.0, "armor": 0.0}) as Array)
			== ["supply"]
		)
	)
	assert_true(not _err(KitRulesScript.derive_active_trait_domains([], {}, "bad")).is_empty())
	var labels: Array = KitRulesScript.derive_soft_labels(
		resolved["effective_capabilities"], ww1, patterns, "line", "line", true
	)
	assert_true(labels.has("Stretcher-Bearer"))

	var board: Dictionary = KitRulesScript.coverage_board([resolved], ww1, patterns)
	assert_eq((board["rows"] as Array).size(), 8)
	assert_true((board["warnings"] as Array).size() > 0)
	assert_false(bool(((board["rows"] as Array)[0] as Dictionary)["generic_fallback"]))
	assert_true(bool(((board["rows"] as Array)[5] as Dictionary)["generic_fallback"]))
	var delta: Dictionary = KitRulesScript.tier_power_delta(
		resolved["base_capabilities"], resolved["base_capabilities"], 0.2, 1
	)
	assert_eq(bool(delta["within_bounds"]), true)
	var blown: Dictionary = (resolved["base_capabilities"] as Dictionary).duplicate(true)
	blown["assault"] = int(blown["assault"]) + 2
	assert_eq(
		bool(KitRulesScript.tier_power_delta(resolved["base_capabilities"], blown, 0.2, 1)["within_bounds"]), false
	)
	var is_none: Variant = KitRulesScript.validate_black_powder_policy(_mutate(ww1, ["black_powder"], "none"))
	assert_true(typeof(is_none) == TYPE_ARRAY and not (is_none as Array).is_empty())

	if FileAccess.file_exists("res://game/data/company_traits.json"):
		var company_traits: Dictionary = _load_json("res://game/data/company_traits.json") as Dictionary
		var domains: Variant = KitRulesScript.validate_trait_catalog(company_traits)
		assert_true(typeof(domains) == TYPE_DICTIONARY and not (domains as Dictionary).has("error"))
		assert_eq(KitRulesScript.validate_era_kit_manifest(ww1, patterns, company_traits).size(), 0)
		assert_eq(KitRulesScript.validate_era_kit_manifest(synthetic, patterns, company_traits).size(), 0)


func test_section_work_rules_errors_and_edges() -> void:
	var table: Dictionary = SectionRulesScript.SCALING_BRACKETS
	for count in range(1, 8):
		var resolved: Variant = SectionRulesScript.resolve_scaling(table, count)
		assert_eq(typeof(resolved), TYPE_DICTIONARY)
		assert_eq(int((resolved as Dictionary)["player_count"]), count)
		assert_eq(int((resolved as Dictionary)["active_lanes"]) >= 1, true)
	assert_true(not _err(SectionRulesScript.resolve_scaling(table, 0)).is_empty())
	assert_true(not _err(SectionRulesScript.resolve_scaling(table, 8)).is_empty())
	assert_true(not _err(SectionRulesScript.resolve_scaling(table, "3")).is_empty())
	var bad_table: Dictionary = table.duplicate(true)
	bad_table["1"] = {"wave_mult": 0.4}
	assert_true(not _err(SectionRulesScript.resolve_scaling(bad_table, 1)).is_empty())
	var broken_monotonic: Dictionary = table.duplicate(true)
	broken_monotonic["2"]["defender_mult"] = 0.1
	assert_true(not _err(SectionRulesScript.resolve_scaling(broken_monotonic, 2)).is_empty())
	assert_true(not _err(SectionRulesScript.resolve_scaling([], 1)).is_empty())

	var roles: Variant = SectionRulesScript.derive_roles({"assault": 2.0, "aid": 1.9, "breach": 4.0})
	assert_true((roles as Array) == ["assault", "breach"])
	assert_true(not _err(SectionRulesScript.derive_roles({"assault": "high"})).is_empty())
	var coverage: Variant = (
		SectionRulesScript
		. section_coverage(
			[
				{"merc_uuid": "P1", "capabilities": {"assault": 3.0}},
				{"merc_uuid": "P2", "capabilities": {"assault": 4.0, "aid": 2.0}},
			]
		)
	)
	assert_eq(bool((coverage as Dictionary)["advisory"]), true)
	assert_eq(bool((coverage as Dictionary)["blocking"]), false)
	assert_eq(int(((coverage as Dictionary)["role_counts"] as Dictionary)["assault"]), 2)
	assert_true(not _err(SectionRulesScript.section_coverage(["bad"])).is_empty())

	var missions: Dictionary = (_load_json(MISSIONS_PATH) as Dictionary)["missions"] as Dictionary
	var task: Dictionary = ((missions["ww1_over_the_top"] as Dictionary)["crew_tasks"] as Array)[0] as Dictionary
	var work: Variant = SectionRulesScript.resolve_work({"overwatch": 3.0}, task)
	assert_eq(bool((work as Dictionary)["specialist"]), true)
	assert_in_delta(float(SectionRulesScript.work_seconds({"overwatch": 0.0}, task)), 14.0, 1e-9)
	assert_true(not _err(SectionRulesScript.resolve_work({}, _mutate(task, ["id"], "missing"))).is_empty())
	assert_true(not _err(SectionRulesScript.resolve_work({}, _mutate(task, ["fast_seconds"], 0.0))).is_empty())
	assert_true(not _err(SectionRulesScript.resolve_work({}, _mutate(task, ["generic_source"], "magic"))).is_empty())

	assert_in_delta(float(SectionRulesScript.pin_strength([{"overwatch": 3.0}, {"recon": 3.0}])), 4.0, 1e-9)
	assert_eq(bool(SectionRulesScript.is_pinned([{"overwatch": 4.0}])), true)
	assert_eq(bool(SectionRulesScript.is_pinned([{"overwatch": 3.0}])), false)
	assert_in_delta(float(SectionRulesScript.lane_power({"overwatch": 3.0, "assault": 2.0})), 4.0, 1e-9)
	assert_true(not _err(SectionRulesScript.lane_power({"overwatch": "high"})).is_empty())
	var lanes: Variant = (
		SectionRulesScript
		. lane_coverage(
			[
				{"id": "P1", "capabilities": {"overwatch": 3.0}},
				{"id": "P2", "capabilities": {"overwatch": 3.0}},
			],
			[3.0, 3.0],
			1.0
		)
	)
	assert_eq(bool((lanes as Dictionary)["covered"]), true)
	assert_true(((lanes as Dictionary)["lanes"] as Array) == [["P1"], ["P2"]])
	assert_true(not _err(SectionRulesScript.lane_coverage([], [])).is_empty())
	assert_true(not _err(SectionRulesScript.lane_coverage([], [1.0], 0.0)).is_empty())
	assert_in_delta(float(SectionRulesScript.breach_pressure(2.0, 1.5)), 3.0, 1e-9)
	assert_true(not _err(SectionRulesScript.breach_pressure(1.0, -1.0)).is_empty())
	assert_in_delta(float(SectionRulesScript.breach_accumulate(1.25, 2.0, 0.5)), 2.25, 1e-9)
	assert_eq(bool(SectionRulesScript.lane_is_breached(0.0)), false)
	assert_eq(bool(SectionRulesScript.lane_is_breached(0.5)), true)

	var medic: Dictionary = {"effective_capabilities": {"aid": 4.0}, "trait_ids": []}
	var stretcher: Dictionary = {"effective_capabilities": {"aid": 2.2}, "trait_ids": ["stretcher_bearer"]}
	var plain: Dictionary = {"effective_capabilities": {"aid": 1.0}, "trait_ids": []}
	assert_eq(bool(SectionRulesScript.revive_capability(medic)), true)
	assert_eq(bool(SectionRulesScript.revive_capability(plain)), false)
	assert_in_delta(float(SectionRulesScript.revive_channel_s(stretcher)), 3.0, 1e-9)
	assert_in_delta(float(SectionRulesScript.revive_channel_s(medic)), 4.0, 1e-9)
	var profile: Variant = SectionRulesScript.revive_profile(medic)
	assert_eq(int((profile as Dictionary)["hp_cost"]), 25)
	assert_eq(int((profile as Dictionary)["heal"]), 50)
	assert_in_delta(float((profile as Dictionary)["bleedout_seconds"]), 30.0, 1e-9)
	var target: Dictionary = {"id": "P2", "alive": true, "downed": true}
	var ok: Variant = SectionRulesScript.revive_validation(
		{"id": "P1", "alive": true, "downed": false, "resolved": medic}, target
	)
	assert_eq(bool((ok as Dictionary)["ok"]), true)
	var reasons := [
		[{"id": "P2", "resolved": medic}, target, "self_revive_forbidden"],
		[{"id": "P1", "alive": false, "resolved": medic}, target, "reviver_dead"],
		[{"id": "P1", "downed": true, "resolved": medic}, target, "reviver_down"],
		[{"id": "P1", "resolved": medic}, {"id": "P2", "alive": false, "downed": true}, "target_dead"],
		[{"id": "P1", "resolved": medic}, {"id": "P2", "downed": false}, "target_not_downed"],
		[{"id": "P1", "resolved": plain}, target, "no_aid_capability"],
	]
	for entry in reasons:
		var result: Variant = SectionRulesScript.revive_validation(entry[0], entry[1])
		assert_eq(str((result as Dictionary)["reason"]), str(entry[2]))
	var out_of_range: Variant = SectionRulesScript.revive_validation({"id": "P1", "resolved": medic}, target, false)
	assert_eq(bool((out_of_range as Dictionary)["ok"]), false)
	assert_eq(str((out_of_range as Dictionary)["reason"]), "out_of_range")
	var effect: Variant = SectionRulesScript.apply_revive_effect(30.0, 80.0, 100.0)
	assert_in_delta(float((effect as Dictionary)["reviver_hp"]), 5.0, 1e-9)
	assert_in_delta(float((effect as Dictionary)["target_hp"]), 100.0, 1e-9)
	assert_in_delta(float(SectionRulesScript.bleedout_remaining(10.0, 25.5)), 14.5, 1e-6)
	assert_eq(bool(SectionRulesScript.bleedout_expired(10.0, 40.0)), true)

	var gate: Variant = SectionRulesScript.relief_gate([{"id": "P1", "in_zone": true}, {"id": "P2", "in_zone": false}])
	assert_eq(bool((gate as Dictionary)["can_relieve"]), false)
	assert_true(((gate as Dictionary)["waiting_ids"] as Array) == ["P2"])
	var downed_scene: Array = [
		{"id": "P1", "alive": true, "connected": true, "in_zone": true},
		{"id": "P2", "alive": true, "connected": true, "downed": true, "in_zone": false},
	]
	var abandon: Variant = SectionRulesScript.can_abandon_down(downed_scene, true, 2.5)
	assert_eq(bool((abandon as Dictionary)["can_abandon"]), false)
	assert_in_delta(float((abandon as Dictionary)["remaining_seconds"]), 0.5, 1e-9)
	abandon = SectionRulesScript.can_abandon_down(downed_scene, true, 3.0)
	assert_eq(bool((abandon as Dictionary)["can_abandon"]), true)
	var no_hold: Variant = SectionRulesScript.can_abandon_down(downed_scene, false, 3.0)
	assert_true((no_hold as Dictionary)["blockers"] == ["hold_not_active"])
	var outcome: Variant = SectionRulesScript.relief_outcome(downed_scene, true, 3.0)
	assert_eq(str((outcome as Dictionary)["status"]), "abandon_withdraw")
	assert_true(((outcome as Dictionary)["left_behind_ids"] as Array) == ["P2"])
	var waiting_outcome: Variant = SectionRulesScript.relief_outcome(downed_scene, true, 1.0)
	assert_eq(str((waiting_outcome as Dictionary)["status"]), "waiting")

	var credits: Variant = (
		SectionRulesScript
		. credits_aggregate(
			[
				{"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e1", "units": 1},
				{"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e1", "units": 2},
				{"peer_id": "P1", "task_id": "hold_lane", "instance_id": "e2", "units": 5},
			],
			["P1", "P2"]
		)
	)
	assert_eq(int(((credits as Dictionary)["P1"] as Dictionary)["hold_lane"]), 4)
	assert_true(((credits as Dictionary)["P2"] as Dictionary).is_empty())
	assert_true(
		not (
			_err(SectionRulesScript.credits_aggregate([{"peer_id": "P1", "task_id": "unknown", "instance_id": "x"}]))
			. is_empty()
		)
	)
	assert_true(
		not (
			_err(
				SectionRulesScript.credits_aggregate(
					[{"peer_id": "P1", "task_id": "resupply", "instance_id": "x", "units": -1}]
				)
			)
			. is_empty()
		)
	)
	var citations: Array = (
		SectionRulesScript
		. citations_for(
			{
				"outcome": "extracted",
				"player_count": 2,
				"all_living_extracted": true,
				"left_behind_ids": [],
				"wire_cuts": 2,
				"waves_total": 1,
				"waves_repelled": 1,
				"lane_breaches": 0,
				"registered_call": true,
				"revives": 1,
			}
		)
	)
	assert_eq(citations.size(), 5)
	assert_true(SectionRulesScript.citations_for({"outcome": "failed"}) == [])

	var ww1: Dictionary = _load_json(WW1_PATH) as Dictionary
	var assembly: Dictionary = ((missions["ww1_over_the_top"] as Dictionary)["field_stores"] as Array)[0] as Dictionary
	var use: Variant = SectionRulesScript.field_store_use(assembly, "wire_cutters", "british_commonwealth", ww1)
	assert_eq(bool((use as Dictionary)["ok"]), true)
	assert_in_delta(float((use as Dictionary)["use_seconds"]), 9.0, 1e-9)
	assert_eq(
		str(
			(SectionRulesScript.field_store_use(assembly, "bandolier", "british_commonwealth", ww1) as Dictionary)["reason"]
		),
		"not_in_store"
	)
	assert_eq(
		str(
			(SectionRulesScript.field_store_use(assembly, "missing", "british_commonwealth", ww1) as Dictionary)["reason"]
		),
		"unknown_item"
	)
	assert_eq(
		str(
			(SectionRulesScript.field_store_use(assembly, "wire_cutters", "missing_side", ww1) as Dictionary)["reason"]
		),
		"unknown_side"
	)
	assert_eq(
		str(
			(SectionRulesScript.field_store_use(assembly, "smle_no1_mk3", "german_empire", ww1) as Dictionary)["reason"]
		),
		"wrong_side"
	)

	var EraRegistryScript = load("res://game/src/rules/era_registry.gd")
	var registry: EraRegistry = EraRegistryScript.from_path("res://game/data/era_profiles.json")
	assert_true(registry.is_valid())
	assert_eq(registry.kit_manifest_path(), "res://game/data/eras/ww1/kit_ww1.json")
	assert_eq(registry.kit_patterns_path(), "res://game/data/kit_patterns.json")
	var plan: Dictionary = registry.build_loading_plan({"id": "ww1_over_the_top", "era": "ww1", "kind": "assault"})
	assert_eq(str(plan.get("kit_manifest", "")), "res://game/data/eras/ww1/kit_ww1.json")
	assert_eq(str(plan.get("kit_patterns", "")), "res://game/data/kit_patterns.json")
	var synthetic_registry: EraRegistry = EraRegistryScript.from_path(
		"res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"
	)
	assert_true(synthetic_registry.is_valid())
	assert_eq(
		synthetic_registry.kit_manifest_path(), "res://game/tests/fixtures/multi_era/synthetic_kit_test_1918.json"
	)
	assert_eq(synthetic_registry.kit_patterns_path(), "res://game/data/kit_patterns.json")
