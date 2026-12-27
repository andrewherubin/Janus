class_name BattlefieldRuntime
extends Node3D

## Runtime presentation and LOD layer for the deterministic two-sided battle.
## The host/solo process steps BattlefieldRules and replicates snapshots; clients
## apply host snapshots. Only sectors near the local player spawn lightweight
## rigged actor nodes (existing procedural soldier models), while distant sectors
## stay purely simulated in rules data.

const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")

const ACTIVATION_RADIUS := 205.0
const MAX_ACTIVE_SECTORS := 2
const MAX_ACTIVE_ACTORS := 24
const MAX_ACTOR_SPAWNS_PER_UPDATE := 1
const SNAPSHOT_INTERVAL := 0.25
const MAX_CORPSES := 14
const MAX_EVENT_FX_PER_TICK := 3
const EVENT_FX_RANGE := 135.0
const FEED_COOLDOWN := 5.0
const ACTOR_GROUND_Y := 1.0
const ACTOR_VISUAL_CATCHUP_DISTANCE := 12.0
const ACTOR_STUCK_NUDGE_SECONDS := 1.6
const ACTOR_STUCK_TELEPORT_SECONDS := 4.5
const ACTOR_RADIUS := 0.42
const ACTOR_FULL_RATE_DISTANCE := 32.0
const ACTOR_FAR_UPDATE_INTERVAL := 0.066
const ACTOR_POSE_INTERVAL := 0.05
const ACTOR_POSE_MAX_DISTANCE := 110.0
const ALLY_GUN_ID := "rifle_m24"
const GERMAN_GUN_ID := "rifle_30cal"
const FEED_COLOR_AMBER := Color(0.82, 0.70, 0.42, 0.95)
const FEED_COLOR_OLIVE := Color(0.62, 0.70, 0.48, 0.95)
const FEED_COLOR_RUST := Color(0.74, 0.46, 0.38, 0.95)
const FEED_COLOR_MUTED := Color(0.68, 0.70, 0.62, 0.84)

var _host: Node = null
var _layout: Dictionary = {}
var _state: Dictionary = {}
var _authority := true
var _net_mode := false
var _snapshot_timer := 0.0
var _active_sector_ids: Array[String] = []
var _sim_sector_ids: Array[String] = []
var _actors: Dictionary = {}
var _corpses: Array[Node3D] = []
var _feed_cooldown := 0.0
var _fx_budget_this_tick := 0
var _rng_visual := RandomNumberGenerator.new()
var _visual_seed := 1337
var _observer_pos := Vector3.ZERO
var shots_seen := 0
var kills_seen := 0


func setup(host: Node, layout: Dictionary, seed_value: int = 1337) -> void:
	_host = host
	_layout = layout
	_visual_seed = seed_value
	_rng_visual.seed = int(seed_value) & 0x7fffffff
	_state = BattlefieldRules.build_initial_state(layout, seed_value)
	_authority = true
	if _host != null and _host.has_method("_local_authority"):
		_authority = bool(_host.call("_local_authority"))
	_net_mode = _host != null and _host.has_method("_is_net_mode") and bool(_host.call("_is_net_mode"))
	_snapshot_timer = SNAPSHOT_INTERVAL
	_feed_cooldown = 0.0
	_active_sector_ids.clear()
	_sim_sector_ids.clear()
	_clear_actors()
	_clear_corpses()


func is_authority() -> bool:
	return _authority


func has_state() -> bool:
	return not _state.is_empty()


func state_ref() -> Dictionary:
	return _state


func active_actor_count() -> int:
	return _actors.size()


func active_sector_ids() -> Array[String]:
	return _active_sector_ids.duplicate()


func sim_active_sector_ids() -> Array[String]:
	return _sim_sector_ids.duplicate()


func actor_node(member_id: int) -> Node3D:
	if not _actors.has(member_id):
		return null
	var actor: Dictionary = _actors[member_id]
	return actor.get("node", null) as Node3D


