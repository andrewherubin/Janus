extends "res://tests/framework/test_case.gd"

## World realism checks: overcast sky shader and weather palette integration,
## outer heightfield terrain + collision, terrain/water shaders and wetness,
## pond/creek water feature, capped deterministic scatter/crops/forest,
## living battlefield ambience, and gameplay clearance preservation.

const MissionScript = preload("res://game/src/ui/mission.gd")


func _new_mission() -> Variant:
	return MissionScript.new()


func _find_env(mission: Node) -> WorldEnvironment:
	for child in mission.get_children():
		if child is WorldEnvironment:
			return child as WorldEnvironment
	return null


func _apply_weather(mission: Variant, preset_id: String) -> Dictionary:
	var defs: Dictionary = mission._weather_preset_defs()
	var preset: Dictionary = (defs[preset_id] as Dictionary).duplicate(true)
	preset["id"] = preset_id
	mission._active_weather = preset
	return mission._apply_weather_to_palette(mission._environment_palette("wwii"), preset)


func _static_point_clear(root: Node, point: Vector3, radius: float) -> bool:
	var flat_point := Vector3(point.x, 0.0, point.z)
	for child in root.get_children():
		if not (child is StaticBody3D):
			continue
		var body := child as StaticBody3D
		for sub in body.get_children():
			if not (sub is CollisionShape3D):
				continue
			var col := sub as CollisionShape3D
			if not (col.shape is BoxShape3D):
				continue
			var half := (col.shape as BoxShape3D).size * 0.5
			if half.x > 10.0 or half.z > 10.0:
				continue
			var local := body.transform.affine_inverse() * flat_point - col.position
			if absf(local.x) <= half.x + radius and absf(local.z) <= half.z + radius:
				return false
	return true


func test_world_shaders_exist_and_declare_expected_features():
	var paths: Array[String] = [
		MissionScript.SKY_SHADER_PATH,
		MissionScript.TERRAIN_SHADER_PATH,
		MissionScript.WATER_SHADER_PATH,
	]
	for path in paths:
		assert_true(ResourceLoader.exists(path), "missing world shader: %s" % path)
		var res = load(path)
		assert_true(res is Shader, "world shader should import as Shader: %s" % path)
		if res is Shader:
			var shader := res as Shader
			assert_greater(shader.code.length(), 400, "shader should contain real implementation: %s" % path)
			assert_greater(shader.get_shader_uniform_list().size(), 8, "shader should expose tunable uniforms: %s" % path)
	var sky = load(MissionScript.SKY_SHADER_PATH)
	if sky is Shader:
		var sky_code := (sky as Shader).code
		for token in ["shader_type sky", "fbm(", "TIME", "cloud_coverage", "horizon_break", "fire_glow_strength", "LIGHT0_DIRECTION", "warp_uv"]:
			assert_true(sky_code.contains(token), "sky shader missing %s" % token)
	var terrain = load(MissionScript.TERRAIN_SHADER_PATH)
	if terrain is Shader:
		var terrain_code := (terrain as Shader).code
		for token in ["shader_type spatial", "grass_albedo", "mud_albedo", "dirt_albedo", "grass_roughness", "mud_roughness", "dirt_roughness", "grass_ao", "mud_ao", "dirt_ao", "has_roughness", "has_ao", "macro_scale", "wetness", "puddle_amount", "distance_tint", "has_textures", "NORMAL_MAP"]:
			assert_true(terrain_code.contains(token), "terrain shader missing %s" % token)
	var water = load(MissionScript.WATER_SHADER_PATH)
	if water is Shader:
		var water_code := (water as Shader).code
		for token in ["shader_type spatial", "water_albedo", "water_normal", "water_roughness", "has_roughness", "rain_ripples", "ripple_strength", "fresnel", "NORMAL_MAP", "ALPHA"]:
			assert_true(water_code.contains(token), "water shader missing %s" % token)


