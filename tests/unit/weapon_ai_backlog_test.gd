extends "res://tests/framework/test_case.gd"

## Weapon fidelity (fire modes, reserve ammo, partial reloads, host validation
## and snapshots) and enemy role/perception/cover/suppression behavior tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")


func _save_gamestate() -> Dictionary:
	return {
		"roster": GameState.roster,
		"selected_merc_uuid": GameState.selected_merc_uuid,
		"active_contract": GameState.active_contract,
		"objectives": GameState.objectives,
		"mission_started": GameState.mission_started,
	}


func _restore_gamestate(saved: Dictionary) -> void:
	GameState.roster = saved["roster"]
	GameState.selected_merc_uuid = saved["selected_merc_uuid"]
	GameState.active_contract = saved["active_contract"]
	GameState.objectives = saved["objectives"]
	GameState.mission_started = saved["mission_started"]


func _setup_merc(_legacy_role: String = "vanguard") -> MercenaryData:
	GameState.ensure_starter_roster()
	if GameState.roster.is_empty():
		GameState.new_profile(false)
	var merc := GameState.get_active_merc()
	GameState.mission_hp = 100
	GameState.mission_max_hp = 100
	GameState.mission_dead = false
	return merc


func _configure_weapon(mission: Variant, weapon_id: String) -> void:
	var weapon := ContentService.new().get_weapon(weapon_id)
	assert_false(weapon.is_empty(), "missing weapon data %s" % weapon_id)
	mission._weapon_id = weapon_id
	mission._weapon_name = str(weapon.get("name", "Weapon"))
	mission._weapon_params = CombatBallistics.weapon_params(weapon)
	mission._fire_rate = float(weapon.get("fire_rate", 0.25))
	mission._magazine_size = int(weapon.get("magazine_size", 8))
	mission._reload_time = float(weapon.get("reload_time", 1.5))
	mission._reserve_ammo = maxi(0, int(mission._weapon_params.get("reserve_ammo", mission._magazine_size * CombatBallistics.DEFAULT_RESERVE_MAGAZINES)))
	mission._reserve_ammo_max = mission._reserve_ammo
	mission._reserve_initialised = true
	mission._sync_fire_modes(weapon)
	mission._fire_mode_index = 0
	mission._fire_mode = mission._weapon_fire_modes[0] if not mission._weapon_fire_modes.is_empty() else CombatBallistics.FIRE_MODE_SINGLE
	mission._burst_remaining = 0
	mission._ammo_in_mag = mission._magazine_size
	mission._fire_cooldown = 0.0
	mission._reload_remaining = 0.0
	mission._trigger_held = false


func _strings(values: Array) -> Array[String]:
	var out: Array[String] = []
	for value in values:
		out.append(str(value))
	return out


func _attack_mission(weapon_id: String = "rifle_m24", seed_value: int = 71) -> Variant:
	var mission: Variant = MissionScript.new()
	mission._weapon_id = weapon_id
	mission._weapon_params = {}
	mission._weapon_pose = {"kick": 0.1}
	mission._rng.seed = seed_value
	mission._player_state_by_peer[1] = "alive"
	mission._player_state_by_peer[2] = "alive"
	return mission


func _hud_state(overrides: Dictionary = {}) -> Dictionary:
	var state: Dictionary = {
		"objectives": [],
		"alive_enemies": 0,
		"can_extract": false,
		"local_hp": 100,
		"local_max_hp": 100,
		"local_state": "alive",
		"teammates": [],
		"weapon_name": "M1918 Enfield",
		"ammo": 8,
		"magazine": 8,
		"reload_remaining": 0.0,
		"fire_mode": "burst",
		"reserve_ammo": 17,
		"prompt": MissionHudScript.format_prompt({}),
	}
	for key in overrides.keys():
		state[key] = overrides[key]
	return state


