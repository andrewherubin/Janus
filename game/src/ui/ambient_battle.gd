extends Node3D

## Deterministic ambient battle layer for the WW1 trench mission: friendly
## background soldiers skirmishing around own trench plus an opposing trench
## garrison (8 enemy-side riflemen) that is visible, fires back at an exposed
## player through the mission's single incoming-shot boundary, ducks/suppresses
## and can be killed. Friendly ambient actors remain cosmetic and never damage
## the player. Neither side enters the mission enemy roster, counts as mission
## enemies, clears/breaches objectives or changes wave/probe counts. Also
## drives pooled distant tracer/flash/shell/flare spectacle.

const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")

const ACTOR_TEMPLATE_LOD_FRIENDLY := 1
const ACTOR_TEMPLATE_LOD_ENEMY := 2
const ACTOR_HIDE_DISTANCE_M := 95.0
const TRACER_POOL := 16
const FLASH_POOL := 16
const FRIENDLY_ACTORS := 6
const ENEMY_TRENCH_ACTORS := 6
const ENEMY_RIDGE_ACTORS := 4
const ENEMY_ACTORS := ENEMY_TRENCH_ACTORS + ENEMY_RIDGE_ACTORS
const GARRISON_HEALTH := 48.0
const GARRISON_PLAYER_MIN_RANGE_M := 4.0
const GARRISON_PLAYER_FACING_COS := 0.25
const GARRISON_DUCK_MIN_S := 0.9
const GARRISON_DUCK_MAX_S := 1.8
const GARRISON_RESPAWN_MIN_S := 10.0
const GARRISON_RESPAWN_MAX_S := 16.0
const GARRISON_ENEMY_DATA := {
	"ai_role": "infantry", "perception_gain": 1.05, "preferred_range": 20.0,
	"vision_range": 80.0, "damage": 16, "health": 64, "movement_speed": 3.0,
}
const AMBIENT_DOWN_INTERVAL_MIN_S := 16.0
const AMBIENT_DOWN_INTERVAL_MAX_S := 28.0
const AMBIENT_DOWN_RESPAWN_MIN_S := 8.0
const AMBIENT_DOWN_RESPAWN_MAX_S := 14.0

var _mission: Node = null
var _field: WW1TerrainField = null
var _player: Node3D = null
var _sector_raw: Dictionary = {}
var _anchors: Dictionary = {}
var _player_side: String = "british_commonwealth"
var _enemy_side: String = "german_empire"
var _friendly_folder: String = "british"
var _enemy_folder: String = "german"
var _friendly_weapon: String = "smle_no1_mk3"
var _enemy_weapon: String = "gewehr_98"
var _library: AnimationLibrary = null
var _grip_doc: Dictionary = {}
var _templates: Dictionary = {}
var _enemy_script: Script = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _actors: Array = []
var _tracers: Array = []
var _flashes: Array = []
var _tracer_cursor: int = 0
var _flash_cursor: int = 0
var _tracer_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _tracer_mesh: CylinderMesh
var _flash_mesh: PrimitiveMesh
var _distant_tracer_t: float = 0.0
var _distant_shell_t: float = 1.2
var _distant_flare_t: float = 8.0
var _down_t: float = 11.0
var _audio_gate: float = 0.0
var _friendly_front_dir: Vector2 = Vector2(0.0, -1.0)
var _own_front_z: float = 90.0
var _enemy_front_z: float = -90.0
var shots_friend: int = 0
var shots_enemy: int = 0
var shots_distant: int = 0
var shells_fired: int = 0
var flares_fired: int = 0
var down_events: int = 0
var last_shell_pos: Vector3 = Vector3.ZERO
var has_last_shell: bool = false
var tracer_spawns_total: int = 0
var flash_spawns_total: int = 0
var garrison_shots_at_player: int = 0
var garrison_hits: int = 0
var garrison_near_misses: int = 0
var garrison_kills: int = 0
var garrison_suppressed_events: int = 0
var _garrison_next_id: int = 1
var _initialized: bool = false


func setup(
	p_mission: Node,
	p_field: WW1TerrainField,
	p_player: Node3D,
	p_anchors: Dictionary,
	p_sector_raw: Dictionary,
	p_seed: int,
	p_player_side: String,
	p_enemy_side: String,
	p_enemy_script: Script
) -> bool:
	_mission = p_mission
	_field = p_field
	_player = p_player
	_anchors = p_anchors
	_sector_raw = p_sector_raw
	_player_side = p_player_side
	_enemy_side = p_enemy_side
	_enemy_script = p_enemy_script
	_rng.seed = p_seed * 997 + 13
	_templates = _mission.get("templates") as Dictionary
	_library = _mission.get("library") as AnimationLibrary
	_grip_doc = _mission.get("grip_doc") as Dictionary
	_friendly_folder = "british" if _player_side == "british_commonwealth" else "german"
	_enemy_folder = "british" if _enemy_side == "british_commonwealth" else "german"
	_friendly_weapon = "smle_no1_mk3" if _player_side == "british_commonwealth" else "gewehr_98"
	_enemy_weapon = "smle_no1_mk3" if _enemy_side == "british_commonwealth" else "gewehr_98"
	_audio_gate = 0.0
	_distant_tracer_t = 0.15
	_distant_shell_t = 1.4
	_distant_flare_t = 9.0
	_down_t = _rng.randf_range(AMBIENT_DOWN_INTERVAL_MIN_S, AMBIENT_DOWN_INTERVAL_MAX_S)
	_garrison_next_id = 1
	garrison_shots_at_player = 0
	garrison_hits = 0
	garrison_near_misses = 0
	garrison_kills = 0
	garrison_suppressed_events = 0
	_build_pools()
	_build_actor_roster()
	_initialized = true
	return true


