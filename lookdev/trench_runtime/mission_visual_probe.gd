extends SceneTree

## Forward+ evidence + performance probe for the real trench mission scene.
## Deterministic staged probes drive actual mission simulation moments (AI
## enemies firing, objective completion, wave spawns); only player/camera
## placement and a few staged enemy spawns are forced for composition, never
## stats. Also emits contact sheets.
## Usage:
##   godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=shots --shots=<dir> --sheets=<dir> --width=1920 --height=1080
##   godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=bench --bench=<json> --width=1920 --height=1080 --frames=150

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const STEP_DT := 0.1
const BENCH_SETTLE_MS := 1200

var _args: Dictionary = {}
var _width: int = 1920
var _height: int = 1080
var _shots_dir: String = ""
var _sheets_dir: String = ""
var _bench_path: String = ""
var _frames: int = 150
var _warmup: int = 24
var _report: Dictionary = {"ok": true, "errors": [], "shots": [], "bench": [], "sheets": [], "load": {}}
var _sheet_shots: Array = []


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_shots_dir = str(_args.get("shots", ""))
	_sheets_dir = str(_args.get("sheets", ""))
	if _sheets_dir == "" and _shots_dir != "":
		_sheets_dir = _shots_dir.get_base_dir().path_join("sheets")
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
	if input.is_empty():
		mission.set_virtual_input({})
	else:
		mission.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for i in range(n):
		if bool(mission.get("mission_finished")):
			break
		mission.advance(FRAME_DT)


func _step_fast(mission: Node, seconds: float, input: Dictionary = {}) -> void:
	if input.is_empty():
		mission.set_virtual_input({})
	else:
		mission.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / STEP_DT)))
	for i in range(n):
		if bool(mission.get("mission_finished")):
			break
		mission.advance(STEP_DT)


func _step_clearing_probes(mission: Node, seconds: float, input: Dictionary = {}) -> void:
	if input.is_empty():
		mission.set_virtual_input({})
	else:
		mission.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / STEP_DT)))
	for i in range(n):
		if bool(mission.get("mission_finished")):
			break
		mission.advance(STEP_DT)
		for rec_v in (mission.get("enemies") as Array).duplicate():
			var rec: Dictionary = rec_v as Dictionary
			if bool(rec.get("alive", false)) and str(rec.get("group", "")) == "probe":
				var actor: Node3D = rec.get("actor", null) as Node3D
				var hp: Vector3 = actor.position + Vector3(0.0, 1.0, 0.0) if actor != null and is_instance_valid(actor) else Vector3.ZERO
				mission.call("_damage_enemy", rec, 999.0, "torso", hp)


func _advance_until_phase(m: Node, target_phase: String, max_seconds: float) -> float:
	var t: float = 0.0
	var state = m.get("state")
	while t < max_seconds and not bool(m.get("mission_finished")):
		if str(state.call("phase")) == target_phase:
			return t
		m.advance(STEP_DT)
		t += STEP_DT
	return -1.0


func _teleport(mission: Node, x: float, z: float, look_point: Vector3 = Vector3.INF, yaw_deg: float = 0.0, pitch_deg: float = 0.0) -> void:
	var field: WW1TerrainField = mission.get("field") as WW1TerrainField
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var player: Node = mission.get("player") as Node
	player.teleport_to(feet, yaw_deg)
	player.set_aim_yaw_pitch(yaw_deg, pitch_deg)
	if look_point != Vector3.INF:
		player.look_at_world_point(look_point)
	player.step(0.0, {})


func _aim_ads(mission: Node, max_seconds: float = 0.7) -> void:
	mission.set_virtual_input({"ads": true})
	var n: int = int(ceil(max_seconds / FRAME_DT))
	for i in range(n):
		mission.advance(FRAME_DT)
		var player: Node = mission.get("player") as Node
		if float(player.last_snapshot.get("aim_blend", 0.0)) >= 0.999:
			return


