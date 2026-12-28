extends Node

const ProbeMath := preload("res://audio_probe_math.gd")

var players_2d: Array = []
var players_3d: Array = []
var active_2d: Array = []
var active_3d: Array = []
var log_events: Array = []
var stats := {
	"played_2d": 0,
	"played_3d": 0,
	"stolen": 0,
	"dropped_far": 0,
	"dropped_cap": 0,
	"dropped_priority": 0,
	"occluded_routed": 0,
	"stopped_far": 0,
	"stolen_ids": [],
}
var rng := RandomNumberGenerator.new()
var bus_for_bus_name := ""


func _ready() -> void:
	rng.seed = 1337


func setup() -> void:
	rng.seed = 1337
	for i in ProbeMath.VOICES_2D_MAX:
		var player := AudioStreamPlayer.new()
		player.name = "Voice2D_%02d" % i
		add_child(player)
		players_2d.append(player)
	for i in ProbeMath.VOICES_3D_MAX:
		var player3d := AudioStreamPlayer3D.new()
		player3d.name = "Voice3D_%02d" % i
		player3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player3d.max_db = 0.0
		player3d.panning_strength = 1.0
		player3d.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		player3d.area_mask = 2
		add_child(player3d)
		players_3d.append(player3d)


func reset_active() -> void:
	for player in players_2d:
		player.stop()
	for player in players_3d:
		player.stop()
	active_2d.clear()
	active_3d.clear()


func _release_expired(now_ms: int) -> void:
	var kept_2d: Array = []
	for entry in active_2d:
		if now_ms < int(entry["ends_ms"]):
			kept_2d.append(entry)
	active_2d = kept_2d
	var kept_3d: Array = []
	for entry in active_3d:
		if now_ms < int(entry["ends_ms"]):
			kept_3d.append(entry)
	active_3d = kept_3d


func active_total() -> int:
	return active_2d.size() + active_3d.size()


func _pick_2d_player(now_ms: int, incoming_score: float) -> Dictionary:
	for entry in active_2d:
		if not bool(entry["playing"]):
			continue
	for i in players_2d.size():
		var used := false
		for entry in active_2d:
			if entry["player_index"] == i:
				used = true
				break
		if not used:
			return {"index": i, "stolen": false}
	if active_2d.is_empty():
		return {"index": -1, "stolen": false}
	var victim_index := 0
	var victim_score := 1.0e18
	for idx in active_2d.size():
		var entry: Dictionary = active_2d[idx]
		if int(entry["event_priority"]) == 100:
			continue
		if float(entry["score"]) < victim_score:
			victim_score = float(entry["score"])
			victim_index = idx
	if victim_score >= 1.0e17 or incoming_score <= victim_score:
		return {"index": -1, "stolen": false}
	var victim: Dictionary = active_2d[victim_index]
	var victim_player: AudioStreamPlayer = players_2d[int(victim["player_index"])]
	victim_player.stop()
	active_2d.remove_at(victim_index)
	stats["stolen"] = int(stats["stolen"]) + 1
	(stats["stolen_ids"] as Array).append(victim["event_id"])
	return {"index": int(victim["player_index"]), "stolen": true}


func play_2d(event: Dictionary, stream: AudioStream, now_ms: int) -> Dictionary:
	_release_expired(now_ms)
	if active_total() >= ProbeMath.CONCURRENT_STREAMS_MAX:
		stats["dropped_cap"] = int(stats["dropped_cap"]) + 1
		return {"played": false, "reason": "concurrent_stream_cap"}
	var score := float(event.get("priority_score", 50.0))
	var slot := _pick_2d_player(now_ms, score)
	if int(slot["index"]) < 0:
		stats["dropped_priority"] = int(stats["dropped_priority"]) + 1
		return {"played": false, "reason": "pool_or_priority"}
	var index := int(slot["index"])
	var player: AudioStreamPlayer = players_2d[index]
	player.stream = stream
	player.bus = str(event.get("bus", "SFX"))
	player.volume_db = float(event.get("bus_volume_db", 0.0))
	player.pitch_scale = 1.0
	player.play()
	var length_ms := maxf(stream.get_length(), 0.05) * 1000.0
	var entry := {
		"player_index": index,
		"event_id": str(event.get("event_id", "")),
		"score": score,
		"event_priority": int(event.get("priority_score", 50.0)),
		"start_ms": now_ms,
		"ends_ms": now_ms + int(length_ms),
		"playing": true,
	}
	active_2d.append(entry)
	stats["played_2d"] = int(stats["played_2d"]) + 1
	return {"played": true, "player_index": index, "bus": player.bus, "stolen": bool(slot["stolen"])}


func _find_free_3d() -> int:
	for i in players_3d.size():
		var used := false
		for entry in active_3d:
			if entry["player_index"] == i:
				used = true
				break
		if not used:
			return i
	return -1


func _active_same_event(event_id: String) -> Array:
	var out: Array = []
	for entry in active_3d:
		if entry["event_id"] == event_id:
			out.append(entry)
	return out


