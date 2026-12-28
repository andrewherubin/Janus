extends "res://tests/framework/test_case.gd"

## Headless tests for the reusable 3D mercenary model preview component.

const MODEL_SLEEVE_TEST := "res://game/assets/models/ally_arm_r.obj"


func _find_override_material(mesh_instance: MeshInstance3D, material_name: String) -> StandardMaterial3D:
	if mesh_instance == null or mesh_instance.mesh == null:
		return null
	for i in range(mesh_instance.mesh.get_surface_count()):
		var source := mesh_instance.mesh.surface_get_material(i)
		if source is StandardMaterial3D and str((source as StandardMaterial3D).resource_name) == material_name:
			var override := mesh_instance.get_surface_override_material(i)
			if override is StandardMaterial3D:
				return override as StandardMaterial3D
	return null


func _find_override_color(mesh_instance: MeshInstance3D, material_name: String) -> Variant:
	var mat := _find_override_material(mesh_instance, material_name)
	return mat.albedo_color if mat != null else null


func _make_preview_merc() -> MercenaryData:
	var merc := MercenaryData.new("preview-merc-1", "support", "rare", 2)
	merc.name = "Nolan Frost"
	merc.callsign = "Rook"
	merc.uniform_palette = "slate"
	merc.skin_tone = "fair"
	merc.helmet_variant = "field_cap"
	merc.gear_variant = "medic_satchel"
	return merc


func _find_bone_index(skeleton: Skeleton3D, bone_name: String) -> int:
	for i in range(skeleton.get_bone_count()):
		if skeleton.get_bone_name(i) == bone_name:
			return i
	return -1


func test_preview_builds_rigged_showroom_character_and_stage() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	assert_eq(preview.get_merc(), merc)
	assert_true(preview.is_using_models(), "authored rigged character should be used")
	assert_true(preview.is_using_rigged_models(), "showroom should use the rigged GLB character")
	var expected_asset := CharacterAssetLibrary.mercenary_asset_for(merc)
	assert_true(CharacterAssetLibrary.has_asset(expected_asset))
	assert_eq(preview.get_character_asset_id(), expected_asset)
	var viewport := preview.get_viewport_node()
	assert_is_not_null(viewport)
	assert_true(viewport.own_world_3d)
	assert_true(viewport.size.x > 0 and viewport.size.y > 0)
	var container := preview.get_container()
	assert_is_not_null(container)
	assert_true(container.stretch)
	assert_true(container.visible)
	assert_is_not_null(preview.get_world_environment())
	assert_is_not_null(preview.get_world_environment().environment)
	var camera := preview.get_camera()
	assert_is_not_null(camera)
	assert_true(camera.current)
	assert_greater_equal(preview.get_light_nodes().size(), 3)
	assert_is_not_null(preview.get_stage())
	var root := preview.get_model_root()
	assert_is_not_null(root)
	var actor := preview.get_character_actor()
	assert_is_not_null(actor)
	if actor != null:
		assert_true(actor.is_valid_actor())
		assert_eq(actor.asset_id, expected_asset)
		assert_in_delta(actor.position.y, -0.80, 0.001, "feet should rest on the showroom pedestal")
		assert_is_not_null(actor.skeleton)
		assert_eq(actor.skeleton.get_bone_count(), CharacterAssetLibrary.BONE_COUNT)
		assert_is_not_null(actor.animation_player)
		assert_true(actor.get_clip_names().has("walk"))
		assert_true(actor.get_clip_names().has("run"))
		assert_eq(preview.get_animation_player(), actor.animation_player)
		assert_eq(preview.get_showcase_animation(), "idle")
		assert_eq(actor.current_clip, "walk", "idle holds the neutral walk frame as a still portrait")
		assert_in_delta(actor.get_current_time(), 0.0, 0.001)
		var mesh := actor.mesh_instance
		assert_is_not_null(mesh)
		assert_greater_equal(mesh.mesh.get_surface_count(), 1)
		var mat := mesh.get_surface_override_material(0) as StandardMaterial3D
		assert_is_not_null(mat, "rigged preview should tint the authored PBR material")
		if mat != null:
			assert_eq(mat.albedo_color, CharacterAssetLibrary.identity_tint(merc))
			assert_is_not_null(mat.albedo_texture)
			assert_is_not_null(mat.normal_texture)
			assert_is_not_null(mat.roughness_texture)
			assert_is_not_null(mat.metallic_texture)
			assert_true(mat.normal_enabled)
	assert_is_not_null(root.get_node_or_null("CharacterRig"))
	assert_is_null(root.get_node_or_null("Gun"), "showroom portraits should not display a weapon")
	assert_true(root.find_child("Gun*", true, false) == null, "no rigged or fallback weapon mesh should render in the showroom")
	assert_is_not_null(preview.get_viewport_node().get_node_or_null("ShowroomBackdrop"))
	assert_is_not_null(preview.get_viewport_node().get_node_or_null("ShowroomFloor"))
	assert_greater_equal(preview.get_light_nodes().size(), 4)
	assert_less(preview.get_camera().position.z, 3.8, "showroom camera should frame the character tighter")

	var female := MercenaryData.new("preview-merc-f", "marksman", "common", 1)
	female.name = "Ada Ashby"
	preview.set_merc(female)
	assert_eq(preview.get_character_asset_id(), CharacterAssetLibrary.mercenary_asset_for(female), "female identities use the selected WWII-era female rigged asset")
	assert_true(preview.get_character_asset_id() in ["female_pilot", "jungle_explorer", "female_mechanic"])

	preview.set_merc(null)
	assert_is_null(preview.get_merc())
	assert_false(preview.get_container().visible)
	assert_is_not_null(preview.get_model_root())
	assert_eq(preview.get_model_root().get_child_count(), 0)
	assert_false(preview.is_using_rigged_models())
	assert_is_null(preview.get_character_actor())
	preview.free()


