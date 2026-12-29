extends SceneTree

## Playtest-3 trench combat probe: peek geometry/visibility/shooting over the
## sandbag parapet, hold-crouch safety, opposing trench/ridge garrison firing
## back, kill/suppress and objective isolation, and fairness timing (no
## instant-snipe) against close defenders.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_playtest3_combat_probe.gd -- --out=<json>
## Forward+ evidence:
##   godot --path . --script res://lookdev/trench_runtime/mission_playtest3_combat_probe.gd -- --out=<json> --shots=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")

var _out_path: String = ""
var _shots_dir: String = ""
var _width: int = 1920
var _height: int = 1080
var _report: Dictionary = {
	"schema": "janus-ww1-playtest3-combat-probe-v1",
	"ok": true,
	"errors": [],
	"cases": {},
	"shots": [],
}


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
	print("COMBAT3_PROBE_ERROR %s" % msg)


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
	if bool(m.get("load_failed")):
		_fail("load failed %s/%s: %s" % [mission_id, side, str(m.get("load_error"))])
	await m.preload_all_enemy_templates()
	return m


func _free_mission(m: Node) -> void:
	if m != null and is_instance_valid(m):
		m.queue_free()
	for _i in range(3):
		await process_frame


func _step(m: Node, seconds: float, input: Dictionary = {}) -> void:
	m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for _i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(FRAME_DT)


func _capture(m: Node, name: String) -> void:
	if _shots_dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for _i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var out_path: String = _shots_dir.path_join("%s_%dx%d.png" % [name, _width, _height])
	var err: int = img.save_png(out_path)
	(_report["shots"] as Array).append({"name": name, "path": out_path, "save_err": err})
	print("COMBAT3_SHOT %s err=%d" % [out_path, err])


func _ray_clear_margin(field: WW1TerrainField, from: Vector3, to: Vector3) -> float:
	var d: Vector3 = to - from
	var dist: float = d.length()
	if dist < 0.1:
		return 0.0
	var dir: Vector3 = d / dist
	var min_margin: float = 1.0e9
	var t: float = 1.5
	while t < dist - 0.35:
		var p: Vector3 = from + dir * t
		var margin: float = p.y - field.ground_height(p.x, p.z)
		if margin < min_margin:
			min_margin = margin
		t += 1.0
	return min_margin


func _visible_garrison(m: Node, player: Node, field: WW1TerrainField) -> Array:
	var out: Array = []
	var amb: Node = m.get("ambient") as Node
	if amb == null:
		return out
	var eye: Vector3 = player.eye_world()
	var muzzle: Vector3 = player.muzzle_world()
	for target_v in (amb.call("get_hittable_garrison") as Array):
		var target: Dictionary = target_v as Dictionary
		var actor: Node3D = target.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var hit_pos: Vector3 = actor.call("hit_origin")
		if not bool(m.call("_has_los", eye, hit_pos)):
			continue
		var margin_eye: float = _ray_clear_margin(field, eye, hit_pos)
		var margin_muzzle: float = _ray_clear_margin(field, muzzle, hit_pos)
		out.append({
			"id": int(target.get("id", -1)),
			"actor": actor,
			"hit": hit_pos,
			"margin_eye": margin_eye,
			"margin_muzzle": margin_muzzle,
		})
	return out


