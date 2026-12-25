class_name ContentService
extends RefCounted

## Minimal content loader for Godot runtime (reads local JSON data).

const WEAPONS_PATH := "res://game/data/weapons.json"
const ENEMIES_PATH := "res://game/data/enemies.json"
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


func get_weapon(weapon_id: String) -> Dictionary:
	var weapons := load_weapons()
	var value: Variant = weapons.get(weapon_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_enemy(enemy_id: String) -> Dictionary:
	var enemies := load_enemies()
	var value: Variant = enemies.get(enemy_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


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
