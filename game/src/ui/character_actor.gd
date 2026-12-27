class_name CharacterActor
extends Node3D

## Mission- and showroom-ready adapter for a rigged PBR character GLB.
## Wraps a normalized character model (Y-up, feet at local origin, 1.8 m
## default height) and exposes deterministic animation sampling, smooth
## locomotion blending and two-bone arm IK for weapon holding.

const WALK_CLIP: String = "walk"
const RUN_CLIP: String = "run"
const IDLE_HOLD_TIME: float = 0.0
const MOVE_SPEED_THRESHOLD: float = 0.15
const RUN_SPEED_THRESHOLD: float = 2.8
const WALK_NOMINAL_SPEED: float = 1.7
const RUN_NOMINAL_SPEED: float = 3.6
const WALK_RUN_BLEND_START: float = 2.2
const WALK_RUN_BLEND_END: float = 3.4
const MOVE_BLEND_RATE: float = 6.5
const RUN_BLEND_RATE: float = 5.0
const SAMPLE_BONES: Array[String] = [
	"Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
	"Spine02", "Spine01", "Spine", "LeftShoulder", "LeftArm", "LeftForeArm",
	"LeftHand", "neck", "Head", "head_end", "headfront",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
]

var asset_id: String = ""
var animation_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var mesh_instance: MeshInstance3D = null
var source_height_m: float = 0.0
var applied_scale: float = 1.0
var model_root: Node3D = null
var current_clip: String = ""
var material_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
var wetness: float = 0.0
var last_right_ik_error: float = 0.0
var last_left_ik_error: float = 0.0

var _bone_chains: Array = []

var _time: float = 0.0
var _clip_tracks: Dictionary = {}
var _sampler_ready: bool = false
var _move_weight: float = 0.0
var _run_weight: float = 0.0
var _stride_distance: float = 0.0
var _bone_cache: Dictionary = {}
var _arm_cache: Dictionary = {}
var _sample_rot: Array[Quaternion] = []
var _sample_pos: Array[Vector3] = []
var _sample_scale: Array[Vector3] = []
var _tmp_rot: Array[Quaternion] = []
var _tmp_pos: Array[Vector3] = []
var _tmp_scale: Array[Vector3] = []


func setup(
	p_asset_id: String,
	target_height: float = CharacterAssetLibrary.DEFAULT_HEIGHT_M,
	initial_clip: String = WALK_CLIP
) -> bool:
	clear()
	var rig := CharacterAssetLibrary.spawn_character(p_asset_id, target_height, initial_clip, IDLE_HOLD_TIME)
	if rig.is_empty():
		return false
	asset_id = p_asset_id
	model_root = rig.get("root") as Node3D
	skeleton = rig.get("skeleton") as Skeleton3D
	animation_player = rig.get("animation_player") as AnimationPlayer
	mesh_instance = rig.get("mesh") as MeshInstance3D
	source_height_m = float(rig.get("source_height_m", target_height))
	applied_scale = float(rig.get("scale", 1.0))
	if model_root == null or skeleton == null or animation_player == null or mesh_instance == null:
		clear()
		return false
	current_clip = str(rig.get("clip", ""))
	add_child(model_root)
	_build_sampler_cache()
	return true


func clear() -> void:
	if model_root != null:
		if model_root.get_parent() != null:
			model_root.get_parent().remove_child(model_root)
		model_root.free()
	model_root = null
	skeleton = null
	animation_player = null
	mesh_instance = null
	asset_id = ""
	current_clip = ""
	_time = 0.0
	source_height_m = 0.0
	applied_scale = 1.0
	material_tint = Color(1.0, 1.0, 1.0, 1.0)
	wetness = 0.0
	_clip_tracks.clear()
	_sampler_ready = false
	_move_weight = 0.0
	_run_weight = 0.0
	_stride_distance = 0.0
	_bone_cache.clear()
	_arm_cache.clear()
	_bone_chains.clear()
	last_right_ik_error = 0.0
	last_left_ik_error = 0.0
	_sample_rot.clear()
	_sample_pos.clear()
	_sample_scale.clear()
	_tmp_rot.clear()
	_tmp_pos.clear()
	_tmp_scale.clear()