func test_fire_mode_data_and_reload_rules_are_data_driven() -> void:
	var service := ContentService.new()
	var rifle := service.get_weapon("rifle_m24")
	var pistol := service.get_weapon("pistol_1911")
	var shotgun := service.get_weapon("shotgun_12ga")
	var mg := service.get_weapon("mg_browning")
	var enfield := service.get_weapon("rifle_30cal")
	assert_eq(CombatBallistics.weapon_fire_modes(rifle), _strings(["single"]))
	assert_eq(CombatBallistics.weapon_fire_modes(pistol), _strings(["single"]))
	assert_eq(CombatBallistics.weapon_fire_modes(shotgun), _strings(["single"]))
	assert_eq(CombatBallistics.weapon_fire_modes(mg), _strings(["auto"]))
	assert_eq(CombatBallistics.weapon_fire_modes(enfield), _strings(["single", "burst"]))
	assert_eq(CombatBallistics.weapon_fire_modes({"automatic": true}), _strings(["auto"]))
	assert_eq(CombatBallistics.weapon_fire_modes({"automatic": false}), _strings(["single"]))
	assert_eq(
		CombatBallistics.weapon_fire_modes({"fire_modes": ["auto", "bad", "auto", "burst"], "automatic": true}),
		_strings(["auto", "burst"])
	)
	var rifle_params := CombatBallistics.weapon_params(rifle)
	assert_eq(int(rifle_params.get("reserve_ammo", 0)), 40)
	assert_eq(int(CombatBallistics.weapon_params(mg).get("reserve_ammo", 0)), 100)
	assert_eq(int(CombatBallistics.weapon_params(enfield).get("burst_rounds", 0)), 3)
	var fallback := CombatBallistics.weapon_params({"id": "fallback", "magazine_size": 5})
	assert_eq(int(fallback.get("reserve_ammo", 0)), 15, "fallback reserve defaults to three magazines")
	assert_eq(int(fallback.get("burst_rounds", 0)), 3)
	var reload_full := CombatBallistics.reload_result(2, 8, 5)
	assert_eq(int(reload_full["ammo_in_mag"]), 7)
	assert_eq(int(reload_full["reserve_ammo"]), 0)
	assert_eq(int(reload_full["loaded"]), 5)
	var reload_partial := CombatBallistics.reload_result(6, 8, 10)
	assert_eq(int(reload_partial["ammo_in_mag"]), 8)
	assert_eq(int(reload_partial["reserve_ammo"]), 8)
	assert_eq(int(reload_partial["loaded"]), 2)
	var reload_empty := CombatBallistics.reload_result(8, 8, 10)
	assert_eq(int(reload_empty["loaded"]), 0)
	assert_eq(int(CombatBallistics.reload_result(0, 8, 0)["ammo_in_mag"]), 0)
	var enfield_data := WeaponData.from_config(enfield)
	assert_eq(enfield_data.fire_modes, _strings(["single", "burst"]))
	assert_eq(enfield_data.reserve_ammo, 40)
	assert_eq(enfield_data.burst_rounds, 3)
	assert_true(WeaponData.from_config(mg).automatic)
	assert_eq(WeaponData.from_config(mg).fire_modes, _strings(["auto"]))

	assert_eq(MissionHudScript.fire_mode_text("single"), "SEMI")
	assert_eq(MissionHudScript.fire_mode_text("burst"), "BURST")
	assert_eq(MissionHudScript.fire_mode_text("auto"), "AUTO")
	assert_eq(MissionHudScript.reserve_text(17), "RESERVE 17")
	assert_eq(MissionHudScript.reserve_text(0), "NO RESERVE")
	assert_eq(MissionHudScript.reserve_text(-1), "")
	assert_eq(str(MissionHudScript.ammo_state(0, 8, 0.0, 0)["text"]), "NO AMMO")
	assert_eq(str(MissionHudScript.ammo_state(0, 8, 0.0, 5)["text"]), "EMPTY · R")
	var hud_host := Node.new()
	var hud = MissionHudScript.new()
	hud.build(hud_host)
	hud.refresh(_hud_state())
	assert_true(hud.fire_mode_label.visible)
	assert_eq(hud.fire_mode_label.text, "BURST")
	assert_eq(hud.reserve_ammo_label.text, "RESERVE 17")
	assert_eq(hud.fire_mode_label.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	hud.refresh(_hud_state({"ammo": 0, "reserve_ammo": 0, "fire_mode": "single"}))
	assert_eq(hud.fire_mode_label.text, "SEMI")
	assert_eq(hud.reserve_ammo_label.text, "NO RESERVE")
	assert_eq(hud.reserve_ammo_label.get_theme_color("font_color"), MissionHudScript.COLOR_RUST)
	assert_eq(hud.ammo_state_label.text, "NO AMMO")
	hud.refresh(_hud_state({"fire_mode": "", "reserve_ammo": -1}))
	assert_false(hud.fire_mode_label.visible)
	assert_false(hud.reserve_ammo_label.visible)
	hud_host.free()


func test_fire_mode_selector_burst_cycle_and_reserve_reload_in_mission() -> void:
	var saved := _save_gamestate()
	_setup_merc("vanguard")
	var rifle_mission: Variant = MissionScript.new()
	_configure_weapon(rifle_mission, "rifle_m24")
	assert_eq(rifle_mission._weapon_id, "rifle_m24")
	assert_eq(rifle_mission._fire_mode, "single")
	assert_eq(rifle_mission._reserve_ammo, 40)
	assert_eq(rifle_mission._reserve_ammo_max, 40)
	assert_true(rifle_mission._reserve_initialised)
	assert_false(rifle_mission._weapon_automatic)
	rifle_mission._cycle_fire_mode()
	assert_eq(rifle_mission._fire_mode, "single", "single-mode weapon stays semi")
	assert_true(rifle_mission._hit_feedback.contains("SEMI"))
	rifle_mission.free()

	_setup_merc("specialist")
	var mission: Variant = MissionScript.new()
	var camera := Camera3D.new()
	mission.add_child(camera)
	mission._camera = camera
	mission._weapon_pose = {"kick": 0.1}
	mission._rng.seed = 123
	_configure_weapon(mission, "rifle_30cal")
	assert_eq(mission._weapon_id, "rifle_30cal")
	assert_eq(mission._fire_mode, "single")
	assert_eq(mission._burst_rounds, 3)
	assert_eq(mission._reserve_ammo, 40)
	var cycle_key := InputEventKey.new()
	cycle_key.keycode = KEY_B
	cycle_key.pressed = true
	mission._input(cycle_key)
	assert_eq(mission._fire_mode, "burst", "B key cycles fire mode")
	mission._cycle_fire_mode()
	assert_eq(mission._fire_mode, "single")
	mission._cycle_fire_mode()
	assert_eq(mission._fire_mode, "burst")

	# Burst fires one round now and follows up on the weapon cadence.
	mission._shoot()
	assert_eq(mission._ammo_in_mag, 7)
	assert_eq(mission._projectiles.size(), 1)
	assert_eq(mission._burst_remaining, 2)
	mission._tick_fire_control(0.01)
	assert_eq(mission._ammo_in_mag, 7, "burst waits for fire cadence")
	mission._fire_cooldown = 0.0
	mission._tick_fire_control(0.01)
	assert_eq(mission._ammo_in_mag, 6)
	assert_eq(mission._projectiles.size(), 2)
	assert_eq(mission._burst_remaining, 1)
	mission._fire_cooldown = 0.0
	mission._tick_fire_control(0.01)
	assert_eq(mission._ammo_in_mag, 5)
	assert_eq(mission._projectiles.size(), 3)
	assert_eq(mission._burst_remaining, 0)
	mission._fire_cooldown = 0.0
	mission._tick_fire_control(0.01)
	assert_eq(mission._ammo_in_mag, 5, "burst ends after configured rounds")

	mission._cycle_fire_mode()
	assert_eq(mission._fire_mode, "single")
	mission._fire_cooldown = 0.0
	mission._shoot()
	assert_eq(mission._ammo_in_mag, 4)
	assert_eq(mission._burst_remaining, 0)

	# Partial reload moves only the available reserve rounds.
	mission._ammo_in_mag = 2
	mission._reserve_ammo = 1
	mission._reload_remaining = 0.0
	mission._start_reload()
	assert_greater(mission._reload_remaining, 0.0)
	mission._finish_reload()
	mission._reload_remaining = 0.0
	assert_eq(mission._ammo_in_mag, 3)
	assert_eq(mission._reserve_ammo, 0)
	mission._start_reload()
	assert_in_delta(mission._reload_remaining, 0.0, 0.0001, "empty reserve blocks reload")
	assert_true(mission._hit_feedback.contains("No reserve ammo"))
	var projectiles_before: int = mission._projectiles.size()
	mission._ammo_in_mag = 0
	mission._reserve_ammo = 0
	mission._fire_cooldown = 0.0
	mission._sprinting = false
	mission._sprint_fire_delay = 0.0
	mission._shoot()
	assert_eq(mission._projectiles.size(), projectiles_before)
	assert_true(mission._hit_feedback.contains("Out of ammo"))
	mission.free()

	# Full reload consumes the reserve pool.
	_setup_merc("vanguard")
	var reload_mission: Variant = MissionScript.new()
	_configure_weapon(reload_mission, "rifle_m24")
	reload_mission._ammo_in_mag = 2
	reload_mission._finish_reload()
	assert_eq(reload_mission._ammo_in_mag, 8)
	assert_eq(reload_mission._reserve_ammo, 34)
	reload_mission._ammo_in_mag = 7
	reload_mission._reserve_ammo = 1
	reload_mission._finish_reload()
	assert_eq(reload_mission._ammo_in_mag, 8)
	assert_eq(reload_mission._reserve_ammo, 0)
	reload_mission.free()

	# Machine gun data resolves to automatic mode and can sustain fire.
	var mg_mission: Variant = MissionScript.new()
	var mg_camera := Camera3D.new()
	mg_mission.add_child(mg_camera)
	mg_mission._camera = mg_camera
	mg_mission._weapon_id = "mg_browning"
	mg_mission._weapon_pose = {"kick": 0.1}
	mg_mission._magazine_size = 20
	mg_mission._ammo_in_mag = 20
	mg_mission._fire_rate = 0.05
	mg_mission._trigger_held = true
	assert_eq(mg_mission._current_fire_mode(), "auto")
	assert_true(mg_mission._weapon_automatic)
	mg_mission._update_auto_fire()
	assert_eq(mg_mission._ammo_in_mag, 19)
	assert_eq(mg_mission._projectiles.size(), 1)
	mg_mission.free()
	_restore_gamestate(saved)


func test_host_fire_mode_and_reserve_reload_validation_and_snapshot() -> void:
	var saved := _save_gamestate()
	_setup_merc("vanguard")
	var mission: Variant = _attack_mission("rifle_m24", 71)
	var shooter := Node3D.new()
	shooter.name = "TestShooter_2"
	shooter.position = Vector3.ZERO
	shooter.rotation = Vector3.ZERO
	mission.add_child(shooter)
	mission._players_by_peer[2] = shooter
	var origin := Vector3(0.0, 1.0, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	var rolls: Array = [Vector2(0.0, 0.0)]
	assert_eq(
		str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100, "auto").get("error", "")),
		"bad_fire_mode"
	)
	assert_eq(
		str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100, "burst").get("error", "")),
		"bad_fire_mode"
	)
	var first: Dictionary = mission._host_handle_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 1, 100, "single")
	assert_true(bool(first.get("ok", false)), "valid semi-auto fire accepted: %s" % str(first))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 7)
	assert_eq(int(mission._peer_reserve_ammo.get(2, -1)), 40)
	assert_eq(str(mission._peer_fire_mode.get(2, "")), "single")
	# Drain the magazine through the host validation path.
	for i in range(7):
		mission._host_clock += 1.0
		var accepted: Dictionary = mission._host_handle_fire_request(
			2, "rifle_m24", origin, forward, 0.0, rolls, 2 + i, 101 + i, "single"
		)
		assert_true(bool(accepted.get("ok", false)), "round %d accepted: %s" % [i, str(accepted)])
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 0)
	mission._host_clock += 1.0
	assert_eq(
		str(mission._host_validate_fire_request(2, "rifle_m24", origin, forward, 0.0, rolls, 20, 200, "single").get("error", "")),
		"empty_magazine"
	)
	assert_true(mission._host_apply_reload_request(2))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 8)
	assert_eq(int(mission._peer_reserve_ammo.get(2, -1)), 32)
	assert_false(mission._host_apply_reload_request(2), "reload lockout and full magazine reject reload")
	mission._host_clock = float(mission._peer_reload_until.get(2, 0.0)) + 0.01
	assert_false(mission._host_apply_reload_request(2), "full magazine rejects reload")
	# Partial host reload from a slim reserve.
	mission._peer_ammo_in_mag[2] = 6
	mission._peer_reserve_ammo[2] = 1
	assert_true(mission._host_apply_reload_request(2))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 7)
	assert_eq(int(mission._peer_reserve_ammo.get(2, -1)), 0)
	mission._host_clock = float(mission._peer_reload_until.get(2, 0.0)) + 0.01
	assert_false(mission._host_apply_reload_request(2), "empty reserve rejects reload")
	mission._peer_ammo_in_mag[2] = 0
	mission._peer_reserve_ammo[2] = 5
	assert_true(mission._host_apply_reload_request(2))
	assert_eq(int(mission._peer_ammo_in_mag.get(2, -1)), 5)
	assert_eq(int(mission._peer_reserve_ammo.get(2, -1)), 0)
	mission._host_clock = float(mission._peer_reload_until.get(2, 0.0)) + 0.01
	mission._peer_ammo_in_mag[2] = 4
	mission._peer_reserve_ammo[2] = 9
	var payload: Dictionary = mission._snapshot_payload()
	var ammo_payload: Dictionary = payload.get("player_ammo", {})
	var reserve_payload: Dictionary = payload.get("player_reserve", {})
	assert_eq(int(ammo_payload.get("2", -1)), 4)
	assert_eq(int(reserve_payload.get("2", -1)), 9)
	var client: Variant = MissionScript.new()
	client._reserve_initialised = true
	client._magazine_size = 8
	client._ammo_in_mag = 8
	client._reserve_ammo = 40
	client._apply_snapshot([], [], {}, {}, {}, false, {}, {}, {"1": 4}, {"1": 9})
	assert_eq(client._ammo_in_mag, 4)
	assert_eq(client._reserve_ammo, 9)
	client.free()
	mission.free()
	_restore_gamestate(saved)


