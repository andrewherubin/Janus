extends RefCounted

## Feel Lab audio bridge: instantiates the production WW1AudioRuntime against
## the canonical manifest, attaches an AudioListener3D to the FP camera and
## maps action-timeline events to committed manifest events/layers. Headless
## (Dummy driver) safe: dispatch still resolves real CC0 streams from disk via
## the runtime fallback loader, records deterministic results and never requires
## audible output.

const RuntimeScript = preload("res://game/src/app/ww1_audio_runtime.gd")
const Rules = preload("res://game/src/rules/ww1_audio_rules.gd")

const SCHEMA := "janus-ww1-feel-audio-dispatch-v1"
const BOLT_HANDLE_EVENTS := ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"]

var host: Node
var camera: Camera3D
var runtime: Node
var listener: AudioListener3D
var initialized: bool = false
var init_error: String = ""
var preload_result: Dictionary = {}
var ledger: Array = []
var dispatch_seq: int = 0
var extra_seq: int = 0
var listener_updates: int = 0
var _last_clock_ms: int = 0


func setup(p_host: Node, p_camera: Camera3D) -> bool:
	host = p_host
	camera = p_camera
	if host == null or camera == null:
		init_error = "missing host or camera"
		return false
	runtime = RuntimeScript.new()
	runtime.name = "WW1AudioRuntime"
	runtime.auto_initialize = false
	host.add_child(runtime)
	initialized = bool(runtime.initialize(Rules.MANIFEST_PATH))
	if not initialized:
		init_error = str(runtime.initialize_error)
		return false
	# Apply the player's saved volume/mute settings so the WW1 runtime's default
	# bus levels (80/55/85/65/70) do not overwrite the sliders from Settings.
	if runtime.has_method("apply_settings"):
		var gs: Node = host.get_node_or_null("/root/GameState") if host.is_inside_tree() else null
		if gs != null and gs.has_method("runtime_settings"):
			runtime.call("apply_settings", gs.call("runtime_settings"))
	listener = AudioListener3D.new()
	listener.name = "FeelAudioListener"
	camera.add_child(listener)
	runtime.attach_listener(listener, true)
	preload_result = runtime.preload_assets()
	update_listener()
	return true


func quiesce() -> void:
	if runtime == null or not is_instance_valid(runtime):
		return
	runtime.stop_all_voices()
	runtime.clear_delayed_events()
	runtime.stop_detail_emitters()
	var pools: Array = []
	pools.append(runtime.get("_pool_2d"))
	pools.append(runtime.get("_pool_3d"))
	pools.append(runtime.get("_bed_players"))
	for pool in pools:
		if pool is Array:
			for player in (pool as Array):
				if player != null and is_instance_valid(player):
					if player is AudioStreamPlayer:
						(player as AudioStreamPlayer).stop()
						(player as AudioStreamPlayer).stream = null
					elif player is AudioStreamPlayer3D:
						(player as AudioStreamPlayer3D).stop()
						(player as AudioStreamPlayer3D).stream = null
	var cache: Variant = runtime.get("_stream_cache")
	if cache is Dictionary:
		(cache as Dictionary).clear()


func shutdown() -> void:
	if runtime != null and is_instance_valid(runtime):
		quiesce()
		if is_instance_valid(listener):
			listener.free()
		runtime.free()
	runtime = null
	listener = null
	initialized = false


func begin_sequence() -> void:
	ledger.clear()
	dispatch_seq = 0
	extra_seq = 0
	listener_updates = 0
	_last_clock_ms = 0
	if runtime != null and is_instance_valid(runtime):
		runtime.reset_stats()
		runtime.set_seed(0x57573141)
		runtime.clock_ms_override = 0
		runtime.stop_all_voices()
		runtime.clear_delayed_events()
		var last_map: Variant = runtime.get("_last_played_ms")
		if last_map is Dictionary:
			(last_map as Dictionary).clear()
	update_listener()


func reset() -> void:
	dispatch_seq = 0
	extra_seq = 0
	_last_clock_ms = 0
	if runtime != null and is_instance_valid(runtime):
		runtime.set_seed(0x57573141)
		runtime.clock_ms_override = 0
		runtime.stop_all_voices()
		runtime.clear_delayed_events()
		var last_map: Variant = runtime.get("_last_played_ms")
		if last_map is Dictionary:
			(last_map as Dictionary).clear()
	update_listener()