func active_actor_member_ids() -> Array[int]:
	var ids: Array[int] = []
	for key in _actors.keys():
		ids.append(int(key))
	ids.sort()
	return ids


func corpse_count() -> int:
	return _corpses.size()


func update(delta: float) -> void:
	if _state.is_empty() or _host == null:
		return
	var dt := maxf(0.0, delta)
	_feed_cooldown = maxf(0.0, _feed_cooldown - dt)
	_fx_budget_this_tick = MAX_EVENT_FX_PER_TICK
	var player_pos := _player_world_position()
	_refresh_active_sectors(player_pos)
	if _authority:
		if not _sim_sector_ids.is_empty():
			var events := BattlefieldRules.step_subset(_state, dt, _sim_sector_ids)
			if not events.is_empty():
				_process_events(events, player_pos)
		if _net_mode and dt > 0.0:
			_snapshot_timer -= dt
			if _snapshot_timer <= 0.0:
				_snapshot_timer = SNAPSHOT_INTERVAL
				var leaving := _host != null and bool(_host.get("_leaving"))
				if is_inside_tree() and not leaving:
					rpc("_net_battlefield_snapshot", BattlefieldRules.net_snapshot(_state))
	_update_actors(dt)


func snapshot_for_net() -> Dictionary:
	return BattlefieldRules.net_snapshot(_state)


func apply_net_snapshot(snapshot_data: Dictionary) -> void:
	if snapshot_data.is_empty():
		return
	if snapshot_data.has("squads") and snapshot_data.has("map_limit"):
		BattlefieldRules.apply_snapshot(_state, snapshot_data)
		return
	BattlefieldRules.apply_net_snapshot(_state, snapshot_data)


@rpc("authority", "call_remote", "reliable")
func _net_battlefield_snapshot(snapshot_data: Dictionary) -> void:
	if _authority:
		return
	apply_net_snapshot(snapshot_data)


func _has_player() -> bool:
	if _host == null:
		return false
	var candidate: Variant = _host.get("_player")
	return candidate != null and is_instance_valid(candidate) and candidate is Node3D


func _player_world_position() -> Vector3:
	if not _has_player():
		return Vector3.ZERO
	var node := _host.get("_player") as Node3D
	if node.is_inside_tree():
		return node.global_position
	return node.position


func _terrain_y(x: float, z: float) -> float:
	if _host != null and _host.has_method("_terrain_height"):
		return float(_host.call("_terrain_height", x, z))
	return 0.0


func _clear_actors() -> void:
	for key in _actors.keys():
		var actor: Dictionary = _actors[key]
		var node := actor.get("node") as Node3D
		if node != null and is_instance_valid(node):
			if node.is_inside_tree():
				node.queue_free()
			else:
				node.free()
	_actors.clear()


func _clear_corpses() -> void:
	for corpse in _corpses:
		if corpse != null and is_instance_valid(corpse):
			if corpse.is_inside_tree():
				corpse.queue_free()
			else:
				corpse.free()
	_corpses.clear()


