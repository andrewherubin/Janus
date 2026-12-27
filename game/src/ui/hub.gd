extends Control

## Tabbed command shell: Deploy -> Mercenaries -> Recruit -> Contracts ->
## Armory -> Multiplayer, plus shared utility navigation and onboarding help.

const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")
const TABS: Array[String] = ["deploy", "mercenaries", "recruit", "contracts", "armory", "multiplayer"]
const TAB_LABELS: Dictionary = {
	"deploy": "DEPLOY",
	"mercenaries": "MERCENARIES",
	"recruit": "RECRUIT",
	"contracts": "CONTRACTS",
	"armory": "ARMORY",
	"multiplayer": "MULTIPLAYER",
}
const FLOW_STEPS: Array[Dictionary] = [
	{"id": "deploy", "label": "1 DEPLOY", "node": "FlowStep_Deploy"},
	{"id": "contracts", "label": "2 CONTRACTS", "node": "FlowStep_Contracts"},
	{"id": "armory", "label": "3 ARMORY", "node": "FlowStep_Armory"},
]
const HELMET_SHORT_LABELS: Dictionary = {
	"standard": "STEEL",
	"netted": "NETTED",
	"field_cap": "FIELD CAP",
}
const WEAPON_STAT_KEYS := ["damage_min", "damage_max", "range", "fire_rate", "magazine_size"]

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
var _merc_detail_label: Label = null
var _merc_custom_feedback: Label = null
var _merc_active_btn: Button = null
var _merc_appearance: Dictionary = {}

# Recruit page widgets
var _recruit_bays: Array[PlatformBay] = []
var _recruit_detail_name: Label = null
var _recruit_chips_box: HBoxContainer = null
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
var _contract_detail_label: Label = null
var _contract_lock_hint: Label = null
var _refresh_contracts_btn: Button = null
var _contract_lock_btn: Button = null

