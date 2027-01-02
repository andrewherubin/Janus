class_name LobbyPanel
extends VBoxContainer

## Simplified reusable ENet LAN lobby: compact signal panel on the left,
## visual squad muster (3D mercenary hero + compact roster lineup) on the
## right, and Section Coverage collapsed behind a disclosure toggle.

signal mission_launch_requested()
signal back_to_command_requested()
signal lobby_updated()

const MAX_SQUAD_SLOTS := 7
const DEFAULT_PORT := 7000
const ShowroomScript = preload("res://game/src/ui/mercenary_showroom.gd")

var show_back_buttons: bool = true
var _initialized: bool = false
var _lobby_root: VBoxContainer = null
var _status: Label
var _players: Label
var _address: LineEdit
var _name_edit: LineEdit
var _host_btn: Button
var _join_btn: Button
var _lock_btn: Button
var _start_btn: Button
var _disconnect_btn: Button
var _merc_summary_label: Label
var _coverage_label: Label
var _contract_label: Label
var _connection_chip: PanelContainer
var _squad_chip: PanelContainer
var _version_chip: PanelContainer
var _slots_box: VBoxContainer
var _host_info_edit: LineEdit
var _copy_host_btn: Button
var _merc_status_chip: PanelContainer
var _contract_panel: PanelContainer
var _fields_panel: PanelContainer
var _host_panel: PanelContainer
var _connect_buttons: HBoxContainer
var _connected_actions: VBoxContainer
var _idle_hero: PanelContainer
var _connected_panel: VBoxContainer
var _idle_showroom = null
var _hero_showroom = null
var _lineup_box: VBoxContainer = null
var _lineup_sig: String = ""
var _selected_merc_uuid: String = ""
var _idle_key: String = ""
var _hero_key: String = ""
var _coverage_panel: PanelContainer = null
var _coverage_toggle: Button = null
var _coverage_open: bool = false
var _quick_info: Label = null
var _lan_ip := "127.0.0.1"


func _ready() -> void:
	ensure_ready()


func ensure_ready() -> void:
	if _initialized:
		return
	_initialized = true
	_build_ui()
	if not SessionNet.lobby_changed.is_connected(_refresh):
		SessionNet.lobby_changed.connect(_refresh)
	if not SessionNet.session_error.is_connected(_on_error):
		SessionNet.session_error.connect(_on_error)
	if not SessionNet.mission_started.is_connected(_on_mission_started):
		SessionNet.mission_started.connect(_on_mission_started)
	_refresh_active_merc_card()
	_refresh()


func refresh_all() -> void:
	ensure_ready()
	_refresh_active_merc_card()
	_refresh()


func set_page_active(_active: bool) -> void:
	_status_label_pulse()


