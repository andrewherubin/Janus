class_name ContentService
extends RefCounted

## Active-era content loader for the Godot runtime (WW1 Somme/Ancre catalogs).
## Temporary legacy_ww2_* files remain readable through id-based lookup
## fallbacks so the legacy mission scene keeps working until the trench
## mission runtime replaces it.

const ACTIVE_ERA := "ww1"
const PLAYER_SIDES: Array[String] = ["british_commonwealth", "german_empire"]
const DEFAULT_PLAYER_SIDE := "british_commonwealth"
const WEAPONS_PATH := "res://game/data/weapons.json"
const ENEMIES_PATH := "res://game/data/enemies.json"
const MISSIONS_PATH := "res://game/data/missions.json"
const MAPS_PATH := "res://game/data/maps.json"
const LEGACY_WEAPONS_PATH := "res://game/data/legacy_ww2_weapons.json"
const LEGACY_ENEMIES_PATH := "res://game/data/legacy_ww2_enemies.json"
const LEGACY_MISSIONS_PATH := "res://game/data/legacy_ww2_missions.json"
const LEGACY_MAPS_PATH := "res://game/data/legacy_ww2_maps.json"
const WEAPON_BY_CLASS := {
	"vanguard": "smle_no1_mk3",
	"marksman": "smle_no1_mk3",
	"support": "webley_mk6",
	"specialist": "smle_no1_mk3",
}
const WEAPON_BY_CLASS_BY_SIDE := {
	"vanguard": {
		"british_commonwealth": "smle_no1_mk3",
		"german_empire": "gewehr_98",
	},
	"marksman": {
		"british_commonwealth": "smle_no1_mk3",
		"german_empire": "gewehr_98",
	},
	"support": {
		"british_commonwealth": "webley_mk6",
		"german_empire": "luger_p08",
	},
	"specialist": {
		"british_commonwealth": "smle_no1_mk3",
		"german_empire": "gewehr_98",
	},
}
const LEGACY_WEAPON_BY_CLASS := {
	"vanguard": "rifle_m24",
	"marksman": "shotgun_12ga",
	"support": "pistol_1911",
	"specialist": "rifle_30cal",
}


func load_weapons() -> Dictionary:
	return _load_json_dict(WEAPONS_PATH, "weapons.json")


func load_legacy_weapons() -> Dictionary:
	return _load_json_dict(LEGACY_WEAPONS_PATH, "legacy_ww2_weapons.json")


func load_enemies() -> Dictionary:
	return _load_json_dict(ENEMIES_PATH, "enemies.json")


func load_legacy_enemies() -> Dictionary:
	return _load_json_dict(LEGACY_ENEMIES_PATH, "legacy_ww2_enemies.json")


func load_missions() -> Dictionary:
	return _load_json_dict(MISSIONS_PATH, "missions.json")


func load_legacy_missions() -> Dictionary:
	return _load_json_dict(LEGACY_MISSIONS_PATH, "legacy_ww2_missions.json")


func load_maps() -> Dictionary:
	return _load_json_dict(MAPS_PATH, "maps.json")


func load_legacy_maps() -> Dictionary:
	return _load_json_dict(LEGACY_MAPS_PATH, "legacy_ww2_maps.json")


func active_era_profile(era: String = "") -> Dictionary:
	var resolved := era.strip_edges()
	if resolved == "":
		resolved = EraContext.default_era_id()
	return EraContext.profile_data(resolved)


func load_roles(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "roles")
	if path == "":
		return {}
	return _load_json_dict(path, "%s roles" % resolved)


func load_sector(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "sector")
	if path == "":
		return {}
	return _load_json_dict(path, "%s sector" % resolved)


func load_identity(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "identity")
	if path == "":
		return {}
	return _load_json_dict(path, "%s identity" % resolved)


func get_weapon(weapon_id: String) -> Dictionary:
	var value: Variant = load_weapons().get(weapon_id, {})
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		return value
	var legacy: Variant = load_legacy_weapons().get(weapon_id, {})
	return legacy if typeof(legacy) == TYPE_DICTIONARY else {}


func get_enemy(enemy_id: String) -> Dictionary:
	var value: Variant = load_enemies().get(enemy_id, {})
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		return value
	var legacy: Variant = load_legacy_enemies().get(enemy_id, {})
	return legacy if typeof(legacy) == TYPE_DICTIONARY else {}


func get_mission(mission_id: String, player_side: String = "") -> Dictionary:
	var mission: Dictionary = {}
	var active_value: Variant = load_missions().get(mission_id, {})
	if typeof(active_value) == TYPE_DICTIONARY and not (active_value as Dictionary).is_empty():
		mission = (active_value as Dictionary).duplicate(true)
	else:
		var legacy_value: Variant = load_legacy_missions().get(mission_id, {})
		if typeof(legacy_value) == TYPE_DICTIONARY and not (legacy_value as Dictionary).is_empty():
			mission = (legacy_value as Dictionary).duplicate(true)
	if not mission.is_empty():
		return apply_player_side(mission, player_side)
	return {}


