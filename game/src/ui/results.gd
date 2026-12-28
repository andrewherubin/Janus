extends Control

const InkStampScript = preload("res://game/src/ui/ink_stamp.gd")
const ShowroomScript = preload("res://game/src/ui/mercenary_showroom.gd")
const STORY_Copy = preload("res://game/src/rules/story_copy.gd")

## Person-first after-action debrief: deployed mercenary outcome, wounds,
## scars, kit returned/lost, ledger delta lines, deeds, citations, Section Work
## credits, Legend-Elect notification and onward prompts. No levels, XP,
## specialization or class panels.

var _result_chip: PanelContainer = null
var _outcome_banner: PanelContainer = null
var _status_label: Label = null
var _deployed_name_label: Label = null
var _deployed_stamp = null
var _deployed_status_label: Label = null
var _deployed_wounds_label: Label = null
var _deployed_kit_label: Label = null
var _deployed_ledger_label: Label = null
var _deployed_deeds_label: Label = null
var _legend_elect_label: Label = null
var _section_work_label: Label = null
var _field_mod_box: VBoxContainer = null
var _return_hub_btn: Button = null
var _treat_btn: Button = null
var _deploy_again_btn: Button = null
var _results_showroom = null
var _deployed_side: String = ""
var _deployed_era: String = ""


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


func _plan() -> Dictionary:
	var plan: Dictionary = GameState.last_mission_plan.duplicate(true) if typeof(GameState.last_mission_plan) == TYPE_DICTIONARY else {}
	var summary: Dictionary = GameState.last_reward_summary if typeof(GameState.last_reward_summary) == TYPE_DICTIONARY else {}
	if plan.is_empty():
		plan = _plan_from_summary(summary)
	elif not summary.is_empty():
		if not plan.has("deployed_merc") or typeof(plan.get("deployed_merc")) != TYPE_DICTIONARY:
			plan["deployed_merc"] = summary.duplicate(true)
		for key in ["deed_labels", "deeds_earned", "scars_added", "field_mod_offer", "field_mod_applied",
				"legend_checklist", "became_legend_elect", "wounded_after", "wounded", "kit_lost",
				"mods_lost", "ledger_delta", "ledger_before", "ledger_after", "fee", "optional_bonus",
				"payout", "gratuity", "merc_name", "status", "citations", "credits", "section_work"]:
			if not plan.has(key) and summary.has(key):
				plan[key] = summary[key]
			elif plan.has(key) and summary.has(key) and key in ["ledger_after", "ledger_before", "ledger_delta", "deed_labels", "wounded_after", "kit_lost", "field_mod_offer", "became_legend_elect"]:
				plan[key] = summary[key]
	return plan


func _plan_from_summary(summary: Dictionary) -> Dictionary:
	var outcome := str(summary.get("status", ""))
	var deployed := summary.duplicate(true)
	if outcome == "":
		outcome = "not_extracted"
		deployed["status"] = outcome
		deployed["outcome"] = outcome
	var plan := {
		"outcome": str(GameState.last_result),
		"result": str(GameState.last_result),
		"reason": str(GameState.last_result_cause),
		"cause_code": str(GameState.last_result_cause),
		"cause": str(GameState.last_result_cause),
		"deployed_merc": deployed,
		"deploy_outcome": outcome,
	}
	for key in summary.keys():
		if not plan.has(key):
			plan[key] = summary[key]
	return plan


