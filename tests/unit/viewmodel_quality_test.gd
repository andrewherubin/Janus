extends "res://tests/framework/test_case.gd"

## First-person viewmodel quality checks: rigged character-derived arms and PBR
## material sourcing, selected-merc appearance tinting, sculpted detailed weapon
## meshes with PBR maps, ADS anchors/clearance, stable bounded grip IK and
## asset-absent fallbacks.

const MissionScript = preload("res://game/src/ui/mission.gd")
const WEAPON_IDS := ["rifle_m24", "pistol_1911", "shotgun_12ga", "mg_browning", "rifle_30cal"]


func _make_merc(palette: String = "khaki", skin: String = "tan", gear: String = "ammo_bandolier", helmet: String = "netted", cls: String = "marksman") -> MercenaryData:
	var merc := MercenaryData.new("vm-merc-%s-%s-%s-%s-%s" % [palette, skin, gear, helmet, cls], cls, "uncommon", 2)
	merc.name = "Test Operative"
	merc.uniform_palette = palette
	merc.skin_tone = skin
	merc.gear_variant = gear
	merc.helmet_variant = helmet
	return merc


func _new_armed_mission(weapon_id: String) -> Dictionary:
	var mission: Variant = MissionScript.new()
	var camera := Camera3D.new()
	camera.near = MissionScript.CAMERA_NEAR_PLANE
	mission.add_child(camera)
	mission._camera = camera
	mission._weapon_id = weapon_id
	mission._weapon_pose = {}
	mission._weapon_params = {}
	mission._player_state_by_peer[1] = "alive"
	mission._build_weapon_view()
	mission._update_feedback_fx(0.016)
	return {"mission": mission, "camera": camera}


func _mesh_triangles(mesh: Mesh) -> int:
	var total := 0
	for i in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(i)
		if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
			total += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
			total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _surface_material_by_name(mesh: Mesh, mat_name: String) -> StandardMaterial3D:
	if mesh == null:
		return null
	for i in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(i)
		if mat is StandardMaterial3D and str((mat as StandardMaterial3D).resource_name) == mat_name:
			return mat as StandardMaterial3D
	return null


func _surface_names(mesh: Mesh) -> Array[String]:
	var names: Array[String] = []
	if mesh == null:
		return names
	for i in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(i)
		if mat is StandardMaterial3D:
			names.append(str((mat as StandardMaterial3D).resource_name))
	return names


func _wrist_in_rig(rig: ViewmodelRig, bone_name: String) -> Vector3:
	return CharacterAssetLibrary.bone_transform_in_space(rig.actor.skeleton, rig, bone_name).origin


