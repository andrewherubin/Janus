extends "res://tests/framework/test_case.gd"

## Grounded movement, crouch/stance, head-bob, and HUD stance indicator tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")


func _collect_controls(node: Node, out: Array[Control]) -> void:
	if node is Control:
		out.append(node as Control)
	for child in node.get_children():
		_collect_controls(child, out)


func _make_stance_mission() -> Dictionary:
	var mission = MissionScript.new()
	var player := CharacterBody3D.new()
	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, MovementRules.camera_pivot_y(0.0), 0.0)
	var shape_node := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = MovementRules.PLAYER_RADIUS
	capsule.height = MovementRules.STAND_CAPSULE_HEIGHT
	shape_node.shape = capsule
	mission._player = player
	mission._player_shape = shape_node
	mission._camera_pivot = pivot
	return {
		"mission": mission,
		"player": player,
		"pivot": pivot,
		"shape": shape_node,
		"capsule": capsule,
	}


func _free_stance_mission(ctx: Dictionary) -> void:
	(ctx["shape"] as Node).free()
	(ctx["player"] as Node).free()
	(ctx["pivot"] as Node).free()
	(ctx["mission"] as Node).free()


func test_movement_speeds_are_grounded_and_crouch_slows_player() -> void:
	assert_greater(MovementRules.RUN_SPEED, 3.0)
	assert_less(MovementRules.RUN_SPEED, 6.0)
	assert_greater(MovementRules.SPRINT_SPEED, MovementRules.RUN_SPEED)
	assert_true(
		MovementRules.CROUCH_SPEED_FACTOR >= 0.55 and MovementRules.CROUCH_SPEED_FACTOR <= 0.60,
		"crouch speed should stay around 55-60 percent of standing"
	)
	assert_in_delta(MovementRules.speed_for(false, 0.0), MovementRules.RUN_SPEED, 0.0001)
	assert_in_delta(MovementRules.speed_for(true, 0.0), MovementRules.SPRINT_SPEED, 0.0001)
	assert_in_delta(
		MovementRules.speed_for(false, 1.0),
		MovementRules.RUN_SPEED * MovementRules.CROUCH_SPEED_FACTOR,
		0.0001
	)
	assert_less(MovementRules.speed_for(false, 1.0), MovementRules.RUN_SPEED * 0.6)
	assert_less(MovementRules.speed_for(false, 0.5), MovementRules.RUN_SPEED)
	assert_greater(MovementRules.speed_for(false, 0.5), MovementRules.speed_for(false, 1.0))
	assert_greater(MovementRules.GRAVITY, 0.0)
	assert_true(MovementRules.AIR_ACCELERATION < MovementRules.GROUND_ACCELERATION * 0.3)


func test_sprint_requires_forward_movement_and_cancels_when_crouched_or_aiming() -> void:
	assert_true(MovementRules.wants_sprint(Vector2(0.0, 1.0), true, false, false))
	assert_true(MovementRules.wants_sprint(Vector2(0.3, 0.9), true, false, false))
	assert_false(MovementRules.wants_sprint(Vector2(0.0, -1.0), true, false, false))
	assert_false(MovementRules.wants_sprint(Vector2(1.0, 0.0), true, false, false))
	assert_false(MovementRules.wants_sprint(Vector2(0.0, 1.0), false, false, false))
	assert_false(MovementRules.wants_sprint(Vector2(0.0, 1.0), true, true, false))
	assert_false(MovementRules.wants_sprint(Vector2(0.0, 1.0), true, false, true))
	assert_false(MovementRules.wants_sprint(Vector2.ZERO, true, false, false))


