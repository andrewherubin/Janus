extends "res://tests/framework/test_case.gd"

## Headless tests for the simplified v4 company UI: 3-tab shell with
## MERCENARIES label, visual-first compact entries + expanded 3D showroom
## dossiers (high-quality embedded showroom contract, no old flat cards),
## progressive disclosure (kit drawer, ledger modal, hiring free/notice modes,
## Hall section tabs, collapsible LAN coverage), actions/state, accessibility,
## text budgets and synthetic-era tokens.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const HubScene := "res://game/src/ui/hub.tscn"
const RESULTS_SCENE := "res://game/src/ui/results.tscn"
const SYNTH_FIXTURE := "res://game/tests/fixtures/multi_era/synthetic_era_profiles.json"
const SAVE_PATH := "user://test_company_ui_save.json"
const JOURNAL_PATH := "user://test_company_ui_journal.json"
const WOODEN_SAVE_PATH := "user://test_company_ui_wooden_save.json"
const WOODEN_JOURNAL_PATH := "user://test_company_ui_wooden_journal.json"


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


func _assert_no_old_model_widgets(root: Node, label: String) -> void:
	assert_true(root.find_children("*", "MercenaryModelPreview", true, false).is_empty(), "%s must not use old MercenaryModelPreview cards" % label)
	assert_true(root.find_children("*", "MercenaryPortrait", true, false).is_empty(), "%s must not use old 2D portraits" % label)


func _assert_showroom(root: Node, node_name: String, label: String, expected_faction: String = "", min_viewport_height: int = 900) -> void:
	_assert_no_old_model_widgets(root, label)
	var show = root.find_child(node_name, true, false)
	assert_is_not_null(show, "%s showroom missing: %s" % [label, node_name])
	if show == null:
		return
	assert_true(show.has_method("get_viewport_node"), "%s is not a MercenaryShowroom3D" % node_name)
	if not show.has_method("get_viewport_node"):
		return
	assert_true(bool(show.call("is_using_ww1_rig")), "%s must use the real rigged WW1 GLB" % label)
	assert_eq(int(show.call("get_character_lod")), 0, "%s must render LOD0" % label)
	var path := str(show.call("get_character_asset_path"))
	assert_true(path.begins_with("res://game/assets/eras/ww1/characters/"), "%s character asset path %s" % [label, path])
	assert_true(path.ends_with("_lod0.glb"), "%s must use LOD0 file %s" % [label, path])
	if expected_faction != "":
		assert_eq(str(show.call("get_character_faction")), expected_faction, "%s side/faction" % label)
	var vp: Variant = show.call("get_viewport_node")
	assert_true(vp is SubViewport, "%s viewport missing" % label)
	if vp is SubViewport:
		var sv := vp as SubViewport
		assert_eq(sv.msaa_3d, Viewport.MSAA_4X, "%s MSAA 4x" % label)
		assert_eq(sv.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA, "%s FXAA" % label)
		assert_true(sv.use_debanding, "%s debanding" % label)
		assert_true(sv.transparent_bg, "%s transparent showroom" % label)
		assert_greater_equal(int((show.call("get_render_target_size") as Vector2i).y), min_viewport_height, "%s high-res viewport target %s" % [label, str(show.call("get_render_target_size"))])
	var cont: Variant = show.call("get_container")
	if cont is SubViewportContainer:
		assert_true((cont as SubViewportContainer).stretch, "%s viewport container stretch" % label)
		assert_eq((cont as SubViewportContainer).texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, "%s anisotropic filter" % label)
	assert_is_not_null(show.call("get_weapon_node"), "%s weapon node" % label)
	assert_true(["smle_no1_mk3", "gewehr_98"].has(str(show.call("get_weapon_id"))), "%s side weapon %s" % [label, str(show.call("get_weapon_id"))])
	assert_is_not_null(show.call("get_world_environment"), "%s environment" % label)
	assert_greater_equal((show.call("get_light_nodes") as Array).size(), 4, "%s light rig" % label)


