extends Node3D

## Third-person WW1 soldier presentation: shared cached character GLB
## templates with distance LOD swap (LOD0 <=15 m, LOD1 <=35 m, LOD2 beyond),
## shared CC0 AnimationLibrary driven by an AnimationTree locomotion/crouch
## blend, cached low-poly weapon clone in the animated hands and a two-handed
## grip overlay (SoldierPoser arm IK) enabled only for nearby actors.
## Role/side presentation is visual-only: it drives stance/readability so
## riflemen, bombers, snipers, gunners, leaders and signallers read as
## distinct WW1 soldiers without changing deterministic combat rules.

const PoserScript = preload("res://lookdev/integrated_bay/soldier_poser.gd")
const CHEST_BONE := "spine_03"
const LOD2_ANIM_STEP := 1.0 / 18.0

const AIM_BASE_XF := {
	"smle_no1_mk3": {"euler_deg": Vector3(-2.0, 174.0, -4.0), "origin": Vector3(0.055, 1.405, 0.205)},
	"gewehr_98": {"euler_deg": Vector3(-2.0, 174.0, -3.0), "origin": Vector3(0.060, 1.390, 0.205)},
}
const CARRY_BASE_XF := {
	"smle_no1_mk3": {"euler_deg": Vector3(-10.0, 158.0, -8.0), "origin": Vector3(0.095, 1.245, 0.175)},
	"gewehr_98": {"euler_deg": Vector3(-10.0, 158.0, -8.0), "origin": Vector3(0.095, 1.235, 0.175)},
}

const ROLE_PRESENTATION := {
	"rifleman": {"crouch_bias": 0.0, "aim_bias": 0.0, "scan_deg": 8.0, "scan_speed": 0.55},
	"bomber": {"crouch_bias": -0.08, "aim_bias": -0.10, "scan_deg": 10.0, "scan_speed": 0.75},
	"sniper": {"crouch_bias": 0.18, "aim_bias": 0.18, "scan_deg": 4.0, "scan_speed": 0.35},
	"gunner": {"crouch_bias": 0.10, "aim_bias": 0.10, "scan_deg": 6.0, "scan_speed": 0.40},
	"leader": {"crouch_bias": -0.06, "aim_bias": -0.12, "scan_deg": 18.0, "scan_speed": 0.45},
	"signaller": {"crouch_bias": -0.04, "aim_bias": -0.10, "scan_deg": 14.0, "scan_speed": 0.50},
}
const SIDE_TINT := {
	"british": Color(1.0, 0.99, 0.95, 1.0),
	"british_commonwealth": Color(1.0, 0.99, 0.95, 1.0),
	"german": Color(0.93, 0.95, 0.98, 1.0),
	"german_empire": Color(0.93, 0.95, 0.98, 1.0),
}
const SIDE_ACCENT := {
	"british": Color(0.96, 0.93, 0.84, 1.0),
	"british_commonwealth": Color(0.96, 0.93, 0.84, 1.0),
	"german": Color(0.86, 0.90, 0.92, 1.0),
	"german_empire": Color(0.86, 0.90, 0.92, 1.0),
}

var faction_folder: String = "british"
var weapon_id: String = "smle_no1_mk3"
var role_id: String = "rifleman"
var side_id: String = ""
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
var _speed_vis: float = 0.0
var _crouch_vis: float = 0.0
var _aim_vis: float = 0.0
var _hit_react: float = 0.0
var _hit_yaw_kick: float = 0.0
var _hit_pitch_kick: float = 0.0
var _anim_accum: float = 0.0
var _overlay_global_rot: Array[Quaternion] = []
var _overlay_global_pos: Array[Vector3] = []
var _scan_t: float = 0.0
var _scan_offset_deg: float = 0.0
var _base_yaw_deg: float = 0.0
var _presentation_active: bool = true


