extends Node

## Minimal runtime game state for the playable loop.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")

var save_service = null
var profile: Dictionary = {}
var player_level: int = 1
var player_xp: int = 0
var roster: Array[MercenaryData] = []
var active_contract: ContractData = null
var objectives: Array[ObjectiveData] = []
var mission_started: bool = false
var last_result: String = ""
var last_result_cause: String = ""
var last_reward_summary: Dictionary = {}
var mission_reward_claimed: bool = false
var selected_merc_uuid: String = ""
var last_save_ok: bool = true
var last_save_message: String = ""
var recruit_candidates: Array[MercenaryData] = []
const RECRUIT_CANDIDATE_COUNT: int = 3
var shell_tab_request: String = ""


func _ready() -> void:
	# Skip bootstrap in headless script-run contexts (test runner).
	if DisplayServer.get_name() == "headless" and get_tree().current_scene == null:
		return
	_ensure_save_service()
	load_profile_state()
	ensure_starter_roster()
	_apply_runtime_settings()
	save()


func _ensure_save_service() -> void:
	if save_service == null:
		save_service = SaveServiceScript.new()


func _audio_manager() -> Node:
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


func runtime_settings() -> Dictionary:
	return AudioRules.normalize_settings(profile.get("settings", {}))


func update_settings(raw_settings: Dictionary, persist: bool = true) -> bool:
	var normalized := AudioRules.normalize_settings(raw_settings)
	profile["settings"] = normalized
	_apply_runtime_settings()
	if persist:
		return save()
	return true


func _apply_runtime_settings() -> void:
	var settings := AudioRules.normalize_settings(profile.get("settings", {}))
	profile["settings"] = settings
	if DisplayServer.get_name() != "headless":
		var fullscreen := bool(settings.get("fullscreen", true))
		if fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var vsync_enabled := bool(settings.get("vsync", true))
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		)
	var audio_manager := _audio_manager()
	if audio_manager != null and audio_manager.has_method("apply_settings"):
		audio_manager.call("apply_settings", settings)
	AudioRules.apply_keybinds(settings.get("keybinds", null), true)


func default_profile_fallback() -> Dictionary:
	return {
		"version": SaveServiceScript.SCHEMA_VERSION,
		"profile": {
			"id": "fallback",
			"version": SaveServiceScript.SCHEMA_VERSION,
			"era_pref": EraContext.default_era_id(),
			"roster": [],
			"player_xp": 0,
			"player_level": 1,
		},
		"deployment_journal": {"entries": []},
		"settings": {},
		"last_reward_summary": {},
		"mission_reward_claimed": false,
		"last_result_cause": "",
		"onboarding": {},
	}


func load_profile_state() -> void:
	_ensure_save_service()
	if save_service == null:
		profile = default_profile_fallback()
		_hydrate_from_profile()
		return
	profile = save_service.load_profile()
	_hydrate_from_profile()


func save() -> bool:
	_ensure_save_service()
	_sync_profile()
	if save_service == null:
		last_save_ok = false
		last_save_message = "Save service unavailable."
		return false
	var ok: bool = save_service.save_profile(profile)
	last_save_ok = ok
	if ok:
		last_save_message = "Saved to local profile on this PC."
	else:
		last_save_message = "Save failed - check disk space or folder permissions."
	return ok


func ensure_starter_roster() -> void:
	if roster.is_empty() and str(profile.get("last_result", "")) == "" and not bool(profile.get("starter_created", false)):
		roster.append(RosterRules.recruit_merc(1, 1, "vanguard"))
		profile["starter_created"] = true
		_ensure_selection_valid()


func get_active_merc() -> MercenaryData:
	if roster.is_empty():
		return null
	for merc in roster:
		if merc.merc_uuid == selected_merc_uuid and merc.state != "dead":
			return merc
	for merc in roster:
		if merc.state != "dead":
			return merc
	return roster[0]


