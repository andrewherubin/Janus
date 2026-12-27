extends "res://tests/framework/test_case.gd"

## Deterministic embodied view-motion rules, stride/view response bounds, and mission camera integration tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const FRAME := 1.0 / 60.0


func _sample(overrides: Dictionary = {}) -> Dictionary:
	var value := {
		"active": true,
		"grounded": true,
		"distance": 0.0,
		"velocity_local": Vector2.ZERO,
		"yaw": 0.0,
		"crouch_blend": 0.0,
		"aim_blend": 0.0,
		"sprinting": false,
	}
	for key in overrides.keys():
		value[key] = overrides[key]
	return value


func _run_forward(duration: float, speed: float, crouch_blend: float = 0.0, aim_blend: float = 0.0) -> Dictionary:
	var state := ViewMotionRules.initial_state()
	var frames := int(round(duration / FRAME))
	var max_abs_x := 0.0
	var max_abs_y := 0.0
	var max_abs_z := 0.0
	var max_abs_pitch_deg := 0.0
	var max_abs_roll_deg := 0.0
	var max_stride_amplitude := 0.0
	var position := Vector3.ZERO
	var rotation := Vector3.ZERO
	for i in range(frames):
		var sample := _sample({
			"distance": speed * FRAME,
			"velocity_local": Vector2(0.0, speed),
			"crouch_blend": crouch_blend,
			"aim_blend": aim_blend,
		})
		var frame := ViewMotionRules.step(state, FRAME, sample)
		state = frame["state"]
		position = frame["position"]
		rotation = frame["rotation"]
		max_abs_x = maxf(max_abs_x, absf(position.x))
		max_abs_y = maxf(max_abs_y, absf(position.y))
		max_abs_z = maxf(max_abs_z, absf(position.z))
		max_abs_pitch_deg = maxf(max_abs_pitch_deg, absf(rad_to_deg(rotation.x)))
		max_abs_roll_deg = maxf(max_abs_roll_deg, absf(rad_to_deg(rotation.z)))
		max_stride_amplitude = maxf(max_stride_amplitude, float(frame.get("stride_amplitude", 0.0)))
	return {
		"state": state,
		"position": position,
		"rotation": rotation,
		"max_abs_x": max_abs_x,
		"max_abs_y": max_abs_y,
		"max_abs_z": max_abs_z,
		"max_abs_pitch_deg": max_abs_pitch_deg,
		"max_abs_roll_deg": max_abs_roll_deg,
		"max_stride_amplitude": max_stride_amplitude,
	}


func _mixed_sample(index: int, aim_blend: float = 0.0) -> Dictionary:
	var t := float(index) * FRAME
	var local := Vector2(
		sin(t * 1.7) * MovementRules.RUN_SPEED * 0.9,
		0.5 * MovementRules.RUN_SPEED + 0.5 * MovementRules.RUN_SPEED * cos(t * 1.3)
	)
	var grounded := (index % 180) < 150
	var active := (index % 240) < 220
	var crouch := clampf(sin(t * 0.9) * 0.5 + 0.5, 0.0, 1.0)
	var distance := local.length() * FRAME if grounded and active else 0.0
	return _sample({
		"active": active,
		"grounded": grounded,
		"distance": distance,
		"velocity_local": local,
		"yaw": t * 2.2,
		"crouch_blend": crouch,
		"aim_blend": aim_blend,
	})


func _run_scenario(frames: int, aim_blend: float) -> Dictionary:
	var state := ViewMotionRules.initial_state()
	var max_abs_x := 0.0
	var max_abs_y := 0.0
	var max_abs_z := 0.0
	var max_abs_pitch_deg := 0.0
	var max_abs_roll_deg := 0.0
	for i in range(frames):
		var frame := ViewMotionRules.step(state, FRAME, _mixed_sample(i, aim_blend))
		state = frame["state"]
		var position: Vector3 = frame["position"]
		var rotation: Vector3 = frame["rotation"]
		max_abs_x = maxf(max_abs_x, absf(position.x))
		max_abs_y = maxf(max_abs_y, absf(position.y))
		max_abs_z = maxf(max_abs_z, absf(position.z))
		max_abs_pitch_deg = maxf(max_abs_pitch_deg, absf(rad_to_deg(rotation.x)))
		max_abs_roll_deg = maxf(max_abs_roll_deg, absf(rad_to_deg(rotation.z)))
	return {
		"state": state,
		"max_abs_x": max_abs_x,
		"max_abs_y": max_abs_y,
		"max_abs_z": max_abs_z,
		"max_abs_pitch_deg": max_abs_pitch_deg,
		"max_abs_roll_deg": max_abs_roll_deg,
	}


