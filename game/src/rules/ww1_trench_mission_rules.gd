class_name WW1TrenchMissionRules
extends RefCounted

## Pure deterministic rules for the WW1 Juniper Trench mission runtime.
## Covers side mirroring between the anchor (British +Z) world frame and the
## canonical player frame used by WW1SectorRules, weapon ammo/reserve and reload
## planning, player vitals with bleed-out/no-regeneration/friendly-fire-off,
## enemy archetype rosters and wave composition, enemy hit-chance/damage
## helpers, and compact mission snapshot validation. No engine nodes here.

const SIDE_BRITISH: String = "british_commonwealth"
const SIDE_GERMAN: String = "german_empire"
const SIDES: Array[String] = [SIDE_BRITISH, SIDE_GERMAN]
const FACTION_FOLDER := {SIDE_BRITISH: "british", SIDE_GERMAN: "german"}
const PRIMARY_WEAPON := {SIDE_BRITISH: "smle_no1_mk3", SIDE_GERMAN: "gewehr_98"}
const GRENADE_WEAPON := {SIDE_BRITISH: "mills_no5", SIDE_GERMAN: "stielhandgranate_m1917"}

const MAX_ACTIVE_ENEMIES: int = 24
const PLAYER_MAX_HEALTH: float = 100.0
const PLAYER_BLEEDOUT_SECONDS: float = 12.0
const ENEMY_CAP_HARD: int = 24
const ENEMY_LOD0_MAX_M: float = 15.0
const ENEMY_LOD1_MAX_M: float = 35.0
const ENEMY_OVERLAY_MAX_M: float = 24.0
const PLAYER_OVERLAY_MAX_ACTORS: int = 8
const GRENADE_COUNT: int = 3
const MELEE_RANGE_M: float = 2.2
const WIRE_CUT_RANGE_M: float = 2.8

const ARENA_MIN_X: float = -127.0
const ARENA_MAX_X: float = 127.0
const ARENA_MIN_Z: float = -159.0
const ARENA_MAX_Z: float = 159.0

const WEAPON_DATA := {
	"smle_no1_mk3": {
		"capacity": 10, "reserve": 40, "damage_min": 46, "damage_max": 62,
		"range_m": 240.0, "falloff_start_m": 55.0, "falloff_min": 0.62,
		"spread_hip": 1.35, "spread_ads": 0.16, "spread_move": 0.85, "spread_bloom": 0.55,
		"recoil_vertical": 1.75, "recoil_horizontal": 0.62, "recoil_recovery": 8.5,
		"audio_prefix": "smle",
		"muzzle_velocity_mps": 744.0, "gravity_mps2": 9.81, "drag_per_second": 0.35,
		"projectile_lifetime_s": 1.5, "projectile_range_m": 760.0, "zero_range_m": 0.0,
	},
	"gewehr_98": {
		"capacity": 5, "reserve": 30, "damage_min": 50, "damage_max": 66,
		"range_m": 260.0, "falloff_start_m": 60.0, "falloff_min": 0.62,
		"spread_hip": 1.25, "spread_ads": 0.14, "spread_move": 0.85, "spread_bloom": 0.55,
		"recoil_vertical": 1.90, "recoil_horizontal": 0.58, "recoil_recovery": 8.0,
		"audio_prefix": "gew98",
		"muzzle_velocity_mps": 878.0, "gravity_mps2": 9.81, "drag_per_second": 0.33,
		"projectile_lifetime_s": 1.5, "projectile_range_m": 800.0, "zero_range_m": 0.0,
	},
}

const ARCHETYPE_ROLE_PATTERNS := {
	"strongpoint": ["rifleman", "bomber", "rifleman", "sniper", "signaller", "bomber", "sergeant", "mg_gunner"],
	"fire_bay": ["rifleman", "bomber", "rifleman"],
	"traverse": ["rifleman", "signaller"],
	"dugout": ["rifleman"],
	"listening_post": ["mg_gunner", "sniper"],
	"default": ["rifleman", "rifleman", "bomber"],
}

const DEFENSE_PROBE_SCHEDULE := [
	{"time_s": 18.0, "lane_role": "sap_head", "size": 3, "target_role": "front_bay_1"},
	{"time_s": 68.0, "lane_role": "comm_trench_east", "size": 3, "target_role": "front_traverse"},
	{"time_s": 118.0, "lane_role": "comm_trench_west", "size": 4, "target_role": "front_strongpoint"},
	{"time_s": 168.0, "lane_role": "sap_head", "size": 4, "target_role": "front_line"},
	{"time_s": 228.0, "lane_role": "comm_trench_east", "size": 5, "target_role": "front_strongpoint"},
]

