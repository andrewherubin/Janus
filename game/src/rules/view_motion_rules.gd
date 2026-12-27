class_name ViewMotionRules
extends RefCounted

## Pure deterministic embodied first-person view motion: distance-driven stride,
## idle breathing, and damped acceleration/strafe/turn/crouch responses.

const STRIDE_WALK_DISTANCE := 2.55
const STRIDE_SPRINT_DISTANCE := 3.25
const STRIDE_CROUCH_SCALE := 0.78
const STRIDE_MIN_SPEED := 0.25
const STRIDE_MIN_DISTANCE := 0.0001
const STRIDE_BLEND_RATE := 8.0
const STRIDE_DECAY_RATE := 7.0
const STRIDE_VERTICAL := 0.022
const STRIDE_LATERAL := 0.012
const STRIDE_FORE_AFT := 0.004
const STRIDE_ROLL_DEG := 0.45
const CROUCH_MOTION_SCALE := 0.72

const IDLE_RATE := 1.35
const IDLE_VERTICAL := 0.0018
const IDLE_LATERAL := 0.0009
const IDLE_SETTLE_RATE := 4.0
const ACTIVE_BLEND_RATE := 8.0
const ADS_MOTION_SCALE := 0.12

const LEAN_SPRING_STIFFNESS := 70.0
const LEAN_SPRING_DAMPING := 16.0
const ACCEL_PITCH_DEG := 0.75
const ACCEL_FULL := 20.0
const ACCEL_LIMIT := 40.0
const STRAFE_ROLL_DEG := 0.85
const STRAFE_SHIFT := 0.014
const STRAFE_SPRING_STIFFNESS := 80.0
const STRAFE_SPRING_DAMPING := 17.0
const TURN_REFERENCE_RATE := 6.0
const TURN_MAX_RATE := 10.0
const TURN_ROLL_DEG := 0.35
const TURN_BLEND_RATE := 8.0
const CROUCH_COMPRESSION := 0.010
const CROUCH_PITCH_DEG := 0.25
const CROUCH_SPRING_STIFFNESS := 85.0
const CROUCH_SPRING_DAMPING := 18.0

const MAX_VERTICAL_OFFSET := 0.035
const MAX_LATERAL_OFFSET := 0.03
const MAX_FORE_AFT_OFFSET := 0.015
const MAX_ROLL_DEG := 1.35
const MAX_PITCH_DEG := 0.9
const SPRING_MAX_DELTA := 0.02


static func initial_state() -> Dictionary:
	return {
		"phase": 0.0,
		"stride": 0.0,
		"idle_time": 0.0,
		"idle": 0.0,
		"active_amount": 0.0,
		"accel_pitch": 0.0,
		"accel_pitch_vel": 0.0,
		"strafe_roll": 0.0,
		"strafe_roll_vel": 0.0,
		"strafe_shift": 0.0,
		"strafe_shift_vel": 0.0,
		"turn_roll": 0.0,
		"crouch_settle": 0.0,
		"crouch_settle_vel": 0.0,
		"prev_local": Vector2.ZERO,
		"prev_yaw": 0.0,
		"prev_grounded": false,
		"has_prev": false,
		"active": false,
	}


static func damp(current: float, target: float, rate: float, delta: float) -> float:
	var step := maxf(0.0, delta)
	if step <= 0.0:
		return current
	return lerpf(current, target, 1.0 - exp(-maxf(0.0, rate) * step))


static func step_spring(
	value: float,
	velocity: float,
	target: float,
	stiffness: float,
	damping: float,
	delta: float
) -> Vector2:
	var remaining := maxf(0.0, delta)
	if remaining <= 0.0:
		return Vector2(value, velocity)
	var resolved := value
	var resolved_velocity := velocity
	var guard := 0
	while remaining > 0.000001 and guard < 256:
		var dt := minf(remaining, SPRING_MAX_DELTA)
		var accel := (target - resolved) * stiffness - resolved_velocity * damping
		resolved_velocity += accel * dt
		resolved += resolved_velocity * dt
		remaining -= dt
		guard += 1
	return Vector2(resolved, resolved_velocity)


static func stride_cycle_distance(speed: float, crouch_blend: float) -> float:
	var sprint_span := maxf(0.001, MovementRules.SPRINT_SPEED - MovementRules.RUN_SPEED)
	var sprint_t := clampf((speed - MovementRules.RUN_SPEED) / sprint_span, 0.0, 1.0)
	var base := lerpf(STRIDE_WALK_DISTANCE, STRIDE_SPRINT_DISTANCE, sprint_t)
	return base * lerpf(1.0, STRIDE_CROUCH_SCALE, clampf(crouch_blend, 0.0, 1.0))


