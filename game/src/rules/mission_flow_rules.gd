class_name MissionFlowRules
extends RefCounted

## Era-agnostic mission flow rules: contract/mission/era runtime options,
## deterministic seed, normalized mission result mapping and person-first
## settlement applied to the v4 Company state. Era/profile data comes from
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
	var contract := ContractData.new(contract_id, era, false, mission_id, side)
	return ContractRules.enrich_contract(contract, {}) if contract != null else contract


static func seed_for(era: String, mission_id: String, player_side: String, contract_id: String) -> int:
	var text := "%s|%s|%s|%s" % [era, mission_id, player_side, contract_id]
	var value := SEED_BASE
	for index in range(text.length()):
		value = (value * SEED_MULTIPLIER + text.unicode_at(index)) % SEED_MODULUS
	return maxi(1, value)


static func runtime_options_for_contract(
	contract: ContractData, mission_def: Dictionary = {}, deploy_snapshot: Dictionary = {}
) -> Dictionary:
	var mission := _resolved_mission(contract, mission_def)
	var config := resolve_contract_config(contract, mission)
	var descriptor: Dictionary = config.get("contract_descriptor", {}) as Dictionary
	var era := str(config.get("era_id", ""))
	var side := str(config.get("player_side", ""))
	var detailed_mission := ContractRules._sector_mission_def(
		str(contract.mission_id) if contract != null else "", era
	)
	var terms := ContractRules.contract_terms(
		contract, mission, detailed_mission, RecruitmentRules.rules_catalog()
	) if contract != null else {}
	var snapshot: Dictionary = deploy_snapshot.duplicate(true) if not deploy_snapshot.is_empty() else {}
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
		"contract_terms": terms,
		"mission_def": mission.duplicate(true),
		"player_side_label": EraContext.side_label(era, side),
		"player_side_short": EraContext.side_short_label(era, side),
		"theme_id": str(descriptor.get("theme_id", "")),
		"era_badge": str(EraContext.theme_for(era).era_badge),
		"map_id": str(descriptor.get("map_id", "")),
		"site_id": str(descriptor.get("site_id", "")),
		"audio_bed": str(descriptor.get("audio_bed", "")),
		"loading_plan": LoadingRules.loading_plan_for_contract(contract, mission, false),
		"deploy_snapshot": snapshot,
		"deployed_merc": snapshot,
		"deployed_merc_uuid": str(snapshot.get("merc_uuid", "")),
		"pattern_id": str(snapshot.get("pattern_id", "")),
		"resolved_pattern_id": str(snapshot.get("resolved_pattern_id", "")),
		"pattern_label": str(snapshot.get("pattern_label", "")),
		"kit_tier": str(snapshot.get("kit_tier", "")),
		"tier_label": str(snapshot.get("tier_label", "")),
		"kit_items": (snapshot.get("kit_items", []) as Array).duplicate(),
		"kit_labels": (snapshot.get("kit_labels", []) as Array).duplicate(),
		"kit_mods": (snapshot.get("kit_mods", []) as Array).duplicate(),
		"traits": (snapshot.get("traits", []) as Array).duplicate(),
		"wounded": bool(snapshot.get("wounded", false)),
		"max_health": int(snapshot.get("max_health", 100)),
		"capabilities": (snapshot.get("effective_capabilities", {}) as Dictionary).duplicate(true),
		"soft_labels": (snapshot.get("soft_labels", []) as Array).duplicate(),
		"revive_capable": bool(snapshot.get("revive_capable", false)),
		"revive_channel_seconds": float(snapshot.get("revive_channel_seconds", 4.0)),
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
	var events: Array = []
	for event_key in ["events", "deeds_events", "outcome_events"]:
		if result.has(event_key) and typeof(result[event_key]) == TYPE_ARRAY:
			for item in (result[event_key] as Array):
				if not events.has(str(item)):
					events.append(str(item))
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
		"events": events,
		"optional_complete": bool(result.get("optional_complete", result.get("optional_done", false))),
		"downed": bool(result.get("downed", result.get("player_downed", false))),
		"no_lane_breach": bool(result.get("no_lane_breach", result.get("no_breach", false))),
		"all_waves_repelled": bool(result.get("all_waves_repelled", false)),
		"citations": result.get("citations", []) if typeof(result.get("citations", [])) == TYPE_ARRAY else [],
		"credits": result.get("credits", {}) if typeof(result.get("credits", {})) == TYPE_DICTIONARY else {},
		"section_work": result.get("section_work", {}) if typeof(result.get("section_work", {})) == TYPE_DICTIONARY else {},
	}
	return normalized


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


