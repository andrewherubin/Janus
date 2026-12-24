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


static func generate_offering(
	player_level: int = 1, rng: RandomNumberGenerator = null, era: String = "wwii", count: int = -1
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
	var options: Array[ContractData] = []
	for i in range(n):
		var is_hard := r.randf() < HARD_CONTRACT_CHANCE
		options.append(ContractData.new("contract_%d" % i, era, is_hard, multiplier))
	return options
