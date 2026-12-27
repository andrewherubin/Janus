class_name IdentityRules
extends RefCounted

## Deterministic mercenary identity and appearance tables (GDScript runtime port).

const MAX_IDENTITY_ATTEMPTS: int = 24

const FIRST_NAMES: Array = [
	"Ada", "Aldric", "Bastian", "Brenna", "Cassian", "Dagny", "Eamon", "Elsa",
	"Fenris", "Freya", "Gareth", "Greta", "Halden", "Hilde", "Ivo", "Ingrid",
	"Jorund", "Kara", "Kestrel", "Lucian", "Maren", "Mira", "Nadia", "Nolan",
	"Orson", "Petra", "Rurik", "Soren", "Talia", "Ulrich", "Vera", "Viktor",
	"Willem", "Yorick", "Zane",
]

const LAST_NAMES: Array = [
	"Ashby", "Blackwood", "Bramwell", "Carrow", "Crane", "Draven", "Dunmore",
	"Ellery", "Falk", "Frost", "Graves", "Grimm", "Hawke", "Holloway", "Ironwood",
	"Kane", "Kessler", "Larkin", "Lowell", "Mercer", "North", "Oakes", "Pike",
	"Quill", "Rourke", "Stone", "Thorne", "Vance", "Wolfe", "Yates",
]

const CALLSIGNS: Array = [
	"Aces", "Badger", "Bishop", "Brick", "Cinder", "Cobra", "Dingo", "Dusty",
	"Echo", "Falcon", "Flint", "Ghost", "Grit", "Grizzly", "Havoc", "Hawk",
	"Jackal", "Kodiak", "Lancer", "Maverick", "Moose", "Nitro", "Nomad", "Onyx",
	"Ranger", "Reaper", "Rook", "Sparrow", "Striker", "Talon", "Titan", "Vandal",
	"Viper", "Whiskey", "Wraith", "Yeti", "Zephyr",
]

const ORIGIN_IDS: Array = [
	"appalachian_farmhand", "glasgow_dockworker", "normandy_resistance",
	"brooklyn_longshoreman", "canadian_timber_camp", "london_east_end",
	"polish_cavalry", "norwegian_fisherman", "sicilian_mechanic",
	"midwest_rail_crew", "scottish_highlander", "desert_rat",
	"carpathian_guide", "dublin_stoker", "montana_rancher", "australian_outback",
]

const ORIGINS: Dictionary = {
	"appalachian_farmhand": {
		"label": "Appalachian Farmhand",
		"background": "Raised on a hardscrabble farm; learned to shoot and repair engines before enlisting.",
	},
	"glasgow_dockworker": {
		"label": "Glasgow Dockworker",
		"background": "Hauled timber and cargo on the Clyde; tough in a brawl and calm under fire.",
	},
	"normandy_resistance": {
		"label": "Normandy Resistance",
		"background": "Moved supplies by night behind occupied lines and knows every hedgerow.",
	},
	"brooklyn_longshoreman": {
		"label": "Brooklyn Longshoreman",
		"background": "Worked the docks and boxing gyms; loyal to the squad and quick with a joke.",
	},
	"canadian_timber_camp": {
		"label": "Canadian Timber Camp",
		"background": "Felled pines in the northern woods; carries a woodsman's patience and steady aim.",
	},
	"london_east_end": {
		"label": "London East End",
		"background": "Grew up during the Blitz; sharp-eyed, streetwise, and impossible to rattle.",
	},
	"polish_cavalry": {
		"label": "Polish Cavalry",
		"background": "Rode with a cavalry regiment before the war; proud, disciplined, and fearless.",
	},
	"norwegian_fisherman": {
		"label": "Norwegian Fisherman",
		"background": "Skippered a trawler through cold northern fjords; rugged and practical.",
	},
	"sicilian_mechanic": {
		"label": "Sicilian Mechanic",
		"background": "Rebuilt truck engines from scrap; can coax any machine back to life.",
	},
	"midwest_rail_crew": {
		"label": "Midwest Rail Crew",
		"background": "Laid track across the plains; strong-backed and used to long hard days.",
	},
	"scottish_highlander": {
		"label": "Scottish Highlander",
		"background": "Raised in the glens; patient in the hills and deadly with a rifle.",
	},
	"desert_rat": {
		"label": "Desert Rat",
		"background": "Fought across the North African dunes; hardened by heat, sand, and long patrols.",
	},
	"carpathian_guide": {
		"label": "Carpathian Guide",
		"background": "Guided smugglers through mountain passes; reads terrain like a map.",
	},
	"dublin_stoker": {
		"label": "Dublin Stoker",
		"background": "Stoked boilers on merchant ships; fearless in tight spaces and foul weather.",
	},
	"montana_rancher": {
		"label": "Montana Rancher",
		"background": "Rode fence lines and tracked wolves; self-reliant and hard to surprise.",
	},
	"australian_outback": {
		"label": "Australian Outback",
		"background": "Came off a sheep station in the back country; dry humor and a straight shot.",
	},
}

