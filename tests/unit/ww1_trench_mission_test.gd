extends "res://tests/framework/test_case.gd"

## Headless deterministic tests for the WW1 trench mission rules, mission
## snapshots, sector loop integration (assault/defense, both sides), heavy-sim
## movement/stamina, weapon cycle/bolt/reload/ammo, player vitals/no friendly
## fire/bleed-out, enemy roster/hit math and runtime file/scene contracts.

const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")
const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")

const SECTOR_PATH := "res://game/data/eras/ww1/sector_ancre_juniper.json"
const MISSIONS_PATH := "res://game/data/eras/ww1/missions_ww1.json"
const ENEMIES_PATH := "res://game/data/enemies.json"
const BRITISH := "british_commonwealth"
const GERMAN := "german_empire"


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "expected JSON object at %s" % path)
	return parsed as Dictionary if parsed is Dictionary else {}


func _sector() -> Dictionary:
	return _json(SECTOR_PATH)


func _mission(mission_id: String) -> Dictionary:
	var missions: Dictionary = _json(MISSIONS_PATH).get("missions", {}) as Dictionary
	return missions.get(mission_id, {}) as Dictionary


func _enemies() -> Dictionary:
	return _json(ENEMIES_PATH)


func _new_sector(mission_id: String, side: String, seed_value: int = 1916) -> RefCounted:
	var value: Variant = WW1SectorRules.sector_state_from_data(_sector(), _mission(mission_id), side, seed_value)
	assert_true(value is RefCounted, "sector state should be created")
	if value is Dictionary:
		assert_false(true, "sector state error: %s" % str((value as Dictionary).get("error", "")))
		return null
	return value as RefCounted


func test_rules_side_mirroring_weapon_profiles_and_ammo_plan() -> void:
	assert_eq(Rules.opponent(BRITISH), GERMAN)
	assert_eq(Rules.opponent(GERMAN), BRITISH)
	assert_eq(Rules.opponent("unknown"), "")
	assert_true(Rules.is_known_side(BRITISH))
	assert_false(Rules.is_known_side(""))
	assert_false(Rules.is_mirrored(BRITISH, BRITISH))
	assert_true(Rules.is_mirrored(GERMAN, BRITISH))
	var p_brit: Vector2 = Rules.player_to_world(12.5, -7.5, BRITISH, BRITISH)
	assert_in_delta(p_brit.x, 12.5, 1e-6)
	assert_in_delta(p_brit.y, -7.5, 1e-6)
	var p_ger: Vector2 = Rules.player_to_world(12.5, -7.5, GERMAN, BRITISH)
	assert_in_delta(p_ger.x, -12.5, 1e-6)
	assert_in_delta(p_ger.y, 7.5, 1e-6)
	var back: Vector2 = Rules.world_to_player(p_ger.x, p_ger.y, GERMAN, BRITISH)
	assert_in_delta(back.x, 12.5, 1e-6)
	assert_in_delta(back.y, -7.5, 1e-6)
	assert_in_delta(Rules.yaw_player_to_world(30.0, GERMAN, BRITISH), 210.0, 1e-6)
	assert_in_delta(Rules.yaw_player_to_world(30.0, BRITISH, BRITISH), 30.0, 1e-6)
	assert_in_delta(Rules.yaw_player_to_world(-30.0, GERMAN, BRITISH), 150.0, 1e-6)
	var clamped: Vector2 = Rules.clamp_to_arena(500.0, -900.0)
	assert_in_delta(clamped.x, Rules.ARENA_MAX_X, 1e-6)
	assert_in_delta(clamped.y, Rules.ARENA_MIN_Z, 1e-6)
	assert_eq(str(Rules.FACTION_FOLDER[BRITISH]), "british")
	assert_eq(str(Rules.PRIMARY_WEAPON[BRITISH]), "smle_no1_mk3")
	assert_eq(str(Rules.PRIMARY_WEAPON[GERMAN]), "gewehr_98")
	assert_eq(str(Rules.GRENADE_WEAPON[BRITISH]), "mills_no5")
	assert_eq(str(Rules.GRENADE_WEAPON[GERMAN]), "stielhandgranate_m1917")
	assert_eq(Rules.weapon_capacity("smle_no1_mk3"), 10)
	assert_eq(Rules.weapon_reserve("smle_no1_mk3"), 40)
	assert_eq(Rules.weapon_capacity("gewehr_98"), 5)
	assert_eq(Rules.weapon_reserve("gewehr_98"), 30)
	assert_eq(Rules.weapon_capacity("unknown_weapon"), 10)
	var prof: Dictionary = Rules.weapon_profile("gewehr_98")
	assert_eq(str(prof["audio_prefix"]), "gew98")
	prof["capacity"] = 99
	assert_eq(Rules.weapon_capacity("gewehr_98"), 5)
	var plan: Dictionary = Rules.reload_reserve_plan(40, 3, 10)
	assert_eq(int(plan["loaded"]), 7)
	assert_eq(int(plan["rounds_after"]), 10)
	assert_eq(int(plan["reserve_after"]), 33)
	var partial: Dictionary = Rules.reload_reserve_plan(2, 6, 10)
	assert_eq(int(partial["loaded"]), 2)
	assert_eq(int(partial["rounds_after"]), 8)
	assert_eq(int(partial["reserve_after"]), 0)
	var empty: Dictionary = Rules.reload_reserve_plan(0, 0, 5)
	assert_eq(int(empty["loaded"]), 0)
	assert_eq(int(empty["rounds_after"]), 0)
	var over: Dictionary = Rules.reload_reserve_plan(50, 99, 10)
	assert_eq(int(over["loaded"]), 0)
	assert_eq(int(over["rounds_after"]), 10)
	assert_eq(Rules.enemy_lod_for_distance(0.0), 0)
	assert_eq(Rules.enemy_lod_for_distance(15.0), 0)
	assert_eq(Rules.enemy_lod_for_distance(15.1), 1)
	assert_eq(Rules.enemy_lod_for_distance(35.0), 1)
	assert_eq(Rules.enemy_lod_for_distance(35.1), 2)


