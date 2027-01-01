class_name WW1SoldierPoser
extends RefCounted
## World-space pose helper for the 53-bone MPFB game_engine character rig.
## Bones are rotated by world-axis deltas relative to rest; two-bone IK drives
## arms/legs so hands can meet weapon grips and feet stay planted.

var skel: Skeleton3D
var n: int = 0
var verbose: bool = false
var tag: String = ""
var _parent: PackedInt32Array = PackedInt32Array()
var _rest_local_origin: PackedVector3Array = PackedVector3Array()
var _rest_local_rot: Array[Quaternion] = []
var _rest_global_rot: Array[Quaternion] = []
var _rest_global_pos: PackedVector3Array = PackedVector3Array()
var _bone_index: Dictionary = {}
var _extra: Array[Quaternion] = []
var _override_rot: Array[Quaternion] = []
var _has_override: Array[int] = []
var _world_offset: PackedVector3Array = PackedVector3Array()
var _global_rot: Array[Quaternion] = []
var _pos: PackedVector3Array = PackedVector3Array()


func setup(skeleton: Skeleton3D) -> void:
	skel = skeleton
	n = skel.get_bone_count()
	_parent.resize(n)
	_rest_local_origin.resize(n)
	_rest_global_pos.resize(n)
	_world_offset.resize(n)
	_pos.resize(n)
	_rest_local_rot.resize(n)
	_rest_global_rot.resize(n)
	_extra.resize(n)
	_override_rot.resize(n)
	_has_override.resize(n)
	_global_rot.resize(n)
	_bone_index.clear()
	for i in range(n):
		_bone_index[skel.get_bone_name(i)] = i
		_parent[i] = skel.get_bone_parent(i)
		var rest: Transform3D = skel.get_bone_rest(i)
		_rest_local_origin[i] = rest.origin
		_rest_local_rot[i] = rest.basis.get_rotation_quaternion().normalized()
		_extra[i] = Quaternion.IDENTITY
		_override_rot[i] = Quaternion.IDENTITY
		_has_override[i] = 0
		_world_offset[i] = Vector3.ZERO
	for i in range(n):
		var p: int = _parent[i]
		if p < 0:
			_rest_global_rot[i] = _rest_local_rot[i]
			_rest_global_pos[i] = _rest_local_origin[i]
		else:
			_rest_global_rot[i] = (_rest_global_rot[p] * _rest_local_rot[i]).normalized()
			_rest_global_pos[i] = _rest_global_pos[p] + _rest_global_rot[p] * _rest_local_origin[i]
	reset()


func reset() -> void:
	for i in range(n):
		_extra[i] = Quaternion.IDENTITY
		_override_rot[i] = Quaternion.IDENTITY
		_has_override[i] = 0
		_world_offset[i] = Vector3.ZERO


func idx(bone_name: String) -> int:
	return int(_bone_index.get(bone_name, -1))


func rotate_world(bone_name: String, axis: Vector3, deg: float) -> void:
	var i: int = idx(bone_name)
	if i < 0:
		push_error("unknown bone %s" % bone_name)
		return
	var q: Quaternion = Quaternion(axis.normalized(), deg_to_rad(deg))
	_extra[i] = (q * _extra[i]).normalized()


func add_world_offset(bone_name: String, offset: Vector3) -> void:
	var i: int = idx(bone_name)
	if i < 0:
		push_error("unknown bone %s" % bone_name)
		return
	_world_offset[i] += offset


func solve_fk() -> void:
	var d_eff: Array[Quaternion] = []
	d_eff.resize(n)
	for i in range(n):
		var p: int = _parent[i]
		var d: Quaternion = _extra[i] if p < 0 else (_extra[i] * d_eff[p]).normalized()
		var gr: Quaternion
		if _has_override[i] == 1:
			gr = _override_rot[i]
			d_eff[i] = (gr * _rest_global_rot[i].inverse()).normalized()
		else:
			d_eff[i] = d
			gr = (d * _rest_global_rot[i]).normalized()
		_global_rot[i] = gr
		if p < 0:
			_pos[i] = _rest_local_origin[i] + _world_offset[i]
		else:
			_pos[i] = _pos[p] + _global_rot[p] * _rest_local_origin[i] + _world_offset[i]


