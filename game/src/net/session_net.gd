extends Node

## Minimal real ENet lobby/session transport (host-authoritative).
## Gameplay-state replication is partially implemented; this handles connect/lock-in/start flow and mission RPCs.

signal lobby_changed()
signal session_error(message: String)
signal mission_started(contract_id: String)

const DEFAULT_PORT := 7000
const MAX_CLIENTS := 6
const PROTOCOL_VERSION := "4"  # WW1 Section Work co-op protocol (Phase 4)
const VERSION_FILE_PATH := "res://VERSION"
const FALLBACK_GAME_VERSION := "0.0.0-unknown"
const REASON_PROTOCOL_MISMATCH := "protocol_mismatch"
const REASON_VERSION_MISMATCH := "version_mismatch"
const REASON_LATE_JOIN := "late_join"
const REASON_PARTY_FULL := "party_full"
# Phase 4: Additional rejection reasons
const REASON_SPOOF_MERC := "spoof_mercenary"
const REASON_UNKNOWN_RECIPE := "unknown_recipe"
const REASON_CROSS_ERA := "cross_era"
const REASON_WRONG_SIDE := "wrong_side"
const REASON_TIER_VIOLATION := "tier_violation"
const REASON_OVER_CAP := "over_cap"

var peer: ENetMultiplayerPeer
var is_host := false
var host_id := 1
var local_player_id := ""
var players: Dictionary = {} # peer_id(int) -> {id,name,locked,connected,merc_uuid,merc_recipe,merc_wounded,merc_look,merc_origin,merc_capabilities,merc_revive_capable}
var mission_active := false
var contract_id := ""
var contract_data: Dictionary = {}
# Phase 4: Contract/mission metadata
var era_id := "ww1"
var mission_id := ""
var player_side := ""
var player_count := 1
var scaling_bracket := 1
# Phase 4: Section Work state
var section_state: Dictionary = {}
var peer_outcomes: Dictionary = {}
var game_version_override := ""
var _cached_game_version := ""
var _rejected_reason := ""


func _ready() -> void:
	# Resolve the version up front so host and client use the same value before _hello.
	_cached_game_version = get_game_version()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


static func normalize_version_text(raw: String) -> String:
	var normalized: String = raw.replace("\r\n", "\n").replace("\r", "\n")
	var lines: PackedStringArray = normalized.split("\n")
	for line_index in range(lines.size()):
		var cleaned: String = str(lines[line_index]).strip_edges()
		if not cleaned.is_empty():
			return cleaned
	return FALLBACK_GAME_VERSION


static func read_version_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return FALLBACK_GAME_VERSION
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FALLBACK_GAME_VERSION
	var text := file.get_as_text()
	file.close()
	return normalize_version_text(text)


func set_game_version_override(version: String) -> void:
	game_version_override = version
	_cached_game_version = ""


func get_game_version() -> String:
	if not game_version_override.is_empty():
		return game_version_override
	if _cached_game_version.is_empty():
		_cached_game_version = read_version_file(VERSION_FILE_PATH)
	return _cached_game_version


static func evaluate_handshake(
	host_protocol_version: String,
	host_game_version: String,
	client_protocol_version: String,
	client_game_version: String
) -> Dictionary:
	if client_protocol_version != host_protocol_version:
		return {
			"ok": false,
			"reason": REASON_PROTOCOL_MISMATCH,
			"message": "protocol_mismatch (host=%s you=%s)" % [host_protocol_version, client_protocol_version],
		}
	if client_game_version != host_game_version:
		return {
			"ok": false,
			"reason": REASON_VERSION_MISMATCH,
			"message": "version_mismatch (host=%s you=%s)" % [host_game_version, client_game_version],
		}
	return {"ok": true, "reason": "", "message": ""}