func _observer_view(player_pos: Vector3) -> Dictionary:
	var cam_pos := player_pos + Vector3(0.0, 1.4, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	var fov := 75.0
	var aspect := 16.0 / 9.0
	if _host != null:
		var cam_variant: Variant = _host.get("_camera")
		if cam_variant is Camera3D and is_instance_valid(cam_variant):
			var cam := cam_variant as Camera3D
			if cam.is_inside_tree():
				cam_pos = cam.global_position
				forward = -cam.global_transform.basis.z
				var vp := cam.get_viewport()
				if vp != null:
					var size := vp.get_visible_rect().size
					if size.y > 0.1:
						aspect = size.x / size.y
			else:
				cam_pos = cam.position
				forward = -cam.transform.basis.z
			fov = cam.fov
		elif _has_player():
			var player_variant: Variant = _host.get("_player")
			if player_variant is Node3D:
				var player_node := player_variant as Node3D
				var basis := player_node.global_transform.basis if player_node.is_inside_tree() else player_node.transform.basis
				forward = -basis.z
	return {"position": cam_pos, "forward": forward, "fov": fov, "aspect": aspect}


func _refresh_active_sectors(player_pos: Vector3) -> void:
	var observer := _observer_view(player_pos)
	var view_pos: Vector3 = observer.get("position", player_pos)
	_observer_pos = view_pos
	var view_forward: Vector3 = observer.get("forward", Vector3(0.0, 0.0, -1.0))
	var view_fov := float(observer.get("fov", 75.0))
	var view_aspect := float(observer.get("aspect", 16.0 / 9.0))
	_sim_sector_ids = BattlefieldRules.active_hotspot_ids_for_view(
		_state,
		player_pos,
		view_pos,
		view_forward,
		view_fov,
		view_aspect,
		_sim_sector_ids,
		ACTIVATION_RADIUS,
		ACTIVATION_RADIUS + 45.0,
		340.0
	)
	var desired: Array[String] = []
	if _has_player():
		var candidates: Array = []
		var hotspots: Array = _state.get("hotspots", [])
		for hotspot_id in _sim_sector_ids:
			var hotspot_index := _hotspot_index(hotspot_id)
			if hotspot_index < 0:
				continue
			var hotspot: Dictionary = hotspots[hotspot_index]
			var center: Vector3 = hotspot.get("center", Vector3.ZERO)
			var dist := Vector2(player_pos.x - center.x, player_pos.z - center.z).length()
			var release_extra := 45.0 if _active_sector_ids.has(hotspot_id) else 0.0
			if dist <= ACTIVATION_RADIUS + release_extra:
				candidates.append({"id": hotspot_id, "dist": dist, "index": hotspot_index})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if absf(float(a.get("dist", 0.0)) - float(b.get("dist", 0.0))) < 0.001:
				return str(a.get("id", "")) < str(b.get("id", ""))
			return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))
		)
		var projected := 0
		for candidate in candidates:
			if desired.size() >= MAX_ACTIVE_SECTORS:
				break
			var hotspot_index := int(candidate.get("index", -1))
			var alive_count := _alive_members_in_hotspot(hotspot_index)
			if alive_count <= 0:
				continue
			if desired.is_empty() or projected + alive_count <= MAX_ACTIVE_ACTORS:
				desired.append(str(candidate.get("id", "")))
				projected += alive_count
	var changed := desired.size() != _active_sector_ids.size()
	if not changed:
		for i in range(desired.size()):
			if desired[i] != _active_sector_ids[i]:
				changed = true
				break
	if changed:
		for active_id in _active_sector_ids.duplicate():
			if not desired.has(active_id):
				_deactivate_sector(active_id)
		_active_sector_ids = desired


func _alive_members_in_hotspot(hotspot_index: int) -> int:
	var count := 0
	for raw_member in _state.get("members", []):
		var member: Dictionary = raw_member
		if bool(member.get("alive", false)) and int(member.get("hotspot_index", -1)) == hotspot_index:
			count += 1
	return count


func _hotspot_index(sector_id: String) -> int:
	return BattlefieldRules.hotspot_index_for_id(_state, sector_id)


func _sync_active_actor_spawns() -> void:
	if _active_sector_ids.is_empty() or _actors.size() >= MAX_ACTIVE_ACTORS:
		return
	var spawn_budget := MAX_ACTOR_SPAWNS_PER_UPDATE
	for raw_member in _state.get("members", []):
		if spawn_budget <= 0 or _actors.size() >= MAX_ACTIVE_ACTORS:
			break
		var member: Dictionary = raw_member
		if not bool(member.get("alive", false)):
			continue
		var hotspot_id := str(member.get("hotspot_id", ""))
		if not _active_sector_ids.has(hotspot_id):
			continue
		var member_id := int(member.get("id", -1))
		if _actors.has(member_id):
			continue
		_spawn_actor(member)
		spawn_budget -= 1


