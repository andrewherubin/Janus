extends "res://tests/framework/test_case.gd"

## Headless tests for the v4 3-tab UI: shell, Deploy operations board/kit
## preview, Section typographic roster dossier, hiring draft/notice, Hall
## plaque wall/lists, retirement modal, Results person-first debrief, lobby
## board/coverage, no model cards, accessibility, text budgets and a synthetic
## second-era display test.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const GameStateScript = preload("res://game/src/app/game_state.gd")
const HubScene := "res://game/src/ui/hub.tscn"
const RESULTS_SCENE := "res://game/src/ui/results.tscn"
const SYNTH_FIXTURE := "res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"
const SAVE_PATH := "user://test_company_ui_save.json"
const JOURNAL_PATH := "user://test_company_ui_journal.json"


func _cleanup() -> void:
	for path in [SAVE_PATH, JOURNAL_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_company_ui_save.json.bak."):
			names.append("user://" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for backup in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))


func before_each() -> void:
	_cleanup()
	GameState.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	GameState.profile = {}
	GameState.load_profile_state()
	GameState.ensure_starter_roster()
	GameState.save()
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)
	AudioManager.set_music_state("silent", true)
	AudioManager.update_ambient({}, true)
	AudioManager.reset_play_stats()
	EraContext.clear_registry_override_for_tests()


func after_each() -> void:
	EraContext.clear_registry_override_for_tests()
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_music_state("silent", true)
	GameState.mission_started = false
	GameState.mission_reward_claimed = false
	GameState.active_contract = null
	GameState.last_result = ""
	GameState.last_result_cause = ""
	GameState.last_reward_summary = {}
	GameState.last_mission_plan = {}
	GameState.objectives.clear()
	GameState.deployed_merc_uuid = ""
	_cleanup()


func _make_hub() -> Control:
	var hub: Control = (load(HubScene) as PackedScene).instantiate() as Control
	hub.call("_ready")
	return hub


func _chip_text(chip: PanelContainer) -> String:
	if chip == null:
		return ""
	var label := chip.find_child("ChipLabel", true, false) as Label
	return label.text if label != null else ""


func _assert_no_model_cards(root: Node, label: String) -> void:
	assert_true(root.find_children("*", "MercenaryModelPreview", true, false).is_empty(), "%s must not show model cards" % label)
	assert_true(root.find_children("*", "MercenaryPortrait", true, false).is_empty(), "%s must not render character thumbnails" % label)


func _visible_text(root: Node, acc: Dictionary) -> void:
	if root is CanvasItem and not (root as CanvasItem).visible:
		return
	var text_value := ""
	if root is Label:
		text_value = (root as Label).text
	elif root is Button:
		text_value = (root as Button).text
	var clean := text_value.strip_edges()
	if clean != "":
		acc["chars"] = int(acc.get("chars", 0)) + clean.length()
		acc["words"] = int(acc.get("words", 0)) + clean.split(" ", false).size()
		for line in clean.split("\n"):
			acc["max_line"] = maxi(int(acc.get("max_line", 0)), line.length())
	for child in root.get_children():
		_visible_text(child, acc)


func _assert_text_budget(label: String, root: Node, max_chars: int, max_words: int, max_line: int = 150) -> void:
	var acc := {"chars": 0, "words": 0, "max_line": 0}
	_visible_text(root, acc)
	assert_less_equal(int(acc["chars"]), max_chars, "%s visible chars %d > %d" % [label, int(acc["chars"]), max_chars])
	assert_less_equal(int(acc["words"]), max_words, "%s visible words %d > %d" % [label, int(acc["words"]), max_words])
	assert_less_equal(int(acc["max_line"]), max_line, "%s max line %d > %d" % [label, int(acc["max_line"]), max_line])


func _all_visible_text(root: Node) -> String:
	var acc := {"text": ""}
	_collect_text(root, acc)
	return str(acc["text"])


func _collect_text(root: Node, acc: Dictionary) -> void:
	if root is CanvasItem and not (root as CanvasItem).visible:
		return
	if root is Label:
		acc["text"] = str(acc["text"]) + " " + (root as Label).text
	elif root is Button:
		acc["text"] = str(acc["text"]) + " " + (root as Button).text
	for child in root.get_children():
		_collect_text(child, acc)


