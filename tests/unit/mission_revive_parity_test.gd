extends "res://tests/framework/test_case.gd"

## Runtime co-op revive parity tests: Support-only host-authoritative revive,
## canonical REVIVE_HEALTH_COST/heal cap, validation/negative cases and solo safety.

const MissionScript = preload("res://game/src/ui/mission.gd")


func _save_gamestate() -> Dictionary:
	return {
		"profile": GameState.profile.duplicate(true),
		"selected_merc_uuid": GameState.selected_merc_uuid,
		"active_contract": GameState.active_contract,
		"objectives": GameState.objectives,
		"mission_started": GameState.mission_started,
		"mission_hp": GameState.mission_hp,
		"mission_max_hp": GameState.mission_max_hp,
		"mission_dead": GameState.mission_dead,
	}


func _restore_gamestate(saved: Dictionary) -> void:
	GameState.profile = saved["profile"]
	GameState.call("_hydrate_from_profile")
	GameState.selected_merc_uuid = saved["selected_merc_uuid"]
	GameState.active_contract = saved["active_contract"]
	GameState.objectives = saved["objectives"]
	GameState.mission_started = saved["mission_started"]
	GameState.mission_hp = int(saved["mission_hp"])
	GameState.mission_max_hp = int(saved["mission_max_hp"])
	GameState.mission_dead = bool(saved["mission_dead"])


func _set_active_merc(role: String, health: int = 100, max_health: int = 100) -> MercenaryData:
	GameState.ensure_starter_roster()
	if GameState.roster_dicts().is_empty():
		GameState.new_profile(false)
	var roster_raw: Array = GameState.company()["roster"] as Array
	var person: Dictionary = roster_raw[0] as Dictionary
	var kit: Dictionary = person["kit"] as Dictionary
	kit["pattern_id"] = "medic" if role == "support" or role == "medic" else "line"
	kit["tier"] = "issue"
	kit["mods"] = []
	kit["wear"] = 0
	person["kit"] = kit
	person["traits"] = ["short_sighted", "green"]
	if role == "support" or role == "medic":
		person["traits"] = ["stretcher_bearer", "short_sighted"]
	person["wounded"] = false
	roster_raw[0] = person
	GameState.profile["company"]["roster"] = roster_raw
	GameState.call("_sync_roster_view")
	var merc := GameState.get_active_merc()
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.mission_hp = health
	GameState.mission_max_hp = max_health
	GameState.mission_dead = false
	return merc


func _add_peer(
	mission: Variant,
	peer_id: int,
	pos: Vector3,
	class_type: String = "support",
	max_hp: int = 100,
	hp: int = 100,
	state: String = "alive",
	bleed: float = 0.0
) -> Node3D:
	var node := Node3D.new()
	node.name = "TestPeer_%d" % peer_id
	node.position = pos
	mission.add_child(node)
	mission._players_by_peer[peer_id] = node
	mission._player_hp_by_peer[peer_id] = hp
	mission._player_state_by_peer[peer_id] = state
	mission._player_bleedout_by_peer[peer_id] = bleed
	var role_key := "medic" if class_type == "support" or class_type == "medic" else "line"
	if class_type.contains("stretcher_bearer"):
		role_key = class_type
	mission._player_class_by_peer[peer_id] = role_key
	mission._player_max_hp_by_peer[peer_id] = max_hp
	return node


func test_combat_rules_revive_helpers_match_canonical_cost_and_cap() -> void:
	assert_true(CombatRules.can_revive_key("medic"))
	assert_true(CombatRules.can_revive_key("support"))
	assert_true(CombatRules.can_revive_key("line+stretcher_bearer"))
	for role_key in ["line", "marksman", "heavy", ""]:
		assert_false(CombatRules.can_revive_key(role_key), "only aid capability may revive")
	var standard := CombatRules.revive_health_result(100, 10, 100)
	assert_eq(int(standard["reviver_health"]), 75, "reviver pays REVIVE_HEALTH_COST 25")
	assert_eq(int(standard["target_health"]), 60, "target receives REVIVE_MAX_HEAL 50")
	assert_eq(int(standard["heal"]), 50)
	var capped := CombatRules.revive_health_result(100, 0, 40)
	assert_eq(int(capped["reviver_health"]), 75)
	assert_eq(int(capped["target_health"]), 40, "heal cannot exceed target max health")
	assert_eq(int(capped["heal"]), 40)
	var boundary := CombatRules.revive_health_result(26, 0, 100)
	assert_eq(int(boundary["reviver_health"]), 1)
	assert_eq(int(boundary["target_health"]), 50)
	assert_true(CombatRules.is_downed_health(24, 100))
	assert_false(CombatRules.is_downed_health(25, 100))