func listener_pose() -> Dictionary:
	if camera == null or not is_instance_valid(camera):
		return {"position": Vector3.ZERO, "basis": Basis.IDENTITY}
	if camera.is_inside_tree():
		return {"position": camera.global_transform.origin, "basis": camera.global_transform.basis.orthonormalized()}
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = camera
	while cur != null:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return {"position": xf.origin, "basis": xf.basis.orthonormalized()}


func sync_clock(timeline_clock: float) -> void:
	var ms: int = maxi(_last_clock_ms, int(round(timeline_clock * 1000.0)))
	_last_clock_ms = ms
	if runtime != null and is_instance_valid(runtime):
		runtime.clock_ms_override = ms


func update_listener() -> void:
	if runtime == null or not is_instance_valid(runtime):
		return
	var pose: Dictionary = listener_pose()
	runtime.update_listener(pose["position"] as Vector3, 0.0, pose["basis"] as Basis)
	listener_updates += 1


func _seed_for(weapon_id: String, t: float, seq: int, salt: int = 0) -> int:
	var h: int = abs(weapon_id.hash()) % 1000003
	var v: int = h + (seq + 1) * 7919 + int(round(t * 1000.0)) * 31 + salt * 101
	return abs(v) % 2147483647


func _mapping_for(ev: Dictionary, weapon_id: String) -> Array:
	var name: String = str(ev.get("event", ""))
	var smle: bool = weapon_id != "gewehr_98"
	var prefix: String = "smle" if smle else "gew98"
	var out: Array = []
	match name:
		"shot_fired":
			out.append({"event_id": "weapon.%s.fire" % prefix, "logical": true, "mechanical": false, "space": "3d", "gain_db": 0.0})
		"bolt_cycle_start", "bolt_unlock", "bolt_back", "bolt_forward", "bolt_lock", "bolt_open":
			out.append({"event_id": "weapon.%s.bolt.cycle" % prefix, "logical": false, "mechanical": false, "space": "3d", "gain_db": 0.0})
		"casing_eject":
			out.append({"event_id": "impact.metal", "logical": false, "mechanical": false, "space": "2d", "gain_db": -12.0})
		"dry_click":
			out.append({"event_id": "weapon.%s.dry_fire" % prefix, "logical": false, "mechanical": false, "space": "3d", "gain_db": -2.0})
		"mag_release":
			out.append({"event_id": "gear.rattle.sprint", "logical": false, "mechanical": false, "space": "2d", "gain_db": -6.0})
		"mag_drop":
			out.append({"event_id": "impact.mud", "logical": false, "mechanical": false, "space": "2d", "gain_db": -10.0})
		"mag_fetch":
			out.append({"event_id": "gear.leather.creak", "logical": false, "mechanical": false, "space": "2d", "gain_db": -6.0})
		"mag_insert":
			out.append({"event_id": "weapon.smle.clip.insert", "logical": false, "mechanical": false, "space": "3d", "gain_db": -2.0})
		"mag_seated":
			out.append({"event_id": "weapon.smle.clip.insert", "logical": false, "mechanical": false, "space": "3d", "gain_db": -2.0})
		"clip_guide":
			out.append({"event_id": "gear.leather.creak", "logical": false, "mechanical": false, "space": "2d", "gain_db": -6.0})
		"clip_insert":
			out.append({"event_id": "weapon.gew98.clip.insert", "logical": false, "mechanical": false, "space": "3d", "gain_db": -2.0})
		"round_push":
			out.append({"event_id": "weapon.mg.handling.feed", "logical": false, "mechanical": false, "space": "3d", "gain_db": -6.0})
		"clip_eject":
			out.append({"event_id": "gear.rattle.sprint", "logical": false, "mechanical": false, "space": "2d", "gain_db": -7.0})
		"reload_start", "reload_ready", "reload_cancelled", "reload_queued":
			out.append({"event_id": "gear.leather.creak", "logical": false, "mechanical": false, "space": "2d", "gain_db": -7.0})
		"ads_raise_start", "ads_lower_start", "sprint_enter_start", "sprint_exit_start", "grenade_start":
			out.append({"event_id": "gear.leather.creak", "logical": false, "mechanical": false, "space": "2d", "gain_db": -8.0})
		"sprint_entered":
			out.append({"event_id": "gear.rattle.sprint", "logical": false, "mechanical": false, "space": "2d", "gain_db": -8.0})
		"bayonet_start":
			out.append({"event_id": "melee.bayonet.swish", "logical": false, "mechanical": false, "space": "2d", "gain_db": -3.0})
		"bayonet_hit_open":
			out.append({"event_id": "melee.bayonet.stab", "logical": false, "mechanical": false, "space": "2d", "gain_db": -4.0})
		"grenade_pin_pull":
			out.append({"event_id": "melee.scabbard.rattle", "logical": false, "mechanical": false, "space": "2d", "gain_db": -5.0})
		"grenade_release":
			out.append({"event_id": "gear.rattle.sprint", "logical": false, "mechanical": false, "space": "2d", "gain_db": -8.0})
		"trigger_pull":
			# Trigger take-up is represented by the fire shot / dry click; no separate clip exists.
			pass
		_:
			pass
	return out


