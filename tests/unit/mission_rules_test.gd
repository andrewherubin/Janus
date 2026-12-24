extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript mission/contract rules.


func test_default_objectives_and_sequence() -> void:
	var objectives := MissionRules.default_objectives("c1")
	assert_eq(objectives.size(), 3)
	assert_eq(objectives[0].id, "c1_obj_1")
	assert_eq(objectives[2].kind, "extract")


func test_complete_objective_requires_sequence() -> void:
	var objectives := MissionRules.default_objectives("c1")
	assert_false(MissionRules.complete_objective(objectives, "c1_obj_2", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "c1_obj_1", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "c1_obj_2", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "c1_obj_3", "m1", true))
	assert_true(MissionRules.merc_completed_all(objectives, "m1"))


func test_extraction_requires_all_objectives() -> void:
	var objectives := MissionRules.default_objectives("c1")
	assert_false(MissionRules.attempt_extraction(objectives, "m1", true))
	MissionRules.complete_objective(objectives, "c1_obj_1", "m1", true)
	MissionRules.complete_objective(objectives, "c1_obj_2", "m1", true)
	assert_false(MissionRules.attempt_extraction(objectives, "m1", true))
	MissionRules.complete_objective(objectives, "c1_obj_3", "m1", true)
	assert_true(MissionRules.attempt_extraction(objectives, "m1", true))


func test_determine_end_state() -> void:
	var a := MercenaryData.new("a")
	a.state = "extracted"
	var b := MercenaryData.new("b")
	b.state = "extracted"
	assert_eq(MissionRules.determine_end_state([a, b]), "completed")
	b.state = "dead"
	assert_eq(MissionRules.determine_end_state([a, b]), "partial")
	a.state = "dead"
	assert_eq(MissionRules.determine_end_state([a, b]), "all_dead")


func test_contract_reward_multiplier() -> void:
	assert_in_delta(ContractRules.reward_multiplier_for_level(1), 1.0, 0.001)
	assert_in_delta(ContractRules.reward_multiplier_for_level(3), 1.2, 0.001)
	assert_in_delta(ContractRules.reward_multiplier_for_level(99), 1.5, 0.001)


func test_generate_offering_count_and_hidden() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var options := ContractRules.generate_offering(2, rng, "wwii", -1)
	assert_true(options.size() >= 2 and options.size() <= 3)
	for opt in options:
		assert_true(opt.difficulty_hidden)
		assert_true(opt.reward_hidden)
		assert_in_delta(opt.reward_multiplier, 1.1, 0.001)
