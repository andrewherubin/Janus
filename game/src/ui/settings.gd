extends Control

## Settings / controls screen styled with the shared command-post theme.
## Visually grouped compact panels; values persist in the local profile and
## apply live through GameState/AudioManager.

var _sens_label: Label
var _sens_slider: HSlider
var _fov_label: Label
var _fov_slider: HSlider
var _invert_y: CheckButton
var _fullscreen: CheckButton
var _vsync: CheckButton
var _high_contrast: CheckButton
var _reduced_motion: CheckButton
var _subtitles: CheckButton
var _quality_preset: OptionButton
var _ui_scale: OptionButton
var _mute_toggle: CheckButton
var _volume_sliders: Dictionary = {}
var _volume_labels: Dictionary = {}
var _status: Label
var _controls_list: VBoxContainer
var _control_key_labels: Dictionary = {}
var _rebind_buttons: Dictionary = {}
var _draft_keybinds: Dictionary = {}
var _rebind_action := ""
var _loading := false


const QUALITY_LABELS: Array[String] = ["Low", "Medium", "High", "Ultra"]
const DEFAULT_QUALITY_PRESET := "high"
const UI_SCALE_LABELS: Array[String] = ["90%", "100%", "110%", "125%"]
const DEFAULT_UI_SCALE := "100%"


## Pure mapping from a quality preset label to renderer parameters. Defaults to
## the High bar (native 1080p, 2048 shadow atlas, 2 splits, medium shadow filter,
## no SSAO) per the WW1 quality standards. Headless callers skip application.
static func quality_parameters(preset: String) -> Dictionary:
	match preset.to_lower():
		"low":
			return {"render_scale": 0.67, "shadow_size": 1024, "shadow_splits": 1, "soft_shadow_filter": 1, "ssao": false, "fsr": true}
		"medium":
			return {"render_scale": 0.85, "shadow_size": 2048, "shadow_splits": 2, "soft_shadow_filter": 2, "ssao": false, "fsr": true}
		"ultra":
			return {"render_scale": 1.0, "shadow_size": 4096, "shadow_splits": 4, "soft_shadow_filter": 3, "ssao": true, "fsr": false}
		_:
			return {"render_scale": 1.0, "shadow_size": 2048, "shadow_splits": 2, "soft_shadow_filter": 2, "ssao": false, "fsr": false}


## UI scale presets map to a whole-interface multiplier driven by the app shell.
static func ui_scale_factor(preset_label: String) -> float:
	match preset_label:
		"90%":
			return 0.9
		"110%":
			return 1.1
		"125%":
			return 1.25
		_:
			return 1.0


func _ready() -> void:
	_build_ui()
	_load_values()
	UITheme.request_focus(find_child("SaveSettingsButton", true, false) as Control)


func _compact_check(text: String, node_name: String, tooltip: String = "") -> CheckButton:
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.text = text
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	if tooltip != "":
		toggle.tooltip_text = tooltip
	return toggle


