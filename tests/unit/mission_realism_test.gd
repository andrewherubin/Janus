extends "res://tests/framework/test_case.gd"

## Realism systems: procedural textures, muted atmosphere, textured materials and scatter.

const MissionScript = preload("res://game/src/ui/mission.gd")
const TEXTURE_DIR := "res://game/assets/textures/"
const TEXTURE_NAMES: Array[String] = [
	"ground_grass",
	"ground_grass_n",
	"ground_mud",
	"ground_mud_n",
	"ground_dirt",
	"ground_dirt_n",
	"plaster",
	"plaster_n",
	"brick",
	"brick_n",
	"concrete",
	"concrete_n",
	"wood",
	"wood_n",
	"roof",
	"roof_n",
	"metal",
	"metal_n",
	"rock",
	"rock_n",
	"foliage",
	"foliage_n",
	"fabric",
	"fabric_n",
	"water",
	"water_n",
	"char_skin",
	"char_skin_n",
	"char_skin_r",
	"char_skin_ao",
	"char_wool",
	"char_wool_n",
	"char_wool_r",
	"char_wool_ao",
	"char_leather",
	"char_leather_n",
	"char_leather_r",
	"char_leather_ao",
	"char_canvas",
	"char_canvas_n",
	"char_canvas_r",
	"char_canvas_ao",
	"char_helmet_paint",
	"char_helmet_paint_n",
	"char_helmet_paint_r",
	"char_helmet_paint_ao",
	"char_helmet_paint_m",
	"char_weapon_wood",
	"char_weapon_wood_n",
	"char_weapon_wood_r",
	"char_weapon_wood_ao",
	"char_weapon_steel",
	"char_weapon_steel_n",
	"char_weapon_steel_r",
	"char_weapon_steel_ao",
	"char_weapon_steel_m",
	"sky_overcast",
	"smoke_puff",
]


func _new_mission() -> Variant:
	return MissionScript.new()


func _color_saturation(color: Color) -> float:
	var high := maxf(color.r, maxf(color.g, color.b))
	var low := minf(color.r, minf(color.g, color.b))
	if high <= 0.001:
		return 0.0
	return (high - low) / high


func _find_env(mission: Node) -> WorldEnvironment:
	for child in mission.get_children():
		if child is WorldEnvironment:
			return child as WorldEnvironment
	return null


func test_procedural_texture_assets_import():
	for tex_name in TEXTURE_NAMES:
		var path := TEXTURE_DIR + tex_name + ".png"
		assert_true(ResourceLoader.exists(path), "missing texture resource: %s" % tex_name)
		var res = load(path)
		assert_true(res is Texture2D, "texture did not import as Texture2D: %s" % tex_name)
		if res is Texture2D:
			var tex := res as Texture2D
			assert_greater(tex.get_width(), 32, "texture too small: %s" % tex_name)
			assert_greater(tex.get_height(), 32, "texture too small: %s" % tex_name)
			if tex_name == "sky_overcast":
				assert_eq(tex.get_width(), tex.get_height() * 2, "sky panorama should be equirectangular 2:1")
	var mission: Variant = _new_mission()
	assert_is_not_null(mission._load_texture("plaster"), "mission helper should load plaster texture")
	assert_true(mission._load_texture("plaster") is Texture2D)
	assert_is_null(mission._load_texture("missing_texture"), "missing texture should return null")
	assert_is_null(mission._load_texture(""), "empty texture name should return null")
	mission.free()