func test_preview_drives_walk_run_and_idle_clips_on_the_skeleton() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	var actor := preview.get_character_actor()
	assert_is_not_null(actor)
	if actor == null:
		preview.free()
		return
	var skeleton := actor.skeleton
	var leg_index := _find_bone_index(skeleton, "LeftUpLeg")
	assert_greater_equal(leg_index, 0)
	var idle_rotation := skeleton.get_bone_pose_rotation(leg_index)
	assert_eq(actor.current_clip, "walk")
	preview.call("_process", 0.3)
	assert_in_delta(actor.get_current_time(), 0.0, 0.001, "default showroom portrait should stand still")
	assert_true(idle_rotation == skeleton.get_bone_pose_rotation(leg_index), "still portrait should not advance the walk cycle")
	preview.set_showcase_animation("walk")
	preview.call("_process", 0.3)
	assert_greater(actor.get_current_time(), 0.2, "explicit walk showcase should still advance the walk cycle when requested")
	var walk_rotation := skeleton.get_bone_pose_rotation(leg_index)
	assert_true(idle_rotation != walk_rotation, "seeking the walk clip should pose the skeleton")
	preview.set_showcase_animation("run")
	assert_eq(preview.get_showcase_animation(), "run")
	assert_eq(actor.current_clip, "run")
	preview.call("_process", 0.2)
	assert_greater(actor.get_current_time(), 0.1)
	preview.set_showcase_animation("idle")
	assert_eq(preview.get_showcase_animation(), "idle")
	assert_eq(actor.current_clip, "walk", "no idle clip exists; idle holds the neutral walk frame")
	assert_in_delta(actor.get_current_time(), 0.0, 0.001)
	preview.set_showcase_animation("unsupported")
	assert_eq(preview.get_showcase_animation(), "idle")
	preview.free()