func test_enemy_ai_rules_roles_perception_cover_and_suppression() -> void:
	var service := ContentService.new()
	var gunner_def := service.get_enemy("german_machine_gunner")
	var leader_def := service.get_enemy("german_sergeant")
	var soldier_def := service.get_enemy("german_soldier")
	assert_eq(EnemyAIRules.role_for("german_soldier", soldier_def), EnemyAIRules.ROLE_INFANTRY)
	assert_eq(EnemyAIRules.role_for("german_sergeant", leader_def), EnemyAIRules.ROLE_LEADER)
	assert_eq(EnemyAIRules.role_for("german_machine_gunner", gunner_def), EnemyAIRules.ROLE_GUNNER)
	assert_eq(EnemyAIRules.role_for("unknown_soldier", {}), EnemyAIRules.ROLE_INFANTRY)
	var gunner_profile := EnemyAIRules.role_profile("german_machine_gunner", gunner_def)
	assert_eq(str(gunner_profile["role"]), EnemyAIRules.ROLE_GUNNER)
	assert_in_delta(float(gunner_profile["preferred_range"]), 18.0, 0.0001)
	assert_in_delta(float(gunner_profile["cover_radius"]), 7.5, 0.0001)
	assert_in_delta(float(gunner_profile["fov_degrees"]), 180.0, 0.0001)
	assert_eq(str(gunner_profile["squad_role"]), EnemyAIRules.SQUAD_ROLE_SUPPORT)
	assert_in_delta(float(gunner_profile["hearing_range"]), 42.0, 0.0001)
	assert_in_delta(float(gunner_profile["perception_gain"]), 0.9, 0.0001)
	assert_eq(EnemyAIRules.squad_role_for("german_sergeant", leader_def), EnemyAIRules.SQUAD_ROLE_LEADER)
	assert_eq(EnemyAIRules.squad_role_for("german_soldier", soldier_def), EnemyAIRules.SQUAD_ROLE_ASSAULT)
	assert_greater(
		EnemyAIRules.cover_hold_seconds("german_machine_gunner", gunner_def),
		EnemyAIRules.cover_hold_seconds("german_sergeant", leader_def)
	)

	# FOV cone and LOS gating.
	var forward := Vector3(0.0, 0.0, -1.0)
	assert_true(EnemyAIRules.in_view_cone(forward, Vector3(0.0, 0.0, -5.0), 180.0, 5.0))
	assert_false(EnemyAIRules.in_view_cone(forward, Vector3(0.0, 0.0, 5.0), 180.0, 5.0))
	assert_true(EnemyAIRules.in_view_cone(forward, Vector3(0.0, 0.0, 2.0), 90.0, 2.0), "close awareness ignores rear cone")
	assert_true(EnemyAIRules.can_perceive(forward, Vector3(0.0, 0.0, -5.0), 5.0, 40.0, 180.0, true))
	assert_false(EnemyAIRules.can_perceive(forward, Vector3(0.0, 0.0, -5.0), 5.0, 40.0, 180.0, false))
	assert_false(EnemyAIRules.can_perceive(forward, Vector3(0.0, 0.0, -50.0), 50.0, 40.0, 180.0, true))

	# Deterministic perception transitions.
	var seen := EnemyAIRules.perception_step(EnemyAIRules.STATE_PATROL, 0.0, 0.016, true, 8.0, 40.0, 0.0, false)
	assert_eq(str(seen["state"]), EnemyAIRules.STATE_ALERT)
	var reacting := EnemyAIRules.perception_step(EnemyAIRules.STATE_ALERT, 0.1, 0.1, true, 8.0, 40.0, 0.0, false)
	assert_eq(str(reacting["state"]), EnemyAIRules.STATE_ALERT)
	var engaged := EnemyAIRules.perception_step(EnemyAIRules.STATE_ALERT, 0.5, 0.1, true, 8.0, 40.0, 0.0, false)
	assert_eq(str(engaged["state"]), EnemyAIRules.STATE_ENGAGE)
	assert_true(bool(engaged["engaged"]))
	var lost := EnemyAIRules.perception_step(EnemyAIRules.STATE_ENGAGE, 0.1, 0.1, false, 8.0, 40.0, 0.0, false)
	assert_eq(str(lost["state"]), EnemyAIRules.STATE_SEARCH)
	var searching := EnemyAIRules.perception_step(EnemyAIRules.STATE_SEARCH, 1.0, 0.5, false, 8.0, 40.0, 0.0, false)
	assert_eq(str(searching["state"]), EnemyAIRules.STATE_SEARCH)
	var give_up := EnemyAIRules.perception_step(EnemyAIRules.STATE_SEARCH, 5.9, 0.2, false, 8.0, 40.0, 0.0, false)
	assert_eq(str(give_up["state"]), EnemyAIRules.STATE_PATROL)
	var alerted_search := EnemyAIRules.perception_step(EnemyAIRules.STATE_ENGAGE, 0.0, 0.1, false, 8.0, 40.0, 4.0, false)
	assert_eq(str(alerted_search["state"]), EnemyAIRules.STATE_SEARCH)
	var suppressed := EnemyAIRules.perception_step(EnemyAIRules.STATE_ENGAGE, 0.0, 0.1, true, 8.0, 40.0, 0.0, true)
	assert_eq(str(suppressed["state"]), EnemyAIRules.STATE_REGROUP)
	assert_true(bool(suppressed["regrouping"]))
	var recovered := EnemyAIRules.perception_step(EnemyAIRules.STATE_REGROUP, 0.0, 0.1, true, 8.0, 40.0, 0.0, false)
	assert_eq(str(recovered["state"]), EnemyAIRules.STATE_ALERT)
	var dead := EnemyAIRules.perception_step(EnemyAIRules.STATE_ENGAGE, 0.0, 0.1, true, 8.0, 40.0, 0.0, false, false)
	assert_eq(str(dead["state"]), EnemyAIRules.STATE_DEAD)

	# Role-specific movement behavior.
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_GUNNER, EnemyAIRules.STATE_ENGAGE, false, 1.0, false, 10.0, 18.0),
		EnemyAIRules.BEHAVIOR_SUPPRESS
	)
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_LEADER, EnemyAIRules.STATE_ENGAGE, false, 1.0, false, 20.0, 14.0),
		EnemyAIRules.BEHAVIOR_ADVANCE
	)
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_LEADER, EnemyAIRules.STATE_ENGAGE, false, 1.0, false, 10.0, 14.0),
		EnemyAIRules.BEHAVIOR_FLANK
	)
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_INFANTRY, EnemyAIRules.STATE_ENGAGE, false, 1.0, true, 9.0, 12.0),
		EnemyAIRules.BEHAVIOR_PEEK
	)
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_INFANTRY, EnemyAIRules.STATE_ENGAGE, true, 0.8, true, 9.0, 12.0),
		EnemyAIRules.BEHAVIOR_REGROUP
	)
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_INFANTRY, EnemyAIRules.STATE_ENGAGE, true, 0.2, false, 9.0, 12.0),
		EnemyAIRules.BEHAVIOR_WITHDRAW
	)
	assert_eq(
		EnemyAIRules.movement_behavior(EnemyAIRules.ROLE_INFANTRY, EnemyAIRules.STATE_PATROL, false, 1.0, false, 9.0, 12.0),
		EnemyAIRules.BEHAVIOR_PATROL
	)

	# Deterministic local cover candidates and selection.
	var origin := Vector3(4.0, 1.0, -2.0)
	var threat := Vector3(4.0, 1.0, -20.0)
	var candidates_a := EnemyAIRules.cover_candidates(origin, threat, 6.0)
	var candidates_b := EnemyAIRules.cover_candidates(origin, threat, 6.0)
	assert_eq(candidates_a.size(), EnemyAIRules.COVER_CANDIDATE_COUNT)
	assert_eq(candidates_a, candidates_b)
	for candidate in candidates_a:
		assert_in_delta(candidate.y, origin.y, 0.0001)
		var step := Vector3(candidate.x - origin.x, 0.0, candidate.z - origin.z).length()
		assert_true(step > 3.0 and step <= 8.0, "cover candidate stays near the local post")
	var flags: Array = []
	for i in range(candidates_a.size()):
		flags.append(i == 3 or i == 6)
	var chosen := EnemyAIRules.choose_cover_index(candidates_a, flags, origin, 12.0)
	assert_eq(chosen, 3, "nearest blocked local cover point wins")
	flags[3] = false
	assert_eq(EnemyAIRules.choose_cover_index(candidates_a, flags, origin, 12.0), 6)
	flags[6] = false
	assert_eq(EnemyAIRules.choose_cover_index(candidates_a, flags, origin, 12.0), -1, "no unblocked cover falls back safely")
	assert_eq(EnemyAIRules.choose_cover_index(candidates_a, [true], origin, 0.2), -1, "far cover outside step budget ignored")

	# Leader comms alert only nearby living allies, deterministically sorted.
	var allies: Array = [
		{"index": 3, "pos": Vector3(30.0, 0.0, 0.0)},
		{"index": 2, "pos": Vector3(6.0, 0.0, 0.0)},
		{"index": 1, "pos": Vector3(1.0, 0.0, 0.0)},
	]
	assert_eq(EnemyAIRules.leader_alert_allies(1, Vector3.ZERO, allies), [2])

	# Suppression effect scaling and hit reactions.
	assert_greater(EnemyCombatRules.hit_flinch_seconds("head"), EnemyCombatRules.hit_flinch_seconds("torso"))
	assert_greater(EnemyCombatRules.hit_flinch_seconds("torso"), 0.0)
	assert_greater(EnemyCombatRules.suppression_seconds("head", 20), EnemyCombatRules.suppression_seconds("arm", 20))
	assert_greater(EnemyCombatRules.suppression_seconds("torso", 60), EnemyCombatRules.suppression_seconds("torso", 10))
	assert_less(
		EnemyAIRules.suppression_effect(EnemyAIRules.ROLE_GUNNER, "torso", 3.0),
		EnemyAIRules.suppression_effect(EnemyAIRules.ROLE_INFANTRY, "torso", 3.0),
		"MG gunners are more resistant to suppression"
	)
	assert_eq(EnemyAIRules.hit_zone_behavior("head"), "head_stagger")
	assert_eq(EnemyAIRules.hit_zone_behavior("arm"), "arm_falter")
	assert_eq(EnemyAIRules.hit_zone_behavior("leg"), "leg_stagger")
	assert_eq(EnemyAIRules.hit_zone_behavior("torso"), "torso_flinch")
	var miss_a := EnemyCombatRules.miss_target(Vector3(0.0, 1.0, 0.0), forward, 2)
	var miss_b := EnemyCombatRules.miss_target(Vector3(0.0, 1.0, 0.0), forward, 2)
	assert_eq(miss_a, miss_b)
	assert_true(bool(miss_a["whiz"]))
	assert_true((miss_a["point"] as Vector3).distance_to(Vector3(0.0, 1.0, 0.0)) <= EnemyCombatRules.WHIZ_BY_RADIUS + 0.001)
	assert_true(EnemyCombatRules.whiz_by_feedback_ready(0.0))
	assert_false(EnemyCombatRules.whiz_by_feedback_ready(0.1))


