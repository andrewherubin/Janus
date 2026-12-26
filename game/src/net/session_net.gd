extends Node

## Minimal real ENet lobby/session transport (host-authoritative).
## Gameplay-state replication is not implemented yet; this handles connect/lock-in/start flow.

signal lobby_changed()
signal session_error(message: String)
signal mission_started(contract_id: String)

const DEFAULT_PORT := 7000
const MAX_CLIENTS := 6
const PROTOCOL_VERSION := "2"
const GAME_VERSION := "0.1.0-playtest"

var peer: ENetMultiplayerPeer
var is_host := false
var host_id := 1
var local_player_id := ""
var players: Dictionary = {} # peer_id(int) -> {id,name,locked,connected}
var mission_active := false
var contract_id := ""
var contract_data: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_session(player_name: String = "Host", port: int = DEFAULT_PORT) -> bool:
	reset()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		session_error.emit("Failed to host on port %d (err %d)" % [port, err])
		peer = null
		return false
	multiplayer.multiplayer_peer = peer
	is_host = true
	host_id = multiplayer.get_unique_id()
	local_player_id = "p_%d" % host_id
	players[host_id] = {"peer_id": host_id, "id": local_player_id, "name": player_name, "locked": false, "connected": true}
	lobby_changed.emit()
	return true


func join_session(address: String, player_name: String = "Client", port: int = DEFAULT_PORT) -> bool:
	reset()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		session_error.emit("Failed to join %s:%d (err %d)" % [address, port, err])
		peer = null
		return false
	multiplayer.multiplayer_peer = peer
	is_host = false
	local_player_id = ""
	# name sent on connect
	set_meta("pending_name", player_name)
	return true


func disconnect_session() -> void:
	reset()
	lobby_changed.emit()


func reset() -> void:
	var mp := multiplayer
	if mp != null and mp.multiplayer_peer != null:
		mp.multiplayer_peer.close()
		mp.multiplayer_peer = null
	peer = null
	is_host = false
	host_id = 1
	local_player_id = ""
	players.clear()
	mission_active = false
	contract_id = ""
	contract_data = {}


func set_locked(locked: bool) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if is_host:
		_set_lock_for_peer(multiplayer.get_unique_id(), locked)
		_broadcast_lobby()
	else:
		_request_lock.rpc_id(1, locked)


func end_mission() -> void:
	var mp := multiplayer
	var has_peer := mp != null and mp.multiplayer_peer != null
	if has_peer and not is_host:
		return
	mission_active = false
	contract_id = ""
	contract_data = {}
	# Clear ready/lock state for replay.
	for key in players.keys():
		var p: Dictionary = players[key]
		p["locked"] = false
		players[key] = p
	if has_peer:
		_broadcast_lobby()


func request_start_mission(new_contract_id: String) -> bool:
	if not is_host:
		session_error.emit("Only host can start mission.")
		return false
	if mission_active:
		session_error.emit("Mission already active.")
		return false
	if players.is_empty():
		session_error.emit("No players connected.")
		return false
	for peer_id in players.keys():
		var p: Dictionary = players[peer_id]
		if not bool(p.get("locked", false)):
			session_error.emit("All players must lock in before start.")
			return false
	mission_active = true
	contract_id = new_contract_id
	contract_data = _build_contract_data(new_contract_id)
	_broadcast_lobby()
	_start_mission_rpc.rpc(contract_data)
	_apply_start_mission(contract_data)
	return true


func get_player_list() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for peer_id in players.keys():
		var p: Dictionary = players[peer_id]
		list.append(p.duplicate())
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("peer_id", 0)) < int(b.get("peer_id", 0)))
	return list


func _on_peer_connected(peer_id: int) -> void:
	if not is_host:
		return
	# Wait for client hello.


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host:
		# host-side bookkeeping only
		return
	if players.has(peer_id):
		players.erase(peer_id)
		if mission_active:
			# For this slice: keep session alive; gameplay replication not implemented.
			pass
		_broadcast_lobby()


func _on_connected_to_server() -> void:
	var name := str(get_meta("pending_name", "Client"))
	_hello.rpc_id(1, name, PROTOCOL_VERSION, GAME_VERSION)


func _on_connection_failed() -> void:
	session_error.emit("Connection failed.")
	reset()


