extends "res://tests/framework/test_case.gd"

## Deterministic grounded jump rules, jump input/state, crouch/headroom interaction, and floor snap tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const FRAME := 1.0 / 60.0


func _make_jump_mission() -> Dictionary:
	var mission = MissionScript.new()
	var player := CharacterBody3D.new()
	player.position = Vector3(0.0, MovementRules.BODY_CENTER_HEIGHT, 0.0)
	var shape_node := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = MovementRules.PLAYER_RADIUS
	capsule.height = MovementRules.STAND_CAPSULE_HEIGHT
	shape_node.shape = capsule
	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, MovementRules.camera_pivot_y(0.0), 0.0)
	mission._player = player
	mission._player_shape = shape_node
	mission._camera_pivot = pivot
	return {
		"mission": mission,
		"player": player,
		"shape": shape_node,
		"capsule": capsule,
		"pivot": pivot,
	}


func _free_jump_mission(ctx: Dictionary) -> void:
	(ctx["shape"] as Node).free()
	(ctx["player"] as Node).free()
	(ctx["pivot"] as Node).free()
	(ctx["mission"] as Node).free()


func _make_probe_space(ceiling_center_y: float) -> Dictionary:
	var space_rid := PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(space_rid, true)
	var body_rid := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_space(body_rid, space_rid)
	var shape_rid := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape_rid, Vector3(4.0, 0.4, 4.0))
	PhysicsServer3D.body_add_shape(body_rid, shape_rid)
	PhysicsServer3D.body_set_state(
		body_rid,
		PhysicsServer3D.BODY_STATE_TRANSFORM,
		Transform3D(Basis.IDENTITY, Vector3(0.0, ceiling_center_y, 0.0))
	)
	return {
		"space_rid": space_rid,
		"body_rid": body_rid,
		"shape_rid": shape_rid,
		"space": PhysicsServer3D.space_get_direct_state(space_rid),
	}


func _free_probe_space(probe: Dictionary) -> void:
	PhysicsServer3D.free_rid(probe["shape_rid"])
	PhysicsServer3D.free_rid(probe["body_rid"])
	PhysicsServer3D.free_rid(probe["space_rid"])


func test_jump_velocity_apex_and_airtime_are_grounded_feeling() -> void:
	assert_true(
		MovementRules.JUMP_VELOCITY >= 5.2 and MovementRules.JUMP_VELOCITY <= 5.8,
		"jump launch speed should stay in the grounded 5.2-5.8 m/s band"
	)
	var apex := MovementRules.jump_apex_height()
	assert_in_delta(
		apex,
		MovementRules.JUMP_VELOCITY * MovementRules.JUMP_VELOCITY / (2.0 * MovementRules.GRAVITY),
		0.0001
	)
	assert_true(apex >= 0.65 and apex <= 0.75, "jump apex should be ~0.65-0.75 m")
	var air_time := MovementRules.jump_air_time()
	assert_true(air_time >= 0.45 and air_time <= 0.55, "jump airtime should be ~0.5 s")

	var launched := MovementRules.launch_velocity(Vector3(1.2, -0.2, -3.0))
	assert_in_delta(launched.x, 1.2, 0.0001, "jump preserves horizontal velocity x")
	assert_in_delta(launched.z, -3.0, 0.0001, "jump preserves horizontal velocity z")
	assert_in_delta(launched.y, MovementRules.JUMP_VELOCITY, 0.0001)

	var vy := MovementRules.JUMP_VELOCITY
	var altitude := 0.0
	var max_altitude := 0.0
	var elapsed := 0.0
	var steps := 0
	while steps < 240:
		vy = MovementRules.apply_gravity(vy, FRAME, false)
		altitude += vy * FRAME
		elapsed += FRAME
		steps += 1
		max_altitude = maxf(max_altitude, altitude)
		if elapsed > 0.05 and altitude <= 0.0:
			break
	assert_in_delta(max_altitude, apex, 0.05, "integrated apex should match ballistic apex")
	assert_in_delta(elapsed, air_time, 0.05, "integrated airtime should match ballistic airtime")


func test_jump_input_edge_and_hold_prevention() -> void:
	assert_false(MovementRules.jump_pressed_edge(false, false))
	assert_true(MovementRules.jump_pressed_edge(true, false), "fresh press is an edge")
	assert_false(MovementRules.jump_pressed_edge(true, true), "held press must not re-edge")
	assert_false(MovementRules.jump_pressed_edge(false, true))
	assert_false(MovementRules.jump_pressed_edge(false, false))

	var mission := MissionScript.new()
	assert_true(mission._update_jump_edge(true), "first press should edge")
	assert_false(mission._update_jump_edge(true), "holding jump must not auto-repeat")
	assert_false(mission._update_jump_edge(true))
	assert_false(mission._update_jump_edge(false), "release is not an edge")
	assert_true(mission._update_jump_edge(true), "release then press launches again")

	mission._jump_lockout = true
	assert_false(mission._update_jump_edge(true), "briefing/pause lockout suppresses held jump")
	assert_false(mission._update_jump_edge(true))
	assert_false(mission._update_jump_edge(false))
	assert_true(mission._update_jump_edge(true), "lockout clears after release")
	mission.free()


