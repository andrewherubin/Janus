class_name WW1MovementRules
extends RefCounted

## Pure deterministic WW1 heavy-simulation movement, stamina and traversal rules.
## Mirrors Python game/src/core/ww1_movement.py exactly (Gate 0 capsule, floor
## snap, floor angle, sprint/stamina/ADS rules and snapshot semantics).

const WALK_SPEED_MPS: float = 2.4
const CROUCH_SPEED_MPS: float = 1.4
const SPRINT_SPEED_MPS: float = 4.2
const ADS_SPEED_MULTIPLIER: float = 0.62
const WEAPON_HANDLING_MULTIPLIER: float = 1.25
const CAPSULE_RADIUS_M: float = 0.3
const CAPSULE_DIAMETER_M: float = 0.6
const FLOOR_SNAP_M: float = 0.35
const MAX_FLOOR_ANGLE_DEG: float = 46.0

const MAX_STAMINA: float = 180.0
const SPRINT_DRAIN_PER_S: float = 9.0
const SPRINT_RECOVERY_PER_S: float = 18.0
const SPRINT_EXHAUST_COOLDOWN_S: float = 1.0
const SPRINT_MIN_START_STAMINA: float = 5.0
const AIM_RECOVERY_MULTIPLIER: float = 0.75
const CROUCH_RECOVERY_MULTIPLIER: float = 0.9
const STEP_HEIGHT_M: float = 0.55
const JUMP_ENABLED: bool = true
const JUMP_VELOCITY_MPS: float = 5.7
const JUMP_GRAVITY_MPS2: float = 16.5
const JUMP_COYOTE_S: float = 0.10
const JUMP_BUFFER_S: float = 0.10
const FALL_SAFE_HEIGHT_M: float = 1.8
const FALL_DAMAGE_PER_M: float = 14.0
const FALL_DAMAGE_MAX: float = 60.0
const FALL_DAMAGE_MIN_HEALTH: float = 1.0

const STANCES: Array[String] = ["stand", "crouch"]
const TRAVERSAL_KINDS: Array[String] = ["vault", "ladder", "climb", "mantle"]
const EPS: float = 1e-9


static func traversal_rule(kind: String) -> Variant:
	return MovementState._traversal_rule(kind)


static func validate_traversal_geometry(kind: String, params: Dictionary = {}) -> Variant:
	return MovementState._validate_traversal_geometry(kind, params)


static func plan_traversal(kind: String, params: Dictionary = {}) -> Variant:
	return MovementState._plan_traversal(kind, params)


static func classify_traversal(
	height_m: Variant,
	clearance_m: Variant = 1.0,
	gap_m: Variant = 0.0,
	floor_angle_deg: Variant = 0.0,
	has_ladder: bool = false
) -> Variant:
	return MovementState._classify_traversal(
		height_m, clearance_m, gap_m, floor_angle_deg, has_ladder
	)


static func movement_speed(
	stance: String = "stand",
	aiming: bool = false,
	sprinting: bool = false,
	traversing: bool = false
) -> Variant:
	return MovementState._movement_speed(stance, aiming, sprinting, traversing)


static func weapon_handling_multiplier() -> float:
	return WEAPON_HANDLING_MULTIPLIER


static func jump_apex_height() -> float:
	return JUMP_VELOCITY_MPS * JUMP_VELOCITY_MPS / (2.0 * JUMP_GRAVITY_MPS2)


static func fall_damage(fall_height_m: Variant) -> Variant:
	var kind: int = typeof(fall_height_m)
	if kind != TYPE_INT and kind != TYPE_FLOAT:
		return {"error": "fall_height_m must be numeric"}
	var height: float = float(fall_height_m)
	if is_nan(height) or is_inf(height):
		return {"error": "fall_height_m must be finite"}
	if height < 0.0:
		return {"error": "fall_height_m must be non-negative"}
	if height <= FALL_SAFE_HEIGHT_M:
		return 0.0
	var raw: float = (height - FALL_SAFE_HEIGHT_M) * FALL_DAMAGE_PER_M
	return minf(FALL_DAMAGE_MAX, raw)


