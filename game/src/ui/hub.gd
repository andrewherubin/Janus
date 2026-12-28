extends Control

## Three-tab company command shell: DEPLOY / SECTION / LAN backed by the v4
## company state. DEPLOY merges transparent orders, mustered roster cards and
## the read-only resolved kit preview; SECTION splits into ROSTER (dossier,
## treatment, retirement modal), HIRING (free volunteer draft + tiered paid
## notice) and HALL (static 3D alcove + accessible Hall/Veterans/Roll/Legacy
## lists); LAN hosts the existing lobby panel. No levels, XP, classes, rarity,
## capacity, armory, equip, refresh or lock-in chain.

const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")
const HoldButtonScript = preload("res://game/src/ui/hold_button.gd")
const LedgerPaperScript = preload("res://game/src/ui/ledger_paper.gd")
const InkStampScript = preload("res://game/src/ui/ink_stamp.gd")
const PaperStyleScript = preload("res://game/src/ui/paper_style.gd")
const TABS: Array[String] = ["deploy", "section", "lan"]
const TAB_LABELS: Dictionary = {"deploy": "DEPLOY", "section": "SECTION", "lan": "LAN"}
const TAB_GLYPHS: Dictionary = {"deploy": "deploy", "section": "mercenaries", "lan": "multiplayer"}
const SECTION_PANES: Array[String] = ["roster", "hiring", "hall"]
const SECTION_PANE_LABELS: Dictionary = {"roster": "ROSTER", "hiring": "HIRING", "hall": "HALL"}

var _content := ContentService.new()
var _active_tab := ""
var _root: VBoxContainer = null
var _pages_root: VBoxContainer = null
var _pages: Dictionary = {}
var _page_built: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _ledger_chip: PanelContainer = null
var _nav_hint_label: Label = null
var _era_context_label: Label = null
var _help_overlay = null

var _orders: Array[ContractData] = []
var _selected_order_index: int = -1
var _muster_uuid: String = ""
var _kit_preview_side: String = ""
var _orders_marker: String = ""
var _selected_section_pane: String = "roster"
var _section_tab_buttons: Dictionary = {}
var _section_panes: Dictionary = {}
var _dossier_uuid: String = ""
var _dossier_side: String = ""
var _hiring_tier: String = "contractor"
var _hiring_pattern: String = ""
var _retirement_merc_uuid: String = ""
var _retirement_merc_name: String = ""
var _hiring_feedback: String = ""
var _dossier_feedback: String = ""
var _hall_feedback: String = ""
var _lobby_panel: LobbyPanel = null

var _order_map: Control = null
var _orders_box: VBoxContainer = null
var _order_detail_label: Label = null
var _order_sheet_kicker: Label = null
var _order_sheet_title: Label = null
var _order_sheet_meta: Label = null
var _muster_row: HBoxContainer = null
var _muster_name_label: Label = null
var _muster_meta_label: Label = null
var _muster_traits_label: Label = null
var _muster_kit_label: Label = null
var _muster_soft_label: Label = null
var _muster_empty_label: Label = null
var _kit_preview_title: Label = null
var _kit_side_btn: Button = null
var _kit_items_label: Label = null
var _kit_mods_label: Label = null
var _kit_caps_label: Label = null
var _kit_soft_label: Label = null
var _kit_visual_label: Label = null
var _deploy_btn: Button = null
var _deploy_hint: Label = null

var _roster_bays_row: VBoxContainer = null
var _dossier_panel: PanelContainer = null
var _dossier_name: Label = null
var _dossier_meta: Label = null
var _dossier_traits: Label = null
var _dossier_record: Label = null
var _dossier_legend: Label = null
var _dossier_scars: Label = null
var _dossier_deeds: Label = null
var _dossier_kit: Label = null
var _dossier_side_btn: Button = null
var _dossier_stamp = null
var _dossier_feedback_label: Label = null
var _treat_btn: Button = null
var _retire_btn: Button = null
var _retire_legend_btn: Button = null
var _retire_blocked_label: Label = null
var _ledger_list: VBoxContainer = null
var _journal_list: VBoxContainer = null
var _company_summary_label: Label = null
var _intake_row: VBoxContainer = null
var _notice_cards_row: VBoxContainer = null
var _notice_tier_buttons: Dictionary = {}
var _notice_pattern_option: OptionButton = null
var _post_notice_btn: Button = null
var _notice_reason_label: Label = null
var _hiring_feedback_label: Label = null
var _emergency_label: Label = null
var _hall_alcove: HBoxContainer = null
var _veterans_box: VBoxContainer = null
var _roll_box: VBoxContainer = null
var _legacy_box: VBoxContainer = null
var _fund_label: Label = null
var _hall_feedback_label: Label = null

var _retire_modal: Control = null
var _retire_modal_title: Label = null
var _retire_modal_veteran_pension: Label = null
var _retire_modal_legend_pension: Label = null
var _retire_modal_keepsake: Label = null
var _retire_modal_hold_veteran: Button = null
var _retire_modal_hold_legend: Button = null
var _retire_modal_keep: Button = null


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
	UITheme.add_backdrop(self, "deploy")
	var margin := UITheme.add_screen_margin(self)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	_root = VBoxContainer.new()
	_root.name = "CommandShellRoot"
	_root.add_theme_constant_override("separation", 3)
	margin.add_child(_root)
	_build_command_header()
	_root.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.24), 1))
	var tab_bar := HBoxContainer.new()
	tab_bar.name = "TabBar"
	tab_bar.add_theme_constant_override("separation", 10)
	_root.add_child(tab_bar)
	for tab_id in TABS:
		var tab_btn := UITheme.make_button(str(TAB_LABELS[tab_id]), "nav", Vector2(0.0, 42.0))
		tab_btn.name = "Tab_%s" % tab_id
		tab_btn.focus_mode = Control.FOCUS_ALL
		tab_btn.pressed.connect(_switch_tab.bind(tab_id, true))
		tab_bar.add_child(tab_btn)
		_tab_buttons[tab_id] = tab_btn
	var nav_spacer := Control.new()
	nav_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_bar.add_child(nav_spacer)
	_nav_hint_label = UITheme.make_label("", 10, Color(0.74, 0.77, 0.70, 0.62), false)
	_nav_hint_label.name = "NavHintLabel"
	_nav_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab_bar.add_child(_nav_hint_label)
	_pages_root = VBoxContainer.new()
	_pages_root.name = "PagesRoot"
	_pages_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_build_retirement_modal()
	UITheme.play_entrance(_root, 0.0, 0.18)

func _build_command_header() -> void:
	var header := HBoxContainer.new()
	header.name = "ScreenHeader"
	header.add_theme_constant_override("separation", 11)
	_root.add_child(header)
	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "HeaderLogo"
		logo.texture = logo_tex as Texture2D
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(42.0, 42.0)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(logo)
	else:
		var emblem := UITheme.make_emblem(42.0, UITheme.COLOR_BRASS_GLOW, 0.92)
		emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(emblem)
	var brand := VBoxContainer.new()
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.add_theme_constant_override("separation", 0)
	brand.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(brand)
	var era := GameState.active_era_id()
	var kicker := UITheme.make_label(EraContext.copy(era, "company_kicker", StoryCopy.COMPANY_KICKER), 10, Color(0.80, 0.74, 0.53, 0.88), false)
	kicker.name = "HeaderKicker"
	brand.add_child(kicker)
	var title := UITheme.make_display_label(EraContext.copy(era, "title", "COMMAND POST"), 29, UITheme.COLOR_BONE, false)
	title.name = "HeaderTitle"
	brand.add_child(title)
	var context_col := VBoxContainer.new()
	context_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	context_col.add_theme_constant_override("separation", 2)
	header.add_child(context_col)
	_era_context_label = UITheme.make_label("", 10, Color(0.75, 0.78, 0.72, 0.78), false)
	_era_context_label.name = "EraContextLabel"
	_era_context_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	context_col.add_child(_era_context_label)
	var chip_row := HBoxContainer.new()
	chip_row.alignment = BoxContainer.ALIGNMENT_END
	chip_row.add_theme_constant_override("separation", 8)
	context_col.add_child(chip_row)
	_ledger_chip = UITheme.make_chip("LEDGER £0 · SECTION 0/3", UITheme.COLOR_GOLD)
	_ledger_chip.name = "LedgerChip"
	chip_row.add_child(_ledger_chip)
	for item in [
		["SettingsButton", "SETTINGS", "res://game/src/ui/settings.tscn"],
		["ProfileButton", "PROFILE", "res://game/src/ui/profile.tscn"],
	]:
		var btn := UITheme.make_ghost_button(str(item[1]), Vector2(0.0, 26.0), Color(0.82, 0.83, 0.77, 0.78))
		btn.name = str(item[0])
		btn.add_theme_font_size_override("font_size", 10)
		var path := str(item[2])
		btn.pressed.connect(func() -> void: UITheme.change_scene(self, path))
		chip_row.add_child(btn)
	var help_btn := UITheme.make_ghost_button("MANUAL", Vector2(0.0, 26.0), Color(0.82, 0.83, 0.77, 0.78))
	help_btn.name = "HelpButton"
	help_btn.add_theme_font_size_override("font_size", 10)
	help_btn.pressed.connect(_open_help)
	chip_row.add_child(help_btn)
	var menu_btn := UITheme.make_ghost_button("MENU", Vector2(0.0, 26.0), Color(0.82, 0.83, 0.77, 0.78))
	menu_btn.name = "MenuButton"
	menu_btn.add_theme_font_size_override("font_size", 10)
	menu_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/boot.tscn"))
	chip_row.add_child(menu_btn)

func _build_help_overlay() -> void:
	_help_overlay = OnboardingOverlayScript.new()
	_help_overlay.name = "HelpOverlay"
	_help_overlay.visible = false
	add_child(_help_overlay)
	_help_overlay.closed.connect(_on_help_closed)


func _open_help() -> void:
	if _help_overlay == null:
		_build_help_overlay()
	_help_overlay.open(true)


func _on_help_closed(_dont_show_again: bool, _skipped: bool) -> void:
	GameState.record_onboarding_replay()


func _build_retirement_modal() -> void:
	_retire_modal = Control.new()
	_retire_modal.name = "RetirementModal"
	_retire_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_retire_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_retire_modal.visible = false
	add_child(_retire_modal)
	var dim := ColorRect.new()
	dim.name = "RetireModalDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.016, 0.013, 0.78)
	_retire_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_retire_modal.add_child(center)
	var panel := UITheme.make_field_sheet("paper", 26)
	panel.name = "RetireModalPanel"
	panel.custom_minimum_size = Vector2(820.0, 0.0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	panel.add_child(col)
	var kicker := UITheme.make_label("SECTION ADMINISTRATION  ·  FINAL MUSTER", 10, UITheme.COLOR_PAPER_RED, false)
	kicker.name = "RetireModalKicker"
	col.add_child(kicker)
	_retire_modal_title = UITheme.make_display_label("RETIRE MERCENARY", 30, UITheme.COLOR_PAPER_INK, true)
	_retire_modal_title.name = "RetireModalTitle"
	col.add_child(_retire_modal_title)
	var warning := UITheme.make_label("Irreversible. Retirement removes the mercenary from the roster and frees one section slot.", 13, UITheme.COLOR_PAPER_RED, true)
	warning.name = "RetireIrreversibleLabel"
	col.add_child(warning)
	col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.35), 1))
	var options := HBoxContainer.new()
	options.name = "RetireOptionsRow"
	options.add_theme_constant_override("separation", 18)
	col.add_child(options)
	var vet_col := VBoxContainer.new()
	vet_col.name = "RetireVeteranCard"
	vet_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vet_col.add_theme_constant_override("separation", 5)
	options.add_child(vet_col)
	var vet_head := UITheme.make_display_label("Retire (Veteran)", 19, UITheme.COLOR_PAPER_INK, false)
	vet_col.add_child(vet_head)
	_retire_modal_veteran_pension = UITheme.make_label("", 13, UITheme.COLOR_PAPER_INK, true)
	_retire_modal_veteran_pension.name = "RetireVeteranPension"
	vet_col.add_child(_retire_modal_veteran_pension)
	var vet_consequence := UITheme.make_label("Moves to the Veterans roll. Kit leaves with them; no Hall plaque.", 12, UITheme.COLOR_PAPER_MUTED, true)
	vet_consequence.name = "RetireVeteranConsequence"
	vet_col.add_child(vet_consequence)
	var vet_spacer := Control.new()
	vet_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vet_col.add_child(vet_spacer)
	_retire_modal_hold_veteran = HoldButtonScript.new()
	_retire_modal_hold_veteran.name = "HoldRetireVeteranButton"
	_retire_modal_hold_veteran.text = "HOLD: RETIRE (VETERAN)"
	_retire_modal_hold_veteran.custom_minimum_size = Vector2(0.0, 42.0)
	_retire_modal_hold_veteran.hold_seconds = 1.2
	_retire_modal_hold_veteran.hold_completed.connect(func() -> void: _confirm_retirement(false))
	vet_col.add_child(_retire_modal_hold_veteran)
	UITheme.style_ink_button(_retire_modal_hold_veteran, true)
	var mid_rule := ColorRect.new()
	mid_rule.color = Color(0.22, 0.18, 0.11, 0.28)
	mid_rule.custom_minimum_size = Vector2(1.0, 0.0)
	options.add_child(mid_rule)
	var leg_col := VBoxContainer.new()
	leg_col.name = "RetireLegendCard"
	leg_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg_col.add_theme_constant_override("separation", 5)
	options.add_child(leg_col)
	var leg_head := UITheme.make_display_label("Retire as Legend", 19, UITheme.COLOR_PAPER_RED, false)
	leg_col.add_child(leg_head)
	_retire_modal_legend_pension = UITheme.make_label("", 13, UITheme.COLOR_PAPER_INK, true)
	_retire_modal_legend_pension.name = "RetireLegendPension"
	leg_col.add_child(_retire_modal_legend_pension)
	var leg_consequence := UITheme.make_label("Moves to the Hall of Fame with a plaque and keepsake. No combat or economy perk.", 12, UITheme.COLOR_PAPER_MUTED, true)
	leg_consequence.name = "RetireLegendConsequence"
	leg_col.add_child(leg_consequence)
	var leg_spacer := Control.new()
	leg_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	leg_col.add_child(leg_spacer)
	_retire_modal_hold_legend = HoldButtonScript.new()
	_retire_modal_hold_legend.name = "HoldRetireLegendButton"
	_retire_modal_hold_legend.text = "HOLD: RETIRE AS LEGEND"
	_retire_modal_hold_legend.custom_minimum_size = Vector2(0.0, 42.0)
	_retire_modal_hold_legend.hold_seconds = 1.4
	_retire_modal_hold_legend.hold_completed.connect(func() -> void: _confirm_retirement(true))
	leg_col.add_child(_retire_modal_hold_legend)
	UITheme.style_ink_button(_retire_modal_hold_legend, true)
	col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	_retire_modal_keepsake = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_retire_modal_keepsake.name = "RetireKeepsakePreview"
	col.add_child(_retire_modal_keepsake)
	var death_risk := UITheme.make_label("Keep serving instead: Legend-Elect stays deployable and keeps earning fees and deeds; death sends them to the Roll of Honour, not the Hall, forfeiting Hall and pension.", 12, UITheme.COLOR_PAPER_RED, true)
	death_risk.name = "RetireDeathRisk"
	col.add_child(death_risk)
	var keep_row := HBoxContainer.new()
	keep_row.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(keep_row)
	_retire_modal_keep = UITheme.make_button("KEEP SERVING", "secondary", Vector2(190.0, 38.0))
	_retire_modal_keep.name = "KeepServingButton"
	_retire_modal_keep.pressed.connect(_close_retirement_modal)
	UITheme.style_ink_button(_retire_modal_keep, false)
	keep_row.add_child(_retire_modal_keep)

