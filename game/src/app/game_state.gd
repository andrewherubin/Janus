extends Node

## Company runtime state backed by the clean v4 `janus-company-v1` save.
## The company is the persistent character: personal mercenaries in a 3-slot
## roster (1 deployed + 2 bench), GBP ledger, draft/notice, Hall/Veterans/
## Roll of Honour, legacy fixtures and company journal. There are no levels,
## XP, classes, rarity labels, shared stash or equipment lists.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const SAVE_SCHEMA := "janus-company-v1"

var save_service = null
var profile: Dictionary = {}
var roster: Array[MercenaryData] = []
var active_contract: ContractData = null
var objectives: Array[ObjectiveData] = []
var mission_started: bool = false
var last_result: String = ""
var last_result_cause: String = ""
var last_reward_summary: Dictionary = {}
var last_mission_plan: Dictionary = {}
var mission_reward_claimed: bool = false
var selected_merc_uuid: String = ""
var deployed_merc_uuid: String = ""
var last_save_ok: bool = true
var last_save_message: String = ""
var shell_tab_request: String = ""
var shell_section_pane_request: String = ""
var mission_hp: int = 100
var mission_max_hp: int = 100
var mission_dead: bool = false
var active_deploy_snapshot: Dictionary = {}
var last_settled_merc_uuid: String = ""
const RECRUIT_CANDIDATE_COUNT: int = 3


func _ready() -> void:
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


func company() -> Dictionary:
	if profile.is_empty():
		profile = default_profile_fallback()
	if typeof(profile.get("company")) != TYPE_DICTIONARY:
		profile["company"] = (default_profile_fallback()["company"] as Dictionary).duplicate(true)
	return profile["company"] as Dictionary


func company_dict() -> Dictionary:
	return company()


func active_era_id() -> String:
	var era := str(profile.get("active_era_id", "")).strip_edges()
	if era == "":
		era = EraContext.default_era_id()
		profile["active_era_id"] = era
	return era


func company_seed() -> int:
	return int(company().get("seed", 1916))


func company_funds() -> int:
	var ledger: Variant = company().get("ledger", {})
	if typeof(ledger) != TYPE_DICTIONARY:
		return 0
	return int((ledger as Dictionary).get("funds", 0))


func company_cycle() -> int:
	return int(company().get("cycle", 0))


func max_roster_size() -> int:
	return 3


func roster_dicts() -> Array:
	var raw: Variant = company().get("roster", [])
	return raw as Array if typeof(raw) == TYPE_ARRAY else []


func get_merc_dict(merc_uuid: String) -> Dictionary:
	for raw in roster_dicts():
		if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("uuid", "")) == merc_uuid:
			return raw as Dictionary
	return {}


func intake_candidates() -> Array:
	var intake: Variant = company().get("intake", {})
	if typeof(intake) != TYPE_DICTIONARY:
		return []
	var candidates: Variant = (intake as Dictionary).get("candidates", [])
	return candidates as Array if typeof(candidates) == TYPE_ARRAY else []


func notice_state() -> Dictionary:
	var notice: Variant = company().get("notice", {})
	return notice as Dictionary if typeof(notice) == TYPE_DICTIONARY else {}


func notice_candidates() -> Array:
	var raw: Variant = notice_state().get("candidates", [])
	return raw as Array if typeof(raw) == TYPE_ARRAY else []


func hall_of_fame() -> Array:
	var raw: Variant = company().get("hall_of_fame", [])
	return raw as Array if typeof(raw) == TYPE_ARRAY else []


func veterans() -> Array:
	var raw: Variant = company().get("veterans", [])
	return raw as Array if typeof(raw) == TYPE_ARRAY else []


func memorial() -> Array:
	var raw: Variant = company().get("memorial", [])
	return raw as Array if typeof(raw) == TYPE_ARRAY else []


func legacy_state() -> Dictionary:
	var raw: Variant = company().get("legacy", {})
	return raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}


func legacy_fixtures() -> Array:
	var raw: Variant = legacy_state().get("fixtures", [])
	return raw as Array if typeof(raw) == TYPE_ARRAY else []


func benevolent_fund_total() -> int:
	return int(legacy_state().get("benevolent_fund", 0))


func patron_tier() -> String:
	return CompanyRules.patron_tier(company(), _catalog_opts())


func ledger_entries() -> Array:
	var ledger: Variant = company().get("ledger", {})
	if typeof(ledger) != TYPE_DICTIONARY:
		return []
	var entries: Variant = (ledger as Dictionary).get("entries", [])
	return entries as Array if typeof(entries) == TYPE_ARRAY else []


func company_journal_entries() -> Array:
	var journal: Variant = company().get("journal", {})
	if typeof(journal) != TYPE_DICTIONARY:
		return []
	var entries: Variant = (journal as Dictionary).get("entries", [])
	return entries as Array if typeof(entries) == TYPE_ARRAY else []


