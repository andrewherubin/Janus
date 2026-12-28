extends "res://tests/framework/test_case.gd"

## Mission objective chain, allied camp safety, optional side objectives,
## prop interactions, timed hold, defense, snapshot and reward tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")
const SaveServiceScript = preload("res://game/src/app/save_service.gd")
const ContractDataScript = preload("res://game/src/rules/contract_data.gd")
const Rules = preload("res://game/src/rules/battlefield_rules.gd")

const MISSION_IDS: Array[String] = [
	"wwii_patrol", "wwii_strongpoint", "wwii_supply_raid", "wwii_woodland_ambush",
]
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
		"profile": GameState.profile.duplicate(true),
		"objectives": GameState.objectives,
		"active_contract": GameState.active_contract,
		"selected_merc_uuid": GameState.selected_merc_uuid,
		"mission_started": GameState.mission_started,
		"last_result": GameState.last_result,
		"last_reward_summary": GameState.last_reward_summary,
		"mission_reward_claimed": GameState.mission_reward_claimed,
		"save_service": GameState.save_service,
	}


func _restore_gamestate(saved: Dictionary) -> void:
	GameState.save_service = saved["save_service"]
	GameState.profile = saved["profile"]
	GameState.call("_hydrate_from_profile")
	GameState.objectives = saved["objectives"]
	GameState.active_contract = saved["active_contract"]
	GameState.selected_merc_uuid = saved["selected_merc_uuid"]
	GameState.mission_started = saved["mission_started"]
	GameState.last_result = saved["last_result"]
	GameState.last_reward_summary = saved["last_reward_summary"]
	GameState.mission_reward_claimed = saved["mission_reward_claimed"]
	_cleanup_files()


func _setup_mission(mission_id: String = "wwii_patrol") -> Dictionary:
	_cleanup_files()
	var saved := _save_gamestate()
	GameState.save_service = SaveServiceScript.new(SAVE_PATH, JOURNAL_PATH)
	GameState.new_profile(false)
	var merc := GameState.get_active_merc()
	GameState.selected_merc_uuid = merc.merc_uuid
	GameState.deployed_merc_uuid = merc.merc_uuid
	GameState.mission_hp = 100
	GameState.mission_max_hp = 100
	GameState.mission_dead = false
	var content := ContentService.new()
	var mission_def := content.get_mission(mission_id)
	var contract := ContractDataScript.new(mission_id, "wwii", false, mission_id)
	GameState.active_contract = contract
	var template: Array = mission_def.get("objective_template", [])
	var descriptions: Array = mission_def.get("objective_descriptions", [])
	var raw_objectives: Array = mission_def.get("objectives", [])
	var objectives: Array[ObjectiveData] = []
	for i in range(template.size()):
		var raw_obj: Dictionary = raw_objectives[i] if i < raw_objectives.size() else {}
		var desc := str(descriptions[i]) if i < descriptions.size() else str(raw_obj.get("description", ""))
		objectives.append(ObjectiveData.new("%s_obj_%d" % [mission_id, i + 1], str(template[i]), desc, bool(raw_obj.get("optional", false))))
	GameState.objectives = objectives
	GameState.mission_started = true
	GameState.last_result = ""
	GameState.last_reward_summary = {}
	GameState.last_mission_plan = {}
	GameState.mission_reward_claimed = false
	var mission: Variant = MissionScript.new()
	mission._mission_def = mission_def
	mission._ensure_layout()
	mission._build_objectives()
	mission._build_enemies()
	mission._build_hud()
	mission._build_battlefield()
	return {"mission": mission, "merc": merc, "saved": saved, "mission_id": mission_id}


func _teardown(pair: Dictionary) -> void:
	var mission: Variant = pair.get("mission", null)
	if mission != null:
		mission.free()
	_restore_gamestate(pair.get("saved", {}))


func _kill_enemy(mission: Variant, index: int) -> void:
	mission._apply_enemy_damage_with_zone(index, 0, false, 999, "torso")