const WAVE_ROLE_PATTERN := ["rifleman", "rifleman", "bomber", "sergeant", "sniper", "signaller", "mg_gunner"]

const MISSION_SNAPSHOT_SCHEMA := "janus-ww1-trench-mission-snapshot-v1"
const MOVEMENT_SNAPSHOT_SCHEMA := "janus-ww1-movement-state-v1"
const VITALS_SNAPSHOT_SCHEMA := "janus-ww1-player-vitals-v1"

const ENEMY_DISCOVERY_BASE_S: float = 0.85
const ENEMY_DISCOVERY_MIN_S: float = 0.60
const ENEMY_DISCOVERY_MAX_S: float = 1.50
const ENEMY_AIM_SETTLE_BASE_S: float = 1.00
const ENEMY_FIRST_SHOT_MISS_MULT: float = 0.30
const ENEMY_AIM_FLOOR: float = 0.10
const ENEMY_SUPPRESSION_ACCURACY_MULT: float = 0.55
const ENEMY_EXPOSED_ACCURACY_BONUS: float = 1.12
const ENEMY_HIT_CAP_EXPOSED: float = 0.65
const ENEMY_HIT_CAP_COVERED: float = 0.60
const ENEMY_LONG_RANGE_FLOOR: float = 0.16
const GARRISON_PLAYER_RANGE_M: float = 205.0
const GARRISON_FIRE_SETTLE_S: float = 0.85
const GARRISON_PLAYER_HIT_CAP: float = 0.22
const GARRISON_NEAR_MISS_M: float = 2.8


static func opponent(side: String) -> String:
	if side == SIDE_BRITISH:
		return SIDE_GERMAN
	if side == SIDE_GERMAN:
		return SIDE_BRITISH
	return ""


static func is_known_side(side: String) -> bool:
	return SIDES.has(side)


static func is_mirrored(player_side: String, anchor_side: String) -> bool:
	return is_known_side(player_side) and player_side != anchor_side


static func player_to_world(x: float, z: float, player_side: String, anchor_side: String) -> Vector2:
	if is_mirrored(player_side, anchor_side):
		return Vector2(-x, -z)
	return Vector2(x, z)


static func world_to_player(x: float, z: float, player_side: String, anchor_side: String) -> Vector2:
	if is_mirrored(player_side, anchor_side):
		return Vector2(-x, -z)
	return Vector2(x, z)


static func yaw_player_to_world(yaw_deg: float, player_side: String, anchor_side: String) -> float:
	if is_mirrored(player_side, anchor_side):
		return fposmod(yaw_deg + 180.0, 360.0)
	return fposmod(yaw_deg, 360.0)


static func clamp_to_arena(x: float, z: float) -> Vector2:
	return Vector2(clampf(x, ARENA_MIN_X, ARENA_MAX_X), clampf(z, ARENA_MIN_Z, ARENA_MAX_Z))


static func weapon_profile(weapon_id: String) -> Dictionary:
	if WEAPON_DATA.has(weapon_id):
		return (WEAPON_DATA[weapon_id] as Dictionary).duplicate(true)
	return (WEAPON_DATA["smle_no1_mk3"] as Dictionary).duplicate(true)


static func weapon_capacity(weapon_id: String) -> int:
	return int(weapon_profile(weapon_id)["capacity"])


static func weapon_reserve(weapon_id: String) -> int:
	return int(weapon_profile(weapon_id)["reserve"])


static func reload_reserve_plan(reserve_ammo: int, rounds_before: int, capacity: int) -> Dictionary:
	var cap: int = maxi(1, capacity)
	var current: int = clampi(rounds_before, 0, cap)
	var reserve: int = maxi(0, reserve_ammo)
	var needed: int = cap - current
	var loaded: int = mini(needed, reserve)
	return {
		"loaded": loaded,
		"rounds_after": current + loaded,
		"reserve_after": reserve - loaded,
	}


static func enemy_lod_for_distance(distance_m: float) -> int:
	if distance_m <= ENEMY_LOD0_MAX_M:
		return 0
	if distance_m <= ENEMY_LOD1_MAX_M:
		return 1
	return 2


const ENEMY_LOD_HYSTERESIS_M: float = 1.5