func apply_player_side(mission_def: Dictionary, player_side: String) -> Dictionary:
	if player_side == "" or mission_def.is_empty():
		return mission_def
	var result: Dictionary = mission_def.duplicate(true)
	var enemy_pools: Variant = result.get("enemy_ids_by_player_side", {})
	if typeof(enemy_pools) == TYPE_DICTIONARY:
		var pool: Variant = (enemy_pools as Dictionary).get(player_side, [])
		if typeof(pool) == TYPE_ARRAY and not (pool as Array).is_empty():
			result["enemy_ids"] = (pool as Array).duplicate()
	result["player_side"] = player_side
	return result


func get_mission_for_contract(
	mission_id: String, contract_id: String, era: String, player_side: String = ""
) -> Dictionary:
	if mission_id != "":
		var bound := get_mission(mission_id, player_side)
		if not bound.is_empty():
			return bound
	if contract_id != "":
		var legacy_bound := get_mission(contract_id, player_side)
		if not legacy_bound.is_empty():
			return legacy_bound
	return pick_mission_for_era(era, player_side)


func get_map(map_id: String) -> Dictionary:
	if map_id == "":
		return {}
	var value: Variant = load_maps().get(map_id, {})
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		return value
	var legacy: Variant = load_legacy_maps().get(map_id, {})
	return legacy if typeof(legacy) == TYPE_DICTIONARY else {}


func get_map_ids() -> Array[String]:
	var maps := load_maps()
	var ids: Array[String] = []
	for key in maps.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func get_default_map_id() -> String:
	var ids := get_map_ids()
	return ids[0] if not ids.is_empty() else ""


func get_default_map() -> Dictionary:
	return get_map(get_default_map_id())


func get_map_site(map_id: String, site_id: String) -> Dictionary:
	if site_id == "":
		return {}
	var map_def := get_map(map_id)
	if map_def.is_empty():
		map_def = get_default_map()
	var sites: Variant = map_def.get("sites", {})
	if typeof(sites) != TYPE_DICTIONARY:
		return {}
	var value: Variant = (sites as Dictionary).get(site_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_site(site_id: String) -> Dictionary:
	if site_id == "":
		return {}
	for map_id in get_map_ids():
		var site := get_map_site(map_id, site_id)
		if not site.is_empty():
			return site
	for legacy_map_id in load_legacy_maps().keys():
		var legacy_site := get_map_site(str(legacy_map_id), site_id)
		if not legacy_site.is_empty():
			return legacy_site
	return {}


func get_default_site_for_map(map_def: Dictionary) -> Dictionary:
	var sites: Variant = map_def.get("sites", {})
	if typeof(sites) != TYPE_DICTIONARY:
		return {}
	var site_dict: Dictionary = sites
	if site_dict.has("juniper_pocket") and typeof(site_dict["juniper_pocket"]) == TYPE_DICTIONARY:
		return (site_dict["juniper_pocket"] as Dictionary).duplicate(true)
	if site_dict.has("village_outskirts") and typeof(site_dict["village_outskirts"]) == TYPE_DICTIONARY:
		return (site_dict["village_outskirts"] as Dictionary).duplicate(true)
	var keys: Array = site_dict.keys()
	keys.sort()
	for key in keys:
		var value: Variant = site_dict[key]
		if typeof(value) == TYPE_DICTIONARY:
			return (value as Dictionary).duplicate(true)
	return {}


func resolve_mission_layout(
	mission_id: String, contract_id: String, era: String, player_side: String = ""
) -> Dictionary:
	var mission_def := get_mission_for_contract(mission_id, contract_id, era, player_side)
	var map_id := str(mission_def.get("map_id", ""))
	var site_id := str(mission_def.get("site_id", ""))
	var map_def := get_map(map_id)
	if map_def.is_empty():
		map_def = get_default_map()
	if map_def.is_empty():
		return MissionLayout.fallback_legacy(mission_def, era, contract_id)
	if site_id == "" or get_map_site(str(map_def.get("id", "")), site_id).is_empty():
		var default_site := get_default_site_for_map(map_def)
		if not default_site.is_empty():
			site_id = str(default_site.get("id", site_id))
	if site_id == "":
		return MissionLayout.fallback_legacy(mission_def, era, contract_id)
	return MissionLayout.from_defs(map_def, site_id, mission_def, era, contract_id)


func get_enemy_name(enemy_id: String) -> String:
	var enemy := get_enemy(enemy_id)
	if enemy.is_empty():
		return enemy_id
	return str(enemy.get("name", enemy_id))


func describe_enemy_composition(enemy_ids: Array) -> String:
	var counts: Dictionary = {}
	var order: Array[String] = []
	for raw in enemy_ids:
		var enemy_id := str(raw)
		if enemy_id == "":
			continue
		if not counts.has(enemy_id):
			counts[enemy_id] = 0
			order.append(enemy_id)
		counts[enemy_id] = int(counts[enemy_id]) + 1
	var parts: Array[String] = []
	for enemy_id in order:
		var enemy_name := get_enemy_name(enemy_id)
		var count := int(counts[enemy_id])
		if count <= 1:
			parts.append(enemy_name)
		else:
			parts.append("%s x%d" % [enemy_name, count])
	return ", ".join(parts)


func get_weapon_for_class(
	class_type: String, player_side: String = "", era: String = ""
) -> Dictionary:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = EraContext.default_era_id()
	var resolved_side := player_side.strip_edges()
	if resolved_side == "":
		resolved_side = EraContext.default_side(resolved_era)
	if resolved_era == "wwii":
		var legacy_weapon_id := str(LEGACY_WEAPON_BY_CLASS.get(class_type, "rifle_m24"))
		return get_weapon(legacy_weapon_id)
	var weapon_id := role_primary_weapon_id(class_type, resolved_side)
	if weapon_id == "":
		var by_side: Dictionary = WEAPON_BY_CLASS_BY_SIDE.get(class_type, WEAPON_BY_CLASS_BY_SIDE["vanguard"])
		weapon_id = str(by_side.get(resolved_side, WEAPON_BY_CLASS.get(class_type, "smle_no1_mk3")))
	return get_weapon(weapon_id)


func role_entry_for_class(class_type: String) -> Dictionary:
	var roles: Variant = load_roles().get("roles", {})
	if typeof(roles) != TYPE_DICTIONARY:
		return {}
	var role_map: Dictionary = roles
	for role_id in role_map.keys():
		var entry: Variant = role_map[role_id]
		if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("class_type", "")) == class_type:
			var copy: Dictionary = (entry as Dictionary).duplicate(true)
			copy["id"] = str(role_id)
			return copy
	return {}


