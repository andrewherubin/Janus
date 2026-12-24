class_name ProgressionRules
extends RefCounted

## XP and specialization rules (GDScript runtime port).

const BASE_XP: int = 100
const XP_GROWTH: float = 1.5
const SPECIALIZATION_REQUIREMENTS: Dictionary = {
	"vanguard": {"shield_mastery": 5, "weapon_specialist": 10},
	"marksman": {"aim_reflexes": 5, "shot_specialist": 10},
	"support": {"heal_specialist": 5, "supply_master": 10},
	"specialist": {"misc_mastery": 3, "specialist_ultimate": 6},
}


static func xp_needed_for_level(level: int) -> int:
	var lvl := maxi(1, level)
	return maxi(BASE_XP, int(float(BASE_XP) * pow(XP_GROWTH, float(lvl - 1))))


static func total_xp_for_level(level: int) -> int:
	var lvl := maxi(1, level)
	var total := 0
	for i in range(1, lvl):
		total += xp_needed_for_level(i)
	return total


static func add_xp(merc: MercenaryData, amount: int) -> bool:
	if amount < 0:
		push_error("amount must be non-negative")
		return false
	merc.xp += amount
	var leveled := false
	while merc.xp >= total_xp_for_level(merc.level + 1):
		merc.level += 1
		leveled = true
	return leveled


static func get_specialization_requirements(class_type: String) -> Dictionary:
	if SPECIALIZATION_REQUIREMENTS.has(class_type):
		return (SPECIALIZATION_REQUIREMENTS[class_type] as Dictionary).duplicate()
	return (SPECIALIZATION_REQUIREMENTS["specialist"] as Dictionary).duplicate()


static func check_specialization_unlock(merc: MercenaryData, specialization_id: String) -> bool:
	var requirements := get_specialization_requirements(merc.class_type)
	if not requirements.has(specialization_id):
		return false
	return merc.level >= int(requirements[specialization_id])