const SKIN_TONES: Array = ["fair", "light", "olive", "tan", "umber", "deep"]
const SKIN_TONE_COLORS: Dictionary = {
	"fair": Color(0.86, 0.73, 0.64, 1.0),
	"light": Color(0.80, 0.64, 0.52, 1.0),
	"olive": Color(0.68, 0.53, 0.38, 1.0),
	"tan": Color(0.57, 0.42, 0.29, 1.0),
	"umber": Color(0.42, 0.30, 0.21, 1.0),
	"deep": Color(0.28, 0.20, 0.15, 1.0),
}

const ORIGIN_ERAS: Array[String] = ["wwii"]
const ORIGIN_ERA_LABELS: Dictionary = {
	"wwii": "World War II",
}

const UNIFORM_PALETTES: Array = ["olive", "khaki", "slate", "sand", "forest", "burgundy"]
const UNIFORM_PALETTE_COLORS: Dictionary = {
	"olive": Color(0.28, 0.31, 0.19, 1.0),
	"khaki": Color(0.52, 0.45, 0.28, 1.0),
	"slate": Color(0.27, 0.32, 0.38, 1.0),
	"sand": Color(0.56, 0.48, 0.33, 1.0),
	"forest": Color(0.20, 0.33, 0.20, 1.0),
	"burgundy": Color(0.40, 0.20, 0.18, 1.0),
}

const HELMET_VARIANTS: Array = ["standard", "netted", "field_cap"]
const HELMET_LABELS: Dictionary = {
	"standard": "Steel Helmet",
	"netted": "Netted Helmet",
	"field_cap": "Field Cap",
}

const CLASS_GEAR_VARIANTS: Dictionary = {
	"vanguard": ["ammo_bandolier", "armor_plate"],
	"marksman": ["binoculars", "camo_veil"],
	"support": ["medic_satchel", "radio_pack"],
	"specialist": ["tool_pack", "demo_charges"],
}

const GEAR_LABELS: Dictionary = {
	"ammo_bandolier": "Ammo Bandolier",
	"armor_plate": "Chest Plate",
	"binoculars": "Binoculars",
	"camo_veil": "Camo Veil",
	"medic_satchel": "Medic Satchel",
	"radio_pack": "Radio Pack",
	"tool_pack": "Tool Pack",
	"demo_charges": "Demo Charges",
}

const CLASS_MODEL_VARIANTS: Dictionary = {
	"vanguard": "vanguard_assault",
	"marksman": "marksman_scout",
	"support": "support_medic",
	"specialist": "specialist_engineer",
}

const CLASS_ROLE_TITLES: Dictionary = {
	"vanguard": "Vanguard - Frontline",
	"marksman": "Marksman - Scout",
	"support": "Support - Field Medic",
	"specialist": "Specialist - Engineer",
}

const CLASS_ACCENTS: Dictionary = {
	"vanguard": Color(0.82, 0.62, 0.25, 1.0),
	"marksman": Color(0.45, 0.72, 0.82, 1.0),
	"support": Color(0.80, 0.34, 0.32, 1.0),
	"specialist": Color(0.75, 0.55, 0.85, 1.0),
}

const IDENTITY_FIELDS: Array = [
	"name", "callsign", "origin", "background", "skin_tone",
	"uniform_palette", "helmet_variant", "gear_variant", "model_variant", "origin_era",
]


static func _pick(rng: RandomNumberGenerator, options: Array) -> String:
	return str(options[rng.randi_range(0, options.size() - 1)])


static func _unique_name(rng: RandomNumberGenerator, used_names: Array) -> String:
	var candidate := ""
	for _i in range(MAX_IDENTITY_ATTEMPTS):
		candidate = "%s %s" % [_pick(rng, FIRST_NAMES), _pick(rng, LAST_NAMES)]
		if not used_names.has(candidate):
			return candidate
	var suffix := 2
	while used_names.has("%s %d" % [candidate, suffix]):
		suffix += 1
	return "%s %d" % [candidate, suffix]


static func _unique_callsign(rng: RandomNumberGenerator, used_callsigns: Array) -> String:
	var candidate := ""
	for _i in range(MAX_IDENTITY_ATTEMPTS):
		candidate = _pick(rng, CALLSIGNS)
		if not used_callsigns.has(candidate):
			return candidate
	var suffix := 2
	while used_callsigns.has("%s-%d" % [candidate, suffix]):
		suffix += 1
	return "%s-%d" % [candidate, suffix]


