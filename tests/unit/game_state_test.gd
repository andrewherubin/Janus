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
	assert_eq(starter.model_variant, "rifleman_1916")
	assert_eq(_state.selected_merc_uuid, starter.merc_uuid)
	assert_eq(_state.get_active_merc(), starter)


func test_recruit_generates_unique_identity_and_persists_selection() -> void:
	var starter: MercenaryData = _state.roster[0]
	var second: MercenaryData = _state.recruit_merc("marksman", 99)
	assert_is_not_null(second)
	assert_ne(second.name, starter.name)
	assert_ne(second.callsign, starter.callsign)
	assert_eq(second.model_variant, "sniper_1916")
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
	assert_eq(migrated.model_variant, "signaller_1916")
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


func test_legacy_v2_profile_hard_resets_instead_of_migrating_progress() -> void:
	var v2_save := {
		"version": 2,
		"profile": {
			"id": "legacy-profile",
			"version": 2,
			"era_pref": "wwii",
			"roster": [{"uuid": "legacy-merc", "class_type": "support", "level": 4, "xp": 475}],
			"player_level": 4,
		},
		"deployment_journal": {"entries": []},
		"settings": {"difficulty": "normal", "sound_enabled": true},
	}
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	assert_is_not_null(file)
	file.store_string(JSON.stringify(v2_save))
	file.close()

	var loaded = GameStateScript.new()
	loaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	loaded.load_profile_state()
	assert_eq(loaded.player_level, 1)
	assert_eq(loaded.player_xp, 0)
	assert_eq(loaded.roster.size(), 0)
	assert_eq(int(loaded.profile.get("version", 0)), 3)
	assert_eq(str((loaded.profile.get("profile", {}) as Dictionary).get("era_pref", "")), "ww1")
	assert_eq(str(loaded.save_service.last_load_status.get("source", "")), "hard_reset_v2")
	assert_true(loaded.save())
	loaded.free()

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_level, 1)
	assert_eq(reloaded.player_xp, 0)
	assert_eq(reloaded.roster.size(), 0)
	reloaded.free()


func test_corrupt_player_fields_fall_back_safely() -> void:
	var corrupt_save := {
		"version": 3,
		"profile": {
			"id": "corrupt-profile",
			"version": 3,
			"era_pref": "ww1",
			"roster": [],
			"player_xp": "corrupt",
			"player_level": -3,
		},
		"deployment_journal": {"entries": []},
		"settings": {"difficulty": "normal", "sound_enabled": true},
		"last_reward_summary": "not a dictionary",
	}
	var file := FileAccess.open(_save_path, FileAccess.WRITE)
	assert_is_not_null(file)
	file.store_string(JSON.stringify(corrupt_save))
	file.close()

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


func test_recruit_candidate_pool_is_deterministic_pick_one_and_respects_cap() -> void:
	var starter: MercenaryData = _state.roster[0]
	var first_pool: Array[MercenaryData] = _state.roll_recruit_candidates(4242)
	assert_eq(first_pool.size(), 3)
	assert_eq(_state.recruit_candidates.size(), 3)
	var seen_uuids: Dictionary = {}
	for candidate in first_pool:
		assert_true(IdentityRules.has_complete_identity(candidate))
		assert_false(seen_uuids.has(candidate.merc_uuid))
		seen_uuids[candidate.merc_uuid] = true
		assert_ne(candidate.name, starter.name)
		assert_ne(candidate.callsign, starter.callsign)
	var second_pool: Array[MercenaryData] = _state.roll_recruit_candidates(4242)
	assert_eq(second_pool.size(), 3)
	for i in range(3):
		assert_eq(second_pool[i].merc_uuid, first_pool[i].merc_uuid)
		assert_eq(second_pool[i].name, first_pool[i].name)
		assert_eq(second_pool[i].class_type, first_pool[i].class_type)
	assert_eq(_state.recruit_candidates.size(), 3)
	var chosen_uuid := second_pool[1].merc_uuid
	var chosen_name := second_pool[1].name
	var recruited: MercenaryData = _state.recruit_candidate(1)
	assert_is_not_null(recruited)
	assert_eq(recruited.merc_uuid, chosen_uuid)
	assert_eq(_state.roster.size(), 2)
	assert_eq(_state.roster[1].merc_uuid, chosen_uuid)
	assert_eq(_state.selected_merc_uuid, chosen_uuid)
	assert_eq(_state.recruit_candidates.size(), 0, "signing re-rolls the candidate pool cleanly")
	assert_is_null(_state.recruit_candidate(0))
	for candidate in _state.roster:
		assert_ne(candidate.merc_uuid, second_pool[0].merc_uuid, "only the chosen candidate should be signed")
		assert_ne(candidate.merc_uuid, second_pool[2].merc_uuid)
	var next_pool: Array[MercenaryData] = _state.ensure_recruit_candidates(5151)
	assert_eq(next_pool.size(), 3)
	for candidate in next_pool:
		assert_ne(candidate.merc_uuid, chosen_uuid)
		assert_ne(candidate.name, chosen_name)
	var third: MercenaryData = _state.recruit_candidate(0)
	assert_is_not_null(third)
	assert_eq(_state.roster.size(), 3)
	assert_eq(_state.selected_merc_uuid, third.merc_uuid)
	_state.ensure_recruit_candidates(6161)
	assert_is_null(_state.recruit_candidate(0), "roster cap 3 blocks signing further candidates")
	assert_eq(_state.roster.size(), 3)
	assert_is_null(_state.recruit_merc())
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.roster.size(), 3)
	assert_eq(reloaded.selected_merc_uuid, third.merc_uuid)
	reloaded.free()


