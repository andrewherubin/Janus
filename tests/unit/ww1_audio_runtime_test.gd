extends "res://tests/framework/test_case.gd"

## Headless-safe WW1 audio runtime tests: manifest/assets, bus graph/limiter,
## pooled voice caps/priority stealing, distance tiers/far stop, deterministic
## layered event dispatch, surface footsteps, whiz/crack delayed boom math,
## occlusion budget/LPF routing, beds/detail emitters, reverb zones, mixing/
## ducking, deterministic co-op payloads, listener helpers and node leaks.

const RuntimeScript = preload("res://game/src/app/ww1_audio_runtime.gd")
const Rules = preload("res://game/src/rules/ww1_audio_rules.gd")

var runtime: Node = null


func before_each() -> void:
	runtime = RuntimeScript.new()
	runtime.auto_initialize = false
	runtime.initialize()
	runtime.reset_stats()


func after_each() -> void:
	if runtime != null:
		if is_instance_valid(runtime):
			runtime.stop_all_voices()
			runtime.clear_delayed_events()
			runtime.stop_detail_emitters()
			runtime.set_ambient_profile({}, true)
			runtime.free()
		runtime = null
	AudioManager.apply_settings(AudioRules.default_settings())
	AudioManager.set_paused(false)
	AudioManager.set_window_focused(true)


func _event(event_id: String) -> Dictionary:
	return runtime._events_by_id.get(event_id, {})


func _fill_3d_low(now_ms: int, target_count: int = 64, exclude_event: String = "", slack_category: String = "") -> int:
	var low_events: Array[String] = []
	for event_id in runtime.event_ids():
		if str(event_id) == exclude_event:
			continue
		var event: Dictionary = _event(str(event_id))
		if str(event.get("kind", "")) != "one_shot":
			continue
		if float(event.get("max_distance_m", 0.0)) <= 0.0:
			continue
		low_events.append(str(event_id))
	low_events.sort()
	var attempts := 0
	for event_id in low_events:
		if runtime.active_total() >= target_count:
			break
		var event: Dictionary = _event(event_id)
		if slack_category != "" and str(event.get("category", "")) == slack_category:
			if runtime._active_count_category(slack_category) >= Rules.category_concurrency_cap(slack_category) - 1:
				continue
		var cap := maxi(1, int(event.get("concurrency_cap", 1)))
		for _i in cap:
			if runtime.active_total() >= target_count:
				break
			if slack_category != "" and str(event.get("category", "")) == slack_category:
				if runtime._active_count_category(slack_category) >= Rules.category_concurrency_cap(slack_category) - 1:
					break
			if runtime.get("_last_played_ms") is Dictionary:
				(runtime.get("_last_played_ms") as Dictionary).clear()
			var result: Dictionary = runtime.play_at(event_id, Vector3(5.0, 0.0, 0.0), {"now_ms": now_ms})
			attempts += 1
			if not bool(result.get("played", false)):
				break
	return attempts


func test_manifest_and_all_p0_assets_load():
	assert_true(runtime.manifest_loaded, "canonical manifest should load")
	assert_eq(runtime.manifest_errors().size(), 0)
	assert_true(FileAccess.file_exists(Rules.MANIFEST_PATH))
	assert_eq(Rules.MANIFEST_PATH, "res://game/assets/ww1/audio/ww1_audio_manifest.json")
	assert_eq(Rules.MANIFEST_REL_PATH, "game/assets/ww1/audio/ww1_audio_manifest.json")
	var manifest: Dictionary = runtime.manifest
	assert_eq(manifest.get("schema", ""), Rules.EXPECTED_SCHEMA)
	assert_eq((manifest.get("events", []) as Array).size(), 65)
	assert_eq((manifest.get("assets", {}) as Dictionary).size(), 213)
	assert_eq((manifest.get("buses", []) as Array).size(), 17)
	assert_eq(runtime.zone_names().size(), 4)
	assert_true(runtime.has_event("weapon.smle.fire.close"))
	assert_true(runtime.has_event("weapon.smle.fire"))
	assert_false(runtime.has_event("does.not.exist"))
	var preload_result: Dictionary = runtime.preload_assets()
	assert_eq(int(preload_result.get("loaded", 0)), 213, "all committed assets should load/fallback")
	assert_eq(int(preload_result.get("total", 0)), 213)
	assert_eq((preload_result.get("failures", []) as Array).size(), 0)
	assert_eq(runtime.missing_assets().size(), 0)
	for event in manifest.get("events", []):
		var variants: Array = (event as Dictionary).get("variants", [])
		assert_greater(variants.size(), 0, "event %s needs variants" % str((event as Dictionary).get("event_id", "")))
		for variant in variants:
			assert_has(manifest.get("assets", {}), str(variant))
	for event in manifest.get("events", []):
		if str((event as Dictionary).get("kind", "")) != "bed":
			continue
		var path := str(((event as Dictionary).get("variants", []) as Array)[0])
		var stream: AudioStream = runtime.load_stream(path, true)
		assert_true(stream is AudioStreamOggVorbis, "bed %s should be OGG" % path)
		if stream is AudioStreamOggVorbis:
			assert_true((stream as AudioStreamOggVorbis).loop, "bed %s loop flag" % path)
		assert_greater_equal(stream.get_length(), 60.0)
		assert_less_equal(stream.get_length(), 120.0)
	var unknown: Dictionary = runtime.play_event("not_a_real_event")
	assert_false(bool(unknown.get("played", true)))
	assert_eq(str(unknown.get("reason", "")), "unknown_event")
	var unknown_3d: Dictionary = runtime.play_at("", Vector3.ZERO)
	assert_false(bool(unknown_3d.get("played", true)))
	assert_eq(str(unknown_3d.get("reason", "")), "unknown_event")
	assert_greater_equal(int(runtime.stats().get("dropped_unknown", 0)), 2)


