extends Node3D

## WW1 Juniper Trench 256 m pocket world look-dev / perf lab.
##
## Modes after "--":
##   --station=<name> | --stations=a,b,c | --list
##   --shot=<png>            capture one station and quit
##   --shots=<dir>           capture all (or --stations) at --width/--height
##   --bench=<json>          warmed N-frame probe for one station and quit
##   --width=1920 --height=1080 --frames=150 --warmup=24
##   --kit=0 --compress=0 --verbose
## With no args: interactive window, keys 1-7 switch stations, Esc quits.

const WorldScript := preload("res://game/src/ui/ww1_pocket_world.gd")
const PerfOverlayScript := preload("res://game/src/ui/perf_overlay.gd")
const BENCH_MONITOR_SETTLE_MS := 1200

var _args: Dictionary = {}
var _mode: String = ""
var _station_name: String = "overview"
var _verbose: bool = false
var _world: Node3D
var _camera: Camera3D
var _stations: Dictionary = {}
var _station_order: Array[String] = [
	"allied_front_inside", "allied_firestep_nml", "nml_crossing", "german_strongpoint",
	"flooded_basin", "aid_post_support", "overview",
]
var _perf_overlay: CanvasLayer


func _ready() -> void:
	_args = _parse_args()
	_mode = String(_args.get("mode", ""))
	_station_name = String(_args.get("station", "overview"))
	_verbose = _args.has("verbose")
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	if _args.has("list"):
		print("STATIONS " + ",".join(_station_order))
		get_tree().quit(0)
		return
	_configure_window(width, height)
	_configure_render_server()
	_world = WorldScript.new()
	_world.name = "PocketWorld"
	add_child(_world)
	var world_opts: Dictionary = {
		"use_kit": String(_args.get("kit", "1")) != "0",
		"compress_textures": String(_args.get("compress", "0")) != "0",
	}
	_world.call("build_async", world_opts)
	await _world.world_ready
	_build_camera()
	_build_stations()
	_apply_station(_station_name)
	_build_perf_overlay()
	var stats: Dictionary = _world.get("load_stats")
	print("POCKET_WORLD_READY total_ms=%s max_step_ms=%s kit_instances=%d kit_modules=%d terrain_chunks=%d timings=%s" % [
		str(stats.get("total_ms", -1)),
		str(stats.get("max_step_ms", -1)),
		int(stats.get("kit_instances", 0)),
		int(stats.get("kit_modules", 0)),
		int(stats.get("terrain_chunks", 0)),
		JSON.stringify(stats.get("timings_ms", {})),
	])
	if _mode == "shot":
		await _run_shot()
	elif _mode == "shots":
		await _run_shots()
	elif _mode == "bench":
		await _run_bench()


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var stripped: String = s.substr(2)
		var idx: int = stripped.find("=")
		if idx >= 0:
			out[stripped.substr(0, idx)] = stripped.substr(idx + 1)
		else:
			out[stripped] = "1"
	if out.has("shot"):
		out["mode"] = "shot"
	elif out.has("shots"):
		out["mode"] = "shots"
	elif out.has("bench"):
		out["mode"] = "bench"
	return out


func _configure_window(width: int, height: int) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(width, height)
	DisplayServer.window_set_size(Vector2i(width, height))
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.x > width + 60 and screen.y > height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))
	if _mode == "bench":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _configure_render_server() -> void:
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(2)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	get_viewport().use_taa = false


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "PocketCamera"
	_camera.near = 0.06
	_camera.far = 620.0
	_camera.current = true
	add_child(_camera)


func _ground(x: float, z: float) -> float:
	return float(_world.call("ground_height", x, z))