# Armory page widgets
var _armory_roster_box: VBoxContainer = null
var _armory_bay: PlatformBay = null
var _armory_weapon_label: Label = null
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
var _armory_contract_detail: Label = null
var _armory_check_panel: PanelContainer = null
var _armory_checklist: Label = null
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
	_root.add_theme_constant_override("separation", 6)
	margin.add_child(_root)

	var header := UITheme.build_header(
		_root,
		StoryCopy.HUB_EYEBROW,
		"Command Post",
		"Deploy tab flow: lock a mercenary, lock a contract, fit the kit, then launch. Permadeath is permanent."
	)
	var header_right := header["right"] as HBoxContainer
	_player_level_chip = UITheme.make_chip("PLAYER LV 1", UITheme.COLOR_GOLD, false)
	_player_level_chip.name = "PlayerLevelChip"
	header_right.add_child(_player_level_chip)
	_capacity_chip = UITheme.make_chip("ROSTER 0 / 3", UITheme.COLOR_GOLD, false)
	_capacity_chip.name = "CapacityChip"
	header_right.add_child(_capacity_chip)

	var settings_btn := UITheme.make_button("Settings", "ghost", Vector2(74.0, 34.0))
	settings_btn.name = "SettingsButton"
	settings_btn.tooltip_text = "Controls reference and local preferences."
	settings_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/settings.tscn"))
	header_right.add_child(settings_btn)

	var profile_btn := UITheme.make_button("Profile", "ghost", Vector2(70.0, 34.0))
	profile_btn.name = "ProfileButton"
	profile_btn.tooltip_text = "Profile / Saves & Diagnostics: local saves, backups, journal and diagnostics."
	profile_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/profile.tscn"))
	header_right.add_child(profile_btn)

	var help_btn := UITheme.make_button("Manual", "ghost", Vector2(74.0, 34.0))
	help_btn.name = "HelpButton"
	help_btn.tooltip_text = "Field Manual: replay controls, aiming, revive, extraction and permadeath."
	help_btn.pressed.connect(_open_help)
	header_right.add_child(help_btn)

	var menu_btn := UITheme.make_button("Menu", "ghost", Vector2(68.0, 34.0))
	menu_btn.name = "MenuButton"
	menu_btn.tooltip_text = "Return to the main menu."
	menu_btn.pressed.connect(_on_menu_pressed)
	header_right.add_child(menu_btn)

	var tab_bar := HBoxContainer.new()
	tab_bar.name = "TabBar"
	tab_bar.add_theme_constant_override("separation", 6)
	_root.add_child(tab_bar)
	for tab_id in TABS:
		var tab_btn := UITheme.make_button(str(TAB_LABELS[tab_id]), "secondary", Vector2(0.0, 34.0))
		tab_btn.name = "Tab_%s" % tab_id
		tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_btn.focus_mode = Control.FOCUS_ALL
		tab_btn.tooltip_text = _tab_tooltip(tab_id)
		tab_btn.pressed.connect(_switch_tab.bind(tab_id, true))
		tab_bar.add_child(tab_btn)
		_tab_buttons[tab_id] = tab_btn

	var flow_strip := UITheme.make_panel("status", 7)
	flow_strip.name = "FlowStrip"
	_root.add_child(flow_strip)
	var flow_row := HBoxContainer.new()
	flow_row.name = "FlowRow"
	flow_row.add_theme_constant_override("separation", 6)
	flow_strip.add_child(flow_row)
	var flow_label := UITheme.make_label("FLOW", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	flow_row.add_child(flow_label)
	for i in range(FLOW_STEPS.size()):
		if i > 0:
			var arrow := UITheme.make_label(">", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
			flow_row.add_child(arrow)
		var step: Dictionary = FLOW_STEPS[i]
		var chip := UITheme.make_chip(str(step["label"]), UITheme.COLOR_DIM)
		chip.name = str(step["node"])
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


func _tab_tooltip(tab_id: String) -> String:
	match tab_id:
		"deploy":
			return "Select your active mercenary and lock in for this deployment."
		"mercenaries":
			return "Inspect owned mercenaries, make one active, and customize era appearance."
		"recruit":
			return "Review 3 fresh recruits and sign one of them (roster max 3)."
		"contracts":
			return "Pick a contract on the Cotentin operations map and lock it in."
		"armory":
			return "Fit gear, adjust era appearance and deploy the locked mercenary and contract."
		"multiplayer":
			return "Host or join a LAN squad session (1 host + up to 6 clients)."
		_:
			return ""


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
	UITheme.set_chip_text(_capacity_chip, "ROSTER %d / 3" % roster_count)
	UITheme.restyle_chip(_capacity_chip, UITheme.COLOR_WARNING if roster_count >= 3 else UITheme.COLOR_GOLD)
	UITheme.set_chip_text(_player_level_chip, "PLAYER LV %d" % GameState.player_level)
	for tab_id in TABS:
		var tab_btn := _tab_buttons.get(tab_id) as Button
		if tab_btn == null:
			continue
		UITheme.style_button(tab_btn, "primary" if tab_id == _active_tab else "secondary")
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
		var text_value := str(step["label"])
		var color := UITheme.COLOR_DIM
		var filled := false
		if state_key == "current":
			text_value += " [NOW]"
			color = UITheme.COLOR_GOLD
			filled = true
		elif state_key == "done":
			text_value += " [OK]"
			color = UITheme.COLOR_SUCCESS
		UITheme.set_chip_text(chip, text_value)
		UITheme.restyle_chip(chip, color, filled)
	if _player_progress_label != null:
		var floor_xp := ProgressionRules.total_xp_for_level(GameState.player_level)
		var next_xp := ProgressionRules.total_xp_for_level(GameState.player_level + 1)
		var into_xp := maxi(0, GameState.player_xp - floor_xp)
		var needed_xp := maxi(1, next_xp - floor_xp)
		_player_progress_label.text = "Player XP: %d  |  %d / %d to next level  |  Contract reward x%.2f" % [
			GameState.player_xp,
			into_xp,
			needed_xp,
			ContractRules.reward_multiplier_for_level(GameState.player_level),
		]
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
	var merc := _selected_merc()
	var text_value := ""
	if GameState.roster.is_empty():
		text_value = "NEXT STEP: Open RECRUIT to sign a mercenary first."
	elif _active_tab == "deploy":
		if merc == null:
			text_value = "NEXT STEP: Recruit a mercenary to open a deployment platform."
		elif merc_locked:
			text_value = "LOCKED IN: %s. Next: open CONTRACTS and lock a contract." % merc.display_name()
		else:
			text_value = "NEXT STEP: Select a mercenary, then press LOCK IN MERCENARY."
	elif _active_tab == "mercenaries":
		text_value = "MERCENARY FILE: Inspect, customize era appearance, or MAKE ACTIVE."
	elif _active_tab == "recruit":
		if GameState.roster.size() >= 3:
			text_value = "ROSTER FULL: 3 / 3. Permadeath opens slots; deploy from Armory."
		else:
			text_value = "RECRUIT: Pick 1 of 3 candidates and press SIGN RECRUIT."
	elif _active_tab == "contracts":
		if not merc_locked:
			text_value = "NEXT STEP: Lock in a mercenary on DEPLOY before locking a contract."
		elif _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
			text_value = "NEXT STEP: Select a mission pin or contract card."
		else:
			text_value = "NEXT STEP: Press LOCK IN CONTRACT to continue to ARMORY."
	elif _active_tab == "armory":
		if merc == null:
			text_value = "NEXT STEP: Recruit a mercenary on RECRUIT."
		elif not merc_locked:
			text_value = "NEXT STEP: Lock in your mercenary on DEPLOY."
		elif not contract_locked:
			text_value = "NEXT STEP: Lock in a contract on CONTRACTS."
		elif ready:
			text_value = "READY: Press LOCK IN & DEPLOY to load the mission."
		else:
			text_value = "NEXT STEP: Complete the readiness checklist."
	elif _active_tab == "multiplayer":
		text_value = "LAN CO-OP: Host or join, lock in, then the host starts the mission."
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
		next_parts.append("%s at Lv %d (+%d%% mission XP)" % [
			str(effect.get("name", spec_key)),
			int(requirements[spec_id]),
			int(effect.get("xp_bonus_percent", 0)),
		])
	if not next_parts.is_empty():
		summary += "\nNext unlock: " + ", ".join(next_parts)
	else:
		summary += "\nAll class specializations unlocked."
	return summary


func _equipped_names(merc: MercenaryData) -> String:
	if merc == null:
		return "(class default)"
	var names: Array[String] = []
	for item_id in merc.equipment:
		names.append(_content.get_weapon_name(str(item_id)))
	return ", ".join(names) if not names.is_empty() else "(class default)"


func _loadout_summary(merc: MercenaryData) -> String:
	if merc == null:
		return "No mercenaries available. Open Recruit to sign your first mercenary."
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_name := str(weapon.get("name", "Unknown"))
	var weapon_id := str(weapon.get("id", ""))
	var xp_floor := ProgressionRules.total_xp_for_level(merc.level)
	var xp_next := ProgressionRules.total_xp_for_level(merc.level + 1)
	var needed := maxi(1, xp_next - xp_floor)
	var into := maxi(0, merc.xp - xp_floor)
	var unlocked := ProgressionRules.get_unlocked_specializations(merc.class_type, merc.level)
	var spec_names: Array[String] = []
	for spec_id in unlocked:
		var effect := ProgressionRules.get_specialization_effect(spec_id)
		spec_names.append(str(effect.get("name", spec_id)))
	var spec_text := ", ".join(spec_names) if not spec_names.is_empty() else "none"
	var spec_bonus := ProgressionRules.specialization_xp_bonus_percent(merc.class_type, merc.level)
	return "%s  |  %s\nWeapon: %s (%s)  |  Equipped [%d/%d]: %s\nLv %d  |  HP %d/%d  |  %s  |  Era: %s  |  Origin: %s\nXP %d (%d/%d to next)  |  %s  |  Specs: %s (+%d%% XP)" % [
		merc.display_name(),
		IdentityRules.role_title(merc.class_type),
		weapon_name,
		weapon_id,
		merc.equipment.size(),
		RosterRules.get_class_capacity(merc.class_type),
		_equipped_names(merc),
		merc.level,
		merc.health,
		merc.max_health,
		merc.rarity.capitalize(),
		IdentityRules.origin_era_label(merc.origin_era),
		IdentityRules.origin_label(merc.origin),
		merc.xp,
		into,
		needed,
		merc.state.capitalize(),
		spec_text,
		spec_bonus,
	]


# ---------------------------------------------------------------------------
# Deploy page
# ---------------------------------------------------------------------------

func _build_deploy_page(page: VBoxContainer) -> void:
	var outer := VBoxContainer.new()
	outer.name = "DeployLayout"
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 8)
	page.add_child(outer)

	var body := HBoxContainer.new()
	body.name = "DeployBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	outer.add_child(body)

	var left := UITheme.make_panel("panel", 10)
	left.name = "DeployRosterPanel"
	left.custom_minimum_size = Vector2(250.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.84
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_header("Roster", "Select active", UITheme.COLOR_GOLD))
	lv.add_child(UITheme.make_label("Choose who stands on the deployment platform.", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true))
	_deploy_rows_box = VBoxContainer.new()
	_deploy_rows_box.name = "DeployRosterList"
	_deploy_rows_box.add_theme_constant_override("separation", 5)
	lv.add_child(_deploy_rows_box)

	_deploy_empty_panel = UITheme.make_panel("inset", 10)
	_deploy_empty_panel.name = "EmptyRosterPanel"
	_deploy_empty_panel.visible = false
	var empty_col := VBoxContainer.new()
	empty_col.add_theme_constant_override("separation", 6)
	_deploy_empty_panel.add_child(empty_col)
	var empty_emblem := UITheme.make_emblem(36.0, UITheme.COLOR_BRASS_PALE, 0.55)
	empty_emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	empty_col.add_child(empty_emblem)
	var empty_label := UITheme.make_label("No mercenaries on the books.\nRecruit your first mercenary to open a platform.", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	empty_label.name = "EmptyRosterLabel"
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_col.add_child(empty_label)
	var recruit_btn := UITheme.make_button("GO TO RECRUIT", "primary", Vector2(0.0, 34.0))
	recruit_btn.name = "DeployRecruitButton"
	recruit_btn.tooltip_text = "Open the Recruit tab to sign your first mercenary."
	recruit_btn.pressed.connect(_switch_tab.bind("recruit", true))
	empty_col.add_child(recruit_btn)
	lv.add_child(_deploy_empty_panel)

	var player_panel := UITheme.make_panel("alt", 8)
	player_panel.name = "PlayerProgressPanel"
	lv.add_child(player_panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 4)
	player_panel.add_child(pv)
	_player_progress_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, true)
	_player_progress_label.name = "PlayerProgressLabel"
	pv.add_child(_player_progress_label)
	_player_xp_bar = UITheme.make_progress_bar(0.0, 100.0, UITheme.COLOR_GOLD, 7.0)
	_player_xp_bar.name = "PlayerXpBar"
	pv.add_child(_player_xp_bar)
	var notes := UITheme.make_label(StoryCopy.HUB_FIELD_NOTES, UITheme.FONT_MICRO, UITheme.COLOR_DIM, true)
	notes.name = "DeployFieldNotes"
	lv.add_child(notes)

	var center := UITheme.make_panel("hero", 10)
	center.name = "DeployPlatformPanel"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_stretch_ratio = 1.34
	body.add_child(center)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	center.add_child(cv)
	cv.add_child(UITheme.make_section_header("Deployment Platform", "Drag to inspect", UITheme.COLOR_GOLD))
	_deploy_bay = PlatformBay.new()
	_deploy_bay.name = "DeployActiveBay"
	_deploy_bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(_deploy_bay)
	var bay_note := UITheme.make_label(
		"Active mercenary stands here unarmed in era field dress. Empty squad bays open LAN slots for up to 7 players (1 host + 6 clients).",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	bay_note.name = "DeployBayNote"
	cv.add_child(bay_note)

	var right := UITheme.make_panel("panel", 10)
	right.name = "DeploySquadPanel"
	right.custom_minimum_size = Vector2(300.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	rv.add_child(UITheme.make_section_header("Squad Bays", "LAN 1 host + 6 clients", UITheme.COLOR_GOLD))
	rv.add_child(UITheme.make_label("Open bays show live LAN players while connected. Click an open bay to host or join.", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true))
	var squad_grid := GridContainer.new()
	squad_grid.name = "DeploySquadGrid"
	squad_grid.columns = 2
	squad_grid.add_theme_constant_override("h_separation", 5)
	squad_grid.add_theme_constant_override("v_separation", 5)
	squad_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(squad_grid)
	_deploy_squad_bays.clear()
	for i in range(6):
		var bay := PlatformBay.new()
		bay.name = "DeploySquadBay_%d" % i
		bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bay.pressed.connect(_on_squad_bay_pressed.bind(i))
		squad_grid.add_child(bay)
		_deploy_squad_bays.append(bay)
	_deploy_squad_summary = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_deploy_squad_summary.name = "DeploySquadSummary"
	rv.add_child(_deploy_squad_summary)
	var multiplayer_btn := UITheme.make_button("HOST / JOIN MULTIPLAYER", "secondary", Vector2(0.0, 34.0))
	multiplayer_btn.name = "DeployMultiplayerButton"
	multiplayer_btn.tooltip_text = "Open the Multiplayer tab to host or join a LAN squad."
	multiplayer_btn.pressed.connect(_switch_tab.bind("multiplayer", true))
	rv.add_child(multiplayer_btn)

	var action_row := HBoxContainer.new()
	action_row.name = "DeployActionRow"
	action_row.add_theme_constant_override("separation", 10)
	outer.add_child(action_row)
	_deploy_hint = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_deploy_hint.name = "DeployHint"
	_deploy_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action_row.add_child(_deploy_hint)
	_deploy_lock_btn = UITheme.make_button("LOCK IN MERCENARY", "primary", Vector2(232.0, 44.0))
	_deploy_lock_btn.name = "DeployLockButton"
	_deploy_lock_btn.tooltip_text = "Lock in the selected mercenary and continue to Contracts."
	_deploy_lock_btn.pressed.connect(_on_lock_merc_pressed)
	action_row.add_child(_deploy_lock_btn)


func _build_deploy_merc_row(merc: MercenaryData, index: int, selected: bool) -> Button:
	var accent := IdentityRules.class_accent(merc.class_type)
	var btn := Button.new()
	btn.name = "DeployMercRow_%d" % index
	btn.custom_minimum_size = Vector2(0.0, 42.0)
	btn.clip_contents = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.tooltip_text = "Select %s as the active mercenary." % merc.display_name()
	UITheme.style_card_button(btn, selected, accent)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 3)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(col)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 5)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_row)
	var name_label := UITheme.make_label(merc.display_name(), 13, UITheme.COLOR_GOLD_BRIGHT if selected else UITheme.COLOR_TEXT, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(name_label)
	if merc.merc_uuid == GameState.selected_merc_uuid:
		var active_chip := UITheme.make_chip("ACTIVE", UITheme.COLOR_SUCCESS, false)
		active_chip.name = "CardActiveChip"
		name_row.add_child(active_chip)
	var sub := UITheme.make_label(
		"%s  |  Lv %d  |  %s  |  HP %d/%d" % [merc.class_type.capitalize(), merc.level, merc.rarity.capitalize(), merc.health, merc.max_health],
		UITheme.FONT_MICRO,
		accent if selected else UITheme.COLOR_MUTED,
		false
	)
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)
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
	_deploy_empty_panel.visible = GameState.roster.is_empty()

	if active_merc != null:
		var locked := _is_merc_locked()
		_deploy_bay.configure(
			0,
			active_merc,
			"active",
			true,
			"LOCKED IN" if locked else "ACTIVE",
			UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_GOLD,
			"",
			"",
			"",
			"Drag to rotate. Lock in to continue to Contracts." if not locked else "Mercenary locked. Continue to Contracts.",
			250.0,
			false,
			false
		)
	else:
		_deploy_bay.configure(
			0,
			null,
			"unassigned",
			false,
			"NO MERC",
			UITheme.COLOR_DANGER,
			"NO MERCENARY",
			"Recruit to open a platform",
			"Roster is empty",
			"",
			250.0,
			false,
			false,
			"NO MERCENARY",
			"Open Recruit to sign your first mercenary before locking in."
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
			bay.configure(
				i + 1,
				null,
				"remote",
				false,
				"HOST" if is_host else ("LOCKED" if locked else "WAITING"),
				UITheme.COLOR_GOLD if is_host else (UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING),
				str(player.get("name", "Player")),
				"LAN squad player",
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
				i + 1,
				null,
				"open",
				false,
				"OPEN",
				UITheme.COLOR_DIM,
				"OPEN SLOT",
				"Click to host / join",
				"",
				"",
				0.0,
				true,
				true,
				"",
				""
			)
		bay.set_page_active(_active_tab == "deploy")
	if connected:
		var count := list.size()
		_deploy_squad_summary.text = "LAN session active: %d / 7 players. Open bays stay available while connected." % count
	else:
		_deploy_squad_summary.text = "No LAN session. Host or join to fill open squad bays (up to 7 players)."


func refresh_deploy_controls() -> void:
	if _deploy_lock_btn == null:
		return
	var merc := _selected_merc()
	var locked := _is_merc_locked()
	if merc == null:
		_deploy_lock_btn.disabled = true
		_deploy_lock_btn.text = "LOCK IN MERCENARY"
		_deploy_lock_btn.tooltip_text = "Recruit a mercenary on the Recruit tab first."
		_deploy_hint.text = "No mercenary available. Open RECRUIT to sign an operative before deploying."
	elif locked:
		_deploy_lock_btn.disabled = false
		_deploy_lock_btn.text = "LOCKED IN - CONTINUE"
		_deploy_lock_btn.tooltip_text = "Continue with %s locked in to Contracts." % merc.display_name()
		_deploy_hint.text = "Locked in: %s (%s). Continue to CONTRACTS to pick a contract." % [merc.display_name(), _merc_role_label(merc)]
	else:
		_deploy_lock_btn.disabled = false
		_deploy_lock_btn.text = "LOCK IN MERCENARY"
		_deploy_lock_btn.tooltip_text = "Lock in %s and continue to Contracts." % merc.display_name()
		_deploy_hint.text = "Selected: %s (%s). Lock in to continue to CONTRACTS." % [merc.display_name(), _merc_role_label(merc)]


func _merc_role_label(merc: MercenaryData) -> String:
	return IdentityRules.role_title(merc.class_type)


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
		_deploy_hint.text = "Recruit a mercenary on RECRUIT first."
		return
	_locked_merc_uuid = merc.merc_uuid
	if _locked_contract_id != "":
		var contract_ok := _is_contract_locked()
		if not contract_ok:
			_locked_contract_id = ""
	_deploy_hint.text = "Locked in %s. Choose Contracts to continue." % merc.display_name()
	_switch_tab("contracts", true)


# ---------------------------------------------------------------------------
# Mercenaries page
# ---------------------------------------------------------------------------

func _build_mercenaries_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "MercenariesBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	page.add_child(body)

	var left := UITheme.make_panel("panel", 10)
	left.name = "MercLineupPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.4
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_header("Mercenary Lineup", "Roster cap 3 · click a bay", UITheme.COLOR_GOLD))
	var bay_row := HBoxContainer.new()
	bay_row.name = "MercBayRow"
	bay_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bay_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bay_row.add_theme_constant_override("separation", 8)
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
	var depth_note := UITheme.make_label(
		"EARLY BUILD DEPTH: mercenary files expose class, level, rarity, origin, era look and class loadout only. Appearance presets persist locally; skill trees, equipment economy and ability selection are not implemented yet.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	depth_note.name = "MercDepthNote"
	lv.add_child(depth_note)

	var right := UITheme.make_panel("hero", 10)
	right.name = "MercDetailPanel"
	right.custom_minimum_size = Vector2(390.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	right.add_child(rv)
	rv.add_child(UITheme.make_section_header("Operative File", "Inspect & customize", UITheme.COLOR_GOLD))
	_merc_detail_name = UITheme.make_label("NO MERCENARY", 18, UITheme.COLOR_GOLD_BRIGHT, false)
	_merc_detail_name.name = "MercDetailName"
	_merc_detail_name.clip_text = true
	_merc_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rv.add_child(_merc_detail_name)
	_merc_chips_box = HBoxContainer.new()
	_merc_chips_box.name = "MercDetailChips"
	_merc_chips_box.add_theme_constant_override("separation", 5)
	rv.add_child(_merc_chips_box)
	_merc_detail_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_merc_detail_label.name = "MercDetailLabel"
	rv.add_child(_merc_detail_label)
	_merc_appearance = _build_appearance_controls(rv, "Merc", _on_merc_customize)
	_merc_custom_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_merc_custom_feedback.name = "MercCustomizeFeedback"
	_merc_custom_feedback.custom_minimum_size = Vector2(0.0, 14.0)
	rv.add_child(_merc_custom_feedback)
	_merc_active_btn = UITheme.make_button("MAKE ACTIVE", "primary", Vector2(0.0, 38.0))
	_merc_active_btn.name = "MakeActiveButton"
	_merc_active_btn.tooltip_text = "Set this mercenary as the active operative on Deploy and Armory."
	_merc_active_btn.pressed.connect(_on_make_active_pressed)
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
				"Drag to inspect. Click to open the operative file." if is_selected else "Click to inspect.",
				168.0,
				false,
				false
			)
		else:
			bay.configure(
				i,
				null,
				"open",
				false,
				"OPEN",
				UITheme.COLOR_DIM,
				"OPEN ROSTER SLOT",
				"Recruit to fill",
				"Roster %d / 3" % GameState.roster.size(),
				"",
				168.0,
				false,
				true,
				"OPEN ROSTER SLOT",
				"Recruit a mercenary to fill this roster bay."
			)
		bay.set_page_active(_active_tab == "mercenaries")
	_refresh_merc_detail(inspected)


func _refresh_merc_detail(merc: MercenaryData) -> void:
	for child in _merc_chips_box.get_children():
		_merc_chips_box.remove_child(child)
		child.queue_free()
	if merc == null:
		_merc_detail_name.text = "NO MERCENARY"
		_merc_detail_label.text = "No mercenaries on the books.\nOpen the Recruit tab to sign your first operative."
		_merc_active_btn.disabled = true
		_merc_active_btn.text = "NO MERCENARY"
		_sync_appearance_controls(_merc_appearance, "Merc", _on_merc_customize, null)
		return
	_merc_detail_name.text = merc.display_name()
	var accent := IdentityRules.class_accent(merc.class_type)
	var class_chip := UITheme.make_chip(merc.class_type.to_upper(), accent)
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
	_merc_detail_label.text = "%s  |  %s  |  Lv %d  |  HP %d/%d\nRarity: %s  |  XP %d/%d to next  |  Status: %s (permadeath, no regen)\nEra: %s  |  Origin: %s\nBackground: %s\nLook: %s\nWeapon: %s  |  Equipped [%d/%d]: %s\n%s" % [
		IdentityRules.role_title(merc.class_type),
		merc.class_type.capitalize(),
		merc.level,
		merc.health,
		merc.max_health,
		merc.rarity.capitalize(),
		into,
		needed,
		merc.state.capitalize(),
		IdentityRules.origin_era_label(merc.origin_era),
		IdentityRules.origin_label(merc.origin),
		merc.background,
		IdentityRules.appearance_summary(merc),
		str(_content.get_weapon_for_class(merc.class_type).get("name", "Class weapon")),
		merc.equipment.size(),
		RosterRules.get_class_capacity(merc.class_type),
		_equipped_names(merc),
		_specialization_summary(merc),
	]
	_sync_appearance_controls(_merc_appearance, "Merc", _on_merc_customize, merc)
	var is_active := merc.merc_uuid == GameState.selected_merc_uuid
	if is_active:
		_merc_active_btn.text = "ACTIVE MERCENARY"
		_merc_active_btn.disabled = true
		_merc_active_btn.tooltip_text = "This mercenary is already the active operative."
	else:
		_merc_active_btn.text = "MAKE ACTIVE"
		_merc_active_btn.disabled = false
		_merc_active_btn.tooltip_text = "Set %s as the active mercenary." % merc.display_name()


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
		_merc_custom_feedback.text = "Active mercenary set to %s. Lock in again on Deploy." % merc.display_name()
	_refresh_after_state_change()


func _on_merc_customize(field: String, value: String) -> void:
	var merc := _inspected_merc()
	if merc == null:
		return
	if GameState.customize_merc_appearance(merc.merc_uuid, field, value):
		_merc_custom_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
		_merc_custom_feedback.text = "Appearance updated and saved for %s." % merc.display_name()
	else:
		_merc_custom_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_merc_custom_feedback.text = "Could not apply that appearance option."
	_refresh_mercenaries()


# ---------------------------------------------------------------------------
# Recruit page
# ---------------------------------------------------------------------------

func _build_recruit_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "RecruitBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	page.add_child(body)

	var left := UITheme.make_panel("panel", 10)
	left.name = "RecruitCandidatesPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.45
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_header("Recruit Candidates", "Pick 1 of 3 · roster max 3", UITheme.COLOR_GOLD))
	var bay_row := HBoxContainer.new()
	bay_row.name = "RecruitBayRow"
	bay_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bay_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bay_row.add_theme_constant_override("separation", 8)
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
	var hint := UITheme.make_label(
		"Three candidates are posted at a time. Click a platform to inspect, then sign only that candidate. Refreshing re-rolls all three for free; there is no signing fee in this early build.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	hint.name = "RecruitHint"
	lv.add_child(hint)

	var right := UITheme.make_panel("hero", 10)
	right.name = "RecruitDetailPanel"
	right.custom_minimum_size = Vector2(360.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.95
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	rv.add_child(UITheme.make_section_header("Candidate File", "Signing & roster", UITheme.COLOR_GOLD))
	_recruit_detail_name = UITheme.make_label("NO CANDIDATE", 18, UITheme.COLOR_GOLD_BRIGHT, false)
	_recruit_detail_name.name = "RecruitDetailName"
	_recruit_detail_name.clip_text = true
	_recruit_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rv.add_child(_recruit_detail_name)
	_recruit_chips_box = HBoxContainer.new()
	_recruit_chips_box.name = "RecruitDetailChips"
	_recruit_chips_box.add_theme_constant_override("separation", 5)
	rv.add_child(_recruit_chips_box)
	_recruit_detail_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_recruit_detail_label.name = "RecruitDetailLabel"
	rv.add_child(_recruit_detail_label)
	_recruit_note = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_recruit_note.name = "RecruitRosterNote"
	rv.add_child(_recruit_note)
	_recruit_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_recruit_feedback.name = "RecruitFeedback"
	_recruit_feedback.custom_minimum_size = Vector2(0.0, 14.0)
	rv.add_child(_recruit_feedback)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)
	_recruit_refresh_btn = UITheme.make_button("REFRESH RECRUITS", "secondary", Vector2(0.0, 36.0))
	_recruit_refresh_btn.name = "RefreshRecruitsButton"
	_recruit_refresh_btn.tooltip_text = "Roll three fresh recruit candidates. Free; no reroll economy in this build."
	_recruit_refresh_btn.pressed.connect(_on_refresh_recruits_pressed)
	rv.add_child(_recruit_refresh_btn)
	_recruit_sign_btn = UITheme.make_button("SIGN RECRUIT", "primary", Vector2(0.0, 44.0))
	_recruit_sign_btn.name = "SignRecruitButton"
	_recruit_sign_btn.tooltip_text = "Sign only the selected candidate to your roster (max 3)."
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
				"SELECTED" if selected else "AVAILABLE",
				UITheme.COLOR_GOLD if selected else UITheme.COLOR_INFO,
				"",
				"",
				"",
				"Click to inspect. Drag to rotate." if selected else "Click to select this recruit.",
				190.0,
				false,
				false
			)
		else:
			bay.configure(
				i,
				null,
				"open",
				false,
				"EMPTY",
				UITheme.COLOR_DIM,
				"NO CANDIDATE",
				"Refresh recruits",
				"",
				"",
				190.0,
				false,
				true,
				"NO CANDIDATE",
				"Press Refresh Recruits to post new candidates."
			)
		bay.set_page_active(_active_tab == "recruit")
	for child in _recruit_chips_box.get_children():
		_recruit_chips_box.remove_child(child)
		child.queue_free()
	var roster_count := GameState.roster.size()
	if roster_count >= 3:
		_recruit_note.text = "Roster full: %d / 3. Permadeath frees a slot; deploy survivors from the Armory." % roster_count
	else:
		_recruit_note.text = "Roster: %d / 3. Refresh candidates: free. Signing fee: none (no requisition economy in this build)." % roster_count
	var selected_cand: MercenaryData = null
	if _selected_recruit_index >= 0 and _selected_recruit_index < candidates.size():
		selected_cand = candidates[_selected_recruit_index]
	if selected_cand == null:
		_recruit_detail_name.text = "NO CANDIDATE"
		_recruit_detail_label.text = "No recruit candidates are posted. Press Refresh Recruits."
		_recruit_sign_btn.disabled = true
		_recruit_sign_btn.text = "SIGN RECRUIT"
		_recruit_sign_btn.tooltip_text = "Refresh recruits first."
		return
	_recruit_detail_name.text = selected_cand.display_name()
	var accent := IdentityRules.class_accent(selected_cand.class_type)
	var class_chip := UITheme.make_chip(selected_cand.class_type.to_upper(), accent)
	class_chip.name = "RecruitChipClass"
	_recruit_chips_box.add_child(class_chip)
	var rarity_chip := UITheme.make_chip(selected_cand.rarity.to_upper(), UITheme.rarity_color(selected_cand.rarity))
	rarity_chip.name = "RecruitChipRarity"
	_recruit_chips_box.add_child(rarity_chip)
	var era_chip := UITheme.make_chip(IdentityRules.origin_era_label(selected_cand.origin_era).to_upper(), UITheme.COLOR_BRASS_PALE)
	era_chip.name = "RecruitChipEra"
	_recruit_chips_box.add_child(era_chip)
	var weapon := _content.get_weapon_for_class(selected_cand.class_type)
	var weapon_name := str(weapon.get("name", "Class weapon"))
	var weapon_id := str(weapon.get("id", ""))
	_recruit_detail_label.text = "Callsign: \"%s\"  |  Class: %s\nRole: %s  |  Rarity: %s  |  Level %d\nOrigin era: %s\nOrigin: %s - %s\nLook: %s\nClass weapon: %s (%s)\nDMG %s-%s  |  Rng %s  |  RoF %ss  |  Mag %s  |  Gear slots %d\nSigning fee: none (early build - no requisition economy)." % [
		selected_cand.callsign,
		selected_cand.class_type.capitalize(),
		IdentityRules.role_title(selected_cand.class_type),
		selected_cand.rarity.capitalize(),
		selected_cand.level,
		IdentityRules.origin_era_label(selected_cand.origin_era),
		IdentityRules.origin_label(selected_cand.origin),
		selected_cand.background,
		IdentityRules.appearance_summary(selected_cand),
		weapon_name,
		weapon_id,
		str(weapon.get("damage_min", "?")),
		str(weapon.get("damage_max", "?")),
		str(weapon.get("range", "?")),
		str(weapon.get("fire_rate", "?")),
		str(weapon.get("magazine_size", "?")),
		RosterRules.get_class_capacity(selected_cand.class_type),
	]
	if roster_count >= 3:
		_recruit_sign_btn.disabled = true
		_recruit_sign_btn.text = "ROSTER FULL (3 / 3)"
		_recruit_sign_btn.tooltip_text = "Roster is full. Mercenaries are permanent; deploy from the Armory or lose one in the field to open a slot."
	else:
		_recruit_sign_btn.disabled = false
		_recruit_sign_btn.text = "SIGN RECRUIT"
		_recruit_sign_btn.tooltip_text = "Sign %s (%s) to your roster." % [selected_cand.display_name(), IdentityRules.role_title(selected_cand.class_type)]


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
	_set_recruit_feedback("Recruits refreshed. Three new candidates posted.", UITheme.COLOR_SUCCESS)
	_refresh_after_state_change()


