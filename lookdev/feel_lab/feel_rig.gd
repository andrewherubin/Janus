extends RefCounted

## First-person SMLE / Gewehr 98 feel rig for the isolated Rifle Feel Lab.
## Runtime-loads the LOD0 weapon GLB + external PBR textures, dedicated FP arms
## and grip_poses.json, drives weapon parts from the pure action timeline,
## solves oriented two-bone arm IK to weapon-local grip frames every frame and
## hosts deterministic visual FX hooks (muzzle flash, smoke, casing, G98 clip).

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const PoserScript = preload("res://lookdev/integrated_bay/soldier_poser.gd")

const WEAPON_DIR := "res://game/assets/ww1/weapons/"
const CHAR_DIR := "res://game/assets/ww1/characters/"
const TRIGGER_PULL_DEG := 16.0
const G98_CLIP_LOCAL := Vector3(0.0, 0.040, -0.082)
const G98_CLIP_STRIP_SIZE := Vector3(0.056, 0.004, 0.012)
const G98_CLIP_ROUND_COUNT := 5
const G98_CLIP_ROUND_SPACING := 0.0092
const G98_CLIP_ROUND_HEIGHT := 0.034
const CASING_POOL_SIZE := 6
const CASING_LIFETIME_S := 0.9
const FLASH_LIFETIME_S := 0.055
const SMOKE_LIFETIME_S := 0.42

const KICK_PITCH_IMPULSE := 128.0
const KICK_YAW_IMPULSE := 52.0
const KICK_ROLL_IMPULSE := 38.0
const KICK_Z_IMPULSE := 0.85
const KICK_PITCH_STIFF := 150.0
const KICK_PITCH_DAMP := 22.0
const KICK_Z_STIFF := 150.0
const KICK_Z_DAMP := 22.0
const SWAY_STIFF := 95.0
const SWAY_DAMP := 21.0
const SWAY_MAX_YAW_DEG := 1.8
const SWAY_MAX_PITCH_DEG := 1.2
const SWAY_ADS_SCALE := 0.12
const LANDING_WEAPON_STIFF := 120.0
const LANDING_WEAPON_DAMP := 20.0

var viewmodel_root: Node3D
var weapon_root: Node3D
var weapon_scene: Node3D
var arms_root: Node3D
var skeleton: Skeleton3D
var poser: RefCounted
var timeline: RefCounted
var weapon_id: String = ""
var faction: String = ""
var grip_doc: Dictionary = {}

var bolt_node: Node3D
var trigger_node: Node3D
var magazine_node: Node3D
var rear_sight_node: Node3D
var sling_node: Node3D
var sockets: Dictionary = {}
var rest: Dictionary = {}

var hip_xf: Transform3D
var ads_xf: Transform3D
var sprint_xf: Transform3D
var reload_xf: Transform3D
var hand_local: Dictionary = {}

var arms_model_xf: Transform3D
var _current_arms_xf: Transform3D = Transform3D.IDENTITY
var _grip_local: Vector3 = Vector3.ZERO

var clip_root: Node3D
var clip_round_nodes: Array[Node3D] = []
var clip_strip_mesh: MeshInstance3D

var flash_root: Node3D
var flash_core: MeshInstance3D
var flash_light: OmniLight3D
var smoke_root: Node3D
var smoke_mesh: MeshInstance3D
var smoke_mat: StandardMaterial3D
var flash_mat: StandardMaterial3D

var casing_pool: Array[MeshInstance3D] = []
var casing_state: Array[Dictionary] = []

var _flash_t: float = 0.0
var _smoke_t: float = 0.0
var _kick_pitch: float = 0.0
var _kick_pitch_vel: float = 0.0
var _kick_yaw: float = 0.0
var _kick_yaw_vel: float = 0.0
var _kick_roll: float = 0.0
var _kick_roll_vel: float = 0.0
var _kick_z: float = 0.0
var _kick_z_vel: float = 0.0
var _sway_yaw: float = 0.0
var _sway_yaw_vel: float = 0.0
var _sway_pitch: float = 0.0
var _sway_pitch_vel: float = 0.0
var _land_y: float = 0.0
var _land_y_vel: float = 0.0
var _land_pitch: float = 0.0
var _land_pitch_vel: float = 0.0
var _prev_look_yaw: float = 0.0
var _prev_look_pitch: float = 0.0
var _have_prev_look: bool = false
var _shot_index: int = 0
var _casings_spawned: int = 0
var _flash_count: int = 0
var _smoke_count: int = 0

var _ik_err_r: float = 0.0
var _ik_err_l: float = 0.0
var _ik_err_peak: float = 0.0
var _last_weapon_xf: Transform3D = Transform3D.IDENTITY
var _last_viewmodel_xf: Transform3D = Transform3D.IDENTITY
var _last_snapshot: Dictionary = {}
var _part_rest_bolt: Transform3D = Transform3D.IDENTITY
var _part_rest_trigger: Transform3D = Transform3D.IDENTITY
var _part_rest_magazine: Transform3D = Transform3D.IDENTITY


