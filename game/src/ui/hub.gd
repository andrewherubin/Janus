extends Control

## Hub screen: command post roster, 3D mercenary showroom, recruitment and navigation.

const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")

var _status: Label
var _detail: Label
var _next_step: Label
var _identity_label: Label
var _specialization_label: Label
var _player_progress_label: Label
var _player_level_chip: PanelContainer
var _reveal_label: Label
var _reveal_stats_label: Label
var _reveal_name_label: Label
var _merc_name_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _portrait: MercenaryPortrait
var _model_preview: MercenaryModelPreview
var _reveal_preview: MercenaryModelPreview
var _roster_box: VBoxContainer
var _class_buttons: Dictionary = {}
var _capacity_chip: PanelContainer
var _class_chip: PanelContainer
var _rarity_chip: PanelContainer
var _level_chip: PanelContainer
var _state_chip: PanelContainer
var _reveal_class_chip: PanelContainer
var _reveal_rarity_chip: PanelContainer
var _empty_roster_label: Label
var _empty_roster_panel: PanelContainer
var _reveal_overlay: Control
var _player_xp_bar: ProgressBar
var _origin_tile: PanelContainer
var _weapon_tile: PanelContainer
var _xp_tile: PanelContainer
var _class_detail_panel: PanelContainer
var _identity_panel: PanelContainer
var _recruit_hint: Label
var _selected_class := "vanguard"
var _selected_merc_index := 0
var _reveal_text := ""
var _reveal_merc: MercenaryData = null
var _content := ContentService.new()
var _help_overlay = null


