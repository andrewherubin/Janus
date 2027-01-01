extends Node3D

## Third-person WW1 animation drill actor: drives the shared
## ww1_animation_library.res through an AnimationTree (locomotion BlendSpace1D
## blended with crouch BlendSpace1D) and overlays two-handed rifle handling via
## SoldierPoser arm IK + grip_poses weapon_fit over the animated skeleton.
## Library clips are weaponless; this overlay supplies the weapon socket and
## arms only. No authored rifle clips/events exist yet.

const PoserScript = preload("res://lookdev/integrated_bay/soldier_poser.gd")
const LIB_PATH := "res://game/assets/eras/ww1/animations/ww1_animation_library.res"
const CHAR_DIR := "res://game/assets/eras/ww1/characters/"
const WEAPON_DIR := "res://game/assets/eras/ww1/weapons/"
const GRIP_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const CHEST_BONE := "spine_03"

const AIM_BASE_XF := {
	"smle_no1_mk3": {"euler_deg": Vector3(-2.0, 174.0, -4.0), "origin": Vector3(0.055, 1.405, 0.205)},
	"gewehr_98": {"euler_deg": Vector3(-2.0, 174.0, -3.0), "origin": Vector3(0.060, 1.390, 0.205)},
}
const CARRY_BASE_XF := {
	"smle_no1_mk3": {"euler_deg": Vector3(-10.0, 158.0, -8.0), "origin": Vector3(0.095, 1.245, 0.175)},
	"gewehr_98": {"euler_deg": Vector3(-10.0, 158.0, -8.0), "origin": Vector3(0.095, 1.235, 0.175)},
}

var faction: String = "british"
var weapon_id: String = "smle_no1_mk3"
var lod: int = 0
var speed: float = 0.0
var crouch_blend: float = 0.0
var aim_mode: bool = false
var library: AnimationLibrary
var grip_doc: Dictionary = {}
var char_root: Node3D
var skel: Skeleton3D
var poser: RefCounted
var player: AnimationPlayer
var tree: AnimationTree
var weapon_root: Node3D
var weapon_scene: Node3D
var chest_idx: int = -1
var weapon_fit: Dictionary = {}
var right_wrist_local: Vector3 = Vector3.ZERO
var left_wrist_local: Vector3 = Vector3.ZERO
var right_hand_quat_local: Quaternion = Quaternion.IDENTITY
var left_hand_quat_local: Quaternion = Quaternion.IDENTITY
var right_grip_error_m: float = 0.0
var left_grip_error_m: float = 0.0
var max_grip_error_m: float = 0.0
var overlay_solves: int = 0
var _on_back: bool = false
var _loaded: bool = false
var _skeleton_xf: Transform3D = Transform3D.IDENTITY


func setup(p_faction: String, p_weapon_id: String, p_lod: int, p_library: AnimationLibrary, p_grip_doc: Dictionary) -> bool:
	faction = p_faction
	weapon_id = p_weapon_id
	lod = p_lod
	library = p_library
	grip_doc = p_grip_doc
	_load_weapon_fit()
	return _build_character() and _build_weapon() and _build_animation()


func _load_weapon_fit() -> void:
	var wf: Dictionary = grip_doc.get("weapon_fit", {}) as Dictionary
	var wd: Dictionary = wf.get(weapon_id, {}) as Dictionary
	var right: Dictionary = wd.get("right", {}) as Dictionary
	var left: Dictionary = wd.get("left", {}) as Dictionary
	var wp: Array = right.get("wrist_pos_m", [0.03, -0.024, 0.10]) as Array
	right_wrist_local = Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
	var hr: Array = right.get("hand_rot_quat_xyzw", [0, 0, 0, 1]) as Array
	right_hand_quat_local = Quaternion(float(hr[0]), float(hr[1]), float(hr[2]), float(hr[3])).normalized()
	var lp: Array = left.get("wrist_pos_m", [-0.07, -0.03, -0.28]) as Array
	left_wrist_local = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
	var hl: Array = left.get("hand_rot_quat_xyzw", [0, 0, 0, 1]) as Array
	left_hand_quat_local = Quaternion(float(hl[0]), float(hl[1]), float(hl[2]), float(hl[3])).normalized()
	weapon_fit = {"right_pose": str(right.get("pose", "rifle_right_grip")), "left_pose": str(left.get("pose", "rifle_left_support"))}


