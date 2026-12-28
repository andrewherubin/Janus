extends "res://tests/framework/test_case.gd"

## Mission flow seam tests: era-profile driven runtime/loading routing,
## normalized result mapping (victory/failure/permadeath/bonus/side/mission),
## generic mission_flow host configuration/pause, and a synthetic second-era
## test fixture proving the seams need no era-specific code changes.

const GameStateScript = preload("res://game/src/app/game_state.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const MissionFlowScript = preload("res://game/src/ui/mission_flow.gd")
const SYNTH_FIXTURE := "res://tests/fixtures/synthetic_era_catalog.json"

var _temp_bases: Array[String] = []


func after_each() -> void:
	EraProfile.clear_catalog_override_for_tests()
	MissionRuntimeRegistry.clear_catalog_override_for_tests()
	for base_v in _temp_bases:
		var base := str(base_v)
		for suffix_v in ["", ".tmp", ".bak.1"]:
			var suffix := str(suffix_v)
			var save_path: String = base + "_save.json" + suffix
			if FileAccess.file_exists(save_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
			var journal_path: String = base + "_journal.json" + suffix
			if FileAccess.file_exists(journal_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(journal_path))
	_temp_bases.clear()


func _new_state(tag: String):
	var base := "user://test_mission_flow_%s" % tag
	_temp_bases.append(base)
	var state = GameStateScript.new()
	state.save_service = SaveServiceScript.new(base + "_save.json", base + "_journal.json")
	state.load_profile_state()
	state.ensure_starter_roster()
	state.save()
	return state


func _mission_def(mission_id: String, side: String = "") -> Dictionary:
	return ContentService.new().get_mission_for_contract(mission_id, mission_id, "ww1", side)


func _fixture() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SYNTH_FIXTURE))
	return parsed as Dictionary if parsed is Dictionary else {}


func test_era_profile_drives_ww1_runtime_loading_plan_and_config() -> void:
	EraProfile.clear_catalog_override_for_tests()
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "german")
	var config := MissionFlowRules.resolve_contract_config(contract)
	assert_eq(str(config["era"]), "ww1")
	assert_eq(str(config["mission_id"]), "ww1_over_the_top")
	assert_eq(str(config["player_side"]), "german_empire")
	assert_eq(str(config["runtime_kind"]), "trench_mission")
	assert_eq(str(config["runtime_scene"]), "res://game/src/ui/trench_mission.tscn")
	assert_eq(str(config["flow_scene"]), "res://game/src/ui/mission_flow.tscn")
	var again := MissionFlowRules.resolve_contract_config(contract)
	assert_eq(int(config["seed"]), int(again["seed"]), "seed must be deterministic for a contract")
	assert_greater(int(config["seed"]), 0)
	var other_contract := ContractData.new("stand_contract", "ww1", false, 1.0, "ww1_stand_to", "british")
	var other := MissionFlowRules.resolve_contract_config(other_contract)
	assert_eq(str(other["player_side"]), "british_commonwealth")
	assert_eq(str(other["mission_id"]), "ww1_stand_to")
	assert_ne(int(config["seed"]), int(other["seed"]))
	assert_eq(EraProfile.default_side("ww1"), "british_commonwealth")
	assert_eq(EraProfile.player_sides("ww1"), ["british_commonwealth", "german_empire"] as Array[String])
	assert_eq(EraProfile.normalize_side("ww1", "british"), "british_commonwealth")
	assert_eq(EraProfile.normalize_side("ww1", "german"), "german_empire")
	var options := MissionFlowRules.runtime_options_for_contract(contract)
	assert_eq(str(options["mission_id"]), "ww1_over_the_top")
	assert_eq(str(options["player_side"]), "german_empire")
	assert_eq(str(options["era"]), "ww1")
	assert_true(bool(options["flow_mode"]))
	assert_true(bool(options["briefing"]))
	assert_eq(int(options["seed"]), int(config["seed"]))

	var paths := LoadingRules.resource_plan_for_contract(contract)
	assert_has(paths, "res://game/src/ui/mission_flow.tscn")
	assert_has(paths, "res://game/src/ui/trench_mission.tscn")
	assert_has(paths, "res://game/shaders/ww1/terrain_ww1.gdshader")
	assert_has(paths, "res://game/assets/ww1/audio/ww1_audio_manifest.json")
	assert_has(paths, "res://game/assets/ww1/pocket/pocket.meta.json")
	assert_has(paths, "res://game/assets/ww1/terrain/manifest.json")
	assert_has(paths, "res://game/assets/ww1/animations/ww1_animation_library.res")
	assert_has(paths, "res://game/assets/ww1/characters/british/british_rifleman_lod0.glb")
	assert_has(paths, "res://game/assets/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb")
	for path in paths:
		assert_true(FileAccess.file_exists(path), "loading plan path should exist: %s" % path)
	assert_eq(LoadingRules.mission_scene_for(contract), "res://game/src/ui/mission_flow.tscn")
	assert_eq(
		LoadingRules.mission_scene_for(contract, {}, true),
		"res://game/src/ui/mission.tscn"
	)