func is_valid_actor() -> bool:
	return animation_player != null and skeleton != null and mesh_instance != null


func get_clip_names() -> Array[String]:
	var names: Array[String] = []
	if animation_player == null:
		return names
	for name in animation_player.get_animation_list():
		names.append(str(name))
	return names


func has_clip(clip_name: String) -> bool:
	return animation_player != null and animation_player.has_animation(clip_name)


func set_tint(tint: Color, p_wetness: float = 0.0) -> int:
	material_tint = tint
	wetness = p_wetness
	return CharacterAssetLibrary.apply_material(mesh_instance, tint, p_wetness)


func show_animation(clip_name: String, time: float = 0.0) -> void:
	if animation_player == null:
		return
	var resolved := clip_name
	var seek_time := time
	if resolved == "idle":
		resolved = WALK_CLIP
		seek_time = IDLE_HOLD_TIME
	if not animation_player.has_animation(resolved):
		resolved = WALK_CLIP if animation_player.has_animation(WALK_CLIP) else ""
	if resolved == "":
		return
	var anim := animation_player.get_animation(resolved)
	if anim == null:
		return
	if current_clip != resolved:
		animation_player.play(resolved)
		current_clip = resolved
	var length := anim.length
	var wrapped := fposmod(seek_time, length) if length > 0.0 else 0.0
	animation_player.seek(wrapped, true)
	if animation_player.is_playing():
		animation_player.pause()
	_time = wrapped


func advance_showcase(delta: float, clip_name: String = WALK_CLIP) -> void:
	if clip_name == "idle":
		show_animation("idle", 0.0)
		return
	if not has_clip(clip_name):
		clip_name = WALK_CLIP
	var anim := animation_player.get_animation(clip_name) if animation_player != null else null
	var length := anim.length if anim != null else 0.0
	if length <= 0.0:
		show_animation(clip_name, 0.0)
		return
	_time = fposmod(_time + delta, length)
	show_animation(clip_name, _time)


func pose_locomotion(anim_t: float, speed: float) -> void:
	if animation_player == null:
		return
	if speed > MOVE_SPEED_THRESHOLD:
		var clip := RUN_CLIP if speed >= RUN_SPEED_THRESHOLD else WALK_CLIP
		if not has_clip(clip):
			clip = WALK_CLIP
		var nominal := RUN_NOMINAL_SPEED if clip == RUN_CLIP else WALK_NOMINAL_SPEED
		var rate := clampf(speed / nominal, 0.6, 1.45)
		if _sampler_ready and has_clip(clip):
			_move_weight = 1.0
			_run_weight = 1.0 if clip == RUN_CLIP else 0.0
			var length := _clip_length(clip)
			var wrapped := fposmod(anim_t * rate, length) if length > 0.0 else 0.0
			_apply_blended_pose(wrapped, wrapped, 0.0, 1.0, _run_weight)
			current_clip = clip
			_time = wrapped
		else:
			show_animation(clip, anim_t * rate)
	else:
		_move_weight = 0.0
		_run_weight = 0.0
		if _sampler_ready and has_clip(WALK_CLIP):
			_apply_blended_pose(0.0, 0.0, 1.0, 0.0, 0.0)
			current_clip = WALK_CLIP
			_time = 0.0
		else:
			show_animation("idle", 0.0)