func _load_glb(res_path: String) -> Node3D:
	var abs_path: String = ProjectSettings.globalize_path(res_path) if res_path.begins_with("res://") else res_path
	var doc: GLTFDocument = GLTFDocument.new()
	var st: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(abs_path, st)
	if err != OK:
		push_error("anim drill GLB load failed %s err=%d" % [res_path, err])
		return null
	return doc.generate_scene(st) as Node3D


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _build_character() -> bool:
	var cpath: String = "%s%s/%s_rifleman_lod%d.glb" % [CHAR_DIR, faction, faction, lod]
	char_root = _load_glb(cpath)
	if char_root == null:
		return false
	add_child(char_root)
	skel = _find_skeleton(char_root)
	if skel == null:
		push_error("anim drill missing skeleton: %s" % cpath)
		return false
	chest_idx = skel.find_bone(CHEST_BONE)
	poser = PoserScript.new()
	poser.verbose = false
	poser.tag = "DRILL_%s_%s" % [faction, str(lod)]
	poser.setup(skel)
	_loaded = true
	return true


func _build_weapon() -> bool:
	var wpath: String = "%s%s/%s_lod0.glb" % [WEAPON_DIR, weapon_id, weapon_id]
	weapon_scene = _load_glb(wpath)
	if weapon_scene == null:
		return false
	weapon_root = Node3D.new()
	weapon_root.name = "DrillWeapon"
	skel.add_child(weapon_root)
	weapon_root.add_child(weapon_scene)
	var sling: Node = weapon_scene.find_child("Sling", true, false)
	if sling is Node3D:
		(sling as Node3D).visible = false
	weapon_root.transform = _base_weapon_xf()
	return true


func _base_weapon_xf() -> Transform3D:
	var def: Dictionary = (AIM_BASE_XF if aim_mode else CARRY_BASE_XF).get(weapon_id, {}) as Dictionary
	var e: Vector3 = def.get("euler_deg", Vector3.ZERO) as Vector3
	var pos: Vector3 = def.get("origin", Vector3(0.1, 1.25, 0.18)) as Vector3
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))), pos)


func _build_animation() -> bool:
	if library == null:
		return false
	player = AnimationPlayer.new()
	player.name = "DrillPlayer"
	char_root.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", library)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play("idle_unarmed", 0.0)
	tree = AnimationTree.new()
	tree.name = "DrillTree"
	char_root.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = NodePath("../DrillPlayer")
	var bt: AnimationNodeBlendTree = AnimationNodeBlendTree.new()
	var loco: AnimationNodeBlendSpace1D = AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 4.5
	for pair in [["idle_unarmed", 0.0], ["walk_fwd", 1.6], ["jog_fwd", 4.0]]:
		var an: AnimationNodeAnimation = AnimationNodeAnimation.new()
		an.animation = StringName(str(pair[0]))
		loco.add_blend_point(an, float(pair[1]), -1, StringName("pt_" + str(pair[0])))
	bt.add_node("locomotion", loco, Vector2(-320.0, -40.0))
	var crouch: AnimationNodeBlendSpace1D = AnimationNodeBlendSpace1D.new()
	crouch.min_space = 0.0
	crouch.max_space = 1.6
	for pair2 in [["crouch_idle", 0.0], ["crouch_walk_fwd", 1.4]]:
		var an2: AnimationNodeAnimation = AnimationNodeAnimation.new()
		an2.animation = StringName(str(pair2[0]))
		crouch.add_blend_point(an2, float(pair2[1]), -1, StringName("pt_" + str(pair2[0])))
	bt.add_node("crouch", crouch, Vector2(-320.0, 160.0))
	var blend2: AnimationNodeBlend2 = AnimationNodeBlend2.new()
	bt.add_node("crouch_blend", blend2, Vector2(0.0, 40.0))
	bt.connect_node("crouch_blend", 0, "locomotion")
	bt.connect_node("crouch_blend", 1, "crouch")
	bt.connect_node("output", 0, "crouch_blend")
	tree.tree_root = bt
	tree.active = true
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_apply_params()
	return true


func _apply_params() -> void:
	if tree == null:
		return
	tree.set("parameters/locomotion/blend_position", clampf(speed, 0.0, 4.5))
	tree.set("parameters/crouch/blend_position", clampf(speed, 0.0, 1.5))
	tree.set("parameters/crouch_blend/blend_amount", clampf(crouch_blend, 0.0, 1.0))