func test_spring_and_damp_helpers_are_stable() -> void:
	assert_in_delta(ViewMotionRules.damp(0.0, 1.0, 8.0, 0.0), 0.0, 0.0001)
	assert_in_delta(ViewMotionRules.damp(0.0, 1.0, 8.0, 1.0), 1.0 - exp(-8.0), 0.0001)
	assert_in_delta(ViewMotionRules.damp(1.0, 0.0, 4.0, 0.0), 1.0, 0.0001)

	var still := ViewMotionRules.step_spring(1.0, 0.0, 0.0, 70.0, 16.0, 0.0)
	assert_eq(still, Vector2(1.0, 0.0))
	var spring := Vector2.ZERO
	for i in range(120):
		spring = ViewMotionRules.step_spring(spring.x, spring.y, 0.5, 70.0, 16.0, FRAME)
	assert_in_delta(spring.x, 0.5, 0.001, "spring should settle on target")
	assert_less(absf(spring.y), 0.01, "settled spring velocity should be near zero")
	var coarse := ViewMotionRules.step_spring(0.0, 0.0, 1.0, 70.0, 16.0, 1.0)
	assert_in_delta(coarse.x, 1.0, 0.01, "substepped spring should stay stable for large delta")
	assert_less(absf(coarse.x), 2.0, "spring must not explode")


func test_stride_cycle_and_phase_are_distance_driven() -> void:
	var walk_cycle := ViewMotionRules.stride_cycle_distance(MovementRules.RUN_SPEED, 0.0)
	var sprint_cycle := ViewMotionRules.stride_cycle_distance(MovementRules.SPRINT_SPEED, 0.0)
	var crouch_cycle := ViewMotionRules.stride_cycle_distance(MovementRules.RUN_SPEED, 1.0)
	var crouch_speed_cycle := ViewMotionRules.stride_cycle_distance(
		MovementRules.RUN_SPEED * MovementRules.CROUCH_SPEED_FACTOR, 1.0
	)
	assert_greater(walk_cycle, 1.0)
	assert_greater(sprint_cycle, walk_cycle, "sprint stride length should be longer")
	assert_less(crouch_cycle, walk_cycle, "crouch stride length should be shorter")
	assert_in_delta(crouch_cycle, walk_cycle * ViewMotionRules.STRIDE_CROUCH_SCALE, 0.0001)
	assert_greater(crouch_speed_cycle, 0.5)

	assert_in_delta(ViewMotionRules.advance_stride_phase(0.0, 0.0, 4.6, 0.0), 0.0, 0.0001)
	assert_in_delta(ViewMotionRules.advance_stride_phase(0.5, 0.0, 4.6, 0.0), 0.5, 0.0001)
	var moved := ViewMotionRules.advance_stride_phase(0.0, 0.25, MovementRules.RUN_SPEED, 0.0)
	assert_in_delta(moved, TAU * 0.25 / walk_cycle, 0.0001, "phase advances by distance / stride cycle")

	var state := ViewMotionRules.initial_state()
	for i in range(120):
		var frame := ViewMotionRules.step(state, FRAME, _sample())
		state = frame["state"]
		assert_less_equal(absf((frame["position"] as Vector3).y), ViewMotionRules.IDLE_VERTICAL + 0.0001)
	assert_in_delta(float(state["phase"]), 0.0, 0.0001, "time alone must not advance stride phase")
	assert_less_equal(float(state["stride"]), 0.0001, "stationary time must not build stride amount")

	var run_state := ViewMotionRules.initial_state()
	var phase_before := 0.0
	var phase_after := 0.0
	for i in range(90):
		var frame := ViewMotionRules.step(
			run_state,
			FRAME,
			_sample({"distance": MovementRules.RUN_SPEED * FRAME, "velocity_local": Vector2(0.0, MovementRules.RUN_SPEED)})
		)
		run_state = frame["state"]
		phase_before = phase_after
		phase_after = float(run_state["phase"])
		if i > 2:
			assert_greater(
				wrapf(phase_after - phase_before, 0.0, TAU),
				0.0,
				"grounded movement should keep advancing stride phase"
			)
	assert_greater(float(run_state["stride"]), 0.9)

	var frozen_phase := float(run_state["phase"])
	for i in range(90):
		var frame := ViewMotionRules.step(
			run_state,
			FRAME,
			_sample({"distance": 0.0, "velocity_local": Vector2(0.0, MovementRules.RUN_SPEED)})
		)
		run_state = frame["state"]
		assert_in_delta(float(run_state["phase"]), frozen_phase, 0.0001, "blocked/zero-distance movement must not bob phase")
	assert_less(float(run_state["stride"]), 0.05, "stride amount should decay when no ground distance is covered")