func advance_locomotion(delta: float, speed: float, distance_moved: float) -> void:
	if not _sampler_ready or skeleton == null:
		return
	var dt := maxf(0.0, delta)
	var spd := maxf(0.0, speed)
	var moving := spd > MOVE_SPEED_THRESHOLD
	_move_weight = move_toward(_move_weight, 1.0 if moving else 0.0, MOVE_BLEND_RATE * dt)
	var run_target := 0.0
	if spd > WALK_RUN_BLEND_START:
		run_target = clampf((spd - WALK_RUN_BLEND_START) / maxf(0.01, WALK_RUN_BLEND_END - WALK_RUN_BLEND_START), 0.0, 1.0)
	_run_weight = move_toward(_run_weight, run_target, RUN_BLEND_RATE * dt)
	_stride_distance += maxf(0.0, distance_moved)
	var walk_len := _clip_length(WALK_CLIP)
	var run_len := _clip_length(RUN_CLIP)
	var walk_time := 0.0
	if walk_len > 0.0:
		var walk_stride := WALK_NOMINAL_SPEED * walk_len
		walk_time = fposmod(_stride_distance / maxf(0.01, walk_stride), walk_len)
	var run_time := 0.0
	if run_len > 0.0:
		var run_stride := RUN_NOMINAL_SPEED * run_len
		run_time = fposmod(_stride_distance / maxf(0.01, run_stride), run_len)
	var idle_weight := clampf(1.0 - _move_weight, 0.0, 1.0)
	var run_weight := clampf(_move_weight * _run_weight, 0.0, 1.0)
	var walk_weight := clampf(_move_weight - run_weight, 0.0, 1.0)
	_apply_blended_pose(walk_time, run_time, idle_weight, walk_weight, run_weight)
	current_clip = RUN_CLIP if _run_weight >= 0.5 and moving else WALK_CLIP
	if not moving and _move_weight <= 0.001:
		_time = 0.0
	else:
		_time = run_time if current_clip == RUN_CLIP else walk_time


func get_current_time() -> float:
	return _time


func get_stride_distance() -> float:
	return _stride_distance


func apply_weapon_hold(
	ancestor: Node3D,
	right_hand_target: Vector3,
	left_hand_target: Vector3,
	right_elbow_hint: Vector3 = Vector3(-0.8, -0.5, -0.2),
	left_elbow_hint: Vector3 = Vector3(0.8, -0.5, -0.2)
) -> Dictionary:
	var ok := _apply_weapon_hold_core(
		ancestor, right_hand_target, left_hand_target, right_elbow_hint, left_elbow_hint,
		Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO
	)
	return {"ok": ok, "right_error": last_right_ik_error, "left_error": last_left_ik_error}


func pose_weapon_hold(
	ancestor: Node3D,
	right_hand_target: Vector3,
	left_hand_target: Vector3,
	right_elbow_hint: Vector3,
	left_elbow_hint: Vector3,
	right_fingers: Vector3 = Vector3.ZERO,
	right_palm: Vector3 = Vector3.ZERO,
	left_fingers: Vector3 = Vector3.ZERO,
	left_palm: Vector3 = Vector3.ZERO
) -> void:
	_apply_weapon_hold_core(
		ancestor, right_hand_target, left_hand_target, right_elbow_hint, left_elbow_hint,
		right_fingers, right_palm, left_fingers, left_palm
	)


func _apply_weapon_hold_core(
	ancestor: Node3D,
	right_hand_target: Vector3,
	left_hand_target: Vector3,
	right_elbow_hint: Vector3,
	left_elbow_hint: Vector3,
	right_fingers: Vector3,
	right_palm: Vector3,
	left_fingers: Vector3,
	left_palm: Vector3
) -> bool:
	last_right_ik_error = 0.0
	last_left_ik_error = 0.0
	if not is_valid_actor() or ancestor == null:
		return false
	var to_ancestor := CharacterAssetLibrary.transform_in_space(skeleton, ancestor)
	if to_ancestor.origin == Vector3.ZERO and skeleton.get_parent() != ancestor:
		# Identity transforms are valid for real models; only reject when the
		# skeleton is not actually parented under the requested ancestor.
		var probe: Node = skeleton
		var found := false
		while probe != null:
			if probe == ancestor:
				found = true
				break
			probe = probe.get_parent()
		if not found:
			return false
	var inverse := to_ancestor.affine_inverse()
	var right_target_skel: Vector3 = inverse * right_hand_target
	var left_target_skel: Vector3 = inverse * left_hand_target
	last_right_ik_error = _solve_arm_ik(
		"RightArm", "RightForeArm", "RightHand",
		right_target_skel, inverse.basis * right_elbow_hint
	)
	last_left_ik_error = _solve_arm_ik(
		"LeftArm", "LeftForeArm", "LeftHand",
		left_target_skel, inverse.basis * left_elbow_hint
	)
	if right_fingers != Vector3.ZERO and right_palm != Vector3.ZERO:
		_orient_hand_bone(to_ancestor, "RightHand", right_fingers, right_palm, 1.0)
	if left_fingers != Vector3.ZERO and left_palm != Vector3.ZERO:
		_orient_hand_bone(to_ancestor, "LeftHand", left_fingers, left_palm, -1.0)
	if skeleton.has_method("force_update_all_bone_transforms"):
		skeleton.call("force_update_all_bone_transforms")
	return true


