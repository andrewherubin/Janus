extends SceneTree

## Forward+ mission guidance evidence probe: captures staged briefing, spawn,
## over-the-top/NML, objective progression, counterattack and defense-threat
## states at 1920x1080 / 1600x900 / 1280x720 with contact sheets and a JSON
## report of the live guidance headline/sub/hint/marker/pointer state.
## Usage:
##   godot --path . --script res://lookdev/trench_runtime/mission_guidance_probe.gd -- --out=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const STEP_DT := 0.1

var _args: Dictionary = {}
var _width: int = 1920
var _height: int = 1080
var _out_dir: String = ""
var _sheets_dir: String = ""
var _report: Dictionary = {"ok": true, "errors": [], "shots": [], "sheets": []}
var _sheet_shots: Array = []


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_out_dir = str(_args.get("out", "C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/playtest_fixes/guidance/mission/1920x1080"))
	_sheets_dir = _out_dir.path_join("..").path_join("sheets_%dx%d" % [_width, _height]).simplify_path()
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
	print("GUIDANCE_PROBE_ERROR %s" % msg)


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


func _step(m: Node, seconds: float, input: Dictionary = {}) -> void:
	m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(FRAME_DT)


func _step_fast(m: Node, seconds: float, input: Dictionary = {}) -> void:
	m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / STEP_DT)))
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(STEP_DT)


func _teleport(m: Node, x: float, z: float, look_point: Vector3 = Vector3.INF, yaw_deg: float = 0.0) -> void:
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var player: Node = m.get("player") as Node
	player.teleport_to(feet, yaw_deg)
	if look_point != Vector3.INF:
		player.look_at_world_point(look_point)
	player.step(0.0, {})


func _teleport_look_guidance(m: Node, x: float, z: float, height_offset: float = 2.0) -> void:
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var g: Dictionary = m.get("_guidance") as Dictionary
	var target: Vector3 = (g.get("active_world", Vector3.ZERO) as Vector3) + Vector3(0.0, height_offset, 0.0)
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var player: Node = m.get("player") as Node
	player.teleport_to(feet, 0.0)
	player.look_at_world_point(target)
	player.step(0.0, {})


func _find_cache(m: Node, target_id: String) -> Dictionary:
	for e_v in (m.get("_objectives_cache") as Array):
		var e: Dictionary = e_v as Dictionary
		if str(e["target_id"]) == target_id:
			return e
	return {}


func _kill_enemies_near(m: Node, pos: Vector3, radius: float) -> int:
	var killed: int = 0
	for rec_v in (m.get("enemies") as Array).duplicate():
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


func _complete_objective(m: Node, obj_index: int) -> bool:
	var state = m.get("state")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var objectives: Array = state.get("objectives") as Array
	if obj_index < 0 or obj_index >= objectives.size():
		return false
	var obj: Dictionary = objectives[obj_index] as Dictionary
	if bool(state.call("objective_done", obj)):
		return true
	var entry: Dictionary = _find_cache(m, str(obj["target_id"]))
	var pos: Vector3 = entry["pos_world"] as Vector3
	var radius: float = float(entry["radius"])
	player.teleport_to(Vector3(pos.x, field.ground_height(pos.x, pos.z), pos.z), 0.0)
	_step_fast(m, 0.2)
	_kill_enemies_near(m, pos, radius + 4.5)
	m.set("_debug_interact_hold", true)
	var t: float = 0.0
	var limit: float = 62.0 if str(obj["kind"]) == "capture_strongpoint" else (18.0 if str(obj["kind"]) == "bomb_dugout" else 44.0)
	while t < limit and not bool(state.call("objective_done", obj)) and not bool(m.get("mission_finished")):
		m.advance(STEP_DT)
		t += STEP_DT
		_kill_enemies_near(m, pos, radius + 3.5)
	m.set("_debug_interact_hold", false)
	_step_fast(m, 0.3)
	if not bool(state.call("objective_done", obj)):
		_err("guidance probe could not complete objective %d (%s)" % [obj_index, str(obj["target_id"])])
		return false
	return true