func test_bus_graph_effects_limiter_and_idempotent_creation():
	var bus_count_after_init := AudioServer.bus_count
	runtime.ensure_bus_graph()
	runtime.ensure_bus_graph()
	assert_eq(AudioServer.bus_count, bus_count_after_init, "bus creation must be idempotent")
	var manifest: Dictionary = runtime.manifest
	for bus_def in manifest.get("buses", []):
		var bus_name := str((bus_def as Dictionary).get("name", ""))
		var index := AudioServer.get_bus_index(bus_name)
		assert_greater_equal(index, 0, "missing bus %s" % bus_name)
		if index < 0:
			continue
		if bus_name != "Master":
			assert_eq(str(AudioServer.get_bus_send(index)), str((bus_def as Dictionary).get("parent", "Master")), "parent for %s" % bus_name)
		var expected_effects: Array = (bus_def as Dictionary).get("effects", [])
		assert_eq(AudioServer.get_bus_effect_count(index), expected_effects.size(), "effect count for %s" % bus_name)
		for effect_index in expected_effects.size():
			var expected: Dictionary = expected_effects[effect_index]
			var effect := AudioServer.get_bus_effect(index, effect_index)
			assert_is_not_null(effect, "missing effect %s on %s" % [str(expected.get("type", "")), bus_name])
			if effect == null:
				continue
			assert_eq(effect.get_class(), str(expected.get("type", "")))
			var params: Dictionary = expected.get("params", {})
			for key in params.keys():
				var actual: Variant = effect.get(str(key))
				assert_is_not_null(actual, "%s.%s.%s should exist" % [bus_name, str(expected.get("type", "")), str(key)])
				if actual != null:
					assert_in_delta(float(actual), float(params[key]), 0.01, "%s.%s.%s" % [bus_name, str(expected.get("type", "")), str(key)])
	var limiter: Dictionary = runtime.limiter_config()
	assert_true(bool(limiter.get("present", false)), "Master hard limiter should exist")
	assert_in_delta(float(limiter.get("ceiling_db", 0.0)), -1.0, 0.001)
	assert_in_delta(float(limiter.get("pre_gain_db", 0.0)), 0.0, 0.001)
	assert_in_delta(float(limiter.get("release", 0.0)), 0.1, 0.001)
	assert_true(bool(limiter.get("hard_cap_ok", false)))
	var occluded_index := AudioServer.get_bus_index("Occluded")
	assert_in_delta(AudioServer.get_bus_volume_db(occluded_index), -12.0, 0.01)
	var found_lpf := false
	for effect_index in AudioServer.get_bus_effect_count(occluded_index):
		var fx := AudioServer.get_bus_effect(occluded_index, effect_index)
		if fx is AudioEffectLowPassFilter:
			found_lpf = true
			assert_in_delta(float(fx.get("cutoff_hz")), 800.0, 0.01)
	assert_true(found_lpf, "Occluded bus needs low-pass filter")
	for bus_name in ["SFX", "SFX.Weapons", "SFX.Explosions", "SFX.Foley", "SFX.Impacts", "SFX.DistantBattle", "UI", "Ambient"]:
		var bi := AudioServer.get_bus_index(bus_name)
		var has_lpf := false
		for effect_index in AudioServer.get_bus_effect_count(bi):
			if AudioServer.get_bus_effect(bi, effect_index) is AudioEffectLowPassFilter:
				has_lpf = true
		assert_true(has_lpf, "%s needs soft-mix low-pass filter" % bus_name)
		assert_less_equal(AudioServer.get_bus_volume_db(bi), -2.5, "%s needs soft-mix trim" % bus_name)
	for reverb_name in ["Reverb_Trench", "Reverb_Dugout", "Reverb_Ruins"]:
		var reverb_index := AudioServer.get_bus_index(reverb_name)
		assert_greater_equal(reverb_index, 0)
		var found_reverb := false
		for effect_index in AudioServer.get_bus_effect_count(reverb_index):
			var fx := AudioServer.get_bus_effect(reverb_index, effect_index)
			if fx is AudioEffectReverb:
				found_reverb = true
				assert_in_delta(float(fx.get("dry")), 0.0, 0.01)
				assert_in_delta(float(fx.get("wet")), 1.0, 0.01)
		assert_true(found_reverb, "%s needs AudioEffectReverb" % reverb_name)
	assert_eq(runtime.bus_errors().size(), 0)


func test_pool_sizes_priority_stealing_concurrency_and_global_cap():
	var sizes: Dictionary = runtime.voice_pool_sizes()
	assert_eq(int(sizes.get("2d", 0)), Rules.VOICES_2D_MAX)
	assert_eq(int(sizes.get("3d", 0)), Rules.VOICES_3D_MAX)
	assert_eq(int(sizes.get("beds", 0)), Rules.BEDS_ACTIVE_MAX)
	var player_3d := runtime.get_voice_3d(0) as AudioStreamPlayer3D
	assert_is_not_null(player_3d)
	assert_eq(player_3d.attenuation_model, AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE)
	assert_in_delta(player_3d.max_db, 0.0, 0.001)
	assert_in_delta(player_3d.panning_strength, 1.0, 0.001)
	assert_eq(player_3d.doppler_tracking, AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED)
	assert_eq(player_3d.area_mask, 2)
	assert_in_delta(player_3d.attenuation_filter_cutoff_hz, 4800.0, 0.01)
	assert_in_delta(player_3d.attenuation_filter_db, -20.0, 0.01)

	_fill_3d_low(1000, 64, "melee.bayonet.stab", "weapon_melee")
	assert_eq(runtime.active_voice_counts().get("3d", 0), 64, "3D pool should fill to 64")
	if runtime.get("_last_played_ms") is Dictionary:
		(runtime.get("_last_played_ms") as Dictionary).clear()
	var high: Dictionary = runtime.play_at("melee.bayonet.stab", Vector3(5.0, 0.0, 0.0), {"now_ms": 1000, "seed": 1})
	assert_true(bool(high.get("played", false)), "priority event should steal a slot: %s" % str(high))
	assert_true(bool(high.get("stolen", false)), "pool steal should be reported")
	assert_greater_equal(int(runtime.stats().get("stolen", 0)), 1)
	assert_eq(runtime.active_voice_counts().get("3d", 0), 64)

	runtime.stop_all_voices()
	runtime.reset_stats()
	var fire_cap: int = int((_event("weapon.smle.fire.close") as Dictionary).get("concurrency_cap", 4))
	for i in 8:
		if runtime.get("_last_played_ms") is Dictionary:
			(runtime.get("_last_played_ms") as Dictionary).clear()
		runtime.play_at("weapon.smle.fire.close", Vector3(5.0, 0.0, 0.0), {"now_ms": 4000, "seed": i})
	var cap_result: Dictionary = runtime.stats()
	assert_less_equal(int(cap_result.get("active_3d", 0)), fire_cap, "per-event concurrency cap 4")
	assert_greater_equal(int(cap_result.get("dropped_cap", 0)), 8 - fire_cap, "extra shots dropped by cap")

	runtime.stop_all_voices()
	runtime.reset_stats()
	_fill_3d_low(8000, 64)
	assert_eq(runtime.active_total(), 64)
	var ui_events := ["ui.paper.rustle", "ui.wood.click", "ui.metal.click", "ui.leather.pouch", "ui.typewriter.key", "ui.field_telephone"]
	var ui_played := 0
	for ui_event in ui_events:
		if runtime.get("_last_played_ms") is Dictionary:
			(runtime.get("_last_played_ms") as Dictionary).clear()
		var ui_res: Dictionary = runtime.play_event(ui_event, {"now_ms": 8000, "seed": 3})
		if bool(ui_res.get("played", false)):
			ui_played += 1
	assert_eq(ui_played, Rules.category_concurrency_cap("ui_foley"), "UI foley category cap limits concurrent cues")
	assert_eq(runtime.active_voice_counts().get("2d", 0), Rules.category_concurrency_cap("ui_foley"), "UI foley cap occupies 2D pool")
	for i in 6:
		runtime.play_event("weapon.smle.fire.close", {"now_ms": 8000, "seed": i})
	for i in 6:
		runtime.play_event("weapon.pistol.fire.close", {"now_ms": 8000, "seed": 10 + i})
	var global_stats: Dictionary = runtime.stats()
	assert_less_equal(int(global_stats.get("active_total", 0)), Rules.CONCURRENT_STREAMS_MAX, "global stream cap <= 80")
	assert_less(int(global_stats.get("active_total", 0)), Rules.CONCURRENT_STREAMS_MAX + 1)
	assert_greater_equal(int(global_stats.get("dropped_cap", 0)), 2, "overflow dropped by caps")
	assert_less(int(global_stats.get("active_2d", 0)), Rules.VOICES_2D_MAX + 1)
	assert_less(int(global_stats.get("active_3d", 0)), Rules.VOICES_3D_MAX + 1)


