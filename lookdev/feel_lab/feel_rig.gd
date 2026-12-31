extends RefCounted

## First-person SMLE / Gewehr 98 feel rig for the isolated Rifle Feel Lab.
## Runtime-loads the LOD0 weapon GLB + external PBR textures, dedicated FP arms
## and grip_poses.json, drives weapon parts from the pure action timeline,
## solves oriented two-bone arm IK to weapon-local grip frames every frame and
## hosts deterministic visual FX hooks (muzzle flash, smoke, casing, G98 clip).

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const PoserScript = preload("res://lookdev/integrated_bay/soldier_poser.gd")

const WEAPON_DIR := "res://game/assets/eras/ww1/weapons/"
const CHAR_DIR := "res://game/assets/eras/ww1/characters/"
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
const SMOKE_PUFF_COUNT := 3
const HANDLE_PALM_FWD_M := 0.046
const HANDLE_PALM_IN_M := 0.012
const MAG_GRAB_LOCAL := Vector3(0.020, -0.030, 0.004)
const MAG_PALM_FWD_M := 0.042
const MAG_PALM_IN_M := 0.014
const SMLE_POUCH_OFFSET := Vector3(0.21, 0.06, 0.11)
const SMLE_FETCH_GRAB := 0.42
const SMLE_MAG_VIS_DROP_SCALE := 1.5
const G98_CLIP_BELT_OFFSET := Vector3(0.12, -0.085, 0.11)
const G98_CLIP_EJECT_OFFSET := Vector3(0.24, 0.20, 0.16)
const SMLE_RELOAD_ORDER: Array[String] = ["bolt_open", "mag_release", "mag_drop", "mag_fetch", "mag_insert", "mag_seat", "bolt_close", "ready"]
const G98_RELOAD_ORDER: Array[String] = ["bolt_open", "clip_guide", "clip_insert", "round_push", "clip_eject", "bolt_close", "ready"]
const SMLE_RELOAD_MOTION := {
	"bolt_open": [0.0, -0.008, 0.0, 1.5, 0.0, 1.0],
	"mag_release": [0.004, -0.016, 0.004, 0.5, 2.0, -3.0],
	"mag_drop": [0.006, -0.024, 0.010, -1.0, 2.5, -6.0],
	"mag_fetch": [0.004, -0.026, 0.006, 1.0, 1.0, -4.0],
	"mag_insert": [0.0, -0.014, -0.006, -1.5, 0.0, -2.0],
	"mag_seat": [0.0, -0.006, -0.002, 1.0, 0.0, 0.0],
	"bolt_close": [0.0, -0.004, 0.0, 0.5, 0.0, 0.5],
	"ready": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
}
const G98_RELOAD_MOTION := {
	"bolt_open": [-0.004, -0.008, 0.0, 1.5, 0.0, -1.0],
	"clip_guide": [-0.006, -0.018, 0.004, 1.0, -1.5, -3.0],
	"clip_insert": [-0.004, -0.022, -0.002, -0.5, -1.0, -4.0],
	"round_push": [-0.002, -0.026, -0.004, -1.5, -0.5, -4.5],
	"clip_eject": [0.002, -0.018, 0.002, 0.0, 1.0, -2.0],
	"bolt_close": [0.0, -0.006, 0.0, 0.5, 0.0, -0.5],
	"ready": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
}
const CLIP_GRAB_TOP_M := 0.018
const CLIP_PALM_FWD_M := 0.040
const CLIP_PALM_IN_M := 0.012
const RIGHT_REACH_OFFSET_VM := Vector3(-0.018, -0.018, -0.105)
const RIGHT_FINGER_BONES: Array[String] = [
	"thumb_01_r", "thumb_02_r", "thumb_03_r",
	"index_01_r", "index_02_r", "index_03_r",
	"middle_01_r", "middle_02_r", "middle_03_r",
	"ring_01_r", "ring_02_r", "ring_03_r",
	"pinky_01_r", "pinky_02_r", "pinky_03_r",
]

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
const SIGHT_NOTCH_CLEARANCE_M := 0.0022
const SIGHT_TIP_CLEARANCE_M := 0.0006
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
var front_sight_node: Node3D
var sling_node: Node3D
var sockets: Dictionary = {}
var rest: Dictionary = {}

var hip_xf: Transform3D
var ads_xf: Transform3D
var sprint_xf: Transform3D
var reload_xf: Transform3D
var ladder_xf: Transform3D
var rear_sight_anchor_local: Vector3 = Vector3.ZERO
var front_sight_anchor_local: Vector3 = Vector3.ZERO
var sight_line_local: Vector3 = Vector3(0.0, 0.0, -1.0)
var sight_calibrated: bool = false
var _current_ladder_blend: float = 0.0
var _current_ladder_phase: float = 0.0
var hand_local: Dictionary = {}

var arms_model_xf: Transform3D
var _current_arms_xf: Transform3D = Transform3D.IDENTITY
var _grip_local: Vector3 = Vector3.ZERO

var clip_root: Node3D
var clip_round_nodes: Array[Node3D] = []
var clip_strip_mesh: MeshInstance3D
var fresh_mag_root: Node3D
var fresh_mag_mesh: MeshInstance3D
var _mag_rest_local: Transform3D = Transform3D.IDENTITY
var _bolt_rest_local: Transform3D = Transform3D.IDENTITY
var _bolt_handle_offset_local: Vector3 = Vector3.ZERO

var flash_root: Node3D
var flash_core: MeshInstance3D
var flash_light: OmniLight3D
var smoke_root: Node3D
var smoke_puffs: Array[MeshInstance3D] = []
var smoke_mats: Array[StandardMaterial3D] = []
var smoke_mat: StandardMaterial3D
var smoke_mesh: MeshInstance3D
var flash_mat: StandardMaterial3D

var _right_pose_quats: Dictionary = {}
var _blended_right_pose_cache: Dictionary = {}
var _manip: Dictionary = {
	"active": false, "mode": "grip", "phase": "", "contact_kind": "grip",
	"finger_closed": 0.0, "weights": {"grip": 1.0, "relaxed": 0.0, "bolt": 0.0},
	"contact_point": Vector3.ZERO, "frame": {},
}
var _right_contact_point_w: Vector3 = Vector3.ZERO
var _right_palm_w: Vector3 = Vector3.ZERO
var _right_wrist_w: Vector3 = Vector3.ZERO
var _left_palm_w: Vector3 = Vector3.ZERO
var _last_manip_diag: Dictionary = {}
var _grip_contact_local: Vector3 = Vector3.ZERO
var _fore_contact_local: Vector3 = Vector3.ZERO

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
	front_sight_node = _find_mesh_node(weapon_scene, "FrontSight")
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
	_calibrate_sight_anchors()
	if bolt_node != null:
		rest["Bolt"] = bolt_node.transform
		_part_rest_bolt = bolt_node.transform
		_bolt_rest_local = _local_xf(bolt_node, weapon_root)
		_bolt_handle_offset_local = _bolt_rest_local.affine_inverse() * socket_pos("bolt_handle")
	if trigger_node != null:
		rest["Trigger"] = trigger_node.transform
		_part_rest_trigger = trigger_node.transform
	if magazine_node != null:
		rest["Magazine"] = magazine_node.transform
		_part_rest_magazine = magazine_node.transform
		_mag_rest_local = _local_xf(magazine_node, weapon_root)
	if rear_sight_node != null:
		rest["RearSight"] = rear_sight_node.transform
	_build_poses()
	hand_local = _hand_grip_offsets(true)
	_build_clip_prop()
	_build_fresh_mag_prop()
	_build_fx()
	_build_casings()
	if not _setup_arms():
		return false
	_build_right_pose_tables()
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