func test_environment_palettes_are_muted_and_grounded():
	var mission: Variant = _new_mission()
	for era in ["wwii", "cold_war", "modern"]:
		var palette: Dictionary = mission._environment_palette(era)
		for key in ["sky_top", "sky_horizon", "sun_color", "fog_color", "ground_color", "outer_ground", "wall_color", "field_olive", "field_dry", "field_green", "dirt", "mud", "soil_dark", "puddle"]:
			assert_true(palette.has(key), "%s palette missing %s" % [era, key])
			if palette.has(key):
				var c: Color = palette[key]
				assert_less_equal(_color_saturation(c), 0.5, "%s palette color %s is too saturated" % [era, key])
				if key != "sun_color":
					assert_less_equal(maxf(c.r, maxf(c.g, c.b)), 0.82, "%s palette color %s is too bright" % [era, key])
				else:
					assert_less_equal(maxf(c.r, maxf(c.g, c.b)), 1.0)
		assert_greater_equal(float(palette["fog_density"]), 0.0003, "%s fog should be present" % era)
		assert_less_equal(float(palette["fog_density"]), 0.002, "%s fog density should suit a 1 km map" % era)
		assert_greater_equal(float(palette["fog_aerial"]), 0.45, "%s should have aerial perspective" % era)
		assert_less_equal(float(palette["saturation"]), 0.9, "%s grading should be desaturated" % era)
		assert_less_equal(float(palette["ambient_energy"]), 0.85, "%s ambient should not wash out the scene" % era)
		assert_less_equal(float(palette["sun_energy"]), 1.3, "%s sun should be grounded" % era)
		var rot: Vector3 = palette["sun_rotation"]
		assert_true(rot.x <= -20.0 and rot.x >= -38.0, "%s sun should sit at a low late-afternoon angle" % era)
	mission.free()


func test_environment_uses_custom_sky_filmic_grade_and_fog():
	var mission: Variant = _new_mission()
	var palette: Dictionary = mission._environment_palette("wwii")
	mission._build_environment(palette)
	var env_node := _find_env(mission)
	assert_is_not_null(env_node, "world environment should exist")
	if env_node != null:
		var env: Environment = env_node.environment
		assert_eq(env.background_mode, Environment.BG_SKY)
		assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_FILMIC)
		assert_true(env.fog_enabled)
		assert_greater_equal(env.fog_density, 0.0003)
		assert_greater_equal(env.fog_aerial_perspective, 0.45)
		assert_greater_equal(env.fog_sky_affect, 0.4)
		assert_true(env.adjustment_enabled)
		assert_less(env.adjustment_saturation, 1.0, "grading should pull saturation down")
		assert_less_equal(env.adjustment_saturation, 0.9)
		assert_true(env.sky != null, "environment should define a sky")
		if env.sky != null:
			var sky_mat = env.sky.sky_material
			assert_true(sky_mat is ShaderMaterial, "custom overcast sky shader material should be used")
			if sky_mat is ShaderMaterial:
				var sky_shader := (sky_mat as ShaderMaterial).shader
				assert_is_not_null(sky_shader, "sky shader resource should be bound")
				if sky_shader != null:
					assert_eq(sky_shader.resource_path, MissionScript.SKY_SHADER_PATH)
					assert_true(sky_shader.code.contains("shader_type sky"))
		# Fog and sky should be neutral grey-green rather than neon.
		assert_less_equal(_color_saturation(env.fog_light_color), 0.35)
	var sun: DirectionalLight3D = null
	var fill: DirectionalLight3D = null
	for child in mission.get_children():
		if child is DirectionalLight3D:
			if str(child.name) == "Sun":
				sun = child as DirectionalLight3D
			elif str(child.name) == "SkyFill":
				fill = child as DirectionalLight3D
	assert_is_not_null(sun, "sun light should exist")
	assert_is_not_null(fill, "sky fill light should exist")
	if sun != null:
		assert_true(sun.shadow_enabled)
		assert_true(sun.rotation_degrees.x <= -20.0 and sun.rotation_degrees.x >= -38.0)
		assert_greater_equal(sun.light_angular_distance, 0.8, "sun should have soft shadow penumbra")
		assert_greater_equal(sun.shadow_blur, 1.2)
	if fill != null:
		assert_less_equal(fill.light_energy, 0.22)
	mission.free()