func _kill_objective_garrison(mission: Variant, objective_index: int) -> void:
	for raw_index in mission._objective_enemy_indices_for(objective_index).duplicate():
		var enemy: Dictionary = mission._enemy_by_index(int(raw_index))
		if not enemy.is_empty() and bool(enemy.get("alive", false)):
			_kill_enemy(mission, int(raw_index))


func _final_index(mission: Variant) -> int:
	return int(mission._ensure_layout().get("final_objective_index", -1))


func _extract_index() -> int:
	return GameState.objectives.size() - 1


func _complete_previous_required(mission: Variant, target_index: int) -> void:
	for i in range(target_index):
		var obj: ObjectiveData = GameState.objectives[i]
		if obj.optional or obj.is_completed():
			continue
		if GameState.complete_objective(obj.id):
			mission._mark_objective_complete(i)


func _hold_objective(mission: Variant, index: int, seconds: float = 4.5) -> void:
	mission._near_objective_index = index
	mission._near_extraction = false
	mission._near_assault = false
	mission._objective_progress = 0.0
	mission._objective_progress_index = -1
	Input.action_press("interact")
	var elapsed := 0.0
	while elapsed < seconds:
		mission._update_objective_interaction(0.5)
		elapsed += 0.5
	Input.action_release("interact")
	mission._objective_progress = 0.0
	mission._objective_progress_index = -1


func _capture_key_objective(mission: Variant) -> void:
	var final_i := _final_index(mission)
	_complete_previous_required(mission, final_i)
	_kill_objective_garrison(mission, final_i)
	assert_eq(mission._assault_garrison_alive(), 0)
	_hold_objective(mission, final_i, 4.5)
	assert_true(GameState.objectives[final_i].is_completed(), "final key objective should complete after clearing its garrison")
	mission._sync_defense_phase_from_objectives()


func _clear_defense_wave(mission: Variant) -> void:
	for raw_index in mission._defense_wave_enemies.duplicate():
		var enemy: Dictionary = mission._enemy_by_index(int(raw_index))
		if not enemy.is_empty():
			enemy["alive"] = false
			enemy["health"] = 0


func _complete_extract_objective(mission: Variant) -> void:
	var extract_i := _extract_index()
	if not GameState.objectives[extract_i].is_completed():
		GameState.complete_objective(GameState.objectives[extract_i].id)
		mission._mark_objective_complete(extract_i)


