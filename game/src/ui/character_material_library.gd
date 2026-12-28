class_name CharacterMaterialLibrary
extends RefCounted

## Shared PBR-leaning character material recipes and texture binding.
## Works with imported generated character textures; falls back to flat
## source colors/roughness if a texture resource is unavailable.

const TEXTURE_DIR := "res://game/assets/textures/"

const CHARACTER_MODELS: Array[String] = [
	"rifle_m24", "pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal",
	"view_rifle_m24", "view_pistol_1911", "view_mg_browning", "view_shotgun_12ga", "view_rifle_30cal",
	"ally_torso", "ally_leg", "ally_arm_l", "ally_arm_r",
	"enemy_torso", "enemy_leg", "enemy_arm_l", "enemy_arm_r",
	"officer_torso", "soldier_ally", "soldier_enemy", "soldier_officer",
]

const RECIPES := {
	"uniform_ally": {"tex": "char_wool", "rough": 0.92, "metal": 0.0, "normal": 0.55, "uv": 4.4, "wet": 0.10, "ao": true},
	"uniform_ally_dark": {"tex": "char_wool", "rough": 0.94, "metal": 0.0, "normal": 0.60, "uv": 4.4, "wet": 0.10, "ao": true},
	"uniform_enemy": {"tex": "char_wool", "rough": 0.92, "metal": 0.0, "normal": 0.55, "uv": 4.2, "wet": 0.10, "ao": true},
	"uniform_enemy_dark": {"tex": "char_wool", "rough": 0.94, "metal": 0.0, "normal": 0.60, "uv": 4.2, "wet": 0.10, "ao": true},
	"uniform_officer": {"tex": "char_wool", "rough": 0.90, "metal": 0.0, "normal": 0.50, "uv": 4.6, "wet": 0.08, "ao": true},
	"sleeve_ally": {"tex": "char_wool", "rough": 0.92, "metal": 0.0, "normal": 0.55, "uv": 4.6, "wet": 0.10, "ao": true},
	"sleeve_enemy": {"tex": "char_wool", "rough": 0.92, "metal": 0.0, "normal": 0.55, "uv": 4.4, "wet": 0.10, "ao": true},
	"cloth_olive": {"tex": "char_wool", "rough": 0.93, "metal": 0.0, "normal": 0.45, "uv": 5.0, "wet": 0.08, "ao": true},
	"cloth_red": {"tex": "char_wool", "rough": 0.92, "metal": 0.0, "normal": 0.45, "uv": 5.0, "wet": 0.08, "ao": true},
	"cloth_white": {"tex": "", "rough": 0.48, "metal": 0.0, "normal": 0.0, "uv": 1.0, "wet": 0.0},
	"helmet_ally": {"tex": "char_helmet_paint", "rough": 0.78, "metal": 1.0, "normal": 0.55, "uv": 3.4, "wet": 0.10, "ao": true, "metal_tex": true},
	"helmet_enemy": {"tex": "char_helmet_paint", "rough": 0.76, "metal": 1.0, "normal": 0.55, "uv": 3.2, "wet": 0.10, "ao": true, "metal_tex": true},
	"helmet_rim": {"tex": "char_helmet_paint", "rough": 0.82, "metal": 1.0, "normal": 0.60, "uv": 3.8, "wet": 0.10, "ao": true, "metal_tex": true},
	"skin": {"tex": "char_skin", "rough": 0.80, "metal": 0.0, "normal": 0.30, "uv": 3.2, "wet": 0.0, "ao": true},
	"skin_dark": {"tex": "char_skin", "rough": 0.82, "metal": 0.0, "normal": 0.30, "uv": 3.2, "wet": 0.0, "ao": true},
	"leather": {"tex": "char_leather", "rough": 0.72, "metal": 0.0, "normal": 0.58, "uv": 4.4, "wet": 0.06, "ao": true},
	"leather_dark": {"tex": "char_leather", "rough": 0.78, "metal": 0.0, "normal": 0.58, "uv": 4.4, "wet": 0.06, "ao": true},
	"glove": {"tex": "char_leather", "rough": 0.86, "metal": 0.0, "normal": 0.52, "uv": 5.0, "wet": 0.05, "ao": true},
	"glove_enemy": {"tex": "char_leather", "rough": 0.88, "metal": 0.0, "normal": 0.52, "uv": 5.0, "wet": 0.05, "ao": true},
	"canvas": {"tex": "char_canvas", "rough": 0.94, "metal": 0.0, "normal": 0.55, "uv": 4.6, "wet": 0.08, "ao": true},
	"canvas_dark": {"tex": "char_canvas", "rough": 0.95, "metal": 0.0, "normal": 0.55, "uv": 4.6, "wet": 0.08, "ao": true},
	"gear": {"tex": "char_canvas", "rough": 0.94, "metal": 0.0, "normal": 0.52, "uv": 4.8, "wet": 0.08, "ao": true},
	"gear_dark": {"tex": "char_canvas", "rough": 0.95, "metal": 0.0, "normal": 0.55, "uv": 4.8, "wet": 0.08, "ao": true},
	"wood": {"tex": "char_weapon_wood", "rough": 0.78, "metal": 0.0, "normal": 0.55, "uv": 2.4, "wet": 0.08, "ao": true},
	"wood_light": {"tex": "char_weapon_wood", "rough": 0.76, "metal": 0.0, "normal": 0.55, "uv": 2.4, "wet": 0.08, "ao": true},
	"wood_dark": {"tex": "char_weapon_wood", "rough": 0.82, "metal": 0.0, "normal": 0.60, "uv": 2.6, "wet": 0.08, "ao": true},
	"wood_red": {"tex": "char_weapon_wood", "rough": 0.78, "metal": 0.0, "normal": 0.55, "uv": 2.4, "wet": 0.08, "ao": true},
	"steel": {"tex": "char_weapon_steel", "rough": 0.72, "metal": 1.0, "normal": 0.55, "uv": 3.2, "wet": 0.08, "ao": true, "metal_tex": true},
	"steel_dark": {"tex": "char_weapon_steel", "rough": 0.76, "metal": 1.0, "normal": 0.60, "uv": 3.2, "wet": 0.08, "ao": true, "metal_tex": true},
	"steel_light": {"tex": "char_weapon_steel", "rough": 0.64, "metal": 1.0, "normal": 0.50, "uv": 3.4, "wet": 0.08, "ao": true, "metal_tex": true},
	"chrome": {"tex": "char_weapon_steel", "rough": 0.50, "metal": 1.0, "normal": 0.40, "uv": 3.4, "wet": 0.06, "ao": true, "metal_tex": true},
	"brass": {"tex": "char_weapon_steel", "rough": 0.58, "metal": 1.0, "normal": 0.45, "uv": 3.4, "wet": 0.06, "ao": true, "metal_tex": true},
	"copper": {"tex": "char_weapon_steel", "rough": 0.62, "metal": 1.0, "normal": 0.45, "uv": 3.4, "wet": 0.06, "ao": true, "metal_tex": true},
	"barrel_green": {"tex": "char_helmet_paint", "rough": 0.80, "metal": 0.55, "normal": 0.50, "uv": 4.4, "wet": 0.08, "ao": true, "metal_tex": true},
	"metal_rust": {"tex": "metal", "rough": 0.88, "metal": 0.16, "normal": 0.85, "uv": 2.6, "wet": 0.12, "ao": true},
	"charred": {"tex": "char_canvas", "rough": 0.92, "metal": 0.0, "normal": 0.60, "uv": 4.0, "wet": 0.08, "ao": true},
	"glass_dark": {"tex": "", "rough": 0.20, "metal": 0.18, "normal": 0.0, "uv": 1.0, "wet": 0.0},
	"lens_amber": {"tex": "", "rough": 0.22, "metal": 0.0, "normal": 0.0, "uv": 1.0, "wet": 0.0},
}

