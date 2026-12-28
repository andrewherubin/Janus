extends SceneTree

## Forward+ reload animation evidence probe on the real trench mission
## runtime: fires one round, requests a real R reload, captures a 12-frame
## sequence per weapon at 1920x1080 with the live HUD/ammo/reserve readout,
## records deterministic phase/timing/no-snap/return telemetry, and builds
## contact sheets. Usage:
##   godot --path . --script res://lookdev/trench_runtime/mission_reload_probe.gd -- --out=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const STEP_DT := 0.1

var _args: Dictionary = {}
var _width: int = 1920
var _height: int = 1080
var _out_dir: String = ""
var _report: Dictionary = {"ok": true, "errors": [], "weapons": [], "sheets": []}


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_out_dir = str(_args.get("out", "C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/playtest_fixes/guidance/reload"))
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
	print("RELOAD_PROBE_ERROR %s" % msg)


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
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(FRAME_DT)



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


func _music_dir_for(side: String) -> String:
	return _out_dir.path_join("british_smle" if side == "british_commonwealth" else "german_g98")


func _save_frame(dir_path: String, prefix: String, index: int, tag: String, m: Node, player: Node) -> Dictionary:
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var file_name: String = "%s_reload_%02d_%s.png" % [prefix, index, tag]
	var file_path: String = dir_path.path_join(file_name)
	var save_err: int = img.save_png(file_path)
	var stats: Dictionary = _image_stats(img)
	var snap: Dictionary = player.last_snapshot as Dictionary
	return {
		"index": index,
		"file": file_name,
		"path": file_path,
		"save_err": save_err,
		"w": stats["w"], "h": stats["h"],
		"mean_lum": stats["mean_lum"], "std_lum": stats["std_lum"],
		"state": str(snap.get("state", "")),
		"reload_phase": str(snap.get("reload_phase", "")),
		"reload_phase_progress": snappedf(float(snap.get("reload_phase_progress", 0.0)), 0.001),
		"reload_elapsed": snappedf(float(snap.get("reload_elapsed", 0.0)), 0.001),
		"reload_pose": snappedf(float(snap.get("reload_pose", 0.0)), 0.001),
		"rounds": int(snap.get("rounds", 0)),
		"reserve_ammo": int(player.reserve_ammo),
		"reload_in_progress": bool(player.get("reload_in_progress")),
		"mag_drop_m": snappedf(float(snap.get("mag_drop_m", 0.0)), 0.001),
		"clip_stage": str(snap.get("clip_stage", "")),
		"clip_rounds_pushed": int(snap.get("clip_rounds_pushed", 0)),
	}


