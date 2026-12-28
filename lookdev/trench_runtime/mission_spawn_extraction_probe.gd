extends SceneTree

## Deterministic probe for playtest-3 safe rear spawn + travel to the front +
## extraction/relief point + more rear friendly NPCs:
## - spawn = side rear_staging anchor (>=25 m behind own front), out of enemy
##   aggro and taking no damage while idle;
## - mission objectives across No Man's Land require travel (15-40 s walk from
##   rear staging to own front line);
## - relief phase alone does not finish: reaching the extraction zone completes;
## - friendly rear NPC roles cluster around spawn/rear/support and the ambient
##   layer stays cosmetic.
## Optional Forward+ screenshots via --shots=<dir>.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_spawn_extraction_probe.gd -- --out=<json>
##   godot --path . --script res://lookdev/trench_runtime/mission_spawn_extraction_probe.gd -- --out=<json> --shots=<dir> --width=1920 --height=1080

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const WALK_SPEED := 2.4
const SPRINT_SPEED := 4.2
const CASES := [
	["ww1_over_the_top", "british_commonwealth"],
	["ww1_over_the_top", "german_empire"],
	["ww1_stand_to", "british_commonwealth"],
	["ww1_stand_to", "german_empire"],
]

var _args: Dictionary = {}
var _out_path: String = ""
var _shots_dir: String = ""
var _width: int = 1920
var _height: int = 1080
var _report: Dictionary = {"schema": "janus-ww1-spawn-extraction-probe-v1", "ok": true, "errors": [], "cases": [], "shots": []}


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
	print("SPAWN_EXTRACTION_PROBE_ERROR %s" % msg)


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


func _drive_state_to_relief(m: Node) -> bool:
	var state: RefCounted = m.get("state") as RefCounted
	var kind: String = str(m.get("mission_kind"))
	if kind == "assault":
		state.call("step", 50.0)
		state.call("step", float(state.call("barrage_lift_time_seconds")) + 0.05)
		for obj_v in (state.get("objectives") as Array):
			var obj: Dictionary = obj_v as Dictionary
			if str(obj["kind"]) == "bomb_dugout":
				state.call("begin_dugout_charge", str(obj["target_id"]))
				state.call("step", 3.05)
				state.call("step", 3.05)
			else:
				var res: Dictionary = state.call("begin_node_action", str(obj["target_id"]))
				if bool(res.get("ok", false)):
					state.call("step", float(res.get("duration", 0.0)) + 0.05)
		state.call("step", 0.0)
	else:
		state.call("step", 60.0)
		state.call("step", 180.0)
		state.call("step", 90.0)
	var guard: int = 0
	while str(state.call("phase")) != "relief" and guard < 60 and not bool(state.call("is_finished")):
		state.call("step", 20.0)
		guard += 1
	return str(state.call("phase")) == "relief"