func test_distance_tiers_max_distance_far_stop_and_listener_smoothing():
	var remote := "weapon.gew98.fire.close"
	var near: Dictionary = runtime.play_at(remote, Vector3(30.0, 0.0, 0.0), {"now_ms": 1000, "seed": 1, "skip_occlusion": true})
	var mid: Dictionary = runtime.play_at(remote, Vector3(100.0, 0.0, 0.0), {"now_ms": 1200, "seed": 2, "skip_occlusion": true})
	var far: Dictionary = runtime.play_at(remote, Vector3(250.0, 0.0, 0.0), {"now_ms": 1400, "seed": 3, "skip_occlusion": true})
	var beyond: Dictionary = runtime.play_at(remote, Vector3(900.0, 0.0, 0.0), {"now_ms": 1600, "seed": 4, "skip_occlusion": true})
	assert_eq(str(near.get("tier", "")), "near")
	assert_eq(str(mid.get("tier", "")), "mid")
	assert_eq(str(far.get("tier", "")), "far")
	assert_true(bool(near.get("played", false)))
	assert_true(bool(mid.get("played", false)))
	assert_true(bool(far.get("played", false)))
	assert_false(bool(beyond.get("played", true)))
	assert_eq(str(beyond.get("reason", "")), "beyond_max_distance")
	var bed_merge: Dictionary = runtime.play_at("weapon.smle.fire.far", Vector3(850.0, 0.0, 0.0), {"now_ms": 1000, "skip_occlusion": true})
	assert_false(bool(bed_merge.get("played", true)))
	assert_eq(str(bed_merge.get("reason", "")), "distance_bed_merge")
	assert_greater_equal(int(runtime.stats().get("dropped_far", 0)), 2)
	var voice := runtime.get_voice_3d(int(near.get("player_index", 0))) as AudioStreamPlayer3D
	assert_is_not_null(voice)
	assert_in_delta(voice.max_distance, 700.0, 0.01)
	assert_in_delta(voice.unit_size, 7.0, 0.01)
	assert_eq(voice.bus, "SFX.Weapons")

	runtime.stop_all_voices()
	var foot: Dictionary = runtime.play_at("footstep.mud.walk", Vector3(20.0, 0.0, 0.0), {"now_ms": 3000, "seed": 5})
	assert_true(bool(foot.get("played", false)))
	var stopped: int = runtime.stop_far_emitters(Vector3(200.0, 0.0, 0.0))
	assert_greater_equal(stopped, 1, "far footstep emitter should stop")
	assert_eq(runtime.active_voice_counts().get("3d", 0), 0)

	var foot2: Dictionary = runtime.play_at("footstep.mud.walk", Vector3(20.0, 0.0, 0.0), {"now_ms": 4000, "seed": 6})
	assert_true(bool(foot2.get("played", false)))
	var listener := AudioListener3D.new()
	runtime.attach_listener(listener, false)
	runtime.listener_smoothing_speed_m_s = 4.0
	var moved: Vector3 = runtime.update_listener(Vector3(100.0, 0.0, 0.0), 0.1)
	assert_in_delta(moved.x, 0.4, 0.001, "listener smoothing moves at 4 m/s for 0.1s")
	assert_in_delta(listener.position.x, 0.4, 0.001)
	var basis := Basis(Vector3.UP, 0.35)
	var settled: Vector3 = runtime.update_listener(Vector3(100.0, 0.0, 0.0), 100.0, basis)
	assert_in_delta(settled.x, 100.0, 0.001)
	assert_in_delta(listener.transform.basis.x.x, basis.x.x, 0.001)
	assert_greater_equal(int(runtime.stats().get("stopped_far", 0)), 2, "listener update should stop far emitter")
	assert_eq(runtime.active_voice_counts().get("3d", 0), 0)
	runtime.attach_listener(null, false)
	listener.free()


func test_soft_mix_manifest_standards_and_atmospheric_intervals():
	var standards_path := "res://docs/design/ww1_standards.json"
	assert_true(FileAccess.file_exists(standards_path))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(standards_path))
	assert_true(parsed is Dictionary)
	var std_data: Dictionary = parsed as Dictionary
	var audio_std: Dictionary = std_data["audio"] as Dictionary
	var mix: Dictionary = audio_std["mix_profile"] as Dictionary
	for top in ["Master", "Music", "SFX", "Ambient", "UI"]:
		var key: String = str(top).to_lower() + "_trim_db"
		assert_in_delta(Rules.bus_mix_trim_db(top), float(mix[key]), 0.001, "rules trim matches standards for %s" % top)
		assert_less(float(mix[key]), 0.0)
	var sub: Dictionary = mix["bus_trims_db"] as Dictionary
	for bus_name in sub.keys():
		var bd: Dictionary = {}
		for desk in runtime.describe_buses():
			var d: Dictionary = desk as Dictionary
			bd[str(d.get("name", ""))] = d
		assert_in_delta(float((bd[bus_name] as Dictionary).get("volume_db", 0.0)), float(sub[bus_name]), 0.01, "manifest bus trim %s" % str(bus_name))
	assert_in_delta(Rules.MISSION_EVENT_TRIM_DB, float(mix["mission_event_trim_db"]), 0.001)
	assert_in_delta(float(Rules.DISTANT_ARTILLERY_FIRST_DELAY_S[0]), float((mix["distant_artillery_first_delay_s"] as Array)[0]), 0.001)
	assert_in_delta(float(Rules.DISTANT_ARTILLERY_INTERVAL_S[1]), float((mix["distant_artillery_interval_s"] as Array)[1]), 0.001)
	assert_in_delta(float(Rules.DISTANT_BATTLE_INTERVAL_S[1]), float((mix["distant_battle_interval_s"] as Array)[1]), 0.001)
	assert_in_delta(float(Rules.BARRAGE_AUDIO_INTERVAL_S[0]), float(mix["barrage_audio_min_interval_s"]), 0.001)
	var lp_keys: Array = (mix["lowpass_hz"] as Dictionary).keys()
	assert_true(lp_keys.has("SFX.DistantBattle"))
	assert_less_equal(float((mix["lowpass_hz"] as Dictionary).get("SFX.DistantBattle", 9999.0)), 1600.0)
	var limits := {
		"weapon_rifle": float(mix["max_weapon_event_volume_db"]),
		"weapon_pistol": float(mix["max_weapon_event_volume_db"]),
		"weapon_mg": float(mix["max_weapon_event_volume_db"]),
		"footstep": float(mix["max_foley_event_volume_db"]),
		"weapon_melee": -3.0,
		"mechanical_foley": float(mix["max_mechanical_event_volume_db"]),
		"gear": float(mix["max_gear_event_volume_db"]),
		"impact": float(mix["max_impact_event_volume_db"]),
		"explosion": float(mix["max_explosion_event_volume_db"]),
		"artillery": float(mix["max_artillery_event_volume_db"]),
		"ui_foley": float(mix["max_ui_event_volume_db"]),
		"detail_emitter": -4.0,
		"ambience_bed": -6.0,
	}
	var max_rand_vol: float = float(mix["max_event_random_volume_db"])
	var max_rand_pitch: float = float(mix["max_event_random_pitch_pct"])
	var checked_events := 0
	for ev_v in (runtime.manifest["events"] as Array):
		var ev: Dictionary = ev_v as Dictionary
		var cat: String = str(ev.get("category", ""))
		assert_has(limits, cat, "event category needs soft-mix limit: %s" % cat)
		assert_less_equal(float(ev.get("bus_volume_db", 0.0)), float(limits[cat]) + 0.001, "event %s gain trim" % str(ev.get("event_id", "")))
		assert_less_equal(absf(float(ev.get("random_volume_db", 0.0))), max_rand_vol + 0.001)
		assert_less_equal(absf(float(ev.get("random_pitch_pct", 0.0))), max_rand_pitch + 0.001)
		if str(ev.get("kind", "")) == "one_shot":
			assert_greater(float(Rules.event_cooldown_ms(ev)), 0.0, "one-shot %s needs cooldown/debounce" % str(ev.get("event_id", "")))
		checked_events += 1
	assert_eq(checked_events, 65)
	for cat in ["footstep", "gear", "mechanical_foley", "ui_foley", "impact", "weapon_rifle", "artillery"]:
		assert_greater(float(Rules.default_cooldown_ms({"category": cat})), 0.0, "default cooldown for %s" % cat)
	# Beds stay in the manifest for future packs but are trimmed/low and never active by default.
	assert_eq(runtime.active_bed_events().size(), 0)
	assert_eq(runtime.active_bed_player_count(), 0)
	# Deterministic atmospheric cadence helpers stay in bounds, vary, and replay identically.
	var a1: float = Rules.atmospheric_interval(1916, 0, 11, 8.0, 16.0)
	var a2: float = Rules.atmospheric_interval(1916, 0, 11, 8.0, 16.0)
	assert_in_delta(a1, a2, 0.0001)
	assert_true(a1 >= 8.0 and a1 <= 16.0)
	var seen: Dictionary = {}
	for seq in range(24):
		var v: float = Rules.atmospheric_interval(1916, seq, 11, 8.0, 16.0)
		assert_true(v >= 8.0 and v <= 16.0)
		seen[snappedf(v, 0.01)] = true
	assert_greater(seen.size(), 8, "artillery intervals should be randomized")
	var feel_std: Dictionary = std_data["weapon_feel"] as Dictionary
	assert_less_equal(float(feel_std["ads_screen_offset_max_pct_viewport"]), 2.0)
	assert_less(float(feel_std["hip_forward_yaw_max_deg"]), 5.0)


