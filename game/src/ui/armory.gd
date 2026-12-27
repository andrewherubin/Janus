extends Control

## Armory/contract selection screen with 3D mercenary showroom and loadout flow.

var _status: Label
var _loadout_label: Label
var _loadout_feedback: Label
var _contract_detail: Label
var _next_step: Label
var _player_progress_label: Label
var _deploy_check_label: Label
var _contracts: Array[ContractData] = []
var _buttons_box: VBoxContainer
var _roster_box: VBoxContainer
var _portrait: MercenaryPortrait
var _model_preview: MercenaryModelPreview
var _readiness_chip: PanelContainer
var _player_level_chip: PanelContainer
var _player_xp_bar: ProgressBar
var _deploy_check_panel: PanelContainer
var _brief_detail_panel: PanelContainer
var _equip_button: Button
var _unequip_button: Button
var _selected_merc_index: int = 0
var _selected_contract_index: int = -1
var _content := ContentService.new()


func _ready() -> void:
	_build_ui()
	_refresh_all()
	var primary := find_child("DeployButton", true, false) as Button
	if primary == null or primary.disabled:
		primary = find_child("BackToHubButton", true, false) as Button
	UITheme.request_focus(primary)


func _ignore_mouse_children(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse_children(child)


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "ArmoryRoot"
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"Armory // Fit, Brief & Deploy",
		"Armory / Deploy",
		"Fit your active mercenary, review contract cards, then deploy to the mission."
	)
	var header_right := header["right"] as HBoxContainer
	_player_level_chip = UITheme.make_chip("PLAYER LV 1", UITheme.COLOR_GOLD)
	_player_level_chip.name = "PlayerLevelChip"
	header_right.add_child(_player_level_chip)
	_readiness_chip = UITheme.make_chip("NOT READY", UITheme.COLOR_WARNING)
	_readiness_chip.name = "ReadinessChip"
	header_right.add_child(_readiness_chip)

	var hub_btn := UITheme.make_button("Back to Hub", "secondary", Vector2(118.0, 38.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.tooltip_text = "Return to the Hub roster."
	hub_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/hub.tscn"))
	header_right.add_child(hub_btn)

	var lobby_btn := UITheme.make_button("Lobby", "ghost", Vector2(74.0, 38.0))
	lobby_btn.name = "LobbyButton"
	lobby_btn.tooltip_text = "Host or join a LAN co-op session."
	lobby_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
	header_right.add_child(lobby_btn)

	var menu_btn := UITheme.make_button("Menu", "ghost", Vector2(66.0, 38.0))
	menu_btn.name = "MenuButton"
	menu_btn.tooltip_text = "Return to the main menu."
	menu_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	header_right.add_child(menu_btn)

	var status_panel := UITheme.make_panel("status", 10)
	status_panel.name = "DeployStrip"
	root.add_child(status_panel)
	var status_col := VBoxContainer.new()
	status_col.add_theme_constant_override("separation", 5)
	status_panel.add_child(status_col)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	status_col.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_GOLD, 8.0))
	_next_step = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT, true)
	_next_step.name = "NextStep"
	_next_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_next_step)
	var progress_row := HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 12)
	status_col.add_child(progress_row)
	_player_progress_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false)
	_player_progress_label.name = "PlayerProgressLabel"
	_player_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_row.add_child(_player_progress_label)
	_player_xp_bar = UITheme.make_progress_bar(0.0, 100.0, UITheme.COLOR_GOLD, 8.0)
	_player_xp_bar.name = "PlayerXpBar"
	_player_xp_bar.custom_minimum_size = Vector2(190.0, 8.0)
	_player_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_row.add_child(_player_xp_bar)

	var body := HBoxContainer.new()
	body.name = "ArmoryBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	# Left: mercenary roster + 3D showroom + loadout
	var left := UITheme.make_panel("panel", 12)
	left.name = "MercPanel"
	left.custom_minimum_size = Vector2(336.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)

	var loadout_header := UITheme.make_section_header("Mercenary / Loadout", "Select active", UITheme.COLOR_GOLD)
	loadout_header.name = "LoadoutHeader"
	lv.add_child(loadout_header)

	_roster_box = VBoxContainer.new()
	_roster_box.name = "RosterBox"
	_roster_box.add_theme_constant_override("separation", 4)
	lv.add_child(_roster_box)

	_model_preview = MercenaryModelPreview.new()
	_model_preview.name = "ModelPreview"
	_model_preview.custom_minimum_size = Vector2(0.0, 72.0)
	_model_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_model_preview)

	var identity_panel := UITheme.make_panel("alt", 8)
	identity_panel.name = "LoadoutIdentityPanel"
	lv.add_child(identity_panel)
	var identity_row := HBoxContainer.new()
	identity_row.add_theme_constant_override("separation", 9)
	identity_panel.add_child(identity_row)
	_portrait = MercenaryPortrait.new()
	_portrait.name = "PortraitPreview"
	_portrait.custom_minimum_size = Vector2(44.0, 44.0)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	identity_row.add_child(_portrait)
	_loadout_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_loadout_label.name = "LoadoutLabel"
	_loadout_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_row.add_child(_loadout_label)

	var gear_row := HBoxContainer.new()
	gear_row.name = "GearActions"
	gear_row.add_theme_constant_override("separation", 8)
	lv.add_child(gear_row)
	_equip_button = UITheme.make_button("Equip Class Weapon", "secondary", Vector2(0.0, 36.0))
	_equip_button.name = "EquipButton"
	_equip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_button.tooltip_text = "Add the class weapon to the active mercenary's kit."
	_equip_button.pressed.connect(_equip_selected)
	gear_row.add_child(_equip_button)
	_unequip_button = UITheme.make_button("Unequip All", "ghost", Vector2(0.0, 36.0))
	_unequip_button.name = "UnequipButton"
	_unequip_button.tooltip_text = "Clear all equipped gear for the active mercenary."
	_unequip_button.pressed.connect(_unequip_selected)
	gear_row.add_child(_unequip_button)

	_loadout_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_loadout_feedback.name = "LoadoutFeedback"
	_loadout_feedback.custom_minimum_size = Vector2(0.0, 14.0)
	lv.add_child(_loadout_feedback)

	# Middle: contract cards
	var mid := UITheme.make_panel("panel", 12)
	mid.name = "ContractsPanel"
	mid.custom_minimum_size = Vector2(350.0, 0.0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.12
	body.add_child(mid)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 7)
	mid.add_child(mv)

	var contracts_header := UITheme.make_section_header("Contracts", "Reveal to inspect", UITheme.COLOR_GOLD)
	contracts_header.name = "ContractsHeader"
	mv.add_child(contracts_header)

	_status = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, true)
	_status.name = "ContractStatus"
	mv.add_child(_status)

	_buttons_box = VBoxContainer.new()
	_buttons_box.name = "ContractCards"
	_buttons_box.add_theme_constant_override("separation", 8)
	mv.add_child(_buttons_box)

	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(mid_spacer)

	var refresh_btn := UITheme.make_button("Refresh Contracts", "secondary", Vector2(0.0, 38.0))
	refresh_btn.name = "RefreshContractsButton"
	refresh_btn.tooltip_text = "Roll a fresh set of contract cards."
	refresh_btn.pressed.connect(_refresh_contracts)
	mv.add_child(refresh_btn)

	# Right: mission brief + deploy
	var right := UITheme.make_panel("hero", 12)
	right.name = "BriefPanel"
	right.custom_minimum_size = Vector2(312.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)

	var brief_header := UITheme.make_section_header("Mission Brief / Deploy", "Briefing", UITheme.COLOR_GOLD)
	rv.add_child(brief_header)

	_brief_detail_panel = UITheme.make_panel("alt", 9)
	_brief_detail_panel.name = "BriefDetailPanel"
	rv.add_child(_brief_detail_panel)
	_contract_detail = UITheme.make_label("Select a contract to see mission setting and objectives.", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_contract_detail.name = "ContractDetailLabel"
	_brief_detail_panel.add_child(_contract_detail)

	_deploy_check_panel = UITheme.make_panel("inset", 9)
	_deploy_check_panel.name = "DeployCheckPanel"
	rv.add_child(_deploy_check_panel)
	_deploy_check_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, true)
	_deploy_check_label.name = "DeployChecklist"
	_deploy_check_panel.add_child(_deploy_check_label)

	var rv_spacer := Control.new()
	rv_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(rv_spacer)

	var deploy_btn := Button.new()
	deploy_btn.name = "DeployButton"
	deploy_btn.text = "DEPLOY SELECTED CONTRACT"
	deploy_btn.custom_minimum_size = Vector2(0.0, 48.0)
	deploy_btn.focus_mode = Control.FOCUS_ALL
	UITheme.style_button(deploy_btn, "primary")
	deploy_btn.pressed.connect(_deploy_selected)
	rv.add_child(deploy_btn)

	var deploy_hint := UITheme.make_label(
		"Deploying loads the mission briefing. Aborted or failed contracts can cost mercenaries permanently.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	rv.add_child(deploy_hint)
	UITheme.play_entrance(root, 0.0, 0.18)


func _refresh_all() -> void:
	_refresh_roster()
	_refresh_contracts()
	_update_player_progress()
	_update_contract_detail()
	_update_next_step()


func _update_player_progress() -> void:
	if _player_level_chip != null:
		UITheme.set_chip_text(_player_level_chip, "PLAYER LV %d" % GameState.player_level)
	if _player_progress_label == null:
		return
	var player_floor := ProgressionRules.total_xp_for_level(GameState.player_level)
	var player_next := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
	var player_into := maxi(0, GameState.player_xp - player_floor)
	var player_needed := maxi(1, player_next - player_floor)
	_player_progress_label.text = "Player XP: %d  |  %d / %d to next level  |  Contract reward x%.2f" % [
		GameState.player_xp,
		player_into,
		player_needed,
		ContractRules.reward_multiplier_for_level(GameState.player_level),
	]
	if _player_xp_bar != null:
		_player_xp_bar.max_value = float(player_needed)
		_player_xp_bar.value = float(clampi(player_into, 0, player_needed))


func _sync_selected_index() -> void:
	if GameState.roster.is_empty():
		_selected_merc_index = 0
		return
	for i in range(GameState.roster.size()):
		if GameState.roster[i].merc_uuid == GameState.selected_merc_uuid:
			_selected_merc_index = i
			return
	_selected_merc_index = clampi(_selected_merc_index, 0, GameState.roster.size() - 1)


func _selected_merc() -> MercenaryData:
	if GameState.roster.is_empty():
		return null
	_sync_selected_index()
	return GameState.roster[_selected_merc_index]


func _update_next_step() -> void:
	var deploy_btn := find_child("DeployButton", true, false) as Button
	if GameState.roster.is_empty():
		_next_step.text = "NEXT STEP: Recruit a mercenary in Hub before deploying."
		if deploy_btn != null:
			deploy_btn.disabled = true
			deploy_btn.text = "DEPLOY (Recruit a merc first)"
			deploy_btn.tooltip_text = "Recruit a mercenary in Hub first."
	elif _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_next_step.text = "NEXT STEP: Select a contract card on the middle panel, then press DEPLOY."
		if deploy_btn != null:
			deploy_btn.disabled = true
			deploy_btn.text = "DEPLOY (Select a contract)"
			deploy_btn.tooltip_text = "Select a contract card first."
	else:
		_next_step.text = "READY: Check the active mercenary and contract brief, then press DEPLOY SELECTED CONTRACT."
		if deploy_btn != null:
			deploy_btn.disabled = false
			deploy_btn.text = "DEPLOY SELECTED CONTRACT"
			deploy_btn.tooltip_text = "Load the mission briefing for %s." % _contracts[_selected_contract_index].id
	_update_deploy_checklist()


func _update_deploy_checklist() -> void:
	var merc := _selected_merc()
	var lines: Array[String] = []
	lines.append("DEPLOYMENT CHECK")
	if merc != null:
		lines.append("[OK] Active merc: %s (%s)" % [merc.display_name(), merc.class_type.capitalize()])
		lines.append("[OK] Gear slots: %d / %d" % [merc.equipment.size(), RosterRules.get_class_capacity(merc.class_type)])
	else:
		lines.append("[--] Active merc: recruit in Hub")
		lines.append("[--] Gear slots: none")
	if _selected_contract_index >= 0 and _selected_contract_index < _contracts.size():
		var c := _contracts[_selected_contract_index]
		lines.append("[OK] Contract: %s (%s)" % [c.id, c.era.to_upper()])
		lines.append("[OK] Risk: %s  |  Reward x%.2f" % ["HARD" if c.is_hard else "STANDARD", c.reward_multiplier])
	else:
		lines.append("[--] Contract: select a card")
		lines.append("[--] Risk / reward: unknown")
	_deploy_check_label.text = "\n".join(lines)
	var ready := false
	if GameState.roster.is_empty():
		UITheme.set_chip_text(_readiness_chip, "NO MERCENARY")
		UITheme.restyle_chip(_readiness_chip, UITheme.COLOR_DANGER)
		_deploy_check_label.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
	elif _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		UITheme.set_chip_text(_readiness_chip, "SELECT CONTRACT")
		UITheme.restyle_chip(_readiness_chip, UITheme.COLOR_WARNING)
		_deploy_check_label.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
	else:
		UITheme.set_chip_text(_readiness_chip, "READY TO DEPLOY")
		UITheme.restyle_chip(_readiness_chip, UITheme.COLOR_SUCCESS)
		_deploy_check_label.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
		ready = true
	if _deploy_check_panel != null:
		var accent := UITheme.COLOR_SUCCESS if ready else (UITheme.COLOR_DANGER if GameState.roster.is_empty() else UITheme.COLOR_WARNING)
		UITheme.restyle_panel(_deploy_check_panel, "rail", 9, accent)


func _build_roster_row(merc: MercenaryData, i: int) -> Button:
	var selected := i == _selected_merc_index
	var accent := IdentityRules.class_accent(merc.class_type)
	var btn := Button.new()
	btn.name = "MercRow_%d" % i
	btn.custom_minimum_size = Vector2(0.0, 38.0)
	btn.clip_contents = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.tooltip_text = "Set %s as the active mercenary." % merc.display_name()
	UITheme.style_card_button(btn, selected, accent)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 3)
	btn.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	if selected:
		var marker := ColorRect.new()
		marker.name = "SelectedMarker"
		marker.color = accent
		marker.custom_minimum_size = Vector2(3.0, 0.0)
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(marker)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var name_text := merc.display_name()
	if merc.merc_uuid == GameState.selected_merc_uuid:
		name_text += "  [ACTIVE]"
	var name_label := UITheme.make_label(name_text, 13, UITheme.COLOR_GOLD_BRIGHT if selected else UITheme.COLOR_TEXT, false)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_label)
	var sub_text := "%s  |  Lv %d  |  HP %d/%d" % [
		merc.class_type.capitalize(),
		merc.level,
		merc.health,
		merc.max_health,
	]
	var sub_label := UITheme.make_label(sub_text, UITheme.FONT_MICRO, accent if selected else UITheme.COLOR_MUTED, false)
	sub_label.clip_text = true
	sub_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(sub_label)
	_ignore_mouse_children(btn)
	var idx := i
	btn.pressed.connect(func(selected_idx: int = idx) -> void: _select_merc(selected_idx))
	return btn