func _build_pools() -> void:
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.84, 0.54, 0.95)
	_tracer_mat.disable_receive_shadows = true
	_tracer_mesh = CylinderMesh.new()
	_tracer_mesh.top_radius = 1.0
	_tracer_mesh.bottom_radius = 1.0
	_tracer_mesh.height = 1.0
	_tracer_mesh.radial_segments = 4
	_tracer_mesh.rings = 0
	for i in range(TRACER_POOL):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "AmbientTracer_%d" % i
		mi.mesh = _tracer_mesh
		mi.material_override = _tracer_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append({"node": mi, "active": false, "t": 0.0, "life": 0.12})
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.82, 0.5, 0.75)
	_flash_mat.disable_receive_shadows = true
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.5
	_flash_mesh.height = 1.0
	_flash_mesh.radial_segments = 6
	_flash_mesh.rings = 3
	for i in range(FLASH_POOL):
		var fm: MeshInstance3D = MeshInstance3D.new()
		fm.name = "AmbientFlash_%d" % i
		fm.mesh = _flash_mesh
		fm.material_override = _flash_mat
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fm.visible = false
		add_child(fm)
		_flashes.append({"node": fm, "active": false, "t": 0.0, "life": 0.075})


func _front_anchors_for_side(side_value: String) -> Array:
	var roles: Array = [
		"front_bay_2", "front_traverse", "front_bay_1", "front_strongpoint",
		"front_dugout_position", "front_line", "listening_post", "support_trench",
	]
	var by_role: Dictionary = {}
	for a_id in _anchors.keys():
		var a: Dictionary = _anchors[a_id] as Dictionary
		if str(a.get("side", "")) != side_value:
			continue
		var role: String = str(a.get("role", ""))
		if not roles.has(role) or by_role.has(role):
			continue
		var ap: Array = a.get("pos", []) as Array
		if ap.size() < 3:
			continue
		by_role[role] = Vector3(float(ap[0]), float(ap[1]), float(ap[2]))
	var out: Array = []
	for role in roles:
		if by_role.has(role):
			out.append({"role": role, "pos": by_role[role] as Vector3})
	return out


func _snap_feet(x: float, z: float) -> Vector3:
	var cx: float = clampf(x, -126.0, 126.0)
	var cz: float = clampf(z, -158.0, 158.0)
	return Vector3(cx, _field.ground_height(cx, cz), cz)


func _build_actor_roster() -> void:
	var own_anchors: Array = []
	var enemy_anchors: Array = []
	for a_v in _anchors.keys():
		var a: Dictionary = _anchors[a_v] as Dictionary
		var role: String = str(a.get("role", ""))
		if role == "front_line":
			var ap: Array = a.get("pos", []) as Array
			if ap.size() >= 3:
				if str(a.get("side", "")) == _player_side:
					_own_front_z = float(ap[2])
				elif str(a.get("side", "")) == _enemy_side:
					_enemy_front_z = float(ap[2])
	var to_enemy_z: float = signf(_enemy_front_z - _own_front_z)
	if is_zero_approx(to_enemy_z):
		to_enemy_z = -1.0
	_friendly_front_dir = Vector2(0.0, to_enemy_z)
	own_anchors = _front_anchors_for_side(_player_side)
	enemy_anchors = _front_anchors_for_side(_enemy_side)
	if own_anchors.is_empty() or enemy_anchors.is_empty():
		return
	var own_pick: Array = _pick_roster_positions(own_anchors, _friendly_front_dir, FRIENDLY_ACTORS, 0)
	for item_v in own_pick:
		var item: Dictionary = item_v as Dictionary
		_spawn_actor(_player_side, _friendly_folder, _friendly_weapon, item["pos"] as Vector3, item["yaw"] as float, ACTOR_TEMPLATE_LOD_FRIENDLY)
	var enemy_dir: Vector2 = -_friendly_front_dir
	var enemy_pick: Array = _pick_roster_positions(enemy_anchors, enemy_dir, ENEMY_TRENCH_ACTORS, 1)
	for item_v in enemy_pick:
		var item: Dictionary = item_v as Dictionary
		_spawn_actor(_enemy_side, _enemy_folder, _enemy_weapon, item["pos"] as Vector3, item["yaw"] as float, ACTOR_TEMPLATE_LOD_ENEMY, "trench")
	var ridge_pick: Array = _pick_ridge_picket_positions(enemy_dir, ENEMY_RIDGE_ACTORS)
	for item_v in ridge_pick:
		var ritem: Dictionary = item_v as Dictionary
		_spawn_actor(_enemy_side, _enemy_folder, _enemy_weapon, ritem["pos"] as Vector3, ritem["yaw"] as float, ACTOR_TEMPLATE_LOD_ENEMY, "ridge_outpost")


func _pick_roster_positions(anchors_side: Array, toward_front: Vector2, count: int, variant: int) -> Array:
	var out: Array = []
	var by_role: Dictionary = {}
	for a_v in anchors_side:
		var a: Dictionary = a_v as Dictionary
		by_role[str(a["role"])] = a["pos"] as Vector3
	# Deterministic mix of trench interiors (near bays/traverse/strongpoint) and
	# exposed top/parapet silhouettes so both lines read as manned.
	var plans: Array = [
		{"role": "front_bay_2", "along": 2.9, "top": false},
		{"role": "front_bay_2", "along": -3.4, "top": false},
		{"role": "front_bay_2", "along": 1.2, "top": true},
		{"role": "front_traverse", "along": 0.0, "top": false},
		{"role": "front_bay_1", "along": 2.2, "top": false},
		{"role": "front_bay_1", "along": -2.4, "top": true},
		{"role": "front_strongpoint", "along": 2.6, "top": false},
		{"role": "front_line", "along": 2.4, "top": true},
		{"role": "front_dugout_position", "along": 1.4, "top": false},
		{"role": "listening_post", "along": 0.0, "top": true},
	]
	var side_x: float = 1.0 if toward_front.y < 0.0 else 1.0
	for i in range(plans.size()):
		if out.size() >= count:
			break
		var plan: Dictionary = plans[(i + variant) % plans.size()] as Dictionary
		var role: String = str(plan["role"])
		if not by_role.has(role):
			continue
		var base: Vector3 = by_role[role] as Vector3
		var along: float = float(plan["along"])
		var x: float = base.x + along * side_x + (0.6 * float(variant) if role == "front_bay_2" else 0.0)
		var z: float = base.z
		if bool(plan["top"]):
			# Move out of the trench onto the parapet/open top echo of the bay.
			z += toward_front.y * 2.75
			x += 1.7 * (1.0 if i % 2 == 0 else -1.0)
		var feet: Vector3 = _snap_feet(x, z)
		if bool(plan["top"]) and _field.slope_deg(feet.x, feet.z) > 30.0:
			feet = _snap_feet(base.x, base.z)
		# Facing across No Man's Land (toward the opposing line).
		var yaw: float = rad_to_deg(atan2(-toward_front.x, -toward_front.y))
		out.append({"pos": feet, "yaw": yaw})
	return out


