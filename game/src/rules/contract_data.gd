class_name ContractData
extends RefCounted

## Contract option state.

var id: String
var era: String = "wwii"
var is_hard: bool = false
var reward_multiplier: float = 1.0
var difficulty_hidden: bool = true
var reward_hidden: bool = true
var mission_id: String = ""


func _init(
	p_id: String = "", p_era: String = "wwii", p_is_hard: bool = false, p_reward_multiplier: float = 1.0,
	p_mission_id: String = ""
) -> void:
	id = p_id
	era = p_era
	is_hard = p_is_hard
	reward_multiplier = p_reward_multiplier
	mission_id = p_mission_id


func reveal() -> Dictionary:
	difficulty_hidden = false
	reward_hidden = false
	return {
		"id": id,
		"era": era,
		"is_hard": is_hard,
		"reward_multiplier": reward_multiplier,
		"mission_id": mission_id,
	}
