extends "res://tests/framework/test_case.gd"

## SessionNet state, version handshake, and join-decision tests (no real peer connections).

const SessionNetScript = preload("res://game/src/net/session_net.gd")

var _net = null


func before_each() -> void:
	_net = SessionNetScript.new()


func after_each() -> void:
	if _net != null:
		_net.reset()
		_net.free()
		_net = null


func _add_player(peer_id: int, player_name: String = "Player") -> void:
	var entry: Dictionary = {
		"peer_id": peer_id,
		"id": "p_%d" % peer_id,
		"name": player_name,
		"locked": false,
		"connected": true,
	}
	_net.players[peer_id] = entry


func test_default_state_is_empty() -> void:
	assert_false(_net.is_host)
	assert_false(_net.mission_active)
	assert_eq(_net.get_player_list().size(), 0)
	assert_eq(_net.contract_id, "")
	assert_eq(_net.contract_data.size(), 0)


func test_request_start_mission_fails_when_not_host() -> void:
	_net.is_host = false
	var ok: bool = _net.request_start_mission("contract_1")
	assert_false(ok)
	assert_false(_net.mission_active)


func test_build_contract_data_defaults_when_no_active_contract() -> void:
	var data: Dictionary = _net._build_contract_data("contract_x")
	assert_eq(str(data.get("id", "")), "contract_x")
	assert_eq(str(data.get("era", "")), "ww1")
	assert_eq(str(data.get("player_side", "")), "british_commonwealth")
	assert_eq(str(data.get("mission_id", "")), "")
	assert_false(bool(data.get("is_hard", true)))
	assert_eq(int(data.get("base_fee", 0)), 120)
	assert_eq(int(data.get("optional_bonus", 0)), 30)
	assert_false(data.has("reward_multiplier"), "legacy hidden multiplier must not travel in LAN contract data")


func test_build_contract_data_uses_active_contract_when_ids_match() -> void:
	var prev = GameState.active_contract
	GameState.active_contract = ContractData.new("c_match", "ww1", true, "ww1_stand_to", "german_empire")
	var data: Dictionary = _net._build_contract_data("c_match")
	assert_eq(str(data.get("id", "")), "c_match")
	assert_eq(str(data.get("era", "")), "ww1")
	assert_true(bool(data.get("is_hard", false)))
	assert_eq(int(data.get("base_fee", 0)), 180)
	assert_eq(int(data.get("optional_bonus", 0)), 30)
	assert_false(data.has("reward_multiplier"))
	assert_eq(str(data.get("mission_id", "")), "ww1_stand_to")
	assert_eq(str(data.get("player_side", "")), "german_empire")
	GameState.active_contract = prev


func test_end_mission_clears_mission_state() -> void:
	_net.is_host = true
	_net.mission_active = true
	_net.contract_id = "contract_1"
	_net.contract_data = {"id": "contract_1"}
	_net.end_mission()
	assert_false(_net.mission_active)
	assert_eq(_net.contract_id, "")
	assert_eq(_net.contract_data.size(), 0)


func test_game_version_resolves_from_version_file_or_fallback() -> void:
	var expected := SessionNetScript.read_version_file(SessionNetScript.VERSION_FILE_PATH)
	if FileAccess.file_exists(SessionNetScript.VERSION_FILE_PATH):
		assert_true(not expected.is_empty())
		assert_ne(expected, SessionNetScript.FALLBACK_GAME_VERSION)
	else:
		assert_eq(expected, SessionNetScript.FALLBACK_GAME_VERSION)
	assert_eq(_net.get_game_version(), expected)

	var temp_path := "user://janus_session_version_test.txt"
	var temp_file := FileAccess.open(temp_path, FileAccess.WRITE)
	assert_is_not_null(temp_file)
	if temp_file != null:
		temp_file.store_string("  0.3.0-playtest.4 \r\n")
		temp_file.close()
	assert_eq(SessionNetScript.read_version_file(temp_path), "0.3.0-playtest.4")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))


func test_version_text_normalization_and_missing_file_fallback() -> void:
	assert_eq(SessionNetScript.normalize_version_text("  0.2.0-rc1 \r\nsecond line\n"), "0.2.0-rc1")
	assert_eq(SessionNetScript.normalize_version_text("\r\n \t\n"), SessionNetScript.FALLBACK_GAME_VERSION)
	assert_eq(SessionNetScript.normalize_version_text(""), SessionNetScript.FALLBACK_GAME_VERSION)
	assert_eq(SessionNetScript.read_version_file("res://MISSING_VERSION_FILE"), SessionNetScript.FALLBACK_GAME_VERSION)


func test_game_version_override_is_deterministic() -> void:
	_net.set_game_version_override("9.9.9-test")
	assert_eq(_net.get_game_version(), "9.9.9-test")
	_net.set_game_version_override("")
	assert_eq(_net.get_game_version(), SessionNetScript.read_version_file(SessionNetScript.VERSION_FILE_PATH))


func test_handshake_accepts_matching_protocol_and_version() -> void:
	var result := SessionNetScript.evaluate_handshake(
		SessionNetScript.PROTOCOL_VERSION,
		"0.1.0-playtest.9",
		SessionNetScript.PROTOCOL_VERSION,
		"0.1.0-playtest.9"
	)
	assert_true(bool(result.get("ok", false)))
	assert_eq(str(result.get("reason", "unexpected")), "")
	assert_eq(str(result.get("message", "unexpected")), "")