func _play_one(mapping: Dictionary, weapon_id: String, world_pos: Vector3, t: float, now_ms: int) -> Dictionary:
	var event_id: String = str(mapping.get("event_id", ""))
	var opts: Dictionary = {
		"seed": _seed_for(weapon_id, t, dispatch_seq, 0),
		"now_ms": now_ms,
		"gain_db": float(mapping.get("gain_db", 0.0)),
		"mechanical": bool(mapping.get("mechanical", false)),
	}
	var result: Dictionary
	if str(mapping.get("space", "3d")) == "2d":
		result = runtime.play_event(event_id, opts)
	else:
		result = runtime.play_at(event_id, world_pos, opts)
	var layers_out: Array = []
	if result.has("layers"):
		for item in result.get("layers", []):
			layers_out.append(_compact_result(item as Dictionary))
	else:
		layers_out.append(_compact_result(result))
	return {
		"event_id": event_id,
		"requested_kind": "logical" if bool(mapping.get("logical", false)) else "direct",
		"mechanical": bool(mapping.get("mechanical", false)),
		"played": bool(result.get("played", false)),
		"reason": str(result.get("reason", "")),
		"layers": layers_out,
	}


func _compact_result(r: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"event_id": str(r.get("event_id", "")),
		"played": bool(r.get("played", false)),
		"mode": str(r.get("mode", "")),
	}
	for key in ["reason", "variant", "bus", "pitch_scale", "volume_db", "tier", "score"]:
		if r.has(key):
			var v: Variant = r.get(key)
			if typeof(v) == TYPE_FLOAT:
				out[key] = snappedf(float(v), 0.0001)
			else:
				out[key] = v
	return out


func _all_layer_ids(layers: Array) -> Array:
	var ids: Array = []
	for l in layers:
		ids.append(str((l as Dictionary).get("event_id", "")))
	return ids


func _append_record(record: Dictionary) -> void:
	ledger.append(record)


func dispatch_timeline_event(ev: Dictionary, weapon_id: String, muzzle_world: Vector3, timeline_clock: float) -> Dictionary:
	var name: String = str(ev.get("event", ""))
	var t: float = float(ev.get("t", timeline_clock))
	var cue: String = str(ev.get("audio", ""))
	var base: Dictionary = {
		"schema": SCHEMA,
		"kind": "timeline",
		"timeline_event": name,
		"cue": cue,
		"t": snappedf(t, 0.0001),
		"clock": snappedf(timeline_clock, 0.0001),
		"weapon": weapon_id,
		"audio_available": initialized,
		"mappings": [],
	}
	if not initialized or runtime == null or not is_instance_valid(runtime):
		base["played"] = false
		base["reason"] = "audio_unavailable"
		_append_record(base)
		return base
	var now_ms: int = int(round(timeline_clock * 1000.0))
	_last_clock_ms = maxi(_last_clock_ms, now_ms)
	runtime.clock_ms_override = _last_clock_ms
	dispatch_seq += 1
	var mappings: Array = _mapping_for(ev, weapon_id)
	var any_played: bool = false
	var map_results: Array = []
	for mapping in mappings:
		var res: Dictionary = _play_one(mapping as Dictionary, weapon_id, muzzle_world, t, now_ms)
		map_results.append(res)
		if bool(res.get("played", false)):
			any_played = true
	base["mappings"] = map_results
	base["played"] = any_played
	base["reason"] = "" if (any_played or mappings.is_empty()) else "not_played"
	_append_record(base)
	return base