func _orient_hand_bone(
	to_ancestor: Transform3D,
	hand_name: String,
	fingers_ancestor: Vector3,
	palm_ancestor: Vector3,
	palm_side: float
) -> void:
	if skeleton == null:
		return
	var hand_idx := skeleton.find_bone(hand_name)
	if hand_idx < 0:
		return
	var inv_basis := to_ancestor.basis.inverse()
	var df := inv_basis * fingers_ancestor
	if df.length() < 0.0001:
		return
	df = df.normalized()
	var dn := inv_basis * palm_ancestor
	dn = dn - df * dn.dot(df)
	if dn.length() < 0.0001:
		dn = df.cross(Vector3.UP)
		if dn.length() < 0.0001:
			dn = df.cross(Vector3.RIGHT)
	if dn.length() < 0.0001:
		return
	dn = dn.normalized()
	var dt := df.cross(dn)
	var rest_f := Vector3(0.0, -1.0, 0.0)
	var rest_n := Vector3(palm_side, 0.0, 0.0)
	var rest_t := rest_f.cross(rest_n)
	var m_rest := Basis(rest_t, rest_f, rest_n)
	var m_des := Basis(dt, df, dn)
	var q := m_des * m_rest.transposed()
	var h_rest_basis := skeleton.get_bone_global_rest(hand_idx).basis
	var new_basis := q * h_rest_basis
	var parent_idx := skeleton.get_bone_parent(hand_idx)
	var parent_global := _bone_global_fast(parent_idx)
	var local_basis := parent_global.basis.inverse() * new_basis
	skeleton.set_bone_pose_rotation(hand_idx, local_basis.orthonormalized().get_rotation_quaternion())


func _bone_global_fast(bone_idx: int) -> Transform3D:
	if skeleton == null or bone_idx < 0 or bone_idx >= skeleton.get_bone_count():
		return Transform3D.IDENTITY
	if _bone_chains.size() == skeleton.get_bone_count():
		var chain: Array = _bone_chains[bone_idx]
		var result := Transform3D.IDENTITY
		for i in range(chain.size()):
			var idx: int = chain[i]
			result = result * CharacterAssetLibrary.bone_local_pose(skeleton, idx)
		return result
	return CharacterAssetLibrary.bone_pose_global(skeleton, bone_idx)