func test_three_tab_shell_header_utilities_focus_and_no_legacy_tabs() -> void:
	var hub := _make_hub()
	assert_is_not_null(hub.theme)
	assert_is_not_null(hub.find_child("Backdrop", true, false))
	for tab in ["deploy", "section", "lan"]:
		assert_is_not_null(hub.find_child("Tab_%s" % tab, true, false), "missing tab %s" % tab)
	assert_eq((hub.find_child("Tab_section", true, false) as Button).text, "MERCENARIES")
	for removed in ["Tab_recruit", "Tab_contracts", "Tab_armory", "Tab_multiplayer", "FlowStep_Deploy", "FlowStep_Contracts", "FlowStep_Armory", "PlayerLevelChip", "CapacityChip"]:
		assert_is_null(hub.find_child(removed, true, false), "legacy node should be gone: %s" % removed)
	for utility in ["SettingsButton", "ProfileButton", "HelpButton", "MenuButton", "LedgerChip", "EraContextLabel"]:
		assert_is_not_null(hub.find_child(utility, true, false), "missing %s" % utility)
	var ledger := hub.find_child("LedgerChip", true, false) as PanelContainer
	assert_eq(_chip_text(ledger), "LEDGER £120 · MERCENARIES 1/3")
	var era_context := hub.find_child("EraContextLabel", true, false) as Label
	assert_true(era_context.text.contains("SOMME 1916"))
	assert_true(era_context.text.contains("SEPTEMBER 1916") or era_context.text.contains("ANCRE"))
	hub.call("_switch_tab", "section", false)
	assert_eq(str(hub.get("_active_tab")), "section")
	hub.call("_switch_tab", "lan", false)
	assert_eq(str(hub.get("_active_tab")), "lan")
	assert_is_not_null(hub.find_child("LobbyPanel", true, false))
	_assert_no_old_model_widgets(hub, "LAN")
	hub.free()


func test_deploy_visual_muster_showroom_kit_drawer_side_toggle_and_single_action() -> void:
	var hub := _make_hub()
	assert_is_not_null(hub.find_child("OrdersBoard", true, false))
	assert_is_not_null(hub.find_child("MusterPanel", true, false))
	assert_is_not_null(hub.find_child("OperationsMap", true, false))
	var orders := hub.find_child("OrdersCards", true, false) as VBoxContainer
	assert_greater_equal(orders.get_child_count(), 2)
	var all_text := _all_visible_text(hub)
	assert_false(all_text.contains("???"), "order rows must never hide terms")
	assert_false(all_text.to_lower().contains("lock merc"))
	assert_false(all_text.to_lower().contains("lock contract"))
	assert_false(all_text.to_lower().contains("armory"))
	assert_false(all_text.to_lower().contains("refresh"))
	var first_order := orders.get_child(0) as Button
	assert_true(first_order.text.contains("FEE £"))
	assert_true(first_order.text.contains("OPTIONAL +£30"))
	var selected_order: ContractData = (hub.get("_orders") as Array)[0]
	var expected_faction := WW1CharacterLibrary.faction_for_side(selected_order.player_side)
	_assert_showroom(hub, "DeployMercShowroom", "Deploy", expected_faction, 900)
	var deploy_btn := hub.find_child("DeployButton", true, false) as Button
	assert_is_not_null(deploy_btn)
	assert_false(deploy_btn.disabled)
	var muster_name := hub.find_child("MusterHeroName", true, false) as Label
	assert_is_not_null(muster_name)
	assert_true(muster_name.text.length() > 3, "muster name=%s" % muster_name.text)
	var muster_uuid := str(hub.get("_muster_uuid"))
	assert_true(muster_uuid != "", "deploy must auto-select a mercenary for the muster")
	var selected_card := hub.find_child("MusterCard_%s" % muster_uuid, true, false) as Button
	assert_is_not_null(selected_card)
	# Compact entries expose a quick hover/focus summary.
	var quick := hub.find_child("MusterQuickInfo", true, false) as Label
	selected_card.focus_entered.emit()
	assert_true(quick.text.contains(MercenaryData.display_name_from(GameState.get_merc_dict(muster_uuid))), "hover/focus summary: %s" % quick.text)
	# Kit details are collapsed by default and expand on demand.
	var drawer := hub.find_child("KitDrawerLayer", true, false) as Control
	assert_is_not_null(drawer)
	assert_false(drawer.visible, "kit details must start collapsed")
	var kit_items := hub.find_child("KitItems", true, false) as Label
	var kit_title := hub.find_child("KitPreviewTitle", true, false) as Label
	var side_btn := hub.find_child("KitSideToggle", true, false) as Button
	_assert_no_old_model_widgets(hub, "Deploy")
	assert_eq(side_btn.text, ContractRules.side_short_label(selected_order))
	assert_true(kit_items.text.contains("SMLE No.1 MkIII") or kit_items.text.contains("Gewehr 98"))
	assert_true(kit_title.text.contains("LINE RIFLEMAN"))
	(hub.find_child("KitDetailsToggle", true, false) as Button).pressed.emit()
	assert_true(drawer.visible, "kit drawer should open from toggle")
	(hub.find_child("CloseKitDrawer", true, false) as Button).pressed.emit()
	assert_false(drawer.visible)
	# Toggle preview side to the other side in the era manifest.
	var side_before := side_btn.text
	var kit_before := kit_items.text
	side_btn.pressed.emit()
	assert_ne(side_btn.text, side_before)
	assert_ne(kit_items.text, kit_before)
	assert_ne(WW1CharacterLibrary.faction_for_side(selected_order.player_side), "")
	if side_btn.text == "GERMAN":
		assert_true(kit_items.text.contains("Gewehr 98"))
		_assert_showroom(hub, "DeployMercShowroom", "Deploy German", "german", 900)
	else:
		assert_true(kit_items.text.contains("SMLE No.1 MkIII"))
		_assert_showroom(hub, "DeployMercShowroom", "Deploy British", "british", 900)
	# Deploy one action starts mission and locks the deployed merc.
	var deployed_uuid := muster_uuid
	deploy_btn.pressed.emit()
	assert_true(GameState.mission_started)
	assert_eq(GameState.deployed_merc_uuid, deployed_uuid)
	assert_true(GameState.active_contract != null)
	hub.free()