func _on_sign_recruit_pressed() -> void:
	if GameState.roster.size() >= 3:
		_set_recruit_feedback("Roster full (3 / 3). Deploy your squad; permadeath frees a slot.", UITheme.COLOR_WARNING)
		_refresh_recruit()
		return
	var signed := GameState.recruit_candidate(_selected_recruit_index)
	if signed == null:
		_set_recruit_feedback("Roster full or candidate unavailable.", UITheme.COLOR_WARNING)
		_refresh_recruit()
		return
	_locked_merc_uuid = ""
	_locked_contract_id = ""
	if GameState.recruit_candidates.size() < GameState.RECRUIT_CANDIDATE_COUNT:
		GameState.ensure_recruit_candidates()
	_selected_recruit_index = 0
	var suffix := "New candidates posted."
	if GameState.roster.size() >= 3:
		suffix = "Roster full (3 / 3). New candidates posted; sign is disabled."
	_set_recruit_feedback("Signed %s (%s). Roster %d / 3. %s" % [
		signed.display_name(),
		IdentityRules.role_title(signed.class_type),
		GameState.roster.size(),
		suffix,
	], UITheme.COLOR_SUCCESS)
	_refresh_after_state_change()


# ---------------------------------------------------------------------------
# Contracts page
# ---------------------------------------------------------------------------

