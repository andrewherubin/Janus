extends "res://tests/framework/test_case.gd"

## Environment asset library, realistic PBR terrain wiring, enterable
## buildings, dense collidable dressing and physics clearance checks.

const MissionScript = preload("res://game/src/ui/mission.gd")
const WorldAssetLibraryScript = preload("res://game/src/ui/world_asset_library.gd")
const BattlefieldRulesScript = preload("res://game/src/rules/battlefield_rules.gd")

const MISSION_IDS: Array[String] = [
	"wwii_patrol", "wwii_strongpoint", "wwii_supply_raid", "wwii_woodland_ambush",
]
const EXPECTED_BUILDING_TYPES := {
	"village": ["church", "townhouse", "stone_house", "farmhouse", "barn_shed", "timber_shed", "stone_ruin"],
	"strongpoint": ["casemate", "command_post", "bunker_room", "stone_ruin", "timber_shed"],
	"depot": ["warehouse_large", "station", "warehouse", "engine_shed", "gatehouse", "timber_shed"],
	"farmstead": ["stone_farmhouse", "barn_large", "orchard_cottage", "barn_shed", "woodland_shed", "timber_shed", "stone_ruin"],
}
const SOLID_SCATTER_MODELS: Array[String] = [
	"fir_sapling", "rock_07", "rock_09", "boulder_01", "dead_tree_trunk_02",
	"old_military_crate", "wooden_crate_02", "wine_barrel_01", "ammo_box", "wooden_ladder",
]


func _new_mission(mission_id: String) -> Variant:
	var mission: Variant = MissionScript.new()
	mission._mission_def = {"id": mission_id, "era": "wwii"}
	return mission


func _key_points(layout: Dictionary) -> Array:
	var points: Array = []
	for raw_site in layout.get("sites", []):
		var site: Dictionary = raw_site
		points.append([site.get("center", Vector3.ZERO), 20.0])
		points.append([site.get("staging_center", Vector3.ZERO), 8.0])
		for raw in site.get("insertion", []):
			points.append([raw, 1.5])
		for raw in site.get("objectives", []):
			points.append([raw, 2.0])
		points.append([site.get("extraction", Vector3.ZERO), 2.0])
		for raw in site.get("enemy_spawns", []):
			points.append([raw, 1.0])
		for raw in site.get("reinforcement_spawns", []):
			points.append([raw, 1.0])
	for raw in layout.get("player_spawns", []):
		points.append([raw, 1.5])
	for raw in layout.get("objective_positions", []):
		points.append([raw, 2.0])
	if layout.has("extraction_position"):
		points.append([layout.get("extraction_position"), 2.0])
	for raw in layout.get("enemy_spawns", []):
		points.append([raw, 1.0])
	for raw in layout.get("reinforcement_spawns", []):
		points.append([raw, 1.0])
	return points


func _collider_radius(record: Dictionary) -> float:
	var shape: Dictionary = record.get("shape", {})
	if shape.has("radius"):
		return float(shape["radius"])
	if shape.has("size"):
		var size: Vector3 = shape["size"]
		return Vector2(size.x, size.z).length() * 0.5
	return 0.0


