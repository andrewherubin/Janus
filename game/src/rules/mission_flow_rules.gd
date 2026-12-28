class_name MissionFlowRules
extends RefCounted

## Era-agnostic mission flow rules: contract/mission/era runtime options,
## deterministic seed, normalized mission result mapping and apply-to-GameState
## progression/permadeath/journal output. Era/profile data comes from
## EraRegistry/EraContext (game/data/era_profiles.json); no era id branches.

const MISSION_RESULT_SCHEMA := "janus-mission-result-v1"
const SEED_MODULUS := 2147483647
const SEED_BASE := 1916
const SEED_MULTIPLIER := 31

const VICTORY_OUTCOMES: Array[String] = ["victory", "completed", "success", "win"]

const STAT_KEYS: Array[String] = [
	"elapsed_s", "duration_s", "kills", "shots_fired", "shots_hit", "accuracy",
	"objectives_done", "objectives_completed", "objectives_total",
	"waves_repelled", "waves_spawned", "damage_taken", "health",
	"enemies_remaining",
]


static func _resolved_mission(contract: ContractData, mission_def: Dictionary) -> Dictionary:
	if not mission_def.is_empty():
		return mission_def
	var era := EraContext.era_for_contract(contract)
	var mission_id := str(contract.mission_id) if contract != null else ""
	var contract_id := str(contract.id) if contract != null else ""
	var side := str(contract.player_side) if contract != null else ""
	if mission_id == "" and contract_id == "":
		var profile := EraContext.profile_for(era)
		if profile != null:
			return {"id": profile.default_mission_id(), "era": era}
		return {}
	var content := ContentService.new()
	if mission_id == "":
		return {"id": "", "era": era}
	return content.get_mission_for_contract(mission_id, contract_id, era, side)


static func resolve_contract_config(contract: ContractData, mission_def: Dictionary = {}) -> Dictionary:
	var reg := EraContext.registry()
	var mission := _resolved_mission(contract, mission_def)
	var era := reg.default_era_id
	if contract != null and str(contract.era).strip_edges() != "":
		era = str(contract.era).strip_edges()
	elif str(mission.get("era", "")).strip_edges() != "":
		era = str(mission.get("era", "")).strip_edges()
	var runtime := MissionRuntimeRegistry.resolve_for_contract(contract, mission, false)
	var descriptor: Dictionary = runtime.get("descriptor", {}) as Dictionary
	var mission_id := ""
	var contract_id := ""
	var raw_side := ""
	if contract != null:
		mission_id = str(contract.mission_id).strip_edges()
		contract_id = str(contract.id).strip_edges()
		raw_side = str(contract.player_side)
	if mission_id == "":
		mission_id = str(mission.get("id", "")).strip_edges()
	if mission_id == "":
		mission_id = str(descriptor.get("mission_id", "")).strip_edges()
	if mission_id == "":
		var profile := EraContext.profile_for(era)
		if profile != null:
			mission_id = profile.default_mission_id()
	var side := EraContext.normalize_side(era, raw_side)
	if side == "" and contract != null and raw_side.strip_edges() != "":
		side = raw_side.strip_edges().to_lower()
	var runtime_kind := str(runtime.get("runtime_kind", descriptor.get("runtime_kind", "")))
	var runtime_scene := str(runtime.get("runtime_scene", descriptor.get("mission_scene", "")))
	var flow_scene := str(runtime.get("flow_scene", runtime_scene))
	return {
		"contract_id": contract_id,
		"era": era,
		"era_id": era,
		"mission_id": mission_id,
		"player_side": side,
		"seed": seed_for(era, mission_id, side, contract_id),
		"runtime_kind": runtime_kind,
		"runtime_scene": runtime_scene,
		"flow_scene": flow_scene,
		"contract_descriptor": descriptor.duplicate(true),
	}


static func fallback_contract() -> ContractData:
	var era := EraContext.default_era_id()
	var profile := EraContext.profile_for(era)
	var side := EraContext.default_side(era)
	var mission_id := ""
	if profile != null:
		mission_id = profile.default_mission_id()
		if mission_id == "":
			var ids: Array[String] = profile.mission_ids()
			mission_id = ids[0] if not ids.is_empty() else ""
	var contract_id := mission_id if mission_id != "" else "%s_fallback" % era
	return ContractData.new(contract_id, era, false, 1.0, mission_id, side)


static func seed_for(era: String, mission_id: String, player_side: String, contract_id: String) -> int:
	var text := "%s|%s|%s|%s" % [era, mission_id, player_side, contract_id]
	var value := SEED_BASE
	for index in range(text.length()):
		value = (value * SEED_MULTIPLIER + text.unicode_at(index)) % SEED_MODULUS
	return maxi(1, value)