func _stage_enemy_at_node(m: Node, node_id: String, group: String, offset: Vector2) -> Dictionary:
	var state = m.get("state")
	var node: Dictionary = {}
	for n_v in (m.get("sector_raw") as Dictionary).get("trench_nodes", []):
		var n: Dictionary = n_v as Dictionary
		if str(n.get("id", "")) == node_id:
			node = n
			break
	if node.is_empty():
		return {}
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var raw: Array = node.get("pos", [0.0, 0.0]) as Array
	var base := Vector2(float(raw[0]), float(raw[1]))
	var anchors: Dictionary = m.get("anchors") as Dictionary
	if anchors.has(node_id):
		var a: Array = (anchors[node_id] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
		base = Vector2(float(a[0]), float(a[2]))
	var target: Vector2 = base + offset
	var feet: Vector3 = Vector3(target.x, field.ground_height(target.x, target.y), target.y)
	var player: Node = m.get("player") as Node
	var to_p: Vector3 = player.position - feet
	return m.call("_spawn_enemy", str(m.get("enemy_side")), "rifleman", feet, rad_to_deg(atan2(-to_p.x, -to_p.z)), group, {
		"state": "advance", "target_node": node_id, "target_role": str(node.get("role", "")),
	}) as Dictionary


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


func _guidance_snapshot(m: Node) -> Dictionary:
	var g: Dictionary = m.get("_guidance") as Dictionary
	var markers: Array = []
	for mk_v in (g.get("markers", []) as Array):
		var mk: Dictionary = mk_v as Dictionary
		markers.append({
			"slot": int(mk.get("slot", 0)),
			"text": str(mk.get("text", "")),
			"primary": bool(mk.get("primary", true)),
			"danger": bool(mk.get("danger", false)),
			"pos": [snappedf((mk.get("pos", Vector3.ZERO) as Vector3).x, 0.01), snappedf((mk.get("pos", Vector3.ZERO) as Vector3).z, 0.01)],
		})
	var overlay = (m.get("hud") as Node).get("guide_overlay")
	var guide: Dictionary = {
		"headline": str(g.get("headline", "")),
		"sub": str(g.get("sub", "")),
		"hint": str(g.get("hint", "")),
		"danger": bool(g.get("danger", false)),
		"rows": [],
		"optional": str(g.get("optional_text", "")),
		"zone_inside": bool(g.get("zone_inside", false)),
		"zone_kind": str(g.get("zone_kind", "")),
		"zone_radius": snappedf(float(g.get("zone_radius", 0.0)), 0.01),
		"zone_label": str(g.get("zone_label", "")),
		"zone_danger": bool(g.get("zone_danger", false)),
		"inside_objective_zone": bool(g.get("inside_objective_zone", false)),
		"markers": markers,
		"compass_bearings": (g.get("compass_bearings", []) as Array).size(),
		"contacts": (g.get("contacts", []) as Array).size(),
	}
	for row_v in (g.get("rows", []) as Array):
		guide["rows"].append(str((row_v as Dictionary).get("text", "")))
	if overlay != null:
		guide["pointer_active"] = bool(overlay.get("active"))
		guide["pointer_mode"] = str(overlay.get("mode")) if bool(overlay.get("active")) else "inactive"
		guide["pointer_pos"] = [snappedf((overlay.get("pos") as Vector2).x, 0.1), snappedf((overlay.get("pos") as Vector2).y, 0.1)]
		guide["pointer_label"] = str(overlay.get("label"))
		guide["pointer_distance"] = str(overlay.get("distance_text")) if bool(overlay.get("active")) else ""
	return guide


func _capture(name: String, m: Node) -> Dictionary:
	var want: Vector2i = Vector2i(_width, _height)
	if get_root().size != want:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(want)
		get_root().size = want
		for i in range(3):
			await process_frame
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var out_path: String = _out_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
	var err: int = img.save_png(out_path)
	var stats: Dictionary = _image_stats(img)
	_sheet_shots.append({"name": name, "path": out_path})
	if _args.has("debug"):
		var dbg_player: Node = m.get("player") as Node
		var dbg_g: Dictionary = m.get("_guidance") as Dictionary
		var dbg_cam: Camera3D = dbg_player.get("camera") as Camera3D
		var dbg_aw: Vector3 = dbg_g.get("active_world", Vector3.ZERO) as Vector3
		print("GUIDE_DBG %s cam_pos=%s cam_fwd=%s active_world=%s proj_ground=%s proj_anchor=%s overlay_pos=%s overlay_size=%s player_yaw=%s" % [
			name, str(dbg_cam.global_position), str(-dbg_cam.global_transform.basis.z),
			str(dbg_aw), str(dbg_cam.unproject_position(dbg_aw)),
			str(dbg_cam.unproject_position(dbg_aw + Vector3(0.0, 1.8, 0.0))),
			str((m.get("hud") as Node).get("guide_overlay").get("position")),
			str((m.get("hud") as Node).get("guide_overlay").get("size")),
			str(dbg_player.get("yaw")),
		])
	var guide: Dictionary = _guidance_snapshot(m)
	var rec: Dictionary = {
		"name": name, "path": out_path, "save_err": err,
		"w": stats["w"], "h": stats["h"], "mean_lum": stats["mean_lum"], "std_lum": stats["std_lum"],
		"guidance": guide,
	}
	(_report["shots"] as Array).append(rec)
	print("GUIDANCE_SHOT %s headline='%s' sub='%s' pointer=%s/%s markers=%d" % [
		name, str(guide.get("headline", "")), str(guide.get("sub", "")),
		str(guide.get("pointer_mode", "")), str(guide.get("pointer_distance", "")),
		(guide.get("markers", []) as Array).size(),
	])
	if int(err) != OK:
		_err("%s save error %d" % [name, int(err)])
	if int(stats["w"]) != _width or int(stats["h"]) != _height:
		_err("%s size %dx%d != %dx%d" % [name, int(stats["w"]), int(stats["h"]), _width, _height])
	var g_dist: float = float((m.get("_guidance") as Dictionary).get("distance", 0.0))
	if g_dist >= 1.2 and not bool(guide.get("inside_objective_zone", false)) and bool(guide.get("pointer_active", false)) == false:
		_err("%s pointer inactive while mission active" % name)
	return rec


func _make_sheet(base_name: String, items: Array, cols: int, tile_w: int, tile_h: int) -> void:
	if items.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_sheets_dir)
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
	var out_path: String = _sheets_dir.path_join("%s_%dx%d.png" % [base_name, _width, _height])
	var err: int = sheet.save_png(out_path)
	var rec: Dictionary = {"name": base_name, "path": out_path, "tiles": items.size(), "cols": cols, "rows": rows, "save_err": err}
	(_report["sheets"] as Array).append(rec)
	print("GUIDANCE_SHEET %s tiles=%d err=%d" % [out_path, items.size(), int(err)])


