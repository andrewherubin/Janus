extends "res://tests/framework/test_case.gd"

## Character PBR material library, character texture sets, preview and mission wiring.

const MissionScript = preload("res://game/src/ui/mission.gd")
const TEX_DIR := "res://game/assets/textures/"

const CHARACTER_RECIPES := {
	"uniform_ally": "char_wool",
	"uniform_ally_dark": "char_wool",
	"uniform_enemy": "char_wool",
	"uniform_enemy_dark": "char_wool",
	"uniform_officer": "char_wool",
	"sleeve_ally": "char_wool",
	"sleeve_enemy": "char_wool",
	"cloth_olive": "char_wool",
	"cloth_red": "char_wool",
	"helmet_ally": "char_helmet_paint",
	"helmet_enemy": "char_helmet_paint",
	"helmet_rim": "char_helmet_paint",
	"skin": "char_skin",
	"skin_dark": "char_skin",
	"leather": "char_leather",
	"leather_dark": "char_leather",
	"glove": "char_leather",
	"glove_enemy": "char_leather",
	"canvas": "char_canvas",
	"canvas_dark": "char_canvas",
	"gear": "char_canvas",
	"gear_dark": "char_canvas",
	"wood": "char_weapon_wood",
	"wood_light": "char_weapon_wood",
	"wood_dark": "char_weapon_wood",
	"steel": "char_weapon_steel",
	"steel_dark": "char_weapon_steel",
	"steel_light": "char_weapon_steel",
	"brass": "char_weapon_steel",
}

const CHARACTER_TEXTURE_BASES: Array[String] = [
	"char_skin", "char_wool", "char_leather", "char_canvas",
	"char_helmet_paint", "char_weapon_wood", "char_weapon_steel",
]


func _new_mission() -> Variant:
	return MissionScript.new()


func test_character_material_recipes_cover_character_surfaces():
	for mat_name in CHARACTER_RECIPES.keys():
		var recipe: Dictionary = CharacterMaterialLibrary.recipe_for(str(mat_name))
		assert_false(recipe.is_empty(), "missing character recipe: %s" % str(mat_name))
		assert_eq(str(recipe.get("tex", "")), str(CHARACTER_RECIPES[mat_name]), "wrong texture for %s" % str(mat_name))
		assert_false(str(recipe.get("tex", "")).is_empty())
	for base in CHARACTER_TEXTURE_BASES:
		assert_true(base.begins_with("char_"), "character textures should use the char_ prefix: %s" % base)
		for suffix in ["", "_n", "_r", "_ao"]:
			var path: String = TEX_DIR + base + suffix + ".png"
			assert_true(ResourceLoader.exists(path), "missing character texture: %s" % path)
			var res: Variant = load(path)
			assert_true(res is Texture2D, "character texture did not import: %s" % path)
		if base in ["char_helmet_paint", "char_weapon_steel"]:
			assert_true(ResourceLoader.exists(TEX_DIR + base + "_m.png"))
	assert_is_null(CharacterMaterialLibrary.load_texture(""))
	assert_is_null(CharacterMaterialLibrary.load_texture("missing_character_texture"))
	assert_true(CharacterMaterialLibrary.recipe_for("unknown_surface").is_empty())
	for model_name in ["ally_torso", "enemy_leg", "officer_torso", "soldier_enemy", "view_rifle_m24", "rifle_m24", "mg_browning"]:
		assert_true(CharacterMaterialLibrary.is_character_model(str(model_name)), "character model not detected: %s" % str(model_name))
	for world_name in ["crate", "village_house", "chapel", "barn", "artillery"]:
		assert_false(CharacterMaterialLibrary.is_character_model(str(world_name)), "world model wrongly treated as character: %s" % str(world_name))