func setup(p_viewmodel_root: Node3D, p_weapon_id: String, p_faction: String, p_grip_doc: Dictionary) -> bool:
	viewmodel_root = p_viewmodel_root
	weapon_id = p_weapon_id
	faction = p_faction
	grip_doc = p_grip_doc
	arms_model_xf = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, -1.60, -0.14))
	var wpath: String = WEAPON_DIR + weapon_id + "/" + weapon_id + "_lod0.glb"
	weapon_scene = _load_glb(wpath)
	if weapon_scene == null:
		return false
	weapon_root = Node3D.new()
	weapon_root.name = "WeaponRoot"
	viewmodel_root.add_child(weapon_root)
	weapon_root.add_child(weapon_scene)
	bolt_node = _find_mesh_node(weapon_scene, "Bolt")
	trigger_node = _find_mesh_node(weapon_scene, "Trigger")
	magazine_node = _find_mesh_node(weapon_scene, "Magazine")
	rear_sight_node = _find_mesh_node(weapon_scene, "RearSight")
	sling_node = _find_mesh_node(weapon_scene, "Sling")
	if sling_node != null:
		sling_node.visible = false
	for sock_name in [
		"muzzle", "ejection", "right_hand_grip", "left_hand_grip", "sight_rear", "sight_front",
		"bolt_handle", "magazine_well", "sling_front", "sling_rear",
	]:
		var sn: Node = weapon_scene.find_child(sock_name, true, false)
		if sn is Node3D:
			var xf: Transform3D = _local_xf(sn as Node3D, weapon_root)
			sockets[sock_name] = {"xf": xf, "pos": xf.origin}
	if socket_pos("sight_rear") == Vector3.ZERO or socket_pos("sight_front") == Vector3.ZERO:
		push_error("weapon %s missing sight sockets" % weapon_id)
		return false
	if bolt_node != null:
		rest["Bolt"] = bolt_node.transform
		_part_rest_bolt = bolt_node.transform
	if trigger_node != null:
		rest["Trigger"] = trigger_node.transform
		_part_rest_trigger = trigger_node.transform
	if magazine_node != null:
		rest["Magazine"] = magazine_node.transform
		_part_rest_magazine = magazine_node.transform
	if rear_sight_node != null:
		rest["RearSight"] = rear_sight_node.transform
	_build_poses()
	hand_local = _hand_grip_offsets(true)
	_build_clip_prop()
	_build_fx()
	_build_casings()
	if not _setup_arms():
		return false
	set_timeline(TimelineScript.new(weapon_id))
	return true


func _load_glb(res_path: String) -> Node3D:
	var abs_path: String = ProjectSettings.globalize_path(res_path) if res_path.begins_with("res://") else res_path
	var doc: GLTFDocument = GLTFDocument.new()
	var st: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(abs_path, st)
	if err != OK:
		push_error("GLB load failed %s err=%d" % [res_path, err])
		return null
	var scene: Node = doc.generate_scene(st)
	return scene as Node3D


func _find_mesh_node(root_node: Node, node_name: String) -> Node3D:
	var n: Node = root_node.find_child(node_name, true, false)
	if n is Node3D:
		return n as Node3D
	return null


func _local_xf(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func socket_pos(sock_name: String) -> Vector3:
	if sockets.has(sock_name):
		return (sockets[sock_name] as Dictionary)["pos"] as Vector3
	return Vector3.ZERO


func _weapon_data() -> Dictionary:
	if weapon_id == "smle_no1_mk3":
		return {
			"grip_r": Vector3(0.0, -0.026, 0.060),
			"support": Vector3(0.0, -0.030, -0.165),
			"butt": Vector3(0.0, -0.070, 0.352),
			"grip_contact": Vector3(0.017, -0.037, 0.070),
			"fore_contact": Vector3(-0.004, -0.039, -0.205),
		}
	return {
		"grip_r": Vector3(0.0, -0.028, 0.052),
		"support": Vector3(0.0, -0.032, -0.175),
		"butt": Vector3(0.0, -0.074, 0.352),
		"grip_contact": Vector3(0.016, -0.038, 0.064),
		"fore_contact": Vector3(-0.004, -0.039, -0.215),
	}


func _hand_grip_offsets(fp_support: bool) -> Dictionary:
	var wd: Dictionary = _weapon_data()
	var nr: Vector3 = Vector3(-0.88, 0.42, 0.10).normalized()
	var fr: Vector3 = Vector3(-0.33, 0.12, -0.94).normalized()
	fr = (fr - nr * fr.dot(nr)).normalized()
	var nl: Vector3 = Vector3(0.18, 0.96, 0.20).normalized()
	var fl: Vector3 = Vector3(0.22, 0.10, -0.97).normalized()
	fl = (fl - nl * fl.dot(nl)).normalized()
	var palm_y: float = 0.055
	var palm_z: float = 0.014
	var grip_contact: Vector3 = wd["grip_contact"] as Vector3
	var fore_contact: Vector3 = wd["fore_contact"] as Vector3
	if fp_support:
		fore_contact = Vector3(-0.004, -0.038, -0.235)
	var wrist_r_local: Vector3 = grip_contact - fr * palm_y - nr * palm_z
	var wrist_l_local: Vector3 = fore_contact - fl * palm_y - nl * palm_z
	return {
		"wrist_r": wrist_r_local, "finger_r": fr, "palm_r": nr,
		"wrist_l": wrist_l_local, "finger_l": fl, "palm_l": nl,
	}


func _build_poses() -> void:
	_grip_local = socket_pos("right_hand_grip")
	var hip_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(2.0), deg_to_rad(8.5), deg_to_rad(-8.5)))
	var hip_origin: Vector3 = Vector3(0.152, -0.132, -0.242) - hip_basis * _grip_local
	hip_xf = Transform3D(hip_basis, hip_origin)
	var rear: Vector3 = socket_pos("sight_rear")
	var ads_origin: Vector3 = Vector3(0.0, 0.0, -TimelineScript.ADS_EYE_RELIEF_M) - rear
	ads_xf = Transform3D(Basis.IDENTITY, ads_origin)
	var sprint_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-20.0), deg_to_rad(30.0), deg_to_rad(18.0)))
	var sprint_anchor: Vector3 = Vector3(0.14, -0.155, -0.245)
	sprint_xf = Transform3D(sprint_basis, sprint_anchor - sprint_basis * _grip_local)
	if weapon_id == "gewehr_98":
		var g98_reload_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(15.0), deg_to_rad(10.0), deg_to_rad(32.0)))
		var g98_reload_anchor: Vector3 = Vector3(0.15, -0.155, -0.255)
		reload_xf = Transform3D(g98_reload_basis, g98_reload_anchor - g98_reload_basis * _grip_local)
	else:
		var reload_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-6.0), deg_to_rad(16.0), deg_to_rad(-58.0)))
		var reload_anchor: Vector3 = Vector3(0.12, -0.085, -0.235)
		reload_xf = Transform3D(reload_basis, reload_anchor - reload_basis * _grip_local)