func test_preview_legacy_modular_and_primitive_fallbacks() -> void:
	var merc := _make_preview_merc()
	var legacy := MercenaryModelPreview.new()
	legacy.use_rigged_assets = false
	legacy.set_merc(merc)
	assert_false(legacy.is_using_rigged_models())
	assert_true(legacy.is_using_models(), "legacy modular models remain available as fallback")
	var legacy_root := legacy.get_model_root()
	assert_is_not_null(legacy_root.get_node_or_null("Torso"))
	assert_is_not_null(legacy_root.get_node_or_null("LegL"))
	assert_is_not_null(legacy_root.get_node_or_null("LegR"))
	assert_is_not_null(legacy_root.get_node_or_null("ArmL"))
	assert_is_not_null(legacy_root.get_node_or_null("ArmR"))
	var torso := legacy_root.get_node("Torso") as MeshInstance3D
	assert_eq(_find_override_color(torso, "uniform_ally"), IdentityRules.uniform_color("slate"))
	assert_eq(_find_override_color(torso, "skin"), IdentityRules.skin_color("fair"))
	var uniform_mat := _find_override_material(torso, "uniform_ally")
	assert_is_not_null(uniform_mat)
	if uniform_mat != null:
		assert_is_not_null(uniform_mat.albedo_texture)
		assert_true(uniform_mat.normal_enabled)
		assert_is_not_null(uniform_mat.roughness_texture)
		assert_is_not_null(uniform_mat.ao_texture)
	var style_root := legacy_root.get_node_or_null("AppearanceStyle")
	assert_is_not_null(style_root)
	if style_root != null:
		assert_is_not_null(style_root.get_node_or_null("Class_support"))
		assert_is_not_null(style_root.get_node_or_null("Gear_medic_satchel"))
		assert_is_not_null(style_root.get_node_or_null("Helmet_field_cap"))
	legacy.free()

	var preview := MercenaryModelPreview.new()
	preview.force_fallback = true
	preview.set_merc(merc)
	assert_false(preview.is_using_models())
	assert_false(preview.is_using_rigged_models())
	var root := preview.get_model_root()
	assert_is_not_null(root)
	var fallback_torso := root.get_node_or_null("FallbackTorso") as MeshInstance3D
	assert_is_not_null(fallback_torso)
	assert_true(fallback_torso.material_override is StandardMaterial3D)
	assert_eq((fallback_torso.material_override as StandardMaterial3D).albedo_color, IdentityRules.uniform_color("slate"))
	var head := root.get_node_or_null("FallbackHead") as MeshInstance3D
	assert_is_not_null(head)
	assert_is_not_null(root.get_node_or_null("FallbackHelmet"))
	assert_is_not_null(root.get_node_or_null("FallbackLeg"))
	assert_is_not_null(root.get_node_or_null("FallbackArm"))
	assert_is_null(root.get_node_or_null("Gun"), "fallback showroom portraits should also be unarmed")
	assert_is_not_null(root.get_node_or_null("AppearanceStyle"))

	var empty_loader := MercenaryModelPreview.new()
	empty_loader.use_rigged_assets = false
	empty_loader.mesh_loader = func(_model_name: String) -> Mesh: return null
	empty_loader.set_merc(merc)
	assert_false(empty_loader.is_using_models())
	assert_is_not_null(empty_loader.get_model_root().get_node_or_null("FallbackTorso"))
	preview.free()
	empty_loader.free()