func _deactivate_sector(sector_id: String) -> void:
	for key in _actors.keys().duplicate():
		var actor: Dictionary = _actors[key]
		if str(actor.get("hotspot_id", "")) != sector_id:
			continue
		_free_actor_node(actor)
		_actors.erase(key)


func _free_actor_node(actor: Dictionary) -> void:
	var node := actor.get("node") as Node3D
	if node != null and is_instance_valid(node):
		if node.is_inside_tree():
			node.queue_free()
		else:
			node.free()


func _clear_actor_flat(flat_pos: Vector3, member_id: int) -> Vector3:
	var resolved := Vector3(flat_pos.x, 0.0, flat_pos.z)
	if _host != null and _host.has_method("find_clear_actor_spawn"):
		var host_result: Variant = _host.call("find_clear_actor_spawn", resolved, member_id, 0.62)
		if host_result is Vector3:
			var host_vec: Vector3 = host_result
			resolved = Vector3(host_vec.x, 0.0, host_vec.z)
	return resolved


func _spawn_actor(member: Dictionary) -> void:
	var member_id := int(member.get("id", -1))
	var faction := str(member.get("faction", BattlefieldRules.FACTION_ALLIES))
	var node := Node3D.new()
	node.name = "BattlefieldActor_%d" % member_id
	add_child(node)
	var style := "ally" if faction == BattlefieldRules.FACTION_ALLIES else "enemy"
	var gun_id := ALLY_GUN_ID if faction == BattlefieldRules.FACTION_ALLIES else GERMAN_GUN_ID
	var rig: Dictionary = {}
	if _host != null and _host.has_method("_build_ambient_actor_visual"):
		rig = _host.call("_build_ambient_actor_visual", node, style, gun_id)
	elif _host != null and _host.has_method("_build_character_visual"):
		rig = _host.call("_build_character_visual", node, style, gun_id, true, Vector3(0.95, 0.95, 0.95), 0.06, null, "", false)
	var use_models := bool(rig.get("use_models", false))
	if not use_models:
		_build_fallback_visual(node, style)
		rig = {"use_models": false}
	var member_pos: Vector3 = member.get("pos", Vector3.ZERO)
	var flat_pos := _clear_actor_flat(Vector3(member_pos.x, 0.0, member_pos.z), member_id)
	var actor := {
		"node": node,
		"member_id": member_id,
		"hotspot_id": str(member.get("hotspot_id", "")),
		"faction": faction,
		"use_models": use_models,
		"rig": rig,
		"root": rig.get("root"),
		"torso": rig.get("mesh") if rig.get("mesh") != null else rig.get("torso"),
		"legs": [rig.get("leg_l"), rig.get("leg_r")],
		"arms": rig.get("arms", []),
		"gun": rig.get("gun"),
		"gun_base": (rig.get("gun") as Node3D).position if rig.get("gun") != null and is_instance_valid(rig.get("gun")) else Vector3(0.28, 0.35, -0.35),
		"muzzle": rig.get("muzzle"),
		"leg_base_y": 0.0 if use_models else -0.55,
		"root_base_y": (rig.get("root") as Node3D).position.y if rig.get("root") != null and is_instance_valid(rig.get("root")) else 0.0,
		"anim_t": float(member_id) * 0.37,
		"muzzle_t": 0.0,
		"hit_t": 0.0,
		"recoil": 0.0,
		"speed": 0.0,
		"visual_accum": 0.0,
		"pose_accum": ACTOR_POSE_INTERVAL,
		"visual_pos": flat_pos,
		"last_visual_pos": flat_pos,
		"clear_target": flat_pos,
		"clear_target_timer": 0.0,
		"stuck_timer": 0.0,
		"nudge_sign": 1.0 if member_id % 2 == 0 else -1.0,
	}
	var grounded := Vector3(flat_pos.x, _terrain_y(flat_pos.x, flat_pos.z) + ACTOR_GROUND_Y, flat_pos.z)
	node.position = grounded
	node.rotation.y = float(member.get("facing", 0.0))
	_actors[member_id] = actor