func _setup_arms() -> bool:
	var apath: String = CHAR_DIR + faction + "/" + faction + "_rifleman_fp_arms.glb"
	arms_root = _load_glb(apath)
	if arms_root == null:
		return false
	arms_root.transform = arms_model_xf
	_current_arms_xf = arms_model_xf
	viewmodel_root.add_child(arms_root)
	skeleton = _find_skeleton(arms_root)
	if skeleton == null:
		push_error("FP arms missing skeleton: %s" % apath)
		return false
	poser = PoserScript.new()
	poser.verbose = false
	poser.tag = "FEEL_" + weapon_id
	poser.setup(skeleton)
	return true


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _build_clip_prop() -> void:
	if weapon_id != "gewehr_98":
		return
	clip_root = Node3D.new()
	clip_root.name = "G98StripperClip"
	clip_root.position = G98_CLIP_LOCAL
	clip_root.visible = false
	weapon_root.add_child(clip_root)
	var steel: StandardMaterial3D = StandardMaterial3D.new()
	steel.albedo_color = Color(0.42, 0.44, 0.46)
	steel.metallic = 0.85
	steel.roughness = 0.38
	var brass: StandardMaterial3D = StandardMaterial3D.new()
	brass.albedo_color = Color(0.64, 0.48, 0.22)
	brass.metallic = 0.88
	brass.roughness = 0.32
	var strip_mesh: BoxMesh = BoxMesh.new()
	strip_mesh.size = G98_CLIP_STRIP_SIZE
	clip_strip_mesh = MeshInstance3D.new()
	clip_strip_mesh.name = "ClipStrip"
	clip_strip_mesh.mesh = strip_mesh
	clip_strip_mesh.material_override = steel
	clip_root.add_child(clip_strip_mesh)
	var round_mesh: CylinderMesh = CylinderMesh.new()
	round_mesh.top_radius = 0.0042
	round_mesh.bottom_radius = 0.0042
	round_mesh.height = G98_CLIP_ROUND_HEIGHT
	round_mesh.radial_segments = 8
	round_mesh.rings = 1
	for i in range(G98_CLIP_ROUND_COUNT):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "ClipRound_%d" % i
		mi.mesh = round_mesh
		mi.material_override = brass
		mi.position = Vector3((float(i) - 2.0) * G98_CLIP_ROUND_SPACING, -G98_CLIP_ROUND_HEIGHT * 0.5, 0.0)
		clip_root.add_child(mi)
		clip_round_nodes.append(mi)


func _build_fx() -> void:
	flash_root = Node3D.new()
	flash_root.name = "MuzzleFlash"
	flash_root.position = socket_pos("muzzle")
	weapon_root.add_child(flash_root)
	flash_mat = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.78, 0.35)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.62, 0.20)
	flash_mat.emission_energy_multiplier = 4.2
	flash_mat.disable_receive_shadows = true
	var flash_mesh: SphereMesh = SphereMesh.new()
	flash_mesh.radius = 0.060
	flash_mesh.height = 0.22
	flash_mesh.radial_segments = 12
	flash_mesh.rings = 6
	flash_core = MeshInstance3D.new()
	flash_core.name = "FlashCore"
	flash_core.mesh = flash_mesh
	flash_core.material_override = flash_mat
	flash_core.position = Vector3(0.0, 0.0, -0.075)
	flash_core.scale = Vector3(0.8, 0.8, 2.0)
	flash_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_root.add_child(flash_core)
	flash_light = OmniLight3D.new()
	flash_light.name = "MuzzleLight"
	flash_light.light_color = Color(1.0, 0.72, 0.38)
	flash_light.light_energy = 2.4
	flash_light.omni_range = 3.0
	flash_light.shadow_enabled = false
	flash_light.position = Vector3(0.0, 0.0, -0.08)
	flash_root.add_child(flash_light)
	flash_root.visible = false

	smoke_root = Node3D.new()
	smoke_root.name = "MuzzleSmoke"
	smoke_root.position = socket_pos("muzzle") + Vector3(0.0, 0.0, -0.08)
	weapon_root.add_child(smoke_root)
	smoke_mat = StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.albedo_color = Color(0.62, 0.62, 0.60, 0.30)
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var smoke_geo: SphereMesh = SphereMesh.new()
	smoke_geo.radius = 0.075
	smoke_geo.height = 0.15
	smoke_geo.radial_segments = 8
	smoke_geo.rings = 4
	smoke_mesh = MeshInstance3D.new()
	smoke_mesh.name = "SmokeMesh"
	smoke_mesh.mesh = smoke_geo
	smoke_mesh.material_override = smoke_mat
	smoke_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke_root.add_child(smoke_mesh)
	smoke_root.visible = false