func _solve_arm_ik(
	arm_bone: String,
	fore_bone: String,
	hand_bone: String,
	target_skel: Vector3,
	elbow_hint_skel: Vector3
) -> float:
	var arm_idx := skeleton.find_bone(arm_bone)
	var fore_idx := skeleton.find_bone(fore_bone)
	var hand_idx := skeleton.find_bone(hand_bone)
	if arm_idx < 0 or fore_idx < 0 or hand_idx < 0:
		return 0.0
	var arm_global := _bone_global_fast(arm_idx)
	var fore_global := _bone_global_fast(fore_idx)
	var hand_global := _bone_global_fast(hand_idx)
	var shoulder := arm_global.origin
	var elbow_now := fore_global.origin
	var wrist_now := hand_global.origin
	var upper_len := elbow_now.distance_to(shoulder)
	var lower_len := wrist_now.distance_to(elbow_now)
	if upper_len < 0.0001 or lower_len < 0.0001:
		return 0.0
	var to_target := target_skel - shoulder
	var target_dist := to_target.length()
	if target_dist < 0.0001:
		to_target = Vector3.DOWN
		target_dist = 0.0001
	var dir := to_target / target_dist
	var clamped_dist := clampf(target_dist, absf(upper_len - lower_len) + 0.0001, upper_len + lower_len - 0.0001)
	var along := (upper_len * upper_len - lower_len * lower_len + clamped_dist * clamped_dist) / (2.0 * clamped_dist)
	var height_sq := maxf(0.0, upper_len * upper_len - along * along)
	var height := sqrt(height_sq)
	var hint := elbow_hint_skel
	if hint.length() < 0.0001:
		hint = Vector3(-1.0, -0.6, -0.2)
	hint = hint.normalized()
	var bend := hint - dir * hint.dot(dir)
	if bend.length() < 0.001:
		bend = dir.cross(Vector3.UP)
		if bend.length() < 0.001:
			bend = dir.cross(Vector3.RIGHT)
	bend = bend.normalized()
	var elbow := shoulder + dir * along + bend * height
	var new_wrist := shoulder + dir * clamped_dist
	var arm_parent_global := _bone_global_fast(skeleton.get_bone_parent(arm_idx))
	var upper_local := skeleton.get_bone_pose_position(fore_idx)
	var upper_dir_local := upper_local.normalized()
	if upper_dir_local.length() < 0.001:
		upper_dir_local = Vector3.UP
	var arm_cur_dir := (arm_global.basis * upper_dir_local).normalized()
	var arm_des_dir := (elbow - shoulder).normalized()
	var arm_new_basis := _rotate_bone_basis(arm_global.basis, arm_cur_dir, arm_des_dir)
	var arm_local_basis := arm_parent_global.basis.inverse() * arm_new_basis
	skeleton.set_bone_pose_rotation(arm_idx, arm_local_basis.orthonormalized().get_rotation_quaternion())
	var arm_new_global := Transform3D(arm_new_basis.orthonormalized(), shoulder)
	var fore_local_pose := CharacterAssetLibrary.bone_local_pose(skeleton, fore_idx)
	var fore_global_after_arm := arm_new_global * fore_local_pose
	var lower_local := skeleton.get_bone_pose_position(hand_idx)
	var lower_dir_local := lower_local.normalized()
	if lower_dir_local.length() < 0.001:
		lower_dir_local = Vector3.UP
	var fore_cur_dir := (fore_global_after_arm.basis * lower_dir_local).normalized()
	var fore_des_dir := (new_wrist - elbow).normalized()
	var fore_new_basis := _rotate_bone_basis(fore_global_after_arm.basis, fore_cur_dir, fore_des_dir)
	var fore_local_basis := arm_new_global.basis.inverse() * fore_new_basis
	skeleton.set_bone_pose_rotation(fore_idx, fore_local_basis.orthonormalized().get_rotation_quaternion())
	return new_wrist.distance_to(target_skel) + absf(target_dist - clamped_dist)


func _rotate_bone_basis(current_basis: Basis, from_dir: Vector3, to_dir: Vector3) -> Basis:
	var from_n := from_dir.normalized()
	var to_n := to_dir.normalized()
	if from_n.length() < 0.001 or to_n.length() < 0.001:
		return current_basis
	var dot := clampf(from_n.dot(to_n), -1.0, 1.0)
	if dot > 0.9999:
		return current_basis.orthonormalized()
	var quat := Quaternion.IDENTITY
	if dot < -0.9999:
		var axis := from_n.cross(Vector3.UP)
		if axis.length() < 0.001:
			axis = from_n.cross(Vector3.RIGHT)
		quat = Quaternion(axis.normalized(), PI)
	else:
		quat = Quaternion(from_n, to_n)
	return (Basis(quat) * current_basis).orthonormalized()