static func movement_constants() -> Dictionary:
	return {
		"walk_speed_m_s": WALK_SPEED_MPS,
		"crouch_speed_m_s": CROUCH_SPEED_MPS,
		"sprint_speed_m_s": SPRINT_SPEED_MPS,
		"ads_speed_multiplier": ADS_SPEED_MULTIPLIER,
		"weapon_handling_multiplier": WEAPON_HANDLING_MULTIPLIER,
		"capsule_radius_m": CAPSULE_RADIUS_M,
		"capsule_diameter_m": CAPSULE_DIAMETER_M,
		"floor_snap_m": FLOOR_SNAP_M,
		"max_floor_angle_deg": MAX_FLOOR_ANGLE_DEG,
		"max_stamina": MAX_STAMINA,
		"sprint_drain_per_s": SPRINT_DRAIN_PER_S,
		"sprint_recovery_per_s": SPRINT_RECOVERY_PER_S,
		"sprint_exhaust_cooldown_s": SPRINT_EXHAUST_COOLDOWN_S,
		"sprint_min_start_stamina": SPRINT_MIN_START_STAMINA,
		"aim_recovery_multiplier": AIM_RECOVERY_MULTIPLIER,
		"crouch_recovery_multiplier": CROUCH_RECOVERY_MULTIPLIER,
		"jump_enabled": JUMP_ENABLED,
		"jump_velocity_m_s": JUMP_VELOCITY_MPS,
		"jump_gravity_m_s2": JUMP_GRAVITY_MPS2,
		"jump_apex_m": jump_apex_height(),
		"jump_coyote_s": JUMP_COYOTE_S,
		"jump_buffer_s": JUMP_BUFFER_S,
		"fall_safe_height_m": FALL_SAFE_HEIGHT_M,
		"fall_damage_per_m": FALL_DAMAGE_PER_M,
		"fall_damage_max": FALL_DAMAGE_MAX,
		"fall_damage_min_health": FALL_DAMAGE_MIN_HEALTH,
		"step_height_m": STEP_HEIGHT_M,
	}


static func effective_handling_time(base_seconds: Variant) -> Variant:
	return MovementState._effective_handling_time(base_seconds)


static func capsule_profile() -> Dictionary:
	return {
		"radius_m": CAPSULE_RADIUS_M,
		"diameter_m": CAPSULE_DIAMETER_M,
		"floor_snap_m": FLOOR_SNAP_M,
		"max_floor_angle_deg": MAX_FLOOR_ANGLE_DEG,
		"weapon_handling_multiplier": WEAPON_HANDLING_MULTIPLIER,
		"step_height_m": STEP_HEIGHT_M,
		"jump_enabled": JUMP_ENABLED,
		"jump_velocity_m_s": JUMP_VELOCITY_MPS,
		"jump_gravity_m_s2": JUMP_GRAVITY_MPS2,
		"jump_apex_m": jump_apex_height(),
		"fall_safe_height_m": FALL_SAFE_HEIGHT_M,
		"fall_damage_per_m": FALL_DAMAGE_PER_M,
		"fall_damage_max": FALL_DAMAGE_MAX,
		"fall_damage_min_health": FALL_DAMAGE_MIN_HEALTH,
	}


static func state_from_options(options: Dictionary = {}) -> Variant:
	return MovementState.create(options)


static func state_from_snapshot(snapshot: Dictionary) -> Variant:
	return MovementState.from_snapshot(snapshot)


