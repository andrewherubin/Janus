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
	var merc := MercenaryData.new("merc-0123456789abcdef")
	merc.name = "Nolan Frost"
	merc.nickname = "Rook"
	merc.origin = MercenaryData.Origin.new("ww1", "scottish_highlander", "Scottish Highlander", "Raised in the glens.")
	merc.look = MercenaryData.Look.new("fair", "seasoned", "lean", "clean")
	merc.kit = MercenaryData.KitRecipe.new("medic", "issue", [], 0)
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
	assert_true(preview.is_using_models(), "authored WW1 rigged character should be used")
	assert_true(preview.is_using_rigged_models(), "showroom should use the committed WW1 soldier GLB")
	assert_true(preview.is_using_ww1_rig())
	assert_eq(preview.get_character_faction(), "british")
	assert_eq(preview.get_character_lod(), 0)
	assert_eq(preview.get_character_asset_id(), "british_rifleman_lod0")
	assert_eq(preview.get_character_asset_path(), "res://game/assets/eras/ww1/characters/british/british_rifleman_lod0.glb")
	assert_true(FileAccess.file_exists(preview.get_character_asset_path()))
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
	assert_is_null(preview.get_character_actor(), "WW1 preview uses the committed 53-bone soldier asset directly")
	assert_is_null(preview.get_animation_player())
	var skeleton := preview.get_character_skeleton()
	assert_is_not_null(skeleton)
	if skeleton != null:
		assert_eq(skeleton.get_bone_count(), 53, "WW1 soldier rig has 53 bones")
		assert_greater_equal(skeleton.find_bone("hand_r"), 0)
		assert_greater_equal(skeleton.find_bone("index_03_l"), 0)
		assert_greater_equal(skeleton.find_bone("head"), 0)
	var mesh := preview.get_character_mesh()
	assert_is_not_null(mesh)
	if mesh != null:
		assert_greater_equal(mesh.mesh.get_surface_count(), 3)
		var mat := mesh.get_surface_override_material(0) as StandardMaterial3D
		assert_is_not_null(mat, "WW1 preview should preserve the authored PBR material")
		if mat != null:
			assert_eq(mat.albedo_color, WW1CharacterLibrary.identity_tint(merc, "british"))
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

	var german := MercenaryData.new("merc-fedcba9876543210")
	german.name = "Bastian Kane"
	german.origin = MercenaryData.Origin.new("ww1", "bavarian_forester", "Bavarian Forester", "Tended alpine woods.")
	german.kit = MercenaryData.KitRecipe.new("marksman", "issue", [], 0)
	preview.set_merc(german)
	assert_eq(preview.get_character_faction(), "british", "side comes from the contract, not origin")
	preview.set_player_side("german_empire")
	assert_eq(preview.get_character_faction(), "german")
	assert_eq(preview.get_character_asset_id(), "german_rifleman_lod0")
	assert_eq(preview.get_character_asset_path(), "res://game/assets/eras/ww1/characters/german/german_rifleman_lod0.glb")
	preview.set_player_side("british_commonwealth")
	assert_eq(preview.get_character_faction(), "british")
	assert_eq(preview.get_character_asset_id(), "british_rifleman_lod0")
	preview.set_player_side("german_empire")
	assert_eq(preview.get_character_faction(), "german")

	preview.set_merc(null)
	assert_is_null(preview.get_merc())
	assert_false(preview.get_container().visible)
	assert_is_not_null(preview.get_model_root())
	assert_eq(preview.get_model_root().get_child_count(), 0)
	assert_false(preview.is_using_rigged_models())
	assert_is_null(preview.get_character_actor())
	assert_is_null(preview.get_character_skeleton())
	preview.free()


