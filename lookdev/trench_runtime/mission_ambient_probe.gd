extends SceneTree

## Deterministic probe for the ambient/background battle layer: actor counts,
## friendly/enemy exchange cadence, friendly-fire safety, objective/wave
## isolation, determinism, CPU update timing and optional Forward+ screenshots
## / 1920x1080 performance bench.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_ambient_probe.gd -- --out=<json>
##   godot --path . --script res://lookdev/trench_runtime/mission_ambient_probe.gd -- --out=<json> --shots=<dir> --width=1920 --height=1080 --bench=<json>

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0

var _args: Dictionary = {}
var _out_path: String = ""
var _shots_dir: String = ""
var _bench_path: String = ""
var _width: int = 1920
var _height: int = 1080
var _bench_only: bool = false
var _report: Dictionary = {
	"schema": "janus-ww1-ambient-probe-v1", "ok": true, "errors": [],
	"cases": {}, "shots": [], "perf": {},
}


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--out="):
			_out_path = s.substr(6)
		elif s.begins_with("--shots="):
			_shots_dir = s.substr(8)
		elif s.begins_with("--bench="):
			_bench_path = s.substr(8)
		elif s.begins_with("--width="):
			_width = int(s.substr(8))
		elif s.begins_with("--height="):
			_height = int(s.substr(9))
		elif s == "--bench-only":
			_bench_only = true
	_run.call_deferred()


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("AMBIENT_PROBE_ERROR %s" % msg)


func _configure_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var window: Window = get_root()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))


func _capture(mission: Node, name: String) -> void:
	if _shots_dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	mission.advance(1.0 / 60.0)
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var out_path: String = _shots_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
	var err: int = img.save_png(out_path)
	(_report["shots"] as Array).append({"name": name, "path": out_path, "save_err": err})
	print("AMBIENT_SHOT %s err=%d" % [out_path, err])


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
	if m != null and is_instance_valid(m):
		m.queue_free()
	for i in range(3):
		await process_frame


func _ambient_actor_summary(m: Node) -> Array:
	var out: Array = []
	var node: Node = m.get("ambient") as Node
	if node == null:
		return out
	for rec_v in (node.get("_actors") as Array):
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec.get("actor", null) as Node3D
		var pos: Vector3 = actor.position if actor != null and is_instance_valid(actor) else Vector3.ZERO
		out.append({
			"side": str(rec["side"]),
			"state": "down" if bool(rec["dead"]) else str(rec["state"]),
			"pos": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
		})
	return out


func _find_ambient_actor(m: Node, side: String, want_top: bool) -> Vector3:
	var node: Node = m.get("ambient") as Node
	if node == null:
		return Vector3.ZERO
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var best := Vector3.ZERO
	var best_y: float = -1e9
	for rec_v in (node.get("_actors") as Array):
		var rec: Dictionary = rec_v as Dictionary
		if str(rec["side"]) != side or bool(rec["dead"]):
			continue
		var pos: Vector3 = rec["pos"] as Vector3
		if want_top:
			if pos.y > best_y:
				best_y = pos.y
				best = pos
		else:
			if best == Vector3.ZERO:
				best = pos
	if best == Vector3.ZERO:
		return Vector3.ZERO
	return Vector3(best.x, field.ground_height(best.x, best.z), best.z)


