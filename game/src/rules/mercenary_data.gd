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
var recruit_tier: String = ""
var traits: Array[String] = []
var kit: Dictionary = {}
var wounded: bool = false
var deeds: Array = []
var scars: Array = []
var record: Dictionary = {}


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


const V4_RECRUIT_TIERS: Array[String] = ["founder", "volunteer", "contractor", "specialist", "renowned"]
const V4_KIT_TIERS: Array[String] = ["issue", "veteran", "signature"]
const V4_MOD_FAMILIES: Array[String] = ["sight", "grip", "load", "care", "field", "signal"]
const V4_PATTERNS: Array[String] = [
	"line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic",
	"shield_anchor", "reach", "duelist",
]
const V4_PERSON_FIELDS: Array[String] = [
	"uuid", "name", "nickname", "origin", "look", "recruit_tier", "traits",
	"kit", "wounded", "deeds", "scars", "record",
]
const V4_KIT_FIELDS: Array[String] = ["pattern_id", "tier", "mods", "wear"]
const V4_ORIGIN_FIELDS: Array[String] = ["era_id", "origin_id", "label", "background"]
const V4_LOOK_FIELDS: Array[String] = ["skin_tone", "age", "build", "facial_hair"]
const V4_RECORD_INT_FIELDS: Array[String] = [
	"contracts", "hard_contracts", "extracted", "hard_extracted", "downed", "optional_objectives",
]
const V4_RECORD_FIELDS: Array[String] = [
	"contracts", "hard_contracts", "extracted", "hard_extracted", "downed",
	"optional_objectives", "last_contract_id", "last_mission_id", "last_era_id", "last_side",
]
const V4_LEGACY_FIELDS: Array[String] = [
	"class_type", "role", "rarity", "level", "xp", "specializations",
	"unlocked_specializations", "equipment", "max_health", "health", "bleed_timer",
	"state", "class_capacity", "callsign", "origin_era", "origin_id", "origin_label",
	"background", "skin_tone", "uniform_palette", "helmet_variant", "gear_variant",
	"model_variant", "player_xp", "player_level",
]


class Origin extends RefCounted:
	var era_id: String = ""
	var origin_id: String = ""
	var label: String = ""
	var background: String = ""

	func _init(p_era_id: String = "", p_origin_id: String = "", p_label: String = "", p_background: String = "") -> void:
		era_id = p_era_id
		origin_id = p_origin_id
		label = p_label
		background = p_background

	func to_dict() -> Dictionary:
		return {"era_id": era_id, "origin_id": origin_id, "label": label, "background": background}


class Look extends RefCounted:
	var skin_tone: String = "tan"
	var age: String = "seasoned"
	var build: String = "lean"
	var facial_hair: String = "clean"
	var accessory: String = ""
	var face_seed: int = -1

	func _init(
		p_skin_tone: String = "tan", p_age: String = "seasoned",
		p_build: String = "lean", p_facial_hair: String = "clean"
	) -> void:
		skin_tone = p_skin_tone
		age = p_age
		build = p_build
		facial_hair = p_facial_hair

	func to_dict() -> Dictionary:
		var payload := {
			"skin_tone": skin_tone, "age": age, "build": build, "facial_hair": facial_hair,
		}
		if not accessory.is_empty():
			payload["accessory"] = accessory
		if face_seed >= 0:
			payload["face_seed"] = face_seed
		return payload


