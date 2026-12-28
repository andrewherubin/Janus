class_name EraRegistry
extends RefCounted

## Multi-era profile registry for the Godot runtime. Loads and validates
## `res://game/data/era_profiles.json`, resolves the active era's theme tokens,
## copy, factions, content paths, audio manifest and mission-runtime scene.
## A missing/invalid registry falls back to a neutral built-in profile so the
## shell stays usable; validation errors are recorded for tests/diagnostics.

const EraProfileScript = preload("res://game/src/rules/era_profile.gd")
const EraThemeTokensScript = preload("res://game/src/ui/era_theme_tokens.gd")

const DEFAULT_PROFILE_PATH := "res://game/data/era_profiles.json"
const PROFILES_SCHEMA := "janus-era-profiles-v1"
const CONTRACT_DESCRIPTOR_SCHEMA := "janus-contract-descriptor-v1"
const LOADING_PLAN_SCHEMA := "janus-loading-plan-v1"
const PRELOAD_STAGE_LABELS: Dictionary = {
	"content": "Reading local content tables",
	"shaders": "Compiling mission shaders",
	"audio": "Loading audio beds and cues",
	"scenes": "Preparing mission scenes and world",
}

var default_era_id: String = ""
var validation_errors: Array[String] = []
var source_error: String = ""
var fallback_active: bool = false
var _profiles: Dictionary = {}


static func from_dict(data: Variant) -> EraRegistry:
	var registry := EraRegistry.new()
	registry._load(data)
	return registry


static func from_path(path: String = DEFAULT_PROFILE_PATH) -> EraRegistry:
	var registry := EraRegistry.new()
	registry._load_from_path(path)
	return registry


static func fallback() -> EraRegistry:
	var registry := EraRegistry.new()
	registry._install_fallback()
	return registry


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