func test_stride_amplitudes_differ_run_sprint_and_crouch() -> void:
	var run := _run_forward(3.0, MovementRules.RUN_SPEED)
	var sprint := _run_forward(3.0, MovementRules.SPRINT_SPEED)
	var crouch := _run_forward(
		3.0,
		MovementRules.RUN_SPEED * MovementRules.CROUCH_SPEED_FACTOR,
		1.0
	)
	assert_greater(run["max_abs_y"], 0.012, "run stride should be visible but subtle")
	assert_greater(run["max_abs_x"], 0.007)
	assert_greater(run["max_abs_roll_deg"], 0.3)
	assert_less_equal(run["max_abs_y"], ViewMotionRules.MAX_VERTICAL_OFFSET)
	assert_less_equal(sprint["max_abs_y"], ViewMotionRules.MAX_VERTICAL_OFFSET)
	assert_greater(sprint["max_stride_amplitude"], run["max_stride_amplitude"] * 1.15, "sprint should stride a little larger")
	assert_greater(sprint["max_abs_x"], run["max_abs_x"] * 1.15)
	assert_less(crouch["max_stride_amplitude"], run["max_stride_amplitude"] * 0.6, "crouch walk should be lower and shorter")
	assert_less(crouch["max_abs_x"], run["max_abs_x"] * 0.6)
	assert_less(crouch["max_abs_roll_deg"], run["max_abs_roll_deg"] * 0.6)

	var run_cadence := MovementRules.RUN_SPEED / ViewMotionRules.stride_cycle_distance(MovementRules.RUN_SPEED, 0.0)
	var sprint_cadence := MovementRules.SPRINT_SPEED / ViewMotionRules.stride_cycle_distance(MovementRules.SPRINT_SPEED, 0.0)
	var crouch_cadence := (
		MovementRules.RUN_SPEED * MovementRules.CROUCH_SPEED_FACTOR
		/ ViewMotionRules.stride_cycle_distance(
			MovementRules.RUN_SPEED * MovementRules.CROUCH_SPEED_FACTOR, 1.0
		)
	)
	assert_greater(sprint_cadence, run_cadence)
	assert_less(crouch_cadence, run_cadence)


func test_view_motion_amplitudes_are_bounded_in_all_states() -> void:
	var result := _run_scenario(360, 0.0)
	assert_less_equal(result["max_abs_x"], ViewMotionRules.MAX_LATERAL_OFFSET + 0.0001)
	assert_less_equal(result["max_abs_y"], ViewMotionRules.MAX_VERTICAL_OFFSET + 0.0001)
	assert_less_equal(result["max_abs_z"], ViewMotionRules.MAX_FORE_AFT_OFFSET + 0.0001)
	assert_less_equal(result["max_abs_roll_deg"], ViewMotionRules.MAX_ROLL_DEG + 0.0001)
	assert_less_equal(result["max_abs_pitch_deg"], ViewMotionRules.MAX_PITCH_DEG + 0.0001)
	assert_greater(result["max_abs_y"], 0.01, "mixed traversal should still produce visible stride")
	assert_greater(result["max_abs_roll_deg"], 0.5, "mixed traversal should produce bounded sway/roll")
	assert_greater(result["max_abs_pitch_deg"], 0.1, "mixed traversal should produce bounded lean")