func select_merc(merc_uuid: String, persist: bool = true) -> bool:
	for merc in roster:
		if merc.merc_uuid == merc_uuid:
			selected_merc_uuid = merc_uuid
			if persist:
				save()
			return true
	return false


func _ensure_selection_valid() -> void:
	var active := get_active_merc()
	selected_merc_uuid = active.merc_uuid if active != null else ""


func _used_merc_names() -> Array:
	return RosterRules.collect_used_names(roster)


func _used_merc_callsigns() -> Array:
	return RosterRules.collect_used_callsigns(roster)


func ensure_roster() -> void:
	# Backward-compatible name: no-op except for legacy callers.
	# Starter creation happens only on truly fresh profiles.
	if roster.is_empty() and bool(profile.get("starter_created", false)) == false and str(profile.get("last_result", "")) == "":
		ensure_starter_roster()


func new_contracts(era: String = "", seed_override: int = -1) -> Array[ContractData]:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = EraContext.default_era_id()
	var rng := RandomNumberGenerator.new()
	if seed_override >= 0:
		rng.seed = int(seed_override)
	else:
		rng.randomize()
	var content := ContentService.new()
	var mission_ids := content.get_mission_ids_for_era(resolved_era)
	var sides: Array = EraContext.player_sides(resolved_era)
	return ContractRules.generate_offering(player_level, rng, resolved_era, -1, mission_ids, sides)


func start_mission(contract: ContractData) -> void:
	active_contract = contract
	if active_contract != null:
		active_contract.reveal()
	objectives = _objectives_for_contract(active_contract)
	mission_started = true
	mission_reward_claimed = false
	last_result_cause = ""
	_clear_last_reward_summary()
	for merc in roster:
		if merc.state == "dead":
			continue
		merc.state = "active"
		merc.health = merc.max_health
		merc.bleed_timer = 0.0
	for obj in objectives:
		obj.completed_mercs.clear()
	_record_journal("deploy", {
		"contract_id": active_contract.id if active_contract != null else "",
		"mission_id": active_contract.mission_id if active_contract != null else "",
		"era": active_contract.era if active_contract != null else "",
		"player_side": active_contract.player_side if active_contract != null else "",
		"reward_multiplier": active_contract.reward_multiplier if active_contract != null else 1.0,
	})
	save()


func _objectives_for_contract(contract: ContractData) -> Array[ObjectiveData]:
	var contract_id := contract.id if contract != null else "contract"
	var era := contract.era if contract != null else EraContext.default_era_id()
	var mission_id := contract.mission_id if contract != null else ""
	var player_side := contract.player_side if contract != null else ""
	var content := ContentService.new()
	var mission_def := content.get_mission_for_contract(mission_id, contract_id, era, player_side)
	var template: Array = mission_def.get("objective_template", [])
	if template.is_empty():
		return MissionRules.default_objectives(contract_id)
	var descriptions: Array = mission_def.get("objective_descriptions", [])
	var raw_objectives: Array = mission_def.get("objectives", []) if typeof(mission_def.get("objectives", [])) == TYPE_ARRAY else []
	var optional_indices_raw: Array = mission_def.get("optional_objective_indices", []) if typeof(mission_def.get("optional_objective_indices", [])) == TYPE_ARRAY else []
	var optional_indices: Array = []
	for raw_index in optional_indices_raw:
		if typeof(raw_index) == TYPE_INT or typeof(raw_index) == TYPE_FLOAT:
			optional_indices.append(int(raw_index))
	var result: Array[ObjectiveData] = []
	for i in range(template.size()):
		var kind := str(template[i])
		var raw_obj: Dictionary = {}
		if i < raw_objectives.size() and typeof(raw_objectives[i]) == TYPE_DICTIONARY:
			raw_obj = raw_objectives[i]
		var description := str(raw_obj.get("description", ""))
		if description == "" and i < descriptions.size():
			description = str(descriptions[i])
		if description == "":
			description = "Objective %d" % (i + 1)
		var optional := bool(raw_obj.get("optional", false)) or optional_indices.has(i)
		result.append(ObjectiveData.new("%s_obj_%d" % [contract_id, i + 1], kind, description, optional))
	return result


