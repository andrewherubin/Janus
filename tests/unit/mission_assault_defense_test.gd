extends "res://tests/framework/test_case.gd"

## Focused assault, optional stay-and-defend branch, host snapshot and
## leashed-local aggro tests for the reshaped mission structure.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const ContractDataScript = preload("res://game/src/rules/contract_data.gd")
const Rules = preload("res://game/src/rules/battlefield_rules.gd")

const SAVE_PATH := "user://test_assault_defense_save.json"
const JOURNAL_PATH := "user://test_assault_defense_journal.json"


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _cleanup_files() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", JOURNAL_PATH, JOURNAL_PATH + ".tmp"]:
		_remove_if_exists(path)


func _save_gamestate() -> Dictionary:
	return {
		"roster": GameState.roster,
		"objectives": GameState.objectives,
		"active_contract": GameState.active_contract,
		"selected_merc_uuid": GameState.selected_merc_uuid,
		"mission_started": GameState.mission_started,
		"last_result": GameState.last_result,
		"last_reward_summary": GameState.last_reward_summary,
		"mission_reward_claimed": GameState.mission_reward_claimed,
		"player_xp": GameState.player_xp,
		"player_level": GameState.player_level,
		"profile": GameState.profile,
		"save_service": GameState.save_service,
	}


func _restore_gamestate(saved: Dictionary) -> void:
	GameState.roster = saved["roster"]
	GameState.objectives = saved["objectives"]
	GameState.active_contract = saved["active_contract"]
	GameState.selected_merc_uuid = saved["selected_merc_uuid"]
	GameState.mission_started = saved["mission_started"]
	GameState.last_result = saved["last_result"]
	GameState.last_reward_summary = saved["last_reward_summary"]
	GameState.mission_reward_claimed = saved["mission_reward_claimed"]
	GameState.player_xp = saved["player_xp"]
	GameState.player_level = saved["player_level"]
	GameState.profile = saved["profile"]
	GameState.save_service = saved["save_service"]
	_cleanup_files()


func _setup_mission(mission_id: String = "wwii_patrol") -> Dictionary:
	_cleanup_files()
	var saved := _save_gamestate()
	GameState.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	var merc := MercenaryData.new("test_merc", "vanguard", "common", 1)
	merc.max_health = 100
	merc.health = 100
	merc.state = "active"
	var roster: Array[MercenaryData] = [merc]
	GameState.roster = roster
	GameState.selected_merc_uuid = merc.merc_uuid
	var content := ContentService.new()
	var mission_def := content.get_mission(mission_id)
	var contract := ContractDataScript.new(mission_id, "wwii", false, 1.0, mission_id)
	GameState.active_contract = contract
	var template: Array = mission_def.get("objective_template", [])
	var descriptions: Array = mission_def.get("objective_descriptions", [])
	var objectives: Array[ObjectiveData] = []
	for i in range(template.size()):
		var desc := str(descriptions[i]) if i < descriptions.size() else ""
		objectives.append(ObjectiveData.new("%s_obj_%d" % [mission_id, i + 1], str(template[i]), desc))
	GameState.objectives = objectives
	GameState.mission_started = true
	GameState.last_result = ""
	GameState.last_reward_summary = {}
	GameState.mission_reward_claimed = false
	GameState.player_xp = 0
	GameState.player_level = 1
	GameState.profile = {}
	var mission: Variant = MissionScript.new()
	mission._mission_def = mission_def
	mission._ensure_layout()
	mission._build_enemies()
	mission._build_hud()
	mission._build_battlefield()
	return {"mission": mission, "merc": merc, "saved": saved, "objective_ids": [objectives[0].id, objectives[1].id]}


func _teardown(pair: Dictionary) -> void:
	var mission: Variant = pair.get("mission", null)
	if mission != null:
		mission.free()
	_restore_gamestate(pair.get("saved", {}))


func _kill_enemy(mission: Variant, index: int) -> void:
	mission._apply_enemy_damage_with_zone(index, 0, false, 999, "torso")


func _kill_garrison(mission: Variant) -> void:
	for raw_index in mission._garrison_enemy_indices.duplicate():
		var enemy: Dictionary = mission._enemy_by_index(int(raw_index))
		if not enemy.is_empty() and bool(enemy.get("alive", false)):
			_kill_enemy(mission, int(raw_index))


