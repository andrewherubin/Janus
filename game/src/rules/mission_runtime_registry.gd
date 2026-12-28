class_name MissionRuntimeRegistry
extends RefCounted

## Runtime/flow scene resolution backed by the shared era profile registry
## (EraRegistry / game/data/era_profiles.json). The profile maps mission
## runtime kinds to runtime scenes; an optional profile runtime.flow_scene
## selects the shared flow host that configures the runtime and owns results.
## Multiplayer LAN routing uses the profile's legacy_fallback_scene until an
## era supplies real co-op replication.


static func _mission_definition_for(contract: ContractData, mission_def: Dictionary) -> Dictionary:
	if not mission_def.is_empty():
		return mission_def
	if contract == null:
		return {}
	var content := ContentService.new()
	return content.get_mission_for_contract(
		str(contract.mission_id), str(contract.id), str(contract.era), str(contract.player_side)
	)


static func _mission_input_for(contract: ContractData, mission: Dictionary, era: String) -> Dictionary:
	var mission_input := mission.duplicate(true)
	if not mission_input.has("id") or str(mission_input.get("id", "")).strip_edges() == "":
		mission_input["id"] = str(contract.mission_id) if contract != null else ""
	mission_input["era"] = era
	return mission_input


static func resolve_for_contract(
	contract: ContractData, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> Dictionary:
	var mission := _mission_definition_for(contract, mission_def)
	var reg := EraContext.registry()
	var era := ""
	if contract != null and str(contract.era).strip_edges() != "":
		era = str(contract.era).strip_edges()
	elif str(mission.get("era", "")).strip_edges() != "":
		era = str(mission.get("era", "")).strip_edges()
	else:
		era = reg.default_era_id
	var descriptor: Dictionary = {}
	if contract != null and not mission.is_empty():
		var resolved := reg.resolve_contract(contract, mission, era)
		if bool(resolved.get("ok", false)):
			descriptor = resolved
	if descriptor.is_empty():
		var mission_input := _mission_input_for(contract, mission, era)
		if str(mission_input.get("id", "")).strip_edges() == "" and contract == null:
			var profile := reg.profile(era)
			if profile != null:
				mission_input["id"] = profile.default_mission_id()
		descriptor = reg.resolve_mission(mission_input, era)
	var runtime_scene := str(descriptor.get("mission_scene", ""))
	var runtime_kind := str(descriptor.get("runtime_kind", ""))
	var profile := reg.profile(era)
	var runtime_config: Dictionary = profile.runtime_config() if profile != null else {}
	var flow_scene := str(runtime_config.get("flow_scene", "")).strip_edges()
	if flow_scene == "":
		flow_scene = runtime_scene
	var loading_scene := flow_scene
	if multiplayer_active:
		var legacy := str(runtime_config.get("legacy_fallback_scene", "")).strip_edges()
		if legacy != "":
			loading_scene = legacy
	if loading_scene == "":
		loading_scene = runtime_scene
	return {
		"era": era,
		"runtime_kind": runtime_kind,
		"runtime_scene": runtime_scene,
		"flow_scene": flow_scene,
		"loading_scene": loading_scene,
		"descriptor": descriptor,
		"mission_def": mission,
	}


static func scene_for_loading(
	contract: ContractData, mission_def: Dictionary = {}, multiplayer_active: bool = false
) -> String:
	return str(resolve_for_contract(contract, mission_def, multiplayer_active).get("loading_scene", ""))


static func runtime_scene_for_contract(contract: ContractData, mission_def: Dictionary = {}) -> String:
	return str(resolve_for_contract(contract, mission_def, false).get("runtime_scene", ""))