func _switch_tab(tab_id: String, focus_primary: bool = true) -> void:
	if not TABS.has(tab_id):
		tab_id = "deploy"
	if _active_tab != "" and _pages.has(_active_tab):
		_deactivate_page(_active_tab)
	_active_tab = tab_id
	_ensure_page(tab_id)
	for id in TABS:
		(_pages[id] as Control).visible = id == tab_id
	for id in TABS:
		var btn := _tab_buttons.get(id) as Button
		if btn != null:
			_style_tab_button(btn, id == tab_id)
	if _nav_hint_label != null:
		match tab_id:
			"deploy":
				_nav_hint_label.text = "ORDERS  ·  MUSTER  ·  KIT"
			"section":
				_nav_hint_label.text = "ROSTER  ·  HIRING  ·  HALL"
			"lan":
				_nav_hint_label.text = "CO-OP SESSION"
	_apply_backdrop_mode()
	_activate_page(tab_id)
	_refresh_chrome()
	if focus_primary:
		var focus_control := _primary_focus_control(tab_id)
		if focus_control != null:
			UITheme.request_focus(focus_control)

func _style_tab_button(btn: Button, active: bool) -> void:
	if btn == null:
		return
	var tab_id := str(btn.name).replace("Tab_", "")
	btn.text = str(TAB_LABELS.get(tab_id, btn.text))
	UITheme.style_button(btn, "nav_active" if active else "nav", UITheme.COLOR_GOLD)
	btn.add_theme_font_override("font", UITheme.display_font())
	btn.add_theme_font_size_override("font_size", 21)
	var active_color := Color(0.955, 0.905, 0.770, 1.0)
	var idle_color := Color(0.660, 0.695, 0.640, 0.78)
	for state in ["font_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, active_color if active else idle_color)
	btn.add_theme_color_override("font_hover_color", Color(0.94, 0.89, 0.75, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.43, 0.6))
	btn.tooltip_text = ("Current section: " if active else "Open ") + str(TAB_LABELS.get(tab_id, btn.text))

func _apply_backdrop_mode() -> void:
	var art := find_child("BackdropArt", true, false)
	if art == null or not art.has_method("set_mode"):
		return
	var mode := "deploy"
	if _active_tab == "section":
		mode = "hall" if _selected_section_pane == "hall" else "section"
	elif _active_tab == "lan":
		mode = "lan"
	art.call("set_mode", mode)

func _primary_focus_control(tab_id: String) -> Control:
	match tab_id:
		"deploy":
			return _deploy_btn
		"section":
			if _selected_section_pane == "hiring":
				return _post_notice_btn
			if _selected_section_pane == "roster" and _treat_btn != null and not _treat_btn.disabled:
				return _treat_btn
			if _retire_btn != null and not _retire_btn.disabled:
				return _retire_btn
			return null
		"lan":
			return null
	return _tab_buttons.get(tab_id) as Control


func _ensure_page(tab_id: String) -> void:
	if bool(_page_built.get(tab_id, false)):
		return
	_page_built[tab_id] = true
	var page := _pages.get(tab_id) as VBoxContainer
	if page == null:
		return
	match tab_id:
		"deploy":
			_build_deploy_page(page)
		"section":
			_build_section_page(page)
		"lan":
			_build_lan_page(page)


func _activate_page(tab_id: String) -> void:
	_apply_backdrop_mode()
	match tab_id:
		"deploy":
			_refresh_deploy()
		"section":
			_refresh_section()
		"lan":
			_refresh_lan()

func _deactivate_page(tab_id: String) -> void:
	if tab_id == "":
		return

func _refresh_active_page() -> void:
	match _active_tab:
		"deploy":
			_refresh_deploy()
		"section":
			_refresh_section()
		"lan":
			_refresh_lan()


func _refresh_after_state_change() -> void:
	_refresh_chrome()
	_refresh_active_page()


func _refresh_chrome() -> void:
	if _ledger_chip == null:
		return
	UITheme.set_chip_text(_ledger_chip, CompanyDisplay.ledger_header(GameState.company_funds(), GameState.roster_dicts().size(), GameState.max_roster_size()))
	var chip_label := _ledger_chip.find_child("ChipLabel", true, false) as Label
	if chip_label != null:
		chip_label.add_theme_font_size_override("font_size", 12)
		chip_label.add_theme_color_override("font_color", Color(0.93, 0.87, 0.70, 0.96))
	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	chip_style.border_color = Color(0.82, 0.70, 0.40, 0.42)
	chip_style.border_width_bottom = 1
	chip_style.content_margin_left = 0.0
	chip_style.content_margin_right = 0.0
	chip_style.content_margin_top = 2.0
	chip_style.content_margin_bottom = 2.0
	_ledger_chip.add_theme_stylebox_override("panel", chip_style)
	var era := GameState.active_era_id()
	var parts: Array[String] = [CompanyDisplay.era_summary_line(era)]
	var side := _active_side()
	if side != "":
		parts.append(CompanyDisplay.side_label(era, side).to_upper())
	parts.append("CYCLE %d" % GameState.company_cycle())
	_era_context_label.text = "  ·  ".join(parts)
	var header_title := find_child("HeaderTitle", true, false) as Label
	if header_title != null:
		header_title.text = EraContext.copy(era, "title", "COMMAND POST")
	var header_kicker := find_child("HeaderKicker", true, false) as Label
	if header_kicker != null:
		header_kicker.text = EraContext.copy(era, "company_kicker", StoryCopy.COMPANY_KICKER)

func _is_short_viewport() -> bool:
	if not is_inside_tree():
		return false
	var vp := get_viewport_rect().size
	return vp.x >= 1000.0 and vp.y < 800.0


func _active_side() -> String:
	if _kit_preview_side != "":
		return _kit_preview_side
	if _selected_order_index >= 0 and _selected_order_index < _orders.size():
		return _orders[_selected_order_index].player_side
	return EraContext.default_side(GameState.active_era_id())


# ---------------------------------------------------------------------------
# DEPLOY
# ---------------------------------------------------------------------------

func _build_deploy_page(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 0)
	var body := HBoxContainer.new()
	body.name = "DeployBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	page.add_child(body)

	# --- Operations map: ink-on-parchment chart, order slips along lower edge. ---
	var left := UITheme.make_field_sheet("map", 20)
	left.name = "OrdersBoard"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.36
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 5)
	left.add_child(lv)
	var left_head := HBoxContainer.new()
	left_head.name = "OrdersHeader"
	left_head.add_theme_constant_override("separation", 8)
	lv.add_child(left_head)
	var head_col := VBoxContainer.new()
	head_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_col.add_theme_constant_override("separation", 0)
	left_head.add_child(head_col)
	var era := GameState.active_era_id()
	var map_kicker := UITheme.make_label("%s  ·  %s" % [
		EraContext.copy(era, "sector_label", CompanyDisplay.era_summary_line(era)).to_upper(),
		EraContext.copy(era, "date_label", CompanyDisplay.era_summary_line(era)).to_upper(),
	], 9, UITheme.COLOR_PAPER_MUTED, false)
	head_col.add_child(map_kicker)
	var board_title := UITheme.make_display_label("Operations Board", 29, UITheme.COLOR_PAPER_INK, false)
	head_col.add_child(board_title)
	var head_hint := UITheme.make_label("UPFRONT TERMS", 9, UITheme.COLOR_PAPER_MUTED, false)
	head_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_head.add_child(head_hint)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.36), 1))
	var map_panel := Control.new()
	map_panel.name = "OperationsMapPanel"
	map_panel.custom_minimum_size = Vector2(0.0, 190.0)
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_child(map_panel)
	if EraContext.theme_for(era).map_renderer == "trench_sector":
		var tmap := TacticalMap.new()
		tmap.name = "OperationsMap"
		tmap.custom_minimum_size = Vector2(0.0, 190.0)
		tmap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tmap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tmap.pin_selected.connect(_on_map_pin_selected)
		map_panel.add_child(tmap)
		tmap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_order_map = tmap
	else:
		var map_label := UITheme.make_label("%s\n%s" % [
			EraContext.copy(era, "place_label", CompanyDisplay.era_summary_line(era)),
			EraContext.copy(era, "sector_label", ""),
		], UITheme.FONT_SMALL, UITheme.COLOR_PAPER_INK, true)
		map_label.name = "OperationsMapLabel"
		map_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		map_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		map_panel.add_child(map_label)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	var orders_caption := HBoxContainer.new()
	orders_caption.add_theme_constant_override("separation", 8)
	lv.add_child(orders_caption)
	var orders_title := UITheme.make_label("ORDERS", 9, UITheme.COLOR_PAPER_MUTED, false)
	orders_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orders_caption.add_child(orders_title)
	var orders_hint := UITheme.make_label("SELECT", 9, UITheme.COLOR_PAPER_MUTED, false)
	orders_caption.add_child(orders_hint)
	_orders_box = VBoxContainer.new()
	_orders_box.name = "OrdersCards"
	_orders_box.add_theme_constant_override("separation", 4)
	lv.add_child(_orders_box)

	# --- Right field order & muster sheet + dark kit ledger. ---
	var right := VBoxContainer.new()
	right.name = "DeployRightColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.96
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	var order_sheet := UITheme.make_field_sheet("paper", 18)
	order_sheet.name = "OrderSheet"
	order_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	order_sheet.size_flags_stretch_ratio = 1.16
	right.add_child(order_sheet)
	var ov := VBoxContainer.new()
	ov.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov.add_theme_constant_override("separation", 4)
	order_sheet.add_child(ov)
	_order_sheet_kicker = UITheme.make_label("FIELD ORDER", 9, UITheme.COLOR_PAPER_RED, false)
	_order_sheet_kicker.name = "OrderSheetKicker"
	ov.add_child(_order_sheet_kicker)
	_order_sheet_title = UITheme.make_display_label("", 27, UITheme.COLOR_PAPER_INK, true)
	_order_sheet_title.name = "OrderSheetTitle"
	ov.add_child(_order_sheet_title)
	_order_sheet_meta = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_order_sheet_meta.name = "OrderSheetMeta"
	ov.add_child(_order_sheet_meta)
	ov.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	_order_detail_label = UITheme.make_label("", 13, UITheme.COLOR_PAPER_INK, true)
	_order_detail_label.name = "OrderDetail"
	_order_detail_label.add_theme_constant_override("line_spacing", 2)
	ov.add_child(_order_detail_label)
	ov.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var muster_panel := VBoxContainer.new()
	muster_panel.name = "MusterPanel"
	muster_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	muster_panel.add_theme_constant_override("separation", 4)
	ov.add_child(muster_panel)
	var muster_header := HBoxContainer.new()
	muster_header.name = "MusterHeader"
	muster_header.add_theme_constant_override("separation", 8)
	muster_panel.add_child(muster_header)
	var muster_title := UITheme.make_display_label("Muster", 20, UITheme.COLOR_PAPER_INK, false)
	muster_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	muster_header.add_child(muster_title)
	var muster_hint := UITheme.make_label("ONE DEPLOYS  ·  BENCH STAYS HOME", 9, UITheme.COLOR_PAPER_MUTED, false)
	muster_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	muster_header.add_child(muster_hint)
	_muster_empty_label = UITheme.make_label("NO MERCENARIES MUSTERED. DRAFT A FREE VOLUNTEER IN SECTION → HIRING.", 13, UITheme.COLOR_PAPER_RED, true)
	_muster_empty_label.name = "MusterEmptyLabel"
	_muster_empty_label.visible = false
	muster_panel.add_child(_muster_empty_label)
	_muster_name_label = UITheme.make_display_label("", 27, UITheme.COLOR_PAPER_INK, true)
	_muster_name_label.name = "MusterHeroName"
	muster_panel.add_child(_muster_name_label)
	_muster_meta_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_MUTED, true)
	_muster_meta_label.name = "MusterHeroMeta"
	muster_panel.add_child(_muster_meta_label)
	_muster_traits_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_muster_traits_label.name = "MusterHeroTraits"
	_muster_traits_label.add_theme_constant_override("line_spacing", 1)
	muster_panel.add_child(_muster_traits_label)
	_muster_kit_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_muster_kit_label.name = "MusterHeroKit"
	muster_panel.add_child(_muster_kit_label)
	_muster_soft_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_RED, true)
	_muster_soft_label.name = "MusterHeroSoftRoles"
	muster_panel.add_child(_muster_soft_label)
	var muster_air := Control.new()
	muster_air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	muster_panel.add_child(muster_air)
	var muster_scroll := ScrollContainer.new()
	muster_scroll.name = "MusterScroll"
	muster_scroll.custom_minimum_size = Vector2(0.0, 50.0)
	muster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	muster_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	muster_panel.add_child(muster_scroll)
	_muster_row = HBoxContainer.new()
	_muster_row.name = "MusterRow"
	_muster_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_muster_row.add_theme_constant_override("separation", 6)
	muster_scroll.add_child(_muster_row)
	var deploy_row := HBoxContainer.new()
	deploy_row.name = "DeployActionRow"
	deploy_row.alignment = BoxContainer.ALIGNMENT_END
	deploy_row.add_theme_constant_override("separation", 10)
	ov.add_child(deploy_row)
	_deploy_hint = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, false)
	_deploy_hint.name = "DeployHint"
	_deploy_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_hint.clip_text = true
	_deploy_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	deploy_row.add_child(_deploy_hint)
	_deploy_btn = UITheme.make_button("DEPLOY", "ink_primary", Vector2(176.0, 44.0))
	_deploy_btn.name = "DeployButton"
	UITheme.style_ink_button(_deploy_btn, true)
	_deploy_btn.add_theme_font_override("font", UITheme.display_font())
	_deploy_btn.add_theme_font_size_override("font_size", 20)
	_deploy_btn.pressed.connect(_deploy_selected)
	deploy_row.add_child(_deploy_btn)

	var kit_panel := UITheme.make_field_sheet("board", 16)
	kit_panel.name = "KitPreviewPanel"
	kit_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kit_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	kit_panel.size_flags_stretch_ratio = 0.84
	right.add_child(kit_panel)
	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 3)
	kit_panel.add_child(kv)
	var kit_head := HBoxContainer.new()
	kit_head.add_theme_constant_override("separation", 8)
	kv.add_child(kit_head)
	_kit_preview_title = UITheme.make_label("KIT PREVIEW", 13, UITheme.COLOR_BRASS_GLOW, false)
	_kit_preview_title.name = "KitPreviewTitle"
	_kit_preview_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kit_preview_title.clip_text = true
	kit_head.add_child(_kit_preview_title)
	_kit_side_btn = UITheme.make_ghost_button("SIDE", Vector2(92.0, 26.0), UITheme.COLOR_BRASS_GLOW)
	_kit_side_btn.name = "KitSideToggle"
	_kit_side_btn.add_theme_font_size_override("font_size", 10)
	_kit_side_btn.tooltip_text = "Preview resolved kit for the other side"
	_kit_side_btn.pressed.connect(_cycle_kit_preview_side)
	kit_head.add_child(_kit_side_btn)
	kv.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.36), 1))
	_kit_items_label = UITheme.make_label("", 13, UITheme.COLOR_BONE, true)
	_kit_items_label.name = "KitItems"
	kv.add_child(_kit_items_label)
	_kit_mods_label = UITheme.make_label("", 11, UITheme.COLOR_BRASS_PALE, true)
	_kit_mods_label.name = "KitMods"
	kv.add_child(_kit_mods_label)
	_kit_caps_label = UITheme.make_label("", 11, Color(0.72, 0.82, 0.84, 1.0), true)
	_kit_caps_label.name = "KitCaps"
	kv.add_child(_kit_caps_label)
	_kit_soft_label = UITheme.make_label("", 11, UITheme.COLOR_BRASS_GLOW, true)
	_kit_soft_label.name = "KitSoftLabels"
	kv.add_child(_kit_soft_label)
	_kit_visual_label = UITheme.make_label("", 10, Color(0.66, 0.70, 0.64, 0.88), true)
	_kit_visual_label.name = "KitVisual"
	kv.add_child(_kit_visual_label)
	var risk_label := UITheme.make_label("READ-ONLY  ·  Resolved per order side/era  ·  Kit and bonded mods are lost if killed.", 10, UITheme.COLOR_EMBER, true)
	risk_label.name = "KitRiskNote"
	kv.add_child(risk_label)