func test_player_vitals_damage_ff_bleed_revive_no_regen_snapshot() -> void:
	var v: Rules.PlayerVitals = Rules.PlayerVitals.create(100.0, 12.0)
	assert_true(v.is_alive())
	assert_eq(v.max_health, 100.0)
	assert_eq(v.health, 100.0)
	var ff: Dictionary = v.apply_damage(30.0, BRITISH, BRITISH)
	assert_false(bool(ff["applied"]))
	assert_eq(str(ff["reason"]), "friendly_fire_disabled")
	assert_eq(v.health, 100.0)
	assert_eq(v.hit_count, 0)
	var invalid: Dictionary = v.apply_damage(0.0, GERMAN, BRITISH)
	assert_false(bool(invalid["applied"]))
	assert_eq(str(invalid["reason"]), "invalid_damage")
	var hit: Dictionary = v.apply_damage(40.0, GERMAN, BRITISH)
	assert_true(bool(hit["applied"]))
	assert_eq(v.health, 60.0)
	assert_false(v.downed)
	assert_eq(v.hit_count, 1)
	assert_eq(v.damage_taken, 40.0)
	var tick_res: Dictionary = v.tick(5.0)
	assert_false(bool(tick_res["bled_out"]))
	assert_eq(v.health, 60.0, "no passive regeneration")
	var down: Dictionary = v.apply_damage(70.0, GERMAN, BRITISH)
	assert_true(bool(down["downed"]))
	assert_true(bool(down["newly_downed"]))
	assert_true(v.downed)
	assert_eq(v.health, 0.0)
	assert_eq(v.bleed_timer, 12.0)
	var down_hit: Dictionary = v.apply_damage(10.0, GERMAN, BRITISH)
	assert_true(bool(down_hit["applied"]))
	assert_eq(v.bleed_timer, 12.0, "bleed timer unchanged while already downed")
	var t1: Dictionary = v.tick(11.0)
	assert_false(bool(t1["dead"]))
	assert_in_delta(v.bleed_timer, 1.0, 1e-6)
	var t2: Dictionary = v.tick(1.5)
	assert_true(bool(t2["bled_out"]))
	assert_true(v.dead)
	assert_false(v.is_alive())
	var dead_dmg: Dictionary = v.apply_damage(10.0, GERMAN, BRITISH)
	assert_false(bool(dead_dmg["applied"]))
	assert_eq(str(dead_dmg["reason"]), "dead")
	assert_false(v.revive(35.0))
	var v2: Rules.PlayerVitals = Rules.PlayerVitals.create(100.0, 12.0)
	v2.apply_damage(150.0, GERMAN, BRITISH)
	assert_true(v2.downed)
	assert_true(v2.revive(35.0))
	assert_eq(v2.health, 35.0)
	assert_false(v2.downed)
	assert_eq(v2.bleed_timer, 0.0)
	assert_eq(v2.revives, 1)
	assert_false(v2.revive(50.0))
	var snap: Dictionary = v2.snapshot()
	assert_eq(str(snap["schema"]), Rules.VITALS_SNAPSHOT_SCHEMA)
	var restored_v: Variant = Rules.PlayerVitals.from_snapshot(snap)
	assert_true(restored_v is Rules.PlayerVitals)
	if restored_v is Rules.PlayerVitals:
		var rv: Rules.PlayerVitals = restored_v as Rules.PlayerVitals
		assert_eq(rv.health, 35.0)
		assert_eq(rv.revives, 1)
		assert_false(rv.downed)
	var bad: Variant = Rules.PlayerVitals.from_snapshot({"schema": "wrong"})
	assert_true(bad is Dictionary and (bad as Dictionary).has("error"))


func test_enemy_rosters_waves_probe_schedule_and_hit_math() -> void:
	var strong: Array = Rules.defender_archetype_roster("strongpoint", 6)
	assert_eq(strong.size(), 6)
	# strongpoint pattern cycles through its roster, so 6 defenders draw first 6 slots
	assert_true(strong.has("rifleman") and strong.has("bomber") and strong.has("sniper") and strong.has("signaller"))
	var bay: Array = Rules.defender_archetype_roster("fire_bay", 3)
	assert_eq(bay.size(), 3)
	assert_eq(str(bay[0]), "rifleman")
	var unknown: Array = Rules.defender_archetype_roster("mystery", 0)
	assert_eq(unknown.size(), 1)
	var w0: Array = Rules.wave_archetypes(0, 4)
	var w0_again: Array = Rules.wave_archetypes(0, 4)
	assert_eq(w0, w0_again)
	assert_eq(w0.size(), 4)
	var w1: Array = Rules.wave_archetypes(1, 6)
	assert_eq(w1.size(), 6)
	assert_true(w1.has("bomber") or w0.has("bomber"))
	assert_true(w1.has("sergeant") or w1.has("mg_gunner"))
	var schedule: Array = Rules.defense_probe_schedule()
	assert_greater_equal(schedule.size(), 4)
	var roles: Array = []
	var last_t: float = -1.0
	var total: int = 0
	for ev_v in schedule:
		var ev: Dictionary = ev_v as Dictionary
		var t: float = float(ev.get("time_s", -1.0))
		var sz: int = int(ev.get("size", 0))
		assert_greater(t, last_t, "defense probes must escalate in time")
		assert_greater(sz, 0)
		assert_true(str(ev.get("lane_role", "")) != "")
		assert_true(str(ev.get("target_role", "")) != "")
		roles.append(str(ev.get("target_role", "")))
		last_t = t
		total += sz
	assert_true(roles.has("front_bay_1"))
	assert_true(roles.has("front_traverse"))
	assert_true(roles.has("front_strongpoint"))
	assert_true(roles.has("front_line"))
	assert_greater_equal(total, 14, "defense should apply sustained escalating pressure")
	assert_eq(str((schedule[0] as Dictionary)["target_role"]), "front_bay_1")
	assert_eq(int((schedule[0] as Dictionary)["size"]), 3)
	(schedule[0] as Dictionary)["size"] = 99
	assert_eq(int((Rules.defense_probe_schedule()[0] as Dictionary)["size"]), 3, "schedule must be defensively copied")
	var enemies: Dictionary = _enemies()
	var rifle: Dictionary = enemies["german_rifleman"] as Dictionary
	var sniper: Dictionary = enemies["german_sniper"] as Dictionary
	var close_c: float = Rules.enemy_hit_chance(rifle, 12.0, false, false, false, 1.5)
	var far_c: float = Rules.enemy_hit_chance(rifle, 52.0, false, false, false, 1.5)
	assert_greater(close_c, far_c)
	assert_less_equal(close_c, 0.90)
	var exposed_c: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 1.2, true)
	var covered_c: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 1.2, false)
	assert_greater(exposed_c, covered_c, "exposed top/open target takes more accurate return fire")
	assert_less_equal(exposed_c, 0.92)
	assert_greater_equal(far_c, 0.03)
	var crouch_c: float = Rules.enemy_hit_chance(rifle, 20.0, true, false, false, 1.0)
	var stand_c: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 1.0)
	assert_less(crouch_c, stand_c)
	var sprint_c: float = Rules.enemy_hit_chance(rifle, 20.0, false, true, true, 1.0)
	var still_c: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 1.0)
	assert_less(sprint_c, still_c)
	var early_c: float = Rules.enemy_hit_chance(rifle, 20.0, false, false, false, 0.1)
	assert_less(early_c, stand_c)
	var sniper_c: float = Rules.enemy_hit_chance(sniper, 30.0, false, false, false, 1.4)
	var rifle_long: float = Rules.enemy_hit_chance(rifle, 30.0, false, false, false, 1.4)
	assert_greater(sniper_c, rifle_long)
	assert_true(Rules.roll_enemy_shot(0.5, 0.49))
	assert_false(Rules.roll_enemy_shot(0.5, 0.5))
	assert_false(Rules.roll_enemy_shot(0.0, 0.0))
	assert_greater(Rules.player_damage_for_hit(rifle), 10)
	assert_less_equal(Rules.enemy_health(rifle), 200.0)
	assert_greater(Rules.enemy_speed(rifle), 1.0)
	var smle_torso: int = Rules.player_hit_damage("smle_no1_mk3", "torso", 20.0, 0.5)
	var smle_head: int = Rules.player_hit_damage("smle_no1_mk3", "head", 20.0, 0.5)
	var smle_leg: int = Rules.player_hit_damage("smle_no1_mk3", "leg", 20.0, 0.5)
	assert_greater(smle_head, smle_torso)
	assert_greater(smle_torso, smle_leg)
	assert_greater(smle_leg, 0)
	assert_greater(Rules.player_hit_damage("smle_no1_mk3", "torso", 5.0, 1.0), Rules.player_hit_damage("smle_no1_mk3", "torso", 140.0, 1.0))
	assert_greater(Rules.player_hit_damage("gewehr_98", "torso", 20.0, 0.5), 0)