func test_jump_buffer_coyote_time_and_no_double_jump() -> void:
	var state := MovementRules.update_jump_timers(0.0, 0.0, false, true, FRAME)
	assert_in_delta(state.x, MovementRules.JUMP_BUFFER_TIME, 0.0001, "press sets jump buffer")
	assert_in_delta(state.y, 0.0, 0.0001)
	var expired := MovementRules.update_jump_timers(state.x, state.y, false, false, 0.2)
	assert_in_delta(expired.x, 0.0, 0.0001, "buffer expires after a short window")
	assert_in_delta(expired.y, 0.0, 0.0001)

	var grounded := MovementRules.update_jump_timers(0.0, 0.0, true, false, FRAME)
	assert_in_delta(grounded.y, MovementRules.JUMP_COYOTE_TIME, 0.0001, "floor refreshes coyote timer")
	assert_in_delta(grounded.x, 0.0, 0.0001)
	var airborne := MovementRules.update_jump_timers(grounded.x, grounded.y, false, false, FRAME)
	assert_less(airborne.y, grounded.y, "coyote time decays off floor")

	# Coyote jump: walking off a ledge and pressing within the window still launches once.
	assert_true(
		MovementRules.can_launch_jump(0.1, airborne.y, false, false, true, true, true),
		"coyote window should allow a ledge jump"
	)
	assert_false(
		MovementRules.can_launch_jump(0.1, 0.0, false, false, true, true, true),
		"airborne jump must require remaining coyote or floor contact"
	)

	# Jump buffer: pressing just before landing fires on touchdown.
	var buffered := MovementRules.update_jump_timers(0.0, 0.0, false, true, FRAME)
	for i in range(2):
		buffered = MovementRules.update_jump_timers(buffered.x, buffered.y, false, false, FRAME)
	var landed := MovementRules.update_jump_timers(buffered.x, buffered.y, true, false, FRAME)
	assert_true(
		MovementRules.can_launch_jump(landed.x, landed.y, true, false, true, true, true),
		"buffered press should launch on landing"
	)

	# Consumed launch + hold must not double jump or bunny-hop.
	var consumed := Vector2.ZERO
	assert_false(MovementRules.can_launch_jump(consumed.x, consumed.y, false, false, true, true, true))
	for i in range(20):
		consumed = MovementRules.update_jump_timers(consumed.x, consumed.y, true, false, FRAME)
	assert_in_delta(consumed.x, 0.0, 0.0001, "holding jump on the floor must not refill the buffer")
	assert_false(MovementRules.can_launch_jump(consumed.x, consumed.y, true, false, true, true, true))


func test_jump_eligibility_requires_control_life_and_headroom() -> void:
	assert_true(MovementRules.can_launch_jump(0.1, 0.1, true, false, true, true, true))
	assert_false(MovementRules.can_launch_jump(0.0, 0.1, true, false, true, true, true), "no buffered press")
	assert_false(MovementRules.can_launch_jump(0.1, 0.1, true, false, true, false, true), "controls disabled")
	assert_false(MovementRules.can_launch_jump(0.1, 0.1, true, false, true, true, false), "dead/downed")
	assert_false(
		MovementRules.can_launch_jump(0.1, 0.1, true, true, false, true, true),
		"crouched jump under low ceiling must be blocked"
	)
	assert_true(
		MovementRules.can_launch_jump(0.1, 0.1, true, true, true, true, true),
		"crouched jump with headroom should stand and launch"
	)


func test_floor_snap_disabled_airborne_and_restored() -> void:
	assert_in_delta(MovementRules.floor_snap_length(true), MovementRules.FLOOR_SNAP_LENGTH, 0.0001)
	assert_in_delta(MovementRules.floor_snap_length(true, false), MovementRules.FLOOR_SNAP_LENGTH, 0.0001)
	assert_in_delta(MovementRules.floor_snap_length(true, true), 0.0, 0.0001, "jump launch disables snap")
	assert_in_delta(MovementRules.floor_snap_length(false, false), 0.0, 0.0001, "airborne disables snap")
	assert_in_delta(MovementRules.floor_snap_length(false, true), 0.0, 0.0001)
	assert_in_delta(MovementRules.AIR_FLOOR_SNAP_LENGTH, 0.0, 0.0001)


