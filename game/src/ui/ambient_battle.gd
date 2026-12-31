extends Node3D

## Cosmetic deterministic ambient battle layer for the WW1 trench mission:
## friendly/enemy background soldiers skirmishing around both trench lines
## plus pooled distant tracer/flash/shell/flare spectacle. Ambient actors are
## deliberately separate from mission enemies: they never damage the player,
## never count as mission enemies, and never clear/breach objectives or
## change wave/probe counts.

const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")

const ACTOR_TEMPLATE_LOD_FRIENDLY := 1
const ACTOR_TEMPLATE_LOD_ENEMY := 2
const ACTOR_HIDE_DISTANCE_M := 95.0
const TRACER_POOL := 16
const FLASH_POOL := 16
const FRONT_FRIENDLY_ACTORS := 8
const REAR_FRIENDLY_ACTORS := 10
const FRIENDLY_ACTORS := FRONT_FRIENDLY_ACTORS + REAR_FRIENDLY_ACTORS
const ENEMY_TRENCH_ACTORS := 8
const ENEMY_RIDGE_ACTORS := 5
const ENEMY_ACTORS := ENEMY_TRENCH_ACTORS + ENEMY_RIDGE_ACTORS
const NML_ENEMY_ACTORS := ENEMY_RIDGE_ACTORS
const GARRISON_HEALTH := 48.0
const GARRISON_PLAYER_MIN_RANGE_M := 4.0
const GARRISON_PLAYER_FACING_COS := 0.25
const GARRISON_DUCK_MIN_S := 0.9
const GARRISON_DUCK_MAX_S := 1.8
const GARRISON_RESPAWN_MIN_S := 8.0
const GARRISON_RESPAWN_MAX_S := 12.0
const GARRISON_ENEMY_DATA := {
	"ai_role": "infantry", "perception_gain": 1.05, "preferred_range": 20.0,
	"vision_range": 80.0, "damage": 16, "health": 64, "movement_speed": 3.0,
}
const AMBIENT_DOWN_INTERVAL_MIN_S := 14.0
const AMBIENT_DOWN_INTERVAL_MAX_S := 22.0
const AMBIENT_DOWN_RESPAWN_MIN_S := 6.0
const AMBIENT_DOWN_RESPAWN_MAX_S := 10.0
# Only the nearest ambient actors run the two-handed rifle IK overlay (bounded
# by count/distance so the layer stays cheap); farther/LOD2 actors stay weaponless.
const AMBIENT_OVERLAY_MAX_ACTORS := 6
const AMBIENT_OVERLAY_MAX_M := 20.0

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
var _tracer_enemy_mat: StandardMaterial3D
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
var garrison_shots_at_player: int = 0
var garrison_hits: int = 0
var garrison_near_misses: int = 0
var garrison_kills: int = 0
var garrison_suppressed_events: int = 0
var _garrison_next_id: int = 1
var shells_fired: int = 0
var flares_fired: int = 0
var down_events: int = 0
var last_shell_pos: Vector3 = Vector3.ZERO
var has_last_shell: bool = false
var tracer_spawns_total: int = 0
var flash_spawns_total: int = 0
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
	_tracer_mat.albedo_color = Color(1.0, 0.88, 0.58, 0.88)
	_tracer_mat.disable_receive_shadows = true
	_tracer_enemy_mat = StandardMaterial3D.new()
	_tracer_enemy_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_enemy_mat.albedo_color = Color(1.0, 0.62, 0.38, 0.82)
	_tracer_enemy_mat.disable_receive_shadows = true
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
		_tracers.append({"node": mi, "active": false, "t": 0.0, "life": 0.12, "base_scale": Vector3.ONE})
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.80, 0.48, 0.62)
	_flash_mat.disable_receive_shadows = true
	_flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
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
		_flashes.append({"node": fm, "active": false, "t": 0.0, "life": 0.075, "base_scale": 0.5})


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


func _anchor_world(side_value: String, role: String) -> Vector3:
	for a_v in _anchors.keys():
		var a: Dictionary = _anchors[a_v] as Dictionary
		if str(a.get("side", "")) != side_value or str(a.get("role", "")) != role:
			continue
		var ap: Array = a.get("pos", []) as Array
		if ap.size() >= 3:
			return Vector3(float(ap[0]), float(ap[1]), float(ap[2]))
	return Vector3.INF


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
	var own_pick: Array = _pick_roster_positions(own_anchors, _friendly_front_dir, FRONT_FRIENDLY_ACTORS, 0)
	for item_v in own_pick:
		var item: Dictionary = item_v as Dictionary
		_spawn_actor(_player_side, _friendly_folder, _friendly_weapon, item["pos"] as Vector3, item["yaw"] as float, ACTOR_TEMPLATE_LOD_FRIENDLY, {
			"role": "skirmisher", "state": "engage", "combatant": true, "rear_safe": false,
		})
	var rear_added: int = _spawn_rear_friendly_roster()
	# Top up with front fire-bay sentries if the pocket is missing rear anchors.
	if rear_added < REAR_FRIENDLY_ACTORS:
		var extra_plans: Array = [
			{"role": "sentry", "anchor": "front_bay_2", "off": Vector2(1.4, 1.5)},
			{"role": "sentry", "anchor": "front_bay_1", "off": Vector2(-1.6, 1.2)},
			{"role": "messenger", "anchor": "support_trench", "off": Vector2(1.0, 0.0)},
			{"role": "work_party", "anchor": "support_trench", "off": Vector2(-1.2, 1.2)},
		]
		var idx: int = 0
		while rear_added < REAR_FRIENDLY_ACTORS and idx < extra_plans.size() * 4:
			var plan: Dictionary = extra_plans[idx % extra_plans.size()] as Dictionary
			idx += 1
			var base: Vector3 = _anchor_world(_player_side, str(plan["anchor"]))
			if base == Vector3.INF:
				continue
			var off: Vector2 = plan["off"] as Vector2
			var feet: Vector3 = _snap_feet(base.x + off.x + 0.6 * float(idx % 3), base.z + off.y)
			var yaw: float = rad_to_deg(atan2(0.0, _friendly_front_dir.y))
			_spawn_actor(_player_side, _friendly_folder, _friendly_weapon, feet, yaw, ACTOR_TEMPLATE_LOD_FRIENDLY, {
				"role": str(plan["role"]), "state": "loiter", "crouch": 0.25, "aim": true,
				"combatant": false, "rear_safe": true,
			})
			rear_added += 1
	var enemy_dir: Vector2 = -_friendly_front_dir
	var enemy_pick: Array = _pick_roster_positions(enemy_anchors, enemy_dir, ENEMY_TRENCH_ACTORS, 1)
	for item_v in enemy_pick:
		var item: Dictionary = item_v as Dictionary
		_spawn_actor(_enemy_side, _enemy_folder, _enemy_weapon, item["pos"] as Vector3, item["yaw"] as float, ACTOR_TEMPLATE_LOD_ENEMY, {
			"role": "rifleman", "state": "engage", "combatant": true, "rear_safe": false, "post_kind": "trench",
		})
	var ridge_pick: Array = _pick_ridge_picket_positions(enemy_dir, ENEMY_RIDGE_ACTORS)
	for item_v in ridge_pick:
		var ritem: Dictionary = item_v as Dictionary
		_spawn_actor(_enemy_side, _enemy_folder, _enemy_weapon, ritem["pos"] as Vector3, ritem["yaw"] as float, ACTOR_TEMPLATE_LOD_ENEMY, {
			"role": "rifleman", "state": "engage", "combatant": true, "rear_safe": false, "post_kind": "ridge_outpost",
		})