func _build_fallback_visual(node: Node3D, style: String) -> void:
	var body := MeshInstance3D.new()
	body.name = "FallbackBody"
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.30
	mesh.height = 1.65
	body.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.34, 0.37, 0.27, 1.0) if style == "ally" else Color(0.36, 0.38, 0.36, 1.0)
	mat.roughness = 0.92
	body.material_override = mat
	node.add_child(body)


func _update_actors(delta: float) -> void:
	_sync_active_actor_spawns()
	if _actors.is_empty():
		return
	for key in _actors.keys().duplicate():
		var member_id := int(key)
		var member := BattlefieldRules.member_by_id(_state, member_id)
		var actor: Dictionary = _actors.get(member_id, {})
		if actor.is_empty():
			continue
		if member.is_empty():
			_free_actor_node(actor)
			_actors.erase(member_id)
			continue
		if not bool(member.get("alive", false)):
			_spawn_actor_corpse(actor, member)
			_free_actor_node(actor)
			_actors.erase(member_id)
			continue
		_update_actor(actor, member, delta)


func _update_actor(actor: Dictionary, member: Dictionary, delta: float) -> void:
	var node := actor.get("node") as Node3D
	if node == null or not is_instance_valid(node):
		return
	var node_pos := node.global_position if node.is_inside_tree() else node.position
	var observer_dist := Vector2(node_pos.x - _observer_pos.x, node_pos.z - _observer_pos.z).length()
	var update_accum := float(actor.get("visual_accum", 0.0)) + delta
	if observer_dist > ACTOR_FULL_RATE_DISTANCE:
		if update_accum < ACTOR_FAR_UPDATE_INTERVAL:
			actor["visual_accum"] = update_accum
			return
	var dt := update_accum
	actor["visual_accum"] = 0.0
	var rule_pos: Vector3 = member.get("pos", Vector3.ZERO)
	var target_flat: Vector3 = actor.get("clear_target", Vector3(rule_pos.x, 0.0, rule_pos.z))
	var clear_timer := float(actor.get("clear_target_timer", 0.0)) - dt
	if clear_timer <= 0.0:
		target_flat = _clear_actor_flat(Vector3(rule_pos.x, 0.0, rule_pos.z), int(member.get("id", -1)))
		actor["clear_target"] = target_flat
		clear_timer = 0.35
	actor["clear_target_timer"] = clear_timer
	var current_flat: Vector3 = actor.get("visual_pos", target_flat)
	var dist_to_target := current_flat.distance_to(target_flat)
	if dist_to_target > ACTOR_VISUAL_CATCHUP_DISTANCE:
		current_flat = target_flat
		actor["stuck_timer"] = 0.0
		dist_to_target = 0.0
	var next_flat := current_flat
	if dist_to_target > 0.01 and dt > 0.0:
		var max_step := maxf(2.6 * dt, dist_to_target * minf(1.0, dt * 5.5))
		var candidate := current_flat.move_toward(target_flat, minf(dist_to_target, max_step))
		if _segment_blocked(current_flat, candidate):
			var dir_to_target := (target_flat - current_flat).normalized()
			var normal := _blocked_normal(current_flat, candidate, dir_to_target)
			var slide_dir := dir_to_target - normal * dir_to_target.dot(normal)
			if slide_dir.length() > 0.05:
				slide_dir = slide_dir.normalized()
				var slide_candidate := current_flat + slide_dir * max_step
				if not _segment_blocked(current_flat, slide_candidate):
					candidate = slide_candidate
				else:
					candidate = current_flat
			else:
				candidate = current_flat
			actor["stuck_timer"] = float(actor.get("stuck_timer", 0.0)) + dt
			if float(actor["stuck_timer"]) >= ACTOR_STUCK_NUDGE_SECONDS and candidate == current_flat:
				var perp := Vector3(-dir_to_target.z, 0.0, dir_to_target.x) * float(actor.get("nudge_sign", 1.0))
				var nudge_candidate := current_flat + perp * max_step
				if not _segment_blocked(current_flat, nudge_candidate):
					candidate = nudge_candidate
			if float(actor["stuck_timer"]) >= ACTOR_STUCK_TELEPORT_SECONDS:
				candidate = target_flat
				actor["stuck_timer"] = 0.0
		else:
			actor["stuck_timer"] = maxf(0.0, float(actor.get("stuck_timer", 0.0)) - dt * 0.5)
		next_flat = candidate
	actor["visual_pos"] = next_flat
	var last_visual: Vector3 = actor.get("last_visual_pos", next_flat)
	var moved := next_flat.distance_to(last_visual)
	actor["last_visual_pos"] = next_flat
	var moved_step := next_flat.distance_to(current_flat)
	var speed := moved_step / maxf(dt, 0.0001) if dt > 0.0 else 0.0
	actor["speed"] = speed
	var grounded_y := _terrain_y(next_flat.x, next_flat.z) + ACTOR_GROUND_Y
	node.position = Vector3(next_flat.x, grounded_y, next_flat.z)
	var facing := float(member.get("facing", node.rotation.y))
	var facing_target := facing
	if speed > 0.25:
		var move_dir := next_flat - current_flat
		if move_dir.length() > 0.001:
			facing_target = atan2(move_dir.x, move_dir.z)
	elif str(member.get("state", "")) in ["engage", "withdraw"]:
		facing_target = facing
	node.rotation.y = lerp_angle(node.rotation.y, facing_target, clampf(dt * 6.0, 0.0, 1.0))
	actor["anim_t"] = float(actor.get("anim_t", 0.0)) + dt
	actor["muzzle_t"] = maxf(0.0, float(actor.get("muzzle_t", 0.0)) - dt)
	actor["hit_t"] = maxf(0.0, float(actor.get("hit_t", 0.0)) - dt)
	actor["recoil"] = maxf(0.0, float(actor.get("recoil", 0.0)) - dt * 4.5)
	var muzzle := actor.get("muzzle") as MeshInstance3D
	if muzzle != null and is_instance_valid(muzzle):
		muzzle.visible = float(actor.get("muzzle_t", 0.0)) > 0.0
	if bool(actor.get("use_models", false)) and _host != null and _host.has_method("_pose_character_rig"):
		if observer_dist > ACTOR_POSE_MAX_DISTANCE:
			actor["pose_accum"] = ACTOR_POSE_INTERVAL
			return
		actor["pose_accum"] = float(actor.get("pose_accum", 0.0)) + dt
		if float(actor["pose_accum"]) < ACTOR_POSE_INTERVAL:
			return
		actor["pose_accum"] = 0.0
		var rig: Dictionary = actor.get("rig", {})
		var arms: Array = actor.get("arms", [])
		_host.call(
			"_pose_character_rig",
			actor.get("root") as Node3D,
			actor.get("torso") as Node3D,
			actor.get("legs", []),
			arms,
			actor.get("gun") as Node3D,
			actor.get("gun_base", Vector3(0.28, 0.35, -0.35)),
			float(actor.get("leg_base_y", 0.0)),
			float(actor.get("root_base_y", 0.0)),
			float(actor.get("anim_t", 0.0)),
			speed,
			float(actor.get("hit_t", 0.0)),
			float(actor.get("recoil", 0.0)),
			0.0,
			dt,
			moved_step
		)


