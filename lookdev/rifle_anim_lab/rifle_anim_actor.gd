extends Node3D

## Third-person WW1 rifle combat animation actor for the Rifle Animation Lab.
## Plays the committed ww1_rifle_combat_library.res through an AnimationTree
## (BlendSpace1D aim idle/walk/jog + crouch blend + full-body action one-shots),
## attaches the actual SMLE/Gewehr 98 GLB under the clip-baked WeaponAttach node,
## and applies the manifest part/event schedules to Bolt/Trigger/Magazine/Clip.
## No per-frame IK or pose copying: animation playback and blending are C++.

const CHAR_DIR := "res://game/assets/eras/ww1/characters/"
const WEAPON_DIR := "res://game/assets/eras/ww1/weapons/"
const GRIP_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"

const ACTION_GROUPS: Array[String] = [
	"rifle_fire_recoil", "rifle_bolt_cycle", "rifle_reload",
	"rifle_hit_flinch", "rifle_bayonet_thrust", "rifle_death_fall",
]
const PROBE_BONES: Array[String] = [
	"pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
	"thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r",
	"upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r",
	"index_01_l", "index_01_r", "thumb_01_r",
]

var faction: String = "british"
var weapon_id: String = "smle_no1_mk3"
var lod: int = 0
var speed: float = 0.0
var crouch_blend: float = 0.0
var library: AnimationLibrary
var manifest: Dictionary = {}
var grip_doc: Dictionary = {}
var char_root: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var tree: AnimationTree
var weapon_attach: Node3D
var weapon_scene: Node3D
var bolt_node: Node3D
var trigger_node: Node3D
var mag_node: Node3D
var sling_node: Node3D
var clip_prop: Node3D
var clip_round_nodes: Array[MeshInstance3D] = []
var fresh_mag_node: MeshInstance3D
var flash_root: Node3D
var flash_light: OmniLight3D

var action_group: String = ""
var action_clip: String = ""
var action_time: float = 0.0
var action_duration: float = 0.0
var action_active: bool = false
var action_events: Array = []
var event_cursor: int = 0
var emitted_events: Array = []
var _request_clear: bool = false
var _blend_dirty: bool = true
var _death_frozen: bool = false
var _action_clip_node: AnimationNodeAnimation
var _action_oneshot: AnimationNodeOneShot

var bone_index: Dictionary = {}
var hand_fit: Dictionary = {}
var weapon_part_rest: Dictionary = {}
var weapon_sockets_local: Dictionary = {}
var _skel_rel_char: Transform3D = Transform3D.IDENTITY
var _group_clips: Dictionary = {}
var _clips: Dictionary = {}
var _loaded: bool = false
var _flash_t: float = 0.0
var _max_grip_error_logged: float = 0.0


func setup(p_faction: String, p_weapon_id: String, p_lod: int, p_library: AnimationLibrary, p_manifest: Dictionary) -> bool:
	faction = p_faction
	weapon_id = p_weapon_id
	lod = p_lod
	library = p_library
	manifest = p_manifest
	_clips = manifest.get("clips", {}) as Dictionary
	_group_clips = manifest.get("variant_groups", {}) as Dictionary
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRIP_PATH))
	if not (parsed is Dictionary):
		push_error("rifle lab: grip_poses.json missing")
		return false
	grip_doc = parsed as Dictionary
	_load_hand_fit()
	if not _build_character():
		return false
	if not _build_weapon():
		return false
	if not _build_animation():
		return false
	_loaded = true
	return true


func _load_hand_fit() -> void:
	var wf: Dictionary = grip_doc.get("weapon_fit", {}) as Dictionary
	var wd: Dictionary = wf.get(weapon_id, {}) as Dictionary
	for side in ["right", "left"]:
		var e: Dictionary = wd.get(side, {}) as Dictionary
		var wp: Array = e.get("wrist_pos_m", [0.0, 0.0, 0.0]) as Array
		var hr: Array = e.get("hand_rot_quat_xyzw", [0.0, 0.0, 0.0, 1.0]) as Array
		hand_fit[side] = {
			"wrist": Vector3(float(wp[0]), float(wp[1]), float(wp[2])),
			"quat": Quaternion(float(hr[0]), float(hr[1]), float(hr[2]), float(hr[3])).normalized(),
		}


