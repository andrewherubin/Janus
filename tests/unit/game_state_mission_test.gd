extends "res://tests/framework/test_case.gd"

## GameState mission flow tests.

const GameStateScript = preload("res://game/src/app/game_state.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const ContractDataScript = preload("res://game/src/rules/contract_data.gd")

var _save_path := "user://test_gamestate_mission_save.json"
var _journal_path := "user://test_gamestate_mission_journal.json"
var _state = null


func before_each() -> void:
	_cleanup()
	_state = GameStateScript.new()
	_state.save_service = SaveServiceScript.new(_save_path, _journal_path)
	_state.load_profile_state()
	_state.ensure_starter_roster()
	_state.save()


func after_each() -> void:
	if _state != null:
		_state.free()
		_state = null
	_cleanup()


func _cleanup() -> void:
	_remove_if_exists(_save_path)
	_remove_if_exists(_save_path + ".tmp")
	_remove_if_exists(_journal_path)
	_remove_if_exists(_journal_path + ".tmp")


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _complete_all_objectives() -> void:
	for obj in _state.objectives:
		assert_true(_state.complete_objective(obj.id))


func test_start_mission_sets_objectives_and_journal() -> void:
	var contract = ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth")
	_state.start_mission(contract)
	assert_true(_state.mission_started)
	assert_greater_equal(_state.objectives.size(), MissionRules.MIN_OBJECTIVES)
	assert_eq(_state.objectives[0].kind, "clear")
	assert_eq(_state.objectives[_state.objectives.size() - 1].kind, "extract")
	var has_optional := false
	for obj in _state.objectives:
		if obj.optional:
			has_optional = true
	assert_true(has_optional, "mission objectives should preserve optional side objectives")
	var entries: Array = _state.save_service.load_journal_entries()
	assert_true(entries.size() >= 1)
	var last_entry: Dictionary = entries[entries.size() - 1]
	assert_eq(str(last_entry.get("event", "")), "deploy")
	var deploy_data: Dictionary = last_entry.get("data", {})
	assert_eq(str(deploy_data.get("era", "")), "ww1")
	assert_eq(str(deploy_data.get("player_side", "")), "british_commonwealth")
	assert_eq(str(deploy_data.get("mission_id", "")), "ww1_over_the_top")


func test_extract_all_completes_when_all_objectives_done() -> void:
	var contract = ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth")
	_state.start_mission(contract)
	_complete_all_objectives()
	assert_true(_state.can_extract())
	var result: String = _state.extract_all()
	assert_eq(result, "completed")
	assert_false(_state.mission_started)
	assert_eq(_state.roster.size(), 1)
	assert_eq(int(_state.roster[0].xp), 120)
	assert_eq(int(_state.roster[0].level), 2)
	assert_eq(_state.player_xp, 60)
	assert_eq(_state.player_level, 1)
	var summary: Dictionary = _state.last_reward_summary
	assert_eq(str(summary.get("outcome", "")), "completed")
	assert_true(bool(summary.get("rewarded", false)))
	assert_eq(int(summary.get("total_merc_xp", 0)), 120)
	assert_eq(int(summary.get("total_player_xp", 0)), 60)
	var entries: Array = _state.save_service.load_journal_entries()
	var last: Dictionary = entries[entries.size() - 1]
	var last_data: Dictionary = last.get("data", {})
	var rewards: Dictionary = last_data.get("rewards", {})
	assert_eq(int(rewards.get("total_merc_xp", 0)), 120)
	assert_eq(int(rewards.get("total_player_xp", 0)), 60)
	var persisted: Dictionary = _state.save_service.load_profile()
	var persisted_profile: Dictionary = persisted.get("profile", {})
	assert_eq(int(persisted_profile.get("player_xp", -1)), 60)
	assert_eq(int(persisted_profile.get("player_level", -1)), 1)
	var persisted_summary: Dictionary = persisted.get("last_reward_summary", {})
	assert_eq(int(persisted_summary.get("total_merc_xp", 0)), 120)
	var persisted_roster: Array = persisted_profile.get("roster", [])
	assert_eq(persisted_roster.size(), 1)
	var persisted_merc: Dictionary = persisted_roster[0]
	assert_true(persisted_merc.has("unlocked_specializations"))


func test_extract_all_is_idempotent_and_reload_does_not_regrant() -> void:
	var contract = ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth")
	_state.start_mission(contract)
	_complete_all_objectives()
	assert_eq(_state.extract_all(), "completed")
	var xp_after: int = _state.roster[0].xp
	var level_after: int = _state.roster[0].level
	var player_xp_after: int = _state.player_xp
	var player_level_after: int = _state.player_level
	var journal_count: int = _state.save_service.load_journal_entries().size()

	assert_eq(_state.extract_all(), "completed")
	assert_eq(_state.roster[0].xp, xp_after)
	assert_eq(_state.roster[0].level, level_after)
	assert_eq(_state.player_xp, player_xp_after)
	assert_eq(_state.player_level, player_level_after)
	assert_eq(_state.save_service.load_journal_entries().size(), journal_count)

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.last_result, "completed")
	assert_eq(reloaded.player_xp, player_xp_after)
	assert_eq(reloaded.player_level, player_level_after)
	assert_eq(int((reloaded.last_reward_summary as Dictionary).get("total_player_xp", 0)), 60)
	assert_eq(reloaded.extract_all(), "completed")
	assert_eq(reloaded.roster[0].xp, xp_after)
	assert_eq(reloaded.player_xp, player_xp_after)
	assert_eq(reloaded.save_service.load_journal_entries().size(), journal_count)
	reloaded.free()


