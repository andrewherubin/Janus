class_name AudioRules
extends RefCounted

## Pure audio/accessibility settings rules shared by the runtime audio manager,
## settings screen, UI theme and mission hooks. No engine audio calls here.

const AUDIO_DIR := "res://game/assets/audio/"
const BUSES: Array[String] = ["Master", "Music", "SFX", "Ambient", "UI"]
const VOLUME_KEYS: Array[String] = [
	"master_volume", "music_volume", "sfx_volume", "ambient_volume", "ui_volume",
]
const DEFAULT_VOLUMES := {
	"master_volume": 80.0,
	"music_volume": 55.0,
	"sfx_volume": 85.0,
	"ambient_volume": 65.0,
	"ui_volume": 70.0,
}
const BUS_VOLUME_KEYS := {
	"Master": "master_volume",
	"Music": "music_volume",
	"SFX": "sfx_volume",
	"Ambient": "ambient_volume",
	"UI": "ui_volume",
}
const SENS_MIN := 0.05
const SENS_MAX := 2.0
const FOV_MIN := 65.0
const FOV_MAX := 100.0
const FOV_DEFAULT := 75.0
const KEYBIND_ACTIONS: Array[String] = [
	"move_forward", "move_back", "move_left", "move_right", "interact", "crouch", "sprint", "jump",
	"lean_left", "lean_right",
]
const KEYBIND_LABELS := {
	"move_forward": "Move Forward",
	"move_back": "Move Back",
	"move_left": "Move Left",
	"move_right": "Move Right",
	"interact": "Interact",
	"crouch": "Crouch",
	"sprint": "Sprint",
	"jump": "Jump",
	"lean_left": "Lean Left",
	"lean_right": "Lean Right",
}
const MUSIC_LAYERS := {
	"drone": "music_drone_loop",
	"percussion": "music_percussion_loop",
	"tension": "music_tension_loop",
}
const AMBIENT_LAYERS := {
	"wind": "amb_wind_loop",
	"rain": "amb_rain_loop",
	"mud": "amb_mud_loop",
	"fire": "amb_fire_loop",
	"artillery": "amb_artillery_loop",
	"battle": "amb_remote_gunfire_loop",
}
const MUSIC_LAYER_DB := {
	"drone": -9.0,
	"percussion": -7.0,
	"tension": -6.0,
}
const AMBIENT_LAYER_DB := {
	"wind": -12.0,
	"rain": -8.0,
	"mud": -14.0,
	"fire": -9.0,
	"artillery": -12.0,
	"battle": -11.0,
}
const MUSIC_STATE_GAINS := {
	"silent": {"drone": 0.0, "percussion": 0.0, "tension": 0.0},
	"menu": {"drone": 0.0, "percussion": 0.0, "tension": 0.0},
	"briefing": {"drone": 0.55, "percussion": 0.0, "tension": 0.0},
	"travel": {"drone": 0.45, "percussion": 0.18, "tension": 0.04},
	"combat": {"drone": 0.55, "percussion": 0.6, "tension": 0.55},
	"defense": {"drone": 0.55, "percussion": 0.78, "tension": 0.82},
	"extract": {"drone": 0.5, "percussion": 0.32, "tension": 0.5},
	"debrief": {"drone": 0.35, "percussion": 0.0, "tension": 0.08},
}
const ALL_SOUNDS: Array[String] = [
	"weapon_rifle_m24", "weapon_rifle_30cal", "weapon_shotgun_12ga", "weapon_pistol_1911",
	"weapon_mg_browning", "enemy_rifle_shot", "enemy_mg_shot", "weapon_mg_burst",
	"reload_rifle", "reload_pistol", "reload_mg", "reload_shotgun", "bolt_cycle", "bolt_cycle_2", "bolt_cycle_3",
	"grenade_pin", "grenade_fuse", "empty_click", "ads_in",
	"impact_dirt", "impact_metal", "impact_wood", "impact_thud", "bullet_whiz_1", "bullet_whiz_2",
	"footstep_dirt_1", "footstep_dirt_2", "footstep_dirt_3", "footstep_dirt_crouch", "footstep_dirt_sprint",
	"footstep_duckboard_1", "footstep_duckboard_2", "footstep_duckboard_3",
	"jump_gear", "land_thud",
	"ui_hover", "ui_click", "ui_confirm", "ui_back", "ui_error",
	"radio_beep", "briefing_cue", "extraction_chime", "hold_progress_chime", "wave_warning",
	"amb_wind_loop", "amb_rain_loop", "amb_mud_loop", "amb_fire_loop", "amb_artillery_loop",
	"amb_remote_gunfire_loop",
	"event_artillery_1", "event_artillery_2", "event_remote_gunfire_1", "event_remote_gunfire_2",
	"event_shell_whistle_1", "event_shell_whistle_2",
	"music_drone_loop", "music_percussion_loop", "music_tension_loop",
	"music_extract_sting", "music_debrief_sting",
]
const SOUND_OVERRIDES := {
	"weapon_rifle_m24": {"volume_db": 1.0, "max_distance": 90.0, "unit_size": 8.0, "pitch_jitter": 0.035},
	"weapon_rifle_30cal": {"volume_db": 1.0, "max_distance": 92.0, "unit_size": 8.0, "pitch_jitter": 0.035},
	"weapon_shotgun_12ga": {"volume_db": 2.0, "max_distance": 70.0, "unit_size": 7.0, "pitch_jitter": 0.03},
	"weapon_pistol_1911": {"volume_db": -1.0, "max_distance": 55.0, "unit_size": 5.0, "pitch_jitter": 0.04},
	"weapon_mg_browning": {"volume_db": -2.5, "max_distance": 85.0, "unit_size": 7.0, "pitch_jitter": 0.05},
	"enemy_rifle_shot": {"volume_db": -1.0, "max_distance": 95.0, "unit_size": 9.0, "pitch_jitter": 0.04},
	"enemy_mg_shot": {"volume_db": -2.5, "max_distance": 90.0, "unit_size": 9.0, "pitch_jitter": 0.05},
	"weapon_mg_burst": {"volume_db": -2.5, "max_distance": 85.0, "unit_size": 7.0, "pitch_jitter": 0.05},
	"reload_rifle": {"volume_db": -4.0, "pitch_jitter": 0.03},
	"reload_pistol": {"volume_db": -4.0, "pitch_jitter": 0.03},
	"reload_mg": {"volume_db": -3.0, "pitch_jitter": 0.03},
	"reload_shotgun": {"volume_db": -4.0, "pitch_jitter": 0.03},
	"bolt_cycle": {"volume_db": -5.0, "pitch_jitter": 0.03},
	"bolt_cycle_2": {"volume_db": -5.0, "pitch_jitter": 0.03},
	"bolt_cycle_3": {"volume_db": -5.0, "pitch_jitter": 0.03},
	"grenade_pin": {"volume_db": -4.0, "max_distance": 30.0, "unit_size": 3.0, "pitch_jitter": 0.04},
	"grenade_fuse": {"volume_db": -6.0, "max_distance": 30.0, "unit_size": 3.0, "pitch_jitter": 0.04},
	"empty_click": {"volume_db": -2.0, "pitch_jitter": 0.02},
	"ads_in": {"volume_db": -9.0, "pitch_jitter": 0.02},
	"impact_dirt": {"volume_db": -3.0, "max_distance": 45.0, "unit_size": 4.0, "pitch_jitter": 0.08},
	"impact_metal": {"volume_db": -2.0, "max_distance": 50.0, "unit_size": 4.5, "pitch_jitter": 0.08},
	"impact_wood": {"volume_db": -2.5, "max_distance": 45.0, "unit_size": 4.0, "pitch_jitter": 0.08},
	"impact_thud": {"volume_db": -1.5, "max_distance": 42.0, "unit_size": 3.5, "pitch_jitter": 0.07},
	"bullet_whiz_1": {"volume_db": -3.0, "max_distance": 24.0, "unit_size": 2.4, "pitch_jitter": 0.09},
	"bullet_whiz_2": {"volume_db": -3.0, "max_distance": 24.0, "unit_size": 2.4, "pitch_jitter": 0.09},
	"footstep_dirt_1": {"volume_db": -5.0, "max_distance": 26.0, "unit_size": 2.0, "pitch_jitter": 0.07},
	"footstep_dirt_2": {"volume_db": -5.0, "max_distance": 26.0, "unit_size": 2.0, "pitch_jitter": 0.07},
	"footstep_dirt_3": {"volume_db": -5.0, "max_distance": 26.0, "unit_size": 2.0, "pitch_jitter": 0.07},
	"footstep_dirt_crouch": {"volume_db": -11.0, "max_distance": 16.0, "unit_size": 1.6, "pitch_jitter": 0.06},
	"footstep_dirt_sprint": {"volume_db": -2.0, "max_distance": 32.0, "unit_size": 2.4, "pitch_jitter": 0.07},
	"footstep_duckboard_1": {"volume_db": -5.0, "max_distance": 26.0, "unit_size": 2.0, "pitch_jitter": 0.07},
	"footstep_duckboard_2": {"volume_db": -5.0, "max_distance": 26.0, "unit_size": 2.0, "pitch_jitter": 0.07},
	"footstep_duckboard_3": {"volume_db": -5.0, "max_distance": 26.0, "unit_size": 2.0, "pitch_jitter": 0.07},
	"jump_gear": {"volume_db": -8.0, "pitch_jitter": 0.04},
	"land_thud": {"volume_db": -1.0, "max_distance": 30.0, "unit_size": 3.0, "pitch_jitter": 0.05},
	"ui_hover": {"bus": "UI", "volume_db": -9.0, "pitch_jitter": 0.0},
	"ui_click": {"bus": "UI", "volume_db": -5.0, "pitch_jitter": 0.0},
	"ui_confirm": {"bus": "UI", "volume_db": -3.0, "pitch_jitter": 0.0},
	"ui_back": {"bus": "UI", "volume_db": -4.0, "pitch_jitter": 0.0},
	"ui_error": {"bus": "UI", "volume_db": -3.0, "pitch_jitter": 0.0},
	"radio_beep": {"bus": "UI", "volume_db": -6.0, "pitch_jitter": 0.0},
	"briefing_cue": {"bus": "SFX", "volume_db": -3.0, "pitch_jitter": 0.0},
	"extraction_chime": {"bus": "SFX", "volume_db": -2.0, "pitch_jitter": 0.0},
	"hold_progress_chime": {"bus": "SFX", "volume_db": -4.0, "pitch_jitter": 0.0},
	"wave_warning": {"bus": "SFX", "volume_db": -2.0, "pitch_jitter": 0.0},
	"amb_wind_loop": {"bus": "Ambient", "loop": true, "volume_db": 0.0},
	"amb_rain_loop": {"bus": "Ambient", "loop": true, "volume_db": 0.0},
	"amb_mud_loop": {"bus": "Ambient", "loop": true, "volume_db": 0.0},
	"amb_fire_loop": {"bus": "Ambient", "loop": true, "volume_db": 0.0},
	"amb_artillery_loop": {"bus": "Ambient", "loop": true, "volume_db": 0.0},
	"amb_remote_gunfire_loop": {"bus": "Ambient", "loop": true, "volume_db": 0.0},
	"event_artillery_1": {"bus": "Ambient", "volume_db": -3.0, "max_distance": 700.0, "unit_size": 40.0, "pitch_jitter": 0.04},
	"event_artillery_2": {"bus": "Ambient", "volume_db": -3.0, "max_distance": 700.0, "unit_size": 40.0, "pitch_jitter": 0.04},
	"event_remote_gunfire_1": {"bus": "Ambient", "volume_db": -6.0, "max_distance": 500.0, "unit_size": 30.0, "pitch_jitter": 0.05},
	"event_remote_gunfire_2": {"bus": "Ambient", "volume_db": -6.0, "max_distance": 500.0, "unit_size": 30.0, "pitch_jitter": 0.05},
	"event_shell_whistle_1": {"bus": "SFX", "volume_db": -2.0, "max_distance": 500.0, "unit_size": 30.0, "pitch_jitter": 0.02},
	"event_shell_whistle_2": {"bus": "SFX", "volume_db": -2.0, "max_distance": 500.0, "unit_size": 30.0, "pitch_jitter": 0.02},
	"music_drone_loop": {"bus": "Music", "loop": true, "volume_db": 0.0},
	"music_percussion_loop": {"bus": "Music", "loop": true, "volume_db": 0.0},
	"music_tension_loop": {"bus": "Music", "loop": true, "volume_db": 0.0},
	"music_extract_sting": {"bus": "Music", "volume_db": -3.0, "pitch_jitter": 0.0},
	"music_debrief_sting": {"bus": "Music", "volume_db": -3.0, "pitch_jitter": 0.0},
}


