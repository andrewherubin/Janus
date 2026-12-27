class_name MovementRules
extends RefCounted

## Pure deterministic player movement, crouch/stance, and camera-bob rules.

const RUN_SPEED := 4.6
const SPRINT_SPEED := 6.3
const CROUCH_SPEED_FACTOR := 0.56
const STRAFE_SPEED_FACTOR := 0.90
const BACKPEDAL_SPEED_FACTOR := 0.78

const GROUND_ACCELERATION := 24.0
const GROUND_DECELERATION := 30.0
const AIR_ACCELERATION := 5.5
const AIR_DRAG := 1.2
const GRAVITY := 22.0
const GROUND_STICK_VELOCITY := -0.2
const FLOOR_SNAP_LENGTH := 0.35
const MAX_FLOOR_ANGLE_DEG := 46.0
const JUMP_VELOCITY := 5.5
const JUMP_BUFFER_TIME := 0.10
const JUMP_COYOTE_TIME := 0.10
const AIR_FLOOR_SNAP_LENGTH := 0.0

const PLAYER_RADIUS := 0.4
const STAND_CAPSULE_HEIGHT := 1.6
const CROUCH_CAPSULE_HEIGHT := 1.05
const BODY_CENTER_HEIGHT := 0.8
const STAND_EYE_HEIGHT := 1.4
const CROUCH_EYE_HEIGHT := 0.9
const CROUCH_TRANSITION_TIME := 0.16
const STAND_TRANSITION_TIME := 0.14
const STAND_PROBE_RADIUS_SHRINK := 0.03
const STAND_PROBE_BOTTOM_CLEARANCE := 0.12
const STAND_PROBE_MARGIN := 0.02

const BOB_IDLE_RATE := 1.4
const BOB_MIN_RATE := 5.5
const BOB_SPEED_RATE := 0.9
const BOB_MAX_RATE := 11.5
const BOB_VERTICAL_AMPLITUDE := 0.014
const BOB_LATERAL_AMPLITUDE := 0.006
const BOB_SPRINT_SCALE := 1.35
const BOB_CROUCH_SCALE := 0.7
const BOB_ADS_SCALE := 0.28
const LANDING_DIP_MIN := -0.05
const LANDING_DIP_SCALE := 0.0035
const LANDING_DIP_THRESHOLD := 1.5
const LANDING_RECOVERY_RATE := 0.24


static func speed_for(sprinting: bool, crouch_blend: float) -> float:
	var base := SPRINT_SPEED if sprinting else RUN_SPEED
	return base * lerpf(1.0, CROUCH_SPEED_FACTOR, clampf(crouch_blend, 0.0, 1.0))


static func wants_sprint(local_input: Vector2, sprint_held: bool, crouch_active: bool, aiming: bool) -> bool:
	if not sprint_held or crouch_active or aiming:
		return false
	if local_input.y <= 0.25:
		return false
	if absf(local_input.x) > 0.75:
		return false
	return local_input.length() > 0.1


static func scaled_local_input(local_input: Vector2) -> Vector2:
	var clamped := local_input
	if clamped.length() > 1.0:
		clamped = clamped.normalized()
	if clamped.length() <= 0.0001:
		return Vector2.ZERO
	var forward_scale := 1.0 if clamped.y >= 0.0 else BACKPEDAL_SPEED_FACTOR
	return Vector2(clamped.x * STRAFE_SPEED_FACTOR, clamped.y * forward_scale)


static func desired_ground_velocity(local_input: Vector2, basis: Basis, speed: float) -> Vector3:
	var scaled := scaled_local_input(local_input)
	if scaled.length_squared() <= 0.0000001:
		return Vector3.ZERO
	var world := basis.x * scaled.x - basis.z * scaled.y
	world.y = 0.0
	return world * speed


static func accelerate_velocity(current: Vector3, target: Vector3, delta: float, on_floor: bool) -> Vector3:
	var current_h := Vector3(current.x, 0.0, current.z)
	var target_h := Vector3(target.x, 0.0, target.z)
	var next_h := current_h
	if on_floor:
		if target_h.length_squared() > 0.000001:
			var rate := GROUND_ACCELERATION
			if current_h.dot(target_h) < 0.0:
				rate = GROUND_DECELERATION
			next_h = current_h.move_toward(target_h, rate * delta)
		else:
			next_h = current_h.move_toward(Vector3.ZERO, GROUND_DECELERATION * delta)
	else:
		if target_h.length_squared() > 0.000001:
			next_h = current_h.move_toward(target_h, AIR_ACCELERATION * delta)
		else:
			next_h = current_h.move_toward(Vector3.ZERO, AIR_DRAG * delta)
	return Vector3(next_h.x, current.y, next_h.z)