func test_mission_enemy_roles_perception_cover_suppression_and_comms() -> void:
	var saved := _save_gamestate()
	var mission: Variant = MissionScript.new()
	mission._mission_def = ContentService.new().get_mission("wwii_patrol")
	mission._ensure_layout()
	mission._spawn_enemy(0, Vector3(0.0, 1.0, 0.0), "german_machine_gunner")
	mission._spawn_enemy(1, Vector3(20.0, 1.0, 0.0), "german_sergeant")
	mission._spawn_enemy(2, Vector3(25.0, 1.0, 0.0), "german_soldier")
	mission._spawn_enemy(3, Vector3(50.0, 1.0, 0.0), "german_soldier")
	var gunner: Dictionary = mission._enemy_by_index(0)
	var leader: Dictionary = mission._enemy_by_index(1)
	var near_ally: Dictionary = mission._enemy_by_index(2)
	var far_ally: Dictionary = mission._enemy_by_index(3)
	assert_eq(str(gunner.get("ai_role", "")), EnemyAIRules.ROLE_GUNNER)
	assert_eq(str(leader.get("ai_role", "")), EnemyAIRules.ROLE_LEADER)
	assert_eq(str(near_ally.get("ai_role", "")), EnemyAIRules.ROLE_INFANTRY)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_PATROL)
	assert_in_delta(float((gunner.get("ai_profile", {}) as Dictionary).get("preferred_range", 0.0)), 18.0, 0.0001)
	# The rig faces +Z; visual discovery now progresses from suspicion to alert to engage.
	var gunner_node := gunner.get("node") as CharacterBody3D
	gunner_node.rotation.y = 0.0
	var pos := Vector3(0.0, 1.0, 0.0)
	var front := Vector3(0.0, 1.0, 6.0)
	mission._update_enemy_perception(gunner, gunner_node, pos, front, true, 0.016)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_PATROL, "one brief frame must not instantly identify")
	for i in range(3):
		mission._update_enemy_perception(gunner, gunner_node, pos, front, true, 0.1)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_SUSPICIOUS, "a partial glimpse raises suspicion first")
	for i in range(18):
		mission._update_enemy_perception(gunner, gunner_node, pos, front, true, 0.1)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_ENGAGE)
	assert_true(bool(gunner.get("ai_state", "") == EnemyAIRules.STATE_ENGAGE))
	assert_eq(Vector3(gunner.get("last_seen_pos", Vector3.ZERO)), front)
	# Player behind the gunner leaves the FOV cone; contact breaks into search.
	for i in range(12):
		mission._update_enemy_perception(gunner, gunner_node, pos, Vector3(0.0, 1.0, -8.0), true, 0.1)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_SEARCH)
	assert_eq(Vector3(gunner.get("last_seen_pos", Vector3.ZERO)), front, "search remembers the last known position")
	# Suppression forces regroup and decays over time.
	gunner["suppressed_timer"] = 2.0
	mission._update_enemy_perception(gunner, gunner_node, pos, Vector3(0.0, 1.0, -8.0), true, 0.016)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_REGROUP)
	assert_true(float(gunner.get("suppressed_timer", 0.0)) > 0.0)
	gunner["suppressed_timer"] = 0.0
	gunner["awareness"] = 0.8
	mission._update_enemy_perception(gunner, gunner_node, pos, front, true, 0.016)
	assert_eq(str(gunner.get("ai_state", "")), EnemyAIRules.STATE_ALERT)

	# Cover/withdraw behavior is deterministic and bounded by the local leash.
	gunner["health"] = 10
	gunner["max_health"] = 45
	gunner["suppressed_timer"] = 2.0
	gunner["cover_valid"] = true
	gunner["cover_pos"] = Vector3(-3.0, 1.0, 0.0)
	gunner["home"] = Vector3(0.0, 0.0, 0.0)
	gunner["leash_center"] = Vector3(0.0, 0.0, 0.0)
	gunner["leash_radius"] = 56.0
	gunner["aggro_radius"] = 32.0
	gunner["aggro"] = true
	var withdraw: Dictionary = mission._enemy_intent(gunner, pos, front, true, 0.5)
	assert_eq(str(withdraw.get("behavior", "")), EnemyAIRules.BEHAVIOR_WITHDRAW)
	assert_less((withdraw.get("desired", Vector3.ZERO) as Vector3).x, -0.5, "wounded suppressed gunner withdraws to local cover")
	gunner["health"] = 40
	var regroup: Dictionary = mission._enemy_intent(gunner, pos, front, true, 0.5)
	assert_eq(str(regroup.get("behavior", "")), EnemyAIRules.BEHAVIOR_REGROUP)
	assert_less((regroup.get("desired", Vector3.ZERO) as Vector3).x, -0.4)
	gunner["suppressed_timer"] = 0.0
	gunner["cover_valid"] = false
	var suppress_intent: Dictionary = mission._enemy_intent(gunner, pos, front, true, 0.5)
	assert_eq(str(suppress_intent.get("behavior", "")), EnemyAIRules.BEHAVIOR_SUPPRESS)
	assert_less((suppress_intent.get("desired", Vector3.ZERO) as Vector3).length(), 0.6)
	# Without world geometry cover probing safely reports no cover (no NavMesh).
	mission._assign_enemy_cover(gunner, pos, front, mission._enemy_profile(gunner))
	assert_false(bool(gunner.get("cover_valid", true)), "headless/no-world cover probe fails closed")

	# Suppressed or non-engaged enemies hold fire; released engage state aims.
	gunner["alive"] = true
	gunner["health"] = 45
	gunner["ai_state"] = EnemyAIRules.STATE_ENGAGE
	gunner["suppressed_timer"] = 1.0
	gunner["fire_cooldown"] = 0.0
	gunner["aiming"] = false
	mission._player_state_by_peer[1] = "alive"
	var dummy_player := CharacterBody3D.new()
	dummy_player.position = Vector3.ZERO
	mission.add_child(dummy_player)
	mission._player = dummy_player
	mission._update_enemy_attack(gunner, gunner_node, pos, 6.0, Vector3(0.0, 0.0, 1.0), true, 0.016)
	assert_false(bool(gunner.get("aiming", false)), "suppressed enemy cannot aim/fire")
	gunner["suppressed_timer"] = 0.0
	mission._update_enemy_attack(gunner, gunner_node, pos, 6.0, Vector3(0.0, 0.0, 1.0), true, 0.016)
	assert_true(bool(gunner.get("aiming", false)), "unsuppressed engaged enemy begins aim telegraph")

	# Leader comms alert nearby allies, never distant ones.
	var leader_node := leader.get("node") as CharacterBody3D
	leader_node.rotation.y = 0.0
	near_ally["alert_timer"] = 0.0
	far_ally["alert_timer"] = 0.0
	near_ally["awareness"] = 0.0
	far_ally["awareness"] = 0.0
	var leader_pos := Vector3(20.0, 1.0, 0.0)
	for i in range(4):
		mission._update_enemy_perception(leader, leader_node, leader_pos, Vector3(20.0, 1.0, 8.0), true, 0.1)
	assert_greater(float(near_ally.get("alert_timer", 0.0)), 0.0, "leader alerts nearby squadmate")
	assert_greater(float(near_ally.get("awareness", 0.0)), 0.0, "leader callout shares contact awareness")
	assert_in_delta(float(far_ally.get("alert_timer", 0.0)), 0.0, 0.0001, "leader comms stay local")
	assert_greater(float(leader.get("comm_cooldown", 0.0)), 0.0)

	# Hit reactions stagger/suppress with fallback feedback; death spawns corpse.
	mission._apply_enemy_damage_with_zone(2, 30, true, 15, "arm")
	assert_greater(float(near_ally.get("suppressed_timer", 0.0)), 0.0)
	assert_greater_equal(float(near_ally.get("hit_t", 0.0)), EnemyCombatRules.HIT_FLINCH_LIMB - 0.0001)
	assert_greater(float(near_ally.get("stagger_timer", 0.0)), 0.0)
	assert_eq(str(near_ally.get("hit_reaction", "")), "arm_falter")
	var near_label := near_ally.get("label") as Label3D
	assert_is_not_null(near_label)
	if near_label != null:
		assert_true(near_label.text.contains("[INF"))
		assert_true(near_label.text.contains("HP 30/60"))
	var near_corpses_before := 0
	for child in mission.get_children():
		if str(child.name).begins_with("Corpse"):
			near_corpses_before += 1
	mission._apply_enemy_damage_with_zone(2, 0, false, 30, "head")
	assert_eq(str(near_ally.get("ai_state", "")), EnemyAIRules.STATE_DEAD)
	assert_eq(str(near_ally.get("death_reaction", "")), "head_stagger")
	assert_false((near_ally.get("node") as Node3D).visible)
	var near_corpses_after := 0
	for child in mission.get_children():
		if str(child.name).begins_with("Corpse"):
			near_corpses_after += 1
	assert_greater(near_corpses_after, near_corpses_before, "death reaction falls back to corpse fallback")
	mission.free()
	_restore_gamestate(saved)