func test_start_mission_and_recruit_clear_last_reward_summary() -> void:
	var contract = ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth")
	_state.start_mission(contract)
	_complete_all_objectives()
	assert_eq(_state.extract_all(), "completed")
	assert_false(_state.last_reward_summary.is_empty())
	_state.start_mission(contract)
	assert_true(_state.last_reward_summary.is_empty())
	assert_false(_state.mission_reward_claimed)
	_complete_all_objectives()
	assert_eq(_state.extract_all(), "completed")
	assert_false(_state.last_reward_summary.is_empty())
	var recruited: MercenaryData = _state.recruit_merc("marksman", 55)
	assert_is_not_null(recruited)
	assert_true(_state.last_reward_summary.is_empty())
	var persisted: Dictionary = _state.save_service.load_profile()
	assert_true((persisted.get("last_reward_summary", {}) as Dictionary).is_empty())


func test_hard_contract_scales_rewards_and_unlocks_specialization() -> void:
	_state.roster[0].class_type = "vanguard"
	_state.roster[0].level = 4
	_state.roster[0].xp = 700
	var contract = ContractDataScript.new("hard_contract", "ww1", true, 1.1, "ww1_over_the_top", "german_empire")
	_state.start_mission(contract)
	_complete_all_objectives()
	assert_eq(_state.extract_all(), "completed")
	var merc: MercenaryData = _state.roster[0]
	assert_eq(merc.level, 5)
	assert_eq(merc.xp, 865)
	assert_eq(_state.player_xp, 82)
	assert_eq(_state.player_level, 1)
	var summary: Dictionary = _state.last_reward_summary
	assert_eq(int(summary.get("merc_base_xp", 0)), 165)
	assert_eq(int(summary.get("total_merc_xp", 0)), 165)
	var merc_entries: Array = summary.get("mercenaries", [])
	var entry: Dictionary = merc_entries[0]
	assert_true(bool(entry.get("leveled_up", false)))
	assert_eq(int(entry.get("level_after", 0)), 5)
	var newly: Array = entry.get("newly_unlocked_specializations", [])
	assert_true(newly.has("shield_mastery"))
	var persisted: Dictionary = _state.save_service.load_profile()
	var persisted_merc: Dictionary = ((persisted["profile"]["roster"] as Array)[0] as Dictionary)
	var persisted_unlocks: Array = persisted_merc.get("unlocked_specializations", [])
	assert_true(persisted_unlocks.has("shield_mastery"))


