extends Node

## Audio manager autoload: ensures Master/Music/SFX/Ambient/UI buses, owns
## pooled 2D/3D one-shot voices, loop layers for ambient/music beds, and
## applies persisted audio/accessibility settings. Headless-safe: missing
## streams are skipped and dummy-driver playback is harmless.

const POOL_2D_SIZE := 12
const POOL_3D_SIZE := 20
const FADE_PER_SECOND := 1.8
const PAUSE_DUCK_LINEAR := 0.35
const FOCUS_DUCK_LINEAR := 0.5
const FOCUS_UI_DUCK_LINEAR := 0.75
const SILENT_DB := -80.0
const LOOP_EPSILON := 0.001

var _buses_ready := false
var _settings: Dictionary = {}
var _stream_cache: Dictionary = {}
var _loop_players: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _next_2d := 0
var _next_3d := 0
var _rng := RandomNumberGenerator.new()
var _music_state := "silent"
var _music_targets: Dictionary = {}
var _music_gains: Dictionary = {}
var _ambient_targets: Dictionary = {}
var _ambient_gains: Dictionary = {}
var _paused := false
var _window_focused := true
var play_counts: Dictionary = {}
var last_played_sound := ""
var last_played_position := Vector3.ZERO
var _initialized := false


func _ready() -> void:
	_ensure_initialized()
	load_profile_settings()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_rng.seed = 0x4A414E55
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	_build_pools()
	_reset_layers()
	if _settings.is_empty():
		_settings = AudioRules.normalize_settings({})


