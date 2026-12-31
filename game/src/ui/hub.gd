extends Control

## Simplified three-tab company shell: DEPLOY / MERCENARIES / LAN.
##
## Visual-first with progressive disclosure: compact visual entries
## (high-resolution 3D busts) + one selected expanded dossier/hero per page.
## Internal tab/pane ids stay stable for flow requests; visible labels read
## MERCENARIES / ROSTER / HIRING / HALL. Co-op "Section Coverage" / Section
## Work terminology is kept as the co-op system name.

const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")
const HoldButtonScript = preload("res://game/src/ui/hold_button.gd")
const InkStampScript = preload("res://game/src/ui/ink_stamp.gd")
const PaperStyleScript = preload("res://game/src/ui/paper_style.gd")
const ShowroomScript = preload("res://game/src/ui/mercenary_showroom.gd")

const TABS: Array[String] = ["deploy", "section", "lan"]
const TAB_LABELS: Dictionary = {"deploy": "DEPLOY", "section": "MERCENARIES", "lan": "LAN"}
const TAB_GLYPHS: Dictionary = {"deploy": "deploy", "section": "mercenaries", "lan": "multiplayer"}
const SECTION_PANES: Array[String] = ["roster", "hiring", "hall"]
const SECTION_PANE_LABELS: Dictionary = {"roster": "ROSTER", "hiring": "HIRING", "hall": "HALL"}
const HALL_MODES: Array[String] = ["hall", "roll", "veterans", "legacy"]
const HALL_MODE_LABELS: Dictionary = {
	"hall": "HALL OF FAME",
	"roll": "ROLL OF HONOUR",
	"veterans": "VETERANS",
	"legacy": "LEGACY",
}

var _content := ContentService.new()
var _active_tab := ""
var _root: VBoxContainer = null
var _pages_root: VBoxContainer = null
var _pages: Dictionary = {}
var _page_built: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _ledger_chip: PanelContainer = null
var _era_context_label: Label = null
var _help_overlay = null

# Deploy
var _orders: Array[ContractData] = []
var _selected_order_index: int = -1
var _muster_uuid: String = ""
var _kit_preview_side: String = ""
var _orders_marker: String = ""
var _order_map: Control = null
var _orders_box: VBoxContainer = null
var _order_sheet_kicker: Label = null
var _order_sheet_title: Label = null
var _order_sheet_meta: Label = null
var _order_detail_label: Label = null
var _muster_row: VBoxContainer = null
var _muster_showroom = null
var _muster_name_label: Label = null
var _muster_meta_label: Label = null
var _muster_traits_label: Label = null
var _muster_kit_label: Label = null
var _muster_soft_label: Label = null
var _muster_empty_label: Label = null
var _muster_hover_label: Label = null
var _kit_toggle_btn: Button = null
var _kit_drawer_layer: Control = null
var _focus_restore: Control = null
var _kit_close_btn: Button = null
var _kit_preview_title: Label = null
var _kit_side_btn: Button = null
var _kit_items_label: Label = null
var _kit_mods_label: Label = null
var _kit_caps_label: Label = null
var _kit_soft_label: Label = null
var _kit_visual_label: Label = null
var _deploy_btn: Button = null
var _deploy_hint: Label = null

# Mercenaries / roster
var _selected_section_pane: String = "roster"
var _section_tab_buttons: Dictionary = {}
var _section_panes: Dictionary = {}
var _dossier_uuid: String = ""
var _dossier_side: String = ""
var _roster_bays_row: VBoxContainer = null
var _roster_hover_label: Label = null
var _dossier_panel: PanelContainer = null
var _dossier_showroom = null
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
var _company_summary_label: Label = null
var _ledger_modal: Control = null
var _ledger_list: VBoxContainer = null
var _journal_list: VBoxContainer = null
var _ledger_modal_open: bool = false

# Hiring
var _hiring_mode: String = "free"
var _hiring_mode_buttons: Dictionary = {}
var _hiring_free_panel: Control = null
var _hiring_notice_panel: Control = null
var _intake_row: VBoxContainer = null
var _notice_cards_row: VBoxContainer = null
var _notice_tier_buttons: Dictionary = {}
var _notice_pattern_option: OptionButton = null
var _post_notice_btn: Button = null
var _notice_reason_label: Label = null
var _hiring_feedback_label: Label = null
var _emergency_label: Label = null
var _hiring_quick_info: Label = null
var _candidate_showroom = null
var _candidate_detail_panel: PanelContainer = null
var _candidate_detail_kicker: Label = null
var _candidate_detail_name: Label = null
var _candidate_detail_meta: Label = null
var _candidate_detail_traits: Label = null
var _candidate_detail_kit: Label = null
var _candidate_detail_hint: Label = null
var _hiring_tier: String = "contractor"
var _hiring_pattern: String = ""
var _hiring_feedback: String = ""
var _selected_candidate_source: String = "intake"
var _selected_candidate_index: int = 0
var _candidate_cache: Array = []

# Hall
var _hall_mode: String = "hall"
var _hall_tab_buttons: Dictionary = {}
var _hall_views: Dictionary = {}
var _hall_selected_kind: String = "hall"
var _hall_selected_index: int = 0
var _hall_alcove: VBoxContainer = null
var _hall_showroom = null
var _hall_detail_name: Label = null
var _hall_detail_meta: Label = null
var _hall_detail_text: Label = null
var _hall_quick_info: Label = null
var _hall_roll_box: VBoxContainer = null
var _hall_roll_showroom = null
var _hall_roll_detail: Label = null
var _hall_veterans_box: VBoxContainer = null
var _hall_veterans_showroom = null
var _hall_veterans_detail: Label = null
var _legacy_box: VBoxContainer = null
var _fund_label: Label = null
var _hall_feedback_label: Label = null
var _hall_feedback: String = ""
var _hall_entries_cache: Array = []
var _memorial_cache: Array = []
var _veterans_cache: Array = []

# LAN / help / modal
var _lobby_panel: LobbyPanel = null
var _dossier_feedback: String = ""
var _retirement_merc_uuid: String = ""
var _retirement_merc_name: String = ""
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
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	_root = VBoxContainer.new()
	_root.name = "CommandShellRoot"
	_root.add_theme_constant_override("separation", 2)
	margin.add_child(_root)
	_build_command_header()
	_root.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.22), 1))
	var tab_bar := HBoxContainer.new()
	tab_bar.name = "TabBar"
	tab_bar.add_theme_constant_override("separation", 8)
	_root.add_child(tab_bar)
	for tab_id in TABS:
		var tab_btn := UITheme.make_button(str(TAB_LABELS[tab_id]), "nav", Vector2(0.0, 38.0))
		tab_btn.name = "Tab_%s" % tab_id
		tab_btn.focus_mode = Control.FOCUS_ALL
		tab_btn.pressed.connect(_switch_tab.bind(tab_id, true))
		tab_bar.add_child(tab_btn)
		_tab_buttons[tab_id] = tab_btn
	var tab_hint_spacer := Control.new()
	tab_hint_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hint_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_bar.add_child(tab_hint_spacer)
	var tab_hint := UITheme.make_label("1 DEPLOY  ·  2 MERCENARIES  ·  3 LAN", 11, Color(0.66, 0.70, 0.64, 0.72), false)
	tab_hint.name = "TabHotkeyHint"
	tab_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_bar.add_child(tab_hint)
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
	_build_kit_drawer()
	_build_ledger_modal()
	UITheme.play_entrance(_root, 0.0, 0.16)


func _build_command_header() -> void:
	var header := HBoxContainer.new()
	header.name = "ScreenHeader"
	header.add_theme_constant_override("separation", 10)
	_root.add_child(header)
	var logo_tex := load("res://game/assets/logo.svg")
	if logo_tex is Texture2D:
		var logo := TextureRect.new()
		logo.name = "HeaderLogo"
		logo.texture = logo_tex as Texture2D
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(36.0, 36.0)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(logo)
	else:
		var emblem := UITheme.make_emblem(36.0, UITheme.COLOR_BRASS_GLOW, 0.92)
		emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(emblem)
	var brand := VBoxContainer.new()
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.add_theme_constant_override("separation", 0)
	brand.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(brand)
	var era := GameState.active_era_id()
	var kicker := UITheme.make_label(EraContext.copy(era, "company_kicker", StoryCopy.COMPANY_KICKER), 9, Color(0.80, 0.74, 0.53, 0.88), false)
	kicker.name = "HeaderKicker"
	brand.add_child(kicker)
	var title := UITheme.make_display_label(EraContext.copy(era, "title", "COMMAND POST"), 25, UITheme.COLOR_BONE, false)
	title.name = "HeaderTitle"
	brand.add_child(title)
	var context_col := VBoxContainer.new()
	context_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	context_col.add_theme_constant_override("separation", 2)
	header.add_child(context_col)
	_era_context_label = UITheme.make_label("", 9, Color(0.75, 0.78, 0.72, 0.78), false)
	_era_context_label.name = "EraContextLabel"
	_era_context_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	context_col.add_child(_era_context_label)
	var chip_row := HBoxContainer.new()
	chip_row.alignment = BoxContainer.ALIGNMENT_END
	chip_row.add_theme_constant_override("separation", 7)
	context_col.add_child(chip_row)
	_ledger_chip = UITheme.make_chip("LEDGER £0 · MERCENARIES 0/3", UITheme.COLOR_GOLD)
	_ledger_chip.name = "LedgerChip"
	chip_row.add_child(_ledger_chip)
	for item in [
		["SettingsButton", "SETTINGS", "res://game/src/ui/settings.tscn"],
		["ProfileButton", "PROFILE", "res://game/src/ui/profile.tscn"],
	]:
		var btn := UITheme.make_ghost_button(str(item[1]), Vector2(0.0, 32.0), Color(0.82, 0.83, 0.77, 0.78))
		btn.name = str(item[0])
		btn.add_theme_font_size_override("font_size", 11)
		var path := str(item[2])
		btn.pressed.connect(func() -> void: UITheme.change_scene(self, path))
		chip_row.add_child(btn)
	var help_btn := UITheme.make_ghost_button("MANUAL", Vector2(0.0, 32.0), Color(0.82, 0.83, 0.77, 0.78))
	help_btn.name = "HelpButton"
	help_btn.add_theme_font_size_override("font_size", 11)
	help_btn.pressed.connect(_open_help)
	chip_row.add_child(help_btn)
	var menu_btn := UITheme.make_ghost_button("MENU", Vector2(0.0, 32.0), Color(0.82, 0.83, 0.77, 0.78))
	menu_btn.name = "MenuButton"
	menu_btn.add_theme_font_size_override("font_size", 11)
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