func _refresh_roster() -> void:
	_sync_selected_index()
	if _selected_merc_index >= GameState.roster.size():
		_selected_merc_index = maxi(0, GameState.roster.size() - 1)
	for child in _roster_box.get_children():
		_roster_box.remove_child(child)
		child.queue_free()
	if GameState.roster.is_empty():
		var empty_label := UITheme.make_label("No mercenaries yet. Return to Hub to recruit before fitting gear.", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
		empty_label.name = "EmptyRosterHint"
		_roster_box.add_child(empty_label)
	else:
		for i in range(GameState.roster.size()):
			_roster_box.add_child(_build_roster_row(GameState.roster[i], i))
	_update_loadout_label()
	_update_contract_detail()
	_update_next_step()


func _update_loadout_label() -> void:
	if GameState.roster.is_empty():
		_portrait.visible = false
		_portrait.set_merc(null)
		_model_preview.visible = false
		_model_preview.set_merc(null)
		_loadout_label.text = "No mercenaries available. Go to Hub and recruit first."
		_equip_button.disabled = true
		_unequip_button.disabled = true
		return
	var merc: MercenaryData = GameState.roster[_selected_merc_index]
	_portrait.visible = true
	_portrait.set_merc(merc)
	_model_preview.visible = true
	_model_preview.set_merc(merc)
	_equip_button.disabled = false
	_unequip_button.disabled = false
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_name := str(weapon.get("name", "Unknown"))
	var weapon_id := str(weapon.get("id", ""))
	var equipped_names: Array[String] = []
	for item_id in merc.equipment:
		equipped_names.append(_content.get_weapon_name(str(item_id)))
	var equipped_text := ", ".join(equipped_names) if not equipped_names.is_empty() else "(class default)"
	var xp_floor := ProgressionRules.total_xp_for_level(merc.level)
	var xp_next := ProgressionRules.total_xp_for_level(merc.level + 1)
	var needed := maxi(1, xp_next - xp_floor)
	var into := maxi(0, merc.xp - xp_floor)
	_loadout_label.text = "%s  |  %s\nWeapon: %s (%s)  |  Equipped [%d/%d]: %s\nLv %d  |  HP %d/%d  |  %s  |  Era: %s  |  Origin: %s\nXP %d (%d / %d to next)\n%s" % [
		merc.display_name(),
		IdentityRules.role_title(merc.class_type),
		weapon_name,
		weapon_id,
		merc.equipment.size(),
		RosterRules.get_class_capacity(merc.class_type),
		equipped_text,
		merc.level,
		merc.health,
		merc.max_health,
		merc.rarity.capitalize(),
		IdentityRules.origin_era_label(merc.origin_era),
		IdentityRules.origin_label(merc.origin),
		merc.xp,
		into,
		needed,
		_specialization_summary(merc),
	]
	_loadout_label.tooltip_text = "Look: %s" % IdentityRules.appearance_summary(merc)


func _specialization_summary(merc: MercenaryData) -> String:
	var unlocked := ProgressionRules.get_unlocked_specializations(merc.class_type, merc.level)
	var bonus_percent := ProgressionRules.specialization_xp_bonus_percent(merc.class_type, merc.level)
	var unlocked_names: Array[String] = []
	for spec_id in unlocked:
		var effect := ProgressionRules.get_specialization_effect(spec_id)
		unlocked_names.append(str(effect.get("name", spec_id)))
	var unlocked_text := "none"
	if not unlocked_names.is_empty():
		unlocked_text = ", ".join(unlocked_names)
	var summary := "Specializations: %s  |  +%d%% mission XP" % [unlocked_text, bonus_percent]
	var requirements := ProgressionRules.get_specialization_requirements(merc.class_type)
	var next_parts: Array[String] = []
	for spec_id in requirements.keys():
		var spec_key := str(spec_id)
		if unlocked.has(spec_key):
			continue
		var effect := ProgressionRules.get_specialization_effect(spec_key)
		var percent := int(effect.get("xp_bonus_percent", 0))
		next_parts.append("%s at Lv %d (+%d%% mission XP)" % [
			str(effect.get("name", spec_key)),
			int(requirements[spec_id]),
			percent,
		])
	if not next_parts.is_empty():
		summary += "\nNext unlock: " + ", ".join(next_parts)
	else:
		summary += "\nAll class specializations unlocked."
	return summary


func _select_merc(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	_selected_merc_index = index
	GameState.select_merc(GameState.roster[index].merc_uuid)
	_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS)
	_loadout_feedback.text = "Active mercenary set to %s." % GameState.roster[index].display_name()
	_refresh_roster()


func _equip_selected() -> void:
	var merc := _selected_merc()
	if merc == null:
		_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
		_loadout_feedback.text = "No mercenary selected."
		return
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_id := str(weapon.get("id", ""))
	if weapon_id == "":
		_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
		_loadout_feedback.text = "No class weapon found for %s." % merc.class_type
		return
	if merc.equipment.has(weapon_id):
		_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
		_loadout_feedback.text = "%s already equipped." % _content.get_weapon_name(weapon_id)
		return
	if not merc.equip(weapon_id):
		_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_loadout_feedback.text = "Cannot equip %s (capacity/eligibility)." % _content.get_weapon_name(weapon_id)
		return
	GameState.save()
	_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS)
	_loadout_feedback.text = "Equipped %s for %s." % [_content.get_weapon_name(weapon_id), merc.display_name()]
	_refresh_roster()