func _ensure_orders() -> void:
	var marker := "%d:%d:%d:%s" % [GameState.company_seed(), GameState.company_cycle(), GameState.company_funds(), GameState.active_era_id()]
	if marker == _orders_marker and not _orders.is_empty():
		return
	_orders = GameState.new_contracts()
	_orders_marker = marker
	_selected_order_index = 0 if not _orders.is_empty() else -1
	_kit_preview_side = _orders[0].player_side if not _orders.is_empty() else ""
	if _muster_uuid == "" or GameState.get_merc_dict(_muster_uuid).is_empty():
		_muster_uuid = GameState.selected_merc_uuid


func _refresh_deploy() -> void:
	if _orders_box == null:
		return
	_ensure_orders()
	if _selected_order_index >= _orders.size():
		_selected_order_index = maxi(0, _orders.size() - 1)
	if _selected_order_index >= 0 and _selected_order_index < _orders.size():
		var contract := _orders[_selected_order_index]
		if _kit_preview_side == "" or not EraContext.player_sides(contract.era).has(_kit_preview_side):
			_kit_preview_side = contract.player_side
	_rebuild_orders()
	_rebuild_muster()
	_refresh_kit_preview()
	_update_deploy_controls()


func _selected_order() -> ContractData:
	if _selected_order_index >= 0 and _selected_order_index < _orders.size():
		return _orders[_selected_order_index]
	return null


func _rebuild_orders() -> void:
	_clear_children(_orders_box)
	for i in range(_orders.size()):
		var c := _orders[i]
		var btn := Button.new()
		btn.name = "OrderCard_%d" % i
		btn.custom_minimum_size = Vector2(0.0, 46.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_ALL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%02d   %s  ·  %s  ·  %s  ·  %s\nFEE %s  ·  OPTIONAL %s  ·  %s" % [
			i + 1,
			str(c.label).to_upper(),
			ContractRules.side_short_label(c),
			ContractRules.risk_label(c),
			ContractRules.era_time_label(c),
			ContractRules.fee_text(c),
			ContractRules.optional_text(c),
			ContractRules.place_label(c),
		]
		btn.tooltip_text = "%s - %s" % [str(c.intel), ContractRules.place_label(c)]
		_style_order_row(btn, i == _selected_order_index, c.is_hard)
		btn.pressed.connect(_on_order_selected.bind(i))
		_orders_box.add_child(btn)
	var c_sel := _selected_order()
	if _order_sheet_kicker != null and _order_sheet_title != null and _order_sheet_meta != null and _order_detail_label != null:
		if c_sel == null:
			_order_sheet_kicker.text = "FIELD ORDER"
			_order_sheet_title.text = "NO ORDERS AVAILABLE"
			_order_sheet_meta.text = ""
			_order_detail_label.text = ""
		else:
			_order_sheet_kicker.text = "FIELD ORDER  ·  %s" % ContractRules.side_short_label(c_sel)
			_order_sheet_title.text = str(c_sel.label).to_upper()
			_order_sheet_meta.text = "%s  ·  %s  ·  %s  ·  %s" % [
				ContractRules.side_label(c_sel), ContractRules.risk_label(c_sel),
				CompanyDisplay.era_summary_line(c_sel.era), ContractRules.era_time_label(c_sel),
			]
			_order_detail_label.text = "%s  —  %s\nFEE %s  ·  OPTIONAL %s" % [
				str(c_sel.intel), ContractRules.place_label(c_sel),
				ContractRules.fee_text(c_sel), ContractRules.optional_text(c_sel),
			]
	if _order_map != null and _order_map.has_method("set_pins"):
		var active_pins: Array[Dictionary] = []
		var offered: Array[String] = []
		for i in range(_orders.size()):
			var c := _orders[i]
			var mission := _mission_for_contract(c)
			var mission_id := str(c.mission_id) if str(c.mission_id) != "" else str(c.id)
			var pin := StrategicMapRules.pin_for_mission(mission_id, mission, c.player_side)
			pin["contract_index"] = i
			pin["mission_id"] = mission_id
			pin["selected"] = i == _selected_order_index
			active_pins.append(pin)
			offered.append(mission_id)
		var inactive: Array[Dictionary] = []
		for landmark in StrategicMapRules.landmark_entries(_content.load_missions()):
			if not offered.has(str(landmark.get("id", ""))):
				inactive.append(landmark)
		_order_map.call("set_pins", active_pins, inactive)