func test_stop_decays_smoothly_to_idle_breathing_only() -> void:
	var state := ViewMotionRules.initial_state()
	var last_position := Vector3.ZERO
	var last_rotation := Vector3.ZERO
	for i in range(150):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"distance": MovementRules.RUN_SPEED * FRAME, "velocity_local": Vector2(0.0, MovementRules.RUN_SPEED)})
		)
		state = frame["state"]
		last_position = frame["position"]
		last_rotation = frame["rotation"]
	var stop_phase := float(state["phase"])
	var stride_at_stop := float(state["stride"])
	assert_greater(stride_at_stop, 0.9)
	assert_greater(last_position.length(), 0.002, "player should be visibly striding before stopping")

	var stride_after_quarter_second := 1.0
	var max_tail_x := 0.0
	var max_tail_y := 0.0
	var max_tail_z := 0.0
	var max_tail_roll_deg := 0.0
	var max_tail_pitch_deg := 0.0
	var tail_y_step := 0.0
	var previous_y := 0.0
	for i in range(150):
		var frame := ViewMotionRules.step(state, FRAME, _sample())
		state = frame["state"]
		var position: Vector3 = frame["position"]
		var rotation: Vector3 = frame["rotation"]
		if i == 14:
			stride_after_quarter_second = float(state["stride"])
		if i >= 90:
			max_tail_x = maxf(max_tail_x, absf(position.x))
			max_tail_y = maxf(max_tail_y, absf(position.y))
			max_tail_z = maxf(max_tail_z, absf(position.z))
			max_tail_roll_deg = maxf(max_tail_roll_deg, absf(rad_to_deg(rotation.z)))
			max_tail_pitch_deg = maxf(max_tail_pitch_deg, absf(rad_to_deg(rotation.x)))
			if i > 90:
				tail_y_step = maxf(tail_y_step, absf(position.y - previous_y))
			previous_y = position.y
		if i > 0:
			assert_in_delta(float(state["phase"]), stop_phase, 0.0001)
	assert_less(stride_after_quarter_second, stride_at_stop * 0.3, "stride amount should decay smoothly after stopping")
	assert_less_equal(float(state["stride"]), 0.0001)
	assert_less_equal(max_tail_x, ViewMotionRules.IDLE_LATERAL + 0.0005, "stopped residual lateral motion should only be tiny breathing")
	assert_less_equal(max_tail_y, ViewMotionRules.IDLE_VERTICAL + 0.0005, "stopped residual vertical motion should only be tiny breathing")
	assert_less_equal(max_tail_z, 0.001)
	assert_less(max_tail_roll_deg, 0.01, "stopped view should have no residual roll")
	assert_less(max_tail_pitch_deg, 0.01, "stopped view should have no residual lean")
	assert_greater(max_tail_y, 0.0003, "idle breathing should still be perceptible")
	assert_less(tail_y_step, 0.0005, "stopped residual motion should be slow, not bobbing")


func test_pause_dead_and_briefing_neutralize_motion() -> void:
	var state := ViewMotionRules.initial_state()
	for i in range(120):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"distance": MovementRules.RUN_SPEED * FRAME, "velocity_local": Vector2(2.0, MovementRules.RUN_SPEED)})
		)
		state = frame["state"]
	var frozen_phase := float(state["phase"])
	assert_greater(absf(float(state["stride"])), 0.5)
	for i in range(150):
		# Inactive sample carries non-zero motion inputs to prove suppression ignores them.
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({
				"active": false,
				"grounded": true,
				"distance": MovementRules.RUN_SPEED * FRAME,
				"velocity_local": Vector2(2.0, MovementRules.RUN_SPEED),
				"yaw": float(i) * 0.1,
				"crouch_blend": 1.0,
			})
		)
		state = frame["state"]
		assert_in_delta(float(state["phase"]), frozen_phase, 0.0001, "inactive view must not advance stride")
	var final_scale := float(state["active_amount"])
	var resume := _run_forward(1.0, MovementRules.RUN_SPEED)
	assert_greater(final_scale, 0.0)
	# Fresh state after an inactive stretch must settle to neutral quickly.
	var quiet := ViewMotionRules.initial_state()
	quiet["stride"] = 1.0
	quiet["active_amount"] = 1.0
	quiet["accel_pitch"] = 0.5
	quiet["strafe_roll"] = 0.6
	quiet["crouch_settle"] = 1.0
	quiet["idle"] = 1.0
	var position := Vector3.ZERO
	var rotation := Vector3.ZERO
	for i in range(150):
		var frame := ViewMotionRules.step(quiet, FRAME, _sample({"active": false}))
		quiet = frame["state"]
		position = frame["position"]
		rotation = frame["rotation"]
	assert_less(position.length(), 0.0005, "inactive state should decay to neutral")
	assert_less(absf(rad_to_deg(rotation.x)), 0.01)
	assert_less(absf(rad_to_deg(rotation.z)), 0.01)
	assert_less_equal(float(quiet["active_amount"]), 0.0001)
	assert_greater(resume["max_abs_y"], 0.01, "fresh active movement still produces stride")


func test_ads_strongly_attenuates_view_motion() -> void:
	var hip := _run_scenario(240, 0.0)
	var ads := _run_scenario(240, 1.0)
	assert_greater(hip["max_abs_y"], 0.01)
	assert_greater(hip["max_abs_x"], 0.01)
	assert_greater(hip["max_abs_roll_deg"], 0.5)
	assert_less_equal(ads["max_abs_x"], hip["max_abs_x"] * ViewMotionRules.ADS_MOTION_SCALE + 0.0002)
	assert_less_equal(ads["max_abs_y"], hip["max_abs_y"] * ViewMotionRules.ADS_MOTION_SCALE + 0.0002)
	assert_less_equal(ads["max_abs_roll_deg"], hip["max_abs_roll_deg"] * ViewMotionRules.ADS_MOTION_SCALE + 0.02)
	assert_less_equal(ads["max_abs_pitch_deg"], hip["max_abs_pitch_deg"] * ViewMotionRules.ADS_MOTION_SCALE + 0.02)
	assert_less(ads["max_abs_y"], 0.005, "ADS sight picture should stay nearly still")
	assert_less(ads["max_abs_roll_deg"], 0.25, "ADS roll should be nearly eliminated")
	assert_less(ads["max_abs_pitch_deg"], 0.2, "ADS lean should be nearly eliminated")