func _build_ui() -> void:
	UITheme.apply_theme(self)
	var plan := _plan()
	var result := str(GameState.last_result)
	if result == "":
		result = str(plan.get("outcome", "failed"))
	var accent := _result_accent(result)
	var era := str(plan.get("era_id", plan.get("era", GameState.active_era_id())))
	if not EraContext.has_era(era):
		era = GameState.active_era_id()
	_deployed_era = era
	_deployed_side = str(plan.get("player_side", plan.get("side", EraContext.default_side(era))))
	if _deployed_side.strip_edges() == "":
		_deployed_side = EraContext.default_side(era)
	var deployed: Dictionary = plan.get("deployed_merc", {}) if typeof(plan.get("deployed_merc", {})) == TYPE_DICTIONARY else {}
	var backdrop_mode := "default"
	if result in ["failed", "all_dead"]:
		backdrop_mode = "results_fail"
	elif result == "completed":
		backdrop_mode = "results_success"
	UITheme.add_backdrop(self, backdrop_mode)
	var margin := UITheme.add_screen_margin(self)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	var root := VBoxContainer.new()
	root.name = "ResultsRoot"
	root.add_theme_constant_override("separation", 6)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(root)

	# Compact full-bleed outcome masthead.
	_outcome_banner = PanelContainer.new()
	_outcome_banner.name = "OutcomeBanner"
	var transparent := StyleBoxFlat.new()
	transparent.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	transparent.content_margin_left = 0.0
	transparent.content_margin_right = 0.0
	transparent.content_margin_top = 0.0
	transparent.content_margin_bottom = 0.0
	_outcome_banner.add_theme_stylebox_override("panel", transparent)
	root.add_child(_outcome_banner)
	var banner_row := HBoxContainer.new()
	banner_row.add_theme_constant_override("separation", 12)
	_outcome_banner.add_child(banner_row)
	var emblem := UITheme.make_emblem(56.0, accent, 0.88)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banner_row.add_child(emblem)
	var banner_left := VBoxContainer.new()
	banner_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_left.add_theme_constant_override("separation", 0)
	banner_row.add_child(banner_left)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	banner_left.add_child(top_row)
	var kicker := UITheme.make_label(EraContext.copy(era, "results_kicker", StoryCopy.RESULTS_KICKER), 9, Color(0.85, 0.80, 0.64, 0.92), false)
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(kicker)
	_result_chip = UITheme.make_chip(result.to_upper(), accent)
	_result_chip.name = "ResultChip"
	top_row.add_child(_result_chip)
	var title := UITheme.make_display_label(StoryCopy.outcome_title(result), 38, accent, false)
	title.name = "Title"
	title.add_theme_color_override("font_color", UITheme.accessibility_text_color(accent))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	banner_left.add_child(title)
	var next_label := UITheme.make_label(_next_step_text(result, plan), 11, UITheme.COLOR_BRASS_GLOW, false)
	next_label.name = "NextStepLabel"
	banner_left.add_child(next_label)
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 6)
	banner_left.add_child(meta_row)
	var contract := ContractData.new(
		str(plan.get("contract_id", "")), era, bool(plan.get("hard", false)),
		str(plan.get("mission_id", "")), str(plan.get("player_side", plan.get("side", "")))
	)
	for chip_text_value in [
		str(plan.get("mission_id", "MISSION")).to_upper(),
		ContractRules.side_short_label(contract),
		CompanyDisplay.era_summary_line(era),
	]:
		var chip := UITheme.make_chip(str(chip_text_value), UITheme.COLOR_BRASS_PALE)
		meta_row.add_child(chip)
	root.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.30), 1))

	var body := HBoxContainer.new()
	body.name = "ResultsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	# Left: field debrief paper sheet (ledger first, secondary details kept concise).
	var left := UITheme.make_field_sheet("paper", 16)
	left.name = "DebriefPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(lv)
	var debrief_head := HBoxContainer.new()
	debrief_head.add_theme_constant_override("separation", 8)
	lv.add_child(debrief_head)
	var debrief_title_col := VBoxContainer.new()
	debrief_title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	debrief_title_col.add_theme_constant_override("separation", 0)
	debrief_head.add_child(debrief_title_col)
	var debrief_kicker := UITheme.make_label("AFTER-ACTION REPORT  ·  PERSONAL", 9, UITheme.COLOR_PAPER_RED, false)
	debrief_title_col.add_child(debrief_kicker)
	var debrief_title := UITheme.make_display_label("Field Debrief", 26, UITheme.COLOR_PAPER_INK, false)
	debrief_title_col.add_child(debrief_title)
	_status_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_status_label.name = "ResultSummary"
	_status_label.add_theme_constant_override("line_spacing", 2)
	lv.add_child(_status_label)
	var completed_objectives := 0
	for obj in GameState.objectives:
		if obj != null and obj.is_completed():
			completed_objectives += 1
	var obj_bar := UITheme.make_progress_bar(
		float(completed_objectives), float(maxi(1, GameState.objectives.size())), UITheme.COLOR_PAPER_RED, 6.0
	)
	obj_bar.name = "ObjectiveProgressBar"
	var obj_bg := StyleBoxFlat.new()
	obj_bg.bg_color = Color(0.22, 0.18, 0.11, 0.14)
	obj_bg.border_color = Color(0.22, 0.18, 0.11, 0.25)
	obj_bg.set_border_width_all(1)
	obj_bg.set_corner_radius_all(0)
	var obj_fill := StyleBoxFlat.new()
	obj_fill.bg_color = UITheme.COLOR_PAPER_GREEN
	obj_fill.set_corner_radius_all(0)
	obj_bar.add_theme_stylebox_override("background", obj_bg)
	obj_bar.add_theme_stylebox_override("fill", obj_fill)
	lv.add_child(obj_bar)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var ledger_panel := VBoxContainer.new()
	ledger_panel.name = "LedgerBreakdownPanel"
	ledger_panel.add_theme_constant_override("separation", 2)
	lv.add_child(ledger_panel)
	var ledger_head := UITheme.make_label("LEDGER", 10, UITheme.COLOR_PAPER_RED, false)
	ledger_panel.add_child(ledger_head)
	_deployed_ledger_label = UITheme.make_label("", 13, UITheme.COLOR_PAPER_INK, true)
	_deployed_ledger_label.name = "LedgerBreakdown"
	_deployed_ledger_label.add_theme_constant_override("line_spacing", 2)
	ledger_panel.add_child(_deployed_ledger_label)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.24), 1))
	var sw_panel := VBoxContainer.new()
	sw_panel.name = "SectionWorkPanel"
	sw_panel.add_theme_constant_override("separation", 1)
	lv.add_child(sw_panel)
	var sw_head := UITheme.make_label("SECTION WORK", 10, UITheme.COLOR_PAPER_RED, false)
	sw_panel.add_child(sw_head)
	_section_work_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_section_work_label.name = "SectionWorkText"
	_section_work_label.add_theme_constant_override("line_spacing", 1)
	sw_panel.add_child(_section_work_label)
	_legend_elect_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_RED, true)
	_legend_elect_label.name = "LegendElectNotification"
	lv.add_child(_legend_elect_label)
	_field_mod_box = VBoxContainer.new()
	_field_mod_box.name = "FieldModPanel"
	_field_mod_box.add_theme_constant_override("separation", 3)
	lv.add_child(_field_mod_box)

	# Right: deployed mercenary visual composition: 3D hero + compact paper record.
	var right := HBoxContainer.new()
	right.name = "DeployedShowcase"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.12
	right.add_theme_constant_override("separation", 2)
	body.add_child(right)
	var deployed_panel := UITheme.make_field_sheet("paper", 16)
	deployed_panel.name = "DeployedPanel"
	deployed_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deployed_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deployed_panel.size_flags_stretch_ratio = 0.92
	right.add_child(deployed_panel)
	var rv := VBoxContainer.new()
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 4)
	deployed_panel.add_child(rv)
	var deployed_kicker := UITheme.make_label("PERSON RECORD  ·  DEPLOYED MERCENARY", 9, UITheme.COLOR_PAPER_RED, false)
	rv.add_child(deployed_kicker)
	var card := VBoxContainer.new()
	card.name = "DeployedCard"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 4)
	rv.add_child(card)
	_deployed_name_label = UITheme.make_display_label("", 30, UITheme.COLOR_PAPER_INK, true)
	_deployed_name_label.name = "DeployedName"
	card.add_child(_deployed_name_label)
	var stamp_row := HBoxContainer.new()
	stamp_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	card.add_child(stamp_row)
	_deployed_stamp = InkStampScript.new()
	_deployed_stamp.name = "DeployedStamp"
	stamp_row.add_child(_deployed_stamp)
	card.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	_deployed_status_label = UITheme.make_label("", 13, UITheme.COLOR_PAPER_INK, true)
	_deployed_status_label.name = "DeployedStatus"
	card.add_child(_deployed_status_label)
	_deployed_wounds_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_deployed_wounds_label.name = "DeployedWounds"
	_deployed_wounds_label.add_theme_constant_override("line_spacing", 2)
	card.add_child(_deployed_wounds_label)
	_deployed_kit_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_deployed_kit_label.name = "DeployedKit"
	_deployed_kit_label.add_theme_constant_override("line_spacing", 2)
	card.add_child(_deployed_kit_label)
	_deployed_deeds_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_RED, true)
	_deployed_deeds_label.name = "DeployedDeeds"
	card.add_child(_deployed_deeds_label)
	_results_showroom = ShowroomScript.new()
	_results_showroom.name = "ResultsMercShowroom"
	_results_showroom.set_framing("full")
	_results_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results_showroom.custom_minimum_size = Vector2(280.0, 380.0)
	_results_showroom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_results_showroom)

	_fill_content(plan, deployed, result, era)
	var person := _deployed_person(plan, deployed)
	if not person.is_empty() and _results_showroom != null:
		var outcome_status := str(deployed.get("status", deployed.get("outcome", plan.get("deploy_outcome", "not_extracted"))))
		_results_showroom.set_merc_dict(person, _deployed_side, era, "full", "guard" if outcome_status == "extracted" else "weary")

	var footer := HBoxContainer.new()
	footer.name = "ResultsFooter"
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	root.add_child(footer)
	_treat_btn = UITheme.make_button("TREAT £15", "secondary", Vector2(104.0, 34.0))
	_treat_btn.name = "TreatPromptButton"
	_treat_btn.visible = bool(deployed.get("wounded_after", deployed.get("wounded", false))) and str(deployed.get("status", "")) == "extracted"
	_treat_btn.disabled = not _treat_btn.visible or GameState.company_funds() <= 0
	_treat_btn.tooltip_text = "TREAT in MERCENARIES → ROSTER"
	_treat_btn.pressed.connect(_on_treat_prompt)
	_style_bone_button(_treat_btn, false)
	footer.add_child(_treat_btn)
	var draft_btn := UITheme.make_ghost_button("DRAFT", Vector2(72.0, 34.0), UITheme.COLOR_BONE)
	draft_btn.name = "DraftPromptButton"
	draft_btn.pressed.connect(_go_section.bind("hiring"))
	footer.add_child(draft_btn)
	var roster_btn := UITheme.make_ghost_button("ROSTER", Vector2(78.0, 34.0), UITheme.COLOR_BONE)
	roster_btn.name = "RetirePromptButton"
	roster_btn.tooltip_text = "Open MERCENARIES → ROSTER to inspect, treat or retire"
	roster_btn.pressed.connect(_go_section.bind("roster"))
	footer.add_child(roster_btn)
	var hall_btn := UITheme.make_ghost_button("HALL", Vector2(64.0, 34.0), UITheme.COLOR_BONE)
	hall_btn.name = "HallPromptButton"
	hall_btn.pressed.connect(_go_section.bind("hall"))
	footer.add_child(hall_btn)
	var back := UITheme.make_ghost_button("RETURN TO COMMAND", Vector2(158.0, 34.0), UITheme.COLOR_BONE)
	back.name = "ReturnToHubButton"
	back.pressed.connect(func() -> void:
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
	)
	footer.add_child(back)
	_return_hub_btn = back
	_deploy_again_btn = UITheme.make_button("DEPLOY AGAIN", "primary", Vector2(144.0, 36.0))
	_deploy_again_btn.name = "DeployAgainButton"
	_deploy_again_btn.add_theme_font_override("font", UITheme.display_font())
	_deploy_again_btn.add_theme_font_size_override("font_size", 16)
	_deploy_again_btn.pressed.connect(func() -> void:
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
	)
	footer.add_child(_deploy_again_btn)
	var has_net := false
	if is_inside_tree():
		var mp: MultiplayerAPI = multiplayer
		has_net = mp != null and mp.multiplayer_peer != null and SessionNet.players.size() > 0
	if has_net:
		var lobby := UITheme.make_ghost_button("RETURN TO LAN", Vector2(120.0, 34.0), UITheme.COLOR_BONE)
		lobby.name = "ReturnToLobbyButton"
		lobby.pressed.connect(func() -> void:
			GameState.request_shell_tab("lan")
			UITheme.change_scene(self, "res://game/src/ui/lobby.tscn")
		)
		footer.add_child(lobby)
	UITheme.play_entrance(root, 0.0, 0.16)