func _compact_slider(node_name: String, min_value: float, max_value: float, step: float, tooltip: String = "") -> HSlider:
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.custom_minimum_size = Vector2(110.0, 22.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_ALL
	if tooltip != "":
		slider.tooltip_text = tooltip
	return slider


func _build_settings_row(parent: VBoxContainer, name_prefix: String, setting_key: String, slider: HSlider) -> void:
	var row := HBoxContainer.new()
	row.name = "%sRow" % name_prefix
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := UITheme.make_label("%s 80%%" % name_prefix.to_upper(), UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	label.name = "%sVolumeLabel" % name_prefix
	label.custom_minimum_size = Vector2(76.0, 0.0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	row.add_child(slider)
	_volume_labels[setting_key] = label


func _group_header(parent: VBoxContainer, glyph_name: String, text_value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	var glyph := UITheme.make_glyph(glyph_name, 14.0, UITheme.COLOR_BRASS_PALE, 0.9)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	row.add_child(UITheme.make_label(text_value, UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self, "utility")
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "SettingsRoot"
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"JANUS // PREFERENCES",
		"Settings",
		""
	)
	var header_right := header["right"] as HBoxContainer
	var hub_btn := UITheme.make_button("Back", "secondary", Vector2(78.0, 30.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	hub_btn.tooltip_text = "Back to Command"
	hub_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/hub.tscn"))
	header_right.add_child(hub_btn)
	var menu_top_btn := UITheme.make_button("Main Menu", "ghost", Vector2(84.0, 30.0))
	menu_top_btn.name = "MainMenuButton"
	menu_top_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	menu_top_btn.tooltip_text = "Main menu"
	menu_top_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/boot.tscn"))
	header_right.add_child(menu_top_btn)

	var body := HBoxContainer.new()
	body.name = "SettingsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	root.add_child(body)

	var left := UITheme.make_field_sheet("board", 16)
	left.name = "ControlsPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.96
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	var controls_header := UITheme.make_section_header("Controls", "", UITheme.COLOR_GOLD)
	lv.add_child(controls_header)

	_controls_list = VBoxContainer.new()
	_controls_list.name = "ControlsList"
	_controls_list.add_theme_constant_override("separation", 4)
	lv.add_child(_controls_list)
	var bindings := [
		["move", "W A S D", "Move"],
		["look", "MOUSE", "Look"],
		["shoot", "LMB", "Shoot"],
		["reload", "R", "Reload"],
		["interact", "F (HOLD)", "Interact / Secure / Revive / Extract"],
		["pause", "ESC", "Pause / Menu"],
	]
	for binding in bindings:
		var row := PanelContainer.new()
		var row_style := UITheme.panel_box(UITheme.COLOR_PANEL_ALT, UITheme.COLOR_BORDER_SOFT, 1, 5, 4)
		row_style.border_width_left = 2
		row_style.border_color = UITheme.COLOR_BORDER
		row.add_theme_stylebox_override("panel", row_style)
		var row_box := HBoxContainer.new()
		row_box.add_theme_constant_override("separation", 8)
		row.add_child(row_box)
		var key_chip := UITheme.make_keycap(str(binding[1]), UITheme.COLOR_GOLD)
		key_chip.custom_minimum_size = Vector2(96.0, 0.0)
		row_box.add_child(key_chip)
		if str(binding[0]) in ["move", "interact"]:
			_control_key_labels[str(binding[0])] = key_chip.get_node_or_null("KeycapLabel") as Label
		var action_label := UITheme.make_label(str(binding[2]), UITheme.FONT_SMALL, UITheme.COLOR_TEXT, false)
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		action_label.clip_text = true
		action_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row_box.add_child(action_label)
		_controls_list.add_child(row)

	var rebind_panel := UITheme.make_panel("inset", 7)
	rebind_panel.name = "RebindPanel"
	rebind_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(rebind_panel)
	var rebind_v := VBoxContainer.new()
	rebind_v.add_theme_constant_override("separation", 4)
	rebind_panel.add_child(rebind_v)
	var rebind_head := HBoxContainer.new()
	rebind_head.add_theme_constant_override("separation", 6)
	rebind_v.add_child(rebind_head)
	var rebind_title := UITheme.make_label("KEY BINDINGS", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	rebind_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rebind_head.add_child(rebind_title)
	var reset_keys := UITheme.make_button("Reset", "ghost", Vector2(64.0, 24.0))
	reset_keys.name = "ResetKeybindsButton"
	reset_keys.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	reset_keys.tooltip_text = "Restore default keys"
	reset_keys.pressed.connect(_reset_keybinds)
	rebind_head.add_child(reset_keys)
	var rebind_grid := GridContainer.new()
	rebind_grid.name = "RebindGrid"
	rebind_grid.columns = 2
	rebind_grid.add_theme_constant_override("h_separation", 5)
	rebind_grid.add_theme_constant_override("v_separation", 3)
	rebind_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rebind_v.add_child(rebind_grid)
	for action in AudioRules.KEYBIND_ACTIONS:
		var rebind_btn := Button.new()
		rebind_btn.name = "Rebind_%s" % action
		rebind_btn.focus_mode = Control.FOCUS_ALL
		rebind_btn.custom_minimum_size = Vector2(0.0, 24.0)
		rebind_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rebind_btn.clip_text = true
		rebind_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UITheme.style_button(rebind_btn, "secondary")
		rebind_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
		rebind_btn.pressed.connect(_begin_rebind.bind(str(action)))
		rebind_grid.add_child(rebind_btn)
		_rebind_buttons[str(action)] = rebind_btn

	var right := UITheme.make_field_sheet("board", 16)
	right.name = "PreferencesPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.08
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	var prefs_header := UITheme.make_section_header("Preferences", "", UITheme.COLOR_GOLD)
	rv.add_child(prefs_header)

	var audio_panel := UITheme.make_panel("inset", 6)
	audio_panel.name = "AudioSettingsPanel"
	rv.add_child(audio_panel)
	var audio_v := VBoxContainer.new()
	audio_v.add_theme_constant_override("separation", 1)
	audio_panel.add_child(audio_v)
	_group_header(audio_v, "settings", "AUDIO")
	var volume_defs := [
		["Master", "master_volume", "Master volume"],
		["Music", "music_volume", "Music volume"],
		["SFX", "sfx_volume", "SFX volume"],
		["Ambient", "ambient_volume", "Ambient volume"],
		["UI", "ui_volume", "UI volume"],
	]
	for def in volume_defs:
		var key := str(def[0])
		var slider := _compact_slider("%sVolumeSlider" % key, 0.0, 100.0, 5.0, str(def[2]))
		slider.value_changed.connect(_on_volume_changed.bind(str(def[1]), key))
		_volume_sliders[str(def[1])] = slider
		_build_settings_row(audio_v, key, str(def[1]), slider)
	_mute_toggle = _compact_check("Mute audio", "MuteToggle", "Mute all")
	_mute_toggle.toggled.connect(_on_mute_toggled)
	audio_v.add_child(_mute_toggle)

	var aim_panel := UITheme.make_panel("inset", 6)
	aim_panel.name = "AimSettingsPanel"
	rv.add_child(aim_panel)
	var aim_v := VBoxContainer.new()
	aim_v.add_theme_constant_override("separation", 2)
	aim_panel.add_child(aim_v)
	_group_header(aim_v, "target", "AIM")
	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 8)
	aim_v.add_child(sens_row)
	_sens_label = UITheme.make_label("Sensitivity 1.00", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, false)
	_sens_label.name = "SensitivityLabel"
	_sens_label.custom_minimum_size = Vector2(118.0, 0.0)
	_sens_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sens_row.add_child(_sens_label)
	_sens_slider = HSlider.new()
	_sens_slider.name = "SensitivitySlider"
	_sens_slider.min_value = AudioRules.SENS_MIN
	_sens_slider.max_value = AudioRules.SENS_MAX
	_sens_slider.step = 0.05
	_sens_slider.value = 1.0
	_sens_slider.custom_minimum_size = Vector2(130.0, 28.0)
	_sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sens_slider.focus_mode = Control.FOCUS_ALL
	_sens_slider.tooltip_text = "Look speed"
	_sens_slider.value_changed.connect(_on_sensitivity_changed)
	sens_row.add_child(_sens_slider)

	var fov_row := HBoxContainer.new()
	fov_row.add_theme_constant_override("separation", 8)
	aim_v.add_child(fov_row)
	_fov_label = UITheme.make_label("FOV 75", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, false)
	_fov_label.name = "FovLabel"
	_fov_label.custom_minimum_size = Vector2(118.0, 0.0)
	_fov_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fov_row.add_child(_fov_label)
	_fov_slider = _compact_slider("FovSlider", AudioRules.FOV_MIN, AudioRules.FOV_MAX, 1.0, "Field of view")
	_fov_slider.value_changed.connect(_on_fov_changed)
	fov_row.add_child(_fov_slider)
	_invert_y = _compact_check("Invert Y", "InvertYToggle", "Invert vertical look")
	_invert_y.toggled.connect(_on_generic_toggle.bind("Invert Y"))
	aim_v.add_child(_invert_y)

	var display_panel := UITheme.make_panel("inset", 6)
	display_panel.name = "DisplaySettingsPanel"
	rv.add_child(display_panel)
	var display_v := VBoxContainer.new()
	display_v.add_theme_constant_override("separation", 2)
	display_panel.add_child(display_v)
	_group_header(display_v, "shield", "DISPLAY & ACCESSIBILITY")
	var display_grid := GridContainer.new()
	display_grid.name = "DisplayGrid"
	display_grid.columns = 2
	display_grid.add_theme_constant_override("h_separation", 8)
	display_grid.add_theme_constant_override("v_separation", 1)
	display_v.add_child(display_grid)
	_fullscreen = _compact_check("Fullscreen", "FullscreenToggle", "Apply immediately")
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	display_grid.add_child(_fullscreen)
	_vsync = _compact_check("VSync", "VSyncToggle", "Sync frame output")
	_vsync.toggled.connect(_on_generic_toggle.bind("VSync"))
	display_grid.add_child(_vsync)
	_high_contrast = _compact_check("High contrast", "HighContrastToggle", "Boost text and borders")
	_high_contrast.toggled.connect(_on_generic_toggle.bind("High contrast"))
	display_grid.add_child(_high_contrast)
	_reduced_motion = _compact_check("Reduced motion", "ReducedMotionToggle", "Soften fades and camera sway")
	_reduced_motion.toggled.connect(_on_generic_toggle.bind("Reduced motion"))
	display_grid.add_child(_reduced_motion)
	_subtitles = _compact_check("Subtitles", "SubtitlesToggle", "Field telephone subtitles")
	_subtitles.toggled.connect(_on_generic_toggle.bind("Subtitles"))
	display_grid.add_child(_subtitles)

	var quality_cell := VBoxContainer.new()
	quality_cell.add_theme_constant_override("separation", 0)
	quality_cell.add_child(UITheme.make_label("GRAPHICS QUALITY", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false))
	_quality_preset = OptionButton.new()
	_quality_preset.name = "QualityPreset"
	_quality_preset.focus_mode = Control.FOCUS_ALL
	_quality_preset.tooltip_text = "Render scale, shadow atlas, AA and SSAO per visual tier"
	for item in QUALITY_LABELS:
		_quality_preset.add_item(item)
	_quality_preset.selected = maxi(0, QUALITY_LABELS.find(DEFAULT_QUALITY_PRESET.capitalize()))
	_quality_preset.item_selected.connect(_on_quality_preset_selected)
	quality_cell.add_child(_quality_preset)
	display_grid.add_child(quality_cell)

	var scale_cell := VBoxContainer.new()
	scale_cell.add_theme_constant_override("separation", 0)
	scale_cell.add_child(UITheme.make_label("UI SCALE", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false))
	_ui_scale = OptionButton.new()
	_ui_scale.name = "UiScalePreset"
	_ui_scale.focus_mode = Control.FOCUS_ALL
	_ui_scale.tooltip_text = "Interface magnification preset"
	for item in UI_SCALE_LABELS:
		_ui_scale.add_item(item)
	_ui_scale.selected = maxi(0, UI_SCALE_LABELS.find(DEFAULT_UI_SCALE))
	_ui_scale.item_selected.connect(_on_ui_scale_selected)
	scale_cell.add_child(_ui_scale)
	display_grid.add_child(scale_cell)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)

	var save_note := UITheme.make_label("Local company save: schema v4 janus-company-v1. Saves below v4 are hard-reset (no migration).", UITheme.FONT_MICRO, UITheme.COLOR_DIM, true)
	save_note.name = "SettingsSaveNote"
	rv.add_child(save_note)

	var status_panel := UITheme.make_panel("alt", 5)
	status_panel.name = "SettingsStatusPanel"
	rv.add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 6)
	status_panel.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_GOLD, 6.0))
	_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_status.name = "SettingsStatus"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status)

	var actions := HBoxContainer.new()
	actions.name = "SettingsActions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 6)
	rv.add_child(actions)
	var save_btn := UITheme.make_button("Save Settings", "primary", Vector2(140.0, 34.0))
	save_btn.name = "SaveSettingsButton"
	save_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	save_btn.tooltip_text = "Save to local profile"
	save_btn.pressed.connect(_save)
	actions.add_child(save_btn)
	UITheme.play_entrance(root, 0.0, 0.18)


func _load_values() -> void:
	_loading = true
	var settings: Dictionary = GameState.runtime_settings()
	_sens_slider.set_value_no_signal(clampf(float(settings.get("mouse_sensitivity", 1.0)), AudioRules.SENS_MIN, AudioRules.SENS_MAX))
	_fov_slider.set_value_no_signal(clampf(float(settings.get("fov", AudioRules.FOV_DEFAULT)), AudioRules.FOV_MIN, AudioRules.FOV_MAX))
	_invert_y.set_pressed_no_signal(bool(settings.get("invert_y", false)))
	_fullscreen.set_pressed_no_signal(bool(settings.get("fullscreen", true)))
	_vsync.set_pressed_no_signal(bool(settings.get("vsync", true)))
	_high_contrast.set_pressed_no_signal(bool(settings.get("high_contrast", false)))
	_reduced_motion.set_pressed_no_signal(bool(settings.get("reduced_motion", false)))
	_subtitles.set_pressed_no_signal(bool(settings.get("subtitles", true)))
	_mute_toggle.set_pressed_no_signal(bool(settings.get("muted", false)))
	var qp := str(settings.get("quality_preset", DEFAULT_QUALITY_PRESET)).to_lower()
	var qi := QUALITY_LABELS.find(qp.capitalize())
	_quality_preset.selected = qi if qi >= 0 else QUALITY_LABELS.find(DEFAULT_QUALITY_PRESET.capitalize())
	var us := str(settings.get("ui_scale", DEFAULT_UI_SCALE))
	var ui_idx := UI_SCALE_LABELS.find(us)
	_ui_scale.selected = ui_idx if ui_idx >= 0 else UI_SCALE_LABELS.find(DEFAULT_UI_SCALE)
	for key in _volume_sliders.keys():
		var slider := _volume_sliders[key] as HSlider
		slider.set_value_no_signal(clampf(float(settings.get(key, 50.0)), 0.0, 100.0))
	_draft_keybinds = AudioRules.normalize_keybinds(settings.get("keybinds", null))
	_rebind_action = ""
	_refresh_volume_labels()
	_update_sens_label()
	_update_fov_label()
	_refresh_control_texts()
	_loading = false
	_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	_status.text = "Settings saved locally."


func _refresh_volume_labels() -> void:
	for key in _volume_sliders.keys():
		var slider := _volume_sliders[key] as HSlider
		var label := _volume_labels.get(key, null) as Label
		if label != null:
			var title := str(key).replace("_volume", "").to_upper()
			label.text = "%s %d%%" % [title, int(round(slider.value))]


func _update_sens_label() -> void:
	_sens_label.text = "Sensitivity %.2f" % float(_sens_slider.value)


func _update_fov_label() -> void:
	_fov_label.text = "FOV %d" % int(round(_fov_slider.value))


func _refresh_control_texts() -> void:
	var binds := AudioRules.normalize_keybinds(_draft_keybinds)
	var move_keys: Array[String] = []
	for action in ["move_forward", "move_back", "move_left", "move_right"]:
		move_keys.append(AudioRules.keybind_summary(binds, action))
	if _control_key_labels.has("move"):
		var move_label := _control_key_labels["move"] as Label
		if move_label != null:
			move_label.text = " ".join(move_keys).to_upper()
	if _control_key_labels.has("interact"):
		var interact_label := _control_key_labels["interact"] as Label
		if interact_label != null:
			interact_label.text = "%s (HOLD)" % AudioRules.keybind_summary(binds, "interact").to_upper()
	for action in AudioRules.KEYBIND_ACTIONS:
		var button := _rebind_buttons.get(action, null) as Button
		if button == null:
			continue
		var title := str(AudioRules.KEYBIND_LABELS.get(action, action))
		if _rebind_action == action:
			button.text = "%s: PRESS A KEY..." % title
		else:
			button.text = "%s: %s" % [title, AudioRules.keybind_summary(binds, action)]


func _mark_unsaved(what: String) -> void:
	if _loading:
		return
	_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	_status.text = "%s changed (not saved yet)." % what


func _on_sensitivity_changed(_value: float) -> void:
	_update_sens_label()
	_mark_unsaved("Sensitivity")


func _on_fov_changed(_value: float) -> void:
	_update_fov_label()
	_mark_unsaved("FOV")


func _on_volume_changed(_value: float, key: String, display_key: String) -> void:
	_refresh_volume_labels()
	if display_key == "UI":
		UITheme._play_ui_sound("ui_click")
	_apply_audio_preview()
	_mark_unsaved("%s volume" % display_key)


func _on_mute_toggled(_pressed: bool) -> void:
	_apply_audio_preview()
	_mark_unsaved("Mute")


func _on_generic_toggle(_pressed: bool, what: String) -> void:
	_mark_unsaved(what)


func _on_quality_preset_selected(_index: int) -> void:
	_apply_quality_preset()
	_mark_unsaved("Graphics quality")


func _on_ui_scale_selected(_index: int) -> void:
	_mark_unsaved("UI scale")


func _apply_quality_preset() -> void:
	# Renderer tuning is a no-op on headless runs and is re-applied at boot by the
	# app shell from the persisted `quality_preset` token.
	if DisplayServer.get_name() == "headless":
		return
	var params := quality_parameters(str(_quality_preset.get_item_text(_quality_preset.selected)))
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(params.get("render_scale", 1.0))


func _on_fullscreen_toggled(pressed: bool) -> void:
	_apply_fullscreen(pressed)
	if _loading:
		return
	_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	_status.text = "Fullscreen %s (not saved yet)." % ("enabled" if pressed else "disabled")


func _apply_fullscreen(enabled: bool) -> void:
	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _begin_rebind(action: String) -> void:
	if not AudioRules.KEYBIND_ACTIONS.has(action):
		return
	_rebind_action = action
	_refresh_control_texts()
	_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	_status.text = "Press a key for %s (Esc cancels)." % str(AudioRules.KEYBIND_LABELS.get(action, action))


func _handle_rebind_key(event: InputEventKey) -> bool:
	if _rebind_action == "":
		return false
	var keycode := int(event.physical_keycode)
	if keycode == 0:
		keycode = int(event.keycode)
	if keycode == KEY_ESCAPE:
		_rebind_action = ""
		_refresh_control_texts()
		_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_MUTED))
		_status.text = "Rebind cancelled."
		return true
	if keycode <= 0:
		return true
	var action := _rebind_action
	_draft_keybinds[action] = [keycode]
	_rebind_action = ""
	_refresh_control_texts()
	_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	_status.text = "%s bound to %s (not saved yet)." % [
		str(AudioRules.KEYBIND_LABELS.get(action, action)),
		AudioRules.keybind_label(keycode),
	]
	UITheme._play_ui_sound("ui_click")
	return true