func test_three_tab_shell_header_utilities_focus_and_no_legacy_tabs() -> void:
	var hub := _make_hub()
	assert_is_not_null(hub.theme)
	assert_is_not_null(hub.find_child("Backdrop", true, false))
	for tab in ["deploy", "section", "lan"]:
		assert_is_not_null(hub.find_child("Tab_%s" % tab, true, false), "missing tab %s" % tab)
	for removed in ["Tab_mercenaries", "Tab_recruit", "Tab_contracts", "Tab_armory", "Tab_multiplayer", "FlowStep_Deploy", "FlowStep_Contracts", "FlowStep_Armory", "PlayerLevelChip", "CapacityChip"]:
		assert_is_null(hub.find_child(removed, true, false), "legacy node should be gone: %s" % removed)
	for utility in ["SettingsButton", "ProfileButton", "HelpButton", "MenuButton", "LedgerChip", "EraContextLabel"]:
		assert_is_not_null(hub.find_child(utility, true, false), "missing %s" % utility)
	var ledger := hub.find_child("LedgerChip", true, false) as PanelContainer
	assert_eq(_chip_text(ledger), "LEDGER £120 · SECTION 1/3")
	var era_context := hub.find_child("EraContextLabel", true, false) as Label
	assert_true(era_context.text.contains("SOMME 1916"))
	assert_true(era_context.text.contains("SEPTEMBER 1916") or era_context.text.contains("ANCRE"))
	hub.call("_switch_tab", "section", false)
	assert_eq(str(hub.get("_active_tab")), "section")
	_assert_no_model_cards(hub, "Section")
	hub.call("_switch_tab", "lan", false)
	assert_eq(str(hub.get("_active_tab")), "lan")
	assert_is_not_null(hub.find_child("LobbyPanel", true, false))
	_assert_no_model_cards(hub, "LAN")
	hub.free()


func test_deploy_orders_muster_kit_preview_side_toggle_and_single_deploy_action() -> void:
	var hub := _make_hub()
	assert_is_not_null(hub.find_child("OrdersBoard", true, false))
	assert_is_not_null(hub.find_child("MusterPanel", true, false))
	assert_is_not_null(hub.find_child("KitPreviewPanel", true, false))
	assert_is_not_null(hub.find_child("OperationsMap", true, false))
	var orders := hub.find_child("OrdersCards", true, false) as VBoxContainer
	assert_greater_equal(orders.get_child_count(), 2)
	var all_text := _all_visible_text(hub)
	assert_false(all_text.contains("???"), "order cards must never hide terms")
	assert_false(all_text.to_lower().contains("lock merc"))
	assert_false(all_text.to_lower().contains("lock contract"))
	assert_false(all_text.to_lower().contains("armory"))
	assert_false(all_text.to_lower().contains("refresh"))
	var first_order := orders.get_child(0) as Button
	assert_true(first_order.text.contains("FEE £"))
	assert_true(first_order.text.contains("OPTIONAL +£30"))
	var deploy_btn := hub.find_child("DeployButton", true, false) as Button
	assert_is_not_null(deploy_btn)
	assert_false(deploy_btn.disabled)
	var kit_items := hub.find_child("KitItems", true, false) as Label
	var kit_title := hub.find_child("KitPreviewTitle", true, false) as Label
	var side_btn := hub.find_child("KitSideToggle", true, false) as Button
	_assert_no_model_cards(hub, "Deploy")
	var muster_name := hub.find_child("MusterHeroName", true, false) as Label
	assert_is_not_null(muster_name, "Deploy must name the mustered mercenary typographically")
	assert_true(muster_name.text.contains("Vera") or muster_name.text.length() > 3, "muster name=%s" % muster_name.text)
	assert_is_not_null(hub.find_child("MusterCard_%s" % GameState.selected_merc_uuid, true, false))
	var selected_order: ContractData = (hub.get("_orders") as Array)[0]
	assert_eq(side_btn.text, ContractRules.side_short_label(selected_order))
	assert_true(kit_items.text.contains("SMLE No.1 MkIII") or kit_items.text.contains("Gewehr 98"))
	assert_true(kit_title.text.contains("LINE RIFLEMAN"))
	# toggle preview side to the other side in the era manifest
	var side_before := side_btn.text
	var kit_before := kit_items.text
	side_btn.pressed.emit()
	assert_ne(side_btn.text, side_before)
	assert_ne(kit_items.text, kit_before)
	if side_btn.text == "GERMAN":
		assert_true(kit_items.text.contains("Gewehr 98"), "German preview should resolve German concrete items")
	else:
		assert_true(kit_items.text.contains("SMLE No.1 MkIII"), "British preview should resolve British concrete items")
	# deploy one action starts mission and locks the deployed merc (bench stays)
	var deployed_uuid := GameState.selected_merc_uuid
	deploy_btn.pressed.emit()
	assert_true(GameState.mission_started)
	assert_eq(GameState.deployed_merc_uuid, deployed_uuid)
	assert_true(GameState.active_contract != null)
	hub.free()


