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
var last_reward_summary: Dictionary = {}
var mission_reward_claimed: bool = false
var selected_merc_uuid: String = ""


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
		"version": 2,
		"profile": {
			"id": "fallback",
			"version": 2,
			"era_pref": "wwii",
			"roster": [],
			"player_xp": 0,
			"player_level": 1,
		},
		"deployment_journal": {"entries": []},
		"settings": {},
		"last_reward_summary": {},
		"mission_reward_claimed": false,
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
		return false
	return save_service.save_profile(profile)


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


func new_contracts(era: String = "wwii", seed_override: int = -1) -> Array[ContractData]:
	var rng := RandomNumberGenerator.new()
	if seed_override >= 0:
		rng.seed = int(seed_override)
	else:
		rng.randomize()
	var content := ContentService.new()
	var mission_ids := content.get_mission_ids_for_era(era)
	return ContractRules.generate_offering(player_level, rng, era, -1, mission_ids)


func start_mission(contract: ContractData) -> void:
	active_contract = contract
	if active_contract != null:
		active_contract.reveal()
	objectives = _objectives_for_contract(active_contract)
	mission_started = true
	mission_reward_claimed = false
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
		"reward_multiplier": active_contract.reward_multiplier if active_contract != null else 1.0,
	})
	save()


func _objectives_for_contract(contract: ContractData) -> Array[ObjectiveData]:
	var contract_id := contract.id if contract != null else "contract"
	var era := contract.era if contract != null else "wwii"
	var mission_id := contract.mission_id if contract != null else ""
	var content := ContentService.new()
	var mission_def := content.get_mission_for_contract(mission_id, contract_id, era)
	var template: Array = mission_def.get("objective_template", [])
	if template.is_empty():
		return MissionRules.default_objectives(contract_id)
	var descriptions: Array = mission_def.get("objective_descriptions", [])
	var result: Array[ObjectiveData] = []
	for i in range(template.size()):
		var kind := str(template[i])
		var description := str(descriptions[i]) if i < descriptions.size() else ""
		if description == "":
			description = "Objective %d" % (i + 1)
		result.append(ObjectiveData.new("%s_obj_%d" % [contract_id, i + 1], kind, description))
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


func extract_all(bonus_xp_percent: float = 0.0) -> String:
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
	var bonus_percent := clampf(bonus_xp_percent, 0.0, 1.0)
	var rewards := _apply_mission_reward_outcome(last_result, bonus_percent)
	_apply_permadeath()
	mission_started = false
	mission_reward_claimed = true
	_record_journal("extract", {
		"result": last_result,
		"roster_size": roster.size(),
		"rewards": rewards.duplicate(true),
		"bonus_xp_percent": bonus_percent,
	})
	save()
	return last_result


func abort_mission() -> String:
	for merc in roster:
		if merc.state != "dead":
			merc.state = "active"
	last_result = MissionRules.handle_unresolved_contract()
	var rewards := _apply_mission_reward_outcome(last_result)
	_apply_permadeath()
	mission_started = false
	mission_reward_claimed = true
	_record_journal("abort", {
		"result": last_result,
		"roster_size": roster.size(),
		"rewards": rewards.duplicate(true),
	})
	save()
	return last_result


func fail_mission() -> String:
	var all_dead := true
	for merc in roster:
		if merc.state != "dead":
			all_dead = false
			break
	last_result = "all_dead" if all_dead else "failed"
	var rewards := _apply_mission_reward_outcome(last_result)
	_apply_permadeath()
	mission_started = false
	mission_reward_claimed = true
	_record_journal("failed", {
		"result": last_result,
		"roster_size": roster.size(),
		"rewards": rewards.duplicate(true),
	})
	save()
	return last_result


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
	if selected_merc_uuid == "":
		selected_merc_uuid = merc.merc_uuid
	_ensure_selection_valid()
	_clear_last_reward_summary()
	save()
	return merc


func _hydrate_from_profile() -> void:
	_ensure_save_service()
	if typeof(profile.get("profile")) != TYPE_DICTIONARY:
		profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	roster.clear()
	var p: Dictionary = profile["profile"]
	if str(p.get("era_pref", "")) == "":
		p["era_pref"] = "wwii"
	var roster_data: Variant = p.get("roster", [])
	if typeof(roster_data) == TYPE_ARRAY:
		for item in roster_data:
			if typeof(item) == TYPE_DICTIONARY:
				var merc := MercenaryData.from_dict(item)
				if merc != null and not merc.merc_uuid.is_empty():
					roster.append(merc)
	last_result = str(profile.get("last_result", ""))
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
	p["roster"] = []
	for merc in roster:
		p["roster"].append(merc.to_dict())
	p["player_xp"] = player_xp
	p["player_level"] = player_level
	p["active_merc_uuid"] = selected_merc_uuid
	profile["profile"] = p
	profile["version"] = SaveServiceScript.SCHEMA_VERSION
	profile["last_result"] = last_result
	profile["last_reward_summary"] = last_reward_summary.duplicate(true)
	profile["mission_reward_claimed"] = mission_reward_claimed
	if bool(profile.get("starter_created", false)):
		profile["starter_created"] = true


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
