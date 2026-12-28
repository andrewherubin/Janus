extends SceneTree

## Forward+ ADS/hip pose evidence probe on the real trench mission runtime:
## captures hip idle/walk/sprint and ADS (idle/crouched-moving/recoil) frames
## for British SMLE and German G98 at the requested resolution and writes
## numerical sight-alignment/hip-forward assertions + JSON.
## Usage:
##   godot --path . --script res://lookdev/trench_runtime/mission_ads_hip_probe.gd -- --out=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0

var _args: Dictionary = {}
var _width: int = 1920
var _height: int = 1080
var _out_dir: String = ""
var _report: Dictionary = {"ok": true, "errors": [], "cases": [], "shots": []}


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_out_dir = str(_args.get("out", "C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/playtest2/feel_audio"))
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
	print("ADS_HIP_ERROR %s" % msg)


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


func _spawn_mission(side: String) -> Node:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var mission: Node = packed.instantiate() as Node
	mission.override_mission_id = "ww1_over_the_top"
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


func _step(m: Node, seconds: float, input: Dictionary = {}) -> void:
	m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for _i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(FRAME_DT)


func _save_frame(dir_path: String, file_name: String) -> Dictionary:
	for _i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var path: String = dir_path.path_join(file_name)
	DirAccess.make_dir_recursive_absolute(dir_path)
	var save_err: int = img.save_png(path)
	var rec: Dictionary = {
		"path": path, "file": file_name, "save_err": save_err,
		"w": img.get_width(), "h": img.get_height(),
	}
	(_report["shots"] as Array).append(rec)
	if save_err != OK:
		_err("png save failed %s err=%d" % [path, save_err])
	if img.get_width() != _width or img.get_height() != _height:
		_err("frame size %dx%d != %dx%d" % [img.get_width(), img.get_height(), _width, _height])
	return rec