func _catalog_opts(era: String = "") -> Dictionary:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = active_era_id()
	var content := ContentService.new()
	var traits_catalog := RecruitmentRules.traits_catalog()
	var identity_catalog := content.load_identity(resolved_era)
	if identity_catalog.is_empty():
		identity_catalog = RecruitmentRules.identity_catalog()
	var rules_catalog := RecruitmentRules.rules_catalog()
	var kit_manifest := content.load_kit_manifest(resolved_era)
	var supported: Variant = null
	if not kit_manifest.is_empty() and kit_manifest.has("supported_patterns"):
		supported = kit_manifest.get("supported_patterns")
	return {
		"identity_catalog": identity_catalog,
		"traits_catalog": traits_catalog,
		"rules_catalog": rules_catalog,
		"deeds_catalog": RecruitmentRules.deeds_catalog(),
		"kit_manifest": kit_manifest,
		"supported_patterns": supported,
		"era_id": resolved_era,
		"side": EraContext.default_side(resolved_era),
	}


func resolve_merc_kit(person_data: Dictionary, side: String, era_id: String = "") -> Dictionary:
	var resolved_era := era_id.strip_edges()
	if resolved_era == "":
		resolved_era = active_era_id()
	var resolved_side := side.strip_edges()
	if resolved_side == "":
		resolved_side = EraContext.default_side(resolved_era)
	var content := ContentService.new()
	var manifest := content.load_kit_manifest(resolved_era)
	if manifest.is_empty():
		return {"errors": ["kit manifest unavailable for %s" % resolved_era], "error": "manifest unavailable"}
	var patterns_path := EraContext.content_path(resolved_era, "kit_patterns")
	if patterns_path == "":
		patterns_path = "res://game/data/kit_patterns.json"
	var patterns: Variant = JSON.parse_string(FileAccess.get_file_as_string(patterns_path))
	if typeof(patterns) != TYPE_DICTIONARY:
		patterns = null
	var traits_catalog: Variant = RecruitmentRules.traits_catalog()
	var resolved := KitRules.resolve_candidate_preview(
		person_data.get("kit", {}), person_data.get("traits", []), manifest, resolved_era,
		resolved_side, patterns, traits_catalog, str(person_data.get("uuid", ""))
	)
	return resolved


func primary_weapon_dict_for_merc(merc_uuid: String = "", era: String = "", side: String = "") -> Dictionary:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = active_era_id()
	var resolved_side := side.strip_edges()
	if resolved_side == "":
		resolved_side = EraContext.default_side(resolved_era)
	var target_uuid := merc_uuid.strip_edges()
	if target_uuid == "":
		target_uuid = deployed_merc_uuid if deployed_merc_uuid != "" else selected_merc_uuid
	var person := get_merc_dict(target_uuid)
	var content := ContentService.new()
	if not person.is_empty():
		var manifest := content.load_kit_manifest(resolved_era)
		if not manifest.is_empty():
			var resolved := resolve_merc_kit(person, resolved_side, resolved_era)
			var items_map: Variant = manifest.get("items", {})
			var items_raw: Variant = resolved.get("items", [])
			if typeof(items_map) == TYPE_DICTIONARY and typeof(items_raw) == TYPE_ARRAY:
				for item_id in (items_raw as Array):
					var entry: Variant = (items_map as Dictionary).get(str(item_id), {})
					if typeof(entry) != TYPE_DICTIONARY:
						continue
					var entry_map: Dictionary = entry as Dictionary
					var weapon_id := str(entry_map.get("weapon_id", "")).strip_edges()
					if weapon_id == "" and str(entry_map.get("kind", "")) == "weapon":
						weapon_id = str(item_id)
					if weapon_id != "":
						var weapon := content.get_weapon(weapon_id)
						if not weapon.is_empty():
							return weapon
	if resolved_era == "wwii":
		return content.get_weapon("rifle_m24")
	var fallback_id := "gewehr_98" if resolved_side.contains("german") else "smle_no1_mk3"
	return content.get_weapon(fallback_id)


func primary_weapon_id_for_merc(merc_uuid: String = "", era: String = "", side: String = "") -> String:
	var weapon := primary_weapon_dict_for_merc(merc_uuid, era, side)
	return str(weapon.get("id", "smle_no1_mk3"))


func runtime_settings() -> Dictionary:
	var raw: Variant = company().get("settings", {})
	return AudioRules.normalize_settings(raw if typeof(raw) == TYPE_DICTIONARY else {})


func update_settings(raw_settings: Dictionary, persist: bool = true) -> bool:
	var normalized := AudioRules.normalize_settings(raw_settings)
	company()["settings"] = normalized
	_apply_runtime_settings()
	if persist:
		return save()
	return true


func _apply_runtime_settings() -> void:
	var settings := AudioRules.normalize_settings(company().get("settings", {}))
	company()["settings"] = settings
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
	if save_service != null:
		return save_service.default_profile()
	return SaveServiceScript.new().default_profile()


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
		last_save_message = "Saved to local company save on this PC."
	else:
		last_save_message = "Save failed - check disk space or folder permissions."
	return ok


func ensure_starter_roster() -> void:
	var company_map := company()
	var roster_raw: Variant = company_map.get("roster", [])
	var intake_raw: Variant = company_map.get("intake", {})
	var has_intake := typeof(intake_raw) == TYPE_DICTIONARY and not ((intake_raw as Dictionary).get("candidates", []) as Array).is_empty()
	if (typeof(roster_raw) != TYPE_ARRAY or (roster_raw as Array).is_empty()) and not has_intake:
		CompanyRules.ensure_free_floor(company_map, _catalog_opts())
		_sync_roster_view()
		_ensure_selection_valid()