func test_world_asset_library_manifest_palette_and_budget() -> void:
	WorldAssetLibraryScript.reset_cache()
	assert_true(WorldAssetLibraryScript.manifest_loaded(), "environment manifest should load")
	assert_true(WorldAssetLibraryScript.texture_count() >= 12, "expected a full CC0 PBR texture set")
	assert_true(WorldAssetLibraryScript.model_count() >= 15, "expected realistic CC0 glTF props")
	var summary: Dictionary = WorldAssetLibraryScript.asset_summary()
	assert_true(int(summary["total_bytes"]) > 50 * 1024 * 1024, "environment assets should be real committed files")
	assert_true(int(summary["total_bytes"]) <= int(summary["budget_bytes"]), "environment assets must stay under committed budget")
	assert_true(int(summary["budget_bytes"]) <= 200 * 1024 * 1024, "budget should stay within the 200 MiB ceiling")
	assert_eq(str(summary["license_policy"]), "CC0-1.0")
	for role in ["grass", "forest_floor", "mud", "dirt", "rock", "gravel", "cobble", "plaster", "brick", "roof", "wood", "metal", "concrete", "fabric"]:
		assert_has(WorldAssetLibraryScript.texture_roles(), role)
		assert_false(WorldAssetLibraryScript.texture_entry_for_role(str(role)).is_empty(), "missing texture role %s" % str(role))
	for model_id in ["fir_sapling", "fern_02", "nettle_plant", "grass_bermuda_01", "moss_01", "shrub_02", "shrub_04", "rock_07", "rock_09", "boulder_01", "dead_tree_trunk_02", "dry_branches_medium_01", "old_military_crate", "wooden_crate_02", "wine_barrel_01", "Lantern_01", "ammo_box", "wooden_ladder"]:
		assert_false(WorldAssetLibraryScript.model_entry(model_id).is_empty(), "missing env model %s" % model_id)
	for role in WorldAssetLibraryScript.texture_roles():
		var color: Color = WorldAssetLibraryScript.palette_color(str(role))
		assert_true(color.r >= 0.0 and color.r <= 1.0, "palette colour valid for %s" % str(role))
	for profile in ["village", "strongpoint", "depot", "farmstead"]:
		var theme: Dictionary = WorldAssetLibraryScript.sector_theme(profile)
		assert_false(theme.is_empty(), "missing sector theme %s" % profile)
		assert_true(str(theme.get("label", "")) != "")
	assert_eq(WorldAssetLibraryScript.role_for_world_texture("wood"), "wood")
	assert_eq(WorldAssetLibraryScript.role_for_world_texture("ground_dirt"), "dirt")
	assert_eq(WorldAssetLibraryScript.role_for_world_texture("unknown_kind"), "")
	var tree_models: Array[String] = WorldAssetLibraryScript.models_for_category("tree")
	assert_eq(tree_models.size(), 1)
	assert_eq(str(tree_models[0]), "fir_sapling")


func test_environment_textures_import_as_pbr_map_sets() -> void:
	for role in WorldAssetLibraryScript.texture_roles():
		var entry: Dictionary = WorldAssetLibraryScript.texture_entry_for_role(str(role))
		assert_eq(str(entry.get("license", "")), "CC0-1.0")
		assert_true(str(entry.get("source_url", "")).begins_with("https://polyhaven.com/a/"))
		var maps: Dictionary = WorldAssetLibraryScript.map_set_for_role(str(role))
		assert_true(bool(maps.get("complete", false)), "%s should have all PBR maps imported" % str(role))
		for kind in ["albedo", "normal", "roughness", "ao"]:
			var tex: Texture2D = maps.get(kind) as Texture2D
			assert_is_not_null(tex, "%s missing %s texture" % [str(role), kind])
			if tex != null:
				assert_greater_equal(tex.get_width(), 512)
				assert_less_equal(tex.get_width(), 1024, "PBR textures should stay at modest 1K resolution")
				assert_true(tex.resource_path.contains("game/assets/environment/textures/"))
		assert_is_not_null(maps.get("metallic"), "%s should expose the Poly Haven ARM map" % str(role))
		var path := WorldAssetLibraryScript.texture_path_for_role(str(role), "albedo")
		assert_true(path.begins_with("res://game/assets/environment/textures/"))
	var missing: Dictionary = WorldAssetLibraryScript.map_set_for_role("not_a_role")
	assert_false(bool(missing.get("complete", true)))
	assert_is_null(missing.get("albedo", null))
	assert_eq(WorldAssetLibraryScript.texture_path_for_role("missing", "albedo"), "")
	assert_is_null(WorldAssetLibraryScript.load_role_texture("missing", "albedo"))