func _build_kit_drawer() -> void:
	_kit_drawer_layer = Control.new()
	_kit_drawer_layer.name = "KitDrawerLayer"
	_kit_drawer_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kit_drawer_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_kit_drawer_layer.visible = false
	add_child(_kit_drawer_layer)
	var dim := ColorRect.new()
	dim.name = "KitDrawerDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.016, 0.013, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_close_kit_drawer()
	)
	_kit_drawer_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kit_drawer_layer.add_child(center)
	var kit_panel := UITheme.make_field_sheet("board", 18)
	kit_panel.name = "KitPreviewPanel"
	kit_panel.custom_minimum_size = Vector2(620.0, 0.0)
	kit_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(kit_panel)
	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 4)
	kit_panel.add_child(kv)
	var kit_head := HBoxContainer.new()
	kit_head.add_theme_constant_override("separation", 8)
	kv.add_child(kit_head)
	_kit_preview_title = UITheme.make_label("KIT & CAPABILITIES", 13, UITheme.COLOR_BRASS_GLOW, false)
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
	_kit_close_btn = UITheme.make_ghost_button("CLOSE", Vector2(72.0, 26.0), UITheme.COLOR_BRASS_GLOW)
	_kit_close_btn.name = "CloseKitDrawer"
	_kit_close_btn.add_theme_font_size_override("font_size", 10)
	_kit_close_btn.pressed.connect(_close_kit_drawer)
	kit_head.add_child(_kit_close_btn)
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
	var risk_label := UITheme.make_label("Read-only · Resolves per order side/era · Kit and bonded mods are lost if killed.", 10, UITheme.COLOR_EMBER, true)
	risk_label.name = "KitRiskNote"
	kv.add_child(risk_label)


func _remember_focus() -> void:
	var vp := get_viewport()
	if vp != null:
		_focus_restore = vp.gui_get_focus_owner() as Control


func _restore_focus() -> void:
	if _focus_restore != null and is_instance_valid(_focus_restore):
		UITheme.request_focus(_focus_restore)
	_focus_restore = null


func _open_kit_drawer() -> void:
	if _kit_drawer_layer != null:
		_remember_focus()
		_kit_drawer_layer.visible = true
		UITheme.request_focus(_kit_close_btn)


func _close_kit_drawer() -> void:
	if _kit_drawer_layer != null:
		_kit_drawer_layer.visible = false
		_restore_focus()


func _build_ledger_modal() -> void:
	_ledger_modal = Control.new()
	_ledger_modal.name = "LedgerModal"
	_ledger_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ledger_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_ledger_modal.visible = false
	add_child(_ledger_modal)
	var dim := ColorRect.new()
	dim.name = "LedgerModalDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.016, 0.013, 0.66)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_close_ledger_modal()
	)
	_ledger_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ledger_modal.add_child(center)
	var panel := UITheme.make_field_sheet("paper", 20)
	panel.name = "LedgerModalPanel"
	panel.custom_minimum_size = Vector2(680.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var title := UITheme.make_display_label("Company Ledger", 27, UITheme.COLOR_PAPER_INK, false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_btn := UITheme.make_ghost_button("CLOSE", Vector2(76.0, 28.0), UITheme.COLOR_PAPER_INK)
	close_btn.name = "CloseLedgerButton"
	close_btn.add_theme_font_size_override("font_size", 10)
	close_btn.pressed.connect(_close_ledger_modal)
	head.add_child(close_btn)
	col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var ledger_title := UITheme.make_label("LEDGER ENTRIES", 10, UITheme.COLOR_PAPER_RED, false)
	ledger_title.name = "LedgerPanel"
	col.add_child(ledger_title)
	var ledger_scroll := ScrollContainer.new()
	ledger_scroll.name = "LedgerModalScroll"
	ledger_scroll.custom_minimum_size = Vector2(0.0, 170.0)
	ledger_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(ledger_scroll)
	_ledger_list = VBoxContainer.new()
	_ledger_list.name = "LedgerList"
	_ledger_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ledger_list.add_theme_constant_override("separation", 3)
	ledger_scroll.add_child(_ledger_list)
	col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.24), 1))
	var journal_title := UITheme.make_label("FIELD JOURNAL", 10, UITheme.COLOR_PAPER_RED, false)
	journal_title.name = "JournalPanel"
	col.add_child(journal_title)
	var journal_scroll := ScrollContainer.new()
	journal_scroll.name = "JournalModalScroll"
	journal_scroll.custom_minimum_size = Vector2(0.0, 150.0)
	journal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(journal_scroll)
	_journal_list = VBoxContainer.new()
	_journal_list.name = "JournalList"
	_journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_list.add_theme_constant_override("separation", 3)
	journal_scroll.add_child(_journal_list)


func _open_ledger_modal() -> void:
	_ledger_modal_open = true
	if _ledger_modal != null:
		_remember_focus()
		_refresh_company_lists()
		_ledger_modal.visible = true
		UITheme.request_focus(_ledger_modal.find_child("CloseLedgerButton", true, false) as Control)


