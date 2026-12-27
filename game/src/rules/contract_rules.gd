class_name ContractRules
extends RefCounted

## Contract offering/deployment rules (GDScript runtime port).

const HARD_CONTRACT_CHANCE: float = 0.40
const MIN_OFFERING_OPTIONS: int = 2
const MAX_OFFERING_OPTIONS: int = 3
const MAX_REWARD_BONUS: float = 0.50


static func reward_multiplier_for_level(player_level: int) -> float:
	var level := maxi(1, player_level)
	return 1.0 + minf(MAX_REWARD_BONUS, float(level - 1) * 0.10)


static func risk_label(contract: ContractData) -> String:
	if contract == null or contract.difficulty_hidden:
		return "???"
	return "HARD" if contract.is_hard else "STANDARD"


static func reward_label(contract: ContractData) -> String:
	if contract == null or contract.reward_hidden:
		return "???"
	return "x%.2f" % contract.reward_multiplier


static func _unique_mission_ids(mission_ids: Array) -> Array[String]:
	var pool: Array[String] = []
	for raw in mission_ids:
		var mission_id := str(raw)
		if mission_id != "" and not pool.has(mission_id):
			pool.append(mission_id)
	return pool


static func generate_offering(
	player_level: int = 1, rng: RandomNumberGenerator = null, era: String = "wwii", count: int = -1,
	mission_ids: Array = []
) -> Array[ContractData]:
	var r := rng
	if r == null:
		r = RandomNumberGenerator.new()
		r.randomize()
	var n := count
	if n < 0:
		n = r.randi_range(MIN_OFFERING_OPTIONS, MAX_OFFERING_OPTIONS)
	n = clampi(n, MIN_OFFERING_OPTIONS, MAX_OFFERING_OPTIONS)
	var multiplier := reward_multiplier_for_level(player_level)
	var pool := _unique_mission_ids(mission_ids)
	if pool.size() >= MIN_OFFERING_OPTIONS:
		n = mini(n, pool.size())
	for i in range(pool.size() - 1, 0, -1):
		var swap_index := r.randi_range(0, i)
		var swap_id := pool[i]
		pool[i] = pool[swap_index]
		pool[swap_index] = swap_id
	var options: Array[ContractData] = []
	var used_ids: Dictionary = {}
	for i in range(n):
		var is_hard := r.randf() < HARD_CONTRACT_CHANCE
		var mission_id := ""
		if not pool.is_empty():
			mission_id = pool[i % pool.size()]
		var option_id := "contract_%d" % i
		if mission_id != "":
			if used_ids.has(mission_id):
				option_id = "%s_%d" % [mission_id, i + 1]
			else:
				option_id = mission_id
		used_ids[option_id] = true
		options.append(ContractData.new(option_id, era, is_hard, multiplier, mission_id))
	return options