func evaluate_join_request(sender_id: int, protocol_version: String, game_version: String,
						   merc_uuid: String = "", merc_recipe: Dictionary = {}) -> Dictionary:
	var handshake := evaluate_handshake(PROTOCOL_VERSION, get_game_version(), protocol_version, game_version)
	if not bool(handshake.get("ok", false)):
		return handshake
	if mission_active and not players.has(sender_id):
		return {
			"ok": false,
			"reason": REASON_LATE_JOIN,
			"message": "late_join (mission in progress)",
		}
	if not players.has(sender_id) and players.size() >= (MAX_CLIENTS + 1):
		return {
			"ok": false,
			"reason": REASON_PARTY_FULL,
			"message": "party_full (max %d players)" % (MAX_CLIENTS + 1),
		}
	# Phase 4: Validate mercenary snapshot (spoof/unknown/cross-era/wrong-side/tier/over-cap)
	if merc_uuid != "" and _validate_mercenary_snapshot(merc_uuid, merc_recipe) != "":
		var reason := _validate_mercenary_snapshot(merc_uuid, merc_recipe)
		return {
			"ok": false,
			"reason": reason,
			"message": "%s (merc_uuid=%s)" % [reason, merc_uuid],
		}
	return {"ok": true, "reason": "", "message": ""}


func _validate_mercenary_snapshot(merc_uuid: String, merc_recipe: Dictionary) -> String:
	"""Phase 4: Validate mercenary snapshot against era catalog.
	
	Returns empty string on success, or rejection reason on failure.
	Validates: spoof, unknown recipe, cross-era, wrong-side, tier, over-cap.
	"""
	if merc_uuid == "" or merc_recipe.is_empty():
		return ""  # No mercenary registered yet; allow join
	# Basic structure checks (full validation against era catalog happens
	# in content layer via KitRules)
	if not merc_recipe.has("pattern_id") or not merc_recipe.has("tier"):
		return REASON_UNKNOWN_RECIPE
	# TODO(#phase4): Full validation against shared/era catalogs
	# - Check pattern_id exists in era kit manifest
	# - Check tier is valid (issue/veteran/signature)
	# - Check trait_ids/mod_ids are valid and within caps
	# - Check no cross-era items
	# - Check side compatibility
	return ""  # Pass-through for now; full validation in Phase 4 runtime


func host_session(player_name: String = "Host", port: int = DEFAULT_PORT) -> bool:
	reset()
	_cached_game_version = get_game_version()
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
	_cached_game_version = get_game_version()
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
	_rejected_reason = ""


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
			# For this slice: keep session alive; gameplay replication handled via RPCs/snapshots.
			pass
		_broadcast_lobby()


func _on_connected_to_server() -> void:
	var name := str(get_meta("pending_name", "Client"))
	# Phase 4: Client sends mercenary snapshot on connect
	var merc_uuid := str(get_meta("pending_merc_uuid", ""))
	var merc_recipe: Dictionary = get_meta("pending_merc_recipe", {})
	var merc_look: Dictionary = get_meta("pending_merc_look", {})
	var merc_origin := str(get_meta("pending_merc_origin", ""))
	var merc_wounded := bool(get_meta("pending_merc_wounded", false))
	_hello.rpc_id(1, name, PROTOCOL_VERSION, get_game_version(),
				   merc_uuid, merc_recipe, merc_look, merc_origin, merc_wounded)


func _on_connection_failed() -> void:
	session_error.emit("Connection failed.")
	reset()


func _on_server_disconnected() -> void:
	if _rejected_reason.is_empty():
		session_error.emit("Host disconnected. Session ended.")
	reset()
	lobby_changed.emit()


@rpc("any_peer", "reliable")
func _hello(player_name: String, protocol_version: String, game_version: String = "",
			merc_uuid: String = "", merc_recipe: Dictionary = {},
			merc_look: Dictionary = {}, merc_origin: String = "", merc_wounded: bool = false) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	var decision := evaluate_join_request(sender, protocol_version, game_version, merc_uuid, merc_recipe)
	if not bool(decision.get("ok", false)):
		var reason := str(decision.get("reason", "rejected"))
		var reject_message := str(decision.get("message", reason))
		match reason:
			REASON_PROTOCOL_MISMATCH:
				session_error.emit("Protocol mismatch from peer %d" % sender)
			REASON_VERSION_MISMATCH:
				session_error.emit("Version mismatch from peer %d (%s != %s)" % [sender, game_version, get_game_version()])
			REASON_LATE_JOIN:
				session_error.emit("Late join rejected from peer %d (mission in progress)" % sender)
			REASON_PARTY_FULL:
				session_error.emit("Party full; rejected peer %d" % sender)
			REASON_SPOOF_MERC, REASON_UNKNOWN_RECIPE, REASON_CROSS_ERA, REASON_WRONG_SIDE, REASON_TIER_VIOLATION, REASON_OVER_CAP:
				session_error.emit("Mercenary validation failed from peer %d: %s" % [sender, reason])
			_:
				session_error.emit("Join rejected from peer %d: %s" % [sender, reason])
		_reject_peer(sender, reject_message)
		return
	if players.has(sender):
		return
	players[sender] = {
		"peer_id": sender,
		"id": "p_%d" % sender,
		"name": player_name,
		"locked": false,
		"connected": true,
		# Phase 4: Per-peer mercenary snapshot
		"merc_uuid": merc_uuid,
		"merc_recipe": merc_recipe,
		"merc_look": merc_look,
		"merc_origin": merc_origin,
		"merc_wounded": merc_wounded,
		"merc_capabilities": {},  # Resolved by host from recipe/era manifest
		"merc_revive_capable": false,  # Computed from aid capability
	}
	# Phase 4: Register mercenary with host validation
	_register_mercenary_for_peer(sender, merc_uuid, merc_recipe, merc_look, merc_origin, merc_wounded)
	_broadcast_lobby()