func _build_casings() -> void:
	var brass: StandardMaterial3D = StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.54, 0.22)
	brass.metallic = 0.90
	brass.roughness = 0.30
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.0062
	mesh.bottom_radius = 0.0066
	mesh.height = 0.058
	mesh.radial_segments = 8
	mesh.rings = 1
	for i in range(CASING_POOL_SIZE):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Casing_%d" % i
		mi.mesh = mesh
		mi.material_override = brass
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		viewmodel_root.add_child(mi)
		casing_pool.append(mi)
		casing_state.append({"active": false, "t": 0.0, "vel": Vector3.ZERO, "spin": Vector3.ZERO})


func set_timeline(tl: RefCounted) -> void:
	timeline = tl
	reset_visual_state()


func reset_visual_state() -> void:
	_flash_t = 0.0
	_smoke_t = 0.0
	_kick_pitch = 0.0
	_kick_pitch_vel = 0.0
	_kick_yaw = 0.0
	_kick_yaw_vel = 0.0
	_kick_roll = 0.0
	_kick_roll_vel = 0.0
	_kick_z = 0.0
	_kick_z_vel = 0.0
	_sway_yaw = 0.0
	_sway_yaw_vel = 0.0
	_sway_pitch = 0.0
	_sway_pitch_vel = 0.0
	_land_y = 0.0
	_land_y_vel = 0.0
	_land_pitch = 0.0
	_land_pitch_vel = 0.0
	_have_prev_look = false
	_shot_index = 0
	_casings_spawned = 0
	_flash_count = 0
	_smoke_count = 0
	_ik_err_r = 0.0
	_ik_err_l = 0.0
	if flash_root != null:
		flash_root.visible = false
	if smoke_root != null:
		smoke_root.visible = false
	if clip_root != null:
		clip_root.visible = false
		clip_root.position = G98_CLIP_LOCAL
		clip_root.rotation_degrees = Vector3.ZERO
	for state in casing_state:
		(state as Dictionary)["active"] = false
	for mi in casing_pool:
		mi.visible = false
	if bolt_node != null:
		bolt_node.transform = _part_rest_bolt
	if trigger_node != null:
		trigger_node.transform = _part_rest_trigger
	if magazine_node != null:
		magazine_node.transform = _part_rest_magazine
	if weapon_root != null:
		weapon_root.transform = hip_xf
	if arms_root != null:
		_current_arms_xf = arms_model_xf
		arms_root.transform = arms_model_xf
	if viewmodel_root != null:
		viewmodel_root.transform = Transform3D.IDENTITY


func trigger_landing(impact_speed: float) -> void:
	var dip: float = MovementRules.landing_dip_impulse(impact_speed)
	_land_y = dip * 0.75
	_land_y_vel = 0.0
	_land_pitch = -absf(dip) * 42.0
	_land_pitch_vel = 0.0