func test_material_recipes_and_prepared_meshes_use_textures():
	var mission: Variant = _new_mission()
	for mat_name in ["plaster", "wood_dark", "brick", "concrete", "roof_dark", "metal_rust", "rock", "pine", "sandbag", "earth", "charred", "glass_dark", "lamp_green"]:
		var recipe: Dictionary = mission._material_recipe(mat_name)
		assert_false(recipe.is_empty(), "material %s should have a realism recipe" % mat_name)
		if mat_name == "glass_dark":
			assert_eq(str(recipe.get("tex", "")), "", "glass should stay untextured and glossy")
		elif mat_name == "lamp_green":
			assert_true(recipe.has("emission"), "lamp materials should carry a muted emission")
		else:
			assert_true(ResourceLoader.exists(TEXTURE_DIR + str(recipe.get("tex", "")) + ".png"), "recipe texture should exist for %s" % mat_name)
	assert_true(mission._material_recipe("unknown_material").is_empty())

	var raw_mesh: Mesh = mission._model_mesh("village_house")
	assert_is_not_null(raw_mesh)
	var found_plaster := false
	for i in range(raw_mesh.get_surface_count()):
		var raw_mat = raw_mesh.surface_get_material(i)
		if raw_mat is StandardMaterial3D and str((raw_mat as StandardMaterial3D).resource_name) == "plaster":
			found_plaster = true
			assert_is_null((raw_mat as StandardMaterial3D).albedo_texture, "embedded source material should not be mutated")
			var world_mat: StandardMaterial3D = mission._world_material(raw_mat as StandardMaterial3D)
			assert_is_not_null(world_mat)
			assert_is_not_null(world_mat.albedo_texture, "world material should bind an albedo detail texture")
			assert_true(world_mat.normal_enabled, "world material should enable normal detail")
			assert_is_not_null(world_mat.normal_texture)
			assert_greater_equal(world_mat.roughness, 0.8)
			var same: StandardMaterial3D = mission._world_material(raw_mat as StandardMaterial3D)
			assert_true(same == world_mat, "world materials should be cached and shared")
	assert_true(found_plaster, "village_house source should contain plaster material")

	var prepared: Mesh = mission._prepared_model_mesh("crate")
	assert_is_not_null(prepared)
	assert_true(prepared is ArrayMesh)
	var textured_surface := false
	for i in range(prepared.get_surface_count()):
		var mat = prepared.surface_get_material(i)
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture != null:
			textured_surface = true
	assert_true(textured_surface, "prepared crate mesh should carry textured realism materials")
	assert_is_null(mission._prepared_model_mesh("missing_model"))
	var prop: StaticBody3D = mission._add_prop("barn", Vector3(0, 0, 0), Vector3(7.2, 5.7, 5.6))
	assert_is_not_null(prop)
	var mesh_inst := prop.get_child(0) as MeshInstance3D
	assert_is_not_null(mesh_inst)
	if mesh_inst != null:
		assert_true(mesh_inst.mesh is ArrayMesh)
		assert_is_null(mesh_inst.material_override, "props should keep embedded textured materials")
	mission.free()


func test_pbr_companion_maps_import_and_bind_to_world_materials():
	var base_materials := [
		"ground_grass", "ground_mud", "ground_dirt", "plaster", "brick", "concrete",
		"wood", "roof", "metal", "rock", "foliage", "fabric", "water",
	]
	var ao_materials := [
		"ground_grass", "ground_mud", "ground_dirt", "plaster", "brick", "concrete",
		"wood", "roof", "metal", "rock", "foliage", "fabric",
	]
	for base in base_materials:
		for suffix in ["_r", "_n"]:
			var rough_path := TEXTURE_DIR + str(base) + str(suffix) + ".png"
			assert_true(ResourceLoader.exists(rough_path), "missing companion texture: %s" % rough_path)
			assert_true(load(rough_path) is Texture2D, "companion texture should import: %s" % rough_path)
		if ao_materials.has(base):
			assert_true(ResourceLoader.exists(TEXTURE_DIR + str(base) + "_ao.png"), "missing AO map for %s" % str(base))
		if base in ["metal", "roof"]:
			assert_true(ResourceLoader.exists(TEXTURE_DIR + str(base) + "_m.png"), "missing metallic map for %s" % str(base))
	var mission: Variant = _new_mission()
	for base in base_materials:
		var mat: StandardMaterial3D = mission._textured_material(str(base), Color(0.4, 0.4, 0.36, 1.0), Vector2(2.0, 2.0))
		assert_is_not_null(mat.albedo_texture)
		assert_true(mat.normal_enabled)
		assert_is_not_null(mat.roughness_texture, "%s should bind roughness map" % str(base))
		assert_eq(mat.roughness_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_RED)
		if ao_materials.has(base):
			assert_true(mat.ao_enabled, "%s should enable AO map" % str(base))
			assert_is_not_null(mat.ao_texture, "%s should bind AO map" % str(base))
			assert_eq(mat.ao_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_RED)
			assert_greater(mat.ao_light_affect, 0.0)
		if base in ["metal", "roof"]:
			assert_is_not_null(mat.metallic_texture, "%s should bind metallic map" % str(base))
			var metal_path := mat.metallic_texture.resource_path if mat.metallic_texture != null else ""
			if metal_path.contains("game/assets/environment/textures/"):
				assert_eq(mat.metallic_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_BLUE, "Poly Haven ARM metallic map lives in the blue channel")
			else:
				assert_eq(mat.metallic_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_RED)
	for recipe_name in ["plaster", "brick", "concrete", "wood_dark", "roof_dark", "metal_rust", "rock", "pine", "sandbag", "earth", "charred"]:
		var source := StandardMaterial3D.new()
		source.resource_name = str(recipe_name)
		source.albedo_color = Color(0.55, 0.53, 0.48, 1.0)
		var world_mat: StandardMaterial3D = mission._world_material(source)
		assert_is_not_null(world_mat)
		assert_is_not_null(world_mat.albedo_texture, "%s world material should bind albedo" % str(recipe_name))
		assert_is_not_null(world_mat.normal_texture, "%s world material should bind normal" % str(recipe_name))
		assert_is_not_null(world_mat.roughness_texture, "%s world material should bind roughness" % str(recipe_name))
		if recipe_name in ["roof_dark", "metal_rust"]:
			assert_is_not_null(world_mat.metallic_texture, "%s world material should bind metallic" % str(recipe_name))
		if recipe_name in ["plaster", "brick", "concrete", "wood_dark", "roof_dark", "metal_rust", "rock"]:
			assert_true(world_mat.ao_enabled, "%s world material should enable AO" % str(recipe_name))
			assert_is_not_null(world_mat.ao_texture, "%s world material should bind AO" % str(recipe_name))
	mission.free()


