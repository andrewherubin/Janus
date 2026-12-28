extends "res://tests/framework/test_case.gd"

## SaveService v4 (`janus-company-v1`) tests: fresh profile, validation,
## atomic saves, backup rotation/recovery, v3 hard reset (no migration) and
## local journal cleanup.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const SAVE_PATH := "user://test_save.json"
const JOURNAL_PATH := "user://test_journal.json"
var _service = null


func before_each() -> void:
	_cleanup()
	_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)


func after_each() -> void:
	_cleanup()


func _cleanup() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH, JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_save.json.bak."):
			names.append("user://" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for backup in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))


func _write_file(path: String, text_value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_is_not_null(file)
	file.store_string(text_value)
	file.close()


func test_missing_save_returns_fresh_v4_company_profile() -> void:
	var profile: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(profile))
	assert_eq(_service.validation_error(profile), "")
	assert_eq(int(profile.get("version", 0)), 4)
	assert_eq(str(profile.get("schema", "")), "janus-company-v1")
	assert_eq(str(profile.get("active_era_id", "")), "ww1")
	var company: Dictionary = profile["company"] as Dictionary
	assert_eq((company.get("roster", []) as Array).size(), 1)
	assert_eq(((company.get("intake", {}) as Dictionary).get("candidates", []) as Array).size(), 3)
	assert_eq(int((company.get("ledger", {}) as Dictionary).get("funds", 0)), 120)
	assert_eq(str(_service.last_load_status.get("source", "")), "fresh")
	assert_eq(int((profile.get("eras", {}) as Dictionary).size()), 1)


func test_save_load_roundtrip_preserves_company_records_and_creates_backups() -> void:
	var profile: Dictionary = _service.default_profile()
	(profile["company"] as Dictionary)["cycle"] = 3
	((profile["company"] as Dictionary)["ledger"] as Dictionary)["funds"] = 77
	assert_true(_service.save_profile(profile))
	var loaded: Dictionary = _service.load_profile()
	assert_eq(int((loaded["company"] as Dictionary).get("cycle", -1)), 3)
	assert_eq(int(((loaded["company"] as Dictionary)["ledger"] as Dictionary).get("funds", -1)), 77)
	assert_eq(str(_service.last_load_status.get("source", "")), "loaded")
	# change -> backup
	var before_backups: int = _service.list_backups().size()
	((loaded["company"] as Dictionary)["ledger"] as Dictionary)["funds"] = 88
	assert_true(_service.save_profile(loaded))
	assert_eq(_service.list_backups().size(), before_backups + 1)
	# corrupt save recovers from latest valid v4 backup
	_write_file(SAVE_PATH, "{not valid json")
	var recovered: Dictionary = _service.load_profile()
	assert_eq(str(_service.last_load_status.get("source", "")), "backup_recovered")
	assert_eq(int(((recovered["company"] as Dictionary)["ledger"] as Dictionary).get("funds", -1)), 77)
	assert_eq(_service.recover_from_backup().get("version", 0), 4)


func test_validation_rejects_legacy_and_malformed_profiles() -> void:
	var valid: Dictionary = _service.default_profile()
	assert_true(_service.validate_profile(valid))
	assert_false(_service.validate_profile("not a profile"))
	assert_false(_service.validate_profile({"version": 3}))
	var legacy_fields: Array = [
		func(p: Dictionary) -> void: (p["company"] as Dictionary)["player_xp"] = 10,
		func(p: Dictionary) -> void: (p["company"] as Dictionary)["rarity"] = "rare",
		func(p: Dictionary) -> void: ((p["company"] as Dictionary)["roster"] as Array)[0]["level"] = 4,
		func(p: Dictionary) -> void: ((p["company"] as Dictionary)["roster"] as Array)[0]["equipment"] = ["smle"],
		func(p: Dictionary) -> void: ((p["company"] as Dictionary)["roster"] as Array)[0]["kit"]["items"] = ["smle_no1_mk3"],
		func(p: Dictionary) -> void: p["profile"] = {"era_pref": "ww1"},
		func(p: Dictionary) -> void: p["active_era_id"] = "missing",
	]
	for mutation in legacy_fields:
		var broken: Dictionary = valid.duplicate(true)
		(mutation as Callable).call(broken)
		assert_false(_service.validate_profile(broken), "invalid profile should be rejected")
		assert_true(_service.validation_error(broken) != "")
	# save refuses invalid profile
	assert_false(_service.save_profile({"bad": 1}))
	var bad_write: Dictionary = valid.duplicate(true)
	((bad_write["company"] as Dictionary)["ledger"] as Dictionary)["funds"] = -5
	assert_false(_service.save_profile(bad_write))