func _smooth01(v: float) -> float:
	var x: float = clampf(v, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _blend_xf(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var qa: Quaternion = a.basis.get_rotation_quaternion()
	var qb: Quaternion = b.basis.get_rotation_quaternion()
	var q: Quaternion = qa.slerp(qb, t)
	var pos: Vector3 = a.origin.lerp(b.origin, t)
	return Transform3D(Basis(q), pos)


func _weapon_pose_for(snapshot: Dictionary) -> Transform3D:
	var aim: float = clampf(float(snapshot.get("aim_blend", 0.0)), 0.0, 1.0)
	var sprint: float = clampf(float(snapshot.get("sprint_blend", 0.0)), 0.0, 1.0)
	var reload_pose: float = clampf(float(snapshot.get("reload_pose", 0.0)), 0.0, 1.0)
	var pose: Transform3D = hip_xf
	if sprint > 0.0001:
		pose = _blend_xf(hip_xf, sprint_xf, _smooth01(sprint))
	elif aim > 0.0001:
		pose = _blend_xf(hip_xf, ads_xf, _smooth01(aim))
	if reload_pose > 0.0001:
		pose = _blend_xf(pose, reload_xf, _smooth01(reload_pose))
	var state_name: String = str(snapshot.get("state", "hip"))
	if state_name == "bayonet":
		var p: float = float(snapshot.get("action_progress", 0.0))
		var lunge: float = sin(PI * clampf(p, 0.0, 1.0))
		pose.origin += Vector3(-0.045, -0.02, -0.16) * lunge
	elif state_name == "grenade":
		var p2: float = float(snapshot.get("action_progress", 0.0))
		var dip: float = sin(PI * clampf(p2, 0.0, 1.0))
		pose.origin += Vector3(-0.035, -0.075, 0.025) * dip
	return pose


func _apply_part_animation(snapshot: Dictionary) -> void:
	if sling_node != null:
		sling_node.visible = false
	var lift: float = float(snapshot.get("bolt_lift_deg", 0.0))
	var travel: float = float(snapshot.get("bolt_travel_m", 0.0))
	if bolt_node != null:
		var bolt_basis: Basis = _part_rest_bolt.basis * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(lift))
		var bolt_pos: Vector3 = _part_rest_bolt.origin + Vector3(0.0, 0.0, travel)
		bolt_node.transform = Transform3D(bolt_basis, bolt_pos)
	if trigger_node != null:
		var pull: float = clampf(float(snapshot.get("trigger_pull", 0.0)), 0.0, 1.0)
		var trig_basis: Basis = _part_rest_trigger.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-TRIGGER_PULL_DEG * pull))
		trigger_node.transform = Transform3D(trig_basis, _part_rest_trigger.origin)
	if magazine_node != null and weapon_id == "smle_no1_mk3":
		var mag_drop: float = float(snapshot.get("mag_drop_m", 0.0))
		magazine_node.transform = Transform3D(_part_rest_magazine.basis, _part_rest_magazine.origin + Vector3(0.0, -mag_drop, 0.0))
	if clip_root != null:
		var clip_visible: bool = bool(snapshot.get("clip_visible", false))
		clip_root.visible = clip_visible
		if clip_visible:
			var stage: String = str(snapshot.get("clip_stage", ""))
			var prog: float = clampf(float(snapshot.get("clip_progress", 0.0)), 0.0, 1.0)
			var pos: Vector3 = G98_CLIP_LOCAL
			var rot: Vector3 = Vector3.ZERO
			match stage:
				"clip_guide":
					pos += Vector3(0.0, 0.075 * (1.0 - _smooth01(prog)), -0.022 * (1.0 - _smooth01(prog)))
					rot = Vector3(deg_to_rad(-18.0) * (1.0 - _smooth01(prog)), 0.0, 0.0)
				"clip_insert":
					pos += Vector3(0.0, -0.006 * _smooth01(prog), 0.0)
				"round_push":
					pos += Vector3(0.0, -0.008 - 0.004 * _smooth01(prog), 0.0)
				"clip_eject":
					pos += Vector3(0.0, 0.10 * _smooth01(prog) + 0.012, 0.05 * _smooth01(prog))
					rot = Vector3(deg_to_rad(-42.0) * _smooth01(prog), deg_to_rad(18.0) * _smooth01(prog), 0.0)
			clip_root.position = pos
			clip_root.rotation_degrees = rot
			var pushed: int = int(snapshot.get("clip_rounds_pushed", 0))
			if stage == "round_push":
				var pushed_frac: float = clampf(prog * float(G98_CLIP_ROUND_COUNT), 0.0, float(G98_CLIP_ROUND_COUNT))
				pushed = int(floor(pushed_frac + 0.0001))
				for i in range(clip_round_nodes.size()):
					var local_push: float = clampf(pushed_frac - float(i), 0.0, 1.0)
					var rn: Node3D = clip_round_nodes[i]
					rn.position.y = -G98_CLIP_ROUND_HEIGHT * 0.5 - 0.026 * local_push
					rn.visible = local_push < 0.98
			elif stage == "clip_eject":
				for rn in clip_round_nodes:
					rn.visible = false
			else:
				for i in range(clip_round_nodes.size()):
					var rn2: Node3D = clip_round_nodes[i]
					rn2.position.y = -G98_CLIP_ROUND_HEIGHT * 0.5
					rn2.visible = true
			if pushed < 0:
				pushed = 0


func _update_arms_ik(weapon_xf: Transform3D) -> void:
	if poser == null:
		return
	var wr_vm: Vector3 = weapon_xf * (hand_local["wrist_r"] as Vector3)
	var wl_vm: Vector3 = weapon_xf * (hand_local["wrist_l"] as Vector3)
	var fr_vm: Vector3 = (weapon_xf.basis * (hand_local["finger_r"] as Vector3)).normalized()
	var nr_vm: Vector3 = (weapon_xf.basis * (hand_local["palm_r"] as Vector3)).normalized()
	var fl_vm: Vector3 = (weapon_xf.basis * (hand_local["finger_l"] as Vector3)).normalized()
	var nl_vm: Vector3 = (weapon_xf.basis * (hand_local["palm_l"] as Vector3)).normalized()
	var inv_model: Transform3D = _current_arms_xf.affine_inverse()
	var inv_basis: Basis = _current_arms_xf.basis.inverse()
	var wr_m: Vector3 = inv_model * wr_vm
	var wl_m: Vector3 = inv_model * wl_vm
	var fr_m: Vector3 = (inv_basis * fr_vm).normalized()
	var nr_m: Vector3 = (inv_basis * nr_vm).normalized()
	var fl_m: Vector3 = (inv_basis * fl_vm).normalized()
	var nl_m: Vector3 = (inv_basis * nl_vm).normalized()
	poser.reset()
	poser.solve_fk()
	poser.ik_arm_oriented("r", wr_m, fr_m, nr_m, Vector3(-0.7, -0.6, -0.4))
	poser.ik_arm_oriented("l", wl_m, fl_m, nl_m, Vector3(0.6, -0.7, -0.3))
	poser.solve_fk()
	if not grip_doc.is_empty():
		poser.apply_grip_pose(grip_doc, "r", "rifle_right_grip")
		poser.apply_grip_pose(grip_doc, "l", "rifle_left_support")
		poser.solve_fk()
	poser.apply()
	if poser.has_method("bone_pos"):
		_ik_err_r = (poser.bone_pos("hand_r") as Vector3).distance_to(wr_m)
		_ik_err_l = (poser.bone_pos("hand_l") as Vector3).distance_to(wl_m)
		_ik_err_peak = maxf(_ik_err_peak, maxf(_ik_err_r, _ik_err_l))


func _zero_small(value: float, vel: float, val_eps: float, vel_eps: float) -> Vector2:
	if absf(value) < val_eps and absf(vel) < vel_eps:
		return Vector2(0.0, 0.0)
	return Vector2(value, vel)


