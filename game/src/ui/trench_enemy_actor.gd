extends Node3D

## Third-person WW1 enemy soldier presentation: shared cached character GLB
## templates with distance LOD swap (LOD0 <=15 m, LOD1 <=35 m, LOD2 beyond),
## shared CC0 AnimationLibrary driven by an AnimationTree locomotion/crouch
## blend, cached low-poly weapon clone in the animated hands and a two-handed
## grip overlay (SoldierPoser arm IK) enabled only for nearby actors.

const PoserScript = preload("res://lookdev/integrated_bay/soldier_poser.gd")
const CHEST_BONE := "spine_03"

const AIM_BASE_XF := {
	"smle_no1_mk3": {"euler_deg": Vector3(-2.0, 174.0, -4.0), "origin": Vector3(0.055, 1.405, 0.205)},
	"gewehr_98": {"euler_deg": Vector3(-2.0, 174.0, -3.0), "origin": Vector3(0.060, 1.390, 0.205)},
}
const CARRY_BASE_XF := {
	"smle_no1_mk3": {"euler_deg": Vector3(-10.0, 158.0, -8.0), "origin": Vector3(0.095, 1.245, 0.175)},
	"gewehr_98": {"euler_deg": Vector3(-10.0, 158.0, -8.0), "origin": Vector3(0.095, 1.235, 0.175)},
}

var faction_folder: String = "british"
var weapon_id: String = "smle_no1_mk3"
var lod: int = 2
var speed: float = 0.0
var crouch_blend: float = 0.0
var aim_mode: bool = false
var dead: bool = false
var death_time: float = 0.0
var overlay_solves: int = 0
var max_grip_error_m: float = 0.0
var aim_yaw_deg: float = 0.0

var _templates: Dictionary = {}
var _library: AnimationLibrary
var _grip_doc: Dictionary = {}
var _char_root: Node3D
var _skel: Skeleton3D
var _poser: RefCounted
var _player: AnimationPlayer
var _tree: AnimationTree
var _weapon_root: Node3D
var _weapon_scene: Node3D
var _chest_idx: int = -1
var _right_wrist_local: Vector3 = Vector3.ZERO
var _left_wrist_local: Vector3 = Vector3.ZERO
var _weapon_fit: Dictionary = {}
var _built: bool = false
var _finalized_death: bool = false
var _recoil: float = 0.0


func setup(
	p_faction_folder: String,
	p_weapon_id: String,
	p_library: AnimationLibrary,
	p_grip_doc: Dictionary,
	p_templates: Dictionary,
	p_lod: int
) -> bool:
	faction_folder = p_faction_folder
	weapon_id = p_weapon_id
	_library = p_library
	_grip_doc = p_grip_doc
	_templates = p_templates
	_load_weapon_fit()
	lod = clampi(p_lod, 0, 2)
	return _rebuild_model()


func _load_weapon_fit() -> void:
	_right_wrist_local = Vector3(0.03, -0.024, 0.10)
	_left_wrist_local = Vector3(-0.07, -0.03, -0.28)
	var wf: Dictionary = _grip_doc.get("weapon_fit", {}) as Dictionary
	var wd: Dictionary = wf.get(weapon_id, {}) as Dictionary
	var right: Dictionary = wd.get("right", {}) as Dictionary
	var left: Dictionary = wd.get("left", {}) as Dictionary
	var wp: Array = right.get("wrist_pos_m", [0.03, -0.024, 0.10]) as Array
	_right_wrist_local = Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
	var lp: Array = left.get("wrist_pos_m", [-0.07, -0.03, -0.28]) as Array
	_left_wrist_local = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
	_weapon_fit = {
		"right_pose": str(right.get("pose", "rifle_right_grip")),
		"left_pose": str(left.get("pose", "rifle_left_support")),
	}


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _set_shadow_mode(node: Node, enabled: bool) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	for c in node.get_children():
		_set_shadow_mode(c, enabled)


