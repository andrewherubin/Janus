class_name WW1BallisticsRules
extends RefCounted

## Deterministic pure WW1 projectile ballistics mirrored in Python
## (game/src/core/ww1_ballistics.py). Simplified physics: constant gravity plus
## linear exponential drag (drag_per_second is a 1/s velocity decay), no wind,
## no Coriolis/spin drift, no air-density variation, no ricochet, bore-aligned
## aim (zero_range_m = 0). Closed-form per-substep integration with bounded
## straight-line travel for swept collision queries.

const DEFAULT_GRAVITY_MPS2: float = 9.81
const DEFAULT_DRAG_PER_S: float = 0.35
const DEFAULT_MUZZLE_VELOCITY_MPS: float = 744.0
const DEFAULT_LIFETIME_S: float = 1.5
const DEFAULT_RANGE_M: float = 760.0
const DEFAULT_ZERO_RANGE_M: float = 0.0
const MAX_SUBSTEP_TRAVEL_M: float = 6.0
const MAX_SUBSTEPS: int = 12
const PROJECTILE_EPSILON: float = 1.0e-9

const WEAPON_BALLISTICS := {
	"smle_no1_mk3": {
		"muzzle_velocity_mps": 744.0, "gravity_mps2": 9.81, "drag_per_second": 0.35,
		"projectile_lifetime_s": 1.5, "projectile_range_m": 760.0, "zero_range_m": 0.0,
	},
	"gewehr_98": {
		"muzzle_velocity_mps": 878.0, "gravity_mps2": 9.81, "drag_per_second": 0.33,
		"projectile_lifetime_s": 1.5, "projectile_range_m": 800.0, "zero_range_m": 0.0,
	},
	"webley_mk6": {
		"muzzle_velocity_mps": 195.0, "gravity_mps2": 9.81, "drag_per_second": 0.55,
		"projectile_lifetime_s": 0.8, "projectile_range_m": 90.0, "zero_range_m": 0.0,
	},
	"luger_p08": {
		"muzzle_velocity_mps": 350.0, "gravity_mps2": 9.81, "drag_per_second": 0.50,
		"projectile_lifetime_s": 0.9, "projectile_range_m": 120.0, "zero_range_m": 0.0,
	},
	"lewis_gun": {
		"muzzle_velocity_mps": 744.0, "gravity_mps2": 9.81, "drag_per_second": 0.38,
		"projectile_lifetime_s": 1.3, "projectile_range_m": 600.0, "zero_range_m": 0.0,
	},
	"mg08_15": {
		"muzzle_velocity_mps": 878.0, "gravity_mps2": 9.81, "drag_per_second": 0.37,
		"projectile_lifetime_s": 1.35, "projectile_range_m": 640.0, "zero_range_m": 0.0,
	},
}

const DEFAULT_PROFILE := {
	"muzzle_velocity_mps": DEFAULT_MUZZLE_VELOCITY_MPS,
	"gravity_mps2": DEFAULT_GRAVITY_MPS2,
	"drag_per_second": DEFAULT_DRAG_PER_S,
	"projectile_lifetime_s": DEFAULT_LIFETIME_S,
	"projectile_range_m": DEFAULT_RANGE_M,
	"zero_range_m": DEFAULT_ZERO_RANGE_M,
}


static func weapon_ballistics(weapon_id: String) -> Dictionary:
	var out: Dictionary = (WEAPON_BALLISTICS.get(weapon_id, DEFAULT_PROFILE) as Dictionary).duplicate(true)
	out["weapon_id"] = weapon_id
	return out


static func _normalize(v: Vector3, fallback: Vector3 = Vector3(0.0, 0.0, -1.0)) -> Vector3:
	if v.length() <= PROJECTILE_EPSILON:
		return fallback
	return v.normalized()


static func initial_velocity(direction: Vector3, speed: float) -> Vector3:
	return _normalize(direction) * maxf(0.0, speed)