func _unequip_selected() -> void:
	var merc := _selected_merc()
	if merc == null:
		_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_WARNING)
		_loadout_feedback.text = "No mercenary selected."
		return
	merc.equipment.clear()
	GameState.save()
	_loadout_feedback.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS)
	_loadout_feedback.text = "Unequipped all gear for %s." % merc.display_name()
	_refresh_roster()


func _refresh_contracts() -> void:
	_contracts = GameState.new_contracts()
	_selected_contract_index = -1
	_update_contract_status()
	_rebuild_contract_buttons()
	if not _contracts.is_empty():
		_select_contract(0)
	else:
		_update_contract_detail()
		_update_next_step()


func _mission_for_contract(contract: ContractData) -> Dictionary:
	return _content.get_mission_for_contract(contract.mission_id, contract.id, contract.era)


func _mission_objectives(mission: Dictionary) -> Array[String]:
	var labels: Array[String] = []
	var template: Array = mission.get("objective_template", [])
	for i in range(template.size()):
		var kind := str(template[i])
		match kind:
			"capture":
				labels.append("%d) Capture area" % (i + 1))
			"eliminate":
				labels.append("%d) Eliminate hostiles" % (i + 1))
			"extract":
				labels.append("%d) Extract" % (i + 1))
			_:
				labels.append("%d) %s" % [i + 1, kind.capitalize()])
	if labels.is_empty():
		labels.append("1) Secure area")
		labels.append("2) Eliminate hostiles")
		labels.append("3) Extract")
	return labels