func test_character_material_build_binds_pbr_maps_and_weathering():
	var wool := CharacterMaterialLibrary.build_material("uniform_ally", Color(0.28, 0.31, 0.19, 1.0))
	assert_eq(wool.resource_name, "uniform_ally")
	assert_eq(wool.albedo_color, Color(0.28, 0.31, 0.19, 1.0))
	assert_is_not_null(wool.albedo_texture)
	assert_true(wool.albedo_texture.resource_path.ends_with("char_wool.png"))
	assert_true(wool.normal_enabled)
	assert_is_not_null(wool.normal_texture)
	assert_is_not_null(wool.roughness_texture)
	assert_true(wool.ao_enabled)
	assert_is_not_null(wool.ao_texture)
	assert_greater(wool.uv1_scale.x, 1.0)
	var wet := CharacterMaterialLibrary.build_material("uniform_ally", Color(0.28, 0.31, 0.19, 1.0), 0.9)
	assert_less(wet.albedo_color.r, wool.albedo_color.r, "wet character cloth should darken")
	assert_less(wet.roughness, wool.roughness, "wet character cloth should lower roughness")
	assert_greater(wet.metallic_specular, wool.metallic_specular)
	var helmet := CharacterMaterialLibrary.build_material("helmet_enemy", Color(0.25, 0.27, 0.25, 1.0))
	assert_is_not_null(helmet.albedo_texture)
	assert_is_not_null(helmet.metallic_texture, "helmet paint should bind chipped-metal map")
	assert_eq(helmet.metallic_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE)
	var steel := CharacterMaterialLibrary.build_material("steel_dark", Color(0.10, 0.11, 0.11, 1.0))
	assert_is_not_null(steel.metallic_texture)
	assert_is_not_null(steel.roughness_texture)
	var skin := CharacterMaterialLibrary.build_material("skin", Color(0.57, 0.42, 0.29, 1.0))
	assert_is_not_null(skin.albedo_texture)
	assert_true(skin.albedo_texture.resource_path.ends_with("char_skin.png"))
	assert_is_not_null(skin.normal_texture)
	assert_is_not_null(skin.roughness_texture)
	assert_less(skin.roughness, wool.roughness, "skin should be smoother than wool")
	var skin_source := StandardMaterial3D.new()
	skin_source.resource_name = "skin_dark"
	skin_source.albedo_color = Color(0.47, 0.35, 0.27, 1.0)
	var shaded_skin := CharacterMaterialLibrary.material_from_source(skin_source, 0.0, Color(0.57, 0.42, 0.29, 1.0))
	assert_less(shaded_skin.albedo_color.r, 0.57, "skin_dark should keep facial shading darker than base skin")
	var white := CharacterMaterialLibrary.build_material("cloth_white", Color(0.9, 0.9, 0.86, 1.0))
	assert_is_null(white.albedo_texture, "eye whites/uniform cloth white should stay untextured")
	var source := StandardMaterial3D.new()
	source.resource_name = "unknown_surface"
	source.albedo_color = Color(0.2, 0.3, 0.1, 1.0)
	source.roughness = 0.77
	source.metallic = 0.15
	var fallback := CharacterMaterialLibrary.material_from_source(source)
	assert_is_not_null(fallback)
	assert_eq(fallback.albedo_color, source.albedo_color)
	assert_in_delta(fallback.roughness, 0.77, 0.001)
	assert_in_delta(fallback.metallic, 0.15, 0.001)
	assert_is_null(CharacterMaterialLibrary.material_from_source(null))


