class_name EraProfile
extends RefCounted

## Data-driven era profile helpers. Era-specific content paths, side labels/
## colours/aliases, runtime kind, loading plan, copy and theme tokens live in
## game/data/eras.json under each era's "profile" object so shared flow code
## never branches on a specific era id.

const CATALOG_PATH := "res://game/data/eras.json"

static var _catalog_override: Dictionary = {}
static var _catalog_cache: Dictionary = {}


static func set_catalog_override_for_tests(catalog: Dictionary) -> void:
	_catalog_override = catalog.duplicate(true)
	_catalog_cache.clear()


static func clear_catalog_override_for_tests() -> void:
	_catalog_override = {}
	_catalog_cache.clear()


static func catalog() -> Dictionary:
	if not _catalog_override.is_empty():
		return _catalog_override
	if not _catalog_cache.is_empty():
		return _catalog_cache
	if not FileAccess.file_exists(CATALOG_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	_catalog_cache = parsed as Dictionary
	return _catalog_cache


static func era_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in catalog().keys():
		var value: Variant = catalog()[key]
		if typeof(value) == TYPE_DICTIONARY:
			ids.append(str(key))
	ids.sort()
	return ids


static func has_era(era_id: String) -> bool:
	if era_id == "":
		return false
	var value: Variant = catalog().get(era_id, null)
	return typeof(value) == TYPE_DICTIONARY


static func default_era_id() -> String:
	var cat := catalog()
	var ids := era_ids()
	for era_id in ids:
		var entry: Dictionary = cat.get(era_id, {}) as Dictionary
		if bool(entry.get("active", false)):
			return era_id
	return ids[0] if not ids.is_empty() else ""


static func profile(era_id: String) -> Dictionary:
	var resolved := era_id
	if resolved == "" or not has_era(resolved):
		resolved = default_era_id()
	var value: Variant = catalog().get(resolved, {})
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return (value as Dictionary).duplicate(true)


static func profile_section(era_id: String, section: String) -> Dictionary:
	var entry := profile(era_id)
	var nested: Variant = entry.get("profile", {})
	if typeof(nested) == TYPE_DICTIONARY:
		var section_value: Variant = (nested as Dictionary).get(section, null)
		if typeof(section_value) == TYPE_DICTIONARY:
			return (section_value as Dictionary).duplicate(true)
	var direct: Variant = entry.get(section, null)
	if typeof(direct) == TYPE_DICTIONARY:
		return (direct as Dictionary).duplicate(true)
	return {}


static func profile_field(era_id: String, key: String, fallback: Variant = null) -> Variant:
	var nested: Variant = profile(era_id).get("profile", {})
	if typeof(nested) == TYPE_DICTIONARY and (nested as Dictionary).has(key):
		return (nested as Dictionary)[key]
	var entry := profile(era_id)
	if entry.has(key):
		return entry[key]
	return fallback


static func default_side(era_id: String) -> String:
	var explicit := str(profile_field(era_id, "default_player_side", "")).strip_edges()
	if explicit != "":
		return explicit
	var sides := player_sides(era_id)
	if not sides.is_empty():
		return sides[0]
	var factions := factions(era_id)
	if not factions.is_empty():
		return str((factions[0] as Dictionary).get("id", ""))
	return ""


static func player_sides(era_id: String) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = profile_field(era_id, "player_sides", [])
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			var side := str(item)
			if side != "" and not out.has(side):
				out.append(side)
	if out.is_empty():
		for faction in factions(era_id):
			var id := str((faction as Dictionary).get("id", ""))
			if id != "" and not out.has(id):
				out.append(id)
	return out


static func factions(era_id: String) -> Array:
	var raw: Variant = profile(era_id).get("factions", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


static func normalize_side(era_id: String, raw_side: String) -> String:
	var key := raw_side.strip_edges().to_lower()
	var canonical := player_sides(era_id)
	if canonical.has(key):
		return key
	var aliases: Variant = profile_field(era_id, "side_aliases", {})
	if typeof(aliases) == TYPE_DICTIONARY:
		var mapped := str((aliases as Dictionary).get(key, "")).strip_edges()
		if mapped != "" and (canonical.is_empty() or canonical.has(mapped)):
			return mapped
	return default_side(era_id)


static func side_info(era_id: String, side: String) -> Dictionary:
	var sides: Variant = profile_field(era_id, "sides", {})
	if typeof(sides) == TYPE_DICTIONARY:
		var value: Variant = (sides as Dictionary).get(side, {})
		if typeof(value) == TYPE_DICTIONARY:
			return value as Dictionary
	return {}


static func side_label(era_id: String, side: String) -> String:
	var info := side_info(era_id, side)
	var label := str(info.get("label", "")).strip_edges()
	if label != "":
		return label
	return side.replace("_", " ").to_upper()


static func side_short_label(era_id: String, side: String) -> String:
	var info := side_info(era_id, side)
	var short := str(info.get("short", "")).strip_edges()
	if short != "":
		return short
	return side_label(era_id, side)


static func side_color(era_id: String, side: String, fallback: Color = Color(0.55, 0.50, 0.38, 1.0)) -> Color:
	var info := side_info(era_id, side)
	var parsed: Variant = _parse_color(info.get("color", null))
	if parsed != null:
		return parsed as Color
	for faction_v in factions(era_id):
		if typeof(faction_v) == TYPE_DICTIONARY:
			var faction: Dictionary = faction_v as Dictionary
			if str(faction.get("id", "")) == side:
				var faction_color: Variant = _parse_color(faction.get("color", null))
				if faction_color != null:
					return faction_color as Color
	return fallback


static func side_faction(era_id: String, side: String) -> String:
	var info := side_info(era_id, side)
	var faction := str(info.get("faction", "")).strip_edges()
	if faction != "":
		return faction
	for faction_v in factions(era_id):
		if typeof(faction_v) == TYPE_DICTIONARY:
			var entry: Dictionary = faction_v as Dictionary
			if str(entry.get("id", "")) == side:
				var mapped := str(entry.get("preview_faction", entry.get("faction", ""))).strip_edges()
				if mapped != "":
					return mapped
	return side.strip_edges().to_lower()


static func content_paths_section(era_id: String) -> Dictionary:
	return profile_section(era_id, "content_paths")


static func content_path(era_id: String, key: String, fallback: String = "") -> String:
	var paths := content_paths_section(era_id)
	var value := str(paths.get(key, "")).strip_edges()
	return value if value != "" else fallback


static func loading_paths_for(era_id: String, category: String) -> Array[String]:
	var loading := profile_section(era_id, "loading")
	var out: Array[String] = []
	var raw: Variant = loading.get(category, [])
	if typeof(raw) == TYPE_ARRAY:
		for item in raw:
			var path := str(item).strip_edges()
			if path != "" and not out.has(path):
				out.append(path)
	return out


static func loading_paths(era_id: String) -> Array[String]:
	var out: Array[String] = []
	var loading := profile_section(era_id, "loading")
	for category in loading.keys():
		for path in loading_paths_for(era_id, str(category)):
			if not out.has(path):
				out.append(path)
	return out


static func runtime_kind(era_id: String) -> String:
	return str(profile_field(era_id, "runtime_kind", "")).strip_edges()


static func runtime_scene(era_id: String) -> String:
	return str(profile_field(era_id, "runtime_scene", "")).strip_edges()


static func copy(era_id: String, key: String, fallback: String = "") -> String:
	var copy_map := profile_section(era_id, "copy")
	if copy_map.has(key):
		return str(copy_map[key])
	return fallback


static func theme_tokens(era_id: String) -> Dictionary:
	return profile_section(era_id, "theme")


static func theme_color(era_id: String, token: String, fallback: Color = Color.WHITE) -> Color:
	var tokens := theme_tokens(era_id)
	if not tokens.has(token):
		return fallback
	var parsed: Variant = _parse_color(tokens[token])
	return parsed as Color if parsed != null else fallback


static func _parse_color(raw: Variant) -> Variant:
	if raw == null:
		return null
	if raw is Color:
		return raw
	if raw is Array and (raw as Array).size() >= 3:
		var arr: Array = raw
		var alpha := float(arr[3]) if arr.size() >= 4 else 1.0
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), alpha)
	if raw is String:
		var text := (raw as String).strip_edges()
		if text == "":
			return null
		if text.begins_with("#") or text.is_valid_html_color():
			return Color(text)
	return null