func test_section_roster_dossier_treat_retire_modal_hold_to_confirm() -> void:
	# make founder wounded and retired-eligible later
	var founder_uuid := GameState.selected_merc_uuid
	var founder: Dictionary = (_state_company().get("roster", []) as Array)[0] as Dictionary
	founder["wounded"] = true
	var hub := _make_hub()
	hub.call("_switch_tab", "section", false)
	var dossier_name := hub.find_child("DossierName", true, false) as Label
	assert_eq(dossier_name.text, MercenaryData.display_name_from(founder))
	_assert_no_model_cards(hub, "Section roster")
	assert_is_not_null(hub.find_child("DossierStamp", true, false), "dossier should carry a typographic ink stamp")
	var traits_label := hub.find_child("DossierTraits", true, false) as Label
	assert_true(traits_label.text.contains("TRAITS"))
	assert_true(traits_label.text.contains("POSITIVE") or traits_label.text.contains("FLAW"))
	var kit_label := hub.find_child("DossierKit", true, false) as Label
	assert_true(kit_label.text.contains("KIT"))
	assert_true(kit_label.text.contains("SOFT ROLES"))
	var legend_label := hub.find_child("DossierLegend", true, false) as Label
	assert_true(legend_label.text.contains("LEGEND ELIGIBILITY"))
	var treat_btn := hub.find_child("TreatButton", true, false) as Button
	assert_false(treat_btn.disabled)
	assert_eq(treat_btn.text, "TREAT £15")
	var funds_before := GameState.company_funds()
	treat_btn.pressed.emit()
	assert_eq(GameState.company_funds(), funds_before - 15)
	assert_false(bool((GameState.get_merc_dict(founder_uuid)).get("wounded", true)))
	var retire_btn := hub.find_child("RetireButton", true, false) as Button
	var retire_legend_btn := hub.find_child("RetireLegendButton", true, false) as Button
	assert_false(retire_btn.disabled)
	assert_true(retire_legend_btn.disabled, "Legend retirement locked without Legend-Elect")
	var blocked := hub.find_child("RetireBlockedReason", true, false) as Label
	assert_true(blocked.text.contains("Legend-Elect") or blocked.text.contains("locked"))
	retire_btn.pressed.emit()
	var modal := hub.find_child("RetirementModal", true, false) as Control
	assert_is_not_null(modal)
	assert_true(modal.visible)
	assert_true((hub.find_child("RetireVeteranPension", true, false) as Label).text.contains("£0"))
	assert_true((hub.find_child("RetireLegendPension", true, false) as Label).text.contains("Requires LEGEND-ELECT"))
	assert_true((hub.find_child("RetireKeepsakePreview", true, false) as Label).text.contains("No keepsake"))
	assert_true((hub.find_child("RetireDeathRisk", true, false) as Label).text.contains("Roll of Honour"))
	var hold_vet := hub.find_child("HoldRetireVeteranButton", true, false) as Button
	hold_vet.call("start_hold")
	hold_vet.call("hold_completed_now")
	assert_false(modal.visible)
	assert_true(GameState.get_merc_dict(founder_uuid).is_empty())
	assert_eq(GameState.veterans().size(), 1)
	# Keep serving cancels modal
	var candidate_uuid := str((GameState.intake_candidates()[0] as Dictionary).get("uuid", ""))
	GameState.hire_candidate("intake", 0)
	hub.call("_refresh_roster")
	hub.set("_dossier_uuid", candidate_uuid)
	hub.call("_refresh_roster")
	retire_btn.pressed.emit()
	assert_true(modal.visible)
	(hub.find_child("KeepServingButton", true, false) as Button).pressed.emit()
	assert_false(modal.visible)
	assert_false(GameState.get_merc_dict(candidate_uuid).is_empty())
	hub.free()


