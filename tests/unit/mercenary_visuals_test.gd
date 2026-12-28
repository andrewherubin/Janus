extends "res://tests/framework/test_case.gd"

## Mercenary appearance visuals: portrait, material overrides and gear attachments.

const MissionScript = preload("res://game/src/ui/mission.gd")


func _find_override_color(mesh_instance: MeshInstance3D, material_name: String) -> Variant:
	if mesh_instance == null or mesh_instance.mesh == null:
		return null
	for i in range(mesh_instance.mesh.get_surface_count()):
		var source := mesh_instance.mesh.surface_get_material(i)
		if source is StandardMaterial3D and str((source as StandardMaterial3D).resource_name) == material_name:
			var override := mesh_instance.get_surface_override_material(i)
			if override is StandardMaterial3D:
				return (override as StandardMaterial3D).albedo_color
	return null


func test_portrait_colors_follow_mercenary_identity() -> void:
	var fallback := MercenaryPortrait.colors_for(null)
	assert_true(fallback.has("uniform"))
	var merc := RosterRules.recruit_merc(21, 1, "support")
	var colors := MercenaryPortrait.colors_for(merc)
	assert_eq(colors["uniform"], IdentityRules.uniform_color(merc.uniform_palette))
	assert_eq(colors["skin"], IdentityRules.skin_color(merc.skin_tone))
	assert_eq(colors["helmet"], IdentityRules.helmet_color(merc.helmet_variant, merc.uniform_palette))
	assert_eq(colors["accent"], IdentityRules.class_accent("support"))
	var other := RosterRules.recruit_merc(22, 1, "marksman")
	other.uniform_palette = "slate" if merc.uniform_palette != "slate" else "sand"
	other.skin_tone = "deep"
	other.helmet_variant = "netted"
	var other_colors := MercenaryPortrait.colors_for(other)
	assert_ne(other_colors["uniform"], colors["uniform"])
	assert_eq(other_colors["uniform"], IdentityRules.uniform_color(other.uniform_palette))
	var portrait := MercenaryPortrait.new()
	portrait.set_merc(merc)
	assert_eq(portrait.get_merc(), merc)
	assert_is_null(MercenaryPortrait.colors_for(null).get("missing_key"))
	portrait.free()