func test_environment_models_assemble_normalized_and_fall_back_cleanly() -> void:
	for model_id in WorldAssetLibraryScript.model_ids():
		var entry: Dictionary = WorldAssetLibraryScript.model_entry(model_id)
		assert_eq(str(entry.get("license", "")), "CC0-1.0")
		var collider_type: String = WorldAssetLibraryScript.model_collider_type(model_id)
		assert_true(collider_type in ["box", "cylinder", "none"])
		var mesh: ArrayMesh = WorldAssetLibraryScript.model_mesh(model_id)
		assert_is_not_null(mesh, "glTF model should assemble: %s" % model_id)
		if mesh == null:
			continue
		assert_greater_equal(mesh.get_surface_count(), 1)
		var aabb := mesh.get_aabb()
		var target_height := float(entry.get("target_height_m", 0.0))
		assert_in_delta(aabb.size.y, target_height, 0.03, "%s should normalize to its manifest target height" % model_id)
		assert_in_delta(aabb.position.y, 0.0, 0.02, "%s should sit with its base at y=0" % model_id)
		var center_x := aabb.position.x + aabb.size.x * 0.5
		var center_z := aabb.position.z + aabb.size.z * 0.5
		assert_in_delta(center_x, 0.0, 0.03, "%s should be X centred" % model_id)
		assert_in_delta(center_z, 0.0, 0.03, "%s should be Z centred" % model_id)
		for surf in range(mesh.get_surface_count()):
			var mat := mesh.surface_get_material(surf)
			assert_true(mat is StandardMaterial3D, "%s surface should carry a StandardMaterial3D" % model_id)
			if mat is StandardMaterial3D:
				assert_is_not_null((mat as StandardMaterial3D).albedo_texture)
	var cached: ArrayMesh = WorldAssetLibraryScript.model_mesh("fern_02")
	assert_true(cached == WorldAssetLibraryScript.model_mesh("fern_02"), "assembled models should be cached")
	assert_is_null(WorldAssetLibraryScript.model_mesh("missing_model_xyz"))
	assert_eq(WorldAssetLibraryScript.model_collider_type("missing_model_xyz"), "none")
	assert_is_null(WorldAssetLibraryScript.load_model_scene("missing_model_xyz"))
	assert_eq(WorldAssetLibraryScript.resolve_path(""), "")
	assert_eq(WorldAssetLibraryScript.resolve_path("res://already"), "res://already")
	assert_eq(WorldAssetLibraryScript.resolve_path("./game/assets/environment/x"), "res://game/assets/environment/x")
	for solid_id in SOLID_SCATTER_MODELS:
		assert_true(WorldAssetLibraryScript.model_collider_type(solid_id) in ["box", "cylinder"], "%s must be solid" % solid_id)
	for soft_id in ["fern_02", "nettle_plant", "grass_bermuda_01", "moss_01", "shrub_02", "shrub_04", "dry_branches_medium_01", "Lantern_01"]:
		assert_eq(WorldAssetLibraryScript.model_collider_type(soft_id), "none", "%s foliage detail stays non-colliding" % soft_id)


