class_name SaveService
extends RefCounted

## Local save/load for the Godot runtime.
## Uses a schema compatible with the Python save service (version 2).

const SCHEMA_VERSION := 2
const DEFAULT_SAVE_FILE := "user://save.json"
const DEFAULT_JOURNAL_FILE := "user://journal.json"

var save_path: String = DEFAULT_SAVE_FILE
var journal_path: String = DEFAULT_JOURNAL_FILE
var backup_prefix: String = "user://save.bak."


func _init(p_save_path: String = DEFAULT_SAVE_FILE, p_journal_path: String = DEFAULT_JOURNAL_FILE) -> void:
	save_path = p_save_path
	journal_path = p_journal_path
	backup_prefix = save_path + ".bak."


func default_profile() -> Dictionary:
	return {
		"version": SCHEMA_VERSION,
		"profile": {
			"id": _new_profile_id(),
			"version": SCHEMA_VERSION,
			"era_pref": "wwii",
			"roster": [],
			"player_xp": 0,
			"player_level": 1,
		},
		"deployment_journal": {"entries": []},
		"settings": {"difficulty": "normal", "sound_enabled": true, "fullscreen": true, "mouse_sensitivity": 1.0},
	}


func load_profile() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return default_profile()
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return _recover_or_default("Janus: could not open save file")
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = _parse_json(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _recover_or_default("Janus: save file invalid JSON/object")
	var data: Dictionary = parsed
	if not validate_profile(data):
		return _recover_or_default("Janus: save file failed validation")
	return data


func save_profile(profile: Dictionary) -> bool:
	if not validate_profile(profile):
		push_error("Janus: refusing to save invalid profile")
		return false
	var json_text := JSON.stringify(profile, "  ", true)
	var tmp_path := save_path + ".tmp"
	if FileAccess.file_exists(save_path):
		var old_file := FileAccess.open(save_path, FileAccess.READ)
		var old_text := old_file.get_as_text() if old_file != null else ""
		if old_file != null:
			old_file.close()
		if old_text != json_text:
			_write_backup(old_text)
	var tmp_file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		push_error("Janus: could not open temp save file for writing")
		return false
	tmp_file.store_string(json_text)
	tmp_file.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_save := ProjectSettings.globalize_path(save_path)
	var err := DirAccess.rename_absolute(abs_tmp, abs_save)
	if err != OK:
		# Fallback: direct write if rename fails.
		var direct := FileAccess.open(save_path, FileAccess.WRITE)
		if direct == null:
			push_error("Janus: failed to finalize save")
			return false
		direct.store_string(json_text)
		direct.close()
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
	return true


func validate_profile(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var dict: Dictionary = data
	for field in ["version", "profile", "deployment_journal", "settings"]:
		if not dict.has(field):
			return false
	if typeof(dict.get("profile")) != TYPE_DICTIONARY:
		return false
	return true


func recover_from_backup() -> Dictionary:
	var dir := DirAccess.open("user://")
	if dir == null:
		return {}
	var candidates: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("save.bak."):
			candidates.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	candidates.sort()
	candidates.reverse()
	for path in candidates:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = _parse_json(file.get_as_text())
		file.close()
		if validate_profile(parsed):
			return parsed
	return {}


func load_journal_entries() -> Array:
	if not FileAccess.file_exists(journal_path):
		return []
	var file := FileAccess.open(journal_path, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = _parse_json(file.get_as_text())
	file.close()
	if typeof(parsed) == TYPE_ARRAY:
		return parsed
	return []


func save_journal_entries(entries: Array) -> bool:
	var tmp_path := journal_path + ".tmp"
	var tmp_file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		return false
	tmp_file.store_string(JSON.stringify(entries, "  ", true))
	tmp_file.close()
	var err := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(tmp_path),
		ProjectSettings.globalize_path(journal_path),
	)
	if err != OK:
		var direct := FileAccess.open(journal_path, FileAccess.WRITE)
		if direct == null:
			return false
		direct.store_string(JSON.stringify(entries, "  ", true))
		direct.close()
	return true


func _write_backup(old_text: String) -> void:
	var stamp := str(Time.get_unix_time_from_system()).replace(".", "") + str(Time.get_ticks_msec())
	var backup_path := backup_prefix + stamp
	var backup_file := FileAccess.open(backup_path, FileAccess.WRITE)
	if backup_file == null:
		return
	backup_file.store_string(old_text)
	backup_file.close()


func _recover_or_default(reason: String) -> Dictionary:
	var recovered := recover_from_backup()
	if not recovered.is_empty():
		print(reason + ", recovered from backup")
		return recovered
	print(reason + ", using default profile")
	return default_profile()


func _parse_json(text: String) -> Variant:
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		return null
	return json.data


func _new_profile_id() -> String:
	return "profile-%s-%s" % [str(Time.get_unix_time_from_system()), str(randi())]
