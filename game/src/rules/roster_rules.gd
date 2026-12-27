class_name RosterRules
extends RefCounted

## Deterministic roster/recruitment rules (GDScript runtime port).

const COMMON_BASE_CHANCE: float = 0.80
const RARE_BASE_CHANCE: float = 1.0 / 15.0
const MAX_RARITY_BONUS: float = 0.20
const CLASS_CAPACITY: Dictionary = {
	"vanguard": 4,
	"marksman": 3,
	"support": 2,
	"specialist": 3,
}


static func get_class_capacity(class_type: String) -> int:
	return int(CLASS_CAPACITY.get(class_type, 3))


static func can_equip(class_type: String, current_item_count: int) -> bool:
	return current_item_count < get_class_capacity(class_type)


static func rarity_bonus(level: int) -> float:
	return minf(MAX_RARITY_BONUS, float(maxi(1, level) - 1) * 0.05)


static func rare_chance(_level: int = 1) -> float:
	return RARE_BASE_CHANCE


static func common_chance(level: int = 1) -> float:
	return COMMON_BASE_CHANCE - rarity_bonus(level)


static func uncommon_chance(level: int = 1) -> float:
	return 1.0 - common_chance(level) - rare_chance(level)


static func roll_for_rarity(rng: RandomNumberGenerator, level: int = 1) -> String:
	var roll := rng.randf()
	var rare := rare_chance(level)
	if roll < rare:
		return "rare"
	if roll < rare + common_chance(level):
		return "common"
	return "uncommon"


static func collect_used_names(roster: Array) -> Array:
	var used: Array = []
	for item in roster:
		if item is MercenaryData and not (item as MercenaryData).name.is_empty():
			used.append((item as MercenaryData).name)
	return used


static func collect_used_callsigns(roster: Array) -> Array:
	var used: Array = []
	for item in roster:
		if item is MercenaryData and not (item as MercenaryData).callsign.is_empty():
			used.append((item as MercenaryData).callsign)
	return used


static func recruit_merc(
	rng_seed: int = -1,
	level: int = 1,
	class_type: String = "vanguard",
	used_names: Array = [],
	used_callsigns: Array = []
) -> MercenaryData:
	if not CLASS_CAPACITY.has(class_type):
		push_error("Unknown class_type: %s" % class_type)
		return null

	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = int(rng_seed)
	else:
		rng.randomize()
	var rarity := roll_for_rarity(rng, level)
	var merc_uuid := "merc-%016x" % rng.randi() if rng_seed >= 0 else "merc-%s" % str(rng.randi())
	var merc := MercenaryData.new(merc_uuid, class_type, rarity, maxi(1, level))
	var identity := IdentityRules.generate(rng, class_type, used_names, used_callsigns)
	merc.name = str(identity.get("name", ""))
	merc.callsign = str(identity.get("callsign", ""))
	merc.origin = str(identity.get("origin", ""))
	merc.background = str(identity.get("background", ""))
	merc.skin_tone = str(identity.get("skin_tone", ""))
	merc.uniform_palette = str(identity.get("uniform_palette", ""))
	merc.helmet_variant = str(identity.get("helmet_variant", ""))
	merc.gear_variant = str(identity.get("gear_variant", ""))
	merc.model_variant = str(identity.get("model_variant", ""))
	merc.origin_era = str(identity.get("origin_era", ""))
	return merc