func test_ground_materials_bind_detail_and_normal_maps():
	var mission: Variant = _new_mission()
	for kind in ["ground_grass", "ground_mud", "ground_dirt", "water"]:
		var mat: StandardMaterial3D = mission._textured_material(kind, Color(0.4, 0.4, 0.3, 1.0), Vector2(4.0, 4.0))
		assert_is_not_null(mat)
		assert_is_not_null(mat.albedo_texture, "%s should bind albedo texture" % kind)
		assert_true(mat.normal_enabled, "%s should bind a normal map" % kind)
		assert_is_not_null(mat.normal_texture)
		var again: StandardMaterial3D = mission._textured_material(kind, Color(0.4, 0.4, 0.3, 1.0), Vector2(4.0, 4.0))
		assert_true(again == mat, "textured materials should be cached")
	var wet: StandardMaterial3D = mission._textured_material("water", Color(0.19, 0.21, 0.22, 1.0), Vector2(2.0, 2.0), 0.1, 0.06)
	assert_less(wet.roughness, 0.2, "standing water should be glossy")
	var mat2: StandardMaterial3D = mission._textured_material("ground_mud", Color(0.2, 0.2, 0.2, 1.0), Vector2(2.0, 2.0), 0.6, 0.02)
	assert_less_equal(mat2.roughness, 0.65, "wet mud should be smoother than dry ground")
	mission.free()


func test_world_builds_scatter_particles_and_landmarks():
	var mission: Variant = _new_mission()
	mission._build_world()
	var multimesh_names: Array[String] = []
	var particle_count := 0
	var has_textured_ground := false
	for child in mission.get_children():
		if child is MultiMeshInstance3D:
			multimesh_names.append(str(child.name))
			var mm := (child as MultiMeshInstance3D).multimesh
			assert_greater(mm.instance_count, 0, "multimesh %s should have instances" % str(child.name))
		elif child is CPUParticles3D:
			particle_count += 1
			var cp := child as CPUParticles3D
			assert_greater(cp.amount, 0)
			assert_is_not_null(cp.mesh, "particles should use a soft quad mesh")
	var ground_mesh := mission.get_node_or_null("PlayableTerrain") as MeshInstance3D
	if ground_mesh != null and ground_mesh.material_override is ShaderMaterial:
		var gmat := ground_mesh.material_override as ShaderMaterial
		if gmat.shader != null and gmat.shader.resource_path == MissionScript.TERRAIN_SHADER_PATH:
			if float(gmat.get_shader_parameter("has_textures")) >= 0.5 and float(gmat.get_shader_parameter("has_normals")) >= 0.5:
				has_textured_ground = true
	assert_has(multimesh_names, "PerimeterTreeline")
	assert_has(multimesh_names, "GrassScatter")
	assert_has(multimesh_names, "RockScatter")
	assert_has(multimesh_names, "BushScatter")
	assert_greater(particle_count, 5, "world should include smoke columns, embers and drifting dust")
	assert_true(has_textured_ground, "playable terrain heightfield should use textured grass with normal detail")
	for model_name in ["barn", "chapel", "haystack", "well", "cart", "telegraph_pole", "tank_trap", "barbed_wire", "artillery", "wrecked_truck", "bush", "hedgerow", "rubble_pile", "grass_tuft", "stone_wall"]:
		assert_is_not_null(mission._prepared_model_mesh(model_name), "new realism model should resolve: %s" % model_name)
	mission.free()