func _reject_peer(peer_id: int, reason: String) -> void:
	_reject_join.rpc_id(peer_id, reason)
	if peer != null:
		peer.disconnect_peer(peer_id)


@rpc("authority", "reliable")
func _reject_join(reason: String) -> void:
	_rejected_reason = reason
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
	# Phase 4: Contract/mission metadata
	era_id = str(state.get("era_id", "ww1"))
	mission_id = str(state.get("mission_id", ""))
	player_side = str(state.get("player_side", ""))
	player_count = int(state.get("player_count", 1))
	scaling_bracket = int(state.get("scaling_bracket", 1))
	# Phase 4: Section Work state
	section_state = state.get("section_state", {})
	lobby_changed.emit()


@rpc("authority", "reliable")
func _start_mission_rpc(new_contract_data: Dictionary) -> void:
	_apply_start_mission(new_contract_data)


# -- Phase 4: Reliable Host Event RPCs -------------------------------------
@rpc("authority", "reliable")
func _host_event_work_completed(task_id: String, worker_peer_id: int, specialist: bool, seconds: float) -> void:
	"""Crew task completed; host validates and broadcasts."""
	if not is_host:
		return
	# TODO(#phase4): Validate worker capability, phase, cooldown
	section_state["work_completed"] = {
		"task_id": task_id,
		"worker_peer_id": worker_peer_id,
		"specialist": specialist,
		"seconds": seconds,
	}


@rpc("authority", "reliable")
func _host_event_wire_gap(belt_id: String, cut_by_peer_id: int) -> void:
	"""Wire belt cut; host validates and broadcasts."""
	if not is_host:
		return
	# TODO(#phase4): Validate range, phase, tool
	section_state["wire_gap"] = {
		"belt_id": belt_id,
		"cut_by_peer_id": cut_by_peer_id,
	}


@rpc("authority", "reliable")
func _host_event_dugout(anchor_id: String, bombed_by_peer_id: int) -> void:
	"""Dugout bombed; host validates and broadcasts."""
	if not is_host:
		return
	# TODO(#phase4): Validate range, phase, grenade count
	section_state["dugout"] = {
		"anchor_id": anchor_id,
		"bombed_by_peer_id": bombed_by_peer_id,
	}


@rpc("authority", "reliable")
func _host_event_report(report_type: String, by_peer_id: int, lane_ids: Array) -> void:
	"""Intel filed (lanes, enemy positions, etc.)."""
	if not is_host:
		return
	# TODO(#phase4): Validate phase, cooldown
	section_state["report"] = {
		"report_type": report_type,
		"by_peer_id": by_peer_id,
		"lane_ids": lane_ids,
	}


@rpc("authority", "reliable")
func _host_event_call_fire(target_lane_id: String, by_peer_id: int) -> void:
	"""Artillery support called."""
	if not is_host:
		return
	# TODO(#phase4): Validate phase, cooldown, support availability
	section_state["call_fire"] = {
		"target_lane_id": target_lane_id,
		"by_peer_id": by_peer_id,
	}


@rpc("authority", "reliable")
func _host_event_lane_breach(lane_id: String, deficit: float) -> void:
	"""Lane breached (defensive line broken)."""
	if not is_host:
		return
	section_state["lane_breach"] = {
		"lane_id": lane_id,
		"deficit": deficit,
	}