func _step_until(state: RefCounted, predicate: Callable, max_seconds: float, dt: float = 0.1) -> float:
	var t: float = 0.0
	while t < max_seconds:
		if bool(predicate.call()):
			return t
		state.call("step", dt)
		t += dt
	return -1.0


func _drive_assault_to_victory(side: String) -> Dictionary:
	var state: RefCounted = _new_sector("ww1_over_the_top", side, 1916)
	assert_eq(str(state.call("phase")), "prep")
	var enemy_side: String = Rules.opponent(side)
	var enemy_prefix: String = "german" if enemy_side == GERMAN else "british"
	var wire_north: String = "%s_wire_north" % enemy_prefix
	var wire_south: String = "%s_wire_south" % enemy_prefix
	var spawn: Dictionary = state.call("spawn_anchor")
	var spawn_pos: Array = spawn["pos"] as Array
	assert_in_delta(float(spawn_pos[0]), 0.0, 1e-6)
	assert_in_delta(float(spawn_pos[1]), 130.0, 1e-6)
	assert_eq(str(state.call("wire_status", wire_north)), "pending")
	assert_eq(str(state.call("wire_status", wire_south)), "intact")
	var out := {"side": side}
	state.call("step", 50.0)
	assert_eq(str(state.call("phase")), "barrage")
	assert_true(bool(state.call("barrage_active")))
	state.call("step", 4.0)
	assert_eq(str(state.call("wire_status", wire_north)), "pending")
	assert_greater(float(state.call("barrage_line_m")), 25.0)
	var t_assault: float = _step_until(state, func(): return str(state.call("phase")) == "assault", 200.0)
	assert_greater_equal(t_assault, 0.0, "barrage should lift into assault")
	assert_eq(str(state.call("wire_status", wire_north)), "open")
	var objectives: Array = state.get("objectives") as Array
	assert_eq(objectives.size(), 5)
	# Busy/cancel check on first node action.
	var first_node_id: String = str((objectives[0] as Dictionary)["target_id"])
	var begin_first: Dictionary = state.call("begin_node_action", first_node_id)
	assert_true(bool(begin_first["ok"]))
	var busy: Dictionary = state.call("begin_node_action", str((objectives[2] as Dictionary)["target_id"]))
	assert_false(bool(busy["ok"]))
	assert_eq(str(busy["reason"]), "busy")
	var cancel_res: Dictionary = state.call("cancel_action")
	assert_true(bool(cancel_res["ok"]))
	# Clear each node objective in order with exact clear_seconds.
	for obj_v in objectives:
		var obj: Dictionary = obj_v as Dictionary
		if str(obj["kind"]) == "bomb_dugout" or str(obj["kind"]) == "capture_strongpoint":
			continue
		var tid: String = str(obj["target_id"])
		var res: Dictionary = state.call("begin_node_action", tid)
		assert_true(bool(res["ok"]), "node action %s accepted" % tid)
		var dur: float = float(res["duration"])
		state.call("step", dur - 0.05)
		assert_false(bool(state.call("objective_done", obj)), "not done before duration")
		state.call("step", 0.1)
		assert_true(bool(state.call("objective_done", obj)), "objective %s done" % tid)
	# Wire cutting on intact south enemy belt (player already past barrage phase).
	var cut_res: Dictionary = state.call("begin_wire_cut", wire_south)
	assert_true(bool(cut_res["ok"]))
	state.call("step", 8.9)
	assert_eq(str(state.call("wire_status", wire_south)), "intact")
	state.call("step", 0.2)
	assert_eq(str(state.call("wire_status", wire_south)), "open")
	# Bomb the dugout (plant + fuse).
	var dugout_obj: Dictionary = {}
	var strong_obj: Dictionary = {}
	for obj_v in objectives:
		var obj2: Dictionary = obj_v as Dictionary
		if str(obj2["kind"]) == "bomb_dugout":
			dugout_obj = obj2
		elif str(obj2["kind"]) == "capture_strongpoint":
			strong_obj = obj2
	var dug_id: String = str(dugout_obj["target_id"])
	var plant_res: Dictionary = state.call("begin_dugout_charge", dug_id)
	assert_true(bool(plant_res["ok"]))
	state.call("step", 2.9)
	assert_eq(str(state.call("dugout_status", dug_id)), "intact")
	state.call("step", 0.2)
	assert_eq(str(state.call("dugout_status", dug_id)), "charge_planted")
	state.call("step", 3.1)
	assert_eq(str(state.call("dugout_status", dug_id)), "destroyed")
	assert_true(bool(state.call("objective_done", dugout_obj)))
	# Capture the strongpoint (clear then capture with node_cleared mid-way).
	var strong_id: String = str(strong_obj["target_id"])
	var strong_res: Dictionary = state.call("begin_node_action", strong_id)
	assert_true(bool(strong_res["ok"]))
	state.call("step", 37.9)
	assert_false(bool(state.call("objective_done", strong_obj)))
	state.call("step", 0.2)
	assert_eq(str(state.call("node_status", strong_id)), "cleared")
	assert_false(bool(state.call("objective_done", strong_obj)))
	state.call("step", 12.1)
	assert_eq(str(state.call("node_status", strong_id)), "captured")
	assert_true(bool(state.call("objectives_complete")))
	# Consolidate -> counterattack warning -> waves.
	var events: Array = state.call("step", 0.1)
	assert_eq(str(state.call("phase")), "consolidate")
	state.call("step", 20.0)
	assert_eq(str(state.call("phase")), "counterattack")
	assert_eq(str(state.get("ca_state")), "warning")
	var snap_mid: Dictionary = state.call("snapshot")
	state.call("step", 24.5)
	assert_eq(int(state.get("waves_spawned")), 1)
	assert_eq((state.get("wave_picks") as Array).size(), 1)
	var snap_wave: Dictionary = state.call("snapshot")
	# Snapshot restore determinism across the wave timer.
	var restored_v: Variant = WW1SectorRules.sector_state_from_snapshot(snap_wave, (state.get("sector") as Dictionary), (state.get("mission") as Dictionary))
	assert_true(restored_v is RefCounted)
	var restored: RefCounted = restored_v as RefCounted
	state.call("step", 44.5)
	restored.call("step", 44.5)
	assert_eq(JSON.stringify(state.call("snapshot")), JSON.stringify(restored.call("snapshot")))
	assert_eq(int(state.get("waves_repelled")), 1)
	var seen_sizes: Array = []
	var t_ca: float = 0.0
	while t_ca < 300.0 and str(state.call("phase")) == "counterattack":
		state.call("step", 0.1)
		t_ca += 0.1
	assert_eq(str(state.call("phase")), "relief")
	assert_eq(int(state.get("waves_spawned")), 3)
	assert_eq(int(state.get("waves_repelled")), 3)
	state.call("step", 20.1)
	assert_eq(str(state.call("phase")), "relief")
	assert_false(bool(state.call("is_finished")), "relief alone must not complete the mission")
	assert_true(bool(state.call("extraction_ready")))
	var ext: Dictionary = state.call("complete_extraction")
	assert_true(bool(ext["ok"]))
	var end_events: Array = state.call("step", 0.0)
	assert_true(bool(state.call("is_finished")))
	assert_true(bool(state.call("is_victory")))
	assert_eq(str(state.get("outcome_reason")), "relief_handover")
	assert_true((end_events as Array).any(func(ev): return str((ev as Dictionary).get("name", "")) == "mission_ended"))
	out["waves_spawned"] = int(state.get("waves_spawned"))
	out["waves_repelled"] = int(state.get("waves_repelled"))
	out["snapshot_restore_equal"] = true
	return out


