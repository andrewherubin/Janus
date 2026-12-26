extends Control

## Settings / controls screen styled with the shared command-post theme.

var _sens_label: Label
var _sens_slider: HSlider
var _fullscreen: CheckButton
var _status: Label
var _controls_list: VBoxContainer


func _ready() -> void:
	_build_ui()
	_load_values()
	UITheme.request_focus(find_child("SaveSettingsButton", true, false) as Control)


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "SettingsRoot"
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"Janus // Field Manual & Preferences",
		"Settings / Controls",
		"Review the control scheme and tune local display and aim preferences."
	)
	var header_right := header["right"] as HBoxContainer
	var hub_btn := UITheme.make_button("Back to Hub", "secondary", Vector2(118.0, 38.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.tooltip_text = "Return to the Hub roster."
	hub_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	header_right.add_child(hub_btn)
	var menu_top_btn := UITheme.make_button("Main Menu", "ghost", Vector2(94.0, 38.0))
	menu_top_btn.name = "MainMenuButton"
	menu_top_btn.tooltip_text = "Return to the main menu."
	menu_top_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	header_right.add_child(menu_top_btn)

	var body := HBoxContainer.new()
	body.name = "SettingsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITheme.SPACE_MD)
	root.add_child(body)

	# Left: control reference
	var left := UITheme.make_panel("panel", 14)
	left.name = "ControlsPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	var controls_header := UITheme.make_section_header("Controls Reference", "Field manual", UITheme.COLOR_GOLD)
	lv.add_child(controls_header)
	var controls_hint := UITheme.make_label("Default keyboard and mouse bindings used in missions.", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	lv.add_child(controls_hint)

	_controls_list = VBoxContainer.new()
	_controls_list.name = "ControlsList"
	_controls_list.add_theme_constant_override("separation", 6)
	lv.add_child(_controls_list)
	var bindings := [
		["W A S D", "Move"],
		["MOUSE", "Look"],
		["LMB", "Shoot"],
		["R", "Reload"],
		["E (HOLD)", "Interact / Capture / Revive / Extract"],
		["ESC", "Pause / Menu (in mission)"],
	]
	for binding in bindings:
		var row := PanelContainer.new()
		var row_style := UITheme.panel_box(UITheme.COLOR_PANEL_ALT, UITheme.COLOR_BORDER_SOFT, 1, 6, 7)
		row_style.border_width_left = 2
		row_style.border_color = UITheme.COLOR_BORDER
		row.add_theme_stylebox_override("panel", row_style)
		var row_box := HBoxContainer.new()
		row_box.add_theme_constant_override("separation", 10)
		row.add_child(row_box)
		var key_chip := UITheme.make_keycap(str(binding[0]), UITheme.COLOR_GOLD)
		key_chip.custom_minimum_size = Vector2(108.0, 0.0)
		row_box.add_child(key_chip)
		var action_label := UITheme.make_label(str(binding[1]), UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row_box.add_child(action_label)
		_controls_list.add_child(row)

	var tip_panel := UITheme.make_panel("alt", 10)
	tip_panel.name = "SettingsTipPanel"
	tip_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(tip_panel)
	var tip_col := VBoxContainer.new()
	tip_col.add_theme_constant_override("separation", 4)
	tip_panel.add_child(tip_col)
	tip_col.add_child(UITheme.make_label("FIELD NOTE", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	var tip_label := UITheme.make_label(
		"Tip: Lower mouse sensitivity for long-range marksman shots; raise it for fast close-quarters turns. Settings are stored in your local profile only.",
		UITheme.FONT_SMALL,
		UITheme.COLOR_MUTED,
		true
	)
	tip_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tip_col.add_child(tip_label)

	# Right: settings form
	var right := UITheme.make_panel("hero", 14)
	right.name = "PreferencesPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	var prefs_header := UITheme.make_section_header("Game Settings", "Local profile only", UITheme.COLOR_GOLD)
	rv.add_child(prefs_header)

	var aim_panel := UITheme.make_panel("inset", 10)
	aim_panel.name = "AimSettingsPanel"
	rv.add_child(aim_panel)
	var aim_v := VBoxContainer.new()
	aim_v.add_theme_constant_override("separation", 5)
	aim_panel.add_child(aim_v)
	aim_v.add_child(UITheme.make_label("AIM / MOUSE", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_sens_label = UITheme.make_label("Mouse sensitivity: 1.00", 18, UITheme.COLOR_TEXT, false)
	_sens_label.name = "SensitivityLabel"
	aim_v.add_child(_sens_label)

	_sens_slider = HSlider.new()
	_sens_slider.name = "SensitivitySlider"
	_sens_slider.min_value = 0.05
	_sens_slider.max_value = 2.0
	_sens_slider.step = 0.05
	_sens_slider.value = 1.0
	_sens_slider.custom_minimum_size = Vector2(420.0, 28.0)
	_sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sens_slider.focus_mode = Control.FOCUS_ALL
	_sens_slider.tooltip_text = "Adjust look speed for aiming."
	_sens_slider.value_changed.connect(_on_sensitivity_changed)
	aim_v.add_child(_sens_slider)

	var ends := HBoxContainer.new()
	ends.add_theme_constant_override("separation", 8)
	aim_v.add_child(ends)
	var slow_label := UITheme.make_label("0.05  SLOW / PRECISE", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
	slow_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ends.add_child(slow_label)
	var fast_label := UITheme.make_label("2.00  FAST", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
	fast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ends.add_child(fast_label)

	var divider := UITheme.make_divider()
	rv.add_child(divider)

	var display_panel := UITheme.make_panel("inset", 10)
	display_panel.name = "DisplaySettingsPanel"
	rv.add_child(display_panel)
	var display_v := VBoxContainer.new()
	display_v.add_theme_constant_override("separation", 4)
	display_panel.add_child(display_v)
	display_v.add_child(UITheme.make_label("DISPLAY", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_fullscreen = CheckButton.new()
	_fullscreen.name = "FullscreenToggle"
	_fullscreen.text = "Fullscreen (recommended)"
	_fullscreen.focus_mode = Control.FOCUS_ALL
	_fullscreen.tooltip_text = "Apply fullscreen immediately; save to keep it."
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	display_v.add_child(_fullscreen)
	var display_hint := UITheme.make_label(
		"Fullscreen changes apply immediately so you can preview them. Click Save Settings to keep them for next launch.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	display_v.add_child(display_hint)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)

	var status_panel := UITheme.make_panel("alt", 10)
	status_panel.name = "SettingsStatusPanel"
	rv.add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	status_panel.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_GOLD, 7.0))
	_status = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_SUCCESS, true)
	_status.name = "SettingsStatus"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status)

	var actions := HBoxContainer.new()
	actions.name = "SettingsActions"
	actions.add_theme_constant_override("separation", 8)
	rv.add_child(actions)

	var save_btn := UITheme.make_button("Save Settings", "primary", Vector2(154.0, 42.0))
	save_btn.name = "SaveSettingsButton"
	save_btn.tooltip_text = "Write aim and display preferences to your local profile."
	save_btn.pressed.connect(_save)
	actions.add_child(save_btn)

	var back_btn := UITheme.make_button("Back to Hub", "secondary", Vector2(130.0, 42.0))
	back_btn.name = "BackToHubFooterButton"
	back_btn.tooltip_text = "Return to the Hub roster."
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	actions.add_child(back_btn)

	var menu_btn := UITheme.make_button("Main Menu", "ghost", Vector2(110.0, 42.0))
	menu_btn.name = "MainMenuFooterButton"
	menu_btn.tooltip_text = "Return to the main menu."
	menu_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	actions.add_child(menu_btn)
	UITheme.play_entrance(root, 0.0, 0.18)


func _load_values() -> void:
	var settings: Dictionary = GameState.profile.get("settings", {})
	var sens := float(settings.get("mouse_sensitivity", 1.0))
	_sens_slider.value = clampf(sens, 0.05, 2.0)
	_fullscreen.button_pressed = bool(settings.get("fullscreen", true))
	_update_sens_label()
	_status.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS)
	_status.text = "Settings are saved locally on this PC. Changes apply when you click Save Settings."


func _update_sens_label() -> void:
	_sens_label.text = "Mouse sensitivity: %.2f" % float(_sens_slider.value)


func _on_sensitivity_changed(_value: float) -> void:
	_update_sens_label()
	_status.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
	_status.text = "Sensitivity changed (not saved yet)."


func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_fullscreen(pressed)
	_status.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
	_status.text = "Fullscreen %s (not saved yet)." % ("enabled" if pressed else "disabled")


func _apply_fullscreen(enabled: bool) -> void:
	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _save() -> void:
	var settings: Dictionary = GameState.profile.get("settings", {})
	settings["mouse_sensitivity"] = float(_sens_slider.value)
	settings["fullscreen"] = bool(_fullscreen.button_pressed)
	GameState.profile["settings"] = settings
	var ok := GameState.save()
	_apply_fullscreen(_fullscreen.button_pressed)
	_status.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS if ok else UITheme.COLOR_DANGER)
	_status.text = "Settings saved." if ok else "Save failed."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