func test_result_mapping_victory_objectives_rewards_bonus_and_persistence() -> void:
	var state = _new_state("victory")
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "german_empire")
	state.start_mission(contract)
	var merc_uuid := str(state.roster[0].merc_uuid)
	var mission_def := _mission_def("ww1_over_the_top", "german_empire")
	assert_true(mission_def.has("runtime_kind"))
	assert_eq(str(mission_def.get("runtime_kind", "")), "trench_mission")
	var required_count := 0
	for obj in state.objectives:
		if not obj.optional:
			required_count += 1
	var result := {
		"mission_id": "ww1_over_the_top",
		"side": "german_empire",
		"kind": "assault",
		"outcome": "victory",
		"victory": true,
		"reason": "relief_handover",
		"elapsed_s": 412.5,
		"kills": 17,
		"objective_count": 5,
		"waves_repelled": 3,
		"waves_spawned": 3,
	}
	var plan := MissionFlowRules.apply_result(state, result, mission_def)
	assert_true(bool(plan["victory"]))
	assert_eq(str(plan["outcome"]), "victory")
	assert_eq(str(plan["result"]), "completed")
	assert_eq(str(plan["cause"]), "relief_handover")
	assert_eq(str(plan["mission_id"]), "ww1_over_the_top")
	assert_eq(str(plan["player_side"]), "german_empire")
	assert_eq(str(plan["era"]), "ww1")
	assert_in_delta(float(plan["bonus_xp_percent"]), 0.0, 0.0001)
	assert_eq((plan["completed_objectives"] as Array).size(), required_count)
	assert_false(bool(plan["permadeath"]))
	assert_true(bool(plan["saved"]))
	assert_eq(int((plan["stats"] as Dictionary).get("kills", 0)), 17)
	assert_eq(state.last_result, "completed")
	assert_eq(state.last_result_cause, "relief_handover")
	for obj in state.objectives:
		if obj.optional:
			assert_false(obj.is_completed(), "optional objective without runtime tracking stays incomplete")
		else:
			assert_true(obj.is_completed(), "required objective should be completed: %s" % obj.id)
	assert_eq(int(state.roster[0].xp), 120)
	assert_eq(int(state.player_xp), 60)
	var summary: Dictionary = state.last_reward_summary
	assert_true(bool(summary.get("rewarded", false)))
	assert_in_delta(float(summary.get("bonus_xp_percent", -1.0)), 0.0, 0.0001)
	var entries: Array = state.save_service.load_journal_entries()
	var last: Dictionary = entries[entries.size() - 1]
	var last_data: Dictionary = last.get("data", {})
	assert_eq(str(last.get("event", "")), "extract")
	assert_eq(str(last_data.get("cause", "")), "relief_handover")
	assert_eq(str(last_data.get("mission_id", "")), "ww1_over_the_top")
	assert_eq(str(last_data.get("player_side", "")), "german_empire")
	assert_eq(str(last_data.get("era", "")), "ww1")
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(
		"user://test_mission_flow_victory_save.json", "user://test_mission_flow_victory_journal.json"
	)
	reloaded.load_profile_state()
	assert_eq(reloaded.last_result, "completed")
	assert_eq(reloaded.last_result_cause, "relief_handover")
	assert_eq(int(reloaded.player_xp), 60)
	assert_eq(str(reloaded.roster[0].merc_uuid), merc_uuid)
	reloaded.free()
	state.free()

	# Configured victory bonus applies only on victory with all waves repelled.
	var bonus_state = _new_state("bonus")
	bonus_state.start_mission(contract)
	var bonus_def := mission_def.duplicate(true)
	bonus_def["defense_bonus_percent"] = 0.25
	var bonus_plan := MissionFlowRules.apply_result(bonus_state, result, bonus_def)
	assert_in_delta(float(bonus_plan["bonus_xp_percent"]), 0.25, 0.0001)
	assert_eq(int(bonus_state.roster[0].xp), 150)
	assert_eq(int(bonus_state.player_xp), 75)
	var bonus_summary: Dictionary = bonus_state.last_reward_summary
	assert_in_delta(float(bonus_summary.get("bonus_xp_percent", 0.0)), 0.25, 0.0001)
	assert_true(bool(bonus_summary.get("defense_bonus_applied", false)))
	bonus_state.free()

	assert_in_delta(MissionFlowRules.bonus_xp_percent(result, mission_def), 0.0, 0.0001)
	assert_in_delta(MissionFlowRules.bonus_xp_percent(result, bonus_def), 0.25, 0.0001)
	var partial_waves := result.duplicate(true)
	partial_waves["waves_repelled"] = 2
	partial_waves["waves_spawned"] = 3
	assert_in_delta(MissionFlowRules.bonus_xp_percent(partial_waves, bonus_def), 0.0, 0.0001)
	var loss := result.duplicate(true)
	loss["victory"] = false
	loss["outcome"] = "loss"
	assert_in_delta(MissionFlowRules.bonus_xp_percent(loss, bonus_def), 0.0, 0.0001)