func _rebuild_model() -> bool:
	_clear_model()
	var key: String = "char_%s_%d" % [faction_folder, lod]
	if not _templates.has(key):
		key = "char_%s_2" % faction_folder
	if not _templates.has(key):
		key = "char_british_2"
	if not _templates.has(key):
		return false
	var template: Node3D = _templates[key] as Node3D
	_char_root = template.duplicate(Node.DUPLICATE_USE_INSTANTIATION) as Node3D
	if _char_root == null:
		return false
	_char_root.name = "Model"
	add_child(_char_root)
	_skel = _find_skeleton(_char_root)
	if _skel == null:
		return false
	_chest_idx = _skel.find_bone(CHEST_BONE)
	_set_shadow_mode(_char_root, lod <= 1)
	_build_weapon()
	_build_animation()
	_apply_facing()
	_built = true
	if dead:
		_tree.active = false
		_finalized_death = false
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_player.play("death_front")
		_player.advance(minf(death_time, 2.4))
	else:
		_apply_params()
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return true


func _build_weapon() -> void:
	var wkey: String = "weapon_%s" % weapon_id
	if not _templates.has(wkey):
		return
	var wt: Node3D = _templates[wkey] as Node3D
	_weapon_scene = wt.duplicate(Node.DUPLICATE_USE_INSTANTIATION) as Node3D
	if _weapon_scene == null:
		return
	_weapon_scene.name = "EnemyWeapon"
	_weapon_root = Node3D.new()
	_weapon_root.name = "WeaponSocket"
	_skel.add_child(_weapon_root)
	_weapon_root.add_child(_weapon_scene)
	var sling: Node = _weapon_scene.find_child("Sling", true, false)
	if sling is Node3D:
		(sling as Node3D).visible = false
	if lod >= 2:
		_set_shadow_mode(_weapon_scene, false)
	_weapon_root.transform = _apply_chest_delta(_base_weapon_xf())


func _build_animation() -> void:
	if _library == null:
		return
	_player = AnimationPlayer.new()
	_player.name = "AnimPlayer"
	_char_root.add_child(_player)
	_player.root_node = NodePath("..")
	_player.add_animation_library("", _library)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_player.play("idle_unarmed", 0.0)
	_tree = AnimationTree.new()
	_tree.name = "AnimTree"
	_char_root.add_child(_tree)
	_tree.root_node = NodePath("..")
	_tree.anim_player = NodePath("../AnimPlayer")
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
	_tree.tree_root = bt
	_tree.active = true
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_apply_params()


func _clear_model() -> void:
	if _weapon_root != null and is_instance_valid(_weapon_root):
		_weapon_root.queue_free()
	if _char_root != null and is_instance_valid(_char_root):
		_char_root.queue_free()
	_weapon_root = null
	_weapon_scene = null
	_char_root = null
	_skel = null
	_poser = null
	_player = null
	_tree = null
	_built = false


func set_lod(new_lod: int) -> void:
	var clamped: int = clampi(new_lod, 0, 2)
	if clamped == lod:
		return
	lod = clamped
	if _built or _char_root != null:
		_rebuild_model()


func _apply_facing() -> void:
	rotation_degrees = Vector3(0.0, aim_yaw_deg + 180.0, 0.0)


func set_facing_yaw(p_aim_yaw_deg: float) -> void:
	aim_yaw_deg = fposmod(p_aim_yaw_deg, 360.0)
	_apply_facing()


func _base_weapon_xf() -> Transform3D:
	var def: Dictionary = (AIM_BASE_XF if aim_mode else CARRY_BASE_XF).get(weapon_id, {}) as Dictionary
	var e: Vector3 = def.get("euler_deg", Vector3.ZERO) as Vector3
	var pos: Vector3 = def.get("origin", Vector3(0.1, 1.25, 0.18)) as Vector3
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))), pos)


func _apply_chest_delta(base_xf: Transform3D) -> Transform3D:
	if _skel == null or _chest_idx < 0:
		return base_xf
	var chest_pose: Transform3D = _skel.get_bone_global_pose(_chest_idx)
	var chest_rest: Transform3D = _skel.get_bone_global_rest(_chest_idx)
	return (chest_pose * chest_rest.affine_inverse()) * base_xf


func _apply_params() -> void:
	if _tree == null:
		return
	_tree.set("parameters/locomotion/blend_position", clampf(speed, 0.0, 4.5))
	_tree.set("parameters/crouch/blend_position", clampf(speed, 0.0, 1.5))
	_tree.set("parameters/crouch_blend/blend_amount", clampf(crouch_blend, 0.0, 1.0))