func _spawn_rear_friendly_roster() -> int:
	var rear: Vector3 = _anchor_world(_player_side, "rear_staging")
	var support: Vector3 = _anchor_world(_player_side, "support_trench")
	var front: Vector3 = _anchor_world(_player_side, "front_line")
	var comm_e: Vector3 = _anchor_world(_player_side, "comm_trench_east")
	var comm_w: Vector3 = _anchor_world(_player_side, "comm_trench_west")
	var bay2: Vector3 = _anchor_world(_player_side, "front_bay_2")
	if rear == Vector3.INF:
		return 0
	var front_yaw: float = rad_to_deg(atan2(-_friendly_front_dir.x, -_friendly_front_dir.y))
	var side_x: float = 1.0
	var aid_x: float = 88.0 if _player_side == "british_commonwealth" else -88.0
	var aid_z: float = 148.5 if _player_side == "british_commonwealth" else -148.5
	var aid: Vector3 = _snap_feet(aid_x, aid_z)
	var plans: Array = [
		{"role": "sentry", "pos": _snap_feet(rear.x - 2.3 * side_x, rear.z + 1.6), "yaw": front_yaw, "crouch": 0.15, "aim": true},
		{"role": "sentry", "pos": _snap_feet(rear.x + 2.2 * side_x, rear.z + 0.8), "yaw": front_yaw, "crouch": 0.20, "aim": true},
		{"role": "officer", "pos": _snap_feet(rear.x + 0.8, rear.z + 4.6), "yaw": front_yaw + 15.0, "crouch": 0.0, "aim": false},
		{"role": "resting", "pos": _snap_feet(rear.x - 2.0 * side_x, rear.z + 4.4), "yaw": front_yaw - 60.0, "crouch": 0.86, "aim": false},
		{"role": "work_party", "pos": _snap_feet(rear.x + 3.2 * side_x, rear.z + 4.2), "yaw": front_yaw + 70.0, "crouch": 0.62, "aim": false},
		{"role": "aid_post", "pos": _snap_feet(aid.x, aid.z), "yaw": front_yaw + 90.0, "crouch": 0.30, "aim": false},
		{"role": "aid_post", "pos": _snap_feet(aid.x + 1.7 * side_x, aid.z - 1.2), "yaw": front_yaw - 90.0, "crouch": 0.68, "aim": false},
		{"role": "work_party", "pos": _snap_feet(support.x - 1.8 * side_x, support.z + 1.4), "yaw": front_yaw - 30.0, "crouch": 0.58, "aim": false},
	]
	var added: int = 0
	for plan_v in plans:
		if added >= REAR_FRIENDLY_ACTORS:
			break
		var plan: Dictionary = plan_v as Dictionary
		_spawn_actor(_player_side, _friendly_folder, _friendly_weapon, plan["pos"] as Vector3, float(plan["yaw"]), ACTOR_TEMPLATE_LOD_FRIENDLY, {
			"role": str(plan["role"]), "state": "loiter", "crouch": float(plan["crouch"]),
			"aim": bool(plan["aim"]), "combatant": false, "rear_safe": true,
		})
		added += 1
	# Messengers and a two-man stretcher party patrol the rear/support/comm trenches.
	var comm_route: Array = []
	if comm_e != Vector3.INF and support != Vector3.INF:
		comm_route = [_snap_feet(comm_e.x, comm_e.z), _snap_feet(support.x, support.z), _snap_feet(comm_e.x, comm_e.z)]
	elif comm_w != Vector3.INF and support != Vector3.INF:
		comm_route = [_snap_feet(comm_w.x, comm_w.z), _snap_feet(support.x, support.z), _snap_feet(comm_w.x, comm_w.z)]
	var patrol_plans: Array = [
		{"role": "stretcher_party", "route": [_snap_feet(rear.x + 1.2, rear.z), _snap_feet(aid.x, aid.z)], "speed": 1.55},
		{"role": "messenger", "route": [_snap_feet(rear.x, rear.z + 2.0), _snap_feet(support.x, support.z)], "speed": 2.4},
		{"role": "messenger", "route": comm_route, "speed": 2.2},
		{"role": "messenger", "route": [_snap_feet(support.x, support.z), _snap_feet(front.x, front.z + _friendly_front_dir.y)], "speed": 2.05},
	]
	for pp_v in patrol_plans:
		if added >= REAR_FRIENDLY_ACTORS:
			break
		var pp: Dictionary = pp_v as Dictionary
		var route: Array = pp["route"] as Array
		if route.size() < 2:
			continue
		var is_stretcher: bool = str(pp["role"]) == "stretcher_party"
		if is_stretcher and added + 2 > REAR_FRIENDLY_ACTORS:
			continue
		var p0: Vector3 = route[0] as Vector3
		var p1: Vector3 = route[1] as Vector3
		var dir2: Vector2 = Vector2(p1.x - p0.x, p1.z - p0.z)
		var yaw: float = rad_to_deg(atan2(-dir2.x, -dir2.y)) if dir2.length() > 0.01 else front_yaw
		var rec: Dictionary = _spawn_actor(
			_player_side, _friendly_folder, _friendly_weapon, p0, yaw, ACTOR_TEMPLATE_LOD_FRIENDLY, {
				"role": str(pp["role"]), "state": "patrol", "speed": float(pp["speed"]),
				"route": route, "crouch": 0.25 if is_stretcher else 0.12, "aim": false,
				"combatant": false, "rear_safe": true,
			}
		)
		if rec.is_empty():
			continue
		added += 1
		if is_stretcher:
			var partner_pos: Vector3 = _snap_feet(p0.x + 0.9, p0.z + 0.35)
			var rec2: Dictionary = _spawn_actor(
				_player_side, _friendly_folder, _friendly_weapon, partner_pos, yaw, ACTOR_TEMPLATE_LOD_FRIENDLY, {
					"role": "stretcher_party", "state": "patrol", "speed": float(pp["speed"]),
					"route": route, "crouch": 0.25, "aim": false,
					"combatant": false, "rear_safe": true,
				}
			)
			if not rec2.is_empty():
				added += 1
	# Top up rear gap with sentries on the support/front line if anchor paths were short.
	while added < REAR_FRIENDLY_ACTORS:
		var idx: int = added
		var pos_t: Vector3 = _snap_feet(support.x + 1.5 * float(idx % 3 - 1), support.z + 1.2 * float(idx % 2))
		_spawn_actor(_player_side, _friendly_folder, _friendly_weapon, pos_t, front_yaw, ACTOR_TEMPLATE_LOD_FRIENDLY, {
			"role": "sentry", "state": "loiter", "crouch": 0.2, "aim": true,
			"combatant": false, "rear_safe": true,
		})
		added += 1
	return added


