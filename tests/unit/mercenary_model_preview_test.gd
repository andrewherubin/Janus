extends "res://tests/framework/test_case.gd"

## Headless tests for the reusable 3D mercenary model preview component.

const MODEL_SLEEVE_TEST := "res://game/assets/models/view_rifle_m24.obj"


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
	merc.uniform_palette = "slate"
	merc.skin_tone = "fair"
	merc.helmet_variant = "field_cap"
	merc.gear_variant = "medic_satchel"
	return merc


func test_preview_builds_headless_stage_environment_lights_and_model() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	assert_eq(preview.get_merc(), merc)
	assert_true(preview.is_using_models(), "imported modular ally models should be used")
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
	assert_is_not_null(root.get_node_or_null("Torso"))
	assert_is_not_null(root.get_node_or_null("LegL"))
	assert_is_not_null(root.get_node_or_null("LegR"))
	assert_is_not_null(root.get_node_or_null("ArmL"))
	assert_is_not_null(root.get_node_or_null("ArmR"))
	assert_is_not_null(root.get_node_or_null("Gun/GunMesh"))
	var gun_mesh := root.get_node_or_null("Gun/GunMesh") as MeshInstance3D
	assert_is_not_null(gun_mesh)
	if gun_mesh != null:
		var gun_wood := _find_override_material(gun_mesh, "wood")
		assert_is_not_null(gun_wood, "preview weapon should use character wood material")
		if gun_wood != null:
			assert_is_not_null(gun_wood.albedo_texture)
			assert_true(gun_wood.normal_enabled)
	assert_is_not_null(preview.get_viewport_node().get_node_or_null("ShowroomBackdrop"))
	assert_is_not_null(preview.get_viewport_node().get_node_or_null("ShowroomFloor"))
	assert_greater_equal(preview.get_light_nodes().size(), 4)
	assert_less(preview.get_camera().position.z, 3.8, "showroom camera should frame the character tighter")

	preview.set_merc(null)
	assert_is_null(preview.get_merc())
	assert_false(preview.get_container().visible)
	assert_is_not_null(preview.get_model_root())
	assert_eq(preview.get_model_root().get_child_count(), 0)
	preview.free()


func test_preview_applies_identity_material_overrides_and_attachments() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	var root := preview.get_model_root()
	var torso := root.get_node("Torso") as MeshInstance3D
	assert_eq(_find_override_color(torso, "uniform_ally"), IdentityRules.uniform_color("slate"))
	assert_eq(_find_override_color(torso, "skin"), IdentityRules.skin_color("fair"))
	assert_eq(_find_override_color(torso, "helmet_ally"), IdentityRules.helmet_color("field_cap", "slate"))
	var leather_mat := _find_override_material(torso, "leather")
	assert_is_not_null(leather_mat, "preview should texture non-identity leather surfaces too")
	if leather_mat != null:
		assert_is_not_null(leather_mat.albedo_texture)
		assert_true(leather_mat.normal_enabled)
		assert_is_not_null(leather_mat.normal_texture)
		assert_is_not_null(leather_mat.roughness_texture)
	var uniform_mat := _find_override_material(torso, "uniform_ally")
	assert_is_not_null(uniform_mat)
	if uniform_mat != null:
		assert_is_not_null(uniform_mat.albedo_texture)
		assert_true(uniform_mat.normal_enabled)
		assert_is_not_null(uniform_mat.roughness_texture)
		assert_is_not_null(uniform_mat.ao_texture)
		assert_true(uniform_mat.ao_enabled)
	var skin_mat := _find_override_material(torso, "skin")
	assert_is_not_null(skin_mat)
	if skin_mat != null:
		assert_is_not_null(skin_mat.albedo_texture)
		assert_true(skin_mat.normal_enabled)
		assert_is_not_null(skin_mat.roughness_texture)
	var helmet_mat := _find_override_material(torso, "helmet_ally")
	assert_is_not_null(helmet_mat)
	if helmet_mat != null:
		assert_is_not_null(helmet_mat.albedo_texture)
		assert_is_not_null(helmet_mat.metallic_texture)
		assert_true(helmet_mat.metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE)
	var arm := root.get_node("ArmL") as MeshInstance3D
	assert_eq(_find_override_color(arm, "sleeve_ally"), IdentityRules.uniform_color("slate"))
	var leg := root.get_node("LegL") as MeshInstance3D
	assert_eq(_find_override_color(leg, "uniform_ally_dark"), IdentityRules.uniform_dark_color("slate"))
	var style_root := root.get_node_or_null("AppearanceStyle")
	assert_is_not_null(style_root)
	assert_is_not_null(style_root.get_node_or_null("Class_support"))
	assert_is_not_null(style_root.get_node_or_null("Gear_medic_satchel"))
	assert_is_not_null(style_root.get_node_or_null("Helmet_field_cap"))
	preview.free()


func test_preview_primitive_fallback_when_models_unavailable() -> void:
	var preview := MercenaryModelPreview.new()
	preview.force_fallback = true
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	assert_false(preview.is_using_models())
	var root := preview.get_model_root()
	assert_is_not_null(root)
	var torso := root.get_node_or_null("FallbackTorso") as MeshInstance3D
	assert_is_not_null(torso)
	assert_true(torso.material_override is StandardMaterial3D)
	assert_eq((torso.material_override as StandardMaterial3D).albedo_color, IdentityRules.uniform_color("slate"))
	var head := root.get_node_or_null("FallbackHead") as MeshInstance3D
	assert_is_not_null(head)
	assert_is_not_null(root.get_node_or_null("FallbackHelmet"))
	assert_is_not_null(root.get_node_or_null("FallbackLeg"))
	assert_is_not_null(root.get_node_or_null("FallbackArm"))
	assert_is_not_null(root.get_node_or_null("Gun/GunFallback"))
	assert_is_not_null(root.get_node_or_null("AppearanceStyle"))

	var empty_loader := MercenaryModelPreview.new()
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

	assert_eq(MercenaryModelPreview.weapon_model_for_class("vanguard"), "rifle_m24")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("marksman"), "shotgun_12ga")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("support"), "pistol_1911")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("specialist"), "rifle_30cal")
	assert_eq(MercenaryModelPreview.weapon_model_for_class("unknown"), "rifle_m24")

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
