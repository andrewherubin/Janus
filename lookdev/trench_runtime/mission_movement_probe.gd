extends SceneTree

## Deterministic runtime probe for the round-2 trench movement/traversal pass:
## trench floor walk smoothness through bays/traverses, upper-level/parapet
## walking, ladder descent, walking/jumping off the trench edge (fall + fall
## damage), expanded hold zones and exposed-player enemy return fire.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_movement_probe.gd -- --out=<json>
## Optional Forward+ evidence frames:
##   godot --path . --script res://lookdev/trench_runtime/mission_movement_probe.gd -- --out=<json> --shots=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")

var _args: Dictionary = {}
var _out_path: String = ""
var _shots_dir: String = ""
var _width: int = 1920
var _height: int = 1080
var _report: Dictionary = {"schema": "janus-ww1-movement-probe-v2", "ok": true, "errors": [], "cases": {}, "shots": []}


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--out="):
			_out_path = s.substr(6)
		elif s.begins_with("--shots="):
			_shots_dir = s.substr(8)
		elif s.begins_with("--width="):
			_width = int(s.substr(8))
		elif s.begins_with("--height="):
			_height = int(s.substr(9))
	_run.call_deferred()


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("MOVEMENT_PROBE_ERROR %s" % msg)


func _configure_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_root()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))


func _capture(mission: Node, name: String) -> void:
	if _shots_dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for i in range(2):
		mission.advance(0.016)
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var out_path: String = _shots_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
	var err: int = img.save_png(out_path)
	(_report["shots"] as Array).append({"name": name, "path": out_path, "save_err": err})
	print("MOVEMENT_SHOT %s err=%d" % [out_path, err])


func _spawn(mission_id: String, side: String) -> Node:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var m: Node = packed.instantiate() as Node
	m.override_mission_id = mission_id
	m.override_side = side
	m.force_probe_mode = true
	m.force_no_briefing = true
	m.auto_advance = false
	get_root().add_child(m)
	if not bool(m.get("ready_done")):
		var sig: Signal = m.mission_ready
		await sig
	if bool(m.get("load_failed")):
		_fail("load failed %s/%s: %s" % [mission_id, side, str(m.get("load_error"))])
	await m.preload_all_enemy_templates()
	return m


func _teleport(mission: Node, player: Node, x: float, z: float, yaw_deg: float) -> void:
	var field: WW1TerrainField = mission.get("field") as WW1TerrainField
	var y: float = field.ground_height(x, z)
	player.teleport_to(Vector3(x, y, z), yaw_deg)
	player.set_aim_yaw_pitch(yaw_deg, 0.0)


func _walk_segment(mission: Node, player: Node, x: float, z: float, yaw_deg: float, seconds: float, extra: Dictionary = {}) -> Dictionary:
	_teleport(mission, player, x, z, yaw_deg)
	for _i in range(3):
		mission.advance(FRAME_DT)
	var start: Vector3 = player.position
	var prev: Vector3 = start
	var frames: int = int(round(seconds / FRAME_DT))
	var max_stall_s: float = 0.0
	var stall_s: float = 0.0
	var max_step: float = 0.0
	var min_y: float = start.y
	var max_y: float = start.y
	var grounded_frames: int = 0
	var yaw_rad: float = deg_to_rad(yaw_deg)
	var forward := Vector2(-sin(yaw_rad), -cos(yaw_rad))
	var along_min: float = 0.0
	var along_max: float = 0.0
	for i in range(frames):
		var inp: Dictionary = extra.duplicate()
		inp["move"] = Vector2(0.0, 1.0)
		mission.set_virtual_input(inp)
		mission.advance(FRAME_DT)
		var cur: Vector3 = player.position
		var d: float = Vector2(cur.x - prev.x, cur.z - prev.z).length()
		max_step = maxf(max_step, cur.distance_to(prev))
		if d < 0.004:
			stall_s += FRAME_DT
			max_stall_s = maxf(max_stall_s, stall_s)
		else:
			stall_s = 0.0
		var along: float = Vector2(cur.x - start.x, cur.z - start.z).dot(forward)
		along_min = minf(along_min, along)
		along_max = maxf(along_max, along)
		if bool(player.get("grounded")):
			grounded_frames += 1
		min_y = minf(min_y, cur.y)
		max_y = maxf(max_y, cur.y)
		prev = cur
	mission.set_virtual_input({})
	return {
		"start": start,
		"end": player.position,
		"forward_final": snappedf(Vector2(player.position.x - start.x, player.position.z - start.z).dot(forward), 0.01),
		"forward_max": snappedf(along_max, 0.01),
		"moved": snappedf(Vector2(player.position.x - start.x, player.position.z - start.z).length(), 0.01),
		"max_stall_s": snappedf(max_stall_s, 0.001),
		"max_step_m": snappedf(max_step, 0.001),
		"min_y": snappedf(min_y, 0.01),
		"max_y": snappedf(max_y, 0.01),
		"grounded_ratio": snappedf(float(grounded_frames) / float(maxi(1, frames)), 0.01),
		"grounded": bool(player.get("grounded")),
		"fall_damage": snappedf(float(player.get("last_fall_damage")), 0.1),
		"health": snappedf(float(player.vitals.health), 0.1),
	}


