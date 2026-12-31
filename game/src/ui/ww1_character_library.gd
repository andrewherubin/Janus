class_name WW1CharacterLibrary
extends RefCounted

## Local WW1 showroom catalogue for the committed British/German 1916 soldier
## and hero weapon GLBs. Runtime GLTFDocument loading keeps UI previews
## independent of gitignored .import files; a static cache shares the parsed
## scenes between previews.

const ASSET_ROOT := "res://game/assets/eras/ww1/characters/"
const WEAPON_ROOT := "res://game/assets/eras/ww1/weapons/"
const GRIP_POSES_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const BRITISH := "british"
const GERMAN := "german"
const FACTIONS: Array[String] = [BRITISH, GERMAN]
const DEFAULT_FACTION := BRITISH
const DEFAULT_HEIGHT_M := 1.8

const FACTION_INFO: Dictionary = {
	BRITISH: {
		"side": "british_commonwealth",
		"label": "British Commonwealth",
		"short": "BRITISH",
		"weapon_id": "smle_no1_mk3",
		"color": Color(0.68, 0.55, 0.29, 1.0),
		"accent": Color(0.82, 0.62, 0.25, 1.0),
		"uniform": Color(0.48, 0.42, 0.28, 1.0),
		"helmet_glyph": "brodie",
	},
	GERMAN: {
		"side": "german_empire",
		"label": "German Empire",
		"short": "GERMAN",
		"weapon_id": "gewehr_98",
		"color": Color(0.44, 0.53, 0.51, 1.0),
		"accent": Color(0.58, 0.70, 0.66, 1.0),
		"uniform": Color(0.36, 0.40, 0.36, 1.0),
		"helmet_glyph": "stahlhelm",
	},
}

const BRITISH_ORIGINS: Array[String] = [
	"scottish_highlander", "glasgow_dockworker", "london_east_end",
	"dublin_stoker", "kent_hop_picker", "welsh_collier",
	"canadian_timber_camp", "australian_outback", "newfoundland_fisherman",
	"south_african_prospector",
]
const GERMAN_ORIGINS: Array[String] = [
	"silesian_foundryman", "bavarian_forester", "prussian_landowner",
	"hanover_railman", "saxon_mechanic", "ruhr_miner",
]

static var _scene_cache: Dictionary = {}
static var _grip_doc_cache: Dictionary = {}


static func faction_for_side(side: String) -> String:
	var key := side.strip_edges().to_lower()
	if key == "german_empire" or key == "german" or key == "germany":
		return GERMAN
	return BRITISH


static func side_for_faction(faction: String) -> String:
	return str(faction_info(faction).get("side", "british_commonwealth"))


static func faction_for_origin(origin_id: String) -> String:
	return GERMAN if GERMAN_ORIGINS.has(origin_id) else BRITISH


static func faction_for_merc(merc: MercenaryData, side_override: String = "") -> String:
	if side_override.strip_edges() != "":
		return faction_for_side(side_override)
	if merc != null and merc.origin != null and str(merc.origin.era_id) != "":
		var default_side := EraContext.default_side(str(merc.origin.era_id))
		if default_side != "":
			return faction_for_side(default_side)
	return DEFAULT_FACTION


static func faction_info(faction: String) -> Dictionary:
	var key := faction.to_lower()
	if FACTION_INFO.has(key):
		return FACTION_INFO[key] as Dictionary
	return FACTION_INFO[DEFAULT_FACTION] as Dictionary


static func faction_label(faction: String) -> String:
	return str(faction_info(faction).get("label", "British Commonwealth"))


static func faction_short_label(faction: String) -> String:
	return str(faction_info(faction).get("short", "BRITISH"))


static func faction_color(faction: String) -> Color:
	return faction_info(faction).get("color", Color(0.68, 0.55, 0.29, 1.0)) as Color


static func faction_accent(faction: String) -> Color:
	return faction_info(faction).get("accent", Color(0.82, 0.62, 0.25, 1.0)) as Color


static func identity_tint(merc: MercenaryData, faction: String = DEFAULT_FACTION) -> Color:
	if merc == null:
		return Color(1.0, 1.0, 1.0, 1.0)
	var uniform := (faction_info(faction).get("uniform", Color(0.48, 0.42, 0.28, 1.0)) as Color).lightened(0.55)
	var skin := IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
	var wash := uniform.lerp(skin, 0.16)
	return Color(1.0, 1.0, 1.0, 1.0).lerp(wash, 0.14)


static func weapon_id_for_faction(faction: String) -> String:
	return str(faction_info(faction).get("weapon_id", "smle_no1_mk3"))