func _build_ui() -> void:
	name = "LobbyRoot"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_lan_ip = _local_lan_ip()

	var status_panel := PanelContainer.new()
	status_panel.name = "LobbyStatusPanel"
	var status_style := StyleBoxFlat.new()
	status_style.bg_color = Color(0.035, 0.045, 0.038, 0.60)
	status_style.border_width_bottom = 1
	status_style.border_color = Color(0.74, 0.63, 0.40, 0.32)
	status_style.content_margin_left = 8.0
	status_style.content_margin_right = 8.0
	status_style.content_margin_top = 3.0
	status_style.content_margin_bottom = 3.0
	status_panel.add_theme_stylebox_override("panel", status_style)
	add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	status_panel.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_BRASS_GLOW, 7.0))
	_status = UITheme.make_label("Ready", 11, UITheme.COLOR_BONE, false)
	_status.name = "LobbyStatus"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_row.add_child(_status)
	_connection_chip = UITheme.make_chip("OFFLINE", UITheme.COLOR_MUTED)
	_connection_chip.name = "ConnectionChip"
	_connection_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_connection_chip)
	_squad_chip = UITheme.make_chip("0/7", UITheme.COLOR_GOLD)
	_squad_chip.name = "SquadChip"
	_squad_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_squad_chip)
	_version_chip = UITheme.make_chip("v-", UITheme.COLOR_MUTED)
	_version_chip.name = "VersionChip"
	_version_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_version_chip)

	var body := HBoxContainer.new()
	body.name = "LobbyBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	add_child(body)

	# Left: compact field signal board.
	var left := UITheme.make_field_sheet("board", 16)
	left.name = "SessionPanel"
	left.custom_minimum_size = Vector2(340.0, 0.0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(vbox)
	var title_row := HBoxContainer.new()
	title_row.name = "LobbySessionHeader"
	title_row.add_theme_constant_override("separation", 8)
	vbox.add_child(title_row)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 0)
	title_row.add_child(title_col)
	var lan_kicker := UITheme.make_label("FIELD SIGNALS  ·  LOCAL NETWORK", 9, UITheme.COLOR_BRASS_PALE, false)
	title_col.add_child(lan_kicker)
	var lan_title := UITheme.make_display_label("LAN Session", 25, UITheme.COLOR_BONE, false)
	title_col.add_child(lan_title)
	var lan_hint := UITheme.make_label("1 HOST · 6 CLIENTS", 9, Color(0.72, 0.75, 0.68, 0.65), false)
	lan_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(lan_hint)
	vbox.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.34), 1))

	_fields_panel = UITheme.make_panel("alt", 8)
	_fields_panel.name = "ConnectionFieldsPanel"
	_fields_panel.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.18), Color(0.74, 0.63, 0.40, 0.25), 1, 1, 8))
	vbox.add_child(_fields_panel)
	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 8)
	_fields_panel.add_child(fields)
	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 1)
	fields.add_child(name_col)
	var name_label := UITheme.make_label("CALLSIGN", 9, UITheme.COLOR_BRASS_PALE, false)
	name_col.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.name = "PlayerNameEdit"
	_name_edit.placeholder_text = "Player"
	_name_edit.text = "Player"
	_name_edit.custom_minimum_size = Vector2(0.0, 32.0)
	_name_edit.add_theme_font_size_override("font_size", 12)
	name_col.add_child(_name_edit)
	var addr_col := VBoxContainer.new()
	addr_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_col.add_theme_constant_override("separation", 1)
	fields.add_child(addr_col)
	var addr_label := UITheme.make_label("HOST IP", 9, UITheme.COLOR_BRASS_PALE, false)
	addr_col.add_child(addr_label)
	_address = LineEdit.new()
	_address.name = "HostAddressEdit"
	_address.placeholder_text = "127.0.0.1"
	_address.text = "127.0.0.1"
	_address.custom_minimum_size = Vector2(0.0, 32.0)
	_address.add_theme_font_size_override("font_size", 12)
	addr_col.add_child(_address)

	_host_panel = PanelContainer.new()
	_host_panel.name = "HostAddressPanel"
	_host_panel.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.18), Color(0.74, 0.63, 0.40, 0.25), 1, 1, 8))
	vbox.add_child(_host_panel)
	var host_info_row := HBoxContainer.new()
	host_info_row.add_theme_constant_override("separation", 6)
	_host_panel.add_child(host_info_row)
	var host_glyph := UITheme.make_glyph("signal", 13.0, UITheme.COLOR_BRASS_PALE, 0.85)
	host_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host_info_row.add_child(host_glyph)
	_host_info_edit = LineEdit.new()
	_host_info_edit.name = "HostAddressInfo"
	_host_info_edit.text = _host_share_text()
	_host_info_edit.editable = false
	_host_info_edit.custom_minimum_size = Vector2(0.0, 30.0)
	_host_info_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_info_edit.add_theme_font_size_override("font_size", 12)
	_host_info_edit.tooltip_text = "LAN address"
	host_info_row.add_child(_host_info_edit)
	_copy_host_btn = UITheme.make_ghost_button("COPY", Vector2(60.0, 28.0), UITheme.COLOR_BRASS_GLOW)
	_copy_host_btn.name = "CopyHostAddressButton"
	_copy_host_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_host_btn.add_theme_font_size_override("font_size", 10)
	_copy_host_btn.tooltip_text = "Copy address"
	_copy_host_btn.pressed.connect(_on_copy_host_address)
	host_info_row.add_child(_copy_host_btn)

	_connect_buttons = HBoxContainer.new()
	_connect_buttons.name = "SessionConnectActions"
	_connect_buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(_connect_buttons)
	_host_btn = UITheme.make_button("HOST", "primary", Vector2(0.0, 36.0))
	_host_btn.name = "HostButton"
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.tooltip_text = "Host on port 7000"
	_host_btn.add_theme_font_size_override("font_size", 13)
	_host_btn.pressed.connect(_on_host)
	_connect_buttons.add_child(_host_btn)
	_join_btn = UITheme.make_button("JOIN", "secondary", Vector2(0.0, 36.0))
	_join_btn.name = "JoinButton"
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.tooltip_text = "Join host IP"
	_join_btn.add_theme_font_size_override("font_size", 13)
	_join_btn.pressed.connect(_on_join)
	_connect_buttons.add_child(_join_btn)

	_connected_actions = VBoxContainer.new()
	_connected_actions.name = "ConnectedActions"
	_connected_actions.add_theme_constant_override("separation", 6)
	vbox.add_child(_connected_actions)
	var squad_actions := HBoxContainer.new()
	squad_actions.name = "SessionSquadActions"
	squad_actions.add_theme_constant_override("separation", 8)
	_connected_actions.add_child(squad_actions)
	_lock_btn = UITheme.make_button("LOCK IN", "secondary", Vector2(0.0, 34.0))
	_lock_btn.name = "LockButton"
	_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_btn.tooltip_text = "Mark ready"
	_lock_btn.add_theme_font_size_override("font_size", 12)
	_lock_btn.pressed.connect(_on_toggle_lock)
	squad_actions.add_child(_lock_btn)
	_start_btn = UITheme.make_button("START MISSION", "primary", Vector2(0.0, 34.0))
	_start_btn.name = "StartButton"
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.tooltip_text = "Host launches when all players lock in"
	_start_btn.add_theme_font_size_override("font_size", 12)
	_start_btn.pressed.connect(_on_start)
	squad_actions.add_child(_start_btn)
	_disconnect_btn = UITheme.make_button("DISCONNECT", "danger", Vector2(0.0, 32.0))
	_disconnect_btn.name = "DisconnectButton"
	_disconnect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_disconnect_btn.tooltip_text = "Leave session"
	_disconnect_btn.add_theme_font_size_override("font_size", 11)
	_disconnect_btn.pressed.connect(func() -> void:
		SessionNet.disconnect_session()
		_status.text = "Disconnected"
		_status.add_theme_color_override("font_color", UITheme.COLOR_BONE)
		_refresh()
	)
	_connected_actions.add_child(_disconnect_btn)

	_contract_panel = PanelContainer.new()
	_contract_panel.name = "LobbyContractPanel"
	_contract_panel.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.18), Color(0.74, 0.63, 0.40, 0.25), 1, 1, 8))
	vbox.add_child(_contract_panel)
	var contract_row := HBoxContainer.new()
	contract_row.add_theme_constant_override("separation", 7)
	_contract_panel.add_child(contract_row)
	var contract_glyph := UITheme.make_glyph("flag", 13.0, UITheme.COLOR_BRASS_PALE, 0.85)
	contract_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	contract_row.add_child(contract_glyph)
	_contract_label = UITheme.make_label("NO CONTRACT", 11, Color(0.82, 0.83, 0.77, 0.88), false)
	_contract_label.name = "ContractLabel"
	_contract_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_label.clip_text = true
	_contract_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	contract_row.add_child(_contract_label)

	var left_spacer := CenterContainer.new()
	left_spacer.name = "LobbyLeftWatermark"
	left_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(left_spacer)
	var watermark := UITheme.make_emblem(86.0, UITheme.COLOR_BRASS_PALE, 0.10)
	watermark.name = "LobbyWatermark"
	watermark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	watermark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_spacer.add_child(watermark)
	var field_notes := UITheme.make_panel("alt", 8)
	field_notes.name = "LobbyFieldNotesPanel"
	field_notes.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.16), Color(0.74, 0.63, 0.40, 0.22), 1, 1, 8))
	vbox.add_child(field_notes)
	var notes_col := VBoxContainer.new()
	notes_col.add_theme_constant_override("separation", 2)
	field_notes.add_child(notes_col)
	var notes_kicker := UITheme.make_label("FIELD SIGNAL", 9, UITheme.COLOR_BRASS_PALE, false)
	notes_col.add_child(notes_kicker)
	var notes_text := UITheme.make_label("Same-version local LAN. One host, up to six clients. Host starts when all lock in.", 10, Color(0.76, 0.78, 0.72, 0.82), true)
	notes_text.name = "LobbyFieldNotesText"
	notes_col.add_child(notes_text)

	# Right: visual squad muster area.
	var right := VBoxContainer.new()
	right.name = "LobbyRight"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.25
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)

	# Idle: clean visual hero with the active mercenary 3D model.
	_idle_hero = UITheme.make_field_sheet("paper", 20)
	_idle_hero.name = "LobbyIdleHero"
	_idle_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_idle_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_idle_hero)
	var idle_row := HBoxContainer.new()
	idle_row.add_theme_constant_override("separation", 8)
	idle_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_idle_hero.add_child(idle_row)
	var idle_col := VBoxContainer.new()
	idle_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	idle_col.alignment = BoxContainer.ALIGNMENT_CENTER
	idle_col.add_theme_constant_override("separation", 6)
	idle_row.add_child(idle_col)
	var idle_mark := UITheme.make_emblem(72.0, Color(0.38, 0.30, 0.16, 0.72), 0.70)
	idle_mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	idle_col.add_child(idle_mark)
	var idle_kicker := UITheme.make_label("FIELD SIGNALS  ·  LOCAL ONLY", 9, UITheme.COLOR_PAPER_RED, false)
	idle_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_kicker)
	var idle_title := UITheme.make_display_label("LAN Co-op", 34, UITheme.COLOR_PAPER_INK, false)
	idle_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_title)
	var idle_sub := UITheme.make_label("1 HOST  ·  6 CLIENTS  ·  7 MERCENARIES MAX", 10, UITheme.COLOR_PAPER_MUTED, false)
	idle_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_sub)
	idle_col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var idle_body := UITheme.make_label("Host or join on the left, lock in with your mercenary, and start together. Same game version required.", 12, UITheme.COLOR_PAPER_INK, true)
	idle_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_body.custom_minimum_size = Vector2(320.0, 0.0)
	idle_col.add_child(idle_body)
	var idle_hint := UITheme.make_label("START A SESSION TO MUSTER THE SQUAD", 9, UITheme.COLOR_PAPER_RED, false)
	idle_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_hint)
	_idle_showroom = _make_showroom("LobbyIdleShowroom", "full")
	_idle_showroom.custom_minimum_size = Vector2(270.0, 400.0)
	_idle_showroom.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_idle_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	idle_row.add_child(_idle_showroom)

	_connected_panel = VBoxContainer.new()
	_connected_panel.name = "LobbyConnectedPanel"
	_connected_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_connected_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connected_panel.add_theme_constant_override("separation", 6)
	_connected_panel.visible = false
	right.add_child(_connected_panel)
	var right_scroll := ScrollContainer.new()
	right_scroll.name = "LobbyConnectedScroll"
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_connected_panel.add_child(right_scroll)
	var connected_col := VBoxContainer.new()
	connected_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	connected_col.add_theme_constant_override("separation", 6)
	right_scroll.add_child(connected_col)

	var session_panel := UITheme.make_field_sheet("paper", 16)
	session_panel.name = "SessionReadoutPanel"
	session_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	session_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	connected_col.add_child(session_panel)
	var rv := VBoxContainer.new()
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 4)
	session_panel.add_child(rv)
	var readout_head := HBoxContainer.new()
	readout_head.add_theme_constant_override("separation", 8)
	rv.add_child(readout_head)
	var readout_title := UITheme.make_display_label("Squad Muster", 24, UITheme.COLOR_PAPER_INK, false)
	readout_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readout_head.add_child(readout_title)
	_players = UITheme.make_label("OFFLINE", 10, UITheme.COLOR_PAPER_RED, false)
	_players.name = "PlayersLabel"
	_players.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	readout_head.add_child(_players)
	rv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var squad_row := HBoxContainer.new()
	squad_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	squad_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_row.add_theme_constant_override("separation", 8)
	rv.add_child(squad_row)
	var left_squad_col := VBoxContainer.new()
	left_squad_col.custom_minimum_size = Vector2(250.0, 0.0)
	left_squad_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_squad_col.add_theme_constant_override("separation", 4)
	squad_row.add_child(left_squad_col)
	var slots_scroll := ScrollContainer.new()
	slots_scroll.name = "SquadSlotsScroll"
	slots_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_scroll.custom_minimum_size = Vector2(0.0, 108.0)
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_squad_col.add_child(slots_scroll)
	_slots_box = VBoxContainer.new()
	_slots_box.name = "SquadSlots"
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 2)
	slots_scroll.add_child(_slots_box)
	var lineup_label := UITheme.make_label("COMPANY LINEUP  ·  CLICK TO PREVIEW", 9, UITheme.COLOR_PAPER_RED, false)
	left_squad_col.add_child(lineup_label)
	_lineup_box = VBoxContainer.new()
	_lineup_box.name = "LobbyLineup"
	_lineup_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lineup_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lineup_box.add_theme_constant_override("separation", 4)
	left_squad_col.add_child(_lineup_box)
	_quick_info = UITheme.make_label("", 10, UITheme.COLOR_PAPER_MUTED, true)
	_quick_info.name = "LobbyQuickInfo"
	left_squad_col.add_child(_quick_info)
	var showcase := VBoxContainer.new()
	showcase.name = "LobbyShowcase"
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_theme_constant_override("separation", 2)
	squad_row.add_child(showcase)
	_hero_showroom = _make_showroom("LobbyMercShowroom", "full")
	_hero_showroom.custom_minimum_size = Vector2(300.0, 360.0)
	_hero_showroom.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hero_showroom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	showcase.add_child(_hero_showroom)
	var merc_panel := UITheme.make_field_sheet("paper", 10)
	merc_panel.name = "ActiveMercPanel"
	merc_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.add_child(merc_panel)
	var merc_col := VBoxContainer.new()
	merc_col.add_theme_constant_override("separation", 2)
	merc_panel.add_child(merc_col)
	var merc_top := HBoxContainer.new()
	merc_top.add_theme_constant_override("separation", 8)
	merc_col.add_child(merc_top)
	var merc_title := UITheme.make_label("ACTIVE MERCENARY", 9, UITheme.COLOR_PAPER_RED, false)
	merc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	merc_top.add_child(merc_title)
	_merc_status_chip = UITheme.make_chip("NONE", UITheme.COLOR_DIM)
	_merc_status_chip.name = "LobbyMercStatusChip"
	merc_top.add_child(_merc_status_chip)
	_merc_summary_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_merc_summary_label.name = "ActiveMercSummary"
	_merc_summary_label.add_theme_constant_override("line_spacing", 1)
	merc_col.add_child(_merc_summary_label)

	_coverage_toggle = UITheme.make_ghost_button("SECTION COVERAGE  ▸", Vector2(0.0, 30.0), UITheme.COLOR_BONE)
	_coverage_toggle.name = "CoverageToggleButton"
	_coverage_toggle.add_theme_font_size_override("font_size", 11)
	_coverage_toggle.tooltip_text = "Show or hide advisory Section Work coverage"
	_coverage_toggle.pressed.connect(_toggle_coverage)
	connected_col.add_child(_coverage_toggle)
	_coverage_panel = UITheme.make_field_sheet("paper", 15)
	_coverage_panel.name = "SectionCoveragePanel"
	_coverage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coverage_panel.visible = false
	connected_col.add_child(_coverage_panel)
	var coverage_col := VBoxContainer.new()
	coverage_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coverage_col.add_theme_constant_override("separation", 3)
	_coverage_panel.add_child(coverage_col)
	var coverage_head := HBoxContainer.new()
	coverage_head.add_theme_constant_override("separation", 8)
	coverage_col.add_child(coverage_head)
	var coverage_title := UITheme.make_display_label("Section Coverage", 20, UITheme.COLOR_PAPER_INK, false)
	coverage_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coverage_head.add_child(coverage_title)
	var coverage_hint := UITheme.make_label("CO-OP ADVISORY", 9, UITheme.COLOR_PAPER_MUTED, false)
	coverage_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coverage_head.add_child(coverage_hint)
	coverage_col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var coverage_scroll := ScrollContainer.new()
	coverage_scroll.name = "SectionCoverageScroll"
	coverage_scroll.custom_minimum_size = Vector2(0.0, 120.0)
	coverage_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coverage_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coverage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	coverage_col.add_child(coverage_scroll)
	_coverage_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_coverage_label.name = "SectionCoverageText"
	_coverage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coverage_label.add_theme_constant_override("line_spacing", 2)
	coverage_scroll.add_child(_coverage_label)