func get_active_merc() -> MercenaryData:
	if roster.is_empty():
		_sync_roster_view()
	if roster.is_empty():
		return null
	for merc in roster:
		if merc.merc_uuid == selected_merc_uuid:
			return merc
	return roster[0]


func select_merc(merc_uuid: String, _persist: bool = true) -> bool:
	for raw in roster_dicts():
		if str((raw as Dictionary).get("uuid", "")) == merc_uuid:
			selected_merc_uuid = merc_uuid
			return true
	return false


func _ensure_selection_valid() -> void:
	if roster.is_empty():
		selected_merc_uuid = ""
		return
	for merc in roster:
		if merc.merc_uuid == selected_merc_uuid:
			return
	selected_merc_uuid = roster[0].merc_uuid


func _sync_roster_view() -> void:
	roster.clear()
	for raw in roster_dicts():
		if typeof(raw) == TYPE_DICTIONARY:
			var person := MercenaryData.from_dict(raw)
			if person != null:
				roster.append(person)
	_ensure_selection_valid()


func _ensure_era_bucket(era_id: String) -> Dictionary:
	var eras: Variant = profile.get("eras", {})
	if typeof(eras) != TYPE_DICTIONARY:
		eras = {}
		profile["eras"] = eras
	var era_map: Dictionary = eras as Dictionary
	if typeof(era_map.get(era_id)) != TYPE_DICTIONARY:
		era_map[era_id] = CompanyRules.discover_era_bucket()
	return era_map[era_id] as Dictionary


func _record_era_completion(mission_id: String) -> void:
	var bucket := _ensure_era_bucket(active_era_id())
	var completions: Variant = bucket.get("completions", {})
	if typeof(completions) != TYPE_DICTIONARY:
		completions = {}
		bucket["completions"] = completions
	(completions as Dictionary)[mission_id] = true
	bucket["contracts_completed"] = int(bucket.get("contracts_completed", 0)) + 1


func new_contracts(era: String = "", seed_override: int = -1) -> Array[ContractData]:
	var resolved_era := era.strip_edges()
	if resolved_era == "":
		resolved_era = active_era_id()
	var offer_seed := seed_override
	if offer_seed < 0:
		offer_seed = RecruitmentRules.seed_for([
			company_seed(), "contracts", company_cycle(), resolved_era,
		])
	var content := ContentService.new()
	var mission_ids := content.get_mission_ids_for_era(resolved_era)
	var sides: Array = EraContext.player_sides(resolved_era)
	var mission_defs: Dictionary = {}
	for mission_id in mission_ids:
		var mission_def := content.get_mission(str(mission_id))
		if not mission_def.is_empty():
			mission_defs[str(mission_id)] = mission_def
	return ContractRules.generate_offering(
		offer_seed, resolved_era, -1, mission_ids, sides, mission_defs, RecruitmentRules.rules_catalog()
	)


func start_mission(contract: ContractData, merc_uuid: String = "") -> void:
	active_contract = contract
	var chosen := merc_uuid.strip_edges()
	if chosen == "":
		chosen = selected_merc_uuid
	if chosen == "" or get_merc_dict(chosen).is_empty():
		chosen = selected_merc_uuid if not get_merc_dict(selected_merc_uuid).is_empty() else ""
		if chosen == "" and not roster_dicts().is_empty():
			chosen = str((roster_dicts()[0] as Dictionary).get("uuid", ""))
	deployed_merc_uuid = chosen
	selected_merc_uuid = chosen
	if active_contract != null:
		var mission_def := ContentService.new().get_mission_for_contract(
			str(active_contract.mission_id), str(active_contract.id),
			str(active_contract.era), str(active_contract.player_side)
		)
		ContractRules.enrich_contract(active_contract, mission_def)
	objectives = _objectives_for_contract(active_contract)
	mission_started = true
	mission_reward_claimed = false
	last_result_cause = ""
	last_reward_summary = {}
	last_mission_plan = {}
	last_settled_merc_uuid = ""
	var person := get_merc_dict(deployed_merc_uuid)
	mission_max_hp = MercenaryData.wounded_max_health(person) if not person.is_empty() else 100
	mission_hp = mission_max_hp
	mission_dead = false
	active_deploy_snapshot = build_deploy_snapshot(active_contract, deployed_merc_uuid)
	for obj in objectives:
		obj.completed_mercs.clear()
	var pattern_id := ""
	var kit_tier := ""
	if not person.is_empty():
		var kit: Variant = person.get("kit", {})
		if typeof(kit) == TYPE_DICTIONARY:
			pattern_id = str((kit as Dictionary).get("pattern_id", ""))
			kit_tier = str((kit as Dictionary).get("tier", ""))
	_record_journal("deploy", {
		"contract_id": active_contract.id if active_contract != null else "",
		"mission_id": active_contract.mission_id if active_contract != null else "",
		"era": active_contract.era if active_contract != null else "",
		"player_side": active_contract.player_side if active_contract != null else "",
		"deployed_uuid": deployed_merc_uuid,
		"merc_name": MercenaryData.display_name_from(person) if not person.is_empty() else "",
		"pattern_id": pattern_id,
		"kit_tier": kit_tier,
		"fee": active_contract.base_fee if active_contract != null else 0,
	})
	save()