func _load_glb(res_path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(res_path), st)
	if err != OK:
		push_error("rifle lab GLB load failed %s (%d)" % [res_path, err])
		return null
	return doc.generate_scene(st) as Node3D


func _find_node_of(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var r := _find_node_of(c, cls)
		if r != null:
			return r
	return null


func _xf_rel(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _build_character() -> bool:
	var cpath := "%s%s/%s_rifleman_lod%d.glb" % [CHAR_DIR, faction, faction, lod]
	char_root = _load_glb(cpath)
	if char_root == null:
		return false
	char_root.name = "Character"
	add_child(char_root)
	_sanitize_character_weights(char_root)
	var sk := _find_node_of(char_root, "Skeleton3D")
	if sk == null:
		push_error("rifle lab: no Skeleton3D in %s" % cpath)
		return false
	skel = sk as Skeleton3D
	_skel_rel_char = _xf_rel(skel, char_root)
	for i in range(skel.get_bone_count()):
		bone_index[skel.get_bone_name(i)] = i
	return true


func _sanitize_character_weights(scene: Node3D) -> void:
	# Lab-only skinning workaround carried over from the Integrated Bay: remap
	# gear vertices partly weighted to arm bones onto the torso and cut uniform
	# triangles bridging torso and arm weights (prevents stretched sheets when
	# the arms are raised to shoulder the rifle). Upstream GLB weight fix pending.
	var sk := _find_node_of(scene, "Skeleton3D") as Skeleton3D
	if sk == null:
		return
	var arm_chain: Dictionary = {}
	for nm in ["clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]:
		var bi: int = sk.find_bone(nm)
		if bi >= 0:
			arm_chain[bi] = true
	for bn in ["thumb", "index", "middle", "ring", "pinky"]:
		for seg in ["01", "02", "03"]:
			for side in ["l", "r"]:
				var fi: int = sk.find_bone("%s_%s_%s" % [bn, seg, side])
				if fi >= 0:
					arm_chain[fi] = true
	var gear_arm_bones: Dictionary = arm_chain.duplicate()
	for cl in ["clavicle_l", "clavicle_r"]:
		var ci: int = sk.find_bone(cl)
		if ci >= 0:
			gear_arm_bones.erase(ci)
	var spine_03: int = sk.find_bone("spine_03")
	var spine_01: int = sk.find_bone("spine_01")
	if spine_03 < 0 or spine_01 < 0:
		return
	var stack: Array = [scene]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if not (nd is MeshInstance3D):
			continue
		var mi: MeshInstance3D = nd as MeshInstance3D
		if mi.mesh == null:
			continue
		var changed_surfaces: Dictionary = {}
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.mesh.surface_get_material(s)
			var mname: String = mat.resource_name.to_lower() if mat != null else ""
			if mname.contains("gear"):
				var arr: Array = mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var any_change := false
				for i in range(verts.size()):
					var arm_total := 0.0
					var non_arm_total := 0.0
					for k in range(4):
						var b: int = bones[i * 4 + k]
						var w: float = weights[i * 4 + k]
						if w <= 0.0:
							continue
						if gear_arm_bones.has(b):
							arm_total += w
						else:
							non_arm_total += w
					if arm_total <= 0.0:
						continue
					any_change = true
					if non_arm_total <= 0.0:
						var y: float = verts[i].y
						var target: int = spine_03 if y > 1.05 else spine_01
						bones[i * 4] = target
						bones[i * 4 + 1] = 0
						bones[i * 4 + 2] = 0
						bones[i * 4 + 3] = 0
						weights[i * 4] = 1.0
						weights[i * 4 + 1] = 0.0
						weights[i * 4 + 2] = 0.0
						weights[i * 4 + 3] = 0.0
						continue
					var scale: float = 1.0 / non_arm_total
					for k in range(4):
						var b2: int = bones[i * 4 + k]
						var w2: float = weights[i * 4 + k]
						if w2 <= 0.0:
							continue
						if gear_arm_bones.has(b2):
							weights[i * 4 + k] = 0.0
						else:
							weights[i * 4 + k] = w2 * scale
					var best_k := 0
					var best_w := -1.0
					for k in range(4):
						if weights[i * 4 + k] > best_w:
							best_w = weights[i * 4 + k]
							best_k = k
					if best_w <= 0.0:
						bones[i * 4] = spine_03
						weights[i * 4] = 1.0
					else:
						weights[i * 4 + best_k] = minf(1.0, best_w + arm_total)
					var tot := 0.0
					for k in range(4):
						tot += weights[i * 4 + k]
					if tot > 0.0:
						for k in range(4):
							weights[i * 4 + k] /= tot
				if any_change:
					arr[Mesh.ARRAY_BONES] = bones
					arr[Mesh.ARRAY_WEIGHTS] = weights
					changed_surfaces[s] = arr
			elif mname.contains("uniform"):
				var arru: Array = mi.mesh.surface_get_arrays(s)
				var vertsu: PackedVector3Array = arru[Mesh.ARRAY_VERTEX]
				var bonesu: PackedInt32Array = arru[Mesh.ARRAY_BONES]
				var weightsu: PackedFloat32Array = arru[Mesh.ARRAY_WEIGHTS]
				var arm_dom: Array = []
				arm_dom.resize(vertsu.size())
				for i in range(vertsu.size()):
					var best_wu := -1.0
					var best_bu := -1
					for k in range(4):
						var wu: float = weightsu[i * 4 + k]
						if wu > best_wu:
							best_wu = wu
							best_bu = bonesu[i * 4 + k]
					arm_dom[i] = arm_chain.has(best_bu)
				var idx: PackedInt32Array = arru[Mesh.ARRAY_INDEX]
				if idx.is_empty():
					continue
				var out_idx := PackedInt32Array()
				for t in range(0, idx.size(), 3):
					var ia: int = idx[t]
					var ib: int = idx[t + 1]
					var ic: int = idx[t + 2]
					var da: bool = bool(arm_dom[ia])
					var db: bool = bool(arm_dom[ib])
					var dc: bool = bool(arm_dom[ic])
					if da == db and da == dc:
						out_idx.append(ia)
						out_idx.append(ib)
						out_idx.append(ic)
				if out_idx.size() != idx.size():
					arru[Mesh.ARRAY_INDEX] = out_idx
					changed_surfaces[s] = arru
		if not changed_surfaces.is_empty():
			var new_mesh := ArrayMesh.new()
			for s2 in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.mesh.surface_get_material(s2)
				var arrays2: Array = changed_surfaces.get(s2, mi.mesh.surface_get_arrays(s2))
				new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays2)
				new_mesh.surface_set_material(new_mesh.get_surface_count() - 1, src_mat)
			mi.mesh = new_mesh


func _build_weapon() -> bool:
	var wpath := "%s%s/%s_lod%d.glb" % [WEAPON_DIR, weapon_id, weapon_id, mini(lod, 1)]
	weapon_scene = _load_glb(wpath)
	if weapon_scene == null:
		return false
	weapon_scene.name = "WeaponModel"
	weapon_attach = Node3D.new()
	weapon_attach.name = "WeaponAttach"
	char_root.add_child(weapon_attach)
	weapon_attach.add_child(weapon_scene)
	# WeaponAttach tracks are baked as actual_weapon_xf * M(+90 deg Y); mount the
	# weapon model with M^-1 (-90 deg Y) so the visible weapon transform is exact.
	weapon_scene.transform = Transform3D(Basis(Vector3(0.0, 1.0, 0.0), -PI * 0.5), Vector3.ZERO)
	bolt_node = _find_weapon_part("Bolt")
	trigger_node = _find_weapon_part("Trigger")
	mag_node = _find_weapon_part("Magazine")
	sling_node = _find_weapon_part("Sling")
	if sling_node != null:
		sling_node.visible = false
	for p in [bolt_node, trigger_node, mag_node]:
		if p != null:
			weapon_part_rest[p.name] = p.transform
	for sname in [
		"muzzle", "ejection", "right_hand_grip", "left_hand_grip", "sight_rear", "sight_front",
		"bolt_handle", "magazine_well", "sling_front", "sling_rear",
	]:
		var sn := weapon_scene.find_child(sname, true, false)
		if sn is Node3D:
			weapon_sockets_local[sname] = _xf_rel(sn as Node3D, weapon_scene)
	_build_props()
	_build_muzzle_flash()
	return true


func _find_weapon_part(pname: String) -> Node3D:
	var n := weapon_scene.find_child(pname, true, false)
	return n as Node3D if n is Node3D else null


func _build_props() -> void:
	if weapon_id == "gewehr_98":
		clip_prop = Node3D.new()
		clip_prop.name = "ClipProp"
		clip_prop.visible = false
		weapon_scene.add_child(clip_prop)
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.42, 0.44, 0.46)
		steel.metallic = 0.85
		steel.roughness = 0.38
		var brass := StandardMaterial3D.new()
		brass.albedo_color = Color(0.64, 0.48, 0.22)
		brass.metallic = 0.88
		brass.roughness = 0.32
		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(0.056, 0.004, 0.012)
		var strip := MeshInstance3D.new()
		strip.name = "ClipStrip"
		strip.mesh = strip_mesh
		strip.material_override = steel
		clip_prop.add_child(strip)
		var round_mesh := CylinderMesh.new()
		round_mesh.top_radius = 0.0042
		round_mesh.bottom_radius = 0.0042
		round_mesh.height = 0.034
		round_mesh.radial_segments = 8
		round_mesh.rings = 1
		for i in range(5):
			var mi := MeshInstance3D.new()
			mi.name = "ClipRound_%d" % i
			mi.mesh = round_mesh
			mi.material_override = brass
			mi.position = Vector3((float(i) - 2.0) * 0.0092, -0.017, 0.0)
			clip_prop.add_child(mi)
			clip_round_nodes.append(mi)
	if weapon_id == "smle_no1_mk3" and mag_node is MeshInstance3D:
		fresh_mag_node = MeshInstance3D.new()
		fresh_mag_node.name = "FreshMagazineProp"
		fresh_mag_node.mesh = (mag_node as MeshInstance3D).mesh
		fresh_mag_node.visible = false
		weapon_scene.add_child(fresh_mag_node)


func _build_muzzle_flash() -> void:
	flash_root = Node3D.new()
	flash_root.name = "MuzzleFlash"
	if weapon_sockets_local.has("muzzle"):
		flash_root.transform = weapon_sockets_local["muzzle"] as Transform3D
	weapon_scene.add_child(flash_root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.66, 0.28)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.12)
	mat.emission_energy_multiplier = 2.2
	var cone := CylinderMesh.new()
	cone.top_radius = 0.004
	cone.bottom_radius = 0.021
	cone.height = 0.125
	cone.radial_segments = 6
	cone.rings = 1
	var core := MeshInstance3D.new()
	core.mesh = cone
	core.material_override = mat
	core.position = Vector3(0.0, 0.0, -0.06)
	core.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_root.add_child(core)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.72, 0.38)
	flash_light.light_energy = 2.0
	flash_light.omni_range = 2.4
	flash_light.position = Vector3(0.0, 0.0, -0.08)
	flash_root.add_child(flash_light)
	flash_root.visible = false


