extends "res://tests/framework/test_case.gd"

## Save/load roundtrip and v3 hard-reset tests for the Godot runtime save service.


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


func test_load_missing_returns_default_v3_profile() -> void:
	var profile: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(profile))
	assert_eq(int(profile["version"]), 3)
	assert_true(profile.has("profile"))
	assert_eq(int(profile["profile"]["version"]), 3)
	assert_eq(profile["profile"]["era_pref"], "ww1")
	assert_eq(int(profile["profile"]["player_xp"]), 0)
	assert_eq(int(profile["profile"]["player_level"]), 1)


func test_roundtrip_preserves_player_progress_and_reward_summary() -> void:
	var profile: Dictionary = _service.default_profile()
	profile["profile"]["player_xp"] = 180
	profile["profile"]["player_level"] = 2
	profile["last_reward_summary"] = {"outcome": "partial", "total_player_xp": 15}
	profile["mission_reward_claimed"] = true
	assert_true(_service.save_profile(profile))
	var loaded: Dictionary = _service.load_profile()
	assert_eq(int(loaded["profile"]["player_xp"]), 180)
	assert_eq(int(loaded["profile"]["player_level"]), 2)
	assert_eq(int((loaded["last_reward_summary"] as Dictionary).get("total_player_xp", -1)), 15)
	assert_true(bool(loaded.get("mission_reward_claimed", false)))


func test_save_and_load_roundtrip_preserves_roster() -> void:
	var profile: Dictionary = _service.default_profile()
	var merc := MercenaryDataScript.new("merc-1", "marksman", "rare", 3)
	merc.xp = 120
	merc.health = 80
	merc.state = "active"
	merc.equipment = ["smle_no1_mk3"]
	merc.name = "Ada Falk"
	merc.callsign = "Ghost"
	merc.origin = "scottish_highlander"
	merc.background = "Raised in the glens; steady with a rifle and stubborn in the line."
	merc.skin_tone = "fair"
	merc.uniform_palette = "khaki"
	merc.helmet_variant = "brodie_netted"
	merc.gear_variant = "binoculars"
	merc.model_variant = "sniper_1916"
	merc.origin_era = "ww1"
	profile["profile"]["roster"] = [merc.to_dict()]
	profile["profile"]["active_merc_uuid"] = "merc-1"
	profile["last_result"] = "completed"
	var ok: bool = _service.save_profile(profile)
	assert_true(ok)

	var loaded: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(loaded))
	assert_eq(str(loaded["last_result"]), "completed")
	assert_eq(str(loaded["profile"]["active_merc_uuid"]), "merc-1")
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
	assert_eq(loaded_merc.equipment[0], "smle_no1_mk3")
	assert_eq(loaded_merc.name, "Ada Falk")
	assert_eq(loaded_merc.callsign, "Ghost")
	assert_eq(loaded_merc.origin, "scottish_highlander")
	assert_eq(loaded_merc.skin_tone, "fair")
	assert_eq(loaded_merc.uniform_palette, "khaki")
	assert_eq(loaded_merc.helmet_variant, "brodie_netted")
	assert_eq(loaded_merc.gear_variant, "binoculars")
	assert_eq(loaded_merc.model_variant, "sniper_1916")
	assert_eq(loaded_merc.origin_era, "ww1")
	assert_eq(loaded_merc.display_name(), "Ada Falk \"Ghost\"")


func test_legacy_v3_roster_entry_without_identity_loads_and_migrates() -> void:
	var profile: Dictionary = _service.default_profile()
	profile["profile"]["starter_created"] = true
	profile["profile"]["roster"] = [{
		"uuid": "legacy-merc-7",
		"class_type": "support",
		"rarity": "common",
		"level": 2,
		"xp": 100,
		"max_health": 100,
		"health": 100,
		"bleed_timer": 0.0,
		"state": "active",
		"equipment": [],
	}]
	assert_true(_service.save_profile(profile))
	var loaded: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(loaded))
	assert_eq(int(loaded["version"]), 3)
	var migrated := MercenaryDataScript.from_dict(loaded["profile"]["roster"][0])
	assert_true(IdentityRules.has_complete_identity(migrated))
	assert_eq(migrated.model_variant, "signaller_1916")
	assert_false(migrated.name.is_empty())
	assert_false(migrated.callsign.is_empty())
	var migrated_again := MercenaryDataScript.from_dict(loaded["profile"]["roster"][0])
	assert_eq(migrated.name, migrated_again.name)
	assert_eq(migrated.callsign, migrated_again.callsign)
	loaded["profile"]["roster"] = [migrated.to_dict()]
	assert_true(_service.save_profile(loaded))
	var reloaded: Dictionary = _service.load_profile()
	assert_eq(reloaded["profile"]["roster"][0]["callsign"], migrated.callsign)
	assert_eq(reloaded["profile"]["roster"][0]["skin_tone"], migrated.skin_tone)


