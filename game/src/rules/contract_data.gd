class_name ContractData
extends RefCounted

## Contract option state for the active WW1 era (side-selectable).

var id: String
var era: String = "ww1"
var is_hard: bool = false
var reward_multiplier: float = 1.0
var difficulty_hidden: bool = true
var reward_hidden: bool = true
var mission_id: String = ""
var player_side: String = "british_commonwealth"


func _init(
	p_id: String = "", p_era: String = "ww1", p_is_hard: bool = false, p_reward_multiplier: float = 1.0,
	p_mission_id: String = "", p_player_side: String = "british_commonwealth"
) -> void:
	id = p_id
	era = p_era
	is_hard = p_is_hard
	reward_multiplier = p_reward_multiplier
	mission_id = p_mission_id
	player_side = p_player_side


func reveal() -> Dictionary:
	difficulty_hidden = false
	reward_hidden = false
	return {
		"id": id,
		"era": era,
		"is_hard": is_hard,
		"reward_multiplier": reward_multiplier,
		"mission_id": mission_id,
		"player_side": player_side,
	}