func test_result_mapping_failure_permadeath_causes_and_no_rewards() -> void:
	for reason in ["line_breached", "timeout", "phase_timeout", "player_killed", "bled_out"]:
		var state = _new_state("fail_%s" % reason)
		var contract := ContractData.new("ww1_stand_to", "ww1", false, 1.0, "ww1_stand_to", "british_commonwealth")
		state.start_mission(contract)
		var starter_uuid := str(state.roster[0].merc_uuid)
		var mission_def := _mission_def("ww1_stand_to", "british_commonwealth")
		var result := {
			"mission_id": "ww1_stand_to",
			"side": "british_commonwealth",
			"kind": "defense",
			"outcome": "loss",
			"victory": false,
			"reason": reason,
			"kills": 4,
		}
		var plan := MissionFlowRules.apply_result(state, result, mission_def)
		assert_false(bool(plan["victory"]))
		assert_eq(str(plan["outcome"]), "failure")
		assert_eq(str(plan["reason"]), reason)
		assert_eq(str(plan["cause"]), reason)
		assert_eq(str(plan["dead_merc_uuid"]), starter_uuid)
		assert_true(bool(plan["permadeath"]))
		assert_eq(str(plan["result"]), "all_dead")
		assert_eq(state.last_result, "all_dead")
		assert_eq(state.last_result_cause, reason)
		assert_eq(state.roster.size(), 0, "fallen active merc must stay dead / leave roster")
		assert_eq(int(state.player_xp), 0)
		assert_false(state.mission_started)
		assert_true(state.mission_reward_claimed)
		var summary: Dictionary = state.last_reward_summary
		assert_false(bool(summary.get("rewarded", true)))
		assert_eq(int(summary.get("total_merc_xp", -1)), 0)
		var entries: Array = state.save_service.load_journal_entries()
		var last: Dictionary = entries[entries.size() - 1]
		assert_eq(str(last.get("event", "")), "failed")
		var last_data: Dictionary = last.get("data", {})
		assert_eq(str(last_data.get("cause", "")), reason)
		assert_eq(str(last_data.get("mission_id", "")), "ww1_stand_to")
		assert_eq(str(last_data.get("player_side", "")), "british_commonwealth")
		var reloaded = GameStateScript.new()
		reloaded.save_service = SaveServiceScript.new(
			"user://test_mission_flow_fail_%s_save.json" % reason,
			"user://test_mission_flow_fail_%s_journal.json" % reason
		)
		reloaded.load_profile_state()
		assert_eq(reloaded.roster.size(), 0, "permadeath must persist; no revive on reload")
		assert_eq(reloaded.last_result_cause, reason)
		reloaded.free()
		state.free()

	# A surviving bench operative keeps the outcome as failed while the deployed
	# active mercenary is still permanently lost.
	var two_state = _new_state("fail_two")
	var second: MercenaryData = two_state.recruit_merc("marksman", 55)
	two_state.select_merc(second.merc_uuid, false)
	two_state.start_mission(ContractData.new("ww1_stand_to", "ww1", false, 1.0, "ww1_stand_to", "british_commonwealth"))
	var deployed_uuid := str(second.merc_uuid)
	var plan_two := MissionFlowRules.apply_result(
		two_state,
		{"mission_id": "ww1_stand_to", "side": "british_commonwealth", "victory": false, "reason": "bled_out"},
		_mission_def("ww1_stand_to", "british_commonwealth")
	)
	assert_eq(str(plan_two["result"]), "failed")
	assert_eq(str(plan_two["dead_merc_uuid"]), deployed_uuid)
	assert_eq(str(plan_two["cause"]), "bled_out")
	assert_eq(two_state.roster.size(), 1)
	assert_ne(str(two_state.roster[0].merc_uuid), deployed_uuid)
	assert_eq(int(two_state.player_xp), 0)
	two_state.free()

	# Missing outcome fields normalize from victory/side/mission config.
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "german_empire")
	var loose := MissionFlowRules.normalize_result({"victory": true}, contract, _mission_def("ww1_over_the_top", "german_empire"))
	assert_true(bool(loose["victory"]))
	assert_eq(str(loose["reason"]), "mission_complete")
	assert_eq(str(loose["mission_id"]), "ww1_over_the_top")
	assert_eq(str(loose["player_side"]), "german_empire")
	assert_eq(str(loose["era"]), "ww1")


