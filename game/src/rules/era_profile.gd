class_name EraProfile
extends RefCounted

## Typed wrapper and validator for one era profile entry from
## `game/data/era_profiles.json`. Profiles describe presentation, copy,
## content paths, factions, asset roots, audio and mission-runtime routing for
## an era without hardcoding that era in shared components.

const PROFILE_SCHEMA := "janus-era-profile-v1"
const REQUIRED_COLOR_TOKENS: Array[String] = [
	"bg", "bg_deep", "panel", "panel_alt", "card", "card_hover",
	"card_selected", "border", "border_soft", "border_strong", "gold",
	"gold_bright", "gold_dark", "brass_pale", "brass_deep", "olive",
	"olive_deep", "paper", "rust", "mud", "khaki", "feldgrau", "text",
	"muted", "dim", "success", "warning", "danger", "info", "focus",
]
const REQUIRED_FONT_TOKENS: Array[String] = ["display", "title", "heading", "body", "small", "micro"]
const REQUIRED_GLYPH_TOKENS: Array[String] = [
	"company", "contract", "roster", "recruit", "kit", "mission",
	"briefing", "victory", "defeat", "casualty", "extract", "lobby",
	"loading", "backdrop",
]
const REQUIRED_COPY_TEXT_KEYS: Array[String] = [
	"era_label", "title", "tagline", "date_label", "place_label", "setting", "loading_title",
]
const REQUIRED_CATALOG_KEYS: Array[String] = ["weapons", "enemies", "maps", "missions", "roles", "identity", "kit"]
const DEFAULT_KIT_PATTERNS_PATH := "res://game/data/kit_patterns.json"
const REQUIRED_ASSET_ROOTS: Array[String] = ["characters", "weapons", "audio"]
const REQUIRED_AUDIO_KEYS: Array[String] = [
	"manifest", "schema", "runtime_module", "bus_profile", "ambience_bed", "ui_profile",
]
const REQUIRED_MAP_KEYS: Array[String] = [
	"renderer", "map_id", "sector_id", "region_label", "date_label", "sector_label",
]
const REQUIRED_PRELOAD_KEYS: Array[String] = ["content", "shaders", "audio", "scenes"]
const REQUIRED_THEME_STRING_KEYS: Array[String] = ["id", "backdrop", "emblem", "map_renderer", "era_badge", "audio_bed"]

var data: Dictionary = {}


func _init(p_data: Dictionary = {}) -> void:
	data = p_data.duplicate(true)