func set_state(p_speed: float, p_crouch: float, p_aim: bool = false) -> void:
	speed = p_speed
	crouch_blend = p_crouch
	if aim_mode != p_aim:
		aim_mode = p_aim
		if weapon_root != null:
			weapon_root.transform = _apply_chest_delta(_base_weapon_xf())
	_apply_params()


func _apply_chest_delta(base_xf: Transform3D) -> Transform3D:
	if skel == null or chest_idx < 0:
		return base_xf
	var chest_pose: Transform3D = skel.get_bone_global_pose(chest_idx)
	var chest_rest: Transform3D = skel.get_bone_global_rest(chest_idx)
	return (chest_pose * chest_rest.affine_inverse()) * base_xf


func advance(dt: float) -> void:
	if not _loaded or tree == null:
		return
	_apply_params()
	tree.advance(dt)
	var wx: Transform3D = _apply_chest_delta(_base_weapon_xf())
	weapon_root.transform = wx
	_overlay_arms(wx)


func _overlay_arms(weapon_xf: Transform3D) -> void:
	var n: int = skel.get_bone_count()
	var global_rot: Array[Quaternion] = []
	var global_pos: Array[Vector3] = []
	global_rot.resize(n)
	global_pos.resize(n)
	for i in range(n):
		var gp: Transform3D = skel.get_bone_global_pose(i)
		global_rot[i] = gp.basis.get_rotation_quaternion().normalized()
		global_pos[i] = gp.origin
	poser.reset()
	for i in range(n):
		poser._override_rot[i] = global_rot[i]
		poser._has_override[i] = 1
		var p: int = poser._parent[i]
		var without: Vector3
		if p < 0:
			without = poser._rest_local_origin[i]
		else:
			without = global_pos[p] + global_rot[p] * poser._rest_local_origin[i]
		poser._world_offset[i] = global_pos[i] - without
	poser.solve_fk()
	var pole_r: Vector3 = Vector3(-0.62, -0.78, -0.55)
	var pole_l: Vector3 = Vector3(0.45, -0.95, -0.20)
	var ok_r: bool = poser.apply_weapon_fit_arm(grip_doc, weapon_id, "r", weapon_xf, pole_r)
	var ok_l: bool = poser.apply_weapon_fit_arm(grip_doc, weapon_id, "l", weapon_xf, pole_l)
	poser.solve_fk()
	var target_r: Vector3 = weapon_xf * right_wrist_local
	var target_l: Vector3 = weapon_xf * left_wrist_local
	right_grip_error_m = (poser.bone_pos("hand_r") as Vector3).distance_to(target_r)
	left_grip_error_m = (poser.bone_pos("hand_l") as Vector3).distance_to(target_l)
	max_grip_error_m = maxf(max_grip_error_m, maxf(right_grip_error_m, left_grip_error_m))
	poser.apply()
	overlay_solves += 1
	if not ok_r or not ok_l:
		push_error("anim drill weapon_fit arm missing for %s" % weapon_id)


func actual_grip_errors() -> Dictionary:
	var wx: Transform3D = weapon_root.transform
	var target_r: Vector3 = wx * right_wrist_local
	var target_l: Vector3 = wx * left_wrist_local
	var hr_idx: int = skel.find_bone("hand_r")
	var hl_idx: int = skel.find_bone("hand_l")
	var actual_r: Vector3 = skel.get_bone_global_pose(hr_idx).origin
	var actual_l: Vector3 = skel.get_bone_global_pose(hl_idx).origin
	return {
		"right_wrist_error_m": actual_r.distance_to(target_r),
		"left_wrist_error_m": actual_l.distance_to(target_l),
		"weapon_origin": wx.origin,
		"weapon_basis_det": wx.basis.determinant(),
	}


func pose_probe() -> Dictionary:
	var out: Dictionary = {}
	for bn in ["pelvis", "spine_03", "head", "thigh_l", "thigh_r", "calf_l", "calf_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r", "index_01_r"]:
		var bi: int = skel.find_bone(bn)
		if bi < 0:
			continue
		var q: Quaternion = skel.get_bone_pose_rotation(bi)
		out[bn] = [snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)]
	return out


func set_bone_pose_clock(clip_phase: float) -> void:
	# Deterministic phase seek helper for screenshots/diagnostics.
	if tree == null:
		return
	tree.advance(0.0)


func seek_pose_time(t: float) -> void:
	# Advance in small manual steps to a target accumulated animation time.
	var remaining: float = maxf(0.0, t)
	while remaining > 0.0001:
		var step: float = minf(remaining, 1.0 / 30.0)
		advance(step)
		remaining -= step