func test_synthetic_second_era_routes_loading_results_theme_copy_and_selection() -> void:
	var fixture := _fixture()
	EraProfile.set_catalog_override_for_tests(fixture["eras"] as Dictionary)
	var runtimes_payload := fixture["runtimes"] as Dictionary
	MissionRuntimeRegistry.set_catalog_override_for_tests({
		"default_flow_scene": runtimes_payload["default_flow_scene"],
		"runtimes": runtimes_payload["runtimes"],
	})
	var synth_missions: Dictionary = fixture["missions"] as Dictionary
	var mission_def: Dictionary = synth_missions["synth_sortie"] as Dictionary
	var contract := ContractData.new("synth_contract", "era_synth", false, 1.0, "synth_sortie", "cobalt_alias")
	var config := MissionFlowRules.resolve_contract_config(contract, mission_def)
	assert_eq(str(config["era"]), "era_synth")
	assert_eq(str(config["mission_id"]), "synth_sortie")
	assert_eq(str(config["player_side"]), "cobalt")
	assert_eq(str(config["runtime_kind"]), "synth_front")
	assert_eq(str(config["runtime_scene"]), "res://tests/fixtures/synth/synth_runtime.tscn")
	assert_eq(str(config["flow_scene"]), "res://tests/fixtures/synth/synth_flow.tscn")
	var options := MissionFlowRules.runtime_options_for_contract(contract, mission_def)
	assert_eq(str(options["era"]), "era_synth")
	assert_eq(str(options["mission_id"]), "synth_sortie")
	assert_eq(str(options["player_side"]), "cobalt")
	assert_true(bool(options["flow_mode"]))
	assert_greater(int(options["seed"]), 0)
	assert_eq(int(options["seed"]), int(MissionFlowRules.resolve_contract_config(contract, mission_def)["seed"]))

	assert_eq(LoadingRules.mission_scene_for(contract, mission_def), "res://tests/fixtures/synth/synth_flow.tscn")
	assert_eq(LoadingRules.runtime_scene_for(contract, mission_def), "res://tests/fixtures/synth/synth_runtime.tscn")
	var paths := LoadingRules.resource_plan_for_contract(contract, mission_def)
	assert_has(paths, "res://tests/fixtures/synth/synth_flow.tscn")
	assert_has(paths, "res://tests/fixtures/synth/synth_runtime.tscn")
	assert_has(paths, "res://tests/fixtures/synth/synth.gdshader")
	assert_has(paths, "res://tests/fixtures/synth/synth_theme.ogg")
	assert_has(paths, "res://tests/fixtures/synth/content.json")
	assert_has(paths, "res://tests/fixtures/synth/runtime_asset.bin")
	for path in paths:
		assert_false(str(path).contains("/ww1/"), "synthetic era loading plan must not include WW1 paths: %s" % path)
	assert_eq(EraProfile.default_side("era_synth"), "cobalt")
	assert_eq(EraProfile.player_sides("era_synth"), ["cobalt", "amber"] as Array[String])
	assert_eq(EraProfile.normalize_side("era_synth", "amber_alias"), "amber")
	assert_eq(ContractRules.side_label_for("cobalt", "era_synth"), "COBALT DIRECTORATE")
	assert_eq(ContractRules.side_short_label_for("amber", "era_synth"), "AMBER")
	assert_eq(ContractRules.side_color_for("cobalt", "era_synth"), Color("#3366CC"))
	assert_eq(ContractRules.side_faction("amber", "era_synth"), "amber")
	assert_eq(EraProfile.copy("era_synth", "pause_title", "fallback"), "SYNTH PAUSED")
	assert_eq(EraProfile.copy("era_synth", "loading_fallback_title", "fallback"), "Synth Deployment")
	assert_eq(EraProfile.theme_color("era_synth", "accent", Color.WHITE), Color("#33CC99"))

	var state = _new_state("synth")
	state.roster.clear()
	var merc := RosterRules.recruit_merc(404, 1, "vanguard")
	state.roster.append(merc)
	state.selected_merc_uuid = merc.merc_uuid
	state.active_contract = contract
	state.mission_started = true
	state.mission_reward_claimed = false
	state.objectives.clear()
	state.objectives.append(ObjectiveData.new("synth_obj_1", "clear", "Clear the test range"))
	state.objectives.append(ObjectiveData.new("synth_obj_2", "extract", "Reach extraction"))
	state.objectives.append(ObjectiveData.new("synth_opt", "recon", "Optional test scan", true))
	var plan := MissionFlowRules.apply_result(state, {
		"mission_id": "synth_sortie",
		"side": "cobalt",
		"era": "era_synth",
		"victory": true,
		"reason": "relief_handover",
		"waves_repelled": 2,
		"waves_spawned": 2,
	}, mission_def)
	assert_true(bool(plan["victory"]))
	assert_eq(str(plan["result"]), "completed")
	assert_eq(str(plan["mission_id"]), "synth_sortie")
	assert_eq(str(plan["player_side"]), "cobalt")
	assert_eq(str(plan["era"]), "era_synth")
	assert_in_delta(float(plan["bonus_xp_percent"]), 0.25, 0.0001)
	assert_eq(plan["completed_objectives"], ["synth_obj_1", "synth_obj_2"] as Array[String])
	assert_false(state.objectives[2].is_completed())
	assert_eq(int(state.roster[0].xp), 150)
	assert_eq(int(state.player_xp), 75)
	state.free()

	var fail_state = _new_state("synth_fail")
	fail_state.active_contract = contract
	fail_state.mission_started = true
	fail_state.mission_reward_claimed = false
	fail_state.objectives.clear()
	fail_state.objectives.append(ObjectiveData.new("synth_obj_1", "clear", "Clear the test range"))
	var fail_plan := MissionFlowRules.apply_result(fail_state, {
		"mission_id": "synth_sortie",
		"side": "cobalt",
		"era": "era_synth",
		"victory": false,
		"reason": "line_breached",
	}, mission_def)
	assert_true(bool(fail_plan["permadeath"]))
	assert_eq(str(fail_plan["cause"]), "line_breached")
	assert_eq(str(fail_plan["player_side"]), "cobalt")
	assert_eq(fail_state.roster.size(), 0)
	assert_eq(int(fail_state.player_xp), 0)
	fail_state.free()