func _spawn_nml_enemy_roster(enemy_dir: Vector2) -> void:
	var sap: Vector3 = _anchor_world(_enemy_side, "sap_head")
	var enemy_comm_e: Vector3 = _anchor_world(_enemy_side, "comm_trench_east")
	var enemy_listening: Vector3 = _anchor_world(_enemy_side, "listening_post")
	if sap == Vector3.INF:
		sap = Vector3(0.0, 0.0, _enemy_front_z - enemy_dir.y * 22.0)
	var enemy_yaw: float = rad_to_deg(atan2(-enemy_dir.x, -enemy_dir.y))
	var nml_points: Array = [
		{"role": "runner", "pos": _snap_feet(sap.x - 3.0, sap.z + enemy_dir.y * 8.0)},
		{"role": "runner", "pos": _snap_feet(sap.x + 4.5, sap.z + enemy_dir.y * 16.0)},
		{"role": "sentry", "pos": _snap_feet(sap.x - 10.0, sap.z + enemy_dir.y * 2.0)},
	]
	if enemy_comm_e != Vector3.INF:
		nml_points.append({"role": "work_party", "pos": _snap_feet(enemy_comm_e.x, enemy_comm_e.z)})
	elif enemy_listening != Vector3.INF:
		nml_points.append({"role": "sentry", "pos": _snap_feet(enemy_listening.x, enemy_listening.z)})
	for p_v in nml_points:
		if _actors.size() >= FRIENDLY_ACTORS + ENEMY_ACTORS:
			break
		var plan: Dictionary = p_v as Dictionary
		_spawn_actor(_enemy_side, _enemy_folder, _enemy_weapon, plan["pos"] as Vector3, enemy_yaw, ACTOR_TEMPLATE_LOD_ENEMY, {
			"role": str(plan["role"]), "state": "engage" if str(plan["role"]) == "runner" else "loiter",
			"crouch": 0.25, "aim": true, "combatant": false, "rear_safe": false,
		})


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


func _spawn_actor(
	side_value: String, folder: String, weapon_id: String, feet: Vector3,
	yaw_deg: float, lod: int, extra: Dictionary = {}
) -> Dictionary:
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
	var st: String = str(extra.get("state", "engage"))
	var crouch_v: float = float(extra.get("crouch", 0.22))
	var speed_v: float = float(extra.get("speed", 0.0))
	var aim_v: bool = bool(extra.get("aim", st == "engage"))
	actor.call("set_state", speed_v if st == "patrol" else 0.0, crouch_v, aim_v)
	actor.call("advance_initial", _rng.randf_range(0.0, 0.6))
	var rec: Dictionary = {
		"actor": actor,
		"side": side_value,
		"folder": folder,
		"weapon_id": weapon_id,
		"lod": lod,
		"home": feet,
		"pos": feet,
		"yaw": yaw_deg,
		"base_yaw": yaw_deg,
		"role": str(extra.get("role", "skirmisher")),
		"state": st,
		"state_t": _rng.randf_range(1.8, 3.6),
		"target_pos": feet,
		"burst_left": 0,
		"shot_t": _rng.randf_range(0.15, 0.7),
		"crouch": crouch_v,
		"aim": aim_v,
		"patrol_speed": speed_v,
		"route": (extra.get("route", []) as Array).duplicate(),
		"route_i": 0,
		"route_dir": 1,
		"combatant": bool(extra.get("combatant", st == "engage")),
		"rear_safe": bool(extra.get("rear_safe", false)),
		"applied_speed": speed_v if st == "patrol" else 0.0,
		"applied_crouch": crouch_v,
		"applied_aim": aim_v,
		"applied_yaw": yaw_deg,
		"lod_t": 0.25 + 0.37 * float(_actors.size() % 5),
		"post_kind": str(extra.get("post_kind", "trench")),
		"garrison": side_value == _enemy_side,
		"gid": (_garrison_next_id if side_value == _enemy_side else -1),
		"health": (GARRISON_HEALTH if side_value == _enemy_side else 0.0),
		"awareness_t": 0.0,
		"aim_t": 0.0,
		"shots_at_player": 0,
		"suppressed_t": 0.0,
		"lost_player_t": 0.0,
		"fire_cd": _rng.randf_range(0.3, 1.4),
		"down_t": 0.0,
		"vis_t": 0.0,
		"dead": false,
	}
	if side_value == _enemy_side:
		_garrison_next_id += 1
	_actors.append(rec)
	return rec


