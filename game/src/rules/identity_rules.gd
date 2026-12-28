class_name IdentityRules
extends RefCounted

## Shared deterministic look/side visual helpers for v4 mercenary persons.
## People store their own origin snapshot and look; uniform, helmet, palette
## and tier trim derive from the contract side/era (never from origin), read
## from the era identity/kit manifest visuals.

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

const PATTERN_GEAR_MARKERS: Dictionary = {
	"line": "ammo_bandolier",
	"marksman": "binoculars",
	"heavy": "ammo_bandolier",
	"skirmisher": "camo_veil",
	"sapper": "demo_charges",
	"signaller": "field_telephone",
	"medic": "medic_satchel",
	"shield_anchor": "armor_plate",
	"reach": "entrenching_tool",
	"duelist": "wire_cutters",
}

const SIDE_PALETTES: Dictionary = {
	"british_commonwealth": "khaki",
	"german_empire": "feldgrau",
}

const SIDE_ACCENTS: Dictionary = {
	"british_commonwealth": Color(0.82, 0.68, 0.36, 1.0),
	"german_empire": Color(0.62, 0.72, 0.68, 1.0),
}


static func seed_from_uuid(merc_uuid: String) -> int:
	var value := 2166136261
	for i in range(merc_uuid.length()):
		value = ((value ^ merc_uuid.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return value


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


static func side_palette(side: String) -> String:
	return str(SIDE_PALETTES.get(side, "khaki"))


static func side_accent(side: String) -> Color:
	if SIDE_ACCENTS.has(side):
		return SIDE_ACCENTS[side] as Color
	var era_side := side if side != "" else EraContext.default_side()
	if EraContext.has_era(EraContext.default_era_id()):
		var configured := EraContext.side_color(EraContext.default_era_id(), era_side, Color(0.82, 0.68, 0.36, 1.0))
		if configured != Color(0.55, 0.50, 0.38, 1.0):
			return configured.lightened(0.12)
	return SIDE_ACCENTS["british_commonwealth"] as Color


static func helmet_variant_for_side(side: String, kit_tier: String = "issue") -> String:
	var german := side == "german_empire" or side == "german" or side == "germany"
	var netted := kit_tier == "veteran" or kit_tier == "signature"
	if german:
		return "stahlhelm_netted" if netted else "stahlhelm"
	return "brodie_netted" if netted else "brodie"


static func pattern_gear_marker(pattern_id: String) -> String:
	return str(PATTERN_GEAR_MARKERS.get(pattern_id, "ammo_bandolier"))


static func origin_label(origin_id: String) -> String:
	var entry: Variant = ORIGINS.get(origin_id, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return origin_id.replace("_", " ").capitalize()
	return str((entry as Dictionary).get("label", origin_id))


static func origin_background(origin_id: String) -> String:
	var entry: Variant = ORIGINS.get(origin_id, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return ""
	return str((entry as Dictionary).get("background", ""))


static func origin_era_label(era_id: String) -> String:
	if EraContext.has_era(era_id):
		return EraContext.copy(era_id, "era_label", era_id)
	return era_id


static func helmet_label(helmet_variant: String) -> String:
	return str(HELMET_LABELS.get(helmet_variant, "Steel Helmet"))


static func gear_label(gear_variant: String) -> String:
	return str(GEAR_LABELS.get(gear_variant, gear_variant.capitalize()))


static func look_summary(look: MercenaryData.Look) -> String:
	if look == null:
		return ""
	return "%s, %s build, %s, %s skin" % [
		str(look.age).capitalize(), str(look.build), str(look.facial_hair).replace("_", " "), str(look.skin_tone),
	]


static func appearance_summary(merc: MercenaryData, side: String = "") -> String:
	if merc == null:
		return ""
	var resolved_side := side if side != "" else EraContext.default_side()
	var palette := side_palette(resolved_side)
	var helmet := helmet_variant_for_side(resolved_side, str(merc.kit.tier) if merc.kit != null else "issue")
	return "%s uniform, %s, %s" % [palette.capitalize(), helmet_label(helmet), look_summary(merc.look)]


static func side_visual_identity(side: String, era: String = "") -> Dictionary:
	var resolved_era := era if era != "" else EraContext.default_era_id()
	var content := ContentService.new()
	var identity := content.load_identity(resolved_era)
	var visuals: Variant = identity.get("visual_identity", {})
	if typeof(visuals) == TYPE_DICTIONARY and (visuals as Dictionary).has(side):
		return ((visuals as Dictionary)[side] as Dictionary).duplicate(true)
	return {
		"uniform": side_palette(side) + " service dress",
		"headgear": helmet_label(helmet_variant_for_side(side)),
		"palette": side_palette(side),
		"insignia": "",
		"tier_trim": {},
	}