func _run() -> void:
	_configure_window()
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DirAccess.make_dir_recursive_absolute(_sheets_dir)
	# ---------------- Assault, British side ----------------
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	var hud: Node = m.get("hud") as Node
	hud.call("show_briefing", m.call("_briefing_title"), m.call("_briefing_body"), m.call("_controls_text"), 60.0, m.call("_briefing_steps"))
	await _capture("assault_briefing_british", m)
	hud.call("hide_briefing")
	_step(m, 0.8)
	await _capture("assault_spawn_british", m)
	# Over-the-top / creeping barrage at the parapet lip looking across NML.
	_step_fast(m, 51.0)
	_teleport(m, 8.09, 87.65, Vector3(52.0, 4.0, 24.0))
	_step(m, 1.2)
	await _capture("assault_barrage_nml", m)
	var active_w_nml: Vector3 = ((m.get("_guidance") as Dictionary).get("active_world", Vector3.ZERO) as Vector3)
	_teleport(m, -45.5, -47.5, active_w_nml + Vector3(0.0, 2.0, 0.0))
	_step(m, 0.6)
	await _capture("assault_nml_zone", m)
	# Advance into assault, complete Fire Bay I, stage dugout guidance.
	while str((m.get("state") as RefCounted).call("phase")) != "assault" and not bool(m.get("mission_finished")):
		m.advance(STEP_DT)
	_step_fast(m, 1.0)
	_complete_objective(m, 0)
	var objectives: Array = (m.get("state") as RefCounted).get("objectives") as Array
	var dug_obj: Dictionary = objectives[1] as Dictionary
	var dug_entry: Dictionary = _find_cache(m, str(dug_obj["target_id"]))
	var dug_pos: Vector3 = dug_entry["pos_world"] as Vector3
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var player: Node = m.get("player") as Node
	var far_dug: Vector2 = Vector2(dug_pos.x + 5.4, dug_pos.z + 5.4)
	player.teleport_to(Vector3(far_dug.x, field.ground_height(far_dug.x, far_dug.y), far_dug.y), 0.0)
	player.look_at_world_point(dug_pos + Vector3(0.0, 1.5, 0.0))
	_step(m, 0.4)
	await _capture("assault_dugout_outside", m)
	var near_dug: Vector2 = Vector2(dug_pos.x + 2.4, dug_pos.z + 2.4)
	player.teleport_to(Vector3(near_dug.x, field.ground_height(near_dug.x, near_dug.y), near_dug.y), 0.0)
	player.look_at_world_point(dug_pos + Vector3(0.0, 1.5, 0.0))
	_step(m, 0.5)
	await _capture("assault_dugout_defenders", m)
	_kill_enemies_near(m, dug_pos, float(dug_entry["radius"]) + 5.0)
	_step(m, 0.4)
	await _capture("assault_dugout_plant", m)
	# Jump to the strongpoint objective via real objective clearing.
	_complete_objective(m, 1)
	_complete_objective(m, 2)
	_complete_objective(m, 3)
	var strong_obj: Dictionary = objectives[4] as Dictionary
	var strong_entry: Dictionary = _find_cache(m, str(strong_obj["target_id"]))
	var strong_pos: Vector3 = strong_entry["pos_world"] as Vector3
	var out_sp: Vector2 = Vector2(strong_pos.x + 17.2, strong_pos.z)
	player.teleport_to(Vector3(out_sp.x, field.ground_height(out_sp.x, out_sp.y), out_sp.y), 0.0)
	player.look_at_world_point(strong_pos + Vector3(0.6, 1.5, -2.4))
	_step(m, 0.4)
	await _capture("assault_strongpoint_outside", m)
	var near_sp: Vector2 = Vector2(strong_pos.x + 6.8, strong_pos.z)
	player.teleport_to(Vector3(near_sp.x, field.ground_height(near_sp.x, near_sp.y), near_sp.y), 0.0)
	player.look_at_world_point(strong_pos + Vector3(0.6, 1.5, -2.4))
	_step(m, 0.5)
	await _capture("assault_strongpoint_guidance", m)
	_complete_objective(m, 4)
	# Advance to first counterattack wave and capture hold guidance.
	var t_wave: float = 0.0
	while t_wave < 120.0 and not bool(m.get("mission_finished")):
		m.advance(STEP_DT)
		t_wave += STEP_DT
		var state_w = m.get("state") as RefCounted
		if str(state_w.call("phase")) == "counterattack" and str(state_w.get("ca_state")) == "active":
			break
	_teleport_look_guidance(m, strong_pos.x + 7.0, strong_pos.z, 1.8)
	_step(m, 1.2)
	await _capture("assault_counterattack_guidance", m)
	# Relief extraction objective guidance (state advanced to relief; entering the
	# extraction zone completes the mission, so capture outside then refresh HUD
	# inside the zone without advancing another frame).
	var state_m: RefCounted = m.get("state") as RefCounted
	var relief_guard: int = 0
	while str(state_m.call("phase")) != "relief" and relief_guard < 30 and not bool(state_m.call("is_finished")):
		state_m.call("step", 10.0)
		relief_guard += 1
	var ex_state: Dictionary = m.call("get_extraction_state") as Dictionary
	var ex_pos: Vector3 = ex_state["pos"] as Vector3
	var ex_out_x: float = ex_pos.x + 13.0
	var ex_out_z: float = ex_pos.z + 6.0
	var ex_out_y: float = field.ground_height(ex_out_x, ex_out_z)
	player.teleport_to(Vector3(ex_out_x, ex_out_y, ex_out_z), 0.0)
	player.look_at_world_point(ex_pos + Vector3(0.0, 1.4, 0.0))
	m.call("_refresh_hud")
	m.call("_update_waypoints", 0.0)
	await _capture("assault_extraction_outside", m)
	player.teleport_to(ex_pos, 0.0)
	player.look_at_world_point(ex_pos + Vector3(0.0, 1.4, 2.0))
	m.call("_refresh_hud")
	m.call("_update_waypoints", 0.0)
	await _capture("assault_extraction_inside", m)
	if not bool((m.get("_guidance") as Dictionary).get("zone_inside", false)) \
			or str((m.get("_guidance") as Dictionary).get("zone_kind", "")) != "extraction" \
			or str((m.get("_guidance") as Dictionary).get("zone_label", "")) != "IN EXTRACTION AREA":
		_err("extraction guidance zone state wrong: %s" % str(m.get("_guidance")))
	if bool(m.get("mission_finished")):
		_err("extraction capture advanced mission to finished")
	m.queue_free()
	for i in range(4):
		await process_frame
	# ---------------- Assault, German side ----------------
	var mg: Node = await _spawn_mission("ww1_over_the_top", "german_empire")
	var hudg: Node = mg.get("hud") as Node
	hudg.call("show_briefing", mg.call("_briefing_title"), mg.call("_briefing_body"), mg.call("_controls_text"), 60.0, mg.call("_briefing_steps"))
	await _capture("assault_briefing_german", mg)
	hudg.call("hide_briefing")
	_step(mg, 0.8)
	await _capture("assault_spawn_german", mg)
	mg.queue_free()
	for i in range(4):
		await process_frame
	# ---------------- Defense, British side ----------------
	var d: Node = await _spawn_mission("ww1_stand_to", "british_commonwealth")
	var hudd: Node = d.get("hud") as Node
	hudd.call("show_briefing", d.call("_briefing_title"), d.call("_briefing_body"), d.call("_controls_text"), 60.0, d.call("_briefing_steps"))
	await _capture("defense_briefing_british", d)
	hudd.call("hide_briefing")
	_step(d, 0.8)
	await _capture("defense_spawn_british", d)
	# Stage an enemy probe taking Fire Bay I and capture the red threat guidance.
	var d_state = d.get("state") as RefCounted
	var d_objs: Array = d_state.get("objectives") as Array
	var bay1_obj: Dictionary = d_objs[0] as Dictionary
	var bay1_id: String = str(bay1_obj["target_id"])
	var bay1_entry: Dictionary = _find_cache(d, bay1_id)
	var bay1_pos: Vector3 = bay1_entry["pos_world"] as Vector3
	var d_field: WW1TerrainField = d.get("field") as WW1TerrainField
	var d_player: Node = d.get("player") as Node
	var view: Vector2 = Vector2(bay1_pos.x - 13.0, bay1_pos.z + 8.0)
	d_player.teleport_to(Vector3(view.x, d_field.ground_height(view.x, view.y), view.y), 0.0)
	d_player.look_at_world_point(bay1_pos + Vector3(0.0, 1.2, 0.0))
	var probe_rec: Dictionary = _stage_enemy_at_node(d, bay1_id, "probe", Vector2(1.0, 1.0))
	if probe_rec.is_empty():
		_err("failed to stage defense probe")
	_step(d, 1.2)
	await _capture("defense_threat_british", d)
	var inside_bay: Vector2 = Vector2(bay1_pos.x + 2.6, bay1_pos.z)
	d_player.teleport_to(Vector3(inside_bay.x, d_field.ground_height(inside_bay.x, inside_bay.y), inside_bay.y), 0.0)
	d_player.look_at_world_point(bay1_pos + Vector3(0.0, 1.2, 0.0))
	_step(d, 0.4)
	await _capture("defense_inside_zone_british", d)
	# Run to the counterattack wave while clearing probes so the mission stays in the loop.
	var t_def: float = 0.0
	while t_def < 440.0 and not bool(d.get("mission_finished")):
		d.advance(STEP_DT)
		t_def += STEP_DT
		for rec_v in (d.get("enemies") as Array).duplicate():
			var rec: Dictionary = rec_v as Dictionary
			var actor: Node3D = rec.get("actor", null) as Node3D
			if bool(rec.get("alive", false)) and str(rec.get("group", "")) == "probe" and actor != null and is_instance_valid(actor):
				if actor.position.distance_to(bay1_pos) < 40.0:
					d.call("_damage_enemy", rec, 999.0, "torso", actor.position + Vector3(0.0, 1.0, 0.0))
		var ds = d.get("state") as RefCounted
		if str(ds.call("phase")) == "counterattack" and str(ds.get("ca_state")) == "active":
			break
	_teleport_look_guidance(d, bay1_pos.x + 4.0, bay1_pos.z + 3.0, 2.0)
	_step(d, 0.6)
	await _capture("defense_counterattack_british", d)
	d.queue_free()
	for i in range(4):
		await process_frame
	# ---------------- Defense, German side ----------------
	var dg: Node = await _spawn_mission("ww1_stand_to", "german_empire")
	_step(dg, 0.8)
	await _capture("defense_spawn_german", dg)
	dg.queue_free()
	for i in range(4):
		await process_frame
	# Zone membership transitions (outside -> inside -> outside).
	var zone_expect: Dictionary = {
		"assault_barrage_nml": false,
		"assault_nml_zone": true,
		"assault_dugout_outside": false,
		"assault_dugout_defenders": true,
		"assault_dugout_plant": true,
		"assault_strongpoint_outside": false,
		"assault_strongpoint_guidance": true,
		"assault_extraction_outside": false,
		"assault_extraction_inside": true,
		"defense_spawn_british": false,
		"defense_threat_british": false,
		"defense_inside_zone_british": true,
	}
	var zone_checks: Array = []
	for shot_v in (_report["shots"] as Array):
		var shot: Dictionary = shot_v as Dictionary
		var nm: String = str(shot.get("name", ""))
		if not zone_expect.has(nm):
			continue
		var gz: Dictionary = shot.get("guidance", {}) as Dictionary
		var want: bool = bool(zone_expect[nm])
		var got: bool = bool(gz.get("zone_inside", false))
		zone_checks.append({"shot": nm, "expect_inside": want, "inside": got, "kind": str(gz.get("zone_kind", "")), "label": str(gz.get("zone_label", ""))})
		if got != want:
			_err("%s zone_inside=%s expected %s" % [nm, str(got), str(want)])
		if nm == "assault_nml_zone":
			if str(gz.get("zone_kind", "")) != "nml" or not str(gz.get("zone_label", "")).begins_with("CROSSING NO MAN"):
				_err("%s expected NML zone label, got %s/%s" % [nm, str(gz.get("zone_kind", "")), str(gz.get("zone_label", ""))])
		elif nm == "assault_extraction_inside":
			if str(gz.get("zone_kind", "")) != "extraction" or str(gz.get("zone_label", "")) != "IN EXTRACTION AREA":
				_err("%s expected IN EXTRACTION AREA extraction zone, got %s/%s" % [nm, str(gz.get("zone_kind", "")), str(gz.get("zone_label", ""))])
		elif want and not str(gz.get("zone_label", "")).begins_with("IN OBJECTIVE AREA"):
			_err("%s missing IN OBJECTIVE AREA label" % nm)
	_report["zone_checks"] = zone_checks
	# Contact sheets (4 columns).
	_make_sheet("guidance_all", _sheet_shots, 4, 640, 360)
	var key_shots: Array = []
	for item_v in _sheet_shots:
		var item: Dictionary = item_v as Dictionary
		var nm: String = str(item["name"])
		if nm in [
			"assault_spawn_british", "assault_barrage_nml", "assault_nml_zone", "assault_dugout_outside",
			"assault_dugout_defenders", "assault_dugout_plant", "assault_strongpoint_outside",
			"assault_strongpoint_guidance", "assault_counterattack_guidance",
			"assault_extraction_outside", "assault_extraction_inside",
			"defense_spawn_british", "defense_threat_british", "defense_inside_zone_british",
			"defense_counterattack_british",
		]:
			key_shots.append(item)
	_make_sheet("guidance_play", key_shots, 4, 640, 360)
	_finish()


func _finish() -> void:
	_report["size"] = "%dx%d" % [_width, _height]
	_report["gpu"] = RenderingServer.get_video_adapter_name()
	_report["renderer"] = RenderingServer.get_current_rendering_method()
	var out_path: String = _out_dir.path_join("guidance_probe_%dx%d.json" % [_width, _height])
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "  ") + "\n")
		f.close()
	print("GUIDANCE_PROBE_DONE ok=%s shots=%d sheets=%d errors=%d" % [
		str(_report["ok"]), (_report["shots"] as Array).size(),
		(_report["sheets"] as Array).size(), (_report["errors"] as Array).size(),
	])
	quit(0 if bool(_report["ok"]) else 1)