func _reset_keybinds() -> void:
	_draft_keybinds = AudioRules.default_keybinds()
	_rebind_action = ""
	_refresh_control_texts()
	_mark_unsaved("Keys")


func _collect_form_settings() -> Dictionary:
	var settings := GameState.runtime_settings()
	settings["mouse_sensitivity"] = float(_sens_slider.value)
	settings["fov"] = float(_fov_slider.value)
	settings["invert_y"] = bool(_invert_y.button_pressed)
	settings["fullscreen"] = bool(_fullscreen.button_pressed)
	settings["vsync"] = bool(_vsync.button_pressed)
	settings["high_contrast"] = bool(_high_contrast.button_pressed)
	settings["reduced_motion"] = bool(_reduced_motion.button_pressed)
	settings["subtitles"] = bool(_subtitles.button_pressed)
	settings["muted"] = bool(_mute_toggle.button_pressed)
	settings["sound_enabled"] = not bool(_mute_toggle.button_pressed)
	settings["quality_preset"] = str(_quality_preset.get_item_text(_quality_preset.selected)).to_lower()
	settings["ui_scale"] = str(_ui_scale.get_item_text(_ui_scale.selected))
	for key in _volume_sliders.keys():
		var slider := _volume_sliders[key] as HSlider
		settings[key] = clampf(float(slider.value), 0.0, 100.0)
	settings["keybinds"] = AudioRules.normalize_keybinds(_draft_keybinds)
	return AudioRules.normalize_settings(settings)


func _apply_audio_preview() -> void:
	var settings := _collect_form_settings()
	var manager := UITheme._audio_manager()
	if manager != null and manager.has_method("apply_settings"):
		manager.call("apply_settings", settings)


func _save() -> void:
	var settings := _collect_form_settings()
	var ok := GameState.update_settings(settings)
	_apply_fullscreen(bool(_fullscreen.button_pressed))
	_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS if ok else UITheme.COLOR_DANGER))
	_status.text = "Settings saved." if ok else "Save failed."


func _input(event: InputEvent) -> void:
	if _rebind_action != "" and event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if _handle_rebind_key(key_event):
				if is_inside_tree():
					get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("ui_cancel"):
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