func test_recruit_merc_clears_stale_candidate_pool() -> void:
	_state.ensure_recruit_candidates(9001)
	assert_eq(_state.recruit_candidates.size(), 3)
	var merc: MercenaryData = _state.recruit_merc("marksman", 902)
	assert_is_not_null(merc)
	assert_eq(_state.recruit_candidates.size(), 0)


func test_customize_merc_appearance_validates_and_persists() -> void:
	var merc: MercenaryData = _state.roster[0]
	var target_palette := "khaki" if merc.uniform_palette != "khaki" else "field_brown"
	var target_helmet := "brodie_netted" if merc.helmet_variant != "brodie_netted" else "stahlhelm_netted"
	var class_variants: Array = IdentityRules.CLASS_GEAR_VARIANTS.get(merc.class_type, [])
	var target_gear := str(class_variants[0]) if merc.gear_variant != str(class_variants[0]) else str(class_variants[1])
	assert_true(_state.customize_merc_appearance(merc.merc_uuid, "uniform_palette", target_palette))
	assert_eq(merc.uniform_palette, target_palette)
	assert_true(_state.customize_merc_appearance(merc.merc_uuid, "helmet_variant", target_helmet))
	assert_eq(merc.helmet_variant, target_helmet)
	assert_true(_state.customize_merc_appearance(merc.merc_uuid, "gear_variant", target_gear))
	assert_eq(merc.gear_variant, target_gear)
	assert_false(_state.customize_merc_appearance(merc.merc_uuid, "origin", "normandy_resistance"))
	assert_false(_state.customize_merc_appearance(merc.merc_uuid, "uniform_palette", "neon"))
	assert_false(_state.customize_merc_appearance("missing-uuid", "uniform_palette", "olive"))
	assert_eq(merc.uniform_palette, target_palette)
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.roster[0].uniform_palette, target_palette)
	assert_eq(reloaded.roster[0].helmet_variant, target_helmet)
	assert_eq(reloaded.roster[0].gear_variant, target_gear)
	reloaded.free()


func test_shell_tab_requests_consume_once_and_reset_with_new_profile() -> void:
	_state.request_shell_tab("contracts")
	assert_eq(_state.consume_shell_tab_request("deploy"), "contracts")
	assert_eq(_state.consume_shell_tab_request("deploy"), "deploy")
	_state.request_shell_tab("not_a_tab")
	assert_eq(_state.consume_shell_tab_request("deploy"), "deploy")
	_state.request_shell_tab("multiplayer")
	assert_true(_state.new_profile(true))
	assert_eq(_state.consume_shell_tab_request("deploy"), "deploy")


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
	assert_eq(int(loaded.profile.get("version", 0)), 3)
	assert_eq(str((loaded.profile.get("profile", {}) as Dictionary).get("era_pref", "")), "ww1")
	assert_true(loaded.save())
	loaded.free()

	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(_save_path, _journal_path)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_xp, 0)
	assert_eq(reloaded.player_level, 1)
	assert_eq(int(reloaded.profile.get("version", 0)), 3)
	reloaded.free()