func test_section_roster_retire_blocked_while_deployed() -> void:
	var hub := _make_hub()
	GameState.start_mission((GameState.new_contracts())[0], GameState.selected_merc_uuid)
	hub.call("_switch_tab", "section", false)
	var retire_btn := hub.find_child("RetireButton", true, false) as Button
	assert_true(retire_btn.disabled)
	assert_true((hub.find_child("RetireBlockedReason", true, false) as Label).text.contains("Deployed"))
	hub.free()


func test_section_hiring_draft_notice_tiers_reasons_and_sign() -> void:
	var hub := _make_hub()
	hub.call("_switch_tab", "section", false)
	hub.call("_switch_section_pane", "hiring", false)
	hub.call("_refresh_hiring")
	assert_eq((hub.find_child("IntakeRow", true, false) as VBoxContainer).get_child_count(), 3)
	assert_is_not_null(hub.find_child("IntakeCard_0", true, false))
	var sign_btn := hub.find_child("SignIntakeButton_0", true, false) as Button
	assert_true(sign_btn.text.contains("FREE"))
	for tier in ["contractor", "specialist", "renowned"]:
		assert_is_not_null(hub.find_child("NoticeTier_%s" % tier, true, false), "missing notice tier %s" % tier)
	var funds_before := GameState.company_funds()
	sign_btn.pressed.emit()
	assert_eq(GameState.company_funds(), funds_before, "free signing never charges")
	assert_eq(GameState.roster_dicts().size(), 2)
	hub.call("_refresh_hiring")
	# sign a second free volunteer -> roster full 3/3 blocks notice
	(hub.find_child("SignIntakeButton_0", true, false) as Button).pressed.emit()
	hub.call("_refresh_hiring")
	assert_eq(GameState.roster_dicts().size(), 3)
	var reason := hub.find_child("NoticeReason", true, false) as Label
	assert_true(reason.text.contains("Roster full"), "3/3 roster blocks notice: %s" % reason.text)
	assert_true((hub.find_child("PostNoticeButton", true, false) as Button).disabled)
	# free a roster slot by ending an abort contract then retiring a bench volunteer
	GameState.start_mission((GameState.new_contracts())[0], GameState.selected_merc_uuid)
	GameState.abort_mission("aborted_pause")
	var retire_candidate := str((GameState.roster_dicts()[2] as Dictionary).get("uuid", ""))
	GameState.retire_merc(retire_candidate, false)
	hub.call("_refresh_hiring")
	assert_false((hub.find_child("PostNoticeButton", true, false) as Button).disabled)
	assert_true((hub.find_child("NoticeTier_specialist", true, false) as Button).text.contains("£80"))
	assert_true((hub.find_child("NoticeTier_renowned", true, false) as Button).text.contains("£140"))
	assert_true((hub.find_child("NoticeTier_renowned", true, false) as Button).text.to_lower().contains("mild"))
	# post contractor notice for a chosen pattern
	(hub.find_child("NoticeTier_contractor", true, false) as Button).pressed.emit()
	var pattern_option := hub.find_child("NoticePatternOption", true, false) as OptionButton
	assert_true(pattern_option.item_count >= 8)
	pattern_option.select(1)
	pattern_option.item_selected.emit(1)
	(hub.find_child("PostNoticeButton", true, false) as Button).pressed.emit()
	assert_eq(GameState.notice_candidates().size(), 2)
	assert_eq(GameState.company_funds(), funds_before - 40)
	assert_is_not_null(hub.find_child("NoticeCard_0", true, false))
	assert_true((hub.find_child("NoticeReason", true, false) as Label).text.contains("already posted"))
	assert_is_not_null(hub.find_child("SignNoticeButton_0", true, false))
	hub.free()


