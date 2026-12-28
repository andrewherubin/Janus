class_name IdentityRules
extends RefCounted

## Deterministic mercenary identity and appearance tables (WW1 GDScript runtime port).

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
	"scottish_highlander", "glasgow_dockworker", "london_east_end",
	"dublin_stoker", "kent_hop_picker", "welsh_collier", "canadian_timber_camp",
	"australian_outback", "newfoundland_fisherman", "south_african_prospector",
	"silesian_foundryman", "bavarian_forester", "prussian_landowner",
	"hanover_railman", "saxon_mechanic", "ruhr_miner",
]

const ORIGINS: Dictionary = {
	"scottish_highlander": {
		"label": "Scottish Highlander",
		"background": "Raised in the glens; steady with a rifle and stubborn in the line.",
	},
	"glasgow_dockworker": {
		"label": "Glasgow Dockworker",
		"background": "Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire.",
	},
	"london_east_end": {
		"label": "London East End",
		"background": "Grew up in the crowded streets of the East End; sharp-eyed, streetwise, and hard to rattle.",
	},
	"dublin_stoker": {
		"label": "Dublin Stoker",
		"background": "Stoked boilers on merchant ships; fearless in tight spaces and foul weather.",
	},
	"kent_hop_picker": {
		"label": "Kent Hop Picker",
		"background": "Worked the Kentish harvests before the colours called; patient and used to long days.",
	},
	"welsh_collier": {
		"label": "Welsh Collier",
		"background": "Cut coal in the Valleys; reads dark ground and keeps his head when the earth shakes.",
	},
	"canadian_timber_camp": {
		"label": "Canadian Timber Camp",
		"background": "Felled pines in the northern woods; carries a woodsman's patience and steady aim.",
	},
	"australian_outback": {
		"label": "Australian Outback",
		"background": "Came off a sheep station in the back country; dry humour and a straight shot.",
	},
	"newfoundland_fisherman": {
		"label": "Newfoundland Fisherman",
		"background": "Worked the cold Atlantic banks; rugged, practical, and unbothered by rough seas.",
	},
	"south_african_prospector": {
		"label": "South African Prospector",
		"background": "Prospected the veld before the war; can track a trail and stretch a ration.",
	},
	"silesian_foundryman": {
		"label": "Silesian Foundryman",
		"background": "Cast steel in a Silesian works; knows machinery and does not flinch at noise.",
	},
	"bavarian_forester": {
		"label": "Bavarian Forester",
		"background": "Tended alpine woods and hunted deer; quiet on his feet and deadly patient.",
	},
	"prussian_landowner": {
		"label": "Prussian Landowner",
		"background": "Raised on an East Prussian estate; proud, disciplined, and schooled in the drill book.",
	},
	"hanover_railman": {
		"label": "Hanover Railman",
		"background": "Worked the Hanover rail yards; keeps timetables in his head and never wastes a round.",
	},
	"saxon_mechanic": {
		"label": "Saxon Mechanic",
		"background": "Repaired farm engines in Saxony; can coax any machine back to life.",
	},
	"ruhr_miner": {
		"label": "Ruhr Miner",
		"background": "Dug seams in the Ruhr; strong-backed, suspicious of officers, and steady underground.",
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

const ORIGIN_ERAS: Array[String] = ["ww1"]
const ORIGIN_ERA_LABELS: Dictionary = {
	"ww1": "World War I",
}

const UNIFORM_PALETTES: Array = ["khaki", "feldgrau", "olive", "slate", "sand", "field_brown"]
const UNIFORM_PALETTE_COLORS: Dictionary = {
	"khaki": Color(0.48, 0.42, 0.28, 1.0),
	"feldgrau": Color(0.36, 0.40, 0.36, 1.0),
	"olive": Color(0.28, 0.31, 0.19, 1.0),
	"slate": Color(0.27, 0.32, 0.38, 1.0),
	"sand": Color(0.56, 0.48, 0.33, 1.0),
	"field_brown": Color(0.34, 0.27, 0.18, 1.0),
}

const HELMET_VARIANTS: Array = ["brodie", "stahlhelm", "brodie_netted", "stahlhelm_netted"]
const HELMET_LABELS: Dictionary = {
	"brodie": "Brodie Helmet",
	"stahlhelm": "Stahlhelm",
	"brodie_netted": "Netted Brodie Helmet",
	"stahlhelm_netted": "Netted Stahlhelm",
}

const CLASS_GEAR_VARIANTS: Dictionary = {
	"vanguard": ["ammo_bandolier", "wire_cutters", "entrenching_tool"],
	"marksman": ["binoculars", "scrim"],
	"support": ["field_telephone", "first_aid_satchel"],
	"specialist": ["demolition_satchel", "smoke_bomb", "wire_cutters"],
}

const GEAR_LABELS: Dictionary = {
	"ammo_bandolier": "Ammo Bandolier",
	"wire_cutters": "Wire Cutters",
	"entrenching_tool": "Entrenching Tool",
	"binoculars": "Binoculars",
	"scrim": "Scrim Veil",
	"field_telephone": "Field Telephone",
	"first_aid_satchel": "First Aid Satchel",
	"demolition_satchel": "Demolition Satchel",
	"smoke_bomb": "Smoke Bombs",
}

const CLASS_MODEL_VARIANTS: Dictionary = {
	"vanguard": "rifleman_1916",
	"marksman": "sniper_1916",
	"support": "signaller_1916",
	"specialist": "bomber_1916",
}

const CLASS_ROLE_TITLES: Dictionary = {
	"vanguard": "Rifleman - Line Section",
	"marksman": "Sniper - Scout",
	"support": "Signaller - Bearer",
	"specialist": "Bomber - Sapper",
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
	var side := origin_side(origin_id)
	var palette_options: Array = ["khaki", "sand", "field_brown"] if side == "british_commonwealth" else ["feldgrau", "slate", "field_brown"]
	var helmet_options: Array = ["brodie", "brodie_netted"] if side == "british_commonwealth" else ["stahlhelm", "stahlhelm_netted"]
	var uniform_palette := _pick(rng, palette_options)
	var helmet_variant := _pick(rng, helmet_options)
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
		"netted", "brodie_netted", "stahlhelm_netted":
			return base.darkened(0.40)
		"stahlhelm":
			return base.darkened(0.32)
		"brodie":
			return base.darkened(0.22)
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


static func origin_side(origin_id: String) -> String:
	if origin_id in [
		"silesian_foundryman", "bavarian_forester", "prussian_landowner",
		"hanover_railman", "saxon_mechanic", "ruhr_miner",
	]:
		return "german_empire"
	return "british_commonwealth"


static func origin_helmet(origin_id: String) -> String:
	return "stahlhelm" if origin_side(origin_id) == "german_empire" else "brodie"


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
