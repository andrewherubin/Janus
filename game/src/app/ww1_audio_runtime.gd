class_name WW1AudioRuntime
extends Node

## Production WW1 audio runtime module (additive; the legacy WW2
## AudioManager is untouched until the era switch wires this module in).
## Loads the committed WW1 audio manifest, applies the manifest bus graph,
## owns bounded 2D/3D voice pools, ambient bed/detail emitter managers,
## distance tiers, occlusion budget, listener helper, mixing/ducking settings
## and deterministic local event dispatch. Headless/Dummy-safe.

const Rules = preload("res://game/src/rules/ww1_audio_rules.gd")

const DEFAULT_FADE_BED_S := 1.5
const DEFAULT_FADE_DETAIL_S := 0.5
const DEFAULT_OCCLUSION_MASK := 1
const DEFAULT_ATTENUATION_FILTER_CUTOFF_HZ := 4800.0
const DEFAULT_ATTENUATION_FILTER_DB := -20.0
const PROTECTED_PRIORITY_2D := 100.0
const PROTECTED_PRIORITY_3D := 90.0
const STREAM_END_EPSILON := 0.001

var auto_initialize := true
var manifest_path := Rules.MANIFEST_PATH
var manifest: Dictionary = {}
var manifest_loaded := false
var initialize_error := ""

var bed_fade_s := DEFAULT_FADE_BED_S
var detail_fade_s := DEFAULT_FADE_DETAIL_S
var rng_seed := 0x57573141
var clock_ms_override := -1
var listener_position := Vector3.ZERO
var listener_basis := Basis.IDENTITY
var listener_smoothing_speed_m_s := 4.0
var occlusion_raycaster: Callable = Callable()

var _initialized := false
var _buses_configured := false
var _bus_errors: Array[String] = []
var _manifest_errors: Array[String] = []
var _events_by_id: Dictionary = {}
var _assets_by_path: Dictionary = {}
var _stream_cache: Dictionary = {}
var _failed_assets: Array[String] = []
var _rng := RandomNumberGenerator.new()

var _pool_2d: Array = []
var _pool_3d: Array = []
var _active_2d: Array = []
var _active_3d: Array = []
var _next_2d := 0
var _next_3d := 0

var _bed_players: Array = []
var _bed_slots: Array = []
var _beds: Dictionary = {}

var _detail_defs: Array = []
var _detail_gains: Dictionary = {}
var _detail_targets: Dictionary = {}
var _detail_next_ms: Dictionary = {}

var _delayed_events: Array = []
var _delayed_seq := 0
var _delayed_events_played := 0

var _settings: Dictionary = {}
var _category_muted: Dictionary = {}
var _paused := false
var _window_focused := true
var _combat_duck_amount := 1.0
var _combat_duck_value := 0.0
var _combat_duck_hold_s := 0.0
var _music_gain_target_db := 0.0
var _music_gain_current_db := 0.0
var _music_gain_rate_db_s := 0.0
var _music_state := "silent"

var _listener: AudioListener3D = null
var _last_played_ms: Dictionary = {}
var _occlusion_ray_times_ms: Array = []
var _zones: Dictionary = {}
var _stats: Dictionary = {}


func _ready() -> void:
	if auto_initialize and not _initialized:
		initialize()


func _exit_tree() -> void:
	for player in _pool_2d:
		if is_instance_valid(player) and (player as AudioStreamPlayer).playing:
			(player as AudioStreamPlayer).stop()
	for player_3d in _pool_3d:
		if is_instance_valid(player_3d) and (player_3d as AudioStreamPlayer3D).playing:
			(player_3d as AudioStreamPlayer3D).stop()
	for bed in _bed_players:
		if is_instance_valid(bed) and (bed as AudioStreamPlayer).playing:
			(bed as AudioStreamPlayer).stop()


func _init_stats() -> Dictionary:
	return {
		"played_2d": 0,
		"played_3d": 0,
		"layers_played": 0,
		"stolen": 0,
		"dropped_far": 0,
		"dropped_cap": 0,
		"dropped_priority": 0,
		"dropped_cooldown": 0,
		"dropped_unknown": 0,
		"dropped_missing": 0,
		"occluded_routed": 0,
		"occlusion_rays": 0,
		"occlusion_budget_denied": 0,
		"stopped_far": 0,
		"delayed_scheduled": 0,
		"delayed_played": 0,
		"whiz_played": 0,
		"whiz_missed": 0,
		"detail_triggers": 0,
		"bed_profile_sets": 0,
		"stolen_ids": [],
	}


func _ensure_initialized() -> void:
	if not _initialized:
		initialize()


func initialize(path: String = "") -> bool:
	if _initialized:
		return manifest_loaded
	_initialized = true
	if not path.is_empty():
		manifest_path = path
	_stats = _init_stats()
	_rng.seed = rng_seed
	_settings = Rules.normalize_settings({})
	load_manifest(manifest_path)
	ensure_bus_graph()
	_build_pools()
	_build_bed_players()
	if manifest_loaded:
		apply_settings(Rules.default_settings())
	else:
		_refresh_bus_levels()
	return manifest_loaded


func load_manifest(path: String) -> bool:
	manifest_loaded = false
	manifest = {}
	initialize_error = ""
	_manifest_errors.clear()
	_events_by_id.clear()
	_assets_by_path.clear()
	manifest_path = path
	if not FileAccess.file_exists(path):
		initialize_error = "manifest not found: %s" % path
		_manifest_errors.append(initialize_error)
		return false
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		initialize_error = "manifest unreadable or empty: %s" % path
		_manifest_errors.append(initialize_error)
		return false
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		initialize_error = "manifest is not a JSON object: %s" % path
		_manifest_errors.append(initialize_error)
		return false
	var data: Dictionary = parsed
	if str(data.get("schema", "")) != Rules.EXPECTED_SCHEMA:
		_manifest_errors.append("unexpected manifest schema %s" % str(data.get("schema", "")))
	if str(data.get("era", "")) != Rules.EXPECTED_ERA:
		_manifest_errors.append("unexpected manifest era %s" % str(data.get("era", "")))
	if not (data.get("events", null) is Array) or not (data.get("assets", null) is Dictionary):
		initialize_error = "manifest missing events/assets"
		_manifest_errors.append(initialize_error)
		return false
	manifest = data
	for event in manifest.get("events", []):
		if typeof(event) == TYPE_DICTIONARY:
			var event_id := str((event as Dictionary).get("event_id", ""))
			if not event_id.is_empty():
				_events_by_id[event_id] = event
	var assets: Dictionary = manifest.get("assets", {})
	for rel_path in assets.keys():
		if typeof(assets[rel_path]) == TYPE_DICTIONARY:
			_assets_by_path[str(rel_path)] = assets[rel_path]
	var zones: Variant = manifest.get("zones", {})
	_zones = (zones as Dictionary).duplicate(true) if typeof(zones) == TYPE_DICTIONARY else {}
	manifest_loaded = true
	return _manifest_errors.is_empty()


func manifest_errors() -> Array[String]:
	return _manifest_errors.duplicate()