static func enemy_lod_for_distance_hysteresis(distance_m: float, current_lod: int) -> int:
	var target: int = enemy_lod_for_distance(distance_m)
	var cur: int = clampi(current_lod, 0, 2)
	if target == cur:
		return cur
	if target > cur:
		# Moving farther away: drop detail at the hard threshold (no hysteresis).
		return target
	# target < cur (moving closer): only upgrade once clearly inside the nearer
	# band so actors pacing back and forth exactly at 15/35 m stop rebuilding
	# their model every frame.
	var band_limit: float = ENEMY_LOD0_MAX_M if target == 0 else ENEMY_LOD1_MAX_M
	if distance_m <= band_limit - ENEMY_LOD_HYSTERESIS_M:
		return target
	return cur


static func defender_archetype_roster(node_kind: String, defenders: int) -> Array:
	var count: int = maxi(1, defenders)
	var pattern: Array = ARCHETYPE_ROLE_PATTERNS.get(node_kind, ARCHETYPE_ROLE_PATTERNS["default"]) as Array
	var out: Array = []
	for i in range(count):
		out.append(str(pattern[i % pattern.size()]))
	return out


static func wave_archetypes(wave_index: int, size: int) -> Array:
	var count: int = maxi(1, size)
	var out: Array = []
	for i in range(count):
		var slot: int = (i + wave_index) % WAVE_ROLE_PATTERN.size()
		out.append(str(WAVE_ROLE_PATTERN[slot]))
	return out


static func defense_probe_schedule() -> Array:
	return (DEFENSE_PROBE_SCHEDULE as Array).duplicate(true)


static func enemy_discovery_delay(
	enemy_data: Dictionary,
	distance_m: float,
	target_crouched: bool = false,
	target_exposed: bool = false,
	noisy: bool = false
) -> float:
	var ai_role: String = str(enemy_data.get("ai_role", "infantry"))
	var base: float = ENEMY_DISCOVERY_BASE_S
	if ai_role == "gunner":
		base = 1.0
	elif ai_role == "leader":
		base = 0.78
	base /= clampf(float(enemy_data.get("perception_gain", 1.0)), 0.5, 1.4)
	var preferred: float = maxf(6.0, float(enemy_data.get("preferred_range", 14.0)))
	var dist: float = maxf(0.0, distance_m)
	var distance_factor: float = 1.0 + clampf((dist - preferred) / 90.0, 0.0, 0.35)
	if target_crouched:
		distance_factor *= 1.12
	if target_exposed:
		distance_factor *= 0.92
	if noisy:
		distance_factor *= 0.65
	return clampf(base * distance_factor, ENEMY_DISCOVERY_MIN_S, ENEMY_DISCOVERY_MAX_S)


static func enemy_aim_settle_time(
	enemy_data: Dictionary,
	distance_m: float,
	_target_exposed: bool = false
) -> float:
	var ai_role: String = str(enemy_data.get("ai_role", "infantry"))
	var base: float = ENEMY_AIM_SETTLE_BASE_S
	if ai_role == "gunner":
		base = 1.25
	elif ai_role == "leader":
		base = 0.90
	base /= clampf(float(enemy_data.get("perception_gain", 1.0)), 0.6, 1.3)
	var preferred: float = maxf(6.0, float(enemy_data.get("preferred_range", 14.0)))
	var dist: float = maxf(0.0, distance_m)
	var distance_factor: float = 1.0 + clampf((dist - preferred) / 120.0, 0.0, 0.30)
	return clampf(base * distance_factor, 0.65, 1.60)


static func enemy_aim_accuracy(aim_seconds: float, settle_seconds: float) -> float:
	if settle_seconds <= 0.0001:
		return 1.0
	var t: float = clampf(aim_seconds / settle_seconds, 0.0, 1.0)
	var smooth: float = t * t * (3.0 - 2.0 * t)
	return lerpf(ENEMY_AIM_FLOOR, 1.0, smooth)


static func enemy_awareness_rate(
	player_exposed: bool,
	player_crouched: bool,
	player_moving: bool,
	noisy: bool,
	heard: bool
) -> float:
	var rate: float = 1.0
	if player_exposed:
		rate *= 1.25
	if player_crouched:
		rate *= 0.85
	if player_moving:
		rate *= 1.10
	if noisy:
		rate *= 1.15
	if heard:
		rate *= 1.60
	return clampf(rate, 0.4, 2.5)


static func enemy_discovered(awareness_seconds: float, discovery_delay_s: float) -> bool:
	return awareness_seconds + 1.0e-6 >= maxf(0.0, discovery_delay_s)