func test_direction_scaling_strafe_backpedal_and_basis_mapping() -> void:
	var forward := MovementRules.scaled_local_input(Vector2(0.0, 1.0))
	assert_in_delta(forward.length(), 1.0, 0.0001)
	var strafe := MovementRules.scaled_local_input(Vector2(1.0, 0.0))
	assert_in_delta(strafe.length(), MovementRules.STRAFE_SPEED_FACTOR, 0.0001)
	var back := MovementRules.scaled_local_input(Vector2(0.0, -1.0))
	assert_in_delta(back.length(), MovementRules.BACKPEDAL_SPEED_FACTOR, 0.0001)
	assert_greater(strafe.length(), back.length())
	var diagonal := MovementRules.scaled_local_input(Vector2(1.0, 1.0))
	assert_less_equal(diagonal.length(), 1.0)
	assert_greater(diagonal.length(), back.length())

	var identity_forward := MovementRules.desired_ground_velocity(
		Vector2(0.0, 1.0), Basis.IDENTITY, MovementRules.RUN_SPEED
	)
	assert_in_delta(identity_forward.x, 0.0, 0.0001)
	assert_in_delta(identity_forward.y, 0.0, 0.0001)
	assert_in_delta(identity_forward.z, -MovementRules.RUN_SPEED, 0.0001)
	var identity_right := MovementRules.desired_ground_velocity(
		Vector2(1.0, 0.0), Basis.IDENTITY, MovementRules.RUN_SPEED
	)
	assert_in_delta(identity_right.x, MovementRules.RUN_SPEED * MovementRules.STRAFE_SPEED_FACTOR, 0.0001)
	assert_in_delta(identity_right.z, 0.0, 0.0001)

	var rotated := Basis(Vector3.UP, PI * 0.5)
	var rotated_forward := MovementRules.desired_ground_velocity(
		Vector2(0.0, 1.0), rotated, MovementRules.RUN_SPEED
	)
	assert_in_delta(rotated_forward.x, -MovementRules.RUN_SPEED, 0.0001)
	assert_in_delta(rotated_forward.z, 0.0, 0.0001)
	assert_eq(
		MovementRules.desired_ground_velocity(Vector2.ZERO, Basis.IDENTITY, MovementRules.RUN_SPEED),
		Vector3.ZERO
	)


func test_ground_acceleration_is_weighty_but_responsive() -> void:
	var dt := 1.0 / 60.0
	var target := Vector3(MovementRules.RUN_SPEED, 0.0, 0.0)
	var after_one := MovementRules.accelerate_velocity(Vector3.ZERO, target, dt, true)
	assert_greater(after_one.x, 0.0, "player should start moving immediately")
	assert_less(after_one.x, MovementRules.RUN_SPEED * 0.25, "acceleration should not snap to full speed")
	var velocity := Vector3.ZERO
	var frames_to_max := 0
	while velocity.x < MovementRules.RUN_SPEED - 0.001 and frames_to_max < 120:
		velocity = MovementRules.accelerate_velocity(velocity, target, dt, true)
		frames_to_max += 1
	assert_greater(frames_to_max, 4, "acceleration should take a few frames")
	assert_less(frames_to_max, 20, "acceleration should still feel snappy")
	assert_in_delta(velocity.x, MovementRules.RUN_SPEED, 0.001)
	assert_less_equal(velocity.x, MovementRules.RUN_SPEED + 0.0001, "velocity must not overshoot max speed")


func test_ground_deceleration_stops_crisply_with_low_drift() -> void:
	var dt := 1.0 / 60.0
	var velocity := Vector3(0.0, 0.0, -MovementRules.RUN_SPEED)
	var after_one := MovementRules.accelerate_velocity(velocity, Vector3.ZERO, dt, true)
	assert_less(after_one.length(), velocity.length())
	assert_greater(after_one.length(), 0.0)
	var drift := 0.0
	var frames := 0
	while velocity.length() > 0.0001 and frames < 240:
		velocity = MovementRules.accelerate_velocity(velocity, Vector3.ZERO, dt, true)
		drift += velocity.length() * dt
		frames += 1
	assert_in_delta(velocity.length(), 0.0, 0.0001, "player should come to a full stop")
	assert_less(frames, 15, "stop should be crisp")
	assert_less(drift, 0.5, "residual stop drift should stay small")
	assert_less(drift, MovementRules.RUN_SPEED * 0.15)

	var reversing := Vector3(MovementRules.RUN_SPEED, 0.0, 0.0)
	var reverse_target := Vector3(-MovementRules.RUN_SPEED, 0.0, 0.0)
	var reversed_step := MovementRules.accelerate_velocity(reversing, reverse_target, dt, true)
	var decel_drop := absf(reversing.x - reversed_step.x)
	assert_in_delta(decel_drop, MovementRules.GROUND_DECELERATION * dt, 0.0001, "direction reversal uses deceleration")