func _style_order_row(btn: Button, selected: bool, hard: bool) -> void:
	if btn == null:
		return
	var accent := Color(0.44, 0.14, 0.10, 0.92) if hard else Color(0.36, 0.28, 0.14, 0.90)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.17, 0.10, 0.10) if selected else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.22, 0.18, 0.11, 0.28)
	normal.border_width_left = 3 if selected else 0
	normal.border_color = accent if selected else normal.border_color
	if selected:
		normal.border_width_bottom = 1
		normal.border_color = accent
		var sep := StyleBoxFlat.new()
		sep.bg_color = normal.bg_color
		sep.border_width_left = 0
		sep.border_width_bottom = 1
		sep.border_color = Color(0.22, 0.18, 0.11, 0.28)
		normal = sep
		normal.border_width_left = 0
		var edge := ColorRect.new()
		edge.color = accent
		edge.custom_minimum_size = Vector2(3.0, 0.0)
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		edge.offset_right = 3.0
		btn.add_child(edge)
		var sep2 := edge
		sep2.name = "SelectedEdge"
	normal.border_color = Color(0.22, 0.18, 0.11, 0.28)
	if selected:
		normal.border_color = Color(0.22, 0.18, 0.11, 0.28)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.17, 0.10, 0.16)
	hover.border_color = accent
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.22, 0.17, 0.10, 0.24)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = Color(0.44, 0.14, 0.10, 0.9)
	focus.set_border_width_all(2)
	focus.expand_margin_left = 1.0
	focus.expand_margin_right = 1.0
	focus.expand_margin_top = 1.0
	focus.expand_margin_bottom = 1.0
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_font_size_override("font_size", 12)
	var ink := UITheme.COLOR_PAPER_INK if not selected else UITheme.COLOR_PAPER_RED.darkened(0.10)
	for state in ["font_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, ink)
	btn.add_theme_color_override("font_hover_color", UITheme.COLOR_PAPER_RED)


func _make_muster_selector_button(node_name: String, person: Dictionary, _era: String, _side: String, selected: bool) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(132.0, 44.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.text = "%s\n%s" % [MercenaryData.display_name_from(person), CompanyDisplay.fit_text(person)]
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.17, 0.10, 0.14) if selected else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 2 if selected else 1
	normal.border_color = Color(0.44, 0.14, 0.10, 0.88) if selected else Color(0.22, 0.18, 0.11, 0.30)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 6.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.17, 0.10, 0.18)
	hover.border_color = Color(0.44, 0.14, 0.10, 0.78)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = Color(0.44, 0.14, 0.10, 0.92)
	focus.set_border_width_all(2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_font_size_override("font_size", 10)
	var ink := UITheme.COLOR_PAPER_RED if selected else UITheme.COLOR_PAPER_INK
	for state in ["font_color", "font_pressed_color", "font_focus_color", "font_hover_color"]:
		btn.add_theme_color_override(state, ink)
	btn.tooltip_text = "%s - %s" % [MercenaryData.display_name_from(person), CompanyDisplay.fit_text(person)]
	btn.set_meta("merc_uuid", str(person.get("uuid", "")))
	return btn


func _make_merc_card_button(node_name: String, person: Dictionary, era: String, side: String, selected: bool, min_height: float = 104.0) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(220.0, min_height)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_contents = true
	btn.tooltip_text = "%s - %s" % [MercenaryData.display_name_from(person), CompanyDisplay.side_label(era, side)]
	var accent := IdentityRules.side_accent(side).darkened(0.12)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.17, 0.10, 0.12) if selected else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_width_left = 3 if selected else 0
	normal.border_color = accent if selected else Color(0.22, 0.18, 0.11, 0.30)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.17, 0.10, 0.16)
	hover.border_color = accent
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = Color(0.44, 0.14, 0.10, 0.92)
	focus.set_border_width_all(2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", focus)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 1)
	margin.add_theme_constant_override("margin_bottom", 1)
	btn.add_child(margin)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	margin.add_child(col)
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 6)
	col.add_child(top_row)
	var name_label := UITheme.make_display_label(MercenaryData.display_name_from(person), 18, UITheme.COLOR_PAPER_RED if selected else UITheme.COLOR_PAPER_INK, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top_row.add_child(name_label)
	var fit_text := CompanyDisplay.fit_text(person)
	var fit_label := UITheme.make_label(fit_text.replace(" · ", " "), 9, UITheme.COLOR_PAPER_RED if bool(person.get("wounded", false)) else UITheme.COLOR_PAPER_GREEN, false)
	fit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fit_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(fit_label)
	var legend_tier := DeedsRules.legend_tier(person, RecruitmentRules.rules_catalog())
	var badge := str(legend_tier) if legend_tier != "NONE" else CompanyDisplay.recruit_tier_label(str(person.get("recruit_tier", "")), era)
	var origin_text := ""
	var origin: Variant = person.get("origin", {})
	if typeof(origin) == TYPE_DICTIONARY:
		origin_text = str((origin as Dictionary).get("label", ""))
	var meta := UITheme.make_label("%s  ·  %s  ·  %s" % [origin_text, badge, CompanyDisplay.signature_label(person)], 10, UITheme.COLOR_PAPER_MUTED, false)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.clip_text = true
	meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(meta)
	var traits_text := CompanyDisplay.trait_compact_lines(person)
	var traits_label := UITheme.make_label(traits_text, 10, UITheme.COLOR_PAPER_INK, true)
	traits_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	traits_label.max_lines_visible = 2
	traits_label.add_theme_constant_override("line_spacing", 0)
	col.add_child(traits_label)
	btn.set_meta("merc_uuid", str(person.get("uuid", "")))
	return btn

func _on_order_selected(index: int) -> void:
	if index < 0 or index >= _orders.size():
		return
	_selected_order_index = index
	_kit_preview_side = _orders[index].player_side
	_refresh_deploy()


func _on_muster_selected(uuid: String) -> void:
	if GameState.get_merc_dict(uuid).is_empty():
		return
	_muster_uuid = uuid
	GameState.select_merc(uuid, false)
	_refresh_deploy()


func _on_map_pin_selected(contract_index: int, _mission_id: String) -> void:
	_on_order_selected(contract_index)


func _mission_for_contract(c: ContractData) -> Dictionary:
	if c == null:
		return {}
	return _content.get_mission_for_contract(str(c.mission_id), str(c.id), str(c.era), str(c.player_side))


func _rebuild_muster() -> void:
	_clear_children(_muster_row)
	var roster := GameState.roster_dicts()
	if _muster_uuid == "" or GameState.get_merc_dict(_muster_uuid).is_empty():
		_muster_uuid = GameState.selected_merc_uuid if not GameState.get_merc_dict(GameState.selected_merc_uuid).is_empty() else (str((roster[0] as Dictionary).get("uuid", "")) if not roster.is_empty() else "")
	var contract := _selected_order()
	var era := contract.era if contract != null else GameState.active_era_id()
	var side := _kit_preview_side if _kit_preview_side != "" else (contract.player_side if contract != null else EraContext.default_side(era))
	if roster.is_empty():
		if _muster_name_label != null:
			_muster_name_label.visible = false
		if _muster_empty_label != null:
			_muster_empty_label.visible = true
		if _muster_meta_label != null:
			_muster_meta_label.text = ""
		if _muster_traits_label != null:
			_muster_traits_label.text = ""
		if _muster_kit_label != null:
			_muster_kit_label.text = ""
		if _muster_soft_label != null:
			_muster_soft_label.text = ""
		return
	if _muster_name_label != null:
		_muster_name_label.visible = true
	if _muster_empty_label != null:
		_muster_empty_label.visible = false
	var person := GameState.get_merc_dict(_muster_uuid)
	var origin_raw: Variant = person.get("origin", {})
	var origin_map: Dictionary = origin_raw as Dictionary if typeof(origin_raw) == TYPE_DICTIONARY else {}
	var legend_tier := DeedsRules.legend_tier(person, RecruitmentRules.rules_catalog())
	var badge := str(legend_tier) if legend_tier != "NONE" else CompanyDisplay.recruit_tier_label(str(person.get("recruit_tier", "")), era)
	if _muster_name_label != null:
		_muster_name_label.text = MercenaryData.display_name_from(person)
	if _muster_meta_label != null:
		_muster_meta_label.text = "%s  ·  %s  ·  %s  ·  %s" % [
			str(origin_map.get("label", "")), badge,
			CompanyDisplay.signature_label(person), CompanyDisplay.fit_text(person),
		]
	if _muster_traits_label != null:
		_muster_traits_label.text = CompanyDisplay.trait_compact_lines(person)
	var resolved := GameState.resolve_merc_kit(person, side, era)
	if _muster_kit_label != null:
		var labels_raw: Variant = resolved.get("labels", [])
		_muster_kit_label.text = "ISSUE: %s" % ("  ·  ".join(labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else []))
	if _muster_soft_label != null:
		var soft_raw: Variant = resolved.get("soft_labels", [])
		_muster_soft_label.text = "SOFT ROLES: %s" % CompanyDisplay.soft_labels_text(soft_raw as Array if typeof(soft_raw) == TYPE_ARRAY else [])
	for i in range(GameState.max_roster_size()):
		if i < roster.size():
			var roster_person: Dictionary = roster[i] as Dictionary
			var uuid := str(roster_person.get("uuid", ""))
			var selector := _make_muster_selector_button("MusterCard_%s" % uuid, roster_person, era, side, uuid == _muster_uuid)
			selector.pressed.connect(_on_muster_selected.bind(uuid))
			_muster_row.add_child(selector)
		else:
			var open := UITheme.make_label("OPEN SLOT  ·  DRAFT IN SECTION → HIRING", 9, UITheme.COLOR_PAPER_MUTED, true)
			open.name = "MusterOpenSlot_%d" % i
			open.custom_minimum_size = Vector2(120.0, 42.0)
			open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			open.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			open.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_muster_row.add_child(open)


func _cycle_kit_preview_side() -> void:
	var contract := _selected_order()
	var era := contract.era if contract != null else GameState.active_era_id()
	var sides := EraContext.player_sides(era)
	if sides.is_empty():
		return
	var idx := sides.find(_kit_preview_side)
	_kit_preview_side = sides[(idx + 1) % sides.size()]
	_refresh_deploy()


func _refresh_kit_preview() -> void:
	if _kit_preview_title == null:
		return
	var contract := _selected_order()
	var era := contract.era if contract != null else GameState.active_era_id()
	var side := _kit_preview_side if _kit_preview_side != "" else (contract.player_side if contract != null else EraContext.default_side(era))
	var person := GameState.get_merc_dict(_muster_uuid)
	_kit_side_btn.text = CompanyDisplay.side_short_label(era, side)
	if person.is_empty():
		_kit_preview_title.text = "KIT PREVIEW · NO MERCENARY SELECTED"
		_kit_items_label.text = "—"
		_kit_mods_label.text = ""
		_kit_caps_label.text = ""
		_kit_soft_label.text = ""
		_kit_visual_label.text = ""
		return
	var resolved := GameState.resolve_merc_kit(person, side, era)
	var errors_raw: Variant = resolved.get("errors", [])
	var has_errors := (typeof(errors_raw) == TYPE_ARRAY and not (errors_raw as Array).is_empty()) or str(resolved.get("error", "")) != ""
	if has_errors:
		_kit_preview_title.text = "KIT UNAVAILABLE"
		_kit_items_label.text = str(resolved.get("error", "Kit resolution failed"))
		_kit_mods_label.text = ""
		_kit_caps_label.text = ""
		_kit_soft_label.text = ""
		_kit_visual_label.text = ""
		return
	_kit_preview_title.text = "KIT PREVIEW · %s · %s" % [MercenaryData.display_name_from(person), str(resolved.get("pattern_label", "")).to_upper()]
	var labels_raw: Variant = resolved.get("labels", [])
	_kit_items_label.text = "KIT (%s): %s" % [str(resolved.get("tier_label", "")), " · ".join(labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else [])]
	var mod_labels_raw: Variant = resolved.get("mod_labels", [])
	var mod_labels: Array = mod_labels_raw as Array if typeof(mod_labels_raw) == TYPE_ARRAY else []
	_kit_mods_label.text = "BONDED MODS: %s" % ("none" if mod_labels.is_empty() else " · ".join(mod_labels))
	var caps_raw: Variant = resolved.get("effective_capabilities", {})
	var caps: Dictionary = caps_raw as Dictionary if typeof(caps_raw) == TYPE_DICTIONARY else {}
	_kit_caps_label.text = "CAPABILITIES: %s" % " · ".join(CompanyDisplay.capability_chips(caps))
	var soft_raw: Variant = resolved.get("soft_labels", [])
	_kit_soft_label.text = "SOFT ROLES: %s" % CompanyDisplay.soft_labels_text(soft_raw as Array if typeof(soft_raw) == TYPE_ARRAY else [])
	var visual_raw: Variant = resolved.get("visual", {})
	if typeof(visual_raw) == TYPE_DICTIONARY:
		var visual: Dictionary = visual_raw as Dictionary
		_kit_visual_label.text = "%s · %s · %s" % [str(visual.get("uniform", "")), str(visual.get("headgear", "")), str(visual.get("tier_trim", ""))]
	else:
		_kit_visual_label.text = ""


func _update_deploy_controls() -> void:
	if _deploy_btn == null:
		return
	var ready := _selected_order() != null and not GameState.get_merc_dict(_muster_uuid).is_empty() and not GameState.mission_started
	_deploy_btn.disabled = not ready
	var hint := ""
	if GameState.mission_started:
		hint = "DEPLOYMENT ALREADY IN PROGRESS"
	elif _selected_order() == null:
		hint = "SELECT AN ORDER"
	elif GameState.get_merc_dict(_muster_uuid).is_empty():
		hint = "SELECT A MERCENARY"
	else:
		hint = "Deploys only %s; bench stays home." % MercenaryData.display_name_from(GameState.get_merc_dict(_muster_uuid))
	_deploy_hint.text = hint


func _deploy_selected() -> void:
	var contract := _selected_order()
	if contract == null or GameState.get_merc_dict(_muster_uuid).is_empty():
		return
	GameState.select_merc(_muster_uuid, false)
	GameState.start_mission(contract, _muster_uuid)
	UITheme.change_scene(self, "res://game/src/ui/loading.tscn")


# ---------------------------------------------------------------------------
# SECTION
# ---------------------------------------------------------------------------

func _build_section_page(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 2)
	var sub_bar := HBoxContainer.new()
	sub_bar.name = "SectionTabs"
	sub_bar.add_theme_constant_override("separation", 16)
	page.add_child(sub_bar)
	for pane in SECTION_PANES:
		var btn := UITheme.make_button(str(SECTION_PANE_LABELS[pane]), "nav", Vector2(0.0, 36.0))
		btn.name = "SectionTab_%s" % pane
		btn.focus_mode = Control.FOCUS_ALL
		btn.pressed.connect(_switch_section_pane.bind(pane, true))
		sub_bar.add_child(btn)
		_section_tab_buttons[pane] = btn
	var tray := VBoxContainer.new()
	tray.name = "SectionTray"
	tray.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(tray)
	for pane in SECTION_PANES:
		var pane_root := VBoxContainer.new()
		pane_root.name = "SectionPane_%s" % pane
		pane_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pane_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pane_root.visible = false
		tray.add_child(pane_root)
		_section_panes[pane] = pane_root
		match pane:
			"roster":
				_build_roster_pane(pane_root)
			"hiring":
				_build_hiring_pane(pane_root)
			"hall":
				_build_hall_pane(pane_root)
	var requested := GameState.consume_section_pane_request("roster")
	_switch_section_pane(requested, false)

func _switch_section_pane(pane: String, refresh: bool = true) -> void:
	if not SECTION_PANES.has(pane):
		pane = "roster"
	_selected_section_pane = pane
	for id in SECTION_PANES:
		var root := _section_panes.get(id) as Control
		if root != null:
			root.visible = id == pane
		var btn := _section_tab_buttons.get(id) as Button
		if btn != null:
			UITheme.style_button(btn, "nav_active" if id == pane else "nav", UITheme.COLOR_GOLD)
			btn.add_theme_font_override("font", UITheme.display_font())
			btn.add_theme_font_size_override("font_size", 17)
			btn.add_theme_color_override("font_color", Color(0.955, 0.905, 0.770, 1.0) if id == pane else Color(0.70, 0.73, 0.67, 0.74))
			btn.add_theme_color_override("font_hover_color", Color(0.94, 0.89, 0.75, 1.0))
			btn.add_theme_color_override("font_focus_color", Color(0.955, 0.905, 0.770, 1.0))
	_apply_backdrop_mode()
	if refresh:
		_refresh_section()

func _set_hall_previews_active(_active: bool) -> void:
	if _hall_alcove != null:
		_hall_alcove.queue_redraw()


func _refresh_section() -> void:
	match _selected_section_pane:
		"roster":
			_refresh_roster()
		"hiring":
			_refresh_hiring()
		"hall":
			_refresh_hall()


func _build_roster_pane(root: VBoxContainer) -> void:
	root.add_theme_constant_override("separation", 0)
	var body := HBoxContainer.new()
	body.name = "RosterBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	# Left: section roster ledger (typographic entries, no portraits).
	var bays_panel := UITheme.make_field_sheet("paper", 16)
	bays_panel.name = "RosterBaysPanel"
	bays_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bays_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bays_panel.size_flags_stretch_ratio = 0.90
	body.add_child(bays_panel)
	var bays_v := VBoxContainer.new()
	bays_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bays_v.add_theme_constant_override("separation", 5)
	bays_panel.add_child(bays_v)
	var roster_head := HBoxContainer.new()
	roster_head.add_theme_constant_override("separation", 8)
	bays_v.add_child(roster_head)
	var roster_title := UITheme.make_display_label("Section Ledger", 23, UITheme.COLOR_PAPER_INK, false)
	roster_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_head.add_child(roster_title)
	var roster_hint := UITheme.make_label("ROSTER 1-3", 9, UITheme.COLOR_PAPER_MUTED, false)
	roster_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	roster_head.add_child(roster_hint)
	_company_summary_label = UITheme.make_label("COMPANY", 10, UITheme.COLOR_PAPER_MUTED, true)
	_company_summary_label.name = "CompanySummaryLabel"
	bays_v.add_child(_company_summary_label)
	bays_v.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.32), 1))
	var roster_scroll := ScrollContainer.new()
	roster_scroll.name = "RosterScroll"
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bays_v.add_child(roster_scroll)
	_roster_bays_row = VBoxContainer.new()
	_roster_bays_row.name = "RosterBaysRow"
	_roster_bays_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_bays_row.add_theme_constant_override("separation", 2)
	roster_scroll.add_child(_roster_bays_row)

	# Centre: field dossier sheet.
	var dossier_scroll := ScrollContainer.new()
	dossier_scroll.name = "DossierScroll"
	dossier_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dossier_scroll.size_flags_stretch_ratio = 1.26
	dossier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(dossier_scroll)
	_dossier_panel = UITheme.make_field_sheet("paper", 20)
	_dossier_panel.name = "DossierPanel"
	_dossier_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_scroll.add_child(_dossier_panel)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 5)
	_dossier_panel.add_child(dv)
	var dossier_top := HBoxContainer.new()
	dossier_top.add_theme_constant_override("separation", 10)
	dv.add_child(dossier_top)
	var dossier_name_col := VBoxContainer.new()
	dossier_name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_name_col.add_theme_constant_override("separation", 0)
	dossier_top.add_child(dossier_name_col)
	var dossier_kicker := UITheme.make_label("PERSONAL DOSSIER  ·  JANUS COMPANY", 9, UITheme.COLOR_PAPER_RED, false)
	dossier_name_col.add_child(dossier_kicker)
	_dossier_name = UITheme.make_display_label("DOSSIER", 34, UITheme.COLOR_PAPER_INK, true)
	_dossier_name.name = "DossierName"
	dossier_name_col.add_child(_dossier_name)
	var dossier_side_col := VBoxContainer.new()
	dossier_side_col.add_theme_constant_override("separation", 4)
	dossier_top.add_child(dossier_side_col)
	_dossier_stamp = InkStampScript.new()
	_dossier_stamp.name = "DossierStamp"
	dossier_side_col.add_child(_dossier_stamp)
	_dossier_side_btn = UITheme.make_ghost_button("SIDE", Vector2(88.0, 26.0), UITheme.COLOR_PAPER_INK)
	_dossier_side_btn.name = "DossierSideToggle"
	_dossier_side_btn.add_theme_font_size_override("font_size", 10)
	_dossier_side_btn.add_theme_color_override("font_hover_color", UITheme.COLOR_PAPER_RED)
	_dossier_side_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_dossier_side_btn.pressed.connect(_cycle_dossier_side)
	dossier_side_col.add_child(_dossier_side_btn)
	_dossier_meta = UITheme.make_label("", 12, UITheme.COLOR_PAPER_MUTED, true)
	_dossier_meta.name = "DossierMeta"
	_dossier_meta.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_dossier_meta)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	_dossier_traits = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_dossier_traits.name = "DossierTraits"
	_dossier_traits.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_dossier_traits)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.24), 1))
	_dossier_kit = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_dossier_kit.name = "DossierKit"
	_dossier_kit.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_dossier_kit)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.24), 1))
	var record_col := VBoxContainer.new()
	record_col.add_theme_constant_override("separation", 1)
	dv.add_child(record_col)
	_dossier_record = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_dossier_record.name = "DossierRecord"
	record_col.add_child(_dossier_record)
	_dossier_legend = UITheme.make_label("", 11, UITheme.COLOR_PAPER_RED, true)
	_dossier_legend.name = "DossierLegend"
	record_col.add_child(_dossier_legend)
	_dossier_scars = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_dossier_scars.name = "DossierScars"
	record_col.add_child(_dossier_scars)
	_dossier_deeds = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_dossier_deeds.name = "DossierDeeds"
	record_col.add_child(_dossier_deeds)
	var action_row := HBoxContainer.new()
	action_row.name = "DossierActions"
	action_row.add_theme_constant_override("separation", 8)
	dv.add_child(action_row)
	_treat_btn = UITheme.make_button("TREAT £15", "ink", Vector2(120.0, 36.0))
	_treat_btn.name = "TreatButton"
	UITheme.style_ink_button(_treat_btn, false)
	_treat_btn.pressed.connect(_on_treat_pressed)
	action_row.add_child(_treat_btn)
	_retire_btn = UITheme.make_button("RETIRE", "ink", Vector2(104.0, 36.0))
	_retire_btn.name = "RetireButton"
	UITheme.style_ink_button(_retire_btn, false)
	_retire_btn.pressed.connect(_open_retirement_modal.bind(false))
	action_row.add_child(_retire_btn)
	_retire_legend_btn = UITheme.make_button("RETIRE AS LEGEND", "ink_primary", Vector2(170.0, 36.0))
	_retire_legend_btn.name = "RetireLegendButton"
	UITheme.style_ink_button(_retire_legend_btn, true)
	_retire_legend_btn.pressed.connect(_open_retirement_modal.bind(true))
	action_row.add_child(_retire_legend_btn)
	_retire_blocked_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_RED, true)
	_retire_blocked_label.name = "RetireBlockedReason"
	dv.add_child(_retire_blocked_label)
	_dossier_feedback_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_GREEN, true)
	_dossier_feedback_label.name = "DossierFeedback"
	dv.add_child(_dossier_feedback_label)

	# Right: open company ledger + field journal paper sheets.
	var side_col := VBoxContainer.new()
	side_col.name = "LedgerJournalColumn"
	side_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.size_flags_stretch_ratio = 0.80
	side_col.add_theme_constant_override("separation", 10)
	body.add_child(side_col)
	var ledger_panel := UITheme.make_field_sheet("ruled", 15)
	ledger_panel.name = "LedgerPanel"
	ledger_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.add_child(ledger_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	ledger_panel.add_child(lv)
	var ledger_head := HBoxContainer.new()
	ledger_head.add_theme_constant_override("separation", 8)
	lv.add_child(ledger_head)
	var ledger_title := UITheme.make_display_label("Company Ledger", 19, UITheme.COLOR_PAPER_INK, false)
	ledger_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger_head.add_child(ledger_title)
	var ledger_hint := UITheme.make_label("APPEND-ONLY", 9, UITheme.COLOR_PAPER_MUTED, false)
	ledger_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ledger_head.add_child(ledger_hint)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var ledger_scroll := ScrollContainer.new()
	ledger_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ledger_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ledger_scroll.custom_minimum_size = Vector2(0.0, 80.0)
	lv.add_child(ledger_scroll)
	_ledger_list = VBoxContainer.new()
	_ledger_list.name = "LedgerList"
	_ledger_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ledger_list.add_theme_constant_override("separation", 4)
	ledger_scroll.add_child(_ledger_list)
	var journal_panel := UITheme.make_field_sheet("ruled", 15)
	journal_panel.name = "JournalPanel"
	journal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.add_child(journal_panel)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 5)
	journal_panel.add_child(jv)
	var journal_head := HBoxContainer.new()
	journal_head.add_theme_constant_override("separation", 8)
	jv.add_child(journal_head)
	var journal_title := UITheme.make_display_label("Field Journal", 19, UITheme.COLOR_PAPER_INK, false)
	journal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_head.add_child(journal_title)
	var journal_hint := UITheme.make_label("LOCAL", 9, UITheme.COLOR_PAPER_MUTED, false)
	journal_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	journal_head.add_child(journal_hint)
	jv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var journal_scroll := ScrollContainer.new()
	journal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	journal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	journal_scroll.custom_minimum_size = Vector2(0.0, 70.0)
	jv.add_child(journal_scroll)
	_journal_list = VBoxContainer.new()
	_journal_list.name = "JournalList"
	_journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_list.add_theme_constant_override("separation", 4)
	journal_scroll.add_child(_journal_list)