func _run_weapon(side: String) -> void:
	var wid: String = "smle_no1_mk3" if side == "british_commonwealth" else "gewehr_98"
	var prefix: String = "smle" if wid == "smle_no1_mk3" else "g98"
	var dur: float = 2.45 if wid == "smle_no1_mk3" else 2.62
	var dir_path: String = _music_dir_for(side)
	DirAccess.make_dir_recursive_absolute(dir_path)
	var m: Node = await _spawn_mission(side)
	if bool(m.get("load_failed")):
		return
	var player: Node = m.get("player") as Node
	await _step(m, 0.8)
	# Fire one round and wait for the automatic bolt cycle to finish.
	m.set_virtual_input({"fire": true})
	m.advance(FRAME_DT)
	m.set_virtual_input({})
	var cap_now: int = int(player.last_snapshot.get("magazine_capacity", 10))
	var guard: int = 0
	while guard < 100 and int(player.last_snapshot.get("rounds", 99)) >= cap_now:
		m.advance(FRAME_DT)
		guard += 1
	guard = 0
	while guard < 120 and not (str(player.last_snapshot.get("state", "")) == "hip" and bool(player.last_snapshot.get("bolt_ready", false))):
		m.advance(FRAME_DT)
		guard += 1
	_step(m, 0.25)
	var frames: Array = []
	var capacity: int = int(player.last_snapshot.get("magazine_capacity", 10))
	var rounds_before: int = int(player.last_snapshot.get("rounds", 0))
	var reserve_before: int = int(player.reserve_ammo)
	var pre: Dictionary = await _save_frame(dir_path, prefix, 0, "pre", m, player)
	frames.append(pre)
	# Request the real player reload through the real input path.
	var ratios: Array = [0.045, 0.14, 0.25, 0.38, 0.52, 0.64, 0.74, 0.83, 0.91, 0.975]
	var max_weapon_pos_step: float = 0.0
	var max_weapon_rot_step_deg: float = 0.0
	var max_wrist_step: float = 0.0
	var max_wrist_step_phase: String = ""
	var max_contact_err: float = 0.0
	var max_left_err: float = 0.0
	var max_ik_err: float = 0.0
	var phases_seen: Array = []
	var phase_first_t: Dictionary = {}
	var prev_phase: String = ""
	var reload_finished_t: float = -1.0
	var reload_step_frames: int = 0
	var mid_rounds_max: int = rounds_before
	var mid_reserve_min: int = reserve_before
	var mid_reserve_max: int = reserve_before
	var rig = player.get("rig")
	var started: bool = false
	var next_idx: int = 0
	var t_sim: float = 0.0
	var guard2: int = 0
	while guard2 < 700:
		guard2 += 1
		var before_wxf: Transform3D = rig.get("_last_weapon_xf") as Transform3D
		var before_diag: Dictionary = rig.get("_last_manip_diag") as Dictionary
		var before_wrist: Vector3 = before_diag.get("right_wrist_local", Vector3.ZERO) as Vector3
		if not started:
			m.set_virtual_input({"reload": true})
			m.advance(FRAME_DT)
			m.set_virtual_input({})
			started = true
		else:
			m.advance(FRAME_DT)
		reload_step_frames += 1
		t_sim += FRAME_DT
		var after_wxf: Transform3D = rig.get("_last_weapon_xf") as Transform3D
		var after_diag: Dictionary = rig.get("_last_manip_diag") as Dictionary
		var after_wrist: Vector3 = after_diag.get("right_wrist_local", Vector3.ZERO) as Vector3
		max_weapon_pos_step = maxf(max_weapon_pos_step, after_wxf.origin.distance_to(before_wxf.origin))
		max_weapon_rot_step_deg = maxf(max_weapon_rot_step_deg, rad_to_deg(before_wxf.basis.get_rotation_quaternion().angle_to(after_wxf.basis.get_rotation_quaternion())))
		var wstep: float = after_wrist.distance_to(before_wrist)
		if wstep > max_wrist_step:
			max_wrist_step = wstep
			max_wrist_step_phase = "%s/%.2f" % [str(player.last_snapshot.get("reload_phase", "")), float(player.last_snapshot.get("reload_phase_progress", 0.0))]
		var manip: Dictionary = rig.call("measure_manipulation")
		var ik: Dictionary = rig.call("measure_ik")
		var ck: String = str(manip.get("contact_kind", "grip"))
		if bool(manip.get("active", false)) and ck in ["bolt", "mag", "clip"]:
			max_contact_err = maxf(max_contact_err, float(manip.get("contact_error_m", 0.0)))
		max_left_err = maxf(max_left_err, float(manip.get("left_palm_fore_error_m", 0.0)))
		max_ik_err = maxf(max_ik_err, float(ik.get("ik_error_max_m", 0.0)))
		var snap: Dictionary = player.last_snapshot as Dictionary
		var st: String = str(snap.get("state", ""))
		var el: float = float(snap.get("reload_elapsed", 0.0))
		if st == "reload":
			var rph: String = str(snap.get("reload_phase", ""))
			if rph != prev_phase:
				phases_seen.append(rph)
				if not phase_first_t.has(rph):
					phase_first_t[rph] = snappedf(el, 0.001)
				prev_phase = rph
			mid_rounds_max = maxi(mid_rounds_max, int(player.last_snapshot.get("rounds", 0)))
			mid_reserve_min = mini(mid_reserve_min, int(player.reserve_ammo))
			mid_reserve_max = maxi(mid_reserve_max, int(player.reserve_ammo))
			if next_idx < ratios.size() and el >= float(ratios[next_idx]) * dur - 0.0006:
				var fr: Dictionary = await _save_frame(dir_path, prefix, frames.size(), "in_%02d" % next_idx, m, player)
				frames.append(fr)
				next_idx += 1
		elif started and int(player.last_snapshot.get("rounds", 0)) == capacity:
			reload_finished_t = t_sim
			break
	# Settle and capture the returned hip pose.
	_step(m, 0.12)
	var final_xf: Transform3D = rig.get("_last_weapon_xf") as Transform3D
	var hip_xf: Transform3D = rig.get("hip_xf") as Transform3D
	var return_err: float = final_xf.origin.distance_to(hip_xf.origin)
	var return_rot: float = rad_to_deg(final_xf.basis.get_rotation_quaternion().angle_to(hip_xf.basis.get_rotation_quaternion()))
	var post: Dictionary = await _save_frame(dir_path, prefix, frames.size(), "post", m, player)
	frames.append(post)
	var rec: Dictionary = {
		"side": side,
		"weapon": wid,
		"capacity": capacity,
		"frames": frames,
		"phases_seen": phases_seen,
		"phase_first_t": phase_first_t,
		"reload_duration_rule_s": dur,
		"reload_completed_s": snappedf(reload_finished_t, 0.001),
		"rounds_before": rounds_before,
		"reserve_before": reserve_before,
		"mid_reload_rounds_max": mid_rounds_max,
		"mid_reload_reserve_min": mid_reserve_min,
		"mid_reload_reserve_max": mid_reserve_max,
		"rounds_after": int(player.last_snapshot.get("rounds", 0)),
		"reserve_after": int(player.reserve_ammo),
		"max_weapon_pos_step_m": snappedf(max_weapon_pos_step, 0.0001),
		"max_weapon_rot_step_deg": snappedf(max_weapon_rot_step_deg, 0.01),
		"max_right_wrist_step_m": snappedf(max_wrist_step, 0.0001),
		"max_right_wrist_step_at": max_wrist_step_phase,
		"max_contact_error_m": snappedf(max_contact_err, 0.0001),
		"max_left_palm_fore_error_m": snappedf(max_left_err, 0.0001),
		"max_ik_error_m": snappedf(max_ik_err, 0.0001),
		"weapon_return_err_m": snappedf(return_err, 0.0001),
		"weapon_return_rot_deg": snappedf(return_rot, 0.001),
	}
	# Deterministic checks.
	var expected_phases: Array = ["bolt_open", "mag_release", "mag_drop", "mag_fetch", "mag_insert", "mag_seat", "bolt_close", "ready"] if wid == "smle_no1_mk3" else ["bolt_open", "clip_guide", "clip_insert", "round_push", "clip_eject", "bolt_close", "ready"]
	if phases_seen != expected_phases:
		_err("%s phases mismatch: %s" % [wid, str(phases_seen)])
	if absf(reload_finished_t - dur) > 0.07:
		_err("%s reload duration %.3f vs %.2f" % [wid, reload_finished_t, dur])
	if rounds_before != capacity - 1:
		_err("%s rounds before reload %d != %d" % [wid, rounds_before, capacity - 1])
	if mid_rounds_max != rounds_before:
		_err("%s rounds changed mid-reload (%d)" % [wid, mid_rounds_max])
	if mid_reserve_min != reserve_before or mid_reserve_max != reserve_before:
		_err("%s reserve changed mid-reload (%d..%d vs %d)" % [wid, mid_reserve_min, mid_reserve_max, reserve_before])
	if int(player.last_snapshot.get("rounds", 0)) != capacity or int(player.reserve_ammo) != reserve_before - 1:
		_err("%s ammo/reserve after reload rounds=%d reserve=%d" % [wid, int(player.last_snapshot.get("rounds", 0)), int(player.reserve_ammo)])
	if max_weapon_pos_step > 0.03 or max_weapon_rot_step_deg > 9.0:
		_err("%s weapon pose step too large pos=%.3f rot=%.2f" % [wid, max_weapon_pos_step, max_weapon_rot_step_deg])
	if max_wrist_step > 0.06:
		_err("%s right wrist step too large %.3f" % [wid, max_wrist_step])
	if max_contact_err > 0.045 or max_left_err > 0.03 or max_ik_err > 0.003:
		_err("%s contact/IK error too large c=%.3f l=%.3f ik=%.4f" % [wid, max_contact_err, max_left_err, max_ik_err])
	if return_err > 0.001 or return_rot > 0.1:
		_err("%s weapon did not return to hip pose err=%.4f rot=%.3f" % [wid, return_err, return_rot])
	_report["weapons"].append(rec)
	print("RELOAD_MISSION_CASE weapon=%s dur=%.3f phases=%d rounds=%d->%d reserve=%d->%d wpn_step=%.3f/%.2f wrist_step=%.3f contact=%.3f return=%.4f" % [
		wid, reload_finished_t, phases_seen.size(), rounds_before, int(player.last_snapshot.get("rounds", 0)),
		reserve_before, int(player.reserve_ammo), max_weapon_pos_step, max_weapon_rot_step_deg,
		max_wrist_step, max_contact_err, return_err,
	])
	m.queue_free()
	for i in range(4):
		await process_frame