func _build_contracts_page(page: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.name = "ContractsBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	page.add_child(body)

	var left := VBoxContainer.new()
	left.name = "ContractsMapColumn"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.5
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var map_panel := UITheme.make_panel("hero", 10)
	map_panel.name = "ContractsMapPanel"
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(map_panel)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 5)
	map_panel.add_child(mv)
	mv.add_child(UITheme.make_section_header("Cotentin Operations Map", "Normandy · June 1944", UITheme.COLOR_GOLD))
	_contract_map = TacticalMap.new()
	_contract_map.name = "TacticalMap"
	_contract_map.custom_minimum_size = Vector2(0.0, 256.0)
	_contract_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_contract_map.pin_hovered.connect(_on_map_pin_hovered)
	_contract_map.pin_selected.connect(_on_map_pin_selected)
	mv.add_child(_contract_map)
	var legend := HBoxContainer.new()
	legend.name = "MapLegend"
	legend.add_theme_constant_override("separation", 6)
	mv.add_child(legend)
	legend.add_child(UITheme.make_status_dot(UITheme.COLOR_GOLD, 7.0))
	legend.add_child(UITheme.make_label("OFFERED CONTRACT PIN", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false))
	legend.add_child(UITheme.make_status_dot(UITheme.COLOR_DIM, 6.0))
	legend.add_child(UITheme.make_label("HISTORICAL POI", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false))
	var legend_spacer := Control.new()
	legend_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.add_child(legend_spacer)
	legend.add_child(UITheme.make_label("CLICK PIN OR CARD · ARROW KEYS ON MAP", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false))
	_contract_cards_box = HBoxContainer.new()
	_contract_cards_box.name = "ContractCards"
	_contract_cards_box.add_theme_constant_override("separation", 6)
	_contract_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_contract_cards_box)

	var right := UITheme.make_panel("hero", 10)
	right.name = "ContractBriefPanel"
	right.custom_minimum_size = Vector2(360.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right.add_child(rv)
	rv.add_child(UITheme.make_section_header("Contract Brief", "Reveal & lock in", UITheme.COLOR_GOLD))
	_contracts_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_contracts_status.name = "ContractStatus"
	rv.add_child(_contracts_status)
	_contract_detail_panel = UITheme.make_panel("alt", 10)
	_contract_detail_panel.name = "BriefDetailPanel"
	_contract_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(_contract_detail_panel)
	_contract_detail_label = UITheme.make_label("Select a contract to see mission setting and objectives.", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_contract_detail_label.name = "ContractDetailLabel"
	_contract_detail_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_contract_detail_panel.add_child(_contract_detail_label)
	_contract_lock_hint = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, true)
	_contract_lock_hint.name = "ContractLockHint"
	rv.add_child(_contract_lock_hint)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)
	_refresh_contracts_btn = UITheme.make_button("REFRESH CONTRACTS", "secondary", Vector2(0.0, 36.0))
	_refresh_contracts_btn.name = "RefreshContractsButton"
	_refresh_contracts_btn.tooltip_text = "Roll a fresh set of 2-3 company contracts bound to distinct missions."
	_refresh_contracts_btn.pressed.connect(_on_refresh_contracts_pressed)
	rv.add_child(_refresh_contracts_btn)
	_contract_lock_btn = UITheme.make_button("LOCK IN CONTRACT", "primary", Vector2(0.0, 44.0))
	_contract_lock_btn.name = "ContractLockButton"
	_contract_lock_btn.tooltip_text = "Reveal and lock the selected contract, then continue to the Armory."
	_contract_lock_btn.pressed.connect(_on_lock_contract_pressed)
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