func _close_ledger_modal() -> void:
	_ledger_modal_open = false
	if _ledger_modal != null:
		_ledger_modal.visible = false
	_restore_focus()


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
	dim.color = Color(0.012, 0.016, 0.013, 0.74)
	_retire_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_retire_modal.add_child(center)
	var panel := UITheme.make_field_sheet("paper", 24)
	panel.name = "RetireModalPanel"
	panel.custom_minimum_size = Vector2(780.0, 0.0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	panel.add_child(col)
	var kicker := UITheme.make_label("MERCENARY ADMINISTRATION  ·  FINAL MUSTER", 10, UITheme.COLOR_PAPER_RED, false)
	kicker.name = "RetireModalKicker"
	col.add_child(kicker)
	_retire_modal_title = UITheme.make_display_label("RETIRE MERCENARY", 30, UITheme.COLOR_PAPER_INK, true)
	_retire_modal_title.name = "RetireModalTitle"
	col.add_child(_retire_modal_title)
	var warning := UITheme.make_label("Irreversible. Retirement removes the mercenary from the roster and frees one roster slot.", 13, UITheme.COLOR_PAPER_RED, true)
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
	var death_risk := UITheme.make_label("Keep serving instead: Legend-Elect stays deployable; death sends them to the Roll of Honour, not the Hall, forfeiting Hall and pension.", 12, UITheme.COLOR_PAPER_RED, true)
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
	btn.add_theme_font_size_override("font_size", 20)
	var active_color := Color(0.955, 0.905, 0.770, 1.0)
	var idle_color := Color(0.660, 0.695, 0.640, 0.78)
	for state in ["font_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, active_color if active else idle_color)
	btn.add_theme_color_override("font_hover_color", Color(0.94, 0.89, 0.75, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.43, 0.6))
	btn.tooltip_text = ("Current tab: " if active else "Open ") + str(TAB_LABELS.get(tab_id, btn.text))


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
				return _post_notice_btn if _hiring_mode == "notice" else null
			if _selected_section_pane == "roster" and _treat_btn != null and not _treat_btn.disabled:
				return _treat_btn
			if _selected_section_pane == "roster" and _retire_btn != null and not _retire_btn.disabled:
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
	_close_kit_drawer()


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


func _active_side() -> String:
	if _kit_preview_side != "":
		return _kit_preview_side
	if _selected_order_index >= 0 and _selected_order_index < _orders.size():
		return _orders[_selected_order_index].player_side
	return EraContext.default_side(GameState.active_era_id())


func _make_showroom(node_name: String, framing: String = "full") -> MercenaryShowroom3D:
	var show = ShowroomScript.new()
	show.name = node_name
	show.set_framing(framing)
	show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	show.size_flags_vertical = Control.SIZE_EXPAND_FILL
	show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return show


func _compact_entry_style(selected: bool, accent: Color, base_bg: Color = Color(0.22, 0.17, 0.10, 0.10), dark_surface: bool = false) -> Dictionary:
	var normal := StyleBoxFlat.new()
	normal.bg_color = base_bg if selected else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = Color(0.74, 0.63, 0.40, 0.24) if dark_surface else Color(0.22, 0.18, 0.11, 0.26)
	normal.border_width_left = 3 if selected else 0
	if selected:
		normal.border_color = accent
	normal.content_margin_left = 6.0
	normal.content_margin_right = 6.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.82, 0.70, 0.42, 0.16) if dark_surface else Color(0.22, 0.17, 0.10, 0.20)
	hover.border_color = accent
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = accent
	focus.set_border_width_all(2)
	focus.expand_margin_left = 1.0
	focus.expand_margin_right = 1.0
	focus.expand_margin_top = 1.0
	focus.expand_margin_bottom = 1.0
	return {"normal": normal, "hover": hover, "focus": focus}


func _apply_entry_styles(btn: Button, styles: Dictionary) -> void:
	btn.add_theme_stylebox_override("normal", styles["normal"])
	btn.add_theme_stylebox_override("hover", styles["hover"])
	btn.add_theme_stylebox_override("pressed", styles["hover"])
	btn.add_theme_stylebox_override("focus", styles["focus"])


func _make_compact_merc_button(node_name: String, person: Dictionary, era: String, side: String, selected: bool, bust_size: Vector2 = Vector2(54.0, 64.0), dark_surface: bool = false) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(0.0, bust_size.y + 10.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.tooltip_text = "%s - %s" % [MercenaryData.display_name_from(person), CompanyDisplay.fit_text(person)]
	var accent := Color(0.86, 0.72, 0.44) if dark_surface else IdentityRules.side_accent(side).darkened(0.12)
	_apply_entry_styles(btn, _compact_entry_style(selected, accent, Color(0.76, 0.64, 0.38, 0.16) if dark_surface else Color(0.22, 0.17, 0.10, 0.10), dark_surface))
	btn.set_meta("selected", selected)
	btn.set_meta("merc_uuid", str(person.get("uuid", "")))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 3)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	btn.add_child(margin)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)
	var bust = _make_showroom("EntryShowroom", "bust")
	bust.custom_minimum_size = bust_size
	bust.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bust.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bust.set_merc_dict(person, side, era, "bust", "guard")
	row.add_child(bust)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_theme_constant_override("separation", 6)
	col.add_child(name_row)
	var name_color := (Color(0.96, 0.86, 0.62) if selected else UITheme.COLOR_BONE) if dark_surface else (UITheme.COLOR_PAPER_RED if selected else UITheme.COLOR_PAPER_INK)
	var name_label := UITheme.make_display_label(MercenaryData.display_name_from(person), 16, name_color, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(name_label)
	var legend_tier := DeedsRules.legend_tier(person, RecruitmentRules.rules_catalog())
	if legend_tier != "NONE" or bool(person.get("wounded", false)):
		var badge_text := "LEGEND" if legend_tier != "NONE" else "WOUNDED"
		var badge := UITheme.make_label(badge_text, 9, UITheme.COLOR_BRASS_PALE if dark_surface else UITheme.COLOR_PAPER_RED, false)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_row.add_child(badge)
	var kit_raw: Variant = person.get("kit", {})
	var kit_map: Dictionary = kit_raw as Dictionary if typeof(kit_raw) == TYPE_DICTIONARY else {}
	var pattern_id := str(kit_map.get("pattern_id", "line"))
	var tier_id := str(kit_map.get("tier", "issue"))
	var role_line := "%s · %s · %s" % [
		CompanyDisplay.pattern_label(pattern_id, era),
		CompanyDisplay.tier_label(tier_id, era),
		"70 HP" if bool(person.get("wounded", false)) else "100 HP",
	]
	var summary := UITheme.make_label(role_line, 10, Color(0.78, 0.80, 0.74, 0.90) if dark_surface else UITheme.COLOR_PAPER_MUTED, false)
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary.clip_text = true
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(summary)
	return btn


# ---------------------------------------------------------------------------
# DEPLOY
# ---------------------------------------------------------------------------

func _build_deploy_page(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 6)
	var body := HBoxContainer.new()
	body.name = "DeployBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	page.add_child(body)

	# Left: operations map + compact order rows.
	var left := UITheme.make_field_sheet("map", 18)
	left.name = "OrdersBoard"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.98
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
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
	var board_title := UITheme.make_display_label("Operations Board", 27, UITheme.COLOR_PAPER_INK, false)
	head_col.add_child(board_title)
	var step_hint := UITheme.make_label("SELECT A CONTRACT", 9, UITheme.COLOR_PAPER_RED, false)
	step_hint.name = "DeployStepHint"
	step_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_head.add_child(step_hint)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.34), 1))
	var map_panel := Control.new()
	map_panel.name = "OperationsMapPanel"
	map_panel.custom_minimum_size = Vector2(0.0, 180.0)
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_child(map_panel)
	if EraContext.theme_for(era).map_renderer == "trench_sector":
		var tmap := TacticalMap.new()
		tmap.name = "OperationsMap"
		tmap.custom_minimum_size = Vector2(0.0, 180.0)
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
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.26), 1))
	_orders_box = VBoxContainer.new()
	_orders_box.name = "OrdersCards"
	_orders_box.add_theme_constant_override("separation", 3)
	lv.add_child(_orders_box)

	# Right: order sheet + selected merc showroom + compact selector + single CTA.
	var right := VBoxContainer.new()
	right.name = "DeployRightColumn"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.08
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	var top_row := HBoxContainer.new()
	top_row.name = "DeployTopRow"
	top_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override("separation", 6)
	right.add_child(top_row)
	var order_sheet := UITheme.make_field_sheet("paper", 16)
	order_sheet.name = "OrderSheet"
	order_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	order_sheet.size_flags_stretch_ratio = 1.0
	top_row.add_child(order_sheet)
	var ov := VBoxContainer.new()
	ov.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ov.add_theme_constant_override("separation", 3)
	order_sheet.add_child(ov)
	_order_sheet_kicker = UITheme.make_label("FIELD ORDER", 9, UITheme.COLOR_PAPER_RED, false)
	_order_sheet_kicker.name = "OrderSheetKicker"
	ov.add_child(_order_sheet_kicker)
	_order_sheet_title = UITheme.make_display_label("", 25, UITheme.COLOR_PAPER_INK, true)
	_order_sheet_title.name = "OrderSheetTitle"
	ov.add_child(_order_sheet_title)
	_order_sheet_meta = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_order_sheet_meta.name = "OrderSheetMeta"
	ov.add_child(_order_sheet_meta)
	ov.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	_order_detail_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_order_detail_label.name = "OrderDetail"
	_order_detail_label.add_theme_constant_override("line_spacing", 1)
	ov.add_child(_order_detail_label)
	ov.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var muster_panel := VBoxContainer.new()
	muster_panel.name = "MusterPanel"
	muster_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	muster_panel.add_theme_constant_override("separation", 3)
	ov.add_child(muster_panel)
	var muster_header := HBoxContainer.new()
	muster_header.name = "MusterHeader"
	muster_header.add_theme_constant_override("separation", 8)
	muster_panel.add_child(muster_header)
	var muster_title := UITheme.make_display_label("Muster", 19, UITheme.COLOR_PAPER_INK, false)
	muster_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	muster_header.add_child(muster_title)
	var muster_hint := UITheme.make_label("WHO GOES OVER THE TOP?", 9, UITheme.COLOR_PAPER_MUTED, false)
	muster_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	muster_header.add_child(muster_hint)
	_muster_empty_label = UITheme.make_label("No mercenaries mustered. Draft a free volunteer in MERCENARIES → HIRING.", 12, UITheme.COLOR_PAPER_RED, true)
	_muster_empty_label.name = "MusterEmptyLabel"
	_muster_empty_label.visible = false
	muster_panel.add_child(_muster_empty_label)
	_muster_name_label = UITheme.make_display_label("", 25, UITheme.COLOR_PAPER_INK, true)
	_muster_name_label.name = "MusterHeroName"
	muster_panel.add_child(_muster_name_label)
	_muster_meta_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_muster_meta_label.name = "MusterHeroMeta"
	muster_panel.add_child(_muster_meta_label)
	_muster_traits_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_muster_traits_label.name = "MusterHeroTraits"
	_muster_traits_label.add_theme_constant_override("line_spacing", 0)
	muster_panel.add_child(_muster_traits_label)
	_muster_kit_label = UITheme.make_label("", 10, UITheme.COLOR_PAPER_MUTED, true)
	_muster_kit_label.name = "MusterHeroKit"
	muster_panel.add_child(_muster_kit_label)
	_muster_soft_label = UITheme.make_label("", 10, UITheme.COLOR_PAPER_RED, true)
	_muster_soft_label.name = "MusterHeroSoftRoles"
	muster_panel.add_child(_muster_soft_label)
	var muster_air := Control.new()
	muster_air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	muster_panel.add_child(muster_air)
	_muster_hover_label = UITheme.make_label("", 10, UITheme.COLOR_PAPER_MUTED, true)
	_muster_hover_label.name = "MusterQuickInfo"
	muster_panel.add_child(_muster_hover_label)
	ov.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.22), 1))
	# Compact visual roster selector anchored at the foot of the order sheet.
	_muster_row = VBoxContainer.new()
	_muster_row.name = "MusterRow"
	_muster_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_muster_row.add_theme_constant_override("separation", 4)
	ov.add_child(_muster_row)
	var showroom_wrap := VBoxContainer.new()
	showroom_wrap.name = "DeployShowroomWrap"
	showroom_wrap.custom_minimum_size = Vector2(300.0, 0.0)
	showroom_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showroom_wrap.add_theme_constant_override("separation", 0)
	top_row.add_child(showroom_wrap)
	_muster_showroom = _make_showroom("DeployMercShowroom", "full")
	_muster_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_muster_showroom.custom_minimum_size = Vector2(300.0, 300.0)
	showroom_wrap.add_child(_muster_showroom)
	var action_row := HBoxContainer.new()
	action_row.name = "DeployActionRow"
	action_row.add_theme_constant_override("separation", 8)
	right.add_child(action_row)
	_kit_toggle_btn = UITheme.make_ghost_button("KIT & CAPABILITIES", Vector2(180.0, 34.0), UITheme.COLOR_BRASS_GLOW)
	_kit_toggle_btn.name = "KitDetailsToggle"
	_kit_toggle_btn.tooltip_text = "Show resolved kit, mods and soft roles"
	_kit_toggle_btn.add_theme_font_size_override("font_size", 10)
	_kit_toggle_btn.pressed.connect(_open_kit_drawer)
	action_row.add_child(_kit_toggle_btn)
	_deploy_hint = UITheme.make_label("", 11, UITheme.COLOR_BONE, false)
	_deploy_hint.name = "DeployHint"
	_deploy_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_deploy_hint.clip_text = true
	_deploy_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action_row.add_child(_deploy_hint)
	_deploy_btn = UITheme.make_button("DEPLOY", "ink_primary", Vector2(166.0, 42.0))
	_deploy_btn.name = "DeployButton"
	UITheme.style_ink_button(_deploy_btn, true)
	_deploy_btn.add_theme_font_override("font", UITheme.display_font())
	_deploy_btn.add_theme_font_size_override("font_size", 19)
	_deploy_btn.pressed.connect(_deploy_selected)
	action_row.add_child(_deploy_btn)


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
		btn.custom_minimum_size = Vector2(0.0, 44.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_ALL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%02d   %s  ·  %s  ·  %s\nFEE %s  ·  OPTIONAL %s  ·  %s" % [
			i + 1,
			str(c.label).to_upper(),
			ContractRules.side_short_label(c),
			ContractRules.risk_label(c),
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
			_order_detail_label.text = "%s  -  %s\nFEE %s  ·  OPTIONAL %s" % [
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
	normal.bg_color = Color(0.22, 0.17, 0.10, 0.12) if selected else Color(0.0, 0.0, 0.0, 0.0)
	normal.border_width_bottom = 1
	normal.border_color = accent if selected else Color(0.22, 0.18, 0.11, 0.28)
	normal.border_width_left = 3 if selected else 0
	normal.content_margin_left = 8.0
	normal.content_margin_right = 6.0
	normal.content_margin_top = 3.0
	normal.content_margin_bottom = 3.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.17, 0.10, 0.17)
	hover.border_color = accent
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = accent
	focus.set_border_width_all(2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_font_size_override("font_size", 12)
	var ink := UITheme.COLOR_PAPER_INK if not selected else UITheme.COLOR_PAPER_RED.darkened(0.10)
	for state in ["font_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, ink)
	btn.add_theme_color_override("font_hover_color", UITheme.COLOR_PAPER_RED)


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


func _muster_summary_line(person: Dictionary, side: String, era: String) -> String:
	var kit_raw: Variant = person.get("kit", {})
	var kit_map: Dictionary = kit_raw as Dictionary if typeof(kit_raw) == TYPE_DICTIONARY else {}
	var pattern_id := str(kit_map.get("pattern_id", "line"))
	var tier_id := str(kit_map.get("tier", "issue"))
	var trait_labels: Array[String] = []
	for trait_id in CompanyDisplay.ordered_traits(person):
		trait_labels.append(CompanyDisplay.trait_label(str(trait_id)))
	var trait_text := " · ".join(trait_labels) if not trait_labels.is_empty() else "no traits"
	return "%s  ·  %s %s  ·  %s" % [CompanyDisplay.fit_text(person), CompanyDisplay.pattern_label(pattern_id, era), CompanyDisplay.tier_label(tier_id, era), trait_text]


func _rebuild_muster() -> void:
	if _muster_row == null:
		return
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
		if _muster_hover_label != null:
			_muster_hover_label.text = ""
		if _muster_showroom != null:
			_muster_showroom.clear_merc()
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
		_muster_meta_label.text = "%s  ·  %s  ·  %s" % [str(origin_map.get("label", "")), badge, CompanyDisplay.fit_text(person)]
	if _muster_traits_label != null:
		_muster_traits_label.text = CompanyDisplay.trait_compact_lines(person).replace("\n", "   ")
	var resolved := GameState.resolve_merc_kit(person, side, era)
	if _muster_kit_label != null:
		var labels_raw: Variant = resolved.get("labels", [])
		_muster_kit_label.text = "ISSUE: %s" % ("  ·  ".join(labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else []))
	if _muster_soft_label != null:
		var soft_raw: Variant = resolved.get("soft_labels", [])
		_muster_soft_label.text = "SOFT ROLES: %s" % CompanyDisplay.soft_labels_text(soft_raw as Array if typeof(soft_raw) == TYPE_ARRAY else [])
	if _muster_hover_label != null:
		_muster_hover_label.text = "Click a mercenary below to change the muster."
	if _muster_showroom != null:
		_muster_showroom.set_merc_dict(person, side, era, "full", "weary" if bool(person.get("wounded", false)) else "guard")
	for i in range(GameState.max_roster_size()):
		if i < roster.size():
			var roster_person: Dictionary = roster[i] as Dictionary
			var uuid := str(roster_person.get("uuid", ""))
			var selector := _make_compact_merc_button("MusterCard_%s" % uuid, roster_person, era, side, uuid == _muster_uuid, Vector2(36.0, 44.0))
			selector.pressed.connect(_on_muster_selected.bind(uuid))
			selector.mouse_entered.connect(_on_muster_hover.bind(uuid, era, side))
			selector.focus_entered.connect(_on_muster_hover.bind(uuid, era, side))
			_muster_row.add_child(selector)
		else:
			var open := UITheme.make_button("OPEN SLOT  -  DRAFT IN HIRING", "ghost", Vector2(0.0, 30.0))
			open.name = "MusterOpenSlot_%d" % i
			open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			open.alignment = HORIZONTAL_ALIGNMENT_LEFT
			open.add_theme_font_size_override("font_size", 9)
			open.add_theme_color_override("font_color", UITheme.COLOR_PAPER_MUTED)
			open.add_theme_color_override("font_hover_color", UITheme.COLOR_PAPER_RED)
			open.pressed.connect(_switch_tab.bind("section", true))
			_muster_row.add_child(open)


func _on_muster_hover(uuid: String, era: String, side: String) -> void:
	if _muster_hover_label == null:
		return
	var person := GameState.get_merc_dict(uuid)
	if person.is_empty():
		return
	_muster_hover_label.text = "%s  -  %s" % [MercenaryData.display_name_from(person), _muster_summary_line(person, side, era)]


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
		_kit_preview_title.text = "KIT & CAPABILITIES  ·  NO MERCENARY SELECTED"
		_kit_items_label.text = "-"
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
	_kit_preview_title.text = "KIT & CAPABILITIES  ·  %s  ·  %s" % [MercenaryData.display_name_from(person), str(resolved.get("pattern_label", "")).to_upper()]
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
		hint = "Select a contract"
	elif GameState.get_merc_dict(_muster_uuid).is_empty():
		hint = "Pick who goes over the top"
	else:
		hint = "Deploys only %s" % MercenaryData.display_name_from(GameState.get_merc_dict(_muster_uuid))
	_deploy_hint.text = hint


func _deploy_selected() -> void:
	var contract := _selected_order()
	if contract == null or GameState.get_merc_dict(_muster_uuid).is_empty():
		return
	GameState.select_merc(_muster_uuid, false)
	GameState.start_mission(contract, _muster_uuid)
	UITheme.change_scene(self, "res://game/src/ui/loading.tscn")


# ---------------------------------------------------------------------------
# MERCENARIES (internal id: section)
# ---------------------------------------------------------------------------

func _build_section_page(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 2)
	var sub_bar := HBoxContainer.new()
	sub_bar.name = "SectionTabs"
	sub_bar.add_theme_constant_override("separation", 12)
	page.add_child(sub_bar)
	for pane in SECTION_PANES:
		var btn := UITheme.make_button(str(SECTION_PANE_LABELS[pane]), "nav", Vector2(0.0, 32.0))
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
			btn.add_theme_font_size_override("font_size", 16)
			btn.add_theme_color_override("font_color", Color(0.955, 0.905, 0.770, 1.0) if id == pane else Color(0.70, 0.73, 0.67, 0.74))
			btn.add_theme_color_override("font_hover_color", Color(0.94, 0.89, 0.75, 1.0))
			btn.add_theme_color_override("font_focus_color", Color(0.955, 0.905, 0.770, 1.0))
	_apply_backdrop_mode()
	if refresh:
		_refresh_section()


func _refresh_section() -> void:
	match _selected_section_pane:
		"roster":
			_refresh_roster()
		"hiring":
			_refresh_hiring()
		"hall":
			_refresh_hall()


func _build_roster_pane(root: VBoxContainer) -> void:
	root.add_theme_constant_override("separation", 6)
	var body := HBoxContainer.new()
	body.name = "RosterBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	# Left: compact visual muster roll.
	var bays_panel := UITheme.make_field_sheet("paper", 14)
	bays_panel.name = "RosterBaysPanel"
	bays_panel.custom_minimum_size = Vector2(310.0, 0.0)
	bays_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(bays_panel)
	var bays_v := VBoxContainer.new()
	bays_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bays_v.add_theme_constant_override("separation", 4)
	bays_panel.add_child(bays_v)
	var roster_head := HBoxContainer.new()
	roster_head.add_theme_constant_override("separation", 8)
	bays_v.add_child(roster_head)
	var roster_title := UITheme.make_display_label("Muster Roll", 24, UITheme.COLOR_PAPER_INK, false)
	roster_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_head.add_child(roster_title)
	var roster_hint := UITheme.make_label("ROSTER 1-3", 9, UITheme.COLOR_PAPER_MUTED, false)
	roster_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	roster_head.add_child(roster_hint)
	_company_summary_label = UITheme.make_label("LEDGER £0 · MERCENARIES 0/3", 10, UITheme.COLOR_PAPER_MUTED, true)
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
	_roster_bays_row.add_theme_constant_override("separation", 4)
	roster_scroll.add_child(_roster_bays_row)
	var roster_air := Control.new()
	roster_air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bays_v.add_child(roster_air)
	_roster_hover_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_roster_hover_label.name = "RosterQuickInfo"
	bays_v.add_child(_roster_hover_label)
	var ledger_btn := UITheme.make_button("LEDGER & JOURNAL", "ink", Vector2(0.0, 32.0))
	ledger_btn.name = "CompanyLedgerButton"
	UITheme.style_ink_button(ledger_btn, false)
	ledger_btn.add_theme_font_size_override("font_size", 11)
	ledger_btn.pressed.connect(_open_ledger_modal)
	bays_v.add_child(ledger_btn)

	# Right: expanded visual dossier composition around the selected 3D hero.
	_dossier_panel = UITheme.make_field_sheet("paper", 18)
	_dossier_panel.name = "DossierPanel"
	_dossier_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_dossier_panel)
	var dossier_row := HBoxContainer.new()
	dossier_row.name = "DossierLayout"
	dossier_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dossier_row.add_theme_constant_override("separation", 8)
	_dossier_panel.add_child(dossier_row)
	var dossier_scroll := ScrollContainer.new()
	dossier_scroll.name = "DossierScroll"
	dossier_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dossier_scroll.size_flags_stretch_ratio = 1.08
	dossier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dossier_row.add_child(dossier_scroll)
	var dv := VBoxContainer.new()
	dv.name = "DossierInfo"
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 4)
	dossier_scroll.add_child(dv)
	var dossier_top := HBoxContainer.new()
	dossier_top.add_theme_constant_override("separation", 8)
	dv.add_child(dossier_top)
	var dossier_name_col := VBoxContainer.new()
	dossier_name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_name_col.add_theme_constant_override("separation", 0)
	dossier_top.add_child(dossier_name_col)
	var dossier_kicker := UITheme.make_label("MERCENARY DOSSIER  ·  JANUS COMPANY", 9, UITheme.COLOR_PAPER_RED, false)
	dossier_name_col.add_child(dossier_kicker)
	_dossier_name = UITheme.make_display_label("DOSSIER", 32, UITheme.COLOR_PAPER_INK, true)
	_dossier_name.name = "DossierName"
	dossier_name_col.add_child(_dossier_name)
	var dossier_side_col := VBoxContainer.new()
	dossier_side_col.add_theme_constant_override("separation", 2)
	dossier_top.add_child(dossier_side_col)
	_dossier_stamp = InkStampScript.new()
	_dossier_stamp.name = "DossierStamp"
	dossier_side_col.add_child(_dossier_stamp)
	_dossier_side_btn = UITheme.make_ghost_button("SIDE", Vector2(84.0, 24.0), UITheme.COLOR_PAPER_INK)
	_dossier_side_btn.name = "DossierSideToggle"
	_dossier_side_btn.add_theme_font_size_override("font_size", 10)
	_dossier_side_btn.add_theme_color_override("font_hover_color", UITheme.COLOR_PAPER_RED)
	_dossier_side_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_dossier_side_btn.pressed.connect(_cycle_dossier_side)
	dossier_side_col.add_child(_dossier_side_btn)
	_dossier_meta = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_dossier_meta.name = "DossierMeta"
	_dossier_meta.add_theme_constant_override("line_spacing", 1)
	dv.add_child(_dossier_meta)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	_dossier_traits = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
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
	_treat_btn = UITheme.make_button("TREAT £15", "ink", Vector2(112.0, 34.0))
	_treat_btn.name = "TreatButton"
	UITheme.style_ink_button(_treat_btn, false)
	_treat_btn.add_theme_font_size_override("font_size", 11)
	_treat_btn.pressed.connect(_on_treat_pressed)
	action_row.add_child(_treat_btn)
	_retire_btn = UITheme.make_button("RETIRE", "ink", Vector2(96.0, 34.0))
	_retire_btn.name = "RetireButton"
	UITheme.style_ink_button(_retire_btn, false)
	_retire_btn.add_theme_font_size_override("font_size", 11)
	_retire_btn.pressed.connect(_open_retirement_modal.bind(false))
	action_row.add_child(_retire_btn)
	_retire_legend_btn = UITheme.make_button("RETIRE AS LEGEND", "ink_primary", Vector2(164.0, 34.0))
	_retire_legend_btn.name = "RetireLegendButton"
	UITheme.style_ink_button(_retire_legend_btn, true)
	_retire_legend_btn.add_theme_font_size_override("font_size", 11)
	_retire_legend_btn.pressed.connect(_open_retirement_modal.bind(true))
	action_row.add_child(_retire_legend_btn)
	_retire_blocked_label = UITheme.make_label("", 10, UITheme.COLOR_PAPER_RED, true)
	_retire_blocked_label.name = "RetireBlockedReason"
	dv.add_child(_retire_blocked_label)
	_dossier_feedback_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_GREEN, true)
	_dossier_feedback_label.name = "DossierFeedback"
	dv.add_child(_dossier_feedback_label)
	_dossier_showroom = _make_showroom("DossierShowroom", "full")
	_dossier_showroom.name = "DossierShowroom"
	_dossier_showroom.custom_minimum_size = Vector2(280.0, 360.0)
	_dossier_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dossier_showroom.size_flags_stretch_ratio = 0.92
	dossier_row.add_child(_dossier_showroom)