func test_preview_and_mission_character_meshes_use_character_pbr_materials():
	var preview := MercenaryModelPreview.new()
	var merc := MercenaryData.new("char-mat-merc")
	merc.kit.pattern_id = "line"
	merc.kit.tier = "issue"
	merc.look.skin_tone = "tan"
	preview.set_merc(merc)
	assert_true(preview.is_using_ww1_rig(), "showroom preview should use the authored WW1 rigged soldier")
	var rig_mesh := preview.get_character_mesh()
	assert_is_not_null(rig_mesh)
	if rig_mesh != null:
		var rig_mat := rig_mesh.get_surface_override_material(0) as StandardMaterial3D
		assert_is_not_null(rig_mat)
		if rig_mat != null:
			assert_is_not_null(rig_mat.albedo_texture)
			assert_is_not_null(rig_mat.normal_texture)
			assert_is_not_null(rig_mat.roughness_texture)
			assert_is_not_null(rig_mat.metallic_texture)
			assert_true(rig_mat.normal_enabled)
			assert_eq(rig_mat.albedo_color, WW1CharacterLibrary.identity_tint(merc, preview.get_character_faction()))
	preview.free()

	var legacy_preview := MercenaryModelPreview.new()
	legacy_preview.use_rigged_assets = false
	legacy_preview.set_merc(merc)
	var root := legacy_preview.get_model_root()
	var torso := root.get_node("Torso") as MeshInstance3D
	var wool := _find_override(torso, "uniform_ally")
	assert_is_not_null(wool)
	if wool != null:
		assert_is_not_null(wool.albedo_texture)
		assert_true(wool.albedo_texture.resource_path.ends_with("char_wool.png"))
		assert_is_not_null(wool.normal_texture)
		assert_is_not_null(wool.roughness_texture)
		assert_is_not_null(wool.ao_texture)
		assert_eq(wool.albedo_color, IdentityRules.uniform_color(IdentityRules.side_palette(EraContext.default_side())))
	var skin := _find_override(torso, "skin")
	assert_is_not_null(skin)
	if skin != null:
		assert_true(skin.albedo_texture.resource_path.ends_with("char_skin.png"))
		assert_eq(skin.albedo_color, IdentityRules.skin_color("tan"))
	var leather := _find_override(torso, "leather")
	assert_is_not_null(leather, "non-identity character surfaces should still be textured")
	if leather != null:
		assert_true(leather.albedo_texture.resource_path.ends_with("char_leather.png"))
	var style_root := root.get_node_or_null("AppearanceStyle")
	assert_is_not_null(style_root)
	if style_root != null:
		var class_node := style_root.get_node_or_null("Pattern_line") as Node3D
		assert_is_not_null(class_node)
		if class_node != null and class_node.get_child_count() > 0:
			var style_mesh := class_node.get_child(0) as MeshInstance3D
			assert_is_not_null(style_mesh)
			if style_mesh != null:
				var style_mat := style_mesh.material_override as StandardMaterial3D
				assert_is_not_null(style_mat)
				if style_mat != null:
					assert_is_not_null(style_mat.albedo_texture, "showroom attachment boxes should carry canvas texture")
	legacy_preview.free()

	var mission: Variant = _new_mission()
	var prepared_torso := mission._prepared_model_mesh("ally_torso") as Mesh
	assert_is_not_null(prepared_torso)
	if prepared_torso != null:
		var wool_surface := _find_mesh_material(prepared_torso, "uniform_ally")
		assert_is_not_null(wool_surface)
		if wool_surface != null:
			assert_is_not_null(wool_surface.albedo_texture)
			assert_true(wool_surface.albedo_texture.resource_path.ends_with("char_wool.png"))
			assert_is_not_null(wool_surface.normal_texture)
			assert_is_not_null(wool_surface.roughness_texture)
			assert_is_not_null(wool_surface.ao_texture)
		var leather_surface := _find_mesh_material(prepared_torso, "leather")
		assert_is_not_null(leather_surface)
		if leather_surface != null:
			assert_true(leather_surface.albedo_texture.resource_path.ends_with("char_leather.png"))
		var helmet_surface := _find_mesh_material(prepared_torso, "helmet_ally")
		assert_is_not_null(helmet_surface)
		if helmet_surface != null:
			assert_true(helmet_surface.albedo_texture.resource_path.ends_with("char_helmet_paint.png"))
			assert_is_not_null(helmet_surface.metallic_texture)
	var prepared_soldier := mission._prepared_model_mesh("soldier_enemy") as Mesh
	assert_is_not_null(prepared_soldier)
	if prepared_soldier != null:
		var enemy_uniform := _find_mesh_material(prepared_soldier, "uniform_enemy")
		assert_is_not_null(enemy_uniform)
		if enemy_uniform != null:
			assert_true(enemy_uniform.albedo_texture.resource_path.ends_with("char_wool.png"))
		var enemy_helmet := _find_mesh_material(prepared_soldier, "helmet_enemy")
		assert_is_not_null(enemy_helmet)
		if enemy_helmet != null:
			assert_true(enemy_helmet.albedo_texture.resource_path.ends_with("char_helmet_paint.png"))
		var skin_surface := _find_mesh_material(prepared_soldier, "skin")
		assert_is_not_null(skin_surface)
		if skin_surface != null:
			assert_true(skin_surface.albedo_texture.resource_path.ends_with("char_skin.png"))
	# Weapons rendered for characters use the dedicated wood/steel sets, while world props stay on world wood.
	var rifle := mission._prepared_model_mesh("rifle_m24") as Mesh
	assert_is_not_null(rifle)
	if rifle != null:
		var rifle_wood := _find_mesh_material(rifle, "wood")
		assert_is_not_null(rifle_wood)
		if rifle_wood != null:
			assert_true(rifle_wood.albedo_texture.resource_path.ends_with("char_weapon_wood.png"))
		var rifle_steel := _find_mesh_material(rifle, "steel_dark")
		assert_is_not_null(rifle_steel)
		if rifle_steel != null:
			assert_true(rifle_steel.albedo_texture.resource_path.ends_with("char_weapon_steel.png"))
	var crate := mission._prepared_model_mesh("crate") as Mesh
	assert_is_not_null(crate)
	if crate != null:
		var crate_wood := _find_mesh_material(crate, "wood_dark")
		assert_is_not_null(crate_wood)
		if crate_wood != null:
			var crate_tex_path := crate_wood.albedo_texture.resource_path if crate_wood.albedo_texture != null else ""
			assert_true(crate_tex_path.ends_with("/wood.png") or crate_tex_path.contains("game/assets/environment/textures/"), "world prop crate should keep realistic world wood PBR, got %s" % crate_tex_path)
	# Mercenary identity overrides keep exact palette colors and retain PBR textures.
	var raw_arm: Mesh = mission._model_mesh("ally_arm_r")
	assert_is_not_null(raw_arm)
	var mi := MeshInstance3D.new()
	mi.mesh = raw_arm
	var identity_merc := MercenaryData.new("char-mat-merc-2")
	identity_merc.kit.pattern_id = "marksman"
	identity_merc.look.skin_tone = "umber"
	mission._apply_appearance_material_overrides(mi, identity_merc)
	var sleeve := _find_override(mi, "sleeve_ally")
	assert_is_not_null(sleeve)
	if sleeve != null:
		assert_eq(sleeve.albedo_color, IdentityRules.uniform_color(IdentityRules.side_palette(EraContext.default_side())))
		assert_is_not_null(sleeve.albedo_texture)
		assert_true(sleeve.albedo_texture.resource_path.ends_with("char_wool.png"))
		assert_is_not_null(sleeve.roughness_texture)
	assert_is_null(_find_override(mi, "wood"), "mission appearance override only replaces identity-tinted surfaces")
	mi.free()
	# View guns are gun-only PBR meshes with calibrated weapon tints (not flat black boxes).
	var view_gun := mission._prepared_model_mesh("view_rifle_m24") as Mesh
	assert_is_not_null(view_gun)
	if view_gun != null:
		var view_steel := _find_mesh_material(view_gun, "steel_dark")
		assert_is_not_null(view_steel)
		if view_steel != null:
			assert_true(view_steel.albedo_texture.resource_path.ends_with("char_weapon_steel.png"))
			assert_is_not_null(view_steel.metallic_texture)
			assert_greater(view_steel.albedo_color.r, 0.2, "weapon steel must not render as flat black")
		var view_wood := _find_mesh_material(view_gun, "wood")
		assert_is_not_null(view_wood)
		if view_wood != null:
			assert_true(view_wood.albedo_texture.resource_path.ends_with("char_weapon_wood.png"))
			assert_is_not_null(view_wood.normal_texture)
	mission.free()


func _find_override(mesh_instance: MeshInstance3D, material_name: String) -> StandardMaterial3D:
	if mesh_instance == null or mesh_instance.mesh == null:
		return null
	for i in range(mesh_instance.mesh.get_surface_count()):
		var source := mesh_instance.mesh.surface_get_material(i)
		if source is StandardMaterial3D and str((source as StandardMaterial3D).resource_name) == material_name:
			var override := mesh_instance.get_surface_override_material(i)
			if override is StandardMaterial3D:
				return override as StandardMaterial3D
	return null


func _find_mesh_material(mesh: Mesh, material_name: String) -> StandardMaterial3D:
	if mesh == null:
		return null
	for i in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(i)
		if mat is StandardMaterial3D and str((mat as StandardMaterial3D).resource_name) == material_name:
			return mat as StandardMaterial3D
	return null
