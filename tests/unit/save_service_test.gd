extends "res://tests/framework/test_case.gd"

## Save/load roundtrip tests for the Godot runtime save service.


const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const MercenaryDataScript = preload("res://game/src/rules/mercenary_data.gd")

var _save_path := "user://test_save.json"
var _journal_path := "user://test_journal.json"
var _service = null


func before_each() -> void:
	_cleanup()
	_service = SaveServiceScript.new(_save_path, _journal_path)


func after_each() -> void:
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
		if not dir.current_is_dir() and name.begins_with("test_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_load_missing_returns_default_profile() -> void:
	var profile: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(profile))
	assert_eq(int(profile["version"]), 2)
	assert_true(profile.has("profile"))
	assert_eq(int(profile["profile"]["version"]), 2)
	assert_eq(profile["profile"]["era_pref"], "wwii")


func test_save_and_load_roundtrip_preserves_roster() -> void:
	var profile: Dictionary = _service.default_profile()
	var merc := MercenaryDataScript.new("merc-1", "marksman", "rare", 3)
	merc.xp = 120
	merc.health = 80
	merc.state = "active"
	merc.equipment = ["rifle_m24"]
	profile["profile"]["roster"] = [merc.to_dict()]
	profile["last_result"] = "completed"
	var ok: bool = _service.save_profile(profile)
	assert_true(ok)

	var loaded: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(loaded))
	assert_eq(str(loaded["last_result"]), "completed")
	var roster: Array = loaded["profile"]["roster"]
	assert_eq(roster.size(), 1)
	var loaded_merc := MercenaryDataScript.from_dict(roster[0])
	assert_eq(loaded_merc.merc_uuid, "merc-1")
	assert_eq(loaded_merc.class_type, "marksman")
	assert_eq(loaded_merc.rarity, "rare")
	assert_eq(loaded_merc.level, 3)
	assert_eq(loaded_merc.xp, 120)
	assert_eq(loaded_merc.health, 80)
	assert_eq(loaded_merc.equipment.size(), 1)
	assert_eq(loaded_merc.equipment[0], "rifle_m24")


func test_load_invalid_json_falls_back_to_default() -> void:
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	assert_is_not_null(file)
	file.store_string("{not json")
	file.close()
	var loaded: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(loaded))
	assert_eq(int(loaded["version"]), 2)