static func seed_from_uuid(merc_uuid: String) -> int:
	var value := 2166136261
	for i in range(merc_uuid.length()):
		value = ((value ^ merc_uuid.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return value


static func generate(
	rng: RandomNumberGenerator,
	class_type: String = "vanguard",
	used_names: Array = [],
	used_callsigns: Array = []
) -> Dictionary:
	var gear_options: Array = CLASS_GEAR_VARIANTS.get(class_type, CLASS_GEAR_VARIANTS["vanguard"])
	var model_variant := str(CLASS_MODEL_VARIANTS.get(class_type, CLASS_MODEL_VARIANTS["vanguard"]))
	var merc_name := _unique_name(rng, used_names)
	var callsign := _unique_callsign(rng, used_callsigns)
	var origin_id := _pick(rng, ORIGIN_IDS)
	var skin_tone := _pick(rng, SKIN_TONES)
	var uniform_palette := _pick(rng, UNIFORM_PALETTES)
	var helmet_variant := _pick(rng, HELMET_VARIANTS)
	var gear_variant := _pick(rng, gear_options)
	var origin_era := ORIGIN_ERAS[0] if ORIGIN_ERAS.size() == 1 else _pick(rng, ORIGIN_ERAS)
	return {
		"name": merc_name,
		"callsign": callsign,
		"origin": origin_id,
		"background": str((ORIGINS[origin_id] as Dictionary).get("background", "")),
		"skin_tone": skin_tone,
		"uniform_palette": uniform_palette,
		"helmet_variant": helmet_variant,
		"gear_variant": gear_variant,
		"model_variant": model_variant,
		"origin_era": origin_era,
	}


static func is_valid_field(field: String, value: String) -> bool:
	if value.strip_edges().is_empty():
		return false
	match field:
		"origin":
			return ORIGIN_IDS.has(value)
		"skin_tone":
			return SKIN_TONES.has(value)
		"uniform_palette":
			return UNIFORM_PALETTES.has(value)
		"helmet_variant":
			return HELMET_VARIANTS.has(value)
		"gear_variant":
			return GEAR_LABELS.has(value)
		"model_variant":
			return CLASS_MODEL_VARIANTS.values().has(value)
		"origin_era":
			return ORIGIN_ERAS.has(value)
		_:
			return true


static func has_complete_identity(merc: MercenaryData) -> bool:
	for field in IDENTITY_FIELDS:
		var key := str(field)
		if not is_valid_field(key, str(merc.get(key))):
			return false
	return true


static func ensure_identity(merc: MercenaryData) -> void:
	if merc == null or has_complete_identity(merc):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_from_uuid(merc.merc_uuid)
	var generated := generate(rng, merc.class_type)
	for field in IDENTITY_FIELDS:
		var key := str(field)
		var current := str(merc.get(key))
		if not is_valid_field(key, current):
			merc.set(key, str(generated.get(key, "")))


static func skin_color(skin_tone: String) -> Color:
	return SKIN_TONE_COLORS.get(skin_tone, SKIN_TONE_COLORS["tan"]) as Color


static func uniform_color(uniform_palette: String) -> Color:
	return UNIFORM_PALETTE_COLORS.get(uniform_palette, UNIFORM_PALETTE_COLORS["olive"]) as Color


static func uniform_dark_color(uniform_palette: String) -> Color:
	return uniform_color(uniform_palette).darkened(0.28)


static func helmet_color(helmet_variant: String, uniform_palette: String) -> Color:
	var base := uniform_color(uniform_palette)
	match helmet_variant:
		"netted":
			return base.darkened(0.40)
		"field_cap":
			return base
		_:
			return base.darkened(0.25)


static func class_accent(class_type: String) -> Color:
	return CLASS_ACCENTS.get(class_type, CLASS_ACCENTS["vanguard"]) as Color


static func role_title(class_type: String) -> String:
	return str(CLASS_ROLE_TITLES.get(class_type, "Mercenary"))


static func origin_era_label(era_id: String) -> String:
	return str(ORIGIN_ERA_LABELS.get(era_id, "Unknown Era"))


static func origin_label(origin_id: String) -> String:
	var entry: Variant = ORIGINS.get(origin_id, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return "Unknown Origin"
	return str((entry as Dictionary).get("label", "Unknown Origin"))


static func helmet_label(helmet_variant: String) -> String:
	return str(HELMET_LABELS.get(helmet_variant, "Steel Helmet"))


static func gear_label(gear_variant: String) -> String:
	return str(GEAR_LABELS.get(gear_variant, gear_variant.capitalize()))


static func appearance_summary(merc: MercenaryData) -> String:
	return "%s uniform, %s, %s, %s skin" % [
		merc.uniform_palette.capitalize(),
		helmet_label(merc.helmet_variant),
		gear_label(merc.gear_variant),
		merc.skin_tone.capitalize(),
	]


static func recruit_reveal(merc: MercenaryData) -> String:
	return "NEW RECRUIT: %s\n%s | %s | %s rarity\nEra: %s | Origin: %s - %s\nLook: %s" % [
		merc.display_name(),
		role_title(merc.class_type),
		merc.class_type.capitalize(),
		merc.rarity.capitalize(),
		origin_era_label(merc.origin_era),
		origin_label(merc.origin),
		merc.background,
		appearance_summary(merc),
	]