func _style_bone_button(button: Button, primary: bool) -> void:
	if button == null:
		return
	if primary:
		UITheme.style_button(button, "primary")
	else:
		UITheme.style_button(button, "secondary")
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.055, 0.064, 0.054, 0.78)
		normal.border_color = Color(0.74, 0.63, 0.40, 0.46)
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(1)
		normal.content_margin_left = 12.0
		normal.content_margin_right = 12.0
		normal.content_margin_top = 6.0
		normal.content_margin_bottom = 6.0
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.10, 0.11, 0.08, 0.92)
		hover.border_color = Color(0.88, 0.74, 0.44, 0.85)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, UITheme.COLOR_BONE)
	button.add_theme_font_size_override("font_size", 12)

func _result_accent(result: String) -> Color:
	match result:
		"completed":
			return UITheme.COLOR_SUCCESS
		"partial", "aborted":
			return UITheme.COLOR_WARNING
		"failed", "all_dead":
			return UITheme.COLOR_DANGER
		_:
			return UITheme.COLOR_GOLD


func _next_step_text(result: String, plan: Dictionary) -> String:
	if GameState.roster.is_empty():
		return "NEXT · DRAFT A REPLACEMENT"
	if str(plan.get("deploy_outcome", "")) == "extracted":
		return "NEXT · TREAT WOUNDS / REVIEW DOSSIER"
	return "NEXT · RETURN TO COMMAND"