func _build_stations() -> void:
	var terrain: WW1TerrainField = _world.get("terrain")
	# 1) inside British front fire bay looking along the trench toward a traverse
	var inside_x: float = 8.09
	var inside_z: float = 89.1
	var inside_floor: float = terrain.ground_height(inside_x, inside_z)
	# 2) on the fire step of the bay at x~27.8 looking over the parapet/wire gap
	var step_x: float = 28.0
	var step_z: float = 89.1 - 0.88
	var step_parapet_y: float = terrain.ground_height(step_x, 89.1 - 2.05)
	# 3) No Man's Land crossing route just behind the shell-cut wire gap
	var cross_x: float = 58.5
	var cross_z: float = 67.0
	var cross_h: float = _ground(cross_x, cross_z)
	# 4) German strongpoint / pillbox emplacement from the NML approach
	var ger_x: float = -51.0
	var ger_z: float = -80.5
	var ger_h: float = _ground(ger_x, ger_z)
	# 5) flooded crater basin shore looking across the water and causeway wreckage
	var basin_x: float = -54.0
	var basin_z: float = -24.5
	var basin_y: float = _ground(basin_x, basin_z) + 1.75
	# 6) British aid post in the rear support area
	var aid_x: float = 85.4
	var aid_z: float = 145.2
	var aid_y: float = _ground(aid_x, aid_z) + 1.82
	_stations = {
		"allied_front_inside": {
			"pos": Vector3(inside_x - 1.35, inside_floor + 1.64, inside_z + 0.18),
			"target": Vector3(inside_x + 4.8, inside_floor + 1.25, inside_z - 0.12),
			"fov": 82.0,
		},
		"allied_firestep_nml": {
			"pos": Vector3(step_x, step_parapet_y + 1.48, step_z + 0.18),
			"target": Vector3(52.0, step_parapet_y + 0.25, 48.0),
			"fov": 66.0,
		},
		"nml_crossing": {
			"pos": Vector3(cross_x, cross_h + 1.72, cross_z),
			"target": Vector3(-22.0, _ground(-22.0, -48.0) + 2.0, -52.0),
			"fov": 64.0,
		},
		"german_strongpoint": {
			"pos": Vector3(ger_x, ger_h + 1.80, ger_z),
			"target": Vector3(-52.0, _ground(-52.0, -95.0) + 1.0, -95.5),
			"fov": 62.0,
		},
		"flooded_basin": {
			"pos": Vector3(basin_x, basin_y, basin_z),
			"target": Vector3(-72.0, _ground(-70.0, -10.0) + 0.5, -10.0),
			"fov": 64.0,
		},
		"aid_post_support": {
			"pos": Vector3(aid_x, aid_y, aid_z),
			"target": Vector3(90.0, _ground(90.0, 150.0) + 1.05, 150.0),
			"fov": 60.0,
		},
		"overview": {
			"pos": Vector3(-104.0, 44.0, 164.0),
			"target": Vector3(2.0, 3.0, -6.0),
			"fov": 58.0,
		},
	}


func _apply_station(station: String) -> void:
	if not _stations.has(station):
		push_error("unknown station %s" % station)
		station = "overview"
	var def: Dictionary = _stations[station]
	_station_name = station
	_camera.fov = float(def["fov"])
	_camera.position = def["pos"]
	_camera.look_at(def["target"], Vector3.UP)
	if _args.has("cam"):
		var parts: PackedStringArray = String(_args.get("cam")).split(",")
		if parts.size() >= 6:
			_camera.position = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
			_camera.look_at(Vector3(float(parts[3]), float(parts[4]), float(parts[5])), Vector3.UP)
			if _args.has("fov"):
				_camera.fov = float(_args.get("fov"))


func _build_perf_overlay() -> void:
	_perf_overlay = PerfOverlayScript.new()
	_perf_overlay.name = "PerfOverlay"
	_perf_overlay.call("set_tier", String(_args.get("tier", "High")))
	_perf_overlay.call("set_render_scale", get_viewport().scaling_3d_scale)
	add_child(_perf_overlay)
	if String(_args.get("overlay", "0")) == "1":
		_perf_overlay.call("set_overlay_visible", true)


func _wait_frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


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
	return {"w": w, "h": h, "mean_lum": snapped(mean, 0.001), "std_lum": snapped(sqrt(var_v), 0.001)}


func _run_shot() -> void:
	var out_path: String = String(_args.get("shot"))
	await _wait_frames(10)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	var st: Dictionary = _image_stats(img)
	print("POCKET_SHOT station=%s path=%s size=%dx%d err=%d mean=%.3f std=%.3f" % [_station_name, out_path, img.get_width(), img.get_height(), err, float(st["mean_lum"]), float(st["std_lum"])])
	get_tree().quit(0 if err == OK else 1)


