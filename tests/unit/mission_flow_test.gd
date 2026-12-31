extends "res://tests/framework/test_case.gd"

## Mission flow seam tests: era registry/profile-driven runtime/loading routing
## via game/data/era_profiles.json, normalized MissionResult mapping
## (victory/failure/permadeath/bonus/side/mission), generic mission_flow host
## configuration/pause, and the shared synthetic second-era fixture
## (game/tests/fixtures/multi_era/synthetic_era_profiles.json) proving the
## shared flow works for a different era without code changes.

const GameStateScript = preload("res://game/src/app/game_state.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const MissionFlowScript = preload("res://game/src/ui/mission_flow.gd")
const SYNTH_FIXTURE := "res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"

var _temp_bases: Array[String] = []


func after_each() -> void:
	EraContext.clear_registry_override_for_tests()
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


func test_era_registry_drives_ww1_runtime_loading_plan_and_config() -> void:
	EraContext.clear_registry_override_for_tests()
	var registry := EraContext.registry()
	assert_true(registry.is_valid(), "production era profile registry must validate")
	assert_eq(EraContext.default_era_id(), "ww1")
	assert_eq(EraContext.default_side("ww1"), "british_commonwealth")
	assert_eq(EraContext.player_sides("ww1"), ["british_commonwealth", "german_empire"] as Array[String])
	assert_eq(EraContext.normalize_side("ww1", "british"), "british_commonwealth")
	assert_eq(EraContext.normalize_side("ww1", "german"), "german_empire")
	assert_eq(ContentService.new().active_era_profile().get("era_id", ""), "ww1")
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "german")
	var config := MissionFlowRules.resolve_contract_config(contract)
	assert_eq(str(config["era_id"]), "ww1")
	assert_eq(str(config["mission_id"]), "ww1_over_the_top")
	assert_eq(str(config["player_side"]), "german_empire")
	assert_eq(str(config["runtime_kind"]), "trench")
	assert_eq(str(config["runtime_scene"]), "res://game/src/ui/trench_mission.tscn")
	assert_eq(str(config["flow_scene"]), "res://game/src/ui/mission_flow.tscn")
	var again := MissionFlowRules.resolve_contract_config(contract)
	assert_eq(int(config["seed"]), int(again["seed"]), "seed must be deterministic for a contract")
	assert_greater(int(config["seed"]), 0)
	var other_contract := ContractData.new("stand_contract", "ww1", false, "ww1_stand_to", "british")
	var other := MissionFlowRules.resolve_contract_config(other_contract)
	assert_eq(str(other["player_side"]), "british_commonwealth")
	assert_eq(str(other["mission_id"]), "ww1_stand_to")
	assert_ne(int(config["seed"]), int(other["seed"]))
	var options := MissionFlowRules.runtime_options_for_contract(contract)
	assert_eq(str(options["mission_id"]), "ww1_over_the_top")
	assert_eq(str(options["player_side"]), "german_empire")
	assert_eq(str(options["era_id"]), "ww1")
	assert_eq(str(options["runtime_kind"]), "trench")
	assert_eq(str(options["player_side_short"]), "GERMAN")
	assert_eq(str(options["theme_id"]), "ww1_operations_table")
	assert_eq(str(options["era_badge"]), "SOMME 1916")
	assert_true(bool(options["flow_mode"]))
	assert_true(bool(options["briefing"]))
	assert_eq(int(options["seed"]), int(config["seed"]))
	assert_true((options["contract_descriptor"] as Dictionary).has("map_id"))
	var loading_plan: Dictionary = options["loading_plan"]
	assert_eq(str(loading_plan.get("schema", "")), "janus-loading-plan-v1")
	assert_eq(str(loading_plan.get("title", "")), "Somme Deployment")
	assert_eq(str(loading_plan.get("handoff_scene", "")), "res://game/src/ui/mission_flow.tscn")

	var paths := LoadingRules.resource_plan_for_contract(contract)
	assert_has(paths, "res://game/src/ui/mission_flow.tscn")
	assert_has(paths, "res://game/src/ui/trench_mission.tscn")
	assert_has(paths, "res://game/shaders/ww1/terrain_ww1.gdshader")
	assert_has(paths, "res://game/assets/eras/ww1/audio/ww1_audio_manifest.json")
	assert_has(paths, "res://game/assets/eras/ww1/pocket/pocket.meta.json")
	assert_has(paths, "res://game/assets/eras/ww1/terrain/manifest.json")
	assert_has(paths, "res://game/assets/eras/ww1/animations/ww1_animation_library.res")
	assert_has(paths, "res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb")
	assert_has(paths, "res://game/assets/eras/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb")
	for path in paths:
		assert_true(FileAccess.file_exists(path), "loading plan path should exist: %s" % path)
	assert_eq(LoadingRules.mission_scene_for(contract), "res://game/src/ui/mission_flow.tscn")
	assert_eq(
		LoadingRules.mission_scene_for(contract, {}, true),
		"res://game/src/ui/mission.tscn"
	)