func _refresh_roster() -> void:
	if _roster_bays_row == null:
		return
	var era := GameState.active_era_id()
	var side := _dossier_side if _dossier_side != "" else EraContext.default_side(era)
	var roster := GameState.roster_dicts()
	if _dossier_uuid == "" or GameState.get_merc_dict(_dossier_uuid).is_empty():
		_dossier_uuid = GameState.selected_merc_uuid if not GameState.get_merc_dict(GameState.selected_merc_uuid).is_empty() else (str((roster[0] as Dictionary).get("uuid", "")) if not roster.is_empty() else "")
	if _dossier_side == "":
		_dossier_side = EraContext.default_side(era)
	_company_summary_label.text = "LEDGER £%d · MERCENARIES %d/%d" % [GameState.company_funds(), roster.size(), GameState.max_roster_size()]
	_clear_children(_roster_bays_row)
	for i in range(GameState.max_roster_size()):
		if i < roster.size():
			var person: Dictionary = roster[i] as Dictionary
			var uuid := str(person.get("uuid", ""))
			var card := _make_compact_merc_button("RosterBay_%s" % uuid, person, era, _dossier_side, uuid == _dossier_uuid)
			card.pressed.connect(_on_dossier_selected.bind(uuid))
			card.mouse_entered.connect(_on_roster_hover.bind(uuid, era, _dossier_side))
			card.focus_entered.connect(_on_roster_hover.bind(uuid, era, _dossier_side))
			_roster_bays_row.add_child(card)
		else:
			var open := UITheme.make_button("OPEN SLOT  ·  DRAFT IN HIRING", "ghost", Vector2(0.0, 58.0))
			open.name = "RosterOpenBay_%d" % i
			open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			open.add_theme_font_size_override("font_size", 11)
			open.add_theme_color_override("font_color", UITheme.COLOR_PAPER_MUTED)
			open.add_theme_color_override("font_hover_color", UITheme.COLOR_PAPER_RED)
			open.pressed.connect(_on_open_slot_pressed)
			_roster_bays_row.add_child(open)
	_roster_hover_label.text = "Click a mercenary to expand their dossier."
	_refresh_dossier()
	_refresh_company_lists()