const WEAPON_CALIBRATED_TINTS := {
	"wood": Color(0.29, 0.24, 0.19, 1.0),
	"wood_light": Color(0.35, 0.29, 0.23, 1.0),
	"wood_dark": Color(0.20, 0.17, 0.14, 1.0),
	"wood_red": Color(0.30, 0.19, 0.15, 1.0),
	"steel": Color(0.56, 0.57, 0.58, 1.0),
	"steel_dark": Color(0.36, 0.37, 0.38, 1.0),
	"steel_light": Color(0.74, 0.75, 0.76, 1.0),
	"chrome": Color(0.86, 0.87, 0.88, 1.0),
	"brass": Color(0.72, 0.58, 0.31, 1.0),
	"copper": Color(0.62, 0.41, 0.27, 1.0),
	"leather": Color(0.36, 0.27, 0.18, 1.0),
	"leather_dark": Color(0.23, 0.18, 0.12, 1.0),
	"charred": Color(0.22, 0.20, 0.18, 1.0),
}

static var _texture_cache: Dictionary = {}


static func calibrated_weapon_tint(mat_name: String) -> Variant:
	if WEAPON_CALIBRATED_TINTS.has(mat_name):
		return WEAPON_CALIBRATED_TINTS[mat_name] as Color
	return null


static func is_character_model(model_name: String) -> bool:
	return CHARACTER_MODELS.has(model_name)


static func recipe_for(mat_name: String) -> Dictionary:
	if RECIPES.has(mat_name):
		return RECIPES[mat_name]
	return {}