static func is_non_empty_string(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	return not str(value).strip_edges().is_empty()


static func is_int_value(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		return is_finite(number) and number == floorf(number)
	return false


static func is_hex_color(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var text := str(value)
	if text.length() != 7 or not text.begins_with("#"):
		return false
	var hex_chars := "0123456789abcdefABCDEF"
	for index in range(1, 7):
		if not hex_chars.contains(text[index]):
			return false
	return true


static func is_res_path(value: Variant, suffix: String = "") -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var text := str(value).strip_edges()
	if not text.begins_with("res://"):
		return false
	var relative := text.substr(6)
	if relative.is_empty() or relative.begins_with("/") or relative.contains("\\"):
		return false
	if relative.split("/").has(".."):
		return false
	if not suffix.is_empty() and not text.ends_with(suffix):
		return false
	return true


static func _check_str(mapping: Dictionary, key: String, label: String, errors: Array[String]) -> String:
	var value: Variant = mapping.get(key, null)
	if not is_non_empty_string(value):
		errors.append("%s missing non-empty '%s'" % [label, key])
		return ""
	return str(value).strip_edges()


static func _check_int(mapping: Dictionary, key: String, label: String, errors: Array[String], minimum: int = -2147483648) -> int:
	var value: Variant = mapping.get(key, null)
	if not is_int_value(value):
		errors.append("%s '%s' must be an integer" % [label, key])
		return 0
	var number := int(value)
	if number < minimum:
		errors.append("%s '%s' must be >= %d" % [label, key, minimum])
	return number


static func _check_color(mapping: Dictionary, key: String, label: String, errors: Array[String]) -> void:
	if not is_hex_color(mapping.get(key, null)):
		errors.append("%s '%s' must be a #RRGGBB hex color" % [label, key])


static func _check_res_path(mapping: Dictionary, key: String, label: String, errors: Array[String], suffix: String = "") -> void:
	if not is_res_path(mapping.get(key, null), suffix):
		errors.append("%s '%s' must be a res:// path" % [label, key])


static func _check_str_list(value: Variant, label: String, errors: Array[String], non_empty: bool = false) -> Array[String]:
	var out: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		errors.append("%s must be a list" % label)
		return out
	var items: Array = value
	if non_empty and items.is_empty():
		errors.append("%s must be a non-empty list" % label)
	for index in range(items.size()):
		var raw: Variant = items[index]
		if not is_non_empty_string(raw):
			errors.append("%s[%d] must be a non-empty string" % [label, index])
			continue
		var item := str(raw).strip_edges()
		if out.has(item):
			errors.append("%s contains duplicate '%s'" % [label, item])
		out.append(item)
	return out


static func _check_res_path_list(value: Variant, label: String, errors: Array[String], non_empty: bool = false, suffix: String = "") -> void:
	if typeof(value) != TYPE_ARRAY:
		errors.append("%s must be a list" % label)
		return
	var items: Array = value
	if non_empty and items.is_empty():
		errors.append("%s must be a non-empty list" % label)
	for index in range(items.size()):
		if not is_res_path(items[index], suffix):
			errors.append("%s[%d] must be a res:// path" % [label, index])


static func _require_dict(mapping: Dictionary, key: String, label: String, errors: Array[String]) -> Dictionary:
	var value: Variant = mapping.get(key, null)
	if typeof(value) != TYPE_DICTIONARY:
		errors.append("%s must be an object" % label)
		return {}
	return value as Dictionary


static func validate(profile: Variant, era_id: String = "") -> Array[String]:
	var errors: Array[String] = []
	if typeof(profile) != TYPE_DICTIONARY:
		errors.append("era profile must be an object")
		return errors
	var mapping: Dictionary = profile
	var label := "Era profile '%s'" % era_id if not era_id.is_empty() else "Era profile"
	if str(mapping.get("schema", "")) != PROFILE_SCHEMA:
		errors.append("%s schema must be '%s'" % [label, PROFILE_SCHEMA])
	var declared_id := _check_str(mapping, "era_id", label, errors)
	if not era_id.is_empty() and not declared_id.is_empty() and declared_id != era_id:
		errors.append("%s era_id must match its registry key" % label)

	var world := _require_dict(mapping, "world", "%s world" % label, errors)
	_check_str(world, "period", "%s world" % label, errors)
	_check_str(world, "region", "%s world" % label, errors)
	_check_str(world, "sector_id", "%s world" % label, errors)
	_check_int(world, "year", "%s world" % label, errors)

	var copy_block := _require_dict(mapping, "copy", "%s copy" % label, errors)
	for key in REQUIRED_COPY_TEXT_KEYS:
		_check_str(copy_block, key, "%s copy" % label, errors)
	_check_str_list(copy_block.get("boot_tags", null), "%s copy.boot_tags" % label, errors, true)

	var theme := _require_dict(mapping, "theme", "%s theme" % label, errors)
	for key in REQUIRED_THEME_STRING_KEYS:
		_check_str(theme, key, "%s theme" % label, errors)
	var tokens := _require_dict(theme, "tokens", "%s theme.tokens" % label, errors)
	for key in REQUIRED_COLOR_TOKENS:
		_check_color(tokens, key, "%s theme.tokens" % label, errors)
	var fonts := _require_dict(theme, "fonts", "%s theme.fonts" % label, errors)
	for key in REQUIRED_FONT_TOKENS:
		_check_int(fonts, key, "%s theme.fonts" % label, errors, 1)
	var glyphs := _require_dict(theme, "glyphs", "%s theme.glyphs" % label, errors)
	for key in REQUIRED_GLYPH_TOKENS:
		_check_str(glyphs, key, "%s theme.glyphs" % label, errors)

	var factions := _require_dict(mapping, "factions", "%s factions" % label, errors)
	var sides: Dictionary = {}
	var sides_value: Variant = factions.get("sides", null)
	if typeof(sides_value) != TYPE_DICTIONARY:
		errors.append("%s factions.sides must be an object" % label)
	else:
		sides = sides_value as Dictionary
		if sides.is_empty():
			errors.append("%s factions.sides must be non-empty" % label)
		for side_key in sides.keys():
			if not is_non_empty_string(side_key):
				errors.append("%s factions.sides has an empty side id" % label)
				continue
			var side_label := "%s side '%s'" % [label, str(side_key)]
			var side_value: Variant = sides[side_key]
			if typeof(side_value) != TYPE_DICTIONARY:
				errors.append("%s must be an object" % side_label)
				continue
			var side: Dictionary = side_value
			_check_str(side, "label", side_label, errors)
			_check_str(side, "short_label", side_label, errors)
			_check_color(side, "color", side_label, errors)
			if side.has("faction_key"):
				_check_str(side, "faction_key", side_label, errors)
			if side.has("order"):
				_check_int(side, "order", side_label, errors)
	var player_sides := _check_str_list(
		factions.get("player_sides", null), "%s factions.player_sides" % label, errors, true
	)
	for side_id in player_sides:
		if not sides.has(side_id):
			errors.append("%s player_sides references unknown side '%s'" % [label, side_id])
	var default_side := _check_str(factions, "default_side", "%s factions" % label, errors)
	if not default_side.is_empty() and (not sides.has(default_side) or not player_sides.has(default_side)):
		errors.append("%s default_side must be a selectable side" % label)

	var content := _require_dict(mapping, "content", "%s content" % label, errors)
	_check_str(content, "pack_id", "%s content" % label, errors)
	_check_str(content, "layout", "%s content" % label, errors)
	_check_res_path(content, "data_root", "%s content" % label, errors)
	var catalogs := _require_dict(content, "catalogs", "%s content.catalogs" % label, errors)
	for key in REQUIRED_CATALOG_KEYS:
		if not catalogs.has(key):
			errors.append("%s content.catalogs missing '%s'" % [label, key])
		_check_res_path(catalogs, key, "%s content.catalogs" % label, errors)
	var asset_roots := _require_dict(content, "asset_roots", "%s content.asset_roots" % label, errors)
	for key in REQUIRED_ASSET_ROOTS:
		if not asset_roots.has(key):
			errors.append("%s content.asset_roots missing '%s'" % [label, key])
		_check_res_path(asset_roots, key, "%s content.asset_roots" % label, errors)
	if content.has("manifests"):
		var manifests := _require_dict(content, "manifests", "%s content.manifests" % label, errors)
		for key in manifests.keys():
			_check_res_path(manifests, str(key), "%s content.manifests" % label, errors)
	if content.has("provenance"):
		_check_res_path_list(content.get("provenance", null), "%s content.provenance" % label, errors)

	var map_block := _require_dict(mapping, "map", "%s map" % label, errors)
	for key in REQUIRED_MAP_KEYS:
		_check_str(map_block, key, "%s map" % label, errors)
	if str(map_block.get("renderer", "")).strip_edges() != str(theme.get("map_renderer", "")).strip_edges():
		errors.append("%s map.renderer must match theme.map_renderer" % label)

	var audio := _require_dict(mapping, "audio", "%s audio" % label, errors)
	for key in REQUIRED_AUDIO_KEYS:
		_check_str(audio, key, "%s audio" % label, errors)
	_check_res_path(audio, "manifest", "%s audio" % label, errors)

	var runtime := _require_dict(mapping, "runtime", "%s runtime" % label, errors)
	var runtime_kind := _check_str(runtime, "kind", "%s runtime" % label, errors)
	var scenes := _require_dict(runtime, "mission_runtime_scenes", "%s runtime.mission_runtime_scenes" % label, errors)
	if runtime.has("mission_runtime_scenes") and typeof(runtime.get("mission_runtime_scenes", null)) == TYPE_DICTIONARY and scenes.is_empty():
		errors.append("%s runtime.mission_runtime_scenes must be non-empty" % label)
	for kind in scenes.keys():
		if not is_non_empty_string(kind):
			errors.append("%s runtime.mission_runtime_scenes has an empty runtime kind" % label)
			continue
		_check_res_path(scenes, str(kind), "%s runtime scene '%s'" % [label, str(kind)], errors, ".tscn")
	if not runtime_kind.is_empty() and not scenes.has(runtime_kind):
		errors.append("%s runtime.kind must be present in mission_runtime_scenes" % label)
	var mission_ids := _check_str_list(runtime.get("mission_ids", null), "%s runtime.mission_ids" % label, errors, true)
	var default_mission := _check_str(runtime, "default_mission_id", "%s runtime" % label, errors)
	if not default_mission.is_empty() and not mission_ids.has(default_mission):
		errors.append("%s runtime.default_mission_id must be listed in mission_ids" % label)
	for mapping_key in ["mission_kind_runtime", "mission_overrides"]:
		if not runtime.has(mapping_key):
			continue
		var mapping_block := _require_dict(runtime, mapping_key, "%s runtime.%s" % [label, mapping_key], errors)
		for key in mapping_block.keys():
			if not is_non_empty_string(key):
				errors.append("%s runtime.%s has an empty key" % [label, mapping_key])
				continue
			var mapped_kind := str(mapping_block[key]).strip_edges()
			if not is_non_empty_string(mapping_block[key]):
				errors.append("%s runtime.%s['%s'] must be a runtime kind" % [label, mapping_key, str(key)])
			elif not scenes.has(mapped_kind):
				errors.append("%s runtime.%s['%s'] references unknown runtime kind '%s'" % [label, mapping_key, str(key), mapped_kind])
	if runtime.has("legacy_fallback_scene"):
		_check_res_path(runtime, "legacy_fallback_scene", "%s runtime" % label, errors, ".tscn")
	var preload_block := _require_dict(runtime, "preload", "%s runtime.preload" % label, errors)
	for key in REQUIRED_PRELOAD_KEYS:
		if not preload_block.has(key):
			errors.append("%s runtime.preload missing '%s'" % [label, key])
			continue
		_check_res_path_list(preload_block.get(key, null), "%s runtime.preload.%s" % [label, key], errors, key == "content")

	var save := _require_dict(mapping, "save", "%s save" % label, errors)
	var expected := _check_int(save, "expected_schema", "%s save" % label, errors)
	if expected < 1:
		errors.append("%s save.expected_schema must be >= 1" % label)
	var reset_below := _check_int(save, "hard_reset_below_schema", "%s save" % label, errors)
	if reset_below < 0 or reset_below > expected:
		errors.append("%s save.hard_reset_below_schema must be between 0 and expected_schema" % label)
	_check_str(save, "active_era_field", "%s save" % label, errors)
	_check_str_list(save.get("company_global_fields", null), "%s save.company_global_fields" % label, errors, true)
	_check_str_list(save.get("era_scoped_fields", null), "%s save.era_scoped_fields" % label, errors)
	return errors

func is_valid(expected_era_id: String = "") -> bool:
	return validate(data, expected_era_id).is_empty()


func era_id() -> String:
	return str(data.get("era_id", ""))


func _dict(value: Variant) -> Dictionary:
	return value as Dictionary if typeof(value) == TYPE_DICTIONARY else {}


func world() -> Dictionary:
	return _dict(data.get("world", {})).duplicate(true)


func copy_tokens() -> Dictionary:
	return _dict(data.get("copy", {})).duplicate(true)


func copy_value(key: String, fallback: Variant = "") -> Variant:
	var copy_block := _dict(data.get("copy", {}))
	return copy_block.get(key, fallback)


func theme() -> Dictionary:
	return _dict(data.get("theme", {})).duplicate(true)


func theme_tokens() -> Dictionary:
	return _dict(theme().get("tokens", {})).duplicate(true)


func factions() -> Dictionary:
	return _dict(data.get("factions", {})).duplicate(true)


func side_ids() -> Array[String]:
	var out: Array[String] = []
	var sides := _dict(factions().get("sides", {}))
	for side_id in sides.keys():
		out.append(str(side_id))
	out.sort()
	return out


func player_sides() -> Array[String]:
	var out: Array[String] = []
	for raw in _dict(data.get("factions", {})).get("player_sides", []):
		out.append(str(raw))
	return out


func default_side() -> String:
	return str(_dict(data.get("factions", {})).get("default_side", ""))


func side_info(side_id: String) -> Dictionary:
	var sides := _dict(_dict(data.get("factions", {})).get("sides", {}))
	var raw: Variant = sides.get(side_id, null)
	return _dict(raw).duplicate(true)


func map_config() -> Dictionary:
	return _dict(data.get("map", {})).duplicate(true)


func map_renderer() -> String:
	return str(map_config().get("renderer", ""))


func content() -> Dictionary:
	return _dict(data.get("content", {})).duplicate(true)


func catalog_path(key: String) -> String:
	var catalogs := _dict(_dict(data.get("content", {})).get("catalogs", {}))
	if not catalogs.has(key):
		return ""
	return str(catalogs[key])


func kit_manifest_path() -> String:
	return catalog_path("kit")


func kit_patterns_path() -> String:
	var catalogs := _dict(_dict(data.get("content", {})).get("catalogs", {}))
	if not catalogs.has("kit_patterns"):
		return DEFAULT_KIT_PATTERNS_PATH
	return str(catalogs["kit_patterns"])


func asset_root(key: String) -> String:
	var roots := _dict(_dict(data.get("content", {})).get("asset_roots", {}))
	if not roots.has(key):
		return ""
	return str(roots[key])


func audio() -> Dictionary:
	return _dict(data.get("audio", {})).duplicate(true)


func audio_manifest() -> String:
	return str(audio().get("manifest", ""))


func runtime_config() -> Dictionary:
	return _dict(data.get("runtime", {})).duplicate(true)


func runtime_kind() -> String:
	return str(runtime_config().get("kind", ""))


func mission_runtime_scenes() -> Dictionary:
	return _dict(runtime_config().get("mission_runtime_scenes", {})).duplicate(true)


func mission_ids() -> Array[String]:
	var out: Array[String] = []
	for raw in runtime_config().get("mission_ids", []):
		out.append(str(raw))
	return out


func default_mission_id() -> String:
	return str(runtime_config().get("default_mission_id", ""))


func preload_manifest() -> Dictionary:
	return _dict(runtime_config().get("preload", {})).duplicate(true)


func save_config() -> Dictionary:
	return _dict(data.get("save", {})).duplicate(true)


func loading_title() -> String:
	return str(copy_value("loading_title", ""))


func map_title() -> String:
	return str(map_config().get("region_label", ""))


func resolve_runtime_kind(mission_def: Dictionary = {}, mission_id: String = "", explicit_kind: String = "") -> String:
	var scenes := mission_runtime_scenes()
	var explicit := explicit_kind.strip_edges()
	if not explicit.is_empty():
		return explicit if scenes.has(explicit) else ""
	var def_kind := str(mission_def.get("runtime_kind", "")).strip_edges()
	if not def_kind.is_empty():
		return def_kind if scenes.has(def_kind) else ""
	var resolved_id := mission_id.strip_edges()
	if resolved_id.is_empty():
		resolved_id = str(mission_def.get("id", "")).strip_edges()
	var runtime := runtime_config()
	var overrides := _dict(runtime.get("mission_overrides", {}))
	if not resolved_id.is_empty() and overrides.has(resolved_id):
		var override_kind := str(overrides[resolved_id])
		return override_kind if scenes.has(override_kind) else ""
	var kind_map := _dict(runtime.get("mission_kind_runtime", {}))
	var mission_kind := str(mission_def.get("kind", "")).strip_edges()
	if not mission_kind.is_empty() and kind_map.has(mission_kind):
		var mapped := str(kind_map[mission_kind])
		return mapped if scenes.has(mapped) else ""
	var default_kind := str(runtime.get("kind", ""))
	return default_kind if scenes.has(default_kind) else ""


func runtime_scene_for_kind(kind: String) -> String:
	var scenes := mission_runtime_scenes()
	if not scenes.has(kind):
		return ""
	return str(scenes[kind])


func resolve_runtime_scene(mission_def: Dictionary = {}, mission_id: String = "", explicit_kind: String = "") -> String:
	var kind := resolve_runtime_kind(mission_def, mission_id, explicit_kind)
	if kind.is_empty():
		return ""
	return runtime_scene_for_kind(kind)
