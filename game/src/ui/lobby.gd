extends Control

## ENet LAN lobby screen (host/join/lock-in/start) with shared command-post styling.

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


func _ready() -> void:
	_build_ui()
	SessionNet.lobby_changed.connect(_refresh)
	SessionNet.session_error.connect(_on_error)
	SessionNet.mission_started.connect(_on_mission_started)
	_refresh_active_merc_card()
	_refresh()


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self)
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"Janus Co-op // LAN Session",
		"Multiplayer Lobby",
		"Host or join a session, lock in, and launch together. All players must use the same game version."
	)
	var header_right := header["right"] as HBoxContainer
	var hub_btn := UITheme.make_button("Back to Hub", "secondary", Vector2(118.0, 36.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.pressed.connect(func() -> void:
		SessionNet.disconnect_session()
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
	)
	header_right.add_child(hub_btn)
	var settings_btn := UITheme.make_button("Settings", "ghost", Vector2(84.0, 36.0))
	settings_btn.name = "SettingsButton"
	settings_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://game/src/ui/settings.tscn"))
	header_right.add_child(settings_btn)

	var status_panel := UITheme.make_panel("status", 10)
	root.add_child(status_panel)
	_status = UITheme.make_label("Ready to host or join.", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_status.name = "LobbyStatus"
	status_panel.add_child(_status)

	var body := HBoxContainer.new()
	body.name = "LobbyBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITheme.SPACE_MD)
	root.add_child(body)

	# Left: session controls
	var left := UITheme.make_panel("panel", 16)
	left.name = "SessionPanel"
	left.custom_minimum_size = Vector2(430.0, 0.0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	left.add_child(vbox)

	var title := UITheme.make_section_title("Session Controls")
	vbox.add_child(title)

	var hint := UITheme.make_label(
		"1) Host creates a session.  2) Friends join by your LAN IP (port 7000).  3) Everyone locks in.  4) Host starts the mission.",
		UITheme.FONT_SMALL,
		UITheme.COLOR_MUTED,
		true
	)
	vbox.add_child(hint)

	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 10)
	vbox.add_child(fields)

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
	_name_edit.custom_minimum_size = Vector2(0.0, 34.0)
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
	_address.custom_minimum_size = Vector2(0.0, 34.0)
	addr_col.add_child(_address)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)

	_host_btn = UITheme.make_button("Host Session", "primary", Vector2(0.0, 40.0))
	_host_btn.name = "HostButton"
	_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_btn.pressed.connect(_on_host)
	buttons.add_child(_host_btn)

	_join_btn = UITheme.make_button("Join Session", "secondary", Vector2(0.0, 40.0))
	_join_btn.name = "JoinButton"
	_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_btn.pressed.connect(_on_join)
	buttons.add_child(_join_btn)

	var buttons2 := HBoxContainer.new()
	buttons2.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons2)

	_lock_btn = UITheme.make_button("Lock In", "secondary", Vector2(0.0, 40.0))
	_lock_btn.name = "LockButton"
	_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_btn.pressed.connect(_on_toggle_lock)
	buttons2.add_child(_lock_btn)

	_start_btn = UITheme.make_button("Start Mission (Host)", "primary", Vector2(0.0, 40.0))
	_start_btn.name = "StartButton"
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.pressed.connect(_on_start)
	buttons2.add_child(_start_btn)

	var divider := UITheme.make_divider()
	vbox.add_child(divider)

	_contract_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_MUTED, true)
	_contract_label.name = "ContractLabel"
	vbox.add_child(_contract_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 8)
	vbox.add_child(footer_row)

	_disconnect_btn = UITheme.make_button("Disconnect", "danger", Vector2(0.0, 38.0))
	_disconnect_btn.name = "DisconnectButton"
	_disconnect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_disconnect_btn.pressed.connect(func() -> void:
		SessionNet.disconnect_session()
		_status.text = "Disconnected."
		_status.add_theme_color_override("font_color", UITheme.COLOR_TEXT)
		_refresh()
	)
	footer_row.add_child(_disconnect_btn)

	var back_btn := UITheme.make_button("Back to Hub", "ghost", Vector2(0.0, 38.0))
	back_btn.name = "BackToHubFooterButton"
	back_btn.pressed.connect(func() -> void:
		SessionNet.disconnect_session()
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
	)
	footer_row.add_child(back_btn)

	# Right: squad/session readout + active mercenary preview
	var right := VBoxContainer.new()
	right.name = "LobbyRight"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", UITheme.SPACE_SM)
	body.add_child(right)

	var session_panel := UITheme.make_panel("panel", 14)
	session_panel.name = "SessionReadoutPanel"
	session_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(session_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	session_panel.add_child(rv)
	var readout_title := UITheme.make_section_title("Session Readout")
	rv.add_child(readout_title)
	_players = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_players.name = "PlayersLabel"
	rv.add_child(_players)

	var merc_panel := UITheme.make_panel("hero", 12)
	merc_panel.name = "ActiveMercPanel"
	merc_panel.custom_minimum_size = Vector2(0.0, 168.0)
	right.add_child(merc_panel)

	var merc_row := HBoxContainer.new()
	merc_row.add_theme_constant_override("separation", 12)
	merc_panel.add_child(merc_row)

	_merc_preview = MercenaryModelPreview.new()
	_merc_preview.name = "LobbyMercPreview"
	_merc_preview.compact = true
	_merc_preview.custom_minimum_size = Vector2(124.0, 144.0)
	merc_row.add_child(_merc_preview)

	var merc_info := VBoxContainer.new()
	merc_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	merc_info.add_theme_constant_override("separation", 4)
	merc_info.alignment = BoxContainer.ALIGNMENT_CENTER
	merc_row.add_child(merc_info)
	var merc_title := UITheme.make_label("ACTIVE MERCENARY", UITheme.FONT_MICRO, UITheme.COLOR_GOLD, false)
	merc_info.add_child(merc_title)
	_merc_summary_label = UITheme.make_label("", UITheme.FONT_SMALL, UITheme.COLOR_TEXT, true)
	_merc_summary_label.name = "ActiveMercSummary"
	merc_info.add_child(_merc_summary_label)


func _refresh_active_merc_card() -> void:
	var merc := GameState.get_active_merc()
	if merc == null:
		_merc_preview.visible = false
		_merc_preview.set_merc(null)
		_merc_summary_label.text = "No mercenary recruited yet.\nReturn to Hub to recruit before deploying as a squad."
		return
	_merc_preview.visible = true
	_merc_preview.set_merc(merc)
	var content := ContentService.new()
	var weapon := content.get_weapon_for_class(merc.class_type)
	_merc_summary_label.text = "%s\n%s  |  Lv %d  |  %s\nWeapon: %s" % [
		merc.display_name(),
		IdentityRules.role_title(merc.class_type),
		merc.level,
		merc.rarity.capitalize(),
		str(weapon.get("name", "Class weapon")),
	]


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
	if mp == null or mp.multiplayer_peer == null:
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
	_status.add_theme_color_override("font_color", UITheme.COLOR_DANGER)
	_status.text = "Error: %s" % message


func _on_mission_started(_start_contract_id: String) -> void:
	# SessionNet already applied contract metadata to GameState.active_contract.
	var contract: ContractData = GameState.active_contract
	if contract == null:
		contract = ContractData.new(_start_contract_id, "wwii", false, 1.0)
	GameState.start_mission(contract)
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")


func _refresh() -> void:
	var mp := _multiplayer_api()
	var connected := mp != null and mp.multiplayer_peer != null
	var my_id := mp.get_unique_id() if mp != null else 1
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