func _hold_capture(mission: Variant, seconds: float = 4.0) -> void:
	mission._near_objective_index = 0
	mission._near_extraction = false
	mission._near_assault = true
	Input.action_press("interact")
	var elapsed := 0.0
	while elapsed < seconds:
		mission._update_objective_interaction(0.5)
		elapsed += 0.5
	Input.action_release("interact")
	mission._objective_progress = 0.0
	mission._objective_progress_index = -1


func _capture_position(mission: Variant) -> void:
	_kill_garrison(mission)
	assert_eq(mission._assault_garrison_alive(), 0)
	_hold_capture(mission)
	assert_true(GameState.objectives[0].is_completed(), "seizing the cleared assault position should complete the capture objective")


func _clear_defense_wave(mission: Variant) -> void:
	for raw_index in mission._defense_wave_enemies.duplicate():
		var enemy: Dictionary = mission._enemy_by_index(int(raw_index))
		if not enemy.is_empty():
			enemy["alive"] = false
			enemy["health"] = 0


func test_all_missions_have_sector_local_assault_garrison_and_defense_data() -> void:
	var content := ContentService.new()
	var assault_positions: Dictionary = {}
	for mission_id in ["wwii_patrol", "wwii_strongpoint", "wwii_supply_raid", "wwii_woodland_ambush"]:
		var pair := _setup_mission(mission_id)
		var mission: Variant = pair["mission"]
		var layout: Dictionary = mission._ensure_layout()
		assert_true(bool(layout.get("assault_enabled", false)), "%s should be a focused assault mission" % mission_id)
		assert_eq(str(GameState.objectives[0].kind), "capture")
		assert_eq(str(GameState.objectives[1].kind), "extract")
		assert_eq(GameState.objectives.size(), 2, "assault mission should use seize -> extract objectives, not map-wide eliminate")
		var garrison_positions: Array = layout.get("garrison_positions", [])
		assert_greater_equal(garrison_positions.size(), 12, "%s should be defended by a sizable local garrison" % mission_id)
		assert_eq(mission._enemies.size(), garrison_positions.size())
		assert_eq(mission._garrison_enemy_indices.size(), garrison_positions.size())
		assert_eq(mission._defense_phase, "locked")
		assert_eq(mission._defense_waves, [4, 5, 6], "two-three escalating counterattack waves expected")
		assert_in_delta(mission._defense_bonus_percent, 0.25, 0.0001)
		var assault_pos: Vector3 = layout.get("assault_position", Vector3.ZERO)
		var assault_key := "%.1f|%.1f" % [assault_pos.x, assault_pos.z]
		assert_false(assault_positions.has(assault_key), "each mission assault should be sectioned to its own sector location")
		assault_positions[assault_key] = true
		var wave_spawns: Array = layout.get("defense_wave_spawns", [])
		assert_greater_equal(wave_spawns.size(), 7, "defense counterattacks need local approach lanes")
		for raw_enemy in mission._enemies:
			var enemy: Dictionary = raw_enemy
			assert_eq(str(enemy.get("role", "")), "garrison")
			assert_true(bool(enemy.get("alive", false)))
			var home: Vector3 = enemy.get("home", Vector3.ZERO)
			var leash_center: Vector3 = enemy.get("leash_center", Vector3.ZERO)
			assert_less_equal(Vector2(leash_center.x - assault_pos.x, leash_center.z - assault_pos.z).length(), 0.1)
			assert_less_equal(Vector2(home.x - assault_pos.x, home.z - assault_pos.z).length(), 60.0, "garrison should be local to the captured position")
			assert_less_equal(float(enemy.get("leash_radius", 0.0)), 70.0)
		assert_false(bool(mission._defense_initialized and mission._earned_defense_bonus() > 0.0))
		_teardown(pair)