func _deployed_person(plan: Dictionary, deployed: Dictionary) -> Dictionary:
	var uuid := str(deployed.get("uuid", deployed.get("merc_uuid", plan.get("deployed_merc_uuid", ""))))
	if uuid == "":
		return {}
	var person := GameState.get_merc_dict(uuid)
	if not person.is_empty():
		return person
	for raw in GameState.memorial():
		if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("uuid", "")) == uuid:
			return raw as Dictionary
	if typeof(GameState.active_deploy_snapshot) == TYPE_DICTIONARY:
		var snapshot: Dictionary = GameState.active_deploy_snapshot as Dictionary
		if str(snapshot.get("uuid", snapshot.get("merc_uuid", ""))) == uuid and not snapshot.is_empty():
			return snapshot
	return {}


func _fill_content(plan: Dictionary, deployed: Dictionary, result: String, era: String) -> void:
	var summary := GameState.last_reward_summary if typeof(GameState.last_reward_summary) == TYPE_DICTIONARY else {}
	var cause := str(plan.get("cause", GameState.last_result_cause))
	var explanation := StoryCopy.outcome_explanation(result, {"cause_code": cause})
	var objective_text := StoryCopy.objective_progress_text(_objective_entries())
	objective_text = objective_text.replace("Objectives: ", "").replace(" - remaining: ", " · ").replace(" - all secured.", " · ALL SECURED").replace("none recorded for this deployment.", "NONE")
	var status_lines: Array[String] = [
		"CAUSE  %s" % str(explanation.get("cause", "")),
		str(explanation.get("consequence", "")),
		"OBJECTIVES  %s" % objective_text,
		"MERCENARIES  %d/%d" % [GameState.roster_dicts().size(), GameState.max_roster_size()],
	]
	_status_label.text = "\n".join(status_lines)
	var merc_name := str(deployed.get("merc_name", deployed.get("name", "")))
	if merc_name == "":
		merc_name = str(summary.get("merc_name", "Deployed mercenary"))
	var outcome_status := str(deployed.get("status", deployed.get("outcome", plan.get("deploy_outcome", "not_extracted"))))
	_deployed_name_label.text = merc_name
	var status_text := "EXTRACTED ALIVE" if outcome_status == "extracted" else ("KILLED IN ACTION" if outcome_status == "killed" else "RETURNED NOT EXTRACTED")
	if bool(deployed.get("objectives_completed", summary.get("objectives_completed", false))):
		status_text += " · OBJECTIVES COMPLETE"
	else:
		status_text += " · OBJECTIVES INCOMPLETE"
	_deployed_status_label.text = status_text
	var wounds_parts: Array[String] = []
	if bool(deployed.get("wounded_after", deployed.get("wounded", false))):
		wounds_parts.append("WOUNDED · 70 HP at next deploy")
	elif outcome_status == "extracted":
		wounds_parts.append("FIT · 100 HP")
	var scars_raw: Variant = deployed.get("scars_added", [])
	if typeof(scars_raw) == TYPE_ARRAY and not (scars_raw as Array).is_empty():
		wounds_parts.append("SCAR: %s" % " · ".join(scars_raw as Array))
	_deployed_wounds_label.text = "WOUNDS / SCARS: %s" % (" · ".join(wounds_parts) if not wounds_parts.is_empty() else "none")
	var kit_lost := bool(deployed.get("kit_lost", false))
	var kit_text := "KIT LOST with the mercenary (personal kit and bonded mods are gone)." if kit_lost else "KIT RETURNED with the mercenary (personal kit and bonded mods stay)."
	var mods_lost_raw: Variant = deployed.get("mods_lost", [])
	if kit_lost and typeof(mods_lost_raw) == TYPE_ARRAY and not (mods_lost_raw as Array).is_empty():
		var lost_names: Array[String] = []
		for mod_id in (mods_lost_raw as Array):
			lost_names.append(CompanyDisplay.mod_label(str(mod_id), era))
		kit_text += "\nLOST MODS: %s" % " · ".join(lost_names)
	_deployed_kit_label.text = kit_text
	_deployed_ledger_label.text = _ledger_lines(plan, deployed, outcome_status)
	_deployed_deeds_label.text = _deeds_text(plan, deployed)
	var legend_elect := bool(deployed.get("became_legend_elect", plan.get("became_legend_elect", false)))
	var killed_legend := bool(deployed.get("legend_elect_at_death", plan.get("legend_elect_at_death", false)))
	if outcome_status == "killed" and killed_legend:
		_legend_elect_label.text = "FELL BEFORE RETIREMENT — %s was Legend-Elect; Roll of Honour entry recorded, Hall forfeited." % merc_name
		_legend_elect_label.visible = true
	elif legend_elect:
		_legend_elect_label.text = "LEGEND-ELECT — %s is eligible to RETIRE AS LEGEND from MERCENARIES → ROSTER (keeps serving unless retired)." % merc_name
		_legend_elect_label.visible = true
	else:
		var checklist_raw: Variant = deployed.get("legend_checklist", plan.get("legend_checklist", {}))
		var tier := str(deployed.get("legend_tier_after", plan.get("legend_tier_after", "NONE")))
		if typeof(checklist_raw) == TYPE_DICTIONARY and not (checklist_raw as Dictionary).is_empty():
			var checklist: Dictionary = checklist_raw as Dictionary
			_legend_elect_label.text = "LEGEND STATUS: %s · %d/%d extractions · %d/%d distinct deeds" % [
				tier, int(checklist.get("extractions", 0)), int(checklist.get("extractions_target", 3)),
				int(checklist.get("distinct_deeds", 0)), int(checklist.get("distinct_deeds_target", 3)),
			]
			_legend_elect_label.visible = true
		else:
			_legend_elect_label.text = "LEGEND STATUS: %s" % tier
			_legend_elect_label.visible = tier != "" and tier != "NONE"
	_section_work_label.text = _section_work_text(plan)
	if _deployed_stamp != null:
		if outcome_status == "killed":
			_deployed_stamp.configure("KILLED IN ACTION", UITheme.COLOR_PAPER_RED, 15, -5.0)
		elif outcome_status == "extracted":
			_deployed_stamp.configure("EXTRACTED", UITheme.COLOR_PAPER_GREEN, 14, -5.0)
		else:
			_deployed_stamp.configure("NOT EXTRACTED", UITheme.COLOR_PAPER_RED, 13, -5.0)
	_rebuild_field_mod_offer(plan, deployed, era)