func test_host_revive_accepts_support_applies_cost_and_heal_cap() -> void:
	var saved := _save_gamestate()
	_set_active_merc("vanguard")
	var mission: Variant = MissionScript.new()
	_add_peer(mission, 2, Vector3.ZERO, "support", 120, 100, "alive", 0.0)
	_add_peer(mission, 3, Vector3.ZERO, "vanguard", 100, 0, "downed", 17.5)
	_add_peer(mission, 4, Vector3(1.0, 0.0, 0.0), "vanguard", 40, 0, "downed", 9.0)

	assert_true(mission._host_revive_player(2, 3), "support revive of adjacent downed peer accepted")
	assert_eq(int(mission._player_hp_by_peer[2]), 75, "reviver pays canonical 25 health cost")
	assert_eq(str(mission._player_state_by_peer[2]), "alive")
	assert_eq(int(mission._player_hp_by_peer[3]), 50, "downed target is healed by canonical 50")
	assert_eq(str(mission._player_state_by_peer[3]), "alive")
	assert_in_delta(float(mission._player_bleedout_by_peer[3]), 0.0, 0.001)
	assert_false(mission._host_revive_player(2, 3), "repeat revive of same target rejected")
	assert_eq(int(mission._player_hp_by_peer[2]), 75, "rejected repeat does not charge reviver again")
	assert_eq(int(mission._player_hp_by_peer[3]), 50)

	assert_true(mission._host_revive_player(2, 4), "second revive accepted while support above cost")
	assert_eq(int(mission._player_hp_by_peer[2]), 50, "second revive charges another 25")
	assert_eq(int(mission._player_hp_by_peer[4]), 40, "heal is capped at target max health 40")
	assert_eq(str(mission._player_state_by_peer[4]), "alive")
	mission.free()
	_restore_gamestate(saved)


func test_host_register_peer_merc_validates_and_is_immutable() -> void:
	var saved := _save_gamestate()
	_set_active_merc("vanguard")
	var mission: Variant = MissionScript.new()
	var node := Node3D.new()
	mission.add_child(node)
	mission._players_by_peer[2] = node
	assert_true(mission._host_register_peer_merc(2, "medic", 120))
	assert_eq(str(mission._player_class_by_peer[2]), "medic")
	assert_eq(int(mission._player_max_hp_by_peer[2]), 120)
	assert_eq(int(mission._player_hp_by_peer[2]), 120, "registration initializes missing peer health")
	assert_eq(str(mission._player_state_by_peer[2]), "alive")
	assert_true(mission._host_register_peer_merc(2, "medic", 120), "identical resend is idempotent")
	assert_false(mission._host_register_peer_merc(2, "line", 120), "role key cannot change mid-mission")
	assert_false(mission._host_register_peer_merc(2, "medic", 100), "max health cannot change mid-mission")
	assert_false(mission._host_register_peer_merc(9, "medic", 100), "unknown peer rejected")
	assert_false(mission._host_register_peer_merc(2, "invalid_role", 100), "unknown role rejected")
	assert_false(mission._host_register_peer_merc(2, "medic", 0), "invalid max health rejected")
	assert_eq(str(mission._player_class_by_peer[2]), "medic", "rejected registration does not mutate role")
	mission.free()
	_restore_gamestate(saved)