func _segment_blocked(from_flat: Vector3, to_flat: Vector3) -> bool:
	if not is_inside_tree():
		return false
	if not has_method("get_world_3d"):
		return false
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var from_world := Vector3(from_flat.x, _terrain_y(from_flat.x, from_flat.z) + 1.05, from_flat.z)
	var to_world := Vector3(to_flat.x, _terrain_y(to_flat.x, to_flat.z) + 1.05, to_flat.z)
	var query := PhysicsRayQueryParameters3D.create(from_world, to_world)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Variant = hit.get("collider")
	return collider is StaticBody3D


func _blocked_normal(from_flat: Vector3, to_flat: Vector3, fallback: Vector3) -> Vector3:
	if not is_inside_tree():
		return fallback
	var world := get_world_3d()
	if world == null:
		return fallback
	var space := world.direct_space_state
	if space == null:
		return fallback
	var from_world := Vector3(from_flat.x, _terrain_y(from_flat.x, from_flat.z) + 1.05, from_flat.z)
	var to_world := Vector3(to_flat.x, _terrain_y(to_flat.x, to_flat.z) + 1.05, to_flat.z)
	var query := PhysicsRayQueryParameters3D.create(from_world, to_world)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return fallback
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	normal.y = 0.0
	if normal.length() < 0.01:
		return fallback
	return normal.normalized()