func test_missed_enemy_shot_whiz_by_and_suppression_feedback() -> void:
	var saved := _save_gamestate()
	var merc := _setup_merc("vanguard")
	var mission: Variant = MissionScript.new()
	mission._build_hud()
	mission._player_state_by_peer[1] = "alive"
	var player := CharacterBody3D.new()
	player.position = Vector3.ZERO
	mission.add_child(player)
	mission._player = player
	var probe := RandomNumberGenerator.new()
	var miss_seed := 0
	for candidate in range(1, 200):
		probe.seed = candidate
		if probe.randf() > 0.85:
			miss_seed = candidate
			break
	assert_greater(miss_seed, 0)
	mission._rng.seed = miss_seed
	var enemy := {
		"index": 0,
		"id": "german_soldier",
		"name": "German Infantry",
		"attack_range": 8.0,
		"damage": 10,
		"muzzle": null,
	}
	mission._enemy_fire_shot(enemy, Vector3(0.0, 1.0, -6.0), 6.0, Vector3(0.0, 0.0, 1.0))
	assert_eq(str(mission._hit_feedback), "", "miss must not use hit feedback text")
	assert_eq(GameState.mission_hp, 100, "whiz-by miss deals no damage")
	assert_eq(mission._suppression_events, 1)
	assert_true(mission._hud.active_event_texts().has(EnemyCombatRules.WHIZ_BY_TEXT))
	var matching_events := 0
	for text_value in mission._hud.active_event_texts():
		if text_value == EnemyCombatRules.WHIZ_BY_TEXT:
			matching_events += 1
	assert_eq(matching_events, 1)
	mission._rng.seed = miss_seed
	mission._enemy_fire_shot(enemy, Vector3(0.0, 1.0, -6.0), 6.0, Vector3(0.0, 0.0, 1.0))
	assert_eq(mission._suppression_events, 2)
	matching_events = 0
	for text_value in mission._hud.active_event_texts():
		if text_value == EnemyCombatRules.WHIZ_BY_TEXT:
			matching_events += 1
	assert_eq(matching_events, 1, "whiz-by feed entry dedupes while on cooldown")
	mission._update_feedback_fx(EnemyCombatRules.WHIZ_BY_EVENT_COOLDOWN + 0.01)
	assert_in_delta(mission._suppression_feedback_timer, 0.0, 0.001)
	mission.free()
	_restore_gamestate(saved)