func clip_for_group(group: String) -> String:
	var g: Dictionary = _group_clips.get(group, {}) as Dictionary
	return str(g.get(weapon_id, ""))


func _group_for_clip(clip_name: String) -> String:
	var c: Dictionary = _clips.get(clip_name, {}) as Dictionary
	return str(c.get("variant_of", clip_name))


func _build_animation() -> bool:
	if library == null:
		return false
	var idle_clip := clip_for_group("rifle_aim_idle")
	var walk_clip := clip_for_group("rifle_aim_walk")
	var jog_clip := clip_for_group("rifle_aim_jog")
	var crouch_clip := clip_for_group("rifle_aim_crouch")
	if idle_clip == "" or walk_clip == "" or jog_clip == "" or crouch_clip == "":
		push_error("rifle lab: manifest variant groups missing aim clips for %s" % weapon_id)
		return false
	player = AnimationPlayer.new()
	player.name = "RifleAnimPlayer"
	char_root.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", library)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(idle_clip, 0.0)
	tree = AnimationTree.new()
	tree.name = "RifleAnimTree"
	char_root.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = NodePath("../RifleAnimPlayer")
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 4.2
	for pair in [[idle_clip, 0.0], [walk_clip, 2.4], [jog_clip, 4.2]]:
		var an := AnimationNodeAnimation.new()
		an.animation = StringName(str(pair[0]))
		loco.add_blend_point(an, float(pair[1]), -1, StringName("pt_" + str(pair[0])))
	bt.add_node("loco", loco, Vector2(-520.0, -40.0))
	var ca := AnimationNodeAnimation.new()
	ca.animation = StringName(crouch_clip)
	bt.add_node("crouch_anim", ca, Vector2(-520.0, 180.0))
	var cb := AnimationNodeBlend2.new()
	bt.add_node("crouch_blend", cb, Vector2(-280.0, 60.0))
	bt.connect_node("crouch_blend", 0, "loco")
	bt.connect_node("crouch_blend", 1, "crouch_anim")
	_action_clip_node = AnimationNodeAnimation.new()
	bt.add_node("action_clip", _action_clip_node, Vector2(-520.0, 360.0))
	_action_oneshot = AnimationNodeOneShot.new()
	_action_oneshot.fadein_time = 0.06
	_action_oneshot.fadeout_time = 0.10
	_action_oneshot.mix_mode = 0
	bt.add_node("action", _action_oneshot, Vector2(-200.0, 60.0))
	bt.connect_node("action", 0, "crouch_blend")
	bt.connect_node("action", 1, "action_clip")
	bt.connect_node("output", 0, "action")
	tree.tree_root = bt
	_apply_blend_params()
	return true