class KitRecipe extends RefCounted:
	var pattern_id: String = "line"
	var tier: String = "issue"
	var mods: Array[String] = []
	var wear: int = 0

	func _init(p_pattern_id: String = "line", p_tier: String = "issue", p_mods: Array = [], p_wear: int = 0) -> void:
		pattern_id = p_pattern_id
		tier = p_tier
		mods.clear()
		for mod_id in p_mods:
			mods.append(str(mod_id))
		wear = p_wear

	func to_dict() -> Dictionary:
		return {"pattern_id": pattern_id, "tier": tier, "mods": mods.duplicate(), "wear": wear}

	func validate() -> String:
		if not MercenaryData.V4_PATTERNS.has(pattern_id):
			return "kit.pattern_id unknown"
		if not MercenaryData.V4_KIT_TIERS.has(tier):
			return "kit.tier unknown"
		if mods.size() > 2:
			return "kit.mods exceeds 2"
		var seen: Array = []
		for mod_id in mods:
			if not MercenaryData.V4_MOD_FAMILIES.has(mod_id):
				return "kit.mods unknown mod family"
			if seen.has(mod_id):
				return "kit.mods duplicate mod family"
			seen.append(mod_id)
		if wear < 0:
			return "kit.wear negative"
		return ""


class Record extends RefCounted:
	var contracts: int = 0
	var hard_contracts: int = 0
	var extracted: int = 0
	var hard_extracted: int = 0
	var downed: int = 0
	var optional_objectives: int = 0
	var last_contract_id: Variant = null
	var last_mission_id: Variant = null
	var last_era_id: Variant = null
	var last_side: Variant = null

	func to_dict() -> Dictionary:
		return {
			"contracts": contracts, "hard_contracts": hard_contracts,
			"extracted": extracted, "hard_extracted": hard_extracted,
			"downed": downed, "optional_objectives": optional_objectives,
			"last_contract_id": last_contract_id, "last_mission_id": last_mission_id,
			"last_era_id": last_era_id, "last_side": last_side,
		}

	static func from_dict(data: Dictionary) -> Record:
		var record := Record.new()
		record.contracts = int(data.get("contracts", 0))
		record.hard_contracts = int(data.get("hard_contracts", 0))
		record.extracted = int(data.get("extracted", 0))
		record.hard_extracted = int(data.get("hard_extracted", 0))
		record.downed = int(data.get("downed", 0))
		record.optional_objectives = int(data.get("optional_objectives", 0))
		record.last_contract_id = data.get("last_contract_id", null)
		record.last_mission_id = data.get("last_mission_id", null)
		record.last_era_id = data.get("last_era_id", null)
		record.last_side = data.get("last_side", null)
		return record


class DeedEntry extends RefCounted:
	var deed_id: String = ""
	var contract_id: String = ""
	var mission_id: String = ""
	var era_id: String = ""
	var side: String = ""
	var hard: bool = false

	func to_dict() -> Dictionary:
		return {
			"deed_id": deed_id, "contract_id": contract_id, "mission_id": mission_id,
			"era_id": era_id, "side": side, "hard": hard,
		}


class Scar extends RefCounted:
	var mission_id: String = ""
	var contract_id: String = ""
	var label: String = ""
	var era_id: String = ""
	var side: String = ""

	func to_dict() -> Dictionary:
		return {
			"mission_id": mission_id, "contract_id": contract_id,
			"label": label, "era_id": era_id, "side": side,
		}


class Person extends RefCounted:
	var uuid: String = ""
	var name: String = ""
	var nickname: String = ""
	var origin: Origin = Origin.new()
	var look: Look = Look.new()
	var recruit_tier: String = ""
	var traits: Array[String] = []
	var kit: KitRecipe = KitRecipe.new()
	var wounded: bool = false
	var deeds: Array = []
	var scars: Array = []
	var record: Record = Record.new()

	func display_name() -> String:
		if nickname.is_empty():
			return name
		return "%s \"%s\"" % [name, nickname]

	func max_health() -> int:
		return MercenaryData.wounded_max_health(wounded)

	func to_dict() -> Dictionary:
		var deed_dicts: Array = []
		for entry in deeds:
			deed_dicts.append(entry.to_dict() if entry is DeedEntry else (entry as Dictionary).duplicate(true))
		var scar_dicts: Array = []
		for scar in scars:
			scar_dicts.append(scar.to_dict() if scar is Scar else (scar as Dictionary).duplicate(true))
		return {
			"uuid": uuid, "name": name, "nickname": nickname, "origin": origin.to_dict(),
			"look": look.to_dict(), "recruit_tier": recruit_tier, "traits": traits.duplicate(),
			"kit": kit.to_dict(), "wounded": wounded, "deeds": deed_dicts,
			"scars": scar_dicts, "record": record.to_dict(),
		}


