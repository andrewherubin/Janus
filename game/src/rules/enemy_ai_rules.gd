class_name EnemyAIRules
extends RefCounted

## Pure deterministic enemy role, perception, cover and suppression rules.
## Engine-independent: mission integrates these with local LOS/FOV probes and
## keeps all movement bounded by the existing aggro/leash envelope.

const ROLE_INFANTRY := "infantry"
const ROLE_LEADER := "leader"
const ROLE_GUNNER := "gunner"
const VALID_ROLES: Array[String] = [ROLE_INFANTRY, ROLE_LEADER, ROLE_GUNNER]

const SQUAD_ROLE_LEADER := "leader"
const SQUAD_ROLE_ASSAULT := "assault"
const SQUAD_ROLE_SUPPORT := "support"
const VALID_SQUAD_ROLES: Array[String] = [SQUAD_ROLE_LEADER, SQUAD_ROLE_ASSAULT, SQUAD_ROLE_SUPPORT]
const SQUAD_DEFAULT_SIZE := 4
const SQUAD_MIN_SIZE := 2
const SQUAD_MAX_SIZE := 6

const STATE_PATROL := "patrol"
const STATE_SUSPICIOUS := "suspicious"
const STATE_ALERT := "alert"
const STATE_SEARCH := "search"
const STATE_ENGAGE := "engage"
const STATE_REGROUP := "regroup"
const STATE_DEAD := "dead"
const VALID_STATES: Array[String] = [
	STATE_PATROL,
	STATE_SUSPICIOUS,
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

const NEAR_AWARENESS_RADIUS := 5.5
const SUSPICIOUS_THRESHOLD := 0.22
const IDENTIFIED_THRESHOLD := 0.68
const CONTACT_LOSS_GRACE := 0.65
const SUSPICIOUS_DECAY_PER_SECOND := 0.28
const ALERT_DECAY_PER_SECOND := 0.14
const INVESTIGATE_SECONDS := 4.5
const SEARCH_LOST_SECONDS := 7.0
const CONTACT_SHARE_RADIUS := 22.0
const SUPPRESSION_DECAY_FACTOR := 0.30
const LEADER_REACTION_SECONDS := 0.45
const GUNNER_REACTION_SECONDS := 0.72
const MIN_REACTION_SECONDS := 0.32
const MAX_REACTION_SECONDS := 0.9

const TACTIC_PATROL := "patrol"
const TACTIC_HOLD := "hold"
const TACTIC_SUPPRESS := "suppress"
const TACTIC_OVERWATCH := "overwatch"
const TACTIC_ADVANCE := "advance"
const TACTIC_FLANK_LEFT := "flank_left"
const TACTIC_FLANK_RIGHT := "flank_right"
const TACTIC_REGROUP := "regroup"
const TACTIC_WITHDRAW := "withdraw"
const TACTIC_SEARCH := "search"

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
		"hearing_range": 46.0,
		"perception_gain": 1.0,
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
		"hearing_range": 55.0,
		"perception_gain": 1.15,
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
		"hearing_range": 42.0,
		"perception_gain": 0.9,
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


static func squad_role_for(enemy_id: String, enemy_def: Dictionary = {}) -> String:
	var configured := str(enemy_def.get("squad_role", ""))
	if VALID_SQUAD_ROLES.has(configured):
		return configured
	var role := role_for(enemy_id, enemy_def)
	if role == ROLE_LEADER:
		return SQUAD_ROLE_LEADER
	if role == ROLE_GUNNER:
		return SQUAD_ROLE_SUPPORT
	return SQUAD_ROLE_ASSAULT


static func role_profile(enemy_id: String, enemy_def: Dictionary = {}) -> Dictionary:
	var role := role_for(enemy_id, enemy_def)
	var defaults: Dictionary = ROLE_DEFAULTS.get(role, ROLE_DEFAULTS[ROLE_INFANTRY])
	var profile := defaults.duplicate(true)
	profile["role"] = role
	profile["squad_role"] = squad_role_for(enemy_id, enemy_def)
	profile["vision_range"] = maxf(4.0, float(enemy_def.get("vision_range", profile["vision_range"])))
	profile["fov_degrees"] = clampf(float(enemy_def.get("fov_degrees", profile["fov_degrees"])), 30.0, 360.0)
	profile["cover_radius"] = clampf(float(enemy_def.get("cover_radius", profile["cover_radius"])), 0.0, 20.0)
	profile["preferred_range"] = maxf(2.0, float(enemy_def.get("preferred_range", profile["preferred_range"])))
	profile["attack_range"] = maxf(1.0, float(enemy_def.get("attack_range", 8.0)))
	profile["movement_speed"] = maxf(0.2, float(enemy_def.get("movement_speed", 3.0)))
	profile["hearing_range"] = clampf(float(enemy_def.get("hearing_range", profile["hearing_range"])), 4.0, 120.0)
	profile["perception_gain"] = clampf(float(enemy_def.get("perception_gain", profile["perception_gain"])), 0.25, 3.0)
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
		"suspicious": state == STATE_SUSPICIOUS,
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


static func difficulty_profile(is_hard: bool) -> Dictionary:
	if is_hard:
		return {
			"awareness_gain": 1.18,
			"reaction_mult": 0.82,
			"share_mult": 1.18,
			"swap_seconds": 2.6,
			"flank_angle_degrees": 52.0,
			"lead_flanks": true,
		}
	return {
		"awareness_gain": 1.0,
		"reaction_mult": 1.0,
		"share_mult": 0.9,
		"swap_seconds": 3.6,
		"flank_angle_degrees": 38.0,
		"lead_flanks": false,
	}


static func alert_reaction_seconds(role: String, is_hard: bool) -> float:
	var base := ALERT_REACTION_SECONDS
	if role == ROLE_LEADER:
		base = LEADER_REACTION_SECONDS
	elif role == ROLE_GUNNER:
		base = GUNNER_REACTION_SECONDS
	return clampf(
		base * float(difficulty_profile(is_hard).get("reaction_mult", 1.0)),
		MIN_REACTION_SECONDS,
		MAX_REACTION_SECONDS
	)


static func in_detection_cone(
	facing_flat: Vector3,
	to_target_flat: Vector3,
	fov_degrees: float,
	distance: float
) -> bool:
	if distance <= NEAR_AWARENESS_RADIUS:
		return true
	if facing_flat.length() < 0.001 or to_target_flat.length() < 0.001:
		return true
	return facing_flat.normalized().dot(to_target_flat.normalized()) >= fov_threshold(fov_degrees) - 0.001


static func awareness_signal(sample: Dictionary, profile: Dictionary, is_hard: bool = false) -> float:
	if not bool(sample.get("has_los", false)):
		return 0.0
	var dist := maxf(0.0, float(sample.get("distance", 999.0)))
	var vision := maxf(1.0, float(profile.get("vision_range", 40.0)))
	var firing := bool(sample.get("player_firing", false))
	if dist > vision:
		if not (firing and dist <= vision * 1.15):
			return 0.0
	var in_fov := bool(sample.get("in_fov", true))
	if not in_fov and dist > NEAR_AWARENESS_RADIUS and not (firing and dist <= vision * 0.75):
		return 0.0
	var t := clampf((dist - 3.0) / maxf(1.0, vision - 3.0), 0.0, 1.0)
	var distance_factor := lerpf(1.75, 0.48, t)
	if not in_fov:
		distance_factor *= 0.70
	var motion := 0.82
	if bool(sample.get("player_crouched", false)):
		motion *= 0.52
	if bool(sample.get("player_moving", false)):
		motion *= 1.22
	if bool(sample.get("player_sprinting", false)):
		motion *= 1.28
	var gain := distance_factor * motion
	if firing:
		gain += 1.25 * (1.0 - t * 0.5)
	gain *= clampf(float(profile.get("perception_gain", 1.0)), 0.25, 3.0)
	gain *= float(difficulty_profile(is_hard).get("awareness_gain", 1.0))
	return maxf(0.0, gain)


static func hearing_radius(profile: Dictionary, player_sprinting: bool, player_moving: bool, player_firing: bool) -> float:
	var hearing := maxf(4.0, float(profile.get("hearing_range", 42.0)))
	if player_firing:
		return hearing * 1.55
	if player_sprinting:
		return hearing * 0.36
	if player_moving:
		return hearing * 0.16
	return hearing * 0.08


static func discovery_cue(state: String, awareness: float) -> String:
	if state == STATE_ALERT or state == STATE_ENGAGE or state == STATE_REGROUP:
		return "!"
	if state == STATE_SUSPICIOUS or state == STATE_SEARCH:
		if awareness >= IDENTIFIED_THRESHOLD * 0.5:
			return "?"
	return ""


static func discovery_tier(state: String, awareness: float) -> String:
	if state == STATE_DEAD:
		return "dead"
	if state == STATE_ENGAGE or state == STATE_REGROUP:
		return "engaged"
	if state == STATE_ALERT:
		return "identified"
	if state == STATE_SEARCH:
		return "searching"
	if state == STATE_SUSPICIOUS or awareness >= SUSPICIOUS_THRESHOLD:
		return "suspicious"
	return "unseen"


static func discovery_step(
	state: Dictionary,
	sample: Dictionary,
	profile: Dictionary,
	delta: float
) -> Dictionary:
	var current := str(state.get("state", STATE_PATROL))
	if not VALID_STATES.has(current):
		current = STATE_PATROL
	var alive := bool(state.get("alive", true))
	var awareness := clampf(float(state.get("awareness", 0.0)), 0.0, 1.0)
	var state_time := maxf(0.0, float(state.get("state_time", 0.0)))
	var lost_time := maxf(0.0, float(state.get("lost_time", 0.0)))
	var last_seen: Vector3 = state.get("last_seen_pos", sample.get("player_pos", Vector3.ZERO))
	var stimulus: Vector3 = state.get("stimulus_pos", last_seen)
	var dt := maxf(0.0, delta)
	var role := str(profile.get("role", ROLE_INFANTRY))
	var hard := bool(sample.get("is_hard", false))
	var suppressed := bool(state.get("suppressed", false)) or bool(sample.get("suppressed", false))
	var previous_state := current
	if not alive or current == STATE_DEAD:
		return {
			"state": STATE_DEAD,
			"awareness": 0.0,
			"state_time": 0.0,
			"lost_time": 0.0,
			"visible": false,
			"suppressed": false,
			"tier": "dead",
			"cue": "",
			"last_seen_pos": last_seen,
			"stimulus_pos": stimulus,
			"entered_alert": false,
			"entered_engage": false,
			"entered_search": false,
			"entered_suspicious": false,
			"lost_contact": false,
		}
	var player_pos: Vector3 = sample.get("player_pos", last_seen)
	var dist := maxf(0.0, float(sample.get("distance", 999.0)))
	var vision := maxf(1.0, float(profile.get("vision_range", 40.0)))
	var in_fov := bool(sample.get("in_fov", true))
	var has_los := bool(sample.get("has_los", false))
	var firing := bool(sample.get("player_firing", false))
	var visible := false
	if has_los and dist <= vision:
		if in_fov or dist <= NEAR_AWARENESS_RADIUS:
			visible = true
		elif firing and dist <= vision * 0.75:
			visible = true
	var noise_gain := 0.0
	var noise_stimulus: Variant = sample.get("noise_pos", null)
	if typeof(noise_stimulus) == TYPE_VECTOR3:
		var noise_pos: Vector3 = noise_stimulus
		noise_gain = maxf(0.0, float(sample.get("noise_gain", 0.0)))
		if noise_gain > 0.0:
			stimulus = noise_pos
	if suppressed:
		awareness = maxf(0.0, awareness - ALERT_DECAY_PER_SECOND * SUPPRESSION_DECAY_FACTOR * dt)
		if current != STATE_REGROUP:
			previous_state = current
			current = STATE_REGROUP
			state_time = 0.0
		else:
			state_time += dt
		lost_time += dt
	else:
		if visible:
			var gain := awareness_signal(sample, profile, hard)
			awareness = clampf(awareness + gain * dt, 0.0, 1.0)
			lost_time = 0.0
			last_seen = player_pos
			stimulus = player_pos
		else:
			var decay := SUSPICIOUS_DECAY_PER_SECOND
			if current == STATE_ALERT or current == STATE_ENGAGE or current == STATE_REGROUP:
				decay = ALERT_DECAY_PER_SECOND
			awareness = clampf(awareness - decay * dt, 0.0, 1.0)
			lost_time += dt
		if noise_gain > 0.0 and not visible:
			awareness = clampf(awareness + noise_gain * dt, 0.0, 1.0)
		current = _discovery_transition(
			current, visible, awareness, state_time, lost_time, dt, role, hard
		)
		if current != previous_state:
			state_time = 0.0
		else:
			state_time += dt
		if current == STATE_ALERT and visible:
			if awareness >= IDENTIFIED_THRESHOLD and state_time >= alert_reaction_seconds(role, hard):
				current = STATE_ENGAGE
				state_time = 0.0
	var entered_search := current == STATE_SEARCH and previous_state != STATE_SEARCH
	var lost_contact := entered_search and (previous_state == STATE_ALERT or previous_state == STATE_ENGAGE)
	return {
		"state": current,
		"awareness": awareness,
		"state_time": state_time,
		"lost_time": lost_time,
		"visible": visible,
		"suppressed": suppressed,
		"tier": discovery_tier(current, awareness),
		"cue": discovery_cue(current, awareness),
		"last_seen_pos": last_seen,
		"stimulus_pos": stimulus,
		"entered_alert": current == STATE_ALERT and previous_state != STATE_ALERT,
		"entered_engage": current == STATE_ENGAGE and previous_state != STATE_ENGAGE,
		"entered_search": entered_search,
		"entered_suspicious": current == STATE_SUSPICIOUS and previous_state != STATE_SUSPICIOUS,
		"lost_contact": lost_contact,
	}


static func _discovery_transition(
	current: String,
	visible: bool,
	awareness: float,
	state_time: float,
	lost_time: float,
	_dt: float,
	_role: String,
	_hard: bool
) -> String:
	if visible:
		match current:
			STATE_PATROL, STATE_SUSPICIOUS, STATE_SEARCH, STATE_REGROUP:
				if awareness >= IDENTIFIED_THRESHOLD:
					return STATE_ALERT
				if awareness >= SUSPICIOUS_THRESHOLD:
					return STATE_SUSPICIOUS
				return STATE_PATROL
			STATE_ALERT:
				if awareness < SUSPICIOUS_THRESHOLD:
					return STATE_SEARCH
				return STATE_ALERT
			STATE_ENGAGE:
				if awareness < SUSPICIOUS_THRESHOLD:
					return STATE_SEARCH
				return STATE_ENGAGE
			_:
				return current
	match current:
		STATE_PATROL:
			if awareness >= SUSPICIOUS_THRESHOLD:
				return STATE_SUSPICIOUS
			return STATE_PATROL
		STATE_SUSPICIOUS:
			if awareness <= 0.01 or state_time >= INVESTIGATE_SECONDS:
				return STATE_PATROL
			return STATE_SUSPICIOUS
		STATE_ALERT:
			if awareness < IDENTIFIED_THRESHOLD or lost_time >= CONTACT_LOSS_GRACE:
				return STATE_SEARCH
			return STATE_ALERT
		STATE_ENGAGE:
			if awareness < IDENTIFIED_THRESHOLD or lost_time >= CONTACT_LOSS_GRACE:
				return STATE_SEARCH
			return STATE_ENGAGE
		STATE_SEARCH:
			if state_time >= SEARCH_LOST_SECONDS:
				return STATE_PATROL
			return STATE_SEARCH
		STATE_REGROUP:
			if awareness >= SUSPICIOUS_THRESHOLD:
				return STATE_SEARCH
			return STATE_PATROL
		_:
			return current


static func shared_awareness(observer_awareness: float, is_leader: bool, is_hard: bool = false) -> float:
	var mult := 1.12 if is_leader else 0.78
	if is_hard:
		mult *= 1.10
	return clampf(maxf(0.0, observer_awareness) * mult, 0.0, 1.0)


static func build_squads(units: Array, squad_size: int = SQUAD_DEFAULT_SIZE) -> Array:
	var entries: Array = []
	for raw in units:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var unit: Dictionary = raw
		var raw_pos: Variant = unit.get("pos", Vector3.ZERO)
		if typeof(raw_pos) != TYPE_VECTOR3:
			continue
		var pos: Vector3 = raw_pos
		var enemy_id := str(unit.get("id", "german_soldier"))
		var role := str(unit.get("ai_role", unit.get("role", ROLE_INFANTRY)))
		if not VALID_ROLES.has(role):
			role = role_for(enemy_id, unit)
		var squad_role := str(unit.get("squad_role", ""))
		if not VALID_SQUAD_ROLES.has(squad_role):
			squad_role = squad_role_for(enemy_id, {"ai_role": role})
		entries.append({
			"index": int(unit.get("index", -1)),
			"pos": Vector3(pos.x, 0.0, pos.z),
			"role": role,
			"squad_role": squad_role,
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("index", 0)) < int(b.get("index", 0))
	)
	var count := entries.size()
	if count <= 0:
		return []
	var clamped_size := clampi(squad_size, SQUAD_MIN_SIZE, SQUAD_MAX_SIZE)
	var team_count := maxi(1, int(ceil(float(count) / float(clamped_size))))
	var base_size := count / team_count
	var extra := count % team_count
	var remaining: Array[int] = []
	for i in range(count):
		remaining.append(i)
	var teams: Array = []
	for team_idx in range(team_count):
		var target_size := base_size + (1 if team_idx < extra else 0)
		var member_rows: Array[int] = []
		if remaining.is_empty():
			break
		var seed_row: int = remaining[0]
		remaining.remove_at(0)
		member_rows.append(seed_row)
		while member_rows.size() < target_size and not remaining.is_empty():
			var centroid := Vector3.ZERO
			for row in member_rows:
				var row_pos: Vector3 = entries[row]["pos"]
				centroid += row_pos
			centroid /= float(member_rows.size())
			var best_pos := 0
			var best_dist := 1.0e20
			for ri in range(remaining.size()):
				var row: int = remaining[ri]
				var p: Vector3 = entries[row]["pos"]
				var d := Vector2(p.x - centroid.x, p.z - centroid.z).length()
				if d < best_dist - 1.0e-6:
					best_dist = d
					best_pos = ri
			member_rows.append(remaining[best_pos])
			remaining.remove_at(best_pos)
		var member_indices: Array[int] = []
		var center := Vector3.ZERO
		var leader_index := -1
		for row in member_rows:
			var e: Dictionary = entries[row]
			var idx := int(e.get("index", -1))
			member_indices.append(idx)
			var entry_pos: Vector3 = e.get("pos", Vector3.ZERO)
			center += entry_pos
			var sr := str(e.get("squad_role", SQUAD_ROLE_ASSAULT))
			var role := str(e.get("role", ROLE_INFANTRY))
			if leader_index < 0 and (sr == SQUAD_ROLE_LEADER or role == ROLE_LEADER):
				leader_index = idx
		member_indices.sort()
		center /= float(maxi(1, member_rows.size()))
		if leader_index < 0 and not member_indices.is_empty():
			leader_index = member_indices[0]
		teams.append({
			"id": team_idx,
			"leader": leader_index,
			"members": member_indices,
			"center": center,
		})
	return teams


static func share_targets(
	member_indices: Array,
	observer_index: int,
	observer_pos: Vector3,
	ally_positions: Dictionary,
	radius: float = CONTACT_SHARE_RADIUS
) -> Array[int]:
	var out: Array[int] = []
	var max_dist := maxf(0.1, radius)
	for raw in member_indices:
		var idx := int(raw)
		if idx == observer_index or not ally_positions.has(idx):
			continue
		var raw_pos: Variant = ally_positions[idx]
		if typeof(raw_pos) != TYPE_VECTOR3:
			continue
		var p: Vector3 = raw_pos
		if Vector2(p.x - observer_pos.x, p.z - observer_pos.z).length() <= max_dist:
			out.append(idx)
	out.sort()
	return out


static func squad_tactic_assignments(
	members: Array,
	threat_pos: Vector3,
	is_hard: bool = false,
	phase: int = 0
) -> Dictionary:
	var alive: Array = []
	for raw in members:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = raw
		if not bool(m.get("alive", true)):
			continue
		var raw_pos: Variant = m.get("pos", Vector3.ZERO)
		if typeof(raw_pos) != TYPE_VECTOR3:
			continue
		var pos: Vector3 = raw_pos
		alive.append({
			"index": int(m.get("index", -1)),
			"pos": Vector3(pos.x, 0.0, pos.z),
			"role": str(m.get("role", m.get("ai_role", ROLE_INFANTRY))),
			"squad_role": str(m.get("squad_role", SQUAD_ROLE_ASSAULT)),
			"health_ratio": clampf(float(m.get("health_ratio", 1.0)), 0.0, 1.0),
			"suppressed": bool(m.get("suppressed", false)),
		})
	alive.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("index", 0)) < int(b.get("index", 0))
	)
	var orders: Dictionary = {}
	if alive.is_empty():
		return orders
	var leader_index := -1
	for row in alive:
		var m: Dictionary = row
		if leader_index < 0 and (str(m.get("squad_role", "")) == SQUAD_ROLE_LEADER or str(m.get("role", "")) == ROLE_LEADER):
			leader_index = int(m.get("index", -1))
	if leader_index < 0:
		leader_index = int((alive[0] as Dictionary).get("index", -1))
	var fracture := false
	for row in alive:
		var m: Dictionary = row
		if bool(m.get("suppressed", false)) or float(m.get("health_ratio", 1.0)) < REGROUP_HEALTH_RATIO:
			fracture = true
			break
	var assault_rows: Array = []
	for row in alive:
		var m: Dictionary = row
		var is_support := str(m.get("squad_role", "")) == SQUAD_ROLE_SUPPORT or str(m.get("role", "")) == ROLE_GUNNER
		if is_support:
			if fracture:
				orders[int(m.get("index", -1))] = {
					"tactic": TACTIC_SUPPRESS,
					"slot": "base_of_fire",
					"flank_side": 0.0,
					"overwatch": true,
					"fire_support": true,
				}
			else:
				orders[int(m.get("index", -1))] = {
					"tactic": TACTIC_SUPPRESS,
					"slot": "base_of_fire",
					"flank_side": 0.0,
					"overwatch": true,
					"fire_support": true,
				}
		else:
			assault_rows.append(m)
	# A team whose only surviving members are support still gets a fallback order.
	if assault_rows.is_empty() and orders.is_empty():
		var only: Dictionary = alive[0]
		orders[int(only.get("index", -1))] = {
			"tactic": TACTIC_HOLD,
			"slot": "base_of_fire",
			"flank_side": 0.0,
			"overwatch": true,
			"fire_support": false,
		}
	var move_phase := absi(phase) % 2
	var element_by_index: Dictionary = {}
	var moving_element := "a" if move_phase == 0 else "b"
	for rank in range(assault_rows.size()):
		var m: Dictionary = assault_rows[rank]
		var idx := int(m.get("index", -1))
		if fracture:
			var low := float(m.get("health_ratio", 1.0)) < REGROUP_HEALTH_RATIO or bool(m.get("suppressed", false))
			orders[idx] = {
				"tactic": TACTIC_WITHDRAW if low else TACTIC_OVERWATCH,
				"slot": "regroup",
				"flank_side": 0.0,
				"overwatch": not low,
				"fire_support": false,
			}
			continue
		var element := "a" if rank % 2 == 0 else "b"
		element_by_index[idx] = {"element": element, "rank": rank}
		if assault_rows.size() <= 1:
			element = "a"
			moving_element = "a"
			element_by_index[idx] = {"element": element, "rank": rank}
		var side := -1.0 if rank % 2 == 0 else 1.0
		if element != moving_element:
			orders[idx] = {
				"tactic": TACTIC_OVERWATCH,
				"slot": "overwatch_" + element,
				"flank_side": side,
				"overwatch": true,
				"fire_support": false,
			}
			continue
		var is_leader := idx == leader_index
		var hard_profile := difficulty_profile(is_hard)
		if is_leader and not bool(hard_profile.get("lead_flanks", false)) and assault_rows.size() > 1:
			orders[idx] = {
				"tactic": TACTIC_ADVANCE,
				"slot": "advance_" + element,
				"flank_side": 0.0,
				"overwatch": false,
				"fire_support": false,
			}
		elif side < 0.0:
			orders[idx] = {
				"tactic": TACTIC_FLANK_LEFT,
				"slot": "bounding_" + element,
				"flank_side": -1.0,
				"overwatch": false,
				"fire_support": false,
			}
		else:
			orders[idx] = {
				"tactic": TACTIC_FLANK_RIGHT,
				"slot": "bounding_" + element,
				"flank_side": 1.0,
				"overwatch": false,
				"fire_support": false,
			}
	return orders