func test_sky_material_tracks_weather_presets_and_environment_uses_it():
	var mission: Variant = _new_mission()
	var coverage: Dictionary = {}
	var fire_glow: Dictionary = {}
	for preset_id in ["overcast_dawn", "mud_rain", "dusk_ember"]:
		var palette: Dictionary = _apply_weather(mission, preset_id)
		var mat: Variant = mission._build_sky_material(palette, mission._current_weather())
		assert_true(mat is ShaderMaterial, "sky should use custom shader material for %s" % preset_id)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			assert_is_not_null(sm.shader)
			if sm.shader != null:
				assert_eq(sm.shader.resource_path, MissionScript.SKY_SHADER_PATH)
				assert_true(sm.shader.code.contains("shader_type sky"))
			assert_true(sm.get_shader_parameter("sky_top_color") is Color)
			assert_true(sm.get_shader_parameter("cloud_dark_color") is Color)
			assert_true(sm.get_shader_parameter("horizon_break_color") is Color)
			assert_true(sm.get_shader_parameter("fire_glow_color") is Color)
			var cov := float(sm.get_shader_parameter("cloud_coverage"))
			var fire := float(sm.get_shader_parameter("fire_glow_strength"))
			assert_true(cov >= 0.5 and cov <= 1.0, "cloud coverage should stay in a plausible range")
			assert_true(fire >= 0.0 and fire <= 1.0, "horizon fire glow should be restrained")
			assert_true(float(sm.get_shader_parameter("sun_glow")) >= 0.1)
			assert_true(float(sm.get_shader_parameter("cloud_speed")) > 0.0)
			coverage[preset_id] = cov
			fire_glow[preset_id] = fire
		assert_true(mission._sky_material == mat, "built sky material should be cached on the mission")
	assert_greater(float(coverage["mud_rain"]), float(coverage["overcast_dawn"]), "rain preset should thicken the cloud deck")
	assert_greater(float(fire_glow["dusk_ember"]), float(fire_glow["overcast_dawn"]), "dusk preset should strengthen the horizon fire glow")
	var fallback_params: Dictionary = mission._weather_sky_params("unknown_preset")
	assert_true(fallback_params.has("cloud_coverage"))
	assert_in_delta(float(fallback_params["cloud_coverage"]), float(mission._weather_sky_params("overcast_dawn")["cloud_coverage"]), 0.0001)

	var env_mission: Variant = _new_mission()
	env_mission._mission_def = {"id": "wwii_strongpoint", "era": "wwii"}
	var preset: Dictionary = env_mission._weather_preset_for_mission("wwii_strongpoint")
	env_mission._active_weather = preset
	var palette_env: Dictionary = env_mission._apply_weather_to_palette(env_mission._environment_palette("wwii"), preset)
	env_mission._build_environment(palette_env)
	var env_node := _find_env(env_mission)
	assert_is_not_null(env_node)
	if env_node != null:
		var env: Environment = env_node.environment
		assert_true(env.sky != null, "environment should define a sky")
		if env.sky != null:
			assert_true(env.sky.sky_material is ShaderMaterial, "overcast sky shader should drive the environment sky")
			assert_greater_equal(env.sky.radiance_size, Sky.RADIANCE_SIZE_128)
			assert_eq(env.sky.process_mode, Sky.PROCESS_MODE_INCREMENTAL)
		assert_greater_equal(env.volumetric_fog_length, 96.0, "volumetric haze should cover the larger vista")
		assert_false(env.ssr_enabled)
		assert_false(env.ssil_enabled)
		assert_false(env.sdfgi_enabled)
	for child in env_mission.get_children():
		if child is DirectionalLight3D and str(child.name) == "Sun":
			var sun := child as DirectionalLight3D
			assert_greater_equal(sun.directional_shadow_max_distance, 125.0)
			assert_less_equal(sun.directional_shadow_max_distance, 130.0)
	env_mission.free()
	mission.free()