func _build_sampler_cache() -> void:
	_clip_tracks.clear()
	_bone_cache.clear()
	_arm_cache.clear()
	_sampler_ready = false
	if animation_player == null or skeleton == null:
		return
	var bone_count := skeleton.get_bone_count()
	_sample_rot.resize(bone_count)
	_sample_pos.resize(bone_count)
	_sample_scale.resize(bone_count)
	_tmp_rot.resize(bone_count)
	_tmp_pos.resize(bone_count)
	_tmp_scale.resize(bone_count)
	_bone_chains.clear()
	for i in range(bone_count):
		var chain: Array[int] = []
		var walk := i
		while walk >= 0:
			chain.append(walk)
			walk = skeleton.get_bone_parent(walk)
		chain.reverse()
		_bone_chains.append(chain)
	for i in range(bone_count):
		var rest := skeleton.get_bone_rest(i)
		var rest_basis := rest.basis
		_sample_rot[i] = rest_basis.get_rotation_quaternion()
		_sample_pos[i] = rest.origin
		_sample_scale[i] = rest_basis.get_scale()
	for bone_name in SAMPLE_BONES:
		_bone_cache[bone_name] = skeleton.find_bone(bone_name)
	for clip in [WALK_CLIP, RUN_CLIP]:
		if not animation_player.has_animation(clip):
			continue
		var anim := animation_player.get_animation(clip)
		if anim == null:
			continue
		var entry := {
			"length": anim.length,
			"rot": {},
			"pos": {},
			"scale": {},
		}
		for track_idx in range(anim.get_track_count()):
			var raw_path := str(anim.track_get_path(track_idx))
			var colon := raw_path.find(":")
			if colon < 0:
				continue
			var bone_name := raw_path.substr(colon + 1)
			var bone_idx := skeleton.find_bone(bone_name)
			if bone_idx < 0:
				continue
			var track_type := anim.track_get_type(track_idx)
			if track_type == Animation.TYPE_ROTATION_3D:
				(entry["rot"] as Dictionary)[bone_idx] = track_idx
			elif track_type == Animation.TYPE_POSITION_3D:
				(entry["pos"] as Dictionary)[bone_idx] = track_idx
			elif track_type == Animation.TYPE_SCALE_3D:
				(entry["scale"] as Dictionary)[bone_idx] = track_idx
		_clip_tracks[clip] = entry
	_sampler_ready = _clip_tracks.has(WALK_CLIP)


func _clip_length(clip: String) -> float:
	var entry: Dictionary = _clip_tracks.get(clip, {})
	return float(entry.get("length", 0.0))


func _sample_clip(
	clip: String,
	time: float,
	out_rot: Array[Quaternion],
	out_pos: Array[Vector3],
	out_scale: Array[Vector3]
) -> void:
	var bone_count := skeleton.get_bone_count()
	for i in range(bone_count):
		var rest := skeleton.get_bone_rest(i)
		var rest_basis := rest.basis
		out_rot[i] = rest_basis.get_rotation_quaternion()
		out_pos[i] = rest.origin
		out_scale[i] = rest_basis.get_scale()
	if not _clip_tracks.has(clip) or animation_player == null:
		return
	var entry: Dictionary = _clip_tracks[clip]
	var anim := animation_player.get_animation(clip)
	if anim == null:
		return
	var length := float(entry.get("length", 0.0))
	var sample_time := fposmod(time, length) if length > 0.0 else 0.0
	var rot_map: Dictionary = entry.get("rot", {})
	for raw_idx in rot_map.keys():
		var bone_idx := int(raw_idx)
		if bone_idx < 0 or bone_idx >= bone_count:
			continue
		var raw_value: Variant = anim.rotation_track_interpolate(int(rot_map[raw_idx]), sample_time)
		if raw_value is Quaternion:
			out_rot[bone_idx] = (raw_value as Quaternion).normalized()
		elif raw_value is Basis:
			out_rot[bone_idx] = (raw_value as Basis).get_rotation_quaternion()
	var pos_map: Dictionary = entry.get("pos", {})
	for raw_idx in pos_map.keys():
		var bone_idx := int(raw_idx)
		if bone_idx < 0 or bone_idx >= bone_count:
			continue
		var raw_value: Variant = anim.position_track_interpolate(int(pos_map[raw_idx]), sample_time)
		if raw_value is Vector3:
			out_pos[bone_idx] = raw_value as Vector3
	var scale_map: Dictionary = entry.get("scale", {})
	for raw_idx in scale_map.keys():
		var bone_idx := int(raw_idx)
		if bone_idx < 0 or bone_idx >= bone_count:
			continue
		var raw_value: Variant = anim.scale_track_interpolate(int(scale_map[raw_idx]), sample_time)
		if raw_value is Vector3:
			out_scale[bone_idx] = raw_value as Vector3


