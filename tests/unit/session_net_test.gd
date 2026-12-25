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
	assert_eq(_net.contract_data.size(), 0)


func test_request_start_mission_fails_when_not_host() -> void:
	_net.is_host = false
	var ok: bool = _net.request_start_mission("contract_1")
	assert_false(ok)
	assert_false(_net.mission_active)

func test_build_contract_data_defaults_when_no_active_contract() -> void:
	var data: Dictionary = _net._build_contract_data("contract_x")
	assert_eq(str(data.get("id", "")), "contract_x")
	assert_eq(str(data.get("era", "")), "wwii")
	assert_false(bool(data.get("is_hard", true)))
	assert_eq(float(data.get("reward_multiplier", 0.0)), 1.0)

func test_build_contract_data_uses_active_contract_when_ids_match() -> void:
	var prev = GameState.active_contract
	GameState.active_contract = ContractData.new("c_match", "modern", true, 1.7)
	var data: Dictionary = _net._build_contract_data("c_match")
	assert_eq(str(data.get("id", "")), "c_match")
	assert_eq(str(data.get("era", "")), "modern")
	assert_true(bool(data.get("is_hard", false)))
	assert_eq(float(data.get("reward_multiplier", 0.0)), 1.7)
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