static func enemy_hit_chance(
	enemy_data: Dictionary,
	distance_m: float,
	target_crouched: bool,
	target_moving: bool,
	target_sprinting: bool,
	aim_seconds: float,
	target_exposed: bool = false,
	awareness_seconds: float = -1.0,
	first_shot: bool = false,
	suppression: float = 0.0
) -> float:
	var ai_role: String = str(enemy_data.get("ai_role", "infantry"))
	var base: float = 0.36
	if ai_role == "gunner":
		base = 0.46
	elif ai_role == "leader":
		base = 0.34
	base *= clampf(float(enemy_data.get("perception_gain", 1.0)), 0.5, 1.4)
	var preferred: float = maxf(6.0, float(enemy_data.get("preferred_range", 14.0)))
	var effective: float = maxf(38.0, float(enemy_data.get("vision_range", 42.0)) + 14.0)
	var dist: float = maxf(0.0, distance_m)
	var distance_factor: float = 1.0
	if dist > preferred:
		var span: float = maxf(1.0, effective - preferred)
		var over_t: float = clampf((dist - preferred) / span, 0.0, 1.0)
		distance_factor = lerpf(1.0, 0.28, over_t)
	if dist > effective:
		var long_t: float = clampf((dist - effective) / maxf(1.0, effective * 2.2), 0.0, 1.0)
		distance_factor = lerpf(0.28, ENEMY_LONG_RANGE_FLOOR, long_t)
	var exposure_factor: float = 1.0
	if awareness_seconds >= 0.0:
		var delay: float = enemy_discovery_delay(enemy_data, dist, target_crouched, target_exposed, false)
		if awareness_seconds < delay:
			return 0.0
		var linger: float = clampf((awareness_seconds - delay) / 2.5, 0.0, 1.0)
		exposure_factor = lerpf(0.55, 1.0, linger)
	var settle_time: float = enemy_aim_settle_time(enemy_data, dist, target_exposed)
	var aim_scale: float = enemy_aim_accuracy(aim_seconds, settle_time)
	var target_factor: float = 1.0
	if target_crouched:
		target_factor *= 0.72
	if target_moving:
		target_factor *= 0.84
	if target_sprinting:
		target_factor *= 0.74
	if target_exposed:
		target_factor *= ENEMY_EXPOSED_ACCURACY_BONUS
	target_factor *= 1.0 - clampf(suppression, 0.0, 1.0) * (1.0 - ENEMY_SUPPRESSION_ACCURACY_MULT)
	var chance: float = base * distance_factor * aim_scale * exposure_factor * target_factor
	if first_shot:
		chance *= ENEMY_FIRST_SHOT_MISS_MULT
	var cap: float = ENEMY_HIT_CAP_EXPOSED if target_exposed else ENEMY_HIT_CAP_COVERED
	return clampf(chance, 0.02, cap)


static func roll_enemy_shot(chance: float, roll: float) -> bool:
	return clampf(roll, 0.0, 1.0) < clampf(chance, 0.0, 1.0)


static func player_damage_for_hit(enemy_data: Dictionary) -> int:
	var raw: float = float(enemy_data.get("damage", 15))
	return maxi(4, int(round(raw * 1.25)))


static func enemy_health(enemy_data: Dictionary) -> float:
	return clampf(float(enemy_data.get("health", 60)), 20.0, 200.0)


static func enemy_speed(enemy_data: Dictionary) -> float:
	return clampf(float(enemy_data.get("movement_speed", 3.0)) * 0.78, 1.2, 3.2)


static func player_hit_damage(weapon_id: String, zone: String, distance_m: float, rng_value: float = 0.5) -> int:
	var profile: Dictionary = weapon_profile(weapon_id)
	var dmin: int = int(profile["damage_min"])
	var dmax: int = int(profile["damage_max"])
	var roll: int = dmin + int(round(clampf(rng_value, 0.0, 1.0) * float(dmax - dmin)))
	return CombatBallistics.calculate_hit_damage(
		roll,
		zone,
		maxf(0.0, distance_m),
		float(profile["range_m"]),
		float(profile["falloff_start_m"]),
		float(profile["falloff_min"]),
		0.0
	)


static func mission_snapshot(
	mission_id: String,
	player_side: String,
	seed_value: int,
	sector_snapshot: Dictionary,
	player_snapshot: Dictionary,
	extras: Dictionary = {}
) -> Dictionary:
	var extra_copy: Dictionary = extras.duplicate(true)
	return {
		"schema": MISSION_SNAPSHOT_SCHEMA,
		"mission_id": mission_id,
		"player_side": player_side,
		"seed": seed_value,
		"sector": sector_snapshot.duplicate(true),
		"player": player_snapshot.duplicate(true),
		"extras": extra_copy,
	}


