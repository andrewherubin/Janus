extends SceneTree

## Headless soak probe: sustained assault combat + defense counterattack wave
## simulation through the real mission scene, tracking update time, node/FX/
## enemy bounds, grounding, arena bounds and stuck states. Writes a JSON report.
## Usage:
##   godot --headless --path . --script res://lookdev/trench_runtime/mission_soak_probe.gd -- --out=<json> --seconds=60

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0

var _out_path: String = ""
var _seconds: float = 60.0
var _report: Dictionary = {"ok": true, "errors": [], "assault": {}, "defense": {}}


func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--out="):
			_out_path = s.substr(6)
		elif s.begins_with("--seconds="):
			_seconds = float(s.substr(10))
	_run.call_deferred()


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
		_push_err("load failed %s/%s" % [mission_id, side])
		return m
	await m.preload_all_enemy_templates()
	var player: Node = m.get("player") as Node
	player.debug_invulnerable = true
	return m


func _push_err(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)


func _kill_group(m: Node, group: String) -> void:
	var enemies: Array = m.get("enemies") as Array
	for rec_v in enemies.duplicate():
		var rec: Dictionary = rec_v as Dictionary
		if bool(rec.get("alive", false)) and str(rec.get("group", "")) == group:
			var actor: Node3D = rec.get("actor", null) as Node3D
			var hp: Vector3 = actor.position + Vector3(0.0, 1.0, 0.0) if actor != null and is_instance_valid(actor) else Vector3.ZERO
			m.call("_damage_enemy", rec, 999.0, "torso", hp)


func _advance_clearing_probes(m: Node, seconds: float) -> void:
	var n: int = int(round(seconds / 0.1))
	for i in range(n):
		m.advance(0.1)
		_kill_group(m, "probe")


func _teleport(m: Node, x: float, z: float, look: Vector3) -> void:
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var player: Node = m.get("player") as Node
	player.teleport_to(Vector3(x, field.ground_height(x, z), z), 0.0)
	player.look_at_world_point(look)
	player.step(0.0, {})


func _stand_support(m: Node, field: WW1TerrainField, pos: Vector3) -> float:
	var support: float = field.ground_height(pos.x, pos.z)
	var cols: WW1KitColliders = m.get("kit_colliders") as WW1KitColliders
	if cols != null:
		var kit_top: float = float(cols.call("support_height", pos.x, pos.z, pos.y + 0.55, 0.24))
		if kit_top > support:
			support = kit_top
	return support


