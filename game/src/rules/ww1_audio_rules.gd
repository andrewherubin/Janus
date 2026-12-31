class_name WW1AudioRules
extends RefCounted

## Pure WW1 audio runtime rules: manifest path/schema constants, perceptual
## volume taper, distance tiers, trajectory timing, surface mapping,
## concurrency/cooldown defaults, deterministic co-op event payload helpers
## and logical layered-event aliases. No engine audio nodes are created here.

const MANIFEST_PATH := "res://game/assets/eras/ww1/audio/ww1_audio_manifest.json"
const MANIFEST_REL_PATH := "game/assets/eras/ww1/audio/ww1_audio_manifest.json"
const ASSET_RES_ROOT := "res://"
const EXPECTED_SCHEMA := "janus-ww1-audio-manifest-v1"
const EXPECTED_ERA := "ww1"

const SPEED_OF_SOUND_M_S := 343.0
const NEAR_END_M := 35.0
const MID_END_M := 150.0
const FAR_END_M := 800.0

const VOICES_2D_MAX := 24
const VOICES_3D_MAX := 64
const BEDS_ACTIVE_MAX := 5
const DETAIL_EMITTERS_MAX := 8
const CONCURRENT_STREAMS_MAX := 80
const OCCLUSION_RAYCASTS_PER_SECOND_MAX := 40

const SILENT_DB := -80.0
const PERCEPTUAL_MAX_DB := 60.0
const MASTER_TRUE_PEAK_CEILING_DBTP := -1.0
const COMBAT_DUCK_MUSIC_DB := -6.0
const COMBAT_DUCK_AMBIENT_DB := -3.0
const COMBAT_DUCK_ATTACK_S := 0.02
const COMBAT_DUCK_RELEASE_S := 1.5
const PAUSE_DUCK_LINEAR := 0.35
const FOCUS_DUCK_LINEAR := 0.5
const FOCUS_UI_DUCK_LINEAR := 0.75

const TOP_LEVEL_BUSES: Array[String] = ["Master", "Music", "SFX", "Ambient", "UI"]
const VOLUME_DEFAULTS := {
	"master_volume": 80.0,
	"music_volume": 55.0,
	"sfx_volume": 85.0,
	"ambient_volume": 65.0,
	"ui_volume": 70.0,
}
## Playtest-2 soft-mix pass: additional top-level bus trims applied on top of
## the user volume settings (subtle/muted/miminal defaults; headroom preserved).
const BUS_MIX_TRIM_DB := {
	"Master": -2.0,
	"Music": -8.0,
	"SFX": -4.0,
	"Ambient": -12.0,
	"UI": -8.0,
}
const MISSION_EVENT_TRIM_DB := -3.0
const DISTANT_ARTILLERY_FIRST_DELAY_S: Array[float] = [2.5, 4.5]
const DISTANT_ARTILLERY_INTERVAL_S: Array[float] = [8.0, 16.0]
const DISTANT_BATTLE_FIRST_DELAY_S: Array[float] = [7.0, 12.0]
const DISTANT_BATTLE_INTERVAL_S: Array[float] = [22.0, 44.0]
const BARRAGE_AUDIO_INTERVAL_S: Array[float] = [2.4, 4.2]
const BUS_SETTING_KEYS := {
	"Master": "master_volume",
	"Music": "music_volume",
	"SFX": "sfx_volume",
	"Ambient": "ambient_volume",
	"UI": "ui_volume",
}
const CATEGORY_ALIASES := {
	"master": "Master",
	"music": "Music",
	"sfx": "SFX",
	"ambient": "Ambient",
	"ui": "UI",
	"master_volume": "Master",
	"music_volume": "Music",
	"sfx_volume": "SFX",
	"ambient_volume": "Ambient",
	"ui_volume": "UI",
}

const MUSIC_STATE_DB := {
	"silent": -80.0,
	"menu": -8.0,
	"briefing": -7.0,
	"travel": -6.0,
	"combat": -4.0,
	"defense": -4.0,
	"extract": -5.0,
	"debrief": -7.0,
}

const FOOTSTEP_SURFACES: Array[String] = ["mud", "duckboard", "gravel", "rubble", "water"]

const CATEGORY_CONCURRENCY_CAPS := {
	"weapon_rifle": 6,
	"weapon_pistol": 4,
	"weapon_mg": 6,
	"weapon_melee": 4,
	"explosion": 6,
	"artillery": 5,
	"footstep": 6,
	"impact": 8,
	"gear": 4,
	"mechanical_foley": 4,
	"ui_foley": 3,
	"detail_emitter": 4,
	"ambience_bed": 2,
}

