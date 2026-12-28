extends Node

## Optional automated ENet smoke driver (headless/manual). Enabled only via cmdline:
##   --net-smoke=host --net-smoke-port=7010
##   --net-smoke=client --net-smoke-port=7010 --net-smoke-address=127.0.0.1
##   --net-smoke-mode=lobby|mission

var _role := ""
var _port := 7010
var _address := "127.0.0.1"
var _mode := "lobby" # lobby|mission
var _started := false
var _done := false
var _mission_scene_requested := false
var _mission_steps_done := false


func _ready() -> void:
	_parse_args()
	if _role == "":
		return
	print("NET_SMOKE role=%s port=%d mode=%s" % [_role, _port, _mode])
	SessionNet.lobby_changed.connect(_on_lobby_changed)
	SessionNet.session_error.connect(_on_session_error)
	SessionNet.mission_started.connect(_on_mission_started)
	if _role == "host":
		_run_host()
	elif _role == "client":
		_run_client()


func is_active() -> bool:
	return _role != ""


func role() -> String:
	return _role


func mode() -> String:
	return _mode


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		_parse_arg(arg)
	for arg in OS.get_cmdline_args():
		_parse_arg(arg)


func _parse_arg(arg: String) -> void:
	if arg.begins_with("--net-smoke="):
		_role = arg.trim_prefix("--net-smoke=")
	elif arg.begins_with("--net-smoke-port="):
		_port = int(arg.trim_prefix("--net-smoke-port="))
	elif arg.begins_with("--net-smoke-address="):
		_address = arg.trim_prefix("--net-smoke-address=")
	elif arg.begins_with("--net-smoke-mode="):
		_mode = arg.trim_prefix("--net-smoke-mode=")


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
			var my_peer := multiplayer.get_unique_id()
			var me: Dictionary = SessionNet.players.get(my_peer, {})
			if not bool(me.get("locked", false)):
				SessionNet.set_locked(true)
	elif _role == "host":
		# host lock self once
		var my_peer := multiplayer.get_unique_id()
		var me: Dictionary = SessionNet.players.get(my_peer, {})
		if not bool(me.get("locked", false)):
			SessionNet.set_locked(true)
			return
		# when client present and locked, start mission
		var players := SessionNet.get_player_list()
		if players.size() < 2:
			return
		var all_locked := true
		for p in players:
			if not bool(p.get("locked", false)):
				all_locked = false
		if all_locked and not _started:
			_started = true
			var cid := "contract_1"
			if GameState.active_contract != null and str(GameState.active_contract.id) != "":
				cid = str(GameState.active_contract.id)
			else:
				var contracts := GameState.new_contracts("ww1")
				if not contracts.is_empty():
					GameState.active_contract = contracts[0]
					cid = str(contracts[0].id)
			print("NET_SMOKE starting mission cid=%s" % cid)
			SessionNet.request_start_mission(cid)


func _on_mission_started(contract_id: String) -> void:
	if _done:
		return
	print("NET_SMOKE mission_started=%s role=%s mode=%s" % [contract_id, _role, _mode])
	# ensure game state is started for mission scene flow
	if GameState.active_contract == null:
		var mission_id := contract_id if contract_id.begins_with("ww1_") else "ww1_over_the_top"
		GameState.active_contract = ContractData.new(contract_id, "ww1", false, 1.0, mission_id, ContentService.DEFAULT_PLAYER_SIDE)
	if not GameState.mission_started:
		GameState.start_mission(GameState.active_contract)

	if _mode == "mission":
		_start_mission_scene_flow()
		return

	_done = true
	print("NET_SMOKE PASS")
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0)


func _start_mission_scene_flow() -> void:
	if _mission_scene_requested:
		return
	_mission_scene_requested = true
	await get_tree().process_frame
	if _done:
		return
	get_tree().change_scene_to_file("res://game/src/ui/mission.tscn")
	# poll from autoload (survives scene changes)
	_monitor_mission_flow()


func _monitor_mission_flow() -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while not _done and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.2).timeout
		if _done:
			return
		# If mission ended with result, success.
		if not GameState.mission_started and str(GameState.last_result) != "":
			print("NET_SMOKE mission_result=%s role=%s" % [str(GameState.last_result), _role])
			_done = true
			print("NET_SMOKE PASS")
			await get_tree().create_timer(0.2).timeout
			get_tree().quit(0)
			return

		# Host drives completion once mission scene is active.
		if _role == "host" and not _mission_steps_done:
			var mission := get_tree().current_scene
			print("NET_SMOKE host scene=%s" % (mission.name if mission != null else "null"))
			if mission != null and mission.has_method("_host_complete_objective"):
				_mission_steps_done = true
				print("NET_SMOKE driving mission")
				await _drive_host_mission(mission)

	if not _done:
		_quit_fail("mission_timeout")


func _drive_host_mission(mission: Node) -> void:
	# Stepwise completion with guards; no awaits inside mission node.
	if mission == null or not is_instance_valid(mission):
		return
	print("NET_SMOKE drive start objs=%d" % GameState.objectives.size())
	# complete objectives in order with per-kind gates satisfied
	for obj_index in range(GameState.objectives.size()):
		var obj: ObjectiveData = GameState.objectives[obj_index]
		if _done or not is_instance_valid(mission):
			return
		print("NET_SMOKE obj=%s kind=%s completed=%s" % [str(obj.id), str(obj.kind), str(obj.is_completed())])
		if obj.is_completed():
			continue
		var meta: Dictionary = mission.call("_mission_objective_meta", obj_index) if mission.has_method("_mission_objective_meta") else {}
		var kind := str(meta.get("kind", obj.kind))
		if kind == "eliminate" or kind == "capture" or kind == "secure" or kind == "clear":
			var indices: Array = []
			if kind == "eliminate":
				var enemies = mission.get("_enemies") if "_enemies" in mission else []
				if typeof(enemies) == TYPE_ARRAY:
					for raw_enemy in enemies:
						if typeof(raw_enemy) == TYPE_DICTIONARY:
							indices.append(int((raw_enemy as Dictionary).get("index", -1)))
			elif mission.has_method("_objective_enemy_indices_for"):
				for raw_idx in mission.call("_objective_enemy_indices_for", obj_index):
					indices.append(int(raw_idx))
			for raw_idx in indices:
				if not is_instance_valid(mission) or not GameState.mission_started:
					return
				var enemy: Dictionary = mission.call("_enemy_by_index", int(raw_idx))
				if not enemy.is_empty() and bool(enemy.get("alive", false)):
					mission.rpc("_apply_enemy_damage", int(raw_idx), 0, false, 999)
					mission._apply_enemy_damage(int(raw_idx), 0, false, 999)
			await get_tree().create_timer(0.2).timeout
		if kind == "defend" or kind == "hold":
			var duration := maxf(1.0, float(meta.get("duration_seconds", 8.0)))
			if "_defend_progress" in mission:
				var progress: Dictionary = mission.get("_defend_progress")
				progress[obj_index] = duration
		# complete objective
		if is_instance_valid(mission) and mission.has_method("_host_complete_objective"):
			mission._host_complete_objective(multiplayer.get_unique_id(), obj.id)
			await get_tree().create_timer(0.1).timeout
			print("NET_SMOKE after obj=%s completed=%s" % [str(obj.id), str(obj.is_completed())])
		await get_tree().create_timer(0.2).timeout

	if _done or not is_instance_valid(mission):
		return
	print("NET_SMOKE can_extract=%s" % str(GameState.can_extract()))
	if GameState.can_extract() and mission.has_method("_host_request_extract"):
		mission._host_request_extract(multiplayer.get_unique_id())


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
