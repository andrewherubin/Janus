class_name StrategicMapRules
extends RefCounted

## Static data for the WW1 Ancre/Juniper trench-sector operations map shown on
## the Orders page. Pin and landmark positions are normalized (0..1) placements
## on the stylized trench map: top is the German rear, bottom is the British
## rear, with opposing front lines and No Man's Land in the middle.

const REGION_LABEL := "ANCRE // SOMME"
const HISTORICAL_DATE := "SEPTEMBER 1916"
const SECTOR_LABEL := "JUNIPER TRENCH"
const MAP_ID := "ancre_trois_tilleuls"
const POCKET_ID := "juniper_pocket"
const DEFAULT_PIN_X := 0.5
const DEFAULT_PIN_Y := 0.5
const DEFAULT_SIDE := "british_commonwealth"

const BRITISH_FRONT_LINE: Array = [
	Vector2(0.06, 0.66), Vector2(0.14, 0.63), Vector2(0.20, 0.68),
	Vector2(0.27, 0.65), Vector2(0.34, 0.70), Vector2(0.41, 0.66),
	Vector2(0.48, 0.71), Vector2(0.55, 0.67), Vector2(0.62, 0.72),
	Vector2(0.69, 0.68), Vector2(0.76, 0.72), Vector2(0.83, 0.69),
	Vector2(0.89, 0.73), Vector2(0.94, 0.69),
]
const GERMAN_FRONT_LINE: Array = [
	Vector2(0.06, 0.34), Vector2(0.13, 0.37), Vector2(0.20, 0.32),
	Vector2(0.27, 0.36), Vector2(0.34, 0.31), Vector2(0.41, 0.35),
	Vector2(0.48, 0.30), Vector2(0.55, 0.34), Vector2(0.62, 0.29),
	Vector2(0.69, 0.33), Vector2(0.76, 0.29), Vector2(0.83, 0.34),
	Vector2(0.90, 0.31), Vector2(0.94, 0.34),
]
const BRITISH_SUPPORT_LINE: Array = [
	Vector2(0.10, 0.84), Vector2(0.22, 0.80), Vector2(0.34, 0.85),
	Vector2(0.46, 0.81), Vector2(0.58, 0.86), Vector2(0.70, 0.82),
	Vector2(0.82, 0.86), Vector2(0.92, 0.83),
]
const GERMAN_SUPPORT_LINE: Array = [
	Vector2(0.08, 0.18), Vector2(0.20, 0.15), Vector2(0.32, 0.20),
	Vector2(0.44, 0.16), Vector2(0.56, 0.21), Vector2(0.68, 0.17),
	Vector2(0.80, 0.21), Vector2(0.92, 0.17),
]
const NO_MANS_LAND_TOP_Y := 0.36
const NO_MANS_LAND_BOTTOM_Y := 0.66

const COMMUNICATION_TRENCHES: Array = [
	[Vector2(0.22, 0.80), Vector2(0.20, 0.68)],
	[Vector2(0.50, 0.82), Vector2(0.48, 0.71)],
	[Vector2(0.78, 0.83), Vector2(0.76, 0.72)],
	[Vector2(0.20, 0.15), Vector2(0.20, 0.32)],
	[Vector2(0.48, 0.16), Vector2(0.48, 0.30)],
	[Vector2(0.76, 0.17), Vector2(0.76, 0.29)],
]
const WIRE_BELTS: Array = [
	[Vector2(0.12, 0.60), Vector2(0.38, 0.60)],
	[Vector2(0.62, 0.60), Vector2(0.90, 0.60)],
	[Vector2(0.10, 0.40), Vector2(0.36, 0.40)],
	[Vector2(0.60, 0.40), Vector2(0.90, 0.40)],
]
const SUNKEN_ROAD: Array = [
	Vector2(0.02, 0.52), Vector2(0.18, 0.50), Vector2(0.34, 0.53),
	Vector2(0.50, 0.47), Vector2(0.66, 0.50), Vector2(0.82, 0.47),
	Vector2(0.98, 0.51),
]
const CRATER_MARKS: Array = [
	Vector2(0.16, 0.46), Vector2(0.22, 0.54), Vector2(0.27, 0.48),
	Vector2(0.31, 0.55), Vector2(0.36, 0.49), Vector2(0.41, 0.56),
	Vector2(0.46, 0.47), Vector2(0.52, 0.54), Vector2(0.57, 0.48),
	Vector2(0.62, 0.55), Vector2(0.67, 0.45), Vector2(0.71, 0.54),
	Vector2(0.76, 0.47), Vector2(0.80, 0.58), Vector2(0.85, 0.49),
	Vector2(0.89, 0.56),
]