## Logical event aliases expanded to manifest layer events by distance tier.
## Mechanical layers are optional (bolt/feed foley is action-timed in gameplay)
## and only added when include_mechanical/near is requested.
const LOGICAL_EVENTS := {
	"weapon.smle.fire": {
		"near": ["weapon.smle.fire.close", "weapon.smle.fire.tail"],
		"mid": ["weapon.smle.fire.mid", "weapon.smle.fire.tail"],
		"far": ["weapon.smle.fire.far"],
		"bed": [],
		"mechanical": ["weapon.smle.bolt.cycle"],
	},
	"weapon.gew98.fire": {
		"near": ["weapon.gew98.fire.close", "weapon.gew98.fire.tail"],
		"mid": ["weapon.gew98.fire.mid", "weapon.gew98.fire.tail"],
		"far": ["weapon.gew98.fire.far"],
		"bed": [],
		"mechanical": ["weapon.gew98.bolt.cycle"],
	},
	"weapon.pistol.fire": {
		"near": ["weapon.pistol.fire.close"],
		"mid": ["weapon.pistol.fire.close"],
		"far": ["weapon.pistol.fire.far"],
		"bed": [],
		"mechanical": [],
	},
	"weapon.mg.fire": {
		"near": ["weapon.mg.fire.burst", "weapon.mg.tail"],
		"mid": ["weapon.mg.fire.shot", "weapon.mg.tail"],
		"far": ["weapon.mg.fire.far"],
		"bed": [],
		"mechanical": ["weapon.mg.handling.feed"],
	},
	"explosion.grenade": {
		"near": ["explosion.grenade.near", "explosion.grenade.tail"],
		"mid": ["explosion.grenade.near", "explosion.grenade.tail"],
		"far": ["explosion.grenade.far"],
		"bed": [],
		"mechanical": [],
	},
	"artillery.fire": {
		"near": ["artillery.gun.near"],
		"mid": ["artillery.gun.near"],
		"far": ["artillery.distant.boom"],
		"bed": [],
		"mechanical": [],
	},
}


static func _as_bool(value: Variant, fallback: bool) -> bool:
	if typeof(value) == TYPE_BOOL:
		return value
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return float(value) != 0.0
	if typeof(value) == TYPE_STRING:
		var text := str(value).to_lower()
		if text == "true" or text == "1":
			return true
		if text == "false" or text == "0":
			return false
	return fallback


static func _as_float(value: Variant, fallback: float) -> float:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		var number := float(value)
		if not is_nan(number) and not is_inf(number):
			return number
	return fallback


static func default_settings() -> Dictionary:
	return {
		"master_volume": float(VOLUME_DEFAULTS["master_volume"]),
		"music_volume": float(VOLUME_DEFAULTS["music_volume"]),
		"sfx_volume": float(VOLUME_DEFAULTS["sfx_volume"]),
		"ambient_volume": float(VOLUME_DEFAULTS["ambient_volume"]),
		"ui_volume": float(VOLUME_DEFAULTS["ui_volume"]),
		"muted": false,
		"sound_enabled": true,
	}


static func normalize_settings(raw: Variant) -> Dictionary:
	var result := default_settings()
	var source: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	for key in VOLUME_DEFAULTS.keys():
		var default_value := float(VOLUME_DEFAULTS[key])
		result[key] = clampf(_as_float(source.get(key, default_value), default_value), 0.0, 100.0)
	var muted := _as_bool(source.get("muted", false), false)
	if not source.has("muted") and source.has("sound_enabled"):
		muted = not _as_bool(source.get("sound_enabled", true), true)
	result["muted"] = muted
	result["sound_enabled"] = not muted
	return result


static func bus_setting_key(bus_name: String) -> String:
	if BUS_SETTING_KEYS.has(bus_name):
		return str(BUS_SETTING_KEYS[bus_name])
	return str(BUS_SETTING_KEYS.get(category_bus_name(bus_name), "master_volume"))


static func category_bus_name(category: String) -> String:
	var key := category.strip_edges()
	if BUS_SETTING_KEYS.has(key):
		return key
	var lowered := key.to_lower()
	if CATEGORY_ALIASES.has(lowered):
		return str(CATEGORY_ALIASES[lowered])
	return ""


static func bus_percent(settings: Dictionary, bus_name: String) -> float:
	var key := bus_setting_key(bus_name)
	return clampf(_as_float(settings.get(key, 100.0), 100.0), 0.0, 100.0)


static func perceptual_volume_db(percent: float) -> float:
	var clamped := clampf(percent, 0.0, 100.0)
	var normalized := (100.0 - clamped) / 100.0
	return -PERCEPTUAL_MAX_DB * normalized * normalized


static func bus_volume_db(settings: Dictionary, bus_name: String) -> float:
	var muted := _as_bool(settings.get("muted", false), false)
	if muted:
		return SILENT_DB
	return perceptual_volume_db(bus_percent(settings, bus_name))


static func bus_mix_trim_db(bus_name: String) -> float:
	return float(BUS_MIX_TRIM_DB.get(bus_name, 0.0))


static func atmospheric_interval(seed_value: int, seq: int, salt: int, low_s: float, high_s: float) -> float:
	var state: int = absi(seed_value * 31 + seq * 131 + salt * 17 + 1916) & 0x7FFFFFFF
	for _i in range(3):
		state = (state * 1103515245 + 12345) & 0x7FFFFFFF
	var t: float = float(state) / 2147483647.0
	return lerpf(low_s, high_s, t)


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