func _ledger_lines(plan: Dictionary, deployed: Dictionary, outcome_status: String) -> String:
	var lines: Array[String] = []
	var fee := int(deployed.get("fee", plan.get("fee", 0)))
	var optional_bonus := int(deployed.get("optional_bonus", plan.get("optional_bonus", 0)))
	var payout := int(deployed.get("payout", plan.get("payout", 0)))
	var gratuity := int(deployed.get("gratuity", plan.get("gratuity", 0)))
	var ledger_before := int(plan.get("ledger_before", deployed.get("ledger_before", 0)))
	var ledger_after := int(plan.get("ledger_after", deployed.get("ledger_after", 0)))
	var delta := int(plan.get("ledger_delta", deployed.get("ledger_delta", ledger_after - ledger_before)))
	if fee > 0:
		lines.append("Contract fee  +£%d" % fee)
	if optional_bonus > 0:
		lines.append("Optional objective  +£%d (%s)" % [optional_bonus, str(deployed.get("optional_label", plan.get("optional_label", "optional objective")))])
	if gratuity > 0:
		lines.append("Death gratuity  -£%d" % gratuity)
	if fee == 0 and optional_bonus == 0 and gratuity == 0:
		lines.append("No fee paid (%s)" % outcome_status.replace("_", " "))
	lines.append("Ledger £%d → £%d  (%s)" % [ledger_before, ledger_after, CompanyDisplay.signed_pounds(delta)])
	return "\n".join(lines)