func test_rigged_arms_are_character_glb_skinned_geometry_with_pbr_maps() -> void:
	var merc := _make_merc()
	var host := Node3D.new()
	var rig := ViewmodelRig.new()
	host.add_child(rig)
	assert_true(rig.setup(merc, "rifle_m24", 0.25), "rigged arm viewmodel should build from the character pipeline")
	assert_true(rig.is_rigged())
	assert_eq(rig.asset_id, CharacterAssetLibrary.mercenary_asset_for(merc))
	assert_is_not_null(rig.actor)
	assert_eq(rig.actor.asset_id, rig.asset_id)
	assert_eq(rig.actor.skeleton.get_bone_count(), CharacterAssetLibrary.BONE_COUNT)
	assert_true(rig.actor.is_valid_actor())
	var mesh_instance := rig.actor.mesh_instance
	assert_is_not_null(mesh_instance)
	assert_is_not_null(mesh_instance.skin)
	assert_true(mesh_instance.mesh is ArrayMesh, "arms must be a skinned character-derived mesh, not a primitive")
	assert_false(mesh_instance.mesh is BoxMesh, "arms must not be primitive boxes")
	assert_false(mesh_instance.mesh is CapsuleMesh, "arms must not be primitive capsules")
	assert_eq(mesh_instance.mesh, rig.arm_mesh)
	assert_is_null(rig.find_child("FallbackViewArm*", true, false))
	assert_is_null(rig.find_child("FallbackViewHand*", true, false))
	var stats := ViewmodelRig.arm_mesh_stats(rig.asset_id)
	assert_greater(int(stats.get("triangles", 0)), 20000, "rigged arm extraction should keep arm/hand anatomy detail")
	assert_greater(int(stats.get("vertices", 0)), 10000)
	assert_true((stats.get("bones", []) as Array).has("RightHand"))
	assert_true((stats.get("bones", []) as Array).has("LeftHand"))
	assert_true((stats.get("bones", []) as Array).has("LeftForeArm"))
	var mesh := rig.arm_mesh
	assert_greater(mesh.get_surface_count(), 0)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	assert_greater(verts.size(), 10000)
	assert_eq(bones.size(), verts.size() * 4, "skinned arm mesh must retain 4 bone weights per vertex")
	assert_eq(weights.size(), verts.size() * 4)
	var arm_indices: Array[int] = []
	for bone_name in ViewmodelRig.ARM_BONE_NAMES:
		arm_indices.append(rig.actor.skeleton.find_bone(bone_name))
	var checked := 0
	var arm_dominant := 0
	var step := maxi(1, verts.size() / 200)
	for vi in range(0, verts.size(), step):
		var sum := 0.0
		var arm_sum := 0.0
		for k in range(4):
			var w := weights[vi * 4 + k]
			sum += w
			if arm_indices.has(bones[vi * 4 + k]):
				arm_sum += w
		assert_in_delta(sum, 1.0, 0.02, "skinned vertex weights should be normalized")
		checked += 1
		if arm_sum >= 0.5:
			arm_dominant += 1
	assert_greater(float(arm_dominant) / float(checked), 0.9, "extracted mesh should be arm/hand geometry only")
	var mat := rig.get_arm_material()
	assert_true(mat is ShaderMaterial, "first-person arm material should use the character-derived PBR shader")
	var shader_mat := rig.get_shader_material()
	assert_is_not_null(shader_mat)
	if shader_mat != null:
		assert_is_not_null(shader_mat.shader)
		assert_true(shader_mat.shader.resource_path.ends_with("first_person_arms.gdshader"))
		var albedo := shader_mat.get_shader_parameter("albedo_tex") as Texture2D
		var normal := shader_mat.get_shader_parameter("normal_tex") as Texture2D
		var rm := shader_mat.get_shader_parameter("rough_metal_tex") as Texture2D
		assert_is_not_null(albedo, "arm shader should sample the character GLB base color map")
		assert_is_not_null(normal, "arm shader should sample the character GLB normal map")
		assert_is_not_null(rm, "arm shader should sample the character GLB roughness/metal map")
		if albedo != null:
			assert_true(albedo.resource_path.contains(rig.asset_id + "/") and albedo.resource_path.ends_with("_rig_basecolor.jpg"))
		if normal != null:
			assert_true(normal.resource_path.ends_with("_rig_normal.jpg"))
		if rm != null:
			assert_true(rm.resource_path.ends_with("_rig_metallic-rig_roughness.jpg"))
	# A second rig for the same asset reuses the cached skinned arm mesh.
	var rig_b := ViewmodelRig.new()
	host.add_child(rig_b)
	assert_true(rig_b.setup(merc, "shotgun_12ga", 0.25))
	assert_eq(rig_b.arm_mesh, rig.arm_mesh, "extracted arm mesh should be cached per character asset")
	host.free()