static func advance_motion(
	position: Vector3, velocity: Vector3, delta: float,
	gravity: float = DEFAULT_GRAVITY_MPS2, drag: float = DEFAULT_DRAG_PER_S
) -> Dictionary:
	var dt: float = maxf(0.0, delta)
	var g: float = maxf(0.0, gravity)
	var k: float = maxf(0.0, drag)
	if dt <= 0.0:
		return {"position": position, "velocity": velocity}
	var ay: float = -g
	if k <= PROJECTILE_EPSILON:
		var half_dt2: float = 0.5 * dt * dt
		return {
			"position": Vector3(position.x + velocity.x * dt, position.y + velocity.y * dt + ay * half_dt2, position.z + velocity.z * dt),
			"velocity": Vector3(velocity.x, velocity.y + ay * dt, velocity.z),
		}
	var decay: float = exp(-k * dt)
	var factor: float = (1.0 - decay) / k
	var pos_factor: float = (dt - factor) / k
	return {
		"position": Vector3(
			position.x + velocity.x * factor,
			position.y + velocity.y * factor + ay * pos_factor,
			position.z + velocity.z * factor
		),
		"velocity": Vector3(velocity.x * decay, velocity.y * decay + ay * factor, velocity.z * decay),
	}


static func substep_count(velocity: Vector3, delta: float, max_substep_travel_m: float = MAX_SUBSTEP_TRAVEL_M) -> int:
	var dt: float = maxf(0.0, delta)
	var speed: float = velocity.length()
	var step_m: float = maxf(0.1, max_substep_travel_m)
	if dt <= 0.0 or speed <= PROJECTILE_EPSILON:
		return 1
	return maxi(1, mini(MAX_SUBSTEPS, int(ceil(speed * dt / step_m))))


static func substep_projectile(
	position: Vector3, velocity: Vector3, delta: float,
	gravity: float = DEFAULT_GRAVITY_MPS2, drag: float = DEFAULT_DRAG_PER_S,
	max_substep_travel_m: float = MAX_SUBSTEP_TRAVEL_M
) -> Array:
	var n: int = substep_count(velocity, delta, max_substep_travel_m)
	var dt: float = maxf(0.0, delta) / float(n)
	var pos: Vector3 = position
	var vel: Vector3 = velocity
	var out: Array = []
	for _i in range(n):
		var nxt: Dictionary = advance_motion(pos, vel, dt, gravity, drag)
		var new_pos: Vector3 = nxt["position"] as Vector3
		var new_vel: Vector3 = nxt["velocity"] as Vector3
		out.append({
			"start": pos, "end": new_pos, "velocity": new_vel, "dt": dt,
			"travel": new_pos.distance_to(pos),
		})
		pos = new_pos
		vel = new_vel
	return out


static func time_of_flight(distance: float, speed: float, drag: float = DEFAULT_DRAG_PER_S) -> Variant:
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


static func drop_at_distance(
	distance: float, speed: float,
	gravity: float = DEFAULT_GRAVITY_MPS2, drag: float = DEFAULT_DRAG_PER_S
) -> Variant:
	var flight: Variant = time_of_flight(distance, speed, drag)
	if flight == null:
		return null
	var t: float = float(flight)
	var g: float = maxf(0.0, gravity)
	var k: float = maxf(0.0, drag)
	if k <= PROJECTILE_EPSILON:
		return 0.5 * g * t * t
	var factor: float = (1.0 - exp(-k * t)) / k
	return g * (t - factor) / k


static func simulate_trajectory(
	origin: Vector3, direction: Vector3, weapon_id: String,
	step_dt: float = 1.0 / 120.0, max_time: Variant = null, max_range: Variant = null,
	ground_y: Variant = null
) -> Dictionary:
	var profile: Dictionary = weapon_ballistics(weapon_id)
	var pos: Vector3 = origin
	var vel: Vector3 = initial_velocity(direction, float(profile["muzzle_velocity_mps"]))
	var gravity: float = float(profile["gravity_mps2"])
	var drag: float = float(profile["drag_per_second"])
	var limit_t: float = float(profile["projectile_lifetime_s"]) if max_time == null else maxf(0.0, float(max_time))
	var limit_r: float = float(profile["projectile_range_m"]) if max_range == null else maxf(0.0, float(max_range))
	var step: float = maxf(1.0e-4, step_dt)
	var t: float = 0.0
	var travelled: float = 0.0
	var samples: Array = [pos]
	var times: Array = [0.0]
	var hit_ground: bool = false
	while t < limit_t - PROJECTILE_EPSILON and travelled < limit_r - PROJECTILE_EPSILON:
		var dt: float = minf(step, limit_t - t)
		var nxt: Dictionary = advance_motion(pos, vel, dt, gravity, drag)
		var new_pos: Vector3 = nxt["position"] as Vector3
		var new_vel: Vector3 = nxt["velocity"] as Vector3
		var seg_len: float = new_pos.distance_to(pos)
		if seg_len <= PROJECTILE_EPSILON:
			break
		var end_dt: float = dt
		var hit_ground_step: bool = false
		if ground_y != null and new_pos.y <= float(ground_y):
			var lo: float = 0.0
			var hi: float = dt
			for _i in range(24):
				var mid: float = 0.5 * (lo + hi)
				var mid_pos: Vector3 = advance_motion(pos, vel, mid, gravity, drag)["position"] as Vector3
				if mid_pos.y <= float(ground_y):
					hi = mid
				else:
					lo = mid
			var grounded: Dictionary = advance_motion(pos, vel, hi, gravity, drag)
			var hit_pos: Vector3 = grounded["position"] as Vector3
			var ground: float = float(ground_y)
			if hit_pos.y > ground:
				hit_pos = Vector3(hit_pos.x, ground, hit_pos.z)
			end_dt = hi
			new_pos = hit_pos
			new_vel = grounded["velocity"] as Vector3
			seg_len = new_pos.distance_to(pos)
			hit_ground_step = true
		var remaining: float = limit_r - travelled
		var hit_range_step: bool = false
		if seg_len >= remaining:
			var frac: float = clampf(remaining / seg_len, 0.0, 1.0)
			if frac < 1.0 - PROJECTILE_EPSILON:
				var clipped: Dictionary = advance_motion(pos, vel, end_dt * frac, gravity, drag)
				new_pos = clipped["position"] as Vector3
				new_vel = clipped["velocity"] as Vector3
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
		"samples": samples, "times": times,
		"end_position": pos, "end_velocity": vel,
		"flight_time": t, "distance": travelled, "hit_ground": hit_ground,
	}