func _apply_blend_params() -> void:
	if tree == null:
		return
	tree.set("parameters/loco/blend_position", clampf(speed, 0.0, 4.2))
	tree.set("parameters/crouch_blend/blend_amount", clampf(crouch_blend, 0.0, 1.0))
	_blend_dirty = false


func set_state(p_speed: float, p_crouch: float = 0.0) -> void:
	if not is_equal_approx(speed, p_speed) or not is_equal_approx(crouch_blend, p_crouch):
		speed = p_speed
		crouch_blend = p_crouch
		_blend_dirty = true
		if tree != null:
			_apply_blend_params()


func play_action(group: String, start_time: float = 0.0) -> bool:
	var cname := clip_for_group(group)
	if cname == "" or not _clips.has(cname):
		return false
	var meta: Dictionary = _clips[cname] as Dictionary
	action_group = group
	action_clip = cname
	action_time = start_time
	action_duration = float(meta.get("duration_s", 0.0))
	action_events = meta.get("events", []) as Array
	event_cursor = 0
	emitted_events.clear()
	action_active = true
	_action_clip_node.animation = StringName(cname)
	_action_oneshot.fadeout_time = 0.0 if group == "rifle_death_fall" else 0.10
	tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_request_clear = true
	_sample_parts(action_time)
	return true