func test_acceleration_and_deceleration_lean_spring() -> void:
	var state := ViewMotionRules.initial_state()
	var accel_frames := 15
	var cruise_frames := 60
	var decel_frames := 15
	var rest_frames := 60
	var total := accel_frames + cruise_frames + decel_frames + rest_frames
	var run := MovementRules.RUN_SPEED
	var max_accel_pitch := 0.0
	var min_decel_pitch := 0.0
	var first_accel_pitch := 0.0
	var settled_cruise_pitch := 0.0
	var settled_rest_pitch := 0.0
	var max_abs_roll := 0.0
	for i in range(total):
		var speed := 0.0
		if i < accel_frames:
			speed = run * clampf(float(i + 1) / float(accel_frames), 0.0, 1.0)
		elif i < accel_frames + cruise_frames:
			speed = run
		elif i < accel_frames + cruise_frames + decel_frames:
			speed = run * (1.0 - clampf(float(i - accel_frames - cruise_frames + 1) / float(decel_frames), 0.0, 1.0))
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"distance": 0.0, "velocity_local": Vector2(0.0, speed)})
		)
		state = frame["state"]
		var pitch := rad_to_deg((frame["rotation"] as Vector3).x)
		max_abs_roll = maxf(max_abs_roll, absf(rad_to_deg((frame["rotation"] as Vector3).z)))
		if i < accel_frames:
			max_accel_pitch = maxf(max_accel_pitch, pitch)
			if i == 1:
				first_accel_pitch = pitch
		elif i >= accel_frames + cruise_frames - 5 and i < accel_frames + cruise_frames:
			settled_cruise_pitch = maxf(settled_cruise_pitch, absf(pitch))
		elif i >= accel_frames + cruise_frames and i < accel_frames + cruise_frames + decel_frames:
			min_decel_pitch = minf(min_decel_pitch, pitch)
		elif i >= total - 5:
			settled_rest_pitch = maxf(settled_rest_pitch, absf(pitch))
	assert_greater(max_accel_pitch, 0.05, "accelerating forward should add a subtle lean")
	assert_greater_equal(max_accel_pitch, first_accel_pitch, "lean should build through the spring, not snap")
	assert_less(absf(first_accel_pitch), max_accel_pitch * 0.7, "first acceleration frame should still be soft")
	assert_less_equal(max_accel_pitch, ViewMotionRules.MAX_PITCH_DEG)
	assert_less(min_decel_pitch, -0.05, "braking should settle forward in the opposite direction")
	assert_greater_equal(min_decel_pitch, -ViewMotionRules.MAX_PITCH_DEG)
	assert_less(settled_cruise_pitch, 0.05, "constant speed should settle back to neutral lean")
	assert_less(settled_rest_pitch, 0.05, "rest should settle back to neutral lean")
	assert_less(max_abs_roll, 0.05, "straight forward movement should not roll")


func test_strafe_roll_shift_spring_and_signs() -> void:
	var state := ViewMotionRules.initial_state()
	var first_x := 0.0
	var right_x := 0.0
	var right_roll := 0.0
	var right_pos_y := 0.0
	for i in range(60):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"velocity_local": Vector2(2.0, 0.0), "distance": 0.0})
		)
		state = frame["state"]
		var position: Vector3 = frame["position"]
		var rotation: Vector3 = frame["rotation"]
		if i == 0:
			first_x = position.x
		right_x = position.x
		right_roll = rad_to_deg(rotation.z)
		right_pos_y = position.y
	assert_greater(right_x, 0.004, "strafing right should shift the view slightly right")
	assert_less_equal(absf(right_x), ViewMotionRules.MAX_LATERAL_OFFSET)
	assert_greater(right_roll, 0.25, "strafing right should add a small roll")
	assert_less_equal(absf(right_roll), ViewMotionRules.MAX_ROLL_DEG)
	assert_less(absf(first_x), absf(right_x) * 0.5, "strafe spring should ramp in, not snap")

	for i in range(60):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"velocity_local": Vector2(-2.0, 0.0), "distance": 0.0})
		)
		state = frame["state"]
		var position: Vector3 = frame["position"]
		var rotation: Vector3 = frame["rotation"]
		assert_less_equal(absf(position.x), ViewMotionRules.MAX_LATERAL_OFFSET)
		assert_less_equal(absf(rad_to_deg(rotation.z)), ViewMotionRules.MAX_ROLL_DEG)
		if i == 59:
			assert_less(position.x, -0.004, "strafing left should shift the view left")
			assert_less(rad_to_deg(rotation.z), -0.25, "strafing left should roll the opposite way")
	assert_less(right_pos_y, 0.0001, "pure strafing without stride should not add vertical bob")

	for i in range(60):
		var frame := ViewMotionRules.step(state, FRAME, _sample())
		state = frame["state"]
		if i == 59:
			var position: Vector3 = frame["position"]
			var rotation: Vector3 = frame["rotation"]
			assert_less(absf(position.x), 0.0005, "strafe shift should settle back to neutral")
			assert_less(absf(rad_to_deg(rotation.z)), 0.01, "strafe roll should settle back to neutral")


