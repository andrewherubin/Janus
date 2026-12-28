class_name MissionFlowRules
extends RefCounted

## Era-agnostic mission flow rules: contract/mission/era configuration for
## runtime scenes, normalized result mapping and apply-to-state progression.
## Runtime-specific data is supplied through contract/mission/era profile data
## rather than era id branches.

const SEED_MODULUS := 2147483647
const SEED_BASE := 1916
const SEED_MULTIPLIER := 31

const VICTORY_OUTCOMES: Array[String] = ["victory", "completed", "success", "win"]

const STAT_KEYS: Array[String] = [
	"elapsed_s", "kills", "shots_fired", "shots_hit", "accuracy",
	"objectives_done", "objectives_total", "waves_repelled", "waves_spawned",
	"damage_taken", "health", "enemies_remaining",
]


static func resolve_contract_config(contract: ContractData, mission_def: Dictionary = {}) -> Dictionary:
	var era := EraProfile.default_era_id()
	if contract != null and str(contract.era).strip_edges() != "":
		era = str(contract.era).strip_edges()
	var content := ContentService.new()
	var raw_side := "" if contract == null else str(contract.player_side)
	var side := EraProfile.normalize_side(era, raw_side)
	var mission_id := ""
	var contract_id := ""
	if contract != null:
		mission_id = str(contract.mission_id).strip_edges()
		contract_id = str(contract.id).strip_edges()
	var mission := mission_def.duplicate(true)
	if mission.is_empty():
		mission = content.get_mission_for_contract(mission_id, contract_id, era, side)
	if mission_id == "":
		mission_id = str(mission.get("id", "")).strip_edges()
	if mission_id == "":
		var ids := content.get_mission_ids_for_era(era)
		if not ids.is_empty():
			mission_id = ids[0]
	var runtime := MissionRuntimeRegistry.resolve_for_contract(contract, mission, false)
	return {
		"contract_id": contract_id,
		"era": era,
		"mission_id": mission_id,
		"player_side": side,
		"seed": seed_for(era, mission_id, side, contract_id),
		"runtime_kind": str(runtime.get("runtime_kind", "")),
		"runtime_scene": str(runtime.get("runtime_scene", "")),
		"flow_scene": str(runtime.get("flow_scene", "")),
	}


static func fallback_contract() -> ContractData:
	var era := EraProfile.default_era_id()
	var side := EraProfile.default_side(era)
	var content := ContentService.new()
	var ids := content.get_mission_ids_for_era(era)
	var mission_id := ids[0] if not ids.is_empty() else ""
	var contract_id := mission_id if mission_id != "" else "%s_fallback" % era
	return ContractData.new(contract_id, era, false, 1.0, mission_id, side)


static func seed_for(era: String, mission_id: String, player_side: String, contract_id: String) -> int:
	var text := "%s|%s|%s|%s" % [era, mission_id, player_side, contract_id]
	var value := SEED_BASE
	for index in range(text.length()):
		value = (value * SEED_MULTIPLIER + text.unicode_at(index)) % SEED_MODULUS
	return maxi(1, value)


static func runtime_options_for_contract(contract: ContractData, mission_def: Dictionary = {}) -> Dictionary:
	var config := resolve_contract_config(contract, mission_def)
	return {
		"contract_id": str(config.get("contract_id", "")),
		"era": str(config.get("era", "")),
		"mission_id": str(config.get("mission_id", "")),
		"player_side": str(config.get("player_side", "")),
		"seed": int(config.get("seed", SEED_BASE)),
		"runtime_kind": str(config.get("runtime_kind", "")),
		"runtime_scene": str(config.get("runtime_scene", "")),
		"flow_mode": true,
		"briefing": true,
	}


static func is_victory_result(result: Dictionary) -> bool:
	if bool(result.get("victory", false)):
		return true
	var outcome := str(result.get("outcome", "")).strip_edges().to_lower()
	return VICTORY_OUTCOMES.has(outcome)


static func normalize_result(
	result: Dictionary, contract: ContractData = null, mission_def: Dictionary = {}
) -> Dictionary:
	var config := resolve_contract_config(contract, mission_def)
	var era := str(result.get("era", "")).strip_edges()
	if era == "":
		era = str(config.get("era", EraProfile.default_era_id()))
	var mission_id := str(result.get("mission_id", "")).strip_edges()
	if mission_id == "":
		mission_id = str(config.get("mission_id", ""))
	var raw_side := str(result.get("side", ""))
	if raw_side.strip_edges() == "":
		raw_side = str(config.get("player_side", ""))
	var side := EraProfile.normalize_side(era, raw_side)
	var victory := is_victory_result(result)
	var reason := str(result.get("reason", "")).strip_edges()
	if reason == "":
		reason = "mission_complete" if victory else "mission_failed"
	var stats: Dictionary = {}
	for key in STAT_KEYS:
		if result.has(key):
			stats[key] = result[key]
	stats["kind"] = str(result.get("kind", str((_resolved_mission(contract, mission_def)).get("kind", ""))))
	return {
		"victory": victory,
		"outcome": "victory" if victory else "failure",
		"reason": reason,
		"era": era,
		"mission_id": mission_id,
		"player_side": side,
		"contract_id": str(result.get("contract_id", config.get("contract_id", ""))),
		"runtime_kind": str(result.get("runtime_kind", config.get("runtime_kind", ""))),
		"stats": stats,
	}