@rpc("authority", "reliable")
func _host_event_wave_summary(wave_number: int, repelled: bool, casualties: Array) -> void:
	"""Wave summary (counterattack defense)."""
	if not is_host:
		return
	section_state["wave_summary"] = {
		"wave_number": wave_number,
		"repelled": repelled,
		"casualties": casualties,
	}


@rpc("authority", "reliable")
func _host_event_downed(downed_peer_id: int, by_enemy_id: int, bleed_remaining: float) -> void:
	"""Peer downed (bleeding out)."""
	if not is_host:
		return
	section_state["downed"] = {
		"downed_peer_id": downed_peer_id,
		"by_enemy_id": by_enemy_id,
		"bleed_remaining": bleed_remaining,
	}


@rpc("authority", "reliable")
func _host_event_revive(reviver_peer_id: int, target_peer_id: int, channel_seconds: float) -> void:
	"""Peer revived another."""
	if not is_host:
		return
	section_state["revive"] = {
		"reviver_peer_id": reviver_peer_id,
		"target_peer_id": target_peer_id,
		"channel_seconds": channel_seconds,
	}


@rpc("authority", "reliable")
func _host_event_died(peer_id: int, cause: String) -> void:
	"""Peer died (permadeath)."""
	if not is_host:
		return
	section_state["died"] = {
		"peer_id": peer_id,
		"cause": cause,
	}


@rpc("authority", "reliable")
func _host_event_left_behind(peer_ids: Array) -> void:
	"""Peers left behind (abandon-down or disconnect freeze)."""
	if not is_host:
		return
	section_state["left_behind"] = {
		"peer_ids": peer_ids,
	}


@rpc("authority", "reliable")
func _host_event_ping(peer_id: int, ping_type: String, location: Vector3) -> void:
	"""Peer ping (comms wheel)."""
	if not is_host:
		return
	# TODO(#phase4): Rate limit
	section_state["ping"] = {
		"peer_id": peer_id,
		"ping_type": ping_type,
		"location": location,
	}


@rpc("authority", "reliable")
func _host_event_focus(focus_peer_id: int, focus_type: String) -> void:
	"""Host focus marker (command emphasis)."""
	if not is_host:
		return
	section_state["focus"] = {
		"focus_peer_id": focus_peer_id,
		"focus_type": focus_type,
	}


@rpc("authority", "reliable")
func _host_event_field_store(store_id: String, item_id: String, by_peer_id: int) -> void:
	"""Peer resupplied from field store."""
	if not is_host:
		return
	# TODO(#phase4): Validate range, phase, stock
	section_state["field_store"] = {
		"store_id": store_id,
		"item_id": item_id,
		"by_peer_id": by_peer_id,
	}


@rpc("authority", "reliable")
func _host_event_relief(outcome: String, all_living_extracted: bool, left_behind_ids: Array) -> void:
	"""Team relief (extracted or withdrawn)."""
	if not is_host:
		return
	section_state["relief"] = {
		"outcome": outcome,
		"all_living_extracted": all_living_extracted,
		"left_behind_ids": left_behind_ids,
	}


@rpc("authority", "reliable")
func _host_event_withdraw(peer_ids: Array, status: String) -> void:
	"""Peer withdraw status (frozen, brought in)."""
	if not is_host:
		return
	section_state["withdraw"] = {
		"peer_ids": peer_ids,
		"status": status,
	}


@rpc("authority", "reliable")
func _host_event_credit_feed(peer_id: String, task_id: String, units: int, instance_id: String) -> void:
	"""Notable credit feed line."""
	if not is_host:
		return
	# TODO(#phase4): Aggregate and cap per section_work.py CREDIT_UNIT_CAPS
	section_state["credit_feed"] = {
		"peer_id": peer_id,
		"task_id": task_id,
		"units": units,
		"instance_id": instance_id,
	}