func test_logical_layers_variants_seeded_determinism_and_cooldown():
	var logical: Dictionary = runtime.play_at("weapon.smle.fire", Vector3(10.0, 0.0, 0.0), {"seed": 42, "now_ms": 1000, "skip_occlusion": true})
	assert_true(bool(logical.get("played", false)))
	assert_true(bool(logical.get("logical", false)))
	assert_eq(str(logical.get("tier", "")), "near")
	var layers: Array = logical.get("layers", [])
	assert_eq(layers.size(), 2, "near fire layer should include close core + tail")
	var layer_ids: Array[String] = []
	for layer in layers:
		layer_ids.append(str((layer as Dictionary).get("event_id", "")))
	assert_has(layer_ids, "weapon.smle.fire.close")
	assert_has(layer_ids, "weapon.smle.fire.tail")
	assert_true(bool((layers[0] as Dictionary).get("played", false)))
	assert_true(bool((layers[1] as Dictionary).get("played", false)))
	assert_eq(str((layers[0] as Dictionary).get("mode", "")), "3d")
	assert_eq(str((layers[1] as Dictionary).get("mode", "")), "2d", "max_distance=0 tail layer is local 2D")
	assert_has(_event("weapon.smle.fire.close").get("variants", []), str((layers[0] as Dictionary).get("variant", "")))

	runtime.stop_all_voices()
	var mech: Dictionary = runtime.play_event("weapon.smle.fire", {"seed": 7, "mechanical": true, "now_ms": 2000})
	assert_true(bool(mech.get("played", false)))
	var mech_layers: Array = mech.get("layers", [])
	assert_eq(mech_layers.size(), 3, "near fire + mechanical layer")
	var mech_ids: Array[String] = []
	for layer in mech_layers:
		mech_ids.append(str((layer as Dictionary).get("event_id", "")))
	assert_has(mech_ids, "weapon.smle.bolt.cycle")

	runtime.stop_all_voices()
	var a: Dictionary = runtime.play_at("weapon.gew98.fire.close", Vector3(10.0, 0.0, 0.0), {"seed": 99, "now_ms": 3000, "skip_occlusion": true})
	runtime.stop_all_voices()
	var b: Dictionary = runtime.play_at("weapon.gew98.fire.close", Vector3(10.0, 0.0, 0.0), {"seed": 99, "now_ms": 4000, "skip_occlusion": true})
	assert_eq(str(a.get("variant", "")), str(b.get("variant", "")), "same seed picks same variant")
	assert_in_delta(float(a.get("pitch_scale", 0.0)), float(b.get("pitch_scale", 0.0)), 0.0001)
	assert_in_delta(float(a.get("volume_db", 0.0)), float(b.get("volume_db", 0.0)), 0.0001)
	assert_greater_equal(float(a.get("pitch_scale", 0.0)), 0.985)
	assert_less_equal(float(a.get("pitch_scale", 0.0)), 1.015)
	assert_greater_equal(float(a.get("volume_db", 0.0)), -1.001)
	assert_less_equal(float(a.get("volume_db", 0.0)), 1.001)
	var variants_seen: Dictionary = {}
	for seed_value in range(20):
		runtime.stop_all_voices()
		var roll: Dictionary = runtime.play_at("weapon.gew98.fire.close", Vector3(10.0, 0.0, 0.0), {"seed": seed_value, "now_ms": 5000 + seed_value, "skip_occlusion": true})
		variants_seen[str(roll.get("variant", ""))] = true
	assert_greater(variants_seen.size(), 1, "seed should select among multiple variants")

	runtime.stop_all_voices()
	var first: Dictionary = runtime.play_at("detail.drip", Vector3(8.0, 0.0, 0.0), {"now_ms": 10000})
	assert_true(bool(first.get("played", false)))
	var blocked: Dictionary = runtime.play_at("detail.drip", Vector3(8.0, 0.0, 0.0), {"now_ms": 10100})
	assert_false(bool(blocked.get("played", true)))
	assert_eq(str(blocked.get("reason", "")), "cooldown")
	assert_greater_equal(int(runtime.stats().get("dropped_cooldown", 0)), 1)
	var later: Dictionary = runtime.play_at("detail.drip", Vector3(8.0, 0.0, 0.0), {"now_ms": 11500})
	assert_true(bool(later.get("played", false)), "cooldown expires after 1500ms")

	var ui: Dictionary = runtime.play_event("ui.wood.click", {"seed": 1, "now_ms": 12000})
	assert_true(bool(ui.get("played", false)))
	assert_eq(str(ui.get("mode", "")), "2d")
	assert_eq(str(ui.get("bus", "")), "UI")


