class_name LobbyPanel
extends VBoxContainer

## Reusable ENet LAN lobby content: minimal host/join setup, then a compact
## connected squad view with visual slot rows and active operative preview.

signal mission_launch_requested()
signal back_to_command_requested()
signal lobby_updated()

const MAX_SQUAD_SLOTS := 7
const DEFAULT_PORT := 7000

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
	add_theme_constant_override("separation", 8)
	_lan_ip = _local_lan_ip()

	var status_panel := PanelContainer.new()
	status_panel.name = "LobbyStatusPanel"
	var status_style := StyleBoxFlat.new()
	status_style.bg_color = Color(0.035, 0.045, 0.038, 0.60)
	status_style.border_width_bottom = 1
	status_style.border_color = Color(0.74, 0.63, 0.40, 0.32)
	status_style.content_margin_left = 10.0
	status_style.content_margin_right = 10.0
	status_style.content_margin_top = 5.0
	status_style.content_margin_bottom = 5.0
	status_panel.add_theme_stylebox_override("panel", status_style)
	add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	status_panel.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_BRASS_GLOW, 7.0))
	_status = UITheme.make_label("Ready", 12, UITheme.COLOR_BONE, false)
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
	body.add_theme_constant_override("separation", 16)
	add_child(body)

	# Left: field signal board.
	var left := UITheme.make_field_sheet("board", 18)
	left.name = "SessionPanel"
	left.custom_minimum_size = Vector2(390.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.92
	body.add_child(left)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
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
	var lan_title := UITheme.make_display_label("LAN Session", 27, UITheme.COLOR_BONE, false)
	title_col.add_child(lan_title)
	var lan_hint := UITheme.make_label("1 HOST · 6 CLIENTS", 9, Color(0.72, 0.75, 0.68, 0.65), false)
	lan_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(lan_hint)
	vbox.add_child(UITheme.make_divider(Color(0.74, 0.63, 0.40, 0.34), 1))

	_fields_panel = UITheme.make_panel("alt", 10)
	_fields_panel.name = "ConnectionFieldsPanel"
	_fields_panel.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.18), Color(0.74, 0.63, 0.40, 0.25), 1, 1, 10))
	vbox.add_child(_fields_panel)
	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 10)
	_fields_panel.add_child(fields)
	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 2)
	fields.add_child(name_col)
	var name_label := UITheme.make_label("CALLSIGN", 9, UITheme.COLOR_BRASS_PALE, false)
	name_col.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.name = "PlayerNameEdit"
	_name_edit.placeholder_text = "Player"
	_name_edit.text = "Player"
	_name_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_name_edit.add_theme_font_size_override("font_size", 13)
	name_col.add_child(_name_edit)
	var addr_col := VBoxContainer.new()
	addr_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_col.add_theme_constant_override("separation", 2)
	fields.add_child(addr_col)
	var addr_label := UITheme.make_label("HOST IP", 9, UITheme.COLOR_BRASS_PALE, false)
	addr_col.add_child(addr_label)
	_address = LineEdit.new()
	_address.name = "HostAddressEdit"
	_address.placeholder_text = "127.0.0.1"
	_address.text = "127.0.0.1"
	_address.custom_minimum_size = Vector2(0.0, 34.0)
	_address.add_theme_font_size_override("font_size", 13)
	addr_col.add_child(_address)

	_host_panel = PanelContainer.new()
	_host_panel.name = "HostAddressPanel"
	_host_panel.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.18), Color(0.74, 0.63, 0.40, 0.25), 1, 1, 8))
	vbox.add_child(_host_panel)
	var host_info_row := HBoxContainer.new()
	host_info_row.add_theme_constant_override("separation", 7)
	_host_panel.add_child(host_info_row)
	var host_glyph := UITheme.make_glyph("signal", 14.0, UITheme.COLOR_BRASS_PALE, 0.85)
	host_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host_info_row.add_child(host_glyph)
	_host_info_edit = LineEdit.new()
	_host_info_edit.name = "HostAddressInfo"
	_host_info_edit.text = _host_share_text()
	_host_info_edit.editable = false
	_host_info_edit.custom_minimum_size = Vector2(0.0, 32.0)
	_host_info_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_info_edit.add_theme_font_size_override("font_size", 13)
	_host_info_edit.tooltip_text = "LAN address"
	host_info_row.add_child(_host_info_edit)
	_copy_host_btn = UITheme.make_ghost_button("COPY", Vector2(64.0, 30.0), UITheme.COLOR_BRASS_GLOW)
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
	_host_btn = UITheme.make_button("HOST", "primary", Vector2(0.0, 38.0))
	_host_btn.name = "HostButton"
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.tooltip_text = "Host on port 7000"
	_host_btn.add_theme_font_size_override("font_size", 13)
	_host_btn.pressed.connect(_on_host)
	_connect_buttons.add_child(_host_btn)
	_join_btn = UITheme.make_button("JOIN", "secondary", Vector2(0.0, 38.0))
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
	_lock_btn = UITheme.make_button("LOCK IN", "secondary", Vector2(0.0, 37.0))
	_lock_btn.name = "LockButton"
	_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_btn.tooltip_text = "Mark ready"
	_lock_btn.add_theme_font_size_override("font_size", 13)
	_lock_btn.pressed.connect(_on_toggle_lock)
	squad_actions.add_child(_lock_btn)
	_start_btn = UITheme.make_button("START MISSION", "primary", Vector2(0.0, 37.0))
	_start_btn.name = "StartButton"
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.tooltip_text = "Host launches when all players lock in"
	_start_btn.add_theme_font_size_override("font_size", 13)
	_start_btn.pressed.connect(_on_start)
	squad_actions.add_child(_start_btn)
	_disconnect_btn = UITheme.make_button("DISCONNECT", "danger", Vector2(0.0, 34.0))
	_disconnect_btn.name = "DisconnectButton"
	_disconnect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_disconnect_btn.tooltip_text = "Leave session"
	_disconnect_btn.add_theme_font_size_override("font_size", 12)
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
	var contract_glyph := UITheme.make_glyph("flag", 14.0, UITheme.COLOR_BRASS_PALE, 0.85)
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
	var watermark := UITheme.make_emblem(120.0, UITheme.COLOR_BRASS_PALE, 0.10)
	watermark.name = "LobbyWatermark"
	watermark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	watermark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_spacer.add_child(watermark)
	var field_notes := UITheme.make_panel("alt", 9)
	field_notes.name = "LobbyFieldNotesPanel"
	field_notes.add_theme_stylebox_override("panel", UITheme.panel_box(Color(0.0, 0.0, 0.0, 0.16), Color(0.74, 0.63, 0.40, 0.22), 1, 1, 9))
	vbox.add_child(field_notes)
	var notes_col := VBoxContainer.new()
	notes_col.add_theme_constant_override("separation", 3)
	field_notes.add_child(notes_col)
	var notes_kicker := UITheme.make_label("FIELD SIGNAL", 9, UITheme.COLOR_BRASS_PALE, false)
	notes_col.add_child(notes_kicker)
	var notes_text := UITheme.make_label("Same-version handshake. Host-authoritative session. One host, up to six clients on the same LAN; lock in before the host starts.", 11, Color(0.76, 0.78, 0.72, 0.82), true)
	notes_text.name = "LobbyFieldNotesText"
	notes_col.add_child(notes_text)

	# Right: squad roster board (parchment) over the atmospheric backdrop.
	var right := VBoxContainer.new()
	right.name = "LobbyRight"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.06
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	_idle_hero = UITheme.make_field_sheet("paper", 22)
	_idle_hero.name = "LobbyIdleHero"
	_idle_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_idle_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_idle_hero)
	var idle_col := VBoxContainer.new()
	idle_col.alignment = BoxContainer.ALIGNMENT_CENTER
	idle_col.add_theme_constant_override("separation", 7)
	_idle_hero.add_child(idle_col)
	var idle_mark := UITheme.make_emblem(94.0, Color(0.38, 0.30, 0.16, 0.72), 0.70)
	idle_mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	idle_col.add_child(idle_mark)
	var idle_kicker := UITheme.make_label("FIELD SIGNALS  ·  LOCAL ONLY", 9, UITheme.COLOR_PAPER_RED, false)
	idle_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_kicker)
	var idle_title := UITheme.make_display_label("LAN Co-op", 38, UITheme.COLOR_PAPER_INK, false)
	idle_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_title)
	var idle_sub := UITheme.make_label("1 HOST  ·  6 CLIENTS  ·  7 MERCENARIES MAX", 10, UITheme.COLOR_PAPER_MUTED, false)
	idle_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_sub)
	idle_col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var idle_body := UITheme.make_label("Open a field signal on the left. Share the host address,\nlock in with your mustered mercenary, and wait for the host to start.\nSame game version required. No matchmaking, no cloud, no mid-mission reconnect.", 12, UITheme.COLOR_PAPER_INK, true)
	idle_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_body.custom_minimum_size = Vector2(360.0, 0.0)
	idle_col.add_child(idle_body)

	_connected_panel = VBoxContainer.new()
	_connected_panel.name = "LobbyConnectedPanel"
	_connected_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_connected_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connected_panel.add_theme_constant_override("separation", 10)
	_connected_panel.visible = false
	right.add_child(_connected_panel)

	var session_panel := UITheme.make_field_sheet("paper", 16)
	session_panel.name = "SessionReadoutPanel"
	session_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	session_panel.size_flags_stretch_ratio = 0.95
	_connected_panel.add_child(session_panel)
	var rv := VBoxContainer.new()
	rv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 4)
	session_panel.add_child(rv)
	var readout_head := HBoxContainer.new()
	readout_head.add_theme_constant_override("separation", 8)
	rv.add_child(readout_head)
	var readout_title := UITheme.make_display_label("Squad Muster", 23, UITheme.COLOR_PAPER_INK, false)
	readout_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readout_head.add_child(readout_title)
	_players = UITheme.make_label("OFFLINE", 10, UITheme.COLOR_PAPER_RED, false)
	_players.name = "PlayersLabel"
	_players.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	readout_head.add_child(_players)
	rv.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var slots_scroll := ScrollContainer.new()
	slots_scroll.name = "SquadSlotsScroll"
	slots_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_scroll.custom_minimum_size = Vector2(0.0, 112.0)
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	slots_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	rv.add_child(slots_scroll)
	_slots_box = VBoxContainer.new()
	_slots_box.name = "SquadSlots"
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 2)
	slots_scroll.add_child(_slots_box)

	var merc_panel := UITheme.make_field_sheet("paper", 14)
	merc_panel.name = "ActiveMercPanel"
	merc_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connected_panel.add_child(merc_panel)
	var merc_col := VBoxContainer.new()
	merc_col.add_theme_constant_override("separation", 3)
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
	_merc_summary_label = UITheme.make_label("", 12, UITheme.COLOR_PAPER_INK, true)
	_merc_summary_label.name = "ActiveMercSummary"
	_merc_summary_label.add_theme_constant_override("line_spacing", 2)
	merc_col.add_child(_merc_summary_label)

	var coverage_panel := UITheme.make_field_sheet("paper", 15)
	coverage_panel.name = "SectionCoveragePanel"
	coverage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coverage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coverage_panel.size_flags_stretch_ratio = 1.05
	_connected_panel.add_child(coverage_panel)
	var coverage_col := VBoxContainer.new()
	coverage_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coverage_col.add_theme_constant_override("separation", 4)
	coverage_panel.add_child(coverage_col)
	var coverage_head := HBoxContainer.new()
	coverage_head.add_theme_constant_override("separation", 8)
	coverage_col.add_child(coverage_head)
	var coverage_title := UITheme.make_display_label("Section Coverage", 21, UITheme.COLOR_PAPER_INK, false)
	coverage_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coverage_head.add_child(coverage_title)
	var coverage_hint := UITheme.make_label("ADVISORY", 9, UITheme.COLOR_PAPER_MUTED, false)
	coverage_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coverage_head.add_child(coverage_hint)
	coverage_col.add_child(UITheme.make_divider(Color(0.22, 0.18, 0.11, 0.30), 1))
	var coverage_scroll := ScrollContainer.new()
	coverage_scroll.name = "SectionCoverageScroll"
	coverage_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	coverage_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coverage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	coverage_col.add_child(coverage_scroll)
	_coverage_label = UITheme.make_label("", 11, UITheme.COLOR_PAPER_INK, true)
	_coverage_label.name = "SectionCoverageText"
	_coverage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coverage_label.add_theme_constant_override("line_spacing", 2)
	coverage_scroll.add_child(_coverage_label)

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
	var merc := GameState.get_active_merc()
	if merc == null:
		_merc_summary_label.text = "NO MERCENARY MUSTERED"
		UITheme.set_chip_text(_merc_status_chip, "NONE")
		_style_paper_chip(_merc_status_chip, UITheme.COLOR_PAPER_MUTED)
		if _coverage_label != null:
			_coverage_label.text = "No mercenary in the section."
		return
	var era := GameState.active_era_id()
	var side := _lobby_player_side(merc)
	var person := GameState.get_merc_dict(merc.merc_uuid)
	var resolved := GameState.resolve_merc_kit(person, side, era)
	var soft_raw: Variant = resolved.get("soft_labels", [])
	var soft := CompanyDisplay.soft_labels_text(soft_raw as Array if typeof(soft_raw) == TYPE_ARRAY else [])
	var pattern_label := str(resolved.get("pattern_label", CompanyDisplay.pattern_label(str(merc.kit.pattern_id), era)))
	var legend_badge := CompanyDisplay.legend_badge(person, era)
	var deeds_count := DeedsRules.distinct_deed_ids(person).size()
	var tier_text := CompanyDisplay.recruit_tier_label(str(merc.recruit_tier), era)
	var origin_raw: Variant = person.get("origin", {})
	var origin_label := str((origin_raw as Dictionary).get("label", "")) if typeof(origin_raw) == TYPE_DICTIONARY else ""
	_merc_summary_label.text = "%s  \u00b7  %s\n%s  \u00b7  %s  \u00b7  %s\n%s  \u00b7  deeds %d  \u00b7  %s" % [
		merc.display_name(), origin_label,
		pattern_label, CompanyDisplay.tier_label(str(merc.kit.tier), era), soft,
		tier_text, deeds_count, legend_badge,
	]
	var status_text := "FIT" if not merc.wounded else "WOUNDED 70 HP"
	var status_color := UITheme.COLOR_PAPER_GREEN if not merc.wounded else UITheme.COLOR_PAPER_RED
	UITheme.set_chip_text(_merc_status_chip, status_text)
	_style_paper_chip(_merc_status_chip, status_color)
	_refresh_section_coverage(era, side)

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
	_coverage_label.text = "\n".join(lines)