func apply() -> void:
	for i in range(n):
		var p: int = _parent[i]
		var lr: Quaternion
		if p < 0:
			lr = _global_rot[i]
		else:
			lr = (_global_rot[p].inverse() * _global_rot[i]).normalized()
		skel.set_bone_pose_rotation(i, lr)
		var lp: Vector3 = _rest_local_origin[i]
		if _world_offset[i].length_squared() > 0.0:
			var parent_gr: Quaternion = _global_rot[p] if p >= 0 else Quaternion.IDENTITY
			lp += parent_gr.inverse() * _world_offset[i]
		skel.set_bone_pose_position(i, lp)


func bone_pos(bone_name: String) -> Vector3:
	return _pos[idx(bone_name)]


func bone_rot(bone_name: String) -> Quaternion:
	return _global_rot[idx(bone_name)]


func rest_global_pos(bone_name: String) -> Vector3:
	return _rest_global_pos[idx(bone_name)]


## A point fixed to a bone in rest/model space, transformed by the bone's
## current FK pose (used for eye/cheek locomotion checks without extra bones).
func attached_point(bone_name: String, rest_model_point: Vector3) -> Vector3:
	var i: int = idx(bone_name)
	if i < 0:
		return rest_model_point
	var q: Quaternion = (_global_rot[i] * _rest_global_rot[i].inverse()).normalized()
	return _pos[i] + q * (rest_model_point - _rest_global_pos[i])


func _solve_two_bone(upper: String, lower: String, end: String, target: Vector3, pole: Vector3, label: String) -> Vector3:
	var ui: int = idx(upper)
	var li: int = idx(lower)
	var ei: int = idx(end)
	if ui < 0 or li < 0 or ei < 0:
		push_error("IK bones missing for %s" % label)
		return target
	var s: Vector3 = _pos[ui]
	var l1: float = _rest_local_origin[li].length()
	var l2: float = _rest_local_origin[ei].length()
	var to_t: Vector3 = target - s
	var dist: float = to_t.length()
	var max_d: float = l1 + l2 - 0.006
	var min_d: float = absf(l1 - l2) + 0.006
	var clamped: float = clampf(dist, min_d, max_d)
	if verbose and absf(clamped - dist) > 0.004:
		print("IK_CLAMP %s %s target_dist=%.3f clamped=%.3f" % [tag, label, dist, clamped])
	var u: Vector3 = to_t / maxf(dist, 0.0001)
	var t_eff: Vector3 = s + u * clamped
	var pv: Vector3 = pole - u * pole.dot(u)
	if pv.length_squared() < 0.000001:
		pv = Vector3.RIGHT - u * u.x
	pv = pv.normalized()
	var cos_a: float = (l1 * l1 + clamped * clamped - l2 * l2) / (2.0 * l1 * clamped)
	cos_a = clampf(cos_a, -1.0, 1.0)
	var along: float = l1 * cos_a
	var bend: float = l1 * sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var elbow: Vector3 = s + u * along + pv * bend
	var dir1: Vector3 = (elbow - s).normalized()
	var dir2: Vector3 = (t_eff - elbow).normalized()
	var rest_y_u: Vector3 = (_rest_global_rot[ui] * Vector3.UP).normalized()
	var rest_y_l: Vector3 = (_rest_global_rot[li] * Vector3.UP).normalized()
	_override_rot[ui] = (Quaternion(rest_y_u, dir1) * _rest_global_rot[ui]).normalized()
	_has_override[ui] = 1
	_override_rot[li] = (Quaternion(rest_y_l, dir2) * _rest_global_rot[li]).normalized()
	_has_override[li] = 1
	return t_eff


