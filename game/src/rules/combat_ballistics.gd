class_name CombatBallistics
extends RefCounted

## Pure deterministic combat ballistics: recoil, spread, hit zones and damage.

const HEADSHOT_MULTIPLIER: float = 2.75
const TORSO_MULTIPLIER: float = 1.0
const ARM_MULTIPLIER: float = 0.70
const LEG_MULTIPLIER: float = 0.65
const HEAD_ARMOR_FACTOR: float = 0.5
const ARMOR_REDUCTION_PER_POINT: float = 0.25
const ADS_RECOIL_VERTICAL_SCALE: float = 0.72
const ADS_RECOIL_HORIZONTAL_SCALE: float = 0.80
const RECOIL_GROWTH_CAP: float = 1.6
const RECOIL_PATTERN: Array[float] = [0.35, -0.45, 0.55, -0.45]
const CROUCH_SPREAD_SCALE: float = 0.80
const RECOIL_SNAP_EPSILON: float = 0.001
const DEFAULT_BULLET_SPEED: float = 600.0
const DEFAULT_BULLET_GRAVITY: float = 9.81
const DEFAULT_BULLET_DRAG: float = 0.0
const DEFAULT_PROJECTILE_LIFETIME: float = 1.2
const DEFAULT_PROJECTILE_RANGE: float = 360.0
const PROJECTILE_EPSILON: float = 1.0e-9
const GROUND_HIT_ITERATIONS: int = 24
const FIRE_MODE_SINGLE: String = "single"
const FIRE_MODE_BURST: String = "burst"
const FIRE_MODE_AUTO: String = "auto"
const VALID_FIRE_MODES: Array[String] = [FIRE_MODE_SINGLE, FIRE_MODE_BURST, FIRE_MODE_AUTO]
const DEFAULT_RESERVE_MAGAZINES: int = 3
const DEFAULT_BURST_ROUNDS: int = 3

const ZONE_MULTIPLIERS := {
	"head": HEADSHOT_MULTIPLIER,
	"torso": TORSO_MULTIPLIER,
	"arm": ARM_MULTIPLIER,
	"leg": LEG_MULTIPLIER,
}
const ZONE_PRIORITY := {"head": 4, "torso": 3, "arm": 2, "leg": 1}
const VALID_ZONES: Array[String] = ["head", "torso", "arm", "leg"]

const WEAPON_PARAM_DEFAULTS := {
	"recoil": 0.3,
	"recoil_vertical": 1.5,
	"recoil_horizontal": 0.5,
	"recoil_horizontal_bias": 0.0,
	"recoil_recovery": 9.0,
	"recoil_growth": 0.08,
	"spread_hip": 1.0,
	"spread_ads": 0.2,
	"spread_move": 0.8,
	"spread_bloom": 0.4,
	"spread_max": 3.0,
	"spread_recovery": 4.0,
	"falloff_start": 30.0,
	"falloff_min": 0.6,
	"pellet_count": 1,
	"automatic": false,
	"burst_rounds": DEFAULT_BURST_ROUNDS,
	"bullet_speed": DEFAULT_BULLET_SPEED,
	"bullet_gravity": DEFAULT_BULLET_GRAVITY,
	"bullet_drag": DEFAULT_BULLET_DRAG,
	"projectile_lifetime": DEFAULT_PROJECTILE_LIFETIME,
	"projectile_range": DEFAULT_PROJECTILE_RANGE,
}

const HITBOX_SHAPES := [
	{"name": "head", "zone": "head", "kind": "sphere", "center": Vector3(0.0, 0.72, 0.0), "radius": 0.16},
	{"name": "torso", "zone": "torso", "kind": "box", "center": Vector3(0.0, 0.25, 0.0), "half": Vector3(0.24, 0.32, 0.15)},
	{"name": "arm_l", "zone": "arm", "kind": "box", "center": Vector3(-0.33, 0.23, 0.0), "half": Vector3(0.09, 0.26, 0.10)},
	{"name": "arm_r", "zone": "arm", "kind": "box", "center": Vector3(0.33, 0.23, 0.0), "half": Vector3(0.09, 0.26, 0.10)},
	{"name": "leg_l", "zone": "leg", "kind": "box", "center": Vector3(-0.13, -0.42, 0.0), "half": Vector3(0.11, 0.30, 0.12)},
	{"name": "leg_r", "zone": "leg", "kind": "box", "center": Vector3(0.13, -0.42, 0.0), "half": Vector3(0.11, 0.30, 0.12)},
]