func _on_open_slot_pressed() -> void:
	_switch_section_pane("hiring", true)


func _on_roster_hover(uuid: String, era: String, side: String) -> void:
	if _roster_hover_label == null:
		return
	var person := GameState.get_merc_dict(uuid)
	if person.is_empty():
		return
	var trait_labels: Array[String] = []
	for trait_id in CompanyDisplay.ordered_traits(person):
		trait_labels.append(CompanyDisplay.trait_label(str(trait_id)))
	_roster_hover_label.text = "%s  -  %s" % [MercenaryData.display_name_from(person), _muster_summary_line(person, side, era)]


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
		_dossier_meta.text = "Draft a free volunteer in MERCENARIES → HIRING."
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
		if _dossier_showroom != null:
			_dossier_showroom.clear_merc()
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
	_dossier_meta.text = "%s  ·  %s  ·  %s\n%s\n%s" % [
		str(origin_map.get("label", "")),
		CompanyDisplay.recruit_tier_label(str(person.get("recruit_tier", "")), era),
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
	_dossier_kit.text = "KIT (%s)  ·  %s\n%s\nMODS: %s\nCAPABILITIES: %s\nSOFT ROLES: %s\nResolves per side/era; lost if killed." % [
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
			_dossier_stamp.configure("DEPLOYED", UITheme.COLOR_PAPER_RED, 13, -5.0)
		elif bool(person.get("wounded", false)):
			_dossier_stamp.configure("WOUNDED", UITheme.COLOR_PAPER_RED, 14, -6.0)
		elif legend_tier == DeedsRules.LEGEND_TIER_ELECT:
			_dossier_stamp.configure("LEGEND-ELECT", UITheme.COLOR_PAPER_RED, 13, -5.0)
		else:
			_dossier_stamp.configure("FIT", UITheme.COLOR_PAPER_GREEN, 12, -5.0)
	if _dossier_showroom != null:
		_dossier_showroom.set_merc_dict(person, side, era, "full", "weary" if bool(person.get("wounded", false)) else "guard")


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
	if _ledger_list == null:
		return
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
	if _journal_list == null:
		return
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
	_dossier_feedback = "Wound treated - FIT at 100 HP." if ok else "Treatment unavailable."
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
	_remember_focus()
	_retire_modal.visible = true
	UITheme.request_focus(_retire_modal_hold_veteran)


func _close_retirement_modal() -> void:
	if _retire_modal != null:
		_retire_modal.visible = false
	_restore_focus()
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
		_dossier_feedback = "%s retired as %s - pension £%d." % [
			str(result.get("merc_name", "")), "LEGEND" if mode == "legend" else "VETERAN", pension,
		]
		if mode == "legend":
			_hall_feedback = "%s entered the Hall of Fame." % str(result.get("merc_name", ""))
	else:
		_dossier_feedback = "Retirement unavailable: %s." % str(result.get("reason", "blocked")).replace("_", " ")
	_refresh_after_state_change()


# ---------------------------------------------------------------------------
# HIRING
# ---------------------------------------------------------------------------

func _build_hiring_pane(root: VBoxContainer) -> void:
	root.add_theme_constant_override("separation", 4)
	var mode_bar := HBoxContainer.new()
	mode_bar.name = "HiringModeBar"
	mode_bar.add_theme_constant_override("separation", 8)
	root.add_child(mode_bar)
	for def in [["free", "VOLUNTEER DRAFT · FREE", "HiringModeFreeButton"], ["notice", "NOTICE BOARD · PAID", "HiringModeNoticeButton"]]:
		var btn := UITheme.make_button(str(def[1]), "nav", Vector2(0.0, 32.0))
		btn.name = str(def[2])
		btn.focus_mode = Control.FOCUS_ALL
		btn.pressed.connect(_set_hiring_mode.bind(str(def[0])))
		mode_bar.add_child(btn)
		_hiring_mode_buttons[str(def[0])] = btn
	var bar_spacer := Control.new()
	bar_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_bar.add_child(bar_spacer)
	_emergency_label = UITheme.make_label("", 10, UITheme.COLOR_PAPER_RED, false)
	_emergency_label.name = "EmergencyFloorLabel"
	_emergency_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_emergency_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_bar.add_child(_emergency_label)
	_hiring_feedback_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_GREEN, false)
	_hiring_feedback_label.name = "HiringFeedback"
	_hiring_feedback_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hiring_feedback_label.clip_text = true
	_hiring_feedback_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hiring_feedback_label.custom_minimum_size = Vector2(300.0, 0.0)
	_hiring_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hiring_feedback_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_bar.add_child(_hiring_feedback_label)
	var body := HBoxContainer.new()
	body.name = "HiringBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	# Left: compact list / mode controls on paper.
	var left := UITheme.make_field_sheet("paper", 16)
	left.name = "IntakePanel"
	left.custom_minimum_size = Vector2(390.0, 0.0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	left.add_child(lv)
	_hiring_free_panel = VBoxContainer.new()
	_hiring_free_panel.name = "HiringFreePanel"
	_hiring_free_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hiring_free_panel.add_theme_constant_override("separation", 4)
	lv.add_child(_hiring_free_panel)
	var intake_head := HBoxContainer.new()
	intake_head.name = "IntakeHeader"
	intake_head.add_theme_constant_override("separation", 8)
	_hiring_free_panel.add_child(intake_head)
	var intake_title_col := VBoxContainer.new()
	intake_title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intake_title_col.add_theme_constant_override("separation", 0)
	intake_head.add_child(intake_title_col)
	var intake_kicker := UITheme.make_label("FREE DRAFT  ·  3 VOLUNTEERS PER CYCLE", 9, UITheme.COLOR_PAPER_RED, false)
	intake_title_col.add_child(intake_kicker)
	var intake_title := UITheme.make_display_label("Volunteer Draft", 25, UITheme.COLOR_PAPER_INK, false)
	intake_title_col.add_child(intake_title)
	_hiring_free_panel.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.32), 1))
	var intake_scroll := ScrollContainer.new()
	intake_scroll.name = "IntakeScroll"
	intake_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	intake_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hiring_free_panel.add_child(intake_scroll)
	_intake_row = VBoxContainer.new()
	_intake_row.name = "IntakeRow"
	_intake_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intake_row.add_theme_constant_override("separation", 5)
	intake_scroll.add_child(_intake_row)

	_hiring_notice_panel = VBoxContainer.new()
	_hiring_notice_panel.name = "NoticeModePanel"
	_hiring_notice_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hiring_notice_panel.add_theme_constant_override("separation", 4)
	_hiring_notice_panel.visible = false
	lv.add_child(_hiring_notice_panel)
	var notice_panel := UITheme.make_field_sheet("board", 12)
	notice_panel.name = "NoticePanel"
	notice_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hiring_notice_panel.add_child(notice_panel)
	var nv := VBoxContainer.new()
	nv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nv.add_theme_constant_override("separation", 4)
	notice_panel.add_child(nv)
	var notice_kicker := UITheme.make_label("PAID NOTICE  ·  ONE PER CYCLE  ·  2 CANDIDATES", 9, UITheme.COLOR_BRASS_PALE, false)
	nv.add_child(notice_kicker)
	var notice_title := UITheme.make_display_label("Notice Board", 24, UITheme.COLOR_BONE, false)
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
		btn.custom_minimum_size = Vector2(0.0, 44.0)
		btn.focus_mode = Control.FOCUS_ALL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		var mild_tag := " · mild flaws only" if bool(entry.get("mild_flaws_only", false)) else ""
		btn.text = "%s  ·  £%d  ·  %d candidates%s\n%dP + %dF · mod %d%% · kit %d/%d/%d" % [
			str(entry.get("label", tier_id.capitalize())).to_upper(),
			int(entry.get("cost", 0)),
			int(entry.get("candidates", 2)),
			mild_tag,
			int(entry.get("positives", 1)),
			int(entry.get("flaws_min", 1)),
			int(entry.get("mod_chance_percent", 0)),
			int(odds.get("issue", 20)), int(odds.get("veteran", 50)), int(odds.get("signature", 30)),
		]
		btn.tooltip_text = "%s: %s" % [str(entry.get("label", tier_id)), str(entry.get("description", ""))]
		btn.pressed.connect(_on_notice_tier_pressed.bind(tier_id))
		tier_row.add_child(btn)
		_notice_tier_buttons[tier_id] = btn
	var pattern_row := HBoxContainer.new()
	pattern_row.name = "NoticePatternRow"
	pattern_row.add_theme_constant_override("separation", 6)
	nv.add_child(pattern_row)
	var pattern_label := UITheme.make_label("PATTERN", 9, UITheme.COLOR_BRASS_PALE, false)
	pattern_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pattern_row.add_child(pattern_label)
	_notice_pattern_option = OptionButton.new()
	_notice_pattern_option.name = "NoticePatternOption"
	_notice_pattern_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_pattern_option.focus_mode = Control.FOCUS_ALL
	_notice_pattern_option.add_theme_font_size_override("font_size", 11)
	_notice_pattern_option.item_selected.connect(_on_notice_pattern_selected)
	pattern_row.add_child(_notice_pattern_option)
	_post_notice_btn = UITheme.make_button("POST NOTICE", "primary", Vector2(0.0, 34.0))
	_post_notice_btn.name = "PostNoticeButton"
	_post_notice_btn.add_theme_font_size_override("font_size", 12)
	_post_notice_btn.pressed.connect(_on_post_notice_pressed)
	nv.add_child(_post_notice_btn)
	_notice_reason_label = UITheme.make_label("", 10, UITheme.COLOR_EMBER, true)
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
	_notice_cards_row.add_theme_constant_override("separation", 5)
	notice_cards_scroll.add_child(_notice_cards_row)

	_hiring_quick_info = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_hiring_quick_info.name = "HiringQuickInfo"
	lv.add_child(_hiring_quick_info)

	# Right: expanded selected-candidate visual composition.
	var right := HBoxContainer.new()
	right.name = "CandidateShowcase"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	body.add_child(right)
	_candidate_showroom = _make_showroom("HiringCandidateShowroom", "full")
	_candidate_showroom.custom_minimum_size = Vector2(260.0, 320.0)
	_candidate_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_candidate_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_candidate_showroom.size_flags_stretch_ratio = 1.04
	right.add_child(_candidate_showroom)
	_candidate_detail_panel = UITheme.make_field_sheet("paper", 16)
	_candidate_detail_panel.name = "CandidateDetailPanel"
	_candidate_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_candidate_detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_candidate_detail_panel.size_flags_stretch_ratio = 0.96
	right.add_child(_candidate_detail_panel)
	var dv := VBoxContainer.new()
	dv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 4)
	_candidate_detail_panel.add_child(dv)
	_candidate_detail_hint = UITheme.make_label("SELECT A CANDIDATE TO INSPECT", 10, UITheme.COLOR_PAPER_MUTED, false)
	dv.add_child(_candidate_detail_hint)
	_candidate_detail_kicker = UITheme.make_label("CANDIDATE", 9, UITheme.COLOR_PAPER_RED, false)
	dv.add_child(_candidate_detail_kicker)
	_candidate_detail_name = UITheme.make_display_label("", 28, UITheme.COLOR_PAPER_INK, true)
	_candidate_detail_name.name = "CandidateDetailName"
	dv.add_child(_candidate_detail_name)
	_candidate_detail_meta = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_candidate_detail_meta.name = "CandidateDetailMeta"
	dv.add_child(_candidate_detail_meta)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	_candidate_detail_traits = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_candidate_detail_traits.name = "CandidateDetailTraits"
	_candidate_detail_traits.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_candidate_detail_traits)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.22), 1))
	_candidate_detail_kit = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_candidate_detail_kit.name = "CandidateDetailKit"
	_candidate_detail_kit.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_candidate_detail_kit)


