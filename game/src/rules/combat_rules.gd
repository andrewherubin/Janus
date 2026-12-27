class_name CombatRules
extends RefCounted

## Deterministic combat rules (GDScript runtime port).

const DOWNED_THRESHOLD: float = 0.25
const REVIVE_MAX_HEAL: int = 50
const REVIVE_HEALTH_COST: int = 25
const ARMOR_REDUCTION_PER_POINT: float = 0.25


static func calculate_base_damage(weapon: WeaponData, rng: RandomNumberGenerator) -> int:
	var roll := rng.randf_range(float(weapon.damage_min), float(weapon.damage_max))
	return maxi(1, int(roll))


static func apply_armor_reduction(base_damage: int, armor_value: float) -> int:
	var reduced := float(base_damage) - (float(base_damage) * ARMOR_REDUCTION_PER_POINT * armor_value)
	return maxi(1, int(reduced))


static func check_friendly_fire(_attacker_id: String, _target_id: String) -> bool:
	return false


static func is_downed_health(health: int, max_health: int) -> bool:
	return float(health) < float(max_health) * DOWNED_THRESHOLD


static func is_downed(merc: MercenaryData) -> bool:
	return is_downed_health(merc.health, merc.max_health)


static func update_bleed_timer(merc: MercenaryData, delta: float) -> void:
	merc.bleed_timer = maxf(0.0, merc.bleed_timer - delta)
	if merc.bleed_timer <= 0.0 and merc.state != "extracted":
		merc.state = "dead"


static func can_revive_class(class_type: String) -> bool:
	return class_type == "support"


static func can_revive(merc: MercenaryData) -> bool:
	return can_revive_class(merc.class_type)


static func revive_health_result(reviver_health: int, target_health: int, target_max_health: int) -> Dictionary:
	var heal := mini(REVIVE_MAX_HEAL, maxi(0, target_max_health - target_health))
	return {
		"reviver_health": maxi(0, reviver_health - REVIVE_HEALTH_COST),
		"target_health": target_health + heal,
		"heal": heal,
	}


static func perform_revive(reviver: MercenaryData, target: MercenaryData) -> bool:
	if not can_revive(reviver):
		return false
	if reviver.state == "dead" or target.state == "dead":
		return false
	if not is_downed(target):
		return false
	if reviver.health <= REVIVE_HEALTH_COST:
		return false
	var result := revive_health_result(reviver.health, target.health, target.max_health)
	reviver.health = int(result["reviver_health"])
	target.health = int(result["target_health"])
	return true


static func kill_merc(merc: MercenaryData) -> void:
	merc.health = 0
	merc.state = "dead"


static func extract_merc(merc: MercenaryData) -> void:
	if merc.state != "dead":
		merc.state = "extracted"