func build_deploy_snapshot(contract: ContractData = null, merc_uuid: String = "") -> Dictionary:
	var target_uuid := merc_uuid.strip_edges()
	if target_uuid == "":
		target_uuid = selected_merc_uuid
	var person := get_merc_dict(target_uuid)
	if person.is_empty():
		return {}
	var era := active_era_id()
	var side := EraContext.default_side(era)
	if contract != null:
		if str(contract.era).strip_edges() != "":
			era = str(contract.era)
		if str(contract.player_side).strip_edges() != "":
			side = str(contract.player_side)
	var resolved := resolve_merc_kit(person, side, era)
	var snapshot: Dictionary = person.duplicate(true)
	snapshot["merc_uuid"] = str(person.get("uuid", ""))
	snapshot["display_name"] = MercenaryData.display_name_from(person)
	snapshot["era_id"] = era
	snapshot["side"] = side
	snapshot["wounded"] = bool(person.get("wounded", false))
	snapshot["max_health"] = MercenaryData.wounded_max_health(person)
	snapshot["resolved_kit"] = resolved.duplicate(true)
	snapshot["pattern_id"] = str(resolved.get("pattern_id", ""))
	snapshot["resolved_pattern_id"] = str(resolved.get("resolved_pattern_id", ""))
	snapshot["pattern_label"] = str(resolved.get("pattern_label", ""))
	snapshot["kit_tier"] = str(resolved.get("tier", ""))
	snapshot["tier_label"] = str(resolved.get("tier_label", ""))
	snapshot["kit_items"] = (resolved.get("items", []) as Array).duplicate()
	snapshot["kit_labels"] = (resolved.get("labels", []) as Array).duplicate()
	snapshot["kit_mods"] = (resolved.get("mods", []) as Array).duplicate()
	snapshot["mod_labels"] = (resolved.get("mod_labels", []) as Array).duplicate()
	snapshot["effective_capabilities"] = (resolved.get("effective_capabilities", {}) as Dictionary).duplicate(true)
	snapshot["base_capabilities"] = (resolved.get("base_capabilities", {}) as Dictionary).duplicate(true)
	snapshot["soft_labels"] = (resolved.get("soft_labels", []) as Array).duplicate()
	snapshot["active_trait_domains"] = (resolved.get("active_trait_domains", []) as Array).duplicate()
	snapshot["revive_capable"] = bool(resolved.get("revive_capable", false))
	snapshot["revive_channel_seconds"] = float(resolved.get("revive_channel_seconds", 4.0))
	snapshot["fallback_used"] = bool(resolved.get("fallback_used", false))
	snapshot["visual"] = (resolved.get("visual", {}) as Dictionary).duplicate(true)
	snapshot["errors"] = (resolved.get("errors", []) as Array).duplicate()
	return snapshot


func deploy_snapshot_for_contract(contract: ContractData = null) -> Dictionary:
	var target_contract := contract if contract != null else active_contract
	if not active_deploy_snapshot.is_empty() and target_contract == active_contract:
		return active_deploy_snapshot.duplicate(true)
	return build_deploy_snapshot(target_contract, selected_merc_uuid)


func _objectives_for_contract(contract: ContractData) -> Array[ObjectiveData]:
	var contract_id := contract.id if contract != null else "contract"
	var era := contract.era if contract != null else active_era_id()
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


func _required_objectives_complete() -> bool:
	if objectives.is_empty():
		return false
	for obj in objectives:
		if obj == null or obj.optional:
			continue
		if not obj.is_completed():
			return false
	return true


func _optional_objectives_complete() -> bool:
	var saw_optional := false
	for obj in objectives:
		if obj == null or not obj.optional:
			continue
		saw_optional = true
		if not obj.is_completed():
			return false
	return saw_optional


func complete_objective(objective_id: String) -> bool:
	if not mission_started:
		return false
	var actor := deployed_merc_uuid if deployed_merc_uuid != "" else selected_merc_uuid
	if actor == "":
		actor = "deployed"
	var ok := MissionRules.complete_objective(objectives, objective_id, actor, mission_started)
	if ok:
		save()
	return ok


func can_extract() -> bool:
	if not mission_started:
		return false
	var actor := deployed_merc_uuid if deployed_merc_uuid != "" else selected_merc_uuid
	if actor == "":
		actor = "deployed"
	return MissionRules.attempt_extraction(objectives, actor, mission_started)


func extract_all(_bonus_xp_percent: float = 0.0, cause: String = "", opts: Dictionary = {}) -> String:
	if not mission_started or mission_reward_claimed:
		return last_result
	var objectives_ok := _required_objectives_complete()
	var optional_ok := bool(opts.get("optional_complete", _optional_objectives_complete()))
	var downed := bool(opts.get("downed", false))
	last_result = "completed" if objectives_ok else "partial"
	last_result_cause = cause if cause != "" else ("extracted_all" if objectives_ok else "not_extracted")
	_settle_deployed("extracted", {
		"objectives_completed": objectives_ok,
		"extracted": true,
		"optional_complete": optional_ok,
		"downed": downed,
		"hard": active_contract.is_hard if active_contract != null else false,
		"mission_kind": _mission_kind_for_contract(active_contract),
	}, opts)
	mission_started = false
	mission_reward_claimed = true
	if objectives_ok:
		_record_era_completion(active_contract.mission_id if active_contract != null else "")
	_record_journal("extract", _settlement_journal_fields(last_result))
	save()
	return last_result