static func weapon_params(config: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"id": str(config.get("id", config.get("weapon_id", "rifle"))),
		"range": float(config.get("range", 80.0)),
		"fire_rate": float(config.get("fire_rate", 0.25)),
		"reload_time": float(config.get("reload_time", 1.5)),
		"magazine_size": int(config.get("magazine_size", 8)),
		"reserve_ammo": int(config.get("reserve_ammo", int(config.get("magazine_size", 8)) * DEFAULT_RESERVE_MAGAZINES)),
		"damage_min": int(config.get("damage_min", 20)),
		"damage_max": int(config.get("damage_max", 30)),
	}
	for key in WEAPON_PARAM_DEFAULTS.keys():
		var default_value: Variant = WEAPON_PARAM_DEFAULTS[key]
		var value: Variant = config.get(key, default_value)
		if key in ["pellet_count", "magazine_size", "burst_rounds"]:
			out[key] = maxi(1, int(value))
		elif key == "automatic":
			out[key] = bool(value)
		else:
			out[key] = float(value)
	return out


static func weapon_fire_modes(config: Dictionary) -> Array[String]:
	var modes: Array[String] = []
	var raw: Variant = config.get("fire_modes", null)
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			var mode := str(item)
			if VALID_FIRE_MODES.has(mode) and not modes.has(mode):
				modes.append(mode)
	if modes.is_empty():
		modes.append(FIRE_MODE_AUTO if bool(config.get("automatic", false)) else FIRE_MODE_SINGLE)
	return modes


static func reload_result(ammo_in_mag: int, magazine_size: int, reserve_ammo: int) -> Dictionary:
	var mag := maxi(1, magazine_size)
	var current := clampi(ammo_in_mag, 0, mag)
	var reserve := maxi(0, reserve_ammo)
	var needed := mag - current
	var loaded := mini(needed, reserve)
	return {
		"ammo_in_mag": current + loaded,
		"reserve_ammo": reserve - loaded,
		"loaded": loaded,
	}


static func clamp_value(value: float, low: float, high: float) -> float:
	return maxf(low, minf(high, value))


static func zone_multiplier(zone: String) -> float:
	return float(ZONE_MULTIPLIERS.get(zone, TORSO_MULTIPLIER))


static func is_valid_zone(zone: String) -> bool:
	return ZONE_MULTIPLIERS.has(zone)


static func zone_priority(zone: String) -> int:
	return int(ZONE_PRIORITY.get(zone, 0))


static func zone_center_local(zone: String) -> Vector3:
	if zone == "head":
		return Vector3(0.0, 0.72, 0.0)
	if zone == "torso":
		return Vector3(0.0, 0.25, 0.0)
	if zone == "arm":
		return Vector3(0.0, 0.23, 0.0)
	if zone == "leg":
		return Vector3(0.0, -0.42, 0.0)
	return Vector3(0.0, 0.25, 0.0)


