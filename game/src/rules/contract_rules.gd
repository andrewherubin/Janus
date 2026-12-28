class_name ContractRules
extends RefCounted

## Contract offering/deployment rules (GDScript runtime port).

const HARD_CONTRACT_CHANCE: float = 0.40
const MIN_OFFERING_OPTIONS: int = 2
const MAX_OFFERING_OPTIONS: int = 3
const MAX_REWARD_BONUS: float = 0.50
const ACTIVE_ERA: String = "ww1"
const DEFAULT_PLAYER_SIDE: String = "british_commonwealth"
const PLAYER_SIDES: Array[String] = ["british_commonwealth", "german_empire"]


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


static func side_label(contract: ContractData) -> String:
	if contract == null or contract.player_side == "":
		return "UNKNOWN"
	return side_label_for(contract.player_side)


static func side_label_for(side: String) -> String:
	match side:
		"british_commonwealth":
			return "BRITISH COMMONWEALTH"
		"german_empire":
			return "GERMAN EMPIRE"
		"":
			return "UNKNOWN"
		_:
			return side.replace("_", " ").to_upper()


static func side_short_label(contract: ContractData) -> String:
	if contract == null:
		return "UNKNOWN"
	return side_short_label_for(contract.player_side)


static func side_short_label_for(side: String) -> String:
	match side:
		"british_commonwealth":
			return "BRITISH"
		"german_empire":
			return "GERMAN"
		_:
			return "UNKNOWN"


static func side_faction(side: String) -> String:
	return "german" if side == "german_empire" else "british"


static func side_color(side: String) -> Color:
	return ContractRules.side_color_for(side)


static func side_color_for(side: String) -> Color:
	if side == "german_empire":
		return Color(0.44, 0.53, 0.51, 1.0)
	if side == "british_commonwealth":
		return Color(0.68, 0.55, 0.29, 1.0)
	return Color(0.55, 0.50, 0.38, 1.0)


static func side_color_for_contract(contract: ContractData) -> Color:
	return side_color_for(contract.player_side if contract != null else "")


static func _unique_mission_ids(mission_ids: Array) -> Array[String]:
	var pool: Array[String] = []
	for raw in mission_ids:
		var mission_id := str(raw)
		if mission_id != "" and not pool.has(mission_id):
			pool.append(mission_id)
	return pool


static func _unique_sides(player_sides: Array) -> Array[String]:
	var pool: Array[String] = []
	if player_sides.is_empty():
		for side in PLAYER_SIDES:
			pool.append(side)
		return pool
	for raw in player_sides:
		var side := str(raw)
		if PLAYER_SIDES.has(side) and not pool.has(side):
			pool.append(side)
	return pool


static func generate_offering(
	player_level: int = 1, rng: RandomNumberGenerator = null, era: String = "ww1", count: int = -1,
	mission_ids: Array = [], player_sides: Array = []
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
	var side_pool: Array[String] = [DEFAULT_PLAYER_SIDE]
	if era == ACTIVE_ERA:
		side_pool = _unique_sides(player_sides)
		if side_pool.is_empty():
			side_pool = [DEFAULT_PLAYER_SIDE]
		for i in range(side_pool.size() - 1, 0, -1):
			var side_swap := r.randi_range(0, i)
			var side_value := side_pool[i]
			side_pool[i] = side_pool[side_swap]
			side_pool[side_swap] = side_value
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
		var side := side_pool[i % side_pool.size()] if era == ACTIVE_ERA else DEFAULT_PLAYER_SIDE
		options.append(ContractData.new(option_id, era, is_hard, multiplier, mission_id, side))
	return options
