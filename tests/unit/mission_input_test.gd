extends "res://tests/framework/test_case.gd"

## Mission mouse capture, HUD pointer pass-through, and input routing tests.

const MissionScript = preload("res://game/src/ui/mission.gd")


func _collect_controls(node: Node, out: Array[Control]) -> void:
	if node is Control:
		out.append(node as Control)
	for child in node.get_children():
		_collect_controls(child, out)


func test_state_priority_and_desired_mouse_modes() -> void:
	assert_eq(MissionInput.current_state(false, false, false), MissionInput.STATE_GAMEPLAY)
	assert_eq(MissionInput.current_state(true, false, false), MissionInput.STATE_BRIEFING)
	assert_eq(MissionInput.current_state(true, true, false), MissionInput.STATE_PAUSED)
	assert_eq(MissionInput.current_state(false, true, false), MissionInput.STATE_PAUSED)
	assert_eq(MissionInput.current_state(false, false, true), MissionInput.STATE_EXITING)
	assert_eq(MissionInput.current_state(true, true, true), MissionInput.STATE_EXITING)

	assert_eq(
		MissionInput.desired_mouse_mode(MissionInput.STATE_GAMEPLAY, true),
		Input.MOUSE_MODE_CAPTURED
	)
	assert_eq(
		MissionInput.desired_mouse_mode(MissionInput.STATE_BRIEFING, true),
		Input.MOUSE_MODE_CAPTURED
	)
	assert_eq(
		MissionInput.desired_mouse_mode(MissionInput.STATE_PAUSED, true),
		Input.MOUSE_MODE_VISIBLE
	)
	assert_eq(
		MissionInput.desired_mouse_mode(MissionInput.STATE_EXITING, true),
		Input.MOUSE_MODE_VISIBLE
	)
	assert_eq(
		MissionInput.desired_mouse_mode(MissionInput.STATE_GAMEPLAY, false),
		Input.MOUSE_MODE_VISIBLE
	)
	assert_true(MissionInput.should_capture_mouse(MissionInput.STATE_GAMEPLAY, true))
	assert_true(MissionInput.should_capture_mouse(MissionInput.STATE_BRIEFING, true))
	assert_false(MissionInput.should_capture_mouse(MissionInput.STATE_PAUSED, true))
	assert_false(MissionInput.should_capture_mouse(MissionInput.STATE_EXITING, true))
	assert_false(MissionInput.should_capture_mouse(MissionInput.STATE_GAMEPLAY, false))


func test_allow_gameplay_mouse_ignores_entire_control_tree() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	var progress := ProgressBar.new()
	var overlay := ColorRect.new()
	panel.add_child(progress)
	root.add_child(panel)
	root.add_child(overlay)
	var holder := Node.new()
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(label)
	root.add_child(holder)

	MissionInput.allow_gameplay_mouse(root)
	for control in [root, panel, progress, overlay, label]:
		assert_eq(
			(control as Control).mouse_filter,
			Control.MOUSE_FILTER_IGNORE,
			"gameplay control should ignore mouse: %s" % (control as Control).get_class()
		)
	root.free()


func test_mission_hud_controls_ignore_mouse() -> void:
	var mission = MissionScript.new()
	mission._build_hud()
	var controls: Array[Control] = []
	_collect_controls(mission, controls)
	assert_greater(controls.size(), 0, "HUD should create controls")
	for control in controls:
		assert_eq(
			control.mouse_filter,
			Control.MOUSE_FILTER_IGNORE,
			"HUD control must not steal gameplay mouse input: %s" % control.get_class()
		)
	mission.free()


func test_mouse_look_rotates_and_clamps_pitch() -> void:
	var mission = MissionScript.new()
	var player := CharacterBody3D.new()
	var pivot := Node3D.new()
	mission._player = player
	mission._camera_pivot = pivot
	mission._mouse_sensitivity = 0.002

	mission._apply_mouse_look(Vector2(100.0, 50.0))
	assert_in_delta(player.rotation.y, -0.2, 0.0001)
	assert_in_delta(pivot.rotation.x, -0.1, 0.0001)

	mission._apply_mouse_look(Vector2(0.0, -1000000.0))
	assert_in_delta(pivot.rotation.x, deg_to_rad(75.0), 0.001)
	mission._apply_mouse_look(Vector2(0.0, 1000000.0))
	assert_in_delta(pivot.rotation.x, deg_to_rad(-75.0), 0.001)

	player.free()
	pivot.free()
	mission.free()