func test_all_missions_have_sector_local_objective_chain_camp_and_defense_data() -> void:
	var sequences: Dictionary = {}
	var all_kinds: Dictionary = {}
	for mission_id in MISSION_IDS:
		var pair := _setup_mission(mission_id)
		var mission: Variant = pair["mission"]
		var layout: Dictionary = mission._ensure_layout()
		assert_true(bool(layout.get("camp_enabled", false)), "%s should author an allied camp" % mission_id)
		assert_greater_equal(float(layout.get("camp_radius", 0.0)), 12.0)
		assert_false(str(layout.get("camp_label", "")).is_empty())
		assert_greater_equal((layout.get("player_spawns", []) as Array).size(), 4, "camp should provide co-op spawn points")
		var camp_center: Vector3 = layout.get("camp_center", Vector3.ZERO)
		var camp_radius := float(layout.get("camp_radius", 22.0))
		var camp_safe := float(layout.get("camp_safe_radius", 32.0))
		for raw_spawn in layout.get("player_spawns", []):
			var spawn: Vector3 = raw_spawn
			assert_less_equal(Vector2(spawn.x - camp_center.x, spawn.z - camp_center.z).length(), camp_radius, "spawn should sit inside camp")
		assert_true(bool(layout.get("assault_enabled", false)), "%s should retain its final assault/defense anchor" % mission_id)
		assert_eq(GameState.objectives.size(), 7, "shipped missions should carry 5 tactical + optional + extract objectives")
		assert_true(GameState.objectives[GameState.objectives.size() - 1].kind == "extract")
		var optional_count := 0
		var sequence_key := ""
		for i in range(GameState.objectives.size()):
			var obj: ObjectiveData = GameState.objectives[i]
			sequence_key += "%s," % obj.kind
			all_kinds[obj.kind] = true
			if obj.optional:
				optional_count += 1
			var meta: Dictionary = mission._mission_objective_meta(i)
			assert_eq(str(meta.get("kind", "")), str(obj.kind))
			assert_false(str(meta.get("label", "")).is_empty())
			var obj_pos: Vector3 = meta.get("position", Vector3.ZERO)
			for raw_enemy_pos in meta.get("enemy_positions", []):
				var ep: Vector3 = raw_enemy_pos
				assert_less_equal(Vector2(ep.x - obj_pos.x, ep.z - obj_pos.z).length(), 32.0, "objective defenders should stay local")
				assert_greater(Vector2(ep.x - camp_center.x, ep.z - camp_center.z).length(), camp_safe, "objective defenders must not spawn inside the camp safe zone")
		assert_greater_equal(optional_count, 1, "%s should include an optional side objective" % mission_id)
		sequences[sequence_key] = true
		var garrison_positions: Array = layout.get("garrison_positions", [])
		assert_greater_equal(garrison_positions.size(), 16, "%s should have local objective squads" % mission_id)
		assert_eq(mission._enemies.size(), garrison_positions.size())
		assert_eq(mission._garrison_enemy_indices.size(), garrison_positions.size())
		assert_eq(mission._objective_enemy_indices.size(), GameState.objectives.size())
		assert_eq(mission._defense_phase, "locked")
		assert_eq(mission._defense_waves, [4, 5, 6])
		assert_in_delta(mission._defense_bonus_percent, 0.25, 0.0001)
		var final_i := _final_index(mission)
		var assault_pos: Vector3 = layout.get("assault_position", Vector3.ZERO)
		assert_eq(str(GameState.objectives[final_i].kind), "capture")
		for raw_enemy in mission._enemies:
			var enemy: Dictionary = raw_enemy
			assert_eq(str(enemy.get("role", "")), "garrison")
			assert_true(bool(enemy.get("alive", false)))
			var obj_index := int(enemy.get("objective_index", -1))
			assert_true(obj_index >= 0 and obj_index < GameState.objectives.size())
			var home: Vector3 = enemy.get("home", Vector3.ZERO)
			var leash_center: Vector3 = enemy.get("leash_center", Vector3.ZERO)
			var expected_center: Vector3 = mission._objective_position(obj_index)
			assert_less_equal(Vector2(leash_center.x - expected_center.x, leash_center.z - expected_center.z).length(), 0.1)
			assert_less_equal(Vector2(home.x - expected_center.x, home.z - expected_center.z).length(), 34.0)
			assert_less_equal(float(enemy.get("leash_radius", 0.0)), 70.0)
		for raw_wave_pos in layout.get("defense_wave_spawns", []):
			var wp: Vector3 = raw_wave_pos
			assert_greater(Vector2(wp.x - camp_center.x, wp.z - camp_center.z).length(), camp_safe + 10.0, "defense waves should spawn clear of camp")
		assert_less_equal(Vector2(assault_pos.x - camp_center.x, assault_pos.z - camp_center.z).length(), float(layout.get("site_radius", 400.0)))
		_teardown(pair)
	assert_eq(sequences.size(), 4, "each mission should have a distinct local objective sequence")
	for kind in ["capture", "secure", "clear", "destroy", "recon", "retrieve", "defend", "extract"]:
		assert_true(all_kinds.has(kind), "mission data should exercise objective kind %s" % kind)


