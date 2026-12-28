class_name CombatRules
extends RefCounted

## Deterministic combat/revive rules (GDScript runtime port). Revive is
## capability-gated: any resolved mercenary with effective aid >= 2 (medical
## kit or Stretcher-Bearer trait grant) can revive; there is no class check.

const DOWNED_THRESHOLD: float = 0.25
const REVIVE_MAX_HEAL: int = 50
const REVIVE_HEALTH_COST: int = 25
const REVIVE_BLEEDOUT_SECONDS: float = 30.0
const REVIVE_CHANNEL_STANDARD_S: float = 4.0
const REVIVE_CHANNEL_TRAIT_S: float = 3.0
const REVIVE_AID_THRESHOLD: float = 2.0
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


static func revive_health_result(reviver_health: int, target_health: int, target_max_health: int) -> Dictionary:
	var heal := mini(REVIVE_MAX_HEAL, maxi(0, target_max_health - target_health))
	return {
		"reviver_health": maxi(0, reviver_health - REVIVE_HEALTH_COST),
		"target_health": target_health + heal,
		"heal": heal,
	}


static func can_revive_capabilities(capabilities: Dictionary) -> bool:
	return float(capabilities.get("aid", 0.0)) + 1e-9 >= REVIVE_AID_THRESHOLD


static func can_revive_resolved(resolved: Dictionary) -> bool:
	if resolved.is_empty():
		return false
	if resolved.has("revive_capable") and bool(resolved.get("revive_capable", false)):
		return true
	var caps: Variant = resolved.get("effective_capabilities", resolved.get("capabilities", {}))
	return typeof(caps) == TYPE_DICTIONARY and can_revive_capabilities(caps as Dictionary)


static func can_revive_profile(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	if bool(snapshot.get("revive_capable", false)):
		return true
	var resolved: Variant = snapshot.get("resolved_kit", {})
	if typeof(resolved) == TYPE_DICTIONARY and can_revive_resolved(resolved as Dictionary):
		return true
	var direct_caps: Variant = snapshot.get("effective_capabilities", snapshot.get("capabilities", snapshot))
	return typeof(direct_caps) == TYPE_DICTIONARY and can_revive_capabilities(direct_caps as Dictionary)


static func can_revive_key(key: String) -> bool:
	var text := key.strip_edges().to_lower()
	if text == "medic" or text == "support":
		return true
	return text.contains("stretcher_bearer")


static func revive_channel_seconds(has_stretcher_or_resolved: Variant) -> float:
	if typeof(has_stretcher_or_resolved) == TYPE_BOOL:
		return REVIVE_CHANNEL_TRAIT_S if bool(has_stretcher_or_resolved) else REVIVE_CHANNEL_STANDARD_S
	if typeof(has_stretcher_or_resolved) == TYPE_DICTIONARY:
		var map: Dictionary = has_stretcher_or_resolved as Dictionary
		if map.has("revive_channel_seconds"):
			return float(map.get("revive_channel_seconds", REVIVE_CHANNEL_STANDARD_S))
		if bool(map.get("has_stretcher_bearer", false)):
			return REVIVE_CHANNEL_TRAIT_S
	return REVIVE_CHANNEL_STANDARD_S