func _refresh_roster() -> void:
	if _roster_bays_row == null:
		return
	var roster := GameState.roster_dicts()
	if _dossier_uuid == "" or GameState.get_merc_dict(_dossier_uuid).is_empty():
		_dossier_uuid = GameState.selected_merc_uuid if not GameState.get_merc_dict(GameState.selected_merc_uuid).is_empty() else (str((roster[0] as Dictionary).get("uuid", "")) if not roster.is_empty() else "")
	if _dossier_side == "":
		_dossier_side = EraContext.default_side(GameState.active_era_id())
	_company_summary_label.text = "LEDGER £%d  ·  SECTION %d/%d  ·  CONTRACTS %d  ·  FEES £%d" % [
		GameState.company_funds(), roster.size(), GameState.max_roster_size(),
		int(GameState.company().get("contracts_settled", 0)),
		int(GameState.company().get("fees_earned", 0)),
	]
	_clear_children(_roster_bays_row)
	for i in range(GameState.max_roster_size()):
		if i < roster.size():
			var person: Dictionary = roster[i] as Dictionary
			var uuid := str(person.get("uuid", ""))
			var card := _make_merc_card_button("RosterBay_%s" % uuid, person, GameState.active_era_id(), _dossier_side, uuid == _dossier_uuid, 104.0)
			card.pressed.connect(_on_dossier_selected.bind(uuid))
			_roster_bays_row.add_child(card)
		else:
			var open := UITheme.make_label("OPEN BAY  ·  DRAFT IN HIRING", 11, UITheme.COLOR_PAPER_MUTED, true)
			open.name = "RosterOpenBay_%d" % i
			open.custom_minimum_size = Vector2(0.0, 54.0)
			open.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			open.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_roster_bays_row.add_child(open)
	_refresh_dossier()
	_refresh_company_lists()

func _on_dossier_selected(uuid: String) -> void:
	if GameState.get_merc_dict(uuid).is_empty():
		return
	_dossier_uuid = uuid
	GameState.select_merc(uuid, false)
	_refresh_roster()


func _cycle_dossier_side() -> void:
	var sides := EraContext.player_sides(GameState.active_era_id())
	if sides.is_empty():
		return
	var idx := sides.find(_dossier_side)
	_dossier_side = sides[(idx + 1) % sides.size()]
	_refresh_roster()


func _refresh_dossier() -> void:
	var person := GameState.get_merc_dict(_dossier_uuid)
	if person.is_empty():
		_dossier_name.text = "NO MERCENARY"
		_dossier_meta.text = "Draft a free Volunteer in SECTION → HIRING."
		_dossier_traits.text = ""
		_dossier_kit.text = ""
		_dossier_record.text = ""
		_dossier_legend.text = ""
		_dossier_scars.text = ""
		_dossier_deeds.text = ""
		if _dossier_stamp != null:
			_dossier_stamp.visible = false
		if _dossier_side_btn != null:
			_dossier_side_btn.visible = false
		_treat_btn.disabled = true
		_retire_btn.disabled = true
		_retire_legend_btn.disabled = true
		_retire_blocked_label.text = ""
		_dossier_feedback_label.text = ""
		return
	if _dossier_side_btn != null:
		_dossier_side_btn.visible = true
	var era := GameState.active_era_id()
	var side := _dossier_side if _dossier_side != "" else EraContext.default_side(era)
	if _dossier_side_btn != null:
		_dossier_side_btn.text = CompanyDisplay.side_short_label(era, side)
	var origin: Variant = person.get("origin", {})
	var origin_map: Dictionary = origin as Dictionary if typeof(origin) == TYPE_DICTIONARY else {}
	_dossier_name.text = MercenaryData.display_name_from(person)
	var legend_tier := DeedsRules.legend_tier(person, RecruitmentRules.rules_catalog())
	var person_obj := MercenaryData.from_dict(person)
	_dossier_meta.text = "%s  ·  %s  ·  %s  ·  %s\n%s\n%s" % [
		str(origin_map.get("label", "")),
		CompanyDisplay.recruit_tier_label(str(person.get("recruit_tier", "")), era),
		CompanyDisplay.signature_label(person),
		CompanyDisplay.fit_text(person),
		str(origin_map.get("background", "")),
		IdentityRules.look_summary(person_obj.look if person_obj != null else null),
	]
	var trait_lines: Array[String] = []
	for trait_id in CompanyDisplay.ordered_traits(person):
		trait_lines.append("[%s]  %s" % [CompanyDisplay.trait_kind_label(str(trait_id)), CompanyDisplay.trait_line(str(trait_id))])
	_dossier_traits.text = "TRAITS\n" + "\n".join(trait_lines)
	var resolved := GameState.resolve_merc_kit(person, side, era)
	var mod_labels_raw: Variant = resolved.get("mod_labels", [])
	var mod_labels: Array = mod_labels_raw as Array if typeof(mod_labels_raw) == TYPE_ARRAY else []
	var caps_raw: Variant = resolved.get("effective_capabilities", {})
	var caps: Dictionary = caps_raw as Dictionary if typeof(caps_raw) == TYPE_DICTIONARY else {}
	var soft_raw: Variant = resolved.get("soft_labels", [])
	var labels_raw: Variant = resolved.get("labels", [])
	var kit: Variant = person.get("kit", {})
	var pattern_id := str((kit as Dictionary).get("pattern_id", "")) if typeof(kit) == TYPE_DICTIONARY else ""
	_dossier_kit.text = "KIT (%s)  ·  %s\n%s\nMODS: %s\nCAPABILITIES: %s\nSOFT ROLES: %s\nKit resolves per side/era; signature trim follows the order. Kit and mods are lost if killed." % [
		str(resolved.get("tier_label", "")),
		str(resolved.get("pattern_label", CompanyDisplay.pattern_label(pattern_id, era))),
		"  ·  ".join(labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else []),
		"none" if mod_labels.is_empty() else "  ·  ".join(mod_labels),
		"  ·  ".join(CompanyDisplay.capability_chips(caps)),
		CompanyDisplay.soft_labels_text(soft_raw as Array if typeof(soft_raw) == TYPE_ARRAY else []),
	]
	_dossier_record.text = CompanyDisplay.record_line(person)
	var legend_checklist_text := CompanyDisplay.legend_checklist_text(person, era)
	_dossier_legend.text = legend_checklist_text if legend_tier == "NONE" else "%s\n%s" % [legend_tier, legend_checklist_text]
	_dossier_scars.text = "SCARS: %s" % _scar_text(person)
	_dossier_deeds.text = "DEEDS: %s" % _deed_text(person)
	var deployed := GameState.mission_started and (GameState.deployed_merc_uuid == _dossier_uuid or GameState.selected_merc_uuid == _dossier_uuid)
	_treat_btn.disabled = not bool(person.get("wounded", false)) or GameState.company_funds() <= 0
	_treat_btn.text = "TREAT £%d" % (15 if GameState.company_funds() >= 15 else GameState.company_funds())
	_treat_btn.tooltip_text = "Clear WOUNDED for min(£15, funds)"
	_retire_btn.disabled = deployed
	_retire_legend_btn.disabled = deployed or legend_tier != DeedsRules.LEGEND_TIER_ELECT
	if deployed:
		_retire_blocked_label.text = "Deployed on an active contract - retire actions are locked."
	elif legend_tier != DeedsRules.LEGEND_TIER_ELECT:
		_retire_blocked_label.text = "Legend retirement locked: needs Legend-Elect (3 extractions, 3 distinct deeds, 1 notable)."
	else:
		_retire_blocked_label.text = "Legend-Elect - eligible to retire as Legend when not deployed."
	_dossier_feedback_label.text = _dossier_feedback
	if _dossier_stamp != null:
		_dossier_stamp.visible = true
		if deployed:
			_dossier_stamp.configure("DEPLOYED", UITheme.COLOR_PAPER_RED, 14, -5.0)
		elif bool(person.get("wounded", false)):
			_dossier_stamp.configure("WOUNDED", UITheme.COLOR_PAPER_RED, 15, -6.0)
		elif legend_tier == DeedsRules.LEGEND_TIER_ELECT:
			_dossier_stamp.configure("LEGEND-ELECT", UITheme.COLOR_PAPER_RED, 14, -5.0)
		else:
			_dossier_stamp.configure("FIT FOR DUTY", UITheme.COLOR_PAPER_GREEN, 12, -5.0)