func ensure_bus_graph() -> Dictionary:
	_bus_errors.clear()
	if not manifest_loaded:
		_buses_configured = false
		return {"ok": false, "errors": _bus_errors.duplicate()}
	var bus_defs: Array = manifest.get("buses", [])
	for bus_def in bus_defs:
		if typeof(bus_def) != TYPE_DICTIONARY:
			continue
		var bus_name := str((bus_def as Dictionary).get("name", ""))
		if bus_name.is_empty():
			continue
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var new_index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(new_index, bus_name)
	for bus_def in bus_defs:
		if typeof(bus_def) != TYPE_DICTIONARY:
			continue
		var bus_name := str((bus_def as Dictionary).get("name", ""))
		if bus_name.is_empty():
			continue
		var index := AudioServer.get_bus_index(bus_name)
		if index == -1:
			_bus_errors.append("bus missing after create: %s" % bus_name)
			continue
		AudioServer.set_bus_volume_db(index, float((bus_def as Dictionary).get("volume_db", 0.0)))
		if bus_name != "Master":
			var parent := str((bus_def as Dictionary).get("parent", "Master"))
			if parent.is_empty():
				parent = "Master"
			if AudioServer.get_bus_index(parent) == -1:
				_bus_errors.append("bus %s parent missing: %s" % [bus_name, parent])
			else:
				AudioServer.set_bus_send(index, parent)
		for effect_index in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1):
			AudioServer.remove_bus_effect(index, effect_index)
		var effects: Array = (bus_def as Dictionary).get("effects", [])
		for effect_def in effects:
			if typeof(effect_def) != TYPE_DICTIONARY:
				continue
			var effect_type := str((effect_def as Dictionary).get("type", ""))
			var effect: Variant = ClassDB.instantiate(effect_type)
			if effect == null:
				_bus_errors.append("unknown effect type %s on %s" % [effect_type, bus_name])
				continue
			var params: Dictionary = (effect_def as Dictionary).get("params", {})
			for key in params.keys():
				(effect as Object).set(str(key), params[key])
			if effect is AudioEffect:
				AudioServer.add_bus_effect(index, effect as AudioEffect)
			else:
				_bus_errors.append("effect %s on %s is not AudioEffect" % [effect_type, bus_name])
	var zones: Variant = manifest.get("zones", {})
	_zones = (zones as Dictionary).duplicate(true) if typeof(zones) == TYPE_DICTIONARY else {}
	_buses_configured = true
	return {"ok": _bus_errors.is_empty(), "bus_count": bus_defs.size(), "errors": _bus_errors.duplicate()}


func bus_errors() -> Array[String]:
	return _bus_errors.duplicate()


func bus_index(bus_name: String) -> int:
	return AudioServer.get_bus_index(bus_name)


func describe_buses() -> Array:
	var out: Array = []
	for bus_def in manifest.get("buses", []):
		if typeof(bus_def) != TYPE_DICTIONARY:
			continue
		var bus_name := str((bus_def as Dictionary).get("name", ""))
		var index := AudioServer.get_bus_index(bus_name)
		var effects: Array = []
		if index != -1:
			for effect_index in AudioServer.get_bus_effect_count(index):
				var effect := AudioServer.get_bus_effect(index, effect_index)
				if effect != null:
					effects.append(effect.get_class())
		out.append({
			"name": bus_name,
			"index": index,
			"send": AudioServer.get_bus_send(index) if index != -1 and bus_name != "Master" else "",
			"volume_db": AudioServer.get_bus_volume_db(index) if index != -1 else 0.0,
			"effects": effects,
		})
	return out


func _build_pools() -> void:
	if _pool_2d.is_empty():
		for index in Rules.VOICES_2D_MAX:
			var player := AudioStreamPlayer.new()
			player.name = "Voice2D_%02d" % index
			add_child(player)
			_pool_2d.append(player)
	if _pool_3d.is_empty():
		for index in Rules.VOICES_3D_MAX:
			var player_3d := AudioStreamPlayer3D.new()
			player_3d.name = "Voice3D_%02d" % index
			player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			player_3d.max_db = 0.0
			player_3d.panning_strength = 1.0
			player_3d.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
			player_3d.area_mask = 2
			player_3d.max_distance = 0.0
			player_3d.attenuation_filter_cutoff_hz = DEFAULT_ATTENUATION_FILTER_CUTOFF_HZ
			player_3d.attenuation_filter_db = DEFAULT_ATTENUATION_FILTER_DB
			add_child(player_3d)
			_pool_3d.append(player_3d)


func _build_bed_players() -> void:
	if not _bed_players.is_empty():
		return
	for index in Rules.BEDS_ACTIVE_MAX:
		var player := AudioStreamPlayer.new()
		player.name = "Bed_%02d" % index
		player.bus = "Ambient.Beds"
		player.volume_db = Rules.SILENT_DB
		add_child(player)
		_bed_players.append(player)
		_bed_slots.append("")


func voice_pool_sizes() -> Dictionary:
	return {"2d": _pool_2d.size(), "3d": _pool_3d.size(), "beds": _bed_players.size()}


func get_voice_2d(index: int) -> AudioStreamPlayer:
	if index < 0 or index >= _pool_2d.size():
		return null
	return _pool_2d[index] as AudioStreamPlayer


func get_voice_3d(index: int) -> AudioStreamPlayer3D:
	if index < 0 or index >= _pool_3d.size():
		return null
	return _pool_3d[index] as AudioStreamPlayer3D


func get_bed_player(index: int) -> AudioStreamPlayer:
	if index < 0 or index >= _bed_players.size():
		return null
	return _bed_players[index] as AudioStreamPlayer


func _now_ms() -> int:
	if clock_ms_override >= 0:
		return clock_ms_override
	return Time.get_ticks_msec()


func _event_now(opts: Dictionary) -> int:
	if opts.has("now_ms"):
		return int(opts.get("now_ms", 0))
	return _now_ms()


func _begin_rng(opts: Dictionary) -> RandomNumberGenerator:
	if opts.has("seed"):
		var local_rng := RandomNumberGenerator.new()
		local_rng.seed = int(opts.get("seed", 0))
		return local_rng
	return _rng


func set_seed(seed_value: int) -> void:
	rng_seed = seed_value
	_rng.seed = seed_value


func asset_res_path(rel_path: String) -> String:
	if rel_path.begins_with("res://"):
		return rel_path
	return Rules.ASSET_RES_ROOT + rel_path


func load_stream(rel_path: String, loop: bool = false) -> AudioStream:
	if rel_path.is_empty():
		return null
	if _stream_cache.has(rel_path):
		return _stream_cache[rel_path] as AudioStream
	var res_path := asset_res_path(rel_path)
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		var resource: Variant = load(res_path)
		if resource is AudioStream:
			stream = resource as AudioStream
	if stream == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var lowered := rel_path.to_lower()
			if lowered.ends_with(".wav"):
				stream = AudioStreamWAV.load_from_file(abs_path)
			elif lowered.ends_with(".ogg"):
				stream = AudioStreamOggVorbis.load_from_file(abs_path)
	if stream == null:
		if not _failed_assets.has(rel_path):
			_failed_assets.append(rel_path)
	else:
		if loop:
			_configure_loop_stream(stream)
		_stream_cache[rel_path] = stream
	return stream


func _configure_loop_stream(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))


func preload_assets() -> Dictionary:
	_ensure_initialized()
	_failed_assets.clear()
	var loaded := 0
	var failures: Array[String] = []
	for rel_path in _assets_by_path.keys():
		var meta: Dictionary = _assets_by_path[rel_path]
		var loop := str(meta.get("kind", "")) == "bed"
		var stream := load_stream(str(rel_path), loop)
		if stream == null:
			failures.append(str(rel_path))
		else:
			loaded += 1
	return {"loaded": loaded, "total": _assets_by_path.size(), "failures": failures}


func missing_assets() -> Array[String]:
	return _failed_assets.duplicate()


func event_ids() -> Array[String]:
	_ensure_initialized()
	var out: Array[String] = []
	for key in _events_by_id.keys():
		out.append(str(key))
	out.sort()
	return out


func has_event(event_id: String) -> bool:
	_ensure_initialized()
	return _events_by_id.has(event_id) or not Rules.logical_event_definition(event_id).is_empty()


func stats() -> Dictionary:
	_ensure_initialized()
	var out := _stats.duplicate(true)
	out["active_2d"] = _active_2d.size()
	out["active_3d"] = _active_3d.size()
	out["active_total"] = _active_2d.size() + _active_3d.size()
	out["active_beds"] = active_bed_events().size()
	out["active_detail_emitters"] = active_detail_emitter_ids().size()
	out["pending_delayed"] = _delayed_events.size()
	out["delayed_events_played"] = _delayed_events_played
	out["manifest_loaded"] = manifest_loaded
	out["assets_loaded"] = _stream_cache.size()
	return out


func reset_stats() -> void:
	_stats = _init_stats()


func active_voice_counts() -> Dictionary:
	return {"2d": _active_2d.size(), "3d": _active_3d.size(), "total": _active_2d.size() + _active_3d.size()}


func active_total() -> int:
	return _active_2d.size() + _active_3d.size()


func _active_count_event(entries: Array, event_id: String) -> int:
	var count := 0
	for entry in entries:
		if str(entry["event_id"]) == event_id:
			count += 1
	return count