func _mesh_world_verts_in_weapon(node: MeshInstance3D) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if node == null or node.mesh == null:
		return out
	var xf: Transform3D = _local_xf(node, weapon_root)
	for s in range(node.mesh.get_surface_count()):
		var arr: Array = node.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for v in verts:
			out.append(xf * v)
	return out


func _center_top_anchor(node: MeshInstance3D, half_width: float, fallback: Vector3) -> Vector3:
	# Intersect the sight mesh with the weapon centre plane (x=0) and take the
	# highest centre-plane point as the true notch-lip / front-post anchor.
	var _unused: float = half_width
	if node == null or node.mesh == null:
		return fallback
	var xf: Transform3D = _local_xf(node, weapon_root)
	var pts: Array[Vector3] = []
	for s in range(node.mesh.get_surface_count()):
		var arr: Array = node.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		if idxs.is_empty():
			continue
		for i in range(0, idxs.size(), 3):
			var tri: Array[Vector3] = [xf * verts[idxs[i]], xf * verts[idxs[i + 1]], xf * verts[idxs[i + 2]]]
			for e in range(3):
				var p0: Vector3 = tri[e]
				var p1: Vector3 = tri[(e + 1) % 3]
				var d0: float = p0.x
				var d1: float = p1.x
				if (d0 <= 0.0 and d1 >= 0.0) or (d0 >= 0.0 and d1 <= 0.0):
					if absf(d1 - d0) > 0.0000001:
						var t: float = (0.0 - d0) / (d1 - d0)
						if t >= -0.000001 and t <= 1.000001:
							pts.append(p0.lerp(p1, clampf(t, 0.0, 1.0)))
					elif absf(d0) <= 0.0000001:
						pts.append(p0)
						pts.append(p1)
	if pts.is_empty():
		return fallback
	var max_y: float = -1.0e9
	for p in pts:
		max_y = maxf(max_y, p.y)
	var z_sum: float = 0.0
	var count: int = 0
	for p in pts:
		if p.y >= max_y - 0.0006:
			z_sum += p.z
			count += 1
	if count <= 0:
		return fallback
	return Vector3(0.0, max_y, z_sum / float(count))


func _calibrate_sight_anchors() -> void:
	# Measured from the GLB RearSight/FrontSight meshes: the sockets sit at the
	# nominal top-of-sight plane, while the real rear notch centre and front
	# post tip differ (the notch lip is below the sight ears by ~6 mm on both
	# rifles). Align ADS with the real notch/post anchors so the post tip sits
	# in the notch and both project to the screen centre.
	rear_sight_anchor_local = socket_pos("sight_rear")
	front_sight_anchor_local = socket_pos("sight_front")
	sight_calibrated = false
	if rear_sight_node != null and front_sight_node != null:
		var rear: Vector3 = _center_top_anchor(rear_sight_node, 0.0, rear_sight_anchor_local)
		var front: Vector3 = _center_top_anchor(front_sight_node, 0.0, front_sight_anchor_local)
		if rear.distance_to(front) > 0.20 and rear.z > front.z:
			# Small clearances keep the sight line visually grazing the notch lip
			# and front-post tip while remaining collision-free against sight mesh.
			rear_sight_anchor_local = rear + Vector3(0.0, SIGHT_NOTCH_CLEARANCE_M, 0.0)
			front_sight_anchor_local = front + Vector3(0.0, SIGHT_TIP_CLEARANCE_M, 0.0)
			sight_calibrated = true
	sight_line_local = (front_sight_anchor_local - rear_sight_anchor_local).normalized()


func _ads_basis() -> Basis:
	# Map the measured rear-notch -> front-post sight line to camera forward
	# (-Z) with the shortest-arc rotation; both rifles' calibrated anchors have
	# x=0 so this is a pure pitch with no roll and stays centered at any aspect.
	var target: Vector3 = Vector3(0.0, 0.0, -1.0)
	var src: Vector3 = sight_line_local.normalized()
	if src.length_squared() < 0.5:
		return Basis.IDENTITY
	return Basis(Quaternion(src, target))


func calibrated_sight_rear() -> Vector3:
	return rear_sight_anchor_local


func calibrated_sight_front() -> Vector3:
	return front_sight_anchor_local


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
	var wd: Dictionary = _weapon_data()
	_grip_contact_local = wd["grip_contact"] as Vector3
	_fore_contact_local = Vector3(-0.004, -0.038, -0.235)
	_grip_local = socket_pos("right_hand_grip")
	# Hip/low-ready: muzzle points nearly straight ahead along the view axis
	# with a small natural inward yaw and slight cant (was 8.5 deg inward / -8.5 roll).
	var hip_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-1.0), deg_to_rad(1.5), deg_to_rad(-4.0)))
	var hip_anchor: Vector3 = Vector3(0.146, -0.128, -0.240)
	var hip_origin: Vector3 = hip_anchor - hip_basis * _grip_local
	hip_xf = Transform3D(hip_basis, hip_origin)
	# ADS: place the measured rear-notch centre at 0.20 m eye relief and put the
	# rear-notch -> front-post line exactly on camera forward.
	var ads_basis: Basis = _ads_basis()
	var ads_origin: Vector3 = Vector3(0.0, 0.0, -TimelineScript.ADS_EYE_RELIEF_M) - ads_basis * rear_sight_anchor_local
	ads_xf = Transform3D(ads_basis, ads_origin)
	var sprint_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-16.0), deg_to_rad(10.0), deg_to_rad(9.0)))
	var sprint_anchor: Vector3 = Vector3(0.145, -0.150, -0.250)
	sprint_xf = Transform3D(sprint_basis, sprint_anchor - sprint_basis * _grip_local)
	var ladder_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-62.0), deg_to_rad(16.0), deg_to_rad(20.0)))
	var ladder_anchor: Vector3 = Vector3(0.26, -0.64, -0.10)
	ladder_xf = Transform3D(ladder_basis, ladder_anchor - ladder_basis * _grip_local)
	if weapon_id == "gewehr_98":
		var g98_reload_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(13.0), deg_to_rad(12.0), deg_to_rad(-33.0)))
		var g98_reload_anchor: Vector3 = Vector3(0.150, -0.118, -0.235)
		reload_xf = Transform3D(g98_reload_basis, g98_reload_anchor - g98_reload_basis * _grip_local)
	else:
		var reload_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(-3.0), deg_to_rad(15.0), deg_to_rad(-48.0)))
		var reload_anchor: Vector3 = Vector3(0.180, -0.090, -0.215)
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


func _build_fresh_mag_prop() -> void:
	if weapon_id != "smle_no1_mk3" or magazine_node == null or not (magazine_node is MeshInstance3D):
		return
	fresh_mag_root = Node3D.new()
	fresh_mag_root.name = "FreshMagazineProp"
	fresh_mag_root.visible = false
	weapon_root.add_child(fresh_mag_root)
	fresh_mag_mesh = MeshInstance3D.new()
	fresh_mag_mesh.name = "FreshMagazineMesh"
	fresh_mag_mesh.mesh = (magazine_node as MeshInstance3D).mesh
	if magazine_node is GeometryInstance3D:
		fresh_mag_mesh.material_override = (magazine_node as GeometryInstance3D).material_override
	var src_xf: Transform3D = (magazine_node as Node3D).transform
	fresh_mag_mesh.transform = src_xf
	fresh_mag_root.add_child(fresh_mag_mesh)