func test_capture_gate_blocks_until_final_garrison_cleared_then_immediate_extract_grants_base_reward() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	var merc: MercenaryData = pair["merc"]
	var final_i := _final_index(mission)
	var initial_enemy_count: int = int(mission._enemies.size())
	_complete_previous_required(mission, final_i)
	var garrison: Array = mission._objective_enemy_indices_for(final_i).duplicate()
	assert_greater_equal(garrison.size(), 8)
	for i in range(garrison.size() - 1):
		_kill_enemy(mission, int(garrison[i]))
	assert_eq(mission._assault_garrison_alive(), 1)
	mission._near_objective_index = final_i
	mission._near_extraction = false
	mission._near_assault = true
	Input.action_press("interact")
	for i in range(8):
		mission._update_objective_interaction(0.5)
	Input.action_release("interact")
	assert_false(GameState.objectives[final_i].is_completed(), "capture must stay blocked while a local defender remains")
	assert_less(float(mission._objective_progress), 0.01)
	assert_true(mission._hud_prompt.text.contains("Clear the position garrison first (1 left)"), "prompt should explain the local garrison gate")
	_kill_enemy(mission, int(garrison[garrison.size() - 1]))
	assert_eq(mission._assault_garrison_alive(), 0)
	assert_false(mission._defense_bonus_earned)
	_hold_objective(mission, final_i, 4.5)
	assert_true(GameState.objectives[final_i].is_completed(), "final capture is the key trigger once its garrison is cleared")
	assert_eq(mission._defense_phase, "available")
	assert_eq(mission._defense_wave_enemies.size(), 0, "capturing must not force the optional counterattack")
	assert_eq(mission._enemies.size(), initial_enemy_count, "no extra wave enemies should spawn on the immediate-extract branch")
	assert_in_delta(mission._earned_defense_bonus(), 0.0, 0.0001)
	_complete_extract_objective(mission)
	assert_true(GameState.can_extract())
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	var summary: Dictionary = GameState.last_reward_summary
	assert_eq(str(summary.get("status", "")), "extracted")
	assert_eq(int(summary.get("fee", 0)), 120, "immediate extraction pays base fee only")
	assert_eq(int(summary.get("optional_bonus", 0)), 0)
	assert_eq(int(summary.get("payout", 0)), 120)
	assert_eq(int(summary.get("ledger_delta", 0)), 120)
	assert_false(summary.has("bonus_xp_percent"))
	assert_eq(int((GameState.get_merc_dict(merc.merc_uuid).get("record", {}) as Dictionary).get("extracted", 0)), 1)
	_teardown(pair)