func test_result_mapping_victory_objectives_rewards_bonus_and_persistence() -> void:
	var state = _new_state("victory")
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "german_empire")
	state.start_mission(contract)
	var merc_uuid := str(state.roster[0].merc_uuid)
	var mission_def := _mission_def("ww1_over_the_top", "german_empire")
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
		"waves_repelled": 3,
		"waves_spawned": 3,
	}
	var plan := MissionFlowRules.apply_result(state, result, mission_def)
	assert_eq(str(plan["schema"]), "janus-mission-result-v1")
	assert_true(bool(plan["victory"]))
	assert_eq(str(plan["runtime_outcome"]), "victory")
	assert_eq(str(plan["outcome"]), "completed")
	assert_eq(str(plan["result"]), "completed")
	assert_eq(str(plan["cause_code"]), "relief_handover")
	assert_eq(str(plan["mission_id"]), "ww1_over_the_top")
	assert_eq(str(plan["player_side"]), "german_empire")
	assert_eq(str(plan["era_id"]), "ww1")
	assert_eq(str(plan["runtime_kind"]), "trench")
	assert_eq((plan["completed_objectives"] as Array).size(), required_count)
	assert_eq((plan["objectives"] as Array).size(), state.objectives.size())
	assert_false(bool(plan["permadeath"]))
	assert_true(bool(plan["saved"]))
	assert_eq(int((plan["stats"] as Dictionary).get("kills", 0)), 17)
	assert_in_delta(float((plan["stats"] as Dictionary).get("duration_s", 0.0)), 412.5, 0.001)
	assert_eq((plan["casualties"] as Dictionary).get("dead", []), [])
	assert_true(((plan["casualties"] as Dictionary).get("extracted", []) as Array).has(merc_uuid))
	var rewards: Dictionary = plan["rewards"]
	assert_true(bool(rewards.get("applied", false)))
	assert_true(bool(rewards.get("success", false)))
	assert_eq(int(rewards.get("fee", 0)), 120)
	assert_eq(int(rewards.get("optional_bonus", 0)), 0)
	assert_eq(int(rewards.get("payout", 0)), 120)
	assert_eq(int(rewards.get("ledger_delta", 0)), 120)
	assert_eq(int(plan["ledger_delta"]), 120)
	assert_false(rewards.has("total_xp"), "no XP rewards in v4")
	assert_true(str((plan["mission_meta"] as Dictionary).get("setting", "")).contains("Juniper"))
	assert_eq(state.last_result, "completed")
	assert_eq(state.last_result_cause, "relief_handover")
	for obj in state.objectives:
		if obj.optional:
			assert_false(obj.is_completed(), "optional objective without runtime tracking stays incomplete")
		else:
			assert_true(obj.is_completed(), "required objective should be completed: %s" % obj.id)
	assert_eq(int(state.roster[0].record.extracted), 1)
	assert_eq(int(state.roster[0].record.contracts), 1)
	assert_eq(state.get_merc_dict(merc_uuid).get("kit", {})["wear"], 1)
	var summary: Dictionary = state.last_reward_summary
	assert_eq(str(summary.get("status", "")), "extracted")
	assert_eq(int(summary.get("payout", 0)), 120)
	assert_eq(int(summary.get("ledger_delta", 0)), 120)
	assert_eq(int(summary.get("ledger_before", 0)), 120)
	assert_eq(int(summary.get("ledger_after", 0)), 240)
	assert_eq(str(plan["deploy_outcome"]), "extracted")
	assert_true(bool(plan["kit_returned"]))
	assert_false(bool(plan["wounded"]))
	var entries: Array = state.company_journal_entries()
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
	var reloaded_entries: Array = reloaded.company_journal_entries()
	var reloaded_last: Dictionary = reloaded_entries[reloaded_entries.size() - 1]
	assert_eq(str(reloaded_last.get("event", "")), "extract")
	assert_eq(str((reloaded_last.get("data", {}) as Dictionary).get("cause", "")), "relief_handover")
	assert_eq(int(reloaded.roster[0].record.extracted), 1)
	assert_eq(int(reloaded.company_funds()), 240)
	assert_eq(str(reloaded.roster[0].merc_uuid), merc_uuid)
	reloaded.free()
	state.free()

	# Optional objective bonus, hard fee and field-mod offer follow transparent v4 terms.
	var bonus_state = _new_state("bonus")
	bonus_state.start_mission(contract)
	var bonus_def := mission_def.duplicate(true)
	var bonus_result := result.duplicate(true)
	bonus_result["optional_complete"] = true
	var bonus_plan := MissionFlowRules.apply_result(bonus_state, bonus_result, bonus_def)
	var bonus_rewards: Dictionary = bonus_plan["rewards"]
	assert_eq(int(bonus_rewards.get("fee", 0)), 120)
	assert_eq(int(bonus_rewards.get("optional_bonus", 0)), 30)
	assert_eq(int(bonus_rewards.get("payout", 0)), 150)
	assert_eq(int(bonus_plan.get("ledger_delta", 0)), 150)
	assert_eq(int(bonus_state.company_funds()), 270)
	assert_eq((bonus_plan.get("field_mod_offer", []) as Array).size() > 0, true, "optional completion offers a field mod")
	assert_false((bonus_plan["rewards"] as Dictionary).has("total_xp"))
	var hard_contract := ContractData.new("hard_contract", "ww1", true, "ww1_over_the_top", "german_empire")
	var hard_state = _new_state("hard")
	hard_state.start_mission(hard_contract)
	var hard_plan := MissionFlowRules.apply_result(hard_state, result, mission_def)
	assert_eq(int((hard_plan["rewards"] as Dictionary).get("fee", 0)), 180)
	assert_eq(int((hard_plan["rewards"] as Dictionary).get("payout", 0)), 180)
	assert_eq(str((hard_plan["rewards"] as Dictionary).get("risk", "")), "hard")
	hard_state.free()
	bonus_state.free()


