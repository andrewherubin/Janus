extends Node

## Optional automated ENet smoke driver (headless/manual). Enabled only via cmdline:
##   --net-smoke=host --net-smoke-port=7010
##   --net-smoke=client --net-smoke-port=7010 --net-smoke-address=127.0.0.1

var _role := ""
var _port := 7010
var _address := "127.0.0.1"
var _started := false
var _done := false


func _ready() -> void:
	_parse_args()
	if _role == "":
		return
	print("NET_SMOKE role=%s port=%d" % [_role, _port])
	SessionNet.lobby_changed.connect(_on_lobby_changed)
	SessionNet.session_error.connect(_on_session_error)
	SessionNet.mission_started.connect(_on_mission_started)
	if _role == "host":
		_run_host()
	elif _role == "client":
		_run_client()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--net-smoke="):
			_role = arg.trim_prefix("--net-smoke=")
		elif arg.begins_with("--net-smoke-port="):
			_port = int(arg.trim_prefix("--net-smoke-port="))
		elif arg.begins_with("--net-smoke-address="):
			_address = arg.trim_prefix("--net-smoke-address=")
	# also allow plain cmdline args
	for arg in OS.get_cmdline_args():
		if arg.begins_with("--net-smoke="):
			_role = arg.trim_prefix("--net-smoke=")
		elif arg.begins_with("--net-smoke-port="):
			_port = int(arg.trim_prefix("--net-smoke-port="))
		elif arg.begins_with("--net-smoke-address="):
			_address = arg.trim_prefix("--net-smoke-address=")


func _run_host() -> void:
	await get_tree().process_frame
	var ok := SessionNet.host_session("SmokeHost", _port)
	print("NET_SMOKE host_session=%s" % str(ok))
	if not ok:
		_quit_fail("host_session_failed")


func _run_client() -> void:
	# give host time to listen
	await get_tree().create_timer(0.5).timeout
	var ok := SessionNet.join_session(_address, "SmokeClient", _port)
	print("NET_SMOKE join_session=%s" % str(ok))
	if not ok:
		_quit_fail("join_session_failed")


func _on_lobby_changed() -> void:
	if _done:
		return
	if _role == "client":
		# lock in once connected
		if multiplayer.multiplayer_peer != null and not SessionNet.players.is_empty():
			SessionNet.set_locked(true)
	elif _role == "host":
		# when client present and locked, start mission
		var players := SessionNet.get_player_list()
		if players.size() < 2:
			return
		var all_locked := true
		for p in players:
			if not bool(p.get("locked", false)):
				all_locked = false
		# host lock self
		SessionNet.set_locked(true)
		if all_locked and not _started:
			_started = true
			var cid := "contract_1"
			if GameState.active_contract != null and str(GameState.active_contract.id) != "":
				cid = str(GameState.active_contract.id)
			else:
				var contracts := GameState.new_contracts()
				if not contracts.is_empty():
					cid = str(contracts[0].id)
			print("NET_SMOKE starting mission cid=%s" % cid)
			SessionNet.request_start_mission(cid)


func _on_mission_started(contract_id: String) -> void:
	if _done:
		return
	print("NET_SMOKE mission_started=%s role=%s" % [contract_id, _role])
	# ensure game state is started for mission scene flow
	if GameState.active_contract == null:
		GameState.active_contract = ContractData.new(contract_id, "wwii", false, 1.0)
	if not GameState.mission_started:
		GameState.start_mission(GameState.active_contract)
	# success signal for automated harness
	_done = true
	print("NET_SMOKE PASS")
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0)


func _on_session_error(message: String) -> void:
	if _role == "" or _done:
		return
	print("NET_SMOKE ERROR %s" % message)
	_quit_fail("session_error")


func _quit_fail(reason: String) -> void:
	if _done:
		return
	_done = true
	print("NET_SMOKE FAIL reason=%s" % reason)
	await get_tree().process_frame
	get_tree().quit(1)