func test_merc_palette_skin_glove_helmet_and_gear_drive_arm_material() -> void:
	var merc_a := _make_merc("khaki", "tan", "ammo_bandolier", "netted", "marksman")
	var merc_b := _make_merc("slate", "umber", "medic_satchel", "field_cap", "support")
	var host := Node3D.new()
	var rig_a := ViewmodelRig.new()
	var rig_b := ViewmodelRig.new()
	host.add_child(rig_a)
	host.add_child(rig_b)
	assert_true(rig_a.setup(merc_a, "rifle_m24", 0.35))
	assert_true(rig_b.setup(merc_b, "rifle_m24", 0.0))
	assert_eq(rig_a.arm_tint, CharacterAssetLibrary.first_person_arm_tint(merc_a))
	var mat_a := rig_a.get_shader_material()
	var mat_b := rig_b.get_shader_material()
	assert_is_not_null(mat_a)
	assert_is_not_null(mat_b)
	if mat_a != null and mat_b != null:
		assert_eq(mat_a.get_shader_parameter("palette_tint"), CharacterAssetLibrary.first_person_palette_tint(merc_a))
		assert_eq(mat_a.get_shader_parameter("palette_tint"), IdentityRules.uniform_color("khaki").lightened(0.24))
		assert_eq(mat_a.get_shader_parameter("skin_tint"), CharacterAssetLibrary.first_person_skin_tint(merc_a))
		assert_eq(mat_a.get_shader_parameter("skin_tint"), IdentityRules.skin_color("tan"))
		assert_eq(mat_a.get_shader_parameter("glove_tint"), CharacterAssetLibrary.first_person_glove_tint(merc_a))
		assert_eq(mat_a.get_shader_parameter("appearance_bias"), CharacterAssetLibrary.first_person_arm_tint(merc_a))
		assert_in_delta(float(mat_a.get_shader_parameter("wetness")), 0.35, 0.0001)
		assert_in_delta(float(mat_b.get_shader_parameter("wetness")), 0.0, 0.0001)
		assert_ne(mat_a.get_shader_parameter("palette_tint"), mat_b.get_shader_parameter("palette_tint"), "uniform palette should drive sleeve color")
		assert_ne(mat_a.get_shader_parameter("skin_tint"), mat_b.get_shader_parameter("skin_tint"), "skin tone should drive hand/forearm tone")
		assert_ne(mat_a.get_shader_parameter("glove_tint"), mat_b.get_shader_parameter("glove_tint"), "gear/class kit should drive glove/leather tone")
		assert_ne(mat_a.get_shader_parameter("appearance_bias"), mat_b.get_shader_parameter("appearance_bias"), "combined appearance tint should reflect customization")
	# Individual appearance fields must independently change the combined/blended tint.
	var palette_changed := _make_merc("slate", "tan", "ammo_bandolier", "netted", "marksman")
	assert_ne(CharacterAssetLibrary.first_person_palette_tint(palette_changed), CharacterAssetLibrary.first_person_palette_tint(merc_a))
	var skin_changed := _make_merc("khaki", "deep", "ammo_bandolier", "netted", "marksman")
	assert_ne(CharacterAssetLibrary.first_person_skin_tint(skin_changed), CharacterAssetLibrary.first_person_skin_tint(merc_a))
	var gear_changed := _make_merc("khaki", "tan", "binoculars", "netted", "marksman")
	assert_ne(CharacterAssetLibrary.first_person_glove_tint(gear_changed), CharacterAssetLibrary.first_person_glove_tint(merc_a))
	var helmet_changed := _make_merc("khaki", "tan", "ammo_bandolier", "field_cap", "marksman")
	assert_ne(CharacterAssetLibrary.first_person_arm_tint(helmet_changed), CharacterAssetLibrary.first_person_arm_tint(merc_a))
	for color_value in [
		CharacterAssetLibrary.first_person_palette_tint(merc_a),
		CharacterAssetLibrary.first_person_skin_tint(merc_a),
		CharacterAssetLibrary.first_person_glove_tint(merc_a),
		CharacterAssetLibrary.first_person_arm_tint(merc_a),
	]:
		var c := color_value as Color
		assert_true(c.r >= 0.0 and c.r <= 1.0 and c.g >= 0.0 and c.g <= 1.0 and c.b >= 0.0 and c.b <= 1.0)
	host.free()