func _make_showroom(node_name: String, framing: String = "full") -> MercenaryShowroom3D:
	var show = ShowroomScript.new()
	show.name = node_name
	show.set_framing(framing)
	show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	show.size_flags_vertical = Control.SIZE_EXPAND_FILL
	show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return show


func _toggle_coverage() -> void:
	_coverage_open = not _coverage_open
	if _coverage_panel != null:
		_coverage_panel.visible = _coverage_open
	if _coverage_toggle != null:
		_coverage_toggle.text = "SECTION COVERAGE  ▾" if _coverage_open else "SECTION COVERAGE  ▸"


func _status_label_pulse() -> void:
	if _status != null:
		_status.modulate.a = 1.0


func _local_lan_ip() -> String:
	for raw in IP.get_local_addresses():
		var addr := str(raw).strip_edges()
		if addr == "" or addr.contains(":"):
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254.") or addr == "0.0.0.0":
			continue
		return addr
	return "127.0.0.1"


func _host_share_text() -> String:
	return "%s:%d" % [_lan_ip, DEFAULT_PORT]


func _on_copy_host_address() -> void:
	var text := _host_share_text()
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(text)
	_status.add_theme_color_override("font_color", UITheme.COLOR_SUCCESS)
	_status.text = "Copied %s" % text
	_copy_host_btn.text = "COPIED"


