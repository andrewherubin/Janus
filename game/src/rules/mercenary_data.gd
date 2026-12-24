class_name MercenaryData
extends RefCounted

## Mutable mercenary state used by GDScript runtime rules.

var merc_uuid: String
var class_type: String = "vanguard"
var rarity: String = "common"
var level: int = 1
var xp: int = 0
var max_health: int = 100
var health: int = 100
var bleed_timer: float = 0.0
var state: String = "active"
var equipment: Array[String] = []


func _init(
	p_uuid: String = "", p_class_type: String = "vanguard", p_rarity: String = "common", p_level: int = 1
) -> void:
	merc_uuid = p_uuid
	class_type = p_class_type
	rarity = p_rarity
	level = p_level


func can_equip(item_id: String = "") -> bool:
	if not RosterRules.can_equip(class_type, equipment.size()):
		return false
	if not item_id.is_empty() and equipment.has(item_id):
		return false
	return true


func equip(item_id: String) -> bool:
	if not can_equip(item_id):
		return false
	equipment.append(item_id)
	return true