func test_capture_gate_blocks_until_local_garrison_cleared_then_immediate_extract_grants_base_reward() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	var merc: MercenaryData = pair["merc"]
	var garrison: Array = mission._garrison_enemy_indices.duplicate()
	assert_greater_equal(garrison.size(), 12)
	for i in range(garrison.size() - 1):
		_kill_enemy(mission, int(garrison[i]))
	assert_eq(mission._assault_garrison_alive(), 1)
	mission._near_objective_index = 0
	mission._near_extraction = false
	mission._near_assault = true
	Input.action_press("interact")
	for i in range(8):
		mission._update_objective_interaction(0.5)
	Input.action_release("interact")
	assert_false(GameState.objectives[0].is_completed(), "capture must stay blocked while a local defender remains")
	assert_less(float(mission._objective_progress), 0.01)
	assert_true(mission._hud_prompt.text.contains("Clear the position garrison first (1 left)"), "prompt should explain the local garrison gate")
	# Ambient/distant battle actors stay outside _enemies and cannot block the local objective.
	assert_eq(mission._assault_garrison_alive(), 1)
	assert_true(not GameState.objectives[0].is_completed())
	_kill_enemy(mission, int(garrison[garrison.size() - 1]))
	assert_eq(mission._assault_garrison_alive(), 0)
	assert_false(mission._defense_bonus_earned)
	_hold_capture(mission)
	assert_true(GameState.objectives[0].is_completed(), "capture/seizure is the primary trigger once the garrison is cleared")
	assert_eq(mission._defense_phase, "available")
	assert_eq(mission._defense_wave_enemies.size(), 0, "capturing must not force the optional counterattack")
	assert_eq(mission._enemies.size(), garrison.size(), "no extra wave enemies should spawn on the immediate-extract branch")
	assert_in_delta(mission._earned_defense_bonus(), 0.0, 0.0001)
	assert_true(GameState.complete_objective(str(GameState.objectives[1].id)))
	assert_true(GameState.can_extract())
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	assert_eq(merc.xp, 120, "immediate extraction pays base mission XP only")
	assert_eq(GameState.player_xp, 60)
	var summary: Dictionary = GameState.last_reward_summary
	assert_in_delta(float(summary.get("bonus_xp_percent", 0.0)), 0.0, 0.0001)
	assert_false(bool(summary.get("defense_bonus_applied", true)))
	_teardown(pair)


func test_defense_cannot_start_before_seizure() -> void:
	var pair := _setup_mission("wwii_supply_raid")
	var mission: Variant = pair["mission"]
	assert_eq(mission._defense_phase, "locked")
	var enemy_count_before: int = mission._enemies.size()
	assert_false(mission._begin_defense(), "defense must require a seized position")
	assert_false(mission._host_start_defense(1), "host-side defense start must validate capture state")
	mission._request_start_defense()
	assert_eq(mission._defense_phase, "locked")
	assert_eq(mission._enemies.size(), enemy_count_before)
	assert_eq(mission._defense_wave_enemies.size(), 0)
	_teardown(pair)


func test_accept_defense_waves_escalate_repel_and_apply_bonus_once() -> void:
	var pair := _setup_mission("wwii_strongpoint")
	var mission: Variant = pair["mission"]
	var merc: MercenaryData = pair["merc"]
	_capture_position(mission)
	assert_eq(mission._defense_phase, "available")
	var base_enemy_count: int = mission._enemies.size()
	assert_true(mission._begin_defense(), "host/solo should accept defense from the available state")
	assert_eq(mission._defense_phase, "active")
	assert_eq(mission._defense_wave_index, 0)
	assert_eq(mission._defense_wave_enemies.size(), 4)
	assert_eq(mission._enemies.size(), base_enemy_count + 4)
	var expected_waves := [4, 5, 6]
	for wave_idx in range(expected_waves.size()):
		assert_eq(mission._defense_wave_index, wave_idx)
		assert_eq(mission._defense_wave_enemies.size(), int(expected_waves[wave_idx]), "wave sizes should escalate")
		for raw_index in mission._defense_wave_enemies:
			var wave_enemy: Dictionary = mission._enemy_by_index(int(raw_index))
			assert_false(wave_enemy.is_empty())
			assert_eq(str(wave_enemy.get("role", "")), "counterattack")
			assert_true(bool(wave_enemy.get("alive", false)))
			var assault_pos: Vector3 = mission._assault_position_flat()
			var leash_center: Vector3 = wave_enemy.get("leash_center", Vector3.ZERO)
			assert_less_equal(Vector2(leash_center.x - assault_pos.x, leash_center.z - assault_pos.z).length(), 0.1, "counterattackers should target the captured position")
			var wave_home: Vector3 = wave_enemy.get("home", Vector3.ZERO)
			assert_greater(Vector2(wave_home.x - assault_pos.x, wave_home.z - assault_pos.z).length(), 25.0, "counterattack waves should spawn at local approach lanes outside the capture radius")
		_clear_defense_wave(mission)
		mission._update_defense(0.1)
		if wave_idx + 1 < expected_waves.size():
			assert_eq(mission._defense_phase, "active")
			assert_greater(mission._defense_wave_delay, 0.0)
			for i in range(4):
				mission._update_defense(1.5)
			assert_eq(mission._defense_wave_index, wave_idx + 1)
		else:
			assert_eq(mission._defense_phase, "repelled")
	assert_true(mission._defense_completed)
	assert_true(mission._defense_bonus_earned)
	assert_in_delta(mission._earned_defense_bonus(), 0.25, 0.0001)
	assert_eq(mission._defense_wave_enemies.size(), 0)
	assert_eq(mission._enemies.size(), base_enemy_count + 4 + 5 + 6)
	assert_true(GameState.complete_objective(str(GameState.objectives[1].id)))
	assert_true(GameState.can_extract())
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	assert_eq(merc.xp, 150, "defended extraction should grant +25% mission XP (floor 120 * 1.25)")
	assert_eq(GameState.player_xp, 75, "defense bonus should also apply to player XP")
	var summary: Dictionary = GameState.last_reward_summary
	assert_in_delta(float(summary.get("bonus_xp_percent", 0.0)), 0.25, 0.0001)
	assert_true(bool(summary.get("defense_bonus_applied", false)))
	assert_eq(int(summary.get("total_merc_xp", 0)), 150)
	assert_eq(int(summary.get("total_player_xp", 0)), 75)
	# Bonus/reward must apply once even if extraction is requested again.
	var xp_after := merc.xp
	var player_xp_after := GameState.player_xp
	assert_eq(GameState.extract_all(mission._earned_defense_bonus()), "completed")
	assert_eq(merc.xp, xp_after)
	assert_eq(GameState.player_xp, player_xp_after)
	assert_eq(mission._defense_wave_index, 2)
	assert_false(mission._begin_defense(), "defense cannot be restarted after being repelled")
	_teardown(pair)