func test_air_control_is_reduced_and_keeps_momentum() -> void:
	var dt := 1.0 / 60.0
	var target := Vector3(MovementRules.RUN_SPEED, 0.0, 0.0)
	var ground := Vector3.ZERO
	var air := Vector3.ZERO
	for i in range(12):
		ground = MovementRules.accelerate_velocity(ground, target, dt, true)
		air = MovementRules.accelerate_velocity(air, target, dt, false)
	assert_greater(ground.x, air.x * 3.0, "air acceleration should be much lower than ground acceleration")
	assert_less(air.x, MovementRules.RUN_SPEED * 0.5)

	var coasting := Vector3(MovementRules.RUN_SPEED, 0.0, 0.0)
	for i in range(12):
		coasting = MovementRules.accelerate_velocity(coasting, Vector3.ZERO, dt, false)
	assert_greater(coasting.x, MovementRules.RUN_SPEED * 0.9, "air should preserve horizontal momentum")
	var landing_stop := Vector3(MovementRules.RUN_SPEED, 0.0, 0.0)
	for i in range(12):
		landing_stop = MovementRules.accelerate_velocity(landing_stop, Vector3.ZERO, dt, true)
	assert_in_delta(landing_stop.x, 0.0, 0.0001, "grounded friction should stop quickly")


func test_gravity_and_grounded_handling() -> void:
	var dt := 1.0 / 60.0
	assert_in_delta(
		MovementRules.apply_gravity(0.0, dt, true),
		MovementRules.GROUND_STICK_VELOCITY,
		0.0001
	)
	assert_less(MovementRules.GROUND_STICK_VELOCITY, 0.0)
	var falling := MovementRules.apply_gravity(0.0, dt, false)
	assert_in_delta(falling, -MovementRules.GRAVITY * dt, 0.0001)
	assert_less(MovementRules.apply_gravity(falling, dt, false), falling)
	var kept_x := MovementRules.accelerate_velocity(Vector3(1.0, -3.0, 2.0), Vector3.ZERO, dt, false)
	assert_in_delta(kept_x.y, -3.0, 0.0001, "horizontal solver should preserve vertical velocity")


func test_crouch_blend_and_stance_geometry() -> void:
	assert_in_delta(MovementRules.blend_crouch(0.0, 1.0, 0.0), 0.0, 0.0001)
	var partial := MovementRules.blend_crouch(0.0, 1.0, 0.05)
	assert_greater(partial, 0.0, "crouch should transition rather than snap")
	assert_less(partial, 1.0)
	assert_in_delta(partial, 0.05 / MovementRules.CROUCH_TRANSITION_TIME, 0.0001)
	var down := 0.0
	var down_frames := 0
	while down < 1.0 and down_frames < 120:
		down = MovementRules.blend_crouch(down, 1.0, 1.0 / 60.0)
		down_frames += 1
	assert_in_delta(down, 1.0, 0.0001)
	assert_less(down_frames, 15, "crouch transition should be short")
	var up := 1.0
	var up_frames := 0
	while up > 0.0 and up_frames < 120:
		up = MovementRules.blend_crouch(up, 0.0, 1.0 / 60.0)
		up_frames += 1
	assert_in_delta(up, 0.0, 0.0001)
	assert_less(up_frames, 15, "stand transition should be short")
	assert_in_delta(MovementRules.blend_crouch(1.0, 1.0, 0.1), 1.0, 0.0001)
	assert_in_delta(MovementRules.blend_crouch(0.0, 0.0, 0.1), 0.0, 0.0001)
	assert_in_delta(MovementRules.blend_crouch(-2.0, -1.0, 0.1), 0.0, 0.0001)

	assert_in_delta(MovementRules.smooth_blend(0.0), 0.0, 0.0001)
	assert_in_delta(MovementRules.smooth_blend(1.0), 1.0, 0.0001)
	assert_greater(MovementRules.smooth_blend(0.25), 0.0)
	assert_less(MovementRules.smooth_blend(0.25), 0.25)
	assert_in_delta(MovementRules.capsule_height(0.0), MovementRules.STAND_CAPSULE_HEIGHT, 0.0001)
	assert_in_delta(MovementRules.capsule_height(1.0), MovementRules.CROUCH_CAPSULE_HEIGHT, 0.0001)
	assert_greater(MovementRules.CROUCH_CAPSULE_HEIGHT, MovementRules.PLAYER_RADIUS * 2.0)
	assert_in_delta(MovementRules.eye_height(0.0), MovementRules.STAND_EYE_HEIGHT, 0.0001)
	assert_in_delta(MovementRules.eye_height(1.0), MovementRules.CROUCH_EYE_HEIGHT, 0.0001)
	assert_in_delta(MovementRules.camera_pivot_y(0.0), 0.6, 0.0001)
	assert_in_delta(MovementRules.camera_pivot_y(1.0), 0.1, 0.0001)
	assert_less(MovementRules.camera_pivot_y(0.5), MovementRules.camera_pivot_y(0.0))
	assert_greater(MovementRules.camera_pivot_y(0.5), MovementRules.camera_pivot_y(1.0))
	for blend in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var height := MovementRules.capsule_height(blend)
		var offset := MovementRules.capsule_center_offset(blend)
		assert_in_delta(
			offset - height * 0.5,
			-MovementRules.STAND_CAPSULE_HEIGHT * 0.5,
			0.0001,
			"capsule bottom must stay fixed to the feet across crouch blend"
		)
		assert_less_equal(MovementRules.eye_height(blend), height, "eye must stay inside capsule top")


