extends SceneTree

## Deterministic headless gameplay probe for the real trench mission scene:
## assault full mission loop (prep -> barrage -> wire breach -> objectives ->
## counterattack waves -> relief victory), defense victory + probe/wave timing,
## defense breach loss, friendly-fire/bleed-out loss, ladder traversal and
## deterministic snapshot/restore replay. Writes a JSON report.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_gameplay_probe.gd -- --out=<json>

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")
const STEP := 0.1

var _out_path: String = ""
var _args_case: String = "all"
var _report: Dictionary = {"schema": "janus-ww1-trench-mission-probe-v1", "ok": true, "errors": [], "cases": {}}


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--out="):
			_out_path = s.substr(6)
		elif s.begins_with("--case="):
			_args_case = s.substr(7)
	_run.call_deferred()


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("GAMEPLAY_PROBE_ERROR %s" % msg)


func _spawn(mission_id: String, side: String, seed_value: int = 1916) -> Node:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var m: Node = packed.instantiate() as Node
	m.override_mission_id = mission_id
	m.override_side = side
	m.force_probe_mode = true
	m.force_no_briefing = true
	m.auto_advance = false
	m.set("seed_value", seed_value)
	get_root().add_child(m)
	if not bool(m.get("ready_done")):
		var sig: Signal = m.mission_ready
		await sig
	if bool(m.get("load_failed")):
		_fail("load failed %s/%s: %s" % [mission_id, side, str(m.get("load_error"))])
	await m.preload_all_enemy_templates()
	return m


func _free_mission(m: Node) -> void:
	m.queue_free()
	for i in range(4):
		await process_frame


func _advance(m: Node, seconds: float) -> void:
	var n: int = maxi(1, int(round(seconds / STEP)))
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(STEP)


func _advance_until_phase(m: Node, target_phase: String, max_seconds: float) -> float:
	var t: float = 0.0
	var state = m.get("state")
	while t < max_seconds and not bool(m.get("mission_finished")):
		if str(state.call("phase")) == target_phase:
			return t
		m.advance(STEP)
		t += STEP
	return -1.0


func _advance_until_finished(m: Node, max_seconds: float) -> float:
	var t: float = 0.0
	while t < max_seconds and not bool(m.get("mission_finished")):
		m.advance(STEP)
		t += STEP
	return t if bool(m.get("mission_finished")) else -1.0


func _kill_enemies_in_group(m: Node, group: String) -> int:
	var killed: int = 0
	var enemies: Array = m.get("enemies") as Array
	for rec_v in enemies.duplicate():
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)) or str(rec.get("group", "")) != group:
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		var hp: Vector3 = actor.position + Vector3(0.0, 1.0, 0.0) if actor != null and is_instance_valid(actor) else Vector3.ZERO
		m.call("_damage_enemy", rec, 999.0, "torso", hp)
		killed += 1
	return killed


func _kill_enemies_near(m: Node, pos: Vector3, radius: float) -> int:
	var killed: int = 0
	var enemies: Array = m.get("enemies") as Array
	for rec_v in enemies.duplicate():
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		if Vector2(actor.position.x - pos.x, actor.position.z - pos.z).length() <= radius:
			m.call("_damage_enemy", rec, 999.0, "torso", actor.position + Vector3(0.0, 1.0, 0.0))
			killed += 1
	return killed


func _find_cache(m: Node, target_id: String) -> Dictionary:
	for e_v in (m.get("_objectives_cache") as Array):
		var e: Dictionary = e_v as Dictionary
		if str(e["target_id"]) == target_id:
			return e
	return {}