func test_mission_terrain_and_world_materials_bind_environment_pbr() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	mission._active_weather = mission._weather_preset()
	var terrain: Material = mission._terrain_material(
		Color(0.35, 0.36, 0.26), Color(0.27, 0.24, 0.19), Color(0.45, 0.38, 0.29),
		Color(0.40, 0.39, 0.35), Color(0.56, 0.57, 0.54), 0.25
	)
	assert_true(terrain is ShaderMaterial)
	if terrain is ShaderMaterial:
		var tm := terrain as ShaderMaterial
		assert_greater_equal(float(tm.get_shader_parameter("env_maps")), 0.5, "terrain should use CC0 env PBR maps")
		assert_greater_equal(float(tm.get_shader_parameter("has_rock")), 0.5, "terrain should bind rock maps for slopes")
		assert_greater_equal(float(tm.get_shader_parameter("has_forest")), 0.5, "terrain should bind woodland floor maps")
		for param in ["rock_albedo", "rock_normal", "rock_roughness", "rock_ao", "forest_albedo", "forest_normal", "forest_roughness", "forest_ao"]:
			assert_is_not_null(tm.get_shader_parameter(param), "terrain missing %s" % param)
		assert_true(float(tm.get_shader_parameter("forest_amount")) > 0.0)
		var code: String = load(MissionScript.TERRAIN_SHADER_PATH).code
		for token in ["rock_albedo", "rock_normal", "forest_albedo", "has_rock", "has_forest", "tri_w", "forest_amount", "env_maps"]:
			assert_true(code.contains(token), "terrain shader missing %s" % token)
	for kind in ["ground_dirt", "ground_mud", "ground_grass", "ground_gravel", "ground_cobble"]:
		var patch_mat: Material = mission._ground_patch_material(str(kind), Color(0.31, 0.27, 0.20, 1.0))
		assert_true(patch_mat is ShaderMaterial or patch_mat is StandardMaterial3D)
	var dirt_mat: StandardMaterial3D = mission._textured_material("ground_dirt", Color(0.40, 0.34, 0.25, 1.0), Vector2(2.0, 2.0))
	assert_true(dirt_mat.albedo_texture.resource_path.contains("game/assets/environment/textures/"), "world dirt should use CC0 PBR texture")
	assert_is_not_null(dirt_mat.roughness_texture)
	assert_true(dirt_mat.ao_enabled)
	var brick_mat: StandardMaterial3D = mission._triplanar_environment_material("brick", Color(0.9, 0.86, 0.8, 1.0), 0.52)
	assert_true(brick_mat.uv1_triplanar, "building modular boxes should use triplanar PBR")
	assert_true(brick_mat.uv1_world_triplanar)
	assert_true(brick_mat.albedo_texture.resource_path.contains("game/assets/environment/textures/"))
	assert_is_not_null(brick_mat.normal_texture)
	assert_is_not_null(brick_mat.roughness_texture)
	assert_is_not_null(brick_mat.ao_texture)
	var fallback_probe := StandardMaterial3D.new()
	assert_false(mission._bind_environment_pbr_maps(fallback_probe, "not_a_role", Color.WHITE, 1.0))
	assert_is_null(fallback_probe.albedo_texture)
	var unknown_tri: StandardMaterial3D = mission._triplanar_environment_material("unknown_kind", Color(0.5, 0.5, 0.5, 1.0))
	assert_is_not_null(unknown_tri, "unknown env kinds should still return a safe material")
	mission.free()