func _find_opponent_target(rec: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = 1.0e18
	var pos: Vector3 = rec["pos"] as Vector3
	for other_v in _actors:
		var other: Dictionary = other_v as Dictionary
		if bool(other["dead"]) or not bool(other.get("combatant", true)):
			continue
		if str(other["side"]) == str(rec["side"]):
			continue
		var d: float = (other["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = other
	return best


func _emit_tracer(from_pos: Vector3, to_pos: Vector3, thickness: float, life_s: float, enemy_tint: bool = false) -> void:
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
	node.material_override = _tracer_enemy_mat if enemy_tint else _tracer_mat
	node.transform = Transform3D(basis.scaled(Vector3(thickness, length, thickness)), (from_pos + to_pos) * 0.5)
	entry["base_scale"] = node.scale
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
	var s: float = maxf(0.05, size)
	node.scale = Vector3.ONE * s
	entry["base_scale"] = s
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
	var streak_len: float = _rng.randf_range(2.4, 4.8)
	var end_pos: Vector3 = muzzle + dir * streak_len + Vector3(_rng.randf_range(-miss, miss) * 0.12, _rng.randf_range(0.02, 0.16), _rng.randf_range(-miss, miss) * 0.12)
	_emit_tracer(muzzle + dir * 0.05, end_pos, 0.018, 0.10, not is_friend)
	_emit_flash(muzzle + dir * 0.12, 0.30 + _rng.randf_range(0.0, 0.14), 0.07)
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
	var replacement: Dictionary = _spawn_actor(str(rec["side"]), folder, weapon_id, home, float(rec["yaw"]), lod, {
		"role": str(rec.get("role", "skirmisher")),
		"state": "duck",
		"crouch": float(rec.get("crouch", 0.2)),
		"aim": bool(rec.get("aim", false)),
		"combatant": bool(rec.get("combatant", true)),
		"rear_safe": bool(rec.get("rear_safe", false)),
		"post_kind": str(rec.get("post_kind", "trench")),
	})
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
	_update_actors(delta, p_pos, state_time)
	_update_distant(delta)
	_update_pools(delta)


func _apply_actor_pose(rec: Dictionary, actor: Node3D, speed_v: float, crouch_v: float, aim_v: bool) -> void:
	if absf(speed_v - float(rec.get("applied_speed", 0.0))) > 0.05 \
			or absf(crouch_v - float(rec.get("applied_crouch", 0.0))) > 0.02 \
			or aim_v != bool(rec.get("applied_aim", false)):
		actor.call("set_state", speed_v, crouch_v, aim_v)
		rec["applied_speed"] = speed_v
		rec["applied_crouch"] = crouch_v
		rec["applied_aim"] = aim_v


func _apply_actor_yaw(rec: Dictionary, actor: Node3D, yaw_deg: float) -> void:
	if absf(wrapf(yaw_deg - float(rec.get("applied_yaw", 0.0)), -180.0, 180.0)) > 0.25:
		actor.call("set_facing_yaw", yaw_deg)
		rec["applied_yaw"] = yaw_deg


func _update_actor_lod(rec: Dictionary, actor: Node3D, dist: float) -> void:
	if bool(rec.get("dead", false)):
		return
	var side: String = str(rec.get("side", ""))
	var folder: String = str(rec.get("folder", "british"))
	var cur: int = int(rec.get("lod", 1))
	var desired: int = cur
	if side == _player_side:
		# Friendly cosmetic actors: LOD1 near, LOD2 far (with hysteresis).
		if cur == 1 and dist > 34.0:
			desired = 2
		elif cur == 2 and dist < 24.0:
			desired = 1
	else:
		# Opposing garrison: raise the nearest few to LOD1 so their two-handed
		# rifle hold is visible when they are actually shooting at the player, and
		# drop them back to the cheap LOD2 once they are clearly out of range.
		if cur == 2 and dist < 16.0 and _templates.has("char_%s_1" % folder):
			desired = 1
		elif cur == 1 and dist > 26.0:
			desired = 2
	if desired == cur:
		return
	if not _templates.has("char_%s_%d" % [folder, desired]):
		return
	actor.call("set_lod", desired)
	rec["lod"] = desired
	# Ambient actors never cast shadows, even after a LOD raise rebuilds their
	# model (the rebuild re-enables shadows for LOD0/1).
	actor.call("_set_shadow_mode", actor, false)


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
		"shooter_id": int(rec.get("gid", 0)),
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
		bool(tstate.get("is_leaning", false)), bool(tstate.get("noisy", false))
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


func _update_actors(delta: float, p_pos: Vector3, state_time: float) -> void:
	_down_t -= delta
	if _down_t <= 0.0:
		_down_t = _rng.randf_range(AMBIENT_DOWN_INTERVAL_MIN_S, AMBIENT_DOWN_INTERVAL_MAX_S)
		var candidates: Array = []
		for rec_v in _actors:
			var rec: Dictionary = rec_v as Dictionary
			if not bool(rec["dead"]) and bool(rec.get("combatant", true)):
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
	# Nearest visible LOD0/LOD1 actors get the two-handed rifle IK overlay so
	# their rifle is actually gripped instead of floating at the chest.
	var overlay_list: Array = []
	for rec_v in _actors:
		var pr: Dictionary = rec_v as Dictionary
		if bool(pr.get("dead", false)):
			continue
		if int(pr.get("lod", 2)) >= 2:
			continue
		var pa: Node3D = pr.get("actor", null) as Node3D
		if pa == null or not is_instance_valid(pa):
			continue
		var pp: Vector3 = pr.get("pos", Vector3.ZERO) as Vector3
		var pd: float = pp.distance_to(p_pos)
		if pd <= AMBIENT_OVERLAY_MAX_M:
			overlay_list.append({"dist": pd, "rec": pr})
	overlay_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)
	var overlay_recs: Dictionary = {}
	for i in range(mini(overlay_list.size(), AMBIENT_OVERLAY_MAX_ACTORS)):
		overlay_recs[(overlay_list[i] as Dictionary)["rec"]] = true
	for rec_v in _actors.duplicate():
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var pos: Vector3 = rec["pos"] as Vector3
		var visible_range: float = ACTOR_HIDE_DISTANCE_M if str(rec["side"]) == _player_side else 230.0
		var dist_to_player: float = pos.distance_to(p_pos)
		var near_player: bool = dist_to_player <= visible_range
		actor.visible = near_player
		if bool(rec["dead"]):
			rec["down_t"] = float(rec["down_t"]) - delta
			if near_player:
				rec["vis_t"] = float(rec.get("vis_t", 0.0)) + delta
				if float(rec["vis_t"]) >= 0.10:
					actor.call("advance", float(rec["vis_t"]), false)
					rec["vis_t"] = 0.0
			if float(rec["down_t"]) <= 0.0:
				_respawn_actor(rec)
			continue
		if not near_player and not bool(rec.get("combatant", true)):
			continue
		if bool(rec.get("garrison", false)):
			if _update_garrison_threat(rec, actor, delta, target_state, p_pos):
				if near_player:
					rec["vis_t"] = float(rec.get("vis_t", 0.0)) + delta
					if float(rec["vis_t"]) >= 0.05:
						actor.call("advance", float(rec["vis_t"]), overlay_recs.has(rec))
						rec["vis_t"] = 0.0
				continue
		if near_player:
			rec["lod_t"] = float(rec.get("lod_t", 0.0)) - delta
			if float(rec["lod_t"]) <= 0.0:
				rec["lod_t"] = 0.5
				_update_actor_lod(rec, actor, dist_to_player)
		var state: String = str(rec["state"])
		rec["state_t"] = float(rec["state_t"]) - delta
		if state == "loiter":
			if str(rec["role"]) == "officer":
				rec["yaw"] = float(rec["base_yaw"]) + sin(state_time * 0.22 + float(int(rec["actor"].get_instance_id() % 7))) * 16.0
				_apply_actor_yaw(rec, actor, float(rec["yaw"]))
			_apply_actor_pose(rec, actor, 0.0, float(rec["crouch"]), bool(rec.get("aim", false)))
		elif state == "patrol":
			var route: Array = rec.get("route", []) as Array
			if route.size() >= 2:
				var ri: int = int(rec.get("route_i", 0))
				var rdir: int = int(rec.get("route_dir", 1))
				var tgt: Vector3 = route[ri] as Vector3
				var to: Vector3 = tgt - pos
				to.y = 0.0
				var dist: float = to.length()
				var pspeed: float = float(rec.get("patrol_speed", 2.0))
				if dist <= 0.35:
					var next_i: int = ri + rdir
					if next_i >= route.size() or next_i < 0:
						rdir = -rdir
						next_i = ri + rdir
					rec["route_i"] = clampi(next_i, 0, route.size() - 1)
					rec["route_dir"] = rdir
				else:
					var step: Vector3 = to / dist * pspeed * delta
					pos.x += step.x
					pos.z += step.z
					pos.y = _field.ground_height(pos.x, pos.z)
					rec["pos"] = pos
					actor.position = pos
					rec["yaw"] = rad_to_deg(atan2(-to.x, -to.z))
					_apply_actor_yaw(rec, actor, float(rec["yaw"]))
				_apply_actor_pose(rec, actor, pspeed, float(rec["crouch"]), bool(rec.get("aim", false)))
		elif state == "duck":
			_apply_actor_pose(rec, actor, 0.0, 0.80, false)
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
			_apply_actor_yaw(rec, actor, float(rec["yaw"]))
			_apply_actor_pose(rec, actor, 1.35, 0.35, false)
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
					_apply_actor_yaw(rec, actor, float(rec["yaw"]))
			_apply_actor_pose(rec, actor, 0.0, float(rec["crouch"]), true)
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
		if near_player:
			rec["vis_t"] = float(rec.get("vis_t", 0.0)) + delta
			# Update throttling / LOD: near <=28 m 20 Hz, mid/far 10 Hz.
			var vis_interval: float = 0.05 if dist_to_player <= 28.0 else 0.10
			if float(rec["vis_t"]) >= vis_interval:
				actor.call("advance", float(rec["vis_t"]), overlay_recs.has(rec))
				rec["vis_t"] = 0.0
		else:
			# Hidden combatants keep firing state cheaply; animation is suspended.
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
	while _distant_tracer_t <= 0.0 and spawn_tracers < 2:
		# Mix single shots with occasional short bursts for life, then leave lulls.
		var burst: int = 2 + (_rng.randi() % 2) if _rng.randf() < 0.22 else 1
		_distant_tracer_t += _rng.randf_range(0.28, 0.72) if burst == 1 else _rng.randf_range(0.55, 1.10)
		var friendly_sign: float = -1.0 if _own_front_z > 0.0 else 1.0
		var enemy_sign: float = -friendly_sign
		var from_friend: bool = _rng.randf() < 0.5
		var origin_base: Vector3 = _distant_side_origin(friendly_sign if from_friend else enemy_sign)
		var target_base: Vector3 = _distant_side_origin(enemy_sign if from_friend else friendly_sign)
		for b_i in range(burst):
			if spawn_tracers >= 2:
				break
			spawn_tracers += 1
			var origin: Vector3 = origin_base + Vector3(_rng.randf_range(-1.8, 1.8), _rng.randf_range(-0.2, 0.4), _rng.randf_range(-1.8, 1.8))
			var target: Vector3 = target_base + Vector3(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-0.5, 1.0), _rng.randf_range(-6.0, 6.0))
			# Slight upward arc toward a far aim point, drawing a short streak.
			var dir: Vector3 = target - origin
			if dir.length() < 1.0:
				continue
			dir = dir.normalized()
			dir.y = clampf(dir.y + _rng.randf_range(0.04, 0.18), -0.02, 0.42)
			dir = dir.normalized()
			var offset: float = _rng.randf_range(0.0, 14.0)
			var length: float = _rng.randf_range(12.0, 28.0)
			var a: Vector3 = origin + dir * offset
			var b: Vector3 = origin + dir * (offset + length)
			var enemy_tint: bool = not from_friend
			_emit_tracer(a, b, _rng.randf_range(0.14, 0.28), _rng.randf_range(0.14, 0.22), enemy_tint)
			# Distant muzzle flash is occasional to avoid constant sparkles.
			if b_i == 0 and _rng.randf() < 0.55:
				_emit_flash(origin + dir * 0.8, _rng.randf_range(0.9, 1.8), 0.10)
			shots_distant += 1
	_distant_shell_t -= delta
	if _distant_shell_t <= 0.0:
		# Uneven cadence: occasional lull, occasional follow-up thump.
		_distant_shell_t = _rng.randf_range(2.2, 6.0) if _rng.randf() < 0.78 else _rng.randf_range(1.2, 2.2)
		var own_sign: float = 1.0 if _own_front_z > 0.0 else -1.0
		var sign_shell: float = own_sign if _rng.randf() < 0.5 else -own_sign
		var sx: float = _rng.randf_range(-118.0, 118.0)
		var sz: float = sign_shell * _rng.randf_range(108.0, 154.0)
		var shell_pos: Vector3 = Vector3(sx, _field.ground_height(sx, sz), sz)
		last_shell_pos = shell_pos
		has_last_shell = true
		var fx_node: Node = _mission.get("fx") as Node
		var heavy: bool = _rng.randf() < 0.35
		if fx_node != null:
			fx_node.call("spawn_artillery_impact", shell_pos)
			# Extra drifting smoke gives depth; keep count/caps bounded.
			var smoke_scale: float = 1.15 if heavy else 0.85
			fx_node.call(
				"spawn_puff", shell_pos + Vector3(0.0, 1.2, 0.0),
				Color(0.34, 0.32, 0.28), 1.1 * smoke_scale, 6.2 * smoke_scale,
				4.6 + _rng.randf_range(0.0, 0.8), Vector3(_rng.randf_range(-0.2, 0.5), 2.2, _rng.randf_range(-0.2, 0.3)), 0.52
			)
			if heavy:
				fx_node.call(
					"spawn_puff", shell_pos + Vector3(0.6, 2.8, -0.4),
					Color(0.44, 0.41, 0.36), 0.8, 4.8, 3.8,
					Vector3(0.55, 2.6, 0.15), 0.34
				)
		_emit_flash(shell_pos + Vector3(0.0, 1.2, 0.0), _rng.randf_range(2.2, 3.6) if heavy else _rng.randf_range(1.6, 2.6), 0.14)
		# A short dirt throw reads as impact direction without a bright line.
		_emit_tracer(shell_pos + Vector3(_rng.randf_range(-2.4, -0.8), 0.8, _rng.randf_range(-0.4, 0.4)), shell_pos + Vector3(_rng.randf_range(0.8, 2.6), 3.8 + _rng.randf_range(0.0, 1.2), _rng.randf_range(-0.4, 0.4)), 0.07, 0.12, false)
		shells_fired += 1
		var audio: String = "artillery.distant.boom"
		_audio(audio, shell_pos, _rng.randf_range(-15.0, -10.5), 2.4)
	_distant_flare_t -= delta
	if _distant_flare_t <= 0.0:
		_distant_flare_t = _rng.randf_range(16.0, 30.0)
		var f_sign: float = 1.0 if _rng.randf() < 0.5 else -1.0
		var fx2: float = _rng.randf_range(-95.0, 95.0)
		var fz: float = f_sign * _rng.randf_range(92.0, 140.0)
		var fpos: Vector3 = Vector3(fx2, _field.ground_height(fx2, fz) + 2.0, fz)
		var fx_node2: Node = _mission.get("fx") as Node
		var red: bool = _rng.randf() < 0.45
		var col: Color = Color(0.92, 0.36, 0.28) if red else Color(0.95, 0.93, 0.82)
		if fx_node2 != null:
			# Rising flare glow + small drifting smoke; subdued so it doesn't steal focus.
			fx_node2.call("spawn_puff", fpos, col, 0.42, 1.3, 4.8, Vector3(_rng.randf_range(-0.1, 0.1), 4.8, _rng.randf_range(-0.1, 0.1)), 0.56)
			fx_node2.call("spawn_puff", fpos + Vector3(0.2, 5.5, -0.2), col.lightened(0.22), 0.24, 0.72, 3.2, Vector3(0.15, 2.2, 0.05), 0.38)
			fx_node2.call("spawn_puff", fpos + Vector3(0.0, 1.2, 0.0), Color(0.40, 0.39, 0.36), 0.18, 0.72, 3.4, Vector3(0.0, 0.8, 0.0), 0.16)
		_emit_flash(fpos + Vector3(0.0, 0.6, 0.0), 0.9 if red else 1.0, 0.28)
		flares_fired += 1


func _update_pools(delta: float) -> void:
	for entry_v in _tracers:
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry["active"]):
			continue
		entry["t"] = float(entry["t"]) + delta
		var life_t: float = maxf(0.001, float(entry["life"]))
		var k: float = clampf(1.0 - float(entry["t"]) / life_t, 0.0, 1.0)
		var node: MeshInstance3D = entry["node"] as MeshInstance3D
		if float(entry["t"]) >= life_t:
			entry["active"] = false
			node.visible = false
			continue
		var base: Vector3 = entry.get("base_scale", node.scale) as Vector3
		node.scale = Vector3(base.x * (0.35 + 0.65 * k), base.y, base.z * (0.35 + 0.65 * k))
	for entry_v in _flashes:
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry["active"]):
			continue
		entry["t"] = float(entry["t"]) + delta
		var life_f: float = maxf(0.001, float(entry["life"]))
		var kf: float = clampf(1.0 - float(entry["t"]) / life_f, 0.0, 1.0)
		var fnode: MeshInstance3D = entry["node"] as MeshInstance3D
		if float(entry["t"]) >= life_f:
			entry["active"] = false
			fnode.visible = false
			continue
		var bs: float = float(entry.get("base_scale", fnode.scale.x))
		fnode.scale = Vector3.ONE * bs * (0.45 + 0.55 * kf)