func _setting_for_contract(contract: ContractData, mission: Dictionary) -> String:
	var explicit := str(mission.get("setting", ""))
	if explicit != "":
		return explicit
	if contract.era == "cold_war":
		return "Cold War conflict zone"
	if contract.era == "modern":
		return "Modern conflict zone"
	return "WWII European theatre (forest/outpost zone)"


func _contract_card_text(index: int) -> String:
	var c := _contracts[index]
	var mission := _mission_for_contract(c)
	var mission_name := str(mission.get("name", "Mission"))
	var objective_count := 3
	var template: Array = mission.get("objective_template", [])
	if not template.is_empty():
		objective_count = template.size()
	var risk := "???" if c.difficulty_hidden else ("HARD" if c.is_hard else "STANDARD")
	var reward := "???" if c.reward_hidden else "x%.2f" % c.reward_multiplier
	var selected := "  [SELECTED]" if index == _selected_contract_index else ""
	return "%s  |  %s%s\n%s\nRisk: %s  |  Reward: %s  |  Objectives: %d" % [
		c.id.to_upper(),
		c.era.to_upper(),
		selected,
		mission_name,
		risk,
		reward,
		objective_count,
	]


func _update_contract_status() -> void:
	var lines: Array[String] = []
	if _contracts.is_empty():
		lines.append("No contracts available. Press Refresh Contracts.")
	else:
		lines.append("%d contract%s available. Select a card to reveal risk, reward, and mission brief." % [
			_contracts.size(),
			"" if _contracts.size() == 1 else "s",
		])
		if _selected_contract_index >= 0 and _selected_contract_index < _contracts.size():
			var selected := _contracts[_selected_contract_index]
			lines.append("Selected: %s (%s)" % [selected.id, selected.era.to_upper()])
	_status.text = "\n".join(lines)