func _deeds_text(plan: Dictionary, deployed: Dictionary) -> String:
	var labels_raw: Variant = deployed.get("deed_labels", plan.get("deed_labels", []))
	var labels: Array = labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else []
	var ids_raw: Variant = deployed.get("deeds_earned", deployed.get("deeds", plan.get("deeds", [])))
	var ids: Array = ids_raw as Array if typeof(ids_raw) == TYPE_ARRAY else []
	if labels.is_empty():
		for deed_id in ids:
			labels.append(CompanyDisplay.deed_label(str(deed_id)))
	if labels.is_empty():
		return "DEEDS EARNED: none"
	return "DEEDS EARNED: %s" % " · ".join(labels)


func _section_work_text(plan: Dictionary) -> String:
	var sw_raw: Variant = plan.get("section_work", {})
	var sw: Dictionary = sw_raw as Dictionary if typeof(sw_raw) == TYPE_DICTIONARY else {}
	var credits_raw: Variant = sw.get("credits", plan.get("credits", {}))
	var credits: Dictionary = credits_raw as Dictionary if typeof(credits_raw) == TYPE_DICTIONARY else {}
	var lines: Array[String] = []
	if not credits.is_empty():
		var parts: Array[String] = []
		for key in credits.keys():
			parts.append("%s x%d" % [str(key).replace("_", " "), int(credits[key])])
		lines.append("CREDITS: %s" % " · ".join(parts))
	else:
		lines.append("CREDITS: none recorded")
	var citations_raw: Variant = sw.get("citations", plan.get("citations", []))
	if typeof(citations_raw) == TYPE_ARRAY and not (citations_raw as Array).is_empty():
		var labels: Array[String] = []
		for citation in (citations_raw as Array):
			labels.append(str(citation).replace("_", " ").capitalize())
		lines.append("CITATIONS: %s" % " · ".join(labels))
	else:
		lines.append("CITATIONS: none")
	return "\n".join(lines)


