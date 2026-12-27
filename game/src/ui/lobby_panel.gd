class_name LobbyPanel
extends VBoxContainer

## Reusable ENet LAN lobby content (session controls, copyable host address,
## 4-step guide, live squad slots and active mercenary preview). Embedded both
## in the standalone lobby.tscn wrapper and the command shell Multiplayer tab.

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
	add_theme_constant_override("separation", 6)
	_lan_ip = _local_lan_ip()

	var status_panel := UITheme.make_panel("status", 10)
	status_panel.name = "LobbyStatusPanel"
	add_child(status_panel)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	status_panel.add_child(status_row)
	status_row.add_child(UITheme.make_status_dot(UITheme.COLOR_GOLD, 8.0))
	_status = UITheme.make_label("Ready to host or join.", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_status.name = "LobbyStatus"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status)
	_connection_chip = UITheme.make_chip("OFFLINE", UITheme.COLOR_MUTED)
	_connection_chip.name = "ConnectionChip"
	_connection_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_connection_chip)
	_squad_chip = UITheme.make_chip("0 / 7 PLAYERS", UITheme.COLOR_GOLD)
	_squad_chip.name = "SquadChip"
	_squad_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_squad_chip)
	_version_chip = UITheme.make_chip("VERSION -", UITheme.COLOR_MUTED)
	_version_chip.name = "VersionChip"
	_version_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_version_chip)

	var body := HBoxContainer.new()
	body.name = "LobbyBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	add_child(body)

	# Left: session controls
	var left := UITheme.make_panel("panel", 12)
	left.name = "SessionPanel"
	left.custom_minimum_size = Vector2(430.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	left.add_child(vbox)

	var title := UITheme.make_section_header("Session Controls", "Port 7000", UITheme.COLOR_GOLD)
	vbox.add_child(title)

	var steps := HBoxContainer.new()
	steps.name = "LobbySteps"
	steps.add_theme_constant_override("separation", 5)
	vbox.add_child(steps)
	for step_text in ["1 HOST", "2 JOIN BY IP", "3 LOCK IN", "4 HOST STARTS"]:
		var step_chip := UITheme.make_chip(str(step_text), UITheme.COLOR_BRASS_PALE)
		step_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.add_child(step_chip)
	var hint := UITheme.make_label(
		"Host or join, everyone locks in, then the host starts. Same game version required.",
		UITheme.FONT_SMALL,
		UITheme.COLOR_MUTED,
		true
	)
	vbox.add_child(hint)

	var fields_panel := UITheme.make_panel("alt", 10)
	fields_panel.name = "ConnectionFieldsPanel"
	vbox.add_child(fields_panel)
	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 10)
	fields_panel.add_child(fields)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 3)
	fields.add_child(name_col)
	var name_label := UITheme.make_label("Player name", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	name_col.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.name = "PlayerNameEdit"
	_name_edit.placeholder_text = "Player name"
	_name_edit.text = "Player"
	_name_edit.custom_minimum_size = Vector2(0.0, 36.0)
	name_col.add_child(_name_edit)

	var addr_col := VBoxContainer.new()
	addr_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_col.add_theme_constant_override("separation", 3)
	fields.add_child(addr_col)
	var addr_label := UITheme.make_label("Host IP address (join only)", UITheme.FONT_MICRO, UITheme.COLOR_MUTED, false)
	addr_col.add_child(addr_label)
	_address = LineEdit.new()
	_address.name = "HostAddressEdit"
	_address.placeholder_text = "127.0.0.1"
	_address.text = "127.0.0.1"
	_address.custom_minimum_size = Vector2(0.0, 36.0)
	addr_col.add_child(_address)

	var host_info_panel := UITheme.make_panel("inset", 9)
	host_info_panel.name = "HostAddressPanel"
	vbox.add_child(host_info_panel)
	var host_info_row := HBoxContainer.new()
	host_info_row.add_theme_constant_override("separation", 8)
	host_info_panel.add_child(host_info_row)
	var host_info_col := VBoxContainer.new()
	host_info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_info_col.add_theme_constant_override("separation", 2)
	host_info_row.add_child(host_info_col)
	var host_info_kicker := UITheme.make_label("HOST ADDRESS TO SHARE", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	host_info_col.add_child(host_info_kicker)
	_host_info_edit = LineEdit.new()
	_host_info_edit.name = "HostAddressInfo"
	_host_info_edit.text = _host_share_text()
	_host_info_edit.editable = false
	_host_info_edit.custom_minimum_size = Vector2(0.0, 34.0)
	_host_info_edit.tooltip_text = "Share this address (and port) with LAN players."
	host_info_col.add_child(_host_info_edit)
	_copy_host_btn = UITheme.make_button("Copy Address", "secondary", Vector2(112.0, 36.0))
	_copy_host_btn.name = "CopyHostAddressButton"
	_copy_host_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_host_btn.tooltip_text = "Copy the host address to the clipboard."
	_copy_host_btn.pressed.connect(_on_copy_host_address)
	host_info_row.add_child(_copy_host_btn)

	var buttons := HBoxContainer.new()
	buttons.name = "SessionConnectActions"
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)

	_host_btn = UITheme.make_button("Host Session", "primary", Vector2(0.0, 42.0))
	_host_btn.name = "HostButton"
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.tooltip_text = "Open a LAN session on port 7000."
	_host_btn.pressed.connect(_on_host)
	buttons.add_child(_host_btn)

	_join_btn = UITheme.make_button("Join Session", "secondary", Vector2(0.0, 42.0))
	_join_btn.name = "JoinButton"
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.tooltip_text = "Join the host IP on port 7000."
	_join_btn.pressed.connect(_on_join)
	buttons.add_child(_join_btn)

	var buttons2 := HBoxContainer.new()
	buttons2.name = "SessionSquadActions"
	buttons2.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons2)

	_lock_btn = UITheme.make_button("Lock In", "secondary", Vector2(0.0, 42.0))
	_lock_btn.name = "LockButton"
	_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_btn.tooltip_text = "Mark yourself ready. The host can start when everyone is locked in."
	_lock_btn.pressed.connect(_on_toggle_lock)
	buttons2.add_child(_lock_btn)

	_start_btn = UITheme.make_button("Start Mission (Host)", "primary", Vector2(0.0, 42.0))
	_start_btn.name = "StartButton"
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.tooltip_text = "Host only: launch when every player is locked in."
	_start_btn.pressed.connect(_on_start)
	buttons2.add_child(_start_btn)

	var divider := UITheme.make_divider()
	vbox.add_child(divider)

	var contract_panel := UITheme.make_panel("alt", 9)
	contract_panel.name = "LobbyContractPanel"
	vbox.add_child(contract_panel)
	var contract_col := VBoxContainer.new()
	contract_col.add_theme_constant_override("separation", 2)
	contract_panel.add_child(contract_col)
	contract_col.add_child(UITheme.make_label("SELECTED CONTRACT", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false))
	_contract_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, true)
	_contract_label.name = "ContractLabel"
	contract_col.add_child(_contract_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var footer_row := HBoxContainer.new()
	footer_row.name = "LobbyFooterRow"
	footer_row.add_theme_constant_override("separation", 8)
	vbox.add_child(footer_row)

	_disconnect_btn = UITheme.make_button("Disconnect", "danger", Vector2(0.0, 38.0))
	_disconnect_btn.name = "DisconnectButton"
	_disconnect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_disconnect_btn.tooltip_text = "Leave the current session."
	_disconnect_btn.pressed.connect(func() -> void:
		SessionNet.disconnect_session()
		_status.text = "Disconnected."
		_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
		_refresh()
	)
	footer_row.add_child(_disconnect_btn)

	if show_back_buttons:
		var back_btn := UITheme.make_button("Back to Hub", "ghost", Vector2(0.0, 38.0))
		back_btn.name = "BackToHubFooterButton"
		back_btn.tooltip_text = "Disconnect and return to the command post."
		back_btn.pressed.connect(func() -> void:
			SessionNet.disconnect_session()
			back_to_command_requested.emit()
		)
		footer_row.add_child(back_btn)
	else:
		var stay_hint := UITheme.make_label("Session stays open while you manage the roster.", UITheme.FONT_MICRO, UITheme.COLOR_DIM, true)
		stay_hint.name = "LobbyFooterHint"
		stay_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer_row.add_child(stay_hint)

	# Right: squad/session readout + active mercenary preview
	var right := VBoxContainer.new()
	right.name = "LobbyRight"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)

	var session_panel := UITheme.make_panel("panel", 11)
	session_panel.name = "SessionReadoutPanel"
	session_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(session_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	session_panel.add_child(rv)
	var readout_title := UITheme.make_section_header("Session Readout", "Squad status", UITheme.COLOR_GOLD)
	rv.add_child(readout_title)
	_players = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_players.name = "PlayersLabel"
	rv.add_child(_players)
	var readout_divider := UITheme.make_divider()
	rv.add_child(readout_divider)
	var slots_title := UITheme.make_label("SQUAD SLOTS  //  UP TO 7 PLAYERS (1 HOST + 6 CLIENTS)", UITheme.FONT_MICRO, UITheme.COLOR_BRASS_PALE, false)
	rv.add_child(slots_title)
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

	var merc_panel := UITheme.make_panel("hero", 10)
	merc_panel.name = "ActiveMercPanel"
	merc_panel.custom_minimum_size = Vector2(0.0, 168.0)
	right.add_child(merc_panel)

	var merc_row := HBoxContainer.new()
	merc_row.add_theme_constant_override("separation", 12)
	merc_panel.add_child(merc_row)

	_merc_preview = MercenaryModelPreview.new()
	_merc_preview.name = "LobbyMercPreview"
	_merc_preview.compact = true
	_merc_preview.custom_minimum_size = Vector2(118.0, 136.0)
	merc_row.add_child(_merc_preview)

	var merc_info := VBoxContainer.new()
	merc_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_info.add_theme_constant_override("separation", 4)
	merc_info.alignment = BoxContainer.ALIGNMENT_CENTER
	merc_row.add_child(merc_info)
	var merc_title_row := HBoxContainer.new()
	merc_title_row.add_theme_constant_override("separation", 6)
	merc_info.add_child(merc_title_row)
	var merc_title := UITheme.make_label("DEPLOYING OPERATIVE", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false)
	merc_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_title_row.add_child(merc_title)
	_merc_status_chip = UITheme.make_chip("NO MERC", UITheme.COLOR_DIM)
	_merc_status_chip.name = "LobbyMercStatusChip"
	merc_title_row.add_child(_merc_status_chip)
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
	_status.text = "Copied host address: %s. Share it with your squad." % text
	_copy_host_btn.text = "Copied"


func _refresh_active_merc_card() -> void:
	if _merc_preview == null:
		return
	var merc := GameState.get_active_merc()
	if merc == null:
		_merc_preview.visible = false
		_merc_preview.set_merc(null)
		_merc_summary_label.text = "No mercenary recruited yet.\nRecruit in the Recruit tab before deploying as a squad."
		UITheme.set_chip_text(_merc_status_chip, "NO MERC")
		UITheme.restyle_chip(_merc_status_chip, UITheme.COLOR_DIM)
		return
	_merc_preview.visible = true
	_merc_preview.set_merc(merc)
	_merc_summary_label.text = "%s\n%s  |  Lv %d  |  %s\nWeapon: %s" % [
		merc.display_name(),
		IdentityRules.role_title(merc.class_type),
		merc.level,
		merc.rarity.capitalize(),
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


func _content_weapon_name(class_type: String) -> String:
	var content := ContentService.new()
	var weapon := content.get_weapon_for_class(class_type)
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
	_status.text = "Hosting on port 7000. Share your LAN IP with other players." if ok else _status.text
	_refresh()


func _on_join() -> void:
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	var addr := _address.text.strip_edges()
	if addr == "":
		_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_status.text = "Enter the host IP address first."
		return
	var ok := SessionNet.join_session(addr, _player_name())
	_status.text = "Joining %s:7000..." % addr if ok else _status.text
	_refresh()


func _on_toggle_lock() -> void:
	var mp := _multiplayer_api()
	if mp == null or SessionNet.peer == null:
		_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_status.text = "Host or join a session first."
		return
	var my_peer := mp.get_unique_id()
	var locked := false
	if SessionNet.players.has(my_peer):
		locked = not bool(SessionNet.players[my_peer].get("locked", false))
	SessionNet.set_locked(locked)
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	_status.text = "You are %s." % ("LOCKED IN" if locked else "not locked in")
	_refresh()


func _on_start() -> void:
	if not SessionNet.is_host:
		_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
		_status.text = "Only the host can start the mission."
		return
	var contract_id := "contract_0"
	if GameState.active_contract != null and str(GameState.active_contract.id) != "":
		contract_id = str(GameState.active_contract.id)
	else:
		var contracts := GameState.new_contracts()
		if not contracts.is_empty():
			contract_id = str(contracts[0].id)
	_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	_status.text = "Requesting mission start..."
	SessionNet.request_start_mission(contract_id)


func _on_error(message: String) -> void:
	if _status == null:
		return
	_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
	_status.text = "Error: %s" % message


func _on_mission_started(start_contract_id: String) -> void:
	# SessionNet already applied contract metadata to GameState.active_contract.
	var contract: ContractData = GameState.active_contract
	if contract == null:
		contract = ContractData.new(start_contract_id, "wwii", false, 1.0)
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
		6
	)
	if not open_slot:
		style.border_width_left = 3
		style.border_color = UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING
	row.add_theme_stylebox_override("panel", style)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	row.add_child(h)
	if open_slot:
		h.add_child(UITheme.make_status_dot(UITheme.COLOR_DIM, 6.0))
		var open_label := UITheme.make_label(who, UITheme.FONT_MICRO, UITheme.COLOR_DIM, false)
		open_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(open_label)
		var chip := UITheme.make_chip("OPEN", UITheme.COLOR_DIM)
		h.add_child(chip)
		return row
	h.add_child(UITheme.make_status_dot(UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING, 7.0))
	var name_label := UITheme.make_label(who, UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT if is_me else UITheme.COLOR_TEXT, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(name_label)
	if is_host:
		var host_chip := UITheme.make_chip("HOST", UITheme.COLOR_GOLD)
		h.add_child(host_chip)
	if is_me:
		var me_chip := UITheme.make_chip("YOU", UITheme.COLOR_INFO)
		h.add_child(me_chip)
	var lock_chip := UITheme.make_chip("LOCKED" if locked else "NOT LOCKED", UITheme.COLOR_SUCCESS if locked else UITheme.COLOR_WARNING)
	h.add_child(lock_chip)
	return row


func _refresh_slots(my_id: int) -> void:
	if _slots_box == null:
		return
	_clear_slots()
	var list := SessionNet.get_player_list()
	if list.is_empty():
		var empty := UITheme.make_label(
			"No players in session yet.\nHost or join to open squad slots. Up to 7 players (1 host + 6 clients).",
			UITheme.FONT_MICRO,
			UITheme.COLOR_MUTED,
			true
		)
		empty.name = "EmptySlotsLabel"
		_slots_box.add_child(empty)
		for i in range(3):
			_slots_box.add_child(_make_slot_row("Open squad slot %d" % (i + 1), false, false, false, true))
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
		_slots_box.add_child(_make_slot_row("Open squad slot %d" % (shown + i + 1), false, false, false, true))


func _refresh() -> void:
	if _status == null:
		return
	var mp := _multiplayer_api()
	var connected := SessionNet.peer != null
	var my_id := mp.get_unique_id() if (mp != null and connected) else 1
	var lines: Array[String] = []
	lines.append("Version: %s (all players must match)" % str(SessionNet.get_game_version()))
	lines.append("Status: %s" % ("Connected" if connected else "Not connected"))
	lines.append("Role: %s" % ("Host" if SessionNet.is_host else ("Client" if connected else "-")))
	lines.append("Mission active: %s" % str(SessionNet.mission_active))
	var all_locked := not SessionNet.players.is_empty()
	for p in SessionNet.get_player_list():
		if not bool(p.get("locked", false)):
			all_locked = false
			break
	lines.append("All locked in: %s" % ("Yes" if all_locked else "No"))
	var selected_id := SessionNet.contract_id
	if selected_id == "" and GameState.active_contract != null:
		selected_id = str(GameState.active_contract.id)
	lines.append("Contract: %s" % (selected_id if selected_id != "" else "(none selected)"))
	if GameState.active_contract != null:
		lines.append("Selected: %s (%s, hard=%s)" % [GameState.active_contract.id, GameState.active_contract.era, str(GameState.active_contract.is_hard)])
	# Preserve explicit error/status messages when no new error lands.
	var cur := _status.text
	var is_error := cur.begins_with("Error:") or cur.begins_with("Enter ") or cur.begins_with("Only the host")
	if not is_error:
		if not connected:
			_status.text = "Ready to host or join."
		elif SessionNet.is_host:
			_status.text = "Hosting on port 7000. Waiting for players..."
		else:
			_status.text = "Connected. Lock in when ready."
		_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
	var p_lines: Array[String] = []
	p_lines.append_array(lines)
	p_lines.append("")
	p_lines.append("Players:")
	if SessionNet.players.is_empty():
		p_lines.append("- (none)")
	else:
		for p in SessionNet.get_player_list():
			var who := str(p.get("name", "Player"))
			var is_me := int(p.get("id", -1)) == my_id
			if is_me:
				who += " (you)"
			p_lines.append("- %s  [%s]" % [who, ("LOCKED" if bool(p.get("locked", false)) else "not locked")])
	_players.text = "\n".join(p_lines)

	var contract_text := "Contract: %s" % (selected_id if selected_id != "" else "(none selected - default contract will be used)")
	if GameState.active_contract != null:
		contract_text += "\nActive contract: %s (%s)" % [GameState.active_contract.id, str(GameState.active_contract.era).to_upper()]
	_contract_label.text = contract_text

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
		UITheme.set_chip_text(_squad_chip, "%d / %d PLAYERS" % [SessionNet.players.size(), MAX_SQUAD_SLOTS])
		UITheme.restyle_chip(_squad_chip, UITheme.COLOR_SUCCESS if all_locked and not SessionNet.players.is_empty() else UITheme.COLOR_GOLD)
	if _version_chip != null:
		UITheme.set_chip_text(_version_chip, "VERSION %s" % str(SessionNet.get_game_version()))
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
		_lock_btn.text = "Unlock" if my_locked else "Lock In"
	if _start_btn != null:
		_start_btn.disabled = (not connected) or (not SessionNet.is_host) or (not all_locked) or SessionNet.players.is_empty()
		if SessionNet.is_host and connected and not all_locked:
			_start_btn.text = "Start Mission (waiting for lock-in)"
		else:
			_start_btn.text = "Start Mission (Host)"
	lobby_updated.emit()