func test_early_extract_after_accepting_defense_forfeits_bonus() -> void:
	var pair := _setup_mission("wwii_woodland_ambush")
	var mission: Variant = pair["mission"]
	var merc: MercenaryData = pair["merc"]
	_capture_position(mission)
	assert_true(mission._begin_defense())
	assert_eq(mission._defense_phase, "active")
	assert_greater(mission._defense_wave_alive(), 0)
	assert_in_delta(mission._earned_defense_bonus(), 0.0, 0.0001)
	assert_true(GameState.complete_objective(str(GameState.objectives[1].id)))
	assert_true(GameState.can_extract())
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	assert_eq(merc.xp, 120, "leaving during the defense gives base reward only")
	assert_eq(GameState.player_xp, 60)
	var summary: Dictionary = GameState.last_reward_summary
	assert_false(bool(summary.get("defense_bonus_applied", true)))
	assert_in_delta(float(summary.get("bonus_xp_percent", 0.0)), 0.0, 0.0001)
	_teardown(pair)


func test_mission_enemy_aggro_is_bounded_by_leash_and_gunfire_only_alerts_nearby_units() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	var near_enemy: Dictionary = mission._enemy_by_index(0)
	var distant_enemy: Dictionary = mission._enemy_by_index(1)
	var near_node := near_enemy["node"] as Node3D
	var distant_node := distant_enemy["node"] as Node3D
	near_node.position = Vector3(10.0, 1.0, 0.0)
	distant_node.position = Vector3(200.0, 1.0, 0.0)
	near_enemy["home"] = Vector3(0.0, 0.0, 0.0)
	near_enemy["leash_center"] = Vector3(0.0, 0.0, 0.0)
	near_enemy["leash_radius"] = 56.0
	near_enemy["aggro_radius"] = 32.0
	near_enemy["alert_timer"] = 0.0
	near_enemy["aggro"] = false
	distant_enemy["home"] = Vector3(200.0, 0.0, 0.0)
	distant_enemy["leash_center"] = Vector3(200.0, 0.0, 0.0)
	distant_enemy["leash_radius"] = 56.0
	distant_enemy["aggro_radius"] = 32.0
	distant_enemy["alert_timer"] = 0.0
	distant_enemy["aggro"] = false
	# A player far away (another sector) is ignored; local units hold their post instead of beelining across the map.
	var far_player := Vector3(300.0, 0.0, 0.0)
	var intent: Dictionary = mission._enemy_intent(near_enemy, near_node.position, far_player, true, 0.5)
	assert_false(bool(intent.get("engaged", true)), "players outside aggro/leash must not alert distant defenders")
	var desired: Vector3 = intent.get("desired", Vector3.ZERO)
	assert_less(desired.x, 0.0, "unengaged defender should return toward its post, not chase the far player")
	assert_less_equal(desired.length(), 1.5, "unengaged defenders should hold/return locally rather than beeline across the map")
	var distant_intent: Dictionary = mission._enemy_intent(distant_enemy, distant_node.position, far_player, true, 0.5)
	assert_false(bool(distant_intent.get("engaged", true)))
	# Near player inside aggro radius engages; gunfire from outside aggro but within local alert radius draws that defender.
	var player_at_origin := Vector3(0.0, 0.0, 0.0)
	var engaged_intent: Dictionary = mission._enemy_intent(near_enemy, Vector3(20.0, 1.0, 0.0), player_at_origin, true, 0.5)
	assert_true(bool(engaged_intent.get("engaged", false)))
	var toward_player := (engaged_intent.get("desired", Vector3.ZERO) as Vector3)
	assert_less(toward_player.x, 0.0, "close enemy should move toward the player at x=0 from x=20")
	# Set near enemy at 38m (outside 32m aggro, inside 42m gunfire alert) and verify only it reacts.
	near_node.position = Vector3(38.0, 1.0, 0.0)
	near_enemy["alert_timer"] = 0.0
	near_enemy["aggro"] = false
	var no_alert_intent: Dictionary = mission._enemy_intent(near_enemy, near_node.position, player_at_origin, true, 0.5)
	assert_false(bool(no_alert_intent.get("engaged", true)), "outside aggro radius a defender stays put without a cue")
	mission._alert_mission_enemies_to_gunfire(player_at_origin)
	assert_greater(float(near_enemy.get("alert_timer", 0.0)), 0.0, "nearby gunfire should alert local defenders")
	assert_in_delta(float(distant_enemy.get("alert_timer", 0.0)), 0.0, 0.0001, "distant defenders must not hear local gunfire")
	var alerted_intent: Dictionary = mission._enemy_intent(near_enemy, near_node.position, player_at_origin, true, 0.5)
	assert_true(bool(alerted_intent.get("engaged", false)), "alerted local defender should turn toward the player")
	assert_less((alerted_intent.get("desired", Vector3.ZERO) as Vector3).x, 0.0)
	# Once the player leaves the leash/sector, an alerted defender disengages and returns home.
	near_enemy["alert_timer"] = 0.0
	near_enemy["aggro"] = true
	var return_intent: Dictionary = mission._enemy_intent(near_enemy, Vector3(12.0, 1.0, 0.0), Vector3(300.0, 0.0, 0.0), true, 0.5)
	assert_false(bool(return_intent.get("engaged", true)), "leash must break once the player leaves the sector")
	var return_dir: Vector3 = return_intent.get("desired", Vector3.ZERO)
	assert_less(return_dir.x, -0.2, "disengaged defender should return toward its post")
	# Counterattack wave units advance toward the captured position even when the player is away.
	var attacker: Dictionary = near_enemy.duplicate(true)
	attacker["role"] = "counterattack"
	attacker["home"] = Vector3(90.0, 0.0, 0.0)
	attacker["leash_center"] = Vector3(0.0, 0.0, 0.0)
	attacker["leash_radius"] = 76.0
	attacker["alert_timer"] = 0.0
	attacker["aggro"] = false
	var advance_intent: Dictionary = mission._enemy_intent(attacker, Vector3(90.0, 1.0, 0.0), far_player, true, 0.5)
	assert_false(bool(advance_intent.get("engaged", true)))
	assert_less((advance_intent.get("desired", Vector3.ZERO) as Vector3).x, -1.5, "counterattack waves should assault the captured position")
	_teardown(pair)