func _process_events(events: Array, player_pos: Vector3) -> void:
	var has_player := _has_player()
	for raw_event in events:
		if typeof(raw_event) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw_event
		var kind := str(event.get("type", ""))
		if kind == "shot":
			shots_seen += 1
			_handle_shot_event(event, player_pos, has_player)
		elif kind == "kill":
			kills_seen += 1
		elif kind == "reinforce":
			_handle_reinforce_event(event)
		elif kind == "control":
			_handle_control_event(event)


func _handle_shot_event(event: Dictionary, player_pos: Vector3, has_player: bool) -> void:
	var shooter_id := int(event.get("killer_id", -1))
	var target_id := int(event.get("target_id", -1))
	var shooter_actor: Dictionary = _actors.get(shooter_id, {})
	if not shooter_actor.is_empty():
		shooter_actor["muzzle_t"] = 0.07
		shooter_actor["recoil"] = 1.0
		var gun := shooter_actor.get("gun") as Node3D
		if gun != null and is_instance_valid(gun):
			gun.position.z = float((shooter_actor.get("gun_base", Vector3.ZERO) as Vector3).z) - 0.08
	var target_actor: Dictionary = _actors.get(target_id, {})
	if not target_actor.is_empty() and bool(event.get("hit", false)):
		target_actor["hit_t"] = 0.16
	var hotspot_id := str(event.get("hotspot_id", ""))
	if not _active_sector_ids.has(hotspot_id) or not has_player:
		return
	if _fx_budget_this_tick > 0:
		var from_pos: Vector3 = event.get("from", Vector3.ZERO)
		var to_pos: Vector3 = event.get("to", Vector3.ZERO)
		var from_ground := Vector3(from_pos.x, _terrain_y(from_pos.x, from_pos.z) + 1.25, from_pos.z)
		var to_ground := Vector3(to_pos.x, _terrain_y(to_pos.x, to_pos.z) + 1.2, to_pos.z)
		if Vector2(from_pos.x - player_pos.x, from_pos.z - player_pos.z).length() <= EVENT_FX_RANGE:
			if is_inside_tree() and _host != null and _host.has_method("_spawn_shot_fx"):
				_host.call("_spawn_shot_fx", from_ground, to_ground, false, false)
				_fx_budget_this_tick -= 1
	if _feed_cooldown <= 0.0:
		var hotspot_index := _hotspot_index(hotspot_id)
		if hotspot_index >= 0:
			var hotspot: Dictionary = _state["hotspots"][hotspot_index]
			var center: Vector3 = hotspot.get("center", Vector3.ZERO)
			if Vector2(player_pos.x - center.x, player_pos.z - center.z).length() <= 120.0:
				var center_name := str(hotspot.get("name", hotspot_id))
				var faction := str(event.get("faction", ""))
				var text := (
					"Allied squad engaging at %s" % center_name
					if faction == BattlefieldRules.FACTION_ALLIES
					else "German squad engaging at %s" % center_name
				)
				_push_feed(text, FEED_COLOR_OLIVE if faction == BattlefieldRules.FACTION_ALLIES else FEED_COLOR_RUST)


