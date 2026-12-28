extends SceneTree

## Deterministic headless probe for playtest-3 real projectile ballistics:
## flight time (not same-frame), bullet drop over distance, terrain/kit wall
## blocking, delayed character damage on impact frame, disabled friendly fire,
## enemy projectile travel + dodge, pooled 128-projectile updates with zero
## per-bullet nodes, and 200-bullet pure-rule simulation headroom.
## Optional Forward+ visual capture (tracer flight frames) via --shots=<dir>.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_ballistics_probe.gd -- --out=<json>
##   godot --path . --script res://lookdev/trench_runtime/mission_ballistics_probe.gd -- --out=<json> --shots=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const RULES = preload("res://game/src/rules/ww1_trench_mission_rules.gd")
const BALLISTICS = preload("res://game/src/rules/ww1_ballistics_rules.gd")

var _args: Dictionary = {}
var _out_path: String = ""
var _shots_dir: String = ""
var _width: int = 1920
var _height: int = 1080
var _report: Dictionary = {"schema": "janus-ww1-ballistics-probe-v1", "ok": true, "errors": [], "shots": [], "cases": {}}


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var t: String = s.substr(2)
		var idx: int = t.find("=")
		if idx >= 0:
			_args[t.substr(0, idx)] = t.substr(idx + 1)
		else:
			_args[t] = "1"
	_out_path = str(_args.get("out", ""))
	_shots_dir = str(_args.get("shots", ""))
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_run.call_deferred()


func _fail(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("BALLISTICS_PROBE_ERROR %s" % msg)


func _configure_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_root()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))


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
	await m.preload_all_enemy_templates()
	return m


func _free(m: Node) -> void:
	m.queue_free()
	for i in range(3):
		await process_frame


func _find_active_projectile(m: Node, pid: int) -> Dictionary:
	for p_v in (m.call("get_projectiles") as Array):
		var p: Dictionary = p_v as Dictionary
		if bool(p.get("active", false)) and int(p.get("id", -1)) == pid:
			return p
	return {}


func _find_clear_lane(m: Node, min_dist: float = 50.0, max_dist: float = 80.0) -> Dictionary:
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var cols: WW1KitColliders = m.get("kit_colliders") as WW1KitColliders
	var dirs: Array = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	for z in range(-86, 87, 10):
		for x in range(-96, 97, 10):
			if not field.capsule_standable(float(x), float(z)) or field.slope_deg(float(x), float(z)) > 25.0:
				continue
			var feet_a: Vector3 = Vector3(float(x), field.ground_height(float(x), float(z)), float(z))
			var eye_a: Vector3 = feet_a + Vector3(0.0, 1.5, 0.0)
			for d_v in dirs:
				var d2: Vector2 = d_v as Vector2
				for dist in [max_dist - 20.0, max_dist - 10.0, min_dist + 5.0]:
					if float(dist) < min_dist or float(dist) > max_dist:
						continue
					var bx: float = float(x) + d2.x * float(dist)
					var bz: float = float(z) + d2.y * float(dist)
					if absf(bx) > 120.0 or absf(bz) > 150.0:
						continue
					if not field.capsule_standable(bx, bz) or field.slope_deg(bx, bz) > 25.0:
						continue
					var feet_b: Vector3 = Vector3(bx, field.ground_height(bx, bz), bz)
					var chest_b: Vector3 = feet_b + Vector3(0.0, 1.0, 0.0)
					if float(m.call("_sweep_terrain_t", eye_a, chest_b)) >= 0.0:
						continue
					if cols.segment_blocked_t(eye_a, chest_b, 0.015) >= 0.0:
						continue
					return {"a": feet_a, "b": feet_b, "dist": float(dist), "eye_a": eye_a, "chest_b": chest_b}
	return {}