func test_head_bob_amplitude_is_bounded_and_scaled() -> void:
	var max_y := 0.0
	var max_x := 0.0
	for i in range(720):
		var phase := TAU * float(i) / 120.0
		var offset := MovementRules.camera_bob_offset(phase, 1.0, 1.25, 0.0, 0.0, true)
		max_y = maxf(max_y, absf(offset.y))
		max_x = maxf(max_x, absf(offset.x))
	assert_greater(max_y, 0.005, "bob should be perceptible")
	assert_less_equal(max_y, 0.03, "bob must stay subtle")
	assert_greater(max_x, 0.001)
	assert_less_equal(max_x, 0.012, "lateral bob must stay very subtle")
	assert_eq(MovementRules.camera_bob_offset(1.0, 0.0, 1.0, 0.0, 0.0, true), Vector3.ZERO)
	assert_eq(MovementRules.camera_bob_offset(1.0, 1.0, 0.0, 0.0, 0.0, true), Vector3.ZERO)

	var phase_peak := PI * 0.5
	var hip := MovementRules.camera_bob_offset(phase_peak, 1.0, 1.0, 0.0, 0.0, false)
	var ads := MovementRules.camera_bob_offset(phase_peak, 1.0, 1.0, 0.0, 1.0, false)
	var crouched := MovementRules.camera_bob_offset(phase_peak, 1.0, 1.0, 1.0, 0.0, false)
	var sprint := MovementRules.camera_bob_offset(phase_peak, 1.0, 1.0, 0.0, 0.0, true)
	assert_less(absf(ads.y), absf(hip.y), "ADS should damp camera bob")
	assert_less(absf(crouched.y), absf(hip.y), "crouch should damp camera bob")
	assert_greater(absf(sprint.y), absf(hip.y), "sprint should slightly raise bob")
	assert_in_delta(absf(ads.y), absf(hip.y) * MovementRules.BOB_ADS_SCALE, 0.0001)

	assert_in_delta(MovementRules.head_bob_rate(0.0), MovementRules.BOB_IDLE_RATE, 0.0001)
	assert_greater(MovementRules.head_bob_rate(2.0), MovementRules.head_bob_rate(0.0))
	assert_greater_equal(MovementRules.head_bob_rate(4.0), MovementRules.head_bob_rate(0.0))
	assert_less_equal(MovementRules.head_bob_rate(100.0), MovementRules.BOB_MAX_RATE)


func test_landing_dip_is_bounded_and_recovers() -> void:
	assert_eq(MovementRules.landing_dip_impulse(0.0), 0.0)
	assert_eq(MovementRules.landing_dip_impulse(MovementRules.LANDING_DIP_THRESHOLD), 0.0)
	var soft := MovementRules.landing_dip_impulse(4.0)
	assert_less(soft, 0.0)
	assert_greater_equal(soft, MovementRules.LANDING_DIP_MIN)
	var hard := MovementRules.landing_dip_impulse(100.0)
	assert_in_delta(hard, MovementRules.LANDING_DIP_MIN, 0.0001)

	var dip := soft
	for i in range(120):
		var next := MovementRules.recover_landing_dip(dip, 1.0 / 60.0)
		assert_less_equal(next, 0.0)
		assert_greater_equal(next, dip, "landing dip should recover toward zero")
		dip = next
	assert_in_delta(dip, 0.0, 0.0001)
	assert_in_delta(MovementRules.recover_landing_dip(0.0, 1.0), 0.0, 0.0001)