func _active_count_category(category: String) -> int:
	var count := 0
	for entry in _active_2d:
		if str(entry.get("category", "")) == category:
			count += 1
	for entry in _active_3d:
		if str(entry.get("category", "")) == category:
			count += 1
	return count


func _entries_for_event(entries: Array, event_id: String) -> Array:
	var out: Array = []
	for entry in entries:
		if str(entry["event_id"]) == event_id:
			out.append(entry)
	return out


func _release_expired(now_ms: int) -> void:
	for target in [_active_2d, _active_3d]:
		var kept: Array = []
		for entry in target:
			if now_ms < int(entry["ends_ms"]):
				kept.append(entry)
			else:
				var player: Variant = entry.get("player")
				if player != null and is_instance_valid(player):
					if player is AudioStreamPlayer and (player as AudioStreamPlayer).playing:
						(player as AudioStreamPlayer).stop()
					elif player is AudioStreamPlayer3D and (player as AudioStreamPlayer3D).playing:
						(player as AudioStreamPlayer3D).stop()
		target.clear()
		target.append_array(kept)


func _resolve_bus(event: Dictionary, fallback: String = "SFX") -> String:
	var bus_name := str(event.get("bus", fallback))
	if AudioServer.get_bus_index(bus_name) != -1:
		return bus_name
	if AudioServer.get_bus_index(fallback) != -1:
		return fallback
	return "Master"


func _pick_variant(event: Dictionary, rng: RandomNumberGenerator) -> String:
	var variants: Array = event.get("variants", [])
	if variants.is_empty():
		return ""
	var weights: Variant = event.get("variant_weights", null)
	if typeof(weights) == TYPE_ARRAY and (weights as Array).size() == variants.size():
		var index := Rules.weighted_index(weights as Array, rng.randf())
		return str(variants[index])
	var picked := rng.randi_range(0, variants.size() - 1)
	return str(variants[picked])


func _pitch_for_event(event: Dictionary, rng: RandomNumberGenerator) -> float:
	var pct := maxf(0.0, float(event.get("random_pitch_pct", 0.0)))
	if pct <= 0.0:
		return 1.0
	var offset := pct / 100.0
	return clampf(1.0 + rng.randf_range(-offset, offset), 0.5, 2.0)


func _volume_for_event(event: Dictionary, rng: RandomNumberGenerator, extra_gain_db: float) -> float:
	var gain := float(event.get("bus_volume_db", 0.0)) + extra_gain_db
	var jitter := absf(float(event.get("random_volume_db", 0.0)))
	if jitter > 0.0:
		gain += rng.randf_range(-jitter, jitter)
	return clampf(gain, -60.0, 12.0)


func _cooldown_allows(event_id: String, event: Dictionary, now_ms: int) -> bool:
	var cooldown := Rules.event_cooldown_ms(event)
	if cooldown <= 0.0:
		return true
	if not _last_played_ms.has(event_id):
		return true
	return float(now_ms - int(_last_played_ms[event_id])) >= cooldown


func _pick_2d_slot(incoming_score: float) -> Dictionary:
	for offset in _pool_2d.size():
		var index := (_next_2d + offset) % _pool_2d.size()
		if not _slot_used_2d(index):
			_next_2d = (index + 1) % _pool_2d.size()
			return {"index": index, "stolen": false}
	if _active_2d.is_empty():
		return {"index": -1, "stolen": false}
	var victim_index := -1
	var victim_score := 1.0e18
	for entry_index in _active_2d.size():
		var entry: Dictionary = _active_2d[entry_index]
		if float(entry["event_priority"]) >= PROTECTED_PRIORITY_2D:
			continue
		if float(entry["score"]) < victim_score:
			victim_score = float(entry["score"])
			victim_index = entry_index
	if victim_index < 0 or incoming_score <= victim_score:
		return {"index": -1, "stolen": false}
	var victim: Dictionary = _active_2d[victim_index]
	var victim_slot := int(victim["player_index"])
	var victim_player := _pool_2d[victim_slot] as AudioStreamPlayer
	if victim_player.playing:
		victim_player.stop()
	_active_2d.remove_at(victim_index)
	_record_stolen(str(victim["event_id"]))
	return {"index": victim_slot, "stolen": true}


func _slot_used_2d(index: int) -> bool:
	for entry in _active_2d:
		if int(entry["player_index"]) == index:
			return true
	return false


func _slot_used_3d(index: int) -> bool:
	for entry in _active_3d:
		if int(entry["player_index"]) == index:
			return true
	return false


func _pick_3d_slot(incoming_score: float) -> Dictionary:
	for offset in _pool_3d.size():
		var index := (_next_3d + offset) % _pool_3d.size()
		if not _slot_used_3d(index):
			_next_3d = (index + 1) % _pool_3d.size()
			return {"index": index, "stolen": false}
	if _active_3d.is_empty():
		return {"index": -1, "stolen": false}
	var victim_index := -1
	var victim_score := 1.0e18
	for entry_index in _active_3d.size():
		var entry: Dictionary = _active_3d[entry_index]
		if float(entry["event_priority"]) >= PROTECTED_PRIORITY_3D:
			continue
		if float(entry["score"]) < victim_score:
			victim_score = float(entry["score"])
			victim_index = entry_index
	if victim_index < 0 or incoming_score <= victim_score:
		return {"index": -1, "stolen": false}
	var victim: Dictionary = _active_3d[victim_index]
	var victim_slot := int(victim["player_index"])
	var victim_player := _pool_3d[victim_slot] as AudioStreamPlayer3D
	if victim_player.playing:
		victim_player.stop()
	_active_3d.remove_at(victim_index)
	_record_stolen(str(victim["event_id"]))
	return {"index": victim_slot, "stolen": true}


func _record_stolen(event_id: String) -> void:
	_stats["stolen"] = int(_stats.get("stolen", 0)) + 1
	var ids: Array = _stats.get("stolen_ids", [])
	ids.append(event_id)
	_stats["stolen_ids"] = ids


func _play_2d_event(event_id: String, event: Dictionary, opts: Dictionary, rng: RandomNumberGenerator, now_ms: int) -> Dictionary:
	_release_expired(now_ms)
	var category := str(event.get("category", "unknown"))
	if not _cooldown_allows(event_id, event, now_ms):
		_stats["dropped_cooldown"] = int(_stats.get("dropped_cooldown", 0)) + 1
		return {"played": false, "reason": "cooldown", "event_id": event_id}
	var concurrency_cap := maxi(1, int(event.get("concurrency_cap", 1)))
	if _active_count_event(_active_2d, event_id) >= concurrency_cap:
		_stats["dropped_cap"] = int(_stats.get("dropped_cap", 0)) + 1
		return {"played": false, "reason": "concurrency_cap", "event_id": event_id}
	if _active_count_category(category) >= Rules.category_concurrency_cap(category):
		_stats["dropped_cap"] = int(_stats.get("dropped_cap", 0)) + 1
		return {"played": false, "reason": "category_concurrency_cap", "event_id": event_id}
	if active_total() >= Rules.CONCURRENT_STREAMS_MAX:
		_stats["dropped_cap"] = int(_stats.get("dropped_cap", 0)) + 1
		return {"played": false, "reason": "concurrent_stream_cap", "event_id": event_id}
	var variant := _pick_variant(event, rng)
	var stream := load_stream(variant, bool(event.get("loop", false)))
	if stream == null:
		_stats["dropped_missing"] = int(_stats.get("dropped_missing", 0)) + 1
		return {"played": false, "reason": "missing_asset", "event_id": event_id, "variant": variant}
	var base_score := float(event.get("priority_score", 50.0))
	var slot := _pick_2d_slot(base_score)
	if int(slot["index"]) < 0:
		_stats["dropped_priority"] = int(_stats.get("dropped_priority", 0)) + 1
		return {"played": false, "reason": "pool_or_priority", "event_id": event_id}
	var index := int(slot["index"])
	var player := _pool_2d[index] as AudioStreamPlayer
	var pitch := _pitch_for_event(event, rng)
	var volume_db := _volume_for_event(event, rng, float(opts.get("gain_db", 0.0)))
	var bus_name := _resolve_bus(event)
	player.stream = stream
	player.bus = bus_name
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.stream_paused = false
	if player.is_inside_tree():
		player.play()
	var length_ms := maxf(stream.get_length(), 0.05) * 1000.0 / maxf(pitch, 0.1)
	var entry := {
		"player_index": index,
		"player": player,
		"event_id": event_id,
		"category": category,
		"score": base_score,
		"event_priority": base_score,
		"start_ms": now_ms,
		"ends_ms": now_ms + int(length_ms),
		"bus": bus_name,
		"variant": variant,
		"pitch_scale": pitch,
		"volume_db": volume_db,
	}
	_active_2d.append(entry)
	_last_played_ms[event_id] = now_ms
	_stats["played_2d"] = int(_stats.get("played_2d", 0)) + 1
	_stats["layers_played"] = int(_stats.get("layers_played", 0)) + 1
	return {
		"played": true,
		"mode": "2d",
		"event_id": event_id,
		"player_index": index,
		"bus": bus_name,
		"variant": variant,
		"pitch_scale": pitch,
		"volume_db": volume_db,
		"score": base_score,
		"stolen": bool(slot["stolen"]),
	}