static func runtime_options_for_contract(contract: ContractData, mission_def: Dictionary = {}) -> Dictionary:
	var mission := _resolved_mission(contract, mission_def)
	var config := resolve_contract_config(contract, mission)
	var descriptor: Dictionary = config.get("contract_descriptor", {}) as Dictionary
	var era := str(config.get("era_id", ""))
	var side := str(config.get("player_side", ""))
	var options: Dictionary = {
		"contract_id": str(config.get("contract_id", "")),
		"era": era,
		"era_id": era,
		"mission_id": str(config.get("mission_id", "")),
		"player_side": side,
		"seed": int(config.get("seed", SEED_BASE)),
		"runtime_kind": str(config.get("runtime_kind", "")),
		"runtime_scene": str(config.get("runtime_scene", "")),
		"flow_scene": str(config.get("flow_scene", "")),
		"flow_mode": true,
		"briefing": true,
		"contract_descriptor": descriptor.duplicate(true),
		"mission_def": mission.duplicate(true),
		"player_side_label": EraContext.side_label(era, side),
		"player_side_short": EraContext.side_short_label(era, side),
		"theme_id": str(descriptor.get("theme_id", "")),
		"era_badge": str(EraContext.theme_for(era).era_badge),
		"map_id": str(descriptor.get("map_id", "")),
		"site_id": str(descriptor.get("site_id", "")),
		"audio_bed": str(descriptor.get("audio_bed", "")),
		"loading_plan": LoadingRules.loading_plan_for_contract(contract, mission, false),
	}
	return options


static func is_victory_result(result: Dictionary) -> bool:
	if bool(result.get("victory", false)):
		return true
	var outcome := str(result.get("outcome", "")).strip_edges().to_lower()
	return VICTORY_OUTCOMES.has(outcome)


static func normalize_result(
	result: Dictionary, contract: ContractData = null, mission_def: Dictionary = {}
) -> Dictionary:
	var mission := _resolved_mission(contract, mission_def)
	var config := resolve_contract_config(contract, mission)
	var era := str(result.get("era", result.get("era_id", ""))).strip_edges()
	if era == "":
		era = str(config.get("era_id", EraContext.default_era_id()))
	var mission_id := str(result.get("mission_id", "")).strip_edges()
	if mission_id == "":
		mission_id = str(config.get("mission_id", ""))
	var raw_side := str(result.get("side", result.get("player_side", "")))
	if raw_side.strip_edges() == "":
		raw_side = str(config.get("player_side", ""))
	var side := EraContext.normalize_side(era, raw_side)
	var victory := is_victory_result(result)
	var reason := str(result.get("reason", result.get("cause_code", ""))).strip_edges()
	if reason == "":
		reason = "mission_complete" if victory else "mission_failed"
	var extras: Dictionary = {}
	for key in STAT_KEYS:
		if result.has(key):
			extras[key] = result[key]
	var duration_s := float(result.get("elapsed_s", result.get("duration_s", 0.0)))
	var objectives_completed := int(result.get("objectives_done", result.get("objectives_completed", 0)))
	var stats := {
		"duration_s": duration_s,
		"objectives_completed": objectives_completed,
		"kills": int(result.get("kills", 0)),
		"extras": extras,
	}
	var normalized := {
		"schema": MISSION_RESULT_SCHEMA,
		"victory": victory,
		"outcome": "victory" if victory else "failure",
		"reason": reason,
		"cause_code": reason,
		"era": era,
		"era_id": era,
		"mission_id": mission_id,
		"contract_id": str(result.get("contract_id", config.get("contract_id", ""))),
		"runtime_kind": str(result.get("runtime_kind", config.get("runtime_kind", ""))),
		"player_side": side,
		"side": side,
		"stats": stats,
		"mission_meta": {
			"setting": str(mission.get("setting", "")),
			"weather": str(mission.get("weather", "")),
		},
	}
	return normalized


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


static func _objective_output(state: Object) -> Array:
	var out: Array = []
	var objectives_v: Variant = state.get("objectives")
	if typeof(objectives_v) != TYPE_ARRAY:
		return out
	for obj_v in (objectives_v as Array):
		if obj_v == null:
			continue
		out.append({
			"id": str(obj_v.get("id")),
			"kind": str(obj_v.get("kind")),
			"label": str(obj_v.get("description")),
			"completed": bool(obj_v.call("is_completed")),
			"optional": bool(obj_v.get("optional")),
		})
	return out


static func _merc_ids(roster: Array, state_filter: String = "") -> Array:
	var out: Array = []
	for merc_v in roster:
		if merc_v == null:
			continue
		if state_filter != "" and str(merc_v.get("state")) != state_filter:
			continue
		var uuid := str(merc_v.get("merc_uuid"))
		if uuid != "" and not out.has(uuid):
			out.append(uuid)
	return out


