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


func to_dict() -> Dictionary:
	return {
		"uuid": merc_uuid,
		"class_type": class_type,
		"rarity": rarity,
		"level": level,
		"xp": xp,
		"max_health": max_health,
		"health": health,
		"bleed_timer": bleed_timer,
		"state": state,
		"equipment": equipment.duplicate(),
	}


static func from_dict(data: Dictionary) -> MercenaryData:
	var merc := MercenaryData.new(
		str(data.get("uuid", "")),
		str(data.get("class_type", "vanguard")),
		str(data.get("rarity", "common")),
		int(data.get("level", 1)),
	)
	merc.xp = int(data.get("xp", 0))
	merc.max_health = int(data.get("max_health", 100))
	merc.health = int(data.get("health", merc.max_health))
	merc.bleed_timer = float(data.get("bleed_timer", 0.0))
	merc.state = str(data.get("state", "active"))
	var equip_data: Variant = data.get("equipment", [])
	merc.equipment.clear()
	if typeof(equip_data) == TYPE_ARRAY:
		for item in equip_data:
			merc.equipment.append(str(item))
	return merc