func test_v3_profile_hard_resets_to_fresh_v4_and_clears_backups_and_journal() -> void:
	var v3 := {
		"version": 3,
		"profile": {
			"id": "old", "version": 3, "era_pref": "ww1", "roster": [],
			"player_xp": 300, "player_level": 4,
		},
		"deployment_journal": {"entries": [{"event": "extract"}]},
		"settings": {"difficulty": "normal", "sound_enabled": true},
	}
	_write_file(SAVE_PATH, JSON.stringify(v3))
	_write_file(SAVE_PATH + ".bak.20260101000000000000", JSON.stringify(v3))
	_write_file(JOURNAL_PATH, JSON.stringify([{"event": "old"}]))
	var fresh: Dictionary = _service.load_profile()
	assert_eq(int(fresh.get("version", 0)), 4)
	assert_eq(str(fresh.get("schema", "")), "janus-company-v1")
	assert_eq(str(_service.last_load_status.get("source", "")), "hard_reset_v4")
	assert_eq(_service.list_backups().size(), 0, "legacy backups must be cleared")
	assert_false(FileAccess.file_exists(JOURNAL_PATH), "legacy journal must be cleared")
	assert_eq((((fresh["company"] as Dictionary)["roster"] as Array)[0] as Dictionary).get("recruit_tier", ""), "founder")


func test_delete_all_archive_journal_status_and_save_errors() -> void:
	var profile: Dictionary = _service.default_profile()
	assert_true(_service.save_profile(profile))
	(profile["company"] as Dictionary)["cycle"] = 1
	assert_true(_service.save_profile(profile))
	assert_eq(_service.list_backups().size(), 1)
	var status: Dictionary = _service.save_status()
	assert_eq(str(status.get("save_path", "")), SAVE_PATH)
	assert_true(bool(status.get("save_exists", false)))
	assert_eq(int(status.get("backup_count", 0)), 1)
	assert_true(str(status.get("latest_backup_absolute", "")) != "")
	assert_false(_service.archive_current_save().is_empty())
	assert_true(_service.save_journal_entries([{"event": "deploy"}]))
	assert_eq(_service.load_journal_entries().size(), 1)
	assert_true(_service.save_journal_entries([]))
	assert_eq(_service.load_journal_entries().size(), 0)
	assert_true(SaveServiceScript.monotonic_backup_stamp(10, 10) == 11)
	assert_true(SaveServiceScript.monotonic_backup_stamp(50, 10) == 50)
	assert_true(_service.delete_all() >= 2)
	assert_false(FileAccess.file_exists(SAVE_PATH))
	assert_false(FileAccess.file_exists(JOURNAL_PATH))
	assert_eq(_service.list_backups().size(), 0)
	assert_true(_service.recover_from_backup().is_empty())
	# invalid current save and no backup falls back to fresh default
	_write_file(SAVE_PATH, "[]")
	var fallback: Dictionary = _service.load_profile()
	assert_eq(str(_service.last_load_status.get("source", "")), "default")
	assert_eq(int(fallback.get("version", 0)), 4)
	# unreadable path: invalid tmp still handled; custom service paths
	var alt := SaveServiceScript.new("user://test_save_alt.json", "user://test_journal_alt.json")
	assert_true(alt.validate_profile(alt.default_profile()))
	for path in ["user://test_save_alt.json", "user://test_journal_alt.json", "user://test_save_alt.json.tmp", "user://test_journal_alt.json.tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