func test_footstep_surface_dispatch_and_fallback_map():
	var now_ms := 1000
	for surface in ["mud", "duckboard", "gravel", "rubble", "water"]:
		var result: Dictionary = runtime.play_footstep(surface, Vector3(2.5, 0.0, 0.0), {"now_ms": now_ms, "seed": 11})
		now_ms += 100
		assert_true(bool(result.get("played", false)), "footstep %s should play" % surface)
		assert_eq(str(result.get("event_id", "")), "footstep.%s.walk" % surface)
		assert_eq(str(result.get("surface", "")), surface)
		assert_eq(str(result.get("bus", "")), "SFX.Foley")
		assert_true(str(result.get("variant", "")).contains("/footsteps/%s_" % surface), "surface-specific variant")
	var fallback_cases := {
		"mud_wet": "mud",
		"duckboard_planks": "duckboard",
		"wood_trench": "duckboard",
		"gravel": "gravel",
		"rubble_stone": "rubble",
		"puddle": "water",
		"trench_soil": "mud",
		"unknown_surface": "mud",
	}
	for key in fallback_cases.keys():
		assert_eq(Rules.surface_fallback(str(key)), str(fallback_cases[key]), "fallback for %s" % str(key))
		assert_eq(Rules.footstep_event_id(str(key)), "footstep.%s.walk" % str(fallback_cases[key]))
	var fallback_result: Dictionary = runtime.play_footstep("wood_trench", Vector3(2.5, 0.0, 0.0), {"now_ms": 3000})
	assert_eq(str(fallback_result.get("surface", "")), "duckboard")
	assert_eq(str(fallback_result.get("event_id", "")), "footstep.duckboard.walk")
	var local_result: Dictionary = runtime.play_footstep("puddle", Vector3.ZERO, {"now_ms": 3200, "local_2d": true})
	assert_eq(str(local_result.get("mode", "")), "2d")
	assert_eq(str(local_result.get("event_id", "")), "footstep.water.walk")


func test_whiz_crack_closest_approach_and_delayed_boom():
	assert_in_delta(Rules.boom_delay_s(300.0), 300.0 / 343.0, 0.0001)
	assert_in_delta(Rules.boom_delay_s(-10.0), 0.0, 0.0001)
	var listener := Vector3.ZERO
	var origin := Vector3(3.0, 0.0, 120.0)
	var velocity := Vector3(0.0, 0.0, -600.0)
	var t_closest := Rules.closest_approach_time(listener, origin, velocity)
	var d_closest := Rules.closest_approach_distance(listener, origin, velocity, t_closest)
	assert_in_delta(t_closest, 0.2, 0.001)
	assert_in_delta(d_closest, 3.0, 0.01)

	runtime.clock_ms_override = 3000
	var result: Dictionary = runtime.play_whiz_crack(origin, velocity, listener, {"max_closest_approach_m": 5.0, "seed": 17})
	assert_true(bool(result.get("played", false)), "crack should play for close pass")
	assert_in_delta(float(result.get("closest_approach_s", 0.0)), 0.2, 0.001)
	assert_in_delta(float(result.get("closest_approach_m", 0.0)), 3.0, 0.01)
	assert_in_delta(float((result.get("crack_position", Vector3.ZERO) as Vector3).length()), 3.0, 0.01)
	assert_in_delta(float(result.get("boom_delay_s", 0.0)), origin.distance_to(listener) / 343.0, 0.001)
	assert_true(bool(result.get("boom_scheduled", false)))
	assert_eq(runtime.pending_delayed_count(), 1)
	assert_greater_equal(int(runtime.stats().get("whiz_played", 0)), 1)
	var boom_at := int(result.get("boom_at_ms", 0))
	assert_eq(boom_at, 3000 + int(round(origin.distance_to(listener) / 343.0 * 1000.0)))
	assert_eq(runtime.process_delayed_events(boom_at - 1), 0)
	assert_eq(runtime.pending_delayed_count(), 1)
	assert_eq(runtime.process_delayed_events(boom_at), 1)
	assert_eq(runtime.pending_delayed_count(), 0)
	assert_greater_equal(int(runtime.stats().get("delayed_played", 0)), 1)
	runtime.clock_ms_override = 6000
	var miss: Dictionary = runtime.play_whiz_crack(Vector3(50.0, 0.0, 100.0), velocity, listener, {"max_closest_approach_m": 5.0})
	assert_false(bool(miss.get("played", true)))
	assert_eq(str(miss.get("reason", "")), "miss_distance")
	assert_false(bool(miss.get("boom_scheduled", true)))
	assert_eq(runtime.pending_delayed_count(), 0)
	assert_greater_equal(int(runtime.stats().get("whiz_missed", 0)), 1)
	var zero_velocity: Dictionary = runtime.play_whiz_crack(Vector3(0.0, 0.0, 100.0), Vector3.ZERO, listener, {"max_closest_approach_m": 5.0})
	assert_false(bool(zero_velocity.get("played", true)))
	assert_eq(str(zero_velocity.get("reason", "")), "miss_distance")


func test_occlusion_raycast_budget_and_lpf_bus_routing():
	runtime.occlusion_raycaster = func(_from_pos: Vector3, _to_pos: Vector3) -> bool:
		return true
	runtime.clear_occlusion_budget()
	runtime.reset_stats()
	var allowed := 0
	var denied := 0
	for i in 45:
		var response: Dictionary = runtime.request_occlusion_ray(Vector3.ZERO, Vector3(10.0, 0.0, 0.0), null, 5000)
		if bool(response.get("allowed", false)):
			allowed += 1
		else:
			denied += 1
	assert_eq(allowed, Rules.OCCLUSION_RAYCASTS_PER_SECOND_MAX)
	assert_eq(denied, 5)
	assert_eq(int(runtime.stats().get("occlusion_rays", 0)), 40)
	assert_eq(int(runtime.stats().get("occlusion_budget_denied", 0)), 5)
	var after_window: Dictionary = runtime.request_occlusion_ray(Vector3.ZERO, Vector3(10.0, 0.0, 0.0), null, 6001)
	assert_true(bool(after_window.get("allowed", false)), "budget window slides after 1s")
	assert_true(bool(after_window.get("occluded", false)))

	runtime.clear_occlusion_budget()
	runtime.reset_stats()
	var blocked_play: Dictionary = runtime.play_at("weapon.smle.fire.close", Vector3(10.0, 0.0, 0.0), {"now_ms": 7000, "seed": 3})
	assert_true(bool(blocked_play.get("played", false)))
	assert_true(bool(blocked_play.get("occluded", false)))
	assert_eq(str(blocked_play.get("bus", "")), "Occluded", "occluded voice routes to low-pass bus")
	assert_greater_equal(int(runtime.stats().get("occluded_routed", 0)), 1)
	runtime.occlusion_raycaster = func(_from_pos: Vector3, _to_pos: Vector3) -> bool:
		return false
	runtime.clear_occlusion_budget()
	var open_play: Dictionary = runtime.play_at("weapon.smle.fire.close", Vector3(10.0, 0.0, 0.0), {"now_ms": 7100, "seed": 4})
	assert_true(bool(open_play.get("played", false)))
	assert_false(bool(open_play.get("occluded", true)))
	assert_eq(str(open_play.get("bus", "")), "SFX.Weapons")
	runtime.occlusion_raycaster = func(_from_pos: Vector3, _to_pos: Vector3) -> bool:
		return true
	runtime.clear_occlusion_budget()
	runtime.reset_stats()
	var no_raycast_event: Dictionary = runtime.play_at("detail.drip", Vector3(10.0, 0.0, 0.0), {"now_ms": 7200})
	assert_true(bool(no_raycast_event.get("played", false)))
	assert_false(bool(no_raycast_event.get("occluded", true)))
	assert_eq(str(no_raycast_event.get("bus", "")), "Ambient.Emitters")
	assert_eq(int(runtime.stats().get("occlusion_rays", 0)), 0, "occlusion_policy=none must not raycast")
	var forced: Dictionary = runtime.play_at("detail.wood_creak", Vector3(10.0, 0.0, 0.0), {"now_ms": 7300, "occluded": true})
	assert_eq(str(forced.get("bus", "")), "Occluded")