func test_sector_buildings_and_dense_solid_dressing_are_enterable_and_clear() -> void:
	for mission_id in MISSION_IDS:
		var mission: Variant = _new_mission(str(mission_id))
		mission._build_world()
		var layout: Dictionary = mission._ensure_layout()
		var profile := str(layout.get("site_profile", ""))
		var expected_types: Array = EXPECTED_BUILDING_TYPES.get(profile, [])
		assert_greater_equal(mission._enterable_buildings.size(), 10, "%s should have a full district of enterable buildings" % str(mission_id))
		var found_types: Array[String] = []
		for raw_building in mission._enterable_buildings:
			var b: Dictionary = raw_building as Dictionary
			var btype := str(b.get("type", ""))
			found_types.append(btype)
			assert_has(expected_types, btype, "%s building type should match the sector profile" % str(mission_id))
			assert_greater_equal(int(b.get("collision_shapes", 0)), 12, "%s %s should have real wall/roof/floor collision" % [str(mission_id), btype])
			assert_greater_equal(int(b.get("furniture_count", 0)), 5, "%s %s should have interior furniture/props" % [str(mission_id), btype])
			assert_true(bool(b.get("has_light", false)), "interior should have a readable practical light")
			assert_greater_equal(float(b.get("door_width", 0.0)), 1.3, "door should clear the 0.8 m player capsule")
			assert_greater_equal(float(b.get("door_height", 0.0)), 2.15, "door should clear standing capsule and jump")
			assert_greater_equal(float(b.get("window_count", 0)), 1, "buildings should have real window openings")
			var body := b.get("body") as StaticBody3D
			assert_is_not_null(body)
			if body != null:
				assert_eq(body.collision_layer, 1)
				assert_eq(body.collision_mask, 1)
				assert_in_delta(body.position.y, mission._terrain_height(body.position.x, body.position.z), 0.001, "building origin stays terrain-grounded")
				assert_true(body.get_node_or_null("InteriorLight") is OmniLight3D, "interior light node should exist")
				if body.get_node_or_null("InteriorLight") is OmniLight3D:
					assert_greater((body.get_node_or_null("InteriorLight") as OmniLight3D).light_energy, 0.5)
			var floor_y := float(b.get("floor_y", 0.0))
			assert_greater_equal(floor_y, mission._terrain_height(b["pos"].x, b["pos"].z) + 0.04, "floor should sit on grade")
			var outside: Vector3 = b["outside_world"]
			var door: Vector3 = b["door_world"]
			var inside: Vector3 = b["interior_world"]
			assert_true(mission.building_path_clear(b, Vector2(outside.x, outside.z), Vector2(door.x, door.z)), "%s %s doorway threshold should be clear" % [str(mission_id), btype])
			assert_true(mission.building_path_clear(b, Vector2(outside.x, outside.z), Vector2(inside.x, inside.z)), "%s %s should be walk-in enterable" % [str(mission_id), btype])
			var yaw := float(b.get("yaw", 0.0))
			var bpos: Vector3 = b["pos"]
			var hw := float(b.get("width", 6.0)) * 0.5
			var hd := float(b.get("depth", 5.0)) * 0.5
			var side_out: Vector3 = mission._yaw_local_to_world(bpos, yaw, hw + 4.5, hd * 0.62)
			assert_false(mission.building_path_clear(b, Vector2(side_out.x, side_out.z), Vector2(bpos.x, bpos.z)), "%s %s solid wall should block direct side entry" % [str(mission_id), btype])
			if bool(b.get("rooms", 1) == 2):
				var back: Vector3 = b["back_room_world"]
				assert_true(mission.building_path_clear(b, Vector2(outside.x, outside.z), Vector2(back.x, back.z)), "two-room farmhouse back room should be reachable on foot")
			var building_radius := Vector2(float(b.get("width", 6.0)), float(b.get("depth", 5.0))).length() * 0.5 + float(b.get("ramp_len", 2.0)) + 0.8
			for raw_point in _key_points(layout):
				var point: Array = raw_point as Array
				var pp: Vector3 = point[0]
				var required := float(point[1])
				var dist := Vector2(bpos.x - pp.x, bpos.z - pp.z).length()
				assert_greater(dist, building_radius + required * 0.35, "%s building should stay clear of key gameplay point" % str(mission_id))
		assert_greater_equal(found_types.size(), 10, "%s should place at least ten enterable buildings" % str(mission_id))
		for expected in expected_types:
			assert_has(found_types, str(expected), "%s missing enterable %s" % [str(mission_id), str(expected)])
		if profile in ["village", "farmstead"]:
			var multi_room := 0
			for raw_building in mission._enterable_buildings:
				if int((raw_building as Dictionary).get("rooms", 1)) == 2:
					multi_room += 1
			assert_greater_equal(multi_room, 1, "farmhouse sectors should include a two-room interior")

		# Dense solid dressing across the whole 1 km map.
		var solids: Array = mission._env_scatter_colliders
		assert_greater_equal(solids.size(), 180, "map should carry dense solid scatter colliders")
		var solid_models: Dictionary = {}
		for raw_record in solids:
			var record: Dictionary = raw_record as Dictionary
			var model_id := str(record.get("model", ""))
			solid_models[model_id] = int(solid_models.get(model_id, 0)) + 1
			var node := record.get("node") as StaticBody3D
			assert_is_not_null(node)
			if node != null:
				assert_eq(node.collision_layer, 1)
				assert_eq(node.collision_mask, 1)
				var shape_node := node.get_child(0) as CollisionShape3D
				assert_is_not_null(shape_node)
				if shape_node != null:
					assert_true(shape_node.shape is BoxShape3D or shape_node.shape is CylinderShape3D)
			assert_true(WorldAssetLibraryScript.model_collider_type(model_id) in ["box", "cylinder"])
			var cpos: Vector3 = record.get("position", Vector3.ZERO)
			var cradius := minf(_collider_radius(record), 1.2)
			for raw_point in _key_points(layout):
				var point2: Array = raw_point as Array
				var pp2: Vector3 = point2[0]
				var required2 := float(point2[1])
				var dist2 := Vector2(cpos.x - pp2.x, cpos.z - pp2.z).length()
				assert_greater_equal(dist2 + 0.02, required2 + cradius, "solid scatter collider must stay clear of key points")
		assert_greater(int(solid_models.get("fir_sapling", 0)), 30, "collidable trees should be distributed across the map")
		assert_greater(int(solid_models.get("wine_barrel_01", 0)), 8)
		assert_greater(int(solid_models.get("rock_07", 0)), 20)
		for raw_site in layout.get("sites", []):
			var site: Dictionary = raw_site as Dictionary
			var sc: Vector3 = site.get("center", Vector3.ZERO)
			var nearby_solids := 0
			for raw_record in solids:
				var r: Dictionary = raw_record as Dictionary
				var rp: Vector3 = r.get("position", Vector3.ZERO)
				if Vector2(rp.x - sc.x, rp.z - sc.z).length() <= 150.0:
					nearby_solids += 1
			assert_greater_equal(nearby_solids, 24, "%s should have dense nearby collidable dressing (%s)" % [str(site.get("id", "")), str(mission_id)])
		var mm_total := 0
		var mm_names: Array[String] = []
		for child in mission.get_children():
			if child is MultiMeshInstance3D:
				var mmi := child as MultiMeshInstance3D
				mm_total += mmi.multimesh.instance_count
				mm_names.append(str(mmi.name))
		assert_less_equal(mm_total, 9000, "MultiMesh scatter should stay within the 2 km budget")
		for node_name in ["EnvTrees", "EnvFerns", "EnvGrassClumps", "EnvShrubs", "EnvRocks", "EnvBoulders", "EnvCrates", "EnvBarrels"]:
			assert_has(mm_names, node_name, "%s missing env scatter node %s" % [str(mission_id), node_name])
		var static_count := 0
		for child in mission.get_children():
			if child is StaticBody3D:
				static_count += 1
		assert_less_equal(static_count + mission.get_child_count(), 3000, "world graph and physics bodies should stay bounded")
		mission.free()