static func recoil_impulse(
	recoil_vertical: float,
	recoil_horizontal: float,
	recoil_growth: float,
	shot_index: int,
	aim_blend: float,
	horizontal_roll: float,
	horizontal_bias: float = 0.0
) -> Dictionary:
	var index: int = maxi(0, shot_index)
	var growth: float = maxf(0.0, recoil_growth)
	var sustained: float = minf(1.0 + float(index) * growth, RECOIL_GROWTH_CAP)
	var aim: float = clamp_value(aim_blend, 0.0, 1.0)
	var pattern: float = RECOIL_PATTERN[index % RECOIL_PATTERN.size()]
	var roll: float = clamp_value(horizontal_roll, -1.0, 1.0)
	var bias: float = clamp_value(horizontal_bias, -1.0, 1.0)
	var vertical_scale: float = 1.0 - aim * (1.0 - ADS_RECOIL_VERTICAL_SCALE)
	var horizontal_scale: float = 1.0 - aim * (1.0 - ADS_RECOIL_HORIZONTAL_SCALE)
	var vertical: float = recoil_vertical * sustained * vertical_scale
	var horizontal: float = recoil_horizontal * sustained * (pattern * 0.55 + roll * 0.45 + bias) * horizontal_scale
	return {"vertical": vertical, "horizontal": horizontal}


static func recover_recoil(pitch: float, yaw: float, recovery_rate: float, delta: float) -> Dictionary:
	if delta <= 0.0 or recovery_rate <= 0.0:
		return {"pitch": pitch, "yaw": yaw}
	var factor: float = exp(-maxf(0.0, recovery_rate) * delta)
	var new_pitch: float = pitch * factor
	var new_yaw: float = yaw * factor
	if absf(new_pitch) < RECOIL_SNAP_EPSILON:
		new_pitch = 0.0
	if absf(new_yaw) < RECOIL_SNAP_EPSILON:
		new_yaw = 0.0
	return {"pitch": new_pitch, "yaw": new_yaw}


static func spread_degrees(
	spread_hip: float,
	spread_ads: float,
	spread_move: float,
	aim_blend: float,
	moving: bool,
	crouched: bool,
	bloom: float
) -> float:
	var aim: float = clamp_value(aim_blend, 0.0, 1.0)
	var base: float = spread_hip + (spread_ads - spread_hip) * aim
	var move: float = spread_move * (1.0 - aim * 0.45) if moving else 0.0
	var crouch_scale: float = CROUCH_SPREAD_SCALE if crouched else 1.0
	var bloom_scale: float = 1.0 - aim * 0.25
	var total: float = (base + move) * crouch_scale + maxf(0.0, bloom) * bloom_scale
	return maxf(0.0, total)


static func distance_falloff(distance: float, falloff_start: float, weapon_range: float, falloff_min: float) -> float:
	var dist: float = maxf(0.0, distance)
	var start: float = maxf(0.0, falloff_start)
	var max_range: float = maxf(0.0, weapon_range)
	var minimum: float = clamp_value(falloff_min, 0.0, 1.0)
	if dist <= start:
		return 1.0
	if max_range <= start or dist >= max_range:
		return minimum
	var t: float = (dist - start) / (max_range - start)
	return 1.0 + (minimum - 1.0) * t


static func calculate_hit_damage(
	base_damage: int,
	zone: String,
	distance: float,
	weapon_range: float,
	falloff_start: float,
	falloff_min: float,
	armor_value: float = 0.0
) -> int:
	var base: int = maxi(1, base_damage)
	var mult: float = zone_multiplier(zone)
	var falloff: float = distance_falloff(distance, falloff_start, weapon_range, falloff_min)
	var scaled: int = int(float(base) * mult * falloff)
	if scaled < 1:
		scaled = 1
	if armor_value <= 0.0:
		return scaled
	var effective_armor: float = armor_value * (HEAD_ARMOR_FACTOR if zone == "head" else 1.0)
	var reduced: float = float(scaled) - (float(scaled) * ARMOR_REDUCTION_PER_POINT * effective_armor)
	return maxi(1, int(reduced))


static func pellet_damage(base_damage: int, pellet_count: int) -> int:
	var count: int = maxi(1, pellet_count)
	return maxi(1, int(float(maxi(1, base_damage)) / float(count)))


static func is_hit_blocked(hit_distance: float, obstruction_distance: float) -> bool:
	if obstruction_distance < 0.0:
		return false
	return hit_distance > obstruction_distance + 1.0e-6