static func load_texture(tex_name: String) -> Texture2D:
	if tex_name == "":
		return null
	if _texture_cache.has(tex_name):
		return _texture_cache[tex_name] as Texture2D
	var tex: Texture2D = null
	var path := TEXTURE_DIR + tex_name + ".png"
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_texture_cache[tex_name] = tex
	return tex


static func _bind_texture_maps(mat: StandardMaterial3D, recipe: Dictionary) -> void:
	var tex_key := str(recipe.get("tex", ""))
	if tex_key == "":
		return
	var albedo_tex := load_texture(tex_key)
	if albedo_tex == null:
		return
	mat.albedo_texture = albedo_tex
	var uv_factor := float(recipe.get("uv", 1.0))
	mat.uv1_scale = Vector3(uv_factor, uv_factor, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var normal_tex := load_texture(tex_key + "_n")
	if normal_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = normal_tex
		mat.normal_scale = float(recipe.get("normal", 0.7))
	var rough_tex := load_texture(tex_key + "_r")
	if rough_tex != null:
		mat.roughness_texture = rough_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	if bool(recipe.get("ao", false)):
		var ao_tex := load_texture(tex_key + "_ao")
		if ao_tex != null:
			mat.ao_enabled = true
			mat.ao_texture = ao_tex
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
			mat.ao_light_affect = 0.16
	if bool(recipe.get("metal_tex", false)):
		var metal_tex := load_texture(tex_key + "_m")
		if metal_tex != null:
			mat.metallic_texture = metal_tex
			mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE


static func build_material(
	mat_name: String,
	tint: Color,
	wetness: float = 0.0,
	source: StandardMaterial3D = null
) -> StandardMaterial3D:
	var recipe := recipe_for(mat_name)
	var mat := StandardMaterial3D.new()
	mat.resource_name = mat_name
	if recipe.is_empty():
		if source != null:
			mat.albedo_color = source.albedo_color
			mat.roughness = source.roughness
			mat.metallic = source.metallic
			mat.metallic_specular = source.metallic_specular
		else:
			mat.albedo_color = tint
			mat.roughness = 0.82
		return mat
	var wet := clampf(wetness, 0.0, 1.0)
	var wet_sens := float(recipe.get("wet", 0.08))
	mat.albedo_color = tint.darkened(wet * wet_sens * 0.55)
	mat.roughness = clampf(float(recipe.get("rough", 0.86)) - wet * wet_sens, 0.06, 1.0)
	mat.metallic = float(recipe.get("metal", 0.0))
	mat.metallic_specular = 0.42 + wet * wet_sens * 0.8
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_bind_texture_maps(mat, recipe)
	return mat


static func material_from_source(
	source: StandardMaterial3D,
	wetness: float = 0.0,
	tint_override: Variant = null
) -> StandardMaterial3D:
	if source == null:
		return null
	var mat_name := str(source.resource_name)
	var tint: Color = source.albedo_color
	if tint_override != null:
		tint = tint_override as Color
		if mat_name == "skin_dark":
			tint = tint.darkened(0.24)
	else:
		var calibrated: Variant = calibrated_weapon_tint(mat_name)
		if calibrated != null:
			tint = calibrated as Color
	return build_material(mat_name, tint, wetness, source)


static func apply_to_mesh(
	mesh_instance: MeshInstance3D,
	merc: MercenaryData = null,
	wetness: float = 0.0,
	side: String = ""
) -> int:
	if mesh_instance == null or mesh_instance.mesh == null:
		return 0
	var mesh: Mesh = mesh_instance.mesh
	var applied := 0
	for surface_index in range(mesh.get_surface_count()):
		var source := mesh.surface_get_material(surface_index)
		if not (source is StandardMaterial3D):
			continue
		var src := source as StandardMaterial3D
		var mat_name := str(src.resource_name)
		var tint: Variant = null
		if merc != null:
			tint = appearance_tint(mat_name, merc, side)
		var mat := material_from_source(src, wetness, tint)
		if mat == null:
			continue
		mesh_instance.set_surface_override_material(surface_index, mat)
		applied += 1
	return applied


static func appearance_tint(mat_name: String, merc: MercenaryData, side: String = "") -> Variant:
	if merc == null:
		return null
	var resolved_side := side if side.strip_edges() != "" else EraContext.default_side()
	var palette := IdentityRules.side_palette(resolved_side)
	var tier := str(merc.kit.tier) if merc.kit != null else "issue"
	var helmet_variant := IdentityRules.helmet_variant_for_side(resolved_side, tier)
	match mat_name:
		"uniform_ally", "sleeve_ally":
			return IdentityRules.uniform_color(palette)
		"uniform_ally_dark":
			return IdentityRules.uniform_dark_color(palette)
		"skin", "skin_dark":
			return IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
		"helmet_ally":
			return IdentityRules.helmet_color(helmet_variant, palette)
		_:
			return null
