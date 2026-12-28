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
var _merc_preview: MercenaryModelPreview
var _merc_summary_label: Label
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


func set_page_active(active: bool) -> void:
	if _merc_preview != null:
		_merc_preview.set_render_active(active)


func _build_ui() -> void:
	name = "LobbyRoot"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 7)
	_lan_ip = _local_lan_ip()

	var status_panel := UITheme.make_panel("status", 6)
	status_panel.name = "LobbyStatusPanel"
	add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 7)
	status_panel.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_GOLD, 7.0))
	_status = UITheme.make_label("Ready", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, false)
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
	body.add_theme_constant_override("separation", 9)
	add_child(body)

	var left := UITheme.make_panel("panel", 10)
	left.name = "SessionPanel"
	left.custom_minimum_size = Vector2(392.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.add_child(vbox)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 5)
	vbox.add_child(title_row)
	var title_glyph := UITheme.make_glyph("radio", 16.0, UITheme.COLOR_BRASS_PALE, 0.9)
	title_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(title_glyph)
	title_row.add_child(UITheme.make_label("LAN SESSION", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))

	_fields_panel = UITheme.make_panel("alt", 8)
	_fields_panel.name = "ConnectionFieldsPanel"
	vbox.add_child(_fields_panel)
	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 8)
	_fields_panel.add_child(fields)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 2)
	fields.add_child(name_col)
	var name_label := UITheme.make_label("CALLSIGN", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	name_col.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.name = "PlayerNameEdit"
	_name_edit.placeholder_text = "Player"
	_name_edit.text = "Player"
	_name_edit.custom_minimum_size = Vector2(0.0, 32.0)
	name_col.add_child(_name_edit)

	var addr_col := VBoxContainer.new()
	addr_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_col.add_theme_constant_override("separation", 2)
	fields.add_child(addr_col)
	var addr_label := UITheme.make_label("HOST IP", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	addr_col.add_child(addr_label)
	_address = LineEdit.new()
	_address.name = "HostAddressEdit"
	_address.placeholder_text = "127.0.0.1"
	_address.text = "127.0.0.1"
	_address.custom_minimum_size = Vector2(0.0, 32.0)
	addr_col.add_child(_address)

	_host_panel = UITheme.make_panel("inset", 7)
	_host_panel.name = "HostAddressPanel"
	vbox.add_child(_host_panel)
	var host_info_row := HBoxContainer.new()
	host_info_row.add_theme_constant_override("separation", 6)
	_host_panel.add_child(host_info_row)
	var host_glyph := UITheme.make_glyph("signal", 15.0, UITheme.COLOR_BRASS_PALE, 0.85)
	host_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host_info_row.add_child(host_glyph)
	_host_info_edit = LineEdit.new()
	_host_info_edit.name = "HostAddressInfo"
	_host_info_edit.text = _host_share_text()
	_host_info_edit.editable = false
	_host_info_edit.custom_minimum_size = Vector2(0.0, 30.0)
	_host_info_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_info_edit.tooltip_text = "LAN address"
	host_info_row.add_child(_host_info_edit)
	_copy_host_btn = UITheme.make_button("COPY", "secondary", Vector2(66.0, 30.0))
	_copy_host_btn.name = "CopyHostAddressButton"
	_copy_host_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_host_btn.add_theme_font_size_override("font_size", UITheme.FONT_MICRO)
	_copy_host_btn.tooltip_text = "Copy address"
	_copy_host_btn.pressed.connect(_on_copy_host_address)
	host_info_row.add_child(_copy_host_btn)

	_connect_buttons = HBoxContainer.new()
	_connect_buttons.name = "SessionConnectActions"
	_connect_buttons.add_theme_constant_override("separation", 7)
	vbox.add_child(_connect_buttons)
	_host_btn = UITheme.make_button("HOST", "primary", Vector2(0.0, 38.0))
	_host_btn.name = "HostButton"
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.tooltip_text = "Host on port 7000"
	_host_btn.pressed.connect(_on_host)
	UITheme.add_button_glyph(_host_btn, "signal", UITheme.COLOR_GOLD_DARK, 15.0, 10.0)
	_host_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_connect_buttons.add_child(_host_btn)
	_join_btn = UITheme.make_button("JOIN", "secondary", Vector2(0.0, 38.0))
	_join_btn.name = "JoinButton"
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.tooltip_text = "Join host IP"
	_join_btn.pressed.connect(_on_join)
	_join_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_connect_buttons.add_child(_join_btn)

	_connected_actions = VBoxContainer.new()
	_connected_actions.name = "ConnectedActions"
	_connected_actions.add_theme_constant_override("separation", 6)
	vbox.add_child(_connected_actions)
	var squad_actions := HBoxContainer.new()
	squad_actions.name = "SessionSquadActions"
	squad_actions.add_theme_constant_override("separation", 7)
	_connected_actions.add_child(squad_actions)
	_lock_btn = UITheme.make_button("LOCK IN", "secondary", Vector2(0.0, 36.0))
	_lock_btn.name = "LockButton"
	_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_btn.tooltip_text = "Mark ready"
	_lock_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_lock_btn.pressed.connect(_on_toggle_lock)
	squad_actions.add_child(_lock_btn)
	_start_btn = UITheme.make_button("START MISSION", "primary", Vector2(0.0, 36.0))
	_start_btn.name = "StartButton"
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.tooltip_text = "Host launches when all players lock in"
	_start_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_start_btn.pressed.connect(_on_start)
	squad_actions.add_child(_start_btn)
	_disconnect_btn = UITheme.make_button("DISCONNECT", "danger", Vector2(0.0, 34.0))
	_disconnect_btn.name = "DisconnectButton"
	_disconnect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_disconnect_btn.tooltip_text = "Leave session"
	_disconnect_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	_disconnect_btn.pressed.connect(func() -> void:
		SessionNet.disconnect_session()
		_status.text = "Disconnected"
		_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
		_refresh()
	)
	_connected_actions.add_child(_disconnect_btn)

	_contract_panel = UITheme.make_panel("alt", 7)
	_contract_panel.name = "LobbyContractPanel"
	vbox.add_child(_contract_panel)
	var contract_row := HBoxContainer.new()
	contract_row.add_theme_constant_override("separation", 6)
	_contract_panel.add_child(contract_row)
	var contract_glyph := UITheme.make_glyph("flag", 14.0, UITheme.COLOR_BRASS_PALE, 0.85)
	contract_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	contract_row.add_child(contract_glyph)
	_contract_label = UITheme.make_label("NO CONTRACT", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	_contract_label.name = "ContractLabel"
	_contract_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contract_label.clip_text = true
	_contract_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	contract_row.add_child(_contract_label)

	var right := VBoxContainer.new()
	right.name = "LobbyRight"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 7)
	body.add_child(right)

	_idle_hero = UITheme.make_panel("hero", 14)
	_idle_hero.name = "LobbyIdleHero"
	_idle_hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_idle_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_idle_hero)
	var idle_col := VBoxContainer.new()
	idle_col.alignment = BoxContainer.ALIGNMENT_CENTER
	idle_col.add_theme_constant_override("separation", 5)
	_idle_hero.add_child(idle_col)
	var idle_glyph := UITheme.make_glyph("multiplayer", 92.0, UITheme.COLOR_BRASS_PALE, 0.68)
	idle_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	idle_col.add_child(idle_glyph)
	var idle_title := UITheme.make_label("LAN CO-OP", UITheme.FONT_HEADING, UITheme.COLOR_GOLD, false)
	idle_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_title)
	var idle_sub := UITheme.make_label("1 HOST · 6 CLIENTS", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	idle_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idle_col.add_child(idle_sub)

	_connected_panel = VBoxContainer.new()
	_connected_panel.name = "LobbyConnectedPanel"
	_connected_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_connected_panel.add_theme_constant_override("separation", 7)
	_connected_panel.visible = false
	right.add_child(_connected_panel)

	var session_panel := UITheme.make_panel("panel", 9)
	session_panel.name = "SessionReadoutPanel"
	session_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_connected_panel.add_child(session_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	session_panel.add_child(rv)
	var readout_head := HBoxContainer.new()
	readout_head.add_theme_constant_override("separation", 5)
	rv.add_child(readout_head)
	var readout_glyph := UITheme.make_glyph("multiplayer", 15.0, UITheme.COLOR_BRASS_PALE, 0.85)
	readout_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	readout_head.add_child(readout_glyph)
	_players = UITheme.make_label("OFFLINE", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	_players.name = "PlayersLabel"
	_players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout_head.add_child(_players)
	var slots_scroll := ScrollContainer.new()
	slots_scroll.name = "SquadSlotsScroll"
	slots_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	slots_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	rv.add_child(slots_scroll)
	_slots_box = VBoxContainer.new()
	_slots_box.name = "SquadSlots"
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 4)
	slots_scroll.add_child(_slots_box)

	var merc_panel := UITheme.make_panel("hero", 7)
	merc_panel.name = "ActiveMercPanel"
	merc_panel.custom_minimum_size = Vector2(0.0, 122.0)
	_connected_panel.add_child(merc_panel)
	var merc_row := HBoxContainer.new()
	merc_row.add_theme_constant_override("separation", 8)
	merc_panel.add_child(merc_row)
	_merc_preview = MercenaryModelPreview.new()
	_merc_preview.name = "LobbyMercPreview"
	_merc_preview.compact = true
	_merc_preview.custom_minimum_size = Vector2(82.0, 104.0)
	merc_row.add_child(_merc_preview)
	var merc_info := VBoxContainer.new()
	merc_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_info.alignment = BoxContainer.ALIGNMENT_CENTER
	merc_info.add_theme_constant_override("separation", 3)
	merc_row.add_child(merc_info)
	var merc_top := HBoxContainer.new()
	merc_top.add_theme_constant_override("separation", 5)
	merc_info.add_child(merc_top)
	var merc_title := UITheme.make_label("ACTIVE", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false)
	merc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_top.add_child(merc_title)
	_merc_status_chip = UITheme.make_chip("NONE", UITheme.COLOR_DIM)
	_merc_status_chip.name = "LobbyMercStatusChip"
	merc_top.add_child(_merc_status_chip)
	_merc_summary_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_merc_summary_label.name = "ActiveMercSummary"
	merc_info.add_child(_merc_summary_label)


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


func _refresh_active_merc_card() -> void:
	if _merc_preview == null:
		return
	var merc := GameState.get_active_merc()
	if merc == null:
		_merc_preview.visible = false
		_merc_preview.set_merc(null)
		_merc_summary_label.text = "NO OPERATIVE"
		UITheme.set_chip_text(_merc_status_chip, "NONE")
		UITheme.restyle_chip(_merc_status_chip, UITheme.COLOR_DIM)
		return
	_merc_preview.visible = true
	_merc_preview.player_side = _lobby_player_side(merc)
	_merc_preview.set_merc(merc)
	var content := ContentService.new()
	_merc_summary_label.text = "%s\n%s · LV %d · %s" % [
		merc.display_name(),
		content.role_label_for_class(merc.class_type),
		merc.level,
		_content_weapon_name(merc.class_type),
	]
	var status_text := "READY"
	var status_color := UITheme.COLOR_SUCCESS
	if merc.state == "dead":
		status_text = "KIA"
		status_color = UITheme.COLOR_DANGER
	elif merc.state == "extracted":
		status_text = "EXTRACTED"
		status_color = UITheme.COLOR_WARNING
	UITheme.set_chip_text(_merc_status_chip, status_text)
	UITheme.restyle_chip(_merc_status_chip, status_color)


func _lobby_player_side(merc: MercenaryData) -> String:
	if GameState.active_contract != null and str(GameState.active_contract.player_side) != "":
		return str(GameState.active_contract.player_side)
	if merc != null:
		return IdentityRules.origin_side(str(merc.origin))
	return ContentService.DEFAULT_PLAYER_SIDE


func _content_weapon_name(class_type: String) -> String:
	var content := ContentService.new()
	var side := GameState.active_contract.player_side if GameState.active_contract != null else ContentService.DEFAULT_PLAYER_SIDE
	var weapon := content.get_weapon_for_class(class_type, side)
	return str(weapon.get("name", "Class weapon"))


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
		contract = ContractData.new(start_contract_id, "ww1", false, 1.0)
	GameState.start_mission(contract)
	mission_launch_requested.emit()


func _clear_slots() -> void:
	for child in _slots_box.get_children():
		_slots_box.remove_child(child)
		child.queue_free()


func _make_slot_row(who: String, locked: bool, is_me: bool, is_host: bool, open_slot: bool = false) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = "OpenSlotRow" if open_slot else "PlayerSlotRow"
	var style := UITheme.panel_box(
		UITheme.COLOR_PANEL_ALT if open_slot else UITheme.COLOR_CARD,
		UITheme.COLOR_BORDER_SOFT,
		1,
		5,
		5
	)
	if not open_slot:
		style.border_width_left = 3
		style.border_color = UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING
	row.add_theme_stylebox_override("panel", style)
	row.set_meta("locked", locked)
	row.set_meta("open_slot", open_slot)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	row.add_child(h)
	if open_slot:
		h.add_child(UITheme.make_status_dot(UITheme.COLOR_DIM, 5.0))
		var open_label := UITheme.make_label("OPEN", UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
		open_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(open_label)
		return row
	h.add_child(UITheme.make_status_dot(UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING, 6.0))
	var name_label := UITheme.make_label(who, UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT if is_me else UITheme.COLOR_TEXT, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(name_label)
	if is_host:
		var host_glyph := UITheme.make_glyph("star", 13.0, UITheme.COLOR_GOLD, 0.95)
		host_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		host_glyph.tooltip_text = "Host"
		h.add_child(host_glyph)
	if is_me:
		var me_label := UITheme.make_label("YOU", UITheme.FONT_MICRO, UITheme.COLOR_INFO, false)
		me_label.name = "SlotYouLabel"
		me_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(me_label)
	var lock_glyph := UITheme.make_glyph("check" if locked else "dot", 13.0, UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING, 0.95)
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