func _set_hiring_mode(mode: String) -> void:
	_hiring_mode = "notice" if mode == "notice" else "free"
	_selected_candidate_source = "intake" if _hiring_mode == "free" else "notice"
	_selected_candidate_index = 0
	_refresh_hiring()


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


func _style_hiring_mode(btn: Button, active: bool) -> void:
	if btn == null:
		return
	UITheme.style_button(btn, "nav_active" if active else "nav", UITheme.COLOR_GOLD)
	btn.add_theme_font_override("font", UITheme.display_font())
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color(0.955, 0.905, 0.770, 1.0) if active else Color(0.72, 0.75, 0.69, 0.80))
	btn.add_theme_color_override("font_hover_color", Color(0.94, 0.89, 0.75, 1.0))


func _refresh_hiring() -> void:
	if _intake_row == null:
		return
	var era := GameState.active_era_id()
	var side := _kit_preview_side if _kit_preview_side != "" else EraContext.default_side(era)
	for key in _hiring_mode_buttons.keys():
		_style_hiring_mode(_hiring_mode_buttons[key] as Button, str(key) == _hiring_mode)
	_hiring_free_panel.visible = _hiring_mode == "free"
	_hiring_notice_panel.visible = _hiring_mode == "notice"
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
	_hiring_feedback_label.tooltip_text = _hiring_feedback
	var roster_count := GameState.roster_dicts().size()
	var reason := GameState.post_notice_reason(_hiring_tier, _hiring_pattern)
	_post_notice_btn.disabled = reason != ""
	_notice_reason_label.text = reason
	_emergency_label.text = "EMERGENCY FREE REFILL" if roster_count == 0 else ""
	var intake := GameState.intake_candidates()
	var notice_list := GameState.notice_candidates()
	_candidate_cache = intake if _hiring_mode == "free" else notice_list
	if _selected_candidate_index >= _candidate_cache.size():
		_selected_candidate_index = 0
	_clear_children(_intake_row)
	if intake.is_empty():
		_intake_row.add_child(UITheme.make_label("No volunteers waiting this cycle.", 12, UITheme.COLOR_PAPER_MUTED, true))
	for i in range(intake.size()):
		if typeof(intake[i]) == TYPE_DICTIONARY:
			_intake_row.add_child(_build_candidate_row("IntakeCard_%d" % i, "SignIntakeButton_%d" % i, intake[i] as Dictionary, "intake", i, era, side))
	_clear_children(_notice_cards_row)
	if notice_list.is_empty():
		_notice_cards_row.add_child(UITheme.make_label("No notice posted. Pick a tier and pattern, then POST NOTICE.", 12, UITheme.COLOR_BRASS_PALE, true))
	else:
		var notice := GameState.notice_state()
		var notice_meta := UITheme.make_label("POSTED  ·  %s  ·  £%d  ·  %s" % [
			CompanyDisplay.recruit_tier_label(str(notice.get("tier", "")), era).to_upper(),
			int(notice.get("cost", 0)),
			CompanyDisplay.pattern_label(str(notice.get("pattern_choice", "")), era),
		], 10, UITheme.COLOR_BRASS_PALE, false)
		_notice_cards_row.add_child(notice_meta)
		for i in range(notice_list.size()):
			if typeof(notice_list[i]) == TYPE_DICTIONARY:
				_notice_cards_row.add_child(_build_candidate_row("NoticeCard_%d" % i, "SignNoticeButton_%d" % i, notice_list[i] as Dictionary, "notice", i, era, side))
	_refresh_candidate_detail(era, side)


func _build_candidate_row(node_name: String, sign_name: String, candidate: Dictionary, source: String, index: int, era: String, side: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "CandidateRow_%s_%d" % [source, index]
	row.add_theme_constant_override("separation", 6)
	var selected := source == _selected_candidate_source and index == _selected_candidate_index
	var pick := _make_compact_merc_button(node_name, candidate, era, side, selected, Vector2(44.0, 54.0), source == "notice")
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.pressed.connect(_select_candidate.bind(source, index))
	pick.mouse_entered.connect(_on_candidate_hover.bind(source, index, era, side))
	pick.focus_entered.connect(_on_candidate_hover.bind(source, index, era, side))
	row.add_child(pick)
	var sign_btn := UITheme.make_button("SIGN FREE" if source == "intake" else "SIGN", "ink_primary", Vector2(84.0, 36.0))
	sign_btn.name = sign_name
	sign_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UITheme.style_ink_button(sign_btn, true)
	sign_btn.add_theme_font_size_override("font_size", 11)
	var full := GameState.roster_dicts().size() >= GameState.max_roster_size()
	sign_btn.disabled = full
	sign_btn.tooltip_text = "Roster full (3/3)" if full else ("Sign free" if source == "intake" else "Sign candidate")
	sign_btn.pressed.connect(_on_sign_candidate.bind(source, index))
	row.add_child(sign_btn)
	return row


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
	normal.content_margin_left = 8.0
	normal.content_margin_right = 5.0
	normal.content_margin_top = 3.0
	normal.content_margin_bottom = 3.0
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


func _select_candidate(source: String, index: int) -> void:
	_selected_candidate_source = source
	_selected_candidate_index = index
	_refresh_hiring()


func _on_candidate_hover(source: String, index: int, era: String, side: String) -> void:
	if _hiring_quick_info == null:
		return
	var list: Array = GameState.intake_candidates() if source == "intake" else GameState.notice_candidates()
	if index < 0 or index >= list.size() or typeof(list[index]) != TYPE_DICTIONARY:
		return
	var candidate: Dictionary = list[index] as Dictionary
	_hiring_quick_info.text = "%s  -  %s" % [MercenaryData.display_name_from(candidate), _muster_summary_line(candidate, side, era)]


func _refresh_candidate_detail(era: String, side: String) -> void:
	if _candidate_showroom == null:
		return
	var list: Array = _candidate_cache
	if list.is_empty() or _selected_candidate_index < 0 or _selected_candidate_index >= list.size() or typeof(list[_selected_candidate_index]) != TYPE_DICTIONARY:
		_candidate_showroom.clear_merc()
		_candidate_detail_hint.visible = true
		_candidate_detail_hint.text = "No notice posted. Choose a tier and pattern." if _hiring_mode == "notice" else "Select a candidate to inspect."
		_candidate_detail_kicker.text = "CANDIDATE"
		_candidate_detail_name.text = ""
		_candidate_detail_meta.text = ""
		_candidate_detail_traits.text = ""
		_candidate_detail_kit.text = ""
		return
	var candidate: Dictionary = list[_selected_candidate_index] as Dictionary
	_candidate_detail_hint.visible = false
	_candidate_detail_kicker.text = ("FREE VOLUNTEER  ·  DRAFT" if _hiring_mode == "free" else "PAID NOTICE  ·  CANDIDATE")
	_candidate_detail_name.text = MercenaryData.display_name_from(candidate)
	var origin_raw: Variant = candidate.get("origin", {})
	var origin_map: Dictionary = origin_raw as Dictionary if typeof(origin_raw) == TYPE_DICTIONARY else {}
	var kit_raw: Variant = candidate.get("kit", {})
	var kit_map: Dictionary = kit_raw as Dictionary if typeof(kit_raw) == TYPE_DICTIONARY else {}
	var tier_text := CompanyDisplay.recruit_tier_label(str(candidate.get("recruit_tier", "")), era)
	_candidate_detail_meta.text = "%s  ·  %s  ·  %s\n%s" % [
		tier_text, CompanyDisplay.fit_text(candidate), CompanyDisplay.side_label(era, side),
		str(origin_map.get("background", "")),
	]
	var trait_lines: Array[String] = []
	for trait_id in CompanyDisplay.ordered_traits(candidate):
		trait_lines.append("[%s]  %s" % [CompanyDisplay.trait_kind_label(str(trait_id)), CompanyDisplay.trait_line(str(trait_id))])
	_candidate_detail_traits.text = "TRAITS\n" + "\n".join(trait_lines)
	var resolved := GameState.resolve_merc_kit(candidate, side, era)
	var labels_raw: Variant = resolved.get("labels", [])
	var mod_labels_raw: Variant = resolved.get("mod_labels", [])
	var mod_labels: Array = mod_labels_raw as Array if typeof(mod_labels_raw) == TYPE_ARRAY else []
	var pattern_id := str(kit_map.get("pattern_id", "line"))
	var tier_id := str(kit_map.get("tier", "issue"))
	var soft_raw_c: Variant = resolved.get("soft_labels", [])
	var soft_text_c := CompanyDisplay.soft_labels_text(soft_raw_c as Array if typeof(soft_raw_c) == TYPE_ARRAY else [])
	_candidate_detail_kit.text = "KIT  ·  %s  ·  %s\n%s\nMODS: %s\nSOFT ROLES: %s" % [
		CompanyDisplay.pattern_label(pattern_id, era),
		CompanyDisplay.tier_label(tier_id, era),
		"  ·  ".join(labels_raw as Array if typeof(labels_raw) == TYPE_ARRAY else []),
		"none" if mod_labels.is_empty() else "  ·  ".join(mod_labels),
		soft_text_c,
	]
	_candidate_showroom.set_merc_dict(candidate, side, era, "full", "guard")
	if _hiring_quick_info.text == "":
		_hiring_quick_info.text = "Click a candidate to expand their showroom and kit."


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
	_hiring_feedback = "Notice posted - %d candidates wait." % GameState.notice_candidates().size() if ok else "Notice could not be posted."
	_selected_candidate_source = "notice"
	_selected_candidate_index = 0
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
	_hiring_feedback = "Signed %s - welcome to the company." % MercenaryData.display_name_from(person)
	_refresh_after_state_change()


# ---------------------------------------------------------------------------
# HALL
# ---------------------------------------------------------------------------

func _build_hall_pane(root: VBoxContainer) -> void:
	root.add_theme_constant_override("separation", 4)
	var tab_bar := HBoxContainer.new()
	tab_bar.name = "HallTabs"
	tab_bar.add_theme_constant_override("separation", 10)
	root.add_child(tab_bar)
	for mode in HALL_MODES:
		var btn := UITheme.make_button(str(HALL_MODE_LABELS[mode]), "nav", Vector2(0.0, 30.0))
		btn.name = "HallTab_%s" % mode
		btn.focus_mode = Control.FOCUS_ALL
		btn.pressed.connect(_set_hall_mode.bind(mode))
		tab_bar.add_child(btn)
		_hall_tab_buttons[mode] = btn
	var tray := VBoxContainer.new()
	tray.name = "HallContentTray"
	tray.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(tray)
	for mode in HALL_MODES:
		var view := VBoxContainer.new()
		view.name = "HallView_%s" % mode
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		view.visible = false
		tray.add_child(view)
		_hall_views[mode] = view
	_build_hall_fame_view(_hall_views["hall"] as VBoxContainer)
	_build_hall_roll_view(_hall_views["roll"] as VBoxContainer)
	_build_hall_veterans_view(_hall_views["veterans"] as VBoxContainer)
	_build_hall_legacy_view(_hall_views["legacy"] as VBoxContainer)
	_set_hall_mode("hall")


func _set_hall_mode(mode: String) -> void:
	_hall_mode = mode if HALL_MODES.has(mode) else "hall"
	for id in HALL_MODES:
		var view := _hall_views.get(id) as Control
		if view != null:
			view.visible = id == _hall_mode
		var btn := _hall_tab_buttons.get(id) as Button
		if btn != null:
			UITheme.style_button(btn, "nav_active" if id == _hall_mode else "nav", UITheme.COLOR_GOLD)
			btn.add_theme_font_override("font", UITheme.display_font())
			btn.add_theme_font_size_override("font_size", 14)
			btn.add_theme_color_override("font_color", Color(0.955, 0.905, 0.770, 1.0) if id == _hall_mode else Color(0.72, 0.75, 0.69, 0.80))
			btn.add_theme_color_override("font_hover_color", Color(0.94, 0.89, 0.75, 1.0))
	if HALL_MODES.has(_hall_mode) and _hall_mode in ["hall", "roll", "veterans"]:
		_hall_selected_kind = _hall_mode
		_hall_selected_index = 0
	if _selected_section_pane == "hall":
		_refresh_hall()


func _build_hall_fame_view(view: VBoxContainer) -> void:
	view.add_theme_constant_override("separation", 4)
	var body := HBoxContainer.new()
	body.name = "HallBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	view.add_child(body)
	# Left compact visual list of featured legends.
	var list_panel := UITheme.make_field_sheet("board", 14)
	list_panel.name = "HallLegendListPanel"
	list_panel.custom_minimum_size = Vector2(300.0, 0.0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list_panel)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	list_panel.add_child(lv)
	var kicker := UITheme.make_label("COMPANY MEMORIAL  ·  KEPT IN TRUST", 9, UITheme.COLOR_BRASS_PALE, false)
	lv.add_child(kicker)
	var title := UITheme.make_display_label("Hall of Fame", 24, UITheme.COLOR_BONE, false)
	lv.add_child(title)
	lv.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.34), 1))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(scroll)
	_hall_alcove = VBoxContainer.new()
	_hall_alcove.name = "HallAlcove"
	_hall_alcove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_alcove.add_theme_constant_override("separation", 5)
	scroll.add_child(_hall_alcove)
	_hall_quick_info = UITheme.make_label("", 11, Color(0.74, 0.76, 0.70, 0.86), true)
	_hall_quick_info.name = "HallQuickInfo"
	lv.add_child(_hall_quick_info)
	# Right: selected hero showroom + parchment plaque detail.
	var showcase := HBoxContainer.new()
	showcase.name = "HallShowcase"
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_theme_constant_override("separation", 4)
	body.add_child(showcase)
	_hall_showroom = _make_showroom("HallMercShowroom", "full")
	_hall_showroom.custom_minimum_size = Vector2(260.0, 320.0)
	_hall_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(_hall_showroom)
	var detail := UITheme.make_field_sheet("paper", 16)
	detail.name = "HallDetailPanel"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(detail)
	var dv := VBoxContainer.new()
	dv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 4)
	detail.add_child(dv)
	var detail_kicker := UITheme.make_label("LEGEND PLAQUE  ·  KEPT IN TRUST", 9, UITheme.COLOR_PAPER_RED, false)
	dv.add_child(detail_kicker)
	_hall_detail_name = UITheme.make_display_label("", 28, UITheme.COLOR_PAPER_INK, true)
	_hall_detail_name.name = "HallDetailName"
	dv.add_child(_hall_detail_name)
	_hall_detail_meta = UITheme.make_label("", 11, UITheme.COLOR_PAPER_MUTED, true)
	_hall_detail_meta.name = "HallDetailMeta"
	dv.add_child(_hall_detail_meta)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	_hall_detail_text = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_hall_detail_text.name = "HallLegendText_0"
	_hall_detail_text.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_hall_detail_text)