func test_partial_extraction_rewards_only_extracted_survivors() -> void:
	_state.recruit_merc("marksman", 55)
	_state.recruit_merc("support", 56)
	var roster_ids: Array[String] = []
	for merc in _state.roster:
		roster_ids.append(merc.merc_uuid)
	var contract = ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth")
	_state.start_mission(contract)
	_complete_all_objectives()
	# Only the first merc finishes extraction; second is alive but left behind, third dies.
	for obj in _state.objectives:
		obj.completed_mercs.clear()
		obj.mark_completed(roster_ids[0])
	_state.roster[1].state = "active"
	_state.roster[2].state = "dead"
	var result: String = _state.extract_all()
	assert_eq(result, "partial")
	assert_eq(_state.roster.size(), 2)
	var summary: Dictionary = _state.last_reward_summary
	assert_eq(int(summary.get("extracted_count", 0)), 1)
	assert_eq(int(summary.get("eligible_survivor_count", 0)), 2)
	assert_eq(int(summary.get("merc_base_xp", 0)), 60)
	assert_eq(int(summary.get("total_merc_xp", 0)), 60)
	assert_eq(int(summary.get("total_player_xp", 0)), 15)
	assert_eq(_state.roster[0].xp, 60)
	assert_eq(_state.roster[1].xp, 0)
	assert_eq(_state.player_xp, 15)
	var entries: Array = summary.get("mercenaries", [])
	assert_eq(entries.size(), 3)
	assert_eq(str((entries[0] as Dictionary).get("uuid", "")), roster_ids[0])
	assert_eq(int((entries[0] as Dictionary).get("xp_gained", 0)), 60)
	assert_eq(int((entries[1] as Dictionary).get("xp_gained", -1)), 0)
	assert_eq(int((entries[2] as Dictionary).get("xp_gained", -1)), 0)
	var dead_entry: Dictionary = entries[2]
	assert_eq(str(dead_entry.get("state", "")), "dead")


func test_fail_and_abort_never_grant_xp_or_levels() -> void:
	var contract = ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth")
	_state.start_mission(contract)
	_complete_all_objectives()
	var aborted: String = _state.abort_mission()
	assert_eq(aborted, "aborted")
	assert_eq(_state.roster[0].xp, 0)
	assert_eq(_state.roster[0].level, 1)
	assert_eq(_state.player_xp, 0)
	assert_eq(_state.player_level, 1)
	var abort_summary: Dictionary = _state.last_reward_summary
	assert_eq(str(abort_summary.get("outcome", "")), "aborted")
	assert_false(bool(abort_summary.get("rewarded", true)))
	assert_eq(int(abort_summary.get("total_merc_xp", -1)), 0)
	assert_eq(int(abort_summary.get("total_player_xp", -1)), 0)
	var abort_entries: Array = _state.save_service.load_journal_entries()
	var abort_last: Dictionary = abort_entries[abort_entries.size() - 1]
	var abort_rewards: Dictionary = (abort_last.get("data", {}) as Dictionary).get("rewards", {})
	assert_eq(int(abort_rewards.get("total_player_xp", -1)), 0)

	var survivor: MercenaryData = _state.recruit_merc("marksman", 77)
	assert_is_not_null(survivor)
	_state.start_mission(contract)
	_state.roster[0].state = "dead"
	var result: String = _state.fail_mission()
	assert_eq(result, "failed")
	assert_eq(_state.roster.size(), 1)
	assert_eq(_state.roster[0].xp, 0)
	assert_eq(_state.roster[0].level, 1)
	assert_eq(_state.player_xp, 0)
	var fail_summary: Dictionary = _state.last_reward_summary
	assert_eq(str(fail_summary.get("outcome", "")), "failed")
	assert_false(bool(fail_summary.get("rewarded", true)))
	assert_eq(int(fail_summary.get("total_merc_xp", -1)), 0)
	assert_eq(int(fail_summary.get("total_player_xp", -1)), 0)
	var fail_entries: Array = _state.save_service.load_journal_entries()
	var fail_last: Dictionary = fail_entries[fail_entries.size() - 1]
	var fail_rewards: Dictionary = (fail_last.get("data", {}) as Dictionary).get("rewards", {})
	assert_eq(int(fail_rewards.get("total_merc_xp", -1)), 0)
	assert_eq(int(fail_rewards.get("total_player_xp", -1)), 0)


func test_all_dead_failure_reports_all_dead_and_zero_rewards() -> void:
	_state.start_mission(ContractDataScript.new("ww1_over_the_top", "ww1", false, 1.0, "ww1_over_the_top", "british_commonwealth"))
	_state.roster[0].state = "dead"
	assert_eq(_state.fail_mission(), "all_dead")
	assert_eq(_state.roster.size(), 0)
	assert_eq(_state.player_xp, 0)
	var summary: Dictionary = _state.last_reward_summary
	assert_eq(str(summary.get("outcome", "")), "all_dead")
	assert_eq(int(summary.get("total_player_xp", -1)), 0)