func _rebuild_contract_buttons() -> void:
	for child in _buttons_box.get_children():
		_buttons_box.remove_child(child)
		child.queue_free()
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var btn := Button.new()
		btn.name = "ContractCard_%d" % i
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, 82.0)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.focus_mode = Control.FOCUS_ALL
		btn.tooltip_text = "Reveal and select this contract."
		btn.text = _contract_card_text(i)
		var accent := UITheme.COLOR_DANGER if (not c.difficulty_hidden and c.is_hard) else UITheme.COLOR_GOLD
		UITheme.style_card_button(btn, i == _selected_contract_index, accent)
		var idx := i
		btn.pressed.connect(func(selected_idx: int = idx) -> void: _select_contract(selected_idx))
		_buttons_box.add_child(btn)


func _select_contract(index: int) -> void:
	if index < 0 or index >= _contracts.size():
		return
	_selected_contract_index = index
	_contracts[index].reveal()
	GameState.active_contract = _contracts[index]
	_update_contract_status()
	_rebuild_contract_buttons()
	_update_contract_detail()
	_update_next_step()


func _update_contract_detail() -> void:
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_contract_detail.text = "Select a contract to see mission setting and objectives."
		if _brief_detail_panel != null:
			UITheme.restyle_panel(_brief_detail_panel, "alt", 9)
		return
	var c := _contracts[_selected_contract_index]
	var mission := _mission_for_contract(c)
	var mission_name := str(mission.get("name", "Mission"))
	var era_name := c.era.to_upper()
	var setting := _setting_for_contract(c, mission)
	var objectives := "  ".join(_mission_objectives(mission))
	var enemy_ids: Array = mission.get("enemy_ids", [])
	var enemy_summary := _content.describe_enemy_composition(enemy_ids)
	if enemy_summary == "":
		enemy_summary = "Unknown"
	var weapon_line := "No merc selected."
	var merc := _selected_merc()
	if merc != null:
		var weapon := _content.get_weapon_for_class(merc.class_type)
		weapon_line = "Active merc: %s  |  %s  |  Weapon in mission: %s" % [
			merc.display_name(),
			IdentityRules.role_title(merc.class_type),
			str(weapon.get("name", "Unknown")),
		]
	_contract_detail.text = "Mission: %s (%s)\nSetting: %s\nEnemy forces: %s\nRisk: %s  |  Reward: x%.2f\nObjectives: %s\n%s" % [
		mission_name,
		era_name,
		setting,
		enemy_summary,
		"HARD" if c.is_hard else "STANDARD",
		c.reward_multiplier,
		objectives,
		weapon_line,
	]
	if _brief_detail_panel != null:
		var accent := UITheme.COLOR_DANGER if c.is_hard else UITheme.COLOR_BRASS_PALE
		UITheme.restyle_panel(_brief_detail_panel, "alt", 9, accent)


func _deploy_selected() -> void:
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_status.text += "\nSelect a contract first."
		return
	var contract := _contracts[_selected_contract_index]
	contract.reveal()
	if GameState.roster.is_empty():
		_status.text += "\nRecruit a mercenary before deploying."
		return
	GameState.start_mission(contract)
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")