func test_all_objective_kinds_progress_with_gates_props_and_optional_side_objective() -> void:
	for mission_id in MISSION_IDS:
		var pair := _setup_mission(mission_id)
		var mission: Variant = pair["mission"]
		var exercised_kinds: Dictionary = {}
		for i in range(GameState.objectives.size() - 1):
			var obj: ObjectiveData = GameState.objectives[i]
			var meta: Dictionary = mission._mission_objective_meta(i)
			var kind := str(meta.get("kind", obj.kind))
			var marker := mission._objective_markers[i] as Node3D
			var props := marker.get_node_or_null("Props") as Node3D
			assert_is_not_null(props, "%s objective %d should carry grounded props" % [mission_id, i])
			if obj.optional:
				assert_true(_objective_progress_available(mission, i), "optional objective should be interactable out of order")
			if kind == "defend":
				assert_true(_objective_progress_available(mission, i), "defend objective should become active after prior required objectives")
				var player := Node3D.new()
				var obj_pos: Vector3 = meta.get("position", Vector3.ZERO)
				player.position = Vector3(obj_pos.x + 120.0, 0.0, obj_pos.z)
				mission._players_by_peer = {1: player}
				mission._player_state_by_peer = {1: "alive"}
				mission._update_defend_objectives(2.0)
				assert_in_delta(float(mission._defend_progress.get(i, 0.0)), 0.0, 0.0001, "hold timer should not tick outside the objective radius")
				player.position = obj_pos
				var duration := float(meta.get("duration_seconds", 8.0))
				var elapsed := 0.0
				while elapsed < duration + 1.0 and not obj.is_completed():
					mission._update_defend_objectives(1.0)
					elapsed += 1.0
				assert_true(obj.is_completed(), "%s defend objective should complete after holding the position" % mission_id)
				player.free()
				mission._players_by_peer.clear()
				mission._player_state_by_peer.clear()
				exercised_kinds[kind] = true
				continue
			var gate_kinds := kind == "capture" or kind == "secure" or kind == "clear"
			if gate_kinds and mission._objective_enemies_alive(i) > 0:
				var remaining_before: int = int(mission._objective_enemies_alive(i))
				mission._near_objective_index = i
				mission._near_extraction = false
				mission._near_assault = false
				Input.action_press("interact")
				for step in range(8):
					mission._update_objective_interaction(0.5)
				Input.action_release("interact")
				assert_false(obj.is_completed(), "%s %s objective must block until its local defenders are cleared" % [mission_id, kind])
				assert_true(mission._hud_prompt.text.contains("(%d left)" % remaining_before))
			if kind == "clear":
				assert_false(obj.is_completed(), "clear objective needs confirmation after clearing")
			_kill_objective_garrison(mission, i)
			var hold_seconds := float(meta.get("hold_seconds", 2.0))
			_hold_objective(mission, i, hold_seconds + 1.5)
			assert_true(obj.is_completed(), "%s %s objective should complete with hold E after its gate" % [mission_id, kind])
			var spinner := marker.get_node_or_null("Spinner")
			if spinner != null:
				assert_false(spinner.visible, "completed objective spinner should hide")
			if kind == "destroy":
				var target_prop := props.get_node_or_null("TargetProp") as Node3D
				var destroyed_prop := props.get_node_or_null("DestroyedProp") as Node3D
				assert_is_not_null(target_prop)
				assert_is_not_null(destroyed_prop)
				assert_false(target_prop.visible, "sabotaged target prop should disappear")
				assert_true(destroyed_prop.visible, "destroyed prop should become visible after sabotage")
			if kind == "retrieve":
				var intel_prop := props.get_node_or_null("IntelProp") as Node3D
				assert_is_not_null(intel_prop)
				assert_false(intel_prop.visible, "recovered intel prop should disappear")
			exercised_kinds[kind] = true
		assert_true(exercised_kinds.has("clear") or exercised_kinds.has("capture"))
		_teardown(pair)


func _objective_progress_available(mission: Variant, index: int) -> bool:
	if index < 0 or index >= GameState.objectives.size():
		return false
	var obj: ObjectiveData = GameState.objectives[index]
	if obj.optional:
		return true
	for i in range(index):
		var prev: ObjectiveData = GameState.objectives[i]
		if prev.optional:
			continue
		if not prev.is_completed():
			return false
	return true


func test_optional_side_objective_is_not_required_for_extraction_or_defense_unlock() -> void:
	var pair := _setup_mission("wwii_supply_raid")
	var mission: Variant = pair["mission"]
	var optional_index := -1
	for i in range(GameState.objectives.size()):
		if GameState.objectives[i].optional:
			optional_index = i
			break
	assert_greater_equal(optional_index, 0)
	_capture_key_objective(mission)
	for i in range(GameState.objectives.size() - 1):
		if i == optional_index:
			continue
		if not GameState.objectives[i].is_completed():
			GameState.complete_objective(GameState.objectives[i].id)
			mission._mark_objective_complete(i)
	assert_false(GameState.objectives[optional_index].is_completed())
	_complete_extract_objective(mission)
	assert_true(GameState.can_extract(), "incomplete optional side objective must not block extraction")
	assert_eq(mission._defense_phase, "available", "key objective completion should still unlock optional defense")
	var objective_states: Array = mission._snapshot_payload().get("objectives", [])
	var optional_state := false
	for raw_state in objective_states:
		var state: Dictionary = raw_state
		if str(state.get("id", "")) == str(GameState.objectives[optional_index].id):
			assert_false(bool(state.get("completed", true)))
			optional_state = true
	assert_true(optional_state)
	_teardown(pair)