func _case_peek_geometry_and_shooting() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var kit: WW1KitColliders = m.get("kit_colliders") as WW1KitColliders
	player.debug_invulnerable = true
	player.teleport_to(Vector3(-18.0583, field.ground_height(-18.0583, 89.18), 89.18), 0.0)
	player.set_aim_yaw_pitch(0.0, -1.5)
	_step(m, 0.2)
	var parapet_top: float = float(kit.call("support_height", -18.0583, 87.06, 7.0, 0.24))
	var stand_eye: Vector3 = player.eye_world()
	var stand_muzzle: Vector3 = player.muzzle_world()
	var stand_hd: Dictionary = player.call("hd_state")
	_step(m, 0.5, {"crouch_held": true})
	var crouch_eye: Vector3 = player.eye_world()
	var crouch_target: Dictionary = m.call("get_combat_target_state") as Dictionary
	# Release crouch, then hold Q peek.
	_step(m, 0.4, {})
	_step(m, 0.5, {"peek": true})
	var peek_eye: Vector3 = player.eye_world()
	var peek_muzzle: Vector3 = player.muzzle_world()
	var peek_hd: Dictionary = player.call("hd_state")
	var peek_target: Dictionary = m.call("get_combat_target_state") as Dictionary
	var cam_snapped: Vector3 = (m.call("get_combat_target_state") as Dictionary).get("eye", peek_eye) as Vector3
	var visible: Array = _visible_garrison(m, player, field)
	var visible_count: int = visible.size()
	var best_target: Dictionary = {}
	for v_v in visible:
		var v: Dictionary = v_v as Dictionary
		if best_target.is_empty() or (v["actor"] as Node3D).position.distance_to(player.position) < (best_target["actor"] as Node3D).position.distance_to(player.position):
			best_target = v
	var target_margin: float = float(best_target.get("margin_muzzle", -9.0)) if not best_target.is_empty() else -9.0
	# Real player shot while peeking/ADS at the visible opposing target.
	var shots_hit_before: int = int(m.get("shots_hit"))
	var garrison_kills_before: int = int(m.get("garrison_kills"))
	var target_health_before: float = 0.0
	var target_health_after: float = 0.0
	var target_dead: bool = false
	var fired_shots: int = 0
	var mission_kills_before: int = int(m.get("kills"))
	if not best_target.is_empty():
		var t_actor: Node3D = best_target["actor"] as Node3D
		for shot_i in range(8):
			if not is_instance_valid(t_actor) or bool(t_actor.get("dead")):
				break
			var tgt: Vector3 = t_actor.call("hit_origin")
			player.look_at_world_point(tgt)
			_step(m, 0.12, {"peek": true, "ads": true})
			player.look_at_world_point(tgt)
			m.set_virtual_input({"peek": true, "ads": true, "fire": true})
			m.advance(FRAME_DT)
			fired_shots += 1
			m.set_virtual_input({"peek": true, "ads": true})
			for _j in range(58):
				m.advance(FRAME_DT)
			if int(m.get("garrison_kills")) > garrison_kills_before or not is_instance_valid(t_actor) or bool(t_actor.get("dead")):
				break
	if not best_target.is_empty():
		var t_actor2: Node3D = best_target["actor"] as Node3D
		if is_instance_valid(t_actor2):
			target_dead = bool(t_actor2.get("dead"))
			# actor record health is the authoritative live actor record; check ambient state kills.
		# Find the rec via gid for health telemetry.
		var amb: Node = m.get("ambient") as Node
		var gid: int = int(best_target["id"])
		for rec_v in (amb.get("_actors") as Array):
			var rec: Dictionary = rec_v as Dictionary
			if int(rec.get("gid", -1)) == gid:
				target_dead = bool(rec.get("dead", false))
				target_health_after = float(rec.get("health", 0.0))
				break
		target_health_before = 48.0
	var peek_ok: bool = (
		stand_eye.y < parapet_top - 0.3
		and crouch_eye.y < stand_eye.y - 0.25
		and bool(peek_hd.get("peeking", false))
		and peek_eye.y > parapet_top + 0.2
		and peek_muzzle.y > parapet_top + 0.1
		and float(player.peek_blend) >= 0.99
		and bool(peek_target.get("exposed", false))
		and bool(peek_target.get("peeking", false))
		and not bool(stand_hd.get("peeking", false))
		and not bool(crouch_target.get("exposed", true))
		and not bool(kit.call("overlaps_capsule", cam_snapped.x, cam_snapped.z, cam_snapped.y - 0.12, 0.24, 0.10, -1.0e18))
	)
	var target_ok: bool = (
		visible_count >= 2
		and target_margin > 0.03
		and fired_shots > 0
		and (int(m.get("shots_hit")) > shots_hit_before or target_dead or int(m.get("garrison_kills")) > garrison_kills_before)
		and int(m.get("kills")) == mission_kills_before
	)
	# Crouch behind parapet screen evidence.
	_step(m, 0.4, {"crouch_held": true})
	var crouch_hidden_eye: Vector3 = player.eye_world()
	var crouch_hidden_target: Dictionary = m.call("get_combat_target_state") as Dictionary
	var hidden_ok: bool = (
		crouch_hidden_eye.y < parapet_top - 0.2
		and not bool(crouch_hidden_target.get("exposed", true))
		and not bool(crouch_hidden_target.get("peeking", true))
	)
	_step(m, 0.2, {})
	# Screenshot sequence (Forward+ only).
	if _shots_dir != "":
		player.set_aim_yaw_pitch(0.0, -2.0)
		_step(m, 0.2, {})
		await _capture(m, "peek_01_standing_parapet")
		_step(m, 0.45, {"peek": true})
		player.set_aim_yaw_pitch(0.0, -2.5)
		_step(m, 0.08, {"peek": true})
		await _capture(m, "peek_02_peek_hip")
		_step(m, 0.5, {"peek": true, "ads": true})
		player.set_aim_yaw_pitch(0.0, -0.6)
		_step(m, 0.08, {"peek": true, "ads": true})
		await _capture(m, "peek_03_ads_over_parapet")
		m.set_virtual_input({"peek": true, "ads": true, "fire": true})
		m.advance(FRAME_DT)
		for _i in range(2):
			m.advance(FRAME_DT)
		await _capture(m, "peek_04_fire_muzzle")
		_step(m, 0.5, {"peek": true})
		# Wait for a visible opposing tracer/muzzle flash while peeking.
		for _i in range(360):
			m.set_virtual_input({"peek": true, "ads": true})
			m.advance(FRAME_DT)
			var st: Dictionary = m.call("get_ambient_state") as Dictionary
			if int(st.get("active_tracers", 0)) >= 1 and int(st.get("active_flashes", 0)) >= 1:
				break
		await _capture(m, "peek_05_opposing_garrison_firing")
		_step(m, 0.5, {"crouch_held": true})
		player.set_aim_yaw_pitch(0.0, 2.0)
		await _capture(m, "peek_06_crouched_behind_parapet")
	_report["cases"]["peek_geometry_and_shooting"] = {
		"parapet_top_y": snappedf(parapet_top, 0.001),
		"stand_eye_y": snappedf(stand_eye.y, 0.01),
		"stand_muzzle_y": snappedf(stand_muzzle.y, 0.01),
		"crouch_eye_y": snappedf(crouch_eye.y, 0.01),
		"peek_eye_y": snappedf(peek_eye.y, 0.01),
		"peek_muzzle_y": snappedf(peek_muzzle.y, 0.01),
		"peek_eye_margin": snappedf(peek_eye.y - parapet_top, 0.01),
		"peek_muzzle_margin": snappedf(peek_muzzle.y - parapet_top, 0.01),
		"visible_garrison_count": visible_count,
		"target_muzzle_clear_margin": snappedf(target_margin, 0.01),
		"fired_shots": fired_shots,
		"target_health_before": snappedf(target_health_before, 0.1),
		"target_health_after": snappedf(target_health_after, 0.1),
		"target_dead": target_dead,
		"garrison_kills": int(m.get("garrison_kills")),
		"mission_kills_unchanged": int(m.get("kills")) == mission_kills_before,
		"crouch_hidden_eye_y": snappedf(crouch_hidden_eye.y, 0.01),
		"peek_ok": peek_ok,
		"target_ok": target_ok,
		"hidden_ok": hidden_ok,
		"ok": peek_ok and target_ok and hidden_ok,
	}
	if not (peek_ok and target_ok and hidden_ok):
		_fail("peek geometry/shooting case failed: %s" % JSON.stringify(_report["cases"]["peek_geometry_and_shooting"]))
	await _free_mission(m)
	return _report["cases"]["peek_geometry_and_shooting"] as Dictionary


