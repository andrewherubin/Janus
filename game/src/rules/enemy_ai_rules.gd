class_name EnemyAIRules
extends RefCounted

## Pure deterministic enemy role, perception, cover and suppression rules.
## Engine-independent: mission integrates these with local LOS/FOV probes and
## keeps all movement bounded by the existing aggro/leash envelope.

const ROLE_INFANTRY := "infantry"
const ROLE_LEADER := "leader"
const ROLE_GUNNER := "gunner"
const VALID_ROLES: Array[String] = [ROLE_INFANTRY, ROLE_LEADER, ROLE_GUNNER]

const STATE_PATROL := "patrol"
const STATE_ALERT := "alert"
const STATE_SEARCH := "search"
const STATE_ENGAGE := "engage"
const STATE_REGROUP := "regroup"
const STATE_DEAD := "dead"
const VALID_STATES: Array[String] = [
	STATE_PATROL,
	STATE_ALERT,
	STATE_SEARCH,
	STATE_ENGAGE,
	STATE_REGROUP,
	STATE_DEAD,
]

const BEHAVIOR_PATROL := "patrol"
const BEHAVIOR_HOLD := "hold"
const BEHAVIOR_SEARCH := "search"
const BEHAVIOR_PEEK := "peek"
const BEHAVIOR_ADVANCE := "advance"
const BEHAVIOR_FLANK := "flank"
const BEHAVIOR_SUPPRESS := "suppress"
const BEHAVIOR_REGROUP := "regroup"
const BEHAVIOR_WITHDRAW := "withdraw"

const ALERT_REACTION_SECONDS := 0.55
const SEARCH_SECONDS := 6.0
const CLOSE_AWARENESS_RADIUS := 3.5
const REGROUP_HEALTH_RATIO := 0.35
const LEADER_RALLY_RADIUS := 16.0
const COVER_CANDIDATE_COUNT := 8

const ROLE_DEFAULTS := {
	ROLE_INFANTRY: {
		"vision_range": 40.0,
		"fov_degrees": 180.0,
		"cover_radius": 6.0,
		"preferred_range": 12.0,
		"advance_speed": 1.7,
		"strafe_speed": 0.65,
		"peek_hold": 0.0,
		"suppression_resistance": 0.0,
	},
	ROLE_LEADER: {
		"vision_range": 50.0,
		"fov_degrees": 180.0,
		"cover_radius": 6.5,
		"preferred_range": 14.0,
		"advance_speed": 1.8,
		"strafe_speed": 0.75,
		"peek_hold": 0.0,
		"suppression_resistance": 0.3,
	},
	ROLE_GUNNER: {
		"vision_range": 35.0,
		"fov_degrees": 180.0,
		"cover_radius": 7.5,
		"preferred_range": 18.0,
		"advance_speed": 1.1,
		"strafe_speed": 0.35,
		"peek_hold": 0.0,
		"suppression_resistance": 0.5,
	},
}


static func role_for(enemy_id: String, enemy_def: Dictionary = {}) -> String:
	var configured := str(enemy_def.get("ai_role", ""))
	if VALID_ROLES.has(configured):
		return configured
	if "machine_gunner" in enemy_id or "machinegun" in enemy_id:
		return ROLE_GUNNER
	if "sergeant" in enemy_id or "officer" in enemy_id or "leader" in enemy_id:
		return ROLE_LEADER
	return ROLE_INFANTRY


static func role_profile(enemy_id: String, enemy_def: Dictionary = {}) -> Dictionary:
	var role := role_for(enemy_id, enemy_def)
	var defaults: Dictionary = ROLE_DEFAULTS.get(role, ROLE_DEFAULTS[ROLE_INFANTRY])
	var profile := defaults.duplicate(true)
	profile["role"] = role
	profile["vision_range"] = maxf(4.0, float(enemy_def.get("vision_range", profile["vision_range"])))
	profile["fov_degrees"] = clampf(float(enemy_def.get("fov_degrees", profile["fov_degrees"])), 30.0, 360.0)
	profile["cover_radius"] = clampf(float(enemy_def.get("cover_radius", profile["cover_radius"])), 0.0, 20.0)
	profile["preferred_range"] = maxf(2.0, float(enemy_def.get("preferred_range", profile["preferred_range"])))
	profile["attack_range"] = maxf(1.0, float(enemy_def.get("attack_range", 8.0)))
	profile["movement_speed"] = maxf(0.2, float(enemy_def.get("movement_speed", 3.0)))
	return profile