func _rebuild_field_mod_offer(plan: Dictionary, deployed: Dictionary, era: String) -> void:
	_clear_children(_field_mod_box)
	var offer_raw: Variant = deployed.get("field_mod_offer", plan.get("field_mod_offer", []))
	var offers: Array = offer_raw as Array if typeof(offer_raw) == TYPE_ARRAY else []
	var applied := str(deployed.get("field_mod_applied", plan.get("field_mod_applied", "")))
	if offers.is_empty():
		return
	_field_mod_box.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.24), 1))
	_field_mod_box.add_child(UITheme.make_label("FIELD MOD OFFER  ·  choose one or skip (max 2 bonded mods)", 10, UITheme.COLOR_PAPER_RED, true))
	if applied != "":
		_field_mod_box.add_child(UITheme.make_label("FIELD MOD APPLIED: %s" % CompanyDisplay.mod_label(applied, era), 12, UITheme.COLOR_PAPER_GREEN, true))
		return
	for mod_id in offers:
		var btn := UITheme.make_button("TAKE: %s" % CompanyDisplay.mod_label(str(mod_id), era).to_upper(), "ink", Vector2(0.0, 32.0))
		btn.name = "FieldModOffer_%s" % str(mod_id)
		UITheme.style_ink_button(btn, false)
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(_on_field_mod_chosen.bind(str(mod_id)))
		_field_mod_box.add_child(btn)
	var skip := UITheme.make_ghost_button("SKIP FIELD MOD", Vector2(0.0, 28.0), UITheme.COLOR_PAPER_MUTED)
	skip.name = "FieldModSkipButton"
	skip.add_theme_font_size_override("font_size", 10)
	skip.pressed.connect(func() -> void: _field_mod_box.visible = false)
	_field_mod_box.add_child(skip)


