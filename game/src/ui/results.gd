extends Control

## Mission results screen: dominant outcome + squad visuals, concise debrief
## stats and rewards, 3D squad manifest cards and context-aware primary action.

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
var _objective_bar: ProgressBar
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
	root.add_theme_constant_override("separation", 7)
	margin.add_child(root)

	var outcome_accent := UITheme.COLOR_GOLD
	var outcome_result := str(GameState.last_result)
	if outcome_result == "completed":
		outcome_accent = UITheme.COLOR_SUCCESS
	elif outcome_result == "partial" or outcome_result == "aborted":
		outcome_accent = UITheme.COLOR_WARNING
	elif outcome_result == "failed" or outcome_result == "all_dead":
		outcome_accent = UITheme.COLOR_DANGER

	_outcome_banner = UITheme.make_panel("hero", 9)
	_outcome_banner.name = "OutcomeBanner"
	root.add_child(_outcome_banner)
	var banner_row := HBoxContainer.new()
	banner_row.add_theme_constant_override("separation", 11)
	_outcome_banner.add_child(banner_row)
	_outcome_emblem = UITheme.make_emblem(58.0, outcome_accent, 0.88)
	_outcome_emblem.name = "OutcomeEmblem"
	_outcome_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banner_row.add_child(_outcome_emblem)

	var banner_left := VBoxContainer.new()
	banner_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_left.add_theme_constant_override("separation", 2)
	banner_row.add_child(banner_left)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	banner_left.add_child(top_row)
	var banner_kicker := UITheme.make_label("AFTER-ACTION REPORT", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	banner_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(banner_kicker)
	_result_chip = UITheme.make_chip("REPORT", UITheme.COLOR_GOLD)
	_result_chip.name = "ResultChip"
	top_row.add_child(_result_chip)

	var title := UITheme.make_label("MISSION RESULTS", 25, UITheme.COLOR_GOLD, false)
	title.name = "Title"
	banner_left.add_child(title)

	var result_var := str(GameState.last_result)
	if result_var == "completed":
		title.text = "MISSION COMPLETE"
		title.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
		UITheme.set_chip_text(_result_chip, "COMPLETED")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_SUCCESS)
	elif result_var == "partial":
		title.text = "PARTIAL EXTRACTION"
		title.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		UITheme.set_chip_text(_result_chip, "PARTIAL")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_WARNING)
	elif result_var == "aborted":
		title.text = "MISSION ABORTED"
		title.add_theme_color_override("font_color", UITheme.accessibility_text_color(Color(0.95, 0.70, 0.30, 1.0)))
		UITheme.set_chip_text(_result_chip, "ABORTED")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_WARNING)
	elif result_var == "failed":
		title.text = "MISSION FAILED"
		title.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		UITheme.set_chip_text(_result_chip, "FAILED")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_DANGER)
	elif result_var == "all_dead":
		title.text = "KIA - MISSION FAILED"
		title.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		UITheme.set_chip_text(_result_chip, "ALL DEAD")
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_DANGER)
	else:
		UITheme.set_chip_text(_result_chip, result_var.to_upper())
		UITheme.restyle_chip(_result_chip, UITheme.COLOR_MUTED)

	_next_step = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD_BRIGHT, false)
	_next_step.name = "NextStepLabel"
	banner_left.add_child(_next_step)

	var meta_row := HBoxContainer.new()
	meta_row.name = "OutcomeMetaRow"
	meta_row.add_theme_constant_override("separation", 5)
	banner_left.add_child(meta_row)
	var contract_chip := UITheme.make_chip("NO CONTRACT", UITheme.COLOR_MUTED)
	contract_chip.name = "ContractMetaChip"
	meta_row.add_child(contract_chip)
	var mission_chip := UITheme.make_chip("UNASSIGNED", UITheme.COLOR_BRASS_PALE)
	mission_chip.name = "MissionMetaChip"
	meta_row.add_child(mission_chip)
	var era_chip := UITheme.make_chip("-", UITheme.COLOR_MUTED)
	era_chip.name = "EraMetaChip"
	meta_row.add_child(era_chip)
	var risk_chip := UITheme.make_chip("-", UITheme.COLOR_MUTED)
	risk_chip.name = "RiskMetaChip"
	meta_row.add_child(risk_chip)
	var side_chip := UITheme.make_chip("-", UITheme.COLOR_MUTED)
	side_chip.name = "ResultSideChip"
	meta_row.add_child(side_chip)
	if GameState.active_contract != null:
		var active := GameState.active_contract
		var mission_name := _mission_name_for_contract(active.id)
		UITheme.set_chip_text(contract_chip, str(active.id).to_upper())
		UITheme.restyle_chip(contract_chip, UITheme.COLOR_GOLD)
		UITheme.set_chip_text(mission_chip, mission_name.to_upper())
		UITheme.restyle_chip(mission_chip, UITheme.COLOR_BRASS_PALE)
		UITheme.set_chip_text(era_chip, str(active.era).to_upper())
		UITheme.restyle_chip(era_chip, UITheme.COLOR_MUTED)
		var risk_label := "HARD" if active.is_hard else "STANDARD"
		UITheme.set_chip_text(risk_chip, "%s · x%.2f" % [risk_label, active.reward_multiplier])
		UITheme.restyle_chip(risk_chip, UITheme.COLOR_DANGER if active.is_hard else UITheme.COLOR_SUCCESS)
		UITheme.set_chip_text(side_chip, ContractRules.side_short_label(active))
		UITheme.restyle_chip(side_chip, ContractRules.side_color_for_contract(active))

	UITheme.restyle_panel(_outcome_banner, "hero", 9, outcome_accent)

	var body := HBoxContainer.new()
	body.name = "ResultsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	root.add_child(body)

	var left := UITheme.make_panel("panel", 9)
	left.name = "DebriefPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.02
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_header("Debrief", "", UITheme.COLOR_GOLD))
	_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_status.name = "ResultSummary"
	_status.add_theme_constant_override("line_spacing", 2)
	lv.add_child(_status)
	var completed_objectives := 0
	for obj in GameState.objectives:
		if obj != null and obj.is_completed():
			completed_objectives += 1
	_objective_bar = UITheme.make_progress_bar(
		float(completed_objectives),
		float(maxi(1, GameState.objectives.size())),
		UITheme.COLOR_SUCCESS,
		5.0
	)
	_objective_bar.name = "ObjectiveProgressBar"
	lv.add_child(_objective_bar)

	var rewards_panel := UITheme.make_panel("alt", 7)
	rewards_panel.name = "RewardsPanel"
	lv.add_child(rewards_panel)
	var rewards_v := VBoxContainer.new()
	rewards_v.add_theme_constant_override("separation", 2)
	rewards_panel.add_child(rewards_v)
	var rewards_head := HBoxContainer.new()
	rewards_head.add_theme_constant_override("separation", 5)
	rewards_v.add_child(rewards_head)
	var reward_glyph := UITheme.make_glyph("star", 13.0, UITheme.COLOR_GOLD, 0.9)
	reward_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rewards_head.add_child(reward_glyph)
	rewards_head.add_child(UITheme.make_label("REWARDS", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_reward_summary_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD, true)
	_reward_summary_label.name = "RewardSummaryLabel"
	rewards_v.add_child(_reward_summary_label)

	var progression_panel := UITheme.make_panel("alt", 7)
	progression_panel.name = "ProgressionPanel"
	lv.add_child(progression_panel)
	var progression_v := VBoxContainer.new()
	progression_v.add_theme_constant_override("separation", 2)
	progression_panel.add_child(progression_v)
	var prog_head := HBoxContainer.new()
	prog_head.add_theme_constant_override("separation", 5)
	progression_v.add_child(prog_head)
	var prog_glyph := UITheme.make_glyph("chevrons_up", 13.0, UITheme.COLOR_INFO, 0.9)
	prog_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_head.add_child(prog_glyph)
	prog_head.add_child(UITheme.make_label("PLAYER", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_player_progress_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_player_progress_label.name = "PlayerProgressLabel"
	progression_v.add_child(_player_progress_label)
	var player_floor := ProgressionRules.total_xp_for_level(GameState.player_level)
	var player_next := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
	var player_into := maxi(0, GameState.player_xp - player_floor)
	var player_needed := maxi(1, player_next - player_floor)
	_xp_bar = UITheme.make_progress_bar(float(clampi(player_into, 0, player_needed)), float(player_needed), UITheme.COLOR_INFO, 6.0)
	_xp_bar.name = "PlayerXpBar"
	progression_v.add_child(_xp_bar)

	var unlock_panel := UITheme.make_panel("alt", 7)
	unlock_panel.name = "UnlockPanel"
	lv.add_child(unlock_panel)
	var unlock_v := VBoxContainer.new()
	unlock_v.add_theme_constant_override("separation", 2)
	unlock_panel.add_child(unlock_v)
	var unlock_head := HBoxContainer.new()
	unlock_head.add_theme_constant_override("separation", 5)
	unlock_v.add_child(unlock_head)
	var unlock_glyph := UITheme.make_glyph("shield", 13.0, UITheme.COLOR_SUCCESS, 0.9)
	unlock_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unlock_head.add_child(unlock_glyph)
	unlock_head.add_child(UITheme.make_label("UNLOCKS", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_unlocked_specs_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_unlocked_specs_label.name = "UnlockedSpecializationsLabel"
	unlock_v.add_child(_unlocked_specs_label)

	var right := UITheme.make_panel("panel", 9)
	right.name = "ManifestPanel"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.04
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	var manifest_header := UITheme.make_section_header("Squad Manifest", "%d / 3" % GameState.roster.size(), UITheme.COLOR_GOLD)
	manifest_header.name = "ManifestHeader"
	rv.add_child(manifest_header)
	_manifest_box = VBoxContainer.new()
	_manifest_box.name = "RosterManifest"
	_manifest_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_manifest_box.add_theme_constant_override("separation", 5)
	rv.add_child(_manifest_box)

	var lines: Array[String] = []
	var result := str(GameState.last_result)
	var summary: Dictionary = GameState.last_reward_summary
	var explanation := StoryCopy.outcome_explanation(result, {
		"cause_code": GameState.last_result_cause,
		"roster_empty": GameState.roster.is_empty(),
	})
	var objective_text := StoryCopy.objective_progress_text(_objective_entries())
	objective_text = objective_text.replace("Objectives: ", "")
	objective_text = objective_text.replace(" - remaining: ", " · ")
	objective_text = objective_text.replace(" - all secured.", " · ALL SECURED")
	objective_text = objective_text.replace("none recorded for this deployment.", "NONE")
	var losses := _deployment_losses(result, summary)
	var lost_names: Array = losses.get("names", [])
	var deaths := int(losses.get("deaths", 0))
	var lost_text := "NONE"
	if result == "all_dead":
		lost_text = "ENTIRE ROSTER"
	elif deaths > 0:
		if not lost_names.is_empty():
			var clean_lost: Array[String] = []
			for raw_name in lost_names:
				clean_lost.append(str(raw_name))
			lost_text = ", ".join(clean_lost)
		else:
			lost_text = str(deaths)
	lines.append("CAUSE  %s" % str(explanation.get("cause", "")))
	lines.append(str(explanation.get("consequence", "")))
	lines.append("OBJECTIVES  %s" % objective_text)
	lines.append("ROSTER  %d/3 · LOST  %s" % [GameState.roster.size(), lost_text])
	_status.text = "\n".join(lines)
	_refresh_reward_labels(result, summary)

	if GameState.roster.is_empty():
		var empty_panel := UITheme.make_panel("inset", 12)
		empty_panel.name = "EmptyManifestPanel"
		empty_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var empty_v := VBoxContainer.new()
		empty_v.alignment = BoxContainer.ALIGNMENT_CENTER
		empty_v.add_theme_constant_override("separation", 6)
		empty_panel.add_child(empty_v)
		var empty_emblem := UITheme.make_emblem(54.0, UITheme.COLOR_DANGER, 0.65)
		empty_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty_v.add_child(empty_emblem)
		var empty_label := UITheme.make_label("NO OPERATIVES", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, false)
		empty_label.name = "EmptyManifestLabel"
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_v.add_child(empty_label)
		_manifest_box.add_child(empty_panel)
	else:
		for merc in GameState.roster:
			_manifest_box.add_child(_build_manifest_card(merc))

	var next_text := ""
	if GameState.roster.is_empty():
		next_text = "NEXT · RECRUIT A REPLACEMENT"
	elif result != "completed":
		next_text = "NEXT · REDEPLOY WHEN READY"
	_next_step.text = next_text
	_next_step.visible = next_text != ""

	var footer := HBoxContainer.new()
	footer.name = "ResultsFooter"
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 7)
	root.add_child(footer)

	var back := UITheme.make_button("Return to Command", "secondary" if not GameState.roster.is_empty() else "primary", Vector2(150.0, 38.0))
	back.name = "ReturnToHubButton"
	back.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	back.tooltip_text = "Command Post"
	back.pressed.connect(func() -> void:
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
	)
	footer.add_child(back)
	_return_hub_btn = back

	var armory := UITheme.make_button("Deploy Again", "primary" if not GameState.roster.is_empty() else "secondary", Vector2(136.0, 38.0))
	armory.name = "DeployAgainButton"
	armory.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	armory.disabled = GameState.roster.is_empty()
	armory.tooltip_text = "Deploy from Command Post" if not armory.disabled else "Recruit first"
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
		var lobby := UITheme.make_button("Return to Lobby", "secondary", Vector2(132.0, 38.0))
		lobby.name = "ReturnToLobbyButton"
		lobby.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
		lobby.tooltip_text = "Return to LAN lobby"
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
		"names": names,
		"line": StoryCopy.mercenary_loss_line(names, deaths, result),
	}


func _refresh_reward_labels(result: String, summary: Dictionary) -> void:
	if summary.is_empty():
		if result == "completed" or result == "partial":
			_reward_summary_label.text = "NO REWARD RECORD"
		else:
			_reward_summary_label.text = "NO REWARDS"
		_reward_summary_label.tooltip_text = ""
		var player_floor := ProgressionRules.total_xp_for_level(GameState.player_level)
		var player_next := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
		var player_into := maxi(0, GameState.player_xp - player_floor)
		var player_needed := maxi(1, player_next - player_floor)
		_player_progress_label.text = "LV %d · %d/%d XP" % [
			GameState.player_level, player_into, player_needed,
		]
		_unlocked_specs_label.text = "NONE"
		return

	var rewarded := bool(summary.get("rewarded", false))
	var outcome_text := str(summary.get("outcome", result))
	if rewarded:
		var hard_text := " HARD" if bool(summary.get("is_hard", false)) else ""
		var base_xp := int(summary.get("merc_base_xp", 0))
		var total_merc_xp := int(summary.get("total_merc_xp", 0))
		var total_player_xp := int(summary.get("total_player_xp", 0))
		var mult := float(summary.get("reward_multiplier", 1.0))
		var factor := float(summary.get("mission_factor", 0.0))
		_reward_summary_label.text = "%d XP / SURVIVOR · x%.2f%s · SQUAD +%d · PLAYER +%d" % [
			base_xp,
			mult,
			hard_text,
			total_merc_xp,
			total_player_xp,
		]
		_reward_summary_label.tooltip_text = "BASE %d · CONTRACT x%.2f%s · EXTRACTION FACTOR %.2f" % [
			int(ProgressionRules.BASE_MISSION_XP),
			mult,
			hard_text,
			factor,
		]
		var defense_bonus_pct := int(round(float(summary.get("bonus_xp_percent", 0.0)) * 100.0))
		if defense_bonus_pct > 0:
			_reward_summary_label.text += " · DEF +%d%%" % defense_bonus_pct
	else:
		_reward_summary_label.text = "NO REWARDS · %s" % outcome_text.to_upper()
		_reward_summary_label.tooltip_text = "Zero XP and no level-ups"

	var before_level := int(summary.get("player_level_before", GameState.player_level))
	var after_level := int(summary.get("player_level_after", GameState.player_level))
	var xp_after := int(summary.get("player_xp_after", GameState.player_xp))
	var xp_gained := int(summary.get("player_xp_gained", 0))
	var level_part := "LV %d → %d" % [before_level, after_level]
	if after_level > before_level:
		level_part += " · LEVEL UP"
	var next_floor := ProgressionRules.total_xp_for_level(after_level)
	var next_total := ProgressionRules.total_xp_for_level(after_level + 1)
	var into_next := maxi(0, xp_after - next_floor)
	var needed_next := maxi(1, next_total - next_floor)
	_player_progress_label.text = "%s · +%d XP · %d/%d" % [level_part, xp_gained, into_next, needed_next]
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
		_unlocked_specs_label.text = "NONE"
	else:
		_unlocked_specs_label.text = "\n".join(unlock_lines)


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
	var card := UITheme.make_panel("card", 5)
	card.name = "ManifestCard_%s" % merc.merc_uuid
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var accent := IdentityRules.class_accent(merc.class_type)
	var preview := MercenaryModelPreview.new()
	preview.name = "ManifestModel"
	preview.compact = true
	preview.custom_minimum_size = Vector2(58.0, 66.0)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.player_side = _results_player_side()
	row.add_child(preview)
	preview.set_merc(merc)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 5)
	info.add_child(name_row)
	var name_label := UITheme.make_label(merc.display_name(), 14, UITheme.COLOR_GOLD_BRIGHT, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(name_label)
	if merc.merc_uuid == GameState.selected_merc_uuid:
		var active_dot := UITheme.make_status_dot(UITheme.COLOR_GOLD, 6.0)
		active_dot.tooltip_text = "Active"
		name_row.add_child(active_dot)
	var content := ContentService.new()
	var role_label := UITheme.make_label("%s · LV %d · %s" % [content.role_label_for_class(merc.class_type), merc.level, merc.rarity.capitalize()], UITheme.FONT_MICRO, accent, false)
	info.add_child(role_label)
	var reward_entry := _reward_entry_for(merc.merc_uuid)
	var outcome_state := str(reward_entry.get("state", merc.state))
	var state_color := UITheme.COLOR_SUCCESS
	var state_text := outcome_state.to_upper()
	if outcome_state == "dead":
		state_color = UITheme.COLOR_DANGER
		state_text = "KIA"
	elif outcome_state == "extracted":
		state_color = UITheme.COLOR_WARNING
	var state_row := HBoxContainer.new()
	state_row.add_theme_constant_override("separation", 5)
	info.add_child(state_row)
	var state_glyph := UITheme.make_glyph("skull" if outcome_state == "dead" else ("extract" if outcome_state == "extracted" else "dot"), 12.0, state_color, 0.9)
	state_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	state_row.add_child(state_glyph)
	var state_label := UITheme.make_label(state_text, UITheme.FONT_MICRO, state_color, false)
	state_label.name = "ManifestState_%s" % merc.merc_uuid
	state_row.add_child(state_label)
	var reward_text := "NO REWARD"
	var reward_color := UITheme.COLOR_MUTED
	if reward_entry.is_empty():
		reward_text = "NO RECORD"
	elif int(reward_entry.get("xp_gained", 0)) > 0 or int(reward_entry.get("level_after", merc.level)) > int(reward_entry.get("level_before", merc.level)):
		var gained := int(reward_entry.get("xp_gained", 0))
		var level_before := int(reward_entry.get("level_before", merc.level))
		var level_after := int(reward_entry.get("level_after", merc.level))
		reward_text = "+%d XP · LV %d→%d" % [gained, level_before, level_after]
		reward_color = UITheme.COLOR_GOLD
		if level_after > level_before:
			reward_text += " · LEVEL UP"
			reward_color = UITheme.COLOR_SUCCESS
		var newly: Array = reward_entry.get("newly_unlocked_specializations", [])
		if not newly.is_empty():
			var unlock_names: Array[String] = []
			for spec_id in newly:
				unlock_names.append(_specialization_effect_text(str(spec_id)))
			reward_text += "\nUNLOCK  %s" % ", ".join(unlock_names)
	elif bool(reward_entry.get("extracted", false)):
		reward_text = "+0 XP"
		reward_color = UITheme.COLOR_MUTED
	var reward_label := UITheme.make_label(reward_text, UITheme.FONT_MICRO, reward_color, true)
	reward_label.name = "ManifestReward_%s" % merc.merc_uuid
	info.add_child(reward_label)
	_style_manifest_card(card, state_color)
	return card


func _style_manifest_card(card: PanelContainer, accent: Color) -> void:
	if card == null:
		return
	var style := UITheme.panel_box(UITheme.COLOR_CARD, UITheme.COLOR_BORDER_SOFT, 1, 7, 5)
	style.border_width_left = 4
	style.border_color = accent
	style.border_width_top = 1
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0.0, 2.0)
	card.add_theme_stylebox_override("panel", style)


func _results_player_side() -> String:
	if GameState.active_contract != null and str(GameState.active_contract.player_side) != "":
		return str(GameState.active_contract.player_side)
	var era := EraProfile.default_era_id()
	if GameState.active_contract != null and str(GameState.active_contract.era) != "":
		era = str(GameState.active_contract.era)
	var merc := GameState.get_active_merc()
	if merc != null:
		return IdentityRules.origin_side(str(merc.origin))
	return EraProfile.default_side(era)


func _mission_name_for_contract(contract_id: String) -> String:
	var content := ContentService.new()
	var era := "ww1"
	var mission_id := ""
	var player_side := ""
	if GameState.active_contract != null and str(GameState.active_contract.id) == contract_id:
		mission_id = str(GameState.active_contract.mission_id)
		era = str(GameState.active_contract.era)
		player_side = str(GameState.active_contract.player_side)
	var mission: Dictionary = content.get_mission_for_contract(mission_id, contract_id, era, player_side)
	if mission.is_empty():
		return "Mission"
	return str(mission.get("name", "Mission"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