func _build_right_pose_tables() -> void:
	_right_pose_quats.clear()
	_blended_right_pose_cache.clear()
	var poses: Dictionary = grip_doc.get("poses", {}) as Dictionary
	var names: Array = ["rifle_right_grip", "relaxed"]
	var table: Dictionary = {}
	for pname in names:
		var pose_dict: Dictionary = poses.get(str(pname), {}) as Dictionary
		var bones: Dictionary = pose_dict.get("bones", {}) as Dictionary
		var quats: Dictionary = {}
		for bname in RIGHT_FINGER_BONES:
			var q: Quaternion = poser._grip_delta_quat(bones.get(bname, null)) if bones.has(bname) else Quaternion.IDENTITY
			quats[bname] = q
		table[str(pname)] = quats
	# Lab-authored closed grasp pose for the bolt knob / magazine / stripper clip:
	# derived as a tighter curl than the trigger grip, blended with grip_poses.json
	# poses by _right_pose_for(). Thumb wraps over/around the part.
	var bolt_eulers: Dictionary = {
		"index_01_r": [38.0, 0.0, 8.0], "index_02_r": [58.0, 0.0, 0.0], "index_03_r": [44.0, 0.0, 0.0],
		"middle_01_r": [42.0, 0.0, 2.0], "middle_02_r": [62.0, 0.0, 0.0], "middle_03_r": [46.0, 0.0, 0.0],
		"ring_01_r": [46.0, 0.0, 0.0], "ring_02_r": [66.0, 0.0, 0.0], "ring_03_r": [48.0, 0.0, 0.0],
		"pinky_01_r": [50.0, 0.0, -2.0], "pinky_02_r": [68.0, 0.0, 0.0], "pinky_03_r": [48.0, 0.0, 0.0],
		"thumb_01_r": [24.0, -12.0, -4.0], "thumb_02_r": [22.0, 18.0, -8.0], "thumb_03_r": [30.0, -16.0, 8.0],
	}
	var bolt_quats: Dictionary = {}
	for bname in RIGHT_FINGER_BONES:
		var e: Array = bolt_eulers.get(bname, [0.0, 0.0, 0.0]) as Array
		bolt_quats[bname] = poser._euler_xyz_quat(float(e[0]), float(e[1]), float(e[2]))
	table["bolt"] = bolt_quats
	_right_pose_quats = table


func _right_pose_for(weights: Dictionary) -> Dictionary:
	var wg: float = clampf(float(weights.get("grip", 1.0)), 0.0, 1.0)
	var wr: float = clampf(float(weights.get("relaxed", 0.0)), 0.0, 1.0)
	var wb: float = clampf(float(weights.get("bolt", 0.0)), 0.0, 1.0)
	var total: float = maxf(0.0001, wg + wr + wb)
	wg /= total
	wr /= total
	wb /= total
	var key: String = "%d_%d_%d" % [roundi(wg * 24.0), roundi(wr * 24.0), roundi(wb * 24.0)]
	if _blended_right_pose_cache.has(key):
		return _blended_right_pose_cache[key] as Dictionary
	var pg: Dictionary = _right_pose_quats.get("rifle_right_grip", {}) as Dictionary
	var pr: Dictionary = _right_pose_quats.get("relaxed", {}) as Dictionary
	var pb: Dictionary = _right_pose_quats.get("bolt", {}) as Dictionary
	var pose_dict: Dictionary = {"bones": {}}
	var bones: Dictionary = pose_dict["bones"] as Dictionary
	for bname in RIGHT_FINGER_BONES:
		# Weighted iterative quaternion blend: grip -> relaxed -> bolt.
		var q_acc: Quaternion = Quaternion.IDENTITY
		var q_g: Quaternion = pg.get(bname, Quaternion.IDENTITY) as Quaternion
		var q_r: Quaternion = pr.get(bname, Quaternion.IDENTITY) as Quaternion
		var q_b: Quaternion = pb.get(bname, Quaternion.IDENTITY) as Quaternion
		var q_from_r: Quaternion = q_r.slerp(q_b, wb / maxf(0.0001, wr + wb))
		q_acc = q_g.slerp(q_from_r, wr + wb)
		var arr: Array = [q_acc.x, q_acc.y, q_acc.z, q_acc.w]
		bones[bname] = {"quat_xyzw": arr}
	if _blended_right_pose_cache.size() < 512:
		_blended_right_pose_cache[key] = pose_dict
	return pose_dict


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
	for i in range(SMOKE_PUFF_COUNT):
		var puff_mat: StandardMaterial3D = smoke_mat.duplicate() as StandardMaterial3D
		var puff: MeshInstance3D = MeshInstance3D.new()
		puff.name = "SmokePuff_%d" % i
		puff.mesh = smoke_geo
		puff.material_override = puff_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke_root.add_child(puff)
		smoke_puffs.append(puff)
		smoke_mats.append(puff_mat)
	smoke_mesh = smoke_puffs[0]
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
	if fresh_mag_root != null:
		fresh_mag_root.visible = false
		fresh_mag_root.transform = _mag_rest_local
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
		magazine_node.visible = true
	_manip = {
		"active": false, "mode": "grip", "phase": "", "contact_kind": "grip",
		"finger_closed": 0.0, "weights": {"grip": 1.0, "relaxed": 0.0, "bolt": 0.0},
		"contact_point": (hand_local.get("wrist_r", Vector3.ZERO) as Vector3),
		"frame": {},
	}
	_last_manip_diag = {}
	_current_ladder_blend = 0.0
	_current_ladder_phase = 0.0
	if weapon_root != null:
		weapon_root.transform = hip_xf
		weapon_root.visible = true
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


