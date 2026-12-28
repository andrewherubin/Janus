class_name MissionRuntimeRegistry
extends RefCounted

## Data-driven mission runtime registry. Maps runtime_kind (or explicit
## runtime_scene fields in mission/era data) to the runtime scene and the flow
## host scene used by Loading/Results. Production definitions live in
## game/data/mission_runtimes.json; tests may inject a synthetic catalog.

const CATALOG_PATH := "res://game/data/mission_runtimes.json"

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


static func runtimes() -> Dictionary:
	var value: Variant = catalog().get("runtimes", {})
	return value as Dictionary if typeof(value) == TYPE_DICTIONARY else {}


static func default_flow_scene() -> String:
	return str(catalog().get("default_flow_scene", "")).strip_edges()


static func entry_for_kind(kind: String) -> Dictionary:
	if kind == "":
		return {}
	var value: Variant = runtimes().get(kind, {})
	return value as Dictionary if typeof(value) == TYPE_DICTIONARY else {}


static func runtime_scene_for_kind(kind: String) -> String:
	return str(entry_for_kind(kind).get("scene", "")).strip_edges()


static func flow_scene_for_kind(kind: String) -> String:
	var entry := entry_for_kind(kind)
	var flow := str(entry.get("flow_scene", "")).strip_edges()
	if flow != "":
		return flow
	var scene := str(entry.get("scene", "")).strip_edges()
	return scene if scene != "" else default_flow_scene()


static func _mission_definition_for(contract: ContractData, mission_def: Dictionary) -> Dictionary:
	if not mission_def.is_empty():
		return mission_def
	if contract == null:
		return {}
	var content := ContentService.new()
	return content.get_mission_for_contract(
		str(contract.mission_id), str(contract.id), str(contract.era), str(contract.player_side)
	)


static func resolve_for_contract(
	contract: ContractData, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> Dictionary:
	var mission := _mission_definition_for(contract, mission_def)
	var era := str(contract.era) if contract != null else str(mission.get("era", EraProfile.default_era_id()))
	if era == "":
		era = EraProfile.default_era_id()
	var kind := ""
	var runtime_scene := ""
	var flow_scene := ""
	if multiplayer_active:
		kind = str(mission.get("multiplayer_runtime_kind", "")).strip_edges()
		runtime_scene = str(mission.get("multiplayer_runtime_scene", "")).strip_edges()
		if runtime_scene == "" and kind != "":
			runtime_scene = runtime_scene_for_kind(kind)
		flow_scene = str(mission.get("multiplayer_flow_scene", "")).strip_edges()
		if flow_scene == "":
			flow_scene = str(entry_for_kind(kind).get("flow_scene", runtime_scene)).strip_edges()
		if flow_scene == "":
			flow_scene = runtime_scene if runtime_scene != "" else default_flow_scene()
	else:
		kind = str(mission.get("runtime_kind", "")).strip_edges()
		if kind == "":
			kind = EraProfile.runtime_kind(era)
		runtime_scene = str(mission.get("runtime_scene", "")).strip_edges()
		if runtime_scene == "":
			runtime_scene = runtime_scene_for_kind(kind)
		if runtime_scene == "":
			runtime_scene = EraProfile.runtime_scene(era)
		flow_scene = str(mission.get("flow_scene", "")).strip_edges()
		if flow_scene == "":
			flow_scene = flow_scene_for_kind(kind)
		if flow_scene == "" and runtime_scene != "":
			flow_scene = default_flow_scene()
		if runtime_scene == "" and flow_scene != "":
			runtime_scene = flow_scene
	if runtime_scene == "":
		runtime_scene = EraProfile.runtime_scene(era)
	if flow_scene == "":
		flow_scene = runtime_scene
	return {
		"era": era,
		"runtime_kind": kind,
		"runtime_scene": runtime_scene,
		"flow_scene": flow_scene,
		"mission_def": mission,
	}


static func scene_for_loading(
	contract: ContractData, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> String:
	return str(resolve_for_contract(contract, mission_def, multiplayer_active).get("flow_scene", ""))

static func runtime_scene_for_contract(contract: ContractData, mission_def: Dictionary = {}) -> String:
	return str(resolve_for_contract(contract, mission_def, false).get("runtime_scene", ""))