func _run_soak(m: Node, label: String, frames: int, fire_period: int) -> Dictionary:
	var player: Node = m.get("player") as Node
	var fx: Node = m.get("fx") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var samples: Array[float] = []
	var max_alive: int = 0
	var max_fx_total: int = 0
	var max_nodes: int = 0
	var max_ground_err: float = 0.0
	var out_of_bounds: int = 0
	var non_finite: int = 0
	var shots_start: int = int(player.shots_fired_total)
	var kills_start: int = int(m.get("kills"))
	var pool_overflow: int = 0
	var t0_usec: int = Time.get_ticks_usec()
	for i in range(frames):
		var input: Dictionary = {"ads": true}
		if i % fire_period == fire_period - 1:
			input["fire"] = true
		if int(player.last_snapshot.get("rounds", 1)) <= 0:
			input["reload"] = true
		if int(player.reserve_ammo) < 5:
			player.reserve_ammo = 40
		m.set_virtual_input(input)
		var s_usec: int = Time.get_ticks_usec()
		m.advance(FRAME_DT)
		samples.append(float(Time.get_ticks_usec() - s_usec) / 1000.0)
		var alive: int = int(m.call("_active_enemy_count"))
		max_alive = maxi(max_alive, alive)
		if alive > 24:
			pool_overflow += 1
		var fxc: Dictionary = fx.call("active_counts")
		max_fx_total = maxi(max_fx_total, int(fxc["tracers"]) + int(fxc["flashes"]) + int(fxc["puffs"]))
		max_nodes = maxi(max_nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		var g_err: float = absf(player.position.y - _stand_support(m, field, player.position))
		max_ground_err = maxf(max_ground_err, g_err)
		if absf(player.position.x) > 128.0 or absf(player.position.z) > 160.0:
			out_of_bounds += 1
		for rec_v in (m.get("enemies") as Array):
			var rec: Dictionary = rec_v as Dictionary
			if not bool(rec.get("alive", false)):
				continue
			var actor: Node3D = rec.get("actor", null) as Node3D
			if actor == null or not is_instance_valid(actor):
				non_finite += 1
				continue
			var p: Vector3 = actor.position
			if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
				non_finite += 1
			if absf(p.x) > 140.0 or absf(p.z) > 172.0:
				out_of_bounds += 1
	var total_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	samples.sort()
	var sum_v: float = 0.0
	for v in samples:
		sum_v += v
	var avg: float = sum_v / float(maxi(1, samples.size()))
	var p50: float = samples[int(float(samples.size() - 1) * 0.5)]
	var p95: float = samples[int(float(samples.size() - 1) * 0.95)]
	var p99: float = samples[int(float(samples.size() - 1) * 0.99)]
	var vmax: float = samples[samples.size() - 1]
	var out: Dictionary = {
		"label": label,
		"frames": frames,
		"sim_seconds": snappedf(float(frames) * FRAME_DT, 0.1),
		"wall_ms": snappedf(total_ms, 0.1),
		"update_ms_avg": snappedf(avg, 0.001),
		"update_ms_p50": snappedf(p50, 0.001),
		"update_ms_p95": snappedf(p95, 0.001),
		"update_ms_p99": snappedf(p99, 0.001),
		"update_ms_max": snappedf(vmax, 0.001),
		"max_active_enemies": max_alive,
		"enemy_cap_violations": pool_overflow,
		"max_fx_active": max_fx_total,
		"max_active_nodes": max_nodes,
		"max_ground_error_m": snappedf(max_ground_err, 0.0001),
		"out_of_bounds_samples": out_of_bounds,
		"non_finite_or_missing_actors": non_finite,
		"shots_fired": int(player.shots_fired_total) - shots_start,
		"kills": int(m.get("kills")) - kills_start,
		"fx_spawned_total": int(fx.get("spawned_total")),
		"player_health": snappedf(float(player.vitals.health), 0.1),
		"debug_rounds_end": int(player.last_snapshot.get("rounds", -1)),
		"debug_reserve_end": int(player.reserve_ammo),
		"debug_state_end": str(player.last_snapshot.get("state", "")),
		"debug_reload_in_progress": bool(player.reload_in_progress),
		"debug_bolt_ready": bool(player.last_snapshot.get("bolt_ready", false)),
		"mission_finished": bool(m.get("mission_finished")),
		"phase": str((m.get("state") as RefCounted).call("phase")),
		"ok": max_alive <= 24 and pool_overflow == 0 and out_of_bounds == 0 and non_finite == 0 and max_ground_err < 0.05,
	}
	var min_shots: int = maxi(1, int(frames / 180))
	if int(out["shots_fired"]) < min_shots:
		out["ok"] = false
	if not bool(out["ok"]):
		_push_err("soak %s failed: %s" % [label, JSON.stringify(out)])
	return out


func _run() -> void:
	# Assault soak: sustained combat at the strongpoint approach.
	var m1: Node = await _spawn("ww1_over_the_top", "british_commonwealth")
	_teleport(m1, -47.0, -76.0, Vector3(-60.0, 4.7, -95.0))
	for i in range(90):
		m1.set_virtual_input({"ads": true})
		m1.advance(FRAME_DT)
	_report["assault"] = _run_soak(m1, "assault_strongpoint_combat", int(round(_seconds * 60.0)), 66)
	m1.queue_free()
	for i in range(4):
		await process_frame

	# Defense soak: hold the line through probes into the first counterattack wave.
	var m2: Node = await _spawn("ww1_stand_to", "british_commonwealth")
	_advance_clearing_probes(m2, 60.0)
	_advance_clearing_probes(m2, 180.0 + 90.0 + 15.2)
	_teleport(m2, 8.09, 88.62, Vector3(28.0, 4.4, 24.0))
	for i in range(60):
		m2.set_virtual_input({"ads": true})
		m2.advance(FRAME_DT)
	_report["defense"] = _run_soak(m2, "defense_counterattack_wave", int(round(_seconds * 60.0)), 66)
	m2.queue_free()
	for i in range(4):
		await process_frame

	if _out_path != "":
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("SOAK_PROBE_DONE ok=%s assault_us=%.3f/%.3f defense_us=%.3f/%.3f" % [
		str(_report["ok"]),
		float((_report["assault"] as Dictionary).get("update_ms_avg", -1.0)),
		float((_report["assault"] as Dictionary).get("update_ms_p95", -1.0)),
		float((_report["defense"] as Dictionary).get("update_ms_avg", -1.0)),
		float((_report["defense"] as Dictionary).get("update_ms_p95", -1.0)),
	])
	quit(0 if bool(_report["ok"]) else 1)