func test_turn_look_inertia_roll_does_not_delay_aim() -> void:
	var state := ViewMotionRules.initial_state()
	var max_roll := 0.0
	var max_pitch := 0.0
	for i in range(30):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"yaw": 3.0 * float(i) * FRAME})
		)
		state = frame["state"]
		var rotation: Vector3 = frame["rotation"]
		assert_in_delta(rotation.y, 0.0, 0.0001, "look inertia must not alter yaw/aim")
		max_roll = maxf(max_roll, absf(rad_to_deg(rotation.z)))
		max_pitch = maxf(max_pitch, absf(rad_to_deg(rotation.x)))
	assert_greater(max_roll, 0.08, "turning should add a very slight roll")
	assert_less_equal(max_roll, ViewMotionRules.TURN_ROLL_DEG + 0.001)
	assert_less(max_pitch, 0.02, "turning should not pitch the camera")

	var hold_yaw := 3.0 * 29.0 * FRAME
	var decayed_roll := 0.0
	for i in range(60):
		var frame := ViewMotionRules.step(state, FRAME, _sample({"yaw": hold_yaw}))
		state = frame["state"]
		if i == 59:
			decayed_roll = absf(rad_to_deg((frame["rotation"] as Vector3).z))
	assert_less(decayed_roll, 0.005, "turn roll should settle when yaw stops changing")

	var left_state := ViewMotionRules.initial_state()
	var left_roll := 0.0
	for i in range(30):
		var frame := ViewMotionRules.step(
			left_state,
			FRAME,
			_sample({"yaw": -3.0 * float(i) * FRAME})
		)
		left_state = frame["state"]
		left_roll = rad_to_deg((frame["rotation"] as Vector3).z)
	assert_less(left_roll, -0.08, "turning the other way should roll the opposite way")
	assert_less_equal(absf(left_roll), ViewMotionRules.TURN_ROLL_DEG + 0.001)


func test_crouch_transition_weight_and_recovery() -> void:
	var state := ViewMotionRules.initial_state()
	for i in range(12):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"crouch_blend": float(i + 1) / 12.0})
		)
		state = frame["state"]
	var first_crouch_y := 0.0
	for i in range(90):
		var frame := ViewMotionRules.step(state, FRAME, _sample({"crouch_blend": 1.0}))
		state = frame["state"]
		if i == 0:
			first_crouch_y = (frame["position"] as Vector3).y
	var crouched_pos: Vector3 = Vector3.ZERO
	var crouched_rot: Vector3 = Vector3.ZERO
	for i in range(60):
		var frame := ViewMotionRules.step(state, FRAME, _sample({"crouch_blend": 1.0}))
		state = frame["state"]
		crouched_pos = frame["position"]
		crouched_rot = frame["rotation"]
	assert_less(crouched_pos.y, -0.007, "settled crouch should add subtle compression below eye height")
	assert_greater_equal(crouched_pos.y, -ViewMotionRules.MAX_VERTICAL_OFFSET)
	assert_less(rad_to_deg(crouched_rot.x), -0.1, "crouch should lean slightly forward/down")
	assert_greater_equal(rad_to_deg(crouched_rot.x), -ViewMotionRules.MAX_PITCH_DEG)
	assert_greater(first_crouch_y, crouched_pos.y, "crouch weight should settle through the spring")
	assert_less(absf(rad_to_deg(crouched_rot.z)), 0.05, "stationary crouch should not roll")

	for i in range(12):
		var frame := ViewMotionRules.step(state, FRAME, _sample({"crouch_blend": 1.0 - float(i + 1) / 12.0}))
		state = frame["state"]
	var recovered_pos: Vector3 = Vector3.ZERO
	var recovered_rot: Vector3 = Vector3.ZERO
	for i in range(90):
		var frame := ViewMotionRules.step(state, FRAME, _sample({"crouch_blend": 0.0}))
		state = frame["state"]
		recovered_pos = frame["position"]
		recovered_rot = frame["rotation"]
	assert_less(absf(recovered_pos.y), 0.0025, "standing back up should settle around idle breathing height")
	assert_less(absf(rad_to_deg(recovered_rot.x)), 0.03, "standing back up should relax crouch lean")


