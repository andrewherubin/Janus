extends Control

## Mission results screen with after-action debrief and 3D squad manifest.

var _status: Label
var _reward_summary_label: Label
var _player_progress_label: Label
var _unlocked_specs_label: Label
var _next_step: Label
var _result_chip: PanelContainer
var _manifest_box: VBoxContainer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"After-Action Report // Debrief",
		"Mission Results",
		"Review the outcome, survivor status, and next deployment step."
	)
	var header_right := header["right"] as HBoxContainer
	_result_chip = UITheme.make_chip("REPORT", UITheme.COLOR_GOLD)
	_result_chip.name = "ResultChip"
	header_right.add_child(_result_chip)

	var result_panel := UITheme.make_panel("hero", 16)
	root.add_child(result_panel)
	var result_v := VBoxContainer.new()
	result_v.add_theme_constant_override("separation", 4)
	result_panel.add_child(result_v)

	var title := UITheme.make_label("MISSION RESULTS", 32, UITheme.COLOR_GOLD, false)
	title.name = "Title"
	result_v.add_child(title)

	var result_var := str(GameState.last_result)
	if result_var == "completed":
		title.text = "MISSION COMPLETE"
		title.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS)
		UITheme.set_chip_text(_result_chip, "COMPLETED")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_SUCCESS)
	elif result_var == "partial":
		title.text = "PARTIAL EXTRACTION"
		title.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
		UITheme.set_chip_text(_result_chip, "PARTIAL")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_WARNING)
	elif result_var == "aborted":
		title.text = "MISSION ABORTED"
		title.add_theme_color_override("font_color", Color(0.95, 0.70, 0.30, 1.0))
		UITheme.set_chip_text(_result_chip, "ABORTED")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_WARNING)
	elif result_var == "failed":
		title.text = "MISSION FAILED"
		title.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		UITheme.set_chip_text(_result_chip, "FAILED")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_DANGER)
	elif result_var == "all_dead":
		title.text = "KIA - MISSION FAILED"
		title.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		UITheme.set_chip_text(_result_chip, "ALL DEAD")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_DANGER)
	else:
		UITheme.set_chip_text(_result_chip, result_var.to_upper())
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_MUTED)

	_next_step = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD, true)
	_next_step.name = "NextStepLabel"
	result_v.add_child(_next_step)

	var body := HBoxContainer.new()
	body.name = "ResultsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITheme.SPACE_MD)
	root.add_child(body)

	# Left: debrief summary
	var left := UITheme.make_panel("panel", 16)
	left.name = "DebriefPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.08
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_title("Debrief"))
	_status = UITheme.make_label("", UITheme.FONT_BODY, UITheme.COLOR_TEXT, true)
	_status.name = "ResultSummary"
	lv.add_child(_status)
	_reward_summary_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD, true)
	_reward_summary_label.name = "RewardSummaryLabel"
	lv.add_child(_reward_summary_label)
	_player_progress_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_player_progress_label.name = "PlayerProgressLabel"
	lv.add_child(_player_progress_label)
	_unlocked_specs_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_SUCCESS, true)
	_unlocked_specs_label.name = "UnlockedSpecializationsLabel"
	lv.add_child(_unlocked_specs_label)

	# Right: squad manifest with 3D mercenary cards
	var right := UITheme.make_panel("panel", 16)
	right.name = "ManifestPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)
	var manifest_title_row := HBoxContainer.new()
	rv.add_child(manifest_title_row)
	var manifest_title := UITheme.make_section_title("Squad Manifest")
	manifest_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	manifest_title_row.add_child(manifest_title)
	var roster_count := UITheme.make_label("%d / 3" % GameState.roster.size(), UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	roster_count.size_flags_vertical = Control.SIZE_SHRINK_END
	manifest_title_row.add_child(roster_count)

	_manifest_box = VBoxContainer.new()
	_manifest_box.name = "RosterManifest"
	_manifest_box.add_theme_constant_override("separation", 8)
	rv.add_child(_manifest_box)

	var lines: Array[String] = []
	var result := str(GameState.last_result)
	var summary: Dictionary = GameState.last_reward_summary
	if GameState.active_contract != null:
		var mission_name := _mission_name_for_contract(GameState.active_contract.id)
		lines.append("Contract: %s (%s)" % [GameState.active_contract.id, mission_name])
		lines.append("Era: %s  |  Hard: %s" % [GameState.active_contract.era.to_upper(), str(GameState.active_contract.is_hard)])
	match result:
		"completed":
			lines.append("Result: COMPLETED")
			lines.append("All objectives completed. Team extracted. Survivors gained XP.")
		"partial":
			lines.append("Result: PARTIAL")
			lines.append("Partial extraction: only extracted survivors gained XP.")
		"aborted":
			lines.append("Result: ABORTED")
			lines.append("Mission aborted. No rewards gained.")
		"failed":
			lines.append("Result: FAILED")
			lines.append("Mission failed. No rewards gained.")
		"all_dead":
			lines.append("Result: ALL DEAD")
			lines.append("All mercenaries were lost. No rewards gained. Recruit a replacement before deploying.")
		_:
			lines.append("Result: %s" % result)
	lines.append("")
	var roster_n := GameState.roster.size()
	var roster_noun := "mercenary" if roster_n == 1 else "mercenaries"
	lines.append("Surviving roster: %d %s." % [roster_n, roster_noun])
	_status.text = "\n".join(lines)
	_refresh_reward_labels(result, summary)

	if GameState.roster.is_empty():
		var empty_label := UITheme.make_label(
			"No mercenaries remain.\nReturn to Hub and recruit a replacement mercenary before redeploying.",
			UITheme.FONT_SMALL,
			UITheme.COLOR_MUTED,
			true
		)
		empty_label.name = "EmptyManifestLabel"
		_manifest_box.add_child(empty_label)
	else:
		for merc in GameState.roster:
			_manifest_box.add_child(_build_manifest_card(merc))

	if GameState.roster.is_empty():
		_next_step.text = "NEXT STEP: Return to Hub and recruit a replacement mercenary."
	elif result == "completed" or result == "partial":
		_next_step.text = "NEXT STEP: Return to Hub or Armory to review survivors and deploy another contract."
	else:
		_next_step.text = "NEXT STEP: Return to Hub, check roster and gear, then redeploy when ready."

	var footer := HBoxContainer.new()
	footer.name = "ResultsFooter"
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	root.add_child(footer)

	var back := UITheme.make_button("Return to Hub", "primary", Vector2(150.0, 40.0))
	back.name = "ReturnToHubButton"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	footer.add_child(back)

	var armory := UITheme.make_button("Deploy Again (Armory)", "secondary", Vector2(180.0, 40.0))
	armory.name = "DeployAgainButton"
	armory.disabled = GameState.roster.is_empty()
	armory.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/armory.tscn"))
	footer.add_child(armory)

	var has_net := false
	if is_inside_tree():
		var mp: MultiplayerAPI = multiplayer
		has_net = mp != null and mp.multiplayer_peer != null and SessionNet.players.size() > 0
	if has_net:
		var lobby := UITheme.make_button("Return to Lobby", "secondary", Vector2(150.0, 40.0))
		lobby.name = "ReturnToLobbyButton"
		lobby.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
		footer.add_child(lobby)


func _refresh_reward_labels(result: String, summary: Dictionary) -> void:
	if summary.is_empty():
		if result == "completed" or result == "partial":
			_reward_summary_label.text = "Rewards: no reward record found for this deployment."
		else:
			_reward_summary_label.text = "Rewards: none - %s deployments grant no XP or level-ups." % result
		var player_floor := ProgressionRules.total_xp_for_level(GameState.player_level)
		var player_next := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
		var player_into := maxi(0, GameState.player_xp - player_floor)
		var player_needed := maxi(1, player_next - player_floor)
		_player_progress_label.text = "Player Level %d  |  Player XP %d (%d / %d to next level)" % [
			GameState.player_level, GameState.player_xp, player_into, player_needed,
		]
		_unlocked_specs_label.text = "New specializations unlocked: none."
		return

	var rewarded := bool(summary.get("rewarded", false))
	var outcome_text := str(summary.get("outcome", result))
	if rewarded:
		var hard_text := " hard" if bool(summary.get("is_hard", false)) else ""
		var base_xp := int(summary.get("merc_base_xp", 0))
		var total_merc_xp := int(summary.get("total_merc_xp", 0))
		var total_player_xp := int(summary.get("total_player_xp", 0))
		_reward_summary_label.text = "Rewards: %d base XP per extracted survivor (base %d, contract x%.2f%s, extraction factor %.2f).\nSquad XP gained: %d  |  Player XP gained: %d" % [
			base_xp,
			int(ProgressionRules.BASE_MISSION_XP),
			float(summary.get("reward_multiplier", 1.0)),
			hard_text,
			float(summary.get("mission_factor", 0.0)),
			total_merc_xp,
			total_player_xp,
		]
	else:
		_reward_summary_label.text = "Rewards: none - %s deployments grant no mercenary XP, no player XP, and no level-ups." % outcome_text

	var before_level := int(summary.get("player_level_before", GameState.player_level))
	var after_level := int(summary.get("player_level_after", GameState.player_level))
	var xp_before := int(summary.get("player_xp_before", GameState.player_xp))
	var xp_after := int(summary.get("player_xp_after", GameState.player_xp))
	var xp_gained := int(summary.get("player_xp_gained", 0))
	var level_text := "Player Level %d -> %d" % [before_level, after_level]
	if after_level > before_level:
		level_text = "Player Level %d -> %d (LEVEL UP!)" % [before_level, after_level]
	var next_floor := ProgressionRules.total_xp_for_level(after_level)
	var next_total := ProgressionRules.total_xp_for_level(after_level + 1)
	var into_next := maxi(0, xp_after - next_floor)
	var needed_next := maxi(1, next_total - next_floor)
	_player_progress_label.text = "%s  |  Player XP %d -> %d (+%d)  |  Next level: %d / %d XP" % [
		level_text, xp_before, xp_after, xp_gained, into_next, needed_next,
	]

	var unlock_lines: Array[String] = []
	var merc_entries: Array = summary.get("mercenaries", [])
	for entry_variant in merc_entries:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		var newly: Array = entry.get("newly_unlocked_specializations", [])
		if newly.is_empty():
			continue
		var merc_name := _merc_display_name(str(entry.get("uuid", "")))
		for spec_id in newly:
			unlock_lines.append("%s: %s" % [
				merc_name,
				_specialization_effect_text(str(spec_id)),
			])
	if unlock_lines.is_empty():
		_unlocked_specs_label.text = "New specializations unlocked: none."
	else:
		_unlocked_specs_label.text = "New specializations unlocked:\n" + "\n".join(unlock_lines)


func _merc_display_name(merc_uuid: String) -> String:
	for merc in GameState.roster:
		if merc.merc_uuid == merc_uuid:
			return merc.display_name()
	return merc_uuid if merc_uuid != "" else "Mercenary"


func _specialization_effect_text(spec_id: String) -> String:
	var effect := ProgressionRules.get_specialization_effect(spec_id)
	var percent := int(effect.get("xp_bonus_percent", 0))
	if percent > 0:
		return "%s (+%d%% mission XP)" % [str(effect.get("name", spec_id)), percent]
	return str(effect.get("name", spec_id))


func _reward_entry_for(merc_uuid: String) -> Dictionary:
	var summary: Dictionary = GameState.last_reward_summary
	var entries: Array = summary.get("mercenaries", [])
	for entry_variant in entries:
		if typeof(entry_variant) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_variant
		if str(entry.get("uuid", "")) == merc_uuid:
			return entry
	return {}


func _build_manifest_card(merc: MercenaryData) -> PanelContainer:
	var card := UITheme.make_panel("card", 8)
	card.name = "ManifestCard_%s" % merc.merc_uuid
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var accent := IdentityRules.class_accent(merc.class_type)
	var preview := MercenaryModelPreview.new()
	preview.name = "ManifestModel"
	preview.compact = true
	preview.custom_minimum_size = Vector2(66.0, 76.0)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(preview)
	preview.set_merc(merc)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)

	var active_tag := "  [ACTIVE]" if merc.merc_uuid == GameState.selected_merc_uuid else ""
	var name_label := UITheme.make_label("%s%s" % [merc.display_name(), active_tag], 15, UITheme.COLOR_GOLD_BRIGHT if active_tag != "" else UITheme.COLOR_TEXT, false)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(name_label)
	var role_label := UITheme.make_label("%s  |  Lv %d  |  %s" % [IdentityRules.role_title(merc.class_type), merc.level, merc.rarity.capitalize()], UITheme.FONT_MICRO, accent, false)
	info.add_child(role_label)
	var reward_entry := _reward_entry_for(merc.merc_uuid)
	var outcome_state := str(reward_entry.get("state", merc.state))
	var state_color := UITheme.COLOR_SUCCESS
	if outcome_state == "dead":
		state_color = UITheme.COLOR_DANGER
	elif outcome_state == "extracted":
		state_color = UITheme.COLOR_WARNING
	var state_label := UITheme.make_label("HP %d/%d  |  XP %d  |  %s" % [merc.health, merc.max_health, merc.xp, outcome_state.capitalize()], UITheme.FONT_MICRO, state_color, false)
	state_label.name = "ManifestState_%s" % merc.merc_uuid
	info.add_child(state_label)
	var reward_text := "Reward: none"
	var reward_color := UITheme.COLOR_MUTED
	if reward_entry.is_empty():
		reward_text = "Reward: no reward record"
	elif int(reward_entry.get("xp_gained", 0)) > 0 or int(reward_entry.get("level_after", merc.level)) > int(reward_entry.get("level_before", merc.level)):
		var gained := int(reward_entry.get("xp_gained", 0))
		var level_before := int(reward_entry.get("level_before", merc.level))
		var level_after := int(reward_entry.get("level_after", merc.level))
		reward_text = "Reward: +%d XP  |  Lv %d -> %d" % [gained, level_before, level_after]
		reward_color = UITheme.COLOR_GOLD
		if level_after > level_before:
			reward_text += "  (LEVEL UP!)"
			reward_color = UITheme.COLOR_SUCCESS
		var newly: Array = reward_entry.get("newly_unlocked_specializations", [])
		if not newly.is_empty():
			var unlock_names: Array[String] = []
			for spec_id in newly:
				unlock_names.append(_specialization_effect_text(str(spec_id)))
			reward_text += "  |  Unlocked: %s" % ", ".join(unlock_names)
	elif bool(reward_entry.get("extracted", false)):
		reward_text = "Reward: +0 XP (no reward)"
	else:
		reward_text = "Reward: none (not extracted)"
	var reward_label := UITheme.make_label(reward_text, UITheme.FONT_MICRO, reward_color, true)
	reward_label.name = "ManifestReward_%s" % merc.merc_uuid
	info.add_child(reward_label)
	return card


func _mission_name_for_contract(contract_id: String) -> String:
	var content := ContentService.new()
	var era := "wwii"
	var mission_id := ""
	if GameState.active_contract != null and str(GameState.active_contract.id) == contract_id:
		mission_id = str(GameState.active_contract.mission_id)
		era = str(GameState.active_contract.era)
	var mission: Dictionary = content.get_mission_for_contract(mission_id, contract_id, era)
	if mission.is_empty():
		return "Mission"
	return str(mission.get("name", "Mission"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