func _smoother01(v: float) -> float:
	var x: float = clampf(v, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


func _reload_motion_xf(snapshot: Dictionary) -> Transform3D:
	var phase: String = str(snapshot.get("reload_phase", ""))
	if phase == "":
		return Transform3D.IDENTITY
	var prog: float = _smooth01(float(snapshot.get("reload_phase_progress", 0.0)))
	var order: Array = G98_RELOAD_ORDER if weapon_id == "gewehr_98" else SMLE_RELOAD_ORDER
	var table: Dictionary = G98_RELOAD_MOTION if weapon_id == "gewehr_98" else SMLE_RELOAD_MOTION
	var idx: int = order.find(phase)
	if idx < 0:
		return Transform3D.IDENTITY
	var cur: Array = table.get(phase, [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]) as Array
	var prev: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	if idx > 0:
		prev = table.get(str(order[idx - 1]), prev) as Array
	var pos: Vector3 = Vector3(
		lerpf(float(prev[0]), float(cur[0]), prog),
		lerpf(float(prev[1]), float(cur[1]), prog),
		lerpf(float(prev[2]), float(cur[2]), prog)
	)
	var rot_deg: Vector3 = Vector3(
		lerpf(float(prev[3]), float(cur[3]), prog),
		lerpf(float(prev[4]), float(cur[4]), prog),
		lerpf(float(prev[5]), float(cur[5]), prog)
	)
	var basis: Basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(basis, pos)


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
		var rp_eased: float = _smoother01(reload_pose)
		pose = _blend_xf(pose, reload_xf, rp_eased)
		var motion: Transform3D = _reload_motion_xf(snapshot)
		pose = Transform3D(
			pose.basis * motion.basis,
			pose.origin + pose.basis * (motion.origin * rp_eased)
		)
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
		var rphase: String = str(snapshot.get("reload_phase", ""))
		var rprog: float = clampf(float(snapshot.get("reload_phase_progress", 0.0)), 0.0, 1.0)
		var in_reload: bool = str(snapshot.get("state", "")) == "reload"
		var vis_drop: float = mag_drop * SMLE_MAG_VIS_DROP_SCALE
		var mag_basis: Basis = _part_rest_magazine.basis
		var old_visible: bool = true
		if in_reload and rphase == "mag_fetch":
			# The released magazine keeps falling while the hand leaves for the pouch.
			var fall_q: float = _smooth01(clampf(rprog / 0.34, 0.0, 1.0))
			vis_drop = TimelineScript.SMLE_MAG_DROP_M * SMLE_MAG_VIS_DROP_SCALE + 0.11 * fall_q
			mag_basis = _part_rest_magazine.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-26.0 * fall_q)) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(14.0 * fall_q))
			old_visible = rprog < 0.34
		elif in_reload and rphase == "mag_insert":
			vis_drop = mag_drop * SMLE_MAG_VIS_DROP_SCALE
			old_visible = false
		elif in_reload and rphase == "mag_seat":
			vis_drop = mag_drop * SMLE_MAG_VIS_DROP_SCALE
			old_visible = rprog >= 0.35
		magazine_node.transform = Transform3D(
			mag_basis,
			_part_rest_magazine.origin + _part_rest_magazine.basis * Vector3(0.0, -vis_drop, 0.0)
		)
		magazine_node.visible = old_visible
		if fresh_mag_root != null:
			var fresh_visible: bool = false
			var fresh_xf: Transform3D = _mag_rest_local
			var pouch_origin: Vector3 = _mag_rest_local.origin + SMLE_POUCH_OFFSET
			var pre_insert_origin: Vector3 = _mag_rest_local.origin + Vector3(0.0, -0.155, 0.0)
			if in_reload:
				if rphase == "mag_fetch" and rprog >= SMLE_FETCH_GRAB:
					fresh_visible = true
					var q: float = _smooth01((rprog - SMLE_FETCH_GRAB) / (1.0 - SMLE_FETCH_GRAB))
					fresh_xf.origin = pouch_origin.lerp(pre_insert_origin, q)
					fresh_xf.origin += Vector3(0.018 * sin(PI * q), 0.012 * sin(PI * q), 0.0)
					fresh_xf.basis = _mag_rest_local.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-8.0 * q)) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(-10.0 * q))
				elif rphase == "mag_insert":
					fresh_visible = true
					var q2: float = _smooth01(rprog)
					fresh_xf.origin = pre_insert_origin.lerp(_mag_rest_local.origin, q2)
					fresh_xf.origin += Vector3(0.0, 0.008 * sin(PI * q2), 0.0)
					fresh_xf.basis = _mag_rest_local.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-8.0 * (1.0 - q2))) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(-10.0 * (1.0 - q2)))
				elif rphase == "mag_seat" and rprog < 0.35:
					fresh_visible = true
					fresh_xf = _mag_rest_local
			fresh_mag_root.visible = fresh_visible
			fresh_mag_root.transform = fresh_xf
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
					# Hold at the belt until the right hand reaches it, then bring it
					# up and seat it on the clip guide.
					var carry: float = _smooth01(clampf((prog - 0.22) / 0.78, 0.0, 1.0))
					pos = G98_CLIP_LOCAL + G98_CLIP_BELT_OFFSET * (1.0 - carry)
					pos += Vector3(0.0, 0.045 * sin(PI * carry), 0.0)
					rot = Vector3(
						deg_to_rad(-58.0) * (1.0 - carry),
						deg_to_rad(22.0) * (1.0 - carry),
						deg_to_rad(18.0) * (1.0 - carry)
					)
				"clip_insert":
					var q_in: float = _smooth01(prog)
					pos += Vector3(0.0, -0.008 * q_in, 0.0)
					rot = Vector3(deg_to_rad(-3.0) * (1.0 - q_in), 0.0, 0.0)
				"round_push":
					var q_push: float = _smooth01(prog)
					pos += Vector3(0.0, -0.009 - 0.005 * q_push, 0.0)
					rot = Vector3(deg_to_rad(-2.0), 0.0, 0.0)
				"clip_eject":
					var hold_q: float = _smooth01(clampf(prog / 0.30, 0.0, 1.0))
					pos += Vector3(0.0, 0.036 * hold_q, 0.018 * hold_q)
					rot = Vector3(deg_to_rad(-6.0) * hold_q, 0.0, 0.0)
					if prog > 0.30:
						var toss_q: float = _smooth01((prog - 0.30) / 0.70)
						pos += G98_CLIP_EJECT_OFFSET * toss_q + Vector3(0.0, 0.06 * sin(PI * toss_q), 0.0)
						rot += Vector3(deg_to_rad(-46.0) * toss_q, deg_to_rad(28.0) * toss_q, deg_to_rad(20.0) * toss_q)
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


func _dynamic_bolt_handle_local() -> Vector3:
	if bolt_node == null:
		return socket_pos("bolt_handle")
	return _local_xf(bolt_node, weapon_root) * _bolt_handle_offset_local


func _dynamic_mag_contact_local() -> Vector3:
	if magazine_node == null:
		return socket_pos("magazine_well") + MAG_GRAB_LOCAL
	return _local_xf(magazine_node, weapon_root) * MAG_GRAB_LOCAL


func _dynamic_clip_contact_local() -> Vector3:
	if clip_root == null:
		return G98_CLIP_LOCAL + Vector3(0.0, CLIP_GRAB_TOP_M, 0.0)
	return clip_root.transform * Vector3(0.0, CLIP_GRAB_TOP_M, 0.0)


func _basis_from_fp(fr: Vector3, nr: Vector3) -> Basis:
	var y_axis: Vector3 = fr.normalized()
	if y_axis.length_squared() < 0.5:
		y_axis = Vector3(0.0, 0.0, -1.0)
	var z_axis: Vector3 = nr - y_axis * nr.dot(y_axis)
	if z_axis.length_squared() < 0.000001:
		z_axis = y_axis.cross(Vector3.RIGHT)
	z_axis = z_axis.normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)


func _frame_from_contact(contact: Vector3, fr: Vector3, nr: Vector3, palm_y: float, palm_z: float) -> Dictionary:
	var b: Basis = _basis_from_fp(fr, nr)
	return {"wrist": contact - b.y * palm_y - b.z * palm_z, "basis": b}


func _frame_grip() -> Dictionary:
	var b: Basis = _basis_from_fp(hand_local["finger_r"] as Vector3, hand_local["palm_r"] as Vector3)
	return {"wrist": hand_local["wrist_r"] as Vector3, "basis": b}


func _frame_handle() -> Dictionary:
	var fr: Vector3 = hand_local["finger_r"] as Vector3
	var nr: Vector3 = hand_local["palm_r"] as Vector3
	return _frame_from_contact(_dynamic_bolt_handle_local(), fr, nr, HANDLE_PALM_FWD_M, HANDLE_PALM_IN_M)


func _frame_mag_at(contact: Vector3) -> Dictionary:
	var fr: Vector3 = Vector3(-0.25, 0.10, -0.96).normalized()
	var nr: Vector3 = Vector3(0.10, 0.96, 0.15).normalized()
	return _frame_from_contact(contact, fr, nr, MAG_PALM_FWD_M, MAG_PALM_IN_M)