func _fire_until_shot(mission: Node, input: Dictionary) -> bool:
	var player: Node = mission.get("player") as Node
	var before: int = int(player.last_snapshot.get("rounds", 0))
	for i in range(100):
		var inp: Dictionary = input.duplicate()
		if i == 0:
			inp["fire"] = true
		mission.set_virtual_input(inp)
		mission.advance(FRAME_DT)
		if int(player.last_snapshot.get("rounds", before)) < before:
			return true
	return false


func _step_until_enemy_flash(mission: Node, max_seconds: float, input: Dictionary) -> bool:
	if input.is_empty():
		mission.set_virtual_input({})
	else:
		mission.set_virtual_input(input)
	var fx: Node = mission.get("fx") as Node
	var n: int = int(ceil(max_seconds / FRAME_DT))
	for i in range(n):
		mission.advance(FRAME_DT)
		var counts: Dictionary = fx.call("active_counts")
		if int(counts.get("flashes", 0)) > 0:
			return true
	return false


func _stage_enemy(m: Node, role: String, x: float, z: float, look_target: Vector3, group: String = "wave") -> Dictionary:
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var dir: Vector3 = look_target - feet
	var yaw_deg: float = rad_to_deg(atan2(-dir.x, -dir.z))
	return m.call("_spawn_enemy", str(m.get("enemy_side")), role, feet, yaw_deg, group, {"state": "advance"}) as Dictionary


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


func _find_cache(m: Node, target_id: String) -> Dictionary:
	for e_v in (m.get("_objectives_cache") as Array):
		var e: Dictionary = e_v as Dictionary
		if str(e["target_id"]) == target_id:
			return e
	return {}


func _complete_assault_mission(m: Node) -> bool:
	var state = m.get("state")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	for obj_v in (state.get("objectives") as Array):
		var obj: Dictionary = obj_v as Dictionary
		if bool(state.call("objective_done", obj)):
			continue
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
		_step_fast(m, 0.4)
		if not bool(state.call("objective_done", obj)):
			_err("visual probe objective %s not completed" % str(obj["target_id"]))
			return false
	var t2: float = 0.0
	while t2 < 360.0 and not bool(m.get("mission_finished")):
		m.advance(STEP_DT)
		t2 += STEP_DT
	return bool(m.get("mission_finished"))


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
	_sheet_shots.append({"name": name, "path": out_path})
	var rec: Dictionary = {
		"name": name, "path": out_path, "save_err": err,
		"w": stats["w"], "h": stats["h"], "mean_lum": stats["mean_lum"], "std_lum": stats["std_lum"],
		"draw_calls": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
	}
	(_report["shots"] as Array).append(rec)
	print("VISUAL_SHOT %s" % JSON.stringify(rec))
	return rec


func _build_contact_sheets() -> void:
	if _sheets_dir == "" or _sheet_shots.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_sheets_dir)
	var tile_w: int = 640 if _width >= 1920 else 480
	var tile_h: int = 360 if _width >= 1920 else 270
	var cols: int = 4
	var all_list: Array = _sheet_shots.duplicate()
	var combat_list: Array = []
	for item_v in _sheet_shots:
		var item: Dictionary = item_v as Dictionary
		var nm: String = str(item["name"])
		if nm.contains("fire") or nm.contains("combat") or nm.contains("wave") or nm.contains("crossing") or nm.contains("contact") or nm.contains("ruin"):
			combat_list.append(item)
	_make_sheet("trench_runtime_all", all_list, cols, tile_w, tile_h)
	_make_sheet("trench_runtime_combat", combat_list, 3, tile_w, tile_h)