func test_mission_step_jump_grounded_once_and_suppression() -> void:
	var ctx := _make_jump_mission()
	var mission = ctx["mission"]
	assert_true(mission._step_jump(FRAME, true, true), "grounded edge should launch")
	assert_in_delta(mission._jump_buffer, 0.0, 0.0001, "launch consumes buffer")
	assert_in_delta(mission._coyote_timer, 0.0, 0.0001, "launch clears coyote to prevent double jump")
	assert_false(mission._step_jump(FRAME, false, false), "airborne with no buffered/coyote jump")
	assert_false(mission._step_jump(FRAME, true, false), "fresh press in air cannot double jump")
	for i in range(12):
		assert_false(mission._step_jump(FRAME, false, false), "air press must not become a double jump")
	assert_in_delta(mission._jump_buffer, 0.0, 0.001, "airborne jump buffer should expire")
	assert_false(mission._step_jump(FRAME, false, true), "holding jump on the floor must not auto-bhop")
	assert_false(mission._step_jump(FRAME, false, true))
	assert_true(mission._step_jump(FRAME, true, true), "fresh grounded press launches again")

	mission._player_state_by_peer[1] = "dead"
	assert_false(mission._step_jump(FRAME, true, true), "dead player cannot jump")
	assert_in_delta(mission._jump_buffer, 0.0, 0.0001)
	mission._player_state_by_peer[1] = "downed"
	assert_false(mission._step_jump(FRAME, true, true), "downed player cannot jump")
	mission._player_state_by_peer.clear()

	mission._pause_active = true
	assert_false(mission._step_jump(FRAME, true, true), "paused player cannot jump")
	assert_in_delta(mission._jump_buffer, 0.0, 0.0001)
	mission._pause_active = false

	mission._briefing_active = true
	assert_false(mission._step_jump(FRAME, true, true), "briefing suppresses jump")
	assert_in_delta(mission._jump_buffer, 0.0, 0.0001)
	mission._briefing_active = false

	mission._leaving = true
	assert_false(mission._step_jump(FRAME, true, true), "leaving mission suppresses jump")
	mission._leaving = false
	_free_jump_mission(ctx)


func test_briefing_space_dismissal_locks_out_jump_until_release() -> void:
	var ctx := _make_jump_mission()
	var mission = ctx["mission"]
	mission._briefing_active = true
	var press := InputEventKey.new()
	press.keycode = KEY_SPACE
	press.pressed = true
	mission._handle_briefing_input(press)
	assert_false(mission._briefing_active, "Space dismisses briefing")
	assert_true(mission._jump_lockout, "Space dismissal must lock out jump")
	assert_false(mission._update_jump_edge(true), "held Space must not jump after briefing")
	assert_false(mission._update_jump_edge(false))
	assert_true(mission._update_jump_edge(true), "fresh Space press after release can jump")
	_free_jump_mission(ctx)


func test_crouch_jump_requires_headroom_and_stands_cleanly() -> void:
	var ctx := _make_jump_mission()
	var mission = ctx["mission"]
	var capsule: CapsuleShape3D = ctx["capsule"]
	mission._crouch_blend = 1.0
	mission._crouch_target = 1.0
	mission._apply_stance_visuals()
	Input.action_release("crouch")

	var low_ceiling := _make_probe_space(1.42)
	mission._headroom_space = low_ceiling["space"]
	assert_false(mission._step_jump(FRAME, true, true), "low ceiling blocks crouched jump")
	assert_in_delta(mission._crouch_target, 1.0, 0.0001)
	mission._update_stance(FRAME, true, false, false)
	assert_in_delta(mission._crouch_target, 1.0, 0.0001, "blocked crouch jump keeps player crouched")
	assert_in_delta(mission._crouch_blend, 1.0, 0.0001, "cannot stand through low ceiling")
	assert_in_delta(capsule.height, MovementRules.CROUCH_CAPSULE_HEIGHT, 0.001)
	_free_probe_space(low_ceiling)

	mission._clear_jump_timers()
	var high_ceiling := _make_probe_space(2.2)
	mission._headroom_space = high_ceiling["space"]
	Input.action_press("crouch")
	assert_true(mission._step_jump(FRAME, true, true), "headroom allows crouched jump")
	assert_in_delta(mission._crouch_target, 1.0, 0.0001)
	mission._update_stance(FRAME, true, false, true)
	assert_less(mission._crouch_target, 0.5, "jump launch stands the player")
	assert_less(mission._crouch_blend, 1.0, "crouch blend rises toward standing on jump")
	assert_greater(mission._crouch_blend, 0.0)
	Input.action_release("crouch")
	_free_probe_space(high_ceiling)
	mission._headroom_space = null
	_free_jump_mission(ctx)
