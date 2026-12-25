extends "res://tests/framework/test_case.gd"

## GameState persistence/flow tests.

const GameStateScript = preload("res://game/src/app/game_state.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")

var _save_path := "user://test_gamestate_save.json"
var _journal_path := "user://test_gamestate_journal.json"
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
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("test_gamestate_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_fresh_profile_gets_starter_roster() -> void:
	assert_eq(_state.roster.size(), 1)
	assert_eq(_state.roster[0].state, "active")


func test_recruit_saves_and_persists() -> void:
	var merc = _state.recruit_merc()
	assert_true(merc != null)
	assert_eq(_state.roster.size(), 2)

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.roster.size(), 2)
	reloaded.free()


func test_fail_mission_applies_permadeath_and_journal() -> void:
	_state.roster[0].state = "dead"
	var result: String = _state.fail_mission()
	assert_eq(result, "all_dead")
	assert_eq(_state.roster.size(), 0)

	var entries: Array = _state.save_service.load_journal_entries()
	assert_true(entries.size() >= 1)
	var last: Dictionary = entries[entries.size() - 1]
	assert_eq(str(last.get("event", "")), "failed")