func _scar_text(person: Dictionary) -> String:
	var scar_lines: Array[String] = []
	var scars_raw: Variant = person.get("scars", [])
	if typeof(scars_raw) == TYPE_ARRAY:
		for scar in (scars_raw as Array):
			if typeof(scar) == TYPE_DICTIONARY:
				scar_lines.append(str((scar as Dictionary).get("label", "Scar")))
	return "none" if scar_lines.is_empty() else " · ".join(scar_lines)


func _deed_text(person: Dictionary) -> String:
	var deed_lines: Array[String] = []
	for deed_id in DeedsRules.distinct_deed_ids(person):
		deed_lines.append("%s%s" % [CompanyDisplay.deed_label(str(deed_id)), (" (notable)" if CompanyDisplay.deed_is_notable(str(deed_id)) else "")])
	return "none" if deed_lines.is_empty() else " · ".join(deed_lines)


func _refresh_company_lists() -> void:
	_clear_children(_ledger_list)
	var entries := GameState.ledger_entries()
	if entries.is_empty():
		_ledger_list.add_child(UITheme.make_label("No entries yet. Settle a contract to open the book.", 11, UITheme.COLOR_PAPER_MUTED, true))
	else:
		var start := maxi(0, entries.size() - 12)
		for i in range(start, entries.size()):
			var entry: Variant = entries[i]
			if typeof(entry) == TYPE_DICTIONARY:
				_ledger_list.add_child(UITheme.make_label(CompanyDisplay.ledger_entry_line(entry as Dictionary), 11, UITheme.COLOR_PAPER_INK, true))
	_clear_children(_journal_list)
	var journal_entries := GameState.company_journal_entries()
	if journal_entries.is_empty():
		_journal_list.add_child(UITheme.make_label("No deployments recorded yet.", 11, UITheme.COLOR_PAPER_MUTED, true))
	else:
		var j_start := maxi(0, journal_entries.size() - 9)
		for i in range(j_start, journal_entries.size()):
			var jentry: Variant = journal_entries[i]
			if typeof(jentry) == TYPE_DICTIONARY:
				_journal_list.add_child(UITheme.make_label(CompanyDisplay.journal_entry_line(jentry as Dictionary), 11, UITheme.COLOR_PAPER_INK, true))

func _on_treat_pressed() -> void:
	if _dossier_uuid == "":
		return
	var ok := GameState.treat_wounded(_dossier_uuid)
	_dossier_feedback = "Wound treated — FIT at 100 HP." if ok else "Treatment unavailable."
	_refresh_after_state_change()


func _open_retirement_modal(_legend_preferred: bool = false) -> void:
	var person := GameState.get_merc_dict(_dossier_uuid)
	if person.is_empty():
		return
	var deployed := GameState.mission_started and (GameState.deployed_merc_uuid == _dossier_uuid or GameState.selected_merc_uuid == _dossier_uuid)
	if deployed:
		_dossier_feedback = "Deployed mercenaries cannot retire."
		_refresh_roster()
		return
	_retirement_merc_uuid = _dossier_uuid
	_retirement_merc_name = MercenaryData.display_name_from(person)
	var rules := RecruitmentRules.rules_catalog()
	var eligible := DeedsRules.is_legend_eligible(person, rules)
	var veteran_pension := DeedsRules.veteran_pension(person, rules)
	var legend_pension := DeedsRules.legend_pension(person, rules) if eligible else 0
	var era := GameState.active_era_id()
	var keepsakes: Variant = rules.get("keepsakes", [])
	var keepsake := DeedsRules.keepsake_for(person, GameState.company_seed(), keepsakes as Array if typeof(keepsakes) == TYPE_ARRAY else [])
	_retire_modal_title.text = "RETIRE %s" % _retirement_merc_name.to_upper()
	_retire_modal_veteran_pension.text = "One-time Veteran pension: £%d" % veteran_pension
	_retire_modal_legend_pension.text = ("One-time Legend pension: £%d" % legend_pension) if eligible else "Requires LEGEND-ELECT (3 extractions, 3 distinct deeds, 1 notable)."
	_retire_modal_keepsake.text = ("Hall keepsake preview: %s" % CompanyDisplay.keepsake_label(keepsake, era)) if eligible else "No keepsake until Legend-Elect eligibility."
	_retire_modal_hold_veteran.disabled = false
	_retire_modal_hold_legend.disabled = not eligible
	if _retire_modal_hold_veteran.has_method("cancel_hold"):
		_retire_modal_hold_veteran.call("cancel_hold")
		_retire_modal_hold_legend.call("cancel_hold")
	_retire_modal.visible = true
	UITheme.request_focus(_retire_modal_hold_veteran)


func _close_retirement_modal() -> void:
	if _retire_modal != null:
		_retire_modal.visible = false
	if _retire_modal_hold_veteran != null and _retire_modal_hold_veteran.has_method("cancel_hold"):
		_retire_modal_hold_veteran.call("cancel_hold")
		_retire_modal_hold_legend.call("cancel_hold")
	_retirement_merc_uuid = ""


func _confirm_retirement(as_legend: bool) -> void:
	if _retirement_merc_uuid == "":
		return
	var result := GameState.retire_merc(_retirement_merc_uuid, as_legend)
	_close_retirement_modal()
	if bool(result.get("ok", false)):
		var mode := str(result.get("mode", "veteran"))
		var pension := int(result.get("pension", 0))
		_dossier_feedback = "%s retired as %s · pension £%d." % [
			str(result.get("merc_name", "")), "LEGEND" if mode == "legend" else "VETERAN", pension,
		]
		if mode == "legend":
			_hall_feedback = "%s entered the Hall of Fame." % str(result.get("merc_name", ""))
	else:
		_dossier_feedback = "Retirement unavailable: %s." % str(result.get("reason", "blocked")).replace("_", " ")
	_refresh_after_state_change()


# --------------------------------------------------------------------- HIRING

func _build_hiring_pane(root: VBoxContainer) -> void:
	root.add_theme_constant_override("separation", 0)
	var body := HBoxContainer.new()
	body.name = "HiringBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root.add_child(body)
	var left := UITheme.make_field_sheet("paper", 18)
	left.name = "IntakePanel"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.14
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	left.add_child(lv)
	var intake_head := HBoxContainer.new()
	intake_head.name = "IntakeHeader"
	intake_head.add_theme_constant_override("separation", 10)
	lv.add_child(intake_head)
	var intake_title_col := VBoxContainer.new()
	intake_title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intake_title_col.add_theme_constant_override("separation", 0)
	intake_head.add_child(intake_title_col)
	var intake_kicker := UITheme.make_label("FREE INTAKE  ·  3 VOLUNTEERS PER CYCLE", 9, UITheme.COLOR_PAPER_RED, false)
	intake_title_col.add_child(intake_kicker)
	var intake_title := UITheme.make_display_label("Volunteer Draft", 27, UITheme.COLOR_PAPER_INK, false)
	intake_title_col.add_child(intake_title)
	_emergency_label = UITheme.make_label("", 10, UITheme.COLOR_PAPER_RED, false)
	_emergency_label.name = "EmergencyFloorLabel"
	_emergency_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	intake_head.add_child(_emergency_label)
	_hiring_feedback_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_GREEN, true)
	_hiring_feedback_label.name = "HiringFeedback"
	lv.add_child(_hiring_feedback_label)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.34), 1))
	var intake_scroll := ScrollContainer.new()
	intake_scroll.name = "IntakeScroll"
	intake_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	intake_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(intake_scroll)
	_intake_row = VBoxContainer.new()
	_intake_row.name = "IntakeRow"
	_intake_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intake_row.add_theme_constant_override("separation", 2)
	intake_scroll.add_child(_intake_row)

	var notice_panel := UITheme.make_field_sheet("board", 17)
	notice_panel.name = "NoticePanel"
	notice_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notice_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notice_panel.size_flags_stretch_ratio = 0.88
	body.add_child(notice_panel)
	var nv := VBoxContainer.new()
	nv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nv.add_theme_constant_override("separation", 5)
	notice_panel.add_child(nv)
	var notice_kicker := UITheme.make_label("ONE PAID NOTICE  ·  2 CANDIDATES", 9, UITheme.COLOR_BRASS_PALE, false)
	nv.add_child(notice_kicker)
	var notice_title := UITheme.make_display_label("Notice Board", 25, UITheme.COLOR_BONE, false)
	nv.add_child(notice_title)
	nv.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.34), 1))
	var tier_row := VBoxContainer.new()
	tier_row.name = "NoticeTierRow"
	tier_row.add_theme_constant_override("separation", 3)
	nv.add_child(tier_row)
	var defs := RecruitmentRules.tier_defs(RecruitmentRules.rules_catalog())
	for tier_id in RecruitmentRules.NOTICE_TIERS:
		var entry_raw: Variant = defs.get(tier_id, {})
		var entry: Dictionary = entry_raw as Dictionary if typeof(entry_raw) == TYPE_DICTIONARY else {}
		var odds_raw: Variant = entry.get("kit_tier_odds_percent", {})
		var odds: Dictionary = odds_raw as Dictionary if typeof(odds_raw) == TYPE_DICTIONARY else {}
		var btn := Button.new()
		btn.name = "NoticeTier_%s" % tier_id
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 48.0)
		btn.focus_mode = Control.FOCUS_ALL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		var mild_tag := "mild flaws only · " if bool(entry.get("mild_flaws_only", false)) else ""
		btn.text = "%s  ·  £%d       %d cand  ·  %dP + %dF\n%smod %d%%  ·  kit %d/%d/%d" % [
			str(entry.get("label", tier_id.capitalize())).to_upper(),
			int(entry.get("cost", 0)),
			int(entry.get("candidates", 2)),
			int(entry.get("positives", 1)),
			int(entry.get("flaws_min", 1)),
			mild_tag,
			int(entry.get("mod_chance_percent", 0)),
			int(odds.get("issue", 20)), int(odds.get("veteran", 50)), int(odds.get("signature", 30)),
		]
		btn.tooltip_text = "%s: %s" % [str(entry.get("label", tier_id)), str(entry.get("description", ""))]
		btn.pressed.connect(_on_notice_tier_pressed.bind(tier_id))
		tier_row.add_child(btn)
		_notice_tier_buttons[tier_id] = btn
	var pattern_row := HBoxContainer.new()
	pattern_row.name = "NoticePatternRow"
	pattern_row.add_theme_constant_override("separation", 8)
	nv.add_child(pattern_row)
	var pattern_label := UITheme.make_label("GUARANTEED PATTERN", 9, UITheme.COLOR_BRASS_PALE, false)
	pattern_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pattern_row.add_child(pattern_label)
	_notice_pattern_option = OptionButton.new()
	_notice_pattern_option.name = "NoticePatternOption"
	_notice_pattern_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_pattern_option.focus_mode = Control.FOCUS_ALL
	_notice_pattern_option.add_theme_font_size_override("font_size", 12)
	_notice_pattern_option.item_selected.connect(_on_notice_pattern_selected)
	pattern_row.add_child(_notice_pattern_option)
	_post_notice_btn = UITheme.make_button("POST NOTICE", "primary", Vector2(0.0, 38.0))
	_post_notice_btn.name = "PostNoticeButton"
	_post_notice_btn.pressed.connect(_on_post_notice_pressed)
	nv.add_child(_post_notice_btn)
	_notice_reason_label = UITheme.make_label("", 11, UITheme.COLOR_EMBER, true)
	_notice_reason_label.name = "NoticeReason"
	nv.add_child(_notice_reason_label)
	var notice_cards_scroll := ScrollContainer.new()
	notice_cards_scroll.name = "NoticeCardsScroll"
	notice_cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	notice_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nv.add_child(notice_cards_scroll)
	_notice_cards_row = VBoxContainer.new()
	_notice_cards_row.name = "NoticeCards"
	_notice_cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_cards_row.add_theme_constant_override("separation", 7)
	notice_cards_scroll.add_child(_notice_cards_row)

