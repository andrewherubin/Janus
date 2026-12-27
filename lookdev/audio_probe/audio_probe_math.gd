extends RefCounted

const SPEED_OF_SOUND_M_S := 343.0
const NEAR_END_M := 35.0
const MID_END_M := 150.0
const FAR_END_M := 800.0
const OCCLUSION_RAYCASTS_PER_SECOND_MAX := 40
const VOICES_2D_MAX := 24
const VOICES_3D_MAX := 64
const BEDS_ACTIVE_MAX := 5
const DETAIL_EMITTERS_MAX := 8
const CONCURRENT_STREAMS_MAX := 80


static func boom_delay_s(distance_m: float, speed_m_s: float = SPEED_OF_SOUND_M_S) -> float:
	return maxf(distance_m, 0.0) / maxf(speed_m_s, 1.0)


static func distance_tier(distance_m: float) -> String:
	if distance_m < NEAR_END_M:
		return "near"
	if distance_m < MID_END_M:
		return "mid"
	if distance_m < FAR_END_M:
		return "far"
	return "bed"


static func closest_approach_time(listener: Vector3, origin: Vector3, velocity: Vector3) -> float:
	var speed_sq := velocity.length_squared()
	if speed_sq <= 0.0001:
		return 0.0
	return clampf((listener - origin).dot(velocity) / speed_sq, 0.0, 1.0)


static func closest_approach_distance(listener: Vector3, origin: Vector3, velocity: Vector3, t: float) -> float:
	return listener.distance_to(origin + velocity * t)


static func priority_score(base_priority: float, distance_m: float, max_distance_m: float) -> float:
	var weight := 1.0
	if max_distance_m > 0.0:
		weight = clampf(1.0 - distance_m / max_distance_m, 0.0, 1.0)
	return base_priority * weight


static func should_play_3d(distance_m: float, max_distance_m: float) -> bool:
	if max_distance_m <= 0.0:
		return true
	return distance_m <= max_distance_m


static func occlusion_budget_ok(ray_times_ms: Array, now_ms: int) -> bool:
	var recent := 0
	for stamp in ray_times_ms:
		if now_ms - int(stamp) < 1000:
			recent += 1
	return recent < OCCLUSION_RAYCASTS_PER_SECOND_MAX


static func surface_fallback(surface_id: String) -> String:
	var id := surface_id.to_lower()
	if id.contains("duckboard") or id.contains("wood") or id.contains("plank"):
		return "duckboard"
	if id.contains("rubble") or id.contains("debris") or id.contains("stone") or id.contains("cobble"):
		return "rubble"
	if id.contains("gravel") or id.contains("dirt") or id.contains("earth"):
		return "gravel"
	if id.contains("water") or id.contains("puddle"):
		return "water"
	if id.contains("mud") or id.contains("soil") or id.contains("wet"):
		return "mud"
	return "mud"