static func advance_stride_phase(
	phase: float,
	distance: float,
	speed: float,
	crouch_blend: float
) -> float:
	var wrapped := wrapf(phase, 0.0, TAU)
	var moved := maxf(0.0, distance)
	if moved <= STRIDE_MIN_DISTANCE or speed <= 0.0:
		return wrapped
	var cycle := maxf(0.1, stride_cycle_distance(speed, crouch_blend))
	return wrapf(wrapped + TAU * moved / cycle, 0.0, TAU)


static func step(state: Dictionary, delta: float, sample: Dictionary) -> Dictionary:
	var dt := maxf(0.0, delta)
	var active := bool(sample.get("active", false))
	var grounded := bool(sample.get("grounded", false))
	var velocity_local: Vector2 = sample.get("velocity_local", Vector2.ZERO)
	var speed := velocity_local.length()
	var crouch_blend := clampf(float(sample.get("crouch_blend", 0.0)), 0.0, 1.0)
	var aim_blend := clampf(float(sample.get("aim_blend", 0.0)), 0.0, 1.0)
	var yaw := float(sample.get("yaw", 0.0))
	var distance := maxf(0.0, float(sample.get("distance", 0.0)))
	if not active or not grounded:
		distance = 0.0

	var prev_local: Vector2 = state.get("prev_local", Vector2.ZERO)
	var prev_yaw := float(state.get("prev_yaw", 0.0))
	var has_prev := bool(state.get("has_prev", false))
	var prev_grounded := bool(state.get("prev_grounded", false))

	var phase := wrapf(float(state.get("phase", 0.0)), 0.0, TAU)
	var stride := clampf(float(state.get("stride", 0.0)), 0.0, 1.0)
	var moving := active and grounded and speed > STRIDE_MIN_SPEED and distance > STRIDE_MIN_DISTANCE
	if moving:
		phase = advance_stride_phase(phase, distance, speed, crouch_blend)
	stride = damp(stride, 1.0 if moving else 0.0, STRIDE_BLEND_RATE if moving else STRIDE_DECAY_RATE, dt)

	var active_amount := clampf(float(state.get("active_amount", 0.0)), 0.0, 1.0)
	active_amount = damp(active_amount, 1.0 if active else 0.0, ACTIVE_BLEND_RATE, dt)

	var idle := clampf(float(state.get("idle", 0.0)), 0.0, 1.0)
	var idle_time := float(state.get("idle_time", 0.0))
	if active:
		idle_time = fmod(idle_time + dt, 3600.0)
	var idle_active := active and grounded and speed <= STRIDE_MIN_SPEED and distance <= STRIDE_MIN_DISTANCE
	idle = damp(idle, 1.0 if idle_active else 0.0, IDLE_SETTLE_RATE, dt)

	var forward_accel := 0.0
	var yaw_rate := 0.0
	if active and grounded and has_prev and prev_grounded and dt > 0.0:
		forward_accel = clampf((velocity_local.y - prev_local.y) / maxf(dt, 0.001), -ACCEL_LIMIT, ACCEL_LIMIT)
		yaw_rate = clampf(wrapf(yaw - prev_yaw, -PI, PI) / maxf(dt, 0.001), -TURN_MAX_RATE, TURN_MAX_RATE)
	var accel_target := 0.0
	if active and grounded:
		accel_target = clampf(forward_accel / ACCEL_FULL, -1.0, 1.0) * ACCEL_PITCH_DEG
	var accel_spring := step_spring(
		float(state.get("accel_pitch", 0.0)),
		float(state.get("accel_pitch_vel", 0.0)),
		accel_target,
		LEAN_SPRING_STIFFNESS,
		LEAN_SPRING_DAMPING,
		dt
	)

	var strafe_target := 0.0
	if active and grounded:
		strafe_target = clampf(velocity_local.x / maxf(0.001, MovementRules.RUN_SPEED), -1.0, 1.0)
	var strafe_roll_spring := step_spring(
		float(state.get("strafe_roll", 0.0)),
		float(state.get("strafe_roll_vel", 0.0)),
		strafe_target * STRAFE_ROLL_DEG,
		STRAFE_SPRING_STIFFNESS,
		STRAFE_SPRING_DAMPING,
		dt
	)
	var strafe_shift_spring := step_spring(
		float(state.get("strafe_shift", 0.0)),
		float(state.get("strafe_shift_vel", 0.0)),
		strafe_target * STRAFE_SHIFT,
		STRAFE_SPRING_STIFFNESS,
		STRAFE_SPRING_DAMPING,
		dt
	)

	var turn_target := 0.0
	if active and grounded:
		turn_target = clampf(yaw_rate / TURN_REFERENCE_RATE, -1.0, 1.0) * TURN_ROLL_DEG
	var turn_roll := damp(float(state.get("turn_roll", 0.0)), turn_target, TURN_BLEND_RATE, dt)

	var crouch_target := crouch_blend if active else 0.0
	var crouch_spring := step_spring(
		float(state.get("crouch_settle", 0.0)),
		float(state.get("crouch_settle_vel", 0.0)),
		crouch_target,
		CROUCH_SPRING_STIFFNESS,
		CROUCH_SPRING_DAMPING,
		dt
	)

	var sprint_ratio := MovementRules.SPRINT_SPEED / maxf(0.001, MovementRules.RUN_SPEED)
	var speed_ratio := clampf(speed / maxf(0.001, MovementRules.RUN_SPEED), 0.0, sprint_ratio)
	var crouch_motion_scale := lerpf(1.0, CROUCH_MOTION_SCALE, crouch_blend)
	var stride_amplitude := stride * speed_ratio * crouch_motion_scale
	var stride_x := sin(phase) * STRIDE_LATERAL * stride_amplitude
	var stride_y := sin(phase * 2.0) * STRIDE_VERTICAL * stride_amplitude
	var stride_z := cos(phase * 2.0) * STRIDE_FORE_AFT * stride_amplitude
	var stride_roll := sin(phase) * STRIDE_ROLL_DEG * stride_amplitude

	var idle_x := sin(idle_time * IDLE_RATE * 0.5 + 0.7) * IDLE_LATERAL * idle
	var idle_y := sin(idle_time * IDLE_RATE) * IDLE_VERTICAL * idle

	var x_off := stride_x + float(strafe_shift_spring.x) + idle_x
	var y_off := stride_y + idle_y - CROUCH_COMPRESSION * float(crouch_spring.x)
	var z_off := stride_z
	var pitch_deg := float(accel_spring.x) - CROUCH_PITCH_DEG * float(crouch_spring.x)
	var roll_deg := stride_roll + float(strafe_roll_spring.x) + turn_roll

	var output_scale := lerpf(1.0, ADS_MOTION_SCALE, aim_blend) * active_amount
	x_off = clampf(x_off * output_scale, -MAX_LATERAL_OFFSET, MAX_LATERAL_OFFSET)
	y_off = clampf(y_off * output_scale, -MAX_VERTICAL_OFFSET, MAX_VERTICAL_OFFSET)
	z_off = clampf(z_off * output_scale, -MAX_FORE_AFT_OFFSET, MAX_FORE_AFT_OFFSET)
	pitch_deg = clampf(pitch_deg * output_scale, -MAX_PITCH_DEG, MAX_PITCH_DEG)
	roll_deg = clampf(roll_deg * output_scale, -MAX_ROLL_DEG, MAX_ROLL_DEG)

	var next_state := {
		"phase": phase,
		"stride": stride,
		"idle_time": idle_time,
		"idle": idle,
		"active_amount": active_amount,
		"accel_pitch": accel_spring.x,
		"accel_pitch_vel": accel_spring.y,
		"strafe_roll": strafe_roll_spring.x,
		"strafe_roll_vel": strafe_roll_spring.y,
		"strafe_shift": strafe_shift_spring.x,
		"strafe_shift_vel": strafe_shift_spring.y,
		"turn_roll": turn_roll,
		"crouch_settle": crouch_spring.x,
		"crouch_settle_vel": crouch_spring.y,
		"prev_local": velocity_local,
		"prev_yaw": yaw,
		"prev_grounded": grounded,
		"has_prev": true,
		"active": active,
	}
	return {
		"state": next_state,
		"position": Vector3(x_off, y_off, z_off),
		"rotation": Vector3(deg_to_rad(pitch_deg), 0.0, deg_to_rad(roll_deg)),
		"pitch_deg": pitch_deg,
		"roll_deg": roll_deg,
		"stride_amplitude": stride_amplitude,
		"stride_amount": stride,
		"active_amount": active_amount,
		"phase": phase,
	}
