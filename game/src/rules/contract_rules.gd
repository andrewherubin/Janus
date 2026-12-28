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
	return side_label_for(contract.player_side, contract.era)


static func side_label_for(side: String, era: String = "") -> String:
	if side == "":
		return "UNKNOWN"
	var resolved_era := era if era.strip_edges() != "" else EraProfile.default_era_id()
	if EraProfile.has_era(resolved_era):
		return EraProfile.side_label(resolved_era, side)
	return side.replace("_", " ").to_upper()


static func side_short_label(contract: ContractData) -> String:
	if contract == null:
		return "UNKNOWN"
	return side_short_label_for(contract.player_side, contract.era)


static func side_short_label_for(side: String, era: String = "") -> String:
	if side == "":
		return "UNKNOWN"
	var resolved_era := era if era.strip_edges() != "" else EraProfile.default_era_id()
	if EraProfile.has_era(resolved_era):
		return EraProfile.side_short_label(resolved_era, side)
	return side.replace("_", " ").to_upper()


static func side_faction(side: String, era: String = "") -> String:
	var resolved_era := era if era.strip_edges() != "" else EraProfile.default_era_id()
	if EraProfile.has_era(resolved_era):
		return EraProfile.side_faction(resolved_era, side)
	return side


static func side_color(side: String, era: String = "") -> Color:
	return ContractRules.side_color_for(side, era)


static func side_color_for(side: String, era: String = "") -> Color:
	var resolved_era := era if era.strip_edges() != "" else EraProfile.default_era_id()
	if EraProfile.has_era(resolved_era):
		return EraProfile.side_color(resolved_era, side)
	return Color(0.55, 0.50, 0.38, 1.0)


static func side_color_for_contract(contract: ContractData) -> Color:
	return side_color_for(
		contract.player_side if contract != null else "",
		contract.era if contract != null else ""
	)


static func _unique_mission_ids(mission_ids: Array) -> Array[String]:
	var pool: Array[String] = []
	for raw in mission_ids:
		var mission_id := str(raw)
		if mission_id != "" and not pool.has(mission_id):
			pool.append(mission_id)
	return pool


static func _unique_sides(player_sides: Array, era: String = "") -> Array[String]:
	var allowed := EraProfile.player_sides(era if era != "" else EraProfile.default_era_id())
	var pool: Array[String] = []
	if player_sides.is_empty():
		for side in allowed:
			pool.append(side)
		return pool
	for raw in player_sides:
		var side := str(raw)
		if allowed.has(side) and not pool.has(side):
			pool.append(side)
	return pool


static func generate_offering(
	player_level: int = 1, rng: RandomNumberGenerator = null, era: String = "", count: int = -1,
	mission_ids: Array = [], player_sides: Array = []
) -> Array[ContractData]:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = EraProfile.default_era_id()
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
	var default_side := EraProfile.default_side(resolved_era)
	var side_pool: Array[String] = _unique_sides(player_sides, resolved_era)
	if side_pool.is_empty():
		side_pool = [default_side]
	if side_pool.size() > 1:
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
		var side := side_pool[i % side_pool.size()] if side_pool.size() > 0 else default_side
		options.append(ContractData.new(option_id, resolved_era, is_hard, multiplier, mission_id, side))
	return options
