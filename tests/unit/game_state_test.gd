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


func test_starter_roster_has_generated_identity_and_selection() -> void:
	assert_eq(_state.roster.size(), 1)
	var starter: MercenaryData = _state.roster[0]
	assert_true(IdentityRules.has_complete_identity(starter))
	assert_false(starter.name.is_empty())
	assert_false(starter.callsign.is_empty())
	assert_eq(starter.model_variant, "vanguard_assault")
	assert_eq(_state.selected_merc_uuid, starter.merc_uuid)
	assert_eq(_state.get_active_merc(), starter)


func test_recruit_generates_unique_identity_and_persists_selection() -> void:
	var starter: MercenaryData = _state.roster[0]
	var second: MercenaryData = _state.recruit_merc("marksman", 99)
	assert_is_not_null(second)
	assert_ne(second.name, starter.name)
	assert_ne(second.callsign, starter.callsign)
	assert_eq(second.model_variant, "marksman_scout")
	var third: MercenaryData = _state.recruit_merc("support", 100)
	assert_is_not_null(third)
	assert_ne(third.name, starter.name)
	assert_ne(third.name, second.name)
	assert_ne(third.callsign, starter.callsign)
	assert_ne(third.callsign, second.callsign)
	assert_eq(_state.recruit_merc("vanguard", 101), null)

	assert_true(_state.select_merc(second.merc_uuid))
	assert_false(_state.select_merc("missing-uuid"))
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.selected_merc_uuid, second.merc_uuid)
	assert_eq(reloaded.get_active_merc().merc_uuid, second.merc_uuid)
	assert_eq(reloaded.get_active_merc().display_name(), second.display_name())
	reloaded.free()


func test_active_merc_falls_back_to_living_roster() -> void:
	var starter: MercenaryData = _state.roster[0]
	var second: MercenaryData = _state.recruit_merc("specialist", 77)
	assert_true(_state.select_merc(second.merc_uuid, false))
	second.state = "dead"
	assert_eq(_state.get_active_merc(), starter)
	_state.selected_merc_uuid = "missing"
	assert_eq(_state.get_active_merc(), starter)
	var empty_state = GameStateScript.new()
	empty_state.save_service = SaveServiceScript.new(_save_path, _journal_path)
	assert_is_null(empty_state.get_active_merc())
	empty_state.free()


func test_legacy_save_migrates_identity_and_persists_on_save() -> void:
	var legacy_service = SaveServiceScript.new(_save_path, _journal_path)
	var legacy_profile: Dictionary = legacy_service.default_profile()
	legacy_profile["profile"]["starter_created"] = true
	legacy_profile["profile"]["roster"] = [{
		"uuid": "legacy-merc-9",
		"class_type": "support",
		"rarity": "common",
		"level": 1,
		"xp": 0,
		"max_health": 100,
		"health": 100,
		"bleed_timer": 0.0,
		"state": "active",
		"equipment": [],
	}]
	assert_true(legacy_service.save_profile(legacy_profile))

	var migrated_state = GameStateScript.new()
	migrated_state.save_service = SaveServiceScript.new(_save_path, _journal_path)
	migrated_state.load_profile_state()
	assert_eq(migrated_state.roster.size(), 1)
	var migrated: MercenaryData = migrated_state.roster[0]
	assert_true(IdentityRules.has_complete_identity(migrated))
	assert_eq(migrated.model_variant, "support_medic")
	assert_eq(migrated_state.selected_merc_uuid, "legacy-merc-9")
	assert_true(migrated_state.save())
	var migrated_name := migrated.name
	var migrated_callsign := migrated.callsign
	migrated_state.free()

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.roster.size(), 1)
	assert_eq(reloaded.roster[0].name, migrated_name)
	assert_eq(reloaded.roster[0].callsign, migrated_callsign)
	assert_true(IdentityRules.has_complete_identity(reloaded.roster[0]))
	reloaded.free()


func test_player_progression_and_reward_summary_persist() -> void:
	_state.player_xp = 120
	_state.player_level = 2
	_state.last_reward_summary = {"outcome": "completed", "total_player_xp": 60}
	_state.mission_reward_claimed = true
	assert_true(_state.save())

	var persisted: Dictionary = _state.save_service.load_profile()
	var persisted_profile: Dictionary = persisted.get("profile", {})
	assert_eq(int(persisted_profile.get("player_xp", -1)), 120)
	assert_eq(int(persisted_profile.get("player_level", -1)), 2)
	assert_eq(int((persisted.get("last_reward_summary", {}) as Dictionary).get("total_player_xp", -1)), 60)
	assert_true(bool(persisted.get("mission_reward_claimed", false)))

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_xp, 120)
	assert_eq(reloaded.player_level, 2)
	assert_eq(int(reloaded.last_reward_summary.get("total_player_xp", -1)), 60)
	assert_true(reloaded.mission_reward_claimed)
	reloaded.free()


func test_legacy_save_with_player_level_only_migrates_to_xp() -> void:
	var legacy_service = SaveServiceScript.new(_save_path, _journal_path)
	var legacy_profile: Dictionary = legacy_service.default_profile()
	legacy_profile["profile"]["starter_created"] = true
	legacy_profile["profile"]["player_level"] = 4
	legacy_profile["profile"].erase("player_xp")
	assert_true(legacy_service.save_profile(legacy_profile))

	var migrated = GameStateScript.new()
	migrated.save_service = SaveServiceScript.new(_save_path, _journal_path)
	migrated.load_profile_state()
	assert_eq(migrated.player_level, 4)
	assert_eq(migrated.player_xp, ProgressionRules.total_xp_for_level(4))
	assert_true(migrated.save())
	migrated.free()

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_level, 4)
	assert_eq(reloaded.player_xp, 475)
	reloaded.free()


func test_corrupt_player_fields_fall_back_safely() -> void:
	var legacy_service = SaveServiceScript.new(_save_path, _journal_path)
	var legacy_profile: Dictionary = legacy_service.default_profile()
	legacy_profile["profile"]["starter_created"] = true
	legacy_profile["profile"]["player_xp"] = "corrupt"
	legacy_profile["profile"]["player_level"] = -3
	legacy_profile["last_reward_summary"] = "not a dictionary"
	assert_true(legacy_service.save_profile(legacy_profile))

	var loaded = GameStateScript.new()
	loaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	loaded.load_profile_state()
	assert_eq(loaded.player_xp, 0)
	assert_eq(loaded.player_level, 1)
	assert_true(loaded.last_reward_summary.is_empty())
	assert_true(loaded.save())
	loaded.free()

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_xp, 0)
	assert_eq(reloaded.player_level, 1)
	assert_true(reloaded.last_reward_summary.is_empty())
	reloaded.free()


func test_legacy_save_without_player_fields_loads_defaults_and_saves_them() -> void:
	var legacy_save := {
		"version": 2,
		"profile": {
			"id": "legacy-profile",
			"version": 2,
			"era_pref": "wwii",
			"roster": [],
		},
		"deployment_journal": {"entries": []},
		"settings": {"difficulty": "normal", "sound_enabled": true, "fullscreen": true},
	}
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	assert_is_not_null(file)
	file.store_string(JSON.stringify(legacy_save))
	file.close()

	var loaded = GameStateScript.new()
	loaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	loaded.load_profile_state()
	assert_eq(loaded.player_xp, 0)
	assert_eq(loaded.player_level, 1)
	assert_true(loaded.save())
	loaded.free()

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_xp, 0)
	assert_eq(reloaded.player_level, 1)
	reloaded.free()