func apply_snapshot(snapshot: Dictionary, delta: float, ctx: Dictionary) -> void:
	_last_snapshot = snapshot
	var dt: float = maxf(0.0, delta)
	var aim: float = clampf(float(snapshot.get("aim_blend", 0.0)), 0.0, 1.0)
	var sprint: float = clampf(float(snapshot.get("sprint_blend", 0.0)), 0.0, 1.0)
	var reload_pose: float = clampf(float(snapshot.get("reload_pose", 0.0)), 0.0, 1.0)
	var crouch: float = clampf(float(ctx.get("crouch_blend", 0.0)), 0.0, 1.0)
	var weapon_xf: Transform3D = _weapon_pose_for(snapshot)
	weapon_xf.origin += Vector3(-0.008 * crouch, -0.014 * crouch, 0.010 * crouch)
	weapon_xf = Transform3D(weapon_xf.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(1.5 * crouch)), weapon_xf.origin)
	weapon_xf.origin += Vector3(0.0, -0.006 * reload_pose, 0.0)
	_last_weapon_xf = weapon_xf
	if dt > 0.0:
		_kick_pitch_spring(dt)
		_kick_z_spring(dt)
		_kick_yaw_roll_spring(dt)
		_landing_spring(dt)
		_sway_update(dt, aim, ctx)
		_update_fx(dt)
	var look_yaw: float = float(ctx.get("look_yaw", 0.0))
	var look_pitch: float = float(ctx.get("look_pitch", 0.0))
	if not _have_prev_look and dt > 0.0:
		_prev_look_yaw = look_yaw
		_prev_look_pitch = look_pitch
		_have_prev_look = true
	var view_state: Dictionary = ctx.get("view_state", {}) as Dictionary
	var phase: float = float(view_state.get("phase", 0.0))
	var stride_amp: float = clampf(float(view_state.get("stride_amplitude", 0.0)), 0.0, 1.0)
	var idle_time: float = float(view_state.get("idle_time", 0.0))
	var active_amount: float = clampf(float(view_state.get("active_amount", 0.0)), 0.0, 1.0)
	var motion_scale: float = lerpf(1.0, 0.12, aim) * (1.0 - 0.35 * reload_pose)
	var bob_x: float = sin(phase + 0.5) * 0.007 * stride_amp * motion_scale
	var bob_y: float = sin(phase * 2.0 + 0.2) * 0.008 * stride_amp * motion_scale
	var bob_roll: float = sin(phase) * 0.55 * stride_amp * motion_scale
	var breath_scale: float = lerpf(1.0, 0.10, aim) * active_amount
	var breath_y: float = sin(idle_time * 1.3) * 0.0012 * breath_scale
	var breath_yaw: float = sin(idle_time * 0.7) * 0.02 * breath_scale
	var vm_pos: Vector3 = Vector3(bob_x, bob_y + breath_y + _land_y, _kick_z)
	var vm_deg: Vector3 = Vector3(
		_kick_pitch + _land_pitch,
		_kick_yaw + _sway_yaw + breath_yaw,
		_kick_roll + bob_roll + _sway_pitch
	)
	var vm_xf: Transform3D = Transform3D(Basis.from_euler(Vector3(deg_to_rad(vm_deg.x), deg_to_rad(vm_deg.y), deg_to_rad(vm_deg.z))), vm_pos)
	_last_viewmodel_xf = vm_xf
	viewmodel_root.transform = vm_xf
	weapon_root.transform = weapon_xf
	_current_arms_xf = arms_model_xf
	_current_arms_xf.origin += Vector3(0.015 * aim, 0.02 * aim, 0.07 * aim)
	if arms_root != null:
		arms_root.transform = _current_arms_xf
	_apply_part_animation(snapshot)
	_update_arms_ik(weapon_xf)
	_apply_fx_visuals()


func _kick_pitch_spring(dt: float) -> void:
	var r: Vector2 = ViewMotionRules.step_spring(_kick_pitch, _kick_pitch_vel, 0.0, KICK_PITCH_STIFF, KICK_PITCH_DAMP, dt)
	var z: Vector2 = _zero_small(r.x, r.y, 0.002, 0.02)
	_kick_pitch = z.x
	_kick_pitch_vel = z.y


func _kick_z_spring(dt: float) -> void:
	var r: Vector2 = ViewMotionRules.step_spring(_kick_z, _kick_z_vel, 0.0, KICK_Z_STIFF, KICK_Z_DAMP, dt)
	var z: Vector2 = _zero_small(r.x, r.y, 0.00005, 0.001)
	_kick_z = z.x
	_kick_z_vel = z.y


func _kick_yaw_roll_spring(dt: float) -> void:
	var ry: Vector2 = ViewMotionRules.step_spring(_kick_yaw, _kick_yaw_vel, 0.0, KICK_PITCH_STIFF, KICK_PITCH_DAMP, dt)
	var zy: Vector2 = _zero_small(ry.x, ry.y, 0.002, 0.02)
	_kick_yaw = zy.x
	_kick_yaw_vel = zy.y
	var rr: Vector2 = ViewMotionRules.step_spring(_kick_roll, _kick_roll_vel, 0.0, KICK_PITCH_STIFF, KICK_PITCH_DAMP, dt)
	var zr: Vector2 = _zero_small(rr.x, rr.y, 0.002, 0.02)
	_kick_roll = zr.x
	_kick_roll_vel = zr.y


func _landing_spring(dt: float) -> void:
	var ry: Vector2 = ViewMotionRules.step_spring(_land_y, _land_y_vel, 0.0, LANDING_WEAPON_STIFF, LANDING_WEAPON_DAMP, dt)
	var zy: Vector2 = _zero_small(ry.x, ry.y, 0.00005, 0.001)
	_land_y = zy.x
	_land_y_vel = zy.y
	var rp: Vector2 = ViewMotionRules.step_spring(_land_pitch, _land_pitch_vel, 0.0, LANDING_WEAPON_STIFF, LANDING_WEAPON_DAMP, dt)
	var zp: Vector2 = _zero_small(rp.x, rp.y, 0.002, 0.02)
	_land_pitch = zp.x
	_land_pitch_vel = zp.y