func test_appearance_material_tints_and_overrides() -> void:
	var mission: Variant = MissionScript.new()
	var merc := MercenaryData.new("merc-test-style", "vanguard", "common", 1)
	merc.uniform_palette = "khaki"
	merc.skin_tone = "umber"
	merc.helmet_variant = "netted"
	assert_eq(mission._appearance_tint_for_material("uniform_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(mission._appearance_tint_for_material("sleeve_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(mission._appearance_tint_for_material("uniform_ally_dark", merc), IdentityRules.uniform_dark_color("khaki"))
	assert_eq(mission._appearance_tint_for_material("skin", merc), IdentityRules.skin_color("umber"))
	assert_eq(mission._appearance_tint_for_material("skin_dark", merc), IdentityRules.skin_color("umber"))
	assert_eq(mission._appearance_tint_for_material("helmet_ally", merc), IdentityRules.helmet_color("netted", "khaki"))
	assert_is_null(mission._appearance_tint_for_material("wood", merc))
	assert_is_null(mission._appearance_tint_for_material("uniform_ally", null))

	var arm_mesh: Mesh = mission._model_mesh("ally_arm_r")
	assert_is_not_null(arm_mesh)
	var mi := MeshInstance3D.new()
	mi.mesh = arm_mesh
	mission._apply_appearance_material_overrides(mi, merc)
	assert_eq(_find_override_color(mi, "sleeve_ally"), IdentityRules.uniform_color("khaki"))
	assert_eq(_find_override_color(mi, "uniform_ally_dark"), IdentityRules.uniform_dark_color("khaki"))
	assert_is_null(_find_override_color(mi, "wood"))
	mission._apply_appearance_material_overrides(mi, null)
	mission._apply_appearance_material_overrides(null, merc)
	mi.free()
	mission.free()


func test_ally_character_visual_uses_mercenary_appearance() -> void:
	var mission: Variant = MissionScript.new()
	var merc := MercenaryData.new("merc-visual-1", "support", "rare", 2)
	merc.name = "Nolan Frost"
	merc.uniform_palette = "slate"
	merc.skin_tone = "fair"
	merc.helmet_variant = "field_cap"
	merc.gear_variant = "medic_satchel"
	var visual: Dictionary = mission._build_character_visual(
		mission, "ally", "pistol_1911", false, Vector3.ONE, 0.0, merc
	)
	assert_true(bool(visual.get("use_models", false)), "ally visual should use authored character models")
	assert_true(bool(visual.get("rigged", false)), "ally visual should use the rigged GLB character")
	var root := visual.get("root") as Node3D
	assert_is_not_null(root)
	assert_true(bool(root.get_meta("rigged_character", false)))
	var actor := root.get_meta("character_actor") as CharacterActor
	assert_is_not_null(actor)
	if actor != null:
		assert_true(actor.is_valid_actor())
		assert_eq(actor.asset_id, CharacterAssetLibrary.mercenary_asset_for(merc))
		assert_eq(actor.skeleton.get_bone_count(), CharacterAssetLibrary.BONE_COUNT)
		assert_in_delta(actor.position.y, -0.80, 0.01, "ally feet align with the player capsule bottom")
		assert_true(actor.get_clip_names().has("walk"))
		var rig_mesh := actor.mesh_instance
		assert_is_not_null(rig_mesh)
		if rig_mesh != null:
			var rig_mat := rig_mesh.get_surface_override_material(0) as StandardMaterial3D
			assert_is_not_null(rig_mat)
			if rig_mat != null:
				assert_eq(rig_mat.albedo_color, CharacterAssetLibrary.identity_tint(merc))
				assert_is_not_null(rig_mat.albedo_texture)
				assert_is_not_null(rig_mat.normal_texture)
				assert_is_not_null(rig_mat.roughness_texture)
	var torso := visual.get("mesh") as MeshInstance3D
	assert_is_not_null(torso)
	assert_eq(visual.get("torso"), torso)
	assert_true((visual.get("legs", []) as Array).is_empty(), "rigged character drives limbs through the skeleton, not limb meshes")
	assert_true((visual.get("arms", []) as Array).is_empty())
	assert_is_not_null(root.get_node_or_null("Gun"))
	if actor != null:
		var ally_gun := root.get_node_or_null("Gun") as Node3D
		if ally_gun != null:
			var self_hand := CharacterAssetLibrary.hand_anchor_in_space(actor.skeleton, root)
			assert_less(ally_gun.position.distance_to(self_hand), 0.08, "rigged ally weapon should be held at the right hand")
	assert_is_not_null(visual.get("muzzle"))
	var flash_parts: Array = visual.get("flash_parts", [])
	assert_eq(flash_parts.size(), 1)
	assert_eq(flash_parts[0], torso)
	mission.free()


func test_all_appearance_variants_create_named_attachments() -> void:
	var mission: Variant = MissionScript.new()
	for class_type in ["vanguard", "marksman", "support", "specialist", "unknown"]:
		for helmet_variant in IdentityRules.HELMET_VARIANTS:
			for gear_variant in IdentityRules.GEAR_LABELS.keys():
				var merc := MercenaryData.new("m-%s-%s" % [class_type, gear_variant], class_type, "common", 1)
				merc.helmet_variant = str(helmet_variant)
				merc.gear_variant = str(gear_variant)
				var root := Node3D.new()
				mission._add_mercenary_style_attachments(root, merc)
				mission._add_mercenary_style_attachments(root, merc)
				var style_root := root.get_node_or_null("AppearanceStyle")
				assert_is_not_null(style_root, "style root should exist")
				assert_is_not_null(style_root.get_node_or_null("Class_%s" % class_type))
				assert_is_not_null(style_root.get_node_or_null("Gear_%s" % gear_variant))
				var helmet_node := "Helmet_%s" % str(helmet_variant)
				if str(helmet_variant) == "standard":
					helmet_node = "Helmet_standard"
				assert_is_not_null(style_root.get_node_or_null(helmet_node))
				assert_eq(style_root.get_child_count(), 3, "duplicate attachment calls should be idempotent")
				root.free()
	mission._add_mercenary_style_attachments(null, null)
	mission._apply_mercenary_model_style(null, [], null)
	mission.free()


func test_player_visual_uses_mercenary_model_style() -> void:
	var mission: Variant = MissionScript.new()
	var merc := MercenaryData.new("merc-player-1", "marksman", "uncommon", 3)
	merc.name = "Cassian Thorne"
	merc.uniform_palette = "feldgrau"
	merc.skin_tone = "tan"
	merc.helmet_variant = "netted"
	merc.gear_variant = "binoculars"
	var visual: Dictionary = mission._build_player_visual(mission, Color(0.3, 0.8, 0.4, 1.0), merc)
	var mesh := visual.get("mesh") as Node3D
	assert_is_not_null(mesh)
	assert_is_not_null(mesh.find_child("ModelRoot", true, false))
	var actor := mesh.find_child("CharacterRig", true, false) as CharacterActor
	assert_is_not_null(actor)
	if actor != null:
		assert_true(actor.is_valid_actor())
		assert_eq(actor.asset_id, CharacterAssetLibrary.mercenary_asset_for(merc))
		assert_eq(actor.skeleton.get_bone_count(), CharacterAssetLibrary.BONE_COUNT)
	var gun := visual.get("gun") as Node3D
	assert_is_not_null(gun)
	assert_greater(gun.get_child_count(), 0, "ally weapon model should match selected mercenary class")
	mission._build_player_visual(mission, Color(0.3, 0.8, 0.4, 1.0), null)
	mission.free()