func test_airborne_decay_and_landing_resume() -> void:
	var state := ViewMotionRules.initial_state()
	var run := MovementRules.RUN_SPEED
	for i in range(120):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"distance": run * FRAME, "velocity_local": Vector2(0.0, run)})
		)
		state = frame["state"]
	var run_phase := float(state["phase"])
	assert_greater(float(state["stride"]), 0.9)
	var max_air_late_y := 0.0
	var max_air_late_roll := 0.0
	for i in range(45):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({
				"grounded": false,
				"distance": run * FRAME,
				"velocity_local": Vector2(0.0, run),
			})
		)
		state = frame["state"]
		if i >= 36:
			max_air_late_y = maxf(max_air_late_y, absf((frame["position"] as Vector3).y))
			max_air_late_roll = maxf(max_air_late_roll, absf(rad_to_deg((frame["rotation"] as Vector3).z)))
		assert_in_delta(float(state["phase"]), run_phase, 0.0001, "airborne stride phase must freeze")
	assert_less(float(state["stride"]), 0.08, "airborne stride amount should fade out")
	assert_less(max_air_late_y, 0.004, "airborne residual bob should fade quickly")
	assert_less(max_air_late_roll, 0.08, "airborne roll should fade quickly")

	var landing_max_y := 0.0
	var landing_phase_changed := false
	for i in range(60):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({"distance": run * FRAME, "velocity_local": Vector2(0.0, run)})
		)
		state = frame["state"]
		landing_max_y = maxf(landing_max_y, absf((frame["position"] as Vector3).y))
		if i > 5 and not is_equal_approx(float(state["phase"]), run_phase):
			landing_phase_changed = true
	assert_true(landing_phase_changed, "landing should resume distance-driven stride phase")
	assert_greater(landing_max_y, 0.005, "landing should restore visible stride motion")
	assert_greater(float(state["stride"]), 0.6)


func test_idle_breathing_is_small_and_slow() -> void:
	var state := ViewMotionRules.initial_state()
	var max_x := 0.0
	var max_y := 0.0
	var max_z := 0.0
	var max_rotation := 0.0
	var sign_changes := 0
	var previous_y := 0.0
	var have_previous := false
	for i in range(240):
		var frame := ViewMotionRules.step(state, FRAME, _sample())
		state = frame["state"]
		var position: Vector3 = frame["position"]
		var rotation: Vector3 = frame["rotation"]
		max_x = maxf(max_x, absf(position.x))
		max_y = maxf(max_y, absf(position.y))
		max_z = maxf(max_z, absf(position.z))
		max_rotation = maxf(max_rotation, absf(rotation.x))
		max_rotation = maxf(max_rotation, absf(rotation.y))
		max_rotation = maxf(max_rotation, absf(rotation.z))
		if i > 60:
			if have_previous and previous_y * position.y < -0.0000001:
				sign_changes += 1
			previous_y = position.y
			have_previous = true
	assert_greater(max_y, 0.0005, "idle breathing should be perceptible")
	assert_less_equal(max_x, ViewMotionRules.IDLE_LATERAL + 0.0001)
	assert_less_equal(max_y, ViewMotionRules.IDLE_VERTICAL + 0.0001)
	assert_less(max_z, 0.00001)
	assert_less(max_rotation, deg_to_rad(0.001))
	assert_less(max_y, ViewMotionRules.STRIDE_VERTICAL * 0.15, "idle sway must stay much smaller than stride")
	assert_less_equal(sign_changes, 4, "idle breathing should be slow, not a fast wobble")