static func apply_gravity(vertical_velocity: float, delta: float, on_floor: bool) -> float:
	if on_floor:
		return GROUND_STICK_VELOCITY
	return vertical_velocity - GRAVITY * delta


static func jump_apex_height() -> float:
	return JUMP_VELOCITY * JUMP_VELOCITY / (2.0 * GRAVITY)


static func jump_air_time() -> float:
	return 2.0 * JUMP_VELOCITY / GRAVITY


static func jump_pressed_edge(pressed: bool, was_held: bool) -> bool:
	return pressed and not was_held


static func update_jump_timers(
	action_buffer: float,
	coyote_timer: float,
	on_floor: bool,
	jump_pressed: bool,
	delta: float
) -> Vector2:
	var step := maxf(0.0, delta)
	var next_buffer := JUMP_BUFFER_TIME if jump_pressed else maxf(0.0, action_buffer - step)
	var next_coyote := JUMP_COYOTE_TIME if on_floor else maxf(0.0, coyote_timer - step)
	return Vector2(next_buffer, next_coyote)


static func can_launch_jump(
	action_buffer: float,
	coyote_timer: float,
	on_floor: bool,
	crouched: bool,
	can_stand: bool,
	controls_enabled: bool,
	alive: bool
) -> bool:
	if not controls_enabled or not alive:
		return false
	if action_buffer <= 0.0:
		return false
	if crouched and not can_stand:
		return false
	return on_floor or coyote_timer > 0.0


static func launch_velocity(current: Vector3) -> Vector3:
	return Vector3(current.x, JUMP_VELOCITY, current.z)


static func floor_snap_length(on_floor: bool, jump_launched: bool = false) -> float:
	if on_floor and not jump_launched:
		return FLOOR_SNAP_LENGTH
	return AIR_FLOOR_SNAP_LENGTH


static func blend_crouch(current: float, target: float, delta: float) -> float:
	var clamped := clampf(current, 0.0, 1.0)
	if target > clamped:
		return minf(1.0, clamped + maxf(0.0, delta) / CROUCH_TRANSITION_TIME)
	if target < clamped:
		return maxf(0.0, clamped - maxf(0.0, delta) / STAND_TRANSITION_TIME)
	return clamped


static func smooth_blend(blend: float) -> float:
	var t := clampf(blend, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func capsule_height(blend: float) -> float:
	return lerpf(STAND_CAPSULE_HEIGHT, CROUCH_CAPSULE_HEIGHT, smooth_blend(blend))


static func capsule_center_offset(blend: float) -> float:
	return (capsule_height(blend) - STAND_CAPSULE_HEIGHT) * 0.5


static func eye_height(blend: float) -> float:
	return lerpf(STAND_EYE_HEIGHT, CROUCH_EYE_HEIGHT, smooth_blend(blend))


static func camera_pivot_y(blend: float) -> float:
	return eye_height(blend) - BODY_CENTER_HEIGHT


static func head_bob_rate(speed: float) -> float:
	if speed <= 0.2:
		return BOB_IDLE_RATE
	return clampf(BOB_MIN_RATE + speed * BOB_SPEED_RATE, BOB_MIN_RATE, BOB_MAX_RATE)


static func camera_bob_offset(
	phase: float,
	amount: float,
	speed_ratio: float,
	crouch_blend: float,
	aim_scale: float,
	sprinting: bool
) -> Vector3:
	var strength := clampf(amount, 0.0, 1.0) * clampf(speed_ratio, 0.0, 1.0)
	if strength <= 0.0:
		return Vector3.ZERO
	var scale := 1.0
	if sprinting:
		scale *= BOB_SPRINT_SCALE
	scale *= lerpf(1.0, BOB_CROUCH_SCALE, clampf(crouch_blend, 0.0, 1.0))
	scale *= lerpf(1.0, BOB_ADS_SCALE, clampf(aim_scale, 0.0, 1.0))
	var vertical := sin(phase) * BOB_VERTICAL_AMPLITUDE * strength * scale
	var lateral := sin(phase * 0.5) * BOB_LATERAL_AMPLITUDE * strength * scale
	return Vector3(lateral, vertical, 0.0)


static func landing_dip_impulse(impact_speed: float) -> float:
	if impact_speed <= LANDING_DIP_THRESHOLD:
		return 0.0
	return clampf(-impact_speed * LANDING_DIP_SCALE, LANDING_DIP_MIN, 0.0)


static func recover_landing_dip(current: float, delta: float) -> float:
	return move_toward(current, 0.0, LANDING_RECOVERY_RATE * maxf(0.0, delta))