func test_host_snapshot_carries_defense_and_battlefield_for_client_apply() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	_capture_position(mission)
	assert_true(mission._begin_defense())
	assert_eq(mission._defense_phase, "active")
	var payload: Dictionary = mission._snapshot_payload()
	assert_true(not (payload.get("battlefield", {}) as Dictionary).is_empty(), "snapshot must carry battlefield state")
	var defense_payload: Dictionary = payload.get("defense", {})
	assert_eq(str(defense_payload.get("phase", "")), "active")
	assert_eq(int(defense_payload.get("wave_index", -1)), 0)
	assert_eq((defense_payload.get("wave_enemies", []) as Array).size(), 4)
	var enemy_states: Array = payload.get("enemies", [])
	assert_eq(enemy_states.size(), mission._enemies.size())
	var first_state: Dictionary = enemy_states[0]
	for key in ["index", "health", "alive", "id", "pos", "role", "home", "leash_center"]:
		assert_true(first_state.has(key), "enemy snapshot missing %s" % key)
	var client: Variant = MissionScript.new()
	client._mission_def = mission._mission_def
	client._ensure_layout()
	client._build_enemies()
	client._build_battlefield()
	client._apply_snapshot(
		payload["objectives"],
		payload["enemies"],
		payload["player_hp"],
		payload["player_states"],
		payload["player_bleedouts"],
		bool(payload["reinforcement_spawned"]),
		payload["battlefield"],
		payload["defense"]
	)
	assert_eq(client._defense_phase, "active")
	assert_eq(client._defense_wave_index, 0)
	assert_eq(client._defense_wave_enemies.size(), 4)
	assert_eq(client._enemies.size(), mission._enemies.size(), "client should reconstruct newly spawned wave enemies from snapshot")
	assert_eq(client._defense_wave_alive(), 4)
	assert_true(bool(client._defense_bonus_earned) == false)
	assert_eq(Rules.net_snapshot(client._battlefield.state_ref()), Rules.net_snapshot(mission._battlefield.state_ref()))
	client.free()
	_teardown(pair)


