extends "res://tests/framework/test_case.gd"

## Headless UI smoke tests for the revamped Hub and Armory mercenary screens.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const UI_SAVE_PATH := "user://test_ui_save.json"
const UI_JOURNAL_PATH := "user://test_ui_journal.json"

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_cleanup_ui_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.roster.clear()
	var first := RosterRules.recruit_merc(501, 2, "vanguard")
	var second := RosterRules.recruit_merc(502, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid


func after_each() -> void:
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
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


func test_hub_scene_builds_roster_cards_and_identity_headless() -> void:
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	var merc := GameState.roster[0]
	var identity_label := hub.find_child("IdentityLabel", true, false) as Label
	assert_is_not_null(identity_label)
	assert_true(identity_label.text.contains(merc.display_name()))
	assert_true(identity_label.text.contains(IdentityRules.origin_label(merc.origin)))
	var roster_box := hub.find_child("RosterBox", true, false) as VBoxContainer
	assert_is_not_null(roster_box)
	assert_eq(roster_box.get_child_count(), 2)
	var portrait := hub.find_child("PortraitPreview", true, false) as MercenaryPortrait
	assert_is_not_null(portrait)
	assert_eq(portrait.get_merc(), merc)
	var recruit := hub.find_child("RecruitButton", true, false) as Button
	assert_is_not_null(recruit)
	assert_false(recruit.disabled)
	var select_second := roster_box.get_child(1) as Button
	select_second.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_true(identity_label.text.contains(GameState.roster[1].display_name()))
	var reveal_label := hub.find_child("RevealLabel", true, false) as Label
	assert_is_not_null(reveal_label)
	recruit.pressed.emit()
	assert_eq(GameState.roster.size(), 3)
	assert_true(reveal_label.visible)
	assert_true(reveal_label.text.contains("NEW RECRUIT"))
	hub.free()


func test_armory_scene_builds_identity_loadout_and_contracts_headless() -> void:
	var armory: Control = (load("res://game/src/ui/armory.tscn") as PackedScene).instantiate() as Control
	armory.call("_ready")
	var merc := GameState.roster[0]
	var loadout_label := armory.find_child("LoadoutLabel", true, false) as Label
	assert_is_not_null(loadout_label)
	assert_true(loadout_label.text.contains(merc.display_name()))
	var portrait := armory.find_child("PortraitPreview", true, false) as MercenaryPortrait
	assert_is_not_null(portrait)
	assert_true(portrait.visible)
	assert_eq(portrait.get_merc(), merc)
	var roster_box := armory.find_child("RosterBox", true, false) as VBoxContainer
	assert_eq(roster_box.get_child_count(), 2)
	var deploy := armory.find_child("DeployButton", true, false) as Button
	assert_is_not_null(deploy)
	assert_false(deploy.disabled)
	var second_row := roster_box.get_child(1) as Button
	second_row.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_true(loadout_label.text.contains(GameState.roster[1].display_name()))
	assert_eq(portrait.get_merc(), GameState.roster[1])
	armory.free()