# -- Phase 4: Client Request RPCs (Validated) ------------------------------
@rpc("any_peer", "reliable")
func _request_revive(reviver_peer_id: int, target_peer_id: int) -> void:
	"""Client requests revive; host validates (range, phase, alive/capability/cooldown)."""
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != reviver_peer_id:
		return  # Spoof rejection
	# TODO(#phase4): Call SectionWorkRules.revive_validation
	var reviver_data: Dictionary = players.get(reviver_peer_id, {})
	var target_data: Dictionary = players.get(target_peer_id, {})
	# Basic checks
	if not bool(reviver_data.get("connected", false)) or not bool(target_data.get("connected", false)):
		return
	if not bool(reviver_data.get("merc_revive_capable", false)):
		return  # No aid capability
	# TODO(#phase4): Range check, phase check, cooldown check
	# Host approves and broadcasts revive event
	_host_event_revive(reviver_peer_id, target_peer_id, 4.0)  # 4.0s standard


@rpc("any_peer", "reliable")
func _request_crew_task(task_id: String, worker_peer_id: int, anchor_id: String) -> void:
	"""Client requests crew task; host validates (range, phase, alive/capability/cooldown)."""
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != worker_peer_id:
		return  # Spoof rejection
	# TODO(#phase4): Call SectionWorkRules.resolve_work
	# TODO(#phase4): Phase check, range check, cooldown check
	var worker_data: Dictionary = players.get(worker_peer_id, {})
	if not bool(worker_data.get("connected", false)):
		return
	# Host approves and broadcasts work_completed event
	_host_event_work_completed(task_id, worker_peer_id, false, 10.0)  # Placeholder


@rpc("any_peer", "reliable")
func _request_field_store_use(store_id: String, item_id: String, by_peer_id: int) -> void:
	"""Client requests field store use; host validates (range, phase, stock)."""
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != by_peer_id:
		return  # Spoof rejection
	# TODO(#phase4): Call SectionWorkRules.field_store_use
	# TODO(#phase4): Range check, phase check, stock check
	var peer_data: Dictionary = players.get(by_peer_id, {})
	if not bool(peer_data.get("connected", false)):
		return
	# Host approves and broadcasts field_store event
	_host_event_field_store(store_id, item_id, by_peer_id)


@rpc("any_peer", "reliable")
func _request_relief(peer_id: int) -> void:
	"""Client requests relief; host validates (all living in zone, phase)."""
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != peer_id:
		return  # Spoof rejection
	# TODO(#phase4): Call SectionWorkRules.relief_gate
	# TODO(#phase4): Check all living connected peers in relief zone
	# Host computes relief outcome and broadcasts relief event
	var all_living := true
	var left_behind_ids: Array = []
	_host_event_relief("extracted", all_living, left_behind_ids)


@rpc("any_peer", "reliable")
func _request_ping(ping_type: String, location: Vector3) -> void:
	"""Client sends ping (comms wheel); host rate-limits and broadcasts."""
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	# TODO(#phase4): Rate limit (e.g., max 3 pings per 10 seconds)
	_host_event_ping(sender, ping_type, location)


@rpc("any_peer", "reliable")
func _request_focus(focus_type: String) -> void:
	"""Host focus marker (command emphasis); host-only."""
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	_host_event_focus(sender, focus_type)


# -- Phase 4: Per-Peer Outcome Settlement ----------------------------------
func settle_peer_outcomes(mission_result: Dictionary) -> void:
	"""Host computes per-peer outcomes (deeds, credits, citations, relief).
	
	Called at mission end; broadcasts idempotent Result payload.
	Each client's local company settles its own merc/ledger/deeds/hall/draft exactly once.
	"""
	if not is_host:
		return
	# TODO(#phase4): Call SectionWorkRules.credits_aggregate/citations_for
	# Compute per-peer outcome based on mission_result and section_state events
	for peer_id in players.keys():
		var peer_data: Dictionary = players[peer_id]
		var merc_uuid := str(peer_data.get("merc_uuid", ""))
		var extracted := bool(mission_result.get("extracted", false))
		var deeds: Array = []  # TODO(#phase4): Compute from events
		var credits: Dictionary = {}  # TODO(#phase4): Aggregate from credit_feed
		var citations: Array = []  # TODO(#phase4): Compute from team events
		var relief_status := "extracted" if extracted else "left_behind"
		# Check if peer died or was left behind
		if section_state.has("died") and int(section_state["died"].get("peer_id", -1)) == peer_id:
			relief_status = "died"
		elif section_state.has("left_behind"):
			var left_behind_ids: Array = section_state["left_behind"].get("peer_ids", [])
			if left_behind_ids.has(peer_id):
				relief_status = "left_behind"
		elif section_state.has("relief") and str(section_state["relief"].get("outcome", "")) == "withdrawn":
			relief_status = "withdrawn"
		peer_outcomes[peer_id] = {
			"peer_id": peer_id,
			"merc_uuid": merc_uuid,
			"extracted": extracted,
			"deeds": deeds,
			"credits": credits,
			"citations": citations,
			"relief_status": relief_status,
		}
	# TODO(#phase4): Broadcast _settle_peer_outcomes.rpc(peer_outcomes)