func _sway_update(dt: float, aim: float, ctx: Dictionary) -> void:
	var look_yaw: float = float(ctx.get("look_yaw", 0.0))
	var look_pitch: float = float(ctx.get("look_pitch", 0.0))
	var dyaw: float = 0.0
	var dpitch: float = 0.0
	if _have_prev_look:
		dyaw = wrapf(look_yaw - _prev_look_yaw, -PI, PI)
		dpitch = look_pitch - _prev_look_pitch
	_prev_look_yaw = look_yaw
	_prev_look_pitch = look_pitch
	_have_prev_look = true
	var scale: float = lerpf(1.0, SWAY_ADS_SCALE, aim)
	var target_yaw: float = clampf(-dyaw * 0.55, -deg_to_rad(SWAY_MAX_YAW_DEG), deg_to_rad(SWAY_MAX_YAW_DEG)) * scale
	var target_pitch: float = clampf(-dpitch * 0.45, -deg_to_rad(SWAY_MAX_PITCH_DEG), deg_to_rad(SWAY_MAX_PITCH_DEG)) * scale
	var ry: Vector2 = ViewMotionRules.step_spring(_sway_yaw, _sway_yaw_vel, target_yaw, SWAY_STIFF, SWAY_DAMP, dt)
	_sway_yaw = ry.x
	_sway_yaw_vel = ry.y
	var rp: Vector2 = ViewMotionRules.step_spring(_sway_pitch, _sway_pitch_vel, target_pitch, SWAY_STIFF, SWAY_DAMP, dt)
	_sway_pitch = rp.x
	_sway_pitch_vel = rp.y
	if absf(_sway_yaw) < 0.00002 and absf(_sway_yaw_vel) < 0.0002:
		_sway_yaw = 0.0
		_sway_yaw_vel = 0.0
	if absf(_sway_pitch) < 0.00002 and absf(_sway_pitch_vel) < 0.0002:
		_sway_pitch = 0.0
		_sway_pitch_vel = 0.0


func handle_events(events: Array, snapshot: Dictionary) -> void:
	for item in events:
		var ev: Dictionary = item as Dictionary
		var name: String = str(ev.get("event", ""))
		if name == "shot_fired":
			var aim: float = clampf(float(snapshot.get("aim_blend", 0.0)), 0.0, 1.0)
			var pattern: float = float(CombatBallistics.RECOIL_PATTERN[_shot_index % CombatBallistics.RECOIL_PATTERN.size()])
			var scale: float = lerpf(1.0, 0.78, aim)
			_kick_pitch_vel += KICK_PITCH_IMPULSE * scale
			_kick_z_vel += KICK_Z_IMPULSE * scale
			_kick_yaw_vel += KICK_YAW_IMPULSE * pattern * scale
			_kick_roll_vel += KICK_ROLL_IMPULSE * (0.4 + pattern) * scale
			_flash_t = FLASH_LIFETIME_S
			_smoke_t = SMOKE_LIFETIME_S
			_flash_count += 1
			_smoke_count += 1
			_shot_index += 1
		elif name == "casing_eject":
			_spawn_casing()
	_update_fx(0.0)
	_apply_fx_visuals()


func _spawn_casing() -> void:
	var slot: int = -1
	for i in range(casing_state.size()):
		if not bool((casing_state[i] as Dictionary)["active"]):
			slot = i
			break
	if slot < 0:
		slot = _casings_spawned % CASING_POOL_SIZE
	var eject_local: Vector3 = _last_weapon_xf * socket_pos("ejection")
	var basis: Basis = _last_weapon_xf.basis
	var right: Vector3 = basis.x.normalized()
	var up: Vector3 = basis.y.normalized()
	var fwd: Vector3 = -basis.z.normalized()
	var variant: float = float(_casings_spawned % 4) - 1.5
	var vel: Vector3 = right * (1.85 + 0.18 * variant) + up * (1.40 + 0.08 * variant) - fwd * 0.25
	var state: Dictionary = casing_state[slot] as Dictionary
	state["active"] = true
	state["t"] = 0.0
	state["vel"] = vel
	state["pos"] = eject_local
	state["spin"] = Vector3(deg_to_rad(620.0 + 45.0 * variant), deg_to_rad(320.0), deg_to_rad(210.0))
	var mi: MeshInstance3D = casing_pool[slot]
	mi.visible = true
	mi.position = eject_local
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_casings_spawned += 1


func _update_fx(dt: float) -> void:
	if dt <= 0.0:
		return
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - dt)
	if _smoke_t > 0.0:
		_smoke_t = maxf(0.0, _smoke_t - dt)
	for i in range(casing_state.size()):
		var state: Dictionary = casing_state[i] as Dictionary
		if not bool(state["active"]):
			continue
		var t: float = float(state["t"]) + dt
		var vel: Vector3 = state["vel"] as Vector3
		var pos: Vector3 = state["pos"] as Vector3
		vel.y -= 9.81 * dt
		pos += vel * dt
		state["t"] = t
		state["vel"] = vel
		state["pos"] = pos
		var spin: Vector3 = state["spin"] as Vector3
		var mi: MeshInstance3D = casing_pool[i]
		mi.position = pos
		var base_rot: Basis = Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(90.0))
		var spin_basis: Basis = Basis(Vector3(1.0, 0.0, 0.0), spin.x * t).rotated(Vector3(0.0, 1.0, 0.0), spin.y * t)
		mi.basis = spin_basis * base_rot
		if t >= CASING_LIFETIME_S:
			state["active"] = false
			mi.visible = false