static func bonus_xp_percent(result: Dictionary, mission_def: Dictionary = {}) -> float:
	if not is_victory_result(result):
		return 0.0
	var raw: Variant = mission_def.get("victory_bonus_xp_percent", null)
	if raw == null:
		raw = mission_def.get("defense_bonus_percent", null)
	var rewards: Variant = mission_def.get("rewards", {})
	if raw == null and typeof(rewards) == TYPE_DICTIONARY:
		raw = (rewards as Dictionary).get("victory_bonus_xp_percent", null)
	if raw == null and typeof(rewards) == TYPE_DICTIONARY:
		raw = (rewards as Dictionary).get("defense_bonus_percent", null)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0.0
	var bonus := clampf(float(raw), 0.0, 1.0)
	if bonus <= 0.0:
		return 0.0
	var spawned := maxi(0, int(result.get("waves_spawned", 0)))
	var repelled := maxi(0, int(result.get("waves_repelled", 0)))
	if spawned > 0 and repelled < spawned:
		return 0.0
	return bonus


static func required_objective_ids(objectives: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(objectives) != TYPE_ARRAY:
		return out
	for obj_v in (objectives as Array):
		if obj_v == null:
			continue
		if bool(obj_v.get("optional")):
			continue
		out.append(str(obj_v.get("id")))
	return out


static func _resolved_mission(contract: ContractData, mission_def: Dictionary) -> Dictionary:
	if not mission_def.is_empty():
		return mission_def
	if contract == null:
		return {}
	var content := ContentService.new()
	return content.get_mission_for_contract(
		str(contract.mission_id), str(contract.id), str(contract.era), str(contract.player_side)
	)


static func apply_result(state: Object, result: Dictionary, mission_def: Dictionary = {}) -> Dictionary:
	if state == null:
		return {}
	var contract_v: Variant = state.get("active_contract")
	var contract: ContractData = contract_v as ContractData if contract_v is ContractData else null
	var resolved_mission := _resolved_mission(contract, mission_def)
	var normalized := normalize_result(result, contract, resolved_mission)
	var plan: Dictionary = {
		"victory": bool(normalized["victory"]),
		"outcome": str(normalized["outcome"]),
		"reason": str(normalized["reason"]),
		"era": str(normalized["era"]),
		"mission_id": str(normalized["mission_id"]),
		"player_side": str(normalized["player_side"]),
		"contract_id": str(normalized["contract_id"]),
		"runtime_kind": str(normalized["runtime_kind"]),
		"stats": (normalized["stats"] as Dictionary).duplicate(true),
		"completed_objectives": [],
		"bonus_xp_percent": 0.0,
		"permadeath": false,
		"dead_merc_uuid": "",
		"result": "",
		"cause": str(normalized["reason"]),
		"saved": true,
	}
	if bool(normalized["victory"]):
		var completed: Array[String] = []
		var objectives_v: Variant = state.get("objectives")
		if typeof(objectives_v) == TYPE_ARRAY:
			for obj_v in (objectives_v as Array):
				if obj_v == null or bool(obj_v.get("optional")):
					continue
				var obj_id := str(obj_v.get("id"))
				if obj_id == "":
					continue
				var ok := bool(state.call("complete_objective", obj_id))
				if ok:
					completed.append(obj_id)
		plan["completed_objectives"] = completed
		var bonus := bonus_xp_percent(result, resolved_mission)
		plan["bonus_xp_percent"] = bonus
		var final_result := str(state.call("extract_all", bonus, str(normalized["reason"])))
		plan["result"] = final_result
	else:
		plan["permadeath"] = true
		var dead_uuid := ""
		if state.has_method("get_active_merc"):
			var merc_v: Variant = state.call("get_active_merc")
			if merc_v != null:
				if merc_v is Object:
					var merc: Object = merc_v as Object
					merc.set("state", "dead")
					merc.set("health", 0)
					merc.set("bleed_timer", 0.0)
					dead_uuid = str(merc.get("merc_uuid"))
		plan["dead_merc_uuid"] = dead_uuid
		var fail_result := str(state.call("fail_mission", str(normalized["reason"])))
		plan["result"] = fail_result
	if state.has_method("save"):
		plan["saved"] = bool(state.call("save"))
	plan["cause"] = str(state.get("last_result_cause"))
	return plan