func _play_3d_event(event_id: String, event: Dictionary, world_pos: Vector3, opts: Dictionary, rng: RandomNumberGenerator, now_ms: int) -> Dictionary:
	_release_expired(now_ms)
	var distance := listener_position.distance_to(world_pos)
	var max_distance := float(event.get("max_distance_m", 0.0))
	if opts.has("max_distance_m"):
		max_distance = float(opts.get("max_distance_m", max_distance))
	if not Rules.should_play_3d(distance, max_distance):
		_stats["dropped_far"] = int(_stats.get("dropped_far", 0)) + 1
		return {"played": false, "reason": "beyond_max_distance", "event_id": event_id, "distance_m": distance, "max_distance_m": max_distance}
	var tier := Rules.distance_tier(distance)
	if tier == "bed":
		_stats["dropped_far"] = int(_stats.get("dropped_far", 0)) + 1
		return {"played": false, "reason": "distance_bed_merge", "event_id": event_id, "tier": tier, "distance_m": distance}
	if not _cooldown_allows(event_id, event, now_ms):
		_stats["dropped_cooldown"] = int(_stats.get("dropped_cooldown", 0)) + 1
		return {"played": false, "reason": "cooldown", "event_id": event_id}
	var category := str(event.get("category", "unknown"))
	if _active_count_category(category) >= Rules.category_concurrency_cap(category):
		_stats["dropped_cap"] = int(_stats.get("dropped_cap", 0)) + 1
		return {"played": false, "reason": "category_concurrency_cap", "event_id": event_id}
	if active_total() >= Rules.CONCURRENT_STREAMS_MAX:
		_stats["dropped_cap"] = int(_stats.get("dropped_cap", 0)) + 1
		return {"played": false, "reason": "concurrent_stream_cap", "event_id": event_id}
	var variant := _pick_variant(event, rng)
	var stream := load_stream(variant, bool(event.get("loop", false)))
	if stream == null:
		_stats["dropped_missing"] = int(_stats.get("dropped_missing", 0)) + 1
		return {"played": false, "reason": "missing_asset", "event_id": event_id, "variant": variant}
	var base_priority := float(event.get("priority_score", 50.0))
	var score := Rules.priority_score(base_priority, distance, max_distance)
	var concurrency_cap := maxi(1, int(event.get("concurrency_cap", 1)))
	var same_event := _entries_for_event(_active_3d, event_id)
	if same_event.size() >= concurrency_cap:
		var oldest: Dictionary = same_event[0]
		if score <= float(oldest["score"]):
			_stats["dropped_cap"] = int(_stats.get("dropped_cap", 0)) + 1
			return {"played": false, "reason": "concurrency_cap", "event_id": event_id}
		var old_player := _pool_3d[int(oldest["player_index"])] as AudioStreamPlayer3D
		if old_player.playing:
			old_player.stop()
		var oldest_index := _active_3d.find(oldest)
		if oldest_index >= 0:
			_active_3d.remove_at(oldest_index)
		_record_stolen(event_id)
	var slot := _pick_3d_slot(score)
	if int(slot["index"]) < 0:
		_stats["dropped_priority"] = int(_stats.get("dropped_priority", 0)) + 1
		return {"played": false, "reason": "pool_or_priority", "event_id": event_id}
	var index := int(slot["index"])
	var player := _pool_3d[index] as AudioStreamPlayer3D
	var occluded := false
	if opts.has("occluded"):
		occluded = bool(opts.get("occluded", false))
	elif str(event.get("occlusion_policy", "none")) == "raycast" and not bool(opts.get("skip_occlusion", false)):
		var occlusion := request_occlusion_ray(listener_position, world_pos, null, now_ms)
		occluded = bool(occlusion.get("allowed", false)) and bool(occlusion.get("occluded", false))
	var target_bus := _resolve_bus(event)
	if occluded and AudioServer.get_bus_index("Occluded") != -1:
		target_bus = "Occluded"
		_stats["occluded_routed"] = int(_stats.get("occluded_routed", 0)) + 1
	var pitch := _pitch_for_event(event, rng)
	var volume_db := _volume_for_event(event, rng, float(opts.get("gain_db", 0.0)))
	var unit_size := maxf(float(event.get("unit_size_m", 5.0)), 0.1)
	player.stream = stream
	player.bus = target_bus
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.max_distance = maxf(max_distance, 0.01) if max_distance > 0.0 else 0.0
	player.unit_size = unit_size
	player.attenuation_filter_cutoff_hz = DEFAULT_ATTENUATION_FILTER_CUTOFF_HZ
	player.attenuation_filter_db = DEFAULT_ATTENUATION_FILTER_DB
	if player.is_inside_tree():
		player.global_position = world_pos
	else:
		player.position = world_pos
	player.stream_paused = false
	if player.is_inside_tree():
		player.play()
	var length_ms := maxf(stream.get_length(), 0.08) * 1000.0 / maxf(pitch, 0.1)
	var entry := {
		"player_index": index,
		"player": player,
		"event_id": event_id,
		"category": category,
		"score": score,
		"event_priority": base_priority,
		"start_ms": now_ms,
		"ends_ms": now_ms + int(length_ms),
		"bus": target_bus,
		"variant": variant,
		"occluded": occluded,
		"distance_m": distance,
		"tier": tier,
		"max_distance_m": max_distance,
		"position": world_pos,
		"pitch_scale": pitch,
		"volume_db": volume_db,
	}
	_active_3d.append(entry)
	_last_played_ms[event_id] = now_ms
	_stats["played_3d"] = int(_stats.get("played_3d", 0)) + 1
	_stats["layers_played"] = int(_stats.get("layers_played", 0)) + 1
	return {
		"played": true,
		"mode": "3d",
		"event_id": event_id,
		"player_index": index,
		"bus": target_bus,
		"variant": variant,
		"distance_m": distance,
		"tier": tier,
		"score": score,
		"occluded": occluded,
		"stolen": bool(slot["stolen"]) or same_event.size() >= concurrency_cap,
		"max_distance_m": max_distance,
		"unit_size_m": unit_size,
		"pitch_scale": pitch,
		"volume_db": volume_db,
	}


func _dispatch_at_layer(layer_id: String, event: Dictionary, world_pos: Vector3, opts: Dictionary, rng: RandomNumberGenerator, now_ms: int) -> Dictionary:
	if float(event.get("max_distance_m", 0.0)) <= 0.0 or str(event.get("kind", "")) == "bed":
		return _play_2d_event(layer_id, event, opts, rng, now_ms)
	return _play_3d_event(layer_id, event, world_pos, opts, rng, now_ms)