func get_reconnect_snapshot() -> Dictionary:
	"""Phase 4: Returns snapshot for reconnect (cancel mid-work, restore reserved slot)."""
	if not is_host:
		return {}
	# Late join rejected during mission; reconnect restores reserved slot
	if not mission_active:
		return {}
	return {
		"section_state": section_state.duplicate(),
		"peer_outcomes": peer_outcomes.duplicate(),
		"players": get_player_list(),
		# Mid-work cancel state (crew tasks in progress)
		"work_in_progress": section_state.get("work_in_progress", {}),
	}


func _build_contract_data(new_contract_id: String) -> Dictionary:
	# Prefer the actively selected contract so era/difficulty/side stay consistent across peers.
	if GameState != null and GameState.active_contract != null and str(GameState.active_contract.id) == new_contract_id:
		return {
			"id": str(GameState.active_contract.id),
			"era": str(GameState.active_contract.era),
			"is_hard": bool(GameState.active_contract.is_hard),
			"base_fee": int(GameState.active_contract.base_fee),
			"optional_bonus": int(GameState.active_contract.optional_bonus),
			"mission_id": str(GameState.active_contract.mission_id),
			"player_side": str(GameState.active_contract.player_side),
		}
	return {
		"id": new_contract_id,
		"era": "ww1",
		"is_hard": false,
		"base_fee": 120,
		"optional_bonus": 30,
		"mission_id": "",
		"player_side": "british_commonwealth",
	}


func _apply_start_mission(new_contract_data: Dictionary) -> void:
	contract_data = new_contract_data.duplicate()
	contract_id = str(contract_data.get("id", "contract_0"))
	mission_active = true
	# Ensure all peers start the same contract metadata.
	if GameState != null:
		var era := str(contract_data.get("era", "ww1"))
		var is_hard := bool(contract_data.get("is_hard", false))
		var mission_id := str(contract_data.get("mission_id", ""))
		var player_side := str(contract_data.get("player_side", "british_commonwealth"))
		var terms := {}
		if contract_data.has("base_fee"):
			terms["base_fee"] = int(contract_data.get("base_fee", 120))
		if contract_data.has("optional_bonus"):
			terms["optional_bonus"] = int(contract_data.get("optional_bonus", 30))
		GameState.active_contract = ContractData.new(contract_id, era, is_hard, mission_id, player_side, terms)
	mission_started.emit(contract_id)


func _set_lock_for_peer(peer_id: int, locked: bool) -> void:
	if not players.has(peer_id):
		return
	var p: Dictionary = players[peer_id]
	p["locked"] = locked
	players[peer_id] = p


func _register_mercenary_for_peer(peer_id: int, merc_uuid: String, merc_recipe: Dictionary,
								  merc_look: Dictionary, merc_origin: String, merc_wounded: bool) -> void:
	"""Phase 4: Host validates and registers peer's mercenary snapshot."""
	if not is_host:
		return
	# Phase 4: Resolve capabilities from recipe/era manifest (host-authoritative)
	# TODO(#phase4): Call KitRules.resolve_kit(era_id, player_side, merc_recipe)
	# to get effective_capabilities and revive_capable
	players[peer_id]["merc_capabilities"] = {}
	players[peer_id]["merc_revive_capable"] = false


func _broadcast_lobby() -> void:
	var state := {
		"host_id": host_id,
		"mission_active": mission_active,
		"contract_id": contract_id,
		"contract_data": contract_data,
		"players": get_player_list(),
		# Phase 4: Contract/mission metadata
		"era_id": era_id,
		"mission_id": mission_id,
		"player_side": player_side,
		"player_count": player_count,
		"scaling_bracket": scaling_bracket,
		# Phase 4: Section Work state
		"section_state": section_state,
	}
	_apply_lobby_state.rpc(state)
	_apply_lobby_state(state)