func _supported_patterns() -> Array[String]:
	var era := GameState.active_era_id()
	var supported: Array[String] = []
	var manifest := _content.load_kit_manifest(era)
	var raw: Variant = manifest.get("supported_patterns", null)
	if typeof(raw) == TYPE_ARRAY:
		for p in (raw as Array):
			supported.append(str(p))
	if supported.is_empty():
		var patterns := _content.load_kit_patterns()
		var map_raw: Variant = patterns.get("patterns", {})
		if typeof(map_raw) == TYPE_DICTIONARY:
			for key in (map_raw as Dictionary).keys():
				supported.append(str(key))
	return supported


func _refresh_hiring() -> void:
	if _intake_row == null:
		return
	var era := GameState.active_era_id()
	var side := _kit_preview_side if _kit_preview_side != "" else EraContext.default_side(era)
	for tier_id in _notice_tier_buttons.keys():
		var btn := _notice_tier_buttons[tier_id] as Button
		if btn != null:
			_style_notice_tier(btn, tier_id == _hiring_tier)
	var supported := _supported_patterns()
	if _hiring_pattern == "" or not supported.has(_hiring_pattern):
		_hiring_pattern = supported[0] if not supported.is_empty() else ""
	_notice_pattern_option.clear()
	for i in range(supported.size()):
		_notice_pattern_option.add_item(CompanyDisplay.pattern_label(supported[i], era))
		if supported[i] == _hiring_pattern:
			_notice_pattern_option.select(i)
	_hiring_feedback_label.text = _hiring_feedback
	var roster_count := GameState.roster_dicts().size()
	var reason := GameState.post_notice_reason(_hiring_tier, _hiring_pattern)
	_post_notice_btn.disabled = reason != ""
	_notice_reason_label.text = reason
	_emergency_label.text = "EMERGENCY FREE REFILL" if roster_count == 0 else ""
	_clear_children(_intake_row)
	var intake := GameState.intake_candidates()
	if intake.is_empty():
		_intake_row.add_child(UITheme.make_label("No volunteers waiting this cycle.", 13, UITheme.COLOR_PAPER_MUTED, false))
	for i in range(intake.size()):
		if typeof(intake[i]) == TYPE_DICTIONARY:
			_intake_row.add_child(_build_candidate_card("IntakeCard_%d" % i, "SignIntakeButton_%d" % i, intake[i] as Dictionary, "intake", i, era, side))
	_clear_children(_notice_cards_row)
	var notice_list := GameState.notice_candidates()
	if notice_list.is_empty():
		var empty_notice := PanelContainer.new()
		empty_notice.name = "NoticeEmptyPanel"
		var empty_style := StyleBoxFlat.new()
		empty_style.bg_color = Color(0.0, 0.0, 0.0, 0.08)
		empty_style.border_color = Color(0.74, 0.63, 0.40, 0.30)
		empty_style.set_border_width_all(1)
		empty_style.set_corner_radius_all(1)
		empty_style.content_margin_left = 14.0
		empty_style.content_margin_right = 14.0
		empty_style.content_margin_top = 14.0
		empty_style.content_margin_bottom = 14.0
		empty_notice.add_theme_stylebox_override("panel", empty_style)
		_notice_cards_row.add_child(empty_notice)
		var empty_col := VBoxContainer.new()
		empty_col.alignment = BoxContainer.ALIGNMENT_CENTER
		empty_col.add_theme_constant_override("separation", 6)
		empty_notice.add_child(empty_col)
		var empty_glyph := UITheme.make_glyph("contracts", 30.0, UITheme.COLOR_BRASS_PALE, 0.60)
		empty_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty_col.add_child(empty_glyph)
		var empty_text := UITheme.make_label("The board is clear. Choose a tier and guaranteed pattern, then post a notice. It expires at the next settlement.", 11, Color(0.76, 0.78, 0.72, 0.88), true)
		empty_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_col.add_child(empty_text)
	else:
		var notice := GameState.notice_state()
		var notice_meta := UITheme.make_label("POSTED NOTICE  ·  %s  ·  £%d  ·  pattern %s" % [
			CompanyDisplay.recruit_tier_label(str(notice.get("tier", "")), era).to_upper(),
			int(notice.get("cost", 0)),
			CompanyDisplay.pattern_label(str(notice.get("pattern_choice", "")), era),
		], 10, UITheme.COLOR_BRASS_PALE, false)
		_notice_cards_row.add_child(notice_meta)
		for i in range(notice_list.size()):
			if typeof(notice_list[i]) == TYPE_DICTIONARY:
				_notice_cards_row.add_child(_build_candidate_card("NoticeCard_%d" % i, "SignNoticeButton_%d" % i, notice_list[i] as Dictionary, "notice", i, era, side))


func _style_notice_tier(btn: Button, selected: bool) -> void:
	if btn == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.74, 0.63, 0.40, 0.16) if selected else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.74, 0.63, 0.40, 0.26)
	normal.border_width_left = 2 if selected else 0
	if selected:
		normal.border_color = Color(0.84, 0.72, 0.44, 0.85)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 6.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.74, 0.63, 0.40, 0.12)
	hover.border_color = Color(0.84, 0.72, 0.44, 0.55)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = Color(0.95, 0.85, 0.60, 0.9)
	focus.set_border_width_all(2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, UITheme.COLOR_BRASS_GLOW if selected else Color(0.82, 0.83, 0.77, 0.88))
	btn.add_theme_color_override("font_hover_color", UITheme.COLOR_BONE)

func _build_candidate_card(node_name: String, sign_name: String, candidate: Dictionary, source: String, index: int, era: String, side: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = node_name
	var on_notice := source == "notice"
	if on_notice:
		card.add_theme_stylebox_override("panel", PaperStyleScript.stylebox("paper", 11))
	else:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		style.border_width_bottom = 1
		style.border_color = Color(0.22, 0.18, 0.11, 0.30)
		style.content_margin_left = 2.0
		style.content_margin_right = 2.0
		style.content_margin_top = 8.0
		style.content_margin_bottom = 9.0
		card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var origin: Variant = candidate.get("origin", {})
	var origin_map: Dictionary = origin as Dictionary if typeof(origin) == TYPE_DICTIONARY else {}
	var kit: Variant = candidate.get("kit", {})
	var kit_map: Dictionary = kit as Dictionary if typeof(kit) == TYPE_DICTIONARY else {}
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	col.add_child(name_row)
	var name_label := UITheme.make_display_label(MercenaryData.display_name_from(candidate), 21, UITheme.COLOR_PAPER_INK, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(name_label)
	var tier_label_text := CompanyDisplay.recruit_tier_label(str(candidate.get("recruit_tier", "")), era).to_upper()
	var stamp := InkStampScript.new()
	stamp.name = "CandidateTierStamp"
	stamp.configure(tier_label_text, UITheme.COLOR_PAPER_RED if str(candidate.get("recruit_tier", "")) != "volunteer" else UITheme.COLOR_PAPER_GREEN, 10, -3.0)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(stamp)
	var meta_text := "%s  ·  %s  —  %s" % [
		CompanyDisplay.fit_text(candidate),
		str(origin_map.get("label", "")),
		str(origin_map.get("background", "")),
	]
	col.add_child(UITheme.make_label(meta_text, 11, UITheme.COLOR_PAPER_MUTED, true))
	var traits_label := UITheme.make_label(CompanyDisplay.trait_compact_lines(candidate), 12, UITheme.COLOR_PAPER_INK, true)
	traits_label.add_theme_constant_override("line_spacing", 1)
	col.add_child(traits_label)
	var resolved := GameState.resolve_merc_kit(candidate, side, era)
	var pattern_id := str(kit_map.get("pattern_id", ""))
	var kit_summary := "%s  ·  %s" % [CompanyDisplay.pattern_label(pattern_id, era), CompanyDisplay.tier_label(str(kit_map.get("tier", "issue")), era)]
	var starting_mods: Array[String] = []
	var mods_raw: Variant = kit_map.get("mods", [])
	if typeof(mods_raw) == TYPE_ARRAY:
		for mod_id in (mods_raw as Array):
			starting_mods.append(CompanyDisplay.mod_label(str(mod_id), era))
	var labels_raw: Variant = resolved.get("labels", [])
	col.add_child(UITheme.make_label("%s  ·  STARTER MOD: %s\nISSUE: %s" % [
		kit_summary, "none" if starting_mods.is_empty() else "  ·  ".join(starting_mods),
		"  ·  ".join(labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else []),
	], 11, UITheme.COLOR_PAPER_MUTED, true))
	var sign_btn := UITheme.make_button("SIGN - FREE", "ink_primary", Vector2(108.0, 36.0))
	sign_btn.name = sign_name
	sign_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UITheme.style_ink_button(sign_btn, true)
	sign_btn.add_theme_font_size_override("font_size", 11)
	var full := GameState.roster_dicts().size() >= GameState.max_roster_size()
	sign_btn.disabled = full
	sign_btn.tooltip_text = "Roster full (3/3)" if full else "Sign free"
	sign_btn.pressed.connect(_on_sign_candidate.bind(source, index))
	row.add_child(sign_btn)
	return card

func _on_notice_tier_pressed(tier_id: String) -> void:
	_hiring_tier = tier_id
	_refresh_hiring()


func _on_notice_pattern_selected(index: int) -> void:
	var supported := _supported_patterns()
	if index >= 0 and index < supported.size():
		_hiring_pattern = supported[index]
	_refresh_hiring()


func _on_post_notice_pressed() -> void:
	var reason := GameState.post_notice_reason(_hiring_tier, _hiring_pattern)
	if reason != "":
		_notice_reason_label.text = reason
		return
	var ok := GameState.post_notice(_hiring_tier, _hiring_pattern)
	_hiring_feedback = "Notice posted — %d candidates wait." % GameState.notice_candidates().size() if ok else "Notice could not be posted."
	_refresh_after_state_change()


func _on_sign_candidate(source: String, index: int) -> void:
	if GameState.roster_dicts().size() >= GameState.max_roster_size():
		_hiring_feedback = "Roster full (3/3)."
		_refresh_hiring()
		return
	var hired: Variant = GameState.hire_candidate(source, index)
	if hired == null:
		_hiring_feedback = "Candidate unavailable."
		_refresh_hiring()
		return
	var person: Dictionary = hired as Dictionary
	_dossier_uuid = str(person.get("uuid", ""))
	_hiring_feedback = "Signed %s — welcome to the section." % MercenaryData.display_name_from(person)
	_refresh_after_state_change()


# ----------------------------------------------------------------------- HALL

func _build_hall_pane(root: VBoxContainer) -> void:
	root.add_theme_constant_override("separation", 0)
	var body := HBoxContainer.new()
	body.name = "HallBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root.add_child(body)

	# Left: memorial plaque wall / quiet alcove.
	var alcove_panel := UITheme.make_field_sheet("board", 18)
	alcove_panel.name = "HallAlcovePanel"
	alcove_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alcove_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	alcove_panel.size_flags_stretch_ratio = 1.18
	body.add_child(alcove_panel)
	var av := VBoxContainer.new()
	av.size_flags_vertical = Control.SIZE_EXPAND_FILL
	av.add_theme_constant_override("separation", 6)
	alcove_panel.add_child(av)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	av.add_child(title_row)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 0)
	title_row.add_child(title_col)
	var hall_kicker := UITheme.make_label("SECTION MEMORIAL  ·  KEPT IN TRUST", 9, UITheme.COLOR_BRASS_PALE, false)
	title_col.add_child(hall_kicker)
	var hall_title := UITheme.make_display_label("Hall of Fame", 29, UITheme.COLOR_BONE, false)
	title_col.add_child(hall_title)
	var hall_hint := UITheme.make_label("UP TO 3 FEATURED LEGENDS", 9, Color(0.72, 0.74, 0.68, 0.64), false)
	hall_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(hall_hint)
	av.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.34), 1))
	_hall_alcove = HBoxContainer.new()
	_hall_alcove.name = "HallAlcove"
	_hall_alcove.add_theme_constant_override("separation", 12)
	_hall_alcove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_alcove.size_flags_vertical = Control.SIZE_EXPAND_FILL
	av.add_child(_hall_alcove)

	# Right: Roll of Honour + Veterans + Legacy papers.
	var right_scroll := ScrollContainer.new()
	right_scroll.name = "HallLowerScroll"
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_stretch_ratio = 0.94
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(right_scroll)
	var right := VBoxContainer.new()
	right.name = "HallRightColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	right_scroll.add_child(right)
	var roll_panel := UITheme.make_field_sheet("board", 16)
	roll_panel.name = "RollOfHonourPanel"
	right.add_child(roll_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	roll_panel.add_child(rv)
	var roll_kicker := UITheme.make_label("FELL BEFORE RETIREMENT", 9, Color(0.88, 0.58, 0.46, 0.92), false)
	rv.add_child(roll_kicker)
	var roll_title := UITheme.make_display_label("Roll of Honour", 23, UITheme.COLOR_BONE, false)
	rv.add_child(roll_title)
	rv.add_child(UITheme.make_divider(Color(0.76, 0.42, 0.32, 0.40), 1))
	_roll_box = VBoxContainer.new()
	_roll_box.name = "RollOfHonourList"
	_roll_box.add_theme_constant_override("separation", 3)
	rv.add_child(_roll_box)

	var vet_panel := UITheme.make_field_sheet("paper", 15)
	vet_panel.name = "VeteransPanel"
	right.add_child(vet_panel)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 4)
	vet_panel.add_child(vv)
	var vet_title_row := HBoxContainer.new()
	vet_title_row.add_theme_constant_override("separation", 8)
	vv.add_child(vet_title_row)
	var vet_title := UITheme.make_display_label("Veterans", 20, UITheme.COLOR_PAPER_INK, false)
	vet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vet_title_row.add_child(vet_title)
	var vet_hint := UITheme.make_label("RETIRED IN SERVICE", 9, UITheme.COLOR_PAPER_MUTED, false)
	vet_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vet_title_row.add_child(vet_hint)
	_veterans_box = VBoxContainer.new()
	_veterans_box.name = "VeteransList"
	_veterans_box.add_theme_constant_override("separation", 3)
	vv.add_child(_veterans_box)

	var legacy_panel := UITheme.make_field_sheet("paper", 15)
	legacy_panel.name = "LegacyPanel"
	right.add_child(legacy_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	legacy_panel.add_child(lv)
	var legacy_title_row := HBoxContainer.new()
	legacy_title_row.add_theme_constant_override("separation", 8)
	lv.add_child(legacy_title_row)
	var legacy_title := UITheme.make_display_label("Legacy", 20, UITheme.COLOR_PAPER_INK, false)
	legacy_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legacy_title_row.add_child(legacy_title)
	var legacy_hint := UITheme.make_label("COSMETIC ONLY", 9, UITheme.COLOR_PAPER_MUTED, false)
	legacy_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	legacy_title_row.add_child(legacy_hint)
	_fund_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_fund_label.name = "BenevolentFundLabel"
	lv.add_child(_fund_label)
	var donate_row := HBoxContainer.new()
	donate_row.add_theme_constant_override("separation", 6)
	lv.add_child(donate_row)
	var donate_btn := UITheme.make_button("DONATE £25", "ink", Vector2(126.0, 32.0))
	donate_btn.name = "DonateFundButton"
	UITheme.style_ink_button(donate_btn, false)
	donate_btn.pressed.connect(_on_donate_pressed)
	donate_row.add_child(donate_btn)
	_legacy_box = VBoxContainer.new()
	_legacy_box.name = "LegacyFixtures"
	_legacy_box.add_theme_constant_override("separation", 4)
	lv.add_child(_legacy_box)
	_hall_feedback_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_GREEN, true)
	_hall_feedback_label.name = "HallFeedback"
	lv.add_child(_hall_feedback_label)