func _build_hall_roll_view(view: VBoxContainer) -> void:
	view.add_theme_constant_override("separation", 4)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	view.add_child(body)
	var list_panel := UITheme.make_field_sheet("board", 14)
	list_panel.name = "RollPanel"
	list_panel.custom_minimum_size = Vector2(340.0, 0.0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list_panel)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	list_panel.add_child(lv)
	var kicker := UITheme.make_label("FELL BEFORE RETIREMENT", 9, Color(0.88, 0.58, 0.46, 0.92), false)
	lv.add_child(kicker)
	var title := UITheme.make_display_label("Roll of Honour", 24, UITheme.COLOR_BONE, false)
	lv.add_child(title)
	lv.add_child(UITheme.make_divider(Color(0.76, 0.42, 0.32, 0.40), 1))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(scroll)
	_hall_roll_box = VBoxContainer.new()
	_hall_roll_box.name = "RollOfHonourList"
	_hall_roll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_roll_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_hall_roll_box)
	var showcase := HBoxContainer.new()
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(showcase)
	_hall_roll_showroom = _make_showroom("RollShowroom", "full")
	_hall_roll_showroom.custom_minimum_size = Vector2(240.0, 300.0)
	_hall_roll_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_roll_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(_hall_roll_showroom)
	var detail := UITheme.make_field_sheet("paper", 16)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(detail)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	detail.add_child(dv)
	var dk := UITheme.make_label("MEMORIAL RECORD  ·  FALLEN", 9, UITheme.COLOR_PAPER_RED, false)
	dv.add_child(dk)
	var dt := UITheme.make_display_label("Roll of Honour", 24, UITheme.COLOR_PAPER_INK, false)
	dv.add_child(dt)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	_hall_roll_detail = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_hall_roll_detail.name = "RollDetailText"
	_hall_roll_detail.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_hall_roll_detail)


func _build_hall_veterans_view(view: VBoxContainer) -> void:
	view.add_theme_constant_override("separation", 4)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	view.add_child(body)
	var list_panel := UITheme.make_field_sheet("paper", 14)
	list_panel.name = "VeteransPanel"
	list_panel.custom_minimum_size = Vector2(340.0, 0.0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list_panel)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	list_panel.add_child(lv)
	var kicker := UITheme.make_label("RETIRED IN SERVICE", 9, UITheme.COLOR_PAPER_MUTED, false)
	lv.add_child(kicker)
	var title := UITheme.make_display_label("Veterans", 24, UITheme.COLOR_PAPER_INK, false)
	lv.add_child(title)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(scroll)
	_hall_veterans_box = VBoxContainer.new()
	_hall_veterans_box.name = "VeteransList"
	_hall_veterans_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_veterans_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_hall_veterans_box)
	var showcase := HBoxContainer.new()
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(showcase)
	_hall_veterans_showroom = _make_showroom("VeteranShowroom", "full")
	_hall_veterans_showroom.custom_minimum_size = Vector2(240.0, 300.0)
	_hall_veterans_showroom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hall_veterans_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(_hall_veterans_showroom)
	var detail := UITheme.make_field_sheet("paper", 16)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(detail)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	detail.add_child(dv)
	var dk := UITheme.make_label("VETERAN RECORD", 9, UITheme.COLOR_PAPER_RED, false)
	dv.add_child(dk)
	var dt := UITheme.make_display_label("Veterans", 24, UITheme.COLOR_PAPER_INK, false)
	dv.add_child(dt)
	dv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	_hall_veterans_detail = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_hall_veterans_detail.name = "VeteranDetailText"
	_hall_veterans_detail.add_theme_constant_override("line_spacing", 2)
	dv.add_child(_hall_veterans_detail)


func _build_hall_legacy_view(view: VBoxContainer) -> void:
	view.add_theme_constant_override("separation", 4)
	var panel := UITheme.make_field_sheet("paper", 18)
	panel.name = "LegacyPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(panel)
	var lv := VBoxContainer.new()
	lv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 5)
	panel.add_child(lv)
	var kicker := UITheme.make_label("COMPANY MEMORIAL  ·  COSMETIC ONLY", 9, UITheme.COLOR_PAPER_RED, false)
	lv.add_child(kicker)
	var title := UITheme.make_display_label("Legacy", 26, UITheme.COLOR_PAPER_INK, false)
	lv.add_child(title)
	_fund_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_fund_label.name = "BenevolentFundLabel"
	lv.add_child(_fund_label)
	var donate_row := HBoxContainer.new()
	donate_row.add_theme_constant_override("separation", 6)
	lv.add_child(donate_row)
	var donate_btn := UITheme.make_button("DONATE £25", "ink", Vector2(132.0, 32.0))
	donate_btn.name = "DonateFundButton"
	UITheme.style_ink_button(donate_btn, false)
	donate_btn.add_theme_font_size_override("font_size", 11)
	donate_btn.pressed.connect(_on_donate_pressed)
	donate_row.add_child(donate_btn)
	lv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.28), 1))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(scroll)
	_legacy_box = VBoxContainer.new()
	_legacy_box.name = "LegacyFixtures"
	_legacy_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legacy_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_legacy_box)
	_hall_feedback_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_GREEN, true)
	_hall_feedback_label.name = "HallFeedback"
	lv.add_child(_hall_feedback_label)