static func _rewards_output(state: Object, contract: ContractData) -> Dictionary:
	var summary_v: Variant = state.get("last_reward_summary")
	var summary: Dictionary = summary_v if typeof(summary_v) == TYPE_DICTIONARY else {}
	var rewarded := bool(summary.get("rewarded", false))
	var multiplier := float(summary.get("reward_multiplier", contract.reward_multiplier if contract != null else 1.0))
	var xp_per_survivor := int(summary.get("merc_base_xp", 0))
	var total_xp := int(summary.get("total_merc_xp", 0)) + int(summary.get("total_player_xp", 0))
	if total_xp == 0 and int(summary.get("total_player_xp", 0)) > 0:
		total_xp = int(summary.get("total_player_xp", 0))
	return {
		"applied": true,
		"success": rewarded,
		"multiplier": multiplier,
		"xp_per_survivor": xp_per_survivor,
		"total_xp": total_xp,
	}


static func apply_result(state: Object, result: Dictionary, mission_def: Dictionary = {}) -> Dictionary:
	if state == null:
		return {}
	var contract_v: Variant = state.get("active_contract")
	var contract: ContractData = contract_v as ContractData if contract_v is ContractData else null
	var mission := _resolved_mission(contract, mission_def)
	var normalized := normalize_result(result, contract, mission)
	var roster_before: Array = (state.get("roster") as Array).duplicate()
	var dead_before: Array = _merc_ids(roster_before, "dead")
	var alive_before: Array = []
	for merc_v in roster_before:
		if merc_v != null and str(merc_v.get("state")) != "dead":
			var uuid := str(merc_v.get("merc_uuid"))
			if uuid != "" and not alive_before.has(uuid):
				alive_before.append(uuid)
	var completed: Array[String] = []
	var bonus := 0.0
	var permadeath := false
	var dead_uuid := ""
	var final_result := ""
	var success := bool(normalized["victory"])
	if success:
		var objectives_v: Variant = state.get("objectives")
		if typeof(objectives_v) == TYPE_ARRAY:
			for obj_v in (objectives_v as Array):
				if obj_v == null or bool(obj_v.get("optional")):
					continue
				var obj_id := str(obj_v.get("id"))
				if obj_id == "":
					continue
				if bool(state.call("complete_objective", obj_id)):
					completed.append(obj_id)
		bonus = bonus_xp_percent(result, mission)
		final_result = str(state.call("extract_all", bonus, str(normalized["reason"])))
	else:
		permadeath = true
		if state.has_method("get_active_merc"):
			var merc_v: Variant = state.call("get_active_merc")
			if merc_v != null:
				if merc_v is Object:
					var merc: Object = merc_v as Object
					merc.set("state", "dead")
					merc.set("health", 0)
					merc.set("bleed_timer", 0.0)
					dead_uuid = str(merc.get("merc_uuid"))
		bonus = 0.0
		final_result = str(state.call("fail_mission", str(normalized["reason"])))
	var saved := true
	if state.has_method("save"):
		saved = bool(state.call("save"))
	var cause := str(state.get("last_result_cause"))
	var dead_ids: Array = dead_before.duplicate()
	if dead_uuid != "" and not dead_ids.has(dead_uuid):
		dead_ids.append(dead_uuid)
	var extracted_ids: Array = []
	if success:
		for uuid in alive_before:
			if not dead_ids.has(uuid):
				extracted_ids.append(uuid)
	var final_stats: Dictionary = (normalized["stats"] as Dictionary).duplicate(true)
	var stats_extras: Dictionary = (final_stats.get("extras", {}) as Dictionary).duplicate(true)
	final_stats["objectives_completed"] = completed.size()
	final_stats["extras"] = stats_extras
	var plan: Dictionary = {
		"schema": MISSION_RESULT_SCHEMA,
		"victory": success,
		"runtime_outcome": str(normalized["outcome"]),
		"outcome": final_result,
		"result": final_result,
		"reason": str(normalized["reason"]),
		"cause_code": cause,
		"cause": cause,
		"era": str(normalized["era_id"]),
		"era_id": str(normalized["era_id"]),
		"mission_id": str(normalized["mission_id"]),
		"contract_id": str(normalized["contract_id"]),
		"runtime_kind": str(normalized["runtime_kind"]),
		"player_side": str(normalized["player_side"]),
		"objectives": _objective_output(state),
		"completed_objectives": completed,
		"casualties": {
			"dead": dead_ids,
			"extracted": extracted_ids,
			"missing": [],
		},
		"rewards": _rewards_output(state, contract),
		"stats": final_stats,
		"mission_meta": (normalized["mission_meta"] as Dictionary).duplicate(true),
		"bonus_xp_percent": bonus,
		"permadeath": permadeath,
		"dead_merc_uuid": dead_uuid,
		"saved": saved,
	}
	return plan