static func asset_id(faction: String, lod: int = 0) -> String:
	var f := faction_for_side(str(faction_info(faction).get("side", "")))
	var clamped := clampi(lod, 0, 2)
	return "%s_rifleman_lod%d" % [f, clamped]


static func asset_path(faction: String, lod: int = 0) -> String:
	var f := faction_for_side(str(faction_info(faction).get("side", "")))
	var clamped := clampi(lod, 0, 2)
	return "%s%s/%s_rifleman_lod%d.glb" % [ASSET_ROOT, f, f, clamped]


static func weapon_path(weapon_id: String, lod: int = 0) -> String:
	if weapon_id == "":
		return ""
	return "%s%s/%s_lod%d.glb" % [WEAPON_ROOT, weapon_id, weapon_id, clampi(lod, 0, 1)]


static func manifest_path(faction: String) -> String:
	var f := faction_for_side(str(faction_info(faction).get("side", "")))
	return "%s%s/manifest.json" % [ASSET_ROOT, f]


static func preview_asset_paths() -> Array[String]:
	var out: Array[String] = []
	for faction in FACTIONS:
		for lod in [0, 1]:
			var path := asset_path(faction, lod)
			if not out.has(path):
				out.append(path)
	for faction in FACTIONS:
		var weapon := weapon_path(weapon_id_for_faction(faction), 0)
		if weapon != "" and not out.has(weapon):
			out.append(weapon)
	return out


static func asset_exists(faction: String, lod: int = 0) -> bool:
	return FileAccess.file_exists(asset_path(faction, lod))


static func weapon_exists(faction: String) -> bool:
	return FileAccess.file_exists(weapon_path(weapon_id_for_faction(faction), 0))


static func _load_glb_scene(res_path: String) -> Node3D:
	if res_path == "":
		return null
	if _scene_cache.has(res_path):
		var cached: Variant = _scene_cache[res_path]
		if cached is Node3D:
			return (cached as Node3D).duplicate() as Node3D
		return null
	if not FileAccess.file_exists(res_path):
		return null
	var abs_path := ProjectSettings.globalize_path(res_path)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(abs_path, state) != OK:
		return null
	var scene := doc.generate_scene(state)
	if not (scene is Node3D):
		if scene != null:
			scene.free()
		return null
	_scene_cache[res_path] = scene
	return (scene as Node3D).duplicate() as Node3D


static func _find_skeleton(node: Node) -> Skeleton3D:
	var stack: Array = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is Skeleton3D:
			return current as Skeleton3D
		for child in current.get_children():
			stack.append(child)
	return null


static func _find_character_mesh(node: Node) -> MeshInstance3D:
	var stack: Array = [node]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is MeshInstance3D:
			return current as MeshInstance3D
		for child in current.get_children():
			stack.append(child)
	return null


static func load_character(faction: String, lod: int = 0) -> Dictionary:
	if not FACTION_INFO.has(faction):
		return {}
	var f := faction_for_side(str(faction_info(faction).get("side", "")))
	var path := asset_path(f, lod)
	var root := _load_glb_scene(path)
	if root == null:
		return {}
	var skeleton := _find_skeleton(root)
	var mesh := _find_character_mesh(root)
	if skeleton == null or mesh == null or mesh.mesh == null:
		root.free()
		return {}
	var bounds := mesh.get_aabb()
	var source_height := maxf(bounds.size.y, 0.1)
	var scale := DEFAULT_HEIGHT_M / source_height
	root.scale = Vector3.ONE * scale
	var asset := {
		"root": root,
		"skeleton": skeleton,
		"mesh": mesh,
		"faction": f,
		"side": side_for_faction(f),
		"lod": clampi(lod, 0, 2),
		"asset_id": asset_id(f, lod),
		"path": path,
		"source_height_m": source_height,
		"scale": scale,
		"height_m": source_height * scale,
		"feet_offset_y": bounds.position.y * scale,
	}
	return asset


static func load_weapon(weapon_id: String) -> Node3D:
	if weapon_id == "":
		return null
	return _load_glb_scene(weapon_path(weapon_id, 0))


static func load_grip_poses() -> Dictionary:
	if not _grip_doc_cache.is_empty():
		return _grip_doc_cache
	if not FileAccess.file_exists(GRIP_POSES_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRIP_POSES_PATH))
	if parsed is Dictionary:
		_grip_doc_cache = parsed
	return _grip_doc_cache


static func clear_cache() -> void:
	for path in _scene_cache.keys():
		var entry: Variant = _scene_cache[path]
		if entry is Node and is_instance_valid(entry):
			(entry as Node).free()
	_scene_cache.clear()
	_grip_doc_cache.clear()