func _make_sheet(base_name: String, items: Array, cols: int, tile_w: int, tile_h: int) -> void:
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
	var out_path: String = _sheets_dir.path_join("%s_%dx%d.png" % [base_name, _width, _height])
	var err: int = sheet.save_png(out_path)
	var rec: Dictionary = {"name": base_name, "path": out_path, "tiles": items.size(), "cols": cols, "rows": rows, "tile_w": tile_w, "tile_h": tile_h, "save_err": err}
	(_report["sheets"] as Array).append(rec)
	print("VISUAL_SHEET %s" % JSON.stringify(rec))


func _run() -> void:
	_configure_window()
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	DirAccess.make_dir_recursive_absolute(_bench_path.get_base_dir())
	if str(_args.get("mode", "shots")) == "bench":
		await _run_bench()
	else:
		await _run_shots()
	_finish()


func _run_shots() -> void:
	# ---------------- Assault, British side ----------------
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	_report["load"]["assault"] = m.get("load_stats")
	var hud: Node = m.get("hud") as Node
	var player: Node = m.get("player") as Node
	# Briefing panel (gameplay HUD hidden).
	hud.call("show_briefing", m.call("_briefing_title"), m.call("_briefing_body"), m.call("_controls_text"), 60.0)
	await _capture("assault_briefing")
	hud.call("hide_briefing")
	# 2. Dressed hero fire-bay spawn (prep banner).
	_step(m, 0.8)
	await _capture("assault_trench_start")
	# 3. Hip fire at the dressed bay (compact flash).
	_step(m, 1.0, {"ads": false})
	_fire_until_shot(m, {"ads": false})
	await _capture("assault_fire_hip")
	# 4. ADS fire at the dressed bay (sightline readable through compact flash).
	_step(m, 1.1, {"ads": false})
	_aim_ads(m, 0.7)
	_fire_until_shot(m, {"ads": true})
	await _capture("assault_fire_ads")
	_step(m, 0.8, {"ads": false})
	# 5. Parapet lip looking across NML (prep).
	_teleport(m, 8.09, 87.65, Vector3(52.0, 4.2, 24.0))
	_step(m, 0.6)
	await _capture("assault_firestep_nml")
	# 6. Zero hour barrage with impacts/smoke.
	_step_fast(m, 51.0)
	_teleport(m, 8.09, 87.65, Vector3(52.0, 4.0, 24.0))
	_step(m, 1.2)
	await _capture("assault_barrage_nml")
	# Advance to assault phase for staged NML contact / strongpoint / farm shots.
	_advance_until_phase(m, "assault", 180.0)
	m.set_virtual_input({})
	_step_fast(m, 4.2)
	# 7. NML crossing under contact: staged German squad at 10-15 m (real AI fire).
	_teleport(m, -45.5, -47.5, Vector3(-56.0, 5.4, -61.0))
	_step(m, 0.3)
	_stage_enemy(m, "rifleman", -54.0, -57.5, player.position + Vector3(0.0, 1.2, 0.0))
	_stage_enemy(m, "bomber", -50.5, -60.0, player.position + Vector3(0.0, 1.2, 0.0))
	_stage_enemy(m, "rifleman", -57.5, -61.5, player.position + Vector3(0.0, 1.2, 0.0))
	_aim_ads(m, 0.65)
	var nml_flash: bool = _step_until_enemy_flash(m, 2.6, {"ads": true})
	await _capture("assault_nml_crossing")
	if not nml_flash:
		_err("assault_nml_crossing did not capture an enemy firing frame")
	# 8. Actual strongpoint defenders in contact inside the bastion (~4-10 m).
	_teleport(m, -53.06, -96.88, Vector3(-59.4, 5.2, -99.5))
	_step(m, 0.4, {"ads": false})
	_aim_ads(m, 0.65)
	var sp_flash: bool = _step_until_enemy_flash(m, 2.8, {"ads": true})
	await _capture("assault_combat_strongpoint")
	if not sp_flash:
		_err("assault_combat_strongpoint did not capture an enemy firing frame")
	# 9. Player ADS fire at the nearest in-view defender (compact flash/tracer, sight readable).
	var sp_target: Dictionary = _center_view_enemy(m)
	if not sp_target.is_empty():
		var sp_actor: Node3D = sp_target["actor"] as Node3D
		(m.get("player") as Node).look_at_world_point(sp_actor.position + Vector3(0.0, 1.05, -1.6))
	_fire_until_shot(m, {"ads": true})
	await _capture("assault_strongpoint_fire")
	# 10. Ruined farm with staged defenders in cover (real AI fire).
	_step(m, 0.6, {"ads": false})
	_teleport(m, 78.5, 10.5, Vector3(87.5, 5.2, 1.5))
	_step(m, 0.3)
	_stage_enemy(m, "rifleman", 85.0, 1.5, player.position + Vector3(0.0, 1.2, 0.0))
	_stage_enemy(m, "bomber", 87.5, -2.5, player.position + Vector3(0.0, 1.2, 0.0))
	_stage_enemy(m, "rifleman", 82.5, 4.0, player.position + Vector3(0.0, 1.2, 0.0))
	_aim_ads(m, 0.65)
	var farm_flash: bool = _step_until_enemy_flash(m, 2.8, {"ads": true})
	await _capture("assault_ruin_farm")
	if not farm_flash:
		_err("assault_ruin_farm did not capture an enemy firing frame")
	# 11. Actual completed assault mission result (objectives, waves, stats real).
	_step(m, 0.2, {"ads": false})
	var completed: bool = await _complete_assault_for_result(m)
	if completed:
		await _capture("result_screen")
	else:
		_err("assault result staging did not reach mission completion")
	m.queue_free()
	for i in range(4):
		await process_frame

	# ---------------- Defense, British side ----------------
	var d: Node = await _spawn_mission("ww1_stand_to", "british_commonwealth")
	_report["load"]["defense"] = d.get("load_stats")
	await _capture_after_step(d, 0.7, "defense_stand_to_front")
	# Advance through probes to the first counterattack wave.
	_step_clearing_probes(d, 60.0)
	_step_clearing_probes(d, 180.0)
	_step_clearing_probes(d, 90.0 + 15.3)
	_teleport(d, 18.0, 87.65, Vector3(26.0, 4.4, 38.0))
	_step(d, 32.0, {"ads": false})
	await _capture("defense_counterattack_wave")
	# Move forward to contact range (~9 m) with the lead wave attacker.
	var lead: Dictionary = _nearest_alive_enemy(d, (d.get("player") as Node).position)
	if not lead.is_empty():
		var actor: Node3D = lead["actor"] as Node3D
		var ppos: Vector3 = (d.get("player") as Node).position
		var away: Vector3 = ppos - actor.position
		away.y = 0.0
		if away.length() < 0.5:
			away = Vector3(0.0, 0.0, 1.0)
		var near_pt: Vector3 = actor.position + away.normalized() * 9.0
		var target: Vector3 = actor.position + Vector3(0.0, 1.05, 0.0)
		var best_pt := Vector3.ZERO
		var best_score: float = 1.0e9
		var field: WW1TerrainField = d.get("field") as WW1TerrainField
		var dir_orig: Vector2 = Vector2(ppos.x - actor.position.x, ppos.z - actor.position.z)
		var dir_orig_n: Vector2 = dir_orig.normalized() if dir_orig.length() > 0.01 else Vector2(0.0, 1.0)
		for ai in range(8):
			var ang: float = float(ai) * TAU / 8.0
			var cand_dir: Vector2 = Vector2(cos(ang), sin(ang))
			var cand: Vector2 = Vector2(actor.position.x, actor.position.z) + cand_dir * 9.0
			if absf(cand.x) > 125.0 or absf(cand.y) > 157.0:
				continue
			var cg: float = field.ground_height(cand.x, cand.y)
			var score: float = absf(cg - actor.position.y) * 2.0 + (1.0 - cand_dir.dot(dir_orig_n)) * 0.45
			if score < best_score:
				best_score = score
				best_pt = Vector3(cand.x, cg, cand.y)
		_teleport(d, best_pt.x, best_pt.z, target)
		_step(d, 0.25, {"ads": false})
		_aim_ads(d, 0.65)
		var wave_flash: bool = _step_until_enemy_flash(d, 2.4, {"ads": true})
		_fire_until_shot(d, {"ads": true})
		await _capture("defense_wave_ads_fire")
		if not wave_flash:
			_err("defense_wave_ads_fire did not capture an enemy firing frame")
	d.queue_free()
	for i in range(4):
		await process_frame

	# ---------------- Defense, German side ----------------
	var g: Node = await _spawn_mission("ww1_stand_to", "german_empire")
	_report["load"]["defense_german"] = g.get("load_stats")
	await _capture_after_step(g, 0.7, "defense_german_front")
	_step_fast(g, 60.5)
	_teleport(g, -8.09, -87.65, Vector3(-16.0, 4.4, -72.0))
	_step(g, 0.3)
	var gp: Node = g.get("player") as Node
	_stage_enemy(g, "rifleman", -12.0, -75.5, gp.position + Vector3(0.0, 1.2, 0.0))
	_stage_enemy(g, "bomber", -4.0, -73.5, gp.position + Vector3(0.0, 1.2, 0.0))
	_stage_enemy(g, "rifleman", -17.5, -71.0, gp.position + Vector3(0.0, 1.2, 0.0))
	_aim_ads(g, 0.65)
	var ger_flash: bool = _step_until_enemy_flash(g, 2.8, {"ads": true})
	await _capture("defense_german_front_contact")
	if not ger_flash:
		_err("defense_german_front_contact did not capture an enemy firing frame")
	g.queue_free()
	for i in range(4):
		await process_frame
	_build_contact_sheets()