func _contract_card_text(index: int) -> String:
	var c := _contracts[index]
	var mission := _mission_for_contract(c)
	var mission_name := str(mission.get("name", "Mission"))
	var marker := ""
	if _locked_contract_id != "" and _locked_contract_id == c.id:
		marker = "  [LOCKED]"
	elif index == _selected_contract_index:
		marker = "  [SELECTED]"
	return "CONTRACT %02d%s\n%s\nRISK %s  ·  REWARD %s" % [
		index + 1,
		marker,
		mission_name,
		ContractRules.risk_label(c),
		ContractRules.reward_label(c),
	]


func _rebuild_contract_cards() -> void:
	if _contract_cards_box == null:
		return
	for child in _contract_cards_box.get_children():
		_contract_cards_box.remove_child(child)
		child.queue_free()
	for i in range(_contracts.size()):
		var c := _contracts[i]
		var btn := Button.new()
		btn.name = "ContractCard_%d" % i
		btn.custom_minimum_size = Vector2(0.0, 58.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_contents = true
		btn.focus_mode = Control.FOCUS_ALL
		btn.tooltip_text = "Reveal and select this contract."
		btn.text = _contract_card_text(i)
		var accent := UITheme.COLOR_DANGER if (not c.difficulty_hidden and c.is_hard) else UITheme.COLOR_GOLD
		if _locked_contract_id != "" and _locked_contract_id == c.id:
			accent = UITheme.COLOR_SUCCESS
		UITheme.style_card_button(btn, i == _selected_contract_index, accent)
		btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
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
		var pin := StrategicMapRules.pin_for_mission(mission_id, mission)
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
		_contracts_status.text = "No contracts available. Press Refresh Contracts."
	else:
		_contracts_status.text = "%d contract%s offered. Select a map pin or card to reveal risk & reward; press LOCK IN CONTRACT to continue." % [
			_contracts.size(),
			"" if _contracts.size() == 1 else "s",
		]
	if _selected_contract_index < 0 or _selected_contract_index >= _contracts.size():
		_contract_detail_label.text = "Select a contract pin or card to see mission setting, objectives and enemy forces."
		UITheme.restyle_panel(_contract_detail_panel, "alt", 10)
		return
	var c := _contracts[_selected_contract_index]
	var mission := _mission_for_contract(c)
	var mission_name := str(mission.get("name", "Mission"))
	var setting := _setting_for_contract(c, mission)
	var date_text := StrategicMapRules.historical_date()
	var weather_text := StrategicMapRules.weather_label(str(mission.get("weather", "")))
	var time_text := StrategicMapRules.time_label(str(mission.get("time_of_day", "")))
	var objectives := "  ".join(_mission_objectives(mission))
	var enemy_summary := _content.describe_enemy_composition(mission.get("enemy_ids", []))
	if enemy_summary == "":
		enemy_summary = "Unknown"
	var merc := _selected_merc()
	var merc_line := "No mercenary recruited."
	if merc != null:
		merc_line = "%s (%s)  [%s]" % [
			merc.display_name(),
			IdentityRules.role_title(merc.class_type),
			"LOCKED IN" if _is_merc_locked() else "NOT LOCKED",
		]
	_contract_detail_label.text = "Mission: %s (%s)\nLocation: %s\nDate: %s  |  Weather: %s (%s)\nContract: %s  |  Risk: %s  |  Reward: %s\nObjectives: %s\nEnemy forces: %s\nActive merc: %s" % [
		mission_name,
		c.era.to_upper(),
		setting,
		date_text,
		weather_text,
		time_text,
		c.id,
		ContractRules.risk_label(c),
		ContractRules.reward_label(c),
		objectives,
		enemy_summary,
		merc_line,
	]
	var accent := UITheme.COLOR_DANGER if (not c.difficulty_hidden and c.is_hard) else UITheme.COLOR_BRASS_PALE
	if _locked_contract_id != "" and _locked_contract_id == c.id:
		accent = UITheme.COLOR_SUCCESS
	UITheme.restyle_panel(_contract_detail_panel, "alt", 10, accent)


func _update_contract_controls() -> void:
	if _contract_lock_btn == null:
		return
	var has_selection := _selected_contract_index >= 0 and _selected_contract_index < _contracts.size()
	var merc_locked := _is_merc_locked()
	var locked_here := has_selection and _locked_contract_id != "" and _locked_contract_id == _contracts[_selected_contract_index].id
	_contract_lock_btn.disabled = not has_selection or not merc_locked
	if not merc_locked:
		_contract_lock_btn.tooltip_text = "Lock in a mercenary on Deploy before locking a contract."
		_contract_lock_hint.text = "Lock in a mercenary on the DEPLOY tab first, then choose and lock a contract here."
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	elif not has_selection:
		_contract_lock_btn.tooltip_text = "Select a contract pin or card first."
		_contract_lock_hint.text = "Select a contract pin or card to reveal its risk and reward."
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
	elif locked_here:
		_contract_lock_btn.tooltip_text = "Contract locked. Continue to the Armory."
		_contract_lock_hint.text = "Contract locked: %s. Continue to ARMORY to fit gear and deploy." % _contracts[_selected_contract_index].id
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	else:
		_contract_lock_btn.tooltip_text = "Lock in and continue to Armory."
		_contract_lock_hint.text = "Selected contract is revealed. Press LOCK IN CONTRACT to continue to ARMORY."
		UITheme.set_label_color(_contract_lock_hint, UITheme.accessibility_text_color(UITheme.COLOR_GOLD))


func _on_map_pin_hovered(contract_index: int, mission_id: String) -> void:
	if _contract_map == null:
		return
	if contract_index >= 0 and contract_index < _contracts.size():
		var c := _contracts[contract_index]
		var mission := _mission_for_contract(c)
		_contract_map.tooltip_text = "%s · %s (click to reveal & select)" % [
			str(mission.get("name", "Mission")),
			str(mission.get("setting", "")),
		]
	elif mission_id != "":
		_contract_map.tooltip_text = "Historical location without an active contract in this offering."
	else:
		_contract_map.tooltip_text = "Click a numbered contract pin to select it."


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
	body.add_theme_constant_override("separation", 10)
	page.add_child(body)

	var left := UITheme.make_panel("panel", 10)
	left.name = "ArmoryMercPanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.18
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	lv.add_child(UITheme.make_section_header("Mercenary & Platform", "Select active", UITheme.COLOR_GOLD))
	_armory_roster_box = VBoxContainer.new()
	_armory_roster_box.name = "RosterBox"
	_armory_roster_box.add_theme_constant_override("separation", 4)
	lv.add_child(_armory_roster_box)
	_armory_bay = PlatformBay.new()
	_armory_bay.name = "ArmoryBay"
	_armory_bay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armory_bay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_armory_bay)
	_armory_loadout_label = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_armory_loadout_label.name = "LoadoutLabel"
	lv.add_child(_armory_loadout_label)

	var mid := UITheme.make_panel("panel", 10)
	mid.name = "ArmoryKitPanel"
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_stretch_ratio = 1.14
	body.add_child(mid)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 5)
	mid.add_child(mv)
	mv.add_child(UITheme.make_section_header("Kit & Appearance", "Era gear & look", UITheme.COLOR_GOLD))
	_armory_weapon_label = UITheme.make_label("Class weapon: -", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, true)
	_armory_weapon_label.name = "ArmoryWeaponLabel"
	mv.add_child(_armory_weapon_label)
	var gear_row := HBoxContainer.new()
	gear_row.name = "GearActions"
	gear_row.add_theme_constant_override("separation", 6)
	mv.add_child(gear_row)
	_armory_equip_btn = UITheme.make_button("EQUIP CLASS WEAPON", "secondary", Vector2(0.0, 36.0))
	_armory_equip_btn.name = "EquipButton"
	_armory_equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armory_equip_btn.tooltip_text = "Add the class weapon to the active mercenary's kit."
	_armory_equip_btn.pressed.connect(_equip_selected)
	gear_row.add_child(_armory_equip_btn)
	_armory_unequip_btn = UITheme.make_button("UNEQUIP ALL", "ghost", Vector2(0.0, 36.0))
	_armory_unequip_btn.name = "UnequipButton"
	_armory_unequip_btn.tooltip_text = "Clear all equipped gear for the active mercenary."
	_armory_unequip_btn.pressed.connect(_unequip_selected)
	gear_row.add_child(_armory_unequip_btn)
	_armory_loadout_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_armory_loadout_feedback.name = "LoadoutFeedback"
	_armory_loadout_feedback.custom_minimum_size = Vector2(0.0, 14.0)
	mv.add_child(_armory_loadout_feedback)
	mv.add_child(UITheme.make_divider())
	_armory_appearance = _build_appearance_controls(mv, "Armory", _on_armory_customize)
	_armory_appearance_summary = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, true)
	_armory_appearance_summary.name = "ArmoryAppearanceSummary"
	mv.add_child(_armory_appearance_summary)
	_armory_appearance_feedback = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_SUCCESS, true)
	_armory_appearance_feedback.name = "ArmoryAppearanceFeedback"
	_armory_appearance_feedback.custom_minimum_size = Vector2(0.0, 14.0)
	mv.add_child(_armory_appearance_feedback)

	var right := UITheme.make_panel("hero", 10)
	right.name = "ArmoryBriefPanel"
	right.custom_minimum_size = Vector2(330.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.96
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 5)
	right.add_child(rv)
	rv.add_child(UITheme.make_section_header("Deployment Brief", "Readiness & contract", UITheme.COLOR_GOLD))
	_armory_status = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_armory_status.name = "ContractStatus"
	rv.add_child(_armory_status)
	_armory_readiness_chip = UITheme.make_chip("NOT READY", UITheme.COLOR_WARNING)
	_armory_readiness_chip.name = "ReadinessChip"
	_armory_readiness_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rv.add_child(_armory_readiness_chip)
	_armory_contract_panel = UITheme.make_panel("alt", 9)
	_armory_contract_panel.name = "ArmoryContractPanel"
	rv.add_child(_armory_contract_panel)
	_armory_contract_detail = UITheme.make_label("No contract locked in.", UITheme.FONT_MICRO, UITheme.COLOR_TEXT, true)
	_armory_contract_detail.name = "ContractDetailLabel"
	_armory_contract_panel.add_child(_armory_contract_detail)
	_armory_check_panel = UITheme.make_panel("inset", 9)
	_armory_check_panel.name = "DeployCheckPanel"
	rv.add_child(_armory_check_panel)
	_armory_checklist = UITheme.make_label("", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
	_armory_checklist.name = "DeployChecklist"
	_armory_check_panel.add_child(_armory_checklist)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)
	_armory_deploy_btn = UITheme.make_button("LOCK IN & DEPLOY", "primary", Vector2(0.0, 46.0))
	_armory_deploy_btn.name = "DeployButton"
	_armory_deploy_btn.tooltip_text = "Validate the locked mercenary and contract, then load mission resources."
	_armory_deploy_btn.pressed.connect(_deploy_selected)
	rv.add_child(_armory_deploy_btn)
	var deploy_hint := UITheme.make_label(
		"Loading screen prepares assets before the briefing. Failed or aborted contracts can cost mercenaries permanently.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	deploy_hint.name = "ArmoryDeployHint"
	rv.add_child(deploy_hint)


func _refresh_armory() -> void:
	if _armory_deploy_btn == null:
		return
	for child in _armory_roster_box.get_children():
		_armory_roster_box.remove_child(child)
		child.queue_free()
	var active_merc := _selected_merc()
	var selected_index := -1
	for i in range(GameState.roster.size()):
		if active_merc != null and GameState.roster[i].merc_uuid == active_merc.merc_uuid:
			selected_index = i
			break
	if GameState.roster.is_empty():
		var empty_label := UITheme.make_label("No mercenaries yet. Open the Recruit tab to sign one.", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, true)
		empty_label.name = "EmptyRosterHint"
		_armory_roster_box.add_child(empty_label)
	else:
		for i in range(GameState.roster.size()):
			var merc := GameState.roster[i]
			var btn := Button.new()
			btn.name = "MercRow_%d" % i
			btn.custom_minimum_size = Vector2(0.0, 31.0)
			btn.clip_contents = true
			btn.focus_mode = Control.FOCUS_ALL
			btn.tooltip_text = "Set %s as the active mercenary." % merc.display_name()
			var is_selected := i == selected_index
			UITheme.style_card_button(btn, is_selected, IdentityRules.class_accent(merc.class_type))
			btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
			btn.text = "%s%s  ·  %s  Lv %d" % [
				merc.display_name(),
				"  [ACTIVE]" if merc.merc_uuid == GameState.selected_merc_uuid else "",
				merc.class_type.capitalize(),
				merc.level,
			]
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
			"LOCKED IN" if locked else "ACTIVE",
			UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_GOLD,
			"",
			"",
			"",
			"",
			122.0,
			false,
			false
		)
	else:
		_armory_bay.configure(
			0,
			null,
			"unassigned",
			false,
			"NO MERC",
			UITheme.COLOR_DANGER,
			"NO MERCENARY",
			"Recruit to fit gear",
			"",
			"",
			122.0,
			false,
			false,
			"NO MERCENARY",
			"Open Recruit to sign a mercenary."
		)
	_armory_bay.set_page_active(_active_tab == "armory")
	_armory_equip_btn.disabled = active_merc == null
	_armory_unequip_btn.disabled = active_merc == null
	if active_merc != null:
		var weapon := _content.get_weapon_for_class(active_merc.class_type)
		_armory_weapon_label.text = "Class weapon: %s (%s)  |  Gear slots: %d / %d" % [
			str(weapon.get("name", "Unknown")),
			str(weapon.get("id", "")),
			active_merc.equipment.size(),
			RosterRules.get_class_capacity(active_merc.class_type),
		]
		_armory_loadout_label.text = _loadout_summary(active_merc)
		_armory_appearance_summary.text = "Look: %s" % IdentityRules.appearance_summary(active_merc)
	else:
		_armory_weapon_label.text = "Class weapon: -  |  Gear slots: -"
		_armory_loadout_label.text = "No mercenaries available. Open Recruit to sign your first mercenary."
		_armory_appearance_summary.text = "No mercenary selected."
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
	_armory_loadout_feedback.text = "Active mercenary set to %s." % merc.display_name()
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
			_armory_contract_detail.text = "Selected on Contracts but not locked in:\n%s (%s)\nOpen CONTRACTS and press LOCK IN CONTRACT." % [
				str(pending_mission.get("name", "Mission")),
				str(pending.id),
			]
			UITheme.restyle_panel(_armory_contract_panel, "alt", 9, UITheme.COLOR_WARNING)
		else:
			_armory_contract_detail.text = "No contract locked in.\nOpen CONTRACTS to choose a mission and lock it in."
			UITheme.restyle_panel(_armory_contract_panel, "alt", 9)
		return
	var mission := _mission_for_contract(contract)
	var setting := _setting_for_contract(contract, mission)
	var objectives := "  ".join(_mission_objectives(mission))
	var enemy_summary := _content.describe_enemy_composition(mission.get("enemy_ids", []))
	if enemy_summary == "":
		enemy_summary = "Unknown"
	_armory_contract_detail.text = "Mission: %s\nLocation: %s\nContract: %s  |  Risk: %s  |  Reward: %s\nObjectives: %s\nEnemy forces: %s" % [
		str(mission.get("name", "Mission")),
		setting,
		contract.id,
		ContractRules.risk_label(contract),
		ContractRules.reward_label(contract),
		objectives,
		enemy_summary,
	]
	var accent := UITheme.COLOR_DANGER if (not contract.difficulty_hidden and contract.is_hard) else UITheme.COLOR_SUCCESS
	UITheme.restyle_panel(_armory_contract_panel, "alt", 9, accent)