func _frame_clip_at(contact: Vector3) -> Dictionary:
	var fr: Vector3 = Vector3(-0.20, -0.35, -0.92).normalized()
	var nr: Vector3 = Vector3(-0.86, 0.35, 0.36).normalized()
	return _frame_from_contact(contact, fr, nr, CLIP_PALM_FWD_M, CLIP_PALM_IN_M)


func _blend_frame(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	var wa: Vector3 = a["wrist"] as Vector3
	var wb: Vector3 = b["wrist"] as Vector3
	var ba: Basis = a["basis"] as Basis
	var bb: Basis = b["basis"] as Basis
	var q: Quaternion = ba.get_rotation_quaternion().slerp(bb.get_rotation_quaternion(), k)
	return {"wrist": wa.lerp(wb, k), "basis": Basis(q)}


func _w_grip() -> Dictionary:
	return {"grip": 1.0, "relaxed": 0.0, "bolt": 0.0}


func _w_open() -> Dictionary:
	return {"grip": 0.0, "relaxed": 1.0, "bolt": 0.0}


func _w_closed() -> Dictionary:
	return {"grip": 0.0, "relaxed": 0.0, "bolt": 1.0}


func _w_blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	return {
		"grip": lerpf(float(a.get("grip", 0.0)), float(b.get("grip", 0.0)), k),
		"relaxed": lerpf(float(a.get("relaxed", 0.0)), float(b.get("relaxed", 0.0)), k),
		"bolt": lerpf(float(a.get("bolt", 0.0)), float(b.get("bolt", 0.0)), k),
	}


func _w_half_open() -> Dictionary:
	return _w_blend(_w_closed(), _w_open(), 0.55)


func _travel_weights(p: float) -> Dictionary:
	# Relax from the trigger grip without splaying the fingers, then wrap the part.
	var x: float = clampf(p, 0.0, 1.0)
	if x < 0.40:
		return _w_blend(_w_grip(), _w_half_open(), _smooth01(x / 0.40))
	if x < 0.78:
		return _w_blend(_w_half_open(), _w_closed(), _smooth01((x - 0.40) / 0.38))
	return _w_closed()


func _return_weights(p: float) -> Dictionary:
	var x: float = clampf(p, 0.0, 1.0)
	if x < 0.35:
		return _w_blend(_w_closed(), _w_half_open(), _smooth01(x / 0.35))
	if x < 0.80:
		return _w_blend(_w_half_open(), _w_grip(), _smooth01((x - 0.35) / 0.45))
	return _w_grip()


func _manip_result(mode: String, phase: String, frame: Dictionary, weights: Dictionary, contact_kind: String, contact_point: Vector3, active: bool = true) -> Dictionary:
	return {
		"active": active,
		"mode": mode,
		"phase": phase,
		"frame": frame,
		"weights": weights,
		"contact_kind": contact_kind,
		"contact_point": contact_point,
		"finger_closed": clampf(float(weights.get("bolt", 0.0)), 0.0, 1.0),
	}


func _bolt_cycle_manip(phase: String, prog: float, grip: Dictionary, handle: Dictionary) -> Dictionary:
	var handle_pt: Vector3 = _dynamic_bolt_handle_local()
	if phase == "unlock":
		if prog < 0.45:
			var t: float = _smooth01(prog / 0.45)
			return _manip_result("bolt", "unlock", _blend_frame(grip, handle, t), _travel_weights(prog / 0.45), "bolt" if t > 0.55 else "grip", handle_pt)
		return _manip_result("bolt", "unlock", handle, _w_closed(), "bolt", handle_pt)
	if phase == "pull_back":
		return _manip_result("bolt", "pull_back", handle, _w_closed(), "bolt", handle_pt)
	if phase == "push_forward":
		return _manip_result("bolt", "push_forward", handle, _w_closed(), "bolt", handle_pt)
	# lock
	if prog < 0.62:
		return _manip_result("bolt", "lock", handle, _w_closed(), "bolt", handle_pt)
	var r: float = _smooth01((prog - 0.62) / 0.38)
	return _manip_result("bolt", "lock", _blend_frame(handle, grip, r), _return_weights(r), "bolt" if r < 0.45 else "grip", handle_pt)


func _reload_manip(snapshot: Dictionary, phase: String, prog: float, grip: Dictionary) -> Dictionary:
	var handle: Dictionary = _frame_handle()
	var handle_pt: Vector3 = _dynamic_bolt_handle_local()
	if weapon_id == "smle_no1_mk3":
		var mag_contact: Vector3 = _dynamic_mag_contact_local()
		var magframe: Dictionary = _frame_mag_at(mag_contact)
		var pouch_contact: Vector3 = _mag_rest_local * MAG_GRAB_LOCAL + SMLE_POUCH_OFFSET
		var pouch_frame: Dictionary = _frame_mag_at(pouch_contact)
		var fresh_contact: Vector3 = mag_contact
		if fresh_mag_root != null and fresh_mag_root.visible:
			fresh_contact = fresh_mag_root.transform * MAG_GRAB_LOCAL
		var fresh_frame: Dictionary = _frame_mag_at(fresh_contact)
		match phase:
			"bolt_open":
				if prog < 0.50:
					var t: float = _smooth01(prog / 0.50)
					var ck_b: String = "bolt" if t > 0.995 else ("grip" if t < 0.35 else "release")
					return _manip_result("bolt", phase, _blend_frame(grip, handle, t), _travel_weights(prog / 0.50), ck_b, handle_pt)
				return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)
			"mag_release":
				var t2: float = _smooth01(prog)
				var w: Dictionary
				if prog < 0.35:
					w = _w_blend(_w_closed(), _w_half_open(), _smooth01(prog / 0.35))
				else:
					w = _w_blend(_w_half_open(), _w_closed(), _smooth01((prog - 0.35) / 0.5))
				return _manip_result("mag", phase, _blend_frame(handle, magframe, t2), w, "mag" if t2 > 0.995 else "release", mag_contact)
			"mag_drop":
				if prog < 0.68:
					return _manip_result("mag", phase, magframe, _w_closed(), "mag", mag_contact)
				var t_drop: float = _smooth01((prog - 0.68) / 0.32)
				return _manip_result("mag", phase, _blend_frame(magframe, pouch_frame, t_drop * 0.35), _w_blend(_w_closed(), _w_half_open(), t_drop), "release", mag_contact)
			"mag_fetch":
				if prog < SMLE_FETCH_GRAB:
					var t3: float = _smooth01(prog / SMLE_FETCH_GRAB)
					var s3: float = lerpf(0.35, 1.0, t3)
					var w3: Dictionary = _w_blend(_w_half_open(), _w_closed(), _smooth01(clampf((t3 - 0.62) / 0.38, 0.0, 1.0)))
					return _manip_result("mag", phase, _blend_frame(magframe, pouch_frame, s3), w3, "release", mag_contact)
				return _manip_result("mag", phase, fresh_frame, _w_closed(), "mag", fresh_contact)
			"mag_insert":
				return _manip_result("mag", phase, fresh_frame, _w_closed(), "mag", fresh_contact)
			"mag_seat":
				if prog < 0.35:
					return _manip_result("mag", phase, _frame_mag_at(mag_contact), _w_closed(), "mag", mag_contact)
				var t4: float = _smooth01(clampf((prog - 0.35) / 0.45, 0.0, 1.0))
				var w5: Dictionary = _w_blend(_w_closed(), _w_half_open(), sin(PI * t4))
				var ck5: String = "bolt" if t4 >= 0.99 else ("mag" if t4 < 0.01 else "release")
				return _manip_result("bolt", phase, _blend_frame(_frame_mag_at(mag_contact), handle, t4), w5, ck5, handle_pt)
			"bolt_close":
				return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)
			"ready":
				if prog < 0.65:
					var r: float = _smooth01(prog / 0.65)
					var ck_r: String = "bolt" if r < 0.08 else ("grip" if r > 0.95 else "release")
					return _manip_result("bolt", phase, _blend_frame(handle, grip, r), _return_weights(r), ck_r, handle_pt if r < 0.08 else _grip_contact_local)
				return _manip_result("bolt", phase, grip, _w_grip(), "grip", _grip_contact_local, false)
		return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)
	# Gewehr 98 stripper-clip reload
	var clip_contact: Vector3 = _dynamic_clip_contact_local()
	var clipframe: Dictionary = _frame_clip_at(clip_contact)
	var eject_hold_point: Vector3 = G98_CLIP_LOCAL + Vector3(0.0, 0.036, 0.018) + Vector3(0.0, CLIP_GRAB_TOP_M, 0.0)
	var eject_hold_frame: Dictionary = _frame_clip_at(eject_hold_point)
	match phase:
		"bolt_open":
			if prog < 0.50:
				var t0: float = _smooth01(prog / 0.50)
				var ck_0: String = "bolt" if t0 > 0.995 else ("grip" if t0 < 0.35 else "release")
				return _manip_result("bolt", phase, _blend_frame(grip, handle, t0), _travel_weights(prog / 0.50), ck_0, handle_pt)
			return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)
		"clip_guide":
			if prog < 0.25:
				var t1: float = _smooth01(prog / 0.25)
				var w1: Dictionary = _w_blend(_w_closed(), _w_half_open(), _smooth01(clampf(prog / 0.14, 0.0, 1.0)))
				return _manip_result("clip", phase, _blend_frame(handle, clipframe, t1), w1, "bolt" if t1 < 0.01 else "release", clip_contact)
			var w1b: Dictionary = _w_blend(_w_half_open(), _w_closed(), _smooth01(clampf((prog - 0.25) / 0.15, 0.0, 1.0)))
			return _manip_result("clip", phase, clipframe, w1b, "clip" if prog >= 0.40 else "release", clip_contact)
		"clip_insert":
			return _manip_result("clip", phase, clipframe, _w_closed(), "clip", clip_contact)
		"round_push":
			return _manip_result("clip", phase, clipframe, _w_closed(), "clip", clip_contact)
		"clip_eject":
			if prog < 0.30:
				return _manip_result("clip", phase, clipframe, _w_closed(), "clip", clip_contact)
			if prog < 0.62:
				var t2: float = _smooth01((prog - 0.30) / 0.32)
				var w2: Dictionary = _w_blend(_w_closed(), _w_half_open(), t2)
				return _manip_result("bolt", phase, _blend_frame(eject_hold_frame, handle, t2), w2, "bolt" if t2 > 0.995 else "release", handle_pt)
			return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)
		"bolt_close":
			return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)
		"ready":
			if prog < 0.65:
				var r2: float = _smooth01(prog / 0.65)
				var ck_r2: String = "bolt" if r2 < 0.08 else ("grip" if r2 > 0.95 else "release")
				return _manip_result("bolt", phase, _blend_frame(handle, grip, r2), _return_weights(r2), ck_r2, handle_pt if r2 < 0.08 else _grip_contact_local)
			return _manip_result("bolt", phase, grip, _w_grip(), "grip", _grip_contact_local, false)
	return _manip_result("bolt", phase, handle, _w_closed(), "bolt", handle_pt)