func play_3d(
	event: Dictionary,
	stream: AudioStream,
	world_pos: Vector3,
	listener_pos: Vector3,
	now_ms: int,
	occluded: bool = false,
	force_max_distance: float = -1.0
) -> Dictionary:
	_release_expired(now_ms)
	if active_total() >= ProbeMath.CONCURRENT_STREAMS_MAX:
		stats["dropped_cap"] = int(stats["dropped_cap"]) + 1
		return {"played": false, "reason": "concurrent_stream_cap"}
	var max_distance := float(event.get("max_distance_m", 0.0))
	if force_max_distance >= 0.0:
		max_distance = force_max_distance
	var distance := world_pos.distance_to(listener_pos)
	var event_id := str(event.get("event_id", ""))
	if not ProbeMath.should_play_3d(distance, max_distance):
		stats["dropped_far"] = int(stats["dropped_far"]) + 1
		return {"played": false, "reason": "beyond_max_distance", "distance_m": distance, "max_distance_m": max_distance}
	var tier := ProbeMath.distance_tier(distance)
	if tier == "bed":
		stats["dropped_far"] = int(stats["dropped_far"]) + 1
		return {"played": false, "reason": "distance_bed_merge", "tier": tier, "distance_m": distance}
	var score := ProbeMath.priority_score(float(event.get("priority_score", 50.0)), distance, max_distance)
	var cap := maxi(1, int(event.get("concurrency_cap", 1)))
	var stole := false
	var same_event := _active_same_event(event_id)
	if same_event.size() >= cap:
		var oldest: Dictionary = same_event[0]
		if score <= float(oldest["score"]):
			stats["dropped_cap"] = int(stats["dropped_cap"]) + 1
			return {"played": false, "reason": "concurrency_cap", "event_id": event_id, "stolen": false}
		var oldest_index := active_3d.find(oldest)
		var old_player: AudioStreamPlayer3D = players_3d[int(oldest["player_index"])]
		old_player.stop()
		active_3d.remove_at(oldest_index)
		stats["stolen"] = int(stats["stolen"]) + 1
		(stats["stolen_ids"] as Array).append(oldest["event_id"])
		stole = true
	var index := _find_free_3d()
	if index < 0:
		if active_3d.is_empty():
			stats["dropped_priority"] = int(stats["dropped_priority"]) + 1
			return {"played": false, "reason": "pool_full"}
		var victim_index := 0
		var victim_score := 1.0e18
		for idx in active_3d.size():
			var entry: Dictionary = active_3d[idx]
			if int(entry["event_priority"]) >= 90:
				continue
			if float(entry["score"]) < victim_score:
				victim_score = float(entry["score"])
				victim_index = idx
		if victim_score >= 1.0e17 or score <= victim_score:
			stats["dropped_priority"] = int(stats["dropped_priority"]) + 1
			return {"played": false, "reason": "pool_or_priority"}
		var victim: Dictionary = active_3d[victim_index]
		index = int(victim["player_index"])
		var victim_player: AudioStreamPlayer3D = players_3d[index]
		victim_player.stop()
		active_3d.remove_at(victim_index)
		stats["stolen"] = int(stats["stolen"]) + 1
		(stats["stolen_ids"] as Array).append(victim["event_id"])
		stole = true
	var player: AudioStreamPlayer3D = players_3d[index]
	player.stream = stream
	var target_bus := "Occluded" if occluded else str(event.get("bus", "SFX"))
	player.bus = target_bus
	if occluded:
		stats["occluded_routed"] = int(stats["occluded_routed"]) + 1
	player.position = world_pos
	player.max_distance = maxf(max_distance, 0.01) if max_distance > 0.0 else 0.0
	player.unit_size = maxf(float(event.get("unit_size_m", 5.0)), 0.1)
	player.volume_db = float(event.get("bus_volume_db", 0.0)) + rng.randf_range(-float(event.get("random_volume_db", 0.0)), float(event.get("random_volume_db", 0.0)))
	player.pitch_scale = 1.0 + rng.randf_range(-float(event.get("random_pitch_pct", 0.0)) / 100.0, float(event.get("random_pitch_pct", 0.0)) / 100.0)
	player.attenuation_filter_cutoff_hz = 4800.0
	player.attenuation_filter_db = -20.0
	player.play()
	var length_ms := maxf(stream.get_length(), 0.05) * 1000.0 / maxf(player.pitch_scale, 0.1)
	var entry := {
		"player_index": index,
		"event_id": event_id,
		"score": score,
		"event_priority": int(event.get("priority_score", 50.0)),
		"start_ms": now_ms,
		"ends_ms": now_ms + int(length_ms),
		"bus": target_bus,
		"occluded": occluded,
		"distance_m": distance,
		"tier": tier,
		"max_distance_m": max_distance,
		"position": world_pos,
	}
	active_3d.append(entry)
	stats["played_3d"] = int(stats["played_3d"]) + 1
	return {
		"played": true,
		"player_index": index,
		"bus": target_bus,
		"distance_m": distance,
		"tier": tier,
		"score": score,
		"occluded": occluded,
		"stolen": stole,
	}


func stop_far_emitters(listener_pos: Vector3) -> int:
	var stopped := 0
	var kept: Array = []
	for entry in active_3d:
		var max_distance := float(entry["max_distance_m"])
		if max_distance > 0.0 and Vector3(entry["position"]).distance_to(listener_pos) > max_distance:
			var player: AudioStreamPlayer3D = players_3d[int(entry["player_index"])]
			player.stop()
			stopped += 1
			stats["stopped_far"] = int(stats["stopped_far"]) + 1
		else:
			kept.append(entry)
	active_3d = kept
	return stopped


func active_ids_3d() -> Array:
	var out: Array = []
	for entry in active_3d:
		out.append(entry["event_id"])
	return out