func test_sector_assault_loop_both_sides_and_snapshot() -> void:
	var brit: Dictionary = _drive_assault_to_victory(BRITISH)
	var ger: Dictionary = _drive_assault_to_victory(GERMAN)
	assert_eq(brit["waves_spawned"], 3)
	assert_eq(ger["waves_spawned"], 3)
	assert_eq(brit["waves_repelled"], 3)
	assert_eq(ger["waves_repelled"], 3)
	# Deterministic seeded wave picks for identical seed/side.
	var a: RefCounted = _new_sector("ww1_over_the_top", BRITISH, 77)
	var b: RefCounted = _new_sector("ww1_over_the_top", BRITISH, 77)
	a.call("step", 50.0)
	b.call("step", 50.0)
	assert_eq(JSON.stringify(a.call("step", 130.0)), JSON.stringify(b.call("step", 130.0)))
	assert_eq(JSON.stringify(a.call("snapshot")), JSON.stringify(b.call("snapshot")))


func test_sector_defense_win_breach_timeout_and_phase_timeout() -> void:
	# Defense victory both sides.
	for side in [BRITISH, GERMAN]:
		var state: RefCounted = _new_sector("ww1_stand_to", side, 1916)
		var objs: Array = state.get("objectives") as Array
		assert_eq(objs.size(), 3)
		assert_true(bool(state.call("objectives_complete")), "hold objectives start held")
		assert_eq(str(state.call("wire_status", "british_wire_north" if side == BRITISH else "german_wire_north")), "open")
		state.call("step", 60.0)
		assert_eq(str(state.call("phase")), "assault")
		state.call("step", 180.0)
		assert_eq(str(state.call("phase")), "consolidate")
		state.call("step", 90.0)
		assert_eq(str(state.call("phase")), "counterattack")
		state.call("step", 15.2)
		assert_eq(int(state.get("waves_spawned")), 1)
		var t: float = 0.0
		while t < 420.0 and str(state.call("phase")) == "counterattack":
			state.call("step", 0.2)
			t += 0.2
		assert_eq(str(state.call("phase")), "relief")
		assert_eq(int(state.get("waves_spawned")), 3)
		assert_eq(int(state.get("waves_repelled")), 3)
		state.call("step", 60.1)
		assert_eq(str(state.call("phase")), "relief")
		assert_false(bool(state.call("is_finished")))
		assert_true(bool(state.call("extraction_ready")))
		assert_true(bool((state.call("complete_extraction") as Dictionary)["ok"]))
		state.call("step", 0.0)
		assert_true(bool(state.call("is_victory")))
		assert_eq(str(state.get("outcome_reason")), "relief_handover")
		var again_ext: Dictionary = state.call("complete_extraction")
		assert_false(bool(again_ext["ok"]))
		assert_eq(str(again_ext["reason"]), "already_finished")
	# Defense breach loss on first node without all lost, then all lost.
	var breach: RefCounted = _new_sector("ww1_stand_to", BRITISH, 1916)
	var hold_id: String = str((breach.get("objectives") as Array)[0]["target_id"])
	var br1: Dictionary = breach.call("breach_node", hold_id)
	assert_true(bool(br1["ok"]))
	assert_false(bool(breach.call("is_finished")))
	var again: Dictionary = breach.call("breach_node", hold_id)
	assert_true(bool(again["ok"]))
	assert_eq(str(again["reason"]), "already_lost")
	var br_not: Dictionary = breach.call("breach_node", "german_front_bay_1")
	assert_false(bool(br_not["ok"]))
	assert_eq(str(br_not["reason"]), "not_defendable")
	var hold2: String = str((breach.get("objectives") as Array)[1]["target_id"])
	var hold3: String = str((breach.get("objectives") as Array)[2]["target_id"])
	breach.call("breach_node", hold2)
	assert_false(bool(breach.call("is_finished")))
	breach.call("breach_node", hold3)
	assert_true(bool(breach.call("is_loss")))
	assert_eq(str(breach.get("outcome_reason")), "line_breached")
	# Overall timeout loss (short time-limit mission copy; the stock 900 s
	# assault mission hits the 420 s assault-phase timeout first, tested below).
	var timeout_mission: Dictionary = _mission("ww1_over_the_top").duplicate(true)
	timeout_mission["time_limit_seconds"] = 100.0
	var timeout_v: Variant = WW1SectorRules.sector_state_from_data(_sector(), timeout_mission, GERMAN, 1916)
	assert_true(timeout_v is RefCounted)
	var timeout_state: RefCounted = timeout_v as RefCounted
	timeout_state.call("step", 101.0)
	assert_true(bool(timeout_state.call("is_loss")))
	assert_eq(str(timeout_state.get("outcome_reason")), "timeout")
	# Assault phase timeout (objectives not completed in max_seconds).
	var phase_state: RefCounted = _new_sector("ww1_over_the_top", BRITISH, 1916)
	phase_state.call("step", 50.0)
	phase_state.call("step", 140.0)
	assert_eq(str(phase_state.call("phase")), "assault")
	phase_state.call("step", 421.0)
	assert_true(bool(phase_state.call("is_loss")))
	assert_eq(str(phase_state.get("outcome_reason")), "phase_timeout")


