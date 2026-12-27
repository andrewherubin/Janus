extends "res://tests/framework/test_case.gd"

## Persisted audio/aim/display/accessibility/keybind settings tests: settings
## screen controls, game-state normalize/apply/save, key rebinding, high-contrast
## UI helpers and mission runtime application (FOV/invert-Y/reduced-motion).

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const MissionScript = preload("res://game/src/ui/mission.gd")
const SAVE_PATH := "user://test_audio_settings_save.json"
const JOURNAL_PATH := "user://test_audio_settings_journal.json"
const FRAME := 1.0 / 60.0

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
	var merc := RosterRules.recruit_merc(901, 2, "vanguard")
	GameState.roster.append(merc)
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.last_result = ""
	GameState.active_contract = null
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()
	AudioRules.apply_keybinds(AudioRules.default_keybinds(), true)


func after_each() -> void:
	AudioRules.apply_keybinds(AudioRules.default_keybinds(), true)
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()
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
	_cleanup_files()


func _cleanup_files() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_audio_settings_save.json.bak."):
			names.append("user://" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func _key_event(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	event.echo = false
	return event


func _input_keycodes(action: String) -> Array:
	var codes: Array = []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
	return codes


func _make_settings() -> Control:
	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	return settings


func test_settings_screen_exposes_audio_aim_display_accessibility_and_rebind_controls():
	var settings := _make_settings()
	assert_is_not_null(settings.theme)
	for node_name in [
		"ControlsPanel", "PreferencesPanel", "AudioSettingsPanel", "AimSettingsPanel",
		"DisplaySettingsPanel", "SettingsStatusPanel", "SettingsActions", "RebindPanel",
		"RebindGrid", "DisplayGrid", "ControlsList", "MasterVolumeSlider", "MusicVolumeSlider",
		"SFXVolumeSlider", "AmbientVolumeSlider", "UIVolumeSlider", "MuteToggle",
		"SensitivitySlider", "SensitivityLabel", "FovSlider", "FovLabel", "InvertYToggle",
		"FullscreenToggle", "VSyncToggle", "HighContrastToggle", "ReducedMotionToggle",
		"SubtitlesToggle", "ResetKeybindsButton", "SaveSettingsButton", "SettingsStatus",
	]:
		assert_is_not_null(settings.find_child(node_name, true, false), "missing settings control %s" % node_name)
	for action in AudioRules.KEYBIND_ACTIONS:
		assert_is_not_null(settings.find_child("Rebind_%s" % action, true, false), "missing rebind button for %s" % action)
	assert_eq((settings.find_child("RebindGrid", true, false) as GridContainer).get_child_count(), AudioRules.KEYBIND_ACTIONS.size())
	assert_eq((settings.find_child("ControlsList", true, false) as VBoxContainer).get_child_count(), 6)

	var master := settings.find_child("MasterVolumeSlider", true, false) as HSlider
	assert_in_delta(master.min_value, 0.0, 0.0001)
	assert_in_delta(master.max_value, 100.0, 0.0001)
	assert_in_delta(master.value, 80.0, 0.0001)
	var fov := settings.find_child("FovSlider", true, false) as HSlider
	assert_in_delta(fov.min_value, AudioRules.FOV_MIN, 0.0001)
	assert_in_delta(fov.max_value, AudioRules.FOV_MAX, 0.0001)
	assert_in_delta(fov.value, AudioRules.FOV_DEFAULT, 0.0001)
	var sens := settings.find_child("SensitivitySlider", true, false) as HSlider
	assert_greater_equal(sens.custom_minimum_size.y, 28.0)
	var fullscreen := settings.find_child("FullscreenToggle", true, false) as CheckButton
	assert_true(fullscreen.button_pressed)
	var vsync := settings.find_child("VSyncToggle", true, false) as CheckButton
	assert_true(vsync.button_pressed)
	assert_false((settings.find_child("HighContrastToggle", true, false) as CheckButton).button_pressed)
	assert_false((settings.find_child("ReducedMotionToggle", true, false) as CheckButton).button_pressed)
	assert_true((settings.find_child("SubtitlesToggle", true, false) as CheckButton).button_pressed)
	assert_true((settings.find_child("Rebind_move_forward", true, false) as Button).text.contains("W"))
	assert_true((settings.find_child("Rebind_crouch", true, false) as Button).text.contains("Ctrl"))
	var status := settings.find_child("SettingsStatus", true, false) as Label
	assert_true(status.text.contains("saved locally"))
	settings.free()


func test_settings_save_persists_and_applies_audio_video_accessibility_preferences():
	var settings := _make_settings()
	var master := settings.find_child("MasterVolumeSlider", true, false) as HSlider
	var music := settings.find_child("MusicVolumeSlider", true, false) as HSlider
	var sfx := settings.find_child("SFXVolumeSlider", true, false) as HSlider
	var ambient := settings.find_child("AmbientVolumeSlider", true, false) as HSlider
	var ui := settings.find_child("UIVolumeSlider", true, false) as HSlider
	master.value = 35.0
	settings.call("_on_volume_changed", 35.0, "master_volume", "Master")
	music.value = 40.0
	settings.call("_on_volume_changed", 40.0, "music_volume", "Music")
	sfx.value = 60.0
	settings.call("_on_volume_changed", 60.0, "sfx_volume", "SFX")
	ambient.value = 45.0
	settings.call("_on_volume_changed", 45.0, "ambient_volume", "Ambient")
	ui.value = 50.0
	settings.call("_on_volume_changed", 50.0, "ui_volume", "UI")
	var mute := settings.find_child("MuteToggle", true, false) as CheckButton
	mute.button_pressed = true
	settings.call("_on_mute_toggled", true)
	var sens := settings.find_child("SensitivitySlider", true, false) as HSlider
	sens.value = 1.5
	settings.call("_on_sensitivity_changed", 1.5)
	var fov := settings.find_child("FovSlider", true, false) as HSlider
	fov.value = 92.0
	settings.call("_on_fov_changed", 92.0)
	var invert_y := settings.find_child("InvertYToggle", true, false) as CheckButton
	invert_y.button_pressed = true
	settings.call("_on_generic_toggle", true, "Invert Y")
	var fullscreen := settings.find_child("FullscreenToggle", true, false) as CheckButton
	fullscreen.button_pressed = false
	settings.call("_on_fullscreen_toggled", false)
	var vsync := settings.find_child("VSyncToggle", true, false) as CheckButton
	vsync.button_pressed = false
	settings.call("_on_generic_toggle", false, "VSync")
	var high_contrast := settings.find_child("HighContrastToggle", true, false) as CheckButton
	high_contrast.button_pressed = true
	settings.call("_on_generic_toggle", true, "High contrast")
	var reduced_motion := settings.find_child("ReducedMotionToggle", true, false) as CheckButton
	reduced_motion.button_pressed = true
	settings.call("_on_generic_toggle", true, "Reduced motion")
	var subtitles := settings.find_child("SubtitlesToggle", true, false) as CheckButton
	subtitles.button_pressed = false
	settings.call("_on_generic_toggle", false, "Subtitles")

	var status := settings.find_child("SettingsStatus", true, false) as Label
	assert_true(status.text.contains("not saved yet"), "edits should mark the form dirty")
	assert_true((settings.find_child("SensitivityLabel", true, false) as Label).text.contains("1.50"), "sensitivity label should show 1.50")
	assert_true((settings.find_child("FovLabel", true, false) as Label).text.contains("92"), "FOV label should show 92")
	assert_true((settings.find_child("MasterVolumeLabel", true, false) as Label).text.contains("35%"), "master volume label should show 35%")

	# Live audio preview applies mixed slider/mute values before Save.
	var preview: Dictionary = AudioManager.current_settings()
	assert_in_delta(float(preview.get("master_volume", 0.0)), 35.0, 0.0001)
	assert_in_delta(float(preview.get("music_volume", 0.0)), 40.0, 0.0001)
	assert_in_delta(float(preview.get("sfx_volume", 0.0)), 60.0, 0.0001)
	assert_true(bool(preview.get("muted", false)), "audio preview should pick up the mute toggle")
	assert_true(AudioServer.is_bus_mute(AudioManager.bus_index("Master")), "preview mute should mute the master bus")
	# Not persisted yet.
	assert_true(not GameState.save_service.load_profile().is_empty(), "profile should remain loadable")
	assert_in_delta(float((GameState.save_service.load_profile()["settings"] as Dictionary).get("master_volume", 0.0)), 80.0, 0.0001)

	settings.call("_save")
	assert_eq(status.text, "Settings saved.")
	var loaded: Dictionary = GameState.save_service.load_profile()
	var saved_settings: Dictionary = loaded.get("settings", {})
	assert_in_delta(float(saved_settings.get("master_volume", 0.0)), 35.0, 0.0001)
	assert_in_delta(float(saved_settings.get("music_volume", 0.0)), 40.0, 0.0001)
	assert_in_delta(float(saved_settings.get("sfx_volume", 0.0)), 60.0, 0.0001)
	assert_in_delta(float(saved_settings.get("ambient_volume", 0.0)), 45.0, 0.0001)
	assert_in_delta(float(saved_settings.get("ui_volume", 0.0)), 50.0, 0.0001)
	assert_true(bool(saved_settings.get("muted", false)), "saved mute flag")
	assert_false(bool(saved_settings.get("sound_enabled", true)), "legacy sound_enabled mirrors mute")
	assert_in_delta(float(saved_settings.get("mouse_sensitivity", 0.0)), 1.5, 0.001)
	assert_in_delta(float(saved_settings.get("fov", 0.0)), 92.0, 0.001)
	assert_true(bool(saved_settings.get("invert_y", false)), "saved invert_y flag")
	assert_false(bool(saved_settings.get("fullscreen", true)), "saved fullscreen flag")
	assert_false(bool(saved_settings.get("vsync", true)), "saved vsync flag")
	assert_true(bool(saved_settings.get("high_contrast", false)), "saved high_contrast flag")
	assert_true(bool(saved_settings.get("reduced_motion", false)), "saved reduced_motion flag")
	assert_false(bool(saved_settings.get("subtitles", true)), "saved subtitles flag")
	assert_true((saved_settings.get("keybinds", {}) as Dictionary).has("move_forward"), "saved keybinds present")
	var applied: Dictionary = AudioManager.current_settings()
	assert_in_delta(float(applied.get("master_volume", 0.0)), 35.0, 0.0001)
	assert_true(bool(applied.get("muted", false)), "saved mute should reach AudioManager")
	assert_true(AudioServer.is_bus_mute(AudioManager.bus_index("Master")), "master should follow the saved mute setting")
	settings.free()


func test_key_rebinding_capture_cancel_save_and_reset():
	var settings := _make_settings()
	var status := settings.find_child("SettingsStatus", true, false) as Label
	assert_false(bool(settings.call("_handle_rebind_key", _key_event(KEY_F))), "no capture active")

	settings.call("_begin_rebind", "interact")
	assert_true(status.text.contains("Press a key for Interact"))
	settings.call("_input", _key_event(KEY_F))
	var interact_button := settings.find_child("Rebind_interact", true, false) as Button
	assert_true(interact_button.text.contains("F"), "rebind button should show captured key")
	var controls := settings.find_child("ControlsList", true, false) as VBoxContainer
	var interact_row := controls.get_child(4) as PanelContainer
	var keycap_label := interact_row.find_child("KeycapLabel", true, false) as Label
	assert_true(keycap_label.text.contains("F"))
	assert_eq(_input_keycodes("interact"), [KEY_E], "rebinds apply only after saving")
	assert_true(status.text.contains("not saved yet"))

	settings.call("_save")
	assert_eq(_input_keycodes("interact"), [KEY_F], "saved rebind should update the InputMap action")
	var loaded: Dictionary = GameState.save_service.load_profile()
	var binds: Dictionary = (loaded["settings"] as Dictionary).get("keybinds", {})
	assert_eq(int((binds["interact"] as Array)[0]), KEY_F)

	settings.call("_begin_rebind", "jump")
	settings.call("_input", _key_event(KEY_ESCAPE))
	assert_true(status.text.contains("Rebind cancelled."), "Escape should cancel capture")
	assert_true((settings.find_child("Rebind_jump", true, false) as Button).text.contains("Space"))
	assert_false(status.text.contains("not saved yet") and status.text.contains("bound"))

	# Zero keycode events are ignored while capturing.
	settings.call("_begin_rebind", "sprint")
	var empty_key := InputEventKey.new()
	empty_key.pressed = true
	assert_true(bool(settings.call("_handle_rebind_key", empty_key)))
	assert_true(status.text.contains("Press a key for Sprint"))

	settings.call("_reset_keybinds")
	assert_true(status.text.contains("not saved yet"))
	settings.call("_save")
	assert_eq(_input_keycodes("interact"), [KEY_E], "reset restores the default binding after save")
	assert_eq(_input_keycodes("crouch"), [KEY_CTRL, KEY_C])
	var interact_key_label := interact_row.find_child("KeycapLabel", true, false) as Label
	assert_true(interact_key_label.text.contains("E"))
	settings.free()


func test_game_state_update_settings_normalizes_applies_and_persists():
	var defaults: Dictionary = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH).default_profile().get("settings", {})
	for key in ["master_volume", "music_volume", "sfx_volume", "ambient_volume", "ui_volume", "muted", "mouse_sensitivity", "invert_y", "fov", "fullscreen", "vsync", "high_contrast", "reduced_motion", "subtitles", "keybinds"]:
		assert_true(defaults.has(key), "default profile settings missing %s" % key)

	var ok: bool = GameState.update_settings({
		"master_volume": 130.0,
		"music_volume": -10.0,
		"sfx_volume": 55.0,
		"ambient_volume": 65.0,
		"ui_volume": 70.0,
		"fov": 999.0,
		"mouse_sensitivity": 0.001,
		"sound_enabled": false,
		"subtitles": false,
		"vsync": false,
		"difficulty": "hard",
	})
	assert_true(ok)
	var runtime: Dictionary = GameState.runtime_settings()
	assert_in_delta(float(runtime["master_volume"]), 100.0, 0.0001)
	assert_in_delta(float(runtime["music_volume"]), 0.0, 0.0001)
	assert_in_delta(float(runtime["fov"]), 100.0, 0.0001)
	assert_in_delta(float(runtime["mouse_sensitivity"]), AudioRules.SENS_MIN, 0.0001)
	assert_true(bool(runtime["muted"]))
	assert_false(bool(runtime["sound_enabled"]))
	assert_false(bool(runtime["subtitles"]))
	assert_false(bool(runtime["vsync"]))
	assert_eq(str(runtime["difficulty"]), "hard")
	var manager_settings: Dictionary = AudioManager.current_settings()
	assert_in_delta(float(manager_settings["fov"]), 100.0, 0.0001)
	assert_true(bool(manager_settings["muted"]))
	assert_true(AudioServer.is_bus_mute(AudioManager.bus_index("Master")))
	var persisted: Dictionary = GameState.save_service.load_profile()
	var saved_settings: Dictionary = persisted["settings"]
	assert_in_delta(float(saved_settings["master_volume"]), 100.0, 0.0001)
	assert_true(bool(saved_settings["muted"]))
	assert_in_delta(float(saved_settings["sfx_volume"]), 55.0, 0.0001)
	assert_true((saved_settings["keybinds"] as Dictionary).size() == AudioRules.KEYBIND_ACTIONS.size())
	# Persist=false updates/apply without writing the save file again.
	GameState.update_settings({"master_volume": 12.0}, false)
	assert_in_delta(float(AudioManager.current_settings()["master_volume"]), 12.0, 0.0001)
	assert_in_delta(float((GameState.save_service.load_profile()["settings"] as Dictionary)["master_volume"]), 100.0, 0.0001)


func test_high_contrast_theme_and_reduced_motion_mission_hooks():
	var normal_label := UITheme.make_label("Contrast", UITheme.FONT_SMALL, UITheme.COLOR_DIM, false)
	var normal_color := normal_label.get_theme_color("font_color")
	var normal_border := UITheme.panel_box(UITheme.COLOR_PANEL, UITheme.COLOR_BORDER_SOFT, 1, 6, 8)
	var normal_theme := UITheme.build_theme()
	var normal_theme_text := normal_theme.get_color("font_color", "Label")
	assert_false(UITheme.high_contrast_active())
	assert_false(UITheme.reduced_motion_active())

	GameState.update_settings({"high_contrast": true, "reduced_motion": true}, false)
	assert_true(UITheme.high_contrast_active())
	assert_true(UITheme.reduced_motion_active())
	var high_label := UITheme.make_label("Contrast", UITheme.FONT_SMALL, UITheme.COLOR_DIM, false)
	var high_color := high_label.get_theme_color("font_color")
	assert_greater(high_color.get_luminance(), normal_color.get_luminance(), "high contrast should brighten dim text")
	assert_greater_equal(high_color.a, normal_color.a)
	var high_border := UITheme.panel_box(UITheme.COLOR_PANEL, UITheme.COLOR_BORDER_SOFT, 1, 6, 8)
	assert_greater(high_border.border_color.get_luminance(), normal_border.border_color.get_luminance())
	assert_greater_equal(high_border.border_width_top, 2)
	var high_theme := UITheme.build_theme()
	assert_greater(high_theme.get_color("font_color", "Label").get_luminance(), normal_theme_text.get_luminance())
	var map_high := UITheme.accessibility_text_color(UITheme.COLOR_GOLD)
	assert_greater(map_high.get_luminance(), UITheme.COLOR_GOLD.get_luminance())

	GameState.update_settings({
		"fov": 92.0,
		"invert_y": true,
		"reduced_motion": true,
		"mouse_sensitivity": 1.5,
		"master_volume": 60.0,
	}, false)
	var mission: Variant = MissionScript.new()
	mission._apply_runtime_settings()
	assert_in_delta(float(mission._base_fov), 92.0, 0.0001)
	assert_true(bool(mission._invert_y))
	assert_true(bool(mission._reduced_motion))
	assert_in_delta(float(mission._mouse_sensitivity), 0.003, 0.000001)
	assert_in_delta(float(AudioManager.current_settings()["master_volume"]), 60.0, 0.0001)

	var player := CharacterBody3D.new()
	var pivot := Node3D.new()
	mission._player = player
	mission._camera_pivot = pivot
	mission._apply_mouse_look(Vector2(100.0, 50.0))
	assert_in_delta(player.rotation.y, -0.3, 0.001)
	assert_greater(pivot.rotation.x, 0.0, "invert_y should raise the view on downward mouse motion")
	pivot.rotation.x = 0.0
	mission._apply_mouse_look(Vector2(0.0, -100.0))
	assert_less(pivot.rotation.x, 0.0)

	var camera := Camera3D.new()
	camera.fov = 60.0
	mission._camera = camera
	mission._aim_blend = 0.0
	mission._weapon_id = "rifle_m24"
	mission._weapon_params = {}
	mission._weapon_pose = {}
	mission._player_state_by_peer[1] = "alive"
	mission._update_feedback_fx(0.1)
	assert_in_delta(camera.fov, 92.0, 0.05, "hip FOV should follow the configured FOV")

	# Reduced motion scales the view-motion offset and rotation equally.
	var motion_state := _moving_view_state()
	var normal_magnitude := _measure_view_magnitude(motion_state, false)
	var reduced_magnitude := _measure_view_magnitude(motion_state, true)
	assert_greater(normal_magnitude, 0.001)
	assert_in_delta(reduced_magnitude, normal_magnitude * 0.35, 0.0005, "reduced motion should soften camera sway")
	# Mission without invert keeps the original direction.
	GameState.update_settings({"invert_y": false, "fov": AudioRules.FOV_DEFAULT, "reduced_motion": false, "mouse_sensitivity": 1.0}, false)
	pivot.rotation.x = 0.0
	mission._apply_runtime_settings()
	mission._apply_mouse_look(Vector2(0.0, 100.0))
	assert_less(pivot.rotation.x, 0.0, "default mouse look keeps non-inverted pitch")
	player.free()
	pivot.free()
	camera.free()
	mission.free()
	normal_label.free()
	high_label.free()


func _moving_view_state() -> Dictionary:
	var state := ViewMotionRules.initial_state()
	var sample := {
		"active": true,
		"grounded": true,
		"distance": MovementRules.RUN_SPEED * FRAME,
		"velocity_local": Vector2(0.0, MovementRules.RUN_SPEED),
		"yaw": 0.0,
		"crouch_blend": 0.0,
		"aim_blend": 0.0,
		"sprinting": false,
	}
	for i in range(240):
		var frame := ViewMotionRules.step(state, FRAME, sample)
		state = frame["state"]
		if absf((frame["position"] as Vector3).y) > 0.012:
			return state
	return state


func _measure_view_magnitude(motion_state: Dictionary, reduced: bool) -> float:
	var mission: Variant = MissionScript.new()
	var camera := Camera3D.new()
	var pivot := Node3D.new()
	var player := CharacterBody3D.new()
	player.velocity = Vector3(0.0, 0.0, -MovementRules.RUN_SPEED)
	mission._camera = camera
	mission._camera_pivot = pivot
	mission._player = player
	mission._reduced_motion = reduced
	mission._view_motion = motion_state.duplicate(true)
	mission._update_camera_motion(FRAME)
	var magnitude := camera.position.length() + camera.rotation.length()
	camera.free()
	pivot.free()
	player.free()
	mission.free()
	return magnitude