func advance(dt: float) -> void:
	if not _loaded or tree == null:
		return
	if _blend_dirty:
		_apply_blend_params()
	tree.advance(dt)
	if _request_clear:
		tree.set("parameters/action/request", 0)
		_request_clear = false
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - dt)
		if flash_root != null:
			flash_root.visible = _flash_t > 0.0
	if action_active:
		action_time += dt
		_emit_due_events()
		_sample_parts(minf(action_time, action_duration))
		if action_time >= action_duration + 0.02:
			action_active = false
			_reset_parts()
			if action_group == "rifle_death_fall":
				# Hold the final collapsed pose as a corpse instead of fading back to aim.
				tree.active = false
				_death_frozen = true


func _emit_due_events() -> void:
	while event_cursor < action_events.size():
		var ev: Dictionary = action_events[event_cursor] as Dictionary
		var et: float = float(ev.get("t", 0.0))
		if et > action_time + 0.000001:
			break
		var rec := {
			"clip": action_clip,
			"event": str(ev.get("event", "")),
			"t": et,
			"part": str(ev.get("part", "")),
			"fx": str(ev.get("fx", "")),
			"audio": str(ev.get("audio", "")),
			"action_time": snappedf(action_time, 0.0001),
		}
		emitted_events.append(rec)
		if rec["event"] == "shot_fired":
			_flash_t = 0.06
			if flash_root != null:
				flash_root.visible = true
		event_cursor += 1