func test_movement_stamina_traversal_and_snapshot_determinism() -> void:
	assert_eq(float(WW1MovementRules.movement_speed("stand", false, false, false)), 2.4)
	assert_eq(float(WW1MovementRules.movement_speed("crouch", false, false, false)), 1.4)
	assert_eq(float(WW1MovementRules.movement_speed("stand", false, true, false)), 4.2)
	assert_eq(float(WW1MovementRules.movement_speed("stand", true, true, false)), 0.0)
	assert_eq(float(WW1MovementRules.movement_speed("crouch", false, true, false)), 0.0)
	assert_eq(float(WW1MovementRules.movement_speed("stand", false, false, true)), 0.0)
	var m: RefCounted = WW1MovementRules.state_from_options({"stance": "stand"})
	assert_true(bool(m.call("can_sprint")))
	assert_true(bool(m.call("request_sprint", true)["ok"]))
	var st1: Dictionary = m.call("step", 1.0, 0.0, 1.0)
	assert_in_delta(float(st1["distance"]), 4.2, 1e-6)
	assert_in_delta(float(st1["stamina"]), 171.0, 1e-6)
	assert_true(bool(st1["sprinting"]))
	var st2: Dictionary = m.call("step", 4.0, 0.0, 1.0)
	assert_in_delta(float(st2["stamina"]), 135.0, 1e-4)
	assert_true(bool(st2["sprinting"]))
	var st3: Dictionary = m.call("step", 15.0, 0.0, 1.0)
	assert_true(bool(st3["sprint_exhausted"]))
	assert_false(bool(st3["sprinting"]))
	assert_in_delta(float(st3["stamina"]), 0.0, 1e-4, "exhausted sprint drains then walks/recover")
	assert_in_delta(float(st3["distance"]), 63.0, 1e-4)
	assert_false(bool(m.call("can_sprint")))
	assert_eq(str(m.call("sprint_block_reason")), "cooldown")
	m.call("step", 1.0, 0.0, 0.0)
	assert_true(bool(m.call("can_sprint")))
	assert_true(bool(m.call("request_sprint", true)["ok"]))
	assert_true(bool(m.call("request_crouch", true)["ok"]))
	assert_eq(str(m.get("stance")), "crouch")
	if bool(m.get("sprinting")):
		m.call("request_crouch", false)
		m.call("request_crouch", true)
	assert_false(bool(m.call("request_sprint", true)["ok"]))
	assert_eq(str(m.call("sprint_block_reason")), "crouched")
	var crouch_step: Dictionary = m.call("step", 1.0, 0.0, 1.0)
	assert_in_delta(float(crouch_step["distance"]), 1.4, 1e-6)
	assert_true(bool(m.call("request_crouch", false)["ok"]))
	assert_true(bool(m.call("request_sprint", true)["ok"]))
	assert_true(bool(m.call("request_aim", true)["ok"]))
	assert_false(bool(m.get("sprinting")))
	assert_false(bool(m.call("request_sprint", true)["ok"]))
	assert_eq(str(m.call("sprint_block_reason")), "aiming")
	var jump_res: Dictionary = m.call("request_jump")
	assert_false(bool(jump_res["ok"]))
	assert_eq(str(jump_res["reason"]), "aiming")
	m.call("request_aim", false)
	var jump_ok: Dictionary = m.call("request_jump")
	assert_true(bool(jump_ok["ok"]))
	assert_eq(str(jump_ok["action"]), "jump")
	assert_true(bool(m.call("request_crouch", true)["ok"]))
	assert_eq(str(m.call("request_jump")["reason"]), "crouched")
	assert_true(bool(m.call("request_crouch", false)["ok"]))
	# Crouch cancels sprint.
	var m2: RefCounted = WW1MovementRules.state_from_options({})
	m2.call("request_sprint", true)
	m2.call("request_crouch", true)
	assert_false(bool(m2.get("sprinting")))
	# Traversal classification/planning/execution.
	assert_eq(str(WW1MovementRules.classify_traversal(0.25, 1.0, 0.0, 10.0, false)), "step")
	assert_eq(str(WW1MovementRules.classify_traversal(2.5, 1.0, 0.3, 10.0, true)), "ladder")
	assert_eq(str(WW1MovementRules.classify_traversal(0.9, 1.0, 0.4, 10.0, false)), "vault")
	assert_eq(str(WW1MovementRules.classify_traversal(1.5, 1.0, 0.4, 10.0, false)), "mantle")
	assert_eq(str(WW1MovementRules.classify_traversal(2.4, 1.0, 0.4, 10.0, false)), "climb")
	assert_eq(str(WW1MovementRules.classify_traversal(1.0, 0.5, 0.0, 10.0, false)), "blocked")
	assert_eq(str(WW1MovementRules.classify_traversal(1.0, 1.0, 0.0, 60.0, false)), "blocked")
	var ladder_params: Dictionary = {"height_m": 2.47, "clearance_m": 0.85, "gap_m": 0.35, "floor_angle_deg": 10.0, "has_ladder": true}
	var plan: Dictionary = WW1MovementRules.plan_traversal("ladder", ladder_params)
	assert_greater(float(plan["duration"]), 2.0)
	assert_greater(float(plan["stamina_cost"]), 3.0)
	var invalid_plan: Variant = WW1MovementRules.plan_traversal("ladder", {"height_m": 2.0, "has_ladder": false})
	assert_true(invalid_plan is Dictionary and (invalid_plan as Dictionary).has("error"))
	var m3: RefCounted = WW1MovementRules.state_from_options({})
	var trav: Dictionary = m3.call("request_traversal", "ladder", ladder_params)
	assert_true(bool(trav["ok"]))
	assert_eq(str(m3.call("traversal_active")), "ladder")
	var during: Dictionary = m3.call("step", 1.0, 0.0, 1.0)
	assert_eq(float(during["speed"]), 0.0)
	var done: Dictionary = m3.call("step", 3.0, 0.0, 1.0)
	assert_eq(str(done["traversal_completed"]), "ladder")
	assert_eq(str(m3.call("traversal_active")), "")
	# Snapshot round trip.
	var snap: Dictionary = m3.call("snapshot")
	var restored_v: Variant = WW1MovementRules.state_from_snapshot(snap)
	assert_true(restored_v is RefCounted)
	var restored: RefCounted = restored_v as RefCounted
	assert_eq(JSON.stringify(restored.call("snapshot")), JSON.stringify(snap))
	assert_true((WW1MovementRules.state_from_snapshot({"schema": "bad"}) as Dictionary).has("error"))


