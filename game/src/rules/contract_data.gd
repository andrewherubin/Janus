class_name ContractData
extends RefCounted

## Transparent contract option for the active era. All terms (risk, fee,
## optional bonus, intel) are visible upfront; there are no hidden flags and
## no player-level reward multiplier.

var id: String = ""
var era: String = "ww1"
var is_hard: bool = false
var mission_id: String = ""
var player_side: String = "british_commonwealth"
var base_fee: int = 120
var optional_bonus: int = 30
var optional_label: String = "optional objective"
var intel: String = ""
var risk: String = "standard"
var hard_modifiers: Array[String] = []
var era_time: String = ""
var location: String = ""
var label: String = ""
var no_lane_breach: bool = false
var all_waves_repelled: bool = false

var era_id: String:
	get:
		return era
	set(value):
		era = value
var side: String:
	get:
		return player_side
	set(value):
		player_side = value
var hard: bool:
	get:
		return is_hard
	set(value):
		is_hard = value
		risk = "hard" if is_hard else "standard"
var name: String:
	get:
		return label
	set(value):
		label = value


func _init(
	p_id: String = "",
	p_era: String = "ww1",
	p_is_hard: bool = false,
	p_mission_id: String = "",
	p_player_side: String = "british_commonwealth",
	p_terms: Dictionary = {}
) -> void:
	id = p_id
	era = p_era
	is_hard = p_is_hard
	mission_id = p_mission_id
	player_side = p_player_side
	risk = "hard" if is_hard else "standard"
	base_fee = 180 if is_hard else 120
	optional_bonus = 30
	label = mission_id
	for key in p_terms.keys():
		match str(key):
			"base_fee":
				base_fee = int(p_terms[key])
			"optional_bonus":
				optional_bonus = int(p_terms[key])
			"optional_label":
				optional_label = str(p_terms[key])
			"intel":
				intel = str(p_terms[key])
			"risk":
				risk = str(p_terms[key])
			"hard_modifiers":
				hard_modifiers.clear()
				if typeof(p_terms[key]) == TYPE_ARRAY:
					for item in (p_terms[key] as Array):
						hard_modifiers.append(str(item))
			"era_time":
				era_time = str(p_terms[key])
			"location":
				location = str(p_terms[key])
			"label":
				label = str(p_terms[key])
			"no_lane_breach":
				no_lane_breach = bool(p_terms[key])
			"all_waves_repelled":
				all_waves_repelled = bool(p_terms[key])


func fee() -> int:
	return base_fee


func terms() -> Dictionary:
	return {
		"contract_id": id,
		"mission_id": mission_id,
		"label": label,
		"era_id": era,
		"player_side": player_side,
		"risk": risk,
		"is_hard": is_hard,
		"fee": base_fee,
		"base_fee": base_fee,
		"optional_bonus": optional_bonus,
		"optional_label": optional_label,
		"intel": intel,
		"hard_modifiers": hard_modifiers.duplicate(),
		"era_time": era_time,
		"location": location,
	}