const SECTOR_LANDMARKS: Array[Dictionary] = [
	{
		"id": "ferme_des_trois_tilleuls",
		"label": "Ferme des Trois Tilleuls",
		"short": "TROIS TILLEULS",
		"kind": "ruin",
		"x": 0.69,
		"y": 0.47,
		"side": "neutral",
	},
	{
		"id": "flooded_crater_basin",
		"label": "Flooded Crater Basin",
		"short": "CRATER BASIN",
		"kind": "crater",
		"x": 0.30,
		"y": 0.55,
		"side": "neutral",
	},
	{
		"id": "juniper_pillbox",
		"label": "Strongpoint Pillbox",
		"short": "PILLBOX",
		"kind": "pillbox",
		"x": 0.58,
		"y": 0.33,
		"side": "german_empire",
	},
	{
		"id": "ruined_mill_ancre",
		"label": "Ruined Mill / Château",
		"short": "RUINED MILL",
		"kind": "mill",
		"x": 0.81,
		"y": 0.19,
		"side": "german_empire",
	},
	{
		"id": "aid_post_dugout",
		"label": "Aid Post Dugout",
		"short": "AID POST",
		"kind": "aid_post",
		"x": 0.20,
		"y": 0.80,
		"side": "british_commonwealth",
	},
	{
		"id": "orchard_stumps",
		"label": "Shattered Orchard",
		"short": "ORCHARD",
		"kind": "orchard",
		"x": 0.86,
		"y": 0.57,
		"side": "neutral",
	},
	{
		"id": "shattered_tree_lone",
		"label": "Lone Pollard Willow",
		"short": "WILLOW",
		"kind": "tree",
		"x": 0.10,
		"y": 0.43,
		"side": "neutral",
	},
]

const MISSION_PINS_BY_SIDE: Dictionary = {
	"ww1_over_the_top": {
		"british_commonwealth": {
			"x": 0.58,
			"y": 0.30,
			"label": "Juniper Trench",
			"short": "OVER THE TOP",
			"landmark": "Strongpoint Pillbox",
		},
		"german_empire": {
			"x": 0.42,
			"y": 0.70,
			"label": "Juniper Trench",
			"short": "OVER THE TOP",
			"landmark": "British Forward Strongpoint",
		},
	},
	"ww1_stand_to": {
		"british_commonwealth": {
			"x": 0.34,
			"y": 0.68,
			"label": "Juniper Trench",
			"short": "STAND-TO",
			"landmark": "Forward Fire Bays",
		},
		"german_empire": {
			"x": 0.66,
			"y": 0.30,
			"label": "Juniper Trench",
			"short": "STAND-TO",
			"landmark": "German Forward Fire Bays",
		},
	},
}

const MISSION_PINS: Dictionary = {
	"ww1_over_the_top": {
		"x": 0.58,
		"y": 0.30,
		"label": "Juniper Trench",
		"short": "OVER THE TOP",
		"landmark": "Strongpoint Pillbox",
	},
	"ww1_stand_to": {
		"x": 0.34,
		"y": 0.68,
		"label": "Juniper Trench",
		"short": "STAND-TO",
		"landmark": "Forward Fire Bays",
	},
}