func ik_arm(side: String, wrist_target: Vector3, hand_dir: Vector3, pole: Vector3) -> void:
	var upper: String = "upperarm_" + side
	var lower: String = "lowerarm_" + side
	var end: String = "hand_" + side
	_solve_two_bone(upper, lower, end, wrist_target, pole, "arm_" + side)
	var ei: int = idx(end)
	var rest_y: Vector3 = (_rest_global_rot[ei] * Vector3.UP).normalized()
	var dirn: Vector3 = hand_dir.normalized()
	_override_rot[ei] = (Quaternion(rest_y, dirn) * _rest_global_rot[ei]).normalized()
	_has_override[ei] = 1


func ik_arm_oriented(side: String, wrist_target: Vector3, finger_dir: Vector3, palm_normal: Vector3, pole: Vector3) -> void:
	var upper: String = "upperarm_" + side
	var lower: String = "lowerarm_" + side
	var end: String = "hand_" + side
	_solve_two_bone(upper, lower, end, wrist_target, pole, "arm_" + side)
	var y_axis: Vector3 = finger_dir.normalized()
	if y_axis.length_squared() < 0.5:
		y_axis = Vector3(0.0, 0.0, -1.0)
	var z_axis: Vector3 = palm_normal - y_axis * palm_normal.dot(y_axis)
	if z_axis.length_squared() < 0.000001:
		z_axis = y_axis.cross(Vector3.RIGHT)
	z_axis = z_axis.normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis: Basis = Basis(x_axis, y_axis, z_axis)
	_override_rot[idx(end)] = basis.get_rotation_quaternion().normalized()
	_has_override[idx(end)] = 1


## Place the hand bone with an explicit model-space orientation (used by the
## weapon-local grip fits in grip_poses.json: the hand rotation is authoritative,
## not derived from a hand-direction hint).
func ik_arm_transform(side: String, wrist_target: Vector3, hand_global_rot: Quaternion, pole: Vector3) -> void:
	var upper: String = "upperarm_" + side
	var lower: String = "lowerarm_" + side
	var end: String = "hand_" + side
	_solve_two_bone(upper, lower, end, wrist_target, pole, "arm_" + side)
	var ei: int = idx(end)
	if ei < 0:
		return
	_override_rot[ei] = hand_global_rot.normalized()
	_has_override[ei] = 1


## Pose one arm from a grip_poses.json `weapon_fit[weapon_id][side]` entry.
## `xf` is the weapon transform in the skeleton's model space; `wrist_pos_m`
## and `hand_rot_quat_xyzw` are stored in weapon-local glTF coordinates
## (X right, Y up, Z back). Applies the referenced finger pose deltas too.
## Returns true when a fit entry was found and applied; call solve_fk() after.
func apply_weapon_fit_arm(grip_doc: Dictionary, weapon_id: String, side: String, xf: Transform3D, pole: Vector3) -> bool:
	var wf: Dictionary = grip_doc.get("weapon_fit", {})
	if not wf.has(weapon_id):
		return false
	var wd: Variant = wf[weapon_id]
	if not (wd is Dictionary):
		return false
	var key: String = side
	if side == "r":
		key = "right"
	elif side == "l":
		key = "left"
	var sides: Dictionary = wd
	if not sides.has(key):
		return false
	var e: Variant = sides[key]
	if not (e is Dictionary):
		return false
	var entry: Dictionary = e
	var wp: Variant = entry.get("wrist_pos_m", [])
	var hr: Variant = entry.get("hand_rot_quat_xyzw", [])
	if not (wp is Array) or not (hr is Array) or (wp as Array).size() != 3 or (hr as Array).size() != 4:
		return false
	var wrist_local := Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
	var q_local := Quaternion(float(hr[0]), float(hr[1]), float(hr[2]), float(hr[3])).normalized()
	var wrist_model: Vector3 = xf * wrist_local
	var q_model: Quaternion = (xf.basis.get_rotation_quaternion() * q_local).normalized()
	ik_arm_transform(side, wrist_model, q_model, pole)
	var pose_name: String = str(entry.get("pose", ""))
	if pose_name != "":
		apply_grip_pose(grip_doc, side, pose_name)
	return true