func _handle_reinforce_event(event: Dictionary) -> void:
	var hotspot_id := str(event.get("hotspot_id", ""))
	if not _active_sector_ids.has(hotspot_id) or _feed_cooldown > 0.0:
		return
	var hotspot_index := _hotspot_index(hotspot_id)
	if hotspot_index < 0:
		return
	var hotspot: Dictionary = _state["hotspots"][hotspot_index]
	var name := str(hotspot.get("name", hotspot_id))
	var faction := str(event.get("faction", ""))
	var text := ("Allied reserves commit at %s" if faction == BattlefieldRules.FACTION_ALLIES else "German reserves commit at %s") % name
	_push_feed(text, FEED_COLOR_MUTED)


func _handle_control_event(event: Dictionary) -> void:
	var hotspot_id := str(event.get("hotspot_id", ""))
	var control := str(event.get("control", ""))
	var name := str(event.get("name", hotspot_id))
	var text := ""
	if control == BattlefieldRules.FACTION_ALLIES:
		text = "Allied forces seize %s" % name
	elif control == BattlefieldRules.FACTION_GERMANS:
		text = "German forces seize %s" % name
	else:
		text = "%s contested" % name
	if _has_player():
		_push_feed(text, FEED_COLOR_OLIVE if control == BattlefieldRules.FACTION_ALLIES else FEED_COLOR_RUST)


func _push_feed(text: String, color: Color) -> void:
	if _feed_cooldown > 0.0:
		return
	_feed_cooldown = FEED_COOLDOWN
	if _host != null and _host.has_method("_notify_feedback"):
		_host.call("_notify_feedback", text, color)


func _spawn_actor_corpse(actor: Dictionary, member: Dictionary) -> void:
	var flat_pos: Vector3 = actor.get("visual_pos", member.get("pos", Vector3.ZERO))
	var corpse := Node3D.new()
	corpse.name = "BattlefieldCorpse"
	corpse.position = Vector3(flat_pos.x, _terrain_y(flat_pos.x, flat_pos.z) + 0.84, flat_pos.z)
	var yaw := float(_rng_visual.randf()) * 360.0
	corpse.rotation_degrees = Vector3(-2.0, yaw, 88.0)
	add_child(corpse)
	var mesh: Mesh = null
	if _host != null and _host.has_method("_prepared_model_mesh"):
		var model_name := "soldier_ally" if str(actor.get("faction", "")) == BattlefieldRules.FACTION_ALLIES else "soldier_enemy"
		mesh = _host.call("_prepared_model_mesh", model_name) as Mesh
	if mesh != null:
		var model := MeshInstance3D.new()
		model.mesh = mesh
		corpse.add_child(model)
	else:
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.35, 1.4)
		body.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.34, 0.37, 0.27, 1.0) if str(actor.get("faction", "")) == BattlefieldRules.FACTION_ALLIES else Color(0.36, 0.38, 0.36, 1.0)
		mat.roughness = 0.92
		body.material_override = mat
		corpse.add_child(body)
	_corpses.append(corpse)
	while _corpses.size() > MAX_CORPSES:
		var oldest := _corpses.pop_front() as Node3D
		if oldest != null and is_instance_valid(oldest):
			if oldest.is_inside_tree():
				oldest.queue_free()
			else:
				oldest.free()


func sector_status_text() -> String:
	var summary_data := BattlefieldRules.summary(_state)
	var parts: Array[String] = []
	for raw_hotspot in summary_data.get("hotspots", []):
		var hotspot: Dictionary = raw_hotspot
		var control := str(hotspot.get("control", BattlefieldRules.CONTROL_CONTESTED))
		var label := "Contested" if control == BattlefieldRules.CONTROL_CONTESTED else ("Allied" if control == BattlefieldRules.FACTION_ALLIES else "German")
		parts.append("%s: %s" % [str(hotspot.get("name", "")), label])
	return "; ".join(parts)