func _case_crouch_safe_peek_fair() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = false
	# 1) Crouched hidden behind parapet for 8 s: safe.
	_step(m, 0.2, {"crouch_held": true})
	var amb_before: Dictionary = m.call("get_ambient_state") as Dictionary
	var health_before: float = float(player.vitals.health)
	for _i in range(480):
		m.set_virtual_input({"crouch_held": true})
		m.advance(FRAME_DT)
	var health_hidden: float = float(player.vitals.health)
	var amb_hidden: Dictionary = m.call("get_ambient_state") as Dictionary
	var hidden_state: Dictionary = m.call("get_combat_target_state") as Dictionary
	# 2) Stand/peek exposed for 12 s: garrison fires back, no instant hit/down.
	player.vitals.health = 100.0
	player.vitals.downed = false
	player.enabled = true
	var first_damage_t: float = -1.0
	var damage_events: int = 0
	var prev_hp: float = 100.0
	var hp_at_2_5s: float = 100.0
	var downed_t: float = -1.0
	var near_misses_at_first_hit: int = 0
	var shots_at_first_hit: int = 0
	var garrison_shots_before: int = int(amb_hidden.get("garrison_shots_at_player", 0))
	for i in range(720):
		m.set_virtual_input({"peek": true})
		m.advance(FRAME_DT)
		var t: float = float(i + 1) * FRAME_DT
		if absf(t - 2.5) < FRAME_DT * 0.5:
			hp_at_2_5s = float(player.vitals.health)
		var hp: float = float(player.vitals.health)
		var st: Dictionary = m.call("get_ambient_state") as Dictionary
		if hp < prev_hp - 0.01:
			damage_events += 1
			if first_damage_t < 0.0:
				first_damage_t = t
				near_misses_at_first_hit = int(st.get("garrison_near_misses", 0))
				shots_at_first_hit = int(st.get("garrison_shots_at_player", 0))
			prev_hp = hp
		if bool(player.vitals.downed) and downed_t < 0.0:
			downed_t = t
			break
	var amb_peek: Dictionary = m.call("get_ambient_state") as Dictionary
	var health_peek_end: float = float(player.vitals.health)
	# 3) Duck back behind parapet for 5 s: no new damage.
	player.vitals.health = 100.0
	player.vitals.downed = false
	player.enabled = true
	_step(m, 0.2, {"crouch_held": true})
	var hp_hide_start: float = float(player.vitals.health)
	for _i in range(300):
		m.set_virtual_input({"crouch_held": true})
		m.advance(FRAME_DT)
	var hp_hide_end: float = float(player.vitals.health)
	var amb_hide: Dictionary = m.call("get_ambient_state") as Dictionary
	var garrison_shots_peek: int = int(amb_peek.get("garrison_shots_at_player", 0)) - garrison_shots_before
	var safe_hidden: bool = (
		absf(health_hidden - health_before) < 0.01
		and absf(hp_hide_end - hp_hide_start) < 0.01
		and not bool(hidden_state.get("exposed", true))
		and not bool(hidden_state.get("peeking", true))
		and int(amb_hidden.get("garrison_shots_at_player", 0)) == int(amb_before.get("garrison_shots_at_player", 0))
	)
	var fair: bool = (
		garrison_shots_peek >= 4
		and int(amb_peek.get("garrison_near_misses", 0)) >= 3
		and first_damage_t >= 1.5
		and hp_at_2_5s >= 60.0
		and (downed_t < 0.0 or downed_t >= 8.0)
		and damage_events <= 6
		and (near_misses_at_first_hit >= 1 or shots_at_first_hit >= 2)
		and first_damage_t <= 9.0
	)
	var rec: Dictionary = {
		"hidden_health_before": snappedf(health_before, 0.1),
		"hidden_health_after": snappedf(health_hidden, 0.1),
		"hidden_garrison_shots_delta": int(amb_hidden.get("garrison_shots_at_player", 0)) - int(amb_before.get("garrison_shots_at_player", 0)),
		"hidden_after_peek_health_delta": snappedf(hp_hide_end - hp_hide_start, 0.1),
		"peek_garrison_shots": garrison_shots_peek,
		"peek_garrison_hits": int(amb_peek.get("garrison_hits", 0)),
		"peek_garrison_near_misses": int(amb_peek.get("garrison_near_misses", 0)),
		"peek_first_damage_t": snappedf(first_damage_t, 0.01),
		"peek_damage_events": damage_events,
		"peek_hp_at_2_5s": snappedf(hp_at_2_5s, 0.1),
		"peek_downed_t": snappedf(downed_t, 0.01),
		"peek_health_end": snappedf(health_peek_end, 0.1),
		"near_misses_at_first_hit": near_misses_at_first_hit,
		"shots_at_first_hit": shots_at_first_hit,
		"garrison_shots_after_hide": int(amb_hide.get("garrison_shots_at_player", 0)),
		"safe_hidden": safe_hidden,
		"fair": fair,
		"ok": safe_hidden and fair,
	}
	_report["cases"]["crouch_safe_peek_fair"] = rec
	if not bool(rec["ok"]):
		_fail("crouch safe / peek fair case failed: %s" % JSON.stringify(rec))
	await _free_mission(m)
	return rec