func test_mission_flow_host_configures_runtime_and_pause_ui_generically() -> void:
	EraProfile.clear_catalog_override_for_tests()
	MissionRuntimeRegistry.clear_catalog_override_for_tests()
	var contract := ContractData.new("ww1_stand_to", "ww1", false, 1.0, "ww1_stand_to", "german_empire")
	var mission_def := _mission_def("ww1_stand_to", "german_empire")
	var options := MissionFlowRules.runtime_options_for_contract(contract, mission_def)
	var wrapper: Node = MissionFlowScript.new()
	var runtime_node: Node = (load("res://game/src/ui/trench_mission.tscn") as PackedScene).instantiate()
	wrapper.call("configure_runtime_node", runtime_node, options)
	assert_eq(str(runtime_node.get("override_mission_id")), "ww1_stand_to")
	assert_eq(str(runtime_node.get("override_side")), "german_empire")
	assert_eq(int(runtime_node.get("override_seed")), int(options["seed"]))
	assert_true(bool(runtime_node.get("flow_mode")))
	runtime_node.call("configure_runtime", {"briefing": false, "flow_mode": true})
	assert_true(bool(runtime_node.get("force_no_briefing")))
	runtime_node.free()
	wrapper.free()

	var pause_host: Node = MissionFlowScript.new()
	pause_host.set("_era", "ww1")
	pause_host.call("_build_pause_ui")
	var pause_layer := pause_host.get("_pause_layer") as CanvasLayer
	assert_is_not_null(pause_layer)
	assert_false(pause_layer.visible)
	assert_eq((pause_host.find_child("PauseTitle", true, false) as Label).text, EraProfile.copy("ww1", "pause_title", ""))
	assert_eq((pause_host.find_child("PauseResumeButton", true, false) as Button).text, "RESUME")
	assert_is_not_null(pause_host.find_child("PauseAbortButton", true, false))
	assert_true((pause_host.find_child("PauseAbortNote", true, false) as Label).text.contains("no XP or rewards"))
	pause_host.call("pause_game")
	assert_true(bool(pause_host.get("_pause_active")))
	assert_true(pause_layer.visible)
	pause_host.call("resume_from_pause")
	assert_false(bool(pause_host.get("_pause_active")))
	assert_false(pause_layer.visible)
	pause_host.free()
