extends Node

## Minimal runtime game state for the playable loop.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")

var save_service = null
var profile: Dictionary = {}
var player_level: int = 1
var roster: Array[MercenaryData] = []
var active_contract: ContractData = null
var objectives: Array[ObjectiveData] = []
var mission_started: bool = false
var last_result: String = ""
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


func _apply_runtime_settings() -> void:
	var settings: Dictionary = profile.get("settings", {})
	if not settings.has("fullscreen"):
		settings["fullscreen"] = true
		profile["settings"] = settings
	var fullscreen := bool(settings.get("fullscreen", true))
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func load_profile_state() -> void:
	_ensure_save_service()
	if save_service == null:
		profile = {"version": 2, "profile": {"id": "fallback", "version": 2, "era_pref": "wwii", "roster": []}, "deployment_journal": {"entries": []}, "settings": {}}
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
	objectives = MissionRules.default_objectives(active_contract.id if active_contract != null else "contract")
	mission_started = true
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


func extract_all() -> String:
	for merc in roster:
		if merc.state == "dead":
			continue
		if MissionRules.attempt_extraction(objectives, merc.merc_uuid, mission_started):
			CombatRules.extract_merc(merc)
		else:
			merc.state = "active"
	last_result = MissionRules.determine_end_state(roster)
	if last_result == "completed" or last_result == "partial":
		for merc in roster:
			if merc.state == "extracted":
				ProgressionRules.add_xp(merc, 120)
	_apply_permadeath()
	mission_started = false
	_record_journal("extract", {"result": last_result, "roster_size": roster.size()})
	save()
	return last_result


func abort_mission() -> String:
	for merc in roster:
		if merc.state != "dead":
			merc.state = "active"
	last_result = MissionRules.handle_unresolved_contract()
	_apply_permadeath()
	mission_started = false
	_record_journal("abort", {"result": last_result, "roster_size": roster.size()})
	save()
	return last_result


func fail_mission() -> String:
	last_result = MissionRules.determine_end_state(roster)
	_apply_permadeath()
	mission_started = false
	_record_journal("failed", {"result": last_result, "roster_size": roster.size()})
	save()
	return last_result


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
	save()
	return merc


func _hydrate_from_profile() -> void:
	roster.clear()
	if typeof(profile.get("profile")) != TYPE_DICTIONARY:
		profile = save_service.default_profile()
	var p: Dictionary = profile.get("profile", {})
	var era_pref := str(p.get("era_pref", "wwii"))
	if era_pref != "":
		pass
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
	var settings: Variant = profile.get("settings", {})
	if typeof(settings) == TYPE_DICTIONARY:
		player_level = int(p.get("player_level", player_level))


func _sync_profile() -> void:
	if typeof(profile.get("profile")) != TYPE_DICTIONARY:
		profile = save_service.default_profile()
	var p: Dictionary = profile["profile"]
	p["version"] = SaveServiceScript.SCHEMA_VERSION
	p["roster"] = []
	for merc in roster:
		p["roster"].append(merc.to_dict())
	p["player_level"] = player_level
	p["active_merc_uuid"] = selected_merc_uuid
	profile["profile"] = p
	profile["version"] = SaveServiceScript.SCHEMA_VERSION
	profile["last_result"] = last_result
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