static func default_settings() -> Dictionary:
	return {
		"difficulty": "normal",
		"master_volume": 80.0,
		"music_volume": 55.0,
		"sfx_volume": 85.0,
		"ambient_volume": 65.0,
		"ui_volume": 70.0,
		"muted": false,
		"sound_enabled": true,
		"mouse_sensitivity": 1.0,
		"invert_y": false,
		"fov": FOV_DEFAULT,
		"fullscreen": true,
		"vsync": true,
		"high_contrast": false,
		"reduced_motion": false,
		"subtitles": true,
		"quality_preset": "high",
		"ui_scale": "100%",
		"keybinds": default_keybinds(),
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


static func _as_choice(value: Variant, fallback: String) -> String:
	if typeof(value) == TYPE_STRING:
		var text := str(value).strip_edges()
		if text != "":
			return text
	return fallback


static func normalize_settings(raw: Variant) -> Dictionary:
	var result := default_settings()
	var source: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	if source.has("difficulty") and typeof(source["difficulty"]) == TYPE_STRING:
		result["difficulty"] = str(source["difficulty"])
	for key in VOLUME_KEYS:
		var default_value := float(DEFAULT_VOLUMES[key])
		result[key] = clampf(_as_float(source.get(key, default_value), default_value), 0.0, 100.0)
	var muted := _as_bool(source.get("muted", false), false)
	if not source.has("muted") and source.has("sound_enabled"):
		muted = not _as_bool(source.get("sound_enabled", true), true)
	result["muted"] = muted
	result["sound_enabled"] = not muted
	var sens := _as_float(source.get("mouse_sensitivity", 1.0), 1.0)
	result["mouse_sensitivity"] = clampf(sens, SENS_MIN, SENS_MAX)
	result["invert_y"] = _as_bool(source.get("invert_y", false), false)
	var fov := _as_float(source.get("fov", FOV_DEFAULT), FOV_DEFAULT)
	result["fov"] = clampf(fov, FOV_MIN, FOV_MAX)
	result["fullscreen"] = _as_bool(source.get("fullscreen", true), true)
	result["vsync"] = _as_bool(source.get("vsync", true), true)
	result["high_contrast"] = _as_bool(source.get("high_contrast", false), false)
	result["reduced_motion"] = _as_bool(source.get("reduced_motion", false), false)
	result["subtitles"] = _as_bool(source.get("subtitles", true), true)
	result["quality_preset"] = _as_choice(source.get("quality_preset", "high"), "high")
	result["ui_scale"] = _as_choice(source.get("ui_scale", "100%"), "100%")
	result["keybinds"] = normalize_keybinds(source.get("keybinds", null))
	return result


static func default_keybinds() -> Dictionary:
	return {
		"move_forward": [KEY_W],
		"move_back": [KEY_S],
		"move_left": [KEY_A],
		"move_right": [KEY_D],
		"interact": [KEY_F],
		"crouch": [KEY_CTRL, KEY_C],
		"sprint": [KEY_SHIFT],
		"jump": [KEY_SPACE],
		"lean_left": [KEY_Q],
		"lean_right": [KEY_E],
	}


static func normalize_keybinds(raw: Variant) -> Dictionary:
	var result := default_keybinds()
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	var source: Dictionary = raw
	for action in KEYBIND_ACTIONS:
		if not source.has(action):
			continue
		var entry: Variant = source[action]
		var codes: Array = []
		if typeof(entry) == TYPE_ARRAY:
			for value in entry:
				if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
					var code := int(value)
					if code > 0 and not codes.has(code):
						codes.append(code)
				if codes.size() >= 2:
					break
		elif typeof(entry) == TYPE_INT or typeof(entry) == TYPE_FLOAT:
			var single := int(entry)
			if single > 0:
				codes.append(single)
		if not codes.is_empty():
			result[action] = codes
	return result


static func keybind_label(keycode: int) -> String:
	var label := OS.get_keycode_string(keycode)
	if label == "":
		return "KEY %d" % keycode
	return label


static func keybind_summary(binds: Dictionary, action: String) -> String:
	var codes: Array = binds.get(action, [])
	var parts: Array[String] = []
	for code in codes:
		parts.append(keybind_label(int(code)))
	return " / ".join(parts) if not parts.is_empty() else "UNBOUND"


static func apply_keybinds(raw: Variant, erase_missing: bool = true) -> Dictionary:
	var binds := normalize_keybinds(raw)
	for action in KEYBIND_ACTIONS:
		if not InputMap.has_action(action):
			continue
		if erase_missing:
			InputMap.action_erase_events(action)
		var codes: Array = binds.get(action, [])
		for code in codes:
			var event := InputEventKey.new()
			event.physical_keycode = int(code)
			InputMap.action_add_event(action, event)
	return binds


static func bus_for(sound_name: String) -> String:
	return str(sound_spec(sound_name).get("bus", "SFX"))


static func sound_path(sound_name: String) -> String:
	return AUDIO_DIR + sound_name + ".wav"


static func sound_spec(sound_name: String) -> Dictionary:
	var spec := {
		"name": sound_name,
		"file": AUDIO_DIR + sound_name + ".wav",
		"bus": "SFX",
		"volume_db": 0.0,
		"max_distance": 80.0,
		"unit_size": 6.0,
		"pitch_jitter": 0.05,
		"gain_jitter_db": 1.0,
		"loop": false,
		"priority": 1.0,
	}
	if SOUND_OVERRIDES.has(sound_name):
		var overrides: Dictionary = SOUND_OVERRIDES[sound_name]
		for key in overrides.keys():
			spec[key] = overrides[key]
	if sound_name.ends_with("_loop"):
		spec["loop"] = true
		spec["pitch_jitter"] = 0.0
		spec["gain_jitter_db"] = 0.0
	return spec


static func volume_key_for_bus(bus_name: String) -> String:
	return str(BUS_VOLUME_KEYS.get(bus_name, "master_volume"))


static func bus_percent(settings: Dictionary, bus_name: String) -> float:
	var key := volume_key_for_bus(bus_name)
	return clampf(_as_float(settings.get(key, 100.0), 100.0), 0.0, 100.0)


static func bus_volume_db(settings: Dictionary, bus_name: String) -> float:
	var muted := _as_bool(settings.get("muted", false), false)
	var percent := bus_percent(settings, bus_name)
	if muted or percent <= 0.0:
		return -80.0
	return linear_to_db(clampf(percent / 100.0, 0.0001, 1.0))


static func music_layer_gains(state: String) -> Dictionary:
	var gains: Dictionary = MUSIC_STATE_GAINS.get(state, MUSIC_STATE_GAINS["silent"])
	return gains.duplicate(true)


static func music_states() -> Array:
	return MUSIC_STATE_GAINS.keys()


static func ambient_gains(state: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in AMBIENT_LAYERS.keys():
		var value := _as_float(state.get(key, 0.0), 0.0)
		result[key] = clampf(value, 0.0, 1.0)
	return result


static func weapon_sound(weapon_id: String) -> String:
	var key := weapon_id
	if key == "":
		key = "rifle_m24"
	if ALL_SOUNDS.has("weapon_" + key):
		return "weapon_" + key
	return "weapon_rifle_m24"


static func reload_sound(weapon_id: String) -> String:
	match weapon_id:
		"pistol_1911":
			return "reload_pistol"
		"mg_browning":
			return "reload_mg"
		"shotgun_12ga":
			return "reload_shotgun"
		_:
			return "reload_rifle"


static func enemy_fire_sound(enemy_id: String) -> String:
	if enemy_id == "german_machine_gunner" or enemy_id == "ally_mg_gunner":
		return "enemy_mg_shot"
	return "enemy_rifle_shot"


static func footstep_sound(crouched: bool, sprinting: bool, variant_index: int) -> String:
	if crouched:
		return "footstep_dirt_crouch"
	if sprinting:
		return "footstep_dirt_sprint"
	return "footstep_dirt_%d" % (1 + posmod(variant_index, 3))


static func whiz_sound(variant_index: int) -> String:
	return "bullet_whiz_1" if posmod(variant_index, 2) == 0 else "bullet_whiz_2"


static func impact_sound(enemy_hit: bool, on_ground: bool, variant_index: int) -> String:
	if enemy_hit:
		return "impact_thud"
	if on_ground:
		return "impact_dirt"
	if posmod(variant_index, 3) == 0:
		return "impact_wood"
	return "impact_metal"


static func ui_sound_for_button(variant: String, text: String) -> String:
	var lower := text.to_lower()
	if variant == "primary":
		return "ui_confirm"
	if variant == "danger":
		return "ui_error"
	if lower.begins_with("back") or lower.begins_with("return") or lower.begins_with("main menu") or lower.begins_with("cancel") or lower.begins_with("quit"):
		return "ui_back"
	return "ui_click"


static func music_sting_for_result(result: String) -> String:
	if result == "completed":
		return "music_extract_sting"
	return "music_debrief_sting"