static func flank_direction(dir_to_threat: Vector3, flank_side: float, angle_degrees: float) -> Vector3:
	var flat := Vector3(dir_to_threat.x, 0.0, dir_to_threat.z)
	if flat.length() < 0.001:
		return Vector3.ZERO
	flat = flat.normalized()
	var right := Vector3(-flat.z, 0.0, flat.x)
	var sign_value := 1.0 if flank_side >= 0.0 else -1.0
	var angle := deg_to_rad(clampf(angle_degrees, 0.0, 120.0)) * sign_value
	return (flat * cos(angle) + right * sin(angle)).normalized()


static func steer_horizontal(
	current_velocity: Vector3,
	desired_velocity: Vector3,
	delta: float,
	accel: float = 7.5,
	decel: float = 10.5
) -> Vector3:
	var dt := maxf(0.0, delta)
	var current := Vector3(current_velocity.x, 0.0, current_velocity.z)
	var desired := Vector3(desired_velocity.x, 0.0, desired_velocity.z)
	if current.length_squared() < 0.000001 and desired.length_squared() < 0.000001:
		return Vector3.ZERO
	var rate := maxf(0.0, decel)
	if desired.length_squared() > 0.000001 and desired.length() >= current.length() - 0.001:
		rate = maxf(0.0, accel)
	elif desired.length_squared() > 0.000001:
		rate = maxf(0.0, decel)
	return current.move_toward(desired, rate * dt)


