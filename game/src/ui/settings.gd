extends Control

## Simple playtest settings/controls screen.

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
	bg.color = Color(0.07, 0.08, 0.09, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "SETTINGS / CONTROLS"
	title.add_theme_font_size_override("font_size", 32)
	vbox.add_child(title)

	var controls := Label.new()
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.text = "Controls: WASD move | Mouse look | LMB shoot | R reload | E interact | Esc abort/back"
	vbox.add_child(controls)

	_sens_label = Label.new()
	vbox.add_child(_sens_label)

	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.05
	_sens_slider.max_value = 2.0
	_sens_slider.step = 0.05
	_sens_slider.value = 1.0
	_sens_slider.custom_minimum_size = Vector2(320, 24)
	_sens_slider.value_changed.connect(_on_sensitivity_changed)
	vbox.add_child(_sens_slider)

	_fullscreen = CheckButton.new()
	_fullscreen.text = "Fullscreen"
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	vbox.add_child(_fullscreen)

	var save_btn := Button.new()
	save_btn.text = "Save Settings"
	save_btn.pressed.connect(_save)
	vbox.add_child(save_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Hub"
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	vbox.add_child(back_btn)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)


func _load_values() -> void:
	var settings: Dictionary = GameState.profile.get("settings", {})
	var sens := float(settings.get("mouse_sensitivity", 1.0))
	_sens_slider.value = clampf(sens, 0.05, 2.0)
	_fullscreen.button_pressed = bool(settings.get("fullscreen", false))
	_update_sens_label()
	_status.text = "Settings are saved locally."


func _update_sens_label() -> void:
	_sens_label.text = "Mouse sensitivity: %.2f" % float(_sens_slider.value)


func _on_sensitivity_changed(_value: float) -> void:
	_update_sens_label()


func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_fullscreen(pressed)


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
	_status.text = "Saved." if ok else "Save failed."