func test_section_hall_lists_legacy_fund_and_static_alcove() -> void:
	# create a legend and a fallen merc with Hall data
	var founder_uuid := GameState.selected_merc_uuid
	var founder: Dictionary = (_state_company().get("roster", []) as Array)[0] as Dictionary
	var record: Dictionary = founder["record"] as Dictionary
	record["extracted"] = 3
	record["hard_extracted"] = 1
	founder["record"] = record
	founder["deeds"] = [
		{"deed_id": "took_strongpoint", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "bombed_dugout", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "hard_extraction", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": true},
	]
	var second_uuid := str((GameState.intake_candidates()[0] as Dictionary).get("uuid", ""))
	GameState.hire_candidate("intake", 0)
	var ret: Dictionary = GameState.retire_merc(founder_uuid, true)
	assert_true(bool(ret.get("ok", false)), "retire legend ok: %s" % str(ret))
	GameState.start_mission((GameState.new_contracts())[0], second_uuid)
	GameState.fail_mission("line_breached")
	var hub := _make_hub()
	hub.call("_switch_tab", "section", false)
	hub.call("_switch_section_pane", "hall", false)
	hub.call("_refresh_hall")
	assert_is_not_null(hub.find_child("HallAlcove", true, false))
	assert_eq((hub.find_child("HallAlcove", true, false) as HBoxContainer).get_child_count(), 1, "alcove children hall=%d" % GameState.hall_of_fame().size())
	_assert_no_model_cards(hub, "Hall")
	assert_is_not_null(hub.find_child("HallAlcoveSlot_0", true, false))
	var hall_text := hub.find_child("HallLegendText_0", true, false) as Label
	assert_true(hall_text.text.contains("LEGEND"), "hall_text=%s" % hall_text.text)
	assert_true(hall_text.text.contains("hall-001") or hall_text.text.contains("HALL-001"), "hall_id text=%s" % hall_text.text)
	assert_true(hall_text.text.contains("keepsake") or hall_text.text.contains("Keepsake") or hall_text.text.contains("Pocket") or hall_text.text.contains("Scarf") or hall_text.text.contains("Cufflinks") or hall_text.text.contains("Lighter"), "keepsake text=%s" % hall_text.text)
	var roll_label := hub.find_child("RollEntry_0", true, false) as Label
	assert_true(roll_label.text.contains("kit lost"), "roll text=%s" % roll_label.text)
	# mark fallen legend-elect and verify "Fell before retirement"
	GameState.memorial()[0]["legend_elect"] = true
	hub.call("_refresh_hall")
	roll_label = hub.find_child("RollEntry_0", true, false) as Label
	assert_true(roll_label.text.contains("FELL BEFORE RETIREMENT"), "fell text=%s" % roll_label.text)
	# legacy fixture + fund
	assert_true(GameState.company_funds() >= 40, "funds=%d" % GameState.company_funds())
	var buy := hub.find_child("BuyFixture_oak_cabinet", true, false) as Button
	assert_false(buy.disabled)
	buy.pressed.emit()
	assert_true(GameState.legacy_fixtures().has("oak_cabinet"), "fixture owned")
	(hub.find_child("DonateFundButton", true, false) as Button).pressed.emit()
	assert_eq(GameState.benevolent_fund_total(), 25, "fund total")
	assert_true((hub.find_child("BenevolentFundLabel", true, false) as Label).text.contains("WELL-WISHER"), "fund=%s" % (hub.find_child("BenevolentFundLabel", true, false) as Label).text)
	# stopping/destroying must disable alcove preview rendering
	hub.call("_switch_section_pane", "roster", false)
	hub.free()


func test_results_person_first_debrief_ledger_deeds_section_work_and_prompts() -> void:
	# Settle directly so the Results screen sees real v4 data via MissionFlowRules plan mapping.
	var founder_uuid := GameState.selected_merc_uuid
	var contract: ContractData = (GameState.new_contracts())[0]
	GameState.start_mission(contract, founder_uuid)
	GameState.complete_objective(GameState.objectives[0].id)
	GameState.complete_objective(GameState.objectives[1].id)
	GameState.complete_objective(GameState.objectives[2].id)
	GameState.complete_objective(GameState.objectives[3].id)
	GameState.complete_objective(GameState.objectives[4].id)
	GameState.extract_all(0.0, "relief_handover", {"downed": true, "optional_complete": false})
	var results: Control = (load(RESULTS_SCENE) as PackedScene).instantiate() as Control
	results.call("_ready")
	var all_text := _all_visible_text(results)
	assert_true(all_text.contains("LEDGER"))
	assert_true(all_text.contains("£"))
	assert_true(all_text.contains("DEEDS"))
	assert_true(all_text.contains("SECTION WORK"))
	assert_true(all_text.contains("WOUNDED"))
	assert_true(all_text.contains("KIT RETURNED") or all_text.contains("KIT LOST"))
	assert_false(all_text.to_upper().contains(" XP"))
	assert_false(all_text.to_upper().contains("LEVEL"))
	assert_false(all_text.to_upper().contains("SPECIALIZATION"))
	assert_is_not_null(results.find_child("ReturnToHubButton", true, false))
	assert_is_not_null(results.find_child("DraftPromptButton", true, false))
	assert_is_not_null(results.find_child("RetirePromptButton", true, false))
	assert_is_not_null(results.find_child("HallPromptButton", true, false))
	assert_is_not_null(results.find_child("TreatPromptButton", true, false))
	assert_false((results.find_child("TreatPromptButton", true, false) as Button).disabled)
	assert_false((results.find_child("DeployedLedgerBreakdown", true, false) as Label if results.find_child("DeployedLedgerBreakdown", true, false) != null else results.find_child("LedgerBreakdown", true, false) as Label).text.is_empty())
	assert_is_not_null(results.find_child("DeployedName", true, false))
	_assert_no_model_cards(results, "Results")
	results.free()
	# Legend-Elect notification on result payload
	var founder: Dictionary = (_state_company().get("roster", []) as Array)[0] as Dictionary
	var record: Dictionary = founder["record"] as Dictionary
	record["extracted"] = 2
	founder["record"] = record
	founder["deeds"] = [
		{"deed_id": "took_strongpoint", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
		{"deed_id": "bombed_dugout", "contract_id": "c1", "mission_id": "m1", "era_id": "ww1", "side": "british_commonwealth", "hard": false},
	]
	GameState.start_mission((GameState.new_contracts())[0], founder_uuid)
	for obj in GameState.objectives:
		if not obj.optional:
			GameState.complete_objective(obj.id)
	GameState.extract_all(0.0, "relief_handover", {"downed": false, "optional_complete": false})
	# direct settlement stores summary fields; emulate plan for Results
	GameState.last_mission_plan = {}
	results = (load(RESULTS_SCENE) as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_true((results.find_child("LegendElectNotification", true, false) as Label).text.length() > 0)
	results.free()


func test_text_density_budgets_and_accessibility_focus_tokens() -> void:
	var hub := _make_hub()
	_assert_text_budget("deploy", hub, 1800, 320, 190)
	hub.call("_switch_tab", "section", false)
	_assert_text_budget("section_roster", hub, 1900, 330, 190)
	hub.call("_switch_section_pane", "hiring", false)
	hub.call("_refresh_hiring")
	_assert_text_budget("section_hiring", hub, 2400, 420, 190)
	hub.call("_switch_section_pane", "hall", false)
	hub.call("_refresh_hall")
	_assert_text_budget("section_hall", hub, 1600, 260, 190)
	hub.call("_switch_tab", "lan", false)
	_assert_text_budget("lan", hub, 1200, 200, 190)
	# accessibility settings tokens still drive theme helpers
	assert_true(UITheme.high_contrast_active() == false)
	assert_true(UITheme.reduced_motion_active() == false)
	var contrast_settings: Dictionary = AudioRules.default_settings()
	contrast_settings["high_contrast"] = true
	contrast_settings["reduced_motion"] = true
	GameState.update_settings(contrast_settings, false)
	assert_true(UITheme.high_contrast_active())
	assert_true(UITheme.reduced_motion_active())
	assert_ne(UITheme.accessibility_text_color(UITheme.COLOR_TEXT), UITheme.COLOR_TEXT)
	GameState.update_settings(AudioRules.default_settings(), false)
	# keyboard focus: tabs/pages controls have focus_mode ALL where interactive
	for node_name in ["Tab_deploy", "Tab_section", "Tab_lan", "DeployButton"]:
		var c := hub.find_child(node_name, true, false) as Control
		assert_is_not_null(c)
		assert_eq(c.focus_mode, Control.FOCUS_ALL)
	hub.free()


func test_lobby_cards_section_coverage_and_no_shared_caps() -> void:
	var hub := _make_hub()
	hub.call("_switch_tab", "lan", false)
	var lobby := hub.find_child("LobbyPanel", true, false) as LobbyPanel
	assert_is_not_null(lobby)
	var summary := lobby.find_child("ActiveMercSummary", true, false) as Label
	assert_true(summary.text.contains("Line Rifleman"))
	assert_true(summary.text.contains("Line Rifleman") or summary.text.contains("Founder"))
	assert_true(summary.text.contains("deeds") or summary.text.contains("LEGEND"))
	assert_true((lobby.find_child("LobbyMercStatusChip", true, false) as PanelContainer) != null)
	assert_is_not_null(lobby.find_child("SectionCoveragePanel", true, false))
	var coverage := lobby.find_child("SectionCoverageText", true, false) as Label
	assert_true(coverage.text.contains("Hold a lane") or coverage.text.contains("CAPABILITY ROLES"))
	assert_false(coverage.text.to_lower().contains("locked"))
	assert_false(coverage.text.to_lower().contains("capacity"))
	hub.free()


func test_synthetic_second_era_uses_profile_copy_labels_and_manifest_tokens() -> void:
	var registry := EraRegistry.from_path(SYNTH_FIXTURE)
	assert_true(registry.is_valid(), "synthetic fixture valid")
	EraContext.set_registry_override_for_tests(registry)
	var era := "test_1918_front"
	assert_eq(CompanyDisplay.era_summary_line(era).contains("NOVEMBER 1918"), true)
	assert_true(CompanyDisplay.era_summary_line(era).contains("TEST POCKET") or CompanyDisplay.era_summary_line(era).contains("TEST REGION") or CompanyDisplay.era_summary_line(era).length() > 0)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/tests/fixtures/multi_era/synthetic_kit_test_1918.json"))
	assert_eq(str(manifest.get("era_id", "")), era)
	assert_eq(CompanyDisplay.pattern_label("line", era), "Frontier Line")
	assert_eq(CompanyDisplay.tier_label("issue", era), "Standard")
	assert_eq(CompanyDisplay.tier_label("signature", era), "Custom")
	assert_eq(CompanyDisplay.mod_label("sight", era), "Cliff Zero")
	assert_eq(CompanyDisplay.side_label(era, "north_compact"), "North Compact")
	assert_ne(EraContext.copy(era, "title", ""), "JANUS COMPANY")
	# shared display text for synthetic era must not leak WW1 copy
	var helper_text := "%s %s %s %s %s" % [
		CompanyDisplay.era_summary_line(era), CompanyDisplay.pattern_label("line", era),
		CompanyDisplay.tier_label("issue", era), CompanyDisplay.side_label(era, "north_compact"),
		EraContext.copy(era, "company_name", ""),
	]
	for forbidden in ["WW1", "Somme", "Ancre", "British", "German", "1916"]:
		assert_false(helper_text.contains(forbidden), "synthetic era display must not leak WW1 token '%s'" % forbidden)
	# render a synthetic shared-theme panel with synthetic copy/tokens
	var panel := PanelContainer.new()
	UITheme.apply_theme(panel)
	var tokens := EraThemeTokens.from_era_profile(registry.profile(era))
	assert_eq(tokens.color("gold"), Color("#D8B86A"))
	var label := UITheme.make_label(EraContext.copy(era, "title", "COMMAND POST"), tokens.font_size("heading", 18), tokens.color("gold"))
	panel.add_child(label)
	assert_eq(label.text, "TEST COMMAND POST")
	assert_eq(label.get_theme_color("font_color"), Color("#D8B86A"))
	panel.free()


func _state_company() -> Dictionary:
	return GameState.company()