func _run() -> void:
	_configure_window()
	var res_tag: String = "%dx%d" % [_width, _height]
	var ads_dir: String = _out_dir.path_join("ads").path_join(res_tag)
	var hip_dir: String = _out_dir.path_join("hip").path_join(res_tag)
	DirAccess.make_dir_recursive_absolute(ads_dir)
	DirAccess.make_dir_recursive_absolute(hip_dir)
	var cases: Array = [
		["british_commonwealth", "british"],
		["german_empire", "german"],
	]
	for case_v in cases:
		var side: String = str(case_v[0])
		var tag: String = str(case_v[1])
		var m: Node = await _spawn_mission(side)
		if bool(m.get("load_failed")):
			_err("case %s load failed" % side)
			m.queue_free()
			await process_frame
			continue
		var player: Node = m.get("player") as Node
		var rec: Dictionary = {"side": side, "weapon": str(player.get("weapon_id")), "frames": {}}
		# Hip idle.
		_step(m, 0.8, {})
		var hip_idle: Dictionary = player.call("measure_hip_alignment")
		rec["hip_idle"] = hip_idle
		rec["frames"]["hip_idle"] = await _save_frame(hip_dir, "%s_hip_idle_%dx%d.png" % [tag, _width, _height])
		# Hip walk.
		_step(m, 0.7, {"move": Vector2(0.0, 1.0)})
		var hip_walk: Dictionary = player.call("measure_hip_alignment")
		rec["hip_walk"] = hip_walk
		rec["frames"]["hip_walk"] = await _save_frame(hip_dir, "%s_hip_walk_%dx%d.png" % [tag, _width, _height])
		# Sprint carry.
		_step(m, 0.8, {"move": Vector2(0.0, 1.0), "sprint": true})
		var hip_sprint: Dictionary = player.call("measure_hip_alignment")
		rec["hip_sprint"] = hip_sprint
		rec["frames"]["hip_sprint"] = await _save_frame(hip_dir, "%s_hip_sprint_%dx%d.png" % [tag, _width, _height])
		# ADS idle (settle after stopping).
		_step(m, 0.4, {})
		_step(m, 0.9, {"ads": true})
		var ads_idle: Dictionary = player.call("measure_sight_alignment")
		rec["ads_idle"] = ads_idle
		rec["frames"]["ads_idle"] = await _save_frame(ads_dir, "%s_ads_idle_%dx%d.png" % [tag, _width, _height])
		# ADS crouched + moving (hold crouch).
		_step(m, 0.3, {"ads": true, "crouch_held": true})
		_step(m, 0.6, {"ads": true, "crouch_held": true, "move": Vector2(0.25, 1.0)})
		var ads_cm: Dictionary = player.call("measure_sight_alignment")
		rec["ads_crouched_moving"] = ads_cm
		rec["frames"]["ads_crouched_moving"] = await _save_frame(ads_dir, "%s_ads_crouched_moving_%dx%d.png" % [tag, _width, _height])
		_step(m, 0.3, {"ads": true, "crouch_held": true})
		_step(m, 0.3, {"ads": true})
		# ADS fire recoil frame.
		_step(m, 0.05, {"ads": true, "fire": true})
		var ads_fire: Dictionary = player.call("measure_sight_alignment")
		rec["ads_fire"] = ads_fire
		rec["frames"]["ads_fire"] = await _save_frame(ads_dir, "%s_ads_fire_%dx%d.png" % [tag, _width, _height])
		# Checks: aim point on screen centre, eye relief, sight calibrated, hip forward.
		var checks: Dictionary = {
			"ads_idle_align_exact": float(ads_idle.get("live_align_error_m", 99.0)) <= 0.001 and float(ads_idle.get("max_offset_pct_viewport", 99.0)) <= 1.0,
			"ads_cm_align_exact": float(ads_cm.get("live_align_error_m", 99.0)) <= 0.001 and float(ads_cm.get("max_offset_pct_viewport", 99.0)) <= 1.0,
			"ads_fire_align_exact": float(ads_fire.get("live_align_error_m", 99.0)) <= 0.001 and float(ads_fire.get("max_offset_pct_viewport", 99.0)) <= 1.0,
			"ads_eye_relief": absf(float(ads_idle.get("eye_relief_m", 0.0)) - 0.20) <= 0.005,
			"sight_calibrated": bool(ads_idle.get("sight_calibrated", false)),
			"hip_yaw": absf(float(hip_idle.get("base_yaw_deg", 99.0))) <= 3.0,
			"hip_pitch": absf(float(hip_idle.get("base_pitch_deg", 99.0))) <= 6.0,
			"hip_walk_yaw": absf(float(hip_walk.get("live_yaw_deg", 99.0))) <= 4.0,
			"sprint_yaw": absf(float(hip_sprint.get("live_yaw_deg", 99.0))) <= 15.0,
			"sprint_lowered": float(hip_sprint.get("live_pitch_deg", 0.0)) <= -5.0,
		}
		rec["checks"] = checks
		var ok: bool = true
		for k in checks.keys():
			if not bool(checks[k]):
				ok = false
				_err("%s check failed: %s" % [tag, str(k)])
		rec["ok"] = ok
		(_report["cases"] as Array).append(rec)
		print("ADS_HIP_CASE %s/%s ok=%s weapon=%s ads_err=%.5f ads_pct=%.3f hip_yaw=%.2f hip_pitch=%.2f" % [
			side, tag, str(ok), str(rec["weapon"]),
			float(ads_idle.get("live_align_error_m", 99.0)),
			float(ads_idle.get("max_offset_pct_viewport", 99.0)),
			float(hip_idle.get("base_yaw_deg", 0.0)),
			float(hip_idle.get("base_pitch_deg", 0.0)),
		])
		m.queue_free()
		for _i in range(3):
			await process_frame
	if _report["ok"]:
		var report_path: String = ads_dir.path_join("ads_hip_%s.json" % res_tag)
		var f: FileAccess = FileAccess.open(report_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
		print("ADS_HIP_DONE ok=true report=%s" % report_path)
	else:
		print("ADS_HIP_DONE ok=false errors=%d" % (_report["errors"] as Array).size())
	quit(0 if bool(_report["ok"]) else 1)