func test_embodied_motion_is_deterministic_repeated_input() -> void:
	var state_a := ViewMotionRules.initial_state()
	var state_b := ViewMotionRules.initial_state()
	var pos_a := Vector3.ZERO
	var pos_b := Vector3.ZERO
	var rot_a := Vector3.ZERO
	var rot_b := Vector3.ZERO
	for i in range(240):
		var frame_a := ViewMotionRules.step(state_a, FRAME, _mixed_sample(i))
		var frame_b := ViewMotionRules.step(state_b, FRAME, _mixed_sample(i))
		state_a = frame_a["state"]
		state_b = frame_b["state"]
		pos_a = frame_a["position"]
		pos_b = frame_b["position"]
		rot_a = frame_a["rotation"]
		rot_b = frame_b["rotation"]
		assert_less(pos_a.distance_to(pos_b), 0.0000001)
		assert_less(rot_a.distance_to(rot_b), 0.0000001)
	assert_in_delta(float(state_a["phase"]), float(state_b["phase"]), 0.0000001)
	assert_in_delta(float(state_a["stride"]), float(state_b["stride"]), 0.0000001)
	assert_in_delta(float(state_a["accel_pitch"]), float(state_b["accel_pitch"]), 0.0000001)
	assert_in_delta(float(state_a["strafe_roll"]), float(state_b["strafe_roll"]), 0.0000001)
	assert_in_delta(float(state_a["turn_roll"]), float(state_b["turn_roll"]), 0.0000001)


func test_mission_camera_applies_and_neutralizes_view_motion() -> void:
	var mission := MissionScript.new()
	var camera := Camera3D.new()
	var pivot := Node3D.new()
	var player := CharacterBody3D.new()
	player.velocity = Vector3(0.0, 0.0, -MovementRules.RUN_SPEED)
	camera.fov = 68.0
	pivot.rotation.x = 0.2
	mission._camera = camera
	mission._camera_pivot = pivot
	mission._player = player

	var state := ViewMotionRules.initial_state()
	var moving_frame: Dictionary = {}
	for i in range(240):
		var frame := ViewMotionRules.step(
			state,
			FRAME,
			_sample({
				"distance": MovementRules.RUN_SPEED * FRAME,
				"velocity_local": Vector2(0.0, MovementRules.RUN_SPEED),
			})
		)
		state = frame["state"]
		if absf((frame["position"] as Vector3).y) > 0.012:
			moving_frame = frame
			break
	assert_false(moving_frame.is_empty(), "deterministic run should reach a clear stride offset")
	mission._view_motion = moving_frame["state"]
	mission._update_camera_motion(FRAME)
	assert_greater(camera.position.length(), 0.005, "mission camera should receive view motion")
	assert_less_equal(absf(camera.position.x), ViewMotionRules.MAX_LATERAL_OFFSET + 0.0001)
	assert_less_equal(absf(camera.position.y), ViewMotionRules.MAX_VERTICAL_OFFSET + 0.0001)
	assert_less_equal(absf(camera.position.z), ViewMotionRules.MAX_FORE_AFT_OFFSET + 0.0001)
	assert_less_equal(absf(rad_to_deg(camera.rotation.x)), ViewMotionRules.MAX_PITCH_DEG + 0.0001)
	assert_less_equal(absf(rad_to_deg(camera.rotation.z)), ViewMotionRules.MAX_ROLL_DEG + 0.0001)
	assert_in_delta(camera.rotation.y, 0.0, 0.0001)
	assert_greater(mission._bob_amount, 0.1, "weapon bob hook should follow stride amplitude")
	assert_in_delta(
		mission._bob_time,
		float(mission._view_motion["phase"]) * 2.0,
		0.0001,
		"weapon bob phase should follow stride phase"
	)
	assert_in_delta(camera.fov, 68.0, 0.0001, "view motion must not change FOV/ADS")
	assert_in_delta(pivot.rotation.x, 0.2, 0.0001, "view motion must not overwrite look pitch")

	mission._pause_active = true
	for i in range(120):
		mission._update_camera_motion(FRAME)
	assert_less(camera.position.length(), 0.0005, "paused camera should neutralize view motion")
	assert_less(absf(rad_to_deg(camera.rotation.x)), 0.01)
	assert_less(absf(rad_to_deg(camera.rotation.z)), 0.01)
	assert_less(mission._bob_amount, 0.0005, "paused weapon bob hook should decay to neutral")

	mission._pause_active = false
	mission._player_state_by_peer[1] = "downed"
	mission._view_motion = moving_frame["state"]
	for i in range(120):
		mission._update_camera_motion(FRAME)
	assert_less(camera.position.length(), 0.0005, "downed/dead camera should neutralize view motion")
	assert_less(absf(rad_to_deg(camera.rotation.z)), 0.01)
	assert_less(mission._bob_amount, 0.0005)
	assert_in_delta(camera.fov, 68.0, 0.0001)
	assert_in_delta(pivot.rotation.x, 0.2, 0.0001)
	camera.free()
	pivot.free()
	player.free()
	mission.free()
