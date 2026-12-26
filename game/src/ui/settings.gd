extends Control

## Settings / controls screen.

var _sens_label: Label
var _sens_slider: HSlider
var _fullscreen: CheckButton
var _status: Label


func _ready() -> void:
	_build_ui()
	_load_values()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.07, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.12, 0.95)
	style.border_color = Color(0.45, 0.48, 0.36, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "SETTINGS / CONTROLS"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	vbox.add_child(title)

	var controls_title := Label.new()
	controls_title.text = "Controls"
	controls_title.add_theme_font_size_override("font_size", 20)
	controls_title.add_theme_color_override("font_color", Color(0.90, 0.90, 0.84, 1))
	vbox.add_child(controls_title)

	var controls := Label.new()
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.text = "WASD  Move\nMouse  Look\nLeft Click  Shoot\nR  Reload\nE (Hold)  Interact / Capture / Revive / Extract\nEsc  Pause / Menu (in mission)\n\nTip: Mouse sensitivity and fullscreen can be changed below."
	vbox.add_child(controls)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	_sens_label = Label.new()
	_sens_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_sens_label)

	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.05
	_sens_slider.max_value = 2.0
	_sens_slider.step = 0.05
	_sens_slider.value = 1.0
	_sens_slider.custom_minimum_size = Vector2(420, 28)
	_sens_slider.value_changed.connect(_on_sensitivity_changed)
	vbox.add_child(_sens_slider)

	_fullscreen = CheckButton.new()
	_fullscreen.text = "Fullscreen (recommended)"
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	vbox.add_child(_fullscreen)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	vbox.add_child(actions)

	var save_btn := Button.new()
	save_btn.text = "Save Settings"
	save_btn.pressed.connect(_save)
	actions.add_child(save_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Hub"
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	actions.add_child(back_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	actions.add_child(menu_btn)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(0.8, 0.86, 0.72, 1))
	vbox.add_child(_status)


func _load_values() -> void:
	var settings: Dictionary = GameState.profile.get("settings", {})
	var sens := float(settings.get("mouse_sensitivity", 1.0))
	_sens_slider.value = clampf(sens, 0.05, 2.0)
	_fullscreen.button_pressed = bool(settings.get("fullscreen", true))
	_update_sens_label()
	_status.text = "Settings are saved locally on this PC. Changes apply when you click Save Settings."


func _update_sens_label() -> void:
	_sens_label.text = "Mouse sensitivity: %.2f" % float(_sens_slider.value)


func _on_sensitivity_changed(_value: float) -> void:
	_update_sens_label()
	_status.text = "Sensitivity changed (not saved yet)."


func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_fullscreen(pressed)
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
	_status.text = "Settings saved." if ok else "Save failed."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
