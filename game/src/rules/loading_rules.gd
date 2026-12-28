class_name LoadingRules
extends RefCounted

## Pure helpers for the loading transition: planned resource categories,
## progress mapping, stage labels and failure copy. Resource paths and
## mission runtime scenes are resolved through EraContext/EraRegistry
## (game/data/era_profiles.json) and mission data, so shared loading code stays
## era-agnostic.

const COMMAND_SCENE := "res://game/src/ui/hub.tscn"
const MIN_DISPLAY_SECONDS := 0.9
const TIMEOUT_SECONDS := 30.0
const LOADING_CATEGORIES: Array[String] = ["shaders", "audio", "content", "scenes"]


static func era_for_contract(contract: ContractData) -> String:
	return EraContext.era_for_contract(contract)


static func mission_definition_for(contract: ContractData, mission_def: Dictionary = {}) -> Dictionary:
	if not mission_def.is_empty():
		return mission_def
	if contract == null:
		return {}
	var content := ContentService.new()
	return content.get_mission_for_contract(
		str(contract.mission_id), str(contract.id), str(contract.era), str(contract.player_side)
	)


static func mission_scene_for(
	contract: ContractData = null, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> String:
	var resolved_mission := mission_definition_for(contract, mission_def)
	return MissionRuntimeRegistry.scene_for_loading(contract, resolved_mission, multiplayer_active)


static func runtime_scene_for(contract: ContractData = null, mission_def: Dictionary = {}) -> String:
	var resolved_mission := mission_definition_for(contract, mission_def)
	return MissionRuntimeRegistry.runtime_scene_for_contract(contract, resolved_mission)


static func category_paths_for_contract(contract: ContractData, category: String) -> Array[String]:
	return EraContext.loading_paths(era_for_contract(contract), category)


static func content_paths_for(era: String = "") -> Array[String]:
	var resolved := era if era != "" else EraContext.default_era_id()
	return EraContext.loading_paths(resolved, "content")


static func resource_plan_for_contract(
	contract: ContractData = null, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> Array[String]:
	var paths: Array[String] = []
	var resolved_mission := mission_definition_for(contract, mission_def)
	var scene := mission_scene_for(contract, resolved_mission, multiplayer_active)
	if scene != "":
		paths.append(scene)
	var runtime_scene := runtime_scene_for(contract, resolved_mission)
	if runtime_scene != "" and not paths.has(runtime_scene):
		paths.append(runtime_scene)
	var plan := EraContext.loading_plan(resolved_mission, contract)
	if bool(plan.get("ok", false)):
		for unit_v in (plan.get("units", []) as Array):
			if typeof(unit_v) != TYPE_DICTIONARY:
				continue
			var path := str((unit_v as Dictionary).get("path", "")).strip_edges()
			if path != "" and not paths.has(path):
				paths.append(path)
	var era := era_for_contract(contract)
	for category in LOADING_CATEGORIES:
		for path in EraContext.loading_paths(era, category):
			if not paths.has(path):
				paths.append(path)
	return paths


static func loading_plan_for_contract(
	contract: ContractData = null, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> Dictionary:
	var resolved_mission := mission_definition_for(contract, mission_def)
	var plan := EraContext.loading_plan(resolved_mission, contract)
	if bool(plan.get("ok", false)):
		plan["handoff_scene"] = mission_scene_for(contract, resolved_mission, multiplayer_active)
		plan["runtime_scene"] = runtime_scene_for(contract, resolved_mission)
	return plan


static func overall_progress(effective_done: float, total: float) -> float:
	if total <= 0.0:
		return 1.0
	return clampf(effective_done / total, 0.0, 1.0)


static func percent(progress01: float) -> int:
	return int(round(clampf(progress01, 0.0, 1.0) * 100.0))


static func stage_label_for_path(path: String) -> String:
	if path.contains("/characters/"):
		return "Loading era character assets"
	if path.contains("/audio/"):
		return "Loading audio beds and cues"
	if path.ends_with(".gdshader"):
		return "Compiling mission shaders"
	if path.contains("/data/"):
		return "Reading local content tables"
	if path.contains("/pocket/") or path.contains("/terrain/") or path.contains("/trench_kit/") or path.contains("/animations/"):
		return "Preparing terrain, models and animation assets"
	if path.ends_with(".tscn") and path.get_file().contains("mission"):
		return "Preparing mission scenes and world"
	return "Preparing deployment resources"


static func failure_message(reason: String) -> String:
	var clean := reason.strip_edges()
	if clean == "":
		return "Deployment preparation failed. Return to the command post and try again."
	return "Deployment preparation failed: %s. Return to the command post and try again." % clean


static func timeout_message() -> String:
	return "Deployment preparation timed out while loading mission resources. Return to the command post and try again."


static func ready_status() -> String:
	return "Mission resources ready. Entering the briefing."
