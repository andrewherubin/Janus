extends "res://tests/framework/test_case.gd"

## Parity tests for GDScript mission/contract rules.


func test_default_objectives_and_sequence() -> void:
	var objectives := MissionRules.default_objectives("c1")
	assert_eq(objectives.size(), MissionRules.LEGACY_FALLBACK_OBJECTIVES)
	assert_eq(objectives[0].id, "c1_obj_1")
	assert_eq(objectives[0].kind, "capture")
	assert_eq(objectives[1].kind, "extract")
	assert_true(MissionRules.MIN_OBJECTIVES >= 4)
	assert_true(MissionRules.MAX_OBJECTIVES >= MissionRules.MIN_OBJECTIVES)
	for kind in ["capture", "secure", "clear", "destroy", "recon", "retrieve", "defend", "extract"]:
		assert_true(MissionRules.SUPPORTED_KINDS.has(kind), "mission rules should support %s" % kind)


func test_optional_side_objective_and_required_extraction() -> void:
	var objectives: Array[ObjectiveData] = [
		ObjectiveData.new("clear", "clear", "Clear checkpoint"),
		ObjectiveData.new("intel", "retrieve", "Optional intel", true),
		ObjectiveData.new("defend", "defend", "Hold the post"),
		ObjectiveData.new("capture", "capture", "Seize the post"),
		ObjectiveData.new("extract", "extract", "Reach extraction"),
	]
	assert_eq(objectives.size(), 5)
	assert_false(MissionRules.complete_objective(objectives, "capture", "m1", true), "required sequence cannot skip ahead")
	assert_true(MissionRules.complete_objective(objectives, "intel", "m1", true), "optional side objectives may be completed out of order")
	assert_false(MissionRules.attempt_extraction(objectives, "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "clear", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "defend", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "capture", "m1", true))
	assert_false(MissionRules.attempt_extraction(objectives, "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "extract", "m1", true))
	assert_true(MissionRules.attempt_extraction(objectives, "m1", true))
	assert_true(MissionRules.merc_completed_required(objectives, "m1"))
	var objectives_without_optional: Array[ObjectiveData] = [
		ObjectiveData.new("clear", "clear"),
		ObjectiveData.new("intel", "retrieve", "", true),
		ObjectiveData.new("extract", "extract"),
	]
	assert_true(MissionRules.complete_objective(objectives_without_optional, "clear", "m1", true))
	assert_true(MissionRules.complete_objective(objectives_without_optional, "extract", "m1", true))
	assert_true(MissionRules.attempt_extraction(objectives_without_optional, "m1", true), "optional objective is not required for extraction")
	assert_false(MissionRules.merc_completed_all(objectives_without_optional, "m1"))


func test_complete_objective_requires_sequence() -> void:
	var objectives := MissionRules.default_objectives("c1")
	assert_false(MissionRules.complete_objective(objectives, "c1_obj_2", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "c1_obj_1", "m1", true))
	assert_true(MissionRules.complete_objective(objectives, "c1_obj_2", "m1", true))
	assert_true(MissionRules.merc_completed_all(objectives, "m1"))


func test_extraction_requires_all_objectives() -> void:
	var objectives := MissionRules.default_objectives("c1")
	assert_false(MissionRules.attempt_extraction(objectives, "m1", true))
	MissionRules.complete_objective(objectives, "c1_obj_1", "m1", true)
	assert_false(MissionRules.attempt_extraction(objectives, "m1", true))
	MissionRules.complete_objective(objectives, "c1_obj_2", "m1", true)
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