func test_result_mapping_failure_permadeath_causes_and_no_rewards() -> void:
	for reason in ["line_breached", "timeout", "phase_timeout", "player_killed", "bled_out"]:
		var state = _new_state("fail_%s" % reason)
		var contract := ContractData.new("ww1_stand_to", "ww1", false, "ww1_stand_to", "british_commonwealth")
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
		assert_eq(str(plan["schema"]), "janus-mission-result-v1")
		assert_false(bool(plan["victory"]))
		assert_eq(str(plan["runtime_outcome"]), "failure")
		assert_eq(str(plan["reason"]), reason)
		assert_eq(str(plan["cause_code"]), reason)
		assert_eq(str(plan["cause"]), reason)
		assert_eq(str(plan["dead_merc_uuid"]), starter_uuid)
		assert_true(bool(plan["permadeath"]))
		assert_eq(str(plan["outcome"]), "all_dead")
		assert_eq(str(plan["result"]), "all_dead")
		assert_eq((plan["completed_objectives"] as Array).size(), 0)
		assert_true(((plan["casualties"] as Dictionary).get("dead", []) as Array).has(starter_uuid))
		assert_eq(((plan["casualties"] as Dictionary).get("extracted", []) as Array).size(), 0)
		assert_false(bool((plan["rewards"] as Dictionary).get("success", true)))
		assert_eq(state.last_result, "all_dead")
		assert_eq(state.last_result_cause, reason)
		assert_eq(state.roster.size(), 0, "fallen active merc must stay dead / leave roster")
		assert_eq(state.get_merc_dict(starter_uuid).is_empty(), true)
		assert_false(state.mission_started)
		assert_true(state.mission_reward_claimed)
		var summary: Dictionary = state.last_reward_summary
		assert_eq(str(summary.get("status", "")), "killed")
		assert_eq(int(summary.get("payout", 0)), 0)
		assert_eq(int(summary.get("fee", 0)), 0)
		assert_eq(int(summary.get("gratuity", 0)), 15)
		assert_eq(int(summary.get("ledger_before", 0)), 120)
		assert_eq(int(summary.get("ledger_after", 0)), 105)
		assert_eq(bool(plan["kit_lost"]), true)
		assert_true((plan["deployed_merc"] as Dictionary).get("kit_lost", false))
		assert_true(bool(plan["permadeath"]))
		var entries: Array = state.company_journal_entries()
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
		var reloaded_entries: Array = reloaded.company_journal_entries()
		var reloaded_last: Dictionary = reloaded_entries[reloaded_entries.size() - 1]
		assert_eq(str(reloaded_last.get("event", "")), "failed")
		assert_eq(str((reloaded_last.get("data", {}) as Dictionary).get("cause", "")), reason)
		reloaded.free()
		state.free()

	# A surviving bench operative keeps the outcome as failed while the deployed
	# active mercenary is still permanently lost.
	var two_state = _new_state("fail_two")
	var hired: Variant = two_state.hire_candidate("intake", 0)
	var second_uuid := str((hired as Dictionary).get("uuid", ""))
	two_state.select_merc(second_uuid, false)
	two_state.start_mission(ContractData.new("ww1_stand_to", "ww1", false, "ww1_stand_to", "british_commonwealth"))
	var deployed_uuid := second_uuid
	var plan_two := MissionFlowRules.apply_result(
		two_state,
		{"mission_id": "ww1_stand_to", "side": "british_commonwealth", "victory": false, "reason": "bled_out"},
		_mission_def("ww1_stand_to", "british_commonwealth")
	)
	assert_eq(str(plan_two["outcome"]), "failed")
	assert_eq(str(plan_two["dead_merc_uuid"]), deployed_uuid)
	assert_eq(str(plan_two["cause_code"]), "bled_out")
	assert_eq(two_state.roster.size(), 1)
	assert_ne(str(two_state.roster[0].merc_uuid), deployed_uuid)
	assert_eq(two_state.get_merc_dict(deployed_uuid).is_empty(), true)
	assert_true(bool(plan_two["permadeath"]))
	two_state.free()

	# Missing outcome fields normalize from victory/side/mission config.
	var contract := ContractData.new("ww1_over_the_top", "ww1", false, "ww1_over_the_top", "german_empire")
	var loose := MissionFlowRules.normalize_result({"victory": true}, contract, _mission_def("ww1_over_the_top", "german_empire"))
	assert_eq(str(loose["schema"]), "janus-mission-result-v1")
	assert_true(bool(loose["victory"]))
	assert_eq(str(loose["reason"]), "mission_complete")
	assert_eq(str(loose["mission_id"]), "ww1_over_the_top")
	assert_eq(str(loose["player_side"]), "german_empire")
	assert_eq(str(loose["era_id"]), "ww1")