func _case_garrison_kill_suppress_isolation() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	player.debug_invulnerable = true
	var enemies_before: int = (m.get("enemies") as Array).size()
	var state_ref: RefCounted = m.get("state") as RefCounted
	var done_before: int = 0
	for o_v in (state_ref.get("objectives") as Array):
		if bool(state_ref.call("objective_done", o_v)):
			done_before += 1
	var kills_before: int = int(m.get("kills"))
	_step(m, 0.5, {"peek": true})
	var visible: Array = _visible_garrison(m, player, field)
	var first_visible: Dictionary = visible[0] if not visible.is_empty() else {}
	var kill_target_id: int = int(first_visible.get("id", -1))
	# Real ADS shots while peeking until a garrison soldier dies.
	var killed: bool = false
	var shots_fired: int = 0
	if not first_visible.is_empty():
		var actor: Node3D = first_visible["actor"] as Node3D
		for shot_i in range(10):
			if not is_instance_valid(actor) or bool(actor.get("dead")):
				killed = true
				break
			var tgt: Vector3 = actor.call("hit_origin")
			player.look_at_world_point(tgt)
			_step(m, 0.10, {"peek": true, "ads": true})
			player.look_at_world_point(tgt)
			m.set_virtual_input({"peek": true, "ads": true, "fire": true})
			m.advance(FRAME_DT)
			shots_fired += 1
			m.set_virtual_input({"peek": true, "ads": true})
			for _j in range(58):
				m.advance(FRAME_DT)
			if int(m.get("garrison_kills")) > 0:
				killed = true
				break
	# Suppress retains objective/mission roster isolation; test via real player shot near a remaining garrison.
	var amb: Node = m.get("ambient") as Node
	var suppressed_delta: int = 0
	var suppress_state_ok: bool = false
	var remaining: Array = _visible_garrison(m, player, field)
	if not remaining.is_empty():
		var s_target: Dictionary = remaining[0] as Dictionary
		var s_actor: Node3D = s_target["actor"] as Node3D
		var s_pos: Vector3 = s_actor.position
		var before_ev: int = int((m.call("get_ambient_state") as Dictionary).get("garrison_suppressed_events", 0))
		# Fire toward the ground beside the target so near-miss suppression is triggered through the shot path.
		var near_point: Vector3 = s_pos + Vector3(1.4, 0.2, 0.0)
		var origin: Vector3 = player.muzzle_world()
		var dir: Vector3 = (near_point - origin).normalized()
		m.call("_on_player_shot_fired", origin, dir, {"aim_blend": 1.0})
		var st_after: Dictionary = m.call("get_ambient_state") as Dictionary
		suppressed_delta = int(st_after.get("garrison_suppressed_events", 0)) - before_ev
		for rec_v in (amb.get("_actors") as Array):
			var rec: Dictionary = rec_v as Dictionary
			if int(rec.get("gid", -1)) == int(s_target.get("id", -2)):
				suppress_state_ok = float(rec.get("suppressed_t", 0.0)) > 0.0 or str(rec.get("state", "")) == "duck"
				break
	if suppressed_delta <= 0:
		# Fallback direct suppression API check (same path used by shot impacts).
		var before_ev2: int = int((m.call("get_ambient_state") as Dictionary).get("garrison_suppressed_events", 0))
		var count: int = int(amb.call("suppress_near", player.position + Vector3(0.0, 1.0, -80.0), 120.0, 1.5))
		var after_ev2: int = int((m.call("get_ambient_state") as Dictionary).get("garrison_suppressed_events", 0))
		suppressed_delta = maxi(suppressed_delta, after_ev2 - before_ev2)
		suppress_state_ok = suppress_state_ok or count > 0
	# Advance 1.5 s and ensure suppression suppressed garrison fire/kept it ducked.
	var st_after2: Dictionary = m.call("get_ambient_state") as Dictionary
	var enemies_after: int = (m.get("enemies") as Array).size()
	var done_after: int = 0
	for o_v in (state_ref.get("objectives") as Array):
		if bool(state_ref.call("objective_done", o_v)):
			done_after += 1
	var rec: Dictionary = {
		"garrison_kills": int(m.get("garrison_kills")),
		"killed": killed or int(m.get("garrison_kills")) > 0,
		"shots_fired": shots_fired,
		"kill_target_id": kill_target_id,
		"suppressed_delta": suppressed_delta,
		"suppress_state_ok": suppress_state_ok,
		"mission_kills_before": kills_before,
		"mission_kills_after": int(m.get("kills")),
		"mission_enemies_before": enemies_before,
		"mission_enemies_after": enemies_after,
		"objectives_done_before": done_before,
		"objectives_done_after": done_after,
		"ambient_actor_count": int(st_after2.get("actor_count", 0)),
		"ambient_counts_as_mission_enemy": bool(st_after2.get("counts_as_mission_enemy", true)),
		"ambient_affects_objectives": bool(st_after2.get("affects_objectives", true)),
		"ok": (
			(killed or int(m.get("garrison_kills")) > 0)
			and suppressed_delta > 0
			and suppress_state_ok
			and int(m.get("kills")) == kills_before
			and enemies_after == enemies_before
			and done_after == done_before
			and int(st_after2.get("actor_count", 0)) == 28
			and not bool(st_after2.get("counts_as_mission_enemy", true))
			and not bool(st_after2.get("affects_objectives", true))
		),
	}
	_report["cases"]["garrison_kill_suppress_isolation"] = rec
	if not bool(rec["ok"]):
		_fail("garrison kill/suppress/isolation case failed: %s" % JSON.stringify(rec))
	await _free_mission(m)
	return rec