static func _summary_dict(state: Object) -> Dictionary:
	var summary_v: Variant = state.get("last_reward_summary")
	return summary_v as Dictionary if typeof(summary_v) == TYPE_DICTIONARY else {}


static func apply_result(state: Object, result: Dictionary, mission_def: Dictionary = {}) -> Dictionary:
	if state == null:
		return {}
	var contract_v: Variant = state.get("active_contract")
	var contract: ContractData = contract_v as ContractData if contract_v is ContractData else null
	var mission := _resolved_mission(contract, mission_def)
	var normalized := normalize_result(result, contract, mission)
	var deployed_uuid := str(state.get("deployed_merc_uuid"))
	if deployed_uuid == "":
		if state.has_method("get_active_merc"):
			var active_v: Variant = state.call("get_active_merc")
			if active_v != null:
				deployed_uuid = str(active_v.get("merc_uuid"))
	var completed: Array[String] = []
	var final_result := ""
	var success := bool(normalized["victory"])
	var settle_opts := {
		"optional_complete": bool(normalized["optional_complete"]),
		"downed": bool(normalized["downed"]),
		"events": normalized["events"],
		"citations": normalized["citations"],
		"credits": normalized["credits"],
		"no_lane_breach": bool(normalized["no_lane_breach"]),
		"all_waves_repelled": bool(normalized["all_waves_repelled"]),
	}
	if bool(state.get("mission_reward_claimed")):
		final_result = str(state.get("last_result"))
		success = final_result == "completed"
	elif success:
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
		final_result = str(state.call("extract_all", 0.0, str(normalized["reason"]), settle_opts))
	else:
		final_result = str(state.call("fail_mission", str(normalized["reason"]), settle_opts))
	var saved := true
	if state.has_method("save"):
		saved = bool(state.call("save"))
	var cause := str(state.get("last_result_cause"))
	var summary := _summary_dict(state)
	var killed := str(summary.get("status", "")) == "killed"
	var extracted := str(summary.get("status", "")) == "extracted"
	var dead_ids: Array = [deployed_uuid] if killed and deployed_uuid != "" else []
	var extracted_ids: Array = [deployed_uuid] if extracted and deployed_uuid != "" else []
	var final_stats: Dictionary = (normalized["stats"] as Dictionary).duplicate(true)
	var stats_extras: Dictionary = (final_stats.get("extras", {}) as Dictionary).duplicate(true)
	final_stats["objectives_completed"] = completed.size() if success else int(final_stats.get("objectives_completed", 0))
	final_stats["extras"] = stats_extras
	var payout_success := extracted and bool(summary.get("objectives_completed", false))
	var rewards := {
		"applied": true,
		"success": payout_success,
		"fee": int(summary.get("fee", 0)),
		"optional_bonus": int(summary.get("optional_bonus", 0)),
		"payout": int(summary.get("payout", 0)),
		"gratuity": int(summary.get("gratuity", 0)),
		"ledger_delta": int(summary.get("ledger_delta", 0)),
		"ledger_before": int(summary.get("ledger_before", 0)),
		"ledger_after": int(summary.get("ledger_after", 0)),
		"hard": contract.is_hard if contract != null else false,
		"risk": "hard" if (contract != null and contract.is_hard) else "standard",
	}
	var checklist: Dictionary = summary.get("legend_checklist", {}) if typeof(summary.get("legend_checklist", {})) == TYPE_DICTIONARY else {}
	var deed_ids: Array = (summary.get("deeds_earned", []) as Array).duplicate() if typeof(summary.get("deeds_earned", [])) == TYPE_ARRAY else []
	var deed_labels: Array = (summary.get("deed_labels", []) as Array).duplicate() if typeof(summary.get("deed_labels", [])) == TYPE_ARRAY else []
	var scars_added: Array = (summary.get("scars_added", []) as Array).duplicate() if typeof(summary.get("scars_added", [])) == TYPE_ARRAY else []
	var mods_lost: Array = (summary.get("mods_lost", []) as Array).duplicate() if typeof(summary.get("mods_lost", [])) == TYPE_ARRAY else []
	var field_offer: Array = (summary.get("field_mod_offer", []) as Array).duplicate() if typeof(summary.get("field_mod_offer", [])) == TYPE_ARRAY else []
	var merc_outcome := str(summary.get("status", "not_extracted"))
	var deployed_merc := {
		"uuid": str(summary.get("merc_uuid", deployed_uuid)),
		"name": str(summary.get("merc_name", "")),
		"outcome": merc_outcome,
		"status": merc_outcome,
		"wounded": bool(summary.get("wounded_after", false)),
		"wounded_after": bool(summary.get("wounded_after", false)),
		"scars_added": scars_added,
		"kit_lost": bool(summary.get("kit_lost", killed)),
		"kit_returned": (not bool(summary.get("kit_lost", killed))) and extracted,
		"mods_lost": mods_lost,
		"deeds_earned": deed_ids,
		"deed_labels": deed_labels,
		"ledger_delta": int(summary.get("ledger_delta", 0)),
		"fee": int(summary.get("fee", 0)),
		"optional_bonus": int(summary.get("optional_bonus", 0)),
		"payout": int(summary.get("payout", 0)),
		"gratuity": int(summary.get("gratuity", 0)),
		"field_mod_offer": field_offer,
		"field_mod_applied": str(summary.get("field_mod_applied", "")),
		"legend_tier_after": str(summary.get("legend_tier_after", "NONE")),
		"became_legend_elect": bool(summary.get("became_legend_elect", false)),
		"legend_elect_at_death": bool(summary.get("legend_elect_at_death", false)),
		"legend_checklist": checklist.duplicate(true),
		"legend_eligible": bool(checklist.get("eligible", false)),
		"contract_label": str(summary.get("contract_label", contract.label if contract != null else "")),
		"optional_label": str(summary.get("optional_label", contract.optional_label if contract != null else "")),
	}
	var section_work := (normalized.get("section_work", {}) as Dictionary).duplicate(true)
	if not (normalized.get("credits", {}) as Dictionary).is_empty():
		section_work["credits"] = (normalized.get("credits", {}) as Dictionary).duplicate(true)
	if not (normalized.get("citations", []) as Array).is_empty():
		section_work["citations"] = (normalized.get("citations", []) as Array).duplicate()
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
		"side": str(normalized["player_side"]),
		"objectives": _objective_output(state),
		"completed_objectives": completed,
		"casualties": {
			"dead": dead_ids,
			"extracted": extracted_ids,
			"missing": [],
		},
		"rewards": rewards,
		"stats": final_stats,
		"mission_meta": (normalized["mission_meta"] as Dictionary).duplicate(true),
		"permadeath": killed,
		"dead_merc_uuid": deployed_uuid if killed else "",
		"deployed_merc_uuid": deployed_uuid,
		"deployed_merc": deployed_merc,
		"deploy_outcome": merc_outcome,
		"wounded": bool(summary.get("wounded_after", false)),
		"scars_added": scars_added,
		"kit_lost": bool(summary.get("kit_lost", killed)),
		"kit_returned": (not bool(summary.get("kit_lost", killed))) and extracted,
		"deeds": deed_ids,
		"deeds_earned": deed_ids,
		"deed_labels": deed_labels,
		"ledger_delta": int(summary.get("ledger_delta", 0)),
		"ledger_before": int(summary.get("ledger_before", 0)),
		"ledger_after": int(summary.get("ledger_after", 0)),
		"fee": int(summary.get("fee", 0)),
		"optional_bonus": int(summary.get("optional_bonus", 0)),
		"payout": int(summary.get("payout", 0)),
		"gratuity": int(summary.get("gratuity", 0)),
		"legend_tier_after": str(summary.get("legend_tier_after", "NONE")),
		"became_legend_elect": bool(summary.get("became_legend_elect", false)),
		"legend_elect_at_death": bool(summary.get("legend_elect_at_death", false)),
		"legend_checklist": checklist.duplicate(true),
		"legend_eligible": bool(checklist.get("eligible", false)),
		"field_mod_offer": field_offer,
		"field_mod_applied": str(summary.get("field_mod_applied", "")),
		"section_work": section_work,
		"citations": (normalized.get("citations", []) as Array).duplicate(),
		"credits": (normalized.get("credits", {}) as Dictionary).duplicate(true),
		"saved": saved,
	}
	if state != null:
		state.set("last_mission_plan", plan.duplicate(true))
	return plan