func _track_keys(meta: Dictionary) -> Dictionary:
	return (meta.get("part_tracks", {}) as Dictionary)


func _sample_float(arr: Array, f: float) -> float:
	if arr.is_empty():
		return 0.0
	var n: int = arr.size()
	var clamped: float = clampf(f, 0.0, float(n - 1))
	var i0: int = int(floor(clamped))
	var i1: int = mini(i0 + 1, n - 1)
	var k: float = clamped - float(i0)
	return lerpf(float(arr[i0]), float(arr[i1]), k)


func _sample_vec3(arr: Array, f: float) -> Vector3:
	if arr.is_empty():
		return Vector3.ZERO
	var n: int = arr.size()
	var clamped: float = clampf(f, 0.0, float(n - 1))
	var i0: int = int(floor(clamped))
	var i1: int = mini(i0 + 1, n - 1)
	var k: float = clamped - float(i0)
	var a: Array = arr[i0] as Array
	var b: Array = arr[i1] as Array
	var va := Vector3(float(a[0]), float(a[1]), float(a[2]))
	var vb := Vector3(float(b[0]), float(b[1]), float(b[2]))
	return va.lerp(vb, k)


func _sample_index(arr: Array, f: float) -> int:
	if arr.is_empty():
		return 0
	var idx: int = clampi(int(floor(f + 0.00001)), 0, arr.size() - 1)
	return idx


func _sample_parts(t: float) -> void:
	if not action_active or action_clip == "":
		_reset_parts()
		return
	var meta: Dictionary = _clips.get(action_clip, {}) as Dictionary
	var pt: Dictionary = _track_keys(meta)
	if pt.is_empty():
		_reset_parts()
		return
	var fps: float = float(pt.get("fps", 30.0))
	var f: float = maxf(0.0, t * fps)
	var lift: float = _sample_float(pt.get("bolt_lift_deg", []) as Array, f)
	var travel: float = _sample_float(pt.get("bolt_travel_m", []) as Array, f)
	var pull: float = _sample_float(pt.get("trigger_pull", []) as Array, f)
	var mag_drop: float = _sample_float(pt.get("mag_drop_m", []) as Array, f)
	if bolt_node != null:
		var rest: Transform3D = weapon_part_rest["Bolt"] as Transform3D
		var basis: Basis = rest.basis * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(lift))
		bolt_node.transform = Transform3D(basis, rest.origin + Vector3(0.0, 0.0, travel))
	if trigger_node != null:
		var trest: Transform3D = weapon_part_rest["Trigger"] as Transform3D
		var tb: Basis = trest.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-16.0 * pull))
		trigger_node.transform = Transform3D(tb, trest.origin)
	if mag_node != null and weapon_id == "smle_no1_mk3":
		var mrest: Transform3D = weapon_part_rest["Magazine"] as Transform3D
		mag_node.transform = Transform3D(mrest.basis, mrest.origin + Vector3(0.0, -mag_drop, 0.0))
		var mv: Array = pt.get("magazine_visible", []) as Array
		if not mv.is_empty():
			mag_node.visible = bool(mv[_sample_index(mv, f)])
	if fresh_mag_node != null:
		var fv: Array = pt.get("fresh_magazine_visible", []) as Array
		var show: bool = (not fv.is_empty()) and bool(fv[_sample_index(fv, f)])
		fresh_mag_node.visible = show
		if show:
			var pos: Vector3 = _sample_vec3(pt.get("fresh_magazine_pos", []) as Array, f)
			var rot: Vector3 = _sample_vec3(pt.get("fresh_magazine_rot_deg", []) as Array, f)
			fresh_mag_node.position = pos
			fresh_mag_node.rotation_degrees = rot
	if clip_prop != null:
		var cv: Array = pt.get("clip_visible", []) as Array
		var vis: bool = (not cv.is_empty()) and bool(cv[_sample_index(cv, f)])
		clip_prop.visible = vis
		if vis:
			var cpos: Vector3 = _sample_vec3(pt.get("clip_pos", []) as Array, f)
			var crot: Vector3 = _sample_vec3(pt.get("clip_rot_deg", []) as Array, f)
			clip_prop.position = cpos
			clip_prop.rotation_degrees = crot
			var rp: Array = pt.get("clip_rounds_pushed", []) as Array
			var pushed: int = int(rp[_sample_index(rp, f)]) if not rp.is_empty() else 0
			for i in range(clip_round_nodes.size()):
				clip_round_nodes[i].visible = i >= pushed