## First-person presentation defaults shared by the look-dev probe and the
## integrated bay. The hidden FP arm rig is placed so the right shoulder sits
## behind/below the camera, the left shoulder is protracted forward (bladed
## rifle stance) and both wrists land on the weapon-fit grips with the elbows
## dropped out of view. Camera-space convention: camera at origin looking -Z,
## +X right, +Y up.
const FP_EYE_Y := 1.558
const FP_MODEL_XF_POS := Vector3(0.0, -1.617, -0.131)
const FP_WEAPON_EULER_DEG := Vector3(2.0, 7.0, -7.0)
const FP_RIGHT_WRIST_CAM := Vector3(0.115, -0.135, -0.30)
const FP_LEFT_SHOULDER_OFFSET_CAM := Vector3(0.04, 0.0, -0.17)
const FP_POLE_R_CAM := Vector3(0.55, -0.80, 0.15)
const FP_POLE_L_CAM := Vector3(-0.60, -0.80, -0.10)


func fp_model_xf() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), FP_MODEL_XF_POS)


func fp_weapon_form(grip_doc: Dictionary, weapon_id: String, model_xf: Transform3D) -> Transform3D:
	var wf: Dictionary = grip_doc.get("weapon_fit", {})
	var wd: Variant = wf.get(weapon_id, {})
	if not (wd is Dictionary):
		return Transform3D.IDENTITY
	var entry: Variant = (wd as Dictionary).get("right", {})
	if not (entry is Dictionary):
		return Transform3D.IDENTITY
	var wp: Array = (entry as Dictionary).get("wrist_pos_m", [0.0, 0.0, 0.0])
	var r_local := Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
	var e: Vector3 = FP_WEAPON_EULER_DEG
	var basis := Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
	var pos: Vector3 = FP_RIGHT_WRIST_CAM - basis * r_local
	return Transform3D(basis, pos)


func apply_fp_grips(grip_doc: Dictionary, weapon_id: String, model_xf: Transform3D, weapon_xf_cam: Transform3D) -> Dictionary:
	var fit_xf: Transform3D = model_xf.affine_inverse() * weapon_xf_cam
	var inv_basis: Basis = model_xf.basis.inverse()
	reset()
	add_world_offset("upperarm_l", inv_basis * FP_LEFT_SHOULDER_OFFSET_CAM)
	solve_fk()
	var ok_r: bool = apply_weapon_fit_arm(grip_doc, weapon_id, "r", fit_xf, (inv_basis * FP_POLE_R_CAM).normalized())
	var ok_l: bool = apply_weapon_fit_arm(grip_doc, weapon_id, "l", fit_xf, (inv_basis * FP_POLE_L_CAM).normalized())
	solve_fk()
	apply()
	return {"ok_r": ok_r, "ok_l": ok_l, "fit_xf": fit_xf}


func ik_leg(side: String, ankle_target: Vector3, pole: Vector3, foot_yaw_deg: float) -> void:
	var upper: String = "thigh_" + side
	var lower: String = "calf_" + side
	var end: String = "foot_" + side
	_solve_two_bone(upper, lower, end, ankle_target, pole, "leg_" + side)
	var ei: int = idx(end)
	var yaw_q: Quaternion = Quaternion(Vector3.UP, deg_to_rad(foot_yaw_deg))
	_override_rot[ei] = (yaw_q * _rest_global_rot[ei]).normalized()
	_has_override[ei] = 1