func test_v2_profile_hard_resets_to_fresh_v3_and_clears_v2_backups_and_journal() -> void:
	var v2 := {
		"version": 2,
		"profile": {
			"id": "legacy-profile",
			"version": 2,
			"era_pref": "wwii",
			"roster": [{
				"uuid": "legacy-merc-2",
				"class_type": "support",
				"rarity": "common",
				"level": 4,
				"xp": 500,
				"max_health": 100,
				"health": 100,
				"bleed_timer": 0.0,
				"state": "active",
				"equipment": [],
			}],
			"player_xp": 420,
			"player_level": 5,
		},
		"deployment_journal": {"entries": []},
		"settings": {"difficulty": "normal", "sound_enabled": true, "mouse_sensitivity": 1.7},
	}
	var legacy_file := FileAccess.open(_save_path, FileAccess.WRITE)
	assert_is_not_null(legacy_file)
	legacy_file.store_string(JSON.stringify(v2))
	legacy_file.close()
	var legacy_backup := FileAccess.open(_save_path + ".bak.20260101000000000001", FileAccess.WRITE)
	assert_is_not_null(legacy_backup)
	legacy_backup.store_string(JSON.stringify(v2))
	legacy_backup.close()
	var legacy_journal := FileAccess.open(_journal_path, FileAccess.WRITE)
	assert_is_not_null(legacy_journal)
	legacy_journal.store_string("[{\"event\":\"extract\"}]")
	legacy_journal.close()

	var loaded: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(loaded))
	assert_eq(str(_service.last_load_status.get("source", "")), "hard_reset_v2")
	var hard_reset_message := str(_service.last_load_status.get("message", ""))
	assert_true(hard_reset_message.contains("WW1"), "hard reset notice should name the WW1 pivot")
	assert_true(hard_reset_message.contains("v3"), "hard reset notice should name the fresh v3 profile")
	assert_eq(int(loaded["version"]), 3)
	assert_eq(int(loaded["profile"]["version"]), 3)
	assert_eq(loaded["profile"]["era_pref"], "ww1")
	assert_eq((loaded["profile"]["roster"] as Array).size(), 0)
	assert_eq(int(loaded["profile"]["player_xp"]), 0)
	assert_eq(int(loaded["profile"]["player_level"]), 1)
	assert_eq(_service.list_backups().size(), 0, "v2 backups must be cleared on hard reset")
	assert_eq(_service.load_journal_entries().size(), 0, "v2 deployment journal must be cleared")
	var persisted: Dictionary = _service.load_profile()
	assert_eq(int(persisted["version"]), 3)
	assert_eq((persisted["profile"]["roster"] as Array).size(), 0)
	assert_in_delta(float((persisted["settings"] as Dictionary).get("mouse_sensitivity", 0.0)), 1.0, 0.001)
	assert_false(_service.validate_profile(v2))


func test_load_invalid_json_falls_back_to_default() -> void:
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	assert_is_not_null(file)
	file.store_string("{not json")
	file.close()
	var loaded: Dictionary = _service.load_profile()
	assert_true(_service.validate_profile(loaded))
	assert_eq(int(loaded["version"]), 3)


func test_backup_stamps_stay_monotonic_when_clock_repeats_or_rewinds() -> void:
	assert_eq(SaveServiceScript.monotonic_backup_stamp(1000, 0), 1000)
	assert_eq(SaveServiceScript.monotonic_backup_stamp(1000, 1000), 1001)
	assert_eq(SaveServiceScript.monotonic_backup_stamp(900, 1000), 1001)


func test_rapid_backups_sort_newest_first_and_recovery_skips_v2() -> void:
	for xp in [10, 20, 30]:
		var profile: Dictionary = _service.default_profile()
		profile["profile"]["player_xp"] = xp
		assert_true(_service.save_profile(profile))
	var backups: Array[String] = _service.list_backups()
	assert_eq(backups.size(), 2)
	var newest := FileAccess.open(backups[0], FileAccess.READ)
	assert_is_not_null(newest)
	var newest_parsed: Variant = JSON.parse_string(newest.get_as_text())
	newest.close()
	assert_eq(int((newest_parsed as Dictionary)["profile"]["player_xp"]), 20)
	var oldest := FileAccess.open(backups[1], FileAccess.READ)
	assert_is_not_null(oldest)
	var oldest_parsed: Variant = JSON.parse_string(oldest.get_as_text())
	oldest.close()
	assert_eq(int((oldest_parsed as Dictionary)["profile"]["player_xp"]), 10)
	var v2_backup_path := _save_path + ".bak.20260101000000000000"
	var v2_backup := FileAccess.open(v2_backup_path, FileAccess.WRITE)
	assert_is_not_null(v2_backup)
	v2_backup.store_string(JSON.stringify({"version": 2, "profile": {"version": 2, "era_pref": "wwii"}}))
	v2_backup.close()
	assert_eq(int((_service.recover_from_backup() as Dictionary)["profile"]["player_xp"]), 20)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(v2_backup_path))