static func validate_mission_snapshot(snapshot: Dictionary) -> String:
	if str(snapshot.get("schema", "")) != MISSION_SNAPSHOT_SCHEMA:
		return "unsupported mission snapshot schema"
	if str(snapshot.get("mission_id", "")) == "":
		return "snapshot missing mission_id"
	if not is_known_side(str(snapshot.get("player_side", ""))):
		return "snapshot has unknown player_side"
	if typeof(snapshot.get("sector", null)) != TYPE_DICTIONARY:
		return "snapshot missing sector state"
	if typeof(snapshot.get("player", null)) != TYPE_DICTIONARY:
		return "snapshot missing player state"
	if str((snapshot["player"] as Dictionary).get("vitals_schema", "")) != VITALS_SNAPSHOT_SCHEMA:
		return "snapshot player vitals schema mismatch"
	if typeof(snapshot.get("extras", {})) != TYPE_DICTIONARY:
		return "snapshot extras must be a dictionary"
	return ""


class PlayerVitals extends RefCounted:
	var max_health: float = 100.0
	var health: float = 100.0
	var downed: bool = false
	var dead: bool = false
	var bleed_timer: float = 0.0
	var bleedout_seconds: float = 12.0
	var damage_taken: float = 0.0
	var hit_count: int = 0
	var revives: int = 0

	static func create(p_max_health: float = 100.0, p_bleedout: float = 12.0) -> PlayerVitals:
		var v: PlayerVitals = PlayerVitals.new()
		v.max_health = maxf(1.0, p_max_health)
		v.health = v.max_health
		v.bleedout_seconds = maxf(0.1, p_bleedout)
		return v

	func is_alive() -> bool:
		return not dead and not downed

	func apply_damage(amount: float, attacker_side: String, player_side: String) -> Dictionary:
		if dead:
			return {"applied": false, "reason": "dead", "downed": downed, "health": health}
		if attacker_side == player_side:
			return {"applied": false, "reason": "friendly_fire_disabled", "downed": downed, "health": health}
		if amount <= 0.0 or is_nan(amount) or is_inf(amount):
			return {"applied": false, "reason": "invalid_damage", "downed": downed, "health": health}
		var before: float = health
		health = maxf(0.0, health - amount)
		damage_taken += before - health
		hit_count += 1
		var newly_downed: bool = false
		if health <= 0.0 and not downed:
			downed = true
			newly_downed = true
			bleed_timer = bleedout_seconds
		return {
			"applied": true,
			"reason": "",
			"amount": before - health,
			"downed": downed,
			"newly_downed": newly_downed,
			"dead": dead,
			"health": health,
			"bleed_timer": bleed_timer,
		}

	func tick(dt: float) -> Dictionary:
		var delta: float = maxf(0.0, dt)
		var bled_out: bool = false
		if downed and not dead:
			bleed_timer = maxf(0.0, bleed_timer - delta)
			if bleed_timer <= 0.0:
				dead = true
				bled_out = true
		return {"downed": downed, "dead": dead, "bled_out": bled_out, "bleed_timer": bleed_timer}

	func revive(restore_health: float = 35.0) -> bool:
		if not downed or dead:
			return false
		downed = false
		bleed_timer = 0.0
		health = clampf(maxf(1.0, restore_health), 1.0, max_health)
		revives += 1
		return true

	func snapshot() -> Dictionary:
		return {
			"schema": VITALS_SNAPSHOT_SCHEMA,
			"max_health": max_health,
			"health": health,
			"downed": downed,
			"dead": dead,
			"bleed_timer": bleed_timer,
			"bleedout_seconds": bleedout_seconds,
			"damage_taken": damage_taken,
			"hit_count": hit_count,
			"revives": revives,
		}

	static func from_snapshot(data: Dictionary) -> Variant:
		if str(data.get("schema", "")) != VITALS_SNAPSHOT_SCHEMA:
			return {"error": "unsupported vitals snapshot schema"}
		var v: PlayerVitals = PlayerVitals.create(float(data.get("max_health", 100.0)), float(data.get("bleedout_seconds", 12.0)))
		v.health = clampf(float(data.get("health", v.max_health)), 0.0, v.max_health)
		v.downed = bool(data.get("downed", false))
		v.dead = bool(data.get("dead", false))
		v.bleed_timer = maxf(0.0, float(data.get("bleed_timer", 0.0)))
		v.damage_taken = maxf(0.0, float(data.get("damage_taken", 0.0)))
		v.hit_count = maxi(0, int(data.get("hit_count", 0)))
		v.revives = maxi(0, int(data.get("revives", 0)))
		return v