func _reset_parts() -> void:
	if bolt_node != null and weapon_part_rest.has("Bolt"):
		bolt_node.transform = weapon_part_rest["Bolt"] as Transform3D
	if trigger_node != null and weapon_part_rest.has("Trigger"):
		trigger_node.transform = weapon_part_rest["Trigger"] as Transform3D
	if mag_node != null and weapon_part_rest.has("Magazine"):
		mag_node.transform = weapon_part_rest["Magazine"] as Transform3D
		mag_node.visible = true
	if fresh_mag_node != null:
		fresh_mag_node.visible = false
	if clip_prop != null:
		clip_prop.visible = false
	if flash_root != null and _flash_t <= 0.0:
		flash_root.visible = false


func reset_visuals() -> void:
	action_active = false
	action_group = ""
	action_clip = ""
	emitted_events.clear()
	event_cursor = 0
	_flash_t = 0.0
	if tree != null and _death_frozen:
		tree.active = true
		_death_frozen = false
	_reset_parts()
	if flash_root != null:
		flash_root.visible = false


func seek_action(group: String, t: float) -> bool:
	if not play_action(group):
		return false
	var guard := 0
	while action_time < t - 0.0001 and guard < 2000:
		guard += 1
		advance(minf(1.0 / 60.0, t - action_time))
	# one extra tiny step ensures the action-time snapshot lines up with target
	if action_time < t:
		advance(t - action_time)
	return true


func seek_base(seconds: float) -> void:
	var guard := 0
	while guard < 2000 and seconds > 0.0001:
		var step_dt: float = minf(1.0 / 60.0, seconds)
		advance(step_dt)
		seconds -= step_dt
		guard += 1


func _hand_model_pos(bone_name: String) -> Vector3:
	var bi: int = int(bone_index.get(bone_name, -1))
	if bi < 0:
		return Vector3.ZERO
	var pose: Transform3D = skel.get_bone_global_pose(bi)
	return (_skel_rel_char * pose).origin


func _hand_model_rot(bone_name: String) -> Quaternion:
	var bi: int = int(bone_index.get(bone_name, -1))
	if bi < 0:
		return Quaternion.IDENTITY
	var pose: Transform3D = skel.get_bone_global_pose(bi)
	return (_skel_rel_char * pose).basis.get_rotation_quaternion().normalized()


func weapon_model_xf() -> Transform3D:
	return weapon_attach.transform * weapon_scene.transform