func test_view_guns_are_detailed_sculpted_pbr_weapons_not_flat_blocks() -> void:
	for weapon_id in WEAPON_IDS:
		var pair := _new_armed_mission(weapon_id)
		var mission: Variant = pair["mission"]
		var view_mesh := mission._weapon_mesh.mesh as ArrayMesh
		assert_is_not_null(view_mesh, "%s view gun should be an ArrayMesh" % weapon_id)
		if view_mesh == null:
			mission.free()
			continue
		assert_greater_equal(view_mesh.get_surface_count(), 5, "%s view gun should keep separate wood/steel/brass surfaces" % weapon_id)
		var view_tris := _mesh_triangles(view_mesh)
		assert_greater(view_tris, 3000, "%s view gun lost sculpted geometry detail" % weapon_id)
		var world_mesh := mission._prepared_model_mesh(weapon_id) as Mesh
		assert_is_not_null(world_mesh)
		if world_mesh != null:
			assert_greater(view_tris, _mesh_triangles(world_mesh), "%s first-person gun should carry more detail than the world model" % weapon_id)
		var names := _surface_names(view_mesh)
		assert_false(names.has("sleeve_ally") or names.has("glove"), "%s view gun must be gun-only; arms come from rigged characters" % weapon_id)
		assert_true(names.has("steel") or names.has("steel_dark"), "%s view gun should use steel materials" % weapon_id)
		assert_true(names.has("wood") or names.has("wood_dark"), "%s view gun should use wood furniture materials" % weapon_id)
		var checked_steel := false
		var checked_wood := false
		for i in range(view_mesh.get_surface_count()):
			var mat := view_mesh.surface_get_material(i) as StandardMaterial3D
			assert_is_not_null(mat, "%s surface %d should have a PBR StandardMaterial3D" % [weapon_id, i])
			if mat == null:
				continue
			var mat_name := str(mat.resource_name)
			if mat_name in ["glass_dark", "lens_amber"]:
				assert_less_equal(mat.roughness, 0.35, "scope glass should be glossy")
				continue
			assert_is_not_null(mat.albedo_texture, "%s/%s needs an albedo texture" % [weapon_id, mat_name])
			assert_true(mat.normal_enabled and mat.normal_texture != null, "%s/%s needs a normal map" % [weapon_id, mat_name])
			assert_is_not_null(mat.roughness_texture, "%s/%s needs a roughness map" % [weapon_id, mat_name])
			if str(mat.resource_name) in ["steel", "steel_dark", "steel_light", "chrome", "brass"]:
				checked_steel = true
				assert_is_not_null(mat.metallic_texture, "%s/%s needs a metallic map" % [weapon_id, mat.resource_name])
				assert_greater(mat.albedo_color.r, 0.25, "%s/%s should be calibrated metal, not flat black" % [weapon_id, mat.resource_name])
				if mat.albedo_texture != null:
					assert_true(mat.albedo_texture.resource_path.ends_with("char_weapon_steel.png"))
			if str(mat.resource_name) in ["wood", "wood_light", "wood_dark", "wood_red"]:
				checked_wood = true
				assert_true(mat.albedo_texture.resource_path.ends_with("char_weapon_wood.png"))
		assert_true(checked_steel, "%s view gun should surface a PBR metal recipe" % weapon_id)
		assert_true(checked_wood, "%s view gun should surface a PBR wood recipe" % weapon_id)
		var bounds := view_mesh.get_aabb()
		var min_length := 0.25 if weapon_id == "pistol_1911" else 0.35
		assert_greater(bounds.size.z, min_length, "%s view gun length should be realistic" % weapon_id)
		assert_less(bounds.size.x, 0.65, "%s view gun should not include baked arm/glove geometry" % weapon_id)
		var pose: Dictionary = mission._weapon_pose
		assert_true(bounds.has_point(pose["sight_rear"] as Vector3), "%s rear sight anchor should sit on the view gun" % weapon_id)
		assert_true(bounds.has_point(pose["sight_front"] as Vector3), "%s front sight anchor should sit on the view gun" % weapon_id)
		var rig: ViewmodelRig = mission._viewmodel_rig
		assert_is_not_null(rig, "%s should build rigged first-person arms" % weapon_id)
		if rig != null:
			assert_true(rig.is_rigged(), "%s viewmodel arms should be rigged GLB arms" % weapon_id)
			assert_true(rig.get_arm_material() is ShaderMaterial)
			assert_less(rig.actor.mesh_instance.mesh.get_aabb().size.y, 1.0, "arms should be extracted geometry, not a full body mesh")
		mission.free()