func test_outer_terrain_relief_bounds_and_collision():
	var mission: Variant = _new_mission()
	var palette: Dictionary = _apply_weather(mission, "overcast_dawn")
	var mi: MeshInstance3D = mission._build_outer_terrain(palette)
	assert_is_not_null(mi)
	assert_eq(str(mi.name), "OuterTerrain")
	assert_true(mi.mesh is ArrayMesh)
	if mi.mesh != null:
		var aabb := mi.mesh.get_aabb()
		assert_greater_equal(aabb.size.x, 3000.0, "outer terrain should extend past the 2 km playable map")
		assert_greater_equal(aabb.size.z, 3000.0)
		assert_greater(aabb.size.y, 5.0, "outer terrain should have real vertical relief")
		assert_greater_equal(mi.mesh.get_surface_count(), 1)
	assert_true(mi.material_override is ShaderMaterial)
	if mi.material_override is ShaderMaterial:
		var mat := mi.material_override as ShaderMaterial
		assert_eq(mat.shader.resource_path, MissionScript.TERRAIN_SHADER_PATH)
		assert_greater_equal(float(mat.get_shader_parameter("outer_grass")), 0.8)
		assert_greater_equal(float(mat.get_shader_parameter("has_textures")), 0.5)
		assert_greater_equal(float(mat.get_shader_parameter("has_normals")), 0.5)
	for pos in [Vector3(0, 0, 0), Vector3(480, 0, -350), Vector3(-480, 0, 480), Vector3(350, 0, 490)]:
		var playable_y: float = mission._terrain_height(pos.x, pos.z)
		assert_true(is_finite(playable_y), "playable terrain height must be finite")
		var outer_y: float = mission._outer_terrain_height(pos.x, pos.z)
		assert_less_equal(outer_y, playable_y + 0.001, "outer terrain should skirt just below the playable heightfield")
		assert_greater_equal(outer_y, playable_y - 0.26, "outer terrain interior should stay close to the playable heightfield")
	# Boundary seam must match the playable heightfield exactly at +-1024 m.
	for pos in [Vector3(1024, 0, 0), Vector3(-1024, 0, 480), Vector3(0, 0, 1024), Vector3(640, 0, -1024)]:
		assert_in_delta(mission._outer_terrain_height(pos.x, pos.z), mission._terrain_height(pos.x, pos.z), 0.0001, "outer terrain must meet the playable edge without a cliff seam")
	assert_greater(mission._outer_terrain_height(1300.0, 0.0), 5.0, "outer terrain should rise into rims/hills")
	assert_greater(mission._outer_terrain_height(-180.0, -1200.0), 5.0, "north ridge should form a distant silhouette")
	var body := mission.get_node_or_null("OuterTerrainBody") as StaticBody3D
	assert_is_not_null(body)
	if body != null:
		var col := body.get_child(0) as CollisionShape3D
		assert_is_not_null(col)
		if col != null:
			assert_true(col.shape is ConcavePolygonShape3D)
			if col.shape is ConcavePolygonShape3D:
				assert_greater((col.shape as ConcavePolygonShape3D).get_faces().size(), 1000, "outer terrain collision should cover the heightfield")
	var again: MeshInstance3D = mission._build_outer_terrain(palette)
	assert_true(again == mi, "outer terrain build should be idempotent")
	var other: Variant = _new_mission()
	assert_in_delta(other._outer_terrain_height(401.5, -333.5), mission._outer_terrain_height(401.5, -333.5), 0.0001, "terrain height must be deterministic")
	other.free()
	mission.free()