func _run_shots() -> void:
	var out_dir: String = String(_args.get("shots"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var list: Array[String] = []
	if _args.has("stations"):
		for s in String(_args.get("stations")).split(",", false):
			list.append(s.strip_edges())
	else:
		list = _station_order.duplicate()
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	var summary: Array = []
	for st_name in list:
		if not _stations.has(st_name):
			push_error("unknown station %s" % st_name)
			continue
		_apply_station(st_name)
		await _wait_frames(8)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var out_path: String = out_dir.path_join("%s_%dx%d.png" % [st_name, width, height])
		var err: int = img.save_png(out_path)
		var st: Dictionary = _image_stats(img)
		var draws: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var objs: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		var rec: Dictionary = {
			"station": st_name, "path": out_path, "w": img.get_width(), "h": img.get_height(), "err": err,
			"mean_lum": st["mean_lum"], "std_lum": st["std_lum"], "draw_calls": draws, "primitives": prims, "objects": objs,
		}
		summary.append(rec)
		print("POCKET_SHOT %s" % JSON.stringify(rec))
	await _wait_frames(2)
	var f: FileAccess = FileAccess.open(out_dir.path_join("shots_%dx%d.json" % [width, height]), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({
			"shots": summary, "size": "%dx%d" % [width, height],
			"gpu": RenderingServer.get_video_adapter_name(),
			"load_stats": _world.get("load_stats"),
		}, "  ") + "\n")
		f.close()
	get_tree().quit(0)


func _run_bench() -> void:
	var out_path: String = String(_args.get("bench"))
	var warmup: int = int(_args.get("warmup", "24"))
	var frames: int = int(_args.get("frames", "150"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var warmup_start_ms: int = Time.get_ticks_msec()
	for i in range(warmup):
		await RenderingServer.frame_post_draw
	while Time.get_ticks_msec() - warmup_start_ms < BENCH_MONITOR_SETTLE_MS:
		await RenderingServer.frame_post_draw
	var deltas: Array[float] = []
	var draws: Array[float] = []
	var prims: Array[float] = []
	var objs: Array[float] = []
	var proc_ms: Array[float] = []
	var phys_ms: Array[float] = []
	var last_usec: int = Time.get_ticks_usec()
	for i in range(frames):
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
	var stats: Dictionary = _world.get("load_stats")
	var result: Dictionary = {
		"station": _station_name,
		"size": "%dx%d" % [int(_args.get("width", "1920")), int(_args.get("height", "1080"))],
		"width": int(_args.get("width", "1920")),
		"height": int(_args.get("height", "1080")),
		"frames": frames,
		"warmup_frames": warmup,
		"tier": String(_args.get("tier", "High")),
		"vsync": false,
		"render_scale": snapped(get_viewport().scaling_3d_scale, 0.001),
		"gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"avg_ms": snapped(avg, 0.001),
		"median_ms": snapped(p50, 0.001),
		"p95_ms": snapped(p95, 0.001),
		"p99_ms": snapped(p99, 0.001),
		"max_ms": snapped(vmax, 0.001),
		"one_percent_low_ms": snapped(low1_ms, 0.001),
		"one_percent_low_fps": snapped(1000.0 / maxf(low1_ms, 0.001), 0.01),
		"avg_fps": snapped(1000.0 / maxf(avg, 0.001), 0.01),
		"draw_calls_avg": snapped(_mean(draws), 0.1),
		"draw_calls_max": int(_max(draws)),
		"primitives_avg": int(round(_mean(prims))),
		"primitives_max": int(_max(prims)),
		"objects_avg": snapped(_mean(objs), 0.1),
		"objects_max": int(_max(objs)),
		"process_ms_avg": snapped(_mean(proc_ms), 0.001),
		"physics_ms_avg": snapped(_mean(phys_ms), 0.001),
		"active_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"video_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 0.1),
		"texture_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, 0.1),
		"buffer_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0, 0.1),
		"kit_instances": int(_world.get("kit_instance_count")),
		"kit_modules": int(_world.get("kit_module_count")),
		"terrain_chunks": int(stats.get("terrain_chunks", 0)),
		"load_stats": stats,
	}
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result, "  ") + "\n")
		f.close()
	print("POCKET_BENCH %s" % JSON.stringify(result))
	get_tree().quit(0)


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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			get_tree().quit(0)
		elif key >= KEY_1 and key <= KEY_7:
			var i: int = key - KEY_1
			if i < _station_order.size():
				_apply_station(_station_order[i])
				print("POCKET_WORLD station=%s" % _station_name)