func setup(
	p_faction_folder: String,
	p_weapon_id: String,
	p_library: AnimationLibrary,
	p_grip_doc: Dictionary,
	p_templates: Dictionary,
	p_lod: int,
	p_role_id: String = "rifleman",
	p_side_id: String = ""
) -> bool:
	faction_folder = p_faction_folder
	weapon_id = p_weapon_id
	role_id = p_role_id
	side_id = p_side_id if p_side_id != "" else p_faction_folder
	_library = p_library
	_grip_doc = p_grip_doc
	_templates = p_templates
	_load_weapon_fit()
	lod = clampi(p_lod, 0, 2)
	return _rebuild_model()


func configure_role(p_role_id: String, p_side_id: String = "") -> void:
	role_id = p_role_id
	if p_side_id != "":
		side_id = p_side_id


func role_presentation() -> Dictionary:
	return ROLE_PRESENTATION.get(role_id, ROLE_PRESENTATION["rifleman"]) as Dictionary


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


func _apply_side_tint(node: Node) -> void:
	var tint: Color = SIDE_TINT.get(side_id, SIDE_TINT.get(faction_folder, Color(1, 1, 1, 1))) as Color
	var accent: Color = SIDE_ACCENT.get(side_id, SIDE_ACCENT.get(faction_folder, tint)) as Color
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var mesh: Mesh = mi.mesh
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s)
				if mat == null:
					mat = mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var dup: BaseMaterial3D = (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					var c: Color = dup.albedo_color
					# Keep tint subtle and cohesive with overcast WW1 palette.
					dup.albedo_color = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a)
					# Slightly soften enemy/friendly separation without fake glow.
					dup.roughness = clampf(dup.roughness + (0.02 if accent.b > accent.r else 0.0), 0.0, 1.0)
					mi.set_surface_override_material(s, dup)
	for c in node.get_children():
		_apply_side_tint(c)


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
	_apply_side_tint(_char_root)
	_build_weapon()
	_build_animation()
	_apply_facing()
	_built = true
	_anim_accum = 0.0
	_overlay_global_rot.clear()
	_overlay_global_pos.clear()
	if dead:
		if _tree != null:
			_tree.active = false
		_finalized_death = false
		if _player != null:
			_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_player.play("death_front")
			_player.advance(minf(death_time, 2.4))
	else:
		_sync_visual_state(true)
		_apply_params()
		if _player != null:
			_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if _tree != null:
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
	rotation_degrees = Vector3(0.0, aim_yaw_deg + 180.0 + _hit_yaw_kick, 0.0)


func set_facing_yaw(p_aim_yaw_deg: float) -> void:
	aim_yaw_deg = fposmod(p_aim_yaw_deg, 360.0)
	_base_yaw_deg = aim_yaw_deg
	_apply_facing()


func set_base_facing_yaw(p_base_yaw_deg: float) -> void:
	_base_yaw_deg = fposmod(p_base_yaw_deg, 360.0)


func _base_weapon_xf() -> Transform3D:
	var aim_weight: float = clampf(_aim_vis, 0.0, 1.0)
	var carry_def: Dictionary = CARRY_BASE_XF.get(weapon_id, AIM_BASE_XF.get(weapon_id, {})) as Dictionary
	var aim_def: Dictionary = AIM_BASE_XF.get(weapon_id, CARRY_BASE_XF.get(weapon_id, {})) as Dictionary
	var carry_e: Vector3 = carry_def.get("euler_deg", Vector3.ZERO) as Vector3
	var aim_e: Vector3 = aim_def.get("euler_deg", carry_e) as Vector3
	var carry_pos: Vector3 = carry_def.get("origin", Vector3(0.1, 1.25, 0.18)) as Vector3
	var aim_pos: Vector3 = aim_def.get("origin", carry_pos) as Vector3
	var e: Vector3 = carry_e.lerp(aim_e, aim_weight)
	var pos: Vector3 = carry_pos.lerp(aim_pos, aim_weight)
	# Readability: keep the weapon clearly shouldered when aiming, and lower it
	# slightly while moving/suppressed so posture changes read at distance.
	pos += Vector3(0.0, -0.018 * clampf(_speed_vis, 0.0, 4.5) * (1.0 - 0.45 * aim_weight), 0.0)
	pos += Vector3(0.0, -0.012 * _hit_react, 0.010 * _hit_react)
	e.x += _hit_pitch_kick
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z))), pos)


