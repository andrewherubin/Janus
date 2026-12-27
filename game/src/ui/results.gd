extends Control

## Mission results screen with after-action debrief and 3D squad manifest.

var _status: Label
var _reward_summary_label: Label
var _player_progress_label: Label
var _unlocked_specs_label: Label
var _next_step: Label
var _result_chip: PanelContainer
var _manifest_box: VBoxContainer
var _outcome_banner: PanelContainer
var _outcome_emblem: CommandEmblem
var _xp_bar: ProgressBar
var _deploy_again_btn: Button
var _return_hub_btn: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	var audio_manager := UITheme._audio_manager()
	if audio_manager != null and audio_manager.has_method("enter_result"):
		audio_manager.call("enter_result", str(GameState.last_result))
	var primary := _deploy_again_btn
	if primary == null or primary.disabled:
		primary = _return_hub_btn
	UITheme.request_focus(primary)


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "ResultsRoot"
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		StoryCopy.RESULTS_KICKER,
		"Mission Results",
		"Review what happened, survivor status, and the next deployment step."
	)
	var header_right := header["right"] as HBoxContainer
	_result_chip = UITheme.make_chip("REPORT", UITheme.COLOR_GOLD)
	_result_chip.name = "ResultChip"
	header_right.add_child(_result_chip)

	var outcome_accent := UITheme.COLOR_GOLD
	var outcome_result := str(GameState.last_result)
	if outcome_result == "completed":
		outcome_accent = UITheme.COLOR_SUCCESS
	elif outcome_result == "partial" or outcome_result == "aborted":
		outcome_accent = UITheme.COLOR_WARNING
	elif outcome_result == "failed" or outcome_result == "all_dead":
		outcome_accent = UITheme.COLOR_DANGER

	_outcome_banner = UITheme.make_panel("hero", 10)
	_outcome_banner.name = "OutcomeBanner"
	root.add_child(_outcome_banner)
	var banner_row := HBoxContainer.new()
	banner_row.add_theme_constant_override("separation", 12)
	_outcome_banner.add_child(banner_row)
	var banner_left := VBoxContainer.new()
	banner_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_left.add_theme_constant_override("separation", 2)
	banner_row.add_child(banner_left)

	var banner_kicker := UITheme.make_label("AFTER-ACTION REPORT", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	banner_left.add_child(banner_kicker)
	var title := UITheme.make_label("MISSION RESULTS", 27, UITheme.COLOR_GOLD, false)
	title.name = "Title"
	banner_left.add_child(title)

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

	_next_step = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT, true)
	_next_step.name = "NextStepLabel"
	banner_left.add_child(_next_step)

	var meta_row := HBoxContainer.new()
	meta_row.name = "OutcomeMetaRow"
	meta_row.add_theme_constant_override("separation", 6)
	banner_left.add_child(meta_row)
	var contract_chip := UITheme.make_chip("CONTRACT: NONE", UITheme.COLOR_MUTED)
	contract_chip.name = "ContractMetaChip"
	meta_row.add_child(contract_chip)
	var mission_chip := UITheme.make_chip("MISSION: UNASSIGNED", UITheme.COLOR_BRASS_PALE)
	mission_chip.name = "MissionMetaChip"
	meta_row.add_child(mission_chip)
	var era_chip := UITheme.make_chip("ERA: -", UITheme.COLOR_MUTED)
	era_chip.name = "EraMetaChip"
	meta_row.add_child(era_chip)
	var risk_chip := UITheme.make_chip("RISK: -", UITheme.COLOR_MUTED)
	risk_chip.name = "RiskMetaChip"
	meta_row.add_child(risk_chip)
	if GameState.active_contract != null:
		var active := GameState.active_contract
		var mission_name := _mission_name_for_contract(active.id)
		UITheme.set_chip_text(contract_chip, "CONTRACT: %s" % str(active.id).to_upper())
		UITheme.restyle_chip(contract_chip, UITheme.COLOR_GOLD)
		UITheme.set_chip_text(mission_chip, "MISSION: %s" % mission_name.to_upper())
		UITheme.restyle_chip(mission_chip, UITheme.COLOR_BRASS_PALE)
		UITheme.set_chip_text(era_chip, "ERA: %s" % str(active.era).to_upper())
		UITheme.restyle_chip(era_chip, UITheme.COLOR_MUTED)
		var risk_label := "HARD" if active.is_hard else "STANDARD"
		UITheme.set_chip_text(risk_chip, "RISK: %s  |  x%.2f" % [risk_label, active.reward_multiplier])
		UITheme.restyle_chip(risk_chip, UITheme.COLOR_DANGER if active.is_hard else UITheme.COLOR_SUCCESS)

	_outcome_emblem = UITheme.make_emblem(48.0, outcome_accent, 0.82)
	_outcome_emblem.name = "OutcomeEmblem"
	_outcome_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banner_row.add_child(_outcome_emblem)
	UITheme.restyle_panel(_outcome_banner, "hero", 10, outcome_accent)

	var body := HBoxContainer.new()
	body.name = "ResultsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITheme.SPACE_MD)
	root.add_child(body)

	# Left: debrief summary
	var left := UITheme.make_panel("panel", 11)
	left.name = "DebriefPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.08
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left.add_child(lv)
	var debrief_header := UITheme.make_section_header("Debrief", "Outcome & roster", UITheme.COLOR_GOLD)
	lv.add_child(debrief_header)
	_status = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_status.name = "ResultSummary"
	lv.add_child(_status)

	var rewards_panel := UITheme.make_panel("alt", 8)
	rewards_panel.name = "RewardsPanel"
	lv.add_child(rewards_panel)
	var rewards_v := VBoxContainer.new()
	rewards_v.add_theme_constant_override("separation", 3)
	rewards_panel.add_child(rewards_v)
	rewards_v.add_child(UITheme.make_label("REWARDS & XP", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_reward_summary_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD, true)
	_reward_summary_label.name = "RewardSummaryLabel"
	rewards_v.add_child(_reward_summary_label)

	var progression_panel := UITheme.make_panel("alt", 8)
	progression_panel.name = "ProgressionPanel"
	lv.add_child(progression_panel)
	var progression_v := VBoxContainer.new()
	progression_v.add_theme_constant_override("separation", 3)
	progression_panel.add_child(progression_v)
	progression_v.add_child(UITheme.make_label("PLAYER PROGRESSION", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_player_progress_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_player_progress_label.name = "PlayerProgressLabel"
	progression_v.add_child(_player_progress_label)
	var player_floor := ProgressionRules.total_xp_for_level(GameState.player_level)
	var player_next := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
	var player_into := maxi(0, GameState.player_xp - player_floor)
	var player_needed := maxi(1, player_next - player_floor)
	_xp_bar = UITheme.make_progress_bar(float(clampi(player_into, 0, player_needed)), float(player_needed), UITheme.COLOR_INFO, 7.0)
	_xp_bar.name = "PlayerXpBar"
	progression_v.add_child(_xp_bar)

	var unlock_panel := UITheme.make_panel("alt", 8)
	unlock_panel.name = "UnlockPanel"
	lv.add_child(unlock_panel)
	var unlock_v := VBoxContainer.new()
	unlock_v.add_theme_constant_override("separation", 3)
	unlock_panel.add_child(unlock_v)
	unlock_v.add_child(UITheme.make_label("SPECIALIZATION UNLOCKS", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_unlocked_specs_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_SUCCESS, true)
	_unlocked_specs_label.name = "UnlockedSpecializationsLabel"
	unlock_v.add_child(_unlocked_specs_label)

	# Right: squad manifest with 3D mercenary cards
	var right := UITheme.make_panel("panel", 11)
	right.name = "ManifestPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)
	var manifest_header := UITheme.make_section_header("Squad Manifest", "%d / 3" % GameState.roster.size(), UITheme.COLOR_GOLD)
	manifest_header.name = "ManifestHeader"
	rv.add_child(manifest_header)

	_manifest_box = VBoxContainer.new()
	_manifest_box.name = "RosterManifest"
	_manifest_box.add_theme_constant_override("separation", 6)
	rv.add_child(_manifest_box)

	var lines: Array[String] = []
	var result := str(GameState.last_result)
	var summary: Dictionary = GameState.last_reward_summary
	if GameState.active_contract != null:
		var mission_name := _mission_name_for_contract(GameState.active_contract.id)
		lines.append("Contract: %s (%s) - %s%s" % [
			GameState.active_contract.id,
			mission_name,
			GameState.active_contract.era.to_upper(),
			" HARD" if GameState.active_contract.is_hard else "",
		])
	var explanation := StoryCopy.outcome_explanation(result, {
		"cause_code": GameState.last_result_cause,
		"roster_empty": GameState.roster.is_empty(),
	})
	lines.append("Result: %s" % result.to_upper())
	lines.append("Cause: %s" % str(explanation.get("cause", "")))
	lines.append("Consequence: %s" % str(explanation.get("consequence", "")))
	lines.append(StoryCopy.objective_progress_text(_objective_entries()))
	var losses := _deployment_losses(result, summary)
	var roster_n := GameState.roster.size()
	var roster_noun := "mercenary" if roster_n == 1 else "mercenaries"
	lines.append("Surviving roster: %d %s." % [roster_n, roster_noun])
	lines.append(str(losses.get("line", "Mercenaries lost this deployment: none.")))
	_status.text = "\n".join(lines)
	_refresh_reward_labels(result, summary)

	if GameState.roster.is_empty():
		var empty_panel := UITheme.make_panel("inset", 12)
		empty_panel.name = "EmptyManifestPanel"
		var empty_v := VBoxContainer.new()
		empty_v.add_theme_constant_override("separation", 6)
		empty_panel.add_child(empty_v)
		var empty_emblem := UITheme.make_emblem(42.0, UITheme.COLOR_DANGER, 0.6)
		empty_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty_v.add_child(empty_emblem)
		var empty_label := UITheme.make_label(
			"No mercenaries remain.\nReturn to the Command Post and recruit a replacement on the Recruit tab before redeploying.",
			UITheme.FONT_SMALL,
			UITheme.COLOR_MUTED,
			true
		)
		empty_label.name = "EmptyManifestLabel"
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_v.add_child(empty_label)
		_manifest_box.add_child(empty_panel)
	else:
		for merc in GameState.roster:
			_manifest_box.add_child(_build_manifest_card(merc))

	_next_step.text = StoryCopy.results_next_step(result, GameState.roster.is_empty())

	var footer := HBoxContainer.new()
	footer.name = "ResultsFooter"
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	root.add_child(footer)

	var footer_hint := UITheme.make_label("Permadeath is permanent. Local saves only.", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
	footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(footer_hint)

	var back := UITheme.make_button("Return to Command", "secondary" if not GameState.roster.is_empty() else "primary", Vector2(158.0, 42.0))
	back.name = "ReturnToHubButton"
	back.tooltip_text = "Return to the tabbed command post to review the roster and recruit replacements."
	back.pressed.connect(func() -> void:
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
	)
	footer.add_child(back)
	_return_hub_btn = back

	var armory := UITheme.make_button("Deploy Again", "primary" if not GameState.roster.is_empty() else "secondary", Vector2(150.0, 42.0))
	armory.name = "DeployAgainButton"
	armory.disabled = GameState.roster.is_empty()
	armory.tooltip_text = "Open the Command Post Deploy tab to lock in a mercenary, contract and kit for the next deployment." if not armory.disabled else "Recruit a mercenary on the Recruit tab first."
	armory.pressed.connect(func() -> void:
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
	)
	footer.add_child(armory)
	_deploy_again_btn = armory

	var has_net := false
	if is_inside_tree():
		var mp: MultiplayerAPI = multiplayer
		has_net = mp != null and mp.multiplayer_peer != null and SessionNet.players.size() > 0
	if has_net:
		var lobby := UITheme.make_button("Return to Lobby", "secondary", Vector2(150.0, 42.0))
		lobby.name = "ReturnToLobbyButton"
		lobby.tooltip_text = "Rejoin the LAN lobby with your squad."
		lobby.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/lobby.tscn"))
		footer.add_child(lobby)
	UITheme.play_entrance(root, 0.0, 0.18)


func _objective_entries() -> Array:
	var entries: Array = []
	for obj in GameState.objectives:
		if obj == null:
			continue
		entries.append({
			"kind": str(obj.kind),
			"description": str(obj.description),
			"completed": obj.is_completed(),
			"optional": bool(obj.optional),
		})
	return entries


func _deployment_losses(result: String, summary: Dictionary) -> Dictionary:
	var deaths := 0
	var names: Array = []
	var entries: Array = []
	if typeof(summary.get("mercenaries")) == TYPE_ARRAY:
		entries = summary.get("mercenaries")
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if str(entry.get("state", "")) == "dead":
			deaths += 1
			if names.is_empty():
				names.append(_merc_display_name(str(entry.get("uuid", ""))))
	if typeof(summary.get("lost_mercenaries")) == TYPE_ARRAY:
		var recorded: Array = summary.get("lost_mercenaries")
		if not recorded.is_empty():
			names = recorded.duplicate()
	return {
		"deaths": deaths,
		"line": StoryCopy.mercenary_loss_line(names, deaths, result),
	}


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
		var defense_bonus_pct := int(round(float(summary.get("bonus_xp_percent", 0.0)) * 100.0))
		if defense_bonus_pct > 0:
			_reward_summary_label.text += "\nDefense bonus: +%d%% mission XP earned." % defense_bonus_pct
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
	if _xp_bar != null:
		_xp_bar.max_value = float(needed_next)
		_xp_bar.value = float(clampi(into_next, 0, needed_next))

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
	var card := UITheme.make_panel("card", 6)
	card.name = "ManifestCard_%s" % merc.merc_uuid
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	card.add_child(row)

	var accent := IdentityRules.class_accent(merc.class_type)
	var preview := MercenaryModelPreview.new()
	preview.name = "ManifestModel"
	preview.compact = true
	preview.custom_minimum_size = Vector2(54.0, 60.0)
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
	_style_manifest_card(card, state_color)
	return card


func _style_manifest_card(card: PanelContainer, accent: Color) -> void:
	if card == null:
		return
	var style := UITheme.panel_box(UITheme.COLOR_CARD, UITheme.COLOR_BORDER_SOFT, 1, 7, 6)
	style.border_width_left = 4
	style.border_color = accent
	style.border_width_top = 1
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0.0, 2.0)
	card.add_theme_stylebox_override("panel", style)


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
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