func _case_spawn_extract(m: Node, mission_id: String, side: String) -> void:
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var state: RefCounted = m.get("state") as RefCounted
	var rec: Dictionary = {"mission": mission_id, "side": side}
	player.set("debug_invulnerable", false)
	var spawn_pos: Vector3 = player.position
	var own_front_anchor_id: String = "british_front_line" if side == "british_commonwealth" else "german_front_line"
	var anchors: Dictionary = m.get("anchors") as Dictionary
	var front_aw: Array = (anchors[own_front_anchor_id] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
	var front_2d: Vector2 = Vector2(float(front_aw[0]), float(front_aw[2]))
	var spawn_dist_front: float = Vector2(spawn_pos.x - front_2d.x, spawn_pos.z - front_2d.y).length()
	rec["spawn_pos"] = [snappedf(spawn_pos.x, 0.01), snappedf(spawn_pos.y, 0.01), snappedf(spawn_pos.z, 0.01)]
	rec["spawn_to_front_m"] = snappedf(spawn_dist_front, 0.01)
	rec["walk_to_front_s"] = snappedf(spawn_dist_front / WALK_SPEED, 0.1)
	rec["sprint_to_front_s"] = snappedf(spawn_dist_front / SPRINT_SPEED, 0.1)
	# Nearest objective distance.
	var nearest_obj: float = 9999.0
	for entry_v in (m.get("_objectives_cache") as Array):
		var entry: Dictionary = entry_v as Dictionary
		var ep: Vector3 = entry["pos_world"] as Vector3
		nearest_obj = minf(nearest_obj, Vector2(ep.x - spawn_pos.x, ep.z - spawn_pos.z).length())
	rec["nearest_objective_m"] = snappedf(nearest_obj, 0.01)
	# Ambient rear friendly NPCs around spawn.
	var amb_state: Dictionary = m.call("get_ambient_state") as Dictionary
	var near_spawn: int = 0
	var near_roles: Dictionary = {}
	var amb_node: Node = m.get("ambient") as Node
	if amb_node != null:
		for rec_v in (amb_node.get("_actors") as Array):
			var ar: Dictionary = rec_v as Dictionary
			if str(ar.get("side", "")) != side:
				continue
			var apos: Vector3 = ar.get("pos", Vector3.ZERO) as Vector3
			if Vector2(apos.x - spawn_pos.x, apos.z - spawn_pos.z).length() <= 22.0:
				near_spawn += 1
				var rk: String = str(ar.get("role", "skirmisher"))
				near_roles[rk] = int(near_roles.get(rk, 0)) + 1
	rec["ambient_rear_actors_within_22m"] = near_spawn
	rec["ambient_rear_roles_near_spawn"] = near_roles
	rec["ambient_rear_safe_total"] = int(amb_state.get("rear_safe_actors", 0))
	rec["ambient_actor_count"] = int(amb_state.get("actor_count", 0))
	# Spawn safety: idle 8 s in prep; no damage, no aggro, no projectiles near.
	var health_before: float = float(player.vitals.health)
	for i in range(480):
		m.call("advance", FRAME_DT)
	rec["health_after_idle_8s"] = snappedf(float(player.vitals.health), 0.1)
	var any_alert: bool = false
	var min_enemy_dist: float = 9999.0
	for rec_e in (m.get("enemies") as Array):
		var er: Dictionary = rec_e as Dictionary
		if bool(er.get("alive", false)):
			any_alert = any_alert or bool(er.get("alert", false))
			min_enemy_dist = minf(min_enemy_dist, float(er.get("dist_to_player", 9999.0)))
	rec["mission_enemies_alerted_at_spawn"] = any_alert
	rec["nearest_mission_enemy_m"] = snappedf(min_enemy_dist, 0.1)
	var active_threat: int = 0
	for p_v in (m.call("get_projectiles") as Array):
		var p: Dictionary = p_v as Dictionary
		if bool(p.get("active", false)) and str(p.get("kind", "")) == "enemy":
			active_threat += 1
	rec["active_enemy_projectiles_at_spawn"] = active_threat
	# Travel smoke: hold forward 5 s, confirm movement from spawn along trench.
	var move_start: Vector3 = player.position
	m.call("set_virtual_input", {"move": Vector2(0.0, 1.0)})
	for i in range(300):
		m.call("advance", FRAME_DT)
	m.call("set_virtual_input", {})
	var moved: float = Vector2(player.position.x - move_start.x, player.position.z - move_start.z).length()
	rec["forward_5s_travel_m"] = snappedf(moved, 0.01)
	# Step into the extraction zone before relief: must NOT finish.
	var ex_state: Dictionary = m.call("get_extraction_state") as Dictionary
	var ex_pos: Vector3 = ex_state["pos"] as Vector3
	player.call("teleport_to", ex_pos, 0.0)
	for i in range(5):
		m.call("advance", FRAME_DT)
	rec["not_finished_before_relief_at_extraction"] = not bool(m.get("mission_finished"))
	# Drive to relief with the player away from extraction first.
	var away_pos: Vector3 = spawn_pos + Vector3(0.0, 0.0, -12.0)
	player.call("teleport_to", Vector3(away_pos.x, field.ground_height(away_pos.x, away_pos.z), away_pos.z), 0.0)
	var relief_ok: bool = _drive_state_to_relief(m)
	rec["reached_relief"] = relief_ok
	for i in range(30):
		m.call("advance", FRAME_DT)
	rec["phase_in_relief"] = str(state.call("phase"))
	rec["not_finished_before_extraction"] = not bool(m.get("mission_finished"))
	rec["extraction_ready"] = bool(state.call("extraction_ready"))
	var guide_before: Dictionary = m.call("_compute_guidance") as Dictionary
	rec["relief_headline"] = str(guide_before.get("headline", ""))
	rec["relief_sub"] = str(guide_before.get("sub", ""))
	# Teleport into extraction zone -> mission finishes with relief_handover.
	player.call("teleport_to", ex_pos, 0.0)
	var steps: int = 0
	while steps < 5 and not bool(m.get("mission_finished")):
		m.call("advance", FRAME_DT)
		steps += 1
	rec["extraction_trigger_steps"] = steps
	rec["finished_at_extraction"] = bool(m.get("mission_finished"))
	var result: Dictionary = m.get("result") as Dictionary
	rec["outcome"] = str(result.get("outcome", ""))
	rec["reason"] = str(result.get("reason", ""))
	rec["elapsed_s"] = snappedf(float(result.get("elapsed_s", 0.0)), 0.1)
	var ok: bool = (
		float(rec["spawn_to_front_m"]) >= 30.0
		and float(rec["walk_to_front_s"]) >= 12.0 and float(rec["walk_to_front_s"]) <= 40.0
		and float(rec["sprint_to_front_s"]) <= 15.0
		and float(rec["nearest_objective_m"]) >= (120.0 if mission_id == "ww1_over_the_top" else 30.0)
		and int(rec["ambient_actor_count"]) == 28
		and int(rec["ambient_rear_safe_total"]) >= 10
		and int(rec["ambient_rear_actors_within_22m"]) >= 5
		and near_roles.size() >= 4
		and float(rec["health_after_idle_8s"]) == health_before
		and not any_alert
		and float(rec["nearest_mission_enemy_m"]) >= 120.0
		and active_threat == 0
		and float(rec["forward_5s_travel_m"]) >= 4.0
		and bool(rec["not_finished_before_relief_at_extraction"])
		and relief_ok
		and str(rec["phase_in_relief"]) == "relief"
		and bool(rec["not_finished_before_extraction"])
		and bool(rec["extraction_ready"])
		and str(rec["relief_headline"]) == "REACH THE EXTRACTION POINT"
		and (str(rec["relief_sub"]).contains("WITHDRAW") or str(rec["relief_sub"]).contains("EXTRACTION"))
		and int(rec["extraction_trigger_steps"]) <= 2
		and bool(rec["finished_at_extraction"])
		and str(rec["outcome"]) == "victory"
		and str(rec["reason"]) == "relief_handover"
	)
	rec["ok"] = ok
	if not ok:
		_fail("%s/%s failed: %s" % [mission_id, side, JSON.stringify(rec)])
	(_report["cases"] as Array).append(rec)
	print("SPAWN_EXTRACT_CASE %s/%s ok=%s spawn_front=%.1f walk=%.1fs nearest_obj=%.1f rear_npcs_near=%d roles=%s extract_steps=%d" % [
		mission_id, side, str(ok), float(rec["spawn_to_front_m"]), float(rec["walk_to_front_s"]),
		float(rec["nearest_objective_m"]), near_spawn, str(near_roles), int(rec["extraction_trigger_steps"]),
	])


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
	print("SPAWN_EXTRACT_SHOT %s err=%d" % [out_path, err])


func _run_visual() -> void:
	if _shots_dir == "":
		return
	_configure_window()
	var m: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	var player: Node = m.get("player") as Node
	var state: RefCounted = m.get("state") as RefCounted
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var hud: Node = m.get("hud") as Node
	player.set("debug_invulnerable", true)
	# 1) Rear spawn / staging with friendly NPCs.
	m.call("advance", FRAME_DT)
	await _capture("spawn_rear_staging_british")
	# 2) Support trench / approach toward the front.
	var anchors: Dictionary = m.get("anchors") as Dictionary
	var support: Array = (anchors["british_support_trench"] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
	var sx: float = float(support[0])
	var sz: float = float(support[2])
	player.call("teleport_to", Vector3(sx, field.ground_height(sx, sz), sz), 0.0)
	m.call("advance", FRAME_DT)
	await _capture("approach_support_trench")
	# 3) Relief extraction guidance outside and inside the extraction zone.
	var ex_state: Dictionary = m.call("get_extraction_state") as Dictionary
	var ex_pos: Vector3 = ex_state["pos"] as Vector3
	var outside: Vector3 = Vector3(ex_pos.x + 14.0, 0.0, ex_pos.z + 8.0)
	player.call("teleport_to", Vector3(outside.x, field.ground_height(outside.x, outside.z), outside.z), 0.0)
	_drive_state_to_relief(m)
	player.call("look_at_world_point", ex_pos + Vector3(0.0, 1.2, 0.0))
	state.call("step", 0.0)
	m.call("_refresh_hud")
	m.call("_update_waypoints", 0.0)
	await _capture("extraction_guidance_outside")
	player.call("teleport_to", ex_pos, 0.0)
	m.call("_refresh_hud")
	m.call("_update_waypoints", 0.0)
	await _capture("extraction_inside_area")
	await _free(m)
	# German side spawn view.
	var mg: Node = await _spawn("ww1_over_the_top", "german_empire")
	(mg.get("player") as Node).set("debug_invulnerable", true)
	mg.call("advance", FRAME_DT)
	await _capture("spawn_rear_staging_german")
	await _free(mg)


func _run() -> void:
	for case_v in CASES:
		var c: Array = case_v as Array
		var m: Node = await _spawn(str(c[0]), str(c[1]))
		await _case_spawn_extract(m, str(c[0]), str(c[1]))
		await _free(m)
	await _run_visual()
	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("SPAWN_EXTRACTION_PROBE_DONE ok=%s errors=%d" % [str(_report["ok"]), (_report["errors"] as Array).size()])
	quit(0 if bool(_report["ok"]) else 1)