func _apply_chest_delta(base_xf: Transform3D) -> Transform3D:
	if _skel == null or _chest_idx < 0:
		return base_xf
	var chest_pose: Transform3D = _skel.get_bone_global_pose(_chest_idx)
	var chest_rest: Transform3D = _skel.get_bone_global_rest(_chest_idx)
	return (chest_pose * chest_rest.affine_inverse()) * base_xf


func _role_crouch_target() -> float:
	var p: Dictionary = role_presentation()
	var bias: float = float(p.get("crouch_bias", 0.0))
	return clampf(crouch_blend + bias, 0.0, 1.0)


func _role_aim_target() -> float:
	var p: Dictionary = role_presentation()
	var bias: float = float(p.get("aim_bias", 0.0))
	var base: float = 1.0 if aim_mode else 0.0
	if not aim_mode and role_id == "sniper":
		base = 0.25
	elif not aim_mode and role_id in ["leader", "signaller", "bomber"]:
		base = 0.0
	return clampf(base + bias, 0.0, 1.0)


func _sync_visual_state(immediate: bool) -> void:
	var speed_target: float = clampf(speed, 0.0, 4.5)
	var crouch_target: float = _role_crouch_target()
	var aim_target: float = _role_aim_target()
	if immediate:
		_speed_vis = speed_target
		_crouch_vis = crouch_target
		_aim_vis = aim_target
		return
	_speed_vis = move_toward(_speed_vis, speed_target, 7.5 * get_process_delta_time())
	_crouch_vis = move_toward(_crouch_vis, crouch_target, 5.0 * get_process_delta_time())
	_aim_vis = move_toward(_aim_vis, aim_target, 6.0 * get_process_delta_time())


func _apply_params() -> void:
	if _tree == null:
		return
	var speed_for_anim: float = clampf(_speed_vis, 0.0, 4.5)
	var crouch_for_anim: float = clampf(_crouch_vis + _hit_react * 0.18, 0.0, 1.0)
	_tree.set("parameters/locomotion/blend_position", speed_for_anim)
	_tree.set("parameters/crouch/blend_position", minf(speed_for_anim, 1.5))
	_tree.set("parameters/crouch_blend/blend_amount", crouch_for_anim)


func set_state(p_speed: float, p_crouch: float, p_aim: bool = false) -> void:
	speed = maxf(0.0, p_speed)
	crouch_blend = clampf(p_crouch, 0.0, 1.0)
	aim_mode = p_aim


func set_presentation(active: bool) -> void:
	_presentation_active = active


func muzzle_world() -> Vector3:
	if _weapon_root != null and is_instance_valid(_weapon_root):
		return _weapon_root.global_transform * Vector3(0.0, 0.01, -0.62)
	return global_position + Vector3(0.0, 1.45, 0.0) + (-global_transform.basis.z) * 0.5


func hit_origin() -> Vector3:
	return global_position + Vector3(0.0, 0.72 - 0.30 * clampf(_crouch_vis, 0.0, 1.0), 0.0)


func kick_fire() -> void:
	_recoil = minf(1.0, _recoil + 0.78)
	_hit_yaw_kick = clampf(_hit_yaw_kick + randf_range(-1.2, 1.2), -10.0, 10.0)
	_hit_pitch_kick = minf(10.0, _hit_pitch_kick + 0.8)


func apply_hit_reaction(strength: float = 1.0, zone: String = "torso") -> void:
	if dead:
		return
	var amt: float = clampf(strength, 0.1, 2.5)
	_hit_react = minf(1.0, _hit_react + 0.42 * amt)
	_hit_yaw_kick = clampf(_hit_yaw_kick + randf_range(-6.5, 6.5) * amt, -10.0, 10.0)
	_hit_pitch_kick = minf(10.0, _hit_pitch_kick + (4.2 if zone == "head" else 2.4) * amt)
	_recoil = minf(1.0, _recoil + 0.16 * amt)