func play_event(event_id: String, opts: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	var now_ms := _event_now(opts)
	var rng := _begin_rng(opts)
	if _events_by_id.has(event_id):
		var event: Dictionary = _events_by_id[event_id]
		return _play_2d_event(event_id, event, opts, rng, now_ms)
	var logical := Rules.logical_event_definition(event_id)
	if logical.is_empty():
		_stats["dropped_unknown"] = int(_stats.get("dropped_unknown", 0)) + 1
		return {"played": false, "reason": "unknown_event", "event_id": event_id}
	var layers := Rules.layers_for_logical_event(event_id, "near", bool(opts.get("mechanical", false)))
	if layers.is_empty():
		return {"played": false, "reason": "no_layers", "event_id": event_id}
	var layer_results: Array = []
	var any_played := false
	for layer_id in layers:
		if not _events_by_id.has(str(layer_id)):
			continue
		var result := _play_2d_event(str(layer_id), _events_by_id[str(layer_id)], opts, rng, now_ms)
		layer_results.append(result)
		if bool(result.get("played", false)):
			any_played = true
	return {"played": any_played, "event_id": event_id, "logical": true, "tier": "near", "layers": layer_results}


func play_at(event_id: String, world_pos: Vector3, opts: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	var now_ms := _event_now(opts)
	var rng := _begin_rng(opts)
	if _events_by_id.has(event_id):
		var event: Dictionary = _events_by_id[event_id]
		if float(event.get("max_distance_m", 0.0)) <= 0.0 or str(event.get("kind", "")) == "bed":
			return _play_2d_event(event_id, event, opts, rng, now_ms)
		return _play_3d_event(event_id, event, world_pos, opts, rng, now_ms)
	var logical := Rules.logical_event_definition(event_id)
	if logical.is_empty():
		_stats["dropped_unknown"] = int(_stats.get("dropped_unknown", 0)) + 1
		return {"played": false, "reason": "unknown_event", "event_id": event_id}
	var distance := listener_position.distance_to(world_pos)
	var tier := Rules.distance_tier(distance)
	if tier == "bed":
		_stats["dropped_far"] = int(_stats.get("dropped_far", 0)) + 1
		return {"played": false, "reason": "distance_bed_merge", "event_id": event_id, "logical": true, "tier": tier, "distance_m": distance}
	var layers := Rules.layers_for_logical_event(event_id, tier, bool(opts.get("mechanical", false)))
	if layers.is_empty():
		return {"played": false, "reason": "no_layers", "event_id": event_id, "logical": true, "tier": tier}
	var layer_results: Array = []
	var any_played := false
	for layer_id in layers:
		if not _events_by_id.has(str(layer_id)):
			continue
		var result := _dispatch_at_layer(str(layer_id), _events_by_id[str(layer_id)], world_pos, opts, rng, now_ms)
		layer_results.append(result)
		if bool(result.get("played", false)):
			any_played = true
	return {
		"played": any_played,
		"event_id": event_id,
		"logical": true,
		"tier": tier,
		"distance_m": distance,
		"layers": layer_results,
	}


func play_footstep(surface_id: String, world_pos: Vector3, opts: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	var surface := Rules.surface_fallback(surface_id)
	var event_id := "footstep.%s.walk" % surface
	var result: Dictionary
	if bool(opts.get("local_2d", false)):
		result = play_event(event_id, opts)
	else:
		result = play_at(event_id, world_pos, opts)
	result["surface"] = surface
	result["requested_surface"] = surface_id
	return result


func play_event_from_payload(payload: Variant, opts: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	var normalized := Rules.normalize_coop_event_payload(payload)
	if normalized.is_empty():
		_stats["dropped_unknown"] = int(_stats.get("dropped_unknown", 0)) + 1
		return {"played": false, "reason": "invalid_payload"}
	var merged := opts.duplicate(true)
	merged["seed"] = int(normalized.get("seed", 0))
	var result := play_at(str(normalized.get("event_id", "")), normalized.get("origin", Vector3.ZERO), merged)
	result["payload_seed"] = int(normalized.get("seed", 0))
	return result


func schedule_delayed_event(event_id: String, world_pos: Vector3, delay_s: float, opts: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	var scheduled: Dictionary = {
		"seq": _delayed_seq,
		"at_ms": _event_now(opts) + int(round(maxf(delay_s, 0.0) * 1000.0)),
		"event_id": event_id,
		"position": world_pos,
		"opts": opts.duplicate(true),
	}
	_delayed_seq += 1
	_delayed_events.append(scheduled)
	_stats["delayed_scheduled"] = int(_stats.get("delayed_scheduled", 0)) + 1
	return scheduled


func process_delayed_events(now_ms: int = -1) -> int:
	_ensure_initialized()
	var now := _now_ms() if now_ms < 0 else now_ms
	var remaining: Array = []
	var triggered := 0
	for scheduled in _delayed_events:
		if int(scheduled["at_ms"]) <= now:
			var opts: Dictionary = (scheduled["opts"] as Dictionary).duplicate(true)
			opts["now_ms"] = now
			play_at(str(scheduled["event_id"]), scheduled["position"], opts)
			_delayed_events_played += 1
			_stats["delayed_played"] = int(_stats.get("delayed_played", 0)) + 1
			triggered += 1
		else:
			remaining.append(scheduled)
	_delayed_events = remaining
	return triggered


func pending_delayed_count() -> int:
	return _delayed_events.size()


func clear_delayed_events() -> void:
	_delayed_events.clear()


func play_whiz_crack(origin: Vector3, velocity: Vector3, listener_pos: Vector3, opts: Dictionary = {}) -> Dictionary:
	_ensure_initialized()
	var max_pass_m := float(opts.get("max_closest_approach_m", 3.5))
	var t_closest := Rules.closest_approach_time(listener_pos, origin, velocity)
	var closest_m := Rules.closest_approach_distance(listener_pos, origin, velocity, t_closest)
	if closest_m > max_pass_m:
		_stats["whiz_missed"] = int(_stats.get("whiz_missed", 0)) + 1
		return {
			"played": false,
			"reason": "miss_distance",
			"closest_approach_s": t_closest,
			"closest_approach_m": closest_m,
			"boom_scheduled": false,
		}
	var now_ms := _event_now(opts)
	var crack_position := origin + velocity * t_closest
	var crack_opts := opts.duplicate(true)
	crack_opts["occluded"] = false
	var crack_result := play_at("impact.whiz.crack", crack_position, crack_opts)
	if bool(crack_result.get("played", false)):
		_stats["whiz_played"] = int(_stats.get("whiz_played", 0)) + 1
	var boom_distance := listener_pos.distance_to(origin)
	var boom_delay := Rules.boom_delay_s(boom_distance)
	var boom_event_id := str(opts.get("boom_event_id", "weapon.smle.fire.far"))
	var boom_scheduled := false
	var boom_at_ms := now_ms
	if bool(opts.get("boom", true)) and not boom_event_id.is_empty():
		boom_at_ms = now_ms + int(round(boom_delay * 1000.0))
		var boom_opts := opts.duplicate(true)
		boom_opts["now_ms"] = now_ms
		if boom_opts.has("seed"):
			boom_opts["seed"] = int(boom_opts.get("seed", 0)) + 1
		schedule_delayed_event(boom_event_id, origin, boom_delay, boom_opts)
		boom_scheduled = true
	return {
		"played": bool(crack_result.get("played", false)),
		"crack": crack_result,
		"crack_played": bool(crack_result.get("played", false)),
		"crack_position": crack_position,
		"closest_approach_s": t_closest,
		"closest_approach_m": closest_m,
		"boom_event_id": boom_event_id,
		"boom_origin": origin,
		"boom_distance_m": boom_distance,
		"boom_delay_s": boom_delay,
		"boom_scheduled": boom_scheduled,
		"boom_at_ms": boom_at_ms,
	}


func request_occlusion_ray(from_pos: Vector3, to_pos: Vector3, world: World3D = null, now_ms: int = -1) -> Dictionary:
	_ensure_initialized()
	var now := _now_ms() if now_ms < 0 else now_ms
	var recent: Array = []
	for stamp in _occlusion_ray_times_ms:
		if now - int(stamp) < 1000:
			recent.append(stamp)
	_occlusion_ray_times_ms = recent
	if _occlusion_ray_times_ms.size() >= Rules.OCCLUSION_RAYCASTS_PER_SECOND_MAX:
		_stats["occlusion_budget_denied"] = int(_stats.get("occlusion_budget_denied", 0)) + 1
		return {"allowed": false, "occluded": false, "tested": false, "reason": "budget"}
	_occlusion_ray_times_ms.append(now)
	_stats["occlusion_rays"] = int(_stats.get("occlusion_rays", 0)) + 1
	var blocked := false
	var tested := false
	if occlusion_raycaster.is_valid():
		blocked = bool(occlusion_raycaster.call(from_pos, to_pos))
		tested = true
	else:
		var space_world := world
		if space_world == null and is_inside_tree():
			var viewport := get_viewport()
			if viewport != null:
				space_world = viewport.find_world_3d()
		if space_world != null:
			var space := space_world.direct_space_state
			if space != null:
				var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, DEFAULT_OCCLUSION_MASK)
				var hit := space.intersect_ray(query)
				blocked = not hit.is_empty()
				tested = true
	return {"allowed": true, "occluded": blocked, "tested": tested}


func clear_occlusion_budget() -> void:
	_occlusion_ray_times_ms.clear()


func stop_far_emitters(listener_pos: Vector3) -> int:
	_ensure_initialized()
	var stopped := 0
	var kept: Array = []
	for entry in _active_3d:
		var max_distance := float(entry["max_distance_m"])
		if max_distance > 0.0 and Vector3(entry["position"]).distance_to(listener_pos) > max_distance:
			var player := entry.get("player") as AudioStreamPlayer3D
			if player != null and is_instance_valid(player) and player.playing:
				player.stop()
			stopped += 1
			_stats["stopped_far"] = int(_stats.get("stopped_far", 0)) + 1
		else:
			kept.append(entry)
	_active_3d = kept
	return stopped


func attach_listener(listener: AudioListener3D, make_current: bool = true) -> void:
	_ensure_initialized()
	_listener = listener
	if listener == null:
		return
	if make_current and listener.is_inside_tree():
		listener.make_current()
	_apply_listener_transform()


func _apply_listener_transform() -> void:
	if _listener == null or not is_instance_valid(_listener):
		return
	var xform := Transform3D(listener_basis, listener_position)
	if _listener.is_inside_tree():
		_listener.global_transform = xform
	else:
		_listener.transform = xform


func update_listener(position: Vector3, delta: float = 0.0, orientation: Basis = Basis.IDENTITY) -> Vector3:
	_ensure_initialized()
	listener_basis = orientation
	if delta <= 0.0 or listener_smoothing_speed_m_s <= 0.0:
		listener_position = position
	else:
		listener_position = listener_position.move_toward(position, listener_smoothing_speed_m_s * delta)
	_apply_listener_transform()
	stop_far_emitters(listener_position)
	return listener_position


func _normalize_bed_event_id(key: String) -> String:
	if key.begins_with("ambience."):
		return key
	return "ambience." + key


func _compare_bed_candidates(a: Dictionary, b: Dictionary) -> bool:
	var av := float(a.get("value", 0.0))
	var bv := float(b.get("value", 0.0))
	if absf(av - bv) > 0.000001:
		return av > bv
	return str(a.get("event_id", "")) < str(b.get("event_id", ""))


func set_ambient_profile(profile: Dictionary, immediate: bool = false) -> Dictionary:
	_ensure_initialized()
	_stats["bed_profile_sets"] = int(_stats.get("bed_profile_sets", 0)) + 1
	var candidates: Array = []
	for raw_key in profile.keys():
		var event_id := _normalize_bed_event_id(str(raw_key))
		if not _events_by_id.has(event_id):
			continue
		var event: Dictionary = _events_by_id[event_id]
		if str(event.get("kind", "")) != "bed":
			continue
		var value := clampf(float(profile[raw_key]), 0.0, 1.0)
		if value <= 0.0:
			continue
		candidates.append({"event_id": event_id, "value": value})
	candidates.sort_custom(_compare_bed_candidates)
	var selected: Array = []
	for candidate in candidates:
		if selected.size() >= Rules.BEDS_ACTIVE_MAX:
			break
		selected.append(candidate)
	var selected_ids: Array[String] = []
	for candidate in selected:
		selected_ids.append(str(candidate["event_id"]))
	for event_id in _beds.keys():
		if not selected_ids.has(str(event_id)):
			(_beds[event_id] as Dictionary)["target"] = 0.0
			if immediate:
				(_beds[event_id] as Dictionary)["gain"] = 0.0
	for candidate in selected:
		var event_id := str(candidate["event_id"])
		var target := float(candidate["value"])
		if _beds.has(event_id):
			(_beds[event_id] as Dictionary)["target"] = target
			if immediate:
				(_beds[event_id] as Dictionary)["gain"] = target
			continue
		var slot := _allocate_bed_slot()
		if slot < 0:
			continue
		var event: Dictionary = _events_by_id[event_id]
		var entry := {"slot": slot, "target": target, "gain": target if immediate else 0.0, "event": event}
		_beds[event_id] = entry
		_bed_slots[slot] = event_id
	if immediate:
		_apply_bed_volumes(true)
		_remove_stopped_beds()
	else:
		_apply_bed_volumes(false)
	return {"selected": selected_ids, "active": selected_ids.size()}


func _allocate_bed_slot() -> int:
	for index in _bed_slots.size():
		if str(_bed_slots[index]).is_empty():
			return index
	var victim_slot := -1
	var victim_gain := 1.0e18
	for index in _bed_slots.size():
		var bed_event_id := str(_bed_slots[index])
		if bed_event_id.is_empty():
			continue
		var entry: Dictionary = _beds[bed_event_id]
		var target := float(entry.get("target", 0.0))
		var gain := float(entry.get("gain", 0.0))
		if target <= 0.0 and gain < victim_gain:
			victim_gain = gain
			victim_slot = index
	if victim_slot < 0:
		for index in _bed_slots.size():
			var bed_event_id := str(_bed_slots[index])
			if bed_event_id.is_empty():
				continue
			var entry: Dictionary = _beds[bed_event_id]
			var gain := float(entry.get("gain", 0.0))
			if gain < victim_gain:
				victim_gain = gain
				victim_slot = index
	if victim_slot < 0:
		return -1
	var old_event_id := str(_bed_slots[victim_slot])
	if not old_event_id.is_empty():
		var old_player := _bed_players[victim_slot] as AudioStreamPlayer
		if old_player.playing:
			old_player.stop()
		old_player.stream = null
		_beds.erase(old_event_id)
	_bed_slots[victim_slot] = ""
	return victim_slot


func _apply_bed_volumes(stop_silent: bool) -> void:
	for event_id in _beds.keys():
		var entry: Dictionary = _beds[event_id]
		var slot := int(entry["slot"])
		var player := _bed_players[slot] as AudioStreamPlayer
		var event: Dictionary = entry["event"]
		var variants: Array = event.get("variants", [])
		if variants.is_empty():
			continue
		var stream := load_stream(str(variants[0]), true)
		if stream == null:
			continue
		if player.stream != stream:
			player.stream = stream
		player.bus = _resolve_bus(event, "Ambient.Beds")
		player.stream_paused = false
		var gain := float(entry.get("gain", 0.0))
		var base_db := float(event.get("bus_volume_db", 0.0))
		if gain <= 0.0001:
			player.volume_db = Rules.SILENT_DB
			if stop_silent and player.playing:
				player.stop()
			continue
		player.volume_db = base_db + linear_to_db(maxf(gain, 0.0001))
		if player.is_inside_tree() and not player.playing:
			player.play()


func _remove_stopped_beds() -> void:
	var remove_ids: Array = []
	for event_id in _beds.keys():
		var entry: Dictionary = _beds[event_id]
		if float(entry.get("target", 0.0)) <= 0.0001 and float(entry.get("gain", 0.0)) <= 0.0001:
			var slot := int(entry["slot"])
			var player := _bed_players[slot] as AudioStreamPlayer
			if player.playing:
				player.stop()
			player.stream = null
			_bed_slots[slot] = ""
			remove_ids.append(event_id)
	for event_id in remove_ids:
		_beds.erase(event_id)


func active_bed_events() -> Array[String]:
	var out: Array[String] = []
	for event_id in _beds.keys():
		if float((_beds[event_id] as Dictionary).get("target", 0.0)) > 0.0001:
			out.append(str(event_id))
	out.sort()
	return out


func bed_gains() -> Dictionary:
	var out: Dictionary = {}
	for event_id in _beds.keys():
		out[str(event_id)] = float((_beds[event_id] as Dictionary).get("gain", 0.0))
	return out


func active_bed_player_count() -> int:
	var count := 0
	for player in _bed_players:
		if (player as AudioStreamPlayer).stream != null and float((player as AudioStreamPlayer).volume_db) > Rules.SILENT_DB + 0.1:
			count += 1
	return count


func _compare_detail_candidates(a: Dictionary, b: Dictionary) -> bool:
	var ad := float(a.get("distance", 0.0))
	var bd := float(b.get("distance", 0.0))
	if absf(ad - bd) > 0.000001:
		return ad < bd
	return str(a.get("id", "")) < str(b.get("id", ""))


func _select_detail_active(listener_pos: Vector3) -> Array[String]:
	var candidates: Array = []
	for definition in _detail_defs:
		var def: Dictionary = definition
		var distance := listener_pos.distance_to(def["position"])
		candidates.append({"id": str(def["id"]), "distance": distance})
	candidates.sort_custom(_compare_detail_candidates)
	var active_ids: Array[String] = []
	for index in candidates.size():
		var id := str(candidates[index]["id"])
		_detail_targets[id] = 1.0 if index < Rules.DETAIL_EMITTERS_MAX else 0.0
		if index < Rules.DETAIL_EMITTERS_MAX:
			active_ids.append(id)
	return active_ids


func set_detail_emitters(emitters: Array, listener_pos: Vector3 = listener_position) -> Array[String]:
	_ensure_initialized()
	_detail_defs.clear()
	_detail_gains.clear()
	_detail_targets.clear()
	_detail_next_ms.clear()
	var now_ms := _now_ms()
	for raw in emitters:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var source: Dictionary = raw
		var id := str(source.get("id", ""))
		var event_id := str(source.get("event_id", ""))
		if id.is_empty() or event_id.is_empty() or not _events_by_id.has(event_id):
			continue
		var event: Dictionary = _events_by_id[event_id]
		if str(event.get("category", "")) != "detail_emitter":
			continue
		var position := Vector3.ZERO
		var raw_pos: Variant = source.get("position", Vector3.ZERO)
		if typeof(raw_pos) == TYPE_VECTOR3:
			position = raw_pos as Vector3
		elif typeof(raw_pos) == TYPE_ARRAY and (raw_pos as Array).size() >= 3:
			var pos_arr: Array = raw_pos
			position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		var interval_s := maxf(0.25, float(source.get("interval_s", 4.0)))
		var gain_db := float(source.get("gain_db", 0.0))
		var phase_s := float(source.get("phase_s", -1.0))
		if phase_s < 0.0:
			phase_s = float(abs(id.hash()) % 1000) / 1000.0 * interval_s
		_detail_defs.append({
			"id": id,
			"event_id": event_id,
			"position": position,
			"interval_s": interval_s,
			"gain_db": gain_db,
			"phase_s": phase_s,
		})
		_detail_gains[id] = 0.0
		_detail_targets[id] = 0.0
		_detail_next_ms[id] = now_ms + int(round(phase_s * 1000.0))
	var active := _select_detail_active(listener_pos)
	return active


func update_detail_emitters(listener_pos: Vector3, delta: float = 0.0, now_ms: int = -1) -> Dictionary:
	_ensure_initialized()
	var now := _now_ms() if now_ms < 0 else now_ms
	var active_ids := _select_detail_active(listener_pos)
	var step := 0.0
	if delta > 0.0 and detail_fade_s > 0.0:
		step = delta / detail_fade_s
	var triggered := 0
	for definition in _detail_defs:
		var def: Dictionary = definition
		var id := str(def["id"])
		var target := float(_detail_targets.get(id, 0.0))
		var current := float(_detail_gains.get(id, 0.0))
		var next_gain := move_toward(current, target, step)
		_detail_gains[id] = next_gain
		if target > 0.0 and next_gain > 0.05 and now >= int(_detail_next_ms.get(id, now)):
			var fade_db := 0.0 if next_gain >= 0.999 else linear_to_db(maxf(next_gain, 0.0001))
			var opts := {"now_ms": now, "gain_db": float(def["gain_db"]) + fade_db}
			play_at(str(def["event_id"]), def["position"], opts)
			_detail_next_ms[id] = now + int(round(float(def["interval_s"]) * 1000.0))
			_stats["detail_triggers"] = int(_stats.get("detail_triggers", 0)) + 1
			triggered += 1
	return {"active": active_ids, "gains": _detail_gains.duplicate(), "triggered": triggered}


func active_detail_emitter_ids() -> Array[String]:
	var out: Array[String] = []
	for id in _detail_targets.keys():
		if float(_detail_targets[id]) > 0.5:
			out.append(str(id))
	out.sort()
	return out


func detail_emitter_gains() -> Dictionary:
	return _detail_gains.duplicate()


func stop_detail_emitters() -> int:
	var count := _detail_defs.size()
	_detail_defs.clear()
	_detail_gains.clear()
	_detail_targets.clear()
	_detail_next_ms.clear()
	return count


func zone_names() -> Array[String]:
	_ensure_initialized()
	var out: Array[String] = []
	for key in _zones.keys():
		out.append(str(key))
	out.sort()
	return out


func zone_spec(zone_name: String) -> Dictionary:
	_ensure_initialized()
	var entry: Variant = _zones.get(zone_name, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	return (entry as Dictionary).duplicate(true)


func configure_reverb_zone(area: Area3D, zone_name: String) -> bool:
	_ensure_initialized()
	if area == null:
		return false
	var spec := zone_spec(zone_name)
	if spec.is_empty():
		return false
	var reverb_bus := str(spec.get("reverb_bus", ""))
	area.collision_layer = 2
	area.reverb_bus_name = reverb_bus
	area.reverb_bus_enabled = not reverb_bus.is_empty()
	area.reverb_bus_amount = float(spec.get("amount", 0.0))
	area.reverb_bus_uniformity = 0.6
	area.audio_bus_override = true
	area.audio_bus_name = str(spec.get("bus", "World"))
	area.monitoring = true
	return true


func create_reverb_zone(zone_name: String, size: Vector3 = Vector3(10.0, 4.0, 10.0), position: Vector3 = Vector3.ZERO) -> Area3D:
	_ensure_initialized()
	if zone_spec(zone_name).is_empty():
		return null
	var area := Area3D.new()
	area.name = "Zone_" + zone_name
	area.position = position
	if not configure_reverb_zone(area, zone_name):
		area.free()
		return null
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape_node.shape = box
	area.add_child(shape_node)
	return area


func apply_settings(raw: Variant) -> Dictionary:
	if not _initialized:
		initialize()
	_settings = Rules.normalize_settings(raw)
	_refresh_bus_levels()
	return _settings.duplicate(true)


func current_settings() -> Dictionary:
	return _settings.duplicate(true)


func set_category_volume(category: String, percent: float) -> float:
	_ensure_initialized()
	var bus_name := Rules.category_bus_name(category)
	if bus_name.is_empty():
		return Rules.SILENT_DB
	var clamped := clampf(percent, 0.0, 100.0)
	_settings[Rules.bus_setting_key(bus_name)] = clamped
	_refresh_bus_levels()
	return Rules.perceptual_volume_db(clamped)


func set_category_muted(category: String, muted: bool) -> bool:
	_ensure_initialized()
	var bus_name := Rules.category_bus_name(category)
	if bus_name.is_empty():
		return false
	_category_muted[bus_name] = muted
	_refresh_bus_levels()
	return true


func set_muted(muted: bool) -> void:
	_ensure_initialized()
	_settings["muted"] = muted
	_settings["sound_enabled"] = not muted
	_refresh_bus_levels()


func set_paused(paused: bool) -> void:
	_ensure_initialized()
	_paused = paused
	_refresh_bus_levels()


func is_paused_ducked() -> bool:
	return _paused


func set_window_focused(focused: bool) -> void:
	_ensure_initialized()
	_window_focused = focused
	_refresh_bus_levels()


func is_window_focus_ducked() -> bool:
	return not _window_focused


func trigger_combat_duck(amount: float = 1.0, hold_s: float = 0.25) -> void:
	_ensure_initialized()
	_combat_duck_amount = clampf(amount, 0.0, 1.0)
	_combat_duck_hold_s = maxf(_combat_duck_hold_s, maxf(hold_s, 0.0))


func combat_duck_value() -> float:
	return _combat_duck_value


func set_music_state(state: String, immediate: bool = false) -> String:
	_ensure_initialized()
	var resolved := state if Rules.MUSIC_STATE_DB.has(state) else "silent"
	_music_state = resolved
	set_music_gain_db(Rules.music_state_db(resolved), 0.0 if immediate else 1.0, immediate)
	return resolved


func set_music_gain_db(gain_db: float, fade_s: float = 0.0, immediate: bool = false) -> void:
	_ensure_initialized()
	var target := clampf(gain_db, Rules.SILENT_DB, 12.0)
	if immediate or fade_s <= 0.0:
		_music_gain_target_db = target
		_music_gain_current_db = target
		_music_gain_rate_db_s = 0.0
	else:
		_music_gain_target_db = target
		_music_gain_rate_db_s = absf(target - _music_gain_current_db) / fade_s
	_refresh_bus_levels()


func get_music_state() -> String:
	return _music_state


func get_music_gain_db() -> float:
	return _music_gain_current_db


func _refresh_bus_levels() -> void:
	var muted_global := bool(_settings.get("muted", false))
	for bus_name in Rules.TOP_LEVEL_BUSES:
		var index := AudioServer.get_bus_index(bus_name)
		if index == -1:
			continue
		var percent := Rules.bus_percent(_settings, bus_name)
		var db := Rules.perceptual_volume_db(percent) + Rules.bus_mix_trim_db(bus_name)
		if bus_name == "Music":
			db += _music_gain_current_db + Rules.COMBAT_DUCK_MUSIC_DB * _combat_duck_value
		elif bus_name == "Ambient":
			db += Rules.COMBAT_DUCK_AMBIENT_DB * _combat_duck_value
		var factor := 1.0
		if bus_name != "Master":
			if not _window_focused:
				factor *= Rules.FOCUS_UI_DUCK_LINEAR if bus_name == "UI" else Rules.FOCUS_DUCK_LINEAR
			if _paused and bus_name != "UI":
				factor *= Rules.PAUSE_DUCK_LINEAR
		if factor < 0.999:
			db += linear_to_db(maxf(factor, 0.0001))
		var mute := percent <= 0.0
		if bus_name == "Master" and muted_global:
			mute = true
		if bool(_category_muted.get(bus_name, false)):
			mute = true
		AudioServer.set_bus_volume_db(index, clampf(db, -100.0, 12.0))
		AudioServer.set_bus_mute(index, mute)


func advance_fades(delta: float) -> void:
	if not _initialized or delta <= 0.0:
		return
	var bus_changed := false
	var bed_step := delta / maxf(bed_fade_s, 0.001)
	for event_id in _beds.keys():
		var entry: Dictionary = _beds[event_id]
		var current := float(entry.get("gain", 0.0))
		var target := float(entry.get("target", 0.0))
		var next := move_toward(current, target, bed_step)
		if absf(next - current) > 0.00001:
			entry["gain"] = next
	_apply_bed_volumes(true)
	_remove_stopped_beds()
	if absf(_music_gain_current_db - _music_gain_target_db) > 0.00001:
		var step_db := _music_gain_rate_db_s * delta
		if step_db <= 0.0:
			step_db = absf(_music_gain_target_db - _music_gain_current_db)
		_music_gain_current_db = move_toward(_music_gain_current_db, _music_gain_target_db, step_db)
		bus_changed = true
	var previous_duck := _combat_duck_value
	if _combat_duck_hold_s > 0.0:
		var hold_step := minf(delta, _combat_duck_hold_s)
		_combat_duck_hold_s -= hold_step
		if hold_step > 0.0:
			_combat_duck_value = move_toward(_combat_duck_value, _combat_duck_amount, hold_step / Rules.COMBAT_DUCK_ATTACK_S)
		var remainder := delta - hold_step
		if remainder > 0.0 and _combat_duck_hold_s <= 0.0:
			_combat_duck_value = move_toward(_combat_duck_value, 0.0, remainder / Rules.COMBAT_DUCK_RELEASE_S)
	elif _combat_duck_value > 0.0:
		_combat_duck_value = move_toward(_combat_duck_value, 0.0, delta / Rules.COMBAT_DUCK_RELEASE_S)
	if absf(_combat_duck_value - previous_duck) > 0.00001:
		bus_changed = true
	if bus_changed:
		_refresh_bus_levels()


func _process(delta: float) -> void:
	if not _initialized or delta <= 0.0:
		return
	advance_fades(delta)
	_release_expired(_now_ms())
	if not _delayed_events.is_empty():
		process_delayed_events()


func limiter_config() -> Dictionary:
	_ensure_initialized()
	var index := AudioServer.get_bus_index("Master")
	var found := false
	var ceiling := 99.0
	var pre_gain := 0.0
	var release := 0.0
	if index != -1:
		for effect_index in AudioServer.get_bus_effect_count(index):
			var effect := AudioServer.get_bus_effect(index, effect_index)
			if effect != null and effect.get_class() == "AudioEffectHardLimiter":
				found = true
				ceiling = float(effect.get("ceiling_db"))
				pre_gain = float(effect.get("pre_gain_db"))
				release = float(effect.get("release"))
	var cap_ok := found and ceiling <= Rules.MASTER_TRUE_PEAK_CEILING_DBTP + 0.001 and pre_gain <= 0.001
	return {
		"present": found,
		"ceiling_db": ceiling,
		"pre_gain_db": pre_gain,
		"release": release,
		"hard_cap_ok": cap_ok,
	}


func peak_meter_snapshot() -> Dictionary:
	_ensure_initialized()
	var index := AudioServer.get_bus_index("Master")
	var left := -200.0
	var right := -200.0
	if index != -1:
		left = AudioServer.get_bus_peak_volume_left_db(index, 0)
		right = AudioServer.get_bus_peak_volume_right_db(index, 0)
	var limiter := limiter_config()
	var ceiling := float(limiter.get("ceiling_db", Rules.MASTER_TRUE_PEAK_CEILING_DBTP))
	return {
		"bus": "Master",
		"bus_index": index,
		"left_db": left,
		"right_db": right,
		"ceiling_db": ceiling,
		"within_ceiling": left <= ceiling + 0.001 and right <= ceiling + 0.001,
		"dummy_driver_silent": left <= -100.0 and right <= -100.0,
		"driver": AudioServer.get_driver_name(),
		"mix_rate_hz": AudioServer.get_mix_rate(),
	}


func run_limiter_stress_check(iterations: int = 24) -> Dictionary:
	_ensure_initialized()
	var candidates: Array[String] = []
	for event_id in _events_by_id.keys():
		var event: Dictionary = _events_by_id[event_id]
		if str(event.get("kind", "")) != "one_shot":
			continue
		if str(event.get("category", "")) in ["weapon_rifle", "weapon_mg", "explosion", "artillery"]:
			candidates.append(str(event_id))
	candidates.sort()
	var attempted := 0
	for i in maxi(1, iterations):
		if candidates.is_empty():
			break
		var event_id := candidates[i % candidates.size()]
		var result := play_at(event_id, listener_position + Vector3(5.0 + float(i % 12), 0.0, 0.0), {"now_ms": _now_ms()})
		if not bool(result.get("played", false)):
			play_event(event_id, {"now_ms": _now_ms()})
		attempted += 1
	return {
		"attempted": attempted,
		"active": active_total(),
		"peak": peak_meter_snapshot(),
		"limiter": limiter_config(),
		"stats": stats(),
	}


func stop_all_voices() -> void:
	for entry in _active_2d:
		var player := entry.get("player") as AudioStreamPlayer
		if player != null and is_instance_valid(player) and player.playing:
			player.stop()
	for entry in _active_3d:
		var player_3d := entry.get("player") as AudioStreamPlayer3D
		if player_3d != null and is_instance_valid(player_3d) and player_3d.playing:
			player_3d.stop()
	_active_2d.clear()
	_active_3d.clear()
