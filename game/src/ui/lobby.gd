extends Control

## Simple ENet lobby screen (host/join/lock-in/start).

var _status: Label
var _players: Label
var _address: LineEdit
var _name_edit: LineEdit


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
	hint.text = "Host on one PC, then others join by IP. Same game version required. After everyone locks in, host starts mission."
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

	var host_btn := Button.new()
	host_btn.text = "Host Session"
	host_btn.pressed.connect(_on_host)
	buttons.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Join Session"
	join_btn.pressed.connect(_on_join)
	buttons.add_child(join_btn)

	var lock_btn := Button.new()
	lock_btn.text = "Toggle Lock-In"
	lock_btn.pressed.connect(_on_toggle_lock)
	buttons.add_child(lock_btn)

	var start_btn := Button.new()
	start_btn.text = "Start Mission (Host)"
	start_btn.pressed.connect(_on_start)
	buttons.add_child(start_btn)

	var buttons2 := HBoxContainer.new()
	buttons2.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons2)

	var disconnect_btn := Button.new()
	disconnect_btn.text = "Disconnect"
	disconnect_btn.pressed.connect(func(): SessionNet.disconnect_session(); _refresh())
	buttons2.add_child(disconnect_btn)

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


func _on_host() -> void:
	var ok := SessionNet.host_session(_name_edit.text.strip_edges())
	_status.text = "Hosting..." if ok else _status.text
	_refresh()


func _on_join() -> void:
	var ok := SessionNet.join_session(_address.text.strip_edges(), _name_edit.text.strip_edges())
	_status.text = "Joining..." if ok else _status.text
	_refresh()


func _on_toggle_lock() -> void:
	var my_peer := multiplayer.get_unique_id()
	var locked := false
	if SessionNet.players.has(my_peer):
		locked = not bool(SessionNet.players[my_peer].get("locked", false))
	SessionNet.set_locked(locked)
	_refresh()


func _on_start() -> void:
	var contract_id := "contract_0"
	if GameState.active_contract != null and str(GameState.active_contract.id) != "":
		contract_id = str(GameState.active_contract.id)
	else:
		var contracts := GameState.new_contracts()
		if not contracts.is_empty():
			contract_id = str(contracts[0].id)
	SessionNet.request_start_mission(contract_id)


func _on_error(message: String) -> void:
	_status.text = "Error: %s" % message


func _on_mission_started(_start_contract_id: String) -> void:
	# SessionNet already applied contract metadata to GameState.active_contract.
	var contract: ContractData = GameState.active_contract
	if contract == null:
		contract = ContractData.new(_start_contract_id, "wwii", false, 1.0)
	GameState.start_mission(contract)
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")


func _refresh() -> void:
	var lines: Array[String] = []
	lines.append("Version: %s (all players must match)" % str(SessionNet.GAME_VERSION))
	lines.append("Connected: %s" % str(multiplayer.multiplayer_peer != null))
	lines.append("Host: %s" % str(SessionNet.is_host))
	lines.append("Mission active: %s" % str(SessionNet.mission_active))
	var all_locked := not SessionNet.players.is_empty()
	for p in SessionNet.get_player_list():
		if not bool(p.get("locked", false)):
			all_locked = false
			break
	lines.append("All locked: %s" % str(all_locked))
	var selected_id := SessionNet.contract_id
	if selected_id == "" and GameState.active_contract != null:
		selected_id = str(GameState.active_contract.id)
	lines.append("Contract: %s" % selected_id)
	if GameState.active_contract != null:
		lines.append("Selected: %s (%s, hard=%s)" % [GameState.active_contract.id, GameState.active_contract.era, str(GameState.active_contract.is_hard)])
	_status.text = "\n".join(lines)

	var p_lines: Array[String] = ["Players:"]
	for p in SessionNet.get_player_list():
		p_lines.append("- %s (%s) locked=%s" % [str(p.get("name", "")), str(p.get("id", "")), str(p.get("locked", false))])
	_players.text = "\n".join(p_lines)
