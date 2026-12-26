extends Control

## Simple ENet lobby screen (host/join/lock-in/start).

var _status: Label
var _players: Label
var _address: LineEdit
var _name_edit: LineEdit
var _host_btn: Button
var _join_btn: Button
var _lock_btn: Button
var _start_btn: Button
var _disconnect_btn: Button


func _ready() -> void:
	_build_ui()
	SessionNet.lobby_changed.connect(_refresh)
	SessionNet.session_error.connect(_on_error)
	SessionNet.mission_started.connect(_on_mission_started)
	_refresh()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.07, 1)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.12, 0.95)
	style.border_color = Color(0.45, 0.48, 0.36, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "MULTIPLAYER LOBBY (LAN)"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.91, 0.84, 0.58, 1))
	vbox.add_child(title)

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "1) Host creates a session. 2) Friends join by your LAN IP (port 7000). 3) Everyone locks in. 4) Host starts mission.\nAll players must use the same game version."
	hint.add_theme_color_override("font_color", Color(0.76, 0.78, 0.72, 1))
	vbox.add_child(hint)

	var name_label := Label.new()
	name_label.text = "Player name"
	vbox.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Player name"
	_name_edit.text = "Player"
	vbox.add_child(_name_edit)

	var addr_label := Label.new()
	addr_label.text = "Host IP address (join only)"
	vbox.add_child(addr_label)
	_address = LineEdit.new()
	_address.placeholder_text = "127.0.0.1"
	_address.text = "127.0.0.1"
	vbox.add_child(_address)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)

	_host_btn = Button.new()
	_host_btn.text = "Host Session"
	_host_btn.pressed.connect(_on_host)
	buttons.add_child(_host_btn)

	_join_btn = Button.new()
	_join_btn.text = "Join Session"
	_join_btn.pressed.connect(_on_join)
	buttons.add_child(_join_btn)

	_lock_btn = Button.new()
	_lock_btn.text = "Toggle Lock-In"
	_lock_btn.pressed.connect(_on_toggle_lock)
	buttons.add_child(_lock_btn)

	_start_btn = Button.new()
	_start_btn.text = "Start Mission (Host)"
	_start_btn.pressed.connect(_on_start)
	buttons.add_child(_start_btn)

	var buttons2 := HBoxContainer.new()
	buttons2.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons2)

	_disconnect_btn = Button.new()
	_disconnect_btn.text = "Disconnect"
	_disconnect_btn.pressed.connect(func(): SessionNet.disconnect_session(); _status.text = "Disconnected."; _status.add_theme_color_override("font_color", Color(0.85,0.86,0.82,1)); _refresh())
	buttons2.add_child(_disconnect_btn)

	var back_btn := Button.new()
	back_btn.text = "Back to Hub"
	back_btn.pressed.connect(func():
		SessionNet.disconnect_session()
		get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")
	)
	buttons2.add_child(back_btn)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	_players = Label.new()
	_players.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_players)


func _player_name() -> String:
	var n := _name_edit.text.strip_edges()
	return n if n != "" else "Player"


func _on_host() -> void:
	_status.add_theme_color_override("font_color", Color(0.85, 0.86, 0.82, 1))
	var ok := SessionNet.host_session(_player_name())
	_status.text = "Hosting on port 7000. Share your LAN IP with other players." if ok else _status.text
	_refresh()


func _on_join() -> void:
	_status.add_theme_color_override("font_color", Color(0.85, 0.86, 0.82, 1))
	var addr := _address.text.strip_edges()
	if addr == "":
		_status.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62, 1))
		_status.text = "Enter the host IP address first."
		return
	var ok := SessionNet.join_session(addr, _player_name())
	_status.text = "Joining %s:7000..." % addr if ok else _status.text
	_refresh()


func _on_toggle_lock() -> void:
	if multiplayer.multiplayer_peer == null:
		_status.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62, 1))
		_status.text = "Host or join a session first."
		return
	var my_peer := multiplayer.get_unique_id()
	var locked := false
	if SessionNet.players.has(my_peer):
		locked = not bool(SessionNet.players[my_peer].get("locked", false))
	SessionNet.set_locked(locked)
	_status.add_theme_color_override("font_color", Color(0.85, 0.86, 0.82, 1))
	_status.text = "You are %s." % ("LOCKED IN" if locked else "not locked in")
	_refresh()


func _on_start() -> void:
	if not SessionNet.is_host:
		_status.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62, 1))
		_status.text = "Only the host can start the mission."
		return
	var contract_id := "contract_0"
	if GameState.active_contract != null and str(GameState.active_contract.id) != "":
		contract_id = str(GameState.active_contract.id)
	else:
		var contracts := GameState.new_contracts()
		if not contracts.is_empty():
			contract_id = str(contracts[0].id)
	_status.add_theme_color_override("font_color", Color(0.85, 0.86, 0.82, 1))
	_status.text = "Requesting mission start..."
	SessionNet.request_start_mission(contract_id)


func _on_error(message: String) -> void:
	_status.add_theme_color_override("font_color", Color(1.0, 0.72, 0.62, 1))
	_status.text = "Error: %s" % message


func _on_mission_started(_start_contract_id: String) -> void:
	# SessionNet already applied contract metadata to GameState.active_contract.
	var contract: ContractData = GameState.active_contract
	if contract == null:
		contract = ContractData.new(_start_contract_id, "wwii", false, 1.0)
	GameState.start_mission(contract)
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")


func _refresh() -> void:
	var connected := multiplayer.multiplayer_peer != null
	var lines: Array[String] = []
	lines.append("Version: %s (all players must match)" % str(SessionNet.GAME_VERSION))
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
	# preserve explicit error/status messages when no new error
	var cur := _status.text
	var is_error := cur.begins_with("Error:") or cur.begins_with("Enter ") or cur.begins_with("Only the host")
	if not is_error:
		if not connected:
			_status.text = "Ready to host or join."
		elif SessionNet.is_host:
			_status.text = "Hosting on port 7000. Waiting for players..."
		else:
			_status.text = "Connected. Lock in when ready."
		_status.add_theme_color_override("font_color", Color(0.85, 0.86, 0.82, 1))
	# show info block in players label prefix
	var p_lines: Array[String] = []
	p_lines.append_array(lines)
	p_lines.append("")
	p_lines.append("Players:")
	if SessionNet.players.is_empty():
		p_lines.append("- (none)")
	else:
		for p in SessionNet.get_player_list():
			var who := str(p.get("name", "Player"))
			var is_me := int(p.get("id", -1)) == multiplayer.get_unique_id()
			if is_me:
				who += " (you)"
			p_lines.append("- %s  [%s]" % [who, ("LOCKED" if bool(p.get("locked", false)) else "not locked")])
	_players.text = "\n".join(p_lines)

	# button states
	if _host_btn != null:
		_host_btn.disabled = connected
	if _join_btn != null:
		_join_btn.disabled = connected
	if _disconnect_btn != null:
		_disconnect_btn.disabled = not connected
	if _lock_btn != null:
		_lock_btn.disabled = not connected
		var my_peer := multiplayer.get_unique_id()
		var my_locked := SessionNet.players.has(my_peer) and bool(SessionNet.players[my_peer].get("locked", false))
		_lock_btn.text = "Unlock" if my_locked else "Lock In"
	if _start_btn != null:
		_start_btn.disabled = (not connected) or (not SessionNet.is_host) or (not all_locked) or SessionNet.players.is_empty()
		if SessionNet.is_host and connected and not all_locked:
			_start_btn.text = "Start Mission (waiting for lock-in)"
		else:
			_start_btn.text = "Start Mission (Host)"
