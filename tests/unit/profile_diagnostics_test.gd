extends "res://tests/framework/test_case.gd"

## Local save/profile management, backup/recovery, diagnostics and profile UI tests.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const GameStateScript = preload("res://game/src/app/game_state.gd")
const UI_SAVE_PATH := "user://test_profile_save.json"
const UI_JOURNAL_PATH := "user://test_profile_journal.json"
const SAFE_WIDTH := 1224.0
const SAFE_HEIGHT := 684.0

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_last_result := ""
var _saved_last_result_cause := ""
var _saved_active_contract: ContractData = null
var _saved_player_xp := 0
var _saved_player_level := 1
var _saved_reward_summary: Dictionary = {}
var _saved_reward_claimed := false
var _saved_objectives: Array[ObjectiveData] = []
var _saved_mission_started := false
var _saved_last_save_ok := true
var _saved_last_save_message := ""
var _exported_paths: Array[String] = []


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_last_result = GameState.last_result
	_saved_last_result_cause = GameState.last_result_cause
	_saved_active_contract = GameState.active_contract
	_saved_player_xp = GameState.player_xp
	_saved_player_level = GameState.player_level
	_saved_reward_summary = GameState.last_reward_summary.duplicate(true)
	_saved_reward_claimed = GameState.mission_reward_claimed
	_saved_objectives = GameState.objectives.duplicate()
	_saved_mission_started = GameState.mission_started
	_saved_last_save_ok = GameState.last_save_ok
	_saved_last_save_message = GameState.last_save_message
	_exported_paths.clear()
	_cleanup_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_result = ""
	GameState.last_result_cause = ""
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.active_contract = null
	GameState.objectives.clear()
	GameState.mission_started = false
	GameState.last_save_ok = true
	GameState.last_save_message = ""
	GameState.roster.clear()
	GameState.load_profile_state()
	GameState.ensure_starter_roster()
	GameState.save()


func after_each() -> void:
	for path in _exported_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.last_result = _saved_last_result
	GameState.last_result_cause = _saved_last_result_cause
	GameState.active_contract = _saved_active_contract
	GameState.player_xp = _saved_player_xp
	GameState.player_level = _saved_player_level
	GameState.last_reward_summary = _saved_reward_summary
	GameState.mission_reward_claimed = _saved_reward_claimed
	GameState.objectives.clear()
	for obj in _saved_objectives:
		GameState.objectives.append(obj)
	GameState.mission_started = _saved_mission_started
	GameState.last_save_ok = _saved_last_save_ok
	GameState.last_save_message = _saved_last_save_message
	_cleanup_files()


