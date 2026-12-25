extends "res://tests/framework/test_case.gd"

## SessionNet basic state tests (no real peer connections).

const SessionNetScript = preload("res://game/src/net/session_net.gd")

var _net = null


func before_each() -> void:
	_net = SessionNetScript.new()


func after_each() -> void:
	if _net != null:
		_net.reset()
		_net.free()
		_net = null


func test_default_state_is_empty() -> void:
	assert_false(_net.is_host)
	assert_false(_net.mission_active)
	assert_eq(_net.get_player_list().size(), 0)
	assert_eq(_net.contract_id, "")


func test_request_start_mission_fails_when_not_host() -> void:
	_net.is_host = false
	var ok: bool = _net.request_start_mission("contract_1")
	assert_false(ok)
	assert_false(_net.mission_active)