func _ready() -> void:
	_build_ui()
	_refresh()
	UITheme.request_focus(find_child("ArmoryButton", true, false) as Control)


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
	root.name = "HubRoot"
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		StoryCopy.HUB_EYEBROW,
		"Hub / Roster",
		StoryCopy.HUB_SUBTITLE
	)
	var header_right := header["right"] as HBoxContainer
	_player_level_chip = UITheme.make_chip("PLAYER LV 1", UITheme.COLOR_GOLD, false)
	_player_level_chip.name = "PlayerLevelChip"
	header_right.add_child(_player_level_chip)
	_capacity_chip = UITheme.make_chip("ROSTER 0 / 3", UITheme.COLOR_GOLD, false)
	_capacity_chip.name = "CapacityChip"
	header_right.add_child(_capacity_chip)

	var armory_btn := UITheme.make_button("ARMORY / DEPLOY", "primary", Vector2(176.0, 40.0))
	armory_btn.name = "ArmoryButton"
	armory_btn.tooltip_text = "Fit gear, pick a contract and deploy your active mercenary."
	armory_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/armory.tscn"))
	header_right.add_child(armory_btn)

	var lobby_btn := UITheme.make_button("Lobby", "secondary", Vector2(88.0, 38.0))
	lobby_btn.name = "LobbyButton"
	lobby_btn.tooltip_text = "Host or join a LAN co-op session."
	lobby_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/lobby.tscn"))
	header_right.add_child(lobby_btn)

	var settings_btn := UITheme.make_button("Settings", "ghost", Vector2(84.0, 38.0))
	settings_btn.name = "SettingsButton"
	settings_btn.tooltip_text = "Controls reference and local preferences."
	settings_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/settings.tscn"))
	header_right.add_child(settings_btn)

	var menu_btn := UITheme.make_button("Menu", "ghost", Vector2(70.0, 38.0))
	menu_btn.name = "MenuButton"
	menu_btn.tooltip_text = "Return to the main menu."
	menu_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/boot.tscn"))
	header_right.add_child(menu_btn)

	var status_panel := UITheme.make_panel("status", 10)
	status_panel.name = "CommandStrip"
	root.add_child(status_panel)
	var status_col := VBoxContainer.new()
	status_col.add_theme_constant_override("separation", 5)
	status_panel.add_child(status_col)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 14)
	status_col.add_child(status_row)
	var step_dot := UITheme.make_status_dot(UITheme.COLOR_GOLD, 8.0)
	status_row.add_child(step_dot)
	_next_step = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT, true)
	_next_step.name = "NextStep"
	_next_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_next_step)
	_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_status.name = "StatusLabel"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_status)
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
	body.name = "HubBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITheme.SPACE_MD)
	root.add_child(body)

	# Left: roster panel
	var left := UITheme.make_panel("panel", 14)
	left.name = "RosterPanel"
	left.custom_minimum_size = Vector2(300.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.95
	body.add_child(left)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)

	var roster_header := UITheme.make_section_header("Your Roster", "Select to activate", UITheme.COLOR_GOLD)
	roster_header.name = "RosterHeader"
	lv.add_child(roster_header)

	_roster_box = VBoxContainer.new()
	_roster_box.name = "RosterBox"
	_roster_box.add_theme_constant_override("separation", 7)
	lv.add_child(_roster_box)

	_empty_roster_panel = UITheme.make_panel("inset", 12)
	_empty_roster_panel.name = "EmptyRosterPanel"
	var empty_col := VBoxContainer.new()
	empty_col.add_theme_constant_override("separation", 7)
	_empty_roster_panel.add_child(empty_col)
	var empty_emblem := UITheme.make_emblem(38.0, UITheme.COLOR_BRASS_PALE, 0.55)
	empty_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	empty_col.add_child(empty_emblem)
	_empty_roster_label = UITheme.make_label(
		"No mercenaries on the books.\nRecruit your first mercenary from the panel on the right to begin.",
		UITheme.FONT_SMALL,
		UITheme.COLOR_MUTED,
		true
	)
	_empty_roster_label.name = "EmptyRosterLabel"
	_empty_roster_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_col.add_child(_empty_roster_label)
	var empty_hint := UITheme.make_label("Pick a role -> RECRUIT -> review the reveal", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, true)
	empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_col.add_child(empty_hint)
	lv.add_child(_empty_roster_panel)

	var tip_panel := UITheme.make_panel("alt", 10)
	tip_panel.name = "RosterNotesPanel"
	tip_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(tip_panel)
	var tip_col := VBoxContainer.new()
	tip_col.add_theme_constant_override("separation", 5)
	tip_panel.add_child(tip_col)
	var tip_header := UITheme.make_label("FIELD NOTES", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	tip_col.add_child(tip_header)
	var tip_label := UITheme.make_label(
		StoryCopy.HUB_FIELD_NOTES,
		UITheme.FONT_MICRO,
		UITheme.COLOR_MUTED,
		true
	)
	tip_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tip_col.add_child(tip_label)
	var support_row := HBoxContainer.new()
	support_row.name = "HubSupportActions"
	support_row.add_theme_constant_override("separation", 6)
	tip_col.add_child(support_row)
	var help_btn := UITheme.make_button("Field Manual", "secondary", Vector2(118.0, 32.0))
	help_btn.name = "HelpButton"
	help_btn.tooltip_text = "Replay the field manual: controls, aiming, revive, extraction and permadeath."
	help_btn.pressed.connect(_open_help)
	support_row.add_child(help_btn)
	var profile_btn := UITheme.make_button("Profile / Saves", "ghost", Vector2(118.0, 32.0))
	profile_btn.name = "ProfileButton"
	profile_btn.tooltip_text = "Manage the local profile, backups, journal and diagnostics."
	profile_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/profile.tscn"))
	support_row.add_child(profile_btn)

	# Center: selected mercenary showroom
	var center := UITheme.make_panel("hero", 14)
	center.name = "ShowcasePanel"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_stretch_ratio = 1.32
	body.add_child(center)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	center.add_child(cv)

	var merc_header := HBoxContainer.new()
	merc_header.name = "SelectedMercHeader"
	merc_header.add_theme_constant_override("separation", 10)
	cv.add_child(merc_header)

	_portrait = MercenaryPortrait.new()
	_portrait.name = "PortraitPreview"
	_portrait.custom_minimum_size = Vector2(54.0, 54.0)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	merc_header.add_child(_portrait)

	var merc_title_box := VBoxContainer.new()
	merc_title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_title_box.add_theme_constant_override("separation", 2)
	merc_header.add_child(merc_title_box)

	_merc_name_label = UITheme.make_label("NO ACTIVE MERCENARY", 21, UITheme.COLOR_GOLD_BRIGHT, false)
	_merc_name_label.name = "SelectedMercName"
	merc_title_box.add_child(_merc_name_label)

	var chips := HBoxContainer.new()
	chips.name = "SelectedMercChips"
	chips.add_theme_constant_override("separation", 6)
	merc_title_box.add_child(chips)
	_class_chip = UITheme.make_chip("VANGUARD", UITheme.COLOR_GOLD)
	chips.add_child(_class_chip)
	_rarity_chip = UITheme.make_chip("COMMON", UITheme.COLOR_MUTED)
	chips.add_child(_rarity_chip)
	_level_chip = UITheme.make_chip("LV 1", UITheme.COLOR_GOLD)
	chips.add_child(_level_chip)
	_state_chip = UITheme.make_chip("ACTIVE", UITheme.COLOR_SUCCESS)
	chips.add_child(_state_chip)

	var hp_col := VBoxContainer.new()
	hp_col.custom_minimum_size = Vector2(96.0, 0.0)
	hp_col.alignment = BoxContainer.ALIGNMENT_CENTER
	hp_col.add_theme_constant_override("separation", 3)
	merc_header.add_child(hp_col)
	_hp_label = UITheme.make_label("HP -", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_col.add_child(_hp_label)
	_hp_bar = UITheme.make_progress_bar(100.0, 100.0, UITheme.COLOR_SUCCESS, 8.0)
	_hp_bar.name = "HpBar"
	_hp_bar.custom_minimum_size = Vector2(96.0, 8.0)
	hp_col.add_child(_hp_bar)

	_model_preview = MercenaryModelPreview.new()
	_model_preview.name = "ModelPreview"
	_model_preview.custom_minimum_size = Vector2(0.0, 120.0)
	_model_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(_model_preview)

	var identity_panel := UITheme.make_panel("alt", 10)
	identity_panel.name = "IdentityPanel"
	cv.add_child(identity_panel)
	_identity_panel = identity_panel

	var identity_v := VBoxContainer.new()
	identity_v.add_theme_constant_override("separation", 6)
	identity_panel.add_child(identity_v)

	var tiles_row := HBoxContainer.new()
	tiles_row.name = "IdentityTiles"
	tiles_row.add_theme_constant_override("separation", 6)
	identity_v.add_child(tiles_row)
	_origin_tile = UITheme.make_stat_tile("Origin", "-", UITheme.COLOR_BRASS_PALE, 12)
	_origin_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tiles_row.add_child(_origin_tile)
	_weapon_tile = UITheme.make_stat_tile("Class weapon", "-", UITheme.COLOR_GOLD, 12)
	_weapon_tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tiles_row.add_child(_weapon_tile)
	_xp_tile = UITheme.make_stat_tile("XP", "-", UITheme.COLOR_INFO, 12)
	_xp_tile.custom_minimum_size = Vector2(92.0, 0.0)
	tiles_row.add_child(_xp_tile)

	_identity_label = UITheme.make_label("No mercenaries yet.\nPick a class on the right and recruit your first mercenary.", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_identity_label.name = "IdentityLabel"
	_identity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity_v.add_child(_identity_label)

	var spec_panel := UITheme.make_panel("rail", 8)
	spec_panel.name = "SpecializationPanel"
	identity_v.add_child(spec_panel)
	var spec_v := VBoxContainer.new()
	spec_v.add_theme_constant_override("separation", 2)
	spec_panel.add_child(spec_v)
	var spec_kicker := UITheme.make_label("SPECIALIZATION TRACK", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	spec_v.add_child(spec_kicker)
	_specialization_label = UITheme.make_label("Specializations: none", UITheme.FONT_MICRO, UITheme.COLOR_INFO, true)
	_specialization_label.name = "SpecializationLabel"
	_specialization_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spec_v.add_child(_specialization_label)

	# Right: recruitment panel
	var right := UITheme.make_panel("panel", 14)
	right.name = "RecruitPanel"
	right.custom_minimum_size = Vector2(330.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right.add_child(rv)

	var rtitle := UITheme.make_section_header("Recruit Mercenary", "Max roster: 3", UITheme.COLOR_GOLD)
	rv.add_child(rtitle)

	var rsub := UITheme.make_label("1) Pick a role  2) Review the kit  3) Recruit", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	rv.add_child(rsub)

	var class_list := VBoxContainer.new()
	class_list.name = "ClassList"
	class_list.add_theme_constant_override("separation", 6)
	rv.add_child(class_list)
	for class_type in ["vanguard", "marksman", "support", "specialist"]:
		var b := Button.new()
		b.name = "ClassButton_%s" % class_type
		b.custom_minimum_size = Vector2(0.0, 42.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_ALL
		b.tooltip_text = _class_description(str(class_type))
		b.pressed.connect(func(ct: String = str(class_type)) -> void: _select_class(ct))
		_class_buttons[str(class_type)] = b
		class_list.add_child(b)

	var detail_panel := UITheme.make_panel("alt", 10)
	detail_panel.name = "ClassDetailPanel"
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(detail_panel)
	_class_detail_panel = detail_panel
	_detail = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_detail.name = "ClassDetail"
	_detail.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	detail_panel.add_child(_detail)

	var recruit := Button.new()
	recruit.name = "RecruitButton"
	recruit.text = "RECRUIT VANGUARD"
	recruit.custom_minimum_size = Vector2(0.0, 46.0)
	recruit.focus_mode = Control.FOCUS_ALL
	recruit.tooltip_text = "Sign the selected role onto your roster."
	UITheme.style_button(recruit, "primary")
	recruit.pressed.connect(_on_recruit)
	rv.add_child(recruit)

	_recruit_hint = UITheme.make_label(
		"Each recruit rolls a unique name, callsign, origin, look, and class weapon. Their look carries into missions.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	rv.add_child(_recruit_hint)

	_build_reveal_overlay()
	_build_help_overlay()
	UITheme.play_entrance(root, 0.0, 0.18)


func _build_help_overlay() -> void:
	if _help_overlay != null:
		return
	_help_overlay = OnboardingOverlayScript.new()
	_help_overlay.name = "HubHelpOverlay"
	_help_overlay.visible = false
	add_child(_help_overlay)
	_help_overlay.closed.connect(_on_help_closed)


func _open_help() -> void:
	if _help_overlay == null:
		_build_help_overlay()
	_help_overlay.open(true)


func _on_help_closed(_dont_show_again: bool, _skipped: bool) -> void:
	GameState.record_onboarding_replay()
	UITheme.request_focus(find_child("ArmoryButton", true, false) as Control)


func _build_reveal_overlay() -> void:
	_reveal_overlay = Control.new()
	_reveal_overlay.name = "RecruitRevealOverlay"
	_reveal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reveal_overlay.visible = false
	_reveal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_reveal_overlay)

	var dim := ColorRect.new()
	dim.name = "RevealDimmer"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.016, 0.014, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_reveal_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.name = "RevealCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_overlay.add_child(center)

	var panel := UITheme.make_panel("modal", 18)
	panel.name = "RevealPanel"
	panel.custom_minimum_size = Vector2(792.0, 438.0)
	center.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SPACE_LG)
	panel.add_child(row)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(306.0, 0.0)
	left.add_theme_constant_override("separation", 4)
	row.add_child(left)
	var reveal_kicker := UITheme.make_label("CONTRACT SIGNED // PERSONNEL FILE", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	left.add_child(reveal_kicker)
	var reveal_title := UITheme.make_label("NEW RECRUIT", 24, UITheme.COLOR_GOLD, false)
	left.add_child(reveal_title)
	_reveal_preview = MercenaryModelPreview.new()
	_reveal_preview.name = "RecruitRevealPreview"
	_reveal_preview.custom_minimum_size = Vector2(300.0, 330.0)
	_reveal_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_reveal_preview)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)

	var name_kicker := UITheme.make_label("ASSIGNED OPERATIVE", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
	right.add_child(name_kicker)
	_reveal_name_label = UITheme.make_label("", 24, UITheme.COLOR_GOLD_BRIGHT, true)
	_reveal_name_label.name = "RevealNameLabel"
	right.add_child(_reveal_name_label)
	var reveal_chips := HBoxContainer.new()
	reveal_chips.add_theme_constant_override("separation", 6)
	right.add_child(reveal_chips)
	_reveal_class_chip = UITheme.make_chip("VANGUARD", UITheme.COLOR_GOLD)
	reveal_chips.add_child(_reveal_class_chip)
	_reveal_rarity_chip = UITheme.make_chip("COMMON", UITheme.COLOR_MUTED)
	reveal_chips.add_child(_reveal_rarity_chip)

	var stats_panel := UITheme.make_panel("alt", 10)
	stats_panel.name = "RevealStatsPanel"
	right.add_child(stats_panel)
	_reveal_stats_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_reveal_stats_label.name = "RevealStatsLabel"
	stats_panel.add_child(_reveal_stats_label)

	_reveal_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_SUCCESS, true)
	_reveal_label.name = "RevealLabel"
	_reveal_label.visible = false
	right.add_child(_reveal_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(spacer)

	var actions_hint := UITheme.make_label("Review the kit, then assign or head straight to the Armory to deploy.", UITheme.FONT_MICRO, UITheme.COLOR_DIM, true)
	right.add_child(actions_hint)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	right.add_child(actions)
	var dismiss := UITheme.make_button("ASSIGN & REVIEW", "secondary", Vector2(156.0, 42.0))
	dismiss.name = "RevealDismissButton"
	dismiss.pressed.connect(_dismiss_reveal)
	actions.add_child(dismiss)
	var to_armory := UITheme.make_button("ARMORY / DEPLOY", "primary", Vector2(164.0, 42.0))
	to_armory.name = "RevealArmoryButton"
	to_armory.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/armory.tscn"))
	actions.add_child(to_armory)


func _class_button_text(class_type: String) -> String:
	var weapon := _content.get_weapon_for_class(class_type)
	var wname := str(weapon.get("name", class_type))
	var selected := "  [SELECTED]" if class_type == _selected_class else ""
	return "%s  |  %s%s" % [class_type.capitalize(), wname, selected]


func _select_class(class_type: String) -> void:
	_selected_class = class_type
	_refresh()


func _class_description(class_type: String) -> String:
	match class_type:
		"vanguard":
			return "Frontline fighter. Reliable in close/mid fights and easier to keep alive."
		"marksman":
			return "Precision shooter. Strong at range, rewards careful aim."
		"support":
			return "Squad anchor. Balanced and dependable for sustained fights."
		"specialist":
			return "High-risk technical role. Lower margin for error, high payoff."
		_:
			return "Mercenary."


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


func _build_roster_card(merc: MercenaryData, i: int) -> Button:
	var selected := i == _selected_merc_index
	var accent := IdentityRules.class_accent(merc.class_type)
	var btn := Button.new()
	btn.name = "MercCard_%d" % i
	btn.custom_minimum_size = Vector2(0.0, 94.0)
	btn.clip_contents = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.tooltip_text = "Select %s as the active mercenary." % merc.display_name()
	UITheme.style_card_button(btn, selected, accent)

	var margin := MarginContainer.new()
	margin.name = "CardMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 4)
	btn.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	var preview := MercenaryModelPreview.new()
	preview.name = "CardModel_%d" % i
	preview.compact = true
	preview.custom_minimum_size = Vector2(56.0, 78.0)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(preview)
	preview.set_merc(merc)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	info.add_child(name_row)
	var name_label := UITheme.make_label(merc.display_name(), 14, UITheme.COLOR_GOLD_BRIGHT if selected else UITheme.COLOR_TEXT, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(name_label)
	if merc.merc_uuid == GameState.selected_merc_uuid:
		var active_chip := UITheme.make_chip("ACTIVE", UITheme.COLOR_SUCCESS, false)
		active_chip.name = "CardActiveChip"
		name_row.add_child(active_chip)

	var role_label := UITheme.make_label(IdentityRules.role_title(merc.class_type), UITheme.FONT_MICRO, accent, false)
	role_label.clip_text = true
	role_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(role_label)

	var stats_text := "Lv %d  |  %s  |  HP %d/%d  |  %s" % [
		merc.level,
		merc.rarity.capitalize(),
		merc.health,
		merc.max_health,
		merc.state.capitalize(),
	]
	if merc.merc_uuid == GameState.selected_merc_uuid:
		stats_text = "ACTIVE  |  " + stats_text
	var stats_label := UITheme.make_label(stats_text, UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	stats_label.clip_text = true
	stats_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(stats_label)

	var hp_ratio := float(clampi(merc.health, 0, maxi(1, merc.max_health))) / float(maxi(1, merc.max_health))
	var hp_color := UITheme.COLOR_SUCCESS
	if hp_ratio <= 0.25:
		hp_color = UITheme.COLOR_DANGER
	elif hp_ratio <= 0.55:
		hp_color = UITheme.COLOR_WARNING
	var card_hp := UITheme.make_progress_bar(float(clampi(merc.health, 0, merc.max_health)), float(maxi(1, merc.max_health)), hp_color, 5.0)
	card_hp.name = "CardHpBar"
	info.add_child(card_hp)

	_ignore_mouse_children(btn)
	btn.pressed.connect(func(selected_idx: int = i) -> void: _select_merc(selected_idx))
	return btn


func _rebuild_roster_cards() -> void:
	for child in _roster_box.get_children():
		_roster_box.remove_child(child)
		child.queue_free()
	for i in range(GameState.roster.size()):
		_roster_box.add_child(_build_roster_card(GameState.roster[i], i))
	var is_empty := GameState.roster.is_empty()
	_empty_roster_label.visible = is_empty
	if _empty_roster_panel != null:
		_empty_roster_panel.visible = is_empty


func _refresh_identity_panel() -> void:
	var merc := _selected_merc()
	if merc == null:
		_portrait.visible = false
		_portrait.set_merc(null)
		_model_preview.visible = false
		_model_preview.set_merc(null)
		_merc_name_label.text = "NO ACTIVE MERCENARY"
		UITheme.set_chip_text(_class_chip, "NO MERC")
		UITheme.restyle_chip(_class_chip, UITheme.COLOR_DIM)
		UITheme.set_chip_text(_rarity_chip, "-")
		UITheme.restyle_chip(_rarity_chip, UITheme.COLOR_DIM)
		UITheme.set_chip_text(_level_chip, "LV -")
		UITheme.set_chip_text(_state_chip, "EMPTY")
		UITheme.restyle_chip(_state_chip, UITheme.COLOR_DIM)
		_hp_label.text = "HP -"
		_hp_bar.value = 0.0
		UITheme.set_stat_tile(_origin_tile, "-", UITheme.COLOR_DIM)
		UITheme.set_stat_tile(_weapon_tile, "-", UITheme.COLOR_DIM)
		UITheme.set_stat_tile(_xp_tile, "-", UITheme.COLOR_DIM)
		_identity_label.text = "No mercenaries yet.\nPick a class on the right and recruit your first mercenary."
		_specialization_label.text = "Specializations: none"
		if _identity_panel != null:
			UITheme.restyle_panel(_identity_panel, "alt", 10)
		return
	_portrait.visible = true
	_portrait.set_merc(merc)
	_model_preview.visible = true
	_model_preview.set_merc(merc)
	_merc_name_label.text = merc.display_name()

	var accent := IdentityRules.class_accent(merc.class_type)
	UITheme.set_chip_text(_class_chip, merc.class_type.to_upper())
	UITheme.restyle_chip(_class_chip, accent)
	UITheme.set_chip_text(_rarity_chip, merc.rarity.to_upper())
	UITheme.restyle_chip(_rarity_chip, UITheme.rarity_color(merc.rarity))
	UITheme.set_chip_text(_level_chip, "LV %d" % merc.level)
	UITheme.set_chip_text(_state_chip, merc.state.to_upper())
	var state_color := UITheme.COLOR_SUCCESS
	if merc.state == "dead":
		state_color = UITheme.COLOR_DANGER
	elif merc.state == "extracted":
		state_color = UITheme.COLOR_WARNING
	UITheme.restyle_chip(_state_chip, state_color)
	_hp_label.text = "HP %d/%d" % [merc.health, maxi(1, merc.max_health)]
	_hp_bar.max_value = float(maxi(1, merc.max_health))
	_hp_bar.value = float(clampi(merc.health, 0, merc.max_health))
	var hp_ratio := float(merc.health) / float(maxi(1, merc.max_health))
	var hp_color := UITheme.COLOR_SUCCESS
	if hp_ratio <= 0.25:
		hp_color = UITheme.COLOR_DANGER
	elif hp_ratio <= 0.55:
		hp_color = UITheme.COLOR_WARNING
	UITheme.restyle_progress_bar(_hp_bar, hp_color)

	var xp_floor := ProgressionRules.total_xp_for_level(merc.level)
	var xp_next := ProgressionRules.total_xp_for_level(merc.level + 1)
	var needed := maxi(1, xp_next - xp_floor)
	var into := maxi(0, merc.xp - xp_floor)
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var wname := str(weapon.get("name", "Weapon"))
	UITheme.set_stat_tile(_origin_tile, IdentityRules.origin_label(merc.origin), UITheme.COLOR_BRASS_PALE)
	UITheme.set_stat_tile(_weapon_tile, wname, accent)
	UITheme.set_stat_tile(_xp_tile, "%d / %d" % [into, needed], UITheme.COLOR_INFO)
	var lines: Array[String] = []
	lines.append("%s  |  %s" % [merc.display_name(), IdentityRules.role_title(merc.class_type)])
	lines.append("Era: %s  |  Origin: %s  |  %s" % [IdentityRules.origin_era_label(merc.origin_era), IdentityRules.origin_label(merc.origin), merc.rarity.capitalize()])
	lines.append(merc.background)
	lines.append("Look: %s" % IdentityRules.appearance_summary(merc))
	_identity_label.text = "\n".join(lines)
	_specialization_label.text = _specialization_summary(merc)
	if _identity_panel != null:
		UITheme.restyle_panel(_identity_panel, "alt", 10)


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
		next_parts.append("%s at Lv %d (%s)" % [
			str(effect.get("name", spec_key)),
			int(requirements[spec_id]),
			_specialization_bonus_text(effect),
		])
	if not next_parts.is_empty():
		summary += "\nNext unlock: " + ", ".join(next_parts)
	else:
		summary += "\nAll class specializations unlocked."
	return summary


func _specialization_bonus_text(effect: Dictionary) -> String:
	var percent := int(effect.get("xp_bonus_percent", 0))
	if percent > 0:
		return "+%d%% mission XP" % percent
	return "no bonus"


func _refresh() -> void:
	_sync_selected_index()
	_rebuild_roster_cards()
	_refresh_identity_panel()

	var roster_count := GameState.roster.size()
	_status.text = "Roster: %d / 3" % roster_count
	if GameState.last_result != "":
		_status.text += "  |  Last mission: %s" % GameState.last_result
	UITheme.set_chip_text(_capacity_chip, "ROSTER %d / 3" % roster_count)
	UITheme.restyle_chip(_capacity_chip, UITheme.COLOR_WARNING if roster_count >= 3 else UITheme.COLOR_GOLD)
	UITheme.set_chip_text(_player_level_chip, "PLAYER LV %d" % GameState.player_level)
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
	if roster_count == 0:
		_next_step.text = "NEXT STEP: Recruit your first mercenary, then open Armory / Deploy."
	elif roster_count >= 3:
		_next_step.text = "NEXT STEP: Roster full. Review your active mercenary, then open Armory / Deploy to fit gear and pick a contract."
	else:
		_next_step.text = "NEXT STEP: Review recruits, pick your active mercenary, then open Armory / Deploy to fit gear and choose a contract."

	_reveal_label.text = _reveal_text
	_reveal_label.visible = _reveal_text != ""

	for class_type in _class_buttons.keys():
		var b := _class_buttons[class_type] as Button
		if b != null:
			var ct := str(class_type)
			b.text = _class_button_text(ct)
			UITheme.style_card_button(b, ct == _selected_class, IdentityRules.class_accent(ct), true)

	var weapon := _content.get_weapon_for_class(_selected_class)
	var wname := str(weapon.get("name", "Weapon"))
	var damage := "%s-%s" % [str(weapon.get("damage_min", "?")), str(weapon.get("damage_max", "?"))]
	var rng := str(weapon.get("range", "?"))
	var rof := str(weapon.get("fire_rate", "?"))
	var mag := str(weapon.get("magazine_size", "?"))
	var capacity := RosterRules.get_class_capacity(_selected_class)
	_detail.text = "%s: %s\n%s  |  DMG %s  |  Rng %s  |  RoF %ss  |  Mag %s\nGear slots %d  |  1/15 rare baseline" % [
		IdentityRules.role_title(_selected_class),
		_class_description(_selected_class),
		wname,
		damage,
		rng,
		rof,
		mag,
		capacity,
	]
	if _class_detail_panel != null:
		UITheme.restyle_panel(_class_detail_panel, "rail", 10, IdentityRules.class_accent(_selected_class))

	var recruit_btn := find_child("RecruitButton", true, false) as Button
	if recruit_btn != null:
		recruit_btn.disabled = roster_count >= 3
		recruit_btn.text = "ROSTER FULL (3 / 3)" if roster_count >= 3 else "RECRUIT %s" % _selected_class.to_upper()
		if recruit_btn.disabled:
			recruit_btn.tooltip_text = "Roster is full. Mercenaries are permanent; losses cannot be replaced past the cap."
		else:
			recruit_btn.tooltip_text = "Recruit a %s for your roster." % IdentityRules.role_title(_selected_class)
	if _recruit_hint != null:
		if roster_count >= 3:
			_recruit_hint.text = "Roster full. Deploy from Armory; fallen mercenaries permanently open a slot."
		else:
			_recruit_hint.text = "Each recruit rolls a unique name, callsign, origin, look, and class weapon. Their look carries into missions."


func _select_merc(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	_selected_merc_index = index
	GameState.select_merc(GameState.roster[index].merc_uuid)
	_refresh()


func _show_reveal(merc: MercenaryData) -> void:
	if merc == null:
		return
	_reveal_merc = merc
	_reveal_preview.set_merc(merc)
	_reveal_name_label.text = merc.display_name()
	UITheme.set_chip_text(_reveal_class_chip, merc.class_type.to_upper())
	UITheme.restyle_chip(_reveal_class_chip, IdentityRules.class_accent(merc.class_type))
	UITheme.set_chip_text(_reveal_rarity_chip, merc.rarity.to_upper())
	UITheme.restyle_chip(_reveal_rarity_chip, UITheme.rarity_color(merc.rarity))
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var wname := str(weapon.get("name", "Weapon"))
	var weapon_id := str(weapon.get("id", ""))
	_reveal_stats_label.text = "Role: %s\nRarity: %s  |  Level %d  |  HP %d/%d\nOrigin: %s\nWeapon: %s (%s)  |  Gear slots: %d\nLook: %s" % [
		IdentityRules.role_title(merc.class_type),
		merc.rarity.capitalize(),
		merc.level,
		merc.health,
		merc.max_health,
		IdentityRules.origin_label(merc.origin),
		wname,
		weapon_id,
		RosterRules.get_class_capacity(merc.class_type),
		IdentityRules.appearance_summary(merc),
	]
	_reveal_label.text = _reveal_text
	_reveal_label.visible = true
	_reveal_overlay.visible = true


func _dismiss_reveal() -> void:
	_reveal_overlay.visible = false
	_reveal_label.visible = false
	_reveal_text = ""
	_reveal_merc = null
	_reveal_preview.set_merc(null)


func _on_recruit() -> void:
	var merc := GameState.recruit_merc(_selected_class)
	if merc == null:
		_status.text = "Roster full (3 / 3)."
		return
	GameState.select_merc(merc.merc_uuid)
	_reveal_text = IdentityRules.recruit_reveal(merc)
	_reveal_merc = merc
	_refresh()
	_show_reveal(merc)