func test_terrain_and_water_materials_follow_weather_wetness():
	var mission: Variant = _new_mission()
	var palette: Dictionary = _apply_weather(mission, "overcast_dawn")
	var dry_weather: Dictionary = mission._active_weather.duplicate(true)
	dry_weather["wetness"] = 0.0
	dry_weather["rain_amount"] = 0
	dry_weather["id"] = "dry_test"
	mission._active_weather = dry_weather
	var args := [Color(0.35, 0.36, 0.26), Color(0.27, 0.24, 0.19), Color(0.45, 0.38, 0.29), Color(0.40, 0.39, 0.35), Color(0.56, 0.57, 0.54)]
	var dry_mat: Material = mission._terrain_material(args[0], args[1], args[2], args[3], args[4], 0.0)
	var wet_weather := dry_weather.duplicate(true)
	wet_weather["wetness"] = 0.9
	wet_weather["rain_amount"] = 360
	wet_weather["id"] = "wet_test"
	mission._active_weather = wet_weather
	var wet_mat: Material = mission._terrain_material(args[0], args[1], args[2], args[3], args[4], 0.9)
	assert_true(dry_mat is ShaderMaterial)
	assert_true(wet_mat is ShaderMaterial)
	if dry_mat is ShaderMaterial and wet_mat is ShaderMaterial:
		var dm := dry_mat as ShaderMaterial
		var wm := wet_mat as ShaderMaterial
		assert_true(dm != wm, "dry and wet terrain materials should be distinct")
		assert_eq(dm.shader.resource_path, MissionScript.TERRAIN_SHADER_PATH)
		assert_in_delta(float(dm.get_shader_parameter("wetness")), 0.0, 0.001)
		assert_in_delta(float(wm.get_shader_parameter("wetness")), 0.9, 0.001)
		assert_less(float(dm.get_shader_parameter("puddle_amount")), float(wm.get_shader_parameter("puddle_amount")), "wet terrain should carry more standing water")
		assert_in_delta(float(dm.get_shader_parameter("rain_exposure")), 0.0, 0.001)
		assert_in_delta(float(wm.get_shader_parameter("rain_exposure")), 1.0, 0.001)
		assert_greater_equal(float(dm.get_shader_parameter("has_textures")), 0.5, "terrain shader should bind existing ground albedo maps")
		assert_greater_equal(float(dm.get_shader_parameter("has_normals")), 0.5, "terrain shader should bind existing ground normal maps")
		assert_greater_equal(float(dm.get_shader_parameter("has_roughness")), 0.5, "terrain shader should bind ground roughness maps")
		assert_greater_equal(float(dm.get_shader_parameter("has_ao")), 0.5, "terrain shader should bind ground AO maps")
		assert_is_not_null(dm.get_shader_parameter("grass_roughness"))
		assert_is_not_null(dm.get_shader_parameter("mud_roughness"))
		assert_is_not_null(dm.get_shader_parameter("dirt_roughness"))
		assert_is_not_null(dm.get_shader_parameter("grass_ao"))
		assert_is_not_null(dm.get_shader_parameter("mud_ao"))
		assert_is_not_null(dm.get_shader_parameter("dirt_ao"))
		assert_true(dm.get_shader_parameter("grass_tint") is Color)
		assert_true(dm.get_shader_parameter("distance_tint") is Color)
		var wet_mat_again: Material = mission._terrain_material(args[0], args[1], args[2], args[3], args[4], 0.9)
		assert_true(wet_mat_again == wet_mat, "terrain materials should be cached and shared")

	mission._active_weather = dry_weather
	var dry_water: Material = mission._water_material(Color(0.19, 0.21, 0.22), 0.45, 0.82, 0.5)
	mission._active_weather = wet_weather
	var wet_water: Material = mission._water_material(Color(0.19, 0.21, 0.22), 0.45, 0.82, 0.5)
	assert_true(dry_water is ShaderMaterial)
	assert_true(wet_water is ShaderMaterial)
	if dry_water is ShaderMaterial and wet_water is ShaderMaterial:
		var dw := dry_water as ShaderMaterial
		var ww := wet_water as ShaderMaterial
		assert_true(dw != ww)
		assert_eq(dw.shader.resource_path, MissionScript.WATER_SHADER_PATH)
		assert_in_delta(float(dw.get_shader_parameter("rain_ripples")), 0.0, 0.001)
		assert_in_delta(float(ww.get_shader_parameter("rain_ripples")), 1.0, 0.001)
		assert_less(float(dw.get_shader_parameter("wetness")), float(ww.get_shader_parameter("wetness")))
		assert_true(dw.get_shader_parameter("shallow_color") is Color)
		assert_greater_equal(float(dw.get_shader_parameter("has_textures")), 0.5)
		assert_greater_equal(float(dw.get_shader_parameter("has_normals")), 0.5)
		assert_greater_equal(float(dw.get_shader_parameter("has_roughness")), 0.5, "water shader should bind roughness map")
		assert_is_not_null(dw.get_shader_parameter("water_roughness"))
		assert_less(float(dw.get_shader_parameter("opacity")), 1.0, "water should keep a readable depth blend")

	for kind in ["ground_grass", "ground_mud", "ground_dirt", "ground_gravel", "ground_cobble"]:
		var gm: Material = mission._ground_patch_material(str(kind), Color(0.35, 0.36, 0.26))
		assert_true(gm is ShaderMaterial, "ground patch kind %s should use the conforming ground patch shader" % str(kind))
		if gm is ShaderMaterial:
			var gsm := gm as ShaderMaterial
			assert_eq(gsm.shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
			assert_true(gsm.shader.code.contains("ALPHA"), "ground patch shader should feather overlay edges")
			assert_true(gsm.shader.code.contains("v_alpha"), "ground patch shader should read vertex alpha")
			assert_greater_equal(float(gsm.get_shader_parameter("has_textures")), 0.5)
			if str(kind) in ["ground_gravel", "ground_cobble"]:
				assert_greater_equal(float(gsm.get_shader_parameter("has_single")), 0.5)
				assert_is_not_null(gsm.get_shader_parameter("single_albedo"))
			else:
				assert_less(float(gsm.get_shader_parameter("single_mode")), 0.5)
				assert_is_not_null(gsm.get_shader_parameter("grass_albedo"))
	var fallback_palette: Dictionary = palette
	assert_true(fallback_palette.has("fog_color"))
	mission.free()


func test_water_feature_shader_geometry_reeds_and_avoid_zones():
	var mission: Variant = _new_mission()
	var palette: Dictionary = _apply_weather(mission, "overcast_dawn")
	mission._world_palette = palette
	var layout: Dictionary = mission._ensure_layout()
	mission._build_water_feature(palette, layout)
	var root := mission.get_node_or_null("WaterFeature") as Node3D
	var creek: MeshInstance3D = null
	assert_is_not_null(root)
	if root != null:
		assert_eq(root.get_child_count(), 4, "water feature should contain pond lobes, creek banks and creek water")
		var pond := root.get_node_or_null("PondWater") as MeshInstance3D
		assert_is_not_null(pond)
		if pond != null:
			assert_true(pond.material_override is ShaderMaterial)
			if pond.material_override is ShaderMaterial:
				var pmat := pond.material_override as ShaderMaterial
				assert_eq(pmat.shader.resource_path, MissionScript.WATER_SHADER_PATH)
				assert_greater_equal(float(pmat.get_shader_parameter("has_textures")), 0.5)
				assert_greater_equal(float(pmat.get_shader_parameter("has_normals")), 0.5)
				assert_in_delta(float(pmat.get_shader_parameter("rain_ripples")), 0.0, 0.001)
		creek = root.get_node_or_null("CreekWater") as MeshInstance3D
		assert_is_not_null(creek)
		if creek != null:
			assert_true(creek.mesh is ArrayMesh)
			if creek.mesh != null:
				var caabb := creek.mesh.get_aabb()
				assert_greater(caabb.size.x, 300.0, "creek ribbon should wind across the larger map")
				assert_greater(caabb.size.z, 60.0)
			assert_true(creek.material_override is ShaderMaterial)
		var banks := root.get_node_or_null("CreekBanks") as MeshInstance3D
		assert_is_not_null(banks)
		if banks != null:
			assert_true(banks.material_override is ShaderMaterial)
			if banks.material_override is ShaderMaterial:
				assert_eq((banks.material_override as ShaderMaterial).shader.resource_path, MissionScript.GROUND_PATCH_SHADER_PATH)
		for child in root.get_children():
			assert_false(child is StaticBody3D or child is CollisionShape3D, "water must not add blocking collision")
	var reeds := mission.get_node_or_null("PondReeds") as MultiMeshInstance3D
	assert_is_not_null(reeds)
	if reeds != null:
		assert_greater(reeds.multimesh.instance_count, 20)
		assert_less_equal(reeds.multimesh.instance_count, MissionScript.MAX_POND_REEDS, "pond reeds should stay tightly capped")
	var pond_center: Vector3 = layout["pond"]["center"]
	assert_true(mission._inside_pond(pond_center.x, pond_center.z))
	assert_false(mission._inside_pond(pond_center.x + 120.0, pond_center.z))
	var zones: Array = mission._water_avoid_zones(layout)
	assert_greater(zones.size(), 5)
	var key_points: Array = []
	for raw_site in layout.get("sites", []):
		var site: Dictionary = raw_site
		key_points.append_array(site.get("insertion", []))
		key_points.append_array(site.get("objectives", []))
		key_points.append_array(site.get("enemy_spawns", []))
		key_points.append_array(site.get("reinforcement_spawns", []))
		key_points.append(site.get("staging_center", Vector3.ZERO))
		key_points.append(site.get("extraction", Vector3.ZERO))
	for pos in key_points:
		var p: Vector3 = pos
		assert_false(mission._point_blocked_by_zones(p, zones), "water should not cover a key gameplay point: %s" % str(p))
	var second: Variant = _new_mission()
	var palette2: Dictionary = _apply_weather(second, "overcast_dawn")
	second._world_palette = palette2
	second._build_water_feature(palette2, second._ensure_layout())
	var creek2 := second.get_node_or_null("WaterFeature/CreekWater") as MeshInstance3D
	if creek != null and creek2 != null and creek.mesh != null and creek2.mesh != null:
		assert_in_delta(creek.mesh.get_aabb().size.x, creek2.mesh.get_aabb().size.x, 0.001, "creek geometry should be deterministic")
	second.free()
	mission.free()


func test_crops_boundaries_and_distant_forest_are_capped_and_deterministic():
	var mission: Variant = _new_mission()
	mission._mission_def = {"id": "wwii_patrol", "era": "wwii"}
	var layout: Dictionary = mission._ensure_layout()
	mission._build_world()
	var names := ["PerimeterTreeline", "GrassScatter", "RockScatter", "BushScatter", "CropRows", "FieldBoundaries", "DistantForest", "PondReeds"]
	var counts: Dictionary = {}
	var total_instances := 0
	for n in names:
		var mmi := mission.get_node_or_null(n) as MultiMeshInstance3D
		assert_is_not_null(mmi, "missing multimesh %s" % n)
		if mmi != null:
			var cnt := mmi.multimesh.instance_count
			assert_greater(cnt, 0)
			counts[n] = cnt
			total_instances += cnt
			if n == "CropRows":
				assert_less_equal(cnt, MissionScript.MAX_CROP_INSTANCES, "crops should stay within their instance cap")
			elif n == "FieldBoundaries":
				assert_less_equal(cnt, MissionScript.MAX_BOUNDARY_INSTANCES, "field boundaries should stay capped")
			elif n == "DistantForest":
				assert_less_equal(cnt, MissionScript.MAX_DISTANT_TREES, "distant forest should stay capped")
				assert_greater_equal(cnt, 60, "distant forest should form a readable ridge silhouette")
	assert_greater(int(counts.get("CropRows", 0)), 60)
	assert_greater(int(counts.get("FieldBoundaries", 0)), 8)
	assert_less_equal(total_instances, 9000, "total MultiMesh scatter should stay within the 2 km budget")
	var avoid: Array = mission._field_scatter_avoid_zones(layout)
	var crop_transforms: Array[Transform3D] = mission._build_crop_transforms(avoid, layout)
	assert_less_equal(crop_transforms.size(), MissionScript.MAX_CROP_INSTANCES)
	assert_greater(crop_transforms.size(), 60)
	for i in range(crop_transforms.size()):
		var origin: Vector3 = crop_transforms[i].origin
		assert_greater_equal(mission._road_clearance(origin, layout), 1.39, "crop rows should clear the roads")
		assert_false(mission._inside_pond(origin.x, origin.z, 0.2, layout), "crop rows should stay out of the pond")
		assert_false(mission._point_blocked_by_zones(origin, avoid), "crop rows should respect staging/village/objective pads")
	var boundary_transforms: Array[Transform3D] = mission._build_field_boundary_transforms(avoid, layout)
	assert_less_equal(boundary_transforms.size(), MissionScript.MAX_BOUNDARY_INSTANCES)
	assert_greater(boundary_transforms.size(), 8)
	for i in range(boundary_transforms.size()):
		var borigin: Vector3 = boundary_transforms[i].origin
		assert_greater_equal(mission._road_clearance(borigin, layout), 2.19, "hedgerow boundaries should clear roads")
		assert_false(mission._inside_pond(borigin.x, borigin.z, 0.2, layout))
	var forest_transforms: Array[Transform3D] = mission._build_distant_forest_transforms(layout)
	assert_less_equal(forest_transforms.size(), MissionScript.MAX_DISTANT_TREES)
	assert_greater_equal(forest_transforms.size(), 60)
	for i in range(0, forest_transforms.size(), 12):
		var forigin: Vector3 = forest_transforms[i].origin
		assert_greater(forigin.distance_to(Vector3.ZERO), MissionScript.MAP_HALF_EXTENT, "distant forest should sit beyond the 1 km map")
	# Deterministic across identical helper calls / mission instances.
	var crop_again: Array[Transform3D] = mission._build_crop_transforms(avoid, layout)
	assert_eq(crop_again.size(), crop_transforms.size())
	assert_true(crop_again[0].origin.distance_to(crop_transforms[0].origin) < 0.0001)
	assert_true(crop_again[crop_again.size() - 1].origin.distance_to(crop_transforms[crop_transforms.size() - 1].origin) < 0.0001)
	var second: Variant = _new_mission()
	var layout2: Dictionary = second._ensure_layout()
	var avoid2: Array = second._field_scatter_avoid_zones(layout2)
	var boundary_again: Array[Transform3D] = second._build_field_boundary_transforms(avoid2, layout2)
	assert_eq(boundary_again.size(), boundary_transforms.size())
	assert_true(boundary_again[0].origin.distance_to(boundary_transforms[0].origin) < 0.0001)
	var forest_again: Array[Transform3D] = second._build_distant_forest_transforms(layout2)
	assert_eq(forest_again.size(), forest_transforms.size())
	assert_true(forest_again[forest_again.size() - 1].origin.distance_to(forest_transforms[forest_transforms.size() - 1].origin) < 0.0001)
	second.free()
	mission.free()


func test_living_world_ambience_and_particle_budget_across_presets():
	var preset_cases := [
		["wwii_patrol", "overcast_dawn"],
		["wwii_strongpoint", "mud_rain"],
		["wwii_supply_raid", "dusk_ember"],
		["wwii_woodland_ambush", "misty_dawn"],
	]
	for item in preset_cases:
		var preset_id := str(item[0])
		var weather_id := str(item[1])
		var mission: Variant = _new_mission()
		mission._mission_def = {"id": preset_id, "era": "wwii"}
		mission._build_world()
		assert_eq(str(mission._active_weather.get("id", "")), weather_id)
		var particle_total := 0
		var leaves_found := false
		for child in mission.get_children():
			if child is CPUParticles3D:
				var cp := child as CPUParticles3D
				particle_total += cp.amount
				if str(cp.name) == "WindLeaves":
					leaves_found = true
					assert_greater(cp.amount, 0)
					assert_is_not_null(cp.mesh)
		assert_true(leaves_found, "wind-blown leaves/ash should exist for %s" % weather_id)
		assert_greater(particle_total, 250)
		assert_less_equal(particle_total, 1200, "particle budget exceeded for %s" % weather_id)
		if weather_id == "mud_rain":
			assert_is_not_null(mission._weather_rain, "mud_rain should spawn rain")
			assert_is_not_null(mission._weather_leaves)
		else:
			assert_is_null(mission._weather_rain, "dry presets should not spawn rain")
		assert_less_equal(mission._fog_banks.size(), MissionScript.MAX_FOG_BANKS)
		var flock := mission.get_node_or_null("BirdsFlock") as Node3D
		assert_is_not_null(flock)
		if flock != null:
			assert_greater_equal(flock.get_child_count(), 6)
			assert_less_equal(flock.get_child_count(), 12)
		var haze := mission.get_node_or_null("HorizonHaze") as Node3D
		assert_is_not_null(haze)
		if haze != null:
			assert_greater_equal(haze.get_child_count(), 5)
		var patrol := mission.get_node_or_null("DistantPatrol") as Node3D
		assert_is_not_null(patrol)
		if patrol != null:
			assert_greater(patrol.get_child_count(), 0, "distant allied silhouettes should sit on the far ridge")
		var searchlights := 0
		var ground_fires := 0
		var distant_fires := 0
		for child in mission.get_children():
			var cname := str(child.name)
			if cname.begins_with("SearchlightBeam"):
				searchlights += 1
			elif cname.begins_with("GroundFireLight"):
				ground_fires += 1
			elif cname.begins_with("DistantFireLight"):
				distant_fires += 1
		assert_eq(searchlights, 3, "distant searchlight beams should sweep the outer horizon beyond the 1 km map")
		assert_greater_equal(ground_fires, 1, "each mission sector should have a local ground fire")
		assert_less_equal(ground_fires, 3, "site plus forward-camp fires should stay within budget")
		assert_eq(distant_fires, 3, "three distant fires should glow beyond the wall")
		var glow_count := 0
		for prop in mission._animated_props:
			if str(prop.get("kind", "")) == "fire_glow":
				glow_count += 1
		assert_greater_equal(glow_count, 4)
		if flock != null and flock.get_child_count() > 0:
			var bird := flock.get_child(0) as Node3D
			mission._world_anim_t = 1.3
			mission._update_feedback_fx(0.02)
			if bird != null:
				assert_greater(absf(bird.rotation.z), 0.001, "bird wings should flap in the ambient update")
		mission.free()


func test_ambient_battle_shell_smoke_and_fire_glow_animation():
	var mission: Variant = _new_mission()
	var sample := {"t": 0.0, "angle": 0.5, "dist": 84.0, "y": 1.2, "kind": "shell", "scale": 1.0, "yaw": 0.0}
	var root: Node3D = mission._spawn_ambient_battle_event(sample)
	assert_is_not_null(root)
	if root != null:
		var smoke := root.get_node_or_null("ShellSmoke") as MeshInstance3D
		assert_is_not_null(smoke, "shell bursts should leave a lingering smoke plume")
		if smoke != null:
			var smoke_mat := smoke.material_override as StandardMaterial3D
			assert_is_not_null(smoke_mat)
			mission._update_ambient_fx(1.2)
			assert_greater(smoke.position.y, 1.7, "shell smoke should rise after the burst")
			if smoke_mat != null:
				assert_greater(smoke_mat.albedo_color.a, 0.05, "shell smoke should be visible mid-life")
	assert_eq(mission._ambient_fx.size(), 1)
	mission._update_ambient_fx(4.0)
	assert_eq(mission._ambient_fx.size(), 0, "ambient shell FX should expire")
	var palette: Dictionary = _apply_weather(mission, "dusk_ember")
	mission._world_palette = palette
	mission._build_living_world(palette)
	var saw_glow := false
	for prop in mission._animated_props:
		if str(prop.get("kind", "")) == "fire_glow":
			var node := prop.get("node") as Node3D
			var mat := prop.get("material") as StandardMaterial3D
			if node != null and mat != null:
				var before_alpha := mat.albedo_color.a
				var before_scale := node.scale
				mission._world_anim_t = 0.45
				mission._update_feedback_fx(0.02)
				assert_true(absf(mat.albedo_color.a - before_alpha) > 0.0001 or node.scale != before_scale, "fire glow should flicker")
				saw_glow = true
				break
	assert_true(saw_glow, "living world should register animated fire glows")
	mission.free()


func test_world_water_embankments_and_outer_terrain_preserve_clearance():
	var mission: Variant = _new_mission()
	mission._mission_def = {"id": "wwii_patrol", "era": "wwii"}
	var layout: Dictionary = mission._ensure_layout()
	mission._build_world()
	for pos in layout.get("player_spawns", []):
		var spawn_pos: Vector3 = pos
		assert_true(is_finite(mission._terrain_height(spawn_pos.x, spawn_pos.z)), "player spawn terrain height should be finite")
		assert_true(_static_point_clear(mission, pos, 0.6), "player spawn should stay clear: %s" % str(pos))
	for pos in layout.get("objective_positions", []):
		assert_true(_static_point_clear(mission, pos, 0.8), "objective area should stay clear: %s" % str(pos))
	assert_true(_static_point_clear(mission, layout.get("extraction_position", Vector3.ZERO), 1.0), "extraction pad should stay clear")
	for pos in layout.get("enemy_spawns", []):
		assert_true(_static_point_clear(mission, pos, 0.55), "enemy spawn should stay clear: %s" % str(pos))
	for pos in layout.get("reinforcement_spawns", []):
		assert_true(_static_point_clear(mission, pos, 0.55), "reinforcement spawn should stay clear: %s" % str(pos))
	var terrain_mesh := mission.get_node_or_null("PlayableTerrain") as MeshInstance3D
	assert_is_not_null(terrain_mesh, "playable 1 km heightfield mesh should exist")
	if terrain_mesh != null and terrain_mesh.mesh != null:
		var terrain_aabb := terrain_mesh.mesh.get_aabb()
		assert_greater_equal(terrain_aabb.size.x, 1024.0)
		assert_greater_equal(terrain_aabb.size.z, 1024.0)
		assert_greater(terrain_aabb.size.y, 8.0, "playable terrain should have real elevation relief")
	var terrain_body := mission.get_node_or_null("PlayableTerrainBody") as StaticBody3D
	assert_is_not_null(terrain_body, "playable terrain should carry trimesh collision")
	if terrain_body != null:
		var terrain_col := terrain_body.get_child(0) as CollisionShape3D
		assert_is_not_null(terrain_col)
		if terrain_col != null and terrain_col.shape is ConcavePolygonShape3D:
			assert_greater((terrain_col.shape as ConcavePolygonShape3D).get_faces().size(), 1000, "playable terrain collision should cover the full map")
	for name in ["Embankments", "WaterFeature", "DistantPatrol", "BirdsFlock", "HorizonHaze"]:
		var node: Node = mission.get_node_or_null(str(name))
		assert_is_not_null(node, "missing world node %s" % str(name))
		if node != null:
			for child in node.get_children():
				assert_false(child is StaticBody3D or child is CollisionShape3D, "%s should not contain blocking static bodies" % str(name))
	var outer_body := mission.get_node_or_null("OuterTerrainBody") as StaticBody3D
	assert_is_not_null(outer_body)
	if outer_body != null:
		var outer_col := outer_body.get_child(0) as CollisionShape3D
		assert_true(outer_col != null and outer_col.shape is ConcavePolygonShape3D)
	mission.free()
