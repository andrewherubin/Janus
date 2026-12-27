class_name ViewmodelRig
extends Node3D

## First-person arm rig driven by the selected mercenary's authored rigged GLB.
## Extracts and caches an arm/hand-only skinned mesh (same skeleton, skin weights,
## PBR maps and texture set as the full mission/showroom character), places the
## shoulders below/behind the camera, and two-bone IK-poses both hands onto each
## weapon's grip anchors every frame.

const ARM_RIG_SCALE: float = 1.36
const ARM_RIG_SCALE_ADS: float = 1.06
const SHOULDER_ANCHOR: Vector3 = Vector3(0.0, -0.30, -0.24)
const SHOULDER_ANCHOR_ADS: Vector3 = Vector3(0.0, -0.30, -0.28)
const ARM_WEIGHT_THRESHOLD: float = 1.2
const ARM_BONE_NAMES: Array[String] = [
	"LeftArm", "LeftForeArm", "LeftHand",
	"RightArm", "RightForeArm", "RightHand",
]
const ELBOW_HINT_RIGHT: Vector3 = Vector3(0.9, -0.85, -0.05)
const ELBOW_HINT_LEFT: Vector3 = Vector3(-0.9, -0.85, -0.05)
const FINGER_FORWARD: Vector3 = Vector3(0.0, 0.0, -1.0)
const ARM_SHADER_PATH: String = "res://game/shaders/first_person_arms.gdshader"

const WEAPON_GRIPS: Dictionary = {
	"rifle_m24": {
		"right": Vector3(0.025, -0.075, 0.120),
		"left": Vector3(0.0, -0.015, -0.310),
		"right_palm": Vector3(-1.0, 0.20, 0.25),
		"left_palm": Vector3(0.55, 0.80, 0.0),
		"ads_right_offset": Vector3(0.0, -0.035, 0.010),
		"ads_left_offset": Vector3(0.0, -0.025, 0.0),
	},
	"pistol_1911": {
		"right": Vector3(0.025, -0.085, 0.100),
		"left": Vector3(-0.020, -0.070, 0.100),
		"right_palm": Vector3(-1.0, 0.15, 0.15),
		"left_palm": Vector3(1.0, 0.25, 0.10),
		"ads_right_offset": Vector3(0.030, -0.060, 0.030),
		"ads_left_offset": Vector3(0.010, -0.075, 0.045),
	},
	"shotgun_12ga": {
		"right": Vector3(0.025, -0.075, 0.120),
		"left": Vector3(0.0, -0.010, -0.310),
		"right_palm": Vector3(-1.0, 0.20, 0.25),
		"left_palm": Vector3(0.50, 0.85, 0.0),
		"ads_right_offset": Vector3(0.015, -0.120, 0.030),
		"ads_left_offset": Vector3(0.0, -0.045, 0.035),
	},
	"mg_browning": {
		"right": Vector3(0.055, -0.010, 0.330),
		"left": Vector3(-0.055, -0.010, 0.330),
		"right_palm": Vector3(-1.0, 0.10, 0.10),
		"left_palm": Vector3(1.0, 0.10, 0.10),
		"ads_right_offset": Vector3(0.140, -0.260, 0.0),
		"ads_left_offset": Vector3(-0.140, -0.260, 0.0),
	},
	"rifle_30cal": {
		"right": Vector3(0.025, -0.075, 0.120),
		"left": Vector3(0.0, -0.020, -0.320),
		"right_palm": Vector3(-1.0, 0.20, 0.25),
		"left_palm": Vector3(0.55, 0.80, 0.0),
		"ads_right_offset": Vector3(0.0, -0.035, 0.010),
		"ads_left_offset": Vector3(0.0, -0.025, 0.0),
	},
}

static var _arm_mesh_cache: Dictionary = {}
static var _arm_mesh_stats: Dictionary = {}