func _make_sheet(out_path: String, items: Array, cols: int, tile_w: int, tile_h: int) -> void:
	if items.is_empty():
		return
	var rows: int = int(ceil(float(items.size()) / float(cols)))
	var sheet: Image = Image.create(cols * tile_w, rows * tile_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.022, 0.02, 1.0))
	for i in range(items.size()):
		var item: Dictionary = items[i] as Dictionary
		var img: Image = Image.new()
		if img.load(str(item["path"])) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i((i % cols) * tile_w, (i / cols) * tile_h))
	var err: int = sheet.save_png(out_path)
	_report["sheets"].append({"path": out_path, "tiles": items.size(), "cols": cols, "rows": rows, "save_err": err})
	print("RELOAD_MISSION_SHEET %s tiles=%d err=%d" % [out_path, items.size(), int(err)])


func _run() -> void:
	_configure_window()
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _run_weapon("british_commonwealth")
	await _run_weapon("german_empire")
	var sheet_dir: String = _out_dir.path_join("sheets")
	DirAccess.make_dir_recursive_absolute(sheet_dir)
	var all_items: Array = []
	for rec_v in (_report["weapons"] as Array):
		var rec: Dictionary = rec_v as Dictionary
		var items: Array = rec["frames"] as Array
		_make_sheet(sheet_dir.path_join("%s_reload_sheet_%dx%d.png" % [str(rec["weapon"]), _width, _height]), items, 4, 640, 360)
		for it in items:
			all_items.append(it)
	_make_sheet(sheet_dir.path_join("reload_all_sheet_%dx%d.png" % [_width, _height]), all_items, 4, 640, 360)
	_report["size"] = "%dx%d" % [_width, _height]
	_report["gpu"] = RenderingServer.get_video_adapter_name()
	var report_path: String = _out_dir.path_join("mission_reload_probe_%dx%d.json" % [_width, _height])
	var f: FileAccess = FileAccess.open(report_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "  ") + "\n")
		f.close()
	print("RELOAD_PROBE_DONE ok=%s weapons=%d errors=%d report=%s" % [
		str(_report["ok"]), (_report["weapons"] as Array).size(), (_report["errors"] as Array).size(), report_path,
	])
	quit(0 if bool(_report["ok"]) else 1)