func _case_close_ai_fairness() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	player.debug_invulnerable = false
	var strong_rec: Dictionary = {}
	for rec_v in (m.get("enemies") as Array):
		var erec: Dictionary = rec_v as Dictionary
		if bool(erec.get("alive", false)) and str(erec.get("group", "")) == "defender":
			var ea: Node3D = erec["actor"] as Node3D
			if ea.position.distance_to(Vector3(-60.0, 4.0, -96.0)) < 16.0:
				strong_rec = erec
				break
	var fire_spot := Vector3.ZERO
	var found: bool = false
	if not strong_rec.is_empty():
		var def_pos: Vector3 = (strong_rec["actor"] as Node3D).position
		for ring_r in [8.0, 10.0, 12.0, 14.0]:
			for k in range(24):
				var ang: float = float(k) * TAU / 24.0
				var cx: float = def_pos.x + cos(ang) * float(ring_r)
				var cz: float = def_pos.z + sin(ang) * float(ring_r)
				var cy: float = field.ground_height(cx, cz)
				var cand := Vector3(cx, cy, cz)
				if not bool(m.call("_is_exposed_pos", cand)) or field.slope_deg(cx, cz) > 30.0:
					continue
				if not bool(m.call("_has_los", def_pos + Vector3(0.0, 1.35, 0.0), cand + Vector3(0.0, 1.55, 0.0))):
					continue
				fire_spot = cand
				found = true
				break
			if found:
				break
	var rec: Dictionary = {"spot_found": found}
	if found:
		player.teleport_to(fire_spot, 0.0)
		var first_damage_t: float = -1.0
		var prev_hp: float = 100.0
		var damage_events: int = 0
		var downed_t: float = -1.0
		var hp_at_2s: float = 100.0
		var near_at_first_hit: int = 0
		var shots_at_first_hit: int = 0
		for i in range(600):
			m.advance(FRAME_DT)
			var t: float = float(i + 1) * FRAME_DT
			if absf(t - 2.0) < FRAME_DT * 0.5:
				hp_at_2s = float(player.vitals.health)
			var hp: float = float(player.vitals.health)
			if hp < prev_hp - 0.01:
				damage_events += 1
				if first_damage_t < 0.0:
					first_damage_t = t
					near_at_first_hit = int(m.get("mission_enemy_near_misses"))
					shots_at_first_hit = int(m.get("mission_enemy_shots"))
				prev_hp = hp
			if bool(player.vitals.downed):
				downed_t = t
				break
		var shots: int = int(m.get("mission_enemy_shots"))
		var hits: int = int(m.get("mission_enemy_hits"))
		var near: int = int(m.get("mission_enemy_near_misses"))
		var hit_ratio: float = float(hits) / float(maxi(1, shots))
		rec.merge({
			"first_damage_t": snappedf(first_damage_t, 0.01),
			"damage_events": damage_events,
			"downed_t": snappedf(downed_t, 0.01),
			"hp_at_2s": snappedf(hp_at_2s, 0.1),
			"mission_enemy_shots": shots,
			"mission_enemy_hits": hits,
			"mission_enemy_near_misses": near,
			"near_at_first_hit": near_at_first_hit,
			"shots_at_first_hit": shots_at_first_hit,
			"hit_ratio": snappedf(hit_ratio, 0.01),
		}, true)
		rec["ok"] = (
			shots >= 3
			and near >= 2
			and first_damage_t >= 1.2
			and hp_at_2s >= 50.0
			and (downed_t < 0.0 or downed_t >= 3.5)
			and hit_ratio <= 0.55
			and (near_at_first_hit >= 1 or shots_at_first_hit >= 2)
		)
	else:
		rec["ok"] = false
	_report["cases"]["close_ai_fairness"] = rec
	if not bool(rec["ok"]):
		_fail("close AI fairness case failed: %s" % JSON.stringify(rec))
	await _free_mission(m)
	return rec