func role_label_for_class(class_type: String) -> String:
	var entry := role_entry_for_class(class_type)
	var label := str(entry.get("label", "")).strip_edges()
	if label != "":
		return label
	match class_type:
		"marksman":
			return "Sniper"
		"support":
			return "Signaller-Bearer"
		"specialist":
			return "Bomber"
		_:
			return "Rifleman"


func role_primary_weapon_id(class_type: String, player_side: String = "") -> String:
	var resolved_side := player_side
	if resolved_side == "":
		resolved_side = EraContext.default_side(EraContext.default_era_id())
	var entry := role_entry_for_class(class_type)
	var by_side: Variant = entry.get("primary_by_side", {})
	if typeof(by_side) == TYPE_DICTIONARY:
		var weapon_id := str((by_side as Dictionary).get(resolved_side, "")).strip_edges()
		if weapon_id != "":
			return weapon_id
	return ""


func role_kit_for_class(class_type: String, player_side: String = "") -> Array[String]:
	var out: Array[String] = []
	var resolved_side := player_side
	if resolved_side == "":
		resolved_side = EraContext.default_side(EraContext.default_era_id())
	var entry := role_entry_for_class(class_type)
	var kits: Variant = entry.get("kit_by_side", {})
	if typeof(kits) == TYPE_DICTIONARY:
		var raw: Variant = (kits as Dictionary).get(resolved_side, entry.get("kit", []))
		if typeof(raw) == TYPE_ARRAY:
			for item in raw:
				out.append(str(item))
			return out
	var fallback: Variant = entry.get("kit", [])
	if typeof(fallback) == TYPE_ARRAY:
		for item in fallback:
			out.append(str(item))
	return out


func get_weapon_name(weapon_id: String) -> String:
	var weapon := get_weapon(weapon_id)
	if weapon.is_empty():
		return weapon_id
	return str(weapon.get("name", weapon_id))


func get_default_enemy_ids() -> Array[String]:
	var enemies := load_enemies()
	var ids: Array[String] = []
	for key in enemies.keys():
		ids.append(str(key))
	ids.sort()
	if ids.is_empty():
		return ["german_rifleman"]
	return ids


func get_mission_ids_for_era(era: String) -> Array[String]:
	var ids: Array[String] = []
	var missions := load_missions()
	for key in missions.keys():
		var mission: Variant = missions[key]
		if typeof(mission) == TYPE_DICTIONARY and str((mission as Dictionary).get("era", "")) == era:
			ids.append(str(key))
	var legacy_missions := load_legacy_missions()
	for key in legacy_missions.keys():
		var mission: Variant = legacy_missions[key]
		if typeof(mission) == TYPE_DICTIONARY and str((mission as Dictionary).get("era", "")) == era:
			ids.append(str(key))
	ids.sort()
	return ids


func pick_mission_for_era(era: String, player_side: String = "") -> Dictionary:
	var ids := get_mission_ids_for_era(era)
	if ids.is_empty():
		return {}
	return get_mission(ids[0], player_side)


func role_for_class(class_type: String) -> String:
	var roles: Variant = load_roles().get("roles", {})
	if typeof(roles) == TYPE_DICTIONARY:
		var role_map: Dictionary = roles
		for role_id in role_map.keys():
			var entry: Variant = role_map[role_id]
			if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("class_type", "")) == class_type:
				return str(role_id)
	match class_type:
		"marksman":
			return "sniper"
		"support":
			return "signaller"
		"specialist":
			return "bomber"
		_:
			return "rifleman"


func _load_json_dict(path: String, label: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("Janus: %s not found at %s" % [label, path])
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Janus: could not open %s" % label)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Janus: %s invalid format" % label)
		return {}
	return parsed