func test_ads_anchors_clearance_and_arm_pose_offsets_hold() -> void:
	for weapon_id in WEAPON_IDS:
		var pair := _new_armed_mission(weapon_id)
		var mission: Variant = pair["mission"]
		var camera := pair["camera"] as Camera3D
		var pose: Dictionary = mission._weapon_pose
		var rear: Vector3 = pose["sight_rear"]
		var front: Vector3 = pose["sight_front"]
		var ads_pos: Vector3 = pose["ads_pos"]
		var ads_rot: Vector3 = pose["ads_rot"]
		var eye_relief := float(pose["ads_eye_relief"])
		assert_greater_equal(float(pose["ads_near"]), MissionScript.CAMERA_NEAR_PLANE)
		assert_less(float(pose["ads_near"]), eye_relief, "%s ADS near plane must stay ahead of the rear sight" % weapon_id)
		assert_in_delta((ads_pos + Basis.from_euler(Vector3(deg_to_rad(ads_rot.x), deg_to_rad(ads_rot.y), deg_to_rad(ads_rot.z))) * rear).x, 0.0, 0.001)
		assert_in_delta((ads_pos + Basis.from_euler(Vector3(deg_to_rad(ads_rot.x), deg_to_rad(ads_rot.y), deg_to_rad(ads_rot.z))) * front).x, 0.0, 0.001)
		var rig: ViewmodelRig = mission._viewmodel_rig
		assert_is_not_null(rig)
		if rig == null:
			mission.free()
			continue
		var grip := ViewmodelRig.grip_config(weapon_id)
		mission._aim_blend = 0.0
		mission._aiming = true
		mission._update_feedback_fx(0.0)
		var hip_scale := rig.actor.scale.x
		assert_in_delta(hip_scale, ViewmodelRig.ARM_RIG_SCALE, 0.01)
		var probe_aim := 0.5 if weapon_id == "rifle_30cal" else 1.0
		mission._aim_blend = probe_aim
		mission._update_feedback_fx(0.0)
		if weapon_id != "rifle_30cal":
			assert_less(rig.actor.scale.x, hip_scale, "%s ADS should shrink the first-person arm rig" % weapon_id)
		else:
			assert_less(rig.actor.scale.x, hip_scale, "partial ADS should shrink the first-person arm rig")
		var expected_right: Vector3 = mission._weapon_holder.transform * ((grip["right"] as Vector3) + (grip.get("ads_right_offset", Vector3.ZERO) as Vector3) * probe_aim)
		var expected_left: Vector3 = mission._weapon_holder.transform * ((grip["left"] as Vector3) + (grip.get("ads_left_offset", Vector3.ZERO) as Vector3) * probe_aim)
		assert_less(rig.last_right_target.distance_to(expected_right), 0.002, "%s ADS right grip target should include ADS clearance offset" % weapon_id)
		assert_less(rig.last_left_target.distance_to(expected_left), 0.002, "%s ADS left grip target should include ADS clearance offset" % weapon_id)
		if weapon_id == "mg_browning":
			assert_true(rig.last_right_target.y < -0.25, "MG ADS hand clearance should drop hands below the sight picture")
			assert_true(rig.last_left_target.y < -0.25)
		if weapon_id == "rifle_30cal":
			assert_true(bool(pose["scoped"]))
			mission._aim_blend = 1.0
			mission._update_feedback_fx(0.0)
			assert_false(mission._weapon_holder.visible, "scoped full ADS hides the gun")
			assert_false(rig.visible, "scoped full ADS hides the first-person arms too")
			mission._aim_blend = 0.0
			mission._update_feedback_fx(0.0)
			assert_true(mission._weapon_holder.visible)
			assert_true(rig.visible)
		assert_less(rig.last_right_target.distance_to(mission._weapon_holder.position), 3.0)
		mission.free()