func _compute_right_manip(snapshot: Dictionary) -> Dictionary:
	var grip: Dictionary = _frame_grip()
	var state: String = str(snapshot.get("state", "hip"))
	if state == "bolt_cycle":
		var bphase: String = str(snapshot.get("bolt_phase", ""))
		var bprog: float = clampf(float(snapshot.get("bolt_phase_progress", 0.0)), 0.0, 1.0)
		var handle_pt: Vector3 = _dynamic_bolt_handle_local()
		var res: Dictionary = _bolt_cycle_manip(bphase, bprog, grip, _frame_handle())
		res["contact_point_ref"] = handle_pt
		return res
	if state == "reload":
		var rphase: String = str(snapshot.get("reload_phase", ""))
		var rprog: float = clampf(float(snapshot.get("reload_phase_progress", 0.0)), 0.0, 1.0)
		if rphase != "":
			return _reload_manip(snapshot, rphase, rprog, grip)
	return _manip_result("grip", "", grip, _w_grip(), "grip", _grip_contact_local, false)


func _ladder_contact(side: String, phase: float) -> Dictionary:
	var s: float = 1.0 if side == "r" else -1.0
	var swing: float = sin(phase) * s
	var y: float = -0.255 + 0.125 * swing
	var z: float = -0.395 - 0.02 * maxf(0.0, cos(phase) * s)
	var contact: Vector3 = Vector3(0.195 * s, y, z)
	var finger_dir: Vector3 = Vector3(-0.06 * s, 0.46, -0.88).normalized()
	var palm_normal: Vector3 = Vector3(0.08 * s, -0.88, -0.46)
	palm_normal = (palm_normal - finger_dir * palm_normal.dot(finger_dir)).normalized()
	var wrist: Vector3 = contact - finger_dir * 0.052 - palm_normal * 0.014
	return {"wrist": wrist, "finger": finger_dir, "palm": palm_normal}


func _update_ladder_arms(ladder_blend: float, ladder_phase: float) -> void:
	if poser == null:
		return
	var inv_model: Transform3D = _current_arms_xf.affine_inverse()
	var inv_basis: Basis = _current_arms_xf.basis.inverse()
	var rc: Dictionary = _ladder_contact("r", ladder_phase)
	var lc: Dictionary = _ladder_contact("l", ladder_phase)
	var wr_m: Vector3 = inv_model * (rc["wrist"] as Vector3)
	var wl_m: Vector3 = inv_model * (lc["wrist"] as Vector3)
	var fr_m: Vector3 = (inv_basis * (rc["finger"] as Vector3)).normalized()
	var nr_m: Vector3 = (inv_basis * (rc["palm"] as Vector3)).normalized()
	var fl_m: Vector3 = (inv_basis * (lc["finger"] as Vector3)).normalized()
	var nl_m: Vector3 = (inv_basis * (lc["palm"] as Vector3)).normalized()
	poser.reset()
	poser.add_world_offset("upperarm_r", inv_basis * Vector3(-0.02, 0.0, 0.03))
	poser.add_world_offset("upperarm_l", inv_basis * Vector3(0.02, 0.0, 0.03))
	poser.solve_fk()
	poser.ik_arm_oriented("r", wr_m, fr_m, nr_m, Vector3(-0.75, -0.55, -0.35))
	poser.ik_arm_oriented("l", wl_m, fl_m, nl_m, Vector3(0.75, -0.55, -0.35))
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
		_last_manip_diag = {
			"ladder": true,
			"ladder_blend": ladder_blend,
			"ladder_phase": ladder_phase,
			"right_wrist_local": wr_m,
			"left_wrist_local": wl_m,
		}