func test_synthetic_second_era_routes_loading_results_theme_copy_and_selection() -> void:
	var registry := EraRegistry.from_path(SYNTH_FIXTURE)
	assert_true(registry.is_valid(), "synthetic era profile must validate")
	EraContext.set_registry_override_for_tests(registry)
	var mission_def := {
		"id": "test_assault_mission",
		"era": "test_1918_front",
		"kind": "assault",
		"setting": "Synthetic test sector, November 1918",
		"weather": "clear",
		"defense_bonus_percent": 0.25,
	}
	var contract := ContractData.new("test_contract", "test_1918_front", false, "test_assault_mission", "north_compact")
	var config := MissionFlowRules.resolve_contract_config(contract, mission_def)
	assert_eq(str(config["era_id"]), "test_1918_front")
	assert_eq(str(config["mission_id"]), "test_assault_mission")
	assert_eq(str(config["player_side"]), "north_compact")
	assert_eq(str(config["runtime_kind"]), "urban_field")
	assert_eq(str(config["runtime_scene"]), "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn")
	assert_eq(str(config["flow_scene"]), "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn")
	var options := MissionFlowRules.runtime_options_for_contract(contract, mission_def)
	assert_eq(str(options["era_id"]), "test_1918_front")
	assert_eq(str(options["mission_id"]), "test_assault_mission")
	assert_eq(str(options["player_side"]), "north_compact")
	assert_eq(str(options["player_side_short"]), "NORTH")
	assert_eq(str(options["theme_id"]), "test_era_cartographic")
	assert_eq(str(options["era_badge"]), "TEST 1918")
	assert_eq(str(options["map_id"]), "test_sector_map")
	assert_true(bool(options["flow_mode"]))
	assert_greater(int(options["seed"]), 0)
	assert_eq(int(options["seed"]), int(MissionFlowRules.resolve_contract_config(contract, mission_def)["seed"]))

	assert_eq(LoadingRules.mission_scene_for(contract, mission_def), "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn")
	assert_eq(LoadingRules.runtime_scene_for(contract, mission_def), "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn")
	var plan := LoadingRules.loading_plan_for_contract(contract, mission_def)
	assert_true(bool(plan.get("ok", false)))
	assert_eq(str(plan.get("title", "")), "Test Deployment")
	assert_eq(str(plan.get("theme_id", "")), "test_era_cartographic")
	var paths := LoadingRules.resource_plan_for_contract(contract, mission_def)
	assert_has(paths, "res://game/tests/fixtures/multi_era/test_urban_runtime.tscn")
	assert_has(paths, "res://game/data/eras/test_1918_front/era_profile.json")
	assert_has(paths, "res://game/data/eras/test_1918_front/weapons.json")
	assert_has(paths, "res://game/assets/eras/test_1918_front/audio/bed.ogg")
	for path in paths:
		assert_false(str(path).contains("/ww1/"), "synthetic era loading plan must not include WW1 paths: %s" % path)
		assert_false(str(path).contains("game/data/missions.json"), "synthetic era loading plan must not include WW1 catalogs")
	assert_eq(EraContext.default_side("test_1918_front"), "north_compact")
	assert_eq(EraContext.player_sides("test_1918_front"), ["north_compact", "south_league"] as Array[String])
	assert_eq(EraContext.normalize_side("test_1918_front", "north"), "north_compact")
	assert_eq(EraContext.normalize_side("test_1918_front", "south"), "south_league")
	assert_eq(ContractRules.side_label_for("north_compact", "test_1918_front"), "NORTH COMPACT")
	assert_eq(ContractRules.side_short_label_for("south_league", "test_1918_front"), "SOUTH")
	assert_eq(ContractRules.side_color_for("south_league", "test_1918_front"), Color("#D08848"))
	assert_eq(ContractRules.side_faction("south_league", "test_1918_front"), "south")
	assert_eq(EraContext.copy("test_1918_front", "loading_title", "fallback"), "Test Deployment")
	assert_eq(EraContext.theme_color("test_1918_front", "gold", Color.WHITE), Color("#D8B86A"))
	assert_eq(EraContext.theme_for("test_1918_front").era_badge, "TEST 1918")

	var state = _new_state("synth")
	state.start_mission(contract)
	state.objectives.clear()
	state.objectives.append(ObjectiveData.new("synth_obj_1", "clear", "Clear the test range"))
	state.objectives.append(ObjectiveData.new("synth_obj_2", "extract", "Reach extraction"))
	state.objectives.append(ObjectiveData.new("synth_opt", "recon", "Optional test scan", true))
	var result_plan := MissionFlowRules.apply_result(state, {
		"mission_id": "test_assault_mission",
		"side": "north_compact",
		"era": "test_1918_front",
		"victory": true,
		"reason": "relief_handover",
		"waves_repelled": 2,
		"waves_spawned": 2,
	}, mission_def)
	assert_eq(str(result_plan["schema"]), "janus-mission-result-v1")
	assert_true(bool(result_plan["victory"]))
	assert_eq(str(result_plan["outcome"]), "completed")
	assert_eq(str(result_plan["mission_id"]), "test_assault_mission")
	assert_eq(str(result_plan["player_side"]), "north_compact")
	assert_eq(str(result_plan["era_id"]), "test_1918_front")
	assert_eq(str(result_plan["contract_id"]), "test_contract")
	assert_eq(result_plan["completed_objectives"], ["synth_obj_1", "synth_obj_2"] as Array[String])
	assert_false(state.objectives[2].is_completed())
	assert_eq(int((result_plan["rewards"] as Dictionary).get("fee", 0)), 120)
	assert_eq(int(state.company_funds()), 240)
	assert_eq(int(state.roster[0].record.extracted), 1)
	assert_eq(str(state.roster[0].record.last_era_id), "test_1918_front")
	assert_eq(str(state.roster[0].record.last_side), "north_compact")
	assert_eq(str((result_plan["mission_meta"] as Dictionary).get("setting", "")), "Synthetic test sector, November 1918")
	state.free()

	var fail_state = _new_state("synth_fail")
	fail_state.start_mission(contract)
	fail_state.objectives.clear()
	fail_state.objectives.append(ObjectiveData.new("synth_obj_1", "clear", "Clear the test range"))
	var fail_plan := MissionFlowRules.apply_result(fail_state, {
		"mission_id": "test_assault_mission",
		"side": "north_compact",
		"era": "test_1918_front",
		"victory": false,
		"reason": "line_breached",
	}, mission_def)
	assert_true(bool(fail_plan["permadeath"]))
	assert_eq(str(fail_plan["cause_code"]), "line_breached")
	assert_eq(str(fail_plan["player_side"]), "north_compact")
	assert_eq(str(fail_plan["outcome"]), "all_dead")
	assert_eq(fail_state.roster.size(), 0)
	assert_eq(str(fail_state.last_result), "all_dead")
	fail_state.free()


func test_mission_flow_host_configures_runtime_and_pause_ui_generically() -> void:
	EraContext.clear_registry_override_for_tests()
	var contract := ContractData.new("ww1_stand_to", "ww1", false, "ww1_stand_to", "german_empire")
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
	assert_eq((pause_host.find_child("PauseTitle", true, false) as Label).text, EraContext.copy("ww1", "pause_title", ""))
	assert_eq((pause_host.find_child("PauseResumeButton", true, false) as Button).text, "RESUME")
	assert_is_not_null(pause_host.find_child("PauseAbortButton", true, false))
	assert_true((pause_host.find_child("PauseAbortNote", true, false) as Label).text.to_lower().contains("no fee") or (pause_host.find_child("PauseAbortNote", true, false) as Label).text.to_lower().contains("not extracted"))
	pause_host.call("pause_game")
	assert_true(bool(pause_host.get("_pause_active")))
	assert_true(pause_layer.visible)
	pause_host.call("resume_from_pause")
	assert_false(bool(pause_host.get("_pause_active")))
	assert_false(pause_layer.visible)
	pause_host.free()