func test_preview_turntable_drag_rotation_and_compact_state() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	var start_yaw := preview.get_yaw_degrees()
	preview.call("_process", 0.5)
	assert_in_delta(preview.get_yaw_degrees(), start_yaw, 0.001, "showroom portrait should stand still by default")
	preview.set_auto_rotate(true)
	preview.call("_process", 0.5)
	assert_ne(preview.get_yaw_degrees(), start_yaw)
	preview.set_auto_rotate(false)
	var held_yaw := preview.get_yaw_degrees()
	preview.call("_process", 0.5)
	assert_eq(preview.get_yaw_degrees(), held_yaw)
	preview.rotate_by(30.0)
	assert_in_delta(preview.get_yaw_degrees(), fmod(held_yaw + 30.0, 360.0), 0.001)
	assert_in_delta(preview.get_model_root().rotation_degrees.y, preview.get_yaw_degrees(), 0.001)

	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(10.0, 10.0)
	preview.call("_gui_input", press)
	var before_drag := preview.get_yaw_degrees()
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50.0, 10.0)
	preview.call("_gui_input", motion)
	assert_true(absf(preview.get_yaw_degrees() - before_drag) > 1.0)
	preview.call("_process", 0.5)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(50.0, 10.0)
	preview.call("_gui_input", release)
	preview.free()

	var compact := MercenaryModelPreview.new()
	compact.compact = true
	compact.set_merc(merc)
	assert_eq(compact.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_true(compact.is_using_rigged_models())
	compact.free()


func test_preview_style_attachments_cover_all_variants_idempotently() -> void:
	for class_type in ["vanguard", "marksman", "support", "specialist", "unknown"]:
		for helmet_variant in IdentityRules.HELMET_VARIANTS:
			for gear_variant in IdentityRules.GEAR_LABELS.keys():
				var merc := MercenaryData.new("m-%s-%s" % [class_type, gear_variant], class_type, "common", 1)
				merc.helmet_variant = str(helmet_variant)
				merc.gear_variant = str(gear_variant)
				var root := Node3D.new()
				var style_root := MercenaryModelPreview.build_style_attachments(root, merc)
				var second := MercenaryModelPreview.build_style_attachments(root, merc)
				assert_eq(style_root, second)
				assert_eq(root.get_node("AppearanceStyle"), style_root)
				assert_is_not_null(style_root.get_node_or_null("Class_%s" % class_type))
				assert_is_not_null(style_root.get_node_or_null("Gear_%s" % gear_variant))
				var helmet_node := "Helmet_%s" % str(helmet_variant)
				if str(helmet_variant) == "standard":
					helmet_node = "Helmet_standard"
				assert_is_not_null(style_root.get_node_or_null(helmet_node))
				assert_eq(style_root.get_child_count(), 3, "attachment groups are idempotent")
				root.free()
	assert_is_null(MercenaryModelPreview.build_style_attachments(null, null))
	var orphan := Node3D.new()
	assert_is_null(MercenaryModelPreview.build_style_attachments(orphan, null))
	orphan.free()


func test_preview_appearance_tint_and_weapon_helpers() -> void:
	var merc := _make_preview_merc()
	merc.uniform_palette = "khaki"
	merc.skin_tone = "umber"
	merc.helmet_variant = "netted"
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("uniform_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("sleeve_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("uniform_ally_dark", merc), IdentityRules.uniform_dark_color("khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("skin", merc), IdentityRules.skin_color("umber"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("skin_dark", merc), IdentityRules.skin_color("umber"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("helmet_ally", merc), IdentityRules.helmet_color("netted", "khaki"))
	assert_is_null(MercenaryModelPreview.appearance_tint_for_material("wood", merc))
	assert_is_null(MercenaryModelPreview.appearance_tint_for_material("uniform_ally", null))

	assert_eq(MercenaryModelPreview.weapon_model_for_class("vanguard"), "smle_no1_mk3")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("marksman"), "smle_no1_mk3")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("support"), "webley_mk6")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("specialist"), "smle_no1_mk3")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("unknown"), "smle_no1_mk3")

	assert_eq(MercenaryModelPreview.apply_appearance_overrides(null, null), 0)
	var bare := MeshInstance3D.new()
	assert_eq(MercenaryModelPreview.apply_appearance_overrides(bare, merc), 0)
	bare.free()
	var mesh: Mesh = load(MODEL_SLEEVE_TEST) as Mesh
	assert_is_not_null(mesh)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	assert_greater(MercenaryModelPreview.apply_appearance_overrides(mi, merc), 0)
	assert_eq(MercenaryModelPreview.apply_appearance_overrides(mi, null), 0)
	var retained: Array[Material] = []
	for i in range(mi.mesh.get_surface_count()):
		var override_mat := mi.get_surface_override_material(i)
		if override_mat != null:
			retained.append(override_mat)
	assert_greater(retained.size(), 0)
	mi.free()
	retained.clear()


func test_preview_renders_once_on_change_and_disables_hidden_bay_rendering() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	var viewport := preview.get_viewport_node()
	assert_is_not_null(viewport)
	assert_ne(viewport.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "static platform previews must not continuously re-render")
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_ONCE)
	assert_false(preview.is_processing(), "static idle preview should not run _process every frame")
	preview.set_render_active(false)
	assert_false(preview.is_render_active())
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_DISABLED)
	preview.set_render_active(true)
	assert_true(preview.is_render_active())
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_ONCE)
	preview.rotate_by(15.0)
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_ONCE)
	preview.set_showcase_animation("walk")
	assert_true(preview.is_processing(), "explicit walk showcase enables processing")
	preview.set_showcase_animation("idle")
	assert_false(preview.is_processing())
	preview.set_auto_rotate(true)
	assert_true(preview.is_processing(), "auto-rotate explicitly opts into processing")
	preview.set_auto_rotate(false)
	assert_false(preview.is_processing())
	preview.free()


func test_preview_rebuild_releases_shared_asset_materials_cleanly() -> void:
	var merc_a := MercenaryData.new("shared-preview-a", "vanguard", "common", 1)
	var merc_b := MercenaryData.new("shared-preview-a", "vanguard", "common", 1)
	var preview_a := MercenaryModelPreview.new()
	var preview_b := MercenaryModelPreview.new()
	preview_a.set_merc(merc_a)
	preview_b.set_merc(merc_b)
	assert_eq(preview_a.get_character_asset_id(), preview_b.get_character_asset_id())
	preview_a.set_merc(merc_b)
	assert_true(preview_a.is_using_rigged_models())
	preview_b.set_merc(merc_a)
	assert_true(preview_b.is_using_rigged_models())
	preview_a.free()
	preview_b.free()