func _point_in_building_collider(building: Dictionary, local_point: Vector3, radius: float = 0.0) -> bool:
	var body := building.get("body") as StaticBody3D
	if body == null:
		return false
	for sub in body.get_children():
		if not (sub is CollisionShape3D):
			continue
		var col := sub as CollisionShape3D
		var p := col.transform.affine_inverse() * local_point
		if col.shape is BoxShape3D:
			var half := (col.shape as BoxShape3D).size * 0.5
			if absf(p.x) <= half.x + radius and absf(p.y) <= half.y + radius and absf(p.z) <= half.z + radius:
				return true
		elif col.shape is CylinderShape3D:
			var cyl := col.shape as CylinderShape3D
			if Vector2(p.x, p.z).length() <= cyl.radius + radius and absf(p.y) <= cyl.height * 0.5 + radius:
				return true
	return false


func test_physics_colliders_cover_walls_props_and_doorway_clearance() -> void:
	var mission: Variant = _new_mission("wwii_patrol")
	mission._build_world()
	var building: Dictionary = mission._enterable_buildings[0]
	var body := building["body"] as StaticBody3D
	assert_is_not_null(body)
	if body == null:
		mission.free()
		return
	assert_eq(body.collision_layer, 1)
	assert_eq(body.collision_mask, 1)
	var box_colliders := 0
	for sub in body.get_children():
		if sub is CollisionShape3D:
			assert_true((sub as CollisionShape3D).shape is BoxShape3D or (sub as CollisionShape3D).shape is CylinderShape3D, "enterable building colliders should use shared primitive shapes")
			if (sub as CollisionShape3D).shape is BoxShape3D:
				box_colliders += 1
	assert_greater_equal(box_colliders, 15, "building should carry wall/floor/ceiling/ramp/furniture collision boxes")
	var y_base := float(building["floor_y"]) - body.position.y
	var hd := float(building["depth"]) * 0.5
	var hw := float(building["width"]) * 0.5
	var door_x := float(building.get("door_local_x", 0.0))
	# Doorway opening is passable across the capsule width/height envelope.
	for x_off in [-0.3, 0.0, 0.3]:
		for y_off in [0.2, 0.85, 1.65]:
			var local_point: Vector3 = Vector3(door_x + float(x_off), y_base + float(y_off), hd)
			assert_false(
				_point_in_building_collider(building, local_point, 0.08),
				"doorway should remain open for the player capsule envelope"
			)
	# Solid wall sections have real collision (front flank and side walls).
	for wall_point in [
		Vector3(hw, y_base + 0.9, hd * 0.62),
		Vector3(-hw, y_base + 0.9, -hd * 0.4),
		Vector3(hw * 0.55, y_base + 0.9, hd),
		Vector3(0.0, y_base - 0.1, 0.0),
		Vector3(0.0, y_base + float(building["wall_height"]) + 0.12, 0.0),
	]:
		assert_true(_point_in_building_collider(building, wall_point, 0.0), "building wall/floor/ceiling must block movement")
	# The side wall approach is blocked on foot; the doorway path is clear.
	var yaw := float(building["yaw"])
	var bpos: Vector3 = building["pos"]
	var side_out: Vector3 = mission._yaw_local_to_world(bpos, yaw, hw + 4.5, hd * 0.62)
	assert_false(mission.building_path_clear(building, Vector2(side_out.x, side_out.z), Vector2(bpos.x, bpos.z)), "solid flank wall must block direct entry")
	var outside: Vector3 = building["outside_world"]
	var inside: Vector3 = building["interior_world"]
	assert_true(mission.building_path_clear(building, Vector2(outside.x, outside.z), Vector2(inside.x, inside.z), 0.3), "0.6 m capsule should fit through doorway on foot")
	# Player/enemy body masks and projectile/LOS ray masks all include static layer 1.
	var player_probe := CharacterBody3D.new()
	assert_eq(player_probe.collision_layer & 1, 1)
	assert_eq(player_probe.collision_mask & 1, 1)
	player_probe.free()
	var ray_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3(0.0, 0.0, 1.0))
	assert_true((ray_query.collision_mask & 1) != 0, "default projectile/LOS ray mask should hit layer 1 world colliders")
	# Solid scatter props all expose valid primitive colliders and gameplay layers.
	for solid_id in SOLID_SCATTER_MODELS:
		assert_true(WorldAssetLibraryScript.model_collider_type(solid_id) in ["box", "cylinder"], "%s must have a real collider" % solid_id)
	var solids_checked := 0
	for raw_record in mission._env_scatter_colliders:
		var record: Dictionary = raw_record as Dictionary
		var node := record.get("node") as StaticBody3D
		assert_is_not_null(node)
		if node == null:
			continue
		assert_eq(node.collision_layer, 1)
		assert_eq(node.collision_mask, 1)
		var shape_node := node.get_child(0) as CollisionShape3D
		assert_is_not_null(shape_node)
		if shape_node == null:
			continue
		if shape_node.shape is BoxShape3D:
			var bsize := (shape_node.shape as BoxShape3D).size
			assert_greater(bsize.x, 0.12)
			assert_greater(bsize.y, 0.12)
			assert_greater(bsize.z, 0.12)
		elif shape_node.shape is CylinderShape3D:
			var cyl := shape_node.shape as CylinderShape3D
			assert_greater(cyl.radius, 0.12)
			assert_greater(cyl.height, 0.12)
		else:
			fail("solid scatter collider should be a shared primitive Box/Cylinder shape")
		solids_checked += 1
	assert_greater_equal(solids_checked, 180, "dense solid prop colliders should be present")
	# Interior furniture is collidable too (table/shelf/bunk height boxes).
	var farmhouse: Dictionary = mission._enterable_buildings[0]
	var furniture_hit := false
	for sub in (farmhouse["body"] as StaticBody3D).get_children():
		if sub is CollisionShape3D and (sub as CollisionShape3D).shape is BoxShape3D:
			var fsize: Vector3 = ((sub as CollisionShape3D).shape as BoxShape3D).size
			if fsize.x <= 2.2 and fsize.z <= 2.2 and fsize.y >= 0.4 and fsize.y <= 2.2 and (sub as CollisionShape3D).position.y > 0.5:
				furniture_hit = true
				break
	assert_true(furniture_hit, "interior furniture should carry real collider boxes")
	mission.free()