func advance_initial(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_sync_visual_state(true)
	_apply_params()
	_apply_facing()
	if _tree != null:
		_tree.advance(seconds)
		if _player != null:
			_player.advance(seconds)


func die() -> void:
	if dead:
		return
	dead = true
	death_time = 0.0
	_finalized_death = false
	_hit_react = 0.0
	_hit_yaw_kick = 0.0
	_hit_pitch_kick = 0.0
	_recoil = 0.0
	if _tree != null and _player != null:
		_tree.active = false
		if _library != null and _library.has_animation(StringName("death_front")):
			_player.play("death_front")
			_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _step_visual_state(dt: float) -> void:
	_speed_vis = move_toward(_speed_vis, clampf(speed, 0.0, 4.5), dt * (8.5 if speed > _speed_vis else 10.5))
	_crouch_vis = move_toward(_crouch_vis, _role_crouch_target(), dt * 5.5)
	var aim_target: float = _role_aim_target()
	_aim_vis = move_toward(_aim_vis, aim_target, dt * (7.5 if aim_target > _aim_vis else 5.0))
	_hit_react = maxf(0.0, _hit_react - dt * 2.8)
	_hit_yaw_kick = move_toward(_hit_yaw_kick, 0.0, dt * 18.0)
	_hit_pitch_kick = move_toward(_hit_pitch_kick, 0.0, dt * 24.0)
	_recoil = maxf(0.0, _recoil - dt * 8.5)


func _update_idle_scan(dt: float) -> void:
	if not _presentation_active or dead:
		return
	# Small role-specific scan when stationary and not actively aiming/firing hard.
	# Keeps trench garrisons alive/readable without gameplay impact.
	if speed > 0.15 or aim_mode:
		_scan_offset_deg = move_toward(_scan_offset_deg, 0.0, dt * 20.0)
		return
	var p: Dictionary = role_presentation()
	var scan_deg: float = float(p.get("scan_deg", 8.0))
	var scan_speed: float = float(p.get("scan_speed", 0.5))
	_scan_t += dt * scan_speed
	_scan_offset_deg = sin(_scan_t) * scan_deg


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
	_step_visual_state(dt)
	_update_idle_scan(dt)
	_apply_params()
	_apply_facing()
	var anim_dt: float = dt
	if lod >= 2:
		_anim_accum += dt
		if _anim_accum < LOD2_ANIM_STEP:
			# Keep distant actors cheap but still update weapon recoil/facing.
			_update_weapon_pose(false)
			return
		anim_dt = _anim_accum
		_anim_accum = 0.0
	_tree.advance(anim_dt)
	_update_weapon_pose(use_overlay and lod <= 1)


func _update_weapon_pose(use_overlay: bool) -> void:
	var wx: Transform3D = _apply_chest_delta(_base_weapon_xf())
	if _recoil > 0.0:
		wx.origin += Vector3(0.0, 0.008 * _recoil, 0.032 * _recoil)
		wx.basis = wx.basis * Basis(Vector3.RIGHT, deg_to_rad(6.0 * _recoil))
	if _hit_react > 0.0:
		wx.origin += Vector3(0.0, -0.010 * _hit_react, 0.012 * _hit_react)
	if _weapon_root != null:
		_weapon_root.transform = wx
	if use_overlay and _skel != null and lod <= 1:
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
	if _overlay_global_rot.size() != n:
		_overlay_global_rot.resize(n)
	if _overlay_global_pos.size() != n:
		_overlay_global_pos.resize(n)
	for i in range(n):
		var gp: Transform3D = _skel.get_bone_global_pose(i)
		_overlay_global_rot[i] = gp.basis.get_rotation_quaternion().normalized()
		_overlay_global_pos[i] = gp.origin
	_poser.reset()
	for i in range(n):
		_poser._override_rot[i] = _overlay_global_rot[i]
		_poser._has_override[i] = 1
		var p: int = _poser._parent[i]
		var without: Vector3
		if p < 0:
			without = _poser._rest_local_origin[i]
		else:
			without = _overlay_global_pos[p] + _overlay_global_rot[p] * _poser._rest_local_origin[i]
		_poser._world_offset[i] = _overlay_global_pos[i] - without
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
