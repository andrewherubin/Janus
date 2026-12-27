class_name StrategicMapRules
extends RefCounted

## Static data for the Cotentin tactical operations map shown on the Contracts page.
## Pin positions are normalized (0..1) placements on the stylized UI map and are
## keyed by mission id so offerings bind cleanly to historical locations.

const REGION_LABEL := "COTENTIN PENINSULA // NORMANDY"
const HISTORICAL_DATE := "JUNE 1944"
const DEFAULT_PIN_X := 0.5
const DEFAULT_PIN_Y := 0.5

const MISSION_PINS: Dictionary = {
	"wwii_patrol": {
		"x": 0.52,
		"y": 0.34,
		"label": "Sainte-Mère-Église",
		"short": "STE-MÈRE-ÉGLISE",
		"landmark": "Town Square",
	},
	"wwii_strongpoint": {
		"x": 0.20,
		"y": 0.48,
		"label": "Pointe du Hoc",
		"short": "POINTE DU HOC",
		"landmark": "Battery Ridge",
	},
	"wwii_woodland_ambush": {
		"x": 0.44,
		"y": 0.58,
		"label": "La Fière",
		"short": "LA FIÈRE",
		"landmark": "Causeway & Farmstead",
	},
	"wwii_supply_raid": {
		"x": 0.74,
		"y": 0.78,
		"label": "Vire",
		"short": "VIRE",
		"landmark": "Rail Marshalling Yard",
	},
}

const PIN_ORDER: Array[String] = [
	"wwii_patrol",
	"wwii_strongpoint",
	"wwii_woodland_ambush",
	"wwii_supply_raid",
]

const WEATHER_LABELS: Dictionary = {
	"overcast_dawn": "Overcast Dawn",
	"mud_rain": "Mud & Rain",
	"dusk_ember": "Dusk Embers",
	"misty_dawn": "Misty Dawn",
}

const TIME_LABELS: Dictionary = {
	"dawn": "Dawn",
	"day": "Day",
	"dusk": "Dusk",
	"night": "Night",
}


static func pin_position(mission_id: String) -> Vector2:
	var entry := pin_for_mission(mission_id)
	return Vector2(float(entry.get("x", DEFAULT_PIN_X)), float(entry.get("y", DEFAULT_PIN_Y)))


static func pin_for_mission(mission_id: String, mission_def: Dictionary = {}) -> Dictionary:
	if MISSION_PINS.has(mission_id):
		var known: Dictionary = (MISSION_PINS[mission_id] as Dictionary).duplicate(true)
		known["id"] = mission_id
		return known
	var fallback_label := str(mission_def.get("setting", "")).strip_edges()
	if fallback_label == "":
		fallback_label = "Unmapped Sector"
	return {
		"id": mission_id,
		"x": DEFAULT_PIN_X,
		"y": DEFAULT_PIN_Y,
		"label": fallback_label,
		"short": fallback_label.to_upper(),
		"landmark": "Sector",
	}


static func landmark_entries(missions: Dictionary = {}) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for mission_id in PIN_ORDER:
		var mission_def: Dictionary = {}
		if missions.has(mission_id) and typeof(missions[mission_id]) == TYPE_DICTIONARY:
			mission_def = missions[mission_id]
		var entry := pin_for_mission(mission_id, mission_def)
		entry["id"] = mission_id
		entries.append(entry)
	return entries


static func weather_label(weather_id: String) -> String:
	var key := weather_id.strip_edges()
	if WEATHER_LABELS.has(key):
		return str(WEATHER_LABELS[key])
	if key == "":
		return "Unknown"
	return key.replace("_", " ").capitalize()


static func time_label(time_id: String) -> String:
	var key := time_id.strip_edges().to_lower()
	if TIME_LABELS.has(key):
		return str(TIME_LABELS[key])
	if key == "":
		return "Unknown"
	return key.capitalize()


static func historical_date() -> String:
	return HISTORICAL_DATE


static func region_label() -> String:
	return REGION_LABEL
