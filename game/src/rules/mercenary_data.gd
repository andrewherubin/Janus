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
var name: String = ""
var callsign: String = ""
var origin: String = ""
var background: String = ""
var skin_tone: String = ""
var uniform_palette: String = ""
var helmet_variant: String = ""
var gear_variant: String = ""
var model_variant: String = ""
var origin_era: String = ""


func _init(
	p_uuid: String = "", p_class_type: String = "vanguard", p_rarity: String = "common", p_level: int = 1
) -> void:
	merc_uuid = p_uuid
	class_type = p_class_type
	rarity = p_rarity
	level = p_level
	IdentityRules.ensure_identity(self)


func display_name() -> String:
	if name.is_empty():
		return merc_uuid if not merc_uuid.is_empty() else "Unknown"
	if callsign.is_empty():
		return name
	return "%s \"%s\"" % [name, callsign]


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


func unlocked_specializations() -> Array[String]:
	return ProgressionRules.get_unlocked_specializations(class_type, level)


func to_dict() -> Dictionary:
	IdentityRules.ensure_identity(self)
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
		"unlocked_specializations": unlocked_specializations(),
		"name": name,
		"callsign": callsign,
		"origin": origin,
		"background": background,
		"skin_tone": skin_tone,
		"uniform_palette": uniform_palette,
		"helmet_variant": helmet_variant,
		"gear_variant": gear_variant,
		"model_variant": model_variant,
		"origin_era": origin_era,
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
	merc.name = str(data.get("name", ""))
	merc.callsign = str(data.get("callsign", ""))
	merc.origin = str(data.get("origin", ""))
	merc.background = str(data.get("background", ""))
	merc.skin_tone = str(data.get("skin_tone", ""))
	merc.uniform_palette = str(data.get("uniform_palette", ""))
	merc.helmet_variant = str(data.get("helmet_variant", ""))
	merc.gear_variant = str(data.get("gear_variant", ""))
	merc.model_variant = str(data.get("model_variant", ""))
	merc.origin_era = str(data.get("origin_era", ""))
	IdentityRules.ensure_identity(merc)
	return merc
