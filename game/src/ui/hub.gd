extends Control

## Tabbed command shell: Deploy -> Mercenaries -> Recruit -> Contracts ->
## Armory -> Multiplayer. Atmospheric platform/map-forward layout with concise
## labels, compact visual cues and selected-item detail drawers.

const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")
const TABS: Array[String] = ["deploy", "mercenaries", "recruit", "contracts", "armory", "multiplayer"]
const TAB_LABELS: Dictionary = {
	"deploy": "DEPLOY",
	"mercenaries": "SECTION",
	"recruit": "RECRUIT",
	"contracts": "ORDERS",
	"armory": "KIT",
	"multiplayer": "LAN",
}
const TAB_GLYPHS: Dictionary = {
	"deploy": "deploy",
	"mercenaries": "mercenaries",
	"recruit": "recruit",
	"contracts": "contracts",
	"armory": "armory",
	"multiplayer": "multiplayer",
}
const FLOW_STEPS: Array[Dictionary] = [
	{"id": "deploy", "label": "DEPLOY", "node": "FlowStep_Deploy"},
	{"id": "contracts", "label": "ORDERS", "node": "FlowStep_Contracts"},
	{"id": "armory", "label": "KIT", "node": "FlowStep_Armory"},
]
const WEAPON_STAT_ROWS := [
	["DMG", "damage_max", 70.0],
	["RNG", "range", 100.0],
	["ROF", "fire_rate", 0.25],
	["MAG", "magazine_size", 20.0],
]

var _content := ContentService.new()
var _active_tab := ""
var _root: VBoxContainer = null
var _pages_root: VBoxContainer = null
var _pages: Dictionary = {}
var _page_built: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _flow_chips: Dictionary = {}
var _next_step: Label = null
var _player_level_chip: PanelContainer = null
var _capacity_chip: PanelContainer = null
var _help_overlay = null

var _locked_merc_uuid := ""
var _locked_contract_id := ""
var _inspect_merc_uuid := ""
var _selected_recruit_index := 0
var _contracts: Array[ContractData] = []
var _selected_contract_index := -1
var _lobby_panel: LobbyPanel = null

# Deploy page widgets
var _deploy_rows_box: VBoxContainer = null
var _deploy_roster_pips: HBoxContainer = null
var _deploy_empty_panel: PanelContainer = null
var _deploy_bay: PlatformBay = null
var _deploy_squad_bays: Array[PlatformBay] = []
var _deploy_squad_summary: Label = null
var _deploy_lock_btn: Button = null
var _deploy_hint: Label = null
var _player_progress_label: Label = null
var _player_xp_bar: ProgressBar = null

# Mercenaries page widgets
var _merc_bays: Array[PlatformBay] = []
var _merc_detail_name: Label = null
var _merc_chips_box: HBoxContainer = null
var _merc_stat_box: VBoxContainer = null
var _merc_detail_label: Label = null
var _merc_custom_feedback: Label = null
var _merc_active_btn: Button = null
var _merc_appearance: Dictionary = {}

# Recruit page widgets
var _recruit_bays: Array[PlatformBay] = []
var _recruit_detail_name: Label = null
var _recruit_chips_box: HBoxContainer = null
var _recruit_stats_box: VBoxContainer = null
var _recruit_detail_label: Label = null
var _recruit_note: Label = null
var _recruit_feedback: Label = null
var _recruit_refresh_btn: Button = null
var _recruit_sign_btn: Button = null

# Contracts page widgets
var _contract_map: TacticalMap = null
var _contract_cards_box: HBoxContainer = null
var _contracts_status: Label = null
var _contract_detail_panel: PanelContainer = null
var _contract_detail_title: Label = null
var _contract_detail_meta: Label = null
var _contract_meta_row: HBoxContainer = null
var _contract_risk_chip: PanelContainer = null
var _contract_reward_chip: PanelContainer = null
var _contract_side_chip: PanelContainer = null
var _contract_era_chip: PanelContainer = null
var _contract_objectives_box: HBoxContainer = null
var _contract_enemy_label: Label = null
var _contract_merc_row: HBoxContainer = null
var _contract_merc_glyph: CommandGlyph = null
var _contract_merc_label: Label = null
var _contract_placeholder: VBoxContainer = null
var _contract_placeholder_glyph: CommandGlyph = null
var _contract_placeholder_label: Label = null
var _contract_detail_content: VBoxContainer = null
var _contract_lock_hint: Label = null
var _refresh_contracts_btn: Button = null
var _contract_lock_btn: Button = null

# Armory page widgets
var _armory_roster_box: HBoxContainer = null
var _armory_bay: PlatformBay = null
var _armory_weapon_label: Label = null
var _armory_gear_pips_box: HBoxContainer = null
var _armory_loadout_label: Label = null
var _armory_loadout_feedback: Label = null
var _armory_equip_btn: Button = null
var _armory_unequip_btn: Button = null
var _armory_appearance: Dictionary = {}
var _armory_appearance_summary: Label = null
var _armory_appearance_feedback: Label = null
var _armory_status: Label = null
var _armory_readiness_chip: PanelContainer = null
var _armory_contract_panel: PanelContainer = null
var _armory_contract_title: Label = null
var _armory_contract_detail: Label = null
var _armory_check_panel: PanelContainer = null
var _armory_checklist: VBoxContainer = null
var _armory_check_rows: Dictionary = {}
var _armory_deploy_btn: Button = null


func _ready() -> void:
	_build_ui()
	var initial_tab := GameState.consume_shell_tab_request("deploy")
	_switch_tab(initial_tab, false)
	var focus_control := _primary_focus_control(initial_tab)
	if focus_control == null:
		focus_control = _tab_buttons.get(initial_tab) as Control
	UITheme.request_focus(focus_control)


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	_root = VBoxContainer.new()
	_root.name = "CommandShellRoot"
	_root.add_theme_constant_override("separation", 5)
	margin.add_child(_root)

	_build_command_header()

	var rule := UITheme.make_divider(Color(0.44, 0.39, 0.25, 0.58), 1)
	rule.name = "HeaderRule"
	_root.add_child(rule)

	var tab_bar := HBoxContainer.new()
	tab_bar.name = "TabBar"
	tab_bar.add_theme_constant_override("separation", 5)
	_root.add_child(tab_bar)
	for tab_id in TABS:
		var tab_btn := UITheme.make_button(str(TAB_LABELS[tab_id]), "tab", Vector2(0.0, 32.0))
		tab_btn.name = "Tab_%s" % tab_id
		tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_btn.focus_mode = Control.FOCUS_ALL
		tab_btn.clip_text = true
		tab_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UITheme.add_button_glyph(tab_btn, str(TAB_GLYPHS[tab_id]), UITheme.COLOR_BRASS_PALE, 15.0, 10.0)
		tab_btn.pressed.connect(_switch_tab.bind(tab_id, true))
		tab_bar.add_child(tab_btn)
		_tab_buttons[tab_id] = tab_btn

	var flow_strip := UITheme.make_panel("status", 4)
	flow_strip.name = "FlowStrip"
	_root.add_child(flow_strip)
	var flow_row := HBoxContainer.new()
	flow_row.name = "FlowRow"
	flow_row.add_theme_constant_override("separation", 5)
	flow_strip.add_child(flow_row)
	for i in range(FLOW_STEPS.size()):
		if i > 0:
			var arrow := UITheme.make_glyph("chevron_right", 10.0, UITheme.COLOR_DIM, 0.7)
			arrow.name = "FlowArrow_%d" % i
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			flow_row.add_child(arrow)
		var step: Dictionary = FLOW_STEPS[i]
		var chip := PanelContainer.new()
		chip.name = str(step["node"])
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip_row := HBoxContainer.new()
		chip_row.add_theme_constant_override("separation", 4)
		chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var flow_glyph := UITheme.make_glyph("dot", 9.0, UITheme.COLOR_DIM, 0.9)
		flow_glyph.name = "FlowGlyph"
		flow_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip_row.add_child(flow_glyph)
		var chip_label := UITheme.make_label(str(step["label"]), UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
		chip_label.name = "ChipLabel"
		chip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip_row.add_child(chip_label)
		chip.add_child(chip_row)
		UITheme.restyle_chip(chip, UITheme.COLOR_DIM)
		flow_row.add_child(chip)
		_flow_chips[str(step["id"])] = chip
	var flow_spacer := Control.new()
	flow_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow_row.add_child(flow_spacer)
	_next_step = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD_BRIGHT, false)
	_next_step.name = "NextStep"
	_next_step.clip_text = true
	_next_step.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_next_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	flow_row.add_child(_next_step)

	_pages_root = VBoxContainer.new()
	_pages_root.name = "PagesRoot"
	_pages_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pages_root.add_theme_constant_override("separation", 0)
	_root.add_child(_pages_root)
	for tab_id in TABS:
		var page := VBoxContainer.new()
		page.name = "Page_%s" % tab_id
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.visible = false
		_pages_root.add_child(page)
		_pages[tab_id] = page
		_page_built[tab_id] = false

	_build_help_overlay()
	UITheme.play_entrance(_root, 0.0, 0.18)