func _update_armory_checklist() -> void:
	if _armory_checklist == null:
		return
	var merc := _selected_merc()
	var merc_locked := _is_merc_locked()
	var contract_locked := _is_contract_locked()
	var contract: ContractData = GameState.active_contract if contract_locked else null
	var lines: Array[String] = []
	lines.append("DEPLOYMENT CHECK")
	if merc == null:
		lines.append("[--] Active merc: recruit on the Recruit tab")
		lines.append("[--] Gear slots: none")
		lines.append("[--] Appearance: none")
	else:
		if merc_locked:
			lines.append("[OK] Mercenary locked: %s (%s)" % [merc.display_name(), merc.class_type.capitalize()])
		else:
			lines.append("[--] Mercenary not locked: lock in on Deploy")
		lines.append("[%s] Gear slots: %d / %d  |  Kit: %s" % [
			"OK" if merc.equipment.size() > 0 else "--",
			merc.equipment.size(),
			RosterRules.get_class_capacity(merc.class_type),
			_equipped_names(merc),
		])
		lines.append("[OK] Look: %s uniform / %s / %s" % [
			merc.uniform_palette.capitalize(),
			IdentityRules.helmet_label(merc.helmet_variant),
			IdentityRules.gear_label(merc.gear_variant),
		])
	if contract != null:
		var mission := _mission_for_contract(contract)
		lines.append("[OK] Contract locked: %s (%s)" % [str(mission.get("name", "Mission")), contract.id])
		lines.append("[OK] Risk: %s  |  Reward: %s" % [ContractRules.risk_label(contract), ContractRules.reward_label(contract)])
	elif GameState.active_contract != null:
		lines.append("[--] Contract selected but not locked: open CONTRACTS to lock in")
		lines.append("[--] Risk / reward: reveal by locking contract")
	else:
		lines.append("[--] Contract: none locked - open CONTRACTS")
		lines.append("[--] Risk / reward: unknown")
	lines.append("[OK] Permadeath: permanent; no field regen")
	_armory_checklist.text = "\n".join(lines)
	_armory_checklist.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_TEXT))
	var chip_color := UITheme.COLOR_WARNING
	var panel_accent := UITheme.COLOR_WARNING
	var chip_text := "NOT READY"
	var deploy_text := "LOCK IN & DEPLOY"
	if merc == null:
		chip_text = "NO MERCENARY"
		chip_color = UITheme.COLOR_DANGER
		panel_accent = UITheme.COLOR_DANGER
		deploy_text = "DEPLOY (RECRUIT FIRST)"
		_armory_status.text = "Recruit a mercenary on the Recruit tab, then lock in on Deploy and Contracts."
		_armory_deploy_btn.disabled = true
		_armory_deploy_btn.tooltip_text = "Recruit a mercenary first."
	elif not merc_locked:
		chip_text = "LOCK IN MERCENARY"
		chip_color = UITheme.COLOR_WARNING
		panel_accent = UITheme.COLOR_WARNING
		deploy_text = "LOCK IN ON DEPLOY"
		_armory_status.text = "Lock in your mercenary on the Deploy tab, then lock a contract on Contracts."
		_armory_deploy_btn.disabled = true
		_armory_deploy_btn.tooltip_text = "Lock in a mercenary on Deploy first."
	elif not contract_locked:
		chip_text = "LOCK IN CONTRACT"
		chip_color = UITheme.COLOR_WARNING
		panel_accent = UITheme.COLOR_WARNING
		deploy_text = "LOCK IN ON CONTRACTS"
		_armory_status.text = "Mercenary locked. Open Contracts, select a mission, and press LOCK IN CONTRACT."
		_armory_deploy_btn.disabled = true
		_armory_deploy_btn.tooltip_text = "Lock in a contract on Contracts first."
	else:
		chip_text = "READY TO DEPLOY"
		chip_color = UITheme.COLOR_SUCCESS
		panel_accent = UITheme.COLOR_SUCCESS
		deploy_text = "LOCK IN & DEPLOY"
		_armory_status.text = "Deployment ready. Confirm kit and press LOCK IN & DEPLOY to load mission resources."
		_armory_deploy_btn.disabled = false
		_armory_deploy_btn.tooltip_text = "Load the mission for %s." % contract.id
	UITheme.set_chip_text(_armory_readiness_chip, chip_text)
	UITheme.restyle_chip(_armory_readiness_chip, chip_color)
	UITheme.restyle_panel(_armory_check_panel, "rail", 9, panel_accent)
	_armory_deploy_btn.text = deploy_text


