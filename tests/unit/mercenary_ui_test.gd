extends "res://tests/framework/test_case.gd"

## Headless UI smoke tests for mercenary identity, platforms and customization
## inside the tabbed command shell.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const UI_SAVE_PATH := "user://test_ui_save.json"
const UI_JOURNAL_PATH := "user://test_ui_journal.json"

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_active_contract: ContractData = null
var _saved_mission_started := false


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_active_contract = GameState.active_contract
	_saved_mission_started = GameState.mission_started
	_cleanup_ui_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	GameState.active_contract = null
	GameState.mission_started = false
	var first := RosterRules.recruit_merc(501, 2, "vanguard")
	var second := RosterRules.recruit_merc(502, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid


func after_each() -> void:
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.active_contract = _saved_active_contract
	GameState.mission_started = _saved_mission_started
	_cleanup_ui_files()


func _cleanup_ui_files() -> void:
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
		if not dir.current_is_dir() and name.begins_with("test_ui_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func test_shell_deploy_platform_and_mercenaries_identity_file_headless() -> void:
	var shell: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	shell.call("_ready")
	var bay := shell.find_child("DeployActiveBay", true, false) as PlatformBay
	assert_is_not_null(bay)
	assert_eq(bay.get_merc(), GameState.roster[0])
	var model := bay.get_model()
	assert_is_not_null(model)
	assert_true(model.is_using_models())
	assert_true(model.is_using_rigged_models())
	assert_eq(model.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_ONCE)
	shell.call("_switch_tab", "mercenaries", false)
	var bay_row := shell.find_child("MercBayRow", true, false) as HBoxContainer
	assert_eq(bay_row.get_child_count(), 3)
	var second_bay := bay_row.get_child(1) as PlatformBay
	second_bay.pressed.emit()
	var detail_name := shell.find_child("MercDetailName", true, false) as Label
	var detail_label := shell.find_child("MercDetailLabel", true, false) as Label
	var merc := GameState.roster[1]
	assert_eq(detail_name.text, merc.display_name())
	assert_is_not_null(shell.find_child("MercChipClass", true, false))
	assert_true(detail_label.text.contains("ORIGIN"))
	assert_true(detail_label.text.contains(IdentityRules.origin_label(merc.origin)))
	assert_true(detail_label.text.contains(IdentityRules.origin_era_label(merc.origin_era)))
	assert_true(detail_label.text.contains("LOOK"))
	assert_true(detail_label.text.contains(IdentityRules.appearance_summary(merc)))
	assert_true(detail_label.text.contains("PERMADEATH"))
	# Open roster slot routes to Recruit.
	(bay_row.get_child(2) as PlatformBay).pressed.emit()
	assert_eq(shell.get("_active_tab"), "recruit")
	shell.free()


func test_shell_armory_identity_loadout_and_platform_headless() -> void:
	var shell: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	shell.call("_ready")
	(shell.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	(shell.find_child("ContractLockButton", true, false) as Button).pressed.emit()
	assert_eq(shell.get("_active_tab"), "armory")
	var bay := shell.find_child("ArmoryBay", true, false) as PlatformBay
	assert_is_not_null(bay)
	assert_eq(bay.get_merc(), GameState.roster[0])
	assert_true(bay.get_model().is_using_rigged_models())
	var side := GameState.active_contract.player_side if GameState.active_contract != null else ContentService.DEFAULT_PLAYER_SIDE
	var content := ContentService.new()
	var vanguard_weapon_name := str(content.get_weapon_for_class("vanguard", side).get("name", ""))
	var support_weapon_name := str(content.get_weapon_for_class("support", side).get("name", ""))
	var loadout_label := shell.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout_label.text.contains(GameState.roster[0].display_name()))
	assert_true(loadout_label.text.contains(vanguard_weapon_name))
	var roster_box := shell.find_child("RosterBox", true, false) as HBoxContainer
	assert_eq(roster_box.get_child_count(), 2)
	var second_row := roster_box.get_child(1) as Button
	second_row.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_eq(bay.get_merc(), GameState.roster[1])
	loadout_label = shell.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout_label.text.contains(GameState.roster[1].display_name()))
	assert_true(loadout_label.text.contains(support_weapon_name))
	assert_true(loadout_label.text.contains("KIT 0/2"))
	assert_true((shell.find_child("LoadoutFeedback", true, false) as Label).text.contains("ACTIVE"))
	# Switching active merc in armory keeps the contract lock and relocks the merc.
	assert_eq((shell.find_child("DeployButton", true, false) as Button).disabled, false)
	shell.free()