static func should_play_3d(distance_m: float, max_distance_m: float) -> bool:
	if max_distance_m <= 0.0:
		return true
	return distance_m <= max_distance_m


static func priority_score(base_priority: float, distance_m: float, max_distance_m: float) -> float:
	var weight := 1.0
	if max_distance_m > 0.0:
		weight = clampf(1.0 - distance_m / max_distance_m, 0.0, 1.0)
	return base_priority * weight


static func closest_approach_time(listener: Vector3, origin: Vector3, velocity: Vector3) -> float:
	var speed_sq := velocity.length_squared()
	if speed_sq <= 0.0001:
		return 0.0
	return clampf((listener - origin).dot(velocity) / speed_sq, 0.0, 1.0)


static func closest_approach_distance(listener: Vector3, origin: Vector3, velocity: Vector3, t: float) -> float:
	return listener.distance_to(origin + velocity * t)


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


static func footstep_event_id(surface_id: String) -> String:
	return "footstep.%s.walk" % surface_fallback(surface_id)


static func default_cooldown_ms(event: Dictionary) -> float:
	var category := str(event.get("category", ""))
	var layer := str(event.get("layer", ""))
	match category:
		"detail_emitter":
			return 1500.0
		"footstep":
			return 120.0
		"ui_foley":
			return 120.0
		"gear":
			return 180.0
		"mechanical_foley":
			return 150.0
		"weapon_melee":
			return 150.0
		"impact":
			return 120.0
		"weapon_rifle":
			return 120.0
		"weapon_pistol":
			return 120.0
		"weapon_mg":
			return 120.0
		"explosion":
			return 140.0
		"artillery":
			return 250.0
	if layer == "bed" or category == "ambience_bed":
		return 0.0
	return 0.0


static func event_cooldown_ms(event: Dictionary) -> float:
	if event.has("cooldown_ms"):
		return maxf(0.0, _as_float(event.get("cooldown_ms", 0.0), 0.0))
	return default_cooldown_ms(event)


static func category_concurrency_cap(category: String) -> int:
	return int(CATEGORY_CONCURRENCY_CAPS.get(category, CONCURRENT_STREAMS_MAX))


static func logical_event_definition(event_id: String) -> Dictionary:
	return LOGICAL_EVENTS.get(event_id, {})


static func layers_for_logical_event(event_id: String, tier: String, include_mechanical: bool = false) -> Array:
	var definition := logical_event_definition(event_id)
	if definition.is_empty():
		return []
	var layers: Array = []
	var tier_layers: Variant = definition.get(tier, [])
	if typeof(tier_layers) == TYPE_ARRAY:
		for layer_id in tier_layers:
			layers.append(str(layer_id))
	if include_mechanical and tier == "near":
		var mechanical: Variant = definition.get("mechanical", [])
		if typeof(mechanical) == TYPE_ARRAY:
			for layer_id in mechanical:
				layers.append(str(layer_id))
	return layers


static func weighted_index(weights: Array, roll: float) -> int:
	if weights.is_empty():
		return 0
	var total := 0.0
	for weight in weights:
		total += maxf(_as_float(weight, 0.0), 0.0)
	if total <= 0.0:
		return 0
	var target := clampf(roll, 0.0, 0.999999) * total
	var acc := 0.0
	for index in weights.size():
		acc += maxf(_as_float(weights[index], 0.0), 0.0)
		if target < acc:
			return index
	return weights.size() - 1


static func coop_event_payload(event_id: String, origin: Vector3, time_s: float, seed_value: int) -> Dictionary:
	return {
		"event_id": event_id,
		"origin": origin,
		"time_s": time_s,
		"seed": seed_value,
	}


static func normalize_coop_event_payload(payload: Variant) -> Dictionary:
	if typeof(payload) != TYPE_DICTIONARY:
		return {}
	var source: Dictionary = payload
	var event_id := str(source.get("event_id", ""))
	if event_id.is_empty():
		return {}
	var origin := Vector3.ZERO
	var raw_origin: Variant = source.get("origin", null)
	if typeof(raw_origin) == TYPE_VECTOR3:
		origin = raw_origin as Vector3
	elif typeof(raw_origin) == TYPE_ARRAY and (raw_origin as Array).size() >= 3:
		var arr: Array = raw_origin
		origin = Vector3(_as_float(arr[0], 0.0), _as_float(arr[1], 0.0), _as_float(arr[2], 0.0))
	else:
		return {}
	var time_s := maxf(0.0, _as_float(source.get("time_s", 0.0), 0.0))
	var seed_value := int(_as_float(source.get("seed", 0), 0.0))
	return coop_event_payload(event_id, origin, time_s, seed_value)


static func music_state_db(state: String) -> float:
	return float(MUSIC_STATE_DB.get(state, MUSIC_STATE_DB["silent"]))
