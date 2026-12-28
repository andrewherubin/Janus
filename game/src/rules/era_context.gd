class_name EraContext
extends RefCounted

## Cached access to the shared multi-era profile registry for flow/loading/
## contract helpers. All values come from game/data/era_profiles.json through
## EraRegistry/EraProfile/EraThemeTokens; tests can override the registry with
## the synthetic-era fixture without touching production data.

const REGISTRY_PATH := "res://game/data/era_profiles.json"

static var _registry_override: EraRegistry = null
static var _cached_registry: EraRegistry = null


static func set_registry_override_for_tests(registry: EraRegistry) -> void:
	_registry_override = registry


static func set_registry_path_override_for_tests(path: String) -> void:
	_registry_override = EraRegistry.from_path(path)


static func clear_registry_override_for_tests() -> void:
	_registry_override = null


static func registry() -> EraRegistry:
	if _registry_override != null:
		return _registry_override
	if _cached_registry == null:
		_cached_registry = EraRegistry.from_path(REGISTRY_PATH)
	return _cached_registry


static func default_era_id() -> String:
	return registry().default_era_id


static func era_for_contract(contract: ContractData) -> String:
	if contract != null and str(contract.era).strip_edges() != "":
		return str(contract.era).strip_edges()
	return default_era_id()


static func has_era(era_id: String) -> bool:
	return registry().has_era(era_id)


static func profile_for(era_id: String = "") -> EraProfile:
	var reg := registry()
	var requested := era_id.strip_edges()
	if requested != "":
		var direct := reg.profile_or_null(requested)
		if direct != null:
			return direct
	return reg.profile("")


static func profile_data(era_id: String = "") -> Dictionary:
	var profile := profile_for(era_id)
	if profile == null:
		return {}
	return profile.data.duplicate(true)


static func player_sides(era_id: String = "") -> Array[String]:
	var profile := profile_for(era_id)
	if profile == null:
		return []
	return profile.player_sides()


static func default_side(era_id: String = "") -> String:
	var profile := profile_for(era_id)
	if profile == null:
		return ""
	return profile.default_side()


static func normalize_side(era_id: String, raw_side: String) -> String:
	var profile := profile_for(era_id)
	if profile == null:
		return raw_side.strip_edges().to_lower()
	var key := raw_side.strip_edges().to_lower()
	for side_id in profile.player_sides():
		if side_id.to_lower() == key:
			return side_id
	for side_id in profile.side_ids():
		var info := profile.side_info(side_id)
		var faction_key := str(info.get("faction_key", "")).strip_edges().to_lower()
		if faction_key != "" and faction_key == key:
			return side_id
		if side_id.to_lower() == key:
			return side_id
	return profile.default_side()


static func side_meta(era_id: String, side: String) -> Dictionary:
	var profile := profile_for(era_id)
	if profile == null:
		return {}
	return profile.side_info(side)


static func side_label(era_id: String, side: String) -> String:
	var info := side_meta(era_id, side)
	var label := str(info.get("label", "")).strip_edges()
	if label != "":
		return label
	return side.replace("_", " ").to_upper()


static func side_short_label(era_id: String, side: String) -> String:
	var info := side_meta(era_id, side)
	var label := str(info.get("short_label", "")).strip_edges()
	if label != "":
		return label
	return side_label(era_id, side)


static func side_color(era_id: String, side: String, fallback: Color = Color(0.55, 0.50, 0.38, 1.0)) -> Color:
	var info := side_meta(era_id, side)
	return EraThemeTokens.parse_hex_color(info.get("color", null), fallback)


static func side_faction(era_id: String, side: String) -> String:
	var info := side_meta(era_id, side)
	var key := str(info.get("faction_key", "")).strip_edges()
	if key != "":
		return key
	return side.strip_edges().to_lower()


static func copy(era_id: String, key: String, fallback: String = "") -> String:
	var reg := registry()
	var value: Variant = reg.copy_value(key, era_id, fallback)
	if value == null:
		return fallback
	return str(value)


static func theme_for(era_id: String = "") -> EraThemeTokens:
	return registry().theme_for(era_id)


static func theme_color(era_id: String, token: String, fallback: Color = Color.WHITE) -> Color:
	return registry().theme_for(era_id).color(token, fallback)


static func loading_paths(era_id: String, category: String) -> Array[String]:
	var out: Array[String] = []
	var preload_data: Dictionary = registry().preload_manifest(era_id)
	var raw: Variant = preload_data.get(category, [])
	if typeof(raw) == TYPE_ARRAY:
		for item in (raw as Array):
			var path := str(item).strip_edges()
			if path != "" and not out.has(path):
				out.append(path)
	return out


static func content_path(era_id: String, key: String, fallback: String = "") -> String:
	var reg := registry()
	var path := reg.content_path(key, era_id)
	if path == "":
		return fallback
	return path


static func asset_root(era_id: String, key: String, fallback: String = "") -> String:
	var reg := registry()
	var root := reg.asset_root(key, era_id)
	if root == "":
		return fallback
	return root


static func audio_manifest(era_id: String = "") -> String:
	return registry().audio_manifest(era_id)


static func loading_plan(mission_def: Dictionary = {}, contract: ContractData = null) -> Dictionary:
	return registry().build_loading_plan(mission_def, contract)


static func resolve_mission(mission_def: Dictionary = {}, era_id: String = "") -> Dictionary:
	return registry().resolve_mission(mission_def, era_id)


static func resolve_contract(contract: ContractData, mission_def: Dictionary = {}, era_id: String = "") -> Dictionary:
	return registry().resolve_contract(contract, mission_def, era_id)