func _frames_until(tl: RefCounted, cond: Callable, max_frames: int, dt: float = 1.0 / 60.0) -> Dictionary:
	var frames: int = 0
	var snap: Dictionary = tl.call("current_state")
	while frames < max_frames and not bool(cond.call(snap)):
		snap = tl.call("step", dt, {})
		frames += 1
	return {"frames": frames, "snap": snap}


func test_weapon_timelines_ads_fire_bolt_reload_reserve_and_events() -> void:
	for pair in [["smle_no1_mk3", 10, 2.45], ["gewehr_98", 5, 2.62]]:
		var wid: String = str(pair[0])
		var cap: int = int(pair[1])
		var reload_s: float = float(pair[2])
		var tl: RefCounted = TimelineScript.new(wid)
		assert_eq(int((tl.call("current_state") as Dictionary)["rounds"]), cap)
		# ADS raise/lower timing within heavy-sim standards.
		assert_true(bool((tl.call("request_ads", true) as Dictionary)["accepted"]))
		var adv: Dictionary = _frames_until(tl, func(s): return float((s as Dictionary)["aim_blend"]) >= 0.999, 60)
		var raise_s: float = float(adv["frames"]) / 60.0
		assert_true(raise_s >= 0.30 and raise_s <= 0.45, "ADS raise %s %.3f" % [wid, raise_s])
		assert_in_delta(float((adv["snap"] as Dictionary)["fov_deg"]), 48.0, 0.01)
		# Sprint denied while aiming.
		var sprint_deny: Dictionary = tl.call("request_sprint", true)
		assert_false(bool(sprint_deny["accepted"]))
		assert_eq(str(sprint_deny["reason"]), "aiming")
		tl.call("request_ads", false)
		var lower_adv: Dictionary = _frames_until(tl, func(s): return float((s as Dictionary)["aim_blend"]) <= 0.001, 60)
		var lower_s: float = float(lower_adv["frames"]) / 60.0
		assert_true(lower_s >= 0.24 and lower_s <= 0.36, "ADS lower %s %.3f" % [wid, lower_s])
		tl.call("drain_events")
		# Fire -> shot_fired -> bolt not ready -> next fire blocked.
		var fire_res: Dictionary = tl.call("request_fire")
		assert_true(bool(fire_res["accepted"]))
		var shot_adv: Dictionary = _frames_until(tl, func(s): return int((s as Dictionary)["rounds"]) == cap - 1, 20)
		assert_eq(int(shot_adv["frames"]), 3, "shot_fired offset 0.04-0.05 s")
		var events: Array = tl.call("drain_events")
		var names: Array = []
		for ev_v in events:
			names.append(str((ev_v as Dictionary)["event"]))
		assert_true(names.has("trigger_pull") and names.has("shot_fired"))
		var bolt_end: Dictionary = _frames_until(tl, func(s): return str((s as Dictionary)["state"]) == "hip" and not bool((s as Dictionary)["bolt_ready"]), 30)
		assert_false(bool((bolt_end["snap"] as Dictionary)["bolt_ready"]))
		var blocked: Dictionary = tl.call("request_fire")
		assert_false(bool(blocked["accepted"]))
		assert_eq(str(blocked["reason"]), "needs_bolt_cycle")
		tl.call("drain_events")
		var cycle_res: Dictionary = tl.call("request_bolt_cycle")
		assert_true(bool(cycle_res["accepted"]))
		var cycle_adv: Dictionary = _frames_until(tl, func(s): return str((s as Dictionary)["state"]) == "hip" and bool((s as Dictionary)["bolt_ready"]), 80)
		var cycle_s: float = float(cycle_adv["frames"]) / 60.0
		assert_true(cycle_s >= 0.60 and cycle_s <= 0.88, "bolt cycle %s %.3f" % [wid, cycle_s])
		var bolt_events: Array = tl.call("drain_events")
		var bolt_names: Array = []
		for ev_v in bolt_events:
			bolt_names.append(str((ev_v as Dictionary)["event"]))
		for needed in ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"]:
			assert_true(bolt_names.has(needed), "%s missing %s" % [wid, needed])
		assert_true(bolt_names.find("bolt_unlock") < bolt_names.find("bolt_back"))
		assert_true(bolt_names.find("bolt_back") < bolt_names.find("bolt_forward"))
		assert_true(bolt_names.find("bolt_forward") < bolt_names.find("bolt_lock"))
		# Reload after two shots, reserve plan applied on reload_ready.
		tl.call("request_fire")
		_frames_until(tl, func(s): return int((s as Dictionary)["rounds"]) == cap - 2, 20)
		_frames_until(tl, func(s): return str((s as Dictionary)["state"]) == "hip", 30)
		tl.call("drain_events")
		var reserve: int = Rules.weapon_reserve(wid)
		var reload_res: Dictionary = tl.call("request_reload")
		assert_true(bool(reload_res["accepted"]))
		var reload_adv: Dictionary = _frames_until(tl, func(s): return str((s as Dictionary)["state"]) == "hip" and int((s as Dictionary)["rounds"]) == cap and bool((s as Dictionary)["bolt_ready"]), 260)
		var observed_reload_s: float = float(reload_adv["frames"]) / 60.0
		assert_true(observed_reload_s >= reload_s - 0.08 and observed_reload_s <= reload_s + 0.12, "reload %s %.3f vs %.2f" % [wid, observed_reload_s, reload_s])
		var reload_events: Array = tl.call("drain_events")
		var reload_names: Array = []
		for ev_v in reload_events:
			reload_names.append(str((ev_v as Dictionary)["event"]))
		assert_true(reload_names.has("reload_start") and reload_names.has("reload_ready"))
		var plan: Dictionary = Rules.reload_reserve_plan(reserve, cap - 2, cap)
		assert_eq(int(plan["loaded"]), 2)
		assert_eq(int(plan["reserve_after"]), reserve - 2)
		# Reload early cancel window and committed denial.
		var tl2: RefCounted = TimelineScript.new(wid, cap - 2)
		tl2.call("request_reload")
		tl2.call("step", 0.1, {})
		var cancel_ok: Dictionary = tl2.call("request_cancel")
		assert_true(bool(cancel_ok["accepted"]))
		var after_cancel: Dictionary = tl2.call("current_state")
		assert_eq(int(after_cancel["rounds"]), cap - 2)
		tl2.call("request_reload")
		tl2.call("step", 0.5, {})
		var cancel_late: Dictionary = tl2.call("request_cancel")
		assert_false(bool(cancel_late["accepted"]))
		assert_eq(str(cancel_late["reason"]), "reload_committed")
		# Sprint denied while crouched.
		var tl3: RefCounted = TimelineScript.new(wid)
		tl3.call("set_crouched", true)
		var crouch_sprint: Dictionary = tl3.call("request_sprint", true)
		assert_false(bool(crouch_sprint["accepted"]))
		assert_eq(str(crouch_sprint["reason"]), "crouched")
		# Dry click on empty.
		var tl4: RefCounted = TimelineScript.new(wid, 0)
		tl4.call("request_fire")
		var dry_events: Array = tl4.call("drain_events")
		assert_eq(str((dry_events[0] as Dictionary)["event"]), "dry_click")