func _run() -> void:
	if _args_case == "all" or _args_case == "assault":
		await _case_assault()
	if _args_case == "all" or _args_case == "defense_victory":
		await _case_defense_victory()
	if _args_case == "all" or _args_case == "defense_loss":
		await _case_defense_loss()
	if _args_case == "all" or _args_case == "death_ff":
		await _case_player_death_and_ff()
	if _args_case == "all" or _args_case == "snapshot":
		await _case_snapshot_replay()
	if _args_case == "all" or _args_case == "german_mapping":
		await _case_german_assault_loop()
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("GAMEPLAY_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)


func _case_assault() -> void:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var state = m.get("state")
	var rec: Dictionary = {"start_phase": str(state.call("phase"))}
	rec["enemies_initial"] = int(m.call("_active_enemy_count"))
	var walkable_defenders: int = 0
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	for rec_v in (m.get("enemies") as Array):
		var erec: Dictionary = rec_v as Dictionary
		var eactor: Node3D = erec.get("actor", null) as Node3D
		if eactor != null and is_instance_valid(eactor):
			var g_err: float = absf(eactor.position.y - field.ground_height(eactor.position.x, eactor.position.z))
			if field.capsule_standable(eactor.position.x, eactor.position.z) and g_err < 0.05:
				walkable_defenders += 1
	rec["defenders_walkable"] = walkable_defenders
	# Wire collision proxies: own wire gap passable, other gaps blocked; enemy
	# wire pending/intact blocked even at the future shell-cut gap.
	rec["own_gap_passable"] = bool(m.call("_can_player_move", 58.0, 59.5, 58.0, 60.5))
	rec["own_wire_blocked"] = not bool(m.call("_can_player_move", 80.0, 59.5, 80.0, 60.5))
	rec["enemy_pending_gap_blocked"] = not bool(m.call("_can_player_move", -58.0, -59.5, -58.0, -60.5))
	rec["enemy_intact_wire_blocked"] = not bool(m.call("_can_player_move", 50.0, -59.5, 50.0, -60.5))
	# Ladder traversal from the front trench (ladder_british_0 near x=-57.6, z=88.15).
	# Telemetry collects positions at 20 Hz to assert smooth, continuous motion.
	var ladder_pos: Vector3 = Vector3(-57.6286, 4.3304, 88.15)
	player.teleport_to(Vector3(ladder_pos.x, field.ground_height(ladder_pos.x, ladder_pos.z), ladder_pos.z), 0.0)
	m.advance(STEP)
	var y_before: float = player.position.y
	m.press_interact()
	m.advance(0.05)
	var ladder_prev: Vector3 = player.position
	var ladder_max_step: float = 0.0
	var ladder_blend_peak: float = 0.0
	var ladder_started: bool = false
	var ladder_y_min: float = y_before
	var ladder_y_max: float = y_before
	for _i in range(78):
		m.advance(0.05)
		var hd_l: Dictionary = player.call("hd_state") as Dictionary
		var cur: Vector3 = player.position
		ladder_max_step = maxf(ladder_max_step, cur.distance_to(ladder_prev))
		ladder_prev = cur
		ladder_blend_peak = maxf(ladder_blend_peak, float(hd_l.get("ladder_blend", 0.0)))
		ladder_started = ladder_started or bool(hd_l.get("traversing", false))
		ladder_y_min = minf(ladder_y_min, cur.y)
		ladder_y_max = maxf(ladder_y_max, cur.y)
	rec["ladder_y_delta"] = snappedf(player.position.y - y_before, 0.01)
	rec["ladder_forward_delta"] = snappedf(ladder_pos.z - player.position.z, 0.01)
	rec["ladder_traversing_after"] = bool(player.movement.traversal != null)
	rec["ladder_max_step_m"] = snappedf(ladder_max_step, 0.001)
	rec["ladder_blend_peak"] = snappedf(ladder_blend_peak, 0.01)
	rec["ladder_started"] = ladder_started
	rec["ladder_y_span_m"] = snappedf(ladder_y_max - ladder_y_min, 0.01)
	# Prep -> barrage -> assault phase; wire shell-cut opens during barrage.
	_advance(m, 50.5)
	rec["phase_after_prep"] = str(state.call("phase"))
	_advance(m, 4.0)
	rec["wire_north_early"] = str(state.call("wire_status", "german_wire_north"))
	var t_barrage: float = _advance_until_phase(m, "assault", 180.0)
	rec["barrage_seconds"] = snappedf(t_barrage, 0.01)
	rec["phase_after_barrage"] = str(state.call("phase"))
	rec["wire_north_after"] = str(state.call("wire_status", "german_wire_north"))
	rec["enemy_gap_open_passable"] = bool(m.call("_can_player_move", -58.0, -59.5, -58.0, -60.5))
	# Runtime wire cutting interaction on the intact south belt.
	player.teleport_to(Vector3(50.0, field.ground_height(50.0, -58.4), -58.4), 0.0)
	m.advance(STEP)
	m.set("_debug_interact_hold", true)
	var cut_t: float = 0.0
	while cut_t < 11.0 and str(state.call("wire_status", "german_wire_south")) != "open":
		m.advance(STEP)
		cut_t += STEP
	m.set("_debug_interact_hold", false)
	rec["wire_south_cut"] = str(state.call("wire_status", "german_wire_south"))
	rec["wire_cut_seconds_runtime"] = snappedf(cut_t, 0.1)
	# Enemy ladder descent into the German trench (ladder_german_0 top land point).
	var enemy_top: Vector2 = Vector2(57.6286, -86.65)
	if not field.capsule_standable(enemy_top.x, enemy_top.y):
		for off in [1.2, 1.8, 2.2]:
			var cand_t: Vector2 = Vector2(57.6286, -88.15 + float(off))
			if field.capsule_standable(cand_t.x, cand_t.y):
				enemy_top = cand_t
				break
	var top_ground: float = field.ground_height(enemy_top.x, enemy_top.y)
	player.teleport_to(Vector3(enemy_top.x, top_ground, enemy_top.y), 0.0)
	m.advance(STEP)
	m.press_interact()
	m.advance(STEP)
	_advance_no_await(m, 3.6)
	rec["enemy_ladder_dy"] = snappedf(player.position.y - top_ground, 0.01)
	rec["enemy_ladder_end_pos"] = [snappedf(player.position.x, 0.01), snappedf(player.position.z, 0.01)]
	# Real player shot kill check inside the German trench.
	var kill_before: int = int(m.get("kills"))
	var target_rec: Dictionary = {}
	for rec_v in (m.get("enemies") as Array):
		var erec: Dictionary = rec_v as Dictionary
		if bool(erec.get("alive", false)) and str(erec.get("group", "")) == "defender":
			target_rec = erec
			break
	var kill_ok: bool = false
	if not target_rec.is_empty():
		var t_actor: Node3D = target_rec["actor"] as Node3D
		var t_pos: Vector3 = t_actor.position
		for dir_i in range(8):
			var ang: float = float(dir_i) * TAU / 8.0
			var cand: Vector2 = Vector2(t_pos.x + cos(ang) * 2.2, t_pos.z + sin(ang) * 2.2)
			if not field.capsule_standable(cand.x, cand.y):
				continue
			player.teleport_to(Vector3(cand.x, field.ground_height(cand.x, cand.y), cand.y), 0.0)
			player.look_at_world_point(t_actor.position + Vector3(0.0, 1.05, 0.0))
			m.advance(STEP)
			if not bool(m.call("_has_los", player.eye_world(), t_actor.position + Vector3(0.0, 1.1, 0.0))):
				continue
			m.set_virtual_input({"ads": true})
			_advance_no_await(m, 0.7)
			for shot_try in range(3):
				m.set_virtual_input({"ads": true, "fire": true})
				m.advance(STEP)
				m.set_virtual_input({"ads": true})
				_advance_no_await(m, 1.2)
				if int(m.get("kills")) > kill_before:
					kill_ok = true
					break
			if kill_ok:
				break
	rec["player_shot_kill"] = kill_ok
	rec["kills_after_test"] = int(m.get("kills")) - kill_before
	m.set_virtual_input({})
	# Objectives via teleport + hold interact after clearing local defenders.
	var objectives: Array = state.get("objectives") as Array
	rec["objective_results"] = []
	for obj_v in objectives:
		var obj: Dictionary = obj_v as Dictionary
		var tid: String = str(obj["target_id"])
		var kind: String = str(obj["kind"])
		var entry: Dictionary = _find_cache(m, tid)
		var pos: Vector3 = entry["pos_world"] as Vector3
		var radius: float = float(entry["radius"])
		player.teleport_to(Vector3(pos.x, field.ground_height(pos.x, pos.z), pos.z), 0.0)
		_advance(m, 0.2)
		var killed: int = _kill_enemies_near(m, pos, radius + 4.0)
		m.set("_debug_interact_hold", true)
		var limit: float = 60.0 if kind == "capture_strongpoint" else (16.0 if kind == "bomb_dugout" else 42.0)
		var t: float = 0.0
		while t < limit and not bool(state.call("objective_done", obj)) and not bool(m.get("mission_finished")):
			m.advance(STEP)
			t += STEP
			_kill_enemies_near(m, pos, radius + 3.0)
		m.set("_debug_interact_hold", false)
		var done: bool = bool(state.call("objective_done", obj))
		(rec["objective_results"] as Array).append({
			"target": tid, "kind": kind, "done": done, "seconds": snappedf(t, 0.1), "killed": killed,
			"phase": str(state.call("phase")), "active": str(state.call("active_action_kind")),
			"blockers": int(m.call("_living_enemies_in_radius", pos, radius + 1.5)),
			"player_alive": bool(player.call("is_alive")), "player_y": snappedf(player.position.y, 0.01),
			"traversal": bool(player.movement.traversal != null),
		})
		if not done:
			_fail("assault objective %s not done in %.1fs" % [tid, t])
		_advance(m, 0.3)
	rec["objectives_complete"] = bool(state.call("objectives_complete"))
	# Consolidate -> counterattack waves -> relief -> victory.
	var t_counter: float = _advance_until_phase(m, "counterattack", 60.0)
	rec["seconds_to_counterattack"] = snappedf(t_counter, 0.01)
	var wave_sizes: Array = []
	var max_active: int = 0
	var max_exposed_runners: int = 0
	var defenders_home_max_drift: float = 0.0
	var defenders_home: Dictionary = {}
	for rec_v in (m.get("enemies") as Array):
		var drec: Dictionary = rec_v as Dictionary
		if str(drec.get("group", "")) == "defender":
			var da: Node3D = drec.get("actor", null) as Node3D
			if da != null and is_instance_valid(da):
				defenders_home[int(drec["id"])] = drec["home"] as Vector3
	var t_relief: float = -1.0
	var elapsed_ca: float = 0.0
	while elapsed_ca < 300.0 and not bool(m.get("mission_finished")):
		m.advance(STEP)
		elapsed_ca += STEP
		max_active = maxi(max_active, int(m.call("_active_enemy_count")))
		var wm: Dictionary = m.get("_wave_meta") as Dictionary
		for k in wm.keys():
			var wi: int = int(k)
			if wi >= wave_sizes.size():
				wave_sizes.resize(wi + 1)
			wave_sizes[wi] = int((wm[k] as Dictionary).get("spawned", 0))
		if str(state.call("phase")) == "relief" and t_relief < 0.0:
			t_relief = elapsed_ca
		var exposed_now: int = 0
		for rec_v in (m.get("enemies") as Array):
			var erec: Dictionary = rec_v as Dictionary
			if not bool(erec.get("alive", false)):
				continue
			if str(erec.get("group", "")) in ["wave", "probe"] and bool(erec.get("exposed", false)):
				exposed_now += 1
			var ea: Node3D = erec.get("actor", null) as Node3D
			if ea != null and is_instance_valid(ea) and defenders_home.has(int(erec["id"])):
				defenders_home_max_drift = maxf(defenders_home_max_drift, ea.position.distance_to(defenders_home[int(erec["id"])] as Vector3))
		max_exposed_runners = maxi(max_exposed_runners, exposed_now)
	# Relief phase alone does not finish the mission: the player must reach the
	# rear-staging extraction point to hand over.
	if not bool(m.get("mission_finished")):
		rec["phase_before_extraction"] = str(state.call("phase"))
		rec["outcome_before_extraction"] = str((m.get("result") as Dictionary).get("outcome", ""))
		var ex_state: Dictionary = m.call("get_extraction_state") as Dictionary
		var ex_pos: Vector3 = ex_state["pos"] as Vector3
		player.teleport_to(ex_pos, 0.0)
		var ex_t: float = 0.0
		while ex_t < 3.0 and not bool(m.get("mission_finished")):
			m.advance(STEP)
			ex_t += STEP
		rec["extraction_trigger_seconds"] = snappedf(ex_t, 0.01)
		rec["extraction_state_after"] = m.call("get_extraction_state")
	var result: Dictionary = m.get("result") as Dictionary
	rec["wave_spawn_sizes"] = wave_sizes
	rec["max_active_enemies"] = max_active
	rec["seconds_counterattack_to_relief"] = snappedf(t_relief, 0.1)
	rec["outcome"] = str(result.get("outcome", ""))
	rec["reason"] = str(result.get("reason", ""))
	rec["waves_repelled"] = int(result.get("waves_repelled", 0))
	rec["result"] = result.duplicate()
	rec["defenders_home_max_drift"] = snappedf(defenders_home_max_drift, 0.01)
	rec["max_exposed_runners"] = max_exposed_runners
	var ok: bool = (
		str(rec["start_phase"]) == "prep"
		and str(rec["phase_after_prep"]) == "barrage"
		and str(rec["phase_after_barrage"]) == "assault"
		and str(rec["wire_north_after"]) == "open"
		and bool(rec["own_gap_passable"]) and bool(rec["own_wire_blocked"])
		and bool(rec["enemy_intact_wire_blocked"]) and bool(rec["enemy_pending_gap_blocked"])
		and bool(rec["enemy_gap_open_passable"])
		and str(rec["wire_south_cut"]) == "open"
		and int(rec["defenders_walkable"]) == int(rec["enemies_initial"])
		and float(rec["enemy_ladder_dy"]) <= -1.2
		and bool(rec["player_shot_kill"])
		and bool(rec["objectives_complete"])
		and str(rec.get("phase_before_extraction", "")) == "relief"
		and str(rec.get("outcome_before_extraction", "x")) == ""
		and float(rec.get("extraction_trigger_seconds", 99.0)) <= 0.2
		and str(rec["outcome"]) == "victory"
		and str(rec["reason"]) == "relief_handover"
		and int(rec["max_active_enemies"]) <= 24
		and wave_sizes == [4, 6, 4]
		and float(rec["ladder_y_delta"]) > 1.2
		and not bool(rec["ladder_traversing_after"])
		and bool(rec["ladder_started"])
		and float(rec["ladder_max_step_m"]) > 0.001 and float(rec["ladder_max_step_m"]) < 0.25
		and float(rec["ladder_blend_peak"]) > 0.95
		and float(rec["ladder_y_span_m"]) > 1.2
		and int(rec["max_exposed_runners"]) <= 4
		and float(rec["defenders_home_max_drift"]) < 0.5
	)
	rec["ok"] = ok
	if not ok:
		_fail("assault case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["assault_british"] = rec
	print("GAMEPLAY_CASE assault_british ok=%s outcome=%s reason=%s waves=%s max_active=%d ladder_dy=%.2f" % [
		str(ok), str(rec["outcome"]), str(rec["reason"]), str(wave_sizes), int(rec["max_active_enemies"]), float(rec["ladder_y_delta"]),
	])
	await _free_mission(m)


func _advance_no_await(m: Node, seconds: float) -> void:
	var n: int = maxi(1, int(round(seconds / STEP)))
	for i in range(n):
		m.advance(STEP)


func _case_defense_victory() -> void:
	var m: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var state = m.get("state")
	var rec: Dictionary = {}
	# Prep.
	_advance(m, 60.5)
	rec["phase_after_prep"] = str(state.call("phase"))
	# Assault/probe phase: kill probes as they appear but record their spawn counts.
	var probes_killed: int = 0
	var probe_groups_seen: int = 0
	var t: float = 0.0
	while t < 180.0 and not bool(m.get("mission_finished")) and str(state.call("phase")) == "assault":
		m.advance(STEP)
		t += STEP
		var before_kill: int = int(m.get("_probe_spawned"))
		if before_kill > probe_groups_seen:
			probe_groups_seen = before_kill
		probes_killed += _kill_enemies_in_group(m, "probe")
	rec["probe_groups_spawned"] = probe_groups_seen
	rec["probes_killed"] = probes_killed
	rec["phase_after_assault"] = str(state.call("phase"))
	rec["nodes_after_assault"] = _node_states(m)
	# Consolidate then counterattack waves.
	var wave_sizes: Array = []
	var max_active: int = 0
	while t < 780.0 and not bool(m.get("mission_finished")):
		m.advance(STEP)
		t += STEP
		max_active = maxi(max_active, int(m.call("_active_enemy_count")))
		_kill_enemies_in_group(m, "wave")
		var wm: Dictionary = m.get("_wave_meta") as Dictionary
		for k in wm.keys():
			var wi: int = int(k)
			if wi >= wave_sizes.size():
				wave_sizes.resize(wi + 1)
			wave_sizes[wi] = int((wm[k] as Dictionary).get("spawned", 0))
	if not bool(m.get("mission_finished")) and str(state.call("phase")) == "relief":
		var ex2: Dictionary = m.call("get_extraction_state") as Dictionary
		player.teleport_to(ex2["pos"] as Vector3, 0.0)
		var ex_t2: float = 0.0
		while ex_t2 < 3.0 and not bool(m.get("mission_finished")):
			m.advance(STEP)
			ex_t2 += STEP
	var result: Dictionary = m.get("result") as Dictionary
	rec["wave_spawn_sizes"] = wave_sizes
	rec["max_active_enemies"] = max_active
	rec["outcome"] = str(result.get("outcome", ""))
	rec["reason"] = str(result.get("reason", ""))
	rec["waves_repelled"] = int(result.get("waves_repelled", 0))
	rec["nodes_final"] = _node_states(m)
	var ok: bool = (
		str(rec["phase_after_prep"]) == "assault"
		and probe_groups_seen == 3
		and probes_killed == 10
		and str(rec["outcome"]) == "victory"
		and str(rec["reason"]) == "relief_handover"
		and int(rec["waves_repelled"]) == 3
		and wave_sizes == [6, 8, 12]
		and max_active <= 24
		and bool((rec["nodes_final"] as Dictionary).get("all_held", false))
	)
	rec["ok"] = ok
	if not ok:
		_fail("defense victory case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["defense_victory_british"] = rec
	print("GAMEPLAY_CASE defense_victory_british ok=%s probes=%d/%d waves=%s outcome=%s mem_cap=%d" % [
		str(ok), probe_groups_seen, probes_killed, str(wave_sizes), str(rec["outcome"]), max_active,
	])
	await _free_mission(m)


func _node_states(m: Node) -> Dictionary:
	var state = m.get("state")
	var out: Dictionary = {}
	var all_held: bool = true
	for obj_v in (state.get("objectives") as Array):
		var obj: Dictionary = obj_v as Dictionary
		var tid: String = str(obj["target_id"])
		var st: String = str(state.call("node_status", tid))
		out[tid] = st
		if st == "lost":
			all_held = false
	out["all_held"] = all_held
	return out


func _case_defense_loss() -> void:
	var m: Node = await _spawn("ww1_stand_to", "german_empire")
	var state = m.get("state")
	var rec: Dictionary = {}
	# Keep the operator alive so breach timing is measured independently of wounds.
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var t: float = 0.0
	var max_active: int = 0
	var max_exposed_loss: int = 0
	while t < 300.0 and not bool(m.get("mission_finished")):
		m.advance(STEP)
		t += STEP
		max_active = maxi(max_active, int(m.call("_active_enemy_count")))
		var exposed_now: int = 0
		for rec_v in (m.get("enemies") as Array):
			var erec: Dictionary = rec_v as Dictionary
			if bool(erec.get("alive", false)) and bool(erec.get("exposed", false)):
				exposed_now += 1
		max_exposed_loss = maxi(max_exposed_loss, exposed_now)
	var result: Dictionary = m.get("result") as Dictionary
	rec["elapsed"] = snappedf(t, 0.1)
	rec["outcome"] = str(result.get("outcome", ""))
	rec["reason"] = str(result.get("reason", ""))
	rec["nodes"] = _node_states(m)
	rec["max_active_enemies"] = max_active
	rec["max_exposed_runners"] = max_exposed_loss
	var ok: bool = str(rec["outcome"]) == "loss" and str(rec["reason"]) == "line_breached" and not bool((rec["nodes"] as Dictionary).get("all_held", true)) and max_active <= 24 and max_exposed_loss <= 4
	rec["ok"] = ok
	if not ok:
		_fail("defense loss case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["defense_loss_german"] = rec
	print("GAMEPLAY_CASE defense_loss_german ok=%s outcome=%s reason=%s elapsed=%.1f nodes=%s" % [
		str(ok), str(rec["outcome"]), str(rec["reason"]), float(rec["elapsed"]), str(rec["nodes"]),
	])
	await _free_mission(m)


func _case_player_death_and_ff() -> void:
	var m: Node = await _spawn("ww1_over_the_top", "german_empire")
	var player: Node = m.get("player") as Node
	var rec: Dictionary = {}
	var ff: Dictionary = player.call("take_damage", 30.0, Rules.SIDE_GERMAN)
	rec["friendly_fire_blocked"] = (not bool(ff.get("applied", true))) and str(ff.get("reason", "")) == "friendly_fire_disabled"
	rec["health_after_ff"] = float(player.vitals.health)
	var dmg: Dictionary = player.call("take_damage", 150.0, str(m.get("enemy_side")))
	rec["downed"] = bool(dmg.get("downed", false))
	rec["bleed_timer_start"] = snappedf(float(player.vitals.bleed_timer), 0.01)
	rec["enabled_after_down"] = bool(player.enabled)
	m.advance(STEP)
	rec["revive_hook_before_death"] = false
	# Let bleed-out run to completion (12 s).
	var t: float = 0.0
	while t < 13.5 and not bool(m.get("mission_finished")):
		m.advance(STEP)
		t += STEP
	var result: Dictionary = m.get("result") as Dictionary
	rec["bleed_seconds"] = snappedf(t, 0.1)
	rec["outcome"] = str(result.get("outcome", ""))
	rec["reason"] = str(result.get("reason", ""))
	var ok: bool = bool(rec["friendly_fire_blocked"]) and float(rec["health_after_ff"]) == 100.0 and bool(rec["downed"]) \
		and not bool(rec["enabled_after_down"]) and str(rec["outcome"]) == "loss" and str(rec["reason"]) == "bled_out"
	rec["ok"] = ok
	if not ok:
		_fail("death/ff case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["player_death_ff_german"] = rec
	print("GAMEPLAY_CASE player_death_ff_german ok=%s downed=%s outcome=%s reason=%s" % [
		str(ok), str(rec["downed"]), str(rec["outcome"]), str(rec["reason"]),
	])
	await _free_mission(m)


func _case_german_assault_loop() -> void:
	# German-side assault: verify mirrored spawn/objective world mapping and wire state.
	var m: Node = await _spawn("ww1_over_the_top", "german_empire")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var state = m.get("state")
	var rec: Dictionary = {}
	rec["spawn_pos"] = [snappedf(player.position.x, 0.01), snappedf(player.position.z, 0.01)]
	var cache: Array = m.get("_objectives_cache") as Array
	var first_obj: Dictionary = cache[0] as Dictionary
	var fp: Vector3 = first_obj["pos_world"] as Vector3
	rec["first_objective_world"] = [snappedf(fp.x, 0.01), snappedf(fp.z, 0.01)]
	rec["enemy_side"] = str(m.get("enemy_side"))
	rec["enemies_initial"] = int(m.call("_active_enemy_count"))
	rec["weapon"] = str(player.weapon_id)
	var ok: bool = (
		str(rec["enemy_side"]) == "british_commonwealth"
		and str(rec["weapon"]) == "gewehr_98"
		and absf(float((rec["spawn_pos"] as Array)[0]) + 0.3697) < 0.5
		and absf(float((rec["spawn_pos"] as Array)[1]) + 129.97) < 0.5
		and float((rec["first_objective_world"] as Array)[1]) > 80.0
		and int(rec["enemies_initial"]) == 17
	)
	rec["ok"] = ok
	if not ok:
		_fail("german assault mapping failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["german_assault_mapping"] = rec
	print("GAMEPLAY_CASE german_assault_mapping ok=%s spawn=%s first_obj=%s" % [str(ok), str(rec["spawn_pos"]), str(rec["first_objective_world"])])
	await _free_mission(m)


func _case_snapshot_replay() -> void:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var state = m.get("state")
	_advance(m, 50.5)
	_advance(m, 6.0)
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var entry: Dictionary = _find_cache(m, "german_front_bay_1")
	var pos: Vector3 = entry["pos_world"] as Vector3
	player.teleport_to(Vector3(pos.x + 6.0, field.ground_height(pos.x + 6.0, pos.z + 5.0), pos.z + 5.0), 0.0)
	player.set_aim_yaw_pitch(30.0, -2.0)
	m.set_virtual_input({"move": Vector2(0.3, 0.5), "ads": true})
	_advance(m, 2.0)
	var snap: Dictionary = m.get_snapshot()
	# Advance A for 3 s with deterministic input volley.
	var input: Dictionary = {"move": Vector2(0.2, 0.6), "ads": true}
	m.set_virtual_input(input)
	for i in range(30):
		if i == 12 or i == 28:
			m.set_virtual_input({"move": input["move"], "ads": true, "fire": true})
		m.advance(STEP)
	var snap_a: Dictionary = m.get_snapshot()
	var restored: bool = bool(m.restore_snapshot(snap))
	m.set_virtual_input(input)
	for i in range(30):
		if i == 12 or i == 28:
			m.set_virtual_input({"move": input["move"], "ads": true, "fire": true})
		m.advance(STEP)
	var snap_b: Dictionary = m.get_snapshot()
	var ja: String = JSON.stringify(snap_a)
	var jb: String = JSON.stringify(snap_b)
	var cmp_a: Dictionary = snap_a.duplicate(true)
	var cmp_b: Dictionary = snap_b.duplicate(true)
	# Audio seed sequence is cosmetic; compare the full gameplay snapshot state.
	(cmp_a["extras"] as Dictionary).erase("sound_seq")
	(cmp_b["extras"] as Dictionary).erase("sound_seq")
	# Ambient battle has its own full snapshot/restore and cosmetic FX/audio.
	(cmp_a["extras"] as Dictionary).erase("ambient")
	(cmp_b["extras"] as Dictionary).erase("ambient")
	var same: bool = JSON.stringify(cmp_a) == JSON.stringify(cmp_b)
	var rec: Dictionary = {
		"snapshot_bytes": JSON.stringify(snap).length(),
		"restored": restored,
		"replay_equal": same,
		"time_a": float(((snap_a.get("sector", {}) as Dictionary)).get("time", -1.0)),
		"time_b": float(((snap_b.get("sector", {}) as Dictionary)).get("time", -1.0)),
		"enemies_a": ((snap_a.get("extras", {}) as Dictionary).get("enemies", []) as Array).size(),
		"enemies_b": ((snap_b.get("extras", {}) as Dictionary).get("enemies", []) as Array).size(),
		"a_sha": ja.sha256_text(),
		"b_sha": jb.sha256_text(),
		"snap_sound_seq": int((snap.get("extras", {}) as Dictionary).get("sound_seq", -1)),
		"a_sound_seq": int((snap_a.get("extras", {}) as Dictionary).get("sound_seq", -1)),
		"b_sound_seq": int((snap_b.get("extras", {}) as Dictionary).get("sound_seq", -1)),
	}
	if not same:
		# Locate differing top-level/key sections for diagnosis.
		for key in ["sector", "player", "extras"]:
			if JSON.stringify(snap_a.get(key)) != JSON.stringify(snap_b.get(key)):
				rec["diff_section"] = key
		if _args_case == "snapshot":
			var pa: Dictionary = snap_a.get("player", {}) as Dictionary
			var pb: Dictionary = snap_b.get("player", {}) as Dictionary
			for k in pa.keys():
				if JSON.stringify(pa.get(k)) != JSON.stringify(pb.get(k)):
					rec["player_diff_" + str(k)] = [str(pa.get(k)), str(pb.get(k))]
			var ea: Dictionary = snap_a.get("extras", {}) as Dictionary
			var eb: Dictionary = snap_b.get("extras", {}) as Dictionary
			for k in ea.keys():
				if JSON.stringify(ea.get(k)) != JSON.stringify(eb.get(k)):
					rec["extras_diff_" + str(k)] = [str(ea.get(k)), str(eb.get(k))]
	rec["ok"] = restored and same
	if not rec["ok"]:
		_fail("snapshot replay mismatch: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["snapshot_replay"] = rec
	print("GAMEPLAY_CASE snapshot_replay ok=%s bytes=%d restored=%s equal=%s" % [str(rec["ok"]), int(rec["snapshot_bytes"]), str(restored), str(same)])
	await _free_mission(m)