func _style_paper_chip(chip: PanelContainer, color: Color) -> void:
	if chip == null:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, 0.12)
	style.border_color = Color(color.r, color.g, color.b, 0.62)
	style.set_border_width_all(1)
	style.set_corner_radius_all(1)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", style)
	var label := chip.find_child("ChipLabel", true, false) as Label
	if label != null:
		label.add_theme_font_size_override("font_size", 9)
		label.add_theme_color_override("font_color", Color(color.r * 0.55, color.g * 0.55, color.b * 0.55, 1.0))


func _refresh_active_merc_card() -> void:
	if _merc_summary_label == null:
		return
	var roster := GameState.roster_dicts()
	var active_merc := GameState.get_active_merc()
	if _selected_merc_uuid == "" or GameState.get_merc_dict(_selected_merc_uuid).is_empty():
		_selected_merc_uuid = active_merc.merc_uuid if active_merc != null else (str((roster[0] as Dictionary).get("uuid", "")) if not roster.is_empty() else "")
	var person := GameState.get_merc_dict(_selected_merc_uuid)
	if person.is_empty():
		_merc_summary_label.text = "NO MERCENARY MUSTERED"
		UITheme.set_chip_text(_merc_status_chip, "NONE")
		_style_paper_chip(_merc_status_chip, UITheme.COLOR_PAPER_MUTED)
		if _coverage_label != null:
			_coverage_label.text = "No mercenary in the company."
		_set_showrooms_for_person({})
		_refresh_lineup(roster, {}, GameState.active_era_id(), EraContext.default_side(GameState.active_era_id()))
		return
	var era := GameState.active_era_id()
	var side := _lobby_player_side()
	var merc := MercenaryData.from_dict(person)
	var kit_raw: Variant = person.get("kit", {})
	var kit_map: Dictionary = kit_raw as Dictionary if typeof(kit_raw) == TYPE_DICTIONARY else {}
	var pattern_id := str(kit_map.get("pattern_id", "line"))
	var tier_id := str(kit_map.get("tier", "issue"))
	var trait_labels: Array[String] = []
	for trait_id in CompanyDisplay.ordered_traits(person):
		trait_labels.append(CompanyDisplay.trait_label(str(trait_id)))
	_merc_summary_label.text = "%s  ·  %s  ·  %s %s\n%s" % [
		MercenaryData.display_name_from(person),
		CompanyDisplay.fit_text(person),
		CompanyDisplay.pattern_label(pattern_id, era),
		CompanyDisplay.tier_label(tier_id, era),
		"  ·  ".join(trait_labels),
	]
	var status_text := "WOUNDED 70 HP" if bool(person.get("wounded", false)) else "FIT"
	var status_color := UITheme.COLOR_PAPER_RED if bool(person.get("wounded", false)) else UITheme.COLOR_PAPER_GREEN
	UITheme.set_chip_text(_merc_status_chip, status_text)
	_style_paper_chip(_merc_status_chip, status_color)
	_set_showrooms_for_person(person)
	_refresh_lineup(roster, person, era, side)
	_refresh_section_coverage(era, side)