func abort_mission(cause: String = "aborted_pause", opts: Dictionary = {}) -> String:
	if not mission_started or mission_reward_claimed:
		return last_result
	last_result = "aborted"
	last_result_cause = cause if cause != "" else "aborted"
	_settle_deployed("not_extracted", {
		"objectives_completed": false,
		"extracted": false,
		"optional_complete": false,
		"downed": false,
		"hard": active_contract.is_hard if active_contract != null else false,
		"mission_kind": _mission_kind_for_contract(active_contract),
	}, opts)
	mission_started = false
	mission_reward_claimed = true
	_record_journal("abort", _settlement_journal_fields(last_result))
	save()
	return last_result


func fail_mission(cause: String = "", opts: Dictionary = {}) -> String:
	if not mission_started or mission_reward_claimed:
		return last_result
	var remaining := roster_dicts().size()
	if deployed_merc_uuid != "" and not get_merc_dict(deployed_merc_uuid).is_empty():
		remaining = maxi(0, remaining - 1)
	last_result = "all_dead" if remaining <= 0 else "failed"
	var resolved_cause := cause.strip_edges()
	if resolved_cause == "":
		resolved_cause = "all_dead" if last_result == "all_dead" else "active_merc_killed"
	last_result_cause = resolved_cause
	mission_dead = true
	mission_hp = 0
	_settle_deployed("killed", {
		"objectives_completed": false,
		"extracted": false,
		"killed": true,
		"optional_complete": false,
		"hard": active_contract.is_hard if active_contract != null else false,
		"mission_kind": _mission_kind_for_contract(active_contract),
	}, opts)
	mission_started = false
	mission_reward_claimed = true
	_record_journal("failed", _settlement_journal_fields(last_result))
	save()
	return last_result


func apply_deployed_damage(damage: int) -> bool:
	if mission_dead:
		return false
	mission_hp = maxi(0, mission_hp - maxi(0, damage))
	if mission_hp <= 0:
		mission_dead = true
	return true


func _mission_kind_for_contract(contract: ContractData) -> String:
	if contract == null:
		return ""
	var content := ContentService.new()
	var mission_def := content.get_mission_for_contract(
		str(contract.mission_id), str(contract.id), str(contract.era), str(contract.player_side)
	)
	return str(mission_def.get("kind", ""))