static func fov_threshold(fov_degrees: float) -> float:
	return cos(deg_to_rad(clampf(fov_degrees, 30.0, 360.0) * 0.5))


static func in_view_cone(
	facing_flat: Vector3,
	to_target_flat: Vector3,
	fov_degrees: float,
	distance: float = 999.0
) -> bool:
	if distance <= CLOSE_AWARENESS_RADIUS:
		return true
	if facing_flat.length() < 0.001 or to_target_flat.length() < 0.001:
		return true
	return facing_flat.normalized().dot(to_target_flat.normalized()) >= fov_threshold(fov_degrees) - 0.001


static func can_perceive(
	facing_flat: Vector3,
	to_target_flat: Vector3,
	distance: float,
	vision_range: float,
	fov_degrees: float,
	has_los: bool
) -> bool:
	if not has_los or distance > maxf(0.0, vision_range):
		return false
	return in_view_cone(facing_flat, to_target_flat, fov_degrees, distance)


static func perception_step(
	state: String,
	state_time: float,
	delta: float,
	visible: bool,
	distance: float,
	vision_range: float,
	alert_timer: float,
	suppressed: bool,
	alive: bool = true
) -> Dictionary:
	if not alive:
		return _perception_result(STATE_DEAD, 0.0, visible, suppressed)
	var dt := maxf(0.0, delta)
	var elapsed := maxf(0.0, state_time) + dt
	var current := state if VALID_STATES.has(state) else STATE_PATROL
	var in_vision := visible and distance <= maxf(0.0, vision_range)
	if suppressed:
		return _perception_result(STATE_REGROUP, 0.0 if current != STATE_REGROUP else elapsed, visible, suppressed)
	if current == STATE_REGROUP:
		if in_vision:
			return _perception_result(STATE_ALERT, 0.0, visible, suppressed)
		return _perception_result(STATE_SEARCH, 0.0, visible, suppressed)
	if in_vision:
		if current == STATE_PATROL or current == STATE_SEARCH:
			return _perception_result(STATE_ALERT, 0.0, visible, suppressed)
		if current == STATE_ALERT:
			if elapsed >= ALERT_REACTION_SECONDS:
				return _perception_result(STATE_ENGAGE, elapsed, visible, suppressed)
			return _perception_result(STATE_ALERT, elapsed, visible, suppressed)
		return _perception_result(STATE_ENGAGE, elapsed, visible, suppressed)
	if current == STATE_ALERT:
		return _perception_result(STATE_SEARCH, 0.0, visible, suppressed)
	if current == STATE_ENGAGE:
		return _perception_result(STATE_SEARCH, 0.0, visible, suppressed)
	if current == STATE_SEARCH:
		if alert_timer > 0.0 or elapsed < SEARCH_SECONDS:
			return _perception_result(STATE_SEARCH, elapsed, visible, suppressed)
		return _perception_result(STATE_PATROL, 0.0, visible, suppressed)
	if alert_timer > 0.0:
		return _perception_result(STATE_SEARCH, 0.0, visible, suppressed)
	return _perception_result(STATE_PATROL, elapsed, visible, suppressed)


static func _perception_result(state: String, state_time: float, visible: bool, suppressed: bool) -> Dictionary:
	return {
		"state": state,
		"state_time": state_time,
		"visible": visible,
		"suppressed": suppressed,
		"engaged": state == STATE_ENGAGE,
		"searching": state == STATE_SEARCH,
		"regrouping": state == STATE_REGROUP,
	}