func _set_showrooms_for_person(person: Dictionary) -> void:
	var era := GameState.active_era_id()
	var side := _lobby_player_side()
	if person.is_empty():
		if _idle_showroom != null:
			_idle_showroom.clear_merc()
		if _hero_showroom != null:
			_hero_showroom.clear_merc()
		_idle_key = ""
		_hero_key = ""
		return
	var key := "%s|%s|%s" % [str(person.get("uuid", "")), side, "1" if bool(person.get("wounded", false)) else "0"]
	if _idle_showroom != null and key != _idle_key:
		_idle_key = key
		_idle_showroom.set_merc_dict(person, side, era, "full", "weary" if bool(person.get("wounded", false)) else "guard")
	if _hero_showroom != null and key != _hero_key:
		_hero_key = key
		_hero_showroom.set_merc_dict(person, side, era, "full", "weary" if bool(person.get("wounded", false)) else "guard")


func _refresh_lineup(roster: Array, selected: Dictionary, era: String, side: String) -> void:
	if _lineup_box == null:
		return
	var sig_parts: Array[String] = []
	for raw in roster:
		if typeof(raw) == TYPE_DICTIONARY:
			sig_parts.append("%s:%s" % [str((raw as Dictionary).get("uuid", "")), "1" if bool((raw as Dictionary).get("wounded", false)) else "0"])
	var sig := "%s|%s|%s" % [",".join(sig_parts), str(selected.get("uuid", "")), side]
	if sig == _lineup_sig:
		return
	_lineup_sig = sig
	for child in _lineup_box.get_children():
		_lineup_box.remove_child(child)
		child.queue_free()
	if roster.is_empty():
		var none := UITheme.make_label("No company mercenaries.", 10, UITheme.COLOR_PAPER_MUTED, true)
		_lineup_box.add_child(none)
		return
	for i in range(mini(3, roster.size())):
		if typeof(roster[i]) != TYPE_DICTIONARY:
			continue
		var person: Dictionary = roster[i] as Dictionary
		var uuid := str(person.get("uuid", ""))
		var btn := Button.new()
		btn.name = "LobbyLineup_%s" % uuid
		btn.custom_minimum_size = Vector2(0.0, 46.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.tooltip_text = "%s - %s" % [MercenaryData.display_name_from(person), CompanyDisplay.fit_text(person)]
		var selected_entry := uuid == str(selected.get("uuid", ""))
		var accent := IdentityRules.side_accent(side).darkened(0.12)
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.22, 0.17, 0.10, 0.12) if selected_entry else Color(0.0, 0.0, 0.0, 0.0)
		normal.border_width_bottom = 1
		normal.border_color = accent if selected_entry else Color(0.22, 0.18, 0.11, 0.26)
		normal.border_width_left = 2 if selected_entry else 0
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.22, 0.17, 0.10, 0.18)
		hover.border_color = accent
		var focus := StyleBoxFlat.new()
		focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		focus.border_color = accent
		focus.set_border_width_all(2)
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", hover)
		btn.add_theme_stylebox_override("focus", focus)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 2)
		margin.add_theme_constant_override("margin_right", 2)
		margin.add_theme_constant_override("margin_top", 2)
		margin.add_theme_constant_override("margin_bottom", 2)
		btn.add_child(margin)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 3)
		margin.add_child(row)
		var bust = _make_showroom("LineupShowroom", "bust")
		bust.custom_minimum_size = Vector2(34.0, 40.0)
		bust.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		bust.set_merc_dict(person, side, era, "bust", "guard")
		row.add_child(bust)
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		var name_label := UITheme.make_label(MercenaryData.display_name_from(person), 12, UITheme.COLOR_PAPER_RED if selected_entry else UITheme.COLOR_PAPER_INK, false)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(name_label)
		var kit_raw: Variant = person.get("kit", {})
		var kit_map: Dictionary = kit_raw as Dictionary if typeof(kit_raw) == TYPE_DICTIONARY else {}
		var role := UITheme.make_label("%s · %s" % [
			CompanyDisplay.pattern_label(str(kit_map.get("pattern_id", "line")), era),
			"70 HP" if bool(person.get("wounded", false)) else "100 HP",
		], 9, UITheme.COLOR_PAPER_MUTED, false)
		role.mouse_filter = Control.MOUSE_FILTER_IGNORE
		role.clip_text = true
		role.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(role)
		btn.pressed.connect(_on_lineup_selected.bind(uuid))
		btn.mouse_entered.connect(_on_lineup_hover.bind(uuid))
		btn.focus_entered.connect(_on_lineup_hover.bind(uuid))
		_lineup_box.add_child(btn)