func test_mission_snapshot_build_validate_and_sector_restore() -> void:
	var state: RefCounted = _new_sector("ww1_over_the_top", BRITISH, 1916)
	state.call("step", 12.5)
	var vitals_snap: Dictionary = Rules.PlayerVitals.create(100.0, 12.0).snapshot()
	var player_snap: Dictionary = {
		"vitals_schema": Rules.VITALS_SNAPSHOT_SCHEMA,
		"vitals": vitals_snap,
		"position": [0.0, 2.4, 130.0],
		"rounds": 10,
	}
	var snap: Dictionary = Rules.mission_snapshot("ww1_over_the_top", BRITISH, 1916, state.call("snapshot"), player_snap, {"kills": 2})
	assert_eq(str(snap["schema"]), Rules.MISSION_SNAPSHOT_SCHEMA)
	assert_eq(Rules.validate_mission_snapshot(snap), "")
	var bad_schema: Dictionary = snap.duplicate(true)
	bad_schema["schema"] = "nope"
	assert_true(Rules.validate_mission_snapshot(bad_schema) != "")
	var bad_side: Dictionary = snap.duplicate(true)
	bad_side["player_side"] = "france"
	assert_true(Rules.validate_mission_snapshot(bad_side) != "")
	var bad_vitals: Dictionary = snap.duplicate(true)
	(bad_vitals["player"] as Dictionary)["vitals_schema"] = "old"
	assert_true(Rules.validate_mission_snapshot(bad_vitals) != "")
	var restored_v: Variant = WW1SectorRules.sector_state_from_snapshot(snap["sector"] as Dictionary, state.get("sector") as Dictionary, state.get("mission") as Dictionary)
	assert_true(restored_v is RefCounted)
	var restored: RefCounted = restored_v as RefCounted
	assert_eq(JSON.stringify(restored.call("snapshot")), JSON.stringify(state.call("snapshot")))
	state.call("step", 2.0)
	restored.call("step", 2.0)
	assert_eq(JSON.stringify(restored.call("snapshot")), JSON.stringify(state.call("snapshot")))
	# Invalid sector snapshot errors remain safe dictionaries.
	var bad_restore: Variant = WW1SectorRules.sector_state_from_snapshot({"schema": "wrong"}, state.get("sector") as Dictionary, state.get("mission") as Dictionary)
	assert_true(bad_restore is Dictionary and (bad_restore as Dictionary).has("error"))


func test_mouse_look_right_and_jump_space_semantics() -> void:
	var player_script: GDScript = load("res://game/src/ui/trench_player.gd") as GDScript
	assert_is_not_null(player_script)
	var look_right: Vector2 = player_script.mouse_look_delta(Vector2(120.0, 0.0))
	assert_greater(look_right.x, 0.0, "mouse right maps to positive look.x")
	var angles: Vector2 = player_script.apply_look_input(0.0, 0.0, look_right)
	assert_less(angles.x, 0.0, "positive look.x decreases Godot yaw (turns right)")
	var aim_x: float = -sin(angles.x) * cos(angles.y)
	var aim_z: float = -cos(angles.x) * cos(angles.y)
	assert_greater(aim_x, 0.0, "turning right points aim direction toward +X")
	assert_less(aim_z, 0.0, "forward remains -Z")
	var look_down: Vector2 = player_script.mouse_look_delta(Vector2(0.0, 120.0))
	assert_less(look_down.y, 0.0, "mouse down maps to negative look.y")
	var down_angles: Vector2 = player_script.apply_look_input(0.0, 0.0, look_down)
	assert_less(down_angles.y, 0.0, "non-inverted Y looks down")
	var clamped: Vector2 = player_script.apply_look_input(0.0, 0.0, Vector2(0.0, -100.0))
	assert_less_equal(clamped.y, deg_to_rad(80.0) + 1e-6)
	assert_true(FileAccess.get_file_as_string("res://game/src/ui/trench_player.gd").contains("KEY_SPACE"))