func complete_objective(objective_id: String) -> bool:
	var ok := false
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.complete_objective(objectives, objective_id, merc.merc_uuid, mission_started):
			ok = true
	if ok:
		save()
	return ok


func can_extract() -> bool:
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.attempt_extraction(objectives, merc.merc_uuid, mission_started):
			return true
	return false


func extract_all(bonus_xp_percent: float = 0.0, cause: String = "") -> String:
	if not ProgressionRules.should_apply_mission_rewards(mission_started, mission_reward_claimed):
		return last_result
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.attempt_extraction(objectives, merc.merc_uuid, mission_started):
			CombatRules.extract_merc(merc)
		else:
			merc.state = "active"
	last_result = MissionRules.determine_end_state(roster)
	last_result_cause = cause
	if last_result_cause == "":
		last_result_cause = "extracted_all" if last_result == "completed" else ("partial_extraction" if last_result == "partial" else last_result)
	var bonus_percent := clampf(bonus_xp_percent, 0.0, 1.0)
	var rewards := _apply_mission_reward_outcome(last_result, bonus_percent)
	_apply_permadeath()
	mission_started = false
	mission_reward_claimed = true
	_record_journal("extract", _contract_journal_fields({
		"result": last_result,
		"cause": last_result_cause,
		"roster_size": roster.size(),
		"rewards": rewards.duplicate(true),
		"bonus_xp_percent": bonus_percent,
	}))
	save()
	return last_result


func abort_mission(cause: String = "aborted_pause") -> String:
	for merc in roster:
		if merc.state != "dead":
			merc.state = "active"
	last_result = MissionRules.handle_unresolved_contract()
	last_result_cause = cause if cause != "" else "aborted"
	var rewards := _apply_mission_reward_outcome(last_result)
	_apply_permadeath()
	mission_started = false
	mission_reward_claimed = true
	_record_journal("abort", _contract_journal_fields({
		"result": last_result,
		"cause": last_result_cause,
		"roster_size": roster.size(),
		"rewards": rewards.duplicate(true),
	}))
	save()
	return last_result


func fail_mission(cause: String = "") -> String:
	var all_dead := true
	for merc in roster:
		if merc.state != "dead":
			all_dead = false
			break
	last_result = "all_dead" if all_dead else "failed"
	var resolved_cause := cause.strip_edges()
	if resolved_cause == "":
		resolved_cause = "all_dead" if all_dead else "active_merc_killed"
	last_result_cause = resolved_cause
	var rewards := _apply_mission_reward_outcome(last_result)
	_apply_permadeath()
	mission_started = false
	mission_reward_claimed = true
	_record_journal("failed", _contract_journal_fields({
		"result": last_result,
		"cause": last_result_cause,
		"roster_size": roster.size(),
		"rewards": rewards.duplicate(true),
	}))
	save()
	return last_result