func _on_lineup_selected(uuid: String) -> void:
	if GameState.get_merc_dict(uuid).is_empty():
		return
	_selected_merc_uuid = uuid
	_refresh_active_merc_card()


func _on_lineup_hover(uuid: String) -> void:
	if _quick_info == null:
		return
	var person := GameState.get_merc_dict(uuid)
	if person.is_empty():
		return
	var kit_raw: Variant = person.get("kit", {})
	var kit_map: Dictionary = kit_raw as Dictionary if typeof(kit_raw) == TYPE_DICTIONARY else {}
	_quick_info.text = "%s  -  %s %s  -  %s" % [
		MercenaryData.display_name_from(person),
		CompanyDisplay.pattern_label(str(kit_map.get("pattern_id", "line")), GameState.active_era_id()),
		CompanyDisplay.tier_label(str(kit_map.get("tier", "issue")), GameState.active_era_id()),
		CompanyDisplay.fit_text(person),
	]


func _refresh_section_coverage(era: String, side: String) -> void:
	if _coverage_label == null:
		return
	var manifest := ContentService.new().load_kit_manifest(era)
	if manifest.is_empty():
		_coverage_label.text = "Coverage unavailable for this era."
		return
	var players: Array = []
	for person_raw in GameState.roster_dicts():
		if typeof(person_raw) != TYPE_DICTIONARY:
			continue
		var person: Dictionary = person_raw as Dictionary
		var resolved := GameState.resolve_merc_kit(person, side, era)
		if resolved.has("error") or not (resolved.get("errors", []) as Array).is_empty():
			continue
		var effective: Variant = resolved.get("effective_capabilities", {})
		players.append({
			"merc_uuid": str(person.get("uuid", "")),
			"pattern_label": str(resolved.get("pattern_label", "")),
			"tier_label": str(resolved.get("tier_label", "")),
			"effective_capabilities": effective if typeof(effective) == TYPE_DICTIONARY else {},
			"revive_capable": bool(resolved.get("revive_capable", false)),
		})
	if players.is_empty():
		_coverage_label.text = "No resolved mercenaries."
		return
	var board := KitRules.coverage_board(players, manifest)
	var section_roles: Variant = SectionWorkRules.section_coverage(players)
	var lines: Array[String] = []
	if typeof(section_roles) == TYPE_DICTIONARY:
		var role_counts: Variant = (section_roles as Dictionary).get("role_counts", {})
		if typeof(role_counts) == TYPE_DICTIONARY and not (role_counts as Dictionary).is_empty():
			var role_parts: Array[String] = []
			for key in (role_counts as Dictionary).keys():
				role_parts.append("%s %d" % [str(key), int((role_counts as Dictionary)[key])])
			lines.append("CAPABILITY ROLES: %s" % ", ".join(role_parts))
	var rows_raw: Variant = board.get("rows", []) if typeof(board) == TYPE_DICTIONARY else []
	if typeof(rows_raw) == TYPE_ARRAY:
		for row in (rows_raw as Array):
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var row_map: Dictionary = row as Dictionary
			var carriers: Array = row_map.get("carriers", []) if typeof(row_map.get("carriers", [])) == TYPE_ARRAY else []
			var fast := "none"
			if not carriers.is_empty():
				var carrier_parts: Array[String] = []
				for carrier in carriers:
					if typeof(carrier) == TYPE_DICTIONARY:
						carrier_parts.append(str((carrier as Dictionary).get("pattern_label", "")))
				fast = " / ".join(carrier_parts)
			lines.append("%s: %s (generic %ss via %s)" % [
				str(row_map.get("label", row_map.get("id", ""))),
				fast,
				str(row_map.get("generic_seconds", "")),
				str(row_map.get("generic_source", "")),
			])
	var warnings_raw: Variant = board.get("warnings", []) if typeof(board) == TYPE_DICTIONARY else []
	if typeof(warnings_raw) == TYPE_ARRAY:
		for warning in (warnings_raw as Array):
			lines.append("NOTE: %s" % str(warning))
	# Phase 4: Add Section Work state from lobby snapshots
	if SessionNet.section_state and not SessionNet.section_state.is_empty():
		lines.append("")
		lines.append("-- SECTION WORK STATE (PHASE 4) --")
		var phase: String = str(SessionNet.section_state.get("phase", "unknown"))
		var clock: float = float(SessionNet.section_state.get("clock", 0.0))
		lines.append("Phase: %s | Clock: %.1fs" % [phase.to_upper(), clock])
		# Crew-task progress/worker
		if SessionNet.section_state.has("crew_tasks"):
			var tasks: Array = SessionNet.section_state["crew_tasks"]
			for task in tasks:
				if typeof(task) == TYPE_DICTIONARY:
					lines.append("Task: %s (%s) - %.1fs remaining" % [
						str(task.get("task_id", "")),
						"specialist" if bool(task.get("specialist", false)) else "generic",
						float(task.get("remaining_seconds", 0.0)),
					])
		# Lane/breach status
		if SessionNet.section_state.has("lanes"):
			var lanes: Array = SessionNet.section_state["lanes"]
			for lane in lanes:
				if typeof(lane) == TYPE_DICTIONARY:
					lines.append("Lane %s: deficit=%.1f (breached: %s)" % [
						str(lane.get("lane_id", "")),
						float(lane.get("deficit", 0.0)),
						"YES" if bool(lane.get("breached", false)) else "NO",
					])
		# Downed/bleed/revive
		if SessionNet.section_state.has("downed"):
			var downed: Dictionary = SessionNet.section_state["downed"]
			lines.append("DOWNED: peer=%d, bleed_remaining=%.1fs" % [
				int(downed.get("downed_peer_id", 0)),
				float(downed.get("bleed_remaining", 0.0)),
			])
		# Relief gate/abandon timer
		if SessionNet.section_state.has("relief_gate"):
			var gate: Dictionary = SessionNet.section_state["relief_gate"]
			lines.append("Relief: %s (waiting: %s)" % [
				str(gate.get("status", "unknown")),
				", ".join(PackedStringArray(gate.get("waiting_ids", []))),
			])
		# Credits compact
		if SessionNet.section_state.has("credits"):
			var credits: Dictionary = SessionNet.section_state["credits"]
			var credit_parts: Array[String] = []
			for peer_id in credits.keys():
				var peer_credits: Dictionary = credits[peer_id]
				var peer_total := 0
				for task_id in peer_credits.keys():
					peer_total += int(peer_credits[task_id])
				if peer_total > 0:
					credit_parts.append("p%d: %d" % [int(peer_id), peer_total])
			if not credit_parts.is_empty():
				lines.append("Credits: %s" % ", ".join(credit_parts))
	_coverage_label.text = "\n".join(lines)