func _pick_ridge_picket_positions(toward_front: Vector2, count: int) -> Array:
	## Opposing forward ridge outpost/pickets on the NML crest visible from the
	## side's own fire bays across the high central ridge. Mirrored for both
	## player sides so the opposing garrison always has visible riflemen.
	var out: Array = []
	var enemy_z: float = _enemy_front_z
	var own_z: float = _own_front_z
	var toward_own_z: float = signf(own_z - enemy_z)
	if is_zero_approx(toward_own_z):
		toward_own_z = 1.0
	var x_sign: float = 1.0 if own_z > 0.0 else -1.0
	var plans: Array = [
		{"x": -12.0, "dz": 107.5},
		{"x": 4.0, "dz": 107.5},
		{"x": 12.0, "dz": 111.5},
		{"x": -20.0, "dz": 111.5},
		{"x": 0.0, "dz": 115.5},
		{"x": -28.0, "dz": 115.5},
	]
	for plan_v in plans:
		if out.size() >= count:
			break
		var plan: Dictionary = plan_v as Dictionary
		var x: float = float(plan["x"]) * x_sign
		var z: float = enemy_z + toward_own_z * float(plan["dz"])
		var feet: Vector3 = _snap_feet(x, z)
		if _field.slope_deg(feet.x, feet.z) > 32.0:
			var found: bool = false
			for step_i in range(1, 7):
				var cand_z: float = z + toward_own_z * 2.0 * float(step_i)
				var cand: Vector3 = _snap_feet(x, cand_z)
				if _field.slope_deg(cand.x, cand.z) <= 30.0:
					feet = cand
					found = true
					break
			if not found:
				continue
		var to_own: Vector2 = Vector2(0.0, toward_own_z)
		var yaw: float = rad_to_deg(atan2(-to_own.x, -to_own.y))
		out.append({"pos": feet, "yaw": yaw})
	return out


func _spawn_actor(side_value: String, folder: String, weapon_id: String, feet: Vector3, yaw_deg: float, lod: int, post_kind: String = "trench") -> Dictionary:
	if _enemy_script == null or _templates.is_empty():
		return {}
	var key: String = "char_%s_%d" % [folder, lod]
	if not _templates.has(key):
		key = "char_%s_2" % folder
		if not _templates.has(key):
			return {}
		lod = 2
	var actor: Node3D = _enemy_script.new() as Node3D
	actor.name = "AmbientSoldier_%s_%d" % [side_value, _actors.size()]
	add_child(actor)
	var ok: bool = bool(actor.call("setup", folder, weapon_id, _library, _grip_doc, _templates, lod))
	if not ok:
		actor.queue_free()
		return {}
	actor.call("_set_shadow_mode", actor, false)
	actor.position = feet
	actor.call("set_facing_yaw", yaw_deg)
	actor.call("set_state", 0.0, 0.2, true)
	actor.call("advance_initial", _rng.randf_range(0.0, 0.6))
	var is_garrison: bool = side_value == _enemy_side
	var rec: Dictionary = {
		"actor": actor,
		"side": side_value,
		"folder": folder,
		"weapon_id": weapon_id,
		"lod": lod,
		"home": feet,
		"pos": feet,
		"yaw": yaw_deg,
		"state": "engage",
		"state_t": _rng.randf_range(1.8, 3.6),
		"target_pos": feet,
		"burst_left": 0,
		"shot_t": _rng.randf_range(0.15, 0.7),
		"crouch": 0.22,
		"down_t": 0.0,
		"vis_t": 0.0,
		"dead": false,
		"garrison": is_garrison,
		"post_kind": post_kind,
		"gid": _garrison_next_id if is_garrison else -1,
		"health": GARRISON_HEALTH if is_garrison else 0.0,
		"awareness_t": 0.0,
		"aim_t": 0.0,
		"shots_at_player": 0,
		"suppressed_t": 0.0,
		"lost_player_t": 0.0,
		"fire_cd": _rng.randf_range(0.3, 1.4),
	}
	if is_garrison:
		_garrison_next_id += 1
	_actors.append(rec)
	return rec