func _capture_after_step(m: Node, seconds: float, name: String) -> void:
	_step(m, seconds, {"ads": false})
	await _capture(name)


func _complete_assault_for_result(m: Node) -> bool:
	# Stage the objective/wave completion using the real mission state so the
	# result card shows real completed objectives, wave count and counters.
	return _complete_assault_mission(m)


func _center_view_enemy(m: Node) -> Dictionary:
	var player: Node = m.get("player") as Node
	var eye: Vector3 = player.call("eye_world") as Vector3
	var yaw: float = float(player.get("yaw"))
	var fwd: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var best: Dictionary = {}
	var best_dot: float = -2.0
	var best_d: float = 1.0e9
	for rec_v in (m.get("enemies") as Array):
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var to: Vector3 = actor.position + Vector3(0.0, 1.1, 0.0) - eye
		var dist: float = to.length()
		if dist > 28.0 or dist < 0.5:
			continue
		var dot: float = (to / dist).dot(fwd)
		if dot > best_dot + 0.002 or (absf(dot - best_dot) <= 0.002 and dist < best_d):
			best_dot = dot
			best_d = dist
			best = rec
	return best


func _nearest_alive_enemy(m: Node, pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = 1.0e9
	for rec_v in (m.get("enemies") as Array):
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var d: float = actor.position.distance_to(pos)
		if d < best_d:
			best_d = d
			best = rec
	return best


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
			_step_fast(m, 51.5, {"ads": false})
			_teleport(m, 8.09, 87.65, Vector3(52.0, 4.0, 24.0))
			_step(m, 1.0, {"ads": false})
		"assault_strongpoint_combat":
			_step_fast(m, 2.0, {"ads": false})
			_teleport(m, -53.06, -96.88, Vector3(-59.4, 5.2, -99.5))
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
	print("VISUAL_PROBE_DONE ok=%s shots=%d sheets=%d bench=%d" % [str(_report["ok"]), (_report["shots"] as Array).size(), (_report["sheets"] as Array).size(), (_report["bench"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
