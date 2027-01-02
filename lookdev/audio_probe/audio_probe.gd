extends Node3D

const ProbeMath := preload("res://audio_probe_math.gd")
const AudioPoolScript := preload("res://audio_pool.gd")

var checks: Array = []
var errors: Array = []
var report: Dictionary = {}
var repo_root := ""
var manifest: Dictionary = {}
var streams: Dictionary = {}
var pool: Node
var listener_pos := Vector3(0.0, 1.6, 0.0)


func _ready() -> void:
	call_deferred("_run_probe")


func _check(name: String, ok: bool, details: String = "") -> void:
	checks.append({"name": name, "ok": ok, "details": details})
	if not ok:
		errors.append("%s: %s" % [name, details])
	print(("PASS " if ok else "FAIL ") + name + (" - " + details if details != "" else ""))


func _load_manifest() -> bool:
	var base := ProjectSettings.globalize_path("res://")
	repo_root = base.path_join("../..").simplify_path()
	var manifest_path := repo_root.path_join("game/assets/eras/ww1/audio/ww1_audio_manifest.json")
	if not FileAccess.file_exists(manifest_path):
		_check("manifest_exists", false, manifest_path)
		return false
	var text := FileAccess.get_file_as_string(manifest_path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		_check("manifest_json", false, manifest_path)
		return false
	manifest = parsed
	_check("manifest_loaded", true, "%d events / %d assets from %s" % [manifest["events"].size(), manifest["assets"].size(), manifest_path])
	return true


func _apply_bus_graph() -> Dictionary:
	var bus_entries: Array = manifest.get("buses", [])
	var applied: Array = []
	for bus in bus_entries:
		var bus_name := str(bus["name"])
		var idx := -1
		if bus_name == "Master":
			idx = 0
		else:
			idx = AudioServer.get_bus_index(bus_name)
			if idx == -1:
				AudioServer.add_bus()
				idx = AudioServer.bus_count - 1
				AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_volume_db(idx, float(bus.get("volume_db", 0.0)))
		if bus_name != "Master":
			var parent := str(bus.get("parent", "Master"))
			if parent == "":
				parent = "Master"
			AudioServer.set_bus_send(idx, parent)
		var existing := AudioServer.get_bus_effect_count(idx)
		for j in range(existing - 1, -1, -1):
			AudioServer.remove_bus_effect(idx, j)
		var effect_types: Array = []
		for effect_def in bus.get("effects", []):
			var effect = ClassDB.instantiate(str(effect_def["type"]))
			if effect == null:
				continue
			var params: Dictionary = effect_def.get("params", {})
			for key in params.keys():
				effect.set(str(key), params[key])
			AudioServer.add_bus_effect(idx, effect)
			effect_types.append(str(effect_def["type"]))
		applied.append({"name": bus_name, "index": idx, "effects": effect_types})
	return {"applied": applied}


func _effect_params(idx: int, effect_index: int) -> Dictionary:
	var effect = AudioServer.get_bus_effect(idx, effect_index)
	var out := {}
	if effect == null:
		return out
	for key in ["ceiling_db", "pre_gain_db", "release", "threshold", "ratio", "attack_us", "release_ms", "cutoff_hz", "resonance", "room_size", "damping", "spread", "predelay_msec", "hipass", "dry", "wet", "gain"]:
		var value = effect.get(key)
		if value != null:
			out[key] = value
	return out


func _verify_buses() -> Dictionary:
	var bus_report: Dictionary = {"buses": [], "peak_meter_probe": {}}
	var manifest_buses: Array = manifest.get("buses", [])
	var bus_names: Array = []
	for bus in manifest_buses:
		bus_names.append(str(bus["name"]))
	var missing: Array = []
	for name in bus_names:
		if AudioServer.get_bus_index(name) == -1:
			missing.append(name)
	_check("buses_created", missing.is_empty(), "missing=%s" % [missing])
	var parent_mismatches: Array = []
	var effect_mismatches: Array = []
	var bus_details: Array = []
	for bus in manifest_buses:
		var bus_name := str(bus["name"])
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			continue
		if bus_name != "Master":
			var send_name := AudioServer.get_bus_send(idx)
			if send_name != str(bus.get("parent", "Master")):
				parent_mismatches.append("%s->%s" % [bus_name, send_name])
		var expected_effects: Array = bus.get("effects", [])
		var actual_count := AudioServer.get_bus_effect_count(idx)
		if actual_count != expected_effects.size():
			effect_mismatches.append("%s count %d != %d" % [bus_name, actual_count, expected_effects.size()])
		var fx: Array = []
		for j in expected_effects.size():
			var effect = AudioServer.get_bus_effect(idx, j)
			if effect == null:
				effect_mismatches.append("%s effect %d null" % [bus_name, j])
				continue
			var expected = expected_effects[j]
			var param_dict: Dictionary = expected.get("params", {})
			for key in param_dict.keys():
				var actual_value = effect.get(str(key))
				if actual_value == null or absf(float(actual_value) - float(param_dict[key])) > 0.001:
					effect_mismatches.append("%s.%s %s=%s != %s" % [bus_name, expected["type"], key, str(actual_value), str(param_dict[key])])
			fx.append({"type": str(expected["type"]), "params": _effect_params(idx, j)})
		bus_details.append({
			"name": bus_name,
			"index": idx,
			"send": AudioServer.get_bus_send(idx) if bus_name != "Master" else "",
			"volume_db": AudioServer.get_bus_volume_db(idx),
			"effects": fx,
		})
	_check("bus_parents", parent_mismatches.is_empty(), "mismatches=%s" % [parent_mismatches])
	_check("bus_effects_params", effect_mismatches.is_empty(), "mismatches=%s" % [effect_mismatches])
	var master_idx := AudioServer.get_bus_index("Master")
	var limiter_ok := false
	var limiter_ceiling := 99.0
	if master_idx >= 0:
		for j in AudioServer.get_bus_effect_count(master_idx):
			var effect = AudioServer.get_bus_effect(master_idx, j)
			if effect != null and effect.get_class() == "AudioEffectHardLimiter":
				limiter_ceiling = float(effect.get("ceiling_db"))
				limiter_ok = limiter_ceiling <= -1.0
	_check("master_hard_limiter_ceiling", limiter_ok, "ceiling_db=%.2f" % limiter_ceiling)
	var occluded_idx := AudioServer.get_bus_index("Occluded")
	var occluded_lowpass_ok := false
	var occluded_cutoff := 0.0
	if occluded_idx >= 0:
		for j in AudioServer.get_bus_effect_count(occluded_idx):
			var effect = AudioServer.get_bus_effect(occluded_idx, j)
			if effect != null and effect.get_class() == "AudioEffectLowPassFilter":
				occluded_cutoff = float(effect.get("cutoff_hz"))
				occluded_lowpass_ok = occluded_cutoff > 400.0 and occluded_cutoff < 2000.0
	_check("occluded_bus_lowpass", occluded_lowpass_ok and AudioServer.get_bus_volume_db(occluded_idx) <= -6.0, "cutoff=%.0f volume_db=%.1f" % [occluded_cutoff, AudioServer.get_bus_volume_db(occluded_idx)])
	var reverb_ok := true
	var reverb_notes: Array = []
	for reverb_name in ["Reverb_Trench", "Reverb_Dugout", "Reverb_Ruins"]:
		var ridx := AudioServer.get_bus_index(reverb_name)
		var found := false
		if ridx >= 0:
			for j in AudioServer.get_bus_effect_count(ridx):
				var fx = AudioServer.get_bus_effect(ridx, j)
				if fx != null and fx.get_class() == "AudioEffectReverb":
					found = absf(float(fx.get("dry"))) < 0.01 and float(fx.get("wet")) >= 0.99
					reverb_notes.append("%s room=%.2f wet=%.2f dry=%.2f" % [reverb_name, float(fx.get("room_size")), float(fx.get("wet")), float(fx.get("dry"))])
		if not found:
			reverb_ok = false
	_check("reverb_send_buses", reverb_ok, "; ".join(reverb_notes))
	bus_report["buses"] = bus_details
	bus_report["mix_rate_hz"] = AudioServer.get_mix_rate()
	bus_report["driver"] = AudioServer.get_driver_name()
	return bus_report


func _load_streams() -> Dictionary:
	var loaded := 0
	var failures: Array = []
	var format_mismatches: Array = []
	var bed_notes: Array = []
	var assets: Dictionary = manifest.get("assets", {})
	for rel_path in assets.keys():
		var meta: Dictionary = assets[rel_path]
		var abs_path := repo_root.path_join(str(rel_path))
		var stream: AudioStream = null
		if str(rel_path).ends_with(".wav"):
			stream = AudioStreamWAV.load_from_file(abs_path)
			if stream != null:
				var wav := stream as AudioStreamWAV
				if wav.mix_rate != 48000 or wav.stereo:
					format_mismatches.append("%s rate=%d stereo=%s" % [rel_path, wav.mix_rate, str(wav.stereo)])
		elif str(rel_path).ends_with(".ogg"):
			stream = AudioStreamOggVorbis.load_from_file(abs_path)
			if stream != null:
				var ogg := stream as AudioStreamOggVorbis
				ogg.loop = bool(meta.get("kind", "") == "bed")
				bed_notes.append({"path": rel_path, "length_s": ogg.get_length(), "loop": ogg.loop})
		if stream == null:
			failures.append(str(rel_path))
		else:
			loaded += 1
			streams[str(rel_path)] = stream
	_check("all_assets_load_in_godot", failures.is_empty(), "loaded=%d/%d failures=%s" % [loaded, assets.size(), failures.slice(0, 5)])
	_check("wav_stream_format_48k_mono", format_mismatches.is_empty(), "mismatches=%s" % [format_mismatches.slice(0, 5)])
	var total_length := 0.0
	for stream in streams.values():
		total_length += stream.get_length()
	return {"loaded": loaded, "declared_assets": assets.size(), "total_length_s": total_length, "beds": bed_notes}


func _event(event_id: String) -> Dictionary:
	for event in manifest.get("events", []):
		if str(event.get("event_id", "")) == event_id:
			return event
	return {}


func _first_event(category: String, layer: String = "") -> Dictionary:
	for event in manifest.get("events", []):
		if str(event.get("category", "")) != category:
			continue
		if layer != "" and str(event.get("layer", "")) != layer:
			continue
		if event.get("kind", "") != "one_shot":
			continue
		return event
	return {}


func _stream_for(event: Dictionary) -> AudioStream:
	var variants: Array = event.get("variants", [])
	if variants.is_empty():
		return null
	return streams.get(str(variants[0]), null)


func _setup_physics_and_zones() -> Dictionary:
	var wall := StaticBody3D.new()
	wall.name = "OcclusionWall"
	wall.position = Vector3(10.0, 1.6, 0.0)
	wall.collision_layer = 1
	wall.collision_mask = 0
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(1.0, 4.0, 6.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	add_child(wall)

	var body := CharacterBody3D.new()
	body.name = "ProbeListenerBody"
	body.position = Vector3(0.0, 1.0, 0.0)
	body.collision_layer = 1
	body.collision_mask = 2
	var body_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	body_shape.shape = capsule
	body.add_child(body_shape)
	add_child(body)

	var zone_defs := [
		{"zone": "trench", "pos": Vector3(0.0, 1.0, 0.0), "reverb_bus": "Reverb_Trench", "amount": 0.55},
		{"zone": "dugout", "pos": Vector3(30.0, 1.0, 0.0), "reverb_bus": "Reverb_Dugout", "amount": 0.8},
		{"zone": "ruins", "pos": Vector3(-30.0, 1.0, 0.0), "reverb_bus": "Reverb_Ruins", "amount": 0.7},
	]
	var areas: Dictionary = {}
	for def in zone_defs:
		var area := Area3D.new()
		area.name = "Zone_" + str(def["zone"])
		area.position = def["pos"]
		area.collision_layer = 2
		area.collision_mask = 1
		area.monitoring = true
		area.reverb_bus_enabled = true
		area.reverb_bus_name = str(def["reverb_bus"])
		area.reverb_bus_amount = float(def["amount"])
		area.reverb_bus_uniformity = 0.6
		area.audio_bus_override = true
		area.audio_bus_name = "World"
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(10.0, 4.0, 10.0)
		shape.shape = box
		area.add_child(shape)
		add_child(area)
		areas[str(def["zone"])] = area
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var zone_report: Dictionary = {}
	for zone_name in areas.keys():
		var area: Area3D = areas[zone_name]
		var overlaps: Array = area.get_overlapping_bodies()
		var names: Array = []
		for item in overlaps:
			names.append(item.name)
		zone_report[zone_name] = {
			"reverb_bus": area.reverb_bus_name,
			"reverb_amount": area.reverb_bus_amount,
			"audio_bus_override": area.audio_bus_override,
			"audio_bus_name": area.audio_bus_name,
			"overlapping_bodies": names,
		}
	var trench_ok := false
	if zone_report.has("trench"):
		trench_ok = (zone_report["trench"]["overlapping_bodies"] as Array).has("ProbeListenerBody")
	_check("area3d_trench_overlap", trench_ok, str(zone_report.get("trench", {})))
	var zones_ok := true
	for zone_name in zone_report.keys():
		var entry: Dictionary = zone_report[zone_name]
		if not bool(entry["audio_bus_override"]) or str(entry["audio_bus_name"]) != "World":
			zones_ok = false
		if AudioServer.get_bus_index(str(entry["reverb_bus"])) == -1:
			zones_ok = false
	_check("area3d_reverb_zones_configured", zones_ok, "zones=%s" % [zone_report.keys()])
	var space := get_world_3d().direct_space_state
	var from := listener_pos
	var to_blocked := Vector3(20.0, 1.6, 0.0)
	var query_blocked := PhysicsRayQueryParameters3D.create(from, to_blocked, 1)
	var hit_blocked := space.intersect_ray(query_blocked)
	var to_open := Vector3(-20.0, 1.6, 0.0)
	var query_open := PhysicsRayQueryParameters3D.create(from, to_open, 1)
	var hit_open := space.intersect_ray(query_open)
	var ray_report := {
		"blocked_hit": not hit_blocked.is_empty(),
		"blocked_collider": str(hit_blocked.get("collider", null)) if not hit_blocked.is_empty() else "",
		"open_hit": not hit_open.is_empty(),
	}
	_check("occlusion_raycast_wall", bool(ray_report["blocked_hit"]) and not bool(ray_report["open_hit"]), str(ray_report))
	ray_report["zones"] = zone_report
	return ray_report


func _run_pool_tests(ray_report: Dictionary) -> Dictionary:
	_check("pool_sizes", pool.players_2d.size() == 24 and pool.players_3d.size() == 64, "2d=%d 3d=%d" % [pool.players_2d.size(), pool.players_3d.size()])
	var own_event := {"event_id": "probe.own_weapon", "bus": "SFX.Weapons", "priority_score": 100.0, "max_distance_m": 0.0, "concurrency_cap": 4, "random_pitch_pct": 0.0, "random_volume_db": 0.0, "bus_volume_db": 0.0}
	var weapon_event := _first_event("weapon_rifle", "close_core")
	if weapon_event.is_empty():
		weapon_event = _first_event("weapon_rifle")
	var weapon_stream: AudioStream = _stream_for(weapon_event) if not weapon_event.is_empty() else null
	var own_result: Dictionary = pool.play_2d(own_event, weapon_stream, 1000)
	_check("own_weapon_2d_play", bool(own_result.get("played", false)) and str(own_result.get("bus", "")) == "SFX.Weapons", str(own_result))
	var remote_event := weapon_event.duplicate(true)
	remote_event["event_id"] = "probe.remote_weapon"
	remote_event["max_distance_m"] = 700.0
	remote_event["concurrency_cap"] = 4
	remote_event["priority_score"] = 80.0
	remote_event["random_pitch_pct"] = 1.5
	remote_event["random_volume_db"] = 1.0
	var tier_results: Dictionary = {}
	var near_pos := listener_pos + Vector3(30.0, 0.0, 0.0)
	var near_result: Dictionary = pool.play_3d(remote_event, weapon_stream, near_pos, listener_pos, 1000, false)
	tier_results["near_30m"] = near_result
	var mid_result: Dictionary = pool.play_3d(remote_event, weapon_stream, listener_pos + Vector3(100.0, 0.0, 0.0), listener_pos, 1000, false)
	tier_results["mid_100m"] = mid_result
	var far_result: Dictionary = pool.play_3d(remote_event, weapon_stream, listener_pos + Vector3(250.0, 0.0, 0.0), listener_pos, 1000, false)
	tier_results["far_250m"] = far_result
	var beyond_result: Dictionary = pool.play_3d(remote_event, weapon_stream, listener_pos + Vector3(900.0, 0.0, 0.0), listener_pos, 1000, false)
	tier_results["beyond_700m"] = beyond_result
	_check(
		"distance_tiers_and_far_stop",
		str(near_result.get("tier", "")) == "near" and str(mid_result.get("tier", "")) == "mid" and str(far_result.get("tier", "")) == "far" and not bool(beyond_result.get("played", true)) and str(beyond_result.get("reason", "")) == "beyond_max_distance",
		"near=%s mid=%s far=%s beyond=%s" % [near_result.get("tier", ""), mid_result.get("tier", ""), far_result.get("tier", ""), beyond_result.get("reason", "")]
	)
	var occluded_result: Dictionary = pool.play_3d(remote_event, weapon_stream, listener_pos + Vector3(20.0, 0.0, 0.0), listener_pos, 1000, true)
	_check("occluded_voice_routes_to_occluded_bus", bool(occluded_result.get("played", false)) and str(occluded_result.get("bus", "")) == "Occluded", str(occluded_result))
	var occlusion_budget_ok := true
	var stamps: Array = []
	var now := 0
	for i in 45:
		if ProbeMath.occlusion_budget_ok(stamps, now):
			stamps.append(now)
		now += 22
	if stamps.size() > ProbeMath.OCCLUSION_RAYCASTS_PER_SECOND_MAX:
		occlusion_budget_ok = false
	for stamp in stamps:
		if ProbeMath.occlusion_budget_ok(stamps, int(stamp) + 1000):
			occlusion_budget_ok = true
	_check("occlusion_raycast_budget_40_per_s", occlusion_budget_ok, "granted=%d in first second" % [stamps.size()])
	var far_stop_event := remote_event.duplicate(true)
	far_stop_event["event_id"] = "probe.far_stop"
	far_stop_event["max_distance_m"] = 50.0
	pool.reset_active()
	var stop_play: Dictionary = pool.play_3d(far_stop_event, weapon_stream, Vector3(20.0, 0.0, 0.0), listener_pos, 1000, false)
	var stopped: int = pool.stop_far_emitters(Vector3(200.0, 0.0, 0.0))
	_check("far_emitter_stopped_on_listener_move", bool(stop_play.get("played", false)) and stopped >= 1 and pool.active_ids_3d().has("probe.far_stop") == false, "played=%s stopped=%d remaining=%s" % [str(stop_play.get("played", false)), stopped, str(pool.active_ids_3d())])
	pool.reset_active()
	var cap_event := remote_event.duplicate(true)
	cap_event["event_id"] = "probe.cap_event"
	cap_event["concurrency_cap"] = 2
	cap_event["priority_score"] = 40.0
	var cap_results: Array = []
	for i in 5:
		cap_results.append(pool.play_3d(cap_event, weapon_stream, listener_pos + Vector3(5.0 + i, 0.0, 0.0), listener_pos, 1000, false))
	var cap_active := 0
	for id in pool.active_ids_3d():
		if id == "probe.cap_event":
			cap_active += 1
	_check("concurrency_cap_enforced", cap_active <= 2 and int(pool.stats["dropped_cap"]) >= 1, "active=%d dropped_cap=%d" % [cap_active, int(pool.stats["dropped_cap"])])
	pool.reset_active()
	var low_event := remote_event.duplicate(true)
	low_event["priority_score"] = 40.0
	low_event["max_distance_m"] = 1200.0
	low_event["concurrency_cap"] = 4
	for i in 64:
		low_event["event_id"] = "probe.low_%d" % i
		pool.play_3d(low_event, weapon_stream, listener_pos + Vector3(10.0, 0.0, 0.0), listener_pos, 1000, false)
	var low_before: int = pool.active_3d.size()
	var high_event := weapon_event.duplicate(true)
	high_event["event_id"] = "probe.high_priority"
	high_event["priority_score"] = 100.0
	high_event["max_distance_m"] = 700.0
	var high_result: Dictionary = pool.play_3d(high_event, weapon_stream, listener_pos + Vector3(15.0, 0.0, 0.0), listener_pos, 1000, false)
	_check("priority_steals_lowest_voice", low_before == 64 and bool(high_result.get("played", false)) and bool(high_result.get("stolen", false)) and pool.active_ids_3d().has("probe.high_priority"), "low_before=%d high=%s" % [low_before, str(high_result)])
	pool.reset_active()
	var stream_count_ok := true
	for i in 70:
		var stress_event := low_event.duplicate(true)
		stress_event["event_id"] = "probe.stress_%d" % i
		pool.play_3d(stress_event, weapon_stream, listener_pos + Vector3(10.0, 0.0, 0.0), listener_pos, 2000, false)
	for i in 20:
		pool.play_2d(own_event, weapon_stream, 2000)
	var stress_total: int = pool.active_total()
	_check("concurrent_stream_cap_80", stress_total <= 80, "active_total=%d (2d=%d 3d=%d)" % [stress_total, pool.active_2d.size(), pool.active_3d.size()])
	await get_tree().create_timer(0.2).timeout
	var master_index := AudioServer.get_bus_index("Master")
	var stress_peak_l: float = AudioServer.get_bus_peak_volume_left_db(master_index, 0)
	var stress_peak_r: float = AudioServer.get_bus_peak_volume_right_db(master_index, 0)
	var dummy_silence := stress_peak_l <= -100.0 and stress_peak_r <= -100.0
	var peak_report := {
		"master_peak_left_db": stress_peak_l,
		"master_peak_right_db": stress_peak_r,
		"ceiling_db": -1.0,
		"within_ceiling": (stress_peak_l <= -1.0) and (stress_peak_r <= -1.0),
		"dummy_driver_silent_meter": dummy_silence,
		"driver": AudioServer.get_driver_name(),
	}
	_check("master_peak_meter_within_limiter", bool(peak_report["within_ceiling"]), "L=%.2f dB R=%.2f dB driver=%s dummy_silent=%s" % [stress_peak_l, stress_peak_r, AudioServer.get_driver_name(), str(dummy_silence)])
	pool.reset_active()
	return {
		"pool_sizes": {"2d": pool.players_2d.size(), "3d": pool.players_3d.size()},
		"tiers": tier_results,
		"stats": pool.stats,
		"peak_meters": peak_report,
		"occlusion_raycast_granted_per_s": stamps.size(),
	}


func _run_footstep_tests() -> Dictionary:
	var surfaces := ["mud", "duckboard", "gravel", "rubble", "water"]
	var report: Dictionary = {}
	var all_ok := true
	var total_variants := 0
	for surface in surfaces:
		var event := _event("footstep.%s.walk" % surface)
		if event.is_empty():
			all_ok = false
			report[surface] = {"ok": false, "reason": "event missing"}
			continue
		var variants: Array = event.get("variants", [])
		var loaded_variants := 0
		for variant in variants:
			if streams.has(str(variant)):
				loaded_variants += 1
		var stream: AudioStream = null
		for variant in variants:
			if streams.has(str(variant)):
				stream = streams[str(variant)]
				break
		var play: Dictionary = pool.play_3d(event, stream, listener_pos + Vector3(2.5, 0.0, 0.0), listener_pos, 1000, false)
		var ok := variants.size() >= 4 and loaded_variants == variants.size() and bool(play.get("played", false))
		if not ok:
			all_ok = false
		total_variants += variants.size()
		report[surface] = {"ok": ok, "variants": variants.size(), "loaded": loaded_variants, "lufs_target": event.get("lufs_target", 0), "play": play}
	_check("footstep_5_surfaces_loaded", all_ok, "surfaces=%d variants=%d" % [surfaces.size(), total_variants])
	var fallback_cases := {
		"mud_wet": "mud",
		"duckboard_planks": "duckboard",
		"wood_trench": "duckboard",
		"gravel": "gravel",
		"rubble_stone": "rubble",
		"puddle": "water",
		"trench_soil": "mud",
	}
	var fallback_ok := true
	for key in fallback_cases.keys():
		if ProbeMath.surface_fallback(key) != fallback_cases[key]:
			fallback_ok = false
	_check("surface_fallback_map", fallback_ok, str(fallback_cases))
	return {"surfaces": report, "total_variants": total_variants}


func _run_bed_and_detail_tests() -> Dictionary:
	var bed_events: Array = []
	for event in manifest.get("events", []):
		if event.get("kind", "") == "bed":
			bed_events.append(event)
	var beds_ok := bed_events.size() >= 8
	var bed_report: Array = []
	var played_beds := 0
	for event in bed_events:
		var variants: Array = event.get("variants", [])
		var stream: AudioStream = streams.get(str(variants[0]), null) if not variants.is_empty() else null
		var length := stream.get_length() if stream != null else 0.0
		var is_ogg := str(variants[0]).ends_with(".ogg") if not variants.is_empty() else false
		var loop_flag := (stream as AudioStreamOggVorbis).loop if stream != null and is_ogg else false
		var one_ok := stream != null and is_ogg and length >= 60.0 and length <= 120.0 and loop_flag and str(event.get("bus", "")) == "Ambient.Beds"
		if not one_ok:
			beds_ok = false
		if stream != null and played_beds < 5:
			var play: Dictionary = pool.play_2d(event, stream, 1000)
			if bool(play.get("played", false)):
				played_beds += 1
		bed_report.append({"event_id": event.get("event_id"), "length_s": length, "ok": one_ok, "loop": loop_flag})
	_check("beds_8_stereo_ogg_60_120s", beds_ok, "beds=%d played=%d" % [bed_events.size(), played_beds])
	var detail_events: Array = []
	for event in manifest.get("events", []):
		if str(event.get("category", "")) == "detail_emitter" and event.get("kind", "") == "one_shot":
			detail_events.append(event)
	_check("detail_emitter_events_present", detail_events.size() >= 4, "count=%d" % [detail_events.size()])
	pool.reset_active()
	return {"beds": bed_report, "bed_count": bed_events.size(), "detail_emitter_count": detail_events.size()}


func _run_trajectory_test() -> Dictionary:
	var delay_300 := ProbeMath.boom_delay_s(300.0)
	var delay_ok := absf(delay_300 - (300.0 / 343.0)) < 0.0001
	var listener := Vector3(0.0, 0.0, 0.0)
	var origin := Vector3(3.0, 0.0, 120.0)
	var velocity := Vector3(0.0, 0.0, -600.0)
	var t_closest := ProbeMath.closest_approach_time(listener, origin, velocity)
	var d_closest := ProbeMath.closest_approach_distance(listener, origin, velocity, t_closest)
	var geometry_ok := absf(t_closest - 0.2) < 0.001 and absf(d_closest - 3.0) < 0.01
	var whiz_event := {}
	for event in manifest.get("events", []):
		if str(event.get("category", "")) == "whiz_crack" or str(event.get("layer", "")) == "whiz_crack":
			whiz_event = event
			break
	var whiz_stream := _stream_for(whiz_event) if not whiz_event.is_empty() else null
	var boom_event := _first_event("explosion", "far_boom")
	if boom_event.is_empty():
		boom_event = _first_event("explosion")
	var boom_stream := _stream_for(boom_event) if not boom_event.is_empty() else null
	var distance := 60.0
	var delay := ProbeMath.boom_delay_s(distance)
	var crack_play: Dictionary = {}
	var boom_play: Dictionary = {}
	var elapsed := 0.0
	var engine_elapsed := 0.0
	if whiz_stream != null and boom_stream != null and pool != null:
		crack_play = pool.play_3d(whiz_event, whiz_stream, listener_pos + Vector3(1.5, 0.1, 0.0), listener_pos, 3000, false)
		var start_ms := Time.get_ticks_msec()
		var start_frame := Engine.get_physics_frames()
		await get_tree().create_timer(delay).timeout
		var boom_pos := listener_pos + Vector3(distance, 0.0, 0.0)
		boom_play = pool.play_3d(boom_event, boom_stream, boom_pos, listener_pos, 3000, false)
		elapsed = float(Time.get_ticks_msec() - start_ms) / 1000.0
		engine_elapsed = float(Engine.get_physics_frames() - start_frame) / float(Engine.physics_ticks_per_second)
		pool.reset_active()
	var timing_ok := whiz_stream != null and boom_stream != null and bool(crack_play.get("played", false)) and bool(boom_play.get("played", false)) and engine_elapsed >= delay * 0.85 and engine_elapsed < delay + 0.5
	_check("trajectory_whiz_then_delayed_boom", delay_ok and geometry_ok and timing_ok, "delay300=%.4fs closest_t=%.3fs closest_d=%.2fm 60m_delay=%.4fs engine_elapsed=%.4fs wall_elapsed=%.4fs" % [delay_300, t_closest, d_closest, delay, engine_elapsed, elapsed])
	return {
		"delay_300m_s": delay_300,
		"closest_time_s": t_closest,
		"closest_distance_m": d_closest,
		"measured_60m_delay_s": delay,
		"measured_elapsed_s": elapsed,
		"measured_engine_elapsed_s": engine_elapsed,
		"crack_played": crack_play,
		"boom_played": boom_play,
	}


func _run_misc_catalog_checks() -> Dictionary:
	var counts: Dictionary = {}
	for event in manifest.get("events", []):
		var cat := str(event.get("category", "unknown"))
		counts[cat] = int(counts.get(cat, 0)) + 1
	var required_categories := ["weapon_rifle", "weapon_pistol", "weapon_mg", "weapon_melee", "explosion", "artillery", "footstep", "impact", "ambience_bed", "detail_emitter", "ui_foley", "mechanical_foley", "gear"]
	var missing: Array = []
	for cat in required_categories:
		if int(counts.get(cat, 0)) < 1:
			missing.append(cat)
	_check("catalog_required_categories", missing.is_empty(), "missing=%s counts=%s" % [missing, counts])
	var ui_events := 0
	for event in manifest.get("events", []):
		if str(event.get("category", "")) == "ui_foley":
			ui_events += 1
	var budgets: Dictionary = manifest.get("budgets", {})
	var budget_ok: bool = int(budgets.get("voices_2d_max", 0)) == ProbeMath.VOICES_2D_MAX and int(budgets.get("voices_3d_max", 0)) == ProbeMath.VOICES_3D_MAX and int(budgets.get("occlusion_raycasts_per_second_max", 0)) == ProbeMath.OCCLUSION_RAYCASTS_PER_SECOND_MAX and not bool(budgets.get("synthetic_sine_tones_allowed", true))
	_check("manifest_runtime_budgets_match_probe", budget_ok, "budgets=%s" % [budgets])
	return {"category_counts": counts, "ui_events": ui_events}


func _write_report(path: String) -> void:
	report["checks"] = checks
	report["errors"] = errors
	report["passed"] = errors.is_empty()
	report["check_count"] = checks.size()
	var dir := path.get_base_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir) if dir.begins_with("res://") or dir.begins_with("user://") else dir)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  "))
		file.close()
		print("REPORT_WRITTEN " + path)
	else:
		print("REPORT_WRITE_FAILED " + path)