func shutdown() -> void:
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	_actors.clear()
	_initialized = false


func get_snapshot() -> Dictionary:
	var actors: Array = []
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		var ap: Vector3 = rec.get("pos", Vector3.ZERO) as Vector3
		var tp: Vector3 = rec.get("target_pos", Vector3.ZERO) as Vector3
		actors.append({
			"side": str(rec.get("side", "")), "gid": int(rec.get("gid", -1)),
			"home": [snappedf(float((rec.get("home", Vector3.ZERO) as Vector3).x), 0.001), snappedf(float((rec.get("home", Vector3.ZERO) as Vector3).y), 0.001), snappedf(float((rec.get("home", Vector3.ZERO) as Vector3).z), 0.001)],
			"pos": [snappedf(ap.x, 0.001), snappedf(ap.y, 0.001), snappedf(ap.z, 0.001)],
			"yaw": snappedf(float(rec.get("yaw", 0.0)), 0.01),
			"base_yaw": snappedf(float(rec.get("base_yaw", 0.0)), 0.01),
			"role": str(rec.get("role", "")), "state": str(rec.get("state", "engage")),
			"state_t": snappedf(float(rec.get("state_t", 0.0)), 0.001),
			"target_pos": [snappedf(tp.x, 0.001), snappedf(tp.y, 0.001), snappedf(tp.z, 0.001)],
			"burst_left": int(rec.get("burst_left", 0)),
			"shot_t": snappedf(float(rec.get("shot_t", 0.0)), 0.001),
			"crouch": snappedf(float(rec.get("crouch", 0.0)), 0.001),
			"aim": bool(rec.get("aim", false)),
			"patrol_speed": snappedf(float(rec.get("patrol_speed", 0.0)), 0.001),
			"route_i": int(rec.get("route_i", 0)), "route_dir": int(rec.get("route_dir", 1)),
			"combatant": bool(rec.get("combatant", true)), "rear_safe": bool(rec.get("rear_safe", false)),
			"down_t": snappedf(float(rec.get("down_t", 0.0)), 0.001), "vis_t": snappedf(float(rec.get("vis_t", 0.0)), 0.001),
			"dead": bool(rec.get("dead", false)),
			"post_kind": str(rec.get("post_kind", "trench")),
			"garrison": bool(rec.get("garrison", false)),
			"health": snappedf(float(rec.get("health", 0.0)), 0.1),
			"awareness_t": snappedf(float(rec.get("awareness_t", 0.0)), 0.001),
			"aim_t": snappedf(float(rec.get("aim_t", 0.0)), 0.001),
			"shots_at_player": int(rec.get("shots_at_player", 0)),
			"suppressed_t": snappedf(float(rec.get("suppressed_t", 0.0)), 0.001),
			"lost_player_t": snappedf(float(rec.get("lost_player_t", 0.0)), 0.001),
			"fire_cd": snappedf(float(rec.get("fire_cd", 0.0)), 0.001),
			"lod": int(rec.get("lod", 2)),
			"applied_speed": snappedf(float(rec.get("applied_speed", 0.0)), 0.001),
			"applied_crouch": snappedf(float(rec.get("applied_crouch", 0.0)), 0.001),
			"applied_aim": bool(rec.get("applied_aim", false)),
			"applied_yaw": snappedf(float(rec.get("applied_yaw", 0.0)), 0.01),
		})
	return {
		"rng_state": _rng.state, "rng_seed": _rng.seed,
		"shots_friend": shots_friend, "shots_enemy": shots_enemy, "shots_distant": shots_distant,
		"shells_fired": shells_fired, "flares_fired": flares_fired, "down_events": down_events,
		"tracer_spawns_total": tracer_spawns_total, "flash_spawns_total": flash_spawns_total,
		"garrison_shots_at_player": garrison_shots_at_player, "garrison_hits": garrison_hits,
		"garrison_near_misses": garrison_near_misses, "garrison_kills": garrison_kills,
		"garrison_suppressed_events": garrison_suppressed_events, "garrison_next_id": _garrison_next_id,
		"tracer_cursor": _tracer_cursor, "flash_cursor": _flash_cursor,
		"distant_tracer_t": _distant_tracer_t, "distant_shell_t": _distant_shell_t, "distant_flare_t": _distant_flare_t,
		"down_t": _down_t, "audio_gate": _audio_gate,
		"actors": actors,
	}


