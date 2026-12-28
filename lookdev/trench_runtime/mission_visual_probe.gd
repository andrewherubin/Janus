extends SceneTree

## Forward+ evidence + performance probe for the real trench mission scene.
## Usage:
##   godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=shots --shots=<dir> --width=1920 --height=1080
##   godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=bench --bench=<json> --width=1920 --height=1080 --frames=150

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const BENCH_SETTLE_MS := 1200

var _args: Dictionary = {}
var _width: int = 1920
var _height: int = 1080
var _shots_dir: String = ""
var _bench_path: String = ""
var _frames: int = 150
var _warmup: int = 24
var _report: Dictionary = {"ok": true, "errors": [], "shots": [], "bench": [], "load": {}}


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_shots_dir = str(_args.get("shots", ""))
	_bench_path = str(_args.get("bench", ""))
	_frames = int(str(_args.get("frames", "150")))
	_warmup = int(str(_args.get("warmup", "24")))
	_run.call_deferred()


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var t: String = s.substr(2)
		var idx: int = t.find("=")
		if idx >= 0:
			out[t.substr(0, idx)] = t.substr(idx + 1)
		else:
			out[t] = "1"
	return out


func _err(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("VISUAL_PROBE_ERROR %s" % msg)


func _configure_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_root()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.x > _width + 60 and screen.y > _height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(2)
	window.msaa_3d = Viewport.MSAA_2X
	window.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	window.use_taa = false


func _spawn_mission(mission_id: String, side: String) -> Node:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var mission: Node = packed.instantiate() as Node
	mission.override_mission_id = mission_id
	mission.override_side = side
	mission.force_probe_mode = true
	mission.force_no_briefing = true
	mission.auto_advance = false
	get_root().add_child(mission)
	if not bool(mission.get("ready_done")):
		var sig: Signal = mission.mission_ready
		await sig
	if bool(mission.get("load_failed")):
		_err("mission load failed: %s" % str(mission.get("load_error")))
		return mission
	await mission.preload_all_enemy_templates()
	var player: Node = mission.get("player") as Node
	if player != null:
		player.debug_invulnerable = true
	return mission


func _step(mission: Node, seconds: float, input: Dictionary = {}) -> void:
	if not input.is_empty():
		mission.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for i in range(n):
		mission.advance(FRAME_DT)


func _step_clearing_probes(mission: Node, seconds: float, input: Dictionary = {}) -> void:
	if not input.is_empty():
		mission.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for i in range(n):
		mission.advance(FRAME_DT)
		var enemies: Array = mission.get("enemies") as Array
		for rec_v in enemies.duplicate():
			var rec: Dictionary = rec_v as Dictionary
			if bool(rec.get("alive", false)) and str(rec.get("group", "")) == "probe":
				var actor: Node3D = rec.get("actor", null) as Node3D
				var hp: Vector3 = actor.position + Vector3(0.0, 1.0, 0.0) if actor != null and is_instance_valid(actor) else Vector3.ZERO
				mission.call("_damage_enemy", rec, 999.0, "torso", hp)


func _fire_until_shot(m: Node, input: Dictionary) -> bool:
	var player: Node = m.get("player") as Node
	var before: int = int(player.last_snapshot.get("rounds", 0))
	for i in range(90):
		var inp: Dictionary = input.duplicate()
		if i == 0:
			inp["fire"] = true
		m.set_virtual_input(inp)
		m.advance(FRAME_DT)
		if int(player.last_snapshot.get("rounds", before)) < before:
			return true
	return false


func _teleport(mission: Node, x: float, z: float, look_point: Vector3 = Vector3.INF, yaw_deg: float = 0.0, pitch_deg: float = 0.0) -> void:
	var field: WW1TerrainField = mission.get("field") as WW1TerrainField
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var player: Node = mission.get("player") as Node
	player.teleport_to(feet, yaw_deg)
	player.set_aim_yaw_pitch(yaw_deg, pitch_deg)
	if look_point != Vector3.INF:
		player.look_at_world_point(look_point)
	player.step(0.0, {})


func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var step: int = maxi(1, int(w / 160))
	var count: int = 0
	var total: float = 0.0
	var total_sq: float = 0.0
	var y: int = 0
	while y < h:
		var x: int = 0
		while x < w:
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			total += lum
			total_sq += lum * lum
			count += 1
			x += step
		y += step
	var mean: float = total / float(maxi(count, 1))
	var var_v: float = maxf(0.0, total_sq / float(maxi(count, 1)) - mean * mean)
	return {"w": w, "h": h, "mean_lum": snappedf(mean, 0.001), "std_lum": snappedf(sqrt(var_v), 0.001)}


func _capture(name: String) -> Dictionary:
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var out_path: String = _shots_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
	var err: int = img.save_png(out_path)
	var stats: Dictionary = _image_stats(img)
	var rec: Dictionary = {
		"name": name, "path": out_path, "save_err": err,
		"w": stats["w"], "h": stats["h"], "mean_lum": stats["mean_lum"], "std_lum": stats["std_lum"],
		"draw_calls": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
	}
	(_report["shots"] as Array).append(rec)
	print("VISUAL_SHOT %s" % JSON.stringify(rec))
	return rec


func _run() -> void:
	_configure_window()
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	DirAccess.make_dir_recursive_absolute(_bench_path.get_base_dir())
	if str(_args.get("mode", "shots")) == "bench":
		await _run_bench()
	else:
		await _run_shots()
	_finish()


func _hide_briefing(mission: Node) -> void:
	var hud: Node = mission.get("hud") as Node
	hud.call("hide_briefing")


func _run_shots() -> void:
	# --- Assault, British side: briefing, trench start, barrage, NML, combat, ruin.
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	_report["load"]["assault"] = m.get("load_stats")
	var hud: Node = m.get("hud") as Node
	hud.call("show_briefing", m.call("_briefing_title"), m.call("_briefing_body"), m.call("_controls_text"), 60.0)
	await _capture("assault_briefing")
	_hide_briefing(m)
	_step(m, 0.5)
	await _capture("assault_trench_start")
	# Parapet top by the front-line ladder looking into No Man's Land.
	_teleport(m, 8.09, 87.65, Vector3(52.0, 4.2, 24.0))
	_step(m, 0.6)
	await _capture("assault_firestep_nml")
	# Advance to the creeping barrage.
	_step(m, 51.5)
	_teleport(m, 8.09, 87.65, Vector3(52.0, 4.0, 24.0))
	_step(m, 0.8)
	await _capture("assault_barrage_nml")
	# NML crossing by the wire-gap crater.
	_teleport(m, 58.0, 68.5, Vector3(30.0, 4.5, -30.0))
	_step(m, 0.5)
	await _capture("assault_nml_crossing")
	# Combat at the German strongpoint approach (defenders alerted, ADS + muzzle flash).
	_teleport(m, -47.0, -76.0, Vector3(-60.0, 4.7, -95.0))
	_step(m, 0.9, {"ads": true})
	_fire_until_shot(m, {"ads": true})
	await _capture("assault_combat_strongpoint")
	# Ruined farm landmark.
	_teleport(m, 78.0, 10.0, Vector3(90.0, 5.2, 0.0))
	_step(m, 0.4, {"ads": false})
	await _capture("assault_ruin_farm")
	# Result panel hook.
	m.call("_finish_mission", "victory", "relief_handover")
	await _capture("result_screen")
	m.queue_free()
	for i in range(4):
		await process_frame

	# --- Defense, British side: front line probes / counterattack wave.
	var d: Node = await _spawn_mission("ww1_stand_to", "british_commonwealth")
	_report["load"]["defense"] = d.get("load_stats")
	_teleport(d, 8.09, 87.65, Vector3(40.0, 4.2, 20.0))
	_step(d, 0.5)
	await _capture("defense_stand_to_front")
	# Advance into the counterattack wave and let the attackers close in.
	_step_clearing_probes(d, 60.0)
	_step_clearing_probes(d, 180.0 + 90.0 + 15.0 + 0.5)
	_teleport(d, 8.09, 87.65, Vector3(28.0, 4.4, 24.0))
	_step(d, 26.0, {"ads": true})
	await _capture("defense_counterattack_wave")
	_fire_until_shot(d, {"ads": true})
	await _capture("defense_wave_ads_fire")
	d.queue_free()
	for i in range(4):
		await process_frame

	# --- German side, defense (mirrored world) evidence shot.
	var g: Node = await _spawn_mission("ww1_stand_to", "german_empire")
	_teleport(g, -8.09, -87.65, Vector3(-40.0, 4.2, -20.0))
	_step(g, 0.5)
	await _capture("defense_german_front")
	g.queue_free()
	for i in range(4):
		await process_frame


func _station_definitions() -> Array:
	return [
		{"name": "assault_spawn_trench", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "assault_barrage_nml", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "assault_strongpoint_combat", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "assault_ruin_overview", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "defense_wave_front", "mission": "ww1_stand_to", "side": "british_commonwealth"},
		{"name": "defense_german_front", "mission": "ww1_stand_to", "side": "german_empire"},
	]


func _setup_station(m: Node, station_name: String) -> void:
	match station_name:
		"assault_spawn_trench":
			_step(m, 1.0, {"ads": false})
		"assault_barrage_nml":
			_step(m, 51.5, {"ads": false})
			_teleport(m, 8.09, 87.65, Vector3(52.0, 4.0, 24.0))
			_step(m, 1.0, {"ads": false})
		"assault_strongpoint_combat":
			_step(m, 2.0, {"ads": false})
			_teleport(m, -47.0, -76.0, Vector3(-60.0, 4.7, -95.0))
			_step(m, 1.4, {"ads": true})
		"assault_ruin_overview":
			_step(m, 1.0, {"ads": false})
			_teleport(m, 96.0, 18.0, Vector3(88.0, 5.5, -4.0))
			_step(m, 0.5, {"ads": false})
		"defense_wave_front":
			_step_clearing_probes(m, 60.0, {"ads": false})
			_teleport(m, 8.09, 87.65, Vector3(28.0, 4.4, 24.0))
			_step_clearing_probes(m, 180.0 + 90.0 + 15.0 + 26.0, {"ads": false})
			_step(m, 0.5, {"ads": true})
		"defense_german_front":
			_step_clearing_probes(m, 60.0, {"ads": false})
			_teleport(m, -8.09, -87.65, Vector3(-28.0, 4.4, -24.0))
			_step_clearing_probes(m, 180.0 + 90.0 + 15.0 + 26.0, {"ads": false})
			_step(m, 0.5, {"ads": true})


func _drive_station(m: Node, station_name: String, frame_idx: int) -> void:
	var input: Dictionary = {"ads": true}
	if (station_name == "assault_strongpoint_combat" or station_name == "defense_wave_front") and frame_idx % 70 == 30:
		input["fire"] = true
	m.set_virtual_input(input)


func _run_bench() -> void:
	var stations: Array = _station_definitions()
	if _args.has("stations"):
		var wanted: PackedStringArray = str(_args.get("stations")).split(",", false)
		var filtered: Array = []
		for s_v in stations:
			if wanted.has(str((s_v as Dictionary)["name"])):
				filtered.append(s_v)
		stations = filtered
	for st_v in stations:
		var st: Dictionary = st_v as Dictionary
		var sname: String = str(st["name"])
		var m: Node = await _spawn_mission(str(st["mission"]), str(st["side"]))
		if m == null or bool(m.get("load_failed")):
			continue
		await _setup_station(m, sname)
		for i in range(_warmup):
			_drive_station(m, sname, i)
			m.advance(FRAME_DT)
			await RenderingServer.frame_post_draw
		var settle_start: int = Time.get_ticks_msec()
		var settle_i: int = _warmup
		while Time.get_ticks_msec() - settle_start < BENCH_SETTLE_MS:
			_drive_station(m, sname, settle_i)
			m.advance(FRAME_DT)
			settle_i += 1
			await RenderingServer.frame_post_draw
		var deltas: Array[float] = []
		var draws: Array[float] = []
		var prims: Array[float] = []
		var objs: Array[float] = []
		var proc_ms: Array[float] = []
		var phys_ms: Array[float] = []
		var last_usec: int = Time.get_ticks_usec()
		for i in range(_frames):
			_drive_station(m, sname, settle_i + i)
			m.advance(FRAME_DT)
			await RenderingServer.frame_post_draw
			var now: int = Time.get_ticks_usec()
			deltas.append(float(now - last_usec) / 1000.0)
			last_usec = now
			draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
			objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
			proc_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
			phys_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		var sorted: Array[float] = deltas.duplicate()
		sorted.sort()
		var sum_v: float = 0.0
		for v in deltas:
			sum_v += v
		var avg: float = sum_v / float(maxi(deltas.size(), 1))
		var p50: float = sorted[int(float(sorted.size() - 1) * 0.50)]
		var p95: float = sorted[int(float(sorted.size() - 1) * 0.95)]
		var p99: float = sorted[int(float(sorted.size() - 1) * 0.99)]
		var vmax: float = sorted[sorted.size() - 1]
		var worst_count: int = maxi(1, int(ceil(float(sorted.size()) * 0.01)))
		var worst_sum: float = 0.0
		for i in range(sorted.size() - worst_count, sorted.size()):
			worst_sum += sorted[i]
		var low1_ms: float = worst_sum / float(worst_count)
		var fx_counts: Dictionary = (m.get("fx") as Node).call("active_counts")
		var rec: Dictionary = {
			"station": sname,
			"mission": str(st["mission"]),
			"side": str(st["side"]),
			"size": "%dx%d" % [_width, _height],
			"frames": _frames,
			"avg_ms": snappedf(avg, 0.001),
			"median_ms": snappedf(p50, 0.001),
			"p95_ms": snappedf(p95, 0.001),
			"p99_ms": snappedf(p99, 0.001),
			"max_ms": snappedf(vmax, 0.001),
			"one_percent_low_ms": snappedf(low1_ms, 0.001),
			"one_percent_low_fps": snappedf(1000.0 / maxf(low1_ms, 0.001), 0.01),
			"avg_fps": snappedf(1000.0 / maxf(avg, 0.001), 0.01),
			"draw_calls_avg": snappedf(_mean(draws), 0.1),
			"draw_calls_max": int(_max(draws)),
			"primitives_avg": int(round(_mean(prims))),
			"primitives_max": int(_max(prims)),
			"objects_avg": snappedf(_mean(objs), 0.1),
			"process_ms_avg": snappedf(_mean(proc_ms), 0.001),
			"physics_ms_avg": snappedf(_mean(phys_ms), 0.001),
			"active_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"video_mem_mb": snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 0.1),
			"texture_mem_mb": snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, 0.1),
			"buffer_mem_mb": snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0, 0.1),
			"load_ready_ms": int(m.get("_ready_ms")),
			"enemies_active": int(m.call("_active_enemy_count")),
			"fx_active": fx_counts,
			"phase": str((m.get("state") as RefCounted).call("phase")),
			"gpu": RenderingServer.get_video_adapter_name(),
			"renderer": RenderingServer.get_current_rendering_method(),
		}
		(_report["bench"] as Array).append(rec)
		print("VISUAL_BENCH %s" % JSON.stringify(rec))
		m.queue_free()
		for i in range(4):
			await process_frame


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var s: float = 0.0
	for v in values:
		s += v
	return s / float(values.size())


func _max(values: Array[float]) -> float:
	var m: float = 0.0
	for v in values:
		if v > m:
			m = v
	return m


func _finish() -> void:
	_report["size"] = "%dx%d" % [_width, _height]
	_report["gpu"] = RenderingServer.get_video_adapter_name()
	_report["renderer"] = RenderingServer.get_current_rendering_method()
	var out_path: String = _bench_path if _bench_path != "" else _shots_dir.path_join("visual_probe_%dx%d.json" % [_width, _height])
	if not out_path.contains("://") and not out_path.is_empty():
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("VISUAL_PROBE_DONE ok=%s shots=%d bench=%d" % [str(_report["ok"]), (_report["shots"] as Array).size(), (_report["bench"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
