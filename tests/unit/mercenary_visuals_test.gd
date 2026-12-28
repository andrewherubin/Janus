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
	var merc := MercenaryData.new("merc-0123456789abcdef")
	merc.name = "Ada Falk"
	merc.look = MercenaryData.Look.new("tan", "seasoned", "lean", "clean")
	merc.kit = MercenaryData.KitRecipe.new("signaller", "issue", [], 0)
	var colors := MercenaryPortrait.colors_for(merc, "british_commonwealth")
	var palette := IdentityRules.side_palette("british_commonwealth")
	assert_eq(colors["uniform"], IdentityRules.uniform_color(palette))
	assert_eq(colors["skin"], IdentityRules.skin_color("tan"))
	assert_eq(colors["helmet"], IdentityRules.helmet_color("brodie", palette))
	assert_eq(colors["accent"], IdentityRules.side_accent("british_commonwealth"))
	var german_colors := MercenaryPortrait.colors_for(merc, "german_empire")
	assert_eq(german_colors["uniform"], IdentityRules.uniform_color("feldgrau"))
	assert_eq(german_colors["helmet"], IdentityRules.helmet_color("stahlhelm", "feldgrau"))
	assert_ne(german_colors["uniform"], colors["uniform"])
	var other := MercenaryData.new("merc-fedcba9876543210")
	other.name = "Greta Voss"
	other.look = MercenaryData.Look.new("deep", "young", "wiry", "stubble")
	other.kit = MercenaryData.KitRecipe.new("medic", "veteran", [], 0)
	var other_colors := MercenaryPortrait.colors_for(other, "british_commonwealth")
	assert_eq(other_colors["uniform"], colors["uniform"], "uniform stays side-driven")
	assert_ne(other_colors["skin"], colors["skin"])
	assert_eq(other_colors["skin"], IdentityRules.skin_color("deep"))
	assert_eq(other_colors["helmet"], IdentityRules.helmet_color("brodie_netted", "khaki"))
	var portrait := MercenaryPortrait.new()
	portrait.set_merc(merc)
	portrait.set_side("german_empire")
	assert_eq(portrait.get_merc(), merc)
	assert_eq(portrait.get_side(), "german_empire")
	assert_is_null(MercenaryPortrait.colors_for(null).get("missing_key"))
	portrait.free()


func test_appearance_material_tints_and_overrides() -> void:
	var mission: Variant = MissionScript.new()
	var merc := MercenaryData.new("merc-test-style")
	merc.look.skin_tone = "umber"
	merc.kit.tier = "issue"
	assert_eq(mission._appearance_tint_for_material("uniform_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(mission._appearance_tint_for_material("sleeve_ally", merc), IdentityRules.uniform_color("khaki"))
	assert_eq(mission._appearance_tint_for_material("uniform_ally_dark", merc), IdentityRules.uniform_dark_color("khaki"))
	assert_eq(mission._appearance_tint_for_material("skin", merc), IdentityRules.skin_color("umber"))
	assert_eq(mission._appearance_tint_for_material("skin_dark", merc), IdentityRules.skin_color("umber"))
	assert_eq(mission._appearance_tint_for_material("helmet_ally", merc), IdentityRules.helmet_color("brodie", "khaki"))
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
	var merc := MercenaryData.new("merc-visual-1")
	merc.name = "Nolan Frost"
	merc.origin.era_id = "ww1"
	merc.look.skin_tone = "fair"
	merc.kit = MercenaryData.KitRecipe.new("medic", "veteran", [], 0)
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
	var saved_contract: ContractData = GameState.active_contract
	GameState.active_contract = null
	for pattern_id in MercenaryData.V4_PATTERNS:
		var merc := MercenaryData.new("merc-style-%s" % pattern_id)
		merc.kit = MercenaryData.KitRecipe.new(str(pattern_id), "issue", [], 0)
		var root := Node3D.new()
		mission._add_mercenary_style_attachments(root, merc)
		mission._add_mercenary_style_attachments(root, merc)
		var style_root := root.get_node_or_null("AppearanceStyle")
		assert_is_not_null(style_root, "style root should exist")
		assert_is_not_null(style_root.get_node_or_null("Pattern_%s" % pattern_id))
		assert_is_not_null(style_root.get_node_or_null("Gear_%s" % IdentityRules.pattern_gear_marker(str(pattern_id))))
		assert_is_not_null(style_root.get_node_or_null("Helmet_brodie"))
		assert_eq(style_root.get_child_count(), 3, "duplicate attachment calls should be idempotent")
		root.free()
	# Side and tier drive helmet silhouette for the active contract.
	GameState.active_contract = ContractData.new("german_contract", "ww1", false, "ww1_over_the_top", "german_empire")
	var veteran := MercenaryData.new("merc-style-veteran")
	veteran.kit = MercenaryData.KitRecipe.new("line", "veteran", [], 0)
	var german_root := Node3D.new()
	mission._add_mercenary_style_attachments(german_root, veteran)
	var german_style := german_root.get_node_or_null("AppearanceStyle")
	assert_is_not_null(german_style.get_node_or_null("Helmet_stahlhelm_netted"))
	german_root.free()
	GameState.active_contract = ContractData.new("british_contract", "ww1", false, "ww1_over_the_top", "british_commonwealth")
	var british_root := Node3D.new()
	mission._add_mercenary_style_attachments(british_root, veteran)
	assert_is_not_null(british_root.get_node_or_null("AppearanceStyle").get_node_or_null("Helmet_brodie_netted"))
	british_root.free()
	GameState.active_contract = saved_contract
	mission._add_mercenary_style_attachments(null, null)
	mission._apply_mercenary_model_style(null, [], null)
	mission.free()


func test_player_visual_uses_mercenary_model_style() -> void:
	var mission: Variant = MissionScript.new()
	var merc := MercenaryData.new("merc-player-1")
	merc.name = "Cassian Thorne"
	merc.origin.era_id = "ww1"
	merc.look.skin_tone = "tan"
	merc.kit = MercenaryData.KitRecipe.new("marksman", "veteran", [], 0)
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