func test_mission_crouch_transition_moves_capsule_eye_and_hud_stance() -> void:
	var ctx := _make_stance_mission()
	var mission = ctx["mission"]
	var pivot: Node3D = ctx["pivot"]
	var capsule: CapsuleShape3D = ctx["capsule"]
	var shape_node: CollisionShape3D = ctx["shape"]
	Input.action_press("crouch")
	mission._update_stance(0.05, true)
	assert_greater(mission._crouch_blend, 0.0, "crouch should blend in")
	assert_less(mission._crouch_blend, 1.0, "crouch should not snap in one step")
	assert_less(capsule.height, MovementRules.STAND_CAPSULE_HEIGHT)
	assert_greater(capsule.height, MovementRules.CROUCH_CAPSULE_HEIGHT)
	assert_less(pivot.position.y, 0.6)
	assert_greater(pivot.position.y, 0.1)
	assert_in_delta(
		shape_node.position.y - capsule.height * 0.5,
		-MovementRules.STAND_CAPSULE_HEIGHT * 0.5,
		0.0001,
		"crouch shape should keep feet planted"
	)
	for i in range(6):
		mission._update_stance(0.05, true)
	assert_in_delta(mission._crouch_blend, 1.0, 0.0001)
	assert_in_delta(capsule.height, MovementRules.CROUCH_CAPSULE_HEIGHT, 0.0001)
	assert_in_delta(pivot.position.y, MovementRules.camera_pivot_y(1.0), 0.0001)
	assert_in_delta(shape_node.position.y, MovementRules.capsule_center_offset(1.0), 0.0001)

	Input.action_release("crouch")
	mission._update_stance(0.05, false, false)
	assert_in_delta(mission._crouch_blend, 1.0, 0.0001, "pause should freeze the current stance")
	mission._update_stance(0.05, true)
	assert_less(mission._crouch_blend, 1.0, "releasing crouch should blend back up")
	assert_greater(mission._crouch_blend, 0.0)
	for i in range(6):
		mission._update_stance(0.05, true)
	assert_in_delta(mission._crouch_blend, 0.0, 0.0001)
	assert_in_delta(capsule.height, MovementRules.STAND_CAPSULE_HEIGHT, 0.0001)
	assert_in_delta(pivot.position.y, 0.6, 0.0001)
	assert_in_delta(shape_node.position.y, 0.0, 0.0001)

	mission._crouch_blend = 1.0
	mission._crouch_target = 1.0
	mission._apply_stance_visuals()
	mission._update_stance(0.05, false, true)
	assert_less(mission._crouch_target, 0.5, "dead/downed players should be forced to stand")
	assert_less(mission._crouch_blend, 1.0)
	Input.action_release("crouch")
	_free_stance_mission(ctx)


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
	var strict_space := PhysicsServer3D.space_get_direct_state(space_rid)
	return {
		"space_rid": space_rid,
		"body_rid": body_rid,
		"shape_rid": shape_rid,
		"space": strict_space,
	}


func _free_probe_space(probe: Dictionary) -> void:
	PhysicsServer3D.free_rid(probe["shape_rid"])
	PhysicsServer3D.free_rid(probe["body_rid"])
	PhysicsServer3D.free_rid(probe["space_rid"])


func test_ceiling_blocks_standing_until_headroom_clears() -> void:
	var ctx := _make_stance_mission()
	var mission = ctx["mission"]
	var player: CharacterBody3D = ctx["player"]
	var capsule: CapsuleShape3D = ctx["capsule"]
	player.position = Vector3(0.0, MovementRules.BODY_CENTER_HEIGHT, 0.0)
	mission._crouch_blend = 1.0
	mission._crouch_target = 1.0
	mission._apply_stance_visuals()

	# Ceiling underside at 1.22m: blocks the 1.6m standing capsule, clears the 1.05m crouch capsule.
	var low_ceiling := _make_probe_space(1.42)
	mission._headroom_space = low_ceiling["space"]
	assert_false(mission._can_stand_up(), "low ceiling should block standing")
	Input.action_release("crouch")
	mission._update_stance(0.05, true)
	assert_in_delta(mission._crouch_target, 1.0, 0.0001, "blocked player must stay crouched")
	assert_in_delta(mission._crouch_blend, 1.0, 0.0001, "blocked player must not rise under a ceiling")
	assert_in_delta(capsule.height, MovementRules.CROUCH_CAPSULE_HEIGHT, 0.001)
	_free_probe_space(low_ceiling)

	# High ceiling cleans headroom: standing is allowed again and the player blends up.
	var high_ceiling := _make_probe_space(2.2)
	mission._headroom_space = high_ceiling["space"]
	assert_true(mission._can_stand_up(), "high ceiling should allow standing")
	mission._update_stance(0.05, true)
	assert_less(mission._crouch_target, 0.5, "player should stand once headroom is clear")
	assert_less(mission._crouch_blend, 1.0)
	assert_greater(mission._crouch_blend, 0.0)
	_free_probe_space(high_ceiling)
	mission._headroom_space = null
	Input.action_release("crouch")
	_free_stance_mission(ctx)