func test_defense_cannot_start_before_final_key_objective() -> void:
	var pair := _setup_mission("wwii_supply_raid")
	var mission: Variant = pair["mission"]
	assert_eq(mission._defense_phase, "locked")
	var enemy_count_before: int = int(mission._enemies.size())
	assert_false(mission._begin_defense(), "defense must require the final key objective")
	assert_false(mission._host_start_defense(1), "host-side defense start must validate key objective state")
	mission._request_start_defense()
	assert_eq(mission._defense_phase, "locked")
	assert_eq(mission._enemies.size(), enemy_count_before)
	assert_eq(mission._defense_wave_enemies.size(), 0)
	_teardown(pair)


func test_accept_defense_waves_escalate_repel_and_apply_bonus_once() -> void:
	var pair := _setup_mission("wwii_strongpoint")
	var mission: Variant = pair["mission"]
	var merc: MercenaryData = pair["merc"]
	_capture_key_objective(mission)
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
			assert_less_equal(Vector2(leash_center.x - assault_pos.x, leash_center.z - assault_pos.z).length(), 0.1, "counterattackers should target the key objective")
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
	_complete_extract_objective(mission)
	assert_true(GameState.can_extract())
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	var summary: Dictionary = GameState.last_reward_summary
	assert_eq(str(summary.get("status", "")), "extracted")
	assert_eq(int(summary.get("payout", 0)), 120)
	assert_eq(int(summary.get("optional_bonus", 0)), 0)
	assert_false(summary.has("bonus_xp_percent"))
	assert_false(summary.has("total_merc_xp"))
	assert_eq(int((GameState.get_merc_dict(merc.merc_uuid).get("record", {}) as Dictionary).get("extracted", 0)), 1)
	var funds_after := GameState.company_funds()
	assert_eq(GameState.extract_all(mission._earned_defense_bonus()), "completed")
	assert_eq(GameState.company_funds(), funds_after, "settlement is idempotent")
	assert_eq(mission._defense_wave_index, 2)
	assert_false(mission._begin_defense(), "defense cannot be restarted after being repelled")
	_teardown(pair)


func test_early_extract_after_accepting_defense_forfeits_bonus() -> void:
	var pair := _setup_mission("wwii_woodland_ambush")
	var mission: Variant = pair["mission"]
	var merc: MercenaryData = pair["merc"]
	_capture_key_objective(mission)
	assert_true(mission._begin_defense())
	assert_eq(mission._defense_phase, "active")
	assert_greater(mission._defense_wave_alive(), 0)
	assert_in_delta(mission._earned_defense_bonus(), 0.0, 0.0001)
	_complete_extract_objective(mission)
	assert_true(GameState.can_extract())
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	var summary: Dictionary = GameState.last_reward_summary
	assert_eq(int(summary.get("payout", 0)), 120)
	assert_eq(int(summary.get("optional_bonus", 0)), 0)
	assert_false(summary.has("bonus_xp_percent"))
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
	var far_player := Vector3(300.0, 0.0, 0.0)
	var intent: Dictionary = mission._enemy_intent(near_enemy, near_node.position, far_player, true, 0.5)
	assert_false(bool(intent.get("engaged", true)), "players outside aggro/leash must not alert distant defenders")
	var desired: Vector3 = intent.get("desired", Vector3.ZERO)
	assert_less(desired.x, 0.0, "unengaged defender should return toward its post, not chase the far player")
	assert_less_equal(desired.length(), 1.5, "unengaged defenders should hold/return locally rather than beeline across the map")
	var distant_intent: Dictionary = mission._enemy_intent(distant_enemy, distant_node.position, far_player, true, 0.5)
	assert_false(bool(distant_intent.get("engaged", true)))
	var player_at_origin := Vector3(0.0, 0.0, 0.0)
	var engaged_intent: Dictionary = mission._enemy_intent(near_enemy, Vector3(20.0, 1.0, 0.0), player_at_origin, true, 0.5)
	assert_true(bool(engaged_intent.get("engaged", false)))
	var toward_player := (engaged_intent.get("desired", Vector3.ZERO) as Vector3)
	assert_less(toward_player.x, 0.0, "close enemy should move toward the player at x=0 from x=20")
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
	near_enemy["alert_timer"] = 0.0
	near_enemy["aggro"] = true
	var return_intent: Dictionary = mission._enemy_intent(near_enemy, Vector3(12.0, 1.0, 0.0), Vector3(300.0, 0.0, 0.0), true, 0.5)
	assert_false(bool(return_intent.get("engaged", true)), "leash must break once the player leaves the sector")
	var return_dir: Vector3 = return_intent.get("desired", Vector3.ZERO)
	assert_less(return_dir.x, -0.2, "disengaged defender should return toward its post")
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