static func _v4_is_int(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f := float(value)
		return is_finite(f) and f == floor(f)
	return false


static func _v4_has_legacy_key(mapping: Dictionary) -> String:
	for key in mapping.keys():
		if V4_LEGACY_FIELDS.has(str(key)):
			return str(key)
	return ""


static func wounded_max_health(value: Variant) -> int:
	var is_wounded := false
	if typeof(value) == TYPE_BOOL:
		is_wounded = bool(value)
	elif typeof(value) == TYPE_DICTIONARY:
		is_wounded = bool((value as Dictionary).get("wounded", false))
	elif value is MercenaryData:
		is_wounded = (value as MercenaryData).wounded
	return 70 if is_wounded else 100


static func display_name_from(data: Dictionary) -> String:
	var person_name := str(data.get("name", ""))
	var nickname := str(data.get("nickname", ""))
	if nickname.is_empty():
		return person_name
	return "%s \"%s\"" % [person_name, nickname]


static func v4_validation_error(
	data: Variant, traits_catalog: Dictionary = {}, identity_catalog: Dictionary = {}
) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return "mercenary must be an object"
	var mapping: Dictionary = data as Dictionary
	var legacy_key := _v4_has_legacy_key(mapping)
	if not legacy_key.is_empty():
		return "mercenary contains legacy field: %s" % legacy_key
	for key in mapping.keys():
		if not V4_PERSON_FIELDS.has(str(key)):
			return "mercenary contains unknown field: %s" % str(key)
	for key in V4_PERSON_FIELDS:
		if not mapping.has(key):
			return "mercenary missing field: %s" % key
	if typeof(mapping["uuid"]) != TYPE_STRING or str(mapping["uuid"]).length() != 21 or not str(mapping["uuid"]).begins_with("merc-"):
		return "mercenary.uuid invalid"
	var uuid_suffix := str(mapping["uuid"]).substr(5)
	for index in range(uuid_suffix.length()):
		if not "0123456789abcdef".find(uuid_suffix[index]) >= 0:
			return "mercenary.uuid invalid"
	if typeof(mapping["name"]) != TYPE_STRING or str(mapping["name"]).strip_edges().is_empty():
		return "mercenary.name invalid"
	if typeof(mapping["nickname"]) != TYPE_STRING or str(mapping["nickname"]).strip_edges().is_empty():
		return "mercenary.nickname invalid"
	if typeof(mapping["origin"]) != TYPE_DICTIONARY:
		return "origin must be object"
	var origin: Dictionary = mapping["origin"]
	for key in V4_ORIGIN_FIELDS:
		if typeof(origin.get(key, null)) != TYPE_STRING or str(origin.get(key, "")).strip_edges().is_empty():
			return "origin.%s invalid" % key
	for key in origin.keys():
		if not V4_ORIGIN_FIELDS.has(str(key)):
			return "origin unknown field: %s" % str(key)
	if typeof(mapping["look"]) != TYPE_DICTIONARY:
		return "look must be object"
	var look: Dictionary = mapping["look"]
	for key in V4_LOOK_FIELDS:
		if typeof(look.get(key, null)) != TYPE_STRING or str(look.get(key, "")).strip_edges().is_empty():
			return "look.%s invalid" % key
	for key in look.keys():
		if not V4_LOOK_FIELDS.has(str(key)) and str(key) != "accessory" and str(key) != "face_seed":
			return "look unknown field: %s" % str(key)
	if not V4_RECRUIT_TIERS.has(str(mapping["recruit_tier"])):
		return "recruit_tier unknown"
	var traits: Variant = mapping["traits"]
	if typeof(traits) != TYPE_ARRAY:
		return "traits must be array"
	var trait_list: Array = traits as Array
	if trait_list.size() < 2 or trait_list.size() > 3:
		return "traits must contain 2-3 entries"
	var traits_lookup: Dictionary = traits_catalog.get("traits", traits_catalog) if typeof(traits_catalog) == TYPE_DICTIONARY else {}
	var seen_traits: Array = []
	var positives := 0
	for trait_value in trait_list:
		var trait_id := str(trait_value)
		if seen_traits.has(trait_id):
			return "duplicate trait: %s" % trait_id
		seen_traits.append(trait_id)
		if not traits_lookup.is_empty():
			if not traits_lookup.has(trait_id):
				return "unknown trait: %s" % trait_id
			var trait_entry: Variant = traits_lookup[trait_id]
			if typeof(trait_entry) == TYPE_DICTIONARY and str((trait_entry as Dictionary).get("kind", "")) == "positive":
				positives += 1
		else:
			if trait_id in ["steady_nerves", "keen_eye", "strong_back", "quick_hands", "iron_gut", "field_wise", "gentle_hands", "stretcher_bearer", "swift_step"]:
				positives += 1
		if typeof(trait_value) != TYPE_STRING or trait_id.strip_edges().is_empty():
			return "trait id invalid"
	if positives > 2:
		return "too many positive traits"
	if typeof(mapping["kit"]) != TYPE_DICTIONARY:
		return "kit must be object"
	var kit: Dictionary = mapping["kit"]
	for key in kit.keys():
		if not V4_KIT_FIELDS.has(str(key)):
			return "kit contains concrete item/slot or unknown field: %s" % str(key)
	for key in V4_KIT_FIELDS:
		if not kit.has(key):
			return "kit missing field: %s" % key
	if not V4_PATTERNS.has(str(kit["pattern_id"])):
		return "kit.pattern_id unknown"
	if not V4_KIT_TIERS.has(str(kit["tier"])):
		return "kit.tier unknown"
	if typeof(kit["mods"]) != TYPE_ARRAY or (kit["mods"] as Array).size() > 2:
		return "kit.mods invalid"
	var seen_mods: Array = []
	for mod_value in (kit["mods"] as Array):
		var mod_id := str(mod_value)
		if not V4_MOD_FAMILIES.has(mod_id):
			return "kit.mods unknown mod family"
		if seen_mods.has(mod_id):
			return "kit.mods duplicate mod family"
		seen_mods.append(mod_id)
	if not _v4_is_int(kit["wear"]) or int(kit["wear"]) < 0:
		return "kit.wear invalid"
	if typeof(mapping["wounded"]) != TYPE_BOOL:
		return "wounded must be bool"
	if typeof(mapping["deeds"]) != TYPE_ARRAY:
		return "deeds must be array"
	for deed_value in (mapping["deeds"] as Array):
		if typeof(deed_value) != TYPE_DICTIONARY:
			return "deed entry must be object"
		var deed: Dictionary = deed_value
		for key in ["deed_id", "contract_id", "mission_id", "era_id", "side"]:
			if typeof(deed.get(key, null)) != TYPE_STRING or str(deed.get(key, "")).strip_edges().is_empty():
				return "deed.%s invalid" % key
		if typeof(deed.get("hard", null)) != TYPE_BOOL:
			return "deed.hard must be bool"
		for key in deed.keys():
			if not ["deed_id", "contract_id", "mission_id", "era_id", "side", "hard"].has(str(key)):
				return "deed unknown field"
	if typeof(mapping["scars"]) != TYPE_ARRAY:
		return "scars must be array"
	for scar_value in (mapping["scars"] as Array):
		if typeof(scar_value) != TYPE_DICTIONARY:
			return "scar entry must be object"
		var scar: Dictionary = scar_value
		for key in ["mission_id", "contract_id", "label", "era_id", "side"]:
			if typeof(scar.get(key, null)) != TYPE_STRING or str(scar.get(key, "")).strip_edges().is_empty():
				return "scar.%s invalid" % key
		for key in scar.keys():
			if not ["mission_id", "contract_id", "label", "era_id", "side"].has(str(key)):
				return "scar unknown field"
	if typeof(mapping["record"]) != TYPE_DICTIONARY:
		return "record must be object"
	var record: Dictionary = mapping["record"]
	for key in record.keys():
		if not V4_RECORD_FIELDS.has(str(key)):
			return "record unknown field: %s" % str(key)
	for key in V4_RECORD_INT_FIELDS:
		if record.has(key):
			if not _v4_is_int(record[key]) or int(record[key]) < 0:
				return "record.%s invalid" % key
	for key in ["last_contract_id", "last_mission_id", "last_era_id", "last_side"]:
		if record.has(key) and record[key] != null:
			if typeof(record[key]) != TYPE_STRING or str(record[key]).strip_edges().is_empty():
				return "record.%s invalid" % key
	return ""


static func validate_v4(data: Variant, traits_catalog: Dictionary = {}, identity_catalog: Dictionary = {}) -> bool:
	return v4_validation_error(data, traits_catalog, identity_catalog).is_empty()


static func from_v4_dict(data: Variant, traits_catalog: Dictionary = {}, identity_catalog: Dictionary = {}) -> Variant:
	var error := v4_validation_error(data, traits_catalog, identity_catalog)
	if not error.is_empty():
		return {"error": error}
	var mapping: Dictionary = data as Dictionary
	var person := Person.new()
	person.uuid = str(mapping["uuid"])
	person.name = str(mapping["name"])
	person.nickname = str(mapping["nickname"])
	var origin_data: Dictionary = mapping["origin"]
	person.origin = Origin.new(
		str(origin_data["era_id"]), str(origin_data["origin_id"]),
		str(origin_data["label"]), str(origin_data["background"])
	)
	var look_data: Dictionary = mapping["look"]
	person.look = Look.new(
		str(look_data["skin_tone"]), str(look_data["age"]),
		str(look_data["build"]), str(look_data["facial_hair"])
	)
	if look_data.has("accessory"):
		person.look.accessory = str(look_data["accessory"])
	if look_data.has("face_seed"):
		person.look.face_seed = int(look_data["face_seed"])
	person.recruit_tier = str(mapping["recruit_tier"])
	for trait_value in (mapping["traits"] as Array):
		person.traits.append(str(trait_value))
	var kit_data: Dictionary = mapping["kit"]
	person.kit = KitRecipe.new(
		str(kit_data["pattern_id"]), str(kit_data["tier"]),
		kit_data["mods"] as Array, int(kit_data["wear"])
	)
	person.wounded = bool(mapping["wounded"])
	for deed_value in (mapping["deeds"] as Array):
		var deed_data: Dictionary = deed_value
		var deed := DeedEntry.new()
		deed.deed_id = str(deed_data["deed_id"])
		deed.contract_id = str(deed_data["contract_id"])
		deed.mission_id = str(deed_data["mission_id"])
		deed.era_id = str(deed_data["era_id"])
		deed.side = str(deed_data["side"])
		deed.hard = bool(deed_data["hard"])
		person.deeds.append(deed)
	for scar_value in (mapping["scars"] as Array):
		var scar_data: Dictionary = scar_value
		var scar := Scar.new()
		scar.mission_id = str(scar_data["mission_id"])
		scar.contract_id = str(scar_data["contract_id"])
		scar.label = str(scar_data["label"])
		scar.era_id = str(scar_data["era_id"])
		scar.side = str(scar_data["side"])
		person.scars.append(scar)
	person.record = Record.from_dict(mapping["record"] as Dictionary)
	return person


static func to_v4_dict(person: Person) -> Dictionary:
	return person.to_dict()