func _apply_fx_visuals() -> void:
	if flash_root != null:
		var flash_on: bool = _flash_t > 0.0
		flash_root.visible = flash_on
		if flash_on:
			var k: float = clampf(_flash_t / FLASH_LIFETIME_S, 0.0, 1.0)
			var s: float = 0.8 + 0.6 * k
			flash_core.scale = Vector3(0.8 * s, 0.8 * s, 2.0 * s)
			flash_core.rotation.z = deg_to_rad(float(_flash_count) * 53.0)
			flash_light.light_energy = 2.4 * k
		else:
			flash_light.light_energy = 0.0
	if smoke_root != null:
		var smoke_on: bool = _smoke_t > 0.0
		smoke_root.visible = smoke_on
		if smoke_on:
			var age: float = SMOKE_LIFETIME_S - _smoke_t
			var f: float = clampf(age / SMOKE_LIFETIME_S, 0.0, 1.0)
			var s2: float = 0.55 + 1.8 * f
			smoke_mesh.scale = Vector3(s2, s2, s2 * 1.6)
			smoke_mesh.position = Vector3(0.0, 0.015 * f, -0.10 * f)
			var alpha: float = 0.30 * (1.0 - f)
			smoke_mat.albedo_color = Color(0.62, 0.62, 0.60, alpha)


func measure_part_rest_error() -> Dictionary:
	var bolt_pos_err: float = 0.0
	var bolt_rot_err_deg: float = 0.0
	var trig_rot_err_deg: float = 0.0
	var mag_pos_err: float = 0.0
	if bolt_node != null:
		bolt_pos_err = bolt_node.transform.origin.distance_to(_part_rest_bolt.origin)
		bolt_rot_err_deg = rad_to_deg(bolt_node.transform.basis.get_rotation_quaternion().angle_to(_part_rest_bolt.basis.get_rotation_quaternion()))
	if trigger_node != null:
		trig_rot_err_deg = rad_to_deg(trigger_node.transform.basis.get_rotation_quaternion().angle_to(_part_rest_trigger.basis.get_rotation_quaternion()))
	if magazine_node != null:
		mag_pos_err = magazine_node.transform.origin.distance_to(_part_rest_magazine.origin)
	return {
		"bolt_pos_err_m": snappedf(bolt_pos_err, 0.0000001),
		"bolt_rot_err_deg": snappedf(bolt_rot_err_deg, 0.0001),
		"trigger_rot_err_deg": snappedf(trig_rot_err_deg, 0.0001),
		"magazine_pos_err_m": snappedf(mag_pos_err, 0.0000001),
		"clip_visible": clip_root.visible if clip_root != null else false,
		"sling_visible": sling_node.visible if sling_node != null else false,
	}


func measure_effects() -> Dictionary:
	var active_casings: int = 0
	for state in casing_state:
		if bool((state as Dictionary)["active"]):
			active_casings += 1
	return {
		"flash_visible": flash_root.visible if flash_root != null else false,
		"smoke_visible": smoke_root.visible if smoke_root != null else false,
		"active_casings": active_casings,
		"flash_count": _flash_count,
		"smoke_count": _smoke_count,
		"casings_spawned": _casings_spawned,
		"kick_pitch_deg": snappedf(_kick_pitch, 0.0001),
		"kick_yaw_deg": snappedf(_kick_yaw, 0.0001),
		"kick_roll_deg": snappedf(_kick_roll, 0.0001),
		"kick_z_m": snappedf(_kick_z, 0.000001),
		"sway_yaw_deg": snappedf(rad_to_deg(_sway_yaw), 0.0001),
		"sway_pitch_deg": snappedf(rad_to_deg(_sway_pitch), 0.0001),
		"landing_weapon_y_m": snappedf(_land_y, 0.000001),
		"landing_weapon_pitch_deg": snappedf(_land_pitch, 0.0001),
	}


func reset_ik_peak() -> void:
	_ik_err_peak = 0.0


func measure_ik() -> Dictionary:
	return {
		"wrist_err_r_m": snappedf(_ik_err_r, 0.000001),
		"wrist_err_l_m": snappedf(_ik_err_l, 0.000001),
		"ik_error_max_m": snappedf(maxf(_ik_err_r, _ik_err_l), 0.000001),
		"peak_since_reset_m": snappedf(_ik_err_peak, 0.000001),
	}


func measure_pose() -> Dictionary:
	return {
		"weapon_origin": _last_weapon_xf.origin,
		"viewmodel_origin": _last_viewmodel_xf.origin,
		"viewmodel_euler_deg": Vector3(
			rad_to_deg(_last_viewmodel_xf.basis.get_euler().x),
			rad_to_deg(_last_viewmodel_xf.basis.get_euler().y),
			rad_to_deg(_last_viewmodel_xf.basis.get_euler().z)
		),
	}


func camera_local_socket(sock_name: String) -> Vector3:
	return _last_viewmodel_xf * (_last_weapon_xf * socket_pos(sock_name))


func socket_global(sock_name: String) -> Vector3:
	return weapon_root.global_transform * socket_pos(sock_name)


func muzzle_global() -> Vector3:
	return socket_global("muzzle")


func bolt_transform() -> Transform3D:
	return bolt_node.transform if bolt_node != null else Transform3D.IDENTITY