func test_allied_camp_safe_zone_blocks_enemy_aggro_perception_gunfire_and_damage() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	var layout: Dictionary = mission._ensure_layout()
	var camp_center: Vector3 = layout.get("camp_center", Vector3.ZERO)
	var safe_radius := float(layout.get("camp_safe_radius", 32.0))
	var enemy: Dictionary = mission._enemy_by_index(0)
	var node := enemy["node"] as Node3D
	node.position = Vector3(camp_center.x + safe_radius + 6.0, 1.0, camp_center.z)
	enemy["home"] = Vector3(node.position.x, 0.0, node.position.z)
	enemy["leash_center"] = Vector3(node.position.x, 0.0, node.position.z)
	enemy["leash_radius"] = 80.0
	enemy["aggro_radius"] = 52.0
	enemy["alert_timer"] = 0.0
	enemy["aggro"] = false
	enemy["ai_state"] = EnemyAIRules.STATE_PATROL
	enemy["awareness"] = 0.0
	var player_in_camp := camp_center + Vector3(1.0, 0.0, 1.0)
	var intent: Dictionary = mission._enemy_intent(enemy, node.position, player_in_camp, true, 0.5)
	assert_false(bool(intent.get("engaged", true)), "enemies must not engage a player inside the allied camp safe radius")
	for i in range(20):
		mission._update_enemy_perception(enemy, node, node.position, player_in_camp, true, 0.1)
	assert_less(float(enemy.get("awareness", 0.0)), 0.05, "camp safe zone should suppress enemy perception buildup")
	mission._alert_mission_enemies_to_gunfire(camp_center)
	assert_in_delta(float(enemy.get("alert_timer", 0.0)), 0.0, 0.0001, "firing from the camp must not alert nearby defenders")
	var player := CharacterBody3D.new()
	player.position = camp_center
	mission._player = player
	var hp_before := int(mission._player_hp_by_peer.get(mission._local_peer_id(), _default_hp_for_test(mission)))
	mission._enemy_fire_shot(enemy, node.position, 20.0, Vector3(-1.0, 0.0, 0.0))
	assert_eq(int(mission._player_hp_by_peer.get(mission._local_peer_id(), _default_hp_for_test(mission))), hp_before, "enemy fire must not damage a player inside the camp safe zone")
	var outside := Vector3(camp_center.x + safe_radius + 10.0, 0.0, camp_center.z)
	var outside_intent: Dictionary = mission._enemy_intent(enemy, node.position, outside, true, 0.5)
	assert_true(bool(outside_intent.get("engaged", false)), "leaving the camp safe radius restores normal local aggro")
	var clamped: Vector3 = mission._clamp_outside_safe_camp(node.position, Vector3(-3.0, 0.0, 0.0), 1.0)
	var next_pos := node.position + clamped * 1.0
	assert_greater_equal(Vector2(next_pos.x - camp_center.x, next_pos.z - camp_center.z).length(), safe_radius - 0.1, "enemy desired movement must be clamped outside the camp safe zone")
	player.free()
	_teardown(pair)


func _default_hp_for_test(mission: Variant) -> int:
	return int(mission._default_player_hp())