func _case_flight_time_and_drop(m: Node) -> void:
	var fields: Dictionary = {}
	for wid in ["smle_no1_mk3", "gewehr_98"]:
		var spawned: Dictionary = m.call("fire_projectile", Vector3(0.0, 80.0, 0.0), Vector3(0.0, 0.0, -1.0), wid, "player", "british_commonwealth", {}) as Dictionary
		var pid: int = int(spawned.get("id", -1))
		var frames_100: int = -1
		for i in range(90):
			m.call("advance", FRAME_DT)
			var p: Dictionary = _find_active_projectile(m, pid)
			if p.is_empty():
				break
			if float(p.get("distance", 0.0)) >= 100.0:
				frames_100 = i + 1
				break
		var t100: float = float(frames_100) * FRAME_DT if frames_100 > 0 else -1.0
		fields[wid] = {"frames_to_100m": frames_100, "time_to_100m_s": snappedf(t100, 0.0001)}
		if frames_100 <= 0 or t100 < 0.10 or t100 > 0.20:
			_fail("%s 100m travel time invalid: %s" % [wid, str(t100)])
		if frames_100 == 1 and wid == "smle_no1_mk3":
			_pass_frame_note(fields, wid, frames_100)
		if frames_100 <= 1:
			_fail("%s hit 100m on the same frame (hitscan)" % wid)
	# Runtime drop at 150 m and 300 m (spawn high above terrain).
	for wid in ["smle_no1_mk3", "gewehr_98"]:
		var drops: Dictionary = {}
		for target_dist in [150.0, 300.0]:
			var spawned2: Dictionary = m.call("fire_projectile", Vector3(0.0, 80.0, 0.0), Vector3(0.0, 0.0, -1.0), wid, "player", "british_commonwealth", {}) as Dictionary
			var pid2: int = int(spawned2.get("id", -1))
			var last_pos: Vector3 = Vector3(0.0, 80.0, 0.0)
			var measure_dist: float = -1.0
			for i in range(120):
				m.call("advance", FRAME_DT)
				var p2: Dictionary = _find_active_projectile(m, pid2)
				if p2.is_empty():
					break
				last_pos = p2.get("pos", last_pos) as Vector3
				if float(p2.get("distance", 0.0)) >= target_dist:
					measure_dist = float(p2.get("distance", 0.0))
					break
			var drop: float = 80.0 - last_pos.y
			drops[str(int(target_dist))] = {
				"distance_m": snappedf(measure_dist, 0.01), "drop_m": snappedf(drop, 0.001),
			}
			if measure_dist < 0.0 or drop <= 0.10:
				_fail("%s no measurable drop at %d m: %s" % [wid, int(target_dist), str(drops)])
		if float((drops["150"] as Dictionary)["drop_m"]) < 0.12:
			_fail("%s drop at 150m too small" % wid)
		if float((drops["300"] as Dictionary)["drop_m"]) <= float((drops["150"] as Dictionary)["drop_m"]) * 2.0:
			_fail("%s drop does not grow with distance" % wid)
		fields[wid + "_drops"] = drops
	# Faster pistol round drops far more at short range.
	var pistol_spawn: Dictionary = m.call("fire_projectile", Vector3(0.0, 80.0, 0.0), Vector3(0.0, 0.0, -1.0), "webley_mk6", "player", "british_commonwealth", {}) as Dictionary
	var ppid: int = int(pistol_spawn.get("id", -1))
	var pistol_pos: Vector3 = Vector3(0.0, 80.0, 0.0)
	for i in range(90):
		m.call("advance", FRAME_DT)
		var pp: Dictionary = _find_active_projectile(m, ppid)
		if pp.is_empty():
			break
		pistol_pos = pp.get("pos", pistol_pos) as Vector3
		if float(pp.get("distance", 0.0)) >= 50.0:
			break
	fields["webley_drop_50m"] = snappedf(80.0 - pistol_pos.y, 0.001)
	if float(fields["webley_drop_50m"]) < 0.15:
		_fail("Webley 50m drop too small: %s" % str(fields["webley_drop_50m"]))
	_report["cases"]["flight_time_and_drop"] = fields


func _pass_frame_note(fields: Dictionary, wid: String, frames: int) -> void:
	fields[wid]["not_same_frame"] = frames > 1