func dispatch_landing(impact_speed: float, weapon_id: String, foot_pos: Vector3, timeline_clock: float) -> Dictionary:
	var record: Dictionary = {
		"schema": SCHEMA,
		"kind": "landing",
		"timeline_event": "landing",
		"cue": "landing_impact",
		"t": snappedf(timeline_clock, 0.0001),
		"weapon": weapon_id,
		"impact_speed_m_s": snappedf(impact_speed, 0.001),
		"audio_available": initialized,
		"mappings": [],
	}
	if not initialized or runtime == null or not is_instance_valid(runtime):
		record["played"] = false
		record["reason"] = "audio_unavailable"
		_append_record(record)
		return record
	var now_ms: int = int(round(timeline_clock * 1000.0))
	runtime.clock_ms_override = now_ms
	extra_seq += 1
	var gain: float = clampf(-12.0 + impact_speed * 0.2, -16.0, -7.0)
	var res_mud: Dictionary = _play_one({"event_id": "impact.mud", "space": "2d", "gain_db": gain}, weapon_id, foot_pos, timeline_clock, now_ms)
	var res_gear: Dictionary = _play_one({"event_id": "gear.rattle.sprint", "space": "2d", "gain_db": -8.0}, weapon_id, foot_pos, timeline_clock + 0.001, now_ms)
	record["mappings"] = [res_mud, res_gear]
	record["played"] = bool(res_mud.get("played", false)) or bool(res_gear.get("played", false))
	record["reason"] = ""
	_append_record(record)
	return record


func dispatch_footstep(surface: String, foot_pos: Vector3, weapon_id: String, timeline_clock: float, speed: float = 2.4) -> Dictionary:
	var record: Dictionary = {
		"schema": SCHEMA,
		"kind": "footstep",
		"timeline_event": "footstep",
		"cue": "footstep_%s" % surface,
		"t": snappedf(timeline_clock, 0.0001),
		"weapon": weapon_id,
		"surface": surface,
		"speed_m_s": snappedf(speed, 0.001),
		"audio_available": initialized,
		"mappings": [],
	}
	if not initialized or runtime == null or not is_instance_valid(runtime):
		record["played"] = false
		record["reason"] = "audio_unavailable"
		_append_record(record)
		return record
	var now_ms: int = int(round(timeline_clock * 1000.0))
	runtime.clock_ms_override = now_ms
	extra_seq += 1
	var opts: Dictionary = {
		"seed": _seed_for(weapon_id, timeline_clock, extra_seq, 3),
		"now_ms": now_ms,
		"gain_db": clampf(-7.0 + speed * 0.35, -9.0, -5.0),
	}
	var result: Dictionary = runtime.play_footstep(surface, foot_pos, opts)
	var layers_out: Array = []
	layers_out.append(_compact_result(result))
	var map_res: Dictionary = {
		"event_id": "footstep.%s.walk" % str(result.get("surface", surface)),
		"requested_kind": "direct",
		"mechanical": false,
		"played": bool(result.get("played", false)),
		"reason": str(result.get("reason", "")),
		"layers": layers_out,
	}
	record["mappings"] = [map_res]
	record["played"] = bool(result.get("played", false))
	record["reason"] = "" if bool(result.get("played", false)) else str(result.get("reason", ""))
	_append_record(record)
	return record