func _contract_journal_fields(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	if active_contract != null:
		out["contract_id"] = str(active_contract.id)
		out["mission_id"] = str(active_contract.mission_id)
		out["era"] = str(active_contract.era)
		out["player_side"] = str(active_contract.player_side)
	return out


func _apply_mission_reward_outcome(outcome: String, bonus_xp_percent: float = 0.0) -> Dictionary:
	var multiplier := 1.0
	var is_hard := false
	if active_contract != null:
		multiplier = float(active_contract.reward_multiplier)
		is_hard = bool(active_contract.is_hard)
	var breakdown: Dictionary = ProgressionRules.apply_mission_rewards(
		roster, outcome, multiplier, is_hard, player_xp, bonus_xp_percent
	)
	player_xp = int(breakdown.get("player_xp_after", player_xp))
	player_level = int(breakdown.get("player_level_after", player_level))
	var lost_names: Array[String] = []
	var entries: Variant = breakdown.get("mercenaries", [])
	if typeof(entries) == TYPE_ARRAY:
		for merc in roster:
			if merc.state == "dead":
				lost_names.append(merc.display_name())
		breakdown["lost_mercenaries"] = lost_names
	last_reward_summary = breakdown.duplicate(true)
	profile["last_reward_summary"] = last_reward_summary.duplicate(true)
	return breakdown


func _clear_last_reward_summary() -> void:
	last_reward_summary = {}
	profile["last_reward_summary"] = {}


func recruit_merc(preferred_class: String = "", seed_override: int = -1) -> MercenaryData:
	if roster.size() >= 3:
		return null
	var rng := RandomNumberGenerator.new()
	if seed_override >= 0:
		rng.seed = int(seed_override)
	else:
		rng.randomize()
	var classes := ["vanguard", "marksman", "support", "specialist"]
	var class_type: String = preferred_class if classes.has(preferred_class) else str(classes[rng.randi_range(0, classes.size() - 1)])
	var merc_seed := int(rng.randi() & 0x7FFFFFFF)
	var merc := RosterRules.recruit_merc(merc_seed, 1, class_type, _used_merc_names(), _used_merc_callsigns())
	roster.append(merc)
	recruit_candidates.clear()
	if selected_merc_uuid == "":
		selected_merc_uuid = merc.merc_uuid
	_ensure_selection_valid()
	_clear_last_reward_summary()
	save()
	return merc


func roll_recruit_candidates(seed_override: int = -1, count: int = RECRUIT_CANDIDATE_COUNT) -> Array[MercenaryData]:
	var total := clampi(count, 1, 6)
	if seed_override >= 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(seed_override)
		return _build_recruit_candidates(rng, total)
	var rng_random := RandomNumberGenerator.new()
	rng_random.randomize()
	return _build_recruit_candidates(rng_random, total)


func _build_recruit_candidates(rng: RandomNumberGenerator, count: int) -> Array[MercenaryData]:
	var classes := ["vanguard", "marksman", "support", "specialist"]
	var used_names := _used_merc_names()
	var used_callsigns := _used_merc_callsigns()
	recruit_candidates.clear()
	for _i in range(count):
		var class_type := str(classes[rng.randi_range(0, classes.size() - 1)])
		var merc_seed := int(rng.randi() & 0x7FFFFFFF)
		var candidate := RosterRules.recruit_merc(merc_seed, 1, class_type, used_names, used_callsigns)
		if candidate == null:
			continue
		used_names.append(candidate.name)
		used_callsigns.append(candidate.callsign)
		recruit_candidates.append(candidate)
	return recruit_candidates.duplicate()


func ensure_recruit_candidates(seed_override: int = -1) -> Array[MercenaryData]:
	if recruit_candidates.size() < RECRUIT_CANDIDATE_COUNT:
		return roll_recruit_candidates(seed_override, RECRUIT_CANDIDATE_COUNT)
	return recruit_candidates.duplicate()


func refresh_recruit_candidates(seed_override: int = -1) -> Array[MercenaryData]:
	return roll_recruit_candidates(seed_override, RECRUIT_CANDIDATE_COUNT)


func recruit_candidate(index: int) -> MercenaryData:
	if roster.size() >= 3:
		return null
	if index < 0 or index >= recruit_candidates.size():
		return null
	var merc: MercenaryData = recruit_candidates[index]
	roster.append(merc)
	recruit_candidates.clear()
	selected_merc_uuid = merc.merc_uuid
	_ensure_selection_valid()
	_clear_last_reward_summary()
	save()
	return merc


func customize_merc_appearance(merc_uuid: String, field: String, value: String, persist: bool = true) -> bool:
	if not field in ["uniform_palette", "helmet_variant", "gear_variant"]:
		return false
	if not IdentityRules.is_valid_field(field, value):
		return false
	for merc in roster:
		if merc.merc_uuid != merc_uuid:
			continue
		merc.set(field, value)
		IdentityRules.ensure_identity(merc)
		if persist:
			save()
		return true
	return false


func request_shell_tab(tab: String) -> void:
	shell_tab_request = tab


func consume_shell_tab_request(default_tab: String = "deploy") -> String:
	var requested := shell_tab_request.strip_edges().to_lower()
	shell_tab_request = ""
	if requested in ["deploy", "mercenaries", "recruit", "contracts", "armory", "multiplayer"]:
		return requested
	return default_tab


func _hydrate_from_profile() -> void:
	_ensure_save_service()
	if typeof(profile.get("profile")) != TYPE_DICTIONARY:
		profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	roster.clear()
	recruit_candidates.clear()
	var p: Dictionary = profile["profile"]
	if str(p.get("era_pref", "")) == "":
		p["era_pref"] = EraContext.default_era_id()
	var roster_data: Variant = p.get("roster", [])
	if typeof(roster_data) == TYPE_ARRAY:
		for item in roster_data:
			if typeof(item) == TYPE_DICTIONARY:
				var merc := MercenaryData.from_dict(item)
				if merc != null and not merc.merc_uuid.is_empty():
					roster.append(merc)
	last_result = str(profile.get("last_result", ""))
	last_result_cause = str(profile.get("last_result_cause", ""))
	selected_merc_uuid = str(p.get("active_merc_uuid", ""))
	if profile.has("starter_created"):
		profile["starter_created"] = bool(profile.get("starter_created", false))
	if not roster.is_empty():
		profile["starter_created"] = true
	_ensure_selection_valid()
	var normalized: Dictionary = ProgressionRules.normalize_player_progress(
		p.get("player_xp", null), p.get("player_level", null)
	)
	player_xp = int(normalized.get("player_xp", 0))
	player_level = int(normalized.get("player_level", 1))
	p["player_xp"] = player_xp
	p["player_level"] = player_level
	last_reward_summary = {}
	var summary_raw: Variant = profile.get("last_reward_summary", {})
	if typeof(summary_raw) == TYPE_DICTIONARY:
		last_reward_summary = (summary_raw as Dictionary).duplicate(true)
	mission_reward_claimed = bool(profile.get("mission_reward_claimed", false))


func _sync_profile() -> void:
	_ensure_save_service()
	if typeof(profile.get("profile")) != TYPE_DICTIONARY:
		profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	var p: Dictionary = profile["profile"]
	p["version"] = SaveServiceScript.SCHEMA_VERSION
	if str(p.get("era_pref", "")).strip_edges() == "":
		p["era_pref"] = EraContext.default_era_id()
	p["roster"] = []
	for merc in roster:
		p["roster"].append(merc.to_dict())
	p["player_xp"] = player_xp
	p["player_level"] = player_level
	p["active_merc_uuid"] = selected_merc_uuid
	profile["profile"] = p
	profile["version"] = SaveServiceScript.SCHEMA_VERSION
	profile["last_result"] = last_result
	profile["last_result_cause"] = last_result_cause
	profile["last_reward_summary"] = last_reward_summary.duplicate(true)
	profile["mission_reward_claimed"] = mission_reward_claimed
	if bool(profile.get("starter_created", false)):
		profile["starter_created"] = true
	if profile.has("onboarding"):
		profile["onboarding"] = OnboardingRules.normalized_state(profile.get("onboarding", {}))


func _apply_permadeath() -> void:
	var survivors: Array[MercenaryData] = []
	for merc in roster:
		if merc.state == "dead":
			continue
		if merc.state == "extracted":
			merc.state = "active"
		survivors.append(merc)
	roster = survivors
	_ensure_selection_valid()


func _record_journal(event_type: String, data: Dictionary) -> void:
	_ensure_save_service()
	if save_service == null:
		return
	var entries: Array = save_service.load_journal_entries()
	var entry := {
		"event": event_type,
		"timestamp_unix": int(Time.get_unix_time_from_system()),
		"data": data,
	}
	entries.append(entry)
	save_service.save_journal_entries(entries)


func onboarding_state() -> Dictionary:
	return OnboardingRules.normalized_state(profile.get("onboarding", {}))


func should_show_onboarding() -> bool:
	return OnboardingRules.should_auto_show(profile.get("onboarding", {}))


func complete_onboarding(dont_show_again: bool, skipped: bool, last_step: int) -> Dictionary:
	var next := OnboardingRules.record_close(
		profile.get("onboarding", {}),
		dont_show_again,
		skipped,
		last_step,
		StoryCopy.ONBOARDING_STEPS.size()
	)
	profile["onboarding"] = next
	save()
	return next


func record_onboarding_replay() -> Dictionary:
	var next := OnboardingRules.record_replay(profile.get("onboarding", {}))
	profile["onboarding"] = next
	save()
	return next


func reset_onboarding() -> Dictionary:
	var next := OnboardingRules.reset_onboarding(profile.get("onboarding", {}))
	profile["onboarding"] = next
	save()
	return next


func new_profile(preserve_settings: bool = true) -> bool:
	_ensure_save_service()
	var keep_settings := _captured_settings(profile) if preserve_settings else {}
	profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	if preserve_settings and not keep_settings.is_empty():
		profile["settings"] = keep_settings
	_hydrate_from_profile()
	_reset_runtime_profile_state()
	ensure_starter_roster()
	if save_service != null:
		save_service.save_journal_entries([])
	return save()


func delete_profile(preserve_settings: bool = true) -> bool:
	_ensure_save_service()
	var keep_settings := _captured_settings(profile) if preserve_settings else {}
	if save_service != null:
		save_service.delete_all()
	profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	if preserve_settings and not keep_settings.is_empty():
		profile["settings"] = keep_settings
	_hydrate_from_profile()
	_reset_runtime_profile_state()
	ensure_starter_roster()
	return save()


func restore_latest_backup() -> Dictionary:
	_ensure_save_service()
	if save_service == null:
		return {"ok": false, "message": "Save service unavailable.", "backup_path": ""}
	var found: Dictionary = save_service.find_valid_backup()
	if found.is_empty():
		return {"ok": false, "message": "No valid local backup found.", "backup_path": ""}
	var recovered: Variant = found.get("profile", {})
	if typeof(recovered) != TYPE_DICTIONARY:
		return {"ok": false, "message": "No valid local backup found.", "backup_path": ""}
	var backup_path := str(found.get("path", ""))
	profile = recovered
	_hydrate_from_profile()
	ensure_starter_roster()
	var ok := save()
	if ok:
		return {"ok": true, "message": "Profile restored from latest valid local backup.", "backup_path": backup_path}
	return {"ok": false, "message": "Backup found but saving the restored profile failed.", "backup_path": backup_path}


func _captured_settings(source_profile: Dictionary) -> Dictionary:
	var settings: Variant = source_profile.get("settings", {})
	if typeof(settings) == TYPE_DICTIONARY:
		return (settings as Dictionary).duplicate(true)
	return {}


func _reset_runtime_profile_state() -> void:
	roster.clear()
	recruit_candidates.clear()
	shell_tab_request = ""
	selected_merc_uuid = ""
	player_xp = 0
	player_level = 1
	last_result = ""
	last_result_cause = ""
	last_reward_summary = {}
	mission_reward_claimed = false
	active_contract = null
	objectives.clear()
	mission_started = false


func journal_summary(limit: int = 12) -> String:
	_ensure_save_service()
	if save_service == null:
		return "Journal unavailable."
	var entries: Array = save_service.load_journal_entries()
	if entries.is_empty():
		return "No deployments recorded yet."
	var max_lines := maxi(1, limit)
	var start := maxi(0, entries.size() - max_lines)
	var lines: Array[String] = []
	for i in range(start, entries.size()):
		var raw: Variant = entries[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var event_name := str(entry.get("event", "event")).to_upper()
		var timestamp := int(entry.get("timestamp_unix", 0))
		var stamp := Time.get_datetime_string_from_unix_time(timestamp, true).replace("T", " ")
		var detail_parts: Array[String] = []
		var data: Variant = entry.get("data", {})
		if typeof(data) == TYPE_DICTIONARY:
			var data_dict: Dictionary = data
			for key in ["result", "contract_id", "mission_id", "player_side", "roster_size"]:
				if data_dict.has(key):
					detail_parts.append("%s=%s" % [key, str(data_dict[key])])
		var line := "%s  %s" % [stamp, event_name]
		if not detail_parts.is_empty():
			line += "  " + "  ".join(detail_parts)
		lines.append(line)
	if lines.is_empty():
		return "No deployments recorded yet."
	return "\n".join(lines)


func build_diagnostics_report() -> Dictionary:
	_ensure_save_service()
	var status: Dictionary = {}
	if save_service != null:
		status = save_service.save_status()
	var roster_lines: Array = []
	for merc in roster:
		roster_lines.append({
			"name": merc.display_name(),
			"class_type": merc.class_type,
			"rarity": merc.rarity,
			"level": merc.level,
			"xp": merc.xp,
			"state": merc.state,
			"origin": merc.origin,
			"origin_era": merc.origin_era,
		})
	var journal_entries: Array = []
	if save_service != null:
		journal_entries = save_service.load_journal_entries()
	var recent_journal: Array = []
	if journal_entries.size() > 5:
		recent_journal = journal_entries.slice(journal_entries.size() - 5)
	else:
		recent_journal = journal_entries.duplicate(true)
	var profile_id := ""
	var profile_dict: Variant = profile.get("profile", {})
	if typeof(profile_dict) == TYPE_DICTIONARY:
		profile_id = str((profile_dict as Dictionary).get("id", ""))
	return {
		"schema": "janus-diagnostics-v1",
		"generated_at_unix": int(Time.get_unix_time_from_system()),
		"local_only": true,
		"telemetry": false,
		"cloud": false,
		"game": {
			"name": "Janus",
			"version": _read_version_file(),
			"engine": str(Engine.get_version_info().get("string", "")),
			"platform": OS.get_name(),
		},
		"profile": {
			"id": profile_id,
			"player_level": player_level,
			"player_xp": player_xp,
			"roster_count": roster.size(),
			"roster": roster_lines,
			"last_result": last_result,
			"last_result_cause": last_result_cause,
			"mission_started": mission_started,
			"onboarding": onboarding_state(),
		},
		"storage": status,
		"journal_entry_count": journal_entries.size(),
		"recent_journal": recent_journal,
		"save_state": {
			"last_save_ok": last_save_ok,
			"last_save_message": last_save_message,
		},
	}


func export_diagnostics() -> Dictionary:
	var report := build_diagnostics_report()
	var base_dir := "user://"
	if save_service != null:
		base_dir = save_service.save_path.get_base_dir()
		if base_dir.is_empty():
			base_dir = "user://"
	if not base_dir.ends_with("/"):
		base_dir += "/"
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "").replace("-", "").replace("T", "-")
	var path := "%sdiagnostics-%s.json" % [base_dir, stamp]
	var suffix := 1
	while FileAccess.file_exists(path):
		path = "%sdiagnostics-%s-%d.json" % [base_dir, stamp, suffix]
		suffix += 1
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {
			"ok": false,
			"path": "",
			"absolute_path": "",
			"message": "Could not write diagnostics file.",
			"report": report,
		}
	file.store_string(JSON.stringify(report, "  ", true))
	file.close()
	return {
		"ok": true,
		"path": path,
		"absolute_path": ProjectSettings.globalize_path(path),
		"message": "Diagnostics exported locally. Nothing was uploaded.",
		"report": report,
	}


func _read_version_file() -> String:
	var version_path := ProjectSettings.globalize_path("res://VERSION")
	if not FileAccess.file_exists(version_path):
		return "dev"
	var file := FileAccess.open(version_path, FileAccess.READ)
	if file == null:
		return "dev"
	var version := file.get_as_text().strip_edges()
	file.close()
	return version if version != "" else "dev"