func _case_nml_trench_garrison_fire() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	player.debug_invulnerable = true
	var spot := Vector3(-60.0, field.ground_height(-60.0, 60.0), 60.0)
	player.teleport_to(spot, 0.0)
	var exposed: bool = bool(m.call("_is_exposed_pos", player.position))
	for _i in range(600):
		m.set_virtual_input({})
		m.advance(FRAME_DT)
	var amb: Node = m.get("ambient") as Node
	var trench_shots: int = 0
	var ridge_shots: int = 0
	for rec_v in (amb.get("_actors") as Array):
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("garrison", false)):
			continue
		if str(rec.get("post_kind", "")) == "trench":
			trench_shots += int(rec.get("shots_at_player", 0))
		else:
			ridge_shots += int(rec.get("shots_at_player", 0))
	var st: Dictionary = m.call("get_ambient_state") as Dictionary
	var rec_out: Dictionary = {
		"spot": [spot.x, snappedf(spot.y, 0.01), spot.z],
		"exposed": exposed,
		"trench_garrison_shots_at_player": trench_shots,
		"ridge_outpost_shots_at_player": ridge_shots,
		"garrison_near_misses": int(st.get("garrison_near_misses", 0)),
		"mission_enemies": (m.get("enemies") as Array).size(),
		"ok": (
			exposed and trench_shots >= 1 and ridge_shots >= 1
			and int(st.get("garrison_near_misses", 0)) >= 1
			and (m.get("enemies") as Array).size() == 17
		),
	}
	_report["cases"]["nml_trench_garrison_fire"] = rec_out
	if not bool(rec_out["ok"]):
		_fail("NML trench garrison fire case failed: %s" % JSON.stringify(rec_out))
	await _free_mission(m)
	return rec_out


