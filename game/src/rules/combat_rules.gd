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


static func is_downed(merc: MercenaryData) -> bool:
	return float(merc.health) < float(merc.max_health) * DOWNED_THRESHOLD


static func update_bleed_timer(merc: MercenaryData, delta: float) -> void:
	merc.bleed_timer = maxf(0.0, merc.bleed_timer - delta)
	if merc.bleed_timer <= 0.0 and merc.state != "extracted":
		merc.state = "dead"


static func can_revive(merc: MercenaryData) -> bool:
	return merc.class_type == "support"


static func perform_revive(reviver: MercenaryData, target: MercenaryData) -> bool:
	if not can_revive(reviver):
		return false
	if reviver.state == "dead" or target.state == "dead":
		return false
	if not is_downed(target):
		return false
	if reviver.health <= REVIVE_HEALTH_COST:
		return false

	reviver.health -= REVIVE_HEALTH_COST
	var heal := mini(REVIVE_MAX_HEAL, target.max_health - target.health)
	target.health += heal
	return true


static func kill_merc(merc: MercenaryData) -> void:
	merc.health = 0
	merc.state = "dead"


static func extract_merc(merc: MercenaryData) -> void:
	if merc.state != "dead":
		merc.state = "extracted"
