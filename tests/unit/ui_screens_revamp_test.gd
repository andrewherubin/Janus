extends "res://tests/framework/test_case.gd"

## Headless UI tests for the revamped 3D showroom / command-post screens.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const UI_SAVE_PATH := "user://test_revamp_ui_save.json"
const UI_JOURNAL_PATH := "user://test_revamp_ui_journal.json"

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_last_result := ""
var _saved_active_contract: ContractData = null
var _saved_player_xp := 0
var _saved_player_level := 1
var _saved_reward_summary: Dictionary = {}
var _saved_reward_claimed := false


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_last_result = GameState.last_result
	_saved_active_contract = GameState.active_contract
	_saved_player_xp = GameState.player_xp
	_saved_player_level = GameState.player_level
	_saved_reward_summary = GameState.last_reward_summary.duplicate(true)
	_saved_reward_claimed = GameState.mission_reward_claimed
	_cleanup_ui_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.roster.clear()
	var first := RosterRules.recruit_merc(501, 2, "vanguard")
	var second := RosterRules.recruit_merc(502, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid
	GameState.last_result = ""
	GameState.active_contract = null


func after_each() -> void:
	GameState.roster.clear()
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.last_result = _saved_last_result
	GameState.active_contract = _saved_active_contract
	GameState.player_xp = _saved_player_xp
	GameState.player_level = _saved_player_level
	GameState.last_reward_summary = _saved_reward_summary
	GameState.mission_reward_claimed = _saved_reward_claimed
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
		if not dir.current_is_dir() and name.begins_with("test_revamp_ui_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func _chip_text(chip: PanelContainer) -> String:
	var label := chip.find_child("ChipLabel", true, false) as Label
	return label.text if label != null else ""


func test_hub_showroom_roster_cards_class_recruit_and_reveal() -> void:
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	assert_is_not_null(hub.theme)
	assert_is_not_null(hub.find_child("Backdrop", true, false))
	assert_is_not_null(hub.find_child("ArmoryButton", true, false))
	assert_is_not_null(hub.find_child("LobbyButton", true, false))
	assert_is_not_null(hub.find_child("SettingsButton", true, false))
	assert_is_not_null(hub.find_child("MenuButton", true, false))

	var main_preview := hub.find_child("ModelPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(main_preview)
	assert_eq(main_preview.get_merc(), GameState.roster[0])
	assert_true(main_preview.is_using_models(), "showroom should assemble imported modular models")
	assert_true(main_preview.visible)

	var roster_box := hub.find_child("RosterBox", true, false) as VBoxContainer
	assert_eq(roster_box.get_child_count(), 2)
	var card0 := roster_box.get_child(0) as Button
	assert_is_not_null(card0)
	var card_preview := card0.find_child("CardModel_0", true, false) as MercenaryModelPreview
	assert_is_not_null(card_preview)
	assert_true(card_preview.compact)
	assert_eq(card_preview.get_merc(), GameState.roster[0])
	assert_is_not_null(card_preview.get_model_root())

	var card1 := roster_box.get_child(1) as Button
	card1.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_eq(main_preview.get_merc(), GameState.roster[1])
	var identity_label := hub.find_child("IdentityLabel", true, false) as Label
	assert_true(identity_label.text.contains(GameState.roster[1].display_name()))

	var capacity := hub.find_child("CapacityChip", true, false) as PanelContainer
	assert_eq(_chip_text(capacity), "ROSTER 2 / 3")
	assert_true((hub.find_child("NextStep", true, false) as Label).text.contains("NEXT STEP"))

	var marksman_btn := hub.find_child("ClassButton_marksman", true, false) as Button
	assert_is_not_null(marksman_btn)
	assert_true(marksman_btn.text.contains("Marksman"))
	marksman_btn.pressed.emit()
	var detail := hub.find_child("ClassDetail", true, false) as Label
	assert_true(detail.text.contains("12 Gauge Shotgun"))
	assert_true(detail.text.contains("DMG"))
	var recruit := hub.find_child("RecruitButton", true, false) as Button
	assert_eq(recruit.text, "RECRUIT MARKSMAN")

	recruit.pressed.emit()
	assert_eq(GameState.roster.size(), 3)
	assert_eq(GameState.selected_merc_uuid, GameState.roster[2].merc_uuid)
	var overlay := hub.find_child("RecruitRevealOverlay", true, false) as Control
	assert_is_not_null(overlay)
	assert_true(overlay.visible)
	var reveal_preview := hub.find_child("RecruitRevealPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(reveal_preview)
	assert_eq(reveal_preview.get_merc(), GameState.roster[2])
	assert_true(reveal_preview.is_using_models())
	var reveal_stats := hub.find_child("RevealStatsLabel", true, false) as Label
	assert_true(reveal_stats.text.contains("Marksman"))
	assert_true(reveal_stats.text.contains("12 Gauge Shotgun"))
	assert_true(reveal_stats.text.contains(GameState.roster[2].rarity.capitalize()))
	var reveal_label := hub.find_child("RevealLabel", true, false) as Label
	assert_true(reveal_label.visible)
	assert_true(reveal_label.text.contains("NEW RECRUIT"))
	assert_eq(main_preview.get_merc(), GameState.roster[2])
	assert_true(recruit.disabled)
	assert_true(recruit.text.contains("ROSTER FULL"))
	assert_eq(_chip_text(capacity), "ROSTER 3 / 3")

	var persisted: Dictionary = GameState.save_service.load_profile()
	var persisted_profile: Dictionary = persisted.get("profile", {})
	assert_eq(str(persisted_profile.get("active_merc_uuid", "")), GameState.roster[2].merc_uuid)
	assert_eq((persisted_profile.get("roster", []) as Array).size(), 3)

	var dismiss := hub.find_child("RevealDismissButton", true, false) as Button
	assert_is_not_null(dismiss)
	dismiss.pressed.emit()
	assert_false(overlay.visible)
	assert_false(reveal_label.visible)
	hub.free()


func test_hub_empty_roster_and_class_switch_states() -> void:
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	var preview := hub.find_child("ModelPreview", true, false) as MercenaryModelPreview
	assert_false(preview.visible)
	assert_is_null(preview.get_merc())
	var empty_label := hub.find_child("EmptyRosterLabel", true, false) as Label
	assert_true(empty_label.visible)
	var roster_box := hub.find_child("RosterBox", true, false) as VBoxContainer
	assert_eq(roster_box.get_child_count(), 0)
	var detail := hub.find_child("ClassDetail", true, false) as Label
	var recruit := hub.find_child("RecruitButton", true, false) as Button
	assert_false(recruit.disabled)
	assert_eq(recruit.text, "RECRUIT VANGUARD")
	var support_btn := hub.find_child("ClassButton_support", true, false) as Button
	support_btn.pressed.emit()
	assert_eq(recruit.text, "RECRUIT SUPPORT")
	assert_true(detail.text.contains(".45 ACP Pistol"))
	assert_true(detail.text.contains("Gear slots 2"))

	recruit.pressed.emit()
	assert_eq(GameState.roster.size(), 1)
	assert_true(preview.visible)
	assert_eq(preview.get_merc(), GameState.roster[0])
	assert_false(empty_label.visible)
	assert_false(recruit.disabled)
	assert_eq(recruit.text, "RECRUIT SUPPORT")
	var overlay := hub.find_child("RecruitRevealOverlay", true, false) as Control
	assert_true(overlay.visible)
	hub.free()


func test_armory_showroom_roster_switch_loadout_feedback_and_contracts() -> void:
	var armory: Control = (load("res://game/src/ui/armory.tscn") as PackedScene).instantiate() as Control
	armory.call("_ready")
	assert_is_not_null(armory.theme)
	assert_is_not_null(armory.find_child("Backdrop", true, false))
	assert_is_not_null(armory.find_child("BackToHubButton", true, false))
	var preview := armory.find_child("ModelPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(preview)
	assert_eq(preview.get_merc(), GameState.roster[0])
	assert_true(preview.is_using_models())
	var readiness := armory.find_child("ReadinessChip", true, false) as PanelContainer
	assert_eq(_chip_text(readiness), "READY TO DEPLOY")

	var equip := armory.find_child("EquipButton", true, false) as Button
	var unequip := armory.find_child("UnequipButton", true, false) as Button
	var feedback := armory.find_child("LoadoutFeedback", true, false) as Label
	equip.pressed.emit()
	assert_eq(GameState.roster[0].equipment.size(), 1)
	assert_true(feedback.text.contains("Equipped"))
	equip.pressed.emit()
	assert_eq(GameState.roster[0].equipment.size(), 1)
	assert_true(feedback.text.contains("already equipped"))
	unequip.pressed.emit()
	assert_eq(GameState.roster[0].equipment.size(), 0)
	assert_true(feedback.text.contains("Unequipped"))

	var roster_box := armory.find_child("RosterBox", true, false) as VBoxContainer
	assert_eq(roster_box.get_child_count(), 2)
	var second_row := roster_box.get_child(1) as Button
	second_row.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_eq(preview.get_merc(), GameState.roster[1])
	var loadout_label := armory.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout_label.text.contains(GameState.roster[1].display_name()))
	assert_true(loadout_label.text.contains(".45 ACP Pistol"))
	assert_true(loadout_label.text.contains("Equipped [0/2]"))
	assert_true(feedback.text.contains("Active mercenary set to"))

	var cards_box := armory.find_child("ContractCards", true, false) as VBoxContainer
	assert_greater_equal(cards_box.get_child_count(), 2)
	var content := ContentService.new()
	var first_contract: ContractData = GameState.active_contract
	assert_is_not_null(first_contract)
	assert_ne(first_contract.mission_id, "")
	var first_mission := content.get_mission(first_contract.mission_id)
	assert_false(first_mission.is_empty())
	var first_mission_name := str(first_mission.get("name", ""))
	var card0 := cards_box.get_child(0) as Button
	assert_is_not_null(card0)
	assert_true(card0.text.contains(first_contract.id.to_upper()))
	assert_true(card0.text.contains(first_mission_name))
	assert_true(card0.text.contains("[SELECTED]"))
	assert_true(card0.text.contains("STANDARD") or card0.text.contains("HARD"))
	assert_eq(GameState.active_contract.id, first_contract.id)
	var checklist := armory.find_child("DeployChecklist", true, false) as Label
	assert_true(checklist.text.contains("DEPLOYMENT CHECK"))
	assert_true(checklist.text.contains("[OK] Active merc"))
	assert_true(checklist.text.contains("[OK] Contract"))
	var deploy := armory.find_child("DeployButton", true, false) as Button
	assert_false(deploy.disabled)
	assert_true(deploy.text.contains("DEPLOY SELECTED CONTRACT"))

	var card1 := cards_box.get_child(1) as Button
	card1.pressed.emit()
	assert_ne(GameState.active_contract.id, first_contract.id)
	assert_ne(GameState.active_contract.mission_id, first_contract.mission_id)
	var second_mission := content.get_mission(GameState.active_contract.mission_id)
	assert_false(second_mission.is_empty())
	cards_box = armory.find_child("ContractCards", true, false) as VBoxContainer
	var selected_card := cards_box.get_child(1) as Button
	assert_true(selected_card.text.contains("[SELECTED]"))
	assert_true(selected_card.text.contains(str(second_mission.get("name", ""))))
	var detail := armory.find_child("ContractDetailLabel", true, false) as Label
	assert_true(detail.text.contains("Active merc:"))
	assert_true(detail.text.contains(GameState.roster[1].display_name()))
	assert_true(detail.text.contains(str(second_mission.get("name", ""))))
	assert_true(detail.text.contains("Objectives:"))
	assert_true(detail.text.contains("Enemy forces:"))
	armory.free()


func test_armory_empty_roster_gating_and_messages() -> void:
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var armory: Control = (load("res://game/src/ui/armory.tscn") as PackedScene).instantiate() as Control
	armory.call("_ready")
	var preview := armory.find_child("ModelPreview", true, false) as MercenaryModelPreview
	assert_false(preview.visible)
	var portrait := armory.find_child("PortraitPreview", true, false) as MercenaryPortrait
	assert_false(portrait.visible)
	var loadout_label := armory.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout_label.text.contains("No mercenaries"))
	var deploy := armory.find_child("DeployButton", true, false) as Button
	assert_true(deploy.disabled)
	assert_true(deploy.text.contains("Recruit"))
	var readiness := armory.find_child("ReadinessChip", true, false) as PanelContainer
	assert_eq(_chip_text(readiness), "NO MERCENARY")
	var checklist := armory.find_child("DeployChecklist", true, false) as Label
	assert_true(checklist.text.contains("[--] Active merc"))
	armory.call("_equip_selected")
	var feedback := armory.find_child("LoadoutFeedback", true, false) as Label
	assert_eq(feedback.text, "No mercenary selected.")
	armory.call("_unequip_selected")
	assert_eq(feedback.text, "No mercenary selected.")
	armory.call("_deploy_selected")
	var status := armory.find_child("ContractStatus", true, false) as Label
	assert_true(status.text.contains("Recruit a mercenary before deploying."))
	armory.free()


func test_lobby_builds_themed_ui_and_active_merc_preview() -> void:
	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	assert_is_not_null(lobby.theme)
	assert_is_not_null(lobby.find_child("Backdrop", true, false))
	assert_is_not_null(lobby.find_child("HostButton", true, false))
	assert_is_not_null(lobby.find_child("JoinButton", true, false))
	assert_is_not_null(lobby.find_child("LockButton", true, false))
	var start := lobby.find_child("StartButton", true, false) as Button
	assert_is_not_null(start)
	assert_true(start.disabled)
	var preview := lobby.find_child("LobbyMercPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(preview)
	assert_true(preview.compact)
	assert_true(preview.visible)
	assert_eq(preview.get_merc(), GameState.get_active_merc())
	var summary := lobby.find_child("ActiveMercSummary", true, false) as Label
	assert_true(summary.text.contains(GameState.get_active_merc().display_name()))
	var players_label := lobby.find_child("PlayersLabel", true, false) as Label
	assert_true(players_label.text.contains("Version:"))
	assert_true((lobby.find_child("LobbyStatus", true, false) as Label).text != "")
	lobby.free()


func test_results_builds_debrief_and_3d_manifest_for_outcomes() -> void:
	GameState.last_result = "completed"
	GameState.active_contract = ContractData.new("contract_0", "wwii", false, 1.0)
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_is_not_null(results.theme)
	assert_is_not_null(results.find_child("Backdrop", true, false))
	assert_eq((results.find_child("Title", true, false) as Label).text, "MISSION COMPLETE")
	assert_true((results.find_child("ResultSummary", true, false) as Label).text.contains("COMPLETED"))
	var chip := results.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(chip), "COMPLETED")
	var manifest := results.find_child("RosterManifest", true, false) as VBoxContainer
	assert_eq(manifest.get_child_count(), 2)
	var first_card := manifest.get_child(0) as PanelContainer
	var card_preview := first_card.find_child("ManifestModel", true, false) as MercenaryModelPreview
	assert_is_not_null(card_preview)
	assert_true(card_preview.compact)
	assert_eq(card_preview.get_merc(), GameState.roster[0])
	var deploy_again := results.find_child("DeployAgainButton", true, false) as Button
	assert_false(deploy_again.disabled)
	assert_true((results.find_child("NextStepLabel", true, false) as Label).text.contains("NEXT STEP"))
	results.free()

	GameState.last_result = "all_dead"
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var failed: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	failed.call("_ready")
	assert_eq((failed.find_child("Title", true, false) as Label).text, "KIA - MISSION FAILED")
	var failed_chip := failed.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(failed_chip), "ALL DEAD")
	var empty_manifest := failed.find_child("RosterManifest", true, false) as VBoxContainer
	assert_eq(empty_manifest.get_child_count(), 1)
	assert_is_not_null(failed.find_child("EmptyManifestLabel", true, false))
	var failed_deploy := failed.find_child("DeployAgainButton", true, false) as Button
	assert_true(failed_deploy.disabled)
	assert_true((failed.find_child("NextStepLabel", true, false) as Label).text.contains("recruit"))
	failed.free()


func test_settings_builds_controls_and_saves_preferences() -> void:
	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	assert_is_not_null(settings.theme)
	assert_is_not_null(settings.find_child("Backdrop", true, false))
	var controls := settings.find_child("ControlsList", true, false) as VBoxContainer
	assert_eq(controls.get_child_count(), 6)
	var sens_label := settings.find_child("SensitivityLabel", true, false) as Label
	assert_true(sens_label.text.contains("1.00"))
	var slider := settings.find_child("SensitivitySlider", true, false) as HSlider
	slider.value = 1.5
	settings.call("_on_sensitivity_changed", 1.5)
	assert_eq(sens_label.text, "Mouse sensitivity: 1.50")
	var status := settings.find_child("SettingsStatus", true, false) as Label
	assert_true(status.text.contains("not saved yet"))
	var fullscreen := settings.find_child("FullscreenToggle", true, false) as CheckButton
	fullscreen.button_pressed = false
	settings.call("_on_fullscreen_toggled", false)
	assert_true(status.text.contains("Fullscreen"))
	settings.call("_save")
	assert_eq(status.text, "Settings saved.")
	var saved: Dictionary = GameState.save_service.load_profile()
	var saved_settings: Dictionary = saved.get("settings", {})
	assert_in_delta(float(saved_settings.get("mouse_sensitivity", 0.0)), 1.5, 0.001)
	assert_false(bool(saved_settings.get("fullscreen", true)))
	settings.free()


func test_boot_layout_uses_theme_and_mentions_active_operative() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	assert_is_not_null(boot.theme)
	assert_is_not_null(boot.find_child("Backdrop", true, false))
	assert_is_not_null(boot.find_child("PlayButton", true, false))
	assert_is_not_null(boot.find_child("LobbyButton", true, false))
	assert_is_not_null(boot.find_child("SettingsButton", true, false))
	assert_is_not_null(boot.find_child("CheckUpdatesButton", true, false))
	var update_btn := boot.find_child("UpdateRestartButton", true, false) as Button
	assert_is_not_null(update_btn)
	assert_true(update_btn.disabled)
	assert_is_not_null(boot.find_child("QuitButton", true, false))
	var preview := boot.find_child("BootModelPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(preview)
	assert_true(preview.visible)
	assert_eq(preview.get_merc(), GameState.get_active_merc())
	assert_true(preview.is_using_models())
	var summary := boot.find_child("BootOperativeSummary", true, false) as Label
	assert_true(summary.text != "")
	boot.free()

	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var empty_boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	empty_boot.call("_build_ui")
	var empty_preview := empty_boot.find_child("BootModelPreview", true, false) as MercenaryModelPreview
	assert_false(empty_preview.visible)
	var empty_summary := empty_boot.find_child("BootOperativeSummary", true, false) as Label
	assert_true(empty_summary.text.contains("No active mercenary"))
	empty_boot.free()


func test_hub_shows_player_level_xp_and_specialization_progress() -> void:
	GameState.player_xp = 120
	GameState.player_level = 2
	GameState.roster[0].class_type = "vanguard"
	GameState.roster[0].level = 5
	GameState.roster[0].xp = 812
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	var player_chip := hub.find_child("PlayerLevelChip", true, false) as PanelContainer
	assert_is_not_null(player_chip)
	assert_eq(_chip_text(player_chip), "PLAYER LV 2")
	var progress := hub.find_child("PlayerProgressLabel", true, false) as Label
	assert_is_not_null(progress)
	assert_true(progress.text.contains("Player XP: 120"))
	assert_true(progress.text.contains("20 / 150 to next level"))
	var spec_label := hub.find_child("SpecializationLabel", true, false) as Label
	assert_is_not_null(spec_label)
	assert_true(spec_label.text.contains("Shield Mastery"))
	assert_true(spec_label.text.contains("+5% mission XP"))
	assert_true(spec_label.text.contains("Weapon Specialist at Lv 10"))
	GameState.player_xp = 260
	GameState.player_level = 3
	hub.call("_refresh")
	assert_eq(_chip_text(player_chip), "PLAYER LV 3")
	assert_true(progress.text.contains("Player XP: 260"))
	hub.free()


func test_armory_shows_player_progress_and_specialization_progress() -> void:
	GameState.player_xp = 120
	GameState.player_level = 2
	GameState.roster[0].class_type = "vanguard"
	GameState.roster[0].level = 10
	GameState.roster[0].xp = 7500
	var armory: Control = (load("res://game/src/ui/armory.tscn") as PackedScene).instantiate() as Control
	armory.call("_ready")
	var player_chip := armory.find_child("PlayerLevelChip", true, false) as PanelContainer
	assert_is_not_null(player_chip)
	assert_eq(_chip_text(player_chip), "PLAYER LV 2")
	var progress := armory.find_child("PlayerProgressLabel", true, false) as Label
	assert_is_not_null(progress)
	assert_true(progress.text.contains("Player XP: 120"))
	var loadout := armory.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout.text.contains("Specializations: Shield Mastery, Weapon Specialist"))
	assert_true(loadout.text.contains("+15% mission XP"))
	assert_true(loadout.text.contains("All class specializations unlocked."))
	armory.free()


func test_results_shows_rewards_player_progression_and_specialization_unlock() -> void:
	GameState.roster.clear()
	var merc := MercenaryData.new("reward-merc", "vanguard", "common", 4)
	merc.xp = 700
	merc.state = "extracted"
	merc.name = "Ada Falk"
	merc.callsign = "Ghost"
	GameState.roster.append(merc)
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.active_contract = ContractData.new("contract_1", "wwii", false, 1.0)
	GameState.player_xp = 60
	GameState.player_level = 1
	var summary := ProgressionRules.apply_mission_rewards(GameState.roster, "completed", 1.0, false, GameState.player_xp)
	GameState.player_xp = int(summary.get("player_xp_after", 0))
	GameState.player_level = int(summary.get("player_level_after", 1))
	GameState.last_reward_summary = summary
	GameState.last_result = "completed"
	merc.state = "active"

	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_eq((results.find_child("Title", true, false) as Label).text, "MISSION COMPLETE")
	var summary_label := results.find_child("ResultSummary", true, false) as Label
	assert_true(summary_label.text.contains("Result: COMPLETED"))
	var rewards_label := results.find_child("RewardSummaryLabel", true, false) as Label
	assert_is_not_null(rewards_label)
	assert_true(rewards_label.text.contains("120 base XP per extracted survivor"))
	assert_true(rewards_label.text.contains("Squad XP gained: 120"))
	assert_true(rewards_label.text.contains("Player XP gained: 60"))
	var player_label := results.find_child("PlayerProgressLabel", true, false) as Label
	assert_is_not_null(player_label)
	assert_true(player_label.text.contains("Player Level 1 -> 2 (LEVEL UP!)"))
	assert_true(player_label.text.contains("Player XP 60 -> 120 (+60)"))
	var unlocks_label := results.find_child("UnlockedSpecializationsLabel", true, false) as Label
	assert_is_not_null(unlocks_label)
	assert_true(unlocks_label.text.contains("Shield Mastery (+5% mission XP)"))
	assert_true(unlocks_label.text.contains("Ada Falk"))
	var reward_row := results.find_child("ManifestReward_reward-merc", true, false) as Label
	assert_is_not_null(reward_row)
	assert_true(reward_row.text.contains("Reward: +120 XP"))
	assert_true(reward_row.text.contains("Lv 4 -> 5"))
	assert_true(reward_row.text.contains("LEVEL UP!"))
	assert_true(reward_row.text.contains("Unlocked: Shield Mastery (+5% mission XP)"))
	var state_row := results.find_child("ManifestState_reward-merc", true, false) as Label
	assert_is_not_null(state_row)
	assert_true(state_row.text.contains("Extracted"))
	results.free()


func test_results_shows_zero_rewards_for_failed_and_aborted_outcomes() -> void:
	GameState.roster[0].xp = 40
	GameState.roster[0].level = 1
	GameState.player_xp = 40
	GameState.player_level = 1
	GameState.active_contract = ContractData.new("contract_fail", "wwii", true, 1.2)
	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(
		GameState.roster, "failed", 1.2, true, GameState.player_xp
	)
	GameState.last_result = "failed"
	var failed: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	failed.call("_ready")
	assert_eq((failed.find_child("Title", true, false) as Label).text, "MISSION FAILED")
	var failed_chip := failed.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(failed_chip), "FAILED")
	var failed_rewards := failed.find_child("RewardSummaryLabel", true, false) as Label
	assert_true(failed_rewards.text.contains("Rewards: none"))
	assert_true(failed_rewards.text.contains("failed deployments grant no mercenary XP"))
	var failed_player := failed.find_child("PlayerProgressLabel", true, false) as Label
	assert_true(failed_player.text.contains("Player Level 1 -> 1"))
	assert_true(failed_player.text.contains("Player XP 40 -> 40 (+0)"))
	var failed_row := failed.find_child("ManifestReward_%s" % GameState.roster[0].merc_uuid, true, false) as Label
	assert_is_not_null(failed_row)
	assert_true(failed_row.text.contains("Reward: none"))
	failed.free()

	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(
		GameState.roster, "aborted", 1.2, true, GameState.player_xp
	)
	GameState.last_result = "aborted"
	var aborted: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	aborted.call("_ready")
	assert_eq((aborted.find_child("Title", true, false) as Label).text, "MISSION ABORTED")
	var aborted_chip := aborted.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(aborted_chip), "ABORTED")
	var aborted_rewards := aborted.find_child("RewardSummaryLabel", true, false) as Label
	assert_true(aborted_rewards.text.contains("Rewards: none"))
	assert_true(aborted_rewards.text.contains("aborted deployments grant no mercenary XP"))
	aborted.free()