func test_ambient_bed_profile_cap_and_crossfade():
	var child_count_before := runtime.get_child_count()
	runtime.clock_ms_override = 1000
	var profile := {
		"wind_open": 1.0,
		"rain": 0.8,
		"distant_rumble": 0.5,
		"drip": 0.4,
		"fire_crackle": 0.3,
		"rats_flies": 0.2,
	}
	var summary: Dictionary = runtime.set_ambient_profile(profile, false)
	var selected: Array = summary.get("selected", [])
	assert_eq(selected.size(), Rules.BEDS_ACTIVE_MAX, "only 5 beds active")
	assert_has(selected, "ambience.wind_open")
	assert_has(selected, "ambience.rain")
	assert_has(selected, "ambience.distant_rumble")
	assert_has(selected, "ambience.drip")
	assert_has(selected, "ambience.fire_crackle")
	assert_does_not_have(selected, "ambience.rats_flies")
	assert_eq(runtime.active_bed_events().size(), 5)
	assert_in_delta(float(runtime.bed_gains().get("ambience.wind_open", -1.0)), 0.0, 0.001)
	runtime.advance_fades(0.75)
	var gains: Dictionary = runtime.bed_gains()
	assert_in_delta(float(gains.get("ambience.wind_open", 0.0)), 0.5, 0.01)
	assert_in_delta(float(gains.get("ambience.rain", 0.0)), 0.5, 0.01)
	assert_in_delta(float(gains.get("ambience.fire_crackle", 0.0)), 0.3, 0.01, "gain clamps to target")
	assert_eq(runtime.active_bed_player_count(), 5)
	var bed_player := runtime.get_bed_player(0) as AudioStreamPlayer
	assert_is_not_null(bed_player)
	assert_eq(bed_player.bus, "Ambient.Beds")
	assert_true(bed_player.stream is AudioStreamOggVorbis, "beds play stereo OGG loops")
	if bed_player.stream is AudioStreamOggVorbis:
		assert_true((bed_player.stream as AudioStreamOggVorbis).loop)
	assert_eq(runtime.get_child_count(), child_count_before, "bed players are pre-created")

	var immediate: Dictionary = runtime.set_ambient_profile({"wind_open": 1.0, "ambience.rain": 0.5}, true)
	assert_eq((immediate.get("selected", []) as Array).size(), 2)
	assert_eq(runtime.active_bed_events().size(), 2)
	var immediate_gains: Dictionary = runtime.bed_gains()
	assert_in_delta(float(immediate_gains.get("ambience.wind_open", 0.0)), 1.0, 0.001)
	assert_in_delta(float(immediate_gains.get("ambience.rain", 0.0)), 0.5, 0.001)
	assert_eq(runtime.active_bed_player_count(), 2)

	var mixed: Dictionary = runtime.set_ambient_profile({"wind_open": 0.2, "rain": 1.0}, true)
	assert_eq((mixed.get("selected", []) as Array).size(), 2)
	runtime.set_ambient_profile({"wind_open": 1.0}, false)
	runtime.advance_fades(0.15)
	var mid_gains: Dictionary = runtime.bed_gains()
	assert_in_delta(float(mid_gains.get("ambience.wind_open", 0.0)), 0.3, 0.01)
	assert_in_delta(float(mid_gains.get("ambience.rain", 0.0)), 0.9, 0.01)
	runtime.advance_fades(5.0)
	assert_eq(runtime.active_bed_events().size(), 1)
	assert_does_not_have(runtime.bed_gains(), "ambience.rain")
	var empty: Dictionary = runtime.set_ambient_profile({"unknown_bed": 1.0}, true)
	assert_eq((empty.get("selected", []) as Array).size(), 0)
	assert_eq(runtime.active_bed_events().size(), 0)
	assert_eq(runtime.active_bed_player_count(), 0)
	assert_eq(runtime.get_child_count(), child_count_before)


func test_detail_emitters_cap_and_crossfade():
	runtime.clock_ms_override = 2000
	var events := ["detail.drip", "detail.wood_creak", "detail.rat", "detail.field_telephone"]
	var emitters: Array = []
	for i in 10:
		emitters.append({
			"id": "emitter_%d" % i,
			"event_id": events[i % events.size()],
			"position": Vector3(float(i) * 2.0, 0.0, 0.0),
			"interval_s": 4.0,
			"phase_s": 0.0,
		})
	emitters.append({"id": "bad_event", "event_id": "not.real", "position": Vector3.ZERO})
	var active: Array = runtime.set_detail_emitters(emitters, Vector3.ZERO)
	assert_eq(active.size(), Rules.DETAIL_EMITTERS_MAX, "detail emitters capped at 8")
	assert_has(active, "emitter_0")
	assert_has(active, "emitter_7")
	assert_does_not_have(active, "emitter_8")
	assert_eq(runtime.active_detail_emitter_ids().size(), 8)
	assert_eq(runtime.detail_emitter_gains().size(), 10)
	assert_in_delta(float(runtime.detail_emitter_gains().get("emitter_0", 1.0)), 0.0, 0.001)
	var update: Dictionary = runtime.update_detail_emitters(Vector3.ZERO, 0.25, 2000)
	assert_eq((update.get("active", []) as Array).size(), 8)
	assert_in_delta(float((update.get("gains", {}) as Dictionary).get("emitter_0", 0.0)), 0.5, 0.01)
	assert_greater_equal(int(update.get("triggered", 0)), 1)
	assert_greater_equal(int(runtime.stats().get("detail_triggers", 0)), 1)
	var moved: Dictionary = runtime.update_detail_emitters(Vector3(18.0, 0.0, 0.0), 0.25, 2500)
	assert_eq((moved.get("active", []) as Array).size(), 8, "still at most 8 active after listener moves")
	assert_has((moved.get("active", []) as Array), "emitter_9")
	assert_less(float((moved.get("gains", {}) as Dictionary).get("emitter_0", 1.0)), 0.1)
	assert_greater(float((moved.get("gains", {}) as Dictionary).get("emitter_9", 0.0)), 0.4)
	var stopped: int = runtime.stop_detail_emitters()
	assert_eq(stopped, 10, "only valid detail defs are stored")
	assert_eq(runtime.active_detail_emitter_ids().size(), 0)
	assert_eq(runtime.detail_emitter_gains().size(), 0)