func _spawn_in_building(building: Dictionary, p: Vector3, margin: float = 0.35) -> bool:
	var bpos: Vector3 = building["pos"]
	var yaw := float(building.get("yaw", 0.0))
	var local := Vector3(p.x - bpos.x, 0.0, p.z - bpos.z).rotated(Vector3.UP, -yaw)
	var hw := float(building.get("width", 6.0)) * 0.5 + margin
	var hd := float(building.get("depth", 5.0)) * 0.5 + margin
	return absf(local.x) <= hw and absf(local.z) <= hd


func _spawn_in_solid(record: Dictionary, p: Vector3, margin: float = 0.2) -> bool:
	var cpos: Vector3 = record["position"]
	var shape: Dictionary = record["shape"]
	var dx := absf(p.x - cpos.x)
	var dz := absf(p.z - cpos.z)
	if str(shape.get("type", "box")) == "cylinder":
		var r := float(shape.get("radius", 0.3)) + margin
		return Vector2(dx, dz).length() <= r
	var size: Vector3 = shape.get("size", Vector3(0.5, 0.5, 0.5))
	return dx <= size.x * 0.5 + margin and dz <= size.z * 0.5 + margin


func test_resolved_mission_spawns_clear_of_enterable_buildings_and_solids() -> void:
	for mission_id in MISSION_IDS:
		var mission: Variant = _new_mission(str(mission_id))
		mission._build_world()
		var layout: Dictionary = mission._ensure_layout()
		var points: Array = []
		for raw in layout.get("garrison_positions", []):
			points.append([raw, 0, "garrison"])
		points.append([layout.get("assault_position", Vector3.ZERO), 1, "assault"])
		var battle_state := BattlefieldRulesScript.build_initial_state(layout, 1337)
		for raw_member in battle_state.get("members", []):
			var member: Dictionary = raw_member
			points.append([member.get("pos", Vector3.ZERO), int(member.get("id", 0)), "ambient"])
		for item in points:
			var raw_point: Vector3 = item[0]
			var member_id := int(item[1])
			var resolved: Vector3 = mission.find_clear_actor_spawn(raw_point, member_id, 0.62)
			for raw_building in mission._enterable_buildings:
				assert_false(
					_spawn_in_building(raw_building, resolved),
					"%s %s spawn should resolve clear of enterable buildings" % [str(mission_id), str(item[2])]
				)
			for raw_solid in mission._env_scatter_colliders:
				assert_false(
					_spawn_in_solid(raw_solid, resolved),
					"%s %s spawn should resolve clear of solid props" % [str(mission_id), str(item[2])]
				)
		mission.free()