static func turn_yaw(current_yaw: float, target_yaw: float, delta: float, max_turn_rate: float = 3.4) -> float:
	var dt := maxf(0.0, delta)
	var diff := wrapf(target_yaw - current_yaw, -PI, PI)
	var max_step := maxf(0.0, max_turn_rate) * dt
	return current_yaw + clampf(diff, -max_step, max_step)


static func settle_ground_y(
	current_y: float,
	ground_y: float,
	delta: float,
	max_speed: float = 14.0
) -> float:
	return move_toward(current_y, ground_y, maxf(0.0, max_speed) * maxf(0.0, delta))


static func separation_velocity(
	index: int,
	pos: Vector3,
	neighbors: Array,
	min_spacing: float = 1.5,
	strength: float = 2.2
) -> Vector3:
	var out := Vector3.ZERO
	var spacing := maxf(0.1, min_spacing)
	var push := maxf(0.0, strength)
	for raw in neighbors:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var other: Dictionary = raw
		var other_index := int(other.get("index", -1))
		if other_index == index:
			continue
		var raw_pos: Variant = other.get("pos", null)
		if typeof(raw_pos) != TYPE_VECTOR3:
			continue
		var p: Vector3 = raw_pos
		var delta := Vector3(pos.x - p.x, 0.0, pos.z - p.z)
		var dist := delta.length()
		if dist < 0.001:
			var angle := float((index * 37 + other_index * 17) % 360) * PI / 180.0
			out += Vector3(cos(angle), 0.0, sin(angle)) * push
		elif dist < spacing:
			out += (delta / dist) * (1.0 - dist / spacing) * push
	return out


static func obstacle_slide_direction(desired_dir: Vector3, normal: Vector3) -> Vector3:
	var flat := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if flat.length() < 0.001:
		return Vector3.ZERO
	flat = flat.normalized()
	var flat_normal := Vector3(normal.x, 0.0, normal.z)
	if flat_normal.length() < 0.001:
		return flat
	flat_normal = flat_normal.normalized()
	var slide := flat - flat_normal * flat.dot(flat_normal)
	if slide.length() < 0.05:
		return Vector3.ZERO
	return slide.normalized()


static func stride_speed_blend(current_speed: float, target_speed: float, delta: float, rate: float = 6.0) -> float:
	return move_toward(maxf(0.0, current_speed), maxf(0.0, target_speed), maxf(0.0, rate) * maxf(0.0, delta))