func test_reverb_zones_from_manifest_and_area_helpers():
	var names: Array[String] = runtime.zone_names()
	assert_has(names, "open")
	assert_has(names, "trench")
	assert_has(names, "dugout")
	assert_has(names, "ruins")
	var trench: Dictionary = runtime.zone_spec("trench")
	assert_eq(str(trench.get("reverb_bus", "")), "Reverb_Trench")
	assert_in_delta(float(trench.get("amount", 0.0)), 0.22, 0.001)
	assert_eq(str(trench.get("bus", "")), "World")
	var open: Dictionary = runtime.zone_spec("open")
	assert_eq(str(open.get("reverb_bus", "x")), "")
	assert_in_delta(float(open.get("amount", 1.0)), 0.0, 0.001)
	assert_eq(runtime.zone_spec("not_a_zone").size(), 0)
	var area: Area3D = runtime.create_reverb_zone("dugout", Vector3(10.0, 4.0, 10.0), Vector3(1.0, 2.0, 3.0))
	assert_is_not_null(area)
	assert_eq(area.collision_layer, 2)
	assert_true(area.reverb_bus_enabled)
	assert_eq(area.reverb_bus_name, "Reverb_Dugout")
	assert_in_delta(area.reverb_bus_amount, 0.32, 0.001)
	assert_true(area.audio_bus_override)
	assert_eq(area.audio_bus_name, "World")
	assert_eq(area.get_child_count(), 1)
	var shape := area.get_child(0) as CollisionShape3D
	assert_is_not_null(shape)
	assert_true(shape.shape is BoxShape3D)
	if shape.shape is BoxShape3D:
		assert_eq((shape.shape as BoxShape3D).size, Vector3(10.0, 4.0, 10.0))
	area.free()
	var manual := Area3D.new()
	assert_true(runtime.configure_reverb_zone(manual, "trench"))
	assert_eq(manual.reverb_bus_name, "Reverb_Trench")
	assert_in_delta(manual.reverb_bus_amount, 0.22, 0.001)
	assert_true(runtime.configure_reverb_zone(manual, "open"))
	assert_false(manual.reverb_bus_enabled)
	assert_true(manual.audio_bus_override)
	assert_eq(manual.audio_bus_name, "World")
	assert_false(runtime.configure_reverb_zone(manual, "missing"))
	manual.free()
	assert_is_null(runtime.create_reverb_zone("missing"))


func test_perceptual_volume_settings_ducking_and_music_transitions():
	assert_in_delta(Rules.perceptual_volume_db(100.0), 0.0, 0.0001)
	assert_in_delta(Rules.perceptual_volume_db(50.0), -15.0, 0.0001)
	assert_in_delta(Rules.perceptual_volume_db(0.0), -60.0, 0.0001)
	assert_in_delta(Rules.perceptual_volume_db(80.0), -2.4, 0.0001)
	assert_in_delta(Rules.perceptual_volume_db(150.0), 0.0, 0.0001)
	var saved: Dictionary = runtime.apply_settings(Rules.default_settings())
	assert_in_delta(float(saved.get("master_volume", 0.0)), 80.0, 0.001)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")), Rules.perceptual_volume_db(80.0) + Rules.bus_mix_trim_db("Master"), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), Rules.perceptual_volume_db(55.0) + Rules.bus_mix_trim_db("Music"), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), Rules.perceptual_volume_db(85.0) + Rules.bus_mix_trim_db("SFX"), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient")), Rules.perceptual_volume_db(65.0) + Rules.bus_mix_trim_db("Ambient"), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")), Rules.perceptual_volume_db(70.0) + Rules.bus_mix_trim_db("UI"), 0.01)
	assert_in_delta(Rules.bus_mix_trim_db("Master"), -2.0, 0.001)
	assert_in_delta(Rules.bus_mix_trim_db("SFX"), -4.0, 0.001)
	assert_in_delta(Rules.bus_mix_trim_db("Ambient"), -12.0, 0.001)
	assert_in_delta(Rules.bus_mix_trim_db("UI"), -8.0, 0.001)
	var old_master: float = Rules.perceptual_volume_db(80.0)
	assert_less(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")), old_master - 1.5, "soft mix master trim")
	for bus_name in Rules.TOP_LEVEL_BUSES:
		assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus_name)), "%s unmuted" % bus_name)

	var full := {"master_volume": 100.0, "music_volume": 100.0, "sfx_volume": 100.0, "ambient_volume": 100.0, "ui_volume": 100.0, "muted": false}
	runtime.apply_settings(full)
	assert_in_delta(runtime.set_category_volume("sfx", 50.0), -15.0, 0.0001)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), -15.0 + Rules.bus_mix_trim_db("SFX"), 0.01)
	assert_true(runtime.set_category_muted("SFX", true))
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	assert_true(runtime.set_category_muted("SFX", false))
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	assert_false(runtime.set_category_muted("not_a_category", true))
	assert_in_delta(runtime.set_category_volume("not_a_category", 50.0), Rules.SILENT_DB, 0.001)
	runtime.set_muted(true)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")))
	assert_true(bool(runtime.current_settings().get("muted", false)))
	runtime.set_muted(false)
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")))
	runtime.set_category_volume("sfx", 100.0)

	runtime.set_paused(true)
	assert_true(runtime.is_paused_ducked())
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), Rules.bus_mix_trim_db("SFX") + linear_to_db(Rules.PAUSE_DUCK_LINEAR), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")), Rules.bus_mix_trim_db("UI"), 0.01)
	runtime.set_window_focused(false)
	assert_true(runtime.is_window_focus_ducked())
	assert_in_delta(
		AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")),
		Rules.bus_mix_trim_db("SFX") + linear_to_db(Rules.PAUSE_DUCK_LINEAR * Rules.FOCUS_DUCK_LINEAR),
		0.01
	)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")), Rules.bus_mix_trim_db("UI") + linear_to_db(Rules.FOCUS_UI_DUCK_LINEAR), 0.01)
	runtime.set_window_focused(true)
	runtime.set_paused(false)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), Rules.bus_mix_trim_db("SFX"), 0.01)

	runtime.trigger_combat_duck(1.0, 0.2)
	runtime.advance_fades(0.05)
	assert_in_delta(runtime.combat_duck_value(), 1.0, 0.001)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), Rules.bus_mix_trim_db("Music") + Rules.COMBAT_DUCK_MUSIC_DB, 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient")), Rules.bus_mix_trim_db("Ambient") + Rules.COMBAT_DUCK_AMBIENT_DB, 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), Rules.bus_mix_trim_db("SFX"), 0.01)
	runtime.advance_fades(2.0)
	assert_in_delta(runtime.combat_duck_value(), 0.0, 0.001)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), Rules.bus_mix_trim_db("Music"), 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient")), Rules.bus_mix_trim_db("Ambient"), 0.01)

	assert_eq(runtime.set_music_state("combat", true), "combat")
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), Rules.bus_mix_trim_db("Music") + Rules.music_state_db("combat"), 0.01)
	runtime.set_music_gain_db(-2.0, 1.0, false)
	runtime.advance_fades(0.5)
	assert_in_delta(runtime.get_music_gain_db(), -3.0, 0.01)
	assert_in_delta(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), Rules.bus_mix_trim_db("Music") - 3.0, 0.01)
	runtime.advance_fades(1.0)
	assert_in_delta(runtime.get_music_gain_db(), -2.0, 0.01)
	assert_eq(runtime.set_music_state("unknown_state", true), "silent")
	assert_in_delta(runtime.get_music_gain_db(), Rules.SILENT_DB, 0.01)