func _lobby_player_side() -> String:
	if GameState.active_contract != null and str(GameState.active_contract.player_side) != "":
		return str(GameState.active_contract.player_side)
	return EraContext.default_side(GameState.active_era_id())


func _multiplayer_api() -> MultiplayerAPI:
	if not is_inside_tree():
		return null
	return multiplayer


func _player_name() -> String:
	var n := _name_edit.text.strip_edges()
	return n if n != "" else "Player"


func _on_host() -> void:
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	var ok := SessionNet.host_session(_player_name())
	_status.text = "Hosting · :7000" if ok else _status.text
	_refresh()


func _on_join() -> void:
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	var addr := _address.text.strip_edges()
	if addr == "":
		_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_status.text = "Enter host IP"
		return
	var ok := SessionNet.join_session(addr, _player_name())
	_status.text = "Joining %s:7000" % addr if ok else _status.text
	_refresh()


func _on_toggle_lock() -> void:
	var mp := _multiplayer_api()
	if mp == null or SessionNet.peer == null:
		_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_status.text = "Host or join first"
		return
	var my_peer := mp.get_unique_id()
	var locked := false
	if SessionNet.players.has(my_peer):
		locked = not bool(SessionNet.players[my_peer].get("locked", false))
	SessionNet.set_locked(locked)
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	_status.text = "Locked in" if locked else "Unlocked"
	_refresh()


func _on_start() -> void:
	if not SessionNet.is_host:
		_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_status.text = "Host only"
		return
	var contract_id := "contract_0"
	if GameState.active_contract != null and str(GameState.active_contract.id) != "":
		contract_id = str(GameState.active_contract.id)
	else:
		var contracts := GameState.new_contracts()
		if not contracts.is_empty():
			contract_id = str(contracts[0].id)
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	_status.text = "Starting..."
	SessionNet.request_start_mission(contract_id)


func _on_error(message: String) -> void:
	if _status == null:
		return
	_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
	_status.text = "Error: %s" % message


func _on_mission_started(start_contract_id: String) -> void:
	var contract: ContractData = GameState.active_contract
	if contract == null:
		contract = ContractData.new(start_contract_id, GameState.active_era_id(), false, start_contract_id, EraContext.default_side(GameState.active_era_id()))
	GameState.start_mission(contract)
	mission_launch_requested.emit()


func _clear_slots() -> void:
	for child in _slots_box.get_children():
		_slots_box.remove_child(child)
		child.queue_free()