func test_scatter_is_deterministic_and_avoids_roads_and_objectives():
	var mission: Variant = _new_mission()
	var zones: Array = mission._base_avoid_zones()
	var first: Array = mission._scatter_positions(71031, 60, 56.0, 1.0, zones)
	var second: Array = mission._scatter_positions(71031, 60, 56.0, 1.0, zones)
	assert_eq(first.size(), 60)
	assert_eq(first.size(), second.size())
	for i in range(first.size()):
		var p: Vector3 = first[i]
		assert_eq(p, second[i], "scatter must be deterministic for a fixed seed")
		assert_greater_equal(mission._road_clearance(p), 1.0, "scatter point should clear road edges")
		for zone in zones:
			var zpos: Vector3 = zone[0]
			assert_greater_equal(Vector2(p.x - zpos.x, p.z - zpos.z).length(), float(zone[1]) - 0.001)
	assert_less(mission._road_clearance(Vector3(0, 0, 20)), 0.0, "main road centre should register as inside the road")
	assert_greater(mission._road_clearance(Vector3(60, 0, 90)), 1.0, "open field should clear the road network")
	mission.free()


func test_objective_and_extraction_markers_are_muted():
	var mission: Variant = _new_mission()
	GameState.ensure_starter_roster()
	GameState.start_mission(ContractData.new("realism_test_contract", "wwii", false))
	mission._build_objectives()
	mission._build_extraction()
	assert_eq(mission._objective_markers.size(), GameState.objectives.size())
	assert_greater_equal(mission._objective_markers.size(), 4)
	for marker in mission._objective_markers:
		var marker_node := marker as Node3D
		var spinner := marker_node.get_node_or_null("Spinner")
		if str(marker_node.get_meta("objective_kind", "")) == "extract":
			assert_is_null(spinner, "extraction objective marker should not duplicate the extraction pad spinner")
			continue
		assert_is_not_null(spinner)
		if spinner != null:
			var has_mesh := false
			var has_light := false
			for child in spinner.get_children():
				if child is MeshInstance3D:
					var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
					assert_is_not_null(mat)
					if mat != null:
						has_mesh = true
						assert_less_equal(mat.emission_energy_multiplier, 0.7, "objective glow should be restrained")
						assert_less_equal(_color_saturation(mat.albedo_color), 0.55, "objective marker color should be muted")
				elif child is OmniLight3D:
					has_light = true
					assert_less_equal((child as OmniLight3D).light_energy, 0.45)
			assert_true(has_mesh and has_light)
			var props := marker_node.get_node_or_null("Props")
			assert_is_not_null(props, "non-extraction objectives should carry grounded landmark props")
	assert_is_not_null(mission._extraction_light)
	if mission._extraction_light != null:
		assert_less_equal(mission._extraction_light.light_energy, 0.2, "locked extraction beacon should be subtle")
	assert_is_not_null(mission._extraction_mat)
	if mission._extraction_mat != null:
		assert_is_not_null(mission._extraction_mat.albedo_texture, "extraction pad should use a textured metal surface")
		assert_true(mission._extraction_mat.metallic >= 0.1)
		assert_greater_equal(mission._extraction_mat.roughness, 0.5)
	mission.free()
	GameState.mission_started = false