func _update_arms_ik(
	weapon_xf: Transform3D,
	snapshot: Dictionary,
	ladder_blend: float = 0.0,
	ladder_phase: float = 0.0
) -> void:
	if poser == null:
		return
	if ladder_blend > 0.5:
		_update_ladder_arms(ladder_blend, ladder_phase)
		return
	var manip: Dictionary = _compute_right_manip(snapshot)
	_manip = manip
	var rframe: Dictionary = manip["frame"] as Dictionary
	var rwrist_local: Vector3 = rframe["wrist"] as Vector3
	var rbasis: Basis = rframe["basis"] as Basis
	var wr_vm: Vector3 = weapon_xf * rwrist_local
	var wl_vm: Vector3 = weapon_xf * (hand_local["wrist_l"] as Vector3)
	var fr_vm: Vector3 = (weapon_xf.basis * rbasis.y).normalized()
	var nr_vm: Vector3 = (weapon_xf.basis * rbasis.z).normalized()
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
	var grip_wrist: Vector3 = hand_local["wrist_r"] as Vector3
	var reach: float = clampf((rwrist_local.distance_to(grip_wrist) - 0.035) / 0.11, 0.0, 1.0)
	poser.reset()
	if reach > 0.0001:
		poser.add_world_offset("upperarm_r", inv_basis * (RIGHT_REACH_OFFSET_VM * _smooth01(reach)))
	poser.solve_fk()
	poser.ik_arm_oriented("r", wr_m, fr_m, nr_m, Vector3(-0.7, -0.6, -0.4))
	poser.ik_arm_oriented("l", wl_m, fl_m, nl_m, Vector3(0.6, -0.7, -0.3))
	poser.solve_fk()
	if not grip_doc.is_empty():
		poser.apply_grip_pose(grip_doc, "l", "rifle_left_support")
		var rpose: Dictionary = _right_pose_for(manip["weights"] as Dictionary)
		poser.apply_grip_pose(rpose, "r", "")
		poser.solve_fk()
	poser.apply()
	if poser.has_method("bone_pos"):
		_ik_err_r = (poser.bone_pos("hand_r") as Vector3).distance_to(wr_m)
		_ik_err_l = (poser.bone_pos("hand_l") as Vector3).distance_to(wl_m)
		_ik_err_peak = maxf(_ik_err_peak, maxf(_ik_err_r, _ik_err_l))
		var m2w_pos: Transform3D = weapon_xf.affine_inverse() * _current_arms_xf
		var m2w_basis: Basis = weapon_xf.basis.inverse() * _current_arms_xf.basis
		var wr_m_pos: Vector3 = poser.bone_pos("hand_r") as Vector3
		var wl_m_pos: Vector3 = poser.bone_pos("hand_l") as Vector3
		var qr: Quaternion = poser.bone_rot("hand_r") as Quaternion
		var ql: Quaternion = poser.bone_rot("hand_l") as Quaternion
		var fr_w: Vector3 = (m2w_basis * (qr * Vector3.UP)).normalized()
		var nr_w: Vector3 = (m2w_basis * (qr * Vector3.BACK)).normalized()
		var fl_w: Vector3 = (m2w_basis * (ql * Vector3.UP)).normalized()
		var nl_w: Vector3 = (m2w_basis * (ql * Vector3.BACK)).normalized()
		_right_wrist_w = m2w_pos * wr_m_pos
		_right_palm_w = _right_wrist_w + fr_w * 0.050
		var left_wrist_w: Vector3 = m2w_pos * wl_m_pos
		_left_palm_w = left_wrist_w + fl_w * 0.050
		_last_manip_diag = {
			"right_wrist_local": _right_wrist_w,
			"right_palm_local": _right_palm_w,
			"right_finger_local": fr_w,
			"right_palm_normal_local": nr_w,
			"left_wrist_local": left_wrist_w,
			"left_palm_local": _left_palm_w,
			"left_finger_local": fl_w,
			"left_palm_normal_local": nl_w,
		}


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
	var ladder_blend: float = clampf(float(ctx.get("ladder_blend", 0.0)), 0.0, 1.0)
	var ladder_phase: float = float(ctx.get("ladder_phase", 0.0))
	_current_ladder_blend = ladder_blend
	_current_ladder_phase = ladder_phase
	# Full ADS locks the weapon to the calibrated sight line: stance/reload and
	# procedural motion offsets fade out completely so the iron sights stay
	# centred while aiming; partial transition blends smoothly.
	var ads_lock: float = clampf(aim, 0.0, 1.0)
	var hip_motion: float = 1.0 - ads_lock
	var weapon_xf: Transform3D = _weapon_pose_for(snapshot)
	weapon_xf.origin += Vector3(-0.008 * crouch * hip_motion, -0.014 * crouch * hip_motion, 0.010 * crouch * hip_motion)
	weapon_xf = Transform3D(weapon_xf.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(1.5 * crouch * hip_motion)), weapon_xf.origin)
	weapon_xf.origin += Vector3(0.0, -0.006 * reload_pose * hip_motion, 0.0)
	if ladder_blend > 0.0001:
		weapon_xf = _blend_xf(weapon_xf, ladder_xf, _smooth01(ladder_blend))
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
	var motion_scale: float = hip_motion * (1.0 - 0.35 * reload_pose)
	var bob_x: float = sin(phase + 0.5) * 0.007 * stride_amp * motion_scale
	var bob_y: float = sin(phase * 2.0 + 0.2) * 0.008 * stride_amp * motion_scale
	var bob_roll: float = sin(phase) * 0.55 * stride_amp * motion_scale
	var breath_scale: float = hip_motion * active_amount
	var breath_y: float = sin(idle_time * 1.3) * 0.0012 * breath_scale
	var breath_yaw: float = sin(idle_time * 0.7) * 0.02 * breath_scale
	var vm_pos: Vector3 = Vector3(bob_x, bob_y + breath_y + _land_y * hip_motion, _kick_z * hip_motion)
	var vm_deg: Vector3 = Vector3(
		(_kick_pitch + _land_pitch) * hip_motion,
		(_kick_yaw + _sway_yaw) * hip_motion + breath_yaw,
		(_kick_roll + _sway_pitch) * hip_motion + bob_roll
	)
	if ads_lock >= 0.999:
		vm_pos = Vector3.ZERO
		vm_deg = Vector3.ZERO
	var vm_xf: Transform3D = Transform3D(Basis.from_euler(Vector3(deg_to_rad(vm_deg.x), deg_to_rad(vm_deg.y), deg_to_rad(vm_deg.z))), vm_pos)
	_last_viewmodel_xf = vm_xf
	viewmodel_root.transform = vm_xf
	if weapon_root != null:
		weapon_root.transform = weapon_xf
		weapon_root.visible = ladder_blend < 0.5
	_current_arms_xf = arms_model_xf
	_current_arms_xf.origin += Vector3(0.015 * aim, 0.02 * aim, 0.07 * aim)
	if ladder_blend > 0.0001:
		_current_arms_xf.origin += Vector3(
			sin(ladder_phase) * 0.012 * ladder_blend,
			sin(ladder_phase * 2.0) * 0.014 * ladder_blend,
			0.0
		)
	if arms_root != null:
		arms_root.transform = _current_arms_xf
	_apply_part_animation(snapshot)
	_update_arms_ik(weapon_xf, snapshot, ladder_blend, ladder_phase)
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
	var scale: float = 1.0 - clampf(aim, 0.0, 1.0)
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
			for i in range(smoke_puffs.size()):
				var puff: MeshInstance3D = smoke_puffs[i]
				var delay: float = float(i) * 0.055
				var pf: float = clampf((age - delay) / maxf(0.05, SMOKE_LIFETIME_S - delay), 0.0, 1.0)
				var s2: float = (0.45 + 1.55 * pf) * (1.0 + 0.18 * float(i))
				puff.scale = Vector3(s2, s2, s2 * 1.55)
				var spread_x: float = (float(i) - 1.0) * 0.012 * pf
				var spread_y: float = (0.012 + 0.020 * float(i)) * pf
				puff.position = Vector3(spread_x, spread_y, -0.08 - 0.14 * pf * (1.0 + 0.25 * float(i)))
				var alpha: float = (0.26 - 0.045 * float(i)) * (1.0 - pf) * clampf(pf * 8.0 + 0.2, 0.0, 1.0)
				var mat_i: StandardMaterial3D = smoke_mats[i]
				mat_i.albedo_color = Color(0.62 - 0.03 * float(i), 0.62, 0.60, alpha)