func grip_errors() -> Dictionary:
	var wxf: Transform3D = weapon_model_xf()
	var right_fit: Dictionary = hand_fit.get("right", {}) as Dictionary
	var left_fit: Dictionary = hand_fit.get("left", {}) as Dictionary
	var target_r: Vector3 = wxf * (right_fit.get("wrist", Vector3.ZERO) as Vector3)
	var target_l: Vector3 = wxf * (left_fit.get("wrist", Vector3.ZERO) as Vector3)
	var actual_r: Vector3 = _hand_model_pos("hand_r")
	var actual_l: Vector3 = _hand_model_pos("hand_l")
	var rc: Quaternion = _hand_model_rot("hand_r")
	var lc: Quaternion = _hand_model_rot("hand_l")
	var qr_target: Quaternion = (wxf.basis.get_rotation_quaternion() * (right_fit.get("quat", Quaternion.IDENTITY) as Quaternion)).normalized()
	var ql_target: Quaternion = (wxf.basis.get_rotation_quaternion() * (left_fit.get("quat", Quaternion.IDENTITY) as Quaternion)).normalized()
	return {
		"right_wrist_error_m": actual_r.distance_to(target_r),
		"left_wrist_error_m": actual_l.distance_to(target_l),
		"right_rot_error_deg": rad_to_deg(rc.angle_to(qr_target)),
		"left_rot_error_deg": rad_to_deg(lc.angle_to(ql_target)),
		"weapon_origin": wxf.origin,
		"weapon_basis_det": wxf.basis.determinant(),
	}


func eye_alignment(eye_rest: Vector3) -> Dictionary:
	# Model-space eye point attached to the head bone, expressed in weapon-local space.
	var hi: int = int(bone_index.get("head", -1))
	if hi < 0:
		return {}
	var head_pose: Transform3D = _skel_rel_char * skel.get_bone_global_pose(hi)
	var head_rest: Transform3D = _skel_rel_char * skel.get_bone_global_rest(hi)
	var eye_model: Vector3 = head_pose * (head_rest.affine_inverse() * eye_rest)
	var wxf: Transform3D = weapon_model_xf()
	var eye_local: Vector3 = wxf.affine_inverse() * eye_model
	var sight_local: Vector3 = weapon_sockets_local.get("sight_rear", Transform3D.IDENTITY).origin
	return {
		"eye_local": eye_local,
		"eye_height_above_sight_m": eye_local.y - sight_local.y,
		"eye_behind_rear_sight_m": eye_local.z - sight_local.z,
		"eye_lateral_offset_m": eye_local.x,
	}


func part_probe() -> Dictionary:
	var out: Dictionary = {}
	if bolt_node != null:
		var rest: Transform3D = weapon_part_rest["Bolt"] as Transform3D
		var q: Quaternion = bolt_node.transform.basis.get_rotation_quaternion()
		var qr: Quaternion = rest.basis.get_rotation_quaternion()
		out["bolt_lift_deg"] = rad_to_deg(qr.angle_to(q))
		out["bolt_travel_m"] = (bolt_node.transform.origin - rest.origin).length()
		out["bolt_offset"] = bolt_node.transform.origin - rest.origin
	if trigger_node != null:
		var trest: Transform3D = weapon_part_rest["Trigger"] as Transform3D
		out["trigger_rot_deg"] = rad_to_deg(trest.basis.get_rotation_quaternion().angle_to(trigger_node.transform.basis.get_rotation_quaternion()))
	if mag_node != null:
		var mrest: Transform3D = weapon_part_rest["Magazine"] as Transform3D
		out["mag_offset_y"] = mag_node.transform.origin.y - mrest.origin.y
		out["mag_visible"] = mag_node.visible
	if fresh_mag_node != null:
		out["fresh_mag_visible"] = fresh_mag_node.visible
	if clip_prop != null:
		out["clip_visible"] = clip_prop.visible
		out["clip_pos"] = clip_prop.position
		out["clip_visible_rounds"] = clip_round_nodes.filter(func(n): return n.visible).size()
	return out


func pose_probe() -> Dictionary:
	var out: Dictionary = {}
	for bn in PROBE_BONES:
		if not bone_index.has(bn):
			continue
		var bi: int = int(bone_index[bn])
		var q: Quaternion = skel.get_bone_pose_rotation(bi)
		out[bn] = [snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)]
	return out


func bounds_probe() -> Dictionary:
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	var bad := 0
	for i in range(skel.get_bone_count()):
		var p: Vector3 = (_skel_rel_char * skel.get_bone_global_pose(i)).origin
		if not p.is_finite():
			bad += 1
			continue
		mn = mn.min(p)
		mx = mx.max(p)
	return {"min": mn, "max": mx, "non_finite": bad}


func hide_flash() -> void:
	_flash_t = 0.0
	if flash_root != null:
		flash_root.visible = false
