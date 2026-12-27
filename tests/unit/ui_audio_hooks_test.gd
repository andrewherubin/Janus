extends "res://tests/framework/test_case.gd"

## Verifies every menu screen wires UI hover/click sounds through the shared
## theme helpers and that safe presses trigger visible/audible feedback.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const SAVE_PATH := "user://test_ui_audio_hooks_save.json"
const JOURNAL_PATH := "user://test_ui_audio_hooks_journal.json"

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
	_cleanup_files()
	GameState.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	var first := RosterRules.recruit_merc(921, 2, "vanguard")
	var second := RosterRules.recruit_merc(922, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid
	GameState.last_result = "completed"
	GameState.active_contract = null
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()


func after_each() -> void:
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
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
	_cleanup_files()


func _cleanup_files() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _button(screen: Control, node_name: String) -> Button:
	var button := screen.find_child(node_name, true, false) as Button
	assert_is_not_null(button, "screen should expose button %s" % node_name)
	return button


func _assert_wired(button: Button, expected_sound: String) -> void:
	assert_true(bool(button.get_meta("ui_sound_wired", false)), "%s should be wired for UI sound" % button.name)
	assert_eq(str(button.get_meta("ui_sound", "")), expected_sound, "%s ui_sound meta" % button.name)
	assert_greater(button.get_signal_connection_list("pressed").size(), 0, "%s should have a pressed handler" % button.name)
	assert_greater(button.get_signal_connection_list("mouse_entered").size(), 0, "%s should have hover audio" % button.name)


func test_boot_screen_buttons_wire_hover_and_press_sounds():
	GameState.last_result = ""
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	var play := _button(boot, "PlayButton")
	_assert_wired(play, "ui_confirm")
	var settings_btn := _button(boot, "SettingsButton")
	_assert_wired(settings_btn, "ui_click")
	var quit_btn := _button(boot, "QuitButton")
	_assert_wired(quit_btn, "ui_back")
	AudioManager.reset_play_stats()
	play.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 1, "hovering Boot button plays hover sound")
	settings_btn.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 2)
	assert_eq(AudioManager.get_music_state(), "menu", "menu screens enter menu music state")
	boot.free()


func test_shell_screen_plays_hover_and_safe_tab_press_sounds():
	var hub: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	hub.call("_ready")
	var lock_btn := _button(hub, "DeployLockButton")
	_assert_wired(lock_btn, "ui_confirm")
	var settings_btn := _button(hub, "SettingsButton")
	_assert_wired(settings_btn, "ui_click")
	var tab_recruit := _button(hub, "Tab_recruit")
	_assert_wired(tab_recruit, "ui_click")
	var tab_deploy := _button(hub, "Tab_deploy")
	_assert_wired(tab_deploy, "ui_confirm")
	AudioManager.reset_play_stats()
	var expected := str(tab_recruit.get_meta("ui_sound", "ui_click"))
	tab_recruit.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 1)
	tab_recruit.pressed.emit()
	assert_greater(int(AudioManager.play_counts.get(expected, 0)), 0, "pressing a tab plays its click sound")
	assert_true(AudioRules.ALL_SOUNDS.has(expected))
	hub.free()


func test_shell_armory_equip_controls_play_hover_and_press_sounds():
	var armory: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	armory.call("_ready")
	_button(armory, "DeployLockButton").pressed.emit()
	_button(armory, "ContractLockButton").pressed.emit()
	assert_eq(armory.get("_active_tab"), "armory")
	var deploy_btn := _button(armory, "DeployButton")
	_assert_wired(deploy_btn, "ui_confirm")
	var equip := _button(armory, "EquipButton")
	_assert_wired(equip, "ui_click")
	AudioManager.reset_play_stats()
	equip.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 1)
	equip.pressed.emit()
	var expected := str(equip.get_meta("ui_sound", "ui_click"))
	assert_greater(int(AudioManager.play_counts.get(expected, 0)), 0)
	armory.free()


func test_lobby_screen_buttons_wire_sounds_without_connecting():
	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	var host_btn := _button(lobby, "HostButton")
	_assert_wired(host_btn, "ui_confirm")
	var join_btn := _button(lobby, "JoinButton")
	_assert_wired(join_btn, "ui_click")
	var disconnect_btn := _button(lobby, "DisconnectButton")
	_assert_wired(disconnect_btn, "ui_error")
	var back_btn := _button(lobby, "BackToHubButton")
	_assert_wired(back_btn, "ui_back")
	AudioManager.reset_play_stats()
	join_btn.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 1)
	lobby.free()


func test_settings_and_results_screens_wire_confirm_back_and_save_sounds():
	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	var save_btn := _button(settings, "SaveSettingsButton")
	_assert_wired(save_btn, "ui_confirm")
	var footer_back := _button(settings, "BackToHubFooterButton")
	_assert_wired(footer_back, "ui_back")
	AudioManager.reset_play_stats()
	save_btn.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 1)
	save_btn.pressed.emit()
	assert_eq(AudioManager.play_counts.get("ui_confirm", 0), 1, "saving settings uses the confirm sound")
	settings.free()

	GameState.last_result = "completed"
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	var return_btn := _button(results, "ReturnToHubButton")
	_assert_wired(return_btn, "ui_back")
	var deploy_again := _button(results, "DeployAgainButton")
	_assert_wired(deploy_again, "ui_confirm")
	assert_eq(AudioManager.get_music_state(), "debrief", "results screen enters debrief music state")
	assert_eq(AudioManager.play_counts.get("music_extract_sting", 0), 1, "completed result plays the extract sting")
	AudioManager.reset_play_stats()
	return_btn.mouse_entered.emit()
	assert_eq(AudioManager.play_counts.get("ui_hover", 0), 1)
	results.free()

	GameState.last_result = "failed"
	var failed: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	failed.call("_ready")
	assert_eq(AudioManager.play_counts.get("music_debrief_sting", 0), 1, "failed result plays the debrief sting")
	failed.free()