static func _world_to_local_point(point: Vector3, target_pos: Vector3, yaw_deg: float) -> Vector3:
	var delta: Vector3 = point - target_pos
	var yaw: float = deg_to_rad(yaw_deg)
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector3(delta.x * c - delta.z * s, delta.y, delta.x * s + delta.z * c)


static func _local_to_world_point(local: Vector3, target_pos: Vector3, yaw_deg: float) -> Vector3:
	var yaw: float = deg_to_rad(yaw_deg)
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector3(local.x * c + local.z * s, local.y, -local.x * s + local.z * c) + target_pos


static func _world_to_local_dir(direction: Vector3, yaw_deg: float) -> Vector3:
	var yaw: float = deg_to_rad(yaw_deg)
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector3(direction.x * c - direction.z * s, direction.y, direction.x * s + direction.z * c)


static func _ray_sphere(origin: Vector3, direction: Vector3, center: Vector3, radius: float) -> float:
	var oc: Vector3 = origin - center
	var b: float = oc.dot(direction)
	var c: float = oc.dot(oc) - radius * radius
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var sqrt_disc: float = sqrt(disc)
	var t: float = -b - sqrt_disc
	if t < 0.0:
		t = -b + sqrt_disc
	if t < 0.0:
		return -1.0
	return t


static func _ray_box(origin: Vector3, direction: Vector3, center: Vector3, half: Vector3) -> float:
	var tmin: float = 0.0
	var tmax: float = 1.0e12
	for axis in range(3):
		var o: float = origin[axis] - center[axis]
		var d: float = direction[axis]
		var h: float = half[axis]
		if absf(d) < 1.0e-9:
			if o < -h or o > h:
				return -1.0
			continue
		var t1: float = (-h - o) / d
		var t2: float = (h - o) / d
		if t1 > t2:
			var swap: float = t1
			t1 = t2
			t2 = swap
		if t1 > tmin:
			tmin = t1
		if t2 < tmax:
			tmax = t2
		if tmin > tmax:
			return -1.0
	if tmax < 0.0:
		return -1.0
	if tmin < 0.0:
		return 0.0
	return tmin


static func locate_hit(
	origin: Vector3,
	direction: Vector3,
	target_pos: Vector3,
	target_yaw_deg: float,
	max_distance: float = 1.0e9,
	alive: bool = true
) -> Dictionary:
	if not alive:
		return {}
	var dir_world: Vector3 = direction.normalized()
	if dir_world.length() < 0.5:
		dir_world = Vector3(0.0, 0.0, -1.0)
	if max_distance < 0.0:
		return {}
	var local_origin: Vector3 = _world_to_local_point(origin, target_pos, target_yaw_deg)
	var local_dir: Vector3 = _world_to_local_dir(dir_world, target_yaw_deg)
	var best_t: float = -1.0
	var best_shape: Dictionary = {}
	for shape in HITBOX_SHAPES:
		var center: Vector3 = shape["center"]
		var t: float = -1.0
		if str(shape["kind"]) == "sphere":
			t = _ray_sphere(local_origin, local_dir, center, float(shape["radius"]))
		else:
			t = _ray_box(local_origin, local_dir, center, shape["half"])
		if t < 0.0 or t > max_distance:
			continue
		if best_t < 0.0 or t < best_t:
			best_t = t
			best_shape = shape
	if best_shape.is_empty() or best_t < 0.0:
		return {}
	var point: Vector3 = origin + dir_world * best_t
	return {
		"zone": str(best_shape["zone"]),
		"part": str(best_shape["name"]),
		"distance": best_t,
		"point": point,
		"normal": -dir_world,
	}