func _equip_selected() -> void:
	if _armory_loadout_feedback == null:
		return
	var merc := _selected_merc()
	if merc == null:
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "No mercenary selected."
		return
	var weapon := _content.get_weapon_for_class(merc.class_type)
	var weapon_id := str(weapon.get("id", ""))
	if weapon_id == "":
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "No class weapon found for %s." % merc.class_type
		return
	if merc.equipment.has(weapon_id):
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "%s already equipped." % _content.get_weapon_name(weapon_id)
		return
	if not merc.equip(weapon_id):
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_armory_loadout_feedback.text = "Cannot equip %s (capacity/eligibility)." % _content.get_weapon_name(weapon_id)
		return
	GameState.save()
	_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	_armory_loadout_feedback.text = "Equipped %s for %s." % [_content.get_weapon_name(weapon_id), merc.display_name()]
	_refresh_armory()
	_refresh_chrome()


func _unequip_selected() -> void:
	if _armory_loadout_feedback == null:
		return
	var merc := _selected_merc()
	if merc == null:
		_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_loadout_feedback.text = "No mercenary selected."
		return
	merc.equipment.clear()
	GameState.save()
	_armory_loadout_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
	_armory_loadout_feedback.text = "Unequipped all gear for %s." % merc.display_name()
	_refresh_armory()
	_refresh_chrome()