func test_grip_ik_tracks_weapon_stably_across_pose_changes_without_rebuilds() -> void:
	var merc := _make_merc()
	var host := Node3D.new()
	var rig := ViewmodelRig.new()
	var holder := Node3D.new()
	host.add_child(rig)
	host.add_child(holder)
	var poses: Dictionary = {}
	var probe_mission: Variant = MissionScript.new()
	for weapon_id in WEAPON_IDS:
		poses[weapon_id] = probe_mission._weapon_view_pose(weapon_id)
	for weapon_id in WEAPON_IDS:
		assert_true(rig.setup(merc, weapon_id, 0.1), "rig should build for %s" % weapon_id)
		holder.position = (poses[weapon_id]["pos"] as Vector3)
		holder.rotation_degrees = Vector3.ZERO
		rig.update_pose(holder, 0.0, 0.0)
		var mesh_ref := rig.arm_mesh
		var material_ref := rig.get_arm_material()
		var child_count := rig.get_child_count()
		for step in range(40):
			var phase := float(step) / 39.0
			var t := 0.0
			if step >= 10 and step < 20:
				t = float(step - 10) / 9.0
			elif step >= 20 and step < 30:
				t = 1.0
			holder.position = (poses[weapon_id]["pos"] as Vector3).lerp(poses[weapon_id]["ads_pos"] as Vector3, t)
			holder.rotation_degrees = Vector3(0.0, 0.0, 0.0).lerp(poses[weapon_id]["ads_rot"] as Vector3, t) + Vector3(sin(phase * 6.0) * 4.0, cos(phase * 5.0) * 3.0, sin(phase * 8.0) * 25.0 if step >= 30 else 0.0)
			rig.update_pose(holder, t, clampf(phase, 0.0, 1.0))
			assert_eq(rig.arm_mesh, mesh_ref, "per-frame pose updates must not rebuild arm geometry")
			assert_eq(rig.get_child_count(), child_count, "per-frame pose updates must not add nodes")
			if material_ref != null:
				assert_eq(rig.get_arm_material(), material_ref, "per-frame pose updates must not rebuild arm materials")
			var right_wrist := _wrist_in_rig(rig, "RightHand")
			var left_wrist := _wrist_in_rig(rig, "LeftHand")
			assert_true(is_finite(right_wrist.x) and is_finite(right_wrist.y) and is_finite(right_wrist.z))
			assert_true(is_finite(left_wrist.x) and is_finite(left_wrist.y) and is_finite(left_wrist.z))
			assert_less(right_wrist.distance_to(rig.last_right_target), 0.035, "%s right hand should follow its grip target" % weapon_id)
			assert_less(left_wrist.distance_to(rig.last_left_target), 0.035, "%s left hand should follow its grip target" % weapon_id)
			assert_less(rig.last_right_target.length(), 2.0, "grip targets must stay bounded near the camera")
			assert_less(rig.last_left_target.length(), 2.0)
			var hand_scale := rig.actor.scale.x
			assert_true(hand_scale >= ViewmodelRig.ARM_RIG_SCALE_ADS - 0.001 and hand_scale <= ViewmodelRig.ARM_RIG_SCALE + 0.001)
		# Identical pose input reproduces identical hand transforms (deterministic, no drift).
		holder.position = (poses[weapon_id]["pos"] as Vector3)
		holder.rotation_degrees = Vector3.ZERO
		rig.update_pose(holder, 0.0, 0.0)
		var right_a := _wrist_in_rig(rig, "RightHand")
		var left_a := _wrist_in_rig(rig, "LeftHand")
		rig.update_pose(holder, 0.0, 0.0)
		assert_in_delta(_wrist_in_rig(rig, "RightHand").distance_to(right_a), 0.0, 0.0001)
		assert_in_delta(_wrist_in_rig(rig, "LeftHand").distance_to(left_a), 0.0, 0.0001)
		# Small view motion moves the hands with the weapon by the same delta.
		holder.position += Vector3(0.012, -0.018, -0.024)
		rig.update_pose(holder, 0.0, 0.0)
		var right_b := _wrist_in_rig(rig, "RightHand")
		assert_less((right_b - right_a).distance_to(Vector3(0.012, -0.018, -0.024)), 0.03)
		assert_eq(rig.arm_mesh, mesh_ref)
	probe_mission.free()
	host.free()