var actor: CharacterActor = null
var asset_id: String = ""
var weapon_id: String = ""
var arm_mesh: ArrayMesh = null
var arm_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
var shoulder_center_local: Vector3 = Vector3.ZERO
var last_right_target: Vector3 = Vector3.ZERO
var last_left_target: Vector3 = Vector3.ZERO
var last_right_elbow_hint: Vector3 = ELBOW_HINT_RIGHT
var last_left_elbow_hint: Vector3 = ELBOW_HINT_LEFT
var _grip: Dictionary = {}
var _rig_built: bool = false
var _rotated_shoulder_local: Vector3 = Vector3.ZERO
var _current_arm_scale: float = ARM_RIG_SCALE
var _arm_material: ShaderMaterial = null
var _fallback_material: StandardMaterial3D = null


static func grip_config(weapon_id_value: String) -> Dictionary:
	if WEAPON_GRIPS.has(weapon_id_value):
		return WEAPON_GRIPS[weapon_id_value] as Dictionary
	return WEAPON_GRIPS["rifle_m24"] as Dictionary


static func arm_mesh_stats(asset_id_value: String) -> Dictionary:
	return _arm_mesh_stats.get(asset_id_value, {}) as Dictionary


static func clear_arm_cache() -> void:
	_arm_mesh_cache.clear()
	_arm_mesh_stats.clear()


func setup(merc: MercenaryData, weapon_id_value: String, wetness: float = 0.0) -> bool:
	_clear_actor()
	weapon_id = weapon_id_value
	_grip = grip_config(weapon_id_value)
	asset_id = CharacterAssetLibrary.mercenary_asset_for(merc)
	actor = CharacterActor.new()
	actor.name = "ViewmodelArmRig"
	add_child(actor)
	if not actor.setup(asset_id, CharacterAssetLibrary.DEFAULT_HEIGHT_M, CharacterActor.WALK_CLIP):
		_clear_actor()
		return false
	actor.show_animation("idle", 0.0)
	var original_mesh := actor.mesh_instance.mesh as ArrayMesh
	if original_mesh == null:
		_clear_actor()
		return false
	var keep_bones: Dictionary = {}
	for bone_name in ARM_BONE_NAMES:
		var bone_idx := actor.skeleton.find_bone(bone_name)
		if bone_idx >= 0:
			keep_bones[bone_idx] = true
	arm_mesh = _arm_mesh_for_asset(asset_id, original_mesh, keep_bones)
	if arm_mesh == null:
		_clear_actor()
		return false
	actor.mesh_instance.mesh = arm_mesh
	actor.mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_tint = CharacterAssetLibrary.first_person_arm_tint(merc)
	_apply_arm_material(arm_mesh, merc, wetness)
	_place_actor()
	_rig_built = true
	return true


func _apply_arm_material(mesh: ArrayMesh, merc: MercenaryData, wetness: float) -> void:
	var source := mesh.surface_get_material(0) as StandardMaterial3D if mesh != null else null
	var shader = load(ARM_SHADER_PATH) if ResourceLoader.exists(ARM_SHADER_PATH) else null
	if shader is Shader and source != null:
		var mat := ShaderMaterial.new()
		mat.resource_name = "first_person_arm"
		mat.shader = shader as Shader
		if source.albedo_texture != null:
			mat.set_shader_parameter("albedo_tex", source.albedo_texture)
		if source.normal_texture != null:
			mat.set_shader_parameter("normal_tex", source.normal_texture)
		var rough_tex: Texture2D = source.roughness_texture if source.roughness_texture != null else source.metallic_texture
		if rough_tex != null:
			mat.set_shader_parameter("rough_metal_tex", rough_tex)
		mat.set_shader_parameter("palette_tint", CharacterAssetLibrary.first_person_palette_tint(merc))
		mat.set_shader_parameter("skin_tint", CharacterAssetLibrary.first_person_skin_tint(merc))
		mat.set_shader_parameter("glove_tint", CharacterAssetLibrary.first_person_glove_tint(merc))
		mat.set_shader_parameter("appearance_bias", CharacterAssetLibrary.first_person_arm_tint(merc))
		mat.set_shader_parameter("wetness", clampf(wetness, 0.0, 1.0))
		mat.set_shader_parameter("normal_strength", 1.0)
		_arm_material = mat
		actor.mesh_instance.set_surface_override_material(0, mat)
		return
	actor.set_tint(arm_tint, wetness)
	_fallback_material = actor.mesh_instance.get_surface_override_material(0) as StandardMaterial3D


