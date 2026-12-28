extends SceneTree

## Deterministic ladder traversal telemetry + optional Forward+ frame capture.
## Captures start, mount, mid-climb and top step-off frames and writes a JSON
## telemetry trace (positions, yaw/pitch, ladder blend/phase) for smoothness
## assertions outside the engine.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_ladder_probe.gd -- --out=<json>
##   godot --path . --script res://lookdev/trench_runtime/mission_ladder_probe.gd -- --out=<json> --shots=<dir> --width=1280 --height=720

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const LADDER_POS := Vector3(-57.6286, 4.3304, 88.15)

var _args: Dictionary = {}
var _out_path: String = ""
var _shots_dir: String = ""
var _width: int = 1280
var _height: int = 720
var _report: Dictionary = {"schema": "janus-ww1-ladder-probe-v1", "ok": true, "errors": [], "samples": [], "shots": []}


func _initialize() -> void:
	_args = _parse_args()
	_out_path = str(_args.get("out", ""))
	_shots_dir = str(_args.get("shots", ""))
	_width = int(str(_args.get("width", "1280")))
	_height = int(str(_args.get("height", "720")))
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


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("LADDER_PROBE_ERROR %s" % msg)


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


func _capture(name: String) -> void:
	if _shots_dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var out_path: String = _shots_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
	var err: int = img.save_png(out_path)
	(_report["shots"] as Array).append({"name": name, "path": out_path, "save_err": err})
	print("LADDER_SHOT %s err=%d" % [out_path, err])


func _run() -> void:
	_configure_window()
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var m: Node = packed.instantiate() as Node
	m.override_mission_id = "ww1_over_the_top"
	m.override_side = "british_commonwealth"
	m.force_probe_mode = true
	m.force_no_briefing = true
	m.auto_advance = false
	get_root().add_child(m)
	if not bool(m.get("ready_done")):
		var sig: Signal = m.mission_ready
		await sig
	if bool(m.get("load_failed")):
		_fail("mission load failed: %s" % str(m.get("load_error")))
		_finish()
		return
	await m.preload_all_enemy_templates()
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var start_pos_feet := Vector3(LADDER_POS.x, 0.0, LADDER_POS.z + 0.62)
	start_pos_feet.y = field.ground_height(start_pos_feet.x, start_pos_feet.z)
	player.teleport_to(start_pos_feet, 0.0)
	player.set_aim_yaw_pitch(0.0, 0.0)
	m.advance(FRAME_DT)
	await _capture("01_ladder_start")
	var prompt_before: String = str((m.get("hud") as Node).get("prompt_label").get("text"))
	_report["prompt_before"] = prompt_before
	var start_pos: Vector3 = player.position
	var start_yaw: float = float(player.yaw)
	m.press_interact()
	var shot_frames: Dictionary = {5: "02_ladder_mount", 28: "03_ladder_climb", 52: "04_ladder_mid", 110: "05_ladder_mantle", 150: "06_ladder_top_step", 195: "07_ladder_exited"}
	var samples: Array = []
	var prev_pos: Vector3 = player.position
	var max_step: float = 0.0
	var min_y: float = 1.0e9
	var max_y: float = -1.0e9
	var max_yaw_jump: float = 0.0
	var prev_yaw: float = float(player.yaw)
	var started: bool = false
	var completed_frame: int = -1
	for frame in range(215):
		m.advance(FRAME_DT)
		var pos: Vector3 = player.position
		var step_d: float = pos.distance_to(prev_pos)
		max_step = maxf(max_step, step_d)
		var yaw_jump: float = absf(wrapf(float(player.yaw) - prev_yaw, -PI, PI))
		max_yaw_jump = maxf(max_yaw_jump, yaw_jump)
		min_y = minf(min_y, pos.y)
		max_y = maxf(max_y, pos.y)
		var hd: Dictionary = player.call("hd_state")
		if bool(hd.get("traversing", false)):
			started = true
		if started and completed_frame < 0 and not bool(hd.get("traversing", false)):
			completed_frame = frame
		samples.append({
			"frame": frame,
			"t": snappedf(float(frame + 1) * FRAME_DT, 0.0001),
			"x": snappedf(pos.x, 0.0001),
			"y": snappedf(pos.y, 0.0001),
			"z": snappedf(pos.z, 0.0001),
			"yaw_deg": snappedf(rad_to_deg(float(player.yaw)), 0.01),
			"pitch_deg": snappedf(rad_to_deg(float(player.pitch)), 0.01),
			"grounded": bool(hd.get("grounded", true)),
			"traversing": bool(hd.get("traversing", false)),
			"kind": str(hd.get("traversal_kind", "")),
			"ladder_blend": snappedf(float(hd.get("ladder_blend", 0.0)), 0.001),
			"ladder_phase": snappedf(float(hd.get("ladder_phase", 0.0)), 0.001),
			"weapon_visible": bool((player.get("rig") as Object).get("weapon_root").get("visible")) if player.get("rig") != null else false,
		})
		prev_pos = pos
		prev_yaw = float(player.yaw)
		if shot_frames.has(frame):
			await _capture(str(shot_frames[frame]))
	_report["samples"] = samples
	_report["start_pos"] = [snappedf(start_pos.x, 0.0001), snappedf(start_pos.y, 0.0001), snappedf(start_pos.z, 0.0001)]
	_report["end_pos"] = [snappedf(player.position.x, 0.0001), snappedf(player.position.y, 0.0001), snappedf(player.position.z, 0.0001)]
	_report["start_yaw_deg"] = snappedf(rad_to_deg(start_yaw), 0.01)
	_report["end_yaw_deg"] = snappedf(rad_to_deg(float(player.yaw)), 0.01)
	_report["max_step_m"] = snappedf(max_step, 0.0001)
	_report["max_yaw_step_deg"] = snappedf(rad_to_deg(max_yaw_jump), 0.01)
	_report["y_min"] = snappedf(min_y, 0.0001)
	_report["y_max"] = snappedf(max_y, 0.0001)
	_report["started"] = started
	_report["completed_frame"] = completed_frame
	_report["still_traversing"] = bool(player.call("hd_state").get("traversing", false))
	var completed: bool = started and completed_frame >= 0 and not bool(_report["still_traversing"])
	var smooth: bool = max_step < 0.30 and rad_to_deg(max_yaw_jump) < 8.0
	var climbed: bool = float(_report["y_max"]) - float(_report["y_min"]) > 1.2
	var ok: bool = completed and smooth and climbed and prompt_before.contains("LADDER")
	_report["ok"] = ok
	if not ok:
		_fail("ladder traversal failed/unsmooth: completed=%s smooth=%s climbed=%s prompt=%s max_step=%.3f max_yaw_step=%.2f" % [
			str(completed), str(smooth), str(climbed), prompt_before, max_step, rad_to_deg(max_yaw_jump)
		])
	_finish()


func _finish() -> void:
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("LADDER_PROBE_DONE ok=%s errors=%d max_step=%.3f completed_frame=%d" % [
		str(_report["ok"]), (_report["errors"] as Array).size(),
		float(_report.get("max_step_m", -1.0)), int(_report.get("completed_frame", -1)),
	])
	quit(0 if bool(_report["ok"]) else 1)