func restore_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	_rng.state = int(snap.get("rng_state", _rng.state))
	shots_friend = int(snap.get("shots_friend", shots_friend))
	shots_enemy = int(snap.get("shots_enemy", shots_enemy))
	shots_distant = int(snap.get("shots_distant", shots_distant))
	shells_fired = int(snap.get("shells_fired", shells_fired))
	flares_fired = int(snap.get("flares_fired", flares_fired))
	down_events = int(snap.get("down_events", down_events))
	tracer_spawns_total = int(snap.get("tracer_spawns_total", tracer_spawns_total))
	flash_spawns_total = int(snap.get("flash_spawns_total", flash_spawns_total))
	garrison_shots_at_player = int(snap.get("garrison_shots_at_player", garrison_shots_at_player))
	garrison_hits = int(snap.get("garrison_hits", garrison_hits))
	garrison_near_misses = int(snap.get("garrison_near_misses", garrison_near_misses))
	garrison_kills = int(snap.get("garrison_kills", garrison_kills))
	garrison_suppressed_events = int(snap.get("garrison_suppressed_events", garrison_suppressed_events))
	_garrison_next_id = int(snap.get("garrison_next_id", _garrison_next_id))
	_tracer_cursor = int(snap.get("tracer_cursor", _tracer_cursor))
	_flash_cursor = int(snap.get("flash_cursor", _flash_cursor))
	_distant_tracer_t = float(snap.get("distant_tracer_t", _distant_tracer_t))
	_distant_shell_t = float(snap.get("distant_shell_t", _distant_shell_t))
	_distant_flare_t = float(snap.get("distant_flare_t", _distant_flare_t))
	_down_t = float(snap.get("down_t", _down_t))
	_audio_gate = float(snap.get("audio_gate", _audio_gate))
	for e in _tracers:
		(e["node"] as MeshInstance3D).visible = false
		e["active"] = false
		e["t"] = 0.0
	for e in _flashes:
		(e["node"] as MeshInstance3D).visible = false
		if e.has("light"):
			(e["light"] as OmniLight3D).visible = false
		e["active"] = false
		e["t"] = 0.0
	var arr: Array = snap.get("actors", []) as Array
	for i in range(mini(arr.size(), _actors.size())):
		var rec: Dictionary = _actors[i] as Dictionary
		var s: Dictionary = arr[i] as Dictionary
		var p := s.get("pos", [0,0,0]) as Array
		var h := s.get("home", [0,0,0]) as Array
		var tp := s.get("target_pos", [0,0,0]) as Array
		var pos := Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size()>=3 else rec.get("pos", Vector3.ZERO) as Vector3
		rec["pos"] = pos
		rec["home"] = Vector3(float(h[0]), float(h[1]), float(h[2])) if h.size()>=3 else rec.get("home", pos)
		rec["target_pos"] = Vector3(float(tp[0]), float(tp[1]), float(tp[2])) if tp.size()>=3 else rec.get("target_pos", pos)
		rec["yaw"] = float(s.get("yaw", rec.get("yaw", 0.0)))
		rec["base_yaw"] = float(s.get("base_yaw", rec.get("base_yaw", 0.0)))
		rec["state"] = str(s.get("state", rec.get("state", "engage")))
		rec["state_t"] = float(s.get("state_t", rec.get("state_t", 0.0)))
		rec["burst_left"] = int(s.get("burst_left", rec.get("burst_left", 0)))
		rec["shot_t"] = float(s.get("shot_t", rec.get("shot_t", 0.0)))
		rec["crouch"] = float(s.get("crouch", rec.get("crouch", 0.0)))
		rec["aim"] = bool(s.get("aim", rec.get("aim", false)))
		rec["route_i"] = int(s.get("route_i", rec.get("route_i", 0)))
		rec["route_dir"] = int(s.get("route_dir", rec.get("route_dir", 1)))
		rec["down_t"] = float(s.get("down_t", rec.get("down_t", 0.0)))
		rec["vis_t"] = float(s.get("vis_t", rec.get("vis_t", 0.0)))
		rec["dead"] = bool(s.get("dead", rec.get("dead", false)))
		rec["health"] = float(s.get("health", rec.get("health", 0.0)))
		rec["awareness_t"] = float(s.get("awareness_t", rec.get("awareness_t", 0.0)))
		rec["aim_t"] = float(s.get("aim_t", rec.get("aim_t", 0.0)))
		rec["shots_at_player"] = int(s.get("shots_at_player", rec.get("shots_at_player", 0)))
		rec["suppressed_t"] = float(s.get("suppressed_t", rec.get("suppressed_t", 0.0)))
		rec["lost_player_t"] = float(s.get("lost_player_t", rec.get("lost_player_t", 0.0)))
		rec["fire_cd"] = float(s.get("fire_cd", rec.get("fire_cd", 0.0)))
		rec["applied_speed"] = float(s.get("applied_speed", rec.get("applied_speed", 0.0)))
		rec["applied_crouch"] = float(s.get("applied_crouch", rec.get("applied_crouch", 0.0)))
		rec["applied_aim"] = bool(s.get("applied_aim", rec.get("applied_aim", false)))
		rec["applied_yaw"] = float(s.get("applied_yaw", rec.get("applied_yaw", 0.0)))
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor):
			actor.position = pos
			actor.rotation.y = deg_to_rad(float(rec["yaw"]) + 180.0)
			actor.visible = not bool(rec.get("dead", false))
			actor.call("set_facing_yaw", float(rec["yaw"]))
			actor.call("set_state", float(rec.get("applied_speed", 0.0)), float(rec.get("applied_crouch", 0.0)), bool(rec.get("applied_aim", false)))