const PIN_ORDER: Array[String] = [
	"ww1_over_the_top",
	"ww1_stand_to",
]

const WEATHER_LABELS: Dictionary = {
	"overcast_dawn": "Overcast Dawn",
	"mud_rain": "Mud & Rain",
	"dusk_ember": "Dusk Embers",
	"misty_dawn": "Misty Dawn",
	"overcast": "Overcast",
	"mist": "Mist",
	"rain": "Rain",
}

const TIME_LABELS: Dictionary = {
	"dawn": "Dawn",
	"day": "Day",
	"dusk": "Dusk",
	"night": "Night",
}


static func _normalize_side(player_side: String) -> String:
	return "german_empire" if player_side == "german_empire" else "british_commonwealth"


static func pin_position(mission_id: String, player_side: String = DEFAULT_SIDE) -> Vector2:
	var entry := pin_for_mission(mission_id, {}, player_side)
	return Vector2(float(entry.get("x", DEFAULT_PIN_X)), float(entry.get("y", DEFAULT_PIN_Y)))


static func pin_for_mission(mission_id: String, mission_def: Dictionary = {}, player_side: String = "") -> Dictionary:
	var side := _normalize_side(player_side)
	if side == DEFAULT_SIDE and player_side == "" and mission_def.has("anchor_side"):
		side = _normalize_side(str(mission_def.get("anchor_side", DEFAULT_SIDE)))
	if MISSION_PINS_BY_SIDE.has(mission_id):
		var side_pins: Dictionary = MISSION_PINS_BY_SIDE[mission_id]
		var raw: Dictionary = side_pins.get(side, side_pins.get(DEFAULT_SIDE, {})) as Dictionary
		var known: Dictionary = raw.duplicate(true)
		known["id"] = mission_id
		known["side"] = side
		known["side_label"] = ContractRules.side_short_label_for(side)
		known["side_color"] = ContractRules.side_color_for(side)
		return known
	if MISSION_PINS.has(mission_id):
		var base: Dictionary = (MISSION_PINS[mission_id] as Dictionary).duplicate(true)
		base["id"] = mission_id
		base["side"] = side
		base["side_label"] = ContractRules.side_short_label_for(side)
		base["side_color"] = ContractRules.side_color_for(side)
		return base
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
		"side": side,
		"side_label": ContractRules.side_short_label_for(side),
		"side_color": ContractRules.side_color_for(side),
	}


static func landmark_entries(missions: Dictionary = {}, player_side: String = "") -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for mission_id in PIN_ORDER:
		var mission_def: Dictionary = {}
		if missions.has(mission_id) and typeof(missions[mission_id]) == TYPE_DICTIONARY:
			mission_def = missions[mission_id]
		var entry := pin_for_mission(mission_id, mission_def, player_side)
		entry["id"] = mission_id
		entries.append(entry)
	return entries


static func sector_landmarks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw in SECTOR_LANDMARKS:
		out.append((raw as Dictionary).duplicate(true))
	return out


static func front_lines() -> Dictionary:
	return {
		"british_front": BRITISH_FRONT_LINE.duplicate(),
		"german_front": GERMAN_FRONT_LINE.duplicate(),
		"british_support": BRITISH_SUPPORT_LINE.duplicate(),
		"german_support": GERMAN_SUPPORT_LINE.duplicate(),
		"no_mans_land_top": NO_MANS_LAND_TOP_Y,
		"no_mans_land_bottom": NO_MANS_LAND_BOTTOM_Y,
		"communication_trenches": COMMUNICATION_TRENCHES.duplicate(true),
		"wire_belts": WIRE_BELTS.duplicate(true),
		"sunken_road": SUNKEN_ROAD.duplicate(),
		"craters": CRATER_MARKS.duplicate(),
	}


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


static func sector_label() -> String:
	return SECTOR_LABEL