func _run() -> void:
	_configure_window()
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	var field: WW1TerrainField = m.get("field") as WW1TerrainField

	# 1) Trench floor walk smoothness: straight segments through bays/traverses.
	var trench_cases: Dictionary = {}
	trench_cases["bay2_west"] = _walk_segment(m, player, -18.0, 89.2, 90.0, 4.0)
	trench_cases["bay2_east"] = _walk_segment(m, player, -18.0, 89.2, -90.0, 4.0)
	trench_cases["traverse"] = _walk_segment(m, player, 3.0, 89.2, 90.0, 1.8)
	trench_cases["bay1"] = _walk_segment(m, player, 24.0, 89.2, -90.0, 2.2)
	trench_cases["west_line"] = _walk_segment(m, player, -30.0, 89.2, 90.0, 4.0)
	_report["cases"]["trench_walk"] = trench_cases

	# 2) Upper level / parapet walk along the top.
	var upper: Dictionary = {}
	upper["top_edge_east"] = _walk_segment(m, player, -30.0, 86.6, -90.0, 2.5)
	upper["top_edge_west"] = _walk_segment(m, player, -8.0, 86.6, 90.0, 2.5)
	upper["top_forward"] = _walk_segment(m, player, -18.0, 86.6, 180.0, 1.5)
	_report["cases"]["upper_walk"] = upper

	# 3) Ladder down: climb up then immediately descend and walk off.
	var ladder_pos := Vector3(-57.6286, 4.3304, 88.15)
	_teleport(m, player, ladder_pos.x, ladder_pos.z + 0.65, 0.0)
	for _i in range(3):
		m.advance(FRAME_DT)
	var hd0: Dictionary = player.call("hd_state")
	m.press_interact()
	var up_dy: float = 0.0
	var up_peak: float = float(player.position.y)
	var up_start: float = float(player.position.y)
	for _i in range(210):
		m.advance(FRAME_DT)
		up_peak = maxf(up_peak, float(player.position.y))
	up_dy = float(player.position.y) - up_start
	var up_end: Vector3 = player.position
	var up_hd: Dictionary = player.call("hd_state")
	for _i in range(10):
		m.advance(FRAME_DT)
	var prompt_up: String = str((m.get("hud") as Node).get("prompt_label").get("text"))
	m.press_interact()
	var down_start: Vector3 = player.position
	var down_min_y: float = down_start.y
	var down_max_step: float = 0.0
	var down_prev: Vector3 = down_start
	var down_started: bool = false
	var down_completed_frame: int = -1
	for frame in range(220):
		m.advance(FRAME_DT)
		var cur: Vector3 = player.position
		down_max_step = maxf(down_max_step, cur.distance_to(down_prev))
		down_min_y = minf(down_min_y, cur.y)
		down_prev = cur
		var hd: Dictionary = player.call("hd_state")
		if bool(hd.get("traversing", false)):
			down_started = true
		if down_started and down_completed_frame < 0 and not bool(hd.get("traversing", false)):
			down_completed_frame = frame
	var down_end: Vector3 = player.position
	var down_stuck_test: Dictionary = _walk_segment(m, player, down_end.x, down_end.z, 180.0, 1.0)
	_report["cases"]["ladder_down"] = {
		"up_prompt": "E — CLIMB LADDER" if bool(hd0.get("grounded", true)) else "",
		"up_y_delta": snappedf(up_dy, 0.01),
		"up_y_peak_delta": snappedf(up_peak - up_start, 0.01),
		"up_end": [snappedf(up_end.x, 0.01), snappedf(up_end.y, 0.01), snappedf(up_end.z, 0.01)],
		"up_end_grounded": bool(up_hd.get("grounded", false)),
		"descend_prompt": prompt_up,
		"down_y_delta": snappedf(down_min_y - down_start.y, 0.01),
		"down_started": down_started,
		"down_completed_frame": down_completed_frame,
		"down_max_step_m": snappedf(down_max_step, 0.001),
		"down_end": [snappedf(down_end.x, 0.01), snappedf(down_end.y, 0.01), snappedf(down_end.z, 0.01)],
		"down_end_traversing": bool(player.call("hd_state").get("traversing", false)),
		"post_down_walk_m": down_stuck_test["moved"],
		"post_down_max_stall_s": down_stuck_test["max_stall_s"],
	}

	# 4) Walk off the upper level into the trench: fall + light fall damage.
	player.debug_invulnerable = false
	player.vitals.health = 100.0
	_teleport(m, player, -18.0, 86.5, 180.0)
	for _i in range(4):
		m.advance(FRAME_DT)
	var fall_start: Vector3 = player.position
	var fall_max_y: float = fall_start.y
	var fall_min_y: float = fall_start.y
	var fall_landed_frame: int = -1
	var fall_was_air: bool = false
	for i in range(90):
		m.set_virtual_input({"move": Vector2(0.0, 1.0)})
		m.advance(FRAME_DT)
		var cur: Vector3 = player.position
		fall_max_y = maxf(fall_max_y, cur.y)
		fall_min_y = minf(fall_min_y, cur.y)
		if not bool(player.get("grounded")):
			fall_was_air = true
		elif fall_was_air and fall_landed_frame < 0:
			fall_landed_frame = i
	m.set_virtual_input({})
	for _i in range(3):
		m.advance(FRAME_DT)
	var fall_end: Vector3 = player.position
	var fall_hd: Dictionary = player.call("hd_state")
	var post_fall_walk: Dictionary = _walk_segment(m, player, fall_end.x, fall_end.z, 180.0, 0.8)
	_report["cases"]["walk_off_fall"] = {
		"start": [snappedf(fall_start.x, 0.01), snappedf(fall_start.y, 0.01), snappedf(fall_start.z, 0.01)],
		"end": [snappedf(fall_end.x, 0.01), snappedf(fall_end.y, 0.01), snappedf(fall_end.z, 0.01)],
		"drop_m": snappedf(fall_start.y - fall_end.y, 0.01),
		"was_airborne": fall_was_air,
		"landed_frame": fall_landed_frame,
		"landed_grounded": bool(player.get("grounded")),
		"fall_height_last": snappedf(float(fall_hd.get("fall_height_last", 0.0)), 0.01),
		"fall_damage_last": snappedf(float(fall_hd.get("fall_damage_last", 0.0)), 0.1),
		"health_after": snappedf(float(player.vitals.health), 0.1),
		"landed_on_slope_deg": snappedf(field.slope_deg(fall_end.x, fall_end.z), 0.1),
		"post_fall_walk_m": post_fall_walk["moved"],
		"post_fall_max_stall_s": post_fall_walk["max_stall_s"],
	}

	# 5) Jump off the edge (Space + forward) from multiple spots.
	player.vitals.health = 100.0
	var jump_spots: Array = [[-18.0, 86.5, 180.0], [6.0, 86.2, 180.0], [-57.6, 86.4, 180.0]]
	var jump_recs: Array = []
	for sp_v in jump_spots:
		var sp: Array = sp_v as Array
		player.vitals.health = 100.0
		player.vitals.downed = false
		player.enabled = true
		_teleport(m, player, float(sp[0]), float(sp[1]), float(sp[2]))
		for _i in range(3):
			m.advance(FRAME_DT)
		var jstart: Vector3 = player.position
		var landed: bool = false
		var was_air: bool = false
		var min_y: float = jstart.y
		for i in range(100):
			var inp: Dictionary = {"move": Vector2(0.0, 1.0)}
			if i == 2 or i == 20:
				inp["jump"] = true
			m.set_virtual_input(inp)
			m.advance(FRAME_DT)
			min_y = minf(min_y, float(player.position.y))
			if not bool(player.get("grounded")):
				was_air = true
			elif was_air:
				landed = true
				break
		m.set_virtual_input({})
		var jhd: Dictionary = player.call("hd_state")
		jump_recs.append({
			"spot": sp,
			"start_y": snappedf(jstart.y, 0.01),
			"end_y": snappedf(player.position.y, 0.01),
			"min_y": snappedf(min_y, 0.01),
			"was_airborne": was_air,
			"landed": landed,
			"grounded": bool(player.get("grounded")),
			"fall_height_last": snappedf(float(jhd.get("fall_height_last", 0.0)), 0.01),
			"fall_damage_last": snappedf(float(jhd.get("fall_damage_last", 0.0)), 0.1),
			"health": snappedf(float(player.vitals.health), 0.1),
			"end_pos": [snappedf(player.position.x, 0.01), snappedf(player.position.y, 0.01), snappedf(player.position.z, 0.01)],
		})
	_report["cases"]["jump_off_edges"] = jump_recs
	player.debug_invulnerable = true

	_report["cases"]["fall_damage_curve"] = {
		"safe_1_8": WW1MovementRules.fall_damage(1.8),
		"trench_2_4": snappedf(float(WW1MovementRules.fall_damage(2.4)), 0.01),
		"cap_8_0": WW1MovementRules.fall_damage(8.0),
		"min_health": WW1MovementRules.FALL_DAMAGE_MIN_HEALTH,
	}

	# 6) Zone sizes + assault objective radii + guidance alignment.
	var cache: Array = m.get("_objectives_cache") as Array
	var zone_rec: Dictionary = {}
	for entry_v in cache:
		var entry: Dictionary = entry_v as Dictionary
		zone_rec[str(entry["role"])] = snappedf(float(entry["radius"]), 0.01)
	_report["cases"]["assault_radii"] = zone_rec
	var field_obj: Dictionary = {}
	for entry_v in cache:
		var entry2: Dictionary = entry_v as Dictionary
		if str(entry2["role"]) == "front_bay_1":
			field_obj = entry2
	var bay1_pos: Vector3 = field_obj["pos_world"] as Vector3
	var curve_zone_rec: Dictionary = {}
	player.debug_invulnerable = true
	for dist_v in [11.0, 12.7, 13.6]:
		var d: float = float(dist_v)
		var tx: float = bay1_pos.x + d
		var tz: float = bay1_pos.z
		player.teleport_to(Vector3(tx, field.ground_height(tx, tz), tz), 0.0)
		m.advance(FRAME_DT)
		m.advance(FRAME_DT)
		var g: Dictionary = m.get("_guidance") as Dictionary
		curve_zone_rec[str(dist_v)] = {
			"inside": bool(g.get("inside_objective_zone", false)),
			"zone_radius": snappedf(float(g.get("zone_radius", 0.0)), 0.01),
			"zone_label": str(g.get("zone_label", "")),
		}
	_report["cases"]["assault_zone_guidance"] = curve_zone_rec

	# 7) Defenders hold trench cover; player exposure detection; exposed return fire.
	var defenders_home_max_drift: float = 0.0
	var defender_covers: Array = []
	for rec_v in (m.get("enemies") as Array):
		var erec: Dictionary = rec_v as Dictionary
		if not bool(erec.get("alive", false)) or str(erec.get("group", "")) != "defender":
			continue
		var ea: Node3D = erec["actor"] as Node3D
		var home: Vector3 = erec["home"] as Vector3
		defenders_home_max_drift = maxf(defenders_home_max_drift, ea.position.distance_to(home))
		defender_covers.append(snappedf(m.call("_terrain_cover_at", ea.position), 0.01))
	var spawn_floor_pos: Vector3 = Vector3(-18.0, field.ground_height(-18.0, 89.2), 89.2)
	var spawn_top_pos: Vector3 = Vector3(-18.0, field.ground_height(-18.0, 86.6), 86.6)
	player.debug_invulnerable = false
	player.vitals.health = 100.0
	_teleport(m, player, spawn_floor_pos.x, spawn_floor_pos.z, 0.0)
	m.advance(FRAME_DT)
	var exposed_in_trench: bool = bool(m.call("_is_exposed_pos", player.position))
	_teleport(m, player, spawn_top_pos.x, spawn_top_pos.z, 180.0)
	m.advance(FRAME_DT)
	var exposed_on_top: bool = bool(m.call("_is_exposed_pos", player.position))
	# Search near the enemy strongpoint for an exposed top point with LOS + range
	# to a defender, then stand there while defenders return fire.
	var strong_rec: Dictionary = {}
	for rec_v in (m.get("enemies") as Array):
		var erec2: Dictionary = rec_v as Dictionary
		if bool(erec2.get("alive", false)) and str(erec2.get("group", "")) == "defender":
			var ea2: Node3D = erec2["actor"] as Node3D
			if ea2.position.distance_to(Vector3(-60.0, 4.0, -96.0)) < 16.0:
				strong_rec = erec2
				break
	var fire_spot := Vector3.ZERO
	var fire_spot_found: bool = false
	var defenders_in_range: int = 0
	if not strong_rec.is_empty():
		var def_pos: Vector3 = (strong_rec["actor"] as Node3D).position
		for ring_r in [8.0, 10.0, 12.0, 14.0]:
			for k in range(24):
				var ang: float = float(k) * TAU / 24.0
				var cx: float = def_pos.x + cos(ang) * float(ring_r)
				var cz: float = def_pos.z + sin(ang) * float(ring_r)
				var cy: float = field.ground_height(cx, cz)
				var cand := Vector3(cx, cy, cz)
				if not bool(m.call("_is_exposed_pos", cand)):
					continue
				if field.slope_deg(cx, cz) > 30.0:
					continue
				if not bool(m.call("_has_los", def_pos + Vector3(0.0, 1.35, 0.0), cand + Vector3(0.0, 1.55, 0.0))):
					continue
				fire_spot = cand
				fire_spot_found = true
				break
			if fire_spot_found:
				break
	var fire_rec: Dictionary = {
		"spot_found": fire_spot_found,
		"defenders_home_max_drift": snappedf(defenders_home_max_drift, 0.01),
		"defender_cover_min": snappedf(defender_covers.min() if not defender_covers.is_empty() else -1.0, 0.01),
		"exposed_in_trench": exposed_in_trench,
		"exposed_on_top": exposed_on_top,
	}
	if fire_spot_found:
		var hp_before: float = float(player.vitals.health)
		player.teleport_to(Vector3(fire_spot.x, fire_spot.y, fire_spot.z), 0.0)
		var first_damage_t: float = -1.0
		var damage_events: int = 0
		var prev_hp: float = hp_before
		var shots_seen: int = 0
		var exposed_on_top_during: bool = bool(m.call("_is_exposed_pos", player.position))
		for i in range(360):
			m.advance(FRAME_DT)
			var hp: float = float(player.vitals.health)
			if hp < prev_hp - 0.01:
				damage_events += 1
				if first_damage_t < 0.0:
					first_damage_t = float(i + 1) * FRAME_DT
				prev_hp = hp
			if bool(player.vitals.downed):
				break
		fire_rec["damage_in_6s"] = snappedf(hp_before - float(player.vitals.health), 0.1)
		fire_rec["first_damage_t"] = snappedf(first_damage_t, 0.01)
		fire_rec["damage_events"] = damage_events
		fire_rec["downed"] = bool(player.vitals.downed)
		fire_rec["player_exposed_spot"] = exposed_on_top_during
		fire_rec["defenders_alive"] = int(m.call("_active_enemy_count"))
		player.vitals.health = 100.0
		player.vitals.downed = false
		player.enabled = true
	fire_rec["hit_chance_exposed_bonus"] = snappedf(
		Rules.enemy_hit_chance({
			"ai_role": "infantry", "perception_gain": 1.0, "preferred_range": 20.0, "vision_range": 42.0,
			"accuracy": 1.0, "damage": 15, "health": 60, "movement_speed": 3.0,
		}, 20.0, false, false, false, 1.2, true) -
		Rules.enemy_hit_chance({
			"ai_role": "infantry", "perception_gain": 1.0, "preferred_range": 20.0, "vision_range": 42.0,
			"accuracy": 1.0, "damage": 15, "health": 60, "movement_speed": 3.0,
		}, 20.0, false, false, false, 1.2, false),
		0.001,
	)
	_report["cases"]["exposed_return_fire"] = fire_rec
	player.debug_invulnerable = true

	# 8) Assault evidence shots with the assault mission alone (no second
	# live mission/camera/HUD in the viewport).
	if _shots_dir != "":
		player.debug_invulnerable = true
		player.vitals.health = 100.0
		player.vitals.downed = false
		player.vitals.dead = false
		player.enabled = true
		for _i in range(300):
			m.advance(FRAME_DT)
		_teleport(m, player, -18.0, 89.2, 0.0)
		m.advance(FRAME_DT)
		await _capture(m, "trench_spawn")
		_teleport(m, player, -18.0, 86.6, 0.0)
		player.set_aim_yaw_pitch(0.0, 1.0)
		m.advance(FRAME_DT)
		await _capture(m, "upper_level")
		var ladder_x: float = -57.6286
		_teleport(m, player, ladder_x, 86.7, 0.0)
		player.set_aim_yaw_pitch(180.0, -46.0)
		m.advance(FRAME_DT)
		await _capture(m, "ladder_top")
		m.press_interact()
		for i in range(135):
			m.advance(FRAME_DT)
		await _capture(m, "ladder_down_mid")
		for i in range(160):
			m.advance(FRAME_DT)
		await _capture(m, "ladder_down_end")
		player.debug_invulnerable = false
		player.vitals.health = 100.0
		player.vitals.downed = false
		player.enabled = true
		_teleport(m, player, -18.0, 86.5, 180.0)
		player.set_aim_yaw_pitch(180.0, -18.0)
		for i in range(90):
			var inp: Dictionary = {"move": Vector2(0.0, 1.0)}
			if i == 1:
				inp["jump"] = true
			m.set_virtual_input(inp)
			m.advance(FRAME_DT)
			if i == 24:
				await _capture(m, "fall_midair")
			if bool(player.get("grounded")) and i > 5:
				break
		m.set_virtual_input({})
		for i in range(12):
			m.advance(FRAME_DT)
		await _capture(m, "fall_landed")
		if fire_spot_found:
			player.vitals.health = 100.0
			player.vitals.downed = false
			player.enabled = true
			player.debug_invulnerable = false
			player.teleport_to(Vector3(fire_spot.x, fire_spot.y, fire_spot.z), 0.0)
			for i in range(160):
				m.advance(FRAME_DT)
				if float(player.vitals.health) < 82.0 or bool(player.vitals.downed):
					break
			await _capture(m, "exposed_return_fire")
	m.queue_free()
	for _i in range(3):
		await process_frame

	# 9) Defense hold zone sizes + guidance radius (enemy breach uses same ring).
	var dm: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	var dplayer: Node = dm.get("player") as Node
	dplayer.debug_invulnerable = true
	var dcache: Array = dm.get("_objectives_cache") as Array
	var defense_zones: Dictionary = {}
	for entry_v in dcache:
		var de: Dictionary = entry_v as Dictionary
		var role_d: String = str(de["role"])
		defense_zones[role_d] = snappedf(float(de["radius"]), 0.01)
	var bay1_def_entry: Dictionary = {}
	for entry_v in dcache:
		var de2: Dictionary = entry_v as Dictionary
		if str(de2["role"]) == "front_bay_1":
			bay1_def_entry = de2
	var bay1_def_pos: Vector3 = bay1_def_entry["pos_world"] as Vector3
	var dzone_rec: Dictionary = {}
	for dist_v in [12.0, 12.7, 13.6]:
		var dd: float = float(dist_v)
		var tx2: float = bay1_def_pos.x + dd
		var tz2: float = bay1_def_pos.z
		dplayer.teleport_to(Vector3(tx2, field.ground_height(tx2, tz2), tz2), 0.0)
		dm.advance(FRAME_DT)
		dm.advance(FRAME_DT)
		var dg: Dictionary = dm.get("_guidance") as Dictionary
		dzone_rec[str(dist_v)] = {
			"inside": bool(dg.get("inside_objective_zone", false)),
			"zone_radius": snappedf(float(dg.get("zone_radius", 0.0)), 0.01),
		}
	_report["cases"]["defense_zones"] = {
		"radii": defense_zones,
		"guidance_zone": dzone_rec,
	}
	if _shots_dir != "":
		var inside_x: float = bay1_def_pos.x + 8.0
		var inside_z: float = bay1_def_pos.z
		dplayer.teleport_to(Vector3(inside_x, field.ground_height(inside_x, inside_z), inside_z), 0.0)
		dplayer.look_at_world_point(bay1_def_pos + Vector3(0.0, 1.0, 0.0))
		dm.advance(FRAME_DT)
		dm.advance(FRAME_DT)
		await _capture(dm, "defense_hold_zone_inside")
	dm.queue_free()
	for _i in range(3):
		await process_frame

	var trench_ok: bool = true
	for k in trench_cases.keys():
		var tr: Dictionary = trench_cases[k] as Dictionary
		if float(tr["max_stall_s"]) > 0.12 or float(tr["forward_final"]) < 3.0:
			trench_ok = false
	var upper_ok: bool = true
	for k in ["top_edge_east", "top_edge_west"]:
		var ur: Dictionary = upper[k] as Dictionary
		if float(ur["max_stall_s"]) > 0.12 or float(ur["forward_final"]) < 5.0:
			upper_ok = false
	var upper_forward_rec: Dictionary = upper["top_forward"] as Dictionary
	var ladder_rec: Dictionary = _report["cases"]["ladder_down"] as Dictionary
	var walkoff_rec: Dictionary = _report["cases"]["walk_off_fall"] as Dictionary
	var ladder_ok: bool = (
		str(ladder_rec["descend_prompt"]).contains("DESCEND LADDER")
		and float(ladder_rec["up_y_delta"]) > 1.2
		and float(ladder_rec["down_y_delta"]) < -1.2
		and int(ladder_rec["down_completed_frame"]) > 0
		and not bool(ladder_rec["down_end_traversing"])
		and float(ladder_rec["post_down_walk_m"]) > 0.8
		and float(ladder_rec["post_down_max_stall_s"]) < 0.12
	)
	var fall_ok: bool = (
		bool(walkoff_rec["was_airborne"])
		and bool(walkoff_rec["landed_grounded"])
		and float(walkoff_rec["fall_height_last"]) > 1.8
		and float(walkoff_rec["fall_damage_last"]) > 0.5
		and float(walkoff_rec["fall_damage_last"]) <= 30.0
		and float(walkoff_rec["health_after"]) > 60.0
		and float(walkoff_rec["post_fall_walk_m"]) > 0.25
		and float(walkoff_rec["post_fall_max_stall_s"]) < 0.12
		and float(upper_forward_rec["forward_final"]) > 2.0
	)
	var jump_ok: bool = true
	for jr_v in jump_recs:
		var jr: Dictionary = jr_v as Dictionary
		if not bool(jr["was_airborne"]) or not bool(jr["landed"]) or not bool(jr["grounded"]):
			jump_ok = false
		if float(jr["fall_damage_last"]) <= 0.0 or float(jr["fall_damage_last"]) > 40.0:
			jump_ok = false
		if float(jr["health"]) < 40.0:
			jump_ok = false
	var zones_ok: bool = (
		absf(float(zone_rec.get("front_bay_1", 0.0)) - 12.0) < 0.01
		and absf(float(zone_rec.get("front_traverse", 0.0)) - 10.0) < 0.01
		and absf(float(zone_rec.get("front_strongpoint", 0.0)) - 15.0) < 0.01
		and bool((curve_zone_rec["11.0"] as Dictionary)["inside"])
		and bool((curve_zone_rec["12.7"] as Dictionary)["inside"])
		and not bool((curve_zone_rec["13.6"] as Dictionary)["inside"])
		and absf(float((curve_zone_rec["11.0"] as Dictionary)["zone_radius"]) - 12.8) < 0.01
		and absf(float(defense_zones.get("front_bay_1", 0.0)) - 12.0) < 0.01
		and absf(float(defense_zones.get("front_traverse", 0.0)) - 10.0) < 0.01
		and absf(float(defense_zones.get("front_strongpoint", 0.0)) - 15.0) < 0.01
		and bool((dzone_rec["12.0"] as Dictionary)["inside"])
		and bool((dzone_rec["12.7"] as Dictionary)["inside"])
		and not bool((dzone_rec["13.6"] as Dictionary)["inside"])
		and absf(float((dzone_rec["12.0"] as Dictionary)["zone_radius"]) - 12.8) < 0.01
	)
	var enemy_ok: bool = (
		not exposed_in_trench and exposed_on_top
		and float(fire_rec["defenders_home_max_drift"]) < 0.5
		and float(fire_rec["defender_cover_min"]) > 0.45
		and bool(fire_rec["spot_found"])
		and float(fire_rec.get("damage_in_6s", 0.0)) >= 12.0
		and float(fire_rec.get("first_damage_t", 99.0)) <= 5.0
		and float(fire_rec["hit_chance_exposed_bonus"]) > 0.0
	)
	var fall_curve_ok: bool = (
		float((_report["cases"]["fall_damage_curve"] as Dictionary)["safe_1_8"]) == 0.0
		and absf(float((_report["cases"]["fall_damage_curve"] as Dictionary)["trench_2_4"]) - 8.4) < 0.05
		and float((_report["cases"]["fall_damage_curve"] as Dictionary)["cap_8_0"]) == 60.0
	)
	_report["checks"] = {
		"trench_smooth": trench_ok,
		"upper_walk": upper_ok,
		"ladder_down": ladder_ok,
		"walk_off_fall": fall_ok,
		"jump_off_edges": jump_ok,
		"fall_curve": fall_curve_ok,
		"zones": zones_ok,
		"exposed_return_fire": enemy_ok,
	}
	for mk in (_report["checks"] as Dictionary).keys():
		if not bool((_report["checks"] as Dictionary)[mk]):
			_fail("movement check failed: %s" % str(mk))
	_finish()


func _finish() -> void:
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("MOVEMENT_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