func _cleanup_files() -> void:
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(path + ".tmp"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("test_profile_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func test_save_service_backup_recovery_status_and_delete_on_custom_paths() -> void:
	var service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	service.delete_all()
	var fresh: Dictionary = service.load_profile()
	assert_true(service.validate_profile(fresh))
	assert_eq(str(service.last_load_status.get("source", "")), "fresh")
	assert_true(str(service.last_load_status.get("message", "")).contains("No local save"))

	fresh["profile"]["player_xp"] = 10
	fresh["profile"]["player_level"] = 1
	assert_true(service.save_profile(fresh))
	fresh["profile"]["player_xp"] = 200
	fresh["profile"]["player_level"] = 2
	assert_true(service.save_profile(fresh))
	assert_eq(service.list_backups().size(), 1, "changed save should create a backup")
	assert_eq(service.latest_backup_path(), service.list_backups()[0])
	assert_true(service.latest_backup_path().begins_with(UI_SAVE_PATH + ".bak."))
	var status: Dictionary = service.save_status()
	assert_true(bool(status.get("save_exists", false)))
	assert_eq(str(status.get("save_path", "")), UI_SAVE_PATH)
	assert_eq(str(status.get("save_absolute", "")), ProjectSettings.globalize_path(UI_SAVE_PATH))
	assert_eq(int(status.get("backup_count", 0)), 1)
	assert_false(str(status.get("latest_backup_absolute", "")).is_empty())
	assert_eq(str((status.get("last_load", {}) as Dictionary).get("source", "")), "fresh")

	var journal_file := FileAccess.open(UI_JOURNAL_PATH, FileAccess.WRITE)
	assert_is_not_null(journal_file)
	journal_file.store_string("[{\"event\":\"deploy\"}]")
	journal_file.close()
	assert_eq(service.load_journal_entries().size(), 1)

	var corrupt_file := FileAccess.open(UI_SAVE_PATH, FileAccess.WRITE)
	assert_is_not_null(corrupt_file)
	corrupt_file.store_string("{not valid json")
	corrupt_file.close()
	var recovered: Dictionary = service.load_profile()
	assert_eq(int(recovered["profile"]["player_xp"]), 10, "recovery must restore the previous valid save")
	assert_eq(str(service.last_load_status.get("source", "")), "backup_recovered")
	assert_true(str(service.last_load_status.get("message", "")).contains("Recovered"))
	assert_eq(str(service.last_load_status.get("backup_path", "")), service.latest_backup_path())

	var recovered_again: Dictionary = service.recover_from_backup()
	assert_eq(int(recovered_again["profile"]["player_xp"]), 10)
	assert_false(service.validate_profile({"version": 2}))
	assert_false(service.validate_profile("not a profile"))

	var archived_path: String = service.archive_current_save()
	assert_false(archived_path.is_empty())
	assert_true(FileAccess.file_exists(archived_path))
	assert_eq(service.list_backups().size(), 2)
	assert_true(service.latest_backup_path().get_file().length() > 0)

	var removed: int = service.delete_all()
	assert_greater_equal(removed, 4, "delete should remove save, journal and backups")
	var deleted_status: Dictionary = service.save_status()
	assert_false(bool(deleted_status.get("save_exists", false)))
	assert_false(bool(deleted_status.get("journal_exists", false)))
	assert_eq(int(deleted_status.get("backup_count", 0)), 0)
	assert_true(service.recover_from_backup().is_empty())
	service.load_profile()
	assert_eq(str(service.last_load_status.get("source", "")), "fresh")

	var corrupt_again := FileAccess.open(UI_SAVE_PATH, FileAccess.WRITE)
	assert_is_not_null(corrupt_again)
	corrupt_again.store_string("[]")
	corrupt_again.close()
	service.load_profile()
	assert_eq(str(service.last_load_status.get("source", "")), "default")
	assert_true(str(service.last_load_status.get("message", "")).contains("No valid backup"))


func _backup_with_player_xp(service: Variant, expected_xp: int) -> bool:
	for path in service.list_backups():
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var profile_dict: Variant = (parsed as Dictionary).get("profile", {})
		if typeof(profile_dict) == TYPE_DICTIONARY and int((profile_dict as Dictionary).get("player_xp", -1)) == expected_xp:
			return true
	return false


func test_game_state_new_profile_delete_and_restore_preserve_settings_and_archive() -> void:
	GameState.profile["settings"]["mouse_sensitivity"] = 1.65
	GameState.player_xp = 240
	GameState.player_level = 2
	var second := GameState.recruit_merc("marksman", 4321)
	assert_is_not_null(second)
	GameState.complete_onboarding(true, false, StoryCopy.ONBOARDING_STEPS.size() - 1)
	GameState.start_mission(ContractData.new("c_archive", "wwii", false, 1.0))
	GameState.abort_mission("aborted_pause")
	var old_profile_id := str((GameState.profile.get("profile", {}) as Dictionary).get("id", ""))
	var old_roster_size := GameState.roster.size()
	assert_eq(old_roster_size, 2)
	assert_true(_backup_with_player_xp(GameState.save_service, 240))

	assert_true(GameState.new_profile(true))
	assert_eq(GameState.player_xp, 0)
	assert_eq(GameState.player_level, 1)
	assert_eq(GameState.roster.size(), 1, "new profile should start with one fresh starter merc")
	assert_eq(GameState.roster[0].state, "active")
	assert_ne(str((GameState.profile.get("profile", {}) as Dictionary).get("id", "")), old_profile_id)
	assert_in_delta(float((GameState.profile.get("settings", {}) as Dictionary).get("mouse_sensitivity", 0.0)), 1.65, 0.001)
	assert_eq(GameState.save_service.load_journal_entries().size(), 0)
	assert_true(GameState.should_show_onboarding())
	assert_eq(GameState.last_result, "")
	assert_eq(GameState.last_result_cause, "")
	assert_true(GameState.active_contract == null)
	assert_false(GameState.mission_started)
	assert_greater_equal(GameState.save_service.list_backups().size(), 1)
	assert_true(_backup_with_player_xp(GameState.save_service, 240), "archive backup should retain the previous profile progress")

	var fresh_id := str((GameState.profile.get("profile", {}) as Dictionary).get("id", ""))
	assert_true(GameState.delete_profile(true))
	assert_eq(GameState.player_xp, 0)
	assert_eq(GameState.roster.size(), 1)
	assert_in_delta(float((GameState.profile.get("settings", {}) as Dictionary).get("mouse_sensitivity", 0.0)), 1.65, 0.001)
	assert_ne(str((GameState.profile.get("profile", {}) as Dictionary).get("id", "")), fresh_id)
	assert_eq(GameState.save_service.list_backups().size(), 0, "hard delete removes backups")
	var no_backup_restore: Dictionary = GameState.restore_latest_backup()
	assert_false(bool(no_backup_restore.get("ok", true)))
	assert_true(str(no_backup_restore.get("message", "")).contains("No valid local backup"))

	GameState.player_xp = 88
	GameState.player_level = 1
	assert_true(GameState.save())
	GameState.player_xp = 500
	GameState.player_level = 3
	assert_true(GameState.save())
	var restore: Dictionary = GameState.restore_latest_backup()
	assert_true(bool(restore.get("ok", false)))
	assert_true(str(restore.get("message", "")).contains("restored"))
	assert_false(str(restore.get("backup_path", "")).is_empty())
	assert_eq(GameState.player_xp, 88, "restore should load the newest valid backup")
	assert_eq(GameState.player_level, 1)
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	reloaded.load_profile_state()
	assert_eq(reloaded.player_xp, 88)
	reloaded.free()


func test_diagnostics_report_export_and_journal_summary() -> void:
	assert_true(GameState.journal_summary().contains("No deployments recorded yet"))
	GameState.start_mission(ContractData.new("c_diag", "wwii", false, 1.0))
	GameState.abort_mission("aborted_pause")
	var report: Dictionary = GameState.build_diagnostics_report()
	assert_eq(str(report.get("schema", "")), "janus-diagnostics-v1")
	assert_true(bool(report.get("local_only", false)))
	assert_false(bool(report.get("telemetry", true)))
	assert_false(bool(report.get("cloud", true)))
	assert_true(str(report.get("game", {}).get("version", "")) != "")
	assert_eq(str((report.get("storage", {}) as Dictionary).get("save_path", "")), UI_SAVE_PATH)
	assert_eq(str((report.get("storage", {}) as Dictionary).get("save_absolute", "")), ProjectSettings.globalize_path(UI_SAVE_PATH))
	assert_eq(int((report.get("profile", {}) as Dictionary).get("roster_count", -1)), 1)
	assert_eq(int(report.get("journal_entry_count", 0)), 2)
	assert_greater_equal((report.get("recent_journal", []) as Array).size(), 1)
	var parsed_report: Variant = JSON.parse_string(JSON.stringify(report))
	assert_true(typeof(parsed_report) == TYPE_DICTIONARY)
	assert_true(bool((parsed_report as Dictionary).get("local_only", false)))

	var exported: Dictionary = GameState.export_diagnostics()
	assert_true(bool(exported.get("ok", false)))
	var export_path := str(exported.get("path", ""))
	var export_abs := str(exported.get("absolute_path", ""))
	assert_true(export_path.begins_with("user://diagnostics-"))
	assert_false(export_abs.is_empty())
	assert_true(FileAccess.file_exists(export_path))
	_exported_paths.append(export_path)
	var exported_file := FileAccess.open(export_path, FileAccess.READ)
	assert_is_not_null(exported_file)
	var exported_text := exported_file.get_as_text()
	exported_file.close()
	var parsed_export: Variant = JSON.parse_string(exported_text)
	assert_true(typeof(parsed_export) == TYPE_DICTIONARY)
	assert_true(bool((parsed_export as Dictionary).get("local_only", false)))
	assert_true(str(exported.get("message", "")).contains("locally"))
	assert_true(str(exported.get("message", "")).contains("Nothing was uploaded"))

	var full_journal := GameState.journal_summary(10)
	assert_true(full_journal.contains("DEPLOY"))
	assert_true(full_journal.contains("ABORT"))
	assert_true(full_journal.contains("aborted"))
	var short_journal := GameState.journal_summary(1)
	assert_false(short_journal.contains("DEPLOY"))
	assert_true(short_journal.contains("ABORT"))


func test_profile_screen_confirm_actions_export_and_layout_fit() -> void:
	GameState.profile["settings"]["mouse_sensitivity"] = 1.55
	GameState.start_mission(ContractData.new("c_ui", "wwii", false, 1.0))
	GameState.abort_mission("aborted_pause")
	GameState.player_xp = 120
	GameState.player_level = 1
	GameState.save()
	GameState.player_xp = 133
	GameState.save()

	var screen: Control = (load("res://game/src/ui/profile.tscn") as PackedScene).instantiate() as Control
	screen.call("_ready")
	for node_name in [
		"BackToHubButton", "MainMenuButton", "ProfileSummaryLabel", "SaveStatusPanel", "SaveStatusLabel",
		"SaveNowButton", "NewProfileButton", "RestoreBackupButton", "DeleteProfileButton",
		"ResetTutorialButton", "ConfirmPanel", "DiagnosticsText", "ExportDiagnosticsButton",
		"RefreshButton", "ExportStatusLabel", "JournalText",
	]:
		assert_is_not_null(screen.find_child(node_name, true, false), "profile screen missing %s" % node_name)
	var summary := screen.find_child("ProfileSummaryLabel", true, false) as Label
	assert_true(summary.text.contains("PROFILE"))
	assert_true(summary.text.contains(ProjectSettings.globalize_path(UI_SAVE_PATH)))
	assert_true(summary.text.contains("BACKUPS"))
	assert_true(summary.text.contains("TUTORIAL"))
	assert_true(summary.text.contains("LV 1 · 133 XP"))
	var save_status := screen.find_child("SaveStatusLabel", true, false) as Label
	assert_false(save_status.text.is_empty())
	var diagnostics := screen.find_child("DiagnosticsText", true, false) as TextEdit
	assert_true(diagnostics.text.contains("\"local_only\": true"))
	assert_true(diagnostics.text.contains("\"telemetry\": false"))
	assert_true((screen.find_child("JournalText", true, false) as Label).text.contains("ABORT"))
	assert_false((screen.find_child("RestoreBackupButton", true, false) as Button).disabled)
	assert_false((screen.find_child("DeleteProfileButton", true, false) as Button).disabled)

	screen.call("_on_export_diagnostics")
	var export_label := screen.find_child("ExportStatusLabel", true, false) as Label
	assert_true(export_label.text.contains("Diagnostics exported locally"))
	var export_lines := export_label.text.split("\n")
	assert_greater_equal(export_lines.size(), 2)
	var exported_abs := str(export_lines[1]).strip_edges()
	assert_true(FileAccess.file_exists(exported_abs))
	_exported_paths.append(exported_abs)

	var backups_before: int = GameState.save_service.list_backups().size()
	screen.call("_request_action", "new_profile")
	var confirm_panel := screen.find_child("ConfirmPanel", true, false) as PanelContainer
	assert_true(confirm_panel.visible)
	assert_true((screen.find_child("ConfirmMessage", true, false) as Label).text.contains("archived as a local backup"))
	screen.call("_on_confirm_action")
	assert_false(confirm_panel.visible)
	assert_eq(GameState.player_xp, 0)
	assert_eq(GameState.roster.size(), 1)
	assert_in_delta(float((GameState.profile.get("settings", {}) as Dictionary).get("mouse_sensitivity", 0.0)), 1.55, 0.001)
	assert_true((screen.find_child("SaveStatusLabel", true, false) as Label).text.contains("New profile created"))
	assert_greater(GameState.save_service.list_backups().size(), backups_before)
	assert_true((screen.find_child("ProfileSummaryLabel", true, false) as Label).text.contains("0 XP"))

	GameState.player_xp = 150
	GameState.save()
	screen.call("_refresh")
	assert_true((screen.find_child("ProfileSummaryLabel", true, false) as Label).text.contains("150 XP"))
	var restore_before_delete := screen.find_child("RestoreBackupButton", true, false) as Button
	assert_false(restore_before_delete.disabled)
	screen.call("_request_action", "delete_profile")
	screen.call("_on_confirm_action")
	assert_eq(GameState.player_xp, 0)
	assert_eq(GameState.save_service.list_backups().size(), 0)
	assert_true((screen.find_child("SaveStatusLabel", true, false) as Label).text.contains("Local save deleted"))
	assert_true((screen.find_child("RestoreBackupButton", true, false) as Button).disabled)

	var restore_result: Dictionary = GameState.restore_latest_backup()
	assert_false(bool(restore_result.get("ok", true)))
	screen.call("_request_action", "restore_backup")
	screen.call("_on_confirm_action")
	assert_true((screen.find_child("SaveStatusLabel", true, false) as Label).text.contains("No valid local backup"))
	screen.call("_on_refresh_pressed")

	GameState.complete_onboarding(true, false, StoryCopy.ONBOARDING_STEPS.size() - 1)
	assert_false(GameState.should_show_onboarding())
	screen.call("_request_action", "reset_tutorial")
	screen.call("_on_confirm_action")
	assert_true(GameState.should_show_onboarding())
	assert_true((screen.find_child("SaveStatusLabel", true, false) as Label).text.contains("re-armed"))

	var root := screen.find_child("ProfileRoot", true, false) as Control
	var min_size := root.get_combined_minimum_size()
	assert_greater(min_size.x, 0.0)
	assert_greater(min_size.y, 0.0)
	assert_less_equal(min_size.x, SAFE_WIDTH, "ProfileRoot min width %.1f exceeds safe width" % min_size.x)
	assert_less_equal(min_size.y, SAFE_HEIGHT, "ProfileRoot min height %.1f exceeds safe height" % min_size.y)
	screen.free()


func test_profile_screen_reports_hard_reset_v3_warning() -> void:
	var v2 := {
		"version": 2,
		"profile": {"id": "old", "version": 2, "era_pref": "wwii", "roster": [], "player_xp": 90, "player_level": 2},
		"deployment_journal": {"entries": []},
		"settings": {"mouse_sensitivity": 1.4},
	}
	var legacy := FileAccess.open(UI_SAVE_PATH, FileAccess.WRITE)
	assert_is_not_null(legacy)
	legacy.store_string(JSON.stringify(v2))
	legacy.close()
	var loaded: Dictionary = GameState.save_service.load_profile()
	assert_eq(int(loaded.get("version", 0)), 3)
	assert_eq(str(GameState.save_service.last_load_status.get("source", "")), "hard_reset_v2")
	GameState.profile = loaded
	GameState.roster.clear()
	var screen: Control = (load("res://game/src/ui/profile.tscn") as PackedScene).instantiate() as Control
	screen.call("_ready")
	var status = screen.find_child("SaveStatusLabel", true, false) as Label
	assert_is_not_null(status)
	assert_true(status.text.contains("hard-reset"), "profile should surface the v2 hard-reset notice")
	assert_true(status.text.contains("WW1"))
	assert_true(status.text.contains("v3"))
	var local_note = screen.find_child("ProfileLocalNote", true, false) as Label
	assert_is_not_null(local_note)
	assert_true(local_note.text.contains("SAVE V3"))
	screen.free()