func load_profile_settings() -> void:
	_ensure_initialized()
	var initial: Dictionary = {}
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	var game_state: Node = tree.root.get_node_or_null("GameState") if tree != null and tree.root != null else null
	if game_state != null:
		var profile_variant: Variant = game_state.get("profile")
		if typeof(profile_variant) == TYPE_DICTIONARY:
			var raw_settings: Variant = (profile_variant as Dictionary).get("settings", {})
			if typeof(raw_settings) == TYPE_DICTIONARY:
				initial = raw_settings as Dictionary
	apply_settings(initial)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		set_window_focused(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		set_window_focused(true)


func _reset_layers() -> void:
	_music_state = "silent"
	_music_targets = AudioRules.music_layer_gains("silent")
	_music_gains = _music_targets.duplicate(true)
	_ambient_targets = AudioRules.ambient_gains({})
	_ambient_gains = _ambient_targets.duplicate(true)


func ensure_buses() -> void:
	if _buses_ready:
		return
	_buses_ready = true
	for bus_name in AudioRules.BUSES:
		var index := AudioServer.get_bus_index(bus_name)
		if index == -1:
			AudioServer.add_bus()
			index = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
		if bus_name != "Master":
			AudioServer.set_bus_send(index, "Master")


func _build_pools() -> void:
	if _pool_2d.is_empty():
		for i in range(POOL_2D_SIZE):
			var player_2d := AudioStreamPlayer.new()
			player_2d.name = "Voice2D_%d" % i
			add_child(player_2d)
			_pool_2d.append(player_2d)
	if _pool_3d.is_empty():
		for i in range(POOL_3D_SIZE):
			var player_3d := AudioStreamPlayer3D.new()
			player_3d.name = "Voice3D_%d" % i
			player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			player_3d.panning_strength = 1.0
			add_child(player_3d)
			_pool_3d.append(player_3d)


func apply_settings(raw_settings: Variant) -> void:
	_ensure_initialized()
	ensure_buses()
	_settings = AudioRules.normalize_settings(raw_settings)
	_refresh_bus_levels()


func current_settings() -> Dictionary:
	return _settings.duplicate(true)


func _refresh_bus_levels() -> void:
	if not _buses_ready:
		return
	var muted := bool(_settings.get("muted", false))
	for bus_name in AudioRules.BUSES:
		var index := AudioServer.get_bus_index(bus_name)
		if index == -1:
			continue
		var base_db := AudioRules.bus_volume_db(_settings, bus_name)
		if base_db <= SILENT_DB + 0.5:
			AudioServer.set_bus_volume_db(index, SILENT_DB)
			AudioServer.set_bus_mute(index, true)
			continue
		var factor := 1.0
		if bus_name != "Master":
			if not _window_focused:
				factor *= FOCUS_UI_DUCK_LINEAR if bus_name == "UI" else FOCUS_DUCK_LINEAR
			if _paused and bus_name != "UI":
				factor *= PAUSE_DUCK_LINEAR
		var db := base_db
		if factor < 0.999:
			db += linear_to_db(factor)
		AudioServer.set_bus_volume_db(index, maxf(SILENT_DB, db))
		AudioServer.set_bus_mute(index, muted and bus_name == "Master")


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


func _load_stream(sound_name: String) -> AudioStream:
	if _stream_cache.has(sound_name):
		return _stream_cache[sound_name] as AudioStream
	var path := AudioRules.sound_path(sound_name)
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var resource: Variant = load(path)
		if resource is AudioStream:
			stream = resource as AudioStream
	_stream_cache[sound_name] = stream
	return stream


func _stream_for_spec(spec: Dictionary) -> AudioStream:
	var sound_name := str(spec.get("name", ""))
	var stream := _load_stream(sound_name)
	if stream == null:
		return null
	if bool(spec.get("loop", false)):
		_configure_loop_stream(stream)
	return stream


func _configure_loop_stream(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true


func _record_play(sound_name: String) -> void:
	play_counts[sound_name] = int(play_counts.get(sound_name, 0)) + 1
	last_played_sound = sound_name


func reset_play_stats() -> void:
	play_counts.clear()
	last_played_sound = ""
	last_played_position = Vector3.ZERO


func _acquire_2d_voice() -> AudioStreamPlayer:
	for i in range(_pool_2d.size()):
		var index := (_next_2d + i) % _pool_2d.size()
		if not _pool_2d[index].playing:
			_next_2d = (index + 1) % _pool_2d.size()
			return _pool_2d[index]
	var fallback := _pool_2d[_next_2d % _pool_2d.size()]
	_next_2d = (_next_2d + 1) % _pool_2d.size()
	return fallback


func _acquire_3d_voice() -> AudioStreamPlayer3D:
	for i in range(_pool_3d.size()):
		var index := (_next_3d + i) % _pool_3d.size()
		if not _pool_3d[index].playing:
			_next_3d = (index + 1) % _pool_3d.size()
			return _pool_3d[index]
	var fallback := _pool_3d[_next_3d % _pool_3d.size()]
	_next_3d = (_next_3d + 1) % _pool_3d.size()
	return fallback


func _pitch_with_jitter(spec: Dictionary, opts: Dictionary) -> float:
	var pitch := 1.0
	if opts.has("pitch"):
		pitch = float(opts.get("pitch", 1.0))
	else:
		var jitter := float(spec.get("pitch_jitter", 0.0))
		if jitter > 0.0:
			pitch += _rng.randf_range(-jitter, jitter)
	if opts.has("pitch_jitter"):
		var extra_jitter := float(opts.get("pitch_jitter", 0.0))
		if extra_jitter > 0.0:
			pitch += _rng.randf_range(-extra_jitter, extra_jitter)
	return clampf(pitch, 0.55, 1.65)


func _gain_with_jitter(spec: Dictionary, opts: Dictionary) -> float:
	var gain_db := float(spec.get("volume_db", 0.0)) + float(opts.get("volume_db", 0.0))
	var jitter_db := float(spec.get("gain_jitter_db", 0.0))
	if jitter_db > 0.0:
		gain_db += _rng.randf_range(-jitter_db, jitter_db)
	return clampf(gain_db, -60.0, 12.0)


func play(sound_name: String, opts: Dictionary = {}) -> AudioStreamPlayer:
	_ensure_initialized()
	if not AudioRules.ALL_SOUNDS.has(sound_name):
		return null
	_record_play(sound_name)
	var spec := AudioRules.sound_spec(sound_name)
	var stream := _stream_for_spec(spec)
	if stream == null:
		return null
	var player := _acquire_2d_voice()
	if player == null:
		return null
	player.stream = stream
	var bus_name := str(opts.get("bus", spec.get("bus", "SFX")))
	player.bus = bus_name if AudioServer.get_bus_index(bus_name) != -1 else "SFX"
	player.volume_db = _gain_with_jitter(spec, opts)
	player.pitch_scale = _pitch_with_jitter(spec, opts)
	player.stream_paused = false
	if player.is_inside_tree():
		player.play()
	return player


func play_3d(sound_name: String, world_pos: Vector3, opts: Dictionary = {}) -> AudioStreamPlayer3D:
	_ensure_initialized()
	if not AudioRules.ALL_SOUNDS.has(sound_name):
		return null
	_record_play(sound_name)
	last_played_position = world_pos
	var spec := AudioRules.sound_spec(sound_name)
	var stream := _stream_for_spec(spec)
	if stream == null:
		return null
	var player := _acquire_3d_voice()
	if player == null:
		return null
	player.stream = stream
	var bus_name := str(opts.get("bus", spec.get("bus", "SFX")))
	player.bus = bus_name if AudioServer.get_bus_index(bus_name) != -1 else "SFX"
	player.volume_db = _gain_with_jitter(spec, opts)
	player.pitch_scale = _pitch_with_jitter(spec, opts)
	player.max_distance = maxf(5.0, float(opts.get("max_distance", spec.get("max_distance", 80.0))))
	player.unit_size = maxf(0.5, float(opts.get("unit_size", spec.get("unit_size", 6.0))))
	if player.is_inside_tree():
		player.global_position = world_pos
	else:
		player.position = world_pos
	player.stream_paused = false
	if player.is_inside_tree():
		player.play()
	return player


func play_ui(sound_name: String) -> AudioStreamPlayer:
	return play(sound_name)


func _ensure_loop_player(sound_name: String) -> AudioStreamPlayer:
	if _loop_players.has(sound_name):
		return _loop_players[sound_name] as AudioStreamPlayer
	var spec := AudioRules.sound_spec(sound_name)
	spec["loop"] = true
	var stream := _stream_for_spec(spec)
	if stream == null:
		_loop_players[sound_name] = null
		return null
	var player := AudioStreamPlayer.new()
	player.name = "Loop_" + sound_name
	player.stream = stream
	player.bus = str(spec.get("bus", "Ambient"))
	player.volume_db = SILENT_DB
	add_child(player)
	_loop_players[sound_name] = player
	return player


func set_music_state(state: String, immediate: bool = false) -> void:
	_ensure_initialized()
	var resolved := state if AudioRules.MUSIC_STATE_GAINS.has(state) else "silent"
	_music_state = resolved
	_music_targets = AudioRules.music_layer_gains(resolved)
	for layer in _music_targets.keys():
		if float(_music_targets[layer]) > LOOP_EPSILON:
			_ensure_loop_player(str(AudioRules.MUSIC_LAYERS[layer]))
	if immediate:
		_music_gains = _music_targets.duplicate(true)
		_apply_music_volumes(true)
	else:
		_apply_music_volumes(false)


func get_music_state() -> String:
	return _music_state


func get_music_targets() -> Dictionary:
	return _music_targets.duplicate(true)


func get_music_gains() -> Dictionary:
	return _music_gains.duplicate(true)


func update_ambient(state: Dictionary, immediate: bool = false) -> void:
	_ensure_initialized()
	_ambient_targets = AudioRules.ambient_gains(state)
	for layer in _ambient_targets.keys():
		if float(_ambient_targets[layer]) > LOOP_EPSILON:
			_ensure_loop_player(str(AudioRules.AMBIENT_LAYERS[layer]))
	if immediate:
		_ambient_gains = _ambient_targets.duplicate(true)
		_apply_ambient_volumes(true)
	else:
		_apply_ambient_volumes(false)


func get_ambient_targets() -> Dictionary:
	return _ambient_targets.duplicate(true)


func get_ambient_gains() -> Dictionary:
	return _ambient_gains.duplicate(true)


func enter_menu() -> void:
	_ensure_initialized()
	_paused = false
	_refresh_bus_levels()
	update_ambient({}, true)
	set_music_state("menu", true)


func enter_result(result: String) -> void:
	_ensure_initialized()
	_paused = false
	_refresh_bus_levels()
	update_ambient({}, true)
	set_music_state("debrief", true)
	play(AudioRules.music_sting_for_result(result))


func stop_ambient() -> void:
	update_ambient({}, true)


func _apply_music_volumes(stop_silent: bool) -> void:
	for layer in AudioRules.MUSIC_LAYERS.keys():
		var sound_name := str(AudioRules.MUSIC_LAYERS[layer])
		var player := _loop_players.get(sound_name, null) as AudioStreamPlayer
		if player == null:
			continue
		var gain := float(_music_gains.get(layer, 0.0))
		if gain <= LOOP_EPSILON:
			player.volume_db = SILENT_DB
			if stop_silent and player.playing:
				player.stop()
			continue
		if player.is_inside_tree() and not player.playing:
			player.play()
		player.volume_db = float(AudioRules.MUSIC_LAYER_DB.get(layer, 0.0)) + linear_to_db(maxf(gain, 0.0001))


func _apply_ambient_volumes(stop_silent: bool) -> void:
	for layer in AudioRules.AMBIENT_LAYERS.keys():
		var sound_name := str(AudioRules.AMBIENT_LAYERS[layer])
		var player := _loop_players.get(sound_name, null) as AudioStreamPlayer
		if player == null:
			continue
		var gain := float(_ambient_gains.get(layer, 0.0))
		if gain <= LOOP_EPSILON:
			player.volume_db = SILENT_DB
			if stop_silent and player.playing:
				player.stop()
			continue
		if player.is_inside_tree() and not player.playing:
			player.play()
		player.volume_db = float(AudioRules.AMBIENT_LAYER_DB.get(layer, 0.0)) + linear_to_db(maxf(gain, 0.0001))


func _process(delta: float) -> void:
	if delta <= 0.0 or not _initialized:
		return
	var step := delta * FADE_PER_SECOND
	var music_changed := false
	for layer in _music_targets.keys():
		var current := float(_music_gains.get(layer, 0.0))
		var target := float(_music_targets[layer])
		var next := move_toward(current, target, step)
		if absf(next - current) > 0.0001:
			_music_gains[layer] = next
			music_changed = true
	var ambient_changed := false
	for layer in _ambient_targets.keys():
		var current_ambient := float(_ambient_gains.get(layer, 0.0))
		var target_ambient := float(_ambient_targets[layer])
		var next_ambient := move_toward(current_ambient, target_ambient, step)
		if absf(next_ambient - current_ambient) > 0.0001:
			_ambient_gains[layer] = next_ambient
			ambient_changed = true
	if music_changed or ambient_changed:
		_apply_music_volumes(true)
		_apply_ambient_volumes(true)


func voice_pool_sizes() -> Dictionary:
	return {"2d": _pool_2d.size(), "3d": _pool_3d.size()}


func active_voice_count() -> int:
	var active := 0
	for player in _pool_2d:
		if player.playing:
			active += 1
	for player_3d in _pool_3d:
		if player_3d.playing:
			active += 1
	return active


func loop_player_count() -> int:
	var count := 0
	for key in _loop_players.keys():
		if _loop_players[key] != null:
			count += 1
	return count


func is_sound_loaded(sound_name: String) -> bool:
	return _load_stream(sound_name) != null


func bus_index(bus_name: String) -> int:
	return AudioServer.get_bus_index(bus_name)
