extends "res://tests/framework/test_case.gd"

## Contract-to-mission binding tests across rules, content, and runtime screens.

const MissionScript = preload("res://game/src/ui/mission.gd")
const ResultsScript = preload("res://game/src/ui/results.gd")

var _saved_active_contract: ContractData = null
var _saved_objectives: Array = []
var _saved_mission_started := false


func before_each() -> void:
	_saved_active_contract = GameState.active_contract
	_saved_objectives = GameState.objectives.duplicate()
	_saved_mission_started = GameState.mission_started


func after_each() -> void:
	GameState.active_contract = _saved_active_contract
	GameState.objectives.clear()
	for obj in _saved_objectives:
		GameState.objectives.append(obj)
	GameState.mission_started = _saved_mission_started


func test_contract_data_carries_side_and_reveals_mission_id() -> void:
	var contract := ContractData.new(
		"ww1_over_the_top", "ww1", true, 1.2, "ww1_over_the_top", "german_empire"
	)
	assert_eq(contract.mission_id, "ww1_over_the_top")
	assert_eq(contract.player_side, "german_empire")
	assert_true(contract.difficulty_hidden)
	assert_true(contract.reward_hidden)
	var revealed: Dictionary = contract.reveal()
	assert_eq(str(revealed.get("mission_id", "")), "ww1_over_the_top")
	assert_eq(str(revealed.get("player_side", "")), "german_empire")
	assert_false(contract.difficulty_hidden)
	assert_false(contract.reward_hidden)