func test_coop_event_payload_is_deterministic_cosmetic_only():
	var payload: Dictionary = Rules.coop_event_payload("weapon.smle.fire.close", Vector3(4.0, 1.0, -8.0), 12.5, 77)
	assert_eq(payload.size(), 4)
	assert_eq(str(payload.get("event_id", "")), "weapon.smle.fire.close")
	assert_eq(payload.get("origin", Vector3.ZERO), Vector3(4.0, 1.0, -8.0))
	assert_in_delta(float(payload.get("time_s", 0.0)), 12.5, 0.001)
	assert_eq(int(payload.get("seed", 0)), 77)
	var payload_again: Dictionary = Rules.coop_event_payload("weapon.smle.fire.close", Vector3(4.0, 1.0, -8.0), 12.5, 77)
	assert_eq(payload, payload_again)
	var with_extra := payload.duplicate(true)
	with_extra["authority"] = true
	with_extra["damage"] = 42
	var normalized: Dictionary = Rules.normalize_coop_event_payload(with_extra)
	assert_eq(normalized.size(), 4, "normalizer strips non-cosmetic fields")
	assert_false(normalized.has("authority"))
	assert_false(normalized.has("damage"))
	assert_eq(normalized, payload)
	var array_origin := {"event_id": "impact.mud", "origin": [1, 2, 3], "time_s": 2.0, "seed": 5}
	assert_eq(Rules.normalize_coop_event_payload(array_origin).get("origin", Vector3.ZERO), Vector3(1.0, 2.0, 3.0))
	assert_eq(Rules.normalize_coop_event_payload({}).size(), 0)
	assert_eq(Rules.normalize_coop_event_payload(null).size(), 0)
	assert_eq(Rules.normalize_coop_event_payload({"event_id": "x", "origin": "bad"}).size(), 0)

	runtime.clock_ms_override = 2000
	var played: Dictionary = runtime.play_event_from_payload(with_extra, {"skip_occlusion": true})
	assert_true(bool(played.get("played", false)))
	assert_eq(str(played.get("event_id", "")), "weapon.smle.fire.close")
	assert_eq(int(played.get("payload_seed", 0)), 77)
	runtime.stop_all_voices()
	var replay_a: Dictionary = runtime.play_event_from_payload(payload, {"skip_occlusion": true, "now_ms": 2100})
	runtime.stop_all_voices()
	var replay_b: Dictionary = runtime.play_event_from_payload(payload, {"skip_occlusion": true, "now_ms": 2200})
	assert_eq(str(replay_a.get("variant", "")), str(replay_b.get("variant", "")))
	var invalid: Dictionary = runtime.play_event_from_payload({"event_id": "", "origin": Vector3.ZERO})
	assert_false(bool(invalid.get("played", true)))
	assert_eq(str(invalid.get("reason", "")), "invalid_payload")
	var unknown: Dictionary = runtime.play_event_from_payload(Rules.coop_event_payload("not.real", Vector3.ZERO, 1.0, 2))
	assert_false(bool(unknown.get("played", true)))
	assert_eq(str(unknown.get("reason", "")), "unknown_event")


func test_limiter_stress_check_and_peak_meter_hooks():
	var limiter: Dictionary = runtime.limiter_config()
	assert_true(bool(limiter.get("present", false)))
	assert_true(bool(limiter.get("hard_cap_ok", false)))
	assert_in_delta(float(limiter.get("ceiling_db", 0.0)), -1.0, 0.001)
	var snapshot: Dictionary = runtime.peak_meter_snapshot()
	for key in ["bus", "bus_index", "left_db", "right_db", "ceiling_db", "within_ceiling", "dummy_driver_silent", "driver", "mix_rate_hz"]:
		assert_has(snapshot, key)
	assert_true(bool(snapshot.get("within_ceiling", false)))
	assert_in_delta(float(snapshot.get("ceiling_db", 0.0)), -1.0, 0.001)
	if str(snapshot.get("driver", "")) == "Dummy":
		assert_true(bool(snapshot.get("dummy_driver_silent", false)), "Dummy driver meters report silence")
	runtime.reset_stats()
	var stress: Dictionary = runtime.run_limiter_stress_check(30)
	assert_eq(int(stress.get("attempted", 0)), 30)
	assert_less_equal(int(stress.get("active", 999)), Rules.CONCURRENT_STREAMS_MAX)
	var stress_peak: Dictionary = stress.get("peak", {})
	assert_true(bool(stress_peak.get("within_ceiling", false)), "stress peak stays under limiter ceiling")
	assert_true(bool((stress.get("limiter", {}) as Dictionary).get("present", false)))
	assert_greater_equal(int(runtime.stats().get("played_3d", 0)) + int(runtime.stats().get("played_2d", 0)), 1)
	runtime.stop_all_voices()
	assert_eq(runtime.active_total(), 0)


func test_unknown_manifest_path_is_safe():
	var missing: Node = RuntimeScript.new()
	missing.auto_initialize = false
	var loaded: bool = missing.initialize("res://game/assets/ww1/audio/no_such_manifest.json")
	assert_false(loaded)
	assert_false(missing.manifest_loaded)
	assert_false(missing.initialize_error.is_empty())
	assert_greater(missing.manifest_errors().size(), 0)
	var result: Dictionary = missing.play_event("weapon.smle.fire.close")
	assert_false(bool(result.get("played", true)))
	assert_eq(str(result.get("reason", "")), "unknown_event")
	var preload_result: Dictionary = missing.preload_assets()
	assert_eq(int(preload_result.get("loaded", 0)), 0)
	assert_eq(int(preload_result.get("total", 0)), 0)
	assert_eq(missing.voice_pool_sizes().get("2d", 0), Rules.VOICES_2D_MAX)
	assert_eq(missing.voice_pool_sizes().get("3d", 0), Rules.VOICES_3D_MAX)
	missing.set_ambient_profile({"rain": 1.0}, true)
	assert_eq(missing.active_bed_events().size(), 0)
	missing.apply_settings({"sfx_volume": 42.0})
	missing.free()


func test_no_node_or_child_leaks_and_idempotent_initialize():
	var tree := Engine.get_main_loop() as SceneTree
	assert_is_not_null(tree)
	var root := tree.root
	var before := root.get_child_count()
	var standalone := RuntimeScript.new()
	standalone.auto_initialize = true
	root.add_child(standalone)
	if not standalone.manifest_loaded:
		standalone.initialize()
	assert_eq(root.get_child_count(), before + 1)
	assert_eq(standalone.get_child_count(), Rules.VOICES_2D_MAX + Rules.VOICES_3D_MAX + Rules.BEDS_ACTIVE_MAX)
	var child_count := standalone.get_child_count()
	var bus_count := AudioServer.bus_count
	assert_true(standalone.initialize())
	standalone.ensure_bus_graph()
	assert_eq(standalone.get_child_count(), child_count, "re-init/pools must not create nodes")
	assert_eq(AudioServer.bus_count, bus_count, "re-init must not create buses")
	for i in 30:
		standalone.play_at("weapon.gew98.fire.close", Vector3(float(i % 5) + 2.0, 0.0, 0.0), {"now_ms": 1000 + i, "seed": i, "skip_occlusion": true})
		standalone.play_event("ui.metal.click", {"now_ms": 1000 + i, "seed": i})
	standalone.set_ambient_profile({"wind_open": 0.5, "rain": 0.4}, true)
	standalone.set_detail_emitters([{"id": "d", "event_id": "detail.drip", "position": Vector3(4.0, 0.0, 0.0), "phase_s": 0.0}], Vector3.ZERO)
	standalone.update_detail_emitters(Vector3.ZERO, 0.5, 2000)
	standalone.play_whiz_crack(Vector3(0.0, 0.0, 60.0), Vector3(0.0, 0.0, -600.0), Vector3.ZERO)
	assert_eq(standalone.get_child_count(), child_count, "one-shots/beds must reuse pre-created nodes")
	standalone.stop_all_voices()
	standalone.clear_delayed_events()
	standalone.stop_detail_emitters()
	standalone.set_ambient_profile({}, true)
	standalone.free()
	assert_eq(root.get_child_count(), before, "freeing runtime must remove all child nodes")
