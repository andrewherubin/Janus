class_name ContentService
extends RefCounted

## Minimal content loader for Godot runtime (reads local JSON data).

const WEAPONS_PATH := "res://game/data/weapons.json"
const WEAPON_BY_CLASS := {
	"vanguard": "rifle_m24",
	"marksman": "shotgun_12ga",
	"support": "pistol_1911",
	"specialist": "rifle_30cal",
}


func load_weapons() -> Dictionary:
	if not FileAccess.file_exists(WEAPONS_PATH):
		push_warning("Janus: weapons.json not found at %s" % WEAPONS_PATH)
		return {}
	var file := FileAccess.open(WEAPONS_PATH, FileAccess.READ)
	if file == null:
		push_warning("Janus: could not open weapons.json")
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Janus: weapons.json invalid format")
		return {}
	return parsed


func get_weapon(weapon_id: String) -> Dictionary:
	var weapons := load_weapons()
	var value: Variant = weapons.get(weapon_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func get_weapon_for_class(class_type: String) -> Dictionary:
	var weapon_id := str(WEAPON_BY_CLASS.get(class_type, "rifle_m24"))
	return get_weapon(weapon_id)


func get_weapon_name(weapon_id: String) -> String:
	var weapon := get_weapon(weapon_id)
	if weapon.is_empty():
		return weapon_id
	return str(weapon.get("name", weapon_id))