func test_generate_offering_binds_distinct_ww1_missions_and_both_sides() -> void:
	var content := ContentService.new()
	var mission_ids := content.get_mission_ids_for_era("ww1")
	assert_eq(mission_ids.size(), 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var options := ContractRules.generate_offering(2, rng, "ww1", 3, mission_ids, ContentService.PLAYER_SIDES)
	assert_eq(options.size(), 2)
	var seen_ids: Dictionary = {}
	var seen_missions: Dictionary = {}
	var seen_sides: Dictionary = {}
	for opt in options:
		assert_true(opt.difficulty_hidden)
		assert_true(opt.reward_hidden)
		assert_in_delta(opt.reward_multiplier, 1.1, 0.001)
		assert_true(mission_ids.has(opt.mission_id))
		assert_false(seen_missions.has(opt.mission_id))
		assert_false(seen_ids.has(opt.id))
		assert_true(ContentService.PLAYER_SIDES.has(opt.player_side))
		seen_missions[opt.mission_id] = true
		seen_ids[opt.id] = true
		seen_sides[opt.player_side] = true
		var mission := content.get_mission(opt.mission_id, opt.player_side)
		assert_false(mission.is_empty())
		assert_eq(str(mission.get("era", "")), "ww1")
		assert_eq(str(mission.get("player_side", "")), opt.player_side)
	assert_eq(seen_sides.size(), 2, "WW1 offerings should mix British and German contracts")


func test_generate_offering_deterministic_with_seed() -> void:
	var mission_ids := ["ww1_over_the_top", "ww1_stand_to"]
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 42
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 42
	var a := ContractRules.generate_offering(3, rng_a, "ww1", 2, mission_ids, ContentService.PLAYER_SIDES)
	var b := ContractRules.generate_offering(3, rng_b, "ww1", 2, mission_ids, ContentService.PLAYER_SIDES)
	assert_eq(a.size(), 2)
	assert_eq(b.size(), 2)
	for i in range(a.size()):
		assert_eq(a[i].id, b[i].id)
		assert_eq(a[i].mission_id, b[i].mission_id)
		assert_eq(a[i].player_side, b[i].player_side)
		assert_eq(a[i].is_hard, b[i].is_hard)
		assert_in_delta(a[i].reward_multiplier, b[i].reward_multiplier, 0.001)
	assert_ne(a[0].mission_id, a[1].mission_id)
	assert_ne(a[0].player_side, a[1].player_side)


func test_generate_offering_handles_short_pool_and_no_missions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var short_options := ContractRules.generate_offering(1, rng, "ww1", 3, ["m1", "", "m1", "m2"])
	assert_eq(short_options.size(), 2)
	var unique_ids: Dictionary = {}
	var unique_missions: Dictionary = {}
	for opt in short_options:
		assert_true(opt.mission_id == "m1" or opt.mission_id == "m2")
		assert_false(unique_ids.has(opt.id))
		assert_false(unique_missions.has(opt.mission_id))
		unique_ids[opt.id] = true
		unique_missions[opt.mission_id] = true
	assert_eq(unique_missions.size(), 2)
	var single := ContractRules.generate_offering(1, rng, "ww1", 2, ["only"])
	assert_eq(single.size(), 2)
	assert_eq(single[0].mission_id, "only")
	assert_eq(single[1].mission_id, "only")
	assert_ne(single[0].id, single[1].id)
	assert_ne(single[0].player_side, single[1].player_side)
	var fallback := ContractRules.generate_offering(1, rng, "ancient", 2, [])
	assert_eq(fallback.size(), 2)
	assert_eq(fallback[0].id, "contract_0")
	assert_eq(fallback[1].id, "contract_1")
	for opt in fallback:
		assert_eq(opt.mission_id, "")
		assert_true(opt.difficulty_hidden)
		assert_true(opt.reward_hidden)


func test_game_state_new_contracts_binds_distinct_ww1_missions_and_sides() -> void:
	var content := ContentService.new()
	var mission_ids := content.get_mission_ids_for_era("ww1")
	var first := GameState.new_contracts("ww1", 42)
	var second := GameState.new_contracts("ww1", 42)
	assert_true(first.size() >= 2 and first.size() <= 3)
	assert_eq(first.size(), second.size())
	var seen_missions: Dictionary = {}
	var seen_sides: Dictionary = {}
	for i in range(first.size()):
		assert_eq(first[i].id, second[i].id)
		assert_eq(first[i].mission_id, second[i].mission_id)
		assert_eq(first[i].player_side, second[i].player_side)
		assert_eq(first[i].is_hard, second[i].is_hard)
		assert_true(mission_ids.has(first[i].mission_id))
		assert_false(seen_missions.has(first[i].mission_id))
		seen_missions[first[i].mission_id] = true
		seen_sides[first[i].player_side] = true
		assert_true(first[i].difficulty_hidden)
		assert_true(first[i].reward_hidden)
	assert_eq(seen_sides.size(), 2)
	var no_missions := GameState.new_contracts("ancient", 5)
	assert_true(no_missions.size() >= 2 and no_missions.size() <= 3)
	for opt in no_missions:
		assert_eq(opt.mission_id, "")
		assert_true(opt.id.begins_with("contract_"))


func test_content_service_resolves_bound_mission_and_fallbacks() -> void:
	var content := ContentService.new()
	var by_mission := content.get_mission_for_contract("ww1_over_the_top", "ignored", "ww1", "german_empire")
	assert_eq(str(by_mission.get("id", "")), "ww1_over_the_top")
	assert_eq(str(by_mission.get("player_side", "")), "german_empire")
	assert_true((by_mission.get("enemy_ids", []) as Array).has("british_rifleman"))
	var by_contract_id := content.get_mission_for_contract("", "ww1_stand_to", "ww1", "british_commonwealth")
	assert_eq(str(by_contract_id.get("id", "")), "ww1_stand_to")
	assert_true((by_contract_id.get("enemy_ids", []) as Array).has("german_rifleman"))
	var fallback := content.get_mission_for_contract("missing_mission", "missing_contract", "ww1")
	assert_eq(str(fallback.get("id", "")), "ww1_over_the_top")
	var legacy_by_mission := content.get_mission_for_contract("wwii_supply_raid", "legacy_id", "wwii")
	assert_eq(str(legacy_by_mission.get("id", "")), "wwii_supply_raid")
	var legacy_fallback := content.get_mission_for_contract("missing_mission", "missing_contract", "wwii")
	assert_eq(str(legacy_fallback.get("id", "")), "wwii_patrol")
	assert_eq(content.get_enemy_name("german_rifleman"), "German Rifleman")
	assert_eq(content.get_enemy_name("german_soldier"), "German Infantry")
	assert_eq(content.get_enemy_name("unknown_enemy"), "unknown_enemy")
	var composition := content.describe_enemy_composition(
		["german_rifleman", "german_bomber", "german_rifleman"]
	)
	assert_true(composition.contains("German Rifleman x2"))
	assert_true(composition.contains("German Bomber"))
	assert_eq(content.describe_enemy_composition([]), "")


func test_mission_resolution_uses_bound_ww1_contract_mission_and_side() -> void:
	GameState.active_contract = ContractData.new(
		"ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "german_empire"
	)
	var mission = MissionScript.new()
	mission._setup_mission_def()
	assert_eq(str(mission._mission_def.get("id", "")), "ww1_over_the_top")
	assert_eq(str(mission._mission_def.get("name", "")), "Over the Top")
	assert_true(mission._mission_enemy_summary().contains("British Rifleman"))
	assert_true(mission._mission_setting().contains("Ancre"))
	mission.free()


func test_mission_resolution_uses_bound_contract_mission() -> void:
	GameState.active_contract = ContractData.new("wwii_supply_raid", "wwii", false, 1.0, "wwii_supply_raid")
	var mission = MissionScript.new()
	mission._setup_mission_def()
	assert_eq(str(mission._mission_def.get("id", "")), "wwii_supply_raid")
	assert_eq(str(mission._mission_def.get("name", "")), "Vire Rail Yard Raid")
	assert_true(mission._mission_enemy_summary().contains("German Sergeant"))
	assert_eq(mission._mission_setting(), "Vire rail marshalling yard, Normandy")
	mission.free()


func test_mission_resolution_legacy_and_contract_id_fallback() -> void:
	GameState.active_contract = ContractData.new("contract_0", "wwii", false, 1.0)
	var legacy = MissionScript.new()
	legacy._setup_mission_def()
	assert_eq(str(legacy._mission_def.get("id", "")), "wwii_patrol")
	legacy.free()
	GameState.active_contract = ContractData.new("wwii_strongpoint", "wwii", false, 1.0)
	var semantic = MissionScript.new()
	semantic._setup_mission_def()
	assert_eq(str(semantic._mission_def.get("id", "")), "wwii_strongpoint")
	semantic.free()


func test_mission_hud_shows_bound_mission_name_and_enemy_composition() -> void:
	GameState.active_contract = ContractData.new("wwii_supply_raid", "wwii", false, 1.0, "wwii_supply_raid")
	GameState.objectives = MissionRules.default_objectives("wwii_supply_raid")
	var mission = MissionScript.new()
	mission._setup_mission_def()
	var header_lines: Array[String] = mission._mission_header_lines()
	var header_text := "\n".join(header_lines)
	assert_true(header_text.contains("Vire Rail Yard Raid"))
	assert_true(header_text.contains("Enemy composition:"))
	assert_true(header_text.contains("German Infantry"))
	mission.free()


func test_results_mission_name_uses_bound_mission_and_fallback() -> void:
	var content := ContentService.new()
	var results = ResultsScript.new()
	GameState.active_contract = ContractData.new("wwii_supply_raid", "wwii", false, 1.0, "wwii_supply_raid")
	assert_eq(
		results._mission_name_for_contract("wwii_supply_raid"),
		str(content.get_mission("wwii_supply_raid").get("name", "Mission"))
	)
	GameState.active_contract = ContractData.new("contract_9", "wwii", false, 1.0)
	assert_eq(
		results._mission_name_for_contract("contract_9"),
		str(content.get_mission("wwii_patrol").get("name", "Mission"))
	)
	results.free()