func _refresh_hall() -> void:
	if _hall_alcove == null:
		return
	var era := GameState.active_era_id()
	var hall := GameState.hall_of_fame()
	_clear_children(_hall_alcove)
	for i in range(mini(3, hall.size())):
		if typeof(hall[i]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = hall[i] as Dictionary
		var side := str(entry.get("retired_side", EraContext.default_side(era)))
		var slot := UITheme.make_field_sheet("plaque", 15)
		slot.name = "HallAlcoveSlot_%d" % i
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_hall_alcove.add_child(slot)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 5)
		slot.add_child(sv)
		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 7)
		sv.add_child(top_row)
		var medal := UITheme.make_glyph("star", 19.0, UITheme.COLOR_BRASS_GLOW, 0.90)
		medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(medal)
		var legend_kicker := UITheme.make_label("HALL OF FAME LEGEND", 9, UITheme.COLOR_BRASS_PALE, false)
		legend_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		legend_kicker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(legend_kicker)
		var hall_id := str(entry.get("hall_id", "")).to_upper()
		var hall_id_label := UITheme.make_label(hall_id, 10, UITheme.COLOR_BRASS_GLOW, false)
		hall_id_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(hall_id_label)
		var person_name := MercenaryData.display_name_from(entry)
		var name_label := UITheme.make_display_label(person_name, 26, UITheme.COLOR_BONE, true)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(name_label)
		var origin: Variant = entry.get("origin", {})
		var origin_label := str((origin as Dictionary).get("label", "")) if typeof(origin) == TYPE_DICTIONARY else ""
		var diamond := UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.46), 1)
		sv.add_child(diamond)
		var keepsake_line := CompanyDisplay.keepsake_label(str(entry.get("keepsake", "")), era)
		var sub := UITheme.make_label("%s  ·  %s\n%s  ·  %s" % [
			origin_label, CompanyDisplay.recruit_tier_label(str(entry.get("recruit_tier", "")), era),
			CompanyDisplay.side_label(era, side), hall_id,
		], 11, UITheme.COLOR_BRASS_PALE, true)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(sub)
		var text_label := UITheme.make_label(_hall_entry_text(entry, "hall"), 11, Color(0.86, 0.85, 0.78, 0.90), true)
		text_label.name = "HallLegendText_%d" % i
		text_label.add_theme_constant_override("line_spacing", 2)
		sv.add_child(text_label)
		var keepsake_label := UITheme.make_label("KEEPSAKE  ·  %s" % keepsake_line, 10, UITheme.COLOR_BRASS_GLOW, true)
		keepsake_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(keepsake_label)
	if hall.is_empty():
		var empty_panel := UITheme.make_field_sheet("plaque", 18)
		empty_panel.name = "HallAlcoveEmptyPanel"
		empty_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_hall_alcove.add_child(empty_panel)
		var empty_col := VBoxContainer.new()
		empty_col.alignment = BoxContainer.ALIGNMENT_CENTER
		empty_col.add_theme_constant_override("separation", 8)
		empty_panel.add_child(empty_col)
		var empty_glyph := UITheme.make_glyph("star", 42.0, UITheme.COLOR_BRASS_PALE, 0.52)
		empty_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty_col.add_child(empty_glyph)
		var empty_title := UITheme.make_display_label("The wall awaits its first Legend", 22, UITheme.COLOR_BONE, true)
		empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_col.add_child(empty_title)
		var empty := UITheme.make_label("Retire a LEGEND-ELECT mercenary from SECTION → ROSTER to place a plaque here.", UITheme.FONT_SMALL, Color(0.72, 0.72, 0.64, 0.82), true)
		empty.name = "HallAlcoveEmpty"
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_col.add_child(empty)

	_clear_children(_roll_box)
	var memorial := GameState.memorial()
	if memorial.is_empty():
		_roll_box.add_child(UITheme.make_label("No fallen mercenaries recorded.", 11, Color(0.68, 0.70, 0.64, 0.72), false))
	for i in range(memorial.size()):
		if typeof(memorial[i]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = memorial[i] as Dictionary
		var label := UITheme.make_label(_hall_entry_text(entry, "memorial"), 11, Color(0.90, 0.84, 0.76, 0.90), true)
		label.name = "RollEntry_%d" % i
		_roll_box.add_child(label)
	_clear_children(_veterans_box)
	var vets := GameState.veterans()
	if vets.is_empty():
		_veterans_box.add_child(UITheme.make_label("No veterans mustered out yet.", 11, UITheme.COLOR_PAPER_MUTED, false))
	for i in range(vets.size()):
		if typeof(vets[i]) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = vets[i] as Dictionary
		var label := UITheme.make_label(_hall_entry_text(entry, "veteran"), 11, UITheme.COLOR_PAPER_INK, true)
		label.name = "VeteranEntry_%d" % i
		_veterans_box.add_child(label)
	_fund_label.text = "BENEVOLENT FUND £%d  ·  PATRON: %s  ·  donations in £25 increments; never converts back to cash" % [
		GameState.benevolent_fund_total(), GameState.patron_tier().to_upper(),
	]
	_clear_children(_legacy_box)
	var owned := GameState.legacy_fixtures()
	for fixture_id in CompanyDisplay.fixture_ids(era):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_legacy_box.add_child(row)
		var is_owned := owned.has(fixture_id)
		var cost := CompanyDisplay.fixture_cost(fixture_id, era)
		var line := UITheme.make_label("%s  ·  £%d  ·  %s" % [
			CompanyDisplay.fixture_label(fixture_id, era), cost, "OWNED" if is_owned else "cosmetic fixture",
		], 11, UITheme.COLOR_PAPER_INK if is_owned else UITheme.COLOR_PAPER_MUTED, false)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(line)
		var buy := UITheme.make_button("BUY", "ink", Vector2(64.0, 28.0))
		buy.name = "BuyFixture_%s" % fixture_id
		UITheme.style_ink_button(buy, false)
		buy.disabled = is_owned or GameState.company_funds() < cost
		buy.pressed.connect(_on_buy_fixture_pressed.bind(fixture_id))
		row.add_child(buy)
	_hall_feedback_label.text = _hall_feedback
	_set_hall_previews_active(_selected_section_pane == "hall")

func _hall_entry_text(entry: Dictionary, kind: String) -> String:
	var era := GameState.active_era_id()
	var origin: Variant = entry.get("origin", {})
	var origin_label := str((origin as Dictionary).get("label", "")) if typeof(origin) == TYPE_DICTIONARY else ""
	var record: Variant = entry.get("record", {})
	var record_map: Dictionary = record as Dictionary if typeof(record) == TYPE_DICTIONARY else {}
	var scars_count := 0
	if typeof(entry.get("scars", null)) == TYPE_ARRAY:
		scars_count = (entry["scars"] as Array).size()
	var deed_labels: Array[String] = []
	for deed_id in DeedsRules.distinct_deed_ids(entry):
		deed_labels.append(CompanyDisplay.deed_label(str(deed_id)))
	var deed_text := "none" if deed_labels.is_empty() else " · ".join(deed_labels)
	var retired_era := str(entry.get("retired_era_id", entry.get("killed_era_id", era)))
	var side := str(entry.get("retired_side", entry.get("killed_side", EraContext.default_side(era))))
	var side_text := "%s / %s" % [str(retired_era).to_upper(), CompanyDisplay.side_label(str(retired_era), side).to_upper()]
	if kind == "hall":
		return "HALL OF FAME LEGEND · %s — %s · %s · tier %s · extracted %d/%d hard · scars %d · deeds: %s · pension £%d · keepsake %s · %s · retired cycle %s" % [
			MercenaryData.display_name_from(entry), origin_label, side_text,
			CompanyDisplay.recruit_tier_label(str(entry.get("recruit_tier", "")), str(retired_era)),
			int(record_map.get("extracted", 0)), int(record_map.get("hard_extracted", 0)),
			scars_count, deed_text, int(entry.get("pension_paid", 0)),
			CompanyDisplay.keepsake_label(str(entry.get("keepsake", "")), str(retired_era)),
			str(entry.get("hall_id", "")).to_upper(), str(entry.get("retired_cycle", 0)),
		]
	if kind == "memorial":
		var mark := " · FELL BEFORE RETIREMENT" if bool(entry.get("legend_elect", false)) else ""
		return "%s — %s · %s · %s%s · tier at death %s · deeds: %s · kit lost" % [
			MercenaryData.display_name_from(entry), origin_label, side_text,
			str(entry.get("killed_mission_id", entry.get("killed_contract_id", ""))),
			mark, str(entry.get("legend_tier_at_death", "NONE")), deed_text,
		]
	return "%s — %s · %s · tier %s · extracted %d/%d hard · scars %d · deeds: %s · pension £%d · veterans" % [
		MercenaryData.display_name_from(entry), origin_label, side_text,
		CompanyDisplay.recruit_tier_label(str(entry.get("recruit_tier", "")), str(retired_era)),
		int(record_map.get("extracted", 0)), int(record_map.get("hard_extracted", 0)),
		scars_count, deed_text, int(entry.get("pension_paid", 0)),
	]


func _on_donate_pressed() -> void:
	if GameState.donate_to_fund(25):
		_hall_feedback = "Donated £25 to the Benevolent Fund."
	else:
		_hall_feedback = "Need £25 in the ledger to donate."
	_refresh_after_state_change()


func _on_buy_fixture_pressed(fixture_id: String) -> void:
	if GameState.buy_legacy_fixture(fixture_id):
		_hall_feedback = "Acquired %s." % CompanyDisplay.fixture_label(fixture_id)
	else:
		_hall_feedback = "Fixture unavailable."
	_refresh_after_state_change()


# ----------------------------------------------------------------------- LAN

func _build_lan_page(page: VBoxContainer) -> void:
	_lobby_panel = LobbyPanel.new()
	_lobby_panel.name = "LobbyPanel"
	_lobby_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_panel.show_back_buttons = false
	page.add_child(_lobby_panel)
	_lobby_panel.ensure_ready()
	_lobby_panel.name = "LobbyPanel"
	_lobby_panel.mission_launch_requested.connect(_on_lobby_mission_launch)
	_lobby_panel.lobby_updated.connect(_on_lobby_updated)


func _refresh_lan() -> void:
	if _lobby_panel != null:
		_lobby_panel.set_page_active(true)
		_lobby_panel.refresh_all()


func _on_lobby_updated() -> void:
	if _active_tab == "lan":
		_refresh_chrome()


func _on_lobby_mission_launch() -> void:
	UITheme.change_scene(self, "res://game/src/ui/loading.tscn")


func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _retire_modal != null and _retire_modal.visible:
			_close_retirement_modal()
			get_viewport().set_input_as_handled()