func set_state(p_speed: float, p_crouch: float, p_aim: bool = false) -> void:
	speed = p_speed
	crouch_blend = p_crouch
	aim_mode = p_aim
	_apply_params()


func muzzle_world() -> Vector3:
	if _weapon_root != null and is_instance_valid(_weapon_root):
		return _weapon_root.global_transform * Vector3(0.0, 0.01, -0.62)
	return global_position + Vector3(0.0, 1.45, 0.0) + (-global_transform.basis.z) * 0.5


func hit_origin() -> Vector3:
	return global_position + Vector3(0.0, 0.72 - 0.30 * clampf(crouch_blend, 0.0, 1.0), 0.0)


func kick_fire() -> void:
	_recoil = minf(1.0, _recoil + 0.75)


func advance_initial(seconds: float) -> void:
	if _tree != null and seconds > 0.0:
		_tree.advance(seconds)
		if _player != null:
			_player.advance(seconds)


func die() -> void:
	if dead:
		return
	dead = true
	death_time = 0.0
	_finalized_death = false
	if _tree != null and _player != null:
		_tree.active = false
		if _library != null and _library.has_animation(StringName("death_front")):
			_player.play("death_front")
			_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func advance(dt: float, use_overlay: bool) -> void:
	if not _built:
		return
	if dead:
		if not _finalized_death and _player != null and _player.is_playing():
			death_time += dt
			_player.advance(dt)
			if death_time >= 2.4 or not _player.is_playing():
				_finalized_death = true
		return
	if _tree == null:
		return
	_apply_params()
	_tree.advance(dt)
	_recoil = maxf(0.0, _recoil - dt * 8.0)
	var wx: Transform3D = _apply_chest_delta(_base_weapon_xf())
	if _recoil > 0.0:
		wx.origin += Vector3(0.0, 0.008 * _recoil, 0.030 * _recoil)
		wx.basis = wx.basis * Basis(Vector3.RIGHT, deg_to_rad(5.5 * _recoil))
	if _weapon_root != null:
		_weapon_root.transform = wx
	if use_overlay and _skel != null:
		_overlay_arms(wx)


func _ensure_poser() -> void:
	if _poser != null or _skel == null:
		return
	_poser = PoserScript.new()
	_poser.verbose = false
	_poser.tag = "TRENCH_%s_%d" % [faction_folder, lod]
	_poser.setup(_skel)


func _overlay_arms(weapon_xf: Transform3D) -> void:
	_ensure_poser()
	if _poser == null:
		return
	var n: int = _skel.get_bone_count()
	var global_rot: Array[Quaternion] = []
	var global_pos: Array[Vector3] = []
	global_rot.resize(n)
	global_pos.resize(n)
	for i in range(n):
		var gp: Transform3D = _skel.get_bone_global_pose(i)
		global_rot[i] = gp.basis.get_rotation_quaternion().normalized()
		global_pos[i] = gp.origin
	_poser.reset()
	for i in range(n):
		_poser._override_rot[i] = global_rot[i]
		_poser._has_override[i] = 1
		var p: int = _poser._parent[i]
		var without: Vector3
		if p < 0:
			without = _poser._rest_local_origin[i]
		else:
			without = global_pos[p] + global_rot[p] * _poser._rest_local_origin[i]
		_poser._world_offset[i] = global_pos[i] - without
	_poser.solve_fk()
	var ok_r: bool = _poser.apply_weapon_fit_arm(_grip_doc, weapon_id, "r", weapon_xf, Vector3(-0.62, -0.78, -0.55))
	var ok_l: bool = _poser.apply_weapon_fit_arm(_grip_doc, weapon_id, "l", weapon_xf, Vector3(0.45, -0.95, -0.20))
	_poser.solve_fk()
	var target_r: Vector3 = weapon_xf * _right_wrist_local
	var target_l: Vector3 = weapon_xf * _left_wrist_local
	var er: float = (_poser.bone_pos("hand_r") as Vector3).distance_to(target_r)
	var el: float = (_poser.bone_pos("hand_l") as Vector3).distance_to(target_l)
	max_grip_error_m = maxf(max_grip_error_m, maxf(er, el))
	_poser.apply()
	overlay_solves += 1
	if not ok_r or not ok_l:
		max_grip_error_m = maxf(max_grip_error_m, 1.0)