func _lobby_player_side(_merc: MercenaryData) -> String:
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
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	row.add_theme_stylebox_override("panel", style)
	row.set_meta("locked", locked)
	row.set_meta("open_slot", open_slot)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	row.add_child(h)
	if open_slot:
		h.add_child(UITheme.make_status_dot(Color(0.22, 0.18, 0.11, 0.35), 5.0))
		var open_label := UITheme.make_label("OPEN SLOT", 10, UITheme.COLOR_PAPER_MUTED, false)
		open_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(open_label)
		return row
	h.add_child(UITheme.make_status_dot(UITheme.COLOR_PAPER_GREEN if locked else UITheme.COLOR_PAPER_RED, 6.0))
	var name_label := UITheme.make_label(who, 14, UITheme.COLOR_PAPER_RED if is_me else UITheme.COLOR_PAPER_INK, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(name_label)
	if is_host:
		var host_glyph := UITheme.make_glyph("star", 13.0, UITheme.COLOR_PAPER_RED, 0.85)
		host_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		host_glyph.tooltip_text = "Host"
		h.add_child(host_glyph)
	if is_me:
		var me_label := UITheme.make_label("YOU", 9, UITheme.COLOR_PAPER_RED, false)
		me_label.name = "SlotYouLabel"
		me_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(me_label)
	var lock_glyph := UITheme.make_glyph("check" if locked else "dot", 13.0, UITheme.COLOR_PAPER_GREEN if locked else UITheme.COLOR_PAPER_RED, 0.92)
	lock_glyph.name = "SlotLockGlyph"
	lock_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lock_glyph.tooltip_text = "Locked" if locked else "Waiting"
	h.add_child(lock_glyph)
	return row

func _refresh_slots(my_id: int) -> void:
	if _slots_box == null:
		return
	_clear_slots()
	var list := SessionNet.get_player_list()
	if list.is_empty():
		var empty := UITheme.make_label("OPEN SLOTS", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
		empty.name = "EmptySlotsLabel"
		_slots_box.add_child(empty)
		for i in range(3):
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