static func validate_registry(data: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(data) != TYPE_DICTIONARY:
		errors.append("era_profiles must be an object")
		return errors
	var root: Dictionary = data
	if str(root.get("schema", "")) != PROFILES_SCHEMA:
		errors.append("era_profiles schema must be '%s'" % PROFILES_SCHEMA)
	var default_era: Variant = root.get("default_era", null)
	if not EraProfileScript.is_non_empty_string(default_era):
		errors.append("era_profiles missing non-empty 'default_era'")
	var profiles_value: Variant = root.get("profiles", null)
	if typeof(profiles_value) != TYPE_DICTIONARY:
		errors.append("era_profiles 'profiles' must be an object")
		return errors
	var profiles_dict: Dictionary = profiles_value
	if profiles_dict.is_empty():
		errors.append("era_profiles 'profiles' must be non-empty")
		return errors
	for era_key in profiles_dict.keys():
		if not EraProfileScript.is_non_empty_string(era_key):
			errors.append("era_profiles has an empty profile key")
			continue
		var profile_errors := EraProfileScript.validate(profiles_dict[era_key], str(era_key).strip_edges())
		errors.append_array(profile_errors)
	var default_text := str(default_era).strip_edges() if EraProfileScript.is_non_empty_string(default_era) else ""
	if not default_text.is_empty() and not profiles_dict.has(default_text):
		errors.append("era_profiles default_era '%s' is not in profiles" % default_text)
	return errors


func _load_from_path(path: String) -> void:
	var parsed: Variant = _read_json(path)
	if typeof(parsed) != TYPE_DICTIONARY:
		source_error = "could not load era profile registry at %s" % path
		_install_fallback()
		return
	_load(parsed)


func _load(data: Variant) -> void:
	validation_errors = []
	source_error = ""
	fallback_active = false
	var errors := validate_registry(data)
	if not errors.is_empty():
		validation_errors = errors
		_install_fallback()
		return
	var root: Dictionary = data
	default_era_id = str(root["default_era"]).strip_edges()
	_profiles = {}
	var raw_profiles: Dictionary = root["profiles"]
	for era_key in raw_profiles.keys():
		var raw_profile: Dictionary = raw_profiles[era_key]
		_profiles[str(era_key).strip_edges()] = EraProfileScript.new(raw_profile.duplicate(true))


func _install_fallback() -> void:
	fallback_active = true
	default_era_id = "default"
	_profiles = {}
	_profiles["default"] = EraProfileScript.new(_fallback_profile_data())


static func _fallback_profile_data() -> Dictionary:
	return {
		"schema": EraProfileScript.PROFILE_SCHEMA,
		"era_id": "default",
		"world": {
			"period": "unknown",
			"year": 1900,
			"region": "Uncharted",
			"sector_id": "fallback_sector",
			"pocket_id": "fallback_pocket",
		},
		"copy": {
			"era_label": "Active Era",
			"title": "JANUS COMPANY",
			"tagline": "Janus Company operations.",
			"date_label": "UNDATED",
			"place_label": "UNCHARTED",
			"sector_label": "FALLBACK",
			"setting": "Uncharted sector",
			"loading_title": "Deployment",
			"boot_tags": ["PERMADEATH"],
		},
		"theme": {
			"id": "neutral",
			"backdrop": "minimal",
			"emblem": "compass",
			"map_renderer": "grid",
			"era_badge": "ERA",
			"audio_bed": "neutral_ambience",
			"tokens": {
				"bg": "#0D0E0F", "bg_deep": "#08090A", "panel": "#171A1B",
				"panel_alt": "#111314", "card": "#1E2224", "card_hover": "#282D30",
				"card_selected": "#2E3437", "border": "#4B5257", "border_soft": "#2D3336",
				"border_strong": "#8A9298", "gold": "#D9CC9E", "gold_bright": "#F2E9C4",
				"gold_dark": "#1A1810", "brass_pale": "#B8B08E", "brass_deep": "#3A3524",
				"olive": "#333D2E", "olive_deep": "#1D251B", "paper": "#D6D0BE",
				"rust": "#B0704C", "mud": "#3D3830", "khaki": "#A09068",
				"feldgrau": "#707E7A", "text": "#E6E8E4", "muted": "#A2A8A2",
				"dim": "#707670", "success": "#90D49A", "warning": "#E6CA6E",
				"danger": "#E0746A", "info": "#84B8D8", "focus": "#F2E9C4",
			},
			"fonts": {
				"display": 30, "title": 24, "heading": 18,
				"body": 14, "small": 12, "micro": 10,
			},
			"glyphs": {
				"company": "compass", "contract": "contracts", "roster": "mercenaries",
				"recruit": "plus", "kit": "crate", "mission": "target",
				"briefing": "manual", "victory": "check", "defeat": "cross",
				"casualty": "medic", "extract": "extract", "lobby": "signal",
				"loading": "rotate", "backdrop": "map",
			},
		},
		"factions": {
			"sides": {
				"neutral_side": {
					"label": "Neutral",
					"short_label": "NEUTRAL",
					"color": "#8A8F88",
					"faction_key": "neutral",
					"order": 0,
				},
			},
			"player_sides": ["neutral_side"],
			"default_side": "neutral_side",
		},
		"content": {
			"pack_id": "fallback",
			"layout": "fallback",
			"data_root": "res://game/data/",
			"catalogs": {
				"eras": "res://game/data/fallback/eras.json",
				"weapons": "res://game/data/fallback/weapons.json",
				"enemies": "res://game/data/fallback/enemies.json",
				"maps": "res://game/data/fallback/maps.json",
				"missions": "res://game/data/fallback/missions.json",
				"roles": "res://game/data/fallback/roles.json",
				"identity": "res://game/data/fallback/identity.json",
				"kit": "res://game/data/fallback/kit.json",
				"kit_patterns": "res://game/data/kit_patterns.json",
			},
			"asset_roots": {
				"characters": "res://game/assets/fallback/characters/",
				"weapons": "res://game/assets/fallback/weapons/",
				"audio": "res://game/assets/fallback/audio/",
			},
			"manifests": {},
		},
		"map": {
			"renderer": "grid",
			"map_id": "fallback_map",
			"sector_id": "fallback_sector",
			"region_label": "UNCHARTED",
			"date_label": "UNDATED",
			"sector_label": "FALLBACK",
		},
		"audio": {
			"manifest": "res://game/data/fallback_audio_manifest.json",
			"schema": "janus-neutral-audio-manifest-v0",
			"runtime_module": "AudioManager",
			"bus_profile": "neutral",
			"ambience_bed": "neutral_ambience",
			"ui_profile": "neutral",
		},
		"runtime": {
			"kind": "default",
			"mission_runtime_scenes": {"default": "res://game/src/ui/hub.tscn"},
			"mission_kind_runtime": {},
			"mission_overrides": {},
			"default_mission_id": "fallback_mission",
			"mission_ids": ["fallback_mission"],
			"preload": {
				"content": ["res://game/data/era_profiles.json"],
				"shaders": [],
				"audio": [],
				"scenes": ["res://game/src/ui/hub.tscn"],
			},
		},
		"save": {
			"expected_schema": 4,
			"active_era_field": "active_era_id",
			"hard_reset_below_schema": 4,
			"company_global_fields": ["id", "seed", "ledger", "cycle", "contracts_settled", "fees_earned", "pension_total_paid", "roster", "intake", "notice", "hall_of_fame", "veterans", "memorial", "legacy", "journal", "discovery", "settings", "onboarding"],
			"era_scoped_fields": ["completions", "discovery", "unlocks", "onboarding_seen", "contracts_completed"],
		},
	}


func is_valid() -> bool:
	return validation_errors.is_empty() and source_error.is_empty() and not fallback_active


func era_ids() -> Array[String]:
	var out: Array[String] = []
	for era_key in _profiles.keys():
		out.append(str(era_key))
	out.sort()
	return out


func has_era(era_id: String) -> bool:
	return _profiles.has(era_id.strip_edges())


func resolve(era_id: String = "", allow_fallback: bool = false) -> Dictionary:
	var requested := era_id.strip_edges()
	var resolved := ""
	var fallback_used := false
	if requested.is_empty():
		resolved = default_era_id
	elif _profiles.has(requested):
		resolved = requested
	elif allow_fallback:
		resolved = default_era_id
		fallback_used = true
	if resolved.is_empty() or not _profiles.has(resolved):
		return {
			"ok": false,
			"requested_era_id": requested,
			"era_id": "",
			"fallback_used": false,
			"profile": {},
		}
	var resolved_profile := _profiles[resolved] as EraProfile
	return {
		"ok": true,
		"requested_era_id": requested,
		"era_id": resolved,
		"fallback_used": fallback_used,
		"profile": resolved_profile.data.duplicate(true),
	}


func profile(era_id: String = "") -> EraProfile:
	var requested := era_id.strip_edges()
	if requested.is_empty():
		requested = default_era_id
	if _profiles.has(requested):
		return _profiles[requested] as EraProfile
	if _profiles.has(default_era_id):
		return _profiles[default_era_id] as EraProfile
	return null


func profile_or_null(era_id: String) -> EraProfile:
	return _profiles.get(era_id.strip_edges(), null) as EraProfile


func theme_for(era_id: String = "") -> EraThemeTokens:
	var era_profile := profile(era_id)
	if era_profile == null:
		return EraThemeTokensScript.from_theme({})
	return EraThemeTokensScript.from_era_profile(era_profile)


func theme_tokens(era_id: String = "") -> Dictionary:
	var era_profile := profile(era_id)
	if era_profile == null:
		return {}
	return era_profile.theme_tokens()


func copy_for(era_id: String = "") -> Dictionary:
	var era_profile := profile(era_id)
	if era_profile == null:
		return {}
	return era_profile.copy_tokens()


func copy_value(key: String, era_id: String = "", fallback: Variant = "") -> Variant:
	var era_profile := profile(era_id)
	if era_profile == null:
		return fallback
	return era_profile.copy_value(key, fallback)


func side_ids(era_id: String = "") -> Array[String]:
	var era_profile := profile(era_id)
	if era_profile == null:
		return []
	return era_profile.side_ids()


func player_sides(era_id: String = "") -> Array[String]:
	var era_profile := profile(era_id)
	if era_profile == null:
		return []
	return era_profile.player_sides()


func default_side(era_id: String = "") -> String:
	var era_profile := profile(era_id)
	if era_profile == null:
		return ""
	return era_profile.default_side()


func side_meta(side_id: String, era_id: String = "") -> Dictionary:
	var era_profile := profile(era_id)
	if era_profile == null:
		return {}
	return era_profile.side_info(side_id)


func side_label(side_id: String, era_id: String = "") -> String:
	return str(side_meta(side_id, era_id).get("label", ""))

func side_short_label(side_id: String, era_id: String = "") -> String:
	return str(side_meta(side_id, era_id).get("short_label", ""))


func side_color(side_id: String, era_id: String = "") -> Color:
	var raw: Variant = side_meta(side_id, era_id).get("color", null)
	return EraThemeTokensScript.parse_hex_color(raw, Color(0.55, 0.50, 0.38, 1.0))


func map_renderer(era_id: String = "") -> String:
	var era_profile := profile(era_id)
	if era_profile == null:
		return ""
	return era_profile.map_renderer()


func content_path(key: String, era_id: String = "") -> String:
	var era_profile := profile(era_id)
	if era_profile == null:
		return ""
	return era_profile.catalog_path(key)


func kit_manifest_path(era_id: String = "") -> String:
	return content_path("kit", era_id)


func kit_patterns_path(era_id: String = "") -> String:
	var era_profile := profile(era_id)
	if era_profile == null:
		return ""
	return era_profile.kit_patterns_path()


func asset_root(key: String, era_id: String = "") -> String:
	var era_profile := profile(era_id)
	if era_profile == null:
		return ""
	return era_profile.asset_root(key)


func audio_manifest(era_id: String = "") -> String:
	var era_profile := profile(era_id)
	if era_profile == null:
		return ""
	return era_profile.audio_manifest()


func save_config(era_id: String = "") -> Dictionary:
	var era_profile := profile(era_id)
	if era_profile == null:
		return {}
	return era_profile.save_config()


func preload_manifest(era_id: String = "") -> Dictionary:
	var era_profile := profile(era_id)
	if era_profile == null:
		return {}
	return era_profile.preload_manifest()


func resolve_mission(mission_def: Dictionary, era_id: String = "", runtime_kind: String = "") -> Dictionary:
	var requested_era := era_id.strip_edges()
	var mission_era := str(mission_def.get("era", "")).strip_edges()
	if not requested_era.is_empty() and not mission_era.is_empty() and requested_era != mission_era:
		return {"ok": false, "error": "mission era '%s' does not match era '%s'" % [mission_era, requested_era]}
	var resolved_era := requested_era if not requested_era.is_empty() else mission_era
	if resolved_era.is_empty():
		resolved_era = default_era_id
	if not _profiles.has(resolved_era):
		return {"ok": false, "error": "unknown era '%s'" % resolved_era}
	var era_profile := _profiles[resolved_era] as EraProfile
	var resolved_kind := era_profile.resolve_runtime_kind(mission_def, str(mission_def.get("id", "")), runtime_kind)
	if resolved_kind.is_empty():
		return {"ok": false, "error": "unknown runtime kind for mission '%s'" % str(mission_def.get("id", ""))}
	var map_def := era_profile.map_config()
	var theme_def := era_profile.theme()
	var audio_def := era_profile.audio()
	return {
		"ok": true,
		"schema": CONTRACT_DESCRIPTOR_SCHEMA,
		"era_id": resolved_era,
		"mission_id": str(mission_def.get("id", "")),
		"mission_kind": str(mission_def.get("kind", "")),
		"runtime_kind": resolved_kind,
		"mission_scene": era_profile.runtime_scene_for_kind(resolved_kind),
		"map_id": str(mission_def.get("map_id", map_def.get("map_id", ""))),
		"site_id": str(mission_def.get("site_id", map_def.get("sector_id", ""))),
		"map_renderer": era_profile.map_renderer(),
		"default_side": era_profile.default_side(),
		"theme_id": str(theme_def.get("id", "")),
		"audio_bed": str(audio_def.get("ambience_bed", "")),
	}


static func _field(obj: Variant, key: String, default_value: Variant) -> Variant:
	if typeof(obj) == TYPE_DICTIONARY:
		return (obj as Dictionary).get(key, default_value)
	if obj == null:
		return default_value
	if typeof(obj) == TYPE_OBJECT:
		var value: Variant = (obj as Object).get(key)
		if value != null:
			return value
	return default_value


func resolve_contract(contract: Variant, mission_def: Dictionary = {}, era_id: String = "") -> Dictionary:
	var raw_era := era_id.strip_edges()
	if raw_era.is_empty():
		raw_era = str(_field(contract, "era", "")).strip_edges()
	var mission_era := str(mission_def.get("era", "")).strip_edges()
	if raw_era.is_empty() and not mission_era.is_empty():
		raw_era = mission_era
	var resolved_era := raw_era if not raw_era.is_empty() else default_era_id
	if not _profiles.has(resolved_era):
		return {"ok": false, "error": "unknown era '%s'" % resolved_era}
	if not mission_era.is_empty() and mission_era != resolved_era:
		return {"ok": false, "error": "mission era '%s' does not match contract era '%s'" % [mission_era, resolved_era]}
	var era_profile := _profiles[resolved_era] as EraProfile
	var mission_id := str(_field(contract, "mission_id", "")).strip_edges()
	var mission_input: Dictionary = mission_def.duplicate(true)
	if not mission_input.is_empty():
		if mission_id.is_empty():
			mission_id = str(mission_input.get("id", "")).strip_edges()
		mission_input["id"] = mission_id
	else:
		mission_input = {"id": mission_id, "era": resolved_era}
	var mission_result := resolve_mission(mission_input, resolved_era)
	if not bool(mission_result.get("ok", false)):
		return mission_result
	var raw_side := str(_field(contract, "player_side", "")).strip_edges()
	var side_id := raw_side if not raw_side.is_empty() else era_profile.default_side()
	if not era_profile.player_sides().has(side_id):
		return {"ok": false, "error": "invalid player side '%s' for era '%s'" % [side_id, resolved_era]}
	var side_info := era_profile.side_info(side_id)
	var is_hard := bool(_field(contract, "is_hard", false))
	var raw_modifiers: Variant = _field(contract, "hard_modifiers", [])
	var hard_modifiers: Array = []
	if typeof(raw_modifiers) == TYPE_ARRAY:
		for item in (raw_modifiers as Array):
			hard_modifiers.append(str(item))
	return {
		"ok": true,
		"schema": CONTRACT_DESCRIPTOR_SCHEMA,
		"contract_id": str(_field(contract, "id", "")),
		"era_id": resolved_era,
		"mission_id": mission_id,
		"mission_kind": str(mission_result.get("mission_kind", "")),
		"runtime_kind": str(mission_result.get("runtime_kind", "")),
		"mission_scene": str(mission_result.get("mission_scene", "")),
		"map_renderer": str(mission_result.get("map_renderer", "")),
		"map_id": str(mission_result.get("map_id", "")),
		"site_id": str(mission_result.get("site_id", "")),
		"player_side": side_id,
		"player_side_label": str(side_info.get("label", "")),
		"player_side_short": str(side_info.get("short_label", "")),
		"player_side_color": str(side_info.get("color", "")),
		"faction_key": str(side_info.get("faction_key", side_id)),
		"is_hard": is_hard,
		"risk": str(_field(contract, "risk", "hard" if is_hard else "standard")),
		"base_fee": int(_field(contract, "base_fee", ContractRules.fee_for(is_hard))),
		"fee": int(_field(contract, "base_fee", ContractRules.fee_for(is_hard))),
		"optional_bonus": int(_field(contract, "optional_bonus", ContractRules.optional_bonus_value())),
		"optional_label": str(_field(contract, "optional_label", "optional objective")),
		"intel": str(_field(contract, "intel", "")),
		"hard_modifiers": hard_modifiers,
		"era_time": str(_field(contract, "era_time", "")),
		"location": str(_field(contract, "location", "")),
		"theme_id": str(mission_result.get("theme_id", "")),
		"audio_bed": str(mission_result.get("audio_bed", "")),
	}

func build_loading_plan(mission_def: Dictionary = {}, contract: Variant = null, era_id: String = "") -> Dictionary:
	var raw_era := era_id.strip_edges()
	if raw_era.is_empty() and contract != null:
		raw_era = str(_field(contract, "era", "")).strip_edges()
	if raw_era.is_empty():
		raw_era = str(mission_def.get("era", "")).strip_edges()
	var resolved_era := raw_era if not raw_era.is_empty() else default_era_id
	if not _profiles.has(resolved_era):
		return {"ok": false, "error": "unknown era '%s'" % resolved_era}
	var era_profile := _profiles[resolved_era] as EraProfile
	var mission_input: Dictionary = mission_def.duplicate(true)
	mission_input["era"] = resolved_era
	var mission_result := resolve_mission(mission_input, resolved_era)
	if not bool(mission_result.get("ok", false)):
		return mission_result
	var preload_data := era_profile.preload_manifest()
	var units: Array = []
	for kind in EraProfileScript.REQUIRED_PRELOAD_KEYS:
		var paths: Variant = preload_data.get(kind, [])
		if typeof(paths) != TYPE_ARRAY:
			continue
		for path in (paths as Array):
			units.append({
				"path": str(path),
				"kind": str(kind),
				"stage": str(PRELOAD_STAGE_LABELS.get(kind, "Preparing deployment resources")),
			})
	return {
		"ok": true,
		"schema": LOADING_PLAN_SCHEMA,
		"era_id": resolved_era,
		"mission_id": str(mission_result.get("mission_id", "")),
		"runtime_kind": str(mission_result.get("runtime_kind", "")),
		"mission_scene": str(mission_result.get("mission_scene", "")),
		"theme_id": str(mission_result.get("theme_id", "")),
		"title": era_profile.loading_title(),
		"era_badge": str(era_profile.theme().get("era_badge", "")),
		"audio_bed": str(era_profile.audio().get("ambience_bed", "")),
		"kit_manifest": era_profile.kit_manifest_path(),
		"kit_patterns": era_profile.kit_patterns_path(),
		"units": units,
	}


static func resolve_game_path(res_path: String, repo_root: String) -> String:
	if not EraProfileScript.is_res_path(res_path):
		return ""
	var relative := res_path.strip_edges().trim_prefix("res://")
	var parts: Array[String] = []
	for part in relative.split("/"):
		if not part.is_empty():
			parts.append(part)
	var joined := "/".join(parts)
	if repo_root.is_empty():
		return joined
	return repo_root.trim_suffix("/") + "/" + joined