func measure_manipulation() -> Dictionary:
	var frame: Dictionary = _manip.get("frame", {}) as Dictionary
	var weights: Dictionary = _manip.get("weights", {}) as Dictionary
	var contact_kind: String = str(_manip.get("contact_kind", "grip"))
	var contact_point: Vector3 = _manip.get("contact_point", Vector3.ZERO) as Vector3
	var right_wrist: Vector3 = _last_manip_diag.get("right_wrist_local", Vector3.ZERO) as Vector3
	var right_palm: Vector3 = _last_manip_diag.get("right_palm_local", Vector3.ZERO) as Vector3
	var left_palm: Vector3 = _last_manip_diag.get("left_palm_local", Vector3.ZERO) as Vector3
	var frame_wrist: Vector3 = frame.get("wrist", Vector3.ZERO) as Vector3
	var contact_error: float = right_palm.distance_to(contact_point)
	var handle_local: Vector3 = _dynamic_bolt_handle_local()
	var mag_local: Vector3 = _dynamic_mag_contact_local()
	var clip_local: Vector3 = _dynamic_clip_contact_local()
	var fresh_visible: bool = fresh_mag_root != null and fresh_mag_root.visible
	return {
		"active": bool(_manip.get("active", false)),
		"mode": str(_manip.get("mode", "grip")),
		"phase": str(_manip.get("phase", "")),
		"contact_kind": contact_kind,
		"finger_closed": snappedf(float(_manip.get("finger_closed", 0.0)), 0.0001),
		"weights": {
			"grip": snappedf(float(weights.get("grip", 1.0)), 0.0001),
			"relaxed": snappedf(float(weights.get("relaxed", 0.0)), 0.0001),
			"bolt": snappedf(float(weights.get("bolt", 0.0)), 0.0001),
		},
		"target_wrist_local": frame_wrist,
		"right_wrist_local": right_wrist,
		"right_palm_local": right_palm,
		"left_palm_local": left_palm,
		"contact_point_local": contact_point,		"contact_error_m": snappedf(contact_error, 0.000001),
		"right_wrist_grip_error_m": snappedf(right_wrist.distance_to(hand_local.get("wrist_r", Vector3.ZERO) as Vector3), 0.000001),
		"right_palm_grip_error_m": snappedf(right_palm.distance_to(_grip_contact_local), 0.000001),
		"right_wrist_to_handle_m": snappedf(right_wrist.distance_to(handle_local), 0.00001),
		"right_palm_to_handle_m": snappedf(right_palm.distance_to(handle_local), 0.00001),
		"left_palm_fore_error_m": snappedf(left_palm.distance_to(_fore_contact_local), 0.00001),
		"bolt_handle_local": handle_local,
		"mag_contact_local": mag_local,
		"clip_contact_local": clip_local,
		"clip_visible": clip_root != null and clip_root.visible,
		"fresh_mag_visible": fresh_visible,
		"ik_error_r_m": snappedf(_ik_err_r, 0.000001),
		"ik_error_l_m": snappedf(_ik_err_l, 0.000001),
	}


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


func camera_local_point(local_point: Vector3) -> Vector3:
	return _last_viewmodel_xf * (_last_weapon_xf * local_point)


func measure_ads_alignment() -> Dictionary:
	var rear: Vector3 = camera_local_point(rear_sight_anchor_local)
	var front: Vector3 = camera_local_point(front_sight_anchor_local)
	var base_rear: Vector3 = ads_xf * rear_sight_anchor_local
	var base_front: Vector3 = ads_xf * front_sight_anchor_local
	var live_angle_deg: float = rad_to_deg(maxf(
		Vector3(rear.x, rear.y, 0.0).length() / maxf(absf(rear.z), 0.001),
		Vector3(front.x, front.y, 0.0).length() / maxf(absf(front.z), 0.001)
	))
	var live_err: float = maxf(
		maxf(absf(rear.x), absf(rear.y)),
		maxf(absf(front.x), absf(front.y))
	)
	var base_err: float = maxf(
		maxf(absf(base_rear.x), absf(base_rear.y)),
		maxf(absf(base_front.x), absf(base_front.y))
	)
	return {
		"rear_camera_local": rear,
		"front_camera_local": front,
		"live_align_error_m": snappedf(live_err, 0.000001),
		"base_align_error_m": snappedf(base_err, 0.000001),
		"live_align_angle_deg": snappedf(live_angle_deg, 0.0001),
		"eye_relief_m": snappedf(-rear.z, 0.0001),
		"base_eye_relief_m": snappedf(-base_rear.z, 0.0001),
		"sight_separation_m": snappedf(rear.z - front.z, 0.0001),
		"front_forward_of_rear": front.z < rear.z - 0.15,
		"sight_calibrated": sight_calibrated,
		"rear_anchor_local": rear_sight_anchor_local,
		"front_anchor_local": front_sight_anchor_local,
		"sight_line_local": sight_line_local,
		"rear_socket_local": socket_pos("sight_rear"),
		"front_socket_local": socket_pos("sight_front"),
	}


func measure_hip_alignment() -> Dictionary:
	var xf: Transform3D = _last_viewmodel_xf * _last_weapon_xf
	var fwd: Vector3 = (xf.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var right: Vector3 = (xf.basis * Vector3(1.0, 0.0, 0.0)).normalized()
	var yaw_deg: float = rad_to_deg(atan2(fwd.x, -fwd.z))
	var pitch_deg: float = rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
	var cant_deg: float = rad_to_deg(asin(clampf(right.y, -1.0, 1.0)))
	var base_fwd: Vector3 = (hip_xf.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	return {
		"live_yaw_deg": snappedf(yaw_deg, 0.0001),
		"live_pitch_deg": snappedf(pitch_deg, 0.0001),
		"live_cant_deg": snappedf(cant_deg, 0.0001),
		"base_yaw_deg": snappedf(rad_to_deg(atan2(base_fwd.x, -base_fwd.z)), 0.0001),
		"base_pitch_deg": snappedf(rad_to_deg(asin(clampf(base_fwd.y, -1.0, 1.0))), 0.0001),
		"muzzle_yaw_deg": snappedf(rad_to_deg(atan2((xf * socket_pos("muzzle")).x - xf.origin.x, -((xf * socket_pos("muzzle")).z - xf.origin.z))), 0.0001),
		"weapon_origin": xf.origin,
		"muzzle_camera_local": xf * socket_pos("muzzle"),
	}


func socket_global(sock_name: String) -> Vector3:
	return weapon_root.global_transform * socket_pos(sock_name)


func muzzle_global() -> Vector3:
	return socket_global("muzzle")


func bolt_transform() -> Transform3D:
	return bolt_node.transform if bolt_node != null else Transform3D.IDENTITY