func get_state() -> Dictionary:
	var by_side: Dictionary = {}
	var states: Dictionary = {}
	var roles: Dictionary = {}
	var visible_count: int = 0
	var dead_count: int = 0
	var rear_safe_count: int = 0
	var combatant_count: int = 0
	var lod_counts: Dictionary = {}
	for rec_v in _actors:
		var rec: Dictionary = rec_v as Dictionary
		var side_key: String = str(rec["side"])
		by_side[side_key] = int(by_side.get(side_key, 0)) + 1
		var st: String = "down" if bool(rec["dead"]) else str(rec["state"])
		states[st] = int(states.get(st, 0)) + 1
		var role_key: String = str(rec.get("role", "skirmisher"))
		roles[role_key] = int(roles.get(role_key, 0)) + 1
		if bool(rec.get("rear_safe", false)):
			rear_safe_count += 1
		if bool(rec.get("combatant", true)):
			combatant_count += 1
		var lod_key: int = int(rec.get("lod", 2))
		lod_counts[lod_key] = int(lod_counts.get(lod_key, 0)) + 1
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
		"front_friendly_actors": FRONT_FRIENDLY_ACTORS,
		"enemy_actors": ENEMY_ACTORS,
		"garrison_actors": ENEMY_ACTORS,
		"enemy_trench_garrison_actors": ENEMY_TRENCH_ACTORS,
		"enemy_ridge_outpost_actors": ENEMY_RIDGE_ACTORS,
		"rear_friendly_actors": REAR_FRIENDLY_ACTORS,
		"nml_enemy_actors": NML_ENEMY_ACTORS,
		"rear_safe_actors": rear_safe_count,
		"combatant_actors": combatant_count,
		"roles": roles,
		"lod_counts": lod_counts,
		"visible_actors": visible_count,
		"downed_actors": dead_count,
		"shots_friend": shots_friend,
		"shots_enemy": shots_enemy,
		"shots_distant": shots_distant,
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
		"garrison_shots_at_player": garrison_shots_at_player,
		"garrison_hits": garrison_hits,
		"garrison_near_misses": garrison_near_misses,
		"garrison_kills": garrison_kills,
		"garrison_suppressed_events": garrison_suppressed_events,
		"damage_to_player": true,
		"friendly_ambient_damage_to_player": false,
		"enemy_garrison_damage_to_player": true,
		"enemy_garrison_killable": true,
		"enemy_garrison_uses_shared_shot_boundary": true,
		"enemy_garrison_duck_after_shot": true,
		"enemy_garrison_relocates": true,
		"enemy_garrison_suppressible": true,
		"counts_as_mission_enemy": false,
		"affects_objectives": false,
		"affects_wave_or_probe_counts": false,
		"tracer_pool": TRACER_POOL,
		"flash_pool": FLASH_POOL,
		"ok": _actors.size() == FRIENDLY_ACTORS + ENEMY_ACTORS,
	}