func test_host_revive_rejects_non_support_and_unregistered_reviver() -> void:
	var saved := _save_gamestate()
	_set_active_merc("vanguard")
	var mission: Variant = MissionScript.new()
	_add_peer(mission, 2, Vector3.ZERO, "vanguard", 100, 100, "alive", 0.0)
	_add_peer(mission, 3, Vector3.ZERO, "vanguard", 100, 0, "downed", 12.0)

	var validation: Dictionary = mission._host_validate_revive_request(2, 3)
	assert_false(bool(validation.get("ok", true)))
	assert_eq(str(validation.get("error", "")), "not_revive_capable")
	assert_false(mission._host_revive_player(2, 3))
	assert_eq(int(mission._player_hp_by_peer[2]), 100, "rejected revive leaves reviver health unchanged")
	assert_eq(int(mission._player_hp_by_peer[3]), 0, "rejected revive leaves target downed")
	assert_eq(str(mission._player_state_by_peer[3]), "downed")

	mission._player_class_by_peer.erase(2)
	validation = mission._host_validate_revive_request(2, 3)
	assert_false(bool(validation.get("ok", true)))
	assert_eq(str(validation.get("error", "")), "not_revive_capable", "unregistered class fails closed")
	assert_false(mission._host_revive_player(2, 3))
	assert_eq(int(mission._player_hp_by_peer[3]), 0)
	mission.free()
	_restore_gamestate(saved)


func test_host_revive_rejects_invalid_states_weak_reviver_and_self_revive() -> void:
	var saved := _save_gamestate()
	_set_active_merc("vanguard")
	var mission: Variant = MissionScript.new()
	_add_peer(mission, 2, Vector3.ZERO, "support", 100, 100, "alive", 0.0)
	_add_peer(mission, 3, Vector3.ZERO, "vanguard", 100, 0, "downed", 12.0)

	assert_eq(str(mission._host_validate_revive_request(3, 3).get("error", "")), "self_revive")
	assert_eq(str(mission._host_validate_revive_request(0, 3).get("error", "")), "invalid_sender")
	assert_eq(str(mission._host_validate_revive_request(2, -1).get("error", "")), "invalid_target")
	assert_eq(str(mission._host_validate_revive_request(9, 3).get("error", "")), "unknown_reviver")
	assert_eq(str(mission._host_validate_revive_request(2, 99).get("error", "")), "unknown_target")

	mission._player_state_by_peer[2] = "dead"
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "reviver_not_alive")
	mission._player_state_by_peer[2] = "downed"
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "reviver_not_alive")
	mission._player_state_by_peer[2] = "alive"

	mission._player_state_by_peer[3] = "dead"
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "target_dead")
	mission._player_state_by_peer[3] = "alive"
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "target_not_downed")
	mission._player_state_by_peer[3] = "downed"
	mission._player_hp_by_peer[3] = 30
	assert_eq(
		str(mission._host_validate_revive_request(2, 3).get("error", "")),
		"target_not_downed",
		"target at/above canonical 25% downed threshold is rejected"
	)
	mission._player_hp_by_peer[3] = 0

	mission._player_hp_by_peer[2] = 25
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "reviver_too_weak")
	mission._player_hp_by_peer[2] = 10
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "reviver_too_weak")
	assert_false(mission._host_revive_player(2, 3))
	assert_eq(int(mission._player_hp_by_peer[3]), 0)

	mission._player_hp_by_peer[2] = 26
	assert_true(mission._host_revive_player(2, 3), "reviver just above cost can revive")
	assert_eq(int(mission._player_hp_by_peer[2]), 1)
	assert_eq(int(mission._player_hp_by_peer[3]), 50)
	mission.free()
	_restore_gamestate(saved)


func test_host_revive_rejects_out_of_range_and_freed_target() -> void:
	var saved := _save_gamestate()
	_set_active_merc("vanguard")
	var mission: Variant = MissionScript.new()
	_add_peer(mission, 2, Vector3.ZERO, "support", 100, 100, "alive", 0.0)
	var target := _add_peer(
		mission,
		3,
		Vector3(MissionScript.PLAYER_REVIVE_RANGE + 0.1, 0.0, 0.0),
		"vanguard",
		100,
		0,
		"downed",
		12.0
	)
	var validation: Dictionary = mission._host_validate_revive_request(2, 3)
	assert_false(bool(validation.get("ok", true)))
	assert_eq(str(validation.get("error", "")), "out_of_range")
	assert_false(mission._host_revive_player(2, 3))
	assert_eq(int(mission._player_hp_by_peer[2]), 100)
	assert_eq(str(mission._player_state_by_peer[3]), "downed")

	target.position = Vector3(MissionScript.PLAYER_REVIVE_RANGE - 0.1, 0.0, 0.0)
	assert_true(mission._host_revive_player(2, 3), "adjacent target within range accepted")
	assert_eq(int(mission._player_hp_by_peer[2]), 75)
	assert_eq(int(mission._player_hp_by_peer[3]), 50)

	mission.free()
	# Freed/invalid target node is rejected safely.
	var mission2: Variant = MissionScript.new()
	_add_peer(mission2, 2, Vector3.ZERO, "support", 100, 100, "alive", 0.0)
	var stale := _add_peer(mission2, 3, Vector3.ZERO, "vanguard", 100, 0, "downed", 12.0)
	stale.free()
	assert_eq(str(mission2._host_validate_revive_request(2, 3).get("error", "")), "unknown_target")
	assert_false(mission2._host_revive_player(2, 3))
	mission2._players_by_peer.erase(3)
	mission2.free()
	_restore_gamestate(saved)


