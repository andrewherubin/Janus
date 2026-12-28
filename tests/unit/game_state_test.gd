extends "res://tests/framework/test_case.gd"

## v4 GameState/company/save tests: fresh profile shape, free draft signing,
## notice rules, transparent contracts, deployed-only settlement, wounds,
## retirement/Hall, legacy sinks and v3 hard reset.

const GameStateScript = preload("res://game/src/app/game_state.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const SAVE_PATH := "user://test_gamestate_save.json"
const JOURNAL_PATH := "user://test_gamestate_journal.json"
var _state = null


func before_each() -> void:
	_cleanup()
	_state = GameStateScript.new()
	_state.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	_state.load_profile_state()
	_state.ensure_starter_roster()
	_state.save()


func after_each() -> void:
	if _state != null:
		_state.free()
		_state = null
	_cleanup()


func _cleanup() -> void:
	for suffix in ["", ".tmp"]:
		for base in [SAVE_PATH, JOURNAL_PATH]:
			var path: String = base + suffix
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_gamestate_save.json.bak."):
			names.append("user://" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _contract(hard: bool = false, mission: String = "ww1_over_the_top", side: String = "british_commonwealth") -> ContractData:
	return ContractData.new(mission, "ww1", hard, mission, side)


func _complete_required() -> void:
	for obj in _state.objectives:
		if not obj.optional:
			assert_true(_state.complete_objective(obj.id))


func test_fresh_profile_is_v4_founder_intake_and_ledger() -> void:
	assert_eq(int(_state.profile.get("version", 0)), 4)
	assert_eq(str(_state.profile.get("schema", "")), "janus-company-v1")
	assert_eq(str(_state.profile.get("active_era_id", "")), "ww1")
	assert_true(_state.save_service.validate_profile(_state.profile))
	assert_eq(_state.roster_dicts().size(), 1)
	assert_eq(_state.intake_candidates().size(), 3)
	assert_eq(_state.company_funds(), 120)
	assert_eq(str((_state.roster_dicts()[0] as Dictionary).get("recruit_tier", "")), "founder")
	assert_eq(str((( _state.roster_dicts()[0] as Dictionary).get("kit", {}) as Dictionary).get("pattern_id", "")), "line")
	assert_eq(str(_state.selected_merc_uuid), str((_state.roster_dicts()[0] as Dictionary).get("uuid", "")))


func test_signing_free_intake_and_reload_persists_draft() -> void:
	var candidate: Dictionary = _state.intake_candidates()[0] as Dictionary
	var uuid := str(candidate.get("uuid", ""))
	var hired: Variant = _state.hire_candidate("intake", 0)
	assert_is_not_null(hired)
	assert_eq(_state.roster_dicts().size(), 2)
	assert_eq(_state.intake_candidates().size(), 2)
	assert_eq(_state.company_funds(), 120)
	assert_true(_state.select_merc(uuid, false))
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	reloaded.load_profile_state()
	assert_eq(reloaded.roster_dicts().size(), 2)
	assert_eq(str((reloaded.intake_candidates()[0] as Dictionary).get("uuid", "")), str((_state.intake_candidates()[0] as Dictionary).get("uuid", "")))
	reloaded.free()


func test_notice_rules_once_per_cycle_cost_candidates_and_persist() -> void:
	assert_true(_state.post_notice("contractor", "medic"))
	assert_eq(_state.company_funds(), 80)
	assert_eq(_state.notice_candidates().size(), 2)
	assert_eq(_state.notice_state().get("used", false), true)
	assert_eq(str(_state.notice_state().get("pattern_choice", "")), "medic")
	assert_false(_state.post_notice("specialist", "line"))
	assert_true(_state.post_notice_reason("contractor", "line") != "")
	var reloaded = GameStateScript.new()
	reloaded.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	reloaded.load_profile_state()
	assert_eq(reloaded.notice_candidates().size(), 2)
	assert_eq(reloaded.company_funds(), 80)
	reloaded.free()


func test_contract_offering_is_transparent_deterministic_and_no_hidden_fields() -> void:
	var first: Array[ContractData] = _state.new_contracts()
	assert_greater_equal(first.size(), 2)
	assert_less_equal(first.size(), 3)
	for c in first:
		assert_true(c.base_fee == 120 or c.base_fee == 180)
		assert_eq(c.risk, "hard" if c.is_hard else "standard")
		assert_true(c.intel != "" and not c.intel.contains("???"))
		assert_true(c.label != "")
		assert_eq(c.optional_bonus, 30)
	var second: Array[ContractData] = _state.new_contracts()
	assert_eq(first.size(), second.size())
	for i in range(first.size()):
		assert_eq(first[i].id, second[i].id)
		assert_eq(first[i].is_hard, second[i].is_hard)
		assert_eq(first[i].player_side, second[i].player_side)
		assert_eq(first[i].intel, second[i].intel)


func test_victory_settles_deployed_only_fee_optional_wear_and_deeds() -> void:
	var bench: Dictionary = _state.intake_candidates()[0] as Dictionary
	_state.hire_candidate("intake", 0)
	var deployed_uuid: String = _state.selected_merc_uuid
	var contract := _contract(false)
	contract.optional_label = "Recover the Orders"
	_state.start_mission(contract)
	assert_eq(_state.deployed_merc_uuid, deployed_uuid)
	assert_eq(_state.mission_max_hp, 100)
	_complete_required()
	var result: String = _state.extract_all(0.0, "relief_handover", {"optional_complete": true})
	assert_eq(result, "completed")
	var summary: Dictionary = _state.last_reward_summary
	assert_eq(str(summary.get("status", "")), "extracted")
	assert_eq(int(summary.get("fee", 0)), 120)
	assert_eq(int(summary.get("optional_bonus", 0)), 30)
	assert_eq(int(summary.get("payout", 0)), 150)
	assert_eq(_state.company_funds(), 270)
	assert_eq(int(summary.get("ledger_delta", 0)), 150)
	assert_eq(_state.mission_hp, 100)
	var person: Dictionary = _state.get_merc_dict(deployed_uuid)
	assert_eq(int((person.get("record", {}) as Dictionary).get("extracted", 0)), 1)
	assert_eq(int((person.get("kit", {}) as Dictionary).get("wear", 0)), 1)
	assert_eq(int((person.get("record", {}) as Dictionary).get("optional_objectives", 0)), 1)
	var bench_uuid: String = str(bench.get("uuid", ""))
	var bench_person: Dictionary = _state.get_merc_dict(bench_uuid)
	assert_eq(int((bench_person.get("record", {}) as Dictionary).get("contracts", 0)), 0)
	assert_eq(int((bench_person.get("kit", {}) as Dictionary).get("wear", 0)), 0)
	assert_eq(_state.company_cycle(), 1)
	assert_eq(_state.intake_candidates().size(), 3)
	assert_true((summary.get("deed_labels", []) as Array).size() >= 1)
	assert_true(bool(summary.get("objectives_completed", false)))
	assert_true(str((person.get("deeds", []) as Array)[0].get("deed_id", "")) != "")


func test_failure_kills_deployed_only_roll_of_honour_kit_lost_gratuity_and_emergency_floor() -> void:
	var bench_uuid: String = str((_state.intake_candidates()[0] as Dictionary).get("uuid", ""))
	_state.hire_candidate("intake", 0)
	var deployed_uuid: String = _state.selected_merc_uuid
	_state.start_mission(_contract(false))
	var result: String = _state.fail_mission("bled_out")
	assert_eq(result, "failed")
	assert_eq(_state.roster_dicts().size(), 1)
	assert_eq(str((_state.roster_dicts()[0] as Dictionary).get("uuid", "")), bench_uuid)
	var memorial: Array = _state.memorial()
	assert_eq(memorial.size(), 1)
	var record: Dictionary = memorial[0] as Dictionary
	assert_eq(str(record.get("uuid", "")), deployed_uuid)
	assert_eq(bool(record.get("kit_lost", false)), true)
	assert_eq(str(record.get("killed_mission_id", "")), "ww1_over_the_top")
	assert_eq(_state.company_funds(), 105)
	var summary: Dictionary = _state.last_reward_summary
	assert_eq(str(summary.get("status", "")), "killed")
	assert_eq(int(summary.get("gratuity", 0)), 15)
	assert_eq(int(summary.get("fee", 0)), 0)
	assert_eq(_state.company_cycle(), 1)
	# bench merc still alive and not credited
	assert_true(not _state.get_merc_dict(bench_uuid).is_empty())
	# last surviving merc killed -> all_dead, roster empty, emergency free floor rolls 3 volunteers
	_state.start_mission(_contract(false), bench_uuid)
	var all_dead: String = _state.fail_mission("line_breached")
	assert_eq(all_dead, "all_dead")
	assert_eq(_state.roster_dicts().size(), 0)
	assert_eq(_state.intake_candidates().size(), 3)
	assert_eq(_state.memorial().size(), 2)


func test_wounded_down_and_clean_extraction_rule_and_treatment_clamp() -> void:
	var merc_uuid: String = _state.selected_merc_uuid
	_state.start_mission(_contract(false))
	_complete_required()
	assert_eq(_state.extract_all(0.0, "relief_handover", {"downed": true}), "completed")
	var person: Dictionary = _state.get_merc_dict(merc_uuid)
	assert_true(bool(person.get("wounded", false)))
	assert_eq(MercenaryData.wounded_max_health(person), 70)
	assert_eq((person.get("scars", []) as Array).size(), 1)
	# wounded deployed at 70 max HP; no full heal on deploy
	_state.start_mission(_contract(false))
	assert_eq(_state.mission_max_hp, 70)
	assert_eq(_state.mission_hp, 70)
	_complete_required()
	assert_eq(_state.extract_all(0.0, "relief_handover", {"downed": false}), "completed")
	person = _state.get_merc_dict(merc_uuid)
	assert_false(bool(person.get("wounded", false)), "clean extraction clears wounded")
	# treatment cost clamped to funds
	var funds_before: int = _state.company_funds()
	person = _state.get_merc_dict(merc_uuid)
	person["wounded"] = true
	(_state.roster_dicts()[0] as Dictionary)["wounded"] = true
	assert_true(_state.treat_wounded(merc_uuid))
	assert_eq(_state.company_funds(), funds_before - 15)
	assert_false(bool((_state.roster_dicts()[0] as Dictionary).get("wounded", false)))


func test_retirement_veteran_legend_hall_blocked_and_pensions() -> void:
	var founder_uuid: String = _state.selected_merc_uuid
	# build Legend-Elect progress deterministically on founder
	var founder: Dictionary = (_state.company()["roster"] as Array)[0] as Dictionary
	var record: Dictionary = founder["record"] as Dictionary
	record["extracted"] = 3
	record["hard_extracted"] = 1
	record["contracts"] = 3
	founder["record"] = record
	founder["deeds"] = [
		{"deed_id": "took_strongpoint", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "bombed_dugout", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "hard_extraction", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": true},
	]
	_state.save()
	var person: Dictionary = _state.get_merc_dict(founder_uuid)
	assert_true(DeedsRules.is_legend_eligible(person, RecruitmentRules.rules_catalog()))
	var expected_legend_pension: int = DeedsRules.legend_pension(person, RecruitmentRules.rules_catalog())
	# deployed block
	_state.start_mission(_contract(false))
	var blocked: Dictionary = _state.retire_merc(founder_uuid, false)
	assert_false(bool(blocked.get("ok", true)))
	assert_eq(str(blocked.get("reason", "")), "deployed")
	_state.abort_mission("aborted_pause")
	# ordinary veteran retirement on a fresh volunteer candidate
	var candidate: Dictionary = _state.intake_candidates()[0] as Dictionary
	_state.hire_candidate("intake", 0)
	var vet_result: Dictionary = _state.retire_merc(str(candidate.get("uuid", "")), false)
	assert_true(bool(vet_result.get("ok", false)))
	assert_eq(str(vet_result.get("mode", "")), "veteran")
	assert_eq(int(vet_result.get("pension", 0)), 0)
	assert_eq(_state.veterans().size(), 1)
	# legend retirement
	var before: int = _state.company_funds()
	var legend_result: Dictionary = _state.retire_merc(founder_uuid, true)
	assert_true(bool(legend_result.get("ok", false)))
	assert_eq(str(legend_result.get("mode", "")), "legend")
	assert_eq(int(legend_result.get("pension", 0)), expected_legend_pension)
	assert_eq(_state.hall_of_fame().size(), 1)
	var hall_entry: Dictionary = _state.hall_of_fame()[0] as Dictionary
	assert_eq(str(hall_entry.get("hall_id", "")), "hall-001")
	assert_false(str(hall_entry.get("keepsake", "")).is_empty())
	assert_eq(str(hall_entry.get("retired_side", "")), "british_commonwealth")
	assert_eq(_state.company_funds(), before + expected_legend_pension)
	assert_true(_state.get_merc_dict(founder_uuid).is_empty())


func test_legacy_fixtures_and_benevolent_fund() -> void:
	assert_true(_state.buy_legacy_fixture("oak_cabinet"))
	assert_eq(_state.company_funds(), 80)
	assert_true(_state.legacy_fixtures().has("oak_cabinet"))
	assert_false(_state.buy_legacy_fixture("oak_cabinet"))
	assert_true(_state.donate_to_fund(25))
	assert_eq(_state.benevolent_fund_total(), 25)
	assert_eq(_state.patron_tier(), "Well-Wisher")
	assert_false(_state.donate_to_fund(10))
	assert_false(_state.donate_to_fund(1000))
	assert_eq(_state.company_funds(), 55)


func test_v3_and_legacy_profiles_hard_reset_to_fresh_v4_without_migration() -> void:
	var v3 := {
		"version": 3,
		"profile": {
			"id": "old", "version": 3, "era_pref": "ww1", "roster": [],
			"player_xp": 300, "player_level": 4,
		},
		"deployment_journal": {"entries": [{"event": "extract"}]},
		"settings": {"difficulty": "normal", "sound_enabled": true},
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(v3))
	file.close()
	var backup := FileAccess.open(SAVE_PATH + ".bak.legacy", FileAccess.WRITE)
	backup.store_string(JSON.stringify(v3))
	backup.close()
	var journal := FileAccess.open(JOURNAL_PATH, FileAccess.WRITE)
	journal.store_string(JSON.stringify([{"event": "old"}]))
	journal.close()
	var loaded = GameStateScript.new()
	loaded.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	loaded.load_profile_state()
	assert_eq(int(loaded.profile.get("version", 0)), 4)
	assert_eq(str(loaded.profile.get("schema", "")), "janus-company-v1")
	assert_eq(str(loaded.save_service.last_load_status.get("source", "")), "hard_reset_v4")
	assert_eq(loaded.roster_dicts().size(), 1)
	assert_eq(loaded.intake_candidates().size(), 3)
	assert_eq(loaded.company_funds(), 120)
	assert_false(FileAccess.file_exists(JOURNAL_PATH))
	assert_eq(loaded.save_service.list_backups().size(), 0)
	loaded.free()


func test_shell_tab_requests_accept_only_3_tabs_and_section_panes() -> void:
	_state.request_shell_tab("contracts")
	assert_eq(_state.consume_shell_tab_request("deploy"), "deploy")
	_state.request_shell_tab("section_hiring")
	assert_eq(_state.consume_shell_tab_request("deploy"), "section")
	assert_eq(_state.consume_section_pane_request("roster"), "hiring")
	_state.request_shell_tab("lan")
	assert_eq(_state.consume_shell_tab_request("deploy"), "lan")
	_state.request_shell_tab("multiplayer")
	assert_eq(_state.consume_shell_tab_request("deploy"), "deploy")