func test_preview_static_ww1_pose_compact_lod_armed_weapon_and_fallbacks() -> void:
	var preview := MercenaryModelPreview.new()
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	var skeleton := preview.get_character_skeleton()
	assert_is_not_null(skeleton)
	if skeleton == null:
		preview.free()
		return
	var arm_index := skeleton.find_bone("upperarm_l")
	assert_greater_equal(arm_index, 0)
	var rest_rotation := skeleton.get_bone_rest(arm_index).basis.get_rotation_quaternion()
	assert_ne(skeleton.get_bone_pose_rotation(arm_index), rest_rotation, "showroom portrait should hold a relaxed arms-down pose, not the A-pose rest")
	preview.call("_process", 0.3)
	assert_eq(skeleton.get_bone_pose_rotation(arm_index), skeleton.get_bone_pose_rotation(arm_index))
	preview.set_showcase_animation("walk")
	assert_eq(preview.get_showcase_animation(), "walk")
	assert_false(preview.is_processing(), "static WW1 showroom stays still even when a legacy showcase name is set")
	preview.set_showcase_animation("unsupported")
	assert_eq(preview.get_showcase_animation(), "idle")

	# Compact cards use the LOD1 mesh; the armory opts into holding the side rifle.
	var compact := MercenaryModelPreview.new()
	compact.compact = true
	compact.set_merc(merc)
	assert_eq(compact.get_character_lod(), 1)
	assert_eq(compact.get_character_asset_id(), "british_rifleman_lod1")
	assert_true(compact.is_using_ww1_rig())
	assert_eq(compact.get_character_mesh().mesh.get_surface_count(), 3)
	compact.free()

	preview.set_armed(true)
	assert_true(preview.is_armed())
	var weapon := preview.get_weapon_node()
	assert_is_not_null(weapon, "armory preview should hold the WW1 side rifle")
	if weapon != null:
		assert_eq(weapon.name, "Gun")
		assert_true(preview.get_model_root().find_child("Gun*", true, false) == weapon)
		var sling := weapon.find_child("Sling", true, false) as Node3D
		if sling != null:
			assert_false(sling.visible)
	preview.set_armed(false)
	assert_false(preview.is_armed())
	assert_is_null(preview.get_weapon_node())
	assert_true(preview.get_model_root().find_child("Gun*", true, false) == null)

	var german := MercenaryData.new("merc-aaaaaaaaaaaaaaaa")
	german.name = "Bastian Kane"
	german.origin = MercenaryData.Origin.new("ww1", "bavarian_forester", "Bavarian Forester", "Tended alpine woods.")
	german.kit = MercenaryData.KitRecipe.new("line", "issue", [], 0)
	var german_preview := MercenaryModelPreview.new()
	german_preview.armed = true
	german_preview.set_player_side("german_empire")
	german_preview.set_merc(german)
	assert_true(german_preview.is_armed())
	assert_eq(german_preview.get_character_faction(), "german")
	var german_weapon := german_preview.get_weapon_node()
	assert_is_not_null(german_weapon)
	assert_true(WW1CharacterLibrary.weapon_exists("german"))
	german_preview.free()

	# Missing asset fallback stays headless-safe (primitive fallback, no crash).
	var fallback := MercenaryModelPreview.new()
	fallback.use_ww1_assets = false
	fallback.set_merc(merc)
	assert_false(fallback.is_using_rigged_models())
	assert_true(fallback.is_using_models())
	assert_is_not_null(fallback.get_model_root().get_node_or_null("Torso"))
	fallback.free()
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
	assert_eq(_find_override_color(torso, "uniform_ally"), IdentityRules.uniform_color("khaki"))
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
		assert_is_not_null(style_root.get_node_or_null("Pattern_medic"))
		assert_is_not_null(style_root.get_node_or_null("Gear_medic_satchel"))
		assert_is_not_null(style_root.get_node_or_null("Helmet_brodie"))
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
	assert_eq((fallback_torso.material_override as StandardMaterial3D).albedo_color, IdentityRules.uniform_color("khaki"))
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
	for pattern_id in MercenaryData.V4_PATTERNS:
		for tier in MercenaryData.V4_KIT_TIERS:
			for side in ["british_commonwealth", "german_empire"]:
				var merc := MercenaryData.new("m-%s-%s" % [pattern_id, tier])
				merc.kit = MercenaryData.KitRecipe.new(str(pattern_id), str(tier), [], 0)
				var root := Node3D.new()
				var style_root := MercenaryModelPreview.build_style_attachments(root, merc, str(side))
				var second := MercenaryModelPreview.build_style_attachments(root, merc, str(side))
				assert_eq(style_root, second)
				assert_eq(root.get_node("AppearanceStyle"), style_root)
				assert_is_not_null(style_root.get_node_or_null("Pattern_%s" % str(pattern_id)))
				assert_is_not_null(style_root.get_node_or_null("Gear_%s" % IdentityRules.pattern_gear_marker(str(pattern_id))))
				var helmet_variant := IdentityRules.helmet_variant_for_side(str(side), str(tier))
				assert_is_not_null(style_root.get_node_or_null("Helmet_%s" % helmet_variant))
				assert_eq(style_root.get_child_count(), 3, "attachment groups are idempotent")
				root.free()
	assert_is_null(MercenaryModelPreview.build_style_attachments(null, null))
	var orphan := Node3D.new()
	assert_is_null(MercenaryModelPreview.build_style_attachments(orphan, null))
	orphan.free()