class MovementState extends RefCounted:
	const WALK_SPEED_MPS: float = 2.4
	const CROUCH_SPEED_MPS: float = 1.4
	const SPRINT_SPEED_MPS: float = 4.2
	const ADS_SPEED_MULTIPLIER: float = 0.62
	const WEAPON_HANDLING_MULTIPLIER: float = 1.25
	const CAPSULE_RADIUS_M: float = 0.3
	const CAPSULE_DIAMETER_M: float = 0.6
	const FLOOR_SNAP_M: float = 0.35
	const MAX_FLOOR_ANGLE_DEG: float = 46.0
	const MAX_STAMINA: float = 180.0
	const SPRINT_DRAIN_PER_S: float = 9.0
	const SPRINT_RECOVERY_PER_S: float = 18.0
	const SPRINT_EXHAUST_COOLDOWN_S: float = 1.0
	const SPRINT_MIN_START_STAMINA: float = 5.0
	const AIM_RECOVERY_MULTIPLIER: float = 0.75
	const CROUCH_RECOVERY_MULTIPLIER: float = 0.9
	const STEP_HEIGHT_M: float = 0.55
	const JUMP_ENABLED: bool = true
	const JUMP_VELOCITY_MPS: float = 5.7
	const JUMP_GRAVITY_MPS2: float = 16.5
	const JUMP_COYOTE_S: float = 0.10
	const JUMP_BUFFER_S: float = 0.10
	const FALL_SAFE_HEIGHT_M: float = 1.8
	const FALL_DAMAGE_PER_M: float = 14.0
	const FALL_DAMAGE_MAX: float = 60.0
	const FALL_DAMAGE_MIN_HEALTH: float = 1.0
	const STANCES: Array[String] = ["stand", "crouch"]
	const EPS: float = 1e-9
	const TRAVERSAL_RULES := {
		"vault": {
			"kind": "vault",
			"min_height_m": 0.35,
			"max_height_m": 1.10,
			"max_gap_m": 1.6,
			"min_clearance_m": 0.8,
			"max_floor_angle_deg": 46.0,
			"base_duration_s": 0.55,
			"seconds_per_m": 0.35,
			"base_stamina": 4.0,
			"stamina_per_m": 3.0,
			"mount_s": 0.0,
			"dismount_s": 0.0,
			"requires_ladder": false,
		},
		"mantle": {
			"kind": "mantle",
			"min_height_m": 0.80,
			"max_height_m": 1.80,
			"max_gap_m": 0.6,
			"min_clearance_m": 0.8,
			"max_floor_angle_deg": 46.0,
			"base_duration_s": 0.85,
			"seconds_per_m": 0.30,
			"base_stamina": 6.0,
			"stamina_per_m": 4.0,
			"mount_s": 0.0,
			"dismount_s": 0.0,
			"requires_ladder": false,
		},
		"climb": {
			"kind": "climb",
			"min_height_m": 1.60,
			"max_height_m": 3.20,
			"max_gap_m": 0.8,
			"min_clearance_m": 0.8,
			"max_floor_angle_deg": 46.0,
			"base_duration_s": 1.10,
			"seconds_per_m": 0.35,
			"base_stamina": 10.0,
			"stamina_per_m": 5.0,
			"mount_s": 0.0,
			"dismount_s": 0.0,
			"requires_ladder": false,
		},
		"ladder": {
			"kind": "ladder",
			"min_height_m": 0.50,
			"max_height_m": 6.0,
			"max_gap_m": 1.0,
			"min_clearance_m": 0.8,
			"max_floor_angle_deg": 46.0,
			"base_duration_s": 0.0,
			"seconds_per_m": 1.0 / 1.1,
			"base_stamina": 3.0,
			"stamina_per_m": 1.5,
			"mount_s": 0.35,
			"dismount_s": 0.40,
			"requires_ladder": true,
		},
	}

	var time: float = 0.0
	var x: float = 0.0
	var z: float = 0.0
	var stance: String = "stand"
	var aiming: bool = false
	var sprinting: bool = false
	var stamina: float = 180.0
	var sprint_cooldown: float = 0.0
	var traversal: Variant = null

	static func _error(message: String) -> Dictionary:
		return {"error": message}

	static func _is_numeric(value: Variant) -> bool:
		var kind: int = typeof(value)
		return kind == TYPE_INT or kind == TYPE_FLOAT

	static func _finite(value: Variant, label: String) -> Variant:
		if not _is_numeric(value):
			return _error("%s must be numeric" % label)
		var number: float = float(value)
		if is_nan(number) or is_inf(number):
			return _error("%s must be finite" % label)
		return number

	static func _is_error(value: Variant) -> bool:
		return typeof(value) == TYPE_DICTIONARY and (value as Dictionary).has("error")

	static func _traversal_rule(kind: String) -> Variant:
		if not TRAVERSAL_RULES.has(kind):
			return _error("unknown traversal kind: '%s'" % kind)
		return (TRAVERSAL_RULES[kind] as Dictionary).duplicate(true)

	static func _rule_duration(rule: Dictionary, height_m: float) -> float:
		return (
			float(rule["base_duration_s"])
			+ float(rule["mount_s"])
			+ float(rule["dismount_s"])
			+ float(rule["seconds_per_m"]) * height_m
		)

	static func _rule_stamina_cost(rule: Dictionary, height_m: float) -> float:
		return float(rule["base_stamina"]) + float(rule["stamina_per_m"]) * height_m

	static func _validate_traversal_geometry(kind: String, params: Dictionary) -> Variant:
		var rule_value: Variant = _traversal_rule(kind)
		if _is_error(rule_value):
			return rule_value
		var rule: Dictionary = rule_value as Dictionary
		var height_value: Variant = _finite(params.get("height_m", null), "height_m")
		if _is_error(height_value):
			return height_value
		var clearance_value: Variant = _finite(params.get("clearance_m", 1.0), "clearance_m")
		if _is_error(clearance_value):
			return clearance_value
		var gap_value: Variant = _finite(params.get("gap_m", 0.0), "gap_m")
		if _is_error(gap_value):
			return gap_value
		var angle_value: Variant = _finite(params.get("floor_angle_deg", 0.0), "floor_angle_deg")
		if _is_error(angle_value):
			return angle_value
		var has_ladder: bool = bool(params.get("has_ladder", true))
		var height: float = float(height_value)
		var clearance: float = float(clearance_value)
		var gap: float = float(gap_value)
		var angle: float = float(angle_value)
		if bool(rule["requires_ladder"]) and not has_ladder:
			return _error("ladder traversal requires a ladder support")
		if height < float(rule["min_height_m"]) - EPS or height > float(rule["max_height_m"]) + EPS:
			return _error(
				"%s height %s outside [%s, %s]" % [
					kind,
					str(height),
					str(float(rule["min_height_m"])),
					str(float(rule["max_height_m"])),
				]
			)
		if gap < 0.0 or gap > float(rule["max_gap_m"]) + EPS:
			return _error(
				"%s gap %s exceeds max %s" % [kind, str(gap), str(float(rule["max_gap_m"]))]
			)
		if clearance < float(rule["min_clearance_m"]) - EPS:
			return _error(
				"%s clearance below capsule diameter %s" % [
					kind, str(float(rule["min_clearance_m"]))
				]
			)
		if angle < 0.0 or angle > float(rule["max_floor_angle_deg"]) + EPS:
			return _error(
				"%s floor angle %s exceeds max %s" % [
					kind, str(angle), str(float(rule["max_floor_angle_deg"]))
				]
			)
		return rule

	static func _plan_traversal(kind: String, params: Dictionary) -> Variant:
		var validated: Variant = _validate_traversal_geometry(kind, params)
		if _is_error(validated):
			return validated
		var rule: Dictionary = validated as Dictionary
		var height_value: Variant = _finite(params.get("height_m", null), "height_m")
		if _is_error(height_value):
			return height_value
		var clearance_value: Variant = _finite(params.get("clearance_m", 1.0), "clearance_m")
		if _is_error(clearance_value):
			return clearance_value
		var gap_value: Variant = _finite(params.get("gap_m", 0.0), "gap_m")
		if _is_error(gap_value):
			return gap_value
		var angle_value: Variant = _finite(params.get("floor_angle_deg", 0.0), "floor_angle_deg")
		if _is_error(angle_value):
			return angle_value
		var height: float = float(height_value)
		return {
			"kind": str(rule["kind"]),
			"height_m": height,
			"clearance_m": float(clearance_value),
			"gap_m": float(gap_value),
			"floor_angle_deg": float(angle_value),
			"duration": _rule_duration(rule, height),
			"stamina_cost": _rule_stamina_cost(rule, height),
			"capsule_radius_m": CAPSULE_RADIUS_M,
		}

	static func _classify_traversal(
		height_m: Variant,
		clearance_m: Variant,
		gap_m: Variant,
		floor_angle_deg: Variant,
		has_ladder: bool
	) -> Variant:
		var height_value: Variant = _finite(height_m, "height_m")
		if _is_error(height_value):
			return height_value
		var clearance_value: Variant = _finite(clearance_m, "clearance_m")
		if _is_error(clearance_value):
			return clearance_value
		var gap_value: Variant = _finite(gap_m, "gap_m")
		if _is_error(gap_value):
			return gap_value
		var angle_value: Variant = _finite(floor_angle_deg, "floor_angle_deg")
		if _is_error(angle_value):
			return angle_value
		var height: float = float(height_value)
		var clearance: float = float(clearance_value)
		var gap: float = float(gap_value)
		var angle: float = float(angle_value)
		if height < 0.0:
			return _error("height_m must be non-negative")
		if gap < 0.0:
			return _error("gap_m must be non-negative")
		if angle > MAX_FLOOR_ANGLE_DEG + EPS:
			return "blocked"
		if clearance < CAPSULE_DIAMETER_M - EPS:
			return "blocked"
		if height <= FLOOR_SNAP_M:
			return "step"
		if has_ladder and height <= float(TRAVERSAL_RULES["ladder"]["max_height_m"]) + EPS:
			return "ladder"
		if (
			height > 0.35
			and height <= float(TRAVERSAL_RULES["vault"]["max_height_m"]) + EPS
			and gap <= 1.6 + EPS
		):
			return "vault"
		if (
			height > 0.80
			and height <= float(TRAVERSAL_RULES["mantle"]["max_height_m"]) + EPS
			and gap <= 0.6 + EPS
		):
			return "mantle"
		if (
			height > 1.60
			and height <= float(TRAVERSAL_RULES["climb"]["max_height_m"]) + EPS
			and gap <= 0.8 + EPS
		):
			return "climb"
		return "blocked"

	static func _movement_speed(
		stance_arg: String, aim_flag: bool, sprint_flag: bool, traversing_flag: bool
	) -> Variant:
		if not STANCES.has(stance_arg):
			return _error("unknown stance: '%s'" % stance_arg)
		if traversing_flag:
			return 0.0
		var speed: float = 0.0
		if sprint_flag:
			if aim_flag or stance_arg != "stand":
				return 0.0
			speed = SPRINT_SPEED_MPS
		else:
			speed = CROUCH_SPEED_MPS if stance_arg == "crouch" else WALK_SPEED_MPS
		if aim_flag:
			speed *= ADS_SPEED_MULTIPLIER
		return speed

	static func _effective_handling_time(base_seconds: Variant) -> Variant:
		var value: Variant = _finite(base_seconds, "base_seconds")
		if _is_error(value):
			return value
		if float(value) <= 0.0:
			return _error("base_seconds must be positive")
		return float(value) * WEAPON_HANDLING_MULTIPLIER

	static func create(options: Dictionary = {}) -> Variant:
		var stance_arg: String = str(options.get("stance", "stand"))
		if not STANCES.has(stance_arg):
			return _error("unknown stance: '%s'" % stance_arg)
		var stamina_value: Variant = _finite(options.get("stamina", MAX_STAMINA), "stamina")
		if _is_error(stamina_value):
			return stamina_value
		var stamina_arg: float = float(stamina_value)
		if stamina_arg < 0.0 or stamina_arg > MAX_STAMINA + EPS:
			return _error("stamina must be in [0, %s]" % str(MAX_STAMINA))
		var x_value: Variant = _finite(options.get("x", 0.0), "x")
		if _is_error(x_value):
			return x_value
		var z_value: Variant = _finite(options.get("z", 0.0), "z")
		if _is_error(z_value):
			return z_value
		return MovementState.new(options)

	static func from_snapshot(snapshot: Dictionary) -> Variant:
		if str(snapshot.get("schema", "")) != "janus-ww1-movement-state-v1":
			return _error("unsupported movement snapshot schema")
		var options: Dictionary = {
			"stance": str(snapshot.get("stance", "stand")),
			"stamina": snapshot.get("stamina", 0.0),
			"x": snapshot.get("x", 0.0),
			"z": snapshot.get("z", 0.0),
			"aiming": bool(snapshot.get("aiming", false)),
			"sprinting": bool(snapshot.get("sprinting", false)),
		}
		var created: Variant = create(options)
		if _is_error(created):
			return created
		var state: MovementState = created as MovementState
		var time_value: Variant = _finite(snapshot.get("time", 0.0), "time")
		if _is_error(time_value):
			return time_value
		var cooldown_value: Variant = _finite(snapshot.get("sprint_cooldown", 0.0), "sprint_cooldown")
		if _is_error(cooldown_value):
			return cooldown_value
		state.time = float(time_value)
		state.sprint_cooldown = float(cooldown_value)
		var raw_traversal: Variant = snapshot.get("traversal", null)
		if raw_traversal != null and typeof(raw_traversal) == TYPE_DICTIONARY:
			var raw: Dictionary = raw_traversal as Dictionary
			var plan_raw: Variant = raw.get("plan", null)
			if typeof(plan_raw) != TYPE_DICTIONARY:
				return _error("invalid movement traversal snapshot")
			state.traversal = {
				"plan": (plan_raw as Dictionary).duplicate(true),
				"started_at": float(raw.get("started_at", 0.0)),
			}
		return state

	func _init(options: Dictionary = {}) -> void:
		stance = str(options.get("stance", "stand"))
		time = 0.0
		x = float(options.get("x", 0.0))
		z = float(options.get("z", 0.0))
		aiming = bool(options.get("aiming", false))
		var requested_sprint: bool = bool(options.get("sprinting", false))
		sprinting = requested_sprint and not aiming and stance == "stand"
		stamina = float(options.get("stamina", MAX_STAMINA))
		sprint_cooldown = 0.0
		traversal = null

	func traversal_active() -> String:
		if traversal == null:
			return ""
		return str((traversal as Dictionary)["plan"]["kind"])

	func sprint_block_reason() -> String:
		if traversal != null:
			return "traversal"
		if aiming:
			return "aiming"
		if stance == "crouch":
			return "crouched"
		if sprint_cooldown > 0.0:
			return "cooldown"
		if stamina < SPRINT_MIN_START_STAMINA - EPS:
			return "exhausted"
		return ""

	func can_sprint() -> bool:
		return sprint_block_reason() == ""

	func current_speed() -> float:
		var speed_value: Variant = _movement_speed(stance, aiming, sprinting, traversal != null)
		if _is_error(speed_value):
			return 0.0
		return float(speed_value)

	func _result(
		ok: bool,
		reason: String = "",
		action: String = "",
		cancelled: String = "",
		duration: float = 0.0,
		stamina_cost: float = 0.0
	) -> Dictionary:
		return {
			"ok": ok,
			"reason": reason,
			"action": action,
			"cancelled": cancelled,
			"duration": duration,
			"stamina_cost": stamina_cost,
		}

	func request_crouch(enabled: bool) -> Dictionary:
		var target: String = "crouch" if enabled else "stand"
		if traversal != null:
			return _result(false, "traversal")
		if stance == target:
			return _result(true, "already_crouched" if enabled else "already_standing")
		var cancelled: String = ""
		if enabled and sprinting:
			sprinting = false
			cancelled = "sprint"
		stance = target
		return _result(true, "", target, cancelled)

	func request_aim(enabled: bool) -> Dictionary:
		if enabled:
			if traversal != null:
				return _result(false, "traversal")
			if aiming:
				return _result(true, "already_aiming")
			var cancelled: String = ""
			if sprinting:
				sprinting = false
				cancelled = "sprint"
			aiming = true
			return _result(true, "", "aim", cancelled)
		if not aiming:
			return _result(true, "not_aiming")
		aiming = false
		return _result(true, "", "lower_aim")

	func request_sprint(enabled: bool) -> Dictionary:
		if enabled:
			if sprinting:
				return _result(true, "already_sprinting")
			var reason: String = sprint_block_reason()
			if reason != "":
				return _result(false, reason)
			sprinting = true
			return _result(true, "", "sprint_start")
		if not sprinting:
			return _result(true, "not_sprinting")
		sprinting = false
		return _result(true, "", "sprint_stop")

	func request_traversal(kind: String, params: Dictionary = {}) -> Dictionary:
		if traversal != null:
			return _result(false, "busy")
		if stamina <= 0.0:
			return _result(false, "exhausted")
		var plan_value: Variant = _plan_traversal(kind, params)
		if _is_error(plan_value):
			return {"error": str((plan_value as Dictionary)["error"])}
		var plan: Dictionary = plan_value as Dictionary
		var cancelled: String = ""
		if sprinting:
			sprinting = false
			cancelled = "sprint"
		if aiming:
			aiming = false
			cancelled = "aim" if cancelled == "" else "%s+aim" % cancelled
		var cost: float = float(plan["stamina_cost"])
		stamina = maxf(0.0, stamina - cost)
		traversal = {"plan": plan, "started_at": time}
		return _result(true, "", str(plan["kind"]), cancelled, float(plan["duration"]), cost)

	func request_jump() -> Dictionary:
		if not JUMP_ENABLED:
			return _result(false, "jump_disabled")
		if traversal != null:
			return _result(false, "traversal")
		if aiming:
			return _result(false, "aiming")
		if stance == "crouch":
			return _result(false, "crouched")
		return _result(true, "", "jump")

	func _recovery_multiplier() -> float:
		if aiming:
			return AIM_RECOVERY_MULTIPLIER
		if stance == "crouch":
			return CROUCH_RECOVERY_MULTIPLIER
		return 1.0

	func _normalize_move(move_x: float, move_z: float) -> Array:
		var magnitude: float = sqrt(move_x * move_x + move_z * move_z)
		if magnitude <= 0.0:
			return [0.0, 0.0, 0.0]
		var scale: float = minf(magnitude, 1.0)
		return [move_x / magnitude, move_z / magnitude, scale]

	func step(dt: Variant, move_x: Variant = 0.0, move_z: Variant = 0.0) -> Variant:
		var delta_value: Variant = _finite(dt, "dt")
		if _is_error(delta_value):
			return delta_value
		var delta: float = float(delta_value)
		if delta < 0.0:
			return {"error": "dt must be non-negative"}
		var mx_value: Variant = _finite(move_x, "move_x")
		if _is_error(mx_value):
			return mx_value
		var mz_value: Variant = _finite(move_z, "move_z")
		if _is_error(mz_value):
			return mz_value
		var normalized: Array = _normalize_move(float(mx_value), float(mz_value))
		var unit_x: float = float(normalized[0])
		var unit_z: float = float(normalized[1])
		var move_scale: float = float(normalized[2])
		if sprinting and (aiming or stance != "stand"):
			sprinting = false
		sprint_cooldown = maxf(0.0, sprint_cooldown - delta)
		var remaining: float = delta
		var start_x: float = x
		var start_z: float = z
		var traversal_completed: String = ""
		var sprint_exhausted: bool = false

		if traversal != null:
			var active: Dictionary = traversal as Dictionary
			var plan: Dictionary = active["plan"] as Dictionary
			var end_at: float = float(active["started_at"]) + float(plan["duration"])
			var consume: float = minf(remaining, maxf(0.0, end_at - time))
			time += consume
			remaining -= consume
			if time >= end_at - EPS:
				traversal_completed = str(plan["kind"])
				traversal = null
				time = maxf(time, end_at)

		if traversal == null and remaining > 0.0:
			var base_distance: float = 0.0
			if sprinting:
				var drain_time: float = stamina / SPRINT_DRAIN_PER_S if stamina > 0.0 else 0.0
				var sprint_time: float = minf(remaining, drain_time)
				base_distance += SPRINT_SPEED_MPS * sprint_time
				stamina = maxf(0.0, stamina - SPRINT_DRAIN_PER_S * sprint_time)
				var leftover: float = remaining - sprint_time
				if stamina <= EPS:
					sprinting = false
					sprint_exhausted = true
					sprint_cooldown = maxf(0.0, SPRINT_EXHAUST_COOLDOWN_S - leftover)
				if leftover > 0.0:
					var recovery: float = SPRINT_RECOVERY_PER_S * _recovery_multiplier() * leftover
					stamina = minf(MAX_STAMINA, stamina + recovery)
					var walk_value: Variant = _movement_speed(stance, aiming, false, false)
					base_distance += float(walk_value) * leftover
			else:
				var recovery2: float = SPRINT_RECOVERY_PER_S * _recovery_multiplier() * remaining
				stamina = minf(MAX_STAMINA, stamina + recovery2)
				base_distance += current_speed() * remaining
			var distance: float = base_distance * move_scale
			x += unit_x * distance
			z += unit_z * distance
			time += remaining
		return {
			"time": time,
			"dx": x - start_x,
			"dz": z - start_z,
			"distance": sqrt((x - start_x) * (x - start_x) + (z - start_z) * (z - start_z)),
			"speed": current_speed(),
			"stamina": stamina,
			"stance": stance,
			"aiming": aiming,
			"sprinting": sprinting,
			"traversal_active": traversal_active(),
			"traversal_completed": traversal_completed,
			"sprint_exhausted": sprint_exhausted,
		}

	func snapshot() -> Dictionary:
		return {
			"schema": "janus-ww1-movement-state-v1",
			"time": time,
			"x": x,
			"z": z,
			"stance": stance,
			"aiming": aiming,
			"sprinting": sprinting,
			"stamina": stamina,
			"sprint_cooldown": sprint_cooldown,
			"traversal": (traversal as Dictionary).duplicate(true) if traversal != null else null,
		}