func _find_opponent_target(rec: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = 1.0e18
	var pos: Vector3 = rec["pos"] as Vector3
	for other_v in _actors:
		var other: Dictionary = other_v as Dictionary
		if bool(other["dead"]):
			continue
		if str(other["side"]) == str(rec["side"]):
			continue
		var d: float = (other["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = other
	return best


func _emit_tracer(from_pos: Vector3, to_pos: Vector3, thickness: float, life_s: float) -> void:
	if _tracers.is_empty():
		return
	var entry: Dictionary = _tracers[_tracer_cursor % _tracers.size()] as Dictionary
	_tracer_cursor += 1
	var node: MeshInstance3D = entry["node"] as MeshInstance3D
	var delta: Vector3 = to_pos - from_pos
	var length: float = delta.length()
	if length < 0.05:
		return
	var dir: Vector3 = delta / length
	var basis: Basis = Basis.IDENTITY
	if absf(dir.y) < 0.999:
		basis = Basis(Quaternion(Vector3.UP, dir))
	node.transform = Transform3D(basis.scaled(Vector3(thickness, length, thickness)), (from_pos + to_pos) * 0.5)
	node.visible = true
	entry["active"] = true
	entry["t"] = 0.0
	entry["life"] = life_s
	tracer_spawns_total += 1


func _emit_flash(pos: Vector3, size: float, life_s: float = 0.075) -> void:
	if _flashes.is_empty():
		return
	var entry: Dictionary = _flashes[_flash_cursor % _flashes.size()] as Dictionary
	_flash_cursor += 1
	var node: MeshInstance3D = entry["node"] as MeshInstance3D
	node.position = pos
	node.scale = Vector3.ONE * maxf(0.05, size)
	node.visible = true
	entry["active"] = true
	entry["t"] = 0.0
	entry["life"] = life_s
	flash_spawns_total += 1


func _audio(event_id: String, pos: Vector3, gain_db: float, min_gap: float) -> void:
	if _audio_gate > 0.0:
		return
	_audio_gate = min_gap
	if _mission != null and _mission.has_method("_play_3d"):
		_mission.call("_play_3d", event_id, pos, gain_db)


func _actor_fire(rec: Dictionary) -> void:
	var actor: Node3D = rec["actor"] as Node3D
	if actor == null or not is_instance_valid(actor):
		return
	var pos: Vector3 = rec["pos"] as Vector3
	var is_friend: bool = str(rec["side"]) == _player_side
	var muzzle: Vector3 = actor.call("muzzle_world")
	var target_rec: Dictionary = _find_opponent_target(rec)
	var target_pos: Vector3
	if not target_rec.is_empty():
		var tp: Vector3 = target_rec["pos"] as Vector3
		target_pos = tp + Vector3(_rng.randf_range(-1.6, 1.6), 1.15 + _rng.randf_range(0.0, 0.5), _rng.randf_range(-1.6, 1.6))
	else:
		target_pos = pos + Vector3(_rng.randf_range(-2.0, 2.0), 1.0, _friendly_front_dir.y * 12.0 * (1.0 if is_friend else -1.0))
	var dir: Vector3 = (target_pos - muzzle).normalized()
	var miss: float = _rng.randf_range(0.25, 1.4)
	var streak_len: float = _rng.randf_range(2.2, 4.4)
	var end_pos: Vector3 = muzzle + dir * streak_len + Vector3(_rng.randf_range(-miss, miss) * 0.12, _rng.randf_range(0.02, 0.16), _rng.randf_range(-miss, miss) * 0.12)
	_emit_tracer(muzzle + dir * 0.05, end_pos, 0.016, 0.085)
	_emit_flash(muzzle + dir * 0.12, 0.34 + _rng.randf_range(0.0, 0.18))
	actor.call("kick_fire")
	if is_friend:
		shots_friend += 1
	else:
		shots_enemy += 1
	if not target_rec.is_empty() and _rng.randf() < 0.035:
		# Incoming near-miss reaction: target ducks/uses cover, no damage.
		if str((target_rec as Dictionary)["state"]) == "engage":
			(target_rec as Dictionary)["state"] = "duck"
			(target_rec as Dictionary)["state_t"] = _rng.randf_range(0.9, 1.8)
	var fire_event: String = "weapon.smle.fire" if str(rec["side"]) == "british_commonwealth" else "weapon.gew98.fire"
	if _rng.randf() < 0.55:
		_audio(fire_event, muzzle, -15.0, 0.22)


func _choose_next_actor_state(rec: Dictionary) -> void:
	var roll: float = _rng.randf()
	if roll < 0.20:
		rec["state"] = "duck"
		rec["state_t"] = _rng.randf_range(1.0, 2.0)
	elif roll < 0.42:
		var home: Vector3 = rec["home"] as Vector3
		var side_sign: float = 1.0 if _rng.randf() < 0.5 else -1.0
		var lateral: float = side_sign * _rng.randf_range(2.5, 6.0)
		var toward: float = _friendly_front_dir.y * _rng.randf_range(-0.4, 1.6)
		var cand: Vector3 = _snap_feet(home.x + lateral, home.z + toward)
		if _field.slope_deg(cand.x, cand.z) > 32.0:
			cand = home
		rec["target_pos"] = cand
		rec["state"] = "move"
		rec["state_t"] = _rng.randf_range(3.0, 5.5)
	else:
		rec["state"] = "engage"
		rec["state_t"] = _rng.randf_range(2.4, 4.2)
		rec["burst_left"] = 2 + posmod(_rng.randi(), 2)
		rec["shot_t"] = _rng.randf_range(0.12, 0.40)


func _respawn_actor(rec: Dictionary) -> void:
	var old_actor: Node3D = rec["actor"] as Node3D
	if old_actor != null and is_instance_valid(old_actor):
		old_actor.queue_free()
	var home: Vector3 = rec["home"] as Vector3
	var folder: String = str(rec["folder"])
	var weapon_id: String = str(rec["weapon_id"])
	var lod: int = int(rec["lod"])
	var replacement: Dictionary = _spawn_actor(str(rec["side"]), folder, weapon_id, home, float(rec["yaw"]), lod, str(rec.get("post_kind", "trench")))
	if replacement.is_empty():
		return
	if _actors.size() > 0 and _actors[_actors.size() - 1] == replacement:
		_actors.pop_back()
	# Replace the old record in-place to keep the roster stable.
	var idx: int = _actors.find(rec)
	if idx >= 0:
		replacement["state"] = "duck"
		replacement["state_t"] = 0.9
		_actors[idx] = replacement


func advance(delta: float, state_time: float, _mission_elapsed: float) -> void:
	if not _initialized:
		return
	var p_pos: Vector3 = _player.global_position if _player != null and is_instance_valid(_player) else Vector3.ZERO
	_audio_gate = maxf(0.0, _audio_gate - delta)
	_update_actors(delta, p_pos)
	_update_distant(delta)
	_update_pools(delta)


func _garrison_face_toward(rec: Dictionary, actor: Node3D, target_pos: Vector3, delta: float) -> void:
	var pos: Vector3 = rec["pos"] as Vector3
	var to_p: Vector2 = Vector2(target_pos.x - pos.x, target_pos.z - pos.z)
	if to_p.length() < 0.05:
		return
	var want_yaw: float = rad_to_deg(atan2(-to_p.x, -to_p.y))
	var diff: float = wrapf(want_yaw - float(rec["yaw"]), -180.0, 180.0)
	rec["yaw"] = fposmod(float(rec["yaw"]) + clampf(diff, -180.0 * delta, 180.0 * delta), 360.0)
	actor.call("set_facing_yaw", float(rec["yaw"]))


func _garrison_fire_at_player(rec: Dictionary, actor: Node3D, tstate: Dictionary, flat_dist: float) -> void:
	if _mission == null or not _mission.has_method("resolve_incoming_shot"):
		return
	var origin: Vector3 = actor.call("muzzle_world")
	var target: Vector3 = tstate.get("eye", Vector3.ZERO) as Vector3
	var miss_offset: Vector3 = (
		_rng.randf_range(-1.0, 1.0) * Vector3(1.0, 0.0, 0.0)
		+ Vector3(0.0, _rng.randf_range(0.05, 0.9), 0.0)
		+ _rng.randf_range(-1.0, 1.0) * Vector3(0.0, 0.0, 1.0)
	).normalized() * _rng.randf_range(0.7, 2.4)
	var roll: float = _rng.randf()
	var first_shot: bool = int(rec.get("shots_at_player", 0)) == 0
	var payload: Dictionary = {
		"source": "garrison",
		"actor": actor,
		"origin": origin,
		"target": target,
		"side": _enemy_side,
		"role": "rifleman",
		"enemy_data": GARRISON_ENEMY_DATA,
		"weapon_id": _enemy_weapon,
		"flat_dist": flat_dist,
		"target_crouched": bool(tstate.get("crouched", false)),
		"target_moving": bool(tstate.get("moving", false)),
		"target_sprinting": bool(tstate.get("sprinting", false)),
		"target_exposed": true,
		"aim_seconds": float(rec.get("aim_t", 0.0)),
		"awareness_seconds": float(rec.get("awareness_t", 0.0)),
		"first_shot": first_shot,
		"suppression": clampf(float(rec.get("suppressed_t", 0.0)) / 2.4, 0.0, 1.0),
		"roll": roll,
		"miss_offset": miss_offset,
		"is_pistol": false,
	}
	var res: Dictionary = _mission.call("resolve_incoming_shot", payload) as Dictionary
	if not bool(res.get("fired", false)):
		return
	garrison_shots_at_player += 1
	rec["shots_at_player"] = int(rec.get("shots_at_player", 0)) + 1
	if bool(res.get("hit", false)):
		garrison_hits += 1
	else:
		garrison_near_misses += 1


func _update_garrison_threat(rec: Dictionary, actor: Node3D, delta: float, tstate: Dictionary, _p_pos: Vector3) -> bool:
	if not bool(rec.get("garrison", false)):
		return false
	rec["fire_cd"] = maxf(0.0, float(rec.get("fire_cd", 0.0)) - delta)
	var suppressed_t: float = maxf(0.0, float(rec.get("suppressed_t", 0.0)) - delta)
	rec["suppressed_t"] = suppressed_t
	if suppressed_t > 0.0:
		rec["state"] = "duck"
		rec["state_t"] = maxf(float(rec.get("state_t", 0.0)), 0.2)
		rec["aim_t"] = maxf(0.0, float(rec.get("aim_t", 0.0)) * 0.3)
		actor.call("set_state", 0.0, 0.82, false)
		return true
	var pos: Vector3 = rec["pos"] as Vector3
	var alive: bool = bool(tstate.get("alive", false))
	var exposed: bool = bool(tstate.get("exposed", false))
	var target_eye: Vector3 = tstate.get("eye", Vector3.ZERO) as Vector3
	var to_p: Vector2 = Vector2(target_eye.x - pos.x, target_eye.z - pos.z)
	var flat_dist: float = to_p.length()
	var facing: Vector2 = Vector2(-sin(deg_to_rad(float(rec["yaw"]))), -cos(deg_to_rad(float(rec["yaw"]))))
	var facing_dot: float = 1.0 if flat_dist < 0.01 else facing.dot(to_p / flat_dist)
	var in_range: bool = (
		alive and exposed
		and flat_dist >= GARRISON_PLAYER_MIN_RANGE_M
		and flat_dist <= Rules.GARRISON_PLAYER_RANGE_M
		and facing_dot >= GARRISON_PLAYER_FACING_COS
	)
	var has_los: bool = false
	if in_range:
		var eye_from: Vector3 = pos + Vector3(0.0, 1.38, 0.0)
		if _mission != null and _mission.has_method("_has_los"):
			has_los = bool(_mission.call("_has_los", eye_from, target_eye))
		else:
			has_los = true
	var can_target: bool = in_range and has_los
	if not can_target:
		rec["awareness_t"] = maxf(0.0, float(rec.get("awareness_t", 0.0)) - delta * 0.85)
		rec["aim_t"] = maxf(0.0, float(rec.get("aim_t", 0.0)) - delta * 1.5)
		rec["lost_player_t"] = float(rec.get("lost_player_t", 0.0)) + delta
		if float(rec["lost_player_t"]) >= 1.4:
			rec["shots_at_player"] = 0
		return false
	rec["lost_player_t"] = 0.0
	var delay: float = Rules.enemy_discovery_delay(
		GARRISON_ENEMY_DATA, flat_dist, bool(tstate.get("crouched", false)),
		bool(tstate.get("peeking", false)), bool(tstate.get("noisy", false))
	)
	var rate: float = Rules.enemy_awareness_rate(
		true, bool(tstate.get("crouched", false)), bool(tstate.get("moving", false)),
		bool(tstate.get("noisy", false)), false
	)
	rec["awareness_t"] = minf(delay * 1.5 + 1.0, float(rec.get("awareness_t", 0.0)) + delta * rate)
	if float(rec["awareness_t"]) < delay:
		_garrison_face_toward(rec, actor, target_eye, delta)
		rec["aim_t"] = 0.0
		if str(rec.get("state", "")) != "duck" or float(rec.get("state_t", 0.0)) <= 0.0:
			rec["state"] = "engage"
		actor.call("set_state", 0.0, 0.12, true)
		return true
	_garrison_face_toward(rec, actor, target_eye, delta)
	if str(rec.get("state", "")) != "duck" and str(rec.get("state", "")) != "engage":
		rec["state"] = "engage"
		rec["state_t"] = _rng.randf_range(1.8, 3.4)
	if str(rec.get("state", "")) == "duck":
		rec["state_t"] = float(rec.get("state_t", 0.0)) - delta
		rec["aim_t"] = maxf(0.0, float(rec.get("aim_t", 0.0)) - delta * 0.5)
		actor.call("set_state", 0.0, 0.80, false)
		if float(rec["state_t"]) <= 0.0:
			rec["state"] = "engage"
			rec["state_t"] = _rng.randf_range(1.8, 3.4)
		return true
	actor.call("set_state", 0.0, 0.0, true)
	rec["aim_t"] = float(rec.get("aim_t", 0.0)) + delta
	if float(rec["aim_t"]) >= Rules.GARRISON_FIRE_SETTLE_S and float(rec["fire_cd"]) <= 0.0:
		_garrison_fire_at_player(rec, actor, tstate, flat_dist)
		rec["aim_t"] = 0.0
		rec["state"] = "duck"
		rec["state_t"] = _rng.randf_range(GARRISON_DUCK_MIN_S, GARRISON_DUCK_MAX_S)
		rec["fire_cd"] = _rng.randf_range(0.25, 0.65)
	return true


func get_hittable_garrison() -> Array:
	var out: Array = []
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("garrison", false)) or bool(rec.get("dead", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		out.append({"id": int(rec.get("gid", -1)), "actor": actor})
	return out


func apply_garrison_hit(gid: int, damage: float, _zone: String, _hit_point: Vector3) -> Dictionary:
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("garrison", false)) or int(rec.get("gid", -1)) != gid:
			continue
		if bool(rec.get("dead", false)):
			return {"killed": false, "ignored": true, "health": 0.0}
		rec["health"] = maxf(0.0, float(rec.get("health", GARRISON_HEALTH)) - maxf(0.0, damage))
		rec["suppressed_t"] = maxf(float(rec.get("suppressed_t", 0.0)), 2.4)
		rec["aim_t"] = 0.0
		if float(rec["health"]) <= 0.0:
			var actor: Node3D = rec.get("actor", null) as Node3D
			rec["dead"] = true
			rec["down_t"] = _rng.randf_range(GARRISON_RESPAWN_MIN_S, GARRISON_RESPAWN_MAX_S)
			rec["burst_left"] = 0
			rec["state"] = "down"
			if actor != null and is_instance_valid(actor):
				actor.call("die")
			garrison_kills += 1
			return {"killed": true, "health": 0.0}
		rec["state"] = "duck"
		rec["state_t"] = _rng.randf_range(1.2, 2.2)
		return {"killed": false, "health": float(rec["health"])}
	return {"killed": false, "ignored": true, "health": 0.0}


func suppress_near(pos: Vector3, radius: float, seconds: float) -> int:
	var count: int = 0
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("garrison", false)) or bool(rec.get("dead", false)):
			continue
		var rp: Vector3 = rec["pos"] as Vector3
		if Vector2(rp.x - pos.x, rp.z - pos.z).length() > radius:
			continue
		rec["suppressed_t"] = maxf(float(rec.get("suppressed_t", 0.0)), maxf(0.0, seconds))
		rec["aim_t"] = 0.0
		if str(rec.get("state", "")) == "engage":
			rec["state"] = "duck"
			rec["state_t"] = _rng.randf_range(0.9, 1.6)
		count += 1
	if count > 0:
		garrison_suppressed_events += 1
	return count


func _update_actors(delta: float, p_pos: Vector3) -> void:
	_down_t -= delta
	if _down_t <= 0.0:
		_down_t = _rng.randf_range(AMBIENT_DOWN_INTERVAL_MIN_S, AMBIENT_DOWN_INTERVAL_MAX_S)
		var candidates: Array = []
		for rec_v in _actors:
			var rec: Dictionary = rec_v as Dictionary
			if not bool(rec["dead"]):
				candidates.append(rec)
		if not candidates.is_empty():
			var chosen: Dictionary = candidates[_rng.randi() % candidates.size()] as Dictionary
			var ca: Node3D = chosen["actor"] as Node3D
			if ca != null and is_instance_valid(ca):
				chosen["dead"] = true
				chosen["down_t"] = _rng.randf_range(AMBIENT_DOWN_RESPAWN_MIN_S, AMBIENT_DOWN_RESPAWN_MAX_S)
				chosen["burst_left"] = 0
				ca.call("die")
				down_events += 1
	var target_state: Dictionary = {}
	if _mission != null and _mission.has_method("get_combat_target_state"):
		target_state = _mission.call("get_combat_target_state") as Dictionary
	for rec_v in _actors.duplicate():
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var pos: Vector3 = rec["pos"] as Vector3
		var visible_range: float = ACTOR_HIDE_DISTANCE_M if str(rec["side"]) == _player_side else 230.0
		var near_player: bool = pos.distance_to(p_pos) <= visible_range
		actor.visible = near_player
		if bool(rec["dead"]):
			rec["down_t"] = float(rec["down_t"]) - delta
			rec["vis_t"] = float(rec.get("vis_t", 0.0)) + delta
			if float(rec["vis_t"]) >= 0.05:
				actor.call("advance", float(rec["vis_t"]), false)
				rec["vis_t"] = 0.0
			if float(rec["down_t"]) <= 0.0:
				_respawn_actor(rec)
			continue
		if bool(rec.get("garrison", false)):
			if _update_garrison_threat(rec, actor, delta, target_state, p_pos):
				rec["vis_t"] = float(rec.get("vis_t", 0.0)) + delta
				if float(rec["vis_t"]) >= 0.05:
					actor.call("advance", float(rec["vis_t"]), false)
					rec["vis_t"] = 0.0
				continue
		var state: String = str(rec["state"])
		rec["state_t"] = float(rec["state_t"]) - delta
		if state == "duck":
			actor.call("set_state", 0.0, 0.80, false)
			if float(rec["state_t"]) <= 0.0:
				rec["state"] = "engage"
				rec["state_t"] = _rng.randf_range(1.6, 3.0)
				rec["burst_left"] = 1 + posmod(_rng.randi(), 2)
				rec["shot_t"] = _rng.randf_range(0.15, 0.45)
		elif state == "move":
			var tgt: Vector3 = rec["target_pos"] as Vector3
			var to: Vector3 = tgt - pos
			to.y = 0.0
			var dist: float = to.length()
			if dist > 0.25:
				var step: Vector3 = to / dist * 1.35 * delta
				pos.x = clampf(pos.x + step.x, -126.0, 126.0)
				pos.z = clampf(pos.z + step.z, -158.0, 158.0)
				pos.y = _field.ground_height(pos.x, pos.z)
				rec["pos"] = pos
				actor.position = pos
				rec["yaw"] = rad_to_deg(atan2(-to.x, -to.z))
			actor.call("set_facing_yaw", float(rec["yaw"]))
			actor.call("set_state", 1.35, 0.35, false)
			if dist <= 0.25 or float(rec["state_t"]) <= 0.0:
				rec["state"] = "engage"
				rec["state_t"] = _rng.randf_range(2.2, 3.8)
				rec["burst_left"] = 1 + posmod(_rng.randi(), 2)
				rec["shot_t"] = _rng.randf_range(0.15, 0.45)
		else:
			var target_rec: Dictionary = _find_opponent_target(rec)
			if not target_rec.is_empty():
				var tp: Vector3 = target_rec["pos"] as Vector3
				var d: Vector3 = tp - pos
				if absf(d.x) + absf(d.z) > 0.1:
					var want_yaw: float = rad_to_deg(atan2(-d.x, -d.z))
					var diff: float = wrapf(want_yaw - float(rec["yaw"]), -180.0, 180.0)
					rec["yaw"] = fposmod(float(rec["yaw"]) + clampf(diff, -140.0 * delta, 140.0 * delta), 360.0)
					actor.call("set_facing_yaw", float(rec["yaw"]))
			actor.call("set_state", 0.0, float(rec["crouch"]), true)
			var burst_left: int = int(rec["burst_left"])
			if burst_left > 0:
				rec["shot_t"] = float(rec["shot_t"]) - delta
				if float(rec["shot_t"]) <= 0.0:
					_actor_fire(rec)
					rec["burst_left"] = burst_left - 1
					rec["shot_t"] = _rng.randf_range(0.18, 0.42)
			if float(rec["state_t"]) <= 0.0 and int(rec["burst_left"]) <= 0:
				_choose_next_actor_state(rec)
			elif float(rec["state_t"]) <= 0.0:
				rec["state_t"] = 0.6
		rec["vis_t"] = float(rec.get("vis_t", 0.0)) + delta
		if float(rec["vis_t"]) >= 0.05:
			actor.call("advance", float(rec["vis_t"]), false)
			rec["vis_t"] = 0.0


func _distant_side_origin(side_sign: float) -> Vector3:
	# Position beyond the front-line trenches on the flank / rear skyline.
	var roll: float = _rng.randf()
	var x: float
	var z: float
	if roll < 0.65:
		x = _rng.randf_range(-118.0, 118.0)
		z = side_sign * _rng.randf_range(112.0, 156.0)
	else:
		x = (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(96.0, 124.0)
		z = _rng.randf_range(-130.0, 130.0)
	var gy: float = _field.ground_height(x, z)
	var h: float = 1.4 + _rng.randf_range(0.0, 1.8)
	if _rng.randf() < 0.22:
		h = 6.0 + _rng.randf_range(0.0, 5.5)
	return Vector3(x, gy + h, z)


func _update_distant(delta: float) -> void:
	_distant_tracer_t -= delta
	var spawn_tracers: int = 0
	while _distant_tracer_t <= 0.0 and spawn_tracers < 4:
		_distant_tracer_t += _rng.randf_range(0.20, 0.52)
		spawn_tracers += 1
		var friendly_sign: float = -1.0 if _own_front_z > 0.0 else 1.0
		var enemy_sign: float = -friendly_sign
		var from_friend: bool = _rng.randf() < 0.5
		var origin: Vector3 = _distant_side_origin(friendly_sign if from_friend else enemy_sign)
		var target: Vector3 = _distant_side_origin(enemy_sign if from_friend else friendly_sign)
		# Slight upward arc toward a far aim point, drawing a short streak.
		var dir: Vector3 = target - origin
		if dir.length() < 1.0:
			continue
		dir = dir.normalized()
		dir.y = clampf(dir.y + _rng.randf_range(0.05, 0.20), 0.0, 0.45)
		dir = dir.normalized()
		var offset: float = _rng.randf_range(0.0, 14.0)
		var length: float = _rng.randf_range(14.0, 32.0)
		var a: Vector3 = origin + dir * offset
		var b: Vector3 = origin + dir * (offset + length)
		_emit_tracer(a, b, _rng.randf_range(0.16, 0.34), 0.18)
		_emit_flash(origin, _rng.randf_range(1.2, 2.4), 0.12)
		shots_distant += 1
	_distant_shell_t -= delta
	if _distant_shell_t <= 0.0:
		_distant_shell_t = _rng.randf_range(2.5, 5.2)
		var own_sign: float = 1.0 if _own_front_z > 0.0 else -1.0
		var sign_shell: float = own_sign if _rng.randf() < 0.5 else -own_sign
		var sx: float = _rng.randf_range(-118.0, 118.0)
		var sz: float = sign_shell * _rng.randf_range(108.0, 154.0)
		var shell_pos: Vector3 = Vector3(sx, _field.ground_height(sx, sz), sz)
		last_shell_pos = shell_pos
		has_last_shell = true
		var fx_node: Node = _mission.get("fx") as Node
		if fx_node != null:
			fx_node.call("spawn_artillery_impact", shell_pos)
			fx_node.call("spawn_puff", shell_pos + Vector3(0.0, 1.4, 0.0), Color(0.36, 0.34, 0.30), 1.4, 7.5, 4.4, Vector3(0.35, 2.6, 0.2), 0.66)
			fx_node.call("spawn_puff", shell_pos + Vector3(0.6, 3.2, -0.4), Color(0.42, 0.39, 0.34), 0.8, 5.2, 3.6, Vector3(0.7, 3.0, 0.2), 0.46)
		_emit_flash(shell_pos + Vector3(0.0, 1.4, 0.0), _rng.randf_range(2.8, 4.2), 0.16)
		_emit_tracer(shell_pos + Vector3(_rng.randf_range(-3.0, -1.0), 1.0, 0.0), shell_pos + Vector3(_rng.randf_range(1.0, 3.0), 4.5, 0.0), 0.08, 0.14)
		shells_fired += 1
		var audio: String = "artillery.distant.boom"
		_audio(audio, shell_pos, _rng.randf_range(-14.0, -10.0), 2.8)
	_distant_flare_t -= delta
	if _distant_flare_t <= 0.0:
		_distant_flare_t = _rng.randf_range(14.0, 24.0)
		var f_sign: float = 1.0 if _rng.randf() < 0.5 else -1.0
		var fx2: float = _rng.randf_range(-95.0, 95.0)
		var fz: float = f_sign * _rng.randf_range(92.0, 140.0)
		var fpos: Vector3 = Vector3(fx2, _field.ground_height(fx2, fz) + 2.0, fz)
		var fx_node2: Node = _mission.get("fx") as Node
		if fx_node2 != null:
			var red: bool = _rng.randf() < 0.5
			var col: Color = Color(0.95, 0.34, 0.26) if red else Color(0.96, 0.94, 0.84)
			fx_node2.call("spawn_puff", fpos, col, 0.5, 1.6, 4.2, Vector3(0.0, 5.5, 0.0), 0.72)
			fx_node2.call("spawn_puff", fpos + Vector3(0.4, 6.5, -0.3), col.lightened(0.25), 0.3, 0.9, 3.0, Vector3(0.2, 2.6, 0.1), 0.55)
		_emit_flash(fpos, 1.1, 0.25)
		flares_fired += 1


func _update_pools(delta: float) -> void:
	for entry_v in _tracers:
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry["active"]):
			continue
		entry["t"] = float(entry["t"]) + delta
		if float(entry["t"]) >= float(entry["life"]):
			entry["active"] = false
			(entry["node"] as MeshInstance3D).visible = false
	for entry_v in _flashes:
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry["active"]):
			continue
		entry["t"] = float(entry["t"]) + delta
		if float(entry["t"]) >= float(entry["life"]):
			entry["active"] = false
			(entry["node"] as MeshInstance3D).visible = false


func shutdown() -> void:
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	_actors.clear()
	_initialized = false


func get_state() -> Dictionary:
	var by_side: Dictionary = {}
	var states: Dictionary = {}
	var visible_count: int = 0
	var dead_count: int = 0
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		var side_key: String = str(rec["side"])
		by_side[side_key] = int(by_side.get(side_key, 0)) + 1
		var st: String = "down" if bool(rec["dead"]) else str(rec["state"])
		states[st] = int(states.get(st, 0)) + 1
		if bool(rec["dead"]):
			dead_count += 1
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor) and actor.visible:
			visible_count += 1
	var active_tracers: int = 0
	for t_v in _tracers:
		if bool((t_v as Dictionary)["active"]):
			active_tracers += 1
	var active_flashes: int = 0
	for f_v in _flashes:
		if bool((f_v as Dictionary)["active"]):
			active_flashes += 1
	return {
		"schema": "janus-ww1-ambient-battle-state-v1",
		"actor_count": _actors.size(),
		"actors_by_side": by_side,
		"actor_states": states,
		"friendly_actors": FRIENDLY_ACTORS,
		"enemy_actors": ENEMY_ACTORS,
		"garrison_actors": ENEMY_ACTORS,
		"enemy_trench_garrison_actors": ENEMY_TRENCH_ACTORS,
		"enemy_ridge_outpost_actors": ENEMY_RIDGE_ACTORS,
		"visible_actors": visible_count,
		"downed_actors": dead_count,
		"shots_friend": shots_friend,
		"shots_enemy": shots_enemy,
		"shots_distant": shots_distant,
		"garrison_shots_at_player": garrison_shots_at_player,
		"garrison_hits": garrison_hits,
		"garrison_near_misses": garrison_near_misses,
		"garrison_kills": garrison_kills,
		"garrison_suppressed_events": garrison_suppressed_events,
		"shells_fired": shells_fired,
		"flares_fired": flares_fired,
		"last_shell_pos": [
			snappedf(last_shell_pos.x, 0.1), snappedf(last_shell_pos.y, 0.1), snappedf(last_shell_pos.z, 0.1)
		] if has_last_shell else [],
		"down_events": down_events,
		"tracer_spawns_total": tracer_spawns_total,
		"flash_spawns_total": flash_spawns_total,
		"active_tracers": active_tracers,
		"active_flashes": active_flashes,
		"damage_to_player": true,
		"friendly_ambient_damage_to_player": false,
		"enemy_garrison_damage_to_player": true,
		"enemy_garrison_killable": true,
		"counts_as_mission_enemy": false,
		"affects_objectives": false,
		"affects_wave_or_probe_counts": false,
		"tracer_pool": TRACER_POOL,
		"flash_pool": FLASH_POOL,
		"ok": _actors.size() == FRIENDLY_ACTORS + ENEMY_ACTORS,
	}