func test_handshake_rejects_protocol_mismatch() -> void:
	var result := SessionNetScript.evaluate_handshake(
		SessionNetScript.PROTOCOL_VERSION,
		"0.1.0-playtest.9",
		"999",
		"0.1.0-playtest.9"
	)
	assert_false(bool(result.get("ok", true)))
	assert_eq(str(result.get("reason", "")), SessionNetScript.REASON_PROTOCOL_MISMATCH)
	assert_true(str(result.get("message", "")).contains("protocol_mismatch"))


func test_handshake_rejects_version_mismatch_with_clear_message() -> void:
	var result := SessionNetScript.evaluate_handshake(
		SessionNetScript.PROTOCOL_VERSION,
		"0.1.0-playtest.9",
		SessionNetScript.PROTOCOL_VERSION,
		"0.1.0-playtest.8"
	)
	assert_false(bool(result.get("ok", true)))
	assert_eq(str(result.get("reason", "")), SessionNetScript.REASON_VERSION_MISMATCH)
	var message := str(result.get("message", ""))
	assert_true(message.contains("version_mismatch"))
	assert_true(message.contains("host=0.1.0-playtest.9"))
	assert_true(message.contains("you=0.1.0-playtest.8"))


func test_handshake_rejects_empty_client_version() -> void:
	var result := SessionNetScript.evaluate_handshake(
		SessionNetScript.PROTOCOL_VERSION,
		"0.1.0-playtest.9",
		SessionNetScript.PROTOCOL_VERSION,
		""
	)
	assert_false(bool(result.get("ok", true)))
	assert_eq(str(result.get("reason", "")), SessionNetScript.REASON_VERSION_MISMATCH)


func test_join_request_accepts_matching_version_before_mission_start() -> void:
	_net.is_host = true
	_net.set_game_version_override("0.2.0")
	_add_player(1, "Host")
	var decision: Dictionary = _net.evaluate_join_request(
		2,
		SessionNetScript.PROTOCOL_VERSION,
		"0.2.0"
	)
	assert_true(bool(decision.get("ok", false)))
	assert_eq(str(decision.get("reason", "unexpected")), "")
	assert_false(_net.players.has(2))


func test_join_request_rejects_version_mismatch_without_mutating_players() -> void:
	_net.is_host = true
	_net.set_game_version_override("0.2.0")
	_add_player(1, "Host")
	var decision: Dictionary = _net.evaluate_join_request(
		2,
		SessionNetScript.PROTOCOL_VERSION,
		"0.2.1"
	)
	assert_false(bool(decision.get("ok", true)))
	assert_eq(str(decision.get("reason", "")), SessionNetScript.REASON_VERSION_MISMATCH)
	assert_eq(_net.players.size(), 1)
	assert_false(_net.players.has(2))
	assert_true(_net.players.has(1))


func test_join_request_rejects_late_join_without_mutating_state() -> void:
	_net.is_host = true
	_net.mission_active = true
	_net.contract_id = "contract_2"
	_net.contract_data = {"id": "contract_2"}
	_add_player(1, "Host")
	var host_entry: Dictionary = _net.players[1].duplicate(true)
	var decision: Dictionary = _net.evaluate_join_request(
		2,
		SessionNetScript.PROTOCOL_VERSION,
		_net.get_game_version()
	)
	assert_false(bool(decision.get("ok", true)))
	assert_eq(str(decision.get("reason", "")), SessionNetScript.REASON_LATE_JOIN)
	assert_true(str(decision.get("message", "")).contains("late_join"))
	assert_eq(_net.players.size(), 1)
	assert_false(_net.players.has(2))
	assert_eq(int(_net.players[1].get("peer_id", 0)), int(host_entry.get("peer_id", -1)))
	assert_eq(str(_net.players[1].get("name", "")), "Host")
	assert_true(_net.mission_active)
	assert_eq(_net.contract_id, "contract_2")
	assert_eq(str(_net.contract_data.get("id", "")), "contract_2")


func test_join_request_allows_existing_player_during_mission() -> void:
	_net.is_host = true
	_net.mission_active = true
	_add_player(1, "Host")
	_add_player(2, "Client")
	var decision: Dictionary = _net.evaluate_join_request(
		2,
		SessionNetScript.PROTOCOL_VERSION,
		_net.get_game_version()
	)
	assert_true(bool(decision.get("ok", false)))
	assert_eq(_net.players.size(), 2)


func test_join_request_rejects_party_full_but_allows_existing_player() -> void:
	_net.is_host = true
	var max_players: int = SessionNetScript.MAX_CLIENTS + 1
	for peer_id in range(1, max_players + 1):
		_add_player(int(peer_id))
	var decision: Dictionary = _net.evaluate_join_request(
		max_players + 1,
		SessionNetScript.PROTOCOL_VERSION,
		_net.get_game_version()
	)
	assert_false(bool(decision.get("ok", true)))
	assert_eq(str(decision.get("reason", "")), SessionNetScript.REASON_PARTY_FULL)
	var existing: Dictionary = _net.evaluate_join_request(
		1,
		SessionNetScript.PROTOCOL_VERSION,
		_net.get_game_version()
	)
	assert_true(bool(existing.get("ok", false)))


func test_join_request_allows_join_after_mission_ended() -> void:
	_net.is_host = true
	_net.mission_active = true
	_net.contract_id = "contract_2"
	_add_player(1, "Host")
	_net.end_mission()
	assert_false(_net.mission_active)
	var decision: Dictionary = _net.evaluate_join_request(
		2,
		SessionNetScript.PROTOCOL_VERSION,
		_net.get_game_version()
	)
	assert_true(bool(decision.get("ok", false)))