func ledger_counts() -> Dictionary:
	var counts: Dictionary = {
		"records": ledger.size(),
		"timeline_records": 0,
		"landing_records": 0,
		"footstep_records": 0,
		"played_records": 0,
		"mapped_events": 0,
		"played_layers": 0,
		"events_by_id": {},
	}
	for item in ledger:
		var rec: Dictionary = item as Dictionary
		var kind: String = str(rec.get("kind", ""))
		if kind == "timeline":
			counts["timeline_records"] = int(counts["timeline_records"]) + 1
		elif kind == "landing":
			counts["landing_records"] = int(counts["landing_records"]) + 1
		elif kind == "footstep":
			counts["footstep_records"] = int(counts["footstep_records"]) + 1
		if bool(rec.get("played", false)):
			counts["played_records"] = int(counts["played_records"]) + 1
		for m in rec.get("mappings", []):
			var md: Dictionary = m as Dictionary
			counts["mapped_events"] = int(counts["mapped_events"]) + 1
			var eid: String = str(md.get("event_id", ""))
			var ev_map: Dictionary = counts["events_by_id"] as Dictionary
			ev_map[eid] = int(ev_map.get(eid, 0)) + 1
			for l in md.get("layers", []):
				if bool((l as Dictionary).get("played", false)):
					counts["played_layers"] = int(counts["played_layers"]) + 1
	return counts


func snapshot() -> Dictionary:
	var out: Dictionary = {
		"initialized": initialized,
		"init_error": init_error,
		"manifest_path": Rules.MANIFEST_PATH,
		"preload": preload_result.duplicate(true),
		"listener_attached": runtime != null and is_instance_valid(runtime) and listener != null and is_instance_valid(listener),
		"listener_updates": listener_updates,
		"ledger_counts": ledger_counts(),
		"bus_errors": [],
		"manifest_errors": [],
		"limiter": {},
		"peak": {},
		"stats": {},
		"missing_assets": [],
	}
	if runtime == null or not is_instance_valid(runtime):
		return out
	out["bus_errors"] = runtime.bus_errors()
	out["manifest_errors"] = runtime.manifest_errors()
	out["limiter"] = runtime.limiter_config()
	var peak: Dictionary = runtime.peak_meter_snapshot()
	var left_db: float = float(peak.get("left_db", -200.0))
	var right_db: float = float(peak.get("right_db", -200.0))
	if not is_finite(left_db) or left_db < -200.0:
		left_db = -200.0
	if not is_finite(right_db) or right_db < -200.0:
		right_db = -200.0
	peak["left_db"] = snappedf(left_db, 0.001)
	peak["right_db"] = snappedf(right_db, 0.001)
	out["peak"] = peak
	out["stats"] = runtime.stats()
	out["missing_assets"] = runtime.missing_assets()
	out["dummy_driver"] = str(AudioServer.get_driver_name()) == "Dummy"
	out["buses"] = runtime.describe_buses()
	return out


func compact_ledger(limit: int = 600) -> Array:
	var out: Array = []
	var count: int = mini(ledger.size(), limit)
	for i in range(count):
		var rec: Dictionary = ledger[i] as Dictionary
		var item: Dictionary = {
			"kind": rec.get("kind", ""),
			"timeline_event": rec.get("timeline_event", ""),
			"cue": rec.get("cue", ""),
			"t": rec.get("t", 0.0),
			"played": rec.get("played", false),
			"reason": rec.get("reason", ""),
			"mappings": [],
		}
		if rec.has("surface"):
			item["surface"] = rec.get("surface", "")
		for m in rec.get("mappings", []):
			var md: Dictionary = m as Dictionary
			var layers_compact: Array = []
			for l in md.get("layers", []):
				var ld: Dictionary = l as Dictionary
				layers_compact.append({
					"event_id": ld.get("event_id", ""),
					"played": ld.get("played", false),
					"mode": ld.get("mode", ""),
					"reason": ld.get("reason", ""),
					"bus": ld.get("bus", ""),
					"variant": ld.get("variant", ""),
					"pitch_scale": ld.get("pitch_scale", 1.0),
					"volume_db": ld.get("volume_db", 0.0),
				})
			item["mappings"].append({
				"event_id": md.get("event_id", ""),
				"requested_kind": md.get("requested_kind", ""),
				"mechanical": md.get("mechanical", false),
				"played": md.get("played", false),
				"reason": md.get("reason", ""),
				"layers": layers_compact,
			})
		out.append(item)
	return out
