class_name OnboardingOverlay
extends Control

## Reusable, skippable onboarding/field-manual overlay. Works on the Boot
## screen (first-run briefing with "Don't show again"), as a manual replay
## from Boot/Hub or the pause menu, and headless in tests.

signal closed(dont_show_again: bool, skipped: bool)

const StoryCopyScript = preload("res://game/src/rules/story_copy.gd")

var _steps: Array = []
var _step_index := 0
var _built := false
var manual_mode := false
var _dont_show_check: CheckBox
var _dont_show_row: Control
var _kicker_label: Label
var _title_label: Label
var _body_label: Label
var _progress_label: Label
var _keys_box: HBoxContainer
var _back_button: Button
var _next_button: Button
var _skip_button: Button


func _init() -> void:
	visible = false


func _ready() -> void:
	_ensure_built()


func open(manual: bool = false) -> void:
	_ensure_built()
	manual_mode = manual
	_step_index = 0
	if _dont_show_check != null:
		_dont_show_check.button_pressed = false
	if _dont_show_row != null:
		_dont_show_row.visible = not manual_mode
	if _skip_button != null:
		_skip_button.visible = not manual_mode
	visible = true
	_refresh_step()


func current_step_index() -> int:
	return _step_index


func step_count() -> int:
	if _steps.is_empty():
		_steps = StoryCopyScript.ONBOARDING_STEPS
	return _steps.size()


func current_step_id() -> String:
	var step := StoryCopyScript.onboarding_step(_step_index)
	return str(step.get("id", ""))


func next_step() -> void:
	if _step_index >= step_count() - 1:
		_finish(false)
		return
	_step_index += 1
	_refresh_step()


func previous_step() -> void:
	if _step_index <= 0:
		return
	_step_index -= 1
	_refresh_step()


func skip() -> void:
	if manual_mode:
		_finish(false)
		return
	_finish(true)


func dismiss() -> void:
	if not visible:
		return
	_finish(not manual_mode)


func _finish(skipped: bool) -> void:
	var dont_show := false
	if not manual_mode and _dont_show_check != null:
		dont_show = _dont_show_check.button_pressed
	visible = false
	closed.emit(dont_show, skipped if not manual_mode else false)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		dismiss()
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_RIGHT or key == KEY_PAGEDOWN:
			next_step()
			if is_inside_tree():
				get_viewport().set_input_as_handled()
		elif key == KEY_LEFT or key == KEY_PAGEUP:
			previous_step()
			if is_inside_tree():
				get_viewport().set_input_as_handled()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_steps = StoryCopyScript.ONBOARDING_STEPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	UITheme.apply_theme(self)

	var dim := ColorRect.new()
	dim.name = "OnboardingDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.016, 0.014, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "OnboardingCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := UITheme.make_panel("modal", 20)
	panel.name = "OnboardingPanel"
	panel.custom_minimum_size = Vector2(680.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)

	var root := VBoxContainer.new()
	root.name = "OnboardingRoot"
	root.add_theme_constant_override("separation", 8)
	panel.add_child(root)

	var top_row := HBoxContainer.new()
	top_row.name = "OnboardingTopRow"
	top_row.add_theme_constant_override("separation", 10)
	root.add_child(top_row)
	var manual_kicker := UITheme.make_label("FIELD MANUAL // JANUS COMPANY", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	manual_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(manual_kicker)
	_progress_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false)
	_progress_label.name = "OnboardingProgress"
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_row.add_child(_progress_label)

	_kicker_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	_kicker_label.name = "OnboardingKicker"
	root.add_child(_kicker_label)

	_title_label = UITheme.make_label("", UITheme.FONT_TITLE, UITheme.COLOR_GOLD, false)
	_title_label.name = "OnboardingTitle"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_title_label)

	root.add_child(UITheme.make_divider())

	_body_label = UITheme.make_label("", UITheme.FONT_BODY, UITheme.COLOR_TEXT, true)
	_body_label.name = "OnboardingBody"
	_body_label.custom_minimum_size = Vector2(620.0, 96.0)
	_body_label.add_theme_constant_override("line_spacing", 3)
	root.add_child(_body_label)

	_keys_box = HBoxContainer.new()
	_keys_box.name = "OnboardingKeys"
	_keys_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_keys_box.add_theme_constant_override("separation", 6)
	root.add_child(_keys_box)

	_dont_show_row = HBoxContainer.new()
	_dont_show_row.name = "OnboardingDontShowRow"
	_dont_show_row.add_theme_constant_override("separation", 8)
	root.add_child(_dont_show_row)
	_dont_show_check = CheckBox.new()
	_dont_show_check.name = "OnboardingDontShowCheck"
	_dont_show_check.text = "Don't show again"
	_dont_show_check.focus_mode = Control.FOCUS_ALL
	_dont_show_check.tooltip_text = "Do not open this briefing automatically again. Replay it anytime from the Field Manual."
	_dont_show_row.add_child(_dont_show_check)
	var dont_hint := UITheme.make_label(
		"Replay anytime from Boot, Hub, or the pause menu.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	dont_hint.name = "OnboardingDontShowHint"
	dont_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dont_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dont_hint.custom_minimum_size = Vector2(220.0, 0.0)
	_dont_show_row.add_child(dont_hint)

	var actions := HBoxContainer.new()
	actions.name = "OnboardingActions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	root.add_child(actions)

	_skip_button = UITheme.make_button("Skip Briefing", "ghost", Vector2(128.0, 40.0))
	_skip_button.name = "OnboardingSkipButton"
	_skip_button.tooltip_text = "Skip the briefing. You can replay it later from the Field Manual."
	_skip_button.pressed.connect(skip)
	actions.add_child(_skip_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)

	_back_button = UITheme.make_button("Back", "secondary", Vector2(96.0, 40.0))
	_back_button.name = "OnboardingBackButton"
	_back_button.pressed.connect(previous_step)
	actions.add_child(_back_button)

	_next_button = UITheme.make_button("Next", "primary", Vector2(136.0, 40.0))
	_next_button.name = "OnboardingNextButton"
	_next_button.pressed.connect(next_step)
	actions.add_child(_next_button)

	_refresh_step()


func _refresh_step() -> void:
	var step := StoryCopyScript.onboarding_step(_step_index)
	var total := step_count()
	if step.is_empty():
		return
	if _progress_label != null:
		_progress_label.text = "STEP %d / %d" % [_step_index + 1, total]
	if _kicker_label != null:
		_kicker_label.text = str(step.get("kicker", ""))
	if _title_label != null:
		_title_label.text = str(step.get("title", ""))
	if _body_label != null:
		_body_label.text = str(step.get("body", ""))
	if _keys_box != null:
		for child in _keys_box.get_children():
			_keys_box.remove_child(child)
			child.free()
		for raw_key in step.get("keys", []):
			var key_chip := UITheme.make_keycap(str(raw_key), UITheme.COLOR_GOLD)
			_keys_box.add_child(key_chip)
	if _back_button != null:
		_back_button.disabled = _step_index <= 0
		_back_button.visible = _step_index > 0
	if _next_button != null:
		var at_end := _step_index >= total - 1
		if at_end:
			_next_button.text = "Close" if manual_mode else "Deploy"
		else:
			_next_button.text = "Next"
	if _skip_button != null:
		_skip_button.visible = not manual_mode
	if is_inside_tree() and _next_button != null and visible:
		_next_button.grab_focus()