func _case_wall_and_terrain_block(m: Node) -> void:
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var player_side: String = str(m.get("player_side"))
	var anchors: Dictionary = m.get("anchors") as Dictionary
	var bay_id: String = "british_front_bay_2" if player_side == "british_commonwealth" else "german_front_bay_2"
	var bay_a: Array = (anchors[bay_id] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
	var bay_x: float = float(bay_a[0])
	var bay_z: float = float(bay_a[2])
	player.call("teleport_to", Vector3(bay_x, field.ground_height(bay_x, bay_z), bay_z), 0.0)
	m.call("advance", FRAME_DT)
	var attack: Vector2 = m.get("_world_attack_dir") as Vector2
	var origin: Vector3 = player.call("eye_world") as Vector3
	var dir: Vector3 = Vector3(attack.x, 0.0, attack.y).normalized()
	var spawned: Dictionary = m.call("fire_projectile", origin, dir, "smle_no1_mk3", "player", player_side, {}) as Dictionary
	var pid: int = int(spawned.get("id", -1))
	var blocked_frames: int = 0
	var last_p: Dictionary = {}
	for i in range(45):
		m.call("advance", FRAME_DT)
		blocked_frames += 1
		last_p = _find_active_projectile(m, pid)
		if last_p.is_empty():
			break
	var rec: Dictionary = {
		"blocked": last_p.is_empty(),
		"frames": blocked_frames,
		"distance_m": snappedf(float(last_p.get("distance", 0.0)), 0.01) if not last_p.is_empty() else -1.0,
		"last_impact": "world",
	}
	# Find the projectile slot's last ground/kit impact position via projectiles spawned count.
	rec["blocked_quickly"] = last_p.is_empty() and blocked_frames <= 45
	if last_p.is_empty():
		# confirm it did not travel full range: inspect slot for the id's final pos if still in pool
		for p_v in (m.call("get_projectiles") as Array):
			var p: Dictionary = p_v as Dictionary
			if int(p.get("id", -1)) == pid:
				rec["final_pos"] = [snappedf((p["pos"] as Vector3).x, 0.01), snappedf((p["pos"] as Vector3).y, 0.01), snappedf((p["pos"] as Vector3).z, 0.01)]
				rec["final_distance_m"] = snappedf(float(p.get("distance", 0.0)), 0.01)
				rec["final_range_m"] = float(p.get("range", 0.0))
				rec["stopped_before_max_range"] = float(p.get("distance", 0.0)) < float(p.get("range", 760.0)) * 0.5
	_report["cases"]["wall_terrain_block"] = rec
	if not last_p.is_empty() or not bool(rec.get("stopped_before_max_range", false)):
		_fail("trench wall/terrain did not stop bullet: %s" % JSON.stringify(rec))


func _case_character_hit_and_friendly_fire(m: Node) -> void:
	var lane: Dictionary = _find_clear_lane(m, 50.0, 75.0)
	if lane.is_empty():
		_fail("no clear shot lane found for character hit test")
		return
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var player_side: String = str(m.get("player_side"))
	var enemy_side: String = str(m.get("enemy_side"))
	var feet_a: Vector3 = lane["a"] as Vector3
	var feet_b: Vector3 = lane["b"] as Vector3
	player.call("teleport_to", feet_a, 0.0)
	m.call("advance", FRAME_DT)
	# Spawn a staged test enemy on the clear lane (no mission enemies in defense prep).
	var to_a: Vector3 = feet_a - feet_b
	var yaw_deg: float = rad_to_deg(atan2(-to_a.x, -to_a.z))
	var rec: Dictionary = m.call("_spawn_enemy", enemy_side, "rifleman", feet_b, yaw_deg, "defender", {"state": "hold", "crouch": 0.0}) as Dictionary
	if rec.is_empty():
		_fail("failed to spawn staged test enemy")
		return
	var actor: Node3D = rec["actor"] as Node3D
	var hit_origin: Vector3 = actor.call("hit_origin") as Vector3
	var target_pt: Vector3 = hit_origin + Vector3(0.0, 0.25, 0.0)
	var origin_eye: Vector3 = player.call("eye_world") as Vector3
	# Clear-lane check used 1.5m eye; adjust exact aim from actual eye.
	var aim_dir: Vector3 = (target_pt - origin_eye).normalized()
	var hp_before: float = float(rec["health"])
	player.set("debug_invulnerable", true)
	var spawned: Dictionary = m.call("fire_projectile", origin_eye, aim_dir, "smle_no1_mk3", "player", player_side, {}) as Dictionary
	var pid: int = int(spawned.get("id", -1))
	var hp_after_spawn: float = float(rec["health"])
	var hit_frame: int = -1
	var impact_dist: float = -1.0
	var frames: int = 0
	for i in range(60):
		m.call("advance", FRAME_DT)
		frames = i + 1
		if float(rec["health"]) < hp_before:
			hit_frame = frames
			break
	var p_after: Dictionary = _find_active_projectile(m, pid)
	impact_dist = float(p_after.get("distance", -1.0)) if not p_after.is_empty() else -1.0
	var char_case: Dictionary = {
		"lane_distance_m": snappedf(float(lane["dist"]), 0.01),
		"health_before": hp_before,
		"health_after_spawn_frame": hp_after_spawn,
		"health_after": float(rec["health"]),
		"damage_delay_frames": hit_frame,
		"damage_delay_s": snappedf(float(maxi(0, hit_frame)) * FRAME_DT, 0.0001),
		"shots_hit": int(m.get("shots_hit")),
	}
	if hit_frame <= 1 or absf(hp_after_spawn - hp_before) > 0.001 or float(rec["health"]) >= hp_before:
		_fail("character hit was not delayed to impact frame: %s" % JSON.stringify(char_case))
	# Friendly fire disabled: player-kind projectile with same side as enemy must not hurt it.
	var hp_before_ff: float = float(rec["health"])
	m.call("fire_projectile", origin_eye, aim_dir, "smle_no1_mk3", "player", enemy_side, {"shooter_id": 999})
	for i in range(30):
		m.call("advance", FRAME_DT)
	char_case["friendly_fire_enemy_health_delta"] = snappedf(float(rec["health"]) - hp_before_ff, 0.001)
	if absf(float(rec["health"]) - hp_before_ff) > 0.001:
		_fail("friendly fire hurt enemy: %s" % JSON.stringify(char_case))
	# Friendly fire disabled against player: enemy-kind projectile owned by player side.
	var player_hp_before: float = float(player.vitals.health)
	player.set("debug_invulnerable", false)
	m.call("fire_projectile", origin_eye + Vector3(0.0, 0.0, 2.0), (origin_eye - (origin_eye + Vector3(0.0, 0.0, 2.0))).normalized(), "smle_no1_mk3", "enemy", player_side, {"damage": 25.0})
	for i in range(30):
		m.call("advance", FRAME_DT)
	char_case["friendly_fire_player_health_delta"] = snappedf(float(player.vitals.health) - player_hp_before, 0.001)
	if absf(float(player.vitals.health) - player_hp_before) > 0.001:
		_fail("friendly fire hurt player: %s" % JSON.stringify(char_case))
	player.set("debug_invulnerable", true)
	_report["cases"]["character_hit_and_friendly_fire"] = char_case


func _case_enemy_projectile_travel_and_dodge(m: Node) -> void:
	var lane: Dictionary = _find_clear_lane(m, 50.0, 75.0)
	if lane.is_empty():
		_fail("no clear lane found for enemy projectile test")
		return
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var player_side: String = str(m.get("player_side"))
	var enemy_side: String = str(m.get("enemy_side"))
	var feet_a: Vector3 = lane["a"] as Vector3
	var feet_b: Vector3 = lane["b"] as Vector3
	player.call("teleport_to", feet_a, 0.0)
	m.call("advance", FRAME_DT)
	player.set("debug_invulnerable", false)
	var eye_a: Vector3 = player.call("eye_world") as Vector3
	var muzzle_b: Vector3 = feet_b + Vector3(0.0, 1.45, 0.0)
	var dir: Vector3 = (eye_a - muzzle_b).normalized()
	var hp_before: float = float(player.vitals.health)
	var spawned: Dictionary = m.call("fire_projectile", muzzle_b, dir, "smle_no1_mk3", "enemy", enemy_side, {"damage": 22.0, "shooter_id": 777}) as Dictionary
	var pid: int = int(spawned.get("id", -1))
	var hit_frame: int = -1
	var spawned_at_muzzle: bool = (spawned.get("pos", Vector3.ZERO) as Vector3).distance_to(muzzle_b) < 0.01
	for i in range(60):
		m.call("advance", FRAME_DT)
		if float(player.vitals.health) < hp_before:
			hit_frame = i + 1
			break
	var hp_after_hit: float = float(player.vitals.health)
	# Second shot: step sideways after firing to dodge the in-flight bullet.
	player.call("teleport_to", feet_a, 0.0)
	m.call("advance", FRAME_DT)
	player.set("debug_invulnerable", false)
	eye_a = player.call("eye_world") as Vector3
	dir = (eye_a - muzzle_b).normalized()
	var hp_before_dodge: float = float(player.vitals.health)
	var spawned2: Dictionary = m.call("fire_projectile", muzzle_b, dir, "smle_no1_mk3", "enemy", enemy_side, {"damage": 22.0, "shooter_id": 778}) as Dictionary
	var pid2: int = int(spawned2.get("id", -1))
	# Lateral step 2.0 m to a standable spot on the next frame(s) while bullet flies.
	var perp: Vector2 = Vector2(-dir.z, dir.x).normalized() * 2.0
	var dodge_pos: Vector2 = Vector2(feet_a.x + perp.x, feet_a.z + perp.y)
	if not field.capsule_standable(dodge_pos.x, dodge_pos.y):
		dodge_pos = Vector2(feet_a.x - perp.x, feet_a.z - perp.y)
	var dodged_frames: int = 0
	for i in range(30):
		if i == 0:
			player.call("teleport_to", Vector3(dodge_pos.x, field.ground_height(dodge_pos.x, dodge_pos.y), dodge_pos.y), 0.0)
		m.call("advance", FRAME_DT)
		dodged_frames += 1
		if _find_active_projectile(m, pid2).is_empty():
			break
	var rec: Dictionary = {
		"muzzle_spawn_exact": spawned_at_muzzle,
		"lane_distance_m": snappedf(float(lane["dist"]), 0.01),
		"hit_delay_frames": hit_frame,
		"hit_delay_s": snappedf(float(maxi(0, hit_frame)) * FRAME_DT, 0.0001),
		"damage_applied": snappedf(hp_before - hp_after_hit, 0.01),
		"dodge_health_delta": snappedf(float(player.vitals.health) - hp_before_dodge, 0.001),
		"dodge_projectile_cleared_frames": dodged_frames,
	}
	_report["cases"]["enemy_projectile_travel_and_dodge"] = rec
	if hit_frame <= 1:
		_fail("enemy projectile hit was not delayed: %s" % JSON.stringify(rec))
	if float(rec["damage_applied"]) <= 0.0:
		_fail("enemy projectile did not damage player: %s" % JSON.stringify(rec))
	if absf(float(rec["dodge_health_delta"])) > 0.001:
		_fail("player could not dodge enemy projectile: %s" % JSON.stringify(rec))
	if not spawned_at_muzzle:
		_fail("enemy projectile did not spawn at muzzle")
	player.set("debug_invulnerable", true)


func _case_pooled_performance(m: Node) -> void:
	# Pure-rules 200 in-flight projectiles headroom.
	var sims: Array = []
	for i in range(200):
		var origin: Vector3 = Vector3(float(i % 20) * 2.0 - 20.0, 80.0, 0.0)
		sims.append({
			"pos": origin,
			"vel": BALLISTICS.initial_velocity(Vector3(0.0, 0.0, -1.0), 744.0),
		})
	var t0: int = Time.get_ticks_usec()
	var frames: int = 120
	for _f in range(frames):
		for s_v in sims:
			var s: Dictionary = s_v as Dictionary
			var subs: Array = BALLISTICS.substep_projectile(s["pos"] as Vector3, s["vel"] as Vector3, FRAME_DT, 9.81, 0.35)
			var last: Dictionary = subs[subs.size() - 1] as Dictionary
			s["pos"] = last["end"] as Vector3
			s["vel"] = last["velocity"] as Vector3
	var pure_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	# Runtime 128-slot pooled update + MultiMesh trail refresh, no node growth.
	var node_before: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var active_spawned: int = 0
	for i in range(128):
		var ang: float = float(i) * 0.37
		var origin2: Vector3 = Vector3(cos(ang) * 30.0, 80.0 + sin(ang * 1.7) * 8.0, 0.0)
		var dir2: Vector3 = Vector3(0.0, sin(ang * 0.5) * 0.02, -1.0).normalized()
		var p: Dictionary = m.call("fire_projectile", origin2, dir2, "smle_no1_mk3", "player", "british_commonwealth", {}) as Dictionary
		if not p.is_empty():
			active_spawned += 1
			p["lifetime"] = 10.0
			p["range"] = 5000.0
	var t1: int = Time.get_ticks_usec()
	var update_frames: int = 30
	for _f2 in range(update_frames):
		m.call("_update_projectiles", FRAME_DT)
	var runtime_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0 / float(update_frames)
	var node_after: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var active_now: int = 0
	for p_v in (m.call("get_projectiles") as Array):
		if bool((p_v as Dictionary).get("active", false)):
			active_now += 1
	for p_v in (m.call("get_projectiles") as Array):
		(p_v as Dictionary)["active"] = false
	var rec: Dictionary = {
		"pure_200_bullets_frames": frames,
		"pure_200_bullets_ms_per_frame": snappedf(pure_ms, 0.0001),
		"runtime_active_spawned": active_spawned,
		"runtime_active_after": active_now,
		"runtime_update_ms_per_frame_128": snappedf(runtime_ms, 0.0001),
		"nodes_before": node_before,
		"nodes_after": node_after,
		"node_delta": node_after - node_before,
		"passes_200_bullet_headroom": pure_ms <= 4.0,
	}
	_report["cases"]["pooled_performance"] = rec
	if active_now < 120:
		_fail("pooled projectile slots not active for perf test: %d" % active_now)
	if node_after - node_before > 2:
		_fail("projectiles allocated scene nodes: delta=%d" % (node_after - node_before))
	if pure_ms > 4.0 or runtime_ms > 4.0:
		_fail("projectile simulation over budget: pure=%f ms runtime=%f ms" % [pure_ms, runtime_ms])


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
	print("BALLISTICS_SHOT %s err=%d" % [out_path, err])


func _run_visual(m: Node) -> void:
	if _shots_dir == "":
		return
	_configure_window()
	var lane: Dictionary = _find_clear_lane(m, 50.0, 75.0)
	if lane.is_empty():
		_fail("no clear lane for visual capture")
		return
	var player: Node = m.get("player") as Node
	var player_side: String = str(m.get("player_side"))
	var feet_a: Vector3 = lane["a"] as Vector3
	var feet_b: Vector3 = lane["b"] as Vector3
	player.call("teleport_to", feet_a, 0.0)
	var muzzle_b: Vector3 = feet_b + Vector3(0.0, 1.45, 0.0)
	var eye_a: Vector3 = feet_a + Vector3(0.0, 1.6, 0.0)
	var dir: Vector3 = (muzzle_b - eye_a).normalized()
	player.call("look_at_world_point", muzzle_b)
	m.call("advance", FRAME_DT)
	for i in range(3):
		await process_frame
	await _capture("ballistics_pre_fire")
	m.call("fire_projectile", player.call("muzzle_world") as Vector3, dir, "smle_no1_mk3", "player", player_side, {})
	var pid: int = int(((m.call("get_projectiles") as Array)[0] as Dictionary).get("id", -1))
	# capture mid-flight frames while the projectile is still active
	for i in range(4):
		m.call("advance", FRAME_DT)
		await _capture("ballistics_flight_%d" % i)
	# Also fire an enemy tracer crossing toward the player for visual clarity.
	m.call("fire_projectile", muzzle_b, (eye_a - muzzle_b).normalized(), "gewehr_98", "enemy", str(m.get("enemy_side")), {"damage": 0.0})
	m.call("advance", FRAME_DT)
	await _capture("ballistics_crossfire")
	m.call("advance", FRAME_DT)
	await _capture("ballistics_impact")


func _run() -> void:
	var m: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.set("debug_invulnerable", true)
	_report["pool_size"] = (m.call("get_projectiles") as Array).size()
	if int(_report["pool_size"]) != 128:
		_fail("projectile pool size expected 128 got %d" % int(_report["pool_size"]))
	_case_flight_time_and_drop(m)
	_case_wall_and_terrain_block(m)
	_case_character_hit_and_friendly_fire(m)
	_case_enemy_projectile_travel_and_dodge(m)
	# fresh mission for pooled perf so staged enemy/projectile state is clean
	var m2: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	(m2.get("player") as Node).set("debug_invulnerable", true)
	_case_pooled_performance(m2)
	await _run_visual(m2)
	await _free(m2)
	await _free(m)
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("BALLISTICS_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