static func apply_spread_direction(forward: Vector3, spread_deg: float, roll_u: float, roll_v: float) -> Vector3:
	var fwd: Vector3 = forward.normalized()
	if fwd.length() < 0.5:
		fwd = Vector3(0.0, 0.0, -1.0)
	if spread_deg <= 0.0:
		return fwd
	var angle: float = deg_to_rad(spread_deg) * sqrt(clamp_value(roll_u, 0.0, 1.0))
	var roll: float = clamp_value(roll_v, 0.0, 1.0) * TAU
	var right: Vector3 = Vector3(0.0 * fwd.y - fwd.z * 1.0, fwd.z * 0.0 - fwd.x * 0.0, fwd.x * 1.0 - fwd.y * 0.0)
	if right.length() < 1.0e-6:
		right = Vector3(1.0, 0.0, 0.0)
	right = right.normalized()
	var up: Vector3 = Vector3(
		right.y * fwd.z - right.z * fwd.y,
		right.z * fwd.x - right.x * fwd.z,
		right.x * fwd.y - right.y * fwd.x
	).normalized()
	var tangent: float = tan(angle)
	var offset: Vector3 = right * (tangent * cos(roll)) + up * (tangent * sin(roll))
	var result: Vector3 = (fwd + offset).normalized()
	if result.length() < 0.5:
		return fwd
	return result


static func apply_spread(forward: Vector3, spread_deg: float, rng: RandomNumberGenerator) -> Vector3:
	if rng == null or spread_deg <= 0.0:
		return forward.normalized()
	return apply_spread_direction(forward, spread_deg, rng.randf(), rng.randf())


static func locate_hit_segment(start: Vector3, end: Vector3, target_pos: Vector3, target_yaw_deg: float, alive: bool = true) -> Dictionary:
	if not alive:
		return {}
	var segment: Vector3 = end - start
	var length: float = segment.length()
	if length <= PROJECTILE_EPSILON:
		return {}
	return locate_hit(start, segment / length, target_pos, target_yaw_deg, length, alive)


static func initial_projectile_velocity(direction: Vector3, speed: float) -> Vector3:
	var fwd: Vector3 = direction.normalized()
	if fwd.length() < 0.5:
		fwd = Vector3(0.0, 0.0, -1.0)
	return fwd * maxf(0.0, speed)


static func advance_projectile(
	position: Vector3,
	velocity: Vector3,
	delta: float,
	gravity: float = DEFAULT_BULLET_GRAVITY,
	drag: float = DEFAULT_BULLET_DRAG
) -> Dictionary:
	var dt: float = maxf(0.0, delta)
	var g: float = maxf(0.0, gravity)
	var k: float = maxf(0.0, drag)
	if dt <= 0.0:
		return {"position": position, "velocity": velocity}
	var ay: float = -g
	if k <= PROJECTILE_EPSILON:
		var half_dt2: float = 0.5 * dt * dt
		var new_pos_flat: Vector3 = Vector3(position.x + velocity.x * dt, position.y + velocity.y * dt + ay * half_dt2, position.z + velocity.z * dt)
		var new_vel_flat: Vector3 = Vector3(velocity.x, velocity.y + ay * dt, velocity.z)
		return {"position": new_pos_flat, "velocity": new_vel_flat}
	var decay: float = exp(-k * dt)
	var factor: float = (1.0 - decay) / k
	var pos_factor: float = (dt - factor) / k
	var new_pos: Vector3 = Vector3(
		position.x + velocity.x * factor,
		position.y + velocity.y * factor + ay * pos_factor,
		position.z + velocity.z * factor
	)
	var new_vel: Vector3 = Vector3(velocity.x * decay, velocity.y * decay + ay * factor, velocity.z * decay)
	return {"position": new_pos, "velocity": new_vel}


static func projectile_reach_time(distance: float, speed: float, drag: float = DEFAULT_BULLET_DRAG) -> Variant:
	var dist: float = maxf(0.0, distance)
	var v: float = maxf(0.0, speed)
	var k: float = maxf(0.0, drag)
	if v <= PROJECTILE_EPSILON:
		if dist <= 0.0:
			return 0.0
		return null
	if dist <= 0.0:
		return 0.0
	if k <= PROJECTILE_EPSILON:
		return dist / v
	var ratio: float = dist * k / v
	if ratio >= 1.0:
		return null
	return -log(1.0 - ratio) / k


