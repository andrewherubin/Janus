extends "res://tests/framework/test_case.gd"

## Headless UI tests for the tabbed command shell, platforms, recruit flow,
## tactical contracts map, armory deployment and the existing utility screens.

const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const UI_SAVE_PATH := "user://test_revamp_ui_save.json"
const UI_JOURNAL_PATH := "user://test_revamp_ui_journal.json"

var _saved_roster: Array[MercenaryData] = []
var _saved_selected := ""
var _saved_profile: Dictionary = {}
var _saved_save_service = null
var _saved_last_result := ""
var _saved_active_contract: ContractData = null
var _saved_player_xp := 0
var _saved_player_level := 1
var _saved_reward_summary: Dictionary = {}
var _saved_reward_claimed := false
var _saved_mission_started := false


func before_each() -> void:
	_saved_roster = GameState.roster.duplicate()
	_saved_selected = GameState.selected_merc_uuid
	_saved_profile = GameState.profile.duplicate(true)
	_saved_save_service = GameState.save_service
	_saved_last_result = GameState.last_result
	_saved_active_contract = GameState.active_contract
	_saved_player_xp = GameState.player_xp
	_saved_player_level = GameState.player_level
	_saved_reward_summary = GameState.last_reward_summary.duplicate(true)
	_saved_reward_claimed = GameState.mission_reward_claimed
	_saved_mission_started = GameState.mission_started
	_cleanup_ui_files()
	GameState.save_service = SaveServiceScript.new(UI_SAVE_PATH, UI_JOURNAL_PATH)
	GameState.profile = GameState.save_service.default_profile()
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	var first := RosterRules.recruit_merc(501, 2, "vanguard")
	var second := RosterRules.recruit_merc(502, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid
	GameState.last_result = ""
	GameState.active_contract = null
	GameState.mission_started = false


func after_each() -> void:
	GameState.roster.clear()
	GameState.recruit_candidates.clear()
	GameState.shell_tab_request = ""
	for merc in _saved_roster:
		GameState.roster.append(merc)
	GameState.selected_merc_uuid = _saved_selected
	GameState.profile = _saved_profile
	GameState.save_service = _saved_save_service
	GameState.last_result = _saved_last_result
	GameState.active_contract = _saved_active_contract
	GameState.player_xp = _saved_player_xp
	GameState.player_level = _saved_player_level
	GameState.last_reward_summary = _saved_reward_summary
	GameState.mission_reward_claimed = _saved_reward_claimed
	GameState.mission_started = _saved_mission_started
	_cleanup_ui_files()


func _cleanup_ui_files() -> void:
	for path in [UI_SAVE_PATH, UI_JOURNAL_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(path + ".tmp"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("test_revamp_ui_save.json.bak."):
			names.append("user://" + name)
		name = dir.get_next()
	dir.list_dir_end()
	for backup_path in names:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))


func _chip_text(chip: PanelContainer) -> String:
	var label := chip.find_child("ChipLabel", true, false) as Label
	return label.text if label != null else ""


func _make_shell() -> Control:
	var shell: Control = (load("res://game/src/ui/hub.tscn") as PackedScene).instantiate() as Control
	shell.call("_ready")
	return shell


func _switch(shell: Control, tab: String) -> void:
	shell.call("_switch_tab", tab, false)


func cards_box_child_text(shell: Control, index: int) -> String:
	var box := shell.find_child("ContractCards", true, false) as HBoxContainer
	if box == null or index < 0 or index >= box.get_child_count():
		return ""
	return (box.get_child(index) as Button).text


func _lock_merc_and_contract(shell: Control) -> void:
	_switch(shell, "deploy")
	(shell.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	var lock_contract := shell.find_child("ContractLockButton", true, false) as Button
	assert_is_not_null(lock_contract)
	assert_false(lock_contract.disabled)
	lock_contract.pressed.emit()


func test_shell_tabs_chrome_flow_indicator_and_deploy_platform() -> void:
	var shell := _make_shell()
	assert_is_not_null(shell.theme)
	assert_is_not_null(shell.find_child("Backdrop", true, false))
	for tab in ["deploy", "mercenaries", "recruit", "contracts", "armory", "multiplayer"]:
		assert_is_not_null(shell.find_child("Tab_%s" % tab, true, false), "missing top tab %s" % tab)
	for utility in ["SettingsButton", "ProfileButton", "HelpButton", "MenuButton", "PlayerLevelChip", "CapacityChip"]:
		assert_is_not_null(shell.find_child(utility, true, false), "missing utility/header node %s" % utility)
	for flow_node in ["FlowStep_Deploy", "FlowStep_Contracts", "FlowStep_Armory"]:
		assert_is_not_null(shell.find_child(flow_node, true, false), "missing flow indicator %s" % flow_node)
	var deploy_flow := shell.find_child("FlowStep_Deploy", true, false) as PanelContainer
	assert_true(deploy_flow.find_child("ChipLabel", true, false) is Label)
	assert_eq(str(deploy_flow.get_meta("flow_state", "")), "current")
	assert_eq(_chip_text(shell.find_child("CapacityChip", true, false) as PanelContainer), "ROSTER 2/3")
	assert_true((shell.find_child("PlayerLevelChip", true, false) as PanelContainer).find_child("ChipLabel", true, false) is Label)

	var active_bay := shell.find_child("DeployActiveBay", true, false) as PlatformBay
	assert_is_not_null(active_bay)
	assert_eq(active_bay.get_merc(), GameState.roster[0])
	var preview := active_bay.get_model()
	assert_is_not_null(preview)
	assert_true(preview.is_using_models(), "platform should use authored era models")
	assert_true(preview.is_using_rigged_models(), "platform should use rigged human characters")
	assert_true(preview.visible)
	assert_eq(preview.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_ONCE, "active platform renders statically once per change")
	assert_is_null(preview.get_model_root().find_child("Gun*", true, true), "showroom platform stays unarmed")

	var roster_list := shell.find_child("DeployRosterList", true, false) as VBoxContainer
	assert_eq(roster_list.get_child_count(), 2)
	var row0 := roster_list.get_child(0) as Button
	var row1 := roster_list.get_child(1) as Button
	assert_is_not_null(row0.find_child("CardActiveChip", true, false))
	row1.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_eq(active_bay.get_merc(), GameState.roster[1])
	assert_eq(preview.get_merc(), GameState.roster[1])

	var squad_grid := shell.find_child("DeploySquadGrid", true, false) as GridContainer
	assert_eq(squad_grid.get_child_count(), 6)
	var open_bay := squad_grid.get_child(0) as PlatformBay
	assert_true(open_bay.is_open_slot())
	assert_true((open_bay.find_child("BayCompactGlyph", true, false) as CommandGlyph).visible)
	assert_false((open_bay.find_child("BayName", true, false) as Label).visible)
	assert_eq(open_bay.tooltip_text, "Open LAN slot")
	var squad_summary := shell.find_child("DeploySquadSummary", true, false) as Label
	assert_true(squad_summary.text.contains("OFFLINE"))

	open_bay.pressed.emit()
	assert_eq(shell.get("_active_tab"), "multiplayer")
	assert_is_not_null(shell.find_child("HostButton", true, false))
	assert_is_not_null(shell.find_child("JoinButton", true, false))
	assert_is_not_null(shell.find_child("CopyHostAddressButton", true, false))
	assert_is_not_null(shell.find_child("LobbyIdleHero", true, false))
	assert_is_not_null(shell.find_child("LobbyConnectedPanel", true, false))

	# Hidden tabs should not keep rendering their previews.
	_switch(shell, "deploy")
	var hidden_side_preview := active_bay.get_model()
	_switch(shell, "mercenaries")
	assert_eq(hidden_side_preview.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_DISABLED)
	shell.free()


func test_shell_deploy_empty_roster_live_squad_bays_and_lock_flow() -> void:
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var shell := _make_shell()
	var lock_btn := shell.find_child("DeployLockButton", true, false) as Button
	assert_true(lock_btn.disabled)
	assert_true((shell.find_child("EmptyRosterLabel", true, false) as Label).visible)
	assert_true((shell.find_child("EmptyRosterLabel", true, false) as Label).text.contains("NO OPERATIVE"))
	assert_true((shell.find_child("EmptyRosterPanel", true, false) as PanelContainer).visible)
	var recruit_btn := shell.find_child("DeployRecruitButton", true, false) as Button
	recruit_btn.pressed.emit()
	assert_eq(shell.get("_active_tab"), "recruit")
	var de_bay := shell.find_child("DeployActiveBay", true, false) as PlatformBay
	assert_eq(de_bay.get_merc(), null)
	shell.free()

	# Restore a two-merc roster and seed a live LAN session.
	var first := RosterRules.recruit_merc(501, 2, "vanguard")
	var second := RosterRules.recruit_merc(502, 1, "support")
	GameState.roster.append(first)
	GameState.roster.append(second)
	GameState.selected_merc_uuid = first.merc_uuid
	var saved_session_players: Dictionary = SessionNet.players.duplicate(true)
	var saved_is_host := SessionNet.is_host
	SessionNet.players = {
		1: {"peer_id": 1, "id": "p_1", "name": "SmokeHost", "locked": true, "connected": true},
		2: {"peer_id": 2, "id": "p_2", "name": "SmokeClient", "locked": false, "connected": true},
		3: {"peer_id": 3, "id": "p_3", "name": "SmokeClient2", "locked": true, "connected": true},
	}
	SessionNet.is_host = true
	var live_shell := _make_shell()
	var squad_grid := live_shell.find_child("DeploySquadGrid", true, false) as GridContainer
	var first_bay := squad_grid.get_child(0) as PlatformBay
	assert_eq((first_bay.find_child("BayName", true, false) as Label).text, "SmokeClient")
	var first_status := first_bay.find_child("BayStatusChip", true, false) as PanelContainer
	assert_eq((first_status.find_child("ChipLabel", true, false) as Label).text, "WAIT")
	var second_bay := squad_grid.get_child(1) as PlatformBay
	assert_eq((second_bay.find_child("BayName", true, false) as Label).text, "SmokeClient2")
	assert_true((live_shell.find_child("DeploySquadSummary", true, false) as Label).text.contains("3 / 7 LAN"))
	SessionNet.players = saved_session_players
	SessionNet.is_host = saved_is_host
	live_shell.free()

	# Normal lock-in flow: Deploy -> Contracts -> Armory.
	var flow_shell := _make_shell()
	_switch(flow_shell, "deploy")
	(flow_shell.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	assert_eq(flow_shell.get("_active_tab"), "contracts")
	assert_eq(str(flow_shell.get("_locked_merc_uuid")), GameState.roster[0].merc_uuid)
	var flow_merc := flow_shell.find_child("FlowStep_Deploy", true, false) as PanelContainer
	assert_eq(str(flow_merc.get_meta("flow_state", "")), "done")
	assert_eq(str((flow_shell.find_child("FlowStep_Contracts", true, false) as PanelContainer).get_meta("flow_state", "")), "current")
	var lock_contract := flow_shell.find_child("ContractLockButton", true, false) as Button
	assert_false(lock_contract.disabled)
	lock_contract.pressed.emit()
	assert_eq(flow_shell.get("_active_tab"), "armory")
	assert_false(str(flow_shell.get("_locked_contract_id")).is_empty())
	var deploy_btn := flow_shell.find_child("DeployButton", true, false) as Button
	assert_false(deploy_btn.disabled)
	assert_eq(deploy_btn.text, "LOCK IN & DEPLOY")
	assert_eq(_chip_text(flow_shell.find_child("ReadinessChip", true, false) as PanelContainer), "READY")
	deploy_btn.pressed.emit()
	assert_true(GameState.mission_started)
	assert_eq(str(flow_shell.get_meta("last_scene_target", "")), "res://game/src/ui/loading.tscn")
	flow_shell.free()


func test_shell_mercenaries_lineup_details_customization_and_make_active() -> void:
	var shell := _make_shell()
	_switch(shell, "mercenaries")
	var bays_row := shell.find_child("MercBayRow", true, false) as HBoxContainer
	assert_eq(bays_row.get_child_count(), 3)
	var bay0 := bays_row.get_child(0) as PlatformBay
	var bay1 := bays_row.get_child(1) as PlatformBay
	var bay2 := bays_row.get_child(2) as PlatformBay
	assert_eq(bay0.get_merc(), GameState.roster[0])
	assert_eq(bay1.get_merc(), GameState.roster[1])
	assert_true(bay2.is_open_slot())
	assert_true(bay0.is_selected())
	var preview0 := bay0.get_model()
	assert_is_not_null(preview0)
	assert_true(preview0.is_using_rigged_models())
	assert_eq(preview0.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_ONCE)
	assert_true((shell.find_child("MercDepthNote", true, false) as Label).text.contains("EARLY BUILD"))

	bay1.pressed.emit()
	var detail_name := shell.find_child("MercDetailName", true, false) as Label
	assert_eq(detail_name.text, GameState.roster[1].display_name())
	var detail := shell.find_child("MercDetailLabel", true, false) as Label
	assert_true(detail.text.contains("ORIGIN"))
	assert_true(detail.text.contains(IdentityRules.origin_label(GameState.roster[1].origin)))
	assert_true(detail.text.contains("PERMADEATH"))
	assert_true(detail.text.contains("Webley Mk VI"))
	assert_true(detail.text.contains("SPECS"))
	assert_true(detail.tooltip_text.contains(GameState.roster[1].background))
	var active_btn := shell.find_child("MakeActiveButton", true, false) as Button
	assert_false(active_btn.disabled)
	active_btn.pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_true((shell.find_child("MercCustomizeFeedback", true, false) as Label).text.contains("ACTIVE"))

	# Customize uniform, helmet and class kit options; persists through save.
	var target_palette := "khaki" if GameState.roster[1].uniform_palette != "khaki" else "field_brown"
	var palette_btn := shell.find_child("MercUniformOption_%s" % target_palette, true, false) as Button
	assert_is_not_null(palette_btn)
	palette_btn.pressed.emit()
	assert_eq(GameState.roster[1].uniform_palette, target_palette)
	var target_helmet := "brodie_netted" if GameState.roster[1].helmet_variant != "brodie_netted" else "stahlhelm_netted"
	(shell.find_child("MercHelmetOption_%s" % target_helmet, true, false) as Button).pressed.emit()
	assert_eq(GameState.roster[1].helmet_variant, target_helmet)
	var gear_variants: Array = IdentityRules.CLASS_GEAR_VARIANTS[GameState.roster[1].class_type]
	var target_gear := str(gear_variants[0]) if GameState.roster[1].gear_variant != str(gear_variants[0]) else str(gear_variants[1])
	(shell.find_child("MercGearOption_%s" % target_gear, true, false) as Button).pressed.emit()
	assert_eq(GameState.roster[1].gear_variant, target_gear)
	var feedback := shell.find_child("MercCustomizeFeedback", true, false) as Label
	assert_true(feedback.text.contains("SAVED"))
	var persisted: Dictionary = GameState.save_service.load_profile()
	var roster_data: Array = (persisted.get("profile", {}) as Dictionary).get("roster", [])
	var persisted_second: Dictionary = roster_data[1]
	assert_eq(str(persisted_second.get("uniform_palette", "")), target_palette)
	assert_eq(str(persisted_second.get("helmet_variant", "")), target_helmet)
	assert_eq(str(persisted_second.get("gear_variant", "")), target_gear)
	var bay1_model := bay1.get_model()
	assert_is_not_null(bay1_model)
	assert_true(bay1_model.is_using_rigged_models())
	assert_is_null(bay1_model.get_model_root().find_child("Gun*", true, true))
	shell.free()


func test_shell_recruit_three_candidates_pick_one_cap_and_refresh() -> void:
	GameState.roll_recruit_candidates(1234)
	var candidate_uuids: Array[String] = []
	var candidate_names: Array[String] = []
	for candidate in GameState.recruit_candidates:
		candidate_uuids.append(candidate.merc_uuid)
		candidate_names.append(candidate.name)
	var shell := _make_shell()
	_switch(shell, "recruit")
	var bays_row := shell.find_child("RecruitBayRow", true, false) as HBoxContainer
	assert_eq(bays_row.get_child_count(), 3)
	for i in range(3):
		var bay := bays_row.get_child(i) as PlatformBay
		assert_is_not_null(bay.get_merc())
		assert_eq(bay.get_merc().merc_uuid, candidate_uuids[i])
		var model := bay.get_model()
		assert_is_not_null(model)
		assert_true(model.is_using_rigged_models())
		assert_eq(model.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_ONCE)
	var select_bay := bays_row.get_child(1) as PlatformBay
	select_bay.pressed.emit()
	var detail_name := shell.find_child("RecruitDetailName", true, false) as Label
	assert_eq(detail_name.text, GameState.recruit_candidates[1].display_name())
	var detail := shell.find_child("RecruitDetailLabel", true, false) as Label
	var content_service := ContentService.new()
	assert_true(detail.text.contains(content_service.role_label_for_class(GameState.recruit_candidates[1].class_type)))
	assert_true(detail.text.contains("SIGNING FEE  NONE"))
	assert_true(detail.text.contains("LOOK"))
	var stats_box := shell.find_child("RecruitStatsBox", true, false) as VBoxContainer
	assert_eq(stats_box.get_child_count(), 4)
	var sign_btn := shell.find_child("SignRecruitButton", true, false) as Button
	assert_false(sign_btn.disabled)
	assert_eq(sign_btn.text, "SIGN RECRUIT")
	sign_btn.pressed.emit()
	assert_eq(GameState.roster.size(), 3)
	assert_eq(GameState.roster[2].merc_uuid, candidate_uuids[1], "only the selected candidate is signed")
	for merc in GameState.roster:
		assert_ne(merc.merc_uuid, candidate_uuids[0])
		assert_ne(merc.merc_uuid, candidate_uuids[2])
	assert_eq(GameState.selected_merc_uuid, candidate_uuids[1])
	assert_eq(GameState.recruit_candidates.size(), 3, "fresh candidates are posted after signing")
	for candidate in GameState.recruit_candidates:
		assert_ne(candidate.merc_uuid, candidate_uuids[1])
		assert_false(candidate_names.has(candidate.name) and candidate.name == str(GameState.roster[2].name))
	var feedback := shell.find_child("RecruitFeedback", true, false) as Label
	assert_true(feedback.text.contains("SIGNED"))
	assert_true(sign_btn.disabled)
	assert_eq(sign_btn.text, "ROSTER FULL · 3/3")
	assert_true((shell.find_child("RecruitRosterNote", true, false) as Label).text.contains("ROSTER FULL"))
	var refresh_btn := shell.find_child("RefreshRecruitsButton", true, false) as Button
	var before_refresh: Array[String] = []
	for c in GameState.recruit_candidates:
		before_refresh.append(c.merc_uuid)
	refresh_btn.pressed.emit()
	var changed := false
	for c in GameState.recruit_candidates:
		if not before_refresh.has(c.merc_uuid):
			changed = true
	assert_true(changed, "refresh should post a fresh candidate pool")
	assert_eq(GameState.recruit_candidates.size(), 3)
	assert_true((shell.find_child("RecruitFeedback", true, false) as Label).text.contains("REFRESHED"))
	shell.free()


func test_shell_contracts_map_pins_hidden_reveal_and_lock_validation() -> void:
	var shell := _make_shell()
	# Contracts without a locked mercenary: page is viewable but lock-in is gated.
	_switch(shell, "contracts")
	var lock_contract := shell.find_child("ContractLockButton", true, false) as Button
	assert_true(lock_contract.disabled)
	assert_true((shell.find_child("ContractLockHint", true, false) as Label).text.contains("LOCK MERC"))

	# Lock in a mercenary and inspect the map/contracts page.
	_switch(shell, "deploy")
	(shell.find_child("DeployLockButton", true, false) as Button).pressed.emit()
	var contracts: Array = shell.get("_contracts")
	assert_greater_equal(contracts.size(), 2)
	assert_less_equal(contracts.size(), 3)
	var map := shell.find_child("TacticalMap", true, false) as TacticalMap
	assert_is_not_null(map)
	map.size = Vector2(600.0, 360.0)
	assert_eq(map.get_active_pin_count(), contracts.size())
	var pin_positions := map.get_pin_positions()
	assert_eq(pin_positions.size(), contracts.size())
	var selected_first: ContractData = contracts[0]
	assert_ne(selected_first.mission_id, "")
	assert_false(selected_first.difficulty_hidden)
	assert_false(selected_first.reward_hidden)

	# Select a different contract via a map pin click.
	var target_index := 1 if contracts.size() > 1 else 0
	var target_position: Vector2 = pin_positions[target_index]["position"]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = target_position
	map.call("_gui_input", click)
	var selected_contract: ContractData = contracts[target_index]
	assert_eq(GameState.active_contract.id, selected_contract.id)
	assert_false(selected_contract.difficulty_hidden)
	assert_false(selected_contract.reward_hidden)
	var content := ContentService.new()
	var mission := content.get_mission(selected_contract.mission_id)
	assert_false(mission.is_empty())
	var detail_title := shell.find_child("ContractDetailTitle", true, false) as Label
	assert_true(detail_title.text.contains(str(mission.get("name", ""))))
	assert_true(detail_title.tooltip_text.contains(str(mission.get("setting", ""))))
	var detail_meta := shell.find_child("ContractDetailMeta", true, false) as Label
	assert_true(detail_meta.text.contains("SEPTEMBER 1916"))
	assert_true(detail_meta.text.contains(StrategicMapRules.weather_label(str(mission.get("weather", "")))))
	assert_true(detail_meta.text.contains(StrategicMapRules.time_label(str(mission.get("time_of_day", "")))))
	var risk_chip := shell.find_child("ContractRiskChip", true, false) as PanelContainer
	var reward_chip := shell.find_child("ContractRewardChip", true, false) as PanelContainer
	var side_chip := shell.find_child("ContractSideChip", true, false) as PanelContainer
	assert_eq(_chip_text(risk_chip), ContractRules.risk_label(selected_contract))
	assert_eq(_chip_text(reward_chip), ContractRules.reward_label(selected_contract))
	assert_eq(_chip_text(side_chip), ContractRules.side_short_label(selected_contract))
	assert_eq(side_chip.get_meta("chip_color"), ContractRules.side_color_for_contract(selected_contract))
	assert_true(side_chip.get_meta("chip_color") != null)
	assert_true((cards_box_child_text(shell, target_index)).contains(ContractRules.side_short_label(selected_contract)))
	var objectives_box := shell.find_child("ContractObjectives", true, false) as HBoxContainer
	assert_greater(objectives_box.get_child_count(), 0)
	assert_true((shell.find_child("ContractEnemyLabel", true, false) as Label).text.contains("ENEMY"))
	assert_true((shell.find_child("ContractEnemyLabel", true, false) as Label).text.length() > 8)
	assert_true((shell.find_child("ContractMercLabel", true, false) as Label).text.contains(GameState.get_active_merc().display_name()))
	var cards_box := shell.find_child("ContractCards", true, false) as HBoxContainer
	assert_eq(cards_box.get_child_count(), contracts.size())
	var selected_card := cards_box.get_child(target_index) as Button
	assert_true(selected_card.text.contains(ContractRules.risk_label(selected_contract)))
	# Any unrevealed contracts still mask difficulty and reward.
	for i in range(contracts.size()):
		if i == target_index:
			continue
		var c: ContractData = contracts[i]
		if c.difficulty_hidden:
			assert_eq(ContractRules.risk_label(c), "???")
			assert_true((cards_box.get_child(i) as Button).text.contains("???"))
		if c.reward_hidden:
			assert_eq(ContractRules.reward_label(c), "???")
			assert_true((cards_box.get_child(i) as Button).text.contains("???"))

	# Refresh rolls a fresh offering and clears any lock state.
	var refresh := shell.find_child("RefreshContractsButton", true, false) as Button
	refresh.pressed.emit()
	assert_false((shell.get("_contracts") as Array).is_empty())
	assert_eq((shell.get("_locked_contract_id") as String), "")
	# Lock in contract -> Armory.
	(shell.find_child("ContractLockButton", true, false) as Button).pressed.emit()
	assert_eq(shell.get("_active_tab"), "armory")
	assert_eq(str(shell.get("_locked_contract_id")), GameState.active_contract.id)
	shell.free()


func test_shell_armory_loadout_customization_readiness_and_empty_gating() -> void:
	var shell := _make_shell()
	# Direct entry without locks shows a clear, non-dead-end checklist.
	_switch(shell, "armory")
	var deploy := shell.find_child("DeployButton", true, false) as Button
	assert_true(deploy.disabled)
	assert_eq(deploy.text, "LOCK MERC ON DEPLOY")
	assert_eq(_chip_text(shell.find_child("ReadinessChip", true, false) as PanelContainer), "LOCK MERCENARY")
	var checklist := shell.find_child("DeployChecklist", true, false) as VBoxContainer
	assert_eq(checklist.get_child_count(), 3)
	assert_true((checklist.get_node("CheckMerc/CheckLabel") as Label).text.contains("UNLOCKED"))
	assert_true((checklist.get_node("CheckContract/CheckLabel") as Label).text.contains("NONE"))
	# Selecting a roster row relocks the merc; then contract still needed.
	var roster_box := shell.find_child("RosterBox", true, false) as HBoxContainer
	assert_eq(roster_box.get_child_count(), 2)
	(roster_box.get_child(1) as Button).pressed.emit()
	assert_eq(GameState.selected_merc_uuid, GameState.roster[1].merc_uuid)
	assert_eq(_chip_text(shell.find_child("ReadinessChip", true, false) as PanelContainer), "LOCK CONTRACT")
	assert_eq(deploy.text, "LOCK CONTRACT ON CONTRACTS")

	# Full flow to Ready.
	_lock_merc_and_contract(shell)
	assert_eq(shell.get("_active_tab"), "armory")
	var bay := shell.find_child("ArmoryBay", true, false) as PlatformBay
	assert_is_not_null(bay)
	assert_eq(bay.get_merc(), GameState.get_active_merc())
	var bay_model := bay.get_model()
	assert_is_not_null(bay_model)
	assert_true(bay_model.is_using_rigged_models())
	assert_eq(bay_model.get_viewport_node().render_target_update_mode, SubViewport.UPDATE_ONCE)
	assert_is_null(bay_model.get_model_root().find_child("Gun*", true, true))
	var active_content := ContentService.new()
	var active_side := GameState.active_contract.player_side if GameState.active_contract != null else ContentService.DEFAULT_PLAYER_SIDE
	var active_weapon := active_content.get_weapon_for_class(GameState.get_active_merc().class_type, active_side)
	var active_weapon_name := str(active_weapon.get("name", ""))
	var loadout_label := shell.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout_label.text.contains(GameState.get_active_merc().display_name()))
	assert_true(loadout_label.text.contains(active_weapon_name))
	assert_true((shell.find_child("ArmoryWeaponLabel", true, false) as Label).text.contains(active_weapon_name.to_upper()))

	var equip := shell.find_child("EquipButton", true, false) as Button
	var unequip := shell.find_child("UnequipButton", true, false) as Button
	var feedback := shell.find_child("LoadoutFeedback", true, false) as Label
	equip.pressed.emit()
	assert_eq(GameState.get_active_merc().equipment.size(), 1)
	assert_true(feedback.text.contains("EQUIPPED"))
	equip.pressed.emit()
	assert_eq(GameState.get_active_merc().equipment.size(), 1)
	assert_true(feedback.text.contains("ALREADY EQUIPPED"))
	unequip.pressed.emit()
	assert_eq(GameState.get_active_merc().equipment.size(), 0)
	assert_true(feedback.text.contains("CLEARED"))
	equip.pressed.emit()
	assert_true((shell.find_child("DeployChecklist", true, false).get_node("CheckMerc/CheckLabel") as Label).text.contains("LOCKED"))
	assert_true((shell.find_child("DeployChecklist", true, false).get_node("CheckContract/CheckLabel") as Label).text.contains("LOCKED"))
	assert_true((shell.find_child("DeployChecklist", true, false).get_node("CheckGear/CheckLabel") as Label).text.contains("1/%d" % RosterRules.get_class_capacity(GameState.get_active_merc().class_type)))
	assert_false((shell.find_child("ArmoryContractTitle", true, false) as Label).text.is_empty())
	assert_true((shell.find_child("ArmoryContractDetail", true, false) as Label).text.contains("ENEMY"))

	var target_palette := "sand" if GameState.get_active_merc().uniform_palette != "sand" else "slate"
	(shell.find_child("ArmoryUniformOption_%s" % target_palette, true, false) as Button).pressed.emit()
	assert_eq(GameState.get_active_merc().uniform_palette, target_palette)
	assert_true((shell.find_child("ArmoryAppearanceFeedback", true, false) as Label).text.contains("SAVED"))
	assert_true((shell.find_child("ArmoryAppearanceSummary", true, false) as Label).text.contains("uniform"))
	assert_eq(_chip_text(shell.find_child("ReadinessChip", true, false) as PanelContainer), "READY")
	assert_false(deploy.disabled)
	deploy.pressed.emit()
	assert_true(GameState.mission_started)
	assert_eq(str(shell.get_meta("last_scene_target", "")), "res://game/src/ui/loading.tscn")
	shell.free()

	# Empty roster armory gating.
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	GameState.active_contract = null
	var empty_shell := _make_shell()
	_switch(empty_shell, "armory")
	var empty_deploy := empty_shell.find_child("DeployButton", true, false) as Button
	assert_true(empty_deploy.disabled)
	assert_true(empty_deploy.text.contains("RECRUIT"))
	assert_is_not_null(empty_shell.find_child("EmptyRosterHint", true, false))
	assert_true((empty_shell.find_child("EquipButton", true, false) as Button).disabled)
	assert_true((empty_shell.find_child("UnequipButton", true, false) as Button).disabled)
	assert_eq(_chip_text(empty_shell.find_child("ReadinessChip", true, false) as PanelContainer), "NO OPERATIVE")
	assert_true((empty_shell.find_child("DeployChecklist", true, false).get_node("CheckMerc/CheckLabel") as Label).text.contains("NONE"))
	assert_true((empty_shell.find_child("ArmoryContractTitle", true, false) as Label).text.contains("NO CONTRACT"))
	empty_shell.call("_equip_selected")
	assert_eq((empty_shell.find_child("LoadoutFeedback", true, false) as Label).text, "NO OPERATIVE")
	empty_shell.call("_unequip_selected")
	assert_eq((empty_shell.find_child("LoadoutFeedback", true, false) as Label).text, "NO OPERATIVE")
	empty_shell.call("_deploy_selected")
	assert_true((empty_shell.find_child("ContractStatus", true, false) as Label).text.contains("RECRUIT FIRST"))
	empty_shell.free()


func test_shell_player_progress_and_specialization_views() -> void:
	GameState.player_xp = 120
	GameState.player_level = 2
	GameState.roster[0].class_type = "vanguard"
	GameState.roster[0].level = 5
	GameState.roster[0].xp = 812
	var shell := _make_shell()
	assert_eq(_chip_text(shell.find_child("PlayerLevelChip", true, false) as PanelContainer), "LV 2")
	var progress := shell.find_child("PlayerProgressLabel", true, false) as Label
	assert_true(progress.text.contains("20/150"))
	var xp_bar := shell.find_child("PlayerXpBar", true, false) as ProgressBar
	assert_eq(xp_bar.max_value, 150.0)
	assert_eq(xp_bar.value, 20.0)
	_switch(shell, "mercenaries")
	_switch(shell, "deploy")
	# Inspect the vanguard's first specialization unlock via the Operative File.
	_switch(shell, "mercenaries")
	var bays_row := shell.find_child("MercBayRow", true, false) as HBoxContainer
	(bays_row.get_child(0) as PlatformBay).pressed.emit()
	var detail := shell.find_child("MercDetailLabel", true, false) as Label
	assert_true(detail.text.contains("Shield Mastery"))
	assert_true(detail.text.contains("+5%"))
	assert_true(detail.tooltip_text.contains("Weapon Specialist"))
	GameState.player_xp = 260
	GameState.player_level = 3
	shell.call("_refresh_chrome")
	assert_eq(_chip_text(shell.find_child("PlayerLevelChip", true, false) as PanelContainer), "LV 3")
	assert_true(progress.text.contains("XP"))
	_switch(shell, "armory")
	var loadout := shell.find_child("LoadoutLabel", true, false) as Label
	GameState.roster[0].level = 10
	GameState.roster[0].xp = 7500
	shell.call("_refresh_active_page")
	loadout = shell.find_child("LoadoutLabel", true, false) as Label
	assert_true(loadout.text.contains("HP"))
	assert_true(loadout.text.contains("KIT"))
	assert_true(loadout.tooltip_text.contains("Shield Mastery, Weapon Specialist"))
	assert_true(loadout.tooltip_text.contains("+15%"))
	shell.free()


func test_lobby_builds_themed_ui_and_active_merc_preview() -> void:
	var lobby: Control = (load("res://game/src/ui/lobby.tscn") as PackedScene).instantiate() as Control
	lobby.call("_ready")
	assert_is_not_null(lobby.theme)
	assert_is_not_null(lobby.find_child("Backdrop", true, false))
	assert_is_not_null(lobby.find_child("HostButton", true, false))
	assert_is_not_null(lobby.find_child("JoinButton", true, false))
	assert_is_not_null(lobby.find_child("LockButton", true, false))
	var start := lobby.find_child("StartButton", true, false) as Button
	assert_is_not_null(start)
	assert_true(start.disabled)
	var preview := lobby.find_child("LobbyMercPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(preview)
	assert_true(preview.compact)
	assert_true(preview.visible)
	assert_eq(preview.get_merc(), GameState.get_active_merc())
	var summary := lobby.find_child("ActiveMercSummary", true, false) as Label
	assert_true(summary.text.contains(GameState.get_active_merc().display_name()))
	var players_label := lobby.find_child("PlayersLabel", true, false) as Label
	assert_true(players_label.text.contains("OFFLINE"))
	assert_true((lobby.find_child("LobbyStatus", true, false) as Label).text != "")
	assert_is_not_null(lobby.find_child("LobbyIdleHero", true, false))
	assert_false((lobby.find_child("HostAddressPanel", true, false) as Control).visible)
	assert_is_not_null(lobby.find_child("HostAddressInfo", true, false))
	assert_false((lobby.find_child("LobbyContractPanel", true, false) as Control).visible)
	lobby.free()


func test_results_builds_debrief_and_3d_manifest_for_outcomes() -> void:
	GameState.last_result = "completed"
	GameState.active_contract = ContractData.new("contract_0", "wwii", false, 1.0)
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_is_not_null(results.theme)
	assert_is_not_null(results.find_child("Backdrop", true, false))
	assert_eq((results.find_child("Title", true, false) as Label).text, "MISSION COMPLETE")
	assert_true((results.find_child("ResultSummary", true, false) as Label).text.contains("CAUSE"))
	var chip := results.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(chip), "COMPLETED")
	var manifest := results.find_child("RosterManifest", true, false) as VBoxContainer
	assert_eq(manifest.get_child_count(), 2)
	var first_card := manifest.get_child(0) as PanelContainer
	var card_preview := first_card.find_child("ManifestModel", true, false) as MercenaryModelPreview
	assert_is_not_null(card_preview)
	assert_true(card_preview.compact)
	assert_eq(card_preview.get_merc(), GameState.roster[0])
	var deploy_again := results.find_child("DeployAgainButton", true, false) as Button
	assert_false(deploy_again.disabled)
	assert_false((results.find_child("NextStepLabel", true, false) as Label).visible)
	var back_btn := results.find_child("ReturnToHubButton", true, false) as Button
	back_btn.pressed.emit()
	assert_eq(str(results.get_meta("last_scene_target", "")), "res://game/src/ui/hub.tscn")
	assert_eq(GameState.shell_tab_request, "deploy")
	GameState.shell_tab_request = ""
	results.free()

	GameState.last_result = "all_dead"
	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var failed: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	failed.call("_ready")
	assert_eq((failed.find_child("Title", true, false) as Label).text, "KIA - MISSION FAILED")
	var failed_chip := failed.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(failed_chip), "ALL DEAD")
	var empty_manifest := failed.find_child("RosterManifest", true, false) as VBoxContainer
	assert_eq(empty_manifest.get_child_count(), 1)
	assert_is_not_null(failed.find_child("EmptyManifestLabel", true, false))
	var failed_deploy := failed.find_child("DeployAgainButton", true, false) as Button
	assert_true(failed_deploy.disabled)
	assert_true((failed.find_child("NextStepLabel", true, false) as Label).text.contains("RECRUIT"))
	failed.free()


func test_settings_builds_controls_and_saves_preferences() -> void:
	var settings: Control = (load("res://game/src/ui/settings.tscn") as PackedScene).instantiate() as Control
	settings.call("_ready")
	assert_is_not_null(settings.theme)
	assert_is_not_null(settings.find_child("Backdrop", true, false))
	var controls := settings.find_child("ControlsList", true, false) as VBoxContainer
	assert_eq(controls.get_child_count(), 6)
	var sens_label := settings.find_child("SensitivityLabel", true, false) as Label
	assert_true(sens_label.text.contains("1.00"))
	var slider := settings.find_child("SensitivitySlider", true, false) as HSlider
	slider.value = 1.5
	settings.call("_on_sensitivity_changed", 1.5)
	assert_eq(sens_label.text, "Sensitivity 1.50")
	var status := settings.find_child("SettingsStatus", true, false) as Label
	assert_true(status.text.contains("not saved yet"))
	var fullscreen := settings.find_child("FullscreenToggle", true, false) as CheckButton
	fullscreen.button_pressed = false
	settings.call("_on_fullscreen_toggled", false)
	assert_true(status.text.contains("Fullscreen"))
	settings.call("_save")
	assert_eq(status.text, "Settings saved.")
	var saved: Dictionary = GameState.save_service.load_profile()
	var saved_settings: Dictionary = saved.get("settings", {})
	assert_in_delta(float(saved_settings.get("mouse_sensitivity", 0.0)), 1.5, 0.001)
	assert_false(bool(saved_settings.get("fullscreen", true)))
	var back_btn := settings.find_child("BackToHubButton", true, false) as Button
	back_btn.pressed.emit()
	assert_eq(str(settings.get_meta("last_scene_target", "")), "res://game/src/ui/hub.tscn")
	settings.free()


func test_boot_layout_uses_theme_and_mentions_active_operative() -> void:
	var boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	boot.call("_build_ui")
	assert_is_not_null(boot.theme)
	assert_is_not_null(boot.find_child("Backdrop", true, false))
	var play := boot.find_child("PlayButton", true, false) as Button
	assert_is_not_null(play)
	assert_is_not_null(boot.find_child("LobbyButton", true, false))
	assert_is_not_null(boot.find_child("SettingsButton", true, false))
	assert_is_not_null(boot.find_child("CheckUpdatesButton", true, false))
	var update_btn := boot.find_child("UpdateRestartButton", true, false) as Button
	assert_is_not_null(update_btn)
	assert_true(update_btn.disabled)
	assert_is_not_null(boot.find_child("QuitButton", true, false))
	var preview := boot.find_child("BootModelPreview", true, false) as MercenaryModelPreview
	assert_is_not_null(preview)
	assert_true(preview.visible)
	assert_eq(preview.get_merc(), GameState.get_active_merc())
	assert_true(preview.is_using_models())
	var summary := boot.find_child("BootOperativeSummary", true, false) as Label
	assert_true(summary.text != "")
	play.pressed.emit()
	assert_eq(str(boot.get_meta("last_scene_target", "")), "res://game/src/ui/hub.tscn")
	boot.free()

	GameState.roster.clear()
	GameState.selected_merc_uuid = ""
	var empty_boot: Control = (load("res://game/src/ui/boot.tscn") as PackedScene).instantiate() as Control
	empty_boot.call("_build_ui")
	var empty_preview := empty_boot.find_child("BootModelPreview", true, false) as MercenaryModelPreview
	assert_false(empty_preview.visible)
	var empty_summary := empty_boot.find_child("BootOperativeSummary", true, false) as Label
	assert_true(empty_summary.text.contains("NO OPERATIVE"))
	empty_boot.free()


func test_results_shows_rewards_player_progression_and_specialization_unlock() -> void:
	GameState.roster.clear()
	var merc := MercenaryData.new("reward-merc", "vanguard", "common", 4)
	merc.xp = 700
	merc.state = "extracted"
	merc.name = "Ada Falk"
	merc.callsign = "Ghost"
	GameState.roster.append(merc)
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.active_contract = ContractData.new("contract_1", "wwii", false, 1.0)
	GameState.player_xp = 60
	GameState.player_level = 1
	var summary := ProgressionRules.apply_mission_rewards(GameState.roster, "completed", 1.0, false, GameState.player_xp)
	GameState.player_xp = int(summary.get("player_xp_after", 0))
	GameState.player_level = int(summary.get("player_level_after", 1))
	GameState.last_reward_summary = summary
	GameState.last_result = "completed"
	merc.state = "active"

	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	assert_eq((results.find_child("Title", true, false) as Label).text, "MISSION COMPLETE")
	var summary_label := results.find_child("ResultSummary", true, false) as Label
	assert_true(summary_label.text.contains("CAUSE"))
	assert_true(summary_label.text.contains("OBJECTIVES"))
	var rewards_label := results.find_child("RewardSummaryLabel", true, false) as Label
	assert_is_not_null(rewards_label)
	assert_true(rewards_label.text.contains("120 XP / SURVIVOR"))
	assert_true(rewards_label.text.contains("SQUAD +120"))
	assert_true(rewards_label.text.contains("PLAYER +60"))
	assert_true(rewards_label.tooltip_text.contains("EXTRACTION FACTOR"))
	var player_label := results.find_child("PlayerProgressLabel", true, false) as Label
	assert_is_not_null(player_label)
	assert_true(player_label.text.contains("LV 1 → 2"))
	assert_true(player_label.text.contains("LEVEL UP"))
	assert_true(player_label.text.contains("+60 XP"))
	var unlocks_label := results.find_child("UnlockedSpecializationsLabel", true, false) as Label
	assert_is_not_null(unlocks_label)
	assert_true(unlocks_label.text.contains("Shield Mastery (+5% mission XP)"))
	assert_true(unlocks_label.text.contains("Ada Falk"))
	var reward_row := results.find_child("ManifestReward_reward-merc", true, false) as Label
	assert_is_not_null(reward_row)
	assert_true(reward_row.text.contains("+120 XP"))
	assert_true(reward_row.text.contains("LV 4→5"))
	assert_true(reward_row.text.contains("LEVEL UP"))
	assert_true(reward_row.text.contains("Shield Mastery (+5% mission XP)"))
	var state_row := results.find_child("ManifestState_reward-merc", true, false) as Label
	assert_is_not_null(state_row)
	assert_true(state_row.text.contains("EXTRACTED"))
	results.free()


func test_results_shows_zero_rewards_for_failed_and_aborted_outcomes() -> void:
	GameState.roster[0].xp = 40
	GameState.roster[0].level = 1
	GameState.player_xp = 40
	GameState.player_level = 1
	GameState.active_contract = ContractData.new("contract_fail", "wwii", true, 1.2)
	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(
		GameState.roster, "failed", 1.2, true, GameState.player_xp
	)
	GameState.last_result = "failed"
	var failed: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	failed.call("_ready")
	assert_eq((failed.find_child("Title", true, false) as Label).text, "MISSION FAILED")
	var failed_chip := failed.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(failed_chip), "FAILED")
	var failed_rewards := failed.find_child("RewardSummaryLabel", true, false) as Label
	assert_true(failed_rewards.text.contains("NO REWARDS"))
	assert_true(failed_rewards.text.contains("FAILED"))
	var failed_player := failed.find_child("PlayerProgressLabel", true, false) as Label
	assert_true(failed_player.text.contains("LV 1 → 1"))
	assert_true(failed_player.text.contains("+0 XP"))
	var failed_row := failed.find_child("ManifestReward_%s" % GameState.roster[0].merc_uuid, true, false) as Label
	assert_is_not_null(failed_row)
	assert_true(failed_row.text.contains("NO REWARD"))
	failed.free()

	GameState.last_reward_summary = ProgressionRules.apply_mission_rewards(
		GameState.roster, "aborted", 1.2, true, GameState.player_xp
	)
	GameState.last_result = "aborted"
	var aborted: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	aborted.call("_ready")
	assert_eq((aborted.find_child("Title", true, false) as Label).text, "MISSION ABORTED")
	var aborted_chip := aborted.find_child("ResultChip", true, false) as PanelContainer
	assert_eq(_chip_text(aborted_chip), "ABORTED")
	var aborted_rewards := aborted.find_child("RewardSummaryLabel", true, false) as Label
	assert_true(aborted_rewards.text.contains("NO REWARDS"))
	assert_true(aborted_rewards.text.contains("ABORTED"))
	aborted.free()