func _settle_deployed(status: String, outcome: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var summary: Dictionary = {}
	var company_map := company()
	if deployed_merc_uuid == "" or get_merc_dict(deployed_merc_uuid).is_empty():
		summary = {
			"status": status,
			"outcome": status,
			"merc_uuid": deployed_merc_uuid,
			"merc_name": "",
			"error": "no_deployed_mercenary",
			"deed_labels": [],
			"scars_added": [],
			"mods_lost": [],
			"deeds_earned": [],
			"field_mod_offer": [],
			"ledger_delta": 0,
			"wounded_after": false,
			"kit_lost": false,
		}
		last_reward_summary = summary
		return summary
	var settle_opts := _catalog_opts(str(active_contract.era) if active_contract != null else "")
	for key in ["mission_bindings", "player_count", "events", "deeds_events",
			"field_mod_choice", "no_lane_breach", "all_waves_repelled", "citations", "credits", "hard"]:
		if opts.has(key):
			settle_opts[key] = opts[key]
	if active_contract != null and opts.has("no_lane_breach"):
		active_contract.no_lane_breach = bool(opts["no_lane_breach"])
	if active_contract != null and opts.has("all_waves_repelled"):
		active_contract.all_waves_repelled = bool(opts["all_waves_repelled"])
	var events: Array = []
	for event_key in ["events", "deeds_events"]:
		if opts.has(event_key) and typeof(opts[event_key]) == TYPE_ARRAY:
			for item in (opts[event_key] as Array):
				if not events.has(str(item)):
					events.append(str(item))
	var contract_id := active_contract.id if active_contract != null else ""
	var mission_id := active_contract.mission_id if active_contract != null else ""
	var result: Dictionary = CompanyRules.settle_contract(
		company_map, active_contract, deployed_merc_uuid, outcome, events, settle_opts
	)
	if result.has("error"):
		summary = {"error": str(result["error"]), "status": status, "deeds_earned": [], "deed_labels": []}
		last_reward_summary = summary
		return summary
	last_settled_merc_uuid = deployed_merc_uuid
	var deeds_catalog := RecruitmentRules.deeds_catalog()
	var deeds_lookup: Dictionary = deeds_catalog.get("deeds", {}) if typeof(deeds_catalog.get("deeds", {})) == TYPE_DICTIONARY else {}
	var deed_labels: Array[String] = []
	for deed_id in (result.get("deeds_earned", []) as Array):
		var entry: Variant = deeds_lookup.get(str(deed_id), {})
		if typeof(entry) == TYPE_DICTIONARY:
			deed_labels.append(str((entry as Dictionary).get("label", str(deed_id))))
		else:
			deed_labels.append(str(deed_id))
	result["deed_labels"] = deed_labels
	result["result_high_level"] = last_result
	result["cause"] = last_result_cause
	result["contract_label"] = active_contract.label if active_contract != null else ""
	result["optional_label"] = active_contract.optional_label if active_contract != null else ""
	result["era_id"] = active_contract.era if active_contract != null else active_era_id()
	result["side"] = active_contract.player_side if active_contract != null else ""
	result["mission_id"] = mission_id
	result["contract_id"] = contract_id
	result["hard"] = active_contract.is_hard if active_contract != null else false
	result["citations"] = opts.get("citations", []) if typeof(opts.get("citations", [])) == TYPE_ARRAY else []
	result["credits"] = opts.get("credits", {}) if typeof(opts.get("credits", {})) == TYPE_DICTIONARY else {}
	result["merc_after"] = get_merc_dict(deployed_merc_uuid).duplicate(true)
	var record: Variant = result["merc_after"].get("record", {}) if not (result["merc_after"] as Dictionary).is_empty() else {}
	if typeof(record) == TYPE_DICTIONARY and not (result["merc_after"] as Dictionary).is_empty():
		result["legend_checklist"] = DeedsRules.legend_checklist(result["merc_after"], RecruitmentRules.rules_catalog(), deeds_catalog)
	else:
		result["legend_checklist"] = {}
	result["ledger_delta"] = int(result.get("ledger_after", 0)) - int(result.get("ledger_before", 0))
	last_reward_summary = result
	if status == "killed":
		active_deploy_snapshot = {}
	_sync_roster_view()
	_ensure_selection_valid()
	return result


func _settlement_journal_fields(result: String) -> Dictionary:
	var data := {
		"result": result,
		"cause": last_result_cause,
		"roster_size": roster_dicts().size(),
		"deployed_uuid": deployed_merc_uuid,
		"deployed_name": str(last_reward_summary.get("merc_name", "")),
		"ledger_delta": int(last_reward_summary.get("ledger_delta", 0)),
		"fee": int(last_reward_summary.get("fee", 0)),
		"optional_bonus": int(last_reward_summary.get("optional_bonus", 0)),
		"payout": int(last_reward_summary.get("payout", 0)),
		"gratuity": int(last_reward_summary.get("gratuity", 0)),
		"deeds_earned": (last_reward_summary.get("deeds_earned", []) as Array).duplicate() if typeof(last_reward_summary.get("deeds_earned", [])) == TYPE_ARRAY else [],
	}
	if active_contract != null:
		data["contract_id"] = str(active_contract.id)
		data["mission_id"] = str(active_contract.mission_id)
		data["era"] = str(active_contract.era)
		data["player_side"] = str(active_contract.player_side)
	return data


func post_notice(tier_id: String, pattern_choice: String = "") -> bool:
	var opts := _catalog_opts()
	var ok := RecruitmentRules.post_notice(company(), tier_id, pattern_choice, opts)
	if ok:
		save()
	return ok


func post_notice_reason(tier_id: String, pattern_choice: String = "") -> String:
	var rules := RecruitmentRules.rules_catalog()
	var defs := RecruitmentRules.tier_defs(rules)
	if not defs.has(tier_id):
		return "Unknown notice tier."
	var notice := notice_state()
	if bool(notice.get("used", false)):
		return "Notice already posted this cycle."
	var roster_count := roster_dicts().size()
	if roster_count >= max_roster_size():
		return "Roster full (%d/%d)." % [roster_count, max_roster_size()]
	var cost := int((defs[tier_id] as Dictionary).get("cost", 0))
	if company_funds() < cost:
		return "Need £%d (ledger £%d)." % [cost, company_funds()]
	if not notice_candidates().is_empty():
		return "Notice candidates are already waiting."
	if pattern_choice != "":
		var opts := _catalog_opts()
		var supported: Array = opts.get("supported_patterns", []) if typeof(opts.get("supported_patterns")) == TYPE_ARRAY else []
		if not supported.is_empty() and not supported.has(pattern_choice):
			return "Pattern not supported in %s." % active_era_id()
	return ""


func hire_candidate(source: String, index: int) -> Variant:
	var hired: Variant = RecruitmentRules.hire_candidate(company(), source, index)
	if hired != null:
		var hired_uuid := str((hired as Dictionary).get("uuid", ""))
		_sync_roster_view()
		if selected_merc_uuid == "" or get_merc_dict(selected_merc_uuid).is_empty():
			selected_merc_uuid = hired_uuid
		save()
	return hired


func treat_wounded(merc_uuid: String) -> bool:
	var ok := CompanyRules.treat_wound(company(), merc_uuid, _catalog_opts())
	if ok:
		_sync_roster_view()
		save()
	return ok


func treat_cost() -> int:
	var rules := RecruitmentRules.rules_catalog()
	var ledger: Dictionary = rules.get("ledger", {}) if typeof(rules.get("ledger", {})) == TYPE_DICTIONARY else {}
	return mini(int(ledger.get("wound_treatment_cost", 15)), company_funds())


func retire_merc(merc_uuid: String, as_legend: bool = false) -> Dictionary:
	var opts := _catalog_opts()
	opts["deployed"] = mission_started and deployed_merc_uuid == merc_uuid
	opts["deployed_uuid"] = deployed_merc_uuid if mission_started else ""
	opts["era_id"] = active_era_id()
	opts["side"] = EraContext.default_side(active_era_id())
	var result := CompanyRules.retire_merc(company(), merc_uuid, as_legend, opts)
	if bool(result.get("ok", false)):
		_sync_roster_view()
		_ensure_selection_valid()
		save()
	return result


func apply_field_mod(mod_id: String) -> bool:
	var target_uuid := last_settled_merc_uuid
	if target_uuid == "":
		target_uuid = selected_merc_uuid
	var ok := CompanyRules.apply_field_mod(company(), target_uuid, mod_id)
	if ok:
		_sync_roster_view()
		save()
	return ok


func donate_to_fund(amount: int) -> bool:
	var ok := CompanyRules.donate_to_fund(company(), amount, _catalog_opts())
	if ok:
		save()
	return ok


func buy_legacy_fixture(fixture_id: String) -> bool:
	var ok := CompanyRules.buy_legacy_fixture(company(), fixture_id, _catalog_opts())
	if ok:
		save()
	return ok


func request_shell_tab(tab: String) -> void:
	var requested := tab.strip_edges().to_lower()
	if requested == "section_roster":
		shell_section_pane_request = "roster"
	elif requested == "section_hiring":
		shell_section_pane_request = "hiring"
	elif requested == "section_hall":
		shell_section_pane_request = "hall"
	shell_tab_request = requested


func consume_shell_tab_request(default_tab: String = "deploy") -> String:
	var requested := shell_tab_request.strip_edges().to_lower()
	shell_tab_request = ""
	var aliases := {
		"section_roster": "section", "section_hiring": "section", "section_hall": "section",
	}
	if aliases.has(requested):
		requested = str(aliases[requested])
	if requested in ["deploy", "section", "lan"]:
		return requested
	return default_tab


func request_section_pane(pane: String) -> void:
	var requested := pane.strip_edges().to_lower()
	if requested in ["roster", "hiring", "hall"]:
		shell_section_pane_request = requested


func consume_section_pane_request(default_pane: String = "roster") -> String:
	var requested := shell_section_pane_request.strip_edges().to_lower()
	shell_section_pane_request = ""
	if requested in ["roster", "hiring", "hall"]:
		return requested
	return default_pane


func _hydrate_from_profile() -> void:
	_ensure_save_service()
	if typeof(profile) != TYPE_DICTIONARY or not CompanyRules.validate_company_profile(profile).is_empty():
		profile = default_profile_fallback()
	var company_map := company()
	if typeof(company_map.get("ledger")) != TYPE_DICTIONARY:
		company_map["ledger"] = {"funds": 120, "entries": []}
	if typeof(profile.get("eras")) != TYPE_DICTIONARY:
		profile["eras"] = {}
	var era := active_era_id()
	_ensure_era_bucket(era)
	company_map["settings"] = AudioRules.normalize_settings(company_map.get("settings", {}))
	company_map["onboarding"] = OnboardingRules.normalized_state(company_map.get("onboarding", {}))
	active_contract = null
	objectives.clear()
	mission_started = false
	mission_reward_claimed = false
	last_result = ""
	last_result_cause = ""
	last_reward_summary = {}
	last_mission_plan = {}
	deployed_merc_uuid = ""
	last_settled_merc_uuid = ""
	active_deploy_snapshot = {}
	mission_hp = 100
	mission_max_hp = 100
	mission_dead = false
	_sync_roster_view()
	_ensure_selection_valid()


func _sync_profile() -> void:
	if typeof(profile) != TYPE_DICTIONARY:
		profile = default_profile_fallback()
	var company_map := company()
	company_map["settings"] = AudioRules.normalize_settings(company_map.get("settings", {}))
	company_map["onboarding"] = OnboardingRules.normalized_state(company_map.get("onboarding", {}))
	profile["company"] = company_map
	profile["version"] = 4
	profile["schema"] = SAVE_SCHEMA
	if str(profile.get("active_era_id", "")).strip_edges() == "":
		profile["active_era_id"] = EraContext.default_era_id()
	if typeof(profile.get("eras")) != TYPE_DICTIONARY or not (profile["eras"] as Dictionary).has(str(profile["active_era_id"])):
		_ensure_era_bucket(str(profile["active_era_id"]))


func _record_journal(event_type: String, data: Dictionary) -> void:
	var company_map := company()
	var journal: Variant = company_map.get("journal", {})
	if typeof(journal) != TYPE_DICTIONARY:
		journal = {"entries": []}
	var entries: Array = (journal as Dictionary).get("entries", []) as Array
	entries.append({
		"event": event_type,
		"timestamp_unix": int(Time.get_unix_time_from_system()),
		"data": data,
	})
	(journal as Dictionary)["entries"] = entries
	company_map["journal"] = journal


func onboarding_state() -> Dictionary:
	return OnboardingRules.normalized_state(company().get("onboarding", {}))


func should_show_onboarding() -> bool:
	return OnboardingRules.should_auto_show(company().get("onboarding", {}))


func complete_onboarding(dont_show_again: bool, skipped: bool, last_step: int) -> Dictionary:
	var next := OnboardingRules.record_close(
		company().get("onboarding", {}), dont_show_again, skipped, last_step,
		StoryCopy.ONBOARDING_STEPS.size()
	)
	company()["onboarding"] = next
	_ensure_era_bucket(active_era_id())["onboarding_seen"] = true
	save()
	return next


func record_onboarding_replay() -> Dictionary:
	var next := OnboardingRules.record_replay(company().get("onboarding", {}))
	company()["onboarding"] = next
	save()
	return next


func reset_onboarding() -> Dictionary:
	var next := OnboardingRules.reset_onboarding(company().get("onboarding", {}))
	company()["onboarding"] = next
	save()
	return next


func new_profile(preserve_settings: bool = true) -> bool:
	_ensure_save_service()
	var keep_settings := runtime_settings() if preserve_settings else {}
	if save_service != null:
		save_service.save_journal_entries([])
	profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	if preserve_settings and not keep_settings.is_empty():
		(profile["company"] as Dictionary)["settings"] = keep_settings
	_hydrate_from_profile()
	_reset_runtime_profile_state()
	save()
	return true


func delete_profile(preserve_settings: bool = true) -> bool:
	_ensure_save_service()
	var keep_settings := runtime_settings() if preserve_settings else {}
	if save_service != null:
		save_service.delete_all()
	profile = save_service.default_profile() if save_service != null else default_profile_fallback()
	if preserve_settings and not keep_settings.is_empty():
		(profile["company"] as Dictionary)["settings"] = keep_settings
	_hydrate_from_profile()
	_reset_runtime_profile_state()
	save()
	return true


func restore_latest_backup() -> Dictionary:
	_ensure_save_service()
	if save_service == null:
		return {"ok": false, "message": "Save service unavailable.", "backup_path": ""}
	var found: Dictionary = save_service.find_valid_backup()
	if found.is_empty():
		return {"ok": false, "message": "No valid local v4 backup found.", "backup_path": ""}
	var recovered: Variant = found.get("profile", {})
	if typeof(recovered) != TYPE_DICTIONARY:
		return {"ok": false, "message": "No valid local v4 backup found.", "backup_path": ""}
	var backup_path := str(found.get("path", ""))
	profile = recovered
	_hydrate_from_profile()
	save()
	if last_save_ok:
		return {"ok": true, "message": "Company profile restored from latest valid local v4 backup.", "backup_path": backup_path}
	return {"ok": false, "message": "Backup found but saving the restored profile failed.", "backup_path": backup_path}


func _reset_runtime_profile_state() -> void:
	shell_tab_request = ""
	shell_section_pane_request = ""
	selected_merc_uuid = ""
	deployed_merc_uuid = ""
	last_settled_merc_uuid = ""
	last_result = ""
	last_result_cause = ""
	last_reward_summary = {}
	last_mission_plan = {}
	mission_reward_claimed = false
	active_contract = null
	objectives.clear()
	mission_started = false
	active_deploy_snapshot = {}
	mission_hp = 100
	mission_max_hp = 100
	mission_dead = false


func journal_summary(limit: int = 12) -> String:
	var entries := company_journal_entries()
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
			for key in ["result", "contract_id", "mission_id", "player_side", "deployed_name", "ledger_delta"]:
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
	var company_map := company()
	var roster_lines: Array = []
	for raw in roster_dicts():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var person: Dictionary = raw as Dictionary
		var kit: Dictionary = person.get("kit", {}) if typeof(person.get("kit", {})) == TYPE_DICTIONARY else {}
		var record: Dictionary = person.get("record", {}) if typeof(person.get("record", {})) == TYPE_DICTIONARY else {}
		roster_lines.append({
			"uuid": str(person.get("uuid", "")),
			"name": str(person.get("name", "")),
			"nickname": str(person.get("nickname", "")),
			"origin": str((person.get("origin", {}) as Dictionary).get("label", "")) if typeof(person.get("origin", {})) == TYPE_DICTIONARY else "",
			"recruit_tier": str(person.get("recruit_tier", "")),
			"pattern_id": str(kit.get("pattern_id", "")),
			"kit_tier": str(kit.get("tier", "")),
			"wounded": bool(person.get("wounded", false)),
			"record_extracted": int(record.get("extracted", 0)),
			"legend_tier": DeedsRules.legend_tier(person, RecruitmentRules.rules_catalog()),
		})
	var journal_entries := company_journal_entries()
	var recent_journal: Array = []
	if journal_entries.size() > 5:
		recent_journal = journal_entries.slice(journal_entries.size() - 5)
	else:
		recent_journal = journal_entries.duplicate(true)
	var intake_state: Variant = company_map.get("intake", {})
	var notice := notice_state()
	var draft_count := 0
	if typeof(intake_state) == TYPE_DICTIONARY:
		draft_count = ((intake_state as Dictionary).get("candidates", []) as Array).size()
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
			"id": str(company_map.get("id", "")),
			"schema": str(profile.get("schema", SAVE_SCHEMA)),
			"schema_version": int(profile.get("version", 4)),
			"active_era_id": active_era_id(),
			"seed": company_seed(),
			"ledger_funds": company_funds(),
			"cycle": company_cycle(),
			"contracts_settled": int(company_map.get("contracts_settled", 0)),
			"fees_earned": int(company_map.get("fees_earned", 0)),
			"pension_total_paid": int(company_map.get("pension_total_paid", 0)),
			"roster_count": roster_lines.size(),
			"roster": roster_lines,
			"draft_count": draft_count,
			"notice_used": bool(notice.get("used", false)),
			"notice_tier": notice.get("tier", null),
			"hall_of_fame_count": hall_of_fame().size(),
			"veterans_count": veterans().size(),
			"memorial_count": memorial().size(),
			"legacy_fixtures": legacy_fixtures().duplicate(),
			"benevolent_fund": benevolent_fund_total(),
			"patron_tier": patron_tier(),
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