func _on_field_mod_chosen(mod_id: String) -> void:
	GameState.apply_field_mod(mod_id)
	if GameState.last_reward_summary is Dictionary:
		(GameState.last_reward_summary as Dictionary)["field_mod_applied"] = mod_id
	if not GameState.last_mission_plan.is_empty() and typeof(GameState.last_mission_plan.get("deployed_merc")) == TYPE_DICTIONARY:
		var dm: Dictionary = GameState.last_mission_plan["deployed_merc"]
		dm["field_mod_applied"] = mod_id
	_rebuild_field_mod_offer(_plan(), _plan().get("deployed_merc", {}) as Dictionary, GameState.active_era_id())


func _on_treat_prompt() -> void:
	var deployed: Dictionary = _plan().get("deployed_merc", {}) as Dictionary
	var merc_uuid := str(deployed.get("uuid", deployed.get("merc_uuid", "")))
	if merc_uuid != "":
		GameState.treat_wounded(merc_uuid)
	UITheme.change_scene(self, "res://game/src/ui/hub.tscn")


func _go_section(pane: String) -> void:
	GameState.request_shell_tab("section")
	GameState.request_section_pane(pane)
	UITheme.change_scene(self, "res://game/src/ui/hub.tscn")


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


func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameState.request_shell_tab("deploy")
		UITheme.change_scene(self, "res://game/src/ui/hub.tscn")
