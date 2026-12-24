extends Node

## Minimal runtime game state for the playable loop.

var player_level: int = 1
var roster: Array[MercenaryData] = []
var active_contract: ContractData = null
var objectives: Array[ObjectiveData] = []
var mission_started: bool = false
var last_result: String = ""


func _ready() -> void:
	if roster.is_empty():
		roster.append(RosterRules.recruit_merc(1, 1, "vanguard"))


func ensure_roster() -> void:
	if roster.is_empty():
		roster.append(RosterRules.recruit_merc(int(Time.get_unix_time_from_system()), 1, "vanguard"))


func new_contracts() -> Array[ContractData]:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return ContractRules.generate_offering(player_level, rng, "wwii", -1)


func start_mission(contract: ContractData) -> void:
	active_contract = contract
	if active_contract != null:
		active_contract.reveal()
	objectives = MissionRules.default_objectives(active_contract.id if active_contract != null else "contract")
	mission_started = true
	for merc in roster:
		if merc.state == "dead":
			continue
		merc.state = "active"
		merc.health = merc.max_health
		merc.bleed_timer = 0.0
	for obj in objectives:
		obj.completed_mercs.clear()


func complete_objective(objective_id: String) -> bool:
	var ok := false
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.complete_objective(objectives, objective_id, merc.merc_uuid, mission_started):
			ok = true
	return ok


func can_extract() -> bool:
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.attempt_extraction(objectives, merc.merc_uuid, mission_started):
			return true
	return false


func extract_all() -> String:
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.attempt_extraction(objectives, merc.merc_uuid, mission_started):
			CombatRules.extract_merc(merc)
		else:
			merc.state = "active"
	last_result = MissionRules.determine_end_state(roster)
	if last_result == "completed" or last_result == "partial":
		for merc in roster:
			if merc.state == "extracted":
				ProgressionRules.add_xp(merc, 120)
	mission_started = false
	return last_result