func _on_armory_customize(field: String, value: String) -> void:
	var merc := _selected_merc()
	if merc == null:
		return
	if GameState.customize_merc_appearance(merc.merc_uuid, field, value):
		_armory_appearance_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_SUCCESS))
		_armory_appearance_feedback.text = "Appearance updated and saved for %s." % merc.display_name()
	else:
		_armory_appearance_feedback.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_armory_appearance_feedback.text = "Could not apply that appearance option."
	_refresh_armory()


func _deploy_selected() -> void:
	if _armory_status == null:
		return
	var merc := _selected_merc()
	var contract := GameState.active_contract
	if GameState.roster.is_empty() or merc == null:
		_armory_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_DANGER))
		_armory_status.text = "Recruit a mercenary before deploying."
		return
	if not _is_merc_locked():
		_armory_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_status.text = "Lock in a mercenary on the Deploy tab before deploying."
		return
	if not _is_contract_locked() or contract == null:
		_armory_status.add_theme_color_override("font_color", UITheme.accessibility_text_color(UITheme.COLOR_WARNING))
		_armory_status.text = "Lock in a contract on the Contracts tab before deploying."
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
	var uniform_label := UITheme.make_label("ERA APPEARANCE // UNIFORM", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	parent.add_child(uniform_label)
	var uniform_row := HBoxContainer.new()
	uniform_row.name = "%sUniformRow" % prefix
	uniform_row.add_theme_constant_override("separation", 4)
	parent.add_child(uniform_row)
	for palette in IdentityRules.UNIFORM_PALETTES:
		var pid := str(palette)
		var btn := _make_option_button(
			"%sUniformOption_%s" % [prefix, pid],
			pid.capitalize(),
			IdentityRules.uniform_color(pid),
			callback,
			"uniform_palette",
			pid,
			"Change uniform palette to %s." % pid.capitalize()
		)
		uniform_row.add_child(btn)
		(out["uniform"] as Dictionary)[pid] = btn
	var helmet_wrap := HBoxContainer.new()
	helmet_wrap.name = "%sHelmetWrap" % prefix
	helmet_wrap.add_theme_constant_override("separation", 5)
	parent.add_child(helmet_wrap)
	var helmet_label := UITheme.make_label("HEADGEAR", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	helmet_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	helmet_wrap.add_child(helmet_label)
	var helmet_row := HBoxContainer.new()
	helmet_row.name = "%sHelmetRow" % prefix
	helmet_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	helmet_row.add_theme_constant_override("separation", 4)
	helmet_wrap.add_child(helmet_row)
	for helmet in IdentityRules.HELMET_VARIANTS:
		var hid := str(helmet)
		var btn_h := _make_option_button(
			"%sHelmetOption_%s" % [prefix, hid],
			str(HELMET_SHORT_LABELS.get(hid, hid.capitalize())),
			UITheme.COLOR_BRASS_PALE,
			callback,
			"helmet_variant",
			hid,
			"Change headgear to %s." % IdentityRules.helmet_label(hid)
		)
		helmet_row.add_child(btn_h)
		(out["helmet"] as Dictionary)[hid] = btn_h
	var gear_wrap := HBoxContainer.new()
	gear_wrap.name = "%sGearWrap" % prefix
	gear_wrap.add_theme_constant_override("separation", 5)
	parent.add_child(gear_wrap)
	var gear_label := UITheme.make_label("CLASS KIT", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	gear_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear_wrap.add_child(gear_label)
	var gear_row := HBoxContainer.new()
	gear_row.name = "%sGearRow" % prefix
	gear_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gear_row.add_theme_constant_override("separation", 4)
	gear_wrap.add_child(gear_row)
	out["gear_row"] = gear_row
	return out


func _make_option_button(
	node_name: String,
	text_value: String,
	accent: Color,
	callback: Callable,
	field: String,
	value: String,
	tooltip: String
) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text_value
	btn.custom_minimum_size = Vector2(0.0, 24.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.tooltip_text = tooltip
	UITheme.style_option_button(btn, false, accent)
	btn.pressed.connect(_on_option_pressed.bind(callback, field, value))
	btn.set_meta("option_accent", accent)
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
		for key in helmet_buttons.keys():
			var b2 := helmet_buttons[key] as Button
			if b2 != null:
				b2.disabled = true
		if gear_row != null:
			for child in gear_row.get_children():
				gear_row.remove_child(child)
				child.queue_free()
		gear_buttons.clear()
		controls["gear_class"] = ""
		return
	var accent := IdentityRules.class_accent(merc.class_type)
	for key in uniform_buttons.keys():
		var btn := uniform_buttons[key] as Button
		if btn == null:
			continue
		btn.disabled = false
		var pid := str(key)
		UITheme.style_option_button(btn, merc.uniform_palette == pid, IdentityRules.uniform_color(pid))
	for key in helmet_buttons.keys():
		var btn_h := helmet_buttons[key] as Button
		if btn_h == null:
			continue
		btn_h.disabled = false
		var hid := str(key)
		UITheme.style_option_button(btn_h, merc.helmet_variant == hid, UITheme.COLOR_BRASS_PALE)
	if gear_row == null:
		return
	var gear_class := str(controls.get("gear_class", ""))
	if gear_class != merc.class_type:
		for child in gear_row.get_children():
			gear_row.remove_child(child)
			child.queue_free()
		gear_buttons.clear()
		var variants: Array = IdentityRules.CLASS_GEAR_VARIANTS.get(merc.class_type, [])
		for raw_variant in variants:
			var vid := str(raw_variant)
			var btn_g := _make_option_button(
				"%sGearOption_%s" % [prefix, vid],
				IdentityRules.gear_label(vid),
				accent,
				callback,
				"gear_variant",
				vid,
				"Change class kit to %s." % IdentityRules.gear_label(vid)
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
		UITheme.style_option_button(btn_gear, merc.gear_variant == gid, accent)