func _clear_actor() -> void:
	if actor != null:
		if actor.get_parent() == self:
			remove_child(actor)
		actor.free()
	actor = null
	arm_mesh = null
	_rig_built = false
	_grip = {}
	weapon_id = ""
	asset_id = ""
	_arm_material = null
	_fallback_material = null


func _place_actor() -> void:
	if actor == null or actor.skeleton == null:
		return
	actor.position = Vector3.ZERO
	actor.rotation = Vector3.ZERO
	actor.scale = Vector3.ONE
	var left_idx := actor.skeleton.find_bone("LeftArm")
	var right_idx := actor.skeleton.find_bone("RightArm")
	var to_actor := CharacterAssetLibrary.transform_in_space(actor.skeleton, actor)
	var left_pos := (to_actor * CharacterAssetLibrary.bone_pose_global(actor.skeleton, left_idx)).origin
	var right_pos := (to_actor * CharacterAssetLibrary.bone_pose_global(actor.skeleton, right_idx)).origin
	shoulder_center_local = (left_pos + right_pos) * 0.5
	_rotated_shoulder_local = Vector3(-shoulder_center_local.x, shoulder_center_local.y, -shoulder_center_local.z)
	_current_arm_scale = ARM_RIG_SCALE
	_apply_arm_transform(ARM_RIG_SCALE, SHOULDER_ANCHOR)


func _apply_arm_transform(scale_value: float, anchor: Vector3) -> void:
	if actor == null:
		return
	_current_arm_scale = scale_value
	actor.scale = Vector3.ONE * scale_value
	actor.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	actor.position = anchor - _rotated_shoulder_local * scale_value


func _arm_mesh_for_asset(asset_id_value: String, source_mesh: ArrayMesh, keep_bones: Dictionary) -> ArrayMesh:
	if _arm_mesh_cache.has(asset_id_value):
		return _arm_mesh_cache[asset_id_value] as ArrayMesh
	var extracted := _extract_arm_mesh(source_mesh, keep_bones)
	if extracted == null:
		return null
	extracted.resource_name = "first_person_arms_" + asset_id_value
	_arm_mesh_cache[asset_id_value] = extracted
	_arm_stats_store(asset_id_value)
	return extracted


func _extract_arm_mesh(source_mesh: ArrayMesh, keep_bones: Dictionary) -> ArrayMesh:
	var out_mesh := ArrayMesh.new()
	var total_verts := 0
	var total_tris := 0
	for surface_index in range(source_mesh.get_surface_count()):
		var arrays := source_mesh.surface_get_arrays(surface_index)
		if arrays.size() <= Mesh.ARRAY_INDEX:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bones_in: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights_in: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if verts.is_empty() or indices.is_empty() or bones_in.is_empty() or weights_in.is_empty():
			continue
		var remap := PackedInt32Array()
		remap.resize(verts.size())
		remap.fill(-1)
		var out_verts := PackedVector3Array()
		var out_normals := PackedVector3Array()
		var out_tangents := PackedFloat32Array()
		var out_uvs := PackedVector2Array()
		var out_bones := PackedInt32Array()
		var out_weights := PackedFloat32Array()
		var out_indices := PackedInt32Array()
		var kept_tris := 0
		var has_tangents := not tangents.is_empty()
		var has_uvs := not uvs.is_empty()
		for t in range(0, indices.size(), 3):
			var i0 := indices[t]
			var i1 := indices[t + 1]
			var i2 := indices[t + 2]
			var arm_weight := 0.0
			for vi in [i0, i1, i2]:
				var base: int = int(vi) * 4
				for k in range(4):
					if keep_bones.has(bones_in[base + k]):
						arm_weight += weights_in[base + k]
			if arm_weight < ARM_WEIGHT_THRESHOLD:
				continue
			for vi in [i0, i1, i2]:
				var vi_int: int = int(vi)
				var ni := remap[vi_int]
				if ni < 0:
					ni = out_verts.size()
					remap[vi_int] = ni
					out_verts.append(verts[vi_int])
					if not normals.is_empty():
						out_normals.append(normals[vi_int])
					if has_tangents:
						for k in range(4):
							out_tangents.append(tangents[vi_int * 4 + k])
					if has_uvs:
						out_uvs.append(uvs[vi_int])
					var base: int = vi_int * 4
					for k in range(4):
						out_bones.append(bones_in[base + k])
						out_weights.append(weights_in[base + k])
				out_indices.append(ni)
			kept_tris += 1
		if kept_tris <= 0:
			continue
		var out_arrays: Array = []
		out_arrays.resize(Mesh.ARRAY_MAX)
		out_arrays[Mesh.ARRAY_VERTEX] = out_verts
		if not out_normals.is_empty():
			out_arrays[Mesh.ARRAY_NORMAL] = out_normals
		if has_tangents:
			out_arrays[Mesh.ARRAY_TANGENT] = out_tangents
		if has_uvs:
			out_arrays[Mesh.ARRAY_TEX_UV] = out_uvs
		out_arrays[Mesh.ARRAY_BONES] = out_bones
		out_arrays[Mesh.ARRAY_WEIGHTS] = out_weights
		out_arrays[Mesh.ARRAY_INDEX] = out_indices
		out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
		var new_surface := out_mesh.get_surface_count() - 1
		out_mesh.surface_set_material(new_surface, source_mesh.surface_get_material(surface_index))
		total_verts += out_verts.size()
		total_tris += kept_tris
	if total_tris <= 0:
		return null
	var stats := {
		"asset_id": "",
		"vertices": total_verts,
		"triangles": total_tris,
		"surfaces": out_mesh.get_surface_count(),
		"bones": ARM_BONE_NAMES.duplicate(),
	}
	_arm_mesh_stats["_pending"] = stats
	return out_mesh