func test_mercenaries_roster_visual_entries_expand_dossier_ledger_treat_retire_modal() -> void:
	# Add a second mercenary so compact list selection/expansion can be exercised.
	var founder_uuid := str(((_state_company().get("roster", []) as Array)[0] as Dictionary).get("uuid", ""))
	var hired: Variant = GameState.hire_candidate("intake", 0)
	assert_true(hired is Dictionary)
	var second_uuid := str((hired as Dictionary).get("uuid", ""))
	var founder: Dictionary = GameState.get_merc_dict(founder_uuid)
	founder["wounded"] = true
	var hub := _make_hub()
	hub.call("_switch_tab", "section", false)
	# Compact visual entries are present; only the selected mercenary is expanded.
	var bays := hub.find_child("RosterBaysRow", true, false) as VBoxContainer
	assert_greater_equal(bays.get_child_count(), 2)
	var first_entry := hub.find_child("RosterBay_%s" % founder_uuid, true, false) as Button
	var second_entry := hub.find_child("RosterBay_%s" % second_uuid, true, false) as Button
	assert_is_not_null(first_entry)
	assert_is_not_null(second_entry)
	assert_true(bays.get_child(0) is Button)
	# Default compact entry has only a bust showroom (not stretched to low-res hero size).
	var entry_bust = first_entry.find_child("EntryShowroom", true, false)
	assert_is_not_null(entry_bust)
	assert_eq(str(entry_bust.call("get_framing_name")), "bust")
	assert_greater_equal(int((entry_bust.call("get_render_target_size") as Vector2i).y), 480)
	# Hover/focus updates quick summary.
	var quick := hub.find_child("RosterQuickInfo", true, false) as Label
	second_entry.focus_entered.emit()
	assert_true(quick.text.contains(MercenaryData.display_name_from(GameState.get_merc_dict(second_uuid))), "quick=%s" % quick.text)
	# Click expands selected dossier + hero showroom.
	var dossier_name := hub.find_child("DossierName", true, false) as Label
	assert_eq(dossier_name.text, MercenaryData.display_name_from(founder))
	second_entry.pressed.emit()
	assert_eq(dossier_name.text, MercenaryData.display_name_from(GameState.get_merc_dict(second_uuid)))
	first_entry.pressed.emit()
	assert_eq(dossier_name.text, MercenaryData.display_name_from(founder))
	var expected_side := str(hub.get("_dossier_side"))
	_assert_showroom(hub, "DossierShowroom", "Roster dossier", WW1CharacterLibrary.faction_for_side(expected_side), 900)
	assert_is_not_null(hub.find_child("DossierStamp", true, false), "dossier should carry an ink stamp")
	var traits_label := hub.find_child("DossierTraits", true, false) as Label
	assert_true(traits_label.text.contains("TRAITS"))
	assert_true(traits_label.text.contains("POSITIVE") or traits_label.text.contains("FLAW") or traits_label.text.contains("MILD"))
	var kit_label := hub.find_child("DossierKit", true, false) as Label
	assert_true(kit_label.text.contains("KIT"))
	assert_true(kit_label.text.contains("SOFT ROLES"))
	var legend_label := hub.find_child("DossierLegend", true, false) as Label
	assert_true(legend_label.text.contains("LEGEND ELIGIBILITY"))
	# Ledger/journal is behind a toggle, not a competing side column by default.
	var ledger_modal := hub.find_child("LedgerModal", true, false) as Control
	assert_is_not_null(ledger_modal)
	assert_false(ledger_modal.visible)
	(hub.find_child("CompanyLedgerButton", true, false) as Button).pressed.emit()
	assert_true(ledger_modal.visible)
	assert_is_not_null(hub.find_child("LedgerList", true, false))
	assert_is_not_null(hub.find_child("JournalList", true, false))
	(hub.find_child("CloseLedgerButton", true, false) as Button).pressed.emit()
	assert_false(ledger_modal.visible)
	# Treatment and retirement actions.
	var treat_btn := hub.find_child("TreatButton", true, false) as Button
	assert_false(treat_btn.disabled)
	assert_eq(treat_btn.text, "TREAT £15")
	var funds_before := GameState.company_funds()
	treat_btn.pressed.emit()
	assert_eq(GameState.company_funds(), funds_before - 15)
	assert_false(bool(GameState.get_merc_dict(founder_uuid).get("wounded", true)))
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
	# Keep serving cancels modal on remaining mercenary.
	hub.call("_refresh_roster")
	var candidate_uuid := str((GameState.roster_dicts()[0] as Dictionary).get("uuid", ""))
	hub.set("_dossier_uuid", candidate_uuid)
	hub.call("_refresh_roster")
	retire_btn.pressed.emit()
	assert_true(modal.visible)
	(hub.find_child("KeepServingButton", true, false) as Button).pressed.emit()
	assert_false(modal.visible)
	assert_false(GameState.get_merc_dict(candidate_uuid).is_empty())
	hub.free()