static func projectile_drop_at_distance(
	distance: float,
	speed: float,
	gravity: float = DEFAULT_BULLET_GRAVITY,
	drag: float = DEFAULT_BULLET_DRAG
) -> Variant:
	var flight: Variant = projectile_reach_time(distance, speed, drag)
	if flight == null:
		return null
	var t: float = float(flight)
	var g: float = maxf(0.0, gravity)
	var k: float = maxf(0.0, drag)
	if k <= PROJECTILE_EPSILON:
		return 0.5 * g * t * t
	var factor: float = (1.0 - exp(-k * t)) / k
	return g * (t - factor) / k


static func simulate_projectile(
	origin: Vector3,
	direction: Vector3,
	speed: float,
	gravity: float = DEFAULT_BULLET_GRAVITY,
	drag: float = DEFAULT_BULLET_DRAG,
	delta: float = 0.05,
	max_time: float = 2.0,
	max_range: float = 1000.0,
	ground_y: Variant = null
) -> Dictionary:
	var pos: Vector3 = origin
	var vel: Vector3 = initial_projectile_velocity(direction, speed)
	var samples: Array[Vector3] = [pos]
	var times: Array[float] = [0.0]
	var t: float = 0.0
	var travelled: float = 0.0
	var hit_ground: bool = false
	var step_dt: float = maxf(1.0e-4, delta)
	var limit_t: float = maxf(0.0, max_time)
	var limit_r: float = maxf(0.0, max_range)
	var has_ground: bool = ground_y != null
	var ground: float = float(ground_y) if has_ground else 0.0
	while t < limit_t - PROJECTILE_EPSILON and travelled < limit_r - PROJECTILE_EPSILON:
		var dt: float = minf(step_dt, limit_t - t)
		var nxt: Dictionary = advance_projectile(pos, vel, dt, gravity, drag)
		var new_pos: Vector3 = nxt["position"]
		var new_vel: Vector3 = nxt["velocity"]
		var seg_len: float = (new_pos - pos).length()
		if seg_len <= PROJECTILE_EPSILON:
			break
		var end_dt: float = dt
		var hit_ground_step: bool = false
		if has_ground and new_pos.y <= ground:
			var lo: float = 0.0
			var hi: float = dt
			for _i in range(GROUND_HIT_ITERATIONS):
				var mid: float = 0.5 * (lo + hi)
				var mid_pos: Vector3 = advance_projectile(pos, vel, mid, gravity, drag)["position"]
				if mid_pos.y <= ground:
					hi = mid
				else:
					lo = mid
			var grounded: Dictionary = advance_projectile(pos, vel, hi, gravity, drag)
			var hit_pos: Vector3 = grounded["position"]
			if hit_pos.y > ground:
				hit_pos = Vector3(hit_pos.x, ground, hit_pos.z)
			end_dt = hi
			new_pos = hit_pos
			new_vel = grounded["velocity"]
			seg_len = (new_pos - pos).length()
			hit_ground_step = true
		var remaining: float = limit_r - travelled
		var hit_range_step: bool = false
		if seg_len >= remaining:
			var frac: float = clamp_value(remaining / seg_len, 0.0, 1.0)
			if frac < 1.0 - PROJECTILE_EPSILON:
				var clipped: Dictionary = advance_projectile(pos, vel, end_dt * frac, gravity, drag)
				new_pos = clipped["position"]
				new_vel = clipped["velocity"]
				end_dt *= frac
				seg_len = remaining
				hit_ground_step = false
			hit_range_step = true
			seg_len = minf(seg_len, remaining)
		pos = new_pos
		vel = new_vel
		t += end_dt
		travelled = minf(limit_r, travelled + seg_len)
		samples.append(pos)
		times.append(t)
		if hit_ground_step:
			hit_ground = true
			break
		if hit_range_step:
			break
	return {
		"samples": samples,
		"times": times,
		"end_position": pos,
		"end_velocity": vel,
		"flight_time": t,
		"distance": travelled,
		"hit_ground": hit_ground,
	}