func _arm_stats_store(asset_id_value: String) -> void:
	if _arm_mesh_stats.has("_pending"):
		var stats := _arm_mesh_stats["_pending"] as Dictionary
		stats["asset_id"] = asset_id_value
		_arm_mesh_stats[asset_id_value] = stats
		_arm_mesh_stats.erase("_pending")


func is_rigged() -> bool:
	return _rig_built and actor != null and arm_mesh != null


func get_arm_material() -> Material:
	if actor == null or actor.mesh_instance == null:
		return null
	return actor.mesh_instance.get_surface_override_material(0)


func get_shader_material() -> ShaderMaterial:
	return _arm_material


func update_pose(weapon_holder: Node3D, aim_blend: float = 0.0, _reload_t: float = 0.0) -> void:
	if not is_rigged() or weapon_holder == null or actor == null:
		return
	var aim := clampf(aim_blend, 0.0, 1.0)
	var aim_curve := aim * aim * (3.0 - 2.0 * aim)
	var target_scale := lerpf(ARM_RIG_SCALE, ARM_RIG_SCALE_ADS, aim_curve)
	if absf(target_scale - _current_arm_scale) > 0.00005:
		_apply_arm_transform(target_scale, SHOULDER_ANCHOR.lerp(SHOULDER_ANCHOR_ADS, aim_curve))
	# Both the rig and the weapon holder are siblings under the camera; the
	# holder transform is therefore already in this rig's coordinate space.
	var xf := weapon_holder.transform
	var right_local: Vector3 = _grip["right"]
	var left_local: Vector3 = _grip["left"]
	var ads_right: Vector3 = _grip.get("ads_right_offset", Vector3.ZERO)
	var ads_left: Vector3 = _grip.get("ads_left_offset", Vector3.ZERO)
	var right_target := xf * (right_local + ads_right * aim_curve)
	var left_target := xf * (left_local + ads_left * aim_curve)
	last_right_target = right_target
	last_left_target = left_target
	last_right_elbow_hint = ELBOW_HINT_RIGHT
	last_left_elbow_hint = ELBOW_HINT_LEFT
	var fingers_world := (xf.basis * FINGER_FORWARD).normalized()
	var right_palm_local: Vector3 = _grip["right_palm"]
	var left_palm_local: Vector3 = _grip["left_palm"]
	var right_palm := (xf.basis * right_palm_local).normalized()
	var left_palm := (xf.basis * left_palm_local).normalized()
	actor.pose_weapon_hold(
		self, right_target, left_target,
		ELBOW_HINT_RIGHT, ELBOW_HINT_LEFT,
		fingers_world, right_palm, fingers_world, left_palm
	)