func test_trench_mission_runtime_files_assets_and_scene_contract() -> void:
	for path in [
		"res://game/src/ui/trench_mission.tscn",
		"res://game/src/ui/trench_mission.gd",
		"res://game/src/ui/trench_player.gd",
		"res://game/src/ui/trench_enemy_actor.gd",
		"res://game/src/ui/ambient_battle.gd",
		"res://game/src/ui/trench_fx.gd",
		"res://game/src/ui/trench_mission_hud.gd",
		"res://game/src/ui/trench_compass.gd",
		"res://game/src/ui/trench_guidance_overlay.gd",
		"res://game/src/ui/trench_waypoint_marker.gd",
		"res://game/src/rules/ww1_trench_mission_rules.gd",
		"res://game/src/rules/ww1_kit_colliders.gd",
		"res://game/src/rules/ww1_guidance_rules.gd",
		"res://game/src/rules/ww1_ballistics_rules.gd",
		"res://lookdev/trench_runtime/mission_smoke_probe.gd",
		"res://lookdev/trench_runtime/mission_ballistics_probe.gd",
		"res://lookdev/trench_runtime/mission_spawn_extraction_probe.gd",
		"res://lookdev/trench_runtime/mission_gameplay_probe.gd",
		"res://lookdev/trench_runtime/mission_movement_probe.gd",
		"res://lookdev/trench_runtime/mission_ambient_probe.gd",
		"res://lookdev/trench_runtime/mission_visual_probe.gd",
		"res://lookdev/trench_runtime/mission_guidance_probe.gd",
		"res://lookdev/trench_runtime/mission_reload_probe.gd",
		"res://game/assets/eras/ww1/animations/ww1_animation_library.res",
		"res://game/assets/eras/ww1/characters/grip_poses.json",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod1.glb",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_lod2.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod0.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod1.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_lod2.glb",
		"res://game/assets/eras/ww1/characters/british/british_rifleman_fp_arms.glb",
		"res://game/assets/eras/ww1/characters/german/german_rifleman_fp_arms.glb",
		"res://game/assets/eras/ww1/weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb",
		"res://game/assets/eras/ww1/weapons/smle_no1_mk3/smle_no1_mk3_world.glb",
		"res://game/assets/eras/ww1/weapons/gewehr_98/gewehr_98_lod0.glb",
		"res://game/assets/eras/ww1/weapons/gewehr_98/gewehr_98_world.glb",
		"res://game/assets/eras/ww1/audio/ww1_audio_manifest.json",
	]:
		assert_true(FileAccess.file_exists(path), "missing runtime contract file %s" % path)
	var packed: PackedScene = load("res://game/src/ui/trench_mission.tscn") as PackedScene
	assert_is_not_null(packed)
	var mission_src: String = FileAccess.get_file_as_string("res://game/src/ui/trench_mission.gd")
	assert_true(mission_src.contains("ww1_pocket_world.gd"))
	assert_true(mission_src.contains("WW1SectorRules"))
	assert_true(mission_src.contains("func get_snapshot"))
	assert_true(mission_src.contains("func restore_snapshot"))
	assert_true(mission_src.contains("func apply_snapshot"))
	assert_true(mission_src.contains("func validate_remote_action"))
	assert_true(mission_src.contains("func advance"))
	assert_true(mission_src.contains("_finish_mission"))
	assert_true(mission_src.contains("try_revive_support"))
	assert_true(mission_src.contains("ww1_guidance_rules.gd"))
	assert_true(mission_src.contains("trench_waypoint_marker.gd"))
	assert_true(mission_src.contains("_compute_guidance"))
	assert_true(mission_src.contains("_update_waypoints"))
	assert_true(mission_src.contains("_briefing_steps"))
	assert_true(mission_src.contains("ambient_battle.gd"))
	assert_true(mission_src.contains("_setup_ambient_battle"))
	assert_true(mission_src.contains("get_ambient_state"))
	assert_true(mission_src.contains("_terrain_cover_at"))
	assert_true(mission_src.contains("MAX_EXPOSED_ADVANCERS"))
	var hud_src: String = FileAccess.get_file_as_string("res://game/src/ui/trench_mission_hud.gd")
	assert_true(hud_src.contains("trench_guidance_overlay.gd"))
	assert_true(hud_src.contains("objective_headline"))
	assert_true(hud_src.contains("checklist_rows"))
	assert_true(hud_src.contains("show_damage_direction"), "HUD should expose directional damage feedback")
	assert_true(hud_src.contains("show_kill_marker"), "HUD should expose kill confirmation feedback")
	assert_true(hud_src.contains("BLEEDING OUT"), "HUD should show a live bleedout countdown when downed")
	assert_true(hud_src.contains("kills_label"), "HUD should show kill count")
	var compass_src: String = FileAccess.get_file_as_string("res://game/src/ui/trench_compass.gd")
	assert_true(compass_src.contains("objective_indices"))
	assert_true(compass_src.contains("contact_bearings"))
	var player_src: String = FileAccess.get_file_as_string("res://game/src/ui/trench_player.gd")
	assert_true(player_src.contains("WW1MovementRules"))
	assert_true(player_src.contains("WW1ActionTimeline") or player_src.contains("ww1_action_timeline.gd"))
	assert_true(player_src.contains("ViewMotionRules"))
	assert_true(player_src.contains("feel_rig.gd"))
	assert_true(player_src.contains("feel_audio.gd"))
	assert_true(player_src.contains("request_jump"), "player controller wires grounded Space jump")
	var enemy_src: String = FileAccess.get_file_as_string("res://game/src/ui/trench_enemy_actor.gd")
	assert_true(enemy_src.contains("AnimationTree"))
	assert_true(enemy_src.contains("duplicate(Node.DUPLICATE_USE_INSTANTIATION)"))
	var rules_src: String = FileAccess.get_file_as_string("res://game/src/rules/ww1_trench_mission_rules.gd")
	assert_true(rules_src.contains("friendly_fire_disabled"))
	assert_true(rules_src.contains("MISSION_SNAPSHOT_SCHEMA"))
	var scenario_defs: Dictionary = _mission("ww1_over_the_top")
	assert_true(scenario_defs.has("barrage"))
	assert_eq(str(scenario_defs["kind"]), "assault")
	assert_eq(str(_mission("ww1_stand_to")["kind"]), "defense")


func test_trench_mission_hud_feedback_methods_and_state() -> void:
	var hud = load("res://game/src/ui/trench_mission_hud.gd").new()
	hud._build()

	assert_is_not_null(hud)
	assert_true(hud.has_method("show_damage_direction"))
	assert_true(hud.has_method("show_kill_marker"))
	assert_true(hud.has_method("flash_damage"))
	assert_true(hud.has_method("refresh"))

	# Kill marker should become visible after trigger and fade by advance.
	hud.show_kill_marker()
	assert_greater(hud.kill_marker.modulate.a, 0.9)
	hud.advance(0.5)
	assert_less(hud.kill_marker.modulate.a, 0.2)

	# Directional damage should light the matching indicator.
	hud.show_damage_direction(0.0, 1.0) # from front -> top marker
	assert_greater(float(hud._damage_dir_t[0]), 0.3)
	assert_less(float(hud._damage_dir_t[2]), 0.1)
	hud.show_damage_direction(PI * 0.5, 1.0) # from right
	assert_greater(float(hud._damage_dir_t[1]), 0.3)

	# Refresh should expose kills and downed bleedout countdown.
	hud.refresh({
		"phase_label": "PHASE",
		"objective_headline": "OBJ",
		"objective_sub": "sub",
		"objective_hint": "hint",
		"objective_danger": false,
		"checklist_rows": [],
		"optional_text": "",
		"optional_done": false,
		"clock_text": "00:10",
		"wave_text": "",
		"ammo_text": "0 / 0",
		"reserve_text": "Rifle  Grenades 1",
		"weapon_state_text": "EMPTY - R TO RELOAD",
		"status_text": "DOWN - BLEED-OUT 4.2s",
		"health": 0.0,
		"max_health": 100.0,
		"stamina": 100.0,
		"max_stamina": 180.0,
		"bearing_deg": 0.0,
		"objective_bearings": [],
		"objective_ranges": [],
		"objective_indices": [],
		"compass_active_index": 0,
		"contact_bearings": [],
		"guide": {},
		"zone_inside": false,
		"zone_label": "",
		"zone_danger": false,
		"downed": true,
		"bleed_timer": 4.2,
		"kills": 7,
		"low_ammo": false,
		"empty_ammo": true,
	})
	assert_true(hud.kills_label.text.contains("7"))
	assert_true(hud.downed_label.visible)
	assert_true(hud.downed_label.text.contains("4.2"))
	assert_eq(hud.ammo_label.get_theme_color("font_color"), hud.FONT_DANGER)
	hud.free()