func test_fallbacks_exist_only_for_missing_assets_and_headless_safety() -> void:
	# Missing view weapon model keeps the primitive fallback path (with magazine and muzzle FX).
	var mission: Variant = MissionScript.new()
	var camera := Camera3D.new()
	mission.add_child(camera)
	mission._camera = camera
	mission._weapon_id = "unknown_weapon"
	mission._weapon_pose = {}
	mission._weapon_params = {}
	mission._build_weapon_view()
	assert_is_not_null(mission._weapon_mesh)
	assert_true(mission._weapon_mesh.mesh is BoxMesh, "missing view asset should fall back to primitive gun")
	assert_is_not_null(mission._weapon_mag)
	assert_is_not_null(mission._muzzle_flash)
	assert_is_null(mission._viewmodel_rig)
	# If rigged character assets are unavailable while a view gun exists, PBR fallback arms are created.
	mission._weapon_holder.free()
	mission._weapon_holder = null
	mission._weapon_mesh = null
	mission._weapon_mag = null
	mission._weapon_id = "rifle_m24"
	mission._build_weapon_view()
	assert_is_not_null(mission._viewmodel_rig)
	if mission._viewmodel_rig != null:
		camera.remove_child(mission._viewmodel_rig)
		mission._viewmodel_rig.free()
		mission._viewmodel_rig = null
	mission._add_fallback_view_arms()
	assert_is_not_null(mission._viewmodel_fallback_arms)
	if mission._viewmodel_fallback_arms != null:
		for node_name in ["FallbackViewArmR", "FallbackViewArmL", "FallbackViewHandR", "FallbackViewHandL"]:
			var node := mission._viewmodel_fallback_arms.get_node_or_null(node_name) as MeshInstance3D
			assert_is_not_null(node, "missing fallback arm part %s" % node_name)
			if node != null:
				var mat := node.material_override as StandardMaterial3D
				assert_is_not_null(mat)
				if mat != null:
					assert_is_not_null(mat.albedo_texture, "fallback arm PBR material should still be textured")
	mission.free()
	# Rig and pose calls stay safe without a scene tree, merc, holder, or ancestors.
	var orphan := ViewmodelRig.new()
	assert_is_null(orphan.get_arm_material())
	orphan.update_pose(null, 0.0, 0.0)
	assert_false(orphan.is_rigged())
	var setup_null := orphan.setup(null, "rifle_m24", 0.0)
	assert_true(setup_null, "null active merc should fall back to the default character asset")
	if setup_null:
		orphan.update_pose(null, 0.0, 0.0)
		var holder := Node3D.new()
		orphan.add_child(holder)
		holder.position = Vector3(0.2, -0.2, -0.4)
		orphan.update_pose(holder, 0.5, 0.2)
		assert_true(orphan.is_rigged())
		holder.free()
	orphan.free()