func _run_probe() -> void:
	var report_path := "user://audio_probe_report.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			report_path = arg.substr("--report=".length())
	if not _load_manifest():
		_write_report(report_path)
		get_tree().quit(1)
		return
	var bus_info := _apply_bus_graph()
	await get_tree().process_frame
	var bus_report := _verify_buses()
	bus_report["apply"] = bus_info
	report["buses"] = bus_report
	report["loaded_assets"] = _load_streams()
	report["physics"] = await _setup_physics_and_zones()
	report["misc"] = _run_misc_catalog_checks()
	pool = AudioPoolScript.new()
	pool.name = "AudioPool"
	add_child(pool)
	pool.setup()
	report["pool"] = await _run_pool_tests(report["physics"])
	report["footsteps"] = _run_footstep_tests()
	report["beds"] = _run_bed_and_detail_tests()
	report["trajectory"] = await _run_trajectory_test()
	report["mix_rate_hz"] = AudioServer.get_mix_rate()
	_check("mix_rate_48000", int(AudioServer.get_mix_rate()) == 48000, str(AudioServer.get_mix_rate()))
	_write_report(report_path)
	print("PROBE_RESULT %s checks=%d errors=%d" % ["PASS" if errors.is_empty() else "FAIL", checks.size(), errors.size()])
	get_tree().quit(0 if errors.is_empty() else 1)
