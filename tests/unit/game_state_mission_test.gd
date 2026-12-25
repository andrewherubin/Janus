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


func test_start_mission_sets_objectives_and_journal() -> void:
	var contract = ContractDataScript.new("contract_1", "wwii", false, 1.0)
	_state.start_mission(contract)
	assert_true(_state.mission_started)
	assert_eq(_state.objectives.size(), 3)
	var entries: Array = _state.save_service.load_journal_entries()
	assert_true(entries.size() >= 1)
	assert_eq(str(entries[entries.size() - 1].get("event", "")), "deploy")


func test_extract_all_completes_when_all_objectives_done() -> void:
	var contract = ContractDataScript.new("contract_1", "wwii", false, 1.0)
	_state.start_mission(contract)
	for obj in _state.objectives:
		assert_true(_state.complete_objective(obj.id))
	assert_true(_state.can_extract())
	var result: String = _state.extract_all()
	assert_eq(result, "completed")
	assert_false(_state.mission_started)
	assert_eq(_state.roster.size(), 1)
	assert_eq(int(_state.roster[0].xp), 120)

func test_abort_mission_records_journal_and_clears_active() -> void:
	var contract = ContractDataScript.new("contract_1", "wwii", false, 1.0)
	_state.start_mission(contract)
	var result: String = _state.abort_mission()
	assert_eq(result, "aborted")
	assert_false(_state.mission_started)
	var entries: Array = _state.save_service.load_journal_entries()
	assert_eq(str(entries[entries.size() - 1].get("event", "")), "abort")


func test_cannot_complete_objective_out_of_order() -> void:
	var contract = ContractDataScript.new("contract_1", "wwii", false, 1.0)
	_state.start_mission(contract)
	# second objective should fail before first is completed
	var second_id: String = str(_state.objectives[1].id)
	assert_false(_state.complete_objective(second_id))