func test_host_snapshot_carries_objective_timers_defense_and_battlefield_for_client_apply() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	var final_i := _final_index(mission)
	_complete_previous_required(mission, final_i)
	_kill_objective_garrison(mission, final_i)
	mission._defend_progress[final_i] = 2.25
	_hold_objective(mission, final_i, 4.5)
	assert_eq(mission._defense_phase, "available")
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
	for key in ["index", "health", "alive", "id", "pos", "role", "objective_index", "home", "leash_center"]:
		assert_true(first_state.has(key), "enemy snapshot missing %s" % key)
	var client: Variant = MissionScript.new()
	client._mission_def = mission._mission_def
	client._ensure_layout()
	client._build_objectives()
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
		payload["defense"],
		payload["player_ammo"],
		payload["player_reserve"],
		payload["objective_timers"]
	)
	assert_eq(client._defense_phase, "active")
	assert_eq(client._defense_wave_index, 0)
	assert_eq(client._defense_wave_enemies.size(), 4)
	assert_eq(client._enemies.size(), mission._enemies.size(), "client should reconstruct newly spawned wave enemies from snapshot")
	assert_eq(client._defense_wave_alive(), 4)
	assert_true(bool(client._defense_bonus_earned) == false)
	assert_eq(int(client._objective_enemy_indices_for(final_i).size()), int(mission._objective_enemy_indices_for(final_i).size()))
	assert_eq(Rules.net_snapshot(client._battlefield.state_ref()), Rules.net_snapshot(mission._battlefield.state_ref()))
	client.free()
	_teardown(pair)


func test_hud_defense_guidance_states_and_results_bonus_label() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	var final_i := _final_index(mission)
	_complete_previous_required(mission, final_i)
	mission._near_objective_index = final_i
	mission._near_assault = true
	mission._refresh_hud()
	assert_eq(mission._hud.objective_heading.text, "OBJ 6/7")
	var remaining: int = int(mission._objective_enemies_alive(final_i))
	assert_eq(mission._hud_prompt.text, "Clear the position garrison first (%d left)" % remaining)
	mission._hud.apply_prompt(MissionHudScript.format_prompt({
		"near_objective": true,
		"objective_kind": "capture",
		"objective_description": "Seize the position",
		"objective_gate_remaining": 0,
		"holding_objective": true,
		"hold_percent": 40,
	}))
	assert_eq(mission._hud_prompt.text, "Securing: Seize the position (40%)")
	_kill_objective_garrison(mission, final_i)
	_hold_objective(mission, final_i, 4.5)
	mission._sync_defense_phase_from_objectives()
	mission._near_objective_index = _extract_index()
	mission._near_assault = true
	mission._refresh_hud()
	assert_eq(mission._hud.objective_heading.text, "EXTRACT")
	assert_true(mission._hud.objective_detail.text.contains("OPTIONAL DEFENSE"))
	assert_true(mission._hud_prompt.text.contains("Hold to defend position (optional)"), "captured position should offer the hold-to-defend prompt")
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


func test_results_summary_shows_ledger_and_kit_truthfully() -> void:
	var pair := _setup_mission("wwii_patrol")
	var mission: Variant = pair["mission"]
	_capture_key_objective(mission)
	assert_true(mission._begin_defense())
	for wave_idx in range(3):
		_clear_defense_wave(mission)
		mission._update_defense(0.1)
		if wave_idx < 2:
			for i in range(4):
				mission._update_defense(1.5)
	assert_eq(mission._defense_phase, "repelled")
	_complete_extract_objective(mission)
	var result := GameState.extract_all(mission._earned_defense_bonus())
	assert_eq(result, "completed")
	var results: Control = (load("res://game/src/ui/results.tscn") as PackedScene).instantiate() as Control
	results.call("_ready")
	var ledger := results.find_child("LedgerBreakdown", true, false) as Label
	assert_true(ledger.text.contains("Contract fee  +£120"))
	assert_true(ledger.text.contains("Ledger £120"))
	assert_true((results.find_child("DeployedStatus", true, false) as Label).text.contains("EXTRACTED ALIVE"))
	assert_true((results.find_child("DeployedKit", true, false) as Label).text.contains("KIT RETURNED"))
	var all_text := ledger.text + " " + (results.find_child("ResultSummary", true, false) as Label).text
	assert_false(all_text.to_upper().contains(" XP"))
	results.free()
	_teardown(pair)