func test_mercenaries_roster_retire_blocked_while_deployed() -> void:
	var hub := _make_hub()
	var founder_uuid := str(((_state_company().get("roster", []) as Array)[0] as Dictionary).get("uuid", ""))
	GameState.start_mission((GameState.new_contracts())[0], founder_uuid)
	hub.call("_switch_tab", "section", false)
	var retire_btn := hub.find_child("RetireButton", true, false) as Button
	assert_true(retire_btn.disabled)
	assert_true((hub.find_child("RetireBlockedReason", true, false) as Label).text.contains("Deployed"))
	hub.free()


func test_hiring_free_mode_notice_toggle_visual_candidates_and_sign() -> void:
	var hub := _make_hub()
	hub.call("_switch_tab", "section", false)
	hub.call("_switch_section_pane", "hiring", true)
	# Default: free mode only (notice board hidden behind toggle, no side-by-side boards).
	assert_eq(str(hub.get("_hiring_mode")), "free")
	var free_panel := hub.find_child("HiringFreePanel", true, false) as Control
	var notice_panel := hub.find_child("NoticeModePanel", true, false) as Control
	assert_true(free_panel.visible)
	assert_false(notice_panel.visible)
	assert_eq((hub.find_child("IntakeRow", true, false) as VBoxContainer).get_child_count(), 3)
	assert_is_not_null(hub.find_child("IntakeCard_0", true, false))
	_assert_showroom(hub, "HiringCandidateShowroom", "Hiring", "", 900)
	var quick := hub.find_child("HiringQuickInfo", true, false) as Label
	var card1 := hub.find_child("IntakeCard_1", true, false) as Button
	var intake := GameState.intake_candidates()
	card1.focus_entered.emit()
	assert_true(quick.text.contains(MercenaryData.display_name_from(intake[1] as Dictionary)), "quick=%s" % quick.text)
	card1.pressed.emit()
	var detail_name := hub.find_child("CandidateDetailName", true, false) as Label
	assert_eq(detail_name.text, MercenaryData.display_name_from(intake[1] as Dictionary))
	var sign_btn := hub.find_child("SignIntakeButton_0", true, false) as Button
	assert_true(sign_btn.text.contains("FREE"))
	var funds_before := GameState.company_funds()
	sign_btn.pressed.emit()
	assert_eq(GameState.company_funds(), funds_before, "free signing never charges")
	assert_eq(GameState.roster_dicts().size(), 2)
	hub.call("_refresh_hiring")
	(hub.find_child("SignIntakeButton_0", true, false) as Button).pressed.emit()
	hub.call("_refresh_hiring")
	assert_eq(GameState.roster_dicts().size(), 3)
	# Switch to notice mode via clear mode toggle.
	(hub.find_child("HiringModeNoticeButton", true, false) as Button).pressed.emit()
	assert_true(notice_panel.visible)
	assert_false(free_panel.visible)
	_assert_no_old_model_widgets(hub, "Hiring notice")
	for tier in ["contractor", "specialist", "renowned"]:
		assert_is_not_null(hub.find_child("NoticeTier_%s" % tier, true, false), "missing notice tier %s" % tier)
	assert_true((hub.find_child("NoticeTier_specialist", true, false) as Button).text.contains("£80"))
	assert_true((hub.find_child("NoticeTier_renowned", true, false) as Button).text.contains("£140"))
	assert_true((hub.find_child("NoticeTier_renowned", true, false) as Button).text.to_lower().contains("mild"))
	var reason := hub.find_child("NoticeReason", true, false) as Label
	assert_true(reason.text.contains("Roster full"), "3/3 roster blocks notice: %s" % reason.text)
	assert_true((hub.find_child("PostNoticeButton", true, false) as Button).disabled)
	# Free a roster slot, then post a notice and sign a notice candidate.
	var roster_first := str((GameState.roster_dicts()[0] as Dictionary).get("uuid", ""))
	GameState.start_mission((GameState.new_contracts())[0], roster_first)
	GameState.abort_mission("aborted_pause")
	var retire_candidate := str((GameState.roster_dicts()[2] as Dictionary).get("uuid", ""))
	GameState.retire_merc(retire_candidate, false)
	hub.call("_refresh_hiring")
	assert_false((hub.find_child("PostNoticeButton", true, false) as Button).disabled)
	(hub.find_child("NoticeTier_contractor", true, false) as Button).pressed.emit()
	var pattern_option := hub.find_child("NoticePatternOption", true, false) as OptionButton
	assert_true(pattern_option.item_count >= 8)
	pattern_option.select(1)
	pattern_option.item_selected.emit(1)
	(hub.find_child("PostNoticeButton", true, false) as Button).pressed.emit()
	assert_eq(GameState.notice_candidates().size(), 2)
	assert_eq(GameState.company_funds(), funds_before - 40)
	var feedback := hub.find_child("HiringFeedback", true, false) as Label
	assert_true(feedback.text.contains("Notice posted"), "feedback=%s" % feedback.text)
	assert_eq(feedback.autowrap_mode, TextServer.AUTOWRAP_OFF, "mode-bar feedback must never wrap into a tall column")
	var mode_bar := hub.find_child("HiringModeBar", true, false) as Control
	assert_less_equal(int(mode_bar.get_combined_minimum_size().y), 48, "mode bar height must stay compact after feedback text changes")
	assert_is_not_null(hub.find_child("NoticeCard_0", true, false))
	assert_true((hub.find_child("NoticeReason", true, false) as Label).text.contains("already posted"))
	assert_is_not_null(hub.find_child("SignNoticeButton_0", true, false))
	(hub.find_child("NoticeCard_0", true, false) as Button).pressed.emit()
	assert_true((hub.find_child("CandidateDetailName", true, false) as Label).text.length() > 2)
	hub.free()