func test_hud_defense_guidance_states_and_results_bonus_label() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	# Before capture the HUD shows the assault objective and its garrison prompt.
	mission._near_objective_index = 0
	mission._near_assault = true
	mission._refresh_hud()
	assert_eq(mission._hud.objective_heading.text, "OBJ 1/2")
	assert_eq(mission._hud_prompt.text, "Clear the position garrison first (18 left)")
	mission._hud.apply_prompt(MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_kind": "capture",
		"objective_description": "Seize the position",
		"assault_remaining": 0,
		"holding_objective": true,
		"hold_percent": 40,
	}))
	assert_eq(mission._hud_prompt.text, "Securing: Seize the position (40%)")
	_capture_position(mission)
	mission._near_objective_index = 1
	mission._near_assault = true
	mission._refresh_hud()
	assert_eq(mission._hud.objective_heading.text, "EXTRACT")
	assert_true(mission._hud.objective_detail.text.contains("OPTIONAL DEFENSE"))
	assert_true(mission._hud_prompt.text.contains("Hold to defend position (+25% XP bonus"), "captured position should offer the hold-to-defend prompt")
	assert_eq(mission._hud.prompt_key_label.text, "E")
	mission._hud.apply_prompt(MissionHudScript.format_prompt({
		"defense_phase": "active",
		"defense_wave": 2,
		"defense_waves": 3,
		"defense_remaining": 5,
		"can_extract": true,
		"near_extraction": true,
	}))
	assert_true(mission._hud_prompt.text.contains("forfeits defense bonus"), "early extraction during defense should warn about losing the bonus")
	assert_true(mission._begin_defense())
	mission._near_assault = false
	mission._refresh_hud()
	assert_eq(mission._hud_prompt.text, "Defending wave 1/3 - 4 hostiles left")
	assert_true(mission._hud.objective_detail.text.contains("DEFENDING WAVE 1/3"))
	_teardown(pair)


func test_results_summary_shows_defense_bonus_truthfully() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	_capture_position(mission)
	assert_true(mission._begin_defense())
	for wave_idx in range(3):
		_clear_defense_wave(mission)
		mission._update_defense(0.1)
		if wave_idx < 2:
			for i in range(4):
				mission._update_defense(1.5)
	assert_eq(mission._defense_phase, "repelled")
	assert_true(GameState.complete_objective(str(GameState.objectives[1].id)))
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	var results = preload("res://game/src/ui/results.gd").new()
	results._reward_summary_label = Label.new()
	results._player_progress_label = Label.new()
	results._unlocked_specs_label = Label.new()
	results._refresh_reward_labels(result, GameState.last_reward_summary)
	assert_true(results._reward_summary_label.text.contains("DEF +25%"))
	assert_true(results._reward_summary_label.text.contains("XP / SURVIVOR"))
	results.free()
	_teardown(pair)