func _make_slot_row(who: String, locked: bool, is_me: bool, is_host: bool, open_slot: bool = false) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = "OpenSlotRow" if open_slot else "PlayerSlotRow"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0) if not open_slot else Color(0.20, 0.16, 0.10, 0.04)
	style.border_width_bottom = 1
	style.border_color = Color(0.22, 0.18, 0.11, 0.24)
	style.content_margin_left = 2.0
	style.content_margin_right = 2.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	row.add_theme_stylebox_override("panel", style)
	row.set_meta("locked", locked)
	row.set_meta("open_slot", open_slot)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	row.add_child(h)
	if open_slot:
		h.add_child(UITheme.make_status_dot(Color(0.22, 0.18, 0.11, 0.35), 5.0))
		var open_label := UITheme.make_label("OPEN SLOT", 10, UITheme.COLOR_PAPER_MUTED, false)
		open_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(open_label)
		return row
	h.add_child(UITheme.make_status_dot(UITheme.COLOR_PAPER_GREEN if locked else UITheme.COLOR_PAPER_RED, 6.0))
	var name_label := UITheme.make_label(who, 13, UITheme.COLOR_PAPER_RED if is_me else UITheme.COLOR_PAPER_INK, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(name_label)
	if is_host:
		var host_glyph := UITheme.make_glyph("star", 12.0, UITheme.COLOR_PAPER_RED, 0.85)
		host_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		host_glyph.tooltip_text = "Host"
		h.add_child(host_glyph)
	if is_me:
		var me_label := UITheme.make_label("YOU", 9, UITheme.COLOR_PAPER_RED, false)
		me_label.name = "SlotYouLabel"
		me_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(me_label)
	var lock_glyph := UITheme.make_glyph("check" if locked else "dot", 12.0, UITheme.COLOR_PAPER_GREEN if locked else UITheme.COLOR_PAPER_RED, 0.92)
	lock_glyph.name = "SlotLockGlyph"
	lock_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lock_glyph.tooltip_text = "Locked" if locked else "Waiting"
	h.add_child(lock_glyph)
	# Phase 4: Teammate glyph/soft-role rows
	if not open_slot:
		_add_teammate_role_glyphs(h, who, is_me)
	return row


func _add_teammate_role_glyphs(container: HBoxContainer, player_name: String, is_me: bool) -> void:
	"""Phase 4: Adds soft-role glyphs (overwatch/assault/aid/etc.) to teammate rows."""
	# Phase 4: Read from SessionNet.players to get merc capabilities
	for peer_id in SessionNet.players.keys():
		var p: Dictionary = SessionNet.players[peer_id]
		if str(p.get("name", "")) == player_name:
			var caps: Dictionary = p.get("merc_capabilities", {})
			var roles: Array[String] = []
			# Derive soft roles from capabilities (>=2 effective)
			for cap_id in caps.keys():
				if float(caps.get(cap_id, 0.0)) >= 2.0:
					roles.append(cap_id)
			# Add glyphs for key roles
			if roles.has("overwatch"):
				container.add_child(UITheme.make_glyph("eye", 9.0, UITheme.COLOR_BRASS_PALE, 0.85))
			if roles.has("aid"):
				container.add_child(UITheme.make_glyph("cross", 9.0, UITheme.COLOR_SUCCESS, 0.85))
			if roles.has("assault"):
				container.add_child(UITheme.make_glyph("target", 9.0, UITheme.COLOR_DANGER, 0.85))
			if roles.has("recon"):
				container.add_child(UITheme.make_glyph("search", 9.0, UITheme.COLOR_INFO, 0.85))
			break


func _refresh_slots(my_id: int) -> void:
	if _slots_box == null:
		return
	_clear_slots()
	var list := SessionNet.get_player_list()
	if list.is_empty():
		var empty := UITheme.make_label("OPEN SLOTS", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
		empty.name = "EmptySlotsLabel"
		_slots_box.add_child(empty)
		for i in range(2):
			_slots_box.add_child(_make_slot_row("OPEN", false, false, false, true))
		return
	for p in list:
		var peer_id := int(p.get("id", -1))
		var who := str(p.get("name", "Player"))
		var is_me := peer_id == my_id
		var is_host := peer_id == 1 or (is_me and SessionNet.is_host)
		_slots_box.add_child(_make_slot_row(who, bool(p.get("locked", false)), is_me, is_host))
	var shown := list.size()
	var placeholders := mini(MAX_SQUAD_SLOTS - shown, maxi(0, 4 - shown))
	for i in range(placeholders):
		_slots_box.add_child(_make_slot_row("OPEN", false, false, false, true))


func _refresh() -> void:
	if _status == null:
		return
	var mp := _multiplayer_api()
	var connected := SessionNet.peer != null
	var my_id := mp.get_unique_id() if (mp != null and connected) else 1
	var all_locked := not SessionNet.players.is_empty()
	for p in SessionNet.get_player_list():
		if not bool(p.get("locked", false)):
			all_locked = false
			break
	var cur := _status.text
	var is_error := cur.begins_with("Error:") or cur.begins_with("Enter ") or cur.begins_with("Host or join") or cur.begins_with("Host only")
	if not is_error:
		if not connected:
			_status.text = "Ready"
		elif SessionNet.is_host:
			_status.text = "Hosting · :7000"
		else:
			_status.text = "Connected"
		_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)

	if _fields_panel != null:
		_fields_panel.visible = not connected
	if _host_panel != null:
		_host_panel.visible = connected and SessionNet.is_host
	if _contract_panel != null:
		_contract_panel.visible = connected
	if _connect_buttons != null:
		_connect_buttons.visible = not connected
	if _connected_actions != null:
		_connected_actions.visible = connected
	if _idle_hero != null:
		_idle_hero.visible = not connected
	if _connected_panel != null:
		_connected_panel.visible = connected

	if connected:
		_players.text = ("HOST" if SessionNet.is_host else "CLIENT") + " · %d/7" % SessionNet.players.size()
	else:
		_players.text = "OFFLINE"

	var selected_id := SessionNet.contract_id
	if selected_id == "" and GameState.active_contract != null:
		selected_id = str(GameState.active_contract.id)
	if GameState.active_contract != null:
		_contract_label.text = "%s · %s · %s" % [
			GameState.active_contract.id,
			str(GameState.active_contract.era).to_upper(),
			ContractRules.side_label(GameState.active_contract),
		]
	elif selected_id != "":
		_contract_label.text = selected_id
	else:
		_contract_label.text = "NO CONTRACT"

	if _connection_chip != null:
		if not connected:
			UITheme.set_chip_text(_connection_chip, "OFFLINE")
			UITheme.restyle_chip(_connection_chip, UITheme.COLOR_MUTED)
		elif SessionNet.is_host:
			UITheme.set_chip_text(_connection_chip, "HOSTING")
			UITheme.restyle_chip(_connection_chip, UITheme.COLOR_SUCCESS)
		else:
			UITheme.set_chip_text(_connection_chip, "CONNECTED")
			UITheme.restyle_chip(_connection_chip, UITheme.COLOR_INFO)
	if _squad_chip != null:
		UITheme.set_chip_text(_squad_chip, "%d/%d" % [SessionNet.players.size(), MAX_SQUAD_SLOTS])
		UITheme.restyle_chip(_squad_chip, UITheme.COLOR_SUCCESS if all_locked and not SessionNet.players.is_empty() else UITheme.COLOR_GOLD)
	if _version_chip != null:
		UITheme.set_chip_text(_version_chip, "v%s" % str(SessionNet.get_game_version()))
		UITheme.restyle_chip(_version_chip, UITheme.COLOR_MUTED)
	_refresh_slots(my_id)
	_refresh_active_merc_card()

	if _host_btn != null:
		_host_btn.disabled = connected
	if _join_btn != null:
		_join_btn.disabled = connected
	if _disconnect_btn != null:
		_disconnect_btn.disabled = not connected
	if _lock_btn != null:
		_lock_btn.disabled = not connected
		var my_locked := SessionNet.players.has(my_id) and bool(SessionNet.players[my_id].get("locked", false))
		_lock_btn.text = "UNLOCK" if my_locked else "LOCK IN"
	if _start_btn != null:
		_start_btn.disabled = (not connected) or (not SessionNet.is_host) or (not all_locked) or SessionNet.players.is_empty()
		if SessionNet.is_host and connected and not all_locked:
			_start_btn.text = "WAITING"
		else:
			_start_btn.text = "START MISSION"
	lobby_updated.emit()