func test_mercenaries_hall_tabs_visual_legend_showroom_roll_veterans_legacy() -> void:
	var founder_uuid := str(((_state_company().get("roster", []) as Array)[0] as Dictionary).get("uuid", ""))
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
	var ret: Dictionary = GameState.retire_merc(founder_uuid, true)
	assert_true(bool(ret.get("ok", false)), "retire legend ok: %s" % str(ret))
	var hired1: Variant = GameState.hire_candidate("intake", 0)
	assert_true(hired1 is Dictionary)
	var killed_uuid := str((hired1 as Dictionary).get("uuid", ""))
	var hired2: Variant = GameState.hire_candidate("intake", 0)
	assert_true(hired2 is Dictionary)
	var veteran_uuid := str((hired2 as Dictionary).get("uuid", ""))
	var vet_ret: Dictionary = GameState.retire_merc(veteran_uuid, false)
	assert_true(bool(vet_ret.get("ok", false)), "retire veteran ok: %s" % str(vet_ret))
	GameState.start_mission((GameState.new_contracts())[0], killed_uuid)
	GameState.fail_mission("line_breached")
	var hub := _make_hub()
	hub.call("_switch_tab", "section", false)
	hub.call("_switch_section_pane", "hall", true)
	# Hall of Fame default view with visual compact slots + hero detail.
	assert_eq(str(hub.get("_hall_mode")), "hall")
	assert_true((hub.find_child("HallView_hall", true, false) as Control).visible)
	assert_false((hub.find_child("HallView_roll", true, false) as Control).visible)
	var alcove := hub.find_child("HallAlcove", true, false) as Control
	assert_is_not_null(alcove)
	assert_eq(alcove.get_child_count(), 1, "one legend compact entry")
	assert_is_not_null(hub.find_child("HallAlcoveSlot_0", true, false))
	_assert_showroom(hub, "HallMercShowroom", "Hall", "british", 900)
	var hall_text := hub.find_child("HallLegendText_0", true, false) as Label
	assert_true(hall_text.text.contains("LEGEND"), "hall_text=%s" % hall_text.text)
	assert_true(hall_text.text.contains("hall-001") or hall_text.text.contains("HALL-001"))
	assert_true(hall_text.text.contains("Keepsake") or hall_text.text.contains("Scarf") or hall_text.text.contains("keepsake"))
	var quick := hub.find_child("HallQuickInfo", true, false) as Label
	var slot := hub.find_child("HallAlcoveSlot_0", true, false) as Button
	slot.focus_entered.emit()
	assert_true(quick.text.contains("Vera") or quick.text.contains("Falk"))
	# Roll of Honour section.
	(hub.find_child("HallTab_roll", true, false) as Button).pressed.emit()
	assert_true((hub.find_child("HallView_roll", true, false) as Control).visible)
	assert_false((hub.find_child("HallView_hall", true, false) as Control).visible)
	var roll_label := hub.find_child("RollEntry_0", true, false) as Label
	assert_true(roll_label.text.contains("kit lost"), "roll text=%s" % roll_label.text)
	_assert_showroom(hub, "RollShowroom", "Roll of Honour", "", 900)
	GameState.memorial()[0]["legend_elect"] = true
	hub.call("_refresh_hall")
	roll_label = hub.find_child("RollEntry_0", true, false) as Label
	assert_true(roll_label.text.contains("FELL BEFORE RETIREMENT"), "fell text=%s" % roll_label.text)
	# Veterans section.
	(hub.find_child("HallTab_veterans", true, false) as Button).pressed.emit()
	assert_true((hub.find_child("HallView_veterans", true, false) as Control).visible)
	assert_is_not_null(hub.find_child("VeteranEntry_0", true, false))
	_assert_showroom(hub, "VeteranShowroom", "Veterans", "", 900)
	# Legacy section: fund + fixture purchase.
	(hub.find_child("HallTab_legacy", true, false) as Button).pressed.emit()
	assert_true((hub.find_child("HallView_legacy", true, false) as Control).visible)
	((_state_company().get("ledger", {}) as Dictionary))["funds"] = 300
	hub.call("_refresh_hall")
	var buy := hub.find_child("BuyFixture_oak_cabinet", true, false) as Button
	assert_false(buy.disabled)
	buy.pressed.emit()
	assert_true(GameState.legacy_fixtures().has("oak_cabinet"), "fixture owned")
	(hub.find_child("DonateFundButton", true, false) as Button).pressed.emit()
	assert_eq(GameState.benevolent_fund_total(), 25, "fund total")
	var fund_label := hub.find_child("BenevolentFundLabel", true, false) as Label
	assert_true(fund_label.text.contains("WELL-WISHER"), "fund=%s" % fund_label.text)
	hub.free()


