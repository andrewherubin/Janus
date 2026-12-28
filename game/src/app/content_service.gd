class_name ContentService
extends RefCounted

## Active-era content loader for the Godot runtime. Active catalogs are WW1
## Somme/Ancre; legacy_ww2_* files remain readable only for the legacy LAN
## mission scene until Phase 5 cleanup.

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


func load_sector_missions(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "sector_missions")
	if path == "":
		return {}
	return _load_json_dict(path, "%s sector missions" % resolved)


func load_kit_manifest(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "kit")
	if path == "":
		return {}
	return _load_json_dict(path, "%s kit manifest" % resolved)


func load_kit_patterns() -> Dictionary:
	var path := EraContext.content_path(EraContext.default_era_id(), "kit_patterns")
	if path == "":
		path = "res://game/data/kit_patterns.json"
	return _load_json_dict(path, "kit_patterns.json")


func load_company_traits() -> Dictionary:
	var rules_path := EraContext.content_path(EraContext.default_era_id(), "company_traits")
	if rules_path == "":
		rules_path = "res://game/data/company_traits.json"
	return _load_json_dict(rules_path, "company_traits.json")


func load_deeds() -> Dictionary:
	var path := EraContext.content_path(EraContext.default_era_id(), "deeds")
	if path == "":
		path = "res://game/data/deeds.json"
	return _load_json_dict(path, "deeds.json")


func load_company_rules() -> Dictionary:
	var path := EraContext.content_path(EraContext.default_era_id(), "company_rules")
	if path == "":
		path = "res://game/data/company_rules.json"
	return _load_json_dict(path, "company_rules.json")


func load_sector(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "sector")
	if path == "":
		return {}
	return _load_json_dict(path, "%s sector" % resolved)


func load_identity(era: String = "") -> Dictionary:
	var resolved := era if era != "" else EraContext.default_era_id()
	var path := EraContext.content_path(resolved, "identity")
	if path == "" or not FileAccess.file_exists(path):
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
	return str(enemy.get("name", enemy_id))


func describe_enemy_composition(enemy_ids: Array) -> String:
	var counts: Dictionary = {}
	for raw in enemy_ids:
		var enemy_id := str(raw)
		counts[enemy_id] = int(counts.get(enemy_id, 0)) + 1
	var keys: Array = counts.keys()
	keys.sort()
	var parts: Array[String] = []
	for enemy_id in keys:
		var enemy_name := get_enemy_name(str(enemy_id))
		var count := int(counts[enemy_id])
		if count <= 1:
			parts.append(enemy_name)
		else:
			parts.append("%s x%d" % [enemy_name, count])
	return ", ".join(parts)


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