func _case_split(seconds: float) -> Dictionary:
	var m: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = false
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var tac: Dictionary = {}
	var start_state: Dictionary = m.call("get_ambient_state") as Dictionary
	tac["initial"] = {
		"actor_count": int(start_state.get("actor_count", 0)),
		"actors_by_side": start_state.get("actors_by_side", {}),
		"ok": bool(start_state.get("ok", false)),
	}
	tac["mission_enemies_initial"] = (m.get("enemies") as Array).size()
	var frames: int = int(round(seconds / FRAME_DT))
	var samples: Array[float] = []
	var max_nodes: int = 0
	for i in range(frames):
		var t0: int = Time.get_ticks_usec()
		m.advance(FRAME_DT)
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		if i % 30 == 0:
			max_nodes = maxi(max_nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	var end_state: Dictionary = m.call("get_ambient_state") as Dictionary
	samples.sort()
	var avg: float = 0.0
	for v in samples:
		avg += v
	avg /= float(maxi(1, samples.size()))
	tac["ambient"] = end_state
	tac["player_health"] = snappedf(float(player.vitals.health), 0.1)
	tac["mission_enemies_after"] = (m.get("enemies") as Array).size()
	tac["kills"] = int(m.get("kills"))
	tac["objectives_done"] = 0
	tac["update_ms_avg"] = snappedf(avg, 0.001)
	tac["update_ms_p95"] = snappedf(samples[int(float(samples.size() - 1) * 0.95)], 0.001)
	tac["update_ms_p99"] = snappedf(samples[int(float(samples.size() - 1) * 0.99)], 0.001)
	tac["max_nodes"] = max_nodes
	tac["tracer_pool"] = int(end_state.get("tracer_pool", 0))
	tac["flash_pool"] = int(end_state.get("flash_pool", 0))
	var actor_states: Dictionary = end_state.get("actor_states", {}) as Dictionary
	tac["actor_states"] = actor_states
	var ok: bool = (
		int(tac["initial"]["actor_count"]) == 28
		and int((tac["initial"]["actors_by_side"] as Dictionary).get("british_commonwealth", 0)) == 18
		and int((tac["initial"]["actors_by_side"] as Dictionary).get("german_empire", 0)) == 10
		and int(end_state.get("actor_count", 0)) == 28
		and int(end_state.get("shots_friend", 0)) >= 20
		and int(end_state.get("shots_enemy", 0)) >= 20
		and int(end_state.get("shots_distant", 0)) >= 20
		and int(end_state.get("shells_fired", 0)) >= 4
		and int(end_state.get("flares_fired", 0)) >= 1
		and int(end_state.get("down_events", 0)) >= 1
		and int(end_state.get("tracer_spawns_total", 0)) >= 50
		and int(end_state.get("flash_spawns_total", 0)) >= 50
		and bool(end_state.get("friendly_ambient_damage_to_player", true)) == false
		and bool(end_state.get("enemy_garrison_damage_to_player", false)) == true
		and bool(end_state.get("enemy_garrison_killable", false)) == true
		and bool(end_state.get("counts_as_mission_enemy", true)) == false
		and bool(end_state.get("affects_objectives", true)) == false
		and bool(end_state.get("affects_wave_or_probe_counts", true)) == false
		and float(tac["player_health"]) == 100.0
		and int(tac["mission_enemies_after"]) == int(tac["mission_enemies_initial"])
		and int(tac["kills"]) == 0
		and int(tac["max_nodes"]) <= 2800
		and int(tac["initial"]["actor_count"]) == 28
		and int(end_state.get("enemy_trench_garrison_actors", 0)) == 6
		and int(end_state.get("enemy_ridge_outpost_actors", 0)) == 4
		and float(tac["update_ms_avg"]) <= 14.0
		and float(tac["update_ms_p95"]) <= 22.0
		and (actor_states.has("engage") or actor_states.has("move") or actor_states.has("duck") or actor_states.has("down"))
		and int(end_state.get("rear_safe_actors", 0)) >= 10
		and int(end_state.get("rear_friendly_actors", 0)) >= 10
		and int(end_state.get("nml_enemy_actors", 0)) >= 3
	)
	tac["ok"] = ok
	if not ok:
		_fail("ambient split case failed: %s" % JSON.stringify(tac))
	(_report["cases"] as Dictionary)["ambient_split_defense_british"] = tac
	await _free_mission(m)
	return tac


func _case_hidden_player_safe() -> Dictionary:
	# Defense prep has no mission enemies: a player crouched hidden in the own
	# trench is safe from the opposing garrison while ambient battle continues;
	# objectives stay untouched.
	var m: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = false
	var state_before: Dictionary = m.call("get_ambient_state") as Dictionary
	var health_before: float = float(player.vitals.health)
	m.set_virtual_input({"crouch_held": true})
	for _i in range(420):
		m.advance(FRAME_DT)
	m.set_virtual_input({})
	var state_after: Dictionary = m.call("get_ambient_state") as Dictionary
	var obj: Array = (m.get("state") as RefCounted).get("objectives") as Array
	var any_lost: bool = false
	for o_v in obj:
		if str((m.get("state") as RefCounted).call("node_status", str((o_v as Dictionary)["target_id"]))) == "lost":
			any_lost = true
	var rec: Dictionary = {
		"health_before": snappedf(health_before, 0.1),
		"health_after": snappedf(float(player.vitals.health), 0.1),
		"downed": bool(player.vitals.downed),
		"mission_enemies": (m.get("enemies") as Array).size(),
		"kills": int(m.get("kills")),
		"any_objective_lost": any_lost,
		"garrison_shots_before": int(state_before.get("garrison_shots_at_player", 0)),
		"garrison_shots_after": int(state_after.get("garrison_shots_at_player", 0)),
		"enemy_shots_delta": int(state_after.get("shots_enemy", 0)) - int(state_before.get("shots_enemy", 0)),
		"friendly_shots_delta": int(state_after.get("shots_friend", 0)) - int(state_before.get("shots_friend", 0)),
		"post_kinds": {},
	}
	for rec_v in ((m.get("ambient") as Node).get("_actors") as Array):
		var ar: Dictionary = rec_v as Dictionary
		var pk: String = str(ar.get("post_kind", ""))
		rec["post_kinds"][pk] = int(rec["post_kinds"].get(pk, 0)) + 1
	rec["ok"] = (
		float(rec["health_after"]) == float(rec["health_before"])
		and not bool(rec["downed"])
		and int(rec["mission_enemies"]) == 0
		and int(rec["kills"]) == 0
		and not bool(rec["any_objective_lost"])
		and int(rec["garrison_shots_after"]) == int(rec["garrison_shots_before"])
		and int(rec["enemy_shots_delta"]) >= 10
		and int(rec["friendly_shots_delta"]) >= 10
		and int((rec["post_kinds"] as Dictionary).get("trench", 0)) == 24
		and int((rec["post_kinds"] as Dictionary).get("ridge_outpost", 0)) == 4
	)
	if not bool(rec["ok"]):
		_fail("ambient hidden-player safety case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["ambient_hidden_player_safe"] = rec
	await _free_mission(m)
	return rec


func _case_objectives_isolated() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var initial_enemies: int = (m.get("enemies") as Array).size()
	var health_before: Dictionary = {}
	for rec_v in (m.get("enemies") as Array):
		var erec: Dictionary = rec_v as Dictionary
		health_before[int(erec["id"])] = float(erec["health"])
	var obj_cache: Array = m.get("_objectives_cache") as Array
	var initial_done: int = 0
	for o_v in ((m.get("state") as RefCounted).get("objectives") as Array):
		if bool((m.get("state") as RefCounted).call("objective_done", o_v)):
			initial_done += 1
	for i in range(480):
		m.advance(FRAME_DT)
	var state_after: Dictionary = m.call("get_ambient_state") as Dictionary
	var alive_enemies: int = 0
	var damaged_enemies: int = 0
	for rec_v in (m.get("enemies") as Array):
		var erec2: Dictionary = rec_v as Dictionary
		if bool(erec2.get("alive", false)):
			alive_enemies += 1
		if float(erec2["health"]) < float(health_before.get(int(erec2["id"]), 0.0)) - 0.001:
			damaged_enemies += 1
	var done_after: int = 0
	for o_v in ((m.get("state") as RefCounted).get("objectives") as Array):
		if bool((m.get("state") as RefCounted).call("objective_done", o_v)):
			done_after += 1
	var rec: Dictionary = {
		"initial_enemies": initial_enemies,
		"alive_enemies_after_8s": alive_enemies,
		"damaged_enemies": damaged_enemies,
		"objectives_done_before": initial_done,
		"objectives_done_after": done_after,
		"kills": int(m.get("kills")),
		"ambient_actor_count": int(state_after.get("actor_count", 0)),
		"ambient_shots_friend": int(state_after.get("shots_friend", 0)),
		"ambient_shots_enemy": int(state_after.get("shots_enemy", 0)),
		"mission_enemy_records": (m.get("enemies") as Array).size(),
		"ok": (
			alive_enemies == initial_enemies
			and damaged_enemies == 0
			and int(m.get("kills")) == 0
			and done_after == initial_done
			and int(state_after.get("actor_count", 0)) == 28
			and int(state_after.get("shots_friend", 0)) > 0
			and int(state_after.get("shots_enemy", 0)) > 0
			and (m.get("enemies") as Array).size() == initial_enemies
			and int(obj_cache.size()) >= 5
		),
	}
	if not bool(rec["ok"]):
		_fail("ambient objective/enemy isolation case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["ambient_objectives_enemies_isolated"] = rec
	await _free_mission(m)
	return rec


func _case_determinism() -> Dictionary:
	var states: Array = []
	for run_idx in range(2):
		var m: Node = await _spawn("ww1_stand_to", "german_empire", 1916)
		for i in range(600):
			m.advance(FRAME_DT)
		states.append({
			"state": m.call("get_ambient_state") as Dictionary,
			"actors": _ambient_actor_summary(m),
		})
		await _free_mission(m)
	var equal: bool = JSON.stringify(states[0]) == JSON.stringify(states[1])
	var rec: Dictionary = {
		"equal": equal,
		"run0_shots_friend": int(((states[0] as Dictionary)["state"] as Dictionary).get("shots_friend", -1)),
		"run0_shots_enemy": int(((states[0] as Dictionary)["state"] as Dictionary).get("shots_enemy", -1)),
		"run0_actor_count": int(((states[0] as Dictionary)["state"] as Dictionary).get("actor_count", -1)),
		"ok": equal and int(((states[0] as Dictionary)["state"] as Dictionary).get("actor_count", 0)) == 28,
	}
	if not bool(rec["ok"]):
		_fail("ambient determinism case failed: %s" % JSON.stringify(rec))
	(_report["cases"] as Dictionary)["ambient_determinism"] = rec
	return rec


func _wait_for_ambient_fx(m: Node, min_tracers: int = 2, min_flashes: int = 1, want_new_shell: bool = false, max_frames: int = 420) -> void:
	var before_shells: int = int((m.call("get_ambient_state") as Dictionary).get("shells_fired", 0))
	var shell_seen: bool = false
	for i in range(max_frames):
		m.advance(FRAME_DT)
		var st: Dictionary = m.call("get_ambient_state") as Dictionary
		if want_new_shell and int(st.get("shells_fired", 0)) > before_shells:
			shell_seen = true
			for j in range(18):
				m.advance(FRAME_DT)
		if want_new_shell and not shell_seen:
			continue
		if int(st.get("active_tracers", 0)) >= min_tracers and int(st.get("active_flashes", 0)) >= min_flashes:
			return


func _run_visual_evidence() -> void:
	if _shots_dir == "" and _bench_path == "":
		return
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	# Advance a few seconds so ambient bursts, distant tracers and shells are active.
	for i in range(150):
		m.advance(FRAME_DT)
	if _shots_dir != "":
		# 1) Friendly line view: stand in the trench next to ambient friendlies.
		var friendly_spot: Vector3 = _find_ambient_actor(m, "british_commonwealth", false)
		var vp := Vector3(friendly_spot.x - 3.2, 0.0, friendly_spot.z + 1.4)
		player.teleport_to(Vector3(vp.x, field.ground_height(vp.x, vp.z), vp.z), 0.0)
		player.look_at_world_point(friendly_spot + Vector3(0.0, 1.35, 0.0))
		await _wait_for_ambient_fx(m, 1, 1, false)
		await _capture(m, "ambient_friendly_line")
		# 2) Own parapet/top looking across NML toward distant battle.
		var top_x: float = -18.0
		var top_z: float = 86.6
		player.teleport_to(Vector3(top_x, field.ground_height(top_x, top_z), top_z), 0.0)
		player.set_aim_yaw_pitch(0.0, 1.0)
		await _wait_for_ambient_fx(m, 2, 1, true)
		await _capture(m, "ambient_top_nml")
		# 3) Advance into No Man's Land looking at the enemy line activity.
		var nml_x: float = 10.0
		var nml_z: float = -40.0
		player.teleport_to(Vector3(nml_x, field.ground_height(nml_x, nml_z), nml_z), 0.0)
		player.set_aim_yaw_pitch(0.0, -1.5)
		await _wait_for_ambient_fx(m, 2, 1, false)
		await _capture(m, "ambient_nml_enemy_line")
		# 4) Near enemy trench with ambient enemies on the parapet/trench.
		var enemy_spot: Vector3 = _find_ambient_actor(m, "german_empire", true)
		var ep := Vector3(enemy_spot.x + 6.0, 0.0, enemy_spot.z - 8.0)
		if absf(ep.x) < 126.0 and absf(ep.z) < 158.0:
			player.teleport_to(Vector3(ep.x, field.ground_height(ep.x, ep.z), ep.z), 0.0)
			player.look_at_world_point(enemy_spot + Vector3(0.0, 1.35, 0.0))
			await _wait_for_ambient_fx(m, 2, 1, false)
			await _capture(m, "ambient_enemy_trench")
	if _bench_path != "":
		await _run_bench(m)
	await _free_mission(m)


func _run_bench(m: Node) -> void:
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	# Benchmark representative exposed NML/top view with both ambient sides and distant battle active.
	var bx: float = 4.0
	var bz: float = 30.0
	player.teleport_to(Vector3(bx, field.ground_height(bx, bz), bz), 0.0)
	player.set_aim_yaw_pitch(0.0, 2.0)
	m.auto_advance = false
	Engine.max_fps = 0
	for i in range(45):
		m.advance(FRAME_DT)
		await RenderingServer.frame_post_draw
	var settle_start: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - settle_start < 1200:
		m.advance(FRAME_DT)
		await RenderingServer.frame_post_draw
	var times: Array[float] = []
	var draws_max: int = 0
	var prims_max: int = 0
	var last_usec: int = Time.get_ticks_usec()
	var advance_ms: Array[float] = []
	for i in range(150):
		var a0: int = Time.get_ticks_usec()
		m.advance(FRAME_DT)
		advance_ms.append(float(Time.get_ticks_usec() - a0) / 1000.0)
		await RenderingServer.frame_post_draw
		var now_usec: int = Time.get_ticks_usec()
		times.append(float(now_usec - last_usec) / 1000.0)
		last_usec = now_usec
		draws_max = maxi(draws_max, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims_max = maxi(prims_max, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	times.sort()
	var avg: float = 0.0
	for v in times:
		avg += v
	avg /= float(maxi(1, times.size()))
	var p95: float = times[int(float(times.size() - 1) * 0.95)]
	var p99: float = times[int(float(times.size() - 1) * 0.99)]
	var advance_sum: float = 0.0
	for v in advance_ms:
		advance_sum += v
	var advance_avg: float = advance_sum / float(maxi(1, advance_ms.size()))
	var ambient_node: Node3D = m.get("ambient") as Node3D
	if ambient_node != null:
		ambient_node.visible = false
	for i in range(30):
		m.advance(FRAME_DT)
		await RenderingServer.frame_post_draw
	var base_times: Array[float] = []
	var base_last: int = Time.get_ticks_usec()
	for i in range(90):
		m.advance(FRAME_DT)
		await RenderingServer.frame_post_draw
		var bn: int = Time.get_ticks_usec()
		base_times.append(float(bn - base_last) / 1000.0)
		base_last = bn
	var base_sum: float = 0.0
	for v in base_times:
		base_sum += v
	var baseline_avg: float = base_sum / float(maxi(1, base_times.size()))
	var ambient_state: Dictionary = m.call("get_ambient_state") as Dictionary
	var bench: Dictionary = {
		"advance_ms_avg": snappedf(advance_avg, 0.001),
		"baseline_no_ambient_avg_ms": snappedf(baseline_avg, 0.01),
		"baseline_draws": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		"baseline_prims": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
		"resolution": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"frames": times.size(),
		"avg_ms": snappedf(avg, 0.01),
		"p95_ms": snappedf(p95, 0.01),
		"p99_ms": snappedf(p99, 0.01),
		"max_ms": snappedf(times[times.size() - 1], 0.01),
		"draws_max": draws_max,
		"prims_max": prims_max,
		"ambient_actors": int(ambient_state.get("actor_count", 0)),
		"visible_actors": int(ambient_state.get("visible_actors", 0)),
		"ok": (
			avg <= 16.67 and p95 <= 18.5 and p99 <= 33.0
			and draws_max <= 1100 and prims_max <= 2200000
			and int(ambient_state.get("actor_count", 0)) == 28
		),
	}
	(_report["perf"] as Dictionary)["ambient_nml_view_1080p"] = bench
	if not bool(bench["ok"]):
		_fail("ambient perf bench failed: %s" % JSON.stringify(bench))
	var f: FileAccess = FileAccess.open(_bench_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(bench, "  ") + "\n")
		f.close()


func _run() -> void:
	_configure_window()
	if not _bench_only:
		await _case_split(32.0)
		await _case_hidden_player_safe()
		await _case_objectives_isolated()
		await _case_determinism()
	await _run_visual_evidence()
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("AMBIENT_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