func test_disconnected_peers_are_removed_from_revive_validation() -> void:
	var saved := _save_gamestate()
	_set_active_merc("vanguard")
	var mission: Variant = MissionScript.new()
	_add_peer(mission, 2, Vector3.ZERO, "support", 100, 100, "alive", 0.0)
	_add_peer(mission, 3, Vector3.ZERO, "vanguard", 100, 0, "downed", 12.0)
	mission._on_peer_disconnected(2)
	assert_false(mission._players_by_peer.has(2))
	assert_false(mission._player_hp_by_peer.has(2))
	assert_false(mission._player_state_by_peer.has(2))
	assert_false(mission._player_class_by_peer.has(2))
	assert_false(mission._player_max_hp_by_peer.has(2))
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "unknown_reviver")
	assert_false(mission._host_revive_player(2, 3))
	assert_eq(int(mission._player_hp_by_peer[3]), 0)
	assert_eq(str(mission._player_state_by_peer[3]), "downed")

	_add_peer(mission, 2, Vector3.ZERO, "support", 100, 100, "alive", 0.0)
	mission._on_peer_disconnected(3)
	assert_eq(str(mission._host_validate_revive_request(2, 3).get("error", "")), "unknown_target")
	assert_false(mission._host_revive_player(2, 3))
	assert_eq(int(mission._player_hp_by_peer[2]), 100, "disconnected target leaves reviver unchanged")
	mission.free()
	_restore_gamestate(saved)


func test_solo_flow_unchanged_and_local_prompt_requires_support() -> void:
	var saved := _save_gamestate()
	var support := _set_active_merc("medic", 100, 100)
	var mission: Variant = MissionScript.new()
	var local := CharacterBody3D.new()
	local.name = "LocalPlayer"
	mission.add_child(local)
	mission._player = local
	mission._players_by_peer[1] = local
	mission._player_hp_by_peer[1] = 100
	mission._player_state_by_peer[1] = "alive"
	mission._player_bleedout_by_peer[1] = 0.0
	_add_peer(mission, 2, Vector3.ZERO, "vanguard", 100, 0, "downed", 12.0)

	assert_eq(mission._near_downed_peer(), 2, "living support sees adjacent downed peer prompt")
	mission._request_revive(2)
	assert_eq(str(mission._player_state_by_peer[2]), "downed", "solo/offline does not revive peers")
	assert_eq(int(mission._player_hp_by_peer[2]), 0)
	assert_eq(GameState.mission_hp, 100, "solo local merc is untouched")

	_set_active_merc("line", 100, 100)
	assert_eq(mission._near_downed_peer(), -1, "non-support gets no revive prompt")

	_set_active_merc("medic", 26, 100)
	mission._player_hp_by_peer[1] = 26
	assert_eq(mission._near_downed_peer(), 2, "support just above cost can revive")
	mission._player_hp_by_peer[1] = 25
	assert_eq(mission._near_downed_peer(), -1, "support at/below cost gets no revive prompt")
	mission._player_hp_by_peer[1] = 100

	mission._player_state_by_peer[1] = "downed"
	assert_eq(mission._near_downed_peer(), -1, "downed player cannot revive")
	mission._player_state_by_peer[1] = "dead"
	assert_eq(mission._near_downed_peer(), -1, "dead player cannot revive")
	mission._player_state_by_peer[1] = "alive"

	(mission._players_by_peer[2] as Node3D).position = Vector3(10.0, 0.0, 0.0)
	assert_eq(mission._near_downed_peer(), -1, "out-of-range downed peer is not prompted")
	mission.free()
	_restore_gamestate(saved)
