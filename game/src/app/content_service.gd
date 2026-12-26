class_name ContentService
extends RefCounted

## Minimal content loader for Godot runtime (reads local JSON data).

const WEAPONS_PATH := "res://game/data/weapons.json"
const ENEMIES_PATH := "res://game/data/enemies.json"
const MISSIONS_PATH := "res://game/data/missions.json"
const WEAPON_BY_CLASS := {
	"vanguard": "rifle_m24",
	"marksman": "shotgun_12ga",
	"support": "pistol_1911",
	"specialist": "rifle_30cal",
}


func load_weapons() -> Dictionary:
	return _load_json_dict(WEAPONS_PATH, "weapons.json")


func load_enemies() -> Dictionary:
	return _load_json_dict(ENEMIES_PATH, "enemies.json")


func load_missions() -> Dictionary:
	return _load_json_dict(MISSIONS_PATH, "missions.json")


func get_weapon(weapon_id: String) -> Dictionary:
	var weapons := load_weapons()
	var value: Variant = weapons.get(weapon_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_enemy(enemy_id: String) -> Dictionary:
	var enemies := load_enemies()
	var value: Variant = enemies.get(enemy_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_mission(mission_id: String) -> Dictionary:
	var missions := load_missions()
	var value: Variant = missions.get(mission_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_mission_for_contract(mission_id: String, contract_id: String, era: String) -> Dictionary:
	if mission_id != "":
		var bound := get_mission(mission_id)
		if not bound.is_empty():
			return bound
	if contract_id != "":
		var legacy_bound := get_mission(contract_id)
		if not legacy_bound.is_empty():
			return legacy_bound
	return pick_mission_for_era(era)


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


func get_weapon_for_class(class_type: String) -> Dictionary:
	var weapon_id := str(WEAPON_BY_CLASS.get(class_type, "rifle_m24"))
	return get_weapon(weapon_id)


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
		return ["german_soldier"]
	return ids


func get_mission_ids_for_era(era: String) -> Array[String]:
	var missions := load_missions()
	var ids: Array[String] = []
	for key in missions.keys():
		var mission: Variant = missions[key]
		if typeof(mission) == TYPE_DICTIONARY and str((mission as Dictionary).get("era", "")) == era:
			ids.append(str(key))
	ids.sort()
	return ids


func pick_mission_for_era(era: String) -> Dictionary:
	var ids := get_mission_ids_for_era(era)
	if ids.is_empty():
		var all := load_missions()
		for key in all.keys():
			ids.append(str(key))
		ids.sort()
	if ids.is_empty():
		return {}
	return get_mission(ids[0])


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