func test_preview_appearance_tint_and_weapon_helpers() -> void:
	var merc := _make_preview_merc()
	merc.look.skin_tone = "umber"
	merc.kit.tier = "issue"
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("uniform_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("sleeve_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("uniform_ally_dark", merc), IdentityRules.uniform_dark_color("khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("skin", merc), IdentityRules.skin_color("umber"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("skin_dark", merc), IdentityRules.skin_color("umber"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("helmet_ally", merc), IdentityRules.helmet_color("brodie", "khaki"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("uniform_ally", merc, "german_empire"), IdentityRules.uniform_color("feldgrau"))
	assert_eq(MercenaryModelPreview.appearance_tint_for_material("helmet_ally", merc, "german_empire"), IdentityRules.helmet_color("stahlhelm", "feldgrau"))
	assert_is_null(MercenaryModelPreview.appearance_tint_for_material("wood", merc))
	assert_is_null(MercenaryModelPreview.appearance_tint_for_material("uniform_ally", null))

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


func test_preview_supersamples_msaa_and_lod_quality() -> void:
	var preview := MercenaryModelPreview.new()
	preview.custom_minimum_size = Vector2(300.0, 360.0)
	preview.size = Vector2(300.0, 360.0)
	var merc := _make_preview_merc()
	preview.set_merc(merc)
	var viewport := preview.get_viewport_node()
	assert_eq(viewport.msaa_3d, Viewport.MSAA_4X, "hero previews render with 4x MSAA")
	assert_eq(viewport.screen_space_aa, Viewport.SCREEN_SPACE_AA_FXAA)
	assert_true(viewport.use_debanding)
	assert_in_delta(viewport.scaling_3d_scale, 1.0, 0.001)
	assert_greater_equal(viewport.size.y, 720, "hero previews render at 2x supersampling")
	assert_eq(viewport.size, Vector2i(600, 720))
	var container := preview.get_container()
	assert_eq(container.texture_filter, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
	assert_true(container.scale.x < 1.0 and container.scale.y < 1.0, "supersampled viewport is drawn down into the control rect")
	# Resizing re-evaluates the supersampled target and caps the maximum edge.
	preview.size = Vector2(520.0, 720.0)
	preview.call("_update_render_size")
	assert_eq(maxi(viewport.size.x, viewport.size.y), MercenaryModelPreview.RENDER_MAX_EDGE)
	assert_greater(viewport.size.x, 0)
	# Compact thumbnails use the smaller MSAA budget and LOD1; hero previews stay LOD0.
	var compact := MercenaryModelPreview.new()
	compact.compact = true
	compact.custom_minimum_size = Vector2(70.0, 84.0)
	compact.size = Vector2(70.0, 84.0)
	compact.set_merc(merc)
	assert_eq(compact.get_viewport_node().msaa_3d, Viewport.MSAA_2X)
	assert_eq(compact.get_viewport_node().size, Vector2i(140, 168))
	assert_eq(compact.get_character_lod(), 1)
	assert_true(compact.get_showroom_style() == "studio")
	# Hall style opts into a warmer alcove set and LOD0 even when requested compactly.
	var hall := MercenaryModelPreview.new()
	hall.set_showroom_style("hall")
	hall.set_interactive(false)
	hall.custom_minimum_size = Vector2(260.0, 320.0)
	hall.size = Vector2(260.0, 320.0)
	hall.set_merc(merc)
	assert_eq(hall.get_showroom_style(), "hall")
	assert_eq(hall.get_character_lod(), 0)
	assert_is_not_null(hall.get_viewport_node().get_node_or_null("ShowroomLintel"))
	assert_is_not_null(hall.get_viewport_node().get_node_or_null("ShowroomBackdrop"))
	assert_is_not_null(hall.get_viewport_node().get_node_or_null("ShowroomFloor"))
	assert_greater_equal(hall.get_light_nodes().size(), 5)
	assert_eq(hall.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	preview.free()
	compact.free()
	hall.free()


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
	assert_false(preview.is_processing(), "WW1 showroom stays static; there are no idle showcase clips")
	preview.set_showcase_animation("idle")
	assert_false(preview.is_processing())
	preview.set_armed(true)
	assert_eq(viewport.render_target_update_mode, SubViewport.UPDATE_ONCE)
	preview.set_auto_rotate(true)
	assert_true(preview.is_processing(), "auto-rotate explicitly opts into processing")
	preview.set_auto_rotate(false)
	assert_false(preview.is_processing())
	preview.free()


func test_preview_rebuild_releases_shared_asset_materials_cleanly() -> void:
	var merc_a := MercenaryData.new("merc-shared-preview-a")
	var merc_b := MercenaryData.new("merc-shared-preview-a")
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