func test_results_person_first_debrief_showroom_ledger_deeds_and_prompts() -> void:
	var founder_uuid := str(((_state_company().get("roster", []) as Array)[0] as Dictionary).get("uuid", ""))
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
	_assert_showroom(results, "ResultsMercShowroom", "Results", WW1CharacterLibrary.faction_for_side(contract.player_side), 900)
	assert_is_not_null(results.find_child("ReturnToHubButton", true, false))
	assert_is_not_null(results.find_child("DraftPromptButton", true, false))
	assert_is_not_null(results.find_child("RetirePromptButton", true, false))
	assert_is_not_null(results.find_child("HallPromptButton", true, false))
	assert_is_not_null(results.find_child("TreatPromptButton", true, false))
	assert_false((results.find_child("TreatPromptButton", true, false) as Button).disabled)
	assert_false((results.find_child("DeployedLedgerBreakdown", true, false) as Label if results.find_child("DeployedLedgerBreakdown", true, false) != null else results.find_child("LedgerBreakdown", true, false) as Label).text.is_empty())
	assert_is_not_null(results.find_child("DeployedName", true, false))
	results.free()
	# Legend-Elect notification on result payload.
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
	GameState.last_mission_plan = {}
	results = (load(RESULTS_SCENE) as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_true((results.find_child("LegendElectNotification", true, false) as Label).text.length() > 0)
	results.free()


func test_text_density_budgets_and_accessibility_focus_tokens() -> void:
	var hub := _make_hub()
	_assert_text_budget("deploy", hub, 1700, 300, 190)
	hub.call("_switch_tab", "section", false)
	_assert_text_budget("mercenaries_roster", hub, 2000, 340, 190)
	hub.call("_switch_section_pane", "hiring", true)
	_assert_text_budget("mercenaries_hiring", hub, 1700, 300, 190)
	hub.call("_switch_section_pane", "hall", true)
	_assert_text_budget("mercenaries_hall", hub, 1400, 240, 190)
	hub.call("_switch_tab", "lan", false)
	_assert_text_budget("lan", hub, 1100, 190, 190)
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
	for node_name in ["Tab_deploy", "Tab_section", "Tab_lan", "DeployButton"]:
		var c := hub.find_child(node_name, true, false) as Control
		assert_is_not_null(c)
		assert_eq(c.focus_mode, Control.FOCUS_ALL)
	# Compact entries are keyboard-focusable controls.
	hub.call("_switch_tab", "section", false)
	var roster_first_uuid := str((GameState.roster_dicts()[0] as Dictionary).get("uuid", ""))
	var entry := hub.find_child("RosterBay_%s" % roster_first_uuid, true, false) as Control
	assert_is_not_null(entry)
	assert_eq(entry.focus_mode, Control.FOCUS_ALL)
	hub.free()


func test_tab_hotkeys_utility_hit_targets_and_focus_restore_hint() -> void:
	var hub := _make_hub()
	# Header utility buttons meet legible text + larger hit-target floors.
	for btn_name in ["SettingsButton", "ProfileButton", "HelpButton", "MenuButton"]:
		var btn := hub.find_child(btn_name, true, false) as Button
		assert_is_not_null(btn)
		assert_greater_equal(btn.custom_minimum_size.y, 32.0)
		assert_greater_equal(btn.get_theme_font_size("font_size"), 11)
	var hint := hub.find_child("TabHotkeyHint", true, false) as Label
	assert_is_not_null(hint)
	assert_true(hint.text.contains("1 DEPLOY") and hint.text.contains("3 LAN"))
	# Number keys switch tabs and Ctrl+Tab cycles forward.
	assert_eq(str(hub.get("_active_tab")), "deploy")
	var ev2 := InputEventKey.new()
	ev2.keycode = KEY_2
	ev2.pressed = true
	hub._unhandled_input(ev2)
	assert_eq(str(hub.get("_active_tab")), "section")
	var ev3 := InputEventKey.new()
	ev3.keycode = KEY_3
	ev3.pressed = true
	hub._unhandled_input(ev3)
	assert_eq(str(hub.get("_active_tab")), "lan")
	var ctrl_tab := InputEventKey.new()
	ctrl_tab.keycode = KEY_TAB
	ctrl_tab.ctrl_pressed = true
	ctrl_tab.pressed = true
	hub._unhandled_input(ctrl_tab)
	assert_eq(str(hub.get("_active_tab")), "deploy")
	# Drawer close restores focus without leaving stale state (null out-of-tree).
	hub.call("_open_kit_drawer")
	hub.call("_close_kit_drawer")
	assert_is_null(hub.get("_focus_restore"))
	hub.free()


func test_lobby_visual_muster_lineup_coverage_toggle_and_no_shared_caps() -> void:
	GameState.hire_candidate("intake", 0)
	GameState.hire_candidate("intake", 0)
	var hub := _make_hub()
	hub.call("_switch_tab", "lan", false)
	var lobby := hub.find_child("LobbyPanel", true, false) as LobbyPanel
	assert_is_not_null(lobby)
	_assert_showroom(lobby, "LobbyMercShowroom", "LAN", "", 900)
	var lineup := lobby.find_child("LobbyLineup", true, false) as Control
	assert_is_not_null(lineup)
	assert_greater_equal(lineup.get_child_count(), 2)
	var first_uuid := str((GameState.roster_dicts()[0] as Dictionary).get("uuid", ""))
	var second_uuid := str((GameState.roster_dicts()[1] as Dictionary).get("uuid", ""))
	var summary := lobby.find_child("ActiveMercSummary", true, false) as Label
	assert_true(summary.text.contains("Line Rifleman") or summary.text.contains("Rifleman") or summary.text.length() > 4)
	var first_name := MercenaryData.display_name_from(GameState.get_merc_dict(first_uuid))
	var second_name := MercenaryData.display_name_from(GameState.get_merc_dict(second_uuid))
	assert_true(summary.text.contains(first_name), "initial active summary: %s" % summary.text)
	assert_true((lobby.find_child("LobbyMercStatusChip", true, false) as PanelContainer) != null)
	var second_entry := lobby.find_child("LobbyLineup_%s" % second_uuid, true, false) as Button
	assert_is_not_null(second_entry)
	second_entry.focus_entered.emit()
	var quick := lobby.find_child("LobbyQuickInfo", true, false) as Label
	assert_true(quick.text.contains(second_name), "lineup quick=%s" % quick.text)
	second_entry.pressed.emit()
	assert_true(summary.text.contains(second_name), "clicking lineup should preview: %s" % summary.text)
	# Section Coverage is advisory and collapsed by default.
	var coverage_panel := lobby.find_child("SectionCoveragePanel", true, false) as Control
	assert_is_not_null(coverage_panel)
	assert_false(coverage_panel.visible, "coverage should start collapsed")
	var toggle := lobby.find_child("CoverageToggleButton", true, false) as Button
	assert_is_not_null(toggle)
	toggle.pressed.emit()
	assert_true(coverage_panel.visible)
	var coverage := lobby.find_child("SectionCoverageText", true, false) as Label
	assert_true(coverage.text.contains("Hold a lane") or coverage.text.contains("CAPABILITY ROLES"))
	assert_false(coverage.text.to_lower().contains("locked"))
	assert_false(coverage.text.to_lower().contains("capacity"))
	hub.free()


func test_visible_company_terminology_uses_company_and_mercenaries_not_generic_section() -> void:
	assert_eq(CompanyDisplay.ledger_header(120, 1, 3), "LEDGER £120 · MERCENARIES 1/3")
	var rules := RecruitmentRules.rules_catalog()
	var labels: Variant = rules.get("keepsake_labels", {})
	assert_true(labels is Dictionary)
	if labels is Dictionary:
		assert_eq(str((labels as Dictionary).get("silk_section_scarf", "")), "Silk Company Scarf")
	var hub := _make_hub()
	for pane in ["roster", "hiring", "hall"]:
		hub.call("_switch_section_pane", pane, true)
		var text := _all_visible_text(hub).to_upper()
		for banned in ["SPECIALIST SECTION", "SECTION LEDGER", "SECTION MEMORIAL", "SECTION ADMINISTRATION", "SECTION ROSTER", "SECTION HIRING", "SECTION HALL"]:
			assert_false(text.contains(banned), "active UI must not show legacy section copy %s" % banned)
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
	var helper_text := "%s %s %s %s %s" % [
		CompanyDisplay.era_summary_line(era), CompanyDisplay.pattern_label("line", era),
		CompanyDisplay.tier_label("issue", era), CompanyDisplay.side_label(era, "north_compact"),
		EraContext.copy(era, "company_name", ""),
	]
	for forbidden in ["WW1", "Somme", "Ancre", "British", "German", "1916"]:
		assert_false(helper_text.contains(forbidden), "synthetic era display must not leak WW1 token '%s'" % forbidden)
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