static func movement_behavior(
	role: String,
	state: String,
	suppressed: bool,
	health_ratio: float,
	has_cover: bool,
	distance: float,
	preferred_range: float
) -> String:
	if suppressed:
		return BEHAVIOR_WITHDRAW if health_ratio < REGROUP_HEALTH_RATIO else BEHAVIOR_REGROUP
	if health_ratio < REGROUP_HEALTH_RATIO and has_cover:
		return BEHAVIOR_WITHDRAW
	if state == STATE_DEAD:
		return BEHAVIOR_HOLD
	if state == STATE_SEARCH:
		return BEHAVIOR_SEARCH
	if state == STATE_ALERT or state == STATE_REGROUP:
		return BEHAVIOR_PEEK if has_cover else BEHAVIOR_HOLD
	if state == STATE_PATROL:
		return BEHAVIOR_PATROL
	var preferred := maxf(2.0, preferred_range)
	match role:
		ROLE_GUNNER:
			return BEHAVIOR_SUPPRESS
		ROLE_LEADER:
			if distance > preferred * 1.15:
				return BEHAVIOR_ADVANCE
			return BEHAVIOR_FLANK
		_:
			if has_cover and distance > 5.0:
				return BEHAVIOR_PEEK
			if distance > preferred:
				return BEHAVIOR_ADVANCE
			return BEHAVIOR_FLANK


static func hit_zone_behavior(zone: String) -> String:
	match zone:
		"head":
			return "head_stagger"
		"arm":
			return "arm_falter"
		"leg":
			return "leg_stagger"
		_:
			return "torso_flinch"


static func cover_candidates(origin: Vector3, threat_pos: Vector3, radius: float, count: int = COVER_CANDIDATE_COUNT) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var ring_radius := clampf(radius, 0.5, 12.0)
	var n := maxi(4, count)
	var to_threat := threat_pos - origin
	to_threat.y = 0.0
	var base_angle := atan2(to_threat.x, to_threat.z)
	for i in range(n):
		var offset_angle := PI + (float(i) - float(n - 1) * 0.5) * (PI / float(n))
		var angle := base_angle + offset_angle
		var distance := ring_radius * (0.65 + 0.35 * float((i % 3) + 1) / 3.0)
		out.append(Vector3(origin.x + sin(angle) * distance, origin.y, origin.z + cos(angle) * distance))
	return out


static func choose_cover_index(
	candidates: Array,
	blocked_flags: Array,
	origin: Vector3,
	max_step: float = 12.0
) -> int:
	var best := -1
	var best_distance := maxf(0.1, max_step) + 1.0
	for i in range(candidates.size()):
		var raw: Variant = candidates[i]
		if typeof(raw) != TYPE_VECTOR3:
			continue
		if i >= blocked_flags.size() or not bool(blocked_flags[i]):
			continue
		var point: Vector3 = raw
		var step := Vector3(point.x - origin.x, 0.0, point.z - origin.z).length()
		if step <= maxf(0.1, max_step) and step < best_distance:
			best_distance = step
			best = i
	return best


static func leader_alert_allies(enemy_index: int, pos: Vector3, living_allies: Array) -> Array[int]:
	var out: Array[int] = []
	for raw in living_allies:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var ally: Dictionary = raw
		if int(ally.get("index", -1)) == enemy_index:
			continue
		var ally_pos: Variant = ally.get("pos", Vector3.ZERO)
		if typeof(ally_pos) != TYPE_VECTOR3:
			continue
		var p: Vector3 = ally_pos
		if Vector3(p.x - pos.x, 0.0, p.z - pos.z).length() <= LEADER_RALLY_RADIUS:
			out.append(int(ally.get("index", -1)))
	out.sort()
	return out


static func suppression_effect(role: String, zone: String, base_seconds: float) -> float:
	var profile: Dictionary = ROLE_DEFAULTS.get(role, ROLE_DEFAULTS[ROLE_INFANTRY])
	var seconds := maxf(0.0, base_seconds) * (1.0 - clampf(float(profile.get("suppression_resistance", 0.0)), 0.0, 0.8))
	if zone == "head":
		seconds *= 0.8
	elif zone == "arm" or zone == "leg":
		seconds *= 1.15
	return maxf(0.4, seconds)


static func cover_hold_seconds(enemy_id: String, enemy_def: Dictionary = {}) -> float:
	var role := role_for(enemy_id, enemy_def)
	if role == ROLE_GUNNER:
		return 2.2
	if role == ROLE_LEADER:
		return 1.1
	return 0.6