func test_mission_camera_motion_is_bounded_and_keeps_pitch_and_fov() -> void:
	var mission = MissionScript.new()
	var camera := Camera3D.new()
	var pivot := Node3D.new()
	camera.fov = 68.0
	pivot.rotation.x = 0.2
	mission._camera = camera
	mission._camera_pivot = pivot
	mission._landing_dip = -0.04
	mission._update_camera_motion(1.0 / 60.0)
	assert_in_delta(camera.fov, 68.0, 0.0001, "camera bob must not alter FOV/ADS state")
	assert_in_delta(pivot.rotation.x, 0.2, 0.0001, "camera bob must not alter look pitch")
	assert_greater(mission._landing_dip, -0.04)
	assert_less(mission._landing_dip, 0.0)
	assert_greater_equal(camera.position.y, MovementRules.LANDING_DIP_MIN - 0.001)
	assert_less_equal(camera.position.y, 0.001)
	assert_in_delta(camera.position.x, 0.0, 0.0001)
	for i in range(60):
		mission._update_camera_motion(1.0 / 60.0)
	assert_in_delta(mission._landing_dip, 0.0, 0.0001)
	assert_in_delta(camera.position.y, 0.0, 0.0001)
	assert_in_delta(camera.position.x, 0.0, 0.0001)
	camera.free()
	pivot.free()
	mission.free()


func test_hud_stance_indicator_is_tiny_and_pointer_ignoring() -> void:
	assert_eq(MissionHudScript.stance_text(0.0, false), "")
	assert_eq(MissionHudScript.stance_text(0.4, false), "")
	assert_eq(MissionHudScript.stance_text(0.5, false), "CROUCH")
	assert_eq(MissionHudScript.stance_text(1.0, false), "CROUCH")
	assert_eq(MissionHudScript.stance_text(0.0, true), "SPRINT")
	assert_eq(MissionHudScript.stance_text(1.0, true), "CROUCH")

	var host := Node.new()
	var hud = MissionHudScript.new()
	hud.build(host)
	var controls: Array[Control] = []
	_collect_controls(host, controls)
	assert_less_equal(controls.size(), 48, "stance indicator must keep HUD compact")
	for control in controls:
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_is_not_null(hud.stance_label)
	assert_false(hud.stance_label.visible)
	hud.refresh({"stance": "CROUCH"})
	assert_true(hud.stance_label.visible)
	assert_eq(hud.stance_label.text, "CROUCH")
	assert_less_equal(hud.stance_label.get_theme_font_size("font_size"), 22)
	hud.refresh({"stance": "SPRINT"})
	assert_true(hud.stance_label.visible)
	assert_eq(hud.stance_label.text, "SPRINT")
	hud.refresh({"stance": ""})
	assert_false(hud.stance_label.visible)
	host.free()


func test_mission_refresh_hud_exposes_stance_state() -> void:
	var mission = MissionScript.new()
	mission._build_hud()
	mission._crouch_blend = 1.0
	mission._sprinting = false
	mission._refresh_hud()
	assert_true(mission._hud.stance_label.visible)
	assert_eq(mission._hud.stance_label.text, "CROUCH")
	mission._crouch_blend = 0.0
	mission._sprinting = true
	mission._refresh_hud()
	assert_true(mission._hud.stance_label.visible)
	assert_eq(mission._hud.stance_label.text, "SPRINT")
	mission._sprinting = false
	mission._refresh_hud()
	assert_false(mission._hud.stance_label.visible)
	mission.free()