func _build_command_header() -> void:
	var header := HBoxContainer.new()
	header.name = "ScreenHeader"
	header.add_theme_constant_override("separation", 8)
	_root.add_child(header)

	var logo_frame := PanelContainer.new()
	logo_frame.name = "HeaderLogoFrame"
	logo_frame.custom_minimum_size = Vector2(38.0, 38.0)
	logo_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := UITheme.panel_box(Color(0.070, 0.085, 0.072, 0.96), UITheme.COLOR_BORDER, 1, 6, 3)
	frame_style.border_width_top = 2
	frame_style.border_color = UITheme.COLOR_BRASS_PALE
	logo_frame.add_theme_stylebox_override("panel", frame_style)
	header.add_child(logo_frame)
	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "HeaderLogo"
		logo.texture = logo_tex as Texture2D
		logo.custom_minimum_size = Vector2(30.0, 30.0)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo_frame.add_child(logo)
	else:
		var emblem := UITheme.make_emblem(30.0, UITheme.COLOR_GOLD, 0.9)
		emblem.name = "HeaderLogo"
		logo_frame.add_child(emblem)

	var title_box := VBoxContainer.new()
	title_box.name = "HeaderTitleBox"
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", -1)
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(title_box)
	var eyebrow := UITheme.make_label("JANUS COMPANY", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	eyebrow.name = "HeaderEyebrow"
	title_box.add_child(eyebrow)
	var title := UITheme.make_label("COMMAND POST", 21, UITheme.COLOR_GOLD, false)
	title.name = "ScreenTitle"
	title_box.add_child(title)

	var header_right := HBoxContainer.new()
	header_right.name = "HeaderActions"
	header_right.alignment = BoxContainer.ALIGNMENT_END
	header_right.add_theme_constant_override("separation", 6)
	header_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(header_right)

	var player_box := VBoxContainer.new()
	player_box.name = "PlayerProgressBox"
	player_box.add_theme_constant_override("separation", 2)
	player_box.alignment = BoxContainer.ALIGNMENT_CENTER
	header_right.add_child(player_box)
	var player_row := HBoxContainer.new()
	player_row.alignment = BoxContainer.ALIGNMENT_END
	player_row.add_theme_constant_override("separation", 5)
	player_box.add_child(player_row)
	_player_level_chip = UITheme.make_chip("LV 1", UITheme.COLOR_GOLD, false)
	_player_level_chip.name = "PlayerLevelChip"
	player_row.add_child(_player_level_chip)
	_player_progress_label = UITheme.make_label("0/100 XP", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_player_progress_label.name = "PlayerProgressLabel"
	player_row.add_child(_player_progress_label)
	_player_xp_bar = UITheme.make_progress_bar(0.0, 100.0, UITheme.COLOR_GOLD, 4.0)
	_player_xp_bar.name = "PlayerXpBar"
	_player_xp_bar.custom_minimum_size = Vector2(112.0, 4.0)
	player_box.add_child(_player_xp_bar)

	_capacity_chip = UITheme.make_chip("ROSTER 0/3", UITheme.COLOR_GOLD, false)
	_capacity_chip.name = "CapacityChip"
	header_right.add_child(_capacity_chip)

	var settings_btn := UITheme.make_button("Settings", "ghost", Vector2(62.0, 30.0))
	settings_btn.name = "SettingsButton"
	settings_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	settings_btn.tooltip_text = "Preferences"
	settings_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/settings.tscn"))
	header_right.add_child(settings_btn)

	var profile_btn := UITheme.make_button("Profile", "ghost", Vector2(58.0, 30.0))
	profile_btn.name = "ProfileButton"
	profile_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	profile_btn.tooltip_text = "Profile & saves"
	profile_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/profile.tscn"))
	header_right.add_child(profile_btn)

	var help_btn := UITheme.make_button("Manual", "ghost", Vector2(60.0, 30.0))
	help_btn.name = "HelpButton"
	help_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	help_btn.tooltip_text = "Field manual"
	help_btn.pressed.connect(_open_help)
	header_right.add_child(help_btn)

	var menu_btn := UITheme.make_button("Menu", "ghost", Vector2(52.0, 30.0))
	menu_btn.name = "MenuButton"
	menu_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	menu_btn.tooltip_text = "Main menu"
	menu_btn.pressed.connect(_on_menu_pressed)
	header_right.add_child(menu_btn)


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
	var control := _primary_focus_control(_active_tab)
	if control == null:
		control = _tab_buttons.get(_active_tab) as Control
	UITheme.request_focus(control)


func _on_menu_pressed() -> void:
	SessionNet.disconnect_session()
	UITheme.change_scene(self, "res://game/src/ui/boot.tscn")


func _switch_tab(tab_id: String, focus_primary: bool = true) -> void:
	if not _pages.has(tab_id):
		return
	if tab_id == _active_tab and bool(_page_built.get(tab_id, false)):
		_refresh_active_page()
		_refresh_chrome()
		if focus_primary:
			UITheme.request_focus(_primary_focus_control(tab_id))
		return
	if _active_tab != "" and _pages.has(_active_tab):
		var previous := _pages[_active_tab] as Control
		previous.visible = false
		_deactivate_page(_active_tab)
	_active_tab = tab_id
	_ensure_page(tab_id)
	for id in TABS:
		var page := _pages[id] as Control
		page.visible = id == tab_id
	_activate_page(tab_id)
	_refresh_active_page()
	_refresh_chrome()
	if focus_primary:
		UITheme.request_focus(_primary_focus_control(tab_id))


func _ensure_page(tab_id: String) -> void:
	if bool(_page_built.get(tab_id, false)):
		return
	_page_built[tab_id] = true
	var page := _pages[tab_id] as VBoxContainer
	match tab_id:
		"deploy":
			_build_deploy_page(page)
		"mercenaries":
			_build_mercenaries_page(page)
		"recruit":
			_build_recruit_page(page)
		"contracts":
			_build_contracts_page(page)
		"armory":
			_build_armory_page(page)
		"multiplayer":
			_build_multiplayer_page(page)


func _activate_page(tab_id: String) -> void:
	match tab_id:
		"deploy":
			if _deploy_bay != null:
				_deploy_bay.set_page_active(true)
			for bay in _deploy_squad_bays:
				bay.set_page_active(true)
		"mercenaries":
			for bay in _merc_bays:
				bay.set_page_active(true)
		"recruit":
			for bay in _recruit_bays:
				bay.set_page_active(true)
		"armory":
			if _armory_bay != null:
				_armory_bay.set_page_active(true)
		"multiplayer":
			if _lobby_panel != null:
				_lobby_panel.set_page_active(true)


func _deactivate_page(tab_id: String) -> void:
	match tab_id:
		"deploy":
			if _deploy_bay != null:
				_deploy_bay.set_page_active(false)
			for bay in _deploy_squad_bays:
				bay.set_page_active(false)
		"mercenaries":
			for bay in _merc_bays:
				bay.set_page_active(false)
		"recruit":
			for bay in _recruit_bays:
				bay.set_page_active(false)
		"armory":
			if _armory_bay != null:
				_armory_bay.set_page_active(false)
		"multiplayer":
			if _lobby_panel != null:
				_lobby_panel.set_page_active(false)


func _refresh_active_page() -> void:
	match _active_tab:
		"deploy":
			_refresh_deploy()
		"mercenaries":
			_refresh_mercenaries()
		"recruit":
			_refresh_recruit()
		"contracts":
			_refresh_contracts_page()
		"armory":
			_refresh_armory()
		"multiplayer":
			if _lobby_panel != null:
				_lobby_panel.refresh_all()


func _refresh_after_state_change() -> void:
	_refresh_active_page()
	_refresh_chrome()


func _primary_focus_control(tab_id: String) -> Control:
	match tab_id:
		"deploy":
			if _deploy_lock_btn != null and not _deploy_lock_btn.disabled:
				return _deploy_lock_btn
		"mercenaries":
			if _merc_active_btn != null and not _merc_active_btn.disabled:
				return _merc_active_btn
		"recruit":
			if _recruit_sign_btn != null and not _recruit_sign_btn.disabled:
				return _recruit_sign_btn
			if _recruit_refresh_btn != null:
				return _recruit_refresh_btn
		"contracts":
			if _contract_lock_btn != null and not _contract_lock_btn.disabled:
				return _contract_lock_btn
		"armory":
			if _armory_deploy_btn != null and not _armory_deploy_btn.disabled:
				return _armory_deploy_btn
		"multiplayer":
			if _lobby_panel != null:
				var host_btn := _lobby_panel.find_child("HostButton", true, false) as Control
				if host_btn != null:
					return host_btn
	return null


func _refresh_chrome() -> void:
	var roster_count := GameState.roster.size()
	UITheme.set_chip_text(_capacity_chip, "ROSTER %d/3" % roster_count)
	UITheme.restyle_chip(_capacity_chip, UITheme.COLOR_WARNING if roster_count >= 3 else UITheme.COLOR_GOLD)
	UITheme.set_chip_text(_player_level_chip, "LV %d" % GameState.player_level)
	for tab_id in TABS:
		var tab_btn := _tab_buttons.get(tab_id) as Button
		if tab_btn == null:
			continue
		var variant := "tab_active" if tab_id == _active_tab else "tab"
		UITheme.style_button(tab_btn, variant)
		var glyph := tab_btn.find_child("ButtonGlyph", true, false) as CommandGlyph
		if glyph != null:
			glyph.set_glyph(
				str(TAB_GLYPHS[tab_id]),
				UITheme.COLOR_GOLD_BRIGHT if tab_id == _active_tab else UITheme.COLOR_BRASS_PALE,
				0.95 if tab_id == _active_tab else 0.72
			)
		tab_btn.set_meta("ui_sound", "ui_confirm" if tab_id == _active_tab else "ui_click")
	UITheme.set_label_color(_next_step, UITheme.accessibility_text_color(UITheme.COLOR_GOLD_BRIGHT))
	var merc_locked := _is_merc_locked()
	var contract_locked := _is_contract_locked()
	var ready := _is_deploy_ready()
	var step_states := {
		"deploy": _flow_state("deploy", merc_locked),
		"contracts": _flow_state("contracts", contract_locked),
		"armory": _flow_state("armory", ready),
	}
	for step in FLOW_STEPS:
		var id := str(step["id"])
		var chip := _flow_chips.get(id) as PanelContainer
		if chip == null:
			continue
		var state_key := str(step_states[id])
		var color := UITheme.COLOR_DIM
		var filled := false
		var icon := "dot"
		if state_key == "current":
			color = UITheme.COLOR_GOLD
			filled = true
			icon = "arrow_right"
		elif state_key == "done":
			color = UITheme.COLOR_SUCCESS
			icon = "check"
		UITheme.set_chip_text(chip, str(step["label"]))
		UITheme.restyle_chip(chip, color, filled)
		var flow_glyph := chip.find_child("FlowGlyph", true, false) as CommandGlyph
		if flow_glyph != null:
			var glyph_color := UITheme.COLOR_GOLD_DARK if filled else UITheme.accessibility_text_color(color)
			flow_glyph.set_glyph(icon, glyph_color, 0.95)
		chip.set_meta("flow_state", state_key)
	if _player_progress_label != null:
		var floor_xp := ProgressionRules.total_xp_for_level(GameState.player_level)
		var next_xp := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
		var into_xp := maxi(0, GameState.player_xp - floor_xp)
		var needed_xp := maxi(1, next_xp - floor_xp)
		_player_progress_label.text = "%d/%d XP" % [into_xp, needed_xp]
		if _player_xp_bar != null:
			_player_xp_bar.max_value = float(needed_xp)
			_player_xp_bar.value = float(clampi(into_xp, 0, needed_xp))
	_update_next_step_text(merc_locked, contract_locked, ready)


func _flow_state(tab_id: String, complete: bool) -> String:
	if _active_tab == tab_id:
		return "current"
	if complete:
		return "done"
	return "pending"


func _update_next_step_text(merc_locked: bool, contract_locked: bool, ready: bool) -> void:
	if _next_step == null:
		return
	var text_value := ""
	if GameState.roster.is_empty() and _active_tab in ["deploy", "contracts", "armory"]:
		text_value = "RECRUIT FIRST"
	elif _active_tab == "deploy":
		text_value = "LOCKED · CONTINUE" if merc_locked else "LOCK IN MERCENARY"
	elif _active_tab == "mercenaries":
		text_value = "INSPECT · CUSTOMIZE"
	elif _active_tab == "recruit":
		text_value = "ROSTER FULL" if GameState.roster.size() >= 3 else "PICK 1 OF 3"
	elif _active_tab == "contracts":
		if not merc_locked:
			text_value = "LOCK A MERC FIRST"
		elif _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
			text_value = "PICK A PIN"
		else:
			text_value = "LOCK CONTRACT"
	elif _active_tab == "armory":
		if not merc_locked:
			text_value = "LOCK MERC ON DEPLOY"
		elif not contract_locked:
			text_value = "LOCK CONTRACT"
		elif ready:
			text_value = "READY TO DEPLOY"
		else:
			text_value = "CHECK KIT"
	elif _active_tab == "multiplayer":
		text_value = "LAN CO-OP"
	_next_step.text = text_value


func _selected_merc() -> MercenaryData:
	if GameState.roster.is_empty():
		return null
	return GameState.get_active_merc()


func _is_merc_locked() -> bool:
	var merc := _selected_merc()
	return merc != null and _locked_merc_uuid != "" and _locked_merc_uuid == merc.merc_uuid


func _is_contract_locked() -> bool:
	if _locked_contract_id == "" or GameState.active_contract == null:
		return false
	return str(GameState.active_contract.id) == _locked_contract_id


func _is_deploy_ready() -> bool:
	return _is_merc_locked() and _is_contract_locked() and _selected_merc() != null


func _active_player_side() -> String:
	if GameState.active_contract != null and GameState.active_contract.player_side != "":
		return GameState.active_contract.player_side
	return ContentService.DEFAULT_PLAYER_SIDE


func _merc_preview_side(merc: MercenaryData) -> String:
	if GameState.active_contract != null and (_active_tab == "armory" or _is_contract_locked()):
		return _active_player_side()
	if merc != null:
		return IdentityRules.origin_side(str(merc.origin))
	return ContentService.DEFAULT_PLAYER_SIDE


func _role_chip_text(merc: MercenaryData) -> String:
	return _content.role_label_for_class(merc.class_type).to_upper()


func _mission_for_contract(contract: ContractData) -> Dictionary:
	var side := contract.player_side if contract != null else _active_player_side()
	return _content.get_mission_for_contract(contract.mission_id, contract.id, contract.era, side)


func _mission_objective_kinds(mission: Dictionary) -> Array[String]:
	var kinds: Array[String] = []
	var template: Array = mission.get("objective_template", [])
	for raw in template:
		kinds.append(str(raw))
	if kinds.is_empty():
		for fallback_kind in ["capture", "eliminate", "extract"]:
			kinds.append(str(fallback_kind))
	return kinds


func _mission_objectives(mission: Dictionary) -> Array[String]:
	var labels: Array[String] = []
	var kinds := _mission_objective_kinds(mission)
	for i in range(kinds.size()):
		match kinds[i]:
			"capture":
				labels.append("%d) Capture area" % (i + 1))
			"eliminate":
				labels.append("%d) Eliminate hostiles" % (i + 1))
			"extract":
				labels.append("%d) Extract" % (i + 1))
			_:
				labels.append("%d) %s" % [i + 1, kinds[i].capitalize()])
	return labels


func _objective_short(kind: String) -> String:
	match kind:
		"capture":
			return "CAPTURE"
		"eliminate":
			return "CLEAR"
		"extract":
			return "EXTRACT"
		_:
			return kind.to_upper()


func _objective_glyph(kind: String) -> String:
	match kind:
		"capture":
			return "flag"
		"eliminate":
			return "target"
		"extract":
			return "extract"
		_:
			return "target"


func _setting_for_contract(contract: ContractData, mission: Dictionary) -> String:
	var explicit := str(mission.get("setting", ""))
	if explicit != "":
		return explicit
	if contract.era == "cold_war":
		return "Cold War conflict zone"
	if contract.era == "modern":
		return "Modern conflict zone"
	if contract.era == "ww1":
		return "Somme/Ancre sector, September 1916"
	return "European theatre"


func _next_unlock_text(merc: MercenaryData) -> String:
	var unlocked := ProgressionRules.get_unlocked_specializations(merc.class_type, merc.level)
	var requirements := ProgressionRules.get_specialization_requirements(merc.class_type)
	var next_parts: Array[String] = []
	for spec_id in requirements.keys():
		var spec_key := str(spec_id)
		if unlocked.has(spec_key):
			continue
		var effect := ProgressionRules.get_specialization_effect(spec_key)
		next_parts.append("%s Lv %d" % [str(effect.get("name", spec_key)), int(requirements[spec_id])])
	if next_parts.is_empty():
		return "All unlocked"
	return ", ".join(next_parts)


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
	return "Specializations: %s  |  +%d%% mission XP" % [unlocked_text, bonus_percent]


func _equipped_names(merc: MercenaryData) -> String:
	if merc == null:
		return "(class default)"
	var names: Array[String] = []
	for item_id in merc.equipment:
		names.append(_content.get_weapon_name(str(item_id)))
	return ", ".join(names) if not names.is_empty() else "(class default)"


func _loadout_summary(merc: MercenaryData) -> String:
	if merc == null:
		return "NO OPERATIVE"
	var weapon := _content.get_weapon_for_class(merc.class_type, _active_player_side())
	var weapon_name := str(weapon.get("name", "Unknown"))
	var equipped := _equipped_names(merc)
	return "%s  ·  %s  ·  LV %d\nHP %d/%d  ·  %s  ·  KIT %d/%d: %s" % [
		merc.display_name(),
		_content.role_label_for_class(merc.class_type),
		merc.level,
		merc.health,
		merc.max_health,
		weapon_name,
		merc.equipment.size(),
		RosterRules.get_class_capacity(merc.class_type),
		equipped,
	]


func _class_glyph(class_type: String) -> String:
	match class_type:
		"vanguard":
			return "shield"
		"marksman":
			return "target"
		"support":
			return "medic"
		"specialist":
			return "gear"
		_:
			return "mercenaries"


func _rebuild_pips(box: HBoxContainer, filled: int, total: int, color: Color) -> void:
	if box == null:
		return
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for i in range(total):
		var dot := UITheme.make_status_dot(color if i < filled else Color(0.24, 0.26, 0.21, 1.0), 6.0)
		dot.name = "Pip_%d" % i
		box.add_child(dot)


# ---------------------------------------------------------------------------
# Deploy page
# ---------------------------------------------------------------------------

func _build_deploy_page(page: VBoxContainer) -> void:
	var outer := VBoxContainer.new()
	outer.name = "DeployLayout"
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 7)
	page.add_child(outer)

	var body := HBoxContainer.new()
	body.name = "DeployBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	outer.add_child(body)

	var center := UITheme.make_panel("hero", 7)
	center.name = "DeployPlatformPanel"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_stretch_ratio = 1.55
	body.add_child(center)
	var cv := VBoxContainer.new()
	cv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 4)
	center.add_child(cv)
	_deploy_bay = PlatformBay.new()
	_deploy_bay.name = "DeployActiveBay"
	_deploy_bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(_deploy_bay)

	_deploy_empty_panel = UITheme.make_panel("inset", 14)
	_deploy_empty_panel.name = "EmptyRosterPanel"
	_deploy_empty_panel.visible = false
	_deploy_empty_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(_deploy_empty_panel)
	var empty_col := VBoxContainer.new()
	empty_col.alignment = BoxContainer.ALIGNMENT_CENTER
	empty_col.add_theme_constant_override("separation", 8)
	_deploy_empty_panel.add_child(empty_col)
	var empty_glyph := UITheme.make_glyph("mercenaries", 72.0, UITheme.COLOR_BRASS_PALE, 0.65)
	empty_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	empty_col.add_child(empty_glyph)
	var empty_label := UITheme.make_label("NO OPERATIVE", UITheme.FONT_HEADING, UITheme.COLOR_GOLD, false)
	empty_label.name = "EmptyRosterLabel"
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_col.add_child(empty_label)
	var recruit_btn := UITheme.make_button("RECRUIT", "primary", Vector2(160.0, 38.0))
	recruit_btn.name = "DeployRecruitButton"
	recruit_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	recruit_btn.tooltip_text = "Open Recruit"
	recruit_btn.pressed.connect(_switch_tab.bind("recruit", true))
	empty_col.add_child(recruit_btn)

	var side := VBoxContainer.new()
	side.name = "DeploySideColumn"
	side.custom_minimum_size = Vector2(300.0, 0.0)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_stretch_ratio = 1.0
	side.add_theme_constant_override("separation", 7)
	body.add_child(side)

	var roster_panel := UITheme.make_panel("panel", 8)
	roster_panel.name = "DeployRosterPanel"
	side.add_child(roster_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	roster_panel.add_child(rv)
	var roster_head := HBoxContainer.new()
	roster_head.add_theme_constant_override("separation", 5)
	rv.add_child(roster_head)
	roster_head.add_child(UITheme.make_label("ROSTER", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	var roster_spacer := Control.new()
	roster_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_head.add_child(roster_spacer)
	_deploy_roster_pips = HBoxContainer.new()
	_deploy_roster_pips.name = "DeployRosterPips"
	_deploy_roster_pips.add_theme_constant_override("separation", 4)
	roster_head.add_child(_deploy_roster_pips)
	_deploy_rows_box = VBoxContainer.new()
	_deploy_rows_box.name = "DeployRosterList"
	_deploy_rows_box.add_theme_constant_override("separation", 4)
	rv.add_child(_deploy_rows_box)

	var squad_panel := UITheme.make_panel("panel", 8)
	squad_panel.name = "DeploySquadPanel"
	squad_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(squad_panel)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	squad_panel.add_child(sv)
	var squad_head := HBoxContainer.new()
	squad_head.add_theme_constant_override("separation", 5)
	sv.add_child(squad_head)
	squad_head.add_child(UITheme.make_label("SQUAD", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	var squad_spacer := Control.new()
	squad_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_head.add_child(squad_spacer)
	_deploy_squad_summary = UITheme.make_label("LAN OFFLINE", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_deploy_squad_summary.name = "DeploySquadSummary"
	squad_head.add_child(_deploy_squad_summary)
	var squad_grid := GridContainer.new()
	squad_grid.name = "DeploySquadGrid"
	squad_grid.columns = 2
	squad_grid.add_theme_constant_override("h_separation", 4)
	squad_grid.add_theme_constant_override("v_separation", 4)
	squad_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(squad_grid)
	_deploy_squad_bays.clear()
	for i in range(6):
		var bay := PlatformBay.new()
		bay.name = "DeploySquadBay_%d" % i
		bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bay.custom_minimum_size = Vector2(0.0, 58.0)
		bay.pressed.connect(_on_squad_bay_pressed.bind(i))
		squad_grid.add_child(bay)
		_deploy_squad_bays.append(bay)
	var multiplayer_btn := UITheme.make_button("HOST / JOIN", "secondary", Vector2(0.0, 30.0))
	multiplayer_btn.name = "DeployMultiplayerButton"
	multiplayer_btn.tooltip_text = "Open Multiplayer"
	multiplayer_btn.pressed.connect(_switch_tab.bind("multiplayer", true))
	UITheme.add_button_glyph(multiplayer_btn, "signal", UITheme.COLOR_BRASS_PALE, 14.0, 10.0)
	multiplayer_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	sv.add_child(multiplayer_btn)

	var action_row := HBoxContainer.new()
	action_row.name = "DeployActionRow"
	action_row.add_theme_constant_override("separation", 10)
	outer.add_child(action_row)
	_deploy_hint = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_deploy_hint.name = "DeployHint"
	_deploy_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action_row.add_child(_deploy_hint)
	_deploy_lock_btn = UITheme.make_button("LOCK IN MERCENARY", "primary", Vector2(218.0, 40.0))
	_deploy_lock_btn.name = "DeployLockButton"
	_deploy_lock_btn.tooltip_text = "Lock the selected mercenary and continue to Contracts"
	_deploy_lock_btn.pressed.connect(_on_lock_merc_pressed)
	UITheme.add_button_glyph(_deploy_lock_btn, "lock", UITheme.COLOR_GOLD_DARK, 15.0, 10.0)
	_deploy_lock_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	action_row.add_child(_deploy_lock_btn)


func _build_deploy_merc_row(merc: MercenaryData, index: int, selected: bool) -> Button:
	var accent := IdentityRules.class_accent(merc.class_type)
	var btn := Button.new()
	btn.name = "DeployMercRow_%d" % index
	btn.custom_minimum_size = Vector2(0.0, 36.0)
	btn.clip_contents = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.tooltip_text = merc.display_name()
	UITheme.style_card_button(btn, selected, accent)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 2)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var glyph := UITheme.make_glyph(_class_glyph(merc.class_type), 17.0, accent, 0.95)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var name_label := UITheme.make_label(merc.display_name(), 13, UITheme.COLOR_GOLD_BRIGHT if selected else UITheme.COLOR_TEXT, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_label)
	var level_label := UITheme.make_label("LV %d" % merc.level, UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	level_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(level_label)
	if merc.merc_uuid == GameState.selected_merc_uuid:
		var active_dot := UITheme.make_status_dot(UITheme.COLOR_SUCCESS, 7.0)
		active_dot.name = "CardActiveChip"
		active_dot.tooltip_text = "Active"
		row.add_child(active_dot)
	_ignore_mouse_children(btn)
	btn.pressed.connect(_on_deploy_row_pressed.bind(index))
	return btn


func _ignore_mouse_children(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse_children(child)


func _refresh_deploy() -> void:
	if _deploy_lock_btn == null:
		return
	if not GameState.roster.is_empty() and GameState.selected_merc_uuid == "":
		GameState.select_merc(GameState.roster[0].merc_uuid, false)
	for child in _deploy_rows_box.get_children():
		_deploy_rows_box.remove_child(child)
		child.queue_free()
	var active_merc := _selected_merc()
	for i in range(GameState.roster.size()):
		var merc := GameState.roster[i]
		var selected := active_merc != null and merc.merc_uuid == active_merc.merc_uuid
		_deploy_rows_box.add_child(_build_deploy_merc_row(merc, i, selected))
	_rebuild_pips(_deploy_roster_pips, GameState.roster.size(), 3, UITheme.COLOR_GOLD)
	_deploy_empty_panel.visible = active_merc == null
	_deploy_bay.visible = active_merc != null

	if active_merc != null:
		var locked := _is_merc_locked()
		_deploy_bay.configure(
			0,
			active_merc,
			"active",
			true,
			"LOCKED" if locked else "ACTIVE",
			UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_GOLD,
			"",
			"",
			"",
			"",
			320.0,
			false,
			false,
			"",
			"",
			_merc_preview_side(active_merc),
			false
		)
	else:
		_deploy_bay.configure(
			0,
			null,
			"unassigned",
			false,
			"",
			UITheme.COLOR_DANGER,
			"",
			"",
			"",
			"",
			320.0,
			false,
			false,
			"NO OPERATIVE",
			"",
			ContentService.DEFAULT_PLAYER_SIDE,
			false
		)

	_refresh_deploy_squad_bays()
	refresh_deploy_controls()


func _refresh_deploy_squad_bays() -> void:
	if _deploy_squad_bays.is_empty():
		return
	var list := SessionNet.get_player_list()
	var connected := not list.is_empty() or SessionNet.peer != null
	var my_id := 1
	if is_inside_tree() and SessionNet.peer != null and multiplayer != null:
		my_id = multiplayer.get_unique_id()
	var others: Array[Dictionary] = []
	if connected:
		for raw in list:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var peer_id := int(entry.get("peer_id", entry.get("id", -1)))
			if peer_id == my_id:
				continue
			others.append(entry)
	for i in range(_deploy_squad_bays.size()):
		var bay := _deploy_squad_bays[i]
		if i < others.size():
			var player: Dictionary = others[i]
			var is_host := int(player.get("peer_id", -1)) == 1
			var locked := bool(player.get("locked", false))
			var status_text := "HOST" if is_host else ("LOCKED" if locked else "WAIT")
			bay.configure(
				i,
				null,
				"remote",
				false,
				status_text,
				UITheme.COLOR_GOLD if is_host else (UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING),
				str(player.get("name", "Player")),
				"",
				"",
				"",
				0.0,
				true,
				false,
				"",
				""
			)
		else:
			bay.configure(
				i,
				null,
				"open",
				false,
				"",
				UITheme.COLOR_DIM,
				"OPEN",
				"",
				"",
				"",
				0.0,
				true,
				true,
				"OPEN",
				""
			)
		bay.set_page_active(_active_tab == "deploy")
	if connected:
		var count := list.size()
		_deploy_squad_summary.text = "%d / 7 LAN" % count
	else:
		_deploy_squad_summary.text = "LAN OFFLINE"


func refresh_deploy_controls() -> void:
	if _deploy_lock_btn == null:
		return
	var merc := _selected_merc()
	var locked := _is_merc_locked()
	if merc == null:
		_deploy_lock_btn.disabled = true
		_deploy_lock_btn.text = "LOCK IN MERCENARY"
		_deploy_lock_btn.tooltip_text = "Recruit a mercenary first"
		_deploy_hint.text = "RECRUIT FIRST"
	elif locked:
		_deploy_lock_btn.disabled = false
		_deploy_lock_btn.text = "CONTINUE TO CONTRACTS"
		_deploy_lock_btn.tooltip_text = "Continue to Contracts"
		_deploy_hint.text = "LOCKED · %s" % merc.display_name()
	else:
		_deploy_lock_btn.disabled = false
		_deploy_lock_btn.text = "LOCK IN MERCENARY"
		_deploy_lock_btn.tooltip_text = "Lock %s in" % merc.display_name()
		_deploy_hint.text = "LOCK IN TO CONTINUE"


func _merc_role_label(merc: MercenaryData) -> String:
	return _content.role_label_for_class(merc.class_type)


func _on_deploy_row_pressed(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	var uuid := GameState.roster[index].merc_uuid
	if uuid == GameState.selected_merc_uuid:
		return
	GameState.select_merc(uuid)
	if _locked_merc_uuid != uuid:
		_locked_merc_uuid = ""
		_locked_contract_id = ""
	_refresh_after_state_change()


func _on_squad_bay_pressed(_index: int) -> void:
	_switch_tab("multiplayer", true)


func _on_lock_merc_pressed() -> void:
	var merc := _selected_merc()
	if merc == null:
		_deploy_hint.text = "RECRUIT FIRST"
		return
	_locked_merc_uuid = merc.merc_uuid
	if _locked_contract_id != "":
		var contract_ok := _is_contract_locked()
		if not contract_ok:
			_locked_contract_id = ""
	_deploy_hint.text = "LOCKED"
	_switch_tab("contracts", true)


# ---------------------------------------------------------------------------
# Mercenaries page
# ---------------------------------------------------------------------------

func _build_mercenaries_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "MercenariesBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	page.add_child(body)

	var left := UITheme.make_panel("hero", 7)
	left.name = "MercLineupPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	lv.add_child(head)
	head.add_child(UITheme.make_label("ROSTER", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var depth_note := UITheme.make_label("EARLY BUILD · LOOK PRESETS", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
	depth_note.name = "MercDepthNote"
	head.add_child(depth_note)
	var bay_row := HBoxContainer.new()
	bay_row.name = "MercBayRow"
	bay_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bay_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bay_row.add_theme_constant_override("separation", 7)
	lv.add_child(bay_row)
	_merc_bays.clear()
	for i in range(3):
		var bay := PlatformBay.new()
		bay.name = "MercBay_%d" % i
		bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bay.pressed.connect(_on_merc_bay_pressed.bind(i))
		bay_row.add_child(bay)
		_merc_bays.append(bay)

	var right := UITheme.make_panel("panel", 10)
	right.name = "MercDetailPanel"
	right.custom_minimum_size = Vector2(365.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	right.add_child(rv)
	_merc_detail_name = UITheme.make_label("NO OPERATIVE", 18, UITheme.COLOR_GOLD_BRIGHT, false)
	_merc_detail_name.name = "MercDetailName"
	_merc_detail_name.clip_text = true
	_merc_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rv.add_child(_merc_detail_name)
	_merc_chips_box = HBoxContainer.new()
	_merc_chips_box.name = "MercDetailChips"
	_merc_chips_box.add_theme_constant_override("separation", 4)
	rv.add_child(_merc_chips_box)
	_merc_stat_box = VBoxContainer.new()
	_merc_stat_box.name = "MercStatBox"
	_merc_stat_box.add_theme_constant_override("separation", 2)
	rv.add_child(_merc_stat_box)
	_merc_detail_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_merc_detail_label.name = "MercDetailLabel"
	_merc_detail_label.add_theme_constant_override("line_spacing", 2)
	rv.add_child(_merc_detail_label)
	var divider := UITheme.make_divider(UITheme.COLOR_BORDER_SOFT, 1)
	rv.add_child(divider)
	_merc_appearance = _build_appearance_controls(rv, "Merc", _on_merc_customize)
	_merc_custom_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, false)
	_merc_custom_feedback.name = "MercCustomizeFeedback"
	_merc_custom_feedback.custom_minimum_size = Vector2(0.0, 12.0)
	rv.add_child(_merc_custom_feedback)
	var spacer2 := Control.new()
	spacer2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer2)
	_merc_active_btn = UITheme.make_button("MAKE ACTIVE", "primary", Vector2(0.0, 38.0))
	_merc_active_btn.name = "MakeActiveButton"
	_merc_active_btn.tooltip_text = "Set active operative"
	_merc_active_btn.pressed.connect(_on_make_active_pressed)
	UITheme.add_button_glyph(_merc_active_btn, "check", UITheme.COLOR_GOLD_DARK, 15.0, 10.0)
	_merc_active_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	rv.add_child(_merc_active_btn)


func _inspected_merc() -> MercenaryData:
	if GameState.roster.is_empty():
		return null
	for merc in GameState.roster:
		if merc.merc_uuid == _inspect_merc_uuid:
			return merc
	_inspect_merc_uuid = _selected_merc().merc_uuid if _selected_merc() != null else GameState.roster[0].merc_uuid
	for merc in GameState.roster:
		if merc.merc_uuid == _inspect_merc_uuid:
			return merc
	return GameState.roster[0]


func _refresh_mercenaries() -> void:
	if _merc_bays.is_empty():
		return
	var inspected := _inspected_merc()
	for i in range(3):
		var bay := _merc_bays[i]
		if i < GameState.roster.size():
			var merc := GameState.roster[i]
			var is_selected := inspected != null and merc.merc_uuid == inspected.merc_uuid
			var is_active := merc.merc_uuid == GameState.selected_merc_uuid
			bay.configure(
				i,
				merc,
				"roster",
				is_selected,
				"ACTIVE" if is_active else "ROSTER",
				UITheme.COLOR_SUCCESS if is_active else UITheme.COLOR_BRASS_PALE,
				"",
				"",
				"",
				"",
				270.0,
				false,
				false,
				"",
				"",
				_merc_preview_side(merc),
				false
			)
		else:
			bay.configure(
				i,
				null,
				"open",
				false,
				"",
				UITheme.COLOR_DIM,
				"",
				"",
				"",
				"",
				270.0,
				false,
				true,
				"OPEN SLOT",
				""
			)
		bay.set_page_active(_active_tab == "mercenaries")
	_refresh_merc_detail(inspected)


func _refresh_merc_detail(merc: MercenaryData) -> void:
	for child in _merc_chips_box.get_children():
		_merc_chips_box.remove_child(child)
		child.queue_free()
	if _merc_stat_box != null:
		for child in _merc_stat_box.get_children():
			_merc_stat_box.remove_child(child)
			child.queue_free()
	if merc == null:
		_merc_detail_name.text = "NO OPERATIVE"
		_merc_detail_label.text = "Recruit to open a roster bay"
		_merc_detail_label.tooltip_text = ""
		_merc_active_btn.disabled = true
		_merc_active_btn.text = "NO OPERATIVE"
		_sync_appearance_controls(_merc_appearance, "Merc", _on_merc_customize, null)
		return
	_merc_detail_name.text = merc.display_name()
	_merc_detail_name.tooltip_text = merc.background
	var accent := IdentityRules.class_accent(merc.class_type)
	var class_chip := UITheme.make_chip(_role_chip_text(merc), accent)
	class_chip.name = "MercChipClass"
	_merc_chips_box.add_child(class_chip)
	var rarity_chip := UITheme.make_chip(merc.rarity.to_upper(), UITheme.rarity_color(merc.rarity))
	rarity_chip.name = "MercChipRarity"
	_merc_chips_box.add_child(rarity_chip)
	var level_chip := UITheme.make_chip("LV %d" % merc.level, UITheme.COLOR_GOLD)
	level_chip.name = "MercChipLevel"
	_merc_chips_box.add_child(level_chip)
	var state_color := UITheme.COLOR_SUCCESS
	if merc.state == "dead":
		state_color = UITheme.COLOR_DANGER
	elif merc.state == "extracted":
		state_color = UITheme.COLOR_WARNING
	var state_chip := UITheme.make_chip(merc.state.to_upper(), state_color)
	state_chip.name = "MercChipState"
	_merc_chips_box.add_child(state_chip)

	var xp_floor := ProgressionRules.total_xp_for_level(merc.level)
	var xp_next := ProgressionRules.total_xp_for_level(merc.level + 1)
	var needed := maxi(1, xp_next - xp_floor)
	var into := maxi(0, merc.xp - xp_floor)
	if _merc_stat_box != null:
		var xp_row := UITheme.make_meter_row("XP", "%d/%d" % [into, needed], float(into) / float(needed), UITheme.COLOR_GOLD, 34.0)
		xp_row.name = "MercXpMeter"
		_merc_stat_box.add_child(xp_row)
		var hp_row := UITheme.make_meter_row("HP", "%d/%d" % [merc.health, merc.max_health], float(merc.health) / float(maxi(1, merc.max_health)), UITheme.COLOR_SUCCESS, 34.0)
		hp_row.name = "MercHpMeter"
		_merc_stat_box.add_child(hp_row)

	var weapon_name := str(_content.get_weapon_for_class(merc.class_type, _merc_preview_side(merc)).get("name", "Class weapon"))
	var unlocked := ProgressionRules.get_unlocked_specializations(merc.class_type, merc.level)
	var spec_names: Array[String] = []
	for spec_id in unlocked:
		var effect := ProgressionRules.get_specialization_effect(spec_id)
		spec_names.append(str(effect.get("name", spec_id)))
	var spec_text := ", ".join(spec_names) if not spec_names.is_empty() else "NONE"
	var spec_bonus := ProgressionRules.specialization_xp_bonus_percent(merc.class_type, merc.level)
	var equipped := _equipped_names(merc)
	_merc_detail_label.text = "ORIGIN  %s · %s\nLOOK  %s\nWEAPON  %s · KIT %d/%d · %s\nSPECS  %s (+%d%%)\nPERMADEATH · NO REGEN" % [
		IdentityRules.origin_label(merc.origin),
		IdentityRules.origin_era_label(merc.origin_era),
		IdentityRules.appearance_summary(merc),
		weapon_name,
		merc.equipment.size(),
		RosterRules.get_class_capacity(merc.class_type),
		equipped,
		spec_text,
		spec_bonus,
	]
	_merc_detail_label.tooltip_text = "%s\nNEXT  %s" % [merc.background, _next_unlock_text(merc)]
	_sync_appearance_controls(_merc_appearance, "Merc", _on_merc_customize, merc)
	var is_active := merc.merc_uuid == GameState.selected_merc_uuid
	if is_active:
		_merc_active_btn.text = "ACTIVE OPERATIVE"
		_merc_active_btn.disabled = true
		_merc_active_btn.tooltip_text = "Already active"
	else:
		_merc_active_btn.text = "MAKE ACTIVE"
		_merc_active_btn.disabled = false
		_merc_active_btn.tooltip_text = "Set active operative"


func _on_merc_bay_pressed(index: int) -> void:
	if index >= GameState.roster.size():
		_switch_tab("recruit", true)
		return
	_inspect_merc_uuid = GameState.roster[index].merc_uuid
	if _merc_custom_feedback != null:
		_merc_custom_feedback.text = ""
	_refresh_after_state_change()


func _on_make_active_pressed() -> void:
	var merc := _inspected_merc()
	if merc == null:
		return
	if merc.merc_uuid == GameState.selected_merc_uuid:
		return
	GameState.select_merc(merc.merc_uuid)
	_locked_merc_uuid = ""
	_locked_contract_id = ""
	if _merc_custom_feedback != null:
		_merc_custom_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
		_merc_custom_feedback.text = "ACTIVE · %s" % merc.display_name()
	_refresh_after_state_change()


func _on_merc_customize(field: String, value: String) -> void:
	var merc := _inspected_merc()
	if merc == null:
		return
	if GameState.customize_merc_appearance(merc.merc_uuid, field, value):
		_merc_custom_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
		_merc_custom_feedback.text = "SAVED"
	else:
		_merc_custom_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_merc_custom_feedback.text = "FAILED"
	_refresh_mercenaries()


# ---------------------------------------------------------------------------
# Recruit page
# ---------------------------------------------------------------------------

func _build_recruit_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "RecruitBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	page.add_child(body)

	var left := UITheme.make_panel("hero", 7)
	left.name = "RecruitCandidatesPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	lv.add_child(head)
	head.add_child(UITheme.make_label("CANDIDATES", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_recruit_note = UITheme.make_label("ROSTER 0/3", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_recruit_note.name = "RecruitRosterNote"
	head.add_child(_recruit_note)
	var bay_row := HBoxContainer.new()
	bay_row.name = "RecruitBayRow"
	bay_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bay_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bay_row.add_theme_constant_override("separation", 7)
	lv.add_child(bay_row)
	_recruit_bays.clear()
	for i in range(3):
		var bay := PlatformBay.new()
		bay.name = "RecruitBay_%d" % i
		bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bay.pressed.connect(_on_recruit_bay_pressed.bind(i))
		bay_row.add_child(bay)
		_recruit_bays.append(bay)

	var right := UITheme.make_panel("panel", 10)
	right.name = "RecruitDetailPanel"
	right.custom_minimum_size = Vector2(350.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	right.add_child(rv)
	_recruit_detail_name = UITheme.make_label("NO CANDIDATE", 18, UITheme.COLOR_GOLD_BRIGHT, false)
	_recruit_detail_name.name = "RecruitDetailName"
	_recruit_detail_name.clip_text = true
	_recruit_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rv.add_child(_recruit_detail_name)
	_recruit_chips_box = HBoxContainer.new()
	_recruit_chips_box.name = "RecruitDetailChips"
	_recruit_chips_box.add_theme_constant_override("separation", 4)
	rv.add_child(_recruit_chips_box)
	_recruit_stats_box = VBoxContainer.new()
	_recruit_stats_box.name = "RecruitStatsBox"
	_recruit_stats_box.add_theme_constant_override("separation", 2)
	rv.add_child(_recruit_stats_box)
	_recruit_detail_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_recruit_detail_label.name = "RecruitDetailLabel"
	_recruit_detail_label.add_theme_constant_override("line_spacing", 2)
	rv.add_child(_recruit_detail_label)
	_recruit_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, false)
	_recruit_feedback.name = "RecruitFeedback"
	_recruit_feedback.custom_minimum_size = Vector2(0.0, 12.0)
	rv.add_child(_recruit_feedback)
	var spacer2 := Control.new()
	spacer2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer2)
	_recruit_refresh_btn = UITheme.make_button("REFRESH", "secondary", Vector2(0.0, 34.0))
	_recruit_refresh_btn.name = "RefreshRecruitsButton"
	_recruit_refresh_btn.tooltip_text = "Roll three fresh recruits"
	_recruit_refresh_btn.pressed.connect(_on_refresh_recruits_pressed)
	rv.add_child(_recruit_refresh_btn)
	_recruit_sign_btn = UITheme.make_button("SIGN RECRUIT", "primary", Vector2(0.0, 40.0))
	_recruit_sign_btn.name = "SignRecruitButton"
	_recruit_sign_btn.tooltip_text = "Sign the selected candidate"
	_recruit_sign_btn.pressed.connect(_on_sign_recruit_pressed)
	rv.add_child(_recruit_sign_btn)


func _refresh_recruit() -> void:
	if _recruit_sign_btn == null:
		return
	if GameState.recruit_candidates.size() < GameState.RECRUIT_CANDIDATE_COUNT:
		GameState.ensure_recruit_candidates()
	var candidates := GameState.recruit_candidates
	_selected_recruit_index = clampi(_selected_recruit_index, 0, maxi(0, candidates.size() - 1))
	for i in range(3):
		var bay := _recruit_bays[i]
		if i < candidates.size():
			var cand := candidates[i]
			var selected := i == _selected_recruit_index
			bay.configure(
				i,
				cand,
				"candidate",
				selected,
				"",
				UITheme.COLOR_GOLD if selected else UITheme.COLOR_BRASS_PALE,
				"",
				"",
				"",
				"",
				260.0,
				false,
				false,
				"",
				"",
				IdentityRules.origin_side(str(cand.origin)),
				false
			)
		else:
			bay.configure(
				i,
				null,
				"open",
				false,
				"",
				UITheme.COLOR_DIM,
				"",
				"",
				"",
				"",
				260.0,
				false,
				true,
				"NO CANDIDATE",
				""
			)
		bay.set_page_active(_active_tab == "recruit")
	for child in _recruit_chips_box.get_children():
		_recruit_chips_box.remove_child(child)
		child.queue_free()
	for child in _recruit_stats_box.get_children():
		_recruit_stats_box.remove_child(child)
		child.queue_free()
	var roster_count := GameState.roster.size()
	if roster_count >= 3:
		_recruit_note.text = "ROSTER FULL · 3/3"
		UITheme.set_label_color(_recruit_note, UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	else:
		_recruit_note.text = "ROSTER %d/3" % roster_count
		UITheme.set_label_color(_recruit_note, UITheme.accessibility_text_color(UITheme.COLOR_MUTED))
	var selected_cand: MercenaryData = null
	if _selected_recruit_index >= 0 and _selected_recruit_index < candidates.size():
		selected_cand = candidates[_selected_recruit_index]
	if selected_cand == null:
		_recruit_detail_name.text = "NO CANDIDATE"
		_recruit_detail_label.text = ""
		_recruit_sign_btn.disabled = true
		_recruit_sign_btn.text = "SIGN RECRUIT"
		_recruit_sign_btn.tooltip_text = "Refresh first"
		return
	_recruit_detail_name.text = selected_cand.display_name()
	_recruit_detail_name.tooltip_text = selected_cand.background
	var accent := IdentityRules.class_accent(selected_cand.class_type)
	var class_chip := UITheme.make_chip(_role_chip_text(selected_cand), accent)
	class_chip.name = "RecruitChipClass"
	_recruit_chips_box.add_child(class_chip)
	var rarity_chip := UITheme.make_chip(selected_cand.rarity.to_upper(), UITheme.rarity_color(selected_cand.rarity))
	rarity_chip.name = "RecruitChipRarity"
	_recruit_chips_box.add_child(rarity_chip)
	var era_chip := UITheme.make_chip(IdentityRules.origin_era_label(selected_cand.origin_era).to_upper(), UITheme.COLOR_BRASS_PALE)
	era_chip.name = "RecruitChipEra"
	_recruit_chips_box.add_child(era_chip)
	var weapon := _content.get_weapon_for_class(selected_cand.class_type, IdentityRules.origin_side(str(selected_cand.origin)))
	var weapon_name := str(weapon.get("name", "Class weapon"))
	var weapon_id := str(weapon.get("id", ""))
	var damage_min := str(weapon.get("damage_min", "?"))
	var damage_max := str(weapon.get("damage_max", "?"))
	var stat_values := {
		"DMG": "%s-%s" % [damage_min, damage_max],
		"RNG": str(weapon.get("range", "?")),
		"ROF": "%ss" % str(weapon.get("fire_rate", "?")),
		"MAG": str(weapon.get("magazine_size", "?")),
	}
	for row_def in WEAPON_STAT_ROWS:
		var stat_key := str(row_def[0])
		var raw_value := float(weapon.get(str(row_def[1]), 0.0))
		var reference := float(row_def[2])
		var ratio := 0.0
		if stat_key == "ROF":
			ratio = clampf(reference / maxf(raw_value, 0.05), 0.0, 1.0)
		else:
			ratio = clampf(raw_value / maxf(reference, 0.01), 0.0, 1.0)
		var stat_row := UITheme.make_meter_row(stat_key, str(stat_values.get(stat_key, "?")), ratio, accent, 38.0)
		stat_row.name = "RecruitStat_%s" % stat_key
		_recruit_stats_box.add_child(stat_row)
	_recruit_detail_label.text = "ROLE  %s\nWEAPON  %s (%s)\nORIGIN  %s · %s\nLOOK  %s\nSIGNING FEE  NONE" % [
		_content.role_label_for_class(selected_cand.class_type),
		weapon_name,
		weapon_id,
		IdentityRules.origin_label(selected_cand.origin),
		IdentityRules.origin_era_label(selected_cand.origin_era),
		IdentityRules.appearance_summary(selected_cand),
	]
	_recruit_detail_label.tooltip_text = selected_cand.background
	if roster_count >= 3:
		_recruit_sign_btn.disabled = true
		_recruit_sign_btn.text = "ROSTER FULL · 3/3"
		_recruit_sign_btn.tooltip_text = "Roster full"
	else:
		_recruit_sign_btn.disabled = false
		_recruit_sign_btn.text = "SIGN RECRUIT"
		_recruit_sign_btn.tooltip_text = "Sign %s" % selected_cand.display_name()


func _set_recruit_feedback(text_value: String, color: Color) -> void:
	if _recruit_feedback == null:
		return
	_recruit_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(color))
	_recruit_feedback.text = text_value


func _on_recruit_bay_pressed(index: int) -> void:
	if index < 0 or index >= GameState.recruit_candidates.size():
		return
	if _selected_recruit_index == index:
		return
	_selected_recruit_index = index
	_set_recruit_feedback("", UITheme.COLOR_SUCCESS)
	_refresh_after_state_change()


func _on_refresh_recruits_pressed() -> void:
	GameState.refresh_recruit_candidates()
	_selected_recruit_index = 0
	_set_recruit_feedback("REFRESHED", UITheme.COLOR_SUCCESS)
	_refresh_after_state_change()


func _on_sign_recruit_pressed() -> void:
	if GameState.roster.size() >= 3:
		_set_recruit_feedback("ROSTER FULL", UITheme.COLOR_WARNING)
		_refresh_recruit()
		return
	var signed := GameState.recruit_candidate(_selected_recruit_index)
	if signed == null:
		_set_recruit_feedback("UNAVAILABLE", UITheme.COLOR_WARNING)
		_refresh_recruit()
		return
	_locked_merc_uuid = ""
	_locked_contract_id = ""
	if GameState.recruit_candidates.size() < GameState.RECRUIT_CANDIDATE_COUNT:
		GameState.ensure_recruit_candidates()
	_selected_recruit_index = 0
	_set_recruit_feedback("SIGNED · %s" % signed.display_name(), UITheme.COLOR_SUCCESS)
	_refresh_after_state_change()


# ---------------------------------------------------------------------------
# Contracts page
# ---------------------------------------------------------------------------

func _build_contracts_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "ContractsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	page.add_child(body)

	var left := VBoxContainer.new()
	left.name = "ContractsMapColumn"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	left.add_theme_constant_override("separation", 5)
	body.add_child(left)
	var map_panel := UITheme.make_panel("hero", 7)
	map_panel.name = "ContractsMapPanel"
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(map_panel)
	var mv := VBoxContainer.new()
	mv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_theme_constant_override("separation", 4)
	map_panel.add_child(mv)
	var map_head := HBoxContainer.new()
	map_head.add_theme_constant_override("separation", 5)
	mv.add_child(map_head)
	var map_glyph := UITheme.make_glyph("map", 15.0, UITheme.COLOR_BRASS_PALE, 0.85)
	map_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	map_head.add_child(map_glyph)
	map_head.add_child(UITheme.make_label("%s · %s" % [StrategicMapRules.region_label(), StrategicMapRules.historical_date()], UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	var map_spacer := Control.new()
	map_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_head.add_child(map_spacer)
	_contracts_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_contracts_status.name = "ContractStatus"
	map_head.add_child(_contracts_status)
	_contract_map = TacticalMap.new()
	_contract_map.name = "TacticalMap"
	_contract_map.custom_minimum_size = Vector2(0.0, 330.0)
	_contract_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_contract_map.pin_hovered.connect(_on_map_pin_hovered)
	_contract_map.pin_selected.connect(_on_map_pin_selected)
	mv.add_child(_contract_map)
	var legend := HBoxContainer.new()
	legend.name = "MapLegend"
	legend.add_theme_constant_override("separation", 5)
	mv.add_child(legend)
	legend.add_child(UITheme.make_status_dot(ContractRules.side_color_for("british_commonwealth"), 6.0))
	legend.add_child(UITheme.make_label("BRITISH", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false))
	var legend_gap := Control.new()
	legend_gap.custom_minimum_size = Vector2(4.0, 0.0)
	legend.add_child(legend_gap)
	legend.add_child(UITheme.make_status_dot(ContractRules.side_color_for("german_empire"), 6.0))
	legend.add_child(UITheme.make_label("GERMAN", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false))
	legend_gap = Control.new()
	legend_gap.custom_minimum_size = Vector2(4.0, 0.0)
	legend.add_child(legend_gap)
	legend.add_child(UITheme.make_status_dot(UITheme.COLOR_DIM, 5.0))
	legend.add_child(UITheme.make_label("SECTOR", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false))
	_contract_cards_box = HBoxContainer.new()
	_contract_cards_box.name = "ContractCards"
	_contract_cards_box.add_theme_constant_override("separation", 5)
	_contract_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_contract_cards_box)

	var right := UITheme.make_panel("hero", 10)
	right.name = "ContractBriefPanel"
	right.custom_minimum_size = Vector2(352.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	_contract_detail_panel = right
	_contract_detail_title = UITheme.make_label("NO CONTRACT", 18, UITheme.COLOR_GOLD_BRIGHT, true)
	_contract_detail_title.name = "ContractDetailTitle"
	rv.add_child(_contract_detail_title)
	_contract_detail_meta = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_contract_detail_meta.name = "ContractDetailMeta"
	rv.add_child(_contract_detail_meta)
	_contract_placeholder = VBoxContainer.new()
	_contract_placeholder.name = "ContractPlaceholder"
	_contract_placeholder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_contract_placeholder.alignment = BoxContainer.ALIGNMENT_CENTER
	_contract_placeholder.add_theme_constant_override("separation", 6)
	rv.add_child(_contract_placeholder)
	_contract_placeholder_glyph = UITheme.make_glyph("pin", 62.0, UITheme.COLOR_BRASS_PALE, 0.6)
	_contract_placeholder_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_contract_placeholder.add_child(_contract_placeholder_glyph)
	_contract_placeholder_label = UITheme.make_label("SELECT A PIN", UITheme.FONT_SMALL, UITheme.COLOR_BRASS_PALE, false)
	_contract_placeholder_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_contract_placeholder.add_child(_contract_placeholder_label)
	_contract_detail_content = VBoxContainer.new()
	_contract_detail_content.name = "ContractDetailContent"
	_contract_detail_content.add_theme_constant_override("separation", 5)
	rv.add_child(_contract_detail_content)
	_contract_meta_row = HBoxContainer.new()
	_contract_meta_row.name = "ContractMetaRow"
	_contract_meta_row.add_theme_constant_override("separation", 4)
	_contract_detail_content.add_child(_contract_meta_row)
	_contract_risk_chip = UITheme.make_chip("???", UITheme.COLOR_WARNING)
	_contract_risk_chip.name = "ContractRiskChip"
	_contract_meta_row.add_child(_contract_risk_chip)
	_contract_reward_chip = UITheme.make_chip("x?", UITheme.COLOR_GOLD)
	_contract_reward_chip.name = "ContractRewardChip"
	_contract_meta_row.add_child(_contract_reward_chip)
	_contract_side_chip = UITheme.make_chip("BRITISH", ContractRules.side_color_for("british_commonwealth"))
	_contract_side_chip.name = "ContractSideChip"
	_contract_meta_row.add_child(_contract_side_chip)
	_contract_era_chip = UITheme.make_chip("WW1", UITheme.COLOR_MUTED)
	_contract_era_chip.name = "ContractEraChip"
	_contract_meta_row.add_child(_contract_era_chip)
	_contract_objectives_box = HBoxContainer.new()
	_contract_objectives_box.name = "ContractObjectives"
	_contract_objectives_box.add_theme_constant_override("separation", 4)
	_contract_detail_content.add_child(_contract_objectives_box)
	_contract_enemy_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_contract_enemy_label.name = "ContractEnemyLabel"
	_contract_detail_content.add_child(_contract_enemy_label)
	_contract_merc_row = HBoxContainer.new()
	_contract_merc_row.name = "ContractMercRow"
	_contract_merc_row.add_theme_constant_override("separation", 5)
	_contract_detail_content.add_child(_contract_merc_row)
	_contract_merc_glyph = UITheme.make_glyph("mercenaries", 16.0, UITheme.COLOR_BRASS_PALE, 0.85)
	_contract_merc_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_contract_merc_row.add_child(_contract_merc_glyph)
	_contract_merc_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, true)
	_contract_merc_label.name = "ContractMercLabel"
	_contract_merc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_merc_row.add_child(_contract_merc_label)
	var seal_wrap := CenterContainer.new()
	seal_wrap.name = "ContractSeal"
	seal_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seal_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	seal_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_contract_detail_content.add_child(seal_wrap)
	var seal_emblem := UITheme.make_emblem(104.0, UITheme.COLOR_BRASS_PALE, 0.20)
	seal_emblem.name = "ContractSealEmblem"
	seal_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal_wrap.add_child(seal_emblem)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)
	_contract_lock_hint = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false)
	_contract_lock_hint.name = "ContractLockHint"
	rv.add_child(_contract_lock_hint)
	_refresh_contracts_btn = UITheme.make_button("REFRESH OFFERS", "secondary", Vector2(0.0, 32.0))
	_refresh_contracts_btn.name = "RefreshContractsButton"
	_refresh_contracts_btn.tooltip_text = "Roll fresh contracts"
	_refresh_contracts_btn.pressed.connect(_on_refresh_contracts_pressed)
	rv.add_child(_refresh_contracts_btn)
	_contract_lock_btn = UITheme.make_button("LOCK IN CONTRACT", "primary", Vector2(0.0, 40.0))
	_contract_lock_btn.name = "ContractLockButton"
	_contract_lock_btn.tooltip_text = "Lock contract and continue to Armory"
	_contract_lock_btn.pressed.connect(_on_lock_contract_pressed)
	UITheme.add_button_glyph(_contract_lock_btn, "lock", UITheme.COLOR_GOLD_DARK, 15.0, 10.0)
	_contract_lock_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	rv.add_child(_contract_lock_btn)
	_roll_contracts()


func _refresh_contracts_page() -> void:
	if _contracts.is_empty():
		_roll_contracts()
	else:
		_rebuild_contract_cards()
		_update_contract_map()
		_update_contract_detail()
		_update_contract_controls()


func _roll_contracts() -> void:
	_contracts = GameState.new_contracts()
	_selected_contract_index = -1
	_locked_contract_id = ""
	if not _contracts.is_empty():
		_selected_contract_index = 0
		_contracts[0].reveal()
		GameState.active_contract = _contracts[0]
	_rebuild_contract_cards()
	_update_contract_map()
	_update_contract_detail()
	_update_contract_controls()


func _select_contract(index: int) -> void:
	if index < 0 or index >= _contracts.size():
		return
	_selected_contract_index = index
	_contracts[index].reveal()
	GameState.active_contract = _contracts[index]
	_rebuild_contract_cards()
	_update_contract_map()
	_update_contract_detail()
	_update_contract_controls()
	if _active_tab == "contracts":
		_refresh_chrome()


func _mission_id_for_contract(contract: ContractData, index: int) -> String:
	if contract.mission_id != "":
		return contract.mission_id
	var mission := _mission_for_contract(contract)
	var resolved := str(mission.get("id", ""))
	if resolved == "":
		resolved = "fallback_%d" % index
	return resolved


func _rebuild_contract_cards() -> void:
	if _contract_cards_box == null:
		return
	for child in _contract_cards_box.get_children():
		_contract_cards_box.remove_child(child)
		child.queue_free()
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var mission := _mission_for_contract(c)
		var btn := Button.new()
		btn.name = "ContractCard_%d" % i
		btn.custom_minimum_size = Vector2(0.0, 36.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_contents = true
		btn.focus_mode = Control.FOCUS_ALL
		btn.tooltip_text = "%s · %s" % [str(mission.get("name", "Contract")), ContractRules.side_label(c)]
		btn.text = "%02d %s\n%s · %s" % [
			i + 1,
			ContractRules.side_short_label(c),
			ContractRules.risk_label(c),
			ContractRules.reward_label(c),
		]
		var accent := UITheme.COLOR_DANGER if (not c.difficulty_hidden and c.is_hard) else UITheme.COLOR_GOLD
		var locked_here := _locked_contract_id != "" and _locked_contract_id == c.id
		if locked_here:
			accent = UITheme.COLOR_SUCCESS
			btn.tooltip_text = "%s · LOCKED" % str(mission.get("name", "Contract"))
		UITheme.style_card_button(btn, i == _selected_contract_index, accent)
		btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
		btn.set_meta("locked", locked_here)
		var idx := i
		btn.pressed.connect(func() -> void: _select_contract(idx))
		_contract_cards_box.add_child(btn)


func _update_contract_map() -> void:
	if _contract_map == null:
		return
	var active_pins: Array[Dictionary] = []
	var offered_mission_ids: Array[String] = []
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var mission := _mission_for_contract(c)
		var mission_id := _mission_id_for_contract(c, i)
		var pin := StrategicMapRules.pin_for_mission(mission_id, mission, c.player_side)
		pin["contract_index"] = i
		pin["mission_id"] = mission_id
		pin["selected"] = i == _selected_contract_index
		active_pins.append(pin)
		offered_mission_ids.append(mission_id)
	var inactive_pins: Array[Dictionary] = []
	var all_missions := _content.load_missions()
	for landmark in StrategicMapRules.landmark_entries(all_missions):
		var lid := str(landmark.get("id", ""))
		if not offered_mission_ids.has(lid):
			inactive_pins.append(landmark)
	_contract_map.set_pins(active_pins, inactive_pins)


func _update_contract_detail() -> void:
	if _contracts_status == null:
		return
	if _contracts.is_empty():
		_contracts_status.text = "NO OFFERS"
	else:
		_contracts_status.text = "%d OFFERS" % _contracts.size()
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_contract_detail_title.text = "NO CONTRACT"
		_contract_detail_meta.text = ""
		_contract_placeholder.visible = true
		_contract_detail_content.visible = false
		_contract_placeholder_glyph.set_glyph("contracts", UITheme.COLOR_BRASS_PALE, 0.65)
		_contract_placeholder_label.text = "SELECT A PIN"
		UITheme.restyle_panel(_contract_detail_panel, "hero", 10)
		return
	var c := _contracts[_selected_contract_index]
	var mission := _mission_for_contract(c)
	var mission_id := _mission_id_for_contract(c, _selected_contract_index)
	var pin := StrategicMapRules.pin_for_mission(mission_id, mission, c.player_side)
	var place := str(pin.get("label", str(mission.get("name", "Mission"))))
	var landmark := str(pin.get("landmark", ""))
	if landmark != "":
		place = "%s · %s" % [place, landmark]
	var date_text := StrategicMapRules.historical_date()
	var weather_text := StrategicMapRules.weather_label(str(mission.get("weather", "")))
	var time_text := StrategicMapRules.time_label(str(mission.get("time_of_day", "")))
	_contract_detail_title.text = str(mission.get("name", "Mission"))
	_contract_detail_title.tooltip_text = _setting_for_contract(c, mission)
	_contract_detail_meta.text = "%s\n%s · %s · %s" % [place, date_text, weather_text, time_text]
	_contract_placeholder.visible = false
	_contract_detail_content.visible = true
	UITheme.set_chip_text(_contract_risk_chip, ContractRules.risk_label(c))
	UITheme.restyle_chip(_contract_risk_chip, UITheme.COLOR_DANGER if (not c.difficulty_hidden and c.is_hard) else (UITheme.COLOR_WARNING if c.difficulty_hidden else UITheme.COLOR_GOLD))
	UITheme.set_chip_text(_contract_reward_chip, ContractRules.reward_label(c))
	UITheme.restyle_chip(_contract_reward_chip, UITheme.COLOR_GOLD)
	UITheme.set_chip_text(_contract_side_chip, ContractRules.side_short_label(c))
	UITheme.restyle_chip(_contract_side_chip, ContractRules.side_color_for_contract(c))
	UITheme.set_chip_text(_contract_era_chip, c.era.to_upper())
	UITheme.restyle_chip(_contract_era_chip, UITheme.COLOR_MUTED)
	_rebuild_contract_objectives(_mission_objective_kinds(mission))
	var enemy_summary := _content.describe_enemy_composition(mission.get("enemy_ids", []))
	if enemy_summary == "":
		enemy_summary = "Unknown"
	_contract_enemy_label.text = "ENEMY  %s" % enemy_summary
	var merc := _selected_merc()
	if merc == null:
		_contract_merc_glyph.set_glyph("mercenaries", UITheme.COLOR_DIM, 0.7)
		_contract_merc_label.text = "NO OPERATIVE"
	else:
		_contract_merc_glyph.set_glyph(_class_glyph(merc.class_type), IdentityRules.class_accent(merc.class_type), 0.95)
		_contract_merc_label.text = "%s · %s" % [
			merc.display_name(),
			"LOCKED" if _is_merc_locked() else "UNLOCKED",
		]
	var accent := UITheme.COLOR_DANGER if (not c.difficulty_hidden and c.is_hard) else UITheme.COLOR_BRASS_PALE
	if _locked_contract_id != "" and _locked_contract_id == c.id:
		accent = UITheme.COLOR_SUCCESS
	UITheme.restyle_panel(_contract_detail_panel, "hero", 10, accent)


func _rebuild_contract_objectives(kinds: Array[String]) -> void:
	if _contract_objectives_box == null:
		return
	for child in _contract_objectives_box.get_children():
		_contract_objectives_box.remove_child(child)
		child.queue_free()
	for i in range(kinds.size()):
		if i > 0:
			var arrow := UITheme.make_glyph("chevron_right", 10.0, UITheme.COLOR_DIM, 0.8)
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_contract_objectives_box.add_child(arrow)
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 3)
		var glyph := UITheme.make_glyph(_objective_glyph(kinds[i]), 14.0, UITheme.COLOR_GOLD, 0.9)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(glyph)
		var label := UITheme.make_label(_objective_short(kinds[i]), UITheme.FONT_MICRO, UITheme.COLOR_TEXT, false)
		label.name = "ObjectiveLabel_%d" % i
		item.add_child(label)
		_contract_objectives_box.add_child(item)


func _update_contract_controls() -> void:
	if _contract_lock_btn == null:
		return
	var has_selection := _selected_contract_index >= 0 and _selected_contract_index < _contracts.size()
	var merc_locked := _is_merc_locked()
	var locked_here := has_selection and _locked_contract_id != "" and _locked_contract_id == _contracts[_selected_contract_index].id
	_contract_lock_btn.disabled = not has_selection or not merc_locked
	if not merc_locked:
		_contract_lock_btn.tooltip_text = "Lock a mercenary on Deploy first"
		_contract_lock_hint.text = "LOCK MERC ON DEPLOY"
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	elif not has_selection:
		_contract_lock_btn.tooltip_text = "Select a contract pin"
		_contract_lock_hint.text = "SELECT A PIN"
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	elif locked_here:
		_contract_lock_btn.tooltip_text = "Contract locked"
		_contract_lock_hint.text = "LOCKED · CONTINUE TO ARMORY"
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	else:
		_contract_lock_btn.tooltip_text = "Lock contract"
		_contract_lock_hint.text = "LOCK TO CONTINUE"
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_GOLD))


func _on_map_pin_hovered(contract_index: int, mission_id: String) -> void:
	if _contract_map == null:
		return
	if contract_index >= 0 and contract_index < _contracts.size():
		var c := _contracts[contract_index]
		var mission := _mission_for_contract(c)
		_contract_map.tooltip_text = str(mission.get("name", "Mission"))
	elif mission_id != "":
		_contract_map.tooltip_text = "Historical sector"
	else:
		_contract_map.tooltip_text = ""


func _on_map_pin_selected(contract_index: int, _mission_id: String) -> void:
	if contract_index < 0 or contract_index >= _contracts.size():
		return
	_select_contract(contract_index)


func _on_refresh_contracts_pressed() -> void:
	_roll_contracts()
	if _active_tab == "contracts":
		_refresh_chrome()


func _on_lock_contract_pressed() -> void:
	if not _is_merc_locked():
		_update_contract_controls()
		return
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_update_contract_controls()
		return
	var contract := _contracts[_selected_contract_index]
	contract.reveal()
	GameState.active_contract = contract
	_locked_contract_id = contract.id
	_rebuild_contract_cards()
	_update_contract_map()
	_update_contract_detail()
	_update_contract_controls()
	_switch_tab("armory", true)


# ---------------------------------------------------------------------------
# Armory page
# ---------------------------------------------------------------------------

func _build_armory_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "ArmoryBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	page.add_child(body)

	var left := UITheme.make_panel("hero", 7)
	left.name = "ArmoryMercPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.55
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	var roster_head := HBoxContainer.new()
	roster_head.add_theme_constant_override("separation", 6)
	lv.add_child(roster_head)
	roster_head.add_child(UITheme.make_label("OPERATIVE", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_armory_roster_box = HBoxContainer.new()
	_armory_roster_box.name = "RosterBox"
	_armory_roster_box.add_theme_constant_override("separation", 4)
	_armory_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_head.add_child(_armory_roster_box)
	_armory_bay = PlatformBay.new()
	_armory_bay.name = "ArmoryBay"
	_armory_bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armory_bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_armory_bay)
	_armory_loadout_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, false)
	_armory_loadout_label.name = "LoadoutLabel"
	_armory_loadout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(_armory_loadout_label)

	var side := VBoxContainer.new()
	side.name = "ArmorySideColumn"
	side.custom_minimum_size = Vector2(345.0, 0.0)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_stretch_ratio = 1.0
	side.add_theme_constant_override("separation", 7)
	body.add_child(side)

	var kit_panel := UITheme.make_panel("panel", 8)
	kit_panel.name = "ArmoryKitPanel"
	side.add_child(kit_panel)
	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 4)
	kit_panel.add_child(kv)
	var weapon_row := HBoxContainer.new()
	weapon_row.add_theme_constant_override("separation", 5)
	kv.add_child(weapon_row)
	var weapon_glyph := UITheme.make_glyph("weapon", 16.0, UITheme.COLOR_GOLD, 0.9)
	weapon_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_row.add_child(weapon_glyph)
	_armory_weapon_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_GOLD, false)
	_armory_weapon_label.name = "ArmoryWeaponLabel"
	_armory_weapon_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armory_weapon_label.clip_text = true
	_armory_weapon_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	weapon_row.add_child(_armory_weapon_label)
	_armory_gear_pips_box = HBoxContainer.new()
	_armory_gear_pips_box.name = "ArmoryGearPips"
	_armory_gear_pips_box.add_theme_constant_override("separation", 3)
	_armory_gear_pips_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_row.add_child(_armory_gear_pips_box)
	var gear_row := HBoxContainer.new()
	gear_row.name = "GearActions"
	gear_row.add_theme_constant_override("separation", 6)
	kv.add_child(gear_row)
	_armory_equip_btn = UITheme.make_button("EQUIP", "secondary", Vector2(0.0, 32.0))
	_armory_equip_btn.name = "EquipButton"
	_armory_equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armory_equip_btn.tooltip_text = "Equip class weapon"
	_armory_equip_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_armory_equip_btn.pressed.connect(_equip_selected)
	UITheme.add_button_glyph(_armory_equip_btn, "plus", UITheme.COLOR_BRASS_PALE, 14.0, 9.0)
	gear_row.add_child(_armory_equip_btn)
	_armory_unequip_btn = UITheme.make_button("CLEAR", "ghost", Vector2(0.0, 32.0))
	_armory_unequip_btn.name = "UnequipButton"
	_armory_unequip_btn.tooltip_text = "Clear equipped gear"
	_armory_unequip_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_armory_unequip_btn.pressed.connect(_unequip_selected)
	gear_row.add_child(_armory_unequip_btn)
	_armory_loadout_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, false)
	_armory_loadout_feedback.name = "LoadoutFeedback"
	_armory_loadout_feedback.custom_minimum_size = Vector2(0.0, 12.0)
	kv.add_child(_armory_loadout_feedback)
	kv.add_child(UITheme.make_divider(UITheme.COLOR_BORDER_SOFT, 1))
	_armory_appearance = _build_appearance_controls(kv, "Armory", _on_armory_customize)
	_armory_appearance_summary = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, true)
	_armory_appearance_summary.name = "ArmoryAppearanceSummary"
	kv.add_child(_armory_appearance_summary)
	_armory_appearance_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, false)
	_armory_appearance_feedback.name = "ArmoryAppearanceFeedback"
	_armory_appearance_feedback.custom_minimum_size = Vector2(0.0, 12.0)
	kv.add_child(_armory_appearance_feedback)

	var brief := UITheme.make_panel("hero", 8)
	brief.name = "ArmoryBriefPanel"
	brief.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(brief)
	var rv := VBoxContainer.new()
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 4)
	brief.add_child(rv)
	var brief_head := HBoxContainer.new()
	brief_head.add_theme_constant_override("separation", 5)
	rv.add_child(brief_head)
	_armory_readiness_chip = UITheme.make_chip("NOT READY", UITheme.COLOR_WARNING)
	_armory_readiness_chip.name = "ReadinessChip"
	brief_head.add_child(_armory_readiness_chip)
	_armory_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_armory_status.name = "ContractStatus"
	_armory_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armory_status.clip_text = true
	_armory_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_armory_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	brief_head.add_child(_armory_status)
	_armory_contract_panel = UITheme.make_panel("alt", 8)
	_armory_contract_panel.name = "ArmoryContractPanel"
	rv.add_child(_armory_contract_panel)
	var contract_col := VBoxContainer.new()
	contract_col.add_theme_constant_override("separation", 2)
	_armory_contract_panel.add_child(contract_col)
	_armory_contract_title = UITheme.make_label("NO CONTRACT", UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT, true)
	_armory_contract_title.name = "ArmoryContractTitle"
	contract_col.add_child(_armory_contract_title)
	_armory_contract_detail = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_armory_contract_detail.name = "ArmoryContractDetail"
	contract_col.add_child(_armory_contract_detail)
	_armory_check_panel = UITheme.make_panel("inset", 8)
	_armory_check_panel.name = "DeployCheckPanel"
	rv.add_child(_armory_check_panel)
	_armory_checklist = VBoxContainer.new()
	_armory_checklist.name = "DeployChecklist"
	_armory_checklist.add_theme_constant_override("separation", 3)
	_armory_check_panel.add_child(_armory_checklist)
	_build_armory_check_rows()
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)
	_armory_deploy_btn = UITheme.make_button("LOCK IN & DEPLOY", "primary", Vector2(0.0, 42.0))
	_armory_deploy_btn.name = "DeployButton"
	_armory_deploy_btn.tooltip_text = "Load the mission"
	_armory_deploy_btn.pressed.connect(_deploy_selected)
	UITheme.add_button_glyph(_armory_deploy_btn, "deploy", UITheme.COLOR_GOLD_DARK, 16.0, 10.0)
	_armory_deploy_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	rv.add_child(_armory_deploy_btn)


func _build_armory_check_rows() -> void:
	_armory_check_rows.clear()
	for entry in [
		["merc", "CheckMerc"],
		["contract", "CheckContract"],
		["gear", "CheckGear"],
	]:
		var key := str(entry[0])
		var row := HBoxContainer.new()
		row.name = str(entry[1])
		row.add_theme_constant_override("separation", 5)
		var glyph := UITheme.make_glyph("dot", 14.0, UITheme.COLOR_WARNING, 0.9)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(glyph)
		var label := UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
		label.name = "CheckLabel"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_armory_checklist.add_child(row)
		_armory_check_rows[key] = {"glyph": glyph, "label": label}


func _set_check_row(key: String, state: String, text_value: String) -> void:
	var entry: Dictionary = _armory_check_rows.get(key, {})
	if entry.is_empty():
		return
	var glyph := entry.get("glyph") as CommandGlyph
	var label := entry.get("label") as Label
	var color := UITheme.COLOR_WARNING
	var icon := "lock"
	if state == "ok":
		color = UITheme.COLOR_SUCCESS
		icon = "check"
	elif state == "bad":
		color = UITheme.COLOR_DANGER
		icon = "cross"
	elif state == "neutral":
		color = UITheme.COLOR_DIM
		icon = "dot"
	if glyph != null:
		glyph.set_glyph(icon, UITheme.accessibility_text_color(color), 0.95)
	if label != null:
		label.text = text_value
		UITheme.set_label_color(label, UITheme.accessibility_text_color(color))


func _refresh_armory() -> void:
	if _armory_deploy_btn == null:
		return
	for child in _armory_roster_box.get_children():
		_armory_roster_box.remove_child(child)
		child.queue_free()
	var active_merc := _selected_merc()
	if GameState.roster.is_empty():
		var empty_label := UITheme.make_label("NO OPERATIVE", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
		empty_label.name = "EmptyRosterHint"
		_armory_roster_box.add_child(empty_label)
	else:
		for i in range(GameState.roster.size()):
			var merc := GameState.roster[i]
			var accent := IdentityRules.class_accent(merc.class_type)
			var btn := Button.new()
			btn.name = "MercRow_%d" % i
			btn.custom_minimum_size = Vector2(0.0, 28.0)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.clip_contents = true
			btn.clip_text = true
			btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			btn.focus_mode = Control.FOCUS_ALL
			btn.tooltip_text = merc.display_name()
			var is_selected := active_merc != null and merc.merc_uuid == active_merc.merc_uuid
			var short_name := merc.name if merc.name != "" else merc.display_name()
			btn.text = "%s · LV %d" % [short_name, merc.level]
			UITheme.style_card_button(btn, is_selected, accent)
			UITheme.add_button_glyph(btn, _class_glyph(merc.class_type), accent, 13.0, 7.0)
			btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
			for style_name in ["normal", "hover", "pressed", "disabled"]:
				var box := btn.get_theme_stylebox(style_name) as StyleBoxFlat
				if box != null:
					box.content_margin_left = maxf(box.content_margin_left, 26.0)
					box.content_margin_right = 5.0
					box.content_margin_top = 3.0
					box.content_margin_bottom = 3.0
			var idx := i
			btn.pressed.connect(func() -> void: _on_armory_merc_row_pressed(idx))
			_armory_roster_box.add_child(btn)
	if active_merc != null:
		var locked := _is_merc_locked()
		_armory_bay.configure(
			0,
			active_merc,
			"active",
			true,
			"LOCKED" if locked else "ACTIVE",
			UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_GOLD,
			"",
			"",
			"",
			"",
			260.0,
			false,
			false,
			"",
			"",
			_active_player_side(),
			true
		)
	else:
		_armory_bay.configure(
			0,
			null,
			"unassigned",
			false,
			"",
			UITheme.COLOR_DANGER,
			"",
			"",
			"",
			"",
			260.0,
			false,
			false,
			"NO OPERATIVE",
			"",
			_active_player_side(),
			true
		)
	_armory_bay.set_page_active(_active_tab == "armory")
	_armory_equip_btn.disabled = active_merc == null
	_armory_unequip_btn.disabled = active_merc == null
	for child in _armory_gear_pips_box.get_children():
		_armory_gear_pips_box.remove_child(child)
		child.queue_free()
	if active_merc != null:
		var weapon := _content.get_weapon_for_class(active_merc.class_type, _active_player_side())
		_armory_weapon_label.text = "%s · %s" % [
			str(weapon.get("name", "Unknown")).to_upper(),
			str(weapon.get("id", "")),
		]
		_armory_loadout_label.text = _loadout_summary(active_merc)
		_armory_loadout_label.tooltip_text = "%s\n%s" % [_specialization_summary(active_merc), _equipped_names(active_merc)]
		_armory_appearance_summary.text = IdentityRules.appearance_summary(active_merc)
		var capacity := RosterRules.get_class_capacity(active_merc.class_type)
		for i in range(capacity):
			var pip := UITheme.make_status_dot(UITheme.COLOR_GOLD if i < active_merc.equipment.size() else Color(0.24, 0.26, 0.21, 1.0), 6.0)
			pip.name = "ArmoryGearPip_%d" % i
			_armory_gear_pips_box.add_child(pip)
	else:
		_armory_weapon_label.text = "NO KIT"
		_armory_loadout_label.text = "NO OPERATIVE"
		_armory_loadout_label.tooltip_text = ""
		_armory_appearance_summary.text = ""
	_sync_appearance_controls(_armory_appearance, "Armory", _on_armory_customize, active_merc)
	_update_armory_contract_summary()
	_update_armory_checklist()


func _on_armory_merc_row_pressed(index: int) -> void:
	if index < 0 or index >= GameState.roster.size():
		return
	var merc := GameState.roster[index]
	GameState.select_merc(merc.merc_uuid)
	_locked_merc_uuid = merc.merc_uuid
	_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	_armory_loadout_feedback.text = "ACTIVE · %s" % merc.display_name()
	_refresh_after_state_change()


func _update_armory_contract_summary() -> void:
	if _armory_contract_detail == null:
		return
	var locked := _is_contract_locked()
	var contract: ContractData = GameState.active_contract if locked else null
	if contract == null:
		if GameState.active_contract != null:
			var pending := GameState.active_contract
			var pending_mission := _mission_for_contract(pending)
			_armory_contract_title.text = str(pending_mission.get("name", "Mission"))
			_armory_contract_detail.text = "NOT LOCKED · OPEN CONTRACTS"
			UITheme.restyle_panel(_armory_contract_panel, "alt", 8, UITheme.COLOR_WARNING)
		else:
			_armory_contract_title.text = "NO CONTRACT"
			_armory_contract_detail.text = "OPEN CONTRACTS"
			UITheme.restyle_panel(_armory_contract_panel, "alt", 8)
		return
	var mission := _mission_for_contract(contract)
	_armory_contract_title.text = str(mission.get("name", "Mission"))
	var kinds := _mission_objective_kinds(mission)
	var short_kinds: Array[String] = []
	for kind in kinds:
		short_kinds.append(_objective_short(kind))
	var enemy_summary := _content.describe_enemy_composition(mission.get("enemy_ids", []))
	if enemy_summary == "":
		enemy_summary = "Unknown"
	_armory_contract_detail.text = "%s · %s\n%s\nENEMY  %s" % [
		ContractRules.risk_label(contract),
		ContractRules.reward_label(contract),
		" → ".join(short_kinds),
		enemy_summary,
	]
	var accent := UITheme.COLOR_DANGER if (not contract.difficulty_hidden and contract.is_hard) else UITheme.COLOR_SUCCESS
	UITheme.restyle_panel(_armory_contract_panel, "alt", 8, accent)


func _update_armory_checklist() -> void:
	if _armory_checklist == null:
		return
	var merc := _selected_merc()
	var merc_locked := _is_merc_locked()
	var contract_locked := _is_contract_locked()
	var contract: ContractData = GameState.active_contract if contract_locked else null
	if merc == null:
		_set_check_row("merc", "bad", "MERCENARY · NONE")
		_set_check_row("contract", "bad", "CONTRACT · NONE")
		_set_check_row("gear", "neutral", "KIT · NONE")
	else:
		_set_check_row("merc", "ok" if merc_locked else "warn", "MERCENARY · %s" % ("LOCKED" if merc_locked else "UNLOCKED"))
		_set_check_row("gear", "ok" if merc.equipment.size() > 0 else "neutral", "KIT · %d/%d" % [merc.equipment.size(), RosterRules.get_class_capacity(merc.class_type)])
	if contract != null:
		_set_check_row("contract", "ok", "CONTRACT · LOCKED")
	elif GameState.active_contract != null:
		_set_check_row("contract", "warn", "CONTRACT · NOT LOCKED")
	else:
		_set_check_row("contract", "bad", "CONTRACT · NONE")
	var chip_color := UITheme.COLOR_WARNING
	var panel_accent := UITheme.COLOR_WARNING
	var chip_text := "NOT READY"
	var deploy_text := "LOCK IN & DEPLOY"
	_armory_status.text = ""
	_armory_status.visible = false
	if merc == null:
		chip_text = "NO OPERATIVE"
		chip_color = UITheme.COLOR_DANGER
		panel_accent = UITheme.COLOR_DANGER
		deploy_text = "RECRUIT FIRST"
		_armory_deploy_btn.disabled = true
		_armory_deploy_btn.tooltip_text = "Recruit a mercenary first"
	elif not merc_locked:
		chip_text = "LOCK MERCENARY"
		chip_color = UITheme.COLOR_WARNING
		panel_accent = UITheme.COLOR_WARNING
		deploy_text = "LOCK MERC ON DEPLOY"
		_armory_deploy_btn.disabled = true
		_armory_deploy_btn.tooltip_text = "Lock mercenary on Deploy"
	elif not contract_locked:
		chip_text = "LOCK CONTRACT"
		chip_color = UITheme.COLOR_WARNING
		panel_accent = UITheme.COLOR_WARNING
		deploy_text = "LOCK CONTRACT ON CONTRACTS"
		_armory_deploy_btn.disabled = true
		_armory_deploy_btn.tooltip_text = "Lock a contract first"
	else:
		chip_text = "READY"
		chip_color = UITheme.COLOR_SUCCESS
		panel_accent = UITheme.COLOR_SUCCESS
		deploy_text = "LOCK IN & DEPLOY"
		_armory_deploy_btn.disabled = false
		_armory_deploy_btn.tooltip_text = "Load mission"
	UITheme.set_chip_text(_armory_readiness_chip, chip_text)
	UITheme.restyle_chip(_armory_readiness_chip, chip_color)
	UITheme.restyle_panel(_armory_check_panel, "rail", 8, panel_accent)
	_armory_deploy_btn.text = deploy_text


func _equip_selected() -> void:
	if _armory_loadout_feedback == null:
		return
	var merc := _selected_merc()
	if merc == null:
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "NO OPERATIVE"
		return
	var weapon := _content.get_weapon_for_class(merc.class_type, _active_player_side())
	var weapon_id := str(weapon.get("id", ""))
	if weapon_id == "":
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "NO CLASS WEAPON"
		return
	if merc.equipment.has(weapon_id):
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "ALREADY EQUIPPED"
		return
	if not merc.equip(weapon_id):
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_armory_loadout_feedback.text = "NO CAPACITY"
		return
	GameState.save()
	_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	_armory_loadout_feedback.text = "EQUIPPED"
	_refresh_armory()
	_refresh_chrome()


func _unequip_selected() -> void:
	if _armory_loadout_feedback == null:
		return
	var merc := _selected_merc()
	if merc == null:
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "NO OPERATIVE"
		return
	merc.equipment.clear()
	GameState.save()
	_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	_armory_loadout_feedback.text = "CLEARED"
	_refresh_armory()
	_refresh_chrome()


func _on_armory_customize(field: String, value: String) -> void:
	var merc := _selected_merc()
	if merc == null:
		return
	if GameState.customize_merc_appearance(merc.merc_uuid, field, value):
		_armory_appearance_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
		_armory_appearance_feedback.text = "SAVED"
	else:
		_armory_appearance_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_armory_appearance_feedback.text = "FAILED"
	_refresh_armory()


func _deploy_selected() -> void:
	if _armory_status == null:
		return
	var merc := _selected_merc()
	var contract := GameState.active_contract
	if GameState.roster.is_empty() or merc == null:
		_armory_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_armory_status.text = "RECRUIT FIRST"
		_armory_status.visible = true
		return
	if not _is_merc_locked():
		_armory_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_status.text = "LOCK MERC ON DEPLOY"
		_armory_status.visible = true
		return
	if not _is_contract_locked() or contract == null:
		_armory_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_status.text = "LOCK CONTRACT"
		_armory_status.visible = true
		return
	contract.reveal()
	GameState.start_mission(contract)
	UITheme.change_scene(self, "res://game/src/ui/loading.tscn")


# ---------------------------------------------------------------------------
# Multiplayer page
# ---------------------------------------------------------------------------

func _build_multiplayer_page(page: VBoxContainer) -> void:
	_lobby_panel = LobbyPanel.new()
	_lobby_panel.name = "LobbyPanel"
	_lobby_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_panel.show_back_buttons = false
	page.add_child(_lobby_panel)
	_lobby_panel.ensure_ready()
	_lobby_panel.mission_launch_requested.connect(_on_lobby_mission_launch)
	_lobby_panel.lobby_updated.connect(_on_lobby_updated)


func _on_lobby_updated() -> void:
	if _active_tab == "multiplayer":
		_refresh_chrome()


func _on_lobby_mission_launch() -> void:
	UITheme.change_scene(self, "res://game/src/ui/loading.tscn")


# ---------------------------------------------------------------------------
# Shared appearance option controls
# ---------------------------------------------------------------------------

func _build_appearance_controls(parent: VBoxContainer, prefix: String, callback: Callable) -> Dictionary:
	var out: Dictionary = {"uniform": {}, "helmet": {}, "gear": {}, "gear_row": null, "gear_class": ""}
	var uniform_row := HBoxContainer.new()
	uniform_row.name = "%sUniformRow" % prefix
	uniform_row.add_theme_constant_override("separation", 4)
	parent.add_child(uniform_row)
	for palette in IdentityRules.UNIFORM_PALETTES:
		var pid := str(palette)
		var btn := Button.new()
		btn.name = "%sUniformOption_%s" % [prefix, pid]
		btn.custom_minimum_size = Vector2(31.0, 26.0)
		btn.focus_mode = Control.FOCUS_ALL
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.tooltip_text = "Uniform · %s" % pid.capitalize()
		UITheme.style_swatch_button(btn, IdentityRules.uniform_color(pid), false)
		var check := UITheme.make_glyph("check", 14.0, Color(0.98, 0.94, 0.80, 1.0), 1.0)
		check.name = "SwatchCheck"
		check.visible = false
		check.anchor_left = 0.5
		check.anchor_right = 0.5
		check.anchor_top = 0.5
		check.anchor_bottom = 0.5
		check.offset_left = -7.0
		check.offset_right = 7.0
		check.offset_top = -7.0
		check.offset_bottom = 7.0
		btn.add_child(check)
		btn.pressed.connect(_on_option_pressed.bind(callback, "uniform_palette", pid))
		uniform_row.add_child(btn)
		(out["uniform"] as Dictionary)[pid] = btn

	var helmet_row := HBoxContainer.new()
	helmet_row.name = "%sHelmetRow" % prefix
	helmet_row.add_theme_constant_override("separation", 4)
	parent.add_child(helmet_row)
	for helmet in IdentityRules.HELMET_VARIANTS:
		var hid := str(helmet)
		var btn_h := _make_glyph_option_button(
			"%sHelmetOption_%s" % [prefix, hid],
			UITheme.helmet_variant_glyph(hid),
			UITheme.COLOR_BRASS_PALE,
			"Headgear · %s" % IdentityRules.helmet_label(hid),
			callback,
			"helmet_variant",
			hid
		)
		helmet_row.add_child(btn_h)
		(out["helmet"] as Dictionary)[hid] = btn_h

	var gear_row := HBoxContainer.new()
	gear_row.name = "%sGearRow" % prefix
	gear_row.add_theme_constant_override("separation", 4)
	parent.add_child(gear_row)
	out["gear_row"] = gear_row
	return out


func _make_glyph_option_button(
	node_name: String,
	glyph_name: String,
	accent: Color,
	tooltip: String,
	callback: Callable,
	field: String,
	value: String
) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(34.0, 26.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.tooltip_text = tooltip
	btn.set_meta("option_glyph", glyph_name)
	UITheme.style_option_button(btn, false, accent)
	UITheme.add_button_glyph(btn, glyph_name, accent, 16.0, 0.0)
	btn.pressed.connect(_on_option_pressed.bind(callback, field, value))
	return btn


func _on_option_pressed(callback: Callable, field: String, value: String) -> void:
	if callback.is_valid():
		callback.call(field, value)


func _sync_appearance_controls(controls: Dictionary, prefix: String, callback: Callable, merc: MercenaryData) -> void:
	if controls.is_empty():
		return
	var uniform_buttons: Dictionary = controls.get("uniform", {})
	var helmet_buttons: Dictionary = controls.get("helmet", {})
	var gear_buttons: Dictionary = controls.get("gear", {})
	var gear_row := controls.get("gear_row") as HBoxContainer
	if merc == null:
		for key in uniform_buttons.keys():
			var b := uniform_buttons[key] as Button
			if b != null:
				b.disabled = true
				UITheme.style_swatch_button(b, IdentityRules.uniform_color(str(key)), false)
				var check_off := b.find_child("SwatchCheck", true, false) as Control
				if check_off != null:
					check_off.visible = false
		for key in helmet_buttons.keys():
			var b2 := helmet_buttons[key] as Button
			if b2 != null:
				b2.disabled = true
				UITheme.style_option_button(b2, false, UITheme.COLOR_BRASS_PALE)
		if gear_row != null:
			for child in gear_row.get_children():
				gear_row.remove_child(child)
				child.queue_free()
		gear_buttons.clear()
		controls["gear_class"] = ""
		return
	for key in uniform_buttons.keys():
		var btn := uniform_buttons[key] as Button
		if btn == null:
			continue
		btn.disabled = false
		var pid := str(key)
		var selected := merc.uniform_palette == pid
		UITheme.style_swatch_button(btn, IdentityRules.uniform_color(pid), selected)
		var check := btn.find_child("SwatchCheck", true, false) as Control
		if check != null:
			check.visible = selected
	for key in helmet_buttons.keys():
		var btn_h := helmet_buttons[key] as Button
		if btn_h == null:
			continue
		btn_h.disabled = false
		var hid := str(key)
		var selected_h := merc.helmet_variant == hid
		UITheme.style_option_button(btn_h, selected_h, UITheme.COLOR_BRASS_PALE)
		var glyph := btn_h.find_child("ButtonGlyph", true, false) as CommandGlyph
		if glyph != null:
			glyph.set_glyph(UITheme.helmet_variant_glyph(hid), UITheme.COLOR_GOLD_BRIGHT if selected_h else UITheme.COLOR_BRASS_PALE, 0.98 if selected_h else 0.72)
		btn_h.tooltip_text = "Headgear · %s" % IdentityRules.helmet_label(hid)
	if gear_row == null:
		return
	var accent := IdentityRules.class_accent(merc.class_type)
	var gear_class := str(controls.get("gear_class", ""))
	if gear_class != merc.class_type:
		for child in gear_row.get_children():
			gear_row.remove_child(child)
			child.queue_free()
		gear_buttons.clear()
		var variants: Array = IdentityRules.CLASS_GEAR_VARIANTS.get(merc.class_type, [])
		for raw_variant in variants:
			var vid := str(raw_variant)
			var btn_g := _make_glyph_option_button(
				"%sGearOption_%s" % [prefix, vid],
				UITheme.gear_variant_glyph(vid),
				accent,
				"Class kit · %s" % IdentityRules.gear_label(vid),
				callback,
				"gear_variant",
				vid
			)
			gear_row.add_child(btn_g)
			gear_buttons[vid] = btn_g
		controls["gear_class"] = merc.class_type
	for key in gear_buttons.keys():
		var btn_gear := gear_buttons[key] as Button
		if btn_gear == null:
			continue
		btn_gear.disabled = false
		var gid := str(key)
		var selected_g := merc.gear_variant == gid
		UITheme.style_option_button(btn_gear, selected_g, accent)
		var glyph_g := btn_gear.find_child("ButtonGlyph", true, false) as CommandGlyph
		if glyph_g != null:
			glyph_g.set_glyph(UITheme.gear_variant_glyph(gid), UITheme.COLOR_GOLD_BRIGHT if selected_g else accent, 0.98 if selected_g else 0.72)
		btn_gear.tooltip_text = "Class kit · %s" % IdentityRules.gear_label(gid)