func curl_fingers(side: String, bend_deg: float) -> void:
	for finger in ["index", "middle", "ring", "pinky"]:
		for seg in ["01", "02", "03"]:
			var bname: String = "%s_%s_%s" % [finger, seg, side]
			var i: int = idx(bname)
			if i < 0:
				continue
			var axis: Vector3 = Vector3(0.0, 0.0, 1.0) if side == "l" else Vector3(0.0, 0.0, -1.0)
			rotate_world(bname, axis, bend_deg)


func _grip_delta_quat(entry: Variant) -> Quaternion:
	if entry is Dictionary:
		var d: Dictionary = entry
		if d.has("quat_xyzw"):
			var q: Array = d["quat_xyzw"]
			if q.size() == 4:
				return Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])).normalized()
		if d.has("euler_deg"):
			var e: Array = d["euler_deg"]
			if e.size() == 3:
				return _euler_xyz_quat(float(e[0]), float(e[1]), float(e[2]))
	elif entry is Array:
		var e2: Array = entry
		if e2.size() == 3:
			return _euler_xyz_quat(float(e2[0]), float(e2[1]), float(e2[2]))
	return Quaternion.IDENTITY


func _euler_xyz_quat(x_deg: float, y_deg: float, z_deg: float) -> Quaternion:
	# Blender XYZ Euler order: Rz * Ry * Rx
	var qx: Quaternion = Quaternion(Vector3(1.0, 0.0, 0.0), deg_to_rad(x_deg))
	var qy: Quaternion = Quaternion(Vector3(0.0, 1.0, 0.0), deg_to_rad(y_deg))
	var qz: Quaternion = Quaternion(Vector3(0.0, 0.0, 1.0), deg_to_rad(z_deg))
	return (qz * qy * qx).normalized()


## Apply a grip pose from game/assets/eras/ww1/characters/grip_poses.json.
## `pose` is one pose dictionary ({"bones": {...}, "wrist_deg": [...]}) or a
## full grip_poses.json document plus `pose_name`. `side` ("l"/"r") restricts
## the pose to one hand; "" applies both hands listed in the pose.
## Call after the arms/hand are posed (after solve_fk()) and call solve_fk()
## again afterwards. Finger deltas are rest-local: local = rest_local * delta.
func apply_grip_pose(pose: Dictionary, side: String = "", pose_name: String = "") -> void:
	var src: Dictionary = pose
	if pose_name != "" and pose.has("poses"):
		src = pose["poses"].get(pose_name, {})
	if src.is_empty():
		push_error("grip pose missing: %s" % pose_name)
		return
	var bones: Dictionary = src.get("bones", {})
	for i in range(n):
		var bname: String = skel.get_bone_name(i)
		if not bones.has(bname):
			continue
		if side != "" and not bname.ends_with("_" + side):
			continue
		var delta: Quaternion = _grip_delta_quat(bones[bname])
		var local_abs: Quaternion = (_rest_local_rot[i] * delta).normalized()
		var p: int = _parent[i]
		var pg: Quaternion = Quaternion.IDENTITY
		if p >= 0:
			pg = _override_rot[p] if _has_override[p] == 1 else _global_rot[p]
		_override_rot[i] = (pg * local_abs).normalized()
		_has_override[i] = 1
	# optional wrist delta on the already IK-posed hand bone (hand-local axes)
	var wrist_arr: Array = src.get("wrist_deg", [0.0, 0.0, 0.0])
	var sides_to_apply: Array = ["l", "r"] if side == "" else [side]
	if wrist_arr.size() == 3:
		var wq: Quaternion = _euler_xyz_quat(float(wrist_arr[0]), float(wrist_arr[1]), float(wrist_arr[2]))
		if not wq.is_equal_approx(Quaternion.IDENTITY):
			for s_v in sides_to_apply:
				var hi: int = idx("hand_" + str(s_v))
				if hi < 0:
					continue
				var base_g: Quaternion = _override_rot[hi] if _has_override[hi] == 1 else _global_rot[hi]
				_override_rot[hi] = (base_g * wq).normalized()
				_has_override[hi] = 1