static func segment_sphere_t(start: Vector3, end: Vector3, center: Vector3, radius: float) -> float:
	var d: Vector3 = end - start
	var seg_len: float = d.length()
	if seg_len <= PROJECTILE_EPSILON or radius <= 0.0:
		return -1.0
	var m: Vector3 = start - center
	var a: float = d.dot(d)
	var b: float = 2.0 * m.dot(d)
	var c: float = m.dot(m) - radius * radius
	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return -1.0
	var root: float = sqrt(disc)
	var t1: float = (-b - root) / (2.0 * a)
	var t2: float = (-b + root) / (2.0 * a)
	if t1 >= 0.0 and t1 <= 1.0:
		return clampf(t1, 0.0, 1.0)
	if t2 < 0.0 or t2 > 1.0:
		return -1.0
	return clampf(t2, 0.0, 1.0)


static func segment_capsule_t(start: Vector3, end: Vector3, a: Vector3, b: Vector3, radius: float) -> float:
	if radius <= 0.0:
		return -1.0
	var ax: float = a.x
	var az: float = a.z
	var ay0: float = minf(a.y, b.y)
	var ay1: float = maxf(a.y, b.y)
	var dx: float = end.x - start.x
	var dz: float = end.z - start.z
	var fx: float = start.x - ax
	var fz: float = start.z - az
	var qa: float = dx * dx + dz * dz
	var t_hit: float = -1.0
	if qa > PROJECTILE_EPSILON:
		var qb: float = 2.0 * (fx * dx + fz * dz)
		var qc: float = fx * fx + fz * fz - radius * radius
		var disc: float = qb * qb - 4.0 * qa * qc
		if disc >= 0.0:
			var root: float = sqrt(disc)
			for t in [(-qb - root) / (2.0 * qa), (-qb + root) / (2.0 * qa)]:
				if t >= 0.0 and t <= 1.0:
					var y: float = start.y + (end.y - start.y) * t
					if y >= ay0 and y <= ay1:
						t_hit = t
						break
	if t_hit < 0.0:
		var cap_a: float = segment_sphere_t(start, end, Vector3(ax, ay0, az), radius)
		var cap_b: float = segment_sphere_t(start, end, Vector3(ax, ay1, az), radius)
		if cap_a >= 0.0 and cap_b >= 0.0:
			t_hit = minf(cap_a, cap_b)
		elif cap_a >= 0.0:
			t_hit = cap_a
		elif cap_b >= 0.0:
			t_hit = cap_b
	return t_hit


static func disperse_direction(forward: Vector3, spread_deg: float, roll_u: float, roll_v: float) -> Vector3:
	var fwd: Vector3 = _normalize(forward)
	if spread_deg <= 0.0:
		return fwd
	var angle: float = deg_to_rad(spread_deg) * sqrt(clampf(roll_u, 0.0, 1.0))
	var roll: float = clampf(roll_v, 0.0, 1.0) * TAU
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