func test_mouse_motion_input_is_ignored_when_paused_or_unfocused() -> void:
	var mission = MissionScript.new()
	var player := CharacterBody3D.new()
	var pivot := Node3D.new()
	mission._player = player
	mission._camera_pivot = pivot
	mission._mouse_sensitivity = 0.002

	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(50.0, 0.0)
	mission._input(motion)
	assert_in_delta(player.rotation.y, -0.1, 0.0001)

	player.rotation.y = 0.0
	pivot.rotation.x = 0.0
	mission._pause_active = true
	mission._input(motion)
	assert_in_delta(player.rotation.y, 0.0, 0.0001)
	mission._pause_active = false

	mission._on_window_focus_changed(false)
	mission._input(motion)
	assert_in_delta(player.rotation.y, 0.0, 0.0001)
	mission._on_window_focus_changed(true)
	mission._input(motion)
	assert_in_delta(player.rotation.y, -0.1, 0.0001)

	mission._mark_leaving()
	player.rotation.y = 0.0
	mission._input(motion)
	assert_in_delta(player.rotation.y, 0.0, 0.0001)
	assert_false(mission._gameplay_mouse_active())

	player.free()
	pivot.free()
	mission.free()


func test_briefing_click_dismisses_and_recaptures() -> void:
	var mission = MissionScript.new()
	mission._briefing_active = true
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	mission._input(click)
	assert_false(mission._briefing_active, "left click must dismiss the briefing overlay")
	mission.free()


func test_pause_close_recaptures_only_when_requested() -> void:
	var mission = MissionScript.new()
	mission._pause_active = true
	assert_false(mission._gameplay_mouse_active())
	mission._close_pause_menu()
	assert_false(mission._pause_active)
	assert_true(mission._gameplay_mouse_active())

	mission._pause_active = true
	mission._close_pause_menu(false)
	assert_false(mission._pause_active)
	mission.free()


func test_crouch_and_sprint_actions_are_bound_in_input_map() -> void:
	assert_true(InputMap.has_action("crouch"), "crouch input action should exist")
	var crouch_keys: Array = []
	for event in InputMap.action_get_events("crouch"):
		if event is InputEventKey:
			crouch_keys.append((event as InputEventKey).physical_keycode)
	assert_has(crouch_keys, KEY_CTRL, "crouch should bind Ctrl")
	assert_has(crouch_keys, KEY_C, "crouch should bind C")
	assert_true(InputMap.has_action("sprint"), "sprint input action should exist")
	var sprint_keys: Array = []
	for event in InputMap.action_get_events("sprint"):
		if event is InputEventKey:
			sprint_keys.append((event as InputEventKey).physical_keycode)
	assert_has(sprint_keys, KEY_SHIFT, "sprint should bind Shift")


func test_jump_action_is_bound_in_input_map() -> void:
	assert_true(InputMap.has_action("jump"), "jump input action should exist")
	var jump_keys: Array = []
	for event in InputMap.action_get_events("jump"):
		if event is InputEventKey:
			jump_keys.append((event as InputEventKey).physical_keycode)
	assert_has(jump_keys, KEY_SPACE, "jump should bind Space")


func test_briefing_controls_document_crouch_sprint_jump_and_existing_controls() -> void:
	var mission = MissionScript.new()
	var line := mission._briefing_controls_line()
	assert_true(line.contains("WASD move"))
	assert_true(line.contains("Space jump"))
	assert_true(line.contains("Shift sprint"))
	assert_true(line.contains("Ctrl/C crouch"))
	assert_true(line.contains("Mouse look"))
	assert_true(line.contains("LMB shoot"))
	assert_true(line.contains("RMB aim"))
	assert_true(line.contains("B fire mode"))
	assert_true(line.contains("R reload"))
	assert_true(line.contains("Hold E interact"))
	assert_true(line.contains("Esc pause/menu"))
	mission.free()