func _on_server_disconnected() -> void:
	session_error.emit("Host disconnected. Session ended.")
	reset()
	lobby_changed.emit()


@rpc("any_peer", "reliable")
func _hello(player_name: String, protocol_version: String, game_version: String = "") -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if protocol_version != PROTOCOL_VERSION:
		session_error.emit("Protocol mismatch from peer %d" % sender)
		_reject_join.rpc_id(sender, "protocol_mismatch")
		peer.disconnect_peer(sender)
		return
	if game_version != "" and game_version != GAME_VERSION:
		session_error.emit("Version mismatch from peer %d (%s != %s)" % [sender, game_version, GAME_VERSION])
		_reject_join.rpc_id(sender, "version_mismatch (host=%s you=%s)" % [GAME_VERSION, game_version])
		peer.disconnect_peer(sender)
		return
	if players.size() >= (MAX_CLIENTS + 1):
		_reject_join.rpc_id(sender, "party_full")
		peer.disconnect_peer(sender)
		return
	players[sender] = {
		"peer_id": sender,
		"id": "p_%d" % sender,
		"name": player_name,
		"locked": bool(mission_active),
		"connected": true,
	}
	_broadcast_lobby()
	# Late join: send current mission state so client can enter mission and resync.
	if mission_active:
		_start_mission_rpc.rpc_id(sender, contract_data)


@rpc("authority", "reliable")
func _reject_join(reason: String) -> void:
	session_error.emit("Join rejected: %s" % reason)


@rpc("any_peer", "reliable")
func _request_lock(locked: bool) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_set_lock_for_peer(sender, locked)
	_broadcast_lobby()


@rpc("authority", "reliable")
func _apply_lobby_state(state: Dictionary) -> void:
	players.clear()
	var raw_players: Variant = state.get("players", [])
	if typeof(raw_players) == TYPE_ARRAY:
		for item in raw_players:
			if typeof(item) == TYPE_DICTIONARY:
				var p: Dictionary = item
				var pid := int(p.get("peer_id", 0))
				players[pid] = p
	mission_active = bool(state.get("mission_active", false))
	contract_id = str(state.get("contract_id", ""))
	var raw_contract: Variant = state.get("contract_data", {})
	contract_data = raw_contract if typeof(raw_contract) == TYPE_DICTIONARY else {}
	host_id = int(state.get("host_id", 1))
	local_player_id = "p_%d" % multiplayer.get_unique_id()
	lobby_changed.emit()


@rpc("authority", "reliable")
func _start_mission_rpc(new_contract_data: Dictionary) -> void:
	_apply_start_mission(new_contract_data)


func _build_contract_data(new_contract_id: String) -> Dictionary:
	# Prefer the actively selected contract so era/difficulty stay consistent across peers.
	if GameState != null and GameState.active_contract != null and str(GameState.active_contract.id) == new_contract_id:
		return {
			"id": str(GameState.active_contract.id),
			"era": str(GameState.active_contract.era),
			"is_hard": bool(GameState.active_contract.is_hard),
			"reward_multiplier": float(GameState.active_contract.reward_multiplier),
		}
	return {
		"id": new_contract_id,
		"era": "wwii",
		"is_hard": false,
		"reward_multiplier": 1.0,
	}


func _apply_start_mission(new_contract_data: Dictionary) -> void:
	contract_data = new_contract_data.duplicate()
	contract_id = str(contract_data.get("id", "contract_0"))
	mission_active = true
	# Ensure all peers start the same contract metadata.
	if GameState != null:
		var era := str(contract_data.get("era", "wwii"))
		var is_hard := bool(contract_data.get("is_hard", false))
		var reward := float(contract_data.get("reward_multiplier", 1.0))
		GameState.active_contract = ContractData.new(contract_id, era, is_hard, reward)
	mission_started.emit(contract_id)


func _set_lock_for_peer(peer_id: int, locked: bool) -> void:
	if not players.has(peer_id):
		return
	var p: Dictionary = players[peer_id]
	p["locked"] = locked
	players[peer_id] = p


func _broadcast_lobby() -> void:
	var state := {
		"host_id": host_id,
		"mission_active": mission_active,
		"contract_id": contract_id,
		"contract_data": contract_data,
		"players": get_player_list(),
	}
	_apply_lobby_state.rpc(state)
	_apply_lobby_state(state)