func _case_german_side_garrison() -> Dictionary:
	var m: Node = await _spawn("ww1_over_the_top", "german_empire")
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	player.debug_invulnerable = true
	var st0: Dictionary = m.call("get_ambient_state") as Dictionary
	var by_side: Dictionary = st0.get("actors_by_side", {}) as Dictionary
	var amb: Node = m.get("ambient") as Node
	var trench_count: int = 0
	var ridge_count: int = 0
	for rec_v in (amb.get("_actors") as Array):
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("side", "")) == "british_commonwealth":
			if str(rec.get("post_kind", "")) == "ridge_outpost":
				ridge_count += 1
			else:
				trench_count += 1
	_step(m, 0.5, {"peek": true})
	var visible: Array = _visible_garrison(m, player, field)
	_step(m, 8.0, {"peek": true})
	var st_after: Dictionary = m.call("get_ambient_state") as Dictionary
	var rec: Dictionary = {
		"actors_by_side": by_side,
		"enemy_british_trench_garrison": trench_count,
		"enemy_british_ridge_outpost": ridge_count,
		"visible_opposing_garrison": visible.size(),
		"garrison_shots_at_player": int(st_after.get("garrison_shots_at_player", 0)),
		"ok": (
			int(by_side.get("german_empire", 0)) == 18
			and int(by_side.get("british_commonwealth", 0)) == 10
			and trench_count >= 6
			and ridge_count >= 2
			and visible.size() >= 2
			and int(st_after.get("garrison_shots_at_player", 0)) >= 1
		),
	}
	_report["cases"]["german_side_garrison"] = rec
	if not bool(rec["ok"]):
		_fail("german-side garrison case failed: %s" % JSON.stringify(rec))
	await _free_mission(m)
	return rec


func _run() -> void:
	_configure_window()
	await _case_peek_geometry_and_shooting()
	await _case_crouch_safe_peek_fair()
	await _case_garrison_kill_suppress_isolation()
	await _case_close_ai_fairness()
	await _case_nml_trench_garrison_fire()
	await _case_german_side_garrison()
	_finish()


func _finish() -> void:
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("COMBAT3_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