func _apply_blended_pose(
	walk_time: float,
	run_time: float,
	idle_weight: float,
	walk_weight: float,
	run_weight: float
) -> void:
	if skeleton == null or not _sampler_ready:
		return
	var bone_count := skeleton.get_bone_count()
	_sample_clip(WALK_CLIP, walk_time, _sample_rot, _sample_pos, _sample_scale)
	var walk_w := clampf(walk_weight, 0.0, 1.0)
	var run_w := clampf(run_weight, 0.0, 1.0)
	var idle_w := clampf(idle_weight, 0.0, 1.0)
	if idle_w > 0.999 and walk_w <= 0.001 and run_w <= 0.001:
		_sample_clip(WALK_CLIP, 0.0, _tmp_rot, _tmp_pos, _tmp_scale)
		for i in range(bone_count):
			skeleton.set_bone_pose_rotation(i, _tmp_rot[i])
			skeleton.set_bone_pose_position(i, _tmp_pos[i])
			skeleton.set_bone_pose_scale(i, _tmp_scale[i])
		return
	var idle_rot: Array[Quaternion] = []
	var idle_pos: Array[Vector3] = []
	var idle_scale: Array[Vector3] = []
	idle_rot.resize(bone_count)
	idle_pos.resize(bone_count)
	idle_scale.resize(bone_count)
	_sample_clip(WALK_CLIP, 0.0, idle_rot, idle_pos, idle_scale)
	var run_rot: Array[Quaternion] = []
	var run_pos: Array[Vector3] = []
	var run_scale: Array[Vector3] = []
	if run_w > 0.001 and _clip_tracks.has(RUN_CLIP):
		run_rot.resize(bone_count)
		run_pos.resize(bone_count)
		run_scale.resize(bone_count)
		_sample_clip(RUN_CLIP, run_time, run_rot, run_pos, run_scale)
	for i in range(bone_count):
		var final_rot: Quaternion = idle_rot[i]
		var final_pos: Vector3 = idle_pos[i]
		var final_scale: Vector3 = idle_scale[i]
		var total_w := idle_w + walk_w + run_w
		if total_w <= 0.0001:
			final_rot = _sample_rot[i]
			final_pos = _sample_pos[i]
			final_scale = _sample_scale[i]
		else:
			final_rot = Quaternion.IDENTITY
			var acc := Quaternion(0.0, 0.0, 0.0, 0.0)
			var first := true
			if idle_w > 0.0001:
				acc = idle_rot[i]
				first = false
			if walk_w > 0.0001:
				if first:
					acc = _sample_rot[i]
					first = false
				else:
					acc = acc.slerp(_sample_rot[i], walk_w / maxf(0.0001, (idle_w + walk_w)))
			if run_w > 0.0001 and run_rot.size() == bone_count:
				var prior_w := idle_w + walk_w
				if first:
					acc = run_rot[i]
					first = false
				else:
					acc = acc.slerp(run_rot[i], run_w / maxf(0.0001, prior_w + run_w))
			final_rot = acc.normalized() if not first else idle_rot[i]
			final_pos = (idle_pos[i] * idle_w + _sample_pos[i] * walk_w + (run_pos[i] if run_pos.size() == bone_count else idle_pos[i]) * run_w) / total_w
			final_scale = (idle_scale[i] * idle_w + _sample_scale[i] * walk_w + (run_scale[i] if run_scale.size() == bone_count else idle_scale[i]) * run_w) / total_w
		skeleton.set_bone_pose_rotation(i, final_rot)
		skeleton.set_bone_pose_position(i, final_pos)
		skeleton.set_bone_pose_scale(i, final_scale)