func _refresh_hall() -> void:
	if _hall_alcove == null:
		return
	var era := GameState.active_era_id()
	var default_side := EraContext.default_side(era)
	_hall_entries_cache = GameState.hall_of_fame()
	_memorial_cache = GameState.memorial()
	_veterans_cache = GameState.veterans()
	if _hall_selected_kind == "hall" and _hall_selected_index >= _hall_entries_cache.size():
		_hall_selected_index = maxi(0, _hall_entries_cache.size() - 1)
	# --- Hall of Fame compact list ---
	_clear_children(_hall_alcove)
	if _hall_entries_cache.is_empty():
		var empty_panel := UITheme.make_field_sheet("plaque", 16)
		empty_panel.name = "HallAlcoveEmptyPanel"
		empty_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_hall_alcove.add_child(empty_panel)
		var empty_col := VBoxContainer.new()
		empty_col.alignment = BoxContainer.ALIGNMENT_CENTER
		empty_col.add_theme_constant_override("separation", 8)
		empty_panel.add_child(empty_col)
		var empty_glyph := UITheme.make_glyph("star", 38.0, UITheme.COLOR_BRASS_PALE, 0.52)
		empty_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		empty_col.add_child(empty_glyph)
		var empty_title := UITheme.make_display_label("The wall awaits its first Legend", 20, UITheme.COLOR_BONE, true)
		empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_col.add_child(empty_title)
		var empty := UITheme.make_label("Retire a LEGEND-ELECT mercenary from MERCENARIES → ROSTER to place a plaque here.", 11, Color(0.72, 0.72, 0.64, 0.82), true)
		empty.name = "HallAlcoveEmpty"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_col.add_child(empty)
		if _hall_showroom != null:
			_hall_showroom.clear_merc()
		if _hall_detail_name != null:
			_hall_detail_name.text = "NO LEGENDS YET"
		if _hall_detail_meta != null:
			_hall_detail_meta.text = "Retire a Legend-Elect mercenary to place a plaque."
		if _hall_detail_text != null:
			_hall_detail_text.text = ""
	else:
		for i in range(mini(3, _hall_entries_cache.size())):
			if typeof(_hall_entries_cache[i]) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = _hall_entries_cache[i] as Dictionary
			var side := str(entry.get("retired_side", default_side))
			var selected := i == _hall_selected_index
			var slot := _make_compact_merc_button("HallAlcoveSlot_%d" % i, entry, era, side, selected, Vector2(44.0, 54.0), true)
			slot.pressed.connect(_select_hall_entry.bind("hall", i))
			slot.mouse_entered.connect(_on_hall_hover.bind("hall", i, era, side))
			slot.focus_entered.connect(_on_hall_hover.bind("hall", i, era, side))
			_hall_alcove.add_child(slot)
		_refresh_hall_detail()
	# --- Roll of Honour ---
	_clear_children(_hall_roll_box)
	if _memorial_cache.is_empty():
		_hall_roll_box.add_child(UITheme.make_label("No fallen mercenaries recorded.", 12, Color(0.68, 0.70, 0.64, 0.76), false))
		if _hall_roll_showroom != null:
			_hall_roll_showroom.clear_merc()
		if _hall_roll_detail != null:
			_hall_roll_detail.text = "No fallen mercenaries recorded."
	else:
		for i in range(_memorial_cache.size()):
			if typeof(_memorial_cache[i]) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = _memorial_cache[i] as Dictionary
			var side := str(entry.get("killed_side", default_side))
			var row := Button.new()
			row.name = "RollRow_%d" % i
			row.custom_minimum_size = Vector2(0.0, 54.0)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.focus_mode = Control.FOCUS_ALL
			row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var selected_roll := _hall_selected_kind == "roll" and _hall_selected_index == i
			_apply_entry_styles(row, _compact_entry_style(selected_roll, Color(0.76, 0.42, 0.32, 0.9), Color(0.76, 0.42, 0.32, 0.14)))
			var row_margin := MarginContainer.new()
			row_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			row_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_margin.add_theme_constant_override("margin_left", 6)
			row_margin.add_theme_constant_override("margin_right", 6)
			row_margin.add_theme_constant_override("margin_top", 4)
			row_margin.add_theme_constant_override("margin_bottom", 4)
			row.add_child(row_margin)
			var row_h := HBoxContainer.new()
			row_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_h.add_theme_constant_override("separation", 5)
			row_margin.add_child(row_h)
			var row_label := UITheme.make_label(_roll_compact_text(entry), 12, Color(0.90, 0.84, 0.76, 0.94), true)
			row_label.name = "RollEntry_%d" % i
			row_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_h.add_child(row_label)
			row.pressed.connect(_select_hall_entry.bind("roll", i))
			row.mouse_entered.connect(_on_hall_hover.bind("roll", i, era, side))
			row.focus_entered.connect(_on_hall_hover.bind("roll", i, era, side))
			_hall_roll_box.add_child(row)
		_refresh_roll_detail()
	# --- Veterans ---
	_clear_children(_hall_veterans_box)
	if _veterans_cache.is_empty():
		_hall_veterans_box.add_child(UITheme.make_label("No veterans mustered out yet.", 12, UITheme.COLOR_PAPER_MUTED, true))
		if _hall_veterans_showroom != null:
			_hall_veterans_showroom.clear_merc()
		if _hall_veterans_detail != null:
			_hall_veterans_detail.text = "No veterans mustered out yet."
	else:
		for i in range(_veterans_cache.size()):
			if typeof(_veterans_cache[i]) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = _veterans_cache[i] as Dictionary
			var side := str(entry.get("retired_side", default_side))
			var row := Button.new()
			row.name = "VeteranRow_%d" % i
			row.custom_minimum_size = Vector2(0.0, 48.0)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.focus_mode = Control.FOCUS_ALL
			row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var selected_vet := _hall_selected_kind == "veterans" and _hall_selected_index == i
			_apply_entry_styles(row, _compact_entry_style(selected_vet, Color(0.36, 0.28, 0.14, 0.9)))
			var row_margin := MarginContainer.new()
			row_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			row_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_margin.add_theme_constant_override("margin_left", 6)
			row_margin.add_theme_constant_override("margin_right", 6)
			row_margin.add_theme_constant_override("margin_top", 4)
			row_margin.add_theme_constant_override("margin_bottom", 4)
			row.add_child(row_margin)
			var row_label := UITheme.make_label("%s  ·  %s" % [MercenaryData.display_name_from(entry), CompanyDisplay.fit_text(entry).replace("FIT", "Veteran")], 12, UITheme.COLOR_PAPER_INK, false)
			row_label.name = "VeteranEntry_%d" % i
			row_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_margin.add_child(row_label)
			row.pressed.connect(_select_hall_entry.bind("veterans", i))
			row.mouse_entered.connect(_on_hall_hover.bind("veterans", i, era, side))
			row.focus_entered.connect(_on_hall_hover.bind("veterans", i, era, side))
			_hall_veterans_box.add_child(row)
		_refresh_veterans_detail()
	# --- Legacy ---
	_fund_label.text = "BENEVOLENT FUND  £%d  ·  PATRON: %s  ·  £25 increments, never converts to cash" % [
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
		], 12, UITheme.COLOR_PAPER_INK if is_owned else UITheme.COLOR_PAPER_MUTED, false)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(line)
		var buy := UITheme.make_button("BUY", "ink", Vector2(64.0, 28.0))
		buy.name = "BuyFixture_%s" % fixture_id
		UITheme.style_ink_button(buy, false)
		buy.disabled = is_owned or GameState.company_funds() < cost
		buy.pressed.connect(_on_buy_fixture_pressed.bind(fixture_id))
		row.add_child(buy)
	_hall_feedback_label.text = _hall_feedback


func _roll_compact_text(entry: Dictionary) -> String:
	var name := MercenaryData.display_name_from(entry)
	var suffix := "  ·  FELL BEFORE RETIREMENT" if bool(entry.get("legend_elect", false)) else ""
	return "%s  ·  kit lost%s" % [name, suffix]


func _select_hall_entry(kind: String, index: int) -> void:
	_hall_selected_kind = kind
	_hall_selected_index = index
	_refresh_hall()


func _on_hall_hover(kind: String, index: int, era: String, side: String) -> void:
	if _hall_quick_info == null:
		return
	var list: Array = _hall_entries_cache if kind == "hall" else (_memorial_cache if kind == "roll" else _veterans_cache)
	if index < 0 or index >= list.size() or typeof(list[index]) != TYPE_DICTIONARY:
		return
	var entry: Dictionary = list[index] as Dictionary
	_hall_quick_info.text = "%s  -  %s" % [MercenaryData.display_name_from(entry), _muster_summary_line(entry, side, era)]


func _refresh_hall_detail() -> void:
	if _hall_entries_cache.is_empty():
		return
	var entry: Dictionary = _hall_entries_cache[clampi(_hall_selected_index, 0, _hall_entries_cache.size() - 1)] as Dictionary
	var era := GameState.active_era_id()
	var side := str(entry.get("retired_side", EraContext.default_side(era)))
	_hall_detail_name.text = MercenaryData.display_name_from(entry)
	_hall_detail_meta.text = "%s  ·  %s  ·  %s" % [
		str(entry.get("hall_id", "")).to_upper(),
		CompanyDisplay.side_label(era, side),
		CompanyDisplay.keepsake_label(str(entry.get("keepsake", "")), era),
	]
	_hall_detail_text.text = _hall_entry_text(entry, "hall")
	_hall_showroom.set_merc_dict(entry, side, era, "full", "guard")
	if _hall_quick_info != null:
		_hall_quick_info.text = "Click a plaque to feature that Legend."


func _refresh_roll_detail() -> void:
	if _memorial_cache.is_empty() or _hall_roll_showroom == null:
		return
	var entry: Dictionary = _memorial_cache[clampi(_hall_selected_index, 0, _memorial_cache.size() - 1)] as Dictionary
	var era := GameState.active_era_id()
	var side := str(entry.get("killed_side", EraContext.default_side(era)))
	_hall_roll_detail.text = _hall_entry_text(entry, "memorial")
	_hall_roll_showroom.set_merc_dict(entry, side, era, "full", "weary")


func _refresh_veterans_detail() -> void:
	if _veterans_cache.is_empty() or _hall_veterans_showroom == null:
		return
	var entry: Dictionary = _veterans_cache[clampi(_hall_selected_index, 0, _veterans_cache.size() - 1)] as Dictionary
	var era := GameState.active_era_id()
	var side := str(entry.get("retired_side", EraContext.default_side(era)))
	_hall_veterans_detail.text = _hall_entry_text(entry, "veteran")
	_hall_veterans_showroom.set_merc_dict(entry, side, era, "full", "guard")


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
		return "HALL OF FAME LEGEND\n%s\n%s  ·  tier %s  ·  extracted %d/%d hard  ·  scars %d\nDeeds: %s\nPension £%d  ·  Keepsake %s  ·  %s  ·  retired cycle %s" % [
			origin_label, side_text,
			CompanyDisplay.recruit_tier_label(str(entry.get("recruit_tier", "")), str(retired_era)),
			int(record_map.get("extracted", 0)), int(record_map.get("hard_extracted", 0)),
			scars_count, deed_text, int(entry.get("pension_paid", 0)),
			CompanyDisplay.keepsake_label(str(entry.get("keepsake", "")), str(retired_era)),
			str(entry.get("hall_id", "")).to_upper(), str(entry.get("retired_cycle", 0)),
		]
	if kind == "memorial":
		var mark := " · FELL BEFORE RETIREMENT" if bool(entry.get("legend_elect", false)) else ""
		return "%s - %s\n%s · %s%s\nTier at death %s · Deeds: %s · Kit lost" % [
			MercenaryData.display_name_from(entry), origin_label, side_text,
			str(entry.get("killed_mission_id", entry.get("killed_contract_id", ""))), mark,
			str(entry.get("legend_tier_at_death", "NONE")), deed_text,
		]
	return "%s - %s\n%s · tier %s · extracted %d/%d hard · scars %d\nDeeds: %s · Pension £%d · Veterans" % [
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


# ---------------------------------------------------------------------------
# LAN
# ---------------------------------------------------------------------------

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
	var modal_open := (_kit_drawer_layer != null and _kit_drawer_layer.visible) or (_ledger_modal != null and _ledger_modal.visible) or (_retire_modal != null and _retire_modal.visible)
	if not modal_open and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key := event as InputEventKey
		var target := -1
		if key.keycode == KEY_1 and not key.ctrl_pressed:
			target = 0
		elif key.keycode == KEY_2 and not key.ctrl_pressed:
			target = 1
		elif key.keycode == KEY_3 and not key.ctrl_pressed:
			target = 2
		elif key.keycode == KEY_TAB and key.ctrl_pressed:
			var current := int(TABS.find(_active_tab))
			target = posmod(current + (-1 if key.shift_pressed else 1), TABS.size())
		if target >= 0 and target < TABS.size():
			_switch_tab(TABS[target], true)
			var vp := get_viewport()
			if vp != null:
				vp.set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel"):
		if _kit_drawer_layer != null and _kit_drawer_layer.visible:
			_close_kit_drawer()
			get_viewport().set_input_as_handled()
			return
		if _ledger_modal != null and _ledger_modal.visible:
			_close_ledger_modal()
			get_viewport().set_input_as_handled()
			return
		if _retire_modal != null and _retire_modal.visible:
			_close_retirement_modal()
			get_viewport().set_input_as_handled()
